--!strict
-- Remotes: creates the RemoteEvents the client and server talk through.
-- Lives in ReplicatedStorage.Remotes so the client can WaitForChild it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local folder = Instance.new("Folder")
folder.Name = "Remotes"

local function makeEvent(name: string): RemoteEvent
	local event = Instance.new("RemoteEvent")
	event.Name = name
	event.Parent = folder
	return event
end

local Remotes = {
	OpenWorldMap = makeEvent("OpenWorldMap"), -- server -> client: show the world map
	Travel = makeEvent("Travel"), -- client -> server: (destination, mode)
	Notify = makeEvent("Notify"), -- server -> client: (text, kind?) message on screen; kind: info/success/error/money/warning
	OpenTitleOffice = makeEvent("OpenTitleOffice"), -- server -> client: show the Settlement title window at the office
	BuyTitle = makeEvent("BuyTitle"), -- client -> server: buy the next Settlement title (only right after the office was opened)
	OpenBlackMarket = makeEvent("OpenBlackMarket"), -- server -> client: (state) open the Black Market window
	BlackMarketState = makeEvent("BlackMarketState"), -- server -> client: (state) unlocks/inventory changed
	BlackMarketAction = makeEvent("BlackMarketAction"), -- client -> server: (action, item id, price seen, request id, slot)
	RequestBlackMarket = makeEvent("RequestBlackMarket"), -- client -> server: side-menu button asks for the window
	Catapult = makeEvent("Catapult"), -- client -> server: (pad) asks to launch; server -> client: (pad) go
	InventoryState = makeEvent("InventoryState"), -- server -> client: (state) what you carry and where it sits
	InventoryAction = makeEvent("InventoryAction"), -- client -> server: (action, a, b) equip/unequip/pocket/unpocket/quick/unquick/sync
	PickedUp = makeEvent("PickedUp"), -- server -> client: (item id, count, left) picked up by hand
	HandsAction = makeEvent("HandsAction"), -- client -> server: ("putdown") what the hands should do
	BuildState = makeEvent("BuildState"), -- server -> client: (state) your plot: land, what stands on it, kits in storage
	BuildAction = makeEvent("BuildAction"), -- client -> server: (action, ...) place/move/store/color/upgrade/quote/sync
	OpenStation = makeEvent("OpenStation"), -- server -> client: (state) open the window of a station on your plot
	StationState = makeEvent("StationState"), -- server -> client: (state) the open station changed
	StationAction = makeEvent("StationAction"), -- client -> server: (action, key, ...) what to do at a station
	CityState = makeEvent("CityState"), -- server -> client: (kind, payload) alarm/pulse/death/visit/job
	CityAction = makeEvent("CityAction"), -- client -> server: (action, value) press/leave/ticket/autoprotect/canceljob
	OpenDesk = makeEvent("OpenDesk"), -- server -> client: (state) a buyer, the bank desk or the job board
	DeskAction = makeEvent("DeskAction"), -- client -> server: (action, a, b) quote/sell/open/deposit/withdraw/job
	LayoutState = makeEvent("LayoutState"), -- server -> client: (state) saved plans, a quote for one of them
	LayoutAction = makeEvent("LayoutAction"), -- client -> server: (action, slot, ...) save/rename/copy/delete/show/build/code/import
	RebirthState = makeEvent("RebirthState"), -- server -> client: (state) what a Rebirth takes and gives, the token tree
	RebirthAction = makeEvent("RebirthAction"), -- client -> server: (action, a, b, c) open/commit/spend
	CrewState = makeEvent("CrewState"), -- server -> client: (kind, state) squad/clan/ping
	CrewAction = makeEvent("CrewAction"), -- client -> server: (kind, action, ...) what to do in the squad or clan
	PatrolState = makeEvent("PatrolState"), -- server -> client: (kind, state) duty/incident/close/down/hands
	PatrolAction = makeEvent("PatrolAction"), -- client -> server: (action, value) respond/ignore/surrender/quit/queue
	HeistState = makeEvent("HeistState"), -- server -> client: (state) the terminal in front of you
	HeistAction = makeEvent("HeistAction"), -- client -> server: (action, a, b) start/pick/press/leave
	SeasonState = makeEvent("SeasonState"), -- server -> client: (state) XP, level and claimed rewards
	SeasonAction = makeEvent("SeasonAction"), -- client -> server: (action, level, lane, request id) open/claim/all
	MissionState = makeEvent("MissionState"), -- server -> client: (state) missions, achievements and the collection
	MissionAction = makeEvent("MissionAction"), -- client -> server: (action, mission id) open/swap/skip/replay
	PresetState = makeEvent("PresetState"), -- server -> client: (state) the five saved outfits with what is missing
	PresetAction = makeEvent("PresetAction"), -- client -> server: (action, slot, value, request id) open/save/equip/buy/delete
	SettingsState = makeEvent("SettingsState"), -- server -> client: (values) saved settings
	SettingsAction = makeEvent("SettingsAction"), -- client -> server: (values) all settings, checked by Shared.Preferences
	SpawnCar = makeEvent("SpawnCar"), -- client -> server: put my car next to me (CarService; optional car Id, default Supercar)
}

folder.Parent = ReplicatedStorage

return Remotes
