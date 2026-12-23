--!strict
-- Presets: five saved outfits. A preset is a list of item ids, never the items: putting one on uses what somebody owns,
-- and buying the missing parts follows every rule and price of the Black Market. Pure: works on plain data.
-- data.Presets = { ["1"] = { Name, Slots = { Weapon1 = id, … }, Quick = { ["1"] = id }, Patch = { id }, Count = { [id] = n } } }

local Shared = game:GetService("ReplicatedStorage").Shared
local Bag = require(Shared.Items.Bag)
local Registry = require(Shared.Items.Registry)
local Rules = require(Shared.Rules)
local Ops = require(script.Parent.Ops)
local Shop = require(script.Parent.Shop)

local Presets = {}
local MOST = 10 -- of one consumable in a preset

local MESSAGES = {
	Slot = "This outfit does not exist.",
	Empty = "Put something on first, then save it.",
	Confirm = "This outfit is already saved.",
	None = "Nothing is saved here yet.",
	Space = "This does not fit. Empty your bag a little.",
	Price = "The price has changed. Check it and try again.",
	Money = "Not enough money.",
	Nothing = "Nothing here can be bought right now.",
}
local function no(why: string, reason: string?): any
	return { Ok = false, Why = why, Reason = reason or MESSAGES[why] }
end

local function known(slot: any): boolean
	return typeof(slot) == "string" and Rules.Presets[tonumber(slot) or 0] ~= nil and tostring(tonumber(slot)) == slot
end

function Presets.Name(name: any, slot: string): string
	local text = if typeof(name) == "string" and utf8.len(name) then string.gsub(string.gsub(name, "%c", ""), "^%s*(.-)%s*$", "%1") else ""
	if utf8.len(text) :: number > 18 then
		text = string.sub(text, 1, utf8.offset(text, 19) :: number - 1)
	end
	return if text == "" then Rules.Presets[tonumber(slot) :: number] else text
end

-- What somebody wears now, with as many bandages and tools as they carry.
function Presets.Save(data: any, slot: any, confirmed: any): any
	if not known(slot) then
		return no("Slot")
	end
	local loadout: any = Bag.Loadout(data)
	Bag.Tidy(data, loadout)
	local entry: any = { Slots = {}, Quick = table.clone(loadout.Quick), Patch = table.clone(loadout.Pocket), Count = {} }
	for name in Bag.EquipSlots do
		entry.Slots[name] = loadout[name]
	end
	for _, id in entry.Quick do
		entry.Count[id] = math.min(MOST, data.Inventory[id] or 1)
	end
	if next(entry.Slots) == nil and next(entry.Quick) == nil and next(entry.Patch) == nil then
		return no("Empty")
	end
	data.Presets = data.Presets or {}
	local old = data.Presets[slot]
	if old and confirmed ~= true then
		return no("Confirm")
	end
	entry.Name = if old then old.Name else Presets.Name(nil, slot)
	data.Presets[slot] = entry
	return { Ok = true, Slot = slot }
end

function Presets.Delete(data: any, slot: any): any
	if not known(slot) or not (data.Presets and data.Presets[slot]) then
		return no("None")
	end
	data.Presets[slot] = nil
	return { Ok = true, Slot = slot }
end

-- How many of every item a preset needs.
function Presets.Needs(entry: any): { [string]: number }
	local need = {}
	for _, id in entry.Slots do
		need[id] = (need[id] or 0) + 1
	end
	for _, id in entry.Quick do
		need[id] = math.max(need[id] or 0, entry.Count[id] or 1)
	end
	for _, id in entry.Patch do
		-- a second copy of something worn, or the thing itself
		need[id] = if table.find({ entry.Slots.Weapon1, entry.Slots.Weapon2, entry.Slots.Armor, entry.Slots.Mask, entry.Slots.Backpack } :: { any }, id) then (need[id] or 0) + 1 else math.max(need[id] or 0, 1)
	end
	return need
end

