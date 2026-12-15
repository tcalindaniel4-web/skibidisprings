# Palm Civic island - civic streets, linear park, gateways and the PALM STUNT PARK, built on the EXISTING game layout.
# Run:  blender --background --python palm_civic.py -- [shots...]     (ROBLOX_EXPORT=1 -> neon_strip.fbx + Luau data)
#
# Design frame (studs, Roblox axes): u = east (+X), w = south (+Z), y = up; origin = town centre (2687, 300, 0).
#   town: 2 x 3 blocks of 100, roads 26 wide at u = -126, 0, 126 and w = -189, -63 (the boulevard, Z = 0), 63, 189,
#   rounded outer corners (road centre-line fillet 60). Road top y = 0.2, sidewalk top y = 1.0, terrain grass y ~ 2.
# Buildings stay procedural in the game; this file makes everything around them.
# Blender gets (bx, by, bz) = (-u, w, y) * S, the same axis mapping as the motel import (Roblox x = -bx, y = bz, z = by).
import bpy, bmesh, math, os, random, sys
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
TEX2 = os.path.join(HERE, "tex")
S = 0.28
EXPORT = bool(os.environ.get("ROBLOX_EXPORT"))
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
rng = random.Random(77)
OX, OY, OZ = 2687, 300, 0

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def B(u, y, w):
    return Vector((-u * S, w * S, y * S))


