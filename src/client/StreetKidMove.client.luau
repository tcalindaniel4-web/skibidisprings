-- Street Kid R15. Every client poses nearby players from their replicated motion.
local Players = game:GetService("Players")
local Run = game:GetService("RunService")
local Input = game:GetService("UserInputService")
local Gui = game:GetService("GuiService")
local player = Players.LocalPlayer
local clips = require(script.Parent:WaitForChild("StreetKidMotion"))
for name,clip in require(script.Parent:WaitForChild("StreetKidRifleJump")) do
	clips[name] = clip
end
local inventory = require(script.Parent:WaitForChild("UI"):WaitForChild("InventoryState"))
local names = {"Root","Waist","Neck","LeftShoulder","LeftElbow","LeftWrist","LeftHip","LeftKnee","LeftAnkle",
	"RightShoulder","RightElbow","RightWrist","RightHip","RightKnee","RightAnkle"}

for _, clip in clips do
	for i, row in clip do
		local pose = {}
		for j = 1, #names do
			local k = 3*j - 1
			local v = Vector3.new(row[k],row[k+1],row[k+2])/1000
			pose[j] = v.Magnitude > 0 and CFrame.fromAxisAngle(v.Unit,v.Magnitude) or CFrame.identity
		end
		pose[1] += Vector3.yAxis * (row[1]/1000)
		clip[i] = pose
	end
end

-- Build poses once from the avatar's R15 attachment offsets. Preserve the
-- horizontal foot path of the Meshy walk, solving knees for a lower pelvis.
local function align(a,b)
	local axis = a:Cross(b)
	if axis.Magnitude < 1e-6 then return CFrame.identity end
	return CFrame.fromAxisAngle(axis.Unit,a:Angle(b))
end

local function inCover(mode)
	return mode=="Cover" or mode=="LowCover"
end
local function lowerPose(source,idle,cover,duck)
	local pose = table.clone(source)
	local depth = if duck then (if idle then 1.06 else .96) elseif cover then .17 elseif idle then 1.01 else .88
	local pelvis = CFrame.new(0,-depth,if duck then .26 elseif cover then .32 else .18)
		* CFrame.Angles(if duck then -.29 elseif cover then 0 else -.32,0,0)
	pose[1] = pelvis
	pose[2] = CFrame.Angles(if duck then -.24 elseif cover then -.06 else -.30,0,0)
	pose[3] = CFrame.Angles(if duck then .45 elseif cover then .06 else .54,0,0)
	for _,i in {7,13} do
		local side = if i==7 then -1 else 1
		local thigh = Vector3.new(.034*side,-.68,-.02)
		local shin = Vector3.new(.023*side,-.75,.055)
		local socket = Vector3.new(.35*side,-.22,-.024)
		local origin = pelvis*socket
		local base = source[1]*CFrame.new(socket)*source[i]
		local ankle = (base*CFrame.new(thigh)*source[i+1])*shin
		local x = if idle then side*.52 else side*.49+math.clamp(ankle.X-side*.40,-.31,.31)
		local z = if duck then (if idle then -.16+side*.18 else math.clamp(ankle.Z-.15,-.55,.18)) elseif cover then -.31 elseif idle then -.08+side*.24 else math.clamp(ankle.Z,-.65,.62)
		local lift = if idle then 0 else math.clamp(ankle.Y+1.65,0,.27)
		local delta = Vector3.new(x,-1.65+lift,z)-origin
		local len = math.min(delta.Magnitude,thigh.Magnitude+shin.Magnitude-.005)
		local axis = delta.Unit
		local pole = Vector3.new(side*.45,0,-1)
		local along = (len*len+thigh:Dot(thigh)-shin:Dot(shin))/(2*len)
		local knee = axis*along+(pole-axis*axis:Dot(pole)).Unit*math.sqrt(math.max(0,thigh:Dot(thigh)-along*along))
		local twist = CFrame.Angles(0,-side*.22,0)
		local upper = align(twist*thigh,knee)*twist
		local lower = align(twist*shin,axis*len-knee)*twist
		pose[i] = pelvis.Rotation:Inverse()*upper
		pose[i+1] = upper:Inverse()*lower
		pose[i+2] = lower:Inverse()*CFrame.Angles(0,-side*.14,0)
		pose[i-3] = CFrame.Angles(if cover then .12 else .28,0,-side*.24)
		pose[i-2] = CFrame.Angles(if cover then .56 else .92,0,0)
		pose[i-1] = CFrame.identity
	end
	return pose
end

