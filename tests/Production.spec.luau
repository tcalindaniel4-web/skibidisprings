--!strict
local Shared = game:GetService("ReplicatedStorage").Shared
local Registry = require(Shared.Items.Registry)
local Rules = require(Shared.Rules)
local Core = game:GetService("ServerScriptService").Server.Core
local Build = require(Core.Build)
local Farm = require(Core.Farm)
local Works = require(Core.Works)
local Migration = require(Core.Migration)

return function(t: any)
	local function profile(level: number, money: number?): any
		local data = { Money = money or 0, SettlementLevel = level, Rebirths = 0, Inventory = {}, Unlocked = {}, Base = {} } :: any
		Migration.Run(data)
		Build.Base(data)
		return data
	end
	local function never(): number
		return 0.999
	end
	local function always(): number
		return 0
	end
	local NOW = 1e6

	local data = profile(10, 1e9)
	data.Stash.SS565 = 2
	local bed = Build.Place(data, 10, "farm1", 8, 5, 0, 0, "a").Key
	t.eq("legendary sprout in a starter planter", Farm.Plant(data, bed, "SS530", NOW, 0).Why, "Tier")
	t.eq("a vest does not grow", Farm.Plant(data, bed, "SS502", NOW, 0).Why, "Sprout")
	t.ok("banana sprout", Farm.Plant(data, bed, "SS526", NOW, 0).Ok)
	t.eq("a second one", Farm.Plant(data, bed, "SS526", NOW, 0).Why, "Taken")
	Farm.Settle(data, NOW, 599, never)
	t.eq("not ripe at 9:59", Farm.Collect(data, bed, NOW, 599, never).Why, "Empty")
	Farm.Settle(data, NOW, 600, never)
	t.eq("one harvest at 10:00", #data.Base.Placed[bed].P.V, 1)
	-- rack of one: the next one ripens and then waits, nothing piles up
	Farm.Settle(data, NOW, 100000, never)
	t.eq("rack holds one harvest", #data.Base.Placed[bed].P.V, 1)
	t.eq("two harvests left", data.Base.Placed[bed].P.H, 2)
	t.eq("a full station cannot be stored", Build.Store(data, bed).Why, "InUse")
	local got = Farm.Collect(data, bed, NOW, 100000, never)
	t.eq("one jar", got.Got.SS538, 1)
	t.eq("the waiting harvest moved up", #data.Base.Placed[bed].P.V, 1)
	t.eq("last growth starts now", data.Base.Placed[bed].P.A, 100000)
	Farm.Collect(data, bed, NOW, 100001, never)
	Farm.Settle(data, NOW, 100600, never)
	Farm.Collect(data, bed, NOW, 100600, never)
	t.eq("three harvests, three jars", data.Inventory.SS538, 3)
	t.eq("the plant is finished", data.Base.Placed[bed].P, nil)

	-- tracks: level gates, price, packs at steps 1, 4 and 8
	t.eq("lamp step 1 level", Farm.StepLevel("lamp", 1), 2)
	t.eq("lamp step 10 level", Farm.StepLevel("lamp", 10), 6)
	t.eq("rack step 10 level", Farm.StepLevel("rack", 10), 4)
	t.eq("fertilizer step 10 level", Farm.StepLevel("fertilizer", 10), 7)
	t.eq("antenna step 10 level", Farm.StepLevel("antenna", 10), 8)
	t.eq("pot step 10 level", Farm.StepLevel("pot", 10), 5)
	t.eq("too early", Farm.Upgrade(data, 1, bed, "lamp", Farm.StepCost("lamp", 1), NOW, "t0").Why, "Level")
	t.eq("needs a bulb", Farm.Upgrade(data, 10, bed, "lamp", Farm.StepCost("lamp", 1), NOW, "t1").Why, "Parts")
	for _, track in Rules.Tracks :: any do
		data.Inventory[track.Item] = 3
	end
	local spent = 0
	for name in Rules.Tracks :: any do
		for step = 1, 10 do
			local cost = Farm.StepCost(name, step)
			local result = Farm.Upgrade(data, 10, bed, name, cost, NOW, name .. step)
			t.ok(name .. " step " .. step, result.Ok, result.Reason)
			spent += cost
		end
		t.eq(name .. " used three packs", data.Inventory[(Rules.Tracks :: any)[name].Item], nil)
	end
	t.eq("every step was paid once", 1e9 - data.Money, spent)
	t.note("all five tracks of one station cost " .. spent)
	t.eq("no eleventh step", Farm.Upgrade(data, 10, bed, "lamp", 0, NOW, "t11").Why, "Max")
	local entry = data.Base.Placed[bed]
	t.eq("half the time", Farm.GrowSeconds(entry, Registry.ById.SS526), 300)
	t.eq("five harvests in the rack", Farm.RackSize(entry), 5)

	Farm.Plant(data, bed, "SS526", NOW, 0)
	Farm.Settle(data, NOW, 900, always)
	t.eq("three stored harvests", #entry.P.V, 3)
	t.eq("six jars, doubled", entry.P.V[1].N, 12)
	t.eq("mutation sample", entry.P.V[1].M, "SS546")
	-- harvester: into the plot storage, never past the cold storage
	data.Stash.SS556 = 1
	t.ok("harvester bot", Build.Install(data, 10, bed, "SS556", NOW).Ok)
	Farm.Settle(data, NOW, 901, always)
	t.eq("two harvests fit into the storage", data.Stash.SS538, 24)
	t.eq("the third stays in the rack", #entry.P.V, 1)
	t.eq("mutations are stored too", data.Stash.SS546, 2)
	data.Inventory = {}
	Farm.Collect(data, bed, NOW, 902, always)
	t.eq("jars in the bag", data.Inventory.SS538, 12)

	-- boost: once per growth
	Farm.Plant(data, bed, "SS526", NOW, 1000)
	t.eq("no mix", Farm.Boost(data, bed, 1000).Why, "Parts")
	data.Inventory.SS555 = 2
	t.ok("nutrient mix", Farm.Boost(data, bed, 1000).Ok)
	t.eq("only once", Farm.Boost(data, bed, 1000).Why, "Done")
	t.eq("one mix used", data.Inventory.SS555, 1)
	-- upgrades survive storing the station
	Farm.Clear(data, bed)
	data.Base.Placed[bed].P = nil
	t.ok("stored", Build.Store(data, bed).Ok)
	local again = Build.Place(data, 10, "farm1", 12, 9, 0, 0, "b").Key
	t.eq("its steps came along", data.Base.Placed[again].Tr.lamp, 10)

	-- machines
	data = profile(10, 1e9)
	data.Stash.Lab1, data.Stash.SS083, data.Stash.CargoBench = 1, 1, 1
	local lab = Build.Place(data, 10, "aura1", 5, 5, 0, 0, "l").Key
	local press = Build.Place(data, 10, "assembler", 10, 5, 0, 0, "m").Key
	local bench = Build.Place(data, 10, "cargobench", 20, 5, 0, 0, "n").Key
	t.eq("no battery", Works.Start(data, 10, lab, "orbs3", NOW, 0, "w1", nil, never).Why, "Input")
	local run = Works.Start(data, 10, lab, "orbs3", NOW, 0, "w2", "SS534", never)
	t.ok("battery from the hands", run.Ok and run.UsedHeld, run.Reason)
	t.eq("the same request does not take it twice", Works.Start(data, 10, lab, "orbs3", NOW, 0, "w2", "SS534", never).UsedHeld, nil)
	t.eq("one job at a time", Works.Start(data, 10, lab, "orbs3", NOW, 0, "w3", "SS534", never).Why, "Running")
	t.eq("wrong machine", Works.Start(data, 10, press, "orbs3", NOW, 0, "w4", "SS534", never).Why, "Recipe")
	Works.Settle(data, 839)
	t.eq("not finished", Works.Collect(data, lab).Why, "Empty")
	Works.Settle(data, 840)
	t.eq("a running or full machine cannot be stored", Build.Store(data, lab).Why, "InUse")
	t.eq("seven orbs", Works.Collect(data, lab).Got.SS543, 7)
	t.eq("only once", Works.Collect(data, lab).Why, "Empty")
	data.Inventory.SS543 = 6
	data.Stash.SS543 = 5
	t.ok("ten orbs from bag and storage", Works.Start(data, 10, press, "core", NOW, 0, "w5", nil, never).Ok)
	t.eq("three orbs left", (data.Inventory.SS543 or 0) + (data.Stash.SS543 or 0), 3)
	Works.Settle(data, 1e5)
	t.eq("a core", Works.Collect(data, press).Got.SS544, 1)
	data.Inventory.SS544 = 3
	data.Inventory.SS560 = 1
	Works.Start(data, 10, bench, "auracrate", NOW, 0, "w6", nil, never)
	Works.Settle(data, 1e5)
	t.eq("a crate for the world", Works.Collect(data, bench).Crates[1], "SS545")

	-- stolen crates: the outcome is worth what the catalogue promises and is fixed at the start
	local rng = Random.new(5)
	for id in Rules.CargoLoot :: any do
		local worth, low, high, pieces = 0, math.huge, 0, 0
		for _ = 1, 200 do
			local sum = 0
			for item, count in Works.Open(id, function()
				return rng:NextNumber()
			end) do
				sum += Registry.ById[item].Value * count
				pieces += count
			end
			worth += sum / 200
			low, high = math.min(low, sum), math.max(high, sum)
		end
		local want = Registry.ById[id].Process[1]
		t.ok(Registry.ById[id].Name .. " is worth it", worth <= want and worth >= want * 0.8, worth .. " of " .. want)
		t.note(string.format("%s: %d on average (%d to %d) of %d, %.1f pieces", id, worth, low, high, want, pieces / 200))
	end
	data.Stash.SS520 = 1
	t.ok("electronics crate", Works.Start(data, 10, bench, "openSS520", NOW, 0, "w7", nil, always).Ok)
	t.eq("crate used", data.Stash.SS520, nil)
end
