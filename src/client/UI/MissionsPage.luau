--!strict
-- MissionsPage: missions of today and this week, achievements and the collection. It fills a frame of the lobby dialog,
-- like SeasonPage, and redraws itself while it is open. The numbers come from MissionService.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared.Format)
local Icons = require(Shared.Icons)
local Registry = require(Shared.Items.Registry)
local Rules = require(Shared.Rules)
local Kit = require(script.Parent.Kit)
local Parts = require(script.Parent.Parts)
local Theme = require(script.Parent.Theme)

local MissionsPage = {}
MissionsPage.State = nil :: any
MissionsPage.Tab = "Today"

local TABS = { "Today", "This week", "Achievements", "Collection" }
local action: RemoteEvent
local shown: Frame? = nil
local serial = 0
local rarity = 0 -- filter of the collection; 0 = everything

local byId: { [string]: any } = {}
for _, set in { Rules.Missions.Daily, Rules.Missions.Weekly } do
	for _, group in set.Groups do
		for _, mission in set[group] do
			byId[mission.Id] = mission
		end
	end
end

local function amount(goal: string, value: number): string
	return if goal == "Earned" or goal == "Loot" or goal == "Sold" or goal == "Counted" or goal == "Wealth" then Format.Money(math.floor(value)) else tostring(math.floor(value))
end

local function row(list: Instance, order: number, entry: any, have: number, done: boolean): Frame
	local card = Parts.card(list, 66, order)
	card.Name = entry.Id
	Parts.at(card, entry.Name, 16, if done then Theme.Colors.Success else Theme.Colors.Text, 12, 6, 330, 20)
	Parts.at(card, entry.Text, 13, Theme.Colors.Muted, 12, 26, 390, 18)
	Parts.at(card, "+" .. entry.XP .. " XP", 14, Theme.Colors.Magenta, 450, 6, 100, 20, Enum.TextXAlignment.Right)
	Parts.at(card, if done then "Done" else amount(entry.Goal, math.min(have, entry.Count)) .. " / " .. amount(entry.Goal, entry.Count), 13, if done then Theme.Colors.Success else Theme.Colors.Text, 400, 26, 150, 18, Enum.TextXAlignment.Right)
	Parts.bar(card, UDim2.fromOffset(12, 52), UDim2.new(1, -24, 0, 5), if done then Theme.Colors.Success else Theme.Colors.Cyan).Size = UDim2.fromScale(if done then 1 else math.clamp(have / entry.Count, 0, 1), 1)
	return card
end

