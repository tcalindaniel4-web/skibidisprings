--!strict
-- Crew: the window for the squad of this evening and the clan. The squad list also lives on the HUD, with the names of
-- mates over their heads and pings (T). The server owns every squad and clan; this only shows and asks.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared.Format)
local Rules = require(Shared.Rules)
local Kit = require(script.Parent.Kit)
local Parts = require(script.Parent.Parts)
local Theme = require(script.Parent.Theme)

local Crew = {}
Crew.State = { Squad = { Members = {}, Invites = {} }, Clan = { Invites = {} } } :: any
Crew.Tab = "Squad"

local PING_LIFE = 8
local LOGOS = { Flamingo = "🦩", Shark = "🦈", Crown = "👑", Palm = "🌴", Goose = "🪿", ["Skull Donut"] = "🍩", Lightning = "⚡", Capybara = "🦫", Cactus = "🌵", Dice = "🎲", Moon = "🌙", Rocket = "🚀" }
local LOGO_ORDER = { "Flamingo", "Shark", "Crown", "Palm", "Goose", "Skull Donut", "Lightning", "Capybara", "Cactus", "Dice", "Moon", "Rocket" }
local COLORS = { "FF3D7F", "22D3EE", "A855F7", "F6C445", "34D399", "F97316", "3B82F6", "EF4444" }
local RANKS: { [string]: number } = {}
for index, name in Rules.Clan.Ranks do
	RANKS[name] = index
end

local player = Players.LocalPlayer
local window: Kit.Window
local action: RemoteEvent
local tabs: { [string]: TextButton } = {}
local page: Frame
local draft = { Name = "", Tag = "", Logo = "Flamingo", Color = "FF3D7F" }
local leaving = 0

local function squad(...: any)
	action:FireServer("squad", ...)
end
local function clan(...: any)
	action:FireServer("clan", ...)
end

local function mine(): any
	for _, member in Crew.State.Squad.Members do
		if member.UserId == player.UserId then
			return member
		end
	end
	return nil
end

-- How many people would travel if this player pressed travel now.
function Crew.Party(): number
	local me = mine()
	if not me or not me.Leader then
		return 1
	end
	local count = 0
	for _, member in Crew.State.Squad.Members do
		if member.Leader or member.Ready then
			count += 1
		end
	end
	return count
end

local function isMate(user: number): boolean
	for _, member in Crew.State.Squad.Members do
		if member.UserId == user and user ~= player.UserId then
			return true
		end
	end
	return false
end

local function heading(parent: Instance, words: string, order: number)
	Parts.text(parent, words, 15, Theme.Colors.Muted, order, 24)
end

-- Squad ------------------------------------------------------------------------------------

