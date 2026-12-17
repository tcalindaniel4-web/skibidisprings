--!strict
-- BlackMarket: the Black Market window.
--   Left: category tabs. Right: item cards. Each card's button shows what you can do:
--   🔒 needs a higher Settlement level, "Cercetează" (unlock once) or "Cumpără" (buy one more).
-- The server sends the state (what you unlocked and own, and whether you can trade here) and
-- re-checks every click, so this window only shows and asks.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local Kit = require(script.Parent.Kit)
local Theme = require(script.Parent.Theme)

local BlackMarket = {}

local player = Players.LocalPlayer

type State = {
	CanTrade: boolean,
	LaptopLevel: number,
	Unlocked: { [string]: boolean },
	Inventory: { [string]: number },
}

local window: Kit.Window
local request: RemoteEvent
local render: () -> ()

local state: State = { CanTrade = false, LaptopLevel = 4, Unlocked = {}, Inventory = {} }
local currentCategory = Config.BlackMarket.Categories[1].Id

-- Side-menu button (B): asks the server for the window, or closes it.
function BlackMarket.Toggle()
	if window.IsOpen() then
		window.Close()
	else
		request:FireServer()
	end
end

local function itemCard(grid: ScrollingFrame, item: any, order: number, act: (string, string) -> ())
	local level = (player:GetAttribute("SettlementLevel") :: number?) or 0
	local money = (player:GetAttribute("Money") :: number?) or 0
	local locked = level < item.Level
	local researched = state.Unlocked[item.Id] == true or item.Research == 0
	local owned = state.Inventory[item.Id] or 0

	local card = Kit.make("Frame", {
		Name = item.Id,
		BackgroundColor3 = Theme.Colors.PanelLight,
		BorderSizePixel = 0,
		LayoutOrder = order,
	}, grid)
	Kit.corner(card, Theme.Radius.Large)
	Kit.stroke(card, if researched and not locked then Theme.Colors.Danger else Color3.new(1, 1, 1), 2.5, if researched and not locked then 0.1 else 0.8)
	Kit.padding(card, 10, 12)

	Kit.label({
		Text = item.Icon,
		TextSize = 34,
		Size = UDim2.fromOffset(44, 40),
		TextTransparency = if locked then 0.5 else 0,
	}, card)
	-- Level badge, top-right.
	local badge = Kit.make("TextLabel", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 4),
		Size = UDim2.fromOffset(0, 22),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = if locked then Theme.Colors.Locked else Theme.Colors.Panel,
		FontFace = Theme.Fonts.Bold,
		TextSize = 12,
		TextColor3 = Theme.Colors.Text,
		Text = if item.Level > 0 then "Nv. " .. item.Level else "Start",
	}, card)
	Kit.corner(badge, 11)
	Kit.padding(badge, 0, 8)

	Kit.label({
		Text = item.Name,
		FontFace = Theme.Fonts.Black,
		TextSize = Theme.TextSize.Body,
		TextWrapped = true,
		Position = UDim2.fromOffset(0, 44),
		Size = UDim2.new(1, 0, 0, 22),
		TextTransparency = if locked then 0.4 else 0,
	}, card)
	Kit.label({
		Text = item.Text,
		FontFace = Theme.Fonts.Regular,
		TextSize = 13,
		TextColor3 = Theme.Colors.Muted,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Position = UDim2.fromOffset(0, 68),
		Size = UDim2.new(1, 0, 0, 30),
	}, card)
	Kit.label({
		Text = if owned > 0 then "Ai: " .. owned else "",
		TextSize = 13,
		TextColor3 = Theme.Colors.Money,
		Position = UDim2.fromOffset(0, 99),
		Size = UDim2.new(1, 0, 0, 16),
	}, card)

	local cost = if researched then item.Price else item.Research
	local button = Kit.button({ Text = "", Size = UDim2.new(1, 0, 0, 38), TextSize = 15 }, card)
	button.AnchorPoint = Vector2.new(0, 1)
	button.Position = UDim2.fromScale(0, 1)

	if locked then
		button.Text = "🔒 Settlement nv. " .. item.Level
		button.TextSize = 13
		Kit.setEnabled(button, false)
		return
	end

	local affordable = money >= cost
	button.Text = (if researched then "Cumpără " else "Cercetează ") .. Format.Money(cost)
	button.BackgroundColor3 = if researched then Theme.Colors.Danger else Theme.Colors.Purple
	-- Prices you can't afford show in red (Roblox shop convention).
	button.TextColor3 = if affordable then Theme.Colors.Text else Color3.fromRGB(255, 150, 160)
	Kit.setEnabled(button, state.CanTrade and affordable)
	button.Activated:Connect(function()
		if button.Active then
			Kit.setEnabled(button, false) -- one request per click; the server's answer re-renders
			act(if researched then "buy" else "research", item.Id)
		end
	end)
