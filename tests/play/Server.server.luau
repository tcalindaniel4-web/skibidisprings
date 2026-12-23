--!nocheck
-- Play test: only in play.project.json, never in the game project. Runs the real services with one real
-- client on a disposable platform far above the map. Results go to ReplicatedStorage.PlayReport.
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

local function main(player)
	local Services = game:GetService("ServerScriptService"):WaitForChild("Server"):WaitForChild("Services")
	local Data = require(Services.DataService)
	local Inventory = require(Services.InventoryService)
	local Items = require(Services.WorldItemService)
	local Loot = require(Services.LootService)
	local Shop = require(Services.BlackMarketService)
	local World = require(game.ServerScriptService.Server.Core.World)
	_G.PlotAtStart = require(Services.PlotService).Of(player) ~= nil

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
		character:PivotTo(CFrame.lookAt(at, Vector3.new(BASE.X + face.X, at.Y, BASE.Z + face.Z)))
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
	character:PivotTo(CFrame.new(BASE + Vector3.new(0, 3.2, 20)))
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
		character:PivotTo(CFrame.lookAt(Vector3.new(at.X, BASE.Y + 3.2, at.Z + 3.4), Vector3.new(at.X, BASE.Y + 3.2, at.Z)))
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

local function run(player)
	for _, part in { main, settlement } do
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
