--!strict
-- The rules of a raid on another base. The feature itself stays closed (Rules.Raid.Open = false).
return function(t: any)
	local Core = game:GetService("ServerScriptService").Server.Core
	local Shared = game:GetService("ReplicatedStorage").Shared
	local Raid = require(Core.Raid)
	local Build = require(Core.Build)
	local Counting = require(Core.Counting)
	local Migration = require(Core.Migration)
	local Kits = require(Shared.Kits)
	local Rules = require(Shared.Rules)
	local NOW = 1e6

	local function profile(level: number): any
		local data = { Money = 0, SettlementLevel = level, Rebirths = 0, Inventory = {}, Unlocked = {}, Base = {} } :: any
		Migration.Run(data)
		Build.Base(data)
		return data
	end
	local machine
	for _, kit in Kits.List do
		if kit.Station == "counting" and not machine then
			machine = kit
		end
	end

	t.eq("raids stay closed", Rules.Raid.Open, false)
	local owner, thief = profile(4), profile(4)
	owner.Base.Placed.a = { K = machine.Key, X = 1, Y = 1, R = 0, T = 0 }
	owner.Base.Placed.b = { K = machine.Key, X = 9, Y = 1, R = 0, T = 0 }
	owner.Dirty = 90000
	t.ok("one batch is counted", Counting.Start(owner, 4, "a", 60000, NOW, "r1").Ok)
	Counting.Tick(owner, 1e6, false, true)
	t.ok("one batch waits", Counting.Start(owner, 4, "b", 30000, NOW, "r2").Ok)
	owner.Money, owner.Bank = 5000, 70000

	-- fuses
	owner.Inventory = { FuseGreen = 2, FuseRare = 2, FuseEpic = 1 }
	t.eq("no fuse on nothing", Raid.Fuse(owner, 4, "zzz", "FuseGreen").Why, "Host")
	t.eq("only fuses", Raid.Fuse(owner, 4, "a", "Bandage").Why, "Host")
	t.eq("the level of the fuse", Raid.Fuse(owner, 4, "a", "FuseEpic").Why, "Level")
	t.eq("not during a raid", Raid.Fuse(owner, 4, "a", "FuseGreen", true).Why, "Raid")
	t.eq("a rare fuse", Raid.Fuse(owner, 4, "a", "FuseRare").Defense, 3)
	t.eq("a green one next to it", Raid.Fuse(owner, 4, "a", "FuseGreen").Defense, 4)
	t.eq("three sockets", Raid.Fuse(owner, 4, "a", "FuseGreen").Defense, 5)
	t.eq("then it is full", Raid.Fuse(owner, 4, "a", "FuseRare").Why, "Full")
	t.eq("every fuse is used once", owner.Inventory.FuseGreen, nil)
	t.eq("the rest stays", owner.Inventory.FuseRare, 1)

	-- who may be raided
	local view = { Night = true, OwnerHere = true, Land = 4, Busy = false }
	local function why(change: any, at: number?): string?
		local other = table.clone(view) :: any
		for key, value in change do
			other[key] = value
		end
		return Raid.CanStart(owner, other, at or NOW).Why
	end
	t.eq("never by Day", why({ Night = false }), "Day")
	t.eq("never while the owner is away", why({ OwnerHere = false }), "Offline")
	t.eq("never on level 1", why({ Land = 1 }), "New")
	t.eq("one raid at a time", why({ Busy = true }), "Busy")
	owner.Base.GrownAt = NOW - 600
	t.eq("not on a new base", why({}), "New")
	owner.Base.GrownAt = nil
	t.eq("nothing exposed, nothing to raid", Raid.CanStart(profile(4), view, NOW).Why, "Empty")

	-- a raid
	local before = select(1, Counting.Exposed(owner)) + select(2, Counting.Exposed(owner))
	local raid = Raid.Start(owner, 7, view, NOW).Raid
	thief.Inventory = { DecoderGreen = 2, DecoderRare = 1 }
	t.eq("the station is locked", Raid.Take(owner, raid, thief, "a", NOW, "t0").Why, "Locked")
	t.eq("a tool is needed", Raid.Begin(owner, raid, thief.Inventory, 7, "a", "Bandage", NOW).Why, "Item")
	t.ok("the decoder starts", Raid.Begin(owner, raid, thief.Inventory, 7, "a", "DecoderRare", NOW).Ok)
	t.eq("one at a time", Raid.Begin(owner, raid, thief.Inventory, 7, "a", "DecoderGreen", NOW).Why, "Busy")
	t.eq("twelve seconds", Raid.Finish(owner, raid, thief.Inventory, 7, NOW + 6).Why, "Early")
	Raid.Cancel(raid, 7)
	t.eq("a cancelled scan costs nothing", thief.Inventory.DecoderRare, 1)
	Raid.Begin(owner, raid, thief.Inventory, 7, "a", "DecoderRare", NOW + 10)
	t.eq("somebody else cannot finish it", Raid.Finish(owner, raid, thief.Inventory, 8, NOW + 22).Why, "Work")
	t.eq("5 - 3", Raid.Finish(owner, raid, thief.Inventory, 7, NOW + 22).Left, 2)
	t.eq("used up", thief.Inventory.DecoderRare, nil)
	for step = 1, 2 do
		Raid.Begin(owner, raid, thief.Inventory, 7, "a", "DecoderGreen", NOW + 12 * step + 20)
		Raid.Finish(owner, raid, thief.Inventory, 7, NOW + 12 * step + 32)
	end
	t.eq("mixed decoders add up", Raid.Left(owner, raid, "a"), 0)
	t.eq("the fuses stay in their sockets", Raid.Defense(owner, "a"), 5)
	local money, bank, level = owner.Money, owner.Bank, owner.SettlementLevel
	local took = Raid.Take(owner, raid, thief, "a", NOW + 60, "t1")
	t.ok("half of what lies there", took.Ok and took.Amount > 0, took.Amount)
	t.eq("the same request pays once", Raid.Take(owner, raid, thief, "a", NOW + 60, "t1").Again, true)
	t.eq("and the station gives once", Raid.Take(owner, raid, thief, "a", NOW + 60, "t2").Why, "Taken")
	local free = Raid.Take(owner, raid, thief, "b", NOW + 61, "t3")
	t.ok("a station without fuses is open", free.Ok, free.Why)
	t.eq("it is Dirty Cash now", thief.Dirty, took.Amount + free.Amount)
	t.eq("nothing appears from nowhere", before, select(1, Counting.Exposed(owner)) + select(2, Counting.Exposed(owner)) + thief.Dirty)
	t.eq("clean cash is untouched", owner.Money, money)
	t.eq("the bank is untouched", owner.Bank, bank)
	t.eq("the title is untouched", owner.SettlementLevel, level)
	t.ok("the buildings stand", owner.Base.Placed.a ~= nil and owner.Base.Placed.b ~= nil)

	-- afterwards
	local closed = Raid.Close(owner, raid, NOW + 100)
	t.eq("the owner sees the loss", closed.Lost, took.Amount + free.Amount)
	t.eq("closed once", Raid.Close(owner, raid, NOW + 500).At, NOW + 100)
	t.eq("nothing more", Raid.Take(owner, raid, thief, "b", NOW + 101, "t4").Why, "Over")
	owner.Dirty = 50000
	t.eq("protected for a while", why({}, NOW + 200), "Recent")
	t.eq("and not for ever", why({}, NOW + 100 + Rules.Build.RecentRaidMinutes * 60), nil)
	local late = Raid.Start(owner, 7, view, NOW + 1e5).Raid
	t.eq("a raid ends by itself", Raid.Take(owner, late, thief, "b", NOW + 1e5 + Rules.Raid.Seconds, "t5").Why, "Over")
end