-- One line per item: how many are there, and what the missing ones cost or why they cannot be bought.
function Presets.Quote(data: any, slot: any): any
	local entry = known(slot) and data.Presets and data.Presets[slot]
	if not entry then
		return no("None")
	end
	local lines, total, buys = {}, 0, 0
	for id, need in Presets.Needs(entry) do
		local item = Registry.ById[id]
		if item then
			local have = data.Inventory[id] or 0
			local line: any = { Id = id, Need = need, Have = math.min(have, need), Missing = math.max(0, need - have) }
			if line.Missing > 0 then
				-- the price of one, as if the purse were full: too little money is said once, for the sum
				local rich = table.clone(data)
				rich.Money, rich.Inventory = math.huge, {}
				rich.Loadout = nil
				local quote = Shop.Quote(rich, "buy", id)
				if quote.Ok then
					line.Price = quote.Cost
					total += quote.Cost * line.Missing
					buys += line.Missing
				else
					line.Why, line.Reason = quote.Why, quote.Reason
				end
			end
			table.insert(lines, line)
		end
	end
	table.sort(lines, function(a, b)
		return Registry.ById[a.Id].Index < Registry.ById[b.Id].Index
	end)
	return { Ok = true, Slot = slot, Name = entry.Name, Lines = lines, Total = total, Buys = buys }
end

-- Puts on what is there. Missing pieces leave their place as it was; nothing is lost, taken or doubled.
function Presets.Apply(data: any, slot: any): any
	local entry = known(slot) and data.Presets and data.Presets[slot]
	if not entry then
		return no("None")
	end
	local before: any = Bag.Loadout(data)
	Bag.Tidy(data, before)
	local missing = 0
	local trial: any = { Quick = {}, Pocket = {} }
	for name, kind in Bag.EquipSlots do
		local id = entry.Slots[name]
		if id and Bag.SlotOf(id) == kind and (data.Inventory[id] or 0) > Bag.Equipped(trial, id) then
			trial[name] = id
		elseif id then
			missing += 1
		end
	end
	for name in Bag.EquipSlots do
		local old = before[name]
		if entry.Slots[name] and not trial[name] and old and (data.Inventory[old] or 0) > Bag.Equipped(trial, old) then
			trial[name] = old
		end
	end
	for key, id in entry.Quick do
		if (data.Inventory[id] or 0) > 0 and Bag.SlotOf(id) == "Quick" then
			trial.Quick[key] = id
		else
			missing += 1
		end
	end
	for key, id in entry.Patch do
		if (data.Inventory[id] or 0) > Bag.Equipped(trial, id) and not Bag.PatchRefuses(id) then
			trial.Pocket[key] = id
		else
			missing += 1
		end
	end
	if not Bag.Fits(data, trial) and before.Backpack and (data.Inventory[before.Backpack] or 0) > Bag.Equipped(trial, before.Backpack) then
		trial.Backpack = before.Backpack -- the bag that is worn has to stay: everything in it needs a place
	end
	if not Bag.Fits(data, trial) then
		return no("Space")
	end
	data.Loadout = trial
	return { Ok = true, Slot = slot, Missing = missing }
end

local function clone(value: any): any
	if typeof(value) ~= "table" then
		return value
	end
	local out = {}
	for key, entry in value do
		out[key] = clone(entry)
	end
	return out
end

-- Buys every missing piece that is researched and on sale, all of them or none. total: the sum the player saw.
function Presets.Buy(data: any, slot: any, total: any, op: any): any
	local seen = Ops.Seen(data, op, "preset")
	if seen then
		return seen
	end
	local quote = Presets.Quote(data, slot)
	if not quote.Ok then
		return quote
	elseif quote.Buys == 0 then
		return no("Nothing")
	elseif total ~= quote.Total then
		return no("Price")
	elseif data.Money < quote.Total then
		return no("Money")
	end
	local function buy(target: any): any?
		for _, line in quote.Lines do
			for _ = 1, if line.Price then line.Missing else 0 do
				local result = Shop.Commit(target, "buy", line.Id, nil, line.Price, nil)
				if not result.Ok then
					return result
				end
			end
		end
		return nil
	end
	-- first on a copy: a bag that is full at the third piece must not leave two pieces paid
	local trial = { Money = data.Money, Inventory = clone(data.Inventory), Loadout = clone(data.Loadout), Unlocked = data.Unlocked, Vehicles = data.Vehicles, Stash = clone(data.Stash), SettlementLevel = data.SettlementLevel, Rebirths = data.Rebirths, Ops = {} }
	local problem = buy(trial)
	if problem then
		return { Ok = false, Why = problem.Why, Reason = problem.Reason }
	end
	buy(data)
	return Ops.Keep(data, op, { Ok = true, Slot = slot, Cost = quote.Total, Count = quote.Buys }, "preset")
end

return Presets
