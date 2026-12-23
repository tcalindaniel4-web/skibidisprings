--!strict
-- PuzzleScreens: the objective of each major place inside the Terminal window (rules in the server's Core.Puzzles).
-- Every colour, symbol and pad carries its name, nothing flashes, and the light pattern can also be read as a list.

local RunService = game:GetService("RunService")

local Kit = require(script.Parent.Kit)
local Parts = require(script.Parent.Parts)
local Theme = require(script.Parent.Theme)

local PuzzleScreens = {}

PuzzleScreens.Symbols = { Donut = "🍩", Crown = "👑", Palm = "🌴", Shark = "🦈", Goose = "🪿", Bolt = "⚡", Moon = "🌙", Dice = "🎲", Star = "⭐", Cactus = "🌵", Key = "🔑", Rocket = "🚀" }
local PADS = { { "Kick", Color3.fromHex("FF3D9A") }, { "Snare", Color3.fromHex("22D3EE") }, { "Clap", Color3.fromHex("F6C445") }, { "Bass", Color3.fromHex("A855F7") } }
local FRAMES: { [string]: Color3 } = { Gold = Color3.fromHex("F6C445"), Silver = Color3.fromHex("C9D1E0"), Black = Color3.fromHex("0B0B12"), Neon = Color3.fromHex("FF3D9A") }
local CENTER = Enum.TextXAlignment.Center
local WIDE = 592

type Send = (any) -> ()
local pads: { [string]: TextButton } = {}
local pattern: { string } = {}
local patternFrom, patternSeen = 0, nil :: string?
local asList = false
local entry = ""

local function center(body: GuiObject, words: string, size: number, color: Color3, y: number, height: number): TextLabel
	return Parts.at(body, words, size, color, 0, y, WIDE, height, CENTER)
end

local function tile(body: GuiObject, name: string, x: number, y: number, w: number, h: number, color: Color3?): TextButton
	local button = Kit.make("TextButton", { Name = name, Text = "", AutoButtonColor = false, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundColor3 = color or Theme.Colors.PanelLight, BorderSizePixel = 0 }, body)
	Kit.corner(button, 10)
	Kit.stroke(button, Theme.Colors.Edge, 1, 0.6)
	Kit.bounce(button)
	return button
end

local function caption(parent: GuiObject, words: string, size: number, color: Color3, y: number, height: number): TextLabel
	return Kit.label({ Text = words, TextSize = size, TextColor3 = color, TextXAlignment = CENTER, Position = UDim2.fromOffset(4, y), Size = UDim2.new(1, -8, 0, height) }, parent)
end

local screens: { [string]: (GuiObject, any, Send, any) -> () } = {}

function screens.Labels(body, view, send)
	center(body, view.Target, 26, Theme.Colors.Text, 0, 34)
	center(body, "Find its shelf on the left, then press the case number of that shelf.  " .. view.Round .. " of " .. view.Rounds, 14, Theme.Colors.Muted, 34, 20)
	for index, label in view.Labels do
		local y = 64 + (index - 1) * 44
		local row = Kit.make("Frame", { Position = UDim2.fromOffset(24, y), Size = UDim2.fromOffset(290, 38), BackgroundColor3 = Theme.Colors.Slot, BorderSizePixel = 0 }, body)
		Kit.corner(row, 8)
		Parts.at(row, label.Name, 15, Theme.Colors.Text, 12, 9, 170, 20)
		Parts.at(row, "Shelf " .. label.Shelf, 15, Theme.Colors.Cyan, 190, 9, 88, 20, Enum.TextXAlignment.Right)
	end
	for index, file in view.Numbers do
		local x, y = (index - 1) % 2, (index - 1) // 2
		local button = tile(body, "Case" .. file.Number, 334 + x * 122, 64 + y * 88, 114, 80)
		caption(button, "Shelf " .. file.Shelf, 13, Theme.Colors.Muted, 10, 18)
		caption(button, "#" .. file.Number, 22, Theme.Colors.Text, 32, 30)
		button.Activated:Connect(function()
			send(file.Number)
		end)
	end
end

function screens.Mosaic(body, view, send)
	center(body, "Data mosaic", 26, Theme.Colors.Text, 0, 34)
	center(body, "Press a tile to turn it. Every arrow has to point at its dot.", 14, Theme.Colors.Muted, 34, 20)
	for index, turn in view.Turn do
		local x, y = (index - 1) % 3, (index - 1) // 3
		local right = turn == view.Goal[index]
		local button = tile(body, "Tile" .. index, 152 + x * 98, 62 + y * 92, 90, 84, if right then Theme.Colors.Slot else nil)
		local arrow = Kit.label({ Text = "▲", TextSize = 34, TextColor3 = if right then Theme.Colors.Money else Theme.Colors.Text, TextXAlignment = CENTER, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(44, 44), Rotation = turn * 90 }, button)
		arrow.Name = "Arrow"
		local angle = math.rad(view.Goal[index] * 90)
		local dot = Kit.make("Frame", { Name = "Goal", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, math.sin(angle) * 34, 0.5, -math.cos(angle) * 34), Size = UDim2.fromOffset(11, 11), BackgroundColor3 = if right then Theme.Colors.Money else Theme.Colors.Gold, BorderSizePixel = 0 }, button)
		Kit.corner(dot, 6)
		button.Activated:Connect(function()
			send(index)
		end)
	end
	center(body, "Moves left: " .. view.Left, 15, Theme.Colors.Text, 335, 20)
