// Contact sheets for the eye and atlas pages for the game.
const fs = require("fs"), path = require("path");
const esc = (s) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;");
module.exports = (made, { out, RARITY, engine, png, atlas }) => {
	const defs = (all) => engine.svg(all).match(/<defs>[\s\S]*?<\/defs>/)[0];
	const tile = (m, x, y, s) => { const [bg, line] = RARITY[m.item.rarity] || RARITY.Common; return `<g transform="translate(${x} ${y}) scale(${s})"><rect width="128" height="128" rx="6" fill="#262840"/><rect width="128" height="128" rx="6" fill="${bg}" opacity=".75"/><g filter="url(#sh)">${m.inner}</g><rect y="121" width="128" height="7" rx="3" fill="${line}"/></g>`; };
	// 60 icons per sheet, each also at the size of the hot bar (40 px), with a stack number.
	const per = 60;
	for (let n = 0; n * per < made.length; n++) {
		const part = made.slice(n * per, n * per + per);
		let body = "";
		part.forEach((m, i) => {
			const x = 8 + (i % 10) * 158, y = 8 + Math.floor(i / 10) * 152;
			body += tile(m, x, y, 0.82) + tile(m, x + 110, y + 2, 0.32) + tile(m, x + 110, y + 50, 0.32) + `<text x="${x + 149}" y="${y + 88}" font-size="13" font-family="Arial" font-weight="900" fill="#fff" stroke="#161523" stroke-width="3" paint-order="stroke" text-anchor="end">99</text>` + `<text x="${x}" y="${y + 121}" font-size="11" font-family="Arial" fill="#fff">${esc(m.item.code)}</text><text x="${x}" y="${y + 135}" font-size="10.5" font-family="Arial" fill="#c9d0e6">${esc(m.item.name.replace(/^.* • /, "").slice(0, 26))}</text>`;
		});
		const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1590 924" width="1590" height="924">${defs(body)}<rect width="1590" height="924" fill="#12131f"/>${body}</svg>`;
		fs.writeFileSync(path.join(out, "sheets", `sheet-${String(n + 1).padStart(2, "0")}.png`), png(svg, 1590).asPng());
	}
	if (!atlas) return;
	// Atlas: 1024 x 1024, 8 x 8 cells of 128 px. The page and the cell of an item never change once uploaded:
	// icons.json keeps them and new codes go to the end.
	const file = path.join(out, "icons.json"), old = fs.existsSync(file) ? JSON.parse(fs.readFileSync(file, "utf8")) : { cells: {} };
	const cells = { ...old.cells };
	const at = (n) => ({ page: Math.floor(n / 64) + 1, x: (n % 8) * 128, y: Math.floor((n % 64) / 8) * 128 }), index = (c) => (c.page - 1) * 64 + (c.y / 128) * 8 + c.x / 128, taken = new Set(Object.values(cells).map(index));
	let next = 0;
	const free = () => { while (taken.has(next)) next++; taken.add(next); return next; };
	const cars = made.filter((m) => m.item.vehicle), last = Math.ceil((made.length + 1) / 64) * 64;
	cars.forEach((m, i) => { if (!cells[m.item.code]) { cells[m.item.code] = at(last - cars.length + i); taken.add(last - cars.length + i); } });
	for (const m of made) if (!cells[m.item.code]) cells[m.item.code] = at(free());
	const byCode = new Map(made.map((m) => [m.item.code, m])), pages = Math.max(...Object.values(cells).map((c) => c.page));
	for (let n = 1; n <= pages; n++) {
		let body = "";
		for (const [code, c] of Object.entries(cells)) if (c.page === n && byCode.has(code)) body += `<svg x="${c.x}" y="${c.y}" width="128" height="128" viewBox="0 0 128 128"><g filter="url(#sh)">${byCode.get(code).inner}</g></svg>`;
		fs.writeFileSync(path.join(out, "atlas", `Icons-${String(n).padStart(2, "0")}.png`), png(`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">${defs(body)}${body}</svg>`, 1024).asPng());
	}
	fs.writeFileSync(file, JSON.stringify({ size: 1024, cell: 128, pages, cells }, null, "\t"));
	// The game's side: page ids are filled in by hand after the owner uploads the pages.
	const luau = path.join(__dirname, "../../../src/shared/Items/IconPages.luau"), before = fs.existsSync(luau) ? [...fs.readFileSync(luau, "utf8").matchAll(/^\t"([^"]*)", -- page/gm)].map((x) => x[1]) : [];
	const odd = Object.entries(cells).map(([code, c]) => [code, index(c)]).filter(([code, n]) => Number(code.slice(2)) - 1 !== n);
	fs.writeFileSync(luau, `--!strict
-- Pages with the V3 item pictures (tools/catalog/icons.cjs draws them, 8 x 8 cells of 128 px).
-- Put the uploaded image id ("rbxassetid://...") of a page in its line; until then its items keep the older picture.
local IconPages = {}

IconPages.Pages = {
${Array.from({ length: pages }, (_, i) => `\t"${before[i] || ""}", -- page ${i + 1}: Icons-${String(i + 1).padStart(2, "0")}.png`).join("\n")}
}

-- Item SS001 is cell 0, SS002 cell 1 and so on; only pictures elsewhere are listed.
IconPages.Cells = {
${odd.map(([code, n]) => `\t${code} = ${n},`).join("\n")}
} :: { [string]: number }

-- "rbxassetid://page#cell", or nil while the page is not uploaded.
function IconPages.Of(code: string): string?
	local cell = IconPages.Cells[code] or (tonumber(string.match(code, "^SS(%d+)$")) or 0) - 1
	local page = if cell >= 0 then IconPages.Pages[cell // 64 + 1] else nil
	return if page and page ~= "" then page .. "#" .. cell % 64 else nil
end

return IconPages
`);
	console.log(`${pages} atlas pages`);
};
