--!strict
-- BlackMarket: research, buy and upgrade items.
--   Left: categories. Middle: search, filters and item cards. Right: details of the chosen item
--   with its numbers against what you wear now, what is missing and the exact price.
-- The window can be opened anywhere; the server trades only at the trailer or your laptop.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Format = require(Shared.Format)
local Icons = require(Shared.Icons)
local Registry = require(Shared.Items.Registry)
local Bag = require(Shared.Items.Bag)
local Guns = require(Shared.Items.Guns)
local Kit = require(script.Parent.Kit)
local Theme = require(script.Parent.Theme)

local BlackMarket = {}

local player = Players.LocalPlayer
local settings = Config.BlackMarket

local state: any = { CanTrade = false, Unlocked = {}, Inventory = {}, Loadout = { Quick = {}, Pocket = {} }, Stash = {}, Vehicles = {} }
local window: Kit.Window
local actionEvent: RemoteEvent
local requestEvent: RemoteEvent
local refresh: () -> ()

local category = "Featured"
local filter = "All"
local query = ""
local chosen: string? = nil
local waiting = false

-- Everything that can be bought today, vehicles included, by level and price.
local shelf: { any } = {}
for _, item in Registry.Items do
	if Registry.ForSale(item) then
		table.insert(shelf, item)
	end
end
for _, item in Registry.Vehicles do
	if Registry.ForSale(item) then
		table.insert(shelf, item)
	end
end
table.sort(shelf, function(a, b)
	if a.Level ~= b.Level then
		return a.Level < b.Level
	end
	return if a.Price ~= b.Price then a.Price < b.Price else a.Code < b.Code
end)

local function number(name: string): number
	return (player:GetAttribute(name) :: number?) or 0
end
local picture = Icons.Of
local function researched(item: any): boolean
	return state.Unlocked[item.Id] == true or (item.Research or 0) == 0
end
local function owned(item: any): number
	return (state.Inventory[item.Id] or 0) + (state.Stash[item.Id] or 0) + (if state.Vehicles[item.Id] then 1 else 0)
end
local function single(item: any): boolean
	return item.Role == "entitlement" or item.Place == "Garage"
end

-- What the main buttons can do with an item right now. The server checks everything again.
type Step = { Action: string, Cost: number, Ok: boolean, Reason: string?, Slot: string? }

local function researchStep(item: any): Step?
	if researched(item) then
		return nil
	end
	local step: Step = { Action = "research", Cost = item.Research, Ok = true }
	if number("SettlementLevel") < item.Level then
		step.Ok, step.Reason = false, "Needs Settlement level " .. item.Level
	elseif item.From and not researched(Registry.ById[item.From]) then
		step.Ok, step.Reason = false, "Research " .. Registry.ById[item.From].Name .. " first"
	elseif number("Money") < step.Cost then
		step.Ok, step.Reason = false, Format.Money(step.Cost - number("Money")) .. " missing"
	end
	return step
end

local function buyStep(item: any): Step?
	if not researched(item) then
		return nil
	end
	local step: Step = { Action = "buy", Cost = item.Price, Ok = true }
	if single(item) and owned(item) > 0 then
		step.Ok, step.Reason = false, "You already own this"
	elseif number("SettlementLevel") < item.Level then
		step.Ok, step.Reason = false, "Needs Settlement level " .. item.Level
	elseif number("Money") < step.Cost then
		step.Ok, step.Reason = false, Format.Money(step.Cost - number("Money")) .. " missing"
	elseif item.Place == "Bag" and not (item.Role == "kit" or item.Role == "module" or item.Category == "Security")
		and not Bag.TryAdd({ Inventory = state.Inventory, Loadout = state.Loadout }, item.Id, 1, true) then
		step.Ok, step.Reason = false, Bag.NeedText(item.Id)
	end
	return step
end

