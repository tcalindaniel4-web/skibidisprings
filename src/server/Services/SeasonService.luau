--!strict
-- SeasonService: XP and rewards of the Battle Pass. The rules and the claim ledger are in Core.Season.
-- The paid lane stays closed until the owner has a reviewed product; only then may a receipt set data.Pass.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(ReplicatedStorage.Shared.Items.Registry)
local Season = require(script.Parent.Parent.Core.Season)
local DataService = require(script.Parent.DataService)
local InventoryService = require(script.Parent.InventoryService)
local Remotes = require(script.Parent.Remotes)
local ShiftService = require(script.Parent.ShiftService)

local SeasonService = {}

local MINUTE = 10 -- XP for a minute in the game
-- XP for what a visit note says, per unit; at most so many units of one kind count per visit entry
local NOTES = { Jobs = 12, Heists = 60, Arrests = 25, Alarms = 8 }

local last: { [Player]: number } = {}

local function push(player: Player, data: any, result: any?)
	local record = Season.Of(data)
	player:SetAttribute("SeasonXP", record.XP)
	player:SetAttribute("SeasonLevel", Season.Level(record.XP))
	Remotes.SeasonState:FireClient(player, {
		XP = record.XP, Level = Season.Level(record.XP), Claims = record.Claims, Premium = Season.Premium(data), Goals = record.Goals or {}, Minutes = record.Minutes or 0, Result = result,
	})
end

function SeasonService.Earn(player: Player, amount: number)
	local data = DataService.Get(player)
	if not data then
		return
	end
	local level = Season.Add(data, amount)
	push(player, data)
	if level then
		Remotes.Notify:FireClient(player, "Season level " .. level .. ". A reward is waiting.", "success")
	end
end

-- A goal that counts once per season.
local function goal(player: Player, id: string, amount: number, text: string)
	local data = DataService.Get(player)
	local record = data and Season.Of(data)
	if record and not (record.Goals and record.Goals[id]) then
		record.Goals = record.Goals or {}
		record.Goals[id] = true
		Remotes.Notify:FireClient(player, text .. "  +" .. amount .. " season XP", "success")
		SeasonService.Earn(player, amount)
	end
end

local function give(player: Player, data: any): (any) -> (boolean, string?)
	return function(reward: any): (boolean, string?)
		if reward.Kind == "Money" then
			DataService.AddMoney(player, reward.Amount)
			return true, nil
		elseif reward.Kind == "Look" then
			data.Cosmetics = data.Cosmetics or {}
			data.Cosmetics[reward.Id] = true
			return true, nil
		end
		local item = Registry.ById[reward.Id]
		if not InventoryService.Give(player, reward.Id, reward.Amount) then
			return false, "Need a free " .. item.Width .. " × " .. item.Height .. " space for " .. item.Name .. "."
		end
		return true, nil
	end
end

function SeasonService.Act(player: Player, action: any, level: any, lane: any, op: any)
	local data = DataService.Get(player)
	if not data or os.clock() - (last[player] or -1) < 0.2 then
		return
	end
	last[player] = os.clock()
	local result: any = nil
	if data.Duty and action ~= "open" then
		result = { Ok = false, Reason = "Finish your shift first." }
	elseif action == "claim" then
		result = Season.Claim(data, level, lane, give(player, data), op)
	elseif action == "all" then
		local count, problem = Season.ClaimAll(data, give(player, data))
		result = { Ok = count > 0, Count = count, Reason = problem or (if count == 0 then "Nothing to claim yet." else nil) }
		if count > 0 then
			Remotes.Notify:FireClient(player, count .. (if count == 1 then " reward" else " rewards") .. " claimed.", "success")
		end
	elseif action ~= "open" then
		return
	end
	if result and result.Ok and not result.Again then
		DataService.Save(player)
	end
	if result and result.Reason then
		Remotes.Notify:FireClient(player, result.Reason, if result.Ok then "info" else "error")
	end
	push(player, data, result and { Ok = result.Ok, Action = action, Level = level, Lane = lane })
end

function SeasonService.Start()
	Remotes.SeasonAction.OnServerEvent:Connect(SeasonService.Act)
	DataService.OnLoaded(function(player: Player, profile: any)
		player:SetAttribute("SessionOnly", profile.Temporary)
		push(player, profile.Data)
		local function visit()
			if player:GetAttribute("Location") == "City" then
				goal(player, "city", 100, "First visit to Skibidi Springs")
			end
		end
		player:GetAttributeChangedSignal("Location"):Connect(visit)
		visit()
	end)
	table.insert(ShiftService.Noted, function(player: Player, key: string, amount: number)
		if NOTES[key] then
			SeasonService.Earn(player, NOTES[key] * math.min(amount, 3))
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		last[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(60)
			for _, player in Players:GetPlayers() do
				local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
				local data = DataService.Get(player)
				if data and player:GetAttribute("Playing") and humanoid and humanoid.Health > 0 then
					local record = Season.Of(data)
					record.Minutes = (record.Minutes or 0) + 1
					SeasonService.Earn(player, MINUTE)
					ShiftService.Note(player, "Minutes", 1)
					if record.Minutes == 5 then
						goal(player, "five", 50, "Five minutes in the game")
					end
				end
			end
		end
	end)
end

return SeasonService
