--!strict
-- VehicleTuning: every number that decides how a car drives, in one place.
--
-- How it fits together:
--   * CLASSES holds one full set of values per class (Performance, Mid, SUV, Starter).
--   * CARS lists each car: its class, its size and weight, and any value that differs from its class.
--     A car gets its class's values first, then its own overrides on top (VehicleTuning.Get does this).
--   * CarService builds a car from ServerStorage.Vehicles.<Id> (or ServerStorage.<Id>) and puts the Id
--     on the chassis as the attribute "VehicleId"; CarPhysics reads the tuning from that.
--
-- Units: studs and seconds. 1 stud = 0.28 m, so 100 km/h = 99 studs/s. Roblox gravity is 196.2 studs/s²
-- (about 5.6 times real gravity in these units), so accelerations here are bigger than real-world numbers.
-- Do not paste real horsepower or kg into these fields: they are game-feel values, not physics data.

local VehicleTuning = {}

export type Tune = {
	Class: string,
	-- size and weight (set per car)
	Length: number?, -- studs, bumper to bumper; the model is scaled to this. nil = keep the model's size
	Mass: number, -- whole-car mass (Roblox mass units). Mostly changes how cars push each other and players
	CenterOfMassHeight: number, -- height of the heavy ballast, in wheel radii above the ground. Higher = more roll, tippier
	-- engine and brakes
	Drive: string, -- "RWD", "FWD" or "AWD": which tyres push the car
	TopSpeed: number, -- studs/s (km/h ÷ 1.008)
	ReverseSpeed: number, -- studs/s
	Accel: number, -- studs/s² from standstill; fades to 0 at TopSpeed
	ReverseAccel: number, -- studs/s²
	HillAssist: number, -- 0..1: share of a slope's pull the engine also covers going uphill (low gears); 1 = hills feel flat
	Brake: number, -- studs/s² when the pedal points against the motion
	Rolling: number, -- studs/s² slowing a coasting car (engine braking); not applied while on the pedal
	Drag: number, -- extra slowing, times speed²
	Downforce: number, -- extra press-down per (stud/s)² of speed; keeps fast cars planted
	-- tyres
	GripFront: number, -- sideways grip of a front tyre, as a share of the weight on it (1 = 1 g)
	GripRear: number, -- ... rear tyre. Lower than front = the tail steps out more easily
	SlideGrip: number, -- a tyre that is already sliding keeps this share of its grip (higher = easier to catch a slide)
	SlideStart: number, -- studs/s of sideways speed at a tyre before it counts as sliding
	PowerSlide: number, -- full throttle takes this share of grip off a sliding driven rear tyre
	HandbrakeGrip: number, -- rear grip (share of weight) with the handbrake on
	-- steering
	SteerLow: number, -- front wheel angle (radians) at a standstill
	SteerHigh: number, -- ... at SteerFadeSpeed and above (less lock at speed = more stable)
	SteerFadeSpeed: number, -- studs/s
	SteerRate: number, -- how fast the wheels follow the stick (per second). Lower = lazier, heavier steering
	-- suspension
	WheelRadius: number?, -- studs; nil = measured from the model's tyre
	Travel: number, -- suspension travel, in wheel radii (total up + down movement of the wheel)
	RideHeight: number, -- studs; raises (+) or lowers (-) the body over the wheels
	SpringRate: number, -- spring stiffness (the car always rests mid-travel). 1 = soft, 1.3 = sporty; keep it >= 1
	Damping: number, -- damping ratio. ~0.3 floaty, ~0.5 controlled, ~0.7 stiff and firm
	AntiRoll: number, -- 0..1: how much the anti-roll bars hold the body flat in corners
	BodyRoll: number, -- 0..1: how much the body leans from cornering forces (0 = none, 1 = a lot; tall cars can tip past ~0.6)
	RollLimit: number, -- radians of lean past which the car is gently pushed back upright
	AirSettle: number, -- how fast spin dies away in the air (per second), so jumps land on the wheels
}

