--!strict
-- Store: moving items between the bag and the storage of the plot. Pure: works on plain data.
-- Building kits, modules and jars have their own places and do not use shelf cells.

local Shared = game:GetService("ReplicatedStorage").Shared
local Registry = require(Shared.Items.Registry)
local Bag = require(Shared.Items.Bag)
local Build = require(script.Parent.Build)

local Store = {}

local function no(why: string, reason: string): any
	return { Ok = false, Why = why, Reason = reason }
end

local function shelved(item: any): boolean
	return item.Width > 0 and item.Place == "Bag" and item.Role ~= "kit" and item.Role ~= "module" and not item.Kit and not item.Essence
end

local function cells(id: string, count: number): number
	return Bag.Area(id) * math.ceil(count / math.max(Registry.ById[id].Stack, 1))
end

function Store.Used(data: any): number
	local used = 0
	for id, count in data.Stash do
		local item = Registry.ById[id]
		if item and shelved(item) then
			used += cells(id, count)
		end
	end
	return used
end

local function whole(value: any): number?
	return if typeof(value) == "number" and value == value and value >= 1 and value < 1e6 then math.floor(value) else nil
end

function Store.Deposit(data: any, id: any, value: any, now: number): any
	local item: any = if typeof(id) == "string" then Registry.ById[id] else nil
	local count = whole(value)
	if not item or not count then
		return no("Unknown", "This item does not exist.")
	end
	local free = (data.Inventory[id] or 0) - Bag.Equipped(Bag.Loadout(data), id)
	if free < count then
		return no("Missing", "You do not carry that many. Take worn gear off first.")
	end
	if item.Role == "contract" or item.Place == "Account" then
		return no("Kind", "This cannot be stored here.")
	end
	if shelved(item) then
		local have = data.Stash[id] or 0
		if Store.Used(data) - cells(id, have) + cells(id, have + count) > Build.Room(data, now) then
			return no("Room", "Your storage is full. Build more shelves.")
		end
	end
	local left = data.Inventory[id] - count
	data.Inventory[id] = if left > 0 then left else nil
	data.Stash[id] = (data.Stash[id] or 0) + count
	Bag.Tidy(data, Bag.Loadout(data))
	return { Ok = true, Id = id, Count = count }
end

function Store.Withdraw(data: any, id: any, value: any): any
	local item: any = if typeof(id) == "string" then Registry.ById[id] else nil
	local count = whole(value)
	if not item or not count or (data.Stash[id] or 0) < count then
		return no("Missing", "This is no longer in your storage.")
	end
	if item.Place == "World" or item.Width == 0 then
		return no("Kind", "This is too big for a bag.")
	end
	local loadout = Bag.TryAdd(data, id, count)
	if not loadout then
		return no("Space", Bag.NeedText(id))
	end
	local left = data.Stash[id] - count
	data.Stash[id] = if left > 0 then left else nil
	data.Inventory[id] = (data.Inventory[id] or 0) + count
	data.Loadout = loadout
	return { Ok = true, Id = id, Count = count }
end

return Store
