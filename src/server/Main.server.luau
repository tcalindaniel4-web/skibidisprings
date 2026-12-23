--!strict
-- Server entry point: starts every service in order.

local Players = game:GetService("Players")
Players.CharacterAutoLoads = false
local Services = script.Parent.Services

require(Services.Remotes)
local WorldBuilder = require(Services.WorldBuilder)
local DataService = require(Services.DataService)
local TravelService = require(Services.TravelService)
local TitleService = require(Services.TitleService)
local BlackMarketService = require(Services.BlackMarketService)
local InventoryService = require(Services.InventoryService)
local MapBuilders = require(Services.MapBuilders)
local BridgeService = require(Services.BridgeService)
local DoorService = require(Services.DoorService)
local StuntService = require(Services.StuntService)
local CarService = require(Services.CarService)
local PalmTrees = require(Services.PalmTrees)
local PlotService = require(Services.PlotService)
local ShiftService = require(Services.ShiftService)
local AlarmService = require(Services.AlarmService)
local DeathService = require(Services.DeathService)
local DeskService = require(Services.DeskService)
local LayoutService = require(Services.LayoutService)
local RebirthService = require(Services.RebirthService)
local SquadService = require(Services.SquadService)
local DownService = require(Services.DownService)
local PoliceService = require(Services.PoliceService)
local ClanService = require(Services.ClanService)
local HeistService = require(Services.HeistService)
local SeasonService = require(Services.SeasonService)
local CityService = require(Services.CityService)
local LiftService = require(Services.LiftService)

MapBuilders.ApplyLighting()
WorldBuilder.Build()
ShiftService.Start()
DataService.Start()
DeathService.Start() -- before TravelService: it reads where the player died
TravelService.Start()
TitleService.Start()
BlackMarketService.Start()
InventoryService.Start()
require(Services.LootService)()
require(Services.WorldItemService).Start()
PlotService.Start()
TravelService.Arrivals.Settlement = PlotService.Arrival
AlarmService.Start()
DeskService.Start()
LayoutService.Start()
RebirthService.Start()
SquadService.Start()
DownService.Start()
PoliceService.Start()
ClanService.Start()
HeistService.Start()
SeasonService.Start()
require(Services.MissionService).Start()
require(Services.PersonalService).Start()
LiftService.Start()
CityService.Start() -- after the services that wait for its anchors
BridgeService.Start()
DoorService.Start()
StuntService.Start()
CarService.Start()
PalmTrees.Start()

print("[Skibidi Springs] Server started")

-- The entry screen owns the first spawn. All subsequent lives use the same path.
local session = Instance.new("RemoteEvent")
session.Name = "SeasonLobby"
local busy: {[Player]: boolean} = {}

local function spawnPlayer(p: Player)
	if busy[p] or p.Parent~=Players then return end
	busy[p]=true
	local ok,err=pcall(function() p:LoadCharacterAsync() end)
	busy[p]=nil
	if not ok then
		warn("Could not spawn",err)
		if p.Parent==Players then
			if p:GetAttribute("Playing") then task.delay(3,spawnPlayer,p)
			else session:FireClient(p,"retry") end
		end
		return
	end
	if p.Parent==Players then p:SetAttribute("Playing",true) end
end

local function setup(p: Player)
	p.CharacterAdded:Connect(function(c)
		local h=c:WaitForChild("Humanoid",10) :: Humanoid?
		if not h then return end
		h.Died:Once(function()
			task.delay(Players.RespawnTime,function()
				if p.Parent==Players and (not p.Character or p.Character==c) then spawnPlayer(p) end
			end)
		end)
	end)
end
Players.PlayerAdded:Connect(setup)
for _,p in Players:GetPlayers() do setup(p) end
Players.PlayerRemoving:Connect(function(p) busy[p]=nil end)

session.OnServerEvent:Connect(function(p,action)
	if action=="play" and DataService.Get(p) and not p:GetAttribute("Playing") then spawnPlayer(p) end
end)
session.Parent=game:GetService("ReplicatedStorage")
