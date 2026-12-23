// Builds the V3 item catalogue: Luau data, manifests and the batch checklist.
// Usage: node tools/catalog/build.cjs [--check]
const fs = require("fs"), path = require("path");
const here = __dirname, src = path.join(here, "v3"), root = path.join(here, "../..");
const out = path.join(here, "out"), items = path.join(root, "src/shared/Items");
const v2Path = [path.join(root, "../LootLab/V2/catalog.json"), path.join(src, "v2.json")].find(p => fs.existsSync(p));
const read = f => fs.readFileSync(path.join(src, f), "utf8").replace(/^\uFEFF/, "").split(/\r?\n/).filter(l => l && !l.startsWith("#"));
const errors = [], warn = [];
const bad = (code, text) => errors.push(code + ": " + text);

const RARITY = { "Comun": 1, "Neobișnuit": 2, "Epic": 3, "Legendar": 4, "Exotic": 5, Common: 1, Uncommon: 2, Legendary: 4 };
const RNAME = ["", "Common", "Uncommon", "Epic", "Legendary", "Exotic"];
const GROUP = { "Colecții": "Collections", "Gadgeturi": "Gadgets", "Medical": "Medical", "Garaj": "Garage", "Bază": "Base", "Gustări": "Snacks", "Bijuterii": "Jewelry", "Arsenal": "Arsenal", "Echipament": "Equipment", "Atelier": "Workshop", "Unelte": "Tools", "Valori": "Valuables", "Acces": "Access", "Proprietăți": "Property", "Proprietate": "Property" };

const twists = read("twists.txt").map(l => l.split("|")).sort((a, b) => b[0].length - a[0].length);
const plain = s => s.replace(/[’‘]/g, "'");
const twistOf = name => twists.find(t => plain(name).includes(plain(t[0])));
const runtime = {}, aliases = {};
for (const l of read("runtime.txt")) { const [code, id, ...more] = l.split("|"); if (runtime[code]) bad(code, "two runtime ids"); runtime[code] = id; for (const m of more) aliases[m] = id; }

// roles: default stack, delivery place and shop category
const ROLES = {
  collectible: [1, "Collectibles"], valuable: [5, "Valuables"], material: [20, "Materials"], consumable: [5, "Medical"], snack: [5, "Snacks"],
  weapon: [1, "Weapons"], ammo: [10, "Ammo"], gear: [1, "Armor"], tool: [1, "Tools"], key: [5, "Keys"], kit: [1, "Building"], module: [1, "Modules"],
  part: [1, "Modules"], vehicle: [1, "Vehicles"], deed: [1, "Property"], permit: [5, "Property"], gadget: [1, "Gadgets"], cargo: [1, "Cargo"],
  output: [20, "Production"], record: [5, "Records"], cash: [10, "Cash"], entitlement: [1, "Unlocks"], cosmetic: [1, "Unlocks"],
};
const KITCAT = [[/^(farm|aura|fusion|assembler|harvester|conveyor|irrigation|stove|prep|counting|cargobench|workbench|cold|workshop)/, "Production"], [/^(alarm|cameras|secdesk|safe|cabinet|laser|door|sensors)/, "Security"], [/^(collection|mannequin|trophy|frames|sign|lights|furniture)/, "Decorations"]];
const AMMO = { "AP-Scalar": "smg", CB45: "smg", "JP-7": "smg", "MC-10": "smg", PDW90: "smg", "DP-9": "light", "LBR-44": "light", "Vulture-50": "light", "Harris-500": "shell", "ORDR-12": "shell", "TAG-12K": "shell", "SR-Reaper": "long", "AK-47": "rifle", M4: "rifle", "DRM-14": "rifle", "LM-249": "rifle", "STAR-H": "rifle" };
const CLASS = { smg: "SMG", light: "Pistol", shell: "Shotgun", long: "Sniper", rifle: "Rifle" };
const SIZES = ["1x1", "2x1", "1x2", "2x2", "3x2", "4x1", "4x2"];

const upg = {};
for (const l of read("upgrades.txt")) { const [code, buy, fee, parts] = l.split("|"); upg[code] = { buy, fee: +fee, parts: parts.split("+").map(p => p.split(":")).map(([a, n]) => [a, +n]) }; }

const mech = {};
for (const l of read("mechanics.txt")) { const [t, section, use, screen, state] = l.split("|"); mech[t] = { t, section, use, screen, state, items: [] }; }
const mechOf = (k, v) => mech[k + ":" + v] || mech[k + ":" + (v || "").split("/")[0]] || mech[k + ":" + (/^[a-z]+/.exec(v || "") || [""])[0]] || mech[k];

