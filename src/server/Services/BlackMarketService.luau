--!strict
-- BlackMarketService: researching and buying items at the Black Market.
--   Research = pay once to unlock an item for good. Buy = pay each time for one more.
--   Both need the item's Settlement level. Trading is accepted only shortly after the trailer
--   in Triple T Motel opened the window and while the player is still near it, or, from
--   Settlement level Config.BlackMarket.LaptopLevel, from the player's own base (the laptop).
-- Items are catalogued in Config.BlackMarket. They go to the inventory; what they do comes
-- with the systems that use them (combat, vehicles, raids, farm).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local Remotes = require(script.Parent.Remotes)
local DataService = require(script.Parent.DataService)
local InventoryService = require(script.Parent.InventoryService)
local WorldBuilder = require(script.Parent.WorldBuilder)

local BlackMarketService = {}

local settings = Config.BlackMarket
local openedAt: { [Player]: number } = {}
local trailer: BasePart? = nil

local function nearTrailer(player: Player): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (trailer and root and root:IsA("BasePart")) then
		return false
	end
	return (root.Position - trailer.Position).Magnitude <= settings.Reach + trailer.Size.Magnitude / 2
end

-- The laptop in your base: Settlement level high enough and standing in the Settlement zone.
local function hasLaptop(player: Player, data: { [string]: any }): boolean
	return data.SettlementLevel >= settings.LaptopLevel and player:GetAttribute("Location") == "Settlement"
end

local function canTrade(player: Player, data: { [string]: any }): boolean
	if hasLaptop(player, data) then
		return true
	end
	-- Opened at the trailer and still standing next to it. The time window only limits how long a
	-- player who walked away keeps the trailer's permission; standing at the trailer renews it.
	local opened = openedAt[player]
	if opened == nil or not nearTrailer(player) then
		return false
	end
	openedAt[player] = os.clock()
	return true
end

local function stateFor(player: Player, data: { [string]: any })
	return {
		CanTrade = canTrade(player, data),
		LaptopLevel = settings.LaptopLevel,
		Unlocked = data.Unlocked,
		Inventory = data.Inventory,
	}
end

local function onAction(player: Player, action: unknown, id: unknown)
	local data = DataService.Get(player)
	if not data or typeof(id) ~= "string" or (action ~= "research" and action ~= "buy") then
		return
	end
	local item = Config.BlackMarketById[id]
	if not item or item.LootOnly then
		return
	end
	if not canTrade(player, data) then
		Remotes.Notify:FireClient(player, "Mergi la remorca Black Market din Triple T Motel ca să cumperi.", "warning")
		Remotes.BlackMarketState:FireClient(player, stateFor(player, data))
		return
	end
	if data.SettlementLevel < item.Level then
		Remotes.Notify:FireClient(player, item.Name .. " necesită Settlement nivel " .. item.Level .. ".", "error")
		return
	end

	local researched = data.Unlocked[id] == true or item.Research == 0
	if action == "research" then
		if researched then
			return -- already unlocked (e.g. a double click); never charge twice
		end
		if not DataService.Spend(player, item.Research) then
			Remotes.Notify:FireClient(player, "Cercetarea costă " .. Format.Money(item.Research) .. ". Nu ai destui bani.", "error")
			return
		end
		DataService.Unlock(player, id)
		Remotes.Notify:FireClient(player, "Ai deblocat „" .. item.Name .. "”. Acum îl poți cumpăra.", "success")
	else
		if not researched then
			Remotes.Notify:FireClient(player, "Cercetează „" .. item.Name .. "” înainte să-l cumperi.", "error")
			return
		end
		if item.MaxOwned and (data.Inventory[id] or 0) >= item.MaxOwned then
			Remotes.Notify:FireClient(player, "Ai deja „" .. item.Name .. "”.", "warning")
			return
		end
		if not InventoryService.CanAdd(player, id) then
			Remotes.Notify:FireClient(player, InventoryService.FullText, "error")
			return
		end
		if not DataService.Spend(player, item.Price) then
			Remotes.Notify:FireClient(player, item.Name .. " costă " .. Format.Money(item.Price) .. ". Nu ai destui bani.", "error")
			return
		end
		DataService.AddItem(player, id, 1)
		InventoryService.ItemAdded(player, id)
		Remotes.Notify:FireClient(player, "Ai cumpărat „" .. item.Name .. "”.", "success")
	end
	DataService.Save(player)
	Remotes.BlackMarketState:FireClient(player, stateFor(player, data))
end

function BlackMarketService.Start()
	local motel = WorldBuilder.GetMap("Motel")
	local found = motel and motel:FindFirstChild("BlackMarket", true)
	local prompt = found and found:FindFirstChildOfClass("ProximityPrompt")
	if found and found:IsA("BasePart") and prompt then
		trailer = found
		prompt.ActionText = "Deschide Black Market"
		prompt.Triggered:Connect(function(player: Player)
			local data = DataService.Get(player)
			if not data then
				return
			end
			openedAt[player] = os.clock()
			Remotes.OpenBlackMarket:FireClient(player, stateFor(player, data))
		end)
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
		openedAt[player] = nil
	end)
end

return BlackMarketService