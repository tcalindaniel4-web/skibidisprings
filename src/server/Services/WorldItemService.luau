--!strict
-- WorldItemService: loose items you pick up by hand and cargo you carry with both hands.
-- Core.World keeps the truth (one place per thing); this service checks the player, times the reach
-- with shared/Actions and shows the result. It never opens a window.
--   Place(itemId, cframe, options)       a loose item on a shelf, table or floor
--   PlaceCargo(itemId, cframe, options)  a crate, bank bag or safe
--   AddTrunk(vehicle, point, capacity)   a vehicle that takes cargo
-- Options: Ground (the cframe of cargo is a spot on the floor), Count, Parent, Location (zone the player must be in), Source (where it was stolen), OnTaken(player, thing)

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Actions = require(Shared.Actions)
local Props = require(Shared.Items.Props)
local Registry = require(Shared.Items.Registry)
local World = require(script.Parent.Parent.Core.World)
local InventoryService = require(script.Parent.InventoryService)
local ShiftService = require(script.Parent.ShiftService)
local Remotes = require(script.Parent.Remotes)

local WorldItemService = {}

local REACH = 4.4 -- from the middle of the body to the thing: an arm's length and a lean
local CARGO_REACH = 6
local TRUNK_REACH = 9
local HEAVY: { [string]: boolean } = { cargosafe = true, pallet = true, goldduck = true }

type Shown = { Model: Model, Size: Vector3, Prompt: ProximityPrompt?, Options: any, By: number?, From: number? } -- By: who carried it last; From: who carried it before that

local store = World.New()
local shown: { [string]: Shown } = {}
local trunks: { [Instance]: any } = {} -- Point, Capacity, Key, Last (place), Load(player), Unload(player)
local folder: Folder

local function say(player: Player, text: string, kind: string?)
	Remotes.Notify:FireClient(player, text, kind or "error")
end

local function parts(player: Player): (Model?, Humanoid?, BasePart?, BasePart?)
	local character = player.Character
	if not character then
		return nil, nil, nil, nil
	end
	return character, character:FindFirstChildOfClass("Humanoid"),
		character:FindFirstChild("HumanoidRootPart") :: BasePart?, character:FindFirstChild("Head") :: BasePart?
end

-- Walls, closed doors and closed glass hide a thing; people and the thing itself do not.
local function visible(from: Vector3, to: Vector3, own: Instance?): boolean
	local ignore: { Instance } = { folder }
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	if own then
		table.insert(ignore, own)
	end
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	local hit = workspace:Raycast(from, to - from, params)
	return hit == nil or (hit.Position - to).Magnitude < 0.35
end

-- Why this player cannot start an action here, or nil when they can.
local function refuse(player: Player, point: Vector3, reach: number, location: string?, own: Instance?): string?
	local _, humanoid, root, head = parts(player)
	if not humanoid or not root or not head or humanoid.Health <= 0 or humanoid.SeatPart then
		return "Body"
	elseif location and player:GetAttribute("Location") ~= location then
		return "Place"
	elseif (Actions.Middle(humanoid, root) - point).Magnitude > reach then
		return "Far"
	elseif humanoid.FloorMaterial == Enum.Material.Air then
		return "Air"
	elseif not visible(head.Position, point, own) then
		return "Hidden"
	end
	return nil
end

local function stanceOf(character: Model): string
	return (character:GetAttribute("MotionStance") :: string?) or ""
end

-- The attributes every client reads to draw the same movement.
local function begin(character: Model, name: string, point: Vector3?)
	character:SetAttribute("ActAt", workspace:GetServerTimeNow())
	character:SetAttribute("ActPoint", point)
	character:SetAttribute("ActGot", nil)
	character:SetAttribute("Act", name)
	character:SetAttribute("HandsBusy", name)
	character:SetAttribute("SpeedCap", Actions[name].Speed)
end

-- Back to the state the hands are really in: carrying, or free.
local function rest(player: Player, character: Model)
	local thing = World.Of(store, player.UserId)
	if thing then
		local word = string.split(Registry.ById[thing.Item].Art, ";")[1]
		character:SetAttribute("Cargo", thing.Id)
		character:SetAttribute("CargoItem", thing.Item)
		begin(character, if HEAVY[word] then "CarryHeavy" else "Carry", nil)
	else
		for _, name in { "Act", "ActAt", "ActPoint", "ActGot", "ActSize", "HandsBusy", "SpeedCap", "Cargo", "CargoItem" } do
			character:SetAttribute(name, nil)
		end
	end
