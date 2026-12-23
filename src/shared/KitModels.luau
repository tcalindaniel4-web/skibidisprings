--!strict
-- KitModels: builds the model of every plot kit from plain parts. The server uses it for real buildings,
-- the client for the preview. Local axes: x to the right, y up, front of the kit = -z, origin = centre of
-- the footprint on the ground.

local Kits = require(script.Parent.Kits)

local KitModels = {}

local CELL = 4
local C = {
	ink = "1E1A2B", panel = "2E2940", dark = "3B3552", steel = "8E93A8", steelDark = "5D6178", light = "ECE9F7", wood = "B5763F",
	woodDark = "7D4B2B", cream = "F5E3BF", red = "E2394F", cyan = "3ED7F0", magenta = "E85BFF", gold = "FFC83D", green = "5BE08A",
	leaf = "4DB45C", soil = "5B3B29", glass = "9FE6FF", concrete = "BDBAC8", tile = "D9774F", sand = "EBC98B", blue = "4C7DF0",
	purple = "8B5CF6", orange = "FF8A3D", pink = "FF8FC2", rubber = "2A2833", cash = "7BD389",
}
-- wall and fabric colours a player can choose (index 1..12)
KitModels.Colors = { "ECE9F7", "F5E3BF", "FFB59E", "FF8FC2", "C9A3FF", "8FB7FF", "8DE8E0", "A6E89A", "FFE07A", "E2394F", "4C7DF0", "3B3552" }

local M = Enum.Material
type Ctx = any

local function part(ctx: Ctx, class: string, size: Vector3, frame: CFrame, color: string, material: Enum.Material?): any
	local made: any = Instance.new(class)
	made.Size = Vector3.new(math.max(size.X, 0.05), math.max(size.Y, 0.05), math.max(size.Z, 0.05))
	made.CFrame = frame
	made.Color = Color3.fromHex(color)
	made.Material = material or M.SmoothPlastic
	made.TopSurface = Enum.SurfaceType.Smooth
	made.BottomSurface = Enum.SurfaceType.Smooth
	made.Anchored = true
	if material == M.Neon then
		made.CastShadow = false
		made.CanCollide = false
	end
	made.Parent = ctx.Model
	return made
end

-- box: bottom centre at x, y, z
local function box(ctx: Ctx, x: number, y: number, z: number, sx: number, sy: number, sz: number, color: string, material: Enum.Material?, turn: number?): any
	return part(ctx, "Part", Vector3.new(sx, sy, sz), CFrame.new(x, y + sy / 2, z) * CFrame.Angles(0, math.rad(turn or 0), 0), color, material)
end
local function glass(ctx: Ctx, x: number, y: number, z: number, sx: number, sy: number, sz: number, color: string?): any
	local made = box(ctx, x, y, z, sx, sy, sz, color or C.glass, M.Glass)
	made.Transparency = 0.45
	return made
end
local function neon(ctx: Ctx, x: number, y: number, z: number, sx: number, sy: number, sz: number, color: string): any
	return box(ctx, x, y, z, sx, sy, sz, color, M.Neon)
end
local function tube(ctx: Ctx, x: number, y: number, z: number, wide: number, tall: number, color: string, material: Enum.Material?): any
	local made = part(ctx, "Part", Vector3.new(tall, wide, wide), CFrame.new(x, y + tall / 2, z) * CFrame.Angles(0, 0, math.pi / 2), color, material)
	made.Shape = Enum.PartType.Cylinder
	return made
end
-- lying cylinder along x (turn 0) or z (turn 90)
local function roll(ctx: Ctx, x: number, y: number, z: number, wide: number, long: number, color: string, turn: number?, material: Enum.Material?): any
	local made = part(ctx, "Part", Vector3.new(long, wide, wide), CFrame.new(x, y + wide / 2, z) * CFrame.Angles(0, math.rad(turn or 0), 0), color, material)
	made.Shape = Enum.PartType.Cylinder
	return made
end
local function ball(ctx: Ctx, x: number, y: number, z: number, wide: number, color: string, material: Enum.Material?): any
	local made = part(ctx, "Part", Vector3.new(wide, wide, wide), CFrame.new(x, y + wide / 2, z), color, material)
	made.Shape = Enum.PartType.Ball
	return made
end
local function slab(ctx: Ctx, size: Vector3, frame: CFrame, color: string, material: Enum.Material?): any
	return part(ctx, "Part", size, frame, color, material)
end

-- Pitched roof with the ridge along z; gables in the wall colour.
local function gable(ctx: Ctx, x: number, y: number, z: number, w: number, d: number, rise: number, color: string, wall: string, over: number?)
	local o = over or 0.8
	local half = w / 2
	local long = math.sqrt(half * half + rise * rise) * (half + o) / half
	local angle = math.atan2(rise, half)
	for _, side in { -1, 1 } do
		local mid = (half + o) / 2
		slab(ctx, Vector3.new(long, 0.5, d + o * 2), CFrame.new(x + side * mid, y + rise - mid * rise / half + 0.25, z) * CFrame.Angles(0, 0, -side * angle), color, M.Slate)
	end
	for _, front in { -1, 1 } do
		for _, side in { -1, 1 } do
			part(ctx, "WedgePart", Vector3.new(0.6, rise, half), CFrame.new(x + side * half / 2, y + rise / 2, z + front * (d / 2 - 0.3)) * CFrame.Angles(0, -side * math.pi / 2, 0), wall)
		end
	end
	box(ctx, x, y + rise + 0.2, z, 0.8, 0.4, d + o * 2, C.woodDark)
end

-- Four corner wedges: a pointed roof.
local function spire(ctx: Ctx, x: number, y: number, z: number, wide: number, tall: number, color: string)
	for turn = 0, 3 do
		local frame = CFrame.new(x, y + tall / 2, z) * CFrame.Angles(0, turn * math.pi / 2, 0) * CFrame.new(wide / 4, 0, wide / 4)
		part(ctx, "CornerWedgePart", Vector3.new(wide / 2, tall, wide / 2), frame * CFrame.Angles(0, math.pi / 2, 0), color, M.Slate)
	end
end

-- Hollow room with an open doorway in front and windows in the other walls.
local function room(ctx: Ctx, x: number, y: number, z: number, w: number, d: number, h: number, wall: string, options: any?)
	local o = options or {}
	local t = 0.6
	local doorW, doorH = o.Door or 5, math.min(7.4, h - 0.8)
	local doorX = o.DoorX or 0
	local front = z - d / 2 + t / 2
	if doorW > 0 then
		local left = doorX - doorW / 2 + w / 2
		local right = w - left - doorW
		if left > 0.1 then
			box(ctx, x - w / 2 + left / 2, y, front, left, h, t, wall)
		end
		if right > 0.1 then
			box(ctx, x + w / 2 - right / 2, y, front, right, h, t, wall)
		end
		box(ctx, x + doorX, y + doorH, front, doorW, h - doorH, t, wall)
		local trim = o.Trim or C.woodDark
		box(ctx, x + doorX - doorW / 2 + 0.2, y, front - 0.1, 0.4, doorH, t + 0.3, trim)
		box(ctx, x + doorX + doorW / 2 - 0.2, y, front - 0.1, 0.4, doorH, t + 0.3, trim)
		box(ctx, x + doorX, y + doorH - 0.4, front - 0.1, doorW, 0.4, t + 0.3, trim)
	else
		box(ctx, x, y, front, w, h, t, wall)
	end
	-- side and back walls: sill, posts, head and the pane
	local sill, head = o.Sill or 3, o.Head or math.min(h - 1, 6.6)
	local function pierced(cx: number, cz: number, long: number, turn: number)
		local gap = math.min(long - 3, o.Window or 5)
		if gap < 2 then
			box(ctx, cx, y, cz, long, h, t, wall, nil, turn)
			return
		end
		local side = (long - gap) / 2
		local frame = CFrame.new(cx, y, cz) * CFrame.Angles(0, math.rad(turn), 0)
		slab(ctx, Vector3.new(long, sill, t), frame * CFrame.new(0, sill / 2, 0), wall)
		slab(ctx, Vector3.new(long, h - head, t), frame * CFrame.new(0, (h + head) / 2, 0), wall)
		for _, s in { -1, 1 } do
			slab(ctx, Vector3.new(side, head - sill, t), frame * CFrame.new(s * (long - side) / 2, (head + sill) / 2, 0), wall)
		end
		slab(ctx, Vector3.new(gap, head - sill, 0.2), frame * CFrame.new(0, (head + sill) / 2, 0), C.glass, M.Glass).Transparency = 0.45
		slab(ctx, Vector3.new(gap + 0.6, 0.35, t + 0.4), frame * CFrame.new(0, sill - 0.1, 0), o.Trim or C.woodDark)
	end
	pierced(x - w / 2 + t / 2, z, d - t * 2, 90)
	pierced(x + w / 2 - t / 2, z, d - t * 2, 90)
	pierced(x, z + d / 2 - t / 2, w, 0)
end

local function crate(ctx: Ctx, x: number, y: number, z: number, s: number, color: string?)
	box(ctx, x, y, z, s, s, s, color or C.wood, M.WoodPlanks)
	box(ctx, x, y + s * 0.42, z, s + 0.08, s * 0.16, s + 0.08, C.woodDark, M.WoodPlanks)
end

local function face(ctx: Ctx, x: number, y: number, z: number, s: number)
	ball(ctx, x - s * 0.28, y, z, s * 0.3, C.light)
	ball(ctx, x + s * 0.28, y, z, s * 0.3, C.light)
	ball(ctx, x - s * 0.26, y + s * 0.05, z - s * 0.1, s * 0.16, C.ink)
	ball(ctx, x + s * 0.26, y + s * 0.05, z - s * 0.1, s * 0.16, C.ink)
end

local draw: { [string]: (Ctx, number, number, number, any) -> () } = {}

