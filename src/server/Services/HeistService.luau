--!strict
-- HeistService: runs Core.Heist in the city. A place is found by its tags; without them nothing starts.
--   HeistConsole [Heist]                the place where a heist starts; at some places also its puzzle
--   HeistPanel [Heist, Panel = A or B]  the colour panels of the bank, the puzzle screen of the other places
--   HeistClue [Heist, Index]            a note with one digit of the guest code (hotel)
--   HeistVault [Heist, Angle?]          the vault door, a part or a model; it turns around its pivot. A door of the
--                                       Blender map has the attribute swing instead: radians around its own Z axis
--   HeistBox [Heist, Title, Theme]      a compartment with loot; every box is filled once per heist
--   HeistCash [Heist, Id, Amount]       a stack of Dirty Cash; the first hand gets it
--   HeistCargo [Heist, Id, Item]        a spot on the floor for sealed cargo that is carried out by hand

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage.Shared
local Actions = require(Shared.Actions)
local Format = require(Shared.Format)
local LootTables = require(Shared.Items.LootTables) :: any
local Registry = require(Shared.Items.Registry)
local Rules = require(Shared.Rules)
local Core = script.Parent.Parent.Core
local Heist = require(Core.Heist)
local Police = require(Core.Police)
local Puzzles = require(Core.Puzzles)
local Wallet = require(Core.Wallet)
local AlarmService = require(script.Parent.AlarmService)
local DataService = require(script.Parent.DataService)
local DownService = require(script.Parent.DownService)
local InventoryService = require(script.Parent.InventoryService)
local LootService = require(script.Parent.LootService) :: any
local PoliceService = require(script.Parent.PoliceService)
local Remotes = require(script.Parent.Remotes)
local ShiftService = require(script.Parent.ShiftService)
local SquadService = require(script.Parent.SquadService)
local WorldItemService = require(script.Parent.WorldItemService)

local HeistService = {}

local REACH = 9
local rng = Random.new()
local function luck(): number
	return rng:NextNumber()
end

local heists: { [string]: any } = {}
local looking: { [Player]: { Kind: string, Part: BasePart, Panel: string? } } = {}
local shut: { [string]: { [PVInstance]: CFrame } } = {}
local boxes: { [string]: { any } } = {}
local cargo: { [string]: { string } } = {} -- ids of the sealed cargo of the running heist
local moving: { [PVInstance]: Tween } = {}
local closing: { [string]: number } = {} -- the vault waits for the last people inside
HeistService.Changed = {} :: { (string) -> () } -- a heist began a new state
for kind in Rules.Heists do
	heists[kind] = Heist.New(kind)
	shut[kind], boxes[kind], cargo[kind] = {}, {}, {}
end
HeistService.State = heists

local function now(): number
	return workspace:GetServerTimeNow()
end

local function tagged(tag: string, kind: string): { BasePart }
	local list = {}
	for _, part in CollectionService:GetTagged(tag) do
		if part:IsA("BasePart") and part:GetAttribute("Heist") == kind and part:IsDescendantOf(workspace) then
			table.insert(list, part)
		end
	end
	return list
end

