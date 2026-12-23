--!strict
-- Residential robbery: keyed safes, security rooms and private vaults, plus every searchable container of the nine homes.
-- Goes into ServerScriptService.Server.Services. The server owns every lock; clients only trigger prompts and see the result.
--
-- What it reads from the placed map (Place_Map.luau writes it):
--   Points/LOOT_*   LootKind, Property, LootId, LootTable, Slots, Moves; on a keyed safe also Key, Prompt, Need
--   Points/ENTRY_*  Key, Prompt, Need, Moves; the entrance of a security room or private vault
--   Interactive/*   the moving parts named by Moves (attribute uid), pivot at the hinge, with swing, tilt or slide
-- It never touches the alarm boxes or the alarm of a home. A future alarm service can listen to Service.Unlocked.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.ResidentialKeyConfig)
local DataService = require(script.Parent.DataService)
local InventoryService = require(script.Parent.InventoryService)
local LootService = require(script.Parent.LootService)
local Remotes = require(script.Parent.Remotes)

type Mover = { Model: Model, Closed: CFrame, Open: CFrame, Seconds: number, Alpha: NumberValue, IsOpen: boolean }
type Lock = {
	Id: string,
	Property: string,
	Tier: string,
	Point: BasePart,
	Prompt: ProximityPrompt,
	Movers: { Mover },
	Lights: { Model },
	Boxes: { any },
	Unlocked: boolean,
	Closed: boolean, -- an unlocked door that somebody pushed shut
	Deadline: number,
	UnlockedAt: number,
	IsSafe: boolean,
}

local Service = {}
local locks: { [string]: Lock } = {}
local lastTry: { [Player]: number } = {}
local holding: { [Player]: { Lock: Lock, Since: number } } = {}
local unlocked = Instance.new("BindableEvent")
Service.Unlocked = unlocked.Event -- (player, property, tier)
Service.Locks = locks

-- ---------------------------------------------------------------- moving parts

local function newMover(model: Model, scale: number): Mover
	local closed = model:GetPivot()
	local swing = model:GetAttribute("swing") or 0
	local tilt = model:GetAttribute("tilt") or 0
	local slide = (model:GetAttribute("slide") or 0) * scale
	local lift = (model:GetAttribute("lift") or 0) * scale
	local kind = tostring(model:GetAttribute("Interactive"))
	local ajar = Config.AjarDegrees[kind]
	if ajar then
		swing = math.sign(swing) * math.min(math.abs(swing), math.rad(ajar))
	end
	-- The pivot keeps the axes of the map file: X along the furniture, -Y out of its front, Z up.
	local open = closed * CFrame.new(0, -slide, lift) * CFrame.Angles(tilt, 0, swing)
	local alpha = Instance.new("NumberValue")
	local mover = { Model = model, Closed = closed, Open = open, Seconds = Config.OpenSeconds[kind] or 0.5, Alpha = alpha, IsOpen = false }
	alpha.Changed:Connect(function(value)
		-- Swing by angle, not in a straight line, so a hinge stays a hinge.
		model:PivotTo(closed * CFrame.new(0, -slide * value, lift * value) * CFrame.Angles(tilt * value, 0, swing * value))
	end)
	return mover
end

local function solid(model: Model, on: boolean)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			if part:GetAttribute("Solid") == nil then
				part:SetAttribute("Solid", part.CanCollide)
			end
			part.CanCollide = on and part:GetAttribute("Solid") == true
		end
	end
end

local function move(mover: Mover, open: boolean)
	if mover.IsOpen == open then
		return
	end
	mover.IsOpen = open
	mover.Model:SetAttribute("Open", open)
	solid(mover.Model, false) -- a moving door never pushes or traps a player
	local tween = TweenService:Create(mover.Alpha, TweenInfo.new(mover.Seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { Value = if open then 1 else 0 })
	tween.Completed:Once(function(state)
		if state == Enum.PlaybackState.Completed then
			solid(mover.Model, true)
		end
	end)
	tween:Play()
end

local function moveAll(movers: { Mover }, open: boolean)
	for _, mover in movers do
		move(mover, open)
	end
end

-- ---------------------------------------------------------------- keys and checks

-- The first accepted key the player owns enough of, or nil. A key of another tier is never accepted, higher or lower.
local function keyOf(player: Player, tier: string): string?
	local data = DataService.Get(player)
	if not data then
		return nil
	end
	local rule = Config.Tiers[tier]
	for _, id in rule.Items do
		if (data.Inventory[id] or 0) >= rule.KeysPerUnlock then
			return id
		end
	end
	return nil
end

local function sightClear(from: Vector3, lock: Lock): boolean
	-- Only walls and furniture hide a lock, never another player standing in front of it.
	local ignore: { Instance } = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	for _, mover in lock.Movers do
		table.insert(ignore, mover.Model)
	end
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	local target = lock.Point.Position
	local hit = workspace:Raycast(from, target - from, params)
	return hit == nil or (hit.Position - target).Magnitude <= 2.6
end

-- Alive, on foot, in the city, near the lock and with a clear view of it.
local function canReach(player: Player, lock: Lock): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local head = character and character:FindFirstChild("Head")
	if not character or not humanoid or not head or not head:IsA("BasePart") then
		return false
	end
	if humanoid.Health <= 0 or humanoid.SeatPart or player:GetAttribute("Location") ~= Config.Location then
		return false
	end
	if (head.Position - lock.Point.Position).Magnitude > Config.MaxDistance then
		return false
	end
	return sightClear(head.Position, lock)
end

-- ---------------------------------------------------------------- lock state

local function paint(lock: Lock)
	local color = if lock.Unlocked then Config.UnlockedLight else Config.Tiers[lock.Tier].Color
	for _, light in lock.Lights do
		for _, part in light:GetDescendants() do
			if part:IsA("BasePart") and part.Material == Enum.Material.Neon then
				part.Color = color
			end
		end
	end
end

local function refresh(lock: Lock)
	local point, prompt, rule = lock.Point, lock.Prompt, Config.Tiers[lock.Tier]
	point:SetAttribute("Locked", not lock.Unlocked)
	for _, mover in lock.Movers do
		mover.Model:SetAttribute("Locked", not lock.Unlocked)
	end
	if not lock.Unlocked then
		prompt.ActionText = point:GetAttribute("Prompt") or "Unlock"
		prompt.ObjectText = point:GetAttribute("Need") or ("Requires " .. rule.KeyName)
		prompt.HoldDuration = Config.HoldSeconds
		prompt.Enabled = true
	else
		prompt.ActionText = if lock.Closed then "Open Door" else "Close Door"
		prompt.ObjectText = rule.OpenedName
		prompt.HoldDuration = 0
		prompt.Enabled = not lock.IsSafe
	end
	for _, box in lock.Boxes do
		LootService.SetLocked(box, not lock.Unlocked)
	end
	paint(lock)
end

local function someoneNear(lock: Lock): boolean
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character and (character:GetPivot().Position - lock.Point.Position).Magnitude <= Config.RelockClearRadius then
			return true
		end
	end
	return false
end

local function relock(lock: Lock)
	lock.Unlocked, lock.Closed, lock.Deadline = false, false, 0
	moveAll(lock.Movers, false)
	for _, box in lock.Boxes do
		LootService.Reset(box)
	end
	refresh(lock)
end

local function scheduleRelock(lock: Lock, seconds: number)
	local deadline = lock.Deadline
	task.delay(seconds, function()
		if not lock.Unlocked or lock.Deadline ~= deadline then
			return
		end
		if someoneNear(lock) then
			scheduleRelock(lock, Config.RelockRetrySeconds)
		else
			relock(lock)
		end
	end)
end

-- Every check runs before the state changes, and nothing between the state check and the change can yield,
-- so two players can never unlock (or pay for) the same lock twice.
function Service.TryUnlock(player: Player, lock: Lock): (boolean, string)
	if lock.Unlocked then
		return false, "AlreadyUnlocked"
	end
	if not DataService.Get(player) then
		return false, "NoData"
	end
	if not canReach(player, lock) then
		return false, "OutOfReach"
	end
	local rule = Config.Tiers[lock.Tier]
	local key = keyOf(player, lock.Tier)
	if not key then
		Remotes.Notify:FireClient(player, rule.Missing, "error")
		return false, "KeyRequired"
	end

	lock.Unlocked = true
	lock.Closed = false
	lock.UnlockedAt = os.clock()
	lock.Deadline = workspace:GetServerTimeNow() + Config.RelockSeconds
	if rule.ConsumeKey then
		DataService.AddItem(player, key, -rule.KeysPerUnlock)
		InventoryService.Push(player)
	end
	refresh(lock)
	moveAll(lock.Movers, true)
	scheduleRelock(lock, Config.RelockSeconds)
	Remotes.Notify:FireClient(player, rule.Success, rule.Toast)
	unlocked:Fire(player, lock.Property, lock.Tier)
	return true, "Unlocked"
end

local function onTriggered(player: Player, lock: Lock)
	local now = os.clock()
	if now - (lastTry[player] or -1) < Config.PlayerCooldown then
		return
	end
	lastTry[player] = now
	-- The client runs the hold. A trigger without a hold of the right length is an interrupted or faked one.
	local hold = holding[player]
	holding[player] = nil
	if lock.Unlocked then
		-- Somebody else was faster while this player was still holding: that press was meant to unlock, not to shut the door.
		if hold and hold.Lock == lock and hold.Since < lock.UnlockedAt or now - lock.UnlockedAt < Config.ToggleDelay then
			return
		end
		if not lock.IsSafe and canReach(player, lock) then
			lock.Closed = not lock.Closed
			moveAll(lock.Movers, not lock.Closed)
			refresh(lock)
		end
		return
	end
	if not hold or hold.Lock ~= lock or now - hold.Since < Config.HoldSeconds * 0.8 then
		return
	end
	Service.TryUnlock(player, lock)
end

-- ---------------------------------------------------------------- start

local function newPrompt(parent: Instance): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "LockPrompt"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = Config.PromptDistance
	prompt.RequiresLineOfSight = false
	prompt.Parent = parent
	return prompt
end

local function partsOf(point: Instance, byId: { [string]: Model }): { Model }
	local found = {}
	for id in tostring(point:GetAttribute("Moves") or ""):gmatch("[^/]+") do
		local model = byId[id]
		if model then
			table.insert(found, model)
		else
			warn("[ResidentialRobbery] " .. point.Name .. ": moving part " .. id .. " is missing")
		end
	end
	return found
end

-- map: the model made by Place_Map.luau. Returns how many locks and containers were set up.
function Service.Start(map: Instance): { Locks: number, Containers: number }
	local points = map:FindFirstChild("Points", true)
	local interactive = map:FindFirstChild("Interactive", true)
	assert(points and interactive, "[ResidentialRobbery] the map has no Points or Interactive folder")
	local scale = map:GetAttribute("Scale") or 1.3
	local count = { Locks = 0, Containers = 0 }

	local byId: { [string]: Model } = {}
	for _, model in interactive:GetDescendants() do
		local id = model:IsA("Model") and model:GetAttribute("uid")
		if id then
			byId[id] = model :: Model
		end
	end

	-- 1. Locks: the entrance of a secure room, or the safe itself in a Green home.
	local roomLock: { [string]: Lock } = {}
	for _, point in points:GetChildren() do
		local home = point:GetAttribute("Property")
		local key = point:GetAttribute("Key")
		-- Only points with a prompt are locks: ROOM_* markers carry the key colour too, but they are information.
		if point:IsA("BasePart") and home and key and point:GetAttribute("Prompt") and Config.Homes[home] == key then
			local movers, lights = {}, {}
			for _, model in partsOf(point, byId) do
				if model:GetAttribute("Interactive") == "LockLight" then
					table.insert(lights, model)
				else
					table.insert(movers, newMover(model, scale))
				end
			end
			local lock: Lock = {
				Id = point.Name,
				Property = home,
				Tier = key,
				Point = point,
				Prompt = newPrompt(point),
				Movers = movers,
				Lights = lights,
				Boxes = {},
				Unlocked = false,
				Closed = false,
				Deadline = 0,
				UnlockedAt = 0,
				IsSafe = point:GetAttribute("LootKind") ~= nil,
			}
			lock.Prompt.PromptButtonHoldBegan:Connect(function(player)
				holding[player] = { Lock = lock, Since = os.clock() }
			end)
			lock.Prompt.Triggered:Connect(function(player)
				onTriggered(player, lock)
			end)
			locks[lock.Id] = lock
			roomLock[home] = lock
			count.Locks += 1
		end
	end

	-- 2. Containers. Those with a loot table of the secure room (or the Green safe) hang on the lock of their home.
	for _, point in points:GetChildren() do
		local home = point:GetAttribute("Property")
		local spec = Config.Containers[point:GetAttribute("LootKind") or ""]
		if point:IsA("BasePart") and home and spec and Config.Homes[home] then
			local tableName = point:GetAttribute("LootTable")
			local keyed = tableName ~= nil and Config.Loot[tableName] ~= nil
			local loot = Config.Loot[if keyed then tableName else "Home"][spec.Kind] or Config.Loot.Home[spec.Kind]
			local lock = if keyed then roomLock[home] else nil
			local movers: { Mover }
			if lock and lock.Point == point then
				movers = lock.Movers -- the door of the Green safe opens with the key
			else
				movers = {}
				for _, model in partsOf(point, byId) do
					table.insert(movers, newMover(model, scale))
				end
			end
			local models = {}
			for _, mover in movers do
				table.insert(models, mover.Model)
			end
			local box = LootService.Register({
				Kind = spec.Kind,
				Anchor = point,
				Location = Config.Location,
				Title = spec.Name,
				Odds = loot.Odds,
				Most = loot.Most,
				Ignore = models,
				Refill = not keyed,
				OnOpen = function()
					moveAll(movers, true)
				end,
				OnReset = function()
					moveAll(movers, false)
				end,
			})
			if lock then
				table.insert(lock.Boxes, box)
			elseif keyed then
				warn("[ResidentialRobbery] " .. point.Name .. " has a secure loot table but its home has no lock")
			end
			count.Containers += 1
		end
	end

	for _, lock in locks do
		refresh(lock)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastTry[player], holding[player] = nil, nil
	end)
	print(("[ResidentialRobbery] %d locks, %d containers"):format(count.Locks, count.Containers))
	return count
end

Service.Relock = relock

return Service
