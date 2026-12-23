--!strict
-- SquadService: invitations, ready marks and pings of a squad. The rules are in Core.Squads. Squads live as long as
-- the server; nothing about them is saved.

local Players = game:GetService("Players")

local Squads = require(script.Parent.Parent.Core.Squads)
local Remotes = require(script.Parent.Remotes)
local ShiftService = require(script.Parent.ShiftService)
local TravelService = require(script.Parent.TravelService)

local SquadService = {}

local state = Squads.New()
SquadService.State = state
local pinged: { [Player]: number } = {}

local function view(user: number): any
	local squad = Squads.Get(state, user)
	local members, invites = {}, {}
	if squad then
		for _, id in squad.Members do
			local mate = Players:GetPlayerByUserId(id)
			table.insert(members, { UserId = id, Name = if mate then mate.DisplayName else "Player", Leader = squad.Leader == id, Ready = squad.Ready[id] == true })
		end
	end
	for from, till in state.Invites[user] or {} do
		local other = Players:GetPlayerByUserId(from)
		if other and till > os.clock() then
			table.insert(invites, { From = from, Name = other.DisplayName, Seconds = till - os.clock() })
		end
	end
	return { Members = members, Invites = invites, Me = user }
end

local function push(user: number)
	local player = Players:GetPlayerByUserId(user)
	if player then
		player:SetAttribute("Squad", if Squads.Get(state, user) then Squads.Get(state, user).Id else nil)
		Remotes.CrewState:FireClient(player, "squad", view(user))
	end
end

local function pushAll(squad: any, extra: number?)
	for _, user in if squad then squad.Members else {} do
		push(user)
	end
	if extra then
		push(extra)
	end
end

function SquadService.Same(a: Player, b: Player): boolean
	return Squads.Same(state, a.UserId, b.UserId)
end

function SquadService.Mates(player: Player): { Player }
	local list = {}
	local squad = Squads.Get(state, player.UserId)
	for _, user in if squad then squad.Members else {} do
		local mate = Players:GetPlayerByUserId(user)
		if mate and mate ~= player then
			table.insert(list, mate)
		end
	end
	return list
end

function SquadService.Act(player: Player, action: any, a: any, b: any)
	local user = player.UserId
	local result: any = nil
	if action == "invite" then
		local other = if typeof(a) == "number" then Players:GetPlayerByUserId(a) else nil
		if not other then
			return
		end
		result = Squads.Invite(state, user, other.UserId, os.clock())
		if result.Ok then
			push(other.UserId)
			Remotes.Notify:FireClient(other, player.DisplayName .. " invites you to a squad.", "info")
			Remotes.Notify:FireClient(player, "Invitation sent to " .. other.DisplayName .. ".", "info")
		end
	elseif action == "answer" then
		result = Squads.Answer(state, user, a, b, os.clock())
		if result.Joined then
			pushAll(result.Squad)
		end
		push(user)
	elseif action == "leave" then
		pushAll(Squads.Leave(state, user), user)
	elseif action == "kick" then
		result = Squads.Kick(state, user, a)
		if result.Ok then
			pushAll(result.Squad, a)
			push(user)
		end
	elseif action == "ready" then
		Squads.Ready(state, user, a)
		pushAll(Squads.Get(state, user))
	elseif action == "ping" then
		local character = player.Character
		if typeof(a) ~= "Vector3" or a ~= a or not character or (a - character:GetPivot().Position).Magnitude > 1000 or os.clock() - (pinged[player] or 0) < 1 then
			return
		end
		pinged[player] = os.clock()
		for _, mate in SquadService.Mates(player) do
			Remotes.CrewState:FireClient(mate, "ping", { At = a, Name = player.DisplayName })
		end
		Remotes.CrewState:FireClient(player, "ping", { At = a, Name = player.DisplayName })
	elseif action == "sync" then
		push(user)
	end
	if result and not result.Ok then
		Remotes.Notify:FireClient(player, result.Reason, "error")
	end
end

function SquadService.Start()
	TravelService.Party = function(player: Player): { Player }
		local list = {}
		for _, user in Squads.Party(state, player.UserId) do
			local member = Players:GetPlayerByUserId(user)
			if member then
				table.insert(list, member)
				Squads.Ready(state, user, false) -- one yes is good for one trip
			end
		end
		task.defer(pushAll, Squads.Get(state, player.UserId))
		return list
	end
	table.insert(ShiftService.Shields, SquadService.Same)
	Remotes.CrewAction.OnServerEvent:Connect(function(player: Player, kind: any, ...: any)
		if kind == "squad" then
			SquadService.Act(player, ...)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		pinged[player] = nil
		pushAll(Squads.Forget(state, player.UserId))
	end)
end

return SquadService
