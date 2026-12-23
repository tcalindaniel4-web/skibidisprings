--!strict
local Shared = game:GetService("ReplicatedStorage").Shared
local Rules = require(Shared.Rules)
local Registry = require(Shared.Items.Registry)
local Bag = require(Shared.Items.Bag)
local Core = game:GetService("ServerScriptService").Server.Core
local Shift = require(Core.Shift)
local Alarm = require(Core.Alarm)
local Deaths = require(Core.Deaths)
local Fence = require(Core.Fence)
local Jobs = require(Core.Jobs)
local Migration = require(Core.Migration)

return function(t: any)
	local function profile(items: any?): any
		local data = { Money = 0, SettlementLevel = 1, Rebirths = 0, Inventory = items or {}, Unlocked = {}, Loadout = { Quick = {}, Pocket = {} } } :: any
		Migration.Run(data)
		return data
	end

	-- Shifts ------------------------------------------------------------------------
	local city = Shift.New()
	t.eq("no made-up shift", Shift.Ask(city, "Noon", "Criminal", 1).Why, "Mode")
	t.eq("no client table as a shift", Shift.Ask(city, {}, "Criminal", 1).Why, "Mode")
	t.eq("no police by day", Shift.Ask(city, "Day", "Police", 1).Why, "Role")
	t.eq("no crime by day", Shift.Ask(city, "Day", "Criminal", 1).Why, "Role")
	t.eq("squad of five", Shift.Ask(city, "Night", "Criminal", 5).Why, "Squad")
	local day = Shift.Ask(city, "Day", "Citizen", 1)
	local night = Shift.Ask(city, "Night", "Criminal", 1)
	-- Criminal Level climbs inside a visit
	t.eq("small finds count a little", Shift.Crime("Loot", 1000), 4)
	t.eq("one find is capped", Shift.Crime("Loot", 1e9), Rules.Crime.Most)
	t.eq("a heist", Shift.Crime("Heists", 1), 220)
	t.eq("honest work gives none", Shift.Crime("Jobs", 1), 0)
	do
		local level, xp = Shift.Climb(1, 90, 20, 5)
		t.eq("over the edge", level .. "/" .. xp, "2/10")
		level, xp = Shift.Climb(1, 0, 100 + 160 + 5, 5)
		t.eq("two at once", level .. "/" .. xp, "3/5")
		level, xp = Shift.Climb(4, 0, 9999, 5)
		t.eq("five is the end", level .. "/" .. xp, "5/0")
	end
	t.eq("an empty city takes any shift", day.Go .. night.Go, "EnterEnter")
	t.ok("first visitor", Shift.Enter(city, 1, day, 100).Ok)
	t.eq("the city is on the Day Shift", city.Mode, "Day")
	t.eq("night needs another city", Shift.Ask(city, "Night", "Criminal", 1).Go, "Transfer")
	t.eq("an old answer cannot change the shift", Shift.Enter(city, 2, night, 101).Why, "Mode")
	t.eq("not twice", Shift.Enter(city, 1, day, 101).Why, "Inside")
	t.ok("second visitor", Shift.Enter(city, 2, Shift.Ask(city, "Day", "Citizen", 1), 110).Ok)
	Shift.Note(city, 1, "Earned", 500)
	Shift.Note(city, 1, "Nonsense", 500)
	local visit = Shift.Leave(city, 1, 160)
	t.eq("summary", visit.Earned .. "/" .. visit.Seconds, "500/60")
	t.eq("leaving twice", Shift.Leave(city, 1, 161), nil)
	t.eq("still day for the others", city.Mode, "Day")
	Shift.Leave(city, 2, 170)
	t.eq("the empty city is free again", city.Mode, nil)
	for action, want in { PvP = false, StolenSales = false, Raids = false, Robbery = false, Police = false, Jobs = true, Bank = true } do
		t.eq("day: " .. action, Shift.Allows("Day", action), want)
		t.eq("night: " .. action, Shift.Allows("Night", action), not want)
	end
	t.eq("no shift allows nothing", Shift.Allows(nil, "Jobs"), false)

	-- Travel tickets: a failed trip changes nothing that belongs to the player
	local traveller = profile({ Bandage = 3 })
	traveller.Money = 777
	t.ok("ticket", Shift.Depart(traveller, "City", night, 1000, "k1").Ok)
	t.eq("one trip at a time", Shift.Depart(traveller, "City", night, 1001, "k2").Why, "Busy")
	Shift.Stay(traveller)
	t.eq("after a failed teleport", traveller.Money .. "/" .. traveller.Inventory.Bandage .. "/" .. tostring(traveller.Ticket), "777/3/nil")
	Shift.Depart(traveller, "City", night, 1000, "k3")
	t.eq("foreign ticket", Shift.Arrive(traveller, "k1", 1005).Why, "Ticket")
	Shift.Depart(traveller, "City", night, 1000, "k4")
	t.eq("late ticket", Shift.Arrive(traveller, "k4", 1200).Why, "Late")
	Shift.Depart(traveller, "City", night, 1000, "k5")
	t.eq("arrival", Shift.Arrive(traveller, "k5", 1010).Role, "Criminal")
	t.eq("a ticket works once", Shift.Arrive(traveller, "k5", 1011).Why, "Ticket")

	-- Alarm ---------------------------------------------------------------------------
	for name in Alarm.Exempt do
		t.eq("no box: " .. name, Alarm.New("x", name, "store"), nil)
	end
	local function box(): any
		return Alarm.New("h1", "Family Home 01", "home")
	end
	local b = box()
	t.eq("first entry", Alarm.Enter(b, 1, 50), "Started")
	t.eq("shared clock", Alarm.Left(b, 54), 6)
	t.eq("second entry", Alarm.Enter(b, 2, 55), "Known")
	t.eq("the clock does not start again", Alarm.Left(b, 55), 5)
	t.eq("not yet", Alarm.Tick(b, 59.9), nil)
	t.eq("dispatch", Alarm.Tick(b, 60), "Dispatch")
	t.eq("only once", Alarm.Tick(b, 60.1), nil)
	t.eq("too late for the box", Alarm.Work(b, 1, 61, math.random).Why, "Late")
	t.eq("siren ends", Alarm.Tick(b, 60 + Rules.Alarm.Siren), "Silent")
	t.eq("siren ends once", Alarm.Tick(b, 61 + Rules.Alarm.Siren), nil)
	Alarm.Reset(b)
	t.eq("next incident", Alarm.Enter(b, 1, 200), "Started")

	b = box()
	local zero = function()
		return 0.5
	end
	local work = Alarm.Work(b, 1, 10, zero)
	t.eq("three rounds", #work.Zones, 3)
	t.eq("one at a time", Alarm.Work(b, 2, 10, zero).Why, "Busy")
	t.eq("a stranger cannot press", Alarm.Press(b, 2, 10, 10).Why, "Closed")
	local good = work.Zones[1] * work.Period
	t.eq("wrong moment", Alarm.Press(b, 1, 10 + good + 0.5, 10 + good + 0.5).Why, "Miss")
	t.ok("round 1", Alarm.Press(b, 1, 10 + good + work.Period, 10 + good + work.Period).Ok)
	t.eq("double press", Alarm.Press(b, 1, 10 + good + work.Period + 0.1, 10 + good + work.Period + 0.1).Why, "Fast")
	t.ok("round 2", Alarm.Press(b, 1, 10 + good + 2 * work.Period, 10 + good + 2 * work.Period + 0.1).Ok)
	t.ok("round 3", Alarm.Press(b, 1, 10 + good + 3 * work.Period, 10 + good + 3 * work.Period).Done)
	t.eq("quiet entry", Alarm.Enter(b, 1, 30), "Quiet")
	t.eq("no dispatch", Alarm.Tick(b, 90), nil)
	b = box()
	Alarm.Enter(b, 1, 100)
	Alarm.Work(b, 1, 101, zero)
	t.eq("a claimed time far in the past does not count", Alarm.Press(b, 1, 101 + good, 101 + good + 0.6).Why, "Miss")
	Alarm.Stop(b, 1)
	t.ok("box is free again", Alarm.Work(b, 2, 104, zero).Ok)

	local wanted = {} :: any
	t.eq("home", Alarm.Raise(wanted, "home", 10), 1)
	t.eq("home again", Alarm.Raise(wanted, "home", 11), 2)
	t.eq("heist", Alarm.Raise(wanted, "heist", 12), 4)
	t.eq("unknown crime", Alarm.Raise(wanted, "sneeze", 12), 4)
	t.eq("top", Alarm.Raise(wanted, "heist", 13) + Alarm.Raise(wanted, "heist", 14), 10)
	t.eq("in sight", Alarm.Cool(wanted, 90, true), 5)
	t.eq("hiding", Alarm.Cool(wanted, 90 + Rules.WantedCool, false), 4)

	-- Safe Patch ------------------------------------------------------------------------
	local patch = profile({ Bandage = 2, AssaultRifle = 1, MiniDrill = 1, SS001 = 1 })
	local loadout = Bag.Loadout(patch)
	t.eq("a drill is too tall", Bag.PatchSpot(loadout, "MiniDrill"), nil)
	t.eq("a bandage fits", Bag.PatchSpot(loadout, "Bandage"), 1)
	loadout.Pocket["1"] = "Bandage"
	t.eq("next free cell", Bag.PatchSpot(loadout, "SS001"), Bag.PatchWidth("SS001") and 2)
	t.eq("a taken cell", Bag.PatchSpot(loadout, "SS001", 1), nil)
	t.eq("Dirty Cash stays out", Bag.PatchSpot(loadout, "SS567"), nil)
	loadout.Pocket["6"] = "BagSchool"
	patch.Inventory.BagSchool = 1
	t.eq("a two-cell item over the edge", Bag.Fits(patch, loadout), false)
	loadout.Pocket["6"] = nil

	-- Deaths ----------------------------------------------------------------------------
	local function loaded(): any
		local data = profile()
		data.Inventory = { AssaultRifle = 1, SS504 = 1, BagHeist = 1, Bandage = 4, MiniDrill = 2, SS567 = 3, SS001 = 1, AmmoMedium = 2 }
		data.Loadout = { Weapon1 = "AssaultRifle", Armor = "SS504", Backpack = "BagHeist", Quick = {}, Pocket = {} }
		data.Dirty, data.Money, data.Bank = 900, 5000, 7000
		data.VestWear = { SS504 = 40 }
		data.Mags = { Weapon1 = { Id = "AssaultRifle", Rounds = 17 } }
		return data
	end
	local NIGHT = { Mode = "Night", Place = "City", Reason = "Combat" }
	local data = loaded()
	for _, reason in { "Reset", "Travel", "Tutorial", "Admin", "Rebirth", "SafeZone" } do
		t.eq("free: " .. reason, Deaths.Die(data, { Mode = "Night", Place = "City", Reason = reason }, 1, "r" .. reason).Kind, "Safe")
	end
	t.eq("day accident", Deaths.Die(data, { Mode = "Day", Place = "City", Reason = "Combat" }, 1, "day").Kind, "Safe")
	t.eq("motel", Deaths.Die(data, { Mode = "Night", Place = "Motel", Reason = "Combat" }, 1, "motel").Kind, "Safe")
	t.eq("nothing was used up", Deaths.Left(data), 3)
	for index = 1, 3 do
		data.Dirty = 100
		local result = Deaths.Die(data, NIGHT, 10, "d" .. index)
		t.eq("protected " .. index, result.Kind .. result.Left, "Protected" .. 3 - index)
		t.eq("loose cash drops " .. index, result.Cash, 100)
	end
	t.eq("gear stays", data.Loadout.Weapon1 .. data.Loadout.Armor .. data.Loadout.Backpack, "AssaultRifleSS504BagHeist")
	t.eq("bag stays", data.Inventory.MiniDrill .. "/" .. data.Inventory.Bandage, "2/4")
	t.eq("cash bundles do not", data.Inventory.SS567, nil)
	t.eq("clean money and bank", data.Money .. "/" .. data.Bank, "5000/7000")
	t.eq("the same death again", Deaths.Die(data, NIGHT, 10, "d3").Left, 0)
	Migration.Run(data)
	t.eq("loading a save never refreshes them", Deaths.Left(data), 0)

	-- the fourth death, two free cells
	data.Loadout.Pocket = { ["1"] = "Bandage", ["3"] = "SS001" }
	local result = Deaths.Die(data, NIGHT, 20, "d4")
	t.eq("fourth", result.Kind, "Lost")
	t.eq("free cell", data.Inventory.Bandage, 4)
	t.eq("no ticket: third cell is lost", data.Inventory.SS001, nil)
	t.eq("rifle lost", data.Inventory.AssaultRifle, nil)
	t.eq("slots are empty", tostring(data.Loadout.Weapon1) .. tostring(data.Loadout.Armor) .. tostring(data.Loadout.Backpack), "nilnilnil")
	local seen = {}
	for _, entry in result.Drop do
		seen[entry.Id] = entry
	end
	t.eq("wear travels with the vest", seen.SS504.Wear, 40)
	t.eq("rounds travel with the rifle", seen.AssaultRifle.Rounds, 17)
	t.eq("both drills", seen.MiniDrill.Count, 2)
	t.eq("bank and money stay", data.Money .. "/" .. data.Bank, "5000/7000")
	local again = Deaths.Die(data, NIGHT, 20, "d4")
	t.eq("repeated request", #again.Drop, #result.Drop)
	t.eq("nothing more is taken", data.Inventory.Bandage, 4)

	-- with a ticket
	local function late(tickets: number, auto: boolean?): any
		local d = loaded()
		d.Deaths = { Used = 3 }
		d.Inventory.SS645 = tickets
		d.AutoProtect = auto
		d.Loadout.Pocket = { ["1"] = "Bandage", ["3"] = "SS001" }
		return d
	end
	data = late(2, true)
	result = Deaths.Die(data, NIGHT, 30, "t1")
	t.eq("a ticket is used", tostring(result.Ticket) .. data.Inventory.SS645, "true1")
	t.eq("the other cells are kept", data.Inventory.SS001, 1)
	data = late(2, true)
	data.Loadout.Pocket = { ["1"] = "Bandage" }
	result = Deaths.Die(data, NIGHT, 30, "t2")
	t.eq("no ticket for nothing", tostring(result.Ticket) .. data.Inventory.SS645, "false2")
	data = late(1, false)
	result = Deaths.Die(data, NIGHT, 30, "t3")
	t.eq("asks", result.Kind .. result.Until, "Choose" .. 30 + Rules.Deaths.DecideSeconds)
	t.eq("held aside", tostring(data.Inventory.SS001) .. data.Inventory.SS645, "nil1")
	t.ok("yes", Deaths.Decide(data, true, 35).Saved)
	t.eq("saved for a ticket", data.Inventory.SS001 .. tostring(data.Inventory.SS645), "1nil")
	t.eq("answered once", Deaths.Decide(data, true, 36).Why, "Done")
	data = late(1, false)
	Deaths.Die(data, NIGHT, 30, "t4")
	result = Deaths.Decide(data, false, 40)
	t.eq("no: it falls into the bag", result.Drop[1].Id .. data.Inventory.SS645, "SS0011")
	data = late(1, false)
	Deaths.Die(data, NIGHT, 30, "t5")
	t.eq("an answer after the end", Deaths.Decide(data, true, 80).Saved, false)
	data = late(1, false)
	Deaths.Die(data, NIGHT, 30, "t6")
	t.ok("server stopped", Deaths.Recover(data))
	t.eq("items are back once", data.Inventory.SS001 .. tostring(Deaths.Recover(data)), "1false")
	-- an item over the border of free and paid cells is not free
	data = loaded()
	data.Deaths = { Used = 3 }
	data.Inventory.BagSchool = 1
	data.Loadout.Pocket = { ["2"] = "BagSchool" }
	t.eq("over the border", #Deaths.Patch(data), 0)
	Deaths.Die(data, NIGHT, 50, "b1")
	t.eq("over the border is lost", data.Inventory.BagSchool, nil)

	-- nothing appears or disappears
	local rng = Random.new(7)
	local ids = {}
	for _, item in Registry.Items do
		if item.Place == "Bag" then
			table.insert(ids, item.Id)
		end
	end
	local wrong = 0
	for round = 1, 400 do
		local d = profile()
		d.Deaths = { Used = 3 }
		d.AutoProtect = if rng:NextNumber() < 0.5 then false else true
		for _ = 1, 12 do
			local id = ids[rng:NextInteger(1, #ids)]
			local fits = Bag.TryAdd(d, id, 1, true)
			if fits then
				d.Inventory[id] = (d.Inventory[id] or 0) + 1
				d.Loadout = fits
				local spot = Bag.PatchSpot(d.Loadout, id)
				if spot and rng:NextNumber() < 0.4 and not Bag.PocketKey(d.Loadout, id) and d.Inventory[id] > Bag.Equipped(d.Loadout, id) then
					d.Loadout.Pocket[tostring(spot)] = id
				end
			end
		end
		if rng:NextNumber() < 0.6 then
			d.Inventory.SS645 = 2
		end
		local before = table.clone(d.Inventory)
		local r = Deaths.Die(d, NIGHT, 1, "z" .. round)
		local total: { [string]: number } = table.clone(d.Inventory)
		for _, entry in r.Drop do
			total[entry.Id] = (total[entry.Id] or 0) + entry.Count
		end
		if r.Kind == "Choose" then
			local answer = Deaths.Decide(d, rng:NextNumber() < 0.5, 2)
			total = table.clone(d.Inventory)
			for _, list in { r.Drop, answer.Drop } do
				for _, entry in list do
					total[entry.Id] = (total[entry.Id] or 0) + entry.Count
				end
			end
			if answer.Saved then
				total.SS645 = (total.SS645 or 0) + 1
			end
		elseif r.Ticket then
			total.SS645 = (total.SS645 or 0) + 1
		end
		for id, count in before do
			if total[id] ~= count then
				wrong += 1
			end
			total[id] = nil
		end
		if next(total) or not Bag.Fits(d, Bag.Loadout(d)) then
			wrong += 1
		end
		for _, page in Deaths.Pages(r.Drop, 30) do
			local list = {}
			for _, entry in page do
				table.insert(list, entry.Id)
			end
			local _, _, last = Bag.Pack(list)
			if last > 30 then
				wrong += 1
			end
		end
	end
	t.eq("400 random deaths keep every item exactly once", wrong, 0)

	-- Night sales -------------------------------------------------------------------------
	local fake = { Role = "valuable", Value = 100000 }
	t.eq("100,000 at level 2 on the best site", Fence.Price(fake, "Midnight", 2, 0), 52000)
	t.eq("the best offer there is", Fence.Price(fake, "Midnight", 5, 10), 88000)
	t.eq("without a bonus", Fence.Price(fake, "Sunset", 0, 0), 40000)
	t.eq("tools", Fence.Price({ Role = "tool", Value = 12000 }, "Midnight", 5, 10), 1200)
	local bought = 0
	for _, item in Registry.Items do
		if item.Price and item.Price > 0 and Fence.Refuses(item) == nil then
			if Fence.Price(item, "Midnight", 5, 10) * (item.Stack or 1) >= item.Price and Fence.Price(item, "Midnight", 5, 10) >= item.Price then
				bought += 1
				t.note("resale profit: " .. item.Id .. " " .. item.Price .. " -> " .. Fence.Price(item, "Midnight", 5, 10))
			end
		end
	end
	t.eq("nothing can be bought and sold for a profit", bought, 0)
	local seller = profile({ SS001 = 1, Bandage = 5, AssaultRifle = 1, SS567 = 1 })
	seller.Loadout.Weapon1 = "AssaultRifle"
	t.eq("closed by day", Fence.Quote(seller, { Bandage = 1 }, "Sunset", "Day", 0, 1, "q").Why, "Mode")
	t.eq("a worn rifle", Fence.Quote(seller, { AssaultRifle = 1 }, "Sunset", "Night", 0, 1, "q").Why, "Missing")
	t.eq("cash", Fence.Quote(seller, { SS567 = 1 }, "Sunset", "Night", 0, 1, "q").Why, "Refused")
	t.eq("half an item", Fence.Quote(seller, { Bandage = 0.5 }, "Sunset", "Night", 0, 1, "q").Why, "Items")
	t.eq("unknown site", Fence.Quote(seller, { Bandage = 1 }, "Moon", "Night", 0, 1, "q").Why, "Site")
	local quote = Fence.Quote(seller, { SS001 = 1, Bandage = 5 }, "Sunset", "Night", 1, 100, "q1").Quote
	t.eq("another buyer", Fence.Sell(seller, "q1", "Midnight", "Night", 101, "s0").Why, "Site")
	t.eq("nothing sold yet", seller.Inventory.Bandage, 5)
	local sold = Fence.Sell(seller, "q1", "Sunset", "Night", 101, "s1")
	t.eq("sold", sold.Amount, quote.Total)
	t.eq("goods are gone", seller.Inventory.Bandage, nil)
	t.eq("same request", Fence.Sell(seller, "q1", "Sunset", "Night", 102, "s1").Amount, quote.Total)
	t.eq("same quote, new request", Fence.Sell(seller, "q1", "Sunset", "Night", 102, "s2").Why, "Quote")
	local stack = Fence.Stack("c1", 1, sold.Amount, 101)
	local thief = profile()
	t.ok("somebody grabs it", Fence.Grab(stack, thief).Ok)
	t.eq("once", Fence.Grab(stack, seller).Why, "Gone")
	t.eq("Dirty Cash", thief.Dirty .. "/" .. thief.Money, sold.Amount .. "/0")
	Fence.Quote(seller, { AssaultRifle = 1 }, "Sunset", "Night", 1, 100, "q9")
	seller.Inventory.SS001 = 1
	Fence.Quote(seller, { SS001 = 1 }, "Sunset", "Night", 1, 100, "q2")
	t.eq("an old price", Fence.Sell(seller, "q2", "Sunset", "Night", 100 + Rules.Sales.QuoteSeconds + 1, "s3").Why, "Late")
	Fence.Quote(seller, { SS001 = 1 }, "Sunset", "Night", 1, 200, "q3")
	seller.Inventory.SS001 = nil
	t.eq("item used meanwhile", Fence.Sell(seller, "q3", "Sunset", "Night", 201, "s4").Why, "Missing")
	t.eq("statue at the harbor", Fence.Cargo(Registry.ById.SS523, "Sunset", 0, 0), 100000)

	-- Jobs --------------------------------------------------------------------------------
	local worker = profile()
	local points = {}
	for index = 1, 12 do
		table.insert(points, { Key = "p" .. index, Position = Vector3.new(index * 150, 0, (index % 3) * 200) })
	end
	local r = Random.new(3)
	local random = function()
		return r:NextNumber()
	end
	t.eq("no jobs at night", Jobs.Take(worker, "courier", "Night", Vector3.zero, points, 0, random).Why, "Mode")
	t.eq("level", Jobs.Take(worker, "freight", "Day", Vector3.zero, points, 0, random).Why, "Level")
	t.eq("unknown job", Jobs.Take(worker, "wizard", "Day", Vector3.zero, points, 0, random).Why, "Job")
	t.eq("no places", Jobs.Take(worker, "courier", "Day", Vector3.zero, {}, 0, random).Why, "Points")
	local contract = Jobs.Take(worker, "courier", "Day", Vector3.zero, points, 0, random).Contract
	t.eq("without the parcel", Jobs.Deliver(worker, contract, contract.Stops[1].Key, 100).Why, "Empty")
	t.ok("load", Jobs.Load(contract, 50).Ok)
	t.eq("one parcel", Jobs.Load(contract, 50).Why, "Loaded")
	t.eq("wrong door", Jobs.Deliver(worker, contract, "nowhere", 100).Why, "Stop")
	t.eq("teleport", Jobs.Deliver(worker, contract, contract.Stops[1].Key, 50.2).Why, "Fast")
	Jobs.Lose(contract)
	Jobs.Load(contract, 99.9)
	t.eq("a parcel picked up again keeps its time", contract.Since, 50)
	local paid = Jobs.Deliver(worker, contract, contract.Stops[1].Key, 100)
	t.eq("paid", worker.Money, paid.Pay)
	t.eq("paid once", Jobs.Deliver(worker, contract, contract.Stops[1].Key, 200).Why, "Empty")
	local now = 100
	while contract.Stops[contract.At] do
		Jobs.Load(contract, now)
		now += 60
		paid = Jobs.Deliver(worker, contract, contract.Stops[contract.At].Key, now)
	end
	t.ok("finished", paid.Done)
	t.eq("nothing left", Jobs.Load(contract, now).Why, "Loaded")
	-- from nothing to the first title
	worker = profile()
	local clock, contracts = 0, 0
	while worker.Money < 50000 and contracts < 200 do
		local c = Jobs.Take(worker, "courier", "Day", Vector3.zero, points, clock, random).Contract
		contracts += 1
		while c.Stops[c.At] do
			local drive = c.Stops[c.At].Distance / 45
			Jobs.Load(c, clock)
			clock += drive + 25 -- a careful drive in the starter car, getting in and out
			Jobs.Deliver(worker, c, c.Stops[c.At].Key, clock)
			clock += if c.Stops[c.At] then drive else 0 -- back for the next parcel
		end
		clock += 40
	end
	t.note(string.format("a broke player reaches $50,000 after %d courier contracts, %.0f minutes, job level %d", contracts, clock / 60, Jobs.Level(worker)))
	t.ok("the first title is reachable without a fight", worker.Money >= 50000 and clock < 2.5 * 3600, clock / 60)
	worker.Jobs.XP = 700
	contract = Jobs.Take(worker, "fragile", "Day", Vector3.zero, points, 0, random).Contract
	Jobs.Load(contract, 0)
	Jobs.Bump(contract)
	paid = Jobs.Deliver(worker, contract, contract.Stops[1].Key, 100)
	t.eq("one bump costs ten percent", paid.Pay, math.floor(contract.Stops[1].Pay * 0.9))
end
