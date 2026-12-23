--!strict
-- Desk: the window of people you deal with: a night buyer, the bank, the job board and the motel's counting machine. The server sends
-- the state (OpenDesk) and checks every request again (DeskAction).

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared.Format)
local Icons = require(Shared.Icons)
local Registry = require(Shared.Items.Registry)
local Rules = require(Shared.Rules)
local Kit = require(script.Parent.Kit)
local Parts = require(script.Parent.Parts)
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

local text, card, button = Parts.text, Parts.card, Parts.button

local function column(x: number, width: number, name: string): ScrollingFrame
	return Parts.column(window.Body, x, width, name)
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
	text(left, "Dirty Cash is not accepted here. Count it at the motel or at your base first.", 13, Theme.Colors.Dim, 6, 36)
	text(right, "LAST TRANSACTIONS", 14, Theme.Colors.Dim, 0)
	for index, entry in state.Log do
		text(right, entry.K .. "  " .. Format.Money(entry.A), 14, if entry.K == "Deposit" then Theme.Colors.Text else Theme.Colors.Muted, index)
	end
	if #state.Log == 0 then
		text(right, "Nothing yet.", 14, Theme.Colors.Muted, 1)
	end
end

-- Counting machine at the motel ---------------------------------------------------------
local share = 1
local function clock(seconds: number): string
	return string.format("%d:%02d", seconds // 60, math.floor(seconds % 60))
end

local function count(state: any)
	local left, right = column(0, 0.5, "Batch"), column(0.5, 0.5, "Machine")
	local station, batches = state.Station, state.Batches
	local value = math.floor(math.min(state.Dirty, station.Cap) * share)
	text(left, "DIRTY CASH YOU HAVE", 14, Theme.Colors.Dim, 0)
	text(left, Format.Money(state.Dirty), 30, Theme.Colors.Sunset, 1, 38).FontFace = Theme.Fonts.Black
	local frame = card(left, 170, 2)
	for step, part in { 0.25, 0.5, 1 } do
		button(frame, if part == 1 then "All" else percent(part), part == share, state.Dirty > 0, UDim2.new(1 / 3, -14, 0, 36), UDim2.new((step - 1) / 3, 9, 0, 12), function()
			share = part
			render()
		end)
	end
	local seconds = math.max(Rules.Counting.MinMinutes * 60, math.ceil(station.Seconds * value / station.Cap))
	local fee = math.ceil(value * station.Fee - 1e-6)
	Kit.label({ Text = if value > 0 then Format.Money(value) .. " in  ·  fee " .. Format.Money(fee) .. "  ·  " .. clock(seconds) .. " min" else "Bring Dirty Cash from the city.", TextSize = 14, TextColor3 = Theme.Colors.Muted, Position = UDim2.fromOffset(14, 58), Size = UDim2.new(1, -28, 0, 20) }, frame)
	Kit.label({ Text = "You get " .. Format.Money(value - fee), FontFace = Theme.Fonts.Black, TextSize = 20, TextColor3 = Theme.Colors.Money, Position = UDim2.fromOffset(14, 80), Size = UDim2.new(1, -28, 0, 28) }, frame)
	button(frame, "Start counting", true, value > 0 and #batches < station.Slots, UDim2.new(1, -28, 0, 40), UDim2.fromOffset(14, 118), function()
		action:FireServer("count", value, id())
	end)
	text(left, string.format("Up to %s per batch  ·  %s fee. A Counting Station on your own plot takes more and costs less.", Format.Money(station.Cap), percent(station.Fee)), 13, Theme.Colors.Dim, 3, 40)
	text(right, "IN THE MACHINE", 14, Theme.Colors.Dim, 0)
	if #batches == 0 then
		text(right, "Nothing is being counted. It keeps running while you are out at night, and waits during the Day Shift.", 14, Theme.Colors.Muted, 1, 56)
	end
	local ready, began, asked = 0, os.clock(), false
	for index, batch in batches do
		local row = card(right, 58, index)
		local line = Kit.label({ Text = Format.Money(batch.A - batch.F) .. " ready", TextSize = 16, Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -28, 1, 0) }, row)
		if batch.L <= 0 then
			ready += batch.A - batch.F
		else
			table.insert(clocks, function()
				local rest = batch.L - (os.clock() - began)
				line.Text = Format.Money(batch.A) .. "  ·  " .. clock(math.max(0, rest)) .. " left"
				if rest < -2 and not asked then
					asked = true
					action:FireServer("sync")
				end
			end)
		end
	end
	if #batches > 0 then
		local holder = Kit.make("Frame", { Size = UDim2.new(1, 0, 0, 46), BackgroundTransparency = 1, LayoutOrder = 9 }, right)
		button(holder, "Collect " .. Format.Money(ready), true, ready > 0, UDim2.new(1, 0, 0, 44), nil, function()
			action:FireServer("collect", id())
		end)
	end
end

-- Jobs -------------------------------------------------------------------------------
local function jobs(state: any)
	local body = column(0, 1, "Jobs")
	local need = Rules.Jobs.XP[state.Level + 1]
	text(body, "Job level " .. state.Level .. (if need then "  ·  " .. state.XP .. " / " .. need .. " XP" else "  ·  highest level") .. "  ·  +" .. percent(Rules.Jobs.LevelBonus * (state.Level - 1)) .. " pay" .. (if (state.Fish or 0) > 0 then "  ·  fishing log " .. state.Fish .. " / " .. #Rules.Jobs.Fish else ""), 16, Theme.Colors.Text, 0, 26)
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

-- Repair -----------------------------------------------------------------------------
local function repair(state: any)
	local body = column(0, 1, "Repair")
	text(body, state.Text, 22, Theme.Colors.Text, 0, 40)
	text(body, "Which part helps?  ·  " .. Format.Money(state.Pay) .. " for this car, a wrong part costs " .. percent(Rules.Jobs.Wrong), 15, Theme.Colors.Muted, 1, 28)
	for index, part in state.Parts do
		local holder = Kit.make("Frame", { Size = UDim2.new(1, 0, 0, 58), BackgroundTransparency = 1, LayoutOrder = index + 1 }, body)
		button(holder, if state.Tried[index] then part .. "  ·  not it" else part, false, not state.Tried[index], UDim2.new(1, 0, 0, 52), nil, function()
			action:FireServer("part", index)
		end)
	end
end

local VIEWS = { Sell = { "Night Buyer", sell }, Bank = { "Skibidi Springs Bank", bank }, Jobs = { "Day Jobs", jobs }, Repair = { "Repair", repair }, Count = { "Counting Station", count } } :: { [string]: { any } }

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
