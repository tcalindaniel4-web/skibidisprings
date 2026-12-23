--!strict
-- Station: the window of whatever stands on your plot: Grow Stations, machines, Counting Stations and storage.
-- The server opens it (OpenStation) and sends the state again after every change (StationState). Times are
-- counted on here between two answers; every button is checked again on the server.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared.Format)
local Icons = require(Shared.Icons)
local Kits = require(Shared.Kits)
local Registry = require(Shared.Items.Registry)
local Bag = require(Shared.Items.Bag)
local Rules = require(Shared.Rules)
local BuildMode = require(script.Parent.BuildMode)
local Kit = require(script.Parent.Kit)
local Theme = require(script.Parent.Theme)
local Toasts = require(script.Parent.Toasts)

local Station = {}

local player = Players.LocalPlayer
local window: Kit.Window
local action: RemoteEvent
local state: any = nil
local received = 0
local clocks: { () -> () } = {} -- texts and bars that move between two answers
local amount = 1 -- part of the possible Dirty Cash for the next batch
local shownKey: string? = nil

local function send(name: string, ...: any)
	action:FireServer(name, state.Key, ...)
end
local function id(): string
	return HttpService:GenerateGUID(false)
end
local function clock(): number
	return state.Clock + os.clock() - received
end

function Station.Time(seconds: number): string
	local left = math.max(0, math.ceil(seconds))
	if left >= 3600 then
		return string.format("%d h %02d min", left // 3600, left % 3600 // 60)
	end
	return string.format("%d:%02d", left // 60, left % 60)
end
local time = Station.Time

-- ------------------------------------------------------------------ small parts

local function text(parent: Instance, words: string, size: number, color: Color3?, order: number?, height: number?): TextLabel
	return Kit.label({ Text = words, TextSize = size, TextColor3 = color or Theme.Colors.Text, TextWrapped = true, LayoutOrder = order or 0, Size = UDim2.new(1, 0, 0, height or size + 8) }, parent)
end

local function heading(parent: Instance, words: string, order: number?): TextLabel
	return text(parent, string.upper(words), 14, Theme.Colors.Dim, order, 20)
end

local function column(parent: Instance, x: number, width: number, name: string): ScrollingFrame
	local frame = Kit.make("ScrollingFrame", {
		Name = name, Position = UDim2.new(x, 0, 0, 0), Size = UDim2.new(width, -10, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0,
		ScrollBarThickness = 4, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, parent)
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

local function button(parent: Instance, words: string, primary: boolean, enabled: boolean, click: () -> (), size: UDim2, position: UDim2?): TextButton
	local made = Kit.button({ Text = words, Style = if primary then "primary" else "dark", Size = size, TextSize = 15 }, parent)
	if position then
		made.Position = position
	end
	Kit.setEnabled(made, enabled)
	made.Activated:Connect(function()
		if made.Active then
			Kit.setEnabled(made, false)
			task.delay(0.6, function()
				if made.Parent then
					Kit.setEnabled(made, enabled)
				end
			end)
			click()
		end
	end)
	return made
end

local function picture(parent: Instance, item: any, x: number, y: number, size: number)
	Kit.icon({ Icon = Icons.Of(item), Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(size, size) }, parent)
end

local function bar(parent: Instance, y: number, color: Color3): Frame
	local back = Kit.make("Frame", { Position = UDim2.new(0, 12, 0, y), Size = UDim2.new(1, -24, 0, 10), BackgroundColor3 = Theme.Colors.Slot, BorderSizePixel = 0 }, parent)
	Kit.corner(back, 5)
	local fill = Kit.make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = color, BorderSizePixel = 0 }, back)
	Kit.corner(fill, 5)
	return fill
end

local function list(goods: { [string]: number }): string
	local words = {}
	for item, count in goods do
		table.insert(words, count .. "× " .. Registry.ById[item].Name)
	end
	table.sort(words)
	return table.concat(words, ", ")
end

-- ------------------------------------------------------------------ parts every station has

local function upgradeCard(parent: Instance, order: number)
	local quote = state.Upgrade
	if not quote.To then
		return
	end
	heading(parent, "Next stage", order)
	local frame = card(parent, 126, order + 1)
	Kit.label({ Text = quote.Name, TextSize = 16, Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -24, 0, 22), TextTruncate = Enum.TextTruncate.AtEnd }, frame)
	local need = {}
	for name, count in quote.Need do
		table.insert(need, string.format("%s %d/%d", BuildMode.Materials[name] or name, math.min(state.Materials[name] or 0, count), count))
	end
	table.sort(need)
	Kit.label({ Text = Format.Money(quote.Cost) .. (if #need > 0 then "  ·  " .. table.concat(need, "  ·  ") else "") .. "  ·  " .. time(quote.Minutes * 60), TextSize = 13, TextColor3 = Theme.Colors.Money, TextWrapped = true, Position = UDim2.fromOffset(12, 28), Size = UDim2.new(1, -24, 0, 34) }, frame)
	if not quote.Ok then
		Kit.label({ Text = if quote.Why == "Level" then "Needs Settlement level " .. quote.Level else quote.Reason, TextSize = 13, TextColor3 = Theme.Colors.RedLight, Position = UDim2.fromOffset(12, 88), Size = UDim2.new(1, -150, 0, 20), TextWrapped = true }, frame)
	end
	button(frame, "Upgrade", true, quote.Ok, function()
		send("upgrade", quote.Cost, id())
	end, UDim2.fromOffset(120, 38), UDim2.new(1, -130, 1, -46))
end

local function moduleCards(parent: Instance, order: number)
	if #state.Modules == 0 then
		return
	end
	heading(parent, "Modules", order)
	for index, module in state.Modules do
		local item = Registry.ById[module.Id]
		local frame = card(parent, 58, order + index)
		picture(frame, item, 8, 8, 42)
		Kit.label({ Text = item.Name, TextSize = 14, TextWrapped = true, Position = UDim2.fromOffset(58, 4), Size = UDim2.new(1, -170, 0, 34), TextYAlignment = Enum.TextYAlignment.Top }, frame)
		Kit.label({ Text = if module.Installed then "Installed" elseif state.Land < module.Level then "Settlement level " .. module.Level else "In storage: " .. module.Owned, TextSize = 12, TextColor3 = if module.Installed then Theme.Colors.Success else Theme.Colors.Dim, Position = UDim2.fromOffset(58, 38), Size = UDim2.new(1, -170, 0, 16) }, frame)
		if not module.Installed then
			button(frame, "Install", false, module.Owned > 0 and state.Land >= module.Level, function()
				send("install", module.Id)
			end, UDim2.fromOffset(96, 36), UDim2.new(1, -104, 0.5, -18))
		end
	end
end

-- ------------------------------------------------------------------ Grow Station

local function farm(body: Frame)
	local plant = state.Entry.P
	local left = column(body, 0, 0.36, "Plant")
	heading(left, "Growing", 1)
	local frame = card(left, 214, 2)
	if plant then
		local item = Registry.ById[plant.S]
		picture(frame, item, 12, 12, 64)
		Kit.label({ Text = item.Name, TextSize = 16, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(86, 12), Size = UDim2.new(1, -96, 0, 42) }, frame)
		Kit.label({ Text = plant.H .. " harvests left", TextSize = 14, TextColor3 = Theme.Colors.Muted, Position = UDim2.fromOffset(86, 54), Size = UDim2.new(1, -96, 0, 20) }, frame)
		local fill = bar(frame, 88, Theme.Colors.Success)
		local label = Kit.label({ TextSize = 14, Position = UDim2.fromOffset(12, 100), Size = UDim2.new(1, -24, 0, 22) }, frame)
		table.insert(clocks, function()
			local share = if plant.H > 0 then math.clamp((clock() - plant.A) / math.max(plant.G, 1), 0, 1) else 1
			fill.Size = UDim2.fromScale(share, 1)
			label.Text = if plant.H <= 0 then "Finished. Collect the jars." elseif #plant.V >= state.Rack and share >= 1 then "Ripe. The rack is full." else "Next harvest in " .. time(plant.A + plant.G - clock())
		end)
		local jars = 0
		for _, harvest in plant.V do
			jars += harvest.N + (if harvest.M then 1 else 0)
		end
		Kit.label({ Text = "Rack: " .. #plant.V .. " / " .. state.Rack .. " harvests  ·  " .. jars .. " jars", TextSize = 14, TextColor3 = Theme.Colors.Muted, Position = UDim2.fromOffset(12, 122), Size = UDim2.new(1, -24, 0, 20) }, frame)
		button(frame, "Collect", true, #plant.V > 0, function()
			send("collect")
		end, UDim2.new(0.5, -16, 0, 42), UDim2.new(0, 12, 1, -54))
		if plant.H > 0 then
			button(frame, "Mix (" .. state.Mix .. ")", false, state.Mix > 0 and not plant.B, function()
				send("boost")
			end, UDim2.new(0.5, -16, 0, 42), UDim2.new(0.5, 4, 1, -54))
		end
		if #plant.V == 0 then
			local sure = false
			local remove: TextButton
			remove = button(left, "Remove plant", false, true, function()
				if sure then
					send("clear")
				else
					sure = true
					remove.Text = "The sprout will be lost. Sure?"
				end
			end, UDim2.new(1, 0, 0, 38))
			remove.LayoutOrder = 3
		end
	else
		Kit.label({ Text = "This station is empty.\nCarry a sprout here or pick one from your plot storage.", TextSize = 15, TextColor3 = Theme.Colors.Muted, TextWrapped = true, Position = UDim2.fromOffset(16, 0), Size = UDim2.new(1, -32, 1, 0) }, frame)
	end
	text(left, "Room in the Cold Lockers: " .. state.Room .. " jars", 14, Theme.Colors.Muted, 4)
	if not plant then
		heading(left, "Sprouts", 5)
		if #state.Sprouts == 0 then
			text(left, "You have no sprouts here.", 14, Theme.Colors.Dim, 6)
		end
		for index, sprout in state.Sprouts do
			local item = Registry.ById[sprout.Id]
			local fits = item.Sprout.Tier <= Rules.Farm.Tiers[math.clamp(Kits.ByKey[state.Kit].Stage, 1, 5)]
			local row = card(left, 62, 6 + index)
			picture(row, item, 8, 8, 46)
			Kit.label({ Text = item.Name, TextSize = 14, TextWrapped = true, Position = UDim2.fromOffset(62, 4), Size = UDim2.new(1, -160, 0, 34) }, row)
			Kit.label({ Text = if not fits then "Needs a better station" else item.Sprout.Harvests .. " × " .. item.Sprout.Minutes .. " min", TextSize = 12, TextColor3 = if fits then Theme.Colors.Dim else Theme.Colors.RedLight, Position = UDim2.fromOffset(62, 40), Size = UDim2.new(1, -160, 0, 16) }, row)
			button(row, if sprout.Held then "Plant" else "Plant x" .. sprout.Count, true, fits, function()
				send("plant", sprout.Id)
			end, UDim2.fromOffset(88, 38), UDim2.new(1, -96, 0.5, -19))
		end
	end

	local middle = column(body, 0.36, 0.36, "Tracks")
	heading(middle, "Upgrades", 1)
	local order = 1
	for _, name in { "lamp", "pot", "fertilizer", "antenna", "rack" } do
		order += 1
		local rule = (Rules.Tracks :: any)[name]
		local track = state.Tracks[name]
		local row = card(middle, 78, order)
		picture(row, Registry.ById[rule.Item], 8, 8, 40)
		Kit.label({ Text = rule.Name, TextSize = 15, Position = UDim2.fromOffset(56, 4), Size = UDim2.new(1, -66, 0, 20) }, row)
		local value = if string.find(rule.Text, "%%%%") then math.floor(track.Now * 100 + 0.5) else math.floor(track.Now + 1e-6)
		Kit.label({ Text = string.format(rule.Text, value), TextSize = 13, TextColor3 = Theme.Colors.Muted, Position = UDim2.fromOffset(56, 24), Size = UDim2.new(1, -66, 0, 18) }, row)
		for step = 1, Rules.TrackSteps do
			local pip = Kit.make("Frame", { Position = UDim2.new(0, 10 + (step - 1) * 13, 0, 58), Size = UDim2.fromOffset(10, 8), BackgroundColor3 = if step <= track.Step then Theme.Colors.Success else Theme.Colors.Slot, BorderSizePixel = 0 }, row)
			Kit.corner(pip, 3)
		end
		if track.Cost then
			local money = (player:GetAttribute("Money") :: number?) or 0
			local ok = state.Land >= track.Level and money >= track.Cost and (not track.Pack or track.Packs > 0)
			local made = button(row, if state.Land < track.Level then "Level " .. track.Level else Format.Money(track.Cost), true, ok, function()
				send("track", name, track.Cost, id())
			end, UDim2.fromOffset(112, 34), UDim2.new(1, -120, 1, -40))
			made.TextSize = 14
			if track.Pack then
				Kit.label({ Text = "+ 1 pack (" .. track.Packs .. ")", TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = if track.Packs > 0 then Theme.Colors.Success else Theme.Colors.RedLight, Position = UDim2.new(1, -140, 0, 6), Size = UDim2.fromOffset(130, 16) }, row)
			end
		else
			Kit.label({ Text = "MAX", FontFace = Theme.Fonts.Black, TextSize = 16, TextColor3 = Theme.Colors.Gold, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.new(1, -90, 1, -34), Size = UDim2.fromOffset(78, 22) }, row)
		end
	end

	local right = column(body, 0.72, 0.28, "More")
	upgradeCard(right, 1)
	moduleCards(right, 10)
end

-- ------------------------------------------------------------------ machines

local function works(body: Frame)
	local left = column(body, 0, 0.62, "Recipes")
	heading(left, "Recipes", 1)
	for index, recipe in state.Recipes do
		local out = if recipe.Loot then Registry.ById[recipe.Loot] else Registry.ById[(next(recipe.Out))]
		local row = card(left, 96, index + 1)
		picture(row, out, 10, 12, 60)
		local title = if recipe.Loot then "Process " .. out.Name else out.Name .. (if recipe.Out[out.Id] > 1 then "  ×" .. recipe.Out[out.Id] else "")
		Kit.label({ Text = title, TextSize = 16, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(80, 6), Size = UDim2.new(1, -90, 0, 22) }, row)
		local needs = {}
		for item, count in recipe.In do
			table.insert(needs, string.format("%s %d/%d", Registry.ById[item].Name, math.min(recipe.Have[item], count), count))
		end
		table.sort(needs)
		Kit.label({ Text = table.concat(needs, "  ·  "), TextSize = 13, TextColor3 = Theme.Colors.Muted, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(80, 28), Size = UDim2.new(1, -210, 0, 36) }, row)
		Kit.label({ Text = time(recipe.Seconds) .. (if recipe.Ok then "" else "  ·  " .. recipe.Reason), TextSize = 13, TextColor3 = if recipe.Ok then Theme.Colors.Dim else Theme.Colors.RedLight, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(80, 68), Size = UDim2.new(1, -210, 0, 18) }, row)
		button(row, "Start", true, recipe.Ok, function()
			send("work", recipe.Id, id())
		end, UDim2.fromOffset(110, 42), UDim2.new(1, -120, 1, -52))
	end

	local right = column(body, 0.62, 0.38, "Work")
	heading(right, "At work", 1)
	local jobs = state.Entry.J or {}
	if #jobs == 0 then
		text(right, "The machine is waiting.", 14, Theme.Colors.Dim, 2)
	end
	for index, job in jobs do
		local row = card(right, 58, 1 + index)
		local words = ""
		for _, recipe in state.Recipes do
			if recipe.Id == job.R then
				words = if recipe.Loot then "Processing " .. Registry.ById[recipe.Loot].Name else list(recipe.Out)
				local fill = bar(row, 38, Theme.Colors.Cyan)
				table.insert(clocks, function()
					fill.Size = UDim2.fromScale(math.clamp(1 - (job.T - clock()) / math.max(recipe.Seconds, 1), 0, 1), 1)
				end)
			end
		end
		local label = Kit.label({ TextSize = 14, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(12, 8), Size = UDim2.new(1, -24, 0, 22) }, row)
		table.insert(clocks, function()
			label.Text = time(job.T - clock()) .. "  ·  " .. words
		end)
	end
	heading(right, "Finished", 20)
	local tray = state.Entry.O
	if tray and next(tray) then
		local row = card(right, 104, 21)
		Kit.label({ Text = list(tray), TextSize = 14, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(12, 8), Size = UDim2.new(1, -24, 0, 44) }, row)
		button(row, "Take", true, true, function()
			send("take")
		end, UDim2.new(1, -24, 0, 38), UDim2.new(0, 12, 1, -46))
	else
		text(right, "Nothing is finished yet.", 14, Theme.Colors.Dim, 21)
	end
	upgradeCard(right, 30)
	moduleCards(right, 40)
end

-- ------------------------------------------------------------------ Counting Station

local function counting(body: Frame)
	local station = state.Station
	local left = column(body, 0, 0.5, "Batch")
	heading(left, "New batch", 1)
	local most = if station then math.min(state.Dirty, station.Cap) else 0
	local value = math.floor(most * amount)
	local frame = card(left, 214, 2)
	Kit.label({ Text = "Dirty Cash you have", TextSize = 14, TextColor3 = Theme.Colors.Muted, Position = UDim2.fromOffset(14, 10), Size = UDim2.new(1, -28, 0, 18) }, frame)
	Kit.label({ Text = Format.Money(state.Dirty), FontFace = Theme.Fonts.Black, TextSize = 24, TextColor3 = Theme.Colors.Sunset, Position = UDim2.fromOffset(14, 28), Size = UDim2.new(1, -28, 0, 30) }, frame)
	for index, share in { 0.25, 0.5, 0.75, 1 } do
		local made = button(frame, share * 100 .. "%", amount == share, most > 0, function()
			amount = share
			Station.Show()
		end, UDim2.new(0.25, -12, 0, 34), UDim2.new(0.25 * (index - 1), 12, 0, 68))
		made.TextSize = 14
	end
	if station and value > 0 then
		local fee = math.ceil(value * station.Fee - 1e-6)
		local seconds = math.max(Rules.Counting.MinMinutes * 60, math.ceil(station.Seconds * value / station.Cap))
		Kit.label({ Text = string.format("%s in  ·  fee %s  ·  %s", Format.Money(value), Format.Money(fee), time(seconds)), TextSize = 14, TextColor3 = Theme.Colors.Muted, Position = UDim2.fromOffset(14, 110), Size = UDim2.new(1, -28, 0, 20) }, frame)
		Kit.label({ Text = "You get " .. Format.Money(value - fee), FontFace = Theme.Fonts.Black, TextSize = 20, TextColor3 = Theme.Colors.Money, Position = UDim2.fromOffset(14, 130), Size = UDim2.new(1, -28, 0, 28) }, frame)
	else
		Kit.label({ Text = "Bring Dirty Cash from the city. It cannot be spent before it is counted.", TextSize = 14, TextWrapped = true, TextColor3 = Theme.Colors.Dim, Position = UDim2.fromOffset(14, 110), Size = UDim2.new(1, -28, 0, 44) }, frame)
	end
	local batches = state.Entry.B or {}
	button(frame, "Start counting", true, station ~= nil and value > 0 and #batches < station.Slots, function()
		send("count", value, id())
	end, UDim2.new(1, -28, 0, 40), UDim2.new(0, 14, 1, -48))
	if station then
		text(left, string.format("Up to %s per batch  ·  %.1f%% fee  ·  %s for a full batch", Format.Money(station.Cap), station.Fee * 100, time(station.Seconds)), 14, Theme.Colors.Muted, 3, 40)
	end

	local right = column(body, 0.5, 0.5, "Machine")
	heading(right, "In the machine", 1)
	if #batches == 0 then
		text(right, "Nothing is being counted.", 14, Theme.Colors.Dim, 2)
	end
	local ready = 0
	for index, batch in batches do
		local row = card(right, 58, 1 + index)
		local label = Kit.label({ TextSize = 14, Position = UDim2.fromOffset(12, 8), Size = UDim2.new(1, -24, 0, 22) }, row)
		local fill = bar(row, 38, Theme.Colors.Money)
		if batch.L <= 0 then
			ready += batch.A - batch.F
		end
		table.insert(clocks, function()
			local left_ = math.max(0, batch.L - (os.clock() - received))
			label.Text = Format.Money(batch.A) .. "  ·  " .. (if left_ > 0 then time(left_) else "counted")
			fill.Size = UDim2.fromScale(1 - left_ / math.max(batch.S, 1), 1)
		end)
	end
	local take = button(right, if ready > 0 then "Collect " .. Format.Money(ready) else "Collect", true, ready > 0, function()
		send("cash", id())
	end, UDim2.new(1, 0, 0, 42))
	take.LayoutOrder = 9
	upgradeCard(right, 10)
	moduleCards(right, 20)
end

-- ------------------------------------------------------------------ storage

local function storage(body: Frame)
	local worn = Bag.Loadout({ Loadout = state.Loadout })
	local function grid(x: number, width: number, name: string, title: string, goods: { [string]: number }, act: string)
		local side = column(body, x, width, name)
		heading(side, title, 1)
		local cells = Kit.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2 }, side)
		Kit.make("UIGridLayout", { CellSize = UDim2.fromOffset(82, 92), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder }, cells)
		local shown = 0
		for _, item in Registry.Items do
			local count = goods[item.Id] or 0
			if act == "deposit" then
				count -= Bag.Equipped(worn, item.Id)
			end
			if count > 0 then
				shown += 1
				local tile = Kit.make("TextButton", { Name = item.Id, BackgroundColor3 = Theme.Colors.Slot, BackgroundTransparency = 0.2, AutoButtonColor = false, Text = "", LayoutOrder = item.Index }, cells)
				Kit.corner(tile, 10)
				Kit.stroke(tile, item.Tint, 1.5, 0.5)
				picture(tile, item, 18, 4, 46)
				Kit.label({ Text = item.Name, TextSize = 11, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(3, 52), Size = UDim2.new(1, -6, 0, 38), TextYAlignment = Enum.TextYAlignment.Top }, tile)
				Kit.label({ Text = "x" .. count, FontFace = Theme.Fonts.BlackUpright, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.new(1, -50, 0, 3), Size = UDim2.fromOffset(44, 16) }, tile)
				tile.Activated:Connect(function()
					send(act, item.Id, math.min(count, math.max(item.Stack, 1)))
				end)
			end
		end
		if shown == 0 then
			text(side, "Empty.", 14, Theme.Colors.Dim, 3)
		end
	end
	grid(0, 0.4, "Bag", "Your bag  ·  click to store", state.Inventory, "deposit")
	grid(0.4, 0.4, "Stash", "Plot storage  ·  " .. state.Used .. " / " .. state.Room .. " cells", state.Stash, "withdraw")
	local right = column(body, 0.8, 0.2, "More")
	heading(right, "Storage", 1)
	text(right, "All shelves, lockers and safes on your plot share one storage. Kits and jars have their own places.", 13, Theme.Colors.Muted, 2, 96)
	if state.Safe > 0 then
		text(right, state.Safe .. " cells are inside safes.", 13, Theme.Colors.Success, 3, 34)
	end
	upgradeCard(right, 4)
end

local function info(body: Frame)
	local left = column(body, 0, 0.5, "Info")
	text(left, Registry.ById[Kits.ByKey[state.Kit].Item].Text, 16, Theme.Colors.Muted, 1, 80)
	upgradeCard(left, 2)
	moduleCards(left, 10)
end

local VIEWS: { [string]: (Frame) -> () } = { farm = farm, works = works, counting = counting, storage = storage, info = info }

-- ------------------------------------------------------------------ the window

function Station.Show()
	if not state then
		return
	end
	local body = window.Body
	-- keep the place in the lists
	local places = {}
	for _, child in body:GetChildren() do
		if child:IsA("ScrollingFrame") and shownKey == state.Key then
			places[child.Name] = child.CanvasPosition
		end
		child:Destroy()
	end
	shownKey = state.Key
	table.clear(clocks)
	local title = window.Header:FindFirstChild("Title") :: TextLabel
	title.Text = Kit.upper(Registry.ById[Kits.ByKey[state.Kit].Item].Name)
	VIEWS[state.Kind](body)
	for name, place in places do
		local child = body:FindFirstChild(name)
		if child and child:IsA("ScrollingFrame") then
			task.defer(function()
				child.CanvasPosition = place
			end)
		end
	end
	for _, update in clocks do
		update()
	end
end

-- Everything but the running times. If only those changed, the window is not drawn again under the pointer.
local function signature(of: any): string
	local copy = table.clone(of)
	copy.Clock, copy.Now, copy.Result = nil, nil, nil
	copy.Entry = table.clone(of.Entry)
	if of.Entry.B then
		copy.Entry.B = table.clone(of.Entry.B)
		for index, batch in of.Entry.B do
			local row = table.clone(batch)
			row.L = if batch.L > 0 then 1 else 0
			copy.Entry.B[index] = row
		end
	end
	return HttpService:JSONEncode(copy)
end

local function got(result: any)
	if not result or not result.Ok then
		return
	end
	if result.Got then
		Toasts.Show("Collected: " .. list(result.Got), "success")
	elseif result.Pay and not result.Amount then
		Toasts.Show("+ " .. Format.Money(result.Pay), "money")
	end
end

function Station.Close()
	window.Close()
end

function Station.Mount()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	action = remotes:WaitForChild("StationAction") :: RemoteEvent
	window = Kit.window("Station", Theme.Colors.Cyan, Vector2.new(1080, 620))
	window.OnClose(function()
		action:FireServer("close")
		state = nil
	end);
	(remotes:WaitForChild("OpenStation") :: RemoteEvent).OnClientEvent:Connect(function(new: any)
		if new and not player.PlayerGui:GetAttribute("BuildMode") then
			state, received = new, os.clock()
			amount = 1
			shownKey = nil
			Station.Show()
			window.Open()
		end
	end);
	(remotes:WaitForChild("StationState") :: RemoteEvent).OnClientEvent:Connect(function(new: any)
		if not window.IsOpen() then
			return
		elseif not new then
			window.Close()
			return
		end
		got(new.Result)
		if state and state.Key == new.Key and signature(state) == signature(new) then
			state.Clock, received = new.Clock, os.clock()
			for index, batch in state.Entry.B or {} do
				batch.L = new.Entry.B[index].L
			end
		else
			state, received = new, os.clock()
			Station.Show()
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.25)
			if window.IsOpen() and state then
				for _, update in clocks do
					update()
				end
			end
		end
	end)
end

return Station
