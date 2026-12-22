-- Authoritative AK state. The creator's test magazine never enters DataService.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Data = require(script.Parent.Services.DataService)
local Inventory = require(script.Parent.Services.InventoryService)
local config = require(RS.Shared.Config)
local event = Instance.new("RemoteEvent")
event.Name = "StreetRifle"
local capacity = config.Inventory.BulletsPerAmmo
local states = {}

local function owner(p)
	return game.CreatorType == Enum.CreatorType.User and p.UserId == game.CreatorId
end

local function source(p,s)
	if s.slot ~= 1 and s.slot ~= 2 then return end
	if s.slot == 1 and s.test then return s.test end
	local d = Data.Get(p)
	if d and d.Loadout and d.Loadout["Weapon"..s.slot]=="AssaultRifle" and (d.Inventory.AssaultRifle or 0)>0 then
		return d
	end
end

local function reserve(d)
	return (d.AKLoose or 0)+(d.Inventory.AmmoMedium or 0)*capacity
end

local function send(p,s,d)
	p:SetAttribute("AKMag",d and d.AKMag or 0)
	p:SetAttribute("AKReserve",d and reserve(d) or 0)
	p:SetAttribute("AKReload",s.reload~=nil)
end

local function refresh(p,s)
	local c=p.Character
	local h=c and c:FindFirstChildOfClass("Humanoid")
	local d=h and h.Health>0 and not h.SeatPart and source(p,s) or nil
	if d~=s.data or c~=s.character then
		s.data,s.character,s.reload=d,c,nil
		if c then c:SetAttribute("AKEquipped",d~=nil) c:SetAttribute("AKReady",false) end
	end
	if c then c:SetAttribute("AKLoading",s.reload~=nil) end
	send(p,s,d)
	return d
end

local function reload(p,s,d)
	if s.reload or (d.AKMag or 0)>=capacity or reserve(d)<=0 then return end
	local token={}
	s.reload=token
	send(p,s,d)
	task.delay(1.75,function()
		if states[p]~=s or refresh(p,s)~=d or s.reload~=token then return end
		s.reload=nil
		local needed=capacity-(d.AKMag or 0)
		local loose=d.AKLoose or 0
		if loose<needed and (d.Inventory.AmmoMedium or 0)>0 then
			if d~=s.test then
				Data.AddItem(p,"AmmoMedium",-1)
				Inventory.Push(p)
			else
				d.Inventory.AmmoMedium-=1
			end
			loose+=capacity
		end
		local used=math.min(needed,loose)
		d.AKMag=(d.AKMag or 0)+used
		d.AKLoose=loose-used
		send(p,s,d)
	end)
end

local function finite(v)
	return typeof(v)=="Vector3" and v.Magnitude<1e6
end
local function fire(p,s,d,origin,dir)
	local c=p.Character
	local head=c:FindFirstChild("Head")
	local root=c:FindFirstChild("HumanoidRootPart")
	if not head or not root or not finite(origin) or not finite(dir) or math.abs(dir.Magnitude-1)>.01 then return end
	if (origin-head.Position).Magnitude>11 or root.CFrame.LookVector:Dot(dir)<-.35 then return end
	if s.reload or os.clock()<s.nextShot or c:GetAttribute("MotionStance")=="Slide" then return end
	if (d.AKMag or 0)<=0 then reload(p,s,d) return end
	s.nextShot=os.clock()+.095
	d.AKMag-=1
	send(p,s,d)
	local params=RaycastParams.new()
	params.FilterDescendantsInstances={c}
	local ray=workspace:Raycast(origin,dir*500,params)
	local goal=ray and ray.Position or origin+dir*500
	local start=head.Position-Vector3.yAxis*.45+root.CFrame.RightVector*.48
	local obstruction=workspace:Raycast(head.Position,start-head.Position,params)
	local delta=goal-start
	if delta.Magnitude<.001 then return end
	local hit=obstruction or workspace:Raycast(start,delta.Unit*math.min(500,delta.Magnitude+.1),params)
	local point=hit and hit.Position or goal
	local damaged=false
	if hit then
		local model=hit.Instance:FindFirstAncestorOfClass("Model")
		while model and not model:FindFirstChildOfClass("Humanoid") do model=model:FindFirstAncestorOfClass("Model") end
		local victim=model and model:FindFirstChildOfClass("Humanoid")
		local target=model and Players:GetPlayerFromCharacter(model)
		if victim and not (target and s.test) and victim.Health>0 and model~=c and not model:FindFirstChildOfClass("ForceField")
			and not (target and p.Team and not p.Neutral and not target.Neutral and target.Team==p.Team) then
			local amount=if hit.Instance.Name=="Head" then 42 else 24
			if target then
				local armor=target:GetAttribute("Armor") or 0
				local absorbed=math.min(amount,armor)
				target:SetAttribute("Armor",armor-absorbed)
				amount-=absorbed
			end
			victim:TakeDamage(amount)
			damaged=true
		end
	end
	event:FireAllClients(p,point,damaged,hit~=nil)
end

local function init(p)
	if states[p] then return end
	states[p]={slot=0,nextShot=0,nextAdmin=0,window=0,count=0}
	p:SetAttribute("AKAdmin",owner(p))
end
Players.PlayerAdded:Connect(init)
for _,p in Players:GetPlayers() do init(p) end
Players.PlayerRemoving:Connect(function(p) states[p]=nil end)
event.OnServerEvent:Connect(function(p,action,a,b)
	local s=states[p]
	if not s then return end
	local now=os.clock()
	if now-s.window>1 then s.count=0 s.window=now end
	s.count+=1
	if s.count>35 then return end
	if action=="test" and owner(p) and now>=s.nextAdmin and type(a)=="boolean" then
		s.nextAdmin=now+.4
		s.test=if a then {AKMag=capacity,Inventory={AmmoMedium=4}} else nil
		if a then s.slot=1 end
		p:SetAttribute("AKTest",a)
		refresh(p,s)
		event:FireClient(p,"test",a)
	elseif action=="pose" and typeof(a)=="boolean" and typeof(b)=="number" and math.abs(b)<=1.58 then
		if p.Character and p.Character:GetAttribute("AKEquipped") then
			p.Character:SetAttribute("AKReady",a)
			p.Character:SetAttribute("AKPitch",b)
		end
	elseif action=="slot" and (a==0 or a==1 or a==2) then
		s.slot=a
		refresh(p,s)
	elseif action=="fire" or action=="reload" then
		local d=refresh(p,s)
		if not d then return end
		if action=="reload" then reload(p,s,d) else fire(p,s,d,a,b) end
	end
end)
event.Parent=RS
while task.wait(.25) do
	for p,s in states do refresh(p,s) end
end
