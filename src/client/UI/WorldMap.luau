--!strict
-- WorldMap: the window an exit gate opens. One big card per destination; locked places show a
-- lock and what unlocks them. Skibidi Springs asks for the shift first (Day, Night as a criminal, Night
-- as police) and at night for the squad, Solo / Duo / Trio, which sets the starting Criminal level. (This is the flat version; the 3D world map comes later.)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Crew = require(script.Parent.Crew)
local Kit = require(script.Parent.Kit)
local Theme = require(script.Parent.Theme)

local WorldMap = {}

local DESTINATIONS = {
	{ Id = "Motel", Icon = "🏨", Color = Theme.Colors.Sunset, Text = "Your home base: Black Market and Title Office." },
	{ Id = "City", Icon = "🌆", Color = Theme.Colors.Pink, Text = "Rob homes, stores and banks. Open PvP." },
	{ Id = "Settlement", Icon = "🏡", Color = Theme.Colors.Success, Text = "Your base: farm, Aura Factory, defense." },
}

local SQUAD_MODES = {
	{ Id = "Solo", Icon = "👤", Color = Theme.Colors.Danger },
	{ Id = "Duo", Icon = "👤👤", Color = Theme.Colors.Purple },
	{ Id = "Trio", Icon = "👤👤👤", Color = Theme.Colors.Cyan },
}

local WINDOW = Vector2.new(780, 400)

local SHIFTS = {
	{ Id = "Day", Role = "Citizen", Icon = "☀️", Name = "Day Shift", Color = Theme.Colors.Sunset, Text = "Honest jobs, the bank and a quiet city. Nobody can hurt you or rob you." },
	{ Id = "Night", Role = "Criminal", Icon = "🌙", Name = "Night Shift", Color = Theme.Colors.Purple, Text = "Homes, shops, heists and buyers. Other players can take what you carry." },
	{ Id = "Night", Role = "Police", Icon = "🚓", Name = "SSPD Patrol", Color = Theme.Colors.Police, Text = "Answer alarms, arrest criminals and bring stolen cargo back." },
}

type OpenInfo = { Current: string?, SettlementUnlocked: boolean, City: any }

-- A white pill at the bottom of a card ("You are here", "Travel", what unlocks it...).
local function pill(parent: Instance): TextLabel
	local label = Kit.make("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -16),
		Size = UDim2.fromOffset(0, 30),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Color3.new(1, 1, 1),
		FontFace = Theme.Fonts.Black,
		TextSize = 15,
		TextColor3 = Theme.Colors.Ink,
		ZIndex = 4,
	}, parent)
	Kit.corner(label, 15)
	Kit.padding(label, 0, 14)
	Kit.stroke(label, Theme.Colors.Ink, 2, 0)
	return label
end

