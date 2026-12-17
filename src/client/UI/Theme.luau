--!strict
-- Theme: every color, font, size and animation the interface uses, in one place.
-- Style "Sunset Arcade": bright chunky buttons with a white outline and a darker bottom lip
-- (a 3D "press me" look), deep plum panels, Montserrat Heavy for titles and buttons.

local Theme = {}

Theme.Colors = {
	Panel = Color3.fromRGB(36, 22, 60), -- window and HUD background (deep plum)
	PanelLight = Color3.fromRGB(54, 36, 88), -- cards inside windows
	PanelLighter = Color3.fromRGB(78, 56, 124), -- secondary buttons, unselected tabs
	Backdrop = Color3.fromRGB(12, 6, 24), -- dims the world behind an open window
	Outline = Color3.fromRGB(255, 255, 255), -- the arcade white outline
	Ink = Color3.fromRGB(28, 14, 46), -- dark outline around big text

	Text = Color3.fromRGB(255, 255, 255),
	Muted = Color3.fromRGB(196, 182, 228),

	Sunset = Color3.fromRGB(255, 140, 50),
	Pink = Color3.fromRGB(255, 80, 160),
	Cyan = Color3.fromRGB(40, 200, 255),
	Purple = Color3.fromRGB(150, 95, 255),
	Gold = Color3.fromRGB(255, 205, 60),

	Money = Color3.fromRGB(90, 230, 110),
	Success = Color3.fromRGB(70, 215, 105),
	Danger = Color3.fromRGB(255, 70, 85),
	Info = Color3.fromRGB(40, 200, 255),
	Locked = Color3.fromRGB(96, 86, 122),

	-- Name colors of the roles (design doc: Civil white, Criminal red, Polițist blue).
	Civil = Color3.fromRGB(240, 240, 245),
	Criminal = Color3.fromRGB(255, 70, 85),
	Police = Color3.fromRGB(70, 140, 255),
}

local BODY = "rbxasset://fonts/families/BuilderSans.json"
local DISPLAY = "rbxasset://fonts/families/Montserrat.json" -- full Romanian diacritics (ă â î ș ț)
Theme.Fonts = {
	Regular = Font.new(BODY, Enum.FontWeight.Medium), -- descriptions
	Bold = Font.new(BODY, Enum.FontWeight.Bold), -- labels, small text
	Black = Font.new(DISPLAY, Enum.FontWeight.Heavy), -- titles, buttons, money
}

Theme.TextSize = {
	Small = 14,
	Body = 17,
	Large = 22,
	Title = 30,
	Huge = 60,
}

Theme.Radius = {
	Small = 10,
	Medium = 14,
	Large = 20,
}

Theme.Stroke = {
	Button = 3, -- white outline on buttons
	Panel = 2.5, -- white outline on panels
	Text = 2, -- dark outline around big text
}

Theme.PanelTransparency = 0.06

Theme.Tweens = {
	Fast = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Normal = TweenInfo.new(0.25, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	Pop = TweenInfo.new(0.34, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	Slow = TweenInfo.new(0.6, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	Count = TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
}

-- Shading laid over every button (multiplies its color): light top, darker bottom lip.
Theme.ButtonShade = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
	ColorSequenceKeypoint.new(0.78, Color3.fromRGB(222, 222, 222)),
	ColorSequenceKeypoint.new(0.8, Color3.fromRGB(160, 160, 160)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(150, 150, 150)),
})

-- The sunset gradient of the main buttons (top to bottom, with the darker lip baked in).
Theme.SunsetGradient = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 185, 60)),
	ColorSequenceKeypoint.new(0.78, Color3.fromRGB(255, 95, 120)),
	ColorSequenceKeypoint.new(0.8, Color3.fromRGB(200, 55, 110)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(190, 50, 105)),
})

-- Left-to-right sunset, for big titles.
Theme.TitleGradient = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 200, 70)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 120, 90)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 80, 170)),
})

-- Soft top-light on panels.
Theme.PanelShade = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(190, 190, 205))

-- The screen is designed at this size and scaled up or down to fit phones, tablets and PCs.
Theme.DesignSize = Vector2.new(1280, 720)
Theme.MinScale = 0.6
Theme.MaxScale = 1.3

return Theme
