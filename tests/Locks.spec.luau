--!strict
local Locks = require(game:GetService("ServerScriptService").Server.Core.Locks)

return function(t: any)
	local bag: { [string]: number } = { MiniDrill = 1, SS383 = 1 }
	local function take(id: string): boolean
		if (bag[id] or 0) < 1 then
			return false
		end
		bag[id] -= 1
		return true
	end
	local drill = { Items = { "MiniDrill" }, Name = "Mini Drill", Seconds = 8 }
	local one, two = Locks.New(drill), Locks.New(drill)
	t.ok("start", (Locks.Begin(one, bag, 7, 0)))
	t.eq("one drill cannot start a second safe", select(2, Locks.Begin(two, bag, 7, 0)), "Missing")
	t.eq("another player waits", select(2, Locks.Begin(one, { MiniDrill = 1 }, 8, 0)), "Busy")
	t.eq("nobody else can finish it", select(2, Locks.Finish(one, 8, 9, take)), "NotYours")
	t.eq("not before the time", select(2, Locks.Finish(one, 7, 5, take)), "TooSoon")
	Locks.Cancel(one, 7)
	t.eq("cancel gives the drill back", bag.MiniDrill, 1)
	t.eq("nothing stays reserved", Locks.Reserved(7, "MiniDrill"), 0)
	t.ok("start again", (Locks.Begin(one, bag, 7, 20)))
	t.ok("finish", (Locks.Finish(one, 7, 28, take)))
	t.eq("one drill used", bag.MiniDrill, 0)
	t.eq("finishing twice does nothing", select(2, Locks.Finish(one, 7, 30, take)), "Open")
	t.eq("an open safe takes no drill", select(2, Locks.Begin(one, { MiniDrill = 5 }, 7, 40)), "Open")
	t.eq("second safe needs its own drill", select(2, Locks.Begin(two, bag, 7, 40)), "Missing")
	bag.MiniDrill = 1
	Locks.Begin(two, bag, 7, 50)
	bag.MiniDrill = 0
	t.eq("drill lost while drilling", select(2, Locks.Finish(two, 7, 60, take)), "Missing")
	t.eq("safe stays closed", two.Open, false)
	Locks.Reset(one)
	t.eq("reset closes it", one.Open, false)
end
