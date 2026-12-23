--!nonstrict
-- MapBuilders: generates the 3D maps out of parts.
--   BuildCity       - Skibidi Springs: a sunset, pastel, neon beach city (80s Miami mood, original design)
--   BuildMotel      - Triple T Motel: roadside desert motel with a neon sign
--   BuildSettlementGround, DecorateSettlement - natural meadow, paths, palms, fences
--   ApplyLighting   - sunset lighting, haze, bloom
-- Same seed = same city every time, so stash and landmark spots never move.

local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")
local ServerStorage = game:GetService("ServerStorage")
local CollectionService = game:GetService("CollectionService")
local Textures = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Textures"))

local MapBuilders = {}

-- Palette -----------------------------------------------------------------------

local PASTELS = {
	Color3.fromRGB(255, 182, 193), -- pink
	Color3.fromRGB(152, 230, 210), -- mint
	Color3.fromRGB(120, 210, 230), -- turquoise
	Color3.fromRGB(255, 210, 170), -- peach
	Color3.fromRGB(200, 180, 240), -- lavender
	Color3.fromRGB(245, 240, 230), -- off-white
	Color3.fromRGB(255, 236, 150), -- lemon
}
local NEONS = {
	Color3.fromRGB(255, 60, 170), -- hot pink
	Color3.fromRGB(0, 230, 255), -- cyan
	Color3.fromRGB(180, 80, 255), -- purple
	Color3.fromRGB(255, 140, 40), -- orange
}
local ASPHALT = Color3.fromRGB(205, 202, 198) -- light: the asphalt texture multiplies with it
local SIDEWALK = Color3.fromRGB(205, 200, 195)
local SAND = Color3.fromRGB(240, 220, 170)
local GLASS = Color3.fromRGB(140, 215, 255)

-- Helpers -----------------------------------------------------------------------

local function part(parent: Instance, props): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	local cf = props.CFrame
	props.CFrame = nil
	for key, value in props do
		p[key] = value
	end
	if cf then
		p.CFrame = cf
	end
	p.Parent = parent
	return p
end

local function folder(parent: Instance, name: string): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local GRAFFITI = { Textures.graffiti_skibidi, Textures.graffiti_springs, Textures.graffiti_tag }

-- a flat, invisible holder with an image on its front (-Z) face
local function decalPanel(parent: Instance, cf: CFrame, width: number, height: number, texture: string, name: string?)
	local holder = part(parent, {
		Name = name or "Panel",
		Size = Vector3.new(width, height, 0.2),
		CFrame = cf,
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
	})
	local decal = Instance.new("Decal")
	decal.Texture = texture
	decal.Face = Enum.NormalId.Front
	decal.Parent = holder
	return holder
end

-- tiled window texture on the four sides of a building body
local function facade(body: BasePart, texture: string, tile: number)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right } do
		local t = Instance.new("Texture")
		t.Texture = texture
		t.Face = face
		t.StudsPerTileU = tile
		t.StudsPerTileV = tile
		t.OffsetStudsV = 4
		t.Parent = body
	end
end

-- landmark name (contains) -> sign texture above the entrance
local LANDMARK_SIGNS = {
	{ "Poli", Textures.sign_police }, { "Spital", Textures.sign_hospital }, { "Farmacia", Textures.sign_pharmacy },
	{ "Cinema", Textures.sign_cinema }, { "Electronice", Textures.sign_electronics }, { "PC Master", Textures.sign_electronics },
	{ "Mall", Textures.sign_mall }, { "Banca", Textures.sign_bank }, { "Benzin", Textures.gas_station_sign },
	{ "Cafeneaua", Textures.sign_burger }, { "Bar ", Textures.neon_open },
}
local SHOP_FRONTS = { "Minimarket", "Boutique", "Moda", "Arcade" }