const v2 = JSON.parse(fs.readFileSync(v2Path, "utf8"));
const rows = [];
function add(code, group, rar, size0, twist, v2row, f, file) {
  let [name, role, links, size, stack, value, desc, art] = f.map(s => s.trim());
  const r = { code, id: runtime[code] || code, group, rar, role, desc, art, file, v2: v2row, value: +value, twist };
  if (name.startsWith("~ ")) { if (!twist) bad(code, "no twist for " + v2row.name); else name = twist[1] + " • " + name.slice(2); }
  else if (name.includes(" • ")) { const [a, b] = name.split(" • "), t = twists.find(t => t[1] === b); if (t) { name = b + " • " + a; r.twist = t; } }
  r.name = name;
  const def = ROLES[role];
  if (!def) return bad(code, "unknown role " + role);
  r.cat = def[1];
  size = size || size0 || "1x1";
  r.world = size === "cargo"; r.plot = size === "kit";
  if (!r.world && !r.plot && !SIZES.includes(size)) bad(code, "footprint " + size);
  [r.w, r.h] = r.world || r.plot ? [0, 0] : size.split("x").map(Number);
  const cells = r.w * r.h;
  r.stack = stack ? +stack : cells > 1 ? (role === "material" ? 5 : 1) : def[0];
  if (!(r.stack >= 1 && r.stack <= 20)) bad(code, "stack " + stack);
  if (!(r.value >= 0)) bad(code, "value " + value);
  r.links = {};
  for (const l of links.split(";").filter(Boolean)) {
    const i = l.indexOf(":"), k = i < 0 ? l : l.slice(0, i), v = i < 0 ? "" : l.slice(i + 1);
    if (r.links[k] !== undefined) bad(code, "link twice " + k);
    r.links[k] = v;
    const m = mechOf(k, v); if (!m) bad(code, "unknown link " + l); else m.items.push(code);
  }
  const L = r.links;
  if (!links) bad(code, "no purpose");
  if (upg[code]) { if (L.up === undefined || L.buy) bad(code, "upgrade row"); L.buy = upg[code].buy; r.upg = upg[code]; mechOf("buy", "").items.push(code); }
  if (L.buy) { const m = /^(\d+)\/(\d+)@(\d+)$/.exec(L.buy); if (!m) bad(code, "buy " + L.buy); else r.buy = m.slice(1).map(Number); }
  if (L.wpn) { const m = /^(.+)\/([123])$/.exec(L.wpn); r.family = m[1]; r.mark = +m[2]; r.ammoType = AMMO[r.family]; if (!r.ammoType) bad(code, "no ammo family for " + r.family); }
  if (role === "gear") r.cat = L.slots ? "Sports Bags" : L.mask ? "Masks" : "Armor";
  if (role === "consumable" && (L.repair || L.quiet)) r.cat = "Tools";
  if (role === "tool" && (L.fuse || L.alarm)) r.cat = "Security";
  if (L.kit) { const c = KITCAT.find(x => x[0].test(L.kit)); r.cat = c ? c[1] : r.cat; }
  if (L.castle) r.cat = "Building";
  if (role === "part" && L.car) r.cat = "Vehicle Parts";
  if (role === "cargo" && L.farm || L.aura) r.cat = "Production";
  r.price = r.buy ? r.buy[1] : 0;
  rows.push(r);
}

const batches = fs.readdirSync(src).filter(f => /^batch-\d+\.txt$/.test(f)).sort();
let n = 0;
for (const f of batches) for (const l of read(f)) {
  const p = l.split("|"), code = "SS" + p[0], o = v2[n++];
  if (p.length !== 9) { bad(code, p.length + " columns in " + f); continue; }
  if (!o || o.id !== code) { bad(code, "out of order in " + f); continue; }
  if (!GROUP[o.group]) bad(code, "group " + o.group);
  add(code, GROUP[o.group], RARITY[o.rar], o.width + "x" + o.height, twistOf(o.name), o, p.slice(1), f);
}
let next = 496;
for (const f of fs.readdirSync(src).filter(f => /^new-.*\.txt$/.test(f)).sort()) for (const l of read(f)) {
  const p = l.split("|");
  if (p.length !== 11) { bad(p[0], p.length + " columns in " + f); continue; }
  add(p[0], p[1], RARITY[p[2]], "", null, null, p.slice(3), f);
}
rows.sort((a, b) => a.code < b.code ? -1 : 1);

