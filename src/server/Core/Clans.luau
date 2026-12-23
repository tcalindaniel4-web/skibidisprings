--!strict
-- Clans: the shared record of a clan and what its members may do. A clan is one table; a service loads it, lets one of
-- these functions change it and saves it in the same step. Money given to the treasury belongs to the clan for good:
-- it pays for clan levels and never comes back as anybody's cash. Pure: works on plain data.

local Shared = game:GetService("ReplicatedStorage").Shared
local Format = require(Shared.Format)
local Rules = require(Shared.Rules)

local Clans = {}

Clans.Logos = { "Flamingo", "Shark", "Crown", "Palm", "Goose", "Skull Donut", "Lightning", "Capybara", "Cactus", "Dice", "Moon", "Rocket" }
Clans.Colors = { "FF3D7F", "22D3EE", "A855F7", "F6C445", "34D399", "F97316", "3B82F6", "EF4444" }

local RANK: { [string]: number } = {}
for index, name in Rules.Clan.Ranks do
	RANK[name] = index
end

local function no(why: string, reason: string): any
	return { Ok = false, Why = why, Reason = reason }
end

local function write(clan: any, now: number, text: string)
	table.insert(clan.Log, { At = now, Text = text })
	if #clan.Log > Rules.Clan.Log then
		table.remove(clan.Log, 1)
	end
end

function Clans.Count(clan: any): number
	local count = 0
	for _ in clan.Members do
		count += 1
	end
	return count
end

function Clans.Level(clan: any): number
	return clan.Level
end

function Clans.Cap(clan: any): number
	return Rules.Clan.Members[clan.Level]
end

function Clans.Rank(clan: any, user: number): number
	local member = clan.Members[tostring(user)]
	return if member then RANK[member.Rank] else 0
end

-- Names and tags: letters, digits and single spaces. The service also sends them through the text filter.
function Clans.Clean(name: any, tag: any): (string?, string?, string?)
	if typeof(name) ~= "string" or typeof(tag) ~= "string" then
		return nil, nil, "A clan needs a name and a tag."
	end
	local clean = string.gsub(string.gsub(name, "%s+", " "), "^%s*(.-)%s*$", "%1")
	local short = string.upper(tag)
	if #clean < 3 or #clean > 20 or string.find(clean, "[^%w ]") then
		return nil, nil, "The name needs 3 to 20 letters or digits."
	elseif #short < 2 or #short > 4 or string.find(short, "%W") then
		return nil, nil, "The tag needs 2 to 4 letters or digits."
	end
	return clean, short, nil
end

function Clans.CanFound(data: any): any
	if data.Clan then
		return no("Member", "Leave your clan first.")
	elseif (data.SettlementLevel or 0) < Rules.Clan.Level then
		return no("Level", "Needs Settlement level " .. Rules.Clan.Level .. ".")
	elseif data.Money < Rules.Clan.Cost then
		return no("Money", "Founding a clan costs " .. Format.Money(Rules.Clan.Cost) .. ".")
	end
	return { Ok = true }
end

function Clans.Found(id: string, name: string, tag: string, logo: any, color: any, user: number, player: string, now: number): any
	local clan = {
		Id = id, Name = name, Tag = tag, Logo = if table.find(Clans.Logos, logo) then logo else Clans.Logos[1], Color = if table.find(Clans.Colors, color) then color else Clans.Colors[1],
		Level = 1, XP = 0, Treasury = 0, Given = {}, Members = {}, Invites = {}, Log = {}, Week = 0, Missions = {}, Ops = {}, Made = now,
	}
	clan.Members[tostring(user)] = { Name = player, Rank = "Founder", Since = now, XP = 0 }
	write(clan, now, player .. " founded the clan.")
	return clan
end

-- Members ----------------------------------------------------------------------------------

function Clans.Invite(clan: any, by: number, user: number, player: string, now: number): any
	if Clans.Rank(clan, by) < RANK.Officer then
		return no("Rank", "Officers and above can invite.")
	elseif clan.Members[tostring(user)] then
		return no("Member", "This player is already in the clan.")
	end
	for key, till in clan.Invites do
		if now > till then
			clan.Invites[key] = nil
		end
	end
	if Clans.Count(clan) >= Clans.Cap(clan) then
		return no("Full", "The clan is full.")
	end
	clan.Invites[tostring(user)] = now + Rules.Clan.Invite
	write(clan, now, clan.Members[tostring(by)].Name .. " invited " .. player .. ".")
	return { Ok = true }
end

-- The place is counted when somebody accepts, so two players can never take the last one.
function Clans.Accept(clan: any, user: number, player: string, now: number): any
	local key = tostring(user)
	local till = clan.Invites[key]
	if clan.Members[key] then
		return no("Member", "You are already in this clan.")
	elseif not till then
		return no("Gone", "This invitation is no longer open.")
	elseif now > till then
		clan.Invites[key] = nil
		return no("Late", "The invitation has expired.")
	elseif Clans.Count(clan) >= Clans.Cap(clan) then
		return no("Full", "The clan is full.")
	end
	clan.Invites[key] = nil
	clan.Members[key] = { Name = player, Rank = "Recruit", Since = now, XP = 0 }
	write(clan, now, player .. " joined the clan.")
	return { Ok = true }
end

