--!strict
-- Hotbar: the bottom-center HUD ("Neon Heist" style).
--   The name of what you hold, Viață (health) and Armură (armor) bars, the hotbar keys 1-5
--   (1-2 weapons, 3-5 medical items / thief tools), the pocket patch and the ammo counter.
-- Keys 1-5 (HotbarContext) pick a slot; L1/R1 on a gamepad step through them; on touch you tap.
-- What sits where comes from InventoryState (the server decides); the selection is local.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local Icons = require(ReplicatedStorage.Shared.Icons)
local InventoryState = require(script.Parent.InventoryState)
local Kit = require(script.Parent.Kit)
local Theme = require(script.Parent.Theme)

local Hotbar = {}

local player = Players.LocalPlayer

local SLOT = 48
local POCKET_SLOT = 38
local HOTBAR_KEYS = 2 + Config.Inventory.QuickSlots
local EMPTY_HINT = { "Armă 1", "Armă 2", "Rapid", "Rapid", "Rapid" }

Hotbar.OpenInventory = nil :: (() -> ())?

local function rarityColor(id: string): Color3?
	local item = Config.BlackMarketById[id]
	return if item then item.Tint or Theme.Rarity[Config.Rarity(item.Level)] else nil
end

-- A labelled bar (Viață / Armură). Returns a setter (value, max).
local function statBar(parent: Instance, name: string, icon: string, color: Color3, order: number): (number, number) -> ()
	local holder = Kit.make("Frame", {
		Name = name,
		Size = UDim2.fromOffset(224, 20),
		BackgroundTransparency = 1,
		LayoutOrder = order,
	}, parent)
	Kit.label({
		Text = icon,
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromOffset(22, 20),
	}, holder)
	local track = Kit.make("Frame", {
		Name = "Track",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 28, 0.5, 0),
		Size = UDim2.new(1, -28, 0, 10),
		BackgroundColor3 = Theme.Colors.Slot,
		BackgroundTransparency = 0.25,
	}, holder)
	Kit.corner(track, 5)
	Kit.stroke(track, Theme.Colors.Edge, 1, 0.6)
	local fill = Kit.make("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = color,
	}, track)
	Kit.corner(fill, 5)
	Kit.make("UIGradient", {
		Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(190, 190, 190)),
		Rotation = 90,
	}, fill)
	local value = Kit.label({
		Name = "Value",
		FontFace = Theme.Fonts.Black,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -6, 0.5, 0),
		Size = UDim2.fromOffset(80, 14),
		ZIndex = 2,
	}, track)
	Kit.textStroke(value, 1.5)
	return function(current: number, max: number)
		local ratio = if max > 0 then math.clamp(current / max, 0, 1) else 0
		Kit.tween(fill, Theme.Tweens.Normal, { Size = UDim2.fromScale(ratio, 1) })
		value.Text = if max > 0 then tostring(math.ceil(current)) else "—"
		holder.Visible = true
	end
end

