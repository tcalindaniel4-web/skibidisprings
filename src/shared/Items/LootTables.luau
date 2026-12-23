--!strict
-- LootTables: which items a container can hold. A tier roll, then a draw inside the tier; most
-- draws come from the shelf that fits the furniture (food in a fridge, tools in a toolbox).

local Registry = require(script.Parent.Registry)

local LootTables = {}

-- Running percentages for Common, Uncommon, Epic, Legendary, Exotic.
LootTables.Odds = {
	Small = { 65, 92, 99, 100, 100 },
	Large = { 52, 84, 97, 100, 100 },
	Safe = { 35, 69, 92, 99, 100 },
	Vault = { 22, 54, 84, 97, 100 },
}

-- Item categories a kind of furniture prefers.
LootTables.Themes = {
	Kitchen = { "Snacks", "Snacks", "Medical", "Collectibles" },
	Bedroom = { "Collectibles", "Valuables", "Medical", "Keys", "Masks" },
	Wardrobe = { "Armor", "Sports Bags", "Masks", "Materials", "Collectibles" },
	Workshop = { "Tools", "Materials", "Vehicle Parts", "Modules" },
	Office = { "Records", "Gadgets", "Keys", "Property" },
	Jewelry = { "Valuables", "Collectibles" },
	Weapons = { "Weapons", "Ammo", "Armor", "Medical" },
	Medical = { "Medical", "Production" },
	Safe = { "Valuables", "Property", "Keys", "Weapons" },
	Trunk = { "Tools", "Vehicle Parts", "Sports Bags", "Weapons" },
} :: { [string]: { string } }

local THEMED = 0.65 -- part of the draws that follow the theme
local AMMO = 0.12 -- extra chance for a box of common ammo

local pools: { { string } } = {}
local shelves: { [string]: { { string } } } = {}
for tier = 1, 5 do
	pools[tier] = {}
end
for _, item in Registry.Items do
	if Registry.Lootable(item) then
		table.insert(pools[item.Rarity], item.Id)
		shelves[item.Category] = shelves[item.Category] or { {}, {}, {}, {}, {} }
		table.insert(shelves[item.Category][item.Rarity], item.Id)
	end
end
LootTables.Pools = pools

local function tierOf(odds: { number }, rng: Random): number
	local value = rng:NextInteger(1, 100)
	for tier, limit in odds do
		if value <= limit then
			return tier
		end
	end
	return 1
end

local function draw(odds: { number }, theme: string?, rng: Random): string
	if rng:NextNumber() < AMMO then
		return if rng:NextNumber() < 0.6 then "AmmoLight" else "AmmoMedium"
	end
	local tier = tierOf(odds, rng)
	local wanted = theme and LootTables.Themes[theme]
	if wanted and rng:NextNumber() < THEMED then
		-- The first shelf of a theme is the most likely one.
		local shelf = shelves[wanted[math.min(#wanted, 1 + math.floor(rng:NextNumber() ^ 1.8 * #wanted))]]
		if shelf and #shelf[tier] > 0 then
			return shelf[tier][rng:NextInteger(1, #shelf[tier])]
		end
	end
	local pool = pools[tier]
	return pool[rng:NextInteger(1, #pool)]
end

local function opens(id: string): boolean
	local item = Registry.ById[id]
	return item ~= nil and (item.Role == "key" or item.Decoder ~= nil)
end

-- luck: 1 for everybody, a little more after a Rebirth. It is a second look at the same shelf that only counts when it
-- shows a key or a decoder, so the share of keys grows by that factor and nothing else becomes likelier.
function LootTables.Pick(odds: { number }, theme: string?, rng: Random, luck: number?): string
	local id = draw(odds, theme, rng)
	if luck and luck > 1 and not opens(id) and rng:NextNumber() < luck - 1 then
		local second = draw(odds, theme, rng)
		if opens(second) then
			return second
		end
	end
	return id
end

return LootTables
