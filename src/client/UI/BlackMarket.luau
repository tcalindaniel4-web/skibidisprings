--!strict
-- BlackMarket: the Black Market window ("Neon Heist" style).
--   Left: categories as skewed glass bars (the chosen one in red) and today's offer (the pocket
--   patch). Right: item cards with the item's picture on a glow of its rarity color, a rarity tag,
--   "✓ Deținut" when you have it, and one button: 🔒 Settlement level / Cercetează / Cumpără /
--   Echipat. The server sends the state (what you unlocked and own, whether you can trade here)
--   and re-checks every click, so this window only shows and asks.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local Icons = require(ReplicatedStorage.Shared.Icons)
local InventoryState = require(script.Parent.InventoryState)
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

local WINDOW = Vector2.new(1180, 640)
local OFFER_ID = "PocketPatch"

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

local function iconOf(item: any): string
	return Icons.Item(item.Id) or item.Icon
end

local function kindName(item: any): string
	local info = Config.ItemSlots[item.Id]
	local slot = info and info.Slot
	if slot == "Weapon" then
		return "Armă"
	elseif slot == "Armor" then
		return "Armură"
	elseif slot == "Mask" then
		return "Mască"
	elseif slot == "Backpack" then
		return "Ghiozdan"
	elseif slot == "Upgrade" then
		return "Patch"
	elseif item.Category == "Weapons" then
		return "Muniție"
	elseif item.Category == "Armor" then
		return "Medical"
	elseif item.Category == "Tools" then
		return "Unealtă"
	end
	for _, category in Config.BlackMarket.Categories do
		if category.Id == item.Category then
			return category.Name
		end
	end
	return ""
end

local function isEquipped(id: string): boolean
	local loadout = InventoryState.Current.Loadout :: any
	for _, slot in { "Weapon1", "Weapon2", "Armor", "Mask", "Backpack" } do
		if loadout[slot] == id then
			return true
		end
	end
	return false
end

-- A dark pill tag with colored text (rarity, "✓ Deținut").
local function tag(parent: Instance, text: string, color: Color3, right: boolean?): TextLabel
	local label = Kit.make("TextLabel", {
		AnchorPoint = if right then Vector2.new(1, 0) else Vector2.new(0, 0),
		Position = if right then UDim2.new(1, -10, 0, 10) else UDim2.fromOffset(10, 10),
		Size = UDim2.fromOffset(0, 22),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Theme.Colors.Slot,
		BackgroundTransparency = 0.15,
		FontFace = Theme.Fonts.Black,
		TextSize = 11,
		TextColor3 = color,
		Text = Kit.upper(text),
		ZIndex = 3,
	}, parent)
	Kit.corner(label, 6)
	Kit.stroke(label, color, 1, 0.6)
	Kit.padding(label, 0, 8)
	return label
end

