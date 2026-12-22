--!strict
-- Hud: what stays on screen while you play ("Neon Heist" style).
--   Top-left: where you are and your Settlement title. A big banner when you arrive somewhere new.
--   Top-right: money (counts up/down, "+$" pops) and Rebirths; under it, in the city, the
--   status card: role (Civil / Criminal / Polițist), Criminal level and wanted stars.
-- The weapon hotbar, health and armor are in Hotbar; the menu bars in SideMenu.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local Icons = require(ReplicatedStorage.Shared.Icons)
local Kit = require(script.Parent.Kit)
local Theme = require(script.Parent.Theme)
local Toasts = require(script.Parent.Toasts)

local Hud = {}

local player = Players.LocalPlayer

local LOCATION_ICONS = { Motel = "🏨", City = "🌆", Settlement = "🏡" }
local LOCATION_COLORS = { Motel = Theme.Colors.Sunset, City = Theme.Colors.Magenta, Settlement = Theme.Colors.Success }

local ROLE_STYLE = {
	Civil = { Text = "CIVIL", Color = Theme.Colors.Civil },
	Criminal = { Text = "CRIMINAL", Color = Theme.Colors.Criminal },
	Police = { Text = "POLIȚIST", Color = Theme.Colors.Police },
}

-- A glass pill: icon square + text, sized to its content.
local function pill(parent: Instance, name: string, height: number): Frame
	local frame = Kit.panel({
		Name = name,
		Size = UDim2.fromOffset(0, height),
		AutomaticSize = Enum.AutomaticSize.X,
	}, parent, 12)
	Kit.make("UIPadding", { PaddingLeft = UDim.new(0, 7), PaddingRight = UDim.new(0, 14) }, frame)
	Kit.list(frame, 10, true)
	return frame
end

-- A round dark pill (money, crowns).
local function roundPill(parent: Instance, name: string): Frame
	local frame = Kit.make("Frame", {
		Name = name,
		Size = UDim2.fromOffset(0, 46),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Theme.Colors.Slot,
		BackgroundTransparency = 0.15,
	}, parent)
	Kit.make("UICorner", { CornerRadius = UDim.new(1, 0) }, frame)
	Kit.stroke(frame, Theme.Colors.Edge, 1.2, 0.65)
	Kit.make("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 12) }, frame)
	Kit.list(frame, 9, true)
	return frame
end

-- The round colored coin at the start of a pill.
local function coin(parent: Instance, color: Color3, text: string?): TextLabel
	local label = Kit.make("TextLabel", {
		Name = "Coin",
		Size = UDim2.fromOffset(34, 34),
		BackgroundColor3 = color,
		FontFace = Theme.Fonts.BlackUpright,
		TextSize = 20,
		TextColor3 = Theme.Colors.Ink,
		Text = text or "",
		LayoutOrder = 1,
	}, parent)
	Kit.make("UICorner", { CornerRadius = UDim.new(1, 0) }, label)
	Kit.make("UIGradient", {
		Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(185, 185, 185)),
		Rotation = 90,
	}, label)
	return label
end

-- Top-left chip --------------------------------------------------------------------

