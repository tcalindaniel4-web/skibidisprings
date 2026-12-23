--!strict
-- Balance: what an hour of each way to play brings, worked out with the real modules. The times, the risk and the
-- losses below are assumptions, not measurements: change them here after the first playtests and read the notes again.
return function(t: any)
	local Core = game:GetService("ServerScriptService").Server.Core
	local Shared = game:GetService("ReplicatedStorage").Shared
	local Config = require(Shared.Config)
	local Format = require(Shared.Format)
	local Rules = require(Shared.Rules)
	local Registry = require(Shared.Items.Registry)
	local LootTables = require(Shared.Items.LootTables)
	local Bag = require(Shared.Items.Bag)
	local Fence = require(Core.Fence)
	local Jobs = require(Core.Jobs)
	local Shift = require(Core.Shift)
	local Perks = require(Shared.Perks)
	local rng = Random.new(20261223)

	local ASSUME = {
		Walk = 16, -- seconds between two containers, doors included
		Reveal = 1.5, -- seconds per item
		Choose = 1, -- seconds per item that is taken
		Trip = 260, -- seconds to the city, to the buyer and home
		CarSpeed = 45, -- studs per second in traffic
	}
	local CONTAINERS = { Small = { 18, 5 }, Large = { 24, 7 }, Safe = { 24, 8 }, Vault = { 30, 10 } }
	local THEMES = { "Kitchen", "Bedroom", "Wardrobe", "Workshop", "Office", "Jewelry", "Medical" }

	local function search(kind: string): { string }
		local items = {}
		for _ = 1, rng:NextInteger(1, CONTAINERS[kind][2]) do
			table.insert(items, LootTables.Pick(LootTables.Odds[kind], if kind == "Safe" or kind == "Vault" then "Safe" else THEMES[rng:NextInteger(1, #THEMES)], rng))
		end
		return items
	end

	-- One night trip: search a route, keep the best things that fit, sell them or lose them.
	local function trip(style: any, rebirths: number): (number, number, any)
		local seconds, xp, found = ASSUME.Trip + style.Extra, 0, {}
		for kind, count in style.Route do
			for _ = 1, count do
				seconds += ASSUME.Walk
				for _, id in search(kind) do
					seconds += ASSUME.Reveal
					local item = Registry.ById[id]
					if not Fence.Refuses(item) then
						table.insert(found, id)
					end
				end
			end
		end
		local level = style.Level
		table.sort(found, function(a, b)
			return Fence.Price(Registry.ById[a], style.Site, 0, 0) / Bag.Area(a) > Fence.Price(Registry.ById[b], style.Site, 0, 0) / Bag.Area(b)
		end)
		local kept, value = {}, 0
		for _, id in found do
			table.insert(kept, id)
			local _, _, last = Bag.Pack(kept)
			if last > style.Slots then
				table.remove(kept)
			else
				seconds += ASSUME.Choose
				level, xp = Shift.Climb(level, xp, Shift.Crime("Loot", Registry.ById[id].Value), 5)
			end
		end
		for _, id in kept do
			value += Fence.Price(Registry.ById[id], style.Site, level, rebirths)
		end
		if rng:NextNumber() < style.Death then
			return 0, seconds, style.Loss
		end
		return value, seconds, style.Use
	end

	local function night(name: string?, style: any, rebirths: number): number
		local dirty, seconds, cost = 0, 0, 0
		local runs = if name then 400 else 150
		for index = 1, runs do
			local value, spent, loss = trip(style, rebirths)
			dirty += value
			seconds += spent
			cost += loss
			if index % 100 == 0 then
				task.wait()
			end
		end
		local hours = seconds / 3600
		local cap, minutes, fee = Rules.Counting.Cap[style.Land + 1], Rules.Counting.Minutes[style.Land + 1], Rules.Counting.Fee[style.Land + 1]
		local perHour = dirty / hours
		-- a station counts while its owner plays, faster after every Rebirth
		local room = cap * 60 / minutes * style.Stations * Perks.Speed({ Rebirths = rebirths, Perks = {} })
		local counted = math.min(perHour, room)
		local clean = counted * (1 - fee) - cost / hours
		if not name then
			return clean
		end
		t.note(string.format("%s: %.1f minutes a trip, %s dirty an hour, %s fee, %s gear, %s clean an hour (%s a minute)%s", name, seconds / runs / 60, Format.Money(perHour), Format.Money(counted * fee), Format.Money(cost / hours), Format.Money(clean), Format.Money(clean / 60),
			if perHour > room then string.format(", the counting stations hold it back (room for %s)", Format.Money(room)) else ""))
		return clean
	end

	-- by day: couriers with a random city
	local worker: any = { Money = 0, Rebirths = 0, Jobs = { XP = 0, Done = {} } }
	local points = {}
	for index = 1, 12 do
		table.insert(points, { Key = "p" .. index, Position = Vector3.new(index * 150, 0, (index % 3) * 200) })
	end
	local function day(id: string, limit: number): number
		local clock, start = 0, worker.Money
		while clock < limit do
			local answer = Jobs.Take(worker, id, "Day", Vector3.zero, points, clock, function()
				return rng:NextNumber()
			end)
			local c = answer.Contract
			while c.Stops[c.At] do
				local drive = c.Stops[c.At].Distance / ASSUME.CarSpeed
				Jobs.Load(c, clock)
				clock += drive + 25
				Jobs.Deliver(worker, c, c.Stops[c.At].Key, clock)
				clock += if c.Stops[c.At] then drive else 0
			end
			clock += 40
		end
		return (worker.Money - start) / clock * 3600
	end
	local first = day("courier", 3600)
	t.note("Day, new courier: " .. Format.Money(first) .. " clean an hour, no risk, no fee")
	worker.Jobs.XP = Rules.Jobs.XP[8]
	local skilled = day("freight", 7200)
	t.note("Day, freight at job level 8: " .. Format.Money(skilled) .. " clean an hour")

	-- by night
	local BEGINNER = {
		Route = { Small = 7, Large = 4 }, Slots = 18, Site = "Sunset", Level = 0, Extra = 60, Death = 0.25,
		Loss = 400, Use = 400, Land = 0, Stations = 1,
	}
	local STEADY = {
		Route = { Small = 9, Large = 8, Safe = 1 }, Slots = 30, Site = "Underground", Level = 0, Extra = 150, Death = 0.18,
		Loss = 22500 + 30000 + 1200, Use = 1200, Land = 4, Stations = 1,
	}
	local ADVANCED = {
		Route = { Small = 6, Large = 9, Safe = 4, Vault = 2 }, Slots = 42, Site = "Midnight", Level = 1, Extra = 420, Death = 0.15,
		Loss = 90000 + 115000 + 2400, Use = 2400, Land = 7, Stations = 2,
	}
	local beginner = night("Night, beginner (18 cells, drawers of one or two homes, motel counting)", BEGINNER, 0)
	local steady = night("Night, equipped (30 cells, Purple gear, a store or a villa, level 4 counting)", STEADY, 0)
	local advanced = night("Night, advanced (42 cells, Legendary gear, bank or museum, level 7 counting)", ADVANCED, 0)
	t.note(string.format("Night, police: no wage. Recovered cargo pays %d%% of its sealed value, %s at most per officer and visit", Rules.Police.Recovery * 100, Format.Money(Rules.Police.RecoveryCap)))

	-- a grow station with full tracks and one with none
	local function garden(tier: number, farms: number, lamp: number, pot: number, double: number, land: number): number
		local sprout
		for _, item in Registry.Items do
			if item.Sprout and item.Sprout.Tier == tier and not sprout then
				sprout = item
			end
		end
		local jar = Registry.ById[Rules.Farm.Jar[tier]]
		local minutes = sprout.Sprout.Minutes * (1 - lamp)
		local perHour = 60 / minutes * (1 + pot) * farms * Fence.Price(jar, "Underground", 0, 0) * (1 + double)
		local seeds = 60 / minutes / sprout.Sprout.Harvests * farms * (sprout.Price or sprout.Value * 0.1)
		return perHour * (1 - Rules.Counting.Fee[land + 1]) - seeds
	end
	local small = garden(1, 2, 0, 0, 0, 1)
	local large = garden(4, 8, 0.5, 5, 1, 7)
	t.note("Production, two starter planters at level 1: " .. Format.Money(small) .. " clean an hour next to anything else")
	t.note("Production, eight full stations with Golden Mango at level 7: " .. Format.Money(large) .. " clean an hour, before the time to carry and sell")

	for _, recipe in Rules.Recipes do
		local spent, made = 0, 0
		for id, amount in recipe.In do
			spent += Registry.ById[id].Value * amount
		end
		for id, amount in recipe.Out do
			made += Registry.ById[id].Value * amount
		end
		t.ok("work adds value: " .. recipe.Id, made > spent, spent .. " in, " .. made .. " out")
	end

	-- the way to every Settlement cap
	local total, bare = 0, 0
	for rebirths = 0, Rules.Rebirth.Max do
		local low, middle, high = night(nil, BEGINNER, rebirths), night(nil, STEADY, rebirths), night(nil, ADVANCED, rebirths)
		local beds = garden(4, 4, 0.25, 2, 0.5, 7) -- four stations with half of their steps, from level 7
		local hours, slowest, longest, alone = 0, "", 0, 0
		for level = 1, Rules.Rebirth.Ceiling[rebirths] do
			local title = Config.SettlementTitles[level]
			local rate = math.max(if level <= 2 then low elseif level <= 6 then middle else high, first)
			local spent = title.Price / (rate + if level > 7 then beds else 0)
			alone += title.Price / rate
			hours += spent
			if spent > longest then
				slowest, longest = title.Name, spent
			end
		end
		total += hours
		bare += alone
		t.note(string.format("Rebirth %d: level %d after %.1f hours of titles alone, the longest is %s (%.1f hours); %.0f hours since the start, %.0f without farms", rebirths, Rules.Rebirth.Ceiling[rebirths], hours, slowest, longest, total, bare))
	end

	-- how long until a deed shows up
	for _, row in { { "Green", "Safe" }, { "Purple", "Vault" }, { "Gold", "Vault" }, { "Exotic", "Vault" } } do
		local seen, boxes = 0, 60000
		for index = 1, boxes do
			for _, id in search(row[2]) do
				if Registry.ById[id].Deed == row[1] then
					seen += 1
				end
			end
			if index % 6000 == 0 then
				task.wait()
			end
		end
		t.note(string.format("%s deed: one in %s of kind %s", row[1], if seen > 0 then string.format("%.0f containers", boxes / seen) else "more than 60,000 containers", row[2]))
	end

	t.ok("the first planters earn something", small > 1000, small)
	t.ok("a new player earns by day", first > 20000, first)
	t.ok("night pays more than day for a beginner", beginner > first, beginner)
	t.ok("better gear pays", steady > beginner, steady)
	t.ok("the best places pay most", advanced > steady, advanced)
	t.ok("production is a side income, never the best one", large < advanced * 3, large)
end
