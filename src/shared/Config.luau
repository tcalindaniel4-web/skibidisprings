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

-- Black Market: research (unlock) an item once, then buy it as many times as you like.
-- Level = Settlement level needed. Research = one-time cost. Price = cost of each purchase.
-- All prices are first guesses, to be tuned after testing (the economy should stay grindy).
-- The red fuse and red decoder are never sold (only from big heists).
Config.BlackMarket = {
	Reach = 30, -- studs from the trailer within which trading is accepted
	LaptopLevel = 4, -- from this Settlement level you can also trade from your base (laptop)

	Categories = {
		-- IconItem: the item whose picture stands for the category in the Black Market.
		{ Id = "Weapons", Name = "Arme", Icon = "🔫", IconItem = "Pistol" },
		{ Id = "Armor", Name = "Armură", Icon = "🛡️", IconItem = "VestCommon" },
		{ Id = "Tools", Name = "Unelte", Icon = "🔧", IconItem = "Lockpick" },
		{ Id = "Bags", Name = "Ghiozdane", Icon = "🎒", IconItem = "BagCity" },
		{ Id = "Masks", Name = "Măști", Icon = "🎭", IconItem = "Mask" },
		{ Id = "Defense", Name = "Apărare", Icon = "🔐" },
		{ Id = "Vehicles", Name = "Vehicule", Icon = "🚗" },
		{ Id = "Base", Name = "Blueprinturi", Icon = "🏗️" },
	},

	Items = {
		-- Weapons and ammo
		{ Id = "AmmoLight", Name = "Muniție ușoară", Category = "Weapons", Icon = "🔸", Level = 0, Research = 0, Price = 150, Text = "30 de gloanțe pentru pistol și SMG." },
		{ Id = "Pistol", Name = "Pistol", Category = "Weapons", Icon = "🔫", Level = 1, Research = 8000, Price = 2500, Text = "Arma de start. Distanță scurtă–medie." },
		{ Id = "SMG", Name = "SMG", Category = "Weapons", Icon = "💥", Level = 2, Research = 30000, Price = 9000, Text = "Foc rapid pe distanță scurtă." },
		{ Id = "AmmoMedium", Name = "Muniție medie", Category = "Weapons", Icon = "🔶", Level = 4, Research = 20000, Price = 400, Text = "30 de gloanțe pentru pușca de asalt." },
		{ Id = "AssaultRifle", Name = "Pușcă de asalt", Category = "Weapons", Icon = "🎯", Level = 4, Research = 120000, Price = 35000, Text = "Arma de bază pe distanță medie." },
		{ Id = "Shotgun", Name = "Shotgun", Category = "Weapons", Icon = "💣", Level = 5, Research = 250000, Price = 60000, Text = "Damage mare, distanță foarte scurtă." },
		{ Id = "Sniper", Name = "Sniper", Category = "Weapons", Icon = "🔭", Level = 7, Research = 900000, Price = 200000, Text = "Lovitură precisă de la distanță." },
		{ Id = "LegendaryRifle", Name = "Pușcă Legendară", Category = "Weapons", Icon = "👑", Level = 9, Research = 5000000, Price = 1200000, Text = "Damage maxim, recul minim." },

		-- Armor and medical
		{ Id = "Bandage", Name = "Bandaj", Category = "Armor", Icon = "🩹", Level = 0, Research = 0, Price = 200, Text = "Vindecă puțină viață în câteva secunde." },
		{ Id = "Medkit", Name = "Trusă medicală", Category = "Armor", Icon = "💊", Level = 1, Research = 5000, Price = 1200, Text = "Vindecă toată viața. Poate fi întreruptă." },
		{ Id = "VestCommon", Name = "Vestă Comună", Category = "Armor", Icon = "🦺", Level = 1, Research = 6000, Price = 2000, Text = "+25 armură." },
		{ Id = "VestRare", Name = "Vestă Rară", Category = "Armor", Icon = "🛡️", Level = 3, Research = 60000, Price = 15000, Text = "+50 armură." },
		{ Id = "VestEpic", Name = "Vestă Epică", Category = "Armor", Icon = "🟪", Level = 6, Research = 600000, Price = 120000, Text = "+75 armură." },
		{ Id = "VestLegendary", Name = "Vestă Legendară", Category = "Armor", Icon = "🟨", Level = 9, Research = 4000000, Price = 800000, Text = "+100 armură." },

		-- Thief tools
		{ Id = "DecoderGreen", Name = "Decoder Verde", Category = "Tools", Icon = "🟢", Level = 1, Research = 10000, Price = 3000, Text = "−1 apărare la o clădire. Se consumă." },
		{ Id = "Lockpick", Name = "Lockpick", Category = "Tools", Icon = "🗝️", Level = 2, Research = 25000, Price = 4000, Text = "Deschide portbagajul altor jucători." },
		{ Id = "MiniDrill", Name = "Mini-drill", Category = "Tools", Icon = "🪛", Level = 3, Research = 80000, Price = 12000, Text = "Deschide mai repede seifurile mici." },
		{ Id = "DecoderRare", Name = "Decoder Rar", Category = "Tools", Icon = "🔵", Level = 5, Research = 300000, Price = 40000, Text = "−3 apărare la o clădire. Se consumă." },
		{ Id = "UniversalKey", Name = "Cheia Universală", Category = "Tools", Icon = "🔑", Level = 6, Research = 1000000, Price = 150000, Text = "Deschide seifurile cu creaturi din baze." },
		{ Id = "DecoderEpic", Name = "Decoder Epic", Category = "Tools", Icon = "🟣", Level = 8, Research = 3000000, Price = 400000, Text = "−5 apărare la o clădire. Se consumă." },

		-- Base defense
		{ Id = "FuseGreen", Name = "Siguranță Verde", Category = "Defense", Icon = "🟩", Level = 1, Research = 10000, Price = 3500, Text = "+1 apărare pentru o clădire." },
		{ Id = "AlarmPersonal", Name = "Alarmă personală", Category = "Defense", Icon = "🚨", Level = 3, Research = 50000, Price = 10000, Text = "Te anunță când cineva îți sparge baza." },
		{ Id = "FuseRare", Name = "Siguranță Rară", Category = "Defense", Icon = "🟦", Level = 4, Research = 250000, Price = 45000, Text = "+3 apărare pentru o clădire." },
		{ Id = "AlarmClan", Name = "Alarmă de clan", Category = "Defense", Icon = "📢", Level = 5, Research = 400000, Price = 60000, Text = "Anunță tot clanul la o spargere." },
		{ Id = "FuseEpic", Name = "Siguranță Epică", Category = "Defense", Icon = "🟪", Level = 7, Research = 2500000, Price = 350000, Text = "+5 apărare pentru o clădire." },
		{ Id = "LaserTrap", Name = "Capcană cu lasere", Category = "Defense", Icon = "🔴", Level = 7, Research = 1500000, Price = 200000, Text = "Încetinește atacatorii din bază." },
		{ Id = "ConcreteWalls", Name = "Ziduri de beton", Category = "Defense", Icon = "🧱", Level = 8, Research = 4000000, Price = 600000, Text = "Ziduri groase în jurul bazei." },

		-- Backpacks (Slots = places in the backpack) and the pocket patch (more pocket places)
		{ Id = "BagSchool", Name = "Sport Bag mic", Category = "Bags", Icon = "🎒", Level = 0, Research = 0, Price = 500, Slots = 24, Text = "24 de locuri în ghiozdan." },
		{ Id = "BagCity", Name = "Sport Bag mare", Category = "Bags", Icon = "🎒", Level = 1, Research = 5000, Price = 4000, Slots = 30, Text = "30 de locuri în ghiozdan." },
		{ Id = "BagExpedition", Name = "Sport Bag de expediție", Category = "Bags", Icon = "🧳", Level = 3, Research = 60000, Price = 25000, Slots = 36, Text = "36 de locuri în ghiozdan." },
		{ Id = "BagHeist", Name = "Sport Bag legendar", Category = "Bags", Icon = "💼", Level = 6, Research = 800000, Price = 200000, Slots = 42, Text = "42 de locuri în ghiozdan." },
		{ Id = "PocketPatch", Name = "Buzunar extins", Category = "Bags", Icon = "🧵", Level = 1, Research = 0, Price = 2500, MaxOwned = 1, Text = "+2 locuri în buzunar. Se cumpără o singură dată." },

		-- Masks (worn in the "Mască" slot)
		{ Id = "Mask", Name = "Mască Skibidi", Category = "Masks", Icon = "🎭", Level = 0, Research = 0, Price = 300, Text = "Masca de jaf a orașului. Se poartă în slotul Măscă." },

		-- Vehicles (prices from the design document; research = 25% of the price)
		{ Id = "Hatchback", Name = "Hatchback ruginit", Category = "Vehicles", Icon = "🚙", Level = 1, Research = 3750, Price = 15000, Text = "110 km/h · portbagaj 4." },
		{ Id = "Sedan", Name = "Sedan de oraș", Category = "Vehicles", Icon = "🚗", Level = 2, Research = 15000, Price = 60000, Text = "140 km/h · portbagaj 6." },
		{ Id = "Van", Name = "Dubă de livrări", Category = "Vehicles", Icon = "🚐", Level = 3, Research = 30000, Price = 120000, Text = "115 km/h · portbagaj 12." },
		{ Id = "SportsCar", Name = "Mașină sport", Category = "Vehicles", Icon = "🏎️", Level = 4, Research = 100000, Price = 400000, Text = "190 km/h · portbagaj 5." },
		{ Id = "SmallHeli", Name = "Elicopter mic", Category = "Vehicles", Icon = "🚁", Level = 5, Research = 375000, Price = 1500000, Text = "160 km/h în zbor · portbagaj 6." },
		{ Id = "ArmoredSUV", Name = "SUV blindat", Category = "Vehicles", Icon = "🚓", Level = 6, Research = 225000, Price = 900000, Text = "150 km/h · portbagaj 10 · +50 armură." },
		{ Id = "Supercar", Name = "Supercar", Category = "Vehicles", Icon = "🏁", Level = 7, Research = 1000000, Price = 4000000, Text = "240 km/h · portbagaj 4." },
		{ Id = "ArmoredTruck", Name = "Camion blindat", Category = "Vehicles", Icon = "🚚", Level = 8, Research = 1500000, Price = 6000000, Text = "120 km/h · portbagaj 25 · +100 armură." },
		{ Id = "TransportHeli", Name = "Elicopter de transport", Category = "Vehicles", Icon = "🛩️", Level = 9, Research = 2500000, Price = 10000000, Text = "200 km/h în zbor · portbagaj 15." },

		-- Base blueprints
		{ Id = "GrowCommon", Name = "Stație de creștere Comună", Category = "Base", Icon = "🌱", Level = 2, Research = 40000, Price = 15000, Text = "Ține o creatură Comună care face Esență." },
		{ Id = "CargoBench", Name = "Bancul de Marfă", Category = "Base", Icon = "📦", Level = 2, Research = 50000, Price = 20000, Text = "Deschide marfa grea pentru pradă mai bună." },
		{ Id = "SmallHouse", Name = "Casă mică", Category = "Base", Icon = "🏠", Level = 2, Research = 30000, Price = 25000, Text = "Prima clădire din Settlement." },
		{ Id = "Garage", Name = "Garaj", Category = "Base", Icon = "🅿️", Level = 3, Research = 80000, Price = 50000, Text = "Ține vehiculele în bază." },
		{ Id = "CollectionTable", Name = "Masa de Colecții", Category = "Base", Icon = "🗃️", Level = 3, Research = 90000, Price = 40000, Text = "Transformă seturi de obiecte în lăzi scumpe." },
		{ Id = "Lab1", Name = "Laborator nivel 1", Category = "Base", Icon = "⚗️", Level = 4, Research = 400000, Price = 150000, Text = "Rafinează Esența în cristale." },
		{ Id = "GrowRare", Name = "Stație de creștere Rară", Category = "Base", Icon = "🌿", Level = 5, Research = 600000, Price = 200000, Text = "Ține o creatură Rară." },
		{ Id = "Lab2", Name = "Laborator nivel 2", Category = "Base", Icon = "🧪", Level = 7, Research = 3000000, Price = 900000, Text = "Rafinare mai rapidă, cristale mai pure." },
		{ Id = "GrowEpic", Name = "Stație de creștere Epică", Category = "Base", Icon = "🍀", Level = 8, Research = 6000000, Price = 1500000, Text = "Ține o creatură Epică." },
		{ Id = "Lab3", Name = "Laborator nivel 3", Category = "Base", Icon = "🔬", Level = 9, Research = 12000000, Price = 4000000, Text = "Cel mai bun laborator." },
		{ Id = "GrowLegendary", Name = "Stație de creștere Legendară", Category = "Base", Icon = "🌳", Level = 10, Research = 30000000, Price = 10000000, Text = "Ține o creatură Legendară." },
	},
}

