--!strict
-- BuildMode: placing, moving, storing and upgrading what stands on your own plot.
--   Key N on your plot. An orbit camera from above, a grid of the land you may use, a preview that is green
--   where it fits and red with the reason where it does not. The same check runs on the server (Shared.Plot).
--   Mouse: click places or selects, right button turns the view, wheel zooms. WASD moves the view, Q and E turn
--   it, R turns the kit, Z takes the last step back, F cancels. Touch: drag moves, pinch zooms, buttons do the rest.
-- Every key is an InputAction in BuildContext, so the keys can be changed in one table (KEYS).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared.Format)
local Icons = require(Shared.Icons)
local KitModels = require(Shared.KitModels)
local Kits = require(Shared.Kits)
local Plot = require(Shared.Plot)
local Registry = require(Shared.Items.Registry)
local Rules = require(Shared.Rules)
local Kit = require(script.Parent.Kit)
local LayoutPanel = require(script.Parent.LayoutPanel)
local Theme = require(script.Parent.Theme)
local Toasts = require(script.Parent.Toasts)

local BuildMode = {}

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local CELL = Rules.Plot.Cell
local HALF = Rules.Plot.Cells * CELL / 2
local GREEN, RED, BLUE = Theme.Colors.Success, Theme.Colors.Danger, Theme.Colors.Cyan

local TABS = {
	{ Name = "Buildings", Kinds = { building = true } },
	{ Name = "Stations", Kinds = { station = true } },
	{ Name = "Grow", Kinds = { farm = true } },
	{ Name = "Fences", Kinds = { fence = true, gate = true } },
	{ Name = "Decor", Kinds = { prop = true } },
}
local BUDGETS = { { "building", "Buildings" }, { "station", "Stations" }, { "farm", "Creatures" }, { "fence", "Fences" }, { "prop", "Decor" } }
local MATERIALS = {
	alloy = "Alloy", brick = "Bricks", calib = "Calibration", circuit = "Circuits", control = "Controls", dust = "Glow Dust", fabric = "Fabric",
	fastener = "Fasteners", glass = "Glass", motor = "Motors", powercell = "Power Cells", receiver = "Receivers", steel = "Steel", timber = "Timber", weapon = "Weapon Parts",
}
BuildMode.Materials = MATERIALS

local KEYS = {
	Toggle = { Enum.KeyCode.N },
	Rotate = { Enum.KeyCode.R, Enum.KeyCode.ButtonR1 },
	Cancel = { Enum.KeyCode.F, Enum.KeyCode.ButtonB },
	Undo = { Enum.KeyCode.Z, Enum.KeyCode.ButtonL1 },
	Confirm = { Enum.KeyCode.ButtonA },
}

local action: RemoteEvent
local state: any = nil -- last answer of the server
local active = false
local tab = TABS[1]
local holding: { Kit: any, Turn: number, Key: string?, Model: Model, Glow: Highlight, Color: number? }? = nil -- what follows the pointer
local chosen: string? = nil -- a placed thing
local quote: any = nil -- the server's upgrade price of the chosen thing
local cell = { X = 15, Y = 10 }
local verdict: any = nil
local undo: { { any } } = {}
local pendingUndo: { any }? = nil
local focus, yaw, pitch, distance = Vector3.zero, 0, math.rad(-52), 90
local scenery: Folder? = nil
local ui: any = {}
local refresh: () -> ()
local leave: () -> ()

local actions: { [string]: InputAction } = {}

local function busyWithMenu(): boolean
	local windows = playerGui:FindFirstChild("SkibidiWindows")
	if windows then
		for _, panel in windows:GetChildren() do
			if panel:GetAttribute("Open") then
				return true
			end
		end
	end
	return UserInputService:GetFocusedTextBox() ~= nil
end

-- Standing on your own plot?
local function onPlot(): boolean
	if not state then
		return false
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return false
	end
	local at = (state.Frame :: CFrame):PointToObjectSpace(root.Position)
	return math.abs(at.X) < HALF + 25 and math.abs(at.Z) < HALF + 25
end

local function send(...: any)
	action:FireServer(...)
end

local function stock(kit: any): number
	return (state.Stash[kit.Item] or 0) * (kit.Pack or 1) + (state.Loose[kit.Item] or 0)
end

-- ------------------------------------------------------------------ preview

local function drop()
	if holding then
		holding.Model:Destroy()
		if holding.Key then
			local real = BuildMode.Find(holding.Key)
			if real then
				BuildMode.Hide(real, false)
			end
		end
		holding = nil
		verdict = nil
	end
end

