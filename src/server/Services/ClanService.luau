--!strict
-- ClanService: shared clan records. The rules are in Core.Clans. Every change runs inside one update of the record, so
-- two servers can never overwrite each other. In Studio the records only live in memory. On public servers the whole
-- service stays closed until Rules.Clan.Open is set after a review.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")

local Format = require(ReplicatedStorage.Shared.Format)
local Rules = require(ReplicatedStorage.Shared.Rules)
local Clans = require(script.Parent.Parent.Core.Clans)
local DataService = require(script.Parent.DataService)
local PoliceService = require(script.Parent.PoliceService)
local Remotes = require(script.Parent.Remotes)
local ShiftService = require(script.Parent.ShiftService)

local ClanService = {}

local STUDIO = RunService:IsStudio()
local busy: { [Player]: boolean } = {}
local known: { [string]: any } = {} -- the last version of each record this server saw

-- Records ----------------------------------------------------------------------------------

local memory: { [string]: any } = {}

local function copy(value: any): any
	if typeof(value) ~= "table" then
		return value
	end
	local out = {}
	for key, entry in value do
		out[key] = copy(entry)
	end
	return out
end

-- change(old) returns the new record, or nil to leave everything as it is. Returns whether it was written.
local function update(key: string, change: (any) -> any?): (boolean, any)
	if STUDIO then
		local new = change(copy(memory[key]))
		if new == nil then
			return false, nil
		end
		memory[key] = copy(new)
		return true, new
	end
	local written: any = nil
	local ok, err = pcall(function()
		DataStoreService:GetDataStore("Clans_v1"):UpdateAsync(key, function(old: any): any
			written = change(old)
			return written
		end)
	end)
	if not ok then
		warn("[ClanService]", err)
	end
	return ok and written ~= nil, written
end

local function read(key: string): any
	if STUDIO then
		return copy(memory[key])
	end
	local ok, value = pcall(function()
		return DataStoreService:GetDataStore("Clans_v1"):GetAsync(key)
	end)
	return if ok then value else nil
end

-- What members see ----------------------------------------------------------------------------

local function idOf(player: Player): string?
	local data = DataService.Get(player)
	return if data and data.Clan then data.Clan.Id else nil
end

local function stateFor(player: Player, clan: any?): any
	if not clan then
		local invites = {}
		for id, record in known do
			local till = record.Invites[tostring(player.UserId)]
			if till and till > os.time() then
				table.insert(invites, { Id = id, Name = record.Name, Tag = record.Tag, Logo = record.Logo, Color = record.Color })
			end
		end
		return { Invites = invites, Open = STUDIO or Rules.Clan.Open }
	end
	local shown = copy(clan)
	shown.Ops, shown.Invites = nil, nil
	return { Clan = shown, Cap = Clans.Cap(clan), Me = tostring(player.UserId), Rank = Clans.Rank(clan, player.UserId), Open = true }
end

local function push(player: Player, clan: any?)
	player:SetAttribute("ClanTag", if clan then clan.Tag else nil)
	Remotes.CrewState:FireClient(player, "clan", stateFor(player, clan))
end

-- Everybody here who belongs to this record gets the new version. A member who was removed elsewhere loses the mark.
local function spread(clan: any)
	known[clan.Id] = clan
	for _, player in Players:GetPlayers() do
		local data = DataService.Get(player)
		if data and data.Clan and data.Clan.Id == clan.Id then
			if clan.Members[tostring(player.UserId)] then
				push(player, clan)
			else
				data.Clan = nil
				push(player, nil)
			end
		end
	end
end

-- Runs one rule on the player's clan. Returns the answer of the rule.
local function change(id: string, rule: (any) -> any): any
	local answer: any = { Ok = false, Reason = "The clan could not be reached. Try again." }
	local ok, clan = update("clan:" .. id, function(old: any): any?
		if not old or old.Closed then
			answer = { Ok = false, Reason = "This clan does not exist any more." }
			return nil
		end
		answer = rule(old)
		return if answer.Ok then old else nil
	end)
	if ok then
		spread(clan)
	elseif answer.Ok then
		answer = { Ok = false, Reason = "The clan could not be saved. Try again." }
	end
	return answer
