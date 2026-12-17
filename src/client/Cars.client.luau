--!strict
-- Cars (client): drives your car and draws every car's wheels, tyre marks and smoke.
--   * In the driver's seat your computer runs the car's physics (CarPhysics.Step) from the seat's
--     throttle/steer (keyboard W/S A/D, gamepad, phone thumbstick). Space / gamepad X / the on-screen
--     button = handbrake (it does not jump you out). F / gamepad B / the on-screen button = get out.
--   * For every car: wheels bounce on their springs, steer and roll; sliding tyres leave black marks on
--     the ground (they fade after ~10 s) and the rear tyres smoke.
--   * A car on its roof or side for 2 s while you drive slowly is put back on its wheels.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local CarPhysics = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CarPhysics"))

local player = Players.LocalPlayer
local carsFolder = workspace:WaitForChild("Cars")

local MARK_SLIDE = 13 -- studs/s across the tyre before it marks the road
local MARK_LIFE = 8 -- seconds before a mark starts to fade (then 2 s fade)
local MARK_MAX = 600
local MARK_WIDTH = 1.0
local MARK_COLOR = Color3.fromRGB(22, 22, 24)

local marksFolder = Instance.new("Folder")
marksFolder.Name = "TyreMarks"
marksFolder.Parent = workspace

type Visual = {
	Car: any, -- CarPhysics.Car
	LastMark: { [string]: Vector3? },
	Smoke: { [string]: { Attachment: Attachment, Emitter: ParticleEmitter } },
}

local visuals: { [Model]: Visual } = {}
local marks: { BasePart } = {}
local ignore: { Instance } = { marksFolder }
local handbrake = false
local driving: any = nil -- CarPhysics.Car of the car you drive
local upsideDown = 0

-- Characters are invisible to the wheel rays (a car does not ride up on a player's head).
local function refreshIgnore()
	local list: { Instance } = { marksFolder }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(list, p.Character)
		end
	end
	ignore = list
end
task.spawn(function()
	while true do
		refreshIgnore()
		task.wait(1)
	end
end)

local function makeSmoke(chassis: BasePart, name: string)
	local att = Instance.new("Attachment")
	att.Name = "Smoke_" .. name
	att.Parent = chassis
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(Color3.fromRGB(225, 225, 230))
	e.LightEmission = 0.05
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.6), NumberSequenceKeypoint.new(1, 7) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(0.8, 1.5)
	e.Speed = NumberRange.new(2, 5)
	e.SpreadAngle = Vector2.new(40, 40)
	e.Drag = 2
	e.Acceleration = Vector3.new(0, 3, 0)
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-40, 40)
	e.Rate = 0
	e.Parent = att
	return { Attachment = att, Emitter = e }
end

local function track(model: Instance)
	if not model:IsA("Model") or visuals[model] then
		return
	end
	local chassis = model:WaitForChild("Chassis", 10)
	if not chassis then
		return
	end
	for _, n in { "FL", "FR", "RL", "RR" } do
		if not chassis:WaitForChild("Motor_" .. n, 10) then
			return
		end
	end
	local car = CarPhysics.new(model)
	if not car then
		return
	end
	visuals[model] = {
		Car = car,
		LastMark = {},
		Smoke = {
			RL = makeSmoke(car.Chassis, "RL"),
			RR = makeSmoke(car.Chassis, "RR"),
		},
	}
end

for _, m in carsFolder:GetChildren() do
	task.spawn(track, m)
end
carsFolder.ChildAdded:Connect(function(m)
	task.spawn(track, m)
end)
carsFolder.ChildRemoved:Connect(function(m)
	visuals[m :: Model] = nil
end)

local function addMark(a: Vector3, b: Vector3, normal: Vector3)
	local length = (b - a).Magnitude
	if length < 0.05 or length > 30 then
		return
	end
	local mid = (a + b) / 2 + normal * 0.04
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = MARK_COLOR
	part.Transparency = 0.3
	part.Size = Vector3.new(MARK_WIDTH, 0.02, length + 0.15)
	part.CFrame = CFrame.lookAt(mid, mid + (b - a), normal)
	part.Parent = marksFolder
	table.insert(marks, part)
	if #marks > MARK_MAX then
		local old = table.remove(marks, 1)
		if old then
			old:Destroy()
		end
	end
	local fade = TweenService:Create(part, TweenInfo.new(2, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, MARK_LIFE), { Transparency = 1 })
	fade.Completed:Connect(function()
		local i = table.find(marks, part)
		if i then
			table.remove(marks, i)
		end
		part:Destroy()
	end)
	fade:Play()
end

