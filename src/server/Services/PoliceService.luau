--!strict
-- PoliceService: the SSPD. Every officer is a player. Shifts, the locker, alarm cards, arrests and the evidence desk;
-- the rules are in Core.Police. Tags in the city map: PoliceDesk (join or end a shift) and EvidenceDesk (hand in cargo).

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Actions = require(Shared.Actions)
local Format = require(Shared.Format)
local Registry = require(Shared.Items.Registry)
local Rules = require(Shared.Rules)
local Police = require(script.Parent.Parent.Core.Police)
local AlarmService = require(script.Parent.AlarmService)
local DataService = require(script.Parent.DataService)
local DownService = require(script.Parent.DownService)
local InventoryService = require(script.Parent.InventoryService)
local Remotes = require(script.Parent.Remotes)
local ShiftService = require(script.Parent.ShiftService)
local SquadService = require(script.Parent.SquadService)
local TravelService = require(script.Parent.TravelService)
local WorldItemService = require(script.Parent.WorldItemService)

local PoliceService = {}

-- Set by the clan service: do these two wear the same tag?
PoliceService.Mates = function(_a: Player, _b: Player): boolean
	return false
end

local ALARM_LIFE = 180
local ARRIVE = 60

local force = Police.New()
PoliceService.Force = force
local offered: { [number]: boolean } = {}
local shotOfficer: { [Player]: number } = {}
local friends: { [string]: boolean } = {}
local serial = 0

local function now(): number
	return workspace:GetServerTimeNow()
end

