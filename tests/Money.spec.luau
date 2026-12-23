--!strict
local Shared = game:GetService("ReplicatedStorage").Shared
local Rules = require(Shared.Rules)
local Core = game:GetService("ServerScriptService").Server.Core
local Build = require(Core.Build)
local Counting = require(Core.Counting)
local Wallet = require(Core.Wallet)
local Migration = require(Core.Migration)

return function(t: any)
	local function profile(level: number): any
		local data = { Money = 0, SettlementLevel = level, Rebirths = 0, Inventory = {}, Unlocked = {}, Base = {} } :: any
		Migration.Run(data)
		Build.Base(data)
		return data
	end
	local NOW = 1e6
	local data = profile(4)
	-- cash items are Dirty Cash; breaking a bundle keeps the change
	data.Inventory.SS567 = 2
	data.Inventory.SS566 = 1
	t.eq("cash in the bag", Wallet.Dirty(data), 5250)
	t.ok("take 3000", Wallet.TakeDirty(data, 3000))
	t.eq("change stays", Wallet.Dirty(data), 2250)
	t.eq("not more than there is", Wallet.TakeDirty(data, 2251), false)

	-- motel: 25,000 in 15 minutes at 35 percent
	data = profile(0)
	data.Dirty = 60000
	t.eq("over the cap", Counting.Start(data, 0, "Motel", 25001, NOW, "c0").Why, "Cap")
	local quote = Counting.Start(data, 0, "Motel", 25000, NOW, "c1")
	t.eq("fee", quote.Fee, 8750)
	t.eq("time", quote.Seconds, 900)
	Counting.Start(data, 0, "Motel", 25000, NOW, "c1")
	t.eq("same request takes the cash once", data.Dirty, 35000)
	t.eq("one batch at a time", Counting.Start(data, 0, "Motel", 1000, NOW, "c2").Why, "Running")
	Counting.Tick(data, 899, true, false)
	t.eq("not finished", Counting.Collect(data, "Motel", "c3").Why, "Empty")
	Counting.Tick(data, 100, false, true)
	t.eq("away from the motel nothing is counted", data.Counting[1].L, 1)
	Counting.Tick(data, 1, true, false)
	t.eq("paid", Counting.Collect(data, "Motel", "c4").Pay, 16250)
	Counting.Collect(data, "Motel", "c4")
	Counting.Collect(data, "Motel", "c5")
	t.eq("collected once", data.Money, 16250)

	-- the 500,000 example of the plan: level 4, 18 percent
	data = profile(4)
	data.Dirty = 1e6
	data.Stash.SS569 = 1
	local desk = Build.Place(data, 4, "counting2", 12, 6, 0, 0, "d").Key
	t.eq("level 4", Counting.Quote(data, 4, desk, 500000, NOW).Pay, 410000)
	t.eq("a small amount is quicker", Counting.Quote(data, 4, desk, 60000, NOW).Seconds, 360)
	t.eq("but never instant", Counting.Quote(data, 4, desk, 1, NOW).Seconds, 120)
	t.eq("Dirty Cash is not touched by a quote", data.Dirty, 1e6)
	-- a later stage of land does not help an old machine
	t.eq("the machine limits the level", (Counting.Station(data, 10, desk, NOW) :: any).Level, 4)
	for _, id in { "SS572", "SS573", "SS574", "SS575" } do
		data.Stash[id] = 1
		t.ok("module " .. id, Build.Install(data, 10, desk, id, NOW).Ok)
	end
	local station = Counting.Station(data, 4, desk, NOW) :: any
	t.eq("capacity module", station.Cap, 900000)
	t.ok("efficiency module", math.abs(station.Fee - 0.17) < 1e-9)
	t.eq("speed module", station.Seconds, 3060)
	Counting.Start(data, 4, desk, 600000, NOW, "e1")
	t.ok("storage module: a second batch", Counting.Start(data, 4, desk, 300000, NOW, "e2").Ok)
	t.eq("no third", Counting.Start(data, 4, desk, 1000, NOW, "e3").Why, "Running")
	Counting.Tick(data, 2040, false, true)
	local waiting, counted = Counting.Exposed(data)
	t.eq("unprocessed", waiting, 300000)
	t.eq("counted", counted, 498000)
	t.eq("a station with cash cannot be stored away", Build.Store(data, desk).Why, "InUse")
	-- a raid takes a share of what lies there, nothing else
	local taken = Counting.Rob(data, desk, 0.5)
	t.eq("half of both", taken, 249000 + 150000)
	Counting.Tick(data, 1e5, false, true)
	local pay = Counting.Collect(data, desk, "e4").Pay
	t.eq("the owner keeps the rest", pay, 249000 + 124500)
	t.ok("no money appeared", taken + pay <= 900000)

	-- higher stations are faster for the same amount, and cheaper
	local rate, fee = 0, 1
	for index, cap in Rules.Counting.Cap do
		local this = cap / Rules.Counting.Minutes[index]
		t.ok("station " .. (index - 1) .. " is faster than the one before", this > rate)
		t.ok("station " .. (index - 1) .. " costs less", Rules.Counting.Fee[index] < fee)
		rate, fee = this, Rules.Counting.Fee[index]
	end

	-- bank
	data = profile(1)
	data.Money = 1000
	t.eq("no account", Wallet.Deposit(data, 10, NOW, "b0").Why, "Account")
	t.eq("closed at night", Wallet.Open(data, "Night").Why, "Mode")
	t.ok("opened by day", Wallet.Open(data, "Day").Ok)
	t.eq("one account", Wallet.Open(data, "Day").Why, "Owned")
	for _, bad in { -5, 0, 0 / 0, math.huge, "10" } :: { any } do
		t.ok("refused: " .. tostring(bad), not Wallet.Deposit(data, bad, NOW, "b" .. tostring(bad)).Ok)
	end
	Wallet.Deposit(data, 600.9, NOW, "b1")
	Wallet.Deposit(data, 600.9, NOW, "b1")
	t.eq("deposited once", data.Bank, 600)
	t.eq("more than there is", Wallet.Deposit(data, 500, NOW, "b2").Why, "Money")
	Wallet.Withdraw(data, 100, NOW, "b3")
	t.eq("nothing lost", data.Money + data.Bank, 1000)
	t.eq("history", #data.BankLog, 2)
	data.Dirty = 500
	t.eq("Dirty Cash never enters the account", Wallet.Deposit(data, 501, NOW, "b4").Why, "Money")
end
