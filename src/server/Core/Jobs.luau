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

-- Up to count places near a point, the nearest first, without the place "but".
local function around(points: { any }, at: Vector3, count: number, but: any?): { any }
	local list = {}
	for _, point in points do
		if point.Key ~= but then
			table.insert(list, point)
		end
	end
	table.sort(list, function(a, b)
		return (a.Position - at).Magnitude < (b.Position - at).Magnitude
	end)
	while #list > count do
		table.remove(list)
	end
	return list
end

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
	local stops = {}
	local bonus = 1 + Rules.Jobs.LevelBonus * (Jobs.Level(data) - 1)
	local function choose(list: { any }): any
		return table.remove(list, 1 + math.floor(math.clamp(random(), 0, 0.999999) * #list))
	end
	local function far(at: Vector3, but: { [any]: boolean }): { any }
		local pool = {}
		for _, point in points do
			if (point.Position - at).Magnitude >= job.MinDistance and not but[point.Key] then
				table.insert(pool, point)
			end
		end
		return pool
	end
	local function stop(point: any, distance: number, pick: any?)
		table.insert(stops, { Key = point.Key, Position = point.Position, Distance = distance, Pick = pick, Pay = math.floor((job.Stop + job.Stud * distance) * bonus * Perks.Income(data)) })
	end
	if job.Way == "Timing" then
		-- everything happens at one place, the one the worker stands at
		local spot = around(points, from, 1)[1]
		for _ = 1, if spot then job.Stops else 0 do
			stop(spot, 0)
		end
	elseif job.Way == "Ride" then
		-- the next customer waits near the last drop
		local at, last = from, nil
		for _ = 1, job.Stops do
			local near = around(points, at, 3, last)
			local pick = if #near > 0 then choose(near) else nil
			local pool = if pick then far(pick.Position, { [pick.Key] = true }) else {}
			if #pool == 0 then
				break
			end
			local drop = choose(pool)
			stop(drop, (drop.Position - pick.Position).Magnitude, pick.Key)
			at, last = drop.Position, drop.Key
		end
	elseif job.Way == "Fix" then
		-- from car to car, never back to the start
		local at, seen = from, {}
		for _ = 1, job.Stops do
			local pool = far(at, seen)
			if #pool == 0 then
				break
			end
			local car = choose(pool)
			stop(car, (car.Position - at).Magnitude)
			at, seen[car.Key] = car.Position, true
		end
	else
		local pool = far(from, {})
		local left = table.clone(pool)
		for _ = 1, if #pool > 0 then job.Stops else 0 do
			if #left == 0 then
				left = table.clone(pool) -- small places are visited again
			end
			local pick = choose(left)
			stop(pick, (pick.Position - from).Magnitude) -- every parcel starts at the depot
		end
	end
	if #stops == 0 then
		return no("Points", "There is nowhere to deliver right now.")
	end
	return {
		Ok = true,
		Contract = { Job = job.Id, Name = job.Name, Way = job.Way, Cargo = job.Cargo, Stops = stops, At = 1, Since = now, Damage = 0, Loaded = false, Paid = 0 },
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

-- Ride: the customer gets in where they wait. The drive is timed from here.
function Jobs.Board(contract: any, key: any, now: number): any
	local stop = contract.Stops[contract.At]
	if contract.Way ~= "Ride" or not stop or contract.Loaded then
		return no("Loaded", "Your customer is already in the car.")
	elseif stop.Pick ~= key then
		return no("Stop", "Nobody is waiting here for you.")
	end
	contract.Loaded, contract.Since = true, now
	return { Ok = true }
end

-- Fix: what the car says, and four parts to choose from. Looking again shows the same.
function Jobs.Inspect(contract: any, key: any, random: () -> number): any
	local stop = contract.Stops[contract.At]
	if contract.Way ~= "Fix" or not stop then
		return no("Job", "This car is not your job.")
	elseif stop.Key ~= key then
		return no("Stop", "This is not the car of your contract.")
	end
	if not stop.Fault then
		local left, choices = {}, {}
		for index = 1, #Rules.Jobs.Faults do
			left[index] = index
		end
		for index = 1, 4 do
			choices[index] = table.remove(left, 1 + math.floor(math.clamp(random(), 0, 0.999999) * #left)) :: number
		end
		stop.Choices = choices
		stop.Fault = choices[1 + math.floor(math.clamp(random(), 0, 0.999999) * 4)]
	end
	local parts, tried = {}, {}
	for index, fault in stop.Choices do
		parts[index] = Rules.Jobs.Faults[fault].Part
		tried[index] = stop.Tried ~= nil and stop.Tried[index] == true -- no holes: it travels to the client
	end
	return { Ok = true, Text = Rules.Jobs.Faults[stop.Fault].Text, Parts = parts, Tried = tried }
end

function Jobs.Repair(data: any, contract: any, key: any, choice: any, now: number): any
	local stop = contract.Stops[contract.At]
	if contract.Way ~= "Fix" or not stop or not stop.Fault or stop.Key ~= key then
		return no("Stop", "Look at the car first.")
	elseif typeof(choice) ~= "number" or not stop.Choices[choice] or (stop.Tried and stop.Tried[choice]) then
		return no("Choice", "Choose a part.")
	elseif stop.Choices[choice] ~= stop.Fault then
		stop.Tried = stop.Tried or {}
		stop.Tried[choice] = true
		contract.Damage = math.min(0.6, contract.Damage + Rules.Jobs.Wrong)
		return no("Wrong", "That was not it. The wrong part costs a bit of the pay.")
	end
	contract.Loaded = true
	local result = Jobs.Deliver(data, contract, key, now)
	contract.Loaded = false
	return result
end

-- Timing: a new pulse. It starts after a while, so nobody can work faster than the job allows.
function Jobs.Cast(contract: any, now: number, random: () -> number): any
	if contract.Way ~= "Timing" or not contract.Stops[contract.At] then
		return no("Job", "There is nothing to do here.")
	end
	local job = byId[contract.Job]
	local rules = Rules.Jobs.Timing
	contract.Pulse = { Zone = 0.25 + 0.6 * math.clamp(random(), 0, 1), From = now + job.Least + job.Wait * math.clamp(random(), 0, 1) }
	contract.Since = now
	return { Ok = true, Zone = contract.Pulse.Zone, From = contract.Pulse.From, Period = rules.Period, Window = rules.Window }
end

-- One press. "at" is the moment the player saw; anything unusual uses the server's own clock.
function Jobs.Pull(data: any, contract: any, at: any, now: number, random: () -> number): any
	local pulse, stop = contract.Pulse, contract.Stops[contract.At]
	if contract.Way ~= "Timing" or not pulse or not stop then
		return { Ok = false, Why = "Closed" }
	end
	if typeof(at) ~= "number" or at ~= at or at > now + 0.05 or at < now - 0.3 then
		at = now
	end
	if at < pulse.From then
		return { Ok = false, Why = "Early" }
	end
	local job, rules = byId[contract.Job], Rules.Jobs.Timing
	local away = math.abs(((at - pulse.From) % rules.Period) / rules.Period - pulse.Zone)
	contract.Pulse = nil -- one press per pulse
	if math.min(away, 1 - away) * rules.Period > rules.Window / 2 then
		if job.Miss then
			contract.Damage = math.min(0.6, contract.Damage + Rules.Jobs.Wrong)
		end
		return { Ok = false, Why = "Miss" }
	end
	contract.Loaded = true
	local result = Jobs.Deliver(data, contract, stop.Key, now)
	contract.Loaded = false
	if result.Ok and job.Id == "fishing" then
		local record = Jobs.Record(data)
		record.Fish = record.Fish or {}
		-- the power makes the end of the list rare
		local name = Rules.Jobs.Fish[1 + math.floor(math.clamp(random(), 0, 0.999999) ^ 3 * #Rules.Jobs.Fish)]
		result.Fish, result.New = name, record.Fish[name] == nil
		record.Fish[name] = (record.Fish[name] or 0) + 1
	end
	return result
end

function Jobs.Species(data: any): number
	local count = 0
	for _ in Jobs.Record(data).Fish or {} do
		count += 1
	end
	return count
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
