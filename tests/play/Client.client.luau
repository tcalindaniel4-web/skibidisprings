--!nocheck
-- Play test, client side: does what a player does (looks, presses E, uses the shop) and answers what it sees.
local Actions = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Actions"))
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local player = Players.LocalPlayer
local gui = player:WaitForChild("PlayerGui")
local tool = RS:WaitForChild("PlayTool", 20)
if not tool then
	return
end
local UI = player:WaitForChild("PlayerScripts"):WaitForChild("Client"):WaitForChild("UI")

local target: Vector3? = nil
local function lookNow()
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	if target and head then
		local flat = (target - head.Position) * Vector3.new(1, 0, 1)
		local back = if flat.Magnitude > 0.1 then flat.Unit else Vector3.zAxis
		workspace.CurrentCamera.CFrame = CFrame.lookAt(head.Position - back * 4 + Vector3.new(0, 1.3, 0), target)
	end
end
-- Render steps stop while the computer's screen is locked, so the camera is also set before physics.
RunService:BindToRenderStep("PlayTestLook", Enum.RenderPriority.Last.Value + 5, lookNow)
RunService.PreSimulation:Connect(lookNow)

local received = {}
RS:WaitForChild("Remotes"):WaitForChild("PickedUp").OnClientEvent:Connect(function(id, count)
	table.insert(received, { id, count })
end)

local function active()
	local list = {}
	for _, prompt in CollectionService:GetTagged("AimPrompt") do
		if prompt.Enabled and prompt.MaxActivationDistance > 0 then
			table.insert(list, prompt)
		end
	end
	return list
end
local function hand(name)
	return player.Character and player.Character:FindFirstChild(name)
end

local commands = {}
function commands.hello()
	return "hi"
end
function commands.play()
	RS:WaitForChild("SeasonLobby"):FireServer("play")
end
function commands.look(at)
	target = at
end
function commands.prompt()
	local one = active()[1]
	return if one then one.ActionText .. " • " .. one.ObjectText else "none"
end
function commands.count()
	return #active()
end
-- Roblox draws no prompts while the screen is locked, so the server uses the chosen prompt itself.
function commands.active()
	return active()[1]
end
function commands.reach(_, point)
	local closest = 1e9
	local stop = os.clock() + 0.5
	while os.clock() < stop do
		for _, name in { "LeftHand", "RightHand" } do
			local part = hand(name)
			if part then
				closest = math.min(closest, (part.Position - point).Magnitude)
			end
		end
		RunService.PostSimulation:Wait()
	end
	return math.round(closest * 100) / 100
end
function commands.hold()
	local root = player.Character.HumanoidRootPart
	local weld = root:FindFirstChild("CargoWeld")
	if not weld then
		return "no weld"
	end
	local frame, size = root.CFrame * weld.C0, weld:GetAttribute("Size")
	local text = {}
	for name, side in { LeftHand = -1, RightHand = 1 } do
		local part = hand(name)
		table.insert(text, string.format("%s %.2f", name, (part.Position - (frame * CFrame.new(side * math.min(size.X / 2, 1.25), -size.Y * 0.2, 0.1)).Position).Magnitude))
	end
	return table.concat(text, ", ")
end
-- Where the hands are, seen from the body: used for hands up, helping and cuffs.
function commands.pose()
	local character = player.Character
	local root, head = character.HumanoidRootPart, character.Head
	local at = character:GetAttribute("BusyPoint")
	local seen = { Head = root.CFrame:PointToObjectSpace(head.Position).Y }
	for _, name in { "LeftHand", "RightHand" } do
		local part = hand(name)
		seen[name] = root.CFrame:PointToObjectSpace(part.Position).Y
		seen[name .. "Gap"] = if at then (part.Position - at).Magnitude else -1
	end
	return seen
end
function commands.closeWindows()
	return require(UI.Kit).closeWindow() or "none"
end
function commands.rig()
	local kinds = {}
	for _, item in player.Character:GetDescendants() do
		if item:IsA("Motor6D") or item:IsA("AnimationConstraint") then
			kinds[item.ClassName] = (kinds[item.ClassName] or 0) + 1
		end
	end
	return game:GetService("HttpService"):JSONEncode(kinds)
