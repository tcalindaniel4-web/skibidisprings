-- Authoritative weapon state: magazines, reloads and hits of the two weapon slots.
-- Each slot keeps its own magazine in the save (Mags). The creator's test weapon never enters DataService.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Data = require(script.Parent.Services.DataService)
local Inventory = require(script.Parent.Services.InventoryService)
local WorldItems = require(script.Parent.Services.WorldItemService)
local Guns = require(RS.Shared.Items.Guns)
local Shift = require(script.Parent.Services.ShiftService)
local event = Instance.new("RemoteEvent")
event.Name = "StreetRifle"
local states = {}

local function owner(p)
	return game.CreatorType == Enum.CreatorType.User and p.UserId == game.CreatorId
end

-- Old saves had one shared magazine.
Data.OnLoaded(function(_, profile)
	local d = profile.Data
	if type(d.Mags) ~= "table" then d.Mags = {} end
	if type(d.Loose) ~= "table" then d.Loose = {} end
	if d.AKLoose then d.Loose.AmmoMedium = (d.Loose.AmmoMedium or 0)+d.AKLoose d.AKLoose = nil end
	if d.AKMag then d.Mags.Weapon1 = { Id = "AssaultRifle", Rounds = d.AKMag } d.AKMag = nil end
end)

local function rounds(d,ammo)
	return (d.Loose[ammo] or 0)+(d.Inventory[ammo] or 0)*Guns.Box(ammo)
end

-- The weapon in the selected slot: its save table, slot name, item id and numbers.
local function source(p,s)
	if s.slot ~= 1 and s.slot ~= 2 then return end
	local name="Weapon"..s.slot
	local d=if s.slot==1 and s.test then s.test else Data.Get(p)
	if not d or not d.Mags or not d.Loadout then return end
	local id=d.Loadout[name]
	local gun=Guns.Get(id)
	if not gun or (d.Inventory[id] or 0)<=0 then return end
	local mag=d.Mags[name]
	if not mag then
		mag={Id=id,Rounds=0}
		d.Mags[name]=mag
	elseif mag.Id~=id then
		-- another weapon was put here: its rounds go back to the player, the new one starts empty
		local old=Guns.Get(mag.Id)
		if old and mag.Rounds>0 then d.Loose[old.Ammo]=(d.Loose[old.Ammo] or 0)+mag.Rounds end
		mag={Id=id,Rounds=0}
		d.Mags[name]=mag
	end
	return d,mag,id,gun
end

local function refresh(p,s)
	local c=p.Character
	local h=c and c:FindFirstChildOfClass("Humanoid")
	local d,mag,id,gun
	if h and h.Health>0 and not h.SeatPart and not c:GetAttribute("HandsBusy") then d,mag,id,gun=source(p,s) end
	if mag~=s.mag or c~=s.character then
		s.mag,s.character,s.reload=mag,c,nil
		if c then
			c:SetAttribute("AKEquipped",mag~=nil)
			c:SetAttribute("AKReady",false)
			c:SetAttribute("WeaponId",id)
		end
	end
	if c then c:SetAttribute("AKLoading",s.reload~=nil) end
	p:SetAttribute("AKMag",mag and mag.Rounds or 0)
	p:SetAttribute("AKReserve",d and rounds(d,gun.Ammo) or 0)
	p:SetAttribute("AKReload",s.reload~=nil)
	return d,mag,id,gun
end

local function reload(p,s,d,mag,gun)
	if s.reload or mag.Rounds>=gun.Magazine or rounds(d,gun.Ammo)<=0 then return end
	local token={}
	s.reload=token
	refresh(p,s)
	task.delay(if mag.Rounds>0 then gun.Reload else gun.ReloadEmpty,function()
		if states[p]~=s or s.reload~=token then return end
		local d2,mag2=refresh(p,s)
		if mag2~=mag or s.reload~=token then return end
		s.reload=nil
		local needed=gun.Magazine-mag.Rounds
		local loose=d2.Loose[gun.Ammo] or 0
		while loose<needed and (d2.Inventory[gun.Ammo] or 0)>0 do
			if d2~=s.test then Inventory.Take(p,gun.Ammo,1) else d2.Inventory[gun.Ammo]-=1 end
			loose+=Guns.Box(gun.Ammo)
		end
		local used=math.min(needed,loose)
		mag.Rounds+=used
		d2.Loose[gun.Ammo]=loose-used
		refresh(p,s)
	end)
