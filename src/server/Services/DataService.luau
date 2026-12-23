--!strict
-- DataService: loads, saves and changes each player's permanent data.
-- Uses one DataStore key per player with a session lock, so the same account
-- can't be loaded on two servers at once (that would duplicate money/items).

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Migration = require(script.Parent.Parent.Core.Migration)

local DataService = {}

local LOCK_TIMEOUT = Config.AutosaveInterval * 3
local IS_STUDIO = RunService:IsStudio()
-- Studio starts with test money and must never write to live profiles.
local STORE_NAME = if IS_STUDIO then "PlayerData_Studio_v1" else "PlayerData_v1"

type Profile = {
	Data: { [string]: any },
	Temporary: boolean, -- true = not saved (Studio without API access)
}

local profiles: { [Player]: Profile } = {}
local loadedCallbacks: { (Player, Profile) -> () } = {}

local store: DataStore? = nil
pcall(function()
	store = DataStoreService:GetDataStore(STORE_NAME)
end)

local function defaultData(): { [string]: any }
	return {
		Money = if IS_STUDIO then Config.StudioTestMoney else Config.StartMoney,
		SettlementLevel = 0,
		Rebirths = 0,
		Inventory = {}, -- [itemId] = how many you own
		Unlocked = {}, -- [itemId] = true once researched at the Black Market
		Base = {},
		Stats = { Robberies = 0 },
	}
end

-- Fill in fields added in later updates, so old saves keep working.
local function reconcile(data: { [string]: any }): { [string]: any }
	for key, value in defaultData() do
		if data[key] == nil then
			data[key] = value
		end
	end
	Migration.Run(data) -- old item keys and sizes; the first bag is kept in data.Before
	return data
end

local function keyFor(player: Player): string
	return "Player_" .. player.UserId
end

local function loadData(player: Player): { [string]: any }?
	local activeStore = store
	if not activeStore then
		return nil
	end
	for attempt = 1, 5 do
		local forceLock = attempt == 5 -- previous server most likely crashed
		local locked = false
		local loaded: { [string]: any }? = nil
		local ok, err = pcall(function()
			activeStore:UpdateAsync(keyFor(player), function(old)
				if
					old
					and old.Lock
					and old.Lock.JobId ~= game.JobId
					and os.time() - old.Lock.Time < LOCK_TIMEOUT
					and not forceLock
				then
					locked = true
					return nil -- cancel: another server still owns this profile
				end
				local data = if old and old.Data then old.Data else defaultData()
				loaded = data
				return { Data = data, Lock = { JobId = game.JobId, Time = os.time() } }
			end)
		end)
		if ok and loaded then
			return reconcile(loaded)
		end
		if not ok then
			warn("[DataService] Load failed for", player.Name, err)
		end
		task.wait(if locked then 5 else 2)
		if not player.Parent then
			return nil
		end
	end
	return nil
end

local function saveData(player: Player, release: boolean)
	local profile = profiles[player]
	local activeStore = store
	if not profile or profile.Temporary or not activeStore then
		return
	end
	local ok, err = pcall(function()
		activeStore:UpdateAsync(keyFor(player), function(old)
			if old and old.Lock and old.Lock.JobId ~= game.JobId then
				return nil -- another server took over; don't overwrite its data
			end
			return {
				Data = profile.Data,
				Lock = if release then nil else { JobId = game.JobId, Time = os.time() },
			}
		end)
	end)
	if not ok then
		warn("[DataService] Save failed for", player.Name, err)
	end
end

-- Mirror the values the client shows into player attributes and leaderstats.
local function syncAttributes(player: Player, profile: Profile)
	local data = profile.Data
	player:SetAttribute("Money", data.Money)
	player:SetAttribute("SettlementLevel", data.SettlementLevel)
	player:SetAttribute("Rebirths", data.Rebirths)

	local leaderstats = player:FindFirstChild("leaderstats")
	if leaderstats then
		local money = leaderstats:FindFirstChild("Cash") :: IntValue?
		if money then
			money.Value = data.Money
		end
	end
end

local function onPlayerAdded(player: Player)
	local data = loadData(player)
	local temporary = false
	if not data then
		if IS_STUDIO then
			warn(
				"[DataService] DataStore unavailable. Using temporary data (not saved). "
					.. "Enable 'Studio Access to API Services' in Game Settings > Security to save."
			)
			data = reconcile(defaultData())
			temporary = true
		else
			player:Kick("Your progress could not be loaded. Please rejoin.")
			return
		end
	end
	if not player.Parent then
		return
	end

	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"
	local money = Instance.new("IntValue")
	money.Name = "Cash"
	money.Parent = leaderstats
	leaderstats.Parent = player

	local profile: Profile = { Data = data :: { [string]: any }, Temporary = temporary }
	profiles[player] = profile
	syncAttributes(player, profile)
	player:SetAttribute("DataLoaded", true)

	for _, callback in loadedCallbacks do
		task.spawn(callback, player, profile)
	end
end

local function onPlayerRemoving(player: Player)
	if profiles[player] then
		saveData(player, true)
		profiles[player] = nil
	end
end

-- Public API -------------------------------------------------------------------

function DataService.Get(player: Player): { [string]: any }?
	local profile = profiles[player]
	return if profile then profile.Data else nil
end

-- Runs callback once the player's data is loaded (immediately if already loaded).
function DataService.OnLoaded(callback: (Player, Profile) -> ())
	table.insert(loadedCallbacks, callback)
	for player, profile in profiles do
		task.spawn(callback, player, profile)
	end
end

function DataService.AddMoney(player: Player, amount: number)
	local profile = profiles[player]
	if not profile then
		return
	end
	profile.Data.Money += math.floor(amount)
	syncAttributes(player, profile)
end

-- Returns true and takes the money only if the player can afford it.
function DataService.Spend(player: Player, amount: number): boolean
	local profile = profiles[player]
	if not profile or profile.Data.Money < amount then
		return false
	end
	profile.Data.Money -= amount
	syncAttributes(player, profile)
	return true
end

function DataService.Set(player: Player, key: string, value: any)
	local profile = profiles[player]
	if not profile then
		return
	end
	profile.Data[key] = value
	syncAttributes(player, profile)
end

-- Adds count of an item to the player's inventory (count may be negative to use items).
function DataService.AddItem(player: Player, id: string, count: number)
	local profile = profiles[player]
	if not profile then
		return
	end
	local inventory = profile.Data.Inventory
	local amount = math.max(0, (inventory[id] or 0) + count)
	inventory[id] = if amount > 0 then amount else nil
end

-- Shows the current values after a service changed the profile through a Core module.
function DataService.Refresh(player: Player)
	local profile = profiles[player]
	if profile then
		syncAttributes(player, profile)
	end
end

function DataService.Save(player: Player)
	task.spawn(saveData, player, false)
end

function DataService.Start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	task.spawn(function()
		while true do
			task.wait(Config.AutosaveInterval)
			for player in profiles do
				task.spawn(saveData, player, false)
			end
		end
	end)

	game:BindToClose(function()
		local pending = 0
		for player in profiles do
			pending += 1
			task.spawn(function()
				saveData(player, true)
				pending -= 1
			end)
		end
		local started = os.clock()
		while pending > 0 and os.clock() - started < 25 do
			task.wait(0.1)
		end
	end)
end

return DataService
