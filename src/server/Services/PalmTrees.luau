--!strict
-- PalmTrees: plants copies of ServerStorage.PalmTree (the Meshy palm, blender/masini/palm_tree/) around the
-- motel spawn, standing on whatever ground is there. Each copy is scaled to HEIGHT studs, turned and sized a
-- little differently so they do not look stamped.

local ServerStorage = game:GetService("ServerStorage")

local WorldBuilder = require(script.Parent.WorldBuilder)

local PalmTrees = {}

local HEIGHT = 28 -- studs (about 8 m)
-- around the motel spawn: (right, forward) in studs from the spawn pad
local SPOTS = {
	Vector2.new(-38, 10),
	Vector2.new(-46, 34),
	Vector2.new(40, 14),
	Vector2.new(50, 38),
	Vector2.new(-30, -26),
	Vector2.new(34, -30),
}

function PalmTrees.Start()
	local template = ServerStorage:FindFirstChild("PalmTree")
	if not template or not template:IsA("Model") then
		warn("[PalmTrees] ServerStorage.PalmTree is missing")
		return
	end
	local _, size = template:GetBoundingBox()
	local base = HEIGHT / size.Y
	local origin = WorldBuilder.GetSpawnCFrame("Motel")
	local folder = Instance.new("Folder")
	folder.Name = "PalmTrees"
	folder.Parent = workspace
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { folder }
	local rng = Random.new(7)
	for i, spot in SPOTS do
		local flat = origin * CFrame.new(spot.X, 0, -spot.Y)
		local hit = workspace:Raycast(flat.Position + Vector3.new(0, 60, 0), Vector3.new(0, -200, 0), params)
		if not hit then
			continue
		end
		local tree = template:Clone()
		tree.Name = "PalmTree_" .. i
		for _, d in tree:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
			end
		end
		tree:ScaleTo(base * rng:NextNumber(0.85, 1.15))
		local cf, sz = tree:GetBoundingBox()
		local turn = CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
		-- pivot so the bottom of the bounding box sits slightly into the ground at the hit point
		local bottom = cf.Position - Vector3.new(0, sz.Y / 2, 0)
		local offset = tree:GetPivot().Position - bottom
		tree:PivotTo(CFrame.new(hit.Position + offset - Vector3.new(0, 0.3, 0)) * turn)
		tree.Parent = folder
	end
	print("[PalmTrees] planted", #folder:GetChildren())
end

return PalmTrees