end

local function finite(v)
	return typeof(v)=="Vector3" and v.Magnitude<1e6
end
local function fire(p,s,d,mag,gun,origin,dir)
	local c=p.Character
	local head=c:FindFirstChild("Head")
	local root=c:FindFirstChild("HumanoidRootPart")
	if not head or not root or not finite(origin) or not finite(dir) or math.abs(dir.Magnitude-1)>.01 then return end
	if (origin-head.Position).Magnitude>11 or root.CFrame.LookVector:Dot(dir)<-.35 then return end
	if s.reload or os.clock()<s.nextShot or c:GetAttribute("MotionStance")=="Slide" then return end
	if mag.Rounds<=0 then reload(p,s,d,mag,gun) return end
	s.nextShot=os.clock()+gun.Interval
	mag.Rounds-=1
	p:SetAttribute("AKMag",mag.Rounds)
	local params=RaycastParams.new()
	params.FilterDescendantsInstances={c}
	local ray=workspace:Raycast(origin,dir*gun.Range,params)
	local goal=ray and ray.Position or origin+dir*gun.Range
	local start=head.Position-Vector3.yAxis*.45+root.CFrame.RightVector*.48
	local obstruction=workspace:Raycast(head.Position,start-head.Position,params)
	local delta=goal-start
	if delta.Magnitude<.001 then return end
	local hit=obstruction or workspace:Raycast(start,delta.Unit*math.min(gun.Range,delta.Magnitude+.1),params)
	local point=hit and hit.Position or goal
	local damaged=false
	if hit then
		local model=hit.Instance:FindFirstAncestorOfClass("Model")
		while model and not model:FindFirstChildOfClass("Humanoid") do model=model:FindFirstAncestorOfClass("Model") end
		local victim=model and model:FindFirstChildOfClass("Humanoid")
		local target=model and Players:GetPlayerFromCharacter(model)
		if victim and not (target and (s.test or not Shift.CanHurt(p,target))) and victim.Health>0 and model~=c and not model:FindFirstChildOfClass("ForceField")
			and not (target and p.Team and not p.Neutral and not target.Neutral and target.Team==p.Team) then
			local amount=Guns.Damage(gun,hit.Instance.Name=="Head",(point-start).Magnitude)
			if target then
				local armor=target:GetAttribute("Armor") or 0
				local absorbed=math.min(math.ceil(amount),armor)
				if absorbed>0 then Inventory.SetArmor(target,armor-absorbed) end
				amount=math.max(0,amount-absorbed)
				target:SetAttribute("LastHitBy",p.UserId)
				target:SetAttribute("LastHitAt",os.time())
			end
			-- a hit that would end it may leave a player down instead: a friend can help, an officer can arrest
			if not (target and amount>=victim.Health and Down.Hit(target,p)) then victim:TakeDamage(amount) end
			if target then Police.Hit(p,target) end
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
		s.test=if a then {Loadout={Weapon1="AssaultRifle"},Mags={Weapon1={Id="AssaultRifle",Rounds=30}},Loose={},Inventory={AssaultRifle=1,AmmoMedium=4}} else nil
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
		-- drawing a weapon with cargo in the hands puts the cargo down first; without room it stays
		if a~=0 and a~=s.slot and WorldItems.Held(p) then WorldItems.PutDown(p) end
		s.slot=a
		refresh(p,s)
	elseif action=="fire" or action=="reload" then
		local d,mag,_,gun=refresh(p,s)
		if not d then return end
		if action=="reload" then reload(p,s,d,mag,gun) else fire(p,s,d,mag,gun,a,b) end
	end
end)
event.Parent=RS
while task.wait(.25) do
	for p,s in states do refresh(p,s) end
end
