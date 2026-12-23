--!strict
-- Bag: the rules of the six-column grid, shared by the server, the windows and the tests.
-- Works on plain data (counts per item and a loadout), never on players.

local Registry = require(script.Parent.Registry)

local Bag = {}

Bag.Columns = 6
Bag.BaseSlots = 18
Bag.PocketSlots = 2
Bag.PocketBonus = 2
Bag.EquipSlots = { Weapon1 = "Weapon", Weapon2 = "Weapon", Armor = "Armor", Mask = "Mask", Backpack = "Backpack" }

export type Loadout = {
	Weapon1: string?,
	Weapon2: string?,
	Armor: string?,
	Mask: string?,
	Backpack: string?,
	Quick: { [string]: string },
	Pocket: { [string]: string },
}

-- Width * 10 + height. Hidden drops send only this number.
function Bag.Shape(id: string): number
	local item = Registry.ById[id]
	return if item and item.Width > 0 then item.Width * 10 + item.Height else 11
end

function Bag.Area(id: string): number
	local shape = Bag.Shape(id)
	return shape // 10 * (shape % 10)
end

local ORDER = { 42, 32, 22, 41, 12, 21, 11 }

-- Places a list of items, big ones first. Returns the cells (index of the item, -1 = covered),
-- the number of used cells and the last used cell. "-" marks an emptied place.
function Bag.Pack(ids: { string }, sizes: { number }?): ({ [number]: number }, number, number)
	local cells: { [number]: number } = {}
	local used, last = 0, 0
	for _, shape in ORDER do
		local w, h = shape // 10, shape % 10
		local pos = 1
		for i, id in ids do
			if id == "-" or (if sizes then sizes[i] else Bag.Shape(id)) ~= shape then
				continue
			end
			while true do
				local free = (pos - 1) % 6 + w <= 6
				if free then
					for y = 0, h - 1 do
						for x = 0, w - 1 do
							if cells[pos + y * 6 + x] then
								free = false
								break
							end
						end
					end
				end
				if free then
					break
				end
				pos += 1
			end
			for y = 0, h - 1 do
				for x = 0, w - 1 do
					cells[pos + y * 6 + x] = -1
				end
			end
			cells[pos] = i
			last = math.max(last, pos + 6 * (h - 1) + w - 1)
			used += w * h
			pos += 1
		end
	end
	return cells, used, last
end

-- Bag of a legacy or new sports bag; kits, vehicles and account rights are never carried.
function Bag.Carried(id: string): boolean
	local item = Registry.ById[id]
	return item ~= nil and item.Place == "Bag"
end

function Bag.SlotOf(id: string): string?
	local item = Registry.ById[id]
	if not item then
		return nil
	end
	if item.Family then
		return "Weapon"
	elseif item.Armor then
		return "Armor"
	elseif item.Mask then
		return "Mask"
	elseif item.Slots then
		return "Backpack"
	elseif item.Heal or item.ArmorFix or item.Stamina or item.Drill or item.Decoder or item.Role == "tool" then
		return "Quick"
	end
	return nil
end

function Bag.Equipped(loadout: Loadout, id: string): number
	local count = 0
	for slot in Bag.EquipSlots do
		if (loadout :: any)[slot] == id then
			count += 1
		end
	end
	return count
end

function Bag.PocketKey(loadout: Loadout, id: string): string?
	for key, value in loadout.Pocket do
		if value == id then
			return key
		end
	end
	return nil
end

function Bag.Capacity(loadout: Loadout): number
	local bag = if loadout.Backpack then Registry.ById[loadout.Backpack] else nil
	return if bag and bag.Slots then bag.Slots else Bag.BaseSlots
end

function Bag.PocketSize(data: any): number
	return Bag.PocketSlots + (if (data.Inventory.PocketPatch or 0) > 0 then Bag.PocketBonus else 0)
end

-- Every place taken in the bag, in catalogue order: one entry per full or started stack.
-- A pocket holds one stack; the rest of that item stays in the bag.
function Bag.Stacks(data: any, loadout: Loadout): ({ string }, { number })
	local ids: { string } = {}
	for id in data.Inventory do
		if Bag.Carried(id) then
			table.insert(ids, id)
		end
	end
	table.sort(ids, function(a, b)
		return Registry.ById[a].Index < Registry.ById[b].Index
	end)
	local list: { string }, amounts: { number } = {}, {}
	for _, id in ids do
		local stack = Registry.ById[id].Stack
		local left = data.Inventory[id] - Bag.Equipped(loadout, id)
		if Bag.PocketKey(loadout, id) then
			left -= stack
		end
		while left > 0 do
			table.insert(list, id)
			table.insert(amounts, math.min(left, stack))
			left -= stack
		end
	end
	return list, amounts