# ================================================================ textures
def make_textures():
    import numpy as np
    os.makedirs(TEX2, exist_ok=True)
    nrng = np.random.default_rng(11)
    n = 512

    def noise(sigma):
        w = nrng.standard_normal((n, n))
        f = np.fft.fftfreq(n)
        fx, fy = np.meshgrid(f, f)
        r = np.real(np.fft.ifft2(np.fft.fft2(w) * np.exp(-((fx ** 2 + fy ** 2) * (np.pi * sigma) ** 2))))
        return (r - r.mean()) / (r.std() + 1e-9)

    def save(name, rgb):
        img = bpy.data.images.new(name, n, n)
        a = np.ones((n, n, 4), dtype=np.float32)
        a[:, :, :3] = np.clip(rgb, 0, 1)
        img.pixels.foreach_set(a[::-1].ravel())
        img.filepath_raw = os.path.join(TEX2, name + ".png")
        img.file_format = "PNG"
        img.save()
        bpy.data.images.remove(img)

    yy, xx = np.mgrid[0:n, 0:n]

    def grain(base, a1=0.05, a2=0.03, a3=0.03):
        return np.ones((n, n, 3)) * np.array(base) * (1 + a1 * noise(120) + a2 * noise(20) + a3 * noise(1.2))[..., None]

    a = grain([0.23, 0.21, 0.27], 0.06, 0.04, 0.06)   # night asphalt: violet-grey, bright aggregate speckles
    a[noise(0.7) > 2.3] = [0.42, 0.40, 0.46]
    save("asfalt_noapte", a)

    def pavers(base, grout, count, gw, var):
        cell = n // count
        gx, gy = xx % cell, yy % cell
        edge = np.minimum(np.minimum(gx, cell - 1 - gx), np.minimum(gy, cell - 1 - gy))
        per = nrng.normal(0, var, (count, count))
        rgb = np.ones((n, n, 3)) * np.array(base) * (1 + per[yy // cell, xx // cell])[..., None]
        rgb *= (1 + 0.03 * noise(60) + 0.03 * noise(1.5))[..., None]
        rgb *= (0.92 + 0.08 * np.clip((edge - gw) / 4.0, 0, 1))[..., None]
        return np.where((edge < gw)[..., None], np.array(grout), rgb)

    save("dale_neon", pavers([0.80, 0.74, 0.84], [0.45, 0.40, 0.50], 4, 3, 0.04))
    save("dale_parc", pavers([0.86, 0.76, 0.66], [0.52, 0.45, 0.40], 8, 3, 0.05))
    save("beton_skate", grain([0.78, 0.78, 0.80], 0.04, 0.03, 0.02))
    w = np.ones((n, n, 3)) * np.array([0.62, 0.40, 0.27])
    w *= (1 + 0.08 * np.sin(xx * 0.05 + 5 * noise(80)) + 0.04 * noise(2))[..., None]
    w[(yy % 64) < 3] *= 0.6
    save("lemn_promenada", w)
    save("faianta_metrou", pavers([0.30, 0.68, 0.66], [0.90, 0.90, 0.86], 8, 2, 0.03))
    save("beton_parcare", grain([0.62, 0.61, 0.62], 0.06, 0.05, 0.05))


make_textures()


# ================================================================ materials
def lin(c):
    return tuple(((v / 255) / 12.92) if v / 255 <= 0.04045 else (((v / 255) + 0.055) / 1.055) ** 2.4 for v in c)


MATS = {}
COLORS = {}  # material name -> (sRGB colour, Roblox material hint, has texture)


def mat(name, rgb, img=None, tile=8.0, rough=0.7, metal=0.0, emit=0.0, glass=False):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    col = lin(rgb) + (1,)
    m.diffuse_color = col
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = col
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if img:
        t = m.node_tree.nodes.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(os.path.join(TEX2, img + ".png"), check_existing=True)
        m.node_tree.links.new(t.outputs["Color"], b.inputs["Base Color"])
    if emit:
        b.inputs["Emission Color"].default_value = col
        b.inputs["Emission Strength"].default_value = emit
    if glass:
        b.inputs["Transmission Weight"].default_value = 1.0
        b.inputs["Roughness"].default_value = 0.05
    m["tile"] = tile
    MATS[name] = m
    COLORS[name] = (rgb, "Neon" if emit >= 3 else ("Glass" if glass else ""), bool(img))
    return m


asph = mat("AsfaltNoapte", (205, 200, 215), "asfalt_noapte", tile=40, rough=0.8)
paver = mat("DaleNeon", (230, 225, 235), "dale_neon", tile=16, rough=0.7)
paver_p = mat("DaleParc", (235, 225, 215), "dale_parc", tile=24, rough=0.7)
curb = mat("Bordura", (226, 220, 208), rough=0.6)
line_w = mat("MarcajAlb", (245, 245, 240), rough=0.5)
line_y = mat("MarcajGalben", (255, 205, 70), rough=0.5)
teal = mat("TurcoazNeon", (52, 132, 140), rough=0.45)
teal_d = mat("TurcoazInchis", (26, 70, 80), rough=0.4)
plum = mat("Prun", (92, 52, 112), rough=0.5)
cream = mat("Crem", (246, 234, 210), rough=0.55)
coral = mat("Coral", (240, 112, 110), rough=0.55)
mustard = mat("Mustar", (242, 176, 64), rough=0.55)
metal = mat("MetalInchis", (38, 40, 50), rough=0.35, metal=0.7)
chrome = mat("Crom", (220, 222, 230), rough=0.1, metal=1.0)
neon_p = mat("NeonRoz", (255, 60, 175), emit=10)
neon_c = mat("NeonCyan", (40, 225, 255), emit=10)
neon_v = mat("NeonViolet", (170, 90, 255), emit=10)
bulb = mat("BecCald", (255, 226, 170), emit=8)
trunk = mat("TrunchiPalmier", (170, 122, 84), rough=0.9)
frond = mat("FrunzaPalmier", (74, 168, 92), rough=0.75)
frond2 = mat("FrunzaPalmierDeschis", (120, 196, 96), rough=0.75)
bushm = mat("Tufis", (58, 132, 82), rough=0.85)
flower_p = mat("FloriRoz", (250, 120, 180), rough=0.8)
flower_y = mat("FloriGalbene", (255, 214, 90), rough=0.8)
rock = mat("Stanca", (196, 150, 128), rough=0.9)
soil = mat("Pamant", (112, 82, 64), rough=1.0)
wood = mat("LemnPromenada", (225, 205, 190), "lemn_promenada", tile=12, rough=0.75)
skate = mat("BetonSkate", (225, 225, 230), "beton_skate", tile=30, rough=0.5)
ramp_y = mat("RampaGalbena", (255, 196, 48), rough=0.5)
ramp_k = mat("RampaNeagra", (34, 30, 44), rough=0.5)
tile_m = mat("FaiantaMetrou", (230, 240, 240), "faianta_metrou", tile=8, rough=0.3)
conc = mat("BetonParcare", (215, 212, 215), "beton_parcare", tile=30, rough=0.85)
glass = mat("Sticla", (170, 220, 255), glass=True)
grassv = mat("IarbaMargine", (104, 170, 86), rough=0.95)
sand_m = mat("NisipMal", (240, 214, 160), rough=1.0)

# ================================================================ geometry buckets: one bmesh per (group, material)
BUCKETS = {}
COLL = []    # (cu, cy, cw, su, sy, sw, yaw, roll) Roblox-local collision boxes
LIGHTS = []  # (u, y, w, r, g, b, range, kind)
CARVE = []   # terrain boxes to clear: (u0, y0, w0, u1, y1, w1)
TEXTS = []


def bm(group, m):
    key = (group, m.name)
    if key not in BUCKETS:
        BUCKETS[key] = bmesh.new()
    return BUCKETS[key]


def rot(yaw=0.0, roll=0.0):
    """Roblox CFrame.Angles(0, yaw, 0) * CFrame.Angles(0, 0, roll) in the (u, y, w) frame."""
    cy, sy, cr, sr = math.cos(yaw), math.sin(yaw), math.cos(roll), math.sin(roll)
    Ry = Matrix(((cy, 0, sy), (0, 1, 0), (-sy, 0, cy)))
    Rz = Matrix(((cr, -sr, 0), (sr, cr, 0), (0, 0, 1)))
    return Ry @ Rz


def collide(c, size, yaw=0.0, roll=0.0):
    COLL.append((c[0], c[1], c[2], size[0], size[1], size[2], yaw, roll))


def obox(group, m, c, size, yaw=0.0, roll=0.0, coll=True, smooth=False):
    """Box centred at c=(u, y, w) with size (su, sy, sw), rotated like a Roblox CFrame."""
    R = rot(yaw, roll)
    b = bm(group, m)
    hx, hy, hz = size[0] / 2, size[1] / 2, size[2] / 2
    vs = []
    for x, y, z in ((-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1), (-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1)):
        p = R @ Vector((x * hx, y * hy, z * hz))
        vs.append(b.verts.new(B(c[0] + p.x, c[1] + p.y, c[2] + p.z)))
    for f in ((0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (2, 3, 7, 6), (1, 2, 6, 5), (3, 0, 4, 7)):
        b.faces.new([vs[i] for i in f]).smooth = smooth
    if coll:
        collide(c, size, yaw, roll)


def box(group, m, u0, u1, y0, y1, w0, w1, coll=True):
    obox(group, m, ((u0 + u1) / 2, (y0 + y1) / 2, (w0 + w1) / 2), (u1 - u0, y1 - y0, w1 - w0), coll=coll)


def poly_area(pts):
    return sum(pts[i][0] * pts[(i + 1) % len(pts)][1] - pts[(i + 1) % len(pts)][0] * pts[i][1] for i in range(len(pts))) / 2


def prism(group, m, pts, y0, y1, smooth_sides=False):
    """Extrude a (u, w) polygon from y0 to y1."""
    if len(pts) < 3:
        return
    if poly_area([(-u, w) for u, w in pts]) < 0:
        pts = list(reversed(pts))
    b = bm(group, m)
    lo = [b.verts.new(B(u, y0, w)) for u, w in pts]
    hi = [b.verts.new(B(u, y1, w)) for u, w in pts]
    b.faces.new(hi)
    b.faces.new(list(reversed(lo)))
    for i in range(len(pts)):
        j = (i + 1) % len(pts)
        b.faces.new((lo[i], lo[j], hi[j], hi[i])).smooth = smooth_sides


def cyl(group, m, u, w, y0, y1, r, r2=None, segs=12, coll=False, smooth=True):
    r2 = r if r2 is None else r2
    b = bm(group, m)
    angs = [2 * math.pi * i / segs for i in range(segs)]
    lo = [b.verts.new(B(u + r * math.cos(a), y0, w + r * math.sin(a))) for a in angs]
    hi = [b.verts.new(B(u + r2 * math.cos(a), y1, w + r2 * math.sin(a))) for a in angs]
    # angles run clockwise in Blender xy (u is mirrored), so reverse to keep the cap normals right
    b.faces.new(list(reversed(hi)))
    b.faces.new(lo)
    for i in range(segs):
        j = (i + 1) % segs
        b.faces.new((lo[j], lo[i], hi[i], hi[j])).smooth = smooth
    if coll:
        rr = max(r, r2) * 1.6
        collide((u, (y0 + y1) / 2, w), (rr, y1 - y0, rr))


def blob(group, m, u, y, w, ru, ry, rw, sub=2, coll=False):
    b = bm(group, m)
    tmp = bmesh.new()
    bmesh.ops.create_icosphere(tmp, subdivisions=sub, radius=1.0)
    vm = {}
    for v in tmp.verts:
        j = 1 + 0.1 * math.sin(v.co.x * 5.3 + u) * math.cos(v.co.y * 4.1 + w)
        vm[v] = b.verts.new(B(u - v.co.x * ru * j, y + v.co.z * ry * j, w + v.co.y * rw * j))
    for f in tmp.faces:
        b.faces.new([vm[v] for v in reversed(f.verts)]).smooth = True
    tmp.free()
    if coll:
        collide((u, y, w), (ru * 1.5, ry * 1.6, rw * 1.5))


def tube(group, m, pts, r, segs=8, smooth=True):
    """Round tube along (u, y, w) points."""
    b = bm(group, m)
    P = [B(*p) for p in pts]
    rings_ = []
    for i, p in enumerate(P):
        d = (P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]).normalized()
        a = d.cross(Vector((0, 0, 1)))
        if a.length < 1e-4:
            a = Vector((1, 0, 0))
        a.normalize()
        c = d.cross(a).normalized()
        rr = (r[i] if isinstance(r, (list, tuple)) else r) * S
        rings_.append([b.verts.new(p + (a * math.cos(t) + c * math.sin(t)) * rr) for t in (2 * math.pi * k / segs for k in range(segs))])
    for i in range(len(rings_) - 1):
        for k in range(segs):
            l = (k + 1) % segs
            b.faces.new((rings_[i][k], rings_[i][l], rings_[i + 1][l], rings_[i + 1][k])).smooth = smooth


def wedge(group, m, c, L, W, H, yaw=0.0, coll=True):
    """Ramp with its base centred at c=(u, y, w): footprint L (along local +x, where it rises) x W, height H."""
    R = rot(yaw)
    b = bm(group, m)

    def P(x, y, z):
        p = R @ Vector((x, y, z))
        return b.verts.new(B(c[0] + p.x, c[1] + p.y, c[2] + p.z))
    v = [P(-L / 2, 0, -W / 2), P(L / 2, 0, -W / 2), P(L / 2, 0, W / 2), P(-L / 2, 0, W / 2), P(L / 2, H, -W / 2), P(L / 2, H, W / 2)]
    for f in ((v[0], v[1], v[4]), (v[3], v[5], v[2]), (v[0], v[4], v[5], v[3]), (v[1], v[2], v[5], v[4]), (v[0], v[3], v[2], v[1])):
        b.faces.new(f)
    if coll and H > 0.3:
        ang = math.atan2(H, L)
        hyp = math.hypot(L, H)
        n = Vector((-math.sin(ang), math.cos(ang), 0))
        p = R @ (Vector((0, H / 2, 0)) - n * 0.5)
        collide((c[0] + p.x, c[1] + p.y, c[2] + p.z), (hyp, 1.0, W), yaw, ang)
        p = R @ Vector((L / 2 - 0.5, H / 2, 0))
        collide((c[0] + p.x, c[1] + p.y, c[2] + p.z), (1.0, H, W), yaw, 0.0)


def rrect(cu, cw, hu, hw, r, seg=8):
    r = max(0.01, min(r, hu - 0.01, hw - 0.01))
    pts = []
    for su, sw, a0 in ((1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)):
        ou, ow = cu + su * (hu - r), cw + sw * (hw - r)
        for k in range(seg + 1):
            a = math.radians(a0 + 90 * k / seg)
            pts.append((ou + r * math.cos(a), ow + r * math.sin(a)))
    return pts


def clip(poly, u0, u1, w0, w1):
    """Sutherland-Hodgman clip of a (u, w) polygon by an axis box."""
    def cut(pts, inside, inter):
        out = []
        for i in range(len(pts)):
            a, b_ = pts[i - 1], pts[i]
            ia, ib = inside(a), inside(b_)
            if ib:
                if not ia:
                    out.append(inter(a, b_))
                out.append(b_)
            elif ia:
                out.append(inter(a, b_))
        return out

    def ix(k, val):
        def f(a, b_):
            t = (val - a[k]) / (b_[k] - a[k])
            return (a[0] + (b_[0] - a[0]) * t, a[1] + (b_[1] - a[1]) * t)
        return f
    p = poly
    for k, val, keep in ((0, u0, 1), (0, u1, -1), (1, w0, 1), (1, w1, -1)):
        if not p:
            break
        p = cut(p, (lambda q, k=k, val=val, keep=keep: (q[k] - val) * keep >= 0), ix(k, val))
    return p


def poly_colliders(poly, y0, y1, step=6.0):
    """Approximate a (u, w) polygon by boxes in w-strips (Roblox collision boxes)."""
    if not poly:
        return
    ws = [p[1] for p in poly]
    w = min(ws)
    while w < max(ws) - 0.01:
        w2 = min(w + step, max(ws))
        piece = clip(poly, -1e6, 1e6, w, w2)
        if piece:
            us = [p[0] for p in piece]
            collide(((min(us) + max(us)) / 2, (y0 + y1) / 2, (w + w2) / 2), (max(us) - min(us), y1 - y0, w2 - w))
        w = w2


def text(body, c, size, m, group, yaw=0.0, depth=0.6):
    """Upright letters centred at c=(u, y, w), readable from -w (north) when yaw = 0; yaw turns them like a Roblox CFrame."""
    cu = bpy.data.curves.new("T", "FONT")
    cu.body = body
    cu.size = size * S
    cu.extrude = depth * S
    cu.align_x, cu.align_y = "CENTER", "CENTER"
    o = bpy.data.objects.new(group + "__" + m.name, cu)
    scene.collection.objects.link(o)
    o.data.materials.append(m)
    # Blender text lies in XY facing +Z. Rx(90) stands it up facing -Y (= -w), readable left->right along +X (= -u),
    # so add Rz(180) to read along +u when seen from -w... the viewer at -w looks towards +w and sees +u on his left;
    # readable from -w therefore needs the text to run along -u = Blender +X: Rx(90) is enough.
    o.matrix_world = Matrix.Translation(B(*c)) @ Matrix.Rotation(yaw, 4, "Z") @ Matrix.Rotation(math.radians(90), 4, "X")
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.convert(target="MESH")
    o.select_set(False)
    TEXTS.append(o)


# ================================================================ Palm Civic palette (civic: navy, stone, terracotta, sage, gold)
navy = mat("BleumarinCivic", (34, 58, 104), rough=0.4)
stone = mat("PiatraCivica", (236, 226, 204), rough=0.6)
terra = mat("Teracota", (204, 112, 80), rough=0.6)
sage = mat("Salvie", (142, 172, 128), rough=0.7)
gold = mat("AuriuCivic", (232, 186, 82), rough=0.3, metal=0.6)
globe = mat("GlobAlb", (255, 246, 226), emit=6)
neon_b = mat("NeonAlbastru", (70, 150, 255), emit=10)
neon_w = mat("NeonCald", (255, 236, 200), emit=8)
leaf = mat("Coroana", (86, 150, 78), rough=0.8)
leaf2 = mat("CoroanaDeschisa", (128, 182, 90), rough=0.8)
bark = mat("ScoartaCopac", (112, 84, 64), rough=0.9)
flag_r = mat("SteagRosu", (214, 60, 60), rough=0.7)
flag_w = mat("SteagAlb", (245, 245, 240), rough=0.7)

# ================================================================ town layout (must match MapBuilders.luau)
BLOCK, ROAD = 100, 26
HX, HZ = 139, 265
RU = [-126, 0, 126]
RW = [-252, -126, 0, 126, 252]
BOUL = 0
FILLET = 60
R_OUT = FILLET + ROAD / 2
R_IN = FILLET - ROAD / 2
BLOCKS = [(bu, bw) for bw in (-189, -63, 63, 189) for bu in (-63, 63)]
GARAGE = None
LANDMARKS = {(-63, -189): ("Sectia de Politie", 70, 60, 26), (63, -189): ("Muzeul Brainrot", 76, 60, 30),
             (63, 63): ("Spitalul Skibidi", 64, 54, 40), (63, 189): ("Farmacia Palm", 40, 32, 14),
             (-63, 189): ("Cafeneaua Civic", 40, 32, 14)}
# link roads leaving the town: (w, side) - the boulevard both ways, Podul de Nord east at w = -126
LINKS = [(BOUL, -1), (BOUL, 1), (-126, 1)]
SEA_DROP = float(os.environ.get("PV_SEA", "12"))   # sea surface this far below the streets (raised islands)
GROUND = 2.0
PARK_Y = 2.4


def corner_block(bu, bw):
    return abs(bw) == 189


def footprint(key, pad=2.5):
    bu, bw = key
    name, W, D, H = LANDMARKS[key]
    cu, cw = bu, bw
    if corner_block(bu, bw):
        cu, cw = bu + (12 if bu < 0 else -12), bw + (12 if bw < 0 else -12)
    return (cu - W / 2 - pad, cu + W / 2 + pad, cw - D / 2 - pad, cw + D / 2 + pad)


FOOT = [footprint(k) for k in LANDMARKS]
# open areas on the sidewalk where no tree may stand: bus stop, police flags, museum sculpture
NO_TREE = [(-84, -44, -22, -10), (-70, -56, -240, -230), (30, 70, -240, -230),
           (-108, -92, -26, -10), (-108, -92, 10, 26), (-22, -10, -46, -30), (10, 22, -46, -30)]   # bridge pillars
# blocks rebuilt in Blender as the escape route (the game puts no generic buildings there: MapBuilders Empty)
CUSTOM_BLOCKS = [(-63, -63), (63, -63), (-63, 63)]
PILLARS = [(-100, -17), (-100, 17), (-16, -38), (16, -38)]   # footbridge pillars: keep lamps away
# escape catapults spread around the ring: launch pad (u, w) -> landing (u, w), destination name on the sign.
# The game flies the player over the town to the landing; a used pad goes dark for a while, so a cop right behind
# cannot follow (MapBuilders + the client's catapult flight).
CATAPULTS = []                           # the ring catapults were replaced by the escape route through the blocks
CAT_PEAK = 90.0                          # flight top above the street


def on_landmark(u, w, r=0.0):
    return any(a - r < u < b + r and c - r < w < d + r for a, b, c, d in FOOT)


# ---------------------------------------------------------------- asphalt + markings
town = rrect(0, 0, HX, HZ, R_OUT, 12)
prism("Strada", asph, town, -1.0, 0.2)
poly_colliders(town, -1.0, 0.2, 8)
STUD = neon_b
GM = "Strada_Marcaje"
CU, CW = HX - R_OUT, HZ - R_OUT          # centres of the rounded outer corners
JUNCTIONS = [(u, w) for u in RU for w in RW if not (abs(u) == RU[-1] and abs(w) == RW[-1])]
LANE = ROAD / 4                          # centre of the right-hand lane, measured from the road axis


def jdist(u, w):
    return min(math.hypot(u - ju, w - jw) for ju, jw in JUNCTIONS)


def line_path(pts, mats, offs, width, mode):
    """Paint lines along a polyline sampled every ~1 stud.
    mode 'centre': dashed 6/7, solid 24..38 studs before a junction, nothing inside the junction.
    mode 'solid': solid everywhere except inside junctions."""
    on = []
    acc = 0.0
    for i in range(len(pts) - 1):
        a, b_ = pts[i], pts[i + 1]
        L = math.dist(a, b_)
        mid = ((a[0] + b_[0]) / 2, (a[1] + b_[1]) / 2)
        d = jdist(*mid)
        if d < 24:
            s = False
        elif d < 38 or mode == "solid":
            s = True
        else:
            s = (acc % 13.0) < 6.0
        on.append(s)
        acc += L
    # merge consecutive painted samples with the same heading into one strip
    i = 0
    n = len(on)
    while i < n:
        if not on[i]:
            i += 1
            continue
        j = i
        h0 = math.atan2(pts[i + 1][1] - pts[i][1], pts[i + 1][0] - pts[i][0])
        while j + 1 < n and on[j + 1]:
            h1 = math.atan2(pts[j + 2][1] - pts[j + 1][1], pts[j + 2][0] - pts[j + 1][0])
            if abs(h1 - h0) > 1e-4:
                break
            j += 1
        a, b_ = pts[i], pts[j + 1]
        L = math.dist(a, b_)
        yaw = -math.atan2(b_[1] - a[1], b_[0] - a[0])
        nu, nw = -(b_[1] - a[1]) / L, (b_[0] - a[0]) / L
        for m, off in zip(mats, offs):
            obox(GM, m, ((a[0] + b_[0]) / 2 + nu * off, 0.23, (a[1] + b_[1]) / 2 + nw * off), (L + 0.05, 0.06, width), yaw=yaw, coll=False)
        i = j + 1


def straight(a, b_):
    n = max(1, int(math.dist(a, b_)))
    return [(a[0] + (b_[0] - a[0]) * k / n, a[1] + (b_[1] - a[1]) * k / n) for k in range(n + 1)]


def arc(cu, cw, r, a0, a1):
    n = max(2, int(abs(a1 - a0) * r))
    return [(cu + r * math.cos(a0 + (a1 - a0) * k / n), cw + r * math.sin(a0 + (a1 - a0) * k / n)) for k in range(n + 1)]


# outer ring: rows RW[0]/RW[-1] and columns RU[0]/RU[-1] joined by the corner arcs (radius FILLET)
ring = []
ring += straight((-CU, RW[0]), (CU, RW[0]))
ring += arc(CU, -CW, FILLET, -math.pi / 2, 0.0)[1:]
ring += straight((RU[-1], -CW), (RU[-1], CW))[1:]
ring += arc(CU, CW, FILLET, 0.0, math.pi / 2)[1:]
ring += straight((CU, RW[-1]), (-CU, RW[-1]))[1:]
ring += arc(-CU, CW, FILLET, math.pi / 2, math.pi)[1:]
ring += straight((RU[0], CW), (RU[0], -CW))[1:]
ring += arc(-CU, -CW, FILLET, math.pi, 1.5 * math.pi)[1:]
line_path(ring, [line_w], [0.0], 0.6, "centre")
for w in RW[1:-1]:                       # inner rows reach the town edge (link roads continue there)
    if w == BOUL:
        line_path(straight((-HX + 1, w), (HX - 1, w)), [line_y, line_y], [-0.7, 0.7], 0.45, "solid")
        for u in range(-130, 131, 10):
            if jdist(u, w) > 24:
                obox("Strada_Neon", STUD, (u, 0.24, w), (0.8, 0.12, 0.8), coll=False)
    else:
        line_path(straight((-HX + 1, w), (HX - 1, w)), [line_w], [0.0], 0.6, "centre")
for u in RU[1:-1]:                       # inner columns run between the outer rows
    line_path(straight((u, RW[0]), (u, RW[-1])), [line_w], [0.0], 0.6, "centre")


def arm_ok(u, w, ou, ow):
    """Does a real road leave junction (u, w) in direction (ou, ow) inside the town?"""
    pu, pw = u + ou * 40, w + ow * 40
    return abs(pu) < HX - 2 and abs(pw) < HZ - 2


def arrow(cu, cw, du, dw):
    """Straight-ahead lane arrow pointing (du, dw), painted flat on the asphalt."""
    ru, rw = -dw, du
    P = lambda x, y: (cu + du * x + ru * y, cw + dw * x + rw * y)
    prism(GM, line_w, [P(-3.6, -0.35), P(0.8, -0.35), P(0.8, 0.35), P(-3.6, 0.35)], 0.2, 0.26)
    prism(GM, line_w, [P(0.8, -1.25), P(3.6, 0.0), P(0.8, 1.25)], 0.2, 0.26)


for ju, jw in JUNCTIONS:
    for ou, ow in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        cu, cw = ju + ou * 19, jw + ow * 19
        if abs(cu) <= HX - 6 and abs(cw) <= HZ - 6:      # zebra crossing
            for k in range(-5, 6):
                if ou:
                    box(GM, line_w, cu - 2.5, cu + 2.5, 0.2, 0.26, jw + k * 2.2 - 0.7, jw + k * 2.2 + 0.7, coll=False)
                else:
                    box(GM, line_w, ju + k * 2.2 - 0.7, ju + k * 2.2 + 0.7, 0.2, 0.26, cw - 2.5, cw + 2.5, coll=False)
        if not arm_ok(ju, jw, ou, ow):
            continue
        du, dw = -ou, -ow                # traffic on this arm drives towards the junction...
        ru, rw = -dw, du                 # ...in the right-hand lane
        su, sw = ju + ou * 23.6 + ru * LANE, jw + ow * 23.6 + rw * LANE
        if ou:                           # stop line across the lane, behind the zebra
            box(GM, line_w, su - 0.45, su + 0.45, 0.2, 0.26, sw - LANE + 0.6, sw + LANE - 0.6, coll=False)
        else:
            box(GM, line_w, su - LANE + 0.6, su + LANE - 0.6, 0.2, 0.26, sw - 0.45, sw + 0.45, coll=False)
        arrow(ju + ou * 33 + ru * LANE, jw + ow * 33 + rw * LANE, du, dw)
for u, w in ((-126, -180), (0, 40), (126, 150), (0, -200), (-60, 252), (60, -252), (-126, 70), (126, -60)):
    cyl("Strada_Detalii", metal, u + 4, w, 0.2, 0.28, 1.6, segs=16, smooth=False)

# ---------------------------------------------------------------- sidewalks with warm stone pavers, curbs, tree pits
GS = "Trotuar"
inner_town = rrect(0, 0, HX - ROAD, HZ - ROAD, R_IN, 12)
inner_town2 = rrect(0, 0, HX - ROAD - 1.2, HZ - ROAD - 1.2, R_IN - 1.2, 12)
TREES, LAMPS = [], []
for bu, bw in BLOCKS:
    u0, u1, w0, w1 = bu - 50, bu + 50, bw - 50, bw + 50
    outer = clip(inner_town, u0, u1, w0, w1)
    top = clip(inner_town2, u0 + 1.2, u1 - 1.2, w0 + 1.2, w1 - 1.2)
    for i in range(len(outer)):
        a, b_ = outer[i - 1], outer[i]
        L = math.dist(a, b_)
        if L < 0.05:
            continue
        mu, mw = (a[0] + b_[0]) / 2, (a[1] + b_[1]) / 2
        yaw = -math.atan2(b_[1] - a[1], b_[0] - a[0])
        nu, nw = -(b_[1] - a[1]) / L, (b_[0] - a[0]) / L
        cu, cw = mu + nu * 0.6, mw + nw * 0.6
        if (cu - bu) ** 2 + (cw - bw) ** 2 > (mu - bu) ** 2 + (mw - bw) ** 2:
            cu, cw = mu - nu * 0.6, mw - nw * 0.6
        obox(GS, stone, (cu, 0.6, cw), (L + 0.05, 0.8, 1.2), yaw=yaw, coll=False)
    prism(GS, paver_p, top, 0.2, 0.95)
    poly_colliders(outer, 0.2, 1.0, 6)
    for side in range(4):
        for k in (-26, 0, 26):
            pu, pw = [(bu + k, bw - 46.8), (bu + k, bw + 46.8), (bu - 46.8, bw + k), (bu + 46.8, bw + k)][side]
            pc = clip(inner_town, pu - 3, pu + 3, pw - 3, pw + 3)
            if len(pc) < 4 or abs(poly_area(pc)) < 35:
                continue
            if not on_landmark(pu, pw, 2.6) and not any(a < pu < b and c < pw < d for a, b, c, d in NO_TREE):
                TREES.append((pu, pw, (k == 0)))
    for su in (-1, 1):
        for sw in (-1, 1):
            pu, pw = bu + su * 47, bw + sw * 47
            pc = clip(inner_town, pu - 1.5, pu + 1.5, pw - 1.5, pw + 1.5)
            if len(pc) < 4 or abs(poly_area(pc)) < 8.9:
                continue
            if not on_landmark(pu, pw, 1.0) and not any(abs(pu - a) < 12 and abs(pw - b) < 6 for a, b in PILLARS):
                LAMPS.append((pu, pw, su, sw))


def palm(u, w, y, h=None, group="Vegetatie", lean=None):
    h = h or rng.uniform(17, 24)
    lean = rng.uniform(0, math.tau) if lean is None else lean
    lu, lw = math.cos(lean) * h * 0.16, math.sin(lean) * h * 0.16
    pts = [(u + lu * t * t, y + h * t, w + lw * t * t) for t in (i / 8 for i in range(9))]
    tube(group, trunk, pts, [1.0 - 0.45 * i / 8 for i in range(9)], segs=8)
    for i in range(1, 8):
        p = pts[i]
        cyl(group, trunk, p[0], p[2], p[1] - 0.25, p[1] + 0.25, 1.08 - 0.45 * i / 8, segs=8)
    top = pts[-1]
    for k in range(9):
        a = math.tau * k / 9 + rng.uniform(-0.15, 0.15)
        du, dw = math.cos(a), math.sin(a)
        L = rng.uniform(8, 11)
        fr = [(top[0] + du * L * s, top[1] + 1.6 * math.sin(s * 2.2) - 3.2 * s * s, top[2] + dw * L * s) for s in (i / 6 for i in range(7))]
        tube(group, frond if k % 2 else frond2, fr, [0.3, 1.0, 1.35, 1.3, 1.0, 0.6, 0.15], segs=4)
    for k in range(3):
        a = k * 2.1
        blob(group, trunk, top[0] + math.cos(a) * 0.9, top[1] - 0.8, top[2] + math.sin(a) * 0.9, 0.7, 0.7, 0.7, 1)


def shade_tree(u, w, y, group="Vegetatie", s=1.0):
    """Round civic shade tree: short trunk, three soft canopy lobes."""
    h = rng.uniform(6.5, 8.5) * s
    tube(group, bark, [(u, y, w), (u + 0.3, y + h * 0.6, w), (u, y + h, w + 0.2)], [0.9 * s, 0.7 * s, 0.55 * s], segs=8)
    for k in range(3):
        a = k * 2.1 + rng.uniform(0, 1)
        r = rng.uniform(3.6, 4.6) * s
        blob(group, leaf if k % 2 else leaf2, u + math.cos(a) * 2.0 * s, y + h + 1.5 * s + k * 0.8 * s, w + math.sin(a) * 2.0 * s, r, r * 0.8, r, 1)
    collide((u, y + h / 2, w), (1.4 * s, h, 1.4 * s))


def tree_pit(u, w, is_palm):
    g = "Trotuar_Gropi"
    box(g, metal, u - 2.2, u + 2.2, 0.95, 1.05, w - 2.2, w + 2.2, coll=False)
    box(g, stone, u - 2.5, u + 2.5, 0.95, 1.3, w - 2.5, w - 2.2, coll=False)
    box(g, stone, u - 2.5, u + 2.5, 0.95, 1.3, w + 2.2, w + 2.5, coll=False)
    box(g, stone, u - 2.5, u - 2.2, 0.95, 1.3, w - 2.2, w + 2.2, coll=False)
    box(g, stone, u + 2.2, u + 2.5, 0.95, 1.3, w - 2.2, w + 2.2, coll=False)
    if is_palm:
        palm(u, w, 1.0)
        collide((u, 6, w), (1.6, 10, 1.6))
    else:
        shade_tree(u, w, 1.0)


def civic_lamp(u, w, y, group="Mobilier_Felinare"):
    """Classic double-globe civic lamp: navy pole, gold bands, two warm glass globes."""
    cyl(group, navy, u, w, y, y + 1.6, 1.0, 0.8, segs=12)
    cyl(group, gold, u, w, y + 1.6, y + 1.9, 0.82, segs=12)
    cyl(group, navy, u, w, y, y + 13.2, 0.38, 0.3, segs=10)
    cyl(group, gold, u, w, y + 8, y + 8.3, 0.45, segs=10)
    for s in (-1, 1):
        tube(group, navy, [(u, y + 12.4, w), (u + s * 1.2, y + 13.0, w), (u + s * 2.3, y + 12.9, w)], 0.18, 6)
        cyl(group, gold, u + s * 2.3, w, y + 12.6, y + 13.0, 0.45, 0.35, segs=10)
        blob(group, globe, u + s * 2.3, y + 13.8, w, 0.95, 1.05, 0.95, 2)
    blob(group, gold, u, y + 13.6, w, 0.45, 0.6, 0.45, 1)
    LIGHTS.append((u, y + 13.2, w, 255, 228, 180, 34, "lamp"))
    collide((u, y + 6.6, w), (0.9, 13.2, 0.9))


for i, (u, w, mid) in enumerate(TREES):
    tree_pit(u, w, not mid)
for (u, w, su, sw) in LAMPS:
    civic_lamp(u, w, 0.95)


def bench(u, w, yaw, y=0.95, group="Mobilier"):
    R = rot(yaw)
    for x in (-2.6, 2.6):
        p = R @ Vector((x, 0, 0))
        obox(group, navy, (u + p.x, y + 0.9, w + p.z), (0.4, 1.8, 2.0), yaw, coll=False)
    obox(group, wood, (u, y + 1.9, w), (6.4, 0.35, 2.0), yaw, coll=False)
    p = R @ Vector((0, 0, 0.9))
    obox(group, wood, (u + p.x, y + 3.0, w + p.z), (6.4, 1.6, 0.3), yaw, coll=False)
    collide((u, y + 1.5, w), (6.4, 3, 2.2), yaw)


def bin_(u, w, y=0.95):
    cyl("Mobilier", navy, u, w, y, y + 3.2, 1.0, 1.1, segs=12, coll=True)
    cyl("Mobilier", gold, u, w, y + 2.6, y + 2.8, 1.12, segs=12)
    cyl("Mobilier", metal, u, w, y + 3.2, y + 3.5, 1.15, 0.9, segs=12)


def hydrant(u, w, y=0.95):
    cyl("Mobilier", coral, u, w, y, y + 2.6, 0.55, 0.5, segs=10)
    blob("Mobilier", coral, u, y + 2.7, w, 0.6, 0.5, 0.6, 1)
    for a in (0, math.pi):
        tube("Mobilier", coral, [(u, y + 1.8, w), (u + math.cos(a) * 0.9, y + 1.8, w + math.sin(a) * 0.9)], 0.22, 6)


def bike_rack(u, w, y=0.95):
    for k in range(4):
        tube("Mobilier", chrome, [(u + k * 1.6, y, w - 1), (u + k * 1.6, y + 2.2, w - 1), (u + k * 1.6, y + 2.6, w), (u + k * 1.6, y + 2.2, w + 1), (u + k * 1.6, y, w + 1)], 0.14, 6)


for bu in (-63, 63):                     # benches, bins, hydrants, bike racks along the boulevard
    for bw, side in ((-63, 1), (63, -1)):
        ew = bw + side * 46.6
        stop = (bu, bw) == (-63, -63)          # the bus stop takes u -80..-50 of this edge
        for k in (-13, 13):
            if not (stop and -86 < bu + k < -44) and not on_landmark(bu + k, ew, 3.5):
                bench(bu + k, ew, math.pi if side > 0 else 0.0)
        for k in (-34, 38):
            if not (stop and -86 < bu + k < -44) and not on_landmark(bu + k, ew, 1.5):
                bin_(bu + k, ew)
        if not on_landmark(bu - 41, ew, 1.0):
            hydrant(bu - 41, ew)
        if not (stop and bu < 0) and not on_landmark(bu + 32, ew - side * 3.5, 3):
            bike_rack(bu + 29.5, ew - side * 3.5)

BS = "Mobilier_Statie"                   # bus stop on the boulevard, block (0,1) south edge
box(BS, navy, -80, -50, 0.95, 1.4, -19.5, -14.5)
for u in (-79, -51):
    box(BS, navy, u - 0.4, u + 0.4, 1.4, 10.5, -19.4, -18.6, coll=False)
obox(BS, terra, (-65, 10.9, -17.2), (32, 0.8, 6.5), coll=False)
box(BS, glass, -78.5, -51.5, 1.4, 9.8, -19.4, -19.1, coll=True)
obox(BS, neon_w, (-65, 10.3, -14.1), (30, 0.3, 0.3), coll=False)
bench(-65, -18.0, math.pi, group=BS)
obox(BS, navy, (-84, 5.5, -17.5), (0.8, 9, 0.8), coll=True)
obox(BS, navy, (-84, 11.2, -17.5), (8.6, 2.4, 0.5), coll=False)
obox(BS, gold, (-84, 12.5, -17.5), (8.8, 0.2, 0.6), coll=False)
text("STATIA CIVIC", (-84, 11.2, -17.2), 0.9, neon_w, BS, yaw=math.pi)
text("STATIA CIVIC", (-84, 11.2, -17.8), 0.9, neon_w, BS)

# police plaza: flags in front of the station (its front faces north, the w = -252 road)
PP = "Piata_Politie"
for k, (u, fm) in enumerate(((-77, flag_r), (-66, navy), (-55, flag_w))):
    w = -228
    cyl(PP, stone, u, w, 0.95, 1.8, 1.4, 1.2, segs=12, coll=True)
    cyl(PP, chrome, u, w, 1.8, 24, 0.22, 0.16, segs=8)
    blob(PP, gold, u, 24.3, w, 0.4, 0.4, 0.4, 1)
    box(PP, fm, u + 0.2, u + 9.2, 18, 23.2, w - 0.1, w + 0.1, coll=False)
    collide((u, 12, w), (0.6, 22, 0.6))
box(PP, stone, -82, -46, 0.95, 1.3, -231, -225, coll=False)   # low stone base under the flags
# museum plaza: banner poles + a big golden sculpture on a plinth
MP = "Piata_Muzeu"
box(MP, stone, 42, 58, 0.95, 2.2, -236, -224)
box(MP, stone, 44, 56, 2.2, 3.4, -234, -226)
box(MP, gold, 43.8, 56.2, 3.4, 3.6, -234.2, -225.8, coll=False)
cyl(MP, navy, 50, -230, 3.6, 12.5, 1.6, 1.3, segs=16, coll=True)
cyl(MP, gold, 50, -230, 12.5, 13.2, 2.0, 1.6, segs=16)
blob(MP, gold, 50, 16.2, -230, 3.0, 3.0, 3.0, 2)
tube(MP, gold, [(50 + 4.0 * math.cos(a), 16.2 + 1.2 * math.sin(a), -230 + 4.0 * math.sin(a)) for a in (i * math.tau / 24 for i in range(25))], 0.25, 6)
text("MUZEUL BRAINROT", (50, 1.6, -236.1), 0.8, navy, MP)
for u in (32, 68):
    cyl(MP, navy, u, -228, 0.95, 18, 0.3, segs=8, coll=True)
    box(MP, terra, u + 0.3, u + 0.5, 8, 16, -230.5, -225.5, coll=False)
    box(MP, gold, u + 0.25, u + 0.55, 15.6, 16, -230.6, -225.4, coll=False)

# ---------------------------------------------------------------- terrain grid
lines = open(os.path.join(HERE, "date", "palm_teren.txt")).read().split("\n")
X0, X1, Z0, Z1, ST = map(int, lines[0].split())
grid = [l for l in lines[1:] if l]


def cell(u, w):
    i = int(round((OZ + w - Z0) / ST))
    j = int(round((OX + u - X0) / ST))
    if 0 <= i < len(grid) and 0 <= j < len(grid[i]):
        return grid[i][j]
    return "~"


def land(u, w, k=1):
    return all(cell(u + du * ST, w + dw * ST) in "gs" for du in range(-k, k + 1) for dw in range(-k, k + 1))


def on_link(u, w, half):
    return any(abs(w - lw) < half and u * side > 0 for lw, side in LINKS)


PARK = [(-126, 268), (-82, 268), (-82, 273), (82, 273), (82, 268), (178, 268), (166, 296), (124, 314), (92, 328), (48, 334), (-20, 338), (-62, 333), (-88, 318),
        (-108, 300), (-124, 282)]


def inside(poly, u, w):
    c = False
    for i in range(len(poly)):
        (a0, b0), (a1, b1) = poly[i - 1], poly[i]
        if (b0 > w) != (b1 > w) and u < a0 + (w - b0) * (a1 - a0) / (b1 - b0):
            c = not c
    return c


def in_park(u, w, pad=0):
    if pad <= 0:
        return inside(PARK, u, w)
    return any(inside(PARK, u + du * pad, w + dw * pad) for du in (-1, 0, 1) for dw in (-1, 0, 1))


def free(u, w, pad=6):
    if abs(u) < HX + 4 + pad and abs(w) < HZ + 4 + pad:
        return False
    if on_link(u, w, 26):
        return False
    if in_park(u, w, 10):
        return False
    if any(math.dist((u, w), q) < 16 for c in CATAPULTS for q in c[:2]):
        return False
    return True


# ---------------------------------------------------------------- grass verge around the town, stone kerb
VE = "Margine"
VERGE = 30.0


def rrect_dense(hu, hw, r, step=6.0):
    out = []
    for su, sw, a0 in ((1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)):
        ou, ow = su * (hu - r), sw * (hw - r)
        n = max(3, int(r * math.pi / 2 / step))
        for k in range(n):
            a = math.radians(a0 + 90 * k / n)
            out.append((ou + r * math.cos(a), ow + r * math.sin(a), math.cos(a), math.sin(a)))
        a = math.radians(a0 + 90)
        ca, sa = round(math.cos(a)), round(math.sin(a))
        p0 = (ou + r * ca, ow + r * sa)
        nxt = {0: (-1, 1), 90: (-1, -1), 180: (1, -1), 270: (1, 1)}[a0]
        q0 = (nxt[0] * (hu - r) + r * ca, nxt[1] * (hw - r) + r * sa)
        L = math.dist(p0, q0)
        m = max(1, int(L / step))
        for k in range(m):
            t = k / m
            out.append((p0[0] + (q0[0] - p0[0]) * t, p0[1] + (q0[1] - p0[1]) * t, ca, sa))
    return out


APRON = (-76, 76)   # south edge in front of the stunt park: a drivable apron instead of a kerb
vpts = rrect_dense(HX, HZ, R_OUT, 6.0)
for i in range(len(vpts)):
    a, b_ = vpts[i], vpts[(i + 1) % len(vpts)]
    mu, mw = (a[0] + b_[0]) / 2, (a[1] + b_[1]) / 2
    if abs(mu) > HX - 2 and on_link(mu, mw, 14):
        continue
    pa = [(a[0] + a[2] * d, a[1] + a[3] * d) for d in (0.0, 1.6, 8.0, VERGE)]
    pb = [(b_[0] + b_[2] * d, b_[1] + b_[3] * d) for d in (0.0, 1.6, 8.0, VERGE)]
    L = math.dist(a[:2], b_[:2])
    yaw = -math.atan2(b_[1] - a[1], b_[0] - a[0])
    nu, nw = (a[2] + b_[2]) / 2, (a[3] + b_[3]) / 2
    if mw > HZ - 1 and APRON[0] - 3 < mu < APRON[1] + 3:
        # asphalt apron rising from the road (0.2) to the stunt park deck (PARK_Y) over 8 studs
        b0 = bm("Stunt_Acces", asph)
        top4 = [b0.verts.new(B(p[0], y, p[1])) for p, y in ((pa[0], 0.2), (pb[0], 0.2), (pb[2], PARK_Y), (pa[2], PARK_Y))]
        bot4 = [b0.verts.new(B(p[0], -1.0, p[1])) for p in (pa[0], pb[0], pb[2], pa[2])]
        b0.faces.new(top4)
        b0.faces.new(list(reversed(bot4)))
        for k in range(4):
            b0.faces.new((bot4[k], bot4[(k + 1) % 4], top4[(k + 1) % 4], top4[k]))
        ang = math.atan2(PARK_Y - 0.2, 8.0)
        # slope collider: local +x points along +w (yaw -90 deg) and rises by `ang`
        collide((mu, (0.2 + PARK_Y) / 2 - 0.5 * math.cos(ang), mw + 4), (math.hypot(8, PARK_Y - 0.2), 1.0, L + 0.3), yaw=-math.pi / 2, roll=ang)
        prism(VE, grassv, [pa[2], pb[2], pb[3], pa[3]], -3.0, GROUND + 0.1)
        continue
    prism(VE, stone, [pa[0], pb[0], pb[1], pa[1]], -1.0, 1.6)
    collide((mu + nu * 0.8, 0.3, mw + nw * 0.8), (L + 0.2, 2.6, 1.6), yaw)
    prism(VE, grassv, [pa[1], pb[1], pb[3], pa[3]], -3.0, GROUND + 0.1)
    collide((mu + nu * (VERGE + 1.6) / 2, (GROUND - 2.9) / 2, mw + nw * (VERGE + 1.6) / 2), (L + 0.6, GROUND + 3.1, VERGE - 1.6), yaw)
# link roads: the game has no terrain right beside them (a water slit), so each side gets a kerb + grass shoulder
# from the town edge to where the land ends
for lw, side in LINKS:
    for sw in (-1, 1):
        wc = lw + sw * 24
        u = HX
        c_, d_ = sorted((lw + sw * 14.8, lw + sw * 26))
        raised = SEA_DROP >= 2
        while u < 300:
            cu_ = side * (u + 4)
            ch = cell(cu_, wc)
            if ch not in "gs":
                break
            if ch == "g":
                top, m_ = GROUND + 0.1, grassv
            else:                        # same heights as the coast beside it: rocky bank, sand slope, dry sand
                wet = any(cell(cu_ + du * 8, wc + dw * 8) == "~" for du in (-1, 0, 1) for dw in (-1, 0, 1))
                near = any(cell(cu_ + du * 8, wc + dw * 8) == "~" for du in (-2, -1, 0, 1, 2) for dw in (-2, -1, 0, 1, 2))
                if raised and wet:
                    top, m_ = 3.5 - SEA_DROP, rock
                elif raised and near:
                    top, m_ = (3.5 - SEA_DROP + 1.4) / 2, sand_m
                else:
                    top, m_ = (0.6 if wet else 1.4), sand_m
            a_, b_ = sorted((side * u, side * (u + 8)))
            box(VE, m_, a_, b_, -3.0 - (SEA_DROP if raised else 0.0), top, c_, d_)
            u += 8
        a_, b_ = sorted((side * HX, side * (u + 2)))
        box(VE, stone, a_, b_, -1.0, 1.6, lw + sw * 14 - 0.8, lw + sw * 14 + 0.8)
# the asphalt apron into the stunt park sits below the island terrain: carve the terrain above it
CARVE.append((APRON[0] - 4, 0.25, HZ - 2, APRON[1] + 4, 12, HZ + 4))

# ---------------------------------------------------------------- linear park on the island ring: stone path, hedges, bollards
PR = "Promenada"
loop = rrect(0, 0, HX + 20, HZ + 20, R_OUT + 20, 16)
for i in range(len(loop)):
    a, b_ = loop[i - 1], loop[i]
    mu, mw = (a[0] + b_[0]) / 2, (a[1] + b_[1]) / 2
    if on_link(mu, mw, 26) or in_park(mu, mw, 6) or not land(mu, mw, 1):
        continue
    L = math.dist(a, b_)
    yaw = -math.atan2(b_[1] - a[1], b_[0] - a[0])
    obox(PR, paver_p, (mu, GROUND + 0.15, mw), (L + 0.4, 0.5, 8), yaw=yaw, coll=False)
    obox(PR, stone, (mu, GROUND + 0.05, mw), (L + 0.4, 0.5, 9.4), yaw=yaw, coll=False)
    nu, nw = -(b_[1] - a[1]) / L, (b_[0] - a[0]) / L
    if any(math.dist((mu, mw), q) < 16 for c in CATAPULTS for q in c[:2]):
        continue                         # keep the catapult pads clear of lamps, hedges and benches
    if i % 3 == 0:
        for s in (-1, 1):
            pu, pw = mu + nu * 5.4 * s, mw + nw * 5.4 * s
            cyl(PR + "_Lumini", navy, pu, pw, GROUND, GROUND + 2.6, 0.45, segs=8)
            cyl(PR + "_Lumini", neon_w, pu, pw, GROUND + 2.0, GROUND + 2.5, 0.5, segs=8)
    if i % 2 == 1:
        pu, pw = mu + nu * 7.5, mw + nw * 7.5
        if land(pu, pw, 0) and (pu * nu + pw * nw) > (mu * nu + mw * nw):
            obox(PR + "_Gard", bushm, (pu, GROUND + 1.3, pw), (L * 0.8, 2.6, 2.2), yaw=yaw, coll=False)
    if i % 6 == 2:
        bench(mu - nu * 7.0, mw - nw * 7.0, yaw, y=GROUND, group=PR)

VG = "Natura"
placed = []
for it in range(3000):
    u = rng.uniform(-260, 260)
    w = rng.uniform(-330, 380)
    c = cell(u, w)
    if not free(u, w, 8):
        continue
    if min(math.dist((u, w), p) for p in loop) < 10:
        continue
    if any(math.dist((u, w), p) < 9 for p in placed):
        continue
    if c == "g" and land(u, w, 1):
        r = rng.random()
        if r < 0.3:
            palm(u, w, GROUND - 0.3, rng.uniform(15, 25), group=VG + "_Palmieri")
        elif r < 0.55:
            shade_tree(u, w, GROUND - 0.3, VG + "_Copaci", rng.uniform(0.9, 1.3))
        elif r < 0.9:
            s = rng.uniform(0.8, 1.4)
            blob(VG + "_Tufe", bushm, u, GROUND + 1.0 * s, w, 3.2 * s, 2.0 * s, 2.8 * s, 1)
            if rng.random() < 0.7:
                fm = (flower_p, flower_y, flag_w)[rng.randrange(3)]
                for _ in range(6):
                    blob(VG + "_Flori", fm, u + rng.uniform(-2.4, 2.4) * s, GROUND + 2.6 * s, w + rng.uniform(-2.2, 2.2) * s, 0.7, 0.5, 0.7, 0)
        else:
            continue
        placed.append((u, w))
    elif c == "s" and any(cell(u + du * ST, w + dw * ST) == "~" for du in (-1, 0, 1) for dw in (-1, 0, 1)) and rng.random() < 0.3:
        s = rng.uniform(2.5, 6)
        blob(VG + "_Stanci", rock, u, 0.5 if SEA_DROP < 2 else 3.5 - SEA_DROP, w, s, s * 0.7, s * 0.9, 1)   # on the rocky bank
        placed.append((u, w))

# ---------------------------------------------------------------- PALM CIVIC gateways on the boulevard (stone pillars, navy beam)
AR = "Arcada"
for side in (-1, 1):
    u = side * (HX + 34)
    for sw in (-1, 1):
        w = BOUL + sw * 21
        box(AR, navy, u - 3.4, u + 3.4, GROUND - 1, GROUND + 3, w - 3.4, w + 3.4)
        box(AR, stone, u - 2.4, u + 2.4, GROUND + 3, GROUND + 27, w - 2.4, w + 2.4)
        box(AR, gold, u - 2.6, u + 2.6, GROUND + 14, GROUND + 14.6, w - 2.6, w + 2.6, coll=False)
        box(AR, navy, u - 3.0, u + 3.0, GROUND + 27, GROUND + 28.4, w - 3.0, w + 3.0, coll=False)
        blob(AR, gold, u, GROUND + 30, w, 1.6, 1.6, 1.6, 2)
    obox(AR, navy, (u, GROUND + 24, BOUL), (4.2, 6.5, 40), coll=False)
    obox(AR, gold, (u, GROUND + 20.6, BOUL), (4.4, 0.4, 40), coll=False)
    obox(AR, gold, (u, GROUND + 27.4, BOUL), (4.4, 0.4, 40), coll=False)
    text("PALM CIVIC", (u + side * 2.3, GROUND + 24, BOUL), 3.6, neon_w, AR, yaw=-side * math.pi / 2)
    text("PALM CIVIC", (u - side * 2.3, GROUND + 24, BOUL), 3.6, neon_w, AR, yaw=side * math.pi / 2)
    LIGHTS.append((u + side * 4, GROUND + 22, BOUL, 255, 230, 190, 40, "neon"))
u, w0 = HX + 34, -126                    # smaller gateway on the Podul de Nord link (east)
for sw in (-1, 1):
    box(AR, stone, u - 1.8, u + 1.8, GROUND - 1, GROUND + 18, w0 + sw * 19 - 1.8, w0 + sw * 19 + 1.8)
    blob(AR, gold, u, GROUND + 19.4, w0 + sw * 19, 1.2, 1.2, 1.2, 1)
obox(AR, navy, (u, GROUND + 16, w0), (3.4, 4, 36), coll=False)
text("PODUL DE NORD", (u - 1.8, GROUND + 16, w0), 2.2, neon_w, AR, yaw=math.pi / 2)
text("PALM CIVIC", (u + 1.8, GROUND + 16, w0), 2.2, neon_w, AR, yaw=-math.pi / 2)

# ---------------------------------------------------------------- PALM STUNT PARK on the south land
SP = "Stunt_Parc"
Y = PARK_Y
prism(SP, skate, PARK, -4.0, Y)
poly_colliders(PARK, -4.0, Y, 6)
for i in range(len(PARK)):
    a, b_ = PARK[i - 1], PARK[i]
    if a[1] < 276 and b_[1] < 276:
        continue
    tube(SP + "_Neon", neon_b, [(a[0], Y + 0.15, a[1]), (b_[0], Y + 0.15, b_[1])], 0.2, 6)


def quarter(u, w, width, h, yaw, group=SP + "_QP", deck=4.0):
    R = rot(yaw)
    steps = 9
    for k in range(steps):
        a0, a1 = k / steps * math.pi / 2, (k + 1) / steps * math.pi / 2
        x0, x1 = h * math.sin(a0), h * math.sin(a1)
        y0, y1 = h * (1 - math.cos(a0)), h * (1 - math.cos(a1))
        L = math.hypot(x1 - x0, y1 - y0)
        ang = math.atan2(y1 - y0, x1 - x0)
        n = Vector((-math.sin(ang), math.cos(ang), 0))
        p = R @ (Vector(((x0 + x1) / 2, (y0 + y1) / 2, 0)) - n * 0.4)
        obox(group, skate, (u + p.x, Y + p.y, w + p.z), (L + 0.15, 0.8, width), yaw=yaw, roll=ang)
    p = R @ Vector((h + deck / 2, h / 2, 0))
    obox(group, terra, (u + p.x, Y + p.y, w + p.z), (deck, h, width), yaw=yaw)
    p = R @ Vector((h, h + 0.1, 0))
    obox(group, chrome, (u + p.x, Y + p.y, w + p.z), (0.6, 0.6, width), yaw=yaw, coll=False)
    p = R @ Vector((h + deck, h + 1.4, 0))
    obox(group, navy, (u + p.x, Y + p.y, w + p.z), (0.3, 2.8, width), yaw=yaw)


# 1) half-pipe (west): two quarter pipes facing each other, 22 studs of flat between, name board on the west deck
quarter(-70, 291, 22, 8, 0.0)            # rises to the east
quarter(-92, 291, 22, 8, math.pi)        # rises to the west
obox(SP + "_Firma", navy, (-101.6, Y + 13.5, 291), (0.6, 3.2, 18), coll=False)
text("HALF-PIPE", (-101.2, Y + 13.5, 291), 2.0, neon_b, SP + "_Firma", yaw=-math.pi / 2)
# 2) pyramid funbox (centre)
PY = SP + "_Piramida"
box(PY, skate, 2, 18, Y, Y + 3.5, 292, 308)
for a_, b_, c_, d_ in ((2, 18, 291.8, 292.3), (2, 18, 307.7, 308.2), (1.8, 2.3, 292, 308), (17.7, 18.2, 292, 308)):
    box(PY, navy, a_, b_, Y + 3.3, Y + 3.7, c_, d_, coll=False)
for yaw, du, dw in ((0.0, -1, 0), (math.pi, 1, 0), (math.pi / 2, 0, 1), (-math.pi / 2, 0, -1)):
    wedge(PY, skate, (10 + du * 14, Y, 300 + dw * 14), 12, 16, 3.5, yaw=yaw)
box(PY, gold, 2, 18, Y + 3.5, Y + 3.6, 299.6, 300.4, coll=False)
tube(PY, chrome, [(2.5, Y + 4.8, 305), (17.5, Y + 4.8, 305)], 0.3, 8)
for u in (4, 16):
    cyl(PY, metal, u, 305, Y + 3.5, Y + 4.8, 0.2, segs=6)
# 3) MEGA RAMPA: big kicker at the south edge, launching over the beach into the sea
MR = SP + "_MegaRampa"
wedge(MR, terra, (96, Y, 309), 26, 16, 11, yaw=-math.pi / 2)
for sw in (-1, 1):
    box(MR, navy, 96 + sw * 8.2 - 0.5, 96 + sw * 8.2 + 0.5, Y, Y + 11.4, 321.6, 322.4, coll=False)
    tube(MR, neon_b, [(96 + sw * 8.1, Y + 0.6, 296.5), (96 + sw * 8.1, Y + 11.2, 321.8)], 0.22, 6)
box(MR, gold, 88, 104, Y + 11, Y + 11.4, 321.6, 322.4, coll=False)
for k in range(3):                       # runway arrows towards the mega ramp
    wedge(MR, line_y, (96, Y, 274 + k * 7), 4, 3, 0.06, yaw=-math.pi / 2, coll=False)
# 4) rhythm kickers (south-west line)
for k, u in enumerate((-60, -40, -20)):
    wedge(SP + "_Kickere", ramp_y if k % 2 == 0 else terra, (u, Y, 322), 8, 10, 2.6 + k * 0.6, yaw=0.0)
# 5) flat rail + a ledge
tube(SP + "_Rail", chrome, [(40, Y + 2.0, 318), (78, Y + 2.0, 318)], 0.32, 8)
for u in (42, 59, 76):
    cyl(SP + "_Rail", metal, u, 318, Y, Y + 2.0, 0.22, segs=6)
box(SP + "_Rail", stone, 40, 78, Y, Y + 1.6, 284, 288)
box(SP + "_Rail", gold, 40, 78, Y + 1.6, Y + 1.8, 283.9, 284.3, coll=False)
# 6) light towers, low wall on the beach side (open in front of the mega ramp), sign, palms
for u, w in ((-116, 278), (166, 276), (150, 290), (-84, 312), (20, 330)):
    cyl(SP + "_Turnuri", metal, u, w, Y, Y + 30, 0.9, 0.7, segs=10, coll=True)
    box(SP + "_Turnuri", metal, u - 3, u + 3, Y + 29, Y + 33, w - 0.6, w + 0.6, coll=False)
    for k in (-2, 0, 2):
        box(SP + "_Turnuri", bulb, u + k - 0.8, u + k + 0.8, Y + 30.2, Y + 31.8, w - 0.9, w - 0.6, coll=False)
    LIGHTS.append((u, Y + 30, w, 255, 240, 220, 80, "flood"))
wall = [(-86, 316.5), (-61, 331), (-20, 336), (46, 332), (80, 328)]
for a, b_ in zip(wall, wall[1:]):
    L = math.dist(a, b_)
    yaw = -math.atan2(b_[1] - a[1], b_[0] - a[0])
    obox(SP + "_Zid", stone, ((a[0] + b_[0]) / 2, Y + 1.2, (a[1] + b_[1]) / 2), (L + 0.6, 2.4, 1.4), yaw=yaw)
    obox(SP + "_Zid", neon_b, ((a[0] + b_[0]) / 2, Y + 2.45, (a[1] + b_[1]) / 2), (L + 0.6, 0.15, 0.4), yaw=yaw, coll=False)
TB = SP + "_Tribuna"
for k in range(4):                       # four steps rising to the east, seats face west
    box(TB, stone if k % 2 else navy, 128 + k * 3, 131 + k * 3, Y, Y + 1.2 + k * 1.2, 272, 290)
    box(TB, wood, 128.2 + k * 3, 130.8 + k * 3, Y + 1.2 + k * 1.2, Y + 1.5 + k * 1.2, 272.4, 289.6, coll=False)
box(TB, stone, 140, 140.8, Y, Y + 6.2, 272, 290)
box(TB, navy, 139.9, 140.9, Y + 6.2, Y + 6.6, 271.8, 290.2, coll=False)
box(SP + "_Manual", stone, -44, -24, Y, Y + 1.2, 296, 304)
box(SP + "_Manual", gold, -44, -24, Y + 1.2, Y + 1.35, 295.8, 296.2, coll=False)
box(SP + "_Manual", gold, -44, -24, Y + 1.2, Y + 1.35, 303.8, 304.2, coll=False)
obox(SP + "_Firma", navy, (-80, Y + 12, 270.8), (36, 5, 0.8), coll=False)
for u in (-96, -64):
    cyl(SP + "_Firma", navy, u, 270.8, Y, Y + 9.5, 0.6, segs=10, coll=True)
text("PALM STUNT PARK", (-80, Y + 12, 270.0), 2.4, neon_w, SP + "_Firma")
text("PALM STUNT PARK", (-80, Y + 12, 271.6), 2.4, neon_b, SP + "_Firma", yaw=math.pi)
for u, w in ((-112, 285), (156, 282), (116, 312), (-48, 328)):
    palm(u, w, Y, group=SP + "_Palmieri")

# ---------------------------------------------------------------- ESCAPE ROUTE through the blocks
# South -> north-east: pump track behind the cafe, the diagonal passage block, a footbridge over the boulevard,
# the skate courtyard, its roofs, a sky bridge over the middle street, roofs stepping down to the Podul de Nord road.
G0 = 0.95                                # block paving top
RT = G0 + 14                             # route roofs and bridges
CB = "Bloc"
win_m = mat("FereastraCivic", (120, 170, 215), rough=0.15, emit=0.6)


def R4(u0, u1, w0, w1):
    return [(u0, w0), (u1, w0), (u1, w1), (u0, w1)]


def building(poly, top, wall, trim=navy, props=True, grp=None):
    CB = grp or "Bloc"
    prism(CB, wall, poly, G0, top)
    if not grp:
        poly_colliders(poly, G0, top, 4)
    n = len(poly)
    cu, cw = sum(q[0] for q in poly) / n, sum(q[1] for q in poly) / n
    for i in range(n):
        a, b_ = poly[i], poly[(i + 1) % n]
        L = math.dist(a, b_)
        if L < 3:
            continue
        mu, mw = (a[0] + b_[0]) / 2, (a[1] + b_[1]) / 2
        yaw = -math.atan2(b_[1] - a[1], b_[0] - a[0])
        nu, nw = -(b_[1] - a[1]) / L, (b_[0] - a[0]) / L
        if (mu + nu - cu) ** 2 + (mw + nw - cw) ** 2 < (mu - cu) ** 2 + (mw - cw) ** 2:
            nu, nw = -nu, -nw
        obox(CB + "_Atic", trim, (mu - nu * 0.4, top + 0.3, mw - nw * 0.4), (L, 0.6, 0.8), yaw=yaw, coll=False)
        obox(CB + "_Atic", gold, (mu + nu * 0.12, top - 0.9, mw + nw * 0.12), (L + 0.2, 0.3, 0.3), yaw=yaw, coll=False)
        y = G0 + 4.6
        while y < top - 2.8:
            obox(CB + "_Ferestre", win_m, (mu + nu * 0.12, y, mw + nw * 0.12), (max(L - 4, 1), 2.4, 0.25), yaw=yaw, coll=False)
            obox(CB + "_Ferestre", trim, (mu + nu * 0.2, y - 1.5, mw + nw * 0.2), (max(L - 3.4, 1), 0.35, 0.5), yaw=yaw, coll=False)
            y += 6
    if props:                            # roof units on the roofs that are not part of the route
        for k, (du, dw) in enumerate(((-0.25, -0.2), (0.2, 0.25))):
            pu, pw = cu + du * 12, cw + dw * 12
            box(CB + "_Acoperis", metal, pu - 2, pu + 2, top, top + 2.4, pw - 1.6, pw + 1.6, coll=not grp)
            cyl(CB + "_Acoperis", chrome, pu, pw - 3.5, top, top + 1.2, 0.8, segs=10)


def rails(points, y_off, group=CB + "_Balustrada"):
    for a, b_ in zip(points, points[1:]):
        tube(group, chrome, [(a[0], a[1] + y_off, a[2]), (b_[0], b_[1] + y_off, b_[2])], 0.16, 6)


def stairs(u0, u1, w_bot, w_top, y_bot, y_top, steps, m=stone):
    """Straight stairs along w (from w_bot at y_bot up to w_top at y_top), handrails both sides (grindable)."""
    d = (w_top - w_bot) / steps
    h = (y_top - y_bot) / steps
    for k in range(steps):
        wa = w_bot + d * k
        box(CB + "_Scari", m, u0, u1, y_bot, y_bot + h * (k + 1), min(wa, w_top), max(wa, w_top))
        box(CB + "_Scari", gold, u0, u1, y_bot + h * (k + 1), y_bot + h * (k + 1) + 0.06, min(wa, wa + d * 0.25), max(wa, wa + d * 0.25), coll=False)
    for uu in (u0 + 0.4, u1 - 0.4):
        rails([(uu, y_bot + h, w_bot), (uu, y_top, w_top)], 2.4)
        for t in (0.0, 0.5, 1.0):
            cyl(CB + "_Balustrada", chrome, uu, w_bot + (w_top - w_bot) * t, y_bot + h + (y_top - y_bot - h) * t,
                y_bot + h + (y_top - y_bot - h) * t + 2.4, 0.14, segs=6)


def footbridge(u0, u1, w0, w1, y, along_w, pillars):
    """Deck 1.2 thick at top y, glass + navy railings on the long sides, neon underside, pillars at given (u, w)."""
    box(CB + "_Pasarela", stone, u0, u1, y - 1.2, y, w0, w1)
    box(CB + "_Pasarela", navy, u0 - 0.2, u1 + 0.2, y - 1.9, y - 1.2, w0, w1, coll=False)
    if along_w:
        box(CB + "_Pasarela", neon_b, u0 + 0.5, u1 - 0.5, y - 1.95, y - 1.9, w0, w1, coll=False)
        for uu in (u0 + 0.3, u1 - 0.3):
            box(CB + "_Pasarela", glass, uu - 0.15, uu + 0.15, y, y + 3.0, w0, w1, coll=True)
            box(CB + "_Pasarela", navy, uu - 0.35, uu + 0.35, y + 3.0, y + 3.4, w0, w1, coll=False)
    else:
        box(CB + "_Pasarela", neon_b, u0, u1, y - 1.95, y - 1.9, w0 + 0.5, w1 - 0.5, coll=False)
        for ww in (w0 + 0.3, w1 - 0.3):
            box(CB + "_Pasarela", glass, u0, u1, y, y + 3.0, ww - 0.15, ww + 0.15, coll=True)
            box(CB + "_Pasarela", navy, u0, u1, y + 3.0, y + 3.4, ww - 0.35, ww + 0.35, coll=False)
    for pu, pw in pillars:
        cyl(CB + "_Pasarela", stone, pu, pw, G0, y - 1.9, 1.3, 1.1, segs=12, coll=True)
        cyl(CB + "_Pasarela", gold, pu, pw, y - 2.6, y - 2.2, 1.35, segs=12)


def kicker(u, w, yaw, h=2.4, L=7, W=6, m=None):
    wedge(CB + "_Kickere", m or ramp_y, (u, G0, w), L, W, h, yaw=yaw)


def roller(u, w, along_u, h=1.8, L=6, W=10):
    if along_u:
        wedge(CB + "_PumpTrack", skate, (u - L / 2, G0, w), L, W, h, yaw=0.0)
        wedge(CB + "_PumpTrack", skate, (u + L / 2, G0, w), L, W, h, yaw=math.pi)
    else:
        wedge(CB + "_PumpTrack", skate, (u, G0, w - L / 2), L, W, h, yaw=-math.pi / 2)
        wedge(CB + "_PumpTrack", skate, (u, G0, w + L / 2), L, W, h, yaw=math.pi / 2)


def sign(u, w, y, label, yaw, width):
    R = rot(yaw)
    p = R @ Vector((0, 0, 0.35))
    obox(CB + "_Firme", navy, (u, y, w), (width, 2.6, 0.5), yaw=yaw, coll=False)
    text(label, (u - p.x, y, w - p.z), 1.3, neon_w, CB + "_Firme", yaw=yaw)


# ---- block A (0,1): the skate courtyard, low roofs on the south side, footbridge + sky bridge
Y = G0                                   # quarter() builds on the global Y
building(R4(-106, -72, -106, -82), G0 + 24, terra)
building(R4(-56, -20, -106, -82), G0 + 30, stone)
building(R4(-106, -74, -46, -20), RT, sage, props=False)
building(R4(-66, -20, -46, -20), RT, cream, props=False)
quarter(-96, -64, 30, 6, math.pi, group=CB + "_Curte")
box(CB + "_Curte", skate, -70, -56, G0, G0 + 2.5, -70, -60)
for du in (-1, 1):
    wedge(CB + "_Curte", skate, (-63 + du * 11, G0, -65), 8, 10, 2.5, yaw=0.0 if du < 0 else math.pi)
box(CB + "_Curte", gold, -70, -56, G0 + 2.5, G0 + 2.62, -65.3, -64.7, coll=False)
tube(CB + "_Curte", chrome, [(-90, G0 + 2.0, -51), (-76, G0 + 2.0, -51)], 0.3, 8)
for uu in (-89, -77):
    cyl(CB + "_Curte", metal, uu, -51, G0, G0 + 2.0, 0.2, segs=6)
kicker(-40, -74, 0.0)
stairs(-44, -34, -68, -46, G0, RT, 14)
box(CB + "_Curte", skate, -106, -20, G0 - 0.02, G0 + 0.04, -82, -46, coll=False)
obox(CB + "_Firme", navy, (-63, G0 + 11, -106.6), (14, 3, 0.5), coll=False)
text("CURTEA SKATE", (-63, G0 + 11, -107.0), 1.4, neon_w, CB + "_Firme")
for uu in (-58, -68):
    cyl(CB + "_Firme", navy, uu, -106.6, G0, G0 + 9.5, 0.4, segs=8, coll=True)
# footbridge over the boulevard: SW roof (block A) -> ramp down in block C
footbridge(-104, -96, -26, 20, RT, True, [(-100, -17), (-100, 17)])
# sky bridge over the middle street: SE roof (block A) -> B1 roof (block B)
footbridge(-20, 20, -42, -34, RT, False, [(-16, -38), (16, -38)])
# ---- block B (1,1): roofs stepping down to the north-east, then a ramp to the Podul de Nord road
building(R4(20, 48, -48, -20), RT, stone, props=False)
building(R4(54, 80, -66, -40), G0 + 10, terra, props=False)
building(R4(86, 106, -92, -58), G0 + 6, sage, props=False)
building(R4(20, 46, -106, -60), G0 + 40, sage)
building(R4(54, 80, -106, -74), G0 + 28, cream)
building(R4(86, 106, -46, -20), G0 + 22, terra)
wedge(CB + "_Rampe", skate, (96, G0, -99), 14, 16, 6, yaw=-math.pi / 2)
for uu in (88.3, 103.7):
    rails([(uu, G0, -106), (uu, G0 + 6, -92)], 2.2)
for (u, w, top) in ((44, -44, RT), (58, -62, G0 + 10), (90, -88, G0 + 6)):   # gold edge marks the take-off / landing lip
    box(CB + "_Atic", gold, u - 3, u + 3, top + 0.02, top + 0.1, w - 3, w + 3, coll=False)
box(CB + "_Curte", skate, 48, 86, G0 - 0.02, G0 + 0.04, -34, -20, coll=False)
for k, u in enumerate((56, 70)):
    kicker(u, -27, 0.0 if k == 0 else math.pi, h=1.8, L=6, W=5, m=terra)
# ---- block C (0,2): the diagonal passage (NW-SE), wedge-shaped buildings, the footbridge ramp on the west side
building([(-76.7, 20), (-20, 20), (-20, 76.7)], G0 + 22, terra)
building([(-92, 27.3), (-92, 106), (-60, 106), (-60, 59.3)], G0 + 12, cream)
building([(-52, 67.3), (-52, 106), (-20, 106), (-20, 99.3)], G0 + 18, sage)
wedge(CB + "_Rampe", stone, (-100, G0, 41), 42, 8, 14, yaw=math.pi / 2)
for uu in (-103.7, -96.3):
    rails([(uu, G0, 62), (uu, RT, 20)], 2.6)
    box(CB + "_Rampe", navy, uu - 0.3, uu + 0.3, G0, G0 + 0.6, 20, 62, coll=False)
DG = [(-88 + t, 20 + t) for t in (0, 68)]           # passage centre line
diag = math.atan2(1, 1)
for t in (14, 34, 54):
    pu, pw = -88 + t, 20 + t
    kicker(pu + 2.5, pw - 2.5, -diag, h=2.0, L=6, W=5)
tube(CB + "_Pasaj", chrome, [(-80 + 6, G0 + 2.0, 28 - 6 + 12), (-40 + 6, G0 + 2.0, 68 - 6 + 12)], 0.3, 8)
for t in (0.0, 0.5, 1.0):
    cyl(CB + "_Pasaj", metal, -74 + 40 * t, 34 + 40 * t, G0, G0 + 2.0, 0.2, segs=6)
obox(CB + "_Pasaj", stone, (-56 + 4.2, G0 + 0.8, 52 - 4.2), (40, 1.6, 2.4), yaw=-diag)
obox(CB + "_Pasaj", gold, (-56 + 4.2, G0 + 1.65, 52 - 4.2), (40, 0.1, 2.5), yaw=-diag, coll=False)
obox(CB + "_Pasaj", skate, (-54, G0 + 0.02, 54), (96, 0.06, 16), yaw=-diag, coll=False)
for (pu, pw) in ((-30, 98), (-84, 30)):
    cyl(CB + "_Pasaj", stone, pu, pw, G0, G0 + 1.4, 3.0, segs=16, coll=True)
    palm(pu, pw, G0 + 1.4, group=CB + "_Palmieri")
obox(CB + "_Firme", navy, (-16.5, G0 + 10, 88), (0.5, 3, 16), coll=False)          # over the passage's south-east mouth
text("PASAJUL DIAGONAL", (-16.1, G0 + 10, 88), 1.2, neon_w, CB + "_Firme", yaw=-math.pi / 2)
for ww in (81, 95):
    cyl(CB + "_Firme", navy, -16.5, ww, G0, G0 + 8.5, 0.4, segs=8, coll=True)
# ---- cafe block (0,3): pump track on the west strip
for k in range(7):
    roller(-91, 150 + k * 12, False, h=1.6 + 0.3 * (k % 2), L=5, W=12)
for w_, yaw in ((143, math.pi / 2), (232, -math.pi / 2)):
    wedge(CB + "_PumpTrack", terra, (-91, G0, w_), 6, 26, 3.0, yaw=yaw)
box(CB + "_PumpTrack", skate, -104, -78, G0 - 0.02, G0 + 0.04, 140, 236, coll=False)
obox(CB + "_Firme", navy, (-91, G0 + 9, 139.4), (14, 3, 0.5), coll=False)
text("PUMP TRACK", (-91, G0 + 9, 139.0), 1.4, neon_w, CB + "_Firme")
for uu in (-97, -85):
    cyl(CB + "_Firme", navy, uu, 139.4, G0, G0 + 7.5, 0.4, segs=8, coll=True)
# ---- pharmacy block (1,3): raised terrace with stairs and rails on the east strip
box(CB + "_Terasa", stone, 80, 106, G0, G0 + 4, 152, 212)
box(CB + "_Terasa", gold, 80, 106, G0 + 4, G0 + 4.08, 151.8, 152.2, coll=False)
stairs(82, 104, 144, 152, G0, G0 + 4, 4)
stairs(82, 104, 220, 212, G0, G0 + 4, 4)
tube(CB + "_Terasa", chrome, [(80.4, G0 + 6.2, 156), (80.4, G0 + 6.2, 208)], 0.25, 8)
for ww in (156, 182, 208):
    cyl(CB + "_Terasa", metal, 80.4, ww, G0 + 4, G0 + 6.2, 0.2, segs=6)
for ww in (164, 196):
    cyl(CB + "_Terasa", stone, 98, ww, G0 + 4, G0 + 5.4, 2.6, segs=16, coll=True)
    palm(98, ww, G0 + 5.4, group=CB + "_Palmieri")
kicker(93, 182, 0.0, h=1.6, L=6, W=6, m=terra)

# ---------------------------------------------------------------- escape catapults (launch pads + landing pads)
CA = "Catapulte"


def chevron(group, m, u, w, y, du, dw, size):
    au, aw = -dw, du                     # across
    for s_ in (-1, 1):
        # one arm of the V: from the tip back and to the side
        tu, tw = u + du * size * 0.5, w + dw * size * 0.5
        bu, bw = u - du * size * 0.5 + au * s_ * size * 0.7, w - dw * size * 0.5 + aw * s_ * size * 0.7
        L = math.dist((tu, tw), (bu, bw))
        obox(group, m, ((tu + bu) / 2, y, (tw + bw) / 2), (L, 0.12, size * 0.28), yaw=-math.atan2(bw - tw, bu - tu), coll=False)


CAT_DATA = []
for (pu, pw), (tu, tw), dest in CATAPULTS:
    L = math.dist((pu, pw), (tu, tw))
    du, dw = (tu - pu) / L, (tw - pw) / L
    au, aw = -dw, du
    yaw_d = -math.atan2(dw, du)          # obox: local x along the flight
    tyaw = math.atan2(du, dw)            # text read by someone standing behind the pad, looking along the flight
    y0 = GROUND
    # launch pad: navy drum, gold rim, glowing blue ring, gold chevrons pointing at the destination
    cyl(CA, navy, pu, pw, y0 - 1.0, y0 + 0.8, 7.6, 7.9, segs=32, coll=True)
    cyl(CA, gold, pu, pw, y0 + 0.8, y0 + 0.95, 7.7, segs=32)
    cyl(CA, stone, pu, pw, y0 + 0.8, y0 + 1.0, 6.4, segs=32)
    cyl(CA + "_Neon", neon_b, pu, pw, y0 + 1.0, y0 + 1.06, 5.6, segs=32)
    cyl(CA, navy, pu, pw, y0 + 1.0, y0 + 1.1, 4.6, segs=32)
    for k in (-1, 0, 1):
        chevron(CA + "_Sageti", gold, pu + du * k * 2.6, pw + dw * k * 2.6, y0 + 1.2, du, dw, 3.0)
    # frame over the pad with the name, both faces, and the destination plate
    for s_ in (-1, 1):
        cu, cw = pu + au * s_ * 8.6, pw + aw * s_ * 8.6
        obox(CA, navy, (cu, y0 + 0.6, cw), (3.2, 2.4, 3.2), yaw=yaw_d)
        obox(CA, stone, (cu, y0 + 7.4, cw), (1.8, 11.2, 1.8), yaw=yaw_d)
        obox(CA, gold, (cu, y0 + 6.0, cw), (2.0, 0.4, 2.0), yaw=yaw_d, coll=False)
        blob(CA, gold, cu, y0 + 13.8, cw, 1.1, 1.1, 1.1, 1)
    obox(CA, navy, (pu, y0 + 11.8, pw), (2.2, 2.8, 19.4), yaw=yaw_d, coll=False)
    obox(CA, gold, (pu, y0 + 10.3, pw), (2.3, 0.25, 19.4), yaw=yaw_d, coll=False)
    text("CATAPULTA", (pu - du * 1.15, y0 + 12.0, pw - dw * 1.15), 1.6, neon_w, CA, yaw=tyaw)
    text("CATAPULTA", (pu + du * 1.15, y0 + 12.0, pw + dw * 1.15), 1.6, neon_w, CA, yaw=tyaw + math.pi)
    text(dest, (pu - du * 1.15, y0 + 10.9, pw - dw * 1.15), 0.8, neon_b, CA, yaw=tyaw)
    LIGHTS.append((pu, y0 + 9, pw, 120, 170, 255, 24, "neon"))
    # landing pad: soft terracotta cushion with target rings, low gold posts
    cyl(CA + "_Aterizare", terra, tu, tw, y0 - 1.0, y0 + 0.5, 8.4, 8.8, segs=32, coll=True)
    for r, m in ((7.0, stone), (5.0, terra), (3.0, stone), (1.2, gold)):
        cyl(CA + "_Aterizare", m, tu, tw, y0 + 0.5, y0 + 0.6 + (7.0 - r) * 0.01, r, segs=32)
    for k in range(6):
        a = 2 * math.pi * k / 6
        cyl(CA + "_Aterizare", gold, tu + math.cos(a) * 9.6, tw + math.sin(a) * 9.6, y0 - 0.5, y0 + 1.2, 0.35, segs=8)
    CAT_DATA.append((pu, y0 + 1.1, pw, tu, y0 + 0.6, tw, CAT_PEAK))

# ================================================================ objects + UVs
OBJ = []


def box_uv(me, tile):
    bmx = bmesh.new()
    bmx.from_mesh(me)
    uvl = bmx.loops.layers.uv.verify()
    bmx.normal_update()
    for f in bmx.faces:
        n = f.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        pick = [(1, 2), (0, 2), (0, 1)][ax]
        for l in f.loops:
            co = l.vert.co
            l[uvl].uv = (co[pick[0]] / S / tile, co[pick[1]] / S / tile) if tile else (0, 0)
    bmx.to_mesh(me)
    bmx.free()


for (group, mname), b in BUCKETS.items():
    if not b.faces:
        b.free()
        continue
    bmesh.ops.recalc_face_normals(b, faces=b.faces[:])
    me = bpy.data.meshes.new(f"{group}__{mname}")
    b.to_mesh(me)
    b.free()
    me.materials.append(MATS[mname])
    box_uv(me, MATS[mname]["tile"])
    o = bpy.data.objects.new(f"{group}__{mname}", me)
    scene.collection.objects.link(o)
    OBJ.append(o)
OBJ += TEXTS
BUCKETS.clear()

tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in OBJ)
print("OBJECTS", len(OBJ), "TRIS", tris, "COLLIDERS", len(COLL), "LIGHTS", len(LIGHTS))
print("TOP", sorted(((sum(len(p.vertices) - 2 for p in o.data.polygons), o.name) for o in OBJ), reverse=True)[:6])

mn = [1e9, 1e9, 1e9]; mx = [-1e9, -1e9, -1e9]
for o in OBJ:
    for v in o.data.vertices:
        co = o.matrix_world @ v.co
        r = (-co.x / S, co.z / S, co.y / S)
        mn = [min(a, b_) for a, b_ in zip(mn, r)]
        mx = [max(a, b_) for a, b_ in zip(mx, r)]
print("BBOX", [round(c, 2) for c in mn], [round(c, 2) for c in mx])


def fmt(v):
    s = ("%.2f" % v).rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


SRC = os.path.join(HERE, "..", "..", "src", "server", "Services")
if EXPORT:
    out = ["--!strict", "-- GENERATED by blender/insule/palm_civic.py - do not edit by hand.",
           "-- Local frame: origin = Palm Civic town centre (D.Origin), x = east, z = south, studs.", "local D = {}",
           "D.Origin = Vector3.new(%d, %d, %d)" % (OX, OY, OZ),
           "D.BoxMin = Vector3.new(%s, %s, %s)" % tuple(fmt(c) for c in mn),
           "D.BoxMax = Vector3.new(%s, %s, %s)" % tuple(fmt(c) for c in mx),
           "-- cx, cy, cz, sx, sy, sz, yaw, roll: CFrame.new(c) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(0, 0, roll)",
           "D.Colliders = {"]
    vals = [v for c in COLL for v in c]
    for i in range(0, len(vals), 16):
        out.append("\t" + ", ".join(fmt(v) for v in vals[i:i + 16]) + ",")
    out += ["}", "-- x, y, z, r, g, b, range", "D.Lights = {"]
    for l in LIGHTS:
        out.append("\t{ %s, %s, %s, %d, %d, %d, %d }," % (fmt(l[0]), fmt(l[1]), fmt(l[2]), l[3], l[4], l[5], l[6]))
    out += ["}", "-- escape catapults: pad x, y, z (top), landing x, y, z, flight peak above the street", "D.Catapults = {"]
    for c in CAT_DATA:
        out.append("\t{ %s }," % ", ".join(fmt(v) for v in c))
    out += ["}", "-- terrain boxes to clear: x0, y0, z0, x1, y1, z1", "D.Carve = {"]
    for c in CARVE:
        out.append("\t{ %s }," % ", ".join(fmt(v) for v in c))
    out += ["}", "-- Blender material -> colour, Roblox material hint, textured", "D.Materials = {"]
    for name, (rgb, kind, tex) in COLORS.items():
        out.append('\t%s = { Color3.fromRGB(%d, %d, %d), "%s", %s },' % (name, rgb[0], rgb[1], rgb[2], kind, "true" if tex else "false"))
    out += ["}", "return D", ""]
    with open(os.path.join(SRC, "PalmCivicData.luau"), "w", encoding="utf-8", newline="\n") as fh:
        fh.write("\n".join(out))
    bpy.ops.object.select_all(action="DESELECT")
    for o in OBJ:
        o.select_set(True)
    bpy.ops.export_scene.fbx(filepath=os.path.join(HERE, "palm_civic.fbx"), use_selection=True, object_types={"MESH"},
                             apply_unit_scale=True, path_mode="COPY", embed_textures=True)
    print("EXPORTED")
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "palm_civic.blend"))
if not argv:
    sys.exit(0)

