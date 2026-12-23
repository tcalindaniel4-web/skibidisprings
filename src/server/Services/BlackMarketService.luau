--!strict
-- BlackMarketService: the Black Market window on the server. The rules are in Core.Shop.
--   Trading is accepted next to the trailer in Triple T Motel, or, from Settlement level
--   Config.BlackMarket.LaptopLevel, from the player's own base (the laptop).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Registry = require(ReplicatedStorage.Shared.Items.Registry)
local Shop = require(script.Parent.Parent.Core.Shop)
local Remotes = require(script.Parent.Remotes)
local DataService = require(script.Parent.DataService)
local InventoryService = require(script.Parent.InventoryService)
local ShiftService = require(script.Parent.ShiftService)
local WorldBuilder = require(script.Parent.WorldBuilder)

local BlackMarketService = {}

local settings = Config.BlackMarket
local vendors: { BasePart } = {}
local busy: { [Player]: boolean } = {}

local function nearVendor(player: Player): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return false
	end
	for _, vendor in vendors do
		if vendor.Parent and (root.Position - vendor.Position).Magnitude <= settings.Reach + vendor.Size.Magnitude / 2 then
			return true
		end
	end
	return false
end

local function canTrade(player: Player, data: any): boolean
	if data.SettlementLevel >= settings.LaptopLevel and player:GetAttribute("Location") == "Settlement" then
		return true
	end
	return nearVendor(player)
end

BlackMarketService.CanTrade = canTrade

local function stateFor(player: Player, data: any)
	return {
		CanTrade = canTrade(player, data),
		LaptopLevel = settings.LaptopLevel,
		Unlocked = data.Unlocked,
		Inventory = data.Inventory,
		Loadout = data.Loadout,
		Stash = data.Stash,
		Vehicles = data.Vehicles,
	}
end

local function push(player: Player, data: any, result: any?)
	local state: any = stateFor(player, data)
	state.Result = result
	Remotes.BlackMarketState:FireClient(player, state)
end

local DONE = {
	research = "Researched: ",
	buy = "Bought: ",
	upgrade = "Upgraded to: ",
}

-- (action, item id, price the player saw, request id, which copy to upgrade)
local function onAction(player: Player, action: unknown, id: unknown, cost: unknown, op: unknown, slot: unknown)
	local data = DataService.Get(player)
	if not data or busy[player] or typeof(action) ~= "string" or typeof(id) ~= "string" or typeof(cost) ~= "number" or typeof(op) ~= "string" then
		return
	end
	if not canTrade(player, data) then
		push(player, data, { Ok = false, Why = "Place", Reason = "Go to the Black Market trailer at Triple T Motel to trade." })
		return
	end
	busy[player] = true
	local ok, result = pcall(Shop.Commit, data, action, id, slot, cost, op)
	busy[player] = nil
	if not ok then
		warn("[BlackMarketService]", result)
		return
	end
	if result.Ok then
		local item = Registry.ById[id]
		DataService.Refresh(player)
		InventoryService.Push(player)
		DataService.Save(player)
		if action == "buy" and not result.Again then
			ShiftService.Note(player, "Bought", 1)
		end
		local where = if action == "buy" and Shop.Delivery(item) == "Stash" then " • stored for your plot" else ""
		Remotes.Notify:FireClient(player, DONE[action] .. item.Name .. where, "success")
	elseif result.Reason then
		Remotes.Notify:FireClient(player, result.Reason, "error")
	end
	push(player, data, result)
end

-- Opens the window for a player standing at a vendor (a part with a ProximityPrompt).
function BlackMarketService.AddVendor(part: BasePart, prompt: ProximityPrompt)
	table.insert(vendors, part)
	prompt.ActionText = "Open Black Market"
	prompt.Triggered:Connect(function(player: Player)
		local data = DataService.Get(player)
		if data then
			Remotes.OpenBlackMarket:FireClient(player, stateFor(player, data))
		end
	end)
end

function BlackMarketService.Start()
	local motel = WorldBuilder.GetMap("Motel")
	local found = motel and motel:FindFirstChild("BlackMarket", true)
	local prompt = found and found:FindFirstChildOfClass("ProximityPrompt")
	if found and found:IsA("BasePart") and prompt then
		BlackMarketService.AddVendor(found, prompt)
	else
		warn("[BlackMarketService] Motel.BlackMarket is missing, is not a part, or has no ProximityPrompt")
	end

	-- Side-menu button: always opens the window; trading only where allowed.
	Remotes.RequestBlackMarket.OnServerEvent:Connect(function(player: Player)
		local data = DataService.Get(player)
		if data then
			Remotes.OpenBlackMarket:FireClient(player, stateFor(player, data))
		end
	end)

	Remotes.BlackMarketAction.OnServerEvent:Connect(onAction)
	Players.PlayerRemoving:Connect(function(player: Player)
		busy[player] = nil
	end)
end

return BlackMarketService