end

-- Runs one timed action. contact() is called at the moment of contact when stillFine() still holds.
local function run(player: Player, character: Model, name: string, point: Vector3?, stillFine: () -> boolean, contact: () -> (), stopped: () -> ())
	local action = Actions[name]
	begin(character, name, point)
	local started = character:GetAttribute("ActAt")
	task.delay(action.Seconds * action.Contact, function()
		if character.Parent and player.Character == character and stillFine() then
			contact()
		else
			stopped()
		end
	end)
	task.delay(action.Seconds, function()
		if character.Parent and character:GetAttribute("ActAt") == started then
			rest(player, character)
		end
	end)
end

local function free(player: Player, character: Model, name: string): boolean
	if character:GetAttribute("HandsBusy") or player:GetAttribute("AKReload") or character:GetAttribute("AKReady") then
		return false
	end
	return Actions[name].Stances[stanceOf(character)] == true
end

-- ------------------------------------------------------------------ loose items

local function promptFor(id: string, action: string, reach: number, size: Vector3): ProximityPrompt
	local model = shown[id].Model
	local main = model.PrimaryPart :: BasePart
	local face = Instance.new("Attachment")
	face.Name = "Grip"
	face.Parent = main
	face.WorldPosition = model:GetPivot().Position
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "PickPrompt"
	prompt.ActionText = action
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = reach
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt.UIOffset = Vector2.new(0, -math.clamp(size.Y * 20, 20, 70))
	prompt:SetAttribute("Reach", reach)
	prompt:SetAttribute("NeedsFree", true)
	prompt:SetAttribute("Whole", true) -- its own model never hides it
	prompt.Parent = face
	CollectionService:AddTag(prompt, "AimPrompt")
	return prompt
end

local function label(thing: World.Thing): string
	return Registry.ById[thing.Item].Name .. (if thing.Count > 1 then " ×" .. thing.Count else "")
end

local function show(thing: World.Thing, where: CFrame, options: any): Shown
	local model, size = Props.Build(thing.Item)
	model.PrimaryPart = model:FindFirstChildWhichIsA("BasePart")
	model:PivotTo(where)
	model:SetAttribute("ThingId", thing.Id)
	model:SetAttribute("Item", thing.Item)
	local entry: Shown = { Model = model, Size = size, Options = options }
	shown[thing.Id] = entry
	model.Parent = options.Parent or folder
	return entry
end

local function hide(id: string)
	local entry = shown[id]
	if entry then
		shown[id] = nil
		entry.Model:Destroy()
	end
end

local function pickUp(player: Player, thing: World.Thing)
	local character, humanoid, root = parts(player)
	local entry = shown[thing.Id]
	if not character or not root or not entry then
		return
	end
	local item = Registry.ById[thing.Item]
	local point = entry.Model:GetPivot().Position
	local name = Actions.PickClip(item, point.Y - Actions.Middle(humanoid, root).Y)
	if not free(player, character, name) then
		return
	end
	local why = refuse(player, point, REACH + 0.6, entry.Options.Location, entry.Model)
	if why then
		if why == "Far" then
			say(player, "Move closer.", "info")
		end
		return
	end
	if not InventoryService.CanAdd(player, thing.Item) then
		say(player, "Bag full. " .. item.Name .. " needs a free " .. item.Width .. " × " .. item.Height .. " space.")
		return
	end
	local ok, action = World.Reserve(store, thing.Id, player.UserId, os.clock(), Actions[name].Seconds + 1)
	if not ok then
		return
	end
	run(player, character, name, point, function()
		return refuse(player, point, REACH + 2, entry.Options.Location, entry.Model) == nil
	end, function()
		local result = World.PickUp(store, thing.Id, player.UserId, action, os.clock(), function(id, count)
			return InventoryService.Give(player, id, count)
		end)
		if result.Ok then
			character:SetAttribute("ActGot", result.Item)
			if result.Left == 0 then
				hide(thing.Id)
			elseif entry.Prompt then
				entry.Prompt.ObjectText = label(thing)
			end
			Remotes.PickedUp:FireClient(player, result.Item, result.Count, result.Left)
			ShiftService.Note(player, "Picked", 1)
			if entry.Options.OnTaken then
				entry.Options.OnTaken(player, thing)
			end
		elseif result.Why == "Full" then
			say(player, "Bag full.")
		end
	end, function()
		World.Release(store, thing.Id, action)
	end)
