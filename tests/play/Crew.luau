--!nocheck
-- Play test of the city at night with other people: patrol, squad, clan, a bank heist and the season.
-- "crew" needs one player; "duo" runs with two real clients (StudioTestService, two players) and is skipped otherwise.
local Actions = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Actions"))
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")

return function(kit)
	local ok, eq, note, until_, tool, BASE = kit.ok, kit.eq, kit.note, kit.until_, kit.tool, kit.BASE
	local Services = game.ServerScriptService.Server.Services
	local Data = require(Services.DataService)
	local Inventory = require(Services.InventoryService)
	local Items = require(Services.WorldItemService)
	local Loot = require(Services.LootService)
	local Travel = require(Services.TravelService)
	local Shift = require(Services.ShiftService)
	local Alarm = require(Services.AlarmService)
	local Police = require(Services.PoliceService)
	local Down = require(Services.DownService)
	local Squad = require(Services.SquadService)
	local Clan = require(Services.ClanService)
	local Heist = require(Services.HeistService)
	local Season = require(Services.SeasonService)
	local Rules = require(RS.Shared.Rules)
	local Bank = BASE + Vector3.new(0, 0, 400)
	local folder = nil

	-- A disposable corner with the tags the city map will carry. Nothing of it is saved.
	local function corner()
		if folder then
			return
		end
		folder = Instance.new("Folder")
		folder.Name = "CrewStage"
		folder.Parent = workspace
		local function block(name, size, at, color, tag, attributes)
			local part = Instance.new("Part")
			part.Name, part.Size, part.Position, part.Anchored, part.Color = name, size, Bank + at, true, Color3.fromHex(color)
			for key, value in attributes or {} do
				part:SetAttribute(key, value)
			end
			part.Parent = folder
			if tag then
				CollectionService:AddTag(part, tag)
			end
			return part
		end
		block("Floor", Vector3.new(160, 2, 160), Vector3.new(0, -1, 0), "3A3550")
		-- the test place has no maps, so every trip ends on this floor
		for index, place in { "Motel", "City" } do
			Travel.Arrivals[place] = function(player)
				return CFrame.new(Bank + Vector3.new(-20 + 40 * index + (table.find(Players:GetPlayers(), player) or 0) * 5, 3.2, 60))
			end
		end
		for index, player in Players:GetPlayers() do
			Actions.Place(player.Character, CFrame.new(Bank + Vector3.new(index * 5, 3.2, 60)))
		end
		block("Console", Vector3.new(3, 4, 1), Vector3.new(0, 2, -10), "22D3EE", "HeistConsole", { Heist = "bank" })
		block("PanelA", Vector3.new(2, 3, 1), Vector3.new(-14, 2, -10), "FF3D9A", "HeistPanel", { Heist = "bank", Panel = "A" })
		block("PanelB", Vector3.new(2, 3, 1), Vector3.new(14, 2, -10), "A855F7", "HeistPanel", { Heist = "bank", Panel = "B" })
		block("Vault", Vector3.new(8, 8, 1), Vector3.new(0, 4, -24), "8A8F9C", "HeistVault", { Heist = "bank", Angle = 100 })
		local box = block("VaultBox", Vector3.new(3, 1, 2), Vector3.new(-6, 2.6, -32), "F6C445", "HeistBox", { Heist = "bank", Title = "Vault Box 1", Theme = "Jewelry" })
		box.CFrame = CFrame.lookAt(box.Position, box.Position + Vector3.yAxis, Vector3.zAxis) -- its top looks away from the room
		block("Cash", Vector3.new(2, 1, 1), Vector3.new(6, 1, -30), "34D399", "HeistCash", { Heist = "bank", Id = "cash-1", Amount = 12000 })
		block("Evidence", Vector3.new(4, 3, 2), Vector3.new(40, 1.5, 0), "468CFF", "EvidenceDesk")
		block("Duty", Vector3.new(4, 3, 2), Vector3.new(40, 1.5, 12), "468CFF", "PoliceDesk")
		block("Counter", Vector3.new(4, 3, 2), Vector3.new(25, 1.5, 54), "F6C445", "MotelCounter")
		task.wait(0.3)
	end
	local function stand(player, x, z)
		Actions.Place(player.Character, CFrame.new(Bank + Vector3.new(x, 3.2, z)))
		task.wait(0.35)
	end
	local function send(player, place, ...)
		if player:GetAttribute("Location") ~= place then
			Travel.Send(player, place, ...)
			until_(3, function() return player:GetAttribute("Location") == place end)
			task.wait(0.3)
		end
	end
	local function role(player, kind)
		send(player, "Motel")
		Travel.Send(player, "City", "Solo", { Ok = true, Go = "Enter", Mode = "Night", Role = kind, Squad = 1 })
		until_(3, function() return player:GetAttribute("Location") == "City" and player:GetAttribute("Role") == kind end)
		task.wait(0.4)
	end
	local function clean(data)
		data.Dirty = 0
		for _, id in { "SS001", "SS642", "AssaultRifle", "AmmoMedium", "SS502", "Bandage", "DecoderRare" } do
			data.Inventory[id] = nil
		end
	end

	local parts = {}

	-- Dirty Cash of somebody without land: the machine at the motel.
	function parts.counter(player)
		corner()
		local Desk = require(Services.DeskService)
		local data = Data.Get(player)
		local machine = folder.Counter
		local function client(...)
			return tool:InvokeClient(player, ...)
		end
		send(player, "Motel")
		data.Counting, data.Dirty, data.Inventory = nil, 20000, {}
		ok("the machine has a prompt", machine:FindFirstChild("CountPrompt") ~= nil)
		Actions.Place(player.Character, CFrame.new(machine.Position + Vector3.new(0, 1.7, 40)))
		task.wait(0.3)
		Desk.Open(player, "Count", machine)
		eq("too far away", client("desk", "sync").Open, false)
		Actions.Place(player.Character, CFrame.new(machine.Position + Vector3.new(0, 1.7, 5)))
		task.wait(0.3)
		Desk.Open(player, "Count", machine)
		local seen = client("desk", "count", 90000, "k0")
		ok("the window opens", seen.Open and seen.State.Kind == "Count", seen.Texts)
		eq("not more than you have", data.Dirty, 20000)
		seen = client("desk", "count", 20000, "k1")
		note("motel counter: " .. tostring(seen.Texts))
		eq("the cash is in the machine", data.Dirty, 0)
		ok("one batch", data.Counting and #data.Counting == 1 and data.Counting[1].A == 20000)
		-- 12 of 15 minutes, less after a Rebirth
		eq("20,000 of 25,000 take their part of the time", data.Counting[1].S, math.ceil(720 / require(RS.Shared.Perks).Speed(data)))
		local money = data.Money
		client("desk", "collect", "k2")
		eq("nothing to collect yet", data.Money, money)
		local left = data.Counting[1].L
		send(player, "City", "Solo", { Ok = true, Go = "Enter", Mode = "Night", Role = "Criminal", Squad = 1 })
		task.wait(2.5)
		ok("it goes on while the player is out at night", data.Counting[1].L < left, data.Counting[1].L)
		send(player, "Motel")
		data.Counting[1].L = 1
		ok("it finishes", until_(4, function() return data.Counting[1].L <= 0 end))
		Actions.Place(player.Character, CFrame.new(machine.Position + Vector3.new(0, 1.7, 5)))
		task.wait(0.3)
		Desk.Open(player, "Count", machine)
		client("desk", "collect", "k3")
		eq("35% fee", data.Money - money, 13000)
		client("desk", "collect", "k3")
		client("desk", "collect", "k4")
		eq("paid once", data.Money - money, 13000)
		eq("the machine is empty", data.Counting, nil)
		client("closeDesk")
	end

	function parts.crew(player)
		corner()
		local data = Data.Get(player)
		local function client(...)
			return tool:InvokeClient(player, ...)
		end
		-- season ---------------------------------------------------------------
		local before = data.Season.XP
		Season.Earn(player, 400)
		task.wait(0.3)
		local page = client("season", "open")
		ok("the season page draws 50 levels", page.Rows == 50, page.Rows or page.Error)
		ok("level three or more", page.State.Level >= 3, page.State.Level)
		eq("XP on the client", page.State.XP, data.Season.XP)
		ok("XP was added", data.Season.XP == before + 400)
		note("season page: " .. tostring(page.Texts))
		local money = data.Money
		client("season", "claim", 1, "Free", "s-1")
		client("season", "claim", 1, "Free", "s-1")
		client("season", "claim", 1, "Free", "s-2")
		eq("level one pays once", data.Money - money, 250)
		client("season", "claim", 40, "Free", "s-3")
		client("season", "claim", 1, "Premium", "s-4")
		eq("nothing for closed rewards", data.Money - money, 250)
		client("season", "all")
		ok("claim all takes the rest", data.Season.Claims["S1:2:Free"] and data.Season.Claims["S1:3:Free"])
		eq("premium stays closed", data.Season.Claims["S1:1:Premium"], nil)
		client("season", "close")

		-- clan ---------------------------------------------------------------------
		data.SettlementLevel = 2
		data.Money = 600000
		Clan.Act(player, "found", "Neon Geese", "HONK", "Goose", "22D3EE")
		eq("level two cannot found a clan", data.Clan, nil)
		data.SettlementLevel = 3
		Clan.Act(player, "found", "x", "HONK", "Goose", "22D3EE")
		eq("a bad name costs nothing", data.Money, 600000)
		Clan.Act(player, "found", "Neon Geese", "HONK", "Goose", "22D3EE")
		ok("the clan exists", data.Clan ~= nil)
		eq("founding is paid once", data.Money, 600000 - Rules.Clan.Cost)
		Clan.Act(player, "found", "Second Clan", "TWO", "Goose", "22D3EE")
		eq("one clan at a time", data.Money, 600000 - Rules.Clan.Cost)
		eq("the tag shows", player:GetAttribute("ClanTag"), "HONK")
		Clan.Act(player, "donate", 100000)
		Clan.Act(player, "donate", -5)
		Clan.Act(player, "donate", 1e12)
		eq("a gift leaves the wallet", data.Money, 500000 - Rules.Clan.Cost)
		local crew = client("crew", "Clan")
		ok("the clan window opens", crew.Open, crew.Error)
		eq("the treasury has it", crew.State.Clan.Clan and crew.State.Clan.Clan.Treasury, 100000)
		note("clan window: " .. tostring(crew.Texts))
		Clan.Act(player, "upgrade", 2)
		task.wait(0.2)
		eq("no level without clan XP", client("crew", "Clan").State.Clan.Clan.Level, 1)
		crew = client("crew", "Squad")
		ok("the squad tab opens", crew.Open and crew.Tab == "Squad", crew.Error)
		note("squad window: " .. tostring(crew.Texts))
		client("crew", "close")

		-- a patrol alone ------------------------------------------------------------
		clean(data)
		data.Inventory.SS002, data.Inventory.AssaultRifle, data.Loadout.Weapon1 = 1, 1, nil
		data.Dirty = 500
		Inventory.Push(player)
		send(player, "Motel")
		local free, why = Shift.PoliceDuty(player, true)
		ok("no patrol with Dirty Cash", not free, why)
		note("refused: " .. tostring(why))
		data.Dirty = 0
		local own = game:GetService("HttpService"):JSONEncode(data.Inventory)
		role(player, "Police")
		eq("on duty", player:GetAttribute("Role"), "Police")
		eq("no criminal level", player:GetAttribute("CriminalLevel"), nil)
		ok("own gear is in the locker", data.Duty ~= nil and data.Inventory.SS002 == nil)
		eq("the patrol kit", data.Loadout.Weapon1, "AssaultRifle")
		local card = client("card", "DutyCard")
		ok("the duty card shows", card.Open, card.Texts)
		note("duty card: " .. card.Texts)
		stand(player, 40, 5)
		local id = Police.Dispatch("Test Bank", player.Character:GetPivot().Position + Vector3.new(10, 0, 0), 2)
		task.wait(0.4)
		card = client("card", "IncidentCard")
		ok("the alarm card shows", card.Open, card.Texts)
		note("alarm card: " .. card.Texts)
		client("patrol", "respond", id)
		ok("arriving pays XP", until_(3, function() return data.Police.XP >= Rules.Police.Response end), data.Police.XP)
		local xp = data.Police.XP
		task.wait(1.3)
		eq("arriving pays once", data.Police.XP, xp)
		-- stolen cargo at the desk
		local cargo = Items.PlaceCargo("SS520", player.Character.HumanoidRootPart.CFrame * CFrame.new(0, -1.6, -3.4), { Source = "test", Location = "City" })
		client("look", (player.Character.HumanoidRootPart.CFrame * CFrame.new(0, -1.6, -3.4)).Position)
		task.wait(0.2)
		Items.Use(player, cargo.Id)
		ok("the officer carries it", until_(4, function() return Items.Held(player) ~= nil end))
		client("look", nil)
		money = data.Money
		Police.Evidence(player)
		eq("no bounty for cargo nobody stole", data.Money, money)
		eq("the cargo is evidence", Items.Where(cargo.Id), "Gone")
		client("patrol", "quit")
		until_(3, function() return player:GetAttribute("Location") == "Motel" end)
		eq("back in the motel", player:GetAttribute("Location"), "Motel")
		eq("the locker is empty", data.Duty, nil)
		eq("every own thing is back, the kit is gone", game:GetService("HttpService"):JSONEncode(data.Inventory), own)
		ok("the card closes", not client("card", "DutyCard").Open)

		-- a bank, alone --------------------------------------------------------------
		role(player, "Criminal")
		eq("alone starts at level three", player:GetAttribute("CriminalLevel"), 3)
		local bank = Heist.State.bank
		local console, panelA = folder.Console, folder.PanelA
		stand(player, 0, -6)
		Heist.Use(player, console)
		task.wait(0.4)
		local screen = client("terminal")
		ok("the terminal opens", screen.Open, screen.Error)
		note("terminal: " .. tostring(screen.Texts))
		client("heist", "start")
		eq("no start without a decoder", bank.State, "Available")
		data.Inventory.DecoderRare = 2
		client("heist", "start")
		eq("started", bank.State, "Symbols")
		client("heist", "start")
		eq("one decoder used", data.Inventory.DecoderRare, 1)
		screen = client("terminal")
		ok("nine symbols", screen.State.Tiles and #screen.State.Tiles == 9)
		client("heist", "pick", bank.Round, (table.find(bank.Tiles, bank.Target) :: number) % 9 + 1)
		eq("a wrong symbol calls the police", bank.Alerted, true)
		eq("wanted for a heist", player:GetAttribute("Wanted"), 4)
		for _ = 1, 4 do
			client("heist", "pick", bank.Round, table.find(bank.Tiles, bank.Target))
		end
		eq("the colours come next", bank.State, "Colours")
		client("heist", "press", "Pink")
		eq("not from the first terminal", bank.Step, 1)
		stand(player, -14, -6)
		Heist.Use(player, panelA)
		task.wait(0.3)
		screen = client("terminal")
		eq("alone you see the whole pattern", screen.State.View and #screen.State.View.Shown, Rules.Heists.bank.Solo)
		note("colour panel: " .. tostring(screen.Texts))
		for _ = 1, #bank.Steps do
			client("heist", "press", bank.Steps[bank.Step].Colour)
		end
		eq("the wheel turns", bank.State, "Wheel")
		client("heist", "leave")
		stand(player, 0, -16)
		local shutAt = folder.Vault:GetPivot()
		ok("the vault opens", until_(12, function() return bank.State == "Open" end), bank.State)
		ok("the door swings", until_(5, function() return (folder.Vault:GetPivot().LookVector - shutAt.LookVector).Magnitude > 1 end))
		ok("a box with loot", until_(2, function() return folder.VaultBox:FindFirstChild("SearchPrompt", true) ~= nil end))
		ok("a crime raises the level", player:GetAttribute("CriminalLevel") > 3 or player:GetAttribute("CriminalXP") >= 200, player:GetAttribute("CriminalXP"))
		stand(player, 6, -26)
		money = data.Dirty
		Heist.Grab(player, folder.Cash)
		Heist.Grab(player, folder.Cash)
		eq("the cash pays once", data.Dirty - money, 12000)
		ok("a second start is refused", not require(game.ServerScriptService.Server.Core.Heist).CanStart(bank, workspace:GetServerTimeNow()).Ok)
		bank.Until = workspace:GetServerTimeNow()
		ok("the bank locks again", until_(2, function() return bank.State == "Cooldown" end), bank.State)
		task.wait(1)
		ok("the door waits for the one inside", (folder.Vault:GetPivot().LookVector - shutAt.LookVector).Magnitude > 1)
		stand(player, 0, 20)
		ok("the door closes", until_(3, function() return (folder.Vault:GetPivot().LookVector - shutAt.LookVector).Magnitude < 0.05 end))
		bank.Until = workspace:GetServerTimeNow()
		ok("and is ready for the next crew", until_(2, function() return bank.State == "Available" end), bank.State)

		-- hands up -----------------------------------------------------------------------
		client("patrol", "surrender")
		ok("hands up", until_(1, function() return player.Character:GetAttribute("Surrendered") ~= nil end))
		ok("the card shows", client("card", "DownCard").Open)
		task.wait(0.4)
		local pose = client("pose")
		ok("both hands are above the head", pose.LeftHand > pose.Head and pose.RightHand > pose.Head, string.format("%.2f %.2f, head %.2f", pose.LeftHand, pose.RightHand, pose.Head))
		Down.Clear(player)
		eq("free again", player.Character:GetAttribute("HandsBusy"), nil)
		Alarm.Clear(player)
		send(player, "Motel")
		Clan.Act(player, "leave")
		eq("the last member closes the clan", data.Clan, nil)
	end

	-- Two real players -----------------------------------------------------------------------
	function parts.duo(one)
		local two = nil
		until_(20, function()
			for _, other in Players:GetPlayers() do
				if other ~= one and other:GetAttribute("TestEntered") and Data.Get(other) then
					two = other
				end
			end
			return two ~= nil
		end)
		if not two then
			note("duo skipped: one player only")
			return
		end
		corner()
		local function client(player, ...)
			return tool:InvokeClient(player, ...)
		end
		local a, b = Data.Get(one), Data.Get(two)
		clean(a)
		clean(b)
		send(one, "Motel")
		send(two, "Motel")
		Inventory.Push(one)
		Inventory.Push(two)
		-- two hands, one bottle: both reach in the same moment, one gets it
		Actions.Place(one.Character, CFrame.new(Bank + Vector3.new(-30, 3.2, 30)))
		Actions.Place(two.Character, CFrame.new(Bank + Vector3.new(-27, 3.2, 30)))
		task.wait(0.6)
		for round = 1, 4 do
			local bottle = Items.Place("SS642", CFrame.new(Bank + Vector3.new(-28.5, 2.6, 28.6)))
			local hadOne, hadTwo = a.Inventory.SS642 or 0, b.Inventory.SS642 or 0
			local first, second = one, two
			if round % 2 == 0 then
				first, second = two, one
			end
			Items.Use(first, bottle.Id)
			Items.Use(second, bottle.Id)
			ok("contest " .. round .. ": the bottle leaves the shelf", until_(2, function() return bottle.Where == "Gone" end), bottle.Where)
			task.wait(0.9)
			eq("contest " .. round .. ": one bottle, one owner", (a.Inventory.SS642 or 0) - hadOne + (b.Inventory.SS642 or 0) - hadTwo, 1)
			ok("contest " .. round .. ": all hands free", until_(1.5, function() return one.Character:GetAttribute("HandsBusy") == nil and two.Character:GetAttribute("HandsBusy") == nil end))
		end
		local crate = Items.PlaceCargo("SS516", CFrame.new(Bank + Vector3.new(-28.5, 1, 27.4)))
		Items.Use(one, crate.Id)
		Items.Use(two, crate.Id)
		until_(2, function() return Items.Held(one) ~= nil or Items.Held(two) ~= nil end)
		task.wait(0.8)
		ok("one crate, one carrier", (Items.Held(one) ~= nil) ~= (Items.Held(two) ~= nil))
		for _, player in { one, two } do
			if Items.Held(player) then
				Items.PutDown(player)
			end
		end
		until_(2, function() return one.Character:GetAttribute("HandsBusy") == nil and two.Character:GetAttribute("HandsBusy") == nil end)
		Items.Remove(crate.Id)
		a.Inventory.SS642, b.Inventory.SS642 = nil, nil
		-- squad: consent, ready, travel together
		client(one, "squad", "invite", two.UserId)
		eq("an invitation is not a squad", #Squad.Mates(one), 0)
		client(two, "squad", "answer", one.UserId, true)
		ok("both said yes", Squad.Same(one, two))
		ok("the mate is on the screen", until_(2, function() return client(one, "card", "SquadList").Open end))
		Travel.Open(one)
		client(one, "travel", "City", "Trio", "Night", "Criminal")
		ok("the leader travels", until_(3, function() return one:GetAttribute("Location") == "City" end))
		eq("nobody is dragged along", two:GetAttribute("Location"), "Motel")
		eq("alone it is Solo", one:GetAttribute("CriminalLevel"), 3)
		send(one, "Motel")
		client(two, "squad", "ready", true)
		task.wait(0.3)
		Travel.Open(one)
		client(one, "travel", "City", "Solo", "Night", "Criminal")
		ok("ready mates come along", until_(3, function() return one:GetAttribute("Location") == "City" and two:GetAttribute("Location") == "City" end))
		eq("the level of a pair", one:GetAttribute("CriminalLevel") .. "/" .. two:GetAttribute("CriminalLevel"), "2/2")
		stand(one, 0, 20)
		stand(two, 4, 20)
		eq("no friendly fire", Shift.CanHurt(one, two), false)
		-- a pair at the bank: the second player comes from the squad
		a.Inventory.DecoderRare = 1
		stand(one, 0, -6)
		stand(two, 3, -6)
		Heist.Use(one, folder.Console)
		client(one, "heist", "start")
		local bank = Heist.State.bank
		ok("the mate is in the crew", bank.Crew[two.UserId] == true)
		for _ = 1, 4 do
			client(one, "heist", "pick", bank.Round, table.find(bank.Tiles, bank.Target))
		end
		eq("two panels for two", bank.Pair, true)
		stand(one, -14, -6)
		stand(two, 14, -6)
		Heist.Use(one, folder.PanelA)
		Heist.Use(two, folder.PanelB)
		task.wait(0.3)
		local left = client(one, "terminal").State.View
		ok("each one sees the steps of the other", left and #left.Shown < left.Total and left.Shown[1].Panel == "B")
		for _ = 1, #bank.Steps do
			local step = bank.Steps[bank.Step]
			client(if step.Panel == "A" then one else two, "heist", "press", step.Colour)
		end
		eq("they opened it together", bank.State, "Wheel")
		client(one, "heist", "leave")
		client(two, "heist", "leave")
		until_(12, function() return bank.State == "Open" end)
		stand(one, 6, -26)
		stand(two, 8, -26)
		local cashA, cashB = a.Dirty or 0, b.Dirty or 0
		task.spawn(Heist.Grab, one, folder.Cash)
		Heist.Grab(two, folder.Cash)
		eq("one stack, one owner", (a.Dirty - cashA) + (b.Dirty - cashB), 12000)
		bank.Until = workspace:GetServerTimeNow()
		until_(2, function() return bank.State == "Cooldown" end)
		bank.Until = workspace:GetServerTimeNow()
		until_(2, function() return bank.State == "Available" end)

		-- a stranger shoots: the mate is alive, so the hit only knocks down
		stand(one, 0, 20)
		stand(two, 3, 20)
		two.Character.Humanoid.Health = 10
		ok("down instead of dead", Down.Hit(two, one))
		eq("on the ground", two.Character:GetAttribute("HandsBusy"), "Downed")
		ok("the card shows on that screen", until_(1, function() return client(two, "card", "DownCard").Open end))
		ok("the first shots after it do nothing", not Shift.CanHurt(one, two))
		ok("a mate starts to help", Down.Help(one, two))
		ok("nobody else can start", not Down.Help(one, two))
		task.wait(0.8)
		local lying, kneeling = client(two, "pose"), client(one, "pose")
		note(string.format("on the ground: head %.2f, hands %.2f %.2f; helper: head %.2f, hands %.2f and %.2f from the chest", lying.Head, lying.LeftHand, lying.RightHand, kneeling.Head, kneeling.LeftHandGap, kneeling.RightHandGap))
		ok("the one on the ground is low", lying.Head < 0.9, lying.Head)
		ok("the helper kneels", kneeling.Head < 1.2, kneeling.Head)
		ok("back up after five seconds", until_(7, function() return two.Character:GetAttribute("Downed") == nil end))
		ok("with some health", two.Character.Humanoid.Health >= 39, two.Character.Humanoid.Health)
		eq("both can move", tostring(one.Character:GetAttribute("HandsBusy")) .. tostring(two.Character:GetAttribute("HandsBusy")), "nilnil")
		-- walking away stops the help
		two.Character.Humanoid.Health = 10
		Down.Hit(two, one)
		Down.Help(one, two)
		stand(one, 40, 40)
		ok("walking away stops it", until_(2, function() return one.Character:GetAttribute("HandsBusy") == nil end))
		eq("still down", two.Character:GetAttribute("HandsBusy"), "Downed")
		Down.Clear(two)

		-- police against criminal
		client(two, "squad", "leave")
		ok("no squad any more", not Squad.Same(one, two))
		a.Dirty = 0
		clean(a)
		role(one, "Police")
		eq("one officer", one:GetAttribute("Role"), "Police")
		stand(one, 0, 20)
		stand(two, 4, 20)
		eq("the bank alarm made the mate wanted", two:GetAttribute("Wanted"), 4)
		Alarm.Clear(two)
		eq("an officer cannot hurt somebody who is not wanted", Shift.CanHurt(one, two), false)
		eq("a criminal can shoot an officer", Shift.CanHurt(two, one), true)
		Police.Hit(two, one)
		eq("and is wanted for it", two:GetAttribute("Wanted"), 2)
		eq("now the officer may fire", Shift.CanHurt(one, two), true)
		b.Dirty = 4000
		b.Inventory.SS001, b.Inventory.AssaultRifle = 1, 1
		Inventory.Push(two)
		two.Character.Humanoid.Health = 10
		ok("the officer knocks the suspect down", Down.Hit(two, one))
		local level = two:GetAttribute("CriminalLevel")
		ok("cuffs", Down.Help(one, two))
		ok("arrested", until_(4, function() return two:GetAttribute("Wanted") == nil end))
		eq("the Dirty Cash is gone", b.Dirty, 0)
		eq("the loot is gone", b.Inventory.SS001, nil)
		eq("the weapon stays", b.Inventory.AssaultRifle, 1)
		eq("one level less", two:GetAttribute("CriminalLevel"), math.max(1, level - 1))
		ok("XP for the officer", a.Police.XP >= Rules.Police.Arrest[2], a.Police.XP)
		eq("no revenge for a moment", Shift.CanHurt(two, one), false)
		local xp = a.Police.XP
		Alarm.Raise(two, "home")
		two:SetAttribute("Mercy", nil)
		two.Character.Humanoid.Health = 10
		Down.Hit(two, one)
		Down.Help(one, two)
		until_(4, function() return two:GetAttribute("Wanted") == nil end)
		eq("the same suspect again pays nothing", a.Police.XP, xp)
		-- clan
		client(one, "patrol", "quit")
		until_(3, function() return one:GetAttribute("Location") == "Motel" end)
		send(two, "Motel")
		a.SettlementLevel, a.Money = 3, 300000
		a.Clan, b.Clan = nil, nil
		Clan.Act(one, "found", "Duo Clan", "DUO", "Shark", "FF3D7F")
		Clan.Act(one, "invite", two.UserId)
		ok("invited is not joined", b.Clan == nil)
		Clan.Act(two, "accept", a.Clan.Id)
		ok("joined", b.Clan ~= nil and b.Clan.Id == a.Clan.Id)
		ok("officers do not earn on their own clan", Police.Mates(one, two))
		Clan.Act(two, "kick", one.UserId)
		ok("a recruit cannot kick the founder", a.Clan ~= nil)
		Clan.Act(one, "leave")
		ok("the founder cannot just leave", a.Clan ~= nil)
		Clan.Act(one, "kick", two.UserId)
		eq("removed on both screens", b.Clan, nil)
		eq("and the tag is gone", two:GetAttribute("ClanTag"), nil)
	end

	return parts
end
