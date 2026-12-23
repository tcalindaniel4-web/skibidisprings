--!strict
-- PlotService: gives every player with a title a plot in the Settlement, shows what stands on it and answers
-- Build Mode and the station windows. The rules are in Core.Build, Core.Farm, Core.Works, Core.Counting and
-- Core.Store; nothing the client sends is trusted beyond "this player asks for this".
-- Production and counting run on data.Base.Clock, which stands still while the owner is away (see Rules.Production).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage.Shared
local Registry = require(Shared.Items.Registry)
local Kits = require(Shared.Kits)
local KitModels = require(Shared.KitModels)
local Plot = require(Shared.Plot)
local Rules = require(Shared.Rules)
local Core = script.Parent.Parent.Core
local Build = require(Core.Build)
local Counting = require(Core.Counting)
local Farm = require(Core.Farm)
local Ops = require(Core.Ops)
local Store = require(Core.Store)
local Titles = require(Core.Titles)
local Wallet = require(Core.Wallet)
local Works = require(Core.Works)
local Remotes = require(script.Parent.Remotes)
local DataService = require(script.Parent.DataService)
local InventoryService = require(script.Parent.InventoryService)
local ShiftService = require(script.Parent.ShiftService)
local WorldBuilder = require(script.Parent.WorldBuilder)
local WorldItemService = require(script.Parent.WorldItemService)

local PlotService = {}

type Yard = {
	Part: BasePart,
	Frame: CFrame, -- centre of the plot on the ground, front = -z
	Folder: Folder,
	Shown: { [string]: any }, -- key = { Model, Look, Plant, PlantLook }
	Land: number,
	Owner: Player,
	Raided: boolean?,
}

local yards: { [Player]: Yard } = {}
local watching: { [Player]: string } = {} -- the station window a player has open
local tokens: { [Player]: { Count: number, At: number } } = {}
local REACH = 12
local rng = Random.new()
local function roll(): number
	return rng:NextNumber()
end

function PlotService.Of(player: Player): Yard?
	return yards[player]
end

function PlotService.All(): { [Player]: Yard }
	return yards
end

local function plots(): { BasePart }
	local map = WorldBuilder.GetMap("Settlement")
	local folder = map and map:FindFirstChild("Plots")
	local list = {}
	if folder then
		for _, plot in folder:GetChildren() do
			if plot:IsA("BasePart") then
				table.insert(list, plot)
			end
		end
	end
	table.sort(list, function(a, b)
		return (tonumber(string.match(a.Name, "%d+")) or 0) < (tonumber(string.match(b.Name, "%d+")) or 0)
	end)
	return list :: any
end

-- The front looks at the path in the middle of the Settlement, or where the attribute Front points (degrees).
local function frameOf(plot: BasePart): CFrame
	local top = plot.Position + Vector3.new(0, plot.Size.Y / 2, 0)
	local turn = plot:GetAttribute("Front")
	if typeof(turn) ~= "number" then
		local map = WorldBuilder.GetMap("Settlement")
		local centre = Vector3.zero
		local all = plots()
		for _, other in all do
			centre += other.Position / #all
		end
		turn = if map and plot.Position.Z < centre.Z then 180 else 0
	end
	return CFrame.new(top) * CFrame.Angles(0, math.rad(turn :: number), 0)
end

local function world(yard: Yard, entry: any): CFrame
	return yard.Frame * Plot.Offset(Kits.ByKey[entry.K], entry.X, entry.Y, entry.R)
end

local PROMPT = { farm = "Open Grow Station", aura = "Open Aura Factory", assembler = "Open Assembler", fusion = "Open Fusion Machine", cargobench = "Open Cargo Bench", counting = "Open Counting Station" }

local function addPrompt(yard: Yard, key: string, entry: any, model: Model)
	local kit = Kits.ByKey[entry.K]
	if kit.Kind == "fence" or kit.Kind == "gate" or (not kit.Station and not kit.Room) or kit.Station == "layouts" then
		return
	end
	local use = Instance.new("Part")
	use.Name = "Use"
	use.Size = Vector3.one
	use.Transparency = 1
	use.Anchored = true
	use.CanCollide = false
	use.CanQuery = false
	use.CFrame = (model.PrimaryPart :: BasePart).CFrame * CFrame.new(0, math.min(3, kit.H * 0.5), -kit.D * 2 + 0.6)
	use.Parent = model
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = PROMPT[kit.Station or ""] or "Open storage"
	prompt.ObjectText = Registry.ById[kit.Item].Name
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = use
	CollectionService:AddTag(prompt, "AimPrompt")
	prompt.Triggered:Connect(function(player: Player)
		PlotService.Open(player, yard, key)
	end)