function BuildMode.Folder(): Instance?
	return state and state.Plot.Parent and state.Plot.Parent.Parent:FindFirstChild("Built_" .. state.Plot.Name)
end

function BuildMode.Find(key: string): Model?
	local folder = BuildMode.Folder()
	for _, model in if folder then folder:GetChildren() else {} do
		if model:GetAttribute("Key") == key then
			return model :: Model
		end
	end
	return nil
end

-- A thing that is being moved is only hidden for its owner until the server has moved it.
function BuildMode.Hide(model: Model, hidden: boolean)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.LocalTransparencyModifier = if hidden then 0.85 else 0
		end
	end
end

local function pick(kit: any, turn: number, key: string?, color: number?, modules: any?)
	drop()
	chosen, quote = nil, nil
	local model = KitModels.Make(kit.Key, { Color = color, Modules = modules })
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
			part.CastShadow = false
			part.Transparency = math.max(part.Transparency, 0.35)
		end
	end
	local glow = Instance.new("Highlight")
	glow.FillTransparency = 0.6
	glow.OutlineTransparency = 0
	glow.DepthMode = Enum.HighlightDepthMode.Occluded
	glow.Parent = model
	model.Parent = scenery
	holding = { Kit = kit, Turn = turn, Key = key, Model = model, Glow = glow, Color = color }
	if kit.Kind == "gate" then
		cell.X, cell.Y = Plot.Gate.From, 1
	end
	refresh()
end

-- The rules look at data.Base; the state of the server has the same shape.
local function check(): any
	local held = holding :: any
	return Plot.CanPlace({ Base = { Placed = state.Placed } }, state.Land, held.Kit.Key, cell.X, cell.Y, held.Turn, held.Key)
end

local function showPreview()
	local held = holding
	if not held or not state then
		return
	end
	verdict = check()
	held.Model:PivotTo(state.Frame * Plot.Offset(held.Kit, cell.X, cell.Y, held.Turn) * CFrame.new(0, 0.15, 0))
	local color = if verdict.Ok then GREEN else RED
	held.Glow.FillColor, held.Glow.OutlineColor = color, color
	ui.Reason.Text = if verdict.Ok then "Click to place" else verdict.Reason
	ui.Reason.TextColor3 = if verdict.Ok then Theme.Colors.Text else Theme.Colors.RedLight
end

local lastSent = 0
local function commit()
	local held = holding
	if not held or os.clock() - lastSent < 0.12 then
		return
	end
	showPreview()
	if not verdict.Ok then
		return
	end
	lastSent = os.clock()
	if held.Key then
		local entry = state.Placed[held.Key]
		if entry then
			pendingUndo = { "move", held.Key, entry.X, entry.Y, entry.R }
			send("move", held.Key, cell.X, cell.Y, held.Turn)
		end
		drop()
		refresh()
	else
		pendingUndo = { "placed" }
		send("place", held.Kit.Key, cell.X, cell.Y, held.Turn, HttpService:GenerateGUID(false), held.Color)
	end
end

local function rotate()
	if holding and holding.Kit.Kind ~= "gate" then
		holding.Turn = (holding.Turn + 1) % 4
		showPreview()
	end
end

local function cancel()
	if holding then
		drop()
		refresh()
	elseif chosen then
		chosen, quote = nil, nil
		refresh()
	else
		leave()
	end
end

local function takeBack()
	local step = table.remove(undo)
	if not step or not state then
		return
	end
	pendingUndo = nil
	if step[1] == "move" then
		send("move", step[2], step[3], step[4], step[5])
	elseif step[1] == "store" then
		send("store", step[2])
	elseif step[1] == "place" then
		send("place", step[2], step[3], step[4], step[5], HttpService:GenerateGUID(false), step[6])
	end
end

local function choose(key: string?)
	chosen, quote = key, nil
	if key then
		send("quote", key)
	end
	refresh()
end

-- ------------------------------------------------------------------ pointer

local function groundAt(position: Vector2): Vector3?
	local camera = workspace.CurrentCamera
	if not camera or not state then
		return nil
	end
	local ray = camera:ViewportPointToRay(position.X, position.Y)
	local frame: CFrame = state.Frame
	local from, along = frame:PointToObjectSpace(ray.Origin), frame:VectorToObjectSpace(ray.Direction)
	if along.Y > -0.02 then
		return nil
	end
	return from + along * (-from.Y / along.Y)
end

local function aimAt(position: Vector2)
	local at = groundAt(position)
	if at and holding and holding.Kit.Kind ~= "gate" then
		cell.X, cell.Y = Plot.CellAt(holding.Kit, holding.Turn, at)
	end
end

