--!strict
-- Jobs: honest work of the Day Shift. One contract at a time; every stop pays clean cash once. The parcels belong to
-- the contract and can never be sold. Pure: positions, times and random numbers come from the caller.

local Perks = require(game:GetService("ReplicatedStorage").Shared.Perks)
local Rules = require(game:GetService("ReplicatedStorage").Shared.Rules)

local Jobs = {}
local byId: { [string]: any } = {}
for _, job in Rules.Jobs.List do
	byId[job.Id] = job
end
Jobs.ById = byId

local function no(why: string, reason: string): any
	return { Ok = false, Why = why, Reason = reason }
end

function Jobs.Record(data: any): any
	if typeof(data.Jobs) ~= "table" then
		data.Jobs = { XP = 0, Done = {} }
	end
	return data.Jobs
end

function Jobs.Level(data: any): number
	local xp = Jobs.Record(data).XP
	local level = 1
	for index, need in Rules.Jobs.XP do
		if xp >= need then
			level = index
		end
	end
	return level
end

-- points: the places of this map, { Key, Position }. Returns a contract with the stops in driving order.
function Jobs.Take(data: any, id: any, mode: string?, from: Vector3, points: { any }, now: number, random: () -> number): any
	local job = if typeof(id) == "string" then byId[id] else nil
	if not job then
		return no("Job", "This job does not exist.")
	elseif mode ~= "Day" then
		return no("Mode", "Jobs are offered during the Day Shift.")
	elseif Jobs.Level(data) < job.Level then
		return no("Level", "Needs job level " .. job.Level .. ".")
	end
	local pool = {}
	for _, point in points do
		if (point.Position - from).Magnitude >= job.MinDistance then
			table.insert(pool, point)
		end
	end
	if #pool == 0 then
		return no("Points", "There is nowhere to deliver right now.")
	end
	local stops = {}
	local bonus = 1 + Rules.Jobs.LevelBonus * (Jobs.Level(data) - 1)
	local left = table.clone(pool)
	for _ = 1, job.Stops do
		if #left == 0 then
			left = table.clone(pool) -- small places are visited again
		end
		local pick = table.remove(left, 1 + math.floor(math.clamp(random(), 0, 0.999999) * #left)) :: any
		local distance = (pick.Position - from).Magnitude -- every parcel starts at the depot
		table.insert(stops, { Key = pick.Key, Position = pick.Position, Distance = distance, Pay = math.floor((job.Stop + job.Stud * distance) * bonus * Perks.Income(data)) })
	end
	return {
		Ok = true,
		Contract = { Job = job.Id, Name = job.Name, Cargo = job.Cargo, Stops = stops, At = 1, Since = now, Damage = 0, Loaded = false, Paid = 0 },
	}
end

-- The parcel for the next stop leaves the depot once. The drive is timed from the first time it is picked up.
function Jobs.Load(contract: any, now: number): any
	if contract.Loaded or not contract.Stops[contract.At] then
		return no("Loaded", "You already carry the parcel for this stop.")
	end
	contract.Loaded = true
	if contract.Picked ~= contract.At then
		contract.Picked, contract.Since = contract.At, now
	end
	return { Ok = true, Item = contract.Cargo }
end

-- A parcel lost on the way (left behind, vehicle removed) can be fetched again.
function Jobs.Lose(contract: any)
	contract.Loaded = false
end

function Jobs.Bump(contract: any): number
	local job = byId[contract.Job]
	if job.Fragile and contract.Loaded then
		contract.Damage = math.min(0.6, contract.Damage + job.Fragile)
	end
	return contract.Damage
end

-- Hands the parcel over at a stop. Pays once and moves on to the next stop.
function Jobs.Deliver(data: any, contract: any, key: any, now: number): any
	local stop = contract.Stops[contract.At]
	if not stop then
		return no("Done", "This contract is finished.")
	elseif not contract.Loaded then
		return no("Empty", "Bring the parcel first.")
	elseif stop.Key ~= key then
		return no("Stop", "This parcel is for another address.")
	end
	local job = byId[contract.Job]
	if now - contract.Since < math.max(stop.Distance / Rules.Jobs.MaxSpeed, job.Least or 0) then
		return no("Fast", "Nobody is that fast.")
	end
	local record = Jobs.Record(data)
	local pay = math.floor(stop.Pay * (1 - contract.Damage))
	contract.Loaded = false
	contract.At += 1
	contract.Since = now
	contract.Damage = 0
	contract.Paid += pay
	data.Money += pay
	local before = Jobs.Level(data)
	record.XP += job.XP
	local done = contract.At > #contract.Stops
	if done then
		record.Done[job.Id] = (record.Done[job.Id] or 0) + 1
	end
	return { Ok = true, Pay = pay, Done = done, Level = Jobs.Level(data), LevelUp = Jobs.Level(data) > before, Total = contract.Paid }
end

return Jobs