end

function WorldItemService.Place(id: string, where: CFrame, options: any?): World.Thing
	local settings = options or {}
	assert(Registry.ById[id], "unknown item " .. id)
	local thing = World.Add(store, "Loose", id, settings.Count, settings.Source)
	local entry = show(thing, where, settings)
	local prompt = promptFor(thing.Id, "Pick up", REACH, entry.Size)
	prompt.ObjectText = label(thing)
	prompt:SetAttribute("Precise", true)
	prompt.Triggered:Connect(function(player)
		WorldItemService.Use(player, thing.Id)
	end)
	entry.Prompt = prompt
	return thing
end

-- ------------------------------------------------------------------ cargo

-- On the ground cargo is one solid, anchored thing.
local function solid(model: Model, on: boolean)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanCollide = on
			part.CanQuery = on
			part.Anchored = on
			part.Massless = not on
		end
	end
end

local function unhook(model: Model)
	for _, joint in model:GetDescendants() do
		if joint:IsA("Weld") then
			joint:Destroy()
		end
	end
end

-- In the hands it hangs on one weld to the root part, so every client sees it without a script.
-- HandPose moves that weld on each screen while the cargo is lifted or put down.
local function hook(entry: Shown, root: BasePart)
	local model = entry.Model
	local pivot = model:GetPivot()
	local main = model.PrimaryPart :: BasePart
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part ~= main then
			local joint = Instance.new("Weld")
			joint.Part0, joint.Part1 = main, part
			joint.C0 = main.CFrame:ToObjectSpace(part.CFrame)
			joint.Parent = part
		end
	end
	local weld = Instance.new("Weld")
	weld.Name = "CargoWeld"
	weld:SetAttribute("Size", entry.Size)
	weld:SetAttribute("Model", model.Name)
	weld.Part0, weld.Part1 = root, main
	weld.C1 = main.CFrame:ToObjectSpace(pivot)
	local holder = root.Parent
	weld.C0 = Actions.CarryFrame(entry.Size, Actions.Rise(holder and holder:FindFirstChildOfClass("Humanoid"), root))
	solid(model, false)
	weld.Parent = root
end

local function unhand(root: Instance?)
	local weld = root and root:FindFirstChild("CargoWeld")
	if weld then
		weld:Destroy()
	end
end

local function lift(player: Player, thing: World.Thing, point: Vector3, own: Instance?, reach: number)
	local character = parts(player)
	local entry = shown[thing.Id]
	if not character or not entry or not free(player, character, "Lift") then
		return
	end
	local ok, action = World.Reserve(store, thing.Id, player.UserId, os.clock(), Actions.Lift.Seconds + 1)
	if not ok then
		return
	end
	character:SetAttribute("ActSize", entry.Size)
	run(player, character, "Lift", point, function()
		return refuse(player, point, reach + 1.5, entry.Options.Location, own) == nil
	end, function()
		local wasIn = thing.Holder
		if World.Lift(store, thing.Id, player.UserId, action, os.clock()).Ok then
			if InventoryService.Found then
				InventoryService.Found(player, { thing.Item })
			end
			if entry.Prompt then
				entry.Prompt.Enabled = false
			end
			entry.Model:SetAttribute("Carrier", player.UserId)
			if entry.By ~= player.UserId then
				entry.From, entry.By = entry.By, player.UserId
			end
			entry.Model.Parent = folder
			hook(entry, character:FindFirstChild("HumanoidRootPart") :: BasePart)
			character:SetAttribute("Cargo", thing.Id)
			character:SetAttribute("CargoItem", thing.Item)
			WorldItemService.CountTrunk(wasIn)
			if entry.Options.OnTaken then
				entry.Options.OnTaken(player, thing)
			end
		end
	end, function()
		World.Release(store, thing.Id, action)
	end)
end

