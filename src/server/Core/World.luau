--!strict
-- World: every loose item and every piece of cargo that exists in the city, as plain data.
--   A loose item lies in one place and moves once into a bag.
--   Cargo has exactly one place at a time: the world, one player's hands, a vehicle slot, or gone.
-- A player reserves a thing, the arm reaches it, and the move is committed at the moment of contact.
-- No world access here; PickupService and CargoService draw what this module says.

local World = {}

export type Thing = {
	Id: string,
	Kind: string, -- Loose or Cargo
	Item: string,
	Count: number,
	Where: string, -- World, Hands, Slot or Gone
	Holder: string?, -- user id while in Hands, vehicle key while in Slot
	User: number?, -- who reserved it
	Action: string?, -- id of the running action
	Until: number, -- a reservation nobody finished ends by itself
	Source: string?, -- where it came from (home, shop, contract); decides alarms and resale
	Revision: number,
}
export type Store = { Things: { [string]: Thing }, Hands: { [number]: string }, Next: number, Done: { [string]: any } }

function World.New(): Store
	return { Things = {}, Hands = {}, Next = 0, Done = {} }
end

function World.Add(store: Store, kind: string, item: string, count: number?, source: string?): Thing
	store.Next += 1
	local thing: Thing = {
		Id = (if kind == "Cargo" then "c" else "w") .. store.Next,
		Kind = kind,
		Item = item,
		Count = count or 1,
		Where = "World",
		Until = 0,
		Source = source,
		Revision = 1,
	}
	store.Things[thing.Id] = thing
	return thing
end

local function clear(thing: Thing)
	thing.User, thing.Action, thing.Until = nil, nil, 0
end

-- Reserves a thing for one player. Returns the id of the action that may finish it.
function World.Reserve(store: Store, id: string, user: number, now: number, seconds: number): (boolean, string)
	local thing = store.Things[id]
	if not thing or thing.Where == "Gone" then
		return false, "Gone"
	elseif thing.User and thing.Until > now and thing.User ~= user then
		return false, "Busy"
	elseif thing.User == user and thing.Until > now then
		return false, "Working"
	elseif thing.Where == "Hands" and thing.Holder ~= tostring(user) then
		return false, "Busy"
	elseif thing.Kind == "Cargo" and thing.Where ~= "Hands" and store.Hands[user] then
		return false, "HandsFull"
	end
	store.Next += 1
	thing.User, thing.Until, thing.Action = user, now + seconds, "a" .. store.Next
	return true, thing.Action :: string
end

function World.Release(store: Store, id: string, action: string?)
	local thing = store.Things[id]
	if thing and (action == nil or thing.Action == action) then
		clear(thing)
	end
end

-- Checks that this action still owns the thing. A repeated request gets its first answer again.
local function claim(store: Store, id: string, user: number, action: string, now: number): (Thing?, any)
	local done = store.Done[action]
	if done then
		return nil, done
	end
	local thing = store.Things[id]
	if not thing or thing.Where == "Gone" then
		return nil, { Ok = false, Why = "Gone" }
	elseif thing.User ~= user or thing.Action ~= action or thing.Until <= now then
		return nil, { Ok = false, Why = "Expired" }
	end
	return thing, nil
end

local function finish(store: Store, thing: Thing, action: string, result: any): any
	clear(thing)
	thing.Revision += 1
	store.Done[action] = result
	return result
end

-- Moves a loose item into a bag. give(id, count) returns true when the bag took all of it.
function World.PickUp(store: Store, id: string, user: number, action: string, now: number, give: (string, number) -> boolean): any
	local thing, answer = claim(store, id, user, action, now)
	if not thing then
		return answer
	end
	if thing.Kind ~= "Loose" then
		World.Release(store, id, action)
		return { Ok = false, Why = "Cargo" }
	end
	-- As many as fit; the rest stays where it is.
	local taken = 0
	if give(thing.Item, thing.Count) then
		taken = thing.Count
	else
		while taken < thing.Count - 1 and give(thing.Item, 1) do
			taken += 1
		end
	end
	if taken == 0 then
		World.Release(store, id, action)
		return { Ok = false, Why = "Full" }
	end
	thing.Count -= taken
	if thing.Count == 0 then
		thing.Where = "Gone"
	end
	return finish(store, thing, action, { Ok = true, Item = thing.Item, Count = taken, Left = thing.Count })