local function buildLocationChip(gui: ScreenGui)
	local holder = Kit.make("Frame", {
		Name = "LocationChip",
		Position = UDim2.fromOffset(14, 10),
		Size = UDim2.fromOffset(0, 50),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
	}, gui)
	Kit.autoScale(holder, 0.6, 0.83)
	local chip = pill(holder, "Chip", 50)

	local icon = Kit.iconBadge({
		Size = UDim2.fromOffset(36, 36),
		TextSize = 19,
		LayoutOrder = 1,
	}, chip)
	local texts = Kit.make("Frame", {
		Size = UDim2.fromOffset(0, 40),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		LayoutOrder = 2,
	}, chip)
	Kit.list(texts, 0)
	local place = Kit.title({
		Text = "",
		TextSize = 19,
		Size = UDim2.fromOffset(0, 22),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 1,
	}, texts)
	local settlement = Kit.label({
		TextSize = 13,
		TextColor3 = Theme.Colors.Muted,
		Size = UDim2.fromOffset(0, 16),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 2,
	}, texts)

	local function refresh()
		local location = player:GetAttribute("Location") :: string?
		local info = location and Config.Locations[location]
		place.Text = Kit.upper(if info then info.DisplayName else "...")
		icon.Text = if location then LOCATION_ICONS[location] or "📍" else "📍"
		icon.BackgroundColor3 = if location then LOCATION_COLORS[location] or Theme.Colors.Red else Theme.Colors.Red

		local level = (player:GetAttribute("SettlementLevel") :: number?) or 0
		local title = Config.SettlementTitles[level]
		settlement.Text = if title then "🏠 " .. title.Name .. " · nv. " .. level else "🏠 Fără Settlement"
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
		Size = UDim2.fromOffset(900, 130),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
	}, gui)
	Kit.autoScale(banner)
	local pop = Kit.make("UIScale", { Scale = 0.8 }, banner)

	local title = Kit.label({
		FontFace = Theme.Fonts.Black,
		TextSize = Theme.TextSize.Huge,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 78),
		TextColor3 = Color3.new(1, 1, 1),
	}, banner)
	Kit.gradient(title, Theme.TitleGradient, 90)
	Kit.textStroke(title, 3)
	local line = Kit.make("Frame", { -- red neon line under the title
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 82),
		Size = UDim2.fromOffset(360, 4),
		BackgroundColor3 = Theme.Colors.Red,
		BorderSizePixel = 0,
	}, banner)
	Kit.make("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, line)

	local subtitle = Kit.label({
		Position = UDim2.fromOffset(0, 92),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = Theme.Colors.Muted,
		FontFace = Theme.Fonts.Black,
		TextSize = Theme.TextSize.Large,
		Size = UDim2.new(1, 0, 0, 30),
	}, banner)
	Kit.textStroke(subtitle, 2)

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
		title.Text = Kit.upper(info.DisplayName)
		subtitle.Text = Kit.upper(SUBTITLES[location] or "")
		pop.Scale = 0.8
		Kit.tween(pop, Theme.Tweens.Pop, { Scale = 1 })
		Kit.tween(banner, Theme.Tweens.Normal, { GroupTransparency = 0 })
		task.delay(2.6, function()
			if mine == token then
				Kit.tween(banner, Theme.Tweens.Slow, { GroupTransparency = 1 })
			end
		end)
	end)
	last = player:GetAttribute("Location") :: string?
end

-- Top-right: money, rebirths, status card ------------------------------------------

