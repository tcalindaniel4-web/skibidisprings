--!strict
-- ShiftService: which shift the city runs, who is inside and what the rules allow. Everything that depends on Day or
-- Night asks here. TravelService opens and closes the visits.
--   workspace attribute CityMode: "Day", "Night" or nil while nobody is in the city.

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")

local Shift = require(script.Parent.Parent.Core.Shift)
local DataService = require(script.Parent.DataService)
local Remotes = require(script.Parent.Remotes)

local ShiftService = {}

local city = Shift.New()
ShiftService.City = city

-- PoliceDuty answers whether a player may join the police now. The police service replaces it.
ShiftService.PoliceDuty = function(_player: Player): (boolean, string)
	return false, "The SSPD is not recruiting yet."
end
ShiftService.Entered = {} :: { (Player, any) -> () }
ShiftService.Left = {} :: { (Player, any) -> () }

-- Moving to a city server that runs the other shift. Off until the owner sets up more than one server; it gets the
-- player and the ticket, and returns whether the teleport really started.
ShiftService.Transfer = nil :: ((Player, any) -> boolean)?

function ShiftService.Mode(): string?
	return city.Mode
end

-- May this happen here and now? Outside the city no shift rule is active.
function ShiftService.Allows(action: string): boolean
	return Shift.Allows(city.Mode, action)
end

-- Players only hurt each other in the city at night.
function ShiftService.CanHurt(attacker: Player, victim: Player): boolean
	return attacker ~= victim and attacker:GetAttribute("Location") == "City" and victim:GetAttribute("Location") == "City" and Shift.Allows(city.Mode, "PvP")
end

function ShiftService.Info(player: Player): any
	local duty, reason = ShiftService.PoliceDuty(player)
	return { Mode = city.Mode, Count = Shift.Count(city), Police = duty, PoliceReason = reason, Transfer = ShiftService.Transfer ~= nil }
end

-- Checks a wish from the world map. Returns the answer of Core.Shift, or nil after telling the player why not.
function ShiftService.Ask(player: Player, mode: any, role: any, squad: number): any
	local answer = Shift.Ask(city, mode, role, squad)
	if answer.Ok and answer.Role == "Police" then
		local duty, reason = ShiftService.PoliceDuty(player)
		if not duty then
			answer = { Ok = false, Reason = reason }
		end
	end
	if not answer.Ok then
		Remotes.Notify:FireClient(player, answer.Reason, "error")
		return nil
	end
	if answer.Go == "Transfer" then
		local data = DataService.Get(player)
		local transfer = ShiftService.Transfer
		if not data or not transfer then
			Remotes.Notify:FireClient(player, "This city runs the " .. (if city.Mode == "Day" then "Day" else "Night") .. " Shift right now. Join it, or come back when it is empty.", "info")
			return nil
		end
		local trip = Shift.Depart(data, "City", answer, os.time(), HttpService:GenerateGUID(false))
		if not trip.Ok then
			Remotes.Notify:FireClient(player, trip.Reason, "error")
			return nil
		end
		local ok, started = pcall(transfer, player, trip.Ticket)
		if not ok or not started then
			Shift.Stay(data)
			Remotes.Notify:FireClient(player, "The trip did not start. Nothing was lost.", "error")
		end
		return nil
	end
	return answer
end

function ShiftService.Enter(player: Player, answer: any): boolean
	local result = Shift.Enter(city, player.UserId, answer, os.time())
	if not result.Ok then
		Remotes.Notify:FireClient(player, result.Reason, "error")
		return false
	end
	workspace:SetAttribute("CityMode", city.Mode)
	player:SetAttribute("Role", if answer.Role == "Citizen" then "Civil" else answer.Role)
	for _, listener in ShiftService.Entered do
		task.spawn(listener, player, result.Visit)
	end
	return true
end

-- The visit ends at once: the criminal streak is over, goods and their origin stay with the player.
function ShiftService.Leave(player: Player)
	local visit = Shift.Leave(city, player.UserId, os.time())
	workspace:SetAttribute("CityMode", city.Mode)
	if visit then
		for _, listener in ShiftService.Left do
			task.spawn(listener, player, visit)
		end
		if player.Parent == Players and visit.Seconds >= 20 then
			Remotes.CityState:FireClient(player, "visit", visit)
		end
	end
end

function ShiftService.Note(player: Player, key: string, amount: number)
	Shift.Note(city, player.UserId, key, amount)
end

function ShiftService.Visit(player: Player): any
	return city.Visits[player.UserId]
end

function ShiftService.Start()
	workspace:SetAttribute("CityMode", nil)
	Players.PlayerRemoving:Connect(ShiftService.Leave)
	DataService.OnLoaded(function(_, profile)
		-- a trip that never arrived ends here; this server is home
		Shift.Stay(profile.Data)
	end)
end

return ShiftService
