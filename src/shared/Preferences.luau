--!strict
-- Preferences: what a player can set for themselves. Shared, so the page shows exactly what the server accepts.
-- Every entry changes something that exists; sound groups come with the first sounds of the game.

local Preferences = {}

Preferences.List = {
	{ Key = "Fov", Name = "Field of view", Text = "Degrees while walking. Running widens it, aiming narrows it.", Min = 66, Max = 92, Step = 1, Default = 77 },
	{ Key = "Look", Name = "Mouse sensitivity", Text = "Percent, on foot.", Min = 20, Max = 300, Step = 10, Default = 100 },
	{ Key = "Aim", Name = "Aim sensitivity", Text = "Percent of the normal speed while aiming.", Min = 20, Max = 200, Step = 10, Default = 100 },
	{ Key = "InvertY", Name = "Invert vertical look", Text = "Mouse up looks down.", Default = false },
	{ Key = "LeftShoulder", Name = "Start on the left shoulder", Text = "X still swaps shoulders at any time.", Default = false },
	{ Key = "Scale", Name = "Interface size", Text = "Percent, for windows and cards.", Min = 80, Max = 120, Step = 5, Default = 100 },
	{ Key = "Calm", Name = "Reduced motion", Text = "Windows appear without movement and alarms do not pulse.", Default = false },
	{ Key = "Guide", Name = "Show the first steps", Text = "The small card that explains what to try next.", Default = true },
} :: { any }

function Preferences.Defaults(): { [string]: any }
	local out = {}
	for _, entry in Preferences.List do
		out[entry.Key] = entry.Default
	end
	return out
end

-- Anything a client or an old save says becomes a full, valid set.
function Preferences.Clean(raw: any): { [string]: any }
	local out = Preferences.Defaults()
	if typeof(raw) == "table" then
		for _, entry in Preferences.List do
			local value = raw[entry.Key]
			if typeof(value) == typeof(entry.Default) then
				if typeof(value) == "number" then
					if value == value then
						out[entry.Key] = entry.Min + math.round((math.clamp(value, entry.Min, entry.Max) - entry.Min) / entry.Step) * entry.Step
					end
				else
					out[entry.Key] = value
				end
			end
		end
	end
	return out
end

return Preferences
