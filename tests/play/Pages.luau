--!nocheck
-- Play test of the pages of the lobby dialog: missions, collection, settings, outfits and the first steps.
return function(kit)
	local ok, eq, note, until_, tool = kit.ok, kit.eq, kit.note, kit.until_, kit.tool
	local Services = game:GetService("ServerScriptService").Server.Services
	local Data = require(Services.DataService)
	local Inventory = require(Services.InventoryService)
	local Missions = require(Services.MissionService)
	local Shift = require(Services.ShiftService)
	local Travel = require(Services.TravelService)

	return function(player)
		local data = Data.Get(player)
		local function client(...)
			return tool:InvokeClient(player, ...)
		end
		local function page(name)
			local result = client("page", name)
			ok("page " .. name .. " opens", result.Open, result.Error)
			return result
		end

		-- missions
		data.Missions.Daily = { { Id = "d_jobs", Have = 0 }, { Id = "d_loot", Have = 0 }, { Id = "d_exits", Have = 0 } }
		data.Missions.DaySwap, data.Missions.Bonus = nil, nil
		client("fire", "MissionAction", "open")
		local shown = page("MISSIONS")
		ok("three missions", shown.Texts:find("Honest Hustle") and shown.Texts:find("Sticky Fingers") and shown.Texts:find("Round Trip"), shown.Texts)
		note("missions: " .. shown.Texts)
		local xp = data.Season.XP
		Shift.Note(player, "Jobs", 2)
		until_(2, function() return data.Missions.Daily[1].Done end)
		ok("a mission pays season XP", data.Season.XP >= xp + 80, data.Season.XP - xp)
		task.wait(0.7)
		shown = client("page", "MISSIONS")
		ok("the page shows it", shown.Texts:find("Done"), shown.Texts)
		client("fire", "MissionAction", "swap", "d_loot")
		task.wait(0.3)
		ok("a swap brings a calm one", data.Missions.Daily[2].Id ~= "d_loot" and data.Missions.DaySwap)
		local now = data.Missions.Daily[2].Id
		client("fire", "MissionAction", "swap", "d_exits")
		task.wait(0.3)
		eq("the second swap is refused", data.Missions.Daily[3].Id, "d_exits")
		eq("and changes nothing", data.Missions.Daily[2].Id, now)
		shown = client("page", "MISSIONS", "Achievements")
		ok("achievements", shown.Texts:find("Millionaire") and shown.Texts:find("Seven of Seven"), shown.Texts)
		Inventory.Give(player, "Bandage", 1)
		ok("a new item enters the collection", until_(2, function() return data.Index.Bandage end))
		task.wait(0.8)
		shown = client("page", "MISSIONS", "Collection")
		ok("the collection counts", (tonumber(shown.Texts:match("(%d+) of %d+ found")) or 0) >= 1, shown.Texts)
		ok("only the rows on the screen are made", shown.Cells and shown.Cells > 5 and shown.Cells < 40, shown.Cells)
		note("collection: " .. shown.Texts)

		-- leaving through a checkpoint counts, being sent away does not
		local exits = data.Missions.Total.Exits or 0
		Travel.Send(player, "City", "Solo", { Ok = true, Go = "Enter", Mode = "Night", Role = "Criminal", Squad = 1 })
		until_(3, function() return player:GetAttribute("Location") == "City" end)
		Shift.Visit(player).Loot = 500
		Travel.Open(player)
		client("travel", "Motel")
		ok("home again", until_(4, function() return player:GetAttribute("Location") == "Motel" end))
		task.wait(0.3)
		eq("one checkpoint exit", (data.Missions.Total.Exits or 0) - exits, 1)
		ok("first extraction", data.Missions.Got.extraction ~= nil)
		Travel.Send(player, "City", "Solo", { Ok = true, Go = "Enter", Mode = "Night", Role = "Criminal", Squad = 1 })
		task.wait(0.4)
		Travel.Send(player, "Motel")
		task.wait(0.4)
		eq("the service moving somebody is no exit", (data.Missions.Total.Exits or 0) - exits, 1)

		-- settings
		shown = page("SETTINGS")
		ok("the settings are listed", shown.Texts:find("Field of view") and shown.Texts:find("Reduced motion"), shown.Texts)
		note("settings: " .. shown.Texts)
		local set = client("setting", "Fov", 84)
		eq("the camera hears it", set.BaseFov, 84)
		client("setting", "Scale", 110)
		set = client("setting", "Calm", true)
		eq("reduced motion", set.Calm, true)
		eq("interface size", set.InterfaceScale, 1.1)
		ok("saved on the server", until_(3, function() return data.Settings.Fov == 84 and data.Settings.Calm == true and data.Settings.Scale == 110 end))
		task.wait(0.2)
		client("fire", "SettingsAction", { Fov = 9999, Scale = "big" })
		task.wait(0.3)
		eq("nonsense is cut", data.Settings.Fov, 92)
		client("setting", "Fov", 77)
		client("setting", "Scale", 100)
		client("setting", "Calm", false)
		ok("back to normal", until_(3, function() return data.Settings.Fov == 77 and data.Settings.Calm == false end))

		-- outfits
		data.Presets = nil
		data.Inventory = { Pistol = 1, AssaultRifle = 1, SS420 = 1, Bandage = 2 }
		data.Loadout = { Weapon1 = "AssaultRifle", Weapon2 = "Pistol", Backpack = "SS420", Quick = { ["1"] = "Bandage" }, Pocket = {} }
		Inventory.Push(player)
		page("OUTFITS")
		client("fire", "PresetAction", "save", "2", false)
		task.wait(0.3)
		ok("saved", data.Presets and data.Presets["2"])
		client("fire", "InventoryAction", "unequip", "Weapon1")
		task.wait(0.2)
		eq("rifle off", data.Loadout.Weapon1, nil)
		client("fire", "PresetAction", "equip", "2")
		task.wait(0.3)
		eq("rifle on", data.Loadout.Weapon1, "AssaultRifle")
		data.Inventory.Bandage = nil
		data.Unlocked.Bandage = true
		data.Money = 100000
		client("fire", "PresetAction", "open")
		task.wait(0.3)
		shown = client("page", "OUTFITS", "2")
		ok("the page names what is missing", shown.Texts:find("Buy missing") and shown.Texts:find("Ready"), shown.Texts)
		note("outfits: " .. shown.Texts)
		client("fire", "PresetAction", "buy", "2", 100, "x1")
		task.wait(0.3)
		eq("not away from the trailer, not at a wrong price", data.Money, 100000)
		data.Duty = {}
		client("fire", "PresetAction", "equip", "2")
		task.wait(0.3)
		data.Duty = nil
		eq("not during a patrol", data.Loadout.Quick["1"], "Bandage")

		-- first steps
		data.Tutorial = nil
		local level = data.SettlementLevel
		data.SettlementLevel = 0
		client("fire", "MissionAction", "replay")
		client("page", nil)
		task.wait(0.4)
		local card = client("card", "GuideCard")
		ok("the card shows the first step", card.Open and card.Texts:find("Grab something"), card.Texts)
		Shift.Note(player, "Picked", 1)
		task.wait(1)
		card = client("card", "GuideCard")
		ok("then the next one", card.Open and card.Texts:find("Search a drawer"), card.Texts)
		client("setting", "Guide", false)
		card = client("card", "GuideCard")
		ok("the setting hides it", not card.Open)
		client("setting", "Guide", true)
		client("fire", "MissionAction", "skip")
		task.wait(0.4)
		card = client("card", "GuideCard")
		ok("skipped", not card.Open)
		data.SettlementLevel = level
	end
end
