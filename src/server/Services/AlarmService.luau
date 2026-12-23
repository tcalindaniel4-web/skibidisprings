--!strict
-- AlarmService: the orange fuse boxes of homes and shops. A building joins with two kinds of parts of the map:
--   tag "AlarmBox"  (attributes Building, Kind = home or store): where the box hangs
--   tag "AlarmZone" (attribute Building): invisible parts that fill the inside
-- Core.Alarm keeps the clock; this service watches the zones, the box and the siren.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local Actions = require(game:GetService("ReplicatedStorage").Shared.Actions)
local Rules = require(game:GetService("ReplicatedStorage").Shared.Rules)
local Alarm = require(script.Parent.Parent.Core.Alarm)
local Remotes = require(script.Parent.Remotes)
local ShiftService = require(script.Parent.ShiftService)

local AlarmService = {}

local REARM = 300 -- seconds after an incident, once nobody is inside
local HEAR = 220

type Site = { Box: Alarm.Box, Part: BasePart, Zones: { BasePart }, Prompt: ProximityPrompt, Light: PointLight, Inside: { [Player]: boolean }, Quiet: number?, Zoned: boolean }

local sites: { [string]: Site } = {}
local wanted: { [Player]: any } = {}
local random = Random.new()
AlarmService.Dispatched = {} :: { (string, Vector3, { Player }) -> () }

local function now(): number
	return workspace:GetServerTimeNow()
end

-- ------------------------------------------------------------------ wanted level

function AlarmService.Raise(player: Player, crime: string)
	local entry = wanted[player] or { Level = 0 }
	wanted[player] = entry
	player:SetAttribute("Wanted", Alarm.Raise(entry, crime, os.time()))
end

function AlarmService.Clear(player: Player)
	wanted[player] = nil
	player:SetAttribute("Wanted", nil)
end

local function seen(player: Player): boolean
	local own = player.Character and Actions.Where(player.Character)
	if not own then
		return false
	end
	for _, other in Players:GetPlayers() do
		if other ~= player and other:GetAttribute("Role") == "Police" and other.Character and (Actions.Where(other.Character) - own).Magnitude < 90 then
			return true
		end
	end
	return false
end

-- ------------------------------------------------------------------ one building

local function send(id: string, site: Site)
	local payload = { Id = id, Name = site.Box.Name, State = site.Box.State, Until = site.Box.Until }
	site.Part:SetAttribute("Alarm", site.Box.State)
	local at = site.Part.Position
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character and player:GetAttribute("Location") == "City" and ((Actions.Where(character) - at).Magnitude < HEAR or site.Box.Intruders[player.UserId]) then
			Remotes.CityState:FireClient(player, "alarm", payload)
		end
	end
end

local function lamp(site: Site, color: Color3, bright: number)
	site.Light.Color = color
	site.Light.Brightness = bright
	local led = site.Part:FindFirstChild("Led")
	if led and led:IsA("BasePart") then
		led.Color = color
	end
end

local ORANGE, GREEN, RED = Color3.fromRGB(255, 150, 40), Color3.fromRGB(90, 230, 110), Color3.fromRGB(255, 50, 50)

local function inside(zone: BasePart, point: Vector3): boolean
	local at = zone.CFrame:PointToObjectSpace(point)
	local half = zone.Size / 2
	return math.abs(at.X) <= half.X and math.abs(at.Y) <= half.Y and math.abs(at.Z) <= half.Z
end

