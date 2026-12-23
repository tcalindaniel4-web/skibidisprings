--!strict
-- Kit: the building blocks every screen is made from (panels, labels, buttons, slots,
-- windows), so all screens look and behave the same. Style: "Neon Heist" (see Theme).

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
	if className == "TextLabel" or className == "TextButton" or className == "TextBox" then
		(instance :: any).Text = "" -- otherwise it says "Label" or "Button" until somebody writes on it
	end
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
	if playerGui:GetAttribute("Calm") and info.RepeatCount == 0 then
		info = TweenInfo.new(0.01) -- reduced motion: the result at once
	end
	local tween = TweenService:Create(instance, info, goal)
	tween:Play()
	return tween
end

function Kit.corner(parent: Instance, radius: number?)
	Kit.make("UICorner", { CornerRadius = UDim.new(0, radius or Theme.Radius.Medium) }, parent)
end

function Kit.stroke(parent: Instance, color: Color3?, thickness: number?, transparency: number?): UIStroke
	return Kit.make("UIStroke", {
		Color = color or Theme.Colors.Edge,
		Thickness = thickness or 1.5,
		Transparency = transparency or Theme.EdgeTransparency,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		LineJoinMode = Enum.LineJoinMode.Round,
	}, parent)
end

-- Dark outline around the letters of a label, so text reads on any background.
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

-- Light top, darker bottom: gives a flat colored button some depth.
function Kit.shade(parent: Instance): UIGradient
	return Kit.gradient(parent, Theme.ButtonShade, 90)
end

-- Uppercase that also handles letters with marks (string.upper only knows a-z).
local UPPER = { ["ă"] = "Ă", ["â"] = "Â", ["î"] = "Î", ["ș"] = "Ș", ["ț"] = "Ț", ["ş"] = "Ş", ["ţ"] = "Ţ" }
function Kit.upper(text: string): string
	local result = string.upper(text)
	for lower, upper in UPPER do
		result = string.gsub(result, lower, upper)
	end
	return result
end

-- Neon glow: three soft rings of the given color just outside a frame's edge. Put it only on
-- frames without a UIListLayout (the rings would join the layout).
function Kit.glow(target: GuiObject, color: Color3, radius: number?, strength: number?): Frame
	local holder = Kit.make("Frame", {
		Name = "Glow",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = target.ZIndex,
	}, target)
	local base = strength or 1
	local r = radius or Theme.Radius.Medium
	for index, ring in { { 2, 0.55 }, { 5, 0.78 }, { 9, 0.9 } } do
		local spread = ring[1]
		local frame = Kit.make("Frame", {
			Name = "Ring" .. index,
			Position = UDim2.fromOffset(-spread, -spread),
			Size = UDim2.new(1, spread * 2, 1, spread * 2),
			BackgroundTransparency = 1,
			ZIndex = target.ZIndex,
		}, holder)
		Kit.make("UICorner", { CornerRadius = UDim.new(0, r + spread) }, frame)
		Kit.make("UIStroke", {
			Color = color,
			Thickness = 3,
			Transparency = 1 - (1 - ring[2]) * base,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}, frame)
	end
	return holder
end

function Kit.setGlow(target: GuiObject, color: Color3?, visible: boolean)
	local holder = target:FindFirstChild("Glow")
	if not holder then
		return
	end
	(holder :: Frame).Visible = visible
	if color then
		for _, ring in holder:GetChildren() do
			local stroke = ring:FindFirstChildOfClass("UIStroke")
			if stroke then
				stroke.Color = color
			end
		end
	end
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

-- A big italic uppercase title ("NEON HEIST" look).
function Kit.title(props: { [string]: any }, parent: Instance?): TextLabel
	local text = props.Text
	local label = Kit.label({
		FontFace = Theme.Fonts.Black,
		TextSize = Theme.TextSize.Title,
	}, parent)
	for key, value in props do
		(label :: any)[key] = value
	end
	if typeof(text) == "string" then
		label.Text = Kit.upper(text)
	end
	Kit.textStroke(label, 2, 0.3)
	return label
end

-- A rounded colored square with an icon or letter in it.
function Kit.iconBadge(props: { [string]: any }, parent: Instance?): TextLabel
	local badge = Kit.make("TextLabel", {
		Size = UDim2.fromOffset(34, 34),
		BackgroundColor3 = Theme.Colors.Red,
		FontFace = Theme.Fonts.BlackUpright,
		TextSize = 20,
		TextColor3 = Theme.Colors.Text,
		Text = "",
	})
	for key, value in props do
		(badge :: any)[key] = value
	end
	Kit.corner(badge, Theme.Radius.Small + 2)
	Kit.stroke(badge, Color3.new(1, 1, 1), 1.5, 0.55)
	Kit.shade(badge)
	badge.Parent = parent
	return badge