// ---- validation
const seen = new Map(), names = new Map(), ids = new Map(), arts = new Map(), sets = {}, by = {};
const banned = /\b(gta|rockstar|vanilla unicorn|cocaine|weed|heroin|meth|cigar|cigarette|beer|vodka|whisky|whiskey|wine|condom|blood|kill)\b/i;
for (const r of rows) {
  for (const [map, key, what] of [[seen, r.code, "code"], [names, r.name.toLowerCase(), "name"], [ids, r.id, "runtime id"], [arts, r.art, "art"]]) { if (map.has(key)) bad(r.code, "same " + what + " as " + map.get(key) + ": " + key); map.set(key, r.code); }
  by[r.code] = r;
  if (r.desc.length < 20 || r.desc.length > 130) bad(r.code, "description length " + r.desc.length);
  if (!/[.!?]$/.test(r.desc)) bad(r.code, "description without end mark");
  if (/[ăâîșțĂÂÎȘȚ]/.test(r.name + r.desc)) bad(r.code, "Romanian letters");
  if (banned.test(r.name + " " + r.desc)) bad(r.code, "unsuitable word: " + banned.exec(r.name + " " + r.desc)[0]);
  if (r.name.length > 44) warn.push(r.code + " long name (" + r.name.length + "): " + r.name);
  if (!r.rar) bad(r.code, "rarity");
  if (r.links.set) (sets[r.links.set] = sets[r.links.set] || []).push(r.code);
  if (r.buy && r.links.legacy !== undefined) bad(r.code, "legacy item is for sale");
  if (r.buy && r.value * 0.7 > r.buy[1] && !(r.world)) bad(r.code, "can be resold with profit: " + r.value + " / " + r.buy[1]);
  if (r.buy && r.buy[2] > 10) bad(r.code, "level " + r.buy[2]);
}
for (const [s, list] of Object.entries(sets)) if (list.length < 2 && !/^(Season|Rebirth)/.test(s)) bad(list[0], "set with one piece: " + s);
const pieces = {};
for (const r of rows) if (r.family) (pieces[r.family] = pieces[r.family] || {})[r.mark] = r;
for (const r of rows) if (r.links.up !== undefined) {
  const p = by[r.links.up];
  if (!p) { bad(r.code, "upgrade from missing " + r.links.up); continue; }
  if (p.family !== r.family || p.mark !== r.mark - 1) bad(r.code, "upgrade order " + p.family + p.mark);
  if (p.buy && !r.buy) bad(r.code, "no upgrade price, but " + p.code + " is for sale");
  if (r.buy && (!p.buy || p.buy[2] > r.buy[2])) bad(r.code, "unreachable: " + p.code + " is not for sale at level " + r.buy[2]);
  if (r.upg) { let sum = r.upg.fee; for (const [c, n] of r.upg.parts) { const q = by[c]; if (!q || !q.buy || q.buy[2] > r.buy[2]) bad(r.code, "part " + c + " is not on sale at level " + r.buy[2]); else sum += q.buy[1] * n; }
    if (sum >= r.buy[1]) bad(r.code, "upgrade costs " + sum + ", a new one " + r.buy[1]); r.total = sum; }
}
// salvage: every material must exist as an item unit, and buying to salvage must lose money
const unit = {};
for (const r of rows) { const m = /^([a-z]+)(\d+)$/.exec(r.links.mat || ""); if (m) { const price = (r.price || r.value) / +m[2]; r.mat = [m[1], +m[2]]; unit[m[1]] = Math.min(unit[m[1]] || 1e9, price); } }
for (const r of rows) if (r.links.salv) {
  let sum = 0; r.salv = [];
  for (const p of r.links.salv.split("+")) { const m = /^([a-z]+)(\d+)$/.exec(p); if (!m || !unit[m[1]]) { bad(r.code, "salvage " + p); continue; } sum += unit[m[1]] * +m[2]; r.salv.push([m[1], +m[2]]); }
  if (r.buy && sum * 0.4 > r.buy[1]) bad(r.code, "salvage worth more than its price");
  if (sum > r.value * 2.5) warn.push(r.code + " salvage " + Math.round(sum) + " for value " + r.value);
}
for (const [id] of Object.entries(runtime)) if (!by[id]) bad(id, "runtime id without item");
if (n !== 495) bad("batches", n + " of 495 originals");
for (const m of Object.values(mech)) if (!m.items.length) bad("mechanics", "unused " + m.t);

const orig = rows.filter(r => r.v2).length;
console.log(rows.length + " items: " + orig + " originals, " + (rows.length - orig) + " new; " + Object.keys(sets).length + " sets; " + rows.filter(r => r.buy).length + " for sale; " + errors.length + " errors, " + warn.length + " warnings");
for (const e of errors.slice(0, 60)) console.log("  ERROR " + e);
if (process.argv.includes("--warn")) for (const w of warn) console.log("  " + w);
if (errors.length) process.exit(1);

// parts of an upgrade that can be done today count as usable
const upgradeParts = new Set(Object.values(upg).flatMap(u => u.parts.map(p => p[0])));
// ---- live state: an item may be sold or rolled only when its mechanics exist
const state = r => { const s = Object.entries(r.links).filter(([k]) => !["set", "salv", "buy", "legacy", "stolen"].includes(k)).map(([k, v]) => k === "mat" && upgradeParts.has(r.code) ? "live" : mechOf(k, v).state); return s.includes("planned") ? "planned" : s.includes("data") ? "data" : "live"; };

module.exports = { rows, by, sets, mech, mechOf, state, RNAME, CLASS, out, items, root, aliases, runtime, warn, src };
if (require.main === module && !process.argv.includes("--check")) require("./write.cjs");
