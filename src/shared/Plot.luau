--!strict
-- Plot: the grid of a Settlement plot. The server decides with it, Build Mode shows the same answer before
-- anything is sent. Cells count from the front left corner; the way in is in the middle of the front edge
-- (y = 1). Placed things: { K = kit, X, Y = first cell, R = quarter turns, T = when it is finished }.

local Shared = script.Parent
local Registry = require(Shared.Items.Registry)
local Kits = require(Shared.Kits)
local Rules = require(Shared.Rules)

local Plot = {}

local plot = Rules.Plot
local CELLS = plot.Cells
local GATE_FROM = (CELLS - plot.GateWidth) // 2 + 1
local GATE_TO = GATE_FROM + plot.GateWidth - 1
Plot.Gate = { From = GATE_FROM, To = GATE_TO }

local no: (string) -> any
local whole: (any) -> boolean

export type Check = { Ok: boolean, Why: string?, Reason: string?, Key: string? }

local TEXT = {
	Unknown = "This cannot be built here.",
	Level = "Your Settlement level is too low for this.",
	Area = "This is outside the land you may use.",
	Gate = "Keep the way in free.",
	GateSpot = "A gate belongs in the opening of the front edge.",
	Overlap = "Something already stands here.",
	Limit = "You already have the most of these.",
	Buildings = "Your plot has no room for more buildings.",
	Stations = "Your plot has no room for more stations.",
	Creatures = "All creature slots are in use.",
	Fences = "No fence segments left at this level.",
	Props = "No decoration space left at this level.",
	Kit = "You do not have this kit in your plot storage.",
	Sealed = "This would block the way to something.",
	Host = "Choose the building this belongs to.",
	Taken = "This socket is already in use.",
	Busy = "Wait until construction is finished.",
	InUse = "Empty it first.",
	Raid = "Not possible while your base is under attack.",
	Next = "There is no next stage.",
	Money = "Not enough money.",
	Materials = "Missing building materials.",
	Research = "Research the next stage first.",
	Missing = "This is no longer there.",
}
Plot.Text = TEXT

function Plot.No(why: string): Check
	return { Ok = false, Why = why, Reason = TEXT[why] }
end
no = Plot.No

-- Usable land for a level: first and last column, last row.
function Plot.Area(land: number): (number, number, number)
	local size = plot.Area[math.clamp(land, 1, 10)]
	local first = (CELLS - size[1]) // 2 + 1
	return first, first + size[1] - 1, size[2]
end

function Plot.Footprint(kit: any, turn: number): (number, number)
	if turn % 2 == 1 then
		return kit.D, kit.W
	end
	return kit.W, kit.D
end

local function kitOf(entry: any): any
	return Kits.ByKey[entry.K]
end

local function counts(base: any, skip: string?): ({ [string]: number }, { [string]: number })
	local kinds, families = {}, {}
	for key, entry in base.Placed do
		local kit = kitOf(entry)
		if key ~= skip and kit then
			kinds[kit.Kind] = (kinds[kit.Kind] or 0) + 1
			families[kit.Family] = (families[kit.Family] or 0) + 1
		end
	end
	return kinds, families
end
Plot.Counts = counts

local function fill(cells: any, kit: any, x: number, y: number, turn: number, value: any)
	local w, d = Plot.Footprint(kit, turn)
	for cx = x, x + w - 1 do
		for cy = y, y + d - 1 do
			cells[(cy - 1) * CELLS + cx] = value
		end
	end
end

local FRONT = { [0] = { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } }

-- Cells next to the front side of a placed kit.
local function doors(kit: any, x: number, y: number, turn: number): { { number } }
	local w, d = Plot.Footprint(kit, turn)
	local side = FRONT[turn % 4]
	local list = {}
	if side[1] == 0 then
		for cx = x, x + w - 1 do
			table.insert(list, { cx, if side[2] < 0 then y - 1 else y + d })
		end
	else
		for cy = y, y + d - 1 do
			table.insert(list, { if side[1] < 0 then x - 1 else x + w, cy })
		end
	end
	return list
end

