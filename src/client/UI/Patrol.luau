--!strict
-- Patrol: the cards of the SSPD and of people who meet it. An officer sees the shift and the alarms (Y respond,
-- U ignore); everybody sees being down, hands up (H) and the bar while somebody helps or arrests.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Kit)
local Parts = require(script.Parent.Parts)
local Theme = require(script.Parent.Theme)

local Patrol = {}
Patrol.State = { Incidents = {} } :: any

local SIDE = 280
local SURRENDER_SEEN = 60 -- the hint shows when an officer is this close

local player = Players.LocalPlayer

function Patrol.Mount(gui: Instance)
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local event = remotes:WaitForChild("PatrolState") :: RemoteEvent
	local action = remotes:WaitForChild("PatrolAction") :: RemoteEvent
	local state = Patrol.State

	-- The shift --------------------------------------------------------------------
	local duty = Parts.panel(gui, "DutyCard", Vector2.new(SIDE, 104), Vector2.new(1, 0), UDim2.new(1, -18, 0, 250), Theme.Colors.Police)
	local rank = Parts.at(duty, "", 16, Theme.Colors.Text, 14, 8, 252, 22)
	local career = Parts.at(duty, "", 13, Theme.Colors.Muted, 14, 30, 252, 18)
	local shift = Parts.at(duty, "", 13, Theme.Colors.Muted, 14, 48, 252, 18)
	local quit = Kit.button({ Text = "End shift", Style = "ghost", Size = UDim2.fromOffset(120, 26), TextSize = 12 }, duty)
	quit.Position = UDim2.fromOffset(14, 71)
	quit.Activated:Connect(function()
		action:FireServer("quit")
	end)

	-- The alarm ----------------------------------------------------------------------
	local card = Parts.panel(gui, "IncidentCard", Vector2.new(SIDE, 132), Vector2.new(1, 0), UDim2.new(1, -18, 0, 362), Theme.Colors.Sunset)
	local title = Parts.at(card, "", 16, Theme.Colors.Text, 14, 8, 252, 22)
	local stars = Parts.at(card, "", 16, Theme.Colors.Gold, 14, 30, 110, 20)
	local where = Parts.at(card, "", 13, Theme.Colors.Muted, 14, 52, 252, 18)
	local keys = Parts.context("PatrolContext", false)
	local yes = Kit.button({ Text = "Respond", Style = "primary", Size = UDim2.fromOffset(122, 36), TextSize = 14 }, card)
	yes.Position = UDim2.fromOffset(14, 84)
	local no = Kit.button({ Text = "Ignore", Style = "dark", Size = UDim2.fromOffset(122, 36), TextSize = 14 }, card)
	no.Position = UDim2.fromOffset(144, 84)
	local respond, ignore = Parts.key(keys, "Respond", Enum.KeyCode.Y, Enum.KeyCode.DPadUp), Parts.key(keys, "Ignore", Enum.KeyCode.U, Enum.KeyCode.DPadDown)
	Kit.keyChip(yes, respond).Position = UDim2.fromOffset(6, 5)
	Kit.keyChip(no, ignore).Position = UDim2.fromOffset(6, 5)
	local marker = Parts.marker("IncidentMarker", Theme.Colors.Sunset)

	-- One card at a time: what this officer answered, otherwise the newest unanswered alarm.
	local function current(): any
		local best: any = nil
		for _, incident in state.Incidents do
			if not incident.Ignored and (not best or (incident.Mine and not best.Mine) or (incident.Mine == best.Mine and incident.At > best.At)) then
				best = incident
			end
		end
		return best
	end
	local function show()
		local incident = if state.duty then current() else nil
		card.Visible = incident ~= nil
		keys.Enabled = incident ~= nil and not incident.Mine
		yes.Visible = incident ~= nil and not incident.Mine
		no.Visible = yes.Visible
		card.Size = UDim2.fromOffset(SIDE, if yes.Visible then 132 else 82)
		if incident then
			title.Text = incident.Name
			stars.Text = string.rep("★", incident.Stars) .. string.rep("☆", 5 - incident.Stars)
			marker.Set(if incident.Mine then incident.Where else nil)
		else
			marker.Set(nil)
		end
	end
	local function answer(go: boolean)
		local incident = current()
		if incident and not incident.Mine and state.duty then
			if go then
				action:FireServer("respond", incident.Id)
			else
				incident.Ignored = true
				action:FireServer("ignore", incident.Id)
				show()
			end
		end
	end
	yes.Activated:Connect(function()
		answer(true)
	end)
	no.Activated:Connect(function()
		answer(false)
	end)
	respond.Pressed:Connect(function()
		if not UserInputService:GetFocusedTextBox() then
			answer(true)
		end
	end)
	ignore.Pressed:Connect(function()
		if not UserInputService:GetFocusedTextBox() then
			answer(false)
		end
	end)

	-- Down, hands up, and somebody's hands at work --------------------------------------
	local down = Parts.panel(gui, "DownCard", Vector2.new(400, 92), Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -170), Theme.Colors.Danger)
	local downTitle = Kit.title({ Text = "", TextSize = 22, Position = UDim2.fromOffset(20, 8), Size = UDim2.fromOffset(280, 30) }, down)
	local downTime = Parts.at(down, "", 22, Theme.Colors.Text, 300, 8, 80, 30, Enum.TextXAlignment.Right)
	local downText = Parts.at(down, "", 14, Theme.Colors.Muted, 20, 40, 360, 20)
	local downFill = Parts.bar(down, UDim2.fromOffset(20, 72), UDim2.fromOffset(360, 6), Theme.Colors.Danger)
	local hands = Parts.panel(gui, "HandsCard", Vector2.new(320, 56), Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -272), Theme.Colors.Cyan)
	local handsText = Parts.at(hands, "", 15, Theme.Colors.Text, 16, 8, 288, 22, Enum.TextXAlignment.Center)
	local handsFill = Parts.bar(hands, UDim2.fromOffset(16, 38), UDim2.fromOffset(288, 6), Theme.Colors.Cyan)

	local hintKeys = Parts.context("SurrenderContext", false)
	local surrender = Parts.key(hintKeys, "Surrender", Enum.KeyCode.H)
	local hint = Kit.button({ Text = "Surrender", Style = "dark", Size = UDim2.fromOffset(170, 38), TextSize = 15 }, gui)
	hint.Name = "SurrenderHint"
	hint.AnchorPoint = Vector2.new(0.5, 1)
	hint.Position = UDim2.new(0.5, 0, 1, -170)
	hint.Visible = false
	Kit.keyChip(hint, surrender).Position = UDim2.fromOffset(8, 6)
	local function giveUp()
		if hint.Visible and not UserInputService:GetFocusedTextBox() then
			action:FireServer("surrender")
		end
	end
	hint.Activated:Connect(giveUp)
	surrender.Pressed:Connect(giveUp)

	local function officerNear(): boolean
		local own = player.Character and player.Character:GetPivot().Position
		if not own or player:GetAttribute("Location") ~= "City" or player:GetAttribute("Role") == "Police" or (player:GetAttribute("Wanted") or 0) < 1 or state.down then
			return false
		end
		for _, other in Players:GetPlayers() do
			if other:GetAttribute("Role") == "Police" and other.Character and (other.Character:GetPivot().Position - own).Magnitude < SURRENDER_SEEN then
				return true
			end
		end
		return false
	end

	event.OnClientEvent:Connect(function(kind: string, value: any)
		if kind == "incident" then
			local old = state.Incidents[value.Id]
			value.At = if old then old.At else os.clock()
			value.Ignored = old ~= nil and old.Ignored == true and not value.Mine
			value.Mine = value.Mine == true
			state.Incidents[value.Id] = value
			show()
			return
		elseif kind == "close" then
			state.Incidents[value.Id] = nil
			show()
			return
		end
		state[kind] = value
		if kind == "duty" then
			duty.Visible = value ~= nil
			if value then
				rank.Text = "SSPD  ·  " .. value.Rank
				career.Text = if value.Next then value.XP .. " / " .. value.Next .. " XP" else value.XP .. " XP  ·  highest rank"
				shift.Text = "Arrests " .. value.Arrests .. "  ·  +" .. value.Earned .. " XP  ·  Officers " .. value.Officers .. " / " .. value.Slots
			else
				table.clear(state.Incidents)
			end
			show()
		elseif kind == "down" then
			down.Visible = value ~= nil
			if value then
				value.From = workspace:GetServerTimeNow()
				downTitle.Text = if value.Kind == "Downed" then "You are down" else "Hands up"
				downText.Text = if value.Kind == "Downed" then "A squad mate can help you. An officer can arrest you." else "Nobody can hurt you while your hands are up."
			end
		elseif kind == "hands" then
			hands.Visible = value ~= nil
			if value then
				local words: { [string]: string } = { Revive = "Helping ", Cuff = "Arresting ", Revived = "Help from ", Cuffd = "Arrest by " }
				handsText.Text = (words[value.Kind] or "") .. value.Name
			end
		end
	end)

	local waited = 0
	RunService.Heartbeat:Connect(function(step: number)
		local now = workspace:GetServerTimeNow()
		if state.down then
			local left = math.max(0, state.down.Until - now)
			downTime.Text = math.ceil(left) .. " s"
			downFill.Size = UDim2.fromScale(math.clamp(left / math.max(1, state.down.Until - state.down.From), 0, 1), 1)
		end
		if state.hands then
			handsFill.Size = UDim2.fromScale(math.clamp((now - state.hands.From) / (state.hands.Until - state.hands.From), 0, 1), 1)
		end
		waited += step
		if waited < 0.25 then
			return
		end
		waited = 0
		hint.Visible = officerNear()
		hintKeys.Enabled = hint.Visible
		local incident = if card.Visible then current() else nil
		if incident then
			where.Text = Parts.metres(incident.Where) .. " m  ·  " .. incident.Officers .. (if incident.Officers == 1 then " officer" else " officers") .. " on the way"
			if incident.Mine then
				marker.Text.Text = incident.Name .. "\n" .. Parts.metres(incident.Where) .. " m"
			end
		end
	end)
	action:FireServer("sync")
end

return Patrol