end

function screens.Code(body, view, send, state)
	center(body, "Guest code", 26, Theme.Colors.Text, 0, 34)
	center(body, "Four notes around the hotel hide one digit each.", 14, Theme.Colors.Muted, 34, 20)
	for index = 1, 4 do
		local found = view.Found[index]
		local row = Kit.make("Frame", { Position = UDim2.fromOffset(24, 66 + (index - 1) * 52), Size = UDim2.fromOffset(300, 44), BackgroundColor3 = Theme.Colors.Slot, BorderSizePixel = 0 }, body)
		Kit.corner(row, 8)
		Parts.at(row, index .. ".  " .. ((state.Notes or {})[index] or "Note"), 15, Theme.Colors.Text, 12, 12, 210, 20)
		Parts.at(row, if found then tostring(found) else "not found", if found then 22 else 13, if found then Theme.Colors.Money else Theme.Colors.Dim, 190, 10, 98, 24, Enum.TextXAlignment.Right)
	end
	local screen = Kit.make("Frame", { Name = "Entry", Position = UDim2.fromOffset(352, 66), Size = UDim2.fromOffset(216, 44), BackgroundColor3 = Theme.Colors.Slot, BorderSizePixel = 0 }, body)
	Kit.corner(screen, 8)
	entry = ""
	local shown = caption(screen, "_ _ _ _", 24, Theme.Colors.Gold, 7, 30)
	local function type_(digit: string?)
		entry = if digit then (entry .. digit):sub(1, 4) else ""
		local marks = {}
		for index = 1, 4 do
			marks[index] = if index <= #entry then entry:sub(index, index) else "_"
		end
		shown.Text = table.concat(marks, " ")
	end
	local keys = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "C", "0", "OK" }
	for index, key in keys do
		local x, y = (index - 1) % 3, (index - 1) // 3
		local button = tile(body, "Key" .. key, 352 + x * 74, 118 + y * 56, 68, 50, if key == "OK" then Theme.Colors.Purple else nil)
		caption(button, key, 20, Theme.Colors.Text, 12, 26)
		button.Activated:Connect(function()
			if key == "OK" then
				if #entry == 4 then
					send(entry)
				end
			else
				type_(if key == "C" then nil else key)
			end
		end)
	end
end

function screens.Pairs(body, view, send)
	center(body, "Exhibit pairs", 26, Theme.Colors.Text, 0, 34)
	center(body, "Open two tiles at a time and find all six pairs.", 14, Theme.Colors.Muted, 34, 20)
	for index, name in view.Tiles do
		local x, y = (index - 1) % 4, (index - 1) // 4
		local solved = view.Open[index]
		local button = tile(body, "Card" .. index, 68 + x * 116, 62 + y * 92, 108, 84, if name then Theme.Colors.Slot else nil)
		caption(button, if name then PuzzleScreens.Symbols[name] or "" else "?", if name then 32 else 26, if name then Theme.Colors.Text else Theme.Colors.Dim, 10, 40)
		caption(button, if name then name .. (if solved then "  ✓" else "") else "", 13, if solved then Theme.Colors.Money else Theme.Colors.Muted, 58, 18)
		button.Activated:Connect(function()
			send(index)
		end)
	end
	center(body, "Misses left: " .. view.Left, 15, Theme.Colors.Text, 335, 20)
