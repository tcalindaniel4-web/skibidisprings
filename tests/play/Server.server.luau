--!nocheck
-- Play test: only in play.project.json, never in the game project. Runs the real services with one real
-- client on a disposable platform far above the map. Results go to ReplicatedStorage.PlayReport.
local Actions = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Actions"))
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
if game.PlaceId ~= 0 or not game:GetService("RunService"):IsStudio() then
	return
end

local tool = Instance.new("RemoteFunction")
tool.Name = "PlayTool"
tool.Parent = RS
local opener = Instance.new("RemoteEvent") -- stands in for pressing E at a station
opener.Name = "PlayOpen"
opener.Parent = RS
opener.OnServerEvent:Connect(function(player, key)
	local Plots = require(game.ServerScriptService.Server.Services.PlotService)
	Plots.Open(player, Plots.Of(player), key)
end)
local report = Instance.new("StringValue")
report.Name = "PlayReport"
report.Value = "running"
report.Parent = RS

local lines, passed, failed = {}, 0, 0
local function ok(name, good, detail)
	if good then
		passed += 1
	else
		failed += 1
	end
	local line = (if good then "ok    " else "FAIL  ") .. name .. (if good or detail == nil then "" else "  -> " .. tostring(detail))
	table.insert(lines, line)
	if not good then
		warn("[PLAY] " .. line)
	end
end
local function eq(name, got, want)
	ok(name, got == want, tostring(got) .. " instead of " .. tostring(want))
end
local function note(text)
	table.insert(lines, "note  " .. text)
end
local function finish()
	report.Value = string.format("%d passed, %d failed\n%s", passed, failed, table.concat(lines, "\n"))
	print("[PLAY] " .. passed .. " passed, " .. failed .. " failed")
	-- a run started with ExecuteMultiplayerTestAsync(2, "duo") hands its report back to the place in Edit
	pcall(function()
		local service = game:GetService("StudioTestService")
		if service:GetTestArgs() == "duo" then
			service:EndTest(report.Value)
		end
	end)
end

local BASE = Vector3.new(0, 1500, 4000)
local stage = Instance.new("Folder")
stage.Name = "PlayStage"
stage.Parent = workspace
local function block(name, size, at, color)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Position = BASE + at
	part.Anchored = true
	part.Color = Color3.fromHex(color or "6C6880")
	part.Parent = stage
	return part
end

local function until_(seconds, check)
	local stop = os.clock() + seconds
	while os.clock() < stop do
		if check() then
			return true
		end
		task.wait(0.05)
	end
	return check()
end

-- Every run starts here: the save is loaded, the lobby is left, a character stands in the game.
local function enter(player)
	local Services = game:GetService("ServerScriptService"):WaitForChild("Server"):WaitForChild("Services")
	local Data = require(Services.DataService)
	-- the first life starts where the game sends it, not where Roblox drops a new character
	local landing = block("Landing", Vector3.new(60, 2, 60), Vector3.new(0, -61, 0), "3A3550")
	local arrivals = require(Services.TravelService).Arrivals
	arrivals.Motel = arrivals.Motel or function()
		return landing.CFrame + Vector3.new(0, 4.5, 0)
	end
	local first = nil
	player.CharacterAdded:Once(function(character)
		task.wait(0.5)
		local root = character:FindFirstChild("HumanoidRootPart")
		first = root and (root.Position - landing.Position).Magnitude or math.huge
	end)
	-- every character of the test wears the Street Kid flag, so the real movement script poses it
	player.CharacterAdded:Connect(function(character)
		character:SetAttribute("StreetKidV7", true)
	end)
	ok("save loaded", until_(15, function() return Data.Get(player) ~= nil end))
	task.wait(1)
	eq("client ready", tool:InvokeClient(player, "hello"), "hi")
	tool:InvokeClient(player, "play")
	ok("entered the game", until_(20, function()
		return player:GetAttribute("Playing") and player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	end))
	task.wait(1.5)
	ok("the first life starts at the right place", first ~= nil and first < 12, first)
	player:SetAttribute("TestEntered", true)
end