-- ------------------------------------------------------------------ houses
function draw.house(ctx: Ctx, w: number, d: number, stage: number, kit: any)
	local wall = ctx.Color or nil
	if stage == 0 then
		local fabric = wall or C.orange
		box(ctx, 0, 0, 0.6, 9, 0.2, 8, C.woodDark, M.WoodPlanks)
		for _, side in { -1, 1 } do
			slab(ctx, Vector3.new(7.4, 0.25, 7.6), CFrame.new(side * 2.05, 3.05, 0.8) * CFrame.Angles(0, 0, -side * math.rad(56)), fabric, M.Fabric)
		end
		part(ctx, "WedgePart", Vector3.new(0.2, 5.8, 4), CFrame.new(-2, 3, 4.4) * CFrame.Angles(0, math.pi / 2, 0), C.cream, M.Fabric)
		part(ctx, "WedgePart", Vector3.new(0.2, 5.8, 4), CFrame.new(2, 3, 4.4) * CFrame.Angles(0, -math.pi / 2, 0), C.cream, M.Fabric)
		box(ctx, 0, 0.2, 1.4, 3, 0.5, 5.4, C.blue, M.Fabric)
		box(ctx, 0, 0.6, 3.4, 2.4, 0.5, 1.2, C.light, M.Fabric)
		tube(ctx, 4.4, 0, -3.6, 0.25, 3.4, C.woodDark)
		neon(ctx, 4.4, 2.4, -3.6, 0.8, 0.9, 0.8, C.gold)
	elseif stage == 1 then
		local body = wall or C.light
		box(ctx, 0, 1.3, 0.4, 18, 1, 9, C.steelDark)
		for _, x in { -5.6, -3.4 } do
			roll(ctx, x, 0.1, -3.9, 2, 0.8, C.rubber, 90)
			roll(ctx, x, 0.1, 4.6, 2, 0.8, C.rubber, 90)
		end
		room(ctx, 0, 2.3, 0.4, 18, 9, 7.4, body, { DoorX = 4.6, Door = 4.2, Window = 7, Trim = C.magenta })
		box(ctx, 0, 2, 0.4, 17.6, 0.35, 8.6, C.wood, M.WoodPlanks)
		box(ctx, 0, 9.7, 0.4, 18.6, 0.6, 9.6, C.cream)
		box(ctx, 0, 10.3, 0.4, 14, 0.4, 7, C.light)
		box(ctx, -3.4, 5, -4.2, 6.4, 0.5, 0.3, C.red)
		glass(ctx, -4, 5.6, -4.2, 5, 2.6, 0.3)
		box(ctx, -4, 5.3, -4.4, 5.6, 0.35, 0.5, C.magenta)
		for index = 0, 5 do
			slab(ctx, Vector3.new(1.4, 0.15, 2.4), CFrame.new(-7.5 + index * 1.4, 9, -5) * CFrame.Angles(math.rad(-22), 0, 0), if index % 2 == 0 then C.red else C.light, M.Fabric)
		end
		box(ctx, 4.6, 0, -5.2, 4.2, 1.1, 1.4, C.woodDark, M.WoodPlanks)
		neon(ctx, 7.6, 7.4, -4.2, 0.5, 0.8, 0.4, C.gold)
		box(ctx, -6.4, 2.35, 2.4, 4, 1.6, 4, C.blue, M.Fabric)
		box(ctx, -6.4, 3.9, 3.8, 3.4, 0.6, 1.1, C.light, M.Fabric)
	elseif stage == 2 then
		local body = wall or C.cream
		box(ctx, 0, 0, 0.8, 19, 0.8, 13.6, C.concrete, M.Concrete)
		box(ctx, 0, 0.8, 1, 18, 0.2, 12.4, C.wood, M.WoodPlanks)
		room(ctx, 0, 0.8, 1, 18, 12.4, 8.4, body, { Window = 6 })
		gable(ctx, 0, 9.2, 1, 18, 12.4, 4.4, C.red, body)
		box(ctx, 0, 0, -6.4, 9, 0.8, 2.4, C.wood, M.WoodPlanks)
		for _, x in { -4, 4 } do
			box(ctx, x, 0.8, -7, 0.6, 7.4, 0.6, C.light)
		end
		slab(ctx, Vector3.new(9.6, 0.4, 3.2), CFrame.new(0, 8.4, -6.6) * CFrame.Angles(math.rad(-10), 0, 0), C.red, M.Slate)
		box(ctx, 5.6, 11, 4, 1.8, 4.4, 1.8, C.tile, M.Brick)
		for _, x in { -6, 6 } do
			glass(ctx, x, 3.8, -5.3, 3, 3, 0.4)
			box(ctx, x, 3.4, -5.4, 3.6, 0.4, 0.7, C.woodDark)
			box(ctx, x, 3, -5.7, 3.4, 0.6, 0.8, C.leaf, M.Grass)
		end
		box(ctx, -5.6, 1, 4.6, 5, 1.6, 5, C.purple, M.Fabric)
		box(ctx, 5.6, 1, 5.4, 4.6, 3, 2, C.woodDark, M.WoodPlanks)
	elseif stage == 3 then
		local body = wall or C.light
		box(ctx, 0, 0, 0.6, 23.4, 0.6, 18, C.concrete, M.Concrete)
		room(ctx, -3, 0.6, 1.4, 17, 16, 9, body, { Window = 9, Sill = 1.6, Head = 8, Trim = C.ink, DoorX = 4 })
		box(ctx, -3, 9.6, 1.4, 18, 0.7, 17, C.ink)
		room(ctx, 7.6, 0.6, 3, 7.6, 12.6, 9, C.panel, { Door = 0, Window = 4, Trim = C.ink })
		room(ctx, 3.4, 10.3, 2.6, 15.6, 12, 6.8, body, { Door = 0, Window = 8, Sill = 1, Head = 6, Trim = C.ink })
		box(ctx, 3.4, 17.1, 2.6, 16.6, 0.7, 13, C.ink)
		glass(ctx, 3.4, 11.4, -3.5, 9, 4.6, 0.4)
		for index = 0, 4 do
			box(ctx, -11 + index * 0.9, 0.6, -6.8, 0.3, 9, 0.6, C.wood, M.WoodPlanks)
		end
		glass(ctx, -8.6, 1.6, -6.8, 3.6, 6, 0.3)
		neon(ctx, -3, 9.3, -7.1, 17, 0.2, 0.2, C.cyan)
		neon(ctx, 3.4, 16.8, -3.5, 15.6, 0.2, 0.2, C.magenta)
		box(ctx, 1, 0, -8.2, 7, 0.4, 2.8, C.concrete, M.Concrete)
		box(ctx, 8.4, 0, -7, 5, 1.6, 3, C.ink)
		ball(ctx, 7.4, 1.2, -7, 2.4, C.leaf, M.Grass)
		ball(ctx, 9.6, 1.2, -7, 2, C.leaf, M.Grass)
	elseif stage == 4 then
		local body = wall or C.cream
		box(ctx, 0, 0, 0.6, 31.4, 0.8, 22.4, C.concrete, M.Marble)
		room(ctx, 0, 0.8, 2.6, 28, 17, 10, body, { Door = 6, Window = 8, Trim = C.gold })
		box(ctx, 0, 10.8, 1.6, 30, 0.8, 20, C.light, M.Marble)
		room(ctx, 0, 11.6, 4, 24, 14, 9, body, { Door = 6, Window = 8, Trim = C.gold })
		for index = -3, 3 do
			if index ~= 0 then
				tube(ctx, index * 4.2, 0.8, -7.6, 1.2, 10, C.light, M.Marble)
			end
		end
		for index = -7, 7 do
			box(ctx, index * 2, 11.6, -7.9, 0.35, 2.2, 0.35, C.light)
		end
		box(ctx, 0, 13.8, -7.9, 29, 0.4, 0.6, C.gold)
		for _, layer in { { 26, 16, 0 }, { 20, 11, 1.4 }, { 13, 6, 2.8 } } do
			box(ctx, 0, 20.6 + layer[3], 4, layer[1], 1.4, layer[2], C.tile, M.Slate)
		end
		box(ctx, 0, 0, -10.6, 9, 0.5, 2.6, C.light, M.Marble)
		for _, x in { -13, 13 } do
			box(ctx, x, 0.8, -9.4, 2.6, 1.6, 2.6, C.light, M.Marble)
			tube(ctx, x, 2.4, -9.4, 0.6, 3.4, C.woodDark)
			ball(ctx, x, 5, -9.4, 3.4, C.leaf, M.Grass)
		end
		neon(ctx, 0, 10.4, -8.5, 29, 0.25, 0.25, C.gold)
	else
		-- Suncrest Castle
		local body = wall or C.sand
		box(ctx, 0, 0, 0, 47, 1, 35, C.concrete, M.Cobblestone)
		for _, side in { -1, 1 } do
			box(ctx, side * 20.6, 1, 2, 1.6, 13, 22, body, M.Sandstone)
			for index = 0, 5 do
				box(ctx, side * 20.6, 14, -8 + index * 4, 1.8, 1.6, 2, body, M.Sandstone)
			end
			box(ctx, side * 12, 1, -14.4, 15, 13, 1.6, body, M.Sandstone)
			for index = 0, 3 do
				box(ctx, side * (6.5 + index * 4), 14, -14.4, 2, 1.6, 1.8, body, M.Sandstone)
			end
		end
		for _, spot in { { -20.4, -14 }, { 20.4, -14 }, { -20.4, 14 }, { 20.4, 14 } } do
			tube(ctx, spot[1], 1, spot[2], 7, 20, body, M.Sandstone)
			tube(ctx, spot[1], 21, spot[2], 8.2, 1.4, C.tile, M.Sandstone)
			spire(ctx, spot[1], 22.4, spot[2], 8, 8, C.red)
			box(ctx, spot[1], 30, spot[2], 0.2, 4, 0.2, C.ink)
			box(ctx, spot[1] + 1.4, 32.2, spot[2], 2.6, 1.6, 0.15, C.gold, M.Fabric)
		end
		-- great hall with the sun window
		room(ctx, 0, 1, 9, 32, 15, 17, body, { Door = 7, Window = 9, Sill = 5, Head = 13, Trim = C.gold })
		gable(ctx, 0, 18, 9, 32, 15, 8, C.red, body, 0.6)
		roll(ctx, 0, 18.4, 1.1, 5, 0.5, C.gold, 90, M.Neon)
		for index = 0, 7 do
			local angle = index * math.pi / 4
			slab(ctx, Vector3.new(0.6, 1.8, 0.4), CFrame.new(math.sin(angle) * 3.7, 20.9 + math.cos(angle) * 3.7, 1.1) * CFrame.Angles(0, 0, -angle), C.gold, M.Neon)
		end
		tube(ctx, 0, 24, 13, 8, 12, body, M.Sandstone)
		tube(ctx, 0, 36, 13, 9.4, 1.4, C.tile, M.Sandstone)
		spire(ctx, 0, 37.4, 13, 9, 7, C.gold)
		-- gate house and courtyard
		for _, side in { -1, 1 } do
			box(ctx, side * 5, 1, -14.6, 2.6, 17, 3.4, C.tile, M.Sandstone)
		end
		box(ctx, 0, 11, -14.6, 8, 7, 3, body, M.Sandstone)
		neon(ctx, 0, 13, -16.2, 5, 2.6, 0.2, C.gold)
		tube(ctx, 0, 1, -5.5, 9, 1.2, C.light, M.Marble)
		tube(ctx, 0, 1.6, -5.5, 8, 0.8, C.cyan, M.Glass)
		tube(ctx, 0, 2.2, -5.5, 1.4, 3.4, C.light, M.Marble)
		tube(ctx, 0, 5.4, -5.5, 4, 0.6, C.light, M.Marble)
		for index = -3, 3 do
			tube(ctx, index * 5, 1, 0.6, 1, 8, C.light, M.Marble)
		end
		box(ctx, 0, 9, 0.6, 33, 1, 2.4, C.tile, M.Sandstone)
	end
