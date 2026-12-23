--!strict
-- Rebirth: ends a cycle and starts the next one at level 0. Pure: works on plain data and never yields, so a profile
-- is either still in the old cycle or completely in the new one.
-- Every saved field is named below as kept or wiped. A field nobody named is put aside in data.Archive, never deleted.

local Shared = game:GetService("ReplicatedStorage").Shared
local Rules = require(Shared.Rules)
local Perks = require(Shared.Perks)
local Migration = require(script.Parent.Migration)
local Layouts = require(script.Parent.Layouts)
local Ops = require(script.Parent.Ops)

local Rebirth = {}

-- Permanent: the account, its history and everything that is a design or a right rather than a thing.
Rebirth.Keep = {
	"Schema", "Before", "Quarantine", "Archive", "Stats", "Deaths", "AutoProtect", "Layouts", "Tree", "Season01", "Season", "Pass", "Cosmetics",
	"Entitlements", "Purchases", "Clan", "ClanGift", "Settings", "Tutorial", "Index", "Missions", "Presets", "Lock",
	-- not decided yet: careers stay until the owner reviews the rule (Rules.Rebirth.Careers)
	"Jobs", "Police",
}
-- One cycle: wiped, or set again by the start of the next cycle.
Rebirth.Wipe = {
	"Money", "Bank", "BankLog", "Dirty", "Inventory", "Loadout", "Mags", "Loose", "VestWear", "Recovery", "Undecided", "Quote", "Ticket", "Duty",
	"Unlocked", "Stash", "Vehicles", "Base", "Counting", "Expansion", "SettlementLevel", "Rebirths", "Ops", "Cycle", "LastRebirth",
}

local kept, wiped = {}, {}
for _, name in Rebirth.Keep do
	kept[name] = true
end
for _, name in Rebirth.Wipe do
	wiped[name] = true
end

local MESSAGES = {
	Max = "You have reached the highest Rebirth.",
	Level = "Reach a higher Settlement title first.",
	Expansion = "Wait until your plot has finished expanding.",
	City = "Leave the city first.",
	Raid = "Not possible while your base is under attack.",
	Trade = "Finish or cancel your open trade first.",
	Death = "Decide about your lost items first.",
	Job = "Finish or cancel your contract first.",
	Changed = "This summary is out of date. Open it again.",
}

local function no(why: string): any
	return { Ok = false, Why = why, Reason = MESSAGES[why] }
end

function Rebirth.Ceiling(rebirths: number): number
	return Rules.Rebirth.Ceiling[math.clamp(rebirths, 0, Rules.Rebirth.Max)]
end

-- where: { City, Raid, Trade, Job } = what is still open around the player right now.
function Rebirth.Check(data: any, where: any?): any
	local at = where or {}
	if data.Rebirths >= Rules.Rebirth.Max then
		return no("Max")
	elseif data.SettlementLevel < Rebirth.Ceiling(data.Rebirths) then
		local answer = no("Level")
		answer.Reason = "Needs Settlement level " .. Rebirth.Ceiling(data.Rebirths) .. "."
		return answer
	elseif data.Expansion then
		return no("Expansion")
	elseif at.City then
		return no("City")
	elseif at.Raid then
		return no("Raid")
	elseif at.Trade then
		return no("Trade")
	elseif at.Job then
		return no("Job")
	elseif data.Undecided then
		return no("Death")
	end
	return { Ok = true }
end

local function total(bag: any): number
	local count = 0
	for _, amount in bag or {} do
		count += if typeof(amount) == "number" then amount else 1
	end
	return count
end

