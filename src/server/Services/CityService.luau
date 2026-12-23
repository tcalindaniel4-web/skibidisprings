--!strict
-- CityService: joins the city map from Blender (model SkibidiSpringsV37, made by Place_Map.luau) with the services of
-- the game. The map stays as it is: this service puts invisible anchors with the tags of docs/overnight/MAP-HANDOFF.md
-- at the places of CityAnchors, adds the few small things the map does not have (job board, parcel boxes, night stalls),
-- and gives the doors, the containers of the shops and the fuse boxes their function. Without that map it does nothing.
--
-- The nine homes wait for Rules.City.Homes: their safes and rooms belong to ResidentialRobberyService.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage.Shared
local Actions = require(Shared.Actions)
local HomeConfig = require(Shared.ResidentialKeyConfig)
local Rules = require(Shared.Rules)
local Doors = require(script.Parent.Parent.Core.Doors)
local Anchors = require(script.Parent.Parent.Core.CityAnchors)
local HeistService = require(script.Parent.HeistService)
local LootService = require(script.Parent.LootService) :: any
local Remotes = require(script.Parent.Remotes)
local ShiftService = require(script.Parent.ShiftService)
local TravelService = require(script.Parent.TravelService)

local CityService = {}

CityService.MapName = "SkibidiSpringsV37"
CityService.Counts = {} :: { [string]: number }
CityService.Doors = {} :: { any } -- every door with a prompt, for tests
CityService.Boxes = {} :: { any } -- every container, for tests

local random = Random.new()
local target = CFrame.identity -- where a point of the map file is in the world
local scale = 1.3
local folder: Folder

local function count(name: string)
	CityService.Counts[name] = (CityService.Counts[name] or 0) + 1
end

local function world(x: number, y: number, z: number): CFrame
	return target * CFrame.new(x * scale, y * scale, z * scale)
end

-- A point of the map file in the world, for tests.
function CityService.At(x: number, y: number, z: number): Vector3
	return world(x, y, z).Position
end

-- ------------------------------------------------------------------ small things the map does not have

local PURPLE, DARK, WOOD, STEEL = Color3.fromRGB(150, 70, 240), Color3.fromRGB(36, 32, 52), Color3.fromRGB(150, 108, 66), Color3.fromRGB(120, 124, 140)

type Build = { Model: Model, At: CFrame } -- At: on the floor below the anchor, -Z looks at the player

local function piece(build: Build, name: string, size: Vector3, offset: Vector3, color: Color3, material: Enum.Material?): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = build.At * CFrame.new(offset)
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.Anchored, part.CanTouch = true, false
	part.Parent = build.Model
	return part
end

local function write(part: Part, text: string, color: Color3)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = color
	label.Text = text
	label.Parent = gui
	gui.Parent = part
end

