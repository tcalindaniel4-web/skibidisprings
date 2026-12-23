--!strict
-- City: the small cards of a visit. A burglar alarm counting down, the pulse of a fuse box, what a death cost, the
-- running contract with its marker, and the summary when you leave. The server sends everything (CityState).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared.Format)
local Icons = require(Shared.Icons)
local Registry = require(Shared.Items.Registry)
local Kit = require(script.Parent.Kit)
local Parts = require(script.Parent.Parts)
local Theme = require(script.Parent.Theme)

local City = {}
City.State = {} :: { [string]: any } -- the last message of each kind

local player = Players.LocalPlayer

local text, panel = Parts.at, Parts.panel

function City.Mount(gui: Instance)
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local event = remotes:WaitForChild("CityState") :: RemoteEvent
	local action = remotes:WaitForChild("CityAction") :: RemoteEvent

	-- Alarm -------------------------------------------------------------------------
	local alarm = panel(gui, "AlarmCard", Vector2.new(330, 74), Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 118), Theme.Colors.Sunset)
	local alarmTitle = text(alarm, "", 16, Theme.Colors.Text, 16, 8, 230, 22)
	local alarmNote = text(alarm, "", 13, Theme.Colors.Muted, 16, 30, 230, 18)
	local alarmTime = Kit.label({ FontFace = Theme.Fonts.Black, TextSize = 30, TextColor3 = Theme.Colors.Sunset, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.fromOffset(236, 10), Size = UDim2.fromOffset(80, 36), Text = "" }, alarm)
	local alarmBack = Kit.make("Frame", { Position = UDim2.new(0, 16, 1, -16), Size = UDim2.new(1, -32, 0, 6), BackgroundColor3 = Theme.Colors.Slot, BorderSizePixel = 0 }, alarm)
	Kit.corner(alarmBack, 3)
	local alarmFill = Kit.make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Theme.Colors.Sunset, BorderSizePixel = 0 }, alarmBack)
	Kit.corner(alarmFill, 3)
	local red = Kit.make("Frame", { Name = "SirenTint", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Theme.Colors.Danger, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 0 }, gui)
	local alarmState: any = nil

	local function showAlarm(state: any)
		alarmState = state
		alarmTitle.Text = state.Name
		if state.State == "Counting" then
			alarmNote.Text = "Alarm armed. Cut the orange fuse box."
			alarmFill.BackgroundColor3 = Theme.Colors.Sunset
			alarm.Visible = true
		elseif state.State == "Ringing" and state.Until then
			alarmNote.Text = "Alarm triggered. The SSPD knows this address."
			alarmTime.Text = "!"
			alarmFill.BackgroundColor3 = Theme.Colors.Danger
			alarm.Visible = true
		elseif state.State == "Off" then
			alarmNote.Text = "Alarm is off."
			alarmTime.Text = "OK"
			alarmFill.Size = UDim2.fromScale(1, 1)
			alarmFill.BackgroundColor3 = Theme.Colors.Success
			alarm.Visible = true
			task.delay(3, function()
				if alarmState == state then
					alarm.Visible = false
				end
			end)
		else
			alarm.Visible = false
		end
	end

	-- Fuse box -------------------------------------------------------------------------
	local pulse = panel(gui, "FuseBox", Vector2.new(380, 168), Vector2.new(0.5, 0.5), UDim2.new(0.5, 0, 0.62, 0), Theme.Colors.Sunset)
	local pulseTitle = text(pulse, "", 16, Theme.Colors.Text, 18, 10, 344, 22, Enum.TextXAlignment.Center)
	local track = Kit.make("Frame", { Position = UDim2.fromOffset(24, 46), Size = UDim2.fromOffset(332, 34), BackgroundColor3 = Theme.Colors.Slot, BorderSizePixel = 0, ClipsDescendants = true }, pulse)
	Kit.corner(track, 8)
	local zone = Kit.make("Frame", { AnchorPoint = Vector2.new(0.5, 0), BackgroundColor3 = Theme.Colors.Success, BackgroundTransparency = 0.25, BorderSizePixel = 0 }, track)
	local needle = Kit.make("Frame", { AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.new(0, 5, 1, 0), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 3 }, track)
	local lamps: { Frame } = {}
	for index = 1, 3 do
		local lamp = Kit.make("Frame", { Position = UDim2.fromOffset(152 + (index - 1) * 28, 92), Size = UDim2.fromOffset(20, 20), BackgroundColor3 = Theme.Colors.Locked, BorderSizePixel = 0 }, pulse)
		Kit.corner(lamp, 10)
		lamps[index] = lamp
	end
	local idle = text(track, "", 15, Theme.Colors.Muted, 0, 0, 332, 34, Enum.TextXAlignment.Center)
	idle.ZIndex = 4
	local press = Kit.button({ Text = "Cut", Style = "primary", Size = UDim2.fromOffset(150, 38), TextSize = 16 }, pulse)
	press.Position = UDim2.fromOffset(36, 120)
	local walk = Kit.button({ Text = "Leave", Style = "dark", Size = UDim2.fromOffset(150, 38), TextSize = 16 }, pulse)
	walk.Position = UDim2.fromOffset(194, 120)
	local round_: any = nil
	local wasFree = false

	local function closePulse()
		if round_ then
			round_ = nil
			pulse.Visible = false
			player.PlayerGui:SetAttribute("CursorFree", wasFree)
		end
	end
	local function hit()
		if round_ then
			action:FireServer("press", workspace:GetServerTimeNow())
		end
	end
	press.Activated:Connect(hit)
	walk.Activated:Connect(function()
		action:FireServer("leave")
	end)
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if round_ and not processed and (input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.E or input.KeyCode == Enum.KeyCode.ButtonX) then
			hit()
		end
	end)
	local function showPulse(state: any)
		if state.Close then
			closePulse()
			return
		end
		if state.Zones then
			if not round_ then
				wasFree = player.PlayerGui:GetAttribute("CursorFree") == true
			end
			round_ = { Zones = state.Zones, Period = state.Period, Window = state.Window, From = state.From, Round = 1, Single = state.Words ~= nil }
			pulseTitle.Text = state.Name .. "  ·  " .. (state.Words or "cut when the pulse is green")
			press.Text = state.Button or "Cut"
			idle.Text = state.Idle or ""
			pulse.Visible = true
			player.PlayerGui:SetAttribute("CursorFree", true)
			if GuiService:IsTenFootInterface() or UserInputService.GamepadEnabled then
				GuiService.SelectedObject = press
			end
		elseif round_ then
			round_.Round = state.Round or round_.Round
			track.BackgroundColor3 = if state.Hit then Theme.Colors.Slot else Color3.fromRGB(80, 14, 30)
			task.delay(0.18, function()
				track.BackgroundColor3 = Theme.Colors.Slot
			end)
		end
		if round_ then
			for index, lamp in lamps do
				lamp.Visible = not round_.Single
				lamp.BackgroundColor3 = if index < round_.Round then Theme.Colors.Success else Theme.Colors.Locked
			end
			zone.Position = UDim2.fromScale(round_.Zones[round_.Round] or 0.5, 0)
			zone.Size = UDim2.fromScale(round_.Window / round_.Period, 1)
		end
	end

	-- Death ----------------------------------------------------------------------------
	local death = panel(gui, "DeathCard", Vector2.new(430, 214), Vector2.new(0.5, 0.5), UDim2.new(0.5, 0, 0.4, 0), Theme.Colors.Pocket)
	local deathTitle = Kit.title({ TextSize = 22, Position = UDim2.fromOffset(20, 12), Size = UDim2.new(1, -40, 0, 28), Text = "" }, death)
	local deathText = text(death, "", 15, Theme.Colors.Muted, 20, 44, 390, 62)
	deathText.TextYAlignment = Enum.TextYAlignment.Top
	local deathItems = Kit.make("Frame", { Position = UDim2.fromOffset(20, 108), Size = UDim2.new(1, -40, 0, 44), BackgroundTransparency = 1 }, death)
	Kit.list(deathItems, 6, true)
	local useTicket = Kit.button({ Text = "Use 1 ticket", Style = "primary", Size = UDim2.fromOffset(188, 40), TextSize = 15 }, death)
	useTicket.Position = UDim2.fromOffset(20, 162)
	local letGo = Kit.button({ Text = "Leave them", Style = "dark", Size = UDim2.fromOffset(188, 40), TextSize = 15 }, death)
	letGo.Position = UDim2.fromOffset(222, 162)
	local deathState: any = nil
	useTicket.Activated:Connect(function()
		action:FireServer("ticket", true)
	end)
	letGo.Activated:Connect(function()
		if deathState and deathState.Kind == "Choose" then
			action:FireServer("ticket", false)
		else
			death.Visible = false
		end
	end)
	local function showDeath(state: any)
		if state.Kind == "Answered" then
			if deathState and deathState.Kind == "Choose" then
				deathTitle.Text = if state.Saved then "Saved" else "Left behind"
				deathText.Text = if state.Saved then "One Recovery Ticket kept your Safe Patch together." else "The other cells of your Safe Patch are in the lost bag."
				useTicket.Visible = false
				letGo.Text = "Close"
				deathState = state
				task.delay(4, function()
					if deathState == state then
						death.Visible = false
					end
				end)
			end
			return
		end
		deathState = state
		local cash = if state.Cash > 0 then " " .. Format.Money(state.Cash) .. " loose Dirty Cash stayed on the ground." else ""
		if state.Kind == "Protected" then
			deathTitle.Text = "Protected"
			deathText.Text = "You kept your bag and your gear. " .. (if state.Left > 0 then state.Left .. " protected " .. (if state.Left == 1 then "death" else "deaths") .. " left." else "That was the last protected death.") .. cash
		elseif state.Kind == "Choose" then
			deathTitle.Text = "Keep your Safe Patch?"
			deathText.Text = "These items need a Recovery Ticket. You have " .. state.Tickets .. ". No answer leaves them in the lost bag." .. cash
		else
			deathTitle.Text = "You lost your bag"
			deathText.Text = state.Lost .. (if state.Lost == 1 then " item is" else " items are") .. " in the lost bag for five minutes." .. (if state.Ticket then " One Recovery Ticket kept your Safe Patch." else " Green cells of the Safe Patch were kept.") .. cash
		end
		for _, child in deathItems:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		for index, entry in state.Waiting or {} do
			local item = Registry.ById[entry.Id]
			if item then
				local holder = Kit.make("Frame", { Size = UDim2.fromOffset(44, 44), BackgroundColor3 = Theme.Colors.Slot, BorderSizePixel = 0, LayoutOrder = index }, deathItems)
				Kit.corner(holder, 8)
				Kit.icon({ Icon = Icons.Of(item), Position = UDim2.fromOffset(4, 4), Size = UDim2.fromOffset(36, 36) }, holder)
			end
		end
		useTicket.Visible = state.Kind == "Choose"
		letGo.Text = if state.Kind == "Choose" then "Leave them" else "Close"
		death.Visible = true
		if state.Kind ~= "Choose" then
			task.delay(9, function()
				if deathState == state then
					death.Visible = false
				end
			end)
		end
	end

	-- Contract ---------------------------------------------------------------------------
	local job = panel(gui, "JobCard", Vector2.new(270, 104), Vector2.new(1, 0), UDim2.new(1, -18, 0, 250), Theme.Colors.Cyan)
	local jobTitle = text(job, "", 15, Theme.Colors.Text, 14, 8, 242, 20)
	local jobStep = text(job, "", 13, Theme.Colors.Muted, 14, 28, 242, 18)
	local jobPay = text(job, "", 14, Theme.Colors.Money, 14, 46, 242, 20)
	local cancel = Kit.button({ Text = "Cancel job", Style = "ghost", Size = UDim2.fromOffset(120, 26), TextSize = 12 }, job)
	cancel.Position = UDim2.fromOffset(14, 70)
	cancel.Activated:Connect(function()
		action:FireServer("canceljob")
	end)
	local jobMarker = Parts.marker("JobMarker", Theme.Colors.Cyan)
	local jobState: any = nil
	local function showJob(state: any)
		job.Visible = state ~= nil
		jobState = state
		if not state then
			jobMarker.Set(nil)
		end
		if state then
			jobTitle.Text = state.Name
			local verb = if state.Way == "Ride" then (if state.Loaded then "Drive to " else "Customer at ") elseif state.Way == "Fix" then "Repair: " elseif state.Way == "Timing" then "Work at " elseif state.Loaded then "Deliver to " else "Pick up at "
			jobStep.Text = verb .. state.Title .. "  ·  " .. state.At .. " / " .. state.Total
			jobPay.Text = Format.Money(state.Pay) .. " for this stop" .. (if state.Damage > 0 then "  ·  " .. math.floor(state.Damage * 100 + 0.5) .. "% damaged" else "")
		end
	end

	-- Heist ------------------------------------------------------------------------------
	local heist = panel(gui, "HeistCard", Vector2.new(270, 112), Vector2.new(1, 0), UDim2.new(1, -18, 0, 250), Theme.Colors.Gold)
	local heistTitle = text(heist, "", 15, Theme.Colors.Text, 14, 8, 242, 20)
	local heistStep = text(heist, "", 13, Theme.Colors.Gold, 14, 28, 242, 18)
	local heistText = text(heist, "", 13, Theme.Colors.Muted, 14, 48, 242, 54)
	heistText.TextYAlignment = Enum.TextYAlignment.Top
	local heistMarker = Parts.marker("HeistMarker", Theme.Colors.Gold)
	local heistState: any = nil
	local function showHeist(state: any)
		heistState = state
		heist.Visible = state ~= nil
		if not state or not state.Target then
			heistMarker.Set(nil)
		end
		if state then
			heistTitle.Text = state.Name
			heistText.Text = state.Text .. (if state.Alerted then "  The SSPD knows." else "")
		end
	end

	-- Summary ----------------------------------------------------------------------------
	local visit = panel(gui, "VisitCard", Vector2.new(360, 232), Vector2.new(0.5, 0.5), UDim2.new(0.5, 0, 0.42, 0), Theme.Colors.Edge)
	Kit.title({ Text = "Your visit", TextSize = 22, Position = UDim2.fromOffset(20, 12), Size = UDim2.new(1, -40, 0, 28) }, visit)
	local visitText = text(visit, "", 15, Theme.Colors.Muted, 20, 46, 320, 132)
	visitText.TextYAlignment = Enum.TextYAlignment.Top
	visitText.LineHeight = 1.25
	local fine = Kit.button({ Text = "Close", Style = "dark", Size = UDim2.fromOffset(130, 36), TextSize = 15 }, visit)
	fine.Position = UDim2.fromOffset(20, 184)
	fine.Activated:Connect(function()
		visit.Visible = false
	end)
	local function showVisit(state: any)
		local lines = { string.format("%s  ·  %d min", if state.Mode == "Day" then "Day Shift" else "Night Shift", math.max(1, state.Seconds // 60)) }
		local function add(caption: string, value: number, money: boolean)
			if value > 0 then
				table.insert(lines, caption .. "  " .. (if money then Format.Money(value) else tostring(value)))
			end
		end
		add("Earned at work", state.Earned, true)
		add("Jobs finished", state.Jobs, false)
		add("Loot picked up, base value", state.Loot, true)
		add("Dirty Cash from sales", state.Sold, true)
		add("Alarms cut", state.Alarms, false)
		add("Heists finished", state.Heists, false)
		add("Times down", state.Downs, false)
		visitText.Text = table.concat(lines, "\n")
		visit.Visible = true
		task.delay(12, function()
			if City.State.visit == state then
				visit.Visible = false
			end
		end)
	end

	event.OnClientEvent:Connect(function(kind: string, state: any)
		City.State[kind] = state
		if kind == "alarm" then
			showAlarm(state)
		elseif kind == "pulse" then
			showPulse(state)
		elseif kind == "death" then
			showDeath(state)
		elseif kind == "job" then
			showJob(state)
		elseif kind == "heist" then
			showHeist(state)
		elseif kind == "visit" then
			showVisit(state)
		end
	end)

	RunService.Heartbeat:Connect(function()
		local now = workspace:GetServerTimeNow()
		if alarmState and alarm.Visible and alarmState.Until then
			local left = math.max(0, alarmState.Until - now)
			if alarmState.State == "Counting" then
				alarmTime.Text = string.format("%.1f", left)
				alarmFill.Size = UDim2.fromScale(math.clamp(left / 10, 0, 1), 1)
			elseif alarmState.State == "Ringing" then
				red.BackgroundTransparency = if player.PlayerGui:GetAttribute("Calm") then 0.94 else 0.94 + 0.05 * math.sin(now * 7)
				if left <= 0 then
					alarm.Visible = false
				end
			end
		end
		if red.BackgroundTransparency < 1 and (not alarmState or alarmState.State ~= "Ringing" or not alarm.Visible) then
			red.BackgroundTransparency = 1
		end
		if round_ then
			-- a job starts its pulse a little later: until then only the words show
			local waiting = now < round_.From
			idle.Visible, needle.Visible, zone.Visible = waiting, not waiting, not waiting
			needle.Position = UDim2.fromScale(((now - round_.From) % round_.Period) / round_.Period, 0)
		end
		if deathState and deathState.Kind == "Choose" and death.Visible then
			letGo.Text = "Leave them  ·  " .. math.max(0, math.ceil(deathState.Until - now))
		end
		if jobState then
			jobMarker.Set(jobState.Target, jobState.Title .. "\n" .. Parts.metres(jobState.Target) .. " m")
		end
		if heistState then
			if heistState.Target then
				heistMarker.Set(heistState.Target, heistState.Name .. "\n" .. Parts.metres(heistState.Target) .. " m")
			end
			local left = math.max(0, math.ceil(heistState.Until - now))
			heistStep.Text = string.format("Step %d of %d  ·  %d:%02d", heistState.Step, heistState.Total, left // 60, left % 60)
		end
	end)
	player:GetAttributeChangedSignal("Location"):Connect(function()
		alarm.Visible = false
		alarmState = nil
		closePulse()
	end)
end

return City