-- A free spot on solid ground in front of the player, or nil.
local function spotFor(character: Model, root: BasePart, size: Vector3): CFrame?
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true
	local overlap = OverlapParams.new()
	overlap.FilterDescendantsInstances = { character }
	overlap.RespectCanCollide = true
	local facing = CFrame.lookAt(root.Position, root.Position + root.CFrame.LookVector * Vector3.new(1, 0, 1))
	for _, offset in { Vector3.new(0, 0, -2.9), Vector3.new(1.8, 0, -2.4), Vector3.new(-1.8, 0, -2.4), Vector3.new(0, 0, 2.9) } do
		local top = (facing * CFrame.new(offset)).Position
		if not workspace:Raycast(root.Position, top - root.Position, params) then
			local ground = workspace:Raycast(top + Vector3.yAxis, Vector3.new(0, -7, 0), params)
			if ground and ground.Normal.Y > 0.7 then
				local where = CFrame.new(ground.Position + Vector3.new(0, size.Y / 2 + 0.03, 0)) * facing.Rotation
				if #workspace:GetPartBoundsInBox(where + Vector3.new(0, 0.1, 0), size - Vector3.new(0.1, 0.15, 0.1), overlap) == 0 then
					return where
				end
			end
		end
	end
	return nil
end

local function settle(id: string, where: CFrame)
	local entry = shown[id]
	if entry then
		unhook(entry.Model)
		solid(entry.Model, true)
		entry.Model:SetAttribute("Carrier", nil)
		entry.Model:PivotTo(where)
		entry.Model.Parent = entry.Options.Parent or folder
		if entry.Prompt then
			entry.Prompt.Enabled = true
		end
	end
end

function WorldItemService.PutDown(player: Player): boolean
	local character, humanoid, root = parts(player)
	local thing = World.Of(store, player.UserId)
	local act = character and character:GetAttribute("Act")
	if not character or not humanoid or not root or not thing or (act ~= "Carry" and act ~= "CarryHeavy") then
		return false
	end
	local where = spotFor(character, root, shown[thing.Id].Size)
	if not where or humanoid.FloorMaterial == Enum.Material.Air then
		say(player, "No room to drop.")
		return false
	end
	run(player, character, "PutDown", where.Position, function()
		return humanoid.Health > 0
	end, function()
		local id = World.PutDown(store, player.UserId)
		if id then
			unhand(root)
			settle(id, where)
			character:SetAttribute("Cargo", nil)
		end
	end, function() end)
	return true
end

-- Death, leaving, respawn: the cargo lands where the body was, once.
local function dropNow(player: Player, character: Model?)
	local at = character and character:GetPivot()
	local id = World.Leave(store, player.UserId)
	unhand(character and character:FindFirstChild("HumanoidRootPart"))
	if id and shown[id] then
		local size = shown[id].Size
		local base = at or shown[id].Model:GetPivot()
		local params = RaycastParams.new()
		params.FilterDescendantsInstances = { character :: any, folder }
		params.RespectCanCollide = true
		local ground = workspace:Raycast(base.Position + Vector3.yAxis, Vector3.new(0, -60, 0), params)
		settle(id, CFrame.new((if ground then ground.Position else base.Position) + Vector3.new(0, size.Y / 2 + 0.03, 0)))
	end
	if character and character.Parent then
		rest(player, character)
	end
end

-- For a player who is knocked down or gives up: the cargo falls where they stand.
function WorldItemService.LetGo(player: Player)
	if World.Of(store, player.UserId) then
		dropNow(player, player.Character)
	end
end

-- Who carried this before the one who carries it now?
function WorldItemService.CarrierBefore(id: string): number?
	return if shown[id] then shown[id].From else nil
end

function WorldItemService.PlaceCargo(id: string, where: CFrame, options: any?): World.Thing
	local settings = options or {}
	assert(Registry.ById[id] and Registry.ById[id].Place == "World", id .. " is not cargo")
	local thing = World.Add(store, "Cargo", id, 1, settings.Source)
	local entry = show(thing, where, settings)
	if settings.Ground then
		entry.Model:PivotTo(where + Vector3.yAxis * (entry.Size.Y / 2 + 0.05)) -- where is a spot on the floor
	end
	solid(entry.Model, true)
	local prompt = promptFor(thing.Id, "Carry", CARGO_REACH, entry.Size)
	prompt.ObjectText = label(thing)
	prompt.Triggered:Connect(function(player)
		WorldItemService.Use(player, thing.Id)
	end)
	entry.Prompt = prompt
	return thing
end