end

-- Actions ----------------------------------------------------------------------------------------

local function filtered(player: Player, text: string): boolean
	if STUDIO then
		return true
	end
	local ok, clean = pcall(function()
		return TextService:FilterStringAsync(text, player.UserId):GetNonChatStringForBroadcastAsync()
	end)
	return ok and clean == text
end

local actions: { [string]: (Player, any, any, any, any, any) -> any } = {}

function actions.found(player, data, name, tag, logo, color)
	local check = Clans.CanFound(data)
	if not check.Ok then
		return check
	end
	local clean, short, reason = Clans.Clean(name, tag)
	if not clean or not short then
		return { Ok = false, Reason = reason }
	elseif not filtered(player, clean .. " " .. short) then
		return { Ok = false, Reason = "This name is not allowed. Choose another one." }
	end
	local id = HttpService:GenerateGUID(false)
	if not update("tag:" .. short, function(old: any): any?
		return if old then nil else { Id = id }
	end) then
		return { Ok = false, Reason = "The tag " .. short .. " is taken." }
	end
	-- the checks above took a moment: look again, then pay and write in one go
	check = Clans.CanFound(data)
	if check.Ok then
		data.Money -= Rules.Clan.Cost
		data.Clan = { Id = id }
		local clan = Clans.Found(id, clean, short, logo, color, player.UserId, player.DisplayName, os.time())
		if update("clan:" .. id, function(): any
			return clan
		end) then
			DataService.Refresh(player)
			DataService.Save(player)
			spread(clan)
			return { Ok = true, Text = clean .. " is founded." }
		end
		data.Money += Rules.Clan.Cost
		data.Clan = nil
		check = { Ok = false, Reason = "The clan could not be saved. Nothing was paid." }
	end
	update("tag:" .. short, function(old: any): any?
		return if old and old.Id == id then { Free = true } else nil
	end)
	return check
end

function actions.invite(player, data, user)
	local other = if typeof(user) == "number" then Players:GetPlayerByUserId(user) else nil
	local id = data.Clan and data.Clan.Id
	if not id or not other then
		return { Ok = false, Reason = "This player is not here." }
	end
	local theirs = DataService.Get(other)
	if theirs and theirs.Clan then
		return { Ok = false, Reason = "This player already has a clan." }
	end
	local answer = change(id, function(clan)
		return Clans.Invite(clan, player.UserId, other.UserId, other.DisplayName, os.time())
	end)
	if answer.Ok then
		push(other, nil)
		Remotes.Notify:FireClient(other, "You are invited to the clan " .. known[id].Name .. ".", "info")
	end
	return answer
end

function actions.accept(player, data, id)
	if data.Clan then
		return { Ok = false, Reason = "Leave your clan first." }
	elseif typeof(id) ~= "string" or not known[id] then
		return { Ok = false, Reason = "This invitation is no longer open." }
	end
	local answer = change(id, function(clan)
		return Clans.Accept(clan, player.UserId, player.DisplayName, os.time())
	end)
	if answer.Ok then
		data.Clan = { Id = id }
		DataService.Save(player)
		push(player, known[id])
	end
	return answer
end

function actions.leave(player, data)
	if not data.Clan then
		return nil
	end
	local id = data.Clan.Id
	local answer = change(id, function(clan)
		return Clans.Leave(clan, player.UserId, os.time())
	end)
	if answer.Ok then
		data.Clan = nil
		DataService.Save(player)
		push(player, nil)
		if answer.Closed then
			update("tag:" .. known[id].Tag, function(old: any): any?
				return if old and old.Id == id then { Free = true } else nil
			end)
		end
	end
	return answer
end

local function ruled(rule: (any, number, any, any, number) -> any): (Player, any, any, any, any, any) -> any
	return function(player, data, a, b)
		if not data.Clan then
			return { Ok = false, Reason = "You have no clan." }
		end
		return change(data.Clan.Id, function(clan)
			return rule(clan, player.UserId, a, b, os.time())
		end)
	end
