--!strict
-- Icons: image assets for items and UI (drawn as SVG in skibidi-springs/assets/ui_icons/icons.html,
-- rendered to PNG and uploaded). Items without an image fall back to their emoji Icon in Config.

local Icons = {}

Icons.Items = {
	Pistol = "rbxassetid://111393500355043",
	SMG = "rbxassetid://124410050566817",
	Shotgun = "rbxassetid://115170449643615",
	AssaultRifle = "rbxassetid://97048707237034",
	LegendaryRifle = "rbxassetid://74315189792414",
	Sniper = "rbxassetid://110420966352579",
	AmmoLight = "rbxassetid://104954231601417",
	AmmoMedium = "rbxassetid://130400975347512",
	Bandage = "rbxassetid://78812319773804",
	Medkit = "rbxassetid://114620497373127",
	VestCommon = "rbxassetid://78973128372861",
	VestRare = "rbxassetid://135679853031469",
	VestEpic = "rbxassetid://92665902039485",
	VestLegendary = "rbxassetid://131609981999063",
	Mask = "rbxassetid://134963668714320",
	BagSchool = "rbxassetid://80373843773556",
	BagCity = "rbxassetid://89953523663362",
	BagExpedition = "rbxassetid://97935556593226",
	BagHeist = "rbxassetid://118302080060563",
	PocketPatch = "rbxassetid://98033070546990",
	Lockpick = "rbxassetid://125495545397331",
	DecoderGreen = "rbxassetid://84008795824504",
	DecoderRare = "rbxassetid://109355458545651",
	DecoderEpic = "rbxassetid://88256158639973",
	MiniDrill = "rbxassetid://94860527082465",
	UniversalKey = "rbxassetid://121594751530637",
}

-- White line icons and UI pieces.
Icons.UI = {
	Bag = "rbxassetid://118007563042558",
	Cart = "rbxassetid://118983491422547",
	House = "rbxassetid://73119173975582",
	Rebirth = "rbxassetid://75339097137787",
	Crown = "rbxassetid://97423239771229",
	Map = "rbxassetid://124072982834372",
	Lock = "rbxassetid://109110233751157",
	Bar = "rbxassetid://117609269536622", -- skewed glass bar, 512x132, 12 px margin
	BarHover = "rbxassetid://76635811002855",
	BarRed = "rbxassetid://133110256886637",
	Glow = "rbxassetid://71407847278008", -- white round glow, tint with ImageColor3
}

-- Picture of a catalogue item: its V3 picture once uploaded, then its V2 sprite, an own image, or the stand-in.
function Icons.Of(item: any): string
	local own = Icons.Items[item.Id]
	if own and item.ArtPending and (item.Sprite == "" or (tonumber(string.sub(item.Code, 3)) or 0) > 495) then
		return own
	end
	return if item.Sprite ~= "" then item.Sprite else Icons.UI.House
end

-- Image for an item id, or nil.
function Icons.Item(id: string?): string?
	return if id then Icons.Items[id] else nil
end

return Icons
