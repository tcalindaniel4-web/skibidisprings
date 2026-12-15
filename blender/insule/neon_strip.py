# Neon Strip island - stylized street level, stunt park and underground garage, built on the EXISTING game layout.
# Run:  blender --background --python neon_strip.py -- [shots...]     (ROBLOX_EXPORT=1 -> neon_strip.fbx + Luau data)
#
# Design frame (studs, Roblox axes): u = east (+X), w = south (+Z), y = up; origin = town centre (3295, 300, 63).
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
OX, OY, OZ = 3295, 300, 63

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


# ================================================================ town layout (must match MapBuilders.luau)
BLOCK, ROAD = 100, 26
HX, HZ = 139, 202
RU = [-126, 0, 126]
RW = [-189, -63, 63, 189]
BOUL = -63
FILLET = 60
R_OUT = FILLET + ROAD / 2
R_IN = FILLET - ROAD / 2
BLOCKS = [(-63, -126), (63, -126), (-63, 0), (63, 0), (-63, 126), (63, 126)]  # (0,0) (1,0) (0,1) (1,1) (0,2) (1,2)
GARAGE = (63, 0)
LANDMARKS = {(-63, -126): ("Mall-ul Neon", 88, 76, 30), (63, -126): ("Electronice Neon", 50, 40, 20),
             (-63, 126): ("Cinema Retro", 60, 48, 24), (63, 126): ("Arcade Pixel", 44, 36, 16)}

def footprint(key, pad=2.5):
    bu, bw = key
    name, W, D, H = LANDMARKS[key]
    cu, cw = bu + (12 if bu < 0 else -12), bw + (12 if bw < 0 else -12)
    return (cu - W / 2 - pad, cu + W / 2 + pad, cw - D / 2 - pad, cw + D / 2 + pad)


FOOT = [footprint(k) for k in LANDMARKS]


def on_landmark(u, w, r=0.0):
    return any(a - r < u < b + r and c - r < w < d + r for a, b, c, d in FOOT)


RAMP_U, RAMP_W = 63, 11               # garage ramp centre u, half width (block (1,1))
RAMP_W0, RAMP_W1 = 50, -40            # from the south curb (street level) down to the garage floor
HOLE = (RAMP_U - RAMP_W - 1.5, RAMP_U + RAMP_W + 1.5, 0, 50)   # open pit in the block (u0, u1, w0, w1)
FLOOR = -20.0                          # underground floor level (Y = 280)
CEIL = -2.4                            # underground ceiling top (the asphalt bottom is -1)
SEA_DROP = float(os.environ.get("PV_SEA", "12"))   # sea surface this far below the streets (raised islands)
GROUND = 2.0                           # island grass surface (terrain stays in Roblox)


def garage_y(w):
    t = (RAMP_W0 - w) / (RAMP_W0 - RAMP_W1)
    return 0.2 + (FLOOR - 0.2) * min(max(t, 0), 1)


def sloped(group, m, u, wa, wb, ya, yb, width, thick=1.0, coll=True):
    """Slab from (wa, ya) to (wb, yb) along w, centred at u, top surface on the line."""
    L = math.hypot(wa - wb, ya - yb)
    # local +x along -w (yaw 90 deg); roll tilts +x up by the slope towards -w
    ang = math.atan2(yb - ya, wa - wb)
    obox(group, m, (u, (ya + yb) / 2 - thick / 2 * math.cos(ang), (wa + wb) / 2 - thick / 2 * math.sin(ang)), (L + 0.1, thick, width),
         yaw=math.pi / 2, roll=ang, coll=coll)


# ---------------------------------------------------------------- asphalt
G = "Strada"
town = rrect(0, 0, HX, HZ, R_OUT, 12)
h0, h1, hw0, hw1 = HOLE
for piece in (clip(town, -1e6, 1e6, -1e6, hw0), clip(town, -1e6, 1e6, hw1, 1e6),
              clip(town, -1e6, h0, hw0, hw1), clip(town, h1, 1e6, hw0, hw1)):
    prism(G, asph, piece, -1.0, 0.2)
    poly_colliders(piece, -1.0, 0.2, 8)

# lane dashes, boulevard double line, crosswalks, cat-eye neon studs, manholes
STUD = neon_c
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
for u, w in ((-126, -120), (0, 30), (126, 100), (0, -150), (-60, 189), (60, -189), (-126, 20)):
    cyl("Strada_Detalii", metal, u + 4, w, 0.2, 0.28, 1.6, segs=16, smooth=False)

