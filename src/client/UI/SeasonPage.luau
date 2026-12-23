--!strict
-- SeasonPage: the 50 levels of the Battle Pass. It fills a frame of the lobby dialog and redraws itself while open.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared.Format)
local Icons = require(Shared.Icons)
local Registry = require(Shared.Items.Registry)
local Rules = require(Shared.Rules)
local SeasonRewards = require(Shared.SeasonRewards)
local Kit = require(script.Parent.Kit)
local Parts = require(script.Parent.Parts)
local Theme = require(script.Parent.Theme)

local SeasonPage = {}
SeasonPage.State = nil :: any

local action: RemoteEvent
local shown: Frame? = nil
local scrolled: number? = nil

-- All the XP a level needs, counted from the start (the same sum as Core.Season).
function SeasonPage.Need(level: number): number
	return level * Rules.Season.XP + Rules.Season.Grow * level * (level - 1) // 2
end

-- Progress inside the current level: gained, needed. Nil at the top.
function SeasonPage.Progress(xp: number, level: number): (number, number?)
	if level >= Rules.Season.Levels then
		return 0, nil
	end
	local from = SeasonPage.Need(level)
	return xp - from, SeasonPage.Need(level + 1) - from
end

local function claimedAt(level: number, name: string): boolean
	return SeasonPage.State.Claims[Rules.Season.Id .. ":" .. level .. ":" .. name] == true
end

local function words(reward: any): (string, string?)
	if reward.Kind == "Money" then
		return Format.Money(reward.Amount), nil
	elseif reward.Kind == "Look" then
		return reward.Name, nil
	end
	local item = Registry.ById[reward.Id]
	return (if reward.Amount > 1 then reward.Amount .. " × " else "") .. item.Name, Icons.Of(item)
end

local function lane(parent: Instance, level: number, name: string, x: number, width: number)
	local state = SeasonPage.State
	local reward = SeasonRewards.Get(level, name)
	if not reward then
		return
	end
	local claimed = claimedAt(level, name)
	local open = state.Level >= level and (name == "Free" or state.Premium)
	local cell = Kit.make("Frame", { Position = UDim2.fromOffset(x, 4), Size = UDim2.fromOffset(width, 40), BackgroundColor3 = if name == "Free" then Theme.Colors.PanelLighter else Theme.Colors.PanelLight, BackgroundTransparency = if open then 0.15 else 0.55, BorderSizePixel = 0 }, parent)
	Kit.corner(cell, 8)
	local caption, icon = words(reward)
	if icon then
		Kit.icon({ Icon = icon, Position = UDim2.fromOffset(6, 5), Size = UDim2.fromOffset(30, 30) }, cell)
	end
	local label = Parts.at(cell, caption, 13, if reward.Kind == "Money" then Theme.Colors.Money else Theme.Colors.Text, if icon then 42 else 12, 0, width - (if icon then 42 else 12) - 84, 40)
	label.TextTruncate = Enum.TextTruncate.AtEnd
	if claimed then
		Parts.at(cell, "Claimed", 12, Theme.Colors.Success, width - 80, 0, 72, 40, Enum.TextXAlignment.Center)
	elseif open then
		Parts.button(cell, "Claim", true, true, UDim2.fromOffset(74, 30), UDim2.fromOffset(width - 79, 5), function()
			action:FireServer("claim", level, name, HttpService:GenerateGUID(false))
		end)
	else
		Parts.at(cell, if name == "Premium" and not state.Premium then "Premium" else "Level " .. level, 12, Theme.Colors.Dim, width - 80, 0, 72, 40, Enum.TextXAlignment.Center)
	end
end

local function ready(): number
	local state = SeasonPage.State
	local count = 0
	for level = 1, state.Level do
		for _, name in { "Free", "Premium" } do
			if not claimedAt(level, name) and (name == "Free" or state.Premium) then
				count += 1
			end
		end
	end
	return count
end

function SeasonPage.Fill(body: Frame)
	shown = body
	body:ClearAllChildren()
	local state = SeasonPage.State
	if not state then
		Parts.at(body, "Loading the season…", 16, Theme.Colors.Muted, 0, 0, 580, 30)
		action:FireServer("open")
		return
	end
	local gained, need = SeasonPage.Progress(state.XP, state.Level)
	Parts.at(body, Rules.Season.Name .. "  ·  Level " .. state.Level .. " / " .. Rules.Season.Levels, 18, Theme.Colors.Text, 0, 0, 420, 24)
	Parts.at(body, if need then gained .. " / " .. need .. " XP to the next level" else "The last level is reached", 13, Theme.Colors.Muted, 0, 24, 420, 18)
	local fill = Parts.bar(body, UDim2.fromOffset(0, 46), UDim2.fromOffset(430, 6), Theme.Colors.Magenta)
	fill.Size = UDim2.fromScale(if need then gained / need else 1, 1)
	local count = ready()
	Parts.button(body, if count > 0 then "Claim all  ·  " .. count else "Nothing to claim", true, count > 0, UDim2.fromOffset(138, 40), UDim2.fromOffset(442, 6), function()
		action:FireServer("all")
	end)
	Parts.at(body, "Free", 13, Theme.Colors.Cyan, 60, 58, 200, 18)
	Parts.at(body, if state.Premium then "Premium" else "Premium  ·  not on sale yet, looks only", 13, Theme.Colors.Gold, 318, 58, 262, 18)

	local list = Kit.make("ScrollingFrame", { Name = "Levels", Position = UDim2.fromOffset(0, 80), Size = UDim2.new(1, 0, 1, -80), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4, CanvasSize = UDim2.fromOffset(0, Rules.Season.Levels * 52) }, body)
	for level = 1, Rules.Season.Levels do
		local row = Kit.make("Frame", { Name = "Level" .. level, Position = UDim2.fromOffset(0, (level - 1) * 52), Size = UDim2.new(1, -8, 0, 48), BackgroundTransparency = 1 }, list)
		Parts.at(row, tostring(level), 18, if state.Level >= level then Theme.Colors.Text else Theme.Colors.Dim, 0, 0, 44, 48, Enum.TextXAlignment.Center)
		lane(row, level, "Free", 52, 250)
		lane(row, level, "Premium", 310, 254)
	end
	list.CanvasPosition = Vector2.new(0, scrolled or math.max(0, state.Level - 2) * 52)
	list:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		if list.Parent then
			scrolled = list.CanvasPosition.Y
		end
	end)
end

-- The dialog shows something else now.
function SeasonPage.Hide()
	shown, scrolled = nil, nil
end

function SeasonPage.Mount(changed: () -> ())
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	action = remotes:WaitForChild("SeasonAction") :: RemoteEvent;
	(remotes:WaitForChild("SeasonState") :: RemoteEvent).OnClientEvent:Connect(function(state: any)
		SeasonPage.State = state
		if shown and shown.Parent then
			SeasonPage.Fill(shown)
		end
		changed()
	end)
end

return SeasonPage
