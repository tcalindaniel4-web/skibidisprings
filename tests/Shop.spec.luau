--!strict
local Shared = game:GetService("ReplicatedStorage").Shared
local Registry = require(Shared.Items.Registry)
local Bag = require(Shared.Items.Bag)
local Core = game:GetService("ServerScriptService").Server.Core
local Shop = require(Core.Shop)
local Migration = require(Core.Migration)

return function(t: any)
	local function profile(money: number, level: number): any
		local data = { Money = money, SettlementLevel = level, Rebirths = 0, Inventory = {}, Unlocked = {} } :: any
		Migration.Run(data)
		return data
	end
	local op = 0
	local function act(data: any, action: string, id: string, slot: string?): any
		op += 1
		return Shop.Commit(data, action, id, slot, Shop.Quote(data, action, id, slot).Cost, "op" .. op)
	end
	local function spent(data: any, start: number): number
		return start - data.Money
	end

	-- §19 worked prices
	for _, row in { { 1, "BagSchool", 8000, "SS502", 11000, 9000 }, { 3, "BagCity", 52500, "SS503", 70000, 52500 }, { 5, "BagHeist", 230000, "SS504", 295000, 205000 } } do
		local data = profile(1e6, row[1] :: number)
		act(data, "research", row[2] :: string)
		act(data, "buy", row[2] :: string)
		t.eq(row[2] .. " first copy", spent(data, 1e6), row[3])
		act(data, "research", row[4] :: string)
		act(data, "buy", row[4] :: string)
		t.eq(row[4] .. " first copy", spent(data, 1e6), (row[3] :: number) + (row[5] :: number))
		t.eq("both are worn", data.Loadout.Backpack .. "/" .. data.Loadout.Armor, row[2] .. "/" .. row[4])
		local before = data.Money
		act(data, "buy", row[2] :: string)
		act(data, "buy", row[4] :: string)
		t.eq("replacing the pair", before - data.Money, row[6])
	end

	-- a new player with 16,000 at level 1 gets a working AK
	local new = profile(16000, 1)
	t.ok("AK research", act(new, "research", "AssaultRifle").Ok)
	t.ok("AK purchase", act(new, "buy", "AssaultRifle").Ok)
	t.eq("money after AK", new.Money, 0)
	t.eq("AK in slot 1", new.Loadout.Weapon1, "AssaultRifle")
	t.ok("rifle rounds at level 1", Registry.ById.AmmoMedium.Level <= 1 and Registry.ForSale(Registry.ById.AmmoMedium))

	-- gates
	t.eq("level gate", act(profile(1e7, 0), "research", "AssaultRifle").Why, "Level")
	t.eq("previous mark first", act(profile(1e7, 8), "research", "SS234").Why, "Previous")
	t.eq("no purchase before research", act(profile(1e7, 8), "buy", "SS233").Why, "Research")
	t.eq("weapon without a model is not sold", act(profile(1e7, 8), "buy", "SS353").Why, "NotReady")
	t.eq("legacy vest is not sold", act(profile(1e7, 10), "buy", "VestLegendary").Why, "WorldOnly")
	t.eq("loot is not sold", act(profile(1e7, 10), "buy", "SS001").Why, "WorldOnly")
	t.eq("unknown action", Shop.Quote(profile(1e7, 10), "give", "SS001").Why, "Unknown")
	t.eq("legendary rifle opens at 6", Registry.ById.LegendaryRifle.Level, 6)
	t.eq("legendary Mk III opens at 8", Registry.ByCode.SS132.Level, 8)

	-- one charge per request
	local data = profile(1e6, 3)
	local first = Shop.Commit(data, "research", "AssaultRifle", nil, 12000, "same")
	local again = Shop.Commit(data, "research", "AssaultRifle", nil, 12000, "same")
	t.ok("repeated request keeps the result", first.Ok and again.Ok and data.Money == 1e6 - 12000, data.Money)
	t.eq("changed price", Shop.Commit(data, "buy", "AssaultRifle", nil, 1, "x1").Why, "Price")
	t.eq("nothing charged", data.Money, 1e6 - 12000)

	-- upgrade: exactly one copy, in its slot
	act(data, "buy", "AssaultRifle")
	act(data, "buy", "AssaultRifle")
	act(data, "buy", "AssaultRifle")
	act(data, "research", "SS233")
	t.eq("parts are needed", Shop.Quote(data, "upgrade", "SS233", "Weapon2").Why, "Parts")
	data.Inventory.SS497, data.Inventory.SS486 = 2, 4
	data.Mags = { Weapon2 = { Id = "AssaultRifle", Rounds = 17 } }
	local money = data.Money
	t.ok("upgrade", act(data, "upgrade", "SS233", "Weapon2").Ok)
	t.eq("two old copies stay", data.Inventory.AssaultRifle, 2)
	t.eq("one new copy", data.Inventory.SS233, 1)
	t.eq("same slot", data.Loadout.Weapon2, "SS233")
	t.eq("slot 1 untouched", data.Loadout.Weapon1, "AssaultRifle")
	t.eq("magazine kept", data.Mags.Weapon2.Rounds .. data.Mags.Weapon2.Id, "17SS233")
	t.eq("upgrade price", money - data.Money, Registry.ByCode.SS233.Fee)
	t.eq("parts used", data.Inventory.SS497 .. "/" .. data.Inventory.SS486, "1/2")
	t.eq("wrong slot", Shop.Quote(data, "upgrade", "SS233", "Weapon2").Why, "Copy")
	t.ok("bag copy can be upgraded", act(data, "upgrade", "SS233", "Bag").Ok)

	-- space: free cells but no 2 x 2 rectangle
	local full = profile(1e6, 3)
	full.Unlocked.SS503 = true
	full.Loadout.Armor = nil
	full.Inventory.SS502 = 1
	full.Loadout.Armor = "SS502"
	for _, id in { "SS001", "SS011", "SS012", "SS014", "SS018", "SS028" } do
		local _ = id
	end
	local singles = 0
	for _, item in Registry.Items do
		if singles < 15 and item.Place == "Bag" and item.Width * item.Height == 1 and item.Role == "collectible" then
			full.Inventory[item.Id] = 1
			singles += 1
		end
	end
	t.ok("fifteen of eighteen cells fit", Bag.Fits(full, full.Loadout))
	local quote = Shop.Quote(full, "buy", "SS503")
	t.eq("no 2 x 2 space", quote.Why, "Space")
	t.ok("says how much space", string.find(quote.Reason :: string, "2 × 2") ~= nil, quote.Reason)
	t.eq("nothing charged without space", act(full, "buy", "SS503").Why, "Space")
	t.eq("money untouched", full.Money, 1e6)

	-- entitlement once
	local patch = profile(1e6, 1)
	if Registry.ForSale(Registry.ById.PocketPatch) then
		t.ok("patch", act(patch, "buy", "PocketPatch").Ok)
		t.eq("patch only once", act(patch, "buy", "PocketPatch").Why, "Owned")
	end

	-- buying and upgrading is always cheaper than a second full price, and never free money
	for _, item in Registry.Items do
		if item.From and item.Fee then
			local sum = item.Fee
			for part, count in item.Parts do
				sum += (Registry.ById[part].Price or Registry.ById[part].Value) * count
			end
			t.ok(item.Code .. " upgrade is cheaper than a new one", sum < item.Price, sum .. "/" .. item.Price)
			t.ok(item.Code .. " upgrade gives no resale profit", sum + Registry.ById[item.From].Price * 0.7 >= item.Value * 0.7 - 1, sum)
		end
	end
end
