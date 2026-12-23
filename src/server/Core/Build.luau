--!strict
-- Build: the rules of a Settlement plot. Pure: works on plain data.
-- data.Base.Placed[key] = { K = kit, X, Y, R, T = when it is finished, C = colour, M = modules, ... }. The grid is in Shared.Plot.

local Shared = game:GetService("ReplicatedStorage").Shared
local Registry = require(Shared.Items.Registry)
local Kits = require(Shared.Kits)
local Rules = require(Shared.Rules)
local Plot = require(Shared.Plot)
local Perks = require(Shared.Perks)
local Ops = require(script.Parent.Ops)

local Build = {}

Build.Gate = Plot.Gate
Build.Text = Plot.Text
Build.Area = Plot.Area
Build.Footprint = Plot.Footprint
Build.Counts = Plot.Counts
Build.Budget = Plot.Budget
export type Check = Plot.Check
local TEXT = Plot.Text
local no = Plot.No
local whole = Plot.Whole

local function take(bag: any, id: string, count: number)
	local left = (bag[id] or 0) - count
	assert(left >= 0, "item count below zero")
	bag[id] = if left > 0 then left else nil
end

-- Makes the plot of a profile, and once per cycle the free first kits.
function Build.Base(data: any): any
	local base = data.Base
	if not base.Placed then
		base.Placed = {}
		base.Next = 1
	end
	if data.SettlementLevel >= 1 and not base.Starter then
		base.Starter = true
		for id, count in Rules.Build.StarterKits do
			data.Stash[id] = (data.Stash[id] or 0) + count
		end
	end
	return base
end

local function kitOf(entry: any): any
	return Kits.ByKey[entry.K]
end

function Build.CanPlace(data: any, land: number, kitKey: any, x: any, y: any, turn: any, skip: string?): Check
	Build.Base(data)
	return Plot.CanPlace(data, land, kitKey, x, y, turn, skip)
end

-- One fence kit holds ten segments; the open pack is kept in base.Loose.
local function hasKit(data: any, kit: any): boolean
	local base = data.Base
	if kit.Pack and base.Loose and (base.Loose[kit.Item] or 0) > 0 then
		return true
	end
	return (data.Stash[kit.Item] or 0) > 0
end

local function useKit(data: any, kit: any)
	local base = data.Base
	if kit.Pack then
		base.Loose = base.Loose or {}
		if (base.Loose[kit.Item] or 0) <= 0 then
			take(data.Stash, kit.Item, 1)
			base.Loose[kit.Item] = kit.Pack
		end
		take(base.Loose, kit.Item, 1)
	else
		take(data.Stash, kit.Item, 1)
	end
end

local function giveKit(data: any, kit: any)
	if kit.Pack then
		local base = data.Base
		base.Loose = base.Loose or {}
		local loose = (base.Loose[kit.Item] or 0) + 1
		if loose >= kit.Pack then
			loose -= kit.Pack
			data.Stash[kit.Item] = (data.Stash[kit.Item] or 0) + 1
		end
		base.Loose[kit.Item] = if loose > 0 then loose else nil
	else
		data.Stash[kit.Item] = (data.Stash[kit.Item] or 0) + 1
	end
end

function Build.Owned(data: any, kitKey: string): number
	local kit = Kits.ByKey[kitKey]
	if not kit then
		return 0
	end
	local loose = if data.Base.Loose then data.Base.Loose[kit.Item] or 0 else 0
	return (data.Stash[kit.Item] or 0) * (kit.Pack or 1) + loose
end

function Build.Ready(entry: any, now: number): boolean
	return (entry.T or 0) <= now
end

-- How long the building work of a kit takes for this player.
function Build.Seconds(data: any, kit: any): number
	return math.ceil(kit.Minutes * 60 / Perks.BuildSpeed(data))
end

function Build.Place(data: any, land: number, kitKey: any, x: any, y: any, turn: any, now: number, op: any, options: any?): Check
	local seen = Ops.Seen(data, op, "place")
	if seen then
		return seen
	end
	local check = Build.CanPlace(data, land, kitKey, x, y, turn)
	if not check.Ok then
		return check
	end
	local kit = Kits.ByKey[kitKey]
	if not hasKit(data, kit) then
		return no("Kit")
	end
	useKit(data, kit)
	local base = data.Base
	local key = tostring(base.Next)
	base.Next += 1
	local color = options and options.Color
	base.Placed[key] = { K = kit.Key, X = x, Y = y, R = turn, T = now + Build.Seconds(data, kit), C = if whole(color) and color >= 1 and color <= 12 then color else nil }
	if kit.Family == "farm" and base.Tracks and #base.Tracks > 0 then
		base.Placed[key].Tr = table.remove(base.Tracks)
	end
	return Ops.Keep(data, op, { Ok = true, Key = key }, "place")