# ---------------------------------------------------------------- sidewalks, curbs, planters
GS = "Trotuar"
inner_town = rrect(0, 0, HX - ROAD, HZ - ROAD, R_IN, 12)
inner_town2 = rrect(0, 0, HX - ROAD - 1.2, HZ - ROAD - 1.2, R_IN - 1.2, 12)
TREES, LAMPS = [], []
for bu, bw in BLOCKS:
    u0, u1, w0, w1 = bu - 50, bu + 50, bw - 50, bw + 50
    outer = clip(inner_town, u0, u1, w0, w1)
    top = clip(inner_town2, u0 + 1.2, u1 - 1.2, w0 + 1.2, w1 - 1.2)
    for i in range(len(outer)):          # curb: thin walls along the block outline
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
        if (bu, bw) == GARAGE and HOLE[0] - 0.5 < mu < HOLE[1] + 0.5 and mw > 49:
            continue   # the ramp mouth: no curb
        if (bu, bw) == GARAGE and mw > 49 and (mu < HOLE[0] or mu > HOLE[1]) and min(a[0], b_[0]) < HOLE[1] and max(a[0], b_[0]) > HOLE[0]:
            # split the south curb around the ramp mouth
            for s0, s1 in ((min(a[0], b_[0]), HOLE[0]), (HOLE[1], max(a[0], b_[0]))):
                if s1 - s0 > 0.1:
                    box(GS, curb, s0, s1, 0.2, 1.0, 48.8, 50, coll=False)
            continue
        obox(GS, curb, (cu, 0.6, cw), (L + 0.05, 0.8, 1.2), yaw=yaw, coll=False)
    if (bu, bw) == GARAGE:
        for piece in (clip(top, -1e6, HOLE[0], -1e6, 1e6), clip(top, HOLE[1], 1e6, -1e6, 1e6), clip(top, HOLE[0], HOLE[1], -1e6, HOLE[2])):
            prism(GS, paver_p, piece, 0.2, 0.95)
        for piece in (clip(outer, -1e6, HOLE[0], -1e6, 1e6), clip(outer, HOLE[1], 1e6, -1e6, 1e6), clip(outer, HOLE[0], HOLE[1], -1e6, HOLE[2])):
            poly_colliders(piece, 0.2, 1.0, 6)
    else:
        prism(GS, paver, top, 0.2, 0.95)
        poly_colliders(outer, 0.2, 1.0, 6)
    for side in range(4):                # street palms on the long edges
        for k in (-24, 24):
            pu, pw = [(bu + k, bw - 47.4), (bu + k, bw + 47.4), (bu - 47.4, bw + k), (bu + 47.4, bw + k)][side]
            if (bu, bw) == GARAGE:
                continue
            if not clip(inner_town, pu - 3, pu + 3, pw - 3, pw + 3) or len(clip(inner_town, pu - 3, pu + 3, pw - 3, pw + 3)) < 4:
                continue
            if not on_landmark(pu, pw, 2.4):
                TREES.append((pu, pw))
    for su in (-1, 1):                   # lamps at the block corners
        for sw in (-1, 1):
            pu, pw = bu + su * 47, bw + sw * 47
            pc = clip(inner_town, pu - 1.5, pu + 1.5, pw - 1.5, pw + 1.5)
            if len(pc) < 4 or abs(poly_area(pc)) < 8.9:
                continue
            if not on_landmark(pu, pw, 1.0):
                LAMPS.append((pu, pw, su, sw))


def palm(u, w, y, h=None, group="Vegetatie", lean=None):
    h = h or rng.uniform(17, 24)
    lean = rng.uniform(0, math.tau) if lean is None else lean
    lu, lw = math.cos(lean) * h * 0.16, math.sin(lean) * h * 0.16
    pts = [(u + lu * t * t, y + h * t, w + lw * t * t) for t in (i / 8 for i in range(9))]
    tube(group, trunk, pts, [1.0 - 0.45 * i / 8 for i in range(9)], segs=8)
    for i in range(1, 8):   # trunk rings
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


def planter_palm(u, w, y=0.95):
    cyl("Trotuar_Jardiniere", cream, u, w, y, y + 1.25, 2.2, 2.0, segs=16, coll=True)
    cyl("Trotuar_Jardiniere", soil, u, w, y + 1.05, y + 1.3, 1.8, segs=16)
    cyl("Trotuar_Jardiniere", neon_p if int(u + w) % 2 else neon_c, u, w, y + 1.25, y + 1.4, 2.05, 2.05, segs=16)
    palm(u, w, y + 1.25)


def lamp(u, w, y, du, dw, color, group="Mobilier_Felinare"):
    """Chunky retro street lamp: teal pole, curved arm, neon ring under the head."""
    cyl(group, teal_d, u, w, y, y + 1.2, 1.0, 0.75, segs=12)
    cyl(group, teal_d, u, w, y, y + 17, 0.42, 0.34, segs=10)
    cyl(group, chrome, u, w, y + 6, y + 6.4, 0.55, segs=10)
    L = math.hypot(du, dw)
    du, dw = du / L, dw / L
    tube(group, teal_d, [(u, y + 16.5, w), (u + du * 1.6, y + 18.0, w + dw * 1.6), (u + du * 4.2, y + 18.2, w + dw * 4.2)], 0.3, 8)
    hu, hw = u + du * 4.6, w + dw * 4.6
    cyl(group, teal_d, hu, hw, y + 17.2, y + 18.6, 1.6, 0.5, segs=14)
    cyl(group, bulb, hu, hw, y + 16.9, y + 17.25, 1.3, 1.5, segs=14)
    cyl(group, color, hu, hw, y + 17.25, y + 17.55, 1.75, 1.75, segs=14)
    LIGHTS.append((hu, y + 16.6, hw, 255, 226, 170, 36, "lamp"))
    collide((u, y + 8.5, w), (0.9, 17, 0.9))


for (u, w) in TREES:
    planter_palm(u, w)
for i, (u, w, su, sw) in enumerate(LAMPS):
    lamp(u, w, 0.95, su, sw, neon_p if i % 2 else neon_c)


def bench(u, w, yaw, y=0.95, group="Mobilier"):
    R = rot(yaw)
    for x in (-2.6, 2.6):
        p = R @ Vector((x, 0, 0))
        obox(group, metal, (u + p.x, y + 0.9, w + p.z), (0.4, 1.8, 2.0), yaw, coll=False)
    obox(group, wood, (u, y + 1.9, w), (6.4, 0.35, 2.0), yaw, coll=False)
    p = R @ Vector((0, 0, 0.9))
    obox(group, wood, (u + p.x, y + 3.0, w + p.z), (6.4, 1.6, 0.3), yaw, coll=False)
    collide((u, y + 1.5, w), (6.4, 3, 2.2), yaw)