-- What the E key does on a thing in the world: a loose item goes into the bag, cargo into the hands.
function WorldItemService.Use(player: Player, id: string)
	local thing, entry = store.Things[id], shown[id]
	if not thing or not entry or thing.Where ~= "World" then
		return
	elseif thing.Kind == "Loose" then
		pickUp(player, thing)
		return
	end
	local point = entry.Model:GetPivot().Position
	if entry.Options.Owner and entry.Options.Owner ~= player.UserId then
		say(player, "This belongs to somebody else's contract.", "info")
		return
	end
	if refuse(player, point, CARGO_REACH + 0.8, entry.Options.Location, entry.Model) == nil then
		lift(player, thing, point, entry.Model, CARGO_REACH)
	end
end

-- What the player holds, for contracts, stations and buyers.
function WorldItemService.Held(player: Player): World.Thing?
	return World.Of(store, player.UserId)
end

-- Hands the carried cargo in, once. Returns its item id and origin, or nil.
function WorldItemService.HandIn(player: Player): (string?, string?)
	local character = player.Character
	local result = World.Consume(store, player.UserId)
	if not result.Ok then
		return nil, nil
	end
	hide(result.Id)
	if character then
		unhand(character:FindFirstChild("HumanoidRootPart"))
		character:SetAttribute("Cargo", nil)
		rest(player, character)
	end
	return result.Item, result.Source
end

-- Takes a thing out of the world, wherever it is: a cancelled contract, a cleared scene.
function WorldItemService.Remove(id: string)
	local thing = store.Things[id]
	if not thing or thing.Where == "Gone" then
		return
	end
	local holder = if thing.Where == "Hands" then Players:GetPlayerByUserId(tonumber(thing.Holder) or 0) else nil
	local trunk = if thing.Where == "Slot" then thing.Holder else nil
	World.Remove(store, id)
	hide(id)
	if holder and holder.Character then
		unhand(holder.Character:FindFirstChild("HumanoidRootPart"))
		holder.Character:SetAttribute("Cargo", nil)
		rest(holder, holder.Character)
	end
	if trunk then
		WorldItemService.CountTrunk(trunk)
	end
end

-- Everything this player carried last leaves the world: hands, trunk and ground. Used when a cycle ends.
function WorldItemService.Forget(player: Player): number
	local ids = {}
	for id, entry in shown do
		if entry.By == player.UserId then
			table.insert(ids, id)
		end
	end
	for _, id in ids do
		WorldItemService.Remove(id)
	end
	return #ids
end

function WorldItemService.Where(id: string): string?
	return if store.Things[id] then store.Things[id].Where else nil
end

-- ------------------------------------------------------------------ vehicles

local function trunkByKey(key: string?): (Instance?, any)
	for vehicle, trunk in trunks do
		if trunk.Key == key then
			return vehicle, trunk
		end
	end
	return nil, nil
end

function WorldItemService.CountTrunk(key: string?)
	local vehicle, trunk = trunkByKey(key)
	if vehicle then
		local count = World.Load(store, trunk.Key)
		vehicle:SetAttribute("Cargo", count)
		for _, prompt in trunk.Point:GetChildren() do
			if prompt:IsA("ProximityPrompt") then
				prompt.ObjectText = "Trunk  " .. count .. " / " .. trunk.Capacity
				if prompt.Name == "Unload" then
					prompt:SetAttribute("Empty", count == 0)
				end
			end
		end
	end
end

