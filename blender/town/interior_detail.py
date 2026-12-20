"""Interior detail pass for the town map: more furnishing in every place, and storage in every motel room.

Runs after poi_interiors.py (and the motel rebuild) and only ADDS objects, in a new collection per place:
    blender -b Town-Map-v3.blend      --python-exit-code 1 -P interior_detail.py -- town <out.blend>
    blender -b <Place>.blend          --python-exit-code 1 -P interior_detail.py -- place "<Place name>" <out.blend>
    blender -b Triple-T-Motel.blend   --python-exit-code 1 -P interior_detail.py -- place "Triple T Motel" <out.blend>

Every motel room gets a wardrobe (hanging space behind two doors + open shelves), an in-room safe on the bottom shelf
(its own object, "Room <n> safe", so the game can make it usable), a luggage bench, curtains, a rug, a bedside lamp,
wall art and a bathroom mirror, towel rail and shower screen. The lobby and back office get the same treatment.
The shops (Black Market, Tuning Shop, Brainrot Shop, Title Office, Entrance kiosk) get props that fill the empty
corners: ducts and cameras, card table, crates, tool chest, compressor, tyre changer, claw machine, giant mascot,
rugs, posters, clocks, bins, plants, credenza, bookshelf.

Same checks as poi_interiors.py: no inside-out meshes, no flickering faces, and every walking route (shops and each
motel room: door -> wardrobe -> bathroom) still clear at knee and chest height. The script fails if any check does.
"""
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import fix_town_map as ftm  # noqa: E402
import poi_interiors as pi  # noqa: E402
import motel_rebuild as mr  # noqa: E402  (layout only: make_rooms / at / floor_z)

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
sc = bpy.context.scene
Mesh, item, text, light, P, R90, FACE = pi.Mesh, pi.item, pi.text, pi.light, pi.P, pi.R90, pi.FACE_FRONT
TOWN_COLL = dict(pi.TOWN_COLL, **{"Triple T Motel": "LOC - Triple T Motel"})
DETAIL = "14 • Interior detail"

pi.PAL.update({
    "rug red": dict(rgb=(0.42, 0.06, 0.08), rough=1.0),
    "rug cream": dict(rgb=(0.75, 0.68, 0.55), rough=1.0),
    "rug teal": dict(rgb=(0.06, 0.3, 0.32), rough=1.0),
    "rug grey": dict(rgb=(0.22, 0.22, 0.24), rough=1.0),
    "rug pink": dict(rgb=(0.85, 0.3, 0.55), rough=1.0),
    "curtain": dict(rgb=(0.45, 0.12, 0.1), rough=0.95),
    "towel": dict(rgb=(0.95, 0.95, 0.92), rough=1.0),
    "mirror": dict(rgb=(0.85, 0.88, 0.9), rough=0.02, metal=1.0),
    "lamp shade": dict(rgb=(1.0, 0.85, 0.6), rough=0.8, emit=((1.0, 0.7, 0.4), 2.5)),
    "cash": dict(rgb=(0.25, 0.5, 0.22), rough=0.8),
    "cardboard": dict(rgb=(0.55, 0.4, 0.24), rough=0.95),
    "brass": dict(rgb=(0.8, 0.6, 0.25), rough=0.3, metal=1.0),
    "wardrobe": dict(rgb=(0.36, 0.22, 0.12), rough=0.5),
    "art warm": dict(rgb=(0.9, 0.5, 0.2), rough=0.7),
    "art sky": dict(rgb=(0.35, 0.6, 0.85), rough=0.7),
    "art sand": dict(rgb=(0.85, 0.72, 0.45), rough=0.7),
})


def log(*a):
    print("DETAIL", *a, flush=True)


# ------------------------------------------------------------------ small props (front = -y, origin = base / wall)
def crate(m, w=1.0, d=0.7, h=0.6, mat="light wood"):
    m.box(-w / 2, -d / 2, 0.0, w / 2, d / 2, h, m=mat)
    for z in (0.08, h - 0.12):                                   # slat bands proud of the faces
        m.box(-w / 2 - 0.01, -d / 2 - 0.01, z, w / 2 + 0.01, d / 2 + 0.01, z + 0.05, m="wood")


def camera(m):
    """Ceiling security camera; origin on the ceiling."""
    m.box(-0.03, -0.03, -0.18, 0.03, 0.03, -0.001, m="dark steel")
    m.box(-0.07, -0.22, -0.28, 0.07, 0.05, -0.17, m="white")
    m.cyl((0.0, -0.225, -0.225), 0.035, 0.02, axis="y", m="black", seg=10)
    m.box(0.035, -0.232, -0.195, 0.05, -0.226, -0.18, m="red lens")


def poster(m, w=0.6, h=0.85, field="art warm", band="black"):
    """Framed poster; origin at the wall, bottom centre; occupies y -0.025..0."""
    m.box(-w / 2, -0.02, 0.0, w / 2, 0.0, h, m="black")
    m.box(-w / 2 + 0.04, -0.025, 0.04, w / 2 - 0.04, -0.02, h - 0.04, m=field)
    m.box(-w / 2 + 0.08, -0.03, h * 0.62, w / 2 - 0.08, -0.025, h * 0.72, m=band)
    m.box(-w / 2 + 0.08, -0.03, h * 0.18, w / 2 - 0.2, -0.025, h * 0.24, m=band)


def clock(m):
    """Wall clock; origin at the wall centre."""
    m.cyl((0.0, -0.02, 0.0), 0.2, 0.04, axis="y", m="black", seg=20)
    m.cyl((0.0, -0.025, 0.0), 0.17, 0.04, axis="y", m="white", seg=20)
    m.box(-0.008, -0.05, 0.0, 0.008, -0.045, 0.13, m="black")
    m.box(0.0, -0.05, -0.008, 0.09, -0.045, 0.008, m="black")


