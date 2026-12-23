--!strict
-- Missions, achievements, collection, first steps, settings and saved outfits.
local Shared = game:GetService("ReplicatedStorage").Shared
local Registry = require(Shared.Items.Registry)
local Bag = require(Shared.Items.Bag)
local Preferences = require(Shared.Preferences)
local Rules = require(Shared.Rules)
local Core = game:GetService("ServerScriptService").Server.Core
local Guide = require(Core.Guide)
local Migration = require(Core.Migration)
local Missions = require(Core.Missions)
local Presets = require(Core.Presets)
local Rebirth = require(Core.Rebirth)

return function(t: any)
	local function profile(items: any?): any
		local data = { Money = 0, SettlementLevel = 0, Rebirths = 0, Inventory = items or {}, Unlocked = {}, Base = {}, Loadout = { Quick = {}, Pocket = {} } } :: any
		Migration.Run(data)
		return data
	end
	local DAY = 86400
	local monday = 20000 * DAY
	while Missions.Week(monday) == Missions.Week(monday - DAY) do
		monday += DAY
	end
	t.eq("weeks begin on Monday", os.date("!%A", monday), "Monday")

	-- Missions -------------------------------------------------------------------------------------------
	local ids, xp = {}, 0
	for _, set in { Rules.Missions.Daily, Rules.Missions.Weekly } do
		for _, group in set.Groups do
			for _, mission in set[group] do
				t.ok("one id each: " .. mission.Id, not ids[mission.Id] and mission.Count > 0 and mission.XP > 0)
				ids[mission.Id] = true
			end
		end
	end
	local data = profile()
	local record = Missions.Of(data, 77, monday)
	t.eq("three a day", #record.Daily, 3)
	t.eq("three a week", #record.Weekly, 3)
	for user = 1, 60 do
		local fresh = profile()
		for _, entry in Missions.Of(fresh, user, monday).Daily do
			t.ok("nothing that needs a title", (Missions.ById[entry.Id].Level or 0) == 0)
		end
	end
	local other = profile()
	Missions.Of(other, 77, monday)
	t.eq("the same account gets the same missions", other.Missions.Daily[2].Id, record.Daily[2].Id)
	local seen = {}
	for day = 0, 13 do
		local fresh = profile()
		seen[Missions.Of(fresh, 77, monday + day * DAY).Daily[1].Id] = true
	end
	local kinds = 0
	for _ in seen do
		kinds += 1
	end
	t.ok("they change from day to day", kinds >= 2)

	data.Missions.Daily = { { Id = "d_jobs", Have = 0 }, { Id = "d_drawers", Have = 0 }, { Id = "d_exits", Have = 0 } }
	data.Missions.Weekly = { { Id = "w_jobs", Have = 0 }, { Id = "w_places", Have = 0 }, { Id = "w_exits", Have = 0 } }
	t.eq("half way pays nothing", #Missions.Count(data, 77, monday, "Jobs", 1), 0)
	local done = Missions.Count(data, 77, monday, "Jobs", 1)
	t.eq("the second one finishes it", #done, 1)
	t.eq("with its XP", done[1].XP, Missions.ById.d_jobs.XP)
	t.eq("only once", #Missions.Count(data, 77, monday, "Jobs", 5), 0)
	t.eq("the week counts along", data.Missions.Weekly[1].Have, 7)
	Missions.Count(data, 77, monday, "Drawers", 8)
	Missions.Count(data, 77, monday, "Exits", 1)
	done = Missions.Count(data, 77, monday, "Exits", 1)
	t.eq("the last one brings the bonus", #done, 2)
	t.eq("bonus", done[2].Kind, "Bonus")
	t.eq("the bonus comes once", #Missions.Count(data, 77, monday, "Exits", 1), 0)
	t.eq("nothing for nothing", #Missions.Count(data, 77, monday, "Jobs", 0), 0)
	t.eq("nor for less", #Missions.Count(data, 77, monday, "Jobs", -5), 0)
	t.eq("nor for not a number", #Missions.Count(data, 77, monday, "Jobs", 0 / 0), 0)

	local first = Missions.Count(data, 77, monday, "Heists", 1, "bank")
	t.eq("first vault", first[1] and first[1].Id, "vault")
	Missions.Count(data, 77, monday, "Heists", 1, "bank")
	t.eq("the same place counts once a week", data.Missions.Weekly[2].Have, 1)
	Missions.Count(data, 77, monday, "Heists", 1, "casino")
	done = Missions.Count(data, 77, monday, "Heists", 1, "club")
	t.eq("three places", done[1] and done[1].Id, "w_places")
	Missions.Of(data, 77, monday + 7 * DAY)
	t.eq("a new week", data.Missions.WeekSeen, nil)
	for index, kind in { "station", "exchange", "hotel", "museum" } do
		done = Missions.Count(data, 77, monday + 7 * DAY, "Heists", 1, kind)
	end
	local tour = false
	for _, entry in done do
		tour = tour or entry.Id == "tour"
	end
	t.ok("seven places over two weeks", tour)
	local before = data.Missions.Day
	Missions.Of(data, 77, monday)
	t.eq("a clock that runs backwards changes nothing", data.Missions.Day, before)

	-- swap
	local swapper = profile()
	Missions.Of(swapper, 5, monday)
	local night = swapper.Missions.Daily[2].Id
	local swap = Missions.Swap(swapper, 5, monday, night)
	t.ok("one free swap", swap.Ok)
	local calm = false
	for _, mission in Rules.Missions.Daily.Calm do
		calm = calm or mission.Id == swapper.Missions.Daily[2].Id
	end
	t.ok("to a calm one", calm)
	t.ok("not one that is already there", swapper.Missions.Daily[2].Id ~= swapper.Missions.Daily[1].Id)
	t.eq("only one a day", Missions.Swap(swapper, 5, monday, swapper.Missions.Daily[1].Id).Ok, false)
	t.ok("the week has its own", Missions.Swap(swapper, 5, monday, swapper.Missions.Weekly[2].Id).Ok)
	t.eq("unknown mission", Missions.Swap(swapper, 5, monday + DAY, "nope").Ok, false)
	t.eq("a table is no id", Missions.Swap(swapper, 5, monday + DAY, {}).Ok, false)

	-- a week of a careful player: how much of the season the missions bring
	for _, group in Rules.Missions.Daily.Groups do
		local sum = 0
		for _, mission in Rules.Missions.Daily[group] do
			sum += mission.XP
		end
		xp += sum / #Rules.Missions.Daily[group] * 5
	end
	xp += Rules.Missions.Bonus * 5
	for _, group in Rules.Missions.Weekly.Groups do
		local sum = 0
		for _, mission in Rules.Missions.Weekly[group] do
			sum += mission.XP
		end
		xp += sum / #Rules.Missions.Weekly[group] * 0.7
	end
	local need = Rules.Season.Levels * Rules.Season.XP + Rules.Season.Grow * Rules.Season.Levels * (Rules.Season.Levels - 1) / 2
	local weekly = xp + 5 * 45 * 10 + 300 -- five evenings of 45 minutes and a few jobs or heists
	t.note(string.format("season: %d XP a week with five evenings, %d of them from missions; 50 levels take %.1f weeks", weekly, xp, need / weekly))
	t.ok("the season takes five to nine weeks", need / weekly > 5 and need / weekly < 9)

	-- achievements that look at the account
	local rich = profile()
	Missions.Of(rich, 1, monday)
	t.eq("nothing yet", #Missions.Achieve(rich, monday), 0)
	rich.Money, rich.Bank, rich.SettlementLevel = 600000, 400000, 1
	local got = {}
	for _, entry in Missions.Achieve(rich, monday) do
		got[entry.Id] = true
	end
	t.ok("millionaire with the bank", got.million and got.home)
	t.eq("once", #Missions.Achieve(rich, monday), 0)
	local count = 0
	for _, item in Registry.Items do
		if count < 150 and item.State == "live" then
			count += if Missions.Discover(rich, item.Id) then 1 else 0
		end
	end
	t.eq("an item is new once", Missions.Discover(rich, Registry.Items[1].Id) and Registry.Items[1].State == "live", false)
	t.eq("collector", Missions.Achieve(rich, monday)[1].Id, "collector")
	local live = 0
	for _, item in Registry.Items do
		live += if item.State == "live" then 1 else 0
	end
	t.ok("there are enough items to find", live >= 200)

	-- First steps -----------------------------------------------------------------------------------------
	local newbie = profile()
	local step, number = Guide.Next(newbie)
	t.eq("it begins at the first step", step and step.Id, "pick")
	t.eq("number one", number, 1)
	t.eq("a later step counts too", #Guide.Count(newbie, "Jobs"), 1)
	t.eq("but once", #Guide.Count(newbie, "Jobs"), 0)
	Guide.Count(newbie, "Picked")
	t.eq("the next open one", (Guide.Next(newbie) :: any).Id, "search")
	Guide.Replay(newbie)
	t.eq("a replay starts over", (Guide.Next(newbie) :: any).Id, "pick")
	t.eq("without a second reward", Guide.Count(newbie, "Picked")[1].XP, 0)
	Guide.Skip(newbie)
	t.eq("skipped", Guide.Next(newbie), nil)
	t.eq("and silent", #Guide.Count(newbie, "Searched"), 0)
	local veteran = profile()
	veteran.SettlementLevel = 3
	t.eq("an old save is not bothered", Guide.Next(veteran), nil)
	local fresh = profile()
	for _, entry in Rules.Guide do
		Guide.Count(fresh, entry.Goal)
	end
	t.eq("the end", Guide.Next(fresh), nil)

	-- Settings --------------------------------------------------------------------------------------------
	local defaults = Preferences.Defaults()
	t.eq("the approved field of view", defaults.Fov, 77)
	t.eq("the approved speed", defaults.Look, 100)
	local clean = Preferences.Clean({ Fov = 1000, Look = -5, Aim = 0 / 0, InvertY = "yes", Scale = 103, Extra = true })
	t.eq("too much", clean.Fov, 92)
	t.eq("too little", clean.Look, 20)
	t.eq("not a number", clean.Aim, 100)
	t.eq("wrong kind", clean.InvertY, false)
	t.eq("a full step", clean.Scale, 105)
	t.eq("nothing unknown", clean.Extra, nil)
	t.eq("no table at all", Preferences.Clean("x").Fov, 77)

	-- Saved outfits ---------------------------------------------------------------------------------------
	t.eq("five outfits", #Rules.Presets, 5)
	local wearer = profile({ AssaultRifle = 1, Pistol = 1, SS502 = 1, SS420 = 1, Bandage = 3 })
	t.eq("nothing on", Presets.Save(wearer, "1").Why, "Empty")
	wearer.Loadout = { Weapon1 = "AssaultRifle", Weapon2 = "Pistol", Armor = "SS502", Backpack = "SS420", Quick = { ["1"] = "Bandage" }, Pocket = {} }
	t.ok("saved", Presets.Save(wearer, "3").Ok)
	t.eq("its name", wearer.Presets["3"].Name, "Bank")
	t.eq("a second time asks", Presets.Save(wearer, "3").Why, "Confirm")
	t.ok("and then replaces", Presets.Save(wearer, "3", true).Ok)
	for _, bad in { "0", "6", "1.0", "x", 3, {} } :: { any } do
		t.eq("no such outfit", Presets.Save(wearer, bad).Why, "Slot")
	end
	wearer.Loadout = { Backpack = "SS420", Quick = {}, Pocket = {} }
	local worn = Presets.Apply(wearer, "3")
	t.ok("put on again", worn.Ok and worn.Missing == 0)
	t.eq("both weapons", wearer.Loadout.Weapon1 .. wearer.Loadout.Weapon2, "AssaultRiflePistol")
	t.eq("the hotbar", wearer.Loadout.Quick["1"], "Bandage")
	t.eq("nothing was made", wearer.Inventory.AssaultRifle, 1)
	wearer.Inventory.AssaultRifle = nil
	worn = Presets.Apply(wearer, "3")
	t.eq("one piece is missing", worn.Missing, 1)
	t.eq("its place is empty", wearer.Loadout.Weapon1, nil)
	t.eq("the rest is on", wearer.Loadout.Weapon2, "Pistol")

	local quote = Presets.Quote(wearer, "3")
	local rifle: any, bandage: any = nil, nil
	for _, line in quote.Lines do
		if line.Id == "AssaultRifle" then
			rifle = line
		elseif line.Id == "Bandage" then
			bandage = line
		end
	end
	t.eq("the rifle is missing", rifle.Missing, 1)
	t.eq("a pack of three bandages", bandage.Need, 3)
	t.eq("not researched, not for sale", rifle.Price, nil)
	t.eq("nothing to pay", quote.Total, 0)
	t.eq("nothing to buy", Presets.Buy(wearer, "3", 0, "p1").Why, "Nothing")
	local item = Registry.ById.AssaultRifle
	wearer.SettlementLevel, wearer.Unlocked.AssaultRifle = math.max(item.Level, 1), true
	wearer.Inventory.Bandage = 1
	wearer.Unlocked.Bandage = true
	quote = Presets.Quote(wearer, "3")
	local price = item.Price + 2 * Registry.ById.Bandage.Price
	t.eq("the exact sum", quote.Total, price)
	wearer.Money = price - 1
	t.eq("one dollar short", Presets.Buy(wearer, "3", price, "p2").Why, "Money")
	t.eq("nothing was taken", wearer.Money, price - 1)
	wearer.Money = price + 50
	t.eq("another price", Presets.Buy(wearer, "3", price - 5, "p3").Why, "Price")
	local bought = Presets.Buy(wearer, "3", price, "p4")
	t.ok("bought", bought.Ok and bought.Count == 3)
	t.eq("paid once", wearer.Money, 50)
	t.ok("the answer of a repeated request", Presets.Buy(wearer, "3", price, "p4").Again)
	t.eq("one rifle", wearer.Inventory.AssaultRifle, 1)
	t.eq("three bandages", wearer.Inventory.Bandage, 3)
	t.eq("complete", Presets.Apply(wearer, "3").Missing, 0)

	-- all or nothing: the first vest finds the free armor slot, the second one no room
	local packed = profile({})
	packed.SettlementLevel, packed.Money = 9, 1e7
	packed.Unlocked.SS502, packed.Unlocked.SS503 = true, true
	packed.Presets = { ["1"] = { Name = "Full", Slots = { Armor = "SS502" }, Quick = {}, Patch = { ["1"] = "SS503" }, Count = {} } }
	local filler: string? = nil
	for _, entry in Registry.Items do
		if entry.Width == 1 and entry.Height == 1 and entry.Stack == 1 and entry.State == "live" and entry.Place == "Bag" and not Bag.SlotOf(entry.Id) then
			filler = entry.Id
			break
		end
	end
	t.ok("something small to fill the bag with", filler ~= nil)
	while filler and Bag.TryAdd(packed, filler, 1) do
		packed.Inventory[filler] = (packed.Inventory[filler] or 0) + 1
	end
	local both = Presets.Quote(packed, "1")
	t.eq("two vests to buy", both.Buys, 2)
	local result = Presets.Buy(packed, "1", both.Total, "p5")
	t.eq("no room", result.Why, "Space")
	t.eq("no money left the purse", packed.Money, 1e7)
	t.eq("no piece came", packed.Inventory.SS502, nil)
	t.eq("nothing was put on", packed.Loadout.Armor, nil)
	packed.Inventory[filler :: string] = nil
	t.ok("with room it works", Presets.Buy(packed, "1", both.Total, "p6").Ok)
	t.eq("both came", (packed.Inventory.SS502 or 0) + (packed.Inventory.SS503 or 0), 2)
	t.eq("for the exact sum", packed.Money, 1e7 - both.Total)

	-- what a Rebirth keeps
	local keep = {}
	for _, name in Rebirth.Keep do
		keep[name] = true
	end
	for _, name in { "Missions", "Presets", "Settings", "Tutorial", "Index" } do
		t.ok("a Rebirth keeps " .. name, keep[name])
	end
end