clips.RestLow = {lowerPose(clips.LowFront[23],true,false)}
clips.RestLowWall = {lowerPose(clips.LowFront[23],true,true,true)}
clips.RestWall = {lowerPose(clips.LowFront[23],true,true)}
for _,key in {"LowLeft","LowRight","LowFront","LowBack"} do
	local wallClip,duckClip = {},{}
	for i,pose in clips[key] do
		duckClip[i] = lowerPose(pose,false,true,true)
		wallClip[i] = lowerPose(pose,false,true)
		clips[key][i] = lowerPose(pose,false,false)
	end
	clips["Wall"..key] = wallClip
	clips["Duck"..key] = duckClip
end

-- Source frames at takeoff, contact and recovery (zero based).
local jumps = {
	StillJump = {12,33,46},
	RunningJump = {0,18,24},
}
local active = {}
local function bind(character)
	local hum = character:WaitForChild("Humanoid",10)
	local root = character:WaitForChild("HumanoidRootPart",10)
	if not hum or not root or not character:GetAttribute("StreetKidV7") then return end
	local deadline = os.clock()+8
	local joints = {}
	for i,name in names do
		local joint = character:FindFirstChild(name,true)
		while not joint and character.Parent and os.clock()<deadline do
			task.wait(0.1)
			joint = character:FindFirstChild(name,true)
		end
		if not joint or not (joint:IsA("AnimationConstraint") or joint:IsA("Motor6D")) then return end
		joints[i] = joint
	end
	active[character] = {hum=hum,root=root,joints=joints,pose={},phase=0,weight=0}
end

local function watch(p)
	p.CharacterAdded:Connect(bind)
	p.CharacterRemoving:Connect(function(c) active[c]=nil end)
	if p.Character then task.spawn(bind,p.Character) end
end
Players.PlayerAdded:Connect(watch)
for _,p in Players:GetPlayers() do watch(p) end

local storage = game:GetService("ReplicatedStorage")
local slideTime = 0.78
local function setMode(s,mode)
	if s.mode == mode then return end
	s.corner = nil
	s.coverMove = nil
	s.root.Parent:SetAttribute("CornerOut",nil)
	s.mode = mode
	s.edge = 0
	s.root.Parent:SetAttribute("PeekSide",nil)
	s.root.Parent:SetAttribute("WallNormal",if inCover(mode) then s.normal else nil)
	s.elapsed = 0
	s.root.Parent:SetAttribute("LocalStance",mode)
	local relay = storage:FindFirstChild("StreetKidStance")
	if relay then relay:FireServer(mode) end
end

local function wall(s,dir,range,offset)
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = {s.root.Parent}
	params.RespectCanCollide = true
	local floor = s.root.Position - Vector3.yAxis*(s.hum.HipHeight+s.root.Size.Y*.5) + (offset or Vector3.zero)
	local function sample(height)
		return workspace:Raycast(floor+Vector3.yAxis*height,dir*range,params)
	end
	local hit = sample(1.47) or sample(2.05)
	if not hit or math.abs(hit.Normal.Y)>.28 or hit.Normal:Dot(dir)>-.64 then return end
	local model=hit.Instance:FindFirstAncestorOfClass("Model")
	if model and model:FindFirstChildOfClass("Humanoid") then return end
	if not hit.Instance.Anchored and hit.Instance.AssemblyLinearVelocity.Magnitude>2.5 then return end
	local second=sample(1.92)
	if not second or second.Normal:Dot(hit.Normal)<.85 then second=sample(1.1) end
	if not second or second.Normal:Dot(hit.Normal)<.85 or math.abs(second.Distance-hit.Distance)>.65 then return end
	local high=sample(4.35)
	return hit,high~=nil and high.Normal:Dot(hit.Normal)>.85 and math.abs(high.Distance-hit.Distance)<.55
end

Input.InputBegan:Connect(function(input,used)
	if used or Input.MouseBehavior~=Enum.MouseBehavior.LockCenter or Input:GetFocusedTextBox() or Gui.MenuIsOpen then return end
	local s = active[player.Character]
	if not s or s.rotate==nil or s.hum.Health<=0 or s.hum.SeatPart then return end
	local key = input.KeyCode
	if key==Enum.KeyCode.Space then setMode(s,nil) return end
	if s.hum.FloorMaterial==Enum.Material.Air or s.mode=="Slide" then return end
	local forward = (workspace.CurrentCamera.CFrame.LookVector*Vector3.new(1,0,1)).Unit
	if key==Enum.KeyCode.C or key==Enum.KeyCode.LeftControl then
		if inCover(s.mode) then
			local _,tall=wall(s,-s.normal,4.1)
			s.manualLow=s.mode=="Cover" or not tall
			setMode(s,if s.manualLow then "LowCover" else "Cover")
		elseif s.mode then setMode(s,nil)
		elseif Input:IsKeyDown(Enum.KeyCode.LeftShift) and not s.root.Parent:GetAttribute("HandsBusy") and s.root.AssemblyLinearVelocity:Dot(forward)>14
			and os.clock() >= (s.nextSlide or 0) then
			s.slideDir = s.hum.MoveDirection.Magnitude>.5 and s.hum.MoveDirection.Unit or forward
			s.nextSlide = os.clock()+1.45
			setMode(s,"Slide")
		else setMode(s,"Crouch") end
	elseif key==Enum.KeyCode.Q and not s.root.Parent:GetAttribute("HandsBusy") then
		if inCover(s.mode) then setMode(s,nil) return end
		local hit,tall = wall(s,forward,3.8)
		if hit then
			s.normal = (hit.Normal*Vector3.new(1,0,1)).Unit
			s.manualLow=s.mode=="Crouch"
			setMode(s,if s.manualLow or not tall then "LowCover" else "Cover")
		end
	end
end)

