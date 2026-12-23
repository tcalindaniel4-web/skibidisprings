-- Desktop shoulder camera. Let Roblox handle vehicles, touch and gamepad.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Input = game:GetService("UserInputService")
local Gui = game:GetService("GuiService")
local player = Players.LocalPlayer
local gui = player:WaitForChild("PlayerGui")

local inventory = require(script.Parent:WaitForChild("UI"):WaitForChild("InventoryState"))
local hud = Instance.new("ScreenGui")
hud.Name = "StreetKidReticle"
hud.ScreenInsets = Enum.ScreenInsets.None
hud.ResetOnSpawn = false
hud.Enabled = false
hud.Parent = gui

local function mark(x,y,w,h)
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(.5,.5)
	f.Position = UDim2.new(.5,x,.5,y)
	f.Size = UDim2.fromOffset(w,h)
	f.BackgroundColor3 = Color3.new(1,1,1)
	f.BorderSizePixel = 0
	Instance.new("UICorner",f).CornerRadius = UDim.new(1,0)
	local outline = Instance.new("UIStroke",f)
	outline.Transparency = .3
	f.Parent = hud
	return f
end
local dot = mark(0,0,4,4)
local bars = {mark(-9,0,7,2),mark(9,0,7,2),mark(0,-9,2,7),mark(0,9,2,7)}
local function reticle(character,visible)
	hud.Enabled = visible
	if not visible then return end
	local tool = character:FindFirstChildOfClass("Tool")
	local gun = (inventory.Selected <= 2 and inventory.HotbarItem(inventory.Selected) ~= nil)
		or (tool ~= nil and tool:GetAttribute("IsWeapon") == true)
	dot.Visible = not gun
	for _,bar in bars do bar.Visible = gun end
end
local lowering, peek = 0, 0

local distance, shoulder, sensitivity = 6, 2.45, 0.003
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.RespectCanCollide = true

local owned, subject, oldFov, oldIcon
local yaw, pitch, reach, fov
local zoom = 0
local focused = true
local locked = false
Input.WindowFocused:Connect(function() focused = true end)
Input.WindowFocusReleased:Connect(function() focused = false end)

local function usingUI()
	if not focused or Gui.MenuIsOpen or Input:GetFocusedTextBox()
		or Input:IsKeyDown(Enum.KeyCode.LeftAlt) or gui:GetAttribute("CursorFree") then
		return true
	end
	local windows = gui:FindFirstChild("SkibidiWindows")
	if windows and windows.Enabled then
		for _, panel in windows:GetChildren() do
			if panel:IsA("GuiObject") and panel.Visible then
				return true
			end
		end
	end
	return false
end

local preferred = 1
local cameraSide = preferred
Input.InputBegan:Connect(function(key,used)
	if used or key.KeyCode~=Enum.KeyCode.X or not owned or usingUI() then return end
	preferred = -preferred
	gui:SetAttribute("ShoulderSide",preferred)
end)
-- the setting picks the first side; X still swaps
local function firstSide()
	preferred = if gui:GetAttribute("LeftShoulder") then -1 else 1
	gui:SetAttribute("ShoulderSide",preferred)
end
gui:GetAttributeChangedSignal("LeftShoulder"):Connect(firstSide)
if gui:GetAttribute("LeftShoulder") then firstSide() end

local function release()
	hud.Enabled = false
	lowering, peek = 0, 0
	if not owned then return end
	if owned.Parent and owned.CameraType == Enum.CameraType.Scriptable then
		owned.CameraType = Enum.CameraType.Custom
		owned.FieldOfView = oldFov
	end
	Input.MouseBehavior = Enum.MouseBehavior.Default
	Input.MouseIconEnabled = oldIcon
	owned, subject, locked = nil, nil, false
end

