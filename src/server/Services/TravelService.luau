--!strict
-- TravelService: moves players between Triple T Motel, Skibidi Springs and their Settlement.
-- Exit gates open the world map; the client picks a destination; the server checks it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(script.Parent.Remotes)
local DataService = require(script.Parent.DataService)
local WorldBuilder = require(script.Parent.WorldBuilder)

local TravelService = {}

-- A service can send its players to a better place than the map's spawn: Arrivals[map](player) -> CFrame?
TravelService.Arrivals = {} :: { [string]: (Player) -> CFrame? }

local mapOpenedAt: { [Player]: number } = {}

local SQUAD_MODES = { Solo = true, Duo = true, Trio = true }
local AVAILABLE_MODES = Config.SquadModesAvailable

local function homeFor(player: Player): string
	local data = DataService.Get(player)
	if data and data.SettlementLevel >= 1 then
		return "Settlement"
	end
	return "Motel"
end

local function moveCharacter(player: Player, destination: string)
	local character = player.Character
	if character then
		local arrival = TravelService.Arrivals[destination]
		character:PivotTo((arrival and arrival(player)) or WorldBuilder.GetSpawnCFrame(destination))
	end
end

local function setLocation(player: Player, destination: string, mode: string?)
	player:SetAttribute("Location", destination)
	if destination == "City" then
		player:SetAttribute("Role", "Civil")
		player:SetAttribute("CriminalLevel", Config.CriminalStartLevel[mode or "Solo"])
		player:SetAttribute("CriminalStartLevel", Config.CriminalStartLevel[mode or "Solo"])
		player:SetAttribute("CriminalXP", 0)
	else
		player:SetAttribute("Role", nil)
		player:SetAttribute("CriminalLevel", nil)
		player:SetAttribute("CriminalStartLevel", nil)
		player:SetAttribute("CriminalXP", nil)
	end
	moveCharacter(player, destination)
end

-- For other services: moves a player to a map at once (a respawn, the end of a shift).
TravelService.Send = setLocation

local function onTravel(player: Player, destination: unknown, mode: unknown)
	-- Only accept travel shortly after the server itself opened the map for this player.
	local openedAt = mapOpenedAt[player]
	if not openedAt or os.clock() - openedAt > Config.TravelWindow then
		return
	end
	if typeof(destination) ~= "string" or not Config.Locations[destination] then
		return
	end
	if destination == player:GetAttribute("Location") then
		Remotes.Notify:FireClient(player, "You are already here.", "info")
		return
	end

	local data = DataService.Get(player)
	if not data then
		return
	end

	if destination == "Settlement" and data.SettlementLevel < 1 then
		Remotes.Notify:FireClient(player, "You need a Settlement title. Buy one at the Title Office in Triple T Motel.", "error")
		return
	end

	local squadMode: string? = nil
	if destination == "City" then
		if typeof(mode) ~= "string" or not SQUAD_MODES[mode] then
			return
		end
		if not AVAILABLE_MODES[mode] then
			Remotes.Notify:FireClient(player, mode .. " is coming soon. You enter Solo for now.", "warning")
			return
		end
		squadMode = mode
	end

	mapOpenedAt[player] = nil
	setLocation(player, destination, squadMode)
	-- No "you arrived" message: the client shows a big arrival banner instead.
end

local function hookExitGates()
	for name in Config.Locations do
		local map = WorldBuilder.GetMap(name)
		if not map then
			continue
		end
		for _, gate in map:GetDescendants() do
			if gate.Name ~= "ExitGate" or not gate:IsA("BasePart") then
				continue
			end
			local prompt = gate:FindFirstChildOfClass("ProximityPrompt")
			if not prompt then
				prompt = Instance.new("ProximityPrompt")
				prompt.ActionText = "Open map"
				prompt.ObjectText = "Exit"
				prompt.HoldDuration = 0.3
				prompt.MaxActivationDistance = 14
				prompt.RequiresLineOfSight = false
				prompt.Parent = gate
			end
			prompt.Triggered:Connect(function(player: Player)
				local data = DataService.Get(player)
				if not data then
					return
				end
				mapOpenedAt[player] = os.clock()
				Remotes.OpenWorldMap:FireClient(player, {
					Current = player:GetAttribute("Location"),
					SettlementUnlocked = data.SettlementLevel >= 1,
				})
			end)
		end
	end
end

local function onCharacterAdded(player: Player)
	-- Wait for data, then put the character where it belongs.
	while not player:GetAttribute("DataLoaded") and player.Parent do
		task.wait(0.1)
	end
	if not player.Parent then
		return
	end
	-- Dying in the city sends you home and ends your criminal run.
	local location = player:GetAttribute("Location")
	if location == nil or location == "City" then
		setLocation(player, homeFor(player))
	else
		task.defer(moveCharacter, player, location :: string)
	end
end

function TravelService.Start()
	hookExitGates()
	Remotes.Travel.OnServerEvent:Connect(onTravel)

	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function()
			onCharacterAdded(player)
		end)
		if player.Character then
			task.spawn(onCharacterAdded, player)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		mapOpenedAt[player] = nil
	end)
end

return TravelService