def extinguisher(m):
    """Wall-hung fire extinguisher; origin at the wall, floor level."""
    m.box(-0.1, -0.04, 0.95, 0.1, 0.0, 1.0, m="dark steel")
    m.cyl((0.0, -0.12, 0.75), 0.08, 0.5, m="red", seg=14)
    m.cyl((0.0, -0.12, 1.04), 0.03, 0.08, m="black", seg=8)
    m.box(-0.015, -0.21, 0.6, 0.015, -0.19, 1.05, m="black")


def bin_(m, mat="dark steel"):
    m.cyl((0.0, 0.0, 0.225), 0.18, 0.45, m=mat, seg=16, r2=0.2)


def rug(m, w, d, field, border="rug cream"):
    """Rug centred on the origin; border slab with the field 1 mm up inside it (no shared faces)."""
    m.box(-w / 2, -d / 2, 0.0, w / 2, d / 2, 0.008, m=border)
    m.box(-w / 2 + 0.12, -d / 2 + 0.12, 0.001, w / 2 - 0.12, d / 2 - 0.12, 0.011, m=field)


def round_rug(m, r, field, border):
    m.cyl((0.0, 0.0, 0.004), r, 0.008, m=border, seg=32)
    m.cyl((0.0, 0.0, 0.0065), r - 0.15, 0.009, m=field, seg=32)


def stool(m, h=0.65):
    m.cyl((0.0, 0.0, h / 2), 0.03, h - 0.04, m="dark steel", seg=8)
    m.cyl((0.0, 0.0, 0.015), 0.16, 0.03, m="dark steel", seg=14)
    m.cyl((0.0, 0.0, h - 0.03), 0.2, 0.06, m="leather", seg=14)


def card_table(m):
    m.cyl((0.0, 0.0, 0.36), 0.08, 0.72, m="dark steel", seg=10)
    m.cyl((0.0, 0.0, 0.02), 0.4, 0.04, m="dark steel", seg=16)
    m.cyl((0.0, 0.0, 0.75), 0.74, 0.04, m="wood", seg=28)
    m.cyl((0.0, 0.0, 0.765), 0.68, 0.04, m="felt", seg=28)
    for i, (x, y) in enumerate(((-0.35, 0.1), (0.3, -0.25), (0.15, 0.35), (-0.1, -0.4))):
        for k in range(3 + i):
            m.cyl((x, y, 0.79 + k * 0.012), 0.025, 0.011, m=("red", "white", "blue", "gold")[(i + k) % 4], seg=10)
    for i in range(5):
        a = i * 0.6
        m.box(-0.04 + 0.1 * math.cos(a), -0.06 + 0.1 * math.sin(a), 0.786, 0.04 + 0.1 * math.cos(a),
              0.06 + 0.1 * math.sin(a), 0.788, m="white")


def cash_stacks(m):
    for i in range(3):
        for k in range(1 + i):
            m.box(-0.25 + i * 0.17, -0.08, k * 0.05, -0.1 + i * 0.17, 0.08, k * 0.05 + 0.045, m="cash")
    m.box(0.27, -0.12, 0.0, 0.47, 0.12, 0.16, m="dark steel")            # bill counter
    m.box(0.29, -0.125, 0.1, 0.45, -0.12, 0.14, m="screen green")


def tool_chest(m):
    m.box(-0.45, -0.25, 0.08, 0.45, 0.25, 1.0, m="red")
    for z in (0.25, 0.42, 0.56, 0.68, 0.78, 0.88):
        m.box(-0.42, -0.26, z - 0.01, 0.42, -0.25, z, m="dark steel")
        m.box(-0.15, -0.28, z - 0.06, 0.15, -0.26, z - 0.04, m="chrome")
    for x in (-0.38, 0.38):
        for y in (-0.2, 0.2):
            m.cyl((x, y, 0.04), 0.04, 0.08, m="rubber", seg=10)
    m.box(-0.47, -0.27, 1.0, 0.47, 0.27, 1.03, m="dark steel")
    m.box(-0.3, -0.1, 1.03, 0.0, 0.05, 1.08, m="chrome")               # wrench roll on top


def compressor(m):
    m.cyl((0.0, 0.0, 0.42), 0.25, 0.9, axis="x", m="red", seg=18)
    for x in (-0.3, 0.3):
        m.box(x - 0.03, -0.2, 0.0, x + 0.03, 0.2, 0.2, m="dark steel")
    m.box(-0.25, -0.15, 0.67, 0.15, 0.15, 0.92, m="gunmetal")
    m.cyl((0.28, -0.1, 0.78), 0.06, 0.02, axis="y", m="white", seg=12)


def oil_drum(m, mat="blue"):
    m.cyl((0.0, 0.0, 0.45), 0.29, 0.9, m=mat, seg=18)
    for z in (0.3, 0.6):
        m.cyl((0.0, 0.0, z), 0.3, 0.03, m="dark steel", seg=18)


def tyre_changer(m):
    m.box(-0.35, -0.35, 0.0, 0.35, 0.35, 0.55, m="red")
    m.box(0.2, 0.15, 0.5, 0.3, 0.3, 1.5, m="dark steel")
    m.box(-0.1, 0.18, 1.4, 0.3, 0.27, 1.48, m="dark steel")
    m.cyl((0.0, 0.0, 0.62), 0.3, 0.14, m="chrome", seg=20)
    m.cyl((0.0, 0.0, 0.62), 0.36, 0.12, m="rubber", seg=20)