def bin_(u, w, y=0.95):
    cyl("Mobilier", teal, u, w, y, y + 3.2, 1.0, 1.1, segs=12, coll=True)
    cyl("Mobilier", metal, u, w, y + 3.2, y + 3.5, 1.15, 0.9, segs=12)


def hydrant(u, w, y=0.95):
    cyl("Mobilier", coral, u, w, y, y + 2.6, 0.55, 0.5, segs=10)
    blob("Mobilier", coral, u, y + 2.7, w, 0.6, 0.5, 0.6, 1)
    for a in (0, math.pi):
        tube("Mobilier", coral, [(u, y + 1.8, w), (u + math.cos(a) * 0.9, y + 1.8, w + math.sin(a) * 0.9)], 0.22, 6)


for bu in (-63, 63):                     # benches, bins, hydrants along the boulevard
    for bw, side in ((-126, 1), (0, -1)):
        ew = bw + side * 47.0
        for k in (-36, 0, 36):
            if (bu, bw) == GARAGE and HOLE[0] - 4 < bu + k + 8 < HOLE[1] + 4:
                continue
            if (bu, bw) == (-63, 0) and -82 < bu + k + 8 < -48:
                continue   # bus stop
            if not on_landmark(bu + k + 8, ew, 3.5):
                bench(bu + k + 8, ew, math.pi if side > 0 else 0.0)
            if not on_landmark(bu + k - 2, ew, 1.5):
                bin_(bu + k - 2, ew)
        if not on_landmark(bu - 40, ew, 1.0):
            hydrant(bu - 40, ew)
# bus stop on the boulevard (block (0,1) north edge)
BS = "Mobilier_Statie"
box(BS, teal_d, -80, -50, 0.95, 1.4, -49.5, -44.5)
for u in (-79, -51):
    box(BS, teal_d, u - 0.4, u + 0.4, 1.4, 10.5, -45.4, -44.6, coll=False)
obox(BS, coral, (-65, 10.9, -46.8), (32, 0.8, 6.5), coll=False)
box(BS, glass, -78.5, -51.5, 1.4, 9.8, -44.9, -44.6, coll=True)
obox(BS, neon_c, (-65, 10.3, -49.9), (30, 0.3, 0.3), coll=False)
bench(-65, -46.0, 0.0, group=BS)
obox(BS, cream, (-82, 6, -47), (1.2, 10, 4), coll=True)
text("STATIA NEON", (-82, 9.5, -49.3), 1.0, neon_p, BS)

# ---------------------------------------------------------------- garage block (1,1): plaza with the ramp pit
GG = "Subteran_Intrare"
ru0, ru1 = RAMP_U - RAMP_W, RAMP_U + RAMP_W
for uu in (ru0 - 0.75, ru1 + 0.75):     # trench side walls + parapets with neon rail
    box(GG, conc, uu - 0.75, uu + 0.75, FLOOR, 0.95, RAMP_W1 - 2, RAMP_W0)
    box(GG, plum, uu - 0.75, uu + 0.75, 0.95, 3.6, HOLE[2], RAMP_W0 - 3)
    tube(GG, neon_p, [(uu, 3.8, HOLE[2] + 0.5), (uu, 3.8, RAMP_W0 - 3.5)], 0.18, 6)
box(GG, plum, ru0 - 1.5, ru1 + 1.5, 0.95, 3.6, HOLE[2] - 1.5, HOLE[2])
tube(GG, neon_p, [(ru0 - 0.7, 3.8, HOLE[2] - 0.7), (ru1 + 0.7, 3.8, HOLE[2] - 0.7)], 0.18, 6)
N = 12
for k in range(N):
    wa = RAMP_W0 + (RAMP_W1 - RAMP_W0) * k / N
    wb = RAMP_W0 + (RAMP_W1 - RAMP_W0) * (k + 1) / N
    sloped(GG + "_Rampa", asph, RAMP_U, wa, wb, garage_y(wa), garage_y(wb), 2 * RAMP_W)
    if k % 2 == 0:
        sloped(GG + "_Rampa", line_y, RAMP_U, wa, wb, garage_y(wa) + 0.06, garage_y(wb) + 0.06, 0.6, thick=0.1, coll=False)
PG = "Subteran_Portal"                  # entrance portal over the ramp mouth
for uu in (ru0 - 3, ru1 + 3):
    box(PG, teal_d, uu - 1.5, uu + 1.5, 0.95, 16, RAMP_W0 - 3, RAMP_W0)
obox(PG, teal_d, (RAMP_U, 17.5, RAMP_W0 - 1.5), (2 * RAMP_W + 9, 4, 4), coll=False)
obox(PG, plum, (RAMP_U, 17.5, RAMP_W0 + 0.6), (2 * RAMP_W + 6, 3, 0.4), coll=False)
text("GARAJ NEON", (RAMP_U, 17.5, RAMP_W0 + 0.9), 2.2, neon_c, PG, yaw=math.pi)
tube(PG, neon_p, [(ru0 - 1.4, 15.4, RAMP_W0 + 0.6), (ru1 + 1.4, 15.4, RAMP_W0 + 0.6)], 0.2, 6)
for u, w in ((22, -38), (22, 38), (104, -38), (104, 38)):
    planter_palm(u, w)
bench(30, -8, math.pi / 2)
bench(96, -8, -math.pi / 2)
cyl(GG, plum, 98, 22, 0.95, 12, 1.6, 1.3, segs=14, coll=True)
cyl(GG, neon_c, 98, 22, 12, 12.4, 1.8, segs=14)
CARVE.append((ru0 - 2, FLOOR - 1, HOLE[2], ru1 + 2, 1.0, RAMP_W0))

