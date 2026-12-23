--!strict
-- Registry: the one list of items. Shop, bag, loot, crafting, stations and previews all read it.
-- The rows are generated from tools/catalog/v3 (node tools/catalog/build.cjs).
-- An item keeps the key it always had in saves (Id); Code is its permanent catalogue number.

local Aliases = require(script.Parent.Aliases)
local IconPages = require(script.Parent.IconPages)

export type Item = {
	Id: string,
	Code: string,
	Name: string,
	Group: string,
	Category: string,
	Role: string,
	Rarity: number, -- 1 Common .. 5 Exotic
	Tier: string,
	Tint: Color3,
	Width: number,
	Height: number,
	Stack: number,
	Value: number,
	Text: string,
	Art: string,
	Sprite: string, -- V2 picture, or the closest one while the new picture waits for upload
	ArtPending: boolean,
	Place: string, -- Bag, Plot, World or Account
	State: string, -- live, data or planned; only live items are sold and rolled
	Level: number,
	Research: number?,
	Price: number?,
	LootOnly: boolean,
	[string]: any,
}

local Registry = {}

Registry.Version = 3
Registry.Tiers = { "Common", "Uncommon", "Epic", "Legendary", "Exotic" }
Registry.Colors = {
	Color3.fromHex("D4D0E6"),
	Color3.fromHex("72F120"),
	Color3.fromHex("DD66FF"),
	Color3.fromHex("FFD500"),
	Color3.fromHex("FF454E"),
}
Registry.OldTiers = { Comun = 1, ["Neobișnuit"] = 2, Epic = 3, Legendar = 4, Exotic = 5 }

local SHEETS = {
	"rbxassetid://128011006279091",
	"rbxassetid://118365514854275",
	"rbxassetid://94403870372344",
	"rbxassetid://110649587165489",
	"rbxassetid://97807112644948",
	"rbxassetid://84949730369394",
	"rbxassetid://118328052535854",
	"rbxassetid://102954131422364",
}

local list: { Item } = {}
local byId: { [string]: Item } = {}
local byCode: { [string]: Item } = {}

for part = 1, Aliases.Parts do
	for _, row in require(script.Parent:WaitForChild("Rows" .. part)) :: any do
		local info = row[15]
		local item: any = {
			Code = row[1],
			Id = row[2],
			Name = row[3],
			Group = row[4],
			Category = row[5],
			Role = row[6],
			Rarity = row[7],
			Tier = Registry.Tiers[row[7]],
			Tint = Registry.Colors[row[7]],
			Width = row[8],
			Height = row[9],
			Stack = row[10],
			Value = row[11],
			Text = row[12],
			Art = row[13],
			Sprite = IconPages.Of(row[1]) or SHEETS[row[14] // 64 + 1] .. "#" .. row[14] % 64,
			ArtPending = IconPages.Of(row[1]) == nil,
			Place = "Bag",
			State = "live",
			Level = 0,
			LootOnly = info.Price == nil,
			Index = #list + 1,
		}
		for key, value in info do
			item[key] = value
		end
		table.insert(list, item)
		byId[item.Id] = item
		byCode[item.Code] = item
	end
end

Registry.Items = list
Registry.Vehicles = {} :: { Item }
for index, row in require(script.Parent.Vehicles) :: any do
	local vehicle: any = {
		Id = row[1],
		Code = row[1],
		Name = row[2],
		Group = "Vehicles",
		Category = "Vehicles",
		Role = "vehicle",
		Rarity = math.min(5, 1 + row[3] // 2),
		Width = 0,
		Height = 0,
		Stack = 1,
		Value = row[5],
		Level = row[3],
		Research = row[4],
		Price = row[5],
		Speed = row[6],
		Trunk = row[7],
		State = row[8],
		Text = row[9],
		Art = "vehicle",
		Sprite = IconPages.Of(row[1]) or "",
		ArtPending = IconPages.Of(row[1]) == nil,
		Place = "Garage",
		LootOnly = false,
		Index = #list + index,
	}
	vehicle.Tier = Registry.Tiers[vehicle.Rarity]
	vehicle.Tint = Registry.Colors[vehicle.Rarity]
	byId[vehicle.Id] = vehicle
	table.insert(Registry.Vehicles, vehicle)
end
Registry.ById = byId
Registry.ByCode = byCode

-- Rows name the kind of rounds a weapon fires; everything else wants the ammo item itself.
local rounds: { [string]: string } = {}
for _, item in list do
	if item.AmmoType then
		rounds[item.AmmoType] = item.Id
	end
end
for _, item in list do
	if item.Ammo then
		item.Ammo = rounds[item.Ammo]
	end
end

-- The item behind any key that was ever used: current id, catalogue code or an old saved key.
function Registry.Resolve(key: any): Item?
	if typeof(key) ~= "string" then
		return nil
	end
	local alias = (Aliases.Ids :: any)[key]
	return byId[key] or byCode[key] or (if alias then byId[alias] else nil)
end

function Registry.Get(id: string): Item?
	return byId[id]
end

-- The shop shelf of an item for sale.
local SHELVES: { [string]: string } = { Masks = "Armor", Unlocks = "Sports Bags", Keys = "Tools", Snacks = "Medical", Materials = "Building" }
function Registry.Shelf(item: Item): string
	return SHELVES[item.Category] or item.Category
end

-- Some items only make sense where the city has the place for them. The service of that place sets the attribute on
-- ReplicatedStorage; until then the item is not sold.
Registry.Gates = { DecoderRare = "MajorHeist" } :: { [string]: string }
function Registry.Open(id: string): boolean
	return Registry.Gates[id] == nil or script.Parent.Parent.Parent:GetAttribute(Registry.Gates[id]) == true
end

-- Can this item be bought today? Items whose use is not finished stay out of the shop.
function Registry.ForSale(item: Item): boolean
	return item.Price ~= nil and item.State == "live" and not item.Legacy and Registry.Open(item.Id)
end

function Registry.Lootable(item: Item): boolean
	return item.State ~= "planned" and item.Place == "Bag" and item.Role ~= "entitlement" and item.Role ~= "cosmetic"
end

-- Match by English name, code or the old Romanian name. Letters with marks count as plain ones.
local PLAIN = { ["ă"] = "a", ["â"] = "a", ["î"] = "i", ["ș"] = "s", ["ț"] = "t", ["Ă"] = "a", ["Â"] = "a", ["Î"] = "i", ["Ș"] = "s", ["Ț"] = "t", ["’"] = "'" }
local function plain(text: string): string
	return string.lower((string.gsub(text, utf8.charpattern, PLAIN :: any)))
end
local searchText: { [string]: string } = {}
function Registry.Matches(item: Item, query: string): boolean
	local text = searchText[item.Id]
	if not text then
		text = plain(item.Name .. " " .. item.Code .. " " .. item.Category .. " " .. ((Aliases.OldNames :: any)[item.Code] or ""))
		searchText[item.Id] = text
	end
	for word in string.gmatch(plain(query), "%S+") do
		if not string.find(text, word, 1, true) then
			return false
		end
	end
	return true
end

return Registry
