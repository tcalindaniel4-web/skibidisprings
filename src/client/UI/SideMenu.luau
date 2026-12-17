--!strict
-- SideMenu: money and the menu buttons, in one column on the left edge, centered vertically.
-- This is the most common layout in today's top Roblox simulator and tycoon games, and it
-- stays clear of the joystick (bottom-left) and jump button (bottom-right) on phones.
-- Shortcuts come from the Input Action System (ReplicatedStorage.Inputs.MenuContext): each
-- item names its InputAction, and the key chip shows that action's binding for the device the
-- player is using (hidden on touch).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Format = require(ReplicatedStorage.Shared.Format)
local Kit = require(script.Parent.Kit)
local Theme = require(script.Parent.Theme)
local Toasts = require(script.Parent.Toasts)

local SideMenu = {}

local player = Players.LocalPlayer

local BUTTON = 76
local GAP = 10
local COLUMN_WIDTH = BUTTON * 2 + GAP

export type MenuItem = {
	Name: string,
	Icon: string,
	Color: Color3,
	Action: string?, -- name of an InputAction in ReplicatedStorage.Inputs.MenuContext
	OnClick: (() -> ())?, -- nil = not built yet ("în curând")
}

local menuContext: Instance? = nil
do
	local inputs = ReplicatedStorage:WaitForChild("Inputs", 5)
	menuContext = inputs and inputs:WaitForChild("MenuContext", 5)
end

-- Money ----------------------------------------------------------------------------

local function buildMoney(column: Frame)
	local pill = Kit.panel({
		Name = "Money",
		Size = UDim2.fromOffset(COLUMN_WIDTH, 50),
		LayoutOrder = 0,
	}, column, 25)

	Kit.iconBadge({
		Text = "$",
		BackgroundColor3 = Theme.Colors.Money,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 7, 0.5, 0),
		Size = UDim2.fromOffset(36, 36),
		TextSize = 22,
	}, pill)

	local amount = Kit.label({
		Text = "$0",
		FontFace = Theme.Fonts.Black,
		TextSize = 24,
		TextColor3 = Theme.Colors.Money,
		TextScaled = false,
		Position = UDim2.fromOffset(50, 0),
		Size = UDim2.new(1, -58, 1, 0),
	}, pill)
	Kit.textStroke(amount, 2)

	-- "+$50.000" / "-$50.000" that floats up next to the pill when money changes.
	local function popDelta(delta: number)
		local text = Kit.label({
			Text = (if delta > 0 then "+" else "") .. Format.Money(delta),
			FontFace = Theme.Fonts.Black,
			TextSize = 22,
			TextColor3 = if delta > 0 then Theme.Colors.Money else Theme.Colors.Danger,
			Position = UDim2.new(1, 12, 0, 12),
			Size = UDim2.fromOffset(200, 26),
		}, pill)
		Kit.textStroke(text, 2)
		local scale = Kit.make("UIScale", { Scale = 0.6 }, text)
		Kit.tween(scale, Theme.Tweens.Pop, { Scale = 1 })
		Kit.tween(text, Theme.Tweens.Slow, { Position = UDim2.new(1, 12, 0, -26) })
		task.delay(0.5, function()
			Kit.tween(text, Theme.Tweens.Normal, { TextTransparency = 1 })
			local stroke = text:FindFirstChildOfClass("UIStroke")
			if stroke then
				Kit.tween(stroke, Theme.Tweens.Normal, { Transparency = 1 })
			end
		end)
		task.delay(1, function()
			text:Destroy()
		end)
	end

	-- The number counts up or down instead of jumping, and the pill gives a little pop.
	local pillScale = Kit.make("UIScale", {}, pill)
	local shown = Kit.make("NumberValue", { Value = 0 })
	shown.Changed:Connect(function(value: number)
		amount.Text = Format.Money(value)
	end)

	local last: number? = nil
	local function refresh()
		local money = (player:GetAttribute("Money") :: number?) or 0
		if last == nil then
			shown.Value = money
		else
			local delta = money - last
			if delta ~= 0 then
				popDelta(delta)
				Kit.tween(shown, Theme.Tweens.Count, { Value = money })
				pillScale.Scale = 1.08
				Kit.tween(pillScale, Theme.Tweens.Pop, { Scale = 1 })
			end
		end
		last = money
	end
	player:GetAttributeChangedSignal("Money"):Connect(refresh)
	refresh()
end