end
function commands.received()
	local last = table.remove(received)
	local row = gui.SkibidiHands.Received:FindFirstChild("Received")
	local label = row and row:FindFirstChildWhichIsA("TextLabel")
	return if last and label then label.Text else "nothing"
end
function commands.proxies()
	local count = 0
	for _, model in workspace:GetChildren() do
		if model:IsA("Model") and model.Name == "Berry Soda" then
			count += 1
		end
	end
	return count
end
function commands.windows()
	local count = 0
	local windows = gui:FindFirstChild("SkibidiWindows")
	for _, panel in if windows and windows.Enabled then windows:GetChildren() else {} do
		if panel:GetAttribute("Open") then
			count += 1
		end
	end
	return count
end
function commands.closeDrawer()
	RS.SearchDrawer:FireServer("close", "Drawer")
end
function commands.putdown()
	RS.Remotes.HandsAction:FireServer("putdown")
end
function commands.speed()
	return player.Character.Humanoid.WalkSpeed
end
function commands.canJump()
	return player.Character.Humanoid:GetStateEnabled(Enum.HumanoidStateType.Jumping)
end
function commands.slot(index)
	require(UI.InventoryState).Select(if index == 0 then 3 else index)
	RS.StreetRifle:FireServer("slot", index)
end
function commands.reload()
	RS.StreetRifle:FireServer("reload")
end
function commands.shop(action, id, cost, op)
	RS.Remotes.BlackMarketAction:FireServer(action, id, cost, op)
end
function commands.equip(id, slot)
	require(UI.InventoryState).Act("equip", slot, id)
end
function commands.window(name)
	local good, result = pcall(function()
		local module = require(UI[name])
		module.Toggle()
		task.wait(0.8)
		local open = commands.windows() > 0
		local words = {}
		for _, item in gui.SkibidiWindows:GetDescendants() do
			if (item:IsA("TextLabel") or item:IsA("TextButton")) and item.Text ~= "" and #words < 14 then
				local shown, at = true, item
				while at and at:IsA("GuiObject") do
					shown = shown and at.Visible
					at = at.Parent
				end
				if shown then
					table.insert(words, item.Text)
				end
			end
		end
		module.Toggle()
		task.wait(0.4)
		return { Open = open, Texts = table.concat(words, " | ") }
	end)
	return if good then result else { Open = false, Error = result }
end
function commands.words()
	local found = {}
	for _, item in gui:GetDescendants() do
		if (item:IsA("TextLabel") or item:IsA("TextButton")) and item.Text:find("[\196\197\200][\128-\191]") then
			table.insert(found, item.Text)
		end
	end
	return table.concat(found, " | ")
end

function commands.build(...)
	RS.Remotes.BuildAction:FireServer(...)
end
function commands.station(...)
	RS.Remotes.StationAction:FireServer(...)
end
local function wordsOf(root, most)
	local words = {}
	for _, item in root:GetDescendants() do
		if (item:IsA("TextLabel") or item:IsA("TextButton")) and item.Text ~= "" and #words < most then
			table.insert(words, item.Text)
		end
	end
	return table.concat(words, " | ")
end
-- Opens a station the way its prompt does and reads the window.
function commands.open(key)
	local good, result = pcall(function()
		local BuildMode = require(UI.BuildMode)
		local model = BuildMode.Find(key)
		local use = model:FindFirstChild("Use", true)
		Actions.Place(player.Character, use.CFrame * CFrame.new(0, 1, -3))
		task.wait(0.4)
		RS.PlayOpen:FireServer(key)
		task.wait(0.8)
		local windows = gui.SkibidiWindows
		local panel = windows.Station
		local seen = { Open = panel:GetAttribute("Open") == true, Texts = wordsOf(panel, 40) }
		require(UI.Station).Close()
		return seen
	end)
	return if good then result else { Open = false, Error = result }
end
function commands.buildmode(kit, x, y)
	local good, result = pcall(function()
		local BuildMode = require(UI.BuildMode)
		BuildMode.Toggle()
		for _ = 1, 4 do
			BuildMode.Step(0.016)
		end
		local out = { Open = gui:GetAttribute("BuildMode") == true }
		out.Height = workspace.CurrentCamera.CFrame.Position.Y - BuildMode.State().Plot.Position.Y
		out.Texts = wordsOf(gui.SkibidiBuild, 40)
		out.Fits, out.Reason = BuildMode.Try(kit, x, y)
		out.Outside = BuildMode.Try(kit, 1, 29)
		BuildMode.Leave()
		out.Closed = gui:GetAttribute("BuildMode") == false and workspace:FindFirstChild("BuildGrid") == nil
		out.Subject = workspace.CurrentCamera.CameraSubject == player.Character.Humanoid
		return out
	end)
	return if good then result else { Open = false, Error = result }
