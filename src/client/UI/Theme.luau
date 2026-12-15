--!strict
-- Theme: every color, font, size and animation the interface uses, in one place.
-- Change a value here and every screen follows. The palette comes from the city: night panels
-- with sunset orange, neon pink and ocean cyan accents.

local Theme = {}

Theme.Colors = {
	Panel = Color3.fromRGB(18, 16, 30), -- window and HUD background
	PanelLight = Color3.fromRGB(34, 30, 54), -- cards inside windows
	PanelLighter = Color3.fromRGB(48, 43, 74), -- hover / secondary buttons
	Backdrop = Color3.fromRGB(6, 5, 12), -- dims the world behind an open window

	Text = Color3.fromRGB(246, 243, 255),
	Muted = Color3.fromRGB(168, 162, 196),

	Sunset = Color3.fromRGB(255, 138, 61),
	Pink = Color3.fromRGB(255, 77, 166),
	Cyan = Color3.fromRGB(64, 224, 255),
	Purple = Color3.fromRGB(160, 110, 255),
	Gold = Color3.fromRGB(255, 205, 70),

	Money = Color3.fromRGB(110, 240, 140),
	Success = Color3.fromRGB(80, 220, 120),
	Danger = Color3.fromRGB(255, 72, 88),
	Info = Color3.fromRGB(64, 224, 255),
	Locked = Color3.fromRGB(88, 84, 108),

	-- Name colors of the roles (design doc: Civil white, Criminal red, Polițist blue).
	Civil = Color3.fromRGB(240, 240, 245),
	Criminal = Color3.fromRGB(255, 72, 88),
	Police = Color3.fromRGB(70, 140, 255),
}

local FAMILY = "rbxasset://fonts/families/BuilderSans.json"
Theme.Fonts = {
	Regular = Font.new(FAMILY, Enum.FontWeight.Medium),
	Bold = Font.new(FAMILY, Enum.FontWeight.Bold),
	Black = Font.new(FAMILY, Enum.FontWeight.ExtraBold),
}

Theme.TextSize = {
	Small = 14,
	Body = 17,
	Large = 22,
	Title = 30,
	Huge = 54,
}

Theme.Radius = {
	Small = 8,
	Medium = 12,
	Large = 18,
}

Theme.PanelTransparency = 0.12

Theme.Tweens = {
	Fast = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Normal = TweenInfo.new(0.25, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	Pop = TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	Slow = TweenInfo.new(0.6, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	Count = TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
}

-- The sunset gradient used on titles and the main buttons.
Theme.SunsetGradient = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 170, 60)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 100, 110)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(220, 70, 200)),
})

-- The screen is designed at this size and scaled up or down to fit phones, tablets and PCs.
Theme.DesignSize = Vector2.new(1280, 720)
Theme.MinScale = 0.6
Theme.MaxScale = 1.3

return Theme
