--!strict
-- TitleOffice: the Settlement title window.
--   At the Biroul de Titluri in Triple T Motel (the server opens it): shows the next title and a Buy button.
--   From the side menu: the same window to look at your progress; buying needs a visit to the office.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local Kit = require(script.Parent.Kit)
local Theme = require(script.Parent.Theme)

local TitleOffice = {}

local player = Players.LocalPlayer

local DEED_COLORS = {
	Verde = Color3.fromRGB(80, 220, 120),
	Mov = Color3.fromRGB(160, 110, 255),
	Aurie = Color3.fromRGB(255, 205, 70),
	["Roșie"] = Color3.fromRGB(255, 72, 88),
}

local window: Kit.Window
local atOffice = false
local refresh: () -> ()

-- Opens the window. canBuy is true only when the server opened it at the office.
function TitleOffice.Open(canBuy: boolean)
	atOffice = canBuy
	refresh()
	window.Open()
end

-- Side-menu button: opens the window to look at your progress, or closes it.
function TitleOffice.Toggle()
	if window.IsOpen() then
		window.Close()
	else
		TitleOffice.Open(false)
	end
end

function TitleOffice.Mount()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local openEvent = remotes:WaitForChild("OpenTitleOffice") :: RemoteEvent
	local buyEvent = remotes:WaitForChild("BuyTitle") :: RemoteEvent

	window = Kit.window("🏛️  Biroul de Titluri", Theme.Colors.Sunset, Vector2.new(620, 460))
	window.OnClose(function()
		atOffice = false
	end)
	local body = window.Body

	-- Progress ladder: one pip per title level, filled up to your level.
	Kit.label({
		Text = "PROGRESUL TĂU",
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Colors.Muted,
		Size = UDim2.new(1, 0, 0, 18),
	}, body)
	local ladder = Kit.make("Frame", {
		Position = UDim2.fromOffset(0, 24),
		Size = UDim2.new(1, 0, 0, 30),
		BackgroundTransparency = 1,
	}, body)
	Kit.list(ladder, 6, true)
	local rungs: { TextLabel } = {}
	local count = #Config.SettlementTitles
	for level = 1, count do
		local rung = Kit.make("TextLabel", {
			Size = UDim2.new(1 / count, -6, 1, 0),
			BackgroundColor3 = Theme.Colors.Locked,
			FontFace = Theme.Fonts.Black,
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Colors.Text,
			Text = tostring(level),
			LayoutOrder = level,
		}, ladder)
		Kit.corner(rung, 6)
		rungs[level] = rung
	end

	-- The next title, as a big card.
	local card = Kit.make("Frame", {
		Position = UDim2.fromOffset(0, 68),
		Size = UDim2.new(1, 0, 0, 220),
		BackgroundColor3 = Theme.Colors.PanelLight,
		BorderSizePixel = 0,
	}, body)
	Kit.corner(card, Theme.Radius.Large)
	Kit.stroke(card, Theme.Colors.Sunset, 1.5, 0.6)
	Kit.padding(card, 16, 20)

	local header = Kit.label({
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Colors.Muted,
		Size = UDim2.new(1, 0, 0, 18),
	}, card)
	local titleName = Kit.label({
		FontFace = Theme.Fonts.Black,
		TextSize = 36,
		Position = UDim2.fromOffset(0, 20),
		Size = UDim2.new(1, 0, 0, 44),
		TextColor3 = Color3.new(1, 1, 1),
	}, card)
	Kit.gradient(titleName, Theme.TitleGradient, 0)
	Kit.textStroke(titleName, 2.5)
	local price = Kit.label({
		FontFace = Theme.Fonts.Black,
		TextSize = 28,
		Position = UDim2.fromOffset(0, 68),
		Size = UDim2.new(1, 0, 0, 34),
	}, card)

	-- Requirement rows: a check or cross for each condition.
	local requirements = Kit.make("Frame", {
		Position = UDim2.fromOffset(0, 112),
		Size = UDim2.new(1, 0, 0, 80),
		BackgroundTransparency = 1,
	}, card)
	Kit.list(requirements, 4)
	local function requirementRow(order: number): TextLabel
		return Kit.label({
			FontFace = Theme.Fonts.Regular,
			Size = UDim2.new(1, 0, 0, 24),
			LayoutOrder = order,
			RichText = true,
		}, requirements)
	end
	local moneyRow = requirementRow(1)
	local rebirthRow = requirementRow(2)
	local deedRow = requirementRow(3)

	local buy = Kit.button({
		Text = "",
		Gradient = Theme.SunsetGradient,
		Size = UDim2.new(1, 0, 0, 56),
	}, body)
	buy.Position = UDim2.fromOffset(0, 304)

	local function mark(ok: boolean): string
		return if ok then '<font color="#50DC78">✔</font>' else '<font color="#FF4858">✘</font>'
	end

	refresh = function()
		local level = (player:GetAttribute("SettlementLevel") :: number?) or 0
		local money = (player:GetAttribute("Money") :: number?) or 0
		local rebirths = (player:GetAttribute("Rebirths") :: number?) or 0

		for index, rung in rungs do
			rung.BackgroundColor3 = if index <= level
				then Theme.Colors.Sunset
				elseif index == level + 1 then Theme.Colors.PanelLighter
				else Theme.Colors.Locked
			rung.TextTransparency = if index <= level + 1 then 0 else 0.5
		end

		local nextTitle = Config.SettlementTitles[level + 1]
		if not nextTitle then
			header.Text = "AI TOATE TITLURILE"
			titleName.Text = Config.SettlementTitles[level].Name
			price.Text = "👑 Nivel maxim"
			price.TextColor3 = Theme.Colors.Gold
			moneyRow.Text, rebirthRow.Text, deedRow.Text = "", "", ""
			buy.Text = "Nivel maxim atins"
			Kit.setEnabled(buy, false)
			return
		end

		header.Text = "URMĂTORUL TITLU  ·  NIVEL " .. (level + 1)
		titleName.Text = nextTitle.Name
		price.Text = Format.Money(nextTitle.Price)

		local canAfford = money >= nextTitle.Price
		local hasRebirths = rebirths >= nextTitle.RebirthsRequired
		-- Unaffordable prices are shown in red (Roblox's shop convention).
		price.TextColor3 = if canAfford then Theme.Colors.Money else Theme.Colors.Danger

		moneyRow.Text = mark(canAfford)
			.. "  Bani: "
			.. Format.Money(money)
			.. " / "
			.. Format.Money(nextTitle.Price)
		rebirthRow.Text = if nextTitle.RebirthsRequired > 0
			then mark(hasRebirths) .. "  Rebirth: " .. rebirths .. " / " .. nextTitle.RebirthsRequired
			else mark(true) .. "  Fără Rebirth necesar"
		if nextTitle.DeedRarity then
			local color = DEED_COLORS[nextTitle.DeedRarity] or Theme.Colors.Text
			deedRow.Text = '<font color="#A8A2C4">⏳</font>  Act de proprietate <font color="#'
				.. color:ToHex()
				.. '">'
				.. nextTitle.DeedRarity
				.. "</font> (se cere după ce apare sistemul de jaf)"
		else
			deedRow.Text = mark(true) .. "  Fără act de proprietate"
		end

		if not atOffice then
			buy.Text = "📍 Mergi la Biroul de Titluri din Triple T Motel"
			buy.TextSize = Theme.TextSize.Body
			Kit.setEnabled(buy, false)
		elseif not hasRebirths then
			buy.Text = "Îți trebuie Rebirth " .. nextTitle.RebirthsRequired
			buy.TextSize = Theme.TextSize.Large
			Kit.setEnabled(buy, false)
		elseif not canAfford then
			buy.Text = "Îți mai trebuie " .. Format.Money(nextTitle.Price - money)
			buy.TextSize = Theme.TextSize.Large
			Kit.setEnabled(buy, false)
		else
			buy.Text = "Cumpără „" .. nextTitle.Name .. "”"
			buy.TextSize = Theme.TextSize.Large
			Kit.setEnabled(buy, true)
		end
	end

	local buying = false
	buy.Activated:Connect(function()
		if not buy.Active or buying then
			return
		end
		buying = true
		buyEvent:FireServer()
		task.delay(1, function()
			buying = false
		end)
	end)

	for _, attribute in { "SettlementLevel", "Money", "Rebirths" } do
		player:GetAttributeChangedSignal(attribute):Connect(function()
			if window.IsOpen() then
				refresh()
			end
		end)
	end

	openEvent.OnClientEvent:Connect(function()
		TitleOffice.Open(true)
	end)
end

return TitleOffice
