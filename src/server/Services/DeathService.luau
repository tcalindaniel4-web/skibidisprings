--!strict
-- DeathService: turns a death into one outcome (Core.Deaths) and puts what was lost into a bag at that place.
-- The bag is an open container for everybody; loose Dirty Cash lies next to it as one stack.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Actions = require(Shared.Actions)
local Format = require(Shared.Format)
local Guns = require(Shared.Items.Guns)
local Registry = require(Shared.Items.Registry)
local Bag = require(Shared.Items.Bag)
local Deaths = require(script.Parent.Parent.Core.Deaths)
local Fence = require(script.Parent.Parent.Core.Fence)
local DataService = require(script.Parent.DataService)
local InventoryService = require(script.Parent.InventoryService)
local LootService = require(script.Parent.LootService) :: any
local Remotes = require(script.Parent.Remotes)
local ShiftService = require(script.Parent.ShiftService)

local DeathService = {}

local BAG_LIFE = 300
local CELLS = 30

local folder: Folder
local waiting: { [Player]: { At: Vector3, Place: string } } = {}

local function ground(at: Vector3): Vector3
	local params = RaycastParams.new()
	local ignore: { Instance } = { folder }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	local hit = workspace:Raycast(at + Vector3.yAxis, Vector3.new(0, -80, 0), params)
	return if hit then hit.Position else at - Vector3.new(0, 2.5, 0)
end

local function part(parent: Instance, name: string, size: Vector3, where: CFrame, color: string, material: Enum.Material?): Part
	local made = Instance.new("Part")
	made.Name, made.Size, made.CFrame, made.Color = name, size, where, Color3.fromHex(color)
	made.Material = material or Enum.Material.Fabric
	made.Anchored, made.CanCollide, made.CanTouch = true, false, false
	made.TopSurface, made.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	made.Parent = parent
	return made
end

-- ------------------------------------------------------------------ cash on the ground or on a counter

-- One stack, one owner of the money: whoever takes it first. owner is only shown to the camera prompt.
function DeathService.Cash(amount: number, where: CFrame, seconds: number, place: string, taken: ((Player) -> ())?): Model?
	if amount < 1 then
		return nil
	end
	local model = Instance.new("Model")
	model.Name = "DirtyCash"
	local stacks = math.clamp(math.ceil(math.log10(amount + 1)), 1, 7)
	local main: Part? = nil
	for index = 1, stacks do
		local layer, column = (index - 1) // 3, (index - 1) % 3
		local bundle = part(model, "Bundle", Vector3.new(0.62, 0.16, 0.3), where * CFrame.new((column - 1) * 0.68, 0.09 + layer * 0.17, (index % 2) * 0.04), "4F9A54", Enum.Material.SmoothPlastic)
		part(model, "Band", Vector3.new(0.14, 0.17, 0.31), bundle.CFrame, "E8D9A0", Enum.Material.SmoothPlastic)
		main = main or bundle
	end
	model.PrimaryPart = main
	model.Parent = folder
	local stack = Fence.Stack(HttpService:GenerateGUID(false), 0, amount, os.time())
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "CashPrompt"
	prompt.ActionText = "Take cash"
	prompt.ObjectText = Format.Money(amount) .. " Dirty Cash"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 5
	prompt.HoldDuration = 0.25
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("Reach", 5)
	prompt:SetAttribute("NeedsFree", true)
	prompt.Parent = main
	CollectionService:AddTag(prompt, "AimPrompt")
	local function take(player: Player)
		local data = DataService.Get(player)
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not data or not character or not humanoid or humanoid.Health <= 0 or humanoid.SeatPart or character:GetAttribute("HandsBusy")
			or player:GetAttribute("Location") ~= place or (Actions.Where(character) - where.Position).Magnitude > 8 then
			return
		end
		if Fence.Grab(stack, data).Ok then
			model:Destroy()
			DataService.Refresh(player)
			Remotes.Notify:FireClient(player, "+ " .. Format.Money(amount) .. " Dirty Cash", "money")
			ShiftService.Note(player, "Sold", amount)
			if taken then
				taken(player)
			end
		end
	end
	prompt.Triggered:Connect(take)
	model:SetAttribute("Amount", amount)
	DeathService.TakeCash[model] = take
	model.Destroying:Connect(function()
		DeathService.TakeCash[model] = nil
	end)
	task.delay(seconds, function()
		if model.Parent then
			stack.Gone = true
			model:Destroy()
		end
	end)
	return model
