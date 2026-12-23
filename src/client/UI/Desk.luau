--!strict
-- Desk: the window of people you deal with in the city: a night buyer, the bank and the job board. The server sends
-- the state (OpenDesk) and checks every request again (DeskAction).

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared.Format)
local Icons = require(Shared.Icons)
local Registry = require(Shared.Items.Registry)
local Rules = require(Shared.Rules)
local Kit = require(script.Parent.Kit)
local Theme = require(script.Parent.Theme)

local Desk = {}
Desk.State = nil :: any

local window: Kit.Window
local action: RemoteEvent
local basket: { [string]: number } = {}
local clocks: { () -> () } = {}

local function id(): string
	return HttpService:GenerateGUID(false)
end

local function text(parent: Instance, words: string, size: number, color: Color3?, order: number?, height: number?): TextLabel
	return Kit.label({ Text = words, TextSize = size, TextColor3 = color or Theme.Colors.Text, TextWrapped = true, LayoutOrder = order or 0, Size = UDim2.new(1, 0, 0, height or size + 8) }, parent)
end

local function column(x: number, width: number, name: string): ScrollingFrame
	local frame = Kit.make("ScrollingFrame", {
		Name = name, Position = UDim2.new(x, 0, 0, 0), Size = UDim2.new(width, -10, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0,
		ScrollBarThickness = 4, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, window.Body)
	Kit.list(frame, 7)
	Kit.make("UIPadding", { PaddingRight = UDim.new(0, 8), PaddingLeft = UDim.new(0, 2), PaddingTop = UDim.new(0, 2) }, frame)
	return frame
end

local function card(parent: Instance, height: number, order: number?): Frame
	local frame = Kit.make("Frame", { Size = UDim2.new(1, 0, 0, height), BackgroundColor3 = Theme.Colors.PanelLight, BackgroundTransparency = 0.25, BorderSizePixel = 0, LayoutOrder = order or 0 }, parent)
	Kit.corner(frame, 10)
	Kit.stroke(frame, Theme.Colors.Edge, 1, 0.75)
	return frame
end

local function button(parent: Instance, words: string, primary: boolean, enabled: boolean, size: UDim2, position: UDim2?, click: () -> ()): TextButton
	local made = Kit.button({ Text = words, Style = if primary then "primary" else "dark", Size = size, TextSize = 15 }, parent)
	if position then
		made.Position = position
	end
	Kit.setEnabled(made, enabled)
	made.Activated:Connect(function()
		if made.Active then
			click()
		end
	end)
	return made
end

local render: () -> ()

-- Buyer ------------------------------------------------------------------------------
local function percent(value: number): string
	return string.format("%d%%", math.floor(value * 100 + 0.5))
end

local function sell(state: any)
	local left, right = column(0, 0.56, "Goods"), column(0.56, 0.44, "Offer")
	text(left, "YOUR GOODS  ·  CLICK TO ADD", 14, Theme.Colors.Dim, 0)
	local ids = {}
	for key in state.Goods do
		table.insert(ids, key)
	end
	table.sort(ids, function(a, b)
		local x, y = state.Goods[a].Each * state.Goods[a].Count, state.Goods[b].Each * state.Goods[b].Count
		return if x == y then a < b else x > y
	end)
	if #ids == 0 then
		text(left, "Nothing in your bag is for sale. Worn gear and your Safe Patch stay with you.", 15, Theme.Colors.Muted, 1, 44)
	end
	for index, key in ids do
		local goods, item = state.Goods[key], Registry.ById[key]
		local chosen = basket[key] or 0
		local row = Kit.make("TextButton", { Name = key, Size = UDim2.new(1, 0, 0, 52), BackgroundColor3 = if chosen > 0 then Theme.Colors.PanelLighter else Theme.Colors.PanelLight, BackgroundTransparency = 0.2, AutoButtonColor = false, Text = "", LayoutOrder = index }, left)
		Kit.corner(row, 10)
		Kit.stroke(row, item.Tint, 1.2, if chosen > 0 then 0 else 0.65)
		Kit.icon({ Icon = Icons.Of(item), Position = UDim2.fromOffset(6, 4), Size = UDim2.fromOffset(44, 44) }, row)
		Kit.label({ Text = item.Name, TextSize = 14, Position = UDim2.fromOffset(58, 6), Size = UDim2.new(1, -160, 0, 20), TextTruncate = Enum.TextTruncate.AtEnd }, row)
		Kit.label({ Text = Format.Money(goods.Each) .. " each", TextSize = 13, TextColor3 = Theme.Colors.Money, Position = UDim2.fromOffset(58, 26), Size = UDim2.new(1, -160, 0, 18) }, row)
		Kit.label({ Text = chosen .. " / " .. goods.Count, FontFace = Theme.Fonts.BlackUpright, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(90, 24) }, row)
		row.Activated:Connect(function()
			basket[key] = if chosen >= goods.Count then nil else chosen + 1
			state.Quote = nil
			render()
		end)
	end

	text(right, "THIS BUYER PAYS", 14, Theme.Colors.Dim, 0)
	local parts = { percent(state.Base) .. " of the value" }
	if state.Bonus > 0 then
		table.insert(parts, "+" .. percent(state.Bonus) .. " " .. state.Name)
	end
	if state.Criminal > 0 then
		table.insert(parts, "+" .. percent(state.Criminal) .. " Criminal Level")
	end
	if state.Rebirth > 0 then
		table.insert(parts, "+" .. percent(state.Rebirth) .. " Rebirth")
	end
	text(right, table.concat(parts, "\n") .. "\nBonuses raise the share together.\nTools, gear and shop goods: " .. percent(Rules.Sales.Tool), 14, Theme.Colors.Muted, 1, 20 * (#parts + 2))
	local total, count = 0, 0
	for key, chosen in basket do
		if state.Goods[key] then
			total += state.Goods[key].Each * chosen
			count += chosen
		end
	end
	local offer = card(right, 126, 2)
	Kit.label({ Text = Format.Money(if state.Quote then state.Quote.Total else total), FontFace = Theme.Fonts.Black, TextSize = 28, TextColor3 = Theme.Colors.Money, Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -28, 0, 34) }, offer)
	local note = Kit.label({ Text = count .. (if count == 1 then " item" else " items") .. "  ·  paid in Dirty Cash", TextSize = 13, TextColor3 = Theme.Colors.Muted, Position = UDim2.fromOffset(14, 42), Size = UDim2.new(1, -28, 0, 20) }, offer)
	if state.Quote then
		local quote = state.Quote
		table.insert(clocks, function()
			note.Text = "Price holds for " .. math.max(0, quote.Until - os.time()) .. " s"
		end)
		button(offer, "Sell", true, true, UDim2.new(0.5, -20, 0, 42), UDim2.fromOffset(14, 72), function()
			action:FireServer("sell", quote.Id, id())
			basket = {}
		end)
		button(offer, "Change", false, true, UDim2.new(0.5, -20, 0, 42), UDim2.new(0.5, 6, 0, 72), function()
			state.Quote = nil
			render()
		end)
	else
		button(offer, "Ask for a price", true, count > 0, UDim2.new(0.64, -14, 0, 42), UDim2.fromOffset(14, 72), function()
			action:FireServer("quote", basket)
		end)
		button(offer, "All", false, #ids > 0, UDim2.new(0.36, -20, 0, 42), UDim2.new(0.64, 6, 0, 72), function()
			for key, goods in state.Goods do
				basket[key] = goods.Count
			end
			render()
		end)
	end
	text(right, "The cash lies on the counter until somebody takes it. Watch your back.", 13, Theme.Colors.Dim, 3, 36)
	text(right, "Dirty Cash you carry: " .. Format.Money(state.Dirty), 13, Theme.Colors.Muted, 4)
end

-- Bank -------------------------------------------------------------------------------
local function bank(state: any)
	local left, right = column(0, 0.5, "Account"), column(0.5, 0.5, "History")
	if not state.Bank then
		text(left, "Skibidi Springs Bank", 20, Theme.Colors.Text, 0, 28)
		text(left, "An account keeps clean cash safe from every robbery. It is free and opened once, at the desk, during the Day Shift.", 15, Theme.Colors.Muted, 1, 62)
		local holder = Kit.make("Frame", { Size = UDim2.new(1, 0, 0, 46), BackgroundTransparency = 1, LayoutOrder = 2 }, left)
		button(holder, "Open an account", true, not state.Atm and state.Mode == "Day", UDim2.fromOffset(220, 44), nil, function()
			action:FireServer("open")
		end)
		return
	end
	text(left, "ACCOUNT", 14, Theme.Colors.Dim, 0)
	text(left, Format.Money(state.Bank), 30, Theme.Colors.Money, 1, 38).FontFace = Theme.Fonts.Black
	text(left, "Clean cash with you: " .. Format.Money(state.Money), 14, Theme.Colors.Muted, 2)
	for index, side in { { "deposit", "Deposit", state.Money }, { "withdraw", "Withdraw", state.Bank } } do
		local frame = card(left, 92, 2 + index)
		Kit.label({ Text = side[2] :: string, TextSize = 16, Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -28, 0, 22) }, frame)
		for step, share in { 0.25, 0.5, 1 } do
			local amount = math.floor((side[3] :: number) * share)
			button(frame, if share == 1 then "All" else percent(share), step == 3, amount >= 1, UDim2.new(1 / 3, -14, 0, 38), UDim2.new((step - 1) / 3, 9, 0, 42), function()
				action:FireServer(side[1], amount, id())
			end)
		end
	end
	text(left, "Dirty Cash is not accepted here. Count it at your base first.", 13, Theme.Colors.Dim, 6, 36)
	text(right, "LAST TRANSACTIONS", 14, Theme.Colors.Dim, 0)
	for index, entry in state.Log do
		text(right, entry.K .. "  " .. Format.Money(entry.A), 14, if entry.K == "Deposit" then Theme.Colors.Text else Theme.Colors.Muted, index)
	end
	if #state.Log == 0 then
		text(right, "Nothing yet.", 14, Theme.Colors.Muted, 1)
	end
end

-- Jobs -------------------------------------------------------------------------------
local function jobs(state: any)
	local body = column(0, 1, "Jobs")
	local need = Rules.Jobs.XP[state.Level + 1]
	text(body, "Job level " .. state.Level .. (if need then "  ·  " .. state.XP .. " / " .. need .. " XP" else "  ·  highest level") .. "  ·  +" .. percent(Rules.Jobs.LevelBonus * (state.Level - 1)) .. " pay", 16, Theme.Colors.Text, 0, 26)
	for index, job in Rules.Jobs.List do
		local info = state.List[index]
		local locked = state.Level < job.Level
		local row = card(body, 74, index)
		Kit.label({ Text = job.Name, TextSize = 17, Position = UDim2.fromOffset(16, 8), Size = UDim2.new(1, -210, 0, 24), TextColor3 = if locked then Theme.Colors.Dim else Theme.Colors.Text }, row)
		Kit.label({ Text = job.Text, TextSize = 13, TextColor3 = Theme.Colors.Muted, Position = UDim2.fromOffset(16, 32), Size = UDim2.new(1, -210, 0, 34), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top }, row)
		local running = state.Active == job.Id
		local caption = if running then "Cancel" elseif locked then "Job level " .. job.Level elseif not info.Ready then "Closed today" else "Take the job"
		local made = button(row, caption, not running, running or (not locked and info.Ready and not state.Active), UDim2.fromOffset(170, 44), nil, function()
			action:FireServer(if running then "cancel" else "job", job.Id)
		end)
		made.AnchorPoint = Vector2.new(1, 0.5)
		made.Position = UDim2.new(1, -14, 0.5, 0)
	end
end

local VIEWS = { Sell = { "Night Buyer", sell }, Bank = { "Skibidi Springs Bank", bank }, Jobs = { "Day Jobs", jobs } } :: { [string]: { any } }

render = function()
	local state = Desk.State
	clocks = {}
	for _, child in window.Body:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local view = state and VIEWS[state.Kind]
	if view then
		local title = window.Header:FindFirstChild("Title") :: TextLabel
		title.Text = Kit.upper(state.Name or view[1])
		view[2](state)
	end
end

function Desk.Close()
	window.Close()
end

function Desk.Mount()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	action = remotes:WaitForChild("DeskAction") :: RemoteEvent
	window = Kit.window("🤝  Desk", Theme.Colors.Purple, Vector2.new(860, 520));
	(remotes:WaitForChild("OpenDesk") :: RemoteEvent).OnClientEvent:Connect(function(state: any)
		if not state then
			Desk.State = nil
			window.Close()
			return
		end
		if not Desk.State or Desk.State.Kind ~= state.Kind then
			basket = {}
		end
		for key, count in basket do
			local goods = state.Goods and state.Goods[key]
			basket[key] = if goods then math.min(count, goods.Count) else nil
		end
		Desk.State = state
		render()
		window.Open()
	end)
	window.OnClose(function()
		if Desk.State then
			Desk.State = nil
			action:FireServer("close")
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.25)
			for _, step in clocks do
				step()
			end
		end
	end)
end

return Desk
