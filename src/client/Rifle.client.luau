local Players=game:GetService("Players")
local RS=game:GetService("ReplicatedStorage")
local Run=game:GetService("RunService")
local Input=game:GetService("UserInputService")
local Debris=game:GetService("Debris")
local Gui=game:GetService("GuiService")
local p=Players.LocalPlayer
local gui=p:WaitForChild("PlayerGui")
local inventory=require(script.Parent.UI.InventoryState)
local Guns=require(RS.Shared.Items.Guns)
local remote=RS:WaitForChild("StreetRifle")
local template=RS:WaitForChild("StreetAK")
local models={}
local lastSlot
local function sync()
	local slot=if inventory.Selected<=2 and Guns.Get(inventory.HotbarItem(inventory.Selected)) then inventory.Selected else 0
	if lastSlot~=slot then
		lastSlot=slot
		remote:FireServer("slot",slot)
	end
end
inventory.Changed:Connect(sync)
sync()

local ui=Instance.new("ScreenGui")
ui.Name="RifleControls"
ui.ResetOnSpawn=false
ui.ScreenInsets=Enum.ScreenInsets.None
ui.DisplayOrder=60
ui.Parent=gui
local function widget(kind,parent,txt,x,y,w,h,color,size)
	local t=Instance.new(kind)
	t.AnchorPoint=Vector2.new(.5,.5)
	t.Position=UDim2.new(.5,x,.5,y)
	t.Size=UDim2.fromOffset(w,h)
	t.BackgroundColor3=Color3.fromHex(color)
	t.BorderSizePixel=0
	if kind~="Frame" then
		t.Text=txt
		t.TextColor3=Color3.new(1,1,1)
		t.TextSize=size
		t.Font=Enum.Font.GothamBold
	end
	Instance.new("UICorner",t).CornerRadius=UDim.new(0,10)
	t.Parent=parent
	return t
end
local hit=widget("TextLabel",ui,"×",0,0,30,30,"171321",30)
hit.BackgroundTransparency=1
hit.TextColor3=Color3.fromHex("FF626D")
hit.Visible=false
local panel
local firing=false
local queued=false
local raisedUntil,raiseAt,nextPose=0,0,0
local wasRaised=false
local function toggle(value)
	if not panel then return end
	panel.Visible=value
	gui:SetAttribute("CursorFree",value)
	firing=false
end
local function admin()
	if panel or not p:GetAttribute("AKAdmin") then return end
	panel=widget("Frame",ui,"",0,-20,348,306,"1A1428")
	panel.Visible=false
	Instance.new("UIStroke",panel).Color=Color3.fromHex("AD68DE")
	local guns=widget("TextButton",panel,"Arsenal",-79,-116,148,40,"813ACC",16)
	local cars=widget("TextButton",panel,"Cars",79,-116,148,40,"403052",16)
	local arsenal=widget("Frame",panel,"",0,10,310,186,"1A1428")
	widget("TextLabel",arsenal,"AK   •   this session only",0,-60,300,26,"1A1428",14)
	for i,title in {"Equip the test AK","Restore slot 1"} do
		widget("TextButton",arsenal,title,0,-12+(i-1)*53,300,44,i==1 and "813ACC" or "403052",15).Activated:Connect(function()
			remote:FireServer("test",i==1)
			toggle(false)
		end)
	end
	local list=Instance.new("ScrollingFrame")
	list.Name="Vehicles"
	list.Size=UDim2.fromOffset(312,184)
	list.Position=UDim2.fromOffset(18,70)
	list.BackgroundTransparency=1
	list.BorderSizePixel=0
	list.ScrollBarThickness=4
	list.CanvasSize=UDim2.new()
	list.AutomaticCanvasSize=Enum.AutomaticSize.Y
	list.Visible=false
	list.Parent=panel
	local layout=Instance.new("UIListLayout",list)
	layout.Padding=UDim.new(0,8)
	layout.SortOrder=Enum.SortOrder.Name
	local function tab(vehicles)
		list.Visible=vehicles
		arsenal.Visible=not vehicles
		guns.BackgroundColor3=Color3.fromHex(vehicles and "403052" or "813ACC")
		cars.BackgroundColor3=Color3.fromHex(vehicles and "813ACC" or "403052")
	end
	guns.Activated:Connect(function() tab(false) end)
	cars.Activated:Connect(function() tab(true) end)
	widget("TextButton",panel,"F6   •   Close",0,124,260,32,"1A1428",13).Activated:Connect(function() toggle(false) end)
	task.spawn(function()
		local catalog=RS:WaitForChild("AdminCarCatalog")
		local spawnCar=RS:WaitForChild("Remotes"):WaitForChild("SpawnCar")
		local function add(entry)
			local button=widget("TextButton",list,entry.Value,0,0,302,46,"513176",16)
			button.Name="Spawn_"..entry.Name
			button.Activated:Connect(function()
				spawnCar:FireServer(entry.Name)
				toggle(false)
			end)
		end
		catalog.ChildAdded:Connect(add)
		for _,entry in catalog:GetChildren() do add(entry) end
	end)