end

function Bag.Fits(data: any, loadout: Loadout): boolean
	local pocket = 0
	for _ in loadout.Pocket do
		pocket += 1
	end
	if pocket > Bag.PocketSize(data) then
		return false
	end
	local list = Bag.Stacks(data, loadout)
	local _, _, last = Bag.Pack(list)
	return last <= Bag.Capacity(loadout)
end

function Bag.Loadout(data: any): Loadout
	local loadout = data.Loadout
	if typeof(loadout) ~= "table" then
		loadout = {}
		data.Loadout = loadout
	end
	if typeof(loadout.Quick) ~= "table" then
		loadout.Quick = {}
	end
	if typeof(loadout.Pocket) ~= "table" then
		loadout.Pocket = {}
	end
	return loadout
end

function Bag.Copy(loadout: Loadout): Loadout
	local copy: any = table.clone(loadout)
	copy.Quick = table.clone(loadout.Quick)
	copy.Pocket = table.clone(loadout.Pocket)
	return copy
end

-- Removes pointers to items the player no longer has (sold, used, lost).
function Bag.Tidy(data: any, loadout: Loadout)
	local inventory = data.Inventory
	if loadout.Weapon1 and loadout.Weapon1 == loadout.Weapon2 and (inventory[loadout.Weapon1] or 0) < 2 then
		loadout.Weapon2 = nil
	end
	for slot, kind in Bag.EquipSlots do
		local id = (loadout :: any)[slot]
		if id and ((inventory[id] or 0) < 1 or Bag.SlotOf(id) ~= kind) then
			(loadout :: any)[slot] = nil
		end
	end
	for key, id in loadout.Pocket do
		if (inventory[id] or 0) - Bag.Equipped(loadout, id) <= 0 then
			loadout.Pocket[key] = nil
		end
	end
	for key, id in loadout.Quick do
		if (inventory[id] or 0) < 1 then
			loadout.Quick[key] = nil
		end
	end
end

-- Puts a new item where it is most useful: an empty weapon, vest or mask slot, a bigger bag than
-- the one worn, or a free hotbar key.
function Bag.AutoPlace(data: any, loadout: Loadout, id: string)
	local slot = Bag.SlotOf(id)
	local free = (data.Inventory[id] or 0) - Bag.Equipped(loadout, id)
	if slot == "Weapon" then
		if free > 0 and not loadout.Weapon1 then
			loadout.Weapon1 = id
		elseif free > 0 and not loadout.Weapon2 then
			loadout.Weapon2 = id
		end
	elseif slot == "Armor" and not loadout.Armor then
		loadout.Armor = id
	elseif slot == "Mask" and not loadout.Mask then
		loadout.Mask = id
	elseif slot == "Backpack" then
		if Registry.ById[id].Slots > Bag.Capacity(loadout) then
			loadout.Backpack = id
		end
	elseif slot == "Quick" then
		for _, value in loadout.Quick do
			if value == id then
				return
			end
		end
		for index = 1, 3 do
			local key = tostring(index)
			if not loadout.Quick[key] then
				loadout.Quick[key] = id
				return
			end
		end
	end
end

-- Would this item fit after it was added? Returns the loadout that makes it fit.
function Bag.TryAdd(data: any, id: string, count: number?, autoPlace: boolean?): Loadout?
	if not Bag.Carried(id) then
		return Bag.Loadout(data)
	end
	local trial = { Inventory = table.clone(data.Inventory) }
	trial.Inventory[id] = (trial.Inventory[id] or 0) + (count or 1)
	local plain = Bag.Copy(Bag.Loadout(data))
	if autoPlace then
		local placed = Bag.Copy(plain)
		Bag.AutoPlace(trial, placed, id)
		if Bag.Fits(trial, placed) then
			return placed
		end
	end
	return if Bag.Fits(trial, plain) then plain else nil
end

-- "Need a free 2 × 2 space": what the player has to make room for.
function Bag.NeedText(id: string): string
	local item = Registry.ById[id]
	return "Need a free " .. item.Width .. " × " .. item.Height .. " space in your bag."
end

return Bag
