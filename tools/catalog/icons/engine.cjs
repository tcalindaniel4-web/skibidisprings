// Drawing helpers for the item icons: 128 x 128 SVG, one outline weight, light from the top left.
const INK = "#161523";
const C = {
	ink: INK, black: "#2a2b3d", gun: "#424a61", dsteel: "#5a6782", steel: "#a3b3cc", white: "#f8f9ff", cream: "#fff0cf",
	gold: "#ffc93c", brass: "#cf9630", wood: "#bd8145", dwood: "#7d5131", leather: "#91543a", brown: "#8b5a3c",
	red: "#ef3f50", pink: "#ff70b8", purple: "#a552ff", violet: "#6f45f5", blue: "#3f8dff", navy: "#2c3f7c", cyan: "#45d9ea",
	teal: "#18b7a2", green: "#3fcd5c", dgreen: "#25804a", lime: "#a9e63f", yellow: "#ffdb40", orange: "#ff9133", grey: "#7f899f",
	rubber: "#33344a", olive: "#71804d", tan: "#c9a878", paper: "#f5ead2", skin: "#e9b48a",
};
const hex = (c) => [1, 3, 5].map((i) => parseInt(c.slice(i, i + 2), 16));
const mix = (a, b, t) => "#" + hex(a).map((v, i) => Math.round(v + (hex(b)[i] - v) * t).toString(16).padStart(2, "0")).join("");
const light = (c, t = 0.3) => mix(c, "#ffffff", t);
const dark = (c, t = 0.3) => mix(c, "#12101f", t);

