"""Skibidi Springs - city islands (no buildings yet), stylized look like the Triple T motel.
Run:  blender --background --python city.py -- [shot names...]
Units: 1 Blender unit = 1 Roblox stud. X = east, Y = north, Z = up. Sea level z = 0, town level z = 4.
Layout (west -> east along the boulevard at y = 0):
  A Sunset Beach  - wide south beach + promenade + pier, dunes stunt park (west), villa hill (north)
  B Palm Civic    - 3x3 grid around a central plaza, skate park block
  C Neon Strip    - 4x2 grid, elevated neon highway with a gap jump, underground car park
  D Downtown      - 4x3 grid, port with a container yard (stunts), construction site with ramps
Bridges: A-B stone arches, B-C cable-stayed, C-D suspension; exit bridges west, east and south.
Underground: metro tunnel under the boulevard with a station under every island.
"""
import bpy, bmesh, math, random, os, sys
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
rng = random.Random(2026)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


# ============================================================ materials
def lin(c):
    return tuple(((v / 255) / 12.92) if v / 255 <= 0.04045 else (((v / 255) + 0.055) / 1.055) ** 2.4 for v in c)


def mat(name, rgb, rough=0.7, emit=0.0, metal=0.0, trans=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    col = lin(rgb) + (1,)
    b.inputs["Base Color"].default_value = col
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if trans:
        b.inputs["Transmission Weight"].default_value = trans
    if emit:
        b.inputs["Emission Color"].default_value = col
        b.inputs["Emission Strength"].default_value = emit
    return m


M = dict(
    asphalt=mat("Asfalt", (78, 72, 82), 0.85), asphalt_neon=mat("AsfaltNeon", (58, 50, 74), 0.6),
    walk=mat("Trotuar", (236, 224, 204), 0.8), curb=mat("Bordura", (204, 192, 176), 0.7),
    lot=mat("Lot", (226, 206, 172), 0.9), plaza=mat("Piata", (240, 214, 186), 0.7),
    grass=mat("Iarba", (126, 186, 96), 0.95), grass2=mat("IarbaInchisa", (92, 160, 86), 0.95),
    sand=mat("Nisip", (244, 206, 156), 0.95), sand_wet=mat("NisipUd", (214, 170, 128), 0.8),
    seabed=mat("FundMare", (96, 170, 168), 0.9), seabed2=mat("FundAdanc", (40, 98, 128), 0.9),
    rock=mat("Stanca", (214, 128, 96), 0.9), rock2=mat("StancaInchisa", (170, 96, 80), 0.9),
    water=mat("Apa", (30, 150, 180), 0.05, trans=0.35),
    line=mat("Marcaj", (250, 246, 236), 0.6), line_y=mat("MarcajGalben", (252, 200, 60), 0.6),
    concrete=mat("Beton", (214, 204, 192), 0.8), stone=mat("PiatraPod", (232, 196, 160), 0.85),
    teal=mat("Turcoaz", (62, 143, 147), 0.5), teal_d=mat("TurcoazInchis", (28, 88, 94), 0.5),
    coral=mat("Coral", (238, 118, 104), 0.6), mustard=mat("Mustar", (238, 170, 66), 0.6),
    cream=mat("Crem", (246, 232, 206), 0.6), metal=mat("MetalInchis", (40, 44, 52), 0.4, metal=0.6),
    wood=mat("LemnPod", (170, 112, 70), 0.8), red=mat("RosuBariera", (220, 50, 60), 0.5),
    trunk=mat("Trunchi", (150, 104, 70), 0.9), frond=mat("FrunzaPalmier", (84, 170, 90), 0.8),
    leaf=mat("Coroana", (104, 176, 92), 0.85), leaf2=mat("CoroanaRosiatica", (224, 120, 110), 0.85),
    flower=mat("Flori", (250, 150, 190), 0.8), bush=mat("Tufis", (70, 140, 82), 0.85),
    lamp=mat("Bec", (255, 236, 190), 0.3, emit=6.0), neon_p=mat("NeonRoz", (255, 70, 170), 0.3, emit=8.0),
    neon_c=mat("NeonCyan", (40, 220, 255), 0.3, emit=8.0), tunnel=mat("Tunel", (196, 188, 180), 0.8),
    tile=mat("FaiantaMetrou", (120, 196, 186), 0.4), rail=mat("Sina", (90, 90, 100), 0.4, metal=0.7),
    container=[mat("Container1", (220, 80, 70), 0.6), mat("Container2", (62, 143, 147), 0.6),
               mat("Container3", (238, 170, 66), 0.6), mat("Container4", (90, 120, 200), 0.6)],
    ramp=mat("Rampa", (250, 200, 60), 0.6), ramp2=mat("RampaDungi", (40, 40, 48), 0.6),
    skate=mat("Skatepark", (200, 206, 214), 0.5),
)

# ============================================================ geometry buckets: one bmesh per (group, material)
BUCKETS = {}


def bm(group, m):
    key = (group, m.name)
    if key not in BUCKETS:
        BUCKETS[key] = (bmesh.new(), m, group)
    return BUCKETS[key][0]


def prism(group, m, pts, z0, z1, smooth=False):
    """Extrude a 2D polygon (counter-clockwise) from z0 to z1."""
    b = bm(group, m)
    lo = [b.verts.new((p[0], p[1], z0)) for p in pts]
    hi = [b.verts.new((p[0], p[1], z1)) for p in pts]
    b.faces.new(hi)
    b.faces.new(list(reversed(lo)))
    n = len(pts)
    for i in range(n):
        j = (i + 1) % n
        b.faces.new((lo[i], lo[j], hi[j], hi[i])).smooth = smooth


def box(group, m, cx, cy, cz, sx, sy, sz, rot=0.0):
    c, s = math.cos(rot), math.sin(rot)
    pts = [(cx + c * x - s * y, cy + s * x + c * y) for x, y in ((-sx / 2, -sy / 2), (sx / 2, -sy / 2), (sx / 2, sy / 2), (-sx / 2, sy / 2))]
    prism(group, m, pts, cz - sz / 2, cz + sz / 2)


def cyl(group, m, cx, cy, z0, z1, r, r2=None, segs=12, smooth=True):
    b = bm(group, m)
    r2 = r if r2 is None else r2
    angs = [2 * math.pi * i / segs for i in range(segs)]
    lo = [b.verts.new((cx + r * math.cos(a), cy + r * math.sin(a), z0)) for a in angs]
    hi = [b.verts.new((cx + r2 * math.cos(a), cy + r2 * math.sin(a), z1)) for a in angs]
    b.faces.new(hi)
    b.faces.new(list(reversed(lo)))
    for i in range(segs):
        j = (i + 1) % segs
        b.faces.new((lo[i], lo[j], hi[j], hi[i])).smooth = smooth


def blob(group, m, cx, cy, cz, rx, ry, rz, subdiv=2):
    """Soft stylized blob (tree crown, bush, rock, dune)."""
    b = bm(group, m)
    tmp = bmesh.new()
    bmesh.ops.create_icosphere(tmp, subdivisions=subdiv, radius=1.0)
    vm = {}
    for v in tmp.verts:
        j = 1 + 0.12 * math.sin(v.co.x * 5.1 + cx) * math.cos(v.co.y * 4.3 + cy)
        vm[v] = b.verts.new((cx + v.co.x * rx * j, cy + v.co.y * ry * j, cz + v.co.z * rz * j))
    for f in tmp.faces:
        b.faces.new([vm[v] for v in f.verts]).smooth = True
    tmp.free()


def tube(group, m, pts3, r, segs=8, smooth=True):
    """Round tube along a 3D polyline (cables, rails, palm trunks, fronds)."""
    b = bm(group, m)
    rings = []
    for i, p in enumerate(pts3):
        p = Vector(p)
        d = (Vector(pts3[min(i + 1, len(pts3) - 1)]) - Vector(pts3[max(i - 1, 0)])).normalized()
        a = d.cross(Vector((0, 0, 1)))
        if a.length < 1e-4:
            a = Vector((1, 0, 0))
        a.normalize()
        bb = d.cross(a).normalized()
        rr = r[i] if isinstance(r, (list, tuple)) else r
        rings.append([b.verts.new(p + (a * math.cos(t) + bb * math.sin(t)) * rr) for t in (2 * math.pi * k / segs for k in range(segs))])
    for i in range(len(rings) - 1):
        for k in range(segs):
            l = (k + 1) % segs
            b.faces.new((rings[i][k], rings[i][l], rings[i + 1][l], rings[i + 1][k])).smooth = smooth


def rrect(cx, cy, w, h, r, seg=5):
    """Rounded rectangle outline, counter-clockwise."""
    r = max(0.01, min(r, w / 2 - 0.01, h / 2 - 0.01))
    pts = []
    for qx, qy, a0 in ((1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)):
        ox, oy = cx + qx * (w / 2 - r), cy + qy * (h / 2 - r)
        for k in range(seg + 1):
            a = math.radians(a0 + 90 * k / seg)
            pts.append((ox + r * math.cos(a), oy + r * math.sin(a)))
    return pts


def ring_prism(group, m, outer, inner, z0, z1):
    """Band between two closed polygons with the same vertex count (curbs, walls)."""
    b = bm(group, m)
    n = len(outer)
    oL = [b.verts.new((p[0], p[1], z0)) for p in outer]
    oH = [b.verts.new((p[0], p[1], z1)) for p in outer]
    iL = [b.verts.new((p[0], p[1], z0)) for p in inner]
    iH = [b.verts.new((p[0], p[1], z1)) for p in inner]
    for i in range(n):
        j = (i + 1) % n
        b.faces.new((oH[i], oH[j], iH[j], iH[i]))
        b.faces.new((oL[i], oL[j], oH[j], oH[i]))
        b.faces.new((iL[j], iL[i], iH[i], iH[j]))


def strip(group, m, pts, width, z0, z1, zfun=None):
    """Ribbon of `width` along a 2D polyline, from z0 to z1 (zfun(t) lifts it, t = 0..1 along the line)."""
    b = bm(group, m)
    L = [0.0]
    for i in range(1, len(pts)):
        L.append(L[-1] + math.dist(pts[i - 1], pts[i]))
    left, right = [], []
    for i, p in enumerate(pts):
        a = Vector(pts[max(i - 1, 0)]); c = Vector(pts[min(i + 1, len(pts) - 1)])
        d = (c - a).normalized()
        nrm = Vector((-d.y, d.x))
        dz = zfun(L[i] / L[-1]) if zfun else 0.0
        for side, lst in ((1, left), (-1, right)):
            q = Vector(p) + nrm * side * width / 2
            lst.append((b.verts.new((q.x, q.y, z0 + dz)), b.verts.new((q.x, q.y, z1 + dz))))
    for i in range(len(pts) - 1):
        (l0b, l0t), (l1b, l1t) = left[i], left[i + 1]
        (r0b, r0t), (r1b, r1t) = right[i], right[i + 1]
        b.faces.new((r0t, r1t, l1t, l0t))
        b.faces.new((l0b, l1b, r1b, r0b))
        b.faces.new((l0t, l1t, l1b, l0b))
        b.faces.new((r0b, r1b, r1t, r0t))
    for (lb, lt), (rb, rt) in ((left[0], right[0]), (left[-1], right[-1])):
        b.faces.new((lb, rb, rt, lt))


def wedge(group, m, cx, cy, z0, length, width, height, rot):
    """Ramp: rises along its local +x from 0 to height."""
    c, s = math.cos(rot), math.sin(rot)

    def P(x, y, z):
        return (cx + c * x - s * y, cy + s * x + c * y, z0 + z)
    b = bm(group, m)
    v = [b.verts.new(P(x, y, z)) for x, y, z in ((-length / 2, -width / 2, 0), (length / 2, -width / 2, 0), (length / 2, width / 2, 0),
                                                 (-length / 2, width / 2, 0), (length / 2, -width / 2, height), (length / 2, width / 2, height))]
    for f in ((v[0], v[1], v[4]), (v[3], v[5], v[2]), (v[0], v[4], v[5], v[3]), (v[1], v[2], v[5], v[4]), (v[0], v[3], v[2], v[1])):
        b.faces.new(f)


def along(pts, t):
    L = [0.0]
    for i in range(1, len(pts)):
        L.append(L[-1] + math.dist(pts[i - 1], pts[i]))
    s = t * L[-1]
    for i in range(1, len(pts)):
        if s <= L[i] or i == len(pts) - 1:
            f = (s - L[i - 1]) / max(L[i] - L[i - 1], 1e-6)
            a, b = pts[i - 1], pts[i]
            return (a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f), (b[0] - a[0], b[1] - a[1])
    return pts[-1], (1, 0)


def offset_line(pts, d):
    out = []
    for i, p in enumerate(pts):
        a = Vector(pts[max(i - 1, 0)]); c = Vector(pts[min(i + 1, len(pts) - 1)])
        dd = (c - a).normalized()
        out.append((p[0] - dd.y * d, p[1] + dd.x * d))
    return out


# ============================================================ islands
TOWN = 4.0          # town ground level
BLOCK, ROAD = 90, 28
STEP = BLOCK + ROAD
WALK = 8            # sidewalk band inside each block


def coast_fn(isl):
    rx, ry, n, waves = isl["rx"], isl["ry"], isl["n"], isl["waves"]

    def r(theta):
        c, s = abs(math.cos(theta)), abs(math.sin(theta))
        base = (c ** n / rx ** n + s ** n / ry ** n) ** (-1 / n)
        return base * (1 + sum(a * math.sin(k * theta + ph) for k, a, ph in waves))
    return r


def inside(isl, x, y, margin=0.0):
    t = math.atan2(y - isl["c"][1], x - isl["c"][0])
    return math.hypot(x - isl["c"][0], y - isl["c"][1]) < isl["r"](t) - margin


def smooth_range(t, a0, a1, w=0.35):
    """1 inside the angle range [a0, a1] (radians), fading over w at both ends, else 0."""
    def d(a, b):
        return (a - b + math.pi) % (2 * math.pi) - math.pi
    if d(t, a0) >= 0 and d(a1, t) >= 0:
        return min(1.0, min(abs(d(t, a0)), abs(d(t, a1))) / w)
    return 0.0


ISL = [
    dict(name="SunsetBeach", c=(-1150, 100), rx=350, ry=340, n=2.3, waves=[(3, 0.05, 0.4), (5, 0.035, 1.3), (8, 0.015, 0.2)],
         grid=dict(cols=3, rows=2, x=-1130, y0=-14), cliff=[(1.9, 2.9)], beach=[(-2.6, -0.5)], pal="beach"),
    dict(name="PalmCivic", c=(-360, 59), rx=300, ry=300, n=2.6, waves=[(3, 0.04, 2.0), (6, 0.03, 0.7)],
         grid=dict(cols=3, rows=3, x=-360, y0=-132), cliff=[(0.4, 1.3)], beach=[(-2.4, -1.2)], pal="civic"),
    dict(name="NeonStrip", c=(400, 0), rx=340, ry=225, n=2.8, waves=[(2, 0.03, 0.3), (5, 0.03, 2.2)],
         grid=dict(cols=4, rows=2, x=400, y0=-132), cliff=[(2.6, 3.1)], beach=[(-1.9, -1.0)], pal="neon"),
    dict(name="Downtown", c=(1260, 70), rx=370, ry=320, n=3.0, waves=[(3, 0.03, 1.1), (7, 0.015, 0.5)],
         grid=dict(cols=4, rows=3, x=1260, y0=-132), cliff=[(1.05, 2.1)], quay=True, beach=[(-1.4, -0.4)], pal="downtown"),
]
for isl in ISL:
    isl["r"] = coast_fn(isl)
    g = isl["grid"]
    g["W"] = g["cols"] * BLOCK + (g["cols"] + 1) * ROAD
    g["H"] = g["rows"] * BLOCK + (g["rows"] + 1) * ROAD
    g["x0"] = g["x"] - g["W"] / 2
    g["xr"] = [g["x0"] + ROAD / 2 + k * STEP for k in range(g["cols"] + 1)]   # road centre lines (x)
    g["yr"] = [g["y0"] + ROAD / 2 + k * STEP for k in range(g["rows"] + 1)]   # road centre lines (y)
    g["y1"] = g["y0"] + g["H"]
    for x in (g["x0"], g["x0"] + g["W"]):
        for y in (g["y0"], g["y1"]):
            if not inside(isl, x, y, 30):
                print("WARN grid corner near/outside coast", isl["name"], x, y)

# coast profiles: (offset from the coast line, height); outward > 0
NORMAL = [(170, -34), (70, -12), (16, -1.4), (0, 0.5), (-18, 1.8), (-38, 3.4), (-50, TOWN)]
CLIFF = [(70, -34), (18, -16), (3, -5), (0, -1.2), (-0.6, 2.6), (-3, 3.8), (-9, TOWN)]
BEACHW = [(200, -34), (90, -12), (30, -1.6), (0, 0.4), (-40, 1.5), (-80, 3.2), (-96, TOWN)]
QUAY = [(40, -34), (6, -20), (0.5, -8), (0, -1.0), (0, 3.6), (-1, 3.95), (-3, TOWN)]
BAND_MAT = [("seabed2", "seabed2"), ("seabed", "rock2"), ("sand_wet", "rock"), ("sand", "rock"), ("sand", "rock"), ("grass", "grass")]


def weights(isl, t):
    kc = max((smooth_range(t, a, b_) for a, b_ in isl["cliff"]), default=0)
    kb = max((smooth_range(t, a, b_) for a, b_ in isl["beach"]), default=0)
    kq = kc if isl.get("quay") else 0.0
    if kq:
        kc = 0.0
    return max(0.0, 1 - kc - kb - kq), kc, kb, kq


def flat_off(isl, t):
    """How far inside the coast line the flat town level starts at angle t."""
    kn, kc, kb, kq = weights(isl, t)
    return NORMAL[-1][0] * kn + CLIFF[-1][0] * kc + BEACHW[-1][0] * kb + QUAY[-1][0] * kq


def ground_z(isl, x, y):
    t = math.atan2(y - isl["c"][1], x - isl["c"][0])
    off = math.hypot(x - isl["c"][0], y - isl["c"][1]) - isl["r"](t)
    kn, kc, kb, kq = weights(isl, t)
    prof = [(NORMAL[j][0] * kn + CLIFF[j][0] * kc + BEACHW[j][0] * kb + QUAY[j][0] * kq,
             NORMAL[j][1] * kn + CLIFF[j][1] * kc + BEACHW[j][1] * kb + QUAY[j][1] * kq) for j in range(len(NORMAL))]
    if off <= prof[-1][0]:
        return TOWN
    for j in range(len(prof) - 1):
        (o0, z0), (o1, z1) = prof[j], prof[j + 1]
        if o1 <= off <= o0:
            return z1 + (z0 - z1) * (off - o1) / max(o0 - o1, 1e-6)
    return prof[0][1]


def build_island(isl):
    G = "Teren_" + isl["name"]
    N = 220
    cx, cy = isl["c"]
    rings, kinds = [], []
    for i in range(N):
        t = 2 * math.pi * i / N - math.pi
        rc = isl["r"](t)
        kn, kc, kb, kq = weights(isl, t)
        row = []
        for j in range(len(NORMAL)):
            dr = NORMAL[j][0] * kn + CLIFF[j][0] * kc + BEACHW[j][0] * kb + QUAY[j][0] * kq
            z = NORMAL[j][1] * kn + CLIFF[j][1] * kc + BEACHW[j][1] * kb + QUAY[j][1] * kq
            rr = rc + dr
            row.append((cx + rr * math.cos(t), cy + rr * math.sin(t), z))
        rings.append(row)
        kinds.append(1 if (kc > 0.5 or kq > 0.5) else 0)
    for j in range(len(NORMAL) - 1):
        for i in range(N):
            k = (i + 1) % N
            mname = BAND_MAT[j][kinds[i]]
            if isl.get("quay") and kinds[i] and j in (2, 3, 4):
                mname = "concrete"
            b = bm(G, M[mname])
            b.faces.new([b.verts.new(rings[i][j]), b.verts.new(rings[k][j]), b.verts.new(rings[k][j + 1]), b.verts.new(rings[i][j + 1])])
    b = bm(G, M["grass"])
    b.faces.new([b.verts.new(rings[i][-1]) for i in range(N)])


# ============================================================ props
def palm(x, y, z, h=None, G="Vegetatie"):
    h = h or rng.uniform(16, 24)
    lean = rng.uniform(0, 2 * math.pi)
    lx, ly = math.cos(lean) * h * 0.18, math.sin(lean) * h * 0.18
    pts = [(x + lx * (t * t), y + ly * (t * t), z + h * t) for t in (i / 6 for i in range(7))]
    tube(G, M["trunk"], pts, [0.9 - 0.4 * i / 6 for i in range(7)], segs=7)
    top = Vector(pts[-1])
    for k in range(7):
        a = 2 * math.pi * k / 7 + rng.uniform(-0.2, 0.2)
        d = Vector((math.cos(a), math.sin(a), 0))
        fr = [top + d * (s * 7) + Vector((0, 0, 1.2 * math.sin(s * 2.4) - s * s * 2.6)) for s in (i / 5 for i in range(6))]
        tube(G, M["frond"], [tuple(p) for p in fr], [0.25, 0.9, 1.1, 0.9, 0.6, 0.15], segs=4)
    blob(G, M["trunk"], top.x, top.y, top.z, 1.1, 1.1, 1.0, 1)


def round_tree(x, y, z, G="Vegetatie", red=False):
    h = rng.uniform(7, 10)
    cyl(G, M["trunk"], x, y, z, z + h, 0.7, 0.5, segs=7)
    r = rng.uniform(5, 7)
    crown = M["leaf2" if red else "leaf"]
    blob(G, crown, x, y, z + h + r * 0.6, r, r, r * 0.85)
    blob(G, crown, x + r * 0.5, y - r * 0.3, z + h + r * 0.2, r * 0.6, r * 0.6, r * 0.55, 1)


def tree(pal, x, y, z):
    if pal in ("beach", "neon"):
        palm(x, y, z, rng.uniform(14, 20))
    elif pal == "civic":
        round_tree(x, y, z, red=rng.random() < 0.25)
    elif rng.random() < 0.6:
        round_tree(x, y, z)
    else:
        palm(x, y, z)
    blob("Vegetatie", M["bush"], x, y, z + 0.6, 2.2, 2.2, 1.0, 1)


def bush(x, y, z, s=1.0, flowers=False):
    blob("Vegetatie", M["bush"], x, y, z + 1.2 * s, 3 * s, 2.6 * s, 1.8 * s, 1)
    if flowers:
        for _ in range(4):
            blob("Vegetatie", M["flower"], x + rng.uniform(-2, 2) * s, y + rng.uniform(-2, 2) * s, z + 2.6 * s, 0.7, 0.7, 0.5, 0)


def lamp(x, y, z, face, neon=False, G="Mobilier"):
    """Teal street lamp, the arm points to the road side `face` (n/s/e/w)."""
    cyl(G, M["teal_d"], x, y, z, z + 0.6, 0.7, 0.55, 8)
    cyl(G, M["teal_d"], x, y, z, z + 14, 0.32, 0.26, 8)
    dx, dy = {"n": (0, 1), "s": (0, -1), "e": (1, 0), "w": (-1, 0)}[face]
    tube(G, M["teal_d"], [(x, y, z + 13.5), (x + dx * 1.5, y + dy * 1.5, z + 14.6), (x + dx * 3.2, y + dy * 3.2, z + 14.6)], 0.22, 6)
    cyl(G, M["teal_d"], x + dx * 3.4, y + dy * 3.4, z + 13.9, z + 14.8, 1.1, 0.4, 8)
    cyl(G, M["neon_p"] if neon else M["lamp"], x + dx * 3.4, y + dy * 3.4, z + 13.7, z + 13.95, 0.9, 1.0, 8)


def bench(x, y, z, rot):
    G = "Mobilier"
    c, s = math.cos(rot), math.sin(rot)
    box(G, M["wood"], x, y, z + 1.7, 6, 1.6, 0.35, rot)
    box(G, M["wood"], x - s * 0.75, y + c * 0.75, z + 3.0, 6, 0.3, 1.6, rot)
    for k in (-2.4, 2.4):
        box(G, M["metal"], x + c * k, y + s * k, z + 0.9, 0.3, 1.6, 1.8, rot)


def park(G, bx, by):
    prism(G, M["plaza"], rrect(bx, by, 26, 26, 13, 6), TOWN, TOWN + 0.95)
    cyl(G, M["teal"], bx, by, TOWN + 0.95, TOWN + 2.4, 7, 7, 16)
    cyl(G, M["water"], bx, by, TOWN + 2.0, TOWN + 2.3, 6.3, 6.3, 16)
    cyl(G, M["cream"], bx, by, TOWN + 2.4, TOWN + 6, 1.2, 0.8, 10)
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        box(G, M["plaza"], bx + math.cos(a) * 22, by + math.sin(a) * 22, TOWN + 0.92, 30, 5, 0.1, a)
        round_tree(bx + math.cos(a + 0.7) * 24, by + math.sin(a + 0.7) * 24, TOWN + 0.9, red=k % 2 == 0)
        bench(bx + math.cos(a) * 15, by + math.sin(a) * 15, TOWN + 0.9, a + math.pi / 2)
        bush(bx + math.cos(a - 0.6) * 28, by + math.sin(a - 0.6) * 28, TOWN + 0.9, 1.0, True)


def plaza(G, bx, by):
    cyl(G, M["coral"], bx, by, TOWN + 0.85, TOWN + 1.2, 18, 18, 24)
    cyl(G, M["cream"], bx, by, TOWN + 1.2, TOWN + 3.0, 5, 4.4, 16)
    cyl(G, M["teal"], bx, by, TOWN + 3.0, TOWN + 16, 1.6, 1.0, 10)
    blob(G, M["mustard"], bx, by, TOWN + 17.5, 2.4, 2.4, 2.4, 1)
    for k in range(8):
        a = k * math.pi / 4
        palm(bx + math.cos(a) * 30, by + math.sin(a) * 30, TOWN + 0.85, 15)


# ============================================================ stunt zones
def kicker(G, x, y, z, rot, L=18, W=12, H=6):
    """Yellow kicker ramp with black edge posts."""
    wedge(G, M["ramp"], x, y, z, L, W, H, rot)
    c, s = math.cos(rot), math.sin(rot)
    for k in (-1, 1):
        box(G, M["ramp2"], x + c * L / 2 - s * k * (W / 2 + 0.3), y + s * L / 2 + c * k * (W / 2 + 0.3), z + H / 2, 0.6, 0.6, H, rot)


def skatepark(G, bx, by):
    prism(G, M["skate"], rrect(bx, by, BLOCK - 2 * WALK, BLOCK - 2 * WALK, 5), TOWN, TOWN + 0.8)
    z = TOWN + 0.8
    for sgn in (-1, 1):   # quarter pipes on the east and west sides
        for k in range(6):
            a0, a1 = k / 6 * math.pi / 2, (k + 1) / 6 * math.pi / 2
            h = 6 * (1 - math.cos((a0 + a1) / 2))
            x0, x1 = 6 * math.sin(a0), 6 * math.sin(a1)
            box(G, M["skate"], bx + sgn * (30 - (x0 + x1) / 2), by, z + h / 2, x1 - x0 + 0.4, 50, h + 0.01)
        box(G, M["coral"], bx + sgn * 30.5, by, z + 6.2, 1.2, 50, 0.6)
    prism(G, M["skate"], rrect(bx, by, 18, 12, 2), z, z + 3)   # funbox
    wedge(G, M["skate"], bx - 13, by, z, 8, 12, 3, 0)
    wedge(G, M["skate"], bx + 13, by, z, 8, 12, 3, math.pi)
    tube(G, M["metal"], [(bx - 10, by + 18, z + 2.2), (bx + 10, by + 18, z + 2.2)], 0.3, 6)
    for xx in (-10, 10):
        cyl(G, M["metal"], bx + xx, by + 18, z, z + 2.2, 0.2, 0.2, 6)
    kicker(G, bx, by - 22, z, 0, 10, 8, 3.5)


def construction(G, bx, by):
    """Building site: half-built concrete floors to jump between, dirt ramp, crane."""
    prism(G, M["sand_wet"], rrect(bx, by, BLOCK - 2 * WALK, BLOCK - 2 * WALK, 5), TOWN, TOWN + 0.5)
    z = TOWN + 0.5
    for dx, dy, h in ((-18, -14, 8), (8, -14, 14), (8, 14, 22)):
        box(G, M["concrete"], bx + dx, by + dy, z + h - 0.6, 18, 16, 1.2)
        for px in (-7, 7):
            for py in (-6, 6):
                box(G, M["concrete"], bx + dx + px, by + dy + py, z + (h - 1.2) / 2, 1.2, 1.2, h - 1.2)
    wedge(G, M["sand_wet"], bx - 18, by + 16, z, 22, 12, 8, -math.pi / 2)
    kicker(G, bx - 30, by - 14, z, 0, 12, 10, 5)
    cyl(G, M["mustard"], bx + 30, by + 30, z, z + 70, 1.4, 1.4, 4, smooth=False)
    box(G, M["mustard"], bx + 10, by + 30, z + 70, 60, 2.4, 2.4)
    box(G, M["concrete"], bx + 36, by + 30, z + 68, 6, 4, 4)
    tube(G, M["metal"], [(bx - 12, by + 30, z + 69), (bx - 12, by + 30, z + 50)], 0.12, 4)
    for k in range(10):
        a = rng.uniform(0, math.pi * 2)
        box(G, M["red"] if k % 2 else M["cream"], bx + math.cos(a) * 36, by + math.sin(a) * 36, z + 1, 0.8, 4, 2, a)


def garage_entrance(G, bx, by):
    """Street side of the ramp down into the underground car park."""
    prism(G, M["concrete"], rrect(bx, by, BLOCK - 2 * WALK, BLOCK - 2 * WALK, 5), TOWN, TOWN + 0.8)
    for sx in (-1, 1):
        box(G, M["teal"], bx + sx * 8, by - 10, TOWN + 3, 1.2, 40, 4.4)
    box(G, M["teal"], bx, by - 30, TOWN + 6, 17.2, 1.2, 2)
    box(G, M["neon_c"], bx, by - 30.8, TOWN + 6.2, 12, 0.3, 1.2)


# ============================================================ towns
def build_town(isl):
    g = isl["grid"]
    G = "Oras_" + isl["name"]
    neon = isl["pal"] == "neon"
    prism(G, M["asphalt_neon"] if neon else M["asphalt"], rrect(g["x"], g["y0"] + g["H"] / 2, g["W"], g["H"], 34), TOWN - 0.6, TOWN + 0.2)
    for i in range(g["cols"]):
        for j in range(g["rows"]):
            bx = g["x0"] + ROAD + BLOCK / 2 + i * STEP
            by = g["y0"] + ROAD + BLOCK / 2 + j * STEP
            kind = isl.get("blocks", {}).get((i, j), "lot")
            outer = rrect(bx, by, BLOCK, BLOCK, 12)
            inner = rrect(bx, by, BLOCK - 1.2, BLOCK - 1.2, 11.4)
            ring_prism(G, M["curb"], outer, inner, TOWN, TOWN + 0.75)
            prism(G, M["walk"], inner, TOWN, TOWN + 0.7)
            LOTS.append((isl["name"], i, j, bx, by, kind))
            lot = rrect(bx, by, BLOCK - 2 * WALK, BLOCK - 2 * WALK, 5)
            if kind == "park":
                prism(G, M["grass"], lot, TOWN, TOWN + 0.9)
                park(G, bx, by)
            elif kind == "plaza":
                prism(G, M["plaza"], lot, TOWN, TOWN + 0.85)
                plaza(G, bx, by)
            elif kind == "skate":
                skatepark("Stunt_Skatepark", bx, by)
            elif kind == "construction":
                construction("Stunt_Santier", bx, by)
            elif kind == "garage":
                garage_entrance("Subteran_Parcare", bx, by)
            else:
                prism(G, M["lot"], lot, TOWN, TOWN + 0.8)   # empty plot: a building goes here later
            # trees and lamps alternate along the sidewalks
            for side in range(4):
                for k in (-1, 1):
                    a = k * (BLOCK / 2 - 22)
                    px, py = [(bx + a, by + BLOCK / 2 - 3.5), (bx + a, by - BLOCK / 2 + 3.5), (bx + BLOCK / 2 - 3.5, by + a), (bx - BLOCK / 2 + 3.5, by + a)][side]
                    if (side + k) % 2:
                        tree(isl["pal"], px, py, TOWN + 0.7)
                    else:
                        lamp(px, py, TOWN + 0.7, ["n", "s", "e", "w"][side], neon)
    markings(isl, G)


def markings(isl, G):
    g = isl["grid"]
    dash = M["neon_c"] if isl["pal"] == "neon" else M["line_y"]
    xs, ys = g["xr"], g["yr"]
    clear = ROAD / 2 + 10
    for x in xs:
        y = g["y0"] + 8
        while y < g["y1"] - 8:
            if all(abs(y - yy) > clear for yy in ys):
                box(G, dash, x, y, TOWN + 0.22, 0.6, 6, 0.04)
            y += 12
    for yv in ys:
        x = g["x0"] + 8
        while x < g["x0"] + g["W"] - 8:
            if all(abs(x - xx) > clear for xx in xs):
                box(G, dash, x, yv, TOWN + 0.22, 6, 0.6, 0.04)
            x += 12
    for x in xs:   # zebra crossings on every arm of every intersection
        for yv in ys:
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                cxz, cyz = x + dx * (ROAD / 2 + 4), yv + dy * (ROAD / 2 + 4)
                if not (g["x0"] < cxz < g["x0"] + g["W"] and g["y0"] < cyz < g["y1"]):
                    continue
                for s in range(-5, 6):
                    if dx:
                        box(G, M["line"], cxz, yv + s * 2.3, TOWN + 0.23, 5, 1.2, 0.04)
                    else:
                        box(G, M["line"], x + s * 2.3, cyz, TOWN + 0.23, 1.2, 5, 0.04)


# ============================================================ roads outside towns, bridges, exits
def road_line(G, pts, z, zfun=None, width=ROAD):
    strip(G, M["asphalt"], pts, width, z - 0.5, z, zfun)
    for side in (-1, 1):
        strip(G, M["walk"], offset_line(pts, side * (width / 2 + 3)), 6, z - 0.5, z + 0.6, zfun)
        strip(G, M["curb"], offset_line(pts, side * (width / 2 + 0.3)), 0.6, z - 0.5, z + 0.7, zfun)
    L = sum(math.dist(pts[i], pts[i + 1]) for i in range(len(pts) - 1))
    n = int(L / 12)
    for k in range(n):
        t = (k + 0.5) / n
        p, d = along(pts, t)
        box(G, M["line_y"], p[0], p[1], z + 0.03 + (zfun(t) if zfun else 0), 6, 0.6, 0.06, math.atan2(d[1], d[0]))


def on_land(x, y, margin=40):
    return any(inside(i, x, y, margin) for i in ISL)


def bridge(name, pts, style, hump=6.0):
    """A road from pts[0] to pts[-1]; over the water it becomes a bridge of the given style."""
    G = "Pod_" + name
    L = sum(math.dist(pts[i], pts[i + 1]) for i in range(len(pts) - 1))
    wet = [not on_land(*along(pts, k / 200)[0], 30) for k in range(201)]
    t0 = next((k for k, w in enumerate(wet) if w), 0) / 200
    t1 = (200 - next((k for k, w in enumerate(reversed(wet)) if w), 0)) / 200

    def zf(t):
        if t <= t0 or t >= t1:
            return 0.0
        return hump * math.sin(math.pi * (t - t0) / (t1 - t0))
    road_line(G, pts, TOWN + 0.2, zf)
    span = (t1 - t0) * L
    for side in (-1, 1):   # parapets over the water
        rail = offset_line(pts, side * (ROAD / 2 + 6.4))
        n = 60
        seg = [along(rail, t0 + (t1 - t0) * k / n)[0] for k in range(n + 1)]
        zz = [TOWN + 0.8 + zf(t0 + (t1 - t0) * k / n) for k in range(n + 1)]
        if style == "arch":
            for k in range(n):
                box(G, M["stone"], (seg[k][0] + seg[k + 1][0]) / 2, (seg[k][1] + seg[k + 1][1]) / 2, (zz[k] + zz[k + 1]) / 2 + 1.6,
                    math.dist(seg[k], seg[k + 1]) + 0.2, 1.4, 3.2, math.atan2(seg[k + 1][1] - seg[k][1], seg[k + 1][0] - seg[k][0]))
        else:
            tube(G, M["teal"], [(seg[k][0], seg[k][1], zz[k] + 3.2) for k in range(n + 1)], 0.35, 6)
            for k in range(0, n + 1, 2):
                cyl(G, M["teal_d"], seg[k][0], seg[k][1], zz[k] - 0.2, zz[k] + 3.2, 0.25, 0.25, 6)
    npil = max(2, int(span / 45))
    for k in range(npil + 1):   # piers
        t = t0 + (t1 - t0) * k / npil
        (px, py), d = along(pts, t)
        rot = math.atan2(d[1], d[0])
        zt = TOWN - 0.4 + zf(t)
        if style == "arch":
            box(G, M["stone"], px, py, (zt - 34) / 2, 8, ROAD + 16, zt + 34, rot)
        else:
            for side in (-1, 1):
                ox, oy = -math.sin(rot) * side * 10, math.cos(rot) * side * 10
                cyl(G, M["concrete"], px + ox, py + oy, -34, zt, 2.6, 2.2, 12)
            box(G, M["concrete"], px, py, zt - 1.2, 5, ROAD + 16, 2.4, rot)
    if style == "arch":
        for k in range(npil):
            for side in (-1, 1):
                ta, tb = t0 + (t1 - t0) * k / npil, t0 + (t1 - t0) * (k + 1) / npil
                arc = []
                for s in range(13):
                    u = s / 12
                    (px, py), d = along(pts, ta + (tb - ta) * u)
                    rot = math.atan2(d[1], d[0])
                    ox, oy = -math.sin(rot) * side * (ROAD / 2 + 6), math.cos(rot) * side * (ROAD / 2 + 6)
                    arc.append((px + ox, py + oy, TOWN - 1 + zf(ta + (tb - ta) * u) - 16 * (1 - math.sin(math.pi * u))))
                tube(G, M["stone"], arc, 2.2, 8)
    if style == "cable":
        tm = (t0 + t1) / 2
        (px, py), d = along(pts, tm)
        rot = math.atan2(d[1], d[0])
        top = TOWN + zf(tm) + 70
        for side in (-1, 1):
            ox, oy = -math.sin(rot) * side * 18, math.cos(rot) * side * 18
            tube(G, M["cream"], [(px + ox, py + oy, -20), (px + ox * 0.6, py + oy * 0.6, top)], [3.2, 1.8], 10)
            for k in range(1, 9):
                for dirn in (-1, 1):
                    t = tm + dirn * (t1 - t0) / 2 * k / 9
                    (qx, qy), _ = along(pts, t)
                    qx += -math.sin(rot) * side * (ROAD / 2 + 6.4)
                    qy += math.cos(rot) * side * (ROAD / 2 + 6.4)
                    tube(G, M["metal"], [(px + ox * 0.6, py + oy * 0.6, top - 4 - k * 2.5), (qx, qy, TOWN + 4 + zf(t))], 0.18, 4, smooth=False)
        box(G, M["cream"], px, py, top - 2, 4, 36 * 0.6 + 4, 3, rot)
    if style == "suspension":
        towers = [t0 + (t1 - t0) * 0.22, t0 + (t1 - t0) * 0.78]
        for t in towers:
            (px, py), d = along(pts, t)
            rot = math.atan2(d[1], d[0])
            zt = TOWN + zf(t)
            for side in (-1, 1):
                ox, oy = -math.sin(rot) * side * (ROAD / 2 + 9), math.cos(rot) * side * (ROAD / 2 + 9)
                box(G, M["coral"], px + ox, py + oy, (zt + 60 - 30) / 2, 4.5, 4.5, zt + 60 + 30, rot)
            for zz_ in (zt + 22, zt + 58):
                box(G, M["coral"], px, py, zz_, 4, ROAD + 22, 3.2, rot)
        ta, tb = towers
        for side in (-1, 1):
            cable = []
            for k in range(41):
                t = t0 + (t1 - t0) * k / 40
                (px, py), d = along(pts, t)
                rot = math.atan2(d[1], d[0])
                ox, oy = -math.sin(rot) * side * (ROAD / 2 + 9), math.cos(rot) * side * (ROAD / 2 + 9)
                if t < ta:
                    z = TOWN + 6 + 54 * (t - t0) / (ta - t0)
                elif t > tb:
                    z = TOWN + 6 + 54 * (t1 - t) / (t1 - tb)
                else:
                    v = (t - ta) / (tb - ta)
                    z = TOWN + 8 + zf(t) + 52 * (2 * v - 1) ** 2
                cable.append((px + ox, py + oy, z))
                if ta < t < tb and k % 2 == 0:
                    tube(G, M["metal"], [(px + ox, py + oy, z), (px + ox, py + oy, TOWN + zf(t) + 1)], 0.12, 4, smooth=False)
            tube(G, M["metal"], cable, 0.6, 6)
    nl = int(span / 30)
    for k in range(1, nl):   # lamps along the bridge
        t = t0 + (t1 - t0) * k / nl
        (px, py), d = along(pts, t)
        rot = math.atan2(d[1], d[0])
        for side in (-1, 1):
            ox, oy = -math.sin(rot) * side * (ROAD / 2 + 5.6), math.cos(rot) * side * (ROAD / 2 + 5.6)
            face = ("n" if side < 0 else "s") if abs(d[0]) > abs(d[1]) else ("e" if side > 0 else "w")
            lamp(px + ox, py + oy, TOWN + 0.8 + zf(t), face, G=G)


def exit_bridge(name, pts):
    """Bridge to nowhere at a map exit, closed by the police barrier."""
    bridge(name, pts, "beam", hump=2.0)
    G = "Pod_" + name
    (px, py), d = along(pts, 1.0)
    rot = math.atan2(d[1], d[0])
    box(G, M["red"], px, py, TOWN + 3, 3, ROAD + 10, 4, rot)
    for k in range(-2, 3):
        ox, oy = -math.sin(rot) * k * 7, math.cos(rot) * k * 7
        box(G, M["mustard"], px + ox - math.cos(rot) * 6, py + oy - math.sin(rot) * 6, TOWN + 2.5, 1.2, 5, 4, rot)


# ============================================================ underground: metro + car park
def underground():
    G = "Subteran_Metrou"
    Z0 = -48                    # tunnel floor
    xa, xb = ISL[0]["grid"]["x0"] + 40, ISL[-1]["grid"]["x0"] + ISL[-1]["grid"]["W"] - 40
    y = -60
    strip(G, M["tunnel"], [(xa, y), (xb, y)], 30, Z0 - 2, Z0)
    for side in (-1, 1):
        strip(G, M["tunnel"], [(xa, y + side * 15), (xb, y + side * 15)], 2, Z0, Z0 + 14)
        for rr in (-2.2, 2.2):
            strip(G, M["rail"], [(xa, y + side * 6 + rr), (xb, y + side * 6 + rr)], 0.6, Z0, Z0 + 0.6)
    strip(G, M["tunnel"], [(xa, y), (xb, y)], 32, Z0 + 14, Z0 + 16)
    for isl in ISL:   # stations: hall with platforms, tiles, a stair ramp up to a kiosk on the sidewalk
        g = isl["grid"]
        sx = g["xr"][1] + STEP / 2
        S = "Subteran_Statie_" + isl["name"]
        prism(S, M["tile"], rrect(sx, y, 110, 54, 6), Z0 - 2, Z0)
        ring_prism(S, M["tile"], rrect(sx, y, 112, 56, 7), rrect(sx, y, 110, 54, 6), Z0, Z0 + 16)
        for side in (-1, 1):
            box(S, M["plaza"], sx, y + side * 19, Z0 + 1.6, 100, 14, 3.2)
            box(S, M["mustard"], sx, y + side * 12.4, Z0 + 3.25, 100, 0.8, 0.1)
            for k in range(-2, 3):
                cyl(S, M["teal"], sx + k * 22, y + side * 22, Z0 + 3.2, Z0 + 16, 1.2, 1.2, 10)
        top = TOWN + 0.7
        ramp_len = 60
        for k in range(30):
            z = Z0 + 3.2 + (top - Z0 - 3.2) * (k + 1) / 30
            box(S, M["plaza"], sx + 30, y + 26 + k * (ramp_len / 30), z - 0.6, 10, ramp_len / 30 + 0.05, 1.2)
        box(S, M["teal"], sx + 30, y + 26 + ramp_len + 2, top + 4.5, 12, 4, 0.8)
        for dx in (-5.6, 5.6):
            box(S, M["teal"], sx + 30 + dx, y + 26 + ramp_len - 4, top + 2.2, 0.6, 12, 4.4)
        box(S, M["neon_c"], sx + 30, y + 26 + ramp_len + 2, top + 5.4, 6, 0.4, 1.2)
    for isl in ISL:   # car park under every "garage" block
        for (i, j), kind in isl.get("blocks", {}).items():
            if kind != "garage":
                continue
            g = isl["grid"]
            bx = g["x0"] + ROAD + BLOCK / 2 + i * STEP
            by = g["y0"] + ROAD + BLOCK / 2 + j * STEP
            P = "Subteran_Parcare"
            prism(P, M["concrete"], rrect(bx, by, 150, 110, 4), -16, -14)
            ring_prism(P, M["concrete"], rrect(bx, by, 152, 112, 5), rrect(bx, by, 150, 110, 4), -14, -2)
            for px in range(-60, 61, 20):
                for py in (-35, 0, 35):
                    box(P, M["concrete"], bx + px, by + py, -8, 2, 2, 12)
            for px in range(-66, 67, 12):
                for py in (46, -46):
                    box(P, M["line"], bx + px, by + py, -13.95, 0.5, 14, 0.04)
            for k in range(20):
                box(P, M["asphalt"], bx, by + 20 - k * 2, TOWN + 0.8 - (TOWN + 14.8) * (k + 1) / 20, 15, 2.05, 0.6)


# ============================================================ assemble the world
LOTS = []
ISL[0]["blocks"] = {(1, 1): "park"}
ISL[1]["blocks"] = {(1, 1): "plaza", (2, 2): "skate", (0, 2): "park"}
ISL[2]["blocks"] = {(3, 0): "garage", (0, 1): "park"}
ISL[3]["blocks"] = {(3, 2): "construction", (0, 2): "park"}

for isl in ISL:
    build_island(isl)
    build_town(isl)


def gx(i, side):
    g = ISL[i]["grid"]
    return g["x0"] + (g["W"] if side > 0 else 0)


bridge("ArcePiatra", [(gx(0, 1) - 4, 0), (gx(1, -1) + 4, 0)], "arch", hump=7)
bridge("Hobanat", [(gx(1, 1) - 4, 0), (gx(2, -1) + 4, 0)], "cable", hump=5)
bridge("Suspendat", [(gx(2, 1) - 4, 0), (gx(3, -1) + 4, 0)], "suspension", hump=8)
exit_bridge("IesireVest", [(gx(0, -1) + 4, 0), (gx(0, -1) - 330, 0)])
exit_bridge("IesireEst", [(gx(3, 1) - 4, 0), (gx(3, 1) + 330, 0)])
gC = ISL[2]["grid"]
exit_bridge("IesireSud", [(gC["xr"][2], gC["y0"] + 4), (gC["xr"][2], gC["y0"] - 300)])

# ---- A Sunset Beach: promenade, pier with a ferris wheel, umbrellas, dunes stunt park, villa hill
A = ISL[0]; gA = A["grid"]
prom = [(gA["x0"] - 60, -70), (gA["x0"] + 120, -96), (gA["x0"] + gA["W"] + 20, -80)]
road_line("Plaja_Promenada", prom, TOWN + 0.2)
for k in range(14):
    p, _ = along(prom, k / 13)
    palm(p[0] + rng.uniform(-3, 3), p[1] - 22, TOWN - 0.6)
pier_x = gA["x"] + 40
strip("Plaja_Ponton", M["wood"], [(pier_x, -110), (pier_x, -330)], 14, 2.0, 3.2)
for k in range(12):
    for side in (-1, 1):
        cyl("Plaja_Ponton", M["wood"], pier_x + side * 6, -120 - k * 18, -20, 2.4, 0.8, 0.8, 8)
prism("Plaja_Ponton", M["wood"], rrect(pier_x, -345, 44, 34, 6), 2.0, 3.2)
cyl("Plaja_Ponton", M["coral"], pier_x, -345, 3.2, 40, 1.4, 1.0, 8)
tube("Plaja_Ponton", M["coral"], [(pier_x + 26 * math.cos(a), -345, 40 + 26 * math.sin(a)) for a in (2 * math.pi * k / 32 for k in range(33))], 0.9, 8)
for k in range(22):
    x = gA["x0"] - 30 + k * 22 + rng.uniform(-6, 6)
    y = -150 - rng.uniform(0, 70)
    if inside(A, x, y, 30):
        cyl("Plaja_Umbrele", M["cream"], x, y, 1.6, 9, 0.2, 0.2, 6)
        cyl("Plaja_Umbrele", M["coral"] if k % 2 else M["teal"], x, y, 8.4, 10.6, 5.5, 0.3, 10, smooth=False)
        box("Plaja_Umbrele", M["mustard"] if k % 3 else M["cream"], x + 4, y, 1.7, 2.4, 6, 0.4, 0.3)
for dx, dy, rr, hh in ((-270, -60, 34, 9), (-250, 60, 40, 12), (-220, -150, 28, 7), (-240, 170, 30, 8)):
    blob("Stunt_Dune", M["sand"], A["c"][0] + dx, A["c"][1] + dy, 1.0, rr, rr * 0.8, hh, 2)
for dx, dy, rot in ((-255, 0, 0.4), (-230, -110, -0.3), (-215, 120, 1.2), (-285, -120, 2.4)):
    kicker("Stunt_Dune", A["c"][0] + dx, A["c"][1] + dy, TOWN, rot, 16, 12, 6)
hx, hy = A["c"][0] - 60, 350   # villa hill north of the town
blob("Teren_SunsetBeach_Deal", M["grass2"], hx, hy, TOWN - 2, 120, 80, 32, 3)
for k, (dx, dy) in enumerate(((-40, 0), (30, -15), (10, 30))):
    prism("Teren_SunsetBeach_Deal", M["lot"], rrect(hx + dx, hy + dy, 30, 24, 4), TOWN + 18, TOWN + 30 - k * 2)
for k in range(10):
    a = rng.uniform(0, 2 * math.pi); d = rng.uniform(0.55, 0.9)
    palm(hx + math.cos(a) * d * 120, hy + math.sin(a) * d * 80, TOWN - 2 + 32 * (1 - d * d) ** 0.5 - 2)

# ---- C Neon Strip: elevated neon highway north of the town, with a gap to jump
C = ISL[2]
yh = gC["yr"][-1] + 44
xs0, xs1 = gC["x0"] + 10, gC["x0"] + gC["W"] - 10
HZ = TOWN + 26


def hz(x):
    if x < xs0 + 90:
        return TOWN + 0.3 + (HZ - TOWN - 0.3) * max(0, x - xs0) / 90
    if x > xs1 - 90:
        return TOWN + 0.3 + (HZ - TOWN - 0.3) * max(0, xs1 - x) / 90
    return HZ


gap = ((xs0 + xs1) / 2 - 18, (xs0 + xs1) / 2 + 18)
Gh = "Stunt_AutostradaNeon"
for a, b in ((xs0, gap[0]), (gap[1], xs1)):
    n = 30
    xs_ = [a + (b - a) * k / n for k in range(n + 1)]
    for k in range(n):
        x0_, x1_ = xs_[k], xs_[k + 1]
        z0_, z1_ = hz(x0_), hz(x1_)
        bb = bm(Gh, M["asphalt_neon"])
        bb.faces.new([bb.verts.new(p) for p in ((x0_, yh - 11, z0_), (x1_, yh - 11, z1_), (x1_, yh + 11, z1_), (x0_, yh + 11, z0_))])
        for side, mm in ((-11, M["neon_p"]), (11, M["neon_c"])):
            box(Gh, mm, (x0_ + x1_) / 2, yh + side, (z0_ + z1_) / 2 + 1.2, x1_ - x0_ + 0.1, 0.5, 2.4)
        if k % 3 == 0 and z0_ > TOWN + 4:
            cyl(Gh, M["concrete"], x0_, yh, TOWN, z0_ - 0.3, 2.4, 2.0, 10)
            box(Gh, M["concrete"], x0_, yh, z0_ - 1.2, 3, 24, 1.8)
kicker(Gh, gap[0] - 9, yh, HZ, 0, 14, 20, 3.0)
box(Gh, M["mustard"], gap[1] + 2, yh, HZ + 6, 1, 22, 2)

# ---- D Downtown: port with a container yard (stunts) on the north quay
D = ISL[3]; gD = D["grid"]
qy0, qy1 = gD["y1"] + 6, gD["y1"] + 110
prism("Port", M["concrete"], rrect(gD["x"], (qy0 + qy1) / 2, gD["W"] + 40, qy1 - qy0, 8), TOWN - 0.4, TOWN + 0.25)
for k in range(26):
    cx_ = gD["x0"] + 30 + (k % 9) * 52 + rng.uniform(-4, 4)
    cy_ = qy0 + 22 + (k // 9) * 32
    for s in range(rng.choice((1, 1, 2, 2, 3))):
        box("Port_Containere", rng.choice(M["container"]), cx_, cy_, TOWN + 0.25 + 4.3 * s + 2.15, 20, 8.4, 4.3, rng.choice((0, 0, 0.05)))
for dx, dy, rot, hh in ((-150, 10, 0, 4.5), (40, 40, math.pi, 8.6), (180, 12, 0, 4.5)):
    kicker("Stunt_Port", gD["x"] + dx, qy0 + dy, TOWN + 0.25, rot, 16, 9, hh)
kicker("Stunt_Port", gD["x"] + 210, qy1 - 12, TOWN + 0.25, math.pi / 2, 18, 14, 6)   # launch off the quay into the sea
for k in range(3):
    cx_ = gD["x0"] + 80 + k * 170
    for ox in (-8, 8):
        cyl("Port", M["teal"], cx_ + ox, qy1 - 10, TOWN, TOWN + 46, 1.2, 1.2, 4, smooth=False)
    box("Port", M["coral"], cx_, qy1 + 10, TOWN + 46, 8, 70, 4)
for k in range(5):
    blob("Port_Barci", M["cream"], gD["x0"] + 60 + k * 90, qy1 + 45, 0.6, 14, 5, 2.2, 1)
    box("Port_Barci", M["teal"] if k % 2 else M["coral"], gD["x0"] + 60 + k * 90, qy1 + 45, 3.6, 8, 4, 3)


# ============================================================ coastal ring road around every island
RINGS = {}


def ray_rect(cx, cy, dx, dy, x0, y0, x1, y1):
    best = 1e9
    for b, c, d in ((x0, cx, dx), (x1, cx, dx), (y0, cy, dy), (y1, cy, dy)):
        if abs(d) > 1e-6:
            k = (b - c) / d
            if k > 0:
                best = min(best, k)
    return best


def ring_road(isl, skip=lambda x, y: False):
    g = isl["grid"]
    cx, cy = isl["c"]
    M_ = 44   # clearance between the town grid and the ring road centre
    pts, runs = [], []
    N = 180
    for i in range(N + 1):
        t = 2 * math.pi * i / N - math.pi
        dx, dy = math.cos(t), math.sin(t)
        rr = isl["r"](t) + flat_off(isl, t) - ROAD / 2 - 8
        rmin = ray_rect(cx, cy, dx, dy, g["x0"] - M_, g["y0"] - M_, g["x0"] + g["W"] + M_, g["y1"] + M_)
        if rmin > rr:
            print("WARN ring pushed", isl["name"], round(math.degrees(t)), round(rmin - rr))
        r_ = max(rr, rmin)
        x, y = cx + r_ * dx, cy + r_ * dy
        if skip(x, y):
            if len(pts) > 2:
                runs.append(pts)
            pts = []
        else:
            pts.append((x, y))
    if len(pts) > 2:
        runs.append(pts)
    G = "Drum_Coasta_" + isl["name"]
    for run in runs:
        road_line(G, run, TOWN + 0.2)
        L = sum(math.dist(run[i], run[i + 1]) for i in range(len(run) - 1))
        for k in range(int(L / 46)):
            (px, py), d = along(run, (k + 0.5) / int(L / 46))
            n = Vector((d[1], -d[0])).normalized()   # outward side (runs go counter-clockwise)
            ox, oy = px + n.x * (ROAD / 2 + 4.5), py + n.y * (ROAD / 2 + 4.5)
            face = "e" if abs(n.x) > abs(n.y) and n.x < 0 else "w" if abs(n.x) > abs(n.y) else ("n" if n.y < 0 else "s")
            lamp(ox, oy, TOWN + 0.8, face, isl["pal"] == "neon", G="Mobilier")
    RINGS[isl["name"]] = runs
    # connectors: every grid road that ends at the grid edge continues straight out to the ring
    ends = [(x, g["y0"], 0, -1) for x in g["xr"]] + [(x, g["y1"], 0, 1) for x in g["xr"]] + \
           [(g["x0"], y, -1, 0) for y in g["yr"]] + [(g["x0"] + g["W"], y, 1, 0) for y in g["yr"]]
    for x, y, dx, dy in ends:
        if abs(y) < 1 and dx:
            continue   # the boulevard already continues as a bridge
        if skip(x + dx * 30, y + dy * 30):
            continue
        L = 0
        while L < 200:
            L += 2
            qx, qy = x + dx * L, y + dy * L
            if any(min(math.dist((qx, qy), p) for p in run) < 3 for run in runs):
                break
            if not inside(isl, qx, qy, 20) or skip(qx, qy):
                L = None
                break
        if L and L < 200:
            road_line(G, [(x, y), (x + dx * (L + 4), y + dy * (L + 4))], TOWN + 0.2)


def near_road(x, y, d=24):
    for runs in RINGS.values():
        for run in runs:
            for p in run:
                if abs(p[0] - x) < d * 3 and abs(p[1] - y) < d * 3 and math.dist(p, (x, y)) < d:
                    return True
    return False


A_ = ISL[0]
ring_road(ISL[0], lambda x, y: x < A_["c"][0] - 190 or ((x - (A_["c"][0] - 60)) / 130) ** 2 + ((y - 350) / 90) ** 2 < 1 or y < -60)
ring_road(ISL[1])
ring_road(ISL[2], lambda x, y: y > 140)
ring_road(ISL[3], lambda x, y: y > ISL[3]["grid"]["y1"] + 2)

underground()

# coast vegetation and rocks on every island
for isl in ISL:
    g = isl["grid"]
    for k in range(160):
        t = rng.uniform(-math.pi, math.pi)
        rr = isl["r"](t) + rng.uniform(flat_off(isl, t) - 30, -6)
        x, y = isl["c"][0] + rr * math.cos(t), isl["c"][1] + rr * math.sin(t)
        if near_road(x, y):
            continue
        if g["x0"] - 14 < x < g["x0"] + g["W"] + 14 and g["y0"] - 14 < y < g["y1"] + 14:
            continue
        if isl["name"] == "Downtown" and y > g["y1"]:
            continue
        if abs(y) < 24:
            continue   # keep the boulevard ends clear
        zg = ground_z(isl, x, y)
        if zg < 0.8:
            continue
        if rng.random() < 0.55:
            palm(x, y, zg - 0.4)
        else:
            bush(x, y, zg - 0.3, rng.uniform(0.8, 1.4), flowers=rng.random() < 0.4)
    for k in range(12):
        t = rng.uniform(-math.pi, math.pi)
        rr = isl["r"](t) + rng.uniform(-4, 10)
        blob("Teren_Stanci", M["rock"], isl["c"][0] + rr * math.cos(t), isl["c"][1] + rr * math.sin(t), 0.0,
             rng.uniform(4, 9), rng.uniform(4, 8), rng.uniform(3, 6), 1)

# ============================================================ make objects
objs = []
for (group, mname), (b, m, g) in BUCKETS.items():
    me = bpy.data.meshes.new(f"{group}__{mname}")
    b.to_mesh(me)
    b.free()
    me.materials.append(m)
    o = bpy.data.objects.new(f"{group}__{mname}", me)
    scene.collection.objects.link(o)
    objs.append(o)
tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs)
print("OBJECTS", len(objs), "TRIS", tris)
print("BIGGEST", sorted(((sum(len(p.vertices) - 2 for p in o.data.polygons), o.name) for o in objs), reverse=True)[:6])
print("LOTS", len(LOTS), sum(1 for l in LOTS if l[5] == "lot"))
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "city.blend"))

