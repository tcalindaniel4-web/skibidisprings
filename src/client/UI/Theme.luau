--!strict
-- Theme: every color, font, size and animation the interface uses, in one place.
-- Style "Neon Heist": dark glass panels with a thin neon-violet edge, a hot red main color
-- with a glow, heavy italic Montserrat titles (fast, "on the run" feel), night-city palette.

local Theme = {}

Theme.Colors = {
	Panel = Color3.fromRGB(20, 9, 38), -- glass windows and HUD panels
	PanelLight = Color3.fromRGB(38, 17, 68), -- cards inside windows
	PanelLighter = Color3.fromRGB(56, 28, 96), -- secondary buttons, unselected tabs
	Slot = Color3.fromRGB(14, 6, 28), -- inventory slots
	Backdrop = Color3.fromRGB(6, 2, 16), -- dims the world behind an open window
	Edge = Color3.fromRGB(196, 120, 255), -- the neon edge of panels
	Outline = Color3.fromRGB(255, 255, 255),
	Ink = Color3.fromRGB(14, 6, 26), -- dark outline around big text

	Text = Color3.fromRGB(255, 255, 255),
	Muted = Color3.fromRGB(195, 178, 230),
	Dim = Color3.fromRGB(138, 120, 179),

	Red = Color3.fromRGB(255, 42, 61), -- main action color
	RedDark = Color3.fromRGB(170, 12, 34),
	RedLight = Color3.fromRGB(255, 138, 150),
	Magenta = Color3.fromRGB(208, 75, 255),
	Sunset = Color3.fromRGB(255, 138, 61),
	Pink = Color3.fromRGB(255, 79, 216),
	Cyan = Color3.fromRGB(53, 208, 255),
	Purple = Color3.fromRGB(139, 61, 255),
	Gold = Color3.fromRGB(255, 200, 61),

	Money = Color3.fromRGB(79, 227, 154),
	Success = Color3.fromRGB(79, 227, 154),
	Danger = Color3.fromRGB(255, 42, 61),
	Info = Color3.fromRGB(53, 208, 255),
	Locked = Color3.fromRGB(70, 58, 100),
	Pocket = Color3.fromRGB(255, 110, 220), -- stitching of the pocket patch

	-- Name colors of the roles (design doc: Civil white, Criminal red, Polițist blue).
	Civil = Color3.fromRGB(240, 240, 245),
	Criminal = Color3.fromRGB(255, 42, 61),
	Police = Color3.fromRGB(70, 140, 255),
}

-- Rarity colors (Config.Rarity): the line at the bottom of a slot and the card tags.
Theme.Rarity = {
	Comun = Color3.fromRGB(195, 178, 230),
	Rar = Color3.fromRGB(53, 208, 255),
	Epic = Color3.fromRGB(208, 75, 255),
	Legendar = Color3.fromRGB(255, 200, 61),
}

local BODY = "rbxasset://fonts/families/BuilderSans.json"
local DISPLAY = "rbxasset://fonts/families/Montserrat.json" -- full Romanian diacritics (ă â î ș ț)
Theme.Fonts = {
	Regular = Font.new(BODY, Enum.FontWeight.Medium), -- descriptions
	Bold = Font.new(BODY, Enum.FontWeight.Bold), -- labels, small text
	Black = Font.new(DISPLAY, Enum.FontWeight.Heavy, Enum.FontStyle.Italic), -- titles, buttons, money
	BlackUpright = Font.new(DISPLAY, Enum.FontWeight.Heavy), -- key chips, numbers in slots
}

Theme.TextSize = {
	Small = 14,
	Body = 17,
	Large = 22,
	Title = 30,
	Huge = 64,
}

Theme.Radius = {
	Small = 8,
	Medium = 12,
	Large = 18,
}

Theme.Stroke = {
	Button = 2,
	Panel = 1.5,
	Text = 2,
}

Theme.PanelTransparency = 0.14
Theme.EdgeTransparency = 0.4

Theme.Tweens = {
	Fast = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Normal = TweenInfo.new(0.25, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	Pop = TweenInfo.new(0.34, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	Slow = TweenInfo.new(0.6, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	Count = TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
}

-- Glass: a soft light at the top of every panel.
Theme.PanelShade = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(150, 140, 175))

-- Red main buttons: bright top, deep red bottom.
Theme.RedShade = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
	ColorSequenceKeypoint.new(0.7, Color3.fromRGB(215, 215, 215)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(165, 165, 165)),
})
Theme.ButtonShade = Theme.RedShade

-- Window header: the accent color fading out to the right.
Theme.HeaderFade = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.55),
	NumberSequenceKeypoint.new(0.5, 0.92),
	NumberSequenceKeypoint.new(1, 1),
})

-- Big titles: white to light violet (chrome look).
Theme.TitleGradient = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
	ColorSequenceKeypoint.new(0.48, Color3.fromRGB(236, 230, 248)),
	ColorSequenceKeypoint.new(0.52, Color3.fromRGB(170, 160, 200)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(245, 240, 255)),
})
Theme.SunsetGradient = Theme.TitleGradient

-- The screen is designed at this size and scaled up or down to fit phones, tablets and PCs.
Theme.DesignSize = Vector2.new(1280, 720)
Theme.MinScale = 0.6
Theme.MaxScale = 1.3

return Theme
