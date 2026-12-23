--!strict
-- Squads: one to four players who agreed to play together. Everybody joins by accepting an invitation and travels only
-- when they are ready. Pure: users are numbers.

local Rules = require(game:GetService("ReplicatedStorage").Shared.Rules)

local Squads = {}

export type State = { Of: { [number]: any }, Invites: { [number]: { [number]: number } }, Next: number }

function Squads.New(): State
	return { Of = {}, Invites = {}, Next = 0 }
end

local function no(why: string, reason: string): any
	return { Ok = false, Why = why, Reason = reason }
end

function Squads.Get(state: State, user: number): any
	return state.Of[user]
end

function Squads.Size(state: State, user: number): number
	local squad = state.Of[user]
	return if squad then #squad.Members else 1
end

function Squads.Same(state: State, a: number, b: number): boolean
	return a ~= b and state.Of[a] ~= nil and state.Of[a] == state.Of[b]
end

function Squads.Invite(state: State, from: number, to: number, now: number): any
	local squad = state.Of[from]
	if from == to then
		return no("Self", "You cannot invite yourself.")
	elseif state.Of[to] then
		return no("Taken", "This player is already in a squad.")
	elseif squad and squad.Leader ~= from then
		return no("Leader", "Only the squad leader can invite.")
	elseif squad and #squad.Members >= Rules.Squad.Max then
		return no("Full", "The squad is full.")
	end
	local mine = state.Invites[to]
	if mine and mine[from] and now < mine[from] then
		return no("Open", "This player has not answered yet.")
	end
	mine = mine or {}
	mine[from] = now + Rules.Squad.Invite
	state.Invites[to] = mine
	return { Ok = true, Until = mine[from] }
end

function Squads.Answer(state: State, user: number, from: any, yes: any, now: number): any
	local mine = state.Invites[user]
	local till = mine and typeof(from) == "number" and mine[from]
	if not till then
		return no("Gone", "This invitation is no longer open.")
	end
	mine[from] = nil
	if yes ~= true then
		return { Ok = true, Joined = false }
	elseif now > till then
		return no("Late", "The invitation has expired.")
	elseif state.Of[user] then
		return no("Taken", "Leave your squad first.")
	end
	local squad = state.Of[from]
	if squad and (squad.Leader ~= from or #squad.Members >= Rules.Squad.Max) then
		return no("Full", "The squad is full.")
	end
	if not squad then
		state.Next += 1
		squad = { Id = state.Next, Leader = from, Members = { from }, Ready = {} }
		state.Of[from] = squad
	end
	table.insert(squad.Members, user)
	state.Of[user] = squad
	return { Ok = true, Joined = true, Squad = squad }
end

-- Leaving hands the lead to the member who joined first. A squad of one is no squad.
function Squads.Leave(state: State, user: number): any
	local squad = state.Of[user]
	if not squad then
		return nil
	end
	table.remove(squad.Members, table.find(squad.Members, user) :: number)
	state.Of[user], squad.Ready[user] = nil, nil
	if #squad.Members < 2 then
		for _, last in squad.Members do
			state.Of[last] = nil
		end
	elseif squad.Leader == user then
		squad.Leader = squad.Members[1]
	end
	return squad
end

function Squads.Kick(state: State, leader: number, user: any): any
	local squad = state.Of[leader]
	if not squad or squad.Leader ~= leader or user == leader or state.Of[user] ~= squad then
		return no("Leader", "Only the squad leader can do that.")
	end
	Squads.Leave(state, user)
	return { Ok = true, Squad = squad }
end

function Squads.Ready(state: State, user: number, ready: any): boolean
	local squad = state.Of[user]
	if squad then
		squad.Ready[user] = if ready == true then true else nil
	end
	return squad ~= nil
end

-- Who travels when the leader presses the button: the leader and everybody who said ready. Nobody is dragged along.
function Squads.Party(state: State, leader: number): { number }
	local squad = state.Of[leader]
	if not squad or squad.Leader ~= leader then
		return { leader }
	end
	local list = {}
	for _, user in squad.Members do
		if user == leader or squad.Ready[user] then
			table.insert(list, user)
		end
	end
	return list
end

-- A player left the game.
function Squads.Forget(state: State, user: number): any
	state.Invites[user] = nil
	for _, mine in state.Invites do
		mine[user] = nil
	end
	return Squads.Leave(state, user)
end

return Squads