const col = (c) => C[c] || c;
// A fill that goes from light (top left) to dark (bottom right).
function fill(c) {
	c = col(c);
	if (c === "none" || c.length > 7) return c;
	return `url(#g${c.slice(1)})`;
}
const W = 3.6;
const st = `stroke="${INK}" stroke-width="${W}" stroke-linejoin="round" stroke-linecap="round"`;
// Outlined shapes
const R = (x, y, w, h, r, c) => `<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="${r}" fill="${fill(c)}" ${st}/>`;
const E = (x, y, rx, ry, c) => `<ellipse cx="${x}" cy="${y}" rx="${rx}" ry="${ry ?? rx}" fill="${fill(c)}" ${st}/>`;
const P = (d, c) => `<path d="M${d}" fill="${fill(c)}" ${st}/>`;
const L = (d, c, w = 5) => `<path d="M${d}" fill="none" stroke="${INK}" stroke-width="${w + 6}" stroke-linecap="round" stroke-linejoin="round"/><path d="M${d}" fill="none" stroke="${col(c)}" stroke-width="${w}" stroke-linecap="round" stroke-linejoin="round"/>`;
// Plain details without an outline
const r = (x, y, w, h, q, c, o = 1) => `<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="${q}" fill="${col(c)}" opacity="${o}"/>`;
const e = (x, y, rx, ry, c, o = 1) => `<ellipse cx="${x}" cy="${y}" rx="${rx}" ry="${ry ?? rx}" fill="${col(c)}" opacity="${o}"/>`;
const p = (d, c, o = 1) => `<path d="M${d}" fill="${col(c)}" opacity="${o}"/>`;
const l = (d, c, w = 2.5, o = 1) => `<path d="M${d}" fill="none" stroke="${col(c)}" stroke-width="${w}" stroke-linecap="round" stroke-linejoin="round" opacity="${o}"/>`;
const hi = (d, w = 3) => l(d, "#ffffff", w, 0.5);
const T = (x, y, text, size = 12, c = "white", rot = 0) => `<text x="${x}" y="${y}" font-size="${size}" fill="${col(c)}" text-anchor="middle" font-family="Arial" font-weight="900"${rot ? ` transform="rotate(${rot} ${x} ${y})"` : ""}>${text}</text>`;
const G = (rot, body, s = 1, dx = 0, dy = 0) => `<g transform="translate(${dx} ${dy}) rotate(${rot} 64 64) translate(${64 - 64 * s} ${64 - 64 * s}) scale(${s})">${body}</g>`;
const at = (x, y, s, body, rot = 0) => `<g transform="translate(${x} ${y}) rotate(${rot}) scale(${s})">${body}</g>`;
const rep = (n, f) => Array.from({ length: n }, (_, i) => f(i)).join("");
const star = (x, y, q, c = "white") => p(`${x} ${y - q}L${x + q * 0.3} ${y - q * 0.3}L${x + q} ${y}L${x + q * 0.3} ${y + q * 0.3}L${x} ${y + q}L${x - q * 0.3} ${y + q * 0.3}L${x - q} ${y}L${x - q * 0.3} ${y - q * 0.3}Z`, c);
const star5 = (x, y, q, c, f = P) => f(Array.from({ length: 10 }, (_, i) => { const a = (-90 + i * 36) * Math.PI / 180, z = i % 2 ? q * 0.45 : q; return (i ? "L" : "") + (x + z * Math.cos(a)).toFixed(1) + " " + (y + z * Math.sin(a)).toFixed(1); }).join("") + "Z", c);
const bolt = (x, y, s, c = "yellow", f = P) => f(`${x + 2 * s} ${y - 10 * s}L${x - 7 * s} ${y + 2 * s}H${x - 1 * s}L${x - 3 * s} ${y + 10 * s}L${x + 7 * s} ${y - 3 * s}H${x + 1 * s}Z`, c);
const crown = (x, y, s, c = "gold", f = P) => f(`${x - 10 * s} ${y + 7 * s}L${x - 12 * s} ${y - 6 * s}L${x - 5 * s} ${y - s}L${x} ${y - 9 * s}L${x + 5 * s} ${y - s}L${x + 12 * s} ${y - 6 * s}L${x + 10 * s} ${y + 7 * s}Z`, c);
const gear = (x, y, q, c, n = 8) => P(Array.from({ length: n * 4 }, (_, i) => { const a = (i + 0.5) / (n * 4) * Math.PI * 2, z = i % 4 < 2 ? q : q * 0.76; return (i ? "L" : "") + (x + z * Math.cos(a)).toFixed(1) + " " + (y + z * Math.sin(a)).toFixed(1); }).join("") + "Z", c) + e(x, y, q * 0.32, q * 0.32, INK);
// A box seen a little from above and from the right: front face x,y,w,h and depth d.
const B = (x, y, w, h, d, c, r1 = 3) => P(`${x} ${y}L${x + d} ${y - d * 0.62}H${x + w + d}L${x + w} ${y}Z`, light(col(c), 0.28)) + P(`${x + w} ${y}L${x + w + d} ${y - d * 0.62}V${y + h - d * 0.62}L${x + w} ${y + h}Z`, dark(col(c), 0.3)) + R(x, y, w, h, r1, c);
const feet = (x, w, y) => [x + 4, x + w - 12].map((q) => R(q, y, 9, 7, 2, "black")).join("");
const dial = (x, y, q) => E(x, y, q, q, "steel") + E(x, y, q * 0.62, q * 0.62, "dsteel") + rep(8, (i) => { const a = i * Math.PI / 4; return l(`${(x + Math.cos(a) * q * 0.72).toFixed(1)} ${(y + Math.sin(a) * q * 0.72).toFixed(1)}L${(x + Math.cos(a) * q * 0.9).toFixed(1)} ${(y + Math.sin(a) * q * 0.9).toFixed(1)}`, INK, 1.8); }) + l(`${x} ${y}V${y - q * 0.5}`, "gold", 3);

const grad = (c) => `<linearGradient id="g${c.slice(1)}" x1="0" y1="0" x2=".55" y2="1"><stop offset="0" stop-color="${light(c, 0.26)}"/><stop offset=".5" stop-color="${c}"/><stop offset="1" stop-color="${dark(c, 0.3)}"/></linearGradient>`;
function svg(body, size = 128) {
	const used = new Set([...body.matchAll(/url\(#g([0-9a-f]{6})\)/gi)].map((m) => "#" + m[1]));
	const d = [...used].map(grad).join("");
	return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 128" width="${size}" height="${size}"><defs>${d}<filter id="sh" x="-20%" y="-20%" width="140%" height="140%"><feDropShadow dx="2" dy="4" stdDeviation="1.6" flood-color="#0b0914" flood-opacity=".55"/></filter></defs><g filter="url(#sh)">${body}</g></svg>`;
}
module.exports = { INK, C, mix, light, dark, col, R, E, P, L, r, e, p, l, hi, T, G, at, rep, star, star5, bolt, crown, gear, B, feet, dial, svg };