end

-- The sign carries the name of its owner.
local function addSign(yard: Yard, entry: any, model: Model)
	local board = model:FindFirstChild("Board", true)
	if entry.K ~= "sign" or not board or not board:IsA("BasePart") then
		return
	end
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.TextScaled = true
	text.FontFace = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Heavy, Enum.FontStyle.Italic)
	text.TextColor3 = Color3.fromRGB(255, 79, 216)
	text.Text = yard.Owner.DisplayName
	text.Parent = gui
	gui.Parent = board
end

-- Gates swing open for their owner and close behind them.
local SWING = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local function swing(shown: any, open: boolean)
	if shown.Gate == open then
		return
	end
	shown.Gate = open
	shown.Leaves = shown.Leaves or {}
	local model: Model = shown.Model
	local frame = (model.PrimaryPart :: BasePart).CFrame
	local hinge = Kits.ByKey[shown.Kit].W * Rules.Plot.Cell / 2 - 1.5
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and (part.Name == "LeafL" or part.Name == "LeafR") then
			local shut = shown.Leaves[part] or part.CFrame
			shown.Leaves[part] = shut
			local side = if part.Name == "LeafL" then -1 else 1
			local axis = frame * CFrame.new(side * hinge, 0, 0)
			local goal = if open then axis * CFrame.Angles(0, side * math.rad(80), 0) * axis:ToObjectSpace(shut) else shut
			part.CanCollide = not open
			TweenService:Create(part, SWING, { CFrame = goal }):Play()
		end
	end
end

local function gates()
	for player, yard in yards do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		for _, shown in yard.Shown do
			if shown.Kit and Kits.ByKey[shown.Kit].Kind == "gate" and shown.Share == 1 then
				local near = root and root:IsA("BasePart") and (root.Position - shown.Model:GetPivot().Position).Magnitude < 16
				swing(shown, near == true)
			end
		end
	end
end

-- Rebuilds only what looks different from before.
local function show(player: Player, yard: Yard)
	local data = DataService.Get(player)
	if not data then
		return
	end
	local now = os.time()
	local base = Build.Base(data)
	for key, shown in yard.Shown do
		if not base.Placed[key] then
			shown.Model:Destroy()
			if shown.Plant then
				shown.Plant:Destroy()
			end
			yard.Shown[key] = nil
		end
	end
	for key, entry in base.Placed do
		local kit = Kits.ByKey[entry.K]
		if not kit then
			continue
		end
		local total = kit.Minutes * 60
		local left = math.max(0, entry.T - now)
		local share = if total > 0 and left > 0 then math.floor((1 - left / total) * 8) / 8 else 1
		local modules = {}
		for socket, id in entry.M or {} do
			table.insert(modules, socket .. id)
		end
		table.sort(modules)
		local look = table.concat({ entry.K, entry.X, entry.Y, entry.R, entry.C or 0, table.concat(modules, ",") }, "|")
		local shown = yard.Shown[key]
		if not shown or shown.Look ~= look then
			if shown then
				shown.Model:Destroy()
			end
			local model = KitModels.Make(entry.K, { Color = entry.C, Modules = entry.M })
			model:PivotTo(world(yard, entry) * CFrame.new(0, 0.1, 0))
			model:SetAttribute("Key", key)
			model.Name = Registry.ById[kit.Item].Name
			addPrompt(yard, key, entry, model)
			addSign(yard, entry, model)
			model.Parent = yard.Folder
			shown = { Model = model, Kit = entry.K, Look = look, Plant = shown and shown.Plant, PlantLook = shown and shown.PlantLook, Share = 1 }
			yard.Shown[key] = shown
		end
		if shown.Share ~= share then
			shown.Share = share
			KitModels.Progress(shown.Model, share, kit.H)
			shown.Model:SetAttribute("Building", if share < 1 then entry.T else nil)
		end
		-- the plant and its jars
		local plant = entry.P
		local plantLook = ""
		local grown, jars = -1, 0
		if plant then
			if plant.H > 0 then
				grown = math.clamp((base.Clock - plant.A) / math.max(plant.G, 1), 0, 1)
				grown = math.floor(grown * 6) / 6
			end
			for _, harvest in plant.V do
				jars += harvest.N
			end
			plantLook = plant.S .. grown .. "/" .. math.min(jars, 8) .. look
		end
		if shown.PlantLook ~= plantLook then
			if shown.Plant then
				shown.Plant:Destroy()
				shown.Plant = nil
			end
			if plant then
				local made = KitModels.Plant(plant.S, grown, jars)
				made:PivotTo(world(yard, entry) * CFrame.new(0, (KitModels.Bed :: any)[entry.K] or 2, 0) * made:GetPivot().Rotation)
				made.Parent = yard.Folder
				shown.Plant = made
			end
			shown.PlantLook = plantLook
		end
	end