# ---------------------------------------------------------------- underground hall + tunnel to the stunt park
UG = "Subteran_Garaj"
HU0, HU1, HW0, HW1 = -112, 112, -128, -40
TU = 12   # tunnel half width
box(UG, asph, HU0 - 2, HU1 + 2, FLOOR - 1.0, FLOOR, HW0 - 2, HW1 + 2)          # floor
box(UG, conc, HU0 - 2, HU1 + 2, CEIL - 0.8, CEIL, HW0 - 2, HW1 + 2)            # ceiling
box(UG, tile_m, HU0 - 2, HU0, FLOOR, CEIL, HW0, HW1)
box(UG, tile_m, HU1, HU1 + 2, FLOOR, CEIL, HW0, HW1)
box(UG, tile_m, HU0 - 2, ru0 - 1.5, FLOOR, CEIL, HW1, HW1 + 2)
box(UG, tile_m, ru1 + 1.5, HU1 + 2, FLOOR, CEIL, HW1, HW1 + 2)
box(UG, tile_m, HU0 - 2, -TU, FLOOR, CEIL, HW0 - 2, HW0)
box(UG, tile_m, TU, HU1 + 2, FLOOR, CEIL, HW0 - 2, HW0)
box(UG, conc, ru0 - 1.5, ru1 + 1.5, -2.2, -1.0, RAMP_W1, HOLE[2], coll=True)  # roof over the covered ramp
for u0_, u1_ in ((HU0, HU0 + 0.1), (HU1 - 0.1, HU1)):
    box(UG + "_Dungi", coral, u0_, u1_, FLOOR + 3, FLOOR + 4.2, HW0, HW1, coll=False)
    box(UG + "_Dungi", mustard, u0_, u1_, FLOOR + 4.2, FLOOR + 5.0, HW0, HW1, coll=False)
for u in range(-96, 97, 32):
    for w in (-106, -62):
        if (abs(u) < 14 and w == -106) or (ru0 - 3 < u < ru1 + 3 and w == -62):
            continue
        box(UG + "_Stalpi", conc, u - 1.5, u + 1.5, FLOOR, CEIL - 0.8, w - 1.5, w + 1.5)
        box(UG + "_Stalpi", mustard, u - 1.55, u + 1.55, FLOOR, FLOOR + 3, w - 1.55, w + 1.55, coll=False)
        for k in range(3):
            box(UG + "_Stalpi", ramp_k, u - 1.6, u + 1.6, FLOOR + 0.4 + k, FLOOR + 0.8 + k, w - 1.6, w + 1.6, coll=False)
for u in range(-108, 109, 12):
    for w0_, w1_ in ((HW0 + 1, HW0 + 17), (HW1 - 17, HW1 - 1)):
        if abs(u) < 16 or (ru0 - 3 < u < ru1 + 3 and w0_ > -60):
            continue
        box(UG + "_Linii", line_w, u - 0.25, u + 0.25, FLOOR, FLOOR + 0.06, w0_, w1_, coll=False)
for w in (-115, -84, -53):
    box(UG + "_Neon", neon_v if w == -84 else neon_c, HU0 + 4, HU1 - 4, CEIL - 1.2, CEIL - 0.8, w - 0.3, w + 0.3, coll=False)
    for u in range(-100, 101, 50):
        LIGHTS.append((u, CEIL - 1.6, w, 200, 150, 255, 30, "under"))
for u in (-70, -30, 30):
    wedge(UG + "_Linii", line_w, (u, FLOOR, -84), 5, 3, 0.05, yaw=0, coll=False)
text("P", (-100, -9, HW0 + 0.4), 6, neon_c, UG, yaw=math.pi)
for u in range(-102, 103, 12):
    for w in (HW0 + 3, HW1 - 3):
        if abs(u) < 16 or (ru0 - 3 < u < ru1 + 3 and w > -60):
            continue
        box(UG + "_Linii", mustard, u + 1.5, u + 10.5, FLOOR, FLOOR + 0.6, w - 0.6, w + 0.6, coll=False)
for u, w, yaw in ((-TU - 6, HW0 + 0.3, math.pi), (ru1 + 4, HW1 - 0.3, 0.0)):
    obox(UG + "_Semne", metal, (u, CEIL - 3.2, w + (0.3 if yaw else -0.3)), (9, 2.4, 0.4), coll=False)
    text("IESIRE", (u, CEIL - 3.2, w + (0.55 if yaw else -0.55)), 1.3, neon_p, UG + "_Semne", yaw=yaw)
for u in (-80, -20, 40, 95):
    LIGHTS.append((u, FLOOR + 10, -84, 255, 210, 160, 40, "under"))
text("NIVEL -1", (60, -10, HW0 + 0.4), 2.6, cream, UG, yaw=math.pi)
CARVE.append((HU0 - 3, FLOOR - 2, HW0 - 3, HU1 + 3, -1.2, HW1 + 3))

TW0, TW1, TRAMP = HW0, -262, -190     # tunnel: flat from the hall to TRAMP, then up to the park at TW1
PARK_Y = 2.4


def tunnel_y(w):
    if w >= TRAMP:
        return FLOOR
    return FLOOR + (PARK_Y - FLOOR) * min((TRAMP - w) / (TRAMP - TW1), 1)


TG = "Subteran_Tunel"
box(TG, asph, -TU - 2, TU + 2, FLOOR - 1, FLOOR, TRAMP, TW0)
box(TG, conc, -TU - 2, TU + 2, CEIL - 0.8, CEIL, TRAMP, TW0)
for su in (-1, 1):
    a_, b_ = sorted((su * TU, su * (TU + 2)))
    box(TG, tile_m, a_, b_, FLOOR, CEIL, TRAMP, TW0)
    a_, b_ = sorted((su * (TU - 0.15), su * TU))
    box(TG + "_Neon", neon_p if su < 0 else neon_c, a_, b_, FLOOR + 6, FLOOR + 6.4, TRAMP, TW0, coll=False)
