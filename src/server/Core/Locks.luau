--!strict
-- Locks: doors and safes that need a key or a Mini Drill. Pure state, no world access.
--   Begin reserves one tool, Finish takes it exactly once and opens the lock, Cancel gives it back.
-- A tool reserved for one lock cannot start another one, and two players cannot work on one lock.

local Locks = {}

export type Need = { Items: { string }, Name: string, Seconds: number }
export type Lock = {
	Need: Need,
	Open: boolean,
	Worker: number?, -- user id working on it now
	Item: string?, -- the tool that player reserved
	Since: number,
}

local reserved: { [number]: { [string]: number } } = {}

function Locks.New(need: Need): Lock
	return { Need = need, Open = false, Worker = nil, Item = nil, Since = 0 }
end

-- The first owned tool that is not already in use elsewhere.
local function free(inventory: { [string]: number }, user: number, need: Need): string?
	local held = reserved[user]
	for _, id in need.Items do
		if (inventory[id] or 0) - (if held then held[id] or 0 else 0) >= 1 then
			return id
		end
	end
	return nil
end

local function release(lock: Lock)
	local user, item = lock.Worker, lock.Item
	lock.Worker, lock.Item = nil, nil
	if user and item and reserved[user] then
		local left = (reserved[user][item] or 0) - 1
		reserved[user][item] = if left > 0 then left else nil
		if next(reserved[user]) == nil then
			reserved[user] = nil
		end
	end
end

function Locks.Begin(lock: Lock, inventory: { [string]: number }, user: number, now: number): (boolean, string)
	if lock.Open then
		return false, "Open"
	elseif lock.Worker then
		return false, if lock.Worker == user then "Working" else "Busy"
	end
	local item = free(inventory, user, lock.Need)
	if not item then
		return false, "Missing"
	end
	lock.Worker, lock.Item, lock.Since = user, item, now
	reserved[user] = reserved[user] or {}
	reserved[user][item] = (reserved[user][item] or 0) + 1
	return true, item
end

function Locks.Cancel(lock: Lock, user: number?)
	if lock.Worker and (user == nil or lock.Worker == user) then
		release(lock)
	end
end

-- take: removes one tool from the player's bag; false when it is gone (sold, dropped, lost).
function Locks.Finish(lock: Lock, user: number, now: number, take: (string) -> boolean): (boolean, string)
	if lock.Open then
		return false, "Open"
	elseif lock.Worker ~= user or not lock.Item then
		return false, "NotYours"
	elseif now - lock.Since < lock.Need.Seconds - 0.05 then
		return false, "TooSoon"
	end
	local item = lock.Item
	release(lock)
	if not take(item) then
		return false, "Missing"
	end
	lock.Open = true
	return true, item
end

function Locks.Reset(lock: Lock)
	release(lock)
	lock.Open = false
end

function Locks.Reserved(user: number, item: string): number
	return if reserved[user] then reserved[user][item] or 0 else 0
end

return Locks
