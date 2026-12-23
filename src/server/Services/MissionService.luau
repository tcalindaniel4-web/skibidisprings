--!strict
-- MissionService: daily and weekly missions, achievements and the collection. The rules are in Core.Missions; the things
-- that count come from ShiftService.Note, so a service only says what happened and knows nothing about missions.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Registry = require(Shared.Items.Registry)
local Rules = require(Shared.Rules)
local Guide = require(script.Parent.Parent.Core.Guide)
local Missions = require(script.Parent.Parent.Core.Missions)
local DataService = require(script.Parent.DataService)
local InventoryService = require(script.Parent.InventoryService)
local Remotes = require(script.Parent.Remotes)
local SeasonService = require(script.Parent.SeasonService)
local ShiftService = require(script.Parent.ShiftService)
local TitleService = require(script.Parent.TitleService)

local MissionService = {}

local last: { [Player]: number } = {}
local waiting: { [Player]: boolean } = {}

local function push(player: Player)
	local data = DataService.Get(player)
	if data then
		local now = os.time()
		local record = Missions.Of(data, player.UserId, now)
		local day, week = Missions.Ends(now)
		local step, number = Guide.Next(data)
		local progress = {}
		for _, entry in Rules.Achievements do
			progress[entry.Id] = Missions.Progress(data, entry)
		end
		Remotes.MissionState:FireClient(player, {
			Daily = record.Daily, Weekly = record.Weekly, DaySwap = record.DaySwap == true, WeekSwap = record.WeekSwap == true, Bonus = record.Bonus == true,
			DayEnds = day, WeekEnds = week, Guide = if step then number else nil, Got = record.Got, Progress = progress, Index = data.Index or {},
		})
	end
end

-- Many small steps in one moment (a whole stack of loot) make one message.
local function later(player: Player)
	if not waiting[player] then
		waiting[player] = true
		task.delay(0.5, function()
			waiting[player] = nil
			if player.Parent then
				push(player)
			end
		end)
	end
end

local WORDS = { Guide = "First steps: ", Daily = "Daily mission complete: ", Weekly = "Weekly mission complete: ", Bonus = "Bonus: ", Achievement = "Achievement: " }
local function reward(player: Player, done: { any })
	local xp = 0
	for _, entry in done do
		xp += entry.XP
		Remotes.Notify:FireClient(player, WORDS[entry.Kind] .. entry.Name .. (if entry.XP > 0 then "  +" .. entry.XP .. " season XP" else ""), "success")
	end
	if xp > 0 then
		SeasonService.Earn(player, xp)
		DataService.Save(player)
	end
end

function MissionService.Count(player: Player, goal: string, amount: number, what: string?)
	local data = DataService.Get(player)
	if data then
		reward(player, Missions.Count(data, player.UserId, os.time(), goal, amount, what))
		reward(player, Guide.Count(data, goal))
		later(player)
	end
end

local function discover(player: Player, ids: { string })
	local data = DataService.Get(player)
	if not data or data.Duty then
		return -- the kit of a patrol is only lent
	end
	local new = false
	for _, id in ids do
		new = Missions.Discover(data, id) or new
	end
	if new then
		Missions.Of(data, player.UserId, os.time())
		reward(player, Missions.Achieve(data, os.time()))
		later(player)
	end
end

function MissionService.Act(player: Player, action: any, id: any)
	local data = DataService.Get(player)
	if not data or os.clock() - (last[player] or -1) < 0.2 then
		return
	end
	last[player] = os.clock()
	if action == "swap" then
		local result = Missions.Swap(data, player.UserId, os.time(), id)
		if result.Reason then
			Remotes.Notify:FireClient(player, result.Reason, "info")
		end
	elseif action == "skip" then
		Guide.Skip(data)
	elseif action == "replay" then
		Guide.Replay(data)
	elseif action ~= "open" then
		return
	end
	push(player)
end

function MissionService.Start()
	Remotes.MissionAction.OnServerEvent:Connect(MissionService.Act)
	table.insert(ShiftService.Noted, function(player: Player, key: string, amount: number, what: string?)
		MissionService.Count(player, key, amount, what)
	end)
	-- what somebody carried out of the city: finds of this visit that are still in the bag
	table.insert(ShiftService.Left, function(player: Player, visit: any)
		if visit.Out and (visit.Loot or 0) > 0 then
			MissionService.Count(player, "Haul", 1)
			local data, epic = DataService.Get(player), 0
			for id, count in data and data.Inventory or {} do
				epic += if Registry.ById[id] and Registry.ById[id].Rarity >= 3 then count else 0
			end
			MissionService.Count(player, "Extracted", math.min(visit.Epic or 0, epic))
		end
	end)
	table.insert(ShiftService.Entered, function(player: Player)
		MissionService.Count(player, "Arrived", 1)
	end)
	TitleService.Bought:Connect(function(player: Player)
		MissionService.Count(player, "Title", 1)
	end)
	InventoryService.Found = discover
	DataService.OnLoaded(function(player: Player, profile: any)
		local ids = {}
		for id in profile.Data.Inventory do
			table.insert(ids, id)
		end
		discover(player, ids)
		push(player)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		last[player], waiting[player] = nil, nil
	end)
end

return MissionService
