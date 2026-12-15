--!strict
-- StuntService: the escape catapults on the Blender islands (built by MapBuilders, tag "Catapulta").
--   A player steps on a launch pad -> the client asks (Remotes.Catapult) -> the server checks the pad is ready
--   and the player is on it, starts the pad's cooldown (attribute ReadyAt, its disc goes dark) and tells the
--   client to fly. The flight itself runs on the client, which owns its character.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(script.Parent.Remotes)

local READY = Color3.fromRGB(70, 150, 255)
local SPENT = Color3.fromRGB(40, 40, 60)

local StuntService = {}

local function setDisc(pad: BasePart, color: Color3, time: number)
	local disc = pad:FindFirstChild("Stare")
	if disc and disc:IsA("BasePart") then
		TweenService:Create(disc, TweenInfo.new(time), { Color = color }):Play()
	end
end

function StuntService.Start()
	local settings = Config.Catapult
	Remotes.Catapult.OnServerEvent:Connect(function(player: Player, pad: any)
		if typeof(pad) ~= "Instance" or not pad:IsA("BasePart") or not CollectionService:HasTag(pad, "Catapulta") then
			return
		end
		local now = Workspace:GetServerTimeNow()
		if now < (pad:GetAttribute("ReadyAt") or 0) then
			return
		end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not root or not root:IsA("BasePart") then
			return
		end
		local offset = root.Position - pad.Position
		if Vector3.new(offset.X, 0, offset.Z).Magnitude > settings.Reach or math.abs(offset.Y) > 10 then
			return
		end
		pad:SetAttribute("ReadyAt", now + settings.Cooldown)
		Remotes.Catapult:FireClient(player, pad)
		setDisc(pad, SPENT, 0.2)
		task.delay(settings.Cooldown, function()
			setDisc(pad, READY, 0.6)
		end)
	end)
end

return StuntService
