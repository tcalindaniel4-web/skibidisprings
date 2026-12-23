--!strict
-- Migration: brings an old save to the current item catalogue. Pure: works on the plain data table.
-- Running it twice changes nothing. Unknown keys are kept aside, never deleted.

local Items = game:GetService("ReplicatedStorage").Shared.Items
local Registry = require(Items.Registry)
local Bag = require(Items.Bag)

local Migration = {}

Migration.Schema = 3

-- Research paid before V3 that opens the matching V3 item.
local RESEARCH: { [string]: string } = { VestCommon = "SS502", VestRare = "SS503", VestEpic = "SS504", VestLegendary = "SS504" }
local VEHICLES = { Hatchback = true, Sedan = true, Van = true, SportsCar = true, SmallHeli = true, ArmoredSUV = true, Supercar = true, ArmoredTruck = true, TransportHeli = true }

local function clone(value: any): any
	if typeof(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, inner in value do
		copy[key] = clone(inner)
	end
	return copy
end

-- Moves items that no longer fit into the recovery tray, small and cheap ones first out.
-- The tray only empties by hand, so it is not extra storage for a raid.
function Migration.Rescue(data: any, reason: string): number
	local loadout = Bag.Loadout(data)
	local moved = 0
	while not Bag.Fits(data, loadout) do
		local list, amounts = Bag.Stacks(data, loadout)
		local pick, best = nil :: string?, math.huge
		local amount = 0
		for index, id in list do
			local item = Registry.ById[id]
			local score = item.Value * amounts[index] / Bag.Area(id)
			if score < best then
				pick, best, amount = id, score, amounts[index]
			end
		end
		if not pick then
			break
		end
		data.Inventory[pick] -= amount
		if data.Inventory[pick] <= 0 then
			data.Inventory[pick] = nil
		end
		table.insert(data.Recovery, { Id = pick, Count = amount, Reason = reason })
		moved += amount
	end
	return moved
end

function Migration.Run(data: any): { [string]: any }
	local report = { From = data.Schema or 0, Renamed = 0, Unknown = 0, Moved = 0, Recovered = 0 }
	for key, value in { Inventory = {}, Unlocked = {}, Stash = {}, Vehicles = {}, Recovery = {}, Quarantine = {}, Ops = {} } do
		if typeof(data[key]) ~= "table" then
			data[key] = value
		end
	end
	if (data.Schema or 0) >= Migration.Schema then
		return report
	end
	data.Before = { Schema = data.Schema or 0, Inventory = clone(data.Inventory), Unlocked = clone(data.Unlocked), Loadout = clone(data.Loadout) }

	local inventory: { [string]: number } = {}
	for key, count in data.Inventory do
		local amount = if typeof(count) == "number" and count == count then math.clamp(math.floor(count), 0, 1e6) else 0
		local item = Registry.Resolve(key)
		if VEHICLES[key] then
			if amount > 0 then
				data.Vehicles[key] = true
				report.Moved += 1
			end
		elseif not item then
			data.Quarantine[tostring(key)] = count
			report.Unknown += 1
		elseif amount > 0 then
			if item.Id ~= key then
				report.Renamed += 1
			end
			-- things bought for the base were never carried
			local toPlot = item.Place == "Plot" or (item.Price ~= nil and (item.Role == "kit" or item.Role == "module" or item.Category == "Security"))
			if toPlot then
				data.Stash[item.Id] = (data.Stash[item.Id] or 0) + amount
				report.Moved += 1
			else
				inventory[item.Id] = (inventory[item.Id] or 0) + amount
			end
		end
	end
	data.Inventory = inventory

	local unlocked: { [string]: boolean } = {}
	for key, value in data.Unlocked do
		local item = Registry.Resolve(key)
		if value == true and (item or VEHICLES[key]) then
			unlocked[if item then item.Id else key] = true
			if RESEARCH[key] then
				unlocked[RESEARCH[key]] = true
			end
		elseif value == true then
			data.Quarantine["Unlocked." .. tostring(key)] = true
			report.Unknown += 1
		end
	end
	if (inventory.BagSchool or 0) > 0 then
		unlocked.BagSchool = true -- it had no research before
	end
	data.Unlocked = unlocked

	local loadout: any = Bag.Loadout(data)
	for slot in Bag.EquipSlots do
		local item = Registry.Resolve(loadout[slot])
		loadout[slot] = if item then item.Id else nil
	end
	for _, group in { "Quick", "Pocket" } do
		for key, value in loadout[group] do
			local item = Registry.Resolve(value)
			loadout[group][key] = if item then item.Id else nil
		end
	end
	Bag.Tidy(data, loadout)
	report.Recovered = Migration.Rescue(data, "No room after the item sizes changed")
	data.Schema = Migration.Schema
	return report
end

-- Takes one entry back from the recovery tray when it fits.
function Migration.TakeBack(data: any, index: number): boolean
	local entry = data.Recovery[index]
	if not entry then
		return false
	end
	local loadout = Bag.TryAdd(data, entry.Id, entry.Count)
	if not loadout then
		return false
	end
	table.remove(data.Recovery, index)
	data.Inventory[entry.Id] = (data.Inventory[entry.Id] or 0) + entry.Count
	data.Loadout = loadout
	return true
end

return Migration