local function main(player)
	local Services = game:GetService("ServerScriptService"):WaitForChild("Server"):WaitForChild("Services")
	local Data = require(Services.DataService)
	local Inventory = require(Services.InventoryService)
	local Items = require(Services.WorldItemService)
	local Loot = require(Services.LootService)
	local Shop = require(Services.BlackMarketService)
	local World = require(game.ServerScriptService.Server.Core.World)
	_G.PlotAtStart = require(Services.PlotService).Of(player) ~= nil

	local data = Data.Get(player)
	local boxes = {}
	local function client(name, ...)
		if name ~= "press" then
			return tool:InvokeClient(player, name, ...)
		end
		-- the prompt the player's screen gave the E key to
		local prompt = tool:InvokeClient(player, "active")
		if not prompt then
			return false
		end
		if prompt.Name == "SearchPrompt" then
			Loot.Search(player, boxes[prompt])
		elseif prompt.Name == "PickPrompt" then
			Items.Use(player, prompt:FindFirstAncestorOfClass("Model"):GetAttribute("ThingId"))
		else
			Items.Trunks[prompt:FindFirstAncestorOfClass("Model")][prompt.Name](player)
		end
		return true
	end
	local function body()
		return player.Character, player.Character.HumanoidRootPart, player.Character.Humanoid
	end

	-- ---------------------------------------------------------------- the stage
	block("Floor", Vector3.new(90, 2, 90), Vector3.new(0, -1, 0), "3A3550")
	block("CabinetTop", Vector3.new(4.2, 0.2, 2), Vector3.new(0, 2.6, -8))
	local cabinet = block("Cabinet", Vector3.new(4.2, 2.5, 2), Vector3.new(0, 1.25, -8), "8A6A4A")
	block("ShelfLow", Vector3.new(4, 0.2, 1.4), Vector3.new(12, 0.8, -8))
	block("ShelfHigh", Vector3.new(4, 0.2, 1.4), Vector3.new(12, 5.2, -8))
	block("ShelfBack", Vector3.new(4, 6, 0.2), Vector3.new(12, 3, -8.8))
	block("Glass", Vector3.new(5, 7, 0.2), Vector3.new(-12, 3.5, -6.5), "A5D8FF").Transparency = 0.6
	local function goTo(x, z, face)
		local character = player.Character
		local at = BASE + Vector3.new(x, 3.2, z)
		Actions.Place(character, CFrame.lookAt(at, Vector3.new(BASE.X + face.X, at.Y, BASE.Z + face.Z)))
		task.wait(0.6)
	end
	local function spot(x, y, z)
		return CFrame.new(BASE + Vector3.new(x, y, z))
	end
	local soda = Items.Place("SS642", spot(0.9, 3.05, -7.4))
	local pills = Items.Place("SS278", spot(-0.9, 2.95, -7.4))
	local anchor = block("Drawer", Vector3.new(1.5, 1, 0.4), Vector3.new(0, 1.4, -7.2))
	anchor.CanCollide = false
	anchor.CFrame = CFrame.new(anchor.Position) * CFrame.Angles(math.rad(-90), 0, 0) -- front = -UpVector = towards the player
	if (-anchor.CFrame.UpVector).Z < 0 then
		anchor.CFrame = CFrame.new(anchor.Position) * CFrame.Angles(math.rad(90), 0, 0)
	end
	local box = Loot.Register({ Kind = "Small", Anchor = anchor, Title = "Cabinet", Theme = "Kitchen", Location = player:GetAttribute("Location") })
	boxes[box.prompt] = box
	goTo(0, -4.4, Vector3.new(0, 0, -8))
	local character, root, humanoid = body()
	eq("standing on the stage", humanoid.FloorMaterial ~= Enum.Material.Air, true)
	note("rig: " .. tostring(client("rig")))

	-- ---------------------------------------------------------------- one prompt at a time
	client("look", BASE + Vector3.new(0.9, 3.05, -7.4))
	task.wait(0.3)
	eq("looking at the bottle", client("prompt"), "Pick up • Berry Soda")
	client("look", BASE + Vector3.new(-0.9, 2.95, -7.4))
	task.wait(0.3)
	eq("looking at the medicine", client("prompt"), "Pick up • Cosmic Sausage • Vitamins")
	client("look", anchor.Position)
	task.wait(0.3)
	eq("looking at the drawer", client("prompt"), "Search • Cabinet")
	eq("never two prompts", client("count"), 1)

	-- ---------------------------------------------------------------- picking up by hand
	client("look", BASE + Vector3.new(0.9, 3.05, -7.4))
	task.wait(0.3)
	local before = data.Inventory.SS642 or 0
	client("press")
	ok("the reach starts", until_(1, function() return character:GetAttribute("Act") == "PickBottle" end), character:GetAttribute("Act"))
	local reached = client("reach", soda.Id, BASE + Vector3.new(0.9, 3.05, -7.4))
	ok("bottle in the bag", until_(1.5, function() return (data.Inventory.SS642 or 0) == before + 1 end))
	eq("gone from the shelf", soda.Where, "Gone")
	eq("medicine still there", pills.Where, "World")
	note("closest distance between hand and bottle: " .. tostring(reached))
	ok("the hand really gets to the bottle", reached <= 0.6, reached)
	ok("no window opened", client("windows") == 0, client("windows"))
	eq("message", client("received"), "+1 Berry Soda")
	ok("hands free again", until_(1.5, function() return character:GetAttribute("HandsBusy") == nil end))
	eq("no copy left in the hand", client("proxies"), 0)

	-- the drawer beside it opens the search window; loose things are not in it twice
	client("look", anchor.Position)
	task.wait(0.4)
	client("press", 0.4)
	ok("the drawer opens the search window", until_(2, function() return client("windows") > 0 end))
	task.wait(0.5)
	eq("no pickup prompt behind the window", client("count"), 0)
	client("closeDrawer")
	ok("closing gives the controls back", until_(2, function() return client("windows") == 0 end))

	-- ---------------------------------------------------------------- full bag, contest, interruption
	local kept = table.clone(data.Inventory)
	local filler = 0
	while Inventory.Give(player, "SS057", 99) or Inventory.Give(player, "SS087", 1) or Inventory.Give(player, "SS104", 1) do
		filler += 1
		if filler > 200 then
			break
		end
	end
	client("look", BASE + Vector3.new(-0.9, 2.95, -7.4))
	task.wait(0.4)
	client("press")
	task.wait(1)
	eq("full bag: medicine stays", pills.Where, "World")
	eq("and it is free for others", pills.User, nil)
	data.Inventory = kept
	Inventory.Push(player)
	local good, action = World.Reserve(Items.Store, pills.Id, 999, os.clock(), 1.2)
	client("press")
	task.wait(0.9)
	eq("somebody else is already reaching: nothing for us", data.Inventory.SS278, kept.SS278)
	World.Release(Items.Store, pills.Id, action)
	client("press")
	until_(1, function() return character:GetAttribute("Act") ~= nil end)
	Actions.Place(character, CFrame.new(BASE + Vector3.new(0, 3.2, 20)))
	task.wait(1)
	eq("moved away before contact: nothing taken", pills.Where, "World")
	eq("hands free after the interruption", character:GetAttribute("HandsBusy"), nil)
	goTo(0, -4.4, Vector3.new(0, 0, -8))
	client("look", BASE + Vector3.new(-0.9, 2.95, -7.4))
	task.wait(0.4)
	local jars = data.Inventory.SS278 or 0
	client("press")
	client("press")
	ok("then it works", until_(1.5, function() return pills.Where == "Gone" end))
	eq("two presses, one jar", (data.Inventory.SS278 or 0) - jars, 1)

	-- low and high shelf, a stack, glass
	local rounds = Items.Place("AmmoMedium", spot(12, 1.1, -7.6), { Count = 3 })
	local high = Items.Place("SS643", spot(12, 5.65, -7.7))
	Items.Place("SS642", spot(-12, 2, -7.4))
	goTo(12, -5, Vector3.new(12, 0, -8))
	client("look", BASE + Vector3.new(12, 1.1, -7.6))
	task.wait(0.4)
	local had = data.Inventory.AmmoMedium or 0
	client("press")
	until_(1, function() return character:GetAttribute("Act") ~= nil end)
	eq("low shelf uses the low clip", character:GetAttribute("Act"), "PickLow")
	ok("the whole stack", until_(2, function() return (data.Inventory.AmmoMedium or 0) == had + 3 end), data.Inventory.AmmoMedium)
	until_(1.5, function() return character:GetAttribute("HandsBusy") == nil end)
	client("look", BASE + Vector3.new(12, 5.65, -7.7))
	task.wait(0.4)
	client("press")
	until_(1, function() return character:GetAttribute("Act") ~= nil end)
	eq("high shelf uses the high clip", character:GetAttribute("Act"), "PickHigh")
	ok("taken from the high shelf", until_(1.5, function() return high.Where == "Gone" end))
	goTo(-12, -4.2, Vector3.new(-12, 0, -8))
	client("look", BASE + Vector3.new(-12, 2, -7.4))
	task.wait(0.4)
	eq("nothing through closed glass", client("prompt"), "none")

	-- ---------------------------------------------------------------- cargo
	local crate = Items.PlaceCargo("SS520", spot(20, 0.85, 6), { Source = "Sigma Supply" })
	goTo(20, 9.6, Vector3.new(20, 0, 6))
	client("look", BASE + Vector3.new(20, 0.85, 6))
	task.wait(0.4)
	eq("crate prompt", client("prompt"), "Carry • Laser Milk • Electronics Crate")
	client("press")
	ok("lifted", until_(2, function() return character:GetAttribute("Act") == "Carry" end), character:GetAttribute("Act"))
	eq("in the hands", crate.Where, "Hands")
	eq("never in the bag", data.Inventory.SS520, nil)
	ok("on one weld to the body", root:FindFirstChild("CargoWeld") ~= nil)
	task.wait(0.4)
	local hold = client("hold")
	note("hands to crate sides: " .. tostring(hold))
	ok("walking speed 75 %", math.abs(humanoid.WalkSpeed - 12) <= 0.5 or client("speed") <= 12.1, client("speed"))
	eq("no jumping", client("canJump"), false)
	eq("no second thing in full hands", client("prompt"), "none")
	client("putdown")
	ok("put down", until_(2, function() return crate.Where == "World" end))
	ok("on the floor", until_(1, function()
		local model = workspace.WorldItems:FindFirstChild("Laser Milk • Electronics Crate")
		return model and math.abs(model:GetPivot().Y - (BASE.Y + 0.88)) < 0.2 and model.PrimaryPart.Anchored
	end))
	ok("hands free", until_(1.5, function() return character:GetAttribute("HandsBusy") == nil end))

	-- a wall in front and people around: no room
	local function crateModel()
		for _, model in workspace.WorldItems:GetChildren() do
			if model:GetAttribute("ThingId") == crate.Id then
				return model
			end
		end
		return nil
	end
	local function liftIt()
		local at = crateModel():GetPivot().Position
		Actions.Place(character, CFrame.lookAt(Vector3.new(at.X, BASE.Y + 3.2, at.Z + 3.4), Vector3.new(at.X, BASE.Y + 3.2, at.Z)))
		task.wait(0.6)
		client("look", at)
		task.wait(0.4)
		client("press")
		return until_(2.5, function() return character:GetAttribute("Act") == "Carry" end)
	end
	ok("lifted again", liftIt())
	goTo(-30, 0, Vector3.new(-30, 0, -8))
	local walls = {}
	for _, side in { { 0, -2 }, { 0, 2 }, { 2, 0 }, { -2, 0 } } do
		table.insert(walls, block("Wall", Vector3.new(if side[1] == 0 then 6 else 0.4, 8, if side[1] == 0 then 0.4 else 6), Vector3.new(-30 + side[1], 4, side[2])))
	end
	task.wait(0.2)
	client("putdown")
	task.wait(1)
	eq("no room to drop: it stays in the hands", crate.Where, "Hands")
	for _, wall in walls do
		wall:Destroy()
	end

	-- vehicle trunk
	local car = Instance.new("Model")
	car.Name = "TestVan"
	local chassis = block("Chassis", Vector3.new(6, 3, 12), Vector3.new(-30, 2, -20), "2C7A9C")
	chassis.Parent = car
	car.PrimaryPart = chassis
	car.Parent = stage
	Items.AddTrunk(car, 1, function(who) return who == player end)
	goTo(-30, -10.4, Vector3.new(-30, 0, -20))
	client("look", BASE + Vector3.new(-30, 2.6, -12.6))
	task.wait(0.4)
	eq("open trunk", client("prompt"), "Load Cargo • Trunk  0 / 1")
	client("press")
	ok("loaded", until_(2, function() return crate.Where == "Slot" end))
	ok("hands free after loading", until_(1.5, function() return character:GetAttribute("HandsBusy") == nil end))
	eq("counter", car:GetAttribute("Cargo"), 1)
	ok("crate is out of sight", crateModel() == nil)
	local bag2 = Items.PlaceCargo("SS521", spot(-24, 0.7, -10))
	task.wait(0.3)
	client("look", BASE + Vector3.new(-30, 2.6, -12.6))
	task.wait(0.4)
	eq("unload prompt", client("prompt"), "Unload Cargo • Trunk  1 / 1")
	client("press")
	ok("unloaded into the hands", until_(2.5, function() return crate.Where == "Hands" end))
	until_(1.5, function() return character:GetAttribute("Act") == "Carry" end)
	until_(2, function() return client("prompt") == "Load Cargo • Trunk  0 / 1" end)
	client("press")
	ok("loaded again", until_(2, function() return crate.Where == "Slot" end), crate.Where .. " " .. client("prompt"))
	until_(1.5, function() return character:GetAttribute("HandsBusy") == nil end)
	car:Destroy()
	ok("a removed vehicle leaves its cargo on the ground", until_(1.5, function() return crate.Where == "World" and crateModel() ~= nil end), crate.Where)
	eq("once", (function()
		local count = 0
		for _, model in workspace.WorldItems:GetChildren() do
			if model:GetAttribute("ThingId") == crate.Id then
				count += 1
			end
		end
		return count
	end)(), 1)

	-- drawing a weapon puts it down; dying drops it once
	data.Inventory.AssaultRifle = 1
	data.Loadout.Weapon1 = "AssaultRifle"
	Inventory.Push(player)
	ok("lifted before drawing", liftIt())
	client("slot", 0)
	task.wait(0.3)
	client("slot", 1)
	ok("drawing a weapon puts the crate down", until_(2, function() return crate.Where == "World" end))
	ok("then the rifle is in the hands", until_(2, function() return character:GetAttribute("AKEquipped") == true end))
	client("slot", 0)
	task.wait(0.4)
	ok("lifted before dying", liftIt())
	humanoid.Health = 0
	ok("death drops it", until_(2, function() return crate.Where == "World" end))
	eq("still one crate", crateModel() ~= nil, true)
	ok("new body", until_(12, function()
		return player.Character and player.Character ~= character and player.Character:FindFirstChild("HumanoidRootPart")
	end))
	task.wait(1.5)
	character, root, humanoid = body()
	eq("new body has free hands", character:GetAttribute("HandsBusy"), nil)

	-- ---------------------------------------------------------------- the first shop path
	goTo(30, 20, Vector3.new(30, 0, 10))
	data = Data.Get(player)
	data.Inventory.AssaultRifle, data.Unlocked.AssaultRifle = nil, nil
	data.Loadout.Weapon1 = nil
	Inventory.Push(player)
	Data.Set(player, "Money", 20000)
	local vendor = block("Vendor", Vector3.new(3, 5, 3), Vector3.new(30, 2.5, 14))
	local open = Instance.new("ProximityPrompt")
	open.Parent = vendor
	client("shop", "buy", "AssaultRifle", 4000, "t0")
	task.wait(0.6)
	eq("too far from a vendor: nothing sold", data.Inventory.AssaultRifle, nil)
	Shop.AddVendor(vendor, open)
	client("shop", "research", "AssaultRifle", 12000, "t0b")
	task.wait(0.6)
	eq("level 0 cannot research the rifle", data.Unlocked.AssaultRifle, nil)
	Data.Set(player, "SettlementLevel", 1)
	client("shop", "buy", "AssaultRifle", 4000, "t1")
	task.wait(0.6)
	eq("not researched yet: nothing sold", data.Inventory.AssaultRifle, nil)
	client("shop", "research", "AssaultRifle", 12000, "t2")
	ok("researched for 12,000", until_(2, function() return data.Unlocked.AssaultRifle == true and data.Money == 8000 end), data.Money)
	client("shop", "buy", "AssaultRifle", 1, "t3")
	task.wait(0.6)
	eq("a wrong price is refused", data.Money, 8000)
	client("shop", "buy", "AssaultRifle", 4000, "t4")
	client("shop", "buy", "AssaultRifle", 4000, "t4")
	ok("bought", until_(2, function() return data.Inventory.AssaultRifle == 1 end))
	task.wait(0.6)
	eq("the same request pays once", data.Money, 4000)
	client("shop", "buy", "AmmoMedium", 400, "t5")
	ok("rounds bought", until_(2, function() return data.Money == 3600 end), data.Money)
	client("equip", "AssaultRifle", "Weapon1")
	ok("equipped", until_(2, function() return data.Loadout.Weapon1 == "AssaultRifle" end), data.Loadout.Weapon1)
	client("slot", 1)
	ok("in the hands", until_(2, function() return character:GetAttribute("AKEquipped") == true end))
	eq("empty magazine", player:GetAttribute("AKMag"), 0)
	client("reload")
	ok("reloads from the bought box", until_(5, function() return (player:GetAttribute("AKMag") or 0) == 30 end), player:GetAttribute("AKMag"))
	client("slot", 0)

	-- ---------------------------------------------------------------- the windows
	for _, name in { "Inventory", "BlackMarket", "TitleOffice" } do
		local result = client("window", name)
		ok(name .. " window opens", result and result.Open, result and result.Error)
		if result and result.Texts then
			note(name .. ": " .. result.Texts)
		end
	end
	local gui = client("words")
	ok("no Romanian letters on screen", gui == "", gui)
