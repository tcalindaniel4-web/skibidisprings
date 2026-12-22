-- Main menu and the in-game season panel share one screen and one input lock.
local Players=game:GetService("Players")
local Run=game:GetService("RunService")
local Input=game:GetService("UserInputService")
local Lighting=game:GetService("Lighting")
local p=Players.LocalPlayer
local gui=p:WaitForChild("PlayerGui")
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
label(home,"SEZONUL  01",58,105,250,24,16,"FFB9E6")
local location=label(home,"SKIBIDI\nSPRINGS",0,139,410,112,56)
location.Font=Enum.Font.GothamBlack
location.TextStrokeTransparency=.55
local play,playText=button(home,"PLAY",0,287,282,72,true)
playText.Text="SE ÎNCARCĂ"
playText.TextSize=21
local missions=button(home,"MISIUNI",0,375,282,50)
local settings=button(home,"SETĂRI",0,436,282,50)
local info=button(home,"COMENZI",0,497,282,50)
local wallet=label(home,"",790,26,350,34,23,"FFE699")
wallet.TextXAlignment=Enum.TextXAlignment.Right
local hint=label(home,"",0,556,550,36,14,"FFD6EB")
local card=frame(home,842,300,298,246,"140D25",.08)
round(card,"C84CFF")
frame(card,20,23,5,21,"FF3E94")
label(card,"BATTLE PASS",37,17,245,32,24)
local level=label(card,"",20,64,266,23,17,"E4CFF9")
local track=frame(card,20,101,258,8,"453256")
local bar=frame(track,0,0,0,8,"E94DFF")
local nextReward=label(card,"",20,122,266,29,17,"FFDF99")
local open=button(card,"RECOMPENSE",20,174,258,50)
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
	local xp=p:GetAttribute("SeasonXP") or 0
	local claimed=p:GetAttribute("SeasonClaimed") or 0
	if which=="BATTLE PASS" then
		label(body,"SEZONUL 01     /     "..xp.." XP     /     GRATUIT",0,0,580,26,16,"DE99FF")
		for i=1,5 do
			local y=32+(i-1)*53
			local row=frame(body,0,y,580,47,if i<=claimed then "163434" else "2C1B42")
			label(row,string.format("%02d     %d XP",i,i*100),16,0,170,47,17)
			label(row,"$"..remote:GetAttribute("Reward"..i),204,0,160,47,19,"FFDF99")
			if i==claimed+1 and xp>=i*100 then
				local claim=button(row,"REVENDICĂ",377,3,200,41)
				claim.Activated:Connect(function() remote:FireServer("claim",i) end)
			else
				label(row,if i<=claimed then "PRIMIT" elseif xp>=i*100 then "ÎN ORDINE" else "BLOCAT",412,0,160,47,15,"DFCDE9")
			end
		end
		local more=button(body,"MISIUNI",0,306,580,48)
		more.Activated:Connect(function() draw("MISIUNI") end)
	elseif which=="MISIUNI" then
		local minutes=p:GetAttribute("SeasonMinutes") or 0
		label(body,"+10 XP pentru fiecare minut în joc",0,0,580,36,19,"FFDA9A")
		for i,entry in {{"Joacă 5 minute",math.min(5,minutes).." / 5","+50 XP"},{"Vizitează Skibidi Springs",if p:GetAttribute("VisitedCity") then "1 / 1" else "0 / 1","+100 XP"}} do
			local row=frame(body,0,55+(i-1)*79,580,70,"281B3B")
			label(row,entry[1],14,0,300,70,19)
			label(row,entry[2],333,0,90,70,18)
			label(row,entry[3],451,0,120,70,18,"EB95FF")
		end
		label(body,"Bonusurile se acordă o singură dată pe sezon.",0,219,580,40,17,"E4CFF9")
		local back=button(body,"BATTLE PASS",0,300,580,52)
		back.Activated:Connect(function() draw("BATTLE PASS") end)
	elseif which=="SETĂRI" then
		label(body,"Câmp vizual  /  FOV",0,5,580,40,23)
		label(body,"Camera pe umăr se lărgește la alergare și se apropie la ochire.",0,54,580,32,16,"DAC6FA")
		for i,v in {72,77,82} do
			local option=button(body,tostring(v).."°",190*(i-1),112,177,62,(gui:GetAttribute("BaseFov") or 77)==v)
			option.Activated:Connect(function() gui:SetAttribute("BaseFov",v) draw("SETĂRI") end)
		end
		label(body,"Setarea se aplică în sesiunea curentă pe PC.",0,199,560,40,17)
	else
		for i,v in {"WASD    /    Deplasare          SHIFT    /    Sprint","SPACE    /    Salt                     C    /    Ghemuit sau slide","Q    /    Cover la perete       A, D    /    Spre colț","Click dreapta    /    Țintește sau ieși la colț","Click stânga    /    Trage      R    /    Reîncarcă","G    /    Inventar                     ALT    /    Meniu","X    /    Schimbă umărul     E    /    Caută în sertar"} do
			label(body,v,0,49*(i-1),580,46,18)
		end
	end
end

local function refresh()
	local xp=p:GetAttribute("SeasonXP")
	local ready=xp~=nil and p:GetAttribute("DataLoaded")
	local claimed=p:GetAttribute("SeasonClaimed") or 0
	xp=xp or 0
	level.Text="Nivel "..math.floor(xp/100).." / 5    •    "..xp.." XP"
	bar.Size=UDim2.fromScale(math.min(xp/500,1),1)
	nextReward.Text=if claimed>=5 then "Sezon complet" elseif xp>=(claimed+1)*100 then "Recompensă disponibilă" else "Urmează   $"..remote:GetAttribute("Reward"..(claimed+1))
	wallet.Text="$ "..(tostring(p:GetAttribute("Money") or 0):reverse():gsub("(%d%d%d)","%1."):reverse():gsub("^%.",""))
	hint.Text=if p:GetAttribute("SessionOnly") then "Test local  •  Progresul nu se salvează" else ""
	playText.Text=if entering then "INTRI ÎN JOC…" elseif ready then "PLAY" else "SE ÎNCARCĂ…"
	playText.TextSize=if ready and not entering then 32 else 20
	if page then draw(page) end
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
	if action=="retry" then entering=false refresh() toast("Încearcă din nou")
	elseif action=="notice" then toast(text) end
end)
for _,attr in {"SeasonXP","SeasonClaimed","Money","VisitedCity","SeasonMinutes","SessionOnly","DataLoaded"} do
	p:GetAttributeChangedSignal(attr):Connect(refresh)
end
p:GetAttributeChangedSignal("Playing"):Connect(entered)
gui:GetAttributeChangedSignal("SeasonOpen"):Connect(function()
	if gui:GetAttribute("SeasonOpen") then draw("BATTLE PASS") end
end)
play.Activated:Connect(start)
missions.Activated:Connect(function() draw("MISIUNI") end)
settings.Activated:Connect(function() draw("SETĂRI") end)
open.Activated:Connect(function() draw("BATTLE PASS") end)
info.Activated:Connect(function() draw("COMENZI") end)
close.Activated:Connect(function() draw(nil) end)
Input.InputBegan:Connect(function(key,used)
	if used or Input:GetFocusedTextBox() then return end
	if key.KeyCode==Enum.KeyCode.Return then start()
	elseif key.KeyCode==Enum.KeyCode.Backspace and page then draw(nil) end
end)
refresh()
entered()
