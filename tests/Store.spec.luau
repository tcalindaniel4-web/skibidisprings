--!strict
local Core = game:GetService("ServerScriptService").Server.Core
local Shared = game:GetService("ReplicatedStorage").Shared
local Build = require(Core.Build)
local Store = require(Core.Store)
local Shop = require(Core.Shop)
local Migration = require(Core.Migration)
local Plot = require(Shared.Plot)
local Kits = require(Shared.Kits)
local Registry = require(Shared.Items.Registry)

return function(t: any)
	local function profile(level: number): any
		local data = { Money = 0, SettlementLevel = level, Rebirths = 0, Inventory = {}, Unlocked = {}, Base = {} } :: any
		Migration.Run(data)
		Build.Base(data)
		return data
	end
	local NOW = 1e6
	local data = profile(2)
	data.Inventory.Bandage = 6
	data.Inventory.AssaultRifle = 1
	data.Loadout = { Quick = {}, Pocket = {}, Weapon1 = "AssaultRifle" }
	t.eq("without shelves nothing can be stored", Store.Deposit(data, "Bandage", 1, NOW).Why, "Room")
	data.Base.Placed["9"] = { K = "storage1", X = 10, Y = 10, R = 0, T = NOW - 1 }
	t.ok("a shelf takes goods", Store.Deposit(data, "Bandage", 4, NOW).Ok)
	t.eq("left in the bag", data.Inventory.Bandage, 2)
	t.eq("in storage", data.Stash.Bandage, 4)
	t.eq("more than there is", Store.Deposit(data, "Bandage", 3, NOW).Why, "Missing")
	t.eq("the worn rifle stays", Store.Deposit(data, "AssaultRifle", 1, NOW).Why, "Missing")
	t.eq("kits take no shelf cells", (function()
		local before = Store.Used(data)
		data.Stash.SS565 = (data.Stash.SS565 or 0) + 50
		return Store.Used(data) - before
	end)(), 0)
	t.ok("back into the bag", Store.Withdraw(data, "Bandage", 4).Ok)
	t.eq("nothing left behind", data.Stash.Bandage, nil)
	t.eq("nothing twice", Store.Withdraw(data, "Bandage", 1).Why, "Missing")
	for _, bad in { 0, -1, 0 / 0, 1e9, "2", {} } do
		t.eq("odd amount " .. tostring(bad), Store.Deposit(data, "Bandage", bad, NOW).Ok, false)
	end
	data.Stash.SS526 = 1
	t.eq("a sprout does not fit into a bag", Store.Withdraw(data, "SS526", 1).Why, "Kind")
	t.eq("bought sprouts wait on the plot", Shop.Delivery(Registry.ById.SS526), "Stash")
	-- a full shelf
	data.Inventory.SS010 = nil
	data.Stash = { Bandage = 1e5 }
	data.Inventory.AmmoMedium = 1
	t.eq("full", Store.Deposit(data, "AmmoMedium", 1, NOW).Why, "Room")

	-- the client looks at the same grid
	for _, kit in Kits.List do
		for turn = 0, 3 do
			if kit.W > 0 then
				local at = Plot.Offset(kit, 7, 9, turn).Position
				local x, y = Plot.CellAt(kit, turn, at)
				if x ~= 7 or y ~= 9 then
					t.eq(kit.Key .. " cell under the pointer, turn " .. turn, x .. "," .. y, "7,9")
				end
			end
		end
	end
	t.eq("first cell", Plot.Offset(Kits.ByKey.farm1, 1, 1, 0).X < -40, true)
end
