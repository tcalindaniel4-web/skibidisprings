--!strict
-- Props: a small world model for every item that can lie around or be carried, built from parts.
-- The first word of an item's art key picks the shape and the second one its colours, so the model
-- in the room and the picture in the bag tell the same story. The model's pivot is where the hand grips it.

local Registry = require(script.Parent.Registry)

local Props = {}

local P = Enum.Material.SmoothPlastic
local METAL = Enum.Material.Metal
local GLASS = Enum.Material.Glass
local NEON = Enum.Material.Neon
local WOOD = Enum.Material.WoodPlanks
local CLOTH = Enum.Material.Fabric

local TINTS: { [string]: string } = {
	berry = "#d6336c", boost = "#ffd43b", soda = "#3bc9db", cola = "#6b3a2a", moon = "#3b3b98", rose = "#ff8fab",
	forest = "#2b8a3e", crystal = "#a5d8ff", light = "#d0ebff", king = "#9c36b5", velvet = "#862e9c", goose = "#f1f3f5",
	pirate = "#1c7ed6", carton = "#ffa94d", diamond = "#66d9e8", tall = "#ff922b", jaguar = "#f59f00", flask = "#868e96",
	can = "#fa5252", red = "#e03131", green = "#2f9e44", gold = "#fcc419", epic = "#ae3ec9", jar = "#ff922b", strip = "#dee2e6",
	plus = "#4dabf7", capsule = "#ffd43b", tonic = "#38d9a9", glow = "#63e6be", stopper = "#b197fc", sport = "#fab005",
	shield = "#4dabf7", roll = "#f8f0e3", tech = "#2f9ec4", aura = "#a03bff", art = "#c69c6d", tied = "#3a7d44",
	handles = "#495057", lux = "#d4af37", sealed = "#c08457", fragile = "#e8590c", boxes = "#b08968", base = "#ffc928",
}

type Piece = { any } -- shape, size, offset CFrame, colour, material
local function build(name: string, pieces: { Piece }): Model
	local model = Instance.new("Model")
	model.Name = name
	for index, piece in pieces do
		local part = Instance.new("Part")
		part.Name = "Part" .. index
		part.Shape = piece[1]
		part.Size = piece[2]
		part.CFrame = piece[3]
		part.Color = if typeof(piece[4]) == "string" then Color3.fromHex(piece[4]) else piece[4]
		part.Material = piece[5] or P
		part.Transparency = piece[6] or 0
		part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.Parent = model
	end
	model.WorldPivot = CFrame.identity
	return model
end

local BLOCK, BALL, ROD = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder
local function at(x: number, y: number, z: number): CFrame
	return CFrame.new(x, y, z)
end
-- A cylinder that stands upright: its long side is X.
local function up(y: number): CFrame
	return CFrame.new(0, y, 0) * CFrame.Angles(0, 0, math.pi / 2)
end