function WorldMap.Mount()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local openEvent = remotes:WaitForChild("OpenWorldMap") :: RemoteEvent
	local travel = remotes:WaitForChild("Travel") :: RemoteEvent

	local window = Kit.window("🗺️  World Map", Theme.Colors.Cyan, WINDOW)

	-- Step 1: destination cards ------------------------------------------------------
	local cards = Kit.make("Frame", {
		Name = "Destinations",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	}, window.Body)
	Kit.list(cards, 16, true, Enum.HorizontalAlignment.Center)

	-- Step 2: squad picker (after choosing Skibidi Springs) ----------------------------
	local squad = Kit.make("Frame", {
		Name = "Squad",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Visible = false,
	}, window.Body)
	local squadTitle = Kit.label({
		Text = "Night Shift  ·  your squad",
		FontFace = Theme.Fonts.Black,
		TextSize = 26,
		Size = UDim2.new(1, 0, 0, 30),
	}, squad)
	Kit.textStroke(squadTitle, 2)
	Kit.label({
		Text = "The smaller your squad, the higher your starting Criminal Level. Everybody who is ready comes along.",
		FontFace = Theme.Fonts.Bold,
		TextColor3 = Theme.Colors.Muted,
		TextSize = 15,
		TextWrapped = true,
		Position = UDim2.fromOffset(0, 32),
		Size = UDim2.new(1, 0, 0, 20),
	}, squad)
	local squadRow = Kit.make("Frame", {
		Position = UDim2.fromOffset(0, 62),
		Size = UDim2.new(1, 0, 0, 160),
		BackgroundTransparency = 1,
	}, squad)
	Kit.list(squadRow, 16, true, Enum.HorizontalAlignment.Center)

	local back = Kit.button({
		Text = "Back",
		Color = Theme.Colors.PanelLighter,
		Size = UDim2.fromOffset(150, 46),
		TextSize = Theme.TextSize.Body,
	}, squad)
	back.AnchorPoint = Vector2.new(0, 1)
	back.Position = UDim2.fromScale(0, 1)

	-- Step 2 of the city: which shift, and on which side ---------------------------------
	local shifts = Kit.make("Frame", { Name = "Shifts", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false }, window.Body)
	local shiftRow = Kit.make("Frame", { Size = UDim2.new(1, 0, 1, -58), BackgroundTransparency = 1 }, shifts)
	Kit.list(shiftRow, 16, true, Enum.HorizontalAlignment.Center)
	local home = Kit.button({ Text = "Back", Color = Theme.Colors.PanelLighter, Size = UDim2.fromOffset(150, 46), TextSize = Theme.TextSize.Body }, shifts)
	home.AnchorPoint = Vector2.new(0, 1)
	home.Position = UDim2.fromScale(0, 1)

	local function showStep(step: number)
		cards.Visible = step == 1
		shifts.Visible = step == 2
		squad.Visible = step == 3
	end
	back.Activated:Connect(function()
		showStep(2)
	end)
	home.Activated:Connect(function()
		showStep(1)
	end)

	local chosen = SHIFTS[2]
	local shiftRefreshers: { (any) -> () } = {}
	for index, shift in SHIFTS do
		local card = Kit.make("TextButton", {
			Name = shift.Role, Size = UDim2.new(1 / 3, -11, 1, 0), BackgroundColor3 = shift.Color, AutoButtonColor = false, Text = "", LayoutOrder = index,
		}, shiftRow)
		Kit.corner(card, Theme.Radius.Large)
		Kit.stroke(card, Theme.Colors.Outline, Theme.Stroke.Button, 0)
		Kit.shade(card)
		Kit.bounce(card, false)
		Kit.label({ Text = shift.Icon, TextSize = 46, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 10), Size = UDim2.new(1, 0, 0, 56) }, card)
		local name = Kit.label({ Text = shift.Name, FontFace = Theme.Fonts.Black, TextSize = 24, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(6, 68), Size = UDim2.new(1, -12, 0, 30) }, card)
		Kit.textStroke(name, 2.5)
		local blurb = Kit.label({ Text = shift.Text, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true, Position = UDim2.fromOffset(12, 102), Size = UDim2.new(1, -24, 0, 74) }, card)
		Kit.textStroke(blurb, 1.5)
		local badge = pill(card)
		local open = true
		table.insert(shiftRefreshers, function(info: any)
			local city = info or {}
			local other = city.Mode ~= nil and city.Mode ~= shift.Id and not city.Transfer
			local duty = shift.Role ~= "Police" or city.Police == true
			open = not other and duty
			badge.Text = if other then "Other shift is running" elseif not duty then "🔒 " .. (if city.PoliceReason and #city.PoliceReason < 26 then city.PoliceReason else "Not available") elseif city.Mode == shift.Id then "Join the city" else "Start"
			card.BackgroundTransparency = if open then 0 else 0.55
		end)
		card.Activated:Connect(function()
			if not open then
				return
			end
			chosen = shift
			if shift.Role == "Criminal" then
				for _, refresh in squadRefreshers do
					refresh()
				end
				showStep(3)
			else
				travel:FireServer("City", "Solo", shift.Id, shift.Role)
				window.Close()
			end
		end)
	end

	local squadRefreshers: { () -> () } = {}
	for index, mode in SQUAD_MODES do
		local available = false
		local card = Kit.make("TextButton", {
			Name = mode.Id,
			Size = UDim2.new(1 / 3, -11, 1, 0),
			BackgroundColor3 = mode.Color,
			AutoButtonColor = false,
			Text = "",
			LayoutOrder = index,
		}, squadRow)
		Kit.corner(card, Theme.Radius.Large)
		Kit.stroke(card, Theme.Colors.Outline, Theme.Stroke.Button, 0)
		Kit.shade(card)
		Kit.bounce(card, false)

		Kit.label({
			Text = mode.Icon,
			TextSize = 34,
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.fromOffset(0, 14),
			Size = UDim2.new(1, 0, 0, 40),
		}, card)
		local name = Kit.label({
			Text = mode.Id,
			FontFace = Theme.Fonts.Black,
			TextSize = 28,
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.fromOffset(0, 58),
			Size = UDim2.new(1, 0, 0, 32),
		}, card)
		Kit.textStroke(name, 2.5)
		local start = Kit.label({
			Text = "Starting Criminal Level: " .. Config.CriminalStartLevel[mode.Id],
			TextSize = 14,
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.fromOffset(0, 92),
			Size = UDim2.new(1, 0, 0, 18),
		}, card)
		Kit.textStroke(start, 1.5)

		local badge = pill(card)
		table.insert(squadRefreshers, function()
			local size = Crew.Party()
			available = math.min(size, #SQUAD_MODES) == index
			card.BackgroundTransparency = if available then 0 else 0.55
			badge.Text = if available then (if size > #SQUAD_MODES then size .. " players  ·  Go" else "Go") elseif index == 1 then "You are not alone" elseif size < index then "Invite " .. index - size .. " more" else "Too many of you"
		end)

		card.Activated:Connect(function()
			if not available then
				if index > 1 then
					Crew.Open("Squad")
				end
				return
			end
			travel:FireServer("City", mode.Id, chosen.Id, chosen.Role)
			window.Close()
		end)
	end

	-- Destination cards -------------------------------------------------------------
	local refreshers: { (info: OpenInfo) -> () } = {}

	for index, destination in DESTINATIONS do
		local location = Config.Locations[destination.Id]
		local card = Kit.make("TextButton", {
			Name = destination.Id,
			Size = UDim2.new(1 / 3, -11, 1, 0),
			BackgroundColor3 = destination.Color,
			AutoButtonColor = false,
			Text = "",
			LayoutOrder = index,
		}, cards)
		Kit.corner(card, Theme.Radius.Large)
		local outline = Kit.stroke(card, Theme.Colors.Outline, Theme.Stroke.Button, 0)
		Kit.shade(card)
		Kit.bounce(card, false)

		-- Dark cover for places you can't go yet (under the text, so the text stays readable).
		local cover = Kit.make("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Theme.Colors.Backdrop,
			BackgroundTransparency = 0.35,
			Visible = false,
			ZIndex = 2,
		}, card)
		Kit.corner(cover, Theme.Radius.Large)

		local icon = Kit.label({
			Text = destination.Icon,
			TextSize = 58,
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.fromOffset(0, 20),
			Size = UDim2.new(1, 0, 0, 70),
			ZIndex = 3,
		}, card)
		local name = Kit.label({
			Text = location.DisplayName,
			FontFace = Theme.Fonts.Black,
			TextSize = 24,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextWrapped = true,
			Position = UDim2.fromOffset(10, 98),
			Size = UDim2.new(1, -20, 0, 56),
			ZIndex = 3,
		}, card)
		Kit.textStroke(name, 2.5)
		local blurb = Kit.label({
			Text = destination.Text,
			TextSize = 15,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextYAlignment = Enum.TextYAlignment.Top,
			TextWrapped = true,
			Position = UDim2.fromOffset(14, 158),
			Size = UDim2.new(1, -28, 0, 60),
			ZIndex = 3,
		}, card)
		Kit.textStroke(blurb, 1.5)

		local badge = pill(card)

		local here = false
		local locked = false

		table.insert(refreshers, function(info: OpenInfo)
			here = info.Current == destination.Id
			locked = destination.Id == "Settlement" and not info.SettlementUnlocked
			cover.Visible = locked
			icon.TextTransparency = if locked then 0.5 else 0
			if locked then
				badge.Text = "🔒 Needs a title"
			elseif here then
				badge.Text = "📍 You are here"
			else
				badge.Text = "Travel"
			end
			badge.BackgroundColor3 = if here then Theme.Colors.Gold else Color3.new(1, 1, 1)
			outline.Color = if here then Theme.Colors.Gold else Theme.Colors.Outline
			outline.Thickness = if here then 4 else Theme.Stroke.Button
		end)

		card.Activated:Connect(function()
			if locked or here then
				return
			end
			if destination.Id == "City" then
				showStep(2)
				return
			end
			travel:FireServer(destination.Id)
			window.Close()
		end)
	end

	openEvent.OnClientEvent:Connect(function(info: OpenInfo)
		showStep(1)
		for _, refresh in refreshers do
			refresh(info)
		end
		for _, refresh in shiftRefreshers do
			refresh(info.City)
		end
		window.Open()
	end)
end

return WorldMap
