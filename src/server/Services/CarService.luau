--!strict
-- CarService: drivable cars.
--   * Car models live in ServerStorage.Vehicles.<Id> (or ServerStorage.<Id>), Id as in VehicleTuning.CARS
--     (GT3RS, M4, AudiA4, CorvetteC8, Cayenne, GWagon, Prelude, Corolla, Logan, Supercar). The first time a
--     car is spawned its model is turned into a car template (build below): scaled to the tuned length,
--     an invisible Chassis box that carries everything and collides, a heavy ballast that sets the mass
--     and centre of mass, each wheel on a hub (suspension + steering) and a spin joint (rolling), a seat.
--     Anything missing is reported in the output with exactly what to add.
--   * Wheel parts are found by name, whatever the model uses: a wheel piece named <Piece>_FL / FL_<Piece>
--     (Piece = Wheel, Tyre, Tire, Rim, RimRing, Disc, Brake, Hub, Spokes, Caliper, ...) or any part inside
--     a Model/Folder named FL / Wheel_FL (same for FR, RL, RR). The tyre is the part called Wheel*/Tyre*/
--     Tire*, else the biggest piece; Caliper pieces steer and bounce but do not spin. Everything else is body.
--   * SpawnCar remote (optional car Id, default Supercar): a player who owns that car (data.Vehicles.<Id>;
--     always in Studio) gets it next to them and is put in the driver's seat. One car per player.
--     Admins (attribute AKAdmin, set by Rifle.server) may pick any car by Id without owning it.
--   * Admin test cars can also live in ServerStorage.AdminCars.<Id>; one without tuning drives like the
--     default car. ReplicatedStorage.AdminCarCatalog lists every working car (Name = Id, Value = label)
--     for the F6 admin menu (Rifle.client).
--   * Physics belongs to the driver's computer while they drive (Cars.client.luau), so the server checks
--     what it can see: a driven car that moves faster than its class allows (or jumps across the map) is
--     taken back by the server and the driver is put out. The server runs the physics for cars nobody
--     drives, so they roll to a stop and rest on their springs, then parks them (anchored).
--   * Studio testing from the command bar:
--       require(game.ServerScriptService.Server.Services.CarService).Spawn(game.Players.<you>, "M4")
--     A third argument spawns another model with that car's tuning (Studio only), e.g. to feel the SUV
--     tuning before its model exists: .Spawn(game.Players.<you>, "GWagon", "Supercar")

local CollectionService = game:GetService("CollectionService")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local CarPhysics = require(ReplicatedStorage.Shared.CarPhysics)
local VehicleTuning = require(ReplicatedStorage.Shared.VehicleTuning)
local Registry = require(ReplicatedStorage.Shared.Items.Registry)
local DataService = require(script.Parent.DataService)
local Remotes = require(script.Parent.Remotes)
local WorldItemService = require(script.Parent.WorldItemService)

local CarService = {}

local SPAWN_COOLDOWN = 3
local WHEELS = { "FL", "FR", "RL", "RR" }
-- name words that mean "this part belongs to a wheel" (matched case-insensitively, start of the name)
local WHEEL_WORDS = { "wheel", "tyre", "tire", "rim", "disc", "disk", "brake", "hub", "spoke", "lug", "caliper" }
-- server checks on driven cars
local SPEED_MARGIN = 1.3 -- allowed speed = TopSpeed x this + SPEED_SLACK (slopes, ramps, collisions)
local SPEED_SLACK = 25 -- studs/s
local STRIKE_TIME = 1.0 -- seconds over the limit before the server takes the car back

-- names shown to players (AdminCars models can set a DisplayName attribute); otherwise the Id is shown
local LABELS: { [string]: string } = {
	Supercar = "BMW M4",
	CorvetteC8 = "Corvette C8",
	GWagon = "G-Wagon",
	Cayenne = "Porsche Cayenne",
	Corolla = "Toyota Corolla",
}

