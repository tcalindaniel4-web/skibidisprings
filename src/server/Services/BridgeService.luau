--!strict
-- BridgeService: the police barriers on the three exit bridges of Skibidi Springs.
--   Police use the blue panel to close a bridge: a red wall blocks it for CloseTime seconds.
--   A bridge can be closed again only after Cooldown seconds.
--   Criminals can break a closed barrier by holding the prompt on the wall for BreakTime seconds;
--   the police get told when that happens.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(script.Parent.Remotes)
local WorldBuilder = require(script.Parent.WorldBuilder)

local BridgeService = {}

local settings = Config.Barrier

local function notifyCity(text: string)
	for _, player in Players:GetPlayers() do
		if player:GetAttribute("Location") == "City" then
			Remotes.Notify:FireClient(player, text, "warning")
		end
	end
end

local function canClose(player: Player): boolean
	if not settings.PoliceOnly or RunService:IsStudio() then
		return true
	end
	return player:GetAttribute("Role") == "Police"
end

local function setupBridge(model: Model)
	local wall = model:FindFirstChild("BarrierWall") :: BasePart?
	local panel = model:FindFirstChild("BarrierPanel") :: BasePart?
	if not wall or not panel then
		return
	end
	local bridgeName = (model:GetAttribute("BridgeName") :: string?) or model.Name
	local closedUntil = 0
	local lastClosed = -math.huge
	local closeToken = 0

	local closePrompt = Instance.new("ProximityPrompt")
	closePrompt.ActionText = "Închide podul"
	closePrompt.ObjectText = "Barieră poliție"
	closePrompt.HoldDuration = 1
	closePrompt.MaxActivationDistance = 10
	closePrompt.RequiresLineOfSight = false
	closePrompt.Parent = panel

	local breakPrompt = Instance.new("ProximityPrompt")
	breakPrompt.ActionText = "Sparge bariera"
	breakPrompt.ObjectText = bridgeName
	breakPrompt.HoldDuration = settings.BreakTime
	breakPrompt.MaxActivationDistance = 12
	breakPrompt.RequiresLineOfSight = false
	breakPrompt.Enabled = false
	breakPrompt.Parent = wall

	local function open(reason: string?)
		closeToken += 1
		closedUntil = 0
		wall.Transparency = 1
		wall.CanCollide = false
		breakPrompt.Enabled = false
		model:SetAttribute("Closed", false)
		if reason then
			notifyCity(reason)
		end
	end

	local function close(player: Player)
		local now = os.clock()
		if now < closedUntil then
			Remotes.Notify:FireClient(player, bridgeName .. " este deja închis.", "info")
			return
		end
		local wait = settings.Cooldown - (now - lastClosed)
		if wait > 0 then
			Remotes.Notify:FireClient(player, "Bariera se poate închide din nou peste " .. math.ceil(wait) .. " s.", "error")
			return
		end
		lastClosed = now
		closedUntil = now + settings.CloseTime
		closeToken += 1
		local token = closeToken
		wall.Transparency = 0
		wall.CanCollide = true
		breakPrompt.Enabled = true
		model:SetAttribute("Closed", true)
		notifyCity("🚨 Poliția a închis " .. bridgeName .. " pentru " .. settings.CloseTime .. " de secunde!")

		-- flashing warning lights while closed
		task.spawn(function()
			local red = true
			while token == closeToken do
				wall.Color = if red then Color3.fromRGB(230, 30, 30) else Color3.fromRGB(245, 245, 245)
				red = not red
				task.wait(0.5)
			end
			wall.Color = Color3.fromRGB(230, 30, 30)
		end)
		task.delay(settings.CloseTime, function()
			if token == closeToken then
				open(bridgeName .. " s-a redeschis.")
			end
		end)
	end

	closePrompt.Triggered:Connect(function(player: Player)
		if not canClose(player) then
			Remotes.Notify:FireClient(player, "Doar poliția poate închide podul.", "error")
			return
		end
		close(player)
	end)

	breakPrompt.Triggered:Connect(function(player: Player)
		if player:GetAttribute("Role") == "Police" then
			return
		end
		open("💥 " .. player.Name .. " a spart bariera de pe " .. bridgeName .. "!")
	end)
end

function BridgeService.Start()
	local city = WorldBuilder.GetMap("City")
	if not city then
		return
	end
	for _, descendant in city:GetDescendants() do
		if descendant:IsA("Model") and descendant:FindFirstChild("BarrierWall") then
			setupBridge(descendant)
		end
	end
end

return BridgeService
