--!strict
-- Hud: what stays on screen while you play.
--   Top-center: where you are and your Settlement title. A big banner when you arrive somewhere new.
--   Right side: in the city, your role (Civil / Criminal / Polițist), Criminal level (5 pips)
--   and wanted stars (shown once the police system sets the "Wanted" attribute).
-- Money and the menu buttons are in SideMenu.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Kit = require(script.Parent.Kit)
local Theme = require(script.Parent.Theme)

local Hud = {}

local player = Players.LocalPlayer

local LOCATION_ICONS = { Motel = "🏨", City = "🌆", Settlement = "🏡" }

local ROLE_STYLE = {
	Civil = { Text = "CIVIL", Color = Theme.Colors.Civil },
	Criminal = { Text = "CRIMINAL", Color = Theme.Colors.Criminal },
	Police = { Text = "POLIȚIST", Color = Theme.Colors.Police },
}

-- Top-center chip ----------------------------------------------------------------

local function buildLocationChip(gui: ScreenGui)
	local chip = Kit.panel({
		Name = "LocationChip",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 10),
		Size = UDim2.fromOffset(0, 48),
		AutomaticSize = Enum.AutomaticSize.X,
	}, gui, 24)
	Kit.padding(chip, 0, 18)
	Kit.list(chip, 14, true)
	Kit.autoScale(chip)

	local place = Kit.label({
		FontFace = Theme.Fonts.Black,
		TextSize = Theme.TextSize.Large,
		Size = UDim2.fromOffset(0, 48),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 1,
	}, chip)
	Kit.make("Frame", {
		Size = UDim2.fromOffset(2, 22),
		BackgroundColor3 = Theme.Colors.Muted,
		BackgroundTransparency = 0.6,
		BorderSizePixel = 0,
		LayoutOrder = 2,
	}, chip)
	local settlement = Kit.label({
		TextColor3 = Theme.Colors.Muted,
		Size = UDim2.fromOffset(0, 48),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 3,
	}, chip)

	local function refresh()
		local location = player:GetAttribute("Location") :: string?
		local info = location and Config.Locations[location]
		place.Text = if info and location then (LOCATION_ICONS[location] or "📍") .. "  " .. info.DisplayName else "..."

		local level = (player:GetAttribute("SettlementLevel") :: number?) or 0
		local title = Config.SettlementTitles[level]
		settlement.Text = if title then "🏠 " .. title.Name .. "  ·  nv. " .. level else "🏠 Fără Settlement"
	end
	player:GetAttributeChangedSignal("Location"):Connect(refresh)
	player:GetAttributeChangedSignal("SettlementLevel"):Connect(refresh)
	refresh()
end

-- Arrival banner -------------------------------------------------------------------

local function buildBanner(gui: ScreenGui)
	local banner = Kit.make("CanvasGroup", {
		Name = "ArrivalBanner",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.28),
		Size = UDim2.fromOffset(900, 110),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
	}, gui)
	Kit.autoScale(banner)

	local title = Kit.label({
		FontFace = Theme.Fonts.Black,
		TextSize = Theme.TextSize.Huge,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 64),
		TextColor3 = Color3.new(1, 1, 1),
	}, banner)
	Kit.gradient(title, Theme.SunsetGradient, 0)
	Kit.make("UIStroke", { Thickness = 2, Transparency = 0.5, Color = Theme.Colors.Backdrop }, title)

	local subtitle = Kit.label({
		Position = UDim2.fromOffset(0, 66),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = Theme.Colors.Text,
		TextSize = Theme.TextSize.Large,
		Size = UDim2.new(1, 0, 0, 30),
	}, banner)

	local SUBTITLES = {
		Motel = "Hub-ul tău de start",
		City = "Orașul de jefuit · PvP liber",
		Settlement = "Baza ta",
	}

	local token = 0
	local last: string? = nil
	player:GetAttributeChangedSignal("Location"):Connect(function()
		local location = player:GetAttribute("Location") :: string?
		if not location or location == last then
			return
		end
		local first = last == nil
		last = location
		local info = Config.Locations[location]
		if not info or first then
			return -- no banner on the very first spawn
		end
		token += 1
		local mine = token
		title.Text = string.upper(info.DisplayName)
		subtitle.Text = SUBTITLES[location] or ""
		Kit.tween(banner, Theme.Tweens.Slow, { GroupTransparency = 0 })
		task.delay(2.6, function()
			if mine == token then
				Kit.tween(banner, Theme.Tweens.Slow, { GroupTransparency = 1 })
			end
		end)
	end)
	last = player:GetAttribute("Location") :: string?
end

-- Right-side status card -----------------------------------------------------------

local function buildStatusCard(gui: ScreenGui)
	-- Right side, below where the Roblox player list usually sits.
	local card = Kit.panel({
		Name = "StatusCard",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.42, 0),
		Size = UDim2.fromOffset(220, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
	}, gui)
	Kit.padding(card, 12, 14)
	Kit.list(card, 8)
	Kit.autoScale(card)

	local role = Kit.make("TextLabel", {
		Size = UDim2.fromOffset(0, 26),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Theme.Colors.Civil,
		FontFace = Theme.Fonts.Black,
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Colors.Panel,
		LayoutOrder = 1,
	}, card)
	Kit.corner(role, 13)
	Kit.padding(role, 0, 12)

	Kit.label({
		Text = "NIVEL CRIMINAL",
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Colors.Muted,
		Size = UDim2.new(1, 0, 0, 16),
		LayoutOrder = 2,
	}, card)

	local pipRow = Kit.make("Frame", {
		Size = UDim2.new(1, 0, 0, 14),
		BackgroundTransparency = 1,
		LayoutOrder = 3,
	}, card)
	Kit.list(pipRow, 6, true)
	local pips: { Frame } = {}
	for index = 1, Config.CriminalMaxLevel do
		local pip = Kit.make("Frame", {
			Size = UDim2.new(1 / Config.CriminalMaxLevel, -5, 1, 0),
			BackgroundColor3 = Theme.Colors.Locked,
			BorderSizePixel = 0,
			LayoutOrder = index,
		}, pipRow)
		Kit.corner(pip, 4)
		pips[index] = pip
	end

	local stars = Kit.label({
		TextSize = 24,
		TextColor3 = Theme.Colors.Gold,
		Size = UDim2.new(1, 0, 0, 28),
		LayoutOrder = 4,
		Visible = false,
	}, card)

	local function refresh()
		local level = player:GetAttribute("CriminalLevel") :: number?
		card.Visible = level ~= nil
		if not level then
			return
		end

		local roleName = (player:GetAttribute("Role") :: string?) or "Civil"
		local style = ROLE_STYLE[roleName] or ROLE_STYLE.Civil
		role.Text = style.Text
		role.BackgroundColor3 = style.Color

		for index, pip in pips do
			local filled = index <= level
			Kit.tween(pip, Theme.Tweens.Normal, {
				BackgroundColor3 = if filled then Theme.Colors.Criminal else Theme.Colors.Locked,
			})
		end

		local wanted = (player:GetAttribute("Wanted") :: number?) or 0
		stars.Visible = wanted > 0
		stars.Text = string.rep("★", wanted) .. string.rep("☆", 5 - math.clamp(wanted, 0, 5))
	end
	for _, attribute in { "CriminalLevel", "Role", "Wanted" } do
		player:GetAttributeChangedSignal(attribute):Connect(refresh)
	end
	refresh()
end

function Hud.Mount(gui: ScreenGui)
	buildLocationChip(gui)
	buildBanner(gui)
	buildStatusCard(gui)
end

return Hud