end

local GROUND = { "8A7A52", "7D8A4E", "7D8A4E", "6F9450", "6F9450", "6F9450", "62A055", "62A055", "62A055", "55AD5B" }
local function showLand(yard: Yard)
	local old = yard.Folder:FindFirstChild("Land")
	if old then
		old:Destroy()
	end
	local first, last, depth = Plot.Area(yard.Land)
	local cell = Rules.Plot.Cell
	local wide, deep = (last - first + 1) * cell, depth * cell
	local land = Instance.new("Part")
	land.Name = "Land"
	land.Anchored = true
	land.CanQuery = false
	land.Size = Vector3.new(wide, 0.1, deep)
	land.Color = Color3.fromHex(GROUND[yard.Land])
	land.Material = Enum.Material.Grass
	land.CFrame = yard.Frame * CFrame.new(0, 0.05, -Rules.Plot.Cells * cell / 2 + deep / 2)
	land.Parent = yard.Folder
end

-- ------------------------------------------------------------------ states for the client

local function buildState(player: Player, yard: Yard, data: any): any
	local base = data.Base
	return {
		Plot = yard.Part,
		Frame = yard.Frame,
		Land = yard.Land,
		Rebirths = data.Rebirths,
		Placed = base.Placed,
		Stash = data.Stash,
		Loose = base.Loose or {},
		Materials = Build.Materials(data),
		Unlocked = data.Unlocked,
		Raided = yard.Raided,
	}
end

function PlotService.Push(player: Player, result: any?)
	local yard, data = yards[player], DataService.Get(player)
	if yard and data then
		local state = buildState(player, yard, data)
		state.Result = result
		Remotes.BuildState:FireClient(player, state)
	end
end

local function sprouts(data: any, held: string?): { any }
	local list = {}
	for _, item in Registry.Items do
		if item.Sprout then
			local count = (data.Stash[item.Id] or 0) + (if held == item.Id then 1 else 0)
			if count > 0 then
				table.insert(list, { Id = item.Id, Count = count, Held = held == item.Id })
			end
		end
	end
	return list
end