end

local drawer = nil
RS:WaitForChild("SearchDrawer").OnClientEvent:Connect(function(kind, box, values)
	drawer = if kind == "show" then { Box = box, Items = values } else drawer
end)
function commands.lastDrawer()
	return drawer
end
function commands.takeDrawer(box, index, id)
	RS.SearchDrawer:FireServer("take", box, index, nil, id)
end
local city = {}
RS.Remotes.CityState.OnClientEvent:Connect(function(kind, state)
	city[kind] = state
end)
-- Which card of the city is on the screen, with its texts.
function commands.card(name)
	for _, item in gui:GetDescendants() do
		if item.Name == name and item:IsA("Frame") then
			return { Open = item.Visible, Texts = wordsOf(item, 20) }
		end
	end
	return { Open = false, Texts = "missing" }
end
function commands.city(kind)
	return city[kind]
end
-- Plays the fuse box the way a careful player does: waits for the green zone, then presses.
function commands.fuse()
	local state = city.pulse
	local zones, period, from = state.Zones, state.Period, state.From
	for round = 1, #zones do
		local goal = zones[round] * period
		local stop = os.clock() + 6
		while os.clock() < stop do
			local at = (workspace:GetServerTimeNow() - from) % period
			if math.abs(at - goal) < 0.05 then
				break
			end
			RunService.Heartbeat:Wait()
		end
		RS.Remotes.CityAction:FireServer("press", workspace:GetServerTimeNow())
		task.wait(0.35)
	end
	return city.pulse and city.pulse.Why or tostring(city.pulse and city.pulse.Round)
end
function commands.act(...)
	RS.Remotes.CityAction:FireServer(...)
	task.wait(0.1) -- the server drops a second call within 0.05 seconds
end
function commands.desk(action, a, b)
	RS.Remotes.DeskAction:FireServer(action, a, b)
	task.wait(0.4)
	local Desk = require(UI.Desk)
	local panel = gui.SkibidiWindows:FindFirstChild("Desk")
	return { State = Desk.State, Open = panel ~= nil and panel:GetAttribute("Open") == true, Texts = panel and wordsOf(panel, 60) }
end
function commands.closeDesk()
	require(UI.Desk).Close()
end
function commands.worldmap()
	local good, result = pcall(function()
		local panel = gui.SkibidiWindows["World Map"]
		local seen = { Open = panel:GetAttribute("Open") == true, Texts = wordsOf(panel, 60) }
		return seen
	end)
	return if good then result else { Open = false, Error = result }
