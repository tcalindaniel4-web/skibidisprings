--!strict
-- Farm: sprouts, harvests and the five upgrade tracks of a grow station. Pure: works on plain data.
-- Times are seconds of the base clock (data.Base.Clock), which only runs while production is allowed.
-- entry.P = { S = sprout, H = harvests left, A = growth started, G = seconds it takes, F = fertilizer rest,
--   B = boosted, W = ripe and waiting for room, V = { { J = jar, N = count, M = mutation } } }; entry.Tr = { lamp = 3, ... }

local Shared = game:GetService("ReplicatedStorage").Shared
local Registry = require(Shared.Items.Registry)
local Bag = require(Shared.Items.Bag)
local Kits = require(Shared.Kits)
local Perks = require(Shared.Perks)
local Rules = require(Shared.Rules)
local Build = require(script.Parent.Build)
local Ops = require(script.Parent.Ops)

local Farm = {}

local rules = Rules.Farm
local STEPS = Rules.TrackSteps

local function no(why: string, reason: string): any
	return { Ok = false, Why = why, Reason = reason }
end

function Farm.Effect(entry: any, track: string): number
	local step = entry.Tr and entry.Tr[track] or 0
	return (Rules.Tracks :: any)[track].Full * step / STEPS
end

function Farm.RackSize(entry: any): number
	return 1 + math.floor(Farm.Effect(entry, "rack") + 1e-6)
end

function Farm.GrowSeconds(entry: any, sprout: any, speed: number?): number
	local seconds = sprout.Sprout.Minutes * 60 * (1 - Farm.Effect(entry, "lamp")) / (speed or 1)
	if entry.M and entry.M.irrigation then
		seconds /= 1 + rules.Irrigation
	end
	return math.floor(seconds)
end

-- Settlement level a track step needs.
function Farm.StepLevel(track: string, step: number): number
	local row = (Rules.Tracks :: any)[track]
	return row.From + math.floor((row.To - row.From) * (step - 1) / (STEPS - 1) + 1e-6)
end

function Farm.StepCost(track: string, step: number): number
	local row = (Rules.Tracks :: any)[track]
	return math.floor(row.Base * Rules.TrackCurve ^ (step - 1) / 100 + 0.5) * 100
end

local function farmOf(data: any, key: any): any
	local entry = if typeof(key) == "string" then Build.Base(data).Placed[key] else nil
	local kit = entry and Kits.ByKey[entry.K]
	return if kit and kit.Family == "farm" then entry else nil, kit
end

function Farm.Upgrade(data: any, land: number, key: any, track: any, cost: any, now: number, op: any): any
	local seen = Ops.Seen(data, op, "track")
	if seen then
		return seen
	end
	local entry = farmOf(data, key)
	local row = if typeof(track) == "string" then (Rules.Tracks :: any)[track] else nil
	if not entry or not row then
		return no("Missing", "This station is no longer there.")
	end
	if not Build.Ready(entry, now) then
		return no("Busy", "Wait until construction is finished.")
	end
	local step = (entry.Tr and entry.Tr[track] or 0) + 1
	if step > STEPS then
		return no("Max", "This upgrade is complete.")
	end
	local level = Farm.StepLevel(track, step)
	if land < level then
		return no("Level", "Needs Settlement level " .. level .. ".")
	end
	local price = Farm.StepCost(track, step)
	if cost ~= price then
		return no("Price", "The price has changed. Check it and try again.")
	end
	if data.Money < price then
		return no("Money", "Not enough money.")
	end
	if Rules.TrackPacks[step] then
		local bag = if (data.Stash[row.Item] or 0) > 0 then data.Stash else data.Inventory
		local have = bag[row.Item] or 0
		if have < 1 then
			return no("Parts", "This step also needs one " .. Registry.ById[row.Item].Name .. ".")
		end
		bag[row.Item] = if have > 1 then have - 1 else nil
	end
	data.Money -= price
	entry.Tr = entry.Tr or {}
	entry.Tr[track] = step
	return Ops.Keep(data, op, { Ok = true, Track = track, Step = step, Cost = price }, "track")
end

function Farm.CanPlant(data: any, key: any, sprout: any, now: number): any
	local entry, kit = farmOf(data, key)
	local item: any = if typeof(sprout) == "string" then Registry.ById[sprout] else nil
	if not entry then
		return no("Missing", "This station is no longer there.")
	end
	if not item or not item.Sprout then
		return no("Sprout", "Only sprouts grow here.")
	end
	if not Build.Ready(entry, now) then
		return no("Busy", "Wait until construction is finished.")
	end
	if entry.P then
		return no("Taken", "Something already grows here.")
	end
	if item.Sprout.Tier > rules.Tiers[math.clamp(kit.Stage, 1, 5)] then
		return no("Tier", "This sprout needs a better Grow Station.")
	end
	return { Ok = true }
end

-- The caller has taken the sprout from the hands of the player or from the plot storage.
function Farm.Plant(data: any, key: any, sprout: string, now: number, clock: number): any
	local check = Farm.CanPlant(data, key, sprout, now)
	if not check.Ok then
		return check
	end
	local entry = data.Base.Placed[key]
	local item = Registry.ById[sprout]
	local speed = Perks.Speed(data)
	entry.P = { S = sprout, H = item.Sprout.Harvests, A = clock, G = Farm.GrowSeconds(entry, item, speed), F = 0, V = {}, Q = if speed > 1 then speed else nil }
	return { Ok = true, Key = key }
end

function Farm.Grown(entry: any, clock: number): boolean
	return entry.P ~= nil and entry.P.H > 0 and clock >= entry.P.A + entry.P.G