N = 14
MOUTH = TW1
for k in range(N):
    wa = TRAMP + (TW1 - TRAMP) * k / N
    wb = TRAMP + (TW1 - TRAMP) * (k + 1) / N
    ya, yb = tunnel_y(wa), tunnel_y(wb)
    sloped(TG + "_Rampa", conc, 0, wa, wb, ya, yb, 2 * TU)
    roof = max(ya, yb) + 13
    covered = roof < 1.0
    for su in (-1, 1):
        a_, b_ = sorted((su * TU, su * (TU + 2)))
        box(TG, tile_m if covered else plum, a_, b_, min(ya, yb) - 1, roof if covered else PARK_Y + 3.2, wb, wa)
    if covered:
        box(TG, conc, -TU - 2, TU + 2, roof - 0.8, roof, wb, wa)
        if wb < -HZ - 1.6:   # outside the town: grass on top of the buried tunnel
            box(TG + "_Acoperis", grassv, -TU - 2, TU + 2, roof, GROUND + 0.1, wb, min(wa, -HZ - 1.6))
    elif MOUTH == TW1:
        MOUTH = wa
for w in range(int(TW0) - 10, int(TRAMP), -25):
    LIGHTS.append((0, CEIL - 1.6, w, 255, 80, 190, 24, "under"))
CARVE.append((-TU - 3, FLOOR - 2, TW1 - 2, TU + 3, 8, -186))
for su in (-1, 1):                       # portal over the trench where the tunnel leaves the ground
    box(TG + "_Portal", teal_d, su * (TU + 2) - 2, su * (TU + 2) + 2, PARK_Y, PARK_Y + 16, MOUTH - 3, MOUTH + 1)
obox(TG + "_Portal", teal_d, (0, PARK_Y + 17.5, MOUTH - 1), (2 * TU + 10, 4, 4), coll=False)
text("TUNELUL NEON", (0, PARK_Y + 17.5, MOUTH - 3.2), 2.0, neon_p, TG + "_Portal")

# ---------------------------------------------------------------- stunt park on the north land
SP = "Stunt_Parc"
Y = PARK_Y
park_poly = [(-112, -210), (150, -210), (142, -250), (70, -283), (-26, -283), (-100, -250)]
for piece in (clip(park_poly, -1e6, -TU - 2, -1e6, 1e6), clip(park_poly, TU + 2, 1e6, -1e6, 1e6), clip(park_poly, -TU - 2, TU + 2, -1e6, TW1)):
    prism(SP, skate, piece, 0.6, Y)
    poly_colliders(piece, 0.6, Y, 6)
for i in range(len(park_poly)):
    a, b_ = park_poly[i - 1], park_poly[i]
    tube(SP + "_Neon", neon_c, [(a[0], Y + 0.15, a[1]), (b_[0], Y + 0.15, b_[1])], 0.2, 6)
# 1) gap jump (west): launch kicker -> 22 stud gap -> landing ramp
wedge(SP + "_Rampe", ramp_y, (-88, Y, -232), 16, 12, 6, yaw=0)
wedge(SP + "_Rampe", ramp_y, (-46, Y, -232), 20, 12, 7, yaw=math.pi)
box(SP + "_Rampe", ramp_y, -36, -30, Y, Y + 7, -238, -226)
for u in (-80.2, -56):
    for sw in (-1, 1):
        box(SP + "_Rampe", ramp_k, u - 0.4, u + 0.4, Y, Y + 7, -232 + sw * 6.4 - 0.4, -232 + sw * 6.4 + 0.4, coll=False)
text("GAP 22", (-67, Y + 9, -239), 2.4, neon_p, SP + "_Firma")


def quarter(u, w, width, h, yaw, group=SP + "_QP"):
    """Quarter pipe rising along local +x."""
    R = rot(yaw)
    steps = 8
    for k in range(steps):
        a0, a1 = k / steps * math.pi / 2, (k + 1) / steps * math.pi / 2
        x0, x1 = h * math.sin(a0), h * math.sin(a1)
        y0, y1 = h * (1 - math.cos(a0)), h * (1 - math.cos(a1))
        L = math.hypot(x1 - x0, y1 - y0)
        ang = math.atan2(y1 - y0, x1 - x0)
        n = Vector((-math.sin(ang), math.cos(ang), 0))
        p = R @ (Vector(((x0 + x1) / 2, (y0 + y1) / 2, 0)) - n * 0.4)
        obox(group, skate, (u + p.x, Y + p.y, w + p.z), (L + 0.15, 0.8, width), yaw=yaw, roll=ang)
    p = R @ Vector((h + 0.8, h / 2, 0))
    obox(group, plum, (u + p.x, Y + p.y, w + p.z), (1.6, h, width), yaw=yaw)
    p = R @ Vector((h, h + 0.1, 0))
    obox(group, chrome, (u + p.x, Y + p.y, w + p.z), (0.6, 0.6, width), yaw=yaw, coll=False)
    p = R @ Vector((h + 1.65, h - 0.6, 0))
    obox(group, neon_c, (u + p.x, Y + p.y, w + p.z), (0.3, 0.4, width), yaw=yaw, coll=False)