local function squadPage()
	local state = Crew.State.Squad
	local me = mine()
	local left, right = Parts.column(page, 0, 0.5, "Members"), Parts.column(page, 0.5, 0.5, "Players")
	for index, invite in state.Invites do
		local card = Parts.card(left, 48, index)
		Parts.at(card, invite.Name .. " invites you", 15, Theme.Colors.Text, 12, 0, 180, 48)
		Parts.button(card, "Join", true, true, UDim2.fromOffset(84, 34), UDim2.new(1, -186, 0, 7), function()
			squad("answer", invite.From, true)
		end)
		Parts.button(card, "Decline", false, true, UDim2.fromOffset(90, 34), UDim2.new(1, -96, 0, 7), function()
			squad("answer", invite.From, false)
		end)
	end
	heading(left, "Your squad  ·  " .. math.max(1, #state.Members) .. " / " .. Rules.Squad.Max, 20)
	if #state.Members == 0 then
		Parts.text(left, "Invite somebody from the list. Squad mates cannot hurt each other and can help each other up.", 14, Theme.Colors.Dim, 21, 40)
	end
	for index, member in state.Members do
		local card = Parts.card(left, 46, 21 + index)
		Parts.at(card, (if member.Leader then "👑  " else "") .. member.Name, 16, Theme.Colors.Text, 12, 0, 200, 46)
		Parts.at(card, if member.Leader then "Leader" elseif member.Ready then "Ready" else "Not ready", 13, if member.Ready or member.Leader then Theme.Colors.Success else Theme.Colors.Dim, 212, 0, 90, 46)
		if me and me.Leader and not member.Leader then
			Parts.button(card, "Remove", false, true, UDim2.fromOffset(84, 32), UDim2.new(1, -90, 0, 7), function()
				squad("kick", member.UserId)
			end)
		end
	end
	if me then
		local row = Kit.make("Frame", { Size = UDim2.new(1, 0, 0, 44), BackgroundTransparency = 1, LayoutOrder = 40 }, left)
		if me.Leader then
			Parts.at(row, "Everybody who is ready travels to the city with you.", 13, Theme.Colors.Dim, 2, 0, 220, 42)
		else
			Parts.button(row, if me.Ready then "Not ready" else "Ready to go", not me.Ready, true, UDim2.fromOffset(150, 40), nil, function()
				squad("ready", not me.Ready)
			end)
		end
		Parts.button(row, "Leave squad", false, true, UDim2.fromOffset(130, 40), UDim2.new(1, -132, 0, 0), function()
			squad("leave")
		end)
	end

	heading(right, "Players on this server", 0)
	local rank = Crew.State.Clan.Rank or 0
	local anybody = false
	for index, other in Players:GetPlayers() do
		if other ~= player then
			anybody = true
			local card = Parts.card(right, 46, index)
			local tag = other:GetAttribute("ClanTag")
			Parts.at(card, (if tag then "[" .. tag .. "]  " else "") .. other.DisplayName, 16, Theme.Colors.Text, 12, 0, 190, 46)
			Parts.button(card, "Squad", true, not isMate(other.UserId) and #state.Members < Rules.Squad.Max and (me == nil or me.Leader), UDim2.fromOffset(80, 32), UDim2.new(1, -86, 0, 7), function()
				squad("invite", other.UserId)
			end)
			if rank >= RANKS.Officer and tag == nil then
				Parts.button(card, "Clan", false, true, UDim2.fromOffset(70, 32), UDim2.new(1, -162, 0, 7), function()
					clan("invite", other.UserId)
				end)
			end
		end
	end
	if not anybody then
		Parts.text(right, "Nobody else is here right now.", 14, Theme.Colors.Dim, 1)
	end
end

-- Clan ---------------------------------------------------------------------------------------

local function badge(parent: Instance, logo: string, color: string, size: number, position: UDim2): Frame
	local frame = Kit.make("Frame", { Position = position, Size = UDim2.fromOffset(size, size), BackgroundColor3 = Color3.fromHex(color), BorderSizePixel = 0 }, parent)
	Kit.corner(frame, size // 4)
	Kit.label({ Text = LOGOS[logo] or "?", TextSize = size * 0.55, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1) }, frame)
	return frame
end

local function field(parent: Instance, name: "Name" | "Tag", hint: string, x: number, width: number, most: number)
	local box = Kit.make("TextBox", {
		Name = name, Text = draft[name], PlaceholderText = hint, ClearTextOnFocus = false, Position = UDim2.fromOffset(x, 0), Size = UDim2.fromOffset(width, 44),
		BackgroundColor3 = Theme.Colors.Slot, BorderSizePixel = 0, FontFace = Theme.Fonts.Bold, TextSize = 17, TextColor3 = Theme.Colors.Text, PlaceholderColor3 = Theme.Colors.Dim, TextXAlignment = Enum.TextXAlignment.Left,
	}, parent)
	Kit.corner(box, 9)
	Kit.stroke(box, Theme.Colors.Edge, 1, 0.6)
	Kit.make("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 8) }, box)
	box:GetPropertyChangedSignal("Text"):Connect(function()
		if #box.Text > most then
			box.Text = string.sub(box.Text, 1, most)
		end
		draft[name] = box.Text
	end)
end

local function noClan(state: any)
	local left, right = Parts.column(page, 0, 0.62, "Found"), Parts.column(page, 0.62, 0.38, "Invitations")
	heading(left, "Found a clan", 0)
	local form = Kit.make("Frame", { Size = UDim2.new(1, 0, 0, 44), BackgroundTransparency = 1, LayoutOrder = 1 }, left)
	field(form, "Name", "Clan name", 0, 330, 20)
	field(form, "Tag", "Tag", 340, 110, 4)
	local logos = Kit.make("Frame", { Size = UDim2.new(1, 0, 0, 104), BackgroundTransparency = 1, LayoutOrder = 2 }, left)
	Kit.make("UIGridLayout", { CellSize = UDim2.fromOffset(46, 46), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder, FillDirectionMaxCells = 9 }, logos)
	for index, logo in LOGO_ORDER do
		local pick = Kit.make("TextButton", { Name = logo, Text = LOGOS[logo], TextSize = 24, LayoutOrder = index, BackgroundColor3 = if draft.Logo == logo then Color3.fromHex(draft.Color) else Theme.Colors.PanelLight, AutoButtonColor = false, BorderSizePixel = 0 }, logos)
		Kit.corner(pick, 10)
		pick.Activated:Connect(function()
			draft.Logo = logo
			Crew.Render()
		end)
	end
	local colors = Kit.make("Frame", { Size = UDim2.new(1, 0, 0, 36), BackgroundTransparency = 1, LayoutOrder = 3 }, left)
	Kit.list(colors, 8, true)
	for index, color in COLORS do
		local pick = Kit.make("TextButton", { Name = color, Text = if draft.Color == color then "✓" else "", TextSize = 18, FontFace = Theme.Fonts.BlackUpright, TextColor3 = Theme.Colors.Text, LayoutOrder = index, Size = UDim2.fromOffset(46, 32), BackgroundColor3 = Color3.fromHex(color), AutoButtonColor = false, BorderSizePixel = 0 }, colors)
		Kit.corner(pick, 8)
		pick.Activated:Connect(function()
			draft.Color = color
			Crew.Render()
		end)
	end
	local level, money = (player:GetAttribute("SettlementLevel") :: number?) or 0, (player:GetAttribute("Money") :: number?) or 0
	Parts.text(left, "Costs " .. Format.Money(Rules.Clan.Cost) .. " and needs Settlement level " .. Rules.Clan.Level .. ". Money you give to the clan stays in the clan.", 14, Theme.Colors.Muted, 4, 40)
	local why = if not state.Open then "Opens in a later update" elseif level < Rules.Clan.Level then "Needs Settlement " .. Rules.Clan.Level elseif money < Rules.Clan.Cost then "Not enough money" else nil
	Parts.button(left, why or "Found the clan", true, why == nil, UDim2.fromOffset(240, 46), nil, function()
		clan("found", draft.Name, draft.Tag, draft.Logo, draft.Color)
	end).LayoutOrder = 5

	heading(right, "Invitations", 0)
	for index, invite in state.Invites or {} do
		local card = Parts.card(right, 58, index)
		badge(card, invite.Logo, invite.Color, 40, UDim2.fromOffset(9, 9))
		Parts.at(card, "[" .. invite.Tag .. "]  " .. invite.Name, 15, Theme.Colors.Text, 58, 0, 140, 58)
		Parts.button(card, "Join", true, true, UDim2.fromOffset(70, 34), UDim2.new(1, -78, 0, 12), function()
			clan("accept", invite.Id)
		end)
	end
	if #(state.Invites or {}) == 0 then
		Parts.text(right, "No open invitations.", 14, Theme.Colors.Dim, 1)
	end
end

local function memberRow(parent: Instance, key: string, member: any, order: number, rank: number, state: any)
	local own = RANKS[member.Rank]
	local card = Parts.card(parent, 50, order)
	Parts.at(card, member.Name, 15, Theme.Colors.Text, 12, 5, 150, 20)
	Parts.at(card, member.Rank .. "  ·  " .. member.XP .. " XP", 12, Theme.Colors.Muted, 12, 26, 150, 18)
	if key == state.Me or own >= rank then
		return
	end
	local user = tonumber(key)
	if rank >= RANKS["Co-Leader"] then
		Parts.button(card, "▲", false, own + 1 < rank, UDim2.fromOffset(36, 32), UDim2.new(1, -210, 0, 9), function()
			clan("rank", user, Rules.Clan.Ranks[own + 1])
		end)
		Parts.button(card, "▼", false, own > 1, UDim2.fromOffset(36, 32), UDim2.new(1, -170, 0, 9), function()
			clan("rank", user, Rules.Clan.Ranks[own - 1])
		end)
	end
	if rank == RANKS.Founder then
		Parts.button(card, "Lead", false, true, UDim2.fromOffset(54, 32), UDim2.new(1, -130, 0, 9), function()
			clan("transfer", user)
		end)
	end
	if rank >= RANKS.Officer then
		Parts.button(card, "Remove", false, true, UDim2.fromOffset(70, 32), UDim2.new(1, -74, 0, 9), function()
			clan("kick", user)
		end)
	end
end

local function clanPage()
	local state = Crew.State.Clan
	local record = state.Clan
	if not record then
		noClan(state)
		return
	end
	badge(page, record.Logo, record.Color, 56, UDim2.fromOffset(2, 0))
	Parts.at(page, "[" .. record.Tag .. "]  " .. record.Name, 22, Theme.Colors.Text, 70, 0, 420, 30)
	local nextXP = Rules.Clan.XP[record.Level + 1]
	Parts.at(page, "Level " .. record.Level .. "  ·  " .. record.XP .. (if nextXP then " / " .. nextXP else "") .. " XP  ·  Treasury " .. Format.Money(record.Treasury), 14, Theme.Colors.Muted, 70, 30, 500, 22)
	local leave = Parts.button(page, if os.clock() - leaving < 4 then "Sure?" else "Leave clan", false, true, UDim2.fromOffset(120, 38), UDim2.new(1, -126, 0, 8), function()
		if os.clock() - leaving < 4 then
			leaving = 0
			clan("leave")
		else
			leaving = os.clock()
			Crew.Render()
		end
	end)
	leave.Name = "LeaveClan"

	local left, right = Parts.column(page, 0, 0.5, "Members", 68), Parts.column(page, 0.5, 0.5, "Work", 68)
	local list = {}
	for key, member in record.Members do
		table.insert(list, { Key = key, Member = member })
	end
	table.sort(list, function(a, b)
		local one, two = RANKS[a.Member.Rank], RANKS[b.Member.Rank]
		return if one == two then a.Member.XP > b.Member.XP else one > two
	end)
	heading(left, "Members  ·  " .. #list .. " / " .. state.Cap, 0)
	for index, entry in list do
		memberRow(left, entry.Key, entry.Member, index, state.Rank, state)
	end

	heading(right, "This week", 0)
	for index, mission in Rules.Clan.Missions do
		local done = record.Missions[mission.Id] or 0
		local card = Parts.card(right, 58, index)
		Parts.at(card, mission.Name .. "  ·  +" .. mission.XP .. " XP", 15, Theme.Colors.Text, 12, 5, 330, 20)
		Parts.at(card, mission.Text .. "  " .. (if mission.Id == "sold" then Format.Money(done) else tostring(math.floor(done))), 12, Theme.Colors.Muted, 12, 25, 340, 18)
		Parts.bar(card, UDim2.fromOffset(12, 46), UDim2.new(1, -24, 0, 5), Theme.Colors.Success).Size = UDim2.fromScale(math.clamp(done / mission.Count, 0, 1), 1)
	end
	heading(right, "Treasury", 10)
	local row = Kit.make("Frame", { Size = UDim2.new(1, 0, 0, 40), BackgroundTransparency = 1, LayoutOrder = 11 }, right)
	Kit.list(row, 8, true)
	local money = (player:GetAttribute("Money") :: number?) or 0
	for _, amount in { 1000, 10000, 100000 } do
		Parts.button(row, "+" .. Format.Money(amount), false, money >= amount, UDim2.fromOffset(108, 38), nil, function()
			clan("donate", amount)
		end)
	end
	if record.Level < #Rules.Clan.Members then
		local cost, xp = Rules.Clan.Upgrade[record.Level + 1], Rules.Clan.XP[record.Level + 1]
		local ready = state.Rank >= RANKS["Co-Leader"] and record.Treasury >= cost and record.XP >= xp
		Parts.button(right, "Level " .. record.Level + 1 .. "  ·  " .. Format.Money(cost), true, ready, UDim2.new(1, 0, 0, 42), nil, function()
			clan("upgrade", record.Level + 1)
		end).LayoutOrder = 12
		Parts.text(right, "Room for " .. Rules.Clan.Members[record.Level + 1] .. " members. Needs " .. xp .. " clan XP and a Co-Leader.", 13, Theme.Colors.Dim, 13)
	end
	heading(right, "History", 20)
	for index = #record.Log, math.max(1, #record.Log - 14), -1 do
		Parts.text(right, os.date("%d %b  ", record.Log[index].At) .. record.Log[index].Text, 13, Theme.Colors.Muted, 21 + #record.Log - index)
	end
end

function Crew.Render()
	Parts.clear(page)
	for name, tab in tabs do
		tab.BackgroundColor3 = if Crew.Tab == name then Theme.Colors.Purple else Theme.Colors.PanelLight
	end
	if Crew.Tab == "Squad" then
		squadPage()
	else
		clanPage()
	end
end

function Crew.Open(tab: string?)
	Crew.Tab = tab or Crew.Tab
	if Crew.Tab == "Clan" then
		clan("sync")
	end
	Crew.Render()
	window.Open()
end

function Crew.Toggle()
	if window.IsOpen() then
		window.Close()
	else
		Crew.Open()
	end
end

-- HUD ------------------------------------------------------------------------------------------

local function hud(gui: ScreenGui)
	local list = Kit.make("Frame", { Name = "SquadList", Position = UDim2.fromOffset(14, 104), Size = UDim2.fromOffset(190, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Visible = false }, gui)
	Kit.list(list, 5)
	Kit.autoScale(list, 0.7, 1)
	local rows: { [number]: { Fill: Frame, Note: TextLabel } } = {}
	local boards: { [number]: BillboardGui } = {}

	local function rebuild()
		Parts.clear(list)
		table.clear(rows)
		for index, member in Crew.State.Squad.Members do
			if member.UserId ~= player.UserId then
				local row = Kit.make("Frame", { Size = UDim2.fromOffset(190, 34), BackgroundColor3 = Theme.Colors.Panel, BackgroundTransparency = 0.25, BorderSizePixel = 0, LayoutOrder = index }, list)
				Kit.corner(row, 8)
				Parts.at(row, member.Name, 14, Theme.Colors.Text, 10, 2, 110, 20).TextTruncate = Enum.TextTruncate.AtEnd
				rows[member.UserId] = {
					Note = Parts.at(row, "", 12, Theme.Colors.Muted, 120, 2, 62, 20, Enum.TextXAlignment.Right),
					Fill = Parts.bar(row, UDim2.fromOffset(10, 24), UDim2.fromOffset(170, 5), Theme.Colors.Cyan),
				}
			end
		end
		for user, board in boards do
			if not rows[user] then
				board:Destroy()
				boards[user] = nil
			end
		end
	end
	Crew.Rebuild = rebuild

	local waited = 0
	RunService.Heartbeat:Connect(function(step: number)
		waited += step
		if waited < 0.2 then
			return
		end
		waited = 0
		list.Visible = next(rows) ~= nil and not gui:GetAttribute("MenuExpanded")
		for user, row in rows do
			local mate = Players:GetPlayerByUserId(user)
			local character = mate and mate.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			local head = character and character:FindFirstChild("Head")
			local here = mate ~= nil and mate:GetAttribute("Location") == player:GetAttribute("Location")
			local board = boards[user]
			if head and humanoid and here then
				if not board or board.Adornee ~= head then
					if board then
						board:Destroy()
					end
					board = Kit.make("BillboardGui", { Name = "SquadMarker", Size = UDim2.fromOffset(160, 24), StudsOffsetWorldSpace = Vector3.new(0, 2.6, 0), AlwaysOnTop = true, MaxDistance = 3000, LightInfluence = 0, ResetOnSpawn = false, Adornee = head }, player.PlayerGui)
					Kit.textStroke(Kit.label({ Text = (mate :: Player).DisplayName, FontFace = Theme.Fonts.Black, TextSize = 14, TextColor3 = Theme.Colors.Cyan, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1) }, board), 2)
					boards[user] = board
				end
				row.Fill.Size = UDim2.fromScale(math.clamp(humanoid.Health / math.max(1, humanoid.MaxHealth), 0, 1), 1)
				row.Note.Text = if character:GetAttribute("Downed") then "Down!" else Parts.metres((head :: BasePart).Position) .. " m"
				row.Note.TextColor3 = if character:GetAttribute("Downed") then Theme.Colors.Danger else Theme.Colors.Muted
			else
				if board then
					board:Destroy()
					boards[user] = nil
				end
				row.Fill.Size = UDim2.fromScale(0, 1)
				row.Note.Text = "Away"
			end
		end
	end)

	local keys = Parts.context("SquadContext", true)
	local ping = Parts.key(keys, "Ping", Enum.KeyCode.T)
	local marker = Parts.marker("SquadPing", Theme.Colors.Gold)
	local serial = 0
	ping.Pressed:Connect(function()
		local camera = workspace.CurrentCamera
		if UserInputService:GetFocusedTextBox() or next(rows) == nil or not camera or player.PlayerGui:GetAttribute("BuildMode") then
			return
		end
		local params = RaycastParams.new()
		params.FilterDescendantsInstances = { player.Character :: any }
		local hit = workspace:Raycast(camera.CFrame.Position, camera.CFrame.LookVector * 900, params)
		if hit then
			squad("ping", hit.Position)
		end
	end)
	Crew.Ping = function(value: any)
		serial += 1
		local own = serial
		marker.Set(value.At, value.Name .. "\n" .. Parts.metres(value.At) .. " m")
		task.delay(PING_LIFE, function()
			if own == serial then
				marker.Set(nil)
			end
		end)
	end
end

function Crew.Mount(gui: ScreenGui)
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	action = remotes:WaitForChild("CrewAction") :: RemoteEvent
	window = Kit.window("👥  Squad & Clan", Theme.Colors.Cyan, Vector2.new(880, 560))
	for index, name in { "Squad", "Clan" } do
		local tab = Kit.button({ Text = name, Style = "dark", Size = UDim2.fromOffset(140, 36), TextSize = 16 }, window.Body)
		tab.Position = UDim2.fromOffset((index - 1) * 150, 0)
		tab.Activated:Connect(function()
			Crew.Open(name)
		end)
		tabs[name] = tab
	end
	page = Kit.make("Frame", { Name = "Page", Position = UDim2.fromOffset(0, 48), Size = UDim2.new(1, 0, 1, -48), BackgroundTransparency = 1 }, window.Body)
	hud(gui);
	(remotes:WaitForChild("CrewState") :: RemoteEvent).OnClientEvent:Connect(function(kind: string, state: any)
		if kind == "ping" then
			Crew.Ping(state)
			return
		elseif kind == "squad" then
			Crew.State.Squad = state
			Crew.Rebuild()
		elseif kind == "clan" then
			Crew.State.Clan = state
		end
		if window.IsOpen() then
			Crew.Render()
		end
	end)
	local function people()
		if window.IsOpen() then
			task.defer(Crew.Render)
		end
	end
	Players.PlayerAdded:Connect(people)
	Players.PlayerRemoving:Connect(people)
	squad("sync")
	clan("sync")
end

return Crew