-- vehicle: a model with a PrimaryPart; mayUse(player) says who may load it.
function WorldItemService.AddTrunk(vehicle: Model, capacity: number, mayUse: (Player) -> boolean)
	local chassis = vehicle.PrimaryPart :: BasePart
	local point = Instance.new("Attachment")
	point.Name = "Trunk"
	point.Position = Vector3.new(0, 0.6, chassis.Size.Z / 2 + 1.4)
	point.Parent = chassis
	store.Next += 1
	local trunk: any = { Point = point, Capacity = capacity, Key = "v" .. store.Next, Last = chassis.CFrame }
	trunks[vehicle] = trunk

	local function prompt(name: string, text: string, need: string): ProximityPrompt
		local new = Instance.new("ProximityPrompt")
		new.Name = name
		new.ActionText = text
		new.KeyboardKeyCode = Enum.KeyCode.E
		new.MaxActivationDistance = TRUNK_REACH
		new.RequiresLineOfSight = false
		new:SetAttribute("Reach", TRUNK_REACH)
		new:SetAttribute(need, true)
		new:SetAttribute("Whole", true)
		new.Parent = point
		CollectionService:AddTag(new, "AimPrompt")
		return new
	end
	local function ready(player: Player): boolean
		if not mayUse(player) then
			say(player, "You cannot use this trunk.")
			return false
		elseif chassis.AssemblyLinearVelocity.Magnitude > 2 then
			say(player, "Stop the vehicle first.")
			return false
		end
		return refuse(player, point.WorldPosition, TRUNK_REACH + 1, nil, vehicle) == nil
	end
	trunk.Load = function(player: Player)
		local character = parts(player)
		local thing = World.Of(store, player.UserId)
		local act = character and character:GetAttribute("Act")
		if not character or not thing or (act ~= "Carry" and act ~= "CarryHeavy") or not ready(player) then
			return
		end
		if World.Load(store, trunk.Key) >= capacity then
			say(player, "The trunk is full.")
			return
		end
		run(player, character, "Stow", point.WorldPosition, function()
			return vehicle.Parent ~= nil and trunks[vehicle] ~= nil and chassis.AssemblyLinearVelocity.Magnitude <= 2
		end, function()
			local result = World.Stow(store, player.UserId, trunk.Key, capacity)
			if result.Ok then
				local entry = shown[result.Id]
				unhand(character:FindFirstChild("HumanoidRootPart"))
				unhook(entry.Model)
				solid(entry.Model, true)
				entry.Model:SetAttribute("Carrier", nil)
				entry.Model.Parent = nil
				character:SetAttribute("Cargo", nil)
				WorldItemService.CountTrunk(trunk.Key)
			else
				say(player, "The trunk is full.")
			end
		end, function() end)
	end
	trunk.Unload = function(player: Player)
		if not ready(player) then
			return
		end
		for _, thing in store.Things do
			if thing.Where == "Slot" and thing.Holder == trunk.Key then
				lift(player, thing, point.WorldPosition, vehicle, TRUNK_REACH)
				return
			end
		end
	end
	prompt("Load", "Load Cargo", "NeedsCargo").Triggered:Connect(trunk.Load)
	prompt("Unload", "Unload Cargo", "NeedsFree").Triggered:Connect(trunk.Unload)
	WorldItemService.CountTrunk(trunk.Key)
	chassis:GetPropertyChangedSignal("CFrame"):Connect(function()
		trunk.Last = chassis.CFrame
	end)
	vehicle.Destroying:Connect(function()
		trunk.Last = if chassis.Parent then chassis.CFrame else trunk.Last
		trunks[vehicle] = nil
		-- The cargo of a removed vehicle stays behind on the ground, never lost and never doubled.
		for index, id in World.Spill(store, trunk.Key) do
			local entry = shown[id]
			if entry then
				local row, column = (index - 1) // 4, (index - 1) % 4
				local at = (trunk.Last * CFrame.new(column * 2.8 - 4.2, 0, row * 2.6)).Position
				local params = RaycastParams.new()
				params.FilterDescendantsInstances = { folder, vehicle }
				params.RespectCanCollide = true
				local ground = workspace:Raycast(at + Vector3.new(0, 3, 0), Vector3.new(0, -40, 0), params)
				settle(id, CFrame.new((if ground then ground.Position else at) + Vector3.new(0, entry.Size.Y / 2 + 0.03, 0)))
			end
		end
	end)
end

function WorldItemService.Start()
	folder = Instance.new("Folder")
	folder.Name = "WorldItems"
	folder.Parent = workspace
	local function watch(player: Player)
		local function character(model: Model)
			local humanoid = model:WaitForChild("Humanoid", 10) :: Humanoid?
			if humanoid then
				humanoid.Died:Once(function()
					dropNow(player, model)
				end)
			end
		end
		player.CharacterAdded:Connect(character)
		player.CharacterRemoving:Connect(function(model)
			dropNow(player, model)
		end)
		if player.Character then
			task.spawn(character, player.Character)
		end
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		dropNow(player, player.Character)
	end)
	Remotes.HandsAction.OnServerEvent:Connect(function(player: Player, action: unknown)
		if action == "putdown" then
			WorldItemService.PutDown(player)
		end
	end)
end

WorldItemService.Store = store
WorldItemService.Trunks = trunks

return WorldItemService