-- Buttons --------------------------------------------------------------------------

-- The little key chip in the button's corner: "G" on keyboard, the D-pad icon on gamepad,
-- nothing on touch (the button itself is the control there).
local function keyChip(button: TextButton, action: InputAction)
	local chip = Kit.make("Frame", {
		Name = "KeyChip",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 7, 0, -7),
		Size = UDim2.fromOffset(24, 24),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ZIndex = 3,
	}, button)
	Kit.corner(chip, 7)
	Kit.stroke(chip, Theme.Colors.Ink, 2, 0)
	local text = Kit.label({
		FontFace = Theme.Fonts.Black,
		TextSize = 15,
		TextColor3 = Theme.Colors.Ink,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 3,
	}, chip)
	local image = Kit.make("ImageLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 3,
	}, chip)

	local function refresh()
		local binding = action.PreferredBinding
		local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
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
		else
			image.Visible = false
			text.Text = UserInputService:GetStringForKeyCode(binding.KeyCode)
			if text.Text == "" then
				text.Text = binding.KeyCode.Name
			end
			chip.BackgroundTransparency = 0
		end
	end
	action:GetPropertyChangedSignal("PreferredBinding"):Connect(refresh)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refresh)
	refresh()
end

local function buildButton(grid: Frame, item: MenuItem, order: number)
	local button = Kit.make("TextButton", {
		Name = item.Name,
		Size = UDim2.fromOffset(BUTTON, BUTTON),
		BackgroundColor3 = item.Color,
		AutoButtonColor = false,
		Text = "",
		LayoutOrder = order,
	}, grid)
	Kit.corner(button, 16)
	Kit.stroke(button, Theme.Colors.Outline, Theme.Stroke.Button, 0)
	Kit.shade(button)
	Kit.bounce(button)

	Kit.label({
		Text = item.Icon,
		TextSize = 32,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, 6),
		Size = UDim2.new(1, 0, 0, 38),
	}, button)
	local caption = Kit.label({
		Text = item.Name,
		FontFace = Theme.Fonts.Black,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextScaled = true,
		Position = UDim2.fromOffset(4, 44),
		Size = UDim2.new(1, -8, 0, 17),
	}, button)
	Kit.make("UITextSizeConstraint", { MaxTextSize = 13, MinTextSize = 6 }, caption)
	Kit.textStroke(caption, 1.4)

	local action = if item.Action and menuContext then menuContext:FindFirstChild(item.Action) else nil
	if action and action:IsA("InputAction") then
		keyChip(button, action)
	end

	if not item.OnClick then
		-- Not built yet: a lock badge and a message instead of a dead button.
		local lock = Kit.iconBadge({
			Text = "🔒",
			TextSize = 12,
			BackgroundColor3 = Theme.Colors.Ink,
			Size = UDim2.fromOffset(24, 24),
			AnchorPoint = if action then Vector2.new(0, 0) else Vector2.new(1, 0),
			Position = if action then UDim2.fromOffset(-7, -7) else UDim2.new(1, 7, 0, -7),
			ZIndex = 3,
		}, button)
		lock.Name = "Lock"
	end

	local function activate()
		if item.OnClick then
			item.OnClick()
		else
			Toasts.Show(item.Name .. " vine într-un update viitor.", "warning")
		end
	end
	button.Activated:Connect(activate)

	if action and action:IsA("InputAction") then
		action.Pressed:Connect(function()
			if UserInputService:GetFocusedTextBox() then
				return -- typing in chat
			end
			activate()
		end)
	end
end

function SideMenu.Mount(gui: ScreenGui, items: { MenuItem })
	local column = Kit.make("Frame", {
		Name = "SideMenu",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 14, 0.5, 0),
		Size = UDim2.fromOffset(COLUMN_WIDTH, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
	}, gui)
	Kit.list(column, 14)
	Kit.autoScale(column, 0.72) -- touch targets stay ~55 px on small phones

	buildMoney(column)

	-- Buttons in a 2-wide grid under the money.
	local grid = Kit.make("Frame", {
		Size = UDim2.fromOffset(COLUMN_WIDTH, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 1,
	}, column)
	Kit.make("UIGridLayout", {
		CellSize = UDim2.fromOffset(BUTTON, BUTTON),
		CellPadding = UDim2.fromOffset(GAP, GAP + 4),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, grid)

	for index, item in items do
		buildButton(grid, item, index)
	end
end

return SideMenu