function Hotbar.Mount(gui: ScreenGui)
	-- Number keys would also pick Roblox's own backpack tools; this hotbar replaces that bar.
	pcall(function()
		game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	end)

	local holder = Kit.make("Frame", {
		Name = "Hotbar",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -22, 1, -20),
		Size = UDim2.fromOffset(0, 0),
		AutomaticSize = Enum.AutomaticSize.XY,
		BackgroundTransparency = 1,
	}, gui)
	Kit.list(holder, 4, false, Enum.HorizontalAlignment.Right)

	-- What you hold.
	local held = Kit.panel({
		Name = "Held",
		Size = UDim2.fromOffset(0, 32),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 1,
	}, holder, 10)
	Kit.make("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14) }, held)
	local heldText = Kit.title({
		Text = "",
		TextSize = 15,
		Size = UDim2.fromOffset(0, 32),
		AutomaticSize = Enum.AutomaticSize.X,
	}, held)

	-- Health and armor.
	local bars = Kit.make("Frame", {
		Name = "Vitals", AnchorPoint = Vector2.new(0,1),
		Position = UDim2.new(0,22,1,-26), Size = UDim2.fromOffset(230,68),
		BackgroundTransparency = 1,
	}, gui)
	Kit.list(bars, 2, false, Enum.HorizontalAlignment.Left)
	local name = Kit.label({
		Text = player.DisplayName, FontFace = Theme.Fonts.Black, TextSize = 17,
		Size = UDim2.fromOffset(224,22), LayoutOrder = 0,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, bars)
	Kit.textStroke(name, 2)
	local setHealth = statBar(bars, "Viata", "❤️", Theme.Colors.Red, 2)
	local setArmor = statBar(bars, "Armura", "🛡️", Theme.Colors.Cyan, 1)
	local gearScale = Kit.make("UIScale", {}, holder)
	local statScale = Kit.make("UIScale", {}, bars)
	local function fit()
		local width = gui.AbsoluteSize.X
		local narrow = width < 610
		local scale = math.clamp((width-44)/(if narrow then 410 else 660), 0.58, 1.12)
		gearScale.Scale = scale
		statScale.Scale = scale
		bars.Position = UDim2.new(0, 20, 1, if narrow then -125 else -26)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()

	-- Slots row: hotbar · pocket patch · ammo.
	local row = Kit.make("Frame", {
		Name = "Row",
		Size = UDim2.fromOffset(0, SLOT + 18),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		LayoutOrder = 3,
	}, holder)
	Kit.list(row, 9, true)

	local keys = Kit.make("Frame", {
		Name = "Keys",
		Size = UDim2.fromOffset(0, SLOT),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		LayoutOrder = 1,
	}, row)
	Kit.list(keys, 5, true)
	local slots: { Kit.Slot } = {}
	for index = 1, HOTBAR_KEYS do
		local slot = Kit.slot(SLOT, keys, tostring(index))
		slot.Root.Name = "Key" .. index
		slot.Root.LayoutOrder = index
		slot.Root.Activated:Connect(function()
			InventoryState.Select(index)
		end)
		slots[index] = slot
	end

	-- Pocket patch: dark fabric with pink stitching.
	local patch = Kit.make("Frame", {
		Name = "Pocket",
		Size = UDim2.fromOffset(0, SLOT + 16),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Color3.fromRGB(42, 10, 46),
		BackgroundTransparency = 0.12,
		LayoutOrder = 2,
	}, row)
	Kit.corner(patch, 12)
	Kit.stroke(patch, Color3.fromRGB(110, 40, 120), 2, 0.2)
	local stitch = Kit.make("Frame", { -- the stitch line, inset from the edge
		Name = "Stitch",
		Position = UDim2.fromOffset(4, 4),
		Size = UDim2.new(1, -8, 1, -8),
		BackgroundTransparency = 1,
	}, patch)
	Kit.corner(stitch, 9)
	Kit.stroke(stitch, Theme.Colors.Pocket, 1, 0.45)
	local patchTitle = Kit.label({
		Text = "BUZUNAR",
		FontFace = Theme.Fonts.Black,
		TextSize = 10,
		TextColor3 = Theme.Colors.Pocket,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromOffset(70, 14),
		BackgroundColor3 = Color3.fromRGB(42, 10, 46),
		BackgroundTransparency = 0,
		ZIndex = 2,
	}, patch)
	Kit.corner(patchTitle, 4)
	local pocketRow = Kit.make("Frame", {
		Name = "Slots",
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.fromOffset(0, SLOT + 16),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
	}, patch)
	Kit.list(pocketRow, 6, true)
	Kit.make("UIPadding", { PaddingRight = UDim.new(0, 10) }, patch)
	local pocketSlots: { Kit.Slot } = {}

	-- Ammo.
	local ammo = Kit.make("Frame", {
		Name = "Ammo",
		Size = UDim2.fromOffset(102, SLOT),
		BackgroundTransparency = 1,
		LayoutOrder = 3,
	}, row)
	local ammoValue = Kit.label({
		FontFace = Theme.Fonts.Black,
		TextSize = 38,
		Size = UDim2.new(1, 0, 0, 40),
		Text = "",
	}, ammo)
	Kit.textStroke(ammoValue, 2.5, 0.2)
	local ammoCaption = Kit.label({
		FontFace = Theme.Fonts.Black,
		TextSize = 12,
		TextColor3 = Theme.Colors.Dim,
		Position = UDim2.fromOffset(2, 34),
		Size = UDim2.new(1, 0, 0, 16),
		Text = "",
	}, ammo)

	local function showPocket()
		patch.Visible = gui:GetAttribute("MenuExpanded")==true and gui.AbsoluteSize.X>850
	end
	gui:GetAttributeChangedSignal("MenuExpanded"):Connect(showPocket)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(showPocket)
	showPocket()
	local function render()
		local state = InventoryState.Current
		for index, slot in slots do
			local id = InventoryState.HotbarItem(index)
			local item = id and Config.BlackMarketById[id]
			if item and id then
				slot.Set(item.Sprite or Icons.Item(id) or item.Icon, if index > 2 then InventoryState.Count(id) else nil, rarityColor(id))
			else
				slot.Set(nil, nil, nil)
			end
			slot.Select(index == InventoryState.Selected)
		end

		-- Pocket slots: as many as you have.
		while #pocketSlots < state.PocketSlots do
			local slot = Kit.slot(POCKET_SLOT, pocketRow, nil, true)
			slot.Root.LayoutOrder = #pocketSlots + 1
			slot.Root.Activated:Connect(function()
				if Hotbar.OpenInventory then
					Hotbar.OpenInventory()
				end
			end)
			table.insert(pocketSlots, slot)
		end
		for index, slot in pocketSlots do
			slot.Root.Visible = index <= state.PocketSlots
			local id = state.Loadout.Pocket[tostring(index)]
			local item = id and Config.BlackMarketById[id]
			if item and id then
				slot.Set(item.Sprite or Icons.Item(id) or item.Icon, InventoryState.Count(id), rarityColor(id))
			else
				slot.Set(nil, nil, nil)
			end
		end

		local selectedId = InventoryState.HotbarItem(InventoryState.Selected)
		ammoValue.TextSize = if selectedId=="AssaultRifle" then 19 else 38
		ammo.Visible = selectedId ~= nil
		local selectedItem = selectedId and Config.BlackMarketById[selectedId]
		if selectedItem and selectedId then
			heldText.Text = Kit.upper(selectedItem.Name)
			local bullets = InventoryState.Ammo(selectedId)
			if selectedId == "AssaultRifle" then
				local p = game:GetService("Players").LocalPlayer
				local mag = p:GetAttribute("AKMag") or 0
				heldText.Text = if p:GetAttribute("AKTest") and InventoryState.Selected==1 then "AK  •  TEST" else "AK"
				ammoValue.Text = tostring(mag).." / "..tostring(p:GetAttribute("AKReserve") or 0)
				ammoValue.TextColor3 = if mag>0 then Theme.Colors.Text else Theme.Colors.Red
				ammoCaption.Text = if p:GetAttribute("AKReload") then "ÎNCARCĂ…" elseif mag==0 then "R • REÎNCARCĂ" else "GLOANȚE"
			elseif bullets then
				ammoValue.Text = tostring(bullets)
				ammoValue.TextColor3 = if bullets > 0 then Theme.Colors.Text else Theme.Colors.Red
				ammoCaption.Text = "GLOANȚE"
			else
				ammoValue.Text = "×" .. InventoryState.Count(selectedId)
				ammoValue.TextColor3 = Theme.Colors.Text
				ammoCaption.Text = "BUCĂȚI"
			end
		else
			heldText.Text = Kit.upper("Mâini goale · " .. EMPTY_HINT[InventoryState.Selected])
			ammoValue.Text = ""
			ammoCaption.Text = ""
		end
	end
	for _, attr in {"AKMag","AKReserve","AKReload","AKTest"} do
		player:GetAttributeChangedSignal(attr):Connect(render)
	end
	InventoryState.Changed:Connect(render)
	render()

	-- Keys 1-5 and gamepad L1/R1.
	local inputs = ReplicatedStorage:WaitForChild("Inputs", 5)
	local context = inputs and inputs:WaitForChild("HotbarContext", 5)
	if context then
		for index = 1, HOTBAR_KEYS do
			local action = context:FindFirstChild("Slot" .. index)
			if action and action:IsA("InputAction") then
				action.Pressed:Connect(function()
					if not UserInputService:GetFocusedTextBox() then
						InventoryState.Select(index)
					end
				end)
			end
		end
		for name, step in { PrevSlot = -1, NextSlot = 1 } do
			local action = context:FindFirstChild(name)
			if action and action:IsA("InputAction") then
				action.Pressed:Connect(function()
					InventoryState.Select((InventoryState.Selected - 1 + step) % HOTBAR_KEYS + 1)
				end)
			end
		end
	end

	-- Health from the character; armor from the vest (InventoryService sets the attributes).
	local function watchCharacter(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
		if not humanoid then
			return
		end
		local function update()
			setHealth(humanoid.Health, humanoid.MaxHealth)
		end
		humanoid.HealthChanged:Connect(update)
		humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(update)
		update()
	end
	if player.Character then
		task.spawn(watchCharacter, player.Character)
	end
	player.CharacterAdded:Connect(watchCharacter)

	local function updateArmor()
		setArmor((player:GetAttribute("Armor") :: number?) or 0, (player:GetAttribute("ArmorMax") :: number?) or 0)
	end
	player:GetAttributeChangedSignal("Armor"):Connect(updateArmor)
	player:GetAttributeChangedSignal("ArmorMax"):Connect(updateArmor)
	updateArmor()
end

return Hotbar