local function alive(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then root else nil
end

local function near(player: Player, part: BasePart, reach: number): boolean
	local root = alive(player)
	if not root then
		return false
	end
	local middle = Actions.Middle((root.Parent :: Instance):FindFirstChildOfClass("Humanoid"), root)
	return (middle - part.CFrame:PointToWorldSpace(
		part.CFrame:PointToObjectSpace(middle):Max(-part.Size / 2):Min(part.Size / 2)
	)).Magnitude <= reach
end

-- What the terminal in front of a player shows ------------------------------------------------------

local function show(player: Player, note: string?)
	local spot = looking[player]
	if not spot then
		return
	end
	local heist = heists[spot.Kind]
	local rules = Rules.Heists[spot.Kind]
	local state: any = {
		Kind = spot.Kind, Name = rules.Name, Intro = rules.Intro, Go = rules.Go, Notes = rules.Notes, Where = Heist.Where(heist), State = heist.State, Panel = spot.Panel, Note = note, Errors = heist.Errors, Alerted = heist.Alerted, Until = heist.Until,
		Needs = Registry.ById[Rules.Heists[spot.Kind].Needs].Name, Crew = heist.Crew[player.UserId] == true,
	}
	if heist.State == "Symbols" and not spot.Panel then
		state.Round, state.Rounds, state.Tiles, state.Target = heist.Round, Rules.Heists[spot.Kind].Symbols, heist.Tiles, heist.Target
	elseif heist.State == "Colours" and spot.Panel then
		state.View = Heist.View(heist, spot.Panel)
	elseif heist.Puzzle and state.Crew and Heist.Where(heist) == (if spot.Panel then "Panel" else "Console") then
		state.Puzzle = Puzzles.View(heist.Puzzle)
	end
	Remotes.HeistState:FireClient(player, state)
end

-- The card of the crew: which step, what to do, how much time, and where.
local function progress(kind: string)
	local heist, rules = heists[kind], Rules.Heists[kind]
	local stages = #rules.Stages
	local step, words, spots = 0, "", nil :: { BasePart }?
	local prize = tagged("HeistCash", kind)
	prize = if #prize > 0 then prize else tagged("HeistCargo", kind)
	if Heist.Working(heist) then
		step = heist.Stage
		words = if heist.State == "Symbols" then "Find the symbols on the terminal." else rules.Go
		spots = tagged(if Heist.Where(heist) == "Console" then "HeistConsole" else "HeistPanel", kind)
		if heist.State == "Code" then
			local found = 0
			for _, digit in heist.Puzzle.Found do
				found += if digit then 1 else 0
			end
			words = if found < 4 then "Notes found: " .. found .. " of 4. " .. rules.Go else "Enter the code at the grand safe."
		end
	elseif heist.State == "Wheel" then
		step, words, spots = stages + 1, "The way in is opening. Stay close.", prize
	elseif heist.State == "Open" then
		step, words, spots = stages + 2, "Take what you can, then leave by any exit.", prize
	end
	for user in heist.Crew do
		local member = Players:GetPlayerByUserId(user)
		local root = member and alive(member)
		if member then
			local target, best = nil, math.huge
			for _, part in spots or {} do
				local away = if root then (part.Position - root.Position).Magnitude else 0
				if away < best then
					target, best = part.Position, away
				end
			end
			Remotes.CityState:FireClient(member, "heist", if step > 0 then { Name = rules.Name, Step = step, Total = stages + 2, Text = words, Until = heist.Until, Alerted = heist.Alerted, Target = target } else nil)
		end
	end
end

local function showAll(kind: string)
	for player, spot in looking do
		if spot.Kind == kind then
			show(player)
		end
	end
end

local function close(player: Player)
	if looking[player] then
		looking[player] = nil
		Remotes.HeistState:FireClient(player, nil)
	end
end

local function crewSay(kind: string, text: string, style: string)
	for user in heists[kind].Crew do
		local member = Players:GetPlayerByUserId(user)
		if member then
			Remotes.Notify:FireClient(member, text, style)
		end
	end
end

local function alert(kind: string)
	local consoles = tagged("HeistConsole", kind)
	local crew = {}
	for user in heists[kind].Crew do
		local member = Players:GetPlayerByUserId(user)
		if member then
			AlarmService.Raise(member, "heist")
			table.insert(crew, member)
		end
	end
	crewSay(kind, Rules.Heists[kind].Name .. " called the SSPD. Keep going!", "warning")
	for _, listener in AlarmService.Dispatched do
		task.spawn(listener, Rules.Heists[kind].Name, if consoles[1] then consoles[1].Position else Vector3.zero, crew)
	end
end

-- The vault -------------------------------------------------------------------------------------------

local function door(kind: string, open: boolean)
	for _, part in CollectionService:GetTagged("HeistVault") do
		if not part:IsA("PVInstance") or part:GetAttribute("Heist") ~= kind or not part:IsDescendantOf(workspace) then
			continue
		end
		local home = shut[kind][part] or part:GetPivot()
		shut[kind][part] = home
		local swing = part:GetAttribute("swing") :: number?
		local turn = if swing then CFrame.Angles(0, 0, swing) else CFrame.Angles(0, math.rad((part:GetAttribute("Angle") :: number?) or 105), 0)
		local goal = if open then home * turn else home
		for _, each in if part:IsA("BasePart") then { part } else part:GetDescendants() do
			if each:IsA("BasePart") then
				if each:GetAttribute("Solid") == nil then
					each:SetAttribute("Solid", each.CanCollide)
				end
				each.CanCollide = not open and each:GetAttribute("Solid") == true
			end
		end
		-- PivotTo cannot be tweened, so a value drives it
		local drive = Instance.new("CFrameValue")
		drive.Value = part:GetPivot()
		drive.Changed:Connect(function(at: CFrame)
			part:PivotTo(at)
		end)
		local tween = TweenService:Create(drive, TweenInfo.new(if open then 3 else 0.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { Value = goal })
		if moving[part] then
			moving[part]:Cancel()
		end
		moving[part] = tween
		tween.Completed:Once(function(how: Enum.PlaybackState)
			if how == Enum.PlaybackState.Completed then
				part:PivotTo(goal)
				moving[part] = nil
			end
			drive:Destroy()
		end)
		tween:Play()
	end
end

-- Nobody is ever locked in: the door waits for the people in the vault, and after a while the guard shows them out.
local PATIENCE = 45
local function clear(kind: string, force: boolean): boolean
	local gate = false
	for _, part in CollectionService:GetTagged("HeistVault") do
		gate = gate or (part:GetAttribute("Heist") == kind and part:IsDescendantOf(workspace))
	end
	if not gate then
		return true -- an ordinary door: CityService lets the people inside out again
	end
	local consoles = tagged("HeistConsole", kind)
	local spots = tagged("HeistCash", kind)
	table.move(tagged("HeistBox", kind), 1, 99, #spots + 1, spots)
	for index = #spots, 1, -1 do
		if spots[index]:GetAttribute("Outside") then
			table.remove(spots, index) -- not behind the vault door
		end
	end
	for _, player in Players:GetPlayers() do
		local root = alive(player)
		if not root or player:GetAttribute("Location") ~= "City" then
			continue
		end
		for _, part in spots do
			if (Actions.Middle((root.Parent :: Instance):FindFirstChildOfClass("Humanoid"), root) - part.Position).Magnitude < 11 then
				if not force or not consoles[1] then
					return false
				end
				Actions.Place(player.Character :: Model, consoles[1].CFrame * CFrame.new(0, 1, -3))
				Remotes.Notify:FireClient(player, "The guard showed you out before the vault closed.", "info")
				break
			end
		end
	end
	return true
end

local function fill(kind: string)
	for index, part in tagged("HeistBox", kind) do
		local theme = part:GetAttribute("Theme")
		table.insert(boxes[kind], LootService.Register({
			Kind = "Vault", Anchor = part, Location = "City", Title = (part:GetAttribute("Title") :: string?) or "Vault Box " .. index,
			Theme = if typeof(theme) == "string" and LootTables.Themes[theme] then theme else "Jewelry", Refill = false, Reach = 4, Ignore = { part },
		}))
	end
	for _, part in tagged("HeistCargo", kind) do
		local item = part:GetAttribute("Item") :: any
		if Registry.ById[item] and Heist.Claim(heists[kind], 0, "cargo-" .. tostring(part:GetAttribute("Id"))).Ok then
			table.insert(cargo[kind], WorldItemService.PlaceCargo(item, part.CFrame, { Location = "City", Source = "heist", Ground = true }).Id)
		end
	end
end

local function empty(kind: string)
	for _, box in boxes[kind] do
		LootService.Remove(box)
	end
	table.clear(boxes[kind])
	-- cargo that nobody touched goes back; what somebody carried away is out of the building's hands
	for _, id in cargo[kind] do
		if WorldItemService.Where(id) == "World" and WorldItemService.CarrierBefore(id) == nil then
			WorldItemService.Remove(id)
		end
	end
	table.clear(cargo[kind])
end

local function enabled(kind: string)
	local state = heists[kind].State
	for _, part in tagged("HeistCash", kind) do
		local prompt = part:FindFirstChild("CashPrompt") :: ProximityPrompt?
		local free = state == "Open" and heists[kind].Claims[tostring(part:GetAttribute("Id"))] == nil
		if prompt then
			prompt.Enabled = free
		end
		part.Transparency = if free or state ~= "Open" then 0 else 1
	end
	for _, part in tagged("HeistPanel", kind) do
		local prompt = part:FindFirstChild("PanelPrompt") :: ProximityPrompt?
		if prompt then
			prompt.Enabled = Heist.Where(heists[kind]) == "Panel"
		end
	end
	for _, part in tagged("HeistClue", kind) do
		local prompt = part:FindFirstChild("CluePrompt") :: ProximityPrompt?
		if prompt then
			prompt.Enabled = state == "Code" and heists[kind].Puzzle.Found[part:GetAttribute("Index")] == false
		end
	end
	progress(kind)
	for _, listener in HeistService.Changed do
		task.spawn(listener, kind)
	end
end

-- Actions ------------------------------------------------------------------------------------------------

local function begin(player: Player, kind: string)
	local heist, rules = heists[kind], Rules.Heists[kind]
	local check = Heist.CanStart(heist, now())
	if check.Ok and InventoryService.Count(player, rules.Needs) < 1 then
		check = { Ok = false, Reason = "You need one " .. Registry.ById[rules.Needs].Name .. "." }
	end
	if not check.Ok then
		Remotes.Notify:FireClient(player, check.Reason, "info")
		return
	end
	local crew = {}
	local root = alive(player)
	for _, mate in SquadService.Mates(player) do
		local other = alive(mate)
		if root and other and mate:GetAttribute("Location") == "City" and (other.Position - root.Position).Magnitude < 150 then
			table.insert(crew, mate.UserId)
		end
	end
	if Heist.Start(heist, player.UserId, crew, now(), luck).Ok then
		InventoryService.Take(player, rules.Needs)
		DataService.Save(player)
		crewSay(kind, rules.Name .. ": " .. (if heist.State == "Symbols" then "find the symbols on the terminal." else rules.Go), "info")
		enabled(kind)
	end
end

function HeistService.Use(player: Player, part: BasePart)
	local kind = part:GetAttribute("Heist") :: any
	local heist = heists[kind]
	local character = player.Character
	if not heist or not character or not near(player, part, REACH) or player:GetAttribute("Location") ~= "City" or DownService.Is(player) or character:GetAttribute("HandsBusy") then
		return
	elseif not ShiftService.Allows("Robbery") then
		Remotes.Notify:FireClient(player, Rules.Heists[kind].Name .. " works normally during the Day Shift.", "info")
		return
	end
	if player:GetAttribute("Role") == "Police" then
		HeistService.Stop(player, kind, part)
		return
	end
	local panel = part:GetAttribute("Panel")
	looking[player] = { Kind = kind, Part = part, Panel = if typeof(panel) == "string" then panel else nil }
	show(player)
end

-- An officer at the terminal stops a heist when nobody of the crew is around any more.
function HeistService.Stop(player: Player, kind: string, part: BasePart): boolean
	local heist = heists[kind]
	for user in heist.Crew do
		local member = Players:GetPlayerByUserId(user)
		local root = member and alive(member)
		if member and root and not DownService.Is(member) and (Actions.Middle((root.Parent :: Instance):FindFirstChildOfClass("Humanoid"), root) - part.Position).Magnitude < 60 then
			Remotes.Notify:FireClient(player, "The crew is still here. Arrest them first.", "info")
			return false
		end
	end
	if not Heist.Stop(heist, now()) then
		Remotes.Notify:FireClient(player, "Nothing to stop here.", "info")
		return false
	end
	local data = DataService.Get(player)
	if data then
		Police.Award(PoliceService.Force, data, player.UserId, Rules.Police.Major)
		PoliceService.Act(player, "sync")
	end
	Remotes.Notify:FireClient(player, "Heist stopped.  +" .. Rules.Police.Major .. " XP", "success")
	crewSay(kind, "The SSPD stopped the heist.", "warning")
	showAll(kind)
	enabled(kind)
	return true
end

-- A note with one digit of the code.
function HeistService.Clue(player: Player, part: BasePart)
	local kind = part:GetAttribute("Heist") :: any
	local character = player.Character
	if not heists[kind] or not character or character:GetAttribute("HandsBusy") or not near(player, part, REACH) or player:GetAttribute("Location") ~= "City" or DownService.Is(player) then
		return
	end
	local index = part:GetAttribute("Index")
	local answer = Heist.Clue(heists[kind], player.UserId, index)
	if answer.Ok then
		crewSay(kind, ((Rules.Heists[kind].Notes or {})[index] or "Note") .. ": digit " .. index .. " is " .. answer.Digit .. ".", "success")
		enabled(kind)
		showAll(kind)
	else
		Remotes.Notify:FireClient(player, answer.Reason, "info")
	end
end

local last: { [Player]: number } = {}
function HeistService.Act(player: Player, action: any, a: any, b: any)
	local spot = looking[player]
	if not spot then
		return
	end
	local heist = heists[spot.Kind]
	if action == "leave" then
		close(player)
		return
	elseif not near(player, spot.Part, REACH + 3) then
		close(player)
		return
	end
	local answer: any = nil
	if action == "start" and not spot.Panel then
		begin(player, spot.Kind)
	elseif action == "pick" and not spot.Panel then
		answer = Heist.Pick(heist, player.UserId, a, b, luck, now())
	elseif action == "press" and spot.Panel then
		answer = Heist.Press(heist, player.UserId, spot.Panel, a, now(), luck)
	elseif action == "solve" and Heist.Where(heist) == (if spot.Panel then "Panel" else "Console") then
		if os.clock() - (last[player] or 0) < 0.12 then
			return
		end
		last[player] = os.clock()
		answer = Heist.Solve(heist, player.UserId, a, now(), luck)
	else
		return
	end
	if answer and answer.Alert then
		alert(spot.Kind)
	end
	if answer and answer.Ok and heist.State == "Colours" and action == "pick" then
		crewSay(spot.Kind, if heist.Pair then "Two colour panels. Each one shows the other one's colours: talk to each other." else "Repeat the colours on a panel.", "info")
	elseif heist.State == "Wheel" then
		crewSay(spot.Kind, "That was right. The way in is opening.", "info")
	end
	enabled(spot.Kind)
	showAll(spot.Kind)
end

function HeistService.Grab(player: Player, part: BasePart)
	local kind = part:GetAttribute("Heist") :: any
	local data = DataService.Get(player)
	local character = player.Character
	if not data or not heists[kind] or not character or character:GetAttribute("HandsBusy") or player:GetAttribute("Role") ~= "Criminal" or not near(player, part, REACH) then
		return
	end
	local result = Heist.Claim(heists[kind], player.UserId, tostring(part:GetAttribute("Id")))
	if result.Ok then
		local amount = (part:GetAttribute("Amount") :: number?) or 0
		Wallet.AddDirty(data, amount)
		InventoryService.Push(player)
		ShiftService.Note(player, "Loot", amount)
		Remotes.Notify:FireClient(player, "+" .. Format.Money(amount) .. " Dirty Cash", "money")
		enabled(kind)
	end
end

local function step()
	for kind, heist in heists do
		local before = heist.State
		local new = Heist.Tick(heist, now())
		if new == "Open" then
			door(kind, true)
			fill(kind)
			alert(kind)
			crewSay(kind, "It is open. Take what you can and leave by any exit.", "success")
			for user in heist.Crew do
				local member = Players:GetPlayerByUserId(user)
				if member then
					ShiftService.Note(member, "Heists", 1, kind)
				end
			end
		elseif new == "Cooldown" then
			crewSay(kind, if heist.Why == "Done" then Rules.Heists[kind].Name .. " is locking up again." elseif heist.Why == "Time" then "The heist took too long. The terminal is locked." else "The heist is over.", "warning")
			empty(kind)
			closing[kind] = now() + PATIENCE
		end
		if closing[kind] and clear(kind, now() > closing[kind]) then
			closing[kind] = nil
			door(kind, false)
		end
		if new or before ~= heist.State then
			enabled(kind)
			showAll(kind)
		end
	end
	for player, spot in looking do
		if not near(player, spot.Part, REACH + 3) then
			close(player)
		end
	end
end

local function leave(player: Player)
	close(player)
	for kind, heist in heists do
		if heist.Crew[player.UserId] and player.Parent == Players then
			Remotes.CityState:FireClient(player, "heist", nil)
		end
		if Heist.Leave(heist, player.UserId, now(), luck) then
			enabled(kind)
			showAll(kind)
		end
	end
end

function HeistService.Start()
	local done: { [Instance]: boolean } = {}
	local function setup(tag: string, name: string, words: string, run: (Player, BasePart) -> ())
		local function add(part: Instance)
			if not part:IsA("BasePart") or done[part] or not heists[part:GetAttribute("Heist") :: any] then
				return
			end
			done[part] = true
			local kind = part:GetAttribute("Heist") :: string
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = name
			prompt.ActionText, prompt.ObjectText = words, Rules.Heists[kind].Name
			prompt.KeyboardKeyCode = Enum.KeyCode.E
			prompt.MaxActivationDistance = REACH
			prompt.RequiresLineOfSight = false
			prompt:SetAttribute("Reach", REACH)
			prompt:SetAttribute("NeedsFree", true)
			prompt.Parent = part
			CollectionService:AddTag(prompt, "AimPrompt")
			prompt.Triggered:Connect(function(player: Player)
				run(player, part)
			end)
			if tag == "HeistConsole" then
				ReplicatedStorage:SetAttribute("MajorHeist", true) -- the shop sells the ticket
			end
			enabled(kind)
		end
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(part)
			task.defer(add, part)
		end)
		for _, part in CollectionService:GetTagged(tag) do
			add(part)
		end
	end
	setup("HeistConsole", "ConsolePrompt", "Use the terminal", HeistService.Use)
	setup("HeistPanel", "PanelPrompt", "Use the panel", HeistService.Use)
	setup("HeistClue", "CluePrompt", "Read the note", HeistService.Clue)
	setup("HeistCash", "CashPrompt", "Take the cash", HeistService.Grab)
	Remotes.HeistAction.OnServerEvent:Connect(HeistService.Act)
	table.insert(ShiftService.Left, leave)
	local function watch(player: Player)
		player.CharacterRemoving:Connect(function()
			leave(player)
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		looking[player], last[player] = nil, nil
	end)
	task.spawn(function()
		while true do
			task.wait(0.25)
			step()
		end
	end)
end

return HeistService