local function stationState(player: Player, yard: Yard, data: any, key: string): any?
	local base = data.Base
	local entry = base.Placed[key]
	local kit = entry and Kits.ByKey[entry.K]
	if not kit then
		return nil
	end
	local now = os.time()
	local held = WorldItemService.Held(player)
	local heldId = held and held.Item
	local state: any = {
		Key = key, Kit = kit.Key, Now = now, Clock = base.Clock, Land = yard.Land, Entry = entry,
		Upgrade = Build.UpgradeQuote(data, yard.Land, key, now),
		Materials = Build.Materials(data),
		Modules = {},
	}
	for _, item in Registry.Items do
		local module = Kits.ByItem[item.Id]
		local fits = (item.Socket and kit.Family == "counting") or (module and module.Kind == "module" and module.Host == kit.Family)
		if fits and (item.State == "live" or data.Stash[item.Id] or data.Inventory[item.Id]) then
			local socket = item.Socket or (module :: any).Family
			table.insert(state.Modules, {
				Id = item.Id, Socket = socket, Installed = entry.M ~= nil and entry.M[socket] == item.Id,
				Owned = (data.Stash[item.Id] or 0) + (data.Inventory[item.Id] or 0), Level = item.Level,
			})
		end
	end
	if kit.Station == "farm" then
		state.Kind = "farm"
		state.Rack = Farm.RackSize(entry)
		state.Room = Farm.ColdRoom(data, now)
		state.Sprouts = sprouts(data, heldId)
		state.Mix = (data.Inventory.SS555 or 0) + (data.Stash.SS555 or 0)
		state.Tracks = {}
		for name, row in Rules.Tracks :: any do
			local step = entry.Tr and entry.Tr[name] or 0
			state.Tracks[name] = {
				Step = step, Now = Farm.Effect(entry, name),
				Cost = if step < Rules.TrackSteps then Farm.StepCost(name, step + 1) else nil,
				Level = if step < Rules.TrackSteps then Farm.StepLevel(name, step + 1) else nil,
				Pack = if Rules.TrackPacks[step + 1] then row.Item else nil,
				Packs = (data.Inventory[row.Item] or 0) + (data.Stash[row.Item] or 0),
			}
		end
	elseif kit.Station == "counting" then
		state.Kind = "counting"
		state.Station = Counting.Station(data, yard.Land, key, now)
		state.Dirty = Wallet.Dirty(data)
	elseif kit.Station and Works.ByStation[kit.Station] then
		state.Kind = "works"
		state.Recipes = {}
		for _, recipe in Works.ByStation[kit.Station] do
			local have = {}
			for id in recipe.In do
				have[id] = Works.Have(data, id, heldId)
			end
			local quote = Works.Quote(data, yard.Land, key, recipe.Id, now, heldId)
			table.insert(state.Recipes, { Id = recipe.Id, In = recipe.In, Out = recipe.Out, Loot = recipe.Loot, Have = have, Level = recipe.Level, Ok = quote.Ok, Reason = quote.Reason, Seconds = math.floor(recipe.Minutes * 60 / (kit.Speed or 1)) })
		end
	elseif kit.Room then
		state.Kind = "storage"
		state.Stash = data.Stash
		state.Inventory = data.Inventory
		state.Loadout = data.Loadout
		state.Used = Store.Used(data)
		state.Room, state.Safe = Build.Room(data, now)
	else
		state.Kind = "info"
	end
	return state
end

function PlotService.Open(player: Player, yard: Yard, key: string)
	if yard.Owner ~= player then
		Remotes.Notify:FireClient(player, "This belongs to " .. yard.Owner.DisplayName .. ".", "info")
		return
	end
	local data = DataService.Get(player)
	local entry = data and data.Base.Placed[key]
	if not entry then
		return
	end
	local left = entry.T - os.time()
	if left > 0 then
		Remotes.Notify:FireClient(player, "Under construction: " .. math.ceil(left / 60) .. " min left.", "info")
		return
	end
	watching[player] = key
	Remotes.OpenStation:FireClient(player, stationState(player, yard, data, key))
end

local function refreshStation(player: Player, result: any?)
	local key, yard, data = watching[player], yards[player], DataService.Get(player)
	if key and yard and data then
		local state = stationState(player, yard, data, key)
		if state then
			state.Result = result
		end
		Remotes.StationState:FireClient(player, state)
	end
end

-- ------------------------------------------------------------------ requests

local function near(player: Player, yard: Yard, entry: any): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return false
	end
	local kit = Kits.ByKey[entry.K]
	local at = world(yard, entry):PointToObjectSpace(root.Position)
	return math.abs(at.X) <= kit.W * 2 + REACH and math.abs(at.Z) <= kit.D * 2 + REACH and math.abs(at.Y) < 40
end

local function onPlot(player: Player, yard: Yard): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return false
	end
	local at = yard.Frame:PointToObjectSpace(root.Position)
	return math.abs(at.X) < 90 and math.abs(at.Z) < 90
end

