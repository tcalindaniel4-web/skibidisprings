--!strict
-- Parts: small pieces shared by the windows and HUD cards: text at a place, a card, a scrolling column, a button that
-- can be off, keys as InputActions and a marker in the world.

local Players = game:GetService("Players")

local Kit = require(script.Parent.Kit)
local Theme = require(script.Parent.Theme)

local Parts = {}

-- Text in a list.
function Parts.text(parent: Instance, words: string, size: number, color: Color3?, order: number?, height: number?): TextLabel
	return Kit.label({ Text = words, TextSize = size, TextColor3 = color or Theme.Colors.Text, TextWrapped = true, LayoutOrder = order or 0, Size = UDim2.new(1, 0, 0, height or size + 8) }, parent)
end

-- Text at a fixed place.
function Parts.at(parent: Instance, words: string, size: number, color: Color3, x: number, y: number, w: number, h: number, align: Enum.TextXAlignment?): TextLabel
	return Kit.label({ Text = words, TextSize = size, TextColor3 = color, TextWrapped = true, TextXAlignment = align or Enum.TextXAlignment.Left, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h) }, parent)
end

-- A small HUD card, hidden until it is needed.
function Parts.panel(parent: Instance, name: string, size: Vector2, anchor: Vector2, position: UDim2, color: Color3): Frame
	local frame = Kit.make("Frame", { Name = name, AnchorPoint = anchor, Position = position, Size = UDim2.fromOffset(size.X, size.Y), BackgroundColor3 = Theme.Colors.Panel, BackgroundTransparency = 0.08, BorderSizePixel = 0, Visible = false }, parent)
	Kit.corner(frame, 14)
	Kit.stroke(frame, color, 1.6, 0.2)
	Kit.autoScale(frame, 0.7, 1)
	return frame
end

function Parts.bar(parent: Instance, position: UDim2, size: UDim2, color: Color3): Frame
	local back = Kit.make("Frame", { Position = position, Size = size, BackgroundColor3 = Theme.Colors.Slot, BorderSizePixel = 0 }, parent)
	Kit.corner(back, 3)
	local fill = Kit.make("Frame", { Name = "Fill", Size = UDim2.fromScale(1, 1), BackgroundColor3 = color, BorderSizePixel = 0 }, back)
	Kit.corner(fill, 3)
	return fill
end

function Parts.column(parent: Instance, x: number, width: number, name: string, top: number?): ScrollingFrame
	local frame = Kit.make("ScrollingFrame", {
		Name = name, Position = UDim2.new(x, 0, 0, top or 0), Size = UDim2.new(width, -10, 1, -(top or 0)), BackgroundTransparency = 1, BorderSizePixel = 0,
		ScrollBarThickness = 4, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, parent)
	Kit.list(frame, 7)
	Kit.make("UIPadding", { PaddingRight = UDim.new(0, 8), PaddingLeft = UDim.new(0, 2), PaddingTop = UDim.new(0, 2) }, frame)
	return frame
end

function Parts.card(parent: Instance, height: number, order: number?): Frame
	local frame = Kit.make("Frame", { Size = UDim2.new(1, 0, 0, height), BackgroundColor3 = Theme.Colors.PanelLight, BackgroundTransparency = 0.25, BorderSizePixel = 0, LayoutOrder = order or 0 }, parent)
	Kit.corner(frame, 10)
	Kit.stroke(frame, Theme.Colors.Edge, 1, 0.75)
	return frame
end

function Parts.button(parent: Instance, words: string, primary: boolean, enabled: boolean, size: UDim2, position: UDim2?, click: () -> ()): TextButton
	local made = Kit.button({ Text = words, Style = if primary then "primary" else "dark", Size = size, TextSize = 15 }, parent)
	if position then
		made.Position = position
	end
	Kit.setEnabled(made, enabled)
	made.Activated:Connect(function()
		if made.Active then
			click()
		end
	end)
	return made
end

function Parts.clear(parent: Instance)
	for _, child in parent:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

-- One key as an InputAction in its own context, so a card can switch its keys on and off.
function Parts.key(context: InputContext, name: string, ...: Enum.KeyCode): InputAction
	local action = Instance.new("InputAction")
	action.Name = name
	for index, code in { ... } do
		local binding = Instance.new("InputBinding")
		binding.Name = "Key" .. index
		binding.KeyCode = code
		binding.Parent = action
	end
	action.Parent = context
	return action
end

function Parts.context(name: string, enabled: boolean): InputContext
	local made = Instance.new("InputContext")
	made.Name = name
	made.Enabled = enabled
	made.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return made
end

export type Marker = { Set: (Vector3?, string?) -> (), Text: TextLabel, At: Vector3? }

-- A name and a distance that show through walls. Set(nil) hides it.
function Parts.marker(name: string, color: Color3): Marker
	local anchor = Instance.new("Part")
	anchor.Name = name
	anchor.Anchored, anchor.CanCollide, anchor.CanQuery, anchor.CanTouch = true, false, false, false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	local board = Kit.make("BillboardGui", { Name = name, Size = UDim2.fromOffset(170, 44), StudsOffsetWorldSpace = Vector3.new(0, 5, 0), AlwaysOnTop = true, MaxDistance = 4000, LightInfluence = 0, Enabled = false, ResetOnSpawn = false }, Players.LocalPlayer:WaitForChild("PlayerGui"))
	board.Adornee = anchor
	local label = Kit.label({ FontFace = Theme.Fonts.Black, TextSize = 15, TextColor3 = color, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 40), Text = "" }, board)
	Kit.textStroke(label, 2)
	local marker: Marker
	marker = {
		Text = label,
		Set = function(at: Vector3?, words: string?)
			marker.At = at
			board.Enabled = at ~= nil
			anchor.Parent = if at then workspace else nil
			if at then
				anchor.Position = at
			end
			if words then
				label.Text = words
			end
		end,
	}
	return marker
end

-- Metres from the player, as the HUD shows them.
function Parts.metres(at: Vector3): number
	local character = Players.LocalPlayer.Character
	return if character then math.floor((at - character:GetPivot().Position).Magnitude * 0.28) else 0
end

return Parts
