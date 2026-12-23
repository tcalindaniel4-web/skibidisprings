--!strict
-- Aim: which one of the nearby things the E key belongs to. Pure numbers, so it can be tested.
--   Precise  a loose item: wins only when the camera points right at it
--   others   drawers, crates, vehicles: a wide target around the point where the prompt sits
-- The thing chosen last keeps a small bonus, so the prompt does not flicker between two neighbours.

local Aim = {}

export type Candidate = { Key: any, Precise: boolean, Angle: number, Distance: number, Reach: number }

Aim.PRECISE = 0.095 -- radians around the reticle
Aim.ALONE = 0.26 -- a loose item with nothing else around may be aimed at loosely
Aim.WIDE = 0.55
Aim.KEEP = 0.03

local function best(list: { Candidate }, precise: boolean, limit: number, current: any): Candidate?
	local found: Candidate?, score = nil, math.huge
	for _, item in list do
		if item.Precise == precise and item.Distance <= item.Reach then
			local mine = item.Angle - (if item.Key == current then Aim.KEEP else 0)
			if mine <= limit then
				local value = mine + item.Distance * (if precise then 0.002 else 0.02)
				if value < score then
					found, score = item, value
				end
			end
		end
	end
	return found
end

-- The chosen thing, or nil. `current` is the key chosen last time.
function Aim.Pick(list: { Candidate }, current: any): any
	local pick = best(list, true, Aim.PRECISE, current) or best(list, false, Aim.WIDE, current) or best(list, true, Aim.ALONE, current)
	return if pick then pick.Key else nil
end

-- A loose item under the reticle that is just out of reach: "Move closer".
function Aim.TooFar(list: { Candidate }, extra: number): boolean
	for _, item in list do
		if item.Precise and item.Angle <= Aim.PRECISE and item.Distance > item.Reach and item.Distance <= item.Reach + extra then
			return true
		end
	end
	return false
end

return Aim
