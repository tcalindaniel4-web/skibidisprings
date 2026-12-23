--!strict
-- LiftService: the lifts of the city. Tag Lift on an invisible part in front of the lift doors, looking at the player:
--   Line    the same text on every stop of one lift
--   Index   the order of the stops, 1 is the entry
--   Floor   the name of the floor in the prompt
--   Heist?  the floor only opens while that heist runs (HeistService); officers on duty always get in
--   Out?    studs between the doors and the landing spot
-- The rule is in Core.Lifts.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local Actions = require(game:GetService("ReplicatedStorage").Shared.Actions)
local Lifts = require(script.Parent.Parent.Core.Lifts)
local DownService = require(script.Parent.DownService)
local HeistService = require(script.Parent.HeistService)
local Remotes = require(script.Parent.Remotes)

local LiftService = {}

local REACH = 7
local PAUSE = 1.5
local lines: { [string]: { any } } = {}
local last: { [Player]: number } = {}
LiftService.Lines = lines -- for tests

local function running(kind: any): boolean
	local heist = HeistService.State[kind]
	return heist ~= nil and heist.State ~= "Available" and heist.State ~= "Cooldown"
end

local function open(line: { any }, player: Player?): boolean
	if player and player:GetAttribute("Role") == "Police" then
		return true
	end
	for _, stop in line do
		if stop.Closed and running(stop.Closed) then
			return true
		end
	end
	return false
end

local function label(line: { any })
	for _, stop in line do
		local goal = Lifts.Next(line, stop.Index, open(line))
		stop.Prompt.Enabled = #line > 1
		stop.Prompt.ObjectText = "Lift  ·  " .. stop.Floor
		stop.Prompt.ActionText = if goal then "Go to " .. goal.Floor else "Staff only"
	end
end

function LiftService.Use(player: Player, stop: any): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 or humanoid.SeatPart or DownService.Is(player)
		or player:GetAttribute("Location") ~= "City" or (Actions.Where(character) - stop.Part.Position).Magnitude > REACH + 3
		or os.clock() - (last[player] or -PAUSE) < PAUSE then
		return false
	end
	local line = lines[stop.Line]
	local goal: any = Lifts.Next(line, stop.Index, open(line, player))
	if not goal then
		Remotes.Notify:FireClient(player, "Staff only. This floor is locked.", "info")
		return false
	end
	last[player] = os.clock()
	local away = (goal.Part:GetAttribute("Out") :: number?) or 2.4
	local at = goal.Part.Position + goal.Part.CFrame.LookVector * away
	-- keep the height of the character over the floor
	local height = character:GetPivot().Position.Y - stop.Part.Position.Y
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") then
			part.AssemblyLinearVelocity = Vector3.zero
		end
	end
	character:PivotTo(CFrame.lookAlong(Vector3.new(at.X, goal.Part.Position.Y + height + 0.1, at.Z), goal.Part.CFrame.LookVector))
	Remotes.Notify:FireClient(player, goal.Floor, "info")
	return true
end

function LiftService.Start()
	local function add(part: Instance)
		if not part:IsA("BasePart") or part:FindFirstChild("LiftPrompt") then
			return
		end
		local name = tostring(part:GetAttribute("Line"))
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "LiftPrompt"
		prompt.HoldDuration, prompt.MaxActivationDistance, prompt.RequiresLineOfSight = 0.5, REACH, false
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt:SetAttribute("Reach", REACH)
		prompt.Parent = part
		CollectionService:AddTag(prompt, "AimPrompt")
		local stop = { Line = name, Part = part, Prompt = prompt, Index = (part:GetAttribute("Index") :: number?) or 1, Floor = tostring(part:GetAttribute("Floor") or "Floor"), Closed = part:GetAttribute("Heist") }
		lines[name] = lines[name] or {}
		table.insert(lines[name], stop)
		label(lines[name])
		prompt.Triggered:Connect(function(player: Player)
			LiftService.Use(player, stop)
		end)
		part.Destroying:Connect(function()
			local at = table.find(lines[name], stop)
			if at then
				table.remove(lines[name], at)
			end
		end)
	end
	CollectionService:GetInstanceAddedSignal("Lift"):Connect(function(part)
		task.defer(add, part)
	end)
	for _, part in CollectionService:GetTagged("Lift") do
		add(part)
	end
	table.insert(HeistService.Changed, function()
		for _, line in lines do
			label(line)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		last[player] = nil
	end)
end

return LiftService
