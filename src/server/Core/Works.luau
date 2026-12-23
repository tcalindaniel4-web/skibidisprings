--!strict
-- Works: machines that turn items into other items over time (Aura Factory, Core Assembler, Fusion Machine,
-- Cargo Bench). Pure: works on plain data, times are seconds of the base clock.
-- entry.J = running jobs { R = recipe, T = done, Out = { [id] = count } }; entry.O = finished items;
-- entry.N = finished jobs in the tray.

local Shared = game:GetService("ReplicatedStorage").Shared
local Registry = require(Shared.Items.Registry)
local Bag = require(Shared.Items.Bag)
local Kits = require(Shared.Kits)
local Rules = require(Shared.Rules)
local Perks = require(Shared.Perks)
local Build = require(script.Parent.Build)
local Ops = require(script.Parent.Ops)

local Works = {}

Works.Recipes = {} :: { [string]: any }
for _, recipe in Rules.Recipes do
	Works.Recipes[recipe.Id] = recipe
end
-- every stolen crate that can be processed is a recipe of the Cargo Bench
for id in Rules.CargoLoot :: any do
	local item = Registry.ById[id]
	Works.Recipes["open" .. id] = { Id = "open" .. id, Station = "cargobench", In = { [id] = 1 }, Loot = id, Minutes = item.Process[2], Level = 2 }
end

-- the same recipes by the machine that makes them, in the order of the list
Works.ByStation = {} :: { [string]: { any } }
do
	local ids = {}
	for id in Works.Recipes do
		table.insert(ids, id)
	end
	table.sort(ids, function(a: string, b: string)
		local x, y = Works.Recipes[a], Works.Recipes[b]
		return if x.Level ~= y.Level then x.Level < y.Level elseif x.Minutes ~= y.Minutes then x.Minutes < y.Minutes else a < b
	end)
	for _, id in ids do
		local recipe = Works.Recipes[id]
		Works.ByStation[recipe.Station] = Works.ByStation[recipe.Station] or {}
		table.insert(Works.ByStation[recipe.Station], recipe)
	end
end

local function no(why: string, reason: string): any
	return { Ok = false, Why = why, Reason = reason }
end

local function stationOf(data: any, key: any): (any, any)
	local entry = if typeof(key) == "string" then Build.Base(data).Placed[key] else nil
	return entry, entry and Kits.ByKey[entry.K]
end

-- Farms with a conveyor lend the jars in their rack.
local function racks(data: any, id: string): { any }
	local list = {}
	for _, entry in data.Base.Placed do
		if entry.P and entry.M and entry.M.conveyor then
			for _, harvest in entry.P.V do
				if harvest.J == id and harvest.N > 0 then
					table.insert(list, harvest)
				end
			end
		end
	end
	return list
end

function Works.Have(data: any, id: string, held: string?): number
	local count = (data.Stash[id] or 0) + (data.Inventory[id] or 0) + (if held == id then 1 else 0)
	for _, harvest in racks(data, id) do
		count += harvest.N
	end
	return count
end

