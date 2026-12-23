--!strict
-- Alarm: the orange fuse box of a home or shop. The first person who breaks in starts one countdown for the whole
-- building. Three well timed pulses at the box end it; at zero the siren starts and the police hear about it once.
-- Pure: times and random numbers come from the caller.

local Rules = require(game:GetService("ReplicatedStorage").Shared.Rules)

local Alarm = {}

export type Box = {
	Id: string,
	Name: string,
	Kind: string, -- home or store
	State: string, -- Armed, Counting, Off, Ringing
	Until: number?, -- end of the countdown, or of the siren
	Intruders: { [number]: boolean },
	By: number?, -- who works at the box
	Pulse: any?,
	Cycle: number,
}

-- These buildings have cameras, terminals and guards of their own.
Alarm.Exempt = {
	["Skibidi Springs Bank"] = true, ["Police Station"] = true, ["Sigma Exchange"] = true, ["Grand Hotel"] = true,
	Casino = true, Nightclub = true, ["Art Museum"] = true,
}

function Alarm.New(id: string, name: string, kind: string): Box?
	if Alarm.Exempt[name] then
		return nil
	end
	return { Id = id, Name = name, Kind = kind, State = "Armed", Until = nil, Intruders = {}, By = nil, Pulse = nil, Cycle = 1 }
end

-- Somebody without a right to be here stepped inside. Only the first entry starts the clock.
function Alarm.Enter(box: Box, user: number, now: number): string
	if box.State == "Off" then
		return "Quiet"
	end
	box.Intruders[user] = true
	if box.State ~= "Armed" then
		return "Known"
	end
	box.State = "Counting"
	box.Until = now + Rules.Alarm.Countdown
	return "Started"
end

function Alarm.Left(box: Box, now: number): number
	return if box.State == "Counting" and box.Until then math.max(0, box.Until - now) else 0
end

-- Opens the box for one player. Each round has one moment in which the pulse is in the green zone.
function Alarm.Work(box: Box, user: number, now: number, random: () -> number): any
	if box.State == "Off" then
		return { Ok = false, Why = "Off", Reason = "This alarm is already off." }
	elseif box.State == "Ringing" then
		return { Ok = false, Why = "Late", Reason = "Too late. The police are on their way." }
	elseif box.By and box.By ~= user then
		return { Ok = false, Why = "Busy", Reason = "Somebody is already working at the fuse box." }
	end
	local rounds = {}
	for index = 1, Rules.Alarm.Pulse.Rounds do
		rounds[index] = 0.25 + 0.6 * math.clamp(random(), 0, 1) -- where in the period the zone sits
	end
	box.By = user
	box.Pulse = { Zones = rounds, Round = 1, From = now, Last = 0 }
	return { Ok = true, Zones = rounds, Period = Rules.Alarm.Pulse.Period, Window = Rules.Alarm.Pulse.Window, From = now }
end

-- One press. "at" is the moment the player saw; a small delay is normal, anything else uses the server's own clock.
function Alarm.Press(box: Box, user: number, at: any, now: number): any
	local pulse = box.Pulse
	if box.By ~= user or not pulse then
		return { Ok = false, Why = "Closed" }
	elseif box.State == "Off" or box.State == "Ringing" then
		Alarm.Stop(box, user)
		return { Ok = false, Why = box.State }
	end
	if typeof(at) ~= "number" or at ~= at or at > now + 0.05 or at < now - 0.3 then
		at = now
	end
	if at - pulse.Last < 0.25 then
		return { Ok = false, Why = "Fast", Round = pulse.Round }
	end
	pulse.Last = at
	local rules = Rules.Alarm.Pulse
	local phase = ((at - pulse.From) % rules.Period) / rules.Period
	local away = math.abs(phase - pulse.Zones[pulse.Round])
	away = math.min(away, 1 - away) * rules.Period
	if away > rules.Window / 2 then
		pulse.Round = 1
		return { Ok = false, Why = "Miss", Round = 1 }
	end
	pulse.Round += 1
	if pulse.Round <= rules.Rounds then
		return { Ok = true, Round = pulse.Round }
	end
	box.State, box.Until = "Off", nil
	box.By, box.Pulse = nil, nil
	return { Ok = true, Done = true }
end

function Alarm.Stop(box: Box, user: number)
	if box.By == user then
		box.By, box.Pulse = nil, nil
	end
end

-- Call often. Returns "Dispatch" exactly once per incident and "Silent" when the siren ends.
function Alarm.Tick(box: Box, now: number): string?
	if box.State == "Counting" and now >= (box.Until or 0) then
		box.State = "Ringing"
		box.Until = now + Rules.Alarm.Siren
		box.By, box.Pulse = nil, nil
		return "Dispatch"
	elseif box.State == "Ringing" and box.Until and now >= box.Until then
		box.Until = nil
		return "Silent"
	end
	return nil
end

-- The next incident starts from the beginning.
function Alarm.Reset(box: Box)
	box.State, box.Until, box.By, box.Pulse = "Armed", nil, nil, nil
	box.Intruders = {}
	box.Cycle += 1
end

-- Wanted level ------------------------------------------------------------------------
-- One star per kind of crime, one more for repeating it, five at most. Hiding cools it down one star at a time.

function Alarm.Raise(wanted: any, crime: string, now: number): number
	local level = Rules.Wanted[crime] or 0
	if level == 0 then
		return wanted.Level or 0
	end
	local current = wanted.Level or 0
	wanted.Level = math.min(5, if current >= level then current + 1 else level)
	wanted.At = now
	return wanted.Level
end

function Alarm.Cool(wanted: any, now: number, seen: boolean): number
	if (wanted.Level or 0) > 0 then
		if seen then
			wanted.At = now
		elseif now - (wanted.At or now) >= Rules.WantedCool then
			wanted.Level -= 1
			wanted.At = now
		end
	end
	return wanted.Level or 0
end

return Alarm