-- Inventory: equipment slots, backpack and pocket.
--   Weapons go in "Armă 1"/"Armă 2" (also hotbar keys 1 and 2), a vest in "Armură", a backpack in
--   "Ghiozdan". Medical items and thief tools can go on hotbar keys 3-5. Every other stack you own
--   takes one place in the backpack; stacks in the pocket don't.
Config.Inventory = {
	BaseSlots = 18, -- backpack places with no backpack equipped (clothes pockets)
	PocketSlots = 2, -- pocket places at the start
	PocketBonus = 2, -- extra pocket places from the PocketPatch item
	QuickSlots = 3, -- hotbar keys 3, 4, 5
	BulletsPerAmmo = 30, -- one ammo item = this many bullets
	-- Only these Black Market categories are carried on you. Defense, vehicles and blueprints stay
	-- in your base, so they never take a backpack place.
	Carried = { Loot = true, Weapons = true, Armor = true, Tools = true, Bags = true, Masks = true },
}

-- What kind of slot each item fits. Weapon = Armă 1/2, Armor = Armură, Mask = Mască, Backpack = Ghiozdan,
-- Quick = can go on the hotbar. Ammo = which ammo a weapon uses. Armor = armor points of a vest.
Config.ItemSlots = {
	Pistol = { Slot = "Weapon", Ammo = "AmmoLight" },
	SMG = { Slot = "Weapon", Ammo = "AmmoLight" },
	AssaultRifle = { Slot = "Weapon", Ammo = "AmmoMedium" },
	Shotgun = { Slot = "Weapon", Ammo = "AmmoMedium" },
	Sniper = { Slot = "Weapon", Ammo = "AmmoMedium" },
	LegendaryRifle = { Slot = "Weapon", Ammo = "AmmoMedium" },
	VestCommon = { Slot = "Armor", Armor = 25 },
	VestRare = { Slot = "Armor", Armor = 50 },
	VestEpic = { Slot = "Armor", Armor = 75 },
	VestLegendary = { Slot = "Armor", Armor = 100 },
	Mask = { Slot = "Mask" },
	BagSchool = { Slot = "Backpack" },
	BagCity = { Slot = "Backpack" },
	BagExpedition = { Slot = "Backpack" },
	BagHeist = { Slot = "Backpack" },
	Bandage = { Slot = "Quick" },
	Medkit = { Slot = "Quick" },
	DecoderGreen = { Slot = "Quick" },
	Lockpick = { Slot = "Quick" },
	MiniDrill = { Slot = "Quick" },
	DecoderRare = { Slot = "Quick" },
	UniversalKey = { Slot = "Quick" },
	DecoderEpic = { Slot = "Quick" },
	PocketPatch = { Slot = "Upgrade" }, -- never takes a place
}

