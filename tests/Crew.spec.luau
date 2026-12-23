--!strict
local Shared = game:GetService("ReplicatedStorage").Shared
local Rules = require(Shared.Rules)
local Registry = require(Shared.Items.Registry)
local SeasonRewards = require(Shared.SeasonRewards)
local Core = game:GetService("ServerScriptService").Server.Core
local Clans = require(Core.Clans)
local Deaths = require(Core.Deaths)
local Downs = require(Core.Downs)
local Heist = require(Core.Heist)
local Migration = require(Core.Migration)
local Police = require(Core.Police)
local Rebirth = require(Core.Rebirth)
local Season = require(Core.Season)
local Squads = require(Core.Squads)

return function(t: any)
	local function profile(items: any?): any
		local data = { Money = 0, SettlementLevel = 1, Rebirths = 0, Inventory = items or {}, Unlocked = {}, Base = {}, Loadout = { Quick = {}, Pocket = {} } } :: any
		Migration.Run(data)
		return data
	end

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

	-- Police: slots and queue -----------------------------------------------------------
	for _, row in { { 0, 0 }, { 1, 1 }, { 3, 1 }, { 4, 2 }, { 7, 2 }, { 8, 3 }, { 11, 3 }, { 12, 4 }, { 15, 4 }, { 16, 5 }, { 19, 5 }, { 20, 6 }, { 60, 6 } } do
		t.eq("officers for " .. row[1] .. " players", Police.Slots(row[1]), row[2])
	end
	local force = Police.New()
	local view = { Wanted = 0 }
	local cop = profile({ AssaultRifle = 1, SS503 = 1, Bandage = 2, SS645 = 3 })
	cop.Loadout.Weapon1, cop.Loadout.Armor = "AssaultRifle", "SS503"
	cop.Mags = { Weapon1 = { Id = "AssaultRifle", Rounds = 17 } }
	cop.VestWear = { SS503 = 41 }
	cop.Loose = { AmmoMedium = 5 }
	t.ok("wanted players are refused", Police.Enlist(force, cop, 1, 1, 0, { Wanted = 2 }).Ok == false)
	cop.Dirty = 5
	t.eq("Dirty Cash is refused", Police.Enlist(force, cop, 1, 1, 0, view).Why, "Refused")
	cop.Dirty = 0
	cop.Inventory.SS635 = 1
	t.eq("a gold bar is refused", Police.Enlist(force, cop, 1, 1, 0, view).Why, "Refused")
	cop.Inventory.SS635 = nil
	t.eq("stolen cargo is refused", Police.Enlist(force, cop, 1, 1, 0, { Wanted = 0, Cargo = "SS520" }).Why, "Refused")
	t.ok("legal cargo is fine", Police.Refuses(cop, { Cargo = "SS516" }) == nil)
	t.ok("the first officer", Police.Enlist(force, cop, 1, 1, 0, view).Ok)
	t.eq("the locker holds the rifle", cop.Duty.Gear.Inventory.AssaultRifle, 1)
	t.eq("the bag holds the Patrol kit", cop.Inventory.SS502 .. "/" .. tostring(cop.Inventory.SS503), "1/nil")
	for id, count in Rules.Police.Kit.Inventory do
		t.ok("kit item " .. id .. " is real", Registry.ById[id] ~= nil and Registry.ById[id].State == "live" and count > 0)
	end
	t.eq("not twice", Police.Enlist(force, cop, 1, 6, 0, view).Ok, false)
	t.eq("an officer loses nothing personal", Deaths.Die(cop, { Mode = "Night", Place = "City", Reason = "Duty" }, 0, "d1").Kind, "Safe")
	t.eq("and no free death", Deaths.Left(cop), 3)

	local second, third = profile(), profile()
	t.eq("full: second in line", Police.Enlist(force, second, 2, 1, 1, view).Place, 1)
	t.eq("third in line", Police.Enlist(force, third, 3, 1, 1, view).Place, 2)
	t.eq("asking again keeps the place", Police.Ask(force, 3, 1, 5).Place, 2)
	t.eq("no offer while full", #Police.Tidy(force, { [1] = true, [2] = true, [3] = true }, 1, 6), 0)
	-- things bought during the shift stay, goods do not
	cop.Inventory.Bandage = 5
	cop.Inventory.SS635 = 1
	local ended = Police.Discharge(force, cop, 1)
	t.ok("the shift ends", ended.Ok and ended.Shift ~= nil)
	t.eq("two own and two bought bandages", cop.Inventory.Bandage, 4)
	t.eq("the kit is gone", cop.Inventory.SS502, nil)
	t.eq("an officer keeps no gold", cop.Inventory.SS635, nil)
	t.eq("the rifle is back with its rounds", cop.Loadout.Weapon1 .. cop.Mags.Weapon1.Rounds, "AssaultRifle17")
	t.eq("the vest is as worn as before", cop.VestWear.SS503, 41)
	t.eq("tickets are back", cop.Inventory.SS645, 3)
	t.eq("the locker opens once", Police.Discharge(force, cop, 1).Ok, false)
	t.eq("nothing doubled", cop.Inventory.AssaultRifle, 1)
	local offers = Police.Tidy(force, { [2] = true, [3] = true }, 1, 10)
	t.eq("the next in line gets the offer", offers[1], 2)
	t.eq("nobody jumps the line", Police.Enlist(force, third, 3, 1, 11, view).Ok, false)
	t.eq("not even a new player", Police.Enlist(force, profile(), 9, 1, 11, view).Place, 3)
	Police.Tidy(force, { [2] = true, [3] = true, [9] = true }, 1, 45)
	t.eq("an old offer passes on", Police.Tidy(force, { [2] = true, [3] = true, [9] = true }, 1, 46)[1], 3)
	t.ok("the third joins", Police.Enlist(force, third, 3, 1, 47, view).Ok)
	-- a crash during the shift: the save has the locker, a new server has no officer record
	local crashed = copy(third)
	t.ok("the gear comes back after a crash", Police.Discharge(nil, crashed, 3).Ok and crashed.Duty == nil and crashed.Inventory.SS502 == nil)

	-- Police: work ------------------------------------------------------------------------
	local thief = profile({ AssaultRifle = 1, SS635 = 2, SS001 = 1, Bandage = 3, Lockpick = 1, SS645 = 1 })
	thief.Dirty = 4200
	thief.Loadout.Weapon1 = "AssaultRifle"
	t.eq("no arrest without a crime", Police.Arrest(force, 3, third, 7, thief, { Stars = 0, Downed = true }, 100, "a0").Why, "Innocent")
	t.eq("no arrest of somebody who fights", Police.Arrest(force, 3, third, 7, thief, { Stars = 3 }, 100, "a0").Why, "Free")
	t.eq("only officers arrest", Police.Arrest(force, 7, thief, 3, third, { Stars = 3, Downed = true }, 100, "a0").Why, "Role")
	local arrest = Police.Arrest(force, 3, third, 7, thief, { Stars = 3, Surrendered = true }, 100, "a1")
	t.eq("XP by the stars", arrest.XP, 175)
	t.eq("the cash is taken", arrest.Cash .. "/" .. thief.Dirty, "4200/0")
	t.eq("the goods are taken", thief.Inventory.SS635, nil)
	t.eq("weapon, tools and medicine stay", thief.Inventory.AssaultRifle + thief.Inventory.Lockpick + thief.Inventory.Bandage, 5)
	t.eq("tickets stay", thief.Inventory.SS645, 1)
	t.ok("the same arrest again is only an echo", Police.Arrest(force, 3, third, 7, thief, { Stars = 3, Surrendered = true }, 100, "a1").Again)
	t.eq("one arrest counted", third.Police.Arrests, 1)
	t.eq("the same pair earns nothing soon", Police.Arrest(force, 3, third, 7, thief, { Stars = 5, Downed = true }, 400, "a2").XP, 0)
	t.eq("a friend earns nothing", Police.Arrest(force, 3, third, 8, profile(), { Stars = 5, Downed = true, Close = true }, 400, "a3").XP, 0)
	t.eq("fifteen minutes later it pays", Police.Arrest(force, 3, third, 7, thief, { Stars = 5, Downed = true }, 400 + 900, "a4").XP, 400)
	local crate = Registry.ById.SS520
	local back = Police.Return(force, 3, third, crate, 12, false, 2000)
	t.eq("a quarter of the sealed value", back.Money, math.floor(crate.Sealed * 0.25))
	t.eq("clean money", third.Money, back.Money)
	t.eq("own cargo pays nothing", Police.Return(force, 3, third, crate, 3, false, 2000).Money, 0)
	t.eq("the same carrier pays once", Police.Return(force, 3, third, crate, 12, false, 2100).Money, 0)
	t.eq("legal cargo is no evidence", Police.Return(force, 3, third, Registry.ById.SS516, 13, false, 2100).Ok, false)
	local total = back.Money
	for index = 1, 200 do
		total += Police.Return(force, 3, third, crate, 1000 + index, false, 3000).Money
	end
	t.eq("a cap for the shift", total, Rules.Police.RecoveryCap)
	Police.Report(force, "i1", "Palm Residence", Vector3.new(1, 2, 3), 1, 3000)
	t.eq("arriving without answering pays nothing", Police.Attend(force, third, 3, "i1"), 0)
	t.ok("an officer answers", Police.Respond(force, 3, "i1", true).Ok)
	t.eq("a criminal cannot", Police.Respond(force, 7, "i1", true).Ok, false)
	t.eq("arriving pays", Police.Attend(force, third, 3, "i1"), 25)
	t.eq("once", Police.Attend(force, third, 3, "i1"), 0)
	t.eq("first rank", (Police.Rank(0)), "Cadet")
	t.eq("one below", (Police.Rank(499)), "Cadet")
	t.eq("at the border", (Police.Rank(500)), "Patrol Officer")
	t.eq("the top", (Police.Rank(9e9)), "Commissioner")
	-- Down: revive, cuffs or the end ------------------------------------------------------
	local down = Downs.New()
	t.ok("down", Downs.Begin(down, 7, 0, 45) ~= nil)
	t.eq("not twice", Downs.Begin(down, 7, 1, 45), nil)
	t.ok("a friend starts first", Downs.Claim(down, 7, 8, "Revive", 5, 10))
	t.eq("the officer waits", Downs.Claim(down, 7, 3, "Cuff", 2.5, 11), false)
	t.eq("cuffs without a claim", Downs.Finish(down, 7, 3, "Cuff", 14), false)
	t.eq("too early", Downs.Finish(down, 7, 8, "Revive", 12), false)
	t.ok("revived", Downs.Finish(down, 7, 8, "Revive", 15))
	t.eq("only one of them wins", Downs.Finish(down, 7, 8, "Revive", 15), false)
	Downs.Begin(down, 7, 20, 45)
	Downs.Claim(down, 7, 8, "Revive", 5, 60)
	t.eq("a running revive is not cut off", #Downs.Expired(down, 65.5), 0)
	Downs.Release(down, 7, 8)
	t.eq("a broken off one is", Downs.Expired(down, 65.5)[1], 7)
	t.eq("nobody revives themself", Downs.Begin(down, 9, 0, 45) and Downs.Claim(down, 9, 9, "Revive", 5, 1), false)
	Downs.Claim(down, 9, 8, "Revive", 5, 1)
	Downs.Clear(down, 8)
	t.ok("the helper left, the officer may go on", Downs.Claim(down, 9, 3, "Cuff", 2.5, 2))

	-- Squads ------------------------------------------------------------------------------------
	local squads = Squads.New()
	t.eq("not yourself", Squads.Invite(squads, 1, 1, 0).Why, "Self")
	t.ok("an invitation", Squads.Invite(squads, 1, 2, 0).Ok)
	t.eq("no spam", Squads.Invite(squads, 1, 2, 5).Why, "Open")
	t.eq("nobody is in a squad without a yes", Squads.Get(squads, 2), nil)
	t.eq("a made-up inviter", Squads.Answer(squads, 2, 77, true, 5).Why, "Gone")
	t.ok("yes", Squads.Answer(squads, 2, 1, true, 10).Joined)
	t.eq("two", Squads.Size(squads, 2), 2)
	t.eq("the answer counts once", Squads.Answer(squads, 2, 1, true, 10).Why, "Gone")
	t.eq("only the leader invites", Squads.Invite(squads, 2, 3, 10).Why, "Leader")
	Squads.Invite(squads, 1, 3, 10)
	t.eq("too late", Squads.Answer(squads, 3, 1, true, 41).Why, "Late")
	for user = 3, 5 do
		Squads.Invite(squads, 1, user, 50)
	end
	Squads.Answer(squads, 3, 1, true, 51)
	Squads.Answer(squads, 4, 1, true, 51)
	t.eq("four is the most", Squads.Answer(squads, 5, 1, true, 51).Why, "Full")
	t.eq("only ready members travel", #Squads.Party(squads, 1), 1)
	Squads.Ready(squads, 3, true)
	t.eq("leader and one more", table.concat(Squads.Party(squads, 1), ","), "1,3")
	t.eq("a member takes nobody along", #Squads.Party(squads, 3), 1)
	t.ok("friends", Squads.Same(squads, 2, 4) and not Squads.Same(squads, 2, 5))
	t.eq("a member cannot kick", Squads.Kick(squads, 2, 3).Ok, false)
	t.ok("the leader can", Squads.Kick(squads, 1, 4).Ok)
	Squads.Forget(squads, 1)
	t.eq("a new leader", Squads.Get(squads, 2).Leader, 2)
	Squads.Leave(squads, 3)
	t.eq("one alone is no squad", Squads.Get(squads, 2), nil)

	-- Clans --------------------------------------------------------------------------------------
	local founder = profile()
	founder.Money, founder.SettlementLevel = 250000, 2
	t.eq("one level short", Clans.CanFound(founder).Why, "Level")
	founder.SettlementLevel = 3
	founder.Money = 249999
	t.eq("one dollar short", Clans.CanFound(founder).Why, "Money")
	founder.Money = 250000
	t.ok("enough", Clans.CanFound(founder).Ok)
	t.eq("a short name", Clans.Clean("ab", "ABC"), nil)
	t.eq("signs in the name", Clans.Clean("<b>Boss</b>", "ABC"), nil)
	local name, tag = Clans.Clean("  Neon   Geese ", "geese")
	t.eq("a tag of five", name, nil)
	name, tag = Clans.Clean("  Neon   Geese ", "nge")
	t.eq("clean name and tag", tostring(name) .. "/" .. tostring(tag), "Neon Geese/NGE")
	local clan = Clans.Found("c1", "Neon Geese", "NGE", "Goose", "22D3EE", 1, "Nova", 0)
	t.eq("a stranger cannot invite", Clans.Invite(clan, 9, 2, "Rio", 0).Why, "Rank")
	for user = 2, 6 do
		t.ok("invite " .. user, Clans.Invite(clan, 1, user, "P" .. user, 0).Ok)
	end
	for user = 2, 5 do
		t.ok("accept " .. user, Clans.Accept(clan, user, "P" .. user, 10).Ok)
	end
	t.eq("five members at level 1", Clans.Accept(clan, 6, "P6", 10).Why, "Full")
	t.eq("joining twice", Clans.Accept(clan, 5, "P5", 10).Why, "Member")
	t.eq("without an invitation", Clans.Accept(clan, 8, "P8", 10).Why, "Gone")
	t.eq("a recruit cannot invite", Clans.Invite(clan, 2, 7, "P7", 0).Why, "Rank")
	t.ok("an officer", Clans.SetRank(clan, 1, 2, "Officer", 10).Ok)
	t.eq("an officer names nobody", Clans.SetRank(clan, 2, 3, "Member", 10).Why, "Rank")
	t.ok("a co-leader", Clans.SetRank(clan, 1, 3, "Co-Leader", 10).Ok)
	t.eq("a co-leader makes no co-leader", Clans.SetRank(clan, 3, 4, "Co-Leader", 10).Why, "Rank")
	t.eq("nobody becomes founder this way", Clans.SetRank(clan, 1, 4, "Founder", 10).Ok, false)
	t.eq("an officer cannot remove a co-leader", Clans.Kick(clan, 2, 3, 10).Why, "Rank")
	t.eq("nobody removes the founder", Clans.Kick(clan, 3, 1, 10).Why, "Rank")
	t.ok("an officer removes a recruit", Clans.Kick(clan, 2, 5, 10).Ok)
	t.eq("the founder stays until handing over", Clans.Leave(clan, 1, 10).Why, "Founder")
	t.ok("handing over", Clans.Transfer(clan, 1, 3, 10).Ok)
	t.eq("exactly one founder", clan.Members["3"].Rank .. "/" .. clan.Members["1"].Rank, "Founder/Co-Leader")
	t.ok("now the old one can go", Clans.Leave(clan, 1, 10).Ok)
	t.ok("a donation", Clans.Receive(clan, 3, 100000, 10, "g1").Ok)
	t.ok("arrives once", Clans.Receive(clan, 3, 100000, 10, "g1").Again and clan.Treasury == 100000)
	t.eq("a stranger gives nothing", Clans.Receive(clan, 99, 5, 10, "g2").Ok, false)
	t.eq("a level needs XP", Clans.Upgrade(clan, 3, 2, 10).Why, "XP")
	Clans.Earn(clan, 3, 2000)
	t.eq("an officer cannot spend", Clans.Upgrade(clan, 2, 2, 10).Why, "Rank")
	t.ok("level 2", Clans.Upgrade(clan, 3, 2, 10).Ok)
	t.eq("a second click", Clans.Upgrade(clan, 3, 2, 10).Why, "Level")
	t.eq("paid from the treasury", clan.Treasury .. "/" .. Clans.Cap(clan), "0/6")
	local week = 7 * 86400
	t.eq("not yet", #Clans.Progress(clan, 3, "courier", 24, week), 0)
	t.eq("the weekly mission", Clans.Progress(clan, 3, "courier", 5, week)[1], "Honest Week")
	t.eq("once a week", #Clans.Progress(clan, 3, "courier", 50, week), 0)
	t.eq("the next week starts at zero", Clans.Progress(clan, 3, "courier", 1, week * 2) and clan.Missions.courier, 1)
	Clans.Kick(clan, 3, 2, 20)
	Clans.Kick(clan, 3, 4, 20)
	t.ok("the last one closes the clan", Clans.Leave(clan, 3, 20).Closed)
	for _ = 1, 200 do
		Clans.Receive(Clans.Found("x", "Aaa", "AA", nil, nil, 1, "A", 0), 1, 1, 0, "z")
	end
	t.ok("the history has an end", #clan.Log <= Rules.Clan.Log)

	-- Heist ----------------------------------------------------------------------------------------
	local rng = Random.new(7)
	local function luck(): number
		return rng:NextNumber()
	end
	local bank = Heist.New("bank")
	t.ok("open for business", Heist.Start(bank, 1, {}, 0, luck).Ok)
	t.eq("a second crew is told before paying", Heist.Start(bank, 2, {}, 1, luck).Why, "Busy")
	t.eq("nine different tiles", #bank.Tiles, 9)
	local function right(): number
		return table.find(bank.Tiles, bank.Target) :: number
	end
	t.eq("a stranger cannot press", Heist.Pick(bank, 2, 1, right(), luck).Why, "State")
	local wrong = Heist.Pick(bank, 1, 1, right() % 9 + 1, luck)
	t.ok("a mistake calls the police", wrong.Alert and wrong.Right == false)
	t.eq("the second mistake does not call again", Heist.Pick(bank, 1, 1, right() % 9 + 1, luck).Alert, false)
	t.eq("and never blocks", bank.State .. bank.Round, "Symbols1")
	for round = 1, 4 do
		t.ok("symbol " .. round, Heist.Pick(bank, 1, round, right(), luck).Right)
	end
	t.eq("the colours", bank.State, "Colours")
	t.eq("alone it is longer", #bank.Steps, Rules.Heists.bank.Solo)
	t.eq("and all on one screen", #Heist.View(bank, "A").Shown, Rules.Heists.bank.Solo)
	Heist.Press(bank, 1, "A", bank.Steps[1].Colour, 20)
	local other = if bank.Steps[2].Colour == "Pink" then "Cyan" else "Pink"
	Heist.Press(bank, 1, "A", other, 20)
	t.eq("a wrong colour starts over", bank.Step, 1)
	for _, step in bank.Steps do
		Heist.Press(bank, 1, "A", step.Colour, 30)
	end
	t.eq("the wheel turns", bank.State, "Wheel")
	t.eq("nothing to take yet", Heist.Claim(bank, 1, "a").Why, "State")
	t.eq("the vault opens", Heist.Tick(bank, 38), "Open")
	t.ok("a compartment", Heist.Claim(bank, 1, "a").Ok)
	t.eq("each one once", Heist.Claim(bank, 2, "a").Why, "Done")
	t.ok("somebody else may take the next", Heist.Claim(bank, 2, "b").Ok)
	t.eq("time is up", Heist.Tick(bank, 38 + 240), "Cooldown")
	t.eq("closed", Heist.Start(bank, 1, {}, 300, luck).Why, "Cooldown")
	t.eq("the reset", Heist.Tick(bank, 38 + 240 + 900), "Available")
	local again = Heist.Start(bank, 1, { 2 }, 2000, luck)
	t.eq("a new number", again.Id, "bank-2")
	for round = 1, 4 do
		Heist.Pick(bank, 2, round, right(), luck)
	end
	t.eq("a crew has fewer steps", #bank.Steps, Rules.Heists.bank.Crew)
	local a, b = Heist.View(bank, "A"), Heist.View(bank, "B")
	t.eq("each panel shows the other half", #a.Shown + #b.Shown, #bank.Steps)
	local clash = false
	for _, step in a.Shown do
		clash = clash or step.Panel == "A"
	end
	t.eq("never its own", clash, false)
	t.eq("the right colour on the wrong panel", Heist.Press(bank, 1, "B", bank.Steps[1].Colour, 2010).Right, false)
	Heist.Leave(bank, 2, 2010, luck)
	t.eq("a friend left: the solo version", #bank.Steps .. tostring(bank.Pair), Rules.Heists.bank.Solo .. "false")
	Heist.Leave(bank, 1, 2020, luck)
	t.eq("everybody left", bank.State .. bank.Why, "CooldownLeft")
	t.eq("a short wait then", Heist.Tick(bank, 2080), "Available")
	Heist.Start(bank, 1, {}, 3000, luck)
	t.ok("the police stop it", Heist.Stop(bank, 3010))
	t.eq("not twice", Heist.Stop(bank, 3011), false)
	Heist.Tick(bank, 9000)
	Heist.Start(bank, 1, {}, 9000, luck)
	t.eq("nobody blocks the bank for ever", Heist.Tick(bank, 9000 + 900), "Cooldown")

	-- Season ------------------------------------------------------------------------------------------
	local player = profile()
	player.Season01 = { XP = 300, Claimed = 2, Minutes = 0, City = true }
	local record = Season.Of(player)
	t.eq("old XP counts", record.XP, 300)
	t.eq("old rewards are claimed", Season.State(player, 2, "Free"), "Claimed")
	t.eq("levels from XP", Season.Level(Season.Need(7)) .. "/" .. Season.Level(Season.Need(7) - 1), "7/6")
	t.eq("fifty levels", Season.Level(1e9), 50)
	for level = 1, 50 do
		local free, premium = SeasonRewards.Get(level, "Free"), SeasonRewards.Get(level, "Premium")
		t.ok("level " .. level .. " has two rewards", free ~= nil and premium ~= nil and (free :: any).Amount > 0 and (premium :: any).Name ~= nil)
		if free and free.Id then
			t.ok("reward " .. free.Id .. " exists", Registry.ById[free.Id] ~= nil and Registry.ById[free.Id].State ~= "planned")
		end
		if premium then
			t.ok("premium gives no power", premium.Kind == "Look" or premium.Kind == "Ticket")
		end
	end
	local given = {}
	local function give(reward: any): (boolean, string?)
		table.insert(given, reward.Name)
		return true, nil
	end
	t.eq("a locked level", Season.Claim(player, 30, "Free", give, "s0").Why, "Locked")
	Season.Add(player, Season.Need(12) - record.XP)
	t.eq("premium needs the pass", Season.Claim(player, 3, "Premium", give, "s1").Why, "Premium")
	t.ok("a free one", Season.Claim(player, 3, "Free", give, "s2").Ok)
	t.eq("not a second time", Season.Claim(player, 3, "Free", give, "s3").Why, "Claimed")
	t.ok("a lost answer is repeated", Season.Claim(player, 3, "Free", give, "s2").Again and #given == 1)
	t.eq("a full bag keeps the reward open", Season.Claim(player, 4, "Free", function()
		return false, "Bag full."
	end, "s4").Why, "Full")
	t.eq("it is still there", Season.State(player, 4, "Free"), "Ready")
	t.eq("the rest at once", (Season.ClaimAll(player, give)), 9)
	player.Pass = { S1 = true }
	t.eq("a late pass opens the earlier levels once", (Season.ClaimAll(player, give)), 12)
	t.eq("nothing left", (Season.ClaimAll(player, give)), 0)
	player.SettlementLevel, player.Money = Rebirth.Ceiling(0), 100
	t.ok("a Rebirth", Rebirth.Commit(player, 0, 100, "r1", {}).Ok)
	t.eq("does not fill the pass again", (Season.ClaimAll(player, give)), 0)
	t.eq("and keeps its XP", Season.Level(Season.Of(player).XP), 12)
	local minutes = Season.Need(50) / 10
	t.note(string.format("season: %d XP for 50 levels, %.1f hours at 10 XP a minute, %.0f minutes a day over 7 weeks", Season.Need(50), minutes / 60, minutes / 49))
end
