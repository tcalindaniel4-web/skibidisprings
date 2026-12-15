--!strict
-- Escape catapults: stepping on a ready launch pad (tag "Catapulta") asks the server; when it says go, the
-- character flies along an arc over the town to the pad's landing point (attributes Target, Peak).
-- The pad's cooldown (attribute ReadyAt) is kept by the server's StuntService.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local CatapultEvent = Remotes:WaitForChild("Catapult") :: RemoteEvent

local player = Players.LocalPlayer
local flying = false
local askedAt = 0

local function parts(): (BasePart?, Humanoid?)
	local character = player.Character
	if not character then
		return nil, nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 then
		return root, humanoid
	end
	return nil, nil
end

local function fly(pad: BasePart)
	local root, humanoid = parts()
	local target = pad:GetAttribute("Target")
	if not root or not humanoid or typeof(target) ~= "Vector3" or flying then
		return
	end
	flying = true
	local start = root.Position
	local finish = target + Vector3.new(0, 3, 0)
	local flat = Vector3.new(finish.X - start.X, 0, finish.Z - start.Z)
	local dir = if flat.Magnitude > 0.1 then flat.Unit else Vector3.zAxis
	local duration = math.clamp(flat.Magnitude / Config.Catapult.Speed, 1.2, 4)
	local peak = (pad:GetAttribute("Peak") or 90) :: number
	humanoid.PlatformStand = true
	local elapsed = 0
	local last = start
	local connection: RBXScriptConnection
	connection = RunService.Heartbeat:Connect(function(dt: number)
		if not root.Parent or humanoid.Health <= 0 then
			connection:Disconnect()
			flying = false
			return
		end
		elapsed += dt
		local s = math.min(elapsed / duration, 1)
		local pos = start:Lerp(finish, s) + Vector3.new(0, 4 * peak * s * (1 - s), 0)
		root.CFrame = CFrame.lookAt(pos, pos + dir)
		root.AssemblyLinearVelocity = (pos - last) / math.max(dt, 1 / 240)
		last = pos
		if s >= 1 then
			connection:Disconnect()
			root.AssemblyLinearVelocity = dir * 16 + Vector3.new(0, -8, 0)
			humanoid.PlatformStand = false
			humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
			flying = false
		end
	end)
end

CatapultEvent.OnClientEvent:Connect(function(pad: any)
	if typeof(pad) == "Instance" and pad:IsA("BasePart") then
		fly(pad)
	end
end)

-- standing on a ready pad asks the server (at most twice a second)
task.spawn(function()
	while true do
		task.wait(0.1)
		local root = parts()
		if root and not flying and os.clock() - askedAt > 0.5 then
			local now = Workspace:GetServerTimeNow()
			for _, pad in CollectionService:GetTagged("Catapulta") do
				if pad:IsA("BasePart") and now >= ((pad:GetAttribute("ReadyAt") or 0) :: number) then
					local offset = root.Position - pad.Position
					if Vector3.new(offset.X, 0, offset.Z).Magnitude < 4.5 and math.abs(offset.Y) < 4 then
						askedAt = os.clock()
						CatapultEvent:FireServer(pad)
						break
					end
				end
			end
		end
	end
end)
