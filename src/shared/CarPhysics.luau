--!strict
-- CarPhysics: an arcade raycast car. One invisible Chassis box carries the car; four rays (one per wheel)
-- hold it up on springs, and forces at the tyre contact points drive, brake and grip it. Grip has a limit:
-- past it the tyre slides, and a sliding rear tyre keeps less grip until the car slows or straightens.
-- That is the drift. The handbrake takes most of the rear grip away.
--
-- Runs on whoever owns the car's physics: the driver's computer while someone drives, the server for a
-- parked car. Sense() only looks (rays, speeds) and is what every other computer uses for wheel motion,
-- tyre marks and smoke.
--
-- Car model layout (CarService builds it): Model > Chassis (Part, PrimaryPart) with a Motor6D per wheel
-- named "Motor_FL" / "Motor_FR" / "Motor_RL" / "Motor_RR" (C0 = wheel centre, axes = the car's axes),
-- and the chassis attributes WheelRadius and Travel (studs).

local CarPhysics = {}

CarPhysics.Tune = {
	TopSpeed = 238, -- studs/s (240 km/h at 0.28 m per stud, Config: Supercar)
	ReverseSpeed = 50,
	Accel = 58, -- studs/s² from standstill, falling to 0 at top speed
	ReverseAccel = 32,
	Brake = 115, -- studs/s² when the pedal points against the motion
	Rolling = 9, -- studs/s² that slow a coasting car (engine braking)
	Drag = 0.00022, -- times speed²
	Downforce = 0.0011, -- studs/s² of extra press-down per (stud/s)² of speed: about a third of g at top speed
	GripFront = 1.25, -- tyre grip, as a fraction of the load on the tyre
	GripRear = 1.15,
	SlideGrip = 0.72, -- a tyre that is already sliding keeps this share of its grip
	SlideStart = 9, -- studs/s of sideways speed at a tyre before it counts as sliding
	PowerSlide = 0.25, -- throttle takes this share of grip off a sliding rear tyre
	HandbrakeGrip = 0.32, -- rear grip with the handbrake on
	SteerLow = math.rad(34), -- front wheel angle at a standstill
	SteerHigh = math.rad(9), -- ... and at SteerFadeSpeed and above
	SteerFadeSpeed = 170,
	SteerRate = 7, -- how fast the wheels follow the stick (per second)
	Damping = 0.45, -- spring damping ratio
	GripHeight = 0.85, -- tyre forces act this share of the way up to the centre of mass (1 = no body roll)
	AirSettle = 2.5, -- how fast spin dies away in the air (per second), so jumps land on the wheels
}

export type Wheel = {
	Name: string,
	Motor: Motor6D,
	Mount: Vector3, -- wheel centre in chassis space, at rest
	Front: boolean,
	Left: boolean,
	Grounded: boolean,
	Distance: number, -- ray hit distance from the ray origin
	HitPosition: Vector3,
	HitNormal: Vector3,
	Sliding: boolean,
	SideSpeed: number, -- studs/s across the tyre
	RollSpeed: number, -- studs/s along the tyre
	Spin: number, -- wheel rotation (radians), for the look only
	LastLoad: number,
}

export type Car = {
	Model: Model,
	Chassis: BasePart,
	Seat: VehicleSeat?,
	Wheels: { Wheel },
	Radius: number,
	Travel: number,
	Steer: number, -- -1..1, smoothed
	SteerAngle: number, -- radians of the front wheels (positive = left)
	Speed: number, -- studs/s along the car (negative = reversing)
	Params: RaycastParams,
}

local NAMES = { "FL", "FR", "RL", "RR" }

function CarPhysics.new(model: Model): Car?
	local chassis = model:FindFirstChild("Chassis")
	if not chassis or not chassis:IsA("BasePart") then
		return nil
	end
	local wheels: { Wheel } = {}
	for _, name in NAMES do
		local motor = chassis:FindFirstChild("Motor_" .. name)
		if not motor or not motor:IsA("Motor6D") then
			return nil
		end
		table.insert(wheels, {
			Name = name,
			Motor = motor,
			Mount = motor.C0.Position,
			Front = string.sub(name, 1, 1) == "F",
			Left = string.sub(name, 2, 2) == "L",
			Grounded = false,
			Distance = 0,
			HitPosition = Vector3.zero,
			HitNormal = Vector3.yAxis,
			Sliding = false,
			SideSpeed = 0,
			RollSpeed = 0,
			Spin = 0,
			LastLoad = 0,
		})
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { model }
	params.IgnoreWater = true
	local seat = model:FindFirstChildWhichIsA("VehicleSeat", true)
	local car: Car = {
		Model = model,
		Chassis = chassis,
		Seat = seat,
		Wheels = wheels,
		Radius = (chassis:GetAttribute("WheelRadius") :: number?) or 1.2,
		Travel = (chassis:GetAttribute("Travel") :: number?) or 1.1,
		Steer = 0,
		SteerAngle = 0,
		Speed = 0,
		Params = params,
	}
	return car
end

-- Rays and the things the tyres feel; no forces. ignore = extra instances the rays pass through.
function CarPhysics.Sense(car: Car, ignore: { Instance }?)
	local cf = car.Chassis.CFrame
	local up = cf.UpVector
	local len = car.Radius + car.Travel
	local list: { Instance } = { car.Model }
	if ignore then
		for _, inst in ignore do
			table.insert(list, inst)
		end
	end
	car.Params.FilterDescendantsInstances = list
	car.Speed = car.Chassis.AssemblyLinearVelocity:Dot(cf.LookVector)
	for _, w in car.Wheels do
		local origin = cf:PointToWorldSpace(w.Mount) + up * (car.Travel * 0.5)
		local hit = workspace:Raycast(origin, -up * len, car.Params)
		local fwd = cf.LookVector
		if w.Front then
			fwd = CFrame.fromAxisAngle(up, car.SteerAngle):VectorToWorldSpace(fwd)
		end
		local right = fwd:Cross(up)
		local contact = if hit then hit.Position else origin - up * len
		local v = car.Chassis:GetVelocityAtPosition(contact)
		w.SideSpeed = v:Dot(right)
		w.RollSpeed = v:Dot(fwd)
		if hit then
			w.Grounded = true
			w.Distance = hit.Distance
			w.HitPosition = hit.Position
			w.HitNormal = hit.Normal
		else
			w.Grounded = false
			w.Distance = len
			w.HitPosition = contact
			w.HitNormal = up
			w.Sliding = false
		end
	end
end

local function clampMag(v: number, limit: number): number
	return math.clamp(v, -limit, limit)
end

-- One physics frame for the owner of the car. throttle/steer: -1..1 (steer +1 = right), handbrake: bool.
-- parked = nobody drives it: full brakes on every wheel.
function CarPhysics.Step(car: Car, dt: number, throttle: number, steer: number, handbrake: boolean, ignore: { Instance }?, parked: boolean?)
	local T = CarPhysics.Tune
	local chassis = car.Chassis
	dt = math.min(dt, 1 / 20)

	-- steering follows the stick smoothly; less lock at speed
	car.Steer += (steer - car.Steer) * math.min(1, dt * T.SteerRate)
	local fade = math.clamp(math.abs(car.Speed) / T.SteerFadeSpeed, 0, 1)
	car.SteerAngle = -car.Steer * (T.SteerLow + (T.SteerHigh - T.SteerLow) * fade)

	CarPhysics.Sense(car, ignore)

	local cf = chassis.CFrame
	local up = cf.UpVector
	local mass = chassis.AssemblyMass
	local g = workspace.Gravity
	local quarter = mass / 4
	local restDistance = car.Radius + car.Travel * 0.5
	local k = quarter * g / (car.Travel * 0.5)
	local c = 2 * T.Damping * math.sqrt(k * quarter)
	local speed = car.Speed
	local grounded = 0
	local rearGrounded = 0
	for _, w in car.Wheels do
		if w.Grounded then
			grounded += 1
			if not w.Front then
				rearGrounded += 1
			end
		end
	end

	-- engine / brakes, as one along-the-car acceleration shared by the tyres that touch the ground
	local drive = 0 -- studs/s² for the rear tyres
	local brake = 0 -- studs/s² against the motion, all tyres
	if throttle > 0.05 then
		if speed < -3 then
			brake = T.Brake * throttle
		else
			drive = T.Accel * throttle * math.max(0, 1 - (speed / T.TopSpeed) ^ 2)
		end
	elseif throttle < -0.05 then
		if speed > 3 then
			brake = T.Brake * -throttle
		else
			drive = -T.ReverseAccel * -throttle * math.max(0, 1 - (-speed / T.ReverseSpeed) ^ 2)
		end
	end
	if parked then
		brake = T.Brake
	end
	local resist = T.Rolling + T.Drag * speed * speed

	for _, w in car.Wheels do
		if not w.Grounded then
			w.LastLoad = 0
			continue
		end
		local origin = cf:PointToWorldSpace(w.Mount) + up * (car.Travel * 0.5)
		-- spring
		local compression = restDistance + car.Travel * 0.5 - w.Distance
		local compressionSpeed = math.clamp((compression - w.LastLoad) / dt, -40, 40)
		w.LastLoad = compression
		local load = math.max(0, k * compression + c * compressionSpeed)
		chassis:ApplyImpulseAtPosition(up * load * dt, origin)

		local fwd = cf.LookVector
		if w.Front then
			fwd = CFrame.fromAxisAngle(up, car.SteerAngle):VectorToWorldSpace(fwd)
		end
		local right = fwd:Cross(up)
		-- tyre forces pushed up towards the centre of mass: hard turns slide instead of tipping the car over
		local com = chassis.AssemblyCenterOfMass
		local at = w.HitPosition + up * ((com - w.HitPosition):Dot(up) * T.GripHeight)

		-- along the tyre: drive (rear), brakes, rolling resistance, handbrake lock (rear)
		local along = 0
		if not w.Front and rearGrounded > 0 then
			along += drive * mass / rearGrounded
		end
		local stopping = (brake + resist) * mass / grounded
		local holding = math.abs(throttle) < 0.05 and math.abs(speed) < 1.5
		if holding then
			stopping = math.max(stopping, math.abs(w.RollSpeed) * quarter / dt * 0.5)
		end
		along -= math.sign(w.RollSpeed) * math.min(stopping, math.abs(w.RollSpeed) * quarter / dt)
		local rearLock = handbrake and not w.Front
		if rearLock then
			local lockGrip = T.HandbrakeGrip * load
			along -= math.sign(w.RollSpeed) * math.min(lockGrip, math.abs(w.RollSpeed) * quarter / dt)
		end

		-- across the tyre: grip up to a limit, less once sliding
		local grip = (if w.Front then T.GripFront else T.GripRear) * load
		if rearLock then
			grip = T.HandbrakeGrip * load
		elseif w.Sliding then
			grip *= T.SlideGrip
			if not w.Front and throttle > 0 then
				grip *= 1 - T.PowerSlide * throttle
			end
		end
		local side = clampMag(-w.SideSpeed * quarter / dt * 0.8, grip)
		local across = math.abs(w.SideSpeed)
		if rearLock or across > T.SlideStart then
			w.Sliding = true
		elseif across < T.SlideStart * 0.6 then
			w.Sliding = false
		end

		chassis:ApplyImpulseAtPosition((fwd * along + right * side) * dt, at)
	end

	-- in the air: let the spin die away so it lands on its wheels
	if grounded == 0 then
		chassis.AssemblyAngularVelocity *= math.max(0, 1 - T.AirSettle * dt)
	end

	-- downforce keeps it planted at speed
	if grounded > 0 then
		chassis:ApplyImpulse(-up * mass * T.Downforce * speed * speed * dt)
	end
end

-- Wheel look: suspension travel, steering, rolling. Call every frame on every computer after Sense/Step.
function CarPhysics.Animate(car: Car, dt: number, steerAngle: number?, lockRear: boolean?)
	local rest = car.Radius + car.Travel * 0.5
	for _, w in car.Wheels do
		local drop = math.clamp(w.Distance - rest, -car.Travel * 0.5, car.Travel * 0.5)
		if not (lockRear and not w.Front) then
			w.Spin -= w.RollSpeed / car.Radius * dt
			w.Spin %= math.pi * 2
		end
		local turn = if w.Front then (steerAngle or car.SteerAngle) else 0
		w.Motor.Transform = CFrame.new(0, -drop, 0) * CFrame.Angles(0, turn, 0) * CFrame.Angles(w.Spin, 0, 0)
	end
end

-- Front wheel angle for a car someone else drives, guessed from how fast it turns.
function CarPhysics.GuessSteer(car: Car): number
	local yaw = car.Chassis.AssemblyAngularVelocity:Dot(car.Chassis.CFrame.UpVector)
	local speed = car.Speed
	if math.abs(speed) < 2 then
		return car.SteerAngle * 0.9
	end
	local front = car.Wheels[1].Mount.Z
	local rear = car.Wheels[3].Mount.Z
	local base = math.abs(front - rear)
	local angle = math.atan(yaw * base / speed)
	return math.clamp(angle, -CarPhysics.Tune.SteerLow, CarPhysics.Tune.SteerLow)
end

return CarPhysics
