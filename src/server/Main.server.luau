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
local last: {[Player]: number} = {}
local rewards = {250, 500, 750, 1000, 1500}
for index, amount in rewards do session:SetAttribute("Reward"..index, amount) end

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
Players.PlayerRemoving:Connect(function(p) busy[p]=nil last[p]=nil end)

local function syncPass(p: Player,d: any)
	p:SetAttribute("SeasonXP",d.XP)
	p:SetAttribute("SeasonClaimed",d.Claimed)
	p:SetAttribute("VisitedCity",d.City)
	p:SetAttribute("SeasonMinutes",d.Minutes)
end
DataService.OnLoaded(function(p,profile)
	local data=profile.Data
	local d=data.Season01 or {XP=0,Claimed=0,Minutes=0,City=false}
	data.Season01=d
	syncPass(p,d)
	p:SetAttribute("SessionOnly",profile.Temporary)
	local function visit()
		if p:GetAttribute("Location")=="City" and not d.City then
			d.City=true
			d.XP=math.min(500,d.XP+100)
			syncPass(p,d)
			session:FireClient(p,"notice","Skibidi Springs   +100 XP")
		end
	end
	p:GetAttributeChangedSignal("Location"):Connect(visit)
	visit()
	task.spawn(function()
		local ticks=0
		while p.Parent==Players and d.XP<500 do
			task.wait(5)
			local h=p.Character and p.Character:FindFirstChildOfClass("Humanoid")
			if p.Parent==Players and p:GetAttribute("Playing") and h and h.Health>0 then
				ticks+=1
				if ticks>=12 then
					ticks=0
					d.Minutes+=1
					local bonus=if d.Minutes==5 then 50 else 0
					d.XP=math.min(500,d.XP+10+bonus)
					syncPass(p,d)
					if d.XP%100==0 or bonus>0 then session:FireClient(p,"notice","Battle Pass   •   "..d.XP.." XP") end
				end
			end
		end
	end)
end)
session.OnServerEvent:Connect(function(p,action,tier)
	local data=DataService.Get(p)
	if not data or not data.Season01 then return end
	if action=="play" and not p:GetAttribute("Playing") then
		spawnPlayer(p)
	elseif action=="claim" and os.clock()-(last[p] or -1)>.25 then
		last[p]=os.clock()
		local d=data.Season01
		local nextTier=d.Claimed+1
		local amount=rewards[nextTier]
		if tier==nextTier and amount and d.XP>=nextTier*100 then
			d.Claimed=nextTier
			DataService.AddMoney(p,amount)
			syncPass(p,d)
			session:FireClient(p,"notice","Reward   +$"..amount)
		end
	end
end)
session.Parent=game:GetService("ReplicatedStorage")