end

-- Your own plot: free kits, Build Mode, growing, counting, storage.
local function settlement(player)
	local Services = game.ServerScriptService.Server.Services
	local Data = require(Services.DataService)
	local Plots = require(Services.PlotService)
	local Travel = require(Services.TravelService)
	local Items = require(Services.WorldItemService)
	local PlotGrid = require(RS.Shared.Plot)
	local Kits = require(RS.Shared.Kits)
	local function client(...)
		return tool:InvokeClient(player, ...)
	end
	local data = Data.Get(player)
	eq("no plot before the first title", _G.PlotAtStart, false)
	Data.Set(player, "SettlementLevel", 1)
	ok("the first title gives a plot", until_(3, function() return Plots.Of(player) ~= nil end))
	local yard = Plots.Of(player)
	if not yard then
		return
	end
	eq("the plot knows its owner", yard.Part:GetAttribute("OwnerUserId"), player.UserId)
	eq("a free shelter", data.Stash.SS456, 1)
	eq("two free planters", data.Stash.SS565, 2)
	local first, last, depth = PlotGrid.Area(1)
	note("land at level 1: " .. (last - first + 1) .. " x " .. depth .. " cells")

	client("build", "place", "farm1", first, 5, 0, "far")
	task.wait(0.4)
	eq("no building from far away", next(data.Base.Placed), nil)
	Travel.Send(player, "Settlement")
	local root = player.Character.HumanoidRootPart
	ok("arrives on the own plot", until_(4, function()
		local at = yard.Frame:PointToObjectSpace(root.Position)
		return math.abs(at.X) < 12 and math.abs(at.Z + 56) < 10
	end), tostring(yard.Frame:PointToObjectSpace(root.Position)))
	local look = yard.Frame:VectorToObjectSpace(root.CFrame.LookVector)
	ok("and looks at it", look.Z > 0.9, tostring(look))

	client("build", "place", "farm1", first, 5, 0, "p1")
	ok("a planter is placed", until_(3, function() return next(data.Base.Placed) ~= nil end))
	client("build", "place", "farm1", first, 5, 0, "p1")
	task.wait(0.3)
	eq("the same request places once", data.Stash.SS565, 1)
	client("build", "place", "farm1", first, 5, 0, "p2")
	task.wait(0.3)
	eq("not on top of another", data.Stash.SS565, 1)
	client("build", "place", "house5", first, 5, 0, "p3")
	client("build", "place", 5, "x", nil, {}, "p4")
	client("build", "store", { 1 })
	client("build", "nonsense")
	task.wait(0.3)
	local count = 0
	local key
	for name in data.Base.Placed do
		key = name
		count += 1
	end
	eq("bad requests change nothing", count, 1)
	local shown = yard.Shown[key]
	ok("the model stands on the plot", shown and shown.Model.Parent == yard.Folder)
	local want = yard.Frame * PlotGrid.Offset(Kits.ByKey.farm1, first, 5, 0)
	ok("in the right place", shown and (shown.Model.PrimaryPart.Position * Vector3.new(1, 0, 1) - want.Position * Vector3.new(1, 0, 1)).Magnitude < 1.5)
	client("build", "move", key, first, 7, 1)
	ok("moves and turns", until_(2, function() return data.Base.Placed[key] and data.Base.Placed[key].Y == 7 and data.Base.Placed[key].R == 1 end))

	-- growing: a sprout from the storage, then one carried by hand
	data.Base.Placed[key].T = 0
	data.Stash.SS526 = 1
	root.CFrame = yard.Frame * PlotGrid.Offset(Kits.ByKey.farm1, first, 7, 1) * CFrame.new(0, 4, -7)
	task.wait(0.3)
	client("station", "plant", key, "SS526")
	ok("planted from the storage", until_(2, function() return data.Base.Placed[key].P ~= nil end))
	eq("the sprout is used", data.Stash.SS526, nil)
	ok("the plant is visible", until_(6, function() return yard.Shown[key].Plant ~= nil end))
	data.Base.Clock += 11 * 60
	ok("ripe after its time", until_(6, function() return data.Base.Placed[key].P.V[1] ~= nil end))
	client("station", "collect", key)
	ok("a jar in the bag", until_(2, function() return (data.Inventory.SS538 or 0) >= 1 end), data.Inventory.SS538)
	client("station", "clear", key)
	ok("cleared", until_(2, function() return data.Base.Placed[key].P == nil end))
	local sprout = Items.PlaceCargo("SS527", CFrame.new(root.Position + Vector3.new(0, 0, 3)), { Location = "Settlement" })
	Items.Use(player, sprout.Id)
	ok("a sprout in both hands", until_(4, function() local held = Items.Held(player) return held and held.Item == "SS527" end))
	client("station", "plant", key, "SS527")
	ok("planted from the hands", until_(2, function() return data.Base.Placed[key].P and data.Base.Placed[key].P.S == "SS527" end))
	eq("hands are free again", Items.Held(player), nil)

	-- from far away nothing happens at a station
	root.CFrame = yard.Frame * CFrame.new(0, 4, 50)
	task.wait(0.3)
	data.Base.Clock += 60 * 60
	task.wait(4.5)
	local jars = data.Inventory.SS538 or 0
	client("station", "collect", key)
	task.wait(0.4)
	eq("too far to collect", data.Inventory.SS538 or 0, jars)

	-- counting
	data.Stash.SS034 = 1
	client("build", "place", "counting1", first + 5, 5, 0, "c1")
	local desk
	until_(2, function()
		for name, entry in data.Base.Placed do
			if entry.K == "counting1" then
				desk = name
			end
		end
		return desk ~= nil
	end)
	ok("a Counting Desk", desk ~= nil)
	if desk then
		data.Base.Placed[desk].T = 0
		data.Dirty = 10000
		root.CFrame = yard.Frame * PlotGrid.Offset(Kits.ByKey.counting1, first + 5, 5, 0) * CFrame.new(0, 4, -7)
		task.wait(0.4)
		local money = data.Money
		client("station", "count", desk, 10000, "n1")
		client("station", "count", desk, 10000, "n1")
		ok("a batch is counted", until_(2, function() return data.Base.Placed[desk].B ~= nil end))
		eq("the Dirty Cash is in the machine", data.Dirty, 0)
		client("station", "cash", desk, "n2")
		task.wait(0.3)
		eq("nothing before its time", data.Money, money)
		data.Base.Placed[desk].B[1].L = 1
		task.wait(2.5)
		client("station", "cash", desk, "n3")
		client("station", "cash", desk, "n3")
		ok("clean cash once", until_(2, function() return data.Money > money end))
		task.wait(0.3)
		note("10,000 Dirty Cash gives " .. data.Money - money)
		local paid = data.Money - money
		ok("the fee is taken", paid > 6000 and paid < 8000, paid)
	end

	-- storage and an upgrade
	data.Stash.SS615 = 1
	client("build", "place", "storage0", first, 1, 0, "s0")
	client("build", "place", "storage0", first, 1, 2, "s1")
	local chest
	until_(2, function()
		for name, entry in data.Base.Placed do
			if entry.K == "storage0" then
				chest = name
			end
		end
		return chest ~= nil
	end)
	ok("the starter stash", chest ~= nil)
	eq("not with its front against the edge", chest and data.Base.Placed[chest].R, 2)
	if chest then
		root.CFrame = yard.Frame * PlotGrid.Offset(Kits.ByKey.storage0, first, 1, 2) * CFrame.new(0, 4, -7)
		task.wait(0.4)
		data.Inventory.Bandage = 3
		client("station", "deposit", chest, "Bandage", 2)
		ok("bandages stored", until_(2, function() return data.Stash.Bandage == 2 end), data.Stash.Bandage)
		client("station", "withdraw", chest, "Bandage", 1)
		ok("one taken back", until_(2, function() return data.Inventory.Bandage == 2 end), data.Inventory.Bandage)
	end
	local farm = client("open", key)
	ok("the farm window opens", farm and farm.Open, farm and farm.Error)
	note("farm window: " .. tostring(farm and farm.Texts))
	for name, station in { counting = desk, storage = chest } do
		if station then
			local seen = client("open", station)
			ok("the " .. name .. " window opens", seen and seen.Open, seen and seen.Error)
			note(name .. " window: " .. tostring(seen and seen.Texts))
		end
	end
	root.CFrame = yard.Frame * CFrame.new(0, 4, 0)
	task.wait(0.5)
	local mode = client("buildmode", "farm1", first + 8, 8)
	ok("Build Mode opens", mode and mode.Open, mode and mode.Error)
	ok("the camera goes up", mode and mode.Height and mode.Height > 25, mode and mode.Height)
	ok("the preview is green", mode and mode.Fits, mode and mode.Reason)
	ok("the preview is red outside the land", mode and mode.Outside == false, mode and mode.Outside)
	ok("Build Mode closes", mode and mode.Closed)
	ok("the player walks again", mode and mode.Subject)
	note("Build Mode: " .. tostring(mode and mode.Texts))
	client("build", "store", desk)
	ok("the desk goes back into the storage", until_(2, function() return data.Stash.SS034 == 1 end), data.Stash.SS034)
	ok("its model is gone", until_(2, function() return yard.Shown[desk] == nil end))