-- Rarity from the Settlement level an item needs: shown as the colored line on its slot.
function Config.Rarity(level: number): string
	if level <= 1 then
		return "Comun"
	elseif level <= 3 then
		return "Rar"
	elseif level <= 6 then
		return "Epic"
	end
	return "Legendar"
end

-- Quick lookup: Config.BlackMarketById.Pistol -> the Pistol item.
Config.BlackMarketById = {} :: { [string]: any }
for _, item in Config.BlackMarket.Items do
	Config.BlackMarketById[item.Id] = item
end

-- Each row carries the old inventory key (if any), and the permanent catalogue ID.
local sheets = {"rbxassetid://128011006279091","rbxassetid://118365514854275","rbxassetid://94403870372344","rbxassetid://110649587165489","rbxassetid://97807112644948","rbxassetid://84949730369394","rbxassetid://118328052535854","rbxassetid://102954131422364"}
Config.LootIds = {} :: {string}
Config.LootByCode = {} :: {[string]: string}
local levels = {Comun=1,["Neobișnuit"]=2,Epic=4,Legendar=7,Exotic=9}
for page=1,5 do
	local rows = require(script.Parent:WaitForChild("LootPage"..page) :: ModuleScript)
	for _,row in ipairs(rows) do
		local id = row[1]
		local prev = Config.BlackMarketById[id]
		local item:any = prev or {Id=id,Category="Loot",Level=levels[row[4]],LootOnly=true}
		local pos = #Config.LootIds
		item.Name,item.Family,item.Tier,item.Tint = row[2],row[3],row[4],Color3.fromHex(row[5])
		item.Width,item.Height,item.Text = row[6],row[7],row[8]
		item.Sprite = sheets[math.floor(pos/64)+1].."#"..(pos%64)
		item.Code = row[11]
		if not prev then
			item.Icon=item.Sprite
			if row[9]=="vest" then
				item.Category="Armor"
				Config.ItemSlots[id]={Slot="Armor",Armor=if id=="SS223" then 75 else 35}
			elseif row[10] then
				item.Category="Weapons"
				Config.ItemSlots[id]={Slot="Weapon",Ammo=if row[9]=="smg" or row[9]=="pistol" then "AmmoLight" else "AmmoMedium"}
			end
		end
		Config.BlackMarketById[id]=item
		Config.LootByCode[item.Code]=id
		table.insert(Config.LootIds,id)
	end