-- Class presets -----------------------------------------------------------------------------------

local CLASSES: { [string]: Tune } = {
	-- GT3 RS, M4: quickest and fastest, sticky tyres, sharp steering, firm low suspension.
	Performance = {
		Class = "Performance",
		Mass = 600,
		CenterOfMassHeight = 0.8,
		Drive = "RWD",
		TopSpeed = 225,
		ReverseSpeed = 50,
		Accel = 56,
		ReverseAccel = 32,
		HillAssist = 0.9,
		Brake = 120,
		Rolling = 9,
		Drag = 0.00012,
		Downforce = 0.0011,
		GripFront = 1.25,
		GripRear = 1.32,
		SlideGrip = 0.8,
		SlideStart = 10,
		PowerSlide = 0.25,
		HandbrakeGrip = 0.32,
		SteerLow = math.rad(34),
		SteerHigh = math.rad(7),
		SteerFadeSpeed = 150,
		SteerRate = 8,
		Travel = 0.8,
		RideHeight = -0.1,
		SpringRate = 1.2,
		Damping = 0.55,
		AntiRoll = 0.45,
		BodyRoll = 0.12,
		RollLimit = math.rad(12),
		AirSettle = 2.5,
	},
	-- Audi A4, Corvette C8: fast but a step down: less shove, less grip, a bit softer.
	Mid = {
		Class = "Mid",
		Mass = 620,
		CenterOfMassHeight = 0.95,
		Drive = "RWD",
		TopSpeed = 185,
		ReverseSpeed = 45,
		Accel = 44,
		ReverseAccel = 28,
		HillAssist = 0.85,
		Brake = 100,
		Rolling = 9,
		Drag = 0.00016,
		Downforce = 0.0007,
		GripFront = 1.08,
		GripRear = 1.12,
		SlideGrip = 0.76,
		SlideStart = 9,
		PowerSlide = 0.22,
		HandbrakeGrip = 0.32,
		SteerLow = math.rad(33),
		SteerHigh = math.rad(8),
		SteerFadeSpeed = 150,
		SteerRate = 6.5,
		Travel = 0.95,
		RideHeight = 0,
		SpringRate = 1.15,
		Damping = 0.5,
		AntiRoll = 0.45,
		BodyRoll = 0.22,
		RollLimit = math.rad(14),
		AirSettle = 2.5,
	},
	-- Cayenne, G-Wagon: heavy, tall, slower; lean in corners and steer lazily, but stay planted.
	SUV = {
		Class = "SUV",
		Mass = 900,
		CenterOfMassHeight = 1.25,
		Drive = "AWD",
		TopSpeed = 155,
		ReverseSpeed = 40,
		Accel = 30,
		ReverseAccel = 22,
		HillAssist = 0.95,
		Brake = 85,
		Rolling = 11,
		Drag = 0.0002,
		Downforce = 0.0003,
		GripFront = 1.0,
		GripRear = 0.98,
		SlideGrip = 0.78,
		SlideStart = 8,
		PowerSlide = 0.12,
		HandbrakeGrip = 0.4,
		SteerLow = math.rad(32),
		SteerHigh = math.rad(8),
		SteerFadeSpeed = 120,
		SteerRate = 4.2,
		Travel = 1.2,
		RideHeight = 0.45,
		SpringRate = 1.0,
		Damping = 0.45,
		AntiRoll = 0.35,
		BodyRoll = 0.38,
		RollLimit = math.rad(10),
		AirSettle = 3,
	},
	-- Prelude, Corolla, Logan: slowest and least grip, softer and rollier, but forgiving:
	-- front-wheel drive, slides that are easy to catch and no power-oversteer.
	Starter = {
		Class = "Starter",
		Mass = 470,
		CenterOfMassHeight = 1.0,
		Drive = "FWD",
		TopSpeed = 130,
		ReverseSpeed = 38,
		Accel = 26,
		ReverseAccel = 20,
		HillAssist = 0.8,
		Brake = 80,
		Rolling = 10,
		Drag = 0.0002,
		Downforce = 0.0003,
		GripFront = 0.86,
		GripRear = 0.85,
		SlideGrip = 0.82,
		SlideStart = 8,
		PowerSlide = 0,
		HandbrakeGrip = 0.38,
		SteerLow = math.rad(32),
		SteerHigh = math.rad(9),
		SteerFadeSpeed = 110,
		SteerRate = 5.5,
		Travel = 1.05,
		RideHeight = 0.1,
		SpringRate = 1.0,
		Damping = 0.45,
		AntiRoll = 0.3,
		BodyRoll = 0.3,
		RollLimit = math.rad(12),
		AirSettle = 2.5,
	},
}