local PROPS: { [string]: (Build, string) -> () } = {
	Board = function(b)
		for _, x in { -2.2, 2.2 } do
			piece(b, "Post", Vector3.new(0.3, 6.4, 0.3), Vector3.new(x, 3.2, 0.4), STEEL, Enum.Material.Metal)
		end
		write(piece(b, "Panel", Vector3.new(4.8, 3, 0.25), Vector3.new(0, 3.9, 0.3), DARK), "DAY JOBS\ncourier · taxi · repairs · freight", Color3.fromRGB(235, 228, 255))
		write(piece(b, "Header", Vector3.new(4.8, 0.9, 0.35), Vector3.new(0, 5.9, 0.3), PURPLE), "JOB BOARD", Color3.new(1, 1, 1))
	end,
	Depot = function(b)
		piece(b, "Counter", Vector3.new(9.4, 2.4, 2), Vector3.new(0, 1.2, 0.3), DARK)
		piece(b, "Top", Vector3.new(9.8, 0.2, 2.4), Vector3.new(0, 2.5, 0.3), WOOD, Enum.Material.Wood)
		write(piece(b, "Sign", Vector3.new(6, 1.2, 0.25), Vector3.new(0, 1.3, -0.8), PURPLE), "PARCEL DEPOT", Color3.new(1, 1, 1))
	end,
	Cargo = function(b)
		piece(b, "Counter", Vector3.new(6, 2.4, 2), Vector3.new(0, 1.2, 0.3), DARK)
		piece(b, "Top", Vector3.new(6.4, 0.2, 2.4), Vector3.new(0, 2.5, 0.3), STEEL, Enum.Material.Metal)
		write(piece(b, "Sign", Vector3.new(5, 1.1, 0.25), Vector3.new(0, 1.3, -0.8), Color3.fromRGB(240, 150, 50)), "CARGO DESK", DARK)
	end,
	Parcel = function(b, title)
		piece(b, "Box", Vector3.new(2, 2.9, 0.9), Vector3.new(0, 1.45, 0.2), PURPLE)
		piece(b, "Slot", Vector3.new(1.5, 0.2, 0.1), Vector3.new(0, 2.3, -0.28), DARK)
		write(piece(b, "Label", Vector3.new(1.7, 0.8, 0.1), Vector3.new(0, 1.5, -0.28), DARK), string.upper(title), Color3.fromRGB(235, 228, 255))
	end,
	Scrap = function(b)
		for index, spot in { Vector3.new(-3.2, 0.7, 1.8), Vector3.new(-0.6, 0.9, 2.1), Vector3.new(2.4, 0.7, 1.9), Vector3.new(0.8, 2, 2.2) } do
			local part = piece(b, "Scrap", Vector3.new(2, 1.4, 1.8), spot, if index % 2 == 0 then STEEL else Color3.fromRGB(170, 96, 60), Enum.Material.CorrodedMetal)
			part.CFrame *= CFrame.Angles(0, index * 0.7, 0)
		end
		write(piece(b, "Sign", Vector3.new(3.4, 1.1, 0.25), Vector3.new(0, 4, 3), Color3.fromRGB(60, 170, 90)), "SCRAP", Color3.new(1, 1, 1))
		piece(b, "Post", Vector3.new(0.25, 3.5, 0.25), Vector3.new(0, 1.75, 3.1), STEEL, Enum.Material.Metal)
	end,
	Pallets = function(b, title)
		piece(b, "Pallet", Vector3.new(9.4, 0.5, 2.6), Vector3.new(0, 0.25, 0.4), WOOD, Enum.Material.WoodPlanks)
		for _, x in { -3, 0, 3 } do
			piece(b, "Stack", Vector3.new(2.6, 2.6, 2.2), Vector3.new(x, 1.3, 3), Color3.fromRGB(196, 158, 108), Enum.Material.Cardboard)
		end
		write(piece(b, "Sign", Vector3.new(4.4, 1, 0.2), Vector3.new(0, 3.2, 1.8), DARK), string.upper(title), Color3.fromRGB(255, 214, 90))
	end,
	Bay = function(b, title)
		for _, x in { -4.6, 4.6 } do
			local line = piece(b, "Line", Vector3.new(0.4, 0.06, 7), Vector3.new(x, 0.03, 0), Color3.fromRGB(255, 200, 50))
			line.CanCollide = false
		end
		piece(b, "Post", Vector3.new(0.3, 6, 0.3), Vector3.new(0, 3, 3.6), STEEL, Enum.Material.Metal)
		write(piece(b, "Sign", Vector3.new(3.6, 1.6, 0.25), Vector3.new(0, 5.4, 3.4), DARK), string.upper(title), Color3.fromRGB(255, 214, 90))
	end,
	Taxi = function(b, title)
		piece(b, "Post", Vector3.new(0.3, 7, 0.3), Vector3.new(0, 3.5, 0.2), STEEL, Enum.Material.Metal)
		write(piece(b, "Header", Vector3.new(3, 1, 0.3), Vector3.new(0, 6.6, 0), Color3.fromRGB(255, 205, 50)), "TAXI", DARK)
		write(piece(b, "Name", Vector3.new(3, 0.9, 0.25), Vector3.new(0, 5.6, 0), DARK), string.upper(title), Color3.fromRGB(255, 226, 130))
	end,
	-- the parked car itself belongs to the map; only a warning triangle stands in front of it
	Warn = function(b)
		for _, side in { -1, 1 } do
			local bar = piece(b, "Bar", Vector3.new(0.18, 1.7, 0.12), Vector3.new(side * 0.42, 0.8, -0.3), Color3.fromRGB(255, 70, 60), Enum.Material.Neon)
			bar.CFrame *= CFrame.Angles(0, 0, side * math.rad(30))
			bar.CanCollide = false
		end
		piece(b, "Base", Vector3.new(1.9, 0.18, 0.4), Vector3.new(0, 0.12, -0.3), Color3.fromRGB(255, 70, 60), Enum.Material.Neon).CanCollide = false
	end,
	Rod = function(b)
		piece(b, "Holder", Vector3.new(0.4, 2.6, 0.4), Vector3.new(0, 1.3, 0), WOOD, Enum.Material.Wood)
		local rod = piece(b, "Rod", Vector3.new(0.12, 7, 0.12), Vector3.new(0, 4.6, 1.7), DARK)
		rod.CFrame *= CFrame.Angles(math.rad(40), 0, 0)
		rod.CanCollide = false
		piece(b, "Bucket", Vector3.new(1.1, 1, 1.1), Vector3.new(1.6, 0.5, 0), Color3.fromRGB(80, 170, 230))
		write(piece(b, "Sign", Vector3.new(2, 0.8, 0.15), Vector3.new(0, 2.3, -0.3), Color3.fromRGB(30, 110, 170)), "FISHING", Color3.new(1, 1, 1))
	end,
	Crane = function(b)
		piece(b, "Desk", Vector3.new(3, 2.6, 1.2), Vector3.new(0, 1.3, 0.3), DARK, Enum.Material.Metal)
		for index, color in { Color3.fromRGB(80, 230, 120), Color3.fromRGB(255, 205, 50), Color3.fromRGB(255, 80, 80) } do
			piece(b, "Light", Vector3.new(0.35, 0.2, 0.35), Vector3.new((index - 2) * 0.8, 2.7, 0.1), color, Enum.Material.Neon)
		end
		write(piece(b, "Sign", Vector3.new(2.6, 0.9, 0.15), Vector3.new(0, 1.5, -0.35), Color3.fromRGB(240, 150, 50)), "CRANE", DARK)
	end,
	Table = function(b)
		piece(b, "Top", Vector3.new(3.2, 0.25, 3.2), Vector3.new(0, 2.6, 0), WOOD, Enum.Material.Wood)
		piece(b, "Leg", Vector3.new(0.5, 2.5, 0.5), Vector3.new(0, 1.25, 0), DARK, Enum.Material.Metal)
	end,
	Screen = function(b)
		piece(b, "Post", Vector3.new(0.25, 3.4, 0.25), Vector3.new(0, 1.7, 0.15), STEEL, Enum.Material.Metal)
		piece(b, "Case", Vector3.new(2, 1.4, 0.25), Vector3.new(0, 4, 0.1), DARK, Enum.Material.Metal)
		write(piece(b, "Glass", Vector3.new(1.8, 1.2, 0.06), Vector3.new(0, 4, -0.05), Color3.fromRGB(20, 60, 90), Enum.Material.Glass), "ACCESS", Color3.fromRGB(110, 230, 255))
	end,
	Note = function(b)
		piece(b, "Clip", Vector3.new(0.9, 1.2, 0.08), Vector3.zero, WOOD, Enum.Material.Wood)
		piece(b, "Paper", Vector3.new(0.75, 1, 0.05), Vector3.new(0, -0.05, -0.06), Color3.fromRGB(255, 244, 200))
	end,
	Panel = function(b)
		piece(b, "Case", Vector3.new(1.5, 1.5, 0.3), Vector3.new(0, 4.2, 0.1), DARK, Enum.Material.Metal)
		for index, color in { Color3.fromRGB(255, 110, 200), Color3.fromRGB(70, 220, 255), Color3.fromRGB(255, 205, 70), Color3.fromRGB(170, 90, 255) } do
			piece(b, "Light", Vector3.new(0.4, 0.4, 0.08), Vector3.new(if index % 2 == 0 then 0.3 else -0.3, if index > 2 then 3.9 else 4.5, -0.08), color, Enum.Material.Neon)
		end
	end,
	Stall = function(b)
		piece(b, "Table", Vector3.new(4, 0.2, 1.8), Vector3.new(0, 2.6, 0.2), WOOD, Enum.Material.Wood)
		for _, x in { -1.7, 1.7 } do
			piece(b, "Leg", Vector3.new(0.2, 2.5, 1.4), Vector3.new(x, 1.25, 0.2), DARK, Enum.Material.Metal)
		end
		piece(b, "Lamp", Vector3.new(0.4, 0.5, 0.4), Vector3.new(1.6, 2.95, 0.6), Color3.fromRGB(255, 190, 90), Enum.Material.Neon)
		write(piece(b, "Cloth", Vector3.new(3.4, 1.3, 0.08), Vector3.new(0, 1.8, -0.7), PURPLE), "WE BUY", Color3.new(1, 1, 1))
		CollectionService:AddTag(b.Model, "NightVendor")
	end,
}