end

-- Footprints are width * 10 + height. Hidden drops send only this code.
function Config.Shape(id: string): number
	local item=Config.BlackMarketById[id]
	if item and item.Width then return item.Width*10+item.Height end
	local entry=Config.ItemSlots[id]
	if entry and (entry.Slot=="Armor" or entry.Slot=="Backpack") then return 22 end
	return 11
end

function Config.Area(id: string): number
	local shape=Config.Shape(id)
	return math.floor(shape/10)*(shape%10)
end

function Config.Pack(ids: {string}, sizes: {number}?)
	local cells: {[number]: number} = {}
	local used,last=0,0
	for _,shape in {42,32,22,41,12,21,11} do
		local w,h=math.floor(shape/10),shape%10
		local pos=1
		for i,id in ids do
			if id=="-" or (if sizes then sizes[i] else Config.Shape(id))~=shape then continue end
			while true do
				local free=(pos-1)%6+w<=6
				if free then
					for y=0,h-1 do
						for x=0,w-1 do
							if cells[pos+y*6+x] then free=false break end
						end
					end
				end
				if free then break end
				pos+=1
			end
			for y=0,h-1 do
				for x=0,w-1 do cells[pos+y*6+x]=-1 end
			end
			cells[pos]=i
			last=math.max(last,pos+6*(h-1)+w-1)
			used+=w*h
			pos+=1
		end
	end
	return cells,used,last
end

return Config