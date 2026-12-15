# 2D top-down map of Skibidi Springs as the game builds it (MapBuilders.luau layout: islands, streets, landmarks,
# bridges, exits, stash vans). Writes harta_skibidi.svg. Coastlines are drawn approximately; streets/landmarks follow the code.
import math
SX, PX, NX, DX = -1000, -313, 295, 976           # island centre x (world, city frame); z = 0 is the boulevard
out = []
def a(s): out.append(s)
def blob(pts, fill, stroke="none", sw=0):
    d = "M" + " ".join("%.1f,%.1f" % p for p in pts) + "Z"
    a(f'<path d="{d}" fill="{fill}" stroke="{stroke}" stroke-width="{sw}" stroke-linejoin="round"/>')
def smooth(cx, cz, rx_w, rx_e, rz_n, rz_s, n=4.0, wob=0.0, seed=0):
    pts = []
    for k in range(160):
        t = k / 160 * math.tau
        c, s = math.cos(t), math.sin(t)
        rx = rx_e if c > 0 else rx_w
        rz = rz_s if s > 0 else rz_n
        w = 1 + wob * (math.sin(3 * t + seed) * 0.6 + math.sin(7 * t + seed * 2) * 0.4)
        pts.append((cx + rx * w * math.copysign(abs(c) ** (2 / n), c), cz + rz * w * math.copysign(abs(s) ** (2 / n), s)))
    return pts
def rect(x0, z0, x1, z1, fill, rx=0, extra=""):
    a(f'<rect x="{min(x0,x1):.1f}" y="{min(z0,z1):.1f}" width="{abs(x1-x0):.1f}" height="{abs(z1-z0):.1f}" rx="{rx}" fill="{fill}" {extra}/>')
def text(x, z, s, size, fill="#fff", weight=800, anchor="middle", stroke="#1d2433", sw=None):
    sw = sw if sw is not None else size * 0.18
    a(f'<text x="{x:.1f}" y="{z:.1f}" font-size="{size}" font-weight="{weight}" text-anchor="{anchor}" fill="{fill}" '
      f'stroke="{stroke}" stroke-width="{sw:.1f}" paint-order="stroke" font-family="Segoe UI, Arial, sans-serif" dominant-baseline="middle">{s}</text>')
ROAD, ASPH, DASH = 26, "#3d4150", "#f4f4f4"
def town(cx, cz, cols, rows, skip_rows=0):
    hx, hz = (cols * 100 + (cols + 1) * 26) / 2, (rows * 100 + (rows + 1) * 26) / 2
    top = cz - hz + skip_rows * 126
    rect(cx - hx, top, cx + hx, cz + hz, "#d9d3c7", 18)
    for i in range(cols):
        for j in range(skip_rows, rows):
            bx, bz = cx - hx + 26 + i * 126, cz - hz + 26 + j * 126
            rect(bx, bz, bx + 100, bz + 100, "#ece6da", 6)
    for k in range(cols + 1):
        x = cx - hx + 13 + k * 126
        rect(x - 13, top, x + 13, cz + hz, ASPH)
    for k in range(skip_rows, rows + 1):
        z = cz - hz + 13 + k * 126
        rect(cx - hx, z - 13, cx + hx, z + 13, ASPH)
    return hx, hz
def block(cx, cz, cols, rows, c, r):
    hx, hz = (cols * 100 + (cols + 1) * 26) / 2, (rows * 100 + (rows + 1) * 26) / 2
    return cx - hx + 26 + 50 + c * 126, cz - hz + 26 + 50 + r * 126
RISK = {"mic": "#5bd17a", "mediu": "#ffb340", "mare": "#ff4d6d", "politie": "#4d8bff", None: "#9aa3b5"}
def landmark(x, z, w, d, name, icon, risk, col):
    rect(x - w / 2, z - d / 2, x + w / 2, z + d / 2, col, 6, f'stroke="{RISK[risk]}" stroke-width="5"')
    text(x, z - 7, icon, 26, "#fff", 400, sw=0)
    text(x, z + 22, name, 12.5, "#fff", 800)
def park(x, z):
    rect(x - 46, z - 46, x + 46, z + 46, "#7cc35d", 10)
    for (ox, oz) in ((-24, -24), (24, -24), (-24, 24), (24, 24), (0, 0)):
        a(f'<circle cx="{x+ox}" cy="{z+oz}" r="11" fill="#4f9a3c"/>')
    text(x, z, "Parc", 13, "#fff")

