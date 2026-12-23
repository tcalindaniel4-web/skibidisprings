--!strict
-- Deaths: what a player keeps and loses. The first three Night deaths of an account lose nothing personal. After that
-- the first two cells of the Safe Patch are always kept, and one Recovery Ticket keeps the other four for one death.
-- Everything else goes into one bag at the place of death. Pure: works on plain data.

local Shared = game:GetService("ReplicatedStorage").Shared
local Registry = require(Shared.Items.Registry)
local Bag = require(Shared.Items.Bag)
local Rules = require(Shared.Rules)
local Ops = require(script.Parent.Ops)

local Deaths = {}

Deaths.Ticket = "SS645"

-- Wear: how much armor a worn vest had left. Rounds: what was in the magazines of dropped weapons.
export type Entry = { Id: string, Count: number, Wear: number?, Rounds: number? }

-- context.Mode: the shift of the city; context.Place: where it happened; context.Reason: Combat, Arrest, Duty, Reset, Travel,
-- Tutorial, Admin, Rebirth, SafeZone. Duty: an officer; the kit is not theirs and their own gear waits in the locker. Only a Night death in the city, or a raid, costs anything.
function Deaths.Costs(context: any): boolean
	local safe = { Duty = true, Reset = true, Travel = true, Tutorial = true, Admin = true, Rebirth = true, SafeZone = true }
	if safe[context.Reason] then
		return false
	end
	return context.Place == "City" and context.Mode == "Night"
end

function Deaths.Left(data: any): number
	return math.max(0, Rules.Deaths.Protected - ((data.Deaths and data.Deaths.Used) or 0))
end

local function take(data: any, id: string, count: number): number
	local have = data.Inventory[id] or 0
	local taken = math.min(have, count)
	data.Inventory[id] = if have > taken then have - taken else nil
	return taken
end

-- All Dirty Cash of a player: the loose part and the bundles. Returns the amount and the bundles.
local function cash(data: any): (number, { Entry })
	local loose = data.Dirty or 0
	data.Dirty = 0
	local bundles: { Entry } = {}
	for id, count in table.clone(data.Inventory) do
		if Registry.ById[id] and Registry.ById[id].Dirty then
			take(data, id, count)
			table.insert(bundles, { Id = id, Count = count })
		end
	end
	return loose, bundles
end

local function sorted(list: { Entry }): { Entry }
	table.sort(list, function(a, b)
		return a.Id < b.Id
	end)
	return list
end

-- What lies in the patch: the free part and the part that needs a ticket. An item across both parts needs a ticket.
function Deaths.Patch(data: any): ({ string }, { string })
	local loadout = Bag.Loadout(data)
	local free, locked = {}, {}
	for key, id in loadout.Pocket do
		local width = Bag.PatchWidth(id)
		if width and (tonumber(key) :: number) + width - 1 <= Rules.Deaths.PatchFree then
			table.insert(free, id)
		else
			table.insert(locked, id)
		end
	end
	table.sort(free)
	table.sort(locked)
	return free, locked
end

local function patchCount(data: any, id: string): number
	local loadout = Bag.Loadout(data)
	return math.min(Registry.ById[id].Stack, (data.Inventory[id] or 0) - Bag.Equipped(loadout, id))
end

