--!strict
-- Layouts: saved plans of a plot. Pure: works on plain data.
-- A plan is a drawing: kit, cell, turn and colour of every piece. It never holds things, money, modules, upgrades or
-- the right to build. Building from a plan buys missing kits at the shop price and follows every rule of Build Mode.
-- data.Layouts = { ["1"] = { Name, Rev, Items = { { K, X, Y, R, C? } } }, auto = ... }

local Shared = game:GetService("ReplicatedStorage").Shared
local Registry = require(Shared.Items.Registry)
local Kits = require(Shared.Kits)
local Plot = require(Shared.Plot)
local Build = require(script.Parent.Build)
local Shop = require(script.Parent.Shop)
local Ops = require(script.Parent.Ops)

local Layouts = {}

Layouts.Slots = { "1", "2", "3" } -- free for everybody
Layouts.Auto = "auto" -- written before a Rebirth
Layouts.Most = 400 -- pieces in one plan
Layouts.Version = 1

local MESSAGES = {
	Slot = "This layout slot does not exist.",
	Empty = "This layout is empty.",
	Confirm = "This slot already holds a layout.",
	Nothing = "Nothing here can be built right now.",
	Price = "The price has changed. Check it and try again.",
	Plot = "You need a plot first.",
	Code = "This layout code does not work.",
}

local function no(why: string): any
	return { Ok = false, Why = why, Reason = MESSAGES[why] }
end

local function slots(data: any): any
	data.Layouts = data.Layouts or {}
	return data.Layouts
end

local function known(slot: any): boolean
	return typeof(slot) == "string" and (slot == Layouts.Auto or table.find(Layouts.Slots, slot) ~= nil)
end

local function own(slot: any): boolean
	return typeof(slot) == "string" and table.find(Layouts.Slots, slot) ~= nil
end

function Layouts.Name(name: any, slot: string): string
	local text = if typeof(name) == "string" and utf8.len(name) then string.gsub(string.gsub(name, "%c", ""), "^%s*(.-)%s*$", "%1") else ""
	if utf8.len(text) :: number > 24 then
		text = string.sub(text, 1, utf8.offset(text, 25) :: number - 1)
	end
	return if text == "" then "Layout " .. slot else text
end

-- The plot as a drawing, in the order it was built.
function Layouts.Capture(data: any): { any }
	local keys = {}
	for key in Build.Base(data).Placed do
		table.insert(keys, key)
	end
	table.sort(keys, function(a, b)
		return (tonumber(a) or 0) < (tonumber(b) or 0)
	end)
	local list = {}
	for _, key in keys do
		local entry = data.Base.Placed[key]
		if Kits.ByKey[entry.K] and #list < Layouts.Most then
			table.insert(list, { K = entry.K, X = entry.X, Y = entry.Y, R = entry.R, C = entry.C })
		end
	end
	return list
end

function Layouts.Save(data: any, slot: any, name: any, confirmed: any): any
	if not own(slot) then
		return no("Slot")
	end
	local list = Layouts.Capture(data)
	if #list == 0 then
		return no("Empty")
	end
	local old = slots(data)[slot]
	if old and confirmed ~= true then
		return no("Confirm")
	end
	data.Layouts[slot] = { Name = Layouts.Name(name or (old and old.Name), slot), Rev = (if old then old.Rev else 0) + 1, V = Layouts.Version, Items = list }
	return { Ok = true, Slot = slot }
end

function Layouts.Rename(data: any, slot: any, name: any): any
	local plan = if known(slot) then slots(data)[slot] else nil
	if not plan then
		return no("Slot")
	end
	plan.Name = Layouts.Name(name, slot)
	return { Ok = true, Slot = slot }
end

function Layouts.Copy(data: any, from: any, to: any, confirmed: any): any
	local plan = if known(from) then slots(data)[from] else nil
	if not plan or not own(to) or from == to then
		return no("Slot")
	end
	if data.Layouts[to] and confirmed ~= true then
		return no("Confirm")
	end
	local list = {}
	for index, piece in plan.Items do
		list[index] = table.clone(piece)
	end
	data.Layouts[to] = { Name = Layouts.Name(plan.Name .. " Copy", to), Rev = 1, V = Layouts.Version, Items = list }
	return { Ok = true, Slot = to }
