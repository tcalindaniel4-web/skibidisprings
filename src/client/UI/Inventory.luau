--!strict
-- Inventory: the inventory window (G), "Neon Heist" style.
--   Header: title, tabs (All / Weapons / Tools / Medical / Loot), money.
--   Left: Equipment around a block silhouette (Mask, Armor, Weapon 1, Weapon 2, Sports Bag) and
--   the Safe Patch. Middle: the backpack card and grid (one place per stack). Right: details of
--   the picked item, its stats and what you can do with it. Bottom: the hotbar.
-- Pick an item, then an action. The server (InventoryService) checks every move.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local Icons = require(ReplicatedStorage.Shared.Icons)
local Guns = require(ReplicatedStorage.Shared.Items.Guns)
local Bag = require(ReplicatedStorage.Shared.Items.Bag)
local InventoryState = require(script.Parent.InventoryState)
local Kit = require(script.Parent.Kit)
local PatchRow = require(script.Parent.PatchRow)
local Theme = require(script.Parent.Theme)

local Inventory = {}

local player = Players.LocalPlayer

local WINDOW = Vector2.new(1180, 640)
local GRID_COLUMNS = 6
local GRID_SLOT = 65
local QUICK = Config.Inventory.QuickSlots

local TABS = {
	{ Id = "All", Name = "All" },
	{ Id = "Weapons", Name = "Weapons" },
	{ Id = "Tools", Name = "Tools" },
	{ Id = "Medical", Name = "Medical" },
	{ Id = "Loot", Name = "Loot" },
}

local EQUIP = {
	{ Slot = "Mask", Name = "Mask", Hint = "Mask" },
	{ Slot = "Armor", Name = "Armor", Hint = "VestCommon" },
	{ Slot = "Weapon1", Name = "Weapon 1", Hint = "Pistol" },
	{ Slot = "Weapon2", Name = "Weapon 2", Hint = "SMG" },
	{ Slot = "Backpack", Name = "Sports Bag", Hint = "BagCity" },
}

local window: Kit.Window
local render: () -> ()
local currentTab = "All"
local selectedId: string? = nil

function Inventory.Open()
	render()
	window.Open()
end

function Inventory.Toggle()
	if window.IsOpen() then
		window.Close()
	else
		Inventory.Open()
	end
end

-- Item facts -----------------------------------------------------------------------

local function iconOf(id: string): string
	local item = Config.BlackMarketById[id]
	return if item then Icons.Of(item) else "?"
end

local function rarityOf(id: string): (string, Color3)
	local item = Config.BlackMarketById[id]
	if item then
		return item.Tier, item.Tint
	end
	return "Common", Theme.Rarity.Common
end

local function slotKind(id: string): string?
	local info = Config.ItemSlots[id]
	return if info then info.Slot else nil
end

-- The small tag next to the name.
local function kindName(id: string): string
	local item = Config.BlackMarketById[id]
	return if slotKind(id) == "Weapon" then "Weapon" elseif item then item.Category else "Item"
end

local function matchesTab(id: string): boolean
	local item = Config.BlackMarketById[id]
	if currentTab == "All" or not item then
		return true
	end
	local kind = item.Category
	if currentTab == "Weapons" then
		return kind == "Weapons" or kind == "Ammo" or kind == "Armor"
	elseif currentTab == "Medical" then
		return kind == "Medical" or kind == "Snacks"
	elseif currentTab == "Tools" then
		return kind == "Tools" or kind == "Keys" or kind == "Sports Bags" or kind == "Masks"
	end
	return kind ~= "Weapons" and kind ~= "Ammo" and kind ~= "Armor" and kind ~= "Medical" and kind ~= "Snacks"
		and kind ~= "Tools" and kind ~= "Keys" and kind ~= "Sports Bags" and kind ~= "Masks"
end

local function equippedIn(id: string): { string }
	local loadout = InventoryState.Current.Loadout :: any
	local list = {}
	for _, entry in EQUIP do
		if loadout[entry.Slot] == id then
			table.insert(list, entry.Slot)
		end
	end
	return list
end

local function pocketHas(id: string): boolean
	for _, value in InventoryState.Current.Loadout.Pocket do
		if value == id then
			return true
		end
	end
	return false
end

