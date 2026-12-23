--!strict
-- The objective of every major place: always solvable, nothing given away, a mistake never blocks.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Core = game:GetService("ServerScriptService").Server.Core
local Heist = require(Core.Heist) :: any
local Puzzles = require(Core.Puzzles) :: any
local Lifts = require(Core.Lifts) :: any
local Registry = require(ReplicatedStorage.Shared.Items.Registry) :: any
local Rules = require(ReplicatedStorage.Shared.Rules) :: any

return function(t: any)
	local rng = Random.new(7)
	local function luck(): number
		return rng:NextNumber()
	end

	for _, kind in { "Labels", "Mosaic", "Code", "Pairs", "Rhythm", "Plaques" } do
		local solved, most = 0, 0
		for _ = 1, 200 do
			local puzzle = Puzzles.New(kind, luck)
			local answer, presses = "", 0
			while answer ~= "Done" and presses < 60 do
				answer = Puzzles.Act(puzzle, Puzzles.Solve(puzzle), luck)
				presses += 1
				if answer == "Wrong" or answer == "None" then
					break
				end
			end
			solved += if answer == "Done" then 1 else 0
			most = math.max(most, presses)
		end
		t.eq(kind .. " is always solvable", solved, 200)
		t.ok(kind .. " stays short", most <= 27, most)
		local puzzle = Puzzles.New(kind, luck)
		for _, junk in { -1, 0, 99, 1.5, 0 / 0, "x", "", {}, true } :: { any } do
			local answer = Puzzles.Act(puzzle, junk, luck)
			t.ok(kind .. " takes no junk", answer == "None" or answer == "Wrong", junk)
		end
		t.ok(kind .. " survives nil", Puzzles.Act(puzzle, nil, luck) ~= "Done")
		t.eq(kind .. " knows its name", Puzzles.View(puzzle).Kind, kind)
	end

	-- Labels: a wrong case number files everything again, the round stays
	local labels = Puzzles.New("Labels", luck)
	local seen: { [number]: boolean } = {}
	for _, entry in labels.Numbers do
		seen[entry.Number] = true
	end
	local count = 0
	for _ in seen do
		count += 1
	end
	t.eq("six different case numbers", count, 6)
	t.eq("a wrong number", Puzzles.Act(labels, 5, luck), "Wrong")
	t.eq("the round stays", labels.Round, 1)
	t.eq("the right one counts", Puzzles.Act(labels, Puzzles.Solve(labels), luck) .. labels.Round, "Right2")

	-- Mosaic: out of moves is one mistake, then there are enough again
	local mosaic = Puzzles.New("Mosaic", luck)
	local last = ""
	for _ = 1, 60 do
		last = Puzzles.Act(mosaic, 1, luck)
		if last == "Wrong" then
			break
		end
	end
	t.eq("wasted moves", last, "Wrong")
	local more = 0
	while Puzzles.Solve(mosaic) and more < 60 do
		last = Puzzles.Act(mosaic, Puzzles.Solve(mosaic), luck)
		more += 1
	end
	t.eq("still solvable after that", last, "Done")

	-- Code: the view only knows what was found
	local code = Puzzles.New("Code", luck)
	t.eq("nothing known", table.find(Puzzles.View(code).Found, true), nil)
	t.eq("the view hides the digits", Puzzles.View(code).Digits, nil)
	local digit = Puzzles.Clue(code, 3)
	t.eq("a note tells its digit", digit, code.Digits[3])
	t.eq("the crew sees it", Puzzles.View(code).Found[3], digit)
	t.eq("a note is read once", Puzzles.Clue(code, 3), nil)
	t.eq("no fifth note", Puzzles.Clue(code, 5), nil)
	t.eq("letters are no code", Puzzles.Act(code, "12a4", luck), "None")

	-- Pairs: the view hides closed tiles; a wrong pair stays open until the next tile
	local pairs_ = Puzzles.New("Pairs", luck)
	local closed = 0
	for _, name in Puzzles.View(pairs_).Tiles do
		closed += if name == false then 1 else 0
	end
	t.eq("twelve closed tiles", closed, 12)
	local other = 2
	while pairs_.Tiles[other] == pairs_.Tiles[1] do
		other += 1
	end
	Puzzles.Act(pairs_, 1, luck)
	t.eq("the same tile twice is nothing", Puzzles.Act(pairs_, 1, luck), "None")
	Puzzles.Act(pairs_, other, luck)
	t.eq("both stay visible", Puzzles.View(pairs_).Tiles[other], pairs_.Tiles[other])
	t.eq("one miss", Puzzles.View(pairs_).Left, 8)

	-- Rhythm: longer every round, a mistake shows it again
	local rhythm = Puzzles.New("Rhythm", luck)
	t.eq("three pads first", #rhythm.Sequence, 3)
	local first = table.clone(rhythm.Sequence)
	for _ = 1, 3 do
		Puzzles.Act(rhythm, Puzzles.Solve(rhythm), luck)
	end
	t.eq("then four", #rhythm.Sequence, 4)
	t.eq("the start stays", table.concat(rhythm.Sequence, ",", 1, 3), table.concat(first, ","))
	local before = rhythm.Play
	local wrong = Puzzles.Pads[table.find(Puzzles.Pads, rhythm.Sequence[1]) % 4 + 1]
	t.eq("a wrong pad", Puzzles.Act(rhythm, wrong, luck) .. rhythm.Step, "Wrong1")
	t.eq("it plays again", rhythm.Play, before + 1)

	-- Plaques: exactly one card fits the plaque
	for _ = 1, 300 do
		local plaque = Puzzles.New("Plaques", luck)
		local fits = 0
		for _, card in plaque.Cards do
			fits += if string.format("%s frame, finished in %d, signed by %s.", card.Frame, card.Year, card.Artist) == plaque.Text then 1 else 0
		end
		if fits ~= 1 or #plaque.Cards ~= 4 or Puzzles.View(plaque).Real ~= nil then
			t.ok("one authentic exhibit", false, plaque.Text)
			break
		end
	end
	t.ok("one authentic exhibit", true)

	-- The heist around it: every place from the start to the reset
	for kind, rules in Rules.Heists do
		t.ok(kind .. " has a ticket", Registry.ById[rules.Needs] ~= nil)
		if kind == "bank" then
			continue
		end
		local heist = Heist.New(kind)
		t.ok(kind .. " starts", Heist.Start(heist, 1, { 2 }, 0, luck).Ok)
		t.ok(kind .. " works on its stage", Heist.Working(heist) and Heist.Where(heist) ~= nil)
		t.eq(kind .. " has one owner", Heist.Start(heist, 3, {}, 1, luck).Why, "Busy")
		t.eq(kind .. " refuses strangers", Heist.Solve(heist, 3, 1, 1, luck).Why, "State")
		t.eq(kind .. " does not mix puzzles", Heist.Press(heist, 1, "A", "Pink", 1, luck).Why, "State")
		for _ = 1, 60 do
			if not Heist.Working(heist) then
				break
			end
			Heist.Solve(heist, if _ % 2 == 0 then 1 else 2, Puzzles.Solve(heist.Puzzle), 5, luck)
		end
		t.eq(kind .. " opens after the puzzle", heist.State, "Wheel")
		t.eq(kind .. " is open", Heist.Tick(heist, 5 + rules.Wheel), "Open")
		t.ok(kind .. " pays once", Heist.Claim(heist, 1, "a").Ok and not Heist.Claim(heist, 2, "a").Ok)
		t.eq(kind .. " closes", Heist.Tick(heist, 5 + rules.Wheel + rules.Open), "Cooldown")
		t.eq(kind .. " resets", Heist.Tick(heist, 5 + rules.Wheel + rules.Open + rules.Cooldown), "Available")
		t.eq(kind .. " forgets the puzzle", heist.Puzzle, nil)

		Heist.Start(heist, 1, {}, 5000, luck)
		local mistakes = Heist.Solve(heist, 1, if rules.Stages[1][1] == "Rhythm" then Puzzles.Pads[table.find(Puzzles.Pads, heist.Puzzle.Sequence[1]) % 4 + 1] elseif rules.Stages[1][1] == "Plaques" then heist.Puzzle.Real % 4 + 1 elseif rules.Stages[1][1] == "Labels" then 1 elseif rules.Stages[1][1] == "Code" then string.format("%04d", (tonumber(table.concat(heist.Puzzle.Digits)) :: number + 1) % 10000) else 1, 5001, luck)
		if rules.Stages[1][1] ~= "Mosaic" and rules.Stages[1][1] ~= "Pairs" then
			t.eq(kind .. ": a mistake calls the police once", mistakes.Alert, true)
			t.ok(kind .. ": and the job goes on", Heist.Working(heist))
		end
		Heist.Leave(heist, 1, 5002, luck)
		t.eq(kind .. " is free again when everybody left", Heist.Tick(heist, 5100), "Available")
	end

	-- Lifts ---------------------------------------------------------------------------------------
	local stops = { { Index = 1, Floor = "Lobby" }, { Index = 2, Floor = "First Floor" }, { Index = 3, Floor = "Suite", Closed = "hotel" } }
	local function goes(from: number, open: boolean): string
		local stop = Lifts.Next(stops, from, open)
		return if stop then stop.Floor else "nowhere"
	end
	t.eq("up", goes(1, false), "First Floor")
	t.eq("the closed floor is left out", goes(2, false), "Lobby")
	t.eq("open: one more floor", goes(2, true), "Suite")
	t.eq("nobody stays upstairs", goes(3, false), "Lobby")
	t.eq("a lift with one open stop", Lifts.Next({ stops[1], stops[3] }, 1, false), nil)
end
