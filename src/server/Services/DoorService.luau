--!strict
-- DoorService: the motel room doors open and close with a ProximityPrompt.
-- Each door is a Model in Motel.MotelBuilding.TripleT_Motel.UsiCamere (made in Studio from the Blender motel):
--   WorldPivot = the hinge with the door closed, attribute OpenAngle = degrees it swings into the room,
--   and a ProximityPrompt named "UsaPrompt" on the door leaf.

local TweenService = game:GetService("TweenService")

local WorldBuilder = require(script.Parent.WorldBuilder)

local DoorService = {}

local SWING = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)

local function setupDoor(door: Model)
	local closed = door:GetPivot()
	local openAngle = math.rad(door:GetAttribute("OpenAngle") or 75)
	local angle = Instance.new("NumberValue")
	angle.Name = "Unghi"
	angle.Parent = door
	angle.Changed:Connect(function(value)
		door:PivotTo(closed * CFrame.Angles(0, value, 0))
	end)

	local isOpen = false
	local prompt = door:FindFirstChild("UsaPrompt", true)
	if not (prompt and prompt:IsA("ProximityPrompt")) then
		warn("[DoorService] " .. door.Name .. " has no UsaPrompt")
		return
	end
	prompt.Triggered:Connect(function()
		isOpen = not isOpen
		prompt.ActionText = if isOpen then "Închide" else "Deschide"
		TweenService:Create(angle, SWING, { Value = if isOpen then openAngle else 0 }):Play()
	end)
end

function DoorService.Start()
	local motel = WorldBuilder.GetMap("Motel")
	local doors = motel and motel:FindFirstChild("UsiCamere", true)
	if not doors then
		return -- the simple fallback motel has no doors to open
	end
	for _, door in doors:GetChildren() do
		if door:IsA("Model") then
			setupDoor(door)
		end
	end
end

return DoorService