end

-- A dark glass panel with a thin neon edge. radius defaults to Theme.Radius.Medium.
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
	Kit.stroke(frame, Theme.Colors.Edge, Theme.Stroke.Panel, Theme.EdgeTransparency)
	Kit.gradient(frame, Theme.PanelShade, 90)
	frame.Parent = parent
	return frame
end

-- Scales a top-level frame so it looks the same size on phones, tablets and PCs.
-- minScale overrides Theme.MinScale (e.g. to keep touch buttons big enough on small phones).
function Kit.autoScale(target: GuiObject, minScale: number?, maxScale: number?)
	local scale = Kit.make("UIScale", {}, target)
	local function update()
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		local viewport = camera.ViewportSize
		local s = math.min(viewport.X / Theme.DesignSize.X, viewport.Y / Theme.DesignSize.Y)
		scale.Scale = math.clamp(s, minScale or Theme.MinScale, maxScale or Theme.MaxScale) * ((playerGui:GetAttribute("InterfaceScale") :: number?) or 1)
	end
	update()
	local changed = playerGui:GetAttributeChangedSignal("InterfaceScale"):Connect(update)
	target.Destroying:Connect(function()
		changed:Disconnect()
	end)
	local camera = Workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
	end
	return scale
end

-- Buttons ----------------------------------------------------------------------

-- Grows a little on hover and squashes on press.
function Kit.bounce(button: GuiButton, _tilt: boolean?)
	local scale = Kit.make("UIScale", {}, button)
	local hovering = false
	button.MouseEnter:Connect(function()
		hovering = true
		Kit.tween(scale, Theme.Tweens.Fast, { Scale = 1.04 })
	end)
	button.MouseLeave:Connect(function()
		hovering = false
		Kit.tween(scale, Theme.Tweens.Fast, { Scale = 1 })
	end)
	button.MouseButton1Down:Connect(function()
		Kit.tween(scale, Theme.Tweens.Fast, { Scale = 0.95 })
	end)
	button.MouseButton1Up:Connect(function()
		Kit.tween(scale, Theme.Tweens.Fast, { Scale = if hovering then 1.04 else 1 })
	end)
end

export type ButtonOptions = {
	Text: string,
	Color: Color3?, -- a solid color button
	Gradient: ColorSequence?, -- (old option) = the red main button
	Style: string?, -- "primary" (red), "dark" (glass), "ghost" (outline only)
	Size: UDim2?,
	TextSize: number?,
	LayoutOrder: number?,
}

local STYLE_STROKE = {
	primary = { Theme.Colors.RedLight, 0.1 },
	dark = { Theme.Colors.Edge, 0.35 },
	ghost = { Theme.Colors.RedLight, 0.3 },
	color = { Color3.new(1, 1, 1), 0.55 },
}

function Kit.button(options: ButtonOptions, parent: Instance?): TextButton
	local style = options.Style
		or (if options.Gradient then "primary" elseif options.Color then "color" else "dark")
	local color = if style == "primary"
		then Theme.Colors.Red
		elseif style == "color" then options.Color or Theme.Colors.Red
		else Theme.Colors.PanelLight
	local button = Kit.make("TextButton", {
		Size = options.Size or UDim2.new(1, 0, 0, 48),
		BackgroundColor3 = color,
		BackgroundTransparency = if style == "ghost" then 0.85 elseif style == "dark" then 0.1 else 0,
		AutoButtonColor = false,
		BorderSizePixel = 0,
		FontFace = Theme.Fonts.Black,
		TextSize = options.TextSize or Theme.TextSize.Large,
		TextColor3 = if style == "ghost" then Theme.Colors.RedLight else Theme.Colors.Text,
		Text = options.Text,
		LayoutOrder = options.LayoutOrder or 0,
	}, parent)
	button:SetAttribute("KitStyle", style)
	Kit.corner(button, Theme.Radius.Medium)
	local strokeStyle = STYLE_STROKE[style] or STYLE_STROKE.dark
	Kit.stroke(button, strokeStyle[1], 1.5, strokeStyle[2])
	if style ~= "ghost" then
		Kit.shade(button)
	end
	Kit.textStroke(button, 1.5, 0.45)
	Kit.bounce(button, false)
	return button
