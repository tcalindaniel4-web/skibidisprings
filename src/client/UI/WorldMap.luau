--!strict
-- WorldMap: the window an exit gate opens. One big card per destination; locked places show a
-- lock and what unlocks them. Picking Skibidi Springs asks Solo / Duo / Trio, which sets the
-- starting Criminal level. (This is the flat version; the 3D world map comes later.)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Kit = require(script.Parent.Kit)
local Theme = require(script.Parent.Theme)

local WorldMap = {}

local DESTINATIONS = {
	{ Id = "Motel", Icon = "🏨", Text = "Hub-ul de start: Black Market și Biroul de Titluri." },
	{ Id = "City", Icon = "🌆", Text = "Jefuiește case, magazine și bănci. PvP liber." },
	{ Id = "Settlement", Icon = "🏡", Text = "Baza ta: fermă, laborator, apărare." },
}

local SQUAD_MODES = { "Solo", "Duo", "Trio" }

type OpenInfo = { Current: string?, SettlementUnlocked: boolean }

function WorldMap.Mount()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local openEvent = remotes:WaitForChild("OpenWorldMap") :: RemoteEvent
	local travel = remotes:WaitForChild("Travel") :: RemoteEvent

	local window = Kit.window("🗺️  Harta lumii", Theme.Colors.Cyan, Vector2.new(760, 470))

	local cards = Kit.make("Frame", {
		Size = UDim2.new(1, 0, 0, 250),
		BackgroundTransparency = 1,
	}, window.Body)
	Kit.list(cards, 14, true, Enum.HorizontalAlignment.Center)

	-- Squad picker under the cards, shown after choosing Skibidi Springs.
	local squad = Kit.make("Frame", {
		Position = UDim2.fromOffset(0, 266),
		Size = UDim2.new(1, 0, 0, 96),
		BackgroundTransparency = 1,
		Visible = false,
	}, window.Body)
	Kit.label({
		Text = "Cum intri în oraș? Cu cât ești mai singur, cu atât începi cu un Nivel Criminal mai mare.",
		TextColor3 = Theme.Colors.Muted,
		TextSize = Theme.TextSize.Small,
		TextWrapped = true,
		Size = UDim2.new(1, 0, 0, 22),
	}, squad)
	local squadRow = Kit.make("Frame", {
		Position = UDim2.fromOffset(0, 30),
		Size = UDim2.new(1, 0, 0, 60),
		BackgroundTransparency = 1,
	}, squad)
	Kit.list(squadRow, 12, true, Enum.HorizontalAlignment.Center)

	for index, mode in SQUAD_MODES do
		local available = Config.SquadModesAvailable[mode] == true
		local button = Kit.button({
			Text = mode .. "  ·  nv. " .. Config.CriminalStartLevel[mode] .. (if available then "" else "  (în curând)"),
			Gradient = if available then Theme.SunsetGradient else nil,
			Size = UDim2.new(1 / 3, -8, 1, 0),
			TextSize = Theme.TextSize.Body,
			LayoutOrder = index,
		}, squadRow)
		Kit.setEnabled(button, available)
		button.Activated:Connect(function()
			if not available then
				return
			end
			travel:FireServer("City", mode)
			window.Close()
		end)
	end

	local refreshers: { (info: OpenInfo) -> () } = {}

	for index, destination in DESTINATIONS do
		local location = Config.Locations[destination.Id]
		local card = Kit.make("TextButton", {
			Size = UDim2.new(1 / 3, -10, 1, 0),
			BackgroundColor3 = location.Color,
			AutoButtonColor = false,
			Text = "",
			LayoutOrder = index,
			ClipsDescendants = true,
		}, cards)
		Kit.corner(card, Theme.Radius.Large)
		local outline = Kit.stroke(card, Color3.new(1, 1, 1), 2, 0.7)
		-- Darken toward the bottom so the text stays readable on any map color.
		Kit.make("UIGradient", {
			Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(60, 55, 80)),
			Rotation = 90,
		}, card)
		Kit.bounce(card)

		Kit.label({
			Text = destination.Icon,
			TextSize = 56,
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.fromOffset(0, 22),
			Size = UDim2.new(1, 0, 0, 70),
		}, card)
		local name = Kit.label({
			Text = location.DisplayName,
			FontFace = Theme.Fonts.Black,
			TextSize = Theme.TextSize.Large,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextWrapped = true,
			Position = UDim2.fromOffset(10, 104),
			Size = UDim2.new(1, -20, 0, 52),
		}, card)
		Kit.make("UIStroke", { Thickness = 1.5, Transparency = 0.4 }, name)
		local blurb = Kit.label({
			Text = destination.Text,
			FontFace = Theme.Fonts.Regular,
			TextSize = Theme.TextSize.Small,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextWrapped = true,
			Position = UDim2.fromOffset(12, 158),
			Size = UDim2.new(1, -24, 0, 40),
		}, card)
		Kit.make("UIStroke", { Thickness = 1, Transparency = 0.5 }, blurb)

		-- Badge at the bottom: "Ești aici" or what unlocks it.
		local badge = Kit.make("TextLabel", {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -12),
			Size = UDim2.fromOffset(0, 26),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = Theme.Colors.Panel,
			BackgroundTransparency = 0.2,
			FontFace = Theme.Fonts.Bold,
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Colors.Text,
			Visible = false,
		}, card)
		Kit.corner(badge, 13)
		Kit.padding(badge, 0, 12)

		-- Dark cover with a lock for places you can't go yet.
		local lock = Kit.make("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Theme.Colors.Backdrop,
			BackgroundTransparency = 0.35,
			Visible = false,
			ZIndex = 5,
		}, card)
		Kit.label({
			Text = "🔒",
			TextSize = 44,
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.fromOffset(0, 70),
			Size = UDim2.new(1, 0, 0, 50),
			ZIndex = 6,
		}, lock)
		Kit.label({
			Text = "Cumpără un titlu de Settlement la Biroul de Titluri",
			TextSize = Theme.TextSize.Small,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.fromOffset(14, 124),
			Size = UDim2.new(1, -28, 0, 44),
			ZIndex = 6,
		}, lock)

		local here = false
		local locked = false

		table.insert(refreshers, function(info: OpenInfo)
			here = info.Current == destination.Id
			locked = destination.Id == "Settlement" and not info.SettlementUnlocked
			lock.Visible = locked
			badge.Visible = here
			badge.Text = "📍 Ești aici"
			outline.Transparency = if here then 0.1 else 0.7
			card.BackgroundTransparency = 0
		end)

		card.Activated:Connect(function()
			if locked or here then
				return
			end
			if destination.Id == "City" then
				squad.Visible = true
				return
			end
			travel:FireServer(destination.Id)
			window.Close()
		end)
	end

	openEvent.OnClientEvent:Connect(function(info: OpenInfo)
		squad.Visible = false
		for _, refresh in refreshers do
			refresh(info)
		end
		window.Open()
	end)
end

return WorldMap
