--!strict
-- HandPose: draws what the hands do, on top of the movement pose, for every nearby Street Kid.
-- StreetKidMove calls Apply at the end of its own step, so there is one writer for the joints.
-- The server says what happens (character attributes Act, ActAt, ActPoint, ActGot, the weld CargoWeld);
-- the phase comes from the synchronised clock, so a player who arrives late sees the right moment.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Actions = require(Shared:WaitForChild("Actions"))
local Props = require(Shared:WaitForChild("Items"):WaitForChild("Props"))

local HandPose = {}

local LEGS = { 1, 7, 8, 9, 13, 14, 15 }
local LIFT_TIME = 0.45

local function ease(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- How strongly each part of the body follows, and where the cargo is, at time t of an action.
--   hand   0..1 the arms are on the target      crouch 0..1 knees bent
--   move   0..1 from the start frame to the end frame of the cargo or of the reaching hand
function HandPose.Phase(name: string, t: number): (number, number, number)
	local action = Actions[name]
	if not action or t < 0 or (action.Seconds ~= math.huge and t >= action.Seconds) then
		return 0, 0, 0
	end
	local contact = action.Seconds * action.Contact
	if name == "Carry" or name == "CarryHeavy" then
		return 1, if name == "CarryHeavy" then 0.12 else 0, 1
	elseif name == "Lift" then
		return ease(t / contact), ease(t / contact) * (1 - ease((t - contact) / LIFT_TIME)), ease((t - contact) / LIFT_TIME)
	elseif name == "PutDown" or name == "Stow" then
		local after = ease((t - contact) / (action.Seconds - contact))
		return 1 - after, (if name == "PutDown" then 1 else 0.1) * ease(t / contact) * (1 - after), ease(t / contact)
	end
	local after = (t - contact) / (action.Seconds - contact)
	local hand = if t < contact then ease(t / contact) else 1 - ease((after - 0.45) / 0.55)
	return hand, (if name == "PickLow" then 0.95 else 0) * (if t < contact then ease(t / contact) else 1 - ease(after)), ease(after * 1.5)
end

local proxies: { [Model]: Model } = {}
local function proxy(character: Model, item: string?, where: CFrame?)
	local shown = proxies[character]
	if not item or not where then
		if shown then
			shown:Destroy()
			proxies[character] = nil
		end
		return
	end
	if not shown then
		shown = Props.Build(item)
		shown.Parent = workspace
		proxies[character] = shown
	end
	shown:PivotTo(where)
end

-- Shoulder to fingertips, a little bent.
function HandPose.ArmLength(joints: any, index: number): number
	local upper = joints[index + 1].Attachment0.Position - joints[index].Attachment1.Position
	local lower = joints[index + 2].Attachment0.Position - joints[index + 1].Attachment1.Position
	return upper.Magnitude + lower.Magnitude + 0.3
end

export type Kit = {
	childFrame: (CFrame, any) -> CFrame,
	grip: (any, number, CFrame, CFrame, number) -> (),
	align: (Vector3, Vector3) -> CFrame,
	low: { CFrame }, -- the crouched body, used for reaching to the floor
}

local function hands(joints: any, kit: Kit, torso: CFrame, index: number, side: number, point: Vector3, weight: number, along: Vector3?)
	local shoulder = torso * joints[index].Attachment0.Position
	local delta = along or (point - shoulder)
	local direction = if delta.Magnitude > 0.01 then delta.Unit else -Vector3.zAxis
	local old = { joints[index].Transform, joints[index + 1].Transform, joints[index + 2].Transform }
	kit.grip(joints, index, torso, CFrame.new(point - direction * 0.28) * kit.align(-Vector3.yAxis, direction), side)
	for step = 0, 2 do
		joints[index + step].Transform = old[step + 1]:Lerp(joints[index + step].Transform, weight)
	end
end

-- What the body shows while the server keeps the hands busy with a person or a box (attribute HandsBusy, and BusyPoint
-- for the place the hands work at). No clips: like everything here it is drawn on top of the movement pose.
--   Low 0..1 knees bent; Bend forward lean; Spread distance of the hands to the point; Move and Beat how they work
local STATES = {
	Surrendered = { Low = 0, Bend = -0.05, Spread = 0, Move = 0, Beat = 0 },
	Downed = { Low = 1, Bend = 0.8, Spread = 0, Move = 0, Beat = 0 },
	Revive = { Low = 0.95, Bend = 0.4, Spread = 0.16, Move = 0.14, Beat = 7 },
	Cuff = { Low = 0.95, Bend = 0.2, Spread = 0.2, Move = 0.05, Beat = 5 },
	FuseBox = { Low = 0, Bend = 0.12, Spread = 0.2, Move = 0.04, Beat = 9 },
}
local started: { [Model]: { Name: string, At: number } } = {}

local function applyState(c: Model, s: any, kit: Kit): boolean
	local name = c:GetAttribute("HandsBusy") :: string?
	local state = name and (STATES :: any)[name]
	if not name or not state then
		started[c] = nil
		return false
	end
	local record = started[c]
	if not record or record.Name ~= name then
		record = { Name = name, At = os.clock() }
		started[c] = record
	end
	local t = os.clock() - record.At
	local weight = ease(t / 0.35)
	local joints = s.joints
	local at = c:GetAttribute("BusyPoint") :: Vector3?
	local rise = Actions.Rise(c:FindFirstChildOfClass("Humanoid"), s.root)
	local point = if at then s.root.CFrame:PointToObjectSpace(at) else Vector3.new(0, -rise, -1.6)
	-- cuffs go on standing when the hands of the suspect are up
	local low = if name == "Cuff" and point.Y + rise > -0.8 then 0 else state.Low
	if low > 0 and s.mode == nil then
		for _, index in LEGS do
			joints[index].Transform = joints[index].Transform:Lerp(kit.low[index], low * weight)
		end
	end
	local yaw = if at then math.clamp(math.atan2(-point.X, -point.Z), -0.8, 0.8) else 0
	joints[2].Transform *= CFrame.fromOrientation(-state.Bend * weight, yaw * 0.4 * weight, 0)
	if joints[1]:IsA("AnimationConstraint") then
		local torso = kit.childFrame(kit.childFrame(CFrame.identity, joints[1]), joints[2])
		for _, side in { -1, 1 } do
			local goal, along
			if name == "Surrendered" then
				goal, along = Vector3.new(side * 0.95, 2.5 - rise, -0.3), Vector3.new(side * 0.1, 1, -0.05)
			elseif name == "Downed" then
				goal = if side < 0 then (torso * CFrame.new(-0.1, -0.35, -0.75)).Position else Vector3.new(0.75, -2.6 - rise, -1.5)
			else
				goal = point + Vector3.new(side * state.Spread, state.Move * math.sin(t * state.Beat + side), 0)
			end
			hands(joints, kit, torso, if side < 0 then 4 else 10, side, goal, weight, along)
		end
	end
	return true
end

-- Returns true while the hands are drawn here.
function HandPose.Apply(c: Model, s: any, speed: number, kit: Kit): boolean
	local name = c:GetAttribute("Act") :: string?
	local action = name and Actions[name]
	if not name or not action then
		proxy(c, nil, nil)
		return applyState(c, s, kit)
	end
	local root: BasePart = s.root
	local joints = s.joints
	local t = workspace:GetServerTimeNow() - ((c:GetAttribute("ActAt") :: number?) or 0)
	local weight, crouch, move = HandPose.Phase(name, t)
	local rig = joints[1]:IsA("AnimationConstraint")
	local at = c:GetAttribute("ActPoint") :: Vector3?
	local rise = Actions.Rise(c:FindFirstChildOfClass("Humanoid"), root)
	local point = if at then root.CFrame:PointToObjectSpace(at) else Vector3.new(0, -rise, -2)
	local height = point.Y + rise -- against the middle of the body

	if crouch > 0 and s.mode == nil then
		for _, index in LEGS do
			joints[index].Transform = joints[index].Transform:Lerp(kit.low[index], crouch)
		end
	end
	local yaw = math.clamp(math.atan2(-point.X, -point.Z), -0.9, 0.9)

	if action.Pose == "Reach" then
		-- the nearer hand; both for something wide
		local side = if point.X < 0 then -1 else 1
		joints[2].Transform *= CFrame.fromOrientation(-action.Bend * weight, yaw * 0.45 * weight, 0)
		joints[3].Transform *= CFrame.fromOrientation(math.clamp(math.atan2(height - 1.5, 2.2), -0.7, 0.4) * weight, yaw * 0.4 * weight, 0)
		if rig then
			local pelvis = kit.childFrame(CFrame.identity, joints[1])
			local torso = kit.childFrame(pelvis, joints[2])
			-- lean further when the arm alone is too short
			local arm = joints[if side < 0 then 4 else 10]
			local gap = (point - torso * arm.Attachment0.Position).Magnitude - HandPose.ArmLength(joints, if side < 0 then 4 else 10)
			if gap > 0 then
				local lean = math.min(gap / 1.5, 0.75) * weight * (1 - move)
				joints[2].Transform *= CFrame.fromOrientation(if height > 1.9 then 0 else -lean, if side < 0 then -lean * 0.5 else lean * 0.5, 0)
				torso = kit.childFrame(pelvis, joints[2])
			end
			local bag = Vector3.new(side * 0.85, -0.55 - rise, -0.35)
			local goal = point:Lerp(bag, move)
			if action.Hands == 2 then
				hands(joints, kit, torso, 4, -1, goal - Vector3.xAxis * 0.4, weight)
				hands(joints, kit, torso, 10, 1, goal + Vector3.xAxis * 0.4, weight)
			else
				hands(joints, kit, torso, if side < 0 then 4 else 10, side, goal, weight)
			end
			local got = c:GetAttribute("ActGot") :: string?
			proxy(c, if weight > 0.05 then got else nil, if got then root.CFrame * CFrame.new(goal) else nil)
		end
		return true
	end

	local weld = root:FindFirstChild("CargoWeld") :: Weld?
	local size = if weld then weld:GetAttribute("Size") :: Vector3 else (c:GetAttribute("ActSize") :: Vector3?) or Vector3.new(2, 1.5, 1.6)
	local carry = Actions.CarryFrame(size, rise)
	carry *= CFrame.new(0, 0.05 * math.sin((s.phase or 0) * math.pi * 4) * math.min(speed / 10, 1), 0)
	local ground = CFrame.new(point)
	local frame = if name == "Lift" then ground:Lerp(carry, move)
		elseif name == "PutDown" or name == "Stow" then carry:Lerp(ground, move)
		else carry
	if weld then
		weld.C0 = frame
	end
	joints[2].Transform *= CFrame.fromOrientation(-action.Bend * math.max(crouch, if name == "CarryHeavy" then 1 else 0) * 0.6, 0, 0)
	if rig then
		local torso = kit.childFrame(kit.childFrame(CFrame.identity, joints[1]), joints[2])
		local half = math.min(size.X / 2, 1.25)
		local forward = Vector3.new(0, -0.3, -1)
		hands(joints, kit, torso, 4, -1, (frame * CFrame.new(-half, -size.Y * 0.2, 0.1)).Position, weight, forward)
		hands(joints, kit, torso, 10, 1, (frame * CFrame.new(half, -size.Y * 0.2, 0.1)).Position, weight, forward)
	end
	return true
end

function HandPose.Forget(c: Model)
	started[c] = nil
	proxy(c, nil, nil)
end

return HandPose