# ================================================================ preview only: terrain, sea, buildings, link roads, light
SEA = -float(os.environ.get("PV_SEA", "12"))  # preview sea surface: 12 studs below the streets (raised islands)
sand = mat("PV_Nisip", (240, 214, 160), rough=1)
rockp = mat("PV_Stanca", (176, 150, 132), rough=1)
grass = mat("PV_Iarba", (112, 176, 90), rough=1)
sea = mat("PV_Mare", (30, 150, 185), rough=0.05)
seab = mat("PV_FundMare", (60, 140, 150), rough=1)
bmat = [mat("PV_Cladire%d" % i, c, rough=0.6) for i, c in enumerate(((255, 182, 193), (152, 230, 210), (200, 180, 240), (255, 210, 170), (120, 210, 230), (245, 240, 230)))]
win = mat("PV_Geamuri", (140, 215, 255), rough=0.1, emit=1.2)
def in_town(u, w):
    """Inside the town's rounded rectangle (asphalt), where the game keeps its terrain below the road."""
    pad = 2.0                            # keeps the kerb of the verge visible
    if abs(u) >= HX + pad or abs(w) >= HZ + pad:
        return False
    du, dw = max(abs(u) - (HX - R_OUT), 0.0), max(abs(w) - (HZ - R_OUT), 0.0)
    return du * du + dw * dw < (R_OUT + pad) ** 2