end
admin()
p:GetAttributeChangedSignal("AKAdmin"):Connect(admin)
local function ready()
	local c=p.Character
	return c and c:GetAttribute("AKEquipped") and not c:GetAttribute("HandsBusy") and not gui:GetAttribute("CursorFree")
		and Input.MouseBehavior==Enum.MouseBehavior.LockCenter and not Gui.MenuIsOpen and not Input:GetFocusedTextBox()
		and not Input:IsKeyDown(Enum.KeyCode.LeftAlt) and not p:GetAttribute("AKReload")
end
Input.InputBegan:Connect(function(key,used)
	if used or Input:GetFocusedTextBox() or Gui.MenuIsOpen then return end
	if not p:GetAttribute("Playing") or gui:GetAttribute("SeasonOpen") then return end
	if key.KeyCode==Enum.KeyCode.F6 and panel then toggle(not panel.Visible)
	elseif ready() then
		if key.KeyCode==Enum.KeyCode.R then remote:FireServer("reload")
		elseif key.UserInputType==Enum.UserInputType.MouseButton1 then
			firing=true
			queued=true
			raisedUntil=os.clock()+.42
		end
	end
end)
Input.InputEnded:Connect(function(key)
	if key.UserInputType==Enum.UserInputType.MouseButton1 then firing=false end
end)
Input.WindowFocusReleased:Connect(function() firing=false end)
local nextShot,hitUntil=0,0

local function effect(a,b,width,color,life)
	local beam=Instance.new("Part")
	beam.Name="AKFX"
	beam.Material=Enum.Material.Neon
	beam.Color=color
	beam.Anchored=true
	beam.CanCollide=false
	beam.CanTouch=false
	beam.CanQuery=false
	beam.CastShadow=false
	beam.Size=Vector3.new(width,width,math.max(.02,(b-a).Magnitude))
	beam.CFrame=CFrame.lookAt((a+b)/2,b)
	beam.Parent=workspace
	Debris:AddItem(beam,life)
end
remote.OnClientEvent:Connect(function(who,point,damage,impact)
	if who=="test" then
		lastSlot=nil
		inventory.Select(1)
		return
	end
	if not who then return end
	local gun=models[who.Character]
	if not gun then return end
	who.Character:SetAttribute("LocalAKShot",os.clock())
	local muzzle=gun.CFrame:PointToWorldSpace(Vector3.new(gun.Size.X*.5,.16,0))
	local delta=point-muzzle
	if delta.Magnitude<.01 then return end
	local color=Color3.fromRGB(255,185,69)
	effect(muzzle,muzzle+delta.Unit*.4,.16,color,.045)
	effect(muzzle,point,.023,color,.05)
	if impact then effect(point,point-delta.Unit*.13,.13,color,.11) end
	if who==p then
		local numbers=Guns.Get(who.Character:GetAttribute("WeaponId"))
		gui:SetAttribute("AKKick",(if Input:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then .006 else .013)*(if numbers then numbers.Kick else 1))
		if damage then hitUntil=os.clock()+.17 end
	end
end)
Run:BindToRenderStep("StreetAK",Enum.RenderPriority.Camera.Value+3,function()
	local cam=workspace.CurrentCamera
	if not cam then return end
	for c,gun in models do
		if not c.Parent or not c:GetAttribute("AKEquipped") or c:GetAttribute("HandsBusy") then gun:Destroy() models[c]=nil end
	end
	for _,user in Players:GetPlayers() do
		local c=user.Character
		local hand=c and c:FindFirstChild("RightHand")
		local root=c and c:FindFirstChild("HumanoidRootPart")
		if hand and root and c:GetAttribute("AKEquipped") and not c:GetAttribute("HandsBusy") then
			local gun=models[c]
			if not gun then
				gun=template:Clone()
				gun.Parent=workspace
				models[c]=gun
			end
			local pose=c:GetAttribute("LocalAKFrame")
			if pose then
				gun.CFrame=root.CFrame*pose
			else
				gun.CFrame=hand.CFrame*CFrame.Angles(0,math.pi/2,0)*CFrame.new(.66,.22,0)
			end
		end
	end
	hit.Visible=os.clock()<hitUntil
	local now=os.clock()
	local c=p.Character
	local canFire=ready() and c:GetAttribute("LocalStance")~="Slide"
	if canFire and c:GetAttribute("WallNormal") and (c:GetAttribute("PeekSide") or 0)==0 then canFire=false end
	if not canFire then firing=false queued=false raisedUntil=0 end
	local raised=canFire and (firing or queued or now<raisedUntil or Input:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)) or false
	if c and c:GetAttribute("AKEquipped") then
		c:SetAttribute("LocalAKReady",raised)
		if raised and not wasRaised then raiseAt=now+.10 end
		if raised~=wasRaised or (raised and now>=nextPose) then
			nextPose=now+.125
			remote:FireServer("pose",raised,math.asin(math.clamp(cam.CFrame.LookVector.Y,-1,1)))
		end
	end
	wasRaised=raised
	if firing or queued then
		if now>=nextShot and now>=raiseAt and (not c:GetAttribute("WallNormal") or (c:GetAttribute("CornerOut") or 0)>1.65) then
			queued=false
			raisedUntil=now+.42
			local numbers=Guns.Get(c:GetAttribute("WeaponId"))
			nextShot=os.clock()+(if numbers then numbers.Interval else .095)+.01
			remote:FireServer("fire",cam.CFrame.Position,cam.CFrame.LookVector)
		end
	end
end)