local SHAPES: { [string]: (Color3, Color3) -> { Piece } } = {
	bottle = function(color, accent)
		return {
			{ ROD, Vector3.new(0.62, 0.36, 0.36), up(-0.06), color, GLASS, 0.15 },
			{ ROD, Vector3.new(0.26, 0.37, 0.37), up(-0.08), "#fff3d6", P },
			{ ROD, Vector3.new(0.2, 0.17, 0.17), up(0.33), color, GLASS, 0.15 },
			{ ROD, Vector3.new(0.08, 0.2, 0.2), up(0.45), accent, METAL },
		}
	end,
	vial = function(color, accent)
		return {
			{ ROD, Vector3.new(0.36, 0.22, 0.22), up(0), color, GLASS, 0.2 },
			{ ROD, Vector3.new(0.1, 0.18, 0.18), up(0.22), accent, METAL },
		}
	end,
	pills = function(color, accent)
		return {
			{ ROD, Vector3.new(0.4, 0.32, 0.32), up(0), color, P },
			{ ROD, Vector3.new(0.2, 0.33, 0.33), up(-0.03), "#ffffff", P },
			{ ROD, Vector3.new(0.12, 0.36, 0.36), up(0.25), accent, P },
		}
	end,
	medkit = function(color)
		return {
			{ BLOCK, Vector3.new(0.95, 0.62, 0.36), at(0, 0, 0), color, P },
			{ BLOCK, Vector3.new(0.34, 0.1, 0.38), at(0, 0.02, 0), "#ffffff", P },
			{ BLOCK, Vector3.new(0.1, 0.34, 0.38), at(0, 0.02, 0), "#ffffff", P },
			{ BLOCK, Vector3.new(0.36, 0.08, 0.1), at(0, 0.36, 0), "#2a2438", METAL },
		}
	end,
	bandage = function(color, accent)
		return {
			{ ROD, Vector3.new(0.34, 0.36, 0.36), up(0), color, CLOTH },
			{ ROD, Vector3.new(0.35, 0.14, 0.14), up(0), accent, P },
		}
	end,
	key = function(color)
		return {
			{ ROD, Vector3.new(0.05, 0.24, 0.24), at(-0.14, 0, 0) * CFrame.Angles(0, 0, math.pi / 2), color, METAL },
			{ BLOCK, Vector3.new(0.36, 0.05, 0.08), at(0.14, 0, 0), color, METAL },
			{ BLOCK, Vector3.new(0.05, 0.05, 0.14), at(0.26, 0, 0.06), color, METAL },
		}
	end,
	cash = function(color)
		return {
			{ BLOCK, Vector3.new(0.62, 0.2, 0.32), at(0, 0, 0), "#69b578", CLOTH },
			{ BLOCK, Vector3.new(0.14, 0.21, 0.33), at(0, 0, 0), color, P },
		}
	end,
	crate = function(color, accent)
		return {
			{ BLOCK, Vector3.new(2.2, 1.6, 1.7), at(0, 0, 0), color, P },
			{ BLOCK, Vector3.new(2.3, 0.18, 1.8), at(0, 0.76, 0), "#1f1b2e", METAL },
			{ BLOCK, Vector3.new(2.3, 0.18, 1.8), at(0, -0.76, 0), "#1f1b2e", METAL },
			{ BLOCK, Vector3.new(0.18, 1.6, 1.78), at(-0.75, 0, 0), "#1f1b2e", METAL },
			{ BLOCK, Vector3.new(0.18, 1.6, 1.78), at(0.75, 0, 0), "#1f1b2e", METAL },
			{ BLOCK, Vector3.new(0.7, 0.5, 0.04), at(0, 0.05, -0.87), accent, NEON },
		}
	end,
	parcel = function(color, accent)
		return {
			{ BLOCK, Vector3.new(1.5, 1, 1.1), at(0, 0, 0), color, P },
			{ BLOCK, Vector3.new(0.24, 1.02, 1.12), at(0, 0, 0), accent, P },
		}
	end,
	pallet = function(color)
		return {
			{ BLOCK, Vector3.new(2.6, 0.25, 2), at(0, -0.8, 0), "#8d6e4a", WOOD },
			{ BLOCK, Vector3.new(1.2, 1.1, 1.8), at(-0.62, -0.1, 0), color, P },
			{ BLOCK, Vector3.new(1.15, 0.9, 1.7), at(0.62, -0.2, 0), "#c9a227", P },
		}
	end,
	bankbag = function(color, accent)
		return {
			{ BALL, Vector3.new(1.35, 1.35, 1.35), at(0, -0.1, 0), color, CLOTH },
			{ ROD, Vector3.new(0.3, 0.5, 0.5), up(0.62), color, CLOTH },
			{ ROD, Vector3.new(0.1, 0.56, 0.56), up(0.56), accent, P },
			{ BLOCK, Vector3.new(0.5, 0.5, 0.05), at(0, -0.1, -0.67), "#ffe066", P },
		}
	end,
	cargosafe = function(color, accent)
		return {
			{ BLOCK, Vector3.new(1.7, 1.6, 1.5), at(0, 0, 0), color, METAL },
			{ BLOCK, Vector3.new(1.45, 1.35, 0.08), at(0, 0, -0.77), "#2a2f3a", METAL },
			{ ROD, Vector3.new(0.1, 0.44, 0.44), at(0, 0.05, -0.85) * CFrame.Angles(0, math.pi / 2, 0), accent, METAL },
		}
	end,
	goldduck = function(color)
		return {
			{ BLOCK, Vector3.new(1.2, 0.3, 1.2), at(0, -0.75, 0), "#3b2a55", P },
			{ BALL, Vector3.new(1.1, 1.1, 1.1), at(0, -0.15, 0.1), color, METAL },
			{ BALL, Vector3.new(0.72, 0.72, 0.72), at(0, 0.55, -0.2), color, METAL },
			{ BLOCK, Vector3.new(0.34, 0.12, 0.3), at(0, 0.5, -0.62), "#ff922b", P },
		}
	end,
	box = function(color, accent)
		return {
			{ BLOCK, Vector3.new(0.6, 0.4, 0.4), at(0, 0, 0), color, P },
			{ BLOCK, Vector3.new(0.61, 0.1, 0.41), at(0, 0.08, 0), accent, P },
		}
	end,
}
SHAPES.ampoule, SHAPES.pen = SHAPES.vial, SHAPES.vial

local BY_CATEGORY: { [string]: string } = { Keys = "key", Snacks = "box", Medical = "pills", Cargo = "crate" }

-- The item's model, standing with its grip at `where`. Also returns half its height.
function Props.Build(id: string): (Model, Vector3)
	local item = Registry.ById[id]
	local words = string.split(item.Art, ";")
	local shape = SHAPES[words[1]] or SHAPES[BY_CATEGORY[item.Category] or "box"]
	local color = Color3.fromHex(TINTS[words[2] or ""] or "#8a7fb0")
	local model = build(item.Name, shape(color, item.Tint))
	local _, size = model:GetBoundingBox()
	return model, size
end

return Props
