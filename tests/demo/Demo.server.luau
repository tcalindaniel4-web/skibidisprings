--!nocheck
-- Demo floor: only in demo.project.json, never in the game project. Two plain platforms far above every map, with one
-- marked booth for each finished feature, so all of it can be tried by hand before the real maps carry their tags.
-- Nothing is saved: a local copy has no data store. It is not a map and not a motel.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
if game.PlaceId ~= 0 or not game:GetService("RunService"):IsStudio() then
	return
end

local Services = game:GetService("ServerScriptService"):WaitForChild("Server"):WaitForChild("Services")
local Data = require(Services.DataService)
local Inventory = require(Services.InventoryService)
local Items = require(Services.WorldItemService)
local Loot = require(Services.LootService)
local Shop = require(Services.BlackMarketService)
local Titles = require(Services.TitleService)
local Travel = require(Services.TravelService)

local HUB = Vector3.new(0, 1500, 4000)
local CITY = Vector3.new(0, 1500, 4600)
Travel.Arrivals.Motel = function(player)
	return CFrame.new(HUB + Vector3.new((player.UserId % 5) * 4 - 8, 3.5, 10))
end
Travel.Arrivals.City = function(player)
	return CFrame.new(CITY + Vector3.new((player.UserId % 5) * 4 - 8, 3.5, 24))
end
workspace:WaitForChild("WorldItems") -- the services are running
local folder = Instance.new("Folder")
folder.Name = "DemoFloor"
folder.Parent = workspace

local function block(name, base, size, at, color, tag, attributes)
	local part = Instance.new("Part")
	part.Name, part.Size, part.Position, part.Anchored = name, size, base + at, true
	part.Color = Color3.fromHex(color or "6C6880")
	part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	for key, value in attributes or {} do
		part:SetAttribute(key, value)
	end
	part.Parent = folder
	if tag then
		CollectionService:AddTag(part, tag)
	end
	return part
end

local function sign(part, title, text)
	local gui = Instance.new("BillboardGui")
	gui.Size, gui.StudsOffsetWorldSpace, gui.MaxDistance = UDim2.fromOffset(250, 62), Vector3.new(0, part.Size.Y / 2 + 2.6, 0), 90
	for index, line in { title, text } do
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency, label.TextStrokeTransparency = 1, 0.3
		label.TextColor3 = if index == 1 then Color3.fromHex("FFC93C") else Color3.new(1, 1, 1)
		label.Font, label.TextSize, label.TextWrapped = if index == 1 then Enum.Font.GothamBlack else Enum.Font.GothamMedium, if index == 1 then 19 else 14, true
		label.Size, label.Position = UDim2.new(1, 0, 0, if index == 1 then 24 else 36), UDim2.fromOffset(0, if index == 1 then 0 else 24)
		label.Text = line
		label.Parent = gui
	end
	gui.Parent = part
end

local function prompt(part, action, object)
	local made = Instance.new("ProximityPrompt")
	made.ActionText, made.ObjectText, made.HoldDuration, made.MaxActivationDistance, made.RequiresLineOfSight = action, object, 0.2, 9, false
	made.Parent = part
	return made
end

local function gate(base, at)
	local part = block("Gate", base, Vector3.new(10, 9, 1), at, "FFC800")
	part.Transparency, part.CanCollide = 0.4, false
	sign(part, "WORLD MAP", "Day Shift, Night Shift, patrol or your plot")
	prompt(part, "Open map", "Exit").Triggered:Connect(Travel.Open)
end

local function drawer(base, x, z, title, theme, place)
	local body = block("Cabinet", base, Vector3.new(4.2, 2.6, 2), Vector3.new(x, 1.3, z), "8A6A4A")
	local face = block("Face", base, Vector3.new(0.4, 0.2, 0.4), Vector3.new(x, 1.5, z + 1.1))
	face.Transparency, face.CanCollide, face.CanQuery = 1, false, false
	face.CFrame = CFrame.new(face.Position) * CFrame.Angles(math.rad(-90), 0, 0)
	Loot.Register({ Kind = "Small", Anchor = face, Title = title, Theme = theme, Location = place, Ignore = { body } })
	return body
end