def terrain_cell(m, u, w, top):
    """One 8-stud preview terrain cell; near the town it is cut into 2-stud pieces so it never covers the road."""
    if abs(u) > HX + ST or abs(w) > HZ + ST:
        box("PV_Teren", m, u - ST / 2, u + ST / 2, min(-6, SEA - 18), top, w - ST / 2, w + ST / 2, coll=False)
        return
    n = int(ST / 2)
    for a in range(n):
        u0 = u - ST / 2 + a * 2
        run = None
        for b_ in range(n + 1):
            w0 = w - ST / 2 + b_ * 2
            ok = b_ < n and not in_town(u0 + 1, w0 + 1)
            if ok and run is None:
                run = w0
            elif not ok and run is not None:
                box("PV_Teren", m, u0, u0 + 2, min(-6, SEA - 18), top, run, w0, coll=False)
                run = None


for i, row in enumerate(grid):
    for j, ch in enumerate(row):
        u, w = X0 + j * ST - OX, Z0 + i * ST - OZ
        if abs(u) < HX - 4 and abs(w) < HZ - 4:
            continue
        if any(c[0] - 4 < u < c[3] + 4 and c[2] - 4 < w < c[5] + 4 and c[4] > 0 for c in CARVE):
            continue   # the game carves this terrain away (tunnel trench)
        if ch == "g":
            terrain_cell(grass, u, w, GROUND)
        elif ch == "s":
            wet = any(cell(u + du * ST, w + dw * ST) == "~" for du in (-1, 0, 1) for dw in (-1, 0, 1))
            if SEA < -2:                 # raised island: a rocky bank at the water, sand slope above it
                near = any(cell(u + du * ST, w + dw * ST) == "~" for du in (-2, -1, 0, 1, 2) for dw in (-2, -1, 0, 1, 2))
                if wet:
                    terrain_cell(rockp, u, w, SEA + 3.5)
                elif near:
                    terrain_cell(sand, u, w, (SEA + 3.5 + 1.4) / 2)
                else:
                    terrain_cell(sand, u, w, 1.4)
            else:
                terrain_cell(sand, u, w, 0.6 if wet else 1.4)
