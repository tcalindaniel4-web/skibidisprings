--!strict
-- Client entry point: builds the interface ("Neon Heist" style). Each screen lives in its own
-- module under UI/:
--   Theme           colors, fonts, sizes, animations (change the look here)
--   Kit             shared building blocks: panels, buttons, slots, key chips, windows
--   Hud             location chip, arrival banner, money, Criminal status card
--   Hotbar          bottom: held item, health/armor, hotbar 1-5, pocket, ammo
--   SideMenu        the menu bars on the left
--   Inventory       the inventory window (equipment, sports bag, pocket, hotbar)
--   InventoryState  the client's copy of the inventory (from InventoryService)
--   Toasts          messages from the server
--   WorldMap        the exit-gate travel window
--   TitleOffice     buying Settlement titles
--   BlackMarket     researching and buying items
--   BuildMode       placing and upgrading things on your own plot (key N)
--   LayoutPanel     saved plans of the plot, inside Build Mode
--   RebirthPage     what a Rebirth takes and gives, and the token tree
--   City            alarms, fuse box, deaths, contracts and the summary of a visit
--   Desk            buyers, the bank and the job board
--   Crew            the squad of this evening and the clan
--   Patrol          cards of the SSPD, being down, hands up
--   Terminal        the screens of a heist
--   SeasonPage      the Battle Pass (drawn inside the lobby dialog)
--   MissionsPage    missions, achievements and the collection (same dialog)
--   SettingsPage    camera, interface and accessibility settings (same dialog)
--   PresetsPage     five saved outfits (same dialog)
--   GuideCard       the first steps of a new player
--   Parts           small pieces shared by the newer windows
--   Station         the windows of Grow Stations, machines, Counting Stations and storage
-- The "Car" bar (V) spawns your Supercar (CarService); driving is in Cars.client.luau.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Icons = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Icons"))

local UI = script.Parent:WaitForChild("UI")
local Kit = require(UI:WaitForChild("Kit"))
local Theme = require(UI:WaitForChild("Theme"))
local Hud = require(UI:WaitForChild("Hud"))
local Hotbar = require(UI:WaitForChild("Hotbar"))
local SideMenu = require(UI:WaitForChild("SideMenu"))
local Toasts = require(UI:WaitForChild("Toasts"))
local WorldMap = require(UI:WaitForChild("WorldMap"))
local TitleOffice = require(UI:WaitForChild("TitleOffice"))
local BlackMarket = require(UI:WaitForChild("BlackMarket"))
local BuildMode = require(UI:WaitForChild("BuildMode"))
local Station = require(UI:WaitForChild("Station"))
local Desk = require(UI:WaitForChild("Desk"))
local City = require(UI:WaitForChild("City"))
local Crew = require(UI:WaitForChild("Crew"))
local Patrol = require(UI:WaitForChild("Patrol"))
local Terminal = require(UI:WaitForChild("Terminal"))
local RebirthPage = require(UI:WaitForChild("RebirthPage"))
local Inventory = require(UI:WaitForChild("Inventory"))
local InventoryState = require(UI:WaitForChild("InventoryState"))

local player = Players.LocalPlayer

while not player:GetAttribute("Playing") do player:GetAttributeChangedSignal("Playing"):Wait() end
local hudGui = Kit.make("ScreenGui", {
	Name = "SkibidiHUD",
	ResetOnSpawn = false,
	IgnoreGuiInset = false, -- stays below Roblox's top bar
	ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets, -- and inside phone notches
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, player:WaitForChild("PlayerGui"))

Toasts.Mount(hudGui)
Hud.Mount(hudGui)
Hotbar.Mount(hudGui)
WorldMap.Mount()
TitleOffice.Mount()
BlackMarket.Mount()
Inventory.Mount()
BuildMode.Mount()
Station.Mount()
Desk.Mount()
City.Mount(hudGui)
Crew.Mount(hudGui)
Patrol.Mount(hudGui)
require(UI:WaitForChild("GuideCard")).Mount(hudGui) -- after the cards it makes room for
Terminal.Mount()
RebirthPage.Mount()
Hud.OpenRebirth = RebirthPage.Toggle
Hotbar.OpenInventory = Inventory.Open
InventoryState.Start()

-- Pages of the lobby dialog, opened while playing.
local function page(name: string)
	player.PlayerGui:SetAttribute("LobbyPage", name)
	player.PlayerGui:SetAttribute("SeasonOpen", true)
end

-- Menu bars on the left. Items without OnClick show a lock and "coming in a later update".
SideMenu.Mount(hudGui, {
	{ Name = "Inventory", Icon = Icons.UI.Bag, Color = Theme.Colors.Red, Action = "Inventar", OnClick = Inventory.Toggle },
	{ Name = "Black Market", Icon = Icons.UI.Cart, Color = Theme.Colors.Magenta, Action = "BlackMarket", OnClick = BlackMarket.Toggle },
	{
		Name = "Settlement",
		Icon = Icons.UI.House,
		Color = Theme.Colors.Cyan,
		Action = "Settlement",
		OnClick = TitleOffice.Toggle,
	},
	{
		Name = "Car",
		Icon = "🏎️",
		Color = Theme.Colors.Purple,
		Action = "Masina",
		OnClick = function()
			(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SpawnCar") :: RemoteEvent):FireServer()
		end,
	},
	{ Name = "Squad & Clan", Icon = "👥", Color = Theme.Colors.Cyan, OnClick = Crew.Toggle },
	{ Name = "Missions", Icon = "🎯", Color = Theme.Colors.Gold, OnClick = function()
		page("MISSIONS")
	end },
	{ Name = "Outfits", Icon = "🎽", Color = Theme.Colors.Cyan, OnClick = function()
		page("OUTFITS")
	end },
	{ Name = "Battle Pass", Icon = Icons.UI.Rebirth, Color = Theme.Colors.Purple, OnClick = function()
		page("BATTLE PASS")
	end },
	{ Name = "Rebirth", Icon = Icons.UI.Rebirth, Color = Theme.Colors.Purple, OnClick = RebirthPage.Toggle },
	{ Name = "Settings", Icon = "⚙️", Color = Theme.Colors.Purple, OnClick = function()
		page("SETTINGS")
	end },
})