-- row: the frame the "+$" pops float in (no layout); pills: the laid-out row of pills.
local function buildMoney(row: Frame, pills: Frame)
	local money = roundPill(pills, "Money")
	money.LayoutOrder = 1
	coin(money, Theme.Colors.Money, "$")
	local amount = Kit.label({
		Text = "0",
		FontFace = Theme.Fonts.BlackUpright,
		TextSize = 22,
		TextColor3 = Theme.Colors.Text,
		Size = UDim2.fromOffset(0, 46),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 2,
	}, money)
	Kit.textStroke(amount, 2, 0.3)

	-- "+$50.000" / "-$50.000" that floats down under the pill when money changes.
	local function popDelta(delta: number)
		local text = Kit.label({
			Text = (if delta > 0 then "+" else "") .. Format.Money(delta),
			FontFace = Theme.Fonts.Black,
			TextSize = 22,
			TextColor3 = if delta > 0 then Theme.Colors.Money else Theme.Colors.Danger,
			TextXAlignment = Enum.TextXAlignment.Right,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, 0, 1, 4),
			Size = UDim2.fromOffset(220, 26),
		}, row)
		Kit.textStroke(text, 2)
		local scale = Kit.make("UIScale", { Scale = 0.6 }, text)
		Kit.tween(scale, Theme.Tweens.Pop, { Scale = 1 })
		Kit.tween(text, Theme.Tweens.Slow, { Position = UDim2.new(1, 0, 1, 30) })
		task.delay(0.6, function()
			Kit.tween(text, Theme.Tweens.Normal, { TextTransparency = 1 })
			local stroke = text:FindFirstChildOfClass("UIStroke")
			if stroke then
				Kit.tween(stroke, Theme.Tweens.Normal, { Transparency = 1 })
			end
		end)
		task.delay(1.1, function()
			text:Destroy()
		end)
	end

	local pillScale = Kit.make("UIScale", {}, money)
	local shown = Kit.make("NumberValue", { Value = 0 })
	shown.Changed:Connect(function(value: number)
		amount.Text = string.sub(Format.Money(value), 2) -- the coin already says "$"
	end)
	local last: number? = nil
	local function refresh()
		local value = (player:GetAttribute("Money") :: number?) or 0
		if last == nil then
			shown.Value = value
		else
			local delta = value - last
			if delta ~= 0 then
				popDelta(delta)
				Kit.tween(shown, Theme.Tweens.Count, { Value = value })
				pillScale.Scale = 1.08
				Kit.tween(pillScale, Theme.Tweens.Pop, { Scale = 1 })
			end
		end
		last = value
	end
	player:GetAttributeChangedSignal("Money"):Connect(refresh)
	refresh()

	-- Crowns = Rebirths, with a "+" that opens Rebirth (not built yet).
	local rebirth = roundPill(pills, "Rebirths")
	rebirth.LayoutOrder = 2
	local crown = coin(rebirth, Theme.Colors.Purple, nil)
	Kit.icon({
		Icon = Icons.UI.Crown,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(18, 18),
	}, crown)
	local rebirthText = Kit.label({
		FontFace = Theme.Fonts.BlackUpright,
		TextSize = 22,
		Size = UDim2.fromOffset(0, 46),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 2,
	}, rebirth)
	local plus = Kit.make("TextButton", {
		Name = "Plus",
		Size = UDim2.fromOffset(28, 28),
		BackgroundColor3 = Theme.Colors.PanelLighter,
		FontFace = Theme.Fonts.BlackUpright,
		TextSize = 20,
		TextColor3 = Theme.Colors.Text,
		Text = "+",
		AutoButtonColor = false,
		LayoutOrder = 3,
	}, rebirth)
	Kit.corner(plus, 8)
	Kit.stroke(plus, Theme.Colors.Edge, 1, 0.5)
	Kit.bounce(plus)
	plus.Activated:Connect(function()
		Toasts.Show("Rebirth vine într-un update viitor.", "warning")
	end)
	local function refreshRebirths()
		local count = (player:GetAttribute("Rebirths") :: number?) or 0
		rebirthText.Text = string.sub(Format.Money(count), 2)
	end
	player:GetAttributeChangedSignal("Rebirths"):Connect(refreshRebirths)
	refreshRebirths()
end