-- One death, one outcome. Kinds: Safe (nothing lost), Protected (one of the three), Lost (the rest dropped),
-- Choose (the four ticket cells wait for an answer until result.Until).
function Deaths.Die(data: any, context: any, now: number, op: any): any
	local seen = Ops.Seen(data, op, "death")
	if seen then
		return seen
	end
	if not Deaths.Costs(context) then
		return Ops.Keep(data, op, { Ok = true, Kind = "Safe", Drop = {}, Cash = 0, Left = Deaths.Left(data) }, "death")
	end
	data.Deaths = data.Deaths or { Used = 0 }
	local covers = Rules.Deaths.Covers
	if Deaths.Left(data) > 0 then
		data.Deaths.Used += 1
		local loose, bundles = 0, {} :: { Entry }
		if not covers.DirtyCash then
			loose, bundles = cash(data)
		end
		Bag.Tidy(data, Bag.Loadout(data))
		return Ops.Keep(data, op, { Ok = true, Kind = "Protected", Drop = sorted(bundles), Cash = loose, Left = Deaths.Left(data) }, "death")
	end

	local loadout = Bag.Loadout(data)
	local free, locked = Deaths.Patch(data)
	local tickets = data.Inventory[Deaths.Ticket] or 0
	local keep: { [string]: number } = {}
	for _, id in free do
		keep[id] = patchCount(data, id)
	end
	local saves = if tickets > 0 then locked else {} :: { string }
	local asks = #saves > 0 and data.AutoProtect == false
	local waiting: { Entry } = {}
	for _, id in saves do
		local count = patchCount(data, id)
		-- a ticket never saves itself: the one that pays is gone, the others stay in their cells
		if id == Deaths.Ticket then
			count -= 1
		end
		if count > 0 then
			if asks then
				table.insert(waiting, { Id = id, Count = count })
			else
				keep[id] = (keep[id] or 0) + count
			end
		end
	end
	local paid = false
	if #saves > 0 and not asks then
		local rescued = 0
		for _, id in saves do
			rescued += keep[id] or 0
		end
		paid = rescued > 0
	end
	-- tickets are paper in an account-bound pouch: they stay with the player
	keep[Deaths.Ticket] = tickets - (if paid then 1 else 0)

	local loose, bundles = cash(data)
	local drop: { Entry } = bundles
	for id, count in table.clone(data.Inventory) do
		local item = Registry.ById[id]
		if not item or item.Place ~= "Bag" then
			continue -- account rights and unknown records are never lost
		end
		local held = 0
		for _, entry in waiting do
			if entry.Id == id then
				held = entry.Count
			end
		end
		local lost = count - (keep[id] or 0) - held
		if id == Deaths.Ticket then
			lost = 0
			if paid then
				take(data, id, 1)
			end
		end
		if held > 0 then
			take(data, id, held)
		end
		if lost > 0 then
			take(data, id, lost)
			local entry: Entry = { Id = id, Count = lost }
			if item.Armor and data.VestWear and data.VestWear[id] and not data.Inventory[id] then
				entry.Wear = data.VestWear[id]
				data.VestWear[id] = nil
			end
			table.insert(drop, entry)
		end
	end
	-- a dropped weapon takes its magazine along
	if typeof(data.Mags) == "table" then
		for slot, mag in table.clone(data.Mags) do
			if not data.Inventory[mag.Id] then
				data.Mags[slot] = nil
				for _, entry in drop do
					if entry.Id == mag.Id then
						entry.Rounds = (entry.Rounds or 0) + mag.Rounds
					end
				end
			end
		end
	end
	Bag.Tidy(data, loadout)
	local result = {
		Ok = true, Kind = if #waiting > 0 then "Choose" else "Lost", Drop = sorted(drop), Cash = loose,
		Ticket = paid, Tickets = tickets - (if paid then 1 else 0), Left = 0,
	} :: any
	if #waiting > 0 then
		result.Until = now + Rules.Deaths.DecideSeconds
		result.Waiting = waiting
		data.Undecided = { Items = waiting, Until = result.Until }
	end
	return Ops.Keep(data, op, result, "death")
end

local function giveBack(data: any, items: { Entry })
	for _, entry in items do
		data.Inventory[entry.Id] = (data.Inventory[entry.Id] or 0) + entry.Count
		if not Bag.PocketKey(Bag.Loadout(data), entry.Id) then
			local spot = Bag.PatchSpot(Bag.Loadout(data), entry.Id)
			if spot then
				Bag.Loadout(data).Pocket[tostring(spot)] = entry.Id
			end
		end
	end
end

-- The answer to "use a ticket?". No answer in time is the same as no. Returns what falls into the death bag.
function Deaths.Decide(data: any, use: boolean, now: number): any
	local open = data.Undecided
	if not open then
		return { Ok = false, Why = "Done", Drop = {} }
	end
	data.Undecided = nil
	local tickets = data.Inventory[Deaths.Ticket] or 0
	if use and now <= open.Until + 2 and tickets > 0 then
		take(data, Deaths.Ticket, 1)
		giveBack(data, open.Items)
		return { Ok = true, Saved = true, Drop = {} }
	end
	return { Ok = true, Saved = false, Drop = open.Items }
end

-- A server that stopped in the middle of the question: its death bag is gone, so the player gets the items back.
function Deaths.Recover(data: any): boolean
	local open = data.Undecided
	if not open then
		return false
	end
	data.Undecided = nil
	giveBack(data, open.Items)
	return true
end

-- The death bag as container pages: every page fits into one large container.
function Deaths.Pages(drop: { Entry }, cells: number): { { Entry } }
	local pages: { { Entry } } = {}
	local ids: { string } = {}
	local page: { Entry } = {}
	for _, entry in drop do
		local stack = Registry.ById[entry.Id].Stack
		local left = entry.Count
		while left > 0 do
			local count = math.min(left, stack)
			table.insert(ids, entry.Id)
			local _, _, last = Bag.Pack(ids)
			if last > cells then
				table.insert(pages, page)
				page, ids = {}, { entry.Id }
			end
			table.insert(page, { Id = entry.Id, Count = count, Wear = entry.Wear, Rounds = if left == entry.Count then entry.Rounds else nil })
			left -= count
		end
	end
	if #page > 0 then
		table.insert(pages, page)
	end
	return pages
end

return Deaths