end

-- A disposable corner of a city: one home with an alarm, a buyer, a bank desk, a job board and three doors.
local function night(player)
	local CollectionService = game:GetService("CollectionService")
	local Services = game.ServerScriptService.Server.Services
	local Data = require(Services.DataService)
	local Inventory = require(Services.InventoryService)
	local Items = require(Services.WorldItemService)
	local Loot = require(Services.LootService)
	local Travel = require(Services.TravelService)
	local Shift = require(Services.ShiftService)
	local Alarm = require(Services.AlarmService)
	local Death = require(Services.DeathService)
	local Desks = require(Services.DeskService)
	local Bag = require(RS.Shared.Items.Bag)
	local Rules = require(RS.Shared.Rules)
	local data = Data.Get(player)
	local function client(...)
		return tool:InvokeClient(player, ...)
	end
	local function root()
		return player.Character.HumanoidRootPart
	end
	local function tagged(tag, name, size, at, attributes)
		local part = block(name, size, at, "8A5CC8")
		for key, value in attributes or {} do
			part:SetAttribute(key, value)
		end
		CollectionService:AddTag(part, tag)
		return part
	end
	local function stand(x, z)
		Actions.Place(player.Character, CFrame.new(BASE + Vector3.new(x, 3.2, z)))
		task.wait(0.45)
	end
	block("CityFloor", Vector3.new(420, 2, 160), Vector3.new(300, -1, 0), "3A3550")
	local zone = tagged("AlarmZone", "HomeZone", Vector3.new(16, 12, 16), Vector3.new(140, 6, 0), { Building = "Test Home" })
	zone.CanCollide, zone.CanQuery, zone.Transparency = false, false, 1
	local fuse = tagged("AlarmBox", "FuseBox", Vector3.new(1, 1.4, 0.4), Vector3.new(127, 4, 0), { Building = "Test Home", Kind = "home", Title = "Test Home" })
	tagged("AlarmBox", "BankBox", Vector3.new(1, 1.4, 0.4), Vector3.new(127, 4, 30), { Building = "Skibidi Springs Bank", Kind = "store" })
	local counter = tagged("FenceStop", "Counter", Vector3.new(4, 3, 1.6), Vector3.new(180, 1.5, 0), { Site = "Sunset" })
	local receiver = tagged("CargoReceiver", "Receiver", Vector3.new(4, 3, 1.6), Vector3.new(200, 1.5, 0), { Site = "Midnight" })
	local bank = tagged("BankDesk", "BankDesk", Vector3.new(4, 3, 1.6), Vector3.new(220, 1.5, 0))
	local board = tagged("JobBoard", "JobBoard", Vector3.new(3, 5, 0.4), Vector3.new(240, 2.5, 0))
	tagged("CourierDepot", "Depot", Vector3.new(4, 0.6, 4), Vector3.new(250, 0.3, 14), { Title = "Taco Depot" })
	for index = 1, 3 do
		tagged("DeliveryPoint", "Door" .. index, Vector3.new(3, 6, 0.4), Vector3.new(370 + index * 32, 3, 12), { Title = "Door " .. index })
	end
	local anchor = block("CityCabinet", Vector3.new(3, 2.4, 1.6), Vector3.new(144, 1.2, 4))
	local face = block("CityLoot", Vector3.new(0.4, 0.2, 0.4), Vector3.new(144, 1.6, 3.1))
	face.Transparency, face.CanCollide, face.CanQuery = 1, false, false
	face.CFrame = CFrame.new(face.Position) * CFrame.Angles(math.rad(90), 0, 0)
	local drawer = Loot.Register({ Kind = "Small", Anchor = face, Title = "Home Drawer", Theme = "Kitchen", Location = "City", Ignore = { anchor } })
	task.wait(0.5)

	-- ---------------------------------------------------------------- the day
	eq("an empty city has no shift", workspace:GetAttribute("CityMode"), nil)
	client("travel", "City", "Solo", "Day", "Citizen")
	task.wait(0.5)
	ok("no trip without an exit gate", player:GetAttribute("Location") ~= "City", player:GetAttribute("Location"))
	local answer = Shift.Ask(player, "Day", "Criminal", 1)
	eq("no crime in the Day Shift", answer, nil)
	Travel.Send(player, "City", "Solo", Shift.Ask(player, "Day", "Citizen", 1))
	eq("Day Shift", workspace:GetAttribute("CityMode"), "Day")
	eq("a citizen", player:GetAttribute("Role"), "Civil")
	stand(144, 1)
	Loot.Search(player, drawer)
	task.wait(0.4)
	eq("drawers stay closed by day", client("windows"), 0)
	eq("no alarm by day", Alarm.State("Test Home"), "Armed")
	stand(180, -4)
	Desks.Open(player, "Sell", counter)
	task.wait(0.4)
	eq("no buyer by day", client("windows"), 0)
	eq("players cannot be hurt by day", Shift.CanHurt(player, { GetAttribute = function() return "City" end }), false)
	-- an accident by day costs nothing
	Inventory.Give(player, "Bandage", 2)
	local bandages = data.Inventory.Bandage
	Death.Settle(player, root().Position, "City", "Combat", "t-day")
	eq("a Day accident takes nothing", data.Inventory.Bandage, bandages)
	eq("and uses up nothing", data.Deaths and data.Deaths.Used or 0, 0)

	stand(220, -4)
	data.Bank = nil
	Desks.Open(player, "Bank", bank)
	local seen = client("desk", "open")
	ok("the bank window opens", seen.Open, seen.Texts)
	eq("an account", data.Bank, 0)
	data.Money = 1000
	client("desk", "deposit", 600, "b1")
	client("desk", "deposit", 600, "b1")
	eq("one deposit", data.Bank .. "/" .. data.Money, "600/400")
	seen = client("desk", "withdraw", 100, "b2")
	eq("one withdrawal", data.Bank .. "/" .. data.Money, "500/500")
	note("bank window: " .. tostring(seen.Texts))
	client("closeDesk")

	stand(240, -4)
	Desks.Open(player, "Jobs", board)
	task.wait(0.4)
	seen = client("desk", "nothing")
	ok("the job window opens", seen.Open, seen.Texts)
	note("job window: " .. tostring(seen.Texts))
	client("desk", "job", "courier")
	local run_ = Desks.Contract(player)
	ok("a contract", run_ ~= nil)
	if run_ then
		local card = client("card", "JobCard")
		ok("the job card shows", card.Open, card.Texts)
		note("job card: " .. card.Texts)
		local money = data.Money
		local function carry()
			local start = run_.From.Position
			Actions.Place(player.Character, CFrame.lookAt(start + Vector3.new(0, 2.9, -4.6), start + Vector3.new(0, 2.9, 0)))
			task.wait(0.5)
			local part = run_.From
			local slot = ((player.UserId % 5) - 2) * 1.8
			Actions.Place(player.Character, CFrame.new(start + Vector3.new(slot, 2.9, -4.2)) * CFrame.Angles(0, math.pi, 0))
			task.wait(0.5)
			Items.Use(player, run_.Parcel)
			return until_(4, function() return Items.Held(player) ~= nil and run_.Contract.Loaded end), part
		end
		ok("the parcel is in the hands", carry())
		local stop = run_.Places[run_.Contract.Stops[1].Key]
		Actions.Place(player.Character, CFrame.new(stop.Position + Vector3.new(0, 0.2, -4)))
		Desks.Deliver(player, stop)
		ok("too fast for a delivery", data.Money == money, data.Money)
		local wrong = nil
		for _, place in run_.Places do
			if place ~= stop then
				wrong = place
			end
		end
		Actions.Place(player.Character, CFrame.new(wrong.Position + Vector3.new(0, 0.2, -4)))
		task.wait(0.3)
		Desks.Deliver(player, wrong)
		ok("the wrong door does not pay", data.Money == money, data.Money)
		Actions.Place(player.Character, CFrame.new(stop.Position + Vector3.new(0, 0.2, -4)))
		task.wait(math.max(0.3, run_.Contract.Stops[1].Distance / Rules.Jobs.MaxSpeed))
		Desks.Deliver(player, stop)
		ok("the right door pays", data.Money > money, data.Money)
		eq("empty hands", Items.Held(player), nil)
		local after = data.Money
		Desks.Deliver(player, stop)
		eq("only once", data.Money, after)
		client("act", "canceljob")
		ok("cancelled", until_(2, function() return Desks.Contract(player) == nil end))
		ok("the card is gone", until_(2, function() return not client("card", "JobCard").Open end))
	end
	Travel.Send(player, "Settlement")
	task.wait(0.4)
	eq("the city is empty again", workspace:GetAttribute("CityMode"), nil)

	-- ---------------------------------------------------------------- the night
	Travel.Send(player, "City", "Solo", Shift.Ask(player, "Night", "Criminal", 1))
	eq("Night Shift", workspace:GetAttribute("CityMode"), "Night")
	eq("a criminal", player:GetAttribute("Role"), "Criminal")
	stand(127, -3)
	Alarm.Work(player, "Skibidi Springs Bank")
	ok("the bank has no fuse box", fuse:FindFirstChild("FusePrompt") ~= nil and stage.BankBox:FindFirstChild("FusePrompt") == nil)
