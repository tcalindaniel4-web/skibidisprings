--!strict
-- InventoryService: what each player carries and where it sits. The rules are in Items.Bag;
-- this service checks every request against them, so the client only asks.
--   Equipment: Weapon1, Weapon2 (hotbar keys 1 and 2), Armor, Mask, Backpack (a sports bag).
--   Bag: everything else you carry, in stacks. The sports bag you wear sets the size.
--   Pocket: the Safe Patch, one row of six cells, one stack per item.
--   Quick: hotbar keys 3-5 point at medical items and tools.
--   Stash: kits and modules for the plot. Vehicles: owned cars. Neither takes bag space.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(ReplicatedStorage.Shared.Items.Registry)
local Bag = require(ReplicatedStorage.Shared.Items.Bag)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(script.Parent.Remotes)
local DataService = require(script.Parent.DataService)
local ShiftService = require(script.Parent.ShiftService)
local Migration = require(script.Parent.Parent.Core.Migration)
local Deaths = require(script.Parent.Parent.Core.Deaths)

local InventoryService = {}

InventoryService.FullText = "Your bag is full. Drop something, use the Safe Patch or wear a bigger sports bag."

local function stateFor(data: any)
	local loadout = Bag.Loadout(data)
	local stacks, amounts = Bag.Stacks(data, loadout)
	return {
		Inventory = data.Inventory,
		Loadout = loadout,
		Stacks = stacks,
		Amounts = amounts,
		Capacity = Bag.Capacity(loadout),
		PocketSlots = Bag.PocketSize(data),
		AutoProtect = data.AutoProtect ~= false,
		Protected = Deaths.Left(data),
		Stash = data.Stash,
		Recovery = data.Recovery,
	}
end

-- Refreshing the bag never repairs the vest: the wear of each worn vest is kept in the save.
local function syncArmor(player: Player, data: any, loadout: Bag.Loadout)
	local vest = if loadout.Armor then Registry.ById[loadout.Armor] else nil
	local max = if vest then vest.Armor or 0 else 0
	player:SetAttribute("ArmorMax", max)
	if player:GetAttribute("WornVest") ~= loadout.Armor or player:GetAttribute("Armor") == nil then
		data.VestWear = data.VestWear or {}
		player:SetAttribute("WornVest", loadout.Armor)
		player:SetAttribute("Armor", if loadout.Armor then math.clamp(data.VestWear[loadout.Armor] or max, 0, max) else 0)
	end
end

-- Remembers how worn the vest is, so taking it off and on does not repair it.
function InventoryService.SetArmor(player: Player, value: number)
	local data = DataService.Get(player)
	local vest = data and Bag.Loadout(data).Armor
	if not data or not vest then
		return
	end
	local max = Registry.ById[vest].Armor or 0
	value = math.clamp(math.floor(value), 0, max)
	data.VestWear = data.VestWear or {}
	data.VestWear[vest] = if value < max then value else nil
	player:SetAttribute("Armor", value)
end

-- The whole bag was exchanged (a shift began or ended): the vest is read again.
function InventoryService.Swapped(player: Player)
	player:SetAttribute("Armor", nil)
	player:SetAttribute("WornVest", nil)
	InventoryService.Push(player)
end

-- MissionService listens here: items somebody had in hand or in the bag, for the collection.
InventoryService.Found = nil :: ((Player, { string }) -> ())?

function InventoryService.Push(player: Player)
	local data = DataService.Get(player)
	if not data then
		return
	end
	local loadout = Bag.Loadout(data)
	Bag.Tidy(data, loadout)
	if data.VestWear then
		for id in data.VestWear do
			if not data.Inventory[id] then
				data.VestWear[id] = nil
			end
		end
	end
	syncArmor(player, data, loadout)
	Remotes.InventoryState:FireClient(player, stateFor(data))
	if InventoryService.Found then
		local ids = {}
		for id in data.Inventory do
			table.insert(ids, id)
		end
		InventoryService.Found(player, ids)
	end
end

-- Loot of one cell may go straight to a free slot; bigger loot stays where the player sees it.
local function placesItself(id: string, fromLoot: boolean?): boolean
	return not fromLoot or Bag.Area(id) == 1
end

-- True if one more of this item would still fit.
function InventoryService.CanAdd(player: Player, id: string, fromLoot: boolean?, count: number?): boolean
	local data = DataService.Get(player)
	return data ~= nil and Registry.ById[id] ~= nil and Bag.TryAdd(data, id, count or 1, placesItself(id, fromLoot)) ~= nil
end

-- Adds items if they fit. The only way loot, pickups and grants enter the bag.
function InventoryService.Give(player: Player, id: string, count: number?, fromLoot: boolean?): boolean
	local data = DataService.Get(player)
	if not data or not Registry.ById[id] then
		return false
	end
	local amount = math.max(1, math.floor(count or 1))
	local loadout = Bag.TryAdd(data, id, amount, placesItself(id, fromLoot))
	if not loadout then
		return false
	end
	DataService.AddItem(player, id, amount)
	data.Loadout = loadout
	InventoryService.Push(player)
	return true
end

-- Takes items the player holds. False (and nothing taken) when there are too few.
function InventoryService.Take(player: Player, id: string, count: number?): boolean
	local data = DataService.Get(player)
	local amount = math.max(1, math.floor(count or 1))
	if not data or (data.Inventory[id] or 0) < amount then
		return false
	end
	DataService.AddItem(player, id, -amount)
	InventoryService.Push(player)
	return true
end

function InventoryService.Count(player: Player, id: string): number
	local data = DataService.Get(player)
	return if data then data.Inventory[id] or 0 else 0
end

