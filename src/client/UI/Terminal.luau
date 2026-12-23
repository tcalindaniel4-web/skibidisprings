--!strict
-- Terminal: the screens of a heist. The bank has symbols and colour panels, every other place its own puzzle
-- (PuzzleScreens); then comes the clock of the vault. The server knows the right answers; this only sends what was
-- pressed. Colours always carry their name too.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Kit = require(script.Parent.Kit)
local Parts = require(script.Parent.Parts)
local PuzzleScreens = require(script.Parent.PuzzleScreens)
local Theme = require(script.Parent.Theme)

local Terminal = {}
Terminal.State = nil :: any

local SYMBOLS = PuzzleScreens.Symbols
local COLOURS = { { "Pink", Color3.fromHex("FF3D9A") }, { "Cyan", Color3.fromHex("22D3EE") }, { "Gold", Color3.fromHex("F6C445") }, { "Purple", Color3.fromHex("A855F7") } }
local TINT: { [string]: Color3 } = {}
for _, entry in COLOURS do
	TINT[entry[1] :: string] = entry[2] :: Color3
end

local window: Kit.Window
local action: RemoteEvent
local clock: TextLabel? = nil

local function center(words: string, size: number, color: Color3, y: number, height: number): TextLabel
	return Parts.at(window.Body, words, size, color, 0, y, 592, height, Enum.TextXAlignment.Center)
end

local function symbols(state: any)
	center("Find   " .. (SYMBOLS[state.Target] or "") .. "  " .. state.Target, 26, Theme.Colors.Text, 0, 40)
	center("Terminal " .. state.Round .. " of " .. state.Rounds, 14, Theme.Colors.Muted, 40, 20)
	for index, name in state.Tiles do
		local x, y = (index - 1) % 3, (index - 1) // 3
		local tile = Kit.make("TextButton", { Name = name, Text = "", AutoButtonColor = false, Position = UDim2.fromOffset(98 + x * 136, 72 + y * 92), Size = UDim2.fromOffset(124, 82), BackgroundColor3 = Theme.Colors.PanelLight, BorderSizePixel = 0 }, window.Body)
		Kit.corner(tile, 10)
		Kit.stroke(tile, Theme.Colors.Edge, 1, 0.6)
		Kit.bounce(tile)
		Kit.label({ Text = SYMBOLS[name] or "?", TextSize = 36, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 6), Size = UDim2.new(1, 0, 0, 46) }, tile)
		Kit.label({ Text = name, TextSize = 13, TextColor3 = Theme.Colors.Muted, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 56), Size = UDim2.new(1, 0, 0, 18) }, tile)
		tile.Activated:Connect(function()
			action:FireServer("pick", state.Round, index)
		end)
	end
end

local function colours(state: any)
	local view = state.View
	center(if view.Pair then "Panel " .. state.Panel else "Repeat the colours", 26, Theme.Colors.Text, 0, 36)
	center(if view.Pair then "These are the steps of the other panel. Read them out." else "Press them in this order.", 14, Theme.Colors.Muted, 36, 20)
	local width = #view.Shown * 74 - 10
	for index, step in view.Shown do
		local chip = Kit.make("Frame", { Position = UDim2.fromOffset((592 - width) // 2 + (index - 1) * 74, 72), Size = UDim2.fromOffset(64, 74), BackgroundColor3 = TINT[step.Colour], BackgroundTransparency = if step.Order < view.Step then 0.7 else 0, BorderSizePixel = 0 }, window.Body)
		Kit.corner(chip, 10)
		Kit.textStroke(Kit.label({ Text = tostring(step.Order), FontFace = Theme.Fonts.BlackUpright, TextSize = 24, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 8), Size = UDim2.new(1, 0, 0, 30) }, chip), 2)
		Kit.textStroke(Kit.label({ Text = step.Colour, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 46), Size = UDim2.new(1, 0, 0, 18) }, chip), 1.5)
	end
	center("Step " .. math.min(view.Step, view.Total) .. " of " .. view.Total, 15, Theme.Colors.Text, 160, 22)
	for index, entry in COLOURS do
		local press = Kit.button({ Text = entry[1] :: string, Color = entry[2] :: Color3, Size = UDim2.fromOffset(136, 92), TextSize = 20 }, window.Body)
		press.Name = entry[1] :: string
		press.Position = UDim2.fromOffset(4 + (index - 1) * 148, 200)
		press.Activated:Connect(function()
			action:FireServer("press", entry[1])
		end)
	end
	center("A wrong colour starts the pattern again.", 13, Theme.Colors.Dim, 306, 20)
end

local function message(title: string, words: string)
	center(title, 28, Theme.Colors.Text, 70, 44)
	center(words, 16, Theme.Colors.Muted, 120, 60)
end

function Terminal.Render()
	local state = Terminal.State
	Parts.clear(window.Body)
	clock = nil
	if not state then
		return
	end
	if state.State == "Symbols" and state.Tiles then
		symbols(state)
	elseif state.State == "Colours" and state.View then
		colours(state)
	elseif state.Puzzle then
		PuzzleScreens.Draw(window.Body, state, function(input: any)
			action:FireServer("solve", input)
		end)
	elseif state.State == "Available" and not state.Panel then
		message(state.Name, state.Intro .. " A mistake calls the SSPD. Uses one " .. state.Needs .. ".")
		Parts.button(window.Body, "Start the heist", true, true, UDim2.fromOffset(240, 52), UDim2.fromOffset(176, 210), function()
			action:FireServer("start", HttpService:GenerateGUID(false))
		end)
	elseif state.Where and (not state.Crew or state.Where ~= (if state.Panel then "Panel" else "Console")) then
		message(if state.Crew then "The heist is on" else "Another crew is at work", if not state.Crew then "Come back later." elseif state.Panel then "The terminal comes first." else state.Go)
	elseif state.State == "Wheel" then
		message("The way in is opening", "Stay close.")
		clock = center("", 40, Theme.Colors.Gold, 190, 50)
	elseif state.State == "Open" then
		message("It is open", "Everything pays once. Leave before it locks again.")
		clock = center("", 40, Theme.Colors.Gold, 190, 50)
	elseif state.State == "Cooldown" then
		message("Locked", state.Name .. " reset its terminal.")
		clock = center("", 40, Theme.Colors.Muted, 190, 50)
	else
		message("This screen is off", if state.Panel then "The heist starts at the front." else "Nothing to do here yet.")
	end
	if state.Alerted and state.Where then
		center("★  The SSPD is on the way", 15, Theme.Colors.Danger, 356, 22)
	end
end

function Terminal.Mount()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	action = remotes:WaitForChild("HeistAction") :: RemoteEvent
	window = Kit.window("🎭  Terminal", Theme.Colors.Purple, Vector2.new(640, 490));
	(remotes:WaitForChild("HeistState") :: RemoteEvent).OnClientEvent:Connect(function(state: any)
		Terminal.State = state
		Terminal.Render()
		if state then
			window.Open()
		else
			window.Close()
		end
	end)
	window.OnClose(function()
		if Terminal.State then
			Terminal.State = nil
			action:FireServer("leave")
		end
	end)
	RunService.Heartbeat:Connect(function()
		if clock and Terminal.State then
			local left = math.max(0, math.ceil(Terminal.State.Until - workspace:GetServerTimeNow()))
			clock.Text = string.format("%d:%02d", left // 60, left % 60)
		end
	end)
end

return Terminal
