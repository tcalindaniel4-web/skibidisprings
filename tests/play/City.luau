--!nocheck
-- Play test of the real city map: only in a private copy that contains the model SkibidiSpringsV37; skipped otherwise.
-- It stands at every place of CityAnchors, walks there, and plays the first loop: job, bank, night, shop, buyer, heist.
local CollectionService = game:GetService("CollectionService")
local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")

return function(kit)
	local ok, eq, note, until_, tool = kit.ok, kit.eq, kit.note, kit.until_, kit.tool
	local Services = game.ServerScriptService.Server.Services
	local Data = require(Services.DataService)
	local Items = require(Services.WorldItemService)
	local Loot = require(Services.LootService)
	local Travel = require(Services.TravelService)
	local Alarm = require(Services.AlarmService)
	local Desks = require(Services.DeskService)
	local Death = require(Services.DeathService)
	local Heist = require(Services.HeistService)
	local City = require(Services.CityService)
	local Rules = require(RS.Shared.Rules)

	local ONFOOT = OverlapParams.new()
	ONFOOT.RespectCanCollide = true

	return function(player)
		local map = workspace:FindFirstChild(City.MapName, true)
		if not map then
			note("city skipped: this place has no city map")
			return
		end
		local data = Data.Get(player)
		local anchors = map.CityAnchors
		local function client(...)
			return tool:InvokeClient(player, ...)
		end
		-- a spot on the floor in front of an anchor where a person fits
		local function spot(part, near)
			local facing = if part:HasTag("HeistBox") or part:GetAttribute("LootKind") then -part.CFrame.UpVector else part.CFrame.LookVector
			facing = (facing * Vector3.new(1, 0, 1)).Unit
			local params = RaycastParams.new()
			params.RespectCanCollide = true
			params.FilterDescendantsInstances = { player.Character }
			for away = near or 3, 6.5, 0.5 do
				for _, side in { 0, 1, -1, 2, -2 } do
					local at = part.Position + facing * away + facing:Cross(Vector3.yAxis) * side
					local hit = workspace:Raycast(at + Vector3.new(0, 2, 0), Vector3.new(0, -9, 0), params)
					if hit then
						ONFOOT.FilterDescendantsInstances = { player.Character }
						if #workspace:GetPartBoundsInBox(CFrame.new(hit.Position + Vector3.new(0, 2.9, 0)), Vector3.new(1.8, 4.8, 1.8), ONFOOT) == 0 then
							return hit.Position, away
						end
					end
				end
			end
			return nil
		end
		local function stand(part, near)
			local at = spot(part, near)
			if not at then
				return false
			end
			local look = Vector3.new(part.Position.X, at.Y + 3.05, part.Position.Z)
			player.Character:PivotTo(CFrame.lookAt(at + Vector3.new(0, 3.05, 0), look))
			task.wait(0.4)
			return true
		end
		local function one(tag, key, value)
			for _, part in CollectionService:GetTagged(tag) do
				if part:IsDescendantOf(map) and (key == nil or part:GetAttribute(key) == value) then
					return part
				end
			end
			return nil
		end

		-- every place ------------------------------------------------------------------
		local c = City.Counts
		note(string.format("city: %d doors, %d containers (%d left out), %d alarms, %d zones, %d arrivals", c.Doors or 0, c.Containers or 0, c["Left out"] or 0, c.Alarms or 0, c.Zones or 0, c.Arrivals or 0))
		ok("doors", (c.Doors or 0) > 50, c.Doors)
		ok("containers", (c.Containers or 0) > 150, c.Containers)
		eq("alarms of the shops", c.Alarms, if Rules.City.Homes then 25 else 16)
		local spots, bad = {}, {}
		for _, part in anchors:GetChildren() do
			if part:IsA("BasePart") and (#part:GetTags() > 0 or part.Name == "ExitGate") and not part:HasTag("AlarmZone") and not part:HasTag("AimPrompt") then
				local at = spot(part)
				if at then
					table.insert(spots, { Part = part, At = at })
				else
					table.insert(bad, part.Name .. " " .. tostring(part:GetAttribute("Title") or part:GetAttribute("Building") or ""))
				end
			end
		end
		note(#spots .. " places with room for a person")
		ok("a person fits at every place", #bad == 0, table.concat(bad, ", "))

		-- walking there: closed doors count as open, a player pushes or forces them
		local parts = {}
		for _, door in City.Doors do
			for _, leaf in door.Leaves do
				for _, part in leaf:GetDescendants() do
					if part:IsA("BasePart") and part.CanCollide then
						table.insert(parts, part)
						part.CanCollide = false
					end
				end
			end
		end
		for _, part in CollectionService:GetTagged("HeistVault") do
			for _, each in part:GetDescendants() do
				if each:IsA("BasePart") and each.CanCollide then
					table.insert(parts, each)
					each.CanCollide = false
				end
			end
		end
		task.wait(3)
		player:SetAttribute("Role", "Civil")
		local start = Travel.Arrivals.City(player).Position
		local lost, reached, longest = {}, 0, 0
		for _, goal in spots do
			local path = PathfindingService:CreatePath({ AgentRadius = 1.1, AgentHeight = 4.8, AgentCanJump = true, AgentCanClimb = false, WaypointSpacing = 12 })
			local good, err = pcall(path.ComputeAsync, path, start, goal.At + Vector3.new(0, 1, 0))
			if good and path.Status == Enum.PathStatus.Success then
				reached += 1
				local points, length = path:GetWaypoints(), 0
				for index = 2, #points do
					length += (points[index].Position - points[index - 1].Position).Magnitude
				end
				longest = math.max(longest, length)
			else
				table.insert(lost, goal.Part.Name .. " " .. tostring(goal.Part:GetAttribute("Title") or goal.Part:GetAttribute("Building") or goal.Part:GetAttribute("Side") or "") .. string.format(" (%d %d %d)", goal.At.X, goal.At.Y, goal.At.Z) .. (if good then "" else " " .. tostring(err)))
			end
		end
		for _, part in parts do
			part.CanCollide = true
		end
		note(string.format("%d of %d places reached on foot from a checkpoint, the longest way is %d studs", reached, #spots, longest))
		ok("every place can be walked to", #lost == 0, table.concat(lost, "; "))
		if workspace:GetAttribute("CityOnly") == "places" then
			return
		end

		-- the day ------------------------------------------------------------------------
		local function go(mode, role)
			if player:GetAttribute("Location") == "City" then
				Travel.Send(player, "Motel")
				until_(3, function() return player:GetAttribute("Location") == "Motel" end)
			end
			Travel.Send(player, "City", "Solo", { Ok = true, Go = "Enter", Mode = mode, Role = role, Squad = 1 })
			until_(3, function() return player:GetAttribute("Location") == "City" and player:GetAttribute("Role") == role end)
			task.wait(0.8)
		end
		go("Day", "Civil")
		local near = math.huge
		for _, gate in anchors:GetChildren() do
			if gate.Name == "ExitGate" then
				near = math.min(near, (gate.Position - player.Character:GetPivot().Position).Magnitude)
			end
		end
		ok("the trip ends at a checkpoint", near < 160, near)
		local function door(property, lock)
			for _, each in City.Doors do
				if (property == nil or each.Property == property) and each.Place.Lock == lock then
					return each
				end
			end
			return nil
		end
		local function atDoor(each)
			local leaf = each.Leaves[1]:GetPivot()
			for _, side in { 1, -1 } do
				local at = each.At + leaf.UpVector * side * 3.2 -- the file has Z up: its Y axis points through the door
				player.Character:PivotTo(CFrame.new(at))
				task.wait(0.3)
			end
		end
		local shop = door("Six Seven Mart", "none") or door(nil, "none")
		local shut = shop.Leaves[1]:GetPivot()
		atDoor(shop)
		ok("the shop door opens", City.UseDoor(player, shop))
		ok("the leaf swings", until_(2, function() return math.abs(shop.Leaves[1]:GetPivot().LookVector:Dot(shut.LookVector)) < 0.5 or (shop.Leaves[1]:GetPivot().Position - shut.Position).Magnitude > 1 or shop.Leaves[1]:GetPivot().RightVector:Dot(shut.RightVector) < 0.5 end))
		player.Character:PivotTo(CFrame.new(start))
		ok("and shuts behind the customer", until_(12, function() return not shop.IsOpen end))
		local staff = door("Six Seven Mart", "key") or door(nil, "key")
		atDoor(staff)
		eq("staff doors stay shut by day", City.UseDoor(player, staff), false)

		local before = { Money = data.Money, Bank = data.Bank or 0 }
		ok("at the job board", stand(one("JobBoard")))
		Desks.Open(player, "Jobs", one("JobBoard"))
		task.wait(0.3)
		client("desk", "job", "courier")
		local contract = Desks.Contract(player)
		ok("a courier contract", contract ~= nil)
		if contract then
			local slot = ((player.UserId % 5) - 2) * 1.8
			local from = contract.From
			local at = from.CFrame * CFrame.new(slot, 0, -3.4)
			player.Character:PivotTo(CFrame.lookAt(at.Position + Vector3.new(0, 0.6, 0), from.CFrame * Vector3.new(slot, 0.6, 0)))
			task.wait(0.6)
			Items.Use(player, contract.Parcel)
			ok("the parcel comes off the depot counter", until_(4, function() return Items.Held(player) ~= nil and contract.Contract.Loaded end))
			local place = contract.Places[contract.Contract.Stops[1].Key]
			ok("room at the door", stand(place))
			task.wait(math.max(0.3, contract.Contract.Stops[1].Distance / Rules.Jobs.MaxSpeed))
			local money = data.Money
			Desks.Deliver(player, place)
			ok("the delivery pays", data.Money > money, data.Money - money)
			note(string.format("one parcel to %s: %d studs, $%d", tostring(place:GetAttribute("Title")), contract.Contract.Stops[1].Distance, data.Money - money))
			client("act", "canceljob")
			until_(2, function() return Desks.Contract(player) == nil end)
		end
		for _, part in CollectionService:GetTagged("BankDesk") do
			ok("at a bank counter", stand(part))
			Desks.Open(player, "Bank", part)
			local seen = client("desk", "open")
			ok("the bank window opens", seen.Open, string.format("%s %.1f studs, %s", tostring(player:GetAttribute("Location")), (player.Character:GetPivot().Position - part.Position).Magnitude, tostring(player.Character.Humanoid.SeatPart)))
			client("closeDesk")
		end
		data.Money = math.max(data.Money, 500)
		stand(one("Atm"))
		Desks.Open(player, "Bank", one("Atm"))
		local had = data.Bank or 0
		client("desk", "deposit", 300, "city-1")
		eq("a deposit at the machine", (data.Bank or 0) - had, 300)
		client("closeDesk")

		-- the officer ----------------------------------------------------------------------
		go("Night", "Police")
		local desk = one("PoliceDesk")
		ok("an officer arrives in the station", (player.Character:GetPivot().Position - desk.Position).Magnitude < 60, (player.Character:GetPivot().Position - desk.Position).Magnitude)
		local inner = door("Skibidi PD", "keycard") or door("Skibidi PD", "staff")
		if inner then
			atDoor(inner)
			ok("the station opens for its officers", City.UseDoor(player, inner))
		end

		-- the night -------------------------------------------------------------------------
		go("Night", "Criminal")
		local stalls = 0
		for _, stall in CollectionService:GetTagged("NightVendor") do
			stalls += if stall:IsDescendantOf(workspace) then 1 else 0
		end
		ok("the night stalls are open", stalls >= 1, stalls)
		local forced = 0
		for _, each in City.Doors do
			if each.Place.Lock == "key" and not each.Place.Major and forced < 1 then
				atDoor(each)
				if each.Prompt.HoldDuration >= 2 and City.UseDoor(player, each) then
					forced += 1
					eq("the lock is broken", each.Forced, true)
					eq("a broken door does not close", City.UseDoor(player, each), false)
				end
			end
		end
		eq("a back door is forced", forced, 1)
		-- a drawer of a shop
		local searched = nil
		for _, box in City.Boxes do
			if box.model:GetAttribute("Property") == "Six Seven Mart" and box.kind == "Small" and not searched and spot(box.model, 2) then
				searched = box
			end
		end
		if searched then
			stand(searched.model, 2)
			client("look", searched.model.Position)
			Loot.Search(player, searched)
			ok("a shop container opens", until_(5, function() return client("windows") > 0 end))
			client("look", nil)
			player.Character:PivotTo(CFrame.new(start))
			task.wait(0.5)
		end
		ok("a drawer of the shop", searched ~= nil)
		eq("the shop alarm counts", Alarm.State("Six Seven Mart") ~= "Armed", true)
		-- the buyer
		local buyer = one("FenceStop")
		ok("at the buyer", stand(buyer))
		data.Inventory.SS001, data.Dirty = 1, 0
		Desks.Open(player, "Sell", buyer)
		task.wait(0.3)
		client("desk", "quote", { SS001 = 1 })
		local quote = data.Quote
		ok("a price", quote ~= nil and quote.Total > 0)
		if quote then
			client("desk", "sell", quote.Id, "city-2")
			local pile = workspace.LostBags:FindFirstChild("DirtyCash")
			ok("the cash lies on the stall", pile ~= nil and (pile:GetPivot().Position - buyer.Position).Magnitude < 3, pile and (pile:GetPivot().Position - buyer.Position).Magnitude)
			if pile then
				Death.TakeCash[pile](player)
			end
			eq("picked up", data.Dirty, quote.Total)
		end
		client("closeDesk")

		-- the bank --------------------------------------------------------------------------
		local bank = Heist.State.bank
		bank.State, bank.Until = "Available", 0
		eq("the shop sells the ticket now", RS:GetAttribute("BankHeist"), true)
		local vault = CollectionService:GetTagged("HeistVault")[1]
		ok("the round door is a model", vault and vault:IsA("Model"))
		local closed = vault:GetPivot()
		local solids = 0
		for _, part in vault:GetDescendants() do
			solids += if part:IsA("BasePart") and part.CanCollide then 1 else 0
		end
		ok("it is solid", solids > 0, solids)
		data.Inventory.DecoderRare = 1
		ok("at the terminal", stand(one("HeistConsole")))
		Heist.Use(player, one("HeistConsole"))
		client("heist", "start")
		eq("started", bank.State, "Symbols")
		for _ = 1, 4 do
			client("heist", "pick", bank.Round, table.find(bank.Tiles, bank.Target))
		end
		eq("the colours come next", bank.State, "Colours")
		ok("at panel A", stand(one("HeistPanel", "Panel", "A")))
		Heist.Use(player, one("HeistPanel", "Panel", "A"))
		for _ = 1, #bank.Steps do
			client("heist", "press", bank.Steps[bank.Step].Colour)
		end
		client("heist", "leave")
		ok("the vault opens", until_(12, function() return bank.State == "Open" end), bank.State)
		ok("the round door swings", until_(5, function() return vault:GetPivot().RightVector:Dot(closed.RightVector) < 0.3 end), vault:GetPivot().RightVector:Dot(closed.RightVector))
		solids = 0
		for _, part in vault:GetDescendants() do
			solids += if part:IsA("BasePart") and part.CanCollide then 1 else 0
		end
		eq("nobody bumps into it", solids, 0)
		local dirty, piles = data.Dirty, 0
		for _, cash in CollectionService:GetTagged("HeistCash") do
			if cash:IsDescendantOf(map) then
				ok("at " .. cash:GetAttribute("Id"), stand(cash, 2))
				Heist.Grab(player, cash)
				piles += 1
			end
		end
		ok("every pile pays", data.Dirty - dirty > 100000, data.Dirty - dirty)
		note(piles .. " piles in the vault: $" .. (data.Dirty - dirty) .. " dirty")
		for _, box in CollectionService:GetTagged("HeistBox") do
			if box:IsDescendantOf(map) then
				ok("at the vault box " .. tostring(box:GetAttribute("Title")), stand(box, 2))
				ok("it can be searched", box:FindFirstChild("SearchPrompt", true) ~= nil)
			end
		end
		-- time is up while somebody still stands in the vault
		stand(one("HeistCash"), 2)
		bank.Until = workspace:GetServerTimeNow()
		until_(2, function() return bank.State == "Cooldown" end)
		task.wait(1.5)
		ok("the door waits for the last one", vault:GetPivot().RightVector:Dot(closed.RightVector) < 0.3)
		stand(one("HeistConsole"))
		ok("then it closes", until_(5, function() return vault:GetPivot().RightVector:Dot(closed.RightVector) > 0.98 end))
		Alarm.Clear(player)

		-- home ----------------------------------------------------------------------------------
		local gate = anchors.ExitGate
		stand(gate)
		City.Exit(player, gate)
		client("travel", "Motel")
		ok("the exit gate leads home", until_(3, function() return player:GetAttribute("Location") == "Motel" end), player:GetAttribute("Location"))
		data.Money, data.Bank = before.Money, before.Bank
		data.Inventory.DecoderRare, data.Inventory.SS001 = nil, nil
	end
end