-- Moves one loose copy out of the bag. Never an equipped item or the last pocket copy.
function InventoryService.Deposit(player: Player, id: string): boolean
	local data = DataService.Get(player)
	if not data or not Bag.Carried(id) then
		return false
	end
	local loadout = Bag.Loadout(data)
	if Bag.PocketKey(loadout, id) or (data.Inventory[id] or 0) <= Bag.Equipped(loadout, id) then
		return false
	end
	return InventoryService.Take(player, id)
end

-- Puts a found vest or sports bag on directly when it would not fit inside the bag.
function InventoryService.WearLoot(player: Player, id: string, target: string): boolean
	local data = DataService.Get(player)
	if not data or (target ~= "Armor" and target ~= "Backpack") or Bag.SlotOf(id) ~= target then
		return false
	end
	local trial: any = Bag.Copy(Bag.Loadout(data))
	if trial[target] == id or Bag.PocketKey(trial, id) then
		return false
	end
	local candidate = { Inventory = table.clone(data.Inventory) }
	candidate.Inventory[id] = (candidate.Inventory[id] or 0) + 1
	trial[target] = id
	if not Bag.Fits(candidate, trial) then
		return false
	end
	DataService.AddItem(player, id, 1)
	data.Loadout = trial
	InventoryService.Push(player)
	return true
end

local lastAction: { [Player]: { Count: number, Time: number } } = {}
local function tooFast(player: Player): boolean
	local entry = lastAction[player]
	local now = os.clock()
	if not entry or now - entry.Time > 1 then
		entry = { Count = 0, Time = now }
		lastAction[player] = entry
	end
	entry.Count += 1
	return entry.Count > 30
end

local function onAction(player: Player, action: unknown, a: unknown, b: unknown)
	local data = DataService.Get(player)
	if not data or typeof(action) ~= "string" or tooFast(player) then
		return
	end
	if action == "sync" then
		InventoryService.Push(player)
		return
	end

	local loadout = Bag.Loadout(data)
	Bag.Tidy(data, loadout)
	local trial: any = Bag.Copy(loadout)
	local inventory = data.Inventory

	if action == "discardLarge" then
		if typeof(a) ~= "string" or not Bag.Carried(a) or Bag.PocketKey(loadout, a) then
			return
		end
		if (inventory[a] or 0) <= Bag.Equipped(loadout, a) then
			return
		end
		InventoryService.Take(player, a)
		return
	elseif action == "recover" then
		if typeof(a) ~= "number" then
			return
		end
		local entry = data.Recovery[a]
		if entry and not Migration.TakeBack(data, a) then
			Remotes.Notify:FireClient(player, Bag.NeedText(entry.Id), "error")
		end
		InventoryService.Push(player)
		return
	elseif action == "equip" then
		-- (slot, id)
		if typeof(a) ~= "string" or typeof(b) ~= "string" or Bag.EquipSlots[a] == nil then
			return
		end
		if Bag.SlotOf(b) ~= Bag.EquipSlots[a] or trial[a] == b then
			return
		end
		trial[a] = nil
		if (inventory[b] or 0) - Bag.Equipped(trial, b) <= 0 then
			return -- every copy is already worn
		end
		trial[a] = b
	elseif action == "unequip" then
		if typeof(a) ~= "string" or Bag.EquipSlots[a] == nil then
			return
		end
		trial[a] = nil
	elseif action == "pocket" then
		if typeof(a) ~= "string" or not Bag.Carried(a) then
			return
		end
		if (inventory[a] or 0) - Bag.Equipped(trial, a) <= 0 then
			return
		end
		-- (id, cell?): a second request with a cell moves the item along the row.
		local cell = if typeof(b) == "number" and b % 1 == 0 then b else nil
		local before = Bag.PocketKey(trial, a)
		if before and not cell then
			return
		end
		if before then
			trial.Pocket[before] = nil
		end
		local reason = Bag.PatchRefuses(a)
		local spot = if reason then nil else Bag.PatchSpot(trial, a, cell)
		if not spot then
			Remotes.Notify:FireClient(player, reason or "There is no room for this in your Safe Patch.", "error")
			return
		end
		trial.Pocket[tostring(spot)] = a
	elseif action == "unpocket" then
		local key = if typeof(a) == "string" then Bag.PocketKey(trial, a) else nil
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
		if index < 1 or index > Config.Inventory.QuickSlots or Bag.SlotOf(b) ~= "Quick" or (inventory[b] or 0) < 1 then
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

	if not Bag.Fits(data, trial) then
		Remotes.Notify:FireClient(player, InventoryService.FullText, "error")
		InventoryService.Push(player)
		return
	end
	data.Loadout = trial
	InventoryService.Push(player)
	if action == "equip" or action == "quick" then
		ShiftService.Note(player, "Equipped", 1)
	end
end

function InventoryService.Start()
	Remotes.InventoryAction.OnServerEvent:Connect(onAction)
	game:GetService("Players").PlayerRemoving:Connect(function(player: Player)
		lastAction[player] = nil
	end)
	DataService.OnLoaded(function(player: Player)
		InventoryService.Push(player)
	end)

	-- Studio only: ServerStorage.DevGrantItem:Invoke(player, itemId, count) gives items for
	-- testing the inventory screens. Never exists in a live server.
	if game:GetService("RunService"):IsStudio() then
		local grant = Instance.new("BindableFunction")
		grant.Name = "DevGrantItem"
		grant.OnInvoke = function(player: Player, id: string, count: number?)
			local item = Registry.Resolve(id)
			return item ~= nil and InventoryService.Give(player, item.Id, count)
		end
		grant.Parent = game:GetService("ServerStorage")
	end
end

return InventoryService