local function upgradeStep(item: any): (Step?, string?)
	if not item.From or not item.Parts or not researched(item) then
		return nil, nil
	end
	local before = Registry.ById[item.From]
	local loadout = state.Loadout
	local slot = if loadout.Weapon1 == before.Id then "Weapon1" elseif loadout.Weapon2 == before.Id then "Weapon2" else "Bag"
	local step: Step = { Action = "upgrade", Cost = item.Fee, Ok = true, Slot = slot }
	local missing: string? = nil
	for part, count in item.Parts do
		if (state.Inventory[part] or 0) < count then
			missing = part
		end
	end
	if (state.Inventory[before.Id] or 0) < 1 then
		step.Ok, step.Reason = false, "Needs one " .. before.Name
	elseif number("SettlementLevel") < item.Level then
		step.Ok, step.Reason = false, "Needs Settlement level " .. item.Level
	elseif missing then
		step.Ok, step.Reason = false, "Parts are missing"
	elseif number("Money") < step.Cost then
		step.Ok, step.Reason = false, Format.Money(step.Cost - number("Money")) .. " missing"
	end
	return step, missing
end

-- The numbers of an item, next to what is worn now: { name, new value, current value or nil }.
local function statsOf(item: any): { { any } }
	local stats: { { any } } = {}
	local loadout = state.Loadout
	local gun = Guns.Get(item.Id)
	if gun then
		local other = Guns.Get(loadout.Weapon1)
		local function add(name: string, key: string, unit: string?, less: boolean?)
			table.insert(stats, { name, (gun :: any)[key], if other then (other :: any)[key] else nil, unit or "", less })
		end
		add("Body damage", "Body")
		add("Head damage", "Head")
		add("Magazine", "Magazine")
		add("Reload", "Reload", " s", true)
		add("Recoil", "Kick", "×", true)
	elseif item.Armor then
		local worn = Registry.ById[loadout.Armor or ""]
		table.insert(stats, { "Armor", item.Armor, if worn then worn.Armor else 0, "" })
	elseif item.Slots then
		table.insert(stats, { "Bag slots", item.Slots, Bag.Capacity(loadout), "" })
	elseif item.Heal then
		table.insert(stats, { "Restores health", item.Heal[1], nil, "" })
		table.insert(stats, { "Takes", item.Heal[2], nil, " s", true })
	elseif item.ArmorFix then
		table.insert(stats, { "Restores armor", item.ArmorFix, nil, "" })
	elseif item.Speed then
		table.insert(stats, { "Top speed", item.Speed, nil, " km/h" })
		table.insert(stats, { "Trunk", item.Trunk, nil, " crates" })
	elseif item.AmmoType then
		table.insert(stats, { "Rounds", Guns.Box(item.Id), nil, "" })
	end
	if item.Place == "Bag" and item.Width > 0 then
		table.insert(stats, { "Bag space", item.Width .. " × " .. item.Height, nil, "" })
	end
	return stats
end

local SPARE = {
	Weapon1 = true,
	Weapon2 = true,
}

-- The shortest useful list: ammo and care for what you carry, then the next steps you can reach.
local function featured(): { any }
	local list: { any } = {}
	local seen: { [string]: boolean } = {}
	local function add(item: any?)
		if item and not seen[item.Id] and Registry.ForSale(item) and #list < 9 then
			seen[item.Id] = true
			table.insert(list, item)
		end
	end
	for slot in SPARE do
		local gun = Guns.Get(state.Loadout[slot])
		if gun then
			add(Registry.ById[gun.Ammo])
		end
	end
	local level = number("SettlementLevel")
	for _, item in shelf do
		if item.Level <= level and not researched(item) then
			add(item)
		end
	end
	for _, item in shelf do
		if item.Level <= level and owned(item) == 0 then
			add(item)
		end
	end
	for _, item in shelf do
		if item.Level == level + 1 then
			add(item)
		end
	end
	return list
end

local function listFor(): { any }
	local list: { any } = {}
	if query ~= "" then
		for _, item in shelf do
			if Registry.Matches(item, query) then
				table.insert(list, item)
			end
		end
	elseif category == "Featured" then
		list = featured()
	elseif category == "Research" then
		for _, item in shelf do
			if not researched(item) then
				table.insert(list, item)
			end
		end
	else
		for _, item in shelf do
			if Registry.Shelf(item) == category then
				table.insert(list, item)
			end
		end
	end
	if filter == "All" then
		return list
	end
	local money, level = number("Money"), number("SettlementLevel")
	local out: { any } = {}
	for _, item in list do
		local cost = if researched(item) then item.Price else item.Research
		local keep = if filter == "Affordable" then level >= item.Level and money >= cost
			elseif filter == "Owned" then owned(item) > 0
			else level < item.Level
		if keep then
			table.insert(out, item)
		end
	end
	return out