local templates: { [string]: Model } = {}
local failed: { [string]: boolean } = {}
local cars: { [Player]: Model } = {}
local physics: { [Model]: any } = {}
local lastSpawn: { [Player]: number } = {}
local settled: { [Model]: number } = {}
local riders: { [Model]: Model } = {} -- car -> character in the driver's seat
local flipped: { [Model]: number } = {}
local watch: { [Model]: { Last: Vector3?, Over: number } } = {}

-- The driver sits inside the car's collision box: while seated (and a moment after) their body does
-- not collide with cars, or getting out would shove the car over.
local CAR_GROUP = "Cars"
local RIDER_GROUP = "CarRiders"

local function setGroup(character: Model, group: string)
	for _, d in character:GetDescendants() do
		if d:IsA("BasePart") then
			d.CollisionGroup = group
		end
	end
end

local carsFolder = Instance.new("Folder")
carsFolder.Name = "Cars"
carsFolder.Parent = workspace

-- Extent of a part along a world direction.
local function span(part: BasePart, axis: Vector3): (number, number)
	local lo, hi = math.huge, -math.huge
	local h = part.Size / 2
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local d = part.CFrame:PointToWorldSpace(Vector3.new(h.X * sx, h.Y * sy, h.Z * sz)):Dot(axis)
				lo = math.min(lo, d)
				hi = math.max(hi, d)
			end
		end
	end
	return lo, hi
end

local function spanAll(parts: { BasePart }, axis: Vector3): (number, number)
	local lo, hi = math.huge, -math.huge
	for _, p in parts do
		local a, b = span(p, axis)
		lo = math.min(lo, a)
		hi = math.max(hi, b)
	end
	return lo, hi
end

local function noCollide(p: BasePart)
	p.Anchored = false
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
end