-- Every building must be reachable on foot from the way in. Props can be walked around or over.
local function reachable(base: any, land: number, extra: any?): boolean
	local cells: { [number]: any } = {}
	local things = {}
	for key, entry in base.Placed do
		if not extra or key ~= extra.Skip then
			table.insert(things, { Kit = kitOf(entry), X = entry.X, Y = entry.Y, R = entry.R })
		end
	end
	if extra then
		table.insert(things, extra)
	end
	for _, thing in things do
		if thing.Kit and thing.Kit.Kind ~= "prop" and thing.Kit.Kind ~= "gate" then
			fill(cells, thing.Kit, thing.X, thing.Y, thing.R, true)
		end
	end
	local queue, seen = {}, {}
	for x = GATE_FROM, GATE_TO do
		if not cells[x] then
			table.insert(queue, x)
			seen[x] = true
		end
	end
	local at = 1
	while queue[at] do
		local cell = queue[at]
		at += 1
		local x, y = (cell - 1) % CELLS + 1, (cell - 1) // CELLS + 1
		for _, step in FRONT do
			local nx, ny = x + step[1], y + step[2]
			if nx >= 1 and nx <= CELLS and ny >= 1 and ny <= CELLS then
				local other = (ny - 1) * CELLS + nx
				if not seen[other] and not cells[other] then
					seen[other] = true
					table.insert(queue, other)
				end
			end
		end
	end
	for _, thing in things do
		local kit = thing.Kit
		if kit and kit.Kind ~= "prop" and kit.Kind ~= "gate" and kit.Kind ~= "fence" then
			local open = false
			for _, cell in doors(kit, thing.X, thing.Y, thing.R) do
				if cell[1] >= 1 and cell[1] <= CELLS and cell[2] >= 1 and cell[2] <= CELLS and seen[(cell[2] - 1) * CELLS + cell[1]] then
					open = true
					break
				end
			end
			if not open then
				return false
			end
		end
	end
	return true
end

local BUDGET = { building = "Buildings", station = "Stations", farm = "Creatures", fence = "Fences", prop = "Props" }

local function creatures(data: any, land: number): number
	return plot.Creatures[math.clamp(land, 1, 10)] + (data.Rebirths or 0) * Rules.Rebirth.Creature
end

function Plot.Budget(data: any, land: number, kind: string): number
	if kind == "farm" then
		return creatures(data, land)
	end
	local list = (plot :: any)[BUDGET[kind] or ""]
	return if list then list[math.clamp(land, 1, 10)] else 1
end

function Plot.Whole(value: any): boolean
	return typeof(value) == "number" and value == value and value % 1 == 0 and math.abs(value) < 1000
end
whole = Plot.Whole

-- May this kit stand here? skip = the key of a placed thing that is being moved.
function Plot.CanPlace(data: any, land: number, kitKey: any, x: any, y: any, turn: any, skip: string?): Check
	local kit: any = if typeof(kitKey) == "string" then Kits.ByKey[kitKey] else nil
	if not kit or not whole(x) or not whole(y) or not whole(turn) or turn < 0 or turn > 3 then
		return no("Unknown")
	end
	local base = data.Base
	if kit.Kind == "module" then
		return no("Host")
	end
	local item = Registry.ById[kit.Item]
	if land < 1 or land < math.min(item.Level or 1, 10) and not skip then
		return no("Level")
	end
	if kit.Kind == "gate" then
		if x ~= GATE_FROM or y ~= 1 or turn % 2 == 1 then
			return no("GateSpot")
		end
	else
		local first, last, depth = Plot.Area(land)
		local w, d = Plot.Footprint(kit, turn)
		if x < first or y < 1 or x + w - 1 > last or y + d - 1 > depth then
			return no("Area")
		end
		if y <= 2 and x <= GATE_TO and x + w - 1 >= GATE_FROM then
			return no("Gate")
		end
	end
	local kinds, families = counts(base, skip)
	if kit.Limit and (families[kit.Family] or 0) >= kit.Limit then
		return no("Limit")
	end
	if not skip and kit.Kind ~= "gate" and (kinds[kit.Kind] or 0) >= Plot.Budget(data, land, kit.Kind) then
		return no(BUDGET[kit.Kind])
	end
	local cells: { [number]: any } = {}
	for key, entry in base.Placed do
		local other = kitOf(entry)
		if other and key ~= skip then
			fill(cells, other, entry.X, entry.Y, entry.R, key)
		end
	end
	local w, d = Plot.Footprint(kit, turn)
	for cx = x, x + w - 1 do
		for cy = y, y + d - 1 do
			if cells[(cy - 1) * CELLS + cx] then
				return no("Overlap")
			end
		end
	end
	if kit.Kind ~= "prop" and not reachable(base, land, { Kit = kit, X = x, Y = y, R = turn, Skip = skip }) then
		return no("Sealed")
	end
	return { Ok = true }
end

-- Centre of a footprint in studs, seen from the centre of the plot (front = -z).
function Plot.Offset(kit: any, x: number, y: number, turn: number): CFrame
	local w, d = Plot.Footprint(kit, turn)
	local size = plot.Cell
	local half = CELLS * size / 2
	return CFrame.new(-half + (x - 1 + w / 2) * size, 0, -half + (y - 1 + d / 2) * size) * CFrame.Angles(0, -turn * math.pi / 2, 0)
end

-- First cell of a footprint whose centre is nearest to a point on the plot.
function Plot.CellAt(kit: any, turn: number, point: Vector3): (number, number)
	local w, d = Plot.Footprint(kit, turn)
	local size = plot.Cell
	local half = CELLS * size / 2
	return math.round((point.X + half) / size - w / 2) + 1, math.round((point.Z + half) / size - d / 2) + 1
end

return Plot
