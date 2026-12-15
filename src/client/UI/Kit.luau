--!strict
-- Kit: the building blocks every screen is made from (panels, labels, buttons, windows),
-- so all screens look and behave the same.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Theme = require(script.Parent.Theme)

local Kit = {}

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- Basics -----------------------------------------------------------------------

function Kit.make(className: string, props: { [string]: any }?, parent: Instance?): any
	local instance = Instance.new(className)
	if props then
		for key, value in props do
			(instance :: any)[key] = value
		end
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end

function Kit.tween(instance: Instance, info: TweenInfo, goal: { [string]: any }): Tween
	local tween = TweenService:Create(instance, info, goal)
	tween:Play()
	return tween
end

function Kit.corner(parent: Instance, radius: number?)
	Kit.make("UICorner", { CornerRadius = UDim.new(0, radius or Theme.Radius.Medium) }, parent)
end

function Kit.stroke(parent: Instance, color: Color3?, thickness: number?, transparency: number?): UIStroke
	return Kit.make("UIStroke", {
		Color = color or Color3.new(1, 1, 1),
		Thickness = thickness or 1.5,
		Transparency = transparency or 0.85,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, parent)
end

function Kit.padding(parent: Instance, all: number, horizontal: number?)
	local h = UDim.new(0, horizontal or all)
	local v = UDim.new(0, all)
	Kit.make("UIPadding", { PaddingLeft = h, PaddingRight = h, PaddingTop = v, PaddingBottom = v }, parent)
end

function Kit.list(parent: Instance, gap: number, horizontal: boolean?, align: Enum.HorizontalAlignment?): UIListLayout
	return Kit.make("UIListLayout", {
		Padding = UDim.new(0, gap),
		FillDirection = if horizontal then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical,
		HorizontalAlignment = align or Enum.HorizontalAlignment.Left,
		VerticalAlignment = if horizontal then Enum.VerticalAlignment.Center else Enum.VerticalAlignment.Top,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, parent)
end

function Kit.gradient(parent: Instance, sequence: ColorSequence, rotation: number?): UIGradient
	return Kit.make("UIGradient", { Color = sequence, Rotation = rotation or 0 }, parent)
end

-- A text label with the theme's font. Pass any extra properties in props.
function Kit.label(props: { [string]: any }, parent: Instance?): TextLabel
	local label = Kit.make("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = Theme.Fonts.Bold,
		TextSize = Theme.TextSize.Body,
		TextColor3 = Theme.Colors.Text,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, 0, 0, 24),
	})
	for key, value in props do
		(label :: any)[key] = value
	end
	label.Parent = parent
	return label
end

-- A dark rounded panel with a faint outline. radius defaults to Theme.Radius.Medium.
function Kit.panel(props: { [string]: any }, parent: Instance?, radius: number?): Frame
	local frame = Kit.make("Frame", {
		BackgroundColor3 = Theme.Colors.Panel,
		BackgroundTransparency = Theme.PanelTransparency,
		BorderSizePixel = 0,
	})
	for key, value in props do
		(frame :: any)[key] = value
	end
	Kit.corner(frame, radius or Theme.Radius.Medium)
	Kit.stroke(frame)
	frame.Parent = parent
	return frame
end

-- Scales a top-level frame so it looks the same size on phones, tablets and PCs.
function Kit.autoScale(target: GuiObject)
	local scale = Kit.make("UIScale", {}, target)
	local function update()
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		local viewport = camera.ViewportSize
		local s = math.min(viewport.X / Theme.DesignSize.X, viewport.Y / Theme.DesignSize.Y)
		scale.Scale = math.clamp(s, Theme.MinScale, Theme.MaxScale)
	end
	update()
	local camera = Workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
	end
end

-- Buttons ----------------------------------------------------------------------

-- Grows a little on hover and shrinks on press, like most modern game buttons.
function Kit.bounce(button: GuiButton)
	local scale = Kit.make("UIScale", {}, button)
	local hovering = false
	local function setScale(value: number)
		Kit.tween(scale, Theme.Tweens.Fast, { Scale = value })
	end
	button.MouseEnter:Connect(function()
		hovering = true
		setScale(1.05)
	end)
	button.MouseLeave:Connect(function()
		hovering = false
		setScale(1)
	end)
	button.MouseButton1Down:Connect(function()
		setScale(0.94)
	end)
	button.MouseButton1Up:Connect(function()
		setScale(if hovering then 1.05 else 1)
	end)
end

export type ButtonOptions = {
	Text: string,
	Color: Color3?,
	Gradient: ColorSequence?,
	Size: UDim2?,
	TextSize: number?,
	LayoutOrder: number?,
}

