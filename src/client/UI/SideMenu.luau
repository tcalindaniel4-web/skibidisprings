--!strict
-- SideMenu: money and the menu buttons, in one column on the left edge, centered vertically.
-- This is the most common layout in today's top Roblox simulator and tycoon games, and it
-- stays clear of the joystick (bottom-left) and jump button (bottom-right) on phones.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Format = require(ReplicatedStorage.Shared.Format)
local Kit = require(script.Parent.Kit)
local Theme = require(script.Parent.Theme)
local Toasts = require(script.Parent.Toasts)

local SideMenu = {}

local player = Players.LocalPlayer

export type MenuItem = {
	Name: string,
	Icon: string,
	Color: Color3,
	Key: Enum.KeyCode?,
	OnClick: (() -> ())?, -- nil = not built yet ("în curând")
}

-- Money ----------------------------------------------------------------------------

local function buildMoney(column: Frame)
	local pill = Kit.panel({
		Name = "Money",
		Size = UDim2.fromOffset(200, 48),
		LayoutOrder = 0,
	}, column, 24)
	Kit.padding(pill, 0, 16)

	local amount = Kit.label({
		Text = "$0",
		FontFace = Theme.Fonts.Black,
		TextSize = 26,
		TextColor3 = Theme.Colors.Money,
		Size = UDim2.fromScale(1, 1),
	}, pill)

	-- "+$50.000" / "-$50.000" that floats up next to the pill when money changes.
	local function popDelta(delta: number)
		local text = Kit.label({
			Text = (if delta > 0 then "+" else "") .. Format.Money(delta),
			FontFace = Theme.Fonts.Black,
			TextSize = 20,
			TextColor3 = if delta > 0 then Theme.Colors.Money else Theme.Colors.Danger,
			Position = UDim2.new(1, 12, 0, 10),
			Size = UDim2.fromOffset(200, 26),
		}, pill)
		Kit.make("UIStroke", { Thickness = 1.5, Transparency = 0.4 }, text)
		Kit.tween(text, Theme.Tweens.Slow, { Position = UDim2.new(1, 12, 0, -24), TextTransparency = 1 })
		task.delay(Theme.Tweens.Slow.Time, function()
			text:Destroy()
		end)
	end

	-- The number counts up or down instead of jumping.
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
			end
		end
		last = money
	end
	player:GetAttributeChangedSignal("Money"):Connect(refresh)
	refresh()
end

-- Buttons --------------------------------------------------------------------------

local function buildButton(grid: Frame, item: MenuItem, order: number)
	local button = Kit.make("TextButton", {
		Name = item.Name,
		Size = UDim2.fromOffset(74, 74),
		BackgroundColor3 = item.Color,
		AutoButtonColor = false,
		Text = "",
		LayoutOrder = order,
	}, grid)
	Kit.corner(button, Theme.Radius.Medium)
	Kit.stroke(button, Color3.new(1, 1, 1), 2, 0.6)
	Kit.gradient(
		button,
		ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(170, 170, 170)),
		90
	)
	Kit.bounce(button)

	Kit.label({
		Text = item.Icon,
		TextSize = 30,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, 8),
		Size = UDim2.new(1, 0, 0, 36),
	}, button)
	local caption = Kit.label({
		Text = item.Name,
		FontFace = Theme.Fonts.Black,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = true,
		Position = UDim2.fromOffset(2, 46),
		Size = UDim2.new(1, -4, 0, 22),
	}, button)
	Kit.make("UIStroke", { Thickness = 1.2, Transparency = 0.35 }, caption)

	-- Keyboard shortcut shown in the corner, PC only.
	if item.Key and UserInputService.KeyboardEnabled then
		local hint = Kit.label({
			Text = item.Key.Name,
			FontFace = Theme.Fonts.Black,
			TextSize = 12,
			TextXAlignment = Enum.TextXAlignment.Center,
			BackgroundTransparency = 0.2,
			BackgroundColor3 = Theme.Colors.Panel,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, 4, 0, -4),
			Size = UDim2.fromOffset(20, 20),
		}, button)
		Kit.corner(hint, 6)
	end

	if not item.OnClick then
		-- Not built yet: a small lock and a message instead of a dead button.
		Kit.label({
			Text = "🔒",
			TextSize = 14,
			Position = UDim2.fromOffset(4, 2),
			Size = UDim2.fromOffset(18, 18),
		}, button)
	end

	local function activate()
		if item.OnClick then
			item.OnClick()
		else
			Toasts.Show(item.Name .. " vine într-un update viitor.", "warning")
		end
	end
	button.Activated:Connect(activate)

	if item.Key then
		UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
			if not processed and input.KeyCode == item.Key then
				activate()
			end
		end)
	end
end

function SideMenu.Mount(gui: ScreenGui, items: { MenuItem })
	local column = Kit.make("Frame", {
		Name = "SideMenu",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 12, 0.5, 0),
		Size = UDim2.fromOffset(200, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
	}, gui)
	Kit.list(column, 12)
	Kit.autoScale(column)

	buildMoney(column)

	-- Buttons in a 2-wide grid under the money.
	local grid = Kit.make("Frame", {
		Size = UDim2.fromOffset(160, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 1,
	}, column)
	Kit.make("UIGridLayout", {
		CellSize = UDim2.fromOffset(74, 74),
		CellPadding = UDim2.fromOffset(10, 10),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, grid)

	for index, item in items do
		buildButton(grid, item, index)
	end
end

return SideMenu
