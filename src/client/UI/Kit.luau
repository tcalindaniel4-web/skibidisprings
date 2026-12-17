--!strict
-- Kit: the building blocks every screen is made from (panels, labels, buttons, windows),
-- so all screens look and behave the same. Style: "Sunset Arcade" (see Theme).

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
		Color = color or Theme.Colors.Outline,
		Thickness = thickness or 1.5,
		Transparency = transparency or 0.85,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		LineJoinMode = Enum.LineJoinMode.Round,
	}, parent)
end

-- Dark outline around the letters of a label (the arcade "sticker" text look).
function Kit.textStroke(label: Instance, thickness: number?, transparency: number?): UIStroke
	return Kit.make("UIStroke", {
		Color = Theme.Colors.Ink,
		Thickness = thickness or Theme.Stroke.Text,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
		LineJoinMode = Enum.LineJoinMode.Round,
	}, label)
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

-- Light top, darker bottom lip: makes a flat colored frame look like a chunky 3D button.
function Kit.shade(parent: Instance): UIGradient
	return Kit.gradient(parent, Theme.ButtonShade, 90)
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

-- A round colored badge with an icon or letter in it (money "$", location icons...).
function Kit.iconBadge(props: { [string]: any }, parent: Instance?): TextLabel
	local badge = Kit.make("TextLabel", {
		Size = UDim2.fromOffset(34, 34),
		BackgroundColor3 = Theme.Colors.Sunset,
		FontFace = Theme.Fonts.Black,
		TextSize = 20,
		TextColor3 = Theme.Colors.Text,
		Text = "",
	})
	for key, value in props do
		(badge :: any)[key] = value
	end
	Kit.make("UICorner", { CornerRadius = UDim.new(1, 0) }, badge)
	Kit.stroke(badge, Theme.Colors.Outline, 2, 0)
	Kit.shade(badge)
	badge.Parent = parent
	return badge
end

-- A deep plum rounded panel with a white arcade outline. radius defaults to Theme.Radius.Medium.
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
	Kit.stroke(frame, Theme.Colors.Outline, Theme.Stroke.Panel, 0.1)
	Kit.gradient(frame, Theme.PanelShade, 90)
	frame.Parent = parent
	return frame
end

-- Scales a top-level frame so it looks the same size on phones, tablets and PCs.
-- minScale overrides Theme.MinScale (e.g. to keep touch buttons big enough on small phones).
function Kit.autoScale(target: GuiObject, minScale: number?)
	local scale = Kit.make("UIScale", {}, target)
	local function update()
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		local viewport = camera.ViewportSize
		local s = math.min(viewport.X / Theme.DesignSize.X, viewport.Y / Theme.DesignSize.Y)
		scale.Scale = math.clamp(s, minScale or Theme.MinScale, Theme.MaxScale)
	end
	update()
	local camera = Workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
	end
end

-- Buttons ----------------------------------------------------------------------

-- Grows and tilts a little on hover and squashes on press, like arcade buttons.
-- tilt = false keeps it straight (wide buttons look odd tilted).
function Kit.bounce(button: GuiButton, tilt: boolean?)
	local scale = Kit.make("UIScale", {}, button)
	local hovering = false
	local doTilt = tilt ~= false and button.AbsoluteSize.X < 200
	local function set(value: number, rotation: number)
		Kit.tween(scale, Theme.Tweens.Fast, { Scale = value })
		if doTilt then
			Kit.tween(button, Theme.Tweens.Fast, { Rotation = rotation })
		end
	end
	button.MouseEnter:Connect(function()
		doTilt = tilt ~= false and button.AbsoluteSize.X < 200
		hovering = true
		set(1.06, -2)
	end)
	button.MouseLeave:Connect(function()
		hovering = false
		set(1, 0)
	end)
	button.MouseButton1Down:Connect(function()
		set(0.93, 0)
	end)
	button.MouseButton1Up:Connect(function()
		if hovering then
			set(1.06, -2)
		else
			set(1, 0)
		end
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
		Size = options.Size or UDim2.new(1, 0, 0, 48),
		-- A UIGradient also tints the button's text, so "Gradient" buttons get the solid sunset
		-- color with the grey 3D shade instead; that keeps the text white.
		BackgroundColor3 = if options.Gradient then Theme.Colors.Sunset else (options.Color or Theme.Colors.PanelLighter),
		AutoButtonColor = false,
		BorderSizePixel = 0,
		FontFace = Theme.Fonts.Black,
		TextSize = options.TextSize or Theme.TextSize.Large,
		TextColor3 = Theme.Colors.Text,
		Text = options.Text,
		LayoutOrder = options.LayoutOrder or 0,
	}, parent)
	Kit.corner(button, Theme.Radius.Medium)
	Kit.stroke(button, Theme.Colors.Outline, Theme.Stroke.Button - 0.5, 0.05)
	Kit.shade(button)
	-- Keep the text above the darker lip.
	Kit.make("UIPadding", { PaddingBottom = UDim.new(0, 4) }, button)
	Kit.bounce(button, false)
	return button
