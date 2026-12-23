--!strict
-- Kits: everything that can stand on a plot. Row: family, stage, width and depth in cells, height in studs,
-- kind, build minutes, options. Upgrades keep the place: the next stage of a family replaces the previous one.
--   kinds: building (counts as a building), station (a building of six cells or less, own budget), farm (building that uses a creature slot), fence (one cell each,
--   ten in a kit), gate, prop (decor), module (sits on another station, Host = family)

local Registry = require(script.Parent.Items.Registry)

local Kits = {}

export type Kit = {
	Key: string, Item: string, Family: string, Stage: number, W: number, D: number, H: number, Kind: string, Minutes: number,
	Limit: number?, Host: string?, Station: string?, Stage2: string?, [string]: any,
}

local rows: { [string]: { any } } = {
	house0 = { "house", 0, 3, 3, 8, "building", 0, { Limit = 1 } },
	house1 = { "house", 1, 5, 3, 10, "building", 0, { Limit = 1, Sockets = 1 } },
	house2 = { "house", 2, 5, 4, 15, "building", 3, { Limit = 1, Sockets = 2 } },
	house3 = { "house", 3, 6, 5, 18, "building", 8, { Limit = 1, Sockets = 3 } },
	house4 = { "house", 4, 8, 6, 26, "building", 15, { Limit = 1, Sockets = 4 } },
	house5 = { "house", 5, 12, 9, 44, "building", 30, { Limit = 1, Sockets = 6 } },
	storage0 = { "storage", 0, 2, 1, 5, "building", 0, { Limit = 1, Room = 12 } },
	storage1 = { "storage", 1, 2, 1, 7, "building", 0, { Room = 18 } },
	storage1b = { "storage", 2, 2, 1, 7, "building", 1, { Room = 24 } },
	storage2 = { "storage", 3, 3, 2, 8, "building", 2, { Room = 36 } },
	storage2b = { "storage", 4, 3, 2, 12, "building", 3, { Room = 60 } },
	storage3 = { "storage", 5, 3, 2, 11, "building", 5, { Room = 72, Safe = 0.5 } },
	warehouse = { "storage", 6, 7, 5, 18, "building", 15, { Limit = 1, Room = 160, Safe = 0.5 } },
	safe1 = { "safe", 1, 1, 1, 4, "building", 0, { Limit = 1, Room = 12, Safe = 1 } },
	safe2 = { "safe", 2, 1, 1, 5, "building", 1, { Limit = 1, Room = 24, Safe = 1 } },
	safe3 = { "safe", 3, 2, 1, 6, "building", 2, { Limit = 1, Room = 30, Safe = 1 } },
	cabinet1 = { "cabinet", 1, 1, 1, 6, "building", 0, { Limit = 2, Room = 6, Safe = 1 } },
	cabinet2 = { "cabinet", 2, 2, 1, 7, "building", 1, { Limit = 2, Room = 12, Safe = 1 } },
	cabinet3 = { "cabinet", 3, 2, 1, 8, "building", 2, { Limit = 2, Room = 18, Safe = 1 } },
	cold1 = { "cold", 1, 1, 1, 6, "building", 1, { Room = 12, Only = "Essence" } },
	cold2 = { "cold", 2, 2, 1, 7, "building", 2, { Room = 24, Only = "Essence" } },
	cold3 = { "cold", 3, 2, 1, 8, "building", 4, { Room = 40, Only = "Essence" } },
	farm1 = { "farm", 1, 2, 1, 4, "farm", 0, { Station = "farm" } },
	farm2 = { "farm", 2, 2, 2, 6, "farm", 1, { Station = "farm" } },
	farm3 = { "farm", 3, 3, 2, 9, "farm", 4, { Station = "farm" } },
	farm4 = { "farm", 4, 3, 3, 11, "farm", 8, { Station = "farm" } },
	farm5 = { "farm", 5, 4, 3, 14, "farm", 15, { Station = "farm" } },
	counting1 = { "counting", 1, 2, 1, 5, "building", 0, { Limit = 1, Station = "counting", Top = 2 } },
	counting2 = { "counting", 2, 2, 2, 5, "building", 2, { Limit = 1, Station = "counting", Top = 4 } },
	counting3 = { "counting", 3, 3, 2, 6, "building", 4, { Limit = 1, Station = "counting", Top = 6 } },
	counting4 = { "counting", 4, 4, 3, 12, "building", 8, { Limit = 1, Station = "counting", Top = 8 } },
	counting5 = { "counting", 5, 5, 3, 13, "building", 12, { Limit = 1, Station = "counting", Top = 9 } },
	counting6 = { "counting", 6, 5, 4, 14, "building", 20, { Limit = 1, Station = "counting", Top = 10 } },
	workbench1 = { "workbench", 1, 2, 1, 5, "building", 0, { Limit = 1, Station = "workbench" } },
	workshop = { "workbench", 2, 6, 4, 16, "building", 8, { Limit = 1, Station = "workbench" } },
	cargobench = { "cargobench", 1, 3, 2, 6, "building", 2, { Limit = 2, Station = "cargobench" } },
	prep = { "prep", 1, 2, 1, 5, "building", 1, { Limit = 2 } },
	stove1 = { "stove", 1, 1, 1, 4, "building", 0, { Limit = 1 } },
	stove2 = { "stove", 2, 1, 1, 5, "building", 1, { Limit = 1 } },
	stove3 = { "stove", 3, 1, 1, 5, "building", 2, { Limit = 1 } },
	medstation = { "medstation", 1, 1, 1, 6, "building", 1, { Limit = 1, Station = "medstation" } },
	aura1 = { "aura", 1, 3, 3, 10, "building", 4, { Limit = 2, Station = "aura", Lines = 1, Speed = 1 } },
	aura2 = { "aura", 2, 4, 3, 12, "building", 10, { Limit = 2, Station = "aura", Lines = 2, Speed = 1.25 } },
	aura3 = { "aura", 3, 5, 4, 16, "building", 20, { Limit = 2, Station = "aura", Lines = 3, Speed = 1.6 } },
	assembler = { "assembler", 1, 2, 2, 8, "building", 3, { Limit = 2, Station = "assembler", Lines = 1, Speed = 1 } },
	fusion1 = { "fusion", 1, 3, 3, 10, "building", 8, { Limit = 1, Station = "fusion", Lines = 1, Speed = 1 } },
	fusion2 = { "fusion", 2, 3, 3, 11, "building", 12, { Limit = 1, Station = "fusion", Lines = 1, Speed = 1.25 } },
	fusion3 = { "fusion", 3, 3, 3, 13, "building", 20, { Limit = 1, Station = "fusion", Lines = 2, Speed = 1.5 } },
	collection1 = { "collection", 1, 2, 1, 5, "building", 1, { Limit = 1, Station = "collection" } },
	collection2 = { "collection", 2, 3, 1, 8, "building", 3, { Limit = 1, Station = "collection" } },
	collection3 = { "collection", 3, 3, 2, 9, "building", 6, { Limit = 1, Station = "collection" } },
	collection4 = { "collection", 4, 6, 4, 14, "building", 15, { Limit = 1, Station = "collection" } },
	garage0 = { "garage", 0, 4, 6, 11, "building", 1, { Limit = 1, Cars = 1 } },
	garage1 = { "garage", 1, 5, 7, 14, "building", 4, { Limit = 1, Cars = 1 } },
	garage2 = { "garage", 2, 9, 7, 15, "building", 10, { Limit = 1, Cars = 3 } },
	hangar = { "garage", 3, 12, 9, 24, "building", 20, { Limit = 1, Cars = 6 } },
	helipad = { "helipad", 1, 7, 7, 2, "building", 8, { Limit = 1 } },
	dock = { "dock", 1, 4, 3, 5, "building", 2, { Limit = 1 } },
	power1 = { "power", 1, 1, 1, 4, "building", 0, { Limit = 1 } },
	power2 = { "power", 2, 3, 2, 9, "building", 3, { Limit = 1 } },
	power3 = { "power", 3, 3, 3, 12, "building", 10, { Limit = 1 } },
	fence1 = { "fence", 1, 1, 1, 5, "fence", 0, { Pack = 10 } },
	fence1b = { "fence", 1.5, 1, 1, 6, "fence", 0, { Pack = 10 } },
	fence2 = { "fence", 2, 1, 1, 7, "fence", 0, { Pack = 10 } },
	fence2b = { "fence", 3.2, 1, 1, 7, "fence", 0, { Pack = 10 } },
	fence3 = { "fence", 3, 1, 1, 9, "fence", 0, { Pack = 10 } },
	fence4b = { "fence", 3.5, 1, 1, 10, "fence", 0, { Pack = 10 } },
	fence4 = { "fence", 4, 1, 1, 11, "fence", 0, { Pack = 10 } },
	fence5 = { "fence", 5, 1, 1, 13, "fence", 0, { Pack = 10 } },
	gate1 = { "gate", 1, 6, 1, 8, "gate", 0, { Limit = 1 } },
	gate2 = { "gate", 2, 6, 1, 10, "gate", 2, { Limit = 1 } },
	gate3 = { "gate", 3, 6, 1, 13, "gate", 6, { Limit = 1 } },
	alarm1 = { "alarm", 1, 1, 1, 5, "prop", 0, { Limit = 1 } },
	cameras = { "cameras", 1, 1, 1, 10, "prop", 0, { Limit = 2 } },
	secdesk = { "secdesk", 1, 2, 1, 6, "building", 3, { Limit = 1 } },
	sensors = { "sensors", 1, 2, 2, 20, "building", 3, { Limit = 1 } },
	laser = { "laser", 1, 1, 1, 6, "prop", 0, { Limit = 4 } },
	layouts = { "layouts", 1, 2, 1, 5, "building", 0, { Limit = 1, Station = "layouts" } },
	bins = { "bins", 1, 2, 1, 5, "building", 0, { Limit = 2, Room = 24, Only = "Materials" } },
	water = { "water", 1, 1, 1, 5, "prop", 0, { Limit = 4 } },
	toolwall = { "toolwall", 1, 2, 1, 8, "prop", 0, { Limit = 1 } },
	paint = { "paint", 1, 4, 5, 12, "building", 4, { Limit = 1 } },
	fuel = { "fuel", 1, 2, 1, 8, "building", 2, { Limit = 1 } },
	turntable = { "turntable", 1, 6, 6, 2, "building", 6, { Limit = 1 } },
	furniture0 = { "nightstand", 1, 1, 1, 3, "prop", 0, {} },
	furniture1 = { "sidecabinet", 1, 1, 1, 4, "prop", 0, {} },
	furniture2 = { "lounge", 1, 3, 2, 4, "prop", 0, {} },
	furniture3 = { "designer", 1, 3, 2, 5, "prop", 0, {} },
	lights = { "lights", 1, 1, 1, 7, "prop", 0, {} },
	sign = { "sign", 1, 4, 1, 11, "prop", 0, { Limit = 1 } },
	collection1b = { "shelf", 1, 2, 1, 7, "prop", 0, {} },
	mannequin = { "mannequin", 1, 1, 1, 7, "prop", 0, {} },
	trophy = { "trophy", 1, 1, 1, 6, "prop", 0, {} },
	frames = { "frames", 1, 2, 1, 8, "prop", 0, {} },
	door2 = { "door", 1, 0, 0, 0, "module", 1, { Host = "house" } },
	door3 = { "door", 2, 0, 0, 0, "module", 3, { Host = "house" } },
	lift = { "lift", 1, 0, 0, 0, "module", 1, { Host = "garage" } },
	irrigation = { "irrigation", 1, 0, 0, 0, "module", 1, { Host = "farm" } },
	harvester = { "harvester", 1, 0, 0, 0, "module", 1, { Host = "farm" } },
	conveyor = { "conveyor", 1, 0, 0, 0, "module", 1, { Host = "farm" } },
}