-- Exactly what goes and what stays, for the page the player confirms.
function Rebirth.Summary(data: any): any
	local after = data.Rebirths + 1
	local placed = 0
	for _ in (data.Base and data.Base.Placed) or {} do
		placed += 1
	end
	return {
		From = data.Rebirths, To = after, Ceiling = Rebirth.Ceiling(math.min(after, Rules.Rebirth.Max)),
		Lose = {
			Level = data.SettlementLevel, Money = data.Money, Bank = data.Bank or 0, Dirty = data.Dirty or 0,
			Items = total(data.Inventory) + total(data.Stash), Vehicles = total(data.Vehicles), Buildings = placed, Research = total(data.Unlocked),
		},
		Keep = { Layouts = total(data.Layouts), Tokens = Perks.Tokens(data), Tickets = (data.Inventory.SS645 or 0) + (data.Stash.SS645 or 0) },
		Gain = { Income = Rules.Rebirth.Income, Speed = Rules.Rebirth.Speed, Sale = Rules.Rebirth.Sale, Creature = Rules.Rebirth.Creature, Token = Rules.Rebirth.Token },
	}
end

-- rebirths: the count the player saw, so a second click never ends the next cycle too.
function Rebirth.Commit(data: any, rebirths: any, now: number, op: any, where: any?): any
	local last = data.LastRebirth
	if last and typeof(op) == "string" and last.Op == op then
		return { Ok = true, Again = true, From = last.From, To = last.To }
	end
	if typeof(op) ~= "string" or #op == 0 or #op > 64 or rebirths ~= data.Rebirths then
		return no("Changed")
	end
	local check = Rebirth.Check(data, where)
	if not check.Ok then
		return check
	end

	-- everything that can fail happens on copies
	Layouts.SaveAuto(data)
	local after = data.Rebirths + 1
	local tickets = (data.Inventory.SS645 or 0) + (data.Stash.SS645 or 0)
	local fresh: any = {
		Money = 0, SettlementLevel = 0, Rebirths = after, Inventory = {}, Unlocked = {}, Stash = {}, Vehicles = {}, Recovery = {}, Ops = {}, Mags = {}, Loose = {}, VestWear = {},
		Base = {}, Cycle = (data.Cycle or 0) + 1, LastRebirth = { Op = op, From = data.Rebirths, To = after, Time = now },
	}
	if tickets > 0 then
		fresh.Inventory.SS645 = math.min(tickets, 10) -- a ticket may have been bought with Robux
		if tickets > 10 then
			fresh.Entitlements = { Tickets = tickets - 10 }
		end
	end
	local archive = table.clone(data.Archive or {})
	for name, value in data do
		if not kept[name] and not wiped[name] then
			archive[name] = value
		end
	end

	for name in data do
		if not kept[name] then
			data[name] = nil
		end
	end
	for name, value in fresh do
		if name == "Entitlements" then
			data.Entitlements = data.Entitlements or {}
			data.Entitlements.Tickets = (data.Entitlements.Tickets or 0) + value.Tickets
		else
			data[name] = value
		end
	end
	data.Archive = if next(archive) ~= nil then archive else nil
	Migration.Run(data)
	return { Ok = true, From = after - 1, To = after }
end

-- Tokens --------------------------------------------------------------------------------------

function Rebirth.Spend(data: any, id: any, step: any, op: any): any
	local seen = Ops.Seen(data, op, "token")
	if seen then
		return seen
	end
	local branch = if typeof(id) == "string" then Perks.ById[id] else nil
	if not branch then
		return { Ok = false, Why = "Branch", Reason = "This branch does not exist." }
	end
	local have = Perks.Steps(data, id)
	if step ~= have + 1 then
		return { Ok = false, Why = "Step", Reason = "This branch has changed. Try again." }
	elseif have >= branch.Max then
		return { Ok = false, Why = "Max", Reason = "This branch is complete." }
	elseif Perks.Tokens(data) < 1 then
		return { Ok = false, Why = "Token", Reason = "Every Rebirth gives one token." }
	end
	data.Tree = data.Tree or {}
	data.Tree[id] = have + 1
	return Ops.Keep(data, op, { Ok = true, Branch = id, Step = have + 1 }, "token")
end

-- Used by the tests: is every field of a profile named?
function Rebirth.Named(name: string): boolean
	return kept[name] == true or wiped[name] == true
end

return Rebirth