end
DeathService.TakeCash = {} :: { [Model]: (Player) -> () } -- what the E key does

-- ------------------------------------------------------------------ the bag

local serial = 0
local opened: { [Model]: any } = {}

-- What the E key does on a lost bag.
function DeathService.Open(player: Player, model: Model): boolean
	local box = opened[model]
	if box then
		LootService.Search(player, box)
	end
	return box ~= nil
end

local function build(at: Vector3, turn: number, name: string): (Model, Part)
	local model = Instance.new("Model")
	model.Name = "LostBag"
	local where = CFrame.new(at) * CFrame.Angles(0, turn, 0)
	local body = part(model, "Body", Vector3.new(2.4, 1.05, 1.15), where * CFrame.new(0, 0.53, 0), "2B2440")
	part(model, "Lid", Vector3.new(2.1, 0.16, 0.9), where * CFrame.new(0, 1.1, 0), "3A3058")
	part(model, "Zip", Vector3.new(1.9, 0.05, 0.08), where * CFrame.new(0, 1.2, 0), "C9C3DD", Enum.Material.Metal)
	part(model, "StrapA", Vector3.new(0.16, 1.1, 1.2), where * CFrame.new(-0.6, 0.54, 0), "EE69FF")
	part(model, "StrapB", Vector3.new(0.16, 1.1, 1.2), where * CFrame.new(0.6, 0.54, 0), "EE69FF")
	-- the container point: its underside faces up, so the bag is searched from above on every side
	local point = part(model, name, Vector3.new(0.4, 0.2, 0.4), where * CFrame.new(0, 1, 0) * CFrame.Angles(math.pi, 0, 0), "2B2440")
	point.Transparency = 1
	point.CanQuery = false
	model.PrimaryPart = body
	model.Parent = folder
	return model, point
end

-- Puts these entries into one or more bags at this place. Every entry lands in exactly one bag.
function DeathService.Drop(entries: { Deaths.Entry }, at: Vector3, place: string, title: string, owner: Player?): { any }
	local boxes = {}
	for index, page in Deaths.Pages(entries, CELLS) do
		serial += 1
		local spot = ground(at + Vector3.new((index - 1) * 2.7, 0, 0))
		local model, point = build(spot, serial * 1.1, "Lost Bag " .. serial)
		local box
		box = LootService.Register({
			Kind = "Vault", Anchor = point, Location = place, Title = title, Contents = page, Open = true, Ignore = { model }, Reach = 3,
			OnTake = function(player: Player, id: string, count: number, slot: number)
				local entry = page[slot]
				local data = DataService.Get(player)
				if not data then
					return
				end
				if entry.Wear and Registry.ById[id].Armor then
					-- a damaged vest stays damaged; an owned better copy is not touched
					if (data.Inventory[id] or 0) <= count then
						data.VestWear = data.VestWear or {}
						data.VestWear[id] = entry.Wear
						if Bag.Loadout(data).Armor == id then
							player:SetAttribute("Armor", entry.Wear)
						end
					end
					entry.Wear = nil
				end
				if entry.Rounds then
					local gun = Guns.Get(id)
					if gun then
						data.Loose = data.Loose or {}
						data.Loose[gun.Ammo] = (data.Loose[gun.Ammo] or 0) + entry.Rounds
					end
					entry.Rounds = nil
				end
			end,
			OnEmpty = function()
				model:Destroy()
			end,
		})
		table.insert(boxes, box)
		opened[model] = box
		model:SetAttribute("By", if owner then owner.UserId else 0)
		model.Destroying:Connect(function()
			opened[model] = nil
		end)
		task.delay(BAG_LIFE, function()
			if model.Parent then
				LootService.Remove(box)
				model:Destroy()
			end
		end)
	end
	return boxes