-- The box can be built by the map or, where the map only has a marker, by this service.
local function dress(part: BasePart)
	if part:FindFirstChild("Led") or part:GetAttribute("OwnModel") then
		return
	end
	part.Color = Color3.fromRGB(240, 130, 30)
	part.Material = Enum.Material.Metal
	part.Transparency = 0
	local function piece(name: string, size: Vector3, offset: Vector3, color: Color3, material: Enum.Material)
		local extra = Instance.new("Part")
		extra.Name = name
		extra.Size = size
		extra.CFrame = part.CFrame * CFrame.new(offset)
		extra.Color = color
		extra.Material = material
		extra.Anchored, extra.CanCollide, extra.CanTouch, extra.CanQuery = true, false, false, false
		extra.Parent = part
	end
	local s = part.Size
	piece("Door", Vector3.new(s.X * 0.84, s.Y * 0.84, 0.06), Vector3.new(0, 0, -s.Z / 2), Color3.fromRGB(255, 165, 60), Enum.Material.Metal)
	piece("Led", Vector3.new(0.14, 0.14, 0.08), Vector3.new(s.X * 0.28, s.Y * 0.3, -s.Z / 2 - 0.04), ORANGE, Enum.Material.Neon)
	piece("Slot", Vector3.new(s.X * 0.5, 0.08, 0.08), Vector3.new(-s.X * 0.08, -s.Y * 0.2, -s.Z / 2 - 0.02), Color3.fromRGB(40, 36, 44), Enum.Material.Metal)
end

local function near(player: Player, part: BasePart, reach: number): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return character ~= nil and humanoid ~= nil and humanoid.Health > 0 and not humanoid.SeatPart and (Actions.Where(character) - part.Position).Magnitude <= reach
end

local working: { [Player]: string } = {}

local function stop(player: Player, why: string?)
	local id = working[player]
	if id then
		working[player] = nil
		Alarm.Stop(sites[id].Box, player.UserId)
		sites[id].Prompt.Enabled = sites[id].Box.State == "Armed" or sites[id].Box.State == "Counting"
		if player.Character then
			player.Character:SetAttribute("HandsBusy", nil)
			player.Character:SetAttribute("BusyPoint", nil)
		end
		if player.Parent == Players then
			Remotes.CityState:FireClient(player, "pulse", { Close = true, Why = why })
		end
	end
end

local function work(player: Player, id: string)
	local site = sites[id]
	if not site or not site.Part then
		return -- major heists and buildings without a fuse box
	elseif not ShiftService.Allows("Robbery") then
		Remotes.Notify:FireClient(player, "Nothing to do here during the Day Shift.", "info")
		return
	elseif player:GetAttribute("Role") ~= "Criminal" or not near(player, site.Part, 9) or working[player] or (player.Character :: Model):GetAttribute("HandsBusy") then
		return
	end
	local answer = Alarm.Work(site.Box, player.UserId, now(), function()
		return random:NextNumber()
	end)
	if not answer.Ok then
		Remotes.Notify:FireClient(player, answer.Reason, "info")
		return
	end
	working[player] = id
	site.Prompt.Enabled = false;
	(player.Character :: Model):SetAttribute("HandsBusy", "FuseBox");
	(player.Character :: Model):SetAttribute("BusyPoint", site.Part.Position)
	Remotes.CityState:FireClient(player, "pulse", { Zones = answer.Zones, Period = answer.Period, Window = answer.Window, From = answer.From, Round = 1, Name = site.Box.Name })
end
AlarmService.Work = work -- what the E key does

function AlarmService.Press(player: Player, at: any)
	local id = working[player]
	if not id then
		return
	end
	local site = sites[id]
	if not near(player, site.Part, 10) then
		stop(player, "Far")
		return
	end
	local result = Alarm.Press(site.Box, player.UserId, at, now())
	if result.Done then
		lamp(site, GREEN, 1)
		stop(player, "Done")
		send(id, site)
		ShiftService.Note(player, "Alarms", 1)
	elseif result.Why == "Ringing" or result.Why == "Off" then
		stop(player, result.Why)
	else
		Remotes.CityState:FireClient(player, "pulse", { Round = result.Round, Hit = result.Ok, Why = result.Why })
	end
end

function AlarmService.Stop(player: Player)
	stop(player, "Left")
end

-- The property starts a new cycle: armed again, contents and doors are reset by their own services.
function AlarmService.Reset(id: string)
	local site = sites[id]
	if site then
		for player, at in working do
			if at == id then
				stop(player, "Reset")
			end
		end
		Alarm.Reset(site.Box)
		site.Quiet = nil
		site.Prompt.Enabled = true
		lamp(site, ORANGE, 0.6)
		send(id, site)
	end
end

function AlarmService.State(id: string): string?
	return if sites[id] then sites[id].Box.State else nil
end

