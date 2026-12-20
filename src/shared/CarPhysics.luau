--!strict
-- CarPhysics: a raycast car. One invisible Chassis box carries the car; four rays (one per wheel) find
-- the ground and hold it up on springs, and impulses at the tyre contact points drive, brake and grip it.
-- No BodyVelocity/BodyGyro: only BasePart:ApplyImpulseAtPosition on the chassis assembly, so mass and the
-- centre of mass (CarService puts a heavy ballast low in the car) decide how it pitches, rolls and turns.
--
-- Each wheel has: a spring with preload (the car rests mid-travel), damping, a bump stop at the end of
-- its travel, and an anti-roll bar to the other wheel on its axle. Grip has a limit: past it the tyre
-- slides, and a sliding tyre keeps less grip (SlideGrip) until it slows down. Driving or braking hard
-- uses up some of a tyre's sideways grip, so you can't floor it and corner at the limit at the same time.
--
-- All numbers come from VehicleTuning (per car, by the chassis attribute "VehicleId").
--
-- Runs on whoever owns the car's physics: the driver's computer while someone drives, the server for a
-- parked car. Sense() only looks (rays, speeds) and is what every other computer uses for wheel motion,
-- tyre marks and smoke.
--
-- Car model layout (CarService builds it): Model > Chassis (Part, PrimaryPart) with, per wheel
-- ("FL", "FR", "RL", "RR"), a Motor6D "Motor_<w>" from the chassis to the wheel hub (C0 = wheel centre,
-- axes = the car's axes; moves the wheel up/down and steers it) and optionally a Motor6D "Spin_<w>" from
-- the hub to the tyre (rolls it). Chassis attributes: VehicleId, WheelRadius (studs).

local VehicleTuning = require(script.Parent.VehicleTuning)

local CarPhysics = {}

export type Wheel = {
	Name: string,
	Motor: Motor6D,
	SpinMotor: Motor6D?,
	Mount: Vector3, -- wheel centre in chassis space, as modelled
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
	Compression: number, -- studs into its travel (0 = fully dropped, Travel = bump stop)
}

export type Car = {
	Model: Model,
	Chassis: BasePart,
	Seat: VehicleSeat?,
	Wheels: { Wheel },
	Tune: VehicleTuning.Tune,
	Id: string,
	Radius: number,
	Travel: number, -- studs
	Steer: number, -- -1..1, smoothed
	SteerAngle: number, -- radians of the front wheels (positive = left)
	Speed: number, -- studs/s along the car (negative = reversing)
	Params: RaycastParams,
}

local NAMES = { "FL", "FR", "RL", "RR" }

-- Builds the physics state for a car model; nil if the model is not a built car.
function CarPhysics.new(model: Model): Car?
	local chassis = model:FindFirstChild("Chassis")
	if not chassis or not chassis:IsA("BasePart") then
		return nil
	end
	local id = (chassis:GetAttribute("VehicleId") :: string?) or VehicleTuning.DEFAULT
	local tune = VehicleTuning.Get(id) or VehicleTuning.Get(VehicleTuning.DEFAULT)
	if not tune then
		return nil
	end
	local wheels: { Wheel } = {}
	for _, name in NAMES do
		local motor = chassis:FindFirstChild("Motor_" .. name)
		if not motor or not motor:IsA("Motor6D") then
			return nil
		end
		local spin = chassis:FindFirstChild("Spin_" .. name)
		table.insert(wheels, {
			Name = name,
			Motor = motor,
			SpinMotor = if spin and spin:IsA("Motor6D") then spin else nil,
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
			Compression = 0,
		})
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { model }
	params.IgnoreWater = true
	local radius = tune.WheelRadius or (chassis:GetAttribute("WheelRadius") :: number?) or 1.2
	local car: Car = {
		Model = model,
		Chassis = chassis,
		Seat = model:FindFirstChildWhichIsA("VehicleSeat", true),
		Wheels = wheels,
		Tune = tune,
		Id = id,
		Radius = radius,
		Travel = tune.Travel * radius,
		Steer = 0,
		SteerAngle = 0,
		Speed = 0,
		Params = params,
	}
	return car
end

-- Where a wheel's ray starts: the top of its travel, in world space.
local function rayOrigin(car: Car, cf: CFrame, w: Wheel): Vector3
	return cf:PointToWorldSpace(w.Mount) + cf.UpVector * (car.Travel * 0.5 - car.Tune.RideHeight)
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
		local origin = rayOrigin(car, cf, w)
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

local function driven(tune: VehicleTuning.Tune, w: Wheel): boolean
	if tune.Drive == "AWD" then
		return true
	elseif tune.Drive == "FWD" then
		return w.Front
	end
	return not w.Front
end

-- One physics frame for the owner of the car. throttle/steer: -1..1 (steer +1 = right), handbrake: bool.
-- parked = nobody drives it: full brakes on every wheel.
function CarPhysics.Step(car: Car, dt: number, throttle: number, steer: number, handbrake: boolean, ignore: { Instance }?, parked: boolean?)
	local T = car.Tune
	local chassis = car.Chassis
	dt = math.min(dt, 1 / 20)
	throttle = math.clamp(throttle, -1, 1)
	steer = math.clamp(steer, -1, 1)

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
	local half = car.Travel * 0.5
	local len = car.Radius + car.Travel
	-- spring: with SpringRate 1, twice the car's weight pushes a wheel from mid-travel to the bump stop
	local k = T.SpringRate * quarter * g / half
	local c = 2 * T.Damping * math.sqrt(k * quarter)
	local speed = car.Speed

	local grounded, drivenGrounded = 0, 0
	for _, w in car.Wheels do
		if w.Grounded then
			grounded += 1
			if driven(T, w) then
				drivenGrounded += 1
			end
		end
	end

	-- engine / brakes, as one along-the-car acceleration shared by the tyres that touch the ground
	local drive = 0 -- studs/s² for the driven tyres
	local brake = 0 -- studs/s² against the motion, all tyres
	if throttle > 0.05 then
		if speed < -3 then
			brake = T.Brake * throttle
		else
			drive = T.Accel * throttle * math.max(0, 1 - (speed / T.TopSpeed) ^ 2)
		end
		-- low gears: going uphill the engine also cancels HillAssist of the slope's pull
		local uphill = cf.LookVector.Y * workspace.Gravity
		if uphill > 0 and speed < T.TopSpeed * 0.6 then
			drive += uphill * T.HillAssist * throttle
		end
	elseif throttle < -0.05 then
		if speed > 3 then
			brake = T.Brake * -throttle
		else
			drive = -T.ReverseAccel * -throttle * math.max(0, 1 - (-speed / T.ReverseSpeed) ^ 2)
			local uphill = -cf.LookVector.Y * workspace.Gravity -- reversing up a slope
			if uphill > 0 then
				drive -= uphill * T.HillAssist * -throttle
			end
		end
	end
	if parked then
		brake = T.Brake
	end
	local coasting = math.abs(throttle) < 0.05
	local resist = (if coasting then T.Rolling else 0) + T.Drag * speed * speed
	-- forces are applied once per frame, so a spring or damper that is too stiff for the frame rate
	-- overshoots and the car shakes itself apart; cap them to what this frame length can integrate
	-- (roll and pitch swing faster than up/down, more so with stiff anti-roll bars, hence the divisor)
	local kMax = quarter * (0.9 / dt) ^ 2 / (3 * (1 + 2 * T.AntiRoll))
	k = math.min(k, kMax)
	c = math.min(c, quarter / dt * 0.3)
	local holding = coasting and math.abs(speed) < 3
	local gravity = Vector3.new(0, -g, 0)

	-- spring loads first (each anti-roll bar needs both wheels of its axle)
	local loads: { number } = {}
	for i, w in car.Wheels do
		if not w.Grounded then
			w.Compression = 0
			loads[i] = 0
			continue
		end
		local x = len - w.Distance -- studs into the travel
		w.Compression = x
		-- how fast the wheel is being pushed into its travel (the ground is taken as still)
		local xSpeed = -car.Chassis:GetVelocityAtPosition(rayOrigin(car, cf, w)):Dot(w.HitNormal)
		local load = quarter * g + k * (x - half) + c * xSpeed -- preload holds it at mid-travel
		if x > car.Travel then
			load += math.min(k * 3, kMax) * (x - car.Travel) -- bump stop
		end
		loads[i] = load
	end
	for axle = 0, 1 do
		local l, r = car.Wheels[axle * 2 + 1], car.Wheels[axle * 2 + 2]
		local bar = T.AntiRoll * k * (l.Compression - r.Compression)
		if l.Grounded then
			loads[axle * 2 + 1] += bar
		end
		if r.Grounded then
			loads[axle * 2 + 2] -= bar
		end
	end

	local com = chassis.AssemblyCenterOfMass
	local normalSum = Vector3.zero
	for i, w in car.Wheels do
		if not w.Grounded then
			continue
		end
		normalSum += w.HitNormal
		local load = math.max(0, loads[i])
		chassis:ApplyImpulseAtPosition(up * load * dt, rayOrigin(car, cf, w))

		local fwd = cf.LookVector
		if w.Front then
			fwd = CFrame.fromAxisAngle(up, car.SteerAngle):VectorToWorldSpace(fwd)
		end
		local right = fwd:Cross(up)
		-- tyre forces act part of the way up to the centre of mass: BodyRoll 0 = no lean at all
		local at = w.HitPosition + up * ((com - w.HitPosition):Dot(up) * (1 - T.BodyRoll))

		-- along the tyre: drive, brakes, rolling resistance, handbrake lock (rear)
		local along = 0
		if drivenGrounded > 0 and driven(T, w) then
			along += drive * mass / drivenGrounded
		end
		local baseGrip = (if w.Front then T.GripFront else T.GripRear) * load
		if holding then
			-- standing still with no pedal (also on a slope): the tyres hold it, like a car in gear with
			-- the brake on, up to what they can grip (a slope too steep for the tyres still slides)
			local slopeFwd = fwd - w.HitNormal * fwd:Dot(w.HitNormal) -- along the ground, not the (leaning) body
			local want = -w.RollSpeed * quarter / dt * 0.5 - gravity:Dot(slopeFwd) * mass / grounded
			along += math.clamp(want, -baseGrip, baseGrip)
		else
			local stopping = (brake + resist) * mass / grounded
			along -= math.sign(w.RollSpeed) * math.min(stopping, math.abs(w.RollSpeed) * quarter / dt)
		end
		local rearLock = handbrake and not w.Front
		if rearLock then
			along -= math.sign(w.RollSpeed) * math.min(T.HandbrakeGrip * load, math.abs(w.RollSpeed) * quarter / dt)
		end

		-- across the tyre: grip up to a limit; less once sliding; less while it also drives or brakes hard.
		-- The tyre also holds against gravity pulling the car sideways on a slope.
		local grip = baseGrip
		if rearLock then
			grip = T.HandbrakeGrip * load
		elseif w.Sliding then
			grip *= T.SlideGrip
			if driven(T, w) and throttle > 0 then
				grip *= 1 - T.PowerSlide * throttle
			end
		end
		grip = math.sqrt(math.max(grip * grip - along * along, (grip * 0.35) ^ 2))
		local slopeRight = right - w.HitNormal * right:Dot(w.HitNormal)
		local side = math.clamp(-w.SideSpeed * quarter / dt * 0.8 - gravity:Dot(slopeRight) * mass / grounded, -grip, grip)
		local across = math.abs(w.SideSpeed)
		if rearLock or across > T.SlideStart then
			w.Sliding = true
		elseif across < T.SlideStart * 0.6 then
			w.Sliding = false
		end

		chassis:ApplyImpulseAtPosition((fwd * along + right * side) * dt, at)
	end

	if grounded == 0 then
		-- in the air: let the spin die away so it lands on its wheels
		chassis.AssemblyAngularVelocity *= math.max(0, 1 - T.AirSettle * dt)
	else
		-- downforce keeps it planted at speed
		chassis:ApplyImpulse(-up * mass * T.Downforce * speed * speed * dt)
		-- leaning past RollLimit (against the ground under it): stop the lean growing and ease it back
		local normal = normalSum.Unit
		local roll = math.asin(math.clamp(cf.RightVector:Dot(normal), -1, 1)) -- positive = right side high
		local excess = math.abs(roll) - T.RollLimit
		if excess > 0 then
			local look = cf.LookVector
			local av = chassis.AssemblyAngularVelocity
			local rate = av:Dot(look) -- positive = right side going down
			local dir = math.sign(roll) -- the way that levels it
			if rate * dir < 0 then
				av -= look * rate * math.min(1, dt * 12)
			end
			av += look * dir * math.min(excess, 0.5) * 8 * dt
			chassis.AssemblyAngularVelocity = av
		end
	end
end

-- Wheel look: suspension travel, steering, rolling. Call every frame on every computer after Sense/Step.
function CarPhysics.Animate(car: Car, dt: number, steerAngle: number?, lockRear: boolean?)
	local ride = car.Tune.RideHeight
	local half = car.Travel * 0.5
	for _, w in car.Wheels do
		-- wheel centre below its modelled position
		local drop = math.clamp(w.Distance - car.Radius - half + ride, ride - half, ride + half)
		if not (lockRear and not w.Front) then
			w.Spin -= w.RollSpeed / car.Radius * dt
			w.Spin %= math.pi * 2
		end
		local turn = if w.Front then (steerAngle or car.SteerAngle) else 0
		local spin = w.SpinMotor
		if spin then
			w.Motor.Transform = CFrame.new(0, -drop, 0) * CFrame.Angles(0, turn, 0)
			spin.Transform = CFrame.Angles(w.Spin, 0, 0)
		else
			w.Motor.Transform = CFrame.new(0, -drop, 0) * CFrame.Angles(0, turn, 0) * CFrame.Angles(w.Spin, 0, 0)
		end
	end
end

-- Front wheel angle for a car someone else drives, guessed from how fast it turns.
function CarPhysics.GuessSteer(car: Car): number
	local yaw = car.Chassis.AssemblyAngularVelocity:Dot(car.Chassis.CFrame.UpVector)
	local speed = car.Speed
	if math.abs(speed) < 2 then
		return car.SteerAngle * 0.9
	end
	local base = math.abs(car.Wheels[1].Mount.Z - car.Wheels[3].Mount.Z)
	local angle = math.atan(yaw * base / speed)
	return math.clamp(angle, -car.Tune.SteerLow, car.Tune.SteerLow)
end

return CarPhysics
