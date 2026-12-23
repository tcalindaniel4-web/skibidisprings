--!strict
-- Counting: Dirty Cash becomes clean cash in a machine, over time and for a fee. Pure: works on plain data.
-- A batch: { A = dirty amount, F = fee, L = seconds left, S = seconds in total }. It only runs while the
-- service says the station is active, so nothing is counted while the owner is away.
-- Where: "Motel" (the service at Triple T Motel) or the key of a Counting Station on the plot.

local Shared = game:GetService("ReplicatedStorage").Shared
local Kits = require(Shared.Kits)
local Perks = require(Shared.Perks)
local Rules = require(Shared.Rules)
local Build = require(script.Parent.Build)
local Ops = require(script.Parent.Ops)
local Wallet = require(script.Parent.Wallet)

local Counting = {}
local rules = Rules.Counting

local function no(why: string, reason: string): any
	return { Ok = false, Why = why, Reason = reason }
end

export type Station = { Cap: number, Seconds: number, Fee: number, Slots: number, Level: number }

-- The numbers of a station: Settlement level, limited by the stage of the machine, plus its modules.
function Counting.Station(data: any, land: number, where: any, now: number): Station?
	if where == "Motel" then
		return { Cap = rules.Cap[1], Seconds = rules.Minutes[1] * 60 / Perks.Speed(data), Fee = rules.Fee[1], Slots = 1, Level = 0 }
	end
	local entry = if typeof(where) == "string" then Build.Base(data).Placed[where] else nil
	local kit = entry and Kits.ByKey[entry.K]
	if not kit or kit.Station ~= "counting" or not Build.Ready(entry, now) or land < 1 then
		return nil
	end
	local level = math.min(land, kit.Top :: number)
	local modules = entry.M or {}
	local cap = rules.Cap[level + 1]
	local seconds = rules.Minutes[level + 1] * 60 / Perks.Speed(data)
	return {
		Cap = if modules.capacity then math.floor(cap * (1 + rules.Capacity)) else cap,
		Seconds = if modules.speed then seconds * (1 - rules.Speed) else seconds,
		Fee = rules.Fee[level + 1] - (if modules.efficiency then rules.Efficiency else 0),
		Slots = if modules.storage then 2 else 1,
		Level = level,
	}
end

local function batches(data: any, where: string): { any }
	if where == "Motel" then
		data.Counting = data.Counting or {}
		return data.Counting
	end
	local entry = data.Base.Placed[where]
	entry.B = entry.B or {}
	return entry.B
end

local function tidy(data: any, where: string)
	if where == "Motel" then
		if data.Counting and #data.Counting == 0 then
			data.Counting = nil
		end
	else
		local entry = data.Base.Placed[where]
		if entry and entry.B and #entry.B == 0 then
			entry.B = nil
		end
	end
end

function Counting.Quote(data: any, land: number, where: any, value: any, now: number): any
	local station = Counting.Station(data, land, where, now)
	if not station then
		return no("Station", "There is no working Counting Station here.")
	end
	if typeof(value) ~= "number" or value ~= value or value < 1 then
		return no("Amount", "Enter an amount.")
	end
	local amount = math.floor(value)
	local list = batches(data, where)
	local running = #list
	tidy(data, where)
	if running >= station.Slots then
		return no("Running", "The machine is already counting.")
	end
	if amount > station.Cap then
		return no("Cap", "This station takes less than that in one batch.")
	end
	if Wallet.Dirty(data) < amount then
		return no("Money", "You do not have that much Dirty Cash.")
	end
	local fee = math.ceil(amount * station.Fee - 1e-6)
	local seconds = math.max(rules.MinMinutes * 60, math.ceil(station.Seconds * amount / station.Cap))
	return { Ok = true, Amount = amount, Fee = fee, Pay = amount - fee, Seconds = seconds }
end

function Counting.Start(data: any, land: number, where: any, value: any, now: number, op: any): any
	local seen = Ops.Seen(data, op, "count")
	if seen then
		return seen
	end
	local quote = Counting.Quote(data, land, where, value, now)
	if not quote.Ok then
		return quote
	end
	assert(Wallet.TakeDirty(data, quote.Amount), "Dirty Cash below zero")
	table.insert(batches(data, where), { A = quote.Amount, F = quote.Fee, L = quote.Seconds, S = quote.Seconds })
	return Ops.Keep(data, op, quote, "count")
end

-- Runs the first unfinished batch of every station for some active seconds.
function Counting.Tick(data: any, seconds: number, motel: boolean, base: boolean): boolean
	local changed = false
	local function run(list: any)
		local left = seconds
		for _, batch in list or {} do
			if batch.L > 0 and left > 0 then
				local part = math.min(batch.L, left)
				batch.L -= part
				left -= part
				changed = changed or batch.L <= 0
			end
		end
	end
	if motel then
		run(data.Counting)
	end
	if base then
		for _, entry in Build.Base(data).Placed do
			run(entry.B)
		end
	end
	return changed
end

-- Collected by hand, once: the batch is removed before the money is added.
function Counting.Collect(data: any, where: any, op: any): any
	local seen = Ops.Seen(data, op, "collect")
	if seen then
		return seen
	end
	if where ~= "Motel" and (typeof(where) ~= "string" or not Build.Base(data).Placed[where]) then
		return no("Station", "There is no working Counting Station here.")
	end
	local list = batches(data, where)
	local pay = 0
	for index = #list, 1, -1 do
		if list[index].L <= 0 then
			local batch = table.remove(list, index)
			pay += batch.A - batch.F
		end
	end
	tidy(data, where)
	if pay <= 0 then
		return no("Empty", "Nothing is counted yet.")
	end
	data.Money += pay
	return Ops.Keep(data, op, { Ok = true, Pay = pay }, "collect")
end

-- What a raid could reach: Dirty Cash that waits and counted stacks that were not collected.
function Counting.Exposed(data: any): (number, number)
	local waiting, counted = 0, 0
	for _, entry in Build.Base(data).Placed do
		for _, batch in entry.B or {} do
			if batch.L > 0 then
				waiting += batch.A
			else
				counted += batch.A - batch.F
			end
		end
	end
	return waiting, counted
end

-- A raid takes a share of the exposed cash. It leaves as Dirty Cash and is gone from the station.
function Counting.Rob(data: any, key: string, share: number): number
	local entry = Build.Base(data).Placed[key]
	if not entry or not entry.B then
		return 0
	end
	local taken = 0
	for index = #entry.B, 1, -1 do
		local batch = entry.B[index]
		local part = math.floor((if batch.L > 0 then batch.A else batch.A - batch.F) * math.clamp(share, 0, 1))
		if part > 0 then
			taken += part
			if batch.L > 0 then
				batch.F = math.floor(batch.F * (1 - share))
				batch.A -= part
			else
				batch.A -= part
			end
			if batch.A - batch.F <= 0 then
				table.remove(entry.B, index)
			end
		end
	end
	tidy(data, key)
	return taken
end

return Counting
