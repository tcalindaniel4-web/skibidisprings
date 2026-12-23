// Writes the generated files of the catalogue. Called by build.cjs.
const fs = require("fs"), path = require("path");
const c = require("./build.cjs");
const { rows, sets, mech, state, RNAME, CLASS, out, items, by } = c;
fs.mkdirSync(out, { recursive: true }); fs.mkdirSync(items, { recursive: true });
const q = s => JSON.stringify(s);
const put = (f, s) => { if (!fs.existsSync(f) || fs.readFileSync(f, "utf8") !== s) fs.writeFileSync(f, s); };

// stand-in picture while the V3 sheets wait for upload: the V2 sprite of the same item, or of the same kind of item
const shape = r => r.art.split(";")[0];
const firstOf = {}, firstCat = {};
for (const r of rows) if (r.v2) { firstOf[shape(r)] ??= r; firstCat[r.cat] ??= r; }
const LIKE = { bandage: "medkit", receiver: "wparts", chipmod: "circuit", fabric: "pouch", cell: "ampoule", aplate: "plate", mask: "vest", patch: "pouchbag", exokey: "roomkey", straps: "pouchbag", parcel: "gift", pallet: "timber", crate: "gift", bankbag: "cash", cargosafe: "safe", goldduck: "statue", sprout: "farm", battery: "ampoule", jar: "vial", orb: "gemcase", core: "machine", mutant: "figure", pot: "farm", fertilizer: "leafbag", antenna: "sensor", bot: "machine", conveyor: "rack", tray: "rack", motor: "motor", shieldmod: "plate", mannequin: "bust", plinth: "statue", castlepart: "house", sofa: "nightstand", lamp: "torch", sign: "sensor", gate: "fence", alarmbox: "siren", cctv: "camera", desk: "table", door: "cabinet", toolwall: "rack", spray: "polish", turntable: "lift", bins: "rack", generator: "machine", dock: "rack", blueprint: "paper", evidencebag: "folder", cone: "sensor", drone: "remote", relic: "statue", ticket: "paper", trophy: "statue", crest: "badge", lasers: "siren" };
const spriteOf = r => r.v2 ? rows.indexOf(r) : rows.indexOf(firstOf[shape(r)] || firstOf[LIKE[shape(r)]] || firstCat[r.cat] || rows[0]);

