--!strict
-- Lifts: where a lift goes next. One press takes the next open stop above; from the top it goes back to the entry.
-- A closed stop (a floor that belongs to a heist) only opens while somebody may be there, but the way down is always
-- free: nobody is left upstairs. Pure: the caller knows the stops and which rules are open.

local Lifts = {}

export type Stop = { Index: number, Floor: string, Closed: boolean? }

-- stops: the stops of one lift; from: the Index where the player stands; open: closed floors may be entered now.
function Lifts.Next(stops: { Stop }, from: number, open: boolean): Stop?
	local up: Stop? = nil
	local down: Stop? = nil
	for _, stop in stops do
		if stop.Index > from and (open or not stop.Closed) and (not up or stop.Index < up.Index) then
			up = stop
		elseif stop.Index < from and (not down or stop.Index < down.Index) then
			down = stop
		end
	end
	return up or down
end

return Lifts