end

-- Cargo into the hands, from the floor or from a vehicle.
function World.Lift(store: Store, id: string, user: number, action: string, now: number): any
	local thing, answer = claim(store, id, user, action, now)
	if not thing then
		return answer
	elseif thing.Kind ~= "Cargo" or store.Hands[user] then
		World.Release(store, id, action)
		return { Ok = false, Why = if store.Hands[user] then "HandsFull" else "Loose" }
	end
	thing.Where, thing.Holder = "Hands", tostring(user)
	store.Hands[user] = id
	return finish(store, thing, action, { Ok = true, Item = thing.Item })
end

function World.Load(store: Store, vehicle: string): number
	local count = 0
	for _, thing in store.Things do
		if thing.Where == "Slot" and thing.Holder == vehicle then
			count += 1
		end
	end
	return count
end

-- Cargo from the hands into a vehicle slot.
function World.Stow(store: Store, user: number, vehicle: string, capacity: number): any
	local id = store.Hands[user]
	local thing = id and store.Things[id]
	if not thing then
		return { Ok = false, Why = "Empty" }
	elseif World.Load(store, vehicle) >= capacity then
		return { Ok = false, Why = "TrunkFull" }
	end
	store.Hands[user] = nil
	thing.Where, thing.Holder = "Slot", vehicle
	clear(thing)
	thing.Revision += 1
	return { Ok = true, Id = id, Item = thing.Item }
end

-- Cargo from the hands onto the ground. Returns the id, or nil with empty hands.
function World.PutDown(store: Store, user: number): string?
	local id = store.Hands[user]
	local thing = id and store.Things[id]
	store.Hands[user] = nil
	if not thing then
		return nil
	end
	thing.Where, thing.Holder = "World", nil
	clear(thing)
	thing.Revision += 1
	return id
end

-- A vehicle that is removed puts its cargo back into the world. Returns the ids.
function World.Spill(store: Store, vehicle: string): { string }
	local ids = {}
	for id, thing in store.Things do
		if thing.Where == "Slot" and thing.Holder == vehicle then
			thing.Where, thing.Holder = "World", nil
			clear(thing)
			thing.Revision += 1
			table.insert(ids, id)
		end
	end
	table.sort(ids)
	return ids
end

-- Cargo handed in, sold or processed. Works from the hands only, once.
function World.Consume(store: Store, user: number): any
	local id = store.Hands[user]
	local thing = id and store.Things[id]
	if not thing then
		return { Ok = false, Why = "Empty" }
	end
	store.Hands[user] = nil
	thing.Where, thing.Holder = "Gone", nil
	thing.Revision += 1
	return { Ok = true, Id = id, Item = thing.Item, Source = thing.Source }
end

-- Takes a thing out of the game, wherever it is.
function World.Remove(store: Store, id: string)
	local thing = store.Things[id]
	if thing then
		for user, held in store.Hands do
			if held == id then
				store.Hands[user] = nil
			end
		end
		thing.Where, thing.Holder = "Gone", nil
		clear(thing)
		thing.Revision += 1
	end
end

-- Everything a leaving player was doing: reservations end, carried cargo goes back to the ground.
function World.Leave(store: Store, user: number): string?
	for _, thing in store.Things do
		if thing.User == user then
			clear(thing)
		end
	end
	return World.PutDown(store, user)
end

function World.Of(store: Store, user: number): Thing?
	local id = store.Hands[user]
	return if id then store.Things[id] else nil
end

return World
