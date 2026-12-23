--!strict
-- The jobs without a parcel: taxi, road service, fishing and the harbor crane.
local Shared = game:GetService("ReplicatedStorage").Shared
local Rules = require(Shared.Rules)
local Jobs = require(game:GetService("ServerScriptService").Server.Core.Jobs)

return function(t: any)
	local rng = Random.new(5)
	local function random()
		return rng:NextNumber()
	end
	local function worker(level: number): any
		return { Money = 0, Rebirths = 0, Jobs = { XP = Rules.Jobs.XP[level], Done = {} } }
	end
	local points = {}
	for index = 1, 9 do
		points[index] = { Key = "s" .. index, Position = Vector3.new(index * 150, 0, (index % 3) * 120) }
	end
	local ways = { Ride = 0, Fix = 0, Timing = 0 }
	for _, job in Rules.Jobs.List do
		if job.Way then
			ways[job.Way] += 1
			t.ok(job.Id .. " has its words", job.Way == "Ride" or job.Prompt)
			t.ok(job.Id .. " has the words of its pulse", job.Way ~= "Timing" or (job.Words and job.Button and job.Idle and job.Wait and job.Least))
		end
	end
	t.ok("every kind is there", ways.Ride == 1 and ways.Fix == 1 and ways.Timing == 2)

	-- Taxi -----------------------------------------------------------------------------------------------
	local driver = worker(3)
	t.eq("level", Jobs.Take(worker(1), "taxi", "Day", Vector3.zero, points, 0, random).Why, "Level")
	t.eq("one sign is no route", Jobs.Take(driver, "taxi", "Day", Vector3.zero, { points[1] }, 0, random).Why, "Points")
	local ride = Jobs.Take(driver, "taxi", "Day", Vector3.zero, points, 0, random).Contract
	t.eq("four customers", #ride.Stops, 4)
	for _, stop in ride.Stops do
		t.ok("another sign to get out", stop.Pick ~= stop.Key)
		t.ok("a real drive", stop.Distance >= Jobs.ById.taxi.MinDistance)
	end
	local first = ride.Stops[1]
	t.eq("nobody waits at the wrong sign", Jobs.Board(ride, "nowhere", 10).Why, "Stop")
	t.eq("no fare without a customer", Jobs.Deliver(driver, ride, first.Key, 10).Why, "Empty")
	t.ok("the customer gets in", Jobs.Board(ride, first.Pick, 10).Ok)
	t.eq("once", Jobs.Board(ride, first.Pick, 11).Why, "Loaded")
	t.eq("teleport", Jobs.Deliver(driver, ride, first.Key, 10.2).Why, "Fast")
	t.eq("wrong sign", Jobs.Deliver(driver, ride, first.Pick, 60).Why, "Stop")
	local paid = Jobs.Deliver(driver, ride, first.Key, 60)
	t.ok("fare", paid.Ok and paid.Pay == first.Pay and driver.Money == paid.Pay)
	t.eq("paid once", Jobs.Deliver(driver, ride, first.Key, 99).Why, "Empty")

	-- Road service -----------------------------------------------------------------------------------------
	local fixer = worker(4)
	local fix = Jobs.Take(fixer, "mechanic", "Day", Vector3.zero, points, 0, random).Contract
	t.eq("three cars", #fix.Stops, 3)
	t.ok("three different ones", fix.Stops[1].Key ~= fix.Stops[2].Key and fix.Stops[2].Key ~= fix.Stops[3].Key and fix.Stops[1].Key ~= fix.Stops[3].Key)
	local car = fix.Stops[1]
	t.eq("look first", Jobs.Repair(fixer, fix, car.Key, 1, 60).Why, "Stop")
	t.eq("not this car", Jobs.Inspect(fix, fix.Stops[2].Key, random).Why, "Stop")
	local look = Jobs.Inspect(fix, car.Key, random)
	t.eq("four parts", #look.Parts, 4)
	t.eq("the same car says the same", Jobs.Inspect(fix, car.Key, random).Text, look.Text)
	local right = 0
	for _, fault in Rules.Jobs.Faults do
		if fault.Text == look.Text then
			right = table.find(look.Parts, fault.Part) or 0
		end
	end
	t.ok("one of them helps", right > 0)
	local wrong = right % 4 + 1
	t.eq("wrong part", Jobs.Repair(fixer, fix, car.Key, wrong, 60).Why, "Wrong")
	t.eq("not a second time", Jobs.Repair(fixer, fix, car.Key, wrong, 60).Why, "Choice")
	t.eq("it is marked", Jobs.Inspect(fix, car.Key, random).Tried[wrong], true)
	for _, bad in { 0, 5, 1.5, "1", {} } :: { any } do
		t.eq("no such part", Jobs.Repair(fixer, fix, car.Key, bad, 60).Why, "Choice")
	end
	t.eq("nothing paid yet", fixer.Money, 0)
	paid = Jobs.Repair(fixer, fix, car.Key, right, 60)
	t.eq("less pay for the wrong part", paid.Pay, math.floor(car.Pay * (1 - Rules.Jobs.Wrong)))
	t.eq("the next car starts clean", fix.Damage, 0)
	t.eq("this one is done", Jobs.Inspect(fix, car.Key, random).Why, "Stop")

	-- Fishing ------------------------------------------------------------------------------------------------
	local angler = worker(1)
	local trip = Jobs.Take(angler, "fishing", "Day", points[4].Position, points, 0, random).Contract
	t.eq("five bites", #trip.Stops, 5)
	t.eq("at the pier somebody stands on", trip.Stops[5].Key, "s4")
	t.eq("no pulse, no fish", Jobs.Pull(angler, trip, 5, 5, random).Why, "Closed")
	local pulse = Jobs.Cast(trip, 100, random)
	t.ok("the bite takes a while", pulse.From >= 106 and pulse.From <= 110)
	t.eq("too early", Jobs.Pull(angler, trip, 103, 103, random).Why, "Early")
	local green = pulse.From + pulse.Zone * pulse.Period
	t.eq("a clock from the future does not help", Jobs.Pull(angler, trip, green, 103, random).Why, "Early")
	t.eq("beside the green", Jobs.Pull(angler, trip, green + pulse.Period / 2, green + pulse.Period / 2, random).Why, "Miss")
	t.eq("one press per pulse", Jobs.Pull(angler, trip, green + pulse.Period, green + pulse.Period, random).Why, "Closed")
	t.eq("a fish that got away costs nothing", trip.Damage, 0)
	local clock = 200
	for index = 1, 5 do
		pulse = Jobs.Cast(trip, clock, random)
		green = pulse.From + pulse.Zone * pulse.Period
		local catch = Jobs.Pull(angler, trip, green, green + 0.1, random)
		t.ok("catch " .. index, catch.Ok and catch.Fish and table.find(Rules.Jobs.Fish, catch.Fish))
		t.eq("the last one ends the trip", catch.Done, index == 5)
		clock = green + 1
	end
	t.eq("all of them paid", angler.Money, trip.Paid)
	t.ok("the log knows them", Jobs.Species(angler) >= 1 and Jobs.Species(angler) <= 5)
	t.eq("the trip is over", Jobs.Cast(trip, clock, random).Ok, false)
	-- how long it takes to see every fish
	local all, trips = worker(1), 0
	while Jobs.Species(all) < #Rules.Jobs.Fish and trips < 500 do
		trips += 1
		local c = Jobs.Take(all, "fishing", "Day", points[1].Position, points, 0, random).Contract
		clock = 0
		while c.Stops[c.At] do
			local p = Jobs.Cast(c, clock, random)
			clock = p.From + p.Zone * p.Period
			Jobs.Pull(all, c, clock, clock, random)
		end
	end
	t.note(string.format("fishing log complete after %d trips of five", trips))
	t.ok("every fish can be caught", trips < 100)

	-- Crane --------------------------------------------------------------------------------------------------
	local operator = worker(5)
	local lift = Jobs.Take(operator, "crane", "Day", points[2].Position, points, 0, random).Contract
	pulse = Jobs.Cast(lift, 0, random)
	green = pulse.From + pulse.Zone * pulse.Period
	t.eq("a dent", Jobs.Pull(operator, lift, green + 0.8, green + 0.8, random).Why, "Miss")
	pulse = Jobs.Cast(lift, 20, random)
	green = pulse.From + pulse.Zone * pulse.Period
	paid = Jobs.Pull(operator, lift, green, green, random)
	t.eq("costs a bit", paid.Pay, math.floor(lift.Stops[1].Pay * (1 - Rules.Jobs.Wrong)))
	t.eq("no fish in the harbor", paid.Fish, nil)
	t.eq("a parcel job has no pulse", Jobs.Cast(Jobs.Take(operator, "courier", "Day", Vector3.zero, points, 0, random).Contract, 0, random).Ok, false)
end
