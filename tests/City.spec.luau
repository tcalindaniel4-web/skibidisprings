--!strict
-- City: who opens which door, the places of map v37, and what the day jobs pay with its real distances.
local Shared = game:GetService("ReplicatedStorage").Shared
local Rules = require(Shared.Rules)
local Registry = require(Shared.Items.Registry)
local HomeConfig = require(Shared.ResidentialKeyConfig)
local Server = game:GetService("ServerScriptService").Server
local Doors = require(Server.Core.Doors)
local Jobs = require(Server.Core.Jobs)
local Shop = require(Server.Core.Shop)
local Anchors = require(Server.Core.CityAnchors)

return function(t: any)
	-- Doors ------------------------------------------------------------------------
	local function ask(lock: string, mode: string?, role: string?, more: any?): any
		local place = more or {}
		place.Lock = lock
		return Doors.Ask(place, mode, role)
	end
	for _, lock in { "none", "exit", "travel" } do
		t.ok(lock .. " opens by day", ask(lock, "Day", "Civil").Ok)
		t.ok(lock .. " opens at night", ask(lock, "Night", "Criminal").Ok)
	end
	for _, lock in { "key", "alarm", "shutter", "keycard", "vip", "code" } do
		t.eq(lock .. " is locked by day", ask(lock, "Day", "Civil").Ok, false)
		local night = ask(lock, "Night", "Criminal")
		t.ok(lock .. " is forced at night", night.Ok and night.Forced and night.Hold >= 2)
		local police = ask(lock, "Night", "Police")
		t.ok(lock .. " lets the police in without breaking it", police.Ok and not police.Forced)
		t.eq(lock .. " of a major place stays shut", ask(lock, "Night", "Criminal", { Major = true }).Ok, false)
		local heist = ask(lock, "Night", "Criminal", { Major = true, Heist = true })
		t.ok(lock .. " opens while the heist runs", heist.Ok and not heist.Forced)
	end
	for _, lock in { "residents", "cell", "staff", "card", "hidden" } do
		t.eq(lock .. " never opens", ask(lock, "Night", "Criminal").Ok, false)
	end
	t.eq("an unknown lock stays shut", ask("wizard", "Night", "Criminal").Ok, false)
	t.eq("nobody forces a door outside a shift", ask("key", nil, "Criminal").Ok, false)
	t.eq("a citizen never forces a door", ask("key", "Night", "Civil").Ok, false)
	t.ok("a vault door of a shop takes longest", ask("alarm", "Night", "Criminal", { Vault = true }).Hold > ask("code", "Night", "Criminal").Hold)
	t.ok("officers walk through their station", ask("keycard", "Night", "Police", { Major = true, Station = true }).Ok)
	t.eq("cells stay locked, also for officers", ask("cell", "Night", "Police", { Major = true, Station = true }).Ok, false)
	t.eq("criminals do not", ask("keycard", "Night", "Criminal", { Major = true, Station = true }).Ok, false)
	t.eq("an open door waits for the person in it", Doors.Shuts(false, 0, 100, true), false)
	t.eq("an open door waits a moment", Doors.Shuts(false, 0, Doors.Close - 1, false), false)
	t.ok("then it shuts", Doors.Shuts(false, 0, Doors.Close, false))
	t.eq("a forced door stays open", Doors.Shuts(true, 0, Doors.Close + 60, false), false)
	t.ok("until the shop is itself again", Doors.Shuts(true, 0, Doors.Broken, false))

	-- Places ---------------------------------------------------------------------------
	local known = {
		BankDesk = true, Atm = true, HeistConsole = true, HeistPanel = true, HeistBox = true, HeistCash = true, HeistCargo = true, HeistClue = true, Lift = true, PoliceDesk = true, EvidenceDesk = true,
		FenceStop = true, CargoReceiver = true, JobBoard = true, ExitGate = true, Arrival = true,
	}
	for _, job in Rules.Jobs.List do
		known[job.From], known[job.To] = true, true
	end
	local places: { [string]: { any } } = {}
	local titles: { [string]: boolean } = {}
	for line in Anchors.Places:gmatch("[^\n]+") do
		local v = line:split(",")
		t.ok("tag " .. v[1], known[v[1]])
		t.ok("numbers of " .. line, #v == 8 and tonumber(v[2]) and tonumber(v[3]) and tonumber(v[4]) and tonumber(v[5]) and tonumber(v[6]))
		local entry: any = { At = Vector3.new(tonumber(v[2]) :: number, tonumber(v[4]) :: number, -(tonumber(v[3]) :: number)) * 1.3 }
		for key, value in v[8]:gmatch("([^;=]+)=([^;]+)") do
			entry[key] = value
		end
		places[v[1]] = places[v[1]] or {}
		table.insert(places[v[1]], entry)
		if entry.Site then
			t.ok("buyer " .. entry.Site, Rules.Sales.Sites[entry.Site])
		end
		if entry.Title then
			local key = v[1] .. entry.Title
			t.ok("one title per place: " .. key, not titles[key])
			titles[key] = true
		end
	end
	for tag in known do
		t.ok("the city has a " .. tag, places[tag] and #places[tag] > 0)
	end
	-- every major place: one terminal, what its puzzle needs, and a reward worth more than the ticket
	local function of(tag: string, kind: string): { any }
		local list = {}
		for _, entry in places[tag] do
			if entry.Heist == kind then
				table.insert(list, entry)
			end
		end
		return list
	end
	for kind, rules in Rules.Heists do
		t.eq("one terminal: " .. kind, #of("HeistConsole", kind), 1)
		local panels, notes = 0, 0
		for _, stage in rules.Stages do
			panels += if stage[1] == "Colours" then 2 elseif stage[2] == "Panel" then 1 else 0
			notes += if stage[1] == "Code" then 4 else 0
		end
		t.eq("panels: " .. kind, #of("HeistPanel", kind), panels)
		t.eq("notes: " .. kind, #of("HeistClue", kind), notes)
		t.eq("names of the notes: " .. kind, if rules.Notes then #rules.Notes else 0, notes)
		local ids, cash, cargo = {}, 0, 0
		for _, pile in of("HeistCash", kind) do
			t.ok("cash pile " .. kind .. " " .. pile.Id, not ids[pile.Id] and tonumber(pile.Amount))
			ids[pile.Id] = true
			cash += tonumber(pile.Amount) :: number
		end
		for _, thing in of("HeistCargo", kind) do
			local item = Registry.ById[thing.Item]
			t.ok("cargo " .. kind .. " " .. thing.Id, item and item.Place == "World" and item.Cargo == "Stolen" and not ids["c" .. thing.Id])
			ids["c" .. thing.Id] = true
			cargo += item.Sealed or item.Value
		end
		t.ok("boxes: " .. kind, #of("HeistBox", kind) >= 2)
		-- cash is dirty, cargo sells for its share at the fence; the boxes come on top
		local dirty = cash + cargo * Rules.Sales.Valuable
		local ticket = Registry.ById[rules.Needs].Price
		t.note(string.format("%s: $%d cash, $%d cargo at base value; $%d dirty without the boxes, ticket $%d", kind, cash, cargo, dirty, ticket))
		t.ok("the heist pays more than its ticket: " .. kind, dirty * (1 - Rules.Counting.Fee[1]) > ticket)
	end
	t.ok("both colour panels", places.HeistPanel[1].Panel == "A" and places.HeistPanel[2].Panel == "B")
	local lines: { [string]: { [string]: boolean } } = {}
	for _, stop in places.Lift do
		lines[stop.Line] = lines[stop.Line] or {}
		t.ok("one stop per floor: " .. stop.Line .. stop.Index, not lines[stop.Line][stop.Index])
		lines[stop.Line][stop.Index] = true
		t.ok("a floor of a known heist", stop.Heist == nil or Rules.Heists[stop.Heist])
	end
	for name, line in lines do
		t.ok("two stops at least: " .. name, line["1"] and line["2"])
	end
	local buildings, zones = {}, 0
	for line in Anchors.Zones:gmatch("[^\n]+") do
		local v = line:split(",")
		t.ok("zone " .. line, #v == 8 and (tonumber(v[5]) :: number) > 0 and (tonumber(v[6]) :: number) > 0)
		buildings[v[1]] = true
		zones += 1
	end
	local alarmed = 0
	for name in buildings do
		alarmed += 1
	end
	t.eq("buildings with an alarm", alarmed, 25)
	t.ok("signs for a taxi", #places.TaxiStop >= 12)
	t.ok("cars to repair", #places.BrokenCar >= 10)
	for home in HomeConfig.Homes do
		t.ok("the alarm covers " .. home, buildings[home])
	end

	-- The ticket of a heist is only sold where the heist is -----------------------------------
	local rich: any = { Money = 1e7, SettlementLevel = 10, Rebirths = 0, Inventory = {}, Unlocked = {}, Vehicles = {}, Loadout = { Quick = {}, Pocket = {} } }
	local storage = game:GetService("ReplicatedStorage")
	local before = storage:GetAttribute("MajorHeist")
	storage:SetAttribute("MajorHeist", nil)
	t.eq("no bank, no ticket", Shop.Quote(rich, "research", "DecoderRare").Why, "NotReady")
	storage:SetAttribute("MajorHeist", true)
	t.ok("with the bank it is sold", Shop.Quote(rich, "research", "DecoderRare").Ok)
	storage:SetAttribute("MajorHeist", before)

	-- What an hour of honest work brings, with the distances of the map ---------------------------
	local rng = Random.new(37)
	local function hour(id: string, level: number): number
		local job = Jobs.ById[id]
		local worker: any = { Money = 0, Rebirths = 0, Jobs = { XP = Rules.Jobs.XP[level], Done = {} } }
		local start = places[job.From][1].At
		local points = {}
		for index, place in places[job.To] do
			table.insert(points, { Key = tostring(index), Position = place.At })
		end
		local walks = job.Least ~= nil and job.Way ~= "Fix"
		local clock, refused = 0, 0
		while clock < 36000 do
			local answer = Jobs.Take(worker, id, "Day", start, points, clock, function()
				return rng:NextNumber()
			end)
			local c = answer.Contract
			local here = start
			while c.Stops[c.At] do
				if job.Way then
					-- ride: to the customer, stop, drive, stop; fix: drive, get out, read, fit; timing: wait, a pulse, a breath
					local stop = c.Stops[c.At]
					local done: any
					if job.Way == "Ride" then
						local pick = places[job.To][tonumber(stop.Pick) :: number].At
						clock += (pick - here).Magnitude / 45 + 9
						Jobs.Board(c, stop.Pick, clock)
						clock += stop.Distance / 45 + 9
						done = Jobs.Deliver(worker, c, stop.Key, clock)
					elseif job.Way == "Fix" then
						clock += stop.Distance / 45 + 25
						Jobs.Inspect(c, stop.Key, function()
							return rng:NextNumber()
						end)
						local right = table.find(stop.Choices, stop.Fault)
						done = Jobs.Repair(worker, c, stop.Key, right, clock)
					else
						local pulse = Jobs.Cast(c, clock, function()
							return rng:NextNumber()
						end)
						clock = pulse.From + pulse.Zone * pulse.Period
						done = Jobs.Pull(worker, c, clock, clock, function()
							return rng:NextNumber()
						end)
						clock += 1
					end
					if not done.Ok then
						refused += 1
						break
					end
					here = stop.Position
					continue
				end
				local way = c.Stops[c.At].Distance / (if walks then 18 else 45)
				Jobs.Load(c, clock)
				clock += way + (if walks then 3 else 14)
				if not Jobs.Deliver(worker, c, c.Stops[c.At].Key, clock).Ok then
					refused += 1
					break
				end
				clock += way + (if walks then 3 else 11)
			end
			clock += if walks then 12 else 40
		end
		t.eq(id .. " never refuses an honest worker", refused, 0)
		return worker.Money / clock * 3600
	end
	local best, worst = 0, math.huge
	for _, job in Rules.Jobs.List do
		local pay = hour(job.Id, job.Level)
		best, worst = math.max(best, pay), math.min(worst, pay)
		t.note(string.format("%s: $%d clean an hour at job level %d", job.Name, pay, job.Level))
		t.ok(job.Name .. " pays a day worker, not a robber", pay > 30000 and pay < 75000, pay)
	end
	t.ok("no job is worth more than twice another one", best < worst * 2, best / worst)
	-- nobody hands orders over in a blink
	local cheater: any = { Money = 0, Rebirths = 0, Jobs = { XP = Rules.Jobs.XP[2], Done = {} } }
	local c = Jobs.Take(cheater, "restaurant", "Day", Vector3.zero, { { Key = "a", Position = Vector3.new(5, 0, 0) } }, 0, function()
		return 0
	end).Contract
	Jobs.Load(c, 10)
	t.eq("a click robot is too fast", Jobs.Deliver(cheater, c, "a", 10.5).Why, "Fast")
	t.ok("a waiter is not", Jobs.Deliver(cheater, c, "a", 12).Ok)
end
