--!strict
-- Shift: Day Shift and Night Shift. A city keeps one shift for as long as anybody is in it, so nobody's rules change
-- in the middle of a visit. The server decides the shift; a client can only ask. Pure: no players, no world.

local Rules = require(game:GetService("ReplicatedStorage").Shared.Rules)

local Shift = {}

export type City = { Mode: string?, Visits: { [number]: any }, Next: number }

function Shift.New(): City
	return { Mode = nil, Visits = {}, Next = 0 }
end

local function no(why: string, reason: string): any
	return { Ok = false, Why = why, Reason = reason }
end

-- Is this allowed in the city right now? Unknown things and an empty city allow nothing.
function Shift.Allows(mode: string?, action: string): boolean
	local rules = if mode then Rules.Modes[mode] else nil
	return rules ~= nil and rules[action] == true
end

function Shift.Count(city: City): number
	local count = 0
	for _ in city.Visits do
		count += 1
	end
	return count
end

-- What a request to enter leads to: Enter here, Transfer to a city with that shift, or a refusal.
function Shift.Ask(city: City, mode: any, role: any, squad: any): any
	local rules = if typeof(mode) == "string" then Rules.Modes[mode] else nil
	if not rules then
		return no("Mode", "Choose the Day Shift or the Night Shift.")
	end
	if role ~= "Citizen" and role ~= "Criminal" and role ~= "Police" then
		return no("Role", "Choose what you want to do in the city.")
	end
	if mode == "Day" and role ~= "Citizen" then
		return no("Role", "Everybody works a normal job during the Day Shift.")
	end
	if mode == "Night" and role == "Citizen" then
		role = "Criminal"
	end
	if role == "Police" and not rules.Police then
		return no("Role", "The police force only recruits for the Night Shift.")
	end
	if typeof(squad) ~= "number" or squad < 1 or squad > Rules.Squad.Max or squad % 1 ~= 0 then
		return no("Squad", "A squad has one to " .. Rules.Squad.Max .. " members.")
	end
	return { Ok = true, Go = if city.Mode == nil or city.Mode == mode then "Enter" else "Transfer", Mode = mode, Role = role, Squad = squad }
end

-- Starts a visit. The first visitor of an empty city sets its shift.
function Shift.Enter(city: City, user: number, answer: any, now: number): any
	if city.Visits[user] then
		return no("Inside", "You are already in the city.")
	elseif not answer.Ok or answer.Go ~= "Enter" or (city.Mode ~= nil and city.Mode ~= answer.Mode) then
		return no("Mode", "This city runs the other shift.")
	end
	city.Mode = answer.Mode
	city.Next += 1
	local visit = {
		Id = city.Next, Role = answer.Role, Squad = answer.Squad, At = now, Mode = answer.Mode,
		Loot = 0, Sold = 0, Jobs = 0, Earned = 0, XP = 0, Alarms = 0, Heists = 0, Downs = 0, Epic = 0,
	}
	city.Visits[user] = visit
	return { Ok = true, Visit = visit }
end

-- Adds to the summary of the running visit.
function Shift.Note(city: City, user: number, key: string, amount: number)
	local visit = city.Visits[user]
	if visit and typeof(visit[key]) == "number" then
		visit[key] += amount
	end
end

-- Criminal XP of one event in the visit note. Nobody has to be seen: a quiet robbery counts as well.
function Shift.Crime(key: string, amount: number): number
	if key == "Loot" then
		return math.min(Rules.Crime.Most, amount // Rules.Crime.Loot)
	elseif key == "Alarms" or key == "Heists" then
		return Rules.Crime[key] * amount
	end
	return 0
end

-- Adds criminal XP. Returns the new level and the XP inside it.
function Shift.Climb(level: number, xp: number, gain: number, most: number): (number, number)
	xp += gain
	while level < most and xp >= Rules.Crime.Need[level] do
		xp -= Rules.Crime.Need[level]
		level += 1
	end
	return level, if level >= most then 0 else xp
end

-- Ends a visit and returns its summary. Leaving twice gives nothing the second time.
function Shift.Leave(city: City, user: number, now: number): any?
	local visit = city.Visits[user]
	if not visit then
		return nil
	end
	city.Visits[user] = nil
	if next(city.Visits) == nil then
		city.Mode = nil
	end
	visit.Seconds = math.max(0, now - visit.At)
	return visit
end

-- Travel between servers --------------------------------------------------------------
-- The ticket is only a note about where the player wants to go. Money and items never travel with it: they stay in
-- the profile, which is saved before the teleport and owned by one server at a time.

local LIFE = 120

function Shift.Depart(data: any, place: string, answer: any, now: number, id: string): any
	if data.Ticket and now - data.Ticket.At < LIFE then
		return no("Busy", "You are already travelling.")
	end
	data.Ticket = { Id = id, Place = place, Mode = answer.Mode, Role = answer.Role, Squad = answer.Squad, At = now }
	return { Ok = true, Ticket = data.Ticket }
end

-- Reads the ticket once on arrival. A late, foreign or used ticket is thrown away and the player starts at home.
function Shift.Arrive(data: any, id: any, now: number): any
	local ticket = data.Ticket
	data.Ticket = nil
	if not ticket or ticket.Id ~= id then
		return no("Ticket", "Your trip could not be found. You are back home.")
	elseif now - ticket.At > LIFE then
		return no("Late", "The trip took too long. You are back home.")
	end
	return { Ok = true, Place = ticket.Place, Mode = ticket.Mode, Role = ticket.Role, Squad = ticket.Squad }
end

-- The teleport did not happen: the player stays where they are with everything they have.
function Shift.Stay(data: any)
	data.Ticket = nil
end

return Shift