-- Nobody may be built in.
local function occupied(yard: Yard, kitKey: string, x: number, y: number, turn: number): boolean
	local kit = Kits.ByKey[kitKey]
	local frame = yard.Frame * Plot.Offset(kit, x, y, turn)
	for _, other in Players:GetPlayers() do
		local root = other.Character and other.Character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			local at = frame:PointToObjectSpace(root.Position)
			if math.abs(at.X) < kit.W * 2 + 1 and math.abs(at.Z) < kit.D * 2 + 1 and at.Y > -2 and at.Y < kit.H + 3 then
				return true
			end
		end
	end
	return false
end

-- Is this footprint free of people? Used when a whole plan is built.
function PlotService.Clear(yard: Yard, kitKey: string, x: number, y: number, turn: number): boolean
	return not occupied(yard, kitKey, x, y, turn)
end

local BUSY = { Ok = false, Why = "Person", Reason = "Somebody is standing there." }
type Handler = (Player, Yard, any, any, any, any, any, any, any) -> any

-- Build Mode. Every answer goes back with the whole state of the plot.
local build: { [string]: Handler } = {}
function build.place(_player, yard, data, kit, x, y, turn, op, color)
	if typeof(op) ~= "string" then
		return nil
	end
	local check = Build.CanPlace(data, yard.Land, kit, x, y, turn)
	if check.Ok and Kits.ByKey[kit].Kind ~= "prop" and not Ops.Seen(data, op, "place") and occupied(yard, kit, x, y, turn) then
		return BUSY
	end
	return Build.Place(data, yard.Land, kit, x, y, turn, os.time(), op, { Color = color })
end
function build.move(_player, yard, data, key, x, y, turn)
	local entry = typeof(key) == "string" and data.Base.Placed[key]
	if entry and Plot.Whole(x) and Plot.Whole(y) and Plot.Whole(turn) and occupied(yard, entry.K, x, y, turn) then
		return BUSY
	end
	return Build.Move(data, yard.Land, key, x, y, turn, os.time(), yard.Raided)
end
function build.store(_player, yard, data, key)
	return Build.Store(data, key, yard.Raided)
end
function build.color(_player, _yard, data, key, color)
	local entry = typeof(key) == "string" and data.Base.Placed[key]
	if not entry or not Plot.Whole(color) or color < 0 or color > #KitModels.Colors then
		return Plot.No("Missing")
	end
	entry.C = if color > 0 then color else nil
	return { Ok = true, Key = key }
end
function build.upgrade(_player, yard, data, key, cost, op)
	if typeof(op) ~= "string" then
		return nil
	end
	return Build.Upgrade(data, yard.Land, key, cost, os.time(), op, yard.Raided)
end
function build.quote(_player, yard, data, key)
	local quote = Build.UpgradeQuote(data, yard.Land, key, os.time())
	return { Ok = true, Quote = quote, Key = key }
end

-- Station windows: only next to the station.
local station: { [string]: Handler } = {}
function station.install(_player, yard, data, key, id)
	return Build.Install(data, yard.Land, key, id, os.time(), yard.Raided)
end
function station.upgrade(player, yard, data, key, cost, op)
	return build.upgrade(player, yard, data, key, cost, op, nil, nil, nil)
end
function station.plant(player, _yard, data, key, id)
	local check = Farm.CanPlant(data, key, id, os.time())
	if not check.Ok then
		return check
	end
	local held = WorldItemService.Held(player)
	if held and held.Item == id then
		if WorldItemService.HandIn(player) ~= id then
			return nil
		end
	elseif (data.Stash[id] or 0) > 0 then
		data.Stash[id] = if data.Stash[id] > 1 then data.Stash[id] - 1 else nil
	else
		return { Ok = false, Why = "Parts", Reason = "You have no such sprout here." }
	end
	return Farm.Plant(data, key, id, os.time(), data.Base.Clock)
end
function station.collect(_player, _yard, data, key)
	return Farm.Collect(data, key, os.time(), data.Base.Clock, roll)
end
function station.boost(_player, _yard, data, key)
	return Farm.Boost(data, key, data.Base.Clock)
end
function station.clear(_player, _yard, data, key)
	return Farm.Clear(data, key)
end
function station.track(_player, yard, data, key, track, cost, op)
	if typeof(op) ~= "string" then
		return nil
	end
	return Farm.Upgrade(data, yard.Land, key, track, cost, os.time(), op)
