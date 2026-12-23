--!strict
-- PresetsPage: five saved outfits, drawn inside the lobby dialog. Every line says whether the piece is there, what a
-- missing one costs or why it cannot be bought. Nothing is bought without the button that names the sum.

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

local PresetsPage = {}
PresetsPage.State = nil :: any
PresetsPage.Slot = "1"

local action: RemoteEvent
local shown: Frame? = nil
local sure: string? = nil -- the button that was pressed once and asks again

local WHY = { Research = "Research it first", Level = "Settlement level too low", WorldOnly = "Only found in the city", NotReady = "Not on sale yet" }

local function redraw()
	if shown and shown.Parent then
		PresetsPage.Fill(shown)
	end
end

function PresetsPage.Fill(body: Frame)
	shown = body
	body:ClearAllChildren()
	local state = PresetsPage.State
	if not state then
		Parts.at(body, "Loading your outfits…", 16, Theme.Colors.Muted, 0, 0, 580, 30)
		return
	end
	for index, name in Rules.Presets do
		local slot = tostring(index)
		local entry = state.List[slot]
		local tab = Parts.button(body, if entry then entry.Name else name, PresetsPage.Slot == slot, true, UDim2.fromOffset(150, 44), UDim2.fromOffset(0, (index - 1) * 52), function()
			PresetsPage.Slot, sure = slot, nil
			redraw()
		end)
		tab.TextTransparency = if entry then 0 else 0.45
	end
	local slot = PresetsPage.Slot
	local entry = state.List[slot]
	local quote = entry and entry.Quote
	local column = Parts.column(body, 0, 1, "Lines")
	column.Position, column.Size = UDim2.fromOffset(166, 0), UDim2.new(1, -166, 1, -96)
	if not quote then
		Parts.text(column, "Nothing saved here yet.", 17, Theme.Colors.Text, 1, 26)
		Parts.text(column, "Put on what you want to wear, then press “Save what I wear”. The outfit remembers weapons, vest, mask, bag, hotbar and Safe Patch.", 14, Theme.Colors.Muted, 2, 60)
	else
		for order, line in quote.Lines do
			local item = Registry.ById[line.Id]
			local card = Parts.card(column, 44, order)
			Kit.icon({ Icon = Icons.Of(item), Position = UDim2.fromOffset(6, 5), Size = UDim2.fromOffset(34, 34) }, card)
			Parts.at(card, (if line.Need > 1 then line.Need .. " × " else "") .. item.Name, 14, Theme.Colors.Text, 48, 2, 215, 40).TextTruncate = Enum.TextTruncate.AtEnd
			local words = if line.Missing == 0 then "Ready" elseif line.Price then Format.Money(line.Price * line.Missing) else WHY[line.Why] or line.Reason or "Missing"
			Parts.at(card, words, 13, if line.Missing == 0 then Theme.Colors.Success elseif line.Price then Theme.Colors.Money else Theme.Colors.Muted, 266, 2, 122, 40, Enum.TextXAlignment.Right)
		end
	end
	local free = not state.Duty
	local buy = quote ~= nil and quote.Buys > 0
	Parts.button(body, "Equip", true, free and quote ~= nil, UDim2.fromOffset(120, 40), UDim2.new(0, 166, 1, -88), function()
		action:FireServer("equip", slot)
	end)
	Parts.button(body, if not buy then "Nothing to buy" elseif sure == "buy" then "Pay " .. Format.Money(quote.Total) .. "?" else "Buy missing  ·  " .. Format.Money(quote.Total), sure == "buy", free and buy and state.CanTrade and state.Money >= quote.Total, UDim2.fromOffset(284, 40), UDim2.new(0, 294, 1, -88), function()
		if sure == "buy" then
			sure = nil
			action:FireServer("buy", slot, quote.Total, HttpService:GenerateGUID(false))
		else
			sure = "buy"
			redraw()
		end
	end)
	Parts.button(body, if entry and sure == "save" then "Replace this outfit?" else "Save what I wear", sure == "save", free, UDim2.fromOffset(252, 40), UDim2.new(0, 166, 1, -42), function()
		if entry and sure ~= "save" then
			sure = "save"
			redraw()
		else
			sure = nil
			action:FireServer("save", slot, entry ~= nil)
		end
	end)
	Parts.button(body, if sure == "delete" then "Really?" else "Delete", sure == "delete", free and entry ~= nil, UDim2.fromOffset(152, 40), UDim2.new(0, 426, 1, -42), function()
		if sure == "delete" then
			sure = nil
			action:FireServer("delete", slot)
		else
			sure = "delete"
			redraw()
		end
	end)
	if buy and not state.CanTrade then
		Parts.at(body, "Buy at the Black Market trailer or your laptop.", 12, Theme.Colors.Muted, 0, 262, 150, 60)
	end
end

function PresetsPage.Show(body: Frame)
	sure = nil
	PresetsPage.Fill(body)
	action:FireServer("open")
end

function PresetsPage.Hide()
	shown, sure = nil, nil
end

function PresetsPage.Mount()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	action = remotes:WaitForChild("PresetAction") :: RemoteEvent;
	(remotes:WaitForChild("PresetState") :: RemoteEvent).OnClientEvent:Connect(function(state: any)
		PresetsPage.State = state
		redraw()
	end)
end

return PresetsPage