end
-- The list of saved plans in Build Mode, through the same remote the buttons use.
function commands.layouts(action, ...)
	local args = table.pack(...)
	local good, result = pcall(function()
		local BuildMode, Panel = require(UI.BuildMode), require(UI.LayoutPanel)
		if action == "open" then
			if gui:GetAttribute("BuildMode") ~= true then
				BuildMode.Toggle()
			end
			BuildMode.ShowLayouts(true)
		elseif action == "close" then
			BuildMode.Leave()
		else
			RS.Remotes.LayoutAction:FireServer(action, table.unpack(args, 1, args.n))
		end
		task.wait(0.5)
		local ghosts = workspace:FindFirstChild("LayoutGhosts")
		return { Open = Panel.IsOpen(), State = Panel.State, Texts = wordsOf(gui.SkibidiBuild.Layouts, 60), Ghosts = if ghosts then #ghosts:GetChildren() else 0 }
	end)
	return if good then result else { Open = false, Error = result, State = {} }
end
function commands.rebirth(action, ...)
	local args = table.pack(...)
	local good, result = pcall(function()
		local Page = require(UI.RebirthPage)
		local panel = gui.SkibidiWindows.Rebirth
		if action == "send" then
			RS.Remotes.RebirthAction:FireServer(table.unpack(args, 1, args.n))
		elseif (action == "open") ~= (panel:GetAttribute("Open") == true) then
			Page.Toggle()
		end
		task.wait(0.5)
		return { Open = panel:GetAttribute("Open") == true, State = Page.State, Texts = wordsOf(panel, 80) }
	end)
	return if good then result else { Open = false, Error = result, State = {} }
end
-- The Battle Pass inside the lobby dialog.
function commands.season(action, ...)
	local args = table.pack(...)
	local good, result = pcall(function()
		local Page = require(UI.SeasonPage)
		if action == "open" or action == "close" then
			gui:SetAttribute("LobbyPage", "BATTLE PASS")
			gui:SetAttribute("SeasonOpen", action == "open")
		else
			RS.Remotes.SeasonAction:FireServer(action, table.unpack(args, 1, args.n))
		end
		task.wait(0.5)
		local list = gui.SeasonMenu:FindFirstChild("Levels", true)
		return { State = Page.State, Rows = if list then #list:GetChildren() else 0, Texts = if list then wordsOf(list.Parent, 24) else "" }
	end)
	return if good then result else { Error = result, State = {} }
end
function commands.crew(tab)
	local good, result = pcall(function()
		local Crew = require(UI.Crew)
		local panel = gui.SkibidiWindows["Squad & Clan"]
		if tab ~= "close" then
			Crew.Open(tab)
		elseif panel:GetAttribute("Open") then
			Crew.Toggle()
		end
		task.wait(0.5)
		return { Open = panel:GetAttribute("Open") == true, Tab = Crew.Tab, State = Crew.State, Texts = wordsOf(panel, 70) }
	end)
	return if good then result else { Open = false, Error = result, State = { Clan = {}, Squad = {} } }
end
function commands.squad(...)
	RS.Remotes.CrewAction:FireServer("squad", ...)
	task.wait(0.3)
end
function commands.patrol(...)
	RS.Remotes.PatrolAction:FireServer(...)
	task.wait(0.3)
end
function commands.terminal()
	local good, result = pcall(function()
		local panel = gui.SkibidiWindows.Terminal
		return { Open = panel:GetAttribute("Open") == true, State = require(UI.Terminal).State, Texts = wordsOf(panel, 40) }
	end)
	return if good then result else { Open = false, Error = result, State = {} }
end
function commands.heist(...)
	RS.Remotes.HeistAction:FireServer(...)
	task.wait(0.25)
end
function commands.travel(...)
	RS.Remotes.Travel:FireServer(...)
end
-- One press of a job pulse: in the green zone, or half a turn beside it.
function commands.pull(good)
	local state = city.pulse
	local goal = ((state.Zones[1] + (if good then 0 else 0.5)) % 1) * state.Period
	local stop = os.clock() + 14
	while os.clock() < stop do
		local now = workspace:GetServerTimeNow()
		if now >= state.From and math.abs((now - state.From) % state.Period - goal) < 0.05 then
			RS.Remotes.CityAction:FireServer("press", now)
			return true
		end
		task.wait()
	end
	return false
end
function commands.fire(remote, ...)
	RS.Remotes[remote]:FireServer(...)
	task.wait(0.25)
end
-- A page of the lobby dialog as the side menu opens it; no name closes the dialog.
function commands.page(name, part)
	local good, result = pcall(function()
		gui:SetAttribute("SeasonOpen", false)
		if not name then
			task.wait(0.2)
			return { Open = false }
		end
		if part and name == "MISSIONS" then
			require(UI.MissionsPage).Tab = part
		elseif part then
			require(UI.PresetsPage).Slot = part
		end
		gui:SetAttribute("LobbyPage", name)
		gui:SetAttribute("SeasonOpen", true)
		task.wait(0.5)
		local dialog
		for _, item in gui.SeasonMenu:GetDescendants() do
			if item:IsA("TextLabel") and item.Text == name and item.Parent.Visible and item.TextSize == 27 then
				dialog = item.Parent
			end
		end
		local grid = dialog and dialog:FindFirstChild("Items", true)
		return { Open = dialog ~= nil, Texts = if dialog then wordsOf(dialog, 90) else "", Cells = grid and #grid:GetChildren() }
	end)
	return if good then result else { Open = false, Error = result, Texts = tostring(result) }
end
function commands.setting(key, value)
	require(UI.SettingsPage).Set(key, value)
	task.wait(0.1)
	return gui:GetAttributes()
end

tool.OnClientInvoke = function(name, ...)
	return commands[name](...)
end
