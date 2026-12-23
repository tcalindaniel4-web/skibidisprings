--!nocheck
-- Play test of the six major places with a puzzle and of the lifts. "heists" builds a disposable corner for all of
-- them; the city test calls Run with the real places of the map.
local Actions = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Actions"))
local CollectionService = game:GetService("CollectionService")
local RS = game:GetService("ReplicatedStorage")

return function(kit)
	local ok, eq, note, until_, tool, BASE = kit.ok, kit.eq, kit.note, kit.until_, kit.tool, kit.BASE
	local Services = game.ServerScriptService.Server.Services
	local Core = game.ServerScriptService.Server.Core
	local Data = require(Services.DataService)
	local Items = require(Services.WorldItemService)
	local Travel = require(Services.TravelService)
	local Alarm = require(Services.AlarmService)
	local Heist = require(Services.HeistService)
	local Lift = require(Services.LiftService)
	local Puzzles = require(Core.Puzzles)
	local Rules = require(RS.Shared.Rules)
	local Heists = {}

	local function parts(tag, kind)
		local list = {}
		for _, part in CollectionService:GetTagged(tag) do
			if part:IsDescendantOf(workspace) and part:GetAttribute("Heist") == kind then
				table.insert(list, part)
			end
		end
		table.sort(list, function(a, b)
			return tostring(a:GetAttribute("Index") or a:GetAttribute("Id") or a:GetAttribute("Title") or a.Name) < tostring(b:GetAttribute("Index") or b:GetAttribute("Id") or b:GetAttribute("Title") or b.Name)
		end)
		return list
	end

	-- One place from the ticket to the reset. stand(part, near) puts the player in front of a place.
	function Heists.Run(player, kind, stand)
		local data = Data.Get(player)
		local rules = Rules.Heists[kind]
		local heist = Heist.State[kind]
		local stage = rules.Stages[1]
		local function client(...)
			return tool:InvokeClient(player, ...)
		end
		heist.State, heist.Until = "Available", 0
		Alarm.Clear(player)
		local console = parts("HeistConsole", kind)[1]
		if not console then
			ok(kind .. " has a terminal", false)
			return
		end
		data.Inventory.DecoderRare = 1
		ok(kind .. ": at the terminal", stand(console))
		Heist.Use(player, console)
		task.wait(0.3)
		local screen = client("terminal")
		ok(kind .. ": the terminal opens", screen.Open and screen.Texts:find(rules.Name, 1, true) ~= nil, screen.Error or screen.Texts)
		client("heist", "start")
		eq(kind .. ": started", heist.State, stage[1])
		eq(kind .. ": the ticket is used", data.Inventory.DecoderRare or 0, 0)
		local card = client("card", "HeistCard")
		ok(kind .. ": the card shows", card.Open and card.Texts:find("Step 1 of 3", 1, true) ~= nil, card.Texts)
		if stage[1] == "Code" then
			for index, clue in parts("HeistClue", kind) do
				ok(kind .. ": at note " .. index, stand(clue))
				Heist.Clue(player, clue)
				eq(kind .. ": note " .. index .. " tells its digit", heist.Puzzle.Found[index], heist.Puzzle.Digits[index])
			end
		end
		if stage[2] == "Panel" then
			client("heist", "solve", 1)
			eq(kind .. ": not from the first terminal", heist.Alerted, false)
			client("heist", "leave")
			local panel = parts("HeistPanel", kind)[1]
			ok(kind .. ": at the panel", panel ~= nil and stand(panel))
			Heist.Use(player, panel)
			task.wait(0.3)
		end
		screen = client("terminal")
		eq(kind .. ": the puzzle is on the screen", screen.State.Puzzle and screen.State.Puzzle.Kind, stage[1])
		note(kind .. " screen: " .. tostring(screen.Texts))
		-- a mistake
		local puzzle = heist.Puzzle
		local wrong = if stage[1] == "Labels" then 1 elseif stage[1] == "Code" then string.format("%04d", (tonumber(table.concat(puzzle.Digits)) + 1) % 10000) elseif stage[1] == "Rhythm" then Puzzles.Pads[table.find(Puzzles.Pads, puzzle.Sequence[1]) % 4 + 1] elseif stage[1] == "Plaques" then puzzle.Real % 4 + 1 else nil
		if wrong ~= nil then
			client("heist", "solve", wrong)
			eq(kind .. ": a mistake calls the police", heist.Alerted, true)
			eq(kind .. ": and the job goes on", heist.State, stage[1])
		end
		for _ = 1, 40 do
			if heist.State ~= stage[1] then
				break
			end
			client("heist", "solve", Puzzles.Solve(heist.Puzzle))
		end
		eq(kind .. ": solved", heist.State, "Wheel")
		client("heist", "leave")
		heist.Until = workspace:GetServerTimeNow()
		ok(kind .. ": it opens", until_(3, function() return heist.State == "Open" end), heist.State)
		task.wait(0.3)
		card = client("card", "HeistCard")
		ok(kind .. ": the card counts the last step", card.Open and card.Texts:find("Step 3 of 3", 1, true) ~= nil, card.Texts)
		-- the reward
		local dirty, sum = data.Dirty or 0, 0
		for _, cash in parts("HeistCash", kind) do
			ok(kind .. ": at " .. cash:GetAttribute("Id"), stand(cash, 2))
			Heist.Grab(player, cash)
			Heist.Grab(player, cash)
			sum += cash:GetAttribute("Amount")
		end
		eq(kind .. ": the cash pays once", (data.Dirty or 0) - dirty, sum)
		for _, box in parts("HeistBox", kind) do
			ok(kind .. ": at " .. tostring(box:GetAttribute("Title")), stand(box, 2))
			ok(kind .. ": " .. tostring(box:GetAttribute("Title")) .. " can be searched", box:FindFirstChild("SearchPrompt", true) ~= nil)
		end
		local spots, carried, value = parts("HeistCargo", kind), nil, 0
		for _, spot in spots do
			local id = nil
			for _, model in workspace:GetDescendants() do
				if model:IsA("Model") and model:GetAttribute("ThingId") and model:GetAttribute("Item") == spot:GetAttribute("Item") and ((model:GetPivot().Position - spot.Position) * Vector3.new(1, 0, 1)).Magnitude < 0.5 then
					id = model:GetAttribute("ThingId")
				end
			end
			ok(kind .. ": " .. spot:GetAttribute("Item") .. " stands there", id ~= nil)
			if id and not carried then
				ok(kind .. ": next to it", stand(spot, 2))
				client("look", spot.Position + Vector3.new(0, 1, 0))
				task.wait(0.3)
				Items.Use(player, id)
				ok(kind .. ": it is carried by hand", until_(4, function() return Items.Held(player) ~= nil end))
				client("look", nil)
				carried = id
			end
		end
		note(string.format("%s: $%d cash, %d boxes, %d cargo", kind, sum, #parts("HeistBox", kind), #spots))
		-- the end: what nobody touched is gone, what was carried stays
		stand(console)
		heist.Until = workspace:GetServerTimeNow()
		ok(kind .. ": it locks again", until_(3, function() return heist.State == "Cooldown" end), heist.State)
		task.wait(0.4)
		if carried then
			eq(kind .. ": the carried cargo stays", Items.Where(carried), "Hands")
			Items.Remove(carried)
			task.wait(0.3)
		end
		local left = 0
		for _, model in workspace:GetDescendants() do
			if model:IsA("Model") and model:GetAttribute("ThingId") then
				for _, spot in spots do
					left += if model:GetAttribute("Item") == spot:GetAttribute("Item") and ((model:GetPivot().Position - spot.Position) * Vector3.new(1, 0, 1)).Magnitude < 0.5 then 1 else 0
				end
			end
		end
		eq(kind .. ": nothing is left behind", left, 0)
		ok(kind .. ": the card closes", not client("card", "HeistCard").Open)
		heist.Until = workspace:GetServerTimeNow()
		until_(2, function() return heist.State == "Available" end)
		data.Inventory.DecoderRare = nil
		Alarm.Clear(player)
	end

	-- Every lift: closed floors stay closed, the way down is free, a heist opens them.
	function Heists.Lifts(player, stand)
		local function use(stop)
			stand(stop.Part)
			task.wait(1.6)
			return Lift.Use(player, stop)
		end
		for name, line in Lift.Lines do
			if #line < 2 or not line[1].Part:IsDescendantOf(workspace) then
				continue
			end
			table.sort(line, function(a, b) return a.Index < b.Index end)
			local entry, top = line[1], line[#line]
			local closed, highest = nil, entry
			for _, stop in line do
				closed = closed or stop.Closed
				highest = if stop.Closed then highest else stop
			end
			local function at(stop)
				return math.abs(Actions.Where(player.Character).Y - stop.Part.Position.Y) < 3.5 and (Actions.Where(player.Character) - stop.Part.Position).Magnitude < 9
			end
			if #line == 2 and closed then
				eq(name .. ": the closed floor stays closed", use(entry), false)
			else
				use(entry)
				ok(name .. ": one floor up", at(line[2]), Actions.Where(player.Character))
				ok(name .. ": and down again", use(highest) and at(entry), Actions.Where(player.Character))
			end
			if closed then
				local heist = Heist.State[closed]
				local before = heist.State
				heist.State = "Wheel"
				use(if #line == 2 then entry else line[#line - 1])
				ok(name .. ": the heist opens " .. top.Floor, at(top), Actions.Where(player.Character))
				task.wait(0.8)
				ok(name .. ": there is a floor under it", player.Character.Humanoid.FloorMaterial ~= Enum.Material.Air)
				heist.State = before
				ok(name .. ": the way down is free afterwards", use(top) and at(entry))
			end
		end
	end

	-- A disposable corner with every tag -------------------------------------------------------
	function Heists.floor(player)
		local Floor = BASE + Vector3.new(0, 0, 900)
		local folder = Instance.new("Folder")
		folder.Name = "HeistStage"
		folder.Parent = workspace
		local function block(name, size, at, color, tag, attributes)
			local part = Instance.new("Part")
			part.Name, part.Size, part.Anchored, part.Color = name, size, true, Color3.fromHex(color)
			part.CFrame = CFrame.lookAlong(Floor + at, Vector3.zAxis) -- the front looks at the player
			for key, value in attributes or {} do
				part:SetAttribute(key, value)
			end
			part.Parent = folder
			if tag then
				CollectionService:AddTag(part, tag)
			end
			return part
		end
		block("Floor", Vector3.new(260, 2, 120), Vector3.new(0, -1, 0), "3A3550")
		block("Upper", Vector3.new(30, 2, 30), Vector3.new(100, 29, 0), "3A3550")
		block("Roof", Vector3.new(30, 2, 30), Vector3.new(100, 59, 0), "3A3550")
		for index, place in { "Motel", "City" } do
			Travel.Arrivals[place] = function()
				return CFrame.new(Floor + Vector3.new(-20 + 40 * index, 3.2, 50))
			end
		end
		local kinds = { "station", "exchange", "hotel", "casino", "club", "museum" }
		for index, kind in kinds do
			local x = -110 + (index - 1) * 32
			block(kind .. "Console", Vector3.new(3, 4, 1), Vector3.new(x, 2, -20), "22D3EE", "HeistConsole", { Heist = kind })
			if Rules.Heists[kind].Stages[1][2] == "Panel" then
				block(kind .. "Panel", Vector3.new(2, 3, 1), Vector3.new(x + 14, 2, -20), "FF3D9A", "HeistPanel", { Heist = kind, Panel = "A" })
			end
			if kind == "hotel" then
				for clue = 1, 4 do
					block("Note" .. clue, Vector3.new(1, 3, 1), Vector3.new(x - 6 + clue * 4, 1.5, 20), "FFF4C8", "HeistClue", { Heist = kind, Index = clue })
				end
			end
			block(kind .. "Cash", Vector3.new(2, 1, 1), Vector3.new(x, 0.5, 0), "34D399", "HeistCash", { Heist = kind, Id = "Cash", Amount = 1000 * index })
			local box = block(kind .. "Box", Vector3.new(3, 1, 2), Vector3.new(x + 8, 1.5, 0), "F6C445", "HeistBox", { Heist = kind, Title = "Box", Theme = "Jewelry" })
			box.CFrame = CFrame.new(box.Position) * CFrame.Angles(math.rad(-90), 0, 0)
			for number, id in if kind == "museum" then { "SS523", "SS525" } else { "SS522" } do
				block("CargoSpot", Vector3.new(1, 0.1, 1), Vector3.new(x + number * 6 - 6, 0.05, -40), "3A3550", "HeistCargo", { Heist = kind, Id = tostring(number), Item = id }).CanCollide = false
			end
		end
		for index, floor in { "Lobby", "First Floor", "Penthouse Suite" } do
			block("Lift" .. index, Vector3.new(4, 6, 1), Vector3.new(100, (index - 1) * 30 + 3, -10), "8A8F9C", "Lift", { Line = "Test", Index = index, Floor = floor, Out = 3, Heist = if index == 3 then "hotel" else nil })
		end
		Travel.Send(player, "Motel")
		task.wait(0.5)
		Travel.Send(player, "City", "Solo", { Ok = true, Go = "Enter", Mode = "Night", Role = "Criminal", Squad = 1 })
		until_(3, function() return player:GetAttribute("Location") == "City" and player:GetAttribute("Role") == "Criminal" end)
		task.wait(0.8)
		local function stand(part, near)
			local facing = if part:HasTag("HeistBox") then -part.CFrame.UpVector else part.CFrame.LookVector
			facing = (facing * Vector3.new(1, 0, 1)).Unit
			local at = part.Position + facing * (near and near + 1 or 4)
			local floor = if part:HasTag("Lift") then part.Position.Y - 3 else Floor.Y
			Actions.Place(player.Character, CFrame.lookAt(Vector3.new(at.X, floor + 3.1, at.Z), Vector3.new(part.Position.X, floor + 3.1, part.Position.Z)))
			task.wait(0.4)
			return true
		end
		task.wait(0.5)
		for _, kind in kinds do
			Heists.Run(player, kind, stand)
		end
		Heists.Lifts(player, stand)
		Travel.Send(player, "Motel")
		folder:Destroy()
	end

	return Heists
end
