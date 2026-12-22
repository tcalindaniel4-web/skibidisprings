--!strict
-- SideMenu: the menu bars on the left edge, centered vertically ("Neon Heist" style):
-- skewed glass bars (an image, Icons.UI.Bar) with a white line icon, an italic uppercase name
-- and the key chip. Hover lights the bar's neon edge. Stays clear of the joystick on phones.
-- Shortcuts come from the Input Action System (ReplicatedStorage.Inputs.MenuContext): each
-- item names its InputAction, and the key chip shows that action's binding for the device the
-- player is using (hidden on touch). Money is in the Hud (top-right).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Icons = require(ReplicatedStorage.Shared.Icons)
local Kit = require(script.Parent.Kit)
local Theme = require(script.Parent.Theme)
local Toasts = require(script.Parent.Toasts)

local SideMenu = {}

local BAR_WIDTH = 284
local BAR_HEIGHT = 58
local GAP = 6

export type MenuItem = {
	Name: string,
	Icon: string, -- image ("rbxassetid://") or emoji
	Color: Color3,
	Action: string?, -- name of an InputAction in ReplicatedStorage.Inputs.MenuContext
	OnClick: (() -> ())?, -- nil = not built yet ("în curând")
}

local menuContext: Instance? = nil
do
	local inputs = ReplicatedStorage:WaitForChild("Inputs", 5)
	menuContext = inputs and inputs:WaitForChild("MenuContext", 5)
end

-- The skewed glass bar image (Icons.UI.Bar): 512x132 with a 12 px margin for the glow, drawn
-- at half size, so it reaches 6 px past the button on every side.
function SideMenu.barImage(parent: GuiObject, image: string): ImageLabel
	return Kit.make("ImageLabel", {
		Name = "Bar",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(-6, -6),
		Size = UDim2.new(1, 12, 1, 12),
		Image = image,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = Rect.new(64, 40, 448, 92),
		SliceScale = 0.5,
		ZIndex = 0,
	}, parent)
end

local function buildBar(column: Frame, item: MenuItem, order: number)
	local button = Kit.make("TextButton", {
		Name = item.Name,
		Size = UDim2.fromOffset(BAR_WIDTH, BAR_HEIGHT),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Text = "",
		LayoutOrder = order,
	}, column)
	local bar = SideMenu.barImage(button, Icons.UI.Bar)
	Kit.bounce(button)

	Kit.icon({
		Name = "Icon",
		Icon = item.Icon,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 26, 0.5, 0),
		Size = UDim2.fromOffset(28, 28),
	}, button)

	local caption = Kit.title({
		Text = item.Name,
		TextSize = 19,
		Position = UDim2.fromOffset(70, 0),
		Size = UDim2.new(1, -112, 1, 0),
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, button)
	caption.Name = "Caption"

	local action = if item.Action and menuContext then menuContext:FindFirstChild(item.Action) else nil
	if action and action:IsA("InputAction") then
		local chip = Kit.keyChip(button, action)
		chip.AnchorPoint = Vector2.new(1, 0.5)
		chip.Position = UDim2.new(1, -30, 0.5, -1)
	end

	if not item.OnClick then
		-- Not built yet: a lock instead of a dead button.
		Kit.icon({
			Name = "Lock",
			Icon = Icons.UI.Lock,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -30, 0.5, 0),
			Size = UDim2.fromOffset(20, 20),
		}, button)
		caption.TextTransparency = 0.3
	end

	button.MouseEnter:Connect(function()
		bar.Image = Icons.UI.BarHover
	end)
	button.MouseLeave:Connect(function()
		bar.Image = Icons.UI.Bar
	end)

	local function activate()
		if item.OnClick then
			item.OnClick()
		else
			Toasts.Show(item.Name .. " vine într-un update viitor.", "warning")
		end
	end
	button.Activated:Connect(activate)

	if action and action:IsA("InputAction") then
		action.Pressed:Connect(function()
			if UserInputService:GetFocusedTextBox() then
				return -- typing in chat
			end
			activate()
		end)
	end
end

function SideMenu.Mount(gui: ScreenGui, items: { MenuItem })
	local column = Kit.make("Frame", {
		Name = "SideMenu",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 14, 0.49, 18),
		Size = UDim2.fromOffset(BAR_WIDTH, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
	}, gui)
	Kit.list(column, GAP)
	Kit.autoScale(column, 0.56, 0.78)
	column.Visible = false
	local caption = if UserInputService.KeyboardEnabled then "MENIU   ALT" else "MENIU"
	local toggle = Kit.make("TextButton", {
		Name="MenuToggle", Text=caption, FontFace=Theme.Fonts.Black, TextSize=14,
		TextColor3=Theme.Colors.Text, BackgroundColor3=Theme.Colors.Panel, BackgroundTransparency=.18,
		Position=UDim2.fromOffset(14,60), Size=UDim2.fromOffset(110,34),
	},gui)
	Kit.corner(toggle,8)
	Kit.stroke(toggle,Theme.Colors.Purple,1,.25)
	local pinned=false
	local function show(open: boolean)
		column.Visible=open
		toggle.Text=if open then "×   ÎNCHIDE" else caption
		gui:SetAttribute("MenuExpanded",open)
	end
	toggle.Activated:Connect(function()
		pinned=not column.Visible
		show(pinned)
	end)
	UserInputService.InputBegan:Connect(function(input,used)
		if not used and input.KeyCode==Enum.KeyCode.LeftAlt then show(true) end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode==Enum.KeyCode.LeftAlt then show(pinned) end
	end)

	for index, item in items do
		buildBar(column, item, index)
	end
	for _,button in column:GetChildren() do
		if button:IsA('TextButton') then button.Activated:Connect(function() pinned=false show(false) end) end
	end
end

return SideMenu