function AlarmService.Register(id: string, part: BasePart, zones: { BasePart }, kind: string, title: string?)
	if sites[id] then
		return
	end
	local box = Alarm.New(id, title or id, kind)
	if not box then
		return -- this building has its own security
	end
	dress(part)
	local light = Instance.new("PointLight")
	light.Range, light.Brightness, light.Color, light.Shadows = 9, 0.6, ORANGE, false
	light.Parent = part
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "FusePrompt"
	prompt.ActionText = "Cut the alarm"
	prompt.ObjectText = "Fuse Box"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 7
	prompt.HoldDuration = 0.2
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("Reach", 7)
	prompt:SetAttribute("NeedsFree", true)
	prompt.Parent = part
	CollectionService:AddTag(prompt, "AimPrompt")
	prompt.Triggered:Connect(function(player: Player)
		work(player, id)
	end)
	sites[id] = { Box = box, Part = part, Zones = zones, Prompt = prompt, Light = light, Inside = {}, Quiet = nil, Zoned = #zones > 0 }
end

local function step()
	local time = now()
	local night = ShiftService.Allows("Robbery")
	for id, site in sites do
		local someone = false
		if night then
			for _, player in Players:GetPlayers() do
				local character = player.Character
				if player:GetAttribute("Location") ~= "City" or player:GetAttribute("Role") == "Police" or not character then
					continue
				end
				local point = Actions.Where(character)
				for _, zone in site.Zones do
					if inside(zone, point) then
						someone = true
						local what = Alarm.Enter(site.Box, player.UserId, time)
						if what == "Started" then
							lamp(site, ORANGE, 2)
							send(id, site)
						end
						break
					end
				end
			end
		end
		local event = Alarm.Tick(site.Box, time)
		if event == "Dispatch" then
			site.Prompt.Enabled = false
			lamp(site, RED, 4)
			local intruders = {}
			for _, player in Players:GetPlayers() do
				if site.Box.Intruders[player.UserId] and player:GetAttribute("Location") == "City" then
					table.insert(intruders, player)
					AlarmService.Raise(player, site.Box.Kind)
				end
				if working[player] == id then
					stop(player, "Late")
				end
			end
			send(id, site)
			for _, listener in AlarmService.Dispatched do
				task.spawn(listener, site.Box.Name, site.Part.Position, intruders)
			end
		elseif event == "Silent" then
			lamp(site, RED, 0.6)
			send(id, site)
		end
		if site.Box.State == "Ringing" or site.Box.State == "Off" then
			if someone or site.Box.Until then
				site.Quiet = nil
			else
				site.Quiet = site.Quiet or time
				if time - site.Quiet :: number > REARM then
					AlarmService.Reset(id)
				end
			end
		end
	end
	for player, id in working do
		if not near(player, sites[id].Part, 10) then
			stop(player, "Far")
		end
	end
	for player, entry in wanted do
		local level = Alarm.Cool(entry, os.time(), seen(player))
		if level == 0 then
			AlarmService.Clear(player)
		elseif player:GetAttribute("Wanted") ~= level then
			player:SetAttribute("Wanted", level)
		end
	end
end

local function discover(part: Instance)
	if not part:IsA("BasePart") then
		return
	end
	local building = part:GetAttribute("Building")
	if typeof(building) ~= "string" then
		return
	end
	local zones = {}
	for _, zone in CollectionService:GetTagged("AlarmZone") do
		if zone:IsA("BasePart") and zone:GetAttribute("Building") == building then
			table.insert(zones, zone)
		end
	end
	AlarmService.Register(building, part, zones, if part:GetAttribute("Kind") == "store" then "store" else "home", part:GetAttribute("Title") :: string?)
end

function AlarmService.Start()
	CollectionService:GetInstanceAddedSignal("AlarmBox"):Connect(function(part)
		task.defer(discover, part)
	end)
	for _, part in CollectionService:GetTagged("AlarmBox") do
		discover(part)
	end
	table.insert(ShiftService.Left, function(player: Player)
		stop(player, "Left")
		AlarmService.Clear(player)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		stop(player, nil)
		wanted[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(0.2)
			step()
		end
	end)
end

return AlarmService