-- The placed thing under a point of the screen.
local function thingAt(position: Vector2): string?
	local camera = workspace.CurrentCamera
	local folder = BuildMode.Folder()
	if camera and folder then
		local ray = camera:ViewportPointToRay(position.X, position.Y)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { folder }
		local hit = workspace:Raycast(ray.Origin, ray.Direction * 600, params)
		local model: Instance? = hit and hit.Instance
		while model and model ~= folder do
			local key = model:GetAttribute("Key")
			if key then
				return key :: string
			end
			model = model.Parent
		end
	end
	local at = groundAt(position)
	if at then
		local x, y = math.floor((at.X + HALF) / CELL) + 1, math.floor((at.Z + HALF) / CELL) + 1
		for key, entry in state.Placed do
			local w, d = Plot.Footprint(Kits.ByKey[entry.K], entry.R)
			if x >= entry.X and x < entry.X + w and y >= entry.Y and y < entry.Y + d then
				return key
			end
		end
	end
	return nil
end

-- ------------------------------------------------------------------ scenery only the owner sees

local function drawGrid()
	if scenery then
		scenery:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "BuildGrid"
	folder.Parent = workspace
	scenery = folder
	local first, last, depth = Plot.Area(state.Land)
	local left, right = (first - 1) * CELL - HALF, last * CELL - HALF
	local front, back = -HALF, -HALF + depth * CELL
	local function line(x: number, z: number, width: number, length: number, color: Color3, transparency: number)
		local part = Instance.new("Part")
		part.Anchored = true
		part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
		part.Material = Enum.Material.Neon
		part.Color = color
		part.Transparency = transparency
		part.Size = Vector3.new(width, 0.06, length)
		part.CFrame = state.Frame * CFrame.new(x, 0.16, z)
		part.Parent = folder
	end
	for x = left, right, CELL do
		local edge = x == left or x == right
		line(x, (front + back) / 2, if edge then 0.4 else 0.1, back - front, if edge then BLUE else Theme.Colors.Text, if edge then 0.1 else 0.72)
	end
	for z = front, back, CELL do
		local edge = z == front or z == back
		line((left + right) / 2, z, right - left, if edge then 0.4 else 0.1, if edge then BLUE else Theme.Colors.Text, if edge then 0.1 else 0.72)
	end
	-- the way in, two rows that stay free
	local gate = Plot.Gate
	line((gate.From + gate.To) / 2 * CELL - CELL / 2 - HALF, front + CELL, (gate.To - gate.From + 1) * CELL, CELL * 2, Theme.Colors.Gold, 0.75)
end

-- ------------------------------------------------------------------ camera

local touches: { [InputObject]: Vector2 } = {}
local function step(delta: number)
	local camera = workspace.CurrentCamera
	if not active or not camera then
		return
	end
	if not state or not onPlot() then
		leave()
		return
	end
	if not UserInputService:GetFocusedTextBox() then
		local move = Vector3.zero
		local function down(key: Enum.KeyCode): boolean
			return UserInputService:IsKeyDown(key)
		end
		if down(Enum.KeyCode.W) then move += Vector3.new(0, 0, -1) end
		if down(Enum.KeyCode.S) then move += Vector3.new(0, 0, 1) end
		if down(Enum.KeyCode.A) then move += Vector3.new(-1, 0, 0) end
		if down(Enum.KeyCode.D) then move += Vector3.new(1, 0, 0) end
		if down(Enum.KeyCode.Q) then yaw += delta * 1.8 end
		if down(Enum.KeyCode.E) then yaw -= delta * 1.8 end
		for _, input in UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1) do
			local stick = Vector3.new(input.Position.X, 0, -input.Position.Y)
			if stick.Magnitude > 0.2 then
				if input.KeyCode == Enum.KeyCode.Thumbstick1 then
					move += stick
				elseif input.KeyCode == Enum.KeyCode.Thumbstick2 then
					yaw -= stick.X * delta * 2.2
					distance = math.clamp(distance * (1 + stick.Z * delta), 30, 170)
				end
			end
		end
		if move.Magnitude > 0 then
			focus += CFrame.Angles(0, yaw, 0):VectorToWorldSpace(move) * delta * distance * 0.7
		end
	end
	focus = Vector3.new(math.clamp(focus.X, -HALF, HALF), 0, math.clamp(focus.Z, -HALF, HALF))
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = state.Frame * CFrame.new(focus) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0) * CFrame.new(0, 0, distance)
	if holding then
		local input = UserInputService.PreferredInput
		if input == Enum.PreferredInput.KeyboardAndMouse then
			aimAt(UserInputService:GetMouseLocation())
		elseif input == Enum.PreferredInput.Gamepad then
			aimAt(camera.ViewportSize / 2)
		end
		showPreview()
		-- a held button draws a row of fence
		if holding.Kit.Kind == "fence" and not holding.Key and UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) and verdict.Ok and not ui.OverPanel() then
			commit()
		end
	end
