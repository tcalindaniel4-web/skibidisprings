--!strict
-- Toasts: short messages from the server, stacked at the top-center of the screen.
-- They live in their own ScreenGui above the windows, so they are never hidden by an open
-- window. Each kind has its own color and icon so the player can tell good from bad at a glance.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = require(script.Parent.Kit)
local Theme = require(script.Parent.Theme)

local Toasts = {}

local KINDS = {
	info = { Color = Theme.Colors.Info, Icon = "💬" },
	success = { Color = Theme.Colors.Success, Icon = "✅" },
	error = { Color = Theme.Colors.Danger, Icon = "⛔" },
	money = { Color = Theme.Colors.Money, Icon = "💵" },
	warning = { Color = Theme.Colors.Sunset, Icon = "⚠️" },
}

local MAX_VISIBLE = 3
local LIFETIME = 3.5
local WIDTH = 440

local stack: Frame
local order = 0

local function nextOrder(): number
	order += 1
	return order
end

local function dismiss(card: CanvasGroup)
	if not card.Parent or card:GetAttribute("Leaving") then
		return
	end
	card:SetAttribute("Leaving", true)
	local scale = card:FindFirstChildOfClass("UIScale")
	if scale then
		Kit.tween(scale, Theme.Tweens.Fast, { Scale = 0.85 })
	end
	Kit.tween(card, Theme.Tweens.Fast, { GroupTransparency = 1 })
	task.delay(Theme.Tweens.Fast.Time, function()
		card:Destroy()
	end)
end

-- Shows a message. kind is one of: info, success, error, money, warning.
function Toasts.Show(text: string, kind: string?)
	local style = KINDS[kind or "info"] or KINDS.info

	local cards = {}
	for _, child in stack:GetChildren() do
		if child:IsA("CanvasGroup") and not child:GetAttribute("Leaving") then
			table.insert(cards, child)
		end
	end
	table.sort(cards, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)
	while #cards >= MAX_VISIBLE do
		dismiss(table.remove(cards, 1) :: any)
	end

	-- The CanvasGroup fades everything together; the visible pill is the frame inside it,
	-- with a margin so its white outline is not clipped.
	local card = Kit.make("CanvasGroup", {
		Size = UDim2.fromOffset(WIDTH, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		LayoutOrder = nextOrder(),
	}, stack)
	local scale = Kit.make("UIScale", { Scale = 0.8 }, card)
	Kit.padding(card, 4)

	local pill = Kit.panel({
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	}, card, 22)
	local stroke = pill:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = style.Color
		stroke.Transparency = 0
	end
	Kit.make("UIPadding", {
		PaddingLeft = UDim.new(0, 8),
		PaddingRight = UDim.new(0, 16),
		PaddingTop = UDim.new(0, 7),
		PaddingBottom = UDim.new(0, 7),
	}, pill)
	Kit.list(pill, 10, true)

	Kit.iconBadge({
		Text = style.Icon,
		TextSize = 17,
		BackgroundColor3 = style.Color,
		Size = UDim2.fromOffset(32, 32),
		LayoutOrder = 1,
	}, pill)
	Kit.label({
		Text = text,
		TextWrapped = true,
		TextSize = 17,
		Size = UDim2.new(1, -44, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 2,
	}, pill)

	Kit.tween(card, Theme.Tweens.Normal, { GroupTransparency = 0 })
	Kit.tween(scale, Theme.Tweens.Pop, { Scale = 1 })
	task.delay(LIFETIME, dismiss, card)
end

function Toasts.Mount(_hud: ScreenGui?)
	local gui = Kit.make("ScreenGui", {
		Name = "SkibidiToasts",
		ResetOnSpawn = false,
		IgnoreGuiInset = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		DisplayOrder = 20, -- above the windows (10)
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, Players.LocalPlayer:WaitForChild("PlayerGui"))

	stack = Kit.make("Frame", {
		Name = "Toasts",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 74),
		Size = UDim2.fromOffset(WIDTH, 300),
		BackgroundTransparency = 1,
	}, gui)
	Kit.list(stack, 4, false, Enum.HorizontalAlignment.Center)
	Kit.autoScale(stack)

	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local notify = remotes:WaitForChild("Notify") :: RemoteEvent
	notify.OnClientEvent:Connect(function(text: string, kind: string?)
		Toasts.Show(text, kind)
	end)
end

return Toasts
