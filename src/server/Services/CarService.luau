--!strict
-- CarService: the drivable Supercar.
--   * Turns the imported model (ServerStorage.Supercar: Body_1..N and Wheel_FL/FR/RL/RR MeshParts, from
--     blender/masini/supercar.py) into a car once at start: real size, an invisible Chassis box that
--     carries everything, a low ballast so it does not roll over, wheels on Motor6Ds, a driver seat.
--   * SpawnCar remote: a player who owns a Supercar (Black Market, Inventory.Supercar >= 1; always in
--     Studio) gets one next to them and is put in the driver's seat. One car per player; spawning again
--     replaces it; it goes away when the player leaves.
--   * Physics belongs to the driver's computer while they drive (Cars.client.luau). The server runs it
--     for cars nobody drives, so they roll to a stop and rest on their springs, then parks them (anchored).

local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local CarPhysics = require(ReplicatedStorage.Shared.CarPhysics)
local DataService = require(script.Parent.DataService)
local Remotes = require(script.Parent.Remotes)

local CarService = {}

local ITEM_ID = "Supercar"
local LENGTH = 17.1 -- studs (4.79 m)
local SPAWN_COOLDOWN = 3
local WHEELS = { "FL", "FR", "RL", "RR" }

local templates: {[string]: Model} = {}
local labels: {[string]: string} = {}
local cars: { [Player]: Model } = {}
local physics: { [Model]: any } = {}
local lastSpawn: { [Player]: number } = {}
local settled: { [Model]: number } = {}
local riders: { [Model]: Model } = {} -- car -> character in the driver's seat
local flipped: { [Model]: number } = {}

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

