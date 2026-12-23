--!strict
-- Puzzles: the objective of every major place except the bank, which has its own two steps in Heist.
--   Labels  (police station)  follow an evidence label to its shelf and the shelf to its case number; the list rotates
--   Mosaic  (Sigma Exchange)  turn nine tiles until every arrow points at its mark, with few moves to spare
--   Code    (grand hotel)     read four notes around the hotel, then enter the guest code
--   Pairs   (casino)          find the pairs of exhibit symbols
--   Rhythm  (nightclub)       repeat a growing pattern of four pads; it can also be read as a list
--   Plaques (art museum)      read what the plaque says and pick the authentic exhibit
-- New makes a puzzle, View is what a player may see, Act takes one input and answers Right, Wrong, Done or None.
-- Pure: luck comes from outside. The answer never leaves the server unless the puzzle shows it on purpose.

local Puzzles = {}

type Luck = () -> number

local function pick(list: { any }, random: Luck): any
	return list[math.floor(random() * #list) + 1]
end

local function shuffle(list: { any }, random: Luck): { any }
	local copy = table.clone(list)
	for index = #copy, 2, -1 do
		local other = math.floor(random() * index) + 1
		copy[index], copy[other] = copy[other], copy[index]
	end
	return copy
end

Puzzles.Evidence = { "Banana Phone", "Duck Whistle", "Sigma Wig", "Frozen Donut", "Golden Spoon", "Lost Slipper", "Cursed Disc", "Goose Feather" }
Puzzles.Shelves = { "A", "B", "C", "D", "E", "F" }
Puzzles.Symbols = { "Donut", "Crown", "Palm", "Shark", "Goose", "Bolt", "Moon", "Dice", "Star", "Cactus", "Key", "Rocket" }
Puzzles.Pads = { "Kick", "Snare", "Clap", "Bass" }
Puzzles.Exhibits = { "The Last Brain Cell", "Infinite Aura", "Banana Renaissance", "Golden Algorithm", "The Forgotten Crown", "Terminally Online" }
Puzzles.Frames = { "Gold", "Silver", "Black", "Neon" }
Puzzles.Artists = { "Uncle Buff", "Puffy Sigma", "Pasta Basta", "Royal Rizz", "Goose.exe" }

local kinds: { [string]: any } = {}

-- Labels ------------------------------------------------------------------------------------

local function fileAgain(p: any, random: Luck)
	local labels, numbers = shuffle(Puzzles.Evidence, random), {}
	local used: { [number]: boolean } = {}
	for index in Puzzles.Shelves do
		local number = 100 + math.floor(random() * 900)
		while used[number] do
			number = 100 + (number - 99) % 900
		end
		used[number] = true
		numbers[index] = number
	end
	local shelves = shuffle(Puzzles.Shelves, random)
	p.Labels, p.Numbers = {}, {}
	for index, shelf in shelves do
		p.Labels[index] = { Name = labels[index], Shelf = shelf }
	end
	for index, shelf in Puzzles.Shelves do
		p.Numbers[index] = { Shelf = shelf, Number = numbers[index] }
	end
	p.Target = pick(p.Labels, random).Name
end

kinds.Labels = {
	New = function(p: any, random: Luck)
		p.Round, p.Rounds = 1, 4
		fileAgain(p, random)
	end,
	View = function(p: any): any
		return { Round = p.Round, Rounds = p.Rounds, Labels = p.Labels, Numbers = p.Numbers, Target = p.Target }
	end,
	Act = function(p: any, input: any, random: Luck): string
		local shelf, number = nil, nil
		for _, label in p.Labels do
			shelf = if label.Name == p.Target then label.Shelf else shelf
		end
		for _, entry in p.Numbers do
			number = if entry.Shelf == shelf then entry.Number else number
		end
		local right = input == number
		p.Round += if right then 1 else 0
		if p.Round > p.Rounds then
			return "Done"
		end
		fileAgain(p, random)
		return if right then "Right" else "Wrong"
	end,
}

-- Mosaic ------------------------------------------------------------------------------------

local SPARE = 6 -- moves more than the shortest way
local function shortest(p: any): number
	local moves = 0
	for index, goal in p.Goal do
		moves += (goal - p.Turn[index]) % 4
	end
	return moves
end

kinds.Mosaic = {
	New = function(p: any, random: Luck)
		p.Turn, p.Goal = {}, {}
		for index = 1, 9 do
			p.Goal[index] = math.floor(random() * 4)
			p.Turn[index] = (p.Goal[index] + 1 + math.floor(random() * 3)) % 4 -- never right from the start
		end
		p.Left = shortest(p) + SPARE
	end,
	View = function(p: any): any
		return { Turn = p.Turn, Goal = p.Goal, Left = p.Left }
	end,
	Act = function(p: any, input: any): string
		if typeof(input) ~= "number" or p.Turn[input] == nil then
			return "None"
		end
		p.Turn[input] = (p.Turn[input] + 1) % 4
		p.Left -= 1
		if shortest(p) == 0 then
			return "Done"
		elseif p.Left <= 0 then
			p.Left = shortest(p) + SPARE
			return "Wrong"
		end
		return "Right"
	end,
}

-- Code --------------------------------------------------------------------------------------

kinds.Code = {
	New = function(p: any, random: Luck)
		p.Digits, p.Found = {}, {}
		for index = 1, 4 do
			p.Digits[index] = math.floor(random() * 10)
			p.Found[index] = false
		end
	end,
	View = function(p: any): any
		return { Found = p.Found }
	end,
	Act = function(p: any, input: any): string
		if typeof(input) ~= "string" or #input ~= 4 or input:find("%D") then
			return "None"
		end
		return if input == table.concat(p.Digits) then "Done" else "Wrong"
	end,
}

-- A note was found: its digit shows on the keypad of the whole crew. Returns the digit, or nil when it was known.
function Puzzles.Clue(p: any, index: any): number?
	if p.Kind ~= "Code" or typeof(index) ~= "number" or p.Digits[index] == nil or p.Found[index] ~= false then
		return nil
	end
	p.Found[index] = p.Digits[index]
	return p.Digits[index]
end

-- Pairs -------------------------------------------------------------------------------------

local MISSES = 9 -- wrong pairs before the guard looks up

kinds.Pairs = {
	New = function(p: any, random: Luck)
		local names = shuffle(Puzzles.Symbols, random)
		local tiles = {}
		for index = 1, 6 do
			table.insert(tiles, names[index])
			table.insert(tiles, names[index])
		end
		p.Tiles, p.Open, p.Missed, p.Last = shuffle(tiles, random), {}, 0, {}
		for index in p.Tiles do
			p.Open[index] = false
		end
	end,
	View = function(p: any): any
		local tiles = {}
		for index, name in p.Tiles do
			tiles[index] = if p.Open[index] or index == p.First or table.find(p.Last, index) then name else false
		end
		return { Tiles = tiles, Open = p.Open, First = p.First, Left = MISSES - p.Missed }
	end,
	Act = function(p: any, input: any): string
		if typeof(input) ~= "number" or p.Tiles[input] == nil or p.Open[input] or input == p.First then
			return "None"
		end
		p.Last = {}
		if not p.First then
			p.First = input
			return "Right"
		end
		local first = p.First
		p.First = nil
		if p.Tiles[first] == p.Tiles[input] then
			p.Open[first], p.Open[input] = true, true
			return if table.find(p.Open, false) then "Right" else "Done"
		end
		p.Last = { first, input } -- both stay visible until the next tile
		p.Missed += 1
		if p.Missed >= MISSES then
			p.Missed = 0
			return "Wrong"
		end
		return "Right"
	end,
}

-- Rhythm ------------------------------------------------------------------------------------

local LENGTHS = { 3, 4, 5 }

kinds.Rhythm = {
	New = function(p: any, random: Luck)
		p.Round, p.Step, p.Sequence, p.Play = 1, 1, {}, 1
		for index = 1, LENGTHS[1] do
			p.Sequence[index] = pick(Puzzles.Pads, random)
		end
	end,
	View = function(p: any): any
		return { Round = p.Round, Rounds = #LENGTHS, Step = p.Step, Sequence = p.Sequence, Play = p.Play }
	end,
	Act = function(p: any, input: any, random: Luck): string
		if not table.find(Puzzles.Pads, input) then
			return "None"
		elseif input ~= p.Sequence[p.Step] then
			p.Step = 1
			p.Play += 1 -- the screen shows the pattern again
			return "Wrong"
		end
		p.Step += 1
		if p.Step > #p.Sequence then
			p.Round += 1
			if p.Round > #LENGTHS then
				return "Done"
			end
			while #p.Sequence < LENGTHS[p.Round] do
				table.insert(p.Sequence, pick(Puzzles.Pads, random))
			end
			p.Step = 1
			p.Play += 1
		end
		return "Right"
	end,
}

-- Plaques -----------------------------------------------------------------------------------

local function hang(p: any, random: Luck)
	local real: any = { Frame = pick(Puzzles.Frames, random), Year = 2019 + math.floor(random() * 8), Artist = pick(Puzzles.Artists, random) }
	local cards = { real }
	-- every copy differs from the original in one thing, each in another one
	local function other(list: { any }, value: any): any
		return list[(table.find(list, value) :: number) % #list + 1]
	end
	table.insert(cards, { Frame = other(Puzzles.Frames, real.Frame), Year = real.Year, Artist = real.Artist })
	table.insert(cards, { Frame = real.Frame, Year = real.Year + (if random() < 0.5 then -1 else 1), Artist = real.Artist })
	table.insert(cards, { Frame = real.Frame, Year = real.Year, Artist = other(Puzzles.Artists, real.Artist) })
	p.Cards = shuffle(cards, random)
	p.Real = table.find(p.Cards, real)
	p.Title = p.Titles[p.Round]
	p.Text = string.format("%s frame, finished in %d, signed by %s.", real.Frame, real.Year, real.Artist)
end

kinds.Plaques = {
	New = function(p: any, random: Luck)
		p.Round, p.Rounds, p.Titles = 1, 3, shuffle(Puzzles.Exhibits, random)
		hang(p, random)
	end,
	View = function(p: any): any
		return { Round = p.Round, Rounds = p.Rounds, Title = p.Title, Text = p.Text, Cards = p.Cards }
	end,
	Act = function(p: any, input: any, random: Luck): string
		if typeof(input) ~= "number" or not p.Cards[input] then
			return "None"
		end
		local right = input == p.Real
		p.Round += if right then 1 else 0
		if p.Round > p.Rounds then
			return "Done"
		end
		hang(p, random)
		return if right then "Right" else "Wrong"
	end,
}

-- -------------------------------------------------------------------------------------------

Puzzles.Kinds = kinds

function Puzzles.New(kind: string, random: Luck): any
	local puzzle = { Kind = kind }
	kinds[kind].New(puzzle, random)
	return puzzle
end

function Puzzles.View(puzzle: any): any
	local view = kinds[puzzle.Kind].View(puzzle)
	view.Kind = puzzle.Kind
	return view
end

function Puzzles.Act(puzzle: any, input: any, random: Luck): string
	return kinds[puzzle.Kind].Act(puzzle, input, random)
end

-- The next right input, for the tests only.
function Puzzles.Solve(p: any): any
	if p.Kind == "Labels" then
		for _, label in p.Labels do
			for _, entry in p.Numbers do
				if label.Name == p.Target and entry.Shelf == label.Shelf then
					return entry.Number
				end
			end
		end
	elseif p.Kind == "Mosaic" then
		for index, goal in p.Goal do
			if p.Turn[index] ~= goal then
				return index
			end
		end
	elseif p.Kind == "Code" then
		return table.concat(p.Digits)
	elseif p.Kind == "Pairs" then
		for index, name in p.Tiles do
			if not p.Open[index] and index ~= p.First and (p.First == nil or p.Tiles[p.First] == name) then
				return index
			end
		end
	elseif p.Kind == "Rhythm" then
		return p.Sequence[p.Step]
	elseif p.Kind == "Plaques" then
		return p.Real
	end
	return nil
end

return Puzzles
