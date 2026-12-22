--!strict
-- InventoryService: what each player carries and where it sits.
--   Equipment: Weapon1, Weapon2 (also hotbar keys 1 and 2), Armor (a vest), Backpack.
--   Backpack: loose gear and collectibles occupy their full footprint; the backpack you wear sets how many.
--   Pocket: a few places of its own; stacks there don't take a backpack place.
--   Quick: hotbar keys 3-5 point at medical items and thief tools.
-- The counts stay in DataService's Inventory ([itemId] = how many); this service only keeps
-- the Loadout (where things sit) and checks every change, so the client only asks.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(script.Parent.Remotes)
local DataService = require(script.Parent.DataService)

local InventoryService = {}

local settings = Config.Inventory
local EQUIP_SLOTS = { Weapon1 = "Weapon", Weapon2 = "Weapon", Armor = "Armor", Mask = "Mask", Backpack = "Backpack" }
local FULL_TEXT = "Ghiozdanul e plin. Pune ceva în buzunar sau ia un rucsac mai mare."

-- Catalog order, so the backpack is always sorted the same way.
local ORDER: { [string]: number } = {}
for index, item in Config.BlackMarket.Items do
	ORDER[item.Id] = index
end

type Loadout = {
	Weapon1: string?,
	Weapon2: string?,
	Armor: string?,
	Mask: string?,
	Backpack: string?,
	Quick: { [string]: string }, -- "1".."3" = hotbar keys 3..5 (string keys save cleanly)
	Pocket: { [string]: string }, -- "1".."4"
}

local function slotOf(id: string): string?
	local info = Config.ItemSlots[id]
	return if info then info.Slot else nil
end

-- Carried items can be in the backpack; base items (vehicles, defense, blueprints) can't.
local function isCarried(id: string): boolean
	local item = Config.BlackMarketById[id]
	return item ~= nil and settings.Carried[item.Category] == true and slotOf(id) ~= "Upgrade"
end

local function loadoutOf(data: { [string]: any }): Loadout
	local loadout = data.Loadout
	if typeof(loadout) ~= "table" then
		loadout = {}
		data.Loadout = loadout
	end
	if typeof(loadout.Quick) ~= "table" then
		loadout.Quick = {}
	end
	if typeof(loadout.Pocket) ~= "table" then
		loadout.Pocket = {}
	end
	return loadout
end

local function copyLoadout(loadout: Loadout): Loadout
	return {
		Weapon1 = loadout.Weapon1,
		Weapon2 = loadout.Weapon2,
		Armor = loadout.Armor,
		Mask = loadout.Mask,
		Backpack = loadout.Backpack,
		Quick = table.clone(loadout.Quick),
		Pocket = table.clone(loadout.Pocket),
	}
end

local function equippedCount(loadout: Loadout, id: string): number
	local count = 0
	for slot in EQUIP_SLOTS do
		if (loadout :: any)[slot] == id then
			count += 1
		end
	end
	return count
end

local function pocketKey(loadout: Loadout, id: string): string?
	for key, value in loadout.Pocket do
		if value == id then
			return key
		end
	end
	return nil
end

local function capacityOf(loadout: Loadout): number
	local bag = loadout.Backpack and Config.BlackMarketById[loadout.Backpack]
	return if bag and bag.Slots then bag.Slots else settings.BaseSlots
end

local function pocketSlotsOf(data: { [string]: any }): number
	local patched = (data.Inventory.PocketPatch or 0) > 0
	return settings.PocketSlots + (if patched then settings.PocketBonus else 0)
end

-- Stacks that take a backpack place, in catalog order.
local function backpackStacks(data: { [string]: any }, loadout: Loadout): { string }
	local list = {}
	for id, count in data.Inventory do
		if isCarried(id) and not pocketKey(loadout, id) and count - equippedCount(loadout, id) > 0 then
			local copies = if Config.Area(id)>1 then count-equippedCount(loadout,id) else 1
			for _=1,copies do table.insert(list,id) end
		end
	end
	table.sort(list, function(a, b)
		if ORDER[a]==ORDER[b] then return a<b end
		return (ORDER[a] or 0) < (ORDER[b] or 0)
	end)
	return list
end

-- Drops whatever points at items the player no longer has (sold, used, lost).
local function tidy(data: { [string]: any }, loadout: Loadout)
	local inventory = data.Inventory
	if loadout.Weapon1 and loadout.Weapon1 == loadout.Weapon2 and (inventory[loadout.Weapon1] or 0) < 2 then
		loadout.Weapon2 = nil
	end
	for slot in EQUIP_SLOTS do
		local id = (loadout :: any)[slot]
		if id and (inventory[id] or 0) < 1 then
			(loadout :: any)[slot] = nil
		end
	end
	for key, id in loadout.Pocket do
		if (inventory[id] or 0) - equippedCount(loadout, id) <= 0 then
			loadout.Pocket[key] = nil
		end
	end
	for key, id in loadout.Quick do
		if (inventory[id] or 0) < 1 then
			loadout.Quick[key] = nil
		end
	end