quarter(28, -262, 26, 7, math.pi / 2)            # local +x -> -w: rises towards the north edge
quarter(-62, -255, 20, 6, math.pi / 2 - 0.3)
quarter(112, -244, 20, 6, math.pi / 2 + 0.45)
FB = SP + "_Funbox"                              # funbox with rails
box(FB, plum, 62, 90, Y, Y + 3, -240, -226)
wedge(FB, skate, (55, Y, -233), 14, 14, 3, yaw=0)
wedge(FB, skate, (97, Y, -233), 14, 14, 3, yaw=math.pi)
tube(FB, chrome, [(64, Y + 4.4, -222), (88, Y + 4.4, -222)], 0.35, 8)
for u in (66, 86):
    cyl(FB, metal, u, -222, Y, Y + 4.4, 0.25, segs=6)
box(FB, neon_p, 62, 90, Y + 3.0, Y + 3.1, -233.2, -232.8, coll=False)
wedge(SP + "_Rampe", ramp_y, (128, Y, -226), 22, 14, 9, yaw=0)    # big launch ramp towards the sea (east)
for sw in (-1, 1):
    box(SP + "_Rampe", ramp_k, 138.4, 139.2, Y, Y + 9, -226 + sw * 7.4 - 0.4, -226 + sw * 7.4 + 0.4, coll=False)
tube(SP + "_Rampe", chrome, [(-62, Y + 2.2, -270), (-24, Y + 2.2, -270)], 0.32, 8)
for u in (-60, -43, -26):
    cyl(SP + "_Rampe", metal, u, -270, Y, Y + 2.2, 0.22, segs=6)
for u, w in ((-104, -216), (144, -216), (112, -266), (-46, -278)):   # light towers
    cyl(SP + "_Turnuri", metal, u, w, Y, Y + 30, 0.9, 0.7, segs=10, coll=True)
    box(SP + "_Turnuri", metal, u - 3, u + 3, Y + 29, Y + 33, w - 0.6, w + 0.6, coll=False)
    for k in (-2, 0, 2):
        box(SP + "_Turnuri", bulb, u + k - 0.8, u + k + 0.8, Y + 30.2, Y + 31.8, w + 0.6, w + 0.9, coll=False)
    LIGHTS.append((u, Y + 30, w, 255, 240, 220, 80, "flood"))
fence = [(-100, -250), (-26, -283), (70, -283), (142, -250)]
for a, b_ in zip(fence, fence[1:]):
    n = int(math.dist(a, b_) / 6)
    for k in range(n + 1):
        t = k / n
        u, w = a[0] + (b_[0] - a[0]) * t, a[1] + (b_[1] - a[1]) * t
        if abs(u) < TU + 3 and w < TW1 + 4:
            continue
        cyl(SP + "_Gard", metal, u, w, Y, Y + 4.5, 0.18, segs=6)
    tube(SP + "_Gard", teal, [(a[0], Y + 4.5, a[1]), (b_[0], Y + 4.5, b_[1])], 0.2, 6)
    tube(SP + "_Gard", teal, [(a[0], Y + 2.2, a[1]), (b_[0], Y + 2.2, b_[1])], 0.15, 6)
    L = math.dist(a, b_)
    collide(((a[0] + b_[0]) / 2, Y + 2.3, (a[1] + b_[1]) / 2), (L, 4.6, 0.6), -math.atan2(b_[1] - a[1], b_[0] - a[0]))
box(SP + "_Tribune", teal, 24, 60, Y, Y + 1.5, -216, -211)       # bleachers facing the park
box(SP + "_Tribune", coral, 24, 60, Y + 1.5, Y + 3.0, -213.5, -211)
obox(SP + "_Firma", plum, (-60, Y + 12, -215.2), (34, 5, 0.8), coll=False)
for u in (-75, -45):
    cyl(SP + "_Firma", teal_d, u, -215.2, Y, Y + 9.5, 0.6, segs=10, coll=True)
text("NEON STUNT PARK", (-60, Y + 12, -216), 2.4, neon_c, SP + "_Firma")
text("NEON STUNT PARK", (-60, Y + 12, -214.4), 2.4, neon_p, SP + "_Firma", yaw=math.pi)

# ---------------------------------------------------------------- the island around the town (terrain stays in Roblox)
lines = open(os.path.join(HERE, "date", "neon_teren.txt")).read().split("\n")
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


GROUND = 2.0


def free(u, w, pad=6):
    if abs(u) < HX + pad and abs(w) < HZ + pad:
        return False
    if abs(u) < HX + 4 + pad and abs(w) < HZ + 4 + pad:
        return False
    if abs(w - BOUL) < 26:
        return False                    # link road to the bridges
    if -292 < w < -200 and -120 < u < 158:
        return False                    # stunt park
    return True


# grass verge from the town edge to the island ground: closes the carve gap around the town base, with a stone kerb
VE = "Margine"
VERGE = 30.0


def rrect_dense(hu, hw, r, step=6.0):
    """Points + outward normals along a rounded rectangle centred at 0."""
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
        # straight edge to the next corner
        nxt = {0: (-1, 1), 90: (-1, -1), 180: (1, -1), 270: (1, 1)}[a0]
        q0 = (nxt[0] * (hu - r) + r * ca, nxt[1] * (hw - r) + r * sa)
        L = math.dist(p0, q0)
        m = max(1, int(L / step))
        for k in range(m):
            t = k / m
            out.append((p0[0] + (q0[0] - p0[0]) * t, p0[1] + (q0[1] - p0[1]) * t, ca, sa))
    return out