local function buildStatusCard(column: Frame)
	local card = Kit.panel({
		Name = "StatusCard",
		Size = UDim2.fromOffset(230, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
		LayoutOrder = 2,
	}, column, 14)
	Kit.padding(card, 12, 14)
	Kit.list(card, 8)

	local top = Kit.make("Frame", {
		Size = UDim2.new(1, 0, 0, 26),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
	}, card)
	local role = Kit.make("TextLabel", {
		Size = UDim2.fromOffset(0, 26),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Theme.Colors.Civil,
		FontFace = Theme.Fonts.Black,
		TextSize = 14,
		TextColor3 = Theme.Colors.Ink,
	}, top)
	Kit.corner(role, 8)
	Kit.padding(role, 0, 10)
	Kit.label({
		Text = "NIVEL CRIMINAL",
		FontFace = Theme.Fonts.Black,
		TextSize = 11,
		TextColor3 = Theme.Colors.Dim,
		TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(110, 16),
	}, top)

	local pipRow = Kit.make("Frame", {
		Size = UDim2.new(1, 0, 0, 10),
		BackgroundTransparency = 1,
		LayoutOrder = 2,
	}, card)
	Kit.list(pipRow, 5, true)
	local pips: { Frame } = {}
	for index = 1, Config.CriminalMaxLevel do
		local pip = Kit.make("Frame", {
			Size = UDim2.new(1 / Config.CriminalMaxLevel, -4, 1, 0),
			BackgroundColor3 = Theme.Colors.Locked,
			BorderSizePixel = 0,
			LayoutOrder = index,
		}, pipRow)
		Kit.corner(pip, 4)
		pips[index] = pip
	end

	local stars = Kit.label({
		FontFace = Theme.Fonts.BlackUpright,
		TextSize = 24,
		TextColor3 = Theme.Colors.Gold,
		Size = UDim2.new(1, 0, 0, 26),
		LayoutOrder = 3,
		Visible = false,
	}, card)
	Kit.textStroke(stars, 2, 0.2)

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
		role.TextColor3 = if roleName == "Civil" then Theme.Colors.Ink else Theme.Colors.Text
		for index, pip in pips do
			Kit.tween(pip, Theme.Tweens.Normal, {
				BackgroundColor3 = if index <= level then Theme.Colors.Red else Theme.Colors.Locked,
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

local function buildTopRight(gui: ScreenGui)
	local column = Kit.make("Frame", {
		Name = "TopRight",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 10),
		Size = UDim2.fromOffset(360, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
	}, gui)
	Kit.list(column, 10, false, Enum.HorizontalAlignment.Right)
	Kit.autoScale(column, 0.6, 0.83)

	local row = Kit.make("Frame", {
		Name = "Row",
		Size = UDim2.new(1, 0, 0, 46),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
	}, column)
	local pills = Kit.make("Frame", {
		Name = "Pills",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	}, row)
	local layout = Kit.list(pills, 8, true)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	buildMoney(row, pills)
	buildStatusCard(column)
end

local function compass(gui: ScreenGui)
	local strip = Kit.make("Frame", {
		Name = "Compass", AnchorPoint = Vector2.new(.5,0), Position = UDim2.new(.5,0,0,6),
		Size = UDim2.fromOffset(370,46), BackgroundTransparency = 1, ClipsDescendants = true,
	}, gui)
	local function fit()
		local width = gui.AbsoluteSize.X
		strip.Size = UDim2.fromOffset(math.clamp(width-490,160,370),46)
		strip.Position = UDim2.new(.5,0,0,if width < 650 then 49 else 6)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	local directions = {"N","NE","E","SE","S","SV","V","NV"}
	local markers = {}
	for i=0,47 do
		local major = i%6==0
		local label = Kit.label({
			Text = if major then directions[i/6+1] else "│",
			TextSize = if major then 15 else 9, FontFace = Theme.Fonts.Black,
			TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(.5,0),
			Size = UDim2.fromOffset(32,20),
		},strip)
		if major then Kit.textStroke(label,1.25) else
			label.Text=""
			label.BackgroundColor3=Theme.Colors.Text
			label.Size=UDim2.fromOffset(2,7)
			Kit.stroke(label,Theme.Colors.Panel,1,.48)
		end
		markers[i] = label
	end
	local bearing = Kit.label({
		FontFace=Theme.Fonts.Black,TextSize=13,TextColor3=Theme.Colors.Cyan,
		Position=UDim2.fromOffset(0,21),Size=UDim2.new(1,0,0,20),
		TextXAlignment=Enum.TextXAlignment.Center, Text="",
	},strip)
	Kit.textStroke(bearing,2)
	local last = -1
	game:GetService("RunService").RenderStepped:Connect(function()
		local camera = workspace.CurrentCamera
		if not camera then return end
		local dir = camera.CFrame.LookVector
		local angle = math.deg(math.atan2(dir.X,-dir.Z))%360
		if math.abs(angle-last)<.08 then return end
		last=angle
		bearing.Text=string.format("▲  %03d°",math.round(angle)%360)
		local radius=strip.AbsoluteSize.X/2
		for i,label in markers do
			local x=((i*7.5-angle+180)%360-180)*3.1
			label.Visible=math.abs(x)<radius-10
			if label.Visible then
				label.Position=UDim2.new(.5,x,0,if i%6==0 then 0 else 7)
				local fade=math.clamp(math.abs(x)/radius*.7,0,1)
				if i%6==0 then label.TextTransparency=fade else label.BackgroundTransparency=fade end
			end
		end
	end)
end

function Hud.Mount(gui: ScreenGui)
	compass(gui)
	buildLocationChip(gui)
	buildBanner(gui)
	buildTopRight(gui)
end

return Hud