end

-- Turns a button on or off: off buttons are greyed out and ignore clicks.
function Kit.setEnabled(button: TextButton, enabled: boolean)
	button.Active = enabled
	button.AutoButtonColor = false
	button.BackgroundTransparency = if enabled then 0 else 0.6
	button.TextTransparency = if enabled then 0 else 0.1
	local stroke = button:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Transparency = if enabled then 0.05 else 0.6
	end
end

-- Windows ----------------------------------------------------------------------
-- One window is open at a time. Every window has a dimmed backdrop, a colored arcade title
-- bar and a red close button in its top-right corner (Roblox's own convention).
-- Escape on PC and B on a gamepad close it too.

Kit.WindowHeader = 60 -- height of the title bar
Kit.WindowBodyTop = 76 -- where the body starts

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

local function darker(color: Color3, amount: number): Color3
	local h, s, v = color:ToHSV()
	return Color3.fromHSV(h, s, v * (1 - amount))
end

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
	Kit.stroke(frame, Theme.Colors.Outline, Theme.Stroke.Button, 0)
	Kit.gradient(frame, Theme.PanelShade, 90)
	local popScale = Kit.make("UIScale", { Scale = 0.85 }, frame)

	-- Title bar: a chunky accent strip with a darker lip, the title and the close button.
	local header = Kit.make("Frame", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, Kit.WindowHeader),
		BackgroundColor3 = accent,
		BorderSizePixel = 0,
	}, frame)
	Kit.corner(header, Theme.Radius.Large)
	Kit.make("Frame", { -- squares the bottom corners of the header
		Position = UDim2.new(0, 0, 1, -Theme.Radius.Large),
		Size = UDim2.new(1, 0, 0, Theme.Radius.Large),
		BackgroundColor3 = accent,
		BorderSizePixel = 0,
	}, header)
	Kit.make("Frame", { -- darker lip
		Position = UDim2.new(0, 0, 1, -6),
		Size = UDim2.new(1, 0, 0, 6),
		BackgroundColor3 = darker(accent, 0.35),
		BorderSizePixel = 0,
	}, header)
	Kit.make("Frame", { -- soft highlight along the top
		Position = UDim2.fromOffset(Theme.Radius.Large, 6),
		Size = UDim2.new(1, -Theme.Radius.Large * 2, 0, 6),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.75,
		BorderSizePixel = 0,
	}, header)

	local titleLabel = Kit.label({
		Text = title,
		FontFace = Theme.Fonts.Black,
		TextSize = Theme.TextSize.Title,
		Position = UDim2.fromOffset(22, 0),
		Size = UDim2.new(1, -100, 1, -6),
	}, header)
	Kit.textStroke(titleLabel, 2.5)

	local close = Kit.make("TextButton", {
		Name = "Close",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, -3),
		Size = UDim2.fromOffset(42, 42),
		BackgroundColor3 = Theme.Colors.Danger,
		AutoButtonColor = false,
		FontFace = Theme.Fonts.Black,
		TextSize = 24,
		TextColor3 = Color3.new(1, 1, 1),
		Text = "X",
	}, header)
	Kit.corner(close, Theme.Radius.Small)
	Kit.stroke(close, Theme.Colors.Outline, 2.5, 0)
	Kit.shade(close)
	Kit.make("UIPadding", { PaddingBottom = UDim.new(0, 3) }, close)
	Kit.bounce(close)

	local body = Kit.make("Frame", {
		Position = UDim2.fromOffset(24, Kit.WindowBodyTop),
		Size = UDim2.new(1, -48, 1, -(Kit.WindowBodyTop + 20)),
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
		Kit.tween(backdrop, Theme.Tweens.Normal, { BackgroundTransparency = 0.4 })
		Kit.tween(popScale, Theme.Tweens.Pop, { Scale = 1 })
		if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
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