-- PlayerModule writes movement at input priority. Reapply the constrained
-- direction after that write, before the next character physics step.
Run:BindToRenderStep("StreetCornerMove",Enum.RenderPriority.Input.Value+5,function()
	local s=active[player.Character]
	if s and s.coverMove and inCover(s.mode) and s.hum.Health>0 then
		s.hum:Move(s.coverMove,false)
	end
end)

local function stanceSpeed(s,dt,locked)
	local h = s.hum
	if not s.mode then return end
	s.elapsed += dt
	if h:GetState()==Enum.HumanoidStateType.Jumping or h:GetState()==Enum.HumanoidStateType.Freefall then
		setMode(s,nil)
	elseif s.mode=="Slide" then
		local f = s.elapsed/slideTime
		if not locked or f>=1 or wall(s,s.slideDir,1.65) then
			setMode(s,nil)
		else
			h:Move(s.slideDir,false)
			return math.round(5+22*(1-f*f))
		end
	elseif inCover(s.mode) then
		local axis = Vector3.yAxis:Cross(s.normal)
		local character = s.root.Parent
		local out = locked and character:GetAttribute("AKEquipped") and character:GetAttribute("LocalAKReady") and Input:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
		if out and s.edge and s.edge~=0 and not s.corner then s.corner=s.root.Position end
		if s.corner then
			local displacement=(s.root.Position-s.corner):Dot(axis)
			local goal=if out then s.edge*2.35 else 0
			local errorX=goal-displacement
			if locked and Input:IsKeyDown(Enum.KeyCode.S) then setMode(s,nil) return end
			if math.abs(displacement)>4 or not wall(s,-s.normal,4.1,-axis*displacement) then setMode(s,nil) return end
			if out or math.abs(errorX)>.09 then
				local direction=axis*math.sign(errorX)
				if out and math.abs(errorX)>.08 then
					local floor=s.root.Position-Vector3.yAxis*(h.HipHeight+s.root.Size.Y*.5)
					local params=RaycastParams.new()
					params.FilterDescendantsInstances={character}
					params.RespectCanCollide=true
					if not workspace:Raycast(floor+direction*.65+Vector3.yAxis,Vector3.new(0,-2.5,0),params) then
						s.coverMove=Vector3.zero h:Move(Vector3.zero,false) return 0
					end
				end
				s.coverMove=if math.abs(errorX)<.06 then Vector3.zero else direction
				h:Move(s.coverMove,false)
				character:SetAttribute("CornerOut",math.abs(displacement))
				return math.min(10,math.abs(errorX)*15)
			end
			s.corner=nil
			character:SetAttribute("CornerOut",nil)
		end
		local hit,tall = wall(s,-s.normal,4.1)
		if not hit then setMode(s,nil) return end
		if not tall and s.mode=="Cover" then setMode(s,"LowCover") end
		local tangent = Vector3.yAxis:Cross(s.normal)
		local along = 0
		if locked then
			if Input:IsKeyDown(Enum.KeyCode.S) then setMode(s,nil) return end
			along = (Input:IsKeyDown(Enum.KeyCode.D) and 1 or 0) - (Input:IsKeyDown(Enum.KeyCode.A) and 1 or 0)
		end
		-- Stop before the shoulder leaves the wall, even if the key stays held.
		local edge = 0
		for _,side in {-1,1} do
			local probe = wall(s,-s.normal,hit.Distance+.42,tangent*side*1.08)
			if not probe or probe.Normal:Dot(s.normal)<.93 then
				if along==side or edge==0 then edge=side end
				if along==side then along=0 end
			end
		end
		s.edge = edge
		if s.root.Parent:GetAttribute("PeekSide")~=edge then s.root.Parent:SetAttribute("PeekSide",edge) end
		local correction = math.clamp(((if s.mode=="LowCover" then 1.28 else 1.06)-hit.Distance)*3,-1,1)
		s.coverMove=tangent*along+s.normal*correction
		h:Move(s.coverMove,false)
		return if s.mode=="LowCover" then 3.8 else 5
	else return 6 end