local function slots(): number
	return Police.Slots(#Players:GetPlayers())
end

local function officers(): { Player }
	local list = {}
	for user in force.Officers do
		local player = Players:GetPlayerByUserId(user)
		if player then
			table.insert(list, player)
		end
	end
	return list
end

local function duty(player: Player)
	local data = DataService.Get(player)
	local shift = force.Officers[player.UserId]
	if not shift or not data then
		Remotes.PatrolState:FireClient(player, "duty", nil)
		return
	end
	local rank, _, nextXP = Police.Rank(data.Police.XP)
	Remotes.PatrolState:FireClient(player, "duty", { Rank = rank, XP = data.Police.XP, Next = nextXP, Earned = shift.XP, Arrests = shift.Arrests, Paid = shift.Paid, Officers = #officers(), Slots = slots() })
end

local function view(player: Player): any
	local held = WorldItemService.Held(player)
	return { Wanted = player:GetAttribute("Wanted"), Cargo = held and held.Item }
end

-- The shift -------------------------------------------------------------------------------

local function enlist(player: Player): boolean
	local data = DataService.Get(player)
	if not data then
		return false
	end
	local result = Police.Enlist(force, data, player.UserId, slots(), now(), view(player))
	if not result.Ok then
		Remotes.Notify:FireClient(player, result.Reason, "error")
		return false
	end
	player:SetAttribute("Role", "Police")
	player:SetAttribute("CriminalLevel", nil)
	InventoryService.Swapped(player)
	DataService.Save(player)
	Remotes.Notify:FireClient(player, "You are on duty. Your own gear waits in the locker.", "success")
	duty(player)
	return true
end

-- Ends the shift and opens the locker. Nothing happens for somebody who is not on duty.
local function discharge(player: Player)
	local data = DataService.Get(player)
	if not data or not (data.Duty or force.Officers[player.UserId]) then
		return
	end
	local result = Police.Discharge(force, data, player.UserId)
	if result.Ok then
		InventoryService.Swapped(player)
		DataService.Save(player)
	end
	if player.Parent == Players then
		Remotes.PatrolState:FireClient(player, "duty", nil)
		if result.Shift then
			Remotes.Notify:FireClient(player, "Shift over: " .. result.Shift.Arrests .. " arrests, " .. result.Shift.XP .. " XP. Your gear is back.", "success")
		end
	end
end

function PoliceService.Desk(player: Player)
	if force.Officers[player.UserId] then
		TravelService.Send(player, "Motel") -- leaving the city ends the shift, so nobody changes sides on the spot
		return
	end
	if player:GetAttribute("Location") ~= "City" or ShiftService.Mode() ~= "Night" or DownService.Is(player) then
		Remotes.Notify:FireClient(player, "The SSPD only recruits during the Night Shift.", "info")
		return
	end
	enlist(player)
end

-- Alarm cards --------------------------------------------------------------------------------

local function dispatch(name: string, at: Vector3, stars: number): string
	serial += 1
	local id = "alarm-" .. serial
	Police.Report(force, id, name, at, stars, now())
	for _, player in officers() do
		Remotes.PatrolState:FireClient(player, "incident", { Id = id, Name = name, Where = at, Stars = stars, Officers = 0 })
	end
	return id
end
PoliceService.Dispatch = dispatch

local function closeIncident(id: string)
	Police.Close(force, id)
	for _, player in officers() do
		Remotes.PatrolState:FireClient(player, "close", { Id = id })
	end
end

-- Arrest ---------------------------------------------------------------------------------------

local function friendKey(a: Player, b: Player): string
	return math.min(a.UserId, b.UserId) .. "-" .. math.max(a.UserId, b.UserId)
end

local function cuffed(officer: Player, suspect: Player, how: any)
	local officerData, data = DataService.Get(officer), DataService.Get(suspect)
	local stars = (suspect:GetAttribute("Wanted") :: number?) or 0
	if not officerData or not data then
		return
	end
	how.Stars = stars
	how.Close = SquadService.Same(officer, suspect) or PoliceService.Mates(officer, suspect) or friends[friendKey(officer, suspect)] == true
	local result = Police.Arrest(force, officer.UserId, officerData, suspect.UserId, data, how, now(), HttpService:GenerateGUID(false))
	if not result.Ok then
		Remotes.Notify:FireClient(officer, result.Reason, "error")
		return
	end
	AlarmService.Clear(suspect)
	suspect:SetAttribute("CriminalLevel", math.max(1, ((suspect:GetAttribute("CriminalLevel") :: number?) or 1) - 1))
	suspect:SetAttribute("Mercy", now() + Rules.Police.Mercy)
	DataService.Refresh(suspect)
	InventoryService.Push(suspect)
	DataService.Save(suspect)
	DataService.Save(officer)
	local count = 0
	for _, entry in result.Taken do
		count += entry.Count
	end
	Remotes.Notify:FireClient(suspect, "Arrested. The SSPD took " .. count .. " stolen goods and " .. Format.Money(result.Cash) .. " Dirty Cash. You are free to go.", "warning")
	Remotes.Notify:FireClient(officer, "Arrest: " .. suspect.DisplayName .. (if result.XP > 0 then "  +" .. result.XP .. " XP" else "  (no XP: same suspect or a friend)"), "success")
	ShiftService.Note(officer, "Arrests", 1)
	duty(officer)
end

-- A criminal who shoots an officer becomes wanted. Called for every hit between players.
function PoliceService.Hit(attacker: Player, target: Player)
	if target:GetAttribute("Role") == "Police" and attacker:GetAttribute("Role") ~= "Police" and os.clock() - (shotOfficer[attacker] or -100) > 30 then
		shotOfficer[attacker] = os.clock()
		AlarmService.Raise(attacker, "officer")
	end
end

-- Stolen cargo at the station -------------------------------------------------------------------

function PoliceService.Evidence(player: Player)
	local data = DataService.Get(player)
	local held = WorldItemService.Held(player)
	if not data or not force.Officers[player.UserId] then
		Remotes.Notify:FireClient(player, "Only officers on duty hand in evidence.", "info")
		return
	elseif not held or Registry.ById[held.Item].Cargo ~= "Stolen" then
		Remotes.Notify:FireClient(player, "Bring stolen cargo here.", "info")
		return
	end
	local from = WorldItemService.CarrierBefore(held.Id)
	local other = if from then Players:GetPlayerByUserId(from) else nil
	local id = WorldItemService.HandIn(player)
	if id then
		local close = other ~= nil and (SquadService.Same(player, other) or PoliceService.Mates(player, other))
		local result = Police.Return(force, player.UserId, data, Registry.ById[id], from, close, now())
		if result.Money > 0 then
			ShiftService.Note(player, "Evidence", 1)
		end
		DataService.Refresh(player)
		DataService.Save(player)
		Remotes.Notify:FireClient(player, if result.Money > 0 then "Evidence logged.  +" .. Format.Money(result.Money) .. ", +" .. result.XP .. " XP" else "Evidence logged. No reward for this one.", "success")
		duty(player)
	end
end

function PoliceService.Act(player: Player, action: any, value: any)
	if action == "respond" or action == "ignore" then
		local result = Police.Respond(force, player.UserId, value, action == "respond")
		if result.Ok then
			local incident = force.Incidents[value]
			for _, officer in officers() do
				Remotes.PatrolState:FireClient(officer, "incident", { Id = value, Name = incident.Name, Where = incident.Where, Stars = incident.Stars, Officers = result.Count, Mine = incident.Responding[officer.UserId] == true, Update = true })
			end
		end
	elseif action == "surrender" then
		DownService.Surrender(player)
	elseif action == "quit" and force.Officers[player.UserId] then
		TravelService.Send(player, "Motel")
	elseif action == "sync" then
		duty(player)
	end
end

local function desk(tag: string, name: string, action: string, title: string, run: (Player) -> ())
	local done: { [Instance]: boolean } = {}
	local function add(part: Instance)
		if not part:IsA("BasePart") or done[part] then
			return
		end
		done[part] = true
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = name
		prompt.ActionText, prompt.ObjectText = action, title
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.MaxActivationDistance = 9
		prompt.RequiresLineOfSight = false
		prompt:SetAttribute("Reach", 9)
		prompt.Parent = part
		CollectionService:AddTag(prompt, "AimPrompt")
		prompt.Triggered:Connect(run)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(function(part)
		task.defer(add, part)
	end)
	for _, part in CollectionService:GetTagged(tag) do
		add(part)
	end
end

local function step()
	local online = {}
	for _, player in Players:GetPlayers() do
		online[player.UserId] = true
	end
	local free = {}
	for _, user in Police.Tidy(force, online, slots(), now()) do
		free[user] = true
		local player = Players:GetPlayerByUserId(user)
		if player and not offered[user] then
			Remotes.Notify:FireClient(player, "A patrol is free. Choose SSPD Patrol on the world map within " .. Rules.Police.Offer .. " seconds.", "success")
		end
	end
	offered = free
	for id, incident in table.clone(force.Incidents) do
		if now() - incident.At > ALARM_LIFE then
			closeIncident(id)
			continue
		end
		for user in table.clone(incident.Responding) do
			local player = Players:GetPlayerByUserId(user)
			local data = player and DataService.Get(player)
			if player and data and player.Character and (Actions.Where(player.Character) - incident.Where).Magnitude <= ARRIVE then
				local xp = Police.Attend(force, data, user, id)
				if xp > 0 then
					Remotes.Notify:FireClient(player, "You are at " .. incident.Name .. ".  +" .. xp .. " XP", "success")
					duty(player)
				end
			end
		end
	end
end

function PoliceService.Start()
	ShiftService.PoliceDuty = function(player: Player, join: boolean?): (boolean, string)
		local data = DataService.Get(player)
		if not data then
			return false, "Your profile is still loading."
		end
		local reason = Police.Refuses(data, view(player))
		if reason then
			return false, reason
		elseif join then
			local answer = Police.Ask(force, player.UserId, slots(), now())
			return answer.Ok, answer.Reason or ""
		elseif Police.Open(force, player.UserId, slots()) then
			return true, ""
		end
		return true, "Every patrol is taken" -- the card stays open: choosing it means standing in line
	end
	DownService.Cuffed = cuffed
	DownService.Cuffing = function(officer: Player, suspect: Player)
		local key = friendKey(officer, suspect)
		if friends[key] == nil then
			local ok, answer = pcall(function()
				return officer:IsFriendsWithAsync(suspect.UserId)
			end)
			friends[key] = ok and answer == true
		end
	end
	table.insert(ShiftService.Entered, function(player: Player, visit: any)
		if visit.Role == "Police" and not enlist(player) then
			task.defer(TravelService.Send, player, "Motel") -- the trip into the city is still being finished
		end
	end)
	table.insert(ShiftService.Left, function(player: Player)
		discharge(player)
		player:SetAttribute("Mercy", nil)
	end)
	table.insert(ShiftService.Shields, function(attacker: Player, victim: Player): boolean
		local police = attacker:GetAttribute("Role") == "Police"
		if police and (victim:GetAttribute("Role") == "Police" or (victim:GetAttribute("Wanted") or 0) < 1) then
			return true -- officers only fire at wanted players
		end
		local time = now()
		return ((attacker:GetAttribute("Mercy") :: number?) or 0) > time or ((victim:GetAttribute("Mercy") :: number?) or 0) > time
	end)
	table.insert(AlarmService.Dispatched, function(name: string, at: Vector3, intruders: { Player })
		local stars = 1
		for _, player in intruders do
			stars = math.max(stars, (player:GetAttribute("Wanted") :: number?) or 1)
		end
		dispatch(name, at, stars)
	end)
	desk("PoliceDesk", "DutyPrompt", "Start or end a shift", "SSPD", PoliceService.Desk)
	desk("EvidenceDesk", "EvidencePrompt", "Hand in evidence", "SSPD", PoliceService.Evidence)
	Remotes.PatrolAction.OnServerEvent:Connect(PoliceService.Act)
	-- a server that stopped in the middle of a shift left the gear in the locker of the save
	DataService.OnLoaded(function(player: Player)
		local data = DataService.Get(player)
		if data and data.Duty then
			Police.Discharge(nil, data, player.UserId)
			InventoryService.Swapped(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		shotOfficer[player] = nil
		Police.Withdraw(force, player.UserId)
	end)
	task.spawn(function()
		while true do
			task.wait(1)
			step()
		end
	end)
end

return PoliceService
