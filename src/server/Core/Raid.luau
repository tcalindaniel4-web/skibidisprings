--!strict
-- Raid: a night visit to somebody else's base. Pure rules; nothing calls them in the game yet (Rules.Raid.Open).
-- Only what is exposed is at risk: Dirty Cash and counted stacks that lie in a station. Titles, buildings, protected
-- storage, the bank, vehicles, tokens and paid rights are never touched. A decoder lowers one target for this raid
-- only; the fuses of the owner stay where they are and count again as soon as the raid is over.

local Shared = game:GetService("ReplicatedStorage").Shared
local Kits = require(Shared.Kits)
local Perks = require(Shared.Perks)
local Registry = require(Shared.Items.Registry)
local Rules = require(Shared.Rules)
local Build = require(script.Parent.Build)
local Counting = require(script.Parent.Counting)
local Ops = require(script.Parent.Ops)
local Wallet = require(script.Parent.Wallet)

local Raid = {}

local function no(why: string, reason: string): any
	return { Ok = false, Why = why, Reason = reason }
end

-- Fuses of the owner ------------------------------------------------------------------------

function Raid.Sockets(kit: any): number
	return if kit.Kind == "fence" or kit.Kind == "module" then Rules.Raid.Sockets.Wall else Rules.Raid.Sockets.Building
end

-- One fuse goes into one free socket and stays there.
function Raid.Fuse(data: any, land: number, key: any, id: any, raided: boolean?): any
	local entry = if typeof(key) == "string" then Build.Base(data).Placed[key] else nil
	local item: any = if typeof(id) == "string" then Registry.ById[id] else nil
	if not entry or not item or not item.Fuse then
		return no("Host", "This does not fit here.")
	elseif raided then
		return no("Raid", "Not possible while your base is under attack.")
	elseif land < (item.Level or 1) then
		return no("Level", "Needs Settlement level " .. item.Level .. ".")
	elseif #(entry.D or {}) >= Raid.Sockets(Kits.ByKey[entry.K]) then
		return no("Full", "Every socket is in use.")
	elseif (data.Inventory[id] or 0) < 1 then
		return no("Item", "You do not have this fuse with you.")
	end
	data.Inventory[id] = if data.Inventory[id] > 1 then data.Inventory[id] - 1 else nil
	entry.D = entry.D or {}
	table.insert(entry.D, id)
	return { Ok = true, Defense = Raid.Defense(data, key) }
end

function Raid.Defense(data: any, key: string): number
	local entry = Build.Base(data).Placed[key]
	local sum = 0
	for _, id in entry and entry.D or {} do
		sum += Registry.ById[id].Fuse or 0
	end
	return math.floor(sum * Perks.Defense(data) + 0.5)
end

-- The raid ----------------------------------------------------------------------------------------

-- view: { Night, OwnerHere, Land, Busy } as the server sees the owner now.
function Raid.CanStart(data: any, view: any, now: number): any
	local base = Build.Base(data)
	if not view.Night then
		return no("Day", "Bases are safe during the Day Shift.")
	elseif not view.OwnerHere then
		return no("Offline", "The owner is not here. Bases of absent players are safe.")
	elseif view.Land < Rules.Raid.Level then
		return no("New", "Small bases are protected.")
	elseif base.GrownAt and now - base.GrownAt < Rules.Build.NewBaseMinutes * 60 then
		return no("New", "This base is new and still protected.")
	elseif base.RaidedAt and now - base.RaidedAt < Rules.Build.RecentRaidMinutes * 60 then
		return no("Recent", "This base was raided a short time ago.")
	elseif view.Busy then
		return no("Busy", "Somebody else is already raiding this base.")
	end
	local waiting, counted = Counting.Exposed(data)
	if waiting + counted < Rules.Raid.Least then
		return no("Empty", "There is nothing exposed here.")
	end
	return { Ok = true }
end

function Raid.Start(data: any, raider: number, view: any, now: number): any
	local check = Raid.CanStart(data, view, now)
	if not check.Ok then
		return check
	end
	return { Ok = true, Raid = { By = raider, At = now, Until = now + Rules.Raid.Seconds, Lowered = {}, Work = nil, Taken = {} } }
end

function Raid.Left(data: any, raid: any, key: string): number
	return math.max(0, Raid.Defense(data, key) - (raid.Lowered[key] or 0))
end

-- A decoder works for twelve seconds on one target. It is used up when the scan ends, never when it is cancelled.
function Raid.Begin(data: any, raid: any, bag: any, user: number, key: any, id: any, now: number): any
	local item: any = if typeof(id) == "string" then Registry.ById[id] else nil
	if now >= raid.Until or raid.Closed then
		return no("Over", "The raid is over.")
	elseif typeof(key) ~= "string" or not Build.Base(data).Placed[key] then
		return no("Target", "There is nothing to open here.")
	elseif not item or not item.Decoder or (bag[id] or 0) < 1 then
		return no("Item", "You need a decoder.")
	elseif raid.Work then
		return no("Busy", "A decoder is already running.")
	elseif Raid.Left(data, raid, key) <= 0 then
		return no("Open", "This is already open.")
	end
	raid.Work = { By = user, Key = key, Id = id, From = now }
	return { Ok = true, Until = now + Rules.Raid.Decode }
end

function Raid.Cancel(raid: any, user: number)
	if raid.Work and raid.Work.By == user then
		raid.Work = nil
	end
end

function Raid.Finish(data: any, raid: any, bag: any, user: number, now: number): any
	local work = raid.Work
	if not work or work.By ~= user then
		return no("Work", "No decoder is running.")
	elseif now - work.From < Rules.Raid.Decode - 0.05 then
		return no("Early", "The scan is not finished.")
	end
	raid.Work = nil
	if (bag[work.Id] or 0) < 1 then
		return no("Item", "The decoder is gone.")
	end
	bag[work.Id] = if bag[work.Id] > 1 then bag[work.Id] - 1 else nil
	raid.Lowered[work.Key] = (raid.Lowered[work.Key] or 0) + Registry.ById[work.Id].Decoder
	return { Ok = true, Left = Raid.Left(data, raid, work.Key) }
end

-- Takes the share of one open station, once per raid. It becomes Dirty Cash of the raider.
function Raid.Take(data: any, raid: any, thief: any, key: any, now: number, op: any): any
	local seen = Ops.Seen(thief, op, "raid")
	if seen then
		return seen
	elseif raid.Closed or now >= raid.Until then
		return no("Over", "The raid is over.")
	elseif typeof(key) ~= "string" or raid.Taken[key] then
		return no("Taken", "There is nothing left here.")
	elseif Raid.Left(data, raid, key) > 0 then
		return no("Locked", "The defense is still up.")
	end
	local amount = Counting.Rob(data, key, Rules.Raid.Share)
	if amount <= 0 then
		return no("Empty", "There is nothing exposed here.")
	end
	raid.Taken[key] = amount
	Wallet.AddDirty(thief, amount)
	return Ops.Keep(thief, op, { Ok = true, Amount = amount }, "raid")
end

-- The base is itself again. The owner gets a list of what is gone, and the time of protection starts.
function Raid.Close(data: any, raid: any, now: number): any
	if raid.Closed then
		return raid.Closed
	end
	local lost = 0
	for _, amount in raid.Taken do
		lost += amount
	end
	raid.Work = nil
	raid.Closed = { By = raid.By, At = now, Lost = lost }
	if lost > 0 or next(raid.Lowered) then
		Build.Base(data).RaidedAt = now
	end
	return raid.Closed
end

return Raid