end

-- A loadout is valid when the backpack and pocket hold everything put in them.
local function fits(data: { [string]: any }, loadout: Loadout): boolean
	local pocketCount = 0
	for _ in loadout.Pocket do
		pocketCount += 1
	end
	local _, _, last = Config.Pack(backpackStacks(data, loadout))
	return last <= capacityOf(loadout) and pocketCount <= pocketSlotsOf(data)
end

local function stateFor(data: { [string]: any })
	local loadout = loadoutOf(data)
	return {
		Inventory = data.Inventory,
		Loadout = loadout,
		Stacks = backpackStacks(data, loadout),
		Capacity = capacityOf(loadout),
		PocketSlots = pocketSlotsOf(data),
	}
end

-- Inventory refreshes must preserve damage to the current vest.
local function syncArmor(player: Player, loadout: Loadout)
	local vest = loadout.Armor and Config.ItemSlots[loadout.Armor]
	local max = if vest and vest.Armor then vest.Armor else 0
	player:SetAttribute("ArmorMax", max)
	if player:GetAttribute("WornVest") ~= loadout.Armor or player:GetAttribute("Armor") == nil then
		player:SetAttribute("WornVest",loadout.Armor)
		player:SetAttribute("Armor", max)
	end
end

function InventoryService.Push(player: Player)
	local data = DataService.Get(player)
	if not data then
		return
	end
	local loadout = loadoutOf(data)
	tidy(data, loadout)
	syncArmor(player, loadout)
	Remotes.InventoryState:FireClient(player, stateFor(data))
end

-- Puts a newly gained item where it is most useful: an empty weapon/vest/backpack slot, a
-- bigger backpack than the one worn, or a free hotbar key. Works on the loadout passed in.
local function autoPlace(data: { [string]: any }, loadout: Loadout, id: string)
	local slot = slotOf(id)
	local count = data.Inventory[id] or 0
	if slot == "Weapon" then
		if not loadout.Weapon1 then
			loadout.Weapon1 = id
		elseif not loadout.Weapon2 and (loadout.Weapon1 ~= id or count >= 2) then
			loadout.Weapon2 = id
		end
	elseif slot == "Armor" then
		if not loadout.Armor then
			loadout.Armor = id
		end
	elseif slot == "Mask" then
		if not loadout.Mask then
			loadout.Mask = id
		end
	elseif slot == "Backpack" then
		local new = Config.BlackMarketById[id]
		if new and new.Slots and new.Slots > capacityOf(loadout) then
			loadout.Backpack = id
		end
	elseif slot == "Quick" then
		for _, value in loadout.Quick do
			if value == id then
				return
			end
		end
		for index = 1, settings.QuickSlots do
			local key = tostring(index)
			if not loadout.Quick[key] then
				loadout.Quick[key] = id
				return
			end
		end
	end
end

-- True if one more of this item would still fit (checked before a purchase charges money).
function InventoryService.CanAdd(player: Player, id: string, fromLoot: boolean?): boolean
	local data = DataService.Get(player)
	if not data then
		return false
	end
	if not isCarried(id) then
		return true
	end
	local before = data.Inventory[id]
	data.Inventory[id] = (before or 0) + 1
	local trial = copyLoadout(loadoutOf(data))
	if not fromLoot or Config.Area(id)==1 then autoPlace(data, trial, id) end
	local ok = fits(data, trial)
	data.Inventory[id] = before
	return ok
end

-- Call after DataService.AddItem: places the item and updates the client.
function InventoryService.ItemAdded(player: Player, id: string, fromLoot: boolean?)
	local data = DataService.Get(player)
	if not data then
		return
	end
	local loadout = loadoutOf(data)
	local trial = copyLoadout(loadout)
	if not fromLoot or Config.Area(id)==1 then autoPlace(data, trial, id) end
	if fits(data, trial) then
		data.Loadout = trial
	end
	InventoryService.Push(player)
end

-- Move a single loose copy. Never export an equipped item or a pocket stack.
function InventoryService.Deposit(player: Player,id: string): boolean
	local data=DataService.Get(player)
	if not data or not isCarried(id) then return false end
	local loadout=loadoutOf(data)
	if pocketKey(loadout,id) or (data.Inventory[id] or 0)<=equippedCount(loadout,id) then return false end
	DataService.AddItem(player,id,-1)
	InventoryService.Push(player)
	return true
end

