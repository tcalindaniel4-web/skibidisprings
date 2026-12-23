--!strict
-- Season: the Battle Pass of an account. XP comes from playing, every reward is written into a ledger by season, level
-- and lane, so it can be claimed once and a Rebirth never fills it up again. Pure: works on plain data.

local Shared = game:GetService("ReplicatedStorage").Shared
local Rules = require(Shared.Rules)
local Rewards = require(Shared.SeasonRewards)
local Ops = require(script.Parent.Ops)

local Season = {}

-- The record of the running season. The first small season (five rewards) counts as the first five free levels.
function Season.Of(data: any): any
	local record = data.Season
	if not record or record.Id ~= Rules.Season.Id then
		record = { Id = Rules.Season.Id, XP = 0, Claims = {}, Past = record and record.Id }
		local old = data.Season01
		if old and Rules.Season.Id == "S1" and not record.Past then
			record.XP = old.XP or 0
			for level = 1, old.Claimed or 0 do
				record.Claims["S1:" .. level .. ":Free"] = true
			end
		end
		data.Season = record
	end
	return record
end

function Season.Need(level: number): number
	-- the sum of XP + Grow x (n - 1) for the levels up to this one
	return level * Rules.Season.XP + Rules.Season.Grow * level * (level - 1) // 2
end

function Season.Level(xp: number): number
	local level = 0
	while level < Rules.Season.Levels and xp >= Season.Need(level + 1) do
		level += 1
	end
	return level
end

function Season.Premium(data: any): boolean
	return data.Pass ~= nil and data.Pass[Rules.Season.Id] == true
end

-- Returns the new level when the XP opened one.
function Season.Add(data: any, amount: number): number?
	local record = Season.Of(data)
	local before = Season.Level(record.XP)
	record.XP = math.min(Season.Need(Rules.Season.Levels), record.XP + math.max(0, math.floor(amount)))
	local after = Season.Level(record.XP)
	return if after > before then after else nil
end

local function key(level: number, lane: string): string
	return Rules.Season.Id .. ":" .. level .. ":" .. lane
end

function Season.State(data: any, level: number, lane: string): string
	local record = Season.Of(data)
	if not Rewards.Get(level, lane) then
		return "None"
	elseif record.Claims[key(level, lane)] then
		return "Claimed"
	elseif lane == "Premium" and not Season.Premium(data) then
		return "Premium"
	elseif Season.Level(record.XP) < level then
		return "Locked"
	end
	return "Ready"
end

-- give(reward) hands the reward over and answers whether it worked; only then is it written down.
function Season.Claim(data: any, level: any, lane: any, give: (any) -> (boolean, string?), op: any): any
	local seen = Ops.Seen(data, op, "season")
	if seen then
		return seen
	end
	if typeof(level) ~= "number" or level % 1 ~= 0 or (lane ~= "Free" and lane ~= "Premium") then
		return { Ok = false, Why = "Level", Reason = "This reward does not exist." }
	end
	local state = Season.State(data, level, lane)
	if state ~= "Ready" then
		return { Ok = false, Why = state, Reason = if state == "Claimed" then "You already have this reward." else "This reward is still locked." }
	end
	local record = Season.Of(data)
	record.Claims[key(level, lane)] = true
	local good, reason = give(Rewards.Get(level, lane))
	if not good then
		record.Claims[key(level, lane)] = nil
		return { Ok = false, Why = "Full", Reason = reason or "There is no room for this reward." }
	end
	return Ops.Keep(data, op, { Ok = true, Level = level, Lane = lane }, "season")
end

-- Everything that is open. Stops at nothing: what does not fit stays open.
function Season.ClaimAll(data: any, give: (any) -> (boolean, string?)): (number, string?)
	local count, problem = 0, nil
	for level = 1, Season.Level(Season.Of(data).XP) do
		for _, lane in { "Free", "Premium" } do
			if Season.State(data, level, lane) == "Ready" then
				local result = Season.Claim(data, level, lane, give, nil)
				if result.Ok then
					count += 1
				else
					problem = result.Reason
				end
			end
		end
	end
	return count, problem
end

return Season