-- ------------------------------------------------------------------ anchors

-- Where a job puts its parcel down, and where a buyer lays the cash: the anchor is the top of the counter.
local SURFACE: { [string]: Vector3 } = {
	CourierDepot = Vector3.new(9, 0.1, 1.6), RecyclePile = Vector3.new(9, 0.1, 1.4), KitchenCounter = Vector3.new(6, 0.1, 1.2),
	PalletRow = Vector3.new(9, 0.1, 2), FreightBay = Vector3.new(8, 0.1, 2), FenceStop = Vector3.new(3, 0.1, 1.2), CargoReceiver = Vector3.new(5, 0.1, 1.6),
}
-- Height of that surface over the floor, for the things built above. Zero: the parcel lies on the ground.
local TOP: { [string]: number } = { Depot = 2.6, Pallets = 0.5, Scrap = 0.05, Bay = 0.05, Stall = 2.7, Cargo = 2.6 }

local arrivals: { [string]: { CFrame } } = { City = {}, Police = {} }

local function place(line: string)
	local v = line:split(",")
	local tag, prop = v[1], v[7]
	local x, y, z, yaw, floor = tonumber(v[2]) :: number, tonumber(v[3]) :: number, tonumber(v[4]) :: number, tonumber(v[5]) :: number, tonumber(v[6]) :: number
	local toPlayer = Vector3.new(math.cos(yaw), math.sin(yaw), 0)
	local facing = target.Rotation * toPlayer
	local at = world(x, y, z).Position
	local ground = world(x, y, floor).Position
	if tag == "Arrival" then
		table.insert(arrivals.Police, CFrame.lookAlong(ground + Vector3.new(0, 3.2, 0), facing))
		return
	end
	local part = Instance.new("Part")
	part.Name = tag
	part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery = true, false, false, false
	part.Transparency = 1
	part.Size = SURFACE[tag] or Vector3.one
	part.CFrame = CFrame.lookAlong(at, facing)
	local title = tag
	for key, value in (v[8] or ""):gmatch("([^;=]+)=([^;]+)") do
		part:SetAttribute(key, tonumber(value) or value)
		if key == "Title" then
			title = value
		end
	end
	if prop ~= "" then
		local model = Instance.new("Model")
		model.Name = tag .. " " .. prop
		PROPS[prop]({ Model = model, At = CFrame.lookAlong(if prop == "Note" then at else ground, facing) }, title)
		model.Parent = folder
		if TOP[prop] then
			part.CFrame = CFrame.lookAlong(ground + Vector3.new(0, TOP[prop], 0), facing)
		end
	end
	if tag == "HeistCash" then
		part.Transparency = 0
		part.Size = Vector3.new(1.8, 0.8, 1.1)
		part.CFrame += Vector3.new(0, 0.4, 0)
		part.Color = if tostring(part:GetAttribute("Id")):sub(1, 4) == "Gold" then Color3.fromRGB(255, 200, 60) else Color3.fromRGB(80, 190, 110)
		part.Material = if tostring(part:GetAttribute("Id")):sub(1, 4) == "Gold" then Enum.Material.Metal else Enum.Material.SmoothPlastic
	elseif tag == "HeistBox" then
		-- a container is searched from its front: like the points of the map, up of the part is the back of the box
		part.CFrame = CFrame.fromMatrix(at, Vector3.yAxis:Cross(facing), -facing, Vector3.yAxis)
	end
	part.Parent = folder
	count(tag)
	if tag == "ExitGate" then
		part.Name = "ExitGate"
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText, prompt.ObjectText = "Open map", "City Checkpoint"
		prompt.HoldDuration, prompt.MaxActivationDistance, prompt.RequiresLineOfSight = 0.3, 16, false
		prompt.Parent = part
		prompt.Triggered:Connect(function(player: Player)
			CityService.Exit(player, part)
		end)
		return
	end
	CollectionService:AddTag(part, tag)
