--!strict
-- TitleService: buying the next Settlement title at the Title Office (Triple T Motel) or, from
-- the laptop level on, at the player's own base. Rules: Core.Titles.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Titles = require(script.Parent.Parent.Core.Titles)
local Remotes = require(script.Parent.Remotes)
local DataService = require(script.Parent.DataService)
local InventoryService = require(script.Parent.InventoryService)
local WorldBuilder = require(script.Parent.WorldBuilder)

local TitleService = {}

local offices: { BasePart } = {}
local bought = Instance.new("BindableEvent")
TitleService.Bought = bought.Event -- (player, level)

local function allowed(player: Player, data: any): boolean
	if data.SettlementLevel >= Config.BlackMarket.LaptopLevel and player:GetAttribute("Location") == "Settlement" then
		return true
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return false
	end
	for _, office in offices do
		if office.Parent and (root.Position - office.Position).Magnitude <= Config.TitleOfficeReach + office.Size.Magnitude / 2 then
			return true
		end
	end
	return false
end

local function stateFor(player: Player, data: any)
	return { CanBuy = allowed(player, data), Quote = Titles.Quote(data, os.time()), Expansion = data.Expansion, Now = os.time() }
end

function TitleService.AddOffice(part: BasePart, prompt: ProximityPrompt)
	table.insert(offices, part)
	prompt.ActionText = "Open Title Office"
	prompt.Triggered:Connect(function(player: Player)
		local data = DataService.Get(player)
		if data then
			Remotes.OpenTitleOffice:FireClient(player, stateFor(player, data), true)
		end
	end)
end

function TitleService.Start()
	local motel = WorldBuilder.GetMap("Motel")
	local office = motel and motel:FindFirstChild("TitleOffice", true)
	local prompt = office and office:FindFirstChildOfClass("ProximityPrompt")
	if office and office:IsA("BasePart") and prompt then
		TitleService.AddOffice(office, prompt)
	else
		warn("[TitleService] Motel.TitleOffice is missing, is not a part, or has no ProximityPrompt")
	end

	-- (level the player saw, request id) buys; no arguments asks for the current state.
	Remotes.BuyTitle.OnServerEvent:Connect(function(player: Player, level: unknown, op: unknown)
		local data = DataService.Get(player)
		if not data then
			return
		end
		if level ~= nil then
			if typeof(level) ~= "number" or typeof(op) ~= "string" then
				return
			end
			if not allowed(player, data) then
				Remotes.Notify:FireClient(player, "Go to the Title Office at Triple T Motel to buy a title.", "warning")
				return
			end
			local result = Titles.Commit(data, level, op, os.time())
			if result.Ok and not result.Again then
				DataService.Refresh(player)
				InventoryService.Push(player)
				DataService.Save(player)
				Remotes.Notify:FireClient(player, "New title: " .. tostring(result.Name) .. " (level " .. result.Level .. ")", "success")
				bought:Fire(player, result.Level)
			elseif result.Reason then
				Remotes.Notify:FireClient(player, result.Reason, "error")
			end
		end
		Remotes.OpenTitleOffice:FireClient(player, stateFor(player, data), false)
	end)
end

return TitleService
