--!strict
-- Rules: the numbers of the base, production, night, police, clan and season systems.
-- One place to tune them. Shared, so windows can explain a rule with the same number the server uses.

local Rules = {}

-- Settlement plots ----------------------------------------------------------------
Rules.Plot = {
	Cell = 4, -- studs per grid cell; a 120 stud plot is 30 x 30 cells
	Cells = 30,
	GateWidth = 6, -- cells kept free for the way in, in the middle of the front edge
	-- usable width and depth in cells, measured from the front edge; larger areas contain the smaller ones
	Area = { { 14, 13 }, { 20, 16 }, { 20, 16 }, { 26, 21 }, { 26, 21 }, { 26, 21 }, { 30, 26 }, { 30, 26 }, { 30, 26 }, { 30, 30 } },
	Buildings = { 3, 6, 6, 12, 12, 12, 20, 20, 20, 30 },
	Stations = { 8, 12, 14, 20, 24, 28, 34, 38, 42, 60 }, -- machines and storage up to six cells
	Creatures = { 2, 4, 6, 8, 10, 12, 14, 16, 18, 22 },
	Fences = { 40, 80, 80, 140, 140, 140, 200, 200, 200, 260 }, -- separate from buildings
	Props = { 8, 16, 20, 30, 36, 42, 60, 70, 80, 110 },
}

-- Counting stations. Index 1 = the motel service, 2..11 = Settlement level 1..10.
Rules.Counting = {
	Cap = { 25e3, 75e3, 150e3, 300e3, 600e3, 1.5e6, 3e6, 6e6, 12e6, 25e6, 50e6 },
	Minutes = { 15, 30, 40, 50, 60, 75, 90, 105, 120, 150, 180 }, -- for a full batch
	Fee = { 0.35, 0.25, 0.23, 0.2, 0.18, 0.15, 0.13, 0.11, 0.09, 0.07, 0.06 },
	MinMinutes = 2,
	Speed = 0.15, -- Counting Speed Module
	Capacity = 0.5, -- Counting Capacity Module
	Efficiency = 0.01, -- Counting Efficiency Module
}

-- Fences (night). Fractions of the base value; the bonuses add up before they multiply.
Rules.Sales = {
	Valuable = 0.4,
	Tool = 0.1,
	Criminal = { [0] = 0, 0.1, 0.2, 0.3, 0.45, 0.6 },
	Sites = {
		Sunset = { Name = "Sunset Exchange", Bonus = 0 },
		Underground = { Name = "Underground Dealer", Bonus = 0.05 },
		Midnight = { Name = "Midnight Exchange", Bonus = 0.1 },
	},
	Rebirth = 0.05,
	QuoteSeconds = 60,
	CounterSeconds = 180, -- cash left on the counter this long goes to the ground for anybody
}

-- Farm upgrade tracks: ten steps each. Full = the effect of step 10, From/To = the Settlement level of the
-- first and the last step.
Rules.Tracks = {
	lamp = { Name = "UV Lamp", Item = "SS551", Full = 0.5, From = 2, To = 6, Base = 2000, Text = "%d%% shorter growth" },
	pot = { Name = "Large Pot", Item = "SS550", Full = 5, From = 2, To = 5, Base = 2200, Text = "%d more jars" },
	fertilizer = { Name = "Brainrot Fertilizer", Item = "SS552", Full = 1, From = 3, To = 7, Base = 2400, Text = "%d%% more essence" },
	antenna = { Name = "Cosmic Antenna", Item = "SS553", Full = 0.15, From = 4, To = 8, Base = 6500, Text = "%d%% mutation chance" },
	rack = { Name = "Extended Rack", Item = "SS554", Full = 4, From = 2, To = 4, Base = 2100, Text = "%d more stored harvests" },
}
Rules.TrackSteps = 10
Rules.TrackCurve = 1.62 -- price of a step = Base * Curve ^ (step - 1)
Rules.Build = {
	UpgradeFee = 0.7, -- part of the kit price when a placed object becomes its next stage
	StarterKits = { SS456 = 1, SS615 = 1, SS565 = 2 }, -- shelter, stash and two planters, free with the first plot of a cycle
	-- material pack of an upgrade by the stage it reaches; amounts are material units
	Packs = {
		{ timber = 4, fastener = 4 },
		{ timber = 6, fastener = 6 },
		{ steel = 6, fastener = 8 },
		{ steel = 10, fastener = 12, circuit = 2 },
		{ steel = 16, fastener = 16, circuit = 4 },
		{ steel = 24, fastener = 24, circuit = 6 },
	},
	RecentRaidMinutes = 45, -- a base that was just raided cannot be raided again
	NewBaseMinutes = 60, -- a base that just reached level 2 is left alone this long
}
Rules.TrackPacks = { [1] = true, [4] = true, [8] = true } -- these steps also use one part pack