local function update(dt)
	local camera = workspace.CurrentCamera
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if owned and (owned ~= camera or subject ~= hum) then release() end
	if not camera or not root or not hum or hum.Health <= 0 or hum.SeatPart
		or Input.PreferredInput ~= Enum.PreferredInput.KeyboardAndMouse
		or camera.CameraSubject ~= hum then
		release()
		return
	end
	if not owned then
		if camera.CameraType ~= Enum.CameraType.Custom then return end
		owned, subject, oldFov, oldIcon = camera, hum, camera.FieldOfView, Input.MouseIconEnabled
		local forward = root.CFrame.LookVector
		yaw, pitch = math.atan2(-forward.X, -forward.Z), math.rad(-9)
		reach, fov = distance, oldFov
		params.FilterDescendantsInstances = {character}
		camera.CameraType = Enum.CameraType.Scriptable
	elseif camera.CameraType ~= Enum.CameraType.Scriptable then
		release()
		return
	end

	local lock = not usingUI()
	Input.MouseBehavior = if lock then Enum.MouseBehavior.LockCenter else Enum.MouseBehavior.Default
	Input.MouseIconEnabled = not lock
	if lock and locked then
		local delta = Input:GetMouseDelta()
		-- 1 and 1 are the approved feel; the settings only multiply it
		local look = (gui:GetAttribute("LookSpeed") or 1)*(1+((gui:GetAttribute("AimSpeed") or 1)-1)*zoom)
		local vertical = if gui:GetAttribute("InvertY") then -look else look
		yaw -= delta.X * sensitivity*(1-.35*zoom)*look
		pitch = math.clamp(pitch - delta.Y * sensitivity*(1-.35*zoom)*vertical + (gui:GetAttribute("AKKick") or 0), math.rad(-65), math.rad(65))
	end
	gui:SetAttribute("AKKick",nil)
	locked = lock
	reticle(character,lock)
	local stance = character:GetAttribute("LocalStance")
	local drop = if stance == "Slide" then 1.28 elseif stance=="LowCover" then 1.36 elseif stance=="Crouch" then 1.24 elseif stance=="Cover" then .28 else 0
	lowering += (drop-lowering)*(1-math.exp(-13*dt))

	local normal = character:GetAttribute("WallNormal")
	local edge = character:GetAttribute("PeekSide") or 0
	peek += (edge-peek)*(1-math.exp(-10*dt))
	if normal then
		local center = math.atan2(normal.X,normal.Z)
		local delta = math.atan2(math.sin(yaw-center),math.cos(yaw-center))
		yaw = center+math.clamp(delta,-1.15,1.15)
	end
	local rotation = CFrame.fromOrientation(pitch, yaw, 0)
	local pivot = root.Position + Vector3.yAxis * (if character:GetAttribute("LowerCameraFocus") then -0.55 else 1.4)
	pivot -= Vector3.yAxis * lowering
	local aiming = lock and character:GetAttribute("AKEquipped") and Input:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
	zoom += ((if aiming then 1 else 0)-zoom)*(1-math.exp(-14*dt))
	-- Prefer the open edge while peeking, then blend back to the player's choice.
	local requested = if normal and edge~=0 then edge else preferred
	cameraSide += (requested-cameraSide)*(1-math.exp(-14*dt))
	local side = cameraSide*(shoulder-.47*zoom)
	local back = distance - 1.35*zoom
	if normal then
		local extent = math.abs(peek)
		-- The character has already stepped out. Keep a second shoulder offset
		-- in camera space so the reticle never passes through the head.
		local outside=character:GetAttribute("CornerOut") or 0
		local shift=Vector3.yAxis:Cross(normal)*peek*math.max(0,1.25-outside)
		if shift.Magnitude>.01 then
			local block=workspace:Spherecast(pivot,.32,shift,params)
			pivot+=if block then shift.Unit*math.max(0,block.Distance-.08) else shift
		end
		pivot+=Vector3.yAxis*extent*(.33+.18*zoom)
		side=cameraSide*(shoulder-.22*zoom+.18*extent)
		back=distance-.65*zoom+.35*extent
	end
	local offset = rotation:VectorToWorldSpace(Vector3.new(side, 0, back))
	local hit = workspace:Spherecast(pivot, 0.35, offset, params)
	local limit = if hit then math.max(0.05, hit.Distance - 0.08) else offset.Magnitude
	reach = math.min(limit, reach + (limit - reach) * (1 - math.exp(-12 * dt)))
	camera.CFrame = CFrame.new(pivot + offset.Unit * reach) * rotation
	camera.Focus = CFrame.new(pivot + rotation.RightVector * side)

	local speed = (root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude
	local base = gui:GetAttribute("BaseFov") or 77
	local target = if aiming then 58 elseif stance=="Slide" then base+11 elseif stance then base-3 else base+9*math.clamp((speed-6)/18,0,1)
	fov += (target - fov) * (1 - math.exp(-7 * dt))
	camera.FieldOfView = fov
end

RunService:BindToRenderStep("SkibidiShoulder", Enum.RenderPriority.Camera.Value + 1, update)
script.Destroying:Connect(function()
	RunService:UnbindFromRenderStep("SkibidiShoulder")
	release()
	hud:Destroy()
end)
