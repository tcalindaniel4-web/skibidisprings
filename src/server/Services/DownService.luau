--!strict
-- DownService: knocked down, hands up, revive and cuffs. The rules are in Core.Downs: whoever starts first finishes
-- first, so a revive and an arrest can never both happen. A player is only knocked down when somebody could still
-- decide the outcome: a squad mate in the city, or an officer who fired the shot.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Rules = require(ReplicatedStorage.Shared.Rules)
local Downs = require(script.Parent.Parent.Core.Downs)
local DeathService = require(script.Parent.DeathService)
local InventoryService = require(script.Parent.InventoryService)
local Remotes = require(script.Parent.Remotes)
local ShiftService = require(script.Parent.ShiftService)
local SquadService = require(script.Parent.SquadService)
local WorldItemService = require(script.Parent.WorldItemService)

local DownService = {}

-- Set by the police service: what happens when the cuffs close.
DownService.Cuffed = nil :: ((Player, Player, any) -> ())?
-- Set by the police service: things to look up while the cuffs are still being put on.
DownService.Cuffing = nil :: ((Player, Player) -> ())?

local FIRST_AID = "SS641"
local state = Downs.New()
local prompts: { [number]: ProximityPrompt } = {}
local helping: { [Player]: Player } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function body(player: Player): (Model?, Humanoid?, BasePart?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return character, humanoid, root :: BasePart?
end

local function hands(character: Model, busy: string?, cap: number?)
	character:SetAttribute("HandsBusy", busy)
	character:SetAttribute("SpeedCap", cap)
	character:SetAttribute("BusyPoint", nil)
end

local function finish(player: Player)
	local prompt = prompts[player.UserId]
	prompts[player.UserId] = nil
	if prompt then
		prompt:Destroy()
	end
	local character = player.Character
	if character then
		character:SetAttribute("Downed", nil)
		character:SetAttribute("Surrendered", nil)
		hands(character, nil, nil)
	end
	Remotes.PatrolState:FireClient(player, "down", nil)
end

local function begin(player: Player, kind: string, seconds: number): boolean
	local character, humanoid, root = body(player)
	if not character or not humanoid or not root or humanoid.Health <= 0 then
		return false
	end
	local down = Downs.Begin(state, player.UserId, now(), seconds)
	if not down then
		return false
	end
	down.Kind, down.At = kind, root.Position
	WorldItemService.LetGo(player)
	character:SetAttribute(kind, down.Until)
	hands(character, kind, if kind == "Downed" then 0.12 else 0)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "HelpPrompt"
	prompt.ActionText = "Help or arrest"
	prompt.ObjectText = player.DisplayName
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = Rules.Police.Reach
	prompt.HoldDuration = 0.2
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("Reach", Rules.Police.Reach)
	prompt:SetAttribute("NeedsFree", true)
	prompt:SetAttribute("Victim", player.UserId)
	prompt.Parent = root
	CollectionService:AddTag(prompt, "AimPrompt")
	prompts[player.UserId] = prompt
	prompt.Triggered:Connect(function(by: Player)
		DownService.Help(by, player)
	end)
	Remotes.PatrolState:FireClient(player, "down", { Kind = kind, Until = down.Until })
	return true
end

function DownService.Is(player: Player): string?
	local down = state[player.UserId]
	return if down then down.Kind else nil
end

-- A hit that would kill. True: the player is down instead and the hit is used up.
function DownService.Hit(target: Player, attacker: Player): boolean
	local _, humanoid = body(target)
	if not humanoid or not ShiftService.Allows("PvP") or target:GetAttribute("Location") ~= "City" or target:GetAttribute("Role") == "Police" or state[target.UserId] then
		return false
	end
	local friend = false
	for _, mate in SquadService.Mates(target) do
		local _, other = body(mate)
		friend = friend or (mate:GetAttribute("Location") == "City" and other ~= nil and other.Health > 0 and state[mate.UserId] == nil)
	end
	local officer = attacker:GetAttribute("Role") == "Police"
	if not friend and not officer then
		return false
	end
	humanoid.Health = 1
	return begin(target, "Downed", if friend then Rules.Squad.Downed else Rules.Squad.Alone)
end

-- Hands up: only somebody who is wanted, standing and not in the middle of something.
function DownService.Surrender(player: Player): boolean
	local character = player.Character
	if not character or (player:GetAttribute("Wanted") or 0) < 1 or player:GetAttribute("Location") ~= "City" or character:GetAttribute("HandsBusy") and not WorldItemService.Held(player) then
		return false
	end
	return begin(player, "Surrendered", Rules.Police.Surrender)
end

-- Somebody kneels down next to a downed player: an officer arrests, a squad mate helps.
function DownService.Help(by: Player, target: Player): boolean
	local character, humanoid, root = body(by)
	local _, _, other = body(target)
	local down = state[target.UserId]
	if not down or not character or not humanoid or humanoid.Health <= 0 or not root or not other or state[by.UserId] or character:GetAttribute("HandsBusy") then
		return false
	end
	local officer = by:GetAttribute("Role") == "Police"
	local kind, seconds
	if officer then
		if (target:GetAttribute("Wanted") or 0) < 1 then
			Remotes.Notify:FireClient(by, "This player is not wanted.", "info")
			return false
		end
		kind, seconds = "Cuff", Rules.Police.Cuff
	elseif SquadService.Same(by, target) and down.Kind == "Downed" then
		kind, seconds = "Revive", if InventoryService.Count(by, FIRST_AID) > 0 then Rules.Squad.ReviveKit else Rules.Squad.Revive
	else
		Remotes.Notify:FireClient(by, "Only a squad mate or an officer can do something here.", "info")
		return false
	end
	if not Downs.Claim(state, target.UserId, by.UserId, kind, seconds, now()) then
		Remotes.Notify:FireClient(by, "Somebody is already here.", "info")
		return false
	end
	helping[by] = target
	hands(character, kind, 0)
	character:SetAttribute("BusyPoint", other.Position + (if down.Kind == "Downed" then Vector3.new(0, -1.4, 0) else Vector3.new(0, 0.4, 0)))
	Remotes.PatrolState:FireClient(by, "hands", { Kind = kind, From = now(), Until = now() + seconds, Name = target.DisplayName })
	Remotes.PatrolState:FireClient(target, "hands", { Kind = kind .. "d", From = now(), Until = now() + seconds, Name = by.DisplayName })
	if kind == "Cuff" and DownService.Cuffing then
		task.spawn(DownService.Cuffing, by, target)
	end
	task.spawn(function()
		local stop = now() + seconds
		local fine = true
		while fine and now() < stop do
			task.wait(0.1)
			local _, health, here = body(by)
			local _, _, there = body(target)
			fine = by.Parent ~= nil and target.Parent ~= nil and by.Character == character and health ~= nil and health.Health > 0 and here ~= nil and there ~= nil
				and (here.Position - there.Position).Magnitude <= Rules.Police.Reach + 2 and state[target.UserId] == down and state[by.UserId] == nil
		end
		helping[by] = nil
		if by.Character == character then
			hands(character, nil, nil)
		end
		if by.Parent then
			Remotes.PatrolState:FireClient(by, "hands", nil)
		end
		if not fine or not Downs.Finish(state, target.UserId, by.UserId, kind, now()) then
			Downs.Release(state, target.UserId, by.UserId)
			if target.Parent then
				Remotes.PatrolState:FireClient(target, "hands", nil)
			end
			return
		end
		finish(target)
		Remotes.PatrolState:FireClient(target, "hands", nil)
		local _, saved = body(target)
		if saved then
			saved.Health = math.max(saved.Health, saved.MaxHealth * Rules.Squad.Health)
		end
		if kind == "Cuff" then
			if DownService.Cuffed then
				DownService.Cuffed(by, target, { Downed = down.Kind == "Downed", Surrendered = down.Kind == "Surrendered" })
			end
		else
			if seconds == Rules.Squad.ReviveKit then
				InventoryService.Take(by, FIRST_AID)
			end
			Remotes.Notify:FireClient(target, by.DisplayName .. " got you back on your feet.", "success")
			ShiftService.Note(by, "Revives", 1)
		end
	end)
	return true
end

-- Leaving the city, or the game. Somebody who quits while they are down has lost the fight.
function DownService.Clear(player: Player)
	local down = state[player.UserId]
	if down and down.Kind == "Downed" and player.Parent ~= Players then
		DeathService.Settle(player, down.At, "City", "Combat", "quit:" .. tostring(down.Since))
	end
	Downs.Clear(state, player.UserId)
	finish(player)
end

function DownService.Start()
	table.insert(ShiftService.Shields, function(_attacker: Player, victim: Player): boolean
		local down = state[victim.UserId]
		-- hands up means safe; the shots of the same burst do not finish somebody who has just fallen
		return down ~= nil and (down.Kind == "Surrendered" or now() - down.Since < 1.5)
	end)
	table.insert(ShiftService.Left, DownService.Clear)
	Players.PlayerRemoving:Connect(function(player: Player)
		Downs.Clear(state, player.UserId)
		prompts[player.UserId], helping[player] = nil, nil
	end)
	local function watch(player: Player)
		player.CharacterAdded:Connect(function()
			Downs.Clear(state, player.UserId)
			finish(player)
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	task.spawn(function()
		while true do
			task.wait(0.2)
			for _, user in Downs.Expired(state, now()) do
				local player = Players:GetPlayerByUserId(user)
				if player then
					local _, humanoid = body(player)
					local fell = player.Character and player.Character:GetAttribute("Downed") ~= nil
					finish(player)
					if fell and humanoid then
						humanoid.Health = 0
					end
				end
			end
			for user, down in state do
				local player = Players:GetPlayerByUserId(user)
				local character, humanoid = nil :: Model?, nil :: Humanoid?
				if player then
					character, humanoid = body(player)
				end
				if not character or not humanoid or humanoid.Health <= 0 then
					state[user] = nil
					if player then
						finish(player)
					end
				elseif down.Kind == "Downed" then
					humanoid.Health = 1 -- no healing on the ground
					hands(character, "Downed", 0.12)
				end
			end
		end
	end)
end

return DownService
