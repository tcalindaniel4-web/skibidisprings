--!strict
-- Fence: selling at night. A quote locks the price for a minute, a confirmed quote takes the goods and puts Dirty Cash
-- on the counter, and the cash is picked up by hand, once. Pure: works on plain data.

local Shared = game:GetService("ReplicatedStorage").Shared
local Registry = require(Shared.Items.Registry)
local Bag = require(Shared.Items.Bag)
local Rules = require(Shared.Rules)
local Ops = require(script.Parent.Ops)
local Wallet = require(script.Parent.Wallet)

local Fence = {}

local function no(why: string, reason: string): any
	return { Ok = false, Why = why, Reason = reason }
end

-- What nobody buys: rights, keys to contracts, legal parcels and cash itself.
function Fence.Refuses(item: any): string?
	if not item then
		return "Unknown item."
	elseif item.Dirty then
		return "Cash is not for sale. Count it at your base."
	elseif item.Cargo == "Legal" then
		return "This belongs to a contract."
	elseif item.Place == "Account" or item.Role == "entitlement" or item.Role == "cosmetic" or item.Role == "permit" then
		return "This is yours for good."
	elseif item.Value <= 0 then
		return "Nobody pays for this."
	end
	return nil
end

local TOOLS = { tool = true, key = true, weapon = true, gear = true, ammo = true, consumable = true, module = true, kit = true, permit = true }

-- The part of the value a buyer pays: the base share, raised by the bonuses added together.
-- 100,000 at Criminal Level 2 on the 10% site: 40% x (1 + 20% + 10%) = 52,000.
local function boosted(base: number, site: string, criminal: number, rebirths: number): number
	local rules = Rules.Sales
	local level = math.clamp(math.floor(criminal), 0, 5)
	return base * (1 + rules.Sites[site].Bonus + rules.Criminal[level] + rules.Rebirth * math.clamp(rebirths, 0, Rules.Rebirth.Max))
end

-- One rounding step for every offer: hundredths of a percent, then whole dollars.
local function offer(value: number, share: number): number
	return (value * math.floor(share * 10000 + 0.5) + 5000) // 10000
end

function Fence.Share(item: any, site: string, criminal: number, rebirths: number): number
	if TOOLS[item.Role] or item.Price then
		return Rules.Sales.Tool -- tools, gear and everything a shop sells get no bonuses, so buying and reselling always loses
	end
	return boosted(Rules.Sales.Valuable, site, criminal, rebirths)
end

function Fence.Price(item: any, site: string, criminal: number, rebirths: number): number
	return offer(item.Value, Fence.Share(item, site, criminal, rebirths))
end

-- Loose copies a player can sell: never a worn item and never the stack in the Safe Patch.
function Fence.Free(data: any, id: string): number
	local loadout = Bag.Loadout(data)
	local free = (data.Inventory[id] or 0) - Bag.Equipped(loadout, id)
	if Bag.PocketKey(loadout, id) then
		free -= Registry.ById[id].Stack
	end
	return math.max(0, free)
end

-- wanted: { [item id] = count }. Returns the lines, the total and how long the price holds.
function Fence.Quote(data: any, wanted: any, site: any, mode: string?, criminal: number, now: number, id: string): any
	if mode ~= "Night" then
		return no("Mode", "Nobody buys stolen goods during the Day Shift.")
	elseif typeof(site) ~= "string" or not Rules.Sales.Sites[site] then
		return no("Site", "Nobody buys here.")
	elseif typeof(wanted) ~= "table" then
		return no("Items", "Choose something to sell.")
	end
	local lines, total, kinds = {}, 0, 0
	for key, count in wanted do
		kinds += 1
		if kinds > 42 or typeof(key) ~= "string" or typeof(count) ~= "number" or count % 1 ~= 0 or count < 1 then
			return no("Items", "Choose something to sell.")
		end
		local item = Registry.ById[key]
		local reason = Fence.Refuses(item)
		if reason then
			return no("Refused", reason)
		elseif Fence.Free(data, key) < count then
			return no("Missing", "You do not have that many.")
		end
		local each = Fence.Price(item, site, criminal, data.Rebirths or 0)
		table.insert(lines, { Id = key, Count = count, Each = each })
		total += each * count
	end
	if kinds == 0 then
		return no("Items", "Choose something to sell.")
	end
	table.sort(lines, function(a: any, b: any)
		return a.Id < b.Id
	end)
	data.Quote = { Id = id, Site = site, Lines = lines, Total = total, Until = now + Rules.Sales.QuoteSeconds }
	return { Ok = true, Quote = data.Quote }
end

-- Takes the goods and returns the cash stack for the counter. The same request never sells twice.
function Fence.Sell(data: any, quoteId: any, site: any, mode: string?, now: number, op: any): any
	local seen = Ops.Seen(data, op, "sell")
	if seen then
		return seen
	end
	local quote = data.Quote
	if not quote or quote.Id ~= quoteId then
		return no("Quote", "Ask for a price first.")
	elseif mode ~= "Night" then
		return no("Mode", "Nobody buys stolen goods during the Day Shift.")
	elseif quote.Site ~= site then
		return no("Site", "This price was for another buyer.")
	elseif now > quote.Until then
		data.Quote = nil
		return no("Late", "The price has changed. Ask again.")
	end
	for _, line in quote.Lines do
		if Fence.Free(data, line.Id) < line.Count then
			data.Quote = nil
			return no("Missing", "Your bag has changed. Ask again.")
		end
	end
	for _, line in quote.Lines do
		local left = data.Inventory[line.Id] - line.Count
		data.Inventory[line.Id] = if left > 0 then left else nil
	end
	Bag.Tidy(data, Bag.Loadout(data))
	data.Quote = nil
	return Ops.Keep(data, op, { Ok = true, Amount = quote.Total, Lines = quote.Lines }, "sell")
end

-- One piece of heavy cargo out of the hands. sealed: the value written on the crate.
function Fence.Cargo(item: any, site: string, criminal: number, rebirths: number): number
	return offer(item.Sealed or item.Value, boosted(Rules.Sales.Valuable, site, criminal, rebirths))
end

-- The stack on the counter ---------------------------------------------------------------

export type Stack = { Id: string, Owner: number, Amount: number, Free: number, Gone: boolean }

function Fence.Stack(id: string, owner: number, amount: number, now: number): Stack
	return { Id = id, Owner = owner, Amount = amount, Free = now + Rules.Sales.CounterSeconds, Gone = false }
end

-- Whoever grabs it first gets it, exactly once. The seller is standing right there; that is the risk of a sale.
function Fence.Grab(stack: Stack, data: any): any
	if stack.Gone then
		return no("Gone", "The cash is gone.")
	end
	stack.Gone = true
	Wallet.AddDirty(data, stack.Amount)
	return { Ok = true, Amount = stack.Amount }
end

return Fence
