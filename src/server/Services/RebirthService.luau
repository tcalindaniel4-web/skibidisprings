--!strict
-- RebirthService: shows what a Rebirth takes and gives, and ends the cycle of a player who holds the button.
-- The rules are in Core.Rebirth. Closed on public servers until Rules.Rebirth.Open is set after a review.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Perks = require(ReplicatedStorage.Shared.Perks)
local Rules = require(ReplicatedStorage.Shared.Rules)
local Rebirth = require(script.Parent.Parent.Core.Rebirth)
local CarService = require(script.Parent.CarService)
local DataService = require(script.Parent.DataService)
local DeathService = require(script.Parent.DeathService)
local DeskService = require(script.Parent.DeskService)
local InventoryService = require(script.Parent.InventoryService)
local PlotService = require(script.Parent.PlotService)
local Remotes = require(script.Parent.Remotes)
local TravelService = require(script.Parent.TravelService)
local WorldItemService = require(script.Parent.WorldItemService)

local RebirthService = {}

local busy: { [Player]: boolean } = {}

local function open(): boolean
	return Rules.Rebirth.Open or RunService:IsStudio()
end

local function where(player: Player): any
	local yard = PlotService.Of(player)
	return {
		City = player:GetAttribute("Location") == "City",
		Raid = yard ~= nil and yard.Raided == true,
		Job = DeskService.Contract(player) ~= nil,
	}
end

local function push(player: Player, data: any, result: any?)
	local check = Rebirth.Check(data, where(player))
	if not open() then
		check = { Ok = false, Reason = "Rebirth opens in a later update." }
	end
	Remotes.RebirthState:FireClient(player, {
		Summary = Rebirth.Summary(data), Ok = check.Ok, Reason = check.Reason, Tree = data.Tree or {}, Tokens = Perks.Tokens(data),
		Rebirths = data.Rebirths, Result = result,
	})
end

local function act(player: Player, action: any, a: any, b: any, c: any)
	local data = DataService.Get(player)
	if not data or busy[player] then
		return
	end
	local result: any = nil
	if action == "commit" and open() then
		busy[player] = true
		result = Rebirth.Commit(data, a, os.time(), b, where(player))
		if result.Ok and not result.Again then
			-- nothing of the old cycle stays in the world
			CarService.Remove(player)
			WorldItemService.Forget(player)
			DeathService.Forget(player)
			PlotService.Release(player)
			player:SetAttribute("Armor", 0)
			DataService.Refresh(player)
			InventoryService.Push(player)
			DataService.Save(player)
			TravelService.Send(player, "Motel")
			Remotes.Notify:FireClient(player, "Rebirth " .. result.To .. ". You have one new token.", "success")
		end
		busy[player] = nil
	elseif action == "spend" then
		result = Rebirth.Spend(data, a, b, c)
		if result.Ok and not result.Again then
			DataService.Save(player)
		end
	elseif action ~= "open" then
		return
	end
	if result and not result.Ok and result.Reason then
		Remotes.Notify:FireClient(player, result.Reason, "error")
	end
	push(player, data, result and { Ok = result.Ok, Action = action })
end
RebirthService.Act = act

function RebirthService.Start()
	Remotes.RebirthAction.OnServerEvent:Connect(act)
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		busy[player] = nil
	end)
end

return RebirthService