end

function BlackMarket.Mount()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local openEvent = remotes:WaitForChild("OpenBlackMarket") :: RemoteEvent
	local stateEvent = remotes:WaitForChild("BlackMarketState") :: RemoteEvent
	local actionEvent = remotes:WaitForChild("BlackMarketAction") :: RemoteEvent
	request = remotes:WaitForChild("RequestBlackMarket") :: RemoteEvent

	window = Kit.window("🕶️  Black Market", Theme.Colors.Danger, Vector2.new(900, 560))
	local body = window.Body

	-- Money, in the title bar left of the close button.
	local moneyLabel = Kit.label({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -46, 0, -64),
		Size = UDim2.fromOffset(220, 30),
		FontFace = Theme.Fonts.Black,
		TextSize = Theme.TextSize.Large,
		TextColor3 = Theme.Colors.Money,
		TextXAlignment = Enum.TextXAlignment.Right,
		ZIndex = 5,
	}, body)
	Kit.textStroke(moneyLabel, 2)

	-- Category tabs.
	local tabs = Kit.make("Frame", {
		Size = UDim2.new(0, 200, 1, 0),
		BackgroundTransparency = 1,
	}, body)
	Kit.list(tabs, 8)
	local tabButtons: { [string]: TextButton } = {}
	for index, category in Config.BlackMarket.Categories do
		local tab = Kit.button({
			Text = category.Icon .. "  " .. category.Name,
			Size = UDim2.new(1, 0, 0, 44),
			TextSize = 15,
			LayoutOrder = index,
		}, tabs)
		tab.TextXAlignment = Enum.TextXAlignment.Left
		Kit.padding(tab, 0, 14)
		tabButtons[category.Id] = tab
		tab.Activated:Connect(function()
			currentCategory = category.Id
			render()
		end)
	end

	-- Where you can trade from (only shown when you can't trade here).
	local notice = Kit.label({
		Position = UDim2.fromOffset(216, 0),
		Size = UDim2.new(1, -216, 0, 26),
		TextSize = 14,
		TextColor3 = Theme.Colors.Sunset,
		TextWrapped = true,
	}, body)

	local grid = Kit.make("ScrollingFrame", {
		Position = UDim2.fromOffset(216, 32),
		Size = UDim2.new(1, -216, 1, -32),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = Theme.Colors.Muted,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, body)
	Kit.make("UIGridLayout", {
		CellSize = UDim2.fromOffset(196, 176),
		CellPadding = UDim2.fromOffset(12, 12),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, grid)

	local function act(action: string, id: string)
		actionEvent:FireServer(action, id)
	end

	render = function()
		moneyLabel.Text = Format.Money((player:GetAttribute("Money") :: number?) or 0)

		for id, tab in tabButtons do
			local selected = id == currentCategory
			tab.BackgroundColor3 = if selected then Theme.Colors.Danger else Theme.Colors.PanelLighter
		end

		notice.Visible = not state.CanTrade
		notice.Text = "📍 Ca să cumperi, mergi la remorca Black Market din Triple T Motel"
			.. " (de la Settlement nivel "
			.. state.LaptopLevel
			.. " și de pe laptopul din bază)."

		for _, child in grid:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		local order = 0
		for _, item in Config.BlackMarket.Items do
			if item.Category == currentCategory then
				order += 1
				itemCard(grid, item, order, act)
			end
		end
	end

	openEvent.OnClientEvent:Connect(function(newState: State)
		state = newState
		render()
		window.Open()
	end)
	stateEvent.OnClientEvent:Connect(function(newState: State)
		state = newState
		if window.IsOpen() then
			render()
		end
	end)
	for _, attribute in { "Money", "SettlementLevel" } do
		player:GetAttributeChangedSignal(attribute):Connect(function()
			if window.IsOpen() then
				render()
			end
		end)
	end
end

return BlackMarket