local function weld(a: BasePart, b: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = a
	w.Part1 = b
	w.Parent = b
end

local function isWheelWord(piece: string): boolean
	local low = string.lower(piece)
	for _, word in WHEEL_WORDS do
		if string.sub(low, 1, #word) == word then
			return true
		end
	end
	return false
end

-- Which wheel a part belongs to ("FL".."RR"), or nil for a body part.
local function wheelOf(part: BasePart, root: Instance): string?
	local name = part.Name
	local piece, w = string.match(name, "^(.-)[_%s%-]?([FR][LR])$")
	if piece and w and (piece == "" or isWheelWord(piece)) then
		return w
	end
	w, piece = string.match(name, "^([FR][LR])[_%s%-](.+)$")
	if w and piece and isWheelWord(piece) then
		return w
	end
	local a = part.Parent
	while a and a ~= root do
		local n = string.match(a.Name, "^([FR][LR])$") or string.match(a.Name, "^[Ww]heel[_%s%-]?([FR][LR])$")
		if n then
			return n
		end
		a = a.Parent
	end
	return nil
end

-- The tyre among a wheel's pieces: named Wheel*/Tyre*/Tire*, else the biggest.
local function pickTyre(pieces: { BasePart }): BasePart
	local best, bestScore = pieces[1], -1
	for _, p in pieces do
		local low = string.lower(p.Name)
		local named = string.find(low, "^wheel") or string.find(low, "^tyre") or string.find(low, "^tire")
			or string.find(low, "^[fr][lr][_%s%-]?wheel") or string.match(p.Name, "^[FR][LR]$")
		local score = p.Size.X * p.Size.Y * p.Size.Z + (if named then 1e6 else 0)
		if score > bestScore then
			best, bestScore = p, score
		end
	end
	return best
end

-- Builds a car template from a source model. Returns nil (with warnings naming what is missing).
local function build(source: Model, id: string, tune: VehicleTuning.Tune): Model?
	local src = source:Clone()
	local body: { BasePart } = {}
	local pieces: { [string]: { BasePart } } = { FL = {}, FR = {}, RL = {}, RR = {} }
	for _, d in src:GetDescendants() do
		if d:IsA("Seat") or d:IsA("VehicleSeat") then
			d:Destroy() -- we add our own driver seat
		elseif d:IsA("JointInstance") or d:IsA("WeldConstraint") or d:IsA("Constraint") then
			d:Destroy() -- old joints would fight the new ones
		end
	end
	for _, d in src:GetDescendants() do
		if d:IsA("BasePart") then
			local w = wheelOf(d, src)
			if w then
				table.insert(pieces[w], d)
			else
				table.insert(body, d)
			end
		end
	end
	local missing = {}
	for _, w in WHEELS do
		if #pieces[w] == 0 then
			table.insert(missing, "a wheel part named Wheel_" .. w .. " (or Tyre_" .. w .. ", or a Model named " .. w .. " holding the wheel)")
		end
	end
	if #body == 0 then
		table.insert(missing, "body parts (any part that is not a wheel)")
	end
	if #missing > 0 then
		warn("[CarService] ServerStorage model '" .. source.Name .. "' can't be driven yet. Missing: " .. table.concat(missing, "; "))
		src:Destroy()
		return nil
	end
	local tyres: { [string]: BasePart } = {}
	for _, w in WHEELS do
		tyres[w] = pickTyre(pieces[w])
	end

	-- the car's own axes, from where its wheels are (works whatever way the importer turned it)
	local function mid(a: string, b: string): Vector3
		return (tyres[a].Position + tyres[b].Position) / 2
	end
	local forward = (mid("FL", "FR") - mid("RL", "RR")).Unit
	local leftish = (mid("FL", "RL") - mid("FR", "RR")).Unit
	local up = forward:Cross(leftish).Unit -- forward x left = up
	if up.Y < 0 then
		warn("[CarService] " .. source.Name .. ": left and right wheel names look swapped (FL is on the right); using them mirrored")
		up = -up
	end
	local right = forward:Cross(up)
	local rot = CFrame.fromMatrix(Vector3.zero, right, up)

	-- tuned size
	local all = table.clone(body)
	for _, w in WHEELS do
		for _, p in pieces[w] do
			table.insert(all, p)
		end
	end
	local model = Instance.new("Model")
	model.Name = id
	for _, p in all do
		p.Parent = model
	end
	if tune.Length then
		local f0, f1 = spanAll(all, forward)
		model:ScaleTo(tune.Length / (f1 - f0))
	end

	-- measurements in the car frame (after scaling)
	local f0, f1 = spanAll(all, forward)
	local r0, r1 = spanAll(all, right)
	local u0, u1 = spanAll(all, up)
	local wl0, wl1 = span(tyres.FL, up)
	local radius = tune.WheelRadius or (wl1 - wl0) / 2
	local centre = right * (r0 + r1) / 2 + forward * (f0 + f1) / 2 + up * u0 -- on the ground, under the middle
	local base = rot + centre
	local width, length, height = r1 - r0, f1 - f0, u1 - u0

	local chassis = Instance.new("Part")
	chassis.Name = "Chassis"
	chassis.Transparency = 1
	chassis.CastShadow = false
	local bottom = radius * 0.75
	local top = height * 0.88
	chassis.Size = Vector3.new(width * 0.9, math.max(top - bottom, 1), length * 0.92)
	chassis.CFrame = base * CFrame.new(0, (bottom + top) / 2, 0)
	-- the chassis box carries 15% of the mass; the ballast below carries the rest and sets the centre of mass
	local chassisVolume = chassis.Size.X * chassis.Size.Y * chassis.Size.Z
	local chassisDensity = math.clamp(tune.Mass * 0.15 / chassisVolume, 0.01, 100)
	chassis.CustomPhysicalProperties = PhysicalProperties.new(chassisDensity, 0.05, 0, 1, 1)
	chassis.CollisionGroup = CAR_GROUP
	chassis.TopSurface = Enum.SurfaceType.Smooth
	chassis.BottomSurface = Enum.SurfaceType.Smooth
	chassis:SetAttribute("VehicleId", id)
	chassis:SetAttribute("WheelRadius", radius)
	chassis:SetAttribute("GroundOffset", (bottom + top) / 2) -- chassis centre height above the ground at rest
	chassis.Parent = model

	local ballast = Instance.new("Part")
	ballast.Name = "Ballast"
	ballast.Transparency = 1
	ballast.CanCollide = false
	ballast.CanQuery = false
	ballast.CanTouch = false
	ballast.CastShadow = false
	ballast.Size = Vector3.new(width * 0.8, 0.4, length * 0.8) -- spread out like a real car's mass: it turns, rolls and pitches calmly
	ballast.CFrame = base * CFrame.new(0, radius * tune.CenterOfMassHeight, 0)
	local ballastVolume = ballast.Size.X * ballast.Size.Y * ballast.Size.Z
	local wanted = tune.Mass - chassisDensity * chassisVolume
	local ballastDensity = math.clamp(wanted / ballastVolume, 0.01, 100)
	if ballastDensity ~= wanted / ballastVolume then
		warn(string.format("[CarService] %s: Mass %d is out of reach for its size; it weighs %d", id, tune.Mass,
			chassisDensity * chassisVolume + ballastDensity * ballastVolume))
	end
	ballast.CustomPhysicalProperties = PhysicalProperties.new(ballastDensity, 0.3, 0, 1, 1)
	ballast.Parent = model
	weld(chassis, ballast)

	for _, p in body do
		noCollide(p)
		weld(chassis, p)
	end
	for _, w in WHEELS do
		local tyre = tyres[w]
		local at = rot + tyre.Position -- wheel centre, car axes
		-- hub: moves up/down with the suspension and steers (Motor_<w>)
		local hub = Instance.new("Part")
		hub.Name = "Hub_" .. w
		hub.Size = Vector3.new(0.2, 0.2, 0.2)
		hub.Transparency = 1
		hub.CastShadow = false
		hub.CFrame = at
		noCollide(hub)
		hub.Parent = model
		local motor = Instance.new("Motor6D")
		motor.Name = "Motor_" .. w
		motor.Part0 = chassis
		motor.Part1 = hub
		motor.C0 = chassis.CFrame:ToObjectSpace(at)
		motor.C1 = CFrame.identity
		motor.Parent = chassis
		-- tyre: rolls on the hub (Spin_<w>); other pieces ride on the tyre, calipers on the hub
		for _, p in pieces[w] do
			noCollide(p)
			if p ~= tyre then
				if string.find(string.lower(p.Name), "caliper") then
					weld(hub, p)
				else
					weld(tyre, p)
				end
			end
		end
		local spin = Instance.new("Motor6D")
		spin.Name = "Spin_" .. w
		spin.Part0 = hub
		spin.Part1 = tyre
		spin.C0 = CFrame.identity
		spin.C1 = tyre.CFrame:ToObjectSpace(at)
		spin.Parent = chassis
	end

	-- driver seat: left side, a little ahead of the middle (a left-hand-drive car)
	local seat = Instance.new("VehicleSeat")
	seat.Name = "DriverSeat"
	seat.Transparency = 1
	seat.CanCollide = false
	seat.CanTouch = true
	seat.Massless = true
	seat.MaxSpeed = 0
	seat.Torque = 0
	seat.TurnSpeed = 0
	seat.HeadsUpDisplay = false
	seat.Size = Vector3.new(2, 0.4, 2)
	seat.CFrame = base * CFrame.new(-width * 0.2, radius * 0.45 + math.max(tune.RideHeight, 0), length * 0.06)
	seat.Parent = model
	weld(chassis, seat)

	model.PrimaryPart = chassis
	src:Destroy()
	print(string.format("[CarService] %s (%s) ready: %.1f x %.1f x %.1f studs, wheel radius %.2f, %d body parts, mass %d",
		id, tune.Class, width, height, length, radius, #body, tune.Mass))
	return model
end

-- Admin test models. "M4" is skipped there: that car is already in the game as Supercar.
local function findAdminSource(modelId: string): Model?
	local folder = ServerStorage:FindFirstChild("AdminCars")
	local source = folder and modelId ~= "M4" and folder:FindFirstChild(modelId)
	return if source and source:IsA("Model") then source else nil
end

local function findSource(modelId: string): Model?
	local folder = ServerStorage:FindFirstChild("Vehicles")
	local source = folder and folder:FindFirstChild(modelId) or ServerStorage:FindFirstChild(modelId)
	if source and source:IsA("Model") then
		return source
	end
	return findAdminSource(modelId)
end

-- Why a model must not be used (imported scripts, meshes that never uploaded), or nil if it is fine.
local function problem(source: Model): string?
	for _, d in source:GetDescendants() do
		if d:IsA("LuaSourceContainer") then
			return "it contains a script (" .. d:GetFullName() .. ")"
		elseif d:IsA("MeshPart") and d.MeshId == "" then
			return "a mesh is empty (" .. d:GetFullName() .. ")"
		end
	end
	return nil
end

local function labelOf(id: string): string
	local source = findSource(id)
	local shown = source and source:GetAttribute("DisplayName")
	return if type(shown) == "string" then shown else LABELS[id] or id
end

-- The car template for a tuning Id built from a model Id (the same, except for Studio tests).
local function getTemplate(id: string, modelId: string): Model?
	local key = id .. "|" .. modelId
	if templates[key] then
		return templates[key]
	end
	if failed[key] then
		return nil
	end
	local tune = VehicleTuning.Get(id)
	if not tune and findAdminSource(id) then
		tune = VehicleTuning.Get(VehicleTuning.DEFAULT) -- CarPhysics falls back to the same values
	end
	local source = findSource(modelId)
	if not tune then
		failed[key] = true
		return nil
	end
	if not source then
		warn("[CarService] No model for " .. modelId .. ": put it in ServerStorage.Vehicles." .. modelId)
		failed[key] = true
		return nil
	end
	local bad = problem(source)
	if bad then
		warn("[CarService] ServerStorage model '" .. source.Name .. "' refused: " .. bad)
		failed[key] = true
		return nil
	end
	local ok, built = pcall(build, source, id, tune)
	if not ok then
		warn("[CarService] '" .. source.Name .. "' could not be built: " .. tostring(built))
		failed[key] = true
		return nil
	end
	if built then
		templates[key] = built
	else
		failed[key] = true
	end
	return built
end

local function owns(player: Player, id: string): boolean
	if RunService:IsStudio() or player:GetAttribute("AKAdmin") == true then
		return true
	end
	local data = DataService.Get(player)
	return data ~= nil and data.Vehicles[id] == true
end

-- Crates a vehicle can take.
local function trunkOf(id: string): number
	local item = Registry.ById[id]
	return if item and item.Trunk then item.Trunk else 6
end

local function forget(car: Model)
	physics[car] = nil
	settled[car] = nil
	riders[car] = nil
	flipped[car] = nil
	watch[car] = nil
end

local function removeCar(player: Player)
	local car = cars[player]
	if car then
		local seat = car:FindFirstChildWhichIsA("VehicleSeat")
		local humanoid = seat and seat.Occupant
		if humanoid then
			-- out first: someone still sitting can't be seated in the next car
			humanoid.Sit = false
			local deadline = os.clock() + 1
			while humanoid.SeatPart and os.clock() < deadline do
				task.wait()
			end
		end
		cars[player] = nil
		forget(car)
		car:Destroy()
	end
end

local function unpark(car: Model)
	settled[car] = nil
	for _, d in car:GetDescendants() do
		if d:IsA("BasePart") and d.Anchored then
			d.Anchored = false
		end
	end
end

-- Back to normal collisions a moment after getting out, unless they are already in another car.
local function restoreGroup(character: Model)
	task.delay(1, function()
		for _, rider in riders do
			if rider == character then
				return
			end
		end
		if character.Parent then
			setGroup(character, "Default")
		end
	end)
end

local function onSeatChanged(car: Model, seat: VehicleSeat, owner: Player)
	local humanoid = seat.Occupant
	local chassis = car.PrimaryPart
	if not chassis then -- the car was removed with its driver inside
		local character = riders[car]
		riders[car] = nil
		if character then
			restoreGroup(character)
		end
		return
	end
	if humanoid then
		local driver = Players:GetPlayerFromCharacter(humanoid.Parent)
		if driver ~= owner then
			humanoid.Sit = false
			task.defer(function()
				humanoid.Jump = true
			end)
			if driver then
				Remotes.Notify:FireClient(driver, "This car belongs to " .. owner.DisplayName .. ".", "error")
			end
			return
		end
		unpark(car)
		flipped[car] = nil
		watch[car] = { Last = nil, Over = 0 }
		local character = humanoid.Parent :: Model
		riders[car] = character
		setGroup(character, RIDER_GROUP)
		chassis:SetNetworkOwner(owner)
	else
		-- out by the driver's door, on the ground
		watch[car] = nil
		local character = riders[car]
		riders[car] = nil
		if character and character.Parent then
			local cf = chassis.CFrame
			local side = -cf.RightVector * (chassis.Size.X / 2 + 3)
			local flatLook = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
			local at = chassis.Position + Vector3.new(side.X, 0, side.Z) + Vector3.new(0, 1.5, 0)
			if flatLook.Magnitude > 0.1 then
				character:PivotTo(CFrame.lookAt(at, at + flatLook))
			else
				character:PivotTo(CFrame.new(at))
			end
			restoreGroup(character)
		end
		if chassis.Anchored == false and chassis:IsDescendantOf(workspace) then
			chassis:SetNetworkOwner(nil)
		end
	end
end

-- Puts a car next to the player and seats them. modelId (Studio only) = another model with id's tuning.
local function spawnCar(player: Player, id: string, modelId: string?)
	if modelId and not RunService:IsStudio() then
		modelId = nil
	end
	local template = getTemplate(id, modelId or id)
	if not template then
		Remotes.Notify:FireClient(player, "This car is not in the game yet.", "error")
		return
	end
	if not owns(player, id) then
		Remotes.Notify:FireClient(player, "Buy this car at the Black Market to drive it.", "error")
		return
	end
	local now = os.clock()
	if lastSpawn[player] and now - lastSpawn[player] < SPAWN_COOLDOWN then
		return
	end
	lastSpawn[player] = now
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 then
		return
	end
	removeCar(player)
	if player.Character ~= character or not root.Parent or humanoid.Health <= 0 then
		return -- died or left while getting out of the old car
	end

	-- beside the player, facing the way they face, on whatever ground is there
	local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	if look.Magnitude < 0.1 then
		look = Vector3.zAxis
	end
	look = look.Unit
	local spot = root.Position + look:Cross(Vector3.yAxis) * 10
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character :: Model, carsFolder }
	local hit = workspace:Raycast(spot + Vector3.new(0, 25, 0), Vector3.new(0, -80, 0), params)
	local groundY = if hit then hit.Position.Y else root.Position.Y - 3

	local car = template:Clone()
	car.Name = player.Name .. "_" .. id
	car:SetAttribute("Owner", player.UserId)
	local chassis = car.PrimaryPart :: BasePart
	local at = Vector3.new(spot.X, groundY + (chassis:GetAttribute("GroundOffset") :: number) + 0.6, spot.Z)
	car:PivotTo(CFrame.lookAt(at, at + look))
	car.Parent = carsFolder
	cars[player] = car
	physics[car] = CarPhysics.new(car)
	car.Destroying:Connect(function()
		forget(car)
		if cars[player] == car then
			cars[player] = nil
		end
	end)

	local seat = car:FindFirstChild("DriverSeat") :: VehicleSeat
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		onSeatChanged(car, seat, player)
	end)

	WorldItemService.AddTrunk(car, trunkOf(id), function(who: Player): boolean
		return who == player
	end)

	-- get back in: E next to the car (the seat itself is inside the collision box)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Drive"
	prompt.ObjectText = labelOf(id)
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("Reach", 14)
	prompt:SetAttribute("NeedsFree", true) -- nobody drives with a crate in their hands
	CollectionService:AddTag(prompt, "AimPrompt")
	prompt.Parent = chassis
	prompt.Triggered:Connect(function(who: Player)
		local h = who.Character and who.Character:FindFirstChildOfClass("Humanoid")
		if who ~= player then
			Remotes.Notify:FireClient(who, "This car belongs to " .. player.DisplayName .. ".", "error")
		elseif h and h.Health > 0 and not seat.Occupant and not (h.Parent :: Instance):GetAttribute("HandsBusy") then
			setGroup(who.Character :: Model, RIDER_GROUP)
			seat:Sit(h)
		end
	end)
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		prompt.Enabled = seat.Occupant == nil
	end)

	prompt.Enabled = false
	chassis:SetNetworkOwner(player)
	setGroup(character :: Model, RIDER_GROUP)
	seat:Sit(humanoid)
end

-- Driven cars: the driver's computer runs the physics, so the server checks the result it can see.
-- Sustained speed (measured from how far the chassis moved, not what the client reports) above the
-- car's TopSpeed x SPEED_MARGIN + SPEED_SLACK => the server takes the car back and the driver gets out.
local function checkDriven(car: Model, phys: any, dt: number)
	local state = watch[car]
	local chassis = phys.Chassis :: BasePart
	if not state or dt <= 0 then
		return
	end
	local pos = chassis.Position
	local last = state.Last
	state.Last = pos
	if not last then
		return
	end
	local moved = pos - last
	local flat = Vector3.new(moved.X, 0, moved.Z).Magnitude / dt
	local limit = phys.Tune.TopSpeed * SPEED_MARGIN + SPEED_SLACK
	if flat > limit then
		state.Over += dt
	else
		state.Over = math.max(0, state.Over - dt * 0.5)
	end
	if state.Over > STRIKE_TIME or flat > limit * 4 then
		state.Over = 0
		local seat = phys.Seat :: VehicleSeat?
		local humanoid = seat and seat.Occupant
		local driver = humanoid and Players:GetPlayerFromCharacter(humanoid.Parent)
		warn(string.format("[CarService] %s: %s moved at %d studs/s (limit %d); server took the car back",
			car.Name, if driver then driver.Name else "?", flat, limit))
		chassis:SetNetworkOwner(nil)
		chassis.AssemblyLinearVelocity = Vector3.zero
		chassis.AssemblyAngularVelocity = Vector3.zero
		if humanoid then
			humanoid.Sit = false
		end
	end
end

-- Driven cars are checked; parked cars: brakes on, springs working, then anchored once still.
local function stepCars(dt: number)
	for car, phys in physics do
		local chassis = phys.Chassis :: BasePart
		if chassis.Anchored or not car.Parent then
			continue
		end
		local seat = phys.Seat :: VehicleSeat?
		if seat and seat.Occupant then
			checkDriven(car, phys, dt)
			continue
		end
		if chassis:GetNetworkOwner() ~= nil then
			continue
		end
		CarPhysics.Step(phys, dt, 0, 0, true, nil, true)
		-- on its roof or side: put it back on its wheels after a few seconds
		if chassis.CFrame.UpVector.Y < 0.3 then
			flipped[car] = (flipped[car] or 0) + dt
			if flipped[car] > 3 then
				flipped[car] = nil
				local look = chassis.CFrame.LookVector
				local flat = Vector3.new(look.X, 0, look.Z)
				if flat.Magnitude < 0.1 then
					flat = Vector3.zAxis
				end
				local at = chassis.Position + Vector3.new(0, 4, 0)
				car:PivotTo(CFrame.lookAt(at, at + flat.Unit))
				chassis.AssemblyLinearVelocity = Vector3.zero
				chassis.AssemblyAngularVelocity = Vector3.zero
			end
			continue
		end
		flipped[car] = nil
		local still = chassis.AssemblyLinearVelocity.Magnitude < 2.5 and chassis.AssemblyAngularVelocity.Magnitude < 1
		local grounded = 0
		for _, w in phys.Wheels do
			if w.Grounded then
				grounded += 1
			end
		end
		if still and grounded >= 3 then
			settled[car] = (settled[car] or 0) + dt
			if settled[car] > 0.75 then
				for _, d in car:GetDescendants() do
					if d:IsA("BasePart") then
						d.Anchored = true
					end
				end
			end
		else
			settled[car] = 0
		end
	end
end

-- A fresh, unparented copy of a car (for tests and tools); nobody drives it and the server does not step it.
function CarService.Template(id: string, modelId: string?): Model?
	local template = getTemplate(id, modelId or id)
	return template and template:Clone()
end

-- Studio / server use: spawn a car by Id for a player (see the top of this file).
function CarService.Spawn(player: Player, id: string, modelId: string?)
	lastSpawn[player] = nil
	spawnCar(player, id, modelId)
end

-- Takes a player's car off the map.
function CarService.Remove(player: Player)
	local car = cars[player]
	if car then
		car:Destroy()
	end
end

function CarService.Start()
	PhysicsService:RegisterCollisionGroup(CAR_GROUP)
	PhysicsService:RegisterCollisionGroup(RIDER_GROUP)
	PhysicsService:CollisionGroupSetCollidable(CAR_GROUP, RIDER_GROUP, false)

	-- report which tuned cars have a model and which are still missing one
	local have, missing = {}, {}
	for _, id in VehicleTuning.Ids() do
		if findSource(id) then
			table.insert(have, id)
		else
			table.insert(missing, id)
		end
	end
	print("[CarService] car models found: " .. (if #have > 0 then table.concat(have, ", ") else "none"))
	if #missing > 0 then
		print("[CarService] no model yet (add to ServerStorage.Vehicles): " .. table.concat(missing, ", "))
	end
	-- build every car that has a model now, so a broken one shows up at start and stays out of the admin menu
	local ids = table.clone(have)
	local adminCars = ServerStorage:FindFirstChild("AdminCars")
	if adminCars then
		for _, source in adminCars:GetChildren() do
			if findAdminSource(source.Name) and not table.find(ids, source.Name) then
				table.insert(ids, source.Name)
			end
		end
	end
	local catalog = Instance.new("Folder")
	catalog.Name = "AdminCarCatalog"
	for _, id in ids do
		if getTemplate(id, id) then
			local entry = Instance.new("StringValue")
			entry.Name = id
			entry.Value = labelOf(id)
			entry.Parent = catalog
		end
	end
	catalog.Parent = ReplicatedStorage

	Remotes.SpawnCar.OnServerEvent:Connect(function(player: Player, id: unknown)
		if id == nil then
			spawnCar(player, VehicleTuning.DEFAULT)
		elseif type(id) == "string" and catalog:FindFirstChild(id) then
			spawnCar(player, id)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		removeCar(player)
		lastSpawn[player] = nil
	end)
	RunService.Heartbeat:Connect(stepCars)
end

return CarService
