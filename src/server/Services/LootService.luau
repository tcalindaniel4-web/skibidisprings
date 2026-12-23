-- Shared drawers. Only the server knows the unrevealed contents.
-- Containers of the map are added with LootService.Register; the four motel cabinets are still made here.
local Players=game:GetService("Players")
local Data=require(script.Parent.DataService)
local Inventory=require(script.Parent.InventoryService)
local Shift=require(script.Parent.ShiftService)
local remote=Instance.new("RemoteEvent")
remote.Name="SearchDrawer"
local active={}
local LootService={}
local started=false
local rng=Random.new()
local refill=300
local Config=require(game.ReplicatedStorage.Shared.Config)
local Perks=require(game.ReplicatedStorage.Shared.Perks)
local LootTables=require(game.ReplicatedStorage.Shared.Items.LootTables)
local types={
	Small={"Small Drawer",18,5},
	Large={"Large Drawer",24,7},
	Safe={"Safe",24,8},
	Vault={"Large Safe",30,10},
}
local function roll(box,luck)
	local spec=types[box.kind]
	local items,sizes={},{}
	local count=rng:NextInteger(1,box.most or spec[3])
	for i=1,count do
		for attempt=1,10 do
			items[i]=if attempt==10 then "Bandage" else LootTables.Pick(box.odds or LootTables.Odds[box.kind],box.theme,rng,luck)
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
	if box.locked then return false end
	-- Nothing in the city is searched by Day: only bags somebody left behind.
	if box.location=="City" and not box.open and not Shift.Allows("Robbery") then return false end
	local c=p.Character
	local h=c and c:FindFirstChildOfClass("Humanoid")
	local head=c and c:FindFirstChild("Head")
	if not head or not h or h.Health<=0 or h.SeatPart or c:GetAttribute("HandsBusy") or not Data.Get(p) then return false end
	local delta=box.face.WorldPosition-head.Position
	if delta.Magnitude>9 or p:GetAttribute("Location")~=box.location then return false end
	local params=RaycastParams.new()
	-- Several players may search one container: a body in front of it never hides it.
	local ignore={box.model}
	for _,other in Players:GetPlayers() do
		if other.Character then table.insert(ignore,other.Character) end
	end
	if box.ignore then table.move(box.ignore,1,#box.ignore,#ignore+1,ignore) end
	params.FilterDescendantsInstances=ignore
	params.RespectCanCollide=true
	local hit=workspace:Raycast(head.Position,delta,params)
	if not hit then return true end
	-- The point of a map container lies inside the furniture: its own front may be hit, but only from the front.
	if not box.reach then return false end
	return (hit.Position-box.face.WorldPosition).Magnitude<=box.reach and (head.Position-box.face.WorldPosition):Dot(box.front)>0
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
	remote:FireClient(p,"show",s.box.model.Name,visible,s.nextAt,s.delay,s.box.title or types[s.box.kind][1],types[s.box.kind][2],s.box.sizes,s.box.counts)
end

local function search(p,box)
	if not valid(p,box) then
		if box.location=="City" and Shift.Mode()=="Day" and not box.open then
			require(script.Parent.Remotes).Notify:FireClient(p,"Everything is closed to thieves during the Day Shift.","info")
		end
		return
	end
	if active[p] and active[p].box==box then return end
	local now=workspace:GetServerTimeNow()
	if not box.items or (box.reset and now>=box.reset) then
		roll(box,Perks.Keys(Data.Get(p)))
		box.reset=nil
	end
	local s={box=box,seen=0,known={},delay=rng:NextNumber(1,2),last=0}
	s.nextAt=now+s.delay
	active[p]=s
	if box.onOpen then box.onOpen(p) end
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
				-- a container somebody looked through to the end counts once a day
				local day=os.time()//86400
				if s.seen==#box.items then Shift.Note(p,"Searched",1) end
				if s.seen==#box.items and box.location=="City" and not box.open and (box.looked or {})[p.UserId]~=day then
					box.looked=box.looked or {}
					box.looked[p.UserId]=day
					Shift.Note(p,"Drawers",1)
				end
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
		if typeof(index)~="string" or not Config.BlackMarketById[index] or box.fixed then return end
		local at=table.find(box.items,false) or #box.items+1
		local trial=table.clone(box.items)
		trial[at]=index
		for i,item in trial do if not item then trial[i]="-" end end
		local _,_,last=Config.Pack(trial)
		if last>types[box.kind][2] then remote:FireClient(p,"error","There is no room left in this container.") return end
		if not Inventory.Deposit(p,index) then remote:FireClient(p,"error","This item is not available.") return end
		box.items[at]=index
		box.sizes[at]=Config.Shape(index)
		box.brought=box.brought or {}
		box.brought[at]=true -- taking it back is not loot
		s.known[at]=true
		box.reset=nil
		box.prompt.Enabled=true
	elseif action=="take" then
		if typeof(index)~="number" or index%1~=0 or index<1 or (index>s.seen and not s.known[index]) then return end
		local id=box.items[index]
		if not id or (expected and expected~=id) then send(p,s) return end
		local count=box.counts and box.counts[index] or 1
		if target then
			if not Inventory.WearLoot(p,id,target) then remote:FireClient(p,"error","Check your equipment and free space.") return end
			count=1
		else
			-- a whole stack, or as much of it as fits
			while count>1 and not Inventory.CanAdd(p,id,true,count) do count=math.floor(count/2) end
			if not Inventory.Give(p,id,count,true) then remote:FireClient(p,"full") return end
		end
		if box.onTake then box.onTake(p,id,count,index) end
		if box.counts and box.counts[index]>count then
			box.counts[index]-=count
		else
			box.items[index]=false
		end
		local own=box.brought and box.brought[index]
		if own and not box.items[index] then box.brought[index]=nil end
		if box.location=="City" and not box.open and not own then
			Shift.Note(p,"Loot",(Config.BlackMarketById[id].Value or 0)*count)
			if Config.BlackMarketById[id].Rarity>=3 then Shift.Note(p,"Epic",count) end
		end
	else return end
	for other,session in active do
		if session.box==box then send(other,session) end
	end
	if not box.reset then
		for _,remaining in box.items do if remaining then return end end
		if box.fixed then
			LootService.Remove(box)
			if box.onEmpty then box.onEmpty() end
			return
		end
		if box.refill==false then
			box.reset=math.huge -- stays empty until LootService.Reset
			box.prompt.Enabled=false
			return
		end
		box.reset=workspace:GetServerTimeNow()+refill
		box.prompt.Enabled=false
		local deadline=box.reset
		task.delay(refill,function()
			if box.reset~=deadline then return end
			for viewer,session in active do if session.box==box then stop(viewer) end end
			box.prompt.Enabled=not box.locked
			if box.onReset then box.onReset() end
		end)
	end
end)
Players.PlayerRemoving:Connect(function(p) active[p]=nil end)