end

-- Index clockwise from camera forward. Diagonal speed is independent of key count.
local speeds = {16,16,12,11,9,11,12,16}
local function sector(localMove)
	return math.round(math.atan2(localMove.X,-localMove.Z)/(math.pi/4))%8+1
end

-- Follow the view with the spine first. Hysteresis prevents shuffling at the limit.
local function aim(s,dt,cam,facing)
	local root = s.root
	local relative = root.CFrame:ToObjectSpace(facing).LookVector
	local yaw = math.atan2(-relative.X,-relative.Z)
	local moving = s.hum.MoveDirection.Magnitude > 0.1
	local speed = 0
	local aiming = root.Parent:GetAttribute("AKEquipped") and root.Parent:GetAttribute("LocalAKReady")
	if moving or aiming then speed = if aiming then 32 else 19 else yaw = 0 end
	if speed > 0 then
		local step = yaw*(1-math.exp(-speed*dt))
		root.CFrame *= CFrame.Angles(0,step,0)
		yaw -= step
	end
	local alpha = 1-math.exp(-15*dt)
	local pitch = math.asin(math.clamp(cam.CFrame.LookVector.Y,-1,1))
	s.yaw += (math.clamp(yaw,-1.12,1.12)-s.yaw)*alpha
	if speed == 0 then pitch = 0 end
	s.pitch += (math.clamp(pitch,-0.75,0.75)-s.pitch)*alpha
end

local function singleJump(s,h,state,dt)
	local jumping=Enum.HumanoidStateType.Jumping
	if s.jumpLock then h.Jump=false end
	local airborne=state==jumping or state==Enum.HumanoidStateType.Freefall or h.FloorMaterial==Enum.Material.Air
	if s.jumpLock and not airborne and not h.SeatPart then
		local check=s.floorCheck
		if not check then
			check=RaycastParams.new()
			check.FilterDescendantsInstances={s.root.Parent}
			check.RespectCanCollide=true
			s.floorCheck=check
		end
		local height=h.HipHeight+s.root.Size.Y*.5+.28
		airborne=math.abs(s.root.AssemblyLinearVelocity.Y)>4 or not workspace:Raycast(s.root.Position,-Vector3.yAxis*height,check)
	end
	s.inAir=airborne
	if airborne then
		s.grounded=0
		if not s.jumpLock and h:GetStateEnabled(jumping) then
			h:SetStateEnabled(jumping,false)
			s.jumpLock=true
		end
	elseif s.jumpLock then
		s.grounded=(s.grounded or 0)+dt
		if s.grounded>=.13 and not Input:IsKeyDown(Enum.KeyCode.Space) and not Input:IsGamepadButtonDown(Enum.UserInputType.Gamepad1,Enum.KeyCode.ButtonA) then
			h.Jump=false
			h:SetStateEnabled(jumping,true)
			s.jumpLock=nil
		end
	end
end

local function control(s,dt)
	s.yaw,s.pitch = s.yaw or 0,s.pitch or 0
	local h,root,cam = s.hum,s.root,workspace.CurrentCamera
	local state = h:GetState()
	singleJump(s,h,state,dt)
	local onFoot = state == Enum.HumanoidStateType.Running or state == Enum.HumanoidStateType.Landed
		or state == Enum.HumanoidStateType.Jumping or state == Enum.HumanoidStateType.Freefall
	local enabled = onFoot and cam and cam.CameraType == Enum.CameraType.Scriptable and cam.CameraSubject == h
		and Input.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
	if not enabled then
		setMode(s,nil)
		if s.rotate ~= nil then h.AutoRotate = s.rotate s.rotate = nil end
		local cap = root.Parent:GetAttribute("SpeedCap")
		if s.applied and h.WalkSpeed == s.applied then h.WalkSpeed = 16 end
		s.applied = nil
		if cap and h.WalkSpeed == 16 then h.WalkSpeed = 16*cap s.applied = h.WalkSpeed end
		s.yaw,s.pitch,s.turn = 0,0,nil
		return
	end
	if s.rotate == nil then s.rotate = h.AutoRotate end
	h.AutoRotate = false
	local look = cam.CFrame.LookVector * Vector3.new(1,0,1)
	if look.Magnitude < 0.01 then return end
	local facing = CFrame.lookAt(root.Position,root.Position+look.Unit)
	local locked = Input.MouseBehavior == Enum.MouseBehavior.LockCenter and not Gui.MenuIsOpen and not Input:GetFocusedTextBox()
	if inCover(s.mode) then
		local exposed = (s.edge or 0)~=0 and root.Parent:GetAttribute("AKEquipped") and root.Parent:GetAttribute("LocalAKReady")
		local target = if exposed then facing else CFrame.lookAt(root.Position,root.Position+s.normal)
		root.CFrame = root.CFrame:Lerp(target,1-math.exp(-14*dt))
		s.yaw += ((if exposed then 0 else (s.edge or 0)*1.26)-s.yaw)*(1-math.exp(-11*dt))
		s.pitch = 0
	elseif locked and s.mode~="Slide" then
		aim(s,dt,cam,facing)
	end
	if h.WalkSpeed ~= 16 and h.WalkSpeed ~= s.applied then return end
	local dir = if h.MoveDirection.Magnitude > 0.1 then sector(facing:VectorToObjectSpace(h.MoveDirection)) else 1
	local speed = speeds[dir]
	if locked and Input:IsKeyDown(Enum.KeyCode.Z) then
		speed = 6
	elseif locked and Input:IsKeyDown(Enum.KeyCode.LeftShift) and (dir==1 or dir==2 or dir==8) then
		speed = 24
	end
	speed = stanceSpeed(s,dt,locked) or speed
	-- busy hands: no sprint, and slower with something heavy
	local cap = root.Parent:GetAttribute("SpeedCap")
	if cap then speed = math.min(speed,16)*cap end
	if h.WalkSpeed ~= speed then h.WalkSpeed = speed end
	s.applied = h.WalkSpeed
