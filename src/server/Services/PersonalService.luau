--!strict
-- PersonalService: settings and saved outfits of a player. Both survive a Rebirth: they hold no goods.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Format = require(ReplicatedStorage.Shared.Format)
local Preferences = require(ReplicatedStorage.Shared.Preferences)
local Presets = require(script.Parent.Parent.Core.Presets)
local BlackMarketService = require(script.Parent.BlackMarketService)
local DataService = require(script.Parent.DataService)
local InventoryService = require(script.Parent.InventoryService)
local Remotes = require(script.Parent.Remotes)
local ShiftService = require(script.Parent.ShiftService)

local PersonalService = {}

local last: { [Player]: number } = {}

local function pushPresets(player: Player, data: any, result: any?)
	local list = {}
	for slot, entry in data.Presets or {} do
		list[slot] = { Name = entry.Name, Quote = Presets.Quote(data, slot) }
	end
	Remotes.PresetState:FireClient(player, { List = list, CanTrade = BlackMarketService.CanTrade(player, data), Money = data.Money, Duty = data.Duty ~= nil, Result = result })
end

function PersonalService.Preset(player: Player, action: any, slot: any, value: any, op: any)
	local data = DataService.Get(player)
	if not data or os.clock() - (last[player] or -1) < 0.15 then
		return
	end
	last[player] = os.clock()
	local result: any = nil
	if action == "open" then
		pushPresets(player, data)
		return
	elseif data.Duty then
		result = { Ok = false, Reason = "Finish your patrol first." }
	elseif action == "save" then
		result = Presets.Save(data, slot, value)
	elseif action == "delete" then
		result = Presets.Delete(data, slot)
	elseif action == "equip" then
		result = Presets.Apply(data, slot)
		if result.Ok then
			InventoryService.Push(player)
			ShiftService.Note(player, "Equipped", 1)
			Remotes.Notify:FireClient(player, if result.Missing == 0 then "Outfit on." else "Outfit on, " .. result.Missing .. (if result.Missing == 1 then " piece is missing." else " pieces are missing."), "success")
		end
	elseif action == "buy" and typeof(op) == "string" then
		if not BlackMarketService.CanTrade(player, data) then
			result = { Ok = false, Reason = "Go to the Black Market trailer at Triple T Motel to buy." }
		else
			result = Presets.Buy(data, slot, value, op)
			if result.Ok and not result.Again then
				DataService.Refresh(player)
				InventoryService.Push(player)
				ShiftService.Note(player, "Bought", result.Count)
				Remotes.Notify:FireClient(player, "Bought " .. result.Count .. (if result.Count == 1 then " item for " else " items for ") .. Format.Money(result.Cost) .. ".", "success")
			end
		end
	else
		return
	end
	if result.Ok then
		DataService.Save(player)
	elseif result.Reason and result.Why ~= "Confirm" then
		Remotes.Notify:FireClient(player, result.Reason, "error")
	end
	pushPresets(player, data, { Ok = result.Ok, Why = result.Why, Action = action, Slot = slot })
end

function PersonalService.Start()
	Remotes.PresetAction.OnServerEvent:Connect(PersonalService.Preset)
	local changed: { [Player]: number } = {}
	Remotes.SettingsAction.OnServerEvent:Connect(function(player: Player, raw: any)
		local data = DataService.Get(player)
		if data and os.clock() - (changed[player] or -1) >= 0.05 then
			changed[player] = os.clock()
			data.Settings = Preferences.Clean(raw)
		end
	end)
	DataService.OnLoaded(function(player: Player, profile: any)
		profile.Data.Settings = Preferences.Clean(profile.Data.Settings)
		Remotes.SettingsState:FireClient(player, profile.Data.Settings)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		last[player], changed[player] = nil, nil
	end)
end

return PersonalService