local function effects(v: Visual, dt: number, isDriving: boolean)
	local car = v.Car
	local speed = math.abs(car.Speed)
	for _, w in car.Wheels do
		local locked = isDriving and handbrake and not w.Front and speed > 8
		local burnout = isDriving and not w.Front and (car.Seat and car.Seat.ThrottleFloat or 0) > 0.8 and speed < 25 and speed > 1
		local sliding = w.Grounded and speed > 6 and (math.abs(w.SideSpeed) > MARK_SLIDE or locked or burnout)
		local spot = w.HitPosition
		if sliding then
			local last = v.LastMark[w.Name]
			if last then
				if (spot - last).Magnitude > 0.8 then
					addMark(last, spot, w.HitNormal)
					v.LastMark[w.Name] = spot
				end
			else
				v.LastMark[w.Name] = spot
			end
		else
			v.LastMark[w.Name] = nil
		end
		local smoke = v.Smoke[w.Name]
		if smoke then
			smoke.Attachment.WorldPosition = spot + w.HitNormal * 0.4
			local amount = if sliding then math.clamp((math.abs(w.SideSpeed) - MARK_SLIDE) / 30, 0.25, 1) else 0
			if locked or burnout then
				amount = math.max(amount, 0.6)
			end
			smoke.Emitter.Rate = amount * 32
		end
	end
end

-- Controls while driving --------------------------------------------------------------------------

local hint: ScreenGui? = nil

local function showHint(on: boolean)
	if on and not hint then
		local gui = Instance.new("ScreenGui")
		gui.Name = "CarHint"
		gui.ResetOnSpawn = false
		local label = Instance.new("TextLabel")
		label.AnchorPoint = Vector2.new(0.5, 1)
		label.Position = UDim2.new(0.5, 0, 1, -18)
		label.Size = UDim2.fromOffset(460, 30)
		label.BackgroundColor3 = Color3.fromRGB(18, 16, 30)
		label.BackgroundTransparency = 0.25
		label.TextColor3 = Color3.fromRGB(246, 243, 255)
		label.Font = Enum.Font.GothamBold
		label.TextSize = 15
		label.Text = "W/S accelerează · A/D virează · Space frâna de mână · F cobori"
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 15)
		corner.Parent = label
		label.Parent = gui
		gui.Parent = player:WaitForChild("PlayerGui")
		hint = gui
	elseif not on and hint then
		hint:Destroy()
		hint = nil
	end
end

local function onHandbrake(_: string, state: Enum.UserInputState): Enum.ContextActionResult
	handbrake = state == Enum.UserInputState.Begin or state == Enum.UserInputState.Change
	return Enum.ContextActionResult.Sink
end

local function onExit(_: string, state: Enum.UserInputState): Enum.ContextActionResult
	if state == Enum.UserInputState.Begin then
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.Sit = false
			humanoid.Jump = true
		end
	end
	return Enum.ContextActionResult.Sink
end

local function setDriving(car: any)
	if car == driving then
		return
	end
	driving = car
	handbrake = false
	upsideDown = 0
	if car then
		local high = Enum.ContextActionPriority.High.Value + 10
		ContextActionService:BindActionAtPriority("CarHandbrake", onHandbrake, true, high, Enum.KeyCode.Space, Enum.KeyCode.ButtonX)
		ContextActionService:BindActionAtPriority("CarExit", onExit, true, high, Enum.KeyCode.F, Enum.KeyCode.ButtonB)
		ContextActionService:SetTitle("CarHandbrake", "Frână")
		ContextActionService:SetTitle("CarExit", "Coboară")
		ContextActionService:SetPosition("CarHandbrake", UDim2.new(1, -170, 1, -160))
		ContextActionService:SetPosition("CarExit", UDim2.new(1, -95, 1, -230))
		showHint(true)
	else
		ContextActionService:UnbindAction("CarHandbrake")
		ContextActionService:UnbindAction("CarExit")
		showHint(false)
	end
end

local function myCar(): any
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	if seat and seat:IsA("VehicleSeat") and seat.Name == "DriverSeat" then
		local model = seat.Parent
		local v = model and visuals[model :: Model]
		return v and v.Car
	end
	return nil
end

local function recover(car: any, dt: number)
	local chassis = car.Chassis :: BasePart
	if chassis.CFrame.UpVector.Y < 0.25 and chassis.AssemblyLinearVelocity.Magnitude < 15 then
		upsideDown += dt
		if upsideDown > 2 then
			upsideDown = 0
			local look = chassis.CFrame.LookVector
			local flat = Vector3.new(look.X, 0, look.Z)
			if flat.Magnitude < 0.1 then
				flat = Vector3.zAxis
			end
			local at = chassis.Position + Vector3.new(0, 4, 0)
			chassis.CFrame = CFrame.lookAt(at, at + flat.Unit)
			chassis.AssemblyLinearVelocity = Vector3.zero
			chassis.AssemblyAngularVelocity = Vector3.zero
		end
	else
		upsideDown = 0
	end
end

RunService.Stepped:Connect(function(_, dt: number)
	setDriving(myCar())
	for model, v in visuals do
		if not model.Parent then
			visuals[model] = nil
			continue
		end
		local car = v.Car
		local isDriving = car == driving
		if isDriving then
			local seat = car.Seat :: VehicleSeat?
			local throttle = if seat then seat.ThrottleFloat else 0
			local steer = if seat then seat.SteerFloat else 0
			CarPhysics.Step(car, dt, throttle, steer, handbrake, ignore)
			recover(car, dt)
			CarPhysics.Animate(car, dt, nil, handbrake)
		else
			car.SteerAngle = CarPhysics.GuessSteer(car)
			CarPhysics.Sense(car, ignore)
			CarPhysics.Animate(car, dt)
		end
		effects(v, dt, isDriving)
	end
end)
