--!strict
-- Config: all game numbers in one place, so the economy can be tuned without touching logic.
-- Shared by server and client (ReplicatedStorage.Shared.Config).

local Config = {}

-- Money a brand-new player starts with.
Config.StartMoney = 0

-- In Studio only, new test profiles get this much money so purchases can be tested.
Config.StudioTestMoney = 100000

-- Settlement titles. Index = level. RebirthsRequired gates the high levels.
-- DeedRarity: the stolen "Act de proprietate" needed. It is enforced once the loot
-- system exists; until then it is ignored.
Config.SettlementTitles = {
	{ Name = "Teren Gol", Price = 50000, RebirthsRequired = 0, DeedRarity = nil },
	{ Name = "Tabără", Price = 150000, RebirthsRequired = 0, DeedRarity = nil },
	{ Name = "Cartier", Price = 400000, RebirthsRequired = 0, DeedRarity = "Verde" },
	{ Name = "Stradă Privată", Price = 1000000, RebirthsRequired = 0, DeedRarity = "Verde" },
	{ Name = "Mini-Fortăreață", Price = 2500000, RebirthsRequired = 1, DeedRarity = "Mov" },
	{ Name = "Complex", Price = 6000000, RebirthsRequired = 2, DeedRarity = "Mov" },
	{ Name = "Vilă", Price = 15000000, RebirthsRequired = 3, DeedRarity = "Aurie" },
	{ Name = "Domeniu", Price = 35000000, RebirthsRequired = 5, DeedRarity = "Aurie" },
	{ Name = "Citadelă", Price = 80000000, RebirthsRequired = 7, DeedRarity = "Aurie" },
	{ Name = "Imperiu Brainrot", Price = 200000000, RebirthsRequired = 10, DeedRarity = "Roșie" },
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
	Settlement = { DisplayName = "Zona de Settlement-uri", Offset = Vector3.new(-3000, 300, 0), Color = Color3.fromRGB(96, 140, 80), GateOffset = Vector3.new(0, 6, -330) }, -- gate past the plots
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

return Config