end

-- ------------------------------------------------------------------ opening and closing

local connections: { RBXScriptConnection } = {}

local function walking(on: boolean)
	pcall(function()
		local module = require((player:WaitForChild("PlayerScripts") :: any).PlayerModule) :: any
		local controls = module:GetControls()
		if on then
			controls:Enable()
		else
			controls:Disable()
		end
	end)
end

leave = function()
	if not active then
		return
	end
	active = false
	RunService:UnbindFromRenderStep("SkibidiBuild")
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	table.clear(touches)
	drop()
	chosen, quote = nil, nil
	table.clear(undo)
	if scenery then
		scenery:Destroy()
		scenery = nil
	end
	ui.Gui.Enabled = false
	BuildMode.ShowLayouts(false)
	walking(true)
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	playerGui:SetAttribute("CursorFree", false)
	playerGui:SetAttribute("BuildMode", false)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local camera = workspace.CurrentCamera
	if camera and humanoid then
		camera.CameraSubject = humanoid
		camera.CameraType = Enum.CameraType.Custom
	end
	ui.Highlight.Adornee = nil
end
BuildMode.Leave = leave

local dragged = 0
local pinch: number? = nil
local function enter()
	if active then
		return
	end
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not state then
		Toasts.Show("Buy your first title at Triple T Motel to get a plot.", "info")
		return
	elseif not onPlot() then
		Toasts.Show("Go to your own plot in the Settlement to build.", "info")
		return
	elseif not humanoid or humanoid.Health <= 0 or humanoid.SeatPart or (player.Character :: Model):GetAttribute("HandsBusy") then
		Toasts.Show("Not possible right now. Free your hands first.", "info")
		return
	end
	active = true
	local _, _, depth = Plot.Area(state.Land)
	focus, yaw, pitch, distance = Vector3.new(0, 0, -HALF + depth * CELL / 2), math.pi, math.rad(-52), 95 -- seen from the way in
	walking(false)
	playerGui:SetAttribute("CursorFree", true)
	playerGui:SetAttribute("BuildMode", true)
	local camera = workspace.CurrentCamera :: Camera
	camera.CameraSubject = state.Plot -- the shoulder camera lets go when the subject is not the character
	drawGrid()
	ui.Gui.Enabled = true
	send("sync")
	RunService:BindToRenderStep("SkibidiBuild", Enum.RenderPriority.Camera.Value + 5, step)

	table.insert(connections, UserInputService.InputBegan:Connect(function(input, used)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
		elseif used then
			return
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
			local at = UserInputService:GetMouseLocation()
			if holding then
				aimAt(at)
				commit()
			else
				choose(thingAt(at))
			end
		elseif input.UserInputType == Enum.UserInputType.Touch then
			touches[input] = Vector2.new(input.Position.X, input.Position.Y)
			dragged, pinch = 0, nil
		end
	end))
	table.insert(connections, UserInputService.InputChanged:Connect(function(input, used)
		if input.UserInputType == Enum.UserInputType.MouseWheel and not used then
			distance = math.clamp(distance * (1 - input.Position.Z * 0.12), 30, 170)
		elseif input.UserInputType == Enum.UserInputType.MouseMovement and UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
			yaw -= input.Delta.X * 0.006
			pitch = math.clamp(pitch - input.Delta.Y * 0.005, math.rad(-85), math.rad(-18))
		elseif input.UserInputType == Enum.UserInputType.Touch and touches[input] then
			local now = Vector2.new(input.Position.X, input.Position.Y)
			local moved = now - touches[input]
			touches[input] = now
			dragged += moved.Magnitude
			local fingers = {}
			for _, position in touches do
				table.insert(fingers, position)
			end
			if #fingers >= 2 then
				local span = (fingers[1] - fingers[2]).Magnitude
				if pinch and span > 1 then
					distance = math.clamp(distance * pinch / span, 30, 170)
				end
				pinch = span
				yaw -= moved.X * 0.003
			else
				focus -= CFrame.Angles(0, yaw, 0):VectorToWorldSpace(Vector3.new(moved.X, 0, moved.Y)) * distance / 700
			end
		end
	end))
	table.insert(connections, UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		elseif input.UserInputType == Enum.UserInputType.Touch and touches[input] then
			local at = touches[input]
			touches[input] = nil
			if dragged < 12 then
				local inset = game:GetService("GuiService"):GetGuiInset()
				if holding then
					aimAt(at + inset)
				else
					choose(thingAt(at + inset))
				end
			end
		end
	end))
	table.insert(connections, (humanoid :: Humanoid).Died:Connect(leave))
	table.insert(connections, player.CharacterRemoving:Connect(leave))
	refresh()