end

-- Turns a button on or off: off buttons are greyed out and ignore clicks.
function Kit.setEnabled(button: TextButton, enabled: boolean)
	button.Active = enabled
	button.AutoButtonColor = false
	local style = button:GetAttribute("KitStyle")
	local base = if style == "ghost" then 0.85 elseif style == "dark" then 0.1 else 0
	button.BackgroundTransparency = if enabled then base else math.max(base, 0.55)
	button.TextTransparency = if enabled then 0 else 0.35
	for _, child in button:GetChildren() do
		if child:IsA("UIStroke") and child.ApplyStrokeMode == Enum.ApplyStrokeMode.Border then
			local strokeStyle = STYLE_STROKE[style :: any] or STYLE_STROKE.dark
			child.Transparency = if enabled then strokeStyle[2] else 0.75
		end
	end
end

-- Key chips ---------------------------------------------------------------------
-- The little white chip with the key: "G" on keyboard, the button icon on gamepad, hidden on
-- touch (there the button itself is the control). Follows the InputAction's binding.

function Kit.keyChip(parent: GuiObject, action: InputAction?, fixedText: string?): Frame
	local chip = Kit.make("Frame", {
		Name = "KeyChip",
		Size = UDim2.fromOffset(26, 26),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ZIndex = 4,
	}, parent)
	Kit.corner(chip, 7)
	Kit.make("Frame", { -- the key's darker bottom edge
		Name = "Lip",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, 3),
		Size = UDim2.new(1, 0, 0, 8),
		BackgroundColor3 = Color3.fromRGB(150, 135, 190),
		ZIndex = 3,
	}, chip)
	local lip = chip:FindFirstChild("Lip") :: Frame
	Kit.corner(lip, 7)
	local text = Kit.label({
		FontFace = Theme.Fonts.BlackUpright,
		TextSize = 14,
		TextColor3 = Theme.Colors.Ink,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 5,
	}, chip)
	local image = Kit.make("ImageLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 5,
	}, chip)

	local function refresh()
		local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		if fixedText then
			chip.Visible = not touch
			text.Text = fixedText
			image.Visible = false
			return
		end
		local binding = action and action.PreferredBinding
		if touch or not binding or binding.KeyCode == Enum.KeyCode.None then
			chip.Visible = false
			return
		end
		chip.Visible = true
		local gamepad = UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
		local keyImage = if gamepad then UserInputService:GetImageForKeyCode(binding.KeyCode) else ""
		if keyImage ~= "" then
			image.Image = keyImage
			image.Visible = true
			text.Text = ""
			chip.BackgroundTransparency = 1
			lip.Visible = false
		else
			image.Visible = false
			lip.Visible = true
			text.Text = UserInputService:GetStringForKeyCode(binding.KeyCode)
			if text.Text == "" then
				text.Text = binding.KeyCode.Name
			end
			chip.BackgroundTransparency = 0
		end
	end
	if action then
		action:GetPropertyChangedSignal("PreferredBinding"):Connect(refresh)
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refresh)
	refresh()
	return chip
end

-- Icons --------------------------------------------------------------------------
-- An icon is either an image ("rbxassetid://...") or an emoji. Kit.icon makes a holder that
-- shows either; set it again with Kit.setIcon.

local function applySprite(image: ImageLabel, icon:string)
	local url,cell=string.match(icon,"^(rbxassetid://%d+)#(%d+)$")
	local index=tonumber(cell)
	image.ImageRectOffset=if index then Vector2.new((index%8)*128,math.floor(index/8)*128) else Vector2.zero
	image.ImageRectSize=if index then Vector2.new(128,128) else Vector2.zero
	image.Image=url or icon
end

function Kit.isImage(icon: string?): boolean
	return icon ~= nil and string.sub(icon, 1, 10) == "rbxassetid"
end

function Kit.icon(props: { [string]: any }, parent: Instance?): Frame
	local holder = Kit.make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(32, 32) })
	for key, value in props do
		if key ~= "Icon" and key ~= "TextSize" then
			(holder :: any)[key] = value
		end
	end
	Kit.make("ImageLabel", {
		Name = "Image",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = holder.ZIndex,
	}, holder)
	Kit.make("TextLabel", {
		Name = "Emoji",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		TextScaled = props.TextSize == nil,
		TextSize = props.TextSize or 14,
		FontFace = Theme.Fonts.Bold,
		TextColor3 = Theme.Colors.Text,
		ZIndex = holder.ZIndex,
	}, holder)
	Kit.setIcon(holder, props.Icon)
	holder.Parent = parent
	return holder