end

function CityService.Exit(player: Player, part: BasePart)
	local character = player.Character
	if character and player:GetAttribute("Location") == "City" and (Actions.Where(character) - part.Position).Magnitude < 20 then
		TravelService.Open(player)
	end
end

-- ------------------------------------------------------------------ moving parts

type Mover = { Model: Model, Open: (boolean, number?) -> () }

-- A door, drawer or lid of the map. Its pivot is the hinge and has the axes of the file: X along the furniture,
-- -Y out of its front, Z up. swing and tilt are radians, slide and lift are units of the file.
local function mover(model: Model, most: number?): Mover
	local closed = model:GetPivot()
	local function number(name: string): number
		return (model:GetAttribute(name) :: number?) or 0
	end
	local swing, tilt, slide, lift = number("swing"), number("tilt"), number("slide") * scale, number("lift") * scale
	if most then
		swing = math.sign(swing) * math.min(math.abs(swing), most)
	end
	local solid: { BasePart } = {}
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part.CanCollide then
			table.insert(solid, part)
		end
	end
	local alpha = Instance.new("NumberValue")
	alpha.Changed:Connect(function(value: number)
		model:PivotTo(closed * CFrame.new(0, -slide * value, lift * value) * CFrame.Angles(tilt * value, 0, swing * value))
	end)
	local tween: Tween?
	return {
		Model = model,
		Open = function(open: boolean, seconds: number?)
			if tween then
				tween:Cancel()
			end
			for _, part in solid do
				part.CanCollide = false -- a moving door never pushes or traps anybody
			end
			model:SetAttribute("Open", open)
			local now = TweenService:Create(alpha, TweenInfo.new(seconds or 0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { Value = if open then 1 else 0 })
			tween = now
			now.Completed:Once(function(state: Enum.PlaybackState)
				if state == Enum.PlaybackState.Completed then
					for _, part in solid do
						part.CanCollide = true
					end
				end
			end)
			now:Play()
		end,
	}
end

-- ------------------------------------------------------------------ doors

local HEISTS: { [string]: string } = {
	["Skibidi Springs Bank"] = "bank", ["Skibidi PD"] = "station", ["Sigma Exchange"] = "exchange", ["Lagoon Grand Resort"] = "hotel",
	["Pixel Crown Casino"] = "casino", ["Luna Rizz"] = "club", ["Museum of Modern Art"] = "museum",
}
local MAJOR: { [string]: boolean } = {
	["Skibidi PD"] = true, ["Luna Rizz"] = true, ["Sigma Exchange"] = true, ["Skibidi Springs Bank"] = true,
	["Pixel Crown Casino"] = true, ["Lagoon Grand Resort"] = true, ["Museum of Modern Art"] = true,
}

local function running(property: string): boolean
	local heist = HEISTS[property] and HeistService.State[HEISTS[property]]
	return heist ~= nil and heist.State ~= "Available" and heist.State ~= "Cooldown"
end

local function near(player: Player, at: Vector3, reach: number): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return character ~= nil and humanoid ~= nil and humanoid.Health > 0 and not humanoid.SeatPart
		and player:GetAttribute("Location") == "City" and (Actions.Where(character) - at).Magnitude <= reach
end

local function anybody(at: Vector3, reach: number): boolean
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character and (Actions.Where(character) - at).Magnitude < reach then
			return true
		end
	end
	return false
end

-- Who came through an inner door while the heist ran always gets out again.
local guests: { [string]: { [Player]: number } } = {}
local OUT = 600

local function guest(property: string, player: Player): boolean
	local since = guests[property] and guests[property][player]
	return since ~= nil and os.clock() - since < OUT
end

-- What the E key does on a door.
function CityService.UseDoor(player: Player, door: any): boolean
	if not near(player, door.At, 10) then
		return false
	elseif door.IsOpen then
		if door.Forced then
			return false -- the lock is broken, it stays open
		end
		door.Set(false)
		return true
	end
	local heist = running(door.Property)
	door.Place.Heist = heist or guest(door.Property, player)
	local answer = Doors.Ask(door.Place, ShiftService.Mode(), player:GetAttribute("Role") :: string?)
	if not answer.Ok then
		if answer.Reason ~= "" then
			Remotes.Notify:FireClient(player, answer.Reason, "info")
		end
		return false
	end
	if heist then
		local list = guests[door.Property] or {}
		guests[door.Property] = list
		for _, other in Players:GetPlayers() do
			if near(other, door.At, 40) then
				list[other] = os.clock()
			end
		end
	end
	door.Forced = answer.Forced == true
	door.Set(true)
	return true
end

-- The prompt says before the click how long it takes. It is the same for everybody, so it follows the shift.
local function label(door: any)
	door.Place.Heist = running(door.Property)
	local answer = Doors.Ask(door.Place, ShiftService.Mode(), "Criminal")
	local prompt: ProximityPrompt = door.Prompt
	prompt.ActionText = if door.IsOpen then "Close" elseif answer.Forced then "Force the door" else "Open"
	prompt.HoldDuration = if door.IsOpen then Doors.Push else answer.Hold or Doors.Push
	prompt.Enabled = not (door.IsOpen and door.Forced)
end

local function middle(model: Model): CFrame
	local box = model:GetBoundingBox()
	return CFrame.new(box.Position) * model:GetPivot().Rotation
end

local function addDoor(leaves: { Model }, property: string, lock: string, vault: boolean)
	local at = Vector3.zero
	for _, leaf in leaves do
		at += middle(leaf).Position / #leaves
	end
	local movers = {}
	for _, leaf in leaves do
		table.insert(movers, mover(leaf))
	end
	local handle = Instance.new("Part")
	handle.Name = "Door " .. property
	handle.Size = Vector3.new(0.4, 0.4, 0.4)
	handle.Transparency = 1
	handle.Anchored, handle.CanCollide, handle.CanTouch, handle.CanQuery = true, false, false, false
	handle.Position = at
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "DoorPrompt"
	prompt.ObjectText = if vault then "Vault Door" else "Door"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 7
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("Reach", 7)
	prompt.Parent = handle
	CollectionService:AddTag(prompt, "AimPrompt")
	local door: any = {
		Property = property, At = at, IsOpen = false, Forced = false, Since = 0, Prompt = prompt, Leaves = leaves,
		Place = { Lock = lock, Major = MAJOR[property] == true, Station = property == "Skibidi PD", Vault = vault },
	}
	door.Set = function(open: boolean)
		door.IsOpen, door.Since = open, os.clock()
		if not open then
			door.Forced = false
		end
		for _, each in movers do
			each.Open(open, if vault then 1.8 else 0.45)
		end
		label(door)
	end
	prompt.Triggered:Connect(function(player: Player)
		CityService.UseDoor(player, door)
	end)
	label(door)
	handle.Parent = folder
	table.insert(CityService.Doors, door)
	count("Doors")
end

local function wireDoors(interactive: Instance)
	for _, building in interactive:GetChildren() do
		local leaves = {}
		for _, model in building:GetChildren() do
			local kind = model:GetAttribute("Interactive")
			local lock = tostring(model:GetAttribute("lock") or "")
			local property = tostring(model:GetAttribute("Property") or "")
			local home = HomeConfig.Homes[property] ~= nil
			if model:IsA("Model") and (kind == "Door" or (kind == "VaultDoor" and not lock:find("_key$") and not MAJOR[property])) and lock ~= "hidden" and (Rules.City.Homes or not home) then
				table.insert(leaves, { Model = model, Lock = lock, Property = property, Vault = kind == "VaultDoor", At = middle(model), Width = model:GetExtentsSize().Magnitude })
			end
		end
		-- two leaves of one opening move together
		local used: { [any]: boolean } = {}
		for index, leaf in leaves do
			if used[leaf] then
				continue
			end
			used[leaf] = true
			local group = { leaf.Model }
			local best, gap = nil, 4.2 * scale
			for other = index + 1, #leaves do
				local second = leaves[other]
				local between = second.At.Position - leaf.At.Position
				local along = math.abs(between:Dot(leaf.At.RightVector))
				if not used[second] and second.Lock == leaf.Lock and second.Property == leaf.Property and between.Magnitude < gap and along > between.Magnitude * 0.98
					and math.abs(leaf.At.RightVector:Dot(second.At.RightVector)) > 0.98 and (leaf.Model:GetPivot().Position - second.Model:GetPivot().Position).Magnitude > between.Magnitude * 1.5 then
					best, gap = second, between.Magnitude
				end
			end
			if best then
				used[best] = true
				table.insert(group, best.Model)
			end
			addDoor(group, leaf.Property, leaf.Lock, leaf.Vault)
		end
	end
end

local function watchDoors()
	while true do
		task.wait(1)
		for _, door in CityService.Doors do
			if door.IsOpen and Doors.Shuts(door.Forced, door.Since, os.clock(), anybody(door.At, Doors.Away)) then
				door.Set(false)
			end
		end
	end
end

function CityService.Relabel()
	for _, door in CityService.Doors do
		label(door)
	end
end

-- ------------------------------------------------------------------ containers of the shops and the street

type Spec = { string } -- kind of container, title, theme of the loot (empty: the theme of the shop)
local CONTAINERS: { [string]: Spec } = {
	CashRegister = { "Small", "Cash Register", "Jewelry" }, Register = { "Small", "Cash Register", "Jewelry" }, Drawer = { "Small", "Filing Cabinet", "Office" },
	DrawerSmall = { "Small", "Drawer", "Bedroom" }, DrawerLarge = { "Large", "Cabinet", "Office" }, Desk = { "Small", "Desk", "Office" },
	Locker = { "Small", "Locker", "Wardrobe" }, Wardrobe = { "Large", "Wardrobe", "Wardrobe" }, Suitcase = { "Small", "Suitcase", "Wardrobe" }, Bag = { "Small", "Bag", "Wardrobe" },
	JewelryBox = { "Small", "Jewelry Box", "Jewelry" }, Fridge = { "Small", "Fridge", "Kitchen" }, Washer = { "Small", "Washing Machine", "Wardrobe" },
	Toolbox = { "Small", "Toolbox", "Workshop" }, ToolWall = { "Large", "Tool Wall", "Workshop" }, Shelf = { "Large", "Shelf", "" }, Rack = { "Large", "Clothes Rack", "Wardrobe" },
	DisplayCase = { "Large", "Display Case", "" }, Vitrine = { "Large", "Display Cabinet", "Jewelry" }, Dumpster = { "Small", "Dumpster", "Workshop" },
	Crate = { "Large", "Crate", "Workshop" }, Container = { "Large", "Shipping Container", "Trunk" }, Trunk = { "Large", "Trunk", "Trunk" },
	Safe = { "Safe", "Safe", "Safe" }, SafeSmall = { "Safe", "Safe", "Safe" }, SafeLarge = { "Vault", "Large Safe", "Safe" },
	MedicalFridge = { "Small", "Medical Fridge", "Medical" }, MedicalShelf = { "Large", "Medical Shelf", "Medical" }, MedicalCabinet = { "Large", "Medical Cabinet", "Medical" },
	WeaponWall = { "Large", "Weapon Wall", "Weapons" }, WeaponCase = { "Large", "Weapon Case", "Weapons" }, WeaponCabinet = { "Large", "Weapon Cabinet", "Weapons" }, guncab = { "Large", "Weapon Cabinet", "Weapons" },
	WeaponCrate = { "Large", "Weapon Crate", "Weapons" }, AmmoShelf = { "Large", "Ammo Shelf", "Weapons" }, GunLocker = { "Large", "Gun Locker", "Weapons" },
	BagRack = { "Large", "Bag Rack", "Wardrobe" }, GearIsland = { "Large", "Gear Table", "Wardrobe" }, ArmorStand = { "Small", "Armor Stand", "Wardrobe" },
	MaskShelf = { "Small", "Mask Shelf", "Wardrobe" }, GearCrates = { "Large", "Gear Crate", "Workshop" },
}
-- These belong to the heist of their building: a major place only gives them away through its objectives.
local HEIST_ONLY: { [string]: boolean } = {
	SafeLarge = true, DepositBox = true, GoldStack = true, GoldPile = true, CashPile = true, Evidence = true, ServerRack = true, Computer = true,
	Painting = true, ArtCrate = true, Vitrine = true, WeaponCrate = true, GunLocker = true, Safe = true,
}
local THEMES: { [string]: string } = {
	["Donut Drip"] = "Kitchen", ["Six Seven Mart"] = "Kitchen", ["Pizzeria Piazza Verde"] = "Kitchen", ["Tideway Fuel and Market"] = "Kitchen",
	["Aura Electronics"] = "Office", ["Final Boss Arcade"] = "Office", ["Drip Laundry"] = "Wardrobe", ["Wave Check Surf"] = "Wardrobe", ["Skrrt Garage"] = "Workshop",
	["Capi Karat"] = "Jewelry", ["SigmaCare Pharmacy"] = "Medical", ["MedRush Pharmacy"] = "Medical", ["Trigger District"] = "Weapons", ["Brrr Arms"] = "Weapons",
	["Loot District"] = "Wardrobe", ["Sigma Supply"] = "Wardrobe", ["Skibidi PD"] = "Office", ["Museum of Modern Art"] = "Jewelry",
}
local MOVING: { [string]: number } = { Drawer = 0.35, LootDoor = 0.45, Lid = 0.5, SafeDoor = 0.9, CashTray = 0.3, FridgeDoor = 0.45 }

local function wireContainers(points: Instance, interactive: Instance)
	-- every drawer, lid and safe door opens with the nearest loot point of its building
	local byProperty: { [string]: { BasePart } } = {}
	local parts: { [BasePart]: { Mover } } = {}
	for _, point in points:GetChildren() do
		local kind = point:GetAttribute("LootKind") :: string?
		local property = tostring(point:GetAttribute("Property") or "")
		if not point:IsA("BasePart") or point:GetAttribute("Kind") ~= "LOOT" or HomeConfig.Homes[property] then
			continue
		elseif not kind or not CONTAINERS[kind] or (MAJOR[property] and HEIST_ONLY[kind]) then
			count("Left out")
			continue
		end
		byProperty[property] = byProperty[property] or {}
		table.insert(byProperty[property], point)
		parts[point] = {}
	end
	for _, building in interactive:GetChildren() do
		for _, model in building:GetChildren() do
			local kind = tostring(model:GetAttribute("Interactive"))
			if not model:IsA("Model") or not MOVING[kind] or model:GetAttribute("uid") then
				continue
			end
			local best: BasePart?, gap = nil, 2.2 * scale
			for _, point in byProperty[tostring(model:GetAttribute("Property"))] or {} do
				local away = model:GetPivot().Position - point.Position
				local distance = (away * Vector3.new(1, 0.5, 1)).Magnitude
				if distance < gap then
					best, gap = point, distance
				end
			end
			if best then
				table.insert(parts[best], mover(model, math.rad(HomeConfig.AjarDegrees[kind] or 110)))
			end
		end
	end
	for property, list in byProperty do
		for _, point in list do
			local spec = CONTAINERS[point:GetAttribute("LootKind") :: string]
			local movers = parts[point]
			local models: { Instance } = {}
			for _, each in movers do
				table.insert(models, each.Model)
			end
			local function move(open: boolean)
				for _, each in movers do
					each.Open(open, MOVING[tostring(each.Model:GetAttribute("Interactive"))])
				end
			end
			table.insert(CityService.Boxes, LootService.Register({
				Kind = spec[1], Anchor = point, Location = "City", Title = spec[2], Theme = if spec[3] ~= "" then spec[3] else THEMES[property] or "Workshop", Ignore = models,
				OnOpen = function()
					move(true)
				end,
				OnReset = function()
					move(false)
				end,
			}))
			count("Containers")
		end
	end
end

-- ------------------------------------------------------------------ alarms, arrivals and lamps

local function wireAlarms(points: Instance)
	local zoned: { [string]: boolean } = {}
	for line in Anchors.Zones:gmatch("[^\n]+") do
		local v = line:split(",")
		local building = v[1]
		if HomeConfig.Homes[building] and not Rules.City.Homes then
			continue
		end
		local n = {}
		for index = 2, 8 do
			n[index - 1] = tonumber(v[index]) :: number
		end
		local zone = Instance.new("Part")
		zone.Name = "AlarmZone " .. building
		zone.Size = Vector3.new(n[4], n[5], n[6]) * scale
		zone.CFrame = world(n[1], n[2], n[3] + n[6] / 2) * CFrame.Angles(0, 0, math.rad(n[7]))
		zone.Transparency = 1
		zone.Anchored, zone.CanCollide, zone.CanTouch, zone.CanQuery = true, false, false, false
		zone:SetAttribute("Building", building)
		CollectionService:AddTag(zone, "AlarmZone")
		zone.Parent = folder
		zoned[building] = true
		count("Zones")
	end
	for _, point in points:GetChildren() do
		local building = tostring(point:GetAttribute("Property") or "")
		if point:IsA("BasePart") and point:GetAttribute("Kind") == "ALARM" and zoned[building] then
			-- the map has drawn the box already: the part only carries the prompt and the light
			local part = Instance.new("Part")
			part.Name = "Fuse Box " .. building
			part.Size = Vector3.new(1.2, 1.6, 0.4)
			part.CFrame = CFrame.fromMatrix(point.Position, -point.CFrame.RightVector, -point.CFrame.LookVector, point.CFrame.UpVector)
			part.Transparency = 1
			part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery = true, false, false, false
			part:SetAttribute("OwnModel", true)
			part:SetAttribute("Building", building)
			part:SetAttribute("Title", building)
			part:SetAttribute("Kind", if HomeConfig.Homes[building] then "home" else "store")
			local led = Instance.new("Part")
			led.Name = "Led"
			led.Size = Vector3.new(0.18, 0.18, 0.1)
			led.CFrame = part.CFrame * CFrame.new(0.3, 0.95, -0.2)
			led.Material = Enum.Material.Neon
			led.Color = Color3.fromRGB(255, 150, 40)
			led.Anchored, led.CanCollide, led.CanTouch, led.CanQuery = true, false, false, false
			led.Parent = part
			part.Parent = folder
			CollectionService:AddTag(part, "AlarmBox")
			count("Alarms")
		end
	end
end

local function wireArrivals(points: Instance)
	for _, point in points:GetChildren() do
		if point:IsA("BasePart") and point.Name:match("^SPAWN_Player_%d | %a+_Checkpoint$") then
			-- the points of the map look along +Y of the file
			table.insert(arrivals.City, CFrame.lookAlong(point.Position + Vector3.new(0, 3.2, 0), point.CFrame.UpVector * Vector3.new(1, 0, 1)))
			count("Arrivals")
		end
	end
	TravelService.Arrivals.City = function(player: Player): CFrame?
		local list = if player:GetAttribute("Role") == "Police" and #arrivals.Police > 0 then arrivals.Police else arrivals.City
		return if #list > 0 then list[random:NextInteger(1, #list)] else nil
	end
end

local function wireLamps(map: Instance)
	local lights: { Light } = {}
	for _, name in { "Lamps", "Points" } do
		local group = map:FindFirstChild(name)
		for _, light in if group then group:GetDescendants() else {} do
			if light:IsA("SpotLight") or light:IsA("PointLight") then
				table.insert(lights, light)
			end
		end
	end
	local function switch()
		local night = workspace:GetAttribute("CityMode") ~= "Day"
		for _, light in lights do
			light.Enabled = night
		end
		CityService.Relabel()
	end
	workspace:GetAttributeChangedSignal("CityMode"):Connect(switch)
	switch()
end

-- ------------------------------------------------------------------ start

function CityService.Wire(map: Model): boolean
	local points, interactive = map:FindFirstChild("Points"), map:FindFirstChild("Interactive")
	local reference = points and points:FindFirstChild(Anchors.Reference[1] :: string)
	if not points or not interactive or not reference or not reference:IsA("BasePart") then
		warn("[CityService] " .. map.Name .. " has no points; the city stays without functions")
		return false
	end
	local r = Anchors.Reference :: { any }
	scale = (map:GetAttribute("Scale") :: number?) or 1.3
	target = reference.CFrame * CFrame.new(r[2] * scale, r[3] * scale, r[4] * scale, r[5], r[6], r[7], r[8]):Inverse()
	folder = Instance.new("Folder")
	folder.Name = "CityAnchors"
	folder.Parent = map
	for line in Anchors.Places:gmatch("[^\n]+") do
		place(line)
	end
	for _, model in interactive:GetDescendants() do
		local heist = HEISTS[tostring(model:GetAttribute("Property") or "")]
		if heist and model:IsA("Model") and model:GetAttribute("Interactive") == "VaultDoor" then
			model:SetAttribute("Heist", heist)
			CollectionService:AddTag(model, "HeistVault")
		end
	end
	wireAlarms(points)
	wireContainers(points, interactive)
	wireDoors(interactive)
	wireArrivals(points)
	wireLamps(map)
	table.insert(HeistService.Changed, CityService.Relabel)
	Players.PlayerRemoving:Connect(function(player: Player)
		for _, list in guests do
			list[player] = nil
		end
	end)
	task.spawn(watchDoors)
	return true
end

function CityService.Start()
	local map = workspace:FindFirstChild(CityService.MapName, true)
	if map and map:IsA("Model") and CityService.Wire(map) then
		local c = CityService.Counts
		print(string.format("[CityService] %d doors, %d containers, %d alarms, %d job places", c.Doors or 0, c.Containers or 0, c.Alarms or 0, (c.DeliveryPoint or 0) + (c.CustomerTable or 0) + (c.RecycleBin or 0) + (c.FreightBay or 0)))
	end
end

return CityService