local function quickIndexOf(id: string): number?
	for key, value in InventoryState.Current.Loadout.Quick do
		if value == id then
			return tonumber(key)
		end
	end
	return nil
end

-- Copies not worn (what shows in the backpack or the pocket).
local function looseCount(id: string): number
	return InventoryState.Count(id) - #equippedIn(id)
end

-- Stat bars for the details panel: { label, value, max, color }.
local function statsOf(id: string): { { any } }
	local item = Config.BlackMarketById[id]
	local info = Config.ItemSlots[id] or {}
	local stats = {}
	if not item then
		return stats
	end
	local gun = Guns.Get(id)
	if gun then
		table.insert(stats, { "Damage", gun.Body, 60, Theme.Colors.Red })
	end
	if info.Ammo then
		table.insert(stats, { "Rounds", InventoryState.Ammo(id) or 0, 300, Theme.Colors.Sunset })
	elseif item.AmmoType then
		table.insert(stats, { "Rounds", InventoryState.Count(id) * Guns.Box(id), 300, Theme.Colors.Sunset })
	end
	if info.Armor then
		table.insert(stats, { "Armor", info.Armor, 100, Theme.Colors.Cyan })
	end
	if item.Slots then
		table.insert(stats, { "Slots", item.Slots, 42, Theme.Colors.Cyan })
	end
	if item.Heal then
		table.insert(stats, { "Health", item.Heal[1], 100, Theme.Colors.Success })
	end
	if item.ArmorFix then
		table.insert(stats, { "Repairs", item.ArmorFix, 100, Theme.Colors.Cyan })
	end
	table.insert(stats, { "Owned", InventoryState.Count(id), math.max(10, item.Stack), Theme.Colors.Success })
	return stats
end

-- Building blocks ------------------------------------------------------------------

local function card(parent: Instance, props: { [string]: any }): Frame
	local frame = Kit.panel(props, parent, 14)
	frame.BackgroundColor3 = Theme.Colors.PanelLight
	frame.BackgroundTransparency = 0.45
	return frame
end

local function heading(parent: Instance, text: string, x: number, y: number, width: number): TextLabel
	return Kit.title({
		Text = text,
		TextSize = 15,
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(width, 18),
	}, parent)
end

local function headingRight(parent: Instance, x: number, y: number, width: number): TextLabel
	return Kit.label({
		FontFace = Theme.Fonts.Black,
		TextSize = 13,
		TextColor3 = Theme.Colors.Muted,
		TextXAlignment = Enum.TextXAlignment.Right,
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(width, 18),
	}, parent)
end

local function smallLabel(parent: Instance, text: string, props: { [string]: any }): TextLabel
	local label = Kit.label({
		Text = Kit.upper(text),
		FontFace = Theme.Fonts.Black,
		TextSize = 11,
		TextColor3 = Theme.Colors.Muted,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromOffset(80, 14),
	}, parent)
	for key, value in props do
		(label :: any)[key] = value
	end
	return label
end

-- One block of the silhouette.
local function block(parent: Instance, x: number, y: number, w: number, h: number, radius: number)
	local frame = Kit.make("Frame", {
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = Color3.fromRGB(58, 26, 100),
		BackgroundTransparency = 0.35,
	}, parent)
	Kit.corner(frame, radius)
	Kit.stroke(frame, Theme.Colors.Edge, 1.5, 0.45)
	Kit.make("UIGradient", {
		Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(120, 110, 150)),
		Rotation = 90,
	}, frame)
end

