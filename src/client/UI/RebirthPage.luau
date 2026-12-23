--!strict
-- RebirthPage: what a Rebirth takes, keeps and gives, the token tree, and the button that has to be held.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared.Format)
local Perks = require(Shared.Perks)
local Kit = require(script.Parent.Kit)
local Theme = require(script.Parent.Theme)

local RebirthPage = {}
RebirthPage.State = nil :: any
RebirthPage.HoldSeconds = 2.5

local window: Kit.Window
local action: RemoteEvent
local holding = 0

local function text(parent: Instance, words: string, size: number, color: Color3, order: number, height: number?): TextLabel
	return Kit.label({ Text = words, TextSize = size, TextColor3 = color, TextWrapped = true, LayoutOrder = order, Size = UDim2.new(1, 0, 0, height or size + 7) }, parent)
end

local function column(x: number, width: number): Frame
	local frame = Kit.make("Frame", { Position = UDim2.fromScale(x, 0), Size = UDim2.new(width, -14, 1, -70), BackgroundTransparency = 1 }, window.Body)
	Kit.list(frame, 3)
	return frame
end

local function percent(value: number): string
	return math.floor(value * 100 + 0.5) .. "%"
end

local function count(value: number, one: string, many: string): string
	return value .. " " .. (if value == 1 then one else many)
end

local function render()
	local state = RebirthPage.State
	for _, child in window.Body:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	if not state then
		return
	end
	local summary = state.Summary
	local lose, keep, gain = summary.Lose, summary.Keep, summary.Gain
	local left = column(0, 0.36)
	text(left, "THIS CYCLE ENDS", 14, Theme.Colors.Danger, 0)
	local lines = {
		"Settlement level " .. lose.Level .. " and its land",
		Format.Money(lose.Money + lose.Bank) .. " clean cash, bank included",
		Format.Money(lose.Dirty) .. " Dirty Cash",
		count(lose.Items, "item", "items") .. ", worn gear and Safe Patch",
		count(lose.Buildings, "building", "buildings") .. " with stations and harvests",
		count(lose.Vehicles, "vehicle", "vehicles"),
		count(lose.Research, "research", "researches"),
	}
	for index, line in lines do
		text(left, "–  " .. line, 14, Theme.Colors.Muted, index, 34)
	end

	local middle = column(0.36, 0.3)
	text(middle, "YOU KEEP", 14, Theme.Colors.Cyan, 0)
	for index, line in {
		count(keep.Layouts, "saved layout", "saved layouts") .. ". Today's plot is saved for you",
		count(keep.Tickets, "Recovery Ticket", "Recovery Tickets"),
		"Battle Pass progress and cosmetics",
		"Clan membership and account history",
	} do
		text(middle, "✓  " .. line, 14, Theme.Colors.Muted, index, 34)
	end
	text(middle, "YOU GET, FOR GOOD", 14, Theme.Colors.Success, 10, 28)
	for index, line in {
		"+" .. percent(gain.Income) .. " pay for work", "+" .. percent(gain.Speed) .. " faster machines and building", "+" .. percent(gain.Sale) .. " at night buyers",
		"+1 creature slot", "+1 token", "Settlement up to level " .. summary.Ceiling,
	} do
		text(middle, "＋  " .. line, 14, Theme.Colors.Text, 10 + index, 21)
	end

	local right = column(0.68, 0.32)
	text(right, "TOKENS: " .. state.Tokens, 14, Theme.Colors.Gold, 0)
	for index, branch in Perks.Tree do
		local have = Perks.Steps({ Tree = state.Tree }, branch.Id)
		local card = Kit.make("Frame", { Size = UDim2.new(1, 0, 0, 58), BackgroundColor3 = Theme.Colors.PanelLight, BackgroundTransparency = 0.25, BorderSizePixel = 0, LayoutOrder = index }, right)
		Kit.corner(card, 9)
		Kit.label({ Text = branch.Name .. "  " .. have .. " / " .. branch.Max, TextSize = 14, Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -70, 0, 20) }, card)
		Kit.label({ Text = string.format(branch.Text, math.floor(branch.Step * math.max(have, 1) * 100 + 0.5)), TextSize = 12, TextColor3 = if have > 0 then Theme.Colors.Success else Theme.Colors.Dim, TextWrapped = true, Position = UDim2.fromOffset(12, 26), Size = UDim2.new(1, -66, 0, 28), TextYAlignment = Enum.TextYAlignment.Top }, card)
		local add = Kit.button({ Text = "+1", Style = "dark", Size = UDim2.fromOffset(44, 38), TextSize = 15 }, card)
		add.AnchorPoint, add.Position = Vector2.new(1, 0.5), UDim2.new(1, -8, 0.5, 0)
		Kit.setEnabled(add, state.Tokens > 0 and have < branch.Max)
		add.Activated:Connect(function()
			if add.Active then
				action:FireServer("spend", branch.Id, have + 1, HttpService:GenerateGUID(false))
			end
		end)
	end

	local hold = Kit.make("TextButton", { Name = "Hold", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 56), BackgroundColor3 = Theme.Colors.PanelLight, AutoButtonColor = false, Text = "", ClipsDescendants = true }, window.Body)
	Kit.corner(hold, 12)
	Kit.stroke(hold, if state.Ok then Theme.Colors.Purple else Theme.Colors.Locked, 2, 0.1)
	local fill = Kit.make("Frame", { Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = Theme.Colors.Purple, BorderSizePixel = 0 }, hold)
	Kit.corner(fill, 12)
	Kit.label({ Text = if state.Ok then "Hold for Rebirth " .. summary.To else state.Reason or "Not possible right now.", FontFace = Theme.Fonts.Black, TextSize = 19, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), ZIndex = 3, TextColor3 = if state.Ok then Theme.Colors.Text else Theme.Colors.Dim }, hold)
	hold.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if not state.Ok or not (kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch or input.KeyCode == Enum.KeyCode.ButtonA) then
			return
		end
		holding += 1
		local mine, start = holding, os.clock()
		while holding == mine and hold.Parent and os.clock() - start < RebirthPage.HoldSeconds do
			fill.Size = UDim2.fromScale((os.clock() - start) / RebirthPage.HoldSeconds, 1)
			task.wait()
		end
		if holding == mine and hold.Parent then
			holding += 1
			RebirthPage.Confirm()
		else
			fill.Size = UDim2.fromScale(0, 1)
		end
	end)
	hold.InputEnded:Connect(function()
		holding += 1
	end)
end

function RebirthPage.Confirm()
	local state = RebirthPage.State
	if state and state.Ok then
		action:FireServer("commit", state.Rebirths, HttpService:GenerateGUID(false))
	end
end

function RebirthPage.Toggle()
	if window.IsOpen() then
		window.Close()
	else
		action:FireServer("open")
		window.Open()
	end
end

function RebirthPage.Mount()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	action = remotes:WaitForChild("RebirthAction") :: RemoteEvent
	window = Kit.window("👑  Rebirth", Theme.Colors.Purple, Vector2.new(960, 540));
	(remotes:WaitForChild("RebirthState") :: RemoteEvent).OnClientEvent:Connect(function(state: any)
		RebirthPage.State = state
		if state.Result and state.Result.Ok and state.Result.Action == "commit" then
			window.Close()
		end
		render()
	end)
	window.OnClose(function()
		holding += 1
	end)
end

return RebirthPage