-- Cars ----------------------------------------------------------------------------------------------
-- Id = the model's name in ServerStorage.Vehicles (or ServerStorage). Only list what differs from the class.

local CARS: { [string]: { [string]: any } } = {
	-- Performance
	GT3RS = { Class = "Performance", Length = 16.3, Mass = 560, TopSpeed = 232, Accel = 60, GripFront = 1.3, GripRear = 1.36, SteerRate = 9, CenterOfMassHeight = 0.75 },
	M4 = { Class = "Performance", Length = 17.1, Mass = 640, TopSpeed = 222, Accel = 55 },
	-- the Meshy coupe that is in the game today (Black Market "Supercar")
	Supercar = { Class = "Performance", Length = 17.1, Mass = 600, TopSpeed = 238, Accel = 58, SlideGrip = 0.74 },

	-- Mid-tier
	AudiA4 = { Class = "Mid", Length = 17.0, Mass = 620, Drive = "AWD", TopSpeed = 178, Accel = 40 },
	CorvetteC8 = { Class = "Mid", Length = 16.5, Mass = 600, TopSpeed = 198, Accel = 48, CenterOfMassHeight = 0.85, RideHeight = -0.05, SpringRate = 1.25 },

	-- SUVs
	Cayenne = { Class = "SUV", Length = 17.6, Mass = 840, TopSpeed = 165, Accel = 33, SteerRate = 4.8, BodyRoll = 0.33 },
	GWagon = { Class = "SUV", Length = 17.4, Mass = 1000, TopSpeed = 148, Accel = 28, SteerRate = 3.8, BodyRoll = 0.42, CenterOfMassHeight = 1.35, RideHeight = 0.6 },

	-- Starter
	Prelude = { Class = "Starter", Length = 15.9, Mass = 480, TopSpeed = 142, Accel = 26, GripFront = 0.9, GripRear = 0.88 },
	Corolla = { Class = "Starter", Length = 15.4, Mass = 460, TopSpeed = 128, Accel = 25 },
	Logan = { Class = "Starter", Length = 15.3, Mass = 450, TopSpeed = 118, Accel = 23, BodyRoll = 0.34, SteerRate = 5 },
}

VehicleTuning.CLASSES = CLASSES
VehicleTuning.CARS = CARS
VehicleTuning.DEFAULT = "Supercar"

local cache: { [string]: Tune } = {}

-- The full tuning for a car Id: class values with the car's overrides on top. nil if the Id is unknown.
function VehicleTuning.Get(id: string): Tune?
	local hit = cache[id]
	if hit then
		return hit
	end
	local car = CARS[id]
	if not car then
		return nil
	end
	local class = CLASSES[car.Class]
	if not class then
		warn("[VehicleTuning] " .. id .. " has unknown class " .. tostring(car.Class))
		return nil
	end
	local t = table.clone(class) :: any
	for k, v in car do
		t[k] = v
	end
	cache[id] = t
	return t :: Tune
end

function VehicleTuning.Ids(): { string }
	local ids = {}
	for id in CARS do
		table.insert(ids, id)
	end
	table.sort(ids)
	return ids
end

return VehicleTuning