end

function Kit.setIcon(holder: Instance, icon: string?, transparency: number?)
	local image = holder:FindFirstChild("Image") :: ImageLabel
	local emoji = holder:FindFirstChild("Emoji") :: TextLabel
	local isImage = Kit.isImage(icon)
	applySprite(image,if isImage then icon :: string else "")
	image.Visible = isImage
	image.ImageTransparency = transparency or 0
	emoji.Text = if isImage then "" else (icon or "")
	emoji.TextTransparency = transparency or 0
end

-- A skewed glass button (tabs, category bars): Icons.UI.Bar / BarHover / BarRed drawn behind
-- a transparent TextButton. Call the returned setter with "normal", "hover" or "red".
function Kit.skewButton(props: { [string]: any }, parent: Instance?): (TextButton, (string) -> ())
	local Icons = require(game:GetService("ReplicatedStorage").Shared.Icons)
	local button = Kit.make("TextButton", {
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		FontFace = Theme.Fonts.Black,
		TextColor3 = Theme.Colors.Text,
		TextSize = 15,
		Text = "",
	})
	for key, value in props do
		(button :: any)[key] = value
	end
	-- The image is 512x132 with a 12 px glow margin; at this scale the margin is 6 px.
	local scale = button.Size.Y.Offset / 108
	local margin = math.floor(12 * scale + 0.5)
	local bar = Kit.make("ImageLabel", {
		Name = "Bar",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(-margin, -margin),
		Size = UDim2.new(1, margin * 2, 1, margin * 2),
		Image = Icons.UI.Bar,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = Rect.new(64, 40, 448, 92),
		SliceScale = scale,
		ZIndex = 0,
	}, button)
	-- Children draw over their parent, so the text goes in a label above the bar image.
	if button.Text ~= "" then
		local label = Kit.make("TextLabel", {
			Name = "Label",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			FontFace = button.FontFace,
			TextSize = button.TextSize,
			TextColor3 = button.TextColor3,
			Text = button.Text,
			ZIndex = 2,
		}, button)
		Kit.textStroke(label, 1.5, 0.4)
		button.Text = ""
	end
	local state = "normal"
	local hovering = false
	local function paint()
		bar.Image = if state == "red" then Icons.UI.BarRed elseif hovering or state == "hover" then Icons.UI.BarHover else Icons.UI.Bar
	end
	button.MouseEnter:Connect(function()
		hovering = true
		paint()
	end)
	button.MouseLeave:Connect(function()
		hovering = false
		paint()
	end)
	Kit.bounce(button)
	button.Parent = parent
	return button, function(newState: string)
		state = newState
		paint()
	end
end

-- Item slots ---------------------------------------------------------------------
-- A square slot for inventory and hotbar: icon (image or emoji), count, key number, rarity line.

export type Slot = {
	Root: TextButton,
	Set: (icon: string?, count: number?, rarity: Color3?) -> (),
	Select: (on: boolean) -> (),
	Mark: (color: Color3?) -> (), -- dashed-looking highlight (a place you can drop into)
}