end

local function act(item: any, step: Step)
	if waiting then
		return
	end
	waiting = true
	actionEvent:FireServer(step.Action, item.Id, step.Cost, HttpService:GenerateGUID(false), step.Slot)
	task.delay(2, function()
		waiting = false
	end)
end

function BlackMarket.Open()
	refresh()
	window.Open()
end

function BlackMarket.Toggle()
	if window.IsOpen() then
		window.Close()
	else
		requestEvent:FireServer()
	end
end

function BlackMarket.Mount()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	actionEvent = remotes:WaitForChild("BlackMarketAction") :: RemoteEvent
	requestEvent = remotes:WaitForChild("RequestBlackMarket") :: RemoteEvent

	window = Kit.window("Black Market", Theme.Colors.Red, Vector2.new(1160, 640))
	local body = window.Body

	local money = Kit.label({
		Name = "Money",
		FontFace = Theme.Fonts.Black,
		TextSize = 24,
		TextColor3 = Theme.Colors.Money,
		TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -84, 0.5, 0),
		Size = UDim2.fromOffset(300, 30),
	}, window.Header)

	-- Categories --------------------------------------------------------------
	local rail = Kit.make("ScrollingFrame", {
		Name = "Categories",
		Size = UDim2.new(0, 176, 1, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 0,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, body)
	Kit.list(rail, 5)
	local tabs: { [string]: TextButton } = {}
	local search: TextBox
	for index, entry in settings.Categories do
		local filled = entry.Id == "Featured" or entry.Id == "Research"
		if not filled then
			for _, item in shelf do
				if Registry.Shelf(item) == entry.Id then
					filled = true
					break
				end
			end
		end
		if filled then
			local tab = Kit.button({
				Text = entry.Name,
				Style = "dark",
				Size = UDim2.new(1, -4, 0, 38),
				TextSize = 16,
				LayoutOrder = index,
			}, rail)
			tab.Name = entry.Id
			tab.Activated:Connect(function()
				category = entry.Id
				query = ""
				search.Text = ""
				refresh()
			end)
			tabs[entry.Id] = tab
		end
	end

	-- Search and filters ------------------------------------------------------
	local middle = Kit.make("Frame", {
		Position = UDim2.fromOffset(188, 0),
		Size = UDim2.new(1, -188 - 344, 1, 0),
		BackgroundTransparency = 1,
	}, body)
	search = Kit.make("TextBox", {
		Name = "Search",
		Size = UDim2.new(1, 0, 0, 38),
		BackgroundColor3 = Theme.Colors.Slot,
		BackgroundTransparency = 0.1,
		FontFace = Theme.Fonts.Bold,
		TextSize = 17,
		TextColor3 = Theme.Colors.Text,
		PlaceholderText = "Search items",
		PlaceholderColor3 = Theme.Colors.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		ClearTextOnFocus = false,
		Text = "",
	}, middle)
	Kit.corner(search, 10)
	Kit.stroke(search, Theme.Colors.Edge, 1.5, 0.6)
	Kit.make("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14) }, search)
	search:GetPropertyChangedSignal("Text"):Connect(function()
		local text = string.sub(search.Text, 1, 40)
		if text ~= query then
			query = text
			refresh()
		end
	end)

	local filters = Kit.make("Frame", {
		Position = UDim2.fromOffset(0, 46),
		Size = UDim2.new(1, 0, 0, 32),
		BackgroundTransparency = 1,
	}, middle)
	Kit.list(filters, 6, true)
	local filterButtons: { [string]: TextButton } = {}
	for index, name in { "All", "Affordable", "Owned", "Locked" } do
		local button = Kit.button({ Text = name, Style = "dark", Size = UDim2.fromOffset(108, 30), TextSize = 14, LayoutOrder = index }, filters)
		button.Activated:Connect(function()
			filter = name
			refresh()
		end)
		filterButtons[name] = button
	end

	local grid = Kit.make("ScrollingFrame", {
		Name = "Cards",
		Position = UDim2.fromOffset(0, 88),
		Size = UDim2.new(1, 0, 1, -88),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = Theme.Colors.Edge,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, middle)
	Kit.make("UIGridLayout", {
		CellSize = UDim2.fromOffset(190, 158),
		CellPadding = UDim2.fromOffset(9, 9),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, grid)
	Kit.make("UIPadding", { PaddingTop = UDim.new(0, 3), PaddingLeft = UDim.new(0, 3) }, grid)
	local empty = Kit.label({
		Text = "Nothing here with this filter.",
		TextColor3 = Theme.Colors.Muted,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, 150),
		Size = UDim2.new(1, 0, 0, 30),
		Visible = false,
	}, middle)

	type Card = { Root: TextButton, Stroke: UIStroke, Icon: Frame, Name: TextLabel, Line: TextLabel, Tag: TextLabel, Bar: Frame, Item: any }
	local cards: { Card } = {}
	local function cardAt(index: number): Card
		if cards[index] then
			return cards[index]
		end
		local root = Kit.make("TextButton", {
			BackgroundColor3 = Theme.Colors.PanelLight,
			BackgroundTransparency = 0.15,
			AutoButtonColor = false,
			Text = "",
			LayoutOrder = index,
		}, grid)
		Kit.corner(root, 12)
		local stroke = Kit.stroke(root, Theme.Colors.Edge, 1.5, 0.7)
		local icon = Kit.icon({ Position = UDim2.new(0.5, -40, 0, 8), Size = UDim2.fromOffset(80, 80) }, root)
		local tag = Kit.label({ TextSize = 13, Position = UDim2.fromOffset(10, 8), Size = UDim2.new(1, -20, 0, 16), TextXAlignment = Enum.TextXAlignment.Right }, root)
		local name = Kit.label({ TextSize = 14, TextWrapped = true, Position = UDim2.fromOffset(10, 90), Size = UDim2.new(1, -20, 0, 34), TextYAlignment = Enum.TextYAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd }, root)
		local line = Kit.label({ TextSize = 15, FontFace = Theme.Fonts.Black, Position = UDim2.fromOffset(10, 128), Size = UDim2.new(1, -20, 0, 20) }, root)
		local bar = Kit.make("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 0), Size = UDim2.new(1, -30, 0, 3), BorderSizePixel = 0 }, root)
		Kit.corner(bar, 2)
		local card: Card = { Root = root, Stroke = stroke, Icon = icon, Name = name, Line = line, Tag = tag, Bar = bar, Item = nil }
		root.Activated:Connect(function()
			chosen = card.Item.Id
			refresh()
		end)
		cards[index] = card
		return card
	end

	-- Details -----------------------------------------------------------------
	local detail = Kit.make("Frame", {
		Name = "Details",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0, 332, 1, 0),
		BackgroundColor3 = Theme.Colors.PanelLight,
		BackgroundTransparency = 0.2,
	}, body)
	Kit.corner(detail, 14)
	Kit.stroke(detail, Theme.Colors.Edge, 1.5, 0.6)
	local bigIcon = Kit.icon({ Position = UDim2.fromOffset(14, 14), Size = UDim2.fromOffset(96, 96) }, detail)
	local tierLabel = Kit.label({ TextSize = 14, Position = UDim2.fromOffset(122, 16), Size = UDim2.new(1, -136, 0, 18) }, detail)
	local nameLabel = Kit.label({ FontFace = Theme.Fonts.Black, TextSize = 19, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(122, 36), Size = UDim2.new(1, -134, 0, 74) }, detail)
	local textLabel = Kit.label({ FontFace = Theme.Fonts.Regular, TextSize = 15, TextWrapped = true, TextColor3 = Theme.Colors.Muted, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(16, 118), Size = UDim2.new(1, -32, 0, 38) }, detail)
	local rows = Kit.make("Frame", { Position = UDim2.fromOffset(16, 162), Size = UDim2.new(1, -32, 0, 230), BackgroundTransparency = 1 }, detail)
	Kit.list(rows, 3)
	local rowLabels: { { Left: TextLabel, Right: TextLabel, Root: Frame } } = {}
	local function row(index: number, left: string, right: string, color: Color3?)
		local entry = rowLabels[index]
		if not entry then
			local root = Kit.make("Frame", { Size = UDim2.new(1, 0, 0, 21), BackgroundTransparency = 1, LayoutOrder = index }, rows)
			entry = {
				Root = root,
				Left = Kit.label({ FontFace = Theme.Fonts.Regular, TextSize = 15, Size = UDim2.fromScale(0.62, 1), TextTruncate = Enum.TextTruncate.AtEnd }, root),
				Right = Kit.label({ TextSize = 15, Position = UDim2.fromScale(0.62, 0), Size = UDim2.fromScale(0.38, 1), TextXAlignment = Enum.TextXAlignment.Right }, root),
			}
			rowLabels[index] = entry
		end
		entry.Root.Visible = true
		entry.Left.Text = left
		entry.Right.Text = right
		entry.Right.TextColor3 = color or Theme.Colors.Text
	end

	local notice = Kit.label({ FontFace = Theme.Fonts.Regular, TextSize = 14, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 12, 1, -124), Size = UDim2.new(1, -24, 0, 36), TextYAlignment = Enum.TextYAlignment.Bottom }, detail)
	local mainButton = Kit.button({ Text = "", Style = "primary", Size = UDim2.new(1, -24, 0, 50), TextSize = 19 }, detail)
	mainButton.AnchorPoint = Vector2.new(0, 1)
	mainButton.Position = UDim2.new(0, 12, 1, -66)
	local sideButton = Kit.button({ Text = "", Style = "dark", Size = UDim2.new(1, -24, 0, 46), TextSize = 17 }, detail)
	sideButton.AnchorPoint = Vector2.new(0, 1)
	sideButton.Position = UDim2.new(0, 12, 1, -12)
	local mainDo: (() -> ())? = nil
	local sideDo: (() -> ())? = nil
	mainButton.Activated:Connect(function()
		if mainButton.Active and mainDo then
			mainDo()
		end
	end)
	sideButton.Activated:Connect(function()
		if sideButton.Active and sideDo then
			sideDo()
		end
	end)

	local WORDS = { research = "Research", buy = "Buy", upgrade = "Upgrade" }
	local function setButton(button: TextButton, item: any, step: Step?, canTrade: boolean): (() -> ())?
		button.Visible = step ~= nil
		if not step then
			return nil
		end
		button.Text = WORDS[step.Action] .. "  " .. Format.Money(step.Cost)
		Kit.setEnabled(button, step.Ok and canTrade)
		return function()
			act(item, step)
		end
	end

	local function showDetail(item: any)
		local canTrade = state.CanTrade == true
		Kit.setIcon(bigIcon, picture(item))
		tierLabel.Text = item.Tier .. "  ·  " .. item.Category .. (if string.sub(item.Code, 1, 2) == "SS" then "  ·  " .. item.Code else "")
		tierLabel.TextColor3 = item.Tint
		nameLabel.Text = item.Name
		textLabel.Text = item.Text
		for _, entry in rowLabels do
			entry.Root.Visible = false
		end
		local index = 0
		for _, stat in statsOf(item) do
			index += 1
			local value, now, unit = stat[2], stat[3], stat[4]
			local text = tostring(value) .. unit
			local color = Theme.Colors.Text
			if now ~= nil and now ~= value and typeof(value) == "number" then
				local better = if stat[5] then value < now else value > now
				text = tostring(now) .. unit .. " → " .. text
				color = if better then Theme.Colors.Money else Theme.Colors.Danger
			end
			row(index, stat[1], text, color)
		end
		index += 1
		row(index, "You own", tostring(owned(item)))
		index += 1
		row(index, "Settlement level", number("SettlementLevel") .. " / " .. item.Level, if number("SettlementLevel") >= item.Level then Theme.Colors.Money else Theme.Colors.Danger)
		if (item.Research or 0) > 0 then
			index += 1
			row(index, "Research, once per Rebirth cycle", if researched(item) then "Done" else Format.Money(item.Research), if researched(item) then Theme.Colors.Money else nil)
		end
		index += 1
		row(index, "Price of each copy", Format.Money(item.Price))

		local research, buy = researchStep(item), buyStep(item)
		local upgrade, missing = upgradeStep(item)
		if upgrade then
			for part, count in item.Parts do
				index += 1
				local have = state.Inventory[part] or 0
				row(index, Registry.ById[part].Name, have .. " / " .. count, if have >= count then Theme.Colors.Money else Theme.Colors.Danger)
			end
		end
		local first: Step? = research or upgrade or buy
		mainDo = setButton(mainButton, item, first, canTrade)
		sideButton.Visible = false
		if upgrade and missing then
			sideButton.Visible = true
			sideButton.Text = "Track Parts"
			Kit.setEnabled(sideButton, true)
			sideDo = function()
				chosen = missing
				category = Registry.Shelf(Registry.ById[missing :: string])
				refresh()
			end
		elseif upgrade and buy then
			sideDo = setButton(sideButton, item, buy, canTrade)
			sideButton.Text = "Buy new  " .. Format.Money(buy.Cost)
		end
		if not canTrade then
			notice.Text = "Trade at the Black Market trailer, or from your laptop at Settlement level " .. settings.LaptopLevel .. "."
			notice.TextColor3 = Theme.Colors.Info
		elseif first and first.Reason then
			notice.Text = first.Reason
			notice.TextColor3 = Theme.Colors.Danger
		else
			notice.Text = if research then "Research opens buying. It resets at Rebirth." else "No refunds. Items can be lost in the city."
			notice.TextColor3 = Theme.Colors.Muted
		end
	end

	refresh = function()
		money.Text = Format.Money(number("Money"))
		for id, tab in tabs do
			tab.BackgroundColor3 = if id == category and query == "" then Theme.Colors.Red else Theme.Colors.PanelLight
		end
		for name, button in filterButtons do
			button.BackgroundColor3 = if name == filter then Theme.Colors.Purple else Theme.Colors.PanelLight
		end
		local list = listFor()
		local level = number("SettlementLevel")
		local found = false
		for _, item in list do
			found = found or item.Id == chosen
		end
		if not found and not (chosen and Registry.ById[chosen] and query == "" and Registry.Shelf(Registry.ById[chosen]) == category) then
			chosen = if list[1] then list[1].Id else chosen
		end
		for index, item in list do
			local card = cardAt(index)
			card.Item = item
			card.Root.Visible = true
			card.Root.Name = item.Id
			Kit.setIcon(card.Icon, picture(item), if level < item.Level then 0.45 else 0)
			card.Name.Text = item.Name
			card.Bar.BackgroundColor3 = item.Tint
			local count = owned(item)
			card.Tag.Text = if level < item.Level then "Level " .. item.Level elseif count > 0 then "×" .. count else ""
			card.Tag.TextColor3 = if level < item.Level then Theme.Colors.Muted else Theme.Colors.Text
			local cost = if researched(item) then item.Price else item.Research
			card.Line.Text = (if researched(item) then "" else "Research ") .. Format.Money(cost)
			card.Line.TextColor3 = if number("Money") >= cost then Theme.Colors.Money else Theme.Colors.Danger
			card.Stroke.Color = if item.Id == chosen then item.Tint else Theme.Colors.Edge
			card.Stroke.Transparency = if item.Id == chosen then 0 else 0.7
			card.Stroke.Thickness = if item.Id == chosen then 2.5 else 1.5
		end
		for index = #list + 1, #cards do
			cards[index].Root.Visible = false
		end
		empty.Visible = #list == 0
		local item = if chosen then Registry.ById[chosen] else nil
		detail.Visible = item ~= nil
		if item then
			showDetail(item)
		end
	end

	for _, attribute in { "Money", "SettlementLevel" } do
		player:GetAttributeChangedSignal(attribute):Connect(function()
			if window.IsOpen() then
				refresh()
			end
		end)
	end
	local function receive(new: any)
		state = new
		waiting = false
		if window.IsOpen() then
			refresh()
		end
	end
	(remotes:WaitForChild("BlackMarketState") :: RemoteEvent).OnClientEvent:Connect(receive)
	;(remotes:WaitForChild("OpenBlackMarket") :: RemoteEvent).OnClientEvent:Connect(function(new: any)
		state = new
		waiting = false
		BlackMarket.Open()
	end)
end

return BlackMarket
