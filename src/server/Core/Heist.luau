--!strict
-- Heist: the steps of a major robbery on the server. Available -> the stages of the place -> Wheel -> Open -> Cooldown
-- -> Available. The bank has the stages Symbols and Colours, every other place one puzzle of its own (Core.Puzzles).
-- One accepted start owns the place until the reset. A mistake calls the police, it never blocks the job.
-- Alone the colour pattern is longer; with friends every panel only shows the colours the other panel needs.
-- Pure: users are numbers, time and luck come from outside.

local Rules = require(game:GetService("ReplicatedStorage").Shared.Rules)
local Puzzles = require(script.Parent.Puzzles)

local Heist = {}

Heist.Symbols = { "Donut", "Crown", "Palm", "Shark", "Goose", "Bolt", "Moon", "Dice", "Star", "Cactus", "Key", "Rocket" }
Heist.Colours = { "Pink", "Cyan", "Gold", "Purple" }

function Heist.New(id: string): any
	return { Kind = id, State = "Available", Serial = 0, Crew = {}, Errors = 0, Alerted = false, Claims = {} }
end

local function no(why: string, reason: string): any
	return { Ok = false, Why = why, Reason = reason }
end

local function rules(heist: any): any
	return Rules.Heists[heist.Kind]
end

local function draw(heist: any, random: () -> number)
	-- nine different tiles, one of them is asked for
	local pool = table.clone(Heist.Symbols)
	local tiles = {}
	for _ = 1, rules(heist).Choices do
		table.insert(tiles, table.remove(pool, math.floor(random() * #pool) + 1) :: string)
	end
	heist.Tiles = tiles
	heist.Target = tiles[math.floor(random() * #tiles) + 1]
end

-- The state is one of the stages: somebody is working on the way in.
function Heist.Working(heist: any): boolean
	for _, stage in rules(heist).Stages do
		if stage[1] == heist.State then
			return true
		end
	end
	return false
end

-- Where the current stage is solved: "Console" or "Panel".
function Heist.Where(heist: any): string?
	local stage = rules(heist).Stages[heist.Stage or 0]
	return if stage and stage[1] == heist.State then stage[2] else nil
end

-- The next stage, or the wheel after the last one.
local function advance(heist: any, now: number, random: () -> number)
	heist.Stage += 1
	local stage = rules(heist).Stages[heist.Stage]
	heist.Puzzle = nil
	if not stage then
		heist.State, heist.Until = "Wheel", now + rules(heist).Wheel
		return
	end
	heist.State = stage[1]
	if stage[1] == "Symbols" then
		heist.Round = 1
		draw(heist, random)
	elseif stage[1] == "Colours" then
		Heist.Pattern(heist, random)
	else
		heist.Puzzle = Puzzles.New(stage[1], random)
	end
end

function Heist.Size(heist: any): number
	local count = 0
	for _ in heist.Crew do
		count += 1
	end
	return count
end

-- Busy or cooling down answers before anything is taken, so a start that is refused costs nothing.
function Heist.CanStart(heist: any, now: number): any
	if heist.State == "Cooldown" then
		return no("Cooldown", "The " .. rules(heist).Name .. " opens again in " .. math.max(1, math.ceil((heist.Until - now) / 60)) .. " min.")
	elseif heist.State ~= "Available" then
		return no("Busy", "Somebody is already working on this.")
	end
	return { Ok = true }
end

function Heist.Start(heist: any, user: number, crew: { number }, now: number, random: () -> number): any
	local check = Heist.CanStart(heist, now)
	if not check.Ok then
		return check
	end
	heist.Serial += 1
	heist.Stage, heist.At, heist.Until = 0, now, now + rules(heist).Time
	heist.Crew, heist.Claims, heist.Errors, heist.Alerted = { [user] = true }, {}, 0, false
	for _, mate in crew do
		heist.Crew[mate] = true
	end
	advance(heist, now, random)
	return { Ok = true, Id = heist.Kind .. "-" .. heist.Serial }
end

local function mistake(heist: any): any
	heist.Errors += 1
	local first = not heist.Alerted
	heist.Alerted = true
	return { Ok = true, Right = false, Alert = first }
end

-- The first terminal: find the asked symbol, four times.
function Heist.Pick(heist: any, user: number, round: any, tile: any, random: () -> number, now: number?): any
	if heist.State ~= "Symbols" or not heist.Crew[user] then
		return no("State", "This terminal is off.")
	elseif round ~= heist.Round then
		return no("Late", "The symbols have changed.")
	end
	local right = typeof(tile) == "number" and heist.Tiles[tile] == heist.Target
	local answer = if right then { Ok = true, Right = true } else mistake(heist)
	if right then
		heist.Round += 1
		if heist.Round > rules(heist).Symbols then
			advance(heist, now or 0, random)
			return answer
		end
	end
	draw(heist, random)
	return answer
end

-- Alone: one long pattern at panel A, shown there. With a crew: shorter, the steps change between both panels and
-- each panel shows the colours for the other one, so somebody has to talk.
function Heist.Pattern(heist: any, random: () -> number)
	local pair = Heist.Size(heist) > 1
	local steps = {}
	for index = 1, if pair then rules(heist).Crew else rules(heist).Solo do
		steps[index] = { Panel = if pair and index % 2 == 0 then "B" else "A", Colour = Heist.Colours[math.floor(random() * #Heist.Colours) + 1] }
	end
	heist.Steps, heist.Step, heist.Pair = steps, 1, pair
end

function Heist.View(heist: any, panel: string): any
	local list = {}
	for index, step in heist.Steps or {} do
		if not heist.Pair or step.Panel ~= panel then
			table.insert(list, { Order = index, Panel = step.Panel, Colour = step.Colour })
		end
	end
	return { Pair = heist.Pair, Step = heist.Step, Total = #(heist.Steps or {}), Shown = list }
end

function Heist.Press(heist: any, user: number, panel: any, colour: any, now: number, random: (() -> number)?): any
	if heist.State ~= "Colours" or not heist.Crew[user] then
		return no("State", "This panel is off.")
	end
	local step = heist.Steps[heist.Step]
	if colour ~= step.Colour or (heist.Pair and panel ~= step.Panel) then
		heist.Step = 1
		return mistake(heist)
	end
	heist.Step += 1
	if heist.Step > #heist.Steps then
		advance(heist, now, random or math.random)
	end
	return { Ok = true, Right = true }
end

-- One input for the puzzle of the place.
function Heist.Solve(heist: any, user: number, input: any, now: number, random: () -> number): any
	if not heist.Puzzle or not heist.Crew[user] or not Heist.Working(heist) then
		return no("State", "This screen is off.")
	end
	local answer = Puzzles.Act(heist.Puzzle, input, random)
	if answer == "None" then
		return no("Input", "That does not work here.")
	elseif answer == "Wrong" then
		return mistake(heist)
	elseif answer == "Done" then
		advance(heist, now, random)
	end
	return { Ok = true, Right = true, Done = answer == "Done" }
end

-- A note of the guest code. The whole crew sees it from then on.
function Heist.Clue(heist: any, user: number, index: any): any
	if heist.State ~= "Code" or not heist.Crew[user] then
		return no("State", "Nothing to read here.")
	end
	local digit = Puzzles.Clue(heist.Puzzle, index)
	return if digit then { Ok = true, Digit = digit } else no("Known", "You know this one already.")
end

-- One crew mate left: the pattern changes to the version one player can do.
local function alone(heist: any, random: () -> number)
	if heist.State == "Colours" and heist.Pair and Heist.Size(heist) == 1 then
		Heist.Pattern(heist, random)
	end
end

-- Death, leaving the city or the game. The last one ends the job.
function Heist.Leave(heist: any, user: number, now: number, random: () -> number): boolean
	if not heist.Crew[user] then
		return false
	end
	heist.Crew[user] = nil
	if next(heist.Crew) == nil and Heist.Working(heist) then
		heist.State, heist.Until, heist.Why = "Cooldown", now + rules(heist).Left, "Left"
	else
		alone(heist, random)
	end
	return true
end

-- Police reached the place before the vault opened.
function Heist.Stop(heist: any, now: number): boolean
	if not Heist.Working(heist) and heist.State ~= "Wheel" then
		return false
	end
	heist.State, heist.Until, heist.Why = "Cooldown", now + rules(heist).Cooldown, "Stopped"
	return true
end

-- Every compartment pays once per heist, whoever comes first. The id holds the number of the heist.
function Heist.Claim(heist: any, user: number, compartment: any): any
	if heist.State ~= "Open" then
		return no("State", "The vault is closed.")
	elseif typeof(compartment) ~= "string" or heist.Claims[compartment] then
		return no("Done", "This compartment is empty.")
	end
	heist.Claims[compartment] = user
	return { Ok = true, Id = heist.Kind .. "-" .. heist.Serial .. ":" .. compartment }
end

-- Time. Returns the state that has just begun, or nil.
function Heist.Tick(heist: any, now: number): string?
	if heist.State == "Available" or now < heist.Until then
		return nil
	end
	if heist.State == "Wheel" then
		heist.State, heist.Until, heist.Alerted = "Open", now + rules(heist).Open, true
	elseif heist.State == "Open" then
		heist.State, heist.Until, heist.Why = "Cooldown", now + rules(heist).Cooldown, "Done"
	elseif heist.State == "Cooldown" then
		heist.State, heist.Crew, heist.Claims, heist.Steps, heist.Tiles, heist.Target, heist.Why = "Available", {}, {}, nil, nil, nil, nil
		heist.Puzzle, heist.Stage = nil, 0
	else
		heist.State, heist.Until, heist.Why = "Cooldown", now + rules(heist).Cooldown, "Time"
	end
	return heist.State
end

return Heist
