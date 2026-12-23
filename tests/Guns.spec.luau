--!strict
local Shared = game:GetService("ReplicatedStorage").Shared
local Guns = require(Shared.Items.Guns)
local LootTables = require(Shared.Items.LootTables)
local Registry = require(Shared.Items.Registry)
local Bag = require(Shared.Items.Bag)

return function(t: any)
	local mk1, mk2, mk3 = Guns.Get("AssaultRifle"), Guns.Get("SS233"), Guns.Get("SS234")
	t.ok("three AK marks fire", mk1 and mk2 and mk3)
	t.eq("a weapon without firing has no numbers", Guns.Get("Sniper"), nil)
	-- every weapon names the ammo item it really takes from the bag
	for _, item in Registry.Items do
		if item.Role == "weapon" and item.Ammo then
			local ammo = Registry.ById[item.Ammo]
			t.ok(item.Name .. " takes a real ammo item", ammo and ammo.AmmoType ~= nil, item.Ammo)
		end
	end
	t.eq("the AK takes rifle rounds", mk1 and mk1.Ammo, "AmmoMedium")
	if not (mk1 and mk2 and mk3) then
		return
	end
	for _, armor in { 0, 35, 65, 100 } do
		local a, ta = Guns.TimeToDown(mk1, armor, 50)
		local c, tc = Guns.TimeToDown(mk3, armor, 50)
		t.note(("armor %d: Mk I %d shots %.2f s, Mk III %d shots %.2f s"):format(armor, a, ta, c, tc))
		t.ok("Mk III is never slower at armor " .. armor, tc <= ta)
		t.ok("Mk III is at most 1 shot ahead at armor " .. armor, a - c <= 1, a - c)
	end
	t.ok("full armor gives time to react", select(2, Guns.TimeToDown(mk1, 100, 50)) >= 0.7)
	t.ok("damage drops with distance", Guns.Damage(mk1, false, 480) < Guns.Damage(mk1, false, 100))
	t.eq("30 % at most", math.round(Guns.Damage(mk1, false, 900) / mk1.Body * 100), 70)

	-- containers: every draw is a real, lootable item, and the odds hold
	local rng = Random.new(7)
	local tiers = { 0, 0, 0, 0, 0 }
	local bad, themed, food = 0, 0, 0
	for draw = 1, 20000 do
		local item = Registry.ById[LootTables.Pick(LootTables.Odds.Vault, nil, rng)]
		if not item or not Registry.Lootable(item) then
			bad += 1
		else
			tiers[item.Rarity] += 1
		end
		local snack = Registry.ById[LootTables.Pick(LootTables.Odds.Small, "Kitchen", rng)]
		if snack and (snack.Category == "Snacks" or snack.Category == "Medical") then
			food += 1
		end
		themed += 1
	end
	t.eq("only real items", bad, 0)
	t.ok("vault: legendary share near 13 %", math.abs(tiers[4] / 20000 - 0.13 * 0.88) < 0.015, tiers[4] / 20000)
	t.ok("vault: exotic share near 3 %", math.abs(tiers[5] / 20000 - 0.03 * 0.88) < 0.006, tiers[5] / 20000)
	t.ok("a fridge mostly holds food and medicine", food / themed > 0.4, food / themed)
	for tier, pool in LootTables.Pools do
		t.ok("tier " .. tier .. " has items", #pool > 0)
		t.note("tier " .. tier .. ": " .. #pool .. " items")
	end
	for _, item in Registry.Items do
		if Registry.Lootable(item) and Bag.Area(item.Id) > 18 then
			t.ok(item.Name .. " fits a small drawer", false)
		end
	end
end