local function clock(left: number): string
	left = math.max(0, math.floor(left))
	if left >= 86400 then
		return string.format("%d d %d h", left // 86400, left % 86400 // 3600)
	end
	return string.format("%d h %02d min", left // 3600, left % 3600 // 60)
end

local function missions(body: Frame, list: { any }, swapped: boolean, ends: number, stamp: number)
	local column = Parts.column(body, 0, 1, "Missions", 72)
	local timer = Parts.at(body, "", 13, Theme.Colors.Muted, 0, 46, 580, 20)
	task.spawn(function()
		while timer.Parent and serial == stamp do
			timer.Text = "New missions in " .. clock(ends - workspace:GetServerTimeNow()) .. if swapped then "  ·  free swap used" else "  ·  one free swap"
			task.wait(5)
		end
	end)
	for index, entry in list do
		local mission = byId[entry.Id]
		if mission then
			local card = row(column, index, mission, entry.Have, entry.Done == true)
			if not swapped and not entry.Done then
				Parts.button(card, "Swap", false, true, UDim2.fromOffset(62, 24), UDim2.fromOffset(382, 4), function()
					action:FireServer("swap", entry.Id)
				end)
			end
		end
	end
end

local function achievements(body: Frame, state: any)
	local column = Parts.column(body, 0, 1, "Achievements", 48)
	for index, entry in Rules.Achievements do
		local done = state.Got[entry.Id] ~= nil
		row(column, index + (if done then 100 else 0), entry, state.Progress[entry.Id] or 0, done)
	end
end

-- Every item that can be found today. What somebody has not held yet stays a question mark.
local function collection(body: Frame, state: any)
	local all, found = {}, 0
	for _, item in Registry.Items do
		if item.State == "live" then
			if state.Index[item.Id] then
				found += 1
			end
			if rarity == 0 or item.Rarity == rarity then
				table.insert(all, item)
			end
		end
	end
	local total = 0
	for _, item in Registry.Items do
		total += if item.State == "live" then 1 else 0
	end
	Parts.at(body, found .. " of " .. total .. " found", 14, Theme.Colors.Text, 0, 48, 150, 24)
	for index = 0, 5 do
		local name = if index == 0 then "All" else Registry.Tiers[index]
		local pick = Parts.button(body, name, rarity == index, true, UDim2.fromOffset(68, 24), UDim2.fromOffset(150 + index * 72, 47), function()
			rarity = index
			MissionsPage.Fill(body)
		end)
		pick.TextSize = 11
	end
	local grid = Kit.make("ScrollingFrame", { Name = "Items", Position = UDim2.fromOffset(0, 80), Size = UDim2.new(1, 0, 1, -80), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4, CanvasSize = UDim2.fromOffset(0, math.ceil(#all / 6) * 98) }, body)
	-- only the rows on the screen are made
	local cells: { [number]: Frame } = {}
	local function draw()
		local first = math.max(1, grid.CanvasPosition.Y // 98 * 6 + 1)
		local last = math.min(#all, first + 5 * 6 - 1)
		for index, cell in cells do
			if index < first or index > last then
				cell:Destroy()
				cells[index] = nil
			end
		end
		for index = first, last do
			if not cells[index] then
				local item, known = all[index], state.Index[all[index].Id] == true
				local cell = Kit.make("Frame", { Name = item.Id, Position = UDim2.fromOffset((index - 1) % 6 * 95, (index - 1) // 6 * 98), Size = UDim2.fromOffset(90, 93), BackgroundColor3 = Theme.Colors.Slot, BackgroundTransparency = if known then 0.1 else 0.5, BorderSizePixel = 0 }, grid)
				Kit.corner(cell, 8)
				Kit.make("Frame", { Position = UDim2.new(0, 8, 1, -4), Size = UDim2.new(1, -16, 0, 2), BackgroundColor3 = Theme.Rarity[item.Tier], BorderSizePixel = 0 }, cell)
				if known then
					Kit.icon({ Icon = Icons.Of(item), Position = UDim2.fromOffset(22, 4), Size = UDim2.fromOffset(46, 46) }, cell)
				else
					Parts.at(cell, "?", 28, Theme.Colors.Dim, 0, 6, 90, 40, Enum.TextXAlignment.Center)
				end
				local name = Parts.at(cell, if known then item.Name else item.Category, 10, if known then Theme.Colors.Text else Theme.Colors.Dim, 4, 52, 82, 34, Enum.TextXAlignment.Center)
				name.TextTruncate = Enum.TextTruncate.AtEnd
				cells[index] = cell
			end
		end
	end
	grid:GetPropertyChangedSignal("CanvasPosition"):Connect(draw)
	draw()
end

function MissionsPage.Fill(body: Frame)
	shown = body
	serial += 1
	body:ClearAllChildren()
	local state = MissionsPage.State
	if not state then
		Parts.at(body, "Loading the missions…", 16, Theme.Colors.Muted, 0, 0, 580, 30)
		action:FireServer("open")
		return
	end
	for index, name in TABS do
		Parts.button(body, name, MissionsPage.Tab == name, true, UDim2.fromOffset(140, 36), UDim2.fromOffset((index - 1) * 146, 0), function()
			MissionsPage.Tab = name
			MissionsPage.Fill(body)
		end)
	end
	if MissionsPage.Tab == "Today" then
		missions(body, state.Daily, state.DaySwap, state.DayEnds, serial)
		Parts.at(body, if state.Bonus then "Bonus for all three: done" else "All three: +" .. Rules.Missions.Bonus .. " XP more", 13, if state.Bonus then Theme.Colors.Success else Theme.Colors.Gold, 330, 46, 246, 20, Enum.TextXAlignment.Right)
	elseif MissionsPage.Tab == "This week" then
		missions(body, state.Weekly, state.WeekSwap, state.WeekEnds, serial)
	elseif MissionsPage.Tab == "Achievements" then
		achievements(body, state)
	else
		collection(body, state)
	end
end

-- The dialog shows something else now.
function MissionsPage.Hide()
	shown = nil
	serial += 1
end

function MissionsPage.Mount()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	action = remotes:WaitForChild("MissionAction") :: RemoteEvent;
	(remotes:WaitForChild("MissionState") :: RemoteEvent).OnClientEvent:Connect(function(state: any)
		MissionsPage.State = state
		-- the collection keeps its place while somebody scrolls through it
		if shown and shown.Parent and MissionsPage.Tab ~= "Collection" then
			MissionsPage.Fill(shown)
		end
	end)
end

return MissionsPage