local function itemCard(grid: ScrollingFrame, item: any, order: number, act: (string, string) -> ())
	local level = (player:GetAttribute("SettlementLevel") :: number?) or 0
	local money = (player:GetAttribute("Money") :: number?) or 0
	local locked = level < item.Level
	local researched = state.Unlocked[item.Id] == true or item.Research == 0
	local owned = state.Inventory[item.Id] or 0
	local maxed = item.MaxOwned ~= nil and owned >= item.MaxOwned
	local equipped = owned > 0 and isEquipped(item.Id)
	local rarityName = Config.Rarity(item.Level)
	local rarity = Theme.Rarity[rarityName]

	local card = Kit.panel({
		Name = item.Id,
		BackgroundColor3 = Theme.Colors.PanelLight,
		BackgroundTransparency = 0.35,
		LayoutOrder = order,
	}, grid, 16)
	local stroke = card:FindFirstChildOfClass("UIStroke")
	if stroke and owned > 0 then
		stroke.Color = Theme.Colors.Money
		stroke.Transparency = 0.25
	end

	-- Art: the picture on a soft glow of the rarity color.
	local art = Kit.make("Frame", {
		Position = UDim2.fromOffset(12, 12),
		Size = UDim2.new(1, -24, 0, 128),
		BackgroundColor3 = Theme.Colors.Slot,
		BackgroundTransparency = 0.1,
		ClipsDescendants = true,
	}, card)
	Kit.corner(art, 12)
	Kit.stroke(art, Theme.Colors.Edge, 1, 0.7)
	Kit.make("ImageLabel", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.55),
		Size = UDim2.fromOffset(260, 260),
		Image = Icons.UI.Glow,
		ImageColor3 = rarity,
		ImageTransparency = if locked then 0.8 else 0.55,
	}, art)
	Kit.icon({
		Icon = iconOf(item),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromOffset(104, 104),
		TextSize = 56,
	}, art)
	if locked then
		local picture = art:FindFirstChildWhichIsA("Frame", false)
		if picture then
			Kit.setIcon(picture, iconOf(item), 0.65)
		end
		local lockCircle = Kit.make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.52),
			Size = UDim2.fromOffset(52, 52),
			BackgroundColor3 = Theme.Colors.Ink,
			BackgroundTransparency = 0.1,
			ZIndex = 2,
		}, art)
		Kit.make("UICorner", { CornerRadius = UDim.new(1, 0) }, lockCircle)
		Kit.stroke(lockCircle, Theme.Colors.Edge, 1.2, 0.5)
		Kit.icon({
			Icon = Icons.UI.Lock,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(24, 24),
			ZIndex = 2,
		}, lockCircle)
	end
	tag(art, rarityName, rarity)
	if owned > 0 then
		tag(art, if owned > 1 then "✓ Deținut ×" .. owned else "✓ Deținut", Theme.Colors.Money, true)
	end

	Kit.title({
		Text = item.Name,
		TextSize = 18,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(14, 150),
		Size = UDim2.new(1, -28, 0, 22),
		TextTransparency = if locked then 0.3 else 0,
	}, card)
	Kit.label({
		Text = kindName(item) .. " · " .. item.Text,
		FontFace = Theme.Fonts.Bold,
		TextSize = 13,
		TextColor3 = Theme.Colors.Muted,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(14, 174),
		Size = UDim2.new(1, -28, 0, 18),
	}, card)

	local cost = if researched then item.Price else item.Research
	local style = if locked or equipped or maxed then "dark" elseif researched then "primary" else "color"
	local button = Kit.button({
		Text = "",
		Style = style,
		Color = Theme.Colors.Purple,
		Size = UDim2.new(1, -24, 0, 42),
		TextSize = 16,
	}, card)
	button.AnchorPoint = Vector2.new(0.5, 1)
	button.Position = UDim2.new(0.5, 0, 1, -12)

	if locked then
		button.Text = "SETTLEMENT NV. " .. item.Level
		button.TextColor3 = Theme.Colors.Muted
		Kit.make("UIPadding", { PaddingLeft = UDim.new(0, 24) }, button)
		Kit.icon({
			Icon = Icons.UI.Lock,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0.5, -100, 0.5, 0),
			Size = UDim2.fromOffset(16, 16),
		}, button)
		button.Active = false
		return
	end
	if equipped then
		button.Text = "ECHIPAT"
		button.Active = false
		return
	end
	if maxed then
		button.Text = "✓ CUMPĂRAT"
		button.TextColor3 = Theme.Colors.Money
		button.Active = false
		return
	end

	local affordable = money >= cost
	button.Text = (if researched then "CUMPĂRĂ · " else "CERCETEAZĂ · ") .. Format.Money(cost)
	-- Prices you can't afford show in light red (Roblox shop convention).
	button.TextColor3 = if affordable then Theme.Colors.Text else Color3.fromRGB(255, 170, 180)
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

	window = Kit.window(Icons.UI.Cart .. "  Black Market", Theme.Colors.Red, WINDOW)
	local body = window.Body
	local header = window.Header

	local title = header:FindFirstChild("Title") :: TextLabel
	title.Size = UDim2.fromOffset(420, 34)
	title.Position = UDim2.fromOffset(78, 8)
	local subtitle = Kit.label({
		TextSize = 13,
		TextColor3 = Theme.Colors.Muted,
		RichText = true,
		Position = UDim2.fromOffset(80, 40),
		Size = UDim2.fromOffset(760, 16),
	}, header)

	-- Money pill, left of the close button.
	local moneyPill = Kit.make("Frame", {
		Name = "Money",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -72, 0.5, 0),
		Size = UDim2.fromOffset(0, 40),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Theme.Colors.Slot,
		BackgroundTransparency = 0.1,
	}, header)
	Kit.make("UICorner", { CornerRadius = UDim.new(1, 0) }, moneyPill)
	Kit.stroke(moneyPill, Theme.Colors.Edge, 1.2, 0.6)
	Kit.make("UIPadding", { PaddingLeft = UDim.new(0, 5), PaddingRight = UDim.new(0, 14) }, moneyPill)
	Kit.list(moneyPill, 8, true)
	local coin = Kit.make("TextLabel", {
		Size = UDim2.fromOffset(30, 30),
		BackgroundColor3 = Theme.Colors.Money,
		FontFace = Theme.Fonts.BlackUpright,
		TextSize = 18,
		TextColor3 = Theme.Colors.Ink,
		Text = "$",
		LayoutOrder = 1,
	}, moneyPill)
	Kit.make("UICorner", { CornerRadius = UDim.new(1, 0) }, coin)
	local moneyLabel = Kit.label({
		FontFace = Theme.Fonts.BlackUpright,
		TextSize = 20,
		Size = UDim2.fromOffset(0, 40),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 2,
	}, moneyPill)

	local function act(action: string, id: string)
		actionEvent:FireServer(action, id)
	end

	-- Categories: skewed bars (scrolls when there are more than fit).
	local tabs = Kit.make("ScrollingFrame", {
		Name = "Categories",
		Position = UDim2.fromOffset(-4, 0),
		Size = UDim2.fromOffset(292, 352),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = Theme.Colors.Edge,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, body)
	Kit.make("UIPadding", {
		PaddingTop = UDim.new(0, 6),
		PaddingLeft = UDim.new(0, 8),
		PaddingBottom = UDim.new(0, 6),
	}, tabs)
	Kit.list(tabs, 12)
	local tabStates: { [string]: (string) -> () } = {}
	for index, category in Config.BlackMarket.Categories do
		local button, setState = Kit.skewButton({
			Name = category.Id,
			Size = UDim2.fromOffset(268, 54),
			LayoutOrder = index,
		}, tabs)
		local icon = if category.IconItem then Icons.Item(category.IconItem) else nil
		Kit.icon({
			Icon = icon or category.Icon,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 24, 0.5, 0),
			Size = UDim2.fromOffset(34, 34),
			TextSize = 22,
		}, button)
		Kit.title({
			Text = category.Name,
			TextSize = 19,
			Position = UDim2.fromOffset(72, 0),
			Size = UDim2.new(1, -90, 1, 0),
		}, button)
		button.Activated:Connect(function()
			currentCategory = category.Id
			render()
		end)
		tabStates[category.Id] = setState
	end

	-- Today's offer: the pocket patch, on dark fabric with pink stitching.
	local offerItem = Config.BlackMarketById[OFFER_ID]
	local offer = Kit.make("Frame", {
		Name = "Offer",
		Position = UDim2.fromOffset(4, 366),
		Size = UDim2.fromOffset(272, 162),
		BackgroundColor3 = Color3.fromRGB(46, 12, 52),
		BackgroundTransparency = 0.1,
	}, body)
	Kit.corner(offer, 14)
	Kit.stroke(offer, Color3.fromRGB(110, 40, 120), 2, 0.2)
	Kit.glow(offer, Theme.Colors.Pocket, 14, 0.5)
	local offerStitch = Kit.make("Frame", {
		Position = UDim2.fromOffset(5, 5),
		Size = UDim2.new(1, -10, 1, -10),
		BackgroundTransparency = 1,
	}, offer)
	Kit.corner(offerStitch, 10)
	Kit.stroke(offerStitch, Theme.Colors.Pocket, 1.3, 0.3)
	Kit.title({
		Text = "Ofertă de azi",
		TextSize = 12,
		TextColor3 = Theme.Colors.Pocket,
		Position = UDim2.fromOffset(18, 16),
		Size = UDim2.fromOffset(200, 14),
	}, offer)
	Kit.title({
		Text = offerItem.Name,
		TextSize = 21,
		Position = UDim2.fromOffset(18, 34),
		Size = UDim2.fromOffset(180, 26),
	}, offer)
	Kit.label({
		Text = "+" .. Config.Inventory.PocketBonus .. " locuri în buzunar",
		TextSize = 13,
		TextColor3 = Theme.Colors.Muted,
		Position = UDim2.fromOffset(18, 62),
		Size = UDim2.fromOffset(180, 16),
	}, offer)
	Kit.icon({
		Icon = Icons.Item(OFFER_ID),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 14),
		Size = UDim2.fromOffset(60, 60),
	}, offer)
	local offerButton = Kit.button({
		Text = "",
		Style = "primary",
		Size = UDim2.new(1, -36, 0, 44),
		TextSize = 16,
	}, offer)
	offerButton.AnchorPoint = Vector2.new(0.5, 1)
	offerButton.Position = UDim2.new(0.5, 0, 1, -16)
	offerButton.Activated:Connect(function()
		if offerButton.Active then
			Kit.setEnabled(offerButton, false)
			act("buy", OFFER_ID)
		end
	end)

	local grid = Kit.make("ScrollingFrame", {
		Name = "Grid",
		Position = UDim2.fromOffset(296, 0),
		Size = UDim2.new(1, -290, 1, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = Theme.Colors.Edge,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, body)
	Kit.make("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingLeft = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4) }, grid)
	Kit.make("UIGridLayout", {
		CellSize = UDim2.fromOffset(266, 258),
		CellPadding = UDim2.fromOffset(14, 14),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, grid)

	render = function()
		local money = (player:GetAttribute("Money") :: number?) or 0
		local level = (player:GetAttribute("SettlementLevel") :: number?) or 0
		moneyLabel.Text = string.sub(Format.Money(money), 2)

		subtitle.Text = if state.CanTrade
			then "Marfă proaspătă · plătești <font color=\"#FFC83D\">cash</font>, fără întrebări"
			else "📍 Cumperi doar la <font color=\"#FFC83D\">remorca din Triple T Motel</font> (sau de pe laptopul din bază, de la Settlement nv. "
				.. state.LaptopLevel
				.. ")"

		for id, setState in tabStates do
			setState(if id == currentCategory then "red" else "normal")
		end

		-- Offer button.
		local owned = state.Inventory[OFFER_ID] or 0
		if offerItem.MaxOwned and owned >= offerItem.MaxOwned then
			offerButton.Text = "✓ CUMPĂRAT"
			Kit.setEnabled(offerButton, false)
		elseif level < offerItem.Level then
			offerButton.Text = "🔒 SETTLEMENT NV. " .. offerItem.Level
			Kit.setEnabled(offerButton, false)
		else
			offerButton.Text = "CUMPĂRĂ · " .. Format.Money(offerItem.Price)
			Kit.setEnabled(offerButton, state.CanTrade and money >= offerItem.Price)
		end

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
	InventoryState.Changed:Connect(function()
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
