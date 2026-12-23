// Draws part models without Studio. Input: a JSON file { name: { w, d, h, parts: [[class, shape, size x3, cframe x12, colour, material, transparency]] } }.
// Output: contact sheets as PNG. Usage: node tools/preview/parts.cjs in.json out-folder [columns] [cell]
const fs = require("fs"), path = require("path");
const [, , input, out, colArg, cellArg] = process.argv;
const COLS = +(colArg || 6), CELL = +(cellArg || 300);
const { Resvg } = require(require.resolve("@resvg/resvg-js", { paths: [path.join(__dirname, "../catalog"), process.cwd(), path.join(process.cwd(), "../LootLab")] }));
const data = JSON.parse(fs.readFileSync(input, "utf8"));
fs.mkdirSync(out, { recursive: true });
// view from the front right, above
const yaw = -0.62, pitch = 0.5, cy = Math.cos(yaw), sy = Math.sin(yaw), cp = Math.cos(pitch), sp = Math.sin(pitch);
const view = ([x, y, z]) => { const a = x * cy - z * sy, b = x * sy + z * cy; return [-a, y * cp + b * sp, -b * cp + y * sp]; }; // screen x, screen y, nearness
const sub = (a, b) => a.map((v, i) => v - b[i]), cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const norm = v => { const l = Math.hypot(...v) || 1; return v.map(x => x / l); };
const SUN = norm([0.45, 0.8, -0.55]);
function faces(p) {
  const [cls, shape, sx, sy, sz, ...rest] = p, c = rest.slice(0, 12), h = [sx / 2, sy / 2, sz / 2];
  const put = v => [0, 1, 2].map(i => c[i] + c[3 + i * 3] * v[0] + c[4 + i * 3] * v[1] + c[5 + i * 3] * v[2]);
  const q = (...list) => list.map(v => put([v[0] * h[0], v[1] * h[1], v[2] * h[2]]));
  if (cls === "WedgePart") return [q([-1, -1, -1], [1, -1, -1], [1, 1, 1], [-1, 1, 1]), q([-1, -1, 1], [-1, 1, 1], [1, 1, 1], [1, -1, 1]), q([-1, -1, -1], [-1, 1, 1], [-1, -1, 1]), q([1, -1, -1], [1, -1, 1], [1, 1, 1]), q([-1, -1, -1], [-1, -1, 1], [1, -1, 1], [1, -1, -1])];
  if (cls === "CornerWedgePart") { const top = [1, 1, -1]; return [q([-1, -1, -1], [1, -1, -1], [1, -1, 1], [-1, -1, 1]), q([-1, -1, -1], top, [1, -1, -1]), q([1, -1, -1], top, [1, -1, 1]), q([1, -1, 1], top, [-1, -1, 1]), q([-1, -1, 1], top, [-1, -1, -1])]; }
  if (shape === "Cylinder") { const n = 14, a = [], b = [], f = []; for (let i = 0; i < n; i++) { const t = i / n * Math.PI * 2; a.push([-1, Math.cos(t), Math.sin(t)]); b.push([1, Math.cos(t), Math.sin(t)]); } f.push(q(...a), q(...b)); for (let i = 0; i < n; i++) f.push(q(a[i], a[(i + 1) % n], b[(i + 1) % n], b[i])); return f; }
  if (shape === "Ball") { const f = [], n = 10, m = 6; const at = (i, j) => { const u = i / n * Math.PI * 2, v = j / m * Math.PI; return [Math.sin(v) * Math.cos(u), Math.cos(v), Math.sin(v) * Math.sin(u)]; }; for (let j = 0; j < m; j++) for (let i = 0; i < n; i++) f.push(q(at(i, j), at(i + 1, j), at(i + 1, j + 1), at(i, j + 1))); return f; }
  const v = (a, b, d) => [a, b, d];
  return [q(v(-1, -1, -1), v(1, -1, -1), v(1, 1, -1), v(-1, 1, -1)), q(v(-1, -1, 1), v(-1, 1, 1), v(1, 1, 1), v(1, -1, 1)), q(v(-1, 1, -1), v(1, 1, -1), v(1, 1, 1), v(-1, 1, 1)), q(v(-1, -1, -1), v(-1, -1, 1), v(1, -1, 1), v(1, -1, -1)), q(v(-1, -1, -1), v(-1, 1, -1), v(-1, 1, 1), v(-1, -1, 1)), q(v(1, -1, -1), v(1, -1, 1), v(1, 1, 1), v(1, 1, -1))];
}
// depth buffer drawing: exact even where parts cut into each other
function draw(model, W, H) {
  const px = new Float64Array(W * H).fill(-1e9), img = new Float64Array(W * H * 3);
  for (let i = 0; i < W * H; i++) { const t = (i / W | 0) / H; img[i * 3] = 30 + 24 * t; img[i * 3 + 1] = 26 + 18 * t; img[i * 3 + 2] = 46 + 30 * t; }
  const list = [];
  for (const p of model.parts) { const color = [0, 2, 4].map(i => parseInt(p[17].slice(i, i + 2), 16)); for (const f of faces(p)) list.push({ f, color, neon: p[18] === "Neon", alpha: 1 - p[19] }); }
  const plate = [[-1, -1], [1, -1], [1, 1], [-1, 1]].map(([a, b]) => [a * (model.w / 2 + 1), -0.05, b * (model.d / 2 + 1)]);
  list.push({ f: plate, color: [96, 120, 78], alpha: 1 });
  let x0 = 1e9, x1 = -1e9, y0 = 1e9, y1 = -1e9;
  for (const e of list) { e.v = e.f.map(view); for (const [x, y] of e.v) { x0 = Math.min(x0, x); x1 = Math.max(x1, x); y0 = Math.min(y0, y); y1 = Math.max(y1, y); } }
  const k = Math.min((W - 24) / (x1 - x0), (H - 24) / (y1 - y0)), ox = W / 2 - k * (x0 + x1) / 2, oy = H / 2 + k * (y0 + y1) / 2;
  const tri = (e, a, b, c, shade) => {
    const P = [a, b, c].map(v => [ox + v[0] * k, oy - v[1] * k, v[2]]);
    const area = (P[1][0] - P[0][0]) * (P[2][1] - P[0][1]) - (P[2][0] - P[0][0]) * (P[1][1] - P[0][1]); if (Math.abs(area) < 1e-6) return;
    const lx = Math.max(0, Math.floor(Math.min(P[0][0], P[1][0], P[2][0]))), hx = Math.min(W - 1, Math.ceil(Math.max(P[0][0], P[1][0], P[2][0]))), ly = Math.max(0, Math.floor(Math.min(P[0][1], P[1][1], P[2][1]))), hy = Math.min(H - 1, Math.ceil(Math.max(P[0][1], P[1][1], P[2][1])));
    for (let y = ly; y <= hy; y++) for (let x = lx; x <= hx; x++) {
      const w0 = ((P[1][0] - x) * (P[2][1] - y) - (P[2][0] - x) * (P[1][1] - y)) / area, w1 = ((P[2][0] - x) * (P[0][1] - y) - (P[0][0] - x) * (P[2][1] - y)) / area, w2 = 1 - w0 - w1;
      if (w0 < -1e-4 || w1 < -1e-4 || w2 < -1e-4) continue;
      const z = w0 * P[0][2] + w1 * P[1][2] + w2 * P[2][2], i = y * W + x;
      if (z <= px[i] + 1e-4) continue;
      if (e.alpha > 0.99) px[i] = z;
      for (let n = 0; n < 3; n++) img[i * 3 + n] = img[i * 3 + n] * (1 - e.alpha) + Math.min(255, e.color[n] * shade) * e.alpha;
    }
  };
  list.sort((a, b) => b.alpha - a.alpha);
  for (const e of list) {
    const n = norm(cross(sub(e.f[1], e.f[0]), sub(e.f[2], e.f[0]))); let light = n.reduce((s, v, i) => s + v * SUN[i], 0);
    const toward = view(n)[2]; if (toward < 0) light = -light; // both winding directions are used
    const shade = e.neon ? 1.12 : 0.62 + 0.42 * Math.max(0, light);
    for (let i = 1; i + 1 < e.v.length; i++) tri(e, e.v[0], e.v[i], e.v[i + 1], shade);
  }
  return img;
}
const zlib = require("zlib");
function png(img, W, H) {
  const raw = Buffer.alloc((W * 3 + 1) * H); for (let y = 0; y < H; y++) for (let x = 0; x < W * 3; x++) raw[y * (W * 3 + 1) + 1 + x] = img[(y * W * 3) + x];
  const crcT = []; for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; crcT[n] = c >>> 0; }
  const crc = b => { let c = 0xffffffff; for (const v of b) c = crcT[(c ^ v) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
  const chunk = (t, d) => { const b = Buffer.concat([Buffer.from(t), d]), l = Buffer.alloc(4), e = Buffer.alloc(4); l.writeUInt32BE(d.length); e.writeUInt32BE(crc(b)); return Buffer.concat([l, b, e]); };
  const head = Buffer.alloc(13); head.writeUInt32BE(W, 0); head.writeUInt32BE(H, 4); head[8] = 8; head[9] = 2;
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk("IHDR", head), chunk("IDAT", zlib.deflateSync(raw)), chunk("IEND", Buffer.alloc(0))]);
}
const names = Object.keys(data), per = COLS * 4;
for (let s = 0; s * per < names.length; s++) {
  const part = names.slice(s * per, (s + 1) * per), rows = Math.ceil(part.length / COLS), W = COLS * CELL, H = rows * (CELL + 24);
  let svg = `<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="${W}" height="${H}"><rect width="100%" height="100%" fill="#15121f"/>`;
  part.forEach((name, i) => {
    const buffer = png(draw(data[name], CELL, CELL), CELL, CELL), x = i % COLS * CELL, y = (i / COLS | 0) * (CELL + 24);
    fs.writeFileSync(path.join(out, name + ".png"), buffer);
    svg += `<image x="${x}" y="${y}" width="${CELL}" height="${CELL}" xlink:href="data:image/png;base64,${buffer.toString("base64")}"/><text x="${x + 8}" y="${y + CELL + 17}" font-family="Arial" font-size="15" fill="#fff">${name} · ${data[name].parts.length} parts</text>`;
  });
  fs.writeFileSync(path.join(out, `sheet-${s + 1}.png`), new Resvg(svg + "</svg>", { font: { loadSystemFonts: false, fontFiles: ["C:/Windows/Fonts/arial.ttf"] } }).render().asPng());
}
console.log(names.length + " models drawn");
