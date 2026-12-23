--!strict
local Shared = game:GetService("ReplicatedStorage").Shared
local Registry = require(Shared.Items.Registry)
local Config = require(Shared.Config)
local Core = game:GetService("ServerScriptService").Server.Core
local Titles = require(Core.Titles)
local Shop = require(Core.Shop)
local Migration = require(Core.Migration)

return function(t: any)
	local function profile(money: number, level: number, rebirths: number?): any
		local data = { Money = money, SettlementLevel = level, Rebirths = rebirths or 0, Inventory = {}, Unlocked = {} } :: any
		Migration.Run(data)
		return data
	end
	-- first title: no deed, land at once
	local data = profile(1e9, 0)
	local first = Titles.Commit(data, 1, "a1", 100)
	t.ok("first title", first.Ok, first.Reason)
	t.eq("level 1", data.SettlementLevel, 1)
	t.eq("land of the first title is open", Titles.Land(data, 100), 1)
	t.eq("price paid once", 1e9 - data.Money, Config.SettlementTitles[1].Price)
	local again = Titles.Commit(data, 1, "a1", 100)
	t.eq("same request again charges nothing", data.Money, 1e9 - Config.SettlementTitles[1].Price)
	t.ok("same request gets the same answer", again.Ok)

	-- walk every title: the deed is taken, the wrong colour is refused
	data = profile(1e12, 0, 10)
	local now = 0
	for level, title in Config.SettlementTitles do
		now += 100000
		if title.Deed then
			t.eq(title.Name .. " without a deed", Titles.Quote(data, now).Why, "Deed")
			local deed
			for _, item in Registry.Items do
				if item.Deed == title.Deed then
					deed = item.Id
					break
				end
			end
			t.ok("a " .. title.Deed .. " deed exists", deed)
			if deed then
				data.Inventory[deed] = 1
			end
			local result = Titles.Commit(data, level, "w" .. level, now)
			t.ok(title.Name, result.Ok, result.Reason)
			t.eq(title.Name .. " takes the deed", data.Inventory[deed or ""] or 0, 0)
		else
			t.ok(title.Name, Titles.Commit(data, level, "w" .. level, now).Ok)
		end
		if level > 1 then
			t.eq("land of level " .. level .. " still builds", Titles.Land(data, now + 1), level - 1)
			t.eq("next title waits", Titles.Quote(data, now + 1).Why, if level == 10 then "Max" else "Busy")
			t.eq("land of level " .. level .. " opens", Titles.Land(data, now + Titles.Minutes[level] * 60), level)
		end
	end
	t.eq("nothing above level 10", Titles.Quote(data, now + 1e6).Why, "Max")

	-- vehicles: one copy, straight into the garage
	data = profile(1e8, 7)
	t.ok("Supercar research", Shop.Commit(data, "research", "Supercar", nil, Shop.Quote(data, "research", "Supercar").Cost, "v1").Ok)
	t.ok("Supercar purchase", Shop.Commit(data, "buy", "Supercar", nil, Shop.Quote(data, "buy", "Supercar").Cost, "v2").Ok)
	t.eq("in the garage", data.Vehicles.Supercar, true)
	t.eq("not in the bag", data.Inventory.Supercar, nil)
	t.eq("never twice", Shop.Quote(data, "buy", "Supercar").Why, "Owned")
	t.eq("a vehicle without a model is not sold", Shop.Quote(data, "research", "Van").Why, "NotReady")
end
