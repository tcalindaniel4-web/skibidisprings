--!strict
-- Missions: three goals a day, three a week and achievements that count once per account. Which goals somebody gets
-- depends only on the account and the date, so a new session never rolls again. Pure: works on plain data; the caller
-- hands out the season XP of everything Count returns.

local Rules = require(game:GetService("ReplicatedStorage").Shared.Rules)

local Missions = {}
local DAY = 86400

Missions.ById = {} :: { [string]: any }
for _, set in { Rules.Missions.Daily, Rules.Missions.Weekly } do
	for _, group in set.Groups do
		for _, mission in set[group] do
			Missions.ById[mission.Id] = mission
		end
	end
end

function Missions.Day(now: number): number
	return now // DAY
end

-- Weeks begin on Monday, 00:00 UTC. Day 0 was a Thursday.
function Missions.Week(now: number): number
	return (now // DAY + 3) // 7
end

function Missions.Ends(now: number): (number, number)
	return (Missions.Day(now) + 1) * DAY, ((Missions.Week(now) + 1) * 7 - 3) * DAY
end

local function choose(data: any, list: { any }, random: Random, used: { [string]: boolean }): any?
	local open = {}
	for _, mission in list do
		if not used[mission.Id] and (mission.Level or 0) <= (data.SettlementLevel or 0) then
			table.insert(open, mission)
		end
	end
	return if #open > 0 then open[random:NextInteger(1, #open)] else nil
end

local function draw(data: any, set: any, user: number, period: number): { any }
	local random = Random.new((user % 1000003) * 31 + period * 7919)
	local picked, used = {}, {}
	for _, group in set.Groups do
		local mission = choose(data, set[group], random, used)
		if mission then
			used[mission.Id] = true
			table.insert(picked, { Id = mission.Id, Have = 0 })
		end
	end
	return picked
end

-- The goals of today and of this week. A clock that runs backwards never brings new ones.
function Missions.Of(data: any, user: number, now: number): any
	local record = data.Missions
	if not record then
		record = { Day = -1, Week = -1, Daily = {}, Weekly = {}, Total = {}, Seen = {}, Got = {} }
		data.Missions = record
	end
	if Missions.Day(now) > record.Day then
		record.Day, record.Daily = Missions.Day(now), draw(data, Rules.Missions.Daily, user, Missions.Day(now))
		record.DaySwap, record.Bonus = nil, nil
	end
	if Missions.Week(now) > record.Week then
		record.Week, record.Weekly = Missions.Week(now), draw(data, Rules.Missions.Weekly, user, Missions.Week(now))
		record.WeekSwap, record.WeekSeen = nil, nil
	end
	return record
end

local function award(done: { any }, mission: any, kind: string)
	table.insert(done, { Id = mission.Id, Name = mission.Name, XP = mission.XP, Kind = kind })
end

-- Achievements that look at the account itself, not at a counter.
local states: { [string]: (any) -> number } = {
	Title = function(data)
		return data.SettlementLevel or 0
	end,
	Wealth = function(data)
		return (data.Money or 0) + (data.Bank or 0)
	end,
	Rebirths = function(data)
		return data.Rebirths or 0
	end,
	Found = function(data)
		local count = 0
		for _ in data.Index or {} do
			count += 1
		end
		return count
	end,
}

-- How far an achievement is.
function Missions.Progress(data: any, entry: any): number
	local record = data.Missions
	if states[entry.Goal] then
		return states[entry.Goal](data)
	elseif not record then
		return 0
	elseif entry.Distinct then
		local count = 0
		for _ in record.Seen[entry.Goal] or {} do
			count += 1
		end
		return count
	end
	return record.Total[entry.Goal] or 0
end

function Missions.Achieve(data: any, now: number): { any }
	local record, done = data.Missions, {}
	if record then
		for _, entry in Rules.Achievements do
			if not record.Got[entry.Id] and Missions.Progress(data, entry) >= entry.Count then
				record.Got[entry.Id] = now
				award(done, entry, "Achievement")
			end
		end
	end
	return done
end

-- Counts something the player did. what: the name of the thing for goals that want different ones ("bank", "casino").
-- Returns everything that is finished by this step, each with its XP.
function Missions.Count(data: any, user: number, now: number, goal: string, amount: number, what: string?): { any }
	local record, done = Missions.Of(data, user, now), {}
	if amount ~= amount or amount <= 0 then
		return done
	end
	record.Total[goal] = (record.Total[goal] or 0) + amount
	local fresh = true
	if what then
		record.Seen[goal] = record.Seen[goal] or {}
		record.Seen[goal][what] = true
		record.WeekSeen = record.WeekSeen or {}
		fresh = not record.WeekSeen[goal .. ":" .. what]
		record.WeekSeen[goal .. ":" .. what] = true
	end
	for _, period in { "Daily", "Weekly" } do
		for _, entry in record[period] do
			local mission = Missions.ById[entry.Id]
			if mission and mission.Goal == goal and not entry.Done then
				if mission.Distinct then
					entry.Have += if fresh then 1 else 0
				else
					entry.Have = math.min(mission.Count, entry.Have + amount)
				end
				if entry.Have >= mission.Count then
					entry.Done = true
					award(done, mission, period)
				end
			end
		end
	end
	if not record.Bonus and #record.Daily > 0 then
		local all = true
		for _, entry in record.Daily do
			all = all and entry.Done == true
		end
		if all then
			record.Bonus = true
			table.insert(done, { Id = "bonus", Name = "All three daily missions", XP = Rules.Missions.Bonus, Kind = "Bonus" })
		end
	end
	for _, entry in Missions.Achieve(data, now) do
		table.insert(done, entry)
	end
	return done
end

-- One free swap a day and one a week: a goal that does not fit how somebody plays becomes a calm one.
function Missions.Swap(data: any, user: number, now: number, id: any): any
	local record = Missions.Of(data, user, now)
	for _, period in { { "Daily", "DaySwap" }, { "Weekly", "WeekSwap" } } do
		local set, used = Rules.Missions[period[1]], {}
		for _, entry in record[period[1]] do
			used[entry.Id] = true
		end
		for index, entry in record[period[1]] do
			if entry.Id == id then
				if entry.Done then
					return { Ok = false, Reason = "This mission is already finished." }
				elseif record[period[2]] then
					return { Ok = false, Reason = "You have used the free swap." }
				end
				local random = Random.new((user % 1000003) * 17 + now // DAY * 104729 + index)
				local other = choose(data, set.Calm, random, used) or choose(data, set.Any or set.Team, random, used)
				if not other then
					return { Ok = false, Reason = "There is no other mission right now." }
				end
				record[period[2]] = true
				record[period[1]][index] = { Id = other.Id, Have = 0 }
				return { Ok = true, Id = other.Id }
			end
		end
	end
	return { Ok = false, Reason = "This mission has changed." }
end

-- Writes an item into the collection of the account. True when it is new.
function Missions.Discover(data: any, id: string): boolean
	data.Index = data.Index or {}
	if data.Index[id] then
		return false
	end
	data.Index[id] = true
	return true
end

return Missions