-- Builds the car template from the imported model. Returns nil (with a warning) if parts are missing.
local function build(source: Model): Model?
	local src = source:Clone()
	local body: { BasePart } = {}
	local wheels: { [string]: BasePart } = {}
	for _, d in src:GetDescendants() do
		if d:IsA("BasePart") then
			local w = string.match(d.Name, "^Wheel_([FR][LR])$")
			if w then
				wheels[w] = d
			elseif string.match(d.Name, "^Body_%d+$") then
				table.insert(body, d)
			end
		end
	end
	for _, w in WHEELS do
		if not wheels[w] then
			warn("[CarService] ServerStorage." .. source.Name .. " has no Wheel_" .. w)
			return nil
		end
	end
	if #body == 0 then
		warn("[CarService] ServerStorage." .. source.Name .. " has no Body_ parts")
		return nil
	end

	-- the car's own axes, from where its wheels are (works whatever way the importer turned it)
	local function mid(a: string, b: string): Vector3
		return (wheels[a].Position + wheels[b].Position) / 2
	end
	local forward = (mid("FL", "FR") - mid("RL", "RR")).Unit
	local leftish = (mid("FL", "RL") - mid("FR", "RR")).Unit
	local up = forward:Cross(leftish).Unit -- forward x left = up
	local right = forward:Cross(up)
	local rot = CFrame.fromMatrix(Vector3.zero, right, up)

	-- real size
	local all = table.clone(body)
	for _, w in WHEELS do
		table.insert(all, wheels[w])
	end
	local model = Instance.new("Model")
	model.Name = ITEM_ID
	for _, p in all do
		p.Parent = model
	end
	local f0, f1 = spanAll(body, forward)
	model:ScaleTo(LENGTH / (f1 - f0))

	-- measurements in the car frame (after scaling)
	f0, f1 = spanAll(all, forward)
	local r0, r1 = spanAll(all, right)
	local u0, u1 = spanAll(all, up)
	local wl0, wl1 = span(wheels.FL, up)
	local radius = (wl1 - wl0) / 2
	local ground = u0
	local centre = right * (r0 + r1) / 2 + forward * (f0 + f1) / 2 + up * ground -- on the ground, under the middle
	local base = rot + centre
	local width, length, height = r1 - r0, f1 - f0, u1 - u0

	local chassis = Instance.new("Part")
	chassis.Name = "Chassis"
	chassis.Transparency = 1
	chassis.CastShadow = false
	local bottom = radius * 0.75
	local top = height * 0.88
	chassis.Size = Vector3.new(width * 0.9, top - bottom, length * 0.92)
	chassis.CFrame = base * CFrame.new(0, (bottom + top) / 2, 0)
	chassis.CustomPhysicalProperties = PhysicalProperties.new(0.3, 0.05, 0, 1, 1)
	chassis.CollisionGroup = CAR_GROUP
	chassis.TopSurface = Enum.SurfaceType.Smooth
	chassis.BottomSurface = Enum.SurfaceType.Smooth
	chassis:SetAttribute("WheelRadius", radius)
	chassis:SetAttribute("Travel", radius * 0.9)
	chassis:SetAttribute("GroundOffset", (bottom + top) / 2) -- chassis centre height above the ground at rest
	chassis.Parent = model

	-- heavy and low: keeps the centre of mass near the axles so hard turns slide instead of rolling over
	local ballast = Instance.new("Part")
	ballast.Name = "Ballast"
	ballast.Transparency = 1
	ballast.CanCollide = false
	ballast.CanQuery = false
	ballast.CanTouch = false
	ballast.CastShadow = false
	ballast.Size = Vector3.new(width * 0.6, 0.4, length * 0.6)
	ballast.CFrame = base * CFrame.new(0, radius, 0)
	ballast.CustomPhysicalProperties = PhysicalProperties.new(30, 0.3, 0, 1, 1)
	ballast.Parent = model
	local bw = Instance.new("WeldConstraint")
	bw.Part0 = chassis
	bw.Part1 = ballast
	bw.Parent = ballast

	for _, p in body do
		noCollide(p)
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = chassis
		weld.Part1 = p
		weld.Parent = p
	end
	for _, w in WHEELS do
		local p = wheels[w]
		noCollide(p)
		local at = rot + p.Position -- wheel centre, car axes
		local motor = Instance.new("Motor6D")
		motor.Name = "Motor_" .. w
		motor.Part0 = chassis
		motor.Part1 = p
		motor.C0 = chassis.CFrame:ToObjectSpace(at)
		motor.C1 = p.CFrame:ToObjectSpace(at)
		motor.Parent = chassis
	end

	-- driver seat: left side, a little ahead of the middle (the driver of a left-hand-drive car)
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
	seat.CFrame = base * CFrame.new(-width * 0.2, radius * 0.45, length * 0.06)
	seat.Parent = model
	local sw = Instance.new("WeldConstraint")
	sw.Part0 = chassis
	sw.Part1 = seat
	sw.Parent = seat

	model.PrimaryPart = chassis
	src:Destroy()
	print(string.format("[CarService] %s ready: %.1f x %.1f x %.1f studs, wheel radius %.2f, %d body parts",
		ITEM_ID, width, height, length, radius, #body))
	return model
end

local function owns(player: Player): boolean
	if RunService:IsStudio() then
		return true
	end
	local data = DataService.Get(player)
	return data ~= nil and ((data.Inventory[ITEM_ID] :: number?) or 0) >= 1
end

local function removeCar(player: Player)
	local car = cars[player]
	if car then
		cars[player] = nil
		physics[car] = nil
		settled[car] = nil
		riders[car] = nil
		flipped[car] = nil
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

local function onSeatChanged(car: Model, seat: VehicleSeat, owner: Player)
	local humanoid = seat.Occupant
	local chassis = car.PrimaryPart :: BasePart
	if humanoid then
		local driver = Players:GetPlayerFromCharacter(humanoid.Parent)
		if driver ~= owner then
			humanoid.Sit = false
			task.defer(function()
				humanoid.Jump = true
			end)
			if driver then
				Remotes.Notify:FireClient(driver, "Mașina asta e a lui " .. owner.DisplayName .. ".", "error")
			end
			return
		end
		unpark(car)
		flipped[car] = nil
		local character = humanoid.Parent :: Model
		riders[car] = character
		setGroup(character, RIDER_GROUP)
		chassis:SetNetworkOwner(owner)
	else
		-- out by the driver's door, on the ground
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
			task.delay(1, function()
				if character.Parent and not (riders[car] == character) then
					setGroup(character, "Default")
				end
			end)
		end
		if chassis.Anchored == false and chassis:IsDescendantOf(workspace) then
			chassis:SetNetworkOwner(nil)
		end
	end
end

local function spawnCar(player: Player, choice: any)
	if choice ~= nil and (typeof(choice) ~= "string" or player:GetAttribute("AKAdmin") ~= true) then
		return
	end
	local id = choice or "M4"
	local template = templates[id]
	if not template then
		Remotes.Notify:FireClient(player, "Mașina nu e încă în joc.", "error")
		return
	end
	if choice == nil and not owns(player) then
		Remotes.Notify:FireClient(player, "Cumpără un Supercar de la Black Market ca să-l poți conduce.", "error")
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

	-- beside the player, facing the way they face, on whatever ground is there
	local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	if look.Magnitude < 0.1 then
		look = Vector3.zAxis
	end
	look = look.Unit
	local spot = root.Position + look:Cross(Vector3.yAxis) * 9
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character, carsFolder }
	local hit = workspace:Raycast(spot + Vector3.new(0, 25, 0), Vector3.new(0, -80, 0), params)
	local groundY = if hit then hit.Position.Y else root.Position.Y - 3

	local car = (template :: Model):Clone()
	car.Name = player.Name .. "_" .. (choice or ITEM_ID)
	car:SetAttribute("VehicleId", id)
	car:SetAttribute("Owner", player.UserId)
	local chassis = car.PrimaryPart :: BasePart
	local at = Vector3.new(spot.X, groundY + (chassis:GetAttribute("GroundOffset") :: number) + 0.6, spot.Z)
	car:PivotTo(CFrame.lookAt(at, at + look))
	car.Parent = carsFolder
	cars[player] = car
	physics[car] = CarPhysics.new(car)

	local seat = car:FindFirstChild("DriverSeat") :: VehicleSeat
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		onSeatChanged(car, seat, player)
	end)

	-- get back in: E next to the car (the seat itself is inside the collision box)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Conduce"
	prompt.ObjectText = labels[id]
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.Parent = chassis
	prompt.Triggered:Connect(function(who: Player)
		local h = who.Character and who.Character:FindFirstChildOfClass("Humanoid")
		if who ~= player then
			Remotes.Notify:FireClient(who, "Mașina asta e a lui " .. player.DisplayName .. ".", "error")
		elseif h and h.Health > 0 and not seat.Occupant then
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

-- Parked cars: brakes on, springs working, then anchored once still.
local function stepParked(dt: number)
	for car, phys in physics do
		local chassis = phys.Chassis :: BasePart
		if chassis.Anchored or not car.Parent then
			continue
		end
		local seat = phys.Seat :: VehicleSeat?
		if seat and seat.Occupant then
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

function CarService.Start()
	PhysicsService:RegisterCollisionGroup(CAR_GROUP)
	PhysicsService:RegisterCollisionGroup(RIDER_GROUP)
	PhysicsService:CollisionGroupSetCollidable(CAR_GROUP, RIDER_GROUP, false)
	local catalog = Instance.new("Folder")
	catalog.Name = "AdminCarCatalog"
	local function register(source: Instance, id: string, label: string)
		if templates[id] or not source:IsA("Model") then return end
		for _, d in source:GetDescendants() do
			if d:IsA("LuaSourceContainer") or (d:IsA("MeshPart") and d.MeshId == "") then return end
		end
		local ok, model = pcall(build, source)
		if not ok or not model then
			warn("[CarService] Invalid vehicle", id, model)
			return
		end
		templates[id] = model
		labels[id] = label
		local entry = Instance.new("StringValue")
		entry.Name = id
		entry.Value = label
		entry.Parent = catalog
	end
	for _, source in ServerStorage:GetChildren() do
		if source.Name == ITEM_ID then register(source, "M4", "BMW M4") end
	end
	local extra = ServerStorage:FindFirstChild("AdminCars")
	if extra then
		for _, source in extra:GetChildren() do
			if source.Name ~= "M4" then
				register(source, source.Name, tostring(source:GetAttribute("DisplayName") or source.Name))
			end
		end
	end
	catalog.Parent = game:GetService("ReplicatedStorage")
	Remotes.SpawnCar.OnServerEvent:Connect(spawnCar)
	Players.PlayerRemoving:Connect(function(player)
		removeCar(player)
		lastSpawn[player] = nil
	end)
	RunService.Heartbeat:Connect(stepParked)
end

return CarService
