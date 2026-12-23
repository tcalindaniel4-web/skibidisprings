-- Main menu and the in-game season panel share one screen and one input lock.
local Players=game:GetService("Players")
local Run=game:GetService("RunService")
local Input=game:GetService("UserInputService")
local Lighting=game:GetService("Lighting")
local p=Players.LocalPlayer
local gui=p:WaitForChild("PlayerGui")
local SeasonPage=require(script.Parent:WaitForChild("UI"):WaitForChild("SeasonPage"))
local MissionsPage=require(script.Parent.UI:WaitForChild("MissionsPage"))
local SettingsPage=require(script.Parent.UI:WaitForChild("SettingsPage"))
local PresetsPage=require(script.Parent.UI:WaitForChild("PresetsPage"))
local function make(class,parent,props)
	local o=Instance.new(class)
	for k,v in props do o[k]=v end
	o.Parent=parent
	return o
end
local screen=make("ScreenGui",gui,{Name="SeasonMenu",ResetOnSpawn=false,ScreenInsets=Enum.ScreenInsets.None,DisplayOrder=90})
local function frame(parent,x,y,w,h,color,alpha)
	return make("Frame",parent,{Position=UDim2.fromOffset(x,y),Size=UDim2.fromOffset(w,h),BorderSizePixel=0,BackgroundColor3=Color3.fromHex(color),BackgroundTransparency=alpha or 0})
end
local function label(parent,text,x,y,w,h,size,color)
	return make("TextLabel",parent,{Text=text,Position=UDim2.fromOffset(x,y),Size=UDim2.fromOffset(w,h),TextSize=size,
		TextColor3=Color3.fromHex(color or "FFFFFF"),BackgroundTransparency=1,Font=Enum.Font.GothamBold,TextXAlignment=Enum.TextXAlignment.Left})
end
local function round(o,col)
	make("UICorner",o,{CornerRadius=UDim.new(0,12)})
	make("UIStroke",o,{Color=Color3.fromHex(col),Thickness=1.5,Transparency=.22,ApplyStrokeMode=Enum.ApplyStrokeMode.Border})
end
local function button(parent,text,x,y,w,h,primary)
	local o=make("TextButton",parent,{Name=text,Text="",Position=UDim2.fromOffset(x,y),Size=UDim2.fromOffset(w,h),
		BackgroundTransparency=if primary then .02 else .14,BackgroundColor3=Color3.fromHex(if primary then "E4143C" else "140E23")})
	round(o,if primary then "FF9A92" else "9667BF")
	local l=label(o,text,20,0,w-40,h,if primary then 30 else 18)
	l.Font=Enum.Font.GothamBlack
	l.TextXAlignment=Enum.TextXAlignment.Center
	if primary then
		make("UIGradient",o,{Rotation=12,Color=ColorSequence.new(Color3.new(1,1,1),Color3.fromRGB(142,40,130))})
	end
	return o,l
end
local shade=frame(screen,0,0,0,0,"090419")
shade.Size=UDim2.fromScale(1,1)
local fade=make("UIGradient",shade,{Transparency=NumberSequence.new({
	NumberSequenceKeypoint.new(0,.04),NumberSequenceKeypoint.new(.29,.55),NumberSequenceKeypoint.new(.55,.95),
	NumberSequenceKeypoint.new(.78,.68),NumberSequenceKeypoint.new(1,.1)})})
local base=frame(screen,0,0,1140,620,"000000",1)
base.AnchorPoint=Vector2.new(.5,.5)
base.Position=UDim2.fromScale(.5,.5)
local scale=make("UIScale",base,{})
local function fit()
	local size=screen.AbsoluteSize
	scale.Scale=math.min(size.X/1190,size.Y/680)