W0, W1, Z0, Z1 = -1640, 1560, -900, 760
a(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{W0} {Z0} {W1-W0} {Z1-Z0}" width="{(W1-W0)*0.75:.0f}" height="{(Z1-Z0)*0.75:.0f}">')
a('<defs><pattern id="val" width="60" height="30" patternUnits="userSpaceOnUse"><path d="M0,15 q15,-8 30,0 t30,0" fill="none" stroke="#ffffff" stroke-opacity="0.12" stroke-width="2.5"/></pattern>'
  '<radialGradient id="adanc" cx="50%" cy="50%" r="70%"><stop offset="0" stop-color="#46b8d6"/><stop offset="1" stop-color="#1f7fa8"/></radialGradient></defs>')
rect(W0, Z0, W1, Z1, "url(#adanc)")
rect(W0, Z0, W1, Z1, "url(#val)")

# ---------------- islands (shallow water halo, sand, grass)
ISL = [
    (SX, -170, 330, 330, 620, 590, 3.0, 0.03, 1),     # Sunset: hill to the north, beach to the south
    (PX, 0, 227, 227, 335, 335, 4.0, 0.025, 2),
    (NX, 63, 249, 249, 280, 280, 4.0, 0.025, 3),
    (DX, -160, 302, 302, 520, 450, 4.0, 0.025, 4),
]
for (cx, cz, rw, re, rn, rs, n, wob, sd) in ISL:
    blob(smooth(cx, cz, rw + 40, re + 40, rn + 40, rs + 40, n, wob, sd), "#7fd3e0", "none")
for (cx, cz, rw, re, rn, rs, n, wob, sd) in ISL:
    blob(smooth(cx, cz, rw, re, rn, rs, n, wob, sd), "#f0d6a0", "#e4c387", 4)
for (cx, cz, rw, re, rn, rs, n, wob, sd) in ISL:
    if sd == 1:
        blob(smooth(cx, cz - 160, rw - 40, re - 40, rn - 220, 220, 2.6, wob, sd), "#86c665")
        blob(smooth(cx + 10, cz - 290, 210, 200, 200, 150, 2.2, 0.04, 5), "#74b556")       # the hill
        blob(smooth(cx + 5, cz - 330, 120, 110, 110, 90, 2.0, 0.05, 6), "#66a64a")
    else:
        blob(smooth(cx, cz, rw - 34, re - 34, rn - 34, rs - 34, n, wob, sd), "#86c665")
# Downtown port (north quay)
rect(DX - 212, -680, DX + 212, -560, "#b8bcc6", 8)
for k in range(6):
    rect(DX - 170 + k * 58, -650, DX - 130 + k * 58, -630, ["#e0573f", "#3f7fd0", "#f2b437", "#3fa36f", "#c75aa0", "#e0573f"][k], 2)
text(DX, -600, "⚓ Portul", 22, "#fff")

# ---------------- Sunset hill: villa road (serpentine), 7 villas
hill = [(SX - 173, -110), (SX - 196, -133), (SX - 236, -237), (SX - 215, -266), (SX - 185, -272), (SX + 185, -272),
        (SX + 215, -300), (SX + 200, -360), (SX + 120, -420), (SX + 40, -440), (SX, -455)]
d = "M" + " ".join("%.0f,%.0f" % p for p in hill)
a(f'<path d="{d}" fill="none" stroke="#c9c2b6" stroke-width="34" stroke-linejoin="round" stroke-linecap="round"/>')
a(f'<path d="{d}" fill="none" stroke="{ASPH}" stroke-width="26" stroke-linejoin="round" stroke-linecap="round"/>')
a(f'<path d="{d}" fill="none" stroke="{DASH}" stroke-width="2" stroke-dasharray="10 14"/>')
VILLAS = [("Aristocrat", -130, -334), ("Lavanda", 0, -334), ("Flamingo", 130, -334),
          ("Coral", -130, -211), ("Miramar", 0, -211), ("Orhideea", 130, -211)]
for (nm, vx, vz) in VILLAS:
    x, z = SX + vx, vz
    rect(x - 42, z - 36, x + 42, z + 36, "#a8d98c", 8, 'stroke="#ffffff" stroke-width="3"')
    rect(x - 24, z - 18, x + 24, z + 12, "#f6efe3", 4, 'stroke="#d0644f" stroke-width="5"')
    rect(x - 10, z + 16, x + 10, z + 28, "#4cc6e0", 3)
    text(x, z - 26, "Vila " + nm, 12, "#fff")
x, z = SX, -472
rect(x - 62, z - 52, x + 62, z + 52, "#a8d98c", 10, 'stroke="#ffd34d" stroke-width="4"')
rect(x - 34, z - 26, x + 34, z + 14, "#f6efe3", 4, 'stroke="#d0644f" stroke-width="6"')
rect(x + 16, z - 30, x + 30, z - 16, "#7d6c5c", 2)
text(x, z - 40, "👑 Vila Panorama", 15, "#ffe27a")
text(x, z + 32, "cameră secretă", 11, "#ffb3c1")
a(f'<circle cx="{SX + 10}" cy="-780" r="12" fill="#fff" stroke="#e0573f" stroke-width="6"/>')
text(SX + 10, -752, "Far", 13)

# ---------------- towns
town(SX, -126, 3, 6, skip_rows=3)
town(PX, 0, 2, 4)
town(NX, 63, 2, 3)
town(DX, -126, 3, 6)
park(*block(SX, -126, 3, 6, 1, 4))
LM = [  # island centre, cols, rows, (c, r), name, icon, risk, colour, w, d
    (SX, -126, 3, 6, (0, 3), "Hotel Grand Sunset", "🏨", "mediu", "#f0a98c", 64, 54),
    (SX, -126, 3, 6, (2, 3), "Hotel Coral", "🏨", "mediu", "#5fbfae", 50, 44),
    (SX, -126, 3, 6, (0, 4), "Bar Velvet", "🍷", "mediu", "#5a2d68", 50, 40),
    (SX, -126, 3, 6, (2, 4), "Armurerie Vest", "🔫", "mediu", "#7b7b70", 44, 36),
    (SX, -126, 3, 6, (0, 5), "Bijuterii Vest", "💎", "mare", "#5aa9c9", 46, 38),
    (SX, -126, 3, 6, (1, 5), "Boutique Flamingo", "👟", "mic", "#e98ea2", 44, 36),
    (SX, -126, 3, 6, (2, 5), "Bancomat Plajă", "🏧", "mic", "#b6a98f", 30, 26),
    (PX, 0, 2, 4, (0, 0), "Secția de Poliție", "👮", "politie", "#3f63b8", 70, 60),
    (PX, 0, 2, 4, (1, 0), "Muzeul Brainrot", "🖼️", "mare", "#b9a985", 76, 60),
    (PX, 0, 2, 4, (1, 2), "Spitalul Skibidi", "🏥", None, "#d65a5a", 64, 54),
    (PX, 0, 2, 4, (1, 3), "Farmacia Palm", "💊", "mic", "#3fa36f", 40, 32),
    (PX, 0, 2, 4, (0, 3), "Cafeneaua Civic", "☕", "mic", "#a87850", 40, 32),
    (NX, 63, 2, 3, (0, 0), "Mall-ul Neon", "🛍️", "mediu", "#3fb3a5", 88, 76),
    (NX, 63, 2, 3, (1, 0), "Electronice Neon", "📱", "mediu", "#5c7fd6", 50, 40),
    (NX, 63, 2, 3, (0, 2), "Cinema Retro", "🎬", "mic", "#e07a9a", 60, 48),
    (NX, 63, 2, 3, (1, 2), "Arcade Pixel", "🎮", "mic", "#6a4a9c", 44, 36),
    (DX, -126, 3, 6, (1, 0), "Banca Skibidi", "🏦", "mare", "#c9a23c", 76, 66),
    (DX, -126, 3, 6, (0, 1), "PC Master", "💻", "mediu", "#6c87b8", 46, 38),
    (DX, -126, 3, 6, (1, 2), "Farmacia Downtown", "💊", "mic", "#3fa36f", 40, 32),
    (DX, -126, 3, 6, (2, 2), "Armurerie Est", "🔫", "mediu", "#7b7b70", 46, 38),
    (DX, -126, 3, 6, (0, 3), "Minimarket 24/7", "🏪", "mic", "#4d9ad6", 44, 36),
    (DX, -126, 3, 6, (1, 3), "Moda Skibidi", "👔", "mediu", "#d08cc0", 48, 40),
    (DX, -126, 3, 6, (2, 3), "Bijuterii Est", "💎", "mare", "#5aa9c9", 50, 42),
    (DX, -126, 3, 6, (1, 4), "Bancomat Centru", "🏧", "mic", "#b6a98f", 30, 26),
    (DX, -126, 3, 6, (0, 5), "Benzinăria Sunset", "⛽", "mic", "#e08a40", 44, 34),
    (DX, -126, 3, 6, (2, 5), "Cafeneaua Port", "☕", "mic", "#a87850", 40, 32),
]
for (cx, cz, c_, r_, (c, r), nm, ic, rk, col, w, dd) in LM:
    x, z = block(cx, cz, c_, r_, c, r)
    landmark(x, z, max(w, 78), max(dd, 64), nm, ic, rk, col)
x, z = block(DX, -126, 3, 6, 2, 0)
rect(x - 44, z - 44, x + 44, z + 44, "#f2c14e", 4, 'stroke="#333" stroke-width="3" stroke-dasharray="10 8"')
text(x, z, "🏗️ Șantier", 13)
# boulevard name
text((SX + DX) / 2 - 300, -20, "", 1)

# ---------------- beach: promenade, pier + ferris wheel, umbrellas
rect(SX - 300, 268, SX + 300, 282, "#c98a5a", 6)
px = SX - 85
rect(px - 14, 282, px + 14, 590, "#b27a4f", 4)
rect(px - 34, 500, px + 34, 560, "#b27a4f", 6)
a(f'<circle cx="{px}" cy="530" r="26" fill="none" stroke="#ff6fa8" stroke-width="7"/>')
a(f'<circle cx="{px}" cy="530" r="5" fill="#ff6fa8"/>')
text(px, 610, "🎡 Roata + pontonul", 15)
import random
rng = random.Random(3)
for k in range(26):
    ux, uz = SX + rng.uniform(-280, 280), rng.uniform(320, 400)
    if abs(ux - px) < 30:
        continue
    a(f'<circle cx="{ux:.0f}" cy="{uz:.0f}" r="7" fill="{rng.choice(["#ff7f7f", "#ffd166", "#4cc9f0", "#f7a1c4"])}" stroke="#fff" stroke-width="2"/>')
text(SX + 120, 360, "🏖️ Plaja", 20)

# ---------------- bridges + exits
def bridge(p, q, w=26, col="#cfd3dc"):
    a(f'<line x1="{p[0]}" y1="{p[1]}" x2="{q[0]}" y2="{q[1]}" stroke="#6d7385" stroke-width="{w+10}" stroke-linecap="butt"/>')
    a(f'<line x1="{p[0]}" y1="{p[1]}" x2="{q[0]}" y2="{q[1]}" stroke="{ASPH}" stroke-width="{w}"/>')
    a(f'<line x1="{p[0]}" y1="{p[1]}" x2="{q[0]}" y2="{q[1]}" stroke="#ffd23c" stroke-width="2.5" stroke-dasharray="14 10"/>')
coast = {1: (SX - 330, SX + 330), 2: (PX - 227, PX + 227), 3: (NX - 249, NX + 249), 4: (DX - 302, DX + 302)}
for i in (1, 2, 3):
    bridge((coast[i][1] - 10, 0), (coast[i + 1][0] + 10, 0))
    mx = (coast[i][1] + coast[i + 1][0]) / 2
    a(f'<rect x="{mx-4}" y="-24" width="8" height="48" fill="#ff4fb0"/>')
nord = [(PX + 139, -126), (PX + 240, -126), (NX - 200, -330), (NX, -380), (NX + 200, -330), (DX - 302 - 40, -378), (DX - 202, -378)]
d = "M%.0f,%.0f C" % nord[0] + " ".join("%.0f,%.0f" % p for p in nord[1:4]) + " S" + " ".join("%.0f,%.0f" % p for p in nord[4:6]) + " L%.0f,%.0f" % nord[6]
a(f'<path d="{d}" fill="none" stroke="#6d7385" stroke-width="36"/><path d="{d}" fill="none" stroke="{ASPH}" stroke-width="26"/>'
  f'<path d="{d}" fill="none" stroke="{DASH}" stroke-width="2" stroke-dasharray="10 14"/>')
text(NX, -410, "Podul de Nord", 20, "#cfe3ff")
def exitb(p, q, name, lx, lz):
    bridge(p, q)
    a(f'<rect x="{q[0]-16}" y="{q[1]-16}" width="32" height="32" rx="4" fill="#2b5fd9" stroke="#fff" stroke-width="3"/>')
    text(q[0], q[1], "🚧", 18, sw=0)
    text(lx, lz, name, 18, "#cfe3ff")
exitb((SX - 320, 0), (SX - 560, 0), "Podul de Vest (ieșire)", SX - 450, -38)
exitb((DX + 292, 0), (DX + 540, 0), "Podul de Est (ieșire)", DX + 420, -38)
sx = SX + 63
rect(sx - 13, 282, sx + 13, 420, ASPH)
exitb((sx, 420), (sx, 660), "Podul de Sud (ieșire)", sx + 150, 640)
a(f'<circle cx="{SX-370}" cy="0" r="12" fill="#ffffff" fill-opacity="0.85" stroke="#ff4fb0" stroke-width="4"/>')
text(SX - 370, 34, "Spawn", 14)

# ---------------- stash vans
STASH = [(SX + 162, 285, "1 Parcarea plajei"), (SX + 65, -272, "2 Belvedere"), (PX + 120, -92, "3 Sub Podul de Nord"),
         (NX + 6, 232, "4 Aleea Neon"), (DX + 183, 162, "5 Docurile Downtown")]
for (x, z, nm) in STASH:
    a(f'<circle cx="{x}" cy="{z}" r="17" fill="#ffd23c" stroke="#1d2433" stroke-width="4"/>')
    text(x, z + 1, "🚐", 17, sw=0)
    text(x, z + (32 if nm[0] == "4" else -30), nm, 13, "#ffe27a")

# ---------------- island names, title, legend, north
for (x, z, nm) in ((SX, -610, "SUNSET BEACH"), (PX, -390, "PALM CIVIC"), (NX, -270, "NEON STRIP"), (DX, -720, "DOWNTOWN")):
    text(x, z, nm, 44, "#ffffff", 900, sw=9)
text(-40, 700, "Bulevardul Brainrot ⟶ traversează toate insulele (linia galbenă)", 18, "#ffe9a8")
text(W0 + 40, Z0 + 60, "SKIBIDI SPRINGS", 64, "#ff5fb4", 900, "start", sw=12)
text(W0 + 44, Z0 + 112, "harta orașului (din jocul din Roblox)", 22, "#ffffff", 700, "start")
lx, lz = W1 - 330, Z0 + 30
rect(lx, lz, lx + 300, lz + 290, "#1d2433", 14, 'fill-opacity="0.78"')
text(lx + 20, lz + 30, "Legendă", 22, "#fff", 800, "start", sw=0)
rows = [("#5bd17a", "jaf risc mic"), ("#ffb340", "jaf risc mediu"), ("#ff4d6d", "jaf risc mare"), ("#4d8bff", "poliția")]
for k, (c, t) in enumerate(rows):
    a(f'<rect x="{lx+20}" y="{lz+52+k*36}" width="26" height="22" rx="4" fill="none" stroke="{c}" stroke-width="5"/>')
    text(lx + 60, lz + 63 + k * 36, t, 17, "#fff", 600, "start", sw=0)
a(f'<circle cx="{lx+33}" cy="{lz+210}" r="12" fill="#ffd23c" stroke="#fff" stroke-width="2"/>')
text(lx + 60, lz + 210, "van ascunzătoare (stash)", 17, "#fff", 600, "start", sw=0)
text(lx + 33, lz + 248, "🚧", 18, sw=0)
text(lx + 60, lz + 248, "ieșire cu barieră poliție", 17, "#fff", 600, "start", sw=0)
nx_, nz_ = W1 - 80, Z1 - 120
a(f'<polygon points="{nx_},{nz_-50} {nx_+22},{nz_+20} {nx_},{nz_+8} {nx_-22},{nz_+20}" fill="#fff" stroke="#1d2433" stroke-width="3"/>')
text(nx_, nz_ + 48, "N", 26)
a("</svg>")
open("harta_skibidi.svg", "w", encoding="utf-8").write("\n".join(out))
print("ok")