end
local function night2(player)
	local Services = game.ServerScriptService.Server.Services
	local Data = require(Services.DataService)
	local Inventory = require(Services.InventoryService)
	local Items = require(Services.WorldItemService)
	local Loot = require(Services.LootService)
	local Travel = require(Services.TravelService)
	local Shift = require(Services.ShiftService)
	local Alarm = require(Services.AlarmService)
	local Death = require(Services.DeathService)
	local Desks = require(Services.DeskService)
	local Rules = require(RS.Shared.Rules)
	local data = Data.Get(player)
	local function client(...)
		return tool:InvokeClient(player, ...)
	end
	local function stand(x, z)
		Actions.Place(player.Character, CFrame.new(BASE + Vector3.new(x, 3.2, z)))
		task.wait(0.45)
	end
	stand(127, -3)
	Alarm.Work(player, "Test Home")
	task.wait(0.4)
	local card = client("card", "FuseBox")
	ok("the fuse box opens", card.Open, card.Texts)
	ok("the hands are busy", player.Character:GetAttribute("HandsBusy") == "FuseBox")
	note("fuse box: " .. tostring(client("fuse")))
	eq("alarm cut before the break-in", Alarm.State("Test Home"), "Off")
	ok("the hands are free", until_(2, function() return player.Character:GetAttribute("HandsBusy") == nil end))
	ok("the card closes", not client("card", "FuseBox").Open)
	stand(140, 0)
	task.wait(0.6)
	eq("a quiet visit", Alarm.State("Test Home"), "Off")
	eq("not wanted", player:GetAttribute("Wanted"), nil)
	stand(100, 0)
	Alarm.Reset("Test Home")
	stand(140, 0)
	ok("the next break-in starts the clock", until_(2, function() return Alarm.State("Test Home") == "Counting" end), Alarm.State("Test Home"))
	task.wait(0.3)
	card = client("card", "AlarmCard")
	ok("the countdown shows", card.Open, card.Texts)
	note("alarm card: " .. card.Texts)
	local first = client("city", "alarm").Until
	stand(100, 0)
	stand(140, 0)
	eq("one countdown for all entries", client("city", "alarm").Until, first)
	ok("siren after ten seconds", until_(12, function() return Alarm.State("Test Home") == "Ringing" end), Alarm.State("Test Home"))
	eq("wanted once", player:GetAttribute("Wanted"), 1)

	-- a drawer of the home, at night
	stand(144, 0.6)
	client("look", BASE + Vector3.new(144, 1.6, 3.1))
	local before = client("windows")
	for _, box in { Loot } do
		local prompt = stage.CityLoot:FindFirstChild("SearchPrompt", true)
		ok("the drawer has its prompt", prompt ~= nil and prompt.Enabled)
	end
	eq("no window yet", before, 0)

	-- selling
	data.Inventory.SS001, data.Inventory.Bandage = 2, 4
	data.Dirty = 0
	for id in table.clone(data.Inventory) do
		local item = require(RS.Shared.Items.Registry).ById[id]
		if item and item.Dirty then
			data.Inventory[id] = nil
		end
	end
	Inventory.Push(player)
	stand(180, -4)
	Desks.Open(player, "Sell", stage.Counter)
	task.wait(0.4)
	local seen = client("desk", "quote", { SS001 = 2 })
	ok("the buyer's window opens", seen.Open, seen.Texts)
	note("buyer: " .. tostring(seen.Texts))
	local quote = data.Quote
	ok("a price", quote ~= nil and quote.Total > 0)
	if quote then
		client("desk", "sell", quote.Id, "n1")
		client("desk", "sell", quote.Id, "n1")
		eq("the goods are gone", data.Inventory.SS001, nil)
		local pile = workspace.LostBags:FindFirstChild("DirtyCash")
		ok("cash on the counter", pile ~= nil and pile:GetAttribute("Amount") == quote.Total)
		eq("not in the pocket yet", data.Dirty, 0)
		local count = 0
		for _, child in workspace.LostBags:GetChildren() do
			count += if child.Name == "DirtyCash" then 1 else 0
		end
		eq("one stack for one sale", count, 1)
		if pile then
			local take = Death.TakeCash[pile]
			take(player)
			take(player)
			eq("picked up once", data.Dirty, quote.Total)
		end
	end
	client("closeDesk")
	-- a crate at the receiver
	Items.PlaceCargo("SS520", CFrame.new(BASE + Vector3.new(200, 1.2, -9)), { Location = "City" })
	stand(200, -13)
	Actions.Place(player.Character, CFrame.new(BASE + Vector3.new(200, 3.2, -13)) * CFrame.Angles(0, math.pi, 0))
	task.wait(0.4)
	for _, model in workspace.WorldItems:GetChildren() do
		if model:GetAttribute("Item") == "SS520" and (model:GetPivot().Position - Actions.Where(player.Character)).Magnitude < 8 then
			Items.Use(player, model:GetAttribute("ThingId"))
		end
	end
	ok("a crate in the hands", until_(4, function() return Items.Held(player) ~= nil end))
	Actions.Place(player.Character, CFrame.new(BASE + Vector3.new(200, 3.2, -4)))
	task.wait(1.2)
	Desks.SellCargo(player, stage.Receiver)
	eq("the crate is sold", Items.Held(player), nil)
	local pile = workspace.LostBags:FindFirstChild("DirtyCash")
	local level = player:GetAttribute("CriminalLevel") or 0
	eq("its price", pile and pile:GetAttribute("Amount"), math.floor(25000 * 0.4 * (1 + 0.1 + Rules.Sales.Criminal[level]) + 0.5))
	if pile then
		pile:Destroy()
	end

	-- three protected deaths, then a real one
	local op = 0
	local function die()
		op += 1
		return Death.Settle(player, Actions.Where(player.Character), "City", "Combat", "n-death" .. op)
	end
	stand(300, -20)
	data.Inventory = { AssaultRifle = 1, Bandage = 4, SS502 = 1, SS001 = 1, AmmoMedium = 2 }
	data.Loadout = { Weapon1 = "AssaultRifle", Armor = "SS502", Quick = {}, Pocket = { ["1"] = "Bandage", ["4"] = "SS001" } }
	data.Mags = { Weapon1 = { Id = "AssaultRifle", Rounds = 12 } }
	data.VestWear = { SS502 = 20 }
	data.Deaths = { Used = 0 }
	data.Dirty = 300
	Inventory.Push(player)
	for index = 1, 3 do
		eq("protected death " .. index, die().Kind, "Protected")
	end
	eq("gear is still there", data.Loadout.Weapon1 .. data.Loadout.Armor, "AssaultRifleSS502")
	task.wait(0.4)
	card = client("card", "DeathCard")
	ok("the card explains it", card.Open, card.Texts)
	note("death card: " .. card.Texts)
	eq("the fourth is real", die().Kind, "Lost")
	eq("the green cell stays", data.Inventory.Bandage, 4)
	eq("the rifle is gone", data.Inventory.AssaultRifle, nil)
	local bag = workspace.LostBags:FindFirstChild("LostBag")
	ok("a bag lies there", bag ~= nil)
	task.wait(0.3)
	local note_ = client("card", "DeathCard")
	note("death card: " .. note_.Texts)
	if bag then
		local point
		for _, part in bag:GetChildren() do
			if part.Name:find("^Lost Bag") then
				point = part
			end
		end
		local prompt = point:FindFirstChild("SearchPrompt", true)
		ok("the bag can be opened", prompt ~= nil and prompt.Enabled)
		Actions.Place(player.Character, CFrame.lookAt(point.Position + Vector3.new(0, 2.2, -4), point.Position + Vector3.new(0, 2.2, 0)))
		task.wait(0.5)
		_G.LostBag = { Prompt = prompt, Name = point.Name }
		local opened = Death.Open and Death.Open(player, bag)
		ok("the bag opens", opened, opened)
		task.wait(0.5)
		eq("a window with the lost things", client("windows"), 1)
		-- everything shows up, then it is taken piece by piece
		local got = until_(20, function()
			local state = client("lastDrawer")
			return state and not table.find(state.Items, "?")
		end)
		ok("every item is found", got)
		local list = client("lastDrawer").Items
		for index, id in list do
			if id ~= "-" then
				client("takeDrawer", point.Name, index, id)
				task.wait(0.25)
			end
		end
		eq("the rifle is back", data.Inventory.AssaultRifle, 1)
		eq("both ammo boxes in one move", data.Inventory.AmmoMedium, 2)
		eq("a worn vest stays worn", data.VestWear and data.VestWear.SS502, 20)
		eq("twelve rounds came back", (data.Loose.AmmoMedium or 0) >= 12, true)
		ok("the empty bag disappears", until_(2, function() return bag.Parent == nil end))
	end
	-- a ticket, asked
	data.Inventory.SS645 = 1
	data.Loadout.Pocket = { ["4"] = "SS001" }
	data.AutoProtect = false
	Inventory.Push(player)
	local asked = die()
	eq("asks for the ticket", asked.Kind, "Choose")
	task.wait(0.4)
	card = client("card", "DeathCard")
	ok("the question shows", card.Open, card.Texts)
	note("question: " .. card.Texts)
	client("act", "ticket", true)
	ok("the ticket saves the cell", until_(2, function() return data.Inventory.SS001 == 1 and data.Inventory.SS645 == nil end))
	-- leaving ends the streak
	Travel.Send(player, "Settlement")
	task.wait(0.5)
	eq("no longer wanted", player:GetAttribute("Wanted"), nil)
	eq("no criminal level outside", player:GetAttribute("CriminalLevel"), nil)
	card = client("card", "VisitCard")
	ok("the summary shows", card.Open, card.Texts)
	note("visit: " .. card.Texts)
	-- the world map knows the shifts
	RS.Remotes.OpenWorldMap:FireClient(player, { Current = "Settlement", SettlementUnlocked = true, City = Shift.Info(player) })
	task.wait(0.6)
	local map = client("worldmap")
	ok("the world map opens", map.Open, map.Error or map.Texts)
	note("world map: " .. tostring(map.Texts))
