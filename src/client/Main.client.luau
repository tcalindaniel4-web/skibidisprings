--!strict
-- Client entry point: builds the interface. Each screen lives in its own module under UI/:
--   Theme        colors, fonts, sizes, animations (change the look here)
--   Kit          shared building blocks: panels, buttons, windows
--   Hud          location chip, arrival banner, Criminal status card
--   SideMenu     money and the menu buttons on the left
--   Toasts       messages from the server
--   WorldMap     the exit-gate travel window
--   TitleOffice  buying Settlement titles
--   BlackMarket  researching and buying items
-- The "Mașina" button spawns your Supercar (CarService); driving is in Cars.client.luau.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = script.Parent:WaitForChild("UI")
local Kit = require(UI:WaitForChild("Kit"))
local Theme = require(UI:WaitForChild("Theme"))
local Hud = require(UI:WaitForChild("Hud"))
local SideMenu = require(UI:WaitForChild("SideMenu"))
local Toasts = require(UI:WaitForChild("Toasts"))
local WorldMap = require(UI:WaitForChild("WorldMap"))
local TitleOffice = require(UI:WaitForChild("TitleOffice"))
local BlackMarket = require(UI:WaitForChild("BlackMarket"))

local player = Players.LocalPlayer

local hudGui = Kit.make("ScreenGui", {
	Name = "SkibidiHUD",
	ResetOnSpawn = false,
	IgnoreGuiInset = false, -- stays below Roblox's top bar
	ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets, -- and inside phone notches
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, player:WaitForChild("PlayerGui"))

Toasts.Mount(hudGui)
Hud.Mount(hudGui)
WorldMap.Mount()
TitleOffice.Mount()
BlackMarket.Mount()

-- Menu buttons on the left. Items without OnClick show a lock and "vine într-un update viitor".
-- Shortcuts are InputActions in ReplicatedStorage.Inputs.MenuContext (G, B, T, V).
SideMenu.Mount(hudGui, {
	{ Name = "Inventar", Icon = "🎒", Color = Theme.Colors.Pink, Action = "Inventar" },
	{ Name = "Black Market", Icon = "🛒", Color = Theme.Colors.Sunset, Action = "BlackMarket", OnClick = BlackMarket.Toggle },
	{
		Name = "Settlement",
		Icon = "🏠",
		Color = Theme.Colors.Cyan,
		Action = "Settlement",
		OnClick = TitleOffice.Toggle,
	},
	{
		Name = "Mașina",
		Icon = "🏎️",
		Color = Theme.Colors.Purple,
		Action = "Masina",
		OnClick = function()
			(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SpawnCar") :: RemoteEvent):FireServer()
		end,
	},
	{ Name = "Rebirth", Icon = "♻️", Color = Theme.Colors.Purple },
})
