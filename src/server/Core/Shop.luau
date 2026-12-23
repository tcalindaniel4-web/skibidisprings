--!strict
-- Shop: research, purchase and upgrade rules of the Black Market. Pure: works on plain data.
-- Quote says what would happen and why not; Commit does exactly one quoted operation.

local Items = game:GetService("ReplicatedStorage").Shared.Items
local Registry = require(Items.Registry)
local Bag = require(Items.Bag)
local Ops = require(script.Parent.Ops)

local Shop = {}

export type Quote = {
	Ok: boolean,
	Action: string,
	Id: string,
	Cost: number,
	Reason: string?, -- short text for the player when not Ok
	Why: string?, -- stable word for tests and the window
	Parts: { [string]: number }?,
}

local function no(action: string, id: string, cost: number, why: string, reason: string, parts: any?): Quote
	return { Ok = false, Action = action, Id = id, Cost = cost, Why = why, Reason = reason, Parts = parts }
end

function Shop.Researched(data: any, item: any): boolean
	return data.Unlocked[item.Id] == true or (item.Research or 0) == 0
end

-- Bought base kits and modules wait in the plot storage; everything else goes into the bag.
function Shop.Delivery(item: any): string
	if item.Place == "Garage" then
		return "Garage"
	end
	if item.Place == "Plot" or item.Place == "World" or item.Role == "kit" or item.Role == "module" or item.Category == "Security" then
		return "Stash"
	end
	return if item.Place == "Account" then "Account" else "Bag"
end

function Shop.Quote(data: any, action: any, id: any, slot: any?): Quote
	local item: any = if typeof(id) == "string" then Registry.ById[id] else nil
	if not item or (action ~= "research" and action ~= "buy" and action ~= "upgrade") then
		return no(tostring(action), tostring(id), 0, "Unknown", "This item does not exist.")
	end
	if not item.Price or item.Legacy then
		return no(action, id, 0, "WorldOnly", "This item is only found in the city.")
	end
	if item.State ~= "live" or not Registry.Open(item.Id) then
		return no(action, id, 0, "NotReady", "This item is not available yet.")
	end
	if data.SettlementLevel < item.Level then
		return no(action, id, 0, "Level", "Needs Settlement level " .. item.Level .. ".")
	end
	local researched = Shop.Researched(data, item)

	if action == "research" then
		if researched then
			return no(action, id, 0, "Done", "Already researched.")
		end
		if item.From and not Shop.Researched(data, Registry.ById[item.From]) then
			return no(action, id, item.Research, "Previous", "Research " .. Registry.ById[item.From].Name .. " first.")
		end
		if data.Money < item.Research then
			return no(action, id, item.Research, "Money", "Not enough money for this research.")
		end
		return { Ok = true, Action = action, Id = id, Cost = item.Research }
	end

	if not researched then
		return no(action, id, item.Price, "Research", "Research this item first.")
	end

	if action == "buy" then
		if data.Vehicles[id] or (item.Role == "entitlement" and (data.Inventory[id] or 0) > 0) then
			return no(action, id, item.Price, "Owned", "You already own this.")
		end
		if data.Money < item.Price then
			return no(action, id, item.Price, "Money", "Not enough money.")
		end
		if Shop.Delivery(item) == "Bag" and not Bag.TryAdd(data, id, 1, true) then
			return no(action, id, item.Price, "Space", Bag.NeedText(id))
		end
		return { Ok = true, Action = action, Id = id, Cost = item.Price }
	end

	-- upgrade: one owned copy of the previous mark becomes this one
	if not item.From then
		return no(action, id, 0, "NoUpgrade", "This item is not an upgrade.")
	end
	local before = Registry.ById[item.From]
	local loadout = Bag.Loadout(data)
	if slot == "Weapon1" or slot == "Weapon2" then
		if (loadout :: any)[slot] ~= before.Id then
			return no(action, id, item.Fee, "Copy", "That slot does not hold " .. before.Name .. ".", item.Parts)
		end
	elseif slot ~= nil and slot ~= "Bag" then
		return no(action, id, item.Fee, "Copy", "Choose the copy to upgrade.", item.Parts)
	elseif (data.Inventory[before.Id] or 0) - Bag.Equipped(loadout, before.Id) < 1 then
		return no(action, id, item.Fee, "Copy", "You need one " .. before.Name .. " in your bag.", item.Parts)
	end
	for part, count in item.Parts do
		if (data.Inventory[part] or 0) < count then
			return no(action, id, item.Fee, "Parts", "Missing parts: " .. Registry.ById[part].Name .. ".", item.Parts)
		end
	end
	if data.Money < item.Fee then
		return no(action, id, item.Fee, "Money", "Not enough money.", item.Parts)
	end
	return { Ok = true, Action = action, Id = id, Cost = item.Fee, Parts = item.Parts }
end

local function take(data: any, id: string, count: number)
	local left = (data.Inventory[id] or 0) - count
	assert(left >= 0, "item count below zero")
	data.Inventory[id] = if left > 0 then left else nil
end

-- cost: the price the player saw. A different price today cancels instead of charging.
function Shop.Commit(data: any, action: any, id: any, slot: any?, cost: any, op: any): Quote
	local seen = Ops.Seen(data, op, "shop")
	if seen then
		return seen
	end
	local quote = Shop.Quote(data, action, id, slot)
	if not quote.Ok then
		return quote
	end
	if cost ~= quote.Cost then
		return no(action, id, quote.Cost, "Price", "The price has changed. Check it and try again.")
	end
	local item: any = Registry.ById[id]
	if action == "research" then
		data.Unlocked[id] = true
	elseif action == "buy" then
		local place = Shop.Delivery(item)
		if place == "Garage" then
			data.Vehicles[id] = true
		elseif place == "Stash" then
			data.Stash[id] = (data.Stash[id] or 0) + 1
		else
			local loadout = if place == "Bag" then Bag.TryAdd(data, id, 1, true) else nil
			data.Inventory[id] = (data.Inventory[id] or 0) + 1
			if loadout then
				data.Loadout = loadout
			end
		end
	else
		local loadout: any = Bag.Loadout(data)
		take(data, item.From, 1)
		for part, count in item.Parts do
			take(data, part, count)
		end
		data.Inventory[id] = (data.Inventory[id] or 0) + 1
		if slot == "Weapon1" or slot == "Weapon2" then
			loadout[slot] = id
			if data.Mags and data.Mags[slot] then
				data.Mags[slot].Id = id -- the loaded magazine stays in
			end
		end
		Bag.Tidy(data, loadout)
	end
	data.Money -= quote.Cost
	return Ops.Keep(data, op, quote, "shop")
end

return Shop