box("PV_Mare", sea, -1400, 1400, SEA - 0.9, SEA - 0.8, -1400, 1400, coll=False)
box("PV_Mare", seab, -1400, 1400, SEA - 16, SEA - 15, -1400, 1400, coll=False)
# bridges: link road from the town edge to the coast, then the Blender bridge kit (same segment the game repeats)
exec(open(os.path.join(HERE, "pod_kit.py"), encoding="utf-8").read())
for lw, su in LINKS:
    u = HX
    while (cell(su * (u + 8), lw + 24) in "gs" or cell(su * (u + 8), lw - 24) in "gs") and u < 300:
        u += 8
    a_, b_ = sorted((su * HX, su * (u + 8)))
    box("PV_Pod", asph, a_, b_, -1, 0.2, lw - 13, lw + 13, coll=False)
    box("PV_Pod", POD_M["deck"], a_, b_, SEA - 18, -1, lw - 15, lw + 15, coll=False)   # embankment under the link road
    box("PV_Pod", curb, a_, b_, 0.2, 1.4, lw - 15, lw - 13, coll=False)
    box("PV_Pod", curb, a_, b_, 0.2, 1.4, lw + 13, lw + 15, coll=False)
    start, end = u + 2, 380
    n = max(1, round((end - start) / POD_SEG))
    L = (end - start) / n
    for k in range(n):
        pod_segment(su * (start + (k + 0.5) * L), lw, 0.0, L, 0.1, "bulevard" if lw == BOUL else "linie", prefix="PV_Pod")