end
screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
fit()
local home=frame(base,0,0,1140,620,"000000",1)
frame(home,0,115,46,5,"FB2B66")
label(home,"SEASON  01",58,105,250,24,16,"FFB9E6")
local location=label(home,"SKIBIDI\nSPRINGS",0,139,410,112,56)
location.Font=Enum.Font.GothamBlack
location.TextStrokeTransparency=.55
local play,playText=button(home,"PLAY",0,287,282,72,true)
playText.Text="LOADING"
playText.TextSize=21
local missions=button(home,"MISSIONS",0,371,282,46)
local outfits=button(home,"OUTFITS",0,425,282,46)
local settings=button(home,"SETTINGS",0,479,282,46)
local info=button(home,"CONTROLS",0,533,282,46)
local wallet=label(home,"",790,26,350,34,23,"FFE699")
wallet.TextXAlignment=Enum.TextXAlignment.Right
local hint=label(home,"",0,584,550,30,14,"FFD6EB")
local card=frame(home,842,300,298,246,"140D25",.08)
round(card,"C84CFF")
frame(card,20,23,5,21,"FF3E94")
label(card,"BATTLE PASS",37,17,245,32,24)
local level=label(card,"",20,64,266,23,17,"E4CFF9")
local track=frame(card,20,101,258,8,"453256")
local bar=frame(track,0,0,0,8,"E94DFF")
local nextReward=label(card,"",20,122,266,29,17,"FFDF99")
local open=button(card,"REWARDS",20,174,258,50)
local dialog=frame(base,248,77,644,474,"120E21",.015)
round(dialog,"C656FF")
dialog.Visible=false
local title=label(dialog,"",32,19,540,50,27)
local close=button(dialog,"×",566,22,54,46)
local body=frame(dialog,32,83,580,358,"000000",1)
local popup=frame(base,340,10,460,49,"26133F",.02)
round(popup,"D262F9")
local notice=label(popup,"",0,0,460,49,19)
notice.TextXAlignment=Enum.TextXAlignment.Center
popup.Visible=false
local serial=0
local function toast(text)
	serial+=1
	local stamp=serial
	notice.Text=text
	popup.Visible=true
	popup.Position=UDim2.fromOffset(340,-42)
	game:GetService("TweenService"):Create(popup,TweenInfo.new(.24,Enum.EasingStyle.Quart),{Position=UDim2.fromOffset(340,10)}):Play()
	task.delay(3,function() if serial==stamp then popup.Visible=false end end)
end
local entering=false
local scene=true
local clock=Lighting.ClockTime
local oldFov=workspace.CurrentCamera.FieldOfView
local tint=make("ColorCorrectionEffect",Lighting,{Name="LobbyNight",Contrast=.08,Saturation=.14,TintColor=Color3.fromRGB(224,211,255)})
local lights=make("Folder",workspace,{Name="LobbyLighting"})
local function lamp(x,y,z,color,range,power)
	local part=make("Part",lights,{Position=Vector3.new(x,y,z),Anchored=true,Transparency=1,CanCollide=false,CanQuery=false,CanTouch=false})
	make("PointLight",part,{Color=Color3.fromHex(color),Range=range,Brightness=power})
end
lamp(2960,12,-44,"FF9A42",30,6)
lamp(2951,23,-43,"FFBD68",25,3)
lamp(2983,10,-54,"246CFF",38,7)
lamp(2930,8,-51,"FF1758",38,6)
lamp(2971,6,-76,"6541FC",35,3)
lamp(2952,4,-72,"FF3055",32,3)
local function camera()
	if not scene then return end
	local cam=workspace.CurrentCamera
	cam.CameraType=Enum.CameraType.Scriptable
	cam.FieldOfView=51
	local target=Vector3.new(2960,17,-36)
	cam.CFrame=CFrame.lookAt(Vector3.new(2973+4*math.sin(time()*.14),10,-101),target)
	cam.Focus=CFrame.new(target)
	Lighting.ClockTime=18.55
	Input.MouseBehavior=Enum.MouseBehavior.Default
	Input.MouseIconEnabled=true
