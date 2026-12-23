--!strict
-- Config: all game numbers in one place, so the economy can be tuned without touching logic.
-- Shared by server and client (ReplicatedStorage.Shared.Config).

local Registry = require(script.Parent.Items.Registry)
local Bag = require(script.Parent.Items.Bag)

local Config = {}

-- Money a brand-new player starts with.
Config.StartMoney = 0

-- In Studio only, new test profiles get this much money so purchases can be tested.
Config.StudioTestMoney = 100000

-- Settlement titles. Index = level. RebirthsRequired gates the high levels.
-- Deed: the stolen deed handed in with the payment (Registry item field Deed).
Config.SettlementTitles = {
	{ Name = "Empty Plot", Price = 50000, RebirthsRequired = 0, Deed = nil },
	{ Name = "Camp", Price = 150000, RebirthsRequired = 0, Deed = nil },
	{ Name = "Neighborhood", Price = 400000, RebirthsRequired = 0, Deed = "Green" },
	{ Name = "Private Street", Price = 1000000, RebirthsRequired = 0, Deed = "Green" },
	{ Name = "Mini Fortress", Price = 2500000, RebirthsRequired = 1, Deed = "Purple" },
	{ Name = "Complex", Price = 6000000, RebirthsRequired = 2, Deed = "Purple" },
	{ Name = "Luxury Villa", Price = 15000000, RebirthsRequired = 3, Deed = "Gold" },
	{ Name = "Estate", Price = 35000000, RebirthsRequired = 5, Deed = "Gold" },
	{ Name = "Citadel", Price = 80000000, RebirthsRequired = 7, Deed = "Gold" },
	{ Name = "Brainrot Empire", Price = 200000000, RebirthsRequired = 10, Deed = "Exotic" },
}

-- Criminal Level start depends on squad size when entering Skibidi Springs.
Config.CriminalStartLevel = { Solo = 3, Duo = 2, Trio = 1 }
Config.CriminalMaxLevel = 5
-- Squad modes that can be picked now. Duo/Trio come with the party system.
Config.SquadModesAvailable = { Solo = true }

-- The three maps. In this first version they live in one Roblox place, far apart,
-- and raised above the default Baseplate so they don't overlap it.
Config.Locations = {
	Motel = { DisplayName = "Triple T Motel", Offset = Vector3.new(0, 300, 0), Color = Color3.fromRGB(181, 140, 98) },
	City = { DisplayName = "Skibidi Springs", Offset = Vector3.new(3000, 300, 0), Color = Color3.fromRGB(90, 90, 100) },
	Settlement = { DisplayName = "Settlement Zone", Offset = Vector3.new(-3000, 300, 0), Color = Color3.fromRGB(96, 140, 80), GateOffset = Vector3.new(0, 6, -330) }, -- gate past the plots
}

-- One plot per server slot, so everyone always has a place for their base.
Config.MaxPlayers = 16

-- How often player data is saved automatically (seconds).
Config.AutosaveInterval = 60

-- How long after opening the world map a travel request is accepted (seconds).
Config.TravelWindow = 60

-- The Title Office window: how long after opening a purchase is accepted (seconds),
-- and how far from the office the player may walk before it is refused (studs).
Config.TitleOfficeWindow = 120
Config.TitleOfficeReach = 30

-- Police barrier on the exit bridges.
Config.Barrier = {
	CloseTime = 90, -- seconds the bridge stays closed
	Cooldown = 180, -- seconds before the same bridge can be closed again (counted from closing)
	BreakTime = 10, -- seconds a criminal must hold to break the barrier
	PoliceOnly = true, -- in Studio anyone can close it, for testing
}

-- Escape catapults (Blender islands): a used pad goes dark for Cooldown seconds, so a chaser cannot follow.
Config.Catapult = {
	Cooldown = 12,
	Speed = 170, -- studs per second along the ground during the flight
	Reach = 14, -- how close to the pad the player must be for the server to accept
}

-- Black Market: research an item once per cycle, then buy it as often as needed.
-- Items, levels and prices live in the catalogue (Items.Registry), not here.
Config.BlackMarket = {
	Reach = 30, -- studs from the trailer within which trading is accepted
	LaptopLevel = 4, -- from this Settlement level you can also trade from your base (laptop)
	Categories = {
		{ Id = "Featured", Name = "Featured" },
		{ Id = "Weapons", Name = "Weapons" },
		{ Id = "Ammo", Name = "Ammo" },
		{ Id = "Armor", Name = "Armor" },
		{ Id = "Sports Bags", Name = "Sports Bags" },
		{ Id = "Medical", Name = "Medical" },
		{ Id = "Tools", Name = "Tools" },
		{ Id = "Security", Name = "Security" },
		{ Id = "Building", Name = "Building" },
		{ Id = "Production", Name = "Production" },
		{ Id = "Modules", Name = "Modules" },
		{ Id = "Vehicles", Name = "Vehicles" },
		{ Id = "Decorations", Name = "Decorations" },
		{ Id = "Research", Name = "Research" },
	},
}

-- Inventory: equipment slots, sports bag and pocket. The rules are in Items.Bag.
Config.Inventory = {
	BaseSlots = Bag.BaseSlots, -- places without a sports bag
	PocketSlots = Bag.PocketSlots,
	PocketBonus = Bag.PocketBonus,
	QuickSlots = 3, -- hotbar keys 3, 4, 5
	BulletsPerAmmo = 30, -- one ammo item = this many rounds
}

-- One lookup for every item and vehicle, by the key used in saves.
Config.BlackMarketById = Registry.ById :: { [string]: any }
Config.BlackMarket.Items = Registry.Items :: { any }
Config.LootIds = {} :: { string }
Config.LootByCode = {} :: { [string]: string }

-- What kind of slot each item fits: Weapon, Armor, Mask, Backpack or Quick (hotbar).
Config.ItemSlots = {} :: { [string]: any }
for _, item in Registry.Items do
	local slot = Bag.SlotOf(item.Id)
	if slot then
		Config.ItemSlots[item.Id] = { Slot = slot, Ammo = item.Ammo, Armor = item.Armor }
	end
	Config.LootByCode[item.Code] = item.Id
	if Registry.Lootable(item) then
		table.insert(Config.LootIds, item.Id)
	end
end

Config.Shape = Bag.Shape
Config.Area = Bag.Area
Config.Pack = Bag.Pack

return Config