Rules.Farm = {
	Mutation = 0.02, -- without an antenna
	Irrigation = 0.1,
	Tiers = { 1, 2, 3, 4, 5 }, -- rarest sprout a station stage can grow
	Boost = 600, -- seconds a Nutrient Mix saves, once per growth
	ColdBase = 24, -- jars the base holds without a Cold Locker
	Jar = { "SS538", "SS539", "SS540", "SS541", "SS542" }, -- jar by sprout rarity
	Mutant = { "SS546", "SS546", "SS547", "SS547", "SS548" },
}

-- Recipes of the machines: what goes in, what comes out, minutes at speed 1.
Rules.Production = {
	RunOffline = false, -- production and counting stand still while the owner is away
	RunInDay = false, -- and while the owner is in a Day Shift server
	Tray = 3, -- finished jobs a machine holds before it stops
}
-- What a Cargo Bench finds in stolen cargo: items of these categories up to the processed value.
Rules.CargoLoot = {
	SS520 = { "Gadgets" }, SS521 = { "Cash", "Valuables" }, SS522 = { "Valuables", "Cash" },
	SS524 = { "Valuables", "Collectibles" }, SS525 = { "Collectibles" },
}
Rules.Recipes = {
	-- Aura Factory: one battery, orbs by its charge
	{ Id = "orbs1", Station = "aura", In = { SS532 = 1 }, Out = { SS543 = 1 }, Minutes = 4, Level = 4 },
	{ Id = "orbs2", Station = "aura", In = { SS533 = 1 }, Out = { SS543 = 3 }, Minutes = 8, Level = 4 },
	{ Id = "orbs3", Station = "aura", In = { SS534 = 1 }, Out = { SS543 = 7 }, Minutes = 14, Level = 4 },
	{ Id = "orbs4", Station = "aura", In = { SS535 = 1 }, Out = { SS543 = 16 }, Minutes = 24, Level = 7 },
	{ Id = "orbs5", Station = "aura", In = { SS536 = 1 }, Out = { SS543 = 40 }, Minutes = 45, Level = 7 },
	{ Id = "orbs6", Station = "aura", In = { SS537 = 1 }, Out = { SS543 = 34, SS546 = 1 }, Minutes = 40, Level = 7 },
	{ Id = "core", Station = "assembler", In = { SS543 = 8 }, Out = { SS544 = 1 }, Minutes = 6, Level = 4 },
	{ Id = "auracrate", Station = "cargobench", In = { SS544 = 3, SS560 = 1 }, Out = { SS545 = 1 }, Minutes = 5, Level = 4 },
	-- Fusion Machine
	{ Id = "bruh", Station = "fusion", In = { SS539 = 4, SS544 = 1 }, Out = { SS546 = 1 }, Minutes = 10, Level = 6 },
	{ Id = "glow", Station = "fusion", In = { SS540 = 6, SS544 = 2 }, Out = { SS547 = 1 }, Minutes = 20, Level = 6, Stage = 2 },
	{ Id = "prophet", Station = "fusion", In = { SS542 = 3, SS544 = 5 }, Out = { SS548 = 1 }, Minutes = 45, Level = 10, Stage = 3 },
	-- Workbench: salvage finds come from the item's own Salvage list
}

-- The first deaths of an account in the city at night cost nothing.
Rules.Deaths = {
	Protected = 3,
	Covers = { Bag = true, Gear = true, Cargo = false, Department = false, DirtyCash = false },
	PatchCells = 6,
	PatchFree = 2,
	DecideSeconds = 20,
}