end
function station.work(player, yard, data, key, recipe, op)
	if typeof(op) ~= "string" then
		return nil
	end
	local held = WorldItemService.Held(player)
	local result = Works.Start(data, yard.Land, key, recipe, os.time(), data.Base.Clock, op, held and held.Item, roll)
	if result.Ok and result.UsedHeld then
		WorldItemService.HandIn(player)
	end
	return result
end
function station.take(_player, yard, data, key)
	local entry = data.Base.Placed[key]
	local result = Works.Collect(data, key)
	if result.Ok then
		local kit = Kits.ByKey[entry.K]
		for index, id in result.Crates do
			WorldItemService.PlaceCargo(id, world(yard, entry) * CFrame.new((index - 1) * 3 - 2, 2, -kit.D * 2 - 3), { Location = "Settlement", Source = "production" })
		end
	end
	return result
end
function station.count(_player, yard, data, key, amount, op)
	if typeof(op) ~= "string" then
		return nil
	end
	return Counting.Start(data, yard.Land, key, amount, os.time(), op)
end
function station.cash(_player, _yard, data, key, op)
	if typeof(op) ~= "string" then
		return nil
	end
	return Counting.Collect(data, key, op)
end
function station.deposit(_player, _yard, data, _key, id, count)
	return Store.Deposit(data, id, count, os.time())
end
function station.withdraw(_player, _yard, data, _key, id, count)
	return Store.Withdraw(data, id, count)
end

-- Ten requests a second with a small reserve.
local function allowed(player: Player): boolean
	local bucket = tokens[player] or { Count = 20, At = os.clock() }
	tokens[player] = bucket
	local now = os.clock()
	bucket.Count = math.min(20, bucket.Count + (now - bucket.At) * 10)
	bucket.At = now
	if bucket.Count < 1 then
		return false
	end
	bucket.Count -= 1
	return true
end

-- What a station gave, for the missions.
local function count(player: Player, action: string, result: any)
	if result.Again then
		return
	elseif action == "collect" then
		local jars = 0
		for id, number in result.Got do
			jars += if Registry.ById[id].Essence then number else 0
		end
		ShiftService.Note(player, "Jars", jars)
	elseif action == "take" then
		ShiftService.Note(player, "Made", 1)
	elseif action == "count" then
		ShiftService.Note(player, "Counted", result.Amount)
	end
end

local QUIET = { quote = true, color = true, deposit = true, withdraw = true }
local function finish(player: Player, yard: Yard, action: string, result: any)
	if not result then
		return
	end
	if result.Ok and not QUIET[action] then
		DataService.Refresh(player)
		InventoryService.Push(player)
	elseif result.Ok and (action == "deposit" or action == "withdraw") then
		InventoryService.Push(player)
	elseif result.Reason then
		Remotes.Notify:FireClient(player, result.Reason, "error")
	end
	if result.Ok then
		show(player, yard)
	end
end

local function request(handlers: { [string]: Handler }, player: Player, action: any, a: any, b: any, c: any, d: any, e: any, f: any)
	local yard, data = yards[player], DataService.Get(player)
	local handler = if typeof(action) == "string" then handlers[action] else nil
	if not yard or not data or not handler or not allowed(player) or player:GetAttribute("Location") ~= "Settlement" then
		return
	end
	if handlers == build then
		if not onPlot(player, yard) then
			Remotes.Notify:FireClient(player, "Go to your own plot to build.", "warning")
			return
		end
	else
		local entry = typeof(a) == "string" and data.Base.Placed[a]
		if not entry or not near(player, yard, entry) then
			return
		end
	end
	local ok, result = pcall(handler, player, yard, data, a, b, c, d, e, f)
	if not ok then
		warn("[PlotService]", action, result)
		return
	end
	finish(player, yard, action, result)
	if handlers ~= build and result and result.Ok then
		count(player, action, result)
	end
	if handlers == build then
		PlotService.Push(player, result)
	else
		refreshStation(player, result)
	end
end

-- ------------------------------------------------------------------ owners