end

-- Saved plans and a Rebirth, on the temporary profile of this test only.
local function cycle(player)
	local Services = game.ServerScriptService.Server.Services
	local Data = require(Services.DataService)
	local Plots = require(Services.PlotService)
	local Travel = require(Services.TravelService)
	local Items = require(Services.WorldItemService)
	local Death = require(Services.DeathService)
	local PlotGrid = require(RS.Shared.Plot)
	local Kits = require(RS.Shared.Kits)
	local function client(...)
		return tool:InvokeClient(player, ...)
	end
	local data = Data.Get(player)
	Data.Set(player, "SettlementLevel", 4)
	data.Money = 10000000
	Data.Refresh(player)
	Travel.Send(player, "Settlement")
	ok("there is a plot", until_(3, function() return Plots.Of(player) ~= nil end))
	local yard = Plots.Of(player)
	ok("the land of level 4", until_(12, function() return yard.Land == 4 end), yard.Land)
	client("build", "sync")
	task.wait(0.4)
	-- a small base: a planter, four walls, a lamp
	data.Base.Placed, data.Stash = {}, {}
	local first = PlotGrid.Area(4)
	local fence
	for _, kit in Kits.List do
		if kit.Kind == "fence" and not fence and (kit.Tier or 1) == 1 then
			fence = kit
		end
	end
	data.Stash.SS565 = 3
	data.Stash[fence.Item] = 6
	client("build", "place", "farm1", first + 1, 4, 0, "cy1")
	task.wait(0.3)
	for index = 1, 4 do
		client("build", "place", fence.Key, first + 6 + index * fence.W, 10, 0, "cw" .. index)
		task.wait(0.3)
	end
	local count = 0
	for _ in data.Base.Placed do
		count += 1
	end
	eq("five things stand", count, 5)
	local root = player.Character.HumanoidRootPart
	root.CFrame = yard.Frame * CFrame.new(0, 4, 0)
	task.wait(0.4)
	note("window left open before Build Mode: " .. client("closeWindows"))
	local seen = client("layouts", "open")
	ok("the list of plans opens", seen.Open, seen.Error)
	seen = client("layouts", "save", "1", "Neon Yard")
	ok("a plan is saved", data.Layouts["1"] ~= nil and #data.Layouts["1"].Items == 5, seen.Error)
	note("plans: " .. tostring(seen.Texts))
	seen = client("layouts", "save", "1", "Other")
	eq("a full slot asks first", seen.State.Result.Why, "Confirm")
	seen = client("layouts", "show", "1", "All")
	eq("everything already stands", seen.State.Show and #seen.State.Show.Pieces, 0)
	-- the walls come down, the plan shows what is missing
	for key, entry in data.Base.Placed do
		if entry.K == fence.Key then
			client("build", "store", key)
			task.wait(0.25)
		end
	end
	data.Stash = {}
	seen = client("layouts", "show", "1", "All")
	local show = seen.State.Show
	eq("four pieces are missing", show and #show.Pieces, 4)
	eq("four ghosts on the land", seen.Ghosts, 4)
	note("plan view: " .. tostring(seen.Texts))
	local before = data.Money
	seen = client("layouts", "build", "1", "All", nil, show.Cost + 1, 4, "cb0")
	eq("a wrong price builds nothing", data.Money, before)
	client("layouts", "build", "1", "All", nil, show.Cost, 4, "cb1")
	ok("the plan is built", until_(2, function()
		local now = 0
		for _ in data.Base.Placed do
			now += 1
		end
		return now == 5
	end))
	eq("for the price shown", before - data.Money, show.Cost)
	client("layouts", "build", "1", "All", nil, show.Cost, 4, "cb1")
	eq("and only once", before - data.Money, show.Cost)
	ok("the models stand on the plot", until_(3, function()
		local now = 0
		for _ in yard.Shown do
			now += 1
		end
		return now == 5
	end))
	seen = client("layouts", "code", "1")
	local code = seen.State.Code
	ok("a code to share", typeof(code) == "string" and code:find("^SKIBI1%-") ~= nil, code)
	seen = client("layouts", "import", "2", code)
	ok("the code makes the same plan", data.Layouts["2"] ~= nil and #data.Layouts["2"].Items == 5)
	seen = client("layouts", "close")
	eq("the ghosts are gone", seen.Ghosts, 0)

	-- a Rebirth
	data.Dirty, data.Bank = 700, 9000
	data.Inventory = { Bandage = 2, SS645 = 1 }
	data.Loadout = { Quick = {}, Pocket = {} }
	require(Services.InventoryService).Push(player)
	local page = client("rebirth", "open")
	ok("the Rebirth page opens", page.Open, page.Error)
	ok("level 4 may do it", page.State.Ok, page.State.Reason)
	note("Rebirth page: " .. tostring(page.Texts))
	Data.Set(player, "SettlementLevel", 3)
	page = client("rebirth", "send", "commit", 0, "r-low")
	eq("not one level below", data.Rebirths, 0)
	Data.Set(player, "SettlementLevel", 4)
	-- things of the old cycle lying around
	local pile = Death.Cash(500, yard.Frame * CFrame.new(6, 1, 6), 60, "Settlement")
	pile:SetAttribute("By", player.UserId)
	local bags = Death.Drop({ { Id = "Bandage", Count = 1 } }, (yard.Frame * CFrame.new(-6, 1, 6)).Position, "Settlement", "Test Bag", player)
	ok("a bag lies there", #bags == 1)
	local cargo = Items.PlaceCargo("SS520", root.CFrame * CFrame.new(0, -1.6, -3.4), { Source = "test", Location = "Settlement" })
	task.wait(0.2)
	client("look", cargo and (root.CFrame * CFrame.new(0, -1.6, -3.4)).Position)
	Items.Use(player, cargo.Id)
	ok("carries cargo", until_(4, function() return Items.Held(player) ~= nil end))
	client("look", nil)
	local tickets = 1
	client("rebirth", "send", "commit", 0, "r-one")
	ok("the cycle ended", until_(3, function() return data.Rebirths == 1 end), data.Rebirths)
	client("rebirth", "send", "commit", 0, "r-one")
	client("rebirth", "send", "commit", 0, "r-two")
	eq("a repeated press does nothing", data.Rebirths, 1)
	eq("no money left", data.Money + (data.Bank or 0) + (data.Dirty or 0), 0)
	eq("no title left", data.SettlementLevel, 0)
	eq("the plot is free again", Plots.Of(player), nil)
	eq("the ticket stays", data.Inventory.SS645, tickets)
	eq("the bandages do not", data.Inventory.Bandage, nil)
	eq("the hands are empty", Items.Held(player), nil)
	eq("the cargo is gone", Items.Where(cargo.Id), "Gone")
	ok("the cash and the bag are gone", until_(1, function() return pile.Parent == nil and #workspace.LostBags:GetChildren() == 0 end), #workspace.LostBags:GetChildren())
	eq("the plan of the old base is kept", data.Layouts.auto and #data.Layouts.auto.Items, 5)
	eq("in the motel", player:GetAttribute("Location"), "Motel")
	page = client("rebirth", "open")
	eq("one token", page.State.Tokens, 1)
	client("rebirth", "send", "spend", "Economy", 1, "t1")
	client("rebirth", "send", "spend", "Luck", 1, "t2")
	eq("spent once", (data.Tree.Economy or 0) + (data.Tree.Luck or 0), 1)
	eq("cash on the scoreboard", player:GetAttribute("Money"), 0)
	client("rebirth", "close")
	-- the next cycle starts normally
	Data.Set(player, "SettlementLevel", 1)
	ok("a new plot for the new cycle", until_(3, function() return Plots.Of(player) ~= nil end))
	eq("and it is empty", next(data.Base.Placed), nil)
	eq("with the free shelter again", data.Stash.SS456, 1)
end

local function run(player)
	-- workspace attribute PlayParts, set in Edit: only these parts ("day night"); nothing means everything
	local wanted = workspace:GetAttribute("PlayParts")
	enter(player)
	local crew = require(game:GetService("ServerScriptService").PlayTestCrew)({ ok = ok, eq = eq, note = note, until_ = until_, tool = tool, BASE = BASE })
	local heists = require(game:GetService("ServerScriptService").PlayTestHeists)({ ok = ok, eq = eq, note = note, until_ = until_, tool = tool, BASE = BASE })
	local jobs = require(game:GetService("ServerScriptService").PlayTestJobs)({ ok = ok, eq = eq, note = note, until_ = until_, tool = tool, BASE = BASE })
	local pages = require(game:GetService("ServerScriptService").PlayTestPages)({ ok = ok, eq = eq, note = note, until_ = until_, tool = tool, BASE = BASE })
	local city = require(game:GetService("ServerScriptService").PlayTestCity)({ ok = ok, eq = eq, note = note, until_ = until_, tool = tool, BASE = BASE, heists = heists })
	if player ~= Players:GetPlayers()[1] then
		return -- the second client of a two-player run only follows
	end
	for _, entry in { { "main", main }, { "settlement", settlement }, { "day", night }, { "night", night2 }, { "cycle", cycle }, { "jobs", jobs }, { "pages", pages }, { "counter", crew.counter }, { "crew", crew.crew }, { "duo", crew.duo }, { "heists", heists.floor }, { "city", city } } do
		local part = entry[2]
		if typeof(wanted) == "string" and not table.find(string.split(wanted, " "), entry[1]) then
			continue
		end
		local good, err = xpcall(part, debug.traceback, player)
		if not good then
			ok("the test itself", false, err)
		end
	end
	finish()
end
Players.PlayerAdded:Connect(run)
for _, player in Players:GetPlayers() do
	task.spawn(run, player)
end