# ============================================================ preview: sea, sky, sun, cameras
bpy.ops.mesh.primitive_plane_add(size=6000, location=(0, 0, 0))
bpy.context.object.name = "PreviewMare"
bpy.context.object.data.materials.append(M["water"])
bpy.ops.mesh.primitive_plane_add(size=6000, location=(0, 0, -34))
bpy.context.object.name = "PreviewFund"
bpy.context.object.data.materials.append(M["seabed2"])

world = bpy.data.worlds.new("Cer")
scene.world = world
world.use_nodes = True
nt = world.node_tree
bg = nt.nodes["Background"]
sky = nt.nodes.new("ShaderNodeTexSky")
try:
    sky.sky_type = "MULTIPLE_SCATTERING"
except Exception:
    pass
try:
    sky.sun_elevation = math.radians(32)
    sky.sun_rotation = math.radians(210)
except Exception:
    pass
nt.links.new(sky.outputs["Color"], bg.inputs["Color"])
bg.inputs["Strength"].default_value = 0.35
sun = bpy.data.objects.new("Soare", bpy.data.lights.new("Soare", "SUN"))
sun.data.energy = 4.2
sun.data.angle = math.radians(3)
sun.data.color = (1.0, 0.9, 0.78)
sun.rotation_euler = (math.radians(58), 0, math.radians(120))
scene.collection.objects.link(sun)