Kits.List = {} :: { Kit }
Kits.ByItem = {} :: { [string]: Kit }
Kits.ByKey = {} :: { [string]: Kit }
for _, item in Registry.Items do
	local row = if item.Kit then rows[item.Kit] else nil
	if row then
		local kit: any = { Key = item.Kit, Item = item.Id, Family = row[1], Stage = row[2], W = row[3], D = row[4], H = row[5], Kind = row[6], Minutes = row[7] }
		if kit.Kind == "building" and kit.W * kit.D <= 6 then
			kit.Kind = "station"
		end
		for key, value in row[8] do
			kit[key] = value
		end
		table.insert(Kits.List, kit)
		Kits.ByItem[kit.Item] = kit
		Kits.ByKey[kit.Key] = kit
	end
end
Kits.Rows = rows

-- Modules of the counting station are ordinary module items with a Counting field.
function Kits.CountingModule(id: string): string?
	local item = Registry.ById[id]
	return if item then item.Counting else nil
end

-- The next stage that can replace a kit where it stands.
function Kits.Next(kit: Kit): Kit?
	local best: Kit? = nil
	for _, other in Kits.List do
		if other.Family == kit.Family and other.Stage > kit.Stage and (not best or other.Stage < best.Stage) then
			best = other
		end
	end
	return best
end

return Kits