end

-- ------------------------------------------------------------------ storage
function draw.storage(ctx: Ctx, w: number, d: number, stage: number)
	if stage == 0 then
		box(ctx, 0, 0, 0.2, 7, 3, 3, C.wood, M.WoodPlanks)
		for _, x in { -3, 0, 3 } do
			box(ctx, x, 0, 0.2, 0.5, 3.2, 3.2, C.steelDark, M.Metal)
		end
		slab(ctx, Vector3.new(7, 0.5, 3.1), CFrame.new(0, 4, 1.5) * CFrame.Angles(math.rad(62), 0, 0), C.woodDark, M.WoodPlanks)
		crate(ctx, -1.8, 2.4, 0.2, 1.4)
		box(ctx, 1.4, 2.6, 0.2, 2, 1, 1.4, C.cyan)
		neon(ctx, 0, 1.2, -1.4, 0.8, 0.8, 0.2, C.gold)
	elseif stage < 6 then
		local wide = w - 1
		local deep = math.min(d - 0.8, 5)
		local tall = ({ 6.6, 7, 8, 12, 10.6 })[math.ceil(stage)] or 8
		local metal = stage >= 3
		local frame = if metal then (if stage == 5 then C.dark else C.blue) else C.woodDark
		local board = if metal then C.orange else C.wood
		for _, x in { -wide / 2, wide / 2 } do
			for _, z in { -deep / 2, deep / 2 } do
				box(ctx, x, 0, z, 0.4, tall, 0.4, frame, if metal then M.Metal else M.WoodPlanks)
			end
		end
		local shelves = if tall > 9 then 4 else 3
		local step = (tall - 0.6) / shelves
		local colors = { C.cyan, C.red, C.wood, C.gold, C.purple, C.green }
		for level = 0, shelves - 1 do
			box(ctx, 0, 0.5 + level * step, 0, wide, 0.3, deep, board, if metal then M.Metal else M.WoodPlanks)
			local count = math.floor(wide / 2.6)
			for index = 1, count do
				local s = math.min(step - 0.8, 1.7) * (0.8 + 0.2 * ((index + level) % 2))
				crate(ctx, -wide / 2 + (index - 0.5) * wide / count, 0.8 + level * step, 0, s, colors[(index * 2 + level + stage) % 6 // 1 + 1])
			end
		end
		if stage == 5 then
			for index = 0, 8 do
				box(ctx, -wide / 2 + index * wide / 8, 0.5, -deep / 2 - 0.2, 0.18, tall - 0.6, 0.18, C.steel, M.Metal)
			end
			box(ctx, 0, tall * 0.45, -deep / 2 - 0.4, 1.6, 1.6, 0.5, C.gold, M.Metal)
		end
		box(ctx, 0, tall, 0, wide + 0.6, 0.35, deep + 0.4, frame)
	else
		box(ctx, 0, 0, 0, w - 0.6, 0.6, d - 0.8, C.concrete, M.Concrete)
		room(ctx, 0, 0.6, 0, w - 1, d - 1.2, 13, C.dark, { Door = 9, Window = 6, Sill = 8, Head = 11, Trim = C.gold })
		for index = -4, 4 do
			if math.abs(index) > 1 then
				box(ctx, index * 3, 0.6, -d / 2 + 0.5, 0.3, 13, 0.3, C.steelDark, M.Metal)
			end
		end
		gable(ctx, 0, 13.6, 0, w - 1, d - 1.2, 3.4, C.steelDark, C.dark, 0.4)
		box(ctx, 0, 9.4, -d / 2 + 0.2, 10, 2, 0.4, C.gold)
		for index = 0, 6 do
			box(ctx, -9 + index * 3, 0.6, 3, 0.25, 8, 0.25, C.steel, M.Metal)
		end
		crate(ctx, -8, 0.6, 6, 3.4, C.orange)
		crate(ctx, -4, 0.6, 6, 3, C.cyan)
		crate(ctx, 6, 0.6, 6, 3.8)
		neon(ctx, 0, 13.2, -d / 2 + 0.3, w - 2, 0.25, 0.25, C.cyan)
	end
end
function draw.safe(ctx: Ctx, w: number, _d: number, stage: number)
	local wide, tall = ({ 3, 3.4, 5.4 })[stage], ({ 3.4, 4.6, 5.4 })[stage]
	local body = ({ C.steelDark, C.dark, C.ink })[stage]
	box(ctx, 0, 0.3, 0, wide, tall, 3.1, body, M.Metal)
	for _, x in { -wide / 2 + 0.4, wide / 2 - 0.4 } do
		box(ctx, x, 0, 0, 0.5, 0.3, 2.6, C.rubber)
	end
	box(ctx, 0, 0.7, -1.6, wide - 0.8, tall - 0.8, 0.25, C.steel, M.Metal)
	roll(ctx, -wide * 0.14, tall * 0.42, -1.85, 1.1, 0.4, C.gold, 90, M.Metal)
	box(ctx, wide * 0.24, tall * 0.45, -1.8, 0.7, 1, 0.25, C.ink)
	neon(ctx, wide * 0.24, tall * 0.62, -1.95, 0.5, 0.25, 0.1, C.green)
	if stage == 3 then
		box(ctx, 0, 5.7, 0, wide + 0.2, 0.3, 3.2, C.gold, M.Metal)
	end
end
function draw.cabinet(ctx: Ctx, _w: number, _d: number, stage: number)
	local wide, tall = ({ 3, 5, 6.6 })[stage], ({ 5.6, 6.6, 7.4 })[stage]
	box(ctx, 0, 0, 0.3, wide, tall, 2.4, C.dark, M.Metal)
	for index = 1, stage do
		local x = -wide / 2 + (index - 0.5) * wide / stage
		glass(ctx, x, 1, -0.95, wide / stage - 0.5, tall - 1.8, 0.2)
		box(ctx, x, 1.6, -0.5, 0.5, tall - 3, 0.4, C.steel, M.Metal)
		box(ctx, x + 0.3, tall * 0.55, -0.5, 0.9, 0.5, 0.4, C.orange)
	end
	neon(ctx, 0, tall - 0.5, -1, wide - 0.6, 0.2, 0.2, ({ C.green, C.cyan, C.gold })[stage])
	box(ctx, 0, 0.3, -1, wide - 0.4, 0.4, 0.3, C.red)
end
function draw.cold(ctx: Ctx, _w: number, _d: number, stage: number)
	local wide, tall = ({ 3.2, 5.2, 6.8 })[stage], ({ 5.6, 6.6, 7.6 })[stage]
	box(ctx, 0, 0, 0.2, wide, tall, 2.8, C.light)
	glass(ctx, 0, 1, -1.3, wide - 0.7, tall - 2.2, 0.2, C.cyan)
	for level = 0, 1 + stage // 2 do
		box(ctx, 0, 1.2 + level * 1.6, -0.9, wide - 0.8, 0.12, 0.9, C.steel, M.Metal)
		for index = 1, stage + 1 do
			tube(ctx, -wide / 2 + index * wide / (stage + 2), 1.3 + level * 1.6, -1, 0.6, 0.9, ({ C.green, C.magenta, C.gold })[(index + level) % 3 + 1], M.Neon)
		end
	end
	box(ctx, 0, tall - 0.9, -1.35, wide - 0.6, 0.6, 0.15, C.blue)
	neon(ctx, 0, tall - 0.75, -1.45, wide * 0.4, 0.25, 0.1, C.cyan)
end

-- ------------------------------------------------------------------ farm
function draw.farm(ctx: Ctx, w: number, d: number, stage: number)
	if stage == 1 then
		box(ctx, 0, 0, 0, 7, 1.7, 3, C.wood, M.WoodPlanks)
		box(ctx, 0, 1.5, 0, 6.4, 0.4, 2.4, C.soil, M.Ground)
	elseif stage == 2 then
		for _, x in { -3, 3 } do
			for _, z in { -2.6, 2.6 } do
				box(ctx, x, 0, z, 0.4, 2, 0.4, C.steelDark, M.Metal)
			end
		end
		box(ctx, 0, 1.6, 0, 7, 0.9, 6.2, C.green)
		box(ctx, 0, 2.3, 0, 6.4, 0.4, 5.6, C.soil, M.Ground)
		for _, x in { -3.3, 3.3 } do
			box(ctx, x, 2.5, 0, 0.25, 3.8, 0.25, C.steel, M.Metal)
		end
		box(ctx, 0, 6.2, 0, 6.9, 0.3, 1.2, C.steelDark, M.Metal)
		neon(ctx, 0, 6, 0, 6, 0.2, 0.7, C.magenta)
	elseif stage == 3 then
		box(ctx, 0, 0, 0, 11, 0.4, 7, C.dark)
		box(ctx, 0, 0.4, 0.4, 9, 1.4, 5, C.ink)
		box(ctx, 0, 1.6, 0.4, 8.4, 0.4, 4.4, C.soil, M.Ground)
		for _, x in { -5.3, 5.3 } do
			for _, z in { -3.3, 3.3 } do
				box(ctx, x, 0, z, 0.35, 8.6, 0.35, C.ink, M.Metal)
			end
		end
		box(ctx, 0, 0.4, 3.3, 10.6, 8, 0.2, C.purple, M.Fabric)
		for _, x in { -5.3, 5.3 } do
			glass(ctx, x, 0.4, 0.8, 0.15, 8, 5, C.magenta)
		end
		box(ctx, 0, 8.5, 0, 11.2, 0.4, 7.2, C.purple, M.Fabric)
		neon(ctx, 0, 7.9, 0.4, 8, 0.3, 1.2, C.magenta)
		roll(ctx, -4.6, 6.4, -2.6, 1.6, 1.2, C.steel, 90, M.Metal)
	elseif stage == 4 then
		tube(ctx, 0, 0, 0, 11.2, 0.8, C.dark, M.Metal)
		tube(ctx, 0, 0.8, 0, 8.6, 1.4, C.purple)
		tube(ctx, 0, 1.9, 0, 7.8, 0.5, C.soil, M.Ground)
		for index = 0, 5 do
			local angle = index * math.pi / 3
			slab(ctx, Vector3.new(0.4, 9, 0.4), CFrame.new(math.cos(angle) * 4.8, 5, math.sin(angle) * 4.8), C.steel, M.Metal)
		end
		tube(ctx, 0, 9.4, 0, 10.4, 0.6, C.dark, M.Metal)
		tube(ctx, 0, 9.1, 0, 7, 0.3, C.magenta, M.Neon)
		ball(ctx, 0, 9.4, 0, 2.4, C.cyan, M.Neon)
		neon(ctx, 0, 1.2, -4.4, 3, 0.5, 0.3, C.cyan)
	else
		box(ctx, 0, 0, 0, 15.2, 0.8, 11.2, C.ink, M.Marble)
		box(ctx, 0, 0.8, 0.4, 12, 1.4, 7.6, C.gold, M.Metal)
		box(ctx, 0, 2, 0.4, 11.2, 0.4, 6.8, C.soil, M.Ground)
		for _, x in { -7, 7 } do
			for _, z in { -5, 5 } do
				tube(ctx, x, 0.8, z, 0.7, 10, C.gold, M.Metal)
				ball(ctx, x, 10.6, z, 1.3, C.magenta, M.Neon)
			end
		end
		for _, side in { -1, 1 } do
			slab(ctx, Vector3.new(8.2, 0.25, 11), CFrame.new(side * 3.7, 12, 0) * CFrame.Angles(0, 0, -side * math.rad(22)), C.glass, M.Glass).Transparency = 0.45
		end
		box(ctx, 0, 13.3, 0, 0.6, 0.5, 11.2, C.gold, M.Metal)
		neon(ctx, 0, 9.6, 0, 11, 0.3, 0.8, C.cyan)
		neon(ctx, 0, 1.2, -3.6, 5, 0.6, 0.3, C.magenta)
	end
end

-- ------------------------------------------------------------------ counting stations
local function money(ctx: Ctx, x: number, y: number, z: number, high: number)
	for index = 0, high - 1 do
		box(ctx, x, y + index * 0.3, z, 1.1, 0.28, 0.6, if index % 2 == 0 then C.cash else "5DBB78")
		box(ctx, x, y + index * 0.3 + 0.01, z, 0.25, 0.29, 0.62, C.light)
	end
end
local function counter(ctx: Ctx, x: number, y: number, z: number, accent: string)
	box(ctx, x, y, z, 2, 1.1, 1.5, C.panel)
	slab(ctx, Vector3.new(1.8, 0.2, 1.1), CFrame.new(x, y + 1.4, z + 0.3) * CFrame.Angles(math.rad(-35), 0, 0), C.steel, M.Metal)
	neon(ctx, x, y + 0.6, z - 0.76, 1, 0.3, 0.06, accent)
	roll(ctx, x, y + 0.1, z - 0.8, 0.35, 1.6, C.rubber)
end
function draw.counting(ctx: Ctx, w: number, d: number, stage: number)
	if stage == 1 then
		box(ctx, 0, 2.2, 0, 7, 0.35, 3.2, C.wood, M.WoodPlanks)
		for _, x in { -3.1, 3.1 } do
			box(ctx, x, 0, 0, 0.4, 2.2, 2.8, C.woodDark, M.WoodPlanks)
		end
		counter(ctx, -1.6, 2.55, 0, C.green)
		money(ctx, 1.2, 2.55, 0.3, 3)
		money(ctx, 2.6, 2.55, 0.1, 5)
	elseif stage == 2 then
		box(ctx, 0, 0, 1.2, 7.2, 2.4, 3.4, C.dark)
		box(ctx, 0, 2.4, 1, 7.6, 0.3, 4, C.light, M.Marble)
		counter(ctx, -2, 2.7, 0.8, C.cyan)
		counter(ctx, 0.6, 2.7, 0.8, C.cyan)
		money(ctx, 2.8, 2.7, 0.8, 6)
		neon(ctx, 0, 2, -0.8, 7, 0.15, 0.1, C.cyan)
		box(ctx, 0, 0, -2.2, 2.4, 1.6, 2, C.purple, M.Fabric)
	elseif stage == 3 then
		box(ctx, 0, 0, 1, 11, 2.6, 4, C.ink)
		box(ctx, 0, 2.6, 0.8, 11.4, 0.3, 4.6, C.steel, M.Metal)
		for _, x in { -3.6, 0, 3.6 } do
			counter(ctx, x, 2.9, 0.4, C.magenta)
			money(ctx, x + 1.5, 2.9, 1.8, 5)
		end
		box(ctx, 0, 2.9, 2.6, 4.6, 2.6, 0.3, C.ink)
		neon(ctx, 0, 3.2, 2.4, 4, 2, 0.1, C.cyan)
		neon(ctx, 0, 2.2, -1.1, 10.6, 0.2, 0.1, C.magenta)
	else
		local tall = ({ 9, 10, 11 })[stage - 3]
		local accent = ({ C.cyan, C.magenta, C.gold })[stage - 3]
		box(ctx, 0, 0, 0, w - 0.6, 0.5, d - 0.6, C.concrete, M.Concrete)
		room(ctx, 0, 0.5, 0.2, w - 1.2, d - 1.4, tall - 1, C.dark, { Door = 5.4, Window = 7, Trim = accent })
		box(ctx, 0, tall - 0.5, 0.2, w - 0.4, 0.7, d - 0.6, C.ink)
		neon(ctx, 0, tall - 0.8, -d / 2 + 0.7, w - 1.4, 0.25, 0.25, accent)
		for index = -1, 1 do
			box(ctx, index * w / 3.6, 0.5, d / 2 - 2.6, 3.8, 2.4, 2, C.steelDark, M.Metal)
			counter(ctx, index * w / 3.6, 2.9, d / 2 - 2.6, accent)
			money(ctx, index * w / 3.6 + 1.6, 2.9, d / 2 - 2.4, 4 + stage)
		end
		box(ctx, 0, tall + 0.2, -d / 2 + 1.4, 5, 2.2, 0.5, C.ink)
		neon(ctx, 0, tall + 0.7, -d / 2 + 1.1, 1.6, 1.2, 0.2, C.gold)
		if stage == 6 then
			for _, x in { -w / 2 + 1, w / 2 - 1 } do
				tube(ctx, x, 0.5, -d / 2 + 1, 1.2, tall, C.gold, M.Metal)
				ball(ctx, x, tall + 0.2, -d / 2 + 1, 1.8, C.gold, M.Metal)
			end
		end
	end
end

-- ------------------------------------------------------------------ workbenches and machines
local function bench(ctx: Ctx, w: number, d: number, top: string, leg: string)
	box(ctx, 0, 2.5, 0, w, 0.4, d, top, M.WoodPlanks)
	for _, x in { -w / 2 + 0.4, w / 2 - 0.4 } do
		for _, z in { -d / 2 + 0.4, d / 2 - 0.4 } do
			box(ctx, x, 0, z, 0.45, 2.5, 0.45, leg)
		end
	end
	box(ctx, 0, 0.7, 0, w - 0.6, 0.25, d - 0.6, leg)
end
function draw.workbench(ctx: Ctx, w: number, d: number, stage: number)
	if stage == 1 then
		bench(ctx, 7, 3, C.wood, C.woodDark)
		box(ctx, 0, 2.9, 1.4, 7, 2.4, 0.2, C.woodDark, M.WoodPlanks)
		for index, color in { C.red, C.steel, C.gold, C.cyan } do
			box(ctx, -3.6 + index * 1.5, 3.6, 1.2, 0.3, 1.2, 0.2, color, M.Metal)
		end
		box(ctx, -2, 2.9, -0.2, 1.4, 1, 1.2, C.steelDark, M.Metal)
		box(ctx, 1.4, 2.9, 0, 1.8, 0.8, 1, C.red)
		roll(ctx, 3, 2.9, 0, 0.6, 1.2, C.orange)
	else
		box(ctx, 0, 0, 0, w - 0.6, 0.6, d - 0.6, C.concrete, M.Concrete)
		room(ctx, 0, 0.6, 0.4, w - 1.4, d - 1.8, 10, C.steelDark, { Door = 10, Window = 7, Sill = 4, Head = 8, Trim = C.orange })
		gable(ctx, 0, 10.6, 0.4, w - 1.4, d - 1.8, 4, C.orange, C.steelDark, 0.6)
		box(ctx, 0, 9, -d / 2 + 0.8, 9, 1.4, 0.4, C.ink)
		neon(ctx, 0, 9.3, -d / 2 + 0.5, 7, 0.7, 0.15, C.orange)
		for _, x in { -7, 0, 7 } do
			box(ctx, x, 0.6, 4, 5, 2.6, 2.4, C.wood, M.WoodPlanks)
			box(ctx, x, 3.2, 4.2, 1.6, 1.2, 1.2, ({ [-7] = C.red, [0] = C.cyan, [7] = C.gold })[x])
		end
	end
end
function draw.cargobench(ctx: Ctx)
	bench(ctx, 10.6, 5.4, C.steel, C.steelDark)
	crate(ctx, -2.6, 2.9, 0.4, 2.8, C.orange)
	box(ctx, 2.4, 2.9, 0.4, 3.6, 0.8, 2.6, C.ink)
	box(ctx, 2.4, 3.7, 0.4, 0.5, 1.8, 0.5, C.gold, M.Metal)
	box(ctx, 2.4, 5.2, -0.4, 0.4, 0.4, 2, C.gold, M.Metal)
	neon(ctx, 4.6, 2.9, -2, 0.8, 0.5, 0.4, C.red)
	for _, x in { -5, 5 } do
		box(ctx, x, 2.9, 2.4, 0.3, 3, 0.3, C.steelDark, M.Metal)
	end
	neon(ctx, 0, 5.6, 2.4, 9.8, 0.25, 0.4, C.light)
end
function draw.prep(ctx: Ctx)
	bench(ctx, 7, 3, C.light, C.steel)
	box(ctx, -2, 2.9, 0, 2, 0.2, 1.6, C.wood, M.WoodPlanks)
	tube(ctx, 0.4, 2.9, 0.2, 1, 1.2, C.green)
	tube(ctx, 1.8, 2.9, 0.2, 0.8, 1, C.magenta, M.Neon)
	box(ctx, 2.9, 2.9, 0, 0.9, 1.6, 1.2, C.cyan)
end
function draw.stove(ctx: Ctx, _w: number, _d: number, stage: number)
	if stage == 1 then
		box(ctx, 0, 0, 0, 2.8, 1.8, 2.4, C.wood, M.WoodPlanks)
		box(ctx, 0, 1.8, 0, 2.4, 0.5, 1.8, C.red, M.Metal)
	else
		box(ctx, 0, 0, 0, 3.2, 3, 3, if stage == 2 then C.light else C.ink, M.Metal)
		glass(ctx, 0, 0.6, -1.5, 2.2, 1.4, 0.15, C.orange)
		box(ctx, 0, 3, 1.3, 3.2, 1.2, 0.3, if stage == 2 then C.steel else C.gold, M.Metal)
	end
	for _, x in { -0.65, 0.65 } do
		tube(ctx, x, if stage == 1 then 2.3 else 3, 0, 0.9, 0.12, C.orange, M.Neon)
	end
	tube(ctx, 0.65, if stage == 1 then 2.4 else 3.1, 0, 1.1, 0.7, C.steel, M.Metal)
end
function draw.medstation(ctx: Ctx)
	box(ctx, 0, 0, 0.8, 3.2, 5.6, 1.4, C.light)
	box(ctx, 0, 3, 0, 2.2, 0.7, 0.2, C.red)
	box(ctx, 0, 2.25, 0, 0.7, 2.2, 0.2, C.red)
	box(ctx, 0, 0, -0.6, 2.6, 1, 1.4, C.cyan)
end
function draw.aura(ctx: Ctx, w: number, d: number, stage: number)
	local wide, deep = w - 0.8, d - 0.8
	box(ctx, 0, 0, 0, wide, 1, deep, C.ink, M.Metal)
	neon(ctx, 0, 0.6, -deep / 2 - 0.02, wide - 1, 0.25, 0.1, C.cyan)
	for index = 1, stage do
		local x = if stage == 1 then 0 else -wide / 2 + (index - 0.5) * wide / stage
		local size = if stage == 1 then 5 else 4
		tube(ctx, x, 1, 0.6, size, 1, C.steelDark, M.Metal)
		local pipe = tube(ctx, x, 2, 0.6, size - 0.8, 4 + stage, C.glass, M.Glass)
		pipe.Transparency = 0.45
		ball(ctx, x, 3, 0.6, size * 0.45, ({ C.cyan, C.magenta, C.gold })[index], M.Neon)
		tube(ctx, x, 6 + stage, 0.6, size, 0.9, C.steelDark, M.Metal)
		box(ctx, x, 1, -deep / 2 + 1, 2, 1.8, 1.4, C.dark, M.Metal)
		neon(ctx, x, 2.8, -deep / 2 + 1, 1.2, 0.15, 0.8, C.green)
	end
	if stage == 3 then
		box(ctx, 0, 10, 0.6, wide, 0.8, 8, C.ink, M.Metal)
		local dome = ball(ctx, 0, 6.4, 0.6, 9, C.purple, M.Glass)
		dome.Transparency = 0.35
	end
	box(ctx, wide / 2 - 0.8, 1, deep / 2 - 1, 1.2, 5 + stage * 2, 1.2, C.steelDark, M.Metal)
	neon(ctx, wide / 2 - 0.8, 6 + stage * 2, deep / 2 - 1, 0.9, 0.6, 0.9, C.red)
end
function draw.assembler(ctx: Ctx)
	box(ctx, 0, 0, 0, 7, 1.2, 7, C.ink, M.Metal)
	for _, x in { -2.9, 2.9 } do
		box(ctx, x, 1.2, 0.6, 1, 6, 3, C.steelDark, M.Metal)
	end
	box(ctx, 0, 6.4, 0.6, 6.8, 1.2, 3.4, C.purple, M.Metal)
	tube(ctx, 0, 4.4, 0.6, 1.6, 2, C.steel, M.Metal)
	tube(ctx, 0, 3.8, 0.6, 2.6, 0.6, C.gold, M.Metal)
	tube(ctx, 0, 1.2, 0.6, 3, 0.6, C.steel, M.Metal)
	ball(ctx, 0, 1.7, 0.6, 1.5, C.gold, M.Neon)
	box(ctx, 0, 1.2, -2.6, 3, 1.4, 1.2, C.dark)
	neon(ctx, 0, 2.6, -2.6, 2.2, 0.12, 0.7, C.cyan)
end
function draw.fusion(ctx: Ctx, _w: number, _d: number, stage: number)
	tube(ctx, 0, 0, 0, 11, 1, C.ink, M.Metal)
	tube(ctx, 0, 1, 0, 8, 0.5, C.purple, M.Neon)
	for index = 0, 2 do
		local angle = index * math.pi * 2 / 3 + math.pi / 2
		local x, z = math.cos(angle) * 3.8, math.sin(angle) * 3.8
		slab(ctx, Vector3.new(1, 7, 1), CFrame.new(x, 4.4, z) * CFrame.Angles(math.sin(angle) * -0.22, 0, math.cos(angle) * 0.22), C.steelDark, M.Metal)
		ball(ctx, x * 0.86, 7.4, z * 0.86, 1.3, ({ C.cyan, C.magenta, C.gold })[index + 1], M.Neon)
	end
	ball(ctx, 0, 3, 0, 3, C.light, M.Neon)
	if stage >= 2 then
		tube(ctx, 0, 9, 0, 6, 0.6, C.gold, M.Metal)
		tube(ctx, 0, 9.6, 0, 3, 0.6, C.cyan, M.Neon)
	end
	if stage >= 3 then
		spire(ctx, 0, 10.2, 0, 4, 2.8, C.magenta)
	end
	box(ctx, 0, 1, -4.6, 2.6, 2, 1, C.dark)
	neon(ctx, 0, 2.4, -5.12, 2, 0.4, 0.08, C.green)
end
function draw.collection(ctx: Ctx, w: number, d: number, stage: number)
	if stage == 1 then
		bench(ctx, 7, 3, C.woodDark, C.ink)
		box(ctx, 0, 2.9, 0, 6.6, 0.12, 2.6, C.red, M.Fabric)
		for index, color in { C.gold, C.cyan, C.magenta, C.green } do
			box(ctx, -3.5 + index * 1.4, 3, 0, 0.8, 0.9, 0.8, color)
		end
	elseif stage < 4 then
		local wide, deep, tall = w - 0.8, math.min(d - 0.8, 5), if stage == 2 then 7.6 else 8.6
		box(ctx, 0, 0, 0, wide, 1, deep, if stage == 2 then C.woodDark else C.steelDark, M.Metal)
		glass(ctx, 0, 1, 0, wide - 0.4, tall - 1.6, deep - 0.4)
		box(ctx, 0, tall - 0.6, 0, wide, 0.6, deep, C.ink)
		neon(ctx, 0, tall - 0.8, 0, wide - 1, 0.2, 0.6, if stage == 2 then C.gold else C.cyan)
		for level = 0, 1 do
			box(ctx, 0, 3 + level * 2.2, 0, wide - 0.6, 0.12, deep - 0.8, C.steel)
			for index = 1, 4 do
				ball(ctx, -wide / 2 + index * wide / 5, 1.1 + level * 2.1, 0, 1, ({ C.gold, C.magenta, C.cyan, C.green })[(index + level) % 4 + 1])
			end
		end
	else
		box(ctx, 0, 0, 0, w - 0.6, 0.7, d - 0.6, C.ink, M.Marble)
		room(ctx, 0, 0.7, 0.2, w - 1.2, d - 1.4, 11, C.light, { Door = 8, Window = 12, Sill = 2, Head = 9, Trim = C.gold })
		box(ctx, 0, 11.7, 0.2, w, 0.9, d - 0.4, C.gold, M.Metal)
		for index = 0, 4 do
			for _, z in { -2, 4 } do
				tube(ctx, -9 + index * 4.5, 0.7, z, 1.8, 2.6, C.light, M.Marble)
				ball(ctx, -9 + index * 4.5, 3.3, z, 1.3, ({ C.gold, C.magenta, C.cyan, C.green, C.red })[index + 1], if z < 0 then M.Neon else nil)
			end
		end
	end
end

-- ------------------------------------------------------------------ garage and power
function draw.garage(ctx: Ctx, w: number, d: number, stage: number)
	box(ctx, 0, 0, 0, w - 0.4, 0.3, d - 0.4, C.concrete, M.Concrete)
	if stage == 0 then
		for _, x in { -w / 2 + 0.8, w / 2 - 0.8 } do
			for _, z in { -d / 2 + 1, 0, d / 2 - 1 } do
				box(ctx, x, 0.3, z, 0.6, 9, 0.6, C.steelDark, M.Metal)
			end
		end
		slab(ctx, Vector3.new(w, 0.4, d), CFrame.new(0, 9.9, 0) * CFrame.Angles(0, 0, math.rad(4)), C.cyan, M.CorrodedMetal)
		return
	end
	local wide, deep, tall = w - 1, d - 1.4, ({ 11, 12, 18 })[stage]
	local bays = ({ 1, 2, 2 })[stage]
	local wall = ctx.Color or ({ C.cream, C.light, C.steel })[stage]
	local gap = (wide - 1.6 * (bays + 1)) / bays
	for index = 0, bays do
		box(ctx, -wide / 2 + 0.8 + index * (gap + 1.6), 0.3, -deep / 2 + 0.4, 1.6, tall, 0.8, wall)
	end
	box(ctx, 0, tall - 2, -deep / 2 + 0.4, wide, 2.3, 0.8, wall)
	for index = 1, bays do
		roll(ctx, -wide / 2 + 1.6 + (index - 0.5) * gap + (index - 1) * 1.6, tall - 3.3, -deep / 2 + 1.2, 1.4, gap, C.red, 0, M.Metal)
	end
	box(ctx, 0, 0.3, deep / 2 - 0.4, wide, tall, 0.8, wall)
	for _, x in { -wide / 2 + 0.4, wide / 2 - 0.4 } do
		box(ctx, x, 0.3, 0, 0.8, tall, deep - 1.6, wall)
	end
	if stage == 3 then
		gable(ctx, 0, tall + 0.3, 0, wide, deep, 4, C.steelDark, C.steel, 0.4)
	else
		box(ctx, 0, tall + 0.3, 0, wide + 0.6, 0.8, deep + 0.6, C.ink)
		neon(ctx, 0, tall + 0.4, -deep / 2 - 0.35, wide, 0.25, 0.15, C.orange)
	end
	box(ctx, 0, tall - 1.6, -deep / 2 - 0.1, 5, 1.4, 0.3, C.ink)
	box(ctx, -wide / 2 + 2.4, 0.3, deep / 2 - 2, 2.6, 3, 1.6, C.red, M.Metal)
	for index = 0, 2 do
		roll(ctx, wide / 2 - 2, 0.3 + index, deep / 2 - 2.4, 1, 2.6, C.rubber, 90)
	end
	for index = 1, bays do
		neon(ctx, -wide / 2 + 1.6 + (index - 0.5) * gap + (index - 1) * 1.6, tall - 0.2, 1, gap * 0.6, 0.25, 0.8, C.light)
	end
end
function draw.helipad(ctx: Ctx, w: number, _d: number)
	tube(ctx, 0, 0, 0, w - 0.6, 0.6, C.steelDark, M.Concrete)
	tube(ctx, 0, 0.55, 0, w - 4, 0.1, C.gold)
	tube(ctx, 0, 0.6, 0, w - 5.4, 0.1, C.steelDark, M.Concrete)
	box(ctx, -3, 0.62, 0, 1.6, 0.12, 10, C.light)
	box(ctx, 3, 0.62, 0, 1.6, 0.12, 10, C.light)
	box(ctx, 0, 0.62, 0, 4.6, 0.12, 1.6, C.light)
	for index = 0, 7 do
		local angle = index * math.pi / 4
		neon(ctx, math.cos(angle) * (w / 2 - 1.1), 0.6, math.sin(angle) * (w / 2 - 1.1), 0.7, 0.5, 0.7, C.green)
	end
end
function draw.dock(ctx: Ctx, w: number, d: number)
	box(ctx, 0, 0, 2, w - 0.6, 2.6, d - 5, C.concrete, M.Concrete)
	for index = 0, 6 do
		box(ctx, -6.9 + index * 2.3, 2, -1.6, 1.15, 0.6, 0.15, if index % 2 == 0 then C.gold else C.ink)
	end
	for _, x in { -5, 5 } do
		box(ctx, x, 0.6, -1.9, 1, 1.8, 0.5, C.rubber)
	end
	box(ctx, 0, 0.02, -3.8, w - 1, 0.1, 3.4, C.steelDark)
	crate(ctx, -5, 2.6, 2.4, 2.8)
	crate(ctx, -1.6, 2.6, 3, 2.2, C.cyan)
	box(ctx, 4.6, 2.6, 3, 3.4, 0.5, 3, C.orange, M.Metal)
end
function draw.power(ctx: Ctx, w: number, d: number, stage: number)
	if stage == 1 then
		box(ctx, 0, 0.4, 0, 3.2, 2.4, 2.4, C.red, M.Metal)
		for _, x in { -1.3, 1.3 } do
			box(ctx, x, 0, 0, 0.4, 3.4, 2.8, C.ink, M.Metal)
		end
		roll(ctx, 0.8, 2.8, 0.6, 0.5, 1.2, C.steel, 0, M.Metal)
		neon(ctx, -0.6, 1.6, -1.25, 0.8, 0.4, 0.1, C.green)
	elseif stage == 2 then
		for _, x in { -4.6, 4.6 } do
			box(ctx, x, 0, 1.6, 0.5, 8, 0.5, C.steel, M.Metal)
			box(ctx, x, 0, -2, 0.5, 5.6, 0.5, C.steel, M.Metal)
		end
		slab(ctx, Vector3.new(11.4, 0.4, 7.4), CFrame.new(0, 6.9, 0) * CFrame.Angles(math.rad(-33), 0, 0), C.ink, M.Metal)
		for index = -1, 1 do
			slab(ctx, Vector3.new(3.3, 0.1, 6.6), CFrame.new(index * 3.6, 7.05, -0.12) * CFrame.Angles(math.rad(-33), 0, 0), C.blue, M.Glass)
		end
		box(ctx, 3, 0, 1.4, 2, 2.6, 1.4, C.green, M.Metal)
	else
		box(ctx, 0, 0, 0, w - 0.8, 1, d - 0.8, C.concrete, M.Concrete)
		for _, x in { -3, 3 } do
			tube(ctx, x, 1, 1, 3.6, 7, C.steelDark, M.Metal)
			tube(ctx, x, 3, 1, 3.8, 0.6, C.gold, M.Neon)
			tube(ctx, x, 6, 1, 3.8, 0.6, C.gold, M.Neon)
			ball(ctx, x, 7.6, 1, 2.6, C.gold, M.Metal)
		end
		box(ctx, 0, 1, -3.4, 4, 3.4, 1.4, C.ink)
		neon(ctx, 0, 2.6, -4.12, 3, 1.2, 0.1, C.cyan)
		neon(ctx, 0, 8.4, 1, 6, 0.3, 0.3, C.cyan)
	end
end

-- ------------------------------------------------------------------ perimeter
function draw.fence(ctx: Ctx, w: number, _d: number, stage: number)
	local color = ctx.Color
	local function posts(tall: number, tone: string, material: Enum.Material?)
		for _, x in { -1.8, 1.8 } do
			box(ctx, x, 0, 0, 0.4, tall, 0.4, tone, material)
		end
	end
	if stage == 1 then
		posts(4.4, C.woodDark, M.WoodPlanks)
		for index = 0, 2 do
			box(ctx, 0, 1 + index * 1.3, 0, 4, 0.14, 0.14, C.steel, M.Metal)
		end
	elseif stage == 1.5 then
		posts(6, C.green, M.Metal)
		local mesh = box(ctx, 0, 0.3, 0, 4, 5.4, 0.12, C.green, M.Fabric)
		mesh.Transparency = 0.35
		box(ctx, 0, 5.7, 0, 4, 0.25, 0.25, C.green, M.Metal)
	elseif stage == 2 then
		for index = 0, 3 do
			local x = -1.5 + index
			box(ctx, x, 0, 0, 0.8, 5.8, 0.35, color or C.cream, M.WoodPlanks)
			part(ctx, "WedgePart", Vector3.new(0.35, 0.7, 0.4), CFrame.new(x - 0.2, 6.15, 0) * CFrame.Angles(0, math.pi / 2, 0), color or C.cream, M.WoodPlanks)
			part(ctx, "WedgePart", Vector3.new(0.35, 0.7, 0.4), CFrame.new(x + 0.2, 6.15, 0) * CFrame.Angles(0, -math.pi / 2, 0), color or C.cream, M.WoodPlanks)
		end
		box(ctx, 0, 1.4, 0.25, 4, 0.4, 0.2, C.woodDark, M.WoodPlanks)
		box(ctx, 0, 4.2, 0.25, 4, 0.4, 0.2, C.woodDark, M.WoodPlanks)
	elseif stage == 3 then
		posts(8.8, C.steelDark, M.Metal)
		for index = 0, 3 do
			box(ctx, 0, 0.3 + index * 2.1, 0, 4, 2, 0.3, if index % 2 == 0 then C.steel else (color or C.blue), M.DiamondPlate)
		end
	elseif stage == 3.2 then
		posts(7, C.ink, M.Metal)
		for index = 0, 4 do
			neon(ctx, 0, 1 + index * 1.3, 0, 3.6, 0.12, 0.12, C.cyan)
			for _, x in { -1.8, 1.8 } do
				box(ctx, x, 0.9 + index * 1.3, 0, 0.6, 0.3, 0.6, C.light)
			end
		end
	elseif stage == 3.5 then
		posts(10, C.dark)
		box(ctx, 0, 0, 0, 4, 9.6, 0.5, color or C.light)
		box(ctx, 0, 3, -0.3, 4, 0.3, 0.15, C.red)
		box(ctx, 0, 9.6, 0, 4, 0.4, 0.8, C.dark)
	elseif stage == 4 then
		box(ctx, 0, 0, 0, 4, 10.4, 1, color or C.concrete, M.Concrete)
		box(ctx, 0, 10.4, 0, 4, 0.6, 1.5, C.steelDark, M.Concrete)
		box(ctx, 0, 0, 0, 4, 1, 1.6, C.steelDark, M.Concrete)
		box(ctx, 0, 5.4, -0.55, 2.4, 1.6, 0.1, C.gold)
	else
		box(ctx, 0, 0, 0.2, 4, 11, 2, color or C.sand, M.Sandstone)
		box(ctx, 0, 11, 0, 4, 0.5, 3, C.tile, M.Sandstone)
		for _, x in { -1.2, 1.2 } do
			box(ctx, x, 11.5, -1, 1.3, 1.5, 0.7, color or C.sand, M.Sandstone)
		end
		neon(ctx, 0, 8, -0.85, 0.6, 0.9, 0.2, C.gold)
	end
	local _ = w
end
function draw.gate(ctx: Ctx, w: number, _d: number, stage: number)
	local tall = ({ 7.4, 9.4, 12 })[stage]
	local post = ({ C.woodDark, C.steelDark, C.ink })[stage]
	for _, x in { -w / 2 + 0.7, w / 2 - 0.7 } do
		box(ctx, x, 0, 0, 1.4, tall + 0.6, 1.4, post, if stage == 1 then M.WoodPlanks else M.Metal)
		neon(ctx, x, tall + 0.6, 0, 0.9, 0.7, 0.9, ({ C.gold, C.cyan, C.red })[stage])
	end
	local half = w / 2 - 1.5
	for _, side in { -1, 1 } do
		local leaf = box(ctx, side * (half / 2 + 0.05), 0.3, 0, half, tall - 0.8, 0.5, ({ C.wood, C.steel, C.dark })[stage], ({ M.WoodPlanks, M.Metal, M.DiamondPlate })[stage])
		leaf.Name = if side < 0 then "LeafL" else "LeafR"
		for index = 0, 1 + stage do
			local bar = box(ctx, side * (half / 2 + 0.05), 1 + index * (tall - 2) / (1 + stage), -0.35, half, 0.4, 0.25, post)
			bar.Name = leaf.Name
		end
	end
	if stage == 3 then
		glass(ctx, -w / 2 + 0.7, 5, -0.8, 1, 1.4, 0.3, C.cyan)
	end
end

-- ------------------------------------------------------------------ security, utilities, decor
function draw.alarm(ctx: Ctx)
	box(ctx, 0, 0, 0, 0.5, 3.4, 0.5, C.steelDark, M.Metal)
	box(ctx, 0, 2.6, -0.1, 1.8, 2.2, 0.8, C.orange, M.Metal)
	neon(ctx, 0, 4.8, -0.1, 0.8, 0.6, 0.6, C.red)
	box(ctx, 0, 3, -0.55, 1, 1, 0.1, C.ink)
end
function draw.cameras(ctx: Ctx)
	tube(ctx, 0, 0, 0, 0.5, 9, C.steelDark, M.Metal)
	for _, side in { -1, 1 } do
		slab(ctx, Vector3.new(1.6, 0.8, 0.8), CFrame.new(side * 1, 8.8, 0) * CFrame.Angles(0, 0, side * -0.25), C.light)
		ball(ctx, side * 1.8, 8.2, 0, 0.6, C.red, M.Neon)
	end
end
function draw.secdesk(ctx: Ctx)
	box(ctx, 0, 0, 0.6, 7.2, 2.5, 2.2, C.ink)
	box(ctx, 0, 2.5, 0.5, 7.4, 0.25, 2.8, C.steel, M.Metal)
	for _, x in { -2.3, 0, 2.3 } do
		box(ctx, x, 3, 1.2, 2.1, 1.7, 0.25, C.ink)
		neon(ctx, x, 3.15, 1.05, 1.8, 1.35, 0.08, ({ [-2.3] = C.cyan, [0] = C.green, [2.3] = C.magenta })[x])
	end
	box(ctx, 0, 0, -1.3, 1.8, 1.8, 1.2, C.red, M.Fabric)
end
function draw.sensors(ctx: Ctx)
	box(ctx, 0, 0, 0, 5, 1, 5, C.concrete, M.Concrete)
	for _, x in { -1.6, 1.6 } do
		for _, z in { -1.6, 1.6 } do
			slab(ctx, Vector3.new(0.4, 17, 0.4), CFrame.new(x * 0.65, 9.4, z * 0.65) * CFrame.Angles(z * -0.045, 0, x * 0.045), C.steel, M.Metal)
		end
	end
	for _, y in { 5, 9.5, 14 } do
		box(ctx, 0, y, 0, 2.8 - y * 0.06, 0.3, 2.8 - y * 0.06, C.steelDark, M.Metal)
	end
	tube(ctx, 0, 17.6, 0, 3.4, 0.5, C.ink, M.Metal)
	ball(ctx, 0, 18, 0, 1.8, C.cyan, M.Neon)
end
function draw.laser(ctx: Ctx)
	for _, x in { -1.6, 1.6 } do
		box(ctx, x, 0, 0, 0.6, 5.4, 0.8, C.ink, M.Metal)
	end
	for index, color in { C.red, C.magenta, C.cyan } do
		neon(ctx, 0, index * 1.4, 0, 2.7, 0.1, 0.1, color)
	end
end
function draw.layouts(ctx: Ctx)
	bench(ctx, 7, 3.2, C.woodDark, C.ink)
	box(ctx, 0, 2.92, 0, 5.6, 0.06, 2.4, C.blue)
	box(ctx, -1, 2.98, 0, 1.6, 0.3, 1, C.light)
	box(ctx, 1.2, 2.98, 0.3, 1, 0.6, 0.8, C.light)
	neon(ctx, 0, 2.99, -0.9, 4.6, 0.05, 0.08, C.cyan)
	roll(ctx, 2.9, 2.9, 0.4, 0.4, 2, C.cream, 90)
end
function draw.bins(ctx: Ctx)
	for index, color in { C.red, C.cyan, C.gold, C.green } do
		box(ctx, -4.5 + index * 1.8, 0, 0, 1.6, 2.8, 3, color)
		box(ctx, -4.5 + index * 1.8, 2.8, 0, 1.7, 0.25, 3.1, C.ink)
	end
	box(ctx, 0, 0, 1.6, 7.4, 4.6, 0.3, C.woodDark, M.WoodPlanks)
end
function draw.water(ctx: Ctx)
	tube(ctx, 0, 0, 0, 3, 3.8, C.blue)
	tube(ctx, 0, 0.8, 0, 3.15, 0.3, C.steelDark, M.Metal)
	tube(ctx, 0, 2.7, 0, 3.15, 0.3, C.steelDark, M.Metal)
	tube(ctx, 0, 3.75, 0, 2.6, 0.1, C.cyan, M.Glass)
	box(ctx, 0, 0.8, -1.7, 0.4, 0.4, 0.6, C.gold, M.Metal)
end
function draw.toolwall(ctx: Ctx)
	box(ctx, 0, 0, 0.8, 7, 7.4, 0.4, C.dark)
	for index, color in { C.red, C.steel, C.gold, C.cyan, C.orange, C.steel } do
		box(ctx, -3.8 + index * 1.1, 3 + (index % 2) * 1.6, 0.5, 0.35, 1.8, 0.25, color, M.Metal)
	end
	box(ctx, 0, 0, 0, 7, 1.8, 1.2, C.red, M.Metal)
end
function draw.paint(ctx: Ctx, w: number, d: number)
	box(ctx, 0, 0, 0, w - 0.4, 0.3, d - 0.4, C.light, M.Marble)
	for _, x in { -w / 2 + 0.6, w / 2 - 0.6 } do
		glass(ctx, x, 0.3, 0, 0.3, 10, d - 1.6, C.cyan)
	end
	box(ctx, 0, 0.3, d / 2 - 0.8, w - 1, 10.4, 0.4, C.light)
	box(ctx, 0, 10.6, 0, w - 0.4, 0.5, d - 1, C.ink)
	for index, color in { C.red, C.gold, C.green, C.cyan, C.magenta } do
		tube(ctx, -5.4 + index * 1.8, 0.3, d / 2 - 1.8, 1.2, 1.6, color)
		neon(ctx, 0, 10.3, -d / 2 + index * 3, w - 3, 0.2, 0.5, C.light)
	end
end
function draw.fuel(ctx: Ctx)
	box(ctx, 0, 0, 0, 7.2, 0.4, 3.2, C.concrete, M.Concrete)
	box(ctx, -1.8, 0.4, 0, 2.2, 5, 1.8, C.red)
	neon(ctx, -1.8, 3.6, -0.95, 1.6, 1, 0.1, C.green)
	box(ctx, 1.8, 0.4, 0, 1.8, 5.6, 1.4, C.light)
	neon(ctx, 1.8, 3.8, -0.75, 1.2, 1.4, 0.1, C.cyan)
	roll(ctx, 0.2, 2, -0.2, 0.3, 1.8, C.rubber)
	box(ctx, 0, 7.2, 0, 7.4, 0.6, 3.4, C.ink)
	box(ctx, 0, 0.4, 1.2, 0.5, 6.8, 0.5, C.steelDark, M.Metal)
end
function draw.turntable(ctx: Ctx, w: number)
	tube(ctx, 0, 0, 0, w - 0.4, 0.7, C.ink, M.Metal)
	tube(ctx, 0, 0.6, 0, w - 2, 0.5, C.steel, M.DiamondPlate)
	tube(ctx, 0, 0.4, 0, w - 1.2, 0.4, C.magenta, M.Neon)
	tube(ctx, 0, 1.05, 0, w - 8, 0.1, C.gold, M.Metal)
end
function draw.nightstand(ctx: Ctx)
	box(ctx, 0, 0, 0, 2.6, 2.4, 2.2, ctx.Color or C.wood, M.WoodPlanks)
	box(ctx, 0, 1.2, -1.15, 2, 0.8, 0.15, C.woodDark, M.WoodPlanks)
	tube(ctx, 0, 2.4, 0, 0.5, 0.8, C.gold)
	tube(ctx, 0, 3.1, 0, 1.4, 0.9, C.cream, M.Neon)
end
function draw.sidecabinet(ctx: Ctx)
	box(ctx, 0, 0.4, 0, 3.6, 2.6, 1.8, ctx.Color or C.purple)
	for _, x in { -0.9, 0.9 } do
		box(ctx, x, 0.7, -0.95, 1.5, 2, 0.12, C.light)
		ball(ctx, x * 0.35, 1.6, -1.1, 0.25, C.gold)
	end
	box(ctx, 0, 0, 0, 3, 0.4, 1.4, C.ink)
	tube(ctx, 0.8, 3, 0, 0.7, 1, C.cyan)
end
local function sofa(ctx: Ctx, tone: string, leg: string)
	box(ctx, 0, 0.3, 1.6, 8, 1.3, 3, tone, M.Fabric)
	box(ctx, 0, 1.4, 2.8, 8, 2, 0.8, tone, M.Fabric)
	for _, x in { -3.7, 3.7 } do
		box(ctx, x, 0.3, 1.6, 0.8, 2.1, 3, tone, M.Fabric)
	end
	box(ctx, 0, 0, 1.6, 7.4, 0.3, 2.4, leg)
end
function draw.lounge(ctx: Ctx)
	box(ctx, 0, 0.02, -0.6, 10.6, 0.1, 6, C.magenta, M.Fabric)
	sofa(ctx, ctx.Color or C.blue, C.woodDark)
	box(ctx, 0, 0.9, -1.8, 4, 0.3, 2, C.wood, M.WoodPlanks)
	box(ctx, 0, 0.1, -1.8, 2.4, 0.8, 1, C.woodDark)
end
function draw.designer(ctx: Ctx)
	box(ctx, 0, 0.02, -0.6, 10.8, 0.1, 6.2, C.cream, M.Fabric)
	sofa(ctx, ctx.Color or C.red, C.gold)
	tube(ctx, 0, 0.1, -1.8, 1.2, 0.9, C.gold, M.Metal)
	tube(ctx, 0, 1, -1.8, 3.4, 0.2, C.glass, M.Glass)
	tube(ctx, 4.8, 0, 2.6, 0.3, 4.2, C.gold, M.Metal)
	ball(ctx, 4.8, 3.6, 2.6, 1.3, C.cream, M.Neon)
end
function draw.lights(ctx: Ctx)
	tube(ctx, 0, 0, 0, 1, 0.4, C.ink)
	tube(ctx, 0, 0.4, 0, 0.35, 5.6, C.steelDark, M.Metal)
	ball(ctx, 0, 5.6, 0, 1.3, C.gold, M.Neon)
	local lamp = Instance.new("PointLight")
	lamp.Color = Color3.fromHex(C.gold)
	lamp.Range = 16
	lamp.Brightness = 0.8
	lamp.Parent = ctx.Model:GetChildren()[3]
end
function draw.sign(ctx: Ctx, w: number)
	for _, x in { -w / 2 + 1.4, w / 2 - 1.4 } do
		box(ctx, x, 0, 0, 0.6, 6, 0.6, C.steelDark, M.Metal)
	end
	local board = box(ctx, 0, 5.4, 0, w - 0.6, 4.4, 0.6, C.ink)
	board.Name = "Board"
	for _, y in { 5.4, 9.6 } do
		neon(ctx, 0, y, -0.4, w - 0.6, 0.2, 0.2, C.magenta)
	end
	for _, x in { -w / 2 + 0.4, w / 2 - 0.4 } do
		neon(ctx, x, 5.4, -0.4, 0.2, 4.4, 0.2, C.cyan)
	end
end
function draw.shelf(ctx: Ctx)
	box(ctx, 0, 0, 0.9, 6.8, 6.6, 0.3, C.woodDark, M.WoodPlanks)
	for level = 0, 2 do
		box(ctx, 0, 1 + level * 2, 0.1, 6.8, 0.25, 1.5, C.wood, M.WoodPlanks)
		neon(ctx, 0, 0.9 + level * 2, 0.7, 6.2, 0.1, 0.1, C.gold)
		for index = 1, 3 do
			ball(ctx, -3.4 + index * 1.7, 1.25 + level * 2, 0, 0.9, ({ C.magenta, C.cyan, C.gold, C.green, C.red })[(index + level * 2) % 5 + 1])
		end
	end
end
function draw.mannequin(ctx: Ctx)
	tube(ctx, 0, 0, 0, 2.6, 0.4, C.ink)
	for _, x in { -0.5, 0.5 } do
		box(ctx, x, 0.4, 0, 0.8, 2.4, 0.8, C.light)
	end
	box(ctx, 0, 2.8, 0, 2, 2.2, 1, C.purple)
	for _, x in { -1.4, 1.4 } do
		box(ctx, x, 2.9, 0, 0.7, 2.1, 0.8, C.light)
	end
	box(ctx, 0, 5.1, 0, 1.1, 1.1, 1.1, C.light)
	box(ctx, 0, 5.4, -0.55, 1.2, 0.5, 0.2, C.red)
end
function draw.trophy(ctx: Ctx)
	box(ctx, 0, 0, 0, 2.8, 0.6, 2.8, C.light, M.Marble)
	box(ctx, 0, 0.6, 0, 2, 2.4, 2, C.light, M.Marble)
	tube(ctx, 0, 3, 0, 1, 0.8, C.gold, M.Metal)
	tube(ctx, 0, 3.8, 0, 1.8, 1.6, C.gold, M.Metal)
	for _, x in { -1.1, 1.1 } do
		box(ctx, x, 4.2, 0, 0.3, 0.9, 0.4, C.gold, M.Metal)
	end
end
function draw.frames(ctx: Ctx)
	box(ctx, 0, 0, 1, 7.4, 7.4, 0.3, C.cream)
	for index, color in { C.cyan, C.magenta, C.gold } do
		local x, y = -3.6 + index * 1.8, 2.4 + (index % 2) * 1.6
		box(ctx, x, y, 0.75, 1.7, 2, 0.2, C.woodDark)
		box(ctx, x, y + 0.2, 0.66, 1.3, 1.6, 0.1, color)
	end
end

-- Modules change the look of their host a little, so everybody sees what is installed.
local function modules(ctx: Ctx, kit: any, list: any, w: number, d: number)
	local side = w / 2 - 0.5
	if list.door and kit.Family == "house" then
		neon(ctx, 0, 0.2, -d / 2 + 0.2, 4, 0.12, 0.3, if list.door == "SS609" then C.gold else C.cyan)
	end
	if list.irrigation then
		tube(ctx, side, 0, d / 2 - 0.5, 0.9, 3.4, C.blue)
		roll(ctx, 0, 3.2, d / 2 - 0.5, 0.25, w - 1, C.blue)
	end
	if list.harvester then
		box(ctx, -side, 0, -d / 2 + 0.7, 1.4, 1.2, 1.2, C.orange, M.Metal)
		box(ctx, -side, 1.2, -d / 2 + 0.7, 1.1, 0.9, 1, C.light)
		neon(ctx, -side, 1.5, -d / 2 + 0.17, 0.8, 0.25, 0.08, C.cyan)
	end
	if list.conveyor then
		box(ctx, side + 0.1, 1, 0, 0.8, 0.3, d - 0.4, C.rubber)
	end
	if kit.Family == "counting" then
		local index = 0
		for name in list do
			index += 1
			neon(ctx, -w / 2 + 0.6 + index * 0.6, 1.4, -d / 2 + 0.35, 0.35, 0.35, 0.1, ({ speed = C.cyan, capacity = C.orange, efficiency = C.gold, storage = C.purple, silent = C.light, power = C.green, security = C.red } :: any)[name] or C.light)
		end
	end
	if list.lift then
		box(ctx, 0, 0.3, 0, 3, 0.4, 8, C.orange, M.Metal)
	end
end

-- options: Color = index of the player's colour, Modules = installed modules
function KitModels.Make(key: string, options: any?): Model
	local kit: any = Kits.ByKey[key]
	local model = Instance.new("Model")
	model.Name = key
	local w, d = kit.W * CELL, kit.D * CELL
	local ground = Instance.new("Part")
	ground.Name = "Ground"
	ground.Size = Vector3.new(w, 0.2, d)
	ground.CFrame = CFrame.new(0, 0.1, 0)
	ground.Anchored = true
	ground.CanCollide = false
	ground.CanQuery = false
	ground.Transparency = 1
	ground.Parent = model
	model.PrimaryPart = ground
	local o = options or {}
	local ctx = { Model = model, Color = if o.Color then KitModels.Colors[o.Color] else nil }
	draw[kit.Family](ctx, w, d, kit.Stage, kit)
	if o.Modules then
		modules(ctx, kit, o.Modules, w, d)
	end
	return model
end

function KitModels.Has(key: string): boolean
	local kit = Kits.ByKey[key]
	return kit ~= nil and (kit.Kind == "module" or draw[kit.Family] ~= nil)
end

-- While a kit is being built only the parts below the current height are there.
function KitModels.Progress(model: Model, share: number, tall: number)
	local ground = model.PrimaryPart :: BasePart
	for _, piece in model:GetDescendants() do
		if piece:IsA("BasePart") and piece ~= ground then
			local bottom = piece.Position.Y - piece.Size.Magnitude / 4 - ground.Position.Y
			local there = share >= 1 or bottom <= share * tall
			if piece:GetAttribute("Clear") == nil then
				piece:SetAttribute("Clear", piece.Transparency)
				piece:SetAttribute("Solid", piece.CanCollide)
			end
			piece.Transparency = if there then piece:GetAttribute("Clear") :: number else 1
			piece.CanCollide = there and piece:GetAttribute("Solid") == true
		end
	end
end

-- ------------------------------------------------------------------ plants
KitModels.Bed = { farm1 = 1.9, farm2 = 2.7, farm3 = 2, farm4 = 2.4, farm5 = 2.4 }
local plants: { [string]: (Ctx, number) -> () } = {
	SS526 = function(ctx, g)
		tube(ctx, 0, 0, 0, 0.4, 1 + g, C.leaf)
		local s = 0.4 + g * 0.6
		for index = -1, 1 do
			slab(ctx, Vector3.new(0.9 - math.abs(index) * 0.2, 1, 0.9 - math.abs(index) * 0.2) * s, CFrame.new(math.abs(index) * 0.22 * s, 1.2 + g * 1.8 + index * 0.85 * s, 0) * CFrame.Angles(0, 0, -index * 0.45), C.gold)
		end
		box(ctx, 0.36 * s, 1.2 + g * 1.8 + 1.25 * s, 0, 0.3 * s, 0.4 * s, 0.3 * s, C.woodDark)
		box(ctx, -0.8, 0.6 + g, 0, 1.2, 0.2, 0.6, C.leaf)
		if g > 0.5 then
			face(ctx, 0, 1.4 + g * 1.6, -0.5, 1)
		end
	end,
	SS527 = function(ctx, g)
		tube(ctx, 0, 0, 0, 1.6, 1.2, C.light)
		tube(ctx, 0, 1.1, 0, 1.4, 0.2, C.woodDark)
		tube(ctx, 0, 1.2, 0, 0.9, 0.5 + g * 1.8, C.leaf)
		tube(ctx, 0.7, 1.6 + g * 0.6, 0, 0.45, 0.4 + g * 0.6, C.leaf)
		ball(ctx, 0, 1.6 + g * 1.8, 0, 0.7, C.pink)
		if g > 0.5 then
			face(ctx, 0, 1.8 + g * 0.6, -0.4, 0.9)
		end
	end,
	SS528 = function(ctx, g)
		tube(ctx, 0, 0, 0, 0.3, 1 + g * 1.6, C.leaf)
		for index = 0, 5 do
			local angle = index * math.pi / 3
			ball(ctx, math.cos(angle) * 0.9 * g, 1 + g * 1.6 + math.sin(angle) * 0.9 * g, 0, 0.5 + g * 0.6, C.blue)
		end
		ball(ctx, 0, 1 + g * 1.6, -0.2, 0.6 + g * 0.4, C.gold, M.Neon)
	end,
	SS529 = function(ctx, g)
		tube(ctx, 0, 0, 0, 0.9, 1 + g, C.green)
		for index, spot in { { 0, 0.9, 0 }, { -0.8, 0.4, 0.2 }, { 0.8, 0.4, 0.1 }, { 0, 0.3, -0.8 }, { 0, 0.4, 0.8 } } do
			ball(ctx, spot[1] * (0.4 + g), 0.8 + g + spot[2] * g, spot[3] * (0.4 + g), 0.6 + g, if index % 2 == 0 then C.purple else C.leaf, if index == 1 then M.Neon else nil)
		end
	end,
	SS530 = function(ctx, g)
		tube(ctx, 0, 0, 0, 0.5, 1.4 + g * 1.6, C.woodDark)
		for index = 0, 2 do
			local angle = index * math.pi * 2 / 3
			box(ctx, math.cos(angle) * 0.8, 1.6 + g * 1.6, math.sin(angle) * 0.8, 1.6, 0.2, 0.7, C.leaf, nil, math.deg(-angle))
			ball(ctx, math.cos(angle) * 0.9, 0.8 + g * 1.2, math.sin(angle) * 0.9, 0.4 + g * 0.9, C.gold, M.Metal)
		end
	end,
	SS531 = function(ctx, g)
		ball(ctx, 0, 0.1, 0, 0.8 + g * 2.4, "173326")
		roll(ctx, 0, 0.35 + g * 1.05, 0, 0.3, 0.9 + g * 2.45, C.red, 90, M.Neon)
		roll(ctx, 0, 0.35 + g * 1.05, 0, 0.3, 0.9 + g * 2.45, C.magenta, 0, M.Neon)
		box(ctx, 1 + g, 0.1, 0.4, 1.4, 0.2, 0.7, C.leaf)
		if g > 0.5 then
			face(ctx, 0, 0.9 + g * 0.5, -1 - g * 0.25, 1.1)
		end
	end,
}
-- growth 0..1, jars = number of finished jars that wait next to the plant
function KitModels.Plant(sprout: string, growth: number, jars: number): Model
	local model = Instance.new("Model")
	model.Name = "Plant"
	local ctx = { Model = model }
	if growth >= 0 and plants[sprout] then
		plants[sprout](ctx, math.clamp(growth, 0.1, 1))
	end
	for index = 1, math.min(jars, 8) do
		local x = if index % 2 == 0 then 2.6 else -2.6
		tube(ctx, x + (index % 3 - 1) * 0.3, 0.75 * ((index - 1) // 2 % 2), -0.6 + (index - 1) // 4 * 0.8, 0.6, 0.7, ({ C.green, C.cyan, C.magenta, C.gold, C.red })[index % 5 + 1], M.Neon)
	end
	for _, piece in model:GetChildren() do
		(piece :: any).CanCollide = false
		(piece :: any).CanQuery = false
	end
	return model
end

return KitModels