end

function Layouts.Delete(data: any, slot: any, confirmed: any): any
	if not known(slot) or not slots(data)[slot] then
		return no("Slot")
	end
	if confirmed ~= true then
		return no("Confirm")
	end
	data.Layouts[slot] = nil
	return { Ok = true, Slot = slot }
end

function Layouts.SaveAuto(data: any): boolean
	local list = Layouts.Capture(data)
	if #list > 0 then
		slots(data)[Layouts.Auto] = { Name = "Before Rebirth " .. (data.Rebirths or 0) + 1, Rev = 1, V = Layouts.Version, Items = list }
	end
	return #list > 0
end

-- Building from a plan -----------------------------------------------------------------------

local WORDS = {
	Complete = "Built", Building = "Under construction", Affordable = "Ready to build", Money = "Not enough money",
	Research = "Needs research", Blocked = "Cannot stand here",
}
Layouts.Words = WORDS

-- What stands at the place of a piece already: the same family on the same cell, turned the same way.
local function standing(base: any, piece: any): any
	local kit = Kits.ByKey[piece.K]
	for _, entry in base.Placed do
		if entry.X == piece.X and entry.Y == piece.Y and entry.R == piece.R then
			local other = Kits.ByKey[entry.K]
			if other and other.Family == kit.Family then
				return entry, other.Stage >= kit.Stage
			end
		end
	end
	return nil, false
end