PV_WALLS = [stone, terra, sage, cream]
for (bu, bw) in BLOCKS:
    if (bu, bw) == GARAGE or (bu, bw) in CUSTOM_BLOCKS:
        continue
    if (bu, bw) in LANDMARKS:
        name, W, D, H = LANDMARKS[(bu, bw)]
        a_, b_, c_, d_ = footprint((bu, bw), 0)
        building(R4(a_, b_, c_, d_), 1 + H, rng.choice(PV_WALLS), grp="PV_Cladiri")
    else:
        for lu in (-25, 25):
            for lw in (-25, 25):
                W, D, H = rng.uniform(26, 40), rng.uniform(26, 40), rng.uniform(16, 50)
                building(R4(bu + lu - W / 2, bu + lu + W / 2, bw + lw - D / 2, bw + lw + D / 2), 1 + H, rng.choice(PV_WALLS), grp="PV_Cladiri")
for (group, mname), b in BUCKETS.items():
    me = bpy.data.meshes.new(group + mname)
    b.to_mesh(me)
    b.free()
    me.materials.append(MATS[mname])
    o = bpy.data.objects.new("PV_" + group + "__" + mname, me)
    scene.collection.objects.link(o)

world = bpy.data.worlds.new("Cer")
scene.world = world
world.use_nodes = True
nt = world.node_tree
sky = nt.nodes.new("ShaderNodeTexSky")
for attr, val in (("sky_type", "MULTIPLE_SCATTERING"), ("sun_elevation", math.radians(10)), ("sun_rotation", math.radians(250))):
    try:
        setattr(sky, attr, val)
    except Exception:
        pass
