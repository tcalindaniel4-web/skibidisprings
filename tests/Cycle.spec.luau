--!nocheck
-- Layouts and Rebirth on plain profiles. No real player is ever touched here.
local Shared = game:GetService("ReplicatedStorage").Shared
local Core = game:GetService("ServerScriptService").Server.Core
local Registry = require(Shared.Items.Registry)
local LootTables = require(Shared.Items.LootTables)
local Kits = require(Shared.Kits)
local Perks = require(Shared.Perks)
local Rules = require(Shared.Rules)
local Config = require(Shared.Config)
local Migration = require(Core.Migration)
local Build = require(Core.Build)
local Layouts = require(Core.Layouts)
local Rebirth = require(Core.Rebirth)
local Titles = require(Core.Titles)
local Jobs = require(Core.Jobs)
local Farm = require(Core.Farm)
local Counting = require(Core.Counting)

return function(t)
	local function profile(level, money)
		local data = { Money = money or 0, SettlementLevel = level, Rebirths = 0, Inventory = {}, Unlocked = {}, Base = {}, Stats = { Robberies = 3 } }
		Migration.Run(data)
		Build.Base(data)
		return data
	end
	local function placed(data)
		local n = 0
		for _ in data.Base.Placed do
			n += 1
		end
		return n
	end

	-- Layouts ---------------------------------------------------------------------------
	local first = Build.Area(4)
	local data = profile(4, 5e6)
	for _, item in Registry.Items do
		if item.Kit then
			data.Unlocked[item.Id] = true
		end
	end
	data.Stash = { [Kits.ByKey.farm1.Item] = 2, [Kits.ByKey.storage0.Item] = 1 }
	t.ok("planter", Build.Place(data, 4, "farm1", first, 5, 0, 0, nil).Ok)
	t.ok("planter 2", Build.Place(data, 4, "farm1", first, 7, 0, 0, nil).Ok)
	t.ok("locker", Build.Place(data, 4, "storage0", first + 6, 8, 0, 0, nil, { Color = 4 }).Ok)
	t.eq("an unknown slot", Layouts.Save(data, "9", "x").Why, "Slot")
	t.eq("the automatic slot is not for saving", Layouts.Save(data, "auto", "x").Why, "Slot")
	t.ok("saved", Layouts.Save(data, "1", "  My\nBase  ").Ok)
	t.eq("clean name", data.Layouts["1"].Name, "MyBase")
	t.eq("long name", utf8.len(Layouts.Name(string.rep("é", 60), "1")), 24)
	t.eq("overwriting asks first", Layouts.Save(data, "1", "Other").Why, "Confirm")
	t.eq("three pieces", #data.Layouts["1"].Items, 3)
	local allowed = { K = true, X = true, Y = true, R = true, C = true }
	local extra = 0
	data.Base.Placed["1"].P = { S = "SS526", V = {} }
	data.Base.Placed["1"].M = { rack = "SS554" }
	Layouts.Save(data, "1", nil, true)
	for _, piece in data.Layouts["1"].Items do
		for key in piece do
			extra += if allowed[key] then 0 else 1
		end
	end
	t.eq("a plan is only a drawing", extra, 0)
	t.eq("second revision", data.Layouts["1"].Rev, 2)
	local quote = Layouts.Quote(data, 4, "1", 0, nil)
	t.eq("everything stands already", quote.Count.Complete, 3)
	t.eq("nothing to pay", quote.Cost .. "/" .. tostring(quote.Ok), "0/false")

	-- the same plan on an empty plot
	local plan = data.Layouts
	local empty = profile(4, 1e6)
	empty.Stash = { [Kits.ByKey.farm1.Item] = 1 }
	empty.Layouts = { ["1"] = plan["1"] }
	local sale = Registry.ById[Kits.ByKey.farm1.Item]
	quote = Layouts.Quote(empty, 4, "1", 0, nil)
	t.note("empty plot: cost " .. quote.Cost .. ", pieces " .. #quote.Pieces .. ", farm kit " .. tostring(sale.Price) .. " research " .. tostring(sale.Research))
	t.eq("one owned kit is free, the next one has the shop price", quote.Status[1].Cost .. "/" .. quote.Status[2].Cost, "0/" .. sale.Price)
	local before = empty.Money
	t.eq("another price", Layouts.Build(empty, 4, "1", 0, nil, quote.Cost + 1, #quote.Pieces, "l0").Why, "Price")
	t.eq("no money taken", empty.Money, before)
	local answer = Layouts.Build(empty, 4, "1", 0, nil, quote.Cost, #quote.Pieces, "l1")
	t.ok("built", answer.Ok, answer.Reason)
	t.eq("all of it", answer.Built, #quote.Pieces)
	t.eq("paid once", empty.Money, before - quote.Cost)
	answer = Layouts.Build(empty, 4, "1", 0, nil, quote.Cost, #quote.Pieces, "l1")
	t.ok("the same request", answer.Again and empty.Money == before - quote.Cost)
	t.eq("a new request builds nothing twice", Layouts.Build(empty, 4, "1", 0, nil, 0, 0, "l2").Why, "Nothing")
	-- with everything researched and sold, the whole plan
	local rich = profile(4, 1e6)
	rich.Stash = {}
	rich.Layouts = { ["1"] = plan["1"] }
	quote = Layouts.Quote(rich, 4, "1", 0, nil)
	for index, status in quote.Status do
		t.ok("piece " .. index .. " has a word", Layouts.Words[status.State] ~= nil, status.State)
	end
	-- too little money: only what can be paid, never below zero
	local poor = profile(4, 700)
	poor.Stash = {}
	poor.Unlocked = table.clone(data.Unlocked)
	poor.Layouts = { ["1"] = plan["1"] }
	quote = Layouts.Quote(poor, 4, "1", 0, nil)
	t.ok("within the money", quote.Cost <= 700, quote.Cost)
	-- a lower level
	local low = profile(1, 1e6)
	low.Layouts = { ["1"] = { Name = "Big", Rev = 1, Items = { { K = "house4", X = first, Y = 6, R = 0 }, { K = "farm1", X = 1, Y = 5, R = 0 } } } }
	quote = Layouts.Quote(low, 1, "1", 0, nil)
	t.eq("a villa at level 1", quote.Status[1].State, "Blocked")
	t.eq("outside the land", quote.Status[2].State, "Blocked")
	t.ok("and says why", quote.Status[2].Reason ~= nil)
	-- furniture only, structure only
	local prop
	for _, kit in Kits.List do
		if kit.Kind == "prop" and not prop then
			prop = kit.Key
		end
	end
	local mixed = profile(4, 1e6)
	mixed.Unlocked = table.clone(data.Unlocked)
	mixed.Stash = { [Kits.ByKey[prop].Item] = 5, [Kits.ByKey.farm1.Item] = 5 }
	mixed.Layouts = { ["2"] = { Name = "Mix", Rev = 1, Items = { { K = "farm1", X = first, Y = 5, R = 0 }, { K = prop, X = first + 9, Y = 9, R = 0 } } } }
	t.eq("structure only", table.concat(Layouts.Quote(mixed, 4, "2", 0, { Mode = "Structure" }).Pieces, ","), "1")
	t.eq("furniture only", table.concat(Layouts.Quote(mixed, 4, "2", 0, { Mode = "Furniture" }).Pieces, ","), "2")
	t.eq("one chosen piece", table.concat(Layouts.Quote(mixed, 4, "2", 0, { Mode = "Selected", Picks = { [2] = true } }).Pieces, ","), "2")
	t.eq("somebody in the way", Layouts.Quote(mixed, 4, "2", 0, { Free = function() return false end }).Status[1].State, "Blocked")
	-- codes
	local code = Layouts.Export(data, "1")
	local friend = profile(1, 0)
	t.ok("a shared code", Layouts.Import(friend, "2", code).Ok, code)
	t.eq("same pieces", #friend.Layouts["2"].Items, 3)
	t.eq("same colour", friend.Layouts["2"].Items[3].C, 4)
	for name, bad in { changed = code:gsub("farm1", "house5", 1), short = code:sub(1, -3), other = "hello", script = "SKIBI1-00000000-<b>", number = 5 } do
		t.eq("bad code: " .. name, Layouts.Import(friend, "3", bad).Why, "Code")
	end
	t.eq("copy asks before overwriting", Layouts.Copy(data, "1", "1").Why, "Slot")
	t.ok("copy", Layouts.Copy(data, "1", "2").Ok)
	data.Layouts["2"].Items[1].X = 99
	t.ok("a copy is its own", data.Layouts["1"].Items[1].X ~= 99)
	t.eq("delete asks", Layouts.Delete(data, "2").Why, "Confirm")
	t.ok("deleted", Layouts.Delete(data, "2", true).Ok and data.Layouts["2"] == nil)

	-- Rebirth ----------------------------------------------------------------------------
	t.eq("ceilings", table.concat({ Rebirth.Ceiling(0), Rebirth.Ceiling(1), Rebirth.Ceiling(4), Rebirth.Ceiling(9), Rebirth.Ceiling(10) }, " "), "4 5 7 9 10")
	for level = 5, 10 do
		local title = Config.SettlementTitles[level]
		t.ok("level " .. level .. " needs no Rebirth above its ceiling", Rebirth.Ceiling(title.RebirthsRequired) >= level and Rebirth.Ceiling(math.max(title.RebirthsRequired - 1, 0)) < level)
	end
	t.eq("too early", Rebirth.Check(profile(3)).Why, "Level")
	-- a full level 4 account
	local function veteran()
		local v = profile(4, 5e6)
		v.Bank, v.BankLog, v.Dirty = 250000, { { K = "Deposit", A = 1 } }, 8000
		v.Inventory = { AssaultRifle = 1, SS645 = 3, SS001 = 4, SS567 = 2, UniversalKey = 1 }
		v.Loadout = { Weapon1 = "AssaultRifle", Quick = {}, Pocket = { ["1"] = "SS001" } }
		v.Mags, v.Loose, v.VestWear = { Weapon1 = { Id = "AssaultRifle", Rounds = 9 } }, { AmmoMedium = 7 }, { SS502 = 5 }
		v.Unlocked = { AssaultRifle = true }
		v.Stash = { [Kits.ByKey.farm1.Item] = 3 }
		v.Vehicles = { Van = true }
		v.Deaths = { Used = 3 }
		v.AutoProtect = false
		v.Counting = { { A = 5, F = 1, L = 3, S = 5 } }
		v.Recovery = { { Id = "SS001", Count = 1, Reason = "x" } }
		v.Jobs = { XP = 900, Done = { courier = 4 } }
		v.Season01 = { XP = 50, Claimed = 2 }
		v.Clan = { Id = "c1", Rank = "Member" }
		v.Purchases = { r1 = true }
		v.Mystery = { Kept = "somewhere" }
		Build.Place(v, 4, "farm1", first, 5, 0, 0, nil)
		Farm.Plant(v, "1", "SS526", 10, 0)
		Layouts.Save(v, "1", "Castle")
		return v
	end
	local v = veteran()
	local summary = Rebirth.Summary(v)
	t.eq("summary", summary.Lose.Level .. " " .. summary.Lose.Money .. " " .. summary.Lose.Buildings .. " " .. summary.Keep.Tickets, "4 5000000 1 3")
	for name, where in { City = { City = true }, Raid = { Raid = true }, Trade = { Trade = true }, Job = { Job = true } } do
		t.eq("blocked: " .. name, Rebirth.Commit(v, 0, 1, "r0", where).Why, name)
	end
	v.Expansion = { Level = 4, Starts = 0, Ends = 10 }
	t.eq("blocked: building work", Rebirth.Commit(v, 0, 1, "r0").Why, "Expansion")
	v.Expansion = nil
	v.Undecided = { Items = {} }
	t.eq("blocked: open question", Rebirth.Commit(v, 0, 1, "r0").Why, "Death")
	v.Undecided = nil
	t.eq("an old page", Rebirth.Commit(v, 1, 1, "r0").Why, "Changed")
	t.eq("no request id", Rebirth.Commit(v, 0, 1, nil).Why, "Changed")
	t.eq("nothing was touched", v.Money .. " " .. v.SettlementLevel, "5000000 4")
	local done = Rebirth.Commit(v, 0, 77, "r1")
	t.ok("reborn", done.Ok, done.Reason)
	t.eq("count", v.Rebirths, 1)
	t.eq("level and money", v.SettlementLevel .. " " .. v.Money, "0 0")
	for _, name in { "Bank", "BankLog", "Dirty", "Counting", "Expansion", "Quote" } do
		t.eq(name .. " is gone", v[name], nil)
	end
	for _, name in { "Unlocked", "Stash", "Vehicles", "Recovery", "Base", "Mags", "Loose", "VestWear" } do
		t.eq(name .. " is empty", next(v[name]), nil)
	end
	t.eq("only tickets are left in the bag", v.Inventory.SS645, 3)
	v.Inventory.SS645 = nil
	t.eq("nothing else", next(v.Inventory), nil)
	t.eq("used beginner deaths stay used", v.Deaths.Used, 3)
	t.eq("settings", v.AutoProtect, false)
	t.eq("clan", v.Clan.Id, "c1")
	t.eq("purchases", v.Purchases.r1, true)
	t.eq("season", v.Season01.Claimed, 2)
	t.eq("lifetime history", v.Stats.Robberies, 3)
	t.eq("own layout", v.Layouts["1"].Name, "Castle")
	t.eq("automatic layout", v.Layouts.auto.Name .. " " .. #v.Layouts.auto.Items, "Before Rebirth 1 1")
	t.eq("an unknown field is put aside", v.Mystery == nil and v.Archive.Mystery.Kept, "somewhere")
	t.eq("one token", Perks.Tokens(v), 1)
	local again = Rebirth.Commit(v, 0, 78, "r1")
	t.ok("the same request does nothing", again.Again and v.Rebirths == 1)
	t.eq("a late second click", Rebirth.Commit(v, 0, 78, "r2").Why, "Changed")
	t.eq("the next one needs level 5", Rebirth.Commit(v, 1, 79, "r3").Why, "Level")
	-- rebuilding from the plan needs money and level again
	t.eq("no plot yet", Layouts.Quote(v, 0, "auto", 0, nil).Why, "Plot")
	v.SettlementLevel = 1
	Build.Base(v)
	quote = Layouts.Quote(v, 1, "auto", 0, nil)
	t.eq("one piece in the plan", #quote.Status, 1)
	-- all ten in a row
	local cycle = veteran()
	for count = 0, 9 do
		cycle.SettlementLevel = Rebirth.Ceiling(count)
		local result = Rebirth.Commit(cycle, count, count, "ten" .. count)
		t.ok("Rebirth " .. count + 1, result.Ok, result.Reason)
	end
	cycle.SettlementLevel = 10
	t.eq("ten is the end", Rebirth.Commit(cycle, 10, 1, "eleven").Why, "Max")
	t.eq("ten tokens", Perks.Tokens(cycle), 10)
	-- tokens
	t.ok("spend", Rebirth.Spend(cycle, "Luck", 1, "k1").Ok)
	Rebirth.Spend(cycle, "Luck", 1, "k1")
	t.eq("once", Perks.Tokens(cycle), 9)
	t.eq("skipping a step", Rebirth.Spend(cycle, "Luck", 3, "k2").Why, "Step")
	t.eq("no such branch", Rebirth.Spend(cycle, "Cheats", 1, "k3").Why, "Branch")
	for step = 2, 5 do
		Rebirth.Spend(cycle, "Luck", step, "l" .. step)
	end
	t.eq("five steps are the most", Rebirth.Spend(cycle, "Luck", 6, "l6").Why, "Max")
	t.eq("five left", Perks.Tokens(cycle), 5)
	t.eq("no token", Rebirth.Spend(profile(4), "Luck", 1, "n").Why, "Token")

	-- every field that a server script saves is named as kept or wiped
	local unnamed = {}
	local ok = pcall(function()
		for _, script_ in game:GetService("ServerScriptService").Server:GetDescendants() do
			if script_:IsA("LuaSourceContainer") and not script_.Name:find("Data$") and script_.Name ~= "WorldBuilder" and script_.Name ~= "MapBuilders" and script_.Name ~= "PalmTrees" then
				for name in script_.Source:gmatch("%f[%w]data%.([A-Z]%w+)") do
					if not Rebirth.Named(name) then
						unnamed[name] = script_.Name
					end
				end
			end
		end
	end)
	t.ok("sources can be read", ok)
	local list = {}
	for name, where in unnamed do
		table.insert(list, name .. " in " .. where)
	end
	t.eq("every saved field has a Rebirth rule", table.concat(list, ", "), "")

	-- Bonuses at 0, 1, 5 and 10 -------------------------------------------------------------
	for _, count in { 0, 1, 5, 10 } do
		local p = profile(4)
		p.Rebirths = count
		local points = { { Key = "a", Position = Vector3.new(1000, 0, 0) } }
		local zero = function()
			return 0
		end
		local pay = Jobs.Take(p, "courier", "Day", Vector3.zero, points, 0, zero).Contract.Stops[1].Pay
		local grow = Farm.GrowSeconds({}, Registry.ById.SS526, Perks.Speed(p))
		local count_ = Counting.Station(p, 4, "Motel", 0)
		t.eq("pay at R" .. count, pay, math.floor((480 + 500) * (1 + 0.25 * count)))
		t.eq("growth at R" .. count, grow, math.floor(600 / (1 + 0.1 * count)))
		t.ok("counting never takes zero time at R" .. count, count_.Seconds > 60, count_.Seconds)
		t.eq("the fee is never touched at R" .. count, count_.Fee, Rules.Counting.Fee[1])
		t.eq("creature slots at R" .. count, Build.Budget(p, 4, "farm"), Rules.Plot.Creatures[4] + count)
		t.note(string.format("R%d: courier stop %d, sprout %d s, 25k count %d s, building x%.2f, keys x%.2f", count, pay, grow, count_.Seconds, Perks.BuildSpeed(p), Perks.Keys(p)))
	end
	-- the key bonus raises keys and decoders only
	local function share(luck)
		local rng, hits, total = Random.new(7), 0, 40000
		for _ = 1, total do
			local item = Registry.ById[LootTables.Pick(LootTables.Odds.Safe, "Safe", rng, luck)]
			if item.Role == "key" or item.Decoder then
				hits += 1
			end
		end
		return hits / total
	end
	local plain, lucky = share(1), share(1.5)
	t.ok("keys and decoders are half as likely again", lucky / plain > 1.35 and lucky / plain < 1.6, lucky / plain)
	t.note(string.format("keys and decoders in a safe: %.2f%% at R0, %.2f%% at R10", plain * 100, lucky * 100))
	local again_ = profile(0, 1e6)
	again_.Rebirths = 6
	t.eq("the first title costs the same after six Rebirths", Titles.Quote(again_, 0).Price, 50000)
end