end

function screens.Rhythm(body, view, send)
	center(body, "Light pattern", 26, Theme.Colors.Text, 0, 34)
	center(body, "Watch the pads, then press them in the same order.  Round " .. view.Round .. " of " .. view.Rounds, 14, Theme.Colors.Muted, 34, 20)
	table.clear(pads)
	for index, pad in PADS do
		local name, color = pad[1] :: string, pad[2] :: Color3
		local button = Kit.button({ Text = name, Color = color, Size = UDim2.fromOffset(136, 110), TextSize = 22 }, body)
		button.Name = name
		button.Position = UDim2.fromOffset(4 + (index - 1) * 148, 76)
		pads[name] = button
		button.Activated:Connect(function()
			send(name)
		end)
	end
	pattern = view.Sequence
	local seen = view.Round .. "/" .. view.Play
	if seen ~= patternSeen then
		patternSeen, patternFrom = seen, os.clock() + 0.6
	end
	center(body, "Pressed " .. (view.Step - 1) .. " of " .. #view.Sequence, 15, Theme.Colors.Text, 204, 22)
	local list = center(body, "", 16, Theme.Colors.Cyan, 234, 26)
	list.Name = "PatternList"
	local function words()
		list.Text = if asList then table.concat(view.Sequence, "  →  ") else ""
	end
	words()
	Parts.button(body, "Show again", false, true, UDim2.fromOffset(170, 40), UDim2.fromOffset(118, 278), function()
		patternFrom = os.clock() + 0.3
	end)
	local toggle = Kit.button({ Text = if asList then "Hide the list" else "Show as a list", Size = UDim2.fromOffset(170, 40), TextSize = 15 }, body)
	toggle.Position = UDim2.fromOffset(304, 278)
	toggle.Activated:Connect(function()
		asList = not asList
		toggle.Text = if asList then "Hide the list" else "Show as a list"
		words()
	end)
	center(body, "A wrong pad starts the round again.", 13, Theme.Colors.Dim, 330, 18)
end

function screens.Plaques(body, view, send)
	center(body, view.Title, 26, Theme.Colors.Text, 0, 34)
	center(body, "The plaque:  " .. view.Text, 15, Theme.Colors.Cyan, 36, 20)
	center(body, "Three of these four are copies. Pick the authentic one.  " .. view.Round .. " of " .. view.Rounds, 13, Theme.Colors.Muted, 58, 18)
	for index, card in view.Cards do
		local button = tile(body, "Exhibit" .. index, 10 + (index - 1) * 146, 92, 136, 214)
		local frame = Kit.make("Frame", { Position = UDim2.fromOffset(18, 16), Size = UDim2.fromOffset(100, 84), BackgroundColor3 = Theme.Colors.Slot, BorderSizePixel = 0 }, button)
		Kit.corner(frame, 4)
		Kit.stroke(frame, FRAMES[card.Frame], 6, 0)
		caption(frame, "🖼", 34, Theme.Colors.Text, 20, 44)
		caption(button, card.Frame .. " frame", 14, Theme.Colors.Text, 118, 20)
		caption(button, tostring(card.Year), 18, Theme.Colors.Gold, 142, 24)
		caption(button, card.Artist, 14, Theme.Colors.Muted, 172, 20)
		button.Activated:Connect(function()
			send(index)
		end)
	end
end

-- Draws the puzzle; `state` is the whole terminal state.
function PuzzleScreens.Draw(body: GuiObject, state: any, send: Send)
	local draw = screens[state.Puzzle.Kind]
	if draw then
		draw(body, state.Puzzle, send, state)
	end
end

-- The pattern: one pad after the other comes forward, 0.6 seconds each. A slow fade, never a flash.
RunService.Heartbeat:Connect(function()
	if next(pads) == nil then
		return
	end
	local time = os.clock() - patternFrom
	local index = time // 0.6 + 1
	local active = if time >= 0 and time % 0.6 < 0.5 then pattern[index] else nil
	for name, button in pads do
		if button.Parent then
			local goal = if active == name then 0 elseif time >= 0 and index <= #pattern then 0.6 else 0.15
			button.BackgroundTransparency += (goal - button.BackgroundTransparency) * 0.25
		else
			pads[name] = nil
		end
	end
end)

return PuzzleScreens