Rules.Alarm = { Countdown = 10, Siren = 45, Pulse = { Rounds = 3, Window = 0.35, Period = 1.4 } }

-- What each city mode allows. A server keeps one mode for its whole life.
Rules.Modes = {
	Day = { Name = "Day Shift", PvP = false, StolenSales = false, Raids = false, Robbery = false, Jobs = true, Bank = true, Police = false },
	Night = { Name = "Night Shift", PvP = true, StolenSales = true, Raids = true, Robbery = true, Jobs = false, Bank = false, Police = true },
}

Rules.Rebirth = {
	Ceiling = { [0] = 4, 5, 6, 7, 7, 8, 8, 9, 9, 9, 10 }, -- highest Settlement level by Rebirth count
	Max = 10,
	Income = 0.25,
	Speed = 0.1,
	Sale = 0.05,
	Creature = 1,
	Keys = 0.05,
	Token = 1,
	Open = false, -- the owner reviews the reset list first; in Studio it can always be tried
}

Rules.Police = {
	Max = 6,
	Slots = { { 20, 6 }, { 16, 5 }, { 12, 4 }, { 8, 3 }, { 4, 2 }, { 1, 1 } }, -- players online, officers
	Ranks = {
		{ "Cadet", 0 }, { "Patrol Officer", 500 }, { "Senior Officer", 1500 }, { "Corporal", 3500 }, { "Sergeant", 7500 },
		{ "Staff Sergeant", 15000 }, { "Detective", 30000 }, { "Lieutenant", 60000 }, { "Captain", 120000 }, { "Commissioner", 250000 },
	},
	-- XP. An arrest always pays more than anything else an officer can do to a criminal; shooting them pays nothing.
	Arrest = { 50, 100, 175, 250, 400 }, -- by the stars of the suspect
	Response = 25, -- first to look at an alarm after answering it
	Patrol = 10, -- a full patrol circuit
	Return = 40, -- stolen cargo handed in
	Major = 500, -- a heist stopped before the vault opened
	Recovery = 0.25, -- of the sealed value of heavy cargo, paid in clean money
	RecoveryCap = 60000, -- per officer and visit
	SamePairMinutes = 15, -- arresting the same player again within this time pays nothing
	Offer = 30, -- seconds a free slot is kept for the next one in the queue
	Reach = 7, -- studs for cuffs and revives
	Cuff = 2.5, -- seconds to put cuffs on
	Surrender = 20, -- seconds with the hands up
	Mercy = 12, -- seconds after an arrest in which nobody can hurt the suspect and the suspect can hurt nobody
	-- The free Patrol kit of every shift. The AK is the only weapon with a finished model and firing path; swap in
	-- "Pistol" and "AmmoLight" as soon as the DP-9 has them.
	Kit = {
		Inventory = { AssaultRifle = 1, AmmoMedium = 3, SS502 = 1, Bandage = 3 },
		Loadout = { Weapon1 = "AssaultRifle", Armor = "SS502", Quick = { "Bandage" }, Pocket = {} },
		Rounds = { Weapon1 = { Id = "AssaultRifle", Rounds = 30 } },
	},
}

-- The city map of Blender. Homes: the nine homes with keyed safes; they open once their lock rules are decided.
Rules.City = { Homes = false }

-- Stages: what has to be solved and where, at the Console that starts the heist or at a Panel deeper inside.
-- Every start takes one Rare Decoder; it is on sale only while the city has a place for it.
local function major(name: string, stages: { { string } }, intro: string, go: string, notes: { string }?): any
	return {
		Name = name, Needs = "DecoderRare", Stages = stages, Intro = intro, Go = go, Notes = notes,
		Symbols = 4, Choices = 9, Solo = 7, Crew = 5, -- bank: rounds, tiles per round, length of the colour pattern
		Wheel = 8, Time = 900, Open = 240, Cooldown = 900, Left = 60, -- seconds
	}