nt.links.new(sky.outputs["Color"], nt.nodes["Background"].inputs["Color"])
nt.nodes["Background"].inputs["Strength"].default_value = 0.45
sun = bpy.data.objects.new("Soare", bpy.data.lights.new("Soare", "SUN"))
sun.data.energy = 3.0
sun.data.color = (1.0, 0.74, 0.56)
sun.data.angle = math.radians(2)
sun.rotation_euler = (math.radians(70), 0, math.radians(200))
scene.collection.objects.link(sun)
for l in LIGHTS:
    o = bpy.data.objects.new("L", bpy.data.lights.new("L", "POINT"))
    o.data.energy = {"lamp": 120, "under": 90, "flood": 900, "neon": 300, "pod": 140}[l[7]]
    o.data.color = (l[3] / 255, l[4] / 255, l[5] / 255)
    o.data.shadow_soft_size = 0.3
    o.location = B(l[0], l[1], l[2])
    scene.collection.objects.link(o)

scene.render.engine = "CYCLES"
try:
    prefs = bpy.context.preferences.addons["cycles"].preferences
    prefs.compute_device_type = "OPTIX"
    prefs.get_devices()
    for d in prefs.devices:
        d.use = True
    scene.cycles.device = "GPU"
except Exception as e:
    print("GPU", e)
