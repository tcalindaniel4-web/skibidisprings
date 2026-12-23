--!strict
-- LayoutPanel: saved plans inside Build Mode. Save the plot into one of three slots, look at a plan as coloured ghosts
-- on the land, and build all of it, only the structure, only the decor or only the kinds you picked.
-- The server works out every state and price; ghosts are only on the owner's screen and nobody can touch them.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared.Format)
local Icons = require(Shared.Icons)
local KitModels = require(Shared.KitModels)
local Kits = require(Shared.Kits)
local Plot = require(Shared.Plot)
local Registry = require(Shared.Items.Registry)
local Kit = require(script.Parent.Kit)
local Theme = require(script.Parent.Theme)

local LayoutPanel = {}

local COLORS = {
	Complete = Color3.new(1, 1, 1), Building = Theme.Colors.Info, Affordable = Theme.Colors.Success, Money = Theme.Colors.Gold,
	Research = Theme.Colors.Purple, Blocked = Theme.Colors.Danger,
}
local WORDS = { Complete = "Built", Building = "Under construction", Affordable = "Ready to build", Money = "Not enough money", Research = "Needs research", Blocked = "Cannot stand here" }
local ORDER = { "Affordable", "Money", "Research", "Blocked", "Building", "Complete" }
local MODES = { { "All", "Everything" }, { "Structure", "Buildings" }, { "Furniture", "Decor" } }
local SLOTS = { "1", "2", "3", "auto" }
local DETAILED = 40 -- so many ghosts show the real model, the rest are plain blocks

LayoutPanel.State = { Slots = {} } :: any
LayoutPanel.Shown = nil :: any

local action: RemoteEvent
local panel: Frame
local body: ScrollingFrame
local footer: Frame
local ghosts: Folder? = nil
local land: () -> CFrame? = function()
	return nil
end
local mode = "All"
local picked: { [string]: boolean } = {}
local asking: string? = nil -- the button that waits for a second press
local naming: string? = nil
local code: string? = nil

local render: () -> ()

local function clearGhosts()
	if ghosts then
		ghosts:Destroy()
		ghosts = nil
	end
end

local function drawGhosts()
	clearGhosts()
	local shown, frame = LayoutPanel.Shown, land()
	if not shown or not frame then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "LayoutGhosts"
	local detailed = 0
	for index, piece in shown.Items do
		local status, kit = shown.Status[index], Kits.ByKey[piece.K]
		if kit and status.State ~= "Complete" and status.State ~= "Building" then
			local color = COLORS[status.State]
			local at = frame * Plot.Offset(kit, piece.X, piece.Y, piece.R)
			local function ghost(part: BasePart)
				part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery, part.CastShadow = true, false, false, false, false
				part.Color, part.Material = color, Enum.Material.SmoothPlastic
				part.Transparency = math.max(part.Transparency, 0.6)
			end
			if (kit.Kind == "building" or kit.Kind == "station" or kit.Kind == "farm") and detailed < DETAILED then
				detailed += 1
				local model = KitModels.Make(kit.Key, {})
				for _, part in model:GetDescendants() do
					if part:IsA("BasePart") then
						ghost(part)
					elseif part:IsA("Light") or part:IsA("ParticleEmitter") then
						(part :: any).Enabled = false
					end
				end
				model:PivotTo(at)
				model.Parent = folder
			else
				local part = Instance.new("Part")
				part.Size = Vector3.new(kit.W * 4 - 0.4, math.max(kit.H * 0.9, 0.6), kit.D * 4 - 0.4)
				part.CFrame = at * CFrame.new(0, part.Size.Y / 2, 0)
				ghost(part)
				part.Parent = folder
			end
		end
	end
	folder.Parent = workspace
	ghosts = folder
end

-- Rows of the same kit in the same state.
local function groups(shown: any): { any }
	local by, list = {}, {}
	for index, piece in shown.Items do
		local status = shown.Status[index]
		local key = piece.K .. ":" .. status.State
		local group = by[key]
		if not group then
			group = { Key = key, Kit = piece.K, State = status.State, Reason = status.Reason, Cost = 0, Pieces = {} }
			by[key] = group
			table.insert(list, group)
		end
		group.Cost += status.Cost
		table.insert(group.Pieces, index)
	end
	table.sort(list, function(a, b)
		local x, y = table.find(ORDER, a.State) :: number, table.find(ORDER, b.State) :: number
		return if x ~= y then x < y else a.Kit < b.Kit
	end)
	return list
end

local function picks(): { number }?
	if next(picked) == nil or not LayoutPanel.Shown then
		return nil
	end
	local list = {}
	for index, piece in LayoutPanel.Shown.Items do
		if picked[piece.K] then
			table.insert(list, index)
		end
	end
	return list
end

local function show(slot: string)
	local chosen = picks()
	action:FireServer("show", slot, if chosen then "Selected" else mode, chosen)
end

-- A second press within four seconds confirms.
local function ask(key: string, run: () -> ())
	if asking == key then
		asking = nil
		run()
	else
		asking = key
		task.delay(4, function()
			if asking == key then
				asking = nil
				render()
			end
		end)
	end
	render()