end
Rules.Heists = {
	bank = major("Bank of Skibidi Springs", { { "Symbols", "Console" }, { "Colours", "Panel" } }, "Four terminals, a colour pattern and a vault wheel.", "The colour panels are next to the vault."),
	station = major("Skibidi PD", { { "Labels", "Console" } }, "Find the case number of four pieces of evidence. The armoury opens.", "Work at the clerk's computer."),
	exchange = major("Sigma Exchange", { { "Mosaic", "Panel" } }, "Line up the data mosaic inside. The gold reserve opens.", "The data mosaic is next to the gold reserve."),
	hotel = major("Lagoon Grand Resort", { { "Code", "Panel" } }, "Four notes around the hotel hide the guest code of the grand safe.", "Read the four notes, then enter the code at the grand safe upstairs.", { "Luggage tag", "Bar receipt", "Laundry ticket", "Night desk memo" }),
	casino = major("Pixel Crown Casino", { { "Pairs", "Panel" } }, "Match the exhibit symbols at the count room. The vault opens.", "The exhibit panel is behind the cashier, next to the vault."),
	club = major("Luna Rizz", { { "Rhythm", "Console" } }, "Repeat the light pattern at the DJ desk. The cash room opens.", "Stay at the DJ desk."),
	museum = major("Museum of Modern Art", { { "Plaques", "Panel" } }, "Pick the authentic exhibit three times. The museum vault opens.", "The restorer's screen is in the storage room, next to the vault."),
}

Rules.Wanted = { home = 1, store = 2, officer = 2, cargo = 3, heist = 4, repeated = 5 }
-- Criminal Level inside one visit. Need[n]: XP from level n to the next one. Loot gives one XP per this many dollars of
-- base value, up to Most per find.
Rules.Crime = { Need = { [0] = 60, 100, 160, 240, 360 }, Loot = 250, Most = 40, Alarms = 25, Heists = 220 }
Rules.WantedCool = 60 -- seconds out of sight of the police per star

Rules.Squad = { Max = 4, Invite = 30, Downed = 45, Alone = 15, Revive = 5, ReviveKit = 3, Health = 0.4 }

-- Day Shift jobs. Pay per stop = Stop + Stud x the straight distance, plus Level per job level above the first.
-- Least: seconds nobody can beat between the pick-up and the delivery; it only stops cheating, the pay fits an honest walk.
Rules.Jobs = {
	XP = { 0, 100, 300, 700, 1400, 2500, 4200, 6800, 10500, 16000 },
	LevelBonus = 0.03,
	MaxSpeed = 170, -- studs per second; nobody delivers faster than a car can drive
	Timing = { Period = 1.6, Window = 0.4 }, -- seconds of one pulse, and how long it is green
	Wrong = 0.15, -- part of the pay lost by a wrong part or a dented container
	-- Way: nothing = carry a parcel, Ride = stop a car at a sign, Fix = find the fault of a parked car, Timing = press at the right moment
	List = {
		{ Id = "courier", Name = "Tactical Taco Courier", Text = "Bring three parcels from the depot to three marked doors.", Level = 1, Cargo = "SS516", Stops = 3, Stop = 480, Stud = 0.5, XP = 14, From = "CourierDepot", To = "DeliveryPoint", MinDistance = 120 },
		{ Id = "recycle", Name = "Laser Milk Recycling", Text = "Carry scrap from the pile to the bin with the same sign.", Level = 1, Cargo = "SS518", Stops = 6, Stop = 140, Stud = 0.4, XP = 5, From = "RecyclePile", To = "RecycleBin", MinDistance = 0, Least = 1.5 },
		{ Id = "fishing", Name = "Six Seven Sardine Fishing", Text = "Five bites at a pier. Pull when the pulse is green.", Level = 1, Way = "Timing", Stops = 5, Stop = 125, Stud = 0, XP = 4, From = "FishingSpot", To = "FishingSpot", MinDistance = 0, Least = 6, Wait = 4,
			Prompt = "Fish", Words = "pull when the pulse is green", Button = "Pull", Idle = "Waiting for a bite…" },
		{ Id = "restaurant", Name = "Rizzeria Table Service", Text = "Bring six orders from the counter to the right tables.", Level = 2, Cargo = "SS516", Stops = 6, Stop = 85, Stud = 0.4, XP = 4, From = "KitchenCounter", To = "CustomerTable", MinDistance = 0, Least = 1.5 },
		{ Id = "fragile", Name = "Goose.exe Fragile Express", Text = "Two fragile parcels. Every hard bump costs ten percent.", Level = 3, Cargo = "SS517", Stops = 2, Stop = 700, Stud = 0.75, XP = 26, From = "CourierDepot", To = "DeliveryPoint", MinDistance = 250, Fragile = 0.1 },
		{ Id = "taxi", Name = "Skrrt Skrrt Taxi", Text = "Four customers. Stop your car at the sign to pick up and to drop off.", Level = 3, Way = "Ride", Stops = 4, Stop = 260, Stud = 0.5, XP = 16, From = "TaxiStop", To = "TaxiStop", MinDistance = 200 },
		{ Id = "warehouse", Name = "Harbor Freight Sorting", Text = "Move eight pallets to the bay with the same number.", Level = 4, Cargo = "SS518", Stops = 8, Stop = 135, Stud = 0.5, XP = 6, From = "PalletRow", To = "FreightBay", MinDistance = 0, Least = 2 },
		{ Id = "mechanic", Name = "Zero Torque Road Service", Text = "Three cars that do not start. Read what is wrong and fit the right part.", Level = 4, Way = "Fix", Stops = 3, Stop = 330, Stud = 0.45, XP = 20, From = "JobBoard", To = "BrokenCar", MinDistance = 120, Least = 3, Prompt = "Check the car" },
		{ Id = "crane", Name = "Harbor Crane Operator", Text = "Set six containers down. Release when the hook is over the green marks.", Level = 5, Way = "Timing", Stops = 6, Stop = 150, Stud = 0, XP = 8, From = "CraneDesk", To = "CraneDesk", MinDistance = 0, Least = 5, Wait = 3, Miss = true,
			Prompt = "Operate the crane", Words = "release over the green marks", Button = "Release", Idle = "Moving the next container…" },
		{ Id = "freight", Name = "Croco Loco Freight Run", Text = "Four pallets across the city. You need a van.", Level = 6, Cargo = "SS518", Stops = 4, Stop = 700, Stud = 0.6, XP = 34, From = "FreightBay", To = "FreightDrop", MinDistance = 400 },
	},
}

