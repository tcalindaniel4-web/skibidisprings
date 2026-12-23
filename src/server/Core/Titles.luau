--!strict
-- Titles: buying the next Settlement title. Price, deed and Rebirth are checked together and
-- taken together, so nothing is lost when one of them is missing. Pure: works on plain data.

local Shared = game:GetService("ReplicatedStorage").Shared
local Registry = require(Shared.Items.Registry)
local Config = require(Shared.Config)
local Perks = require(Shared.Perks)
local Ops = require(script.Parent.Ops)

local Titles = {}

-- The title counts at once; the new land opens after this many minutes of building work.
Titles.Minutes = { 0, 5, 10, 15, 25, 40, 55, 75, 95, 120 }

-- The level whose land can be used now. Finishes the running expansion when its time is over.
function Titles.Land(data: any, now: number): number
	local work = data.Expansion
	if work and now >= work.Ends then
		data.Expansion = nil
		work = nil
	end
	return if work then work.Level - 1 else data.SettlementLevel
end

export type Quote = {
	Ok: boolean,
	Level: number,
	Name: string?,
	Price: number,
	Deed: string?, -- deed colour needed
	DeedItem: string?, -- the owned deed that would be handed in
	Rebirths: number,
	Why: string?,
	Reason: string?,
}

-- The cheapest owned deed of a colour; the office takes no higher colour by mistake.
function Titles.FindDeed(data: any, color: string): string?
	for _, item in Registry.Items do
		if item.Deed == color and (data.Inventory[item.Id] or 0) > 0 then
			return item.Id
		end
	end
	return nil
end

function Titles.Quote(data: any, now: number): Quote
	Titles.Land(data, now)
	local level = data.SettlementLevel + 1
	local title = Config.SettlementTitles[level]
	if not title then
		return { Ok = false, Level = level, Price = 0, Rebirths = 0, Why = "Max", Reason = "You already own the highest title." }
	end
	local quote: Quote = {
		Ok = true,
		Level = level,
		Name = title.Name,
		Price = title.Price,
		Deed = title.Deed,
		DeedItem = if title.Deed then Titles.FindDeed(data, title.Deed) else nil,
		Rebirths = title.RebirthsRequired,
	}
	if data.Expansion then
		quote.Ok, quote.Why, quote.Reason = false, "Busy", "Your plot is still expanding."
	elseif data.Rebirths < title.RebirthsRequired then
		quote.Ok, quote.Why, quote.Reason = false, "Rebirth", title.Name .. " needs Rebirth " .. title.RebirthsRequired .. "."
	elseif title.Deed and not quote.DeedItem then
		quote.Ok, quote.Why, quote.Reason = false, "Deed", title.Name .. " needs a " .. title.Deed .. " Deed."
	elseif data.Money < title.Price then
		quote.Ok, quote.Why, quote.Reason = false, "Money", "Not enough money for " .. title.Name .. "."
	end
	return quote
end

-- level: the title the player saw, so a double request can never buy two levels.
function Titles.Commit(data: any, level: any, op: any, now: number): Quote
	local seen = Ops.Seen(data, op, "title")
	if seen then
		return seen
	end
	local quote = Titles.Quote(data, now)
	if quote.Ok and level ~= quote.Level then
		quote.Ok, quote.Why, quote.Reason = false, "Level", "The next title has changed. Open the office again."
	end
	if not quote.Ok then
		return quote
	end
	if quote.DeedItem then
		local left = data.Inventory[quote.DeedItem] - 1
		data.Inventory[quote.DeedItem] = if left > 0 then left else nil
	end
	data.Money -= quote.Price
	data.SettlementLevel = quote.Level
	local minutes = Titles.Minutes[quote.Level]
	if minutes > 0 then
		data.Expansion = { Level = quote.Level, Starts = now, Ends = now + math.ceil(minutes * 60 / Perks.BuildSpeed(data)) }
	end
	return Ops.Keep(data, op, quote, "title")
end

return Titles