function Kit.slot(size: number, parent: Instance?, number: string?, pocket: boolean?): Slot
	local root = Kit.make("TextButton", {
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = if pocket then Color3.fromRGB(26, 6, 30) else Theme.Colors.Slot,
		BackgroundTransparency = 0.2,
		AutoButtonColor = false,
		Text = "",
	}, parent)
	Kit.corner(root, 10)
	local stroke = Kit.stroke(root, if pocket then Theme.Colors.Pocket else Theme.Colors.Edge, 1.5, 0.7)
	Kit.glow(root, Theme.Colors.Red, 10)
	Kit.setGlow(root, nil, false)

	local wash = Kit.make("Frame", { -- soft rarity color from the bottom
		Name = "Wash",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0.45),
		BackgroundColor3 = Theme.Colors.Muted,
		BackgroundTransparency = 0,
		Visible = false,
	}, root)
	Kit.corner(wash, 10)
	Kit.make("UIGradient", {
		Rotation = -90,
		Transparency = NumberSequence.new(0.7, 1),
	}, wash)
	local line = Kit.make("Frame", {
		Name = "Rarity",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, 0),
		Size = UDim2.new(1, -24, 0, 3),
		BackgroundColor3 = Theme.Colors.Muted,
		Visible = false,
	}, root)
	Kit.corner(line, 2)

	local icon = Kit.label({
		Name = "Icon",
		TextXAlignment = Enum.TextXAlignment.Center,
		TextSize = math.floor(size * 0.46),
		Size = UDim2.fromScale(1, 1),
		Position = UDim2.fromOffset(0, -2),
		Text = "",
	}, root)
	local picture = Kit.make("ImageLabel", {
		Name = "Picture",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.48),
		Size = UDim2.fromScale(0.8, 0.8),
		ScaleType = Enum.ScaleType.Fit,
		Visible = false,
	}, root)
	local count = Kit.label({
		Name = "Count",
		FontFace = Theme.Fonts.BlackUpright,
		TextSize = math.max(12, math.floor(size * 0.17)),
		TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -6, 1, -5),
		Size = UDim2.new(1, -10, 0, 16),
		Text = "",
	}, root)
	Kit.textStroke(count, 1.5)
	local numberLabel = Kit.label({
		Name = "Number",
		FontFace = Theme.Fonts.Black,
		TextSize = math.max(12, math.floor(size * 0.17)),
		TextColor3 = Theme.Colors.Dim,
		Position = UDim2.fromOffset(7, 3),
		Size = UDim2.fromOffset(30, 18),
		Text = number or "",
	}, root)

	local scale = Kit.make("UIScale", {}, root)
	local selected = false

	return {
		Root = root,
		Set = function(iconText: string?, amount: number?, rarity: Color3?)
			local isImage = Kit.isImage(iconText)
			picture.Visible = isImage
			applySprite(picture,if isImage then iconText :: string else "")
			picture.ImageTransparency = 0
			icon.Text = if isImage then "" else (iconText or "")
			icon.TextTransparency = 0
			count.Text = if amount and amount > 1 then "×" .. amount else ""
			line.Visible = rarity ~= nil
			wash.Visible = rarity ~= nil
			if rarity then
				line.BackgroundColor3 = rarity
				wash.BackgroundColor3 = rarity
			end
		end,
		Select = function(on: boolean)
			if on == selected then
				return
			end
			selected = on
			stroke.Color = if on then Theme.Colors.RedLight elseif pocket then Theme.Colors.Pocket else Theme.Colors.Edge
			stroke.Thickness = if on then 2 else 1.5
			stroke.Transparency = if on then 0 else 0.7
			numberLabel.TextColor3 = if on then Theme.Colors.RedLight else Theme.Colors.Dim
			Kit.setGlow(root, Theme.Colors.Red, on)
			Kit.tween(scale, Theme.Tweens.Pop, { Scale = if on and root.Size.X.Offset<=size and root.Size.Y.Offset<=size then 1.06 else 1 })
		end,
		Mark = function(color: Color3?)
			if selected then
				return
			end
			stroke.Color = color or (if pocket then Theme.Colors.Pocket else Theme.Colors.Edge)
			stroke.Transparency = if color then 0 else 0.7
			stroke.Thickness = if color then 2 else 1.5
		end,
	}
end

-- Windows ----------------------------------------------------------------------
-- One window is open at a time. Every window has a dimmed backdrop, a dark glass body with a
-- neon edge, a header with the accent color fading out, an icon square, a big italic title and
-- a close button in the top-right corner. Escape on PC and B on a gamepad close it too.
-- A title like "🕶️  Black Market" puts the emoji in the icon square.

Kit.WindowHeader = 68 -- height of the title bar
Kit.WindowBodyTop = 84 -- where the body starts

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
	Header: Frame,
	IsOpen: () -> boolean,
	Open: () -> (),
	Close: () -> (),
	OnClose: (callback: () -> ()) -> (),
}

local currentWindow: Window? = nil

