--!strict
-- Server entry point: starts every service in order.

local Services = script.Parent.Services

require(Services.Remotes)
local WorldBuilder = require(Services.WorldBuilder)
local DataService = require(Services.DataService)
local TravelService = require(Services.TravelService)
local TitleService = require(Services.TitleService)
local BlackMarketService = require(Services.BlackMarketService)
local InventoryService = require(Services.InventoryService)
local MapBuilders = require(Services.MapBuilders)
local BridgeService = require(Services.BridgeService)
local DoorService = require(Services.DoorService)
local StuntService = require(Services.StuntService)
local CarService = require(Services.CarService)
local PalmTrees = require(Services.PalmTrees)

MapBuilders.ApplyLighting()
WorldBuilder.Build()
DataService.Start()
TravelService.Start()
TitleService.Start()
BlackMarketService.Start()
InventoryService.Start()
BridgeService.Start()
DoorService.Start()
StuntService.Start()
CarService.Start()
PalmTrees.Start()

print("[Skibidi Springs] Server started")
