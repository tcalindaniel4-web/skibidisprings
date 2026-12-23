--!strict
local Aim = require(game:GetService("ReplicatedStorage").Shared.Aim)

return function(t: any)
	local function bottle(angle: number, distance: number?): any
		return { Key = "bottle", Precise = true, Angle = angle, Distance = distance or 4, Reach = 5.2 }
	end
	local function medicine(angle: number): any
		return { Key = "medicine", Precise = true, Angle = angle, Distance = 4, Reach = 5.2 }
	end
	local function drawer(angle: number, distance: number?): any
		return { Key = "drawer", Precise = false, Angle = angle, Distance = distance or 4, Reach = 8 }
	end
	t.eq("looking at the bottle", Aim.Pick({ bottle(0.02), medicine(0.14), drawer(0.12) }, nil), "bottle")
	t.eq("looking at the medicine", Aim.Pick({ bottle(0.14), medicine(0.03), drawer(0.12) }, nil), "medicine")
	t.eq("looking down at the drawer", Aim.Pick({ bottle(0.16), medicine(0.17), drawer(0.03) }, nil), "drawer")
	t.eq("between two items the last one stays", Aim.Pick({ bottle(0.06), medicine(0.05) }, "bottle"), "bottle")
	t.eq("until the other one is clearly closer", Aim.Pick({ bottle(0.09), medicine(0.02) }, "bottle"), "medicine")
	t.eq("out of reach", Aim.Pick({ bottle(0.01, 6) }, nil), nil)
	t.ok("then it says Move closer", Aim.TooFar({ bottle(0.01, 6) }, 2.5))
	t.ok("not from across the room", not Aim.TooFar({ bottle(0.01, 12) }, 2.5))
	t.eq("a lone item is easy to aim at", Aim.Pick({ bottle(0.2) }, nil), "bottle")
	t.eq("behind the camera nothing is chosen", Aim.Pick({ bottle(2.5), drawer(2.6) }, nil), nil)
	t.eq("the nearer of two drawers", Aim.Pick({ drawer(0.1, 7), { Key = "near", Precise = false, Angle = 0.1, Distance = 3, Reach = 8 } }, nil), "near")
	-- sweeping the camera from the bottle to the drawer changes the prompt once
	local current, changes = nil, 0
	for step = 0, 100 do
		local angle = step / 100 * 0.2
		local noise = if step % 2 == 0 then 0.008 else -0.008
		local new = Aim.Pick({ bottle(math.max(0, angle + noise)), drawer(math.max(0, 0.2 - angle)) }, current)
		if new ~= current then
			changes += 1
			current = new
		end
	end
	t.eq("no flicker while the camera moves", changes, 2)
end