-- ------------------------------------------------------------------ first floor: shops and hands

block("HubFloor", HUB, Vector3.new(120, 2, 70), Vector3.new(0, -1, 0), "3A3550")
gate(HUB, Vector3.new(0, 4.5, 30))
local cabinet = drawer(HUB, -40, -20, "Cabinet", "Kitchen", "Motel")
sign(cabinet, "PICK UP AND SEARCH", "E on the bottle, E on the medicine, E on the drawer")
local shelf = {}
local function refill()
	for index, goods in { { "SS642", 1 }, { "SS278", -1 } } do
		if not shelf[index] or shelf[index].Where ~= "World" then
			shelf[index] = Items.Place(goods[1], CFrame.new(HUB + Vector3.new(-40 + goods[2], 3.05, -19.5)), { Location = "Motel" })
		end
	end
end
refill()
Items.PlaceCargo("SS516", CFrame.new(HUB + Vector3.new(-26, 1, -18)), { Location = "Motel" })
sign(block("CratePad", HUB, Vector3.new(6, 0.1, 6), Vector3.new(-26, 0.05, -18), "34D399"), "CARRY", "E lifts the crate, E puts it down")
local market = block("Market", HUB, Vector3.new(6, 5, 2), Vector3.new(-10, 2.5, -20), "2D2832")
sign(market, "BLACK MARKET", "Research once, then buy and upgrade")
Shop.AddVendor(market, prompt(market, "Open Black Market", "Black Market"))
local office = block("Office", HUB, Vector3.new(6, 5, 2), Vector3.new(6, 2.5, -20), "466EC8")
sign(office, "TITLE OFFICE", "The first title gives you a plot")
Titles.AddOffice(office, prompt(office, "Open Title Office", "Settlement"))
local machine = block("Counter", HUB, Vector3.new(4, 3, 2), Vector3.new(22, 1.5, -20), "F6C445", "MotelCounter")
sign(machine, "COUNTING STATION", "Turns Dirty Cash into money, 35% fee")
local gift = block("Gift", HUB, Vector3.new(4, 3, 2), Vector3.new(38, 1.5, -20), "FF3D9A")
sign(gift, "TEST BOX", "Rifle, ammo, bandages, things to sell, Dirty Cash, $1,000,000")
prompt(gift, "Take", "Test Box").Triggered:Connect(function(player)
	local data = Data.Get(player)
	if not data then
		return
	end
	for id, count in { AssaultRifle = 1, AmmoMedium = 3, Bandage = 3, SS001 = 2, SS008 = 1, DecoderRare = 1 } do
		if (data.Inventory[id] or 0) < count then
			Inventory.Give(player, id, count - (data.Inventory[id] or 0))
		end
	end
	data.Dirty = math.max(data.Dirty or 0, 20000)
	data.Money = math.max(data.Money, 1000000)
	Data.Refresh(player)
	Inventory.Push(player)
end)

-- ------------------------------------------------------------------ second floor: the city

block("CityFloor", CITY, Vector3.new(420, 2, 150), Vector3.new(60, -1, 0), "2E3A44")
gate(CITY, Vector3.new(0, 4.5, 40))
sign(block("Bank", CITY, Vector3.new(4, 3, 1.6), Vector3.new(-60, 1.5, 0), "468CFF", "BankDesk"), "BANK DESK", "Day Shift: open the account, then deposit")
sign(block("Board", CITY, Vector3.new(3, 5, 0.4), Vector3.new(-40, 2.5, 0), "22D3EE", "JobBoard"), "DAY JOBS", "Day Shift: take the courier job")
sign(block("Depot", CITY, Vector3.new(6, 0.4, 5), Vector3.new(-40, 0.2, 18), "34D399", "CourierDepot", { Title = "Taco Depot" }), "TACO DEPOT", "Pick up the parcel here")
for index = 1, 6 do
	sign(block("Door" .. index, CITY, Vector3.new(4, 7, 0.4), Vector3.new(100 + index * 24, 3.5, 20 + (index % 2) * 20), "8A5CC8", "DeliveryPoint", { Title = "Door " .. index }), "DOOR " .. index, "Courier stop")