-- What a car says and the part that helps. The parts are borrowed: they are never in the bag.
Rules.Jobs.Faults = {
	{ Text = "It clicks once, then nothing.", Part = "Battery" },
	{ Text = "Steam comes from under the hood.", Part = "Coolant Hose" },
	{ Text = "It squeals every time it stops.", Part = "Brake Pads" },
	{ Text = "One headlight is dark.", Part = "Light Bulb" },
	{ Text = "It leans to one side and hisses.", Part = "Tire" },
	{ Text = "There is a puddle of oil under the engine.", Part = "Oil Filter" },
	{ Text = "It smells of fuel and coughs uphill.", Part = "Fuel Line" },
	{ Text = "It turns over but never fires.", Part = "Spark Plugs" },
}
-- For the fishing log. Every catch pays the same; the list goes from common to rare.
Rules.Jobs.Fish = { "Six Seven Sardine", "Sigma Salmon", "Mewing Mullet", "Drip Carp", "Tung Tung Tuna", "Ohio Eel", "Ballerina Bass", "Fanum Flounder", "Aura Angelfish", "Golden Rizzfish" }

Rules.Clan = {
	Cost = 250000,
	Level = 3,
	Members = { 5, 6, 8, 10, 12, 14, 16, 18, 20, 25 },
	XP = { 0, 2000, 6000, 15000, 35000, 75000, 150000, 300000, 600000, 1200000 },
	Upgrade = { 0, 100e3, 300e3, 750e3, 2e6, 5e6, 12e6, 25e6, 60e6, 150e6 }, -- paid from the treasury
	Ranks = { "Recruit", "Member", "Veteran", "Officer", "Co-Leader", "Founder" },
	Invite = 3 * 86400, -- seconds an invitation is good for
	Log = 60, -- entries of the history
	Missions = { -- one of each per week for the whole clan
		{ Id = "courier", Name = "Honest Week", Text = "Finish 25 Day contracts together.", Count = 25, XP = 600 },
		{ Id = "sold", Name = "Night Market", Text = "Sell goods worth $500,000 together.", Count = 500000, XP = 800 },
		{ Id = "heist", Name = "Vault Friends", Text = "Finish 5 heists together.", Count = 5, XP = 1200 },
	},
	Open = false, -- shared clan records are not written on public servers until the owner reviewed them
}

