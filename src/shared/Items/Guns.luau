--!strict
-- Guns: numbers of every weapon that can fire. The server decides with these; the client only draws.
-- Mk II handles and reloads better, Mk III adds a small extra magazine. Damage per shot grows little.

local Registry = require(script.Parent.Registry)

export type Gun = {
	Body: number,
	Head: number,
	Interval: number, -- seconds between shots
	Reload: number, -- seconds, some rounds left in the magazine
	ReloadEmpty: number,
	Magazine: number,
	Range: number,
	Falloff: number, -- studs after which damage starts to drop, down to 70 % at Range
	Kick: number, -- camera recoil, 1 = Mk I
	Ammo: string,
}

local MARKS: { [string]: { { [string]: number } } } = {
	["AK-47"] = {
		{ Body = 24, Head = 42, Interval = 0.095, Reload = 1.75, ReloadEmpty = 2, Magazine = 30, Range = 500, Falloff = 180, Kick = 1 },
		{ Body = 25, Head = 44, Interval = 0.095, Reload = 1.55, ReloadEmpty = 1.8, Magazine = 30, Range = 500, Falloff = 200, Kick = 0.85 },
		{ Body = 26, Head = 46, Interval = 0.095, Reload = 1.5, ReloadEmpty = 1.75, Magazine = 35, Range = 500, Falloff = 220, Kick = 0.75 },
	},
}

local Guns = {}

local BOXES: { [string]: number } = { AmmoLight = 30, AmmoMedium = 30, SS404 = 16, SS413 = 40, SS496 = 10 }

-- Rounds in one box of an ammo item.
function Guns.Box(ammo: string): number
	return BOXES[ammo] or 30
end

local cache: { [string]: Gun } = {}

-- The numbers of a weapon item, or nil when the weapon has no firing yet.
function Guns.Get(id: string?): Gun?
	local item = if id then Registry.ById[id] else nil
	if not item or not item.Family then
		return nil
	end
	if not cache[item.Id] then
		local marks = MARKS[item.Family]
		local row = marks and marks[item.Mark or 1]
		if not row then
			return nil
		end
		local gun: any = table.clone(row)
		gun.Ammo = item.Ammo
		cache[item.Id] = gun
	end
	return cache[item.Id]
end

function Guns.Damage(gun: Gun, head: boolean, distance: number): number
	local far = math.clamp((distance - gun.Falloff) / (gun.Range - gun.Falloff), 0, 1)
	return (if head then gun.Head else gun.Body) * (1 - 0.3 * far)
end

-- Shots and seconds to take 100 health plus armor at a distance.
function Guns.TimeToDown(gun: Gun, armor: number, distance: number): (number, number)
	local shots = math.ceil((100 + armor) / Guns.Damage(gun, false, distance) - 1e-6)
	return shots, (shots - 1) * gun.Interval
end

return Guns