end

local function button(parent: Instance, text: string, style: string, size: UDim2, position: UDim2, click: () -> (), enabled: boolean?): TextButton
	local made = Kit.button({ Text = text, Style = style, Size = size, TextSize = 13 }, parent)
	made.Position = position
	made.Activated:Connect(function()
		if made.Active then
			click()
		end
	end)
	if enabled == false then
		Kit.setEnabled(made, false)
	end
	return made
end

local function box(parent: Instance, hint: string, text: string, position: UDim2, size: UDim2, done: (string) -> ()): TextBox
	local made = Kit.make("TextBox", {
		Size = size, Position = position, BackgroundColor3 = Theme.Colors.Slot, BorderSizePixel = 0, FontFace = Theme.Fonts.Regular, TextSize = 14, TextColor3 = Theme.Colors.Text,
		PlaceholderText = hint, PlaceholderColor3 = Theme.Colors.Dim, Text = text, ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left, ClipsDescendants = true,
	}, parent)
	Kit.corner(made, 8)
	Kit.padding(made, 0, 10)
	made.FocusLost:Connect(function(enter: boolean)
		if enter then
			done(made.Text)
		end
	end)
	return made
end

local function slotCard(slot: string, order: number)
	local info = LayoutPanel.State.Slots[slot]
	if slot == "auto" and not info then
		return
	end
	local card = Kit.make("Frame", { Name = "Slot" .. slot, Size = UDim2.new(1, -6, 0, if info then 92 else 52), BackgroundColor3 = Theme.Colors.PanelLight, BackgroundTransparency = 0.25, BorderSizePixel = 0, LayoutOrder = order }, body)
	Kit.corner(card, 10)
	if not info then
		Kit.label({ Text = "Layout " .. slot, TextSize = 14, TextColor3 = Theme.Colors.Dim, Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -150, 1, 0) }, card)
		button(card, "Save here", "primary", UDim2.fromOffset(116, 34), UDim2.new(1, -124, 0, 9), function()
			action:FireServer("save", slot)
		end)
		return
	end
	if naming == slot then
		local field = box(card, "New name, then Enter", info.Name, UDim2.fromOffset(10, 8), UDim2.new(1, -20, 0, 30), function(text)
			naming = nil
			action:FireServer("rename", slot, text)
			render()
		end)
		task.defer(function()
			field:CaptureFocus()
		end)
	else
		Kit.label({ Text = info.Name, TextSize = 15, Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -24, 0, 20), TextTruncate = Enum.TextTruncate.AtEnd }, card)
		Kit.label({ Text = info.Structure .. " buildings and fences  ·  " .. info.Furniture .. " decor", TextSize = 12, TextColor3 = Theme.Colors.Muted, Position = UDim2.fromOffset(12, 26), Size = UDim2.new(1, -24, 0, 18) }, card)
	end
	local list = { { "Show", "primary", function()
		picked, code = {}, nil
		show(slot)
	end } } :: { any }
	if slot ~= "auto" then
		table.insert(list, { if asking == "save" .. slot then "Replace?" else "Save", "dark", function()
			ask("save" .. slot, function()
				action:FireServer("save", slot, nil, true)
			end)
		end })
		table.insert(list, { "Name", "dark", function()
			naming = if naming == slot then nil else slot
			render()
		end })
	else
		table.insert(list, { "Keep in 3", "dark", function()
			ask("copyauto", function()
				action:FireServer("copy", "auto", "3", true)
			end)
		end })
	end
	table.insert(list, { "Code", "dark", function()
		action:FireServer("code", slot)
	end })
	table.insert(list, { if asking == "delete" .. slot then "Sure?" else "Delete", "ghost", function()
		ask("delete" .. slot, function()
			action:FireServer("delete", slot, true)
		end)
	end })
	for index, entry in list do
		button(card, entry[1], entry[2], UDim2.new(1 / #list, -6, 0, 32), UDim2.new((index - 1) / #list, if index == 1 then 8 else 5, 0, 52), entry[3])
	end
end

local function planView(shown: any)
	local info = LayoutPanel.State.Slots[shown.Slot]
	local head = Kit.make("Frame", { Size = UDim2.new(1, -6, 0, 66), BackgroundTransparency = 1 }, body)
	Kit.label({ Text = if info then info.Name else "Layout", TextSize = 16, Size = UDim2.new(1, -80, 0, 24) }, head)
	button(head, "Back", "dark", UDim2.fromOffset(70, 28), UDim2.new(1, -72, 0, 0), function()
		LayoutPanel.Shown = nil
		picked = {}
		clearGhosts()
		render()
	end)
	for index, entry in MODES do
		button(head, entry[2], if mode == entry[1] and next(picked) == nil then "primary" else "dark", UDim2.new(1 / 3, -4, 0, 30), UDim2.new((index - 1) / 3, 2, 0, 34), function()
			mode, picked = entry[1], {}
			show(shown.Slot)
		end)
	end
	for order, group in groups(shown) do
		local kit = Kits.ByKey[group.Kit]
		local item = Registry.ById[kit.Item]
		local can = group.State == "Affordable" or group.State == "Money"
		local on = picked[group.Kit] == true
		local row = Kit.make("TextButton", { Size = UDim2.new(1, -6, 0, 46), BackgroundColor3 = if on then Theme.Colors.PanelLighter else Theme.Colors.PanelLight, BackgroundTransparency = 0.25, AutoButtonColor = false, Text = "", LayoutOrder = order }, body)
		Kit.corner(row, 9)
		Kit.stroke(row, COLORS[group.State], if on then 2 else 1, if on then 0 else 0.55)
		Kit.icon({ Icon = Icons.Of(item), Position = UDim2.fromOffset(5, 5), Size = UDim2.fromOffset(36, 36) }, row)
		Kit.label({ Text = item.Name .. "  ×" .. #group.Pieces, TextSize = 13, Position = UDim2.fromOffset(48, 4), Size = UDim2.new(1, -112, 0, 20), TextTruncate = Enum.TextTruncate.AtEnd }, row)
		Kit.label({ Text = if group.Reason and group.State == "Blocked" then group.Reason else WORDS[group.State], TextSize = 12, TextColor3 = COLORS[group.State], Position = UDim2.fromOffset(48, 23), Size = UDim2.new(1, -112, 0, 18), TextTruncate = Enum.TextTruncate.AtEnd }, row)
		if group.Cost > 0 and can then
			Kit.label({ Text = Format.Money(group.Cost), TextSize = 13, TextColor3 = Theme.Colors.Money, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(70, 20) }, row)
		end
		row.Activated:Connect(function()
			if can then
				picked[group.Kit] = if on then nil else true
				show(shown.Slot)
			end
		end)
	end
end

render = function()
	if not panel then
		return
	end
	for _, child in body:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	for _, child in footer:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local shown = LayoutPanel.Shown
	if shown then
		planView(shown)
		local count = #shown.Pieces
		local text = if count == 0 then "Nothing to build" elseif asking == "build" then "Press again to pay " .. Format.Money(shown.Cost) else "Build " .. count .. "  ·  " .. Format.Money(shown.Cost)
		button(footer, text, "primary", UDim2.new(1, 0, 0, 44), UDim2.new(), function()
			ask("build", function()
				action:FireServer("build", shown.Slot, shown.Mode, picks(), shown.Cost, count, HttpService:GenerateGUID(false))
			end)
		end, count > 0)
	else
		for order, slot in SLOTS do
			slotCard(slot, order)
		end
		if code then
			box(footer, "", code, UDim2.new(), UDim2.new(1, 0, 0, 36), function() end)
		else
			box(footer, "Paste a layout code, then Enter", "", UDim2.new(), UDim2.new(1, 0, 0, 36), function(text)
				for _, slot in { "1", "2", "3" } do
					if not LayoutPanel.State.Slots[slot] then
						action:FireServer("import", slot, text)
						return
					end
				end
				action:FireServer("import", "3", text) -- the server says that the slot is taken
			end)
		end
	end
end

function LayoutPanel.IsOpen(): boolean
	return panel ~= nil and panel.Visible
end

function LayoutPanel.Close()
	if panel then
		panel.Visible = false
	end
	LayoutPanel.Shown, picked, asking, naming, code = nil, {}, nil, nil, nil
	clearGhosts()
end

function LayoutPanel.Open()
	panel.Visible = true
	render()
	action:FireServer("sync")
end

-- gui: the screen of Build Mode. frame() = the middle of the plot.
function LayoutPanel.Mount(gui: Instance, frame: () -> CFrame?)
	land = frame
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	action = remotes:WaitForChild("LayoutAction") :: RemoteEvent
	panel = Kit.panel({ Name = "Layouts", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 12, 0.5, 20), Size = UDim2.fromOffset(340, 520), Visible = false, Active = true, ZIndex = 3 }, gui)
	Kit.autoScale(panel)
	Kit.title({ Text = "Layouts", TextSize = 20, Position = UDim2.fromOffset(16, 8), Size = UDim2.new(1, -80, 0, 30) }, panel)
	body = Kit.make("ScrollingFrame", {
		BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
		Position = UDim2.fromOffset(12, 44), Size = UDim2.new(1, -20, 1, -108),
	}, panel)
	Kit.list(body, 7)
	footer = Kit.make("Frame", { BackgroundTransparency = 1, Position = UDim2.new(0, 12, 1, -56), Size = UDim2.new(1, -24, 0, 46) }, panel);
	(remotes:WaitForChild("LayoutState") :: RemoteEvent).OnClientEvent:Connect(function(state: any)
		LayoutPanel.State = state
		if not panel.Visible then
			return -- an answer that comes after the window was closed must not put ghosts back on the land
		end
		if state.Show then
			LayoutPanel.Shown = state.Show
			drawGhosts()
		elseif state.Built and LayoutPanel.Shown then
			show(LayoutPanel.Shown.Slot)
		end
		code = state.Code
		render()
	end)
end

return LayoutPanel