-- Raids on other bases. The rules are tested, but no service uses them: one server has to own a base before two servers
-- may touch it, and the owner of the game has to review it first.
Rules.Raid = {
	Open = false,
	Level = 2, -- bases on level 1 land are never raided
	Seconds = 420,
	Decode = 12,
	Share = 0.5, -- of the cash that lies open in one station
	Least = 1000,
	Sockets = { Wall = 2, Building = 3 },
}

Rules.Season = { Id = "S1", Name = "Neon Getaway", Levels = 50, Weeks = 7, XP = 100, Grow = 20 } -- level n needs XP + Grow x (n - 1)

-- Missions. Goal = what ShiftService.Note counts. Level = the Settlement title somebody needs before it is offered.
-- One goal of every group; a swap always brings a calm one, so nobody has to rob or fight.
Rules.Missions = {
	Bonus = 50, -- season XP for all three daily missions
	Daily = {
		Groups = { "Calm", "Night", "Any" },
		Calm = {
			{ Id = "d_jobs", Name = "Honest Hustle", Text = "Finish 2 Day contracts.", Goal = "Jobs", Count = 2, XP = 80 },
			{ Id = "d_earned", Name = "Clean Pockets", Text = "Earn $2,500 with Day contracts.", Goal = "Earned", Count = 2500, XP = 80 },
			{ Id = "d_minutes", Name = "Just Vibing", Text = "Play for 20 minutes.", Goal = "Minutes", Count = 20, XP = 60 },
			{ Id = "d_jars", Name = "Green Fingers", Text = "Collect 15 jars from your farm.", Goal = "Jars", Count = 15, XP = 80, Level = 1 },
			{ Id = "d_made", Name = "Factory Settings", Text = "Collect 2 finished batches from your machines.", Goal = "Made", Count = 2, XP = 90, Level = 3 },
		},
		Night = {
			{ Id = "d_drawers", Name = "Nosy Neighbor", Text = "Search 8 different containers in the city.", Goal = "Drawers", Count = 8, XP = 80 },
			{ Id = "d_alarms", Name = "Silence, Please", Text = "Cut 2 alarms in time.", Goal = "Alarms", Count = 2, XP = 90 },
			{ Id = "d_loot", Name = "Sticky Fingers", Text = "Find loot worth $4,000 in the city.", Goal = "Loot", Count = 4000, XP = 80 },
			{ Id = "d_sold", Name = "Night Regular", Text = "Sell goods for $3,000 at night.", Goal = "Sold", Count = 3000, XP = 80 },
		},
		Any = {
			{ Id = "d_exits", Name = "Round Trip", Text = "Leave the city through a checkpoint 2 times.", Goal = "Exits", Count = 2, XP = 60 },
			{ Id = "d_bought", Name = "Retail Therapy", Text = "Buy 3 things at the Black Market.", Goal = "Bought", Count = 3, XP = 60 },
			{ Id = "d_counted", Name = "Cash Symphony", Text = "Count $10,000 of Dirty Cash.", Goal = "Counted", Count = 10000, XP = 80 },
		},
	},
	Weekly = {
		Groups = { "Calm", "Night", "Team" },
		Calm = {
			{ Id = "w_jobs", Name = "Employee of the Week", Text = "Finish 10 Day contracts.", Goal = "Jobs", Count = 10, XP = 250 },
			{ Id = "w_jars", Name = "Harvest Party", Text = "Collect 100 jars from your farm.", Goal = "Jars", Count = 100, XP = 250, Level = 1 },
			{ Id = "w_minutes", Name = "Resident", Text = "Play for 3 hours.", Goal = "Minutes", Count = 180, XP = 200 },
		},
		Night = {
			{ Id = "w_places", Name = "Grand Theft Tour", Text = "Finish heists in 3 different major places.", Goal = "Heists", Count = 3, XP = 400, Distinct = true },
			{ Id = "w_epic", Name = "Shiny Things", Text = "Carry 3 Epic or better finds out of the city.", Goal = "Extracted", Count = 3, XP = 300 },
			{ Id = "w_alarms", Name = "Do Not Disturb", Text = "Cut 10 alarms in time.", Goal = "Alarms", Count = 10, XP = 300 },
		},
		Team = {
			{ Id = "w_revives", Name = "Guardian Angel", Text = "Get 3 teammates back on their feet.", Goal = "Revives", Count = 3, XP = 300 },
			{ Id = "w_evidence", Name = "By the Book", Text = "Hand in 3 pieces of stolen cargo as an officer.", Goal = "Evidence", Count = 3, XP = 300 },
			{ Id = "w_exits", Name = "Frequent Flyer", Text = "Leave the city through a checkpoint 12 times.", Goal = "Exits", Count = 12, XP = 250 },
		},
	},
}