end
actions.kick = ruled(function(clan, by, user, _, now)
	return Clans.Kick(clan, by, user, now)
end)
actions.rank = ruled(function(clan, by, user, rank, now)
	return Clans.SetRank(clan, by, user, rank, now)
end)
actions.transfer = ruled(function(clan, by, user, _, now)
	return Clans.Transfer(clan, by, user, now)
end)
actions.upgrade = ruled(function(clan, by, level, _, now)
	return Clans.Upgrade(clan, by, level, now)
end)

-- A donation leaves the wallet first and is written down in the profile until the clan has it. After a crash the same
-- request is sent again and counts only once.
local function deliver(player: Player, data: any): any
	local gift = data.ClanGift
	if not gift then
		return nil
	end
	local answer = change(gift.Id, function(clan)
		return Clans.Receive(clan, player.UserId, gift.Amount, os.time(), gift.Op)
	end)
	if answer.Ok then
		data.ClanGift = nil
		DataService.Save(player)
	end
	return answer
end

function actions.donate(player, data, amount)
	if not data.Clan or data.ClanGift or typeof(amount) ~= "number" or amount ~= amount or amount % 1 ~= 0 or amount < 100 then
		return { Ok = false, Reason = if data.ClanGift then "Your last gift is still on its way." else "Choose an amount of at least $100." }
	elseif data.Money < amount then
		return { Ok = false, Reason = "You do not have that much money." }
	end
	data.Money -= amount
	data.ClanGift = { Id = data.Clan.Id, Amount = amount, Op = HttpService:GenerateGUID(false) }
	DataService.Refresh(player)
	local answer = deliver(player, data)
	return if answer.Ok then { Ok = true, Text = Format.Money(amount) .. " for the treasury." } else { Ok = false, Reason = "Your gift is on its way. It arrives as soon as the clan can be reached." }
end

function actions.sync(player, data)
	local clan = data.Clan and read("clan:" .. data.Clan.Id)
	if clan and clan.Members[tostring(player.UserId)] and not clan.Closed then
		known[clan.Id] = clan
		push(player, clan)
	else
		data.Clan = nil
		push(player, nil)
	end
	return nil
end

function ClanService.Act(player: Player, action: any, a: any, b: any, c: any, d: any)
	local data = DataService.Get(player)
	local run = if typeof(action) == "string" then actions[action] else nil
	if not data or not run or busy[player] then
		return
	elseif not STUDIO and not Rules.Clan.Open then
		Remotes.Notify:FireClient(player, "Clans open in a later update.", "info")
		return
	end
	busy[player] = true
	local ok, answer = pcall(run, player, data, a, b, c, d)
	busy[player] = nil
	if not ok then
		warn("[ClanService]", action, answer)
	elseif answer then
		if answer.Text or not answer.Ok then
			Remotes.Notify:FireClient(player, answer.Text or answer.Reason, if answer.Ok then "success" else "error")
		end
	end
end

-- Weekly missions and clan XP from what members do in the city.
local MISSIONS = { Jobs = "courier", Sold = "sold", Heists = "heist" }

function ClanService.Start()
	PoliceService.Mates = function(a: Player, b: Player): boolean
		local id = idOf(a)
		return id ~= nil and id == idOf(b)
	end
	table.insert(ShiftService.Noted, function(player: Player, key: string, amount: number)
		local id = idOf(player)
		if not id or not MISSIONS[key] or not (STUDIO or Rules.Clan.Open) then
			return
		end
		local done: { string } = {}
		change(id, function(clan)
			Clans.Earn(clan, player.UserId, if key == "Sold" then amount / 1000 else amount * 20)
			done = Clans.Progress(clan, player.UserId, MISSIONS[key], amount, os.time())
			return { Ok = true }
		end)
		for _, name in done do
			Remotes.Notify:FireClient(player, "Clan mission complete: " .. name .. ".", "success")
		end
	end)
	Remotes.CrewAction.OnServerEvent:Connect(function(player: Player, kind: any, ...: any)
		if kind == "clan" then
			ClanService.Act(player, ...)
		end
	end)
	DataService.OnLoaded(function(player: Player)
		local data = DataService.Get(player)
		if data and (STUDIO or Rules.Clan.Open) then
			if data.Clan then
				actions.sync(player, data)
			end
			deliver(player, data)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		busy[player] = nil
	end)
end

return ClanService
