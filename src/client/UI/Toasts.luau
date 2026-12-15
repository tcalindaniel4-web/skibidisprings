--!strict
-- Toasts: short messages from the server, stacked at the top-center of the screen.
-- Each kind has its own color and icon so the player can tell good from bad at a glance.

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

local stack: Frame
local order = 0

local function nextOrder(): number
	order += 1
	return order
end

local function dismiss(card: Frame)
	if not card.Parent then
		return
	end
	local scale = card:FindFirstChildOfClass("UIScale")
	if scale then
		Kit.tween(scale, Theme.Tweens.Fast, { Scale = 0.8 })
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
		if child:IsA("CanvasGroup") then
			table.insert(cards, child)
		end
	end
	table.sort(cards, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)
	while #cards >= MAX_VISIBLE do
		dismiss(table.remove(cards, 1) :: any)
	end

	local card = Kit.make("CanvasGroup", {
		Size = UDim2.fromOffset(460, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Theme.Colors.Panel,
		BackgroundTransparency = Theme.PanelTransparency,
		GroupTransparency = 1,
		LayoutOrder = nextOrder(),
	}, stack)
	Kit.corner(card, Theme.Radius.Medium)
	Kit.stroke(card, style.Color, 1.5, 0.4)
	local scale = Kit.make("UIScale", { Scale = 0.85 }, card)

	-- Colored bar on the left edge.
	Kit.make("Frame", {
		Size = UDim2.new(0, 5, 1, 0),
		BackgroundColor3 = style.Color,
		BorderSizePixel = 0,
	}, card)

	local row = Kit.make("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
	}, card)
	Kit.make("UIPadding", {
		PaddingLeft = UDim.new(0, 16),
		PaddingRight = UDim.new(0, 14),
		PaddingTop = UDim.new(0, 10),
		PaddingBottom = UDim.new(0, 10),
	}, row)
	Kit.list(row, 10, true)

	Kit.label({
		Text = style.Icon,
		TextSize = 22,
		Size = UDim2.fromOffset(26, 26),
		TextXAlignment = Enum.TextXAlignment.Center,
		LayoutOrder = 1,
	}, row)
	Kit.label({
		Text = text,
		TextWrapped = true,
		Size = UDim2.new(1, -36, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 2,
	}, row)

	Kit.tween(card, Theme.Tweens.Normal, { GroupTransparency = 0 })
	Kit.tween(scale, Theme.Tweens.Pop, { Scale = 1 })
	task.delay(LIFETIME, dismiss, card)
end

function Toasts.Mount(gui: ScreenGui)
	stack = Kit.make("Frame", {
		Name = "Toasts",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 70),
		Size = UDim2.fromOffset(460, 300),
		BackgroundTransparency = 1,
	}, gui)
	Kit.list(stack, 8, false, Enum.HorizontalAlignment.Center)
	Kit.autoScale(stack)

	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local notify = remotes:WaitForChild("Notify") :: RemoteEvent
	notify.OnClientEvent:Connect(function(text: string, kind: string?)
		Toasts.Show(text, kind)
	end)
end

return Toasts