end

-- One finished growth goes into the rack; the result is stored, so opening it again changes nothing.
local function finish(entry: any, at: number, roll: () -> number)
	local plant = entry.P
	local item = Registry.ById[plant.S]
	local jars = 1 + math.floor(Farm.Effect(entry, "pot") + 1e-6)
	local amount = jars * (1 + Farm.Effect(entry, "fertilizer")) + (plant.F or 0)
	jars = math.floor(amount + 1e-6)
	plant.F = math.max(0, amount - jars)
	local mutation = nil
	if roll() < rules.Mutation + Farm.Effect(entry, "antenna") then
		mutation = rules.Mutant[item.Sprout.Tier]
	end
	table.insert(plant.V, { J = rules.Jar[item.Sprout.Tier], N = jars, M = mutation })
	plant.H -= 1
	plant.B, plant.W = nil, nil
	plant.A = at
	plant.G = Farm.GrowSeconds(entry, item, plant.Q)
end

-- Jars the plot storage can still take.
function Farm.ColdRoom(data: any, now: number): number
	local room = rules.ColdBase
	for _, entry in data.Base.Placed do
		local kit = Kits.ByKey[entry.K]
		if kit and kit.Only == "Essence" and Build.Ready(entry, now) then
			room += kit.Room :: number
		end
	end
	for id, count in data.Stash do
		if Registry.ById[id] and Registry.ById[id].Essence then
			room -= count
		end
	end
	return math.max(room, 0)
end

local function store(data: any, id: string, count: number)
	data.Stash[id] = (data.Stash[id] or 0) + count
end

local function done(entry: any)
	if entry.P and entry.P.H <= 0 and #entry.P.V == 0 then
		entry.P = nil
	end
end

-- Brings every station up to the clock. roll() gives 0..1 and is asked once per harvest.
function Farm.Settle(data: any, now: number, clock: number, roll: () -> number)
	for _, entry in Build.Base(data).Placed do
		local plant = entry.P
		if not plant then
			continue
		end
		local bot = entry.M and entry.M.harvester
		while Farm.Grown(entry, clock) do
			if #plant.V >= Farm.RackSize(entry) then
				if not bot or Farm.ColdRoom(data, now) < plant.V[1].N then
					plant.W = true -- ripe, but the rack is full: time stands still for it
					break
				end
				local first = table.remove(plant.V, 1)
				store(data, first.J, first.N)
				if first.M then
					store(data, first.M, 1)
				end
			end
			finish(entry, if plant.W then clock else plant.A + plant.G, roll)
		end
		while bot and #plant.V > 0 and Farm.ColdRoom(data, now) >= plant.V[1].N do
			local first = table.remove(plant.V, 1)
			store(data, first.J, first.N)
			if first.M then
				store(data, first.M, 1)
			end
		end
		done(entry)
	end
end

-- Takes the rack by hand: into the bag, else into the plot storage, else it stays.
function Farm.Collect(data: any, key: any, now: number, clock: number, roll: () -> number): any
	local entry = farmOf(data, key)
	if not entry or not entry.P then
		return no("Empty", "There is nothing to collect.")
	end
	local waiting = Farm.Grown(entry, clock) and #entry.P.V >= Farm.RackSize(entry)
	local got: { [string]: number } = {}
	local function put(id: string, count: number): boolean
		local loadout = Bag.TryAdd(data, id, count)
		if loadout then
			data.Loadout = loadout
			data.Inventory[id] = (data.Inventory[id] or 0) + count
		elseif not Registry.ById[id].Essence or Farm.ColdRoom(data, now) >= count then
			store(data, id, count)
		else
			return false
		end
		got[id] = (got[id] or 0) + count
		return true
	end
	while entry.P.V[1] do
		local first = entry.P.V[1]
		if first.N > 0 and not put(first.J, first.N) then
			break
		end
		first.N = 0
		if first.M then
			put(first.M, 1)
		end
		table.remove(entry.P.V, 1)
	end
	if next(got) == nil then
		return no(if #entry.P.V > 0 then "Space" else "Empty", if #entry.P.V > 0 then "Your bag and the Cold Lockers are full." else "Nothing is ripe yet.")
	end
	if waiting then
		finish(entry, clock, roll) -- it was ripe and waiting for room; the next one starts now
	end
	done(entry)
	return { Ok = true, Got = got }
end

-- Nutrient Mix: ten minutes less, once per growth.
function Farm.Boost(data: any, key: any, clock: number): any
	local entry = farmOf(data, key)
	if not entry or not entry.P or entry.P.H <= 0 then
		return no("Empty", "Nothing grows here.")
	end
	if entry.P.B or Farm.Grown(entry, clock) then
		return no("Done", "This growth already had its Nutrient Mix.")
	end
	local id = "SS555"
	local bag = if (data.Inventory[id] or 0) > 0 then data.Inventory else data.Stash
	if (bag[id] or 0) < 1 then
		return no("Parts", "You need a Nutrient Mix.")
	end
	bag[id] = if bag[id] > 1 then bag[id] - 1 else nil
	entry.P.B = true
	entry.P.A -= rules.Boost
	return { Ok = true }
end

-- Pulls the plant out. The sprout is lost, finished jars must be collected first.
function Farm.Clear(data: any, key: any): any
	local entry = farmOf(data, key)
	if not entry or not entry.P then
		return no("Empty", "There is nothing to remove.")
	end
	if #entry.P.V > 0 then
		return no("InUse", "Collect the jars first.")
	end
	entry.P = nil
	return { Ok = true }
end

return Farm