-- Once per account; a Rebirth neither takes them nor gives them again.
Rules.Achievements = {
	{ Id = "extraction", Name = "First Extraction", Text = "Leave the city with loot.", Goal = "Haul", Count = 1, XP = 100 },
	{ Id = "home", Name = "First Home", Text = "Own your first Settlement title.", Goal = "Title", Count = 1, XP = 150 },
	{ Id = "vault", Name = "First Vault", Text = "Finish a major heist.", Goal = "Heists", Count = 1, XP = 200 },
	{ Id = "worker", Name = "Pillar of Society", Text = "Finish 50 Day contracts.", Goal = "Jobs", Count = 50, XP = 300 },
	{ Id = "angel", Name = "Everybody Up", Text = "Get 10 teammates back on their feet.", Goal = "Revives", Count = 10, XP = 250 },
	{ Id = "law", Name = "Long Arm", Text = "Make 10 arrests as an officer.", Goal = "Arrests", Count = 10, XP = 250 },
	{ Id = "collector", Name = "Master Collector", Text = "Find 150 different items.", Goal = "Found", Count = 150, XP = 400 },
	{ Id = "million", Name = "Millionaire", Text = "Own $1,000,000 in clean money.", Goal = "Wealth", Count = 1000000, XP = 400 },
	{ Id = "tour", Name = "Seven of Seven", Text = "Finish all seven major heists.", Goal = "Heists", Count = 7, XP = 500, Distinct = true },
	{ Id = "again", Name = "New Life", Text = "Complete a Rebirth.", Goal = "Rebirths", Count = 1, XP = 500 },
}

-- Names of the five saved outfits until somebody saves one.
Rules.Presets = { "Budget Run", "Stealth", "Bank", "Heavy", "Cargo" }

-- The first steps of a new player, in the order they are shown; any order counts.
Rules.Guide = {
	{ Id = "pick", Name = "Grab something", Text = "Look at a bottle or a tool on a shelf and press E.", Goal = "Picked", XP = 20 },
	{ Id = "search", Name = "Search a drawer", Text = "Hold still in front of a drawer or locker, press E and wait for the last item.", Goal = "Searched", XP = 20 },
	{ Id = "equip", Name = "Gear up", Text = "Open the bag with G and put something on or on your hotbar.", Goal = "Equipped", XP = 20 },
	{ Id = "city", Name = "Visit Skibidi Springs", Text = "Open the map at the exit gate. By day you work, by night you do not.", Goal = "Arrived", XP = 30 },
	{ Id = "job", Name = "Honest money first", Text = "Take a Day contract at a job board and finish it. No money needed.", Goal = "Jobs", XP = 40 },
	{ Id = "bank", Name = "Put it in the bank", Text = "Deposit some cash at the bank or an ATM. Money there survives a bad night.", Goal = "Deposited", XP = 20 },
	{ Id = "exit", Name = "Drive home", Text = "Leave the city through a checkpoint. You can leave whenever you want.", Goal = "Exits", XP = 20 },
	{ Id = "home", Name = "Your own land", Text = "Buy the first Settlement title at the Title Office. It comes with a plot.", Goal = "Title", XP = 40 },
}

return Rules
