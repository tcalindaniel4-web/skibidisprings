--!strict
-- Residential robbery: which key opens what, which containers exist and what they can hold.
-- Goes into ReplicatedStorage.Shared. Only the server service reads the loot tables; clients only see prompts and doors.
--
-- Key items are the ones that already exist in the item catalogue (LootPage4). No new item was created:
--   Green     = the green "safe key" items      (tier Neobișnuit)
--   Purple    = the purple "door key" items     (tier Epic)
--   Legendary = the golden "door key" items     (tier Legendar)
-- The universal key (SS273) is left out on purpose: it is not a residential key.

local function range(first: number, last: number): { string }
	local ids = {}
	for number = first, last do
		table.insert(ids, string.format("SS%03d", number))
	end
	return ids
end

export type Tier = {
	KeyName: string,
	Items: { string },
	KeysPerUnlock: number,
	ConsumeKey: boolean,
	Color: Color3,
	Success: string,
	Missing: string,
	OpenedName: string,
	Toast: string,
}

local ResidentialKeyConfig = {
	Location = "City", -- value of the player attribute "Location" while in Skibidi Springs

	-- The game has no rule for wearing out or using up keys today, so ConsumeKey stays off.
	-- Switch it on per tier to take KeysPerUnlock keys after each successful unlock (never on a failed one).
	Tiers = {
		Green = {
			KeyName = "Green Key",
			Items = range(383, 396),
			KeysPerUnlock = 1,
			ConsumeKey = false,
			Color = Color3.fromHex("#72f120"),
			Success = "Safe Unlocked",
			Missing = "Green Key Required",
			OpenedName = "Safe",
			Toast = "greenkey",
		},
		Purple = {
			KeyName = "Purple Key",
			Items = range(365, 375),
			KeysPerUnlock = 1,
			ConsumeKey = false,
			Color = Color3.fromHex("#dd66ff"),
			Success = "Security Room Unlocked",
			Missing = "Purple Key Required",
			OpenedName = "Security Room",
			Toast = "purplekey",
		},
		Legendary = {
			KeyName = "Legendary Key",
			Items = range(376, 377),
			KeysPerUnlock = 1,
			ConsumeKey = false,
			Color = Color3.fromHex("#ffd500"),
			Success = "Private Vault Unlocked",
			Missing = "Legendary Key Required",
			OpenedName = "Private Vault",
			Toast = "legendarykey",
		},
	} :: { [string]: Tier },

	-- Interaction. Distances are in studs.
	HoldSeconds = 1.2,
	PromptDistance = 8,
	MaxDistance = 11, -- checked again on the server, from the head to the lock
	PlayerCooldown = 0.4,
	ToggleDelay = 2, -- seconds after an unlock before the open door can be pushed shut
	OpenSeconds = { SafeDoor = 0.9, LootDoor = 0.45, Drawer = 0.35, Lid = 0.5, DisplayGlass = 0.6, VaultDoor = 1.8 } :: { [string]: number },
	-- Doors of safes and cabinets only open this far and stay ajar after they were searched, until the container is
	-- full again. Doors that a player walks through (VaultDoor) are not listed: they open all the way.
	AjarDegrees = { SafeDoor = 15, LootDoor = 15 } :: { [string]: number },
	UnlockedLight = Color3.fromRGB(70, 255, 120), -- the indicator beside a door after it was unlocked

	-- A home locks again this long after it was unlocked, once nobody is near. Its keyed containers refill only then,
	-- so one key gives one round of loot. Ordinary furniture keeps the refill time of the loot service (300 s).
	RelockSeconds = 1800,
	RelockRetrySeconds = 20,
	RelockClearRadius = 70,

	-- Container of the map (attribute LootKind) -> container type of the loot service and the name the player reads.
	-- Small 18 slots, Large 24, Safe 24, Vault 30.
	Containers = {
		DrawerSmall = { Kind = "Small", Name = "Drawer" },
		JewelryBox = { Kind = "Small", Name = "Jewelry Box" },
		Bag = { Kind = "Small", Name = "Bag" },
		Suitcase = { Kind = "Small", Name = "Suitcase" },
		Fridge = { Kind = "Small", Name = "Fridge" },
		Toolbox = { Kind = "Small", Name = "Toolbox" },
		DrawerLarge = { Kind = "Large", Name = "Cabinet" },
		Wardrobe = { Kind = "Large", Name = "Wardrobe" },
		Trunk = { Kind = "Large", Name = "Trunk" },
		Crate = { Kind = "Large", Name = "Crate" },
		Shelf = { Kind = "Large", Name = "Shelf" },
		Vitrine = { Kind = "Large", Name = "Display Cabinet" },
		SecureDrawer = { Kind = "Small", Name = "Secure Drawer" },
		EquipmentCase = { Kind = "Small", Name = "Equipment Case" },
		LuxuryDisplay = { Kind = "Small", Name = "Luxury Display Case" },
		SecureCabinet = { Kind = "Large", Name = "Secure Cabinet" },
		Safe = { Kind = "Safe", Name = "Safe" },
		SafeLarge = { Kind = "Vault", Name = "Large Safe" },
	} :: { [string]: { Kind: string, Name: string } },

	-- Loot tables: running percentages for Comun, Neobișnuit, Epic, Legendar, Exotic, and the most items in one container.
	-- Every row stays below the odds of the ordinary vault of the loot service (22, 54, 84, 97, 100 with up to 10 items),
	-- which is what major heists use, and no table guarantees a tier.
	Loot = {
		Home = { -- ordinary furniture in every home
			Small = { Odds = { 74, 95, 100, 100, 100 }, Most = 3 },
			Large = { Odds = { 64, 91, 99, 100, 100 }, Most = 5 },
		},
		HomeGreen = {
			Safe = { Odds = { 48, 82, 97, 100, 100 }, Most = 6 },
		},
		HomePurple = {
			Small = { Odds = { 60, 90, 99, 100, 100 }, Most = 4 },
			Large = { Odds = { 50, 84, 98, 100, 100 }, Most = 5 },
			Vault = { Odds = { 38, 74, 95, 100, 100 }, Most = 7 },
		},
		HomeLegendary = {
			Small = { Odds = { 52, 86, 98, 100, 100 }, Most = 4 },
			Large = { Odds = { 42, 79, 97, 100, 100 }, Most = 5 },
			Vault = { Odds = { 31, 68, 93, 99, 100 }, Most = 7 },
		},
	} :: { [string]: { [string]: { Odds: { number }, Most: number } } },

	-- Homes whose containers this service runs. Buildings that are not listed are left alone:
	-- the major heists (Bank, Police Station, Sigma Exchange, Grand Hotel, Casino, Nightclub, Art Museum) never use these keys.
	Homes = {
		["Family Home 01"] = "Green",
		["Family Home 02"] = "Green",
		["Family Home 03"] = "Green",
		["Villa Solana"] = "Green",
		["Villa Glassmaxx"] = "Purple",
		["The Sigma Lookout"] = "Purple",
		["Palm Fever Lodge"] = "Purple",
		["Capi Manor"] = "Legendary",
		["Villa Tralala"] = "Legendary",
	} :: { [string]: string },
}

return ResidentialKeyConfig