end

function BuildMode.Toggle()
	if active then
		leave()
	elseif not busyWithMenu() then
		enter()
	end
end

-- Used by the play test: one camera step, and the answer for a kit on a cell.
BuildMode.Step = step
function BuildMode.Try(kitKey: string, x: number, y: number): (boolean, string?)
	pick(Kits.ByKey[kitKey], 0)
	cell.X, cell.Y = x, y
	showPreview()
	local result = verdict
	drop()
	return result.Ok, result.Reason
end

function BuildMode.State(): any
	return state
end

-- ------------------------------------------------------------------ panels

-- The list of saved plans takes the place of the kit list.
function BuildMode.ShowLayouts(on: boolean)
	if on and not active then
		return -- the plans belong to Build Mode; without it nothing would ever close them
	end
	ui.Side.Visible = not on
	if on then
		drop()
		chosen, quote = nil, nil
		refresh()
		LayoutPanel.Open()
	else
		LayoutPanel.Close()
	end
end

local function clear(parent: Instance)
	for _, child in parent:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function needText(need: { [string]: number }): string
	local parts = {}
	for name, count in need do
		table.insert(parts, string.format("%s %d/%d", MATERIALS[name] or name, math.min(state.Materials[name] or 0, count), count))
	end
	table.sort(parts)
	return table.concat(parts, "  ·  ")
end
BuildMode.NeedText = needText

local function showBudgets()
	clear(ui.Budgets)
	local counts = Plot.Counts({ Placed = state.Placed })
	for index, row in BUDGETS do
		local have, most = counts[row[1]] or 0, Plot.Budget({ Rebirths = state.Rebirths }, state.Land, row[1])
		local label = Kit.label({
			Text = row[2] .. "  " .. have .. " / " .. most,
			TextSize = 15,
			TextColor3 = if have >= most then Theme.Colors.Sunset else Theme.Colors.Muted,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 24),
			LayoutOrder = index,
		}, ui.Budgets)
		label.Name = row[1]
	end
end

local function showShelf()
	clear(ui.Shelf)
	local shown = 0
	for index, kit in Kits.List do
		if tab.Kinds[kit.Kind] and stock(kit) > 0 then
			shown += 1
			local item = Registry.ById[kit.Item]
			local held = holding and holding.Kit == kit and not holding.Key
			local card = Kit.make("TextButton", {
				Name = kit.Key,
				Size = UDim2.new(1, -6, 0, 62),
				BackgroundColor3 = if held then Theme.Colors.PanelLighter else Theme.Colors.PanelLight,
				BackgroundTransparency = 0.15,
				AutoButtonColor = false,
				Text = "",
				LayoutOrder = index,
			}, ui.Shelf)
			Kit.corner(card, 10)
			Kit.stroke(card, item.Tint, 1.5, if held then 0 else 0.6)
			Kit.icon({ Icon = Icons.Of(item), Position = UDim2.fromOffset(8, 8), Size = UDim2.fromOffset(46, 46) }, card)
			Kit.label({ Text = item.Name, TextSize = 14, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(62, 6), Size = UDim2.new(1, -70, 0, 34) }, card)
			Kit.label({ Text = kit.W .. " × " .. kit.D .. " cells", TextSize = 13, TextColor3 = Theme.Colors.Dim, Position = UDim2.fromOffset(62, 40), Size = UDim2.new(1, -120, 0, 16) }, card)
			Kit.label({ Text = "x" .. stock(kit), FontFace = Theme.Fonts.BlackUpright, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.new(1, -58, 0, 38), Size = UDim2.fromOffset(48, 18) }, card)
			card.Activated:Connect(function()
				pick(kit, 0)
			end)
		end
	end
	if shown == 0 then
		Kit.label({
			Text = "No kits here yet. Buy them at the Black Market; they wait in your plot storage.",
			TextWrapped = true, TextSize = 15, TextColor3 = Theme.Colors.Muted, Size = UDim2.new(1, -8, 0, 64),
		}, ui.Shelf)
	end
	for name, button in ui.Tabs do
		button.BackgroundColor3 = if name == tab.Name then Theme.Colors.Red else Theme.Colors.PanelLight
	end
end