vpts = rrect_dense(HX, HZ, R_OUT, 6.0)
for i in range(len(vpts)):
    a, b_ = vpts[i], vpts[(i + 1) % len(vpts)]
    mu, mw = (a[0] + b_[0]) / 2, (a[1] + b_[1]) / 2
    if abs(mw - BOUL) < 14 and abs(mu) > HX - 2:
        continue   # link road
    pa = [(a[0] + a[2] * d, a[1] + a[3] * d) for d in (0.0, 1.6, VERGE)]
    pb = [(b_[0] + b_[2] * d, b_[1] + b_[3] * d) for d in (0.0, 1.6, VERGE)]
    prism(VE, curb, [pa[0], pb[0], pb[1], pa[1]], -1.0, 1.6)
    L = math.dist(a[:2], b_[:2])
    yaw = -math.atan2(b_[1] - a[1], b_[0] - a[0])
    nu, nw = (a[2] + b_[2]) / 2, (a[3] + b_[3]) / 2
    collide((mu + nu * 0.8, 0.3, mw + nw * 0.8), (L + 0.2, 2.6, 1.6), yaw)
    if mw < -HZ + 1 and min(a[0], b_[0]) < TU + 2 and max(a[0], b_[0]) > -TU - 2:
        # the tunnel to the stunt park passes under here: grass only beside its walls
        for s0, s1 in ((min(a[0], b_[0]), -TU - 2), (TU + 2, max(a[0], b_[0]))):
            if s1 - s0 > 0.05:
                box(VE, grassv, s0, s1, -3.0, GROUND + 0.1, -HZ - VERGE, -HZ - 1.6)
        continue
    prism(VE, grassv, [pa[1], pb[1], pb[2], pa[2]], -3.0, GROUND + 0.1)
    collide((mu + nu * (VERGE + 1.6) / 2, (GROUND - 2.9) / 2, mw + nw * (VERGE + 1.6) / 2), (L + 0.6, GROUND + 3.1, VERGE - 1.6), yaw)
LINKS = [(BOUL, -1), (BOUL, 1)]
# link roads: the game has no terrain right beside them (a water slit), so each side gets a kerb + grass shoulder
# from the town edge to where the land ends
for lw, side in LINKS:
    for sw in (-1, 1):
        wc = lw + sw * 24
        u = HX
        while cell(side * (u + 8), wc) in "gs" and u < 300:
            u += 8
        a_, b_ = sorted((side * HX, side * (u + 2)))
        box(VE, curb, a_, b_, -1.0, 1.6, lw + sw * 14 - 0.8, lw + sw * 14 + 0.8)
        c_, d_ = sorted((lw + sw * 14.8, lw + sw * 26))
        box(VE, grassv, a_, b_, -3.0, GROUND + 0.1, c_, d_)

PR = "Promenada"                         # boardwalk loop 20 studs outside the town edge
loop = rrect(0, 0, HX + 20, HZ + 20, R_OUT + 20, 14)
for i in range(len(loop)):
    a, b_ = loop[i - 1], loop[i]
    mu, mw = (a[0] + b_[0]) / 2, (a[1] + b_[1]) / 2
    if abs(mw - BOUL) < 26 or (-292 < mw < -200 and -125 < mu < 160) or not land(mu, mw, 1):
        continue
    L = math.dist(a, b_)
    yaw = -math.atan2(b_[1] - a[1], b_[0] - a[0])
    obox(PR, wood, (mu, GROUND + 0.15, mw), (L + 0.4, 0.5, 9), yaw=yaw, coll=False)
    obox(PR, teal_d, (mu, GROUND - 0.05, mw), (L + 0.4, 0.5, 10), yaw=yaw, coll=False)
    nu, nw = -(b_[1] - a[1]) / L, (b_[0] - a[0]) / L
    if i % 3 == 0:
        for s in (-1, 1):
            pu, pw = mu + nu * 5.6 * s, mw + nw * 5.6 * s
            cyl(PR + "_Lumini", teal_d, pu, pw, GROUND, GROUND + 2.6, 0.45, segs=8)
            cyl(PR + "_Lumini", neon_c if s > 0 else neon_p, pu, pw, GROUND + 2.0, GROUND + 2.5, 0.5, segs=8)
    if i % 7 == 3:
        bench(mu + nu * 7.5, mw + nw * 7.5, yaw, y=GROUND, group=PR)

VG = "Natura"                            # palm groves, flowering bushes, rocks on the beach line
placed = []
for it in range(3000):
    u = rng.uniform(-260, 260)
    w = rng.uniform(-330, 320)
    c = cell(u, w)
    if not free(u, w, 8):
        continue
    if min(math.dist((u, w), p) for p in loop) < 9:
        continue
    if any(math.dist((u, w), p) < 9 for p in placed):
        continue
    if c == "g" and land(u, w, 1):
        r = rng.random()
        if r < 0.38:
            palm(u, w, GROUND - 0.3, rng.uniform(15, 25), group=VG + "_Palmieri")
        elif r < 0.85:
            s = rng.uniform(0.8, 1.5)
            blob(VG + "_Tufe", bushm, u, GROUND + 1.0 * s, w, 3.2 * s, 2.0 * s, 2.8 * s, 1)
            if rng.random() < 0.6:
                fm = flower_p if rng.random() < 0.6 else flower_y
                for _ in range(5):
                    blob(VG + "_Flori", fm, u + rng.uniform(-2.4, 2.4) * s, GROUND + 2.6 * s, w + rng.uniform(-2.2, 2.2) * s, 0.7, 0.5, 0.7, 0)
        else:
            continue
        placed.append((u, w))
    elif c == "s" and any(cell(u + du * ST, w + dw * ST) == "~" for du in (-1, 0, 1) for dw in (-1, 0, 1)) and rng.random() < 0.3:
        s = rng.uniform(2.5, 6)
        blob(VG + "_Stanci", rock, u, 0.5 if SEA_DROP < 2 else 3.5 - SEA_DROP, w, s, s * 0.7, s * 0.9, 1)   # on the rocky bank
        placed.append((u, w))

