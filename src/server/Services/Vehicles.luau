--!strict
-- Vehicles: turns an imported car (FBX from blender/masini/m4_widebody.py) into a tidy, ready model.
--
-- Part names come from the Blender script:
--   Body_<Look>              one MeshPart per material (Body_Paint, Body_Glass, Body_Carbon, ...)
--   <Piece>_<FL|FR|RL|RR>    wheel pieces: Tyre, Rim, RimRing, Disc (spin with the wheel), Caliper (does not)
--   Collision_*              invisible boxes the car collides with
--
-- Prepare(model) groups them into  Body (Model) / Wheels (Model > FL, FR, RL, RR) / Collision (Folder),
-- gives every part its colour and material, makes only the Collision boxes collide, and puts each wheel's
-- pivot at the wheel centre with its X axis along the axle (spin = rotate about the pivot's X axis,
-- steer = rotate the front wheel models about the car's up axis). Safe to run more than once.

local Vehicles = {}

export type Look = {
	Color: Color3,
	Material: Enum.Material,
	Reflectance: number?,
}

Vehicles.LOOKS = {
	Paint = { Color = Color3.fromHex("8E4FC9"), Material = Enum.Material.SmoothPlastic, Reflectance = 0.08 },
	Under = { Color = Color3.fromHex("101113"), Material = Enum.Material.SmoothPlastic },
	Trim = { Color = Color3.fromHex("17181A"), Material = Enum.Material.SmoothPlastic },
	Glass = { Color = Color3.fromHex("0D1117"), Material = Enum.Material.Glass, Reflectance = 0.25 },
	Grille = { Color = Color3.fromHex("0B0B0C"), Material = Enum.Material.SmoothPlastic },
	LightHousing = { Color = Color3.fromHex("121416"), Material = Enum.Material.Metal },
	LED = { Color = Color3.fromRGB(235, 245, 255), Material = Enum.Material.Neon },
	TailRed = { Color = Color3.fromRGB(205, 22, 18), Material = Enum.Material.Neon },
	Carbon = { Color = Color3.fromHex("1A1B1E"), Material = Enum.Material.SmoothPlastic },
	Chrome = { Color = Color3.fromHex("C0C3C8"), Material = Enum.Material.Metal, Reflectance = 0.3 },
	Disc = { Color = Color3.fromHex("4A4C50"), Material = Enum.Material.Metal },
	Tyre = { Color = Color3.fromHex("16181B"), Material = Enum.Material.SmoothPlastic },
	Rim = { Color = Color3.fromHex("1F2126"), Material = Enum.Material.Metal },
	Bronze = { Color = Color3.fromHex("3D382B"), Material = Enum.Material.Metal },
	Caliper = { Color = Color3.fromHex("C89B32"), Material = Enum.Material.SmoothPlastic },
} :: { [string]: Look }

-- wheel piece -> look
local WHEEL_PIECES = { Tyre = "Tyre", Rim = "Rim", RimRing = "Bronze", Disc = "Disc", Caliper = "Caliper" }
local WHEELS = { "FL", "FR", "RL", "RR" }

-- What a part is, from its name: ("body", look) / ("wheel", look, wheel) / ("collision") / nil.
function Vehicles.Classify(name: string): (string?, string?, string?)
	if string.sub(name, 1, 10) == "Collision_" then
		return "collision", nil, nil
	end
	local look = string.match(name, "^Body_(%w+)$")
	if look and Vehicles.LOOKS[look] then
		return "body", look, nil
	end
	local piece, wheel = string.match(name, "^(%w+)_([FR][LR])$")
	if piece and WHEEL_PIECES[piece] then
		return "wheel", WHEEL_PIECES[piece], wheel
	end
	return nil, nil, nil
end

local function child(parent: Instance, name: string, className: string): Instance
	local found = parent:FindFirstChild(name)
	if found and found.ClassName == className then
		return found
	end
	local made = Instance.new(className)
	made.Name = name
	made.Parent = parent
	return made
end

-- Wheel pivot: the tyre's centre, X along the axle (the tyre's thinnest size axis).
local function wheelPivot(tyre: BasePart): CFrame
	local s, cf = tyre.Size, tyre.CFrame
	local axle = cf.RightVector
	if s.Y <= s.X and s.Y <= s.Z then
		axle = cf.UpVector
	elseif s.Z <= s.X and s.Z <= s.Y then
		axle = cf.LookVector
	end
	local up = Vector3.yAxis
	if math.abs(axle:Dot(up)) > 0.9 then
		up = Vector3.zAxis
	end
	return CFrame.fromMatrix(cf.Position, axle, up)
end

function Vehicles.Prepare(model: Model): Model
	local body = child(model, "Body", "Model") :: Model
	local wheels = child(model, "Wheels", "Model") :: Model
	local collision = child(model, "Collision", "Folder")
	local counts = { body = 0, wheel = 0, collision = 0, unknown = 0 }

	for _, d in model:GetDescendants() do
		if not d:IsA("BasePart") then
			continue
		end
		local kind, look, wheel = Vehicles.Classify(d.Name)
		d.Anchored = true
		if kind == "collision" then
			d.Transparency = 1
			d.CanCollide, d.CanQuery, d.CanTouch = true, true, true
			d.CastShadow = false
			d.Parent = collision
			counts.collision += 1
			continue
		end
		d.CanCollide, d.CanQuery, d.CanTouch = false, false, false
		if kind == nil then
			counts.unknown += 1
			continue
		end
		local l = Vehicles.LOOKS[look :: string]
		d.Color = l.Color
		d.Material = l.Material
		d.Reflectance = l.Reflectance or 0
		if kind == "body" then
			d.Parent = body
			counts.body += 1
		else
			d.Parent = child(wheels, wheel :: string, "Model")
			counts.wheel += 1
		end
	end

	-- drop the empty folders/models the importer made for Blender's empties
	for _, d in model:GetChildren() do
		if d ~= body and d ~= wheels and d ~= collision and (d:IsA("Model") or d:IsA("Folder")) and #d:GetDescendants() == 0 then
			d:Destroy()
		end
	end
	for _, w in WHEELS do
		local wm = wheels:FindFirstChild(w)
		local tyre = wm and wm:FindFirstChild("Tyre_" .. w)
		if wm and tyre and tyre:IsA("BasePart") then
			(wm :: Model).WorldPivot = wheelPivot(tyre)
		end
	end
	local lower = collision:FindFirstChild("Collision_Lower")
	if lower and lower:IsA("BasePart") then
		model.PrimaryPart = lower
	end
	model:SetAttribute("Vehicle", model.Name)
	local _, size = model:GetBoundingBox()
	print(string.format("VEHICLE %s body %d, wheel pieces %d, collision %d, unknown %d, size %.1f x %.1f x %.1f studs",
		model.Name, counts.body, counts.wheel, counts.collision, counts.unknown, size.X, size.Y, size.Z))
	return model
end

return Vehicles
