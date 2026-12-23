--!strict
-- DeskService: people and places a player deals with in the city. The map marks them with tags:
--   FenceStop (attribute Site)       buys goods from the bag, only at night
--   CargoReceiver (attribute Site)   buys one crate at a time out of the hands, only at night
--   BankDesk, Atm                    the account; it is opened at the desk during the Day Shift
--   JobBoard                         the jobs of the Day Shift
--   the From and To tags of Rules.Jobs.List (attribute Title): where parcels wait and where they go
-- A model with the tag NightVendor is only in the city at night.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Format = require(Shared.Format)
local Registry = require(Shared.Items.Registry)
local Rules = require(Shared.Rules)
local Core = script.Parent.Parent.Core
local Counting = require(Core.Counting)
local Fence = require(Core.Fence)
local Jobs = require(Core.Jobs)
local Wallet = require(Core.Wallet)
local DataService = require(script.Parent.DataService)
local DeathService = require(script.Parent.DeathService)
local InventoryService = require(script.Parent.InventoryService)
local Remotes = require(script.Parent.Remotes)
local ShiftService = require(script.Parent.ShiftService)
local WorldItemService = require(script.Parent.WorldItemService)

local DeskService = {}

local REACH = 11
local open: { [Player]: { Kind: string, Part: BasePart } } = {}
local running: { [Player]: any } = {} -- Contract, Parcel, From, Speed, Bumped
local random = Random.new()

local function say(player: Player, text: string, kind: string?)
	Remotes.Notify:FireClient(player, text, kind or "error")
end

local function near(player: Player, part: BasePart, reach: number): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local place = if CollectionService:HasTag(part, "MotelCounter") then "Motel" else "City"
	return character ~= nil and humanoid ~= nil and humanoid.Health > 0 and not humanoid.SeatPart
		and player:GetAttribute("Location") == place and (character:GetPivot().Position - part.Position).Magnitude <= reach
end

local function addPrompt(part: BasePart, name: string, action: string, object: string, click: (Player) -> ()): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = name
	prompt.ActionText = action
	prompt.ObjectText = object
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 8
	prompt.HoldDuration = 0.2
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("Reach", 8)
	prompt:SetAttribute("Whole", true)
	prompt.Parent = part
	CollectionService:AddTag(prompt, "AimPrompt")
	prompt.Triggered:Connect(click)
	return prompt
end

-- ------------------------------------------------------------------ windows

local function criminal(player: Player): number
	return (player:GetAttribute("CriminalLevel") :: number?) or 0
end

local function sellState(player: Player, data: any, site: string): any
	local goods = {}
	for id in data.Inventory do
		local item = Registry.ById[id]
		local free = Fence.Free(data, id)
		if item and item.Place == "Bag" and free > 0 and not Fence.Refuses(item) then
			goods[id] = { Count = free, Each = Fence.Price(item, site, criminal(player), data.Rebirths or 0) }
		end
	end
	local rules = Rules.Sales
	return {
		Kind = "Sell", Site = site, Name = rules.Sites[site].Name, Goods = goods, Quote = data.Quote,
		Base = rules.Valuable, Bonus = rules.Sites[site].Bonus, Criminal = rules.Criminal[math.clamp(criminal(player), 0, 5)], Rebirth = rules.Rebirth * (data.Rebirths or 0),
		Dirty = Wallet.Dirty(data),
	}
end

local function bankState(data: any, atm: boolean): any
	return { Kind = "Bank", Atm = atm, Bank = data.Bank, Money = data.Money, Log = data.BankLog or {}, Mode = ShiftService.Mode() }
end

-- The machine at the motel: small batches and a high fee, for everybody without a Counting Station of their own.
local function countState(data: any): any
	return { Kind = "Count", Station = Counting.Station(data, data.SettlementLevel, "Motel", os.time()), Dirty = Wallet.Dirty(data), Batches = data.Counting or {} }