end
sign(block("Pier", CITY, Vector3.new(3, 3, 1), Vector3.new(-60, 1.5, 30), "38BDF8", "FishingSpot", { Title = "Demo Pier" }), "FISHING", "Day Shift: press E, then pull when the pulse is green")
sign(block("Crane", CITY, Vector3.new(3, 3, 1), Vector3.new(-80, 1.5, 30), "F0963C", "CraneDesk", { Title = "Demo Crane" }), "CRANE", "Day Shift, job level 5")
for index = 1, 3 do
	sign(block("Car" .. index, CITY, Vector3.new(8, 4, 5), Vector3.new(70 + index * 40, 2, if index == 2 then 60 else -60), "F43F5E", "BrokenCar", { Title = "Demo Car " .. index }), "BROKEN CAR " .. index, "Day Shift, job level 4: road service")
end
local zone = block("HomeZone", CITY, Vector3.new(18, 12, 18), Vector3.new(10, 6, -40), "FFFFFF", "AlarmZone", { Building = "Test Home" })
zone.CanCollide, zone.CanQuery, zone.Transparency = false, false, 0.9
local fuse = block("FuseBox", CITY, Vector3.new(1.2, 1.6, 0.4), Vector3.new(-2, 4, -40), "FF8A3D", "AlarmBox", { Building = "Test Home", Kind = "home", Title = "Test Home" })
block("FuseWall", CITY, Vector3.new(4, 7, 0.4), Vector3.new(-2, 3.5, -40.4), "4A4560")
sign(fuse, "FUSE BOX", "Night Shift: enter the bright room, then cut the alarm within 10 seconds")
sign(drawer(CITY, 10, -44, "Home Drawer", "Bedroom", "City"), "TEST HOME", "Night Shift: search it")
sign(block("Buyer", CITY, Vector3.new(4, 3, 1.6), Vector3.new(-20, 1.5, 0), "FF8A3D", "FenceStop", { Site = "Sunset" }), "NIGHT BUYER", "Night Shift: sell the loot, take the cash from the counter")
sign(block("Duty", CITY, Vector3.new(4, 3, 2), Vector3.new(-80, 1.5, 0), "468CFF", "PoliceDesk"), "POLICE DESK", "On patrol: end the shift here")
sign(block("Console", CITY, Vector3.new(3, 4, 1), Vector3.new(60, 2, -20), "22D3EE", "HeistConsole", { Heist = "bank" }), "BANK HEIST", "Night Shift: needs the Epic Decoder of the Test Box")
for index, letter in { "A", "B" } do
	sign(block("Panel" .. letter, CITY, Vector3.new(2, 3, 1), Vector3.new(32 + index * 14 + (index - 1) * 14, 2, -20), if index == 1 then "FF3D9A" else "A855F7", "HeistPanel", { Heist = "bank", Panel = letter }), "PANEL " .. letter, "Second step")
end
block("Vault", CITY, Vector3.new(8, 8, 1), Vector3.new(60, 4, -34), "8A8F9C", "HeistVault", { Heist = "bank", Angle = 100 })
for _, side in { -1, 1 } do
	block("VaultWall", CITY, Vector3.new(12, 10, 1), Vector3.new(60 + side * 10, 5, -34), "4A4560")
end
local box = block("VaultBox", CITY, Vector3.new(3, 1, 2), Vector3.new(54, 2.6, -46), "F6C445", "HeistBox", { Heist = "bank", Title = "Vault Box 1", Theme = "Jewelry" })
box.CFrame = CFrame.lookAt(box.Position, box.Position + Vector3.yAxis, Vector3.zAxis)
block("Cash", CITY, Vector3.new(2, 1, 1), Vector3.new(66, 1, -44), "34D399", "HeistCash", { Heist = "bank", Id = "cash-1", Amount = 12000 })

-- ------------------------------------------------------------------ players

local function welcome(player)
	player.CharacterAdded:Connect(function(character)
		character:SetAttribute("StreetKidV7", true) -- the real movement script poses this character
	end)
end
Players.PlayerAdded:Connect(welcome)
for _, player in Players:GetPlayers() do
	welcome(player)
end
while task.wait(20) do
	refill()
end