scene.render.engine = "CYCLES"
try:
    prefs = bpy.context.preferences.addons["cycles"].preferences
    prefs.compute_device_type = "OPTIX"
    prefs.get_devices()
    for d in prefs.devices:
        d.use = True
    scene.cycles.device = "GPU"
except Exception as e:
    print("GPU setup", e)
scene.cycles.samples = 64
scene.cycles.use_denoising = True
scene.render.resolution_x, scene.render.resolution_y = 1800, 1000
scene.view_settings.view_transform = "AgX"
scene.view_settings.exposure = -0.9
try:
    scene.view_settings.look = "AgX - Medium High Contrast"
except Exception:
    pass


def shot(name, loc, target, lens=35, ortho=None, hide=()):
    cam = bpy.data.objects.new("Cam_" + name, bpy.data.cameras.new(name))
    scene.collection.objects.link(cam)
    cam.location = loc
    cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = lens
    cam.data.clip_end = 20000
    if ortho:
        cam.data.type = "ORTHO"
        cam.data.ortho_scale = ortho
    hidden = [o for o in scene.objects if any(o.name.startswith(h) for h in hide)]
    for o in hidden:
        o.hide_render = True
    scene.camera = cam
    scene.render.filepath = os.path.join(HERE, f"city_{name}.png")
    bpy.ops.render.render(write_still=True)
    for o in hidden:
        o.hide_render = False
    print("SHOT", scene.render.filepath)


SHOTS = {
    "plan": lambda: shot("plan", (60, 40, 2500), (60, 40.1, 0), ortho=3350),
    "aerian": lambda: shot("aerian", (-1500, -1400, 750), (150, 60, 0), lens=30),
    "est": lambda: shot("est", (760, -420, 140), (1260, 120, 10), lens=28),
    "vest": lambda: shot("vest", (-1600, -460, 130), (-1150, 60, 0), lens=28),
    "stunt": lambda: shot("stunt", (240, 430, 110), (400, 160, 20), lens=26),
    "strada": lambda: shot("strada", (-470, -6, 12), (-330, 8, 8), lens=24),
    "subteran": lambda: shot("subteran", (330, -100, -30), (400, -60, -46), lens=20, hide=("Teren_", "Oras_", "Vegetatie", "Mobilier", "PreviewMare", "PreviewFund", "Stunt_", "Pod_")),
}
for name in argv:
    if name in SHOTS:
        SHOTS[name]()