-- The founder has to hand the clan over first, unless nobody else is left: then the clan is closed.
function Clans.Leave(clan: any, user: number, now: number): any
	local key = tostring(user)
	local member = clan.Members[key]
	if not member then
		return no("Member", "You are not in this clan.")
	end
	if member.Rank == "Founder" and Clans.Count(clan) > 1 then
		return no("Founder", "Make somebody else the founder first.")
	end
	clan.Members[key] = nil
	write(clan, now, member.Name .. " left the clan.")
	if Clans.Count(clan) == 0 then
		clan.Closed = now
	end
	return { Ok = true, Closed = clan.Closed ~= nil }
end

function Clans.Kick(clan: any, by: number, user: any, now: number): any
	local member = clan.Members[tostring(user)]
	if not member or by == user then
		return no("Member", "This player is not in the clan.")
	elseif Clans.Rank(clan, by) < RANK.Officer or Clans.Rank(clan, by) <= RANK[member.Rank] then
		return no("Rank", "Your rank is not high enough.")
	end
	clan.Members[tostring(user)] = nil
	write(clan, now, clan.Members[tostring(by)].Name .. " removed " .. member.Name .. ".")
	return { Ok = true }
end

-- Up to one rank below your own. Co-Leaders are named by the founder.
function Clans.SetRank(clan: any, by: number, user: any, rank: any, now: number): any
	local member = clan.Members[tostring(user)]
	local goal = if typeof(rank) == "string" then RANK[rank] else nil
	if not member or by == user or not goal or rank == "Founder" then
		return no("Member", "This rank cannot be given.")
	elseif Clans.Rank(clan, by) < RANK["Co-Leader"] or goal >= Clans.Rank(clan, by) or RANK[member.Rank] >= Clans.Rank(clan, by) then
		return no("Rank", "Your rank is not high enough.")
	end
	member.Rank = rank
	write(clan, now, member.Name .. " is now " .. rank .. ".")
	return { Ok = true }
end

function Clans.Transfer(clan: any, by: number, user: any, now: number): any
	local member = clan.Members[tostring(user)]
	if Clans.Rank(clan, by) ~= RANK.Founder or not member or by == user then
		return no("Rank", "Only the founder can hand the clan over to a member.")
	end
	clan.Members[tostring(by)].Rank = "Co-Leader"
	member.Rank = "Founder"
	write(clan, now, member.Name .. " is the new founder.")
	return { Ok = true }
end

-- Treasury -----------------------------------------------------------------------------------

local function seen(clan: any, op: any): boolean
	return typeof(op) == "string" and table.find(clan.Ops, op) ~= nil
end

local function keep(clan: any, op: any)
	if typeof(op) == "string" then
		table.insert(clan.Ops, op)
		if #clan.Ops > 40 then
			table.remove(clan.Ops, 1)
		end
	end
end

-- The clan side of a donation. The money has already left the member's account under the same request id.
function Clans.Receive(clan: any, user: number, amount: number, now: number, op: string): any
	local member = clan.Members[tostring(user)]
	if not member then
		return no("Member", "You are not in this clan.")
	elseif seen(clan, op) then
		return { Ok = true, Again = true }
	end
	keep(clan, op)
	clan.Treasury += amount
	clan.Given[tostring(user)] = (clan.Given[tostring(user)] or 0) + amount
	write(clan, now, member.Name .. " gave " .. Format.Money(amount) .. ".")
	return { Ok = true }
end

-- Levels need clan XP and money from the treasury.
function Clans.Upgrade(clan: any, by: number, level: any, now: number): any
	if Clans.Rank(clan, by) < RANK["Co-Leader"] then
		return no("Rank", "Your rank is not high enough.")
	elseif level ~= clan.Level + 1 then
		return no("Level", "The clan level has changed. Look again.")
	elseif level > #Rules.Clan.Members then
		return no("Max", "The clan has reached the highest level.")
	elseif clan.XP < Rules.Clan.XP[level] then
		return no("XP", "The clan needs " .. Rules.Clan.XP[level] .. " XP.")
	elseif clan.Treasury < Rules.Clan.Upgrade[level] then
		return no("Money", "The treasury needs " .. Format.Money(Rules.Clan.Upgrade[level]) .. ".")
	end
	clan.Treasury -= Rules.Clan.Upgrade[level]
	clan.Level = level
	write(clan, now, "The clan reached level " .. level .. ".")
	return { Ok = true, Level = level }
end

-- XP and missions ------------------------------------------------------------------------------

function Clans.Earn(clan: any, user: number, xp: number)
	local member = clan.Members[tostring(user)]
	if member and xp > 0 then
		member.XP += math.floor(xp)
		clan.XP += math.floor(xp)
	end
end

-- Counts towards the missions of this week. Returns the missions finished by this step.
function Clans.Progress(clan: any, user: number, kind: string, amount: number, now: number): { string }
	local week = now // (7 * 86400)
	if clan.Week ~= week then
		clan.Week = week
		clan.Missions = {}
	end
	local done = {}
	if clan.Members[tostring(user)] then
		for _, mission in Rules.Clan.Missions do
			if mission.Id == kind then
				local before = clan.Missions[kind] or 0
				clan.Missions[kind] = math.min(mission.Count, before + math.max(0, amount))
				if before < mission.Count and clan.Missions[kind] >= mission.Count then
					Clans.Earn(clan, user, mission.XP)
					write(clan, now, "Mission complete: " .. mission.Name .. ".")
					table.insert(done, mission.Name)
				end
			end
		end
	end
	return done
end

return Clans
