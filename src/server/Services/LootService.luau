-- Shared drawers. Only the server knows the unrevealed contents.
local Players=game:GetService("Players")
local Data=require(script.Parent.DataService)
local Inventory=require(script.Parent.InventoryService)
local remote=Instance.new("RemoteEvent")
remote.Name="SearchDrawer"
local active={}
local started=false
local rng=Random.new()
local refill=300
local Config=require(game.ReplicatedStorage.Shared.Config)
local types={
	Small={"Sertar mic",18,5},
	Large={"Sertar mare",24,7},
	Safe={"Seif",24,8},
	Vault={"Seif mare",30,10},
}
-- A tier roll followed by a uniform draw within the tier.
local tiers={"Comun","Neobișnuit","Epic","Legendar","Exotic"}
local pools={}
for _,tier in tiers do pools[tier]={} end
for _,id in Config.LootIds do
	local item=Config.BlackMarketById[id]
	table.insert(pools[item.Tier],id)
end
local odds={
	Small={65,92,99,100,100},
	Large={52,84,97,100,100},
	Safe={35,69,92,99,100},
	Vault={22,54,84,97,100},
}
local function pick(kind)
	local value=rng:NextInteger(1,100)
	for rank,limit in odds[kind] do
		if value<=limit then
			local pool=pools[tiers[rank]]
			return pool[rng:NextInteger(1,#pool)]
		end
	end
	return "Bandage"
end
local function roll(box)
	local spec=types[box.kind]
	local items,sizes={},{}
	local count=rng:NextInteger(1,spec[3])
	for i=1,count do
		for attempt=1,10 do
			items[i]=if attempt==10 then "Bandage" elseif rng:NextNumber()<.15 then "AmmoLight" else pick(box.kind)
			local _,_,last=Config.Pack(items)
			if last<=spec[2] then break end
			items[i]=nil
		end
		if not items[i] then break end
		sizes[i]=Config.Shape(items[i])
	end
	box.items,box.sizes=items,sizes
end

local function valid(p,box)
	local c=p.Character
	local h=c and c:FindFirstChildOfClass("Humanoid")
	local head=c and c:FindFirstChild("Head")
	if not head or not h or h.Health<=0 or h.SeatPart or not Data.Get(p) then return false end
	local delta=box.face.WorldPosition-head.Position
	if delta.Magnitude>9 or p:GetAttribute("Location")~=box.location then return false end
	local params=RaycastParams.new()
	params.FilterDescendantsInstances={c,box.model}
	params.RespectCanCollide=true
	return not workspace:Raycast(head.Position,delta,params)
end

local function stop(p)
	if active[p] then
		active[p]=nil
		if p.Parent==Players then remote:FireClient(p,"close") end
	end
end

local function send(p,s)
	while s.seen<#s.box.items and (not s.box.items[s.seen+1] or s.known[s.seen+1]) do s.seen+=1 end
	local visible={}
	for i,item in s.box.items do
		visible[i]=if item==false then "-" elseif i<=s.seen or s.known[i] then item else "?"
	end
	remote:FireClient(p,"show",s.box.model.Name,visible,s.nextAt,s.delay,types[s.box.kind][1],types[s.box.kind][2],s.box.sizes)
end

local function search(p,box)
	if not valid(p,box) then return end
	if active[p] and active[p].box==box then return end
	local now=workspace:GetServerTimeNow()
	if not box.items or (box.reset and now>=box.reset) then
		roll(box)
		box.reset=nil
	end
	local s={box=box,seen=0,known={},delay=rng:NextNumber(1,2),last=0}
	s.nextAt=now+s.delay
	active[p]=s
	send(p,s)
	task.spawn(function()
		while active[p]==s do
			task.wait(.12)
			if active[p]~=s then break end
			if not valid(p,box) then stop(p) break end
			if s.seen<#box.items and workspace:GetServerTimeNow()>=s.nextAt then
				s.seen+=1
				s.delay=rng:NextNumber(1,2)
				s.nextAt=workspace:GetServerTimeNow()+s.delay
				send(p,s)
			end
		end
	end)
end

remote.OnServerEvent:Connect(function(p,action,boxName,index,target,expected)
	local s=active[p]
	if not s or s.box.model.Name~=boxName then return end
	if action=="close" then stop(p) return end
	if os.clock()-s.last<.12 then return end
	s.last=os.clock()
	if not valid(p,s.box) then stop(p) return end
	local box=s.box
	if action=="put" then
		if typeof(index)~="string" or not Config.BlackMarketById[index] then return end
		local at=table.find(box.items,false) or #box.items+1
		local trial=table.clone(box.items)
		trial[at]=index
		for i,item in trial do if not item then trial[i]="-" end end
		local _,_,last=Config.Pack(trial)
		if last>types[box.kind][2] then remote:FireClient(p,"error","Nu mai este loc în container.") return end
		if not Inventory.Deposit(p,index) then remote:FireClient(p,"error","Obiectul nu este disponibil.") return end
		box.items[at]=index
		box.sizes[at]=Config.Shape(index)
		s.known[at]=true
		box.reset=nil
		box.prompt.Enabled=true
	elseif action=="take" then
		if typeof(index)~="number" or index%1~=0 or index<1 or (index>s.seen and not s.known[index]) then return end
		local id=box.items[index]
		if not id or (expected and expected~=id) then send(p,s) return end
		if target then
			if not Inventory.WearLoot(p,id,target) then remote:FireClient(p,"error","Verifică echipamentul și spațiul liber.") return end
		else
			if not Inventory.CanAdd(p,id,true) then remote:FireClient(p,"full") return end
			Data.AddItem(p,id,1)
			Inventory.ItemAdded(p,id,true)
		end
		box.items[index]=false
	else return end
	for other,session in active do
		if session.box==box then send(other,session) end
	end
	if not box.reset then
		for _,remaining in box.items do if remaining then return end end
		box.reset=workspace:GetServerTimeNow()+refill
		box.prompt.Enabled=false
		local deadline=box.reset
		task.delay(refill,function()
			if box.reset~=deadline then return end
			for viewer,session in active do if session.box==box then stop(viewer) end end
			box.prompt.Enabled=true
		end)
	end
end)
Players.PlayerRemoving:Connect(function(p) active[p]=nil end)

local function cabinet(name,location,pos,angle,kind)
	local model=Instance.new("Model")
	model.Name=name
	local root=CFrame.new(pos)*CFrame.Angles(0,math.rad(angle),0)
	local function piece(id,x,y,z,w,h,d,color,material)
		local part=Instance.new("Part")
		part.Name=id
		part.Size=Vector3.new(w,h,d)
		part.CFrame=root*CFrame.new(x,y,z)
		part.Anchored=true
		part.CanCollide=id=="Cabinet"
		part.CanQuery=part.CanCollide
		part.CanTouch=false
		part.Color=Color3.fromHex(color)
		part.Material=material or Enum.Material.Metal
		part.Parent=model
		return part
	end
	local core=piece("Cabinet",0,1.65,0,4.2,3.3,2.1,"221F35")
	model.PrimaryPart=core
	piece("Top",0,3.32,0,4.32,.15,2.2,"54516C")
	if kind=="Safe" or kind=="Vault" then
		piece("Steel",0,1.65,1.08,3.8,2.95,.16,"555D70")
		piece("Dial",0,1.7,1.21,.8,.8,.12,"242030")
		piece("Handle",1.3,1.7,1.23,.22,1.1,.18,"EBD394")

	else
	for i=0,2 do
		local y=.65+i
		piece("Drawer",0,y,1.07,3.93,.89,.12,if i==2 then "63349B" else "38344D")
		piece("Handle",0,y+.08,1.19,1.28,.13,.17,"D8D8EB")
		piece("Trim",-1.7,y,1.14,.08,.54,.04,"EE69FF",Enum.Material.Neon)
	end
	end
	local face=Instance.new("Attachment")
	face.Position=Vector3.new(0,.92,1.3)
	face.Parent=core
	local prompt=Instance.new("ProximityPrompt")
	prompt.ActionText="Caută"
	prompt.ObjectText=types[kind][1]
	model:SetAttribute("LootCapacity",types[kind][2])
	prompt.KeyboardKeyCode=Enum.KeyCode.E
	prompt.MaxActivationDistance=8
	prompt.HoldDuration=.24
	prompt.RequiresLineOfSight=false
	prompt.Parent=face
	local box={kind=kind,model=model,face=face,prompt=prompt,location=location}
	prompt.Triggered:Connect(function(p) search(p,box) end)
	if kind=="Vault" then model:ScaleTo(1.2) model:PivotTo(root*CFrame.new(0,1.98,0)) end
	model.Parent=workspace.Maps[location]
end

return function()
	if started then return end
	started=true
	cabinet("Tuning • 01","Motel",Vector3.new(20,300.38,157),-90,"Small")
	cabinet("Recepție • 02","Motel",Vector3.new(-11,300.715,-154),0,"Safe")
	cabinet("Motel • 03","Motel",Vector3.new(39,300.38,-106),0,"Large")
	cabinet("Recepție • 04","Motel",Vector3.new(-5,300.715,-154),0,"Vault")
	remote.Parent=game.ReplicatedStorage
end