end

-- Keep the wider tactical stance when carrying an item.
local function directionalPose(i,target,dir,phase)
	local side = if dir==2 or dir==3 or dir==4 then 1 elseif dir==6 or dir==7 or dir==8 then -1 else 0
	if dir==3 or dir==7 then
		local left = i>=7 and i<=9
		if left or i>=13 then
			local leg = if left then -1 else 1
			local t = phase*math.pi*2 + (if left then math.pi else 0)
			local lift = math.max(0,math.cos(t))
			local spread = side*0.33*math.sin(t)+leg*0.17
			local bend = 0.22+0.65*lift
			if i==7 or i==13 then return CFrame.Angles(0,-side*0.14,spread)*CFrame.Angles(bend*0.55,0,0) end
			if i==8 or i==14 then return CFrame.Angles(-bend,0,0) end
			return CFrame.Angles(bend*0.45,0,-spread)
		end
		if i==1 then return CFrame.new(0,-0.09+0.05*math.cos(phase*4*math.pi),0)*CFrame.Angles(0,-side*0.16,-side*0.075) end
		if i==2 then return CFrame.Angles(0,side*0.13,0)*CFrame.identity:Lerp(target,0.35) end
		return CFrame.identity:Lerp(target,0.5)
	elseif dir==2 or dir==8 then
		if i==1 then return CFrame.Angles(0,-side*0.65,-side*0.06)*target end
		if i==2 then return CFrame.Angles(0,side*0.45,0)*target end
		if i==3 then return CFrame.Angles(0,side*0.20,0)*target end
	elseif dir==4 or dir==6 then
		if i==2 then return CFrame.Angles(0,-side*0.38,0)*target end
		if i==3 then return CFrame.Angles(0,-side*0.20,0)*target end
	end
	return target
end

-- Sample the forward clips between their two passing poses. Keep wrists
-- relaxed and elbows bent rather than shrinking each joint toward bind pose.
local function swing(i,dir,phase)
	local t = 0.5+0.5*math.cos(2*math.pi*phase)*(if dir==3 then 1 else -1)
	local walk = clips.Walk[7][i]:Lerp(clips.Walk[24][i],t)
	local run = clips.Run[1][i]:Lerp(clips.Run[12][i],t)
	local amount = if i==4 or i==10 then 0.55 elseif i==5 or i==11 then 0.46 else 0.25
	return walk:Lerp(run,amount)
end

-- Street Kid uses translation-only R15 rig attachments. Work in root space
-- so the two arms and the stock follow the same animated torso this step.
local function childFrame(parent,joint)
	return parent*joint.Attachment0.CFrame*joint.Transform*joint.Attachment1.CFrame:Inverse()
end

