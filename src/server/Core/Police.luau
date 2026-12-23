--!strict
-- Police: who may serve a Night Shift, the kit of the shift, incidents, arrests and careers. Every officer is a real
-- player. Personal gear waits in data.Duty while the shift runs and comes back exactly once. Pure: plain data only.

local Shared = game:GetService("ReplicatedStorage").Shared
local Registry = require(Shared.Items.Registry)
local Rules = require(Shared.Rules)
local Ops = require(script.Parent.Ops)

local Police = {}

export type Force = { Officers: { [number]: any }, Queue: { any }, Incidents: { [string]: any }, Pairs: { [string]: number } }

function Police.New(): Force
	return { Officers = {}, Queue = {}, Incidents = {}, Pairs = {} }
end

local function no(why: string, reason: string): any
	return { Ok = false, Why = why, Reason = reason }
end

local function count(list: any): number
	local n = 0
	for _ in list do
		n += 1
	end
	return n
end
Police.Count = count

function Police.Slots(online: number): number
	for _, row in Rules.Police.Slots do
		if online >= row[1] then
			return row[2]
		end
	end
	return 0
end

-- Goods that come from a crime. Weapons, tools and medicine stay with a suspect who gives up.
function Police.Illicit(item: any): boolean
	return item ~= nil and item.Place == "Bag" and (item.Dirty ~= nil or item.Role == "valuable" or item.Role == "collectible" or item.Role == "output" or item.Role == "cash")
end

-- Why this player cannot join. view: Wanted, Cargo (id of what the hands hold), Location.
function Police.Refuses(data: any, view: any): string?
	if (view.Wanted or 0) > 0 then
		return "You are wanted. The SSPD does not hire you now."
	elseif data.Duty then
		return "You are already on duty."
	elseif (data.Dirty or 0) > 0 then
		return "Leave your Dirty Cash at home first."
	elseif view.Cargo and Registry.ById[view.Cargo] and Registry.ById[view.Cargo].Cargo == "Stolen" then
		return "Put the stolen cargo down first."
	end
	for id in data.Inventory do
		if Police.Illicit(Registry.ById[id]) then
			return "Leave " .. Registry.ById[id].Name .. " at home first."
		end
	end
	return nil
end

-- The queue ------------------------------------------------------------------------------
-- First come, first served. A free slot is kept for the next one in line for half a minute.

local function place(force: Force, user: number): number?
	for index, entry in force.Queue do
		if entry.User == user then
			return index
		end
	end
	return nil
end

-- Throws out everybody who left or let an offer pass. Returns the users who have an offer now.
function Police.Tidy(force: Force, online: { [number]: boolean }, slots: number, now: number): { number }
	for index = #force.Queue, 1, -1 do
		local entry = force.Queue[index]
		if not online[entry.User] or (entry.Offered and now - entry.Offered > Rules.Police.Offer) then
			table.remove(force.Queue, index)
		end
	end
	local free, offers = slots - count(force.Officers), {}
	for index, entry in force.Queue do
		if index <= free then
			entry.Offered = entry.Offered or now
			table.insert(offers, entry.User)
		else
			entry.Offered = nil
		end
	end
	return offers
end