function InventoryService.WearLoot(player: Player,id: string,target: string): boolean
	local data=DataService.Get(player)
	if not data or (target~="Armor" and target~="Backpack") or slotOf(id)~=target then return false end
	local trial=copyLoadout(loadoutOf(data))
	if (trial :: any)[target]==id or pocketKey(trial,id) then return false end
	local candidate=table.clone(data)
	candidate.Inventory=table.clone(data.Inventory)
	candidate.Inventory[id]=(candidate.Inventory[id] or 0)+1
	local gear:any=trial
	gear[target]=id
	if not fits(candidate,trial) then return false end
	DataService.AddItem(player,id,1)
	data.Loadout=trial
	InventoryService.Push(player)
	return true
end

InventoryService.FullText = FULL_TEXT

local function onAction(player: Player, action: unknown, a: unknown, b: unknown)
	local data = DataService.Get(player)
	if not data or typeof(action) ~= "string" then
		return
	end
	if action == "sync" then
		InventoryService.Push(player)
		return
	end

	local loadout = loadoutOf(data)
	tidy(data, loadout)
	local trial = copyLoadout(loadout)
	local inventory = data.Inventory

	if action == "discardLarge" then
		if typeof(a) ~= "string" or not isCarried(a) or pocketKey(loadout,a) then return end
		if Config.Area(a)==1 and not Config.BlackMarketById[a].LootOnly then return end
		if (inventory[a] or 0) <= equippedCount(loadout,a) then return end
		DataService.AddItem(player,a,-1)
		InventoryService.Push(player)
		return
	elseif action == "equip" then
		-- (slot, id): Weapon1 / Weapon2 / Armor / Mask / Backpack
		if typeof(a) ~= "string" or typeof(b) ~= "string" or EQUIP_SLOTS[a] == nil then
			return
		end
		if slotOf(b) ~= EQUIP_SLOTS[a] or (trial :: any)[a] == b then
			return
		end
		(trial :: any)[a] = nil
		if (inventory[b] or 0) - equippedCount(trial, b) <= 0 then
			return -- every copy is already worn
		end
		(trial :: any)[a] = b
	elseif action == "unequip" then
		if typeof(a) ~= "string" or EQUIP_SLOTS[a] == nil then
			return
		end
		(trial :: any)[a] = nil
	elseif action == "pocket" then
		if typeof(a) ~= "string" or not isCarried(a) or Config.Area(a)>1 or pocketKey(trial, a) then
			return
		end
		if (inventory[a] or 0) - equippedCount(trial, a) <= 0 then
			return
		end
		local free: string? = nil
		for index = 1, pocketSlotsOf(data) do
			if not trial.Pocket[tostring(index)] then
				free = tostring(index)
				break
			end
		end
		if not free then
			Remotes.Notify:FireClient(player, "Buzunarul e plin.", "error")
			return
		end
		trial.Pocket[free] = a
	elseif action == "unpocket" then
		local key = if typeof(a) == "string" then pocketKey(trial, a) else nil
		if not key then
			return
		end
		trial.Pocket[key] = nil
	elseif action == "quick" then
		-- (index 1..3, id)
		if typeof(a) ~= "number" or typeof(b) ~= "string" then
			return
		end
		local index = math.floor(a)
		if index < 1 or index > settings.QuickSlots or slotOf(b) ~= "Quick" or (inventory[b] or 0) < 1 then
			return
		end
		for key, value in trial.Quick do
			if value == b then
				trial.Quick[key] = nil
			end
		end
		trial.Quick[tostring(index)] = b
	elseif action == "unquick" then
		if typeof(a) ~= "number" then
			return
		end
		trial.Quick[tostring(math.floor(a))] = nil
	else
		return
	end

	if not fits(data, trial) then
		Remotes.Notify:FireClient(player, FULL_TEXT, "error")
		InventoryService.Push(player)
		return
	end
	data.Loadout = trial
	InventoryService.Push(player)
end

function InventoryService.Start()
	Remotes.InventoryAction.OnServerEvent:Connect(onAction)
	DataService.OnLoaded(function(player: Player)
		InventoryService.Push(player)
	end)

	-- Studio only: ServerStorage.DevGrantItem:Invoke(player, itemId, count) gives items for
	-- testing the inventory screens. Never exists in a live server.
	if game:GetService("RunService"):IsStudio() then
		local grant = Instance.new("BindableFunction")
		grant.Name = "DevGrantItem"
		grant.OnInvoke = function(player: Player, id: string, count: number?)
			if not DataService.Get(player) or not Config.BlackMarketById[id] then
				return false
			end
			DataService.AddItem(player, id, count or 1)
			InventoryService.ItemAdded(player, id)
			return true
		end
		grant.Parent = game:GetService("ServerStorage")
	end
end

return InventoryService