--!strict
-- WorldBuilder: makes sure each map exists in Workspace.Maps.
-- If you build a map yourself in Studio (Workspace.Maps.Motel, .City, .Settlement),
-- it is used as is. Only missing maps or missing key parts get a simple placeholder.
--
-- Key parts each map needs (names matter):
--   Spawn       - where players appear
--   ExitGate    - has a ProximityPrompt that opens the world map
--   TitleOffice - (Motel only) has a ProximityPrompt to buy Settlement titles
--   BlackMarket - (Motel only) the trailer; its ProximityPrompt opens the Black Market

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local MapBuilders = require(script.Parent.MapBuilders)

local WorldBuilder = {}

local function part(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(p :: any)[key] = value
	end
	return p
end

local function addLabel(target: BasePart, text: string)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(240, 50)
	gui.StudsOffset = Vector3.new(0, target.Size.Y / 2 + 3, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 150
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextScaled = true
	label.Font = Enum.Font.GothamBlack
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0
	label.Text = text
	label.Parent = gui
	gui.Parent = target
end

local function addPrompt(target: BasePart, action: string, object: string)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = action
	prompt.ObjectText = object
	prompt.HoldDuration = 0.3
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = target
end

local function ensurePart(map: Instance, name: string, make: () -> Part): BasePart
	local existing = map:FindFirstChild(name, true)
	if existing and existing:IsA("BasePart") then
		return existing
	end
	local made = make()
	made.Name = name
	made.Parent = map
	return made
end

local function buildMap(maps: Folder, name: string, info: any)
	local map = maps:FindFirstChild(name)
	if not map then
		map = Instance.new("Model")
		map.Name = name
		map.Parent = maps
	end
	local origin: Vector3 = info.Offset

	-- Empty map (nothing built by hand) -> generate the 3D map.
	if #map:GetChildren() == 0 then
		if name == "City" then
			MapBuilders.BuildCity(map, origin)
		elseif name == "Motel" then
			MapBuilders.BuildMotel(map, origin)
		end
	end
	if name == "City" then
		MapBuilders.RetextureCity(map) -- the owner's ground photos on the city base (Maps.City.SkibidiSprings_Map)
	end
	if name == "Settlement" and not map:FindFirstChild("Ground") then
		MapBuilders.BuildSettlementGround(map, origin) -- natural meadow instead of a square plate
	end

	if name ~= "City" and not map:FindFirstChild("Ground") then
		local ground = part({
			Name = "Ground",
			Size = Vector3.new(400, 4, 400),
			Position = origin - Vector3.new(0, 2, 0),
			Color = info.Color,
			Material = Enum.Material.Concrete,
		})
		ground.Parent = map
	end

	ensurePart(map, "Spawn", function()
		return part({
			Size = Vector3.new(8, 1, 8),
			Position = origin + Vector3.new(0, 0.5, 0),
			Color = Color3.fromRGB(255, 255, 255),
			Material = Enum.Material.Neon,
			CanCollide = false,
			Transparency = 0.6,
		})
	end)

	local gate = ensurePart(map, "ExitGate", function()
		local p = part({
			Size = Vector3.new(14, 12, 2),
			Position = origin + (info.GateOffset or Vector3.new(0, 6, -60)),
			Color = Color3.fromRGB(255, 200, 0),
			Material = Enum.Material.Neon,
			Transparency = 0.3,
			CanCollide = false,
		})
		addLabel(p, "Ieșire • Harta lumii")
		return p
	end)
	if not gate:FindFirstChildOfClass("ProximityPrompt") then
		addPrompt(gate, "Deschide harta", "Ieșire")
	end

	if name == "Motel" then
		local office = ensurePart(map, "TitleOffice", function()
			local p = part({
				Size = Vector3.new(10, 8, 10),
				Position = origin + Vector3.new(40, 4, 0),
				Color = Color3.fromRGB(70, 110, 200),
				Material = Enum.Material.SmoothPlastic,
			})
			addLabel(p, "Biroul de Titluri")
			return p
		end)
		if not office:FindFirstChildOfClass("ProximityPrompt") then
			addPrompt(office, "Cumpără titlul următor", "Settlement")
		end

		local market = ensurePart(map, "BlackMarket", function()
			local p = part({
				Size = Vector3.new(10, 9, 22),
				Position = origin + Vector3.new(-40, 4.5, 0),
				Color = Color3.fromRGB(45, 40, 50),
				Material = Enum.Material.DiamondPlate,
			})
			addLabel(p, "Black Market")
			return p
		end)
		if not market:FindFirstChildOfClass("ProximityPrompt") then
			addPrompt(market, "Deschide Black Market", "Black Market")
		end
	end

	if name == "Settlement" and not map:FindFirstChild("Plots") then
		-- One empty plot per server slot (4 x 4 grid). Bases get loaded onto these later.
		local plots = Instance.new("Folder")
		plots.Name = "Plots"
		plots.Parent = map
		for index = 1, Config.MaxPlayers do
			local row = (index - 1) // 4
			local col = (index - 1) % 4
			local plot = part({
				Name = "Plot" .. index,
				Size = Vector3.new(120, 1, 120),
				Position = origin + Vector3.new(-225 + col * 150, 0.5, -225 + row * 150),
				Color = Color3.fromRGB(120, 100, 70),
				Material = Enum.Material.Ground,
			})
			plot:SetAttribute("OwnerUserId", 0)
			plot.Parent = plots
		end
	end

	if name == "Settlement" then
		MapBuilders.DecorateSettlement(map, origin)
	end

	if not map:FindFirstChild("Sign") then
		local sign = part({
			Name = "Sign",
			Size = Vector3.new(1, 1, 1),
			Position = origin + Vector3.new(0, 20, 0),
			Transparency = 1,
			CanCollide = false,
		})
		addLabel(sign, info.DisplayName)
		sign.Parent = map
	end
end

function WorldBuilder.Build()
	local maps = Workspace:FindFirstChild("Maps")
	if not maps then
		maps = Instance.new("Folder")
		maps.Name = "Maps"
		maps.Parent = Workspace
	end
	for name, info in Config.Locations do
		buildMap(maps :: Folder, name, info)
	end
end

function WorldBuilder.GetMap(name: string): Instance?
	local maps = Workspace:FindFirstChild("Maps")
	return if maps then maps:FindFirstChild(name) else nil
end

function WorldBuilder.GetSpawnCFrame(name: string): CFrame
	local map = WorldBuilder.GetMap(name)
	local spawnPart = map and map:FindFirstChild("Spawn", true)
	if spawnPart and spawnPart:IsA("BasePart") then
		return spawnPart.CFrame + Vector3.new(math.random(-3, 3), 4, math.random(-3, 3))
	end
	return CFrame.new(Config.Locations[name].Offset + Vector3.new(0, 5, 0))
end

return WorldBuilder
