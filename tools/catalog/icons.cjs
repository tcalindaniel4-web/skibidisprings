// Draws one icon for every item of the V3 catalogue and packs them into atlas pages.
//   node tools/catalog/icons.cjs            draw everything, run the checks, write the contact sheets
//   node tools/catalog/icons.cjs SS232 ...  only these codes (no atlas)
// Out: tools/catalog/out/icons/{svg,png}, sheets/, atlas/, icons.json. The V2 art in LootLab is never touched.
const fs = require("fs"), path = require("path"), crypto = require("crypto");
const engine = require("./icons/engine.cjs"), em = require("./icons/emblems.cjs");
const shapes = { ...require("./icons/shapes-gear.cjs"), ...require("./icons/shapes-things.cjs"), ...require("./icons/shapes-build.cjs") };
const resvg = [path.join(__dirname, "../../../LootLab/node_modules/@resvg/resvg-js"), "@resvg/resvg-js"].find((m) => { try { require.resolve(m); return true; } catch { return false; } });
const { Resvg } = require(resvg);

const items = JSON.parse(fs.readFileSync(path.join(__dirname, "out/catalog-v3.json"), "utf8"));
// Vehicles are rights to own, not bag items; their pictures sit at the end of the last page.
for (const [, id, name, level] of fs.readFileSync(path.join(__dirname, "../../src/shared/Items/Vehicles.luau"), "utf8").matchAll(/\{ "(\w+)", "([^"]+)", (\d+),/g)) items.push({ code: id, name, art: "vehicle;" + id, rarity: ["Common", "Uncommon", "Epic", "Legendary", "Exotic"][Math.min(4, Math.floor(level / 2))], vehicle: true });
const twists = new Map(fs.readFileSync(path.join(__dirname, "v3/twists.txt"), "utf8").trim().split("\n").map((x) => x.trim().split("|")).map(([, name, sign]) => [name, sign]));
const out = path.join(__dirname, "out/icons");
const RARITY = { Common: ["#5c6785", "#c3cddd"], Uncommon: ["#23766a", "#56f3c5"], Epic: ["#5a3aa0", "#a86cff"], Legendary: ["#9a6a1d", "#ffc93c"], Exotic: ["#9c2648", "#ff4b5f"] };
const only = process.argv.slice(2);

// The Brainrot brand in front of the name decides the emblem on the item.
const brandOf = (name) => { const b = name.split(" • ")[0]; return twists.get(b) || [...twists].find(([k]) => name.startsWith(k))?.[1]; };
const kit = (item) => {
	const brand = brandOf(item.name);
	return { sign: (name, x, y, size, rot) => em(name, x, y, size, rot), em: (x, y, size) => (brand ? em(brand, x, y, size) : ""), brand };
};
function draw(item) {
	const [shape, ...options] = item.art.split(";");
	if (!shapes[shape]) throw new Error(`${item.code} ${item.name}: no shape "${shape}"`);
	let body = shapes[shape](options);
	if (typeof body === "function") body = body(kit(item));
	if (!body || /undefined|NaN/.test(body)) throw new Error(`${item.code} ${item.name}: broken drawing (${item.art})`);
	return body;
}
// Only the two Arial files: loading every system font took most of the time.
const FONT = { loadSystemFonts: false, fontFiles: ["arialbd.ttf", "ariblk.ttf"].map((x) => path.join(process.env.WINDIR || "C:/Windows", "Fonts", x)).filter((x) => fs.existsSync(x)), defaultFontFamily: "Arial" };
const png = (svg, width) => new Resvg(svg, { fitTo: { mode: "width", value: width }, font: FONT }).render();
module.exports = { draw, items, engine, png, RARITY, out, only };

if (require.main === module) {
	for (const d of ["svg", "png", "sheets", "atlas"]) fs.mkdirSync(path.join(out, d), { recursive: true });
	const list = only.length ? items.filter((i) => only.includes(i.code)) : items;
	const errors = [], notes = [], seen = new Map(), made = [];
	for (const item of list) {
		let body;
		try { body = draw(item); } catch (x) { errors.push(x.message); continue; }
		const svg = engine.svg(body), image = png(svg, 128), px = image.pixels;
		// Blank check on the real pixels
		let area = 0;
		for (let y = 0; y < 128; y++) for (let x = 0; x < 128; x++) if (px[(y * 128 + x) * 4 + 3] > 60) area++;
		if (area < 1400) errors.push(`${item.code} ${item.name}: almost blank (${area} px)`);
		// The real bounds, also outside the 128 field; every drawing is then fitted into the same margin and centred.
		const wide = engine.svg(`<g transform="translate(32 32) scale(.5)">${body}</g>`), all = png(wide, 128).pixels;
		let a0 = 128, b0 = 128, a1 = 0, b1 = 0;
		for (let y = 0; y < 128; y++) for (let x = 0; x < 128; x++) if (all[(y * 128 + x) * 4 + 3] > 90) { a0 = Math.min(a0, x); a1 = Math.max(a1, x); b0 = Math.min(b0, y); b1 = Math.max(b1, y); }
		const rx0 = (a0 - 32) * 2, rx1 = (a1 + 1 - 32) * 2, ry0 = (b0 - 32) * 2, ry1 = (b1 + 1 - 32) * 2, k = Math.min(114 / (rx1 - rx0), 114 / (ry1 - ry0), 1.25);
		const fitted = `<g transform="translate(${(64 - k * (rx0 + rx1) / 2).toFixed(2)} ${(64 - k * (ry0 + ry1) / 2).toFixed(2)}) scale(${k.toFixed(4)})">${body}</g>`;
		const final = engine.svg(fitted), result = png(final, 128), hash = crypto.createHash("sha1").update(result.pixels).digest("hex");
		if (seen.has(hash)) errors.push(`${item.code} ${item.name}: same picture as ${seen.get(hash)}`); else seen.set(hash, `${item.code} ${item.name}`);
		let cut = 0; const q = result.pixels;
		for (let i = 0; i < 128; i++) for (const [x, y] of [[i, 0], [i, 127], [0, i], [127, i]]) if (q[(y * 128 + x) * 4 + 3] > 200) cut++;
		if (cut) notes.push(`${item.code} ${item.name}: touches the edge (${cut} px)`);
		fs.writeFileSync(path.join(out, "svg", item.code + ".svg"), final);
		fs.writeFileSync(path.join(out, "png", item.code + ".png"), result.asPng());
		// A 16 x 16 thumbprint finds pictures that a player could mix up.
		const print = []; for (let y = 0; y < 16; y++) for (let x = 0; x < 16; x++) { const sum = [0, 0, 0, 0]; for (let b = 0; b < 8; b++) for (let a = 0; a < 8; a++) { const o = ((y * 8 + b) * 128 + x * 8 + a) * 4; for (let c = 0; c < 4; c++) sum[c] += q[o + c]; } print.push(...sum.map((v) => v / 64)); }
		made.push({ item, inner: fitted, print });
	}
	const close = [];
	for (let i = 0; i < made.length; i++) for (let j = i + 1; j < made.length; j++) { let d = 0; const a = made[i].print, b = made[j].print; for (let c = 0; c < a.length; c++) d += Math.abs(a[c] - b[c]); d /= a.length; if (d < 4.5) close.push([d, `${made[i].item.code} ${made[i].item.name} ~ ${made[j].item.code} ${made[j].item.name} (${d.toFixed(1)})`]); }
	notes.push(...close.sort((a, b) => a[0] - b[0]).map((x) => "alike: " + x[1]));
	console.log(`${made.length} icons, ${errors.length} errors, ${notes.length} notes`);
	for (const x of [...errors, ...notes].slice(0, 60)) console.log("  " + x);
	if (errors.length) process.exitCode = 1;
	require("./icons/pages.cjs")(made, { out, RARITY, engine, png, atlas: !only.length && !errors.length });
}
