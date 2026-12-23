--!strict
-- Hands (this player's computer): decides which nearby prompt the E key belongs to, shows what was
-- picked up, and puts cargo down with F. All results come from the server (WorldItemService).

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Actions = require(Shared:WaitForChild("Actions"))
local Aim = require(Shared:WaitForChild("Aim"))
local Icons = require(Shared:WaitForChild("Icons"))
local Registry = require(Shared:WaitForChild("Items"):WaitForChild("Registry"))
local UI = script.Parent:WaitForChild("UI")
local Kit = require(UI:WaitForChild("Kit"))
local Theme = require(UI:WaitForChild("Theme"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui

local gui = Kit.make("ScreenGui", {
	Name = "SkibidiHands",
	ResetOnSpawn = false,
	ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, playerGui)

local closer = Kit.label({
	Name = "MoveCloser",
	Text = "Move closer",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0.5, 34),
	Size = UDim2.fromOffset(160, 22),
	TextSize = 16,
	TextXAlignment = Enum.TextXAlignment.Center,
	Visible = false,
}, gui)

local outline = Instance.new("Highlight")
outline.Name = "PickOutline"
outline.FillTransparency = 1
outline.OutlineColor = Color3.fromHex("FFE97A")
outline.OutlineTransparency = 0.15
outline.DepthMode = Enum.HighlightDepthMode.Occluded
outline.Enabled = false
outline.Parent = gui

-- ------------------------------------------------------------------ choosing the prompt

local prompts: { [ProximityPrompt]: boolean } = {}
local function add(prompt: Instance)
	if prompt:IsA("ProximityPrompt") then
		prompts[prompt] = true
		prompt.MaxActivationDistance = 0
	end
end
CollectionService:GetInstanceAddedSignal("AimPrompt"):Connect(add)
CollectionService:GetInstanceRemovedSignal("AimPrompt"):Connect(function(prompt)
	prompts[prompt :: ProximityPrompt] = nil
end)
for _, prompt in CollectionService:GetTagged("AimPrompt") do
	add(prompt)
end

-- Menus, typing and the free cursor of a window keep the hands still.
local function busyWithMenu(): boolean
	if GuiService.MenuIsOpen or UserInputService:GetFocusedTextBox() or playerGui:GetAttribute("SeasonOpen") then
		return true
	end
	local windows = playerGui:FindFirstChild("SkibidiWindows")
	if windows and (windows :: ScreenGui).Enabled then
		for _, panel in windows:GetChildren() do
			if panel:GetAttribute("Open") then
				return true
			end
		end
	end
	return false
end

local params = RaycastParams.new()
params.RespectCanCollide = true

local function sees(head: Vector3, prompt: ProximityPrompt, point: Vector3): boolean
	local ignore: { Instance } = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	-- Only the thing itself is ignored: a shelf in front of the item still hides it.
	if prompt:GetAttribute("Precise") or prompt:GetAttribute("Whole") then
		local model = prompt:FindFirstAncestorOfClass("Model")
		if model then
			table.insert(ignore, model)
		end
	end
	params.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(head, point - head, params)
	return hit == nil or (hit.Position - point).Magnitude < 0.75
end

local chosen: ProximityPrompt? = nil
-- extra: Roblox measures its own distance from the root part, which may sit higher than the middle of the body
local function choose(new: ProximityPrompt?, extra: number?)
	if chosen == new then
		return
	end
	if chosen then
		chosen.MaxActivationDistance = 0
	end
	chosen = new
	local model: Model? = nil
	if new then
		new.MaxActivationDistance = (new:GetAttribute("Reach") :: number) + (extra or 0)
		if new:GetAttribute("Precise") then
			model = new:FindFirstAncestorOfClass("Model")
		end
	end
	outline.Adornee = model
	outline.Enabled = model ~= nil
end

local function look()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local head = character and character:FindFirstChild("Head") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local camera = workspace.CurrentCamera
	if not character or not root or not head or not humanoid or humanoid.Health <= 0 or humanoid.SeatPart or not camera or busyWithMenu() then
		choose(nil)
		closer.Visible = false
		return
	end
	local busy = character:GetAttribute("HandsBusy") ~= nil
	local carrying = character:GetAttribute("Act") == "Carry" or character:GetAttribute("Act") == "CarryHeavy"
	local from, direction = camera.CFrame.Position, camera.CFrame.LookVector
	local middle = Actions.Middle(humanoid, root)
	local list: { Aim.Candidate } = {}
	for prompt in prompts do
		local parent = prompt.Parent
		if not parent or not prompt.Enabled or prompt:GetAttribute("Empty") then
			continue
		elseif (prompt:GetAttribute("NeedsFree") and busy) or (prompt:GetAttribute("NeedsCargo") and not carrying) then
			continue
		end
		local point = if parent:IsA("Attachment") then parent.WorldPosition elseif parent:IsA("BasePart") then parent.Position else nil
		if point then
			local distance = (point - middle).Magnitude
			local reach = (prompt:GetAttribute("Reach") :: number?) or 8
			if distance <= reach + 2.5 then
				table.insert(list, {
					Key = prompt,
					Precise = prompt:GetAttribute("Precise") == true,
					Angle = direction:Angle((point - from).Unit),
					Distance = distance,
					Reach = reach,
				})
			end
		end
	end
	-- the best one that can really be seen
	local pick: ProximityPrompt? = nil
	for _ = 1, 6 do
		pick = Aim.Pick(list, chosen)
		if not pick then
			break
		end
		local parent = pick.Parent :: any
		if sees(head.Position, pick, if parent:IsA("Attachment") then parent.WorldPosition else parent.Position) then
			break
		end
		for index, item in list do
			if item.Key == pick then
				table.remove(list, index)
				break
			end
		end
		pick = nil
	end
	choose(pick, (root.Position - middle).Magnitude)
	closer.Visible = pick == nil and not busy and Aim.TooFar(list, 2.5)
end

local wait = 0
RunService.Heartbeat:Connect(function(dt)
	wait -= dt
	if wait <= 0 then
		wait = 0.05
		look()
	end
end)

-- ------------------------------------------------------------------ "+1 Berry Soda"

local feed = Kit.make("Frame", {
	Name = "Received",
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.new(1, -24, 1, -150),
	Size = UDim2.fromOffset(260, 160),
}, gui)
Kit.make("UIListLayout", {
	VerticalAlignment = Enum.VerticalAlignment.Bottom,
	HorizontalAlignment = Enum.HorizontalAlignment.Right,
	Padding = UDim.new(0, 6),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, feed)

local order = 0
local function received(id: string, count: number)
	local item = Registry.ById[id]
	if not item then
		return
	end
	order += 1
	local row = Kit.make("CanvasGroup", {
		Name = "Received",
		Size = UDim2.fromOffset(250, 38),
		BackgroundColor3 = Theme.Colors.Panel,
		BackgroundTransparency = 0.15,
		LayoutOrder = order,
	}, feed) :: CanvasGroup
	Kit.corner(row, 10)
	local picture = Kit.icon({ Icon = Icons.Of(item), Size = UDim2.fromOffset(30, 30), Position = UDim2.fromOffset(5, 4) }, row)
	picture.Name = "Picture"
	Kit.label({
		Text = "+" .. count .. " " .. item.Name,
		Position = UDim2.fromOffset(42, 0),
		Size = UDim2.new(1, -50, 1, 0),
		TextSize = 15,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextColor3 = item.Tint,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, row)
	task.delay(1.8, function()
		Kit.tween(row, Theme.Tweens.Fast, { GroupTransparency = 1 })
		task.wait(Theme.Tweens.Fast.Time)
		row:Destroy()
	end)
end
(Remotes:WaitForChild("PickedUp") :: RemoteEvent).OnClientEvent:Connect(received)

-- ------------------------------------------------------------------ carrying: F puts the cargo down

local hands = Remotes:WaitForChild("HandsAction") :: RemoteEvent
local context = Instance.new("InputContext")
context.Name = "CarryContext"
context.Enabled = false
context.Parent = playerGui
local putDown = Instance.new("InputAction")
putDown.Name = "PutDown"
putDown.Parent = context
local button = Kit.button({ Text = "Put Down", Style = "dark", Size = UDim2.fromOffset(150, 42), TextSize = 16 }, gui)
button.Name = "PutDown"
button.AnchorPoint = Vector2.new(0.5, 1)
button.Position = UDim2.new(0.5, 0, 1, -140)
button.Visible = false
local chip = Kit.keyChip(button, putDown)
chip.Position = UDim2.fromOffset(8, 7)
for name, value in { Keyboard = Enum.KeyCode.F, Gamepad = Enum.KeyCode.ButtonB } do
	local binding = Instance.new("InputBinding")
	binding.Name = name
	binding.KeyCode = value
	binding.Parent = putDown
end
local function drop()
	if not busyWithMenu() then
		hands:FireServer("putdown")
	end
end
putDown.Pressed:Connect(drop)
button.Activated:Connect(drop)

-- No jumping with something in both hands; the walking speed is capped in StreetKidMove.
local function watch(character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if not humanoid then
		return
	end
	local function update()
		local act = character:GetAttribute("Act")
		local carrying = act == "Carry" or act == "CarryHeavy"
		context.Enabled = carrying
		button.Visible = carrying
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, character:GetAttribute("HandsBusy") == nil)
		if not character:GetAttribute("StreetKidV7") then
			humanoid.WalkSpeed = 16 * ((character:GetAttribute("SpeedCap") :: number?) or 1)
		end
	end
	character:GetAttributeChangedSignal("Act"):Connect(update)
	character:GetAttributeChangedSignal("SpeedCap"):Connect(update)
	update()
end
player.CharacterAdded:Connect(watch)
if player.Character then
	task.spawn(watch, player.Character)
end