local function grip(joints,index,torso,hand,side)
	local shoulder,elbow,wrist=joints[index],joints[index+1],joints[index+2]
	local start=shoulder.Attachment0.Position
	local upper=elbow.Attachment0.Position-shoulder.Attachment1.Position
	local lower=wrist.Attachment0.Position-elbow.Attachment1.Position
	local target=torso:ToObjectSpace(hand)
	local delta=target*wrist.Attachment1.Position-start
	local a,b=upper.Magnitude,lower.Magnitude
	local d=math.clamp(delta.Magnitude,math.abs(a-b)+.001,a+b-.001)
	local axis=if delta.Magnitude>.001 then delta.Unit else -Vector3.zAxis
	local pole=Vector3.new(.45*side,-1,.3)
	local bend=pole-axis*pole:Dot(axis)
	if bend.Magnitude<.001 then bend=axis:Cross(Vector3.zAxis) end
	local along=(a*a-b*b+d*d)/(2*d)
	local mid=axis*along+bend.Unit*math.sqrt(math.max(0,a*a-along*along))
	local top=align(upper.Unit,mid.Unit)
	local fore=align(lower.Unit,(axis*d-mid).Unit)
	shoulder.Transform=top
	elbow.Transform=top:Inverse()*fore
	wrist.Transform=fore:Inverse()*target.Rotation
end

local function holdAK(c,s,dt,speed,resting)
	local j=s.joints
	if not j[1]:IsA("AnimationConstraint") then return end
	local localUser=c==player.Character
	local raised=if localUser then c:GetAttribute("LocalAKReady") else c:GetAttribute("AKReady")
	local reload=c:GetAttribute("AKLoading")
	local aiming=raised and not reload and s.mode~="Slide"
	local a=s.shoulder or 0
	a+=((if aiming then 1 else 0)-a)*(1-math.exp(-dt*22))
	s.shoulder=a
	local pelvis=childFrame(CFrame.identity,j[1])
	local facing=if localUser then s.root.CFrame:VectorToObjectSpace(workspace.CurrentCamera.CFrame.LookVector)
		else CFrame.fromOrientation(c:GetAttribute("AKPitch") or 0,0,0).LookVector
	if localUser and a>.01 then
		local cam=workspace.CurrentCamera
		if not s.aimParams then
			s.aimParams=RaycastParams.new()
			s.aimParams.FilterDescendantsInstances={c}
		end
		local hit=workspace:Raycast(cam.CFrame.Position,cam.CFrame.LookVector*500,s.aimParams)
		if hit then
			local goal=s.root.CFrame:PointToObjectSpace(hit.Position)-Vector3.new(.45,-1,0)
			if goal:Dot(facing)>3 then facing=goal.Unit end
		end
	end
	local yaw=math.clamp(math.atan2(-facing.X,-facing.Z),-1.42,1.42)
	local pitch=math.asin(math.clamp(facing.Y,-.91,.91))
	local aim=CFrame.fromOrientation(pitch,yaw,0)
	local tuck=s.tuck or 0
	tuck+=((if inCover(s.mode) and not aiming then 1 else 0)-tuck)*(1-math.exp(-dt*15))
	s.tuck=tuck
	local low=s.mode=="Crouch" or s.mode=="LowCover"
	-- Keep the normal standing animation and release the support hand at rest.
	local relax=s.relax or (if resting and not reload then 1 else 0)
	relax+=((if resting and not reload then 1 else 0)-relax)*(1-math.exp(-dt*12))
	s.relax=relax
	local down=relax*(1-a)*(1-tuck)
	local twist=CFrame.fromOrientation(pitch*(if low then .18 else .45)-(if low then .44 else 0),yaw-.58,0)
	j[2].Transform=j[2].Transform:Lerp(pelvis.Rotation:Inverse()*twist,(1-down)*(1-tuck)*(if low then .14+.67*a else .40+.59*a))
	local torso=childFrame(pelvis,j[2])
	local shoulder=torso*j[10].Attachment0.Position
	local wave=math.sin(s.phase*math.pi*2)*math.min(speed/16,1)
	local kick=math.max(0,1-(os.clock()-(c:GetAttribute("LocalAKShot") or -1))/.105)
	local carry=CFrame.fromOrientation(-.35+.055*wave,.07+.045*wave,-.14)
	if reload then carry=CFrame.fromOrientation(.21,.59,-.48) end
	local rotation=carry:Lerp(aim,a)*CFrame.Angles(.042*kick,0,0)
	local stock=shoulder+aim:VectorToWorldSpace(Vector3.new(-.045,-.21+.23*a,-.09+.085*kick))
	local center=CFrame.new(stock)*rotation*CFrame.new(0,.01,-1.69)
	-- When pressed against a wall, carry the AK muzzle up on the right.
	local tucked=CFrame.new(shoulder+Vector3.new(.42,-.19,-.57))*CFrame.fromOrientation(1.27,-.18,.06)
	center=center:Lerp(tucked,tuck)
	local gripOffset=CFrame.new(.035,-.22,.66)*CFrame.Angles(1.02,0,-.28)
	if down>.001 then
		local breath=math.sin(os.clock()*2.1)
		-- Low, diagonal carry across the waist with both hands on the rifle.
		local relaxed=CFrame.new(shoulder+Vector3.new(-.77,-1.34+.035*breath,-.82))
			*CFrame.fromOrientation(-.39+.018*breath,1.14,-.12)
		center=center:Lerp(relaxed,down)
	end
	local right=center*gripOffset
	local left=center*CFrame.new(-.09,-.07,-.34)*CFrame.Angles(1.26,0,1.15)
	grip(j,10,torso,right,1)
	local free={j[4].Transform,j[5].Transform,j[6].Transform}
	grip(j,4,torso,left,-1)
	for i=4,6 do j[i].Transform=j[i].Transform:Lerp(free[i-3],tuck) end
	c:SetAttribute("LocalAKFrame",center*CFrame.Angles(0,math.pi/2,0))
