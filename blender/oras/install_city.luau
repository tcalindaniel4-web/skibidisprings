-- Studio Command Bar, Edit mode. Select only the newly imported model.
-- The original model is kept in ServerStorage for rollback.
assert(not game:GetService("RunService"):IsRunning(), "Stop the playtest first")
local selection = game:GetService("Selection"):Get()
assert(#selection == 1 and selection[1]:IsA("Model"), "Select the FBX model")
local incoming = selection[1]
local city = workspace.Maps.City
local old = city.SkibidiSprings_Map
local storage = game:GetService("ServerStorage")
local backup = "SkibidiSprings_Map_before_15475f8d"
assert(incoming.Parent == workspace and incoming ~= old, "Expected a new top-level model")
assert(not storage:FindFirstChild(backup), "Backup already exists")
assert(#old:GetChildren() == 992 and old:GetAttribute("SkibidiLook"), "Check previous city revision")
assert(#incoming:GetChildren() == 1048, "Unexpected FBX object count")

local reference = {}
local function materialKey(name)
    return name:match(".*__(.+)$")
end
for _, part in old:GetChildren() do
    local key = materialKey(part.Name)
    if key then
        reference[key] = reference[key] or part
    end
end
local names = {}
local newCount = 0
for _, part in incoming:GetChildren() do
    assert(part:IsA("MeshPart") and part.MeshId:match("^rbxassetid://%d+$"), part.Name)
    assert(not names[part.Name], "Duplicate " .. part.Name)
    names[part.Name] = true
    if not old:FindFirstChild(part.Name) then
        newCount += 1
        assert(reference[materialKey(part.Name)], "Missing style for " .. part.Name)
    end
end
assert(newCount == 72, "Check city revision and object names")
for _, item in incoming:GetDescendants() do
    assert(not item:IsA("LuaSourceContainer"), "Unexpected script in model")
end

-- Match the existing coordinate system independently of the importer's insertion point.
local anchor = "Buildings__Bld_Bank"
local scale = old[anchor].Size.X / incoming[anchor].Size.X
incoming:ScaleTo(incoming:GetScale() * scale)
incoming:PivotTo(old[anchor].CFrame * incoming[anchor].CFrame:Inverse() * incoming:GetPivot())
for _, name in {anchor, "Buildings__Bld_Hotel", "Parking_Lots__Parking"} do
    local part = incoming[name]
    assert((part.Position - old[name].Position).Magnitude < 0.1, "Misaligned " .. name)
    assert((part.Size - old[name].Size).Magnitude < 0.1, "Wrong scale " .. name)
end
for _, part in incoming:GetChildren() do
    local source = old:FindFirstChild(part.Name) or reference[materialKey(part.Name)]
    part.Anchored = true
    part.Material = source.Material
    part.MaterialVariant = source.MaterialVariant
    part.Color = source.Color
    part.CastShadow = source.CastShadow
    part.Transparency = source.Transparency
    part.Reflectance = source.Reflectance
    part.CanCollide = source.CanCollide
    part.CanTouch = source.CanTouch
    part.CanQuery = source.CanQuery
    part.CollisionGroup = source.CollisionGroup
    if part.CollisionFidelity ~= source.CollisionFidelity then
        part.CollisionFidelity = source.CollisionFidelity
    end
end
incoming:SetAttribute("SkibidiLook", true)
incoming:SetAttribute("CityFBX", "15475f8d7570b6c5f5ce281e1ca6fc3f122af85178ad2296bb93f3840b93b684")
incoming.Name = old.Name
old.Parent = storage
old.Name = backup
incoming.Parent = city
game:GetService("Selection"):Set({})
return "Installed 1048 city meshes. Backup: " .. old:GetFullName()