function Inventory.Mount()
	window = Kit.window(Icons.UI.Bag .. "  Inventory", Theme.Colors.Red, WINDOW)
	local body = window.Body
	local header = window.Header

	-- Header: title + subtitle, tabs in the middle, money on the right.
	local title = header:FindFirstChild("Title") :: TextLabel
	title.Size = UDim2.fromOffset(260, 34)
	title.Position = UDim2.fromOffset(78, 8)
	Kit.label({
		Text = "Choose an item, then what to do with it",
		TextSize = 13,
		TextColor3 = Theme.Colors.Muted,
		Position = UDim2.fromOffset(80, 40),
		Size = UDim2.fromOffset(300, 16),
	}, header)

	local tabRow = Kit.make("Frame", {
		Name = "Tabs",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 420, 0.5, 0),
		Size = UDim2.fromOffset(500, 36),
		BackgroundTransparency = 1,
	}, header)
	Kit.list(tabRow, 6, true)
	local tabs: { [string]: (string) -> () } = {}
	for index, tab in TABS do
		local width = 46 + #tab.Name * 9
		local button, setState = Kit.skewButton({
			Name = tab.Id,
			Text = Kit.upper(tab.Name),
			TextSize = 13,
			Size = UDim2.fromOffset(width, 34),
			LayoutOrder = index,
		}, tabRow)
		-- Keep the diagonal edges continuous on these short category tabs.
		local bar = button:WaitForChild("Bar") :: ImageLabel
		bar.ScaleType = Enum.ScaleType.Stretch
		button.Activated:Connect(function()
			currentTab = tab.Id
			render()
		end)
		tabs[tab.Id] = setState
	end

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
	local money = Kit.label({
		FontFace = Theme.Fonts.BlackUpright,
		TextSize = 20,
		Size = UDim2.fromOffset(0, 40),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 2,
	}, moneyPill)

	-- Column 1: equipment ------------------------------------------------------------
	heading(body, "Equipment", 0, 0, 200)
	local equipCard = card(body, {
		Name = "Equipment",
		Position = UDim2.fromOffset(0, 26),
		Size = UDim2.fromOffset(300, 272),
	})
	-- Block silhouette (head, torso, arms, legs).
	block(equipCard, 128, 16, 44, 40, 10)
	block(equipCard, 116, 60, 68, 64, 8)
	block(equipCard, 92, 60, 20, 60, 7)
	block(equipCard, 188, 60, 20, 60, 7)
	block(equipCard, 117, 128, 32, 48, 7)
	block(equipCard, 151, 128, 32, 48, 7)

	local equipSlots: { [string]: Kit.Slot } = {}
	local POSITIONS = {
		Mask = Vector2.new(18, 28),
		Armor = Vector2.new(218, 28),
		Weapon1 = Vector2.new(18, 132),
		Weapon2 = Vector2.new(218, 132),
		Backpack = Vector2.new(118, 200),
	}
	for _, entry in EQUIP do
		local at = POSITIONS[entry.Slot]
		local slot = Kit.slot(64, equipCard)
		slot.Root.Name = entry.Slot
		slot.Root.Position = UDim2.fromOffset(at.X, at.Y)
		smallLabel(equipCard, entry.Name, {
			Position = UDim2.fromOffset(at.X - 8, at.Y - 16),
		})
		slot.Root.Activated:Connect(function()
			selectedId = (InventoryState.Current.Loadout :: any)[entry.Slot]
			render()
		end)
		equipSlots[entry.Slot] = slot
	end
	-- The sports bag label sits above its slot, between the legs' end and the slot.
	-- (smallLabel already placed it at y - 16.)

	-- Pocket patch.
	local patch = Kit.make("Frame", {
		Name = "Pocket",
		Position = UDim2.fromOffset(0, 310),
		Size = UDim2.fromOffset(300, 116),
		BackgroundColor3 = Color3.fromRGB(46, 12, 52),
		BackgroundTransparency = 0.1,
	}, body)
	Kit.corner(patch, 14)
	Kit.stroke(patch, Color3.fromRGB(110, 40, 120), 2, 0.2)
	local stitch = Kit.make("Frame", {
		Position = UDim2.fromOffset(5, 5),
		Size = UDim2.new(1, -10, 1, -10),
		BackgroundTransparency = 1,
	}, patch)
	Kit.corner(stitch, 10)
	Kit.stroke(stitch, Theme.Colors.Pocket, 1.3, 0.35)
	Kit.title({
		Text = "Safe Patch",
		TextSize = 13,
		TextColor3 = Theme.Colors.Pocket,
		Position = UDim2.fromOffset(16, 12),
		Size = UDim2.fromOffset(180, 16),
	}, patch)
	local pocketCount = headingRight(patch, 180, 11, 104)
	local patchRow = PatchRow.New(patch, 41, 4, function(id: string)
		selectedId = id
		render()
	end)
	patchRow.Root.Position = UDim2.fromOffset(17, 34)
	Kit.label({
		Text = "Green cells are always safe",
		TextSize = 12,
		TextColor3 = Theme.Colors.Success,
		Position = UDim2.fromOffset(16, 82),
		Size = UDim2.new(0, 150, 0, 22),
	}, patch)
	local protect = Kit.make("TextButton", {
		Name = "AutoProtect",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 82),
		Size = UDim2.fromOffset(126, 22),
		BackgroundColor3 = Theme.Colors.Slot,
		AutoButtonColor = false,
		FontFace = Theme.Fonts.Bold,
		TextSize = 12,
		TextColor3 = Theme.Colors.Text,
		Text = "",
	}, patch)
	Kit.corner(protect, 8)
	protect.Activated:Connect(function()
		(ReplicatedStorage.Remotes.CityAction :: RemoteEvent):FireServer("autoprotect", not InventoryState.Current.AutoProtect)
	end)

	-- Column 2: backpack --------------------------------------------------------------
	heading(body, "Sports Bag", 316, 0, 200)
	local placesLabel = headingRight(body, 616, 0, 200)
	local bagCard = Kit.panel({
		Name = "BagCard",
		Position = UDim2.fromOffset(316, 26),
		Size = UDim2.fromOffset(500, 72),
		BackgroundColor3 = Color3.fromRGB(26, 30, 70),
		BackgroundTransparency = 0.25,
	}, body, 14)
	local bagStroke = bagCard:FindFirstChildOfClass("UIStroke")
	if bagStroke then
		bagStroke.Color = Theme.Colors.Cyan
		bagStroke.Transparency = 0.5
	end
	local bagIconBox = Kit.make("Frame", {
		Position = UDim2.fromOffset(12, 10),
		Size = UDim2.fromOffset(52, 52),
		BackgroundColor3 = Theme.Colors.Slot,
		BackgroundTransparency = 0.2,
	}, bagCard)
	Kit.corner(bagIconBox, 10)
	Kit.stroke(bagIconBox, Theme.Colors.Edge, 1, 0.6)
	local bagIcon = Kit.icon({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(40, 40),
	}, bagIconBox)
	local bagName = Kit.title({
		Text = "",
		TextSize = 17,
		Position = UDim2.fromOffset(78, 10),
		Size = UDim2.fromOffset(400, 20),
	}, bagCard)
	local bagNext = Kit.label({
		TextSize = 13,
		TextColor3 = Theme.Colors.Muted,
		Position = UDim2.fromOffset(78, 31),
		Size = UDim2.fromOffset(400, 16),
	}, bagCard)
	local capTrack = Kit.make("Frame", {
		Position = UDim2.fromOffset(78, 52),
		Size = UDim2.new(1, -94, 0, 6),
		BackgroundColor3 = Theme.Colors.Slot,
	}, bagCard)
	Kit.corner(capTrack, 3)
	local capFill = Kit.make("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Theme.Colors.Cyan,
	}, capTrack)
	Kit.corner(capFill, 3)

	local gridCard = card(body, {
		Name = "Backpack",
		Position = UDim2.fromOffset(316, 108),
		Size = UDim2.fromOffset(500, 318),
	})
	local grid = Kit.make("ScrollingFrame", {
		Name = "Grid",
		Position = UDim2.fromOffset(16, 8),
		Size = UDim2.new(1, -24, 1, -16),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = Theme.Colors.Edge,
		CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.Y,
	}, gridCard)
	local cells: {[number]: number} = {}
	local gridSlots: { Kit.Slot } = {}
	local bindDrag,cancelDrag=require(script.Parent.ItemDrag)(grid,equipSlots,InventoryState.Act)
	for _,key in {"Armor","Backpack"} do
		bindDrag(equipSlots[key].Root,key,function() return InventoryState.Current.Loadout[key] end)
	end

	-- Column 3: details ---------------------------------------------------------------
	heading(body, "Details", 832, 0, 160)
	local rarityTop = Kit.make("TextLabel", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromOffset(1132, 0),
		Size = UDim2.fromOffset(0, 18),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Theme.Colors.PanelLighter,
		FontFace = Theme.Fonts.Black,
		TextSize = 10,
		TextColor3 = Theme.Colors.Text,
	}, body)
	Kit.corner(rarityTop, 5)
	Kit.padding(rarityTop, 0, 8)

	local details = card(body, {
		Name = "Details",
		Position = UDim2.fromOffset(832, 26),
		Size = UDim2.fromOffset(300, 400),
	})
	local hero = Kit.make("Frame", {
		Position = UDim2.fromOffset(14, 14),
		Size = UDim2.new(1, -28, 0, 120),
		BackgroundColor3 = Theme.Colors.Slot,
		BackgroundTransparency = 0.15,
		ClipsDescendants = true,
	}, details)
	Kit.corner(hero, 12)
	Kit.stroke(hero, Theme.Colors.Edge, 1, 0.6)
	for i = 1, 8 do -- faint grid lines, like a display case
		Kit.make("Frame", {
			Position = UDim2.new(i / 9, 0, 0, 0),
			Size = UDim2.new(0, 1, 1, 0),
			BackgroundColor3 = Theme.Colors.Edge,
			BackgroundTransparency = 0.9,
		}, hero)
	end
	for i = 1, 4 do
		Kit.make("Frame", {
			Position = UDim2.new(0, 0, i / 5, 0),
			Size = UDim2.new(1, 0, 0, 1),
			BackgroundColor3 = Theme.Colors.Edge,
			BackgroundTransparency = 0.9,
		}, hero)
	end
	local heroGlow = Kit.make("ImageLabel", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(220, 220),
		Image = Icons.UI.Glow,
		ImageTransparency = 0.55,
	}, hero)
	local heroIcon = Kit.icon({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(100, 100),
		TextSize = 60,
	}, hero)

	local nameRow = Kit.make("Frame", {
		Position = UDim2.fromOffset(14, 144),
		Size = UDim2.new(1, -28, 0, 26),
		BackgroundTransparency = 1,
	}, details)
	Kit.list(nameRow, 8, true)
	local nameLabel = Kit.title({
		Text = "",
		TextSize = 19,
		Size = UDim2.fromOffset(0, 26),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 1,
	}, nameRow)
	local kindTag = Kit.make("TextLabel", {
		Size = UDim2.fromOffset(0, 20),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Theme.Colors.PanelLighter,
		FontFace = Theme.Fonts.Bold,
		TextSize = 12,
		TextColor3 = Theme.Colors.Text,
		LayoutOrder = 2,
	}, nameRow)
	Kit.corner(kindTag, 6)
	Kit.padding(kindTag, 0, 8)

	local description = Kit.label({
		TextSize = 13,
		TextColor3 = Theme.Colors.Muted,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Position = UDim2.fromOffset(14, 176),
		Size = UDim2.new(1, -28, 0, 36),
	}, details)

	local statsBox = Kit.make("Frame", {
		Position = UDim2.fromOffset(14, 216),
		Size = UDim2.new(1, -28, 0, 72),
		BackgroundTransparency = 1,
	}, details)
	Kit.list(statsBox, 6)

	local actions = Kit.make("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 14, 1, -14),
		Size = UDim2.new(1, -28, 0, 96),
		BackgroundTransparency = 1,
	}, details)

	-- Footer: hotbar + key hints ------------------------------------------------------
	Kit.make("Frame", {
		Position = UDim2.new(0, -24, 0, 440),
		Size = UDim2.new(1, 48, 0, 1),
		BackgroundColor3 = Theme.Colors.Edge,
		BackgroundTransparency = 0.75,
	}, body)
	heading(body, "Hotbar", 0, 450, 200)
	local quickRow = Kit.make("Frame", {
		Position = UDim2.fromOffset(0, 474),
		Size = UDim2.fromOffset(0, 60),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
	}, body)
	Kit.list(quickRow, 8, true)
	local quickSlots: { Kit.Slot } = {}
	for index = 1, 2 + QUICK do
		local slot = Kit.slot(58, quickRow, tostring(index))
		slot.Root.LayoutOrder = index
		slot.Root.Activated:Connect(function()
			selectedId = InventoryState.HotbarItem(index)
			render()
		end)
		quickSlots[index] = slot
	end
	local hints = Kit.make("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0, 503),
		Size = UDim2.fromOffset(0, 28),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
	}, body)
	local hintLayout = Kit.list(hints, 6, true)
	hintLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	local hintOrder = 0
	local function hintKey(text: string)
		hintOrder += 1
		local holder = Kit.make("Frame", {
			Size = UDim2.fromOffset(26, 26),
			BackgroundTransparency = 1,
			LayoutOrder = hintOrder,
		}, hints)
		Kit.keyChip(holder, nil, text)
	end
	local function hintText(text: string, gap: boolean?)
		hintOrder += 1
		Kit.label({
			Text = text,
			FontFace = Theme.Fonts.Black,
			TextSize = 13,
			TextColor3 = Theme.Colors.Text,
			Size = UDim2.fromOffset(0, 26),
			AutomaticSize = Enum.AutomaticSize.X,
			LayoutOrder = hintOrder,
		}, hints)
		if gap then
			hintOrder += 1
			Kit.make("Frame", { Size = UDim2.fromOffset(14, 2), BackgroundTransparency = 1, LayoutOrder = hintOrder }, hints)
		end
	end
	hintKey("1")
	hintText("–")
	hintKey("5")
	hintText("Choose", true)
	hintKey("G")
	hintText("Close")

	-- Actions -------------------------------------------------------------------------
	local function act(action: string, a: any?, b: any?)
		InventoryState.Act(action, a, b)
	end

	local function clearActions()
		for _, child in actions:GetChildren() do
			child:Destroy()
		end
	end

	local function buildActions(id: string, confirming: boolean?)
		clearActions()
		local kind = slotKind(id)
		local worn = equippedIn(id)
		local loose = looseCount(id)
		local list: { { any } } = {}
		local function add(text: string, fn: () -> ())
			table.insert(list, { text, fn })
		end
		local loadout = InventoryState.Current.Loadout :: any

		if kind == "Weapon" then
			if loose > 0 and loadout.Weapon1 ~= id then
				add("Equip as Weapon 1", function()
					act("equip", "Weapon1", id)
				end)
			end
			if loose > 0 and loadout.Weapon2 ~= id then
				add("Equip as Weapon 2", function()
					act("equip", "Weapon2", id)
				end)
			end
			for _, slot in worn do
				add(if slot == "Weapon1" then "Unequip Weapon 1" else "Unequip Weapon 2", function()
					act("unequip", slot)
				end)
			end
		elseif kind == "Armor" or kind == "Backpack" or kind == "Mask" then
			local NAMES = {
				Armor = { "Wear vest", "Take off vest" },
				Backpack = { "Wear bag", "Take off bag" },
				Mask = { "Wear mask", "Take off mask" },
			}
			if #worn > 0 then
				add(NAMES[kind][2], function()
					act("unequip", kind)
				end)
			else
				add(NAMES[kind][1], function()
					act("equip", kind, id)
				end)
			end
		elseif kind == "Quick" then
			local index = quickIndexOf(id)
			if index then
				add("Remove from hotbar", function()
					act("unquick", index)
				end)
			else
				add("Put on hotbar", function()
					local free = QUICK
					for i = 1, QUICK do
						if not InventoryState.Current.Loadout.Quick[tostring(i)] then
							free = i
							break
						end
					end
					act("quick", free, id)
				end)
			end
		end
		if kind ~= "Upgrade" and (loose > 0 or pocketHas(id)) then
			if pocketHas(id) then
				add("Out of patch", function()
					act("unpocket", id)
				end)
			elseif not Bag.PatchRefuses(id) then
				add("Protect", function()
					act("pocket", id)
				end)
			end
		end

		if loose > 0 and not pocketHas(id) then
			if confirming then
				table.clear(list)
				add("Confirm: destroy 1", function() act("discardLarge",id) end)
				add("Cancel", function() buildActions(id) end)
			else
				add("Destroy 1", function() buildActions(id,true) end)
			end
		end

		-- First action: big red button. The rest: a row of two below it.
		for index, entry in list do
			local primary = index == 1
			local button = Kit.button({
				Text = Kit.upper(entry[1]),
				Style = if primary then "primary" elseif index == 2 then "dark" else "ghost",
				TextSize = if primary then 16 else 13,
				Size = if primary then UDim2.new(1, 0, 0, 46) else UDim2.new(0.5, -5, 0, 40),
			}, actions)
			button.Position = if primary
				then UDim2.fromOffset(0, 0)
				else UDim2.new(if index == 2 then 0 else 0.5, if index == 2 then 0 else 5, 0, 56)
			if index > 3 then
				button.Visible = false
			end
			button.Activated:Connect(entry[2])
		end
		if #list == 1 then
			-- Keep the single button at the bottom.
			local only = actions:FindFirstChildOfClass("TextButton")
			if only then
				only.Position = UDim2.fromOffset(0, 50)
			end
		end
	end

	-- Render --------------------------------------------------------------------------
	local function fillSlot(slot: Kit.Slot, id: string?, count: number?)
		if id and Config.BlackMarketById[id] then
			local _, color = rarityOf(id)
			slot.Set(iconOf(id), count, color)
		else
			slot.Set(nil, nil, nil)
		end
		slot.Select(id ~= nil and id == selectedId)
	end

	local function statRow(stat: { any }, order: number)
		local row = Kit.make("Frame", {
			Size = UDim2.new(1, 0, 0, 18),
			BackgroundTransparency = 1,
			LayoutOrder = order,
		}, statsBox)
		Kit.label({
			Text = stat[1],
			FontFace = Theme.Fonts.Black,
			TextSize = 12,
			Size = UDim2.fromOffset(78, 18),
		}, row)
		local track = Kit.make("Frame", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 82, 0.5, 0),
			Size = UDim2.new(1, -130, 0, 6),
			BackgroundColor3 = Theme.Colors.Slot,
		}, row)
		Kit.corner(track, 3)
		local fill = Kit.make("Frame", {
			Size = UDim2.fromScale(math.clamp(stat[2] / stat[3], 0.03, 1), 1),
			BackgroundColor3 = stat[4],
		}, track)
		Kit.corner(fill, 3)
		Kit.label({
			Text = tostring(stat[2]),
			FontFace = Theme.Fonts.BlackUpright,
			TextSize = 12,
			TextXAlignment = Enum.TextXAlignment.Right,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			Size = UDim2.fromOffset(44, 18),
		}, row)
	end

	render = function()
		local state = InventoryState.Current
		local loadout = state.Loadout :: any
		money.Text = string.sub(Format.Money((player:GetAttribute("Money") :: number?) or 0), 2)

		for id, setState in tabs do
			setState(if id == currentTab then "red" else "normal")
		end

		if selectedId and InventoryState.Count(selectedId) <= 0 then
			selectedId = nil
		end

		-- Equipment: empty slots show a faint picture of what goes there.
		for _, entry in EQUIP do
			local id = loadout[entry.Slot]
			local slot = equipSlots[entry.Slot]
			fillSlot(slot, id, nil)
			if not id then
				slot.Set(iconOf(entry.Hint), nil, nil)
				local picture = slot.Root:FindFirstChild("Picture") :: ImageLabel
				picture.ImageTransparency = 0.82
			end
		end

		-- Pocket.
		local used = patchRow.Render(state)
		local tickets = InventoryState.Count("SS645")
		protect.Text = if state.AutoProtect then "Auto Protect: ON  ·  " .. tickets else "Auto Protect: OFF  ·  " .. tickets
		protect.TextColor3 = if state.AutoProtect then Theme.Colors.Success else Theme.Colors.Muted
		pocketCount.Text = used .. " / " .. state.PocketSlots
		pocketCount.TextColor3 = Theme.Colors.Pocket

		-- Backpack card: what you wear and the next bigger one.
		local bag = loadout.Backpack and Config.BlackMarketById[loadout.Backpack]
		Kit.setIcon(bagIcon, if bag then iconOf(bag.Id) else iconOf("BagSchool"), if bag then 0 else 0.7)
		bagName.Text = Kit.upper(if bag then bag.Name else "No sports bag")
		local nextBag = nil
		for _, item in Config.BlackMarket.Items do
			if item.Slots and item.Price and item.Slots > state.Capacity then
				if not nextBag or item.Slots < nextBag.Slots then
					nextBag = item
				end
			end
		end
		bagNext.Text = state.Capacity .. " slots"
			.. (if nextBag then " · next: " .. nextBag.Name .. " (+" .. (nextBag.Slots - state.Capacity) .. ")" else " · the largest")
		local packed, used, last = Config.Pack(state.Stacks)
		cells = packed
		placesLabel.Text = used .. " / " .. state.Capacity .. " SLOTS"
		local ratio = if state.Capacity > 0 then math.clamp(used / state.Capacity, 0, 1) else 0
		Kit.tween(capFill, Theme.Tweens.Normal, { Size = UDim2.fromScale(ratio, 1) })
		capFill.BackgroundColor3 = if ratio >= 1 then Theme.Colors.Red else Theme.Colors.Cyan

		-- Grid: your places, then locked ones to the end of the next row.
		local lockedExtra = if nextBag then GRID_COLUMNS else 0
		local total = math.max(state.Capacity + lockedExtra, math.ceil(last/6)*6)
		grid.CanvasSize = UDim2.fromOffset(0, total/6*74+5)
		while #gridSlots < total do
			local index = #gridSlots + 1
			local slot = Kit.slot(GRID_SLOT, grid)
			bindDrag(slot.Root,"bag",function() return InventoryState.Current.Stacks[cells[index] or 0] end)
			slot.Root.LayoutOrder = index
			slot.Root.Activated:Connect(function()
				local id = InventoryState.Current.Stacks[cells[index] or 0]
				if id then
					selectedId = id
					render()
				end
			end)
			table.insert(gridSlots, slot)
		end
		for index, slot in gridSlots do
			local cell = cells[index]
			local id = state.Stacks[cell or 0]
			local shape = if id then Config.Shape(id) else 11
			local area = if id then Config.Area(id) else 1
			slot.Root.Visible = index <= total and cell ~= -1
			slot.Root.Position = UDim2.fromOffset(16+74*((index-1)%6),6+74*math.floor((index-1)/6))
			slot.Root.Size = UDim2.fromOffset(74*math.floor(shape/10)-9,74*(shape%10)-9)
			local picture = slot.Root:FindFirstChild("Picture") :: ImageLabel
			if index > state.Capacity and not id then
				slot.Set(Icons.UI.Lock, nil, nil)
				picture.Size = UDim2.fromScale(0.3, 0.3)
				picture.ImageTransparency = 0.6
				slot.Root.BackgroundTransparency = 0.65
				slot.Select(false)
			else
				picture.Size = UDim2.fromScale(0.8, 0.8)
				slot.Root.BackgroundTransparency = 0.2
				fillSlot(slot, id, if id and area == 1 then state.Amounts[cell] else nil)
				if id and not matchesTab(id) then
					picture.ImageTransparency = 0.8
				end
			end
		end

		-- Hotbar.
		for index, slot in quickSlots do
			local id = InventoryState.HotbarItem(index)
			fillSlot(slot, id, if id and index > 2 then InventoryState.Count(id) else nil)
		end

		-- Details.
		for _, child in statsBox:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		local item = selectedId and Config.BlackMarketById[selectedId]
		if item and selectedId then
			local rarityName, color = rarityOf(selectedId)
			Kit.setIcon(heroIcon, iconOf(selectedId))
			heroGlow.ImageColor3 = color
			heroGlow.Visible = true
			nameLabel.Text = Kit.upper(item.Name)
			kindTag.Visible = true
			kindTag.Text = kindName(selectedId)
			rarityTop.Visible = true
			rarityTop.Text = Kit.upper(rarityName)
			rarityTop.TextColor3 = color
			description.Text = (if item.Width > 0 then item.Width .. " × " .. item.Height .. "  ·  " else "") .. item.Text
			for index, stat in statsOf(selectedId) do
				if index <= 3 then
					statRow(stat, index)
				end
			end
			buildActions(selectedId)
		else
			Kit.setIcon(heroIcon, Icons.UI.Bag, 0.75)
			heroGlow.Visible = false
			nameLabel.Text = "NOTHING CHOSEN"
			kindTag.Visible = false
			rarityTop.Visible = false
			description.Text = "Choose an item in your bag, Safe Patch or equipment."
			clearActions()
		end
	end

	InventoryState.Changed:Connect(function()
		if window.IsOpen() then
			render()
		end
	end)
	player:GetAttributeChangedSignal("Money"):Connect(function()
		if window.IsOpen() then
			money.Text = string.sub(Format.Money((player:GetAttribute("Money") :: number?) or 0), 2)
		end
	end)
	require(script.Parent.Drawer)(iconOf, rarityOf, looseCount, block, EQUIP)
	window.OnClose(function()
		cancelDrag()
		selectedId = nil
	end)
end

return Inventory