-- Items of the crate's categories whose values add up to the processed value.
function Works.Open(id: string, roll: () -> number): { [string]: number }
	local item = Registry.ById[id]
	local left = item.Process[1]
	local pool = {}
	for _, category in (Rules.CargoLoot :: any)[id] do
		for _, other in Registry.Items do
			if other.Category == category and other.State ~= "planned" and other.Value > 0 and other.Width > 0 then
				table.insert(pool, other)
			end
		end
	end
	table.sort(pool, function(a: any, b: any)
		return if a.Value ~= b.Value then a.Value > b.Value else a.Id < b.Id
	end)
	local out: { [string]: number } = {}
	local pieces = 0
	while pieces < 14 do
		-- choose among things worth between a tenth and all of what is left
		local fit = {}
		for _, other in pool do
			if other.Value <= left and other.Value >= left * 0.12 then
				table.insert(fit, other)
			end
		end
		if #fit == 0 then
			break
		end
		local pick = fit[math.min(#fit, 1 + math.floor(roll() * #fit))]
		out[pick.Id] = (out[pick.Id] or 0) + 1
		left -= pick.Value
		pieces += 1
	end
	return out
end

function Works.Quote(data: any, land: number, key: any, recipeId: any, now: number, held: string?): any
	local entry, kit = stationOf(data, key)
	local recipe = if typeof(recipeId) == "string" then Works.Recipes[recipeId] else nil
	if not entry then
		return no("Missing", "This machine is no longer there.")
	end
	if not recipe or recipe.Station ~= kit.Station then
		return no("Recipe", "This machine cannot make that.")
	end
	if not Build.Ready(entry, now) then
		return no("Busy", "Wait until construction is finished.")
	end
	if land < recipe.Level then
		return no("Level", "Needs Settlement level " .. recipe.Level .. ".")
	end
	if recipe.Stage and kit.Stage < recipe.Stage then
		return no("Stage", "This recipe needs the next module of the machine.")
	end
	if entry.J and #entry.J >= (kit.Lines or 1) then
		return no("Running", "The machine is already working.")
	end
	if (entry.N or 0) >= Rules.Production.Tray then
		return no("Tray", "Empty the output tray first.")
	end
	for id, count in recipe.In do
		if Works.Have(data, id, held) < count then
			return no("Input", "Missing: " .. Registry.ById[id].Name .. ".")
		end
	end
	return { Ok = true, Seconds = math.floor(recipe.Minutes * 60 / ((kit.Speed or 1) * Perks.Speed(data))), Recipe = recipe.Id }
end

local function draw(data: any, id: string, count: number, held: string?): boolean
	local usedHeld = false
	if held == id and count > 0 then
		usedHeld = true
		count -= 1
	end
	for _, harvest in racks(data, id) do
		local part = math.min(harvest.N, count)
		harvest.N -= part
		count -= part
	end
	for _, bag in { data.Stash, data.Inventory } do
		local part = math.min(bag[id] or 0, count)
		if part > 0 then
			bag[id] = if bag[id] > part then bag[id] - part else nil
			count -= part
		end
	end
	assert(count == 0, "input below zero")
	for _, entry in data.Base.Placed do
		local rack = entry.P and entry.P.V
		for index = if rack then #rack else 0, 1, -1 do
			if rack[index].N <= 0 and not rack[index].M then
				table.remove(rack, index)
			end
		end
	end
	return usedHeld
end

-- held = the cargo the player carries. Result.UsedHeld tells the caller to remove it from the hands.
function Works.Start(data: any, land: number, key: any, recipeId: any, now: number, clock: number, op: any, held: string?, roll: () -> number): any
	local seen = Ops.Seen(data, op, "work")
	if seen then
		return seen
	end
	local quote = Works.Quote(data, land, key, recipeId, now, held)
	if not quote.Ok then
		return quote
	end
	local recipe = Works.Recipes[recipeId]
	local usedHeld = false
	for id, count in recipe.In do
		usedHeld = draw(data, id, count, held) or usedHeld
	end
	local entry = data.Base.Placed[key]
	entry.J = entry.J or {}
	-- the outcome is fixed now and saved with the job
	table.insert(entry.J, { R = recipe.Id, T = clock + quote.Seconds, Out = if recipe.Loot then Works.Open(recipe.Loot, roll) else table.clone(recipe.Out) })
	Ops.Keep(data, op, { Ok = true, Key = key }, "work")
	return { Ok = true, Key = key, Seconds = quote.Seconds, UsedHeld = usedHeld }
end

function Works.Settle(data: any, clock: number)
	for _, entry in Build.Base(data).Placed do
		if entry.J then
			for index = #entry.J, 1, -1 do
				local job = entry.J[index]
				if job.T <= clock then
					table.remove(entry.J, index)
					entry.O = entry.O or {}
					for id, count in job.Out do
						entry.O[id] = (entry.O[id] or 0) + count
					end
					entry.N = (entry.N or 0) + 1
				end
			end
			if #entry.J == 0 then
				entry.J = nil
			end
		end
	end
end

-- Empties the tray into the bag, else the plot storage. Crates come back as a list for the world.
function Works.Collect(data: any, key: any): any
	local entry = stationOf(data, key)
	if not entry or not entry.O or next(entry.O) == nil then
		return no("Empty", "Nothing is finished yet.")
	end
	local got: { [string]: number }, crates: { string } = {}, {}
	for id, count in entry.O do
		got[id] = count
		if Registry.ById[id].Place == "World" then
			for _ = 1, count do
				table.insert(crates, id)
			end
		else
			local loadout = Bag.TryAdd(data, id, count)
			if loadout then
				data.Loadout = loadout
				data.Inventory[id] = (data.Inventory[id] or 0) + count
			else
				data.Stash[id] = (data.Stash[id] or 0) + count
			end
		end
	end
	entry.O, entry.N = nil, nil
	return { Ok = true, Got = got, Crates = crates }
end

return Works