local function graffiti(parent: Instance, center: Vector3, width: number, height: number, rng: Random)
	local holder = part(parent, {
		Name = "Graffiti",
		Size = Vector3.new(width, height, 0.2),
		Position = center,
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
	})
	local decal = Instance.new("Decal")
	decal.Texture = GRAFFITI[rng:NextInteger(1, #GRAFFITI)]
	decal.Face = Enum.NormalId.Back
	decal.Parent = holder
end

local function label(target: BasePart, text: string, color: Color3?, height: number?)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(300, 60)
	gui.StudsOffset = Vector3.new(0, (height or target.Size.Y / 2) + 4, 0)
	gui.MaxDistance = 150
	gui.LightInfluence = 0
	local text_ = Instance.new("TextLabel")
	text_.Size = UDim2.fromScale(1, 1)
	text_.BackgroundTransparency = 1
	text_.TextScaled = true
	text_.Font = Enum.Font.GothamBlack
	text_.TextColor3 = color or Color3.new(1, 1, 1)
	text_.TextStrokeTransparency = 0
	text_.Text = text
	text_.Parent = gui
	gui.Parent = target
end

local function neonSign(parent: Instance, cf: CFrame, text: string, color: Color3, width: number)
	local board = part(parent, {
		Name = "NeonSign",
		Size = Vector3.new(width, 6, 0.6),
		CFrame = cf,
		Color = Color3.fromRGB(25, 20, 35),
	})
	local surface = Instance.new("SurfaceGui")
	surface.Face = Enum.NormalId.Front
	surface.LightInfluence = 0
	surface.Brightness = 3
	surface.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	surface.PixelsPerStud = 30
	local text_ = Instance.new("TextLabel")
	text_.Size = UDim2.fromScale(1, 1)
	text_.BackgroundTransparency = 1
	text_.TextScaled = true
	text_.Font = Enum.Font.Arcade
	text_.TextColor3 = color
	text_.Text = text
	text_.Parent = surface
	surface.Parent = board
	local light = Instance.new("SurfaceLight")
	light.Face = Enum.NormalId.Front
	light.Color = color
	light.Brightness = 2
	light.Range = 18
	light.Parent = board
	return board
end

local function palm(parent: Instance, base: Vector3, rng: Random)
	local model = Instance.new("Model")
	model.Name = "Palm"
	local height = rng:NextNumber(16, 26)
	local segments = 5
	local segLen = height / segments
	local cf = CFrame.new(base) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0) * CFrame.Angles(rng:NextNumber(0.02, 0.12), 0, 0)
	for i = 1, segments do
		local thickness = 1.8 - i * 0.18
		part(model, {
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(segLen + 0.2, thickness, thickness),
			CFrame = cf * CFrame.new(0, segLen / 2, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(235, 225, 210), -- light: palm_bark texture multiplies with it
			Material = Enum.Material.Sandstone,
		})
		cf = cf * CFrame.new(0, segLen, 0) * CFrame.Angles(0.05, 0, 0)
	end
	local leaves = 8
	for i = 1, leaves do
		local yaw = (i / leaves) * math.pi * 2
		local length = rng:NextNumber(8, 11)
		part(model, {
			Size = Vector3.new(2, 0.3, length),
			CFrame = cf * CFrame.Angles(0, yaw, 0) * CFrame.Angles(math.rad(-22), 0, 0) * CFrame.new(0, 0, -length / 2),
			Color = Color3.fromRGB(190, 225, 170),
			Material = Enum.Material.LeafyGrass,
			CanCollide = false,
		})
	end
	for i = 1, 3 do
		part(model, {
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(1.2, 1.2, 1.2),
			CFrame = cf * CFrame.Angles(0, i * 2.1, 0) * CFrame.new(0, -0.8, -0.8),
			Color = Color3.fromRGB(90, 60, 30),
			CanCollide = false,
		})
	end
	model.Parent = parent
end

local function lampPost(parent: Instance, base: Vector3, color: Color3)
	part(parent, {
		Name = "LampPole",
		Size = Vector3.new(0.8, 18, 0.8),
		Position = base + Vector3.new(0, 9, 0),
		Color = Color3.fromRGB(40, 40, 45),
		Material = Enum.Material.Metal,
	})
	local head = part(parent, {
		Name = "LampHead",
		Size = Vector3.new(2.5, 0.8, 2.5),
		Position = base + Vector3.new(0, 18.2, 0),
		Color = color,
		Material = Enum.Material.Neon,
	})
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 30
	light.Brightness = 1.5
	light.Parent = head
end

-- One pastel building with glass bands, neon trim and an art-deco stepped top.
local function building(parent: Instance, ground: Vector3, w: number, d: number, h: number, rng: Random, name: string?)
	local model = Instance.new("Model")
	model.Name = name or "Building"
	local color = PASTELS[rng:NextInteger(1, #PASTELS)]
	local neon = NEONS[rng:NextInteger(1, #NEONS)]
	local wall = Enum.Material.Plaster
	if h < 45 and rng:NextNumber() < 0.35 then
		wall = Enum.Material.Brick
		color = Color3.fromRGB(235, 225, 215) -- light tint so the brick texture keeps its color
	end

	local body = part(model, {
		Name = "Body",
		Size = Vector3.new(w, h, d),
		Position = ground + Vector3.new(0, h / 2, 0),
		Color = color,
		Material = wall,
	})
	if rng:NextNumber() < 0.4 then
		graffiti(model, ground + Vector3.new(rng:NextNumber(-w / 5, w / 5), 4.5, d / 2 + 0.15), math.min(w - 6, 22), 9, rng)
	end
	model.PrimaryPart = body

	if wall ~= Enum.Material.Brick then
		facade(body, if h > 55 then Textures.office_windows else Textures.apartment_windows, if h > 55 then 16 else 20)
	end
	if h < 30 and rng:NextNumber() < 0.15 then -- rooftop billboard
		local bw = math.min(w - 4, 24)
		decalPanel(model, CFrame.new(ground + Vector3.new(0, h + 8, 0)), bw, 12, Textures.billboard_ad, "Billboard")
		for _, sx in { -1, 1 } do
			part(model, { Name = "BillboardPost", Size = Vector3.new(0.8, 8, 0.8), Position = ground + Vector3.new(sx * bw / 3, h + 2, 0.6), Color = Color3.fromRGB(90, 90, 95), Material = Enum.Material.Metal })
		end
	end
	-- vertical pillars on the corners (art-deco look)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			part(model, {
				Name = "Pillar",
				Size = Vector3.new(1.6, h, 1.6),
				Position = ground + Vector3.new(sx * (w / 2), h / 2, sz * (d / 2)),
				Color = Color3.new(1, 1, 1),
			})
		end
	end
	part(model, {
		Name = "NeonTrim",
		Size = Vector3.new(w + 1, 0.8, d + 1),
		Position = ground + Vector3.new(0, h - 0.4, 0),
		Color = neon,
		Material = Enum.Material.Neon,
	})
	-- ground-floor entrance
	part(model, {
		Name = "Entrance",
		Size = Vector3.new(math.min(10, w * 0.4), 7, 0.6),
		Position = ground + Vector3.new(0, 3.5, -d / 2 - 0.3),
		Color = Color3.fromRGB(30, 30, 40),
		Material = Enum.Material.Glass,
		Transparency = 0.2,
	})

	local top = h
	if h > 55 then
		local tierH = h * 0.18
		part(model, {
			Name = "Tier",
			Size = Vector3.new(w * 0.7, tierH, d * 0.7),
			Position = ground + Vector3.new(0, top + tierH / 2, 0),
			Color = color,
			Material = wall,
		})
		part(model, {
			Name = "NeonTrim",
			Size = Vector3.new(w * 0.7 + 1, 0.8, d * 0.7 + 1),
			Position = ground + Vector3.new(0, top + tierH - 0.4, 0),
			Color = neon,
			Material = Enum.Material.Neon,
		})
		top += tierH
		if h > 90 then
			part(model, {
				Name = "Spire",
				Size = Vector3.new(1.5, 20, 1.5),
				Position = ground + Vector3.new(0, top + 10, 0),
				Color = Color3.fromRGB(230, 230, 235),
				Material = Enum.Material.Metal,
			})
			part(model, {
				Name = "SpireLight",
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(2.5, 2.5, 2.5),
				Position = ground + Vector3.new(0, top + 20, 0),
				Color = Color3.fromRGB(255, 40, 40),
				Material = Enum.Material.Neon,
			})
		end
	else
		-- rooftop AC units
		for _ = 1, rng:NextInteger(1, 3) do
			part(model, {
				Name = "AC",
				Size = Vector3.new(4, 2.5, 4),
				Position = ground + Vector3.new(rng:NextNumber(-w / 3, w / 3), top + 1.25, rng:NextNumber(-d / 3, d / 3)),
				Color = Color3.fromRGB(170, 170, 175),
				Material = Enum.Material.Metal,
			})
		end
	end

	model.Parent = parent
	return model, body
end

local function van(parent: Instance, base: Vector3, yaw: number, stashId: number, stashName: string)
	local model = Instance.new("Model")
	model.Name = "StashVan" .. stashId
	local cf = CFrame.new(base) * CFrame.Angles(0, yaw, 0)
	local body = part(model, {
		Name = "Body",
		Size = Vector3.new(7, 7, 16),
		CFrame = cf * CFrame.new(0, 4.5, 0),
		Color = Color3.fromRGB(235, 235, 235),
	})
	part(model, {
		Name = "Stripe",
		Size = Vector3.new(7.1, 1, 16.1),
		CFrame = cf * CFrame.new(0, 4, 0),
		Color = Color3.fromRGB(255, 60, 170),
		Material = Enum.Material.Neon,
	})
	part(model, {
		Name = "Windshield",
		Size = Vector3.new(6.2, 2.5, 0.3),
		CFrame = cf * CFrame.new(0, 6.3, -8),
		Color = Color3.fromRGB(30, 30, 40),
		Material = Enum.Material.Glass,
	})
	for _, x in { -3.6, 3.6 } do
		for _, z in { -5, 5 } do
			part(model, {
				Name = "Wheel",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(1.2, 3, 3),
				CFrame = cf * CFrame.new(x, 1.5, z),
				Color = Color3.fromRGB(20, 20, 20),
			})
		end
	end
	body:SetAttribute("StashId", stashId)
	label(body, "Stash " .. stashId .. " • " .. stashName, Color3.fromRGB(255, 220, 80))
	model.PrimaryPart = body
	model.Parent = parent
end

-- Materials (custom textures, sun-baked city look) ----------------------------------
-- Each base material gets a MaterialVariant override, so every part and the terrain
-- that use it show our texture automatically.

-- MaterialVariants: see tools/build_place.py (SS_Asfalt, SS_Trotuar, SS_Beton, SS_Tencuiala, SS_Caramida, SS_Iarba, SS_Nisip, SS_Tabla)

function MapBuilders.ApplyMaterials()
	-- The MaterialVariants and overrides (MATERIALS above) are baked into the place file by
	-- tools/build_place.py: game scripts are not allowed to create them at runtime.
	-- terrain multiplies the texture by its material color: keep it neutral
	local terrain = Workspace.Terrain
	terrain:SetMaterialColor(Enum.Material.Grass, Color3.fromRGB(235, 235, 225))
	terrain:SetMaterialColor(Enum.Material.Sand, Color3.fromRGB(255, 250, 240))
end

-- Lighting ----------------------------------------------------------------------

function MapBuilders.ApplyLighting()
	MapBuilders.ApplyMaterials()
	-- The lighting made in Studio (sky CerZi, Atmosphere, CulorZi) is the game's look: keep it.
	if Lighting:GetAttribute("SkibidiLook") then
		return
	end
	Lighting.ClockTime = 17.2
	Lighting.Brightness = 3
	Lighting.ExposureCompensation = 0.25
	Lighting.Ambient = Color3.fromRGB(140, 110, 150)
	Lighting.OutdoorAmbient = Color3.fromRGB(200, 160, 190)
	Lighting.EnvironmentDiffuseScale = 0.6
	Lighting.EnvironmentSpecularScale = 0.6
	Lighting.GlobalShadows = true

	local function ensure(className: string, name: string)
		local existing = Lighting:FindFirstChild(name)
		if existing then
			return existing
		end
		local created = Instance.new(className)
		created.Name = name
		created.Parent = Lighting
		return created
	end

	-- Sky (a place without a Sky shows a black sky)
	if not Lighting:FindFirstChildOfClass("Sky") then
		local sky = Instance.new("Sky")
		sky.Name = "SunsetSky"
		for _, face in { "Bk", "Dn", "Ft", "Lf", "Rt", "Up" } do
			(sky :: any)["Skybox" .. face] = "rbxasset://textures/sky/sky512_" .. string.lower(face) .. ".tex"
		end
		sky.SunAngularSize = 18
		sky.Parent = Lighting
	end

	local atmosphere = ensure("Atmosphere", "SunsetAtmosphere")
	atmosphere.Density = 0.25
	atmosphere.Offset = 0.15
	atmosphere.Color = Color3.fromRGB(255, 170, 190)
	atmosphere.Decay = Color3.fromRGB(120, 70, 150)
	atmosphere.Glare = 0.6
	atmosphere.Haze = 1.6

	local color = ensure("ColorCorrectionEffect", "SunsetTint")
	color.TintColor = Color3.fromRGB(255, 232, 240)
	color.Saturation = 0.2
	color.Contrast = 0.08

	local bloom = ensure("BloomEffect", "NeonBloom")
	bloom.Intensity = 0.7
	bloom.Size = 30
	bloom.Threshold = 0.92

	local rays = ensure("SunRaysEffect", "SunRays")
	rays.Intensity = 0.06
	rays.Spread = 0.8
end

-- Skibidi Springs -----------------------------------------------------------------
-- Layout (west -> east, along one main boulevard "Bulevardul Brainrot"):
--   1 Sunset Beach  - resort: beach + pier + ferris wheel in the south, villas on the hills in the north
--   2 Palm Civic    - police station, museum, hospital, Palm Tower
--   3 Neon Strip    - mall, night club, cinema, electronics
--   4 Downtown      - skyscrapers, the bank, gas station, construction site
-- Bridges: the boulevard crosses every gap; a second bridge in the north links Palm Civic and Neon Strip.
-- Exits (bridges to nowhere, with police barriers): west end, east end, and south from the beach.

local BLOCK = 100
local ROAD = 26
local STEP = BLOCK + ROAD
local GAP = 130 -- water between islands
local RIM = 24 -- beach around an island

local function islandSize(blocks: number): number
	return blocks * BLOCK + (blocks + 1) * ROAD
end

local function roadCenter(k: number, half: number): number
	return -half + ROAD / 2 + k * STEP
end
local function blockCenter(i: number, half: number): number
	return -half + ROAD + BLOCK / 2 + i * STEP
end

local PINK, CYAN, PURPLE, ORANGE, GOLD, BLUE =
	Color3.fromRGB(255, 60, 170), Color3.fromRGB(0, 230, 255), Color3.fromRGB(180, 80, 255),
	Color3.fromRGB(255, 140, 40), Color3.fromRGB(255, 215, 0), Color3.fromRGB(0, 120, 255)

-- L(name, w, d, h, color, neon, icon, risk): a named building; icon/risk make it a rob zone
local function L(name, w, d, h, color, neon, icon, risk)
	return { Name = name, W = w, D = d, H = h, Color = color, Neon = neon, Icon = icon, Risk = risk }
end
local SHOP = Color3.fromRGB(235, 225, 210)

-- Layout follows the concept map: west -> east, the boulevard (road `Boulevard`) is at z = 0.
local ISLANDS = {
	{
		Name = "Sunset Beach",
		Columns = 3, Rows = 6, Boulevard = 4,
		MaxHeight = 55,
		BeachSouth = 110,
		Natural = true, TownStart = 3, -- rows 0-2 are replaced by a natural terrain hill
		Width = 700, EdgeX = 312,
		Park = "1,4",
		Landmarks = {
			["0,3"] = L("Hotel Grand Sunset", 64, 54, 80, Color3.fromRGB(255, 200, 170), PINK, "🏨", "mediu"),
			["2,3"] = L("Hotel Coral", 50, 44, 55, Color3.fromRGB(152, 230, 210), CYAN, "🏨", "mediu"),
			["0,4"] = L("Bar Velvet", 50, 40, 18, Color3.fromRGB(60, 30, 70), PURPLE, "🍷", "mediu"),
			["2,4"] = L("Armurerie Vest", 44, 36, 16, Color3.fromRGB(120, 120, 110), ORANGE, "🔫", "mediu"),
			["0,5"] = L("Bijuterii Vest", 46, 38, 20, Color3.fromRGB(200, 240, 255), CYAN, "💎", "mare"),
			["1,5"] = L("Boutique Flamingo", 44, 36, 16, Color3.fromRGB(255, 182, 193), PINK, "👟", "mic"),
			["2,5"] = L("Beach ATM", 14, 10, 10, SHOP, GOLD, "🏧", "mic"),
		},
	},
	{
		Name = "Palm Civic",
		Columns = 2, Rows = 4, Boulevard = 2,
		MaxHeight = 70,
		Landmarks = {
			["0,0"] = L("Police Station", 70, 60, 26, Color3.fromRGB(70, 110, 200), BLUE, "👮", "politie"),
			["1,0"] = L("Muzeul Brainrot", 76, 60, 30, Color3.fromRGB(230, 220, 200), PURPLE, "🖼️", "mare"),
			["1,2"] = L("Spitalul Skibidi", 64, 54, 40, Color3.fromRGB(245, 245, 245), Color3.fromRGB(255, 40, 40)),
			["1,3"] = L("Farmacia Palm", 40, 32, 14, SHOP, Color3.fromRGB(60, 255, 120), "💊", "mic"),
			["0,3"] = L("Cafeneaua Civic", 40, 32, 14, Color3.fromRGB(200, 160, 120), ORANGE, "☕", "mic"),
		},
	},
	{
		Name = "Neon Strip",
		Columns = 2, Rows = 3, Boulevard = 1,
		MaxHeight = 50,
		Landmarks = {
			["0,0"] = L("Mall-ul Neon", 88, 76, 30, Color3.fromRGB(152, 230, 210), CYAN, "🛍️", "mediu"),
			["1,0"] = L("Electronice Neon", 50, 40, 20, Color3.fromRGB(120, 210, 230), PURPLE, "📱", "mediu"),
			["0,2"] = L("Cinema Retro", 60, 48, 24, Color3.fromRGB(255, 182, 193), PINK, "🎬", "mic"),
			["1,2"] = L("Arcade Pixel", 44, 36, 16, Color3.fromRGB(90, 60, 140), CYAN, "🎮", "mic"),
		},
	},
	{
		Name = "Downtown",
		Columns = 3, Rows = 6, Boulevard = 4,
		MaxHeight = 150,
		BeachNorth = 120, -- the port
		Construction = "2,0",
		Landmarks = {
			["1,0"] = L("Banca Skibidi", 76, 66, 95, Color3.fromRGB(245, 240, 225), GOLD, "🏦", "mare"),
			["0,1"] = L("PC Master", 46, 38, 26, Color3.fromRGB(180, 200, 230), CYAN, "💻", "mediu"),
			["1,2"] = L("Farmacia Downtown", 40, 32, 14, SHOP, Color3.fromRGB(60, 255, 120), "💊", "mic"),
			["2,2"] = L("Armurerie Est", 46, 38, 16, Color3.fromRGB(120, 120, 110), ORANGE, "🔫", "mediu"),
			["0,3"] = L("Minimarket 24/7", 44, 36, 14, SHOP, Color3.fromRGB(60, 200, 255), "🏪", "mic"),
			["1,3"] = L("Moda Skibidi", 48, 40, 22, Color3.fromRGB(240, 200, 230), PINK, "👔", "mediu"),
			["2,3"] = L("Bijuterii Est", 50, 42, 24, Color3.fromRGB(200, 240, 255), CYAN, "💎", "mare"),
			["1,4"] = L("Bancomat Centru", 14, 10, 10, SHOP, GOLD, "🏧", "mic"),
			["0,5"] = L("Sunset Gas Station", 44, 34, 12, Color3.fromRGB(255, 210, 170), ORANGE, "⛽", "mic"),
			["2,5"] = L("Cafeneaua Port", 40, 32, 14, Color3.fromRGB(200, 160, 120), ORANGE, "☕", "mic"),
		},
	},
}

local RISK_COLORS = {
	mic = Color3.fromRGB(60, 210, 60),
	mediu = Color3.fromRGB(255, 190, 0),
	mare = Color3.fromRGB(255, 50, 50),
	politie = Color3.fromRGB(50, 100, 255),
}

-- A rob zone: invisible anchor with attributes (used later by the robbery system) + a floating icon.
local robFolder: Instance? = nil
local function robZone(position: Vector3, name: string, icon: string, risk: string)
	if not robFolder then
		return
	end
	local anchor = part(robFolder, { Name = name, Size = Vector3.new(4, 4, 4), Position = position, Transparency = 1, CanCollide = false })
	anchor:SetAttribute("ZoneName", name)
	anchor:SetAttribute("Icon", icon)
	anchor:SetAttribute("Risk", risk)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(46, 46)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 600
	gui.StudsOffset = Vector3.new(0, 6, 0)
	local circle = Instance.new("TextLabel")
	circle.Size = UDim2.fromScale(1, 1)
	circle.BackgroundColor3 = Color3.new(1, 1, 1)
	circle.Text = icon
	circle.TextScaled = true
	circle.Parent = gui
	Instance.new("UICorner", circle).CornerRadius = UDim.new(1, 0)
	local stroke = Instance.new("UIStroke", circle)
	stroke.Color = RISK_COLORS[risk] or Color3.new(1, 1, 1)
	stroke.Thickness = 4
	gui.Parent = anchor
end

local function villa(parent: Instance, ground: Vector3, rng: Random, name: string)
	local model = Instance.new("Model")
	model.Name = name
	local color = PASTELS[rng:NextInteger(1, #PASTELS)]
	part(model, { Name = "Lawn", Size = Vector3.new(BLOCK - 6, 0.4, BLOCK - 6), Position = ground + Vector3.new(0, 0.2, 0), Color = Color3.fromRGB(110, 170, 90), Material = Enum.Material.Grass })
	part(model, { Name = "House", Size = Vector3.new(44, 12, 28), Position = ground + Vector3.new(0, 6, -12), Color = color, Material = Enum.Material.Plaster })
	part(model, { Name = "Upper", Size = Vector3.new(28, 9, 22), Position = ground + Vector3.new(-6, 16.5, -14), Color = Color3.new(1, 1, 1), Material = Enum.Material.Plaster })
	part(model, { Name = "Windows", Size = Vector3.new(44.3, 3, 28.3), Position = ground + Vector3.new(0, 6, -12), Color = GLASS, Material = Enum.Material.Glass, Transparency = 0.2 })
	part(model, { Name = "RoofTrim", Size = Vector3.new(45, 0.6, 29), Position = ground + Vector3.new(0, 12.2, -12), Color = NEONS[rng:NextInteger(1, #NEONS)], Material = Enum.Material.Neon })
	part(model, { Name = "PoolEdge", Size = Vector3.new(26, 1, 14), Position = ground + Vector3.new(0, 0.5, 22), Color = Color3.fromRGB(240, 240, 235) })
	part(model, { Name = "Pool", Size = Vector3.new(22, 0.4, 10), Position = ground + Vector3.new(0, 1.05, 22), Color = Color3.fromRGB(60, 200, 230), Material = Enum.Material.Glass, Transparency = 0.2, CanCollide = false })
	for _, x in { -38, 38 } do
		palm(model, ground + Vector3.new(x, 0.4, 30), rng)
	end
	local sign = part(model, { Name = "Mailbox", Size = Vector3.new(1, 3, 1), Position = ground + Vector3.new(20, 1.5, 44), Color = Color3.new(1, 1, 1) })
	label(sign, name, Color3.fromRGB(255, 230, 160), 2)
	model.Parent = parent
end

local function ferrisWheel(parent: Instance, base: Vector3)
	local model = Instance.new("Model")
	model.Name = "FerrisWheel"
	local radius = 28
	local hub = base + Vector3.new(0, radius + 6, 0)
	for _, z in { -3, 3 } do
		part(model, { Name = "Leg", Size = Vector3.new(2, radius + 8, 2), CFrame = CFrame.new(base + Vector3.new(-10, (radius + 6) / 2, z)) * CFrame.Angles(0, 0, math.rad(-18)), Color = Color3.new(1, 1, 1), Material = Enum.Material.Metal })
		part(model, { Name = "Leg", Size = Vector3.new(2, radius + 8, 2), CFrame = CFrame.new(base + Vector3.new(10, (radius + 6) / 2, z)) * CFrame.Angles(0, 0, math.rad(18)), Color = Color3.new(1, 1, 1), Material = Enum.Material.Metal })
	end
	local spokes = 16
	for s = 1, spokes do
		local angle = s / spokes * math.pi * 2
		local rim = hub + Vector3.new(math.cos(angle) * radius, math.sin(angle) * radius, 0)
		part(model, { Name = "Spoke", Size = Vector3.new(0.6, radius, 0.6), CFrame = CFrame.lookAt((hub + rim) / 2, rim) * CFrame.Angles(math.rad(90), 0, 0), Color = Color3.fromRGB(240, 240, 245), Material = Enum.Material.Metal, CanCollide = false })
		part(model, { Name = "Light", Shape = Enum.PartType.Ball, Size = Vector3.new(1.5, 1.5, 1.5), Position = rim, Color = NEONS[s % #NEONS + 1], Material = Enum.Material.Neon, CanCollide = false })
		if s % 2 == 0 then
			part(model, { Name = "Cabin", Size = Vector3.new(4, 4, 4), Position = rim - Vector3.new(0, 3, 0), Color = PASTELS[s % #PASTELS + 1], CanCollide = false })
		end
	end
	part(model, { Name = "Hub", Shape = Enum.PartType.Ball, Size = Vector3.new(4, 4, 4), Position = hub, Color = PINK, Material = Enum.Material.Neon })
	model.Parent = parent
end

local function lifeguardTower(parent: Instance, base: Vector3)
	for _, x in { -2, 2 } do
		for _, z in { -2, 2 } do
			part(parent, { Name = "TowerLeg", Size = Vector3.new(0.6, 8, 0.6), Position = base + Vector3.new(x, 4, z), Color = Color3.new(1, 1, 1) })
		end
	end
	part(parent, { Name = "TowerCabin", Size = Vector3.new(6, 4, 6), Position = base + Vector3.new(0, 10, 0), Color = Color3.fromRGB(255, 90, 90) })
	part(parent, { Name = "TowerRoof", Size = Vector3.new(7, 0.6, 7), Position = base + Vector3.new(0, 12.3, 0), Color = Color3.new(1, 1, 1) })
end

local function constructionSite(parent: Instance, ground: Vector3, dirt: number?)
	part(parent, { Name = "Dirt", Size = Vector3.new(dirt or BLOCK - 4, 0.4, dirt or BLOCK - 4), Position = ground + Vector3.new(0, 0.2, 0), Color = Color3.fromRGB(150, 110, 70), Material = Enum.Material.Ground })
	for y = 0, 3 do
		for _, x in { -18, 18 } do
			for _, z in { -18, 18 } do
				part(parent, { Name = "Column", Size = Vector3.new(2, 10, 2), Position = ground + Vector3.new(x, y * 10 + 5, z), Color = Color3.fromRGB(180, 180, 180), Material = Enum.Material.Concrete })
			end
		end
		part(parent, { Name = "Slab", Size = Vector3.new(40, 1, 40), Position = ground + Vector3.new(0, y * 10 + 10, 0), Color = Color3.fromRGB(190, 190, 190), Material = Enum.Material.Concrete })
	end
	part(parent, { Name = "CraneMast", Size = Vector3.new(3, 80, 3), Position = ground + Vector3.new(30, 40, 30), Color = Color3.fromRGB(255, 200, 0), Material = Enum.Material.Metal })
	part(parent, { Name = "CraneJib", Size = Vector3.new(70, 3, 3), Position = ground + Vector3.new(10, 80, 30), Color = Color3.fromRGB(255, 200, 0), Material = Enum.Material.Metal })
end

-- Rounded towns -----------------------------------------------------------------------
-- No town is a perfect rectangle: its four outer corners are curves of radius FILLET
-- (on the road's centre line). R_OUT is the road's outer edge, R_IN is where sidewalks stop.
local FILLET = 60
local R_OUT = FILLET + ROAD / 2
local R_IN = FILLET - ROAD / 2

-- is (x, z) inside a rectangle of half sizes (hx, hz) whose corners are rounded with radius r?
-- (relative to the rectangle's centre; pad grows the shape)
local function insideRounded(x: number, z: number, hx: number, hz: number, r: number, pad: number): boolean
	local ax, az = math.abs(x), math.abs(z)
	if ax > hx + pad or az > hz + pad then
		return false
	end
	local dx, dz = ax - (hx - r), az - (hz - r)
	if dx <= 0 or dz <= 0 then
		return true
	end
	return math.sqrt(dx * dx + dz * dz) <= r + pad
end

-- half width of that rounded rectangle at distance `away` from its centre line
local function roundedHalf(away: number, hx: number, hz: number, r: number): number
	local d = away - (hz - r)
	if d <= 0 then
		return hx
	end
	return (hx - r) + math.sqrt(math.max(0, r * r - d * d))
end

-- Organic coastlines ---------------------------------------------------------------------
-- A rounded blob (superellipse with exponent P) bent by a few sine waves, so no island is a
-- rectangle or a perfect oval. organicInland() is 0 on the coast, ~1 in the middle, < 0 at sea.
local SHORE = 34 -- at least this much beach and grass between a town and the sea

local function organicNoise(a: number, phase: number): number
	return 0.07 * math.sin(a + phase * 0.9)
		+ 0.05 * math.sin(2 * a + phase)
		+ 0.04 * math.sin(3 * a + phase * 1.7 + 1)
		+ 0.03 * math.sin(5 * a + phase * 2.3 + 2)
		+ 0.012 * math.sin(13 * a + phase * 3.1)
end

local function organicInland(shape, x: number, z: number): number
	local dx, dz = (x - shape.CX) / shape.RX, (z - shape.CZ) / shape.RZ
	local r = (math.abs(dx) ^ shape.P + math.abs(dz) ^ shape.P) ^ (1 / shape.P)
	return 1 - r / (1 + organicNoise(math.atan2(dz, dx), shape.Phase))
end

-- the coastline as points (Vector2: X = x, Y = z), one every `step` radians
local function shapeOutline(shape, step: number): { Vector2 }
	local out = {}
	for a = 0, math.pi * 2, step do
		local c, s = math.cos(a), math.sin(a)
		local rd = (math.abs(c) ^ shape.P + math.abs(s) ^ shape.P) ^ (1 / shape.P)
		local k = (1 + organicNoise(a, shape.Phase)) / rd
		table.insert(out, Vector2.new(shape.CX + shape.RX * c * k, shape.CZ + shape.RZ * s * k))
	end
	return out
end

-- grows a blob around a town (centre cx, cz; half sizes hx, hz; rounded corners) until the
-- town plus SHORE studs all around is on land
local function fitShape(cx: number, cz: number, hx: number, hz: number, phase: number)
	local shape = { CX = cx, CZ = cz, RX = hx, RZ = hz, P = 3, Phase = phase }
	local ox, oz, r = hx + SHORE, hz + SHORE, R_OUT + SHORE
	local points = {}
	for t = -1, 1, 0.05 do
		table.insert(points, { t * (ox - r), oz })
		table.insert(points, { t * (ox - r), -oz })
		table.insert(points, { ox, t * (oz - r) })
		table.insert(points, { -ox, t * (oz - r) })
	end
	for k = 0, 8 do
		local a = k / 8 * math.pi / 2
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				table.insert(points, { sx * (ox - r + r * math.cos(a)), sz * (oz - r + r * math.sin(a)) })
			end
		end
	end
	for m = 0, 600, 5 do
		shape.RX, shape.RZ = hx + m, hz + m
		local ok = true
		for _, q in points do
			if organicInland(shape, cx + q[1], cz + q[2]) < 0.02 then
				ok = false
				break
			end
		end
		if ok then
			break
		end
	end
	return shape
end

-- Natural ground for the motel and the settlement: a flat middle that rises into dunes or
-- hills at the edge, so no map is a square plate floating in the sky.
local MOTEL_GROUND = { Radius = 350, Phase = 0.7, Rim = 28 }
local SETTLEMENT_GROUND = { Radius = 720, Phase = 2.2, Rim = 36 }

-- height of that ground at (x, z), or nil outside of it
local function naturalRise(x: number, z: number, radius: number, phase: number, rim: number): number?
	local shape = { CX = 0, CZ = 0, RX = radius, RZ = radius, P = 2.4, Phase = phase }
	local s = organicInland(shape, x, z)
	if s <= -0.25 then
		return nil
	end
	local k = math.clamp((0.3 - s) / 0.5, 0, 1)
	return math.max(0, rim * k * k * (3 - 2 * k) + 2.5 * k * math.sin(x / 23 + phase) * math.cos(z / 29))
end

local function organicGround(origin: Vector3, radius: number, material: Enum.Material, crest: Enum.Material, phase: number, rim: number, cell: number)
	local terrain = Workspace.Terrain
	local flat = radius * 0.38 -- this square is always inside the flat middle: one big block
	-- smooth terrain shows its surface ~2 studs above a FillBlock top: fill to -2 so the
	-- surface sits at the origin height, under the thin road/path parts (no terrain over them)
	terrain:FillBlock(CFrame.new(origin + Vector3.new(0, -11, 0)), Vector3.new(flat * 2, 18, flat * 2), material)
	local n = math.ceil(radius * 1.4 / cell)
	for i = -n, n - 1 do
		for j = -n, n - 1 do
			local x, z = (i + 0.5) * cell, (j + 0.5) * cell
			if math.abs(x) > flat - cell / 2 or math.abs(z) > flat - cell / 2 then
				local top = naturalRise(x, z, radius, phase, rim)
				if top then
					local mat = if top > rim * 0.8 then crest else material
					terrain:FillBlock(CFrame.new(origin + Vector3.new(x, (top - 22) / 2, z)), Vector3.new(cell, top + 18, cell), mat)
				end
			end
		end
	end
end

-- Natural hill island (Sunset Beach) -----------------------------------------------
-- Terrain coastline + hill with winding roads; the town grid sits on its southern half.
local NAT = { AX = 330, AZ = 600, Z0 = -40, HillZ = -300, HillH = 38, TownX = 202, TownTop = -17, TownBottom = 387, LinkZ = nil :: number?, BeachX = nil :: number? }

local function coastNoise(a: number): number
	return 0.05 * math.sin(3 * a + 1) + 0.035 * math.sin(7 * a + 2) + 0.02 * math.sin(13 * a + 0.5)
end

-- 0 at the coastline, ~1 in the middle; negative = sea
local function inland(x: number, z: number): number
	local dx, dz = x / NAT.AX, (z - NAT.Z0) / NAT.AZ
	local r = math.sqrt(dx * dx + dz * dz)
	return 1 - r / (1 + coastNoise(math.atan2(dz, dx)))
end

local function hillHeight(x: number, z: number): number
	if z > -10 then
		return 0
	end
	local s = inland(x, z)
	local rise = math.clamp(-z / 90, 0, 1)
	rise = rise * rise * (3 - 2 * rise)
	local bump = NAT.HillH * math.exp(-((x / 220) ^ 2 + ((z - NAT.HillZ) / 210) ^ 2))
	local ripples = 2 * math.sin(x / 60 + 1) * math.cos(z / 70)
	local shore = math.clamp((s - 0.06) / 0.3, 0, 1)
	shore = shore * shore * (3 - 2 * shore) -- gentle slope down to the beach, no cliffs
	return math.max(0, (bump + ripples + 6) * rise * shore)
end

local function groundHeight(x: number, z: number): number
	local s = inland(x, z)
	if insideRounded(x, z - (NAT.TownTop + NAT.TownBottom) / 2, NAT.TownX, (NAT.TownBottom - NAT.TownTop) / 2, R_OUT, 0) then
		return -4 -- under the town's asphalt/sidewalk parts (no z-fighting)
	end
	if NAT.LinkZ and math.abs(z - NAT.LinkZ) < ROAD / 2 + 6 then
		return -4 -- under the boulevard link roads to the bridges
	end
	if NAT.BeachX and z > NAT.TownTop and math.abs(x - NAT.BeachX) < ROAD / 2 + 6 then
		return -4 -- under the beach road to Podul de Sud
	end
	return -3 + 3 * math.clamp(s / 0.1, 0, 1) + hillHeight(x, z)
end

-- no terrain at all under the core of the town and of the link/beach roads: far-away terrain
-- LOD is smoothed upward and would otherwise show grass/sand over the streets
local CARVE_IN = 8 -- studs kept as terrain inside the edge of the town / road
local function natCarve(x: number, z: number): boolean
	if insideRounded(x, z - (NAT.TownTop + NAT.TownBottom) / 2, NAT.TownX, (NAT.TownBottom - NAT.TownTop) / 2, R_OUT, -CARVE_IN) then
		return true
	end
	if NAT.LinkZ and math.abs(z - NAT.LinkZ) < ROAD / 2 - 4 then
		return true
	end
	return NAT.BeachX ~= nil and z > NAT.TownTop and math.abs(x - NAT.BeachX) < ROAD / 2 - 4
end

-- distance from the island centre line to the coast, marching outward
local function coastAlongX(z: number, side: number): number
	local x = 0
	while inland(x * side, z) > 0.02 and x < 1000 do
		x += 2
	end
	return x
end
local function coastAlongZ(x: number): number
	local z = 0
	while inland(x, z) > 0.02 and z < 2000 do
		z += 2
	end
	return z
end

local function bushTree(parent: Instance, pos: Vector3, rng: Random)
	local h = rng:NextNumber(7, 12)
	part(parent, { Name = "Trunk", Size = Vector3.new(1.4, h, 1.4), Position = pos + Vector3.new(0, h / 2, 0), Color = Color3.fromRGB(230, 220, 210), Material = Enum.Material.Wood, CanCollide = false })
	local green = Color3.fromRGB(rng:NextInteger(170, 215), rng:NextInteger(210, 240), rng:NextInteger(160, 190))
	for _ = 1, 3 do
		local s = rng:NextNumber(6, 10)
		part(parent, { Name = "Leaves", Shape = Enum.PartType.Ball, Size = Vector3.new(s, s, s), Position = pos + Vector3.new(rng:NextNumber(-2.5, 2.5), h + rng:NextNumber(-1, 2), rng:NextNumber(-2.5, 2.5)), Color = green, Material = Enum.Material.LeafyGrass, CanCollide = false })
	end
end

local function buildNaturalHill(map: Instance, c: Vector3, rng: Random): Vector3
	local model = folder(map, "Sunset Beach Hill")
	local terrain = Workspace.Terrain

	-- terrain island
	local CELL = 8 -- multiple of the 4-stud voxel grid, so materials don't bleed
	for x = -NAT.AX * 1.15, NAT.AX * 1.15, CELL do
		for z = NAT.Z0 - NAT.AZ * 1.15, NAT.Z0 + NAT.AZ * 1.15, CELL do
			if inland(x, z) > -0.03 then
				local top = groundHeight(x, z)
				local bottom = -16
				local hill = hillHeight(x, z)
				local mat = if hill > 1.5 then Enum.Material.Grass else Enum.Material.Sand
				terrain:FillBlock(CFrame.new(c + Vector3.new(x, (top + bottom) / 2, z)), Vector3.new(CELL, top - bottom, CELL), mat)
				if natCarve(x, z) then
					terrain:FillBlock(CFrame.new(c + Vector3.new(x, -12, z)), Vector3.new(CELL, 24, CELL), Enum.Material.Air)
				end
			end
		end
	end

	local function at(x: number, z: number, lift: number?): Vector3
		return c + Vector3.new(x, groundHeight(x, z) + (lift or 0), z)
	end

	-- villas: three terraced rows on the hill, visited by one serpentine road
	local villas = folder(model, "Villas")
	local names = { "Aristocrat Villa", "Lavender Villa", "Belvedere Lodge", "Flamingo Villa", "Coral Villa", "Sunset Villa", "Miramar Villa", "Orchid Villa", "Panorama Villa" }
	local rows = {
		{ z = -140, xs = { -170, 10, 190 } },
		{ z = -290, xs = { 170, -10, -190 } },
		{ z = -440, xs = { -140, 40, 180 } },
	}
	local spots = {}
	local pads = {}
	for _, row in rows do
		for _, x in row.xs do
			table.insert(spots, Vector2.new(x, row.z))
		end
	end
	for index, s in spots do
		local lo, hi = math.huge, -math.huge
		for dx = -48, 48, 16 do
			for dz = -48, 48, 16 do
				local g = groundHeight(s.X + dx, s.Y + dz)
				lo, hi = math.min(lo, g), math.max(hi, g)
			end
		end
		local h = math.floor((lo + hi) / 2 / 4 + 0.5) * 4
		pads[index] = h
		local ground = c + Vector3.new(s.X, h, s.Y)
		terrain:FillBlock(CFrame.new(c + Vector3.new(s.X, (h + lo - 12) / 2, s.Y)), Vector3.new(BLOCK + 8, h - lo + 12, BLOCK + 8), Enum.Material.Grass)
		terrain:FillBlock(CFrame.new(c + Vector3.new(s.X, h + 20, s.Y)), Vector3.new(BLOCK, 40, BLOCK), Enum.Material.Air)
		villa(villas, ground, rng, names[index])
		robZone(ground + Vector3.new(0, 22, -12), names[index], "🏠", if s.Y < NAT.HillZ then "mare" else "mediu")
	end

	-- control points: town -> row 1 (west->east) -> turn -> row 2 (east->west) -> turn -> row 3
	local ENTRY = 66 -- road runs along the south (front) side of each villa
	-- starts on the town's north street (past its rounded corner), so the hill is connected to the town
	local pts = { Vector3.new(-110, -0.4, -4) }
	local index = 0
	for r, row in rows do
		for _, x in row.xs do
			index += 1
			table.insert(pts, Vector3.new(x, pads[index] + 0.7, row.z + ENTRY))
		end
		local nextRow = rows[r + 1]
		if nextRow then
			local side = math.sign(row.xs[#row.xs])
			local tx = side * 255
			local midZ = (row.z + ENTRY + nextRow.z + ENTRY) / 2
			table.insert(pts, Vector3.new(tx, groundHeight(tx, row.z + ENTRY) + 0.7, row.z + ENTRY))
			table.insert(pts, Vector3.new(tx, groundHeight(tx, midZ) + 0.7, midZ))
			table.insert(pts, Vector3.new(tx, groundHeight(tx, nextRow.z + ENTRY) + 0.7, nextRow.z + ENTRY))
		end
	end

	local function cr(a, b, c2, d, t)
		return 0.5 * ((2 * b) + (-a + c2) * t + (2 * a - 5 * b + 4 * c2 - d) * t * t + (-a + 3 * b - 3 * c2 + d) * t * t * t)
	end
	local samples3 = {}
	for i = 1, #pts - 1 do
		local p0, p1, p2, p3 = pts[math.max(i - 1, 1)], pts[i], pts[i + 1], pts[math.min(i + 2, #pts)]
		local n = math.max(2, math.ceil((p2 - p1).Magnitude / 8))
		for k = 0, n - 1 do
			local t = k / n
			local s = t * t * (3 - 2 * t)
			table.insert(samples3, Vector3.new(cr(p0.X, p1.X, p2.X, p3.X, t), p1.Y + (p2.Y - p1.Y) * s, cr(p0.Z, p1.Z, p2.Z, p3.Z, t)))
		end
	end
	table.insert(samples3, pts[#pts])

	local roads = folder(model, "HillRoads")
	local samples = {}
	local W = ROAD - 6
	-- pass 1: ground under the whole road, pass 2: clear everything above it (so no later fill buries it)
	for pass = 1, 2 do
		for i = 2, #samples3 do
			local a, b = c + samples3[i - 1], c + samples3[i]
			local len = (b - a).Magnitude
			if len > 0.5 then
				local cf = CFrame.lookAt((a + b) / 2, b)
				if pass == 1 then
					terrain:FillBlock(cf * CFrame.new(0, -8, 0), Vector3.new(W + 14, 9, len + 4), Enum.Material.Grass)
				else
					terrain:FillBlock(cf * CFrame.new(0, 8, 0), Vector3.new(W + 10, 22, len + 2), Enum.Material.Air)
				end
			end
		end
	end
	for i, p in samples3 do
		table.insert(samples, Vector2.new(p.X, p.Z))
		if i > 1 then
			local a, b = c + samples3[i - 1], c + p
			local len = (b - a).Magnitude
			if len > 0.5 then
				local cf = CFrame.lookAt((a + b) / 2, b)
				part(roads, { Name = "HillRoad", Size = Vector3.new(W, 5, len + 1.5), CFrame = cf * CFrame.new(0, -1.9, 0), Color = ASPHALT, Material = Enum.Material.Asphalt })
				for _, side in { -1, 1 } do
					part(roads, { Name = "Curb", Size = Vector3.new(1.2, 5.6, len + 1.5), CFrame = cf * CFrame.new(side * W / 2, -1.6, 0), Color = Color3.fromRGB(235, 235, 235), Material = Enum.Material.Concrete })
				end
				if i % 2 == 0 then
					part(roads, { Name = "Line", Size = Vector3.new(0.4, 1.25, len * 0.6), CFrame = cf, Color = Color3.fromRGB(255, 210, 60), CanCollide = false })
				end
			end
		end
	end
	local function nearRoad(x: number, z: number, d: number): boolean
		for _, s in samples do
			if (s - Vector2.new(x, z)).Magnitude < d then
				return true
			end
		end
		return false
	end
	local vanSpot = samples3[math.floor(#samples3 / 2)]

	-- vegetation
	local trees = folder(model, "Trees")
	for _ = 1, 420 do
		local x, z = rng:NextNumber(-NAT.AX, NAT.AX), rng:NextNumber(NAT.Z0 - NAT.AZ, 0)
		local s = inland(x, z)
		if s > 0.04 and hillHeight(x, z) > 2 and not nearRoad(x, z, 16) then
			local far = true
			for _, v in spots do
				if (v - Vector2.new(x, z)).Magnitude < 58 then
					far = false
				end
			end
			if far then
				if s < 0.15 or rng:NextNumber() < 0.3 then
					palm(trees, at(x, z), rng)
				else
					bushTree(trees, at(x, z, -0.5), rng)
				end
			end
		end
	end
	-- rocks along the north coast
	for _ = 1, 40 do
		local a = rng:NextNumber(math.pi * 1.05, math.pi * 1.95)
		local r = 1 + coastNoise(a)
		local x, z = math.cos(a) * NAT.AX * r * 0.97, NAT.Z0 + math.sin(a) * NAT.AZ * r * 0.97
		local s = rng:NextNumber(5, 14)
		part(trees, { Name = "Rock", Size = Vector3.new(s, s * 0.7, s * 1.2), CFrame = CFrame.new(c + Vector3.new(x, -1, z)) * CFrame.Angles(rng:NextNumber(0, 1), rng:NextNumber(0, 6), 0), Color = Color3.fromRGB(130, 125, 120), Material = Enum.Material.Slate })
	end
	-- lighthouse on the northern tip
	local tipZ = NAT.Z0 - NAT.AZ * (1 + coastNoise(-math.pi / 2)) + 40
	local base = at(0, tipZ)
	part(model, { Name = "Lighthouse", Shape = Enum.PartType.Cylinder, Size = Vector3.new(36, 12, 12), CFrame = CFrame.new(base + Vector3.new(0, 18, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.new(1, 1, 1) })
	for k = 0, 2 do
		part(model, { Name = "Stripe", Shape = Enum.PartType.Cylinder, Size = Vector3.new(4, 12.4, 12.4), CFrame = CFrame.new(base + Vector3.new(0, 6 + k * 11, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(220, 40, 40) })
	end
	local lamp = part(model, { Name = "Lamp", Shape = Enum.PartType.Ball, Size = Vector3.new(8, 8, 8), Position = base + Vector3.new(0, 39, 0), Color = Color3.fromRGB(255, 240, 150), Material = Enum.Material.Neon })
	local light = Instance.new("PointLight")
	light.Range = 60
	light.Brightness = 3
	light.Parent = lamp

	-- stash van on the belvedere road
	return c + vanSpot + Vector3.new(0, -0.4, 16)
end

-- Natural islands -------------------------------------------------------------------
-- Palm Civic, Neon Strip and Downtown sit on organic terrain islands (beach + grass +
-- trees) shaped around their towns. Sunset Beach keeps its hill. No coast is a rectangle.
local PHASES = { ["Palm Civic"] = 1.3, ["Neon Strip"] = 2.9, ["Downtown"] = 4.4 }

-- x of the coast, walking from (fromX, z) toward side (+1 east, -1 west)
local function shapeCoastX(shape, fromX: number, z: number, side: number): number
	local x = fromX
	while organicInland(shape, x, z) > 0.02 and math.abs(x - fromX) < 2000 do
		x += side * 2
	end
	return x
end

-- fills the terrain of one organic island (sand at the shore, grass inland) and plants it
local function fillOrganicIsland(map: Instance, origin: Vector3, name: string, t, rng: Random)
	local shape = t.Shape
	local terrain = Workspace.Terrain
	local CELL = 8
	local function inTown(x: number, z: number, pad: number): boolean
		return insideRounded(x - t.CX, z - t.TownZ, t.HalfX, t.TownHZ, R_OUT, pad)
	end
	local function water(x: number, z: number): boolean
		return t.Carve ~= nil and t.Carve(x, z)
	end
	-- is (x, z) within `half` of a link road? (Podul de Nord links run to one side only)
	local function onLink(x: number, z: number, half: number): boolean
		for _, lz in t.Links do
			local side = t.LinkSide and t.LinkSide[lz]
			if math.abs(z - lz) < half and (side == nil or (x - t.CX) * side > 0) then
				return true
			end
		end
		return false
	end
	local nx, nz = math.ceil(shape.RX * 1.2 / CELL), math.ceil(shape.RZ * 1.2 / CELL)
	local bx, bz = math.floor(shape.CX / CELL) * CELL, math.floor(shape.CZ / CELL) * CELL
	for i = -nx, nx do
		for j = -nz, nz do
			local x, z = bx + (i + 0.5) * CELL, bz + (j + 0.5) * CELL
			local s = organicInland(shape, x, z)
			if s > -0.03 and not water(x, z) then
				local top = if inTown(x, z, 0) or onLink(x, z, ROAD / 2 + 6) then -4 else -3 + 3 * math.clamp(s / 0.08, 0, 1)
				local mat = if s > 0.12 then Enum.Material.Grass else Enum.Material.Sand
				terrain:FillBlock(CFrame.new(origin + Vector3.new(x, (top - 16) / 2, z)), Vector3.new(CELL, top + 16, CELL), mat)
			end
			-- no terrain under the core of the town and the link roads (see natCarve)
			if s > -0.03 and (inTown(x, z, -CARVE_IN) or onLink(x, z, ROAD / 2 - 4)) then
				terrain:FillBlock(CFrame.new(origin + Vector3.new(x, -12, z)), Vector3.new(CELL, 24, CELL), Enum.Material.Air)
			end
		end
	end

	local nature = folder(map, name .. " Nature")
	local function blocked(x: number, z: number): boolean
		if inTown(x, z, 14) or water(x, z) then
			return true
		end
		for _, lz in t.Links do
			if math.abs(z - lz) < 24 then
				return true
			end
		end
		return t.Blocked ~= nil and t.Blocked(x, z)
	end
	for _ = 1, if t.NoNature then 0 else t.Trees do
		local x = rng:NextNumber(shape.CX - shape.RX * 1.1, shape.CX + shape.RX * 1.1)
		local z = rng:NextNumber(shape.CZ - shape.RZ * 1.1, shape.CZ + shape.RZ * 1.1)
		local s = organicInland(shape, x, z)
		if s > 0.03 and not blocked(x, z) then
			local pos = origin + Vector3.new(x, 0, z)
			if s < 0.12 or rng:NextNumber() < 0.4 then
				palm(nature, pos, rng)
			else
				bushTree(nature, pos + Vector3.new(0, -0.5, 0), rng)
			end
		end
	end
	-- rocks along the coast
	for _ = 1, if t.NoNature then 0 else 26 do
		local a = rng:NextNumber(0, math.pi * 2)
		local c, sn = math.cos(a), math.sin(a)
		local rd = (math.abs(c) ^ shape.P + math.abs(sn) ^ shape.P) ^ (1 / shape.P)
		local k = (1 + organicNoise(a, shape.Phase)) / rd * 0.99
		local x, z = shape.CX + shape.RX * c * k, shape.CZ + shape.RZ * sn * k
		if not blocked(x, z) then
			local size = rng:NextNumber(5, 13)
			part(nature, { Name = "Rock", Size = Vector3.new(size, size * 0.7, size * 1.2), CFrame = CFrame.new(origin + Vector3.new(x, -1, z)) * CFrame.Angles(rng:NextNumber(0, 1), rng:NextNumber(0, 6), 0), Color = Color3.fromRGB(130, 125, 120), Material = Enum.Material.Slate })
		end
	end
end

-- Islands rebuilt in Blender (blender/insule/*.py): the streets, sidewalks, lights, vegetation, stunt park
-- (and Neon Strip's underground garage) come as one imported model in ServerStorage plus a generated data
-- module with its collision boxes, lights and terrain carves. Landmarks, rob zones and the procedural
-- buildings stay; `Empty` blocks lose their generic buildings.
local BLENDER_ISLANDS = {
	["Neon Strip"] = { Template = "NeonStripBlender", Data = "NeonStripData", Empty = { ["1,1"] = true } },
	-- Palm Civic: the skate courtyard (0,1), the stepped roofs (1,1) and the diagonal passage (0,2) are built in Blender
	["Palm Civic"] = { Template = "PalmCivicBlender", Data = "PalmCivicData", Empty = { ["0,1"] = true, ["1,1"] = true, ["0,2"] = true } },
}

local function blenderIsland(name: string)
	local cfg = BLENDER_ISLANDS[name]
	if not cfg then
		return nil, nil
	end
	local template = ServerStorage:FindFirstChild(cfg.Template)
	if not template then
		return nil, nil
	end
	return cfg, template
end

-- Places the Blender model so its bounds match the data (town centre = `center`), colours it from the
-- material names, turns its mesh collisions off and adds the exact invisible boxes and the lamp lights.
local function placeBlenderIsland(parent: Instance, center: Vector3, cfg, template: Instance)
	local data = require(script.Parent[cfg.Data])
	local model = template:Clone()
	local box = model:GetBoundingBox()
	local want = center + (data.BoxMin + data.BoxMax) / 2
	model:PivotTo(model:GetPivot() + (want - box.Position))
	for _, d in model:GetDescendants() do
		if d:IsA("MeshPart") then
			d.CanCollide = false
			d.CanTouch = false
			local matName = string.match(d.Name, "__(%w+)")
			local info = matName and data.Materials[matName]
			if info then
				if d.TextureID == "" then
					d.Color = info[1]
				end
				if info[2] == "Neon" then
					d.Material = Enum.Material.Neon
					d.Color = info[1]
					d.CastShadow = false
				elseif info[2] == "Glass" then
					d.Material = Enum.Material.Glass
					d.Transparency = 0.55
				else
					d.Material = Enum.Material.SmoothPlastic
				end
			end
		end
	end
	local coll = Instance.new("Folder")
	coll.Name = "Coliziuni"
	local c = data.Colliders
	for i = 1, #c, 8 do
		local p = Instance.new("Part")
		p.Name = "Coliziune"
		p.Anchored = true
		p.Transparency = 1
		p.CanTouch = false
		p.CastShadow = false
		p.Size = Vector3.new(math.max(c[i + 3], 0.05), math.max(c[i + 4], 0.05), math.max(c[i + 5], 0.05))
		p.CFrame = CFrame.new(center + Vector3.new(c[i], c[i + 1], c[i + 2])) * CFrame.Angles(0, c[i + 6], 0) * CFrame.Angles(0, 0, c[i + 7])
		p.Parent = coll
	end
	coll.Parent = model
	local lightFolder = Instance.new("Folder")
	lightFolder.Name = "Lumini"
	for _, l in data.Lights do
		local p = Instance.new("Part")
		p.Name = "Lumina"
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.Transparency = 1
		p.Size = Vector3.new(0.2, 0.2, 0.2)
		p.Position = center + Vector3.new(l[1], l[2], l[3])
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(l[4], l[5], l[6])
		light.Range = l[7]
		light.Brightness = 1.6
		light.Shadows = false
		light.Parent = p
		p.Parent = lightFolder
	end
	lightFolder.Parent = model
	-- escape catapults: an invisible trigger above each launch pad (tag "Catapulta", landing point and flight
	-- peak as attributes) and a glowing disc that shows whether the pad is ready (StuntService dims it)
	if data.Catapults then
		local cats = Instance.new("Folder")
		cats.Name = "Catapulte"
		for i, k in data.Catapults do
			local pad = center + Vector3.new(k[1], k[2], k[3])
			local trigger = Instance.new("Part")
			trigger.Name = "Catapulta" .. i
			trigger.Anchored = true
			trigger.CanCollide = false
			trigger.CanQuery = false
			trigger.Transparency = 1
			trigger.CastShadow = false
			trigger.Size = Vector3.new(10, 5, 10)
			trigger.Position = pad + Vector3.new(0, 2.5, 0)
			trigger:SetAttribute("Target", center + Vector3.new(k[4], k[5], k[6]))
			trigger:SetAttribute("Peak", k[7])
			trigger:SetAttribute("ReadyAt", 0)
			local disc = Instance.new("Part")
			disc.Name = "Stare"
			disc.Shape = Enum.PartType.Cylinder
			disc.Anchored = true
			disc.CanCollide = false
			disc.CanTouch = false
			disc.CanQuery = false
			disc.Material = Enum.Material.Neon
			disc.Color = Color3.fromRGB(70, 150, 255)
			disc.CastShadow = false
			disc.Size = Vector3.new(0.12, 9.2, 9.2)
			disc.CFrame = CFrame.new(pad + Vector3.new(0, 0.02, 0)) * CFrame.Angles(0, 0, math.rad(90))
			disc.Parent = trigger
			CollectionService:AddTag(trigger, "Catapulta")
			trigger.Parent = cats
		end
		cats.Parent = model
	end
	model.Parent = parent
	-- terrain carves run after the island's terrain is filled
	return function()
		for _, k in data.Carve do
			local a = center + Vector3.new(k[1], k[2], k[3])
			local b = center + Vector3.new(k[4], k[5], k[6])
			Workspace.Terrain:FillBlock(CFrame.new((a + b) / 2), b - a, Enum.Material.Air)
		end
	end
end

-- Builds the town of one island centred at c. Its four outer corners are rounded, so the
-- town is not a perfect rectangle either. Returns half sizes (x, z) and, for a Blender island,
-- the function that carves its terrain (to call after the terrain is filled).
local function buildIsland(map: Instance, c: Vector3, island, rng: Random): (number, number)
	local model = folder(map, island.Name)
	local halfX = islandSize(island.Columns) / 2
	local halfZ = islandSize(island.Rows) / 2
	local first = island.TownStart or 0
	local townTop = roadCenter(first, halfZ) - ROAD / 2
	local zc = (townTop + halfZ) / 2 -- town centre (z, relative to c)
	local hz = (halfZ - townTop) / 2 -- town half depth
	local a, b = halfX - ROAD / 2, hz - ROAD / 2 -- centre lines of the outer roads
	local straightX, straightZ = a - FILLET, b - FILLET -- where the corner curves start
	local cfg, template = blenderIsland(island.Name)

	-- fills the part of a box (town-relative) that lies inside a rounded rectangle:
	-- one part for the straight middle, thin strips where the corners curve
	local function roundedSlab(parent: Instance, name: string, x0: number, x1: number, z0: number, z1: number, rx: number, rz: number, r: number, y: number, thick: number, color: Color3, material: Enum.Material)
		local cut = rz - r
		local z = z0
		while z < z1 - 0.01 do
			local nextZ
			if z >= -cut and z < cut then
				nextZ = math.min(z1, cut)
			elseif z < -cut then
				nextZ = math.min(z1, -cut, z + 3)
			else
				nextZ = math.min(z1, z + 3)
			end
			local half = roundedHalf(math.max(math.abs(z), math.abs(nextZ)), rx, rz, r)
			local xa, xb = math.max(x0, -half), math.min(x1, half)
			if xb - xa > 0.3 then
				part(parent, { Name = name, Size = Vector3.new(xb - xa, thick, nextZ - z), Position = c + Vector3.new((xa + xb) / 2, y, zc + (z + nextZ) / 2), Color = color, Material = material })
			end
			z = nextZ
		end
	end

	-- asphalt under the whole town (the roads are what the sidewalks leave uncovered)
	local roads = folder(model, "Roads")
	if not cfg then
	roundedSlab(roads, "CityBase", -halfX, halfX, -hz, hz, halfX, hz, R_OUT, -0.9, 2.2, ASPHALT, Enum.Material.Asphalt)

	for k = first, island.Rows do
		local z = roadCenter(k, halfZ)
		local outer = k == first or k == island.Rows
		if k == island.Boulevard then
			for _, off in { -0.6, 0.6 } do
				part(roads, { Name = "Boulevard", Size = Vector3.new(halfX * 2, 0.1, 0.5), Position = c + Vector3.new(0, 0.25, z + off), Color = Color3.fromRGB(255, 210, 60), CanCollide = false })
			end
		else
			local span = if outer then straightX else halfX - 6
			for t = -span, span, 14 do
				part(roads, { Name = "Dash", Size = Vector3.new(7, 0.1, 0.6), Position = c + Vector3.new(t, 0.25, z), Color = Color3.new(1, 1, 1), CanCollide = false })
			end
		end
	end
	for k = 0, island.Columns do
		local x = roadCenter(k, halfX)
		local outer = k == 0 or k == island.Columns
		local span = if outer then straightZ else hz - 6
		for t = -span, span, 14 do
			part(roads, { Name = "Dash", Size = Vector3.new(0.6, 0.1, 7), Position = c + Vector3.new(x, 0.25, zc + t), Color = Color3.new(1, 1, 1), CanCollide = false })
		end
	end
	-- the four corner curves
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local fx, fz = sx * straightX, zc + sz * straightZ
			for k = 1, 5 do
				local ang = k / 6 * math.pi / 2
				local p = c + Vector3.new(fx + sx * math.cos(ang) * FILLET, 0.25, fz + sz * math.sin(ang) * FILLET)
				local tangent = Vector3.new(-sx * math.sin(ang), 0, sz * math.cos(ang))
				part(roads, { Name = "Dash", Size = Vector3.new(0.6, 0.1, 7), CFrame = CFrame.lookAt(p, p + tangent), Color = Color3.new(1, 1, 1), CanCollide = false })
			end
		end
	end

	end -- not cfg (roads)

	local lights = folder(model, "StreetLights")
	for kx = 0, if cfg then -1 else island.Columns do
		for kz = first, island.Rows do
			local corner = (kx == 0 or kx == island.Columns) and (kz == first or kz == island.Rows)
			if not corner then
				lampPost(lights, c + Vector3.new(roadCenter(kx, halfX) + ROAD / 2 - 1, 0.2, roadCenter(kz, halfZ) + ROAD / 2 - 1), NEONS[(kx + kz) % #NEONS + 1])
			end
		end
	end
	for _, sx in if cfg then {} else { -1, 1 } do
		for _, sz in { -1, 1 } do
			local d = (R_OUT + 2) * 0.7071
			lampPost(lights, c + Vector3.new(sx * (straightX + d), 0.2, zc + sz * (straightZ + d)), NEONS[1])
		end
	end

	local buildings = folder(model, "Buildings")
	local palms = folder(model, "Palms")
	for i = 0, island.Columns - 1 do
		for j = first, island.Rows - 1 do
			local bxr, bzr = blockCenter(i, halfX), blockCenter(j, halfZ)
			local center = c + Vector3.new(bxr, 0, bzr)
			local key = i .. "," .. j
			local isPark = island.Park == key
			local sx = if i == 0 then -1 elseif i == island.Columns - 1 then 1 else 0
			local sz = if j == first then -1 elseif j == island.Rows - 1 then 1 else 0
			local corner = sx ~= 0 and sz ~= 0
			-- corner blocks are cut round: their buildings move 12 studs inward
			local inward = if corner then Vector3.new(-sx * 12, 0, -sz * 12) else Vector3.zero
			if not cfg then
			roundedSlab(buildings, "Sidewalk", bxr - BLOCK / 2, bxr + BLOCK / 2, bzr - zc - BLOCK / 2, bzr - zc + BLOCK / 2, halfX - ROAD, hz - ROAD, R_IN, 0.6, 0.8,
				if isPark then Color3.fromRGB(110, 170, 90) else SIDEWALK, if isPark then Enum.Material.Grass else Enum.Material.Pavement)
			end
			local ground = center + Vector3.new(0, 1, 0) + inward
			local landmark = island.Landmarks[key]

			if landmark then
				local lm, body = building(buildings, ground, landmark.W, landmark.D, landmark.H, rng, landmark.Name)
				lm:SetAttribute("Landmark", true)
				body.Color = landmark.Color
				label(body, landmark.Name, landmark.Neon)
				local signTexture = nil
				for _, entry in LANDMARK_SIGNS do
					if string.find(landmark.Name, entry[1], 1, true) then
						signTexture = entry[2]
					end
				end
				local front = body.CFrame * CFrame.new(0, -landmark.H / 2, -landmark.D / 2 - 0.4)
				for _, word in SHOP_FRONTS do
					if string.find(landmark.Name, word, 1, true) then
						decalPanel(lm, front * CFrame.new(0, 6, 0), math.min(landmark.W - 4, 14), 12, Textures.shop_front, "ShopFront")
					end
				end
				if string.find(landmark.Name, "Benzin", 1, true) then
					for _, x in { -9, 9 } do
						local pump = part(lm, { Name = "GasPump", Size = Vector3.new(3, 6, 2), CFrame = front * CFrame.new(x, 3, -10), Color = Color3.fromRGB(220, 50, 40) })
						decalPanel(lm, pump.CFrame * CFrame.new(0, 0, -1.05), 3, 6, Textures.gas_pump, "PumpFace")
					end
				end
				if signTexture then
					local sw = math.min(landmark.W - 6, 36)
					decalPanel(lm, front * CFrame.new(0, math.min(landmark.H - 3, 12), 0), sw, sw / 4, signTexture, "Sign")
				elseif landmark.H >= 12 then
					neonSign(lm, body.CFrame * CFrame.new(0, -landmark.H / 2 + math.min(11, landmark.H - 2), -landmark.D / 2 - 0.5), landmark.Name, landmark.Neon, math.min(landmark.W - 6, 40))
				end
				if landmark.Icon then
					robZone(ground + Vector3.new(0, landmark.H, 0), landmark.Name, landmark.Icon, landmark.Risk)
				end
			elseif island.Construction == key then
				constructionSite(buildings, ground, if corner then 76 else nil)
				robZone(ground + Vector3.new(0, 45, 0), "Construction Site", "🏗️", "mic")
			elseif cfg and cfg.Empty[key] then
				-- a Blender plaza (Neon Strip: the underground garage entrance)
			elseif isPark then
				part(buildings, { Name = "Fountain", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2, 24, 24), CFrame = CFrame.new(ground + Vector3.new(0, 1, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(230, 230, 235) })
				part(buildings, { Name = "Water", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.4, 20, 20), CFrame = CFrame.new(ground + Vector3.new(0, 2.1, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(60, 200, 230), Material = Enum.Material.Glass, Transparency = 0.2, CanCollide = false })
				for _ = 1, 10 do
					palm(palms, ground + Vector3.new(rng:NextNumber(-42, 42), 0, rng:NextNumber(-42, 42)), rng)
				end
				label(part(buildings, { Name = "ParkSign", Size = Vector3.new(1, 1, 1), Position = ground + Vector3.new(0, 4, 0), Transparency = 1, CanCollide = false }), "Parcul Central", Color3.fromRGB(150, 255, 150))
			else
				local middle = 1 - math.abs(i - (island.Columns - 1) / 2) / island.Columns
				for _, lx in { -1, 1 } do
					for _, lz in { -1, 1 } do
						if corner and lx == sx and lz == sz then
							if cfg then
								continue
							end
							palm(palms, center + Vector3.new(lx * BLOCK / 5, 1, lz * BLOCK / 5), rng) -- the rounded corner
						elseif rng:NextNumber() < 0.85 then
							local h = rng:NextNumber(16, math.max(20, island.MaxHeight * middle))
							building(buildings, center + Vector3.new(lx * BLOCK / 4, 1, lz * BLOCK / 4), rng:NextNumber(26, 40), rng:NextNumber(26, 40), h, rng)
						end
					end
				end
			end
			if not isPark and not cfg then
				for _, px in { -1, 1 } do
					for _, pz in { -1, 1 } do
						if not (corner and px == sx and pz == sz) then
							palm(palms, center + Vector3.new(px * (BLOCK / 2 - 4), 1, pz * (BLOCK / 2 - 4)), rng)
						end
					end
				end
			end
		end
	end
	local carve = nil
	if cfg then
		carve = placeBlenderIsland(model, c + Vector3.new(0, 0, zc), cfg, template)
	end
	return halfX, halfZ, carve
end

-- Bridge kit from Blender (blender/insule/pod.py -> pod.fbx, imported as ServerStorage.PodBlender, + PodData):
-- one 50-stud segment (deck, balustrade, lamps, girders, pier) that bridge() repeats and stretches to fit.
-- Frame of the segment: origin = middle of the road surface, x = across, z = along. Missing kit -> plain parts.
local podKit = nil -- false once we know it is missing

local function loadPodKit()
	if podKit ~= nil then
		return podKit or nil
	end
	podKit = false
	local template = ServerStorage:FindFirstChild("PodBlender")
	local module = script.Parent:FindFirstChild("PodData")
	if not template or not module then
		return nil
	end
	local data = require(module)
	-- template parts relative to the segment frame, read once
	local box = template:GetBoundingBox()
	local frame = CFrame.new(box.Position - (data.BoxMin + data.BoxMax) / 2)
	local parts = {}
	for _, d in template:GetDescendants() do
		if d:IsA("MeshPart") then
			local rel = frame:ToObjectSpace(d.CFrame)
			-- which of the part's own axes runs along the bridge (that one gets stretched)
			local ax = 3
			local best = math.abs(rel.LookVector.Z)
			if math.abs(rel.RightVector.Z) > best then
				ax, best = 1, math.abs(rel.RightVector.Z)
			end
			if math.abs(rel.UpVector.Z) > best then
				ax = 2
			end
			table.insert(parts, { Part = d, Rel = rel, Axis = ax })
		end
	end
	podKit = { Data = data, Parts = parts }
	return podKit
end

local function podSegment(model: Instance, deck: BasePart, kit, segCF: CFrame, stretch: number, variant: string)
	local data = kit.Data
	local skip = if variant == "bulevard" then data.Variants.linie else data.Variants.bulevard
	for _, entry in kit.Parts do
		local src = entry.Part
		if string.sub(src.Name, 1, #skip) ~= skip then
			local p = src:Clone()
			local rel = entry.Rel
			local s = p.Size
			p.Size = if entry.Axis == 1
				then Vector3.new(s.X * stretch, s.Y, s.Z)
				elseif entry.Axis == 2 then Vector3.new(s.X, s.Y * stretch, s.Z)
				else Vector3.new(s.X, s.Y, s.Z * stretch)
			p.CFrame = segCF * CFrame.new(rel.X, rel.Y, rel.Z * stretch) * rel.Rotation
			p.Anchored = true
			p.CanCollide = false
			p.CanTouch = false
			p.CanQuery = false
			local matName = string.match(p.Name, "__(%w+)")
			local info = matName and data.Materials[matName]
			if info then
				if p.TextureID == "" then
					p.Color = info[1]
				end
				if info[2] == "Neon" then
					p.Material = Enum.Material.Neon
					p.Color = info[1]
					p.CastShadow = false
				else
					p.Material = Enum.Material.SmoothPlastic
				end
			end
			p.Parent = model
		end
	end
	for _, l in data.Lights do
		local holder = Instance.new("Attachment")
		holder.Name = "Felinar"
		holder.Parent = deck
		holder.WorldCFrame = segCF * CFrame.new(l[1], l[2], l[3] * stretch)
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 232, 190)
		light.Range = 36
		light.Brightness = 1.4
		light.Shadows = false
		light.Parent = holder
	end
end

-- A straight bridge deck from a to b (same Y). With the Blender kit: invisible deck/railing colliders plus the
-- kit repeated along it (variant "bulevard" = double yellow line, "linie" = dashed); otherwise plain parts.
local function bridge(parent: Instance, name: string, a: Vector3, b: Vector3, variant: string?): Model
	local model = Instance.new("Model")
	model.Name = name
	local length = (b - a).Magnitude
	local cf = CFrame.lookAt((a + b) / 2, b)
	local kit = loadPodKit()
	local deck = part(model, { Name = "Deck", Size = Vector3.new(ROAD + 4, 3, length), CFrame = cf * CFrame.new(0, -1.4, 0), Color = ASPHALT, Material = Enum.Material.Asphalt })
	for _, side in { -1, 1 } do
		if kit then
			part(model, { Name = "Railing", Size = Vector3.new(1, 4, length), CFrame = cf * CFrame.new(side * (ROAD / 2 + 1.5), 2, 0), Transparency = 1, CastShadow = false })
		else
			part(model, { Name = "Railing", Size = Vector3.new(1, 3, length), CFrame = cf * CFrame.new(side * (ROAD / 2 + 1.5), 1.5, 0), Color = Color3.fromRGB(240, 240, 245), Material = Enum.Material.Metal })
			part(model, { Name = "NeonStrip", Size = Vector3.new(0.4, 0.4, length), CFrame = cf * CFrame.new(side * (ROAD / 2 + 1.5), 3.1, 0), Color = CYAN, Material = Enum.Material.Neon })
		end
	end
	if kit then
		deck.Transparency = 1
		deck.CastShadow = false
		local n = math.max(1, math.floor(length / kit.Data.Seg + 0.5))
		local seg = length / n
		for k = 1, n do
			podSegment(model, deck, kit, cf * CFrame.new(0, 0.1, -length / 2 + (k - 0.5) * seg), seg / kit.Data.Seg, variant or "linie")
		end
		model.Parent = parent
		return model
	end
	for z = -length / 2 + 20, length / 2 - 20, 50 do
		part(model, { Name = "Pillar", Size = Vector3.new(6, 30, 6), CFrame = cf * CFrame.new(0, -17, z), Color = Color3.fromRGB(220, 215, 210), Material = Enum.Material.Concrete })
	end
	for z = -length / 2 + 10, length / 2 - 10, 60 do
		for _, side in { -1, 1 } do
			part(model, { Name = "Pylon", Size = Vector3.new(1.5, 14, 1.5), CFrame = cf * CFrame.new(side * (ROAD / 2 + 1.5), 8, z), Color = PINK, Material = Enum.Material.Neon })
		end
	end
	model.Parent = parent
	return model
end

-- Exit bridge: out over the sea, ending at an exit gate (a bridge to nowhere), with a police barrier.
local function exitBridge(parent: Instance, index: number, name: string, start: Vector3, direction: Vector3, variant: string?)
	local length = 320
	local finish = start + direction * length
	local model = bridge(parent, "ExitBridge" .. index, start - direction * 10, finish, variant)
	model:SetAttribute("BridgeName", name)
	local look = CFrame.lookAt(start, finish)
	part(model, { Name = "EndBlock", Size = Vector3.new(ROAD + 4, 8, 3), CFrame = look * CFrame.new(0, 4, -length - 2), Color = Color3.fromRGB(240, 60, 60), Material = Enum.Material.Neon })
	local gate = part(model, { Name = "ExitGate", Size = Vector3.new(ROAD - 2, 14, 2), CFrame = look * CFrame.new(0, 7, -length + 20), Color = Color3.fromRGB(255, 200, 0), Material = Enum.Material.Neon, Transparency = 0.4, CanCollide = false })
	label(gate, "Exit " .. index .. " • " .. name, Color3.fromRGB(255, 220, 80))
	local wall = part(model, { Name = "BarrierWall", Size = Vector3.new(ROAD + 7, 14, 2), CFrame = look * CFrame.new(0, 7, -length + 90), Color = Color3.fromRGB(230, 30, 30), Material = Enum.Material.DiamondPlate, Transparency = 1, CanCollide = false })
	wall:SetAttribute("Bridge", index)
	for _, side in { -1, 1 } do
		part(model, { Name = "BarrierPost", Size = Vector3.new(2, 8, 2), CFrame = look * CFrame.new(side * (ROAD / 2 + 2.5), 4, -length + 90), Color = Color3.fromRGB(240, 240, 240) })
	end
	local panel = part(model, { Name = "BarrierPanel", Size = Vector3.new(3, 5, 3), CFrame = look * CFrame.new(ROAD / 2 - 2, 2.5, -length + 100), Color = Color3.fromRGB(30, 60, 160), Material = Enum.Material.Metal })
	label(panel, "Police barrier", Color3.fromRGB(120, 170, 255), 2)
	return model
end

function MapBuilders.BuildCity(map: Instance, origin: Vector3)
	local rng = Random.new(4242)
	local y = Vector3.new(0, 0.2, 0)
	robFolder = folder(map, "RobZones")

	-- 1) each island's town, coastline and width (x relative to the island for now)
	local info = {}
	for index, island in ISLANDS do
		local halfX = islandSize(island.Columns) / 2
		local halfZ = islandSize(island.Rows) / 2
		local cz = -roadCenter(island.Boulevard, halfZ) -- boulevard road at z = 0
		local townTop = roadCenter(island.TownStart or 0, halfZ) - ROAD / 2
		local t = { HalfX = halfX, HalfZ = halfZ, CZ = cz, TownZ = cz + (townTop + halfZ) / 2, TownHZ = (halfZ - townTop) / 2, Links = { 0 } }
		local minX, maxX, minZ = math.huge, -math.huge, math.huge
		if island.Natural then
			for a = 0, math.pi * 2, 0.01 do
				local px = math.cos(a) * NAT.AX * (1 + coastNoise(a))
				minX, maxX = math.min(minX, px), math.max(maxX, px)
			end
		else
			t.Shape = fitShape(0, t.TownZ, halfX, t.TownHZ, PHASES[island.Name])
			for _, p in shapeOutline(t.Shape, 0.01) do
				minX, maxX, minZ = math.min(minX, p.X), math.max(maxX, p.X), math.min(minZ, p.Y)
			end
			t.Trees = math.floor(t.Shape.RX * t.Shape.RZ / 450)
		end
		t.West, t.East, t.MinZ = minX, maxX, minZ
		info[index] = t
	end

	-- 2) west -> east with GAP studs of water between neighbouring coasts, centred on the origin
	info[1].CX = 0
	for index = 2, #ISLANDS do
		info[index].CX = info[index - 1].CX + info[index - 1].East + GAP - info[index].West
	end
	local shift = -(info[1].CX + info[1].West + info[#ISLANDS].CX + info[#ISLANDS].East) / 2
	for _, t in info do
		t.CX += shift
		if t.Shape then
			t.Shape.CX = t.CX
		end
	end
	local function roadZ(index: number, k: number): number
		return info[index].CZ + roadCenter(k, info[index].HalfZ)
	end
	table.insert(info[2].Links, roadZ(2, 1)) -- Podul de Nord leaves Palm Civic here (east)...
	table.insert(info[#ISLANDS].Links, roadZ(#ISLANDS, 1)) -- ...and lands in Downtown here (west)
	info[2].LinkSide = { [roadZ(2, 1)] = 1 }
	info[#ISLANDS].LinkSide = { [roadZ(#ISLANDS, 1)] = -1 }
	do -- the port: a straight quay cut into Downtown's north coast
		local t = info[#ISLANDS]
		local quayZ = t.CZ - t.HalfZ - 40
		local yardZ = t.CZ - t.HalfZ - ISLANDS[#ISLANDS].BeachNorth
		t.Carve = function(x: number, z: number): boolean
			return z < quayZ and math.abs(x - t.CX) < t.HalfX + 12
		end
		t.Blocked = function(x: number, z: number): boolean
			return z < t.CZ - t.HalfZ and z > yardZ - 10 and math.abs(x - t.CX) < t.HalfX + 16
		end
	end

	-- 3) ocean, only as big as the city needs: it must not reach the motel at world X = 0
	local oceanWest = info[1].CX + info[1].West - 360
	local oceanEast = info[#ISLANDS].CX + info[#ISLANDS].East + 360
	local oceanCenter = origin + Vector3.new((oceanWest + oceanEast) / 2, 0, 0)
	local oceanSize = oceanEast - oceanWest + 800
	Workspace.Terrain:FillBlock(CFrame.new(oceanCenter + Vector3.new(0, -9, 0)), Vector3.new(oceanSize, 15, 3000), Enum.Material.Water)
	Workspace.Terrain:FillBlock(CFrame.new(oceanCenter + Vector3.new(0, -22, 0)), Vector3.new(oceanSize, 12, 3000), Enum.Material.Sand)

	-- 4) towns and terrain
	local centers, halves, halvesZ = {}, {}, {}
	local hillVan, hillOrigin
	for index, island in ISLANDS do
		local t = info[index]
		centers[index] = origin + Vector3.new(t.CX, 0, t.CZ)
		local carve
		halves[index], halvesZ[index], carve = buildIsland(map, centers[index], island, rng)
		t.NoNature = carve ~= nil
		if island.Natural then
			hillOrigin = centers[index] + Vector3.new(0, 0, roadCenter(island.TownStart, t.HalfZ) + 4)
			NAT.LinkZ = origin.Z - hillOrigin.Z -- boulevard (world z = 0) in hill coordinates
			NAT.BeachX = roadCenter(2, t.HalfX) -- beach road south to Podul de Sud
			hillVan = buildNaturalHill(map, hillOrigin, rng)
			local bz = origin.Z - hillOrigin.Z
			t.EdgeX, t.WestEdgeX = coastAlongX(bz, 1) - 4, coastAlongX(bz, -1) - 4
		else
			fillOrganicIsland(map, origin, island.Name, t, rng)
		end
		if carve then
			carve()
		end
	end
	-- where a bridge meets the coast of island `index` at z, on side +1 (east) or -1 (west)
	local function edge(index: number, side: number, z: number): Vector3
		local t = info[index]
		local x
		if ISLANDS[index].Natural then
			x = t.CX + side * (if side > 0 then t.EdgeX else t.WestEdgeX)
		else
			x = shapeCoastX(t.Shape, t.CX, z, side) - side * 4
		end
		return Vector3.new(origin.X + x, origin.Y, origin.Z + z) + y
	end

	-- 5) link roads: from each town's edge to the coast where a bridge starts (no sand gaps)
	local linkFolder = folder(map, "LinkRoads")
	local function linkRoad(index: number, side: number, z: number, boulevard: boolean)
		local t = info[index]
		local from = t.CX + side * t.HalfX
		local to = edge(index, side, z).X - origin.X + side * 6
		local len, mid = math.abs(to - from), (from + to) / 2
		part(linkFolder, { Name = "LinkRoad", Size = Vector3.new(len, 4, ROAD), Position = origin + Vector3.new(mid, -1.8, z), Color = ASPHALT, Material = Enum.Material.Asphalt })
		if boulevard then
			for _, off in { -0.6, 0.6 } do
				part(linkFolder, { Name = "Boulevard", Size = Vector3.new(len, 0.1, 0.5), Position = origin + Vector3.new(mid, 0.25, z + off), Color = Color3.fromRGB(255, 210, 60), CanCollide = false })
			end
		else
			for d = 6, len - 6, 14 do
				part(linkFolder, { Name = "Dash", Size = Vector3.new(7, 0.1, 0.6), Position = origin + Vector3.new(from + side * d, 0.25, z), Color = Color3.new(1, 1, 1), CanCollide = false })
			end
		end
	end
	for index = 1, #ISLANDS do
		linkRoad(index, -1, 0, true)
		linkRoad(index, 1, 0, true)
	end
	linkRoad(2, 1, roadZ(2, 1), false)
	linkRoad(#ISLANDS, -1, roadZ(#ISLANDS, 1), false)

	-- 6) bridges
	local bridges = folder(map, "Bridges")
	for index = 1, #ISLANDS - 1 do
		local a, b = edge(index, 1, 0), edge(index + 1, -1, 0)
		local deck = bridge(bridges, "Bulevard_" .. ISLANDS[index].Name .. "_" .. ISLANDS[index + 1].Name, a, b, "bulevard")
		local mid = (a + b) / 2
		for _, side in { -1, 1 } do
			part(deck, { Name = "Arch", Size = Vector3.new(2, 24, 2), Position = mid + Vector3.new(0, 12, side * (ROAD / 2 + 3)), Color = PINK, Material = Enum.Material.Neon })
		end
		part(deck, { Name = "ArchTop", Size = Vector3.new(2, 2, ROAD + 8), Position = mid + Vector3.new(0, 24, 0), Color = PINK, Material = Enum.Material.Neon })
	end
	-- Podul de Nord: from Palm Civic's second street, in a wide curve north of Neon Strip, to Downtown
	do
		local a, b = edge(2, 1, roadZ(2, 1)), edge(#ISLANDS, -1, roadZ(#ISLANDS, 1))
		local a2, b2 = a + Vector3.new(60, 0, 0), b - Vector3.new(60, 0, 0)
		local midZ = (a2.Z + b2.Z) / 2
		local clear = origin.Z + info[3].MinZ - 80 -- the curve's top passes this far north of Neon Strip
		local ctrl = Vector3.new(origin.X + info[3].CX, a.Y, math.min(midZ, 2 * clear - midZ))
		local points = { a, a2 }
		for k = 1, 9 do
			local s = k / 10
			table.insert(points, a2 * ((1 - s) * (1 - s)) + ctrl * (2 * (1 - s) * s) + b2 * (s * s))
		end
		table.insert(points, b2)
		table.insert(points, b)
		for k = 1, #points - 1 do
			local p, q = points[k], points[k + 1]
			local dir = (q - p).Unit
			bridge(bridges, if k == 1 then "Podul de Nord" else "Podul de Nord_" .. k, p - dir * 1.5, q + dir * 1.5)
		end
	end

	-- Exits
	local exits = folder(map, "ExitBridges")
	local west, east = centers[1], centers[#ISLANDS]
	local westEdge = info[1].WestEdgeX
	exitBridge(exits, 1, "Podul de Vest", edge(1, -1, 0), Vector3.new(-1, 0, 0), "bulevard")
	exitBridge(exits, 2, "Podul de Est", edge(#ISLANDS, 1, 0), Vector3.new(1, 0, 0), "bulevard")
	local beachTop = west.Z + halvesZ[1]
	local southX = west.X + roadCenter(2, halves[1])
	local beachSouth = hillOrigin.Z + coastAlongZ(southX - west.X) - 4 - beachTop
	exitBridge(exits, 3, "Podul de Sud", Vector3.new(southX, origin.Y, beachTop + beachSouth) + y, Vector3.new(0, 0, 1))
	part(map, { Name = "BeachRoad", Size = Vector3.new(ROAD, 4, beachSouth), Position = Vector3.new(southX, origin.Y - 1.7, beachTop + beachSouth / 2), Color = ASPHALT, Material = Enum.Material.Asphalt })

	-- Beach: pier with ferris wheel, cafe, lifeguard towers, umbrellas
	local beachFolder = folder(map, "Beach")
	local pierX = west.X + roadCenter(0, halves[1]) + 20
	local pierLocal = pierX - west.X
	local shore = hillOrigin.Z + coastAlongZ(pierLocal) - 6
	part(beachFolder, { Name = "Pier", Size = Vector3.new(30, 1.5, 180), Position = Vector3.new(pierX, origin.Y + 0.3, shore + 70), Color = Color3.fromRGB(150, 110, 75), Material = Enum.Material.WoodPlanks })
	for z = shore - 10, shore + 150, 20 do
		for _, sx in { -13, 13 } do
			part(beachFolder, { Name = "PierPost", Size = Vector3.new(1.5, 14, 1.5), Position = Vector3.new(pierX + sx, origin.Y - 6, z), Color = Color3.fromRGB(120, 90, 60), Material = Enum.Material.Wood })
		end
	end
	ferrisWheel(beachFolder, Vector3.new(pierX, origin.Y + 1, shore + 135))
	local cafe = part(beachFolder, { Name = "PierCafe", Size = Vector3.new(24, 9, 18), Position = Vector3.new(pierX, origin.Y + 5.5, shore + 40), Color = Color3.fromRGB(255, 236, 150) })
	label(cafe, "Cafeneaua Ocean Breeze", ORANGE)
	robZone(cafe.Position + Vector3.new(0, 8, 0), "Cafeneaua Ocean Breeze", "☕", "mic")
	for k = 0, 3 do
		lifeguardTower(beachFolder, Vector3.new(west.X - halves[1] + 30 + k * 100, origin.Y, beachTop + 70))
	end
	for xx = -halves[1] + 20, halves[1] - 20, 40 do
		local bx = xx + rng:NextNumber(-6, 6)
		local maxZ = hillOrigin.Z + coastAlongZ(bx) - 12 - beachTop
		local base = Vector3.new(west.X + bx, origin.Y, beachTop + rng:NextNumber(20, math.max(21, maxZ)))
		part(beachFolder, { Name = "UmbrellaPole", Size = Vector3.new(0.5, 9, 0.5), Position = base + Vector3.new(0, 4.5, 0), Color = Color3.new(1, 1, 1) })
		part(beachFolder, { Name = "Umbrella", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6, 12, 12), CFrame = CFrame.new(base + Vector3.new(0, 9, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = NEONS[rng:NextInteger(1, #NEONS)], CanCollide = false })
		palm(beachFolder, base + Vector3.new(8, 0, -12), rng)
	end

	-- Port north of Downtown: a concrete quay, docks, containers (rob zone), ships
	local port = folder(map, "Port")
	local dockZ = east.Z - halvesZ[#ISLANDS] - ISLANDS[#ISLANDS].BeachNorth
	part(port, { Name = "PortYard", Size = Vector3.new(halves[#ISLANDS] * 2, 8, ISLANDS[#ISLANDS].BeachNorth - 10), Position = Vector3.new(east.X, origin.Y - 3.6, dockZ + ISLANDS[#ISLANDS].BeachNorth / 2), Color = Color3.fromRGB(110, 110, 115), Material = Enum.Material.Concrete })
	local containerColors = { Color3.fromRGB(200, 50, 40), Color3.fromRGB(40, 90, 200), Color3.fromRGB(40, 160, 70), Color3.fromRGB(230, 150, 30) }
	for r = 0, 2 do
		for col = 0, 6 do
			if rng:NextNumber() < 0.8 then
				local stack = rng:NextInteger(1, 3)
				for s = 1, stack do
					part(port, { Name = "Container", Size = Vector3.new(12, 8, 26), Position = Vector3.new(east.X - 120 + col * 30, origin.Y + 4 + (s - 1) * 8, dockZ + 30 + r * 32), Color = containerColors[rng:NextInteger(1, #containerColors)], Material = Enum.Material.CorrodedMetal })
				end
			end
		end
	end
	robZone(Vector3.new(east.X, origin.Y + 30, dockZ + 60), "Containerele din port", "📦", "mare")
	for k, dx in { -120, 0, 120 } do
		part(port, { Name = "Dock", Size = Vector3.new(16, 2, 110), Position = Vector3.new(east.X + dx, origin.Y + 0.5, dockZ - 50), Color = Color3.fromRGB(150, 110, 75), Material = Enum.Material.WoodPlanks })
		local hull = part(port, { Name = "Ship", Size = Vector3.new(26, 14, 90), Position = Vector3.new(east.X + dx + 26, origin.Y + 2, dockZ - 55), Color = containerColors[k], Material = Enum.Material.Metal })
		part(port, { Name = "Bridge", Size = Vector3.new(18, 12, 14), Position = hull.Position + Vector3.new(0, 13, 32), Color = Color3.new(1, 1, 1) })
	end

	-- Five fixed stash vans (all on straight road, none on a curve)
	local stashes = folder(map, "Stashes")
	van(stashes, Vector3.new(west.X + halves[1] - 40, origin.Y + 0.3, beachTop + 20), math.rad(90), 1, "Parcarea plajei")
	van(stashes, hillVan, 0, 2, "Belvedere")
	van(stashes, Vector3.new(centers[2].X + roadCenter(2, halves[2]) - 6, origin.Y + 0.3, origin.Z + roadZ(2, 1) + 34), 0, 3, "Sub Podul de Nord")
	van(stashes, Vector3.new(centers[3].X + roadCenter(1, halves[3]) + 6, origin.Y + 0.3, origin.Z + roadZ(3, 3) - 20), 0, 4, "Aleea Neon")
	van(stashes, Vector3.new(east.X + roadCenter(3, halves[#ISLANDS]) - 6, origin.Y + 0.3, origin.Z + roadZ(4, 6) - 90), 0, 5, "Docurile Downtown")

	-- Spawn on the west bridge, facing the city
	part(map, { Name = "Spawn", Size = Vector3.new(8, 1, 8), Position = Vector3.new(west.X - westEdge - 40, origin.Y + 0.5, origin.Z), Color = Color3.new(1, 1, 1), Material = Enum.Material.Neon, Transparency = 0.6, CanCollide = false })
	neonSign(map, CFrame.lookAt(Vector3.new(west.X - westEdge - 5, origin.Y + 20, origin.Z), Vector3.new(west.X - westEdge - 200, origin.Y + 20, origin.Z)), "SKIBIDI SPRINGS", PINK, 26)
	robFolder = nil
end

-- Triple T Motel -----------------------------------------------------------------

-- The imported meshes only get rough convex-hull collisions (invisible walls across doorways and rooms),
-- so they don't collide; exact invisible boxes from Blender (MotelColliders) do. The room doors keep
-- their own collision, since DoorService swings them.
local function addMotelColliders(building: Model)
	local roof = building:FindFirstChild("Receptie_Acoperis__Acoperis_Turcoaz", true)
	if not (roof and roof:IsA("BasePart")) then
		warn("[MapBuilders] motel roof not found; keeping mesh collisions")
		return
	end
	local doors = building:FindFirstChild("UsiCamere", true)
	for _, d in building:GetDescendants() do
		if d:IsA("MeshPart") and not (doors and d:IsDescendantOf(doors)) then
			d.CanCollide = false
		end
	end
	local data = require(script.Parent.MotelColliders)
	local folder = Instance.new("Folder")
	folder.Name = "Coliziuni"
	local base = roof.Position
	for i = 1, #data, 6 do
		local p = Instance.new("Part")
		p.Name = "Coliziune"
		p.Anchored = true
		p.Transparency = 1
		p.CanTouch = false
		p.CastShadow = false
		p.Size = Vector3.new(math.max(data[i + 3], 0.05), math.max(data[i + 4], 0.05), math.max(data[i + 5], 0.05))
		p.Position = base + Vector3.new(data[i], data[i + 1], data[i + 2])
		p.Parent = folder
	end
	folder.Parent = building
end

-- The Blender motel grounds (blender/motel_grounds.py -> ServerStorage.MotelGroundsBlender, imported in Studio).
-- Every piece is a flat convex slab from y = -1 up to its top; the sand disc is 600 studs wide round the motel origin.
-- Studio's 3D importer may rescale and recentre the model, so it is sized and placed by its bounding box.
-- The pieces collide themselves (their default collision fits a flat slab), and the whole grounds sit Lift studs
-- higher, so the terrain sand underneath (surface near y = 0, voxel-rough) never shows through the textured sand.
local MOTEL_GROUNDS = {
	Width = 600,
	Lift = 0.5,
	PadHeight = 1.0, -- top of OfficePad / TrailerPad in the game (0.5 in Blender + Lift): the office and the trailer stand on it
}

-- A model in ServerStorage by name; hand-imported models sometimes get a stray space or tab in their name.
local function findStored(name: string): Instance?
	local exact = ServerStorage:FindFirstChild(name)
	if exact then
		return exact
	end
	for _, child in ServerStorage:GetChildren() do
		if string.match(child.Name, "^%s*(.-)%s*$") == name then
			return child
		end
	end
	return nil
end

-- Skibidi Springs re-texture: the city base imported from blender/oras (Maps.City.SkibidiSprings_Map, pieces named
-- "<object>__<palette colour>") gets the owner's ground photos. The photos are the place's material variants
-- (MaterialService overrides SS_Sand, SS_Dirt, ... baked in by tools/build_place.py, see Textures.owner_*), so
-- each ground piece only switches to the matching material and a near-white colour that lets the photo show.
-- Props, paint, water, palms and lights keep their flat colours. Returns how many pieces were re-textured.
local CITY_RETEXTURE: { [string]: { Material: Enum.Material, Color: Color3 } } = {
	Sand = { Material = Enum.Material.Sand, Color = Color3.fromRGB(255, 248, 235) },
	Ground = { Material = Enum.Material.Ground, Color = Color3.fromRGB(240, 235, 225) },
	ParkPath = { Material = Enum.Material.Ground, Color = Color3.fromRGB(255, 245, 225) },
	Grass = { Material = Enum.Material.Grass, Color = Color3.fromRGB(235, 245, 230) },
	Asphalt = { Material = Enum.Material.Asphalt, Color = Color3.fromRGB(230, 230, 235) },
	Parking = { Material = Enum.Material.Asphalt, Color = Color3.fromRGB(215, 215, 222) },
	Sidewalk = { Material = Enum.Material.Pavement, Color = Color3.fromRGB(245, 245, 245) },
	Coping = { Material = Enum.Material.Pavement, Color = Color3.fromRGB(245, 245, 245) },
	PortConcrete = { Material = Enum.Material.Concrete, Color = Color3.fromRGB(235, 235, 235) },
	QuayStone = { Material = Enum.Material.Concrete, Color = Color3.fromRGB(215, 212, 205) },
	BridgeConcrete = { Material = Enum.Material.Concrete, Color = Color3.fromRGB(240, 238, 232) },
	Pillar = { Material = Enum.Material.Concrete, Color = Color3.fromRGB(225, 225, 225) },
	Wood = { Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(255, 245, 235) },
	WoodDark = { Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(170, 140, 120) },
}

function MapBuilders.RetextureCity(map: Instance): number
	local base = map:FindFirstChild("SkibidiSprings_Map")
	-- The map imported in Studio already has its cartoon textures (CartoonRoad, CartoonGrass, ...): keep them.
	if not base or base:GetAttribute("SkibidiLook") then
		return 0
	end
	local count = 0
	for _, d in base:GetDescendants() do
		local colour = d:IsA("BasePart") and string.match(d.Name, "__(%w+)$")
		local look = colour and CITY_RETEXTURE[colour]
		if look then
			d.Material = look.Material
			d.MaterialVariant = ""
			d.Color = look.Color
			count += 1
		end
	end
	return count
end

-- Places the grounds; false when the template can't be used (then the old parking and road are built instead).
local function placeMotelGrounds(map: Instance, o: Vector3, template: Instance): boolean
	if not template:IsA("Model") then
		warn("[MapBuilders] ServerStorage.MotelGroundsBlender should be a Model (import without merging meshes); skipped")
		return false
	end
	local grounds = template:Clone()
	grounds.Name = "MotelGrounds"
	local _, size = grounds:GetBoundingBox()
	local width = math.max(size.X, size.Z)
	if width <= 0 then
		grounds:Destroy()
		return false
	end
	grounds:ScaleTo(grounds:GetScale() * MOTEL_GROUNDS.Width / width)
	local box, scaled = grounds:GetBoundingBox()
	local bottom = box.Position - Vector3.new(0, scaled.Y / 2, 0)
	grounds:PivotTo(grounds:GetPivot() + (o + Vector3.new(0, -1 + MOTEL_GROUNDS.Lift, 0) - bottom))
	for _, d in grounds:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanTouch = false
			d.CanCollide = not string.find(d.Name, "Lines", 1, true) -- painted bay lines are decoration
		end
	end
	grounds.Parent = map
	return true
end

function MapBuilders.BuildMotel(map: Instance, origin: Vector3)
	local rng = Random.new(777)
	local o = origin
	-- The Blender motel (assets/MotelBlender.rbxmx -> ServerStorage.MotelBlender) replaces the simple block.
	-- It is placed by its bounding box; the building faces -Z (towards the spawn and the road).
	local template = ServerStorage:FindFirstChild("MotelBlender")
	local blender = template ~= nil

	-- natural desert: flat around the motel, dunes at the edge (no square plate)
	organicGround(o, MOTEL_GROUND.Radius, Enum.Material.Sand, Enum.Material.Sandstone, MOTEL_GROUND.Phase, MOTEL_GROUND.Rim, 12)
	folder(map, "Ground") -- tells WorldBuilder not to add its flat placeholder plate
	-- The textured Blender grounds (road, parking, paths, pads, pool deck) replace the plain parking and road parts.
	-- They are laid out round the Blender motel, so they are only used together with it.
	local groundsTemplate = findStored("MotelGroundsBlender")
	local grounds = blender and groundsTemplate ~= nil and placeMotelGrounds(map, o, groundsTemplate)
	if not grounds then
		-- with the Blender motel the parking moves right, clear of its roadside sign at x = -58
		local parkX = if blender then 20 else 0
		part(map, {
			Name = "Parking",
			Size = Vector3.new(if blender then 140 else 120, 0.3, if blender then 50 else 60),
			Position = o + Vector3.new(parkX, 0.15, if blender then 5 else 10),
			Color = ASPHALT,
			Material = Enum.Material.Asphalt,
		})
		for x = parkX - 50, parkX + 50, 12 do
			part(map, {
				Name = "ParkingLine",
				Size = Vector3.new(0.6, 0.1, 14),
				Position = o + Vector3.new(x, 0.35, if blender then 20 else 30),
				Color = Color3.new(1, 1, 1),
				CanCollide = false,
			})
		end
	end

	if template then
		local building = template:Clone()
		building.Name = "MotelBuilding"
		-- bottom-centre of its bounds goes here; the floor slab sinks a little so the lobby floor sits just above the sand
		local box, size = building:GetBoundingBox()
		local bottom = box.Position - Vector3.new(0, size.Y / 2, 0)
		building:PivotTo(building:GetPivot() + (o + Vector3.new(0, -1.5, 40) - bottom))
		addMotelColliders(building)
		building.Parent = map
	else
		MapBuilders.BuildSimpleMotel(map, o)
	end

	MapBuilders.BuildMotelSurroundings(map, o, rng, blender, grounds)
end

-- Fallback when ServerStorage.MotelBlender is missing: the old simple block and pole sign
function MapBuilders.BuildSimpleMotel(map: Instance, o: Vector3)
	-- Two-floor motel block with doors, balcony and railing
	local motel = Instance.new("Model")
	motel.Name = "MotelBuilding"
	local mz = 60
	part(motel, {
		Name = "Body",
		Size = Vector3.new(120, 24, 24),
		Position = o + Vector3.new(0, 12, mz),
		Color = Color3.fromRGB(255, 200, 170),
		Material = Enum.Material.Concrete,
	})
	part(motel, {
		Name = "Roof",
		Size = Vector3.new(124, 2, 30),
		Position = o + Vector3.new(0, 25, mz - 2),
		Color = Color3.fromRGB(70, 160, 170),
	})
	part(motel, {
		Name = "Balcony",
		Size = Vector3.new(120, 1, 6),
		Position = o + Vector3.new(0, 12, mz - 15),
		Color = Color3.fromRGB(200, 195, 190),
		Material = Enum.Material.Concrete,
	})
	part(motel, {
		Name = "Railing",
		Size = Vector3.new(120, 3, 0.4),
		Position = o + Vector3.new(0, 14, mz - 17.8),
		Color = Color3.fromRGB(70, 160, 170),
		Material = Enum.Material.Metal,
	})
	for x = -50, 50, 12.5 do
		for _, floorY in { 4, 16 } do
			part(motel, {
				Name = "Door",
				Size = Vector3.new(4, 7, 0.4),
				Position = o + Vector3.new(x, floorY, mz - 12.2),
				Color = Color3.fromRGB(255, 120, 150),
			})
			part(motel, {
				Name = "Window",
				Size = Vector3.new(4, 3, 0.4),
				Position = o + Vector3.new(x + 4.5, floorY + 1, mz - 12.2),
				Color = Color3.fromRGB(255, 220, 140),
				Material = Enum.Material.Neon,
				Transparency = 0.3,
			})
		end
	end
	-- stairs to the balcony
	for step = 0, 11 do
		part(motel, {
			Name = "Stair",
			Size = Vector3.new(6, 1, 2),
			Position = o + Vector3.new(66, 0.5 + step, mz - 30 + step * 1.6),
			Color = Color3.fromRGB(200, 195, 190),
			Material = Enum.Material.Concrete,
		})
	end
	motel.Parent = map

	-- Big roadside neon sign on a pole
	part(map, {
		Name = "SignPole",
		Size = Vector3.new(2, 40, 2),
		Position = o + Vector3.new(-70, 20, -20),
		Color = Color3.fromRGB(60, 60, 65),
		Material = Enum.Material.Metal,
	})
	neonSign(map, CFrame.new(o + Vector3.new(-70, 42, -20)), "TRIPLE T MOTEL", Color3.fromRGB(255, 60, 170), 34)
	neonSign(map, CFrame.new(o + Vector3.new(-70, 35.5, -20)), "VACANCY", Color3.fromRGB(0, 230, 255), 18)
end

-- Title office, Black Market, pool, palms, rocks and road. With the Blender motel (blender = true)
-- the pool and palms move behind/beside it and nothing is scattered inside its footprint.
function MapBuilders.BuildMotelSurroundings(map: Instance, o: Vector3, rng: Random, blender: boolean, grounds: boolean?)
	local poolZ = if blender then 175 else 100
	-- on the Blender grounds the office and the trailer stand on their concrete pads
	local lift = if grounds then MOTEL_GROUNDS.PadHeight else 0

	-- Title office: small blue building (TravelService/TitleService use the name)
	local office = part(map, {
		Name = "TitleOffice",
		Size = Vector3.new(16, 10, 14),
		Position = o + Vector3.new(84, 5 + lift, -5), -- next to the parking lot, not on it
		Color = Color3.fromRGB(70, 110, 200),
		Material = Enum.Material.Concrete,
	})
	label(office, "Biroul de Titluri", Color3.fromRGB(150, 200, 255))
	neonSign(map, CFrame.new(o + Vector3.new(84, 11.5 + lift, -12.4)), "TITLURI", Color3.fromRGB(0, 230, 255), 12)

	-- Black Market trailer (logic comes later)
	local trailer = part(map, {
		Name = "BlackMarket",
		Size = Vector3.new(10, 9, 22),
		Position = o + Vector3.new(-84, 4.5 + lift, -5), -- next to the parking lot, not on it
		Color = Color3.fromRGB(45, 40, 50),
		Material = Enum.Material.DiamondPlate,
	})
	label(trailer, "Black Market", Color3.fromRGB(255, 60, 60))

	-- Pool with water
	part(map, {
		Name = "PoolEdge",
		Size = Vector3.new(34, 1, 20),
		Position = o + Vector3.new(0, 0.5, poolZ),
		Color = Color3.fromRGB(240, 240, 235),
		Material = Enum.Material.Concrete,
	})
	part(map, {
		Name = "PoolWater",
		Size = Vector3.new(30, 0.4, 16),
		Position = o + Vector3.new(0, 1.05, poolZ),
		Color = Color3.fromRGB(60, 200, 230),
		Material = Enum.Material.Glass,
		Transparency = 0.2,
		CanCollide = false,
	})

	local palms = folder(map, "Palms")
	local palmSpots = if blender
		then { Vector3.new(-25, 0, poolZ + 18), Vector3.new(25, 0, poolZ + 18), Vector3.new(-110, 0, -30), Vector3.new(110, 0, -30), Vector3.new(-200, 0, 20), Vector3.new(200, 0, 20) }
		else { Vector3.new(-60, 0, 40), Vector3.new(60, 0, 40), Vector3.new(-25, 0, 100), Vector3.new(25, 0, 100), Vector3.new(-90, 0, -40), Vector3.new(90, 0, -40) }
	for _, pos in palmSpots do
		palm(palms, o + pos, rng)
	end
	-- desert rocks and cacti around
	for _ = 1, 25 do
		local angle = rng:NextNumber(0, math.pi * 2)
		local dist = rng:NextNumber(130, 190)
		local pos = o + Vector3.new(math.cos(angle) * dist, 0, math.sin(angle) * dist)
		local local_ = pos - o
		if blender and math.abs(local_.X) < 235 and local_.Z > -10 and local_.Z < 190 then
			continue -- inside the Blender motel's footprint
		end
		if rng:NextNumber() < 0.5 then
			part(map, {
				Name = "Rock",
				Size = Vector3.new(rng:NextNumber(4, 10), rng:NextNumber(3, 7), rng:NextNumber(4, 10)),
				CFrame = CFrame.new(pos + Vector3.new(0, 1.5, 0)) * CFrame.Angles(0, angle, 0.2),
				Color = Color3.fromRGB(170, 120, 85),
				Material = Enum.Material.Slate,
			})
		else
			part(map, {
				Name = "Cactus",
				Size = Vector3.new(2, rng:NextNumber(7, 12), 2),
				Position = pos + Vector3.new(0, 4, 0),
				Color = Color3.fromRGB(70, 140, 70),
				Material = Enum.Material.Grass,
			})
		end
	end

	-- Road out of the motel toward the exit gate (part of the Blender grounds when they are there)
	if grounds then
		return
	end
	part(map, {
		Name = "Road",
		Size = Vector3.new(20, 0.3, 160),
		Position = o + Vector3.new(0, 0.15, -100),
		Color = ASPHALT,
		Material = Enum.Material.Asphalt,
	})
end

-- Settlement zone ---------------------------------------------------------------
-- 16 plots of 120 x 120 (see WorldBuilder) with 30-stud gravel paths between them, on a
-- natural meadow that rises into hills at the edge. The exit gate is at z = -330.
local SETTLEMENT_PATHS = { -150, 0, 150 }
local PATH_COLOR = Color3.fromRGB(200, 185, 160)

function MapBuilders.BuildSettlementGround(map: Instance, origin: Vector3)
	local g = SETTLEMENT_GROUND
	organicGround(origin, g.Radius, Enum.Material.Grass, Enum.Material.Rock, g.Phase, g.Rim, 16)
	local ground = folder(map, "Ground") -- tells WorldBuilder not to add its flat placeholder plate
	for _, c in SETTLEMENT_PATHS do
		part(ground, { Name = "Path", Size = Vector3.new(20, 0.3, 600), Position = origin + Vector3.new(c, 0.15, 0), Color = PATH_COLOR, Material = Enum.Material.Pebble })
		part(ground, { Name = "Path", Size = Vector3.new(600, 0.32, 20), Position = origin + Vector3.new(0, 0.16, c), Color = PATH_COLOR, Material = Enum.Material.Pebble })
	end
	-- the main path continues north to the exit gate
	part(ground, { Name = "Path", Size = Vector3.new(20, 0.3, 50), Position = origin + Vector3.new(0, 0.15, -320), Color = PATH_COLOR, Material = Enum.Material.Pebble })
end

function MapBuilders.DecorateSettlement(map: Instance, origin: Vector3)
	if map:FindFirstChild("Decor") then
		return
	end
	local rng = Random.new(99)
	local decor = folder(map, "Decor")
	local plots = map:FindFirstChild("Plots")
	if plots then
		for _, plot in plots:GetChildren() do
			if plot:IsA("BasePart") then
				-- low fence posts on the plot corners
				for _, sx in { -1, 1 } do
					for _, sz in { -1, 1 } do
						part(decor, {
							Name = "FencePost",
							Size = Vector3.new(1, 4, 1),
							Position = plot.Position + Vector3.new(sx * plot.Size.X / 2, 2, sz * plot.Size.Z / 2),
							Color = Color3.new(1, 1, 1),
						})
					end
				end
			end
		end
	end
	-- palms and trees in a loose ring between the plots and the hills
	for _ = 1, 70 do
		local angle = rng:NextNumber(0, math.pi * 2)
		local dist = rng:NextNumber(320, 430)
		local x, z = math.cos(angle) * dist, math.sin(angle) * dist
		if math.abs(x) > 14 or z > 0 then -- keep the gate path clear
			if rng:NextNumber() < 0.5 then
				palm(decor, origin + Vector3.new(x, 0, z), rng)
			else
				bushTree(decor, origin + Vector3.new(x, -0.5, z), rng)
			end
		end
	end
	-- a lamp at every path crossing
	for i, x in SETTLEMENT_PATHS do
		for j, z in SETTLEMENT_PATHS do
			lampPost(decor, origin + Vector3.new(x + 11, 0, z + 11), NEONS[(i + j) % #NEONS + 1])
		end
	end
end

return MapBuilders