HD = "hd" in argv                         # -- hd: full quality; default is a light, cheap render
CAM_ONLY = "camere" in argv               # -- camere: place every shot's camera, render nothing
scene.cycles.samples = 80 if HD else 20
scene.cycles.use_denoising = True
scene.render.resolution_x, scene.render.resolution_y = (1600, 900) if HD else (960, 540)
scene.view_settings.view_transform = "AgX"
try:
    scene.view_settings.look = "AgX - Punchy"
except Exception:
    pass


def shot(name, pos, target, lens=28, exposure=0.0, hide=()):
    cam = bpy.data.objects.new("Cam_" + name, bpy.data.cameras.new("Cam_" + name))
    scene.collection.objects.link(cam)
    cam.location = B(*pos)
    cam.rotation_euler = (B(*target) - B(*pos)).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = lens
    cam.data.clip_start = 0.05
    cam.data.clip_end = 3000
    scene.camera = cam
    scene.view_settings.exposure = exposure
    if CAM_ONLY:
        return
    hidden = [o for o in scene.objects if any(o.name.startswith(h) for h in hide)]
    for o in hidden:
        o.hide_render = True
    scene.render.filepath = os.path.join(HERE, "palm_%s.png" % name)
    bpy.ops.render.render(write_still=True)
    for o in hidden:
        o.hide_render = False
    print("SHOT", scene.render.filepath)


SHOTS = {
    "dbg_pas": lambda: shot("dbg_pas", (-150, 10, 2), (-100, 10, 0), 24),
    "dbg_est": lambda: shot("dbg_est", (215, 22, -120), (130, 4, -126), 24),
    "dbg_sus": lambda: shot("dbg_sus", (-10, 330, 0.5), (-10, 0, 0), 30),
    "traseu": lambda: shot("traseu", (-150, 120, 200), (-30, 0, -40), 26, hide=("PV_PV_Cladiri",)),
    "curte": lambda: shot("curte", (-8, 24, -64), (-80, 2, -64), 24),
    "pasarela": lambda: shot("pasarela", (-60, 10, 8), (-100, 12, 0), 24),
    "acoperisuri": lambda: shot("acoperisuri", (0, 34, -10), (80, 6, -70), 26),
    "diagonal": lambda: shot("diagonal", (6, 30, 112), (-62, 2, 42), 24),
    "pumptrack": lambda: shot("pumptrack", (-60, 22, 250), (-92, 2, 180), 24),
    "catapulta": lambda: shot("catapulta", (-150, 12, -236), (-128, 7, -278), 26),
    "catapulta2": lambda: shot("catapulta2", (212, 12, 226), (192, 6, 196), 24),
    "pod": lambda: shot("pod", (300, 45, 95), (200, 0, 0), 26),
    "pod_nord": lambda: shot("pod_nord", (300, 40, -40), (200, 0, -126), 26),
    "aerian": lambda: shot("aerian", (380, 320, 470), (0, 0, 0), 30),
    "strada": lambda: shot("strada", (-118, 9, -6), (60, 7, 4), 26),
    "politie": lambda: shot("politie", (-20, 14, -262), (-60, 10, -215), 26),
    "stunt": lambda: shot("stunt", (190, 30, 250), (0, 4, 305), 26),
    "arcada": lambda: shot("arcada", (-250, 10, 6), (-150, 18, 0), 30),
    "latura": lambda: shot("latura", (150, 22, -150), (126, 1, 20), 30),
    "colt": lambda: shot("colt", (55, 70, -140), (108, 0, -232), 26, hide=("PV_PV_Cladiri",)),
    "intersectie": lambda: shot("intersectie", (-40, 45, -60), (0, 0, -124), 26, hide=("PV_PV_Cladiri",)),
    "statie": lambda: shot("statie", (-38, 8, 4), (-72, 6, -17), 26),
    "muzeu": lambda: shot("muzeu", (95, 12, -262), (45, 8, -226), 26),
    "est": lambda: shot("est", (250, 14, -110), (150, 12, -126), 30),
    "parc_sus": lambda: shot("parc_sus", (40, 150, 440), (20, 0, 300), 30),
    "sud": lambda: shot("sud", (0, 10, 236), (0, 4, 300), 26),
    "nord": lambda: shot("nord", (40, 70, -400), (0, 0, -250), 28),
}
for a in (SHOTS if CAM_ONLY else argv):
    if a in SHOTS:
        SHOTS[a]()
# the whole preview scene (terrain, sea, stand-in buildings, cameras) to open and check in Blender
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "palm_civic_preview.blend"))