local function showDetails()
	local entry = chosen and state.Placed[chosen]
	ui.Details.Visible = entry ~= nil
	ui.Highlight.Adornee = if entry then BuildMode.Find(chosen :: string) else nil
	if not entry then
		return
	end
	local kit = Kits.ByKey[entry.K]
	local item = Registry.ById[kit.Item]
	ui.Name.Text = item.Name
	local left = entry.T - workspace:GetServerTimeNow()
	ui.About.Text = if left > 0 then "Under construction: " .. math.ceil(left / 60) .. " min left" else item.Text or ""
	local button: TextButton = ui.Upgrade
	if quote and quote.To then
		ui.Next.Text = "Next: " .. quote.Name
		ui.Need.Text = Format.Money(quote.Cost) .. (if next(quote.Need) then "  ·  " .. needText(quote.Need) else "") .. (if quote.Minutes >= 1 then "  ·  " .. math.ceil(quote.Minutes) .. " min" else "")
		ui.Why.Text = if quote.Ok then "" else (if quote.Why == "Level" then "Needs Settlement level " .. quote.Level else quote.Reason)
		Kit.setEnabled(button, quote.Ok)
		button.Visible = true
	else
		ui.Next.Text = if quote then "This is the last stage." else "Loading…"
		ui.Need.Text, ui.Why.Text = "", ""
		button.Visible = false
	end
	ui.Colors.Visible = kit.Kind == "building" or kit.Kind == "prop"
end