-- One prompt at a time: the client shows the one the camera points at.
local function aimed(prompt)
	prompt:SetAttribute("Reach",8)
	prompt:SetAttribute("NeedsFree",true)
	game:GetService("CollectionService"):AddTag(prompt,"AimPrompt")
end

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
	prompt.ActionText="Search"
	prompt.ObjectText=types[kind][1]
	model:SetAttribute("LootCapacity",types[kind][2])
	prompt.KeyboardKeyCode=Enum.KeyCode.E
	prompt.MaxActivationDistance=8
	prompt.HoldDuration=.24
	prompt.RequiresLineOfSight=false
	aimed(prompt)
	prompt.Parent=face
	local box={kind=kind,model=model,face=face,prompt=prompt,location=location}
	prompt.Triggered:Connect(function(p) search(p,box) end)
	if kind=="Vault" then model:ScaleTo(1.2) model:PivotTo(root*CFrame.new(0,1.98,0)) end
	model.Parent=workspace.Maps[location]
end

-- Turns a point of the map into a container. spec: Kind, Anchor (invisible part), Location, Title, and optionally
-- Odds, Most, Theme (LootTables.Themes), Ignore (moving parts the view may pass), Refill (false: empty until Reset), OnOpen, OnReset.
function LootService.Register(spec)
	local anchor=spec.Anchor
	assert(types[spec.Kind],"unknown container kind "..tostring(spec.Kind))
	local face=Instance.new("Attachment")
	face.Name="LootFace"
	face.Parent=anchor
	local prompt=Instance.new("ProximityPrompt")
	prompt.Name="SearchPrompt"
	prompt.ActionText="Search"
	prompt.ObjectText=spec.Title
	prompt.KeyboardKeyCode=Enum.KeyCode.E
	prompt.MaxActivationDistance=8
	prompt.HoldDuration=.24
	prompt.RequiresLineOfSight=false
	aimed(prompt)
	prompt.Parent=face
	anchor:SetAttribute("LootCapacity",types[spec.Kind][2])
	local box={
		kind=spec.Kind,model=anchor,face=face,prompt=prompt,location=spec.Location,title=spec.Title,
		odds=spec.Odds,most=spec.Most,theme=spec.Theme,ignore=spec.Ignore,refill=spec.Refill,onOpen=spec.OnOpen,onReset=spec.OnReset,
		reach=spec.Reach or 2.6,front=-anchor.CFrame.UpVector,locked=false,
		-- Contents: a bag with exactly these things ({Id, Count}); it is never refilled and nobody puts anything in.
		fixed=spec.Contents~=nil,open=spec.Open,onTake=spec.OnTake,onEmpty=spec.OnEmpty,
	}
	if spec.Contents then
		box.items,box.sizes,box.counts={},{},{}
		for i,entry in spec.Contents do
			box.items[i],box.sizes[i],box.counts[i]=entry.Id,Config.Shape(entry.Id),entry.Count
		end
	end
	prompt.Triggered:Connect(function(p) search(p,box) end)
	return box
end

-- A locked container shows no prompt, and the server refuses it even if a client asks.
function LootService.SetLocked(box,locked)
	box.locked=locked
	box.prompt.Enabled=not locked and box.reset==nil
	if locked then
		for viewer,session in active do if session.box==box then stop(viewer) end end
	end
end

-- The container disappears. Whoever is looking into it sees the window close.
function LootService.Remove(box)
	box.locked=true
	for viewer,session in active do if session.box==box then stop(viewer) end end
	box.prompt.Enabled=false
end

-- New contents at the next search.
function LootService.Reset(box)
	for viewer,session in active do if session.box==box then stop(viewer) end end
	box.items,box.sizes,box.reset=nil,nil,nil
	box.prompt.Enabled=not box.locked
	if box.onReset then box.onReset() end
end

LootService.Search=search -- what the E key does

local function start()
	if started then return end
	started=true
	cabinet("Tuning • 01","Motel",Vector3.new(20,300.38,157),-90,"Small")
	cabinet("Reception • 02","Motel",Vector3.new(-11,300.715,-154),0,"Safe")
	cabinet("Motel • 03","Motel",Vector3.new(39,300.38,-106),0,"Large")
	cabinet("Reception • 04","Motel",Vector3.new(-5,300.715,-154),0,"Vault")
	remote.Parent=game.ReplicatedStorage
end

-- Main.server.luau starts it with require(LootService)().
return setmetatable(LootService,{__call=start})