end

-- Add motion above the pelvis only, keeping the planted feet and camera independent.
local function crouchMotion(s,dt,speed,rest)
	local t = ((s.breath or 0)+dt)%(math.pi*10)
	s.breath = t
	local stride = s.stride or 0
	stride += ((if rest then 0 else math.clamp(speed/4,0,1))-stride)*(1-math.exp(-dt*10))
	s.stride = stride
	local phase = s.phase*2*math.pi
	local scale = if s.mode=="LowCover" then .7 else 1
	local breath = (.052*math.sin(2*t)+.012*math.sin(4*t))*(1-.65*stride)
	local pitch = breath + stride*(.038*math.sin(2*phase-.5)-.032)
	local yaw = .032*math.sin(1.4*t)+.115*stride*math.sin(phase)
	local roll = .023*math.sin(2*t+.8)+.065*stride*math.sin(phase-.65)
	return CFrame.fromOrientation(pitch*scale,yaw*scale,roll*scale)
end

local handPose = require(script.Parent:WaitForChild("HandPose"))
local handKit = {childFrame=childFrame,grip=grip,align=align,low=clips.RestLow[1]}

local function update(c,s,dt)
	local h,root = s.hum,s.root
	if not root.Parent or h.Health <= 0 then return end
	if c == player.Character then control(s,dt)
	elseif (root.Position-workspace.CurrentCamera.CFrame.Position).Magnitude > 180 then return end
	local v = root.AssemblyLinearVelocity
	local speed = Vector3.new(v.X,0,v.Z).Magnitude
	local state = h:GetState()
	local air = (c==player.Character and s.inAir) or state == Enum.HumanoidStateType.Jumping or state == Enum.HumanoidStateType.Freefall
	local ground = not air and (state == Enum.HumanoidStateType.Running or state == Enum.HumanoidStateType.Landed)
	local armed = c:FindFirstChildOfClass("Tool")
	local selected = c == player.Character and inventory.HotbarItem(inventory.Selected)
	local gun = c:GetAttribute("AKEquipped") or (armed and armed:GetAttribute("IsWeapon") == true)
		or (not armed and selected and inventory.Selected <= 2)
	local empty = not gun and not armed and not selected
	if c~=player.Character then
		local mode = c:GetAttribute("MotionStance")
		if mode~=s.mode then s.elapsed=0 s.mode=mode end
		s.elapsed=(s.elapsed or 0)+dt
	end
	local key,frame,dir,crossover,rifle
	if air and not s.air then
		s.jumpKey = if speed>=9 and (v.Y>0 or state==Enum.HumanoidStateType.Jumping) then "RunningJump" else "StillJump"
		s.takeoffSpeed = if h.UseJumpPower then h.JumpPower else math.sqrt(2*workspace.Gravity*h.JumpHeight)
		s.landing=nil
	elseif not air and s.air then
		s.landing = 0
	end
	s.air = air
	if air then
		key = s.jumpKey
		local progress = math.clamp((1-v.Y/math.max(1,s.takeoffSpeed))*.5,0,1)
		local timing = jumps[key]
		frame = timing[1]+(timing[2]-timing[1])*progress
	elseif ground and s.mode=="Slide" then
		key,frame = "Slide", math.clamp(s.elapsed/slideTime,0,1)*42
	elseif ground and s.mode then
		local localV = root.CFrame:VectorToObjectSpace(v)
		if speed<.65 then
			key = if s.mode=="LowCover" then "RestLowWall" elseif s.mode=="Cover" then "RestWall" else "RestLow"
			frame = 0
		else
			key = if math.abs(localV.X)>math.abs(localV.Z) then (if localV.X>0 then "LowRight" else "LowLeft")
				else (if localV.Z>0 then "LowBack" else "LowFront")
			if s.mode=="LowCover" then key="Duck"..key elseif s.mode=="Cover" then key = "Wall"..key end
			s.phase = (s.phase + dt*math.clamp(speed/4,.45,1.65)*30/(#clips[key]-1))%1
			frame = s.phase*(#clips[key]-1)
		end
	elseif ground and s.landing and s.landing < .14 then
		s.landing += dt
		key = s.jumpKey
		local timing = jumps[key]
		frame = timing[2]+(timing[3]-timing[2])*math.min(1,s.landing/.14)
	elseif ground and speed > 0.8 then
		dir = sector(root.CFrame:VectorToObjectSpace(Vector3.new(v.X,0,v.Z)))
		local side = dir==3 or dir==7
		key = if dir==5 then "Back" elseif dir==4 then "BackRight" elseif dir==6 then "BackLeft"
			elseif speed < 10 or side then "Walk" elseif speed < 20 then "Run" else "Sprint"
		crossover = side and (empty or gun)
		if crossover then key = if dir == 3 then "CrossRight" else "CrossLeft" end
		if gun then
			rifle = "RifleSprint"
			if dir==1 or dir==2 or dir==8 then key=rifle end
		end
		local cycle = if crossover then 48/130 elseif side then 0.55 else (#clips[key]-1)/30
		local reference = if side then 12 elseif key=="Walk" then 5 elseif key=="Sprint" or key=="RifleSprint" then 24
			elseif key=="RifleRun" then 16
			elseif key=="Back" then 6 elseif key=="Run" then 13 else 11
		s.phase = (s.phase + dt/cycle*math.clamp(speed/reference,0.5,1.5))%1
		frame = s.phase*(#clips[key]-1)
	end
	if gun and ground and not key and not c:GetAttribute("AKEquipped") then
		key,frame,rifle = "RifleRun", 3, "RifleRun"
	end
	local alpha = 1-math.exp(-dt*20)
	s.weight += ((if key then 1 else 0)-s.weight)*alpha
	if not key and s.weight < 0.005 then s.key=nil s.weight=0 end
	if key and (s.key ~= key or s.dir ~= dir or s.rifle ~= rifle) then
		s.rifle = rifle
		s.dir = dir
		s.from = table.clone(s.pose)
		s.blend = 0
		s.key = key
	end
	if key then s.blend = math.min(1,s.blend+dt*(if key=='RestLow' or key=='RestWall' or key=='RestLowWall' then 5 else 9)) end
	local motion
	if ground and (s.mode=="Crouch" or s.mode=="LowCover") then
		motion = crouchMotion(s,dt,speed,speed<.65)
	else
		s.stride = 0
	end
	for i,joint in s.joints do
		local arm = (i>=4 and i<=6) or (i>=10 and i<=12)
		if key then
			local clip = clips[key]
			local index = math.floor(frame)+1
			local target = clip[index][i]:Lerp(clip[math.min(index+1,#clip)][i],frame%1)
			if gun and arm and not rifle and not inCover(s.mode) and c:GetAttribute("AKEquipped") then
				target = clips.RifleRun[4][i]
			elseif rifle and arm and key~=rifle then
				local upper = clips[rifle]
				local f = s.phase*(#upper-1)
				local j = math.floor(f)+1
				target = upper[j][i]:Lerp(upper[j+1][i],f%1)
			end
			if motion then
				if i==2 then target *= motion
				elseif i==3 then target *= CFrame.identity:Lerp(motion:Inverse(),.55) end
			elseif key=="RestWall" and i==2 then
				target *= CFrame.Angles(.018*math.sin(os.clock()*2.2),0,0)
			end
			if crossover and arm and not gun then target = swing(i,dir,s.phase) end
			if dir and not crossover and not (rifle and arm) then target = directionalPose(i,target,dir,s.phase) end
			s.pose[i] = if s.blend < 1 and s.from[i] then s.from[i]:Lerp(target,s.blend) else target
		end
		if s.weight > 0 and s.pose[i] and not (armed and arm and not rifle and not jumps[key]) then
			joint.Transform = joint.Transform:Lerp(s.pose[i],s.weight)
		end
		if c == player.Character and s.rotate ~= nil and (i==2 or i==3) then
			local y = s.yaw * (if i==2 then 0.56 else 0.44)
			local x = s.pitch * (if i==2 then (if s.mode=="Crouch" then .10 else .36) else .58)
			joint.Transform = joint.Transform * CFrame.fromOrientation(x,y,0)
		end
	end
	local occupied = handPose.Apply(c,s,speed,handKit)
	if c:GetAttribute("AKEquipped") and not occupied and not c:GetAttribute("HandsBusy") then
		holdAK(c,s,dt,speed,ground and not key)
	elseif s.shoulder then
		s.shoulder=nil
		s.relax=nil
		s.tuck=nil
		c:SetAttribute("LocalAKFrame",nil)
	end
end

Run.PreSimulation:Connect(function(dt)
	for c,s in active do
		if not c.Parent then active[c]=nil else update(c,s,dt) end
	end
end)
