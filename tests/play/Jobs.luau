--!nocheck
-- Play test of the day jobs without a parcel: fishing, crane, road service, taxi.
local Actions = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Actions"))

return function(kit)
	local ok, eq, note, until_, tool = kit.ok, kit.eq, kit.note, kit.until_, kit.tool
	local CollectionService = game:GetService("CollectionService")
	local Services = game:GetService("ServerScriptService").Server.Services
	local Rules = require(game:GetService("ReplicatedStorage").Shared.Rules)
	local Jobs = require(game:GetService("ServerScriptService").Server.Core.Jobs)
	local Data = require(Services.DataService)
	local Desks = require(Services.DeskService)
	local Travel = require(Services.TravelService)
	local HOME = kit.BASE + Vector3.new(0, 0, 900)

	return function(player)
		local data = Data.Get(player)
		local folder = Instance.new("Folder")
		folder.Name = "JobsFloor"
		folder.Parent = workspace
		local function client(...)
			return tool:InvokeClient(player, ...)
		end
		local function block(name, size, at, tag, title)
			local part = Instance.new("Part")
			part.Name, part.Anchored, part.Size, part.Position = name, true, size, HOME + at
			part:SetAttribute("Title", title)
			part.Parent = folder
			if tag then
				CollectionService:AddTag(part, tag)
			end
			return part
		end
		local function stand(part)
			Actions.Place(player.Character, CFrame.new(part.Position * Vector3.new(1, 0, 1) + Vector3.new(0, HOME.Y + 3.2, -4)))
			task.wait(0.45)
		end
		block("Floor", Vector3.new(1500, 2, 120), Vector3.new(500, -1, 0))
		local board = block("Board", Vector3.new(3, 5, 0.4), Vector3.new(0, 2.5, 0), "JobBoard")
		local pier = block("Pier", Vector3.new(2, 3, 1), Vector3.new(30, 1.5, 0), "FishingSpot", "Test Pier")
		local pier2 = block("PierTwo", Vector3.new(2, 3, 1), Vector3.new(60, 1.5, 0), "FishingSpot", "Second Pier")
		local crane = block("Crane", Vector3.new(3, 3, 1), Vector3.new(90, 1.5, 0), "CraneDesk", "Test Crane")
		for index = 1, 4 do
			block("Car" .. index, Vector3.new(6, 4, 3), Vector3.new(index * 210, 2, 20), "BrokenCar", "Car " .. index)
			block("Sign" .. index, Vector3.new(1, 7, 1), Vector3.new(index * 230 - 60, 3.5, -25), "TaxiStop", "Sign " .. index)
		end
		task.wait(0.5)
		local old = data.Jobs
		data.Jobs = { XP = Rules.Jobs.XP[6], Done = {} }
		Travel.Send(player, "City", "Solo", { Ok = true, Go = "Enter", Mode = "Day", Role = "Citizen", Squad = 1 })
		ok("in the city by day", until_(4, function() return player:GetAttribute("Location") == "City" and workspace:GetAttribute("CityMode") == "Day" end))
		stand(board)
		Desks.Open(player, "Jobs", board)
		task.wait(0.3)
		local seen = client("desk", "nothing")
		for _, job in Rules.Jobs.List do
			ok("the board offers " .. job.Name, seen.Texts:find(job.Name, 1, true), seen.Texts)
		end
		client("closeDesk")

		-- fishing: the pier hands out the contract itself
		stand(pier)
		Desks.Work(player, pier, "fishing")
		local run = Desks.Contract(player)
		ok("a fishing trip starts at the pier", run and run.Contract.Job == "fishing")
		if run then
			task.wait(0.3)
			local card = client("card", "FuseBox")
			ok("the pulse card opens", card.Open, card.Texts)
			ok("and says that nothing bites yet", card.Texts:find("Waiting for a bite"), card.Texts)
			ok("the job card names the pier", client("card", "JobCard").Texts:find("Work at Test Pier"), client("card", "JobCard").Texts)
			client("act", "press", workspace:GetServerTimeNow())
			eq("pulling early does nothing", run.Contract.At, 1)
			ok("still waiting", run.Contract.Pulse ~= nil)
			local money = data.Money
			client("pull", false)
			task.wait(0.3)
			eq("a miss pays nothing", data.Money, money)
			ok("the next bite comes", until_(3, function() return run.Contract.Pulse ~= nil end))
			client("pull", true)
			ok("a catch pays", until_(2, function() return data.Money > money end), data.Money - money)
			eq("the second bite", run.Contract.At, 2)
			ok("the log has it", Jobs.Species(data) == 1)
			until_(3, function() return run.Contract.Pulse ~= nil end)
			stand(pier2)
			ok("walking away puts the rod down", until_(2, function() return not run.Fishing end))
			ok("the card closes", not client("card", "FuseBox").Open)
			Desks.Work(player, pier2, "fishing")
			ok("the trip goes on at another pier", run.Fishing and run.Places[run.Contract.Stops[run.Contract.At].Key] == pier2)
			client("act", "leave")
			ok("leaving stops it", until_(2, function() return not run.Fishing end))
			Desks.Work(player, crane, "crane")
			ok("one contract at a time", Desks.Contract(player) == run)
			client("act", "canceljob")
			ok("cancelled", until_(2, function() return Desks.Contract(player) == nil end))
		end

		-- crane: a miss dents the container
		stand(crane)
		Desks.Work(player, crane, "crane")
		run = Desks.Contract(player)
		ok("the crane starts", run and run.Contract.Job == "crane")
		if run then
			client("pull", false)
			ok("a dent", until_(2, function() return run.Contract.Damage > 0 end), run.Contract.Damage)
			until_(3, function() return run.Contract.Pulse ~= nil end)
			local money = data.Money
			client("pull", true)
			ok("less pay for a dent", until_(2, function() return data.Money > money end) and data.Money - money < run.Contract.Stops[1].Pay, data.Money - money)
			client("act", "canceljob")
			until_(2, function() return Desks.Contract(player) == nil end)
		end

		-- road service
		stand(board)
		Desks.Open(player, "Jobs", board)
		client("desk", "job", "mechanic")
		run = Desks.Contract(player)
		ok("road service", run and run.Contract.Job == "mechanic")
		if run then
			local contract = run.Contract
			local car = run.Places[contract.Stops[1].Key]
			ok("the card names the car", client("card", "JobCard").Texts:find("Repair: " .. car:GetAttribute("Title"), 1, true), client("card", "JobCard").Texts)
			stand(car)
			task.wait(math.max(0, 3 - (workspace:GetServerTimeNow() - contract.Since)))
			Desks.Work(player, car, "mechanic")
			seen = client("desk", "nothing")
			ok("the repair window opens", seen.Open and #seen.State.Parts == 4, seen.Texts)
			note("repair: " .. tostring(seen.Texts))
			local stop = contract.Stops[1]
			local right = table.find(stop.Choices, stop.Fault)
			local money = data.Money
			seen = client("desk", "part", right % 4 + 1)
			ok("a wrong part is marked", seen.Open and seen.Texts:find("not it"), seen.Texts)
			eq("and pays nothing", data.Money, money)
			seen = client("desk", "part", right)
			ok("the right one pays", data.Money > money and data.Money - money < stop.Pay, data.Money - money)
			ok("the window closes", not client("desk", "nothing").Open)
			eq("the next car", contract.At, 2)
			client("act", "canceljob")
			until_(2, function() return Desks.Contract(player) == nil end)
		end

		-- taxi
		stand(board)
		Desks.Open(player, "Jobs", board)
		client("desk", "job", "taxi")
		run = Desks.Contract(player)
		ok("a taxi shift", run and run.Contract.Job == "taxi")
		if run then
			local contract = run.Contract
			local stop = contract.Stops[1]
			local seat = Instance.new("VehicleSeat")
			seat.Anchored, seat.Size = true, Vector3.new(4, 1, 6)
			seat.CFrame = CFrame.new(HOME + Vector3.new(-40, 3, 0))
			seat.Parent = folder
			local pick, drop = run.Places[stop.Pick], run.Places[stop.Key]
			ok("the card names the customer", client("card", "JobCard").Texts:find("Customer at", 1, true), client("card", "JobCard").Texts)
			stand(pick)
			task.wait(1.5)
			ok("nobody gets into a taxi without a car", not contract.Loaded)
			seat:Sit(player.Character.Humanoid)
			until_(2, function() return player.Character.Humanoid.SeatPart == seat end)
			seat.CFrame = CFrame.new(drop.Position * Vector3.new(1, 0, 1) + Vector3.new(0, HOME.Y + 3, 8))
			task.wait(1.6)
			ok("nor at another sign", not contract.Loaded)
			seat.CFrame = CFrame.new(pick.Position * Vector3.new(1, 0, 1) + Vector3.new(0, HOME.Y + 3, 8))
			ok("the customer gets in", until_(4, function() return contract.Loaded end))
			local money = data.Money
			seat.CFrame = CFrame.new(drop.Position * Vector3.new(1, 0, 1) + Vector3.new(0, HOME.Y + 3, 8))
			ok("and pays at the other sign", until_(6, function() return data.Money > money end), data.Money - money)
			eq("the whole fare", data.Money - money, stop.Pay)
			player.Character.Humanoid.Sit = false
			task.wait(0.3)
			seat:Destroy()
			client("act", "canceljob")
			until_(2, function() return Desks.Contract(player) == nil end)
		end

		Travel.Send(player, "Motel")
		until_(3, function() return player:GetAttribute("Location") == "Motel" end)
		data.Jobs = old
		folder:Destroy()
	end
end