function Kit.window(title: string, accent: Color3, size: Vector2): Window
	local iconText, titleText = string.match(title, "^(%S+)%s%s+(.+)$")
	if not titleText or (string.byte(iconText or "a") < 128 and not Kit.isImage(iconText)) then
		iconText, titleText = nil, title
	end

	local backdrop = Kit.make("TextButton", {
		Name = titleText,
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
		BackgroundTransparency = 0.04,
		BorderSizePixel = 0,
		Active = true, -- clicks on the window don't reach the backdrop
	}, holder)
	Kit.corner(frame, Theme.Radius.Large)
	Kit.stroke(frame, Theme.Colors.Edge, 2, 0.25)
	Kit.gradient(frame, Theme.PanelShade, 90)
	Kit.glow(frame, Theme.Colors.Purple, Theme.Radius.Large, 0.8)
	local popScale = Kit.make("UIScale", { Scale = 0.9 }, frame)

	-- Header: the accent color fading out to the right, a glowing accent line under it.
	local header = Kit.make("Frame", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, Kit.WindowHeader),
		BackgroundColor3 = accent,
		BorderSizePixel = 0,
	}, frame)
	Kit.corner(header, Theme.Radius.Large)
	Kit.make("UIGradient", { Transparency = Theme.HeaderFade }, header)
	local line = Kit.make("Frame", {
		Name = "Line",
		Position = UDim2.new(0, 0, 1, -2),
		Size = UDim2.new(0.55, 0, 0, 3),
		BackgroundColor3 = accent,
		BorderSizePixel = 0,
	}, header)
	Kit.make("UIGradient", { Transparency = NumberSequence.new(0, 1) }, line)
	Kit.make("Frame", { -- thin divider under the header
		Position = UDim2.new(0, 0, 1, 0),
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundColor3 = Theme.Colors.Edge,
		BackgroundTransparency = 0.75,
		BorderSizePixel = 0,
	}, header)

	local titleX = 24
	if iconText then
		local icon = Kit.make("TextLabel", {
			Name = "Icon",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 20, 0.5, 0),
			Size = UDim2.fromOffset(44, 44),
			BackgroundColor3 = accent,
			Text = if Kit.isImage(iconText) then "" else iconText,
			TextSize = 24,
			FontFace = Theme.Fonts.Bold,
			TextColor3 = Theme.Colors.Text,
		}, header)
		Kit.corner(icon, 10)
		Kit.stroke(icon, Color3.new(1, 1, 1), 1.5, 0.45)
		Kit.shade(icon)
		Kit.glow(icon, accent, 10, 0.8)
		if Kit.isImage(iconText) then
			Kit.make("ImageLabel", {
				Name = "Image",
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(0.62, 0.62),
				Image = iconText,
			}, icon)
		end
		titleX = 78
	end

	Kit.title({
		Name = "Title",
		Text = titleText,
		TextSize = Theme.TextSize.Title,
		Position = UDim2.fromOffset(titleX, 0),
		Size = UDim2.new(1, -(titleX + 80), 1, 0),
	}, header)

	local close = Kit.make("TextButton", {
		Name = "Close",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.fromOffset(42, 42),
		BackgroundColor3 = Theme.Colors.PanelLight,
		BackgroundTransparency = 0.1,
		AutoButtonColor = false,
		FontFace = Theme.Fonts.BlackUpright,
		TextSize = 20,
		TextColor3 = Color3.new(1, 1, 1),
		Text = "X",
	}, header)
	Kit.corner(close, 10)
	local closeStroke = Kit.stroke(close, Color3.new(1, 1, 1), 1.5, 0.7)
	Kit.bounce(close)
	close.MouseEnter:Connect(function()
		Kit.tween(close, Theme.Tweens.Fast, { BackgroundColor3 = Theme.Colors.Red })
		closeStroke.Transparency = 0.3
	end)
	close.MouseLeave:Connect(function()
		Kit.tween(close, Theme.Tweens.Fast, { BackgroundColor3 = Theme.Colors.PanelLight })
		closeStroke.Transparency = 0.7
	end)

	local body = Kit.make("Frame", {
		Name = "Body",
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
		backdrop:SetAttribute("Open", false) -- controls return at once, not after the animation
		if currentWindow == window then
			currentWindow = nil
		end
		Kit.tween(backdrop, Theme.Tweens.Fast, { BackgroundTransparency = 1 })
		local tween = Kit.tween(popScale, Theme.Tweens.Fast, { Scale = 0.9 })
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
		backdrop:SetAttribute("Open", true)
		backdrop.Visible = true
		popScale.Scale = 0.9
		Kit.tween(backdrop, Theme.Tweens.Normal, { BackgroundTransparency = 0.35 })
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
		Header = header,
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

-- Closes the window that is open, whichever it is. Returns its title frame's name, or nil when nothing was open.
function Kit.closeWindow(): string?
	local window = currentWindow
	if window then
		window.Close()
		return (window.Root.Parent :: Instance).Name
	end
	return nil
end

UserInputService.InputBegan:Connect(function(input: InputObject)
	if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonB then
		if currentWindow then
			currentWindow.Close()
		end
	end
end)

return Kit