function Kit.button(options: ButtonOptions, parent: Instance?): TextButton
	local button = Kit.make("TextButton", {
		Size = options.Size or UDim2.new(1, 0, 0, 46),
		BackgroundColor3 = if options.Gradient then Color3.new(1, 1, 1) else (options.Color or Theme.Colors.PanelLighter),
		AutoButtonColor = false,
		BorderSizePixel = 0,
		FontFace = Theme.Fonts.Black,
		TextSize = options.TextSize or Theme.TextSize.Large,
		TextColor3 = Theme.Colors.Text,
		Text = options.Text,
		LayoutOrder = options.LayoutOrder or 0,
	}, parent)
	Kit.corner(button, Theme.Radius.Medium)
	Kit.stroke(button, Color3.new(1, 1, 1), 1.5, 0.75)
	if options.Gradient then
		Kit.gradient(button, options.Gradient, 0)
	end
	Kit.bounce(button)
	return button
end

-- Turns a button on or off: off buttons are greyed out and ignore clicks.
function Kit.setEnabled(button: TextButton, enabled: boolean)
	button.Active = enabled
	button.AutoButtonColor = false
	button.BackgroundTransparency = if enabled then 0 else 0.55
	button.TextTransparency = if enabled then 0 else 0.4
end

-- Windows ----------------------------------------------------------------------
-- One window is open at a time. Every window has a dimmed backdrop, a title bar and a
-- square red close button in its top-right corner (Roblox's own convention).
-- Escape on PC and B on a gamepad close it too.

local windowGui = Kit.make("ScreenGui", {
	Name = "SkibidiWindows",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 10,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, playerGui)

export type Window = {
	Root: Frame,
	Body: Frame,
	IsOpen: () -> boolean,
	Open: () -> (),
	Close: () -> (),
	OnClose: (callback: () -> ()) -> (),
}

local currentWindow: Window? = nil

function Kit.window(title: string, accent: Color3, size: Vector2): Window
	local backdrop = Kit.make("TextButton", {
		Name = title,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.Colors.Backdrop,
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Text = "",
		Visible = false,
	}, windowGui)

	local holder = Kit.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(size.X, size.Y),
		BackgroundTransparency = 1,
	}, backdrop)
	Kit.autoScale(holder)

	local frame = Kit.make("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.Colors.Panel,
		BorderSizePixel = 0,
		Active = true, -- clicks on the window don't reach the backdrop
	}, holder)
	Kit.corner(frame, Theme.Radius.Large)
	Kit.stroke(frame, accent, 2, 0.35)
	local popScale = Kit.make("UIScale", { Scale = 0.85 }, frame)

	-- Title bar: a thin accent line, the title and the close button.
	Kit.make("Frame", {
		Size = UDim2.new(1, -40, 0, 4),
		Position = UDim2.fromOffset(20, 0),
		BackgroundColor3 = accent,
		BorderSizePixel = 0,
	}, frame)
	Kit.label({
		Text = title,
		FontFace = Theme.Fonts.Black,
		TextSize = Theme.TextSize.Title,
		Position = UDim2.fromOffset(24, 16),
		Size = UDim2.new(1, -100, 0, 36),
	}, frame)

	local close = Kit.make("TextButton", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 14),
		Size = UDim2.fromOffset(40, 40),
		BackgroundColor3 = Theme.Colors.Danger,
		AutoButtonColor = false,
		FontFace = Theme.Fonts.Black,
		TextSize = 22,
		TextColor3 = Color3.new(1, 1, 1),
		Text = "✕",
	}, frame)
	Kit.corner(close, Theme.Radius.Small)
	Kit.bounce(close)

	local body = Kit.make("Frame", {
		Position = UDim2.fromOffset(24, 68),
		Size = UDim2.new(1, -48, 1, -88),
		BackgroundTransparency = 1,
	}, frame)

	local open = false
	local closeCallbacks: { () -> () } = {}
	local window: Window

	local function closeWindow()
		if not open then
			return
		end
		open = false
		if currentWindow == window then
			currentWindow = nil
		end
		Kit.tween(backdrop, Theme.Tweens.Fast, { BackgroundTransparency = 1 })
		local tween = Kit.tween(popScale, Theme.Tweens.Fast, { Scale = 0.85 })
		tween.Completed:Connect(function()
			if not open then
				backdrop.Visible = false
			end
		end)
		for _, callback in closeCallbacks do
			task.spawn(callback)
		end
	end

	local function openWindow()
		if currentWindow and currentWindow ~= window then
			currentWindow.Close()
		end
		currentWindow = window
		if open then
			return
		end
		open = true
		backdrop.Visible = true
		popScale.Scale = 0.85
		Kit.tween(backdrop, Theme.Tweens.Normal, { BackgroundTransparency = 0.45 })
		Kit.tween(popScale, Theme.Tweens.Pop, { Scale = 1 })
		if UserInputService.GamepadEnabled then
			GuiService.SelectedObject = close
		end
	end

	close.Activated:Connect(closeWindow)
	backdrop.Activated:Connect(closeWindow)

	window = {
		Root = frame,
		Body = body,
		IsOpen = function()
			return open
		end,
		Open = openWindow,
		Close = closeWindow,
		OnClose = function(callback: () -> ())
			table.insert(closeCallbacks, callback)
		end,
	}
	return window
end

UserInputService.InputBegan:Connect(function(input: InputObject)
	if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonB then
		if currentWindow then
			currentWindow.Close()
		end
	end
end)

return Kit
