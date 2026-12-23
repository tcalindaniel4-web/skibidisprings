--!strict
local Shared = game:GetService("ReplicatedStorage").Shared
local Registry = require(Shared.Items.Registry)
local Bag = require(Shared.Items.Bag)

return function(t: any)
	local codes, ids, names = {}, {}, {}
	local originals = 0
	for index, item in Registry.Items do
		if codes[item.Code] or ids[item.Id] or names[item.Name] then
			t.ok("unique " .. item.Code, false)
		end
		codes[item.Code], ids[item.Id], names[item.Name] = true, true, true
		if tonumber(string.sub(item.Code, 3)) <= 495 then
			originals += 1
			if item.Sprite ~= Registry.Items[index].Sprite or not string.find(item.Sprite, "#" .. (index - 1) % 64 .. "$") then
				t.ok("V2 sprite position of " .. item.Code, false, item.Sprite)
			end
		end
		if item.Place == "Bag" and (item.Width < 1 or item.Height < 1 or item.Width > 4 or item.Height > 2) then
			t.ok("size of " .. item.Code, false)
		end
		if item.From and not Registry.ById[item.From] then
			t.ok("upgrade of " .. item.Code, false)
		end
		for part in item.Parts or {} do
			t.ok("part of " .. item.Code, Registry.ById[part] ~= nil and Registry.ForSale(Registry.ById[part]) or part == "SS497" or part == "SS498" or part == "SS499" or part == "SS486", part)
		end
	end
	t.eq("originals", originals, 495)
	t.ok("more items than V2", #Registry.Items > 495, #Registry.Items)
	t.eq("old rifle key is the AK", Registry.Resolve("StreetAK").Code, "SS232")
	t.eq("code finds the saved key", Registry.Resolve("SS290").Id, "MiniDrill")
	t.eq("unknown key", Registry.Resolve("NoSuchThing"), nil)
	for _, id in { "BagSchool", "BagCity", "BagHeist", "BagExpedition" } do
		t.eq(id .. " takes two cells", Bag.Shape(id), 21)
	end
	for _, id in { "SS502", "SS503", "SS504", "VestCommon", "VestLegendary", "MiniDrill" } do
		t.eq(id .. " takes 2 x 2", Bag.Shape(id), 22)
	end
	t.eq("Mini Drill and workshop drill differ", Registry.ByCode.SS129.Drill, nil)
	t.eq("Mini Drill price", Registry.ById.MiniDrill.Price, 12000)
	t.eq("Mini Drill research", Registry.ById.MiniDrill.Research, 80000)
	t.eq("Mini Drill level", Registry.ById.MiniDrill.Level, 3)
	t.eq("green bag slots", Registry.ById.BagSchool.Slots, 24)
	t.eq("purple bag slots", Registry.ById.BagCity.Slots, 30)
	t.eq("legendary bag slots", Registry.ById.BagHeist.Slots, 42)
	t.ok("search in English", Registry.Matches(Registry.ById.MiniDrill, "mini dri"))
	t.ok("search by the old name", Registry.Matches(Registry.ById.MiniDrill, "bormasina"))
	t.ok("search says no", not Registry.Matches(Registry.ById.MiniDrill, "castle"))
	t.ok("fourth bag is not sold", not Registry.ForSale(Registry.ById.BagExpedition))
	local sale = 0
	for _, item in Registry.Items do
		if Registry.ForSale(item) then
			sale += 1
		end
	end
	t.note(#Registry.Items .. " items, " .. sale .. " for sale today")
end