-- choice: Mode "All" | "Structure" | "Furniture" | "Selected" with Picks = { [index] = true }; Free(piece) says
-- whether nobody stands in the way. Goes through the plan in order and spends money and owned kits only once.
function Layouts.Quote(data: any, land: number, slot: any, now: number, choice: any?): any
	local plan = if known(slot) then slots(data)[slot] else nil
	if not plan then
		return no("Slot")
	end
	if land < 1 then
		return no("Plot")
	end
	Build.Base(data)
	local wish = choice or {}
	-- a copy of the plot that fills up while the plan is checked
	local trial = { Rebirths = data.Rebirths, SettlementLevel = data.SettlementLevel, Base = { Placed = table.clone(data.Base.Placed) } }
	local stock: { [string]: number } = {}
	local cost, chosen, status, buy, count = 0, {}, {}, {}, {}
	for index, piece in plan.Items do
		local kit = Kits.ByKey[piece.K]
		local item = Registry.ById[kit.Item]
		local state, reason, price = "Affordable", nil :: string?, 0
		local entry, same = standing(data.Base, piece)
		if same then
			state = if Build.Ready(entry, now) then "Complete" else "Building"
		elseif entry then
			state, reason = "Blocked", "Upgrade the building that stands here."
		elseif land < (item.Level or 1) then
			state, reason = "Blocked", "Needs Settlement level " .. item.Level .. "."
		else
			stock[piece.K] = stock[piece.K] or Build.Owned(data, piece.K)
			local owned = stock[piece.K] > 0
			if not owned then
				local quote = Shop.Quote({ Money = math.huge, SettlementLevel = data.SettlementLevel, Unlocked = data.Unlocked, Vehicles = data.Vehicles, Inventory = data.Inventory, Stash = data.Stash }, "buy", kit.Item)
				price = quote.Cost
				if quote.Why == "Research" then
					state, reason = "Research", "Research " .. item.Name .. " first."
				elseif not quote.Ok then
					state, reason = "Blocked", quote.Reason
				end
			end
			local wanted = if wish.Mode == "Structure" then kit.Kind ~= "prop" elseif wish.Mode == "Furniture" then kit.Kind == "prop" elseif wish.Mode == "Selected" then wish.Picks ~= nil and wish.Picks[index] == true else true
			if state == "Affordable" then
				local check = Plot.CanPlace(trial, land, piece.K, piece.X, piece.Y, piece.R)
				if not check.Ok then
					state, reason = "Blocked", check.Reason
				elseif wish.Free and kit.Kind ~= "prop" and not wish.Free(piece) then
					state, reason = "Blocked", "Somebody stands in the way."
				elseif cost + price > data.Money then
					state, reason = "Money", "Not enough money."
				elseif wanted then
					table.insert(chosen, index)
					trial.Base.Placed["plan" .. index] = { K = piece.K, X = piece.X, Y = piece.Y, R = piece.R }
					if not owned then
						cost += price
						buy[kit.Item] = (buy[kit.Item] or 0) + 1
						stock[piece.K] += kit.Pack or 1
					end
					stock[piece.K] -= 1
				end
			end
		end
		status[index] = { State = state, Reason = reason, Cost = price }
		count[state] = (count[state] or 0) + 1
	end
	return { Ok = #chosen > 0, Why = if #chosen > 0 then nil else "Nothing", Reason = if #chosen > 0 then nil else MESSAGES.Nothing, Cost = cost, Pieces = chosen, Status = status, Buy = buy, Count = count }
end

-- cost and pieces = what the player saw and confirmed.
function Layouts.Build(data: any, land: number, slot: any, now: number, choice: any, cost: any, pieces: any, op: any): any
	local seen = Ops.Seen(data, op, "layout")
	if seen then
		return seen
	end
	local quote = Layouts.Quote(data, land, slot, now, choice)
	if not quote.Ok then
		return quote
	end
	if quote.Cost ~= cost or #quote.Pieces ~= pieces then
		return { Ok = false, Why = "Price", Reason = MESSAGES.Price, Cost = quote.Cost, Pieces = quote.Pieces, Status = quote.Status }
	end
	data.Money -= quote.Cost
	for id, amount in quote.Buy do
		data.Stash[id] = (data.Stash[id] or 0) + amount
	end
	local plan, built = data.Layouts[slot], 0
	for _, index in quote.Pieces do
		local piece = plan.Items[index]
		if Build.Place(data, land, piece.K, piece.X, piece.Y, piece.R, now, nil, { Color = piece.C }).Ok then
			built += 1
		end
	end
	return Ops.Keep(data, op, { Ok = true, Cost = quote.Cost, Built = built }, "layout")
end

-- Sharing codes: only kits, cells, turns and colours. ------------------------------------------

local function sum(text: string): number
	local a, b = 1, 0
	for index = 1, #text do
		a = (a + string.byte(text, index)) % 65521
		b = (b + a) % 65521
	end
	return b * 65536 + a
end

function Layouts.Export(data: any, slot: any): string?
	local plan = if known(slot) then slots(data)[slot] else nil
	if not plan then
		return nil
	end
	local parts = {}
	for _, piece in plan.Items do
		table.insert(parts, string.format("%s,%d,%d,%d,%d", piece.K, piece.X, piece.Y, piece.R, piece.C or 0))
	end
	local body = table.concat(parts, ";")
	return string.format("SKIBI%d-%08X-%s", Layouts.Version, sum(body), body)
end

function Layouts.Import(data: any, slot: any, code: any, confirmed: any): any
	if not own(slot) then
		return no("Slot")
	end
	if typeof(code) ~= "string" or #code > 20000 then
		return no("Code")
	end
	local version, check, body = string.match(code, "^%s*SKIBI(%d+)%-(%x+)%-([%w,;]+)%s*$")
	if tonumber(version) ~= Layouts.Version or tonumber(check or "", 16) ~= sum(body or "") then
		return no("Code")
	end
	local list = {}
	for part in string.gmatch(body :: string, "[^;]+") do
		local kit, x, y, turn, color = string.match(part, "^(%w+),(%d+),(%d+),([0-3]),(%d+)$")
		local cx, cy, paint = tonumber(x), tonumber(y), tonumber(color)
		if not kit or not Kits.ByKey[kit] or Kits.ByKey[kit].Kind == "module" or not cx or not cy or not paint or cx < 1 or cx > 30 or cy < 1 or cy > 30 or paint > 12 or #list >= Layouts.Most then
			return no("Code")
		end
		table.insert(list, { K = kit, X = cx, Y = cy, R = tonumber(turn), C = if paint > 0 then paint else nil })
	end
	if #list == 0 then
		return no("Code")
	end
	if slots(data)[slot] and confirmed ~= true then
		return no("Confirm")
	end
	data.Layouts[slot] = { Name = "Shared Layout", Rev = 1, V = Layouts.Version, Items = list }
	return { Ok = true, Slot = slot }
end

return Layouts