end
gui:SetAttribute("CursorFree",true)
Run:BindToRenderStep("LobbyScene",Enum.RenderPriority.Last.Value,camera)
local remote=game.ReplicatedStorage:WaitForChild("SeasonLobby")
local page
local function draw(which)
	page=which
	dialog.Visible=which~=nil
	home.Visible=scene and not which
	shade.Visible=scene or which~=nil
	fade.Enabled=scene and not which
	shade.BackgroundTransparency=if which then .28 else 0
	if which~="BATTLE PASS" then SeasonPage.Hide() end
	if which~="MISSIONS" then MissionsPage.Hide() end
	if which~="SETTINGS" then SettingsPage.Hide() end
	if which~="OUTFITS" then PresetsPage.Hide() end
	body:ClearAllChildren()
	if not which then
		if not scene then
			gui:SetAttribute("SeasonOpen",false)
			gui:SetAttribute("CursorFree",false)
		end
		return
	end
	gui:SetAttribute("CursorFree",true)
	title.Text=which
	if which=="BATTLE PASS" then
		SeasonPage.Fill(body)
	elseif which=="MISSIONS" then
		MissionsPage.Fill(body)
	elseif which=="SETTINGS" then
		SettingsPage.Fill(body)
	elseif which=="OUTFITS" then
		PresetsPage.Show(body)
	else
		for i,v in {"WASD    /    Move                 SHIFT    /    Sprint","SPACE    /    Jump                 C    /    Crouch or slide","Q    /    Take cover            A, D    /    Move to the corner","Right click    /    Aim, or peek at a corner","Left click    /    Fire           R    /    Reload","G    /    Inventory             ALT    /    Free the cursor","X    /    Swap shoulder       E    /    Pick up, search, use"} do
			label(body,v,0,49*(i-1),580,46,18)
		end
	end
end

local function refresh()
	local xp=p:GetAttribute("SeasonXP")
	local ready=xp~=nil and p:GetAttribute("DataLoaded")
	local reached=p:GetAttribute("SeasonLevel") or 0
	local gained,need=SeasonPage.Progress(xp or 0,reached)
	level.Text="Level "..reached.." / 50"
	bar.Size=UDim2.fromScale(if need then gained/need else 1,1)
	nextReward.Text=if need then gained.." / "..need.." XP" else "Season complete"
	wallet.Text="$ "..(tostring(p:GetAttribute("Money") or 0):reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,",""))
	hint.Text=if p:GetAttribute("SessionOnly") then "Local test  •  Progress is not saved" else ""
	playText.Text=if entering then "ENTERING…" elseif ready then "PLAY" else "LOADING…"
	playText.TextSize=if ready and not entering then 32 else 20
end
local function start()
	if not scene or entering or page or not p:GetAttribute("DataLoaded") or not p:GetAttribute("SeasonXP") then return end
	entering=true
	refresh()
	remote:FireServer("play")
	task.delay(12,function()
		if scene and entering then entering=false refresh() end
	end)
end
local function entered()
	if not scene or not p:GetAttribute("Playing") then return end
	local c=p.Character or p.CharacterAdded:Wait()
	local hum=c:WaitForChild("Humanoid")
	scene=false
	Run:UnbindFromRenderStep("LobbyScene")
	lights:Destroy()
	tint:Destroy()
	Lighting.ClockTime=clock
	local cam=workspace.CurrentCamera
	cam.CameraSubject=hum
	cam.FieldOfView=oldFov
	cam.CameraType=Enum.CameraType.Custom
	draw(nil)
end
remote.OnClientEvent:Connect(function(action,text)
	if action=="retry" then entering=false refresh() toast("Try again")
	elseif action=="notice" then toast(text) end
end)
SeasonPage.Mount(refresh)
MissionsPage.Mount()
SettingsPage.Mount()
PresetsPage.Mount()
for _,attr in {"SeasonXP","SeasonLevel","Money","SessionOnly","DataLoaded"} do
	p:GetAttributeChangedSignal(attr):Connect(refresh)
end
p:GetAttributeChangedSignal("Playing"):Connect(entered)
gui:GetAttributeChangedSignal("SeasonOpen"):Connect(function()
	-- the side menu names the page it wants
	if gui:GetAttribute("SeasonOpen") then draw(gui:GetAttribute("LobbyPage") or "BATTLE PASS") end
end)
play.Activated:Connect(start)
missions.Activated:Connect(function() draw("MISSIONS") end)
settings.Activated:Connect(function() draw("SETTINGS") end)
outfits.Activated:Connect(function() draw("OUTFITS") end)
open.Activated:Connect(function() draw("BATTLE PASS") end)
info.Activated:Connect(function() draw("CONTROLS") end)
close.Activated:Connect(function() draw(nil) end)
Input.InputBegan:Connect(function(key,used)
	if used or Input:GetFocusedTextBox() then return end
	if key.KeyCode==Enum.KeyCode.Return then start()
	elseif key.KeyCode==Enum.KeyCode.Backspace and page then draw(nil) end
end)
refresh()
entered()