def tool_board(m, w=2.6, h=1.0):
    """Pegboard with spanners and screwdrivers; origin at the wall, bottom centre."""
    m.box(-w / 2, -0.02, 0.0, w / 2, 0.0, h, m="pegboard")
    n = int(w / 0.12)
    for i in range(n):
        x = -w / 2 + 0.1 + i * (w - 0.2) / max(n - 1, 1)
        ln = 0.18 + 0.03 * (i % 5)
        m.box(x - 0.012, -0.035, h * 0.42, x + 0.012, -0.02, h * 0.42 + ln, m="chrome")
        m.box(x - 0.015, -0.035, h * 0.15, x + 0.015, -0.02, h * 0.38, m=("red", "yellow", "blue")[i % 3])


def claw_machine(m):
    m.box(-0.45, -0.45, 0.0, 0.45, 0.45, 0.85, m="pink")
    for x in (-0.45, 0.42):
        for y in (-0.45, 0.42):
            m.box(x, y, 0.85, x + 0.03, y + 0.03, 1.85, m="chrome")
    m.box(-0.42, -0.42, 0.86, 0.42, 0.42, 0.87, m="white")
    m.box(-0.42, -0.42, 0.87, 0.42, 0.42, 1.84, m="glass")
    m.box(-0.45, -0.45, 1.85, 0.45, 0.45, 2.1, m="neon pink")
    for i in range(6):
        m.blob((-0.25 + (i % 3) * 0.25, -0.1 + (i // 3) * 0.2, 0.97), 0.09,
               m=("shark blue", "yellow")[i % 2], scale=(1.3, 1, 1))
    m.box(-0.2, -0.47, 0.55, 0.2, -0.45, 0.8, m="black")
    m.cyl((0.1, -0.5, 0.72), 0.03, 0.08, m="red", seg=8)


def giant_shark(m):
    """Mascot statue on a round plinth, about 2 m tall; footprint 1.2 m."""
    m.cyl((0.0, 0.0, 0.15), 0.6, 0.3, m="white", seg=24)
    m.cyl((0.0, 0.0, 0.31), 0.62, 0.03, m="neon pink", seg=24)
    m.blob((0.0, 0.0, 1.05), 0.45, m="shark blue", scale=(0.95, 0.85, 1.6), sub=3)
    m.blob((0.0, -0.22, 0.95), 0.3, m="white", scale=(0.9, 0.6, 1.5), sub=2)
    m.box(-0.06, 0.1, 1.7, 0.06, 0.5, 2.05, m="shark blue")               # dorsal fin
    for x in (-0.18, 0.18):
        m.blob((x, -0.4, 1.55), 0.07, m="white")
        m.blob((x, -0.46, 1.55), 0.035, m="black")
    m.box(-0.2, -0.43, 1.3, 0.2, -0.4, 1.36, m="black")                   # grin
    for x in (-0.25, 0.25):                                                # sneakers
        m.box(x - 0.13, -0.3, 0.33, x + 0.13, 0.15, 0.48, m="white")


def hanging_plush(m, kind="shark", s=2.2):
    m.box(-0.005, -0.005, 0.5 * s, 0.005, 0.005, 1.4, m="steel")
    if kind == "shark":
        m.blob((0.0, 0.0, 0.25 * s), 0.12 * s, m="shark blue", scale=(1.5, 0.9, 0.95))
        m.blob((0.0, -0.09 * s, 0.22 * s), 0.08 * s, m="white", scale=(1.3, 0.4, 0.6))
        m.box(-0.03 * s, -0.02 * s, 0.33 * s, 0.05 * s, 0.02 * s, 0.45 * s, m="shark blue")
    else:
        m.blob((0.0, 0.0, 0.25 * s), 0.08 * s, m="yellow", scale=(0.85, 0.85, 2.0))


def beanbag(m, mat):
    m.blob((0.0, 0.0, 0.28), 0.42, m=mat, scale=(1.0, 1.0, 0.65), sub=2)


def credenza(m, w):
    m.box(-w / 2, -0.38, 0.05, w / 2, 0.0, 0.85, m="wood")
    m.box(-w / 2 + 0.03, -0.37, 0.0, w / 2 - 0.03, -0.03, 0.05, m="black")
    n = max(2, int(w / 0.8))
    for i in range(n):
        x = -w / 2 + (i + 0.5) * w / n
        m.box(x - w / n / 2 + 0.02, -0.385, 0.1, x - 0.01, -0.38, 0.8, m="light wood")
        m.box(x + 0.01, -0.385, 0.1, x + w / n / 2 - 0.02, -0.38, 0.8, m="light wood")
        m.box(x - 0.05, -0.4, 0.45, x - 0.02, -0.385, 0.55, m="brass")
        m.box(x + 0.02, -0.4, 0.45, x + 0.05, -0.385, 0.55, m="brass")


def bookshelf(m, w=1.8, h=2.0, d=0.32):
    m.box(-w / 2, -d, 0.0, -w / 2 + 0.03, 0.0, h, m="wood")
    m.box(w / 2 - 0.03, -d, 0.0, w / 2, 0.0, h, m="wood")
    m.box(-w / 2 + 0.03, -0.015, 0.0, w / 2 - 0.03, 0.0, h, m="wood")
    cols = ("red", "blue", "green", "paper", "black", "olive", "purple")
    for k, z in enumerate((0.05, 0.5, 0.95, 1.4, 1.85)):
        m.box(-w / 2 + 0.03, -d, z - 0.03, w / 2 - 0.03, -0.015, z, m="wood")
        if z > 1.8:
            continue
        x = -w / 2 + 0.06
        i = k
        while x < w / 2 - 0.12:
            bw = 0.035 + 0.02 * (i % 3)
            m.box(x, -d + 0.04, z + 0.001, x + bw, -0.03, z + 0.26 + 0.04 * (i % 4), m=cols[i % len(cols)])
            x += bw + 0.006
            i += 1


def flag(m, colours=("blue", "yellow", "red")):
    m.cyl((0.0, 0.0, 1.1), 0.02, 2.2, m="brass", seg=8)
    m.cyl((0.0, 0.0, 0.03), 0.18, 0.06, m="brass", seg=14)
    for i, c in enumerate(colours):
        m.box(0.03 + i * 0.25, -0.005, 1.35, 0.03 + (i + 1) * 0.25, 0.005, 2.1, m=c)


def brochure_rack(m):
    m.box(-0.3, -0.15, 0.0, 0.3, 0.15, 1.3, m="dark steel")
    for z in (0.5, 0.8, 1.1):
        for x in (-0.2, 0.0, 0.2):
            m.box(x - 0.08, -0.17, z, x + 0.08, -0.15, z + 0.22, m=("art sky", "art warm", "art sand")[int(z * 10) % 3])


def luggage_cart(m):
    m.box(-0.55, -0.3, 0.12, 0.55, 0.3, 0.16, m="brass")
    for x in (-0.53, 0.5):
        m.box(x, -0.03, 0.16, x + 0.03, 0.03, 1.8, m="brass")
    m.box(-0.55, -0.03, 1.77, 0.55, 0.03, 1.81, m="brass")
    for x in (-0.45, 0.45):
        for y in (-0.22, 0.22):
            m.cyl((x, y, 0.06), 0.06, 0.04, axis="x", m="rubber", seg=10)
    m.box(-0.4, -0.2, 0.16, 0.05, 0.2, 0.75, m="black")                  # suitcases
    m.box(0.1, -0.18, 0.16, 0.42, 0.18, 0.55, m="red")


def key_board(m):
    """Room-key board for 17 rooms; origin at the wall, bottom centre."""
    m.box(-0.6, -0.03, 0.0, 0.6, 0.0, 0.7, m="wood")
    for i in range(17):
        x = -0.5 + (i % 6) * 0.2
        z = 0.55 - (i // 6) * 0.2
        m.box(x - 0.006, -0.06, z, x + 0.006, -0.03, z + 0.012, m="brass")
        m.box(x - 0.025, -0.05, z - 0.11, x + 0.025, -0.04, z - 0.01, m=("red", "blue", "green")[i % 3])


def floor_lamp(m):
    m.cyl((0.0, 0.0, 0.02), 0.16, 0.04, m="brass", seg=14)
    m.cyl((0.0, 0.0, 0.8), 0.015, 1.5, m="brass", seg=8)
    m.cyl((0.0, 0.0, 1.6), 0.2, 0.28, m="lamp shade", seg=16, r2=0.14)


# ------------------------------------------------------------------ shops
def black_market(pl, c):
    LX, RX, FY, BY, FZ, CZ = -7.15, 10.35, 4.75, 11.25, 0.25, 4.12
    d = Mesh("Black Market detail", c)
    d.box(-6.8, 5.35, 3.6, 9.6, 5.85, 3.95, m="steel")                      # supply duct along the front
    for x in range(-6, 10, 2):
        d.box(x - 0.01, 5.59, 3.95, x + 0.01, 5.61, CZ, m="steel")
        d.box(x - 0.25, 5.4, 3.585, x + 0.25, 5.8, 3.605, m="dark steel")   # grilles
    d.box(LX + 0.005, 5.0, 3.7, LX + 0.03, 11.0, 3.74, m="neon purple")     # neon strip, left wall
    d.box(RX - 0.03, 5.0, 3.7, RX - 0.005, 9.2, 3.74, m="neon red")         # and right wall
    d.box(4.7, 9.4, FZ, 7.9, 10.2, FZ + 0.015, m="rubber")                 # anti-fatigue mat behind the counter
    d.box(-1.1, FY + 0.3, FZ, 4.1, FY + 1.1, FZ + 0.012, m="rug red")      # entrance runner
    d.finish()
    item("Card table", c, card_table, (-3.8, 9.35, FZ))
    for a in (45, 135, 225, 315):
        r = math.radians(a)
        item("Card table stool", c, stool, (-3.8 + 0.78 * math.cos(r), 9.35 + 0.78 * math.sin(r), FZ))
    item("Crate", c, crate, (8.1, 5.2, FZ))
    item("Crate", c, crate, (8.1, 5.2, FZ + 0.66), 0.3, w=0.8, d=0.55, h=0.45)
    item("Ammo crate", c, crate, (7.05, 5.15, FZ), w=0.8, d=0.5, h=0.45, mat="olive")
    item("Cash stacks", c, cash_stacks, (7.35, 8.95, FZ + 1.05))
    item("Bin", c, bin_, (4.25, 8.95, FZ))
    item("Fire extinguisher", c, extinguisher, (-1.75, FY + 0.005, FZ), FACE["+y"])
    for x, f in ((5.0, "art warm"), (6.2, "paper"), (7.4, "art sand")):
        item("Wanted poster", c, poster, (x, FY + 0.005, 1.4), FACE["+y"], w=0.55, h=0.75, field=f)
    text("FĂRĂ ÎNTREBĂRI", (6.2, FY + 0.05, 3.0), 0.18, "+y", "neon red", c)
    for x, y, rz in ((-6.9, 5.0, -2.3), (10.1, 5.0, 2.3), (-6.9, 11.0, -0.8), (4.2, 11.0, 0.8)):
        item("Security camera", c, camera, (x, y, CZ), rz)
    return dict(floor=FZ, routes=[
        [(1.5, 2.6), (1.5, 4.6), (1.5, 6.5), (-0.6, 7.0), (-0.6, 10.6), (-6.2, 10.6), (-6.2, 5.3)],
        [(1.5, 6.5), (6.0, 6.5), (9.0, 7.5), (8.4, 8.2), (8.4, 9.8), (6.0, 10.1), (8.4, 10.25), (9.3, 10.25)],
        [(-0.6, 9.0), (-2.6, 9.35)],
    ])


def tuning_shop(pl, c):
    RX, BY, FZ, CZ, WALL_IN = 10.25, 8.25, 0.17, 3.08, 2.12
    d = Mesh("Tuning Shop detail", c)
    d.box(-4.1, 6.75, FZ, -1.4, 8.15, FZ + 0.012, m="rug grey")             # lounge rug
    d.box(-3.98, 6.87, FZ + 0.001, -1.52, 8.03, FZ + 0.015, m="rug red")
    for x0 in (-10.1, 5.4):                                                  # checker strip at each counter
        for i in range(12):
            d.box(x0 + i * 0.4, 6.55, FZ, x0 + i * 0.4 + 0.2, 6.75, FZ + 0.01 + 0.001 * (i % 2),
                  m="white" if i % 2 else "black")
    d.finish()
    item("Tool chest", c, tool_chest, (3.7, 5.8, FZ))
    item("Air compressor", c, compressor, (-3.7, 5.85, FZ))
    item("Oil drum", c, oil_drum, (-3.9, 4.95, FZ), mat="blue")
    item("Bay tool board", c, tool_board, (2.55, 6.395, 1.3), w=2.5, h=1.0)
    item("Tyre changer", c, tyre_changer, (8.85, 3.4, FZ), FACE["-x"])
    item("Lounge plant", c, pi.plant, (-4.15, 7.95, FZ))
    item("Lounge clock", c, clock, (0.0, BY - 0.005, 2.0))
    for x, f in ((-9.3, "blueprint"), (-5.9, "art warm")):
        item("Parts poster", c, poster, (x, WALL_IN + 0.005, 1.2), FACE["+y"], w=0.7, h=0.95, field=f, band="neon red")
    for x in (-10.0, 10.0):
        item("Bin", c, bin_, (x, 8.0, FZ))
    for x, y, rz in ((-10.0, 2.4, -2.4), (10.0, 2.4, 2.4), (-0.6, 8.05, 0.0)):
        item("Security camera", c, camera, (x, y, CZ), rz)
    return dict(floor=FZ, routes=[
        [(-2.8, -3.0), (-2.8, 4.0), (-6.0, 4.0), (-6.0, 6.3), (-6.0, 6.7), (0.0, 6.7), (0.0, 5.0)],
        [(2.8, -3.0), (2.8, 4.0), (6.0, 4.0), (6.0, 6.3), (9.6, 6.3), (9.6, 7.9), (6.0, 7.9)],
    ])


def brainrot_shop(pl, c):
    FZ, CZ, BY, RX = 0.21, 4.08, 8.66, 8.68
    d = Mesh("Brainrot Shop detail", c)
    d.cyl((0.0, 5.0, FZ + 0.004), 1.8, 0.008, m="rug cream", seg=40)
    d.cyl((0.0, 5.0, FZ + 0.0065), 1.65, 0.009, m="rug pink", seg=40)
    d.box(-8.66, 2.6, 3.7, -8.635, 8.6, 3.74, m="neon cyan")
    d.box(RX - 0.025, 2.6, 3.7, RX - 0.005, 8.6, 3.74, m="neon pink")
    d.finish()
    item("Giant shark mascot", c, giant_shark, (-7.55, 3.35, FZ), 2.0)   # faces the door
    item("Claw machine", c, claw_machine, (8.0, 3.15, FZ), FACE["-x"])
    item("Beanbag", c, beanbag, (2.0, 5.35, FZ), mat="shark blue")
    item("Beanbag", c, beanbag, (3.0, 5.75, FZ), mat="pink")
    item("Plant", c, pi.plant, (-3.6, 8.2, FZ))
    item("Plant", c, pi.plant, (3.6, 8.2, FZ))
    item("Hanging shark", c, hanging_plush, (-2.0, 5.0, CZ - 1.4))
    item("Hanging banana", c, hanging_plush, (2.0, 4.2, CZ - 1.4), kind="banana")
    item("Hanging shark", c, hanging_plush, (5.5, 5.6, CZ - 1.4), 1.2)
    for x in (-8.0, -6.75):
        item("Fitting room stool", c, stool, (x, 8.2, FZ), h=0.45)
    item("Brainrot clock", c, clock, (-5.0, BY - 0.005, 3.0))
    for x, y, rz in ((-8.4, 8.4, -0.8), (8.4, 8.4, 0.8)):
        item("Security camera", c, camera, (x, y, CZ), rz)
    return dict(floor=FZ, routes=[
        [(0.0, 0.8), (0.0, 2.2), (0.0, 4.4), (0.0, 6.6), (-2.5, 6.6), (-2.5, 4.4), (-6.5, 4.4), (-6.4, 6.2),
         (-6.4, 7.8)],
        [(0.0, 4.4), (6.5, 4.4), (7.6, 6.6), (2.5, 6.6), (2.5, 8.0), (0.0, 8.0)],
        [(7.6, 6.6), (7.6, 8.1)],
    ])


def title_office(pl, c):
    LX, RX, BY, FZ, CZ = -12.55, 12.55, 7.96, 0.85, 4.12
    item("Credenza", c, credenza, (0.0, BY - 0.005, FZ), w=11.6)
    for x in (-6.9, 6.9):
        item("Flag", c, flag, (x, 7.4, FZ), colours=("blue", "yellow", "red"))
    item("Office clock", c, clock, (-9.6, BY - 0.005, 3.2))
    for y, f in ((1.6, "art sky"), (3.4, "art sand")):
        item("Framed picture", c, poster, (RX - 0.005, y, 2.0), FACE["-x"], w=1.0, h=0.7, field=f, band="olive")
    item("Notice board", c, poster, (LX + 0.005, 6.3, 1.5), FACE["+x"], w=1.4, h=0.9, field="light wood",
         band="paper")
    item("Brochure rack", c, brochure_rack, (-2.25, 0.62, FZ))
    for x in (4.2, 11.3):
        item("Bin", c, bin_, (x, 2.0, FZ))
    cl = Mesh("Counter clutter", c)
    for x in (-4.0, 0.0, 4.0):
        top = FZ + 1.1
        cl.box(x + 0.4, 5.15, top, x + 0.7, 5.4, top + 0.08, m="paper")            # paper tray
        cl.cyl((x - 0.55, 5.3, top + 0.04), 0.03, 0.08, m="black", seg=8)          # stamp
        cl.cyl((x - 0.55, 5.3, top + 0.09), 0.045, 0.02, m="red", seg=10)
        cl.cyl((x - 0.8, 5.5, top + 0.2), 0.012, 0.4, m="brass", seg=6)            # desk lamp
        cl.cyl((x - 0.8, 5.42, top + 0.42), 0.08, 0.1, m="lamp shade", seg=12, r2=0.05)
    cl.finish()
    item("Manager's bookshelf", c, bookshelf, (RX - 0.005, 6.9, FZ), FACE["-x"], w=1.6)
    item("Manager's rug", c, rug, (10.9, 6.4, FZ), w=2.4, d=1.6, field="rug red")
    for x in (10.5, 11.3):
        item("Guest chair", c, pi.office_chair, (x, 5.45, FZ), math.pi)
    item("Diploma", c, poster, (10.9, BY - 0.005, 2.0), w=0.5, h=0.4, field="paper", band="gold")
    for x, y, rz in ((-12.3, 0.7, -2.4), (12.3, 0.7, 2.4), (0.0, 7.7, 0.0)):
        item("Security camera", c, camera, (x, y, CZ), rz)
    return dict(floor=FZ, routes=[
        [(0.6, -1.2), (0.6, 0.5), (0.0, 1.2), (0.0, 4.4), (-6.5, 4.6), (-11.5, 4.6), (-11.5, 6.8), (-6.5, 6.75),
         (5.0, 6.75), (7.6, 6.75), (7.6, 4.3), (8.85, 4.3), (8.85, 5.2), (10.0, 5.4)],
        [(0.0, 4.4), (5.5, 3.4), (11.5, 3.4)],
    ])


def entrance(pl, c):
    LX, RX, FY, BY, FZ, CZ = 9.0, 15.1, -1.4, 1.4, 0.22, 3.55
    item("Crew rug", c, rug, (12.05, 0.0, FZ), w=3.6, d=1.4, field="rug teal", border="rug grey")
    for y, f in ((-0.4, "art sky"),):
        item("Crew poster", c, poster, (LX + 0.005, y, 1.3), FACE["+x"], w=0.9, h=1.1, field=f, band="neon cyan")
    item("Crew poster", c, poster, (RX - 0.005, 0.0, 1.3), FACE["-x"], w=0.9, h=1.1, field="art warm", band="neon cyan")
    item("Kiosk clock", c, clock, (12.05, FY + 0.005, 2.6), FACE["+y"])
    item("Bin", c, bin_, (14.85, -0.55, FZ))
    item("Security camera", c, camera, (14.85, 1.15, CZ), 0.8)
    return dict(floor=FZ, routes=[[(12.05, 2.8), (12.05, 1.5), (12.05, 0.2), (10.2, 0.2), (14.0, 0.2)]])


# ------------------------------------------------------------------ motel
def room_detail(r, c):
    """Wardrobe + safe + luggage bench on the side wall left of the door, curtains, rug, lamp, art, bathroom bits."""
    f0, W, D, T, CEIL = mr.floor_z(r["floor"]), r["W"], r["D"], mr.T, mr.CEIL
    back = D - T / 2
    side = T / 2                                       # inner face of the wall at u = 0
    m = Mesh(f"Room {r['num']} wardrobe", c)

    def B(mesh, u0, v0, z0, u1, v1, z1, mat):
        a, b = mr.at(r, u0, v0), mr.at(r, u1, v1)
        mesh.box(a.x, a.y, f0 + z0, b.x, b.y, f0 + z1, m=mat)

    # wardrobe: carcass 0.6 deep x 1.6 wide x 2.2 high, two doors over the hanging half, open shelves beside it
    u0, u1, v0, v1, H = side + 0.005, side + 0.6, 2.45, 4.05, 2.2
    vm = 3.45
    B(m, u0, v0, 0.0, u1, v0 + 0.03, H, "wardrobe")                    # end panels
    B(m, u0, v1 - 0.03, 0.0, u1, v1, H, "wardrobe")
    B(m, u0, vm - 0.015, 0.0, u1 - 0.02, vm + 0.015, H, "wardrobe")    # divider
    B(m, u0, v0 + 0.03, 0.0, u0 + 0.015, v1 - 0.03, H, "wardrobe")     # back panel
    B(m, u0, v0, H, u1, v1, H + 0.03, "wardrobe")                      # top
    B(m, u0 + 0.015, v0 + 0.03, 0.002, u1, v1 - 0.03, 0.08, "black")    # plinth
    B(m, u0 + 0.015, v0 + 0.03, 1.8, u1 - 0.02, vm - 0.015, 1.83, "wardrobe")   # hat shelf
    B(m, u0 + 0.25, v0 + 0.03, 1.7, u0 + 0.28, vm - 0.015, 1.73, "chrome")      # hanging rail (behind the doors)
    for k, (va, vb) in enumerate(((v0 + 0.03, 2.94), (2.96, vm - 0.015))):     # doors, a hair apart
        B(m, u1 - 0.02, va, 0.09, u1, vb, H - 0.01, "wardrobe")
        hv = vb - 0.08 if k == 0 else va + 0.08
        B(m, u1, hv - 0.015, 0.95, u1 + 0.025, hv + 0.015, 1.25, "brass")
    for z in (0.62, 1.12, 1.62):                                       # open shelves
        B(m, u0 + 0.015, vm + 0.015, z - 0.025, u1 - 0.01, v1 - 0.03, z, "wardrobe")
    for z in (0.62, 1.12):                                             # folded towels and spare blankets
        B(m, u0 + 0.1, vm + 0.08, z + 0.001, u1 - 0.12, v1 - 0.1, z + 0.12, "towel")
        B(m, u0 + 0.1, vm + 0.08, z + 0.121, u1 - 0.12, v1 - 0.1, z + 0.2, "curtain" if z > 1 else "towel")
    m.finish()

    # in-room safe on the bottom of the shelf side (own object so the game can open it)
    s = Mesh(f"Room {r['num']} safe", c)
    sv0, sv1 = vm + 0.06, v1 - 0.07
    B(s, u0 + 0.06, sv0, 0.081, u1 - 0.06, sv1, 0.47, "dark steel")
    B(s, u1 - 0.06, sv0 + 0.03, 0.11, u1 - 0.045, sv1 - 0.03, 0.44, "gunmetal")      # door
    B(s, u1 - 0.045, sv0 + 0.06, 0.3, u1 - 0.035, sv0 + 0.2, 0.41, "black")           # keypad
    B(s, u1 - 0.035, sv0 + 0.09, 0.39, u1 - 0.03, sv0 + 0.11, 0.4, "led green")
    B(s, u1 - 0.045, sv1 - 0.12, 0.2, u1 - 0.025, sv1 - 0.08, 0.3, "chrome")          # handle
    s.finish()

    # luggage bench + suitcase beside the wardrobe
    lb = Mesh(f"Room {r['num']} luggage bench", c)
    B(lb, side + 0.08, 4.2, 0.0, side + 0.55, 5.3, 0.4, "wardrobe")
    B(lb, side + 0.1, 4.3, 0.401, side + 0.5, 4.95, 0.65, "curtain" if r["num"] % 2 else "blue")
    lb.finish()

    # room textiles + lamp + art
    x = Mesh(f"Room {r['num']} decor", c)
    wu = r["win_u"]
    for ua, ub in ((wu - 1.05, wu - 0.86), (wu + 0.86, wu + 1.05)):        # curtains either side of the window
        B(x, ua, 0.17, 0.95, ub, 0.23, 2.3, "curtain")
    B(x, wu - 1.1, 0.19, 2.3, wu + 1.1, 0.21, 2.34, "brass")             # curtain rod
    B(x, 1.0, 3.25, 0.0, 3.0, 4.35, 0.01, "rug red")                    # bedside rug
    B(x, 1.1, 3.35, 0.001, 2.9, 4.25, 0.013, "rug cream")
    lamp = mr.at(r, 0.6, back - 0.22)
    x.cyl((lamp.x, lamp.y, f0 + 0.6), 0.06, 0.1, m="brass", seg=10)
    x.cyl((lamp.x, lamp.y, f0 + 0.75), 0.012, 0.2, m="brass", seg=6)
    x.cyl((lamp.x, lamp.y, f0 + 0.9), 0.13, 0.18, m="lamp shade", seg=14, r2=0.09)
    art_u = W - T / 2 - 0.005                                           # framed print on the wall opposite the door side
    B(x, art_u - 0.02, 1.9, 1.3, art_u, 3.1, 1.95, "black")
    B(x, art_u - 0.025, 1.95, 1.35, art_u - 0.02, 3.05, 1.9, ("art sky", "art warm", "art sand")[r["num"] % 3])
    B(x, art_u - 0.03, 2.0, 1.45, art_u - 0.025, 3.0, 1.55, "art sand" if r["num"] % 3 != 2 else "art sky")
    # bathroom: mirror over the sink, towel rail + towel, shower screen, shower head
    bu0, bv0 = W - T / 2 - 2.0, back - 2.5
    B(x, bu0 + 0.055, bv0 + 0.55, 1.15, bu0 + 0.075, bv0 + 1.15, 1.85, "mirror")
    tu = W - T / 2 - 0.005
    B(x, tu - 0.07, bv0 + 0.3, 1.1, tu, bv0 + 0.9, 1.13, "chrome")
    B(x, tu - 0.06, bv0 + 0.35, 0.65, tu - 0.03, bv0 + 0.85, 1.1, "towel")
    B(x, W - T / 2 - 0.95, back - 0.99, 0.1, W - T / 2 - 0.45, back - 0.97, 2.0, "glass")
    B(x, W - T / 2 - 0.5, back - 0.12, 1.9, W - T / 2 - 0.4, back - 0.005, 1.95, "chrome")
    x.finish()
    # walk: inside the door -> in front of the wardrobe -> bathroom doorway -> in the bathroom
    du = r["door_u"]
    return [[(du, 0.6), (du, 3.25), (0.95, 3.25)], [(du, 3.25), (bu0 + 0.75, 3.4), (bu0 + 0.75, bv0 - 0.4),
                                                    (bu0 + 0.75, bv0 + 0.6)]]


def motel(pl, c):
    rooms = mr.make_rooms()
    routes = []
    for r in rooms:
        rc = next((cc for cc in pl.root.children_recursive if cc.name == f"Room {r['num']}"), None)
        rc = rc or c
        for route in room_detail(r, rc):
            routes.append((mr.floor_z(r["floor"]), [tuple(mr.at(r, u, v))[:2] for u, v in route]))
    GF, LOBX, LOBY0, RY0, RY1 = mr.GF, mr.LOBX, mr.LOBY0, mr.RY0, mr.RY1
    lob = next((cc for cc in pl.root.children_recursive if cc.name == "Lobby"), c)
    d = Mesh("Lobby detail", lob)
    d.box(-3.85, 5.2, GF + 0.02, -1.5, 7.8, GF + 0.03, m="rug teal")            # rug under the sofa group
    d.box(-3.75, 5.3, GF + 0.021, -1.6, 7.7, GF + 0.034, m="rug cream")
    d.box(-1.3, 4.7, GF + 0.02, 1.3, 7.9, GF + 0.03, m="rug red")              # runner to the desk
    d.box(-1.4, 8.35, GF + 1.15, -1.1, 8.6, GF + 1.17, m="paper")              # guest book
    d.cyl((1.3, 8.5, GF + 1.13), 0.05, 0.05, m="brass", seg=12, r2=0.02)      # desk bell
    d.box(3.3, 9.0, GF + 0.02, 3.95, 9.9, GF + 0.92, m="wood")                 # coffee side table
    d.box(3.4, 9.15, GF + 0.92, 3.7, 9.45, GF + 1.3, m="black")
    d.box(3.39, 9.2, GF + 1.12, 3.395, 9.4, GF + 1.22, m="screen")
    d.finish()
    item("Key board", lob, key_board, (-2.4, RY0 - 0.1 - 0.005, GF + 1.3))
    item("Lobby clock", lob, clock, (2.4, RY0 - 0.1 - 0.005, GF + 2.3))
    item("Brochure rack", lob, brochure_rack, (3.55, 4.95, GF + 0.02), FACE["-x"])
    item("Luggage cart", lob, luggage_cart, (2.7, 9.6, GF + 0.02))
    item("Floor lamp", lob, floor_lamp, (-3.6, 8.1, GF + 0.02))
    item("Plant", lob, pi.plant, (-3.55, 9.95, GF + 0.02))
    # back office: manager's chair, filing cabinets, the motel safe, CCTV screen
    item("Office chair", lob, pi.office_chair, (0.0, 16.75, GF + 0.02), math.pi)
    item("Filing cabinets", lob, pi.filing_cabinets, (-2.7, RY1 - 0.1 - 0.005, GF + 0.02), n=3)
    item("Motel safe", lob, pi.safe, (3.35, 14.0, GF + 0.02), FACE["-x"])
    item("CCTV screen", lob, pi.tv, (3.9 - 0.005, 15.8, GF + 1.4), FACE["-x"], w=0.9, h=0.55)
    routes.append((GF, [(0.0, 3.5), (0.0, 5.0), (0.0, 7.6), (-2.6, 7.95), (-2.6, 9.6), (0.0, 9.9), (0.0, 11.5),
                        (0.0, 14.5), (2.4, 14.5)]))
    return dict(routes_z=routes)


BUILDERS = {"Black Market": black_market, "Tuning Shop": tuning_shop, "Brainrot Shop": brainrot_shop,
            "Title Office": title_office, "Entrance": entrance, "Triple T Motel": motel}


# ------------------------------------------------------------------ run + checks
def run(places, mode):
    before = set(o.name for o in bpy.data.objects)
    results = []
    for key in places:
        if mode == "town":
            root = bpy.data.collections[TOWN_COLL[key]]
            inst = next(o for o in sc.objects if o.type == "EMPTY" and o.instance_collection == root)
            M = inst.matrix_world.copy()
        else:
            root, M = sc.collection, Matrix()
        pl = pi.Place(key, root)
        old = [o for o in pl.objs() if o.name.startswith(("Room ", "Lobby detail")) and
               o.name.endswith((" wardrobe", " safe", " luggage bench", " decor", "Lobby detail"))]
        stale = bpy.data.collections.get(f"{DETAIL} ({key})")
        if old or stale:
            raise SystemExit(f"{key}: detail pass already applied to this file")
        res = BUILDERS[key](pl, pl.coll(DETAIL))
        results.append((key, res, M))
        log(key, "done")
    bpy.context.view_layer.update()
    ftm.fix_normals()
    ftm.fix_coplanar()
    ftm.fix_coplanar()
    bpy.context.view_layer.update()
    new = [o for o in bpy.data.objects if o.name not in before]
    left, _ = ftm.find_coplanar(ftm.placements())
    summary = dict(new_objects=len(new), safes=sum(o.name.endswith(" safe") for o in new),
                   wardrobes=sum(o.name.endswith(" wardrobe") for o in new),
                   inverted=len(pi.inverted(new)), self_flush=len(pi.self_flush(new)), flush=len(left), blocked=0)
    for key, res, M in results:
        legs = [(res["floor"], rt) for rt in res["routes"]] if "routes" in res else res["routes_z"]
        bad = []
        for floor, rt in legs:
            bad += pi.blocked_routes([rt], floor, M)
        summary["blocked"] += len(bad)
        for b in bad[:15]:
            log("   blocked", key, b)
    for n in (pi.inverted(new)[:5] + sorted(set(pi.self_flush(new)))[:25]):
        log("   offender:", n)
    log("CHECK", summary)
    return summary


def main():
    mode = ARGS[0]
    if mode == "place":
        places, out = [ARGS[1]], ARGS[2]
    elif mode == "town":
        places, out = list(BUILDERS), ARGS[1]
    else:
        raise SystemExit("usage: place <name> <out> | town <out>")
    summary = run(places, mode)
    bpy.ops.wm.save_as_mainfile(filepath=out, copy=False)
    log("saved", out)
    if any(summary[k] for k in ("inverted", "self_flush", "flush", "blocked")):
        raise SystemExit("INTERIOR DETAIL CHECK FAILED")


if __name__ == "__main__":
    main()
