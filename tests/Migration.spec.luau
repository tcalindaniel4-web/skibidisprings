--!strict
local Core = game:GetService("ServerScriptService").Server.Core
local Shared = game:GetService("ReplicatedStorage").Shared
local Migration = require(Core.Migration)
local Bag = require(Shared.Items.Bag)
local Registry = require(Shared.Items.Registry)

local function dump(value: any): string
	if typeof(value) ~= "table" then
		return tostring(value)
	end
	local keys = {}
	for key in value do
		table.insert(keys, tostring(key))
	end
	table.sort(keys)
	local out = {}
	for _, key in keys do
		local inner = value[key]
		if inner == nil then
			inner = value[tonumber(key) :: any]
		end
		table.insert(out, key .. "=" .. dump(inner))
	end
	return "{" .. table.concat(out, ",") .. "}"
end

return function(t: any)
	local old: any = {
		Money = 123, SettlementLevel = 4, Rebirths = 1,
		Inventory = { StreetAK = 1, AssaultRifle = 1, SS232 = 1, VestEpic = 1, BagCity = 1, AmmoMedium = 9, FuseGreen = 2, Garage = 1, Supercar = 1, Bandage = 25, SS001 = 3, Mystery = 4 },
		Unlocked = { AssaultRifle = true, VestRare = true, OldThing = true, Supercar = true },
		Loadout = { Weapon1 = "StreetAK", Weapon2 = "AssaultRifle", Armor = "VestEpic", Backpack = "BagCity", Quick = { ["1"] = "Bandage" }, Pocket = { ["1"] = "SS001" } },
	}
	local report = Migration.Run(old)
	t.eq("three keys become one AK stack", old.Inventory.AssaultRifle, 3)
	t.eq("worn rifles stay", old.Loadout.Weapon1 .. "/" .. old.Loadout.Weapon2, "AssaultRifle/AssaultRifle")
	t.eq("worn vest stays", old.Loadout.Armor, "VestEpic")
	t.eq("vest keeps its protection", Registry.ById.VestEpic.Armor, 75)
	t.eq("fuses wait on the plot", old.Stash.FuseGreen, 2)
	t.eq("garage kit waits on the plot", old.Stash.Garage, 1)
	t.eq("vehicle is a vehicle", old.Vehicles.Supercar, true)
	t.eq("unknown key is kept aside", old.Quarantine.Mystery, 4)
	t.eq("unknown research is kept aside", old.Quarantine["Unlocked.OldThing"], true)
	t.eq("old vest research counts", old.Unlocked.SS503, true)
	t.eq("money untouched", old.Money, 123)
	t.eq("backup of the old bag", old.Before.Inventory.StreetAK, 1)
	t.ok("bag is valid", Bag.Fits(old, old.Loadout))
	t.note("renamed " .. report.Renamed .. ", moved " .. report.Moved .. ", unknown " .. report.Unknown)
	local once = dump(old)
	Migration.Run(old)
	t.eq("second run changes nothing", dump(old), once)

	-- more things than the bag can hold after the sizes changed
	local heavy: any = { Money = 0, SettlementLevel = 0, Inventory = { MiniDrill = 3, SS232 = 2, AmmoLight = 95, VestCommon = 2 }, Unlocked = {}, Loadout = {} }
	local total = 0
	for _, count in heavy.Inventory do
		total += count
	end
	Migration.Run(heavy)
	local after = 0
	for _, count in heavy.Inventory do
		after += count
	end
	for _, entry in heavy.Recovery do
		after += entry.Count
	end
	t.eq("nothing is lost", after, total)
	t.ok("overflow is in the tray", #heavy.Recovery > 0 and Bag.Fits(heavy, heavy.Loadout), #heavy.Recovery)
	local size = #heavy.Recovery
	t.eq("no room, stays in the tray", Migration.TakeBack(heavy, 1), false)
	heavy.Inventory = {}
	t.eq("fits after making room", Migration.TakeBack(heavy, 1), true)
	t.eq("tray is shorter", #heavy.Recovery, size - 1)
	-- a fresh profile
	local fresh: any = { Money = 0, SettlementLevel = 0, Inventory = {}, Unlocked = {} }
	Migration.Run(fresh)
	t.eq("fresh profile", fresh.Schema, 3)
end