const PLACE = r => r.world ? "World" : r.plot || r.role === "module" && !r.v2 && (r.links.kit !== undefined || r.links.castle !== undefined) ? "Plot" : r.role === "entitlement" ? "Account" : "Bag";
function extra(r) {
  const L = r.links, e = [];
  const set = (k, v) => { if (v !== undefined && v !== null) e.push(k + "=" + (typeof v === "string" ? q(v) : Array.isArray(v) ? "{" + v.map(x => typeof x === "string" ? q(x) : x).join(",") + "}" : typeof v === "object" ? "{" + Object.entries(v).map(([a, b]) => a + "=" + b).join(",") + "}" : String(v))); };
  const num = v => v === undefined ? undefined : +v;
  set("Place", PLACE(r) === "Bag" ? undefined : PLACE(r));
  set("State", state(r) === "live" ? undefined : state(r));
  if (r.buy) { set("Research", r.buy[0]); set("Price", r.buy[1]); set("Level", r.buy[2]); }
  if (L.up) set("From", by[L.up].id);
  if (r.upg) { set("Fee", r.upg.fee); set("Parts", Object.fromEntries(r.upg.parts.map(([a, n]) => [by[a].id, n]))); }
  if (r.family) { set("Family", r.family); set("Mark", r.mark); set("Class", CLASS[r.ammoType]); set("Ammo", r.ammoType); }
  if (L.ammo) set("AmmoType", { light: "light", smg: "smg", rifle: "rifle", shell: "shell", shotgun: "shell", long: "long", precision: "long" }[L.ammo] || "?" + L.ammo);
  set("Armor", num(L.armor)); set("Slots", num(L.slots)); set("Mask", L.mask && true);
  if (L.heal) set("Heal", L.heal.split("/").map(Number));
  set("Repair", L.repair && +L.repair.replace("weapon", "")); set("ArmorFix", num(L.armorfix)); set("Stamina", num(L.stam));
  set("Key", L.key); set("Drill", L.drill && true); set("Decoder", num(L.decoder)); set("Fuse", num(L.fuse));
  set("Alarm", L.alarm); set("Deed", L.deed); set("Permit", num(L.permit));
  set("Set", L.set); if (r.salv) set("Salvage", Object.fromEntries(r.salv)); if (r.mat) set("Material", r.mat);
  if (L.dust) set("Material", ["dust", +L.dust]);
  set("Kit", L.kit); set("Castle", L.castle); set("Track", L.track); set("Socket", L.counting); set("Bench", L.bench);
  if (L.farm) { const m = /^(\d+)\/(\d+)\/(\w+)$/.exec(L.farm); if (m) set("Sprout", { Harvests: +m[1], Minutes: +m[2], Tier: m[3] === "Uncommon" ? 2 : RNAME.indexOf(m[3]) }); else set("Farm", L.farm); }
  set("Orbs", num(L.aura)); set("Luck", num(L.mut)); set("Essence", num(L.essence)); set("Mutation", num(L.mutation)); set("Output", L.orb ? "Orb" : L.core ? "Core" : undefined); set("Catalyst", num(L.lab));
  if (r.world) set("Cargo", L.legal !== undefined ? "Legal" : L.stolen !== undefined ? "Stolen" : "Production");
  set("Sealed", num(L.sealed)); if (L.process) set("Process", L.process.split("/").map(Number));
  set("Dirty", num(L.dirty)); set("Car", L.car); set("Legacy", L.legacy !== undefined ? true : undefined);
  set("Bonus", num(L.salvbonus)); set("Carry", num(L.carry));
  const known = ["set", "salv", "mat", "dust", "buy", "up", "wpn", "ammo", "armor", "slots", "mask", "heal", "repair", "armorfix", "stam", "key", "drill", "decoder", "fuse", "alarm", "deed", "permit", "kit", "castle", "track", "counting", "bench", "farm", "aura", "mut", "essence", "mutation", "orb", "core", "lab", "legal", "stolen", "sealed", "process", "dirty", "car", "legacy", "salvbonus", "carry"];
  const rest = Object.entries(L).filter(([k]) => !known.includes(k)).map(([k, v]) => v ? k + ":" + v : k);
  if (rest.length) set("Use", rest.join(";"));
  return "{" + e.join(",") + "}";
}
const per = 82, parts = Math.ceil(rows.length / per);
for (let i = 0; i < parts; i++) {
  const s = rows.slice(i * per, i * per + per).map(r => `\t{${[q(r.code), q(r.id), q(r.name), q(r.group), q(r.cat), q(r.role), r.rar, r.w, r.h, r.stack, r.value, q(r.desc), q(r.art), spriteOf(r), extra(r)].join(",")}},`).join("\n");
  put(path.join(items, `Rows${i + 1}.luau`), `-- Generated by tools/catalog/build.cjs. Do not edit.\n-- code, id, name, group, category, role, rarity, width, height, stack, value, text, art, stand-in sprite, details\nreturn {\n${s}\n}\n`);
}
for (const f of fs.readdirSync(items)) { const m = /^Rows(\d+)\.luau$/.exec(f); if (m && +m[1] > parts) fs.unlinkSync(path.join(items, f)); }
const slug = {}; for (const r of rows) if (r.v2) slug[r.code] = r.v2.name;
put(path.join(items, "Aliases.luau"), `-- Generated by tools/catalog/build.cjs. Do not edit.\n-- Old saved keys that now mean another id, and the V2 names (only for searching).\nreturn {\n\tParts = ${parts},\n\tIds = {${Object.entries(c.aliases).map(([a, b]) => a + "=" + q(b)).join(",")}},\n\tOldNames = {\n${Object.entries(slug).map(([k, v]) => `\t\t${k}=${q(v)},`).join("\n")}\n\t},\n}\n`);

