--!strict
-- Doors: who opens a door of the city, and how long it takes. Public doors open for everybody. By day the doors of
-- the staff are locked; at night a criminal forces the back door of a shop or a home. A place with a major heist only
-- opens its inner doors while that heist runs. Doors with a colour key belong to the home robbery and are not listed.
-- Pure: the caller says where the door is and who stands there.

local Doors = {}

Doors.Push = 0.15 -- seconds to hold for an ordinary door
Doors.Away = 9 -- studs; a door only closes by itself when nobody is closer
Doors.Close = 8 -- seconds an ordinary door stays open
Doors.Broken = 300 -- seconds a forced door stays open, like the furniture that is refilled after the same time

local PUBLIC: { [string]: boolean } = { none = true, exit = true, travel = true }
local FORCE: { [string]: number } = { key = 2.5, alarm = 2.5, shutter = 3.5, keycard = 5, vip = 5, code = 5 }
local NEVER: { [string]: string } = { residents = "Private flats.", cell = "This cell stays locked.", staff = "Staff only.", card = "Guests only.", hidden = "" }

export type Place = {
	Lock: string,
	Major: boolean?, -- one of the seven places with a heist of their own
	Heist: boolean?, -- that heist is running right now
	Station: boolean?, -- the police station
	Vault: boolean?, -- a heavy vault door in a shop
}

local function no(reason: string): any
	return { Ok = false, Reason = reason }
end

function Doors.Ask(place: Place, mode: string?, role: string?): any
	local lock = place.Lock
	if PUBLIC[lock] or (place.Station and role == "Police" and lock ~= "cell") then
		return { Ok = true, Hold = Doors.Push }
	elseif place.Major then
		if place.Heist and lock ~= "cell" then
			return { Ok = true, Hold = Doors.Push }
		end
		return no(if NEVER[lock] and lock ~= "hidden" then NEVER[lock] else "Staff only.")
	elseif NEVER[lock] then
		return no(NEVER[lock])
	elseif not FORCE[lock] then
		return no("This door stays shut.")
	elseif role == "Police" then
		return { Ok = true, Hold = Doors.Push }
	elseif mode ~= "Night" or role ~= "Criminal" then
		return no("Staff only.")
	end
	return { Ok = true, Hold = if place.Vault then 8 else FORCE[lock], Forced = true }
end

-- Does the door swing shut now? since: when it was opened; near: somebody stands in reach.
function Doors.Shuts(forced: boolean, since: number, now: number, near: boolean): boolean
	return not near and now - since >= (if forced then Doors.Broken else Doors.Close)
end

return Doors