end

local function jobsState(player: Player, data: any): any
	local record = Jobs.Record(data)
	local list = {}
	for index, job in Rules.Jobs.List do
		list[index] = { Id = job.Id, Ready = #CollectionService:GetTagged(job.From) > 0 and #CollectionService:GetTagged(job.To) > 0, Done = record.Done[job.Id] or 0 }
	end
	return { Kind = "Jobs", Level = Jobs.Level(data), XP = record.XP, List = list, Active = running[player] ~= nil and running[player].Contract.Job or nil }
end

local function show(player: Player)
	local desk, data = open[player], DataService.Get(player)
	if not desk or not data then
		return
	end
	if desk.Kind == "Sell" then
		Remotes.OpenDesk:FireClient(player, sellState(player, data, desk.Part:GetAttribute("Site") :: string))
	elseif desk.Kind == "Bank" or desk.Kind == "Atm" then
		Remotes.OpenDesk:FireClient(player, bankState(data, desk.Kind == "Atm"))
	elseif desk.Kind == "Jobs" then
		Remotes.OpenDesk:FireClient(player, jobsState(player, data))
	elseif desk.Kind == "Count" then
		Remotes.OpenDesk:FireClient(player, countState(data))
	end
end

function DeskService.Open(player: Player, kind: string, part: BasePart)
	if not near(player, part, REACH) or not DataService.Get(player) then
		return
	elseif kind == "Sell" and not ShiftService.Allows("StolenSales") then
		say(player, "Nobody is here during the Day Shift.", "info")
		return
	elseif kind == "Jobs" and not ShiftService.Allows("Jobs") then
		say(player, "Day jobs start again with the next Day Shift.", "info")
		return
	end
	open[player] = { Kind = kind, Part = part }
	show(player)
end

-- ------------------------------------------------------------------ jobs

local function tell(player: Player)
	local run = running[player]
	if not run then
		Remotes.CityState:FireClient(player, "job", nil)
		return
	end
	local contract = run.Contract
	local stop = contract.Stops[contract.At]
	local target: BasePart = if contract.Loaded then run.Places[stop.Key] else run.From
	Remotes.CityState:FireClient(player, "job", {
		Name = contract.Name, At = contract.At, Total = #contract.Stops, Loaded = contract.Loaded, Pay = math.floor(stop.Pay * (1 - contract.Damage)), Damage = contract.Damage,
		Target = target.Position, Title = (target:GetAttribute("Title") :: string?) or (if contract.Loaded then "Delivery" else "Pick-up"), Paid = contract.Paid,
	})
end

local function finish(player: Player)
	local run = running[player]
	running[player] = nil
	if run and run.Parcel then
		WorldItemService.Remove(run.Parcel)
	end
	if run and player.Parent == Players then
		tell(player)
	end
end

local function parcel(player: Player)
	local run = running[player]
	local part = run.From :: BasePart
	local slot = CFrame.new(((player.UserId % 5) - 2) * 1.8, part.Size.Y / 2 + 0.9, 0)
	local thing = WorldItemService.PlaceCargo(run.Contract.Cargo, part.CFrame * slot, {
		Owner = player.UserId, Location = "City", Source = "contract",
		OnTaken = function()
			if running[player] == run and not run.Contract.Loaded then
				Jobs.Load(run.Contract, workspace:GetServerTimeNow())
				tell(player)
			end
		end,
	})
	run.Parcel = thing.Id
end

function DeskService.TakeJob(player: Player, id: any, from: BasePart): boolean
	local data = DataService.Get(player)
	if not data then
		return false
	elseif running[player] then
		say(player, "Finish or cancel your contract first.")
		return false
	end
	local job = if typeof(id) == "string" then Jobs.ById[id] else nil
	if not job then
		return false
	end
	local start: BasePart?, best = nil, math.huge
	for _, part in CollectionService:GetTagged(job.From) do
		if part:IsA("BasePart") and part:IsDescendantOf(workspace) and (part.Position - from.Position).Magnitude < best then
			start, best = part, (part.Position - from.Position).Magnitude
		end
	end
	if not start then
		say(player, "This job has no pick-up here yet.")
		return false
	end
	local points, places = {}, {}
	for _, part in CollectionService:GetTagged(job.To) do
		if part:IsA("BasePart") and part:IsDescendantOf(workspace) then
			local key = part:GetFullName() .. tostring(part.Position)
			places[key] = part
			table.insert(points, { Key = key, Position = part.Position })
		end
	end
	local result = Jobs.Take(data, id, ShiftService.Mode(), start.Position, points, workspace:GetServerTimeNow(), function()
		return random:NextNumber()
	end)
	if not result.Ok then
		say(player, result.Reason)
		return false
	end
	running[player] = { Contract = result.Contract, Places = places, From = start, Speed = 0, Bumped = 0 }
	parcel(player)
	tell(player)
	return true
end

function DeskService.Deliver(player: Player, part: BasePart)
	local run, data = running[player], DataService.Get(player)
	local held = WorldItemService.Held(player)
	if not run or not data then
		return
	elseif not near(player, part, REACH) then
		return
	elseif not held or held.Id ~= run.Parcel then
		say(player, "Bring your parcel here.", "info")
		return
	end
	local key: string? = nil
	for name, place in run.Places do
		if place == part then
			key = name
		end
	end
	local result = Jobs.Deliver(data, run.Contract, key, workspace:GetServerTimeNow())
	if not result.Ok then
		say(player, result.Reason, "info")
		return
	end
	WorldItemService.HandIn(player)
	run.Parcel = nil
	DataService.Refresh(player)
	ShiftService.Note(player, "Earned", result.Pay)
	say(player, "Delivered  ·  + " .. Format.Money(result.Pay), "money")
	if result.LevelUp then
		say(player, "Job level " .. result.Level .. " reached.", "success")
	end
	if result.Done then
		ShiftService.Note(player, "Jobs", 1)
		say(player, run.Contract.Name .. " finished: " .. Format.Money(result.Total), "success")
		DataService.Save(player)
		finish(player)
	else
		parcel(player)
		tell(player)
	end
end

function DeskService.Contract(player: Player): any
	return running[player]
end

function DeskService.CancelJob(player: Player)
	if running[player] then
		finish(player)
		say(player, "Contract cancelled.", "info")
	end
end

-- Hard bumps with a fragile parcel, and parcels that got lost.
local function watchParcels()
	for player, run in running do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and run.Contract.Loaded and Jobs.ById[run.Contract.Job].Fragile then
			local speed = root.AssemblyLinearVelocity.Magnitude
			if run.Speed - speed > 45 and os.clock() - run.Bumped > 1 then
				run.Bumped = os.clock()
				Jobs.Bump(run.Contract)
				tell(player)
			end
			run.Speed = speed
		end
		if run.Parcel and WorldItemService.Where(run.Parcel) == "Gone" then
			run.Parcel = nil
			Jobs.Lose(run.Contract)
			parcel(player)
			tell(player)
		end
	end
end

-- ------------------------------------------------------------------ heavy cargo

function DeskService.SellCargo(player: Player, part: BasePart)
	local data = DataService.Get(player)
	local held = WorldItemService.Held(player)
	if not data or not near(player, part, REACH) then
		return
	elseif not ShiftService.Allows("StolenSales") then
		say(player, "The receivers only work at night.", "info")
		return
	elseif not held then
		say(player, "Carry a crate, a bank bag or a safe here.", "info")
		return
	end
	local item = Registry.ById[held.Item]
	if item.Cargo ~= "Stolen" then
		say(player, "Nobody here buys this.", "info")
		return
	end
	local site = part:GetAttribute("Site") :: string
	local price = Fence.Cargo(item, site, criminal(player), data.Rebirths or 0)
	if not WorldItemService.HandIn(player) then
		return
	end
	DeathService.Cash(price, part.CFrame * CFrame.new(0, part.Size.Y / 2 + 0.02, 0), Rules.Sales.CounterSeconds, "City")
	say(player, item.Name .. " sold for " .. Format.Money(price) .. ". Take the cash before somebody else does.", "success")
end

-- ------------------------------------------------------------------ requests

local last: { [Player]: number } = {}

function DeskService.Act(player: Player, action: any, a: any, b: any)
	local desk, data = open[player], DataService.Get(player)
	if not desk or not data or typeof(action) ~= "string" or os.clock() - (last[player] or 0) < 0.15 then
		return
	end
	last[player] = os.clock()
	if action == "close" then
		open[player] = nil
		return
	elseif not near(player, desk.Part, REACH + 2) then
		open[player] = nil
		Remotes.OpenDesk:FireClient(player, nil)
		return
	end
	local result: any = nil
	if desk.Kind == "Sell" then
		local site = desk.Part:GetAttribute("Site") :: string
		if action == "quote" then
			result = Fence.Quote(data, a, site, ShiftService.Mode(), criminal(player), os.time(), HttpService:GenerateGUID(false))
		elseif action == "sell" then
			local before = data.Quote
			result = Fence.Sell(data, a, site, ShiftService.Mode(), os.time(), b)
			if result.Ok and before and data.Quote == nil then
				InventoryService.Push(player)
				local pile = DeathService.Cash(result.Amount, desk.Part.CFrame * CFrame.new(0, desk.Part.Size.Y / 2 + 0.02, 0), Rules.Sales.CounterSeconds, "City")
				if pile then
					pile:SetAttribute("By", player.UserId)
				end
				DataService.Save(player)
				say(player, "Sold for " .. Format.Money(result.Amount) .. ". The cash is on the counter.", "success")
			end
		end
	elseif desk.Kind == "Bank" or desk.Kind == "Atm" then
		if action == "open" and desk.Kind == "Bank" then
			result = Wallet.Open(data, ShiftService.Mode())
		elseif action == "deposit" then
			result = Wallet.Deposit(data, a, os.time(), b)
			if result.Ok and not result.Again then
				ShiftService.Note(player, "Deposited", 1)
			end
		elseif action == "withdraw" then
			result = Wallet.Withdraw(data, a, os.time(), b)
		end
		if result and result.Ok then
			DataService.Refresh(player)
			DataService.Save(player)
		end
	elseif desk.Kind == "Count" then
		if action == "count" and typeof(b) == "string" then
			result = Counting.Start(data, data.SettlementLevel, "Motel", a, os.time(), b)
			if result.Ok and not result.Again then
				ShiftService.Note(player, "Counted", result.Amount)
			end
		elseif action == "collect" and typeof(a) == "string" then
			result = Counting.Collect(data, "Motel", a)
		end
		if result and result.Ok then
			DataService.Refresh(player)
			InventoryService.Push(player)
			DataService.Save(player)
		end
	elseif desk.Kind == "Jobs" then
		if action == "job" then
			if DeskService.TakeJob(player, a, desk.Part) then
				Remotes.OpenDesk:FireClient(player, nil)
				open[player] = nil
				return
			end
		elseif action == "cancel" then
			DeskService.CancelJob(player)
		end
	end
	if result and not result.Ok then
		say(player, result.Reason or "That did not work.")
	end
	show(player)
end

-- ------------------------------------------------------------------ start

local SETUP: { [string]: (BasePart) -> () } = {
	FenceStop = function(part)
		if Rules.Sales.Sites[part:GetAttribute("Site") :: any] then
			addPrompt(part, "SellPrompt", "Sell goods", Rules.Sales.Sites[part:GetAttribute("Site") :: any].Name, function(player)
				DeskService.Open(player, "Sell", part)
			end)
		end
	end,
	CargoReceiver = function(part)
		if Rules.Sales.Sites[part:GetAttribute("Site") :: any] then
			addPrompt(part, "CargoPrompt", "Hand over cargo", "Cargo Receiver", function(player)
				DeskService.SellCargo(player, part)
			end)
		end
	end,
	BankDesk = function(part)
		addPrompt(part, "BankPrompt", "Talk to the clerk", "Skibidi Springs Bank", function(player)
			DeskService.Open(player, "Bank", part)
		end)
	end,
	Atm = function(part)
		addPrompt(part, "AtmPrompt", "Use the ATM", "Skibidi Springs Bank", function(player)
			DeskService.Open(player, "Atm", part)
		end)
	end,
	MotelCounter = function(part)
		addPrompt(part, "CountPrompt", "Count Dirty Cash", "Counting Station", function(player)
			DeskService.Open(player, "Count", part)
		end)
	end,
	JobBoard = function(part)
		addPrompt(part, "JobPrompt", "Look at the jobs", "Job Board", function(player)
			DeskService.Open(player, "Jobs", part)
		end)
	end,
}

local vendors: { [Instance]: Instance } = {}
local function vendorsFor(mode: string?)
	for _, model in CollectionService:GetTagged("NightVendor") do
		if model.Parent then
			vendors[model] = model.Parent
		end
	end
	for model, home in vendors do
		model.Parent = if mode == "Day" then nil else home
	end
end

function DeskService.Start()
	local done: { [Instance]: boolean } = {}
	for tag, setup in SETUP do
		local function add(part: Instance)
			if part:IsA("BasePart") and not done[part] then
				done[part] = true
				setup(part)
			end
		end
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(part)
			task.defer(add, part)
		end)
		for _, part in CollectionService:GetTagged(tag) do
			add(part)
		end
	end
	local stops: { [string]: boolean } = {}
	for _, job in Rules.Jobs.List do
		if not stops[job.To] then
			stops[job.To] = true
			local function add(part: Instance)
				if part:IsA("BasePart") and not done[part] then
					done[part] = true
					addPrompt(part, "DeliverPrompt", "Deliver", (part:GetAttribute("Title") :: string?) or "Delivery", function(player)
						DeskService.Deliver(player, part)
					end)
				end
			end
			CollectionService:GetInstanceAddedSignal(job.To):Connect(function(part)
				task.defer(add, part)
			end)
			for _, part in CollectionService:GetTagged(job.To) do
				add(part)
			end
		end
	end
	workspace:GetAttributeChangedSignal("CityMode"):Connect(function()
		vendorsFor(workspace:GetAttribute("CityMode") :: string?)
	end)
	Remotes.DeskAction.OnServerEvent:Connect(DeskService.Act)
	table.insert(ShiftService.Left, function(player: Player)
		open[player] = nil
		finish(player)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		open[player], last[player] = nil, nil
	end)
	task.spawn(function()
		while true do
			task.wait(0.1)
			watchParcels()
		end
	end)
	-- small requests of the city cards
	local AlarmService = require(script.Parent.AlarmService)
	local calls: { [Player]: number } = {}
	Remotes.CityAction.OnServerEvent:Connect(function(player: Player, action: any, value: any)
		if os.clock() - (calls[player] or 0) < 0.05 then
			return
		end
		calls[player] = os.clock()
		if action == "press" then
			AlarmService.Press(player, value)
		elseif action == "leave" then
			AlarmService.Stop(player)
		elseif action == "ticket" and typeof(value) == "boolean" then
			DeathService.Answer(player, value)
		elseif action == "autoprotect" and typeof(value) == "boolean" then
			local data = DataService.Get(player)
			if data then
				data.AutoProtect = value
				InventoryService.Push(player)
			end
		elseif action == "canceljob" then
			DeskService.CancelJob(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		calls[player] = nil
	end)
end

return DeskService