end

function Build.Move(data: any, land: number, key: any, x: any, y: any, turn: any, now: number, raided: boolean?): Check
	local entry = if typeof(key) == "string" then Build.Base(data).Placed[key] else nil
	if not entry then
		return no("Missing")
	end
	if raided then
		return no("Raid")
	end
	if not Build.Ready(entry, now) then
		return no("Busy")
	end
	local check = Build.CanPlace(data, land, entry.K, x, y, turn, key)
	if not check.Ok then
		return check
	end
	entry.X, entry.Y, entry.R = x, y, turn
	return { Ok = true, Key = key }
end

-- Something in it, growing on it or running in it?
function Build.InUse(entry: any): boolean
	return entry.P ~= nil or (entry.J ~= nil and #entry.J > 0) or (entry.O ~= nil and next(entry.O) ~= nil) or entry.B ~= nil or (entry.S ~= nil and next(entry.S) ~= nil)
end

-- Back into the plot storage. Modules and paid upgrade steps come back with it.
function Build.Store(data: any, key: any, raided: boolean?): Check
	local entry = if typeof(key) == "string" then Build.Base(data).Placed[key] else nil
	if not entry then
		return no("Missing")
	end
	if raided then
		return no("Raid")
	end
	if Build.InUse(entry) then
		return no("InUse")
	end
	data.Base.Placed[key] = nil
	giveKit(data, kitOf(entry))
	for _, id in entry.M or {} do
		data.Stash[id] = (data.Stash[id] or 0) + 1
	end
	if entry.Tr then
		-- farm steps stay with the profile and return on the next station that is placed
		data.Base.Tracks = data.Base.Tracks or {}
		table.insert(data.Base.Tracks, entry.Tr)
	end
	return { Ok = true, Key = key }
end

-- Material units in the bag and in the plot storage.
function Build.Materials(data: any): { [string]: number }
	local have = {}
	for _, bag in { data.Inventory, data.Stash } do
		for id, count in bag do
			local material = Registry.ById[id] and Registry.ById[id].Material
			if material then
				have[material[1]] = (have[material[1]] or 0) + material[2] * count
			end
		end
	end
	for name, count in data.Base.Units or {} do
		have[name] = (have[name] or 0) + count
	end
	return have
end

-- Takes units: opened packs first, then the smallest packs. The rest of an opened pack is kept.
function Build.TakeMaterials(data: any, need: { [string]: number })
	local units = data.Base.Units or {}
	data.Base.Units = units
	for name, amount in need do
		local left = amount
		local used = math.min(units[name] or 0, left)
		units[name] = (units[name] or 0) - used
		left -= used
		local packs = {}
		for _, bag in { data.Stash, data.Inventory } do
			for id, count in bag do
				local material = Registry.ById[id] and Registry.ById[id].Material
				if material and material[1] == name then
					table.insert(packs, { Bag = bag, Id = id, Size = material[2], Count = count })
				end
			end
		end
		table.sort(packs, function(a: any, b: any)
			return if a.Size ~= b.Size then a.Size < b.Size else a.Id < b.Id
		end)
		for _, pack in packs do
			while left > 0 and pack.Count > 0 do
				take(pack.Bag, pack.Id, 1)
				pack.Count -= 1
				local part = math.min(pack.Size, left)
				left -= part
				units[name] += pack.Size - part
			end
		end
		assert(left <= 0, "materials below zero")
		if units[name] <= 0 then
			units[name] = nil
		end
	end
end

-- What turning a placed thing into its next stage costs, and why it is not possible yet.
function Build.UpgradeQuote(data: any, land: number, key: any, now: number): any
	local entry = if typeof(key) == "string" then Build.Base(data).Placed[key] else nil
	if not entry then
		return no("Missing")
	end
	local kit = kitOf(entry)
	local after = Kits.Next(kit)
	if not after then
		return no("Next")
	end
	local item = Registry.ById[after.Item]
	local quote: any = {
		Ok = false, Key = key, From = kit.Key, To = after.Key, Name = item.Name, Level = item.Level,
		Cost = math.floor((item.Price or 0) * Rules.Build.UpgradeFee), Need = Rules.Build.Packs[math.clamp(math.ceil(after.Stage), 1, #Rules.Build.Packs)],
		Minutes = Build.Seconds(data, after) / 60,
	}
	if after.Kind == "fence" then
		quote.Cost = math.floor(quote.Cost / 10)
		quote.Need = {}
	end
	local function refuse(why: string)
		quote.Why, quote.Reason = why, TEXT[why]
		return quote
	end
	if not Build.Ready(entry, now) then
		return refuse("Busy")
	end
	if land < item.Level then
		return refuse("Level")
	end
	if (item.Research or 0) > 0 and not data.Unlocked[item.Id] then
		return refuse("Research")
	end
	if Build.InUse(entry) and (after.Family == "counting" or after.Family == "aura" or after.Family == "fusion") then
		return refuse("InUse")
	end
	if after.W ~= kit.W or after.D ~= kit.D or after.Kind ~= kit.Kind then
		local copy = table.clone(entry)
		data.Base.Placed[key] = nil
		local spot = Build.CanPlace(data, land, after.Key, copy.X, copy.Y, copy.R)
		data.Base.Placed[key] = entry
		if not spot.Ok then
			return refuse(spot.Why :: string)
		end
	end
	if data.Money < quote.Cost then
		return refuse("Money")
	end
	local have = Build.Materials(data)
	for name, amount in quote.Need do
		if (have[name] or 0) < amount then
			return refuse("Materials")
		end
	end
	quote.Ok = true
	return quote
end

-- cost = the price the player saw.
function Build.Upgrade(data: any, land: number, key: any, cost: any, now: number, op: any, raided: boolean?): any
	local seen = Ops.Seen(data, op, "upgrade")
	if seen then
		return seen
	end
	if raided then
		return no("Raid")
	end
	local quote = Build.UpgradeQuote(data, land, key, now)
	if not quote.Ok then
		return quote
	end
	if cost ~= quote.Cost then
		return { Ok = false, Why = "Price", Reason = "The price has changed. Check it and try again.", Cost = quote.Cost }
	end
	Build.TakeMaterials(data, quote.Need)
	data.Money -= quote.Cost
	local entry = data.Base.Placed[key]
	entry.K = quote.To
	entry.T = now + math.floor(quote.Minutes * 60 + 0.5)
	return Ops.Keep(data, op, { Ok = true, Key = key, Cost = quote.Cost, To = quote.To }, "upgrade")
end

-- Installs a module into the thing it belongs to. Counting modules use the sockets of the station.
function Build.Install(data: any, land: number, key: any, id: any, now: number, raided: boolean?): Check
	local entry = if typeof(key) == "string" then Build.Base(data).Placed[key] else nil
	local item: any = if typeof(id) == "string" then Registry.ById[id] else nil
	if not entry then
		return no("Missing")
	end
	if raided then
		return no("Raid")
	end
	local kit = kitOf(entry)
	local socket, host
	if item and item.Socket then
		socket, host = item.Socket, "counting"
	elseif item and Kits.ByItem[id] and Kits.ByItem[id].Kind == "module" then
		socket, host = Kits.ByItem[id].Family, Kits.ByItem[id].Host
	end
	if not socket or kit.Family ~= host then
		return no("Host")
	end
	if land < (item.Level or 1) then
		return no("Level")
	end
	if not Build.Ready(entry, now) then
		return no("Busy")
	end
	local old = entry.M and entry.M[socket]
	if old == id or (old and socket ~= "door") then
		return no("Taken")
	end
	if (data.Stash[id] or 0) > 0 then
		take(data.Stash, id, 1)
	elseif (data.Inventory[id] or 0) > 0 then
		take(data.Inventory, id, 1)
	else
		return no("Kit")
	end
	entry.M = entry.M or {}
	entry.M[socket] = id
	if old then
		data.Stash[old] = (data.Stash[old] or 0) + 1
	end
	return { Ok = true, Key = key }
end

-- Storage room of the finished shelves, and how much of it raiders cannot reach.
function Build.Room(data: any, now: number): (number, number)
	local room, safe = 0, 0
	for _, entry in Build.Base(data).Placed do
		local kit = kitOf(entry)
		if kit and kit.Room and not kit.Only and Build.Ready(entry, now) then
			room += kit.Room
			safe += math.floor(kit.Room * (kit.Safe or 0))
		end
	end
	return room, safe
end

return Build
