--!strict
-- InventoryState: the client's copy of what you carry (sent by InventoryService), plus which
-- hotbar key is selected. The HUD hotbar and the Inventory window both read it from here.
--   Hotbar keys: 1 = Weapon 1, 2 = Weapon 2, 3-5 = quick items (medical, thief tools).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Guns = require(ReplicatedStorage.Shared.Items.Guns)

local InventoryState = {}
local player = game:GetService("Players").LocalPlayer

export type Loadout = {
	Weapon1: string?,
	Weapon2: string?,
	Armor: string?,
	Mask: string?,
	Backpack: string?,
	Quick: { [string]: string },
	Pocket: { [string]: string },
}

export type State = {
	Inventory: { [string]: number },
	Loadout: Loadout,
	Stacks: { string },
	Amounts: { number },
	Capacity: number,
	PocketSlots: number,
	AutoProtect: boolean,
	Stash: { [string]: number },
	Recovery: { { Id: string, Count: number, Reason: string } },
}

InventoryState.Current = {
	Inventory = {},
	Loadout = { Quick = {}, Pocket = {} },
	Stacks = {},
	Amounts = {},
	Stash = {},
	Recovery = {},
	Capacity = Config.Inventory.BaseSlots,
	PocketSlots = Config.Inventory.PocketSlots,
	AutoProtect = true,
} :: State

InventoryState.Selected = 1 -- hotbar key 1..5

local changed = Instance.new("BindableEvent")
InventoryState.Changed = changed.Event -- fires after a new state or a new selected key

local actionEvent: RemoteEvent? = nil

-- Asks the server to move something (see InventoryService for the actions).
function InventoryState.Act(action: string, a: any?, b: any?)
	if actionEvent then
		actionEvent:FireServer(action, a, b)
	end
end

-- The item id on hotbar key 1..5 (nil = empty).
function InventoryState.HotbarItem(index: number): string?
	local loadout = InventoryState.Current.Loadout
	if index == 1 then
		return if player:GetAttribute("AKTest") then "AssaultRifle" else loadout.Weapon1
	elseif index == 2 then
		return loadout.Weapon2
	end
	return loadout.Quick[tostring(index - 2)]
end

function InventoryState.Count(id: string): number
	return InventoryState.Current.Inventory[id] or 0
end

-- Rounds a weapon can use: its ammo boxes in rounds.
function InventoryState.Ammo(id: string): number?
	local info = Config.ItemSlots[id]
	if not info or not info.Ammo then
		return nil
	end
	return InventoryState.Count(info.Ammo) * Guns.Box(info.Ammo)
end

function InventoryState.Select(index: number)
	InventoryState.Selected = math.clamp(index, 1, 2 + Config.Inventory.QuickSlots)
	changed:Fire()
end

function InventoryState.Start()
	for _,key in {"AKTest","AKMag","AKReserve","AKReload"} do
		player:GetAttributeChangedSignal(key):Connect(function() changed:Fire() end)
	end
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local stateEvent = remotes:WaitForChild("InventoryState") :: RemoteEvent
	actionEvent = remotes:WaitForChild("InventoryAction") :: RemoteEvent
	stateEvent.OnClientEvent:Connect(function(state: State)
		InventoryState.Current = state
		changed:Fire()
	end)
	InventoryState.Act("sync")
end

return InventoryState
