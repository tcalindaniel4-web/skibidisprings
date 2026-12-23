--!strict
local Shared = game:GetService("ReplicatedStorage").Shared
local Registry = require(Shared.Items.Registry)
local Kits = require(Shared.Kits)
local Rules = require(Shared.Rules)
local KitModels = require(Shared.KitModels)
local Core = game:GetService("ServerScriptService").Server.Core
local Build = require(Core.Build)
local Migration = require(Core.Migration)

return function(t: any)
	local function profile(level: number, money: number?): any
		local data = { Money = money or 0, SettlementLevel = level, Rebirths = 0, Inventory = {}, Unlocked = {}, Base = {} } :: any
		Migration.Run(data)
		Build.Base(data)
		return data
	end

	-- every kit of the catalogue has a place in the list, and the other way round
	local seen = 0
	for _, item in Registry.Items do
		if item.Kit then
			seen += 1
			t.ok(item.Name .. " can be built", Kits.ByItem[item.Id] ~= nil, item.Kit)
		end
	end
	t.eq("one row per kit", #Kits.List, seen)
	for _, kit in Kits.List do
		local after = Kits.Next(kit)
		if after then
			t.ok(kit.Key .. " grows into a later stage", after.Stage > kit.Stage)
			local a, b = Registry.ById[kit.Item], Registry.ById[after.Item]
			t.ok(after.Key .. " never needs a lower level than " .. kit.Key, b.Level >= a.Level, b.Level .. " after " .. a.Level)
		end
		if kit.Kind == "building" or kit.Kind == "station" or kit.Kind == "farm" then
			local w = Build.Area(math.max(Registry.ById[kit.Item].Level, 1))
			local _, last, depth = Build.Area(math.max(Registry.ById[kit.Item].Level, 1))
			t.ok(kit.Key .. " fits the land of its level", kit.W <= last - w + 1 and kit.D <= depth - 2)
		end
	end

	-- every kit has a model that stays inside its cells and below its height
	local parts = 0
	for _, kit in Kits.List do
		if kit.Kind == "module" then
			continue
		end
		local ok, model = pcall(KitModels.Make, kit.Key, { Color = 3, Modules = { harvester = "SS556", irrigation = "SS203", door = "SS609" } })
		t.ok(kit.Key .. " has a model", ok, model)
		if not ok then
			continue
		end
		local w, d = kit.W * 2, kit.D * 2
		local out, tall = 0, 0
		for _, piece in (model :: any):GetChildren() do
			parts += 1
			for corner = 0, 7 do
				local half = piece.Size / 2
				local at = piece.CFrame * Vector3.new(if corner % 2 == 0 then half.X else -half.X, if corner // 2 % 2 == 0 then half.Y else -half.Y, if corner // 4 == 0 then half.Z else -half.Z)
				if piece:IsA("Part") and piece.Shape == Enum.PartType.Cylinder or piece:IsA("Part") and piece.Shape == Enum.PartType.Ball then
					continue
				end
				out = math.max(out, math.abs(at.X) - w, math.abs(at.Z) - d)
				tall = math.max(tall, at.Y)
			end
		end
		t.ok(kit.Key .. " stays in its cells", out <= 0.75, string.format("%.2f studs outside", out))
		t.ok(kit.Key .. " height", tall <= kit.H + 1, string.format("%.1f of %d", tall, kit.H))
	end
	t.note(parts .. " parts in all kit models")
	for id in { SS526 = 1, SS527 = 1, SS528 = 1, SS529 = 1, SS530 = 1, SS531 = 1 } do
		t.ok("plant " .. id, #KitModels.Plant(id, 1, 5):GetChildren() > 5)
	end

	-- land: about 20, 35, 60, 85 and 100 percent
	for level, want in { [1] = 0.2, [2] = 0.35, [4] = 0.6, [7] = 0.85, [10] = 1 } do
		local first, last, depth = Build.Area(level)
		local share = (last - first + 1) * depth / 900
		t.ok("land at level " .. level, math.abs(share - want) < 0.03, share)
	end

	-- first plot: shelter, stash and two planters, once
	local data = profile(1)
	t.eq("free shelter", data.Stash.SS456, 1)
	t.eq("free stash", data.Stash.SS615, 1)
	t.eq("free planters", data.Stash.SS565, 2)
	Build.Base(data)
	t.eq("not given twice", data.Stash.SS565, 2)
	t.eq("no plot, no free kits", profile(0).Stash.SS456, nil)

	local first = Build.Place(data, 1, "house1", 10, 4, 0, 100, "p1")
	t.ok("shelter placed", first.Ok, first.Reason)
	t.eq("kit used", data.Stash.SS456, nil)
	Build.Place(data, 1, "house1", 10, 4, 0, 100, "p1")
	t.eq("same request again builds nothing", data.Base.Next, 2)
	t.eq("no kit left", Build.Place(data, 1, "house1", 17, 6, 0, 100, "p2").Why, "Limit")
	t.eq("on top of it", Build.CanPlace(data, 1, "farm1", 11, 5, 0).Why, "Overlap")
	t.eq("outside the land", Build.CanPlace(data, 1, "farm1", 3, 4, 0).Why, "Area")
	t.eq("in the way in", Build.CanPlace(data, 1, "farm1", 14, 1, 0).Why, "Gate")
	t.eq("wrong numbers", Build.CanPlace(data, 1, "farm1", 10.5, 4, 0).Why, "Unknown")
	t.eq("not a number", Build.CanPlace(data, 1, "farm1", 0 / 0, 4, 0).Why, "Unknown")
	t.eq("wrong turn", Build.CanPlace(data, 1, "farm1", 16, 6, 9).Why, "Unknown")
	t.eq("unknown kit", Build.CanPlace(data, 1, "castle99", 16, 6, 0).Why, "Unknown")
	t.eq("level too low", Build.CanPlace(data, 1, "aura1", 16, 6, 0).Why, "Level")
	t.ok("first planter", Build.Place(data, 1, "farm1", 17, 5, 0, 100, "p3").Ok)
	t.ok("second planter", Build.Place(data, 1, "farm1", 20, 5, 0, 100, "p4").Ok)
	data.Stash.SS565 = 1
	t.eq("third planter", Build.CanPlace(data, 1, "farm1", 17, 8, 0).Why, "Creatures")
	data.Rebirths = 1
	t.ok("one more slot after a Rebirth", Build.CanPlace(data, 1, "farm1", 17, 8, 0).Ok)

	-- sealing something in is refused: the shelter faces the front, its door cells are 10..14 at row 3
	data = profile(2)
	data.Stash.SS037 = 10
	Build.Place(data, 2, "house1", 7, 6, 0, 100, "s1")
	local function fence(x: number, y: number): any
		return Build.Place(data, 2, "fence1", x, y, 0, 100, "f" .. x .. "/" .. y)
	end
	local refused = nil
	for x = 6, 12 do
		local result = fence(x, 4)
		if not result.Ok then
			refused = refused or result.Why
		end
	end
	for _, spot in { { 12, 5 }, { 12, 6 }, { 12, 7 }, { 12, 8 }, { 12, 9 }, { 11, 9 }, { 10, 9 }, { 9, 9 }, { 8, 9 }, { 7, 9 }, { 6, 9 }, { 6, 8 }, { 6, 7 }, { 6, 6 }, { 6, 5 } } do
		local result = fence(spot[1], spot[2])
		if not result.Ok then
			refused = refused or result.Why
		end
	end
	t.eq("a ring of fence is stopped before it closes", refused, "Sealed")
	t.eq("segments come from packs of ten", (data.Stash.SS037 or 0) * 10 + (data.Base.Loose.SS037 or 0), 100 - (function()
		local n = 0
		for _, entry in data.Base.Placed do
			n += if entry.K == "fence1" then 1 else 0
		end
		return n
	end)())

	-- move, store, construction time
	data = profile(3, 1e9)
	data.Stash.SmallHouse = 1
	data.Stash.SS569 = 1
	local made = Build.Place(data, 3, "house2", 7, 5, 0, 1000, "m1")
	t.ok("timber house", made.Ok, made.Reason)
	t.eq("not while it is being built", Build.Move(data, 3, made.Key, 8, 5, 0, 1001).Why, "Busy")
	local done = 1000 + Kits.ByKey.house2.Minutes * 60
	t.ok("then it moves, over its own old place", Build.Move(data, 3, made.Key, 8, 6, 1, done).Ok)
	t.eq("not during a raid", Build.Move(data, 3, made.Key, 7, 5, 0, done, true).Why, "Raid")
	t.eq("not stored during a raid", Build.Store(data, made.Key, true).Why, "Raid")
	t.ok("stored", Build.Store(data, made.Key).Ok)
	t.eq("kit is back", data.Stash.SmallHouse, 1)
	t.eq("stored twice", Build.Store(data, made.Key).Why, "Missing")
	t.eq("kit is back once", data.Stash.SmallHouse, 1)

	-- upgrade in place: next stage, fee, materials, never the kit twice
	made = Build.Place(data, 3, "house1", 7, 5, 0, 2000, "u1")
	t.ok("shelter", made.Ok, made.Reason)
	local quote = Build.UpgradeQuote(data, 3, made.Key, 2000)
	t.eq("research first", quote.Why, "Research")
	data.Unlocked.SmallHouse = true
	quote = Build.UpgradeQuote(data, 3, made.Key, 2000)
	t.eq("materials first", quote.Why, "Materials")
	data.Inventory.SS070 = 2 -- 6 timber
	data.Stash.SS066 = 2 -- 10 fasteners
	quote = Build.UpgradeQuote(data, 3, made.Key, 2000)
	t.ok("quote", quote.Ok, quote.Reason)
	local before = data.Money
	t.eq("old price", Build.Upgrade(data, 3, made.Key, quote.Cost - 1, 2000, "u2").Why, "Price")
	t.ok("upgraded", Build.Upgrade(data, 3, made.Key, quote.Cost, 2000, "u3").Ok)
	Build.Upgrade(data, 3, made.Key, quote.Cost, 2000, "u3")
	t.eq("paid once", before - data.Money, quote.Cost)
	t.eq("now a timber house", data.Base.Placed[made.Key].K, "house2")
	t.eq("timber used up", data.Inventory.SS070, nil)
	t.eq("four fasteners left over", data.Base.Units.fastener, 4)
	t.eq("no shelter kit comes back", data.Stash.SS456, nil)
	-- a bigger next stage that has no room is refused before anything is paid
	Build.Place(data, 3, "counting2", 12, 5, 0, 2000, "u4")
	local at = 2000 + Kits.ByKey.house2.Minutes * 60
	data.Unlocked.SS586 = true
	t.eq("level of the next stage", Build.UpgradeQuote(data, 3, made.Key, at).Why, "Level")
	t.eq("no room for the next stage", Build.UpgradeQuote(data, 5, made.Key, at).Why, "Overlap")

	-- modules
	local desk = nil
	for key, entry in data.Base.Placed do
		if entry.K == "counting2" then
			desk = key
		end
	end
	at = 1e6
	t.eq("module without owning it", Build.Install(data, 4, desk, "SS572", at).Why, "Kit")
	data.Inventory.SS572 = 2
	t.eq("module of a higher level", Build.Install(data, 3, desk, "SS572", at).Why, "Level")
	t.ok("speed module", Build.Install(data, 4, desk, "SS572", at).Ok)
	t.eq("socket is taken", Build.Install(data, 4, desk, "SS572", at).Why, "Taken")
	t.eq("one module used", data.Inventory.SS572, 1)
	t.eq("wrong host", Build.Install(data, 4, made.Key, "SS572", at).Why, "Host")
	t.ok("stored with its module", Build.Store(data, desk).Ok)
	t.eq("the module is back", data.Stash.SS572, 1)

	-- gate: only in the opening
	data = profile(2)
	data.Stash.SS600 = 1
	t.eq("gate anywhere else", Build.CanPlace(data, 2, "gate1", 8, 1, 0).Why, "GateSpot")
	t.ok("gate in the opening", Build.Place(data, 2, "gate1", Build.Gate.From, 1, 0, 1, "g1").Ok)

	-- the most a level 10 plot can carry is checked in a reasonable time
	data = profile(10)
	data.Stash.SS037 = 40
	local started = os.clock()
	local built = 0
	for x = 1, 30 do
		if Build.Place(data, 10, "fence1", x, 30, 0, 1, "z" .. x).Ok then
			built += 1
		end
	end
	t.eq("a back fence of thirty", built, 30)
	t.note(string.format("%.2f ms per checked fence segment", (os.clock() - started) * 1000 / 30))
	t.ok("fee below the kit price", Rules.Build.UpgradeFee < 1)
end