end

-- ------------------------------------------------------------------ one death

function DeathService.Settle(player: Player, at: Vector3, place: string, reason: string, op: string): any
	local data = DataService.Get(player)
	if not data then
		return nil
	end
	local result = Deaths.Die(data, { Mode = ShiftService.Mode(), Place = place, Reason = if data.Duty then "Duty" else reason }, workspace:GetServerTimeNow(), op)
	if result.Kind ~= "Safe" and not result.Again then
		DataService.Refresh(player)
		InventoryService.Push(player)
		DeathService.Drop(result.Drop, at, place, player.DisplayName .. "'s Bag", player)
		local pile = DeathService.Cash(result.Cash, CFrame.new(ground(at + Vector3.new(0, 0, 2))), BAG_LIFE, place)
		if pile then
			pile:SetAttribute("By", player.UserId)
		end
		ShiftService.Note(player, "Downs", 1)
		if result.Kind == "Choose" then
			waiting[player] = { At = at, Place = place }
			local open = data.Undecided
			task.delay(math.max(0, result.Until - workspace:GetServerTimeNow()) + 0.5, function()
				if DataService.Get(player) == data and data.Undecided == open then
					DeathService.Answer(player, false)
				end
			end)
		end
		DataService.Save(player)
		local lost = 0
		for _, entry in result.Drop do
			lost += entry.Count
		end
		Remotes.CityState:FireClient(player, "death", {
			Kind = result.Kind, Left = result.Left, Lost = lost, Cash = result.Cash, Ticket = result.Ticket, Tickets = result.Tickets,
			Waiting = result.Waiting, Until = result.Until,
		})
	end
	return result
end

-- Bags and cash of a player leave the world. Used when a cycle ends, so nothing of the old cycle comes back.
function DeathService.Forget(player: Player): number
	local count = 0
	for _, model in folder:GetChildren() do
		if model:GetAttribute("By") == player.UserId then
			model:Destroy()
			count += 1
		end
	end
	return count
end

function DeathService.Answer(player: Player, use: boolean)
	local data = DataService.Get(player)
	local spot = waiting[player]
	if not data or not data.Undecided then
		return
	end
	waiting[player] = nil
	local answer = Deaths.Decide(data, use, workspace:GetServerTimeNow())
	if spot then
		DeathService.Drop(answer.Drop, spot.At + Vector3.new(-2.7, 0, 0), spot.Place, player.DisplayName .. "'s Bag", player)
	end
	InventoryService.Push(player)
	DataService.Save(player)
	Remotes.CityState:FireClient(player, "death", { Kind = "Answered", Saved = answer.Saved })
end

local function watch(player: Player)
	local function character(model: Model)
		local humanoid = model:WaitForChild("Humanoid", 10) :: Humanoid?
		if not humanoid then
			return
		end
		local op = "death:" .. HttpService:GenerateGUID(false)
		humanoid.Died:Once(function()
			local reason = model:GetAttribute("DeathReason")
			DeathService.Settle(player, model:GetPivot().Position, (player:GetAttribute("Location") :: string?) or "Motel", if typeof(reason) == "string" then reason else "Combat", op)
		end)
	end
	player.CharacterAdded:Connect(character)
	if player.Character then
		task.spawn(character, player.Character)
	end
end

function DeathService.Start()
	folder = Instance.new("Folder")
	folder.Name = "LostBags"
	folder.Parent = workspace
	DataService.OnLoaded(function(_player: Player, profile)
		local data = profile.Data
		if data.AutoProtect == nil then
			data.AutoProtect = true
		end
		-- a question that was open when the player left or the server stopped: answered with the ticket
		if data.Undecided then
			local open = data.Undecided
			open.Until = math.huge
			if not Deaths.Decide(data, true, 0).Saved then
				data.Undecided = open
				Deaths.Recover(data)
			end
		end
	end)
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		waiting[player] = nil
	end)
end

return DeathService
