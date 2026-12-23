--!strict
-- Actions: everything the hands can do, in one table. The server times the result with it and every
-- client draws the same movement from the synchronised start time.
--   Hands    how many hands are busy; a weapon is lowered while they are
--   Seconds  whole length; Contact = the part of it at which the hand touches the thing
--   Speed    part of the normal walking speed while it runs
--   Stances  body positions in which it may start ("" = standing)
--   Pose     how HandPose moves: Reach (one hand to a point), Carry (both hands on a prop), Hold (loop at a point)

export type Action = {
	Hands: number,
	Seconds: number,
	Contact: number,
	Speed: number,
	Stances: { [string]: boolean },
	Pose: string,
	Bend: number, -- how far the upper body leans to the target
	Sound: string,
}

local ANY = { [""] = true, Crouch = true, LowCover = true }
local STAND = { [""] = true, Crouch = true }

local Actions = {
	PickSmall = { Hands = 1, Seconds = 0.42, Contact = 0.48, Speed = 0.6, Stances = ANY, Pose = "Reach", Bend = 0.16, Sound = "Rustle" },
	PickBottle = { Hands = 1, Seconds = 0.55, Contact = 0.5, Speed = 0.6, Stances = ANY, Pose = "Reach", Bend = 0.18, Sound = "Glass" },
	PickMedicine = { Hands = 1, Seconds = 0.5, Contact = 0.5, Speed = 0.6, Stances = ANY, Pose = "Reach", Bend = 0.18, Sound = "Rustle" },
	PickCash = { Hands = 1, Seconds = 0.55, Contact = 0.55, Speed = 0.6, Stances = ANY, Pose = "Reach", Bend = 0.2, Sound = "Cash" },
	PickLow = { Hands = 1, Seconds = 0.8, Contact = 0.55, Speed = 0.35, Stances = ANY, Pose = "Reach", Bend = 0.75, Sound = "Rustle" },
	PickHigh = { Hands = 1, Seconds = 0.65, Contact = 0.55, Speed = 0.5, Stances = STAND, Pose = "Reach", Bend = -0.08, Sound = "Rustle" },
	PickWide = { Hands = 2, Seconds = 0.85, Contact = 0.55, Speed = 0.35, Stances = STAND, Pose = "Reach", Bend = 0.3, Sound = "Heavy" },
	Lift = { Hands = 2, Seconds = 1.05, Contact = 0.38, Speed = 0, Stances = STAND, Pose = "Carry", Bend = 0.7, Sound = "Heavy" },
	Carry = { Hands = 2, Seconds = math.huge, Contact = 0, Speed = 0.75, Stances = STAND, Pose = "Carry", Bend = 0, Sound = "" },
	CarryHeavy = { Hands = 2, Seconds = math.huge, Contact = 0, Speed = 0.55, Stances = STAND, Pose = "Carry", Bend = 0.12, Sound = "" },
	PutDown = { Hands = 2, Seconds = 0.7, Contact = 0.6, Speed = 0, Stances = STAND, Pose = "Carry", Bend = 0.7, Sound = "Heavy" },
	Stow = { Hands = 2, Seconds = 0.8, Contact = 0.6, Speed = 0, Stances = STAND, Pose = "Carry", Bend = 0.25, Sound = "Heavy" },
} :: { [string]: any }

-- Heights and reaches are measured from the middle of the body, 3 studs over the ground. The root part of a
-- standard body is there, but Street Kid's sits higher, almost at the head: this is how much higher.
function Actions.Rise(humanoid: Humanoid?, root: BasePart): number
	if not humanoid or humanoid.RigType ~= Enum.HumanoidRigType.R15 then
		return 0
	end
	return math.clamp(humanoid.HipHeight + root.Size.Y / 2 - 3, -1.5, 3)
end

function Actions.Middle(humanoid: Humanoid?, root: BasePart): Vector3
	return root.Position - Vector3.yAxis * Actions.Rise(humanoid, root)
end

-- The middle of a character's body. Not GetPivot: Street Kid's pivot is at the feet.
function Actions.Where(character: Model): Vector3
	local root = character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then Actions.Middle(character:FindFirstChildOfClass("Humanoid"), root) else character:GetPivot().Position
end

-- Puts the middle of a character's body at a place, whatever its pivot and its height are.
function Actions.Place(character: Model, at: CFrame)
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		local rise = Actions.Rise(character:FindFirstChildOfClass("Humanoid"), root)
		character:PivotTo((at + Vector3.yAxis * math.max(rise, 0)) * root.CFrame:ToObjectSpace(character:GetPivot()))
	else
		character:PivotTo(at)
	end
end

-- Where carried cargo sits, seen from the root part.
function Actions.CarryFrame(size: Vector3, rise: number?): CFrame
	return CFrame.new(0, -0.35 + size.Y * 0.12 - (rise or 0), -(0.75 + size.Z / 2))
end

-- The clip for a loose item: by its height against the middle of the body first, then by what it is.
function Actions.PickClip(item: any, height: number): string
	if item.Width * item.Height >= 4 then
		return "PickWide"
	elseif height < -1.3 then
		return "PickLow"
	elseif height > 1.9 then
		return "PickHigh"
	elseif string.find(item.Art, "^bottle") or string.find(item.Art, "^vial") then
		return "PickBottle"
	elseif item.Category == "Medical" then
		return "PickMedicine"
	elseif string.find(item.Art, "^cash") or string.find(item.Art, "^goldbar") then
		return "PickCash"
	end
	return "PickSmall"
end

return Actions