local function assign(player: Player)
	local data = DataService.Get(player)
	if yards[player] or not data or data.SettlementLevel < 1 then
		return
	end
	for _, plot in plots() do
		if (plot:GetAttribute("OwnerUserId") or 0) == 0 then
			plot:SetAttribute("OwnerUserId", player.UserId)
			plot:SetAttribute("OwnerName", player.DisplayName)
			local folder = Instance.new("Folder")
			folder.Name = "Built_" .. plot.Name
			folder.Parent = plot.Parent and plot.Parent.Parent or workspace
			local base = Build.Base(data)
			base.Clock = base.Clock or 0
			local yard: Yard = { Part = plot, Frame = frameOf(plot), Folder = folder, Shown = {}, Land = math.max(Titles.Land(data, os.time()), 1), Owner = player }
			yards[player] = yard
			showLand(yard)
			show(player, yard)
			PlotService.Push(player)
			return
		end
	end
	warn("[PlotService] No free plot for", player.Name)
end

local function release(player: Player)
	local yard = yards[player]
	yards[player], watching[player], tokens[player] = nil, nil, nil
	if yard then
		yard.Part:SetAttribute("OwnerUserId", 0)
		yard.Part:SetAttribute("OwnerName", nil)
		yard.Folder:Destroy()
	end
end

-- The plot goes back to the server, for example when a cycle ends.
function PlotService.Release(player: Player)
	release(player)
end

-- Draws the plot again after something outside Build Mode changed it.
function PlotService.Refresh(player: Player)
	local yard = yards[player]
	if yard then
		show(player, yard)
		PlotService.Push(player)
	end
end

function PlotService.CanBuildNow(player: Player): boolean
	local yard = yards[player]
	return yard ~= nil and player:GetAttribute("Location") == "Settlement" and onPlot(player, yard) and not yard.Raided
end

-- Just inside the way in, looking at the plot.
function PlotService.Arrival(player: Player): CFrame?
	local yard = yards[player]
	return if yard then yard.Frame * CFrame.new(0, 4, -Rules.Plot.Cells * Rules.Plot.Cell / 2 + 4) * CFrame.Angles(0, math.pi, 0) else nil
end

-- Does time run for this player's production? The motel machine keeps counting in every mode but the Day Shift, too.
function PlotService.Running(player: Player): boolean
	return Rules.Production.RunInDay or not (player:GetAttribute("Location") == "City" and workspace:GetAttribute("CityMode") == "Day")
end

local function tick(player: Player, seconds: number, visuals: boolean)
	local data = DataService.Get(player)
	if not data or not PlotService.Running(player) then
		return
	end
	local yard = yards[player]
	local counted = Counting.Tick(data, seconds, true, yard ~= nil)
	if counted then
		Remotes.Notify:FireClient(player, "Counting finished. Collect your cash.", "money")
	end
	if yard then
		local base = data.Base
		base.Clock += seconds
		if visuals then
			local land = math.max(Titles.Land(data, os.time()), 1)
			if land ~= yard.Land then
				yard.Land = land
				showLand(yard)
				Remotes.Notify:FireClient(player, "Your land has grown.", "success")
				PlotService.Push(player)
			end
			Farm.Settle(data, os.time(), base.Clock, roll)
			Works.Settle(data, base.Clock)
			show(player, yard)
		end
	end
	if counted or visuals then
		refreshStation(player)
	end
end

function PlotService.Start()
	Remotes.BuildAction.OnServerEvent:Connect(function(player, action, ...)
		if action == "sync" then
			PlotService.Push(player)
		else
			request(build, player, action, ...)
		end
	end)
	Remotes.StationAction.OnServerEvent:Connect(function(player, action, ...)
		if action == "close" then
			watching[player] = nil
		else
			request(station, player, action, ...)
		end
	end)
	DataService.OnLoaded(function(player)
		assign(player)
		player:GetAttributeChangedSignal("SettlementLevel"):Connect(function()
			assign(player)
		end)
	end)
	Players.PlayerRemoving:Connect(release)
	task.spawn(function()
		while true do
			task.wait(0.25)
			gates()
		end
	end)
	task.spawn(function()
		local last, count = os.clock(), 0
		while true do
			task.wait(1)
			local now = os.clock()
			local seconds = now - last
			last = now
			count += 1
			for _, player in Players:GetPlayers() do
				local ok, err = pcall(tick, player, seconds, count % 4 == 0)
				if not ok then
					warn("[PlotService]", err)
				end
			end
		end
	end)
end

return PlotService