// ---- manifests
const csv = v => /[",\n]/.test(String(v)) ? '"' + String(v).replace(/"/g, '""') + '"' : String(v);
const head = ["code", "runtime id", "V2 name", "V3 name", "group", "category", "role", "rarity", "size", "stack", "base value", "place", "links", "research", "price", "level", "description", "art key", "state", "art", "migration"];
const line = r => [r.code, r.id, r.v2 ? r.v2.name : "", r.name, r.group, r.cat, r.role, RNAME[r.rar], r.world ? "cargo" : r.plot ? "kit" : r.w + "x" + r.h, r.stack, r.value, PLACE(r), Object.entries(r.links).map(([k, v]) => v ? k + ":" + v : k).join("; "), r.buy ? r.buy[0] : "", r.buy ? r.buy[1] : "", r.buy ? r.buy[2] : "", r.desc, r.art, state(r), fs.existsSync(path.join(out, "png", r.code + ".png")) ? "drawn, upload pending" : "not drawn", r.v2 ? (r.id === r.code ? "same key" : "saved key kept: " + r.id) : "new"].map(csv).join(",");
put(path.join(out, "manifest-v2-to-v3.csv"), "\uFEFF" + [head.join(","), ...rows.filter(r => r.v2).map(line)].join("\r\n") + "\r\n");
put(path.join(out, "additions-v3.csv"), "\uFEFF" + [head.join(","), ...rows.filter(r => !r.v2).map(line)].join("\r\n") + "\r\n");
put(path.join(out, "catalog-v3.json"), JSON.stringify(rows.map(r => ({ code: r.code, id: r.id, old: r.v2 ? r.v2.name : null, name: r.name, group: r.group, category: r.cat, role: r.role, rarity: RNAME[r.rar], width: r.w, height: r.h, stack: r.stack, value: r.value, place: PLACE(r), text: r.desc, art: r.art, links: r.links, buy: r.buy || null, state: state(r) })), null, 0).replace(/\},\{/g, "},\n{") + "\n");
const states = { live: 0, data: 0, planned: 0 }; for (const r of rows) states[state(r)]++;
let md = "# Feature coverage\n\nEvery link an item can have, what consumes it and where the player sees it. `live` = playable in this branch, `data` = rules and tests exist, world action still missing, `planned` = not started; planned items never enter sale or loot tables.\n\n| Link | Chapter | Consumed or used by | Screen | State | Items |\n|---|---|---|---|---|---|\n";
for (const m of Object.values(mech)) md += `| ${m.t} | §${m.section} | ${m.use} | ${m.screen} | ${m.state} | ${m.items.length}: ${m.items.slice(0, 4).join(", ")}${m.items.length > 4 ? " …" : ""} |\n`;
put(path.join(out, "coverage.md"), md);
let ck = "# Batch checklist\n\nOriginals in batches of 25 (last one 20). Drawn = icon file exists and passed the automatic check; inspected = looked at on the contact sheet.\n\n| Batch | Codes | Rewritten | Drawn | Inspected |\n|---|---|---|---|---|\n";
const ins = fs.existsSync(path.join(c.src, "inspected.txt")) ? fs.readFileSync(path.join(c.src, "inspected.txt"), "utf8").split(/\s+/) : [];
const orig = rows.filter(r => r.v2);
for (let i = 0; i < orig.length; i += 25) { const b = orig.slice(i, i + 25); ck += `| ${i / 25 + 1} | ${b[0].code}–${b[b.length - 1].code} | ${b.length}/${b.length} | ${b.filter(r => fs.existsSync(path.join(out, "png", r.code + ".png"))).length} | ${b.filter(r => ins.includes(r.code)).length} |\n`; }
put(path.join(out, "checklist.md"), ck);
console.log("written: " + parts + " row modules, manifests; states " + JSON.stringify(states));