refresh = function()
	if not active or not state then
		return
	end
	showBudgets()
	showShelf()
	showDetails()
	local held = holding ~= nil
	ui.Reason.Visible = held
	ui.Place.Visible = held and UserInputService.PreferredInput == Enum.PreferredInput.Touch
	ui.Rotate.Visible = held
	Kit.setEnabled(ui.Undo, #undo > 0)
end

local function build()
	local gui = Kit.make("ScreenGui", { Name = "SkibidiBuild", ResetOnSpawn = false, Enabled = false, DisplayOrder = 4, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, playerGui)
	ui.Gui = gui
	ui.Highlight = Kit.make("Highlight", { FillColor = Theme.Colors.Gold, FillTransparency = 0.8, OutlineColor = Theme.Colors.Gold, DepthMode = Enum.HighlightDepthMode.Occluded }, gui)

	-- Top: name, budgets, undo and exit
	local top = Kit.panel({ Name = "Top", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 10), Size = UDim2.fromOffset(900, 52), Active = true }, gui)
	Kit.autoScale(top)
	Kit.title({ Text = "Build Mode", TextSize = 22, Position = UDim2.fromOffset(18, 0), Size = UDim2.new(0, 170, 1, 0) }, top)
	ui.Budgets = Kit.make("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(190, 14), Size = UDim2.new(1, -530, 0, 24) }, top)
	Kit.list(ui.Budgets, 14, true)
	ui.Undo = Kit.button({ Text = "Undo", Style = "dark", Size = UDim2.fromOffset(100, 38), TextSize = 15 }, top)
	ui.Undo.AnchorPoint, ui.Undo.Position = Vector2.new(1, 0.5), UDim2.new(1, -116, 0.5, 0)
	ui.Undo.Activated:Connect(takeBack)
	ui.Layouts = Kit.button({ Text = "Layouts", Style = "dark", Size = UDim2.fromOffset(104, 38), TextSize = 15 }, top)
	ui.Layouts.Name = "Layouts"
	ui.Layouts.AnchorPoint, ui.Layouts.Position = Vector2.new(1, 0.5), UDim2.new(1, -224, 0.5, 0)
	ui.Layouts.Activated:Connect(function()
		BuildMode.ShowLayouts(not LayoutPanel.IsOpen())
	end)
	local done = Kit.button({ Text = "Done", Style = "primary", Size = UDim2.fromOffset(100, 38), TextSize = 15 }, top)
	done.AnchorPoint, done.Position = Vector2.new(1, 0.5), UDim2.new(1, -8, 0.5, 0)
	done.Activated:Connect(leave)

	-- Left: kits in the plot storage
	local side = Kit.panel({ Name = "Kits", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 12, 0.5, 20), Size = UDim2.fromOffset(290, 520), Active = true }, gui)
	Kit.autoScale(side)
	ui.Side = side
	LayoutPanel.Mount(gui, function(): CFrame?
		return if state then state.Frame else nil
	end)
	local tabs = Kit.make("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(10, 10), Size = UDim2.new(1, -20, 0, 76) }, side)
	Kit.make("UIGridLayout", { CellSize = UDim2.fromOffset(86, 34), CellPadding = UDim2.fromOffset(6, 6) }, tabs)
	ui.Tabs = {}
	for index, entry in TABS do
		local button = Kit.button({ Text = entry.Name, Style = "dark", TextSize = 14, LayoutOrder = index }, tabs)
		button.Name = entry.Name
		ui.Tabs[entry.Name] = button
		button.Activated:Connect(function()
			tab = entry
			refresh()
		end)
	end
	ui.Shelf = Kit.make("ScrollingFrame", {
		BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
		Position = UDim2.fromOffset(12, 96), Size = UDim2.new(1, -20, 1, -106),
	}, side)
	Kit.list(ui.Shelf, 6)

	-- Right: the chosen thing
	local details = Kit.panel({ Name = "Details", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 20), Size = UDim2.fromOffset(310, 440), Visible = false, Active = true }, gui)
	Kit.autoScale(details)
	ui.Details = details
	ui.Name = Kit.label({ TextSize = 19, FontFace = Theme.Fonts.Black, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(16, 12), Size = UDim2.new(1, -32, 0, 48) }, details)
	ui.About = Kit.label({ TextSize = 14, TextColor3 = Theme.Colors.Muted, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(16, 62), Size = UDim2.new(1, -32, 0, 54) }, details)
	local move = Kit.button({ Text = "Move", Style = "dark", Size = UDim2.fromOffset(134, 42), TextSize = 16 }, details)
	move.Position = UDim2.fromOffset(16, 122)
	move.Activated:Connect(function()
		local key = chosen
		local entry = key and state.Placed[key]
		if entry then
			local real = BuildMode.Find(key :: string)
			pick(Kits.ByKey[entry.K], entry.R, key, entry.C, entry.M)
			cell.X, cell.Y = entry.X, entry.Y
			if real then
				BuildMode.Hide(real, true)
			end
		end
	end)
	local store = Kit.button({ Text = "Store", Style = "dark", Size = UDim2.fromOffset(134, 42), TextSize = 16 }, details)
	store.Position = UDim2.fromOffset(160, 122)
	store.Activated:Connect(function()
		local entry = chosen and state.Placed[chosen]
		if entry then
			pendingUndo = { "place", entry.K, entry.X, entry.Y, entry.R, entry.C }
			send("store", chosen)
		end
	end)
	ui.Colors = Kit.make("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(16, 174), Size = UDim2.new(1, -32, 0, 54) }, details)
	Kit.make("UIGridLayout", { CellSize = UDim2.fromOffset(24, 24), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder }, ui.Colors)
	for index = 0, #KitModels.Colors do
		local swatch = Kit.make("TextButton", { Text = if index == 0 then "–" else "", TextColor3 = Theme.Colors.Text, BackgroundColor3 = if index == 0 then Theme.Colors.PanelLighter else Color3.fromHex(KitModels.Colors[index]), AutoButtonColor = false, LayoutOrder = index }, ui.Colors)
		Kit.corner(swatch, 6)
		swatch.Activated:Connect(function()
			if chosen then
				send("color", chosen, index)
			end
		end)
	end
	ui.Next = Kit.label({ TextSize = 16, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(16, 238), Size = UDim2.new(1, -32, 0, 40) }, details)
	ui.Need = Kit.label({ TextSize = 14, TextColor3 = Theme.Colors.Money, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(16, 280), Size = UDim2.new(1, -32, 0, 54) }, details)
	ui.Why = Kit.label({ TextSize = 14, TextColor3 = Theme.Colors.RedLight, TextWrapped = true, Position = UDim2.fromOffset(16, 336), Size = UDim2.new(1, -32, 0, 34) }, details)
	ui.Upgrade = Kit.button({ Text = "Upgrade", Style = "primary", Size = UDim2.new(1, -32, 0, 46), TextSize = 18 }, details)
	ui.Upgrade.Position = UDim2.new(0, 16, 1, -60)
	ui.Upgrade.Activated:Connect(function()
		if quote and quote.Ok and chosen and ui.Upgrade.Active then
			Kit.setEnabled(ui.Upgrade, false)
			send("upgrade", chosen, quote.Cost, HttpService:GenerateGUID(false))
		end
	end)

	-- Bottom: the reason and the buttons for the preview
	local bottom = Kit.make("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -18), Size = UDim2.fromOffset(560, 96) }, gui)
	Kit.autoScale(bottom)
	ui.Reason = Kit.label({ TextSize = 18, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 30), Visible = false }, bottom)
	Kit.textStroke(ui.Reason, 2, 0.2)
	local row = Kit.make("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 40), Size = UDim2.new(1, 0, 0, 46) }, bottom)
	Kit.list(row, 10, true, Enum.HorizontalAlignment.Center)
	ui.Place = Kit.button({ Text = "Place", Style = "primary", Size = UDim2.fromOffset(130, 44), TextSize = 17, LayoutOrder = 1 }, row)
	ui.Place.Activated:Connect(commit)
	ui.Rotate = Kit.button({ Text = "Rotate", Style = "dark", Size = UDim2.fromOffset(130, 44), TextSize = 16, LayoutOrder = 2 }, row)
	ui.Rotate.Activated:Connect(rotate)
	ui.Cancel = Kit.button({ Text = "Back", Style = "dark", Size = UDim2.fromOffset(130, 44), TextSize = 16, LayoutOrder = 3 }, row)
	ui.Cancel.Activated:Connect(cancel)

	-- Is the pointer on a panel? Then a held button must not draw fences.
	ui.OverPanel = function(): boolean
		local at = UserInputService:GetMouseLocation()
		local inset = game:GetService("GuiService"):GetGuiInset()
		for _, object in playerGui:GetGuiObjectsAtPosition(at.X - inset.X, at.Y - inset.Y) do
			if object:IsDescendantOf(gui) and object.Active then
				return true
			end
		end
		return false
	end
end

local function answer(new: any)
	state = new
	local result = new.Result
	if result and result.Quote then
		if result.Key == chosen then
			quote = result.Quote
		end
	elseif result then
		if result.Ok and pendingUndo then
			table.insert(undo, if pendingUndo[1] == "placed" then { "store", result.Key } else pendingUndo)
			if #undo > 30 then
				table.remove(undo, 1)
			end
		elseif not result.Ok and holding and holding.Key then
			drop()
		end
		pendingUndo = nil
		if holding and not holding.Key and stock(holding.Kit) <= 0 then
			drop()
		end
		if chosen then
			if state.Placed[chosen] then
				send("quote", chosen)
			else
				chosen, quote = nil, nil
			end
		end
	end
	if active then
		if result and result.Ok and result.To then
			Toasts.Show("Upgrade started.", "success")
		end
		refresh()
	end
end

function BuildMode.Mount()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	action = remotes:WaitForChild("BuildAction") :: RemoteEvent
	build();
	(remotes:WaitForChild("BuildState") :: RemoteEvent).OnClientEvent:Connect(answer)

	local function context(name: string, on: boolean): InputContext
		local made = Instance.new("InputContext")
		made.Name = name
		made.Enabled = on
		made.Parent = playerGui
		return made
	end
	local always, inside = context("BuildToggle", true), context("BuildContext", false)
	for name, keys in KEYS do
		local input = Instance.new("InputAction")
		input.Name = name
		for index, key in keys do
			local binding = Instance.new("InputBinding")
			binding.Name = "Key" .. index
			binding.KeyCode = key
			binding.Parent = input
		end
		input.Parent = if name == "Toggle" then always else inside
		actions[name] = input
	end
	actions.Toggle.Pressed:Connect(function()
		if not UserInputService:GetFocusedTextBox() then
			BuildMode.Toggle()
		end
	end)
	actions.Rotate.Pressed:Connect(rotate)
	actions.Cancel.Pressed:Connect(cancel)
	actions.Undo.Pressed:Connect(takeBack)
	actions.Confirm.Pressed:Connect(function()
		if holding then
			commit()
		else
			choose(thingAt((workspace.CurrentCamera :: Camera).ViewportSize / 2))
		end
	end)
	playerGui:GetAttributeChangedSignal("BuildMode"):Connect(function()
		inside.Enabled = playerGui:GetAttribute("BuildMode") == true
	end)
	for name, button in { Rotate = ui.Rotate, Cancel = ui.Cancel, Undo = ui.Undo } do
		local chip = Kit.keyChip(button, actions[name])
		chip.Position = UDim2.fromOffset(6, 8)
	end

	-- The way in: a button that shows on your own plot.
	local hud = Kit.make("ScreenGui", { Name = "SkibidiBuildButton", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, playerGui)
	local open = Kit.button({ Text = "Build", Style = "dark", Size = UDim2.fromOffset(140, 44), TextSize = 17 }, hud)
	open.Name = "Build"
	open.AnchorPoint = Vector2.new(1, 1)
	open.Position = UDim2.new(1, -20, 1, -170)
	open.Visible = false
	Kit.autoScale(open)
	Kit.keyChip(open, actions.Toggle).Position = UDim2.fromOffset(8, 8)
	open.Activated:Connect(BuildMode.Toggle)
	task.spawn(function()
		while true do
			open.Visible = not active and onPlot()
			task.wait(0.5)
		end
	end)
	send("sync")
end

return BuildMode