AR = "Arcada"                            # NEON STRIP arches over the boulevard at both town entrances
for su in (-1, 1):
    u = su * (HX + 34)
    for sw in (-1, 1):
        w = BOUL + sw * 21
        cyl(AR, teal_d, u, w, GROUND - 1, GROUND + 26, 2.6, 2.2, segs=16, coll=True)
        cyl(AR, teal, u, w, GROUND - 1, GROUND + 2.5, 3.4, 3.2, segs=16)
        for k in range(4):
            cyl(AR, neon_p if k % 2 else neon_c, u, w, GROUND + 6 + k * 5, GROUND + 6.6 + k * 5, 2.7, segs=16)
        blob(AR, mustard, u, GROUND + 27.5, w, 2.8, 2.2, 2.8, 2)
    obox(AR, teal_d, (u, GROUND + 25, BOUL), (4.5, 6, 46), coll=False)
    obox(AR, plum, (u, GROUND + 25, BOUL), (5.2, 4.6, 40), coll=False)
    # readable for players driving INTO the town: the west arch faces west (-u), the east arch faces east
    text("NEON STRIP", (u + su * 2.7, GROUND + 25, BOUL), 3.6, neon_p, AR, yaw=-su * math.pi / 2)
    text("NEON STRIP", (u - su * 2.7, GROUND + 25, BOUL), 3.6, neon_c, AR, yaw=su * math.pi / 2)
    LIGHTS.append((u + su * 4, GROUND + 25, BOUL, 255, 60, 175, 40, "neon"))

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
    out = ["--!strict", "-- GENERATED by blender/insule/neon_strip.py - do not edit by hand.",
           "-- Local frame: origin = Neon Strip town centre (D.Origin), x = east, z = south, studs.", "local D = {}",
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
    out += ["}", "-- terrain boxes to clear: x0, y0, z0, x1, y1, z1", "D.Carve = {"]
    for c in CARVE:
        out.append("\t{ %s }," % ", ".join(fmt(v) for v in c))
    out += ["}", "-- Blender material -> colour, Roblox material hint, textured", "D.Materials = {"]
    for name, (rgb, kind, tex) in COLORS.items():
        out.append('\t%s = { Color3.fromRGB(%d, %d, %d), "%s", %s },' % (name, rgb[0], rgb[1], rgb[2], kind, "true" if tex else "false"))
    out += ["}", "return D", ""]
    with open(os.path.join(SRC, "NeonStripData.luau"), "w", encoding="utf-8", newline="\n") as fh:
        fh.write("\n".join(out))
    bpy.ops.object.select_all(action="DESELECT")
    for o in OBJ:
        o.select_set(True)
    bpy.ops.export_scene.fbx(filepath=os.path.join(HERE, "neon_strip.fbx"), use_selection=True, object_types={"MESH"},
                             apply_unit_scale=True, path_mode="COPY", embed_textures=True)
    print("EXPORTED")
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "neon_strip.blend"))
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


def terrain_cell(m, u, w, top, bot=None):
    """One 8-stud preview terrain cell; near the town it is cut into 2-stud pieces so it never covers the road."""
    if abs(u) > HX + ST or abs(w) > HZ + ST:
        box("PV_Teren", m, u - ST / 2, u + ST / 2, min(-6, SEA - 18) if bot is None else bot, top, w - ST / 2, w + ST / 2, coll=False)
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
for (bu, bw) in BLOCKS:
    if (bu, bw) == GARAGE:
        continue
    if (bu, bw) in LANDMARKS:
        name, W, D, H = LANDMARKS[(bu, bw)]
        a_, b_, c_, d_ = footprint((bu, bw), 0)
        box("PV_Cladiri", rng.choice(bmat), a_, b_, 1, 1 + H, c_, d_, coll=False)
    else:
        for lu in (-25, 25):
            for lw in (-25, 25):
                W, D, H = rng.uniform(26, 40), rng.uniform(26, 40), rng.uniform(16, 50)
                box("PV_Cladiri", rng.choice(bmat), bu + lu - W / 2, bu + lu + W / 2, 1, 1 + H, bw + lw - D / 2, bw + lw + D / 2, coll=False)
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
    scene.render.filepath = os.path.join(HERE, "neon_%s.png" % name)
    bpy.ops.render.render(write_still=True)
    for o in hidden:
        o.hide_render = False
    print("SHOT", scene.render.filepath)


SHOTS = {
    "pod": lambda: shot("pod", (420, 30, 75), (285, 0, -5), 28),
    "pod_jos": lambda: shot("pod_jos", (330, -8, 60), (260, -4, 0), 22),
    "aerian": lambda: shot("aerian", (360, 300, 430), (0, 0, -40), 30),
    "nord": lambda: shot("nord", (60, 110, -460), (20, 0, -200), 30),
    "stunt": lambda: shot("stunt", (-135, 28, -300), (40, 4, -232), 22),
    "tunel": lambda: shot("tunel", (40, 26, -290), (0, -2, -215), 26),
    "strada": lambda: shot("strada", (-118, 9, -70), (60, 7, -60), 26),
    "garaj": lambda: shot("garaj", (40, 24, 92), (63, -10, 10), 22, hide=("PV_PV_Mare",)),
    "subteran": lambda: shot("subteran", (-92, FLOOR + 6, -50), (60, FLOOR + 3, -110), 18, 0.6, hide=("PV_PV_Mare",)),
}
for a in (SHOTS if CAM_ONLY else argv):
    if a in SHOTS:
        SHOTS[a]()
# the whole preview scene (terrain, sea, stand-in buildings, cameras) to open and check in Blender
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "neon_strip_preview.blend"))
