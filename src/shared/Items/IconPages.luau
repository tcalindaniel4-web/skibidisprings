--!strict
-- Pages with the V3 item pictures (tools/catalog/icons.cjs draws them, 8 x 8 cells of 128 px).
-- Put the uploaded image id ("rbxassetid://...") of a page in its line; until then its items keep the older picture.
local IconPages = {}

IconPages.Pages = {
	"", -- page 1: Icons-01.png
	"", -- page 2: Icons-02.png
	"", -- page 3: Icons-03.png
	"", -- page 4: Icons-04.png
	"", -- page 5: Icons-05.png
	"", -- page 6: Icons-06.png
	"", -- page 7: Icons-07.png
	"", -- page 8: Icons-08.png
	"", -- page 9: Icons-09.png
	"", -- page 10: Icons-10.png
	"", -- page 11: Icons-11.png
}

-- Item SS001 is cell 0, SS002 cell 1 and so on; only pictures elsewhere are listed.
IconPages.Cells = {
	Hatchback = 695,
	Sedan = 696,
	Van = 697,
	SportsCar = 698,
	SmallHeli = 699,
	ArmoredSUV = 700,
	Supercar = 701,
	ArmoredTruck = 702,
	TransportHeli = 703,
} :: { [string]: number }

-- "rbxassetid://page#cell", or nil while the page is not uploaded.
function IconPages.Of(code: string): string?
	local cell = IconPages.Cells[code] or (tonumber(string.match(code, "^SS(%d+)$")) or 0) - 1
	local page = if cell >= 0 then IconPages.Pages[cell // 64 + 1] else nil
	return if page and page ~= "" then page .. "#" .. cell % 64 else nil
end

return IconPages