-- May this player start a shift now? A full force puts them in line.
function Police.Ask(force: Force, user: number, slots: number, now: number): any
	if force.Officers[user] then
		return no("Inside", "You are already on duty.")
	end
	local free = slots - count(force.Officers)
	local index = place(force, user)
	if free > 0 and (if index then index <= free else free > #force.Queue) then
		return { Ok = true }
	end
	if not index then
		table.insert(force.Queue, { User = user, At = now })
		index = #force.Queue
	end
	local answer = no("Full", "Every patrol is taken. You are number " .. index .. " in line.")
	answer.Place = index
	return answer
end

-- The same question without joining the line, for the world map.
function Police.Open(force: Force, user: number, slots: number): boolean
	local free, index = slots - count(force.Officers), place(force, user)
	return force.Officers[user] == nil and free > 0 and (if index then index <= free else free > #force.Queue)
end

function Police.Withdraw(force: Force, user: number)
	local index = place(force, user)
	if index then
		table.remove(force.Queue, index)
	end
end

-- The shift --------------------------------------------------------------------------------

-- Gear goes into the locker, the Patrol kit into the bag.
function Police.Enlist(force: Force, data: any, user: number, slots: number, now: number, view: any): any
	local reason = Police.Refuses(data, view)
	if reason then
		return no("Refused", reason)
	end
	local answer = Police.Ask(force, user, slots, now)
	if not answer.Ok then
		return answer
	end
	Police.Withdraw(force, user)
	local kit = Rules.Police.Kit
	data.Duty = { At = now, Gear = { Inventory = data.Inventory, Loadout = data.Loadout, Mags = data.Mags, Loose = data.Loose, VestWear = data.VestWear } }
	data.Inventory = table.clone(kit.Inventory)
	data.Loadout = { Weapon1 = kit.Loadout.Weapon1, Armor = kit.Loadout.Armor, Quick = table.clone(kit.Loadout.Quick), Pocket = {} }
	data.Mags = { Weapon1 = table.clone(kit.Rounds.Weapon1) }
	data.Loose = {}
	data.VestWear = {}
	data.Police = data.Police or { XP = 0, Arrests = 0, Returned = 0, Shifts = 0 }
	data.Police.Shifts += 1
	force.Officers[user] = { At = now, Earned = 0, XP = 0, Arrests = 0, Paid = 0 }
	return { Ok = true }
end

-- Ends the shift: the kit goes back and the locker opens. Safe to call at any time; the gear returns once.
-- Things bought during the shift stay, except goods an officer may not keep.
function Police.Discharge(force: Force?, data: any, user: number): any
	local shift = if force then force.Officers[user] else nil
	if force then
		force.Officers[user] = nil
	end
	local duty = data.Duty
	if not duty then
		return { Ok = false, Shift = shift }
	end
	data.Duty = nil
	local gear, issued = duty.Gear, Rules.Police.Kit.Inventory
	for id, have in data.Inventory do
		local own = have - (issued[id] or 0)
		if own > 0 and not Police.Illicit(Registry.ById[id]) then
			gear.Inventory[id] = (gear.Inventory[id] or 0) + own
		end
	end
	data.Inventory, data.Loadout, data.Mags, data.Loose, data.VestWear = gear.Inventory, gear.Loadout, gear.Mags, gear.Loose, gear.VestWear
	return { Ok = true, Shift = shift }
end

-- Careers ------------------------------------------------------------------------------------

function Police.Rank(xp: number): (string, number, number?)
	local ranks = Rules.Police.Ranks
	local index = 1
	for at, rank in ranks do
		if xp >= rank[2] then
			index = at
		end
	end
	return ranks[index][1], index, if ranks[index + 1] then ranks[index + 1][2] else nil
end

local function award(force: Force, data: any, user: number, xp: number): number
	data.Police = data.Police or { XP = 0, Arrests = 0, Returned = 0, Shifts = 0 }
	data.Police.XP += xp
	local shift = force.Officers[user]
	if shift then
		shift.XP += xp
	end
	return xp
end
Police.Award = award

-- Incidents -----------------------------------------------------------------------------------
-- A card tells officers what happened and roughly where. It shows the last known area, never a live position.

function Police.Report(force: Force, id: string, name: string, where: any, stars: number, now: number)
	force.Incidents[id] = { Id = id, Name = name, Where = where, Stars = stars, At = now, Responding = {}, Seen = {} }
end

function Police.Respond(force: Force, user: number, id: any, yes: any): any
	local incident = if typeof(id) == "string" then force.Incidents[id] else nil
	if not incident or not force.Officers[user] then
		return no("Gone", "This alarm is over.")
	end
	incident.Responding[user] = if yes == true then true else nil
	return { Ok = true, Count = count(incident.Responding) }
end

-- An officer who answered the call reached the place. Pays once per officer and incident.
function Police.Attend(force: Force, data: any, user: number, id: string): number
	local incident = force.Incidents[id]
	if not incident or not force.Officers[user] or not incident.Responding[user] or incident.Seen[user] then
		return 0
	end
	incident.Seen[user] = true
	return award(force, data, user, Rules.Police.Response)
end

function Police.Close(force: Force, id: string)
	force.Incidents[id] = nil
end

-- Arrest ----------------------------------------------------------------------------------------

local function pairKey(a: number, b: number): string
	return a .. ">" .. b
end

-- The same two players again within a short time, squad and clan mates and friends: nobody earns by farming them.
local function pays(force: Force, officer: number, suspect: number, now: number, close: any): boolean
	local last = force.Pairs[pairKey(officer, suspect)]
	force.Pairs[pairKey(officer, suspect)] = now
	return close ~= true and (last == nil or now - last >= Rules.Police.SamePairMinutes * 60)
end

-- view: Stars, Surrendered, Downed, Close (squad, clan or friend). Takes the stolen goods and nothing else.
function Police.Arrest(force: Force, officer: number, officerData: any, suspect: number, data: any, view: any, now: number, op: any): any
	local seen = Ops.Seen(officerData, op, "arrest")
	if seen then
		return seen
	end
	if not force.Officers[officer] or force.Officers[suspect] or officer == suspect then
		return no("Role", "Only an officer on duty can do that.")
	elseif (view.Stars or 0) < 1 then
		return no("Innocent", "This player is not wanted.")
	elseif not view.Surrendered and not view.Downed then
		return no("Free", "The suspect has to give up or be down first.")
	end
	local taken, cash = {}, data.Dirty or 0
	data.Dirty = 0
	for id, have in table.clone(data.Inventory) do
		if Police.Illicit(Registry.ById[id]) then
			data.Inventory[id] = nil
			table.insert(taken, { Id = id, Count = have })
		end
	end
	table.sort(taken, function(a, b)
		return a.Id < b.Id
	end)
	local stars = math.clamp(view.Stars, 1, 5)
	local xp = if pays(force, officer, suspect, now, view.Close) then award(force, officerData, officer, Rules.Police.Arrest[stars]) else 0
	officerData.Police = officerData.Police or { XP = 0, Arrests = 0, Returned = 0, Shifts = 0 }
	officerData.Police.Arrests += 1
	force.Officers[officer].Arrests += 1
	return Ops.Keep(officerData, op, { Ok = true, Taken = taken, Cash = cash, XP = xp, Stars = stars }, "arrest")
end

-- Stolen cargo handed in at the station. From: who carried it last. Paid in clean money, with a cap for the shift.
function Police.Return(force: Force, officer: number, data: any, item: any, from: number?, close: any, now: number): any
	local shift = force.Officers[officer]
	if not shift or not item or item.Cargo ~= "Stolen" then
		return no("Cargo", "Only stolen cargo belongs here.")
	end
	local fair = from ~= nil and from ~= officer and pays(force, officer, from, now, close)
	local money = 0
	if fair then
		money = math.min(math.floor((item.Sealed or 0) * Rules.Police.Recovery), Rules.Police.RecoveryCap - shift.Paid)
		shift.Paid += money
		data.Money += money
		data.Police = data.Police or { XP = 0, Arrests = 0, Returned = 0, Shifts = 0 }
		data.Police.Returned += 1
	end
	return { Ok = true, Money = money, XP = if fair then award(force, data, officer, Rules.Police.Return) else 0 }
end

return Police
