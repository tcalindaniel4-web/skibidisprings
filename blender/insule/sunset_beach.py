# Sunset Beach island - the villa hill: 6 villas on both sides of one contour street + 1 villa on the hilltop with its own road.
# Run:  blender --background --python sunset_beach.py -- [shots...]   (ROBLOX_EXPORT=1 -> sunset_beach.fbx + Luau data)
#
# Frame (studs, Roblox axes): u = east (+X), w = south (+Z), y = up; origin = the hill origin of MapBuilders (NAT frame):
#   town from w = -17 (north edge) to 387, |u| <= 202; hill to the north, peak near (0, -300).
# Blender gets (bx, by, bz) = (-u, w, y) * S, the same axis mapping as the other islands.
import bpy, bmesh, math, os, random, sys
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
TEX2 = os.path.join(HERE, "tex")
S = 0.28
EXPORT = bool(os.environ.get("ROBLOX_EXPORT"))
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
rng = random.Random(31)
OX, OY, OZ = 0, 0, 0   # filled in when the game data is wired (local frame = hill origin)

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



# ================================================================ Sunset Beach palette (resort: warm stucco, terracotta, turquoise, coral)
stucco = mat("TencuialaAlba", (250, 244, 232), rough=0.75)
peach = mat("Piersica", (255, 204, 168), rough=0.7)
blush = mat("RozPal", (250, 186, 180), rough=0.7)
mint = mat("Menta", (176, 226, 204), rough=0.7)
lemon = mat("Lamaie", (255, 230, 160), rough=0.7)
lilac = mat("Liliac", (212, 196, 238), rough=0.7)
tile_r = mat("TiglaTeracota", (200, 96, 64), rough=0.6)
tile_d = mat("TiglaInchisa", (156, 70, 50), rough=0.6)
turq = mat("Turcoaz", (54, 178, 186), rough=0.45)
deep = mat("PetrolInchis", (26, 88, 104), rough=0.45)
sandst = mat("GresiePlaja", (236, 212, 170), rough=0.8)
timber = mat("LemnCald", (172, 114, 74), rough=0.7)
slab_d = mat("PlacaGrafit", (66, 64, 72), rough=0.5)
water = mat("ApaPiscina", (70, 210, 230), rough=0.05, emit=0.35)
lawn = mat("GazonVila", (112, 178, 92), rough=0.9)
hedge = mat("Gard_Viu", (64, 140, 84), rough=0.85)
win_w = mat("FereastraCalda", (255, 214, 150), emit=1.6)
win_g = mat("GeamAlbastru", (130, 190, 220), rough=0.1, emit=0.5)
cushion = mat("PernaCoral", (244, 118, 100), rough=0.8)
lamp_g = mat("LanternaPiersica", (255, 200, 150), emit=7)
neon_w = mat("NeonCald", (255, 236, 200), emit=8)
leaf = mat("Coroana", (86, 150, 78), rough=0.8)
leaf2 = mat("CoroanaDeschisa", (128, 182, 90), rough=0.8)
bark = mat("ScoartaCopac", (112, 84, 64), rough=0.9)
WALLS = [stucco, peach, blush, mint, lemon, lilac]

# ================================================================ terrain (port of MapBuilders NAT functions)
NAT = dict(AX=330, AZ=600, Z0=-40, HillZ=-300, HillH=38, TownX=202, TownTop=-17, TownBottom=387, LinkZ=122.0, BeachX=126.0)
ROAD = 26
CUT_C = 129.0                            # centre offset of the town's rounded corners
TW_ = 185.0
R_OUT = 60 + ROAD / 2
SEA_DROP = float(os.environ.get("PV_SEA", "12"))


def coast_noise(a):
    return 0.05 * math.sin(3 * a + 1) + 0.035 * math.sin(7 * a + 2) + 0.02 * math.sin(13 * a + 0.5)


def inland(x, z):
    dx, dz = x / NAT["AX"], (z - NAT["Z0"]) / NAT["AZ"]
    r = math.hypot(dx, dz)
    return 1 - r / (1 + coast_noise(math.atan2(dz, dx)))


def clamp(v, a, b):
    return max(a, min(b, v))


def hill_height(x, z):
    if z > -10:
        return 0.0
    s = inland(x, z)
    rise = clamp(-z / 90, 0, 1)
    rise = rise * rise * (3 - 2 * rise)
    bump = NAT["HillH"] * math.exp(-((x / 220) ** 2 + ((z - NAT["HillZ"]) / 210) ** 2))
    ripples = 2 * math.sin(x / 60 + 1) * math.cos(z / 70)
    shore = clamp((s - 0.06) / 0.3, 0, 1)
    shore = shore * shore * (3 - 2 * shore)
    return max(0.0, (bump + ripples + 6) * rise * shore)


def inside_rounded(x, z, hx, hz, r, pad):
    ax, az = abs(x), abs(z)
    if ax > hx + pad or az > hz + pad:
        return False
    dx, dz = ax - (hx - r), az - (hz - r)
    if dx <= 0 or dz <= 0:
        return True
    return math.hypot(dx, dz) <= r + pad


def in_town(x, z, pad=0):
    return inside_rounded(x, z - (NAT["TownTop"] + NAT["TownBottom"]) / 2, NAT["TownX"], (NAT["TownBottom"] - NAT["TownTop"]) / 2, R_OUT, pad)


def ground_raw(x, z):
    s = inland(x, z)
    if in_town(x, z):
        return 0.0
    return -3 + 3 * clamp(s / 0.1, 0, 1) + hill_height(x, z)


# ================================================================ layout: 6 villas on a contour street + the hilltop villa
ZS = -150.0                              # villa street (runs east-west through the middle of the two rows)
LOT = 90.0
VX = (-130.0, 0.0, 130.0)
ROWS = ((ZS - 10 - 6.5 - LOT / 2, +1), (ZS + 10 + 6.5 + LOT / 2, -1))   # lot walls just behind the sidewalks   # (lot centre w, side the street is on: +1 = south of the lot)
NAMES = ["Vila Aristocrat", "Vila Lavanda", "Vila Flamingo", "Vila Coral", "Vila Miramar", "Vila Orhideea"]
STYLES = ["med", "mod", "hac", "mod", "hac", "med"]
TOP = (0.0, -350.0, 130.0, 110.0)        # hilltop villa: centre u, w, size along u, size along w (gate on its south side)


def pad_height(cx, cz, hu, hw):
    lo, hi = 1e9, -1e9
    for dx in range(-int(hu), int(hu) + 1, 15):
        for dz in range(-int(hw), int(hw) + 1, 15):
            g = ground_raw(cx + dx, cz + dz)
            lo, hi = min(lo, g), max(hi, g)
    return math.floor((lo + hi) / 2 / 2 + 0.5) * 2, lo


# the street follows the average ground of the two rows; every lot sits at sidewalk level so its gate opens onto it
COLH = {cx: sum(pad_height(cx, cz, LOT / 2, LOT / 2)[0] for cz, _ in ROWS) / 2 for cx in VX}


def street_y(x):
    num = den = 0.0
    for u, h in COLH.items():
        wgt = 1.0 / (abs(x - u) + 30) ** 2
        num += wgt * h
        den += wgt
    return num / den


LOTS = []                                # (name, style, cu, cw, hu, hw, h, face, wall)
k = 0
for (cz, face) in ROWS:
    for cx in VX:
        h = street_y(cx) + 0.35
        LOTS.append((NAMES[k], STYLES[k], cx, cz, LOT / 2, LOT / 2, h, face, WALLS[k % len(WALLS)]))
        k += 1
th, _ = pad_height(TOP[0], TOP[1], TOP[2] / 2, TOP[3] / 2)
LOTS.append(("Vila Panorama", "top", TOP[0], TOP[1], TOP[2] / 2, TOP[3] / 2, th, +1, stucco))

# roads: control points (u, w); heights come from the ground / lots, then get smoothed
R_ACCESS = [(-173.5, 11.5), (-180.62, 4.38), (-196, -11), (-220, -40), (-238, -80), (-236, -115), (-215, -144), (-185, ZS)]   # leaves the NW corner arc
R_STREET = [(-185, ZS), (-130, ZS), (-65, ZS), (0, ZS), (65, ZS), (130, ZS), (190, ZS)]
R_TOP = [(190, ZS), (238, -180), (252, -230), (228, -272), (170, -284), (100, -284), (40, -284), (0, -284), (0, -293)]


def catmull(pts, step=6.0):
    out = []
    for i in range(len(pts) - 1):
        p0, p1, p2, p3 = pts[max(i - 1, 0)], pts[i], pts[i + 1], pts[min(i + 2, len(pts) - 1)]
        n = max(2, math.ceil(math.dist(p1, p2) / step))
        for j in range(n):
            t = j / n
            out.append(tuple(0.5 * (2 * p1[c] + (-p0[c] + p2[c]) * t + (2 * p0[c] - 5 * p1[c] + 4 * p2[c] - p3[c]) * t * t
                                     + (-p0[c] + 3 * p1[c] - 3 * p2[c] + p3[c]) * t ** 3) for c in (0, 1)))
    out.append(pts[-1])
    return out


def profile(xz, y0=None, y1=None, fixed=()):
    """Road heights: ground (or street) per sample, pinned ends, then smoothed so the grade stays drivable."""
    ys = []
    for (x, z) in xz:
        ys.append(street_y(x) if abs(z - ZS) < 1 else max(ground_raw(x, z), 0.0) + 0.4)
    if y0 is not None:
        ys[0] = y0
    if y1 is not None:
        ys[-1] = y1
    for _ in range(60):
        ys = [ys[0]] + [(ys[i - 1] + ys[i] * 2 + ys[i + 1]) / 4 for i in range(1, len(ys) - 1)] + [ys[-1]]
        if y0 is not None:
            ys[0] = y0
        if y1 is not None:
            ys[-1] = y1
    return [(x, y, z) for (x, z), y in zip(xz, ys)]


st = catmull(R_STREET)
STREET = [(x, street_y(x), z) for (x, z) in st]
ACCESS = profile(catmull(R_ACCESS), y0=0.12, y1=STREET[0][1])
TOPRD = profile(catmull(R_TOP), y0=STREET[-1][1], y1=th + 0.4)
ROADS = [ACCESS + STREET[1:] + TOPRD[1:]]   # one continuous road: no seams at the joints
RW_ = 20.0                               # carriageway width
SAMPLES = [p for r in ROADS for p in r]


def near_road(x, z, d):
    return any((x - p[0]) ** 2 + (z - p[2]) ** 2 < d * d for p in SAMPLES)


def lot_dist(x, z, l):
    return max(abs(x - l[2]) - l[4], abs(z - l[3]) - l[5])


def ground(x, z):
    """Final terrain: hill, flattened under the lots (with a stone retaining edge) and cut / filled along the roads."""
    g = ground_raw(x, z)
    for l in LOTS:
        d = lot_dist(x, z, l)
        if d < 0:
            return l[6]
        if d < 14 and g > l[6]:          # uphill: the slope starts at the lot edge; downhill the retaining wall shows
            t = d / 14
            g = l[6] + (g - l[6]) * (t * t * (3 - 2 * t))
    best, bi = 1e9, 0
    for i, p in enumerate(SAMPLES):
        d2 = (x - p[0]) ** 2 + (z - p[2]) ** 2
        if d2 < best:
            best, bi = d2, i
    by, bd = SAMPLES[bi][1], math.sqrt(best)
    for j in (bi - 1, bi):                       # project onto the two segments around the nearest sample
        if 0 <= j < len(SAMPLES) - 1:
            a, c = SAMPLES[j], SAMPLES[j + 1]
            du, dw = c[0] - a[0], c[2] - a[2]
            L2 = du * du + dw * dw
            if L2 < 1e-6:
                continue
            t = clamp(((x - a[0]) * du + (z - a[2]) * dw) / L2, 0, 1)
            dd = math.hypot(x - a[0] - du * t, z - a[2] - dw * t)
            if dd <= bd + 1e-6:
                bd, by = dd, a[1] + (c[1] - a[1]) * t
    d = bd
    if d < RW_ / 2 + 15:
        return by - 0.8
    if d < RW_ / 2 + 33:
        t = (d - RW_ / 2 - 15) / 18
        t = t * t * (3 - 2 * t)
        return (by - 0.5) + (g - (by - 0.5)) * t
    return g


# ================================================================ helpers for oriented (mirrored) villas
class Lot:
    """Local frame of one lot: a along u, b towards the street (b = +hw is the gate side)."""

    def __init__(self, l):
        self.name, self.style, self.cu, self.cw, self.hu, self.hw, self.h, self.face, self.wall = l
        self.g = "Vila_" + self.name.split()[-1]

    def P(self, a, y, b):
        return (self.cu + a, self.h + y, self.cw + self.face * b)

    def box(self, m, a0, a1, y0, y1, b0, b1, coll=True, grp=""):
        if grp.startswith(("_Interior", "_Seif", "_Scara", "_Ferestre")) and y0 >= 9.0:
            grp = "_Etaj" + grp                                         # upper-floor contents (lets the cutaway hide them)
        w0, w1 = sorted((self.cw + self.face * b0, self.cw + self.face * b1))
        box(self.g + grp, m, self.cu + a0, self.cu + a1, self.h + y0, self.h + y1, w0, w1, coll=coll)

    def cyl(self, m, a, b, y0, y1, r, r2=None, segs=12, coll=False, grp=""):
        if grp.startswith(("_Interior", "_Seif", "_Scara", "_Ferestre")) and y0 >= 9.0:
            grp = "_Etaj" + grp
        cyl(self.g + grp, m, self.cu + a, self.cw + self.face * b, self.h + y0, self.h + y1, r, r2, segs=segs, coll=coll)

    def hip(self, m, a0, a1, b0, b1, y, H, over=1.6, grp="_Acoperis"):
        """Hipped tile roof over the rectangle (with overhang), ridge along the long side; eaves fascia in dark tile."""
        w0, w1 = sorted((self.cw + self.face * b0, self.cw + self.face * b1))
        u0, u1 = self.cu + a0 - over, self.cu + a1 + over
        w0, w1 = w0 - over, w1 + over
        y = self.h + y
        bb = bm(self.g + grp, m)
        du, dw = u1 - u0, w1 - w0
        if du >= dw:
            r0, r1 = (u0 + dw / 2, (w0 + w1) / 2), (u1 - dw / 2, (w0 + w1) / 2)
        else:
            r0, r1 = ((u0 + u1) / 2, w0 + du / 2), ((u0 + u1) / 2, w1 - du / 2)
        c = [bb.verts.new(B(u, y, w)) for u, w in ((u0, w0), (u1, w0), (u1, w1), (u0, w1))]
        ra, rb = bb.verts.new(B(r0[0], y + H, r0[1])), bb.verts.new(B(r1[0], y + H, r1[1]))
        if du >= dw:
            faces = [(c[0], c[1], rb, ra), (c[2], c[3], ra, rb), (c[1], c[2], rb), (c[3], c[0], ra)]
        else:
            faces = [(c[1], c[2], rb, ra), (c[3], c[0], ra, rb), (c[0], c[1], ra), (c[2], c[3], rb)]
        for f in faces:
            bb.faces.new(f)
        bb.faces.new((c[3], c[2], c[1], c[0]))
        box(self.g + grp, tile_d, u0, u1, y - 0.7, y, w0, w1, coll=False)
        collide(((u0 + u1) / 2, y + H * 0.3, (w0 + w1) / 2), (du - 2 * over, H * 0.6, dw - 2 * over))

    def windows(self, a0, a1, b, y0, y1, n, m=None, shutters=True):
        """A row of n windows on the face b (sign of b says which side), with turquoise shutters."""
        step = (a1 - a0) / n
        s = 1 if b > 0 else -1
        for i in range(n):
            a = a0 + step * (i + 0.5)
            self.box(m or win_w, a - step * 0.22, a + step * 0.22, y0, y1, b - 0.1 * s, b + 0.15 * s, coll=False, grp="_Ferestre")
            self.box(stucco, a - step * 0.27, a + step * 0.27, y0 - 0.35, y0, b, b + 0.45 * s, coll=False, grp="_Ferestre")
            if shutters:
                for sa in (-1, 1):
                    self.box(turq, a + sa * step * 0.3 - 0.7, a + sa * step * 0.3 + 0.7, y0, y1, b, b + 0.3 * s, coll=False, grp="_Ferestre")

    def side_windows(self, a, b0, b1, y0, y1, n):
        step = (b1 - b0) / n
        s = 1 if a > 0 else -1
        for i in range(n):
            b = b0 + step * (i + 0.5)
            self.box(win_w, a - 0.1 * s, a + 0.15 * s, y0, y1, b - step * 0.22, b + step * 0.22, coll=False, grp="_Ferestre") if s > 0 else \
                self.box(win_w, a - 0.15, a + 0.1, y0, y1, b - step * 0.22, b + step * 0.22, coll=False, grp="_Ferestre")

    def light(self, a, y, b, rgb=(255, 200, 150), rng_=22, kind="lamp"):
        u, yy, w = self.P(a, y, b)
        LIGHTS.append((u, yy, w, rgb[0], rgb[1], rgb[2], rng_, kind))


def palm(u, w, y, h=None, group="Vegetatie", lean=None):
    h = h or rng.uniform(15, 22)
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
    collide((u, y + 5, w), (1.6, 10, 1.6))


def round_tree(u, w, y, group="Vegetatie", s=1.0):
    h = rng.uniform(6.5, 9) * s
    tube(group, bark, [(u, y - 0.5, w), (u + 0.3, y + h * 0.6, w), (u, y + h, w + 0.2)], [0.9 * s, 0.7 * s, 0.55 * s], segs=8)
    for k in range(3):
        a = k * 2.1 + rng.uniform(0, 1)
        r = rng.uniform(3.8, 5.0) * s
        blob(group, leaf if k % 2 else leaf2, u + math.cos(a) * 2.0 * s, y + h + 1.5 * s + k * 0.8 * s, w + math.sin(a) * 2.0 * s, r, r * 0.8, r, 1)
    collide((u, y + h / 2, w), (1.4 * s, h, 1.4 * s))


# ================================================================ villa pieces
def lot_base(L):
    """Flat lawn plateau with a sandstone retaining wall down to the hill, a low stucco garden wall, the gate."""
    hu, hw = L.hu, L.hw
    L.box(sandst, -hu, hu, -16, -0.3, -hw, hw, grp="_Teren")
    L.box(lawn, -hu + 0.6, hu - 0.6, -0.3, 0.05, -hw + 0.6, hw - 0.6, coll=False, grp="_Teren")
    L.box(tile_r, -hu - 0.3, hu + 0.3, -0.5, -0.2, -hw - 0.3, hw + 0.3, coll=False, grp="_Teren")      # terracotta coping line
    gw = 8.0                                         # half gate opening
    for (a0, a1, b0, b1) in ((-hu, hu, -hw, -hw + 1.2), (-hu, -hu + 1.2, -hw, hw), (hu - 1.2, hu, -hw, hw),
                             (-hu, -gw, hw - 1.2, hw), (gw, hu, hw - 1.2, hw)):
        L.box(L.wall if L.wall is not lawn else stucco, a0, a1, 0, 2.6, b0, b1, grp="_Gard")
        L.box(tile_r, a0 - 0.15, a1 + 0.15, 2.6, 3.0, b0 - 0.15, b1 + 0.15, coll=False, grp="_Gard")
    for s in (-1, 1):                                # gate pillars with lanterns
        a = s * (gw + 1.2)
        L.box(stucco, a - 1.6, a + 1.6, 0, 5.2, hw - 2.0, hw + 0.4, grp="_Poarta")
        L.box(tile_r, a - 1.9, a + 1.9, 5.2, 5.7, hw - 2.3, hw + 0.7, coll=False, grp="_Poarta")
        L.cyl(timber, a, hw - 0.8, 5.7, 6.1, 0.5, segs=8, grp="_Poarta")
        L.box(lamp_g, a - 0.7, a + 0.7, 6.1, 7.5, hw - 1.5, hw - 0.1, coll=False, grp="_Poarta")
        L.box(deep, a - 0.9, a + 0.9, 7.5, 7.8, hw - 1.7, hw + 0.1, coll=False, grp="_Poarta")
        L.light(a, 7, hw + 1.5, (255, 196, 140), 20)
    # name plate on the right pillar, facing the street
    u, y, w = L.P(gw + 1.2, 3.4, hw + 0.45)
    yaw = math.pi if L.face > 0 else 0.0
    obox(L.g + "_Poarta", deep, (u, y, w), (2.8, 1.6, 0.2), coll=False)
    text(L.name.replace("Vila ", ""), (u, y, w + L.face * 0.12), 0.45, neon_w, L.g + "_Poarta", yaw=yaw, depth=0.12)
    # driveway + path to the door
    L.box(paver_p, -gw + 1, gw - 1, 0.05, 0.2, 18, hw - 0.6, coll=False, grp="_Alee")
    # hedges inside the side walls, palms in the front corners, flower beds by the gate
    for s in (-1, 1):
        L.box(hedge, s * (hu - 4.2) - 1.6, s * (hu - 4.2) + 1.6, 0, 2.4, -hw + 6, hw - 8, coll=False, grp="_Gradina")
        u, y, w = L.P(s * (hu - 10), 0, hw - 9)
        palm(u, w, y, group=L.g + "_Gradina")
        L.box(soil, s * gw + s * 2.6 - 2.4, s * gw + s * 2.6 + 2.4, 0, 0.5, hw - 6, hw - 2.2, coll=False, grp="_Gradina")
        for k in range(3):
            u, y, w = L.P(s * gw + s * 2.6 + (k - 1) * 1.5, 0.9, hw - 4)
            blob(L.g + "_Gradina", flower_p if (k + s) % 2 else flower_y, u, y, w, 0.9, 0.7, 0.9, 1)


def pool(L, a0, a1, b0, b1):
    L.box(sandst, a0 - 1.6, a1 + 1.6, 0, 0.9, b0 - 1.6, b1 + 1.6, grp="_Piscina")
    L.box(water, a0, a1, 0.9, 1.0, b0, b1, coll=False, grp="_Piscina")
    L.box(stucco, a0 - 2.4, a1 + 2.4, 0.05, 0.25, b0 - 2.4, b1 + 2.4, coll=False, grp="_Piscina")
    L.light((a0 + a1) / 2, 1.5, (b0 + b1) / 2, (110, 220, 240), 18, "pool")
    for i, a in enumerate((a1 + 6, a1 + 6, a1 + 6)):                     # loungers
        b = b0 + 2 + i * 4.5
        if a + 2 > L.hu - 7:
            break
        L.box(stucco, a - 3, a + 3, 0.2, 1.0, b - 1.3, b + 1.3, grp="_Piscina")
        L.box(cushion, a - 2.8, a + 1.4, 1.0, 1.4, b - 1.1, b + 1.1, coll=False, grp="_Piscina")
        L.box(cushion, a + 1.4, a + 2.8, 1.0, 2.6, b - 1.1, b + 1.1, coll=False, grp="_Piscina")
    ua = a0 - 6                                                             # umbrella
    if ua - 4 > -L.hu + 6:
        L.cyl(stucco, ua, (b0 + b1) / 2, 0.2, 8, 0.25, segs=8, grp="_Piscina")
        L.cyl(coral, ua, (b0 + b1) / 2, 7.2, 8.6, 5.5, 0.4, segs=16, grp="_Piscina")


# ================================================================ villa interiors: hollow walls with real openings, floors, stairs, furniture
WT = 0.8
FL = 0.4                                         # ground floor finish height
marble = mat("Marmura", (238, 234, 226), rough=0.25)
parquet = mat("Parchet", (214, 170, 126), "lemn_promenada", tile=10, rough=0.6)
terracotta_f = mat("PardoseaTeracota", (214, 140, 104), "dale_parc", tile=8, rough=0.7)
fabric = mat("TextilCanapea", (86, 118, 150), rough=0.95)
fabric2 = mat("TextilBej", (226, 208, 182), rough=0.95)
screen = mat("EcranTV", (18, 22, 30), rough=0.15, emit=0.25)
gold = mat("Aur", (255, 196, 64), rough=0.25, metal=1.0)
cash = mat("Bancnote", (118, 176, 108), rough=0.8)
laser = mat("LaserRosu", (255, 40, 50), emit=10)
vault_m = mat("OtelSeif", (120, 128, 140), rough=0.3, metal=0.9)
BOOKS = [coral, turq, lemon, deep, lilac, tile_r, mint]
LOOT = {}                                        # villa name -> (x, y, z) of its safe (the rob zone)
SECRET = {}
LOOTS = []                                       # lootable furniture: (villa, group, kind, tier, prompt pos, facing)
brass = mat("Alama", (214, 170, 92), rough=0.3, metal=1.0)
wine_b = mat("SticlaVin", (70, 24, 46), rough=0.12)
cork = mat("Pluta", (196, 150, 100), rough=0.9)
mirror_m = mat("Oglinda", (200, 214, 226), rough=0.02, metal=1.0)
LOOT_TIER = {"Noptiera": "comun", "Dulap": "comun", "Frigider": "comun", "SertareBucatarie": "comun", "Camara": "comun",
             "ConsolaHol": "comun", "ComodaTV": "comun", "DulapBaie": "comun", "DulapLenjerie": "comun", "Cufar": "comun",
             "Comoda": "rar", "Birou": "rar", "Vitrina": "rar", "RaftVinuri": "rar", "Bar": "rar", "Bijuterii": "rar",
             "Seif": "epic", "SeifTablou": "epic"}


def reg(L, f, kind, x, y, z):
    """Register one lootable piece. Returns the group its meshes go in (one object set per piece, so the game can
    highlight / animate it); (x, y, z) is the press-E point in the piece's local frame, z = in front of it."""
    n = sum(1 for l_ in LOOTS if l_[0] == L.name) + 1
    grp = ("_Etaj" if f.y >= 9 else "") + "_Loot%02d" % n
    p0, p1 = f.pos(x, y, z), f.pos(x, y, z + 1)
    LOOTS.append((L.name, L.g + grp, kind, LOOT_TIER[kind], p0, (p1[0] - p0[0], p1[2] - p0[2])))
    return grp


def handle(f, x, y, z, grp, vert=False):
    if vert:
        f.box(brass, x - 0.08, x + 0.08, y - 0.5, y + 0.5, z, z + 0.18, grp=grp)
    else:
        f.box(brass, x - 0.5, x + 0.5, y - 0.08, y + 0.08, z, z + 0.18, grp=grp)


def wall(L, axis, at, s0, s1, y0, y1, m, ops=(), out=1, shut=False, grp="_Parter", t=WT, frame=stucco):
    """Wall along axis 'a' (on the line b=at) or 'b' (on a=at) from s0 to s1, with openings
    ops = (centre, width, oy0, oy1, kind) - kind 'win' gets a glass pane, 'door' stays open. out = side that is outdoors."""
    h = t / 2

    def put(m_, sa, sb, ya, yb, ta, tb, coll=True, g=grp):
        sa, sb = sorted((sa, sb))
        ta, tb = sorted((ta, tb))
        if sb - sa < 0.02 or yb - ya < 0.02:
            return
        if axis == "a":
            L.box(m_, sa, sb, ya, yb, ta, tb, coll=coll, grp=g)
        else:
            L.box(m_, ta, tb, ya, yb, sa, sb, coll=coll, grp=g)

    cur = s0
    for (c, w, oy0, oy1, kind) in sorted(ops):
        o0, o1 = c - w / 2, c + w / 2
        put(m, cur, o0, y0, y1, at - h, at + h)
        put(m, o0, o1, y0, oy0, at - h, at + h)
        put(m, o0, o1, oy1, y1, at - h, at + h)
        for sd in (-1, 1):                                                  # frame trim on both faces
            put(frame, o0 - 0.35, o0, max(y0, oy0 - 0.35), oy1 + 0.35, at + sd * h, at + sd * (h + 0.12), coll=False, g="_Ferestre")
            put(frame, o1, o1 + 0.35, max(y0, oy0 - 0.35), oy1 + 0.35, at + sd * h, at + sd * (h + 0.12), coll=False, g="_Ferestre")
            put(frame, o0 - 0.35, o1 + 0.35, oy1, oy1 + 0.35, at + sd * h, at + sd * (h + 0.12), coll=False, g="_Ferestre")
        if kind == "win":
            put(glass, o0, o1, oy0, oy1, at - 0.06, at + 0.06, g="_Ferestre")
            put(frame, o0 - 0.3, o1 + 0.3, oy0 - 0.3, oy0, at - h - 0.3, at + h + 0.3, coll=False, g="_Ferestre")
            put(frame, o0, o1, (oy0 + oy1) / 2 - 0.1, (oy0 + oy1) / 2 + 0.1, at - 0.1, at + 0.1, coll=False, g="_Ferestre")
            if shut:
                for sd in (-1, 1):
                    e = o0 - 0.4 if sd < 0 else o1 + 0.4
                    put(turq, e, e + sd * min(1.6, w * 0.45), oy0, oy1, at + out * h, at + out * (h + 0.3), coll=False, g="_Ferestre")
        cur = o1
    put(m, cur, s1, y0, y1, at - h, at + h)


def slab(L, a0, a1, b0, b1, y0, y1, m, hole=None, grp="_Planseu", coll=True):
    rects = [(a0, a1, b0, b1)]
    if hole:
        ha0, ha1, hb0, hb1 = hole
        rects = [(a0, a1, b0, hb0), (a0, a1, hb1, b1), (a0, ha0, hb0, hb1), (ha1, a1, hb0, hb1)]
    for (p0, p1, q0, q1) in rects:
        if p1 - p0 > 0.02 and q1 - q0 > 0.02:
            L.box(m, p0, p1, y0, y1, q0, q1, coll=coll, grp=grp)


def stairs(L, axis, s0, dirn, t0, t1, y0, y1, run=1.6, m=timber, grp="_Scara"):
    """Straight flight of ~1 stud steps starting at s0 going in dirn (+1/-1) along axis, between t0..t1 across."""
    n = max(1, round(y1 - y0))
    rise = (y1 - y0) / n
    for k in range(n):
        sa, sb = sorted((s0 + dirn * k * run, s0 + dirn * (k + 1) * run))
        top = y0 + (k + 1) * rise
        lo = top - 0.5 if k else y0
        if axis == "a":
            L.box(m, sa, sb, lo, top, t0, t1, grp=grp)
            if k:
                L.box(stucco, sa, sb, y0, lo, t0 + 0.2, t1 - 0.2, coll=False, grp=grp)
                collide(L.P((sa + sb) / 2, (y0 + lo) / 2, (t0 + t1) / 2), (sb - sa, lo - y0, t1 - t0))
        else:
            L.box(m, t0, t1, lo, top, sa, sb, grp=grp)
            if k:
                L.box(stucco, t0 + 0.2, t1 - 0.2, y0, lo, sa, sb, coll=False, grp=grp)
                collide(L.P((t0 + t1) / 2, (y0 + lo) / 2, (sa + sb) / 2), (t1 - t0, lo - y0, sb - sa))
    return s0 + dirn * n * run


def railing(L, axis, at, s0, s1, y, m=stucco, grp="_Scara"):
    s0, s1 = sorted((s0, s1))
    n = max(1, int((s1 - s0) / 1.6))
    for k in range(n + 1):
        s = s0 + (s1 - s0) * k / n
        if axis == "a":
            L.cyl(m, s, at, y, y + 3.2, 0.14, segs=5, grp=grp)
        else:
            L.cyl(m, at, s, y, y + 3.2, 0.14, segs=5, grp=grp)
    if axis == "a":
        L.box(timber, s0, s1, y + 3.2, y + 3.6, at - 0.25, at + 0.25, coll=False, grp=grp)
        collide(L.P((s0 + s1) / 2, y + 2, at), (s1 - s0, 4, 0.5))
    else:
        L.box(timber, at - 0.25, at + 0.25, y + 3.2, y + 3.6, s0, s1, coll=False, grp=grp)
        collide(L.P(at, y + 2, (s0 + s1) / 2), (0.5, 4, s1 - s0))


class F:
    """Furniture frame: local x right, z forward (the way the piece faces); r = 0 +b, 1 +a, 2 -b, 3 -a."""

    def __init__(s, L, a, b, y, r):
        s.L, s.a, s.b, s.y, s.r = L, a, b, y, r % 4

    def tr(s, x, z):
        return [(x, z), (z, -x), (-x, -z), (-z, x)][s.r]

    def box(s, m, x0, x1, y0, y1, z0, z1, coll=False, grp="_Interior"):
        p = [s.tr(x, z) for x in (x0, x1) for z in (z0, z1)]
        aa = [s.a + q[0] for q in p]
        bb_ = [s.b + q[1] for q in p]
        s.L.box(m, min(aa), max(aa), s.y + y0, s.y + y1, min(bb_), max(bb_), coll=coll, grp=grp)

    def cyl(s, m, x, z, y0, y1, r, r2=None, segs=10, coll=False, grp="_Interior"):
        q = s.tr(x, z)
        s.L.cyl(m, s.a + q[0], s.b + q[1], s.y + y0, s.y + y1, r, r2, segs=segs, coll=coll, grp=grp)

    def blob(s, m, x, y, z, rx, ry, rz, grp="_Interior"):
        u, yy, w = s.pos(x, y, z)
        blob(s.L.g + grp, m, u, yy, w, rx, ry, rz, 1)

    def pos(s, x, y, z):
        q = s.tr(x, z)
        return s.L.P(s.a + q[0], s.y + y, s.b + q[1])

    def light(s, x, y, z, rgb=(255, 206, 160), rng_=18):
        u, yy, w = s.pos(x, y, z)
        LIGHTS.append((u, yy, w, rgb[0], rgb[1], rgb[2], rng_, "lamp"))


def sofa(L, a, b, y, r, m=fabric, w=8.0):
    f, h = F(L, a, b, y, r), w / 2
    f.box(timber, -h, h, 0, 0.5, -1.6, 1.6, coll=True)
    f.box(m, -h, h, 0.5, 1.7, -1.6, 1.6)
    f.box(m, -h, h, 1.7, 3.7, -1.6, -0.7)
    for sd in (-1, 1):
        f.box(m, *sorted((sd * h, sd * (h - 0.8))), 1.7, 2.7, -1.6, 1.6)
    n = max(1, int(w // 3))
    for k in range(n):
        x = -h + 1 + (w - 2) * (k + 0.5) / n
        f.box([cushion, fabric2, lemon][k % 3], x - 0.8, x + 0.8, 1.7, 3.1, -0.7, -0.25)


def armchair(L, a, b, y, r, m=fabric2):
    sofa(L, a, b, y, r, m, 3.4)


def coffee_table(L, a, b, y, r=0):
    f = F(L, a, b, y, r)
    f.box(timber, -2.6, 2.6, 1.2, 1.5, -1.5, 1.5, coll=True)
    for x in (-2.2, 2.2):
        for z in (-1.1, 1.1):
            f.box(metal, x - 0.15, x + 0.15, 0, 1.2, z - 0.15, z + 0.15)
    f.box(coral, -1.6, -0.2, 1.5, 1.8, -0.6, 0.4)
    f.cyl(turq, 1.2, 0, 1.5, 2.4, 0.35, 0.2, segs=8)


def rug(L, a0, a1, b0, b1, y, m=fabric2):
    L.box(m, a0, a1, y, y + 0.08, b0, b1, coll=False, grp="_Interior")
    L.box(stucco, a0 + 0.6, a1 - 0.6, y + 0.08, y + 0.1, b0 + 0.6, b0 + 0.9, coll=False, grp="_Interior")
    L.box(stucco, a0 + 0.6, a1 - 0.6, y + 0.08, y + 0.1, b1 - 0.9, b1 - 0.6, coll=False, grp="_Interior")


def pendant(L, a, b, yc, rgb=(255, 206, 160), rng_=20, big=False):
    L.cyl(metal, a, b, yc - 2.2, yc, 0.06, segs=4, grp="_Interior")
    if big:                                                               # chandelier
        L.cyl(gold, a, b, yc - 2.6, yc - 2.2, 1.6, 0.4, segs=12, grp="_Interior")
        for k in range(6):
            u_, w_ = math.cos(k * math.tau / 6) * 1.6, math.sin(k * math.tau / 6) * 1.6
            L.cyl(lamp_g, a + u_, b + w_, yc - 2.5, yc - 1.9, 0.25, segs=6, grp="_Interior")
    else:
        L.cyl(lamp_g, a, b, yc - 3.0, yc - 2.2, 1.3, 0.35, segs=12, grp="_Interior")
    L.light(a, yc - 3.2, b, rgb, rng_)


def dining(L, a, b, y, r, n=3):
    f = F(L, a, b, y, r)
    hw = 1.6 + n * 1.3
    f.box(timber, -hw, hw, 2.9, 3.3, -2, 2, coll=True)
    for x in (-hw + 0.6, hw - 0.6):
        for z in (-1.4, 1.4):
            f.box(timber, x - 0.2, x + 0.2, 0, 2.9, z - 0.2, z + 0.2)
    for k in range(n):
        x = -hw + 1.6 + (2 * hw - 3.2) * (k + 0.5) / n
        for sd in (-1, 1):
            z = sd * 3.0
            f.box(stucco, x - 0.9, x + 0.9, 1.6, 1.9, z - 0.9, z + 0.9)
            f.box(fabric2, x - 0.9, x + 0.9, 1.9, 2.1, z - 0.8, z + 0.8)
            f.box(stucco, x - 0.9, x + 0.9, 1.9, 4.2, *sorted((z + sd * 0.7, z + sd * 0.9)))
            for lx in (-0.7, 0.7):
                for lz in (-0.7, 0.7):
                    f.box(timber, x + lx - 0.1, x + lx + 0.1, 0, 1.6, z + lz - 0.1, z + lz + 0.1)
    f.cyl(turq, 0, 0, 3.3, 4.4, 0.6, 0.35, segs=10)
    f.blob(flower_p, 0, 4.7, 0, 0.9, 0.6, 0.9)


def island(L, a, b, y, r, w=8.0):
    f, h = F(L, a, b, y, r), w / 2
    f.box(stucco, -h, h, 0, 3.0, -1.5, 1.5, coll=True)
    f.box(marble, -h - 0.3, h + 0.3, 3.0, 3.3, -1.8, 2.6)
    for k in range(3):
        x = -h + 1.4 + (w - 2.8) * k / 2
        f.cyl(chrome, x, 3.6, 0, 2.2, 0.15, segs=5)
        f.cyl(cushion, x, 3.6, 2.2, 2.6, 0.8, segs=10)
    f.cyl(lemon, 1.5, 0, 3.3, 3.8, 0.8, 0.9, segs=10)


def bookshelf(L, a, b, y, r, w=6.0, grp="_Interior", coll=True):
    f, h = F(L, a, b, y, r), w / 2
    f.box(timber, -h, h, 0, 8.6, -0.9, -0.7, coll=coll, grp=grp)
    for sd in (-1, 1):
        f.box(timber, *sorted((sd * h, sd * (h - 0.25))), 0, 8.6, -0.9, 0.5, grp=grp)
    f.box(timber, -h, h, 8.4, 8.6, -0.9, 0.5, grp=grp)
    for k in range(5):
        yy = 0.3 + k * 1.7
        f.box(timber, -h, h, yy - 0.15, yy, -0.9, 0.5, grp=grp)
        x = -h + 0.4
        j = 0
        while x < h - 0.8:
            bw = 0.35 + ((j * 7 + k * 3) % 4) * 0.1
            bh = 1.0 + ((j * 5 + k) % 3) * 0.15
            f.box(BOOKS[(j + k * 2) % len(BOOKS)], x, x + bw, yy, yy + bh, -0.6, 0.3, grp=grp)
            x += bw + 0.05
            j += 1
            if j % 9 == 8:
                x += 0.8


def plant(L, a, b, y, s=1.0):
    L.cyl(sandst, a, b, y, y + 1.8 * s, 0.9 * s, 1.1 * s, segs=10, coll=True, grp="_Interior")
    u, yy, w = L.P(a, y + 3.2 * s, b)
    blob(L.g + "_Interior", leaf2, u, yy, w, 1.4 * s, 1.8 * s, 1.4 * s, 1)
    blob(L.g + "_Interior", leaf, u + 0.5, yy + 1.2 * s, w - 0.3, 1.0 * s, 1.2 * s, 1.0 * s, 1)


def painting(L, a, b, y, r, w=4.0, h=3.0, m=coral):
    f = F(L, a, b, y, r)
    f.box(timber, -w / 2 - 0.3, w / 2 + 0.3, -h / 2 - 0.3, h / 2 + 0.3, -0.05, 0.1)
    f.box(m, -w / 2, w / 2, -h / 2, h / 2, 0.1, 0.15)
    f.box(lemon, -w / 2 + 0.4, 0, -h / 2 + 0.4, 0.2, 0.15, 0.2)
    f.box(turq, 0.2, w / 2 - 0.4, -0.2, h / 2 - 0.4, 0.15, 0.2)


def bathtub(L, a, b, y, r):
    f = F(L, a, b, y, r)
    f.box(stucco, -2.6, 2.6, 0, 2.4, -5, 0, coll=True)
    f.box(water, -2.1, 2.1, 1.9, 2.0, -4.5, -0.5)
    f.cyl(chrome, 0, -4.7, 2.4, 3.6, 0.15, segs=6)


def fireplace(L, a, b, y, r):
    f = F(L, a, b, y, r)
    f.box(stucco, -3, 3, 0, 7.2, -1.6, 0.2, coll=True)
    f.box(slab_d, -1.8, 1.8, 0.4, 3.6, -0.6, 0.25)
    f.box(neon_w, -1.3, 1.3, 0.5, 1.4, -0.5, 0.0)
    f.box(sandst, -3.4, 3.4, 7.2, 7.6, -1.8, 0.6)
    f.box(sandst, -3.6, 3.6, 0, 0.4, -1.6, 1.8)
    f.light(0, 2.0, 1.2, (255, 150, 80), 16)


def tv(L, a, b, y, r):
    """Wall TV over a low media console; the console is lootable (ComodaTV)."""
    f = F(L, a, b, y, r)
    g = reg(L, f, "ComodaTV", 0, 1.0, 1.8)
    f.box(timber, -4, 4, 0.2, 1.6, -0.9, 0.7, coll=True, grp=g)
    f.box(slab_d, -3.9, 3.9, 0, 0.2, -0.8, 0.6, grp=g)
    for x0 in (-3.9, -1.95, 0.05, 2.0):
        f.box(stucco, x0, x0 + 1.85, 0.35, 1.45, 0.7, 0.78, grp=g)
        handle(f, x0 + 0.92, 1.2, 0.78, g)
    f.box(slab_d, -3.6, 3.6, 2.6, 6.8, -0.9, -0.7)
    f.box(screen, -3.4, 3.4, 2.8, 6.6, -0.7, -0.6)
    f.box(deep, 2.2, 3.4, 1.6, 2.2, -0.4, 0.4)
    f.box(slab_d, -3.0, -1.2, 1.6, 1.9, -0.5, 0.3)


def kitchen(L, a, b, y, r, w=12.0, m=deep, sink_x=None):
    """Counter run with its back to the wall at z=-1.3. Lootable: the drawer run and the fridge."""
    f, h = F(L, a, b, y, r), w / 2
    e = h - 3.6
    sx = -h + 3 if sink_x is None else sink_x
    g = reg(L, f, "SertareBucatarie", (-h + e) / 2, 2.0, 2.2)
    f.box(m, -h, e, 0.3, 3.0, -1.3, 1.15, coll=True, grp=g)
    f.box(slab_d, -h, e, 0, 0.3, -1.3, 0.9, grp=g)
    x = -h
    while x < e - 0.6:
        x1 = min(e, x + 3.0)
        for (y0_, y1_) in ((0.45, 1.25), (1.35, 2.15), (2.25, 2.9)):
            f.box(m, x + 0.08, x1 - 0.08, y0_, y1_, 1.15, 1.25, grp=g)
            handle(f, (x + x1) / 2, y1_ - 0.2, 1.25, g)
        x = x1
    f.box(marble, -h, e, 3.0, 3.3, -1.3, 1.4)
    f.box(marble, -h, e, 3.3, 5.6, -1.3, -1.2)
    f.box(chrome, sx - 1.1, sx + 1.1, 3.25, 3.35, -0.7, 0.6)
    f.cyl(chrome, sx, -0.95, 3.3, 4.7, 0.12, segs=5)
    f.box(chrome, sx - 0.1, sx + 0.1, 4.5, 4.7, -0.95, -0.2)
    hx = e - 2.9
    f.box(metal, hx - 1.5, hx + 1.5, 3.3, 3.4, -0.8, 0.8)
    for xx in (hx - 0.7, hx + 0.7):
        for zz in (-0.4, 0.4):
            f.cyl(slab_d, xx, zz, 3.4, 3.45, 0.32, segs=10)
    xs = -h
    for (c0, c1) in ((sx - 2.2, sx + 2.2), (e, e)):
        if c0 - xs > 0.8:
            f.box(m, xs, c0, 5.6, 8.0, -1.3, -0.2)
            n = max(1, int((c0 - xs) // 2.2))
            for k in range(n):
                handle(f, xs + (c0 - xs) * (k + 0.5) / n, 5.9, -0.2, "_Interior")
        xs = max(xs, c1)
    g2 = reg(L, f, "Frigider", e + 1.8, 4.0, 2.4)
    f.box(chrome, e, h, 0, 8.2, -1.3, 1.4, coll=True, grp=g2)
    f.box(slab_d, e + 0.1, h - 0.1, 5.15, 5.25, 1.4, 1.45, grp=g2)
    handle(f, e + 0.45, 3.8, 1.4, g2, vert=True)
    handle(f, e + 0.45, 6.4, 1.4, g2, vert=True)
    f.box(neon_c, h - 1.0, h - 0.5, 6.0, 6.4, 1.4, 1.45, grp=g2)


def nightstand(L, f, x, z):
    """Bedside table in the bed's frame, its drawers facing +z. Lootable."""
    g = reg(L, f, "Noptiera", x, 1.2, z + 1.9)
    f.box(timber, x - 1.2, x + 1.2, 0, 2.2, z - 1.0, z + 1.0, coll=True, grp=g)
    for (y0_, y1_) in ((0.25, 1.05), (1.15, 1.95)):
        f.box(stucco, x - 1.05, x + 1.05, y0_, y1_, z + 1.0, z + 1.08, grp=g)
        handle(f, x, (y0_ + y1_) / 2, z + 1.08, g)
    f.cyl(stucco, x, z, 2.2, 3.4, 0.25, segs=6)
    f.cyl(lamp_g, x, z, 3.4, 4.4, 0.8, 0.5, segs=10)


def bed(L, a, b, y, r, m=turq, w=7.0, stands=True):
    """Headboard against the wall at z=-4.8, the foot towards +z; a lootable nightstand either side."""
    f, h = F(L, a, b, y, r), w / 2
    f.box(timber, -h, h, 0, 1.2, -4.6, 4.4, coll=True)
    f.box(stucco, -h + 0.2, h - 0.2, 1.2, 2.3, -4.5, 4.3)
    f.box(m, -h + 0.1, h - 0.1, 2.3, 2.5, -1.0, 4.4)
    f.box(m, -h + 0.1, h - 0.1, 1.2, 2.5, 4.3, 4.45)
    for x in (-h / 2, h / 2):
        f.box(fabric2, x - 1.3, x + 1.3, 2.3, 3.2, -4.3, -2.9)
    f.box(timber, -h - 0.3, h + 0.3, 0, 5.2, -4.8, -4.4)
    f.box(fabric2, -h, h, 1.6, 4.8, -4.4, -4.2)
    if stands:
        for sd in (-1, 1):
            nightstand(L, f, sd * (h + 1.6), -3.6)
    f.light(0, 4.4, -3.0, (255, 196, 150), 14)


def wardrobe(L, a, b, y, r, w=6.0, kind="Dulap"):
    f, h = F(L, a, b, y, r), w / 2
    g = reg(L, f, kind, 0, 4.0, 2.3)
    f.box(timber, -h, h, 0, 8.4, -1.2, 1.0, coll=True, grp=g)
    f.box(stucco, -h + 0.2, -0.05, 0.3, 8.1, 1.0, 1.1, grp=g)
    f.box(stucco, 0.05, h - 0.2, 0.3, 8.1, 1.0, 1.1, grp=g)
    for x in (-0.4, 0.4):
        handle(f, x, 4.2, 1.1, g, vert=True)


def desk(L, a, b, y, r):
    """Desk with a lootable drawer pedestal on its right; the chair sits on the +z side."""
    f = F(L, a, b, y, r)
    g = reg(L, f, "Birou", 2.0, 1.6, 2.4)
    f.box(timber, -3, 3, 2.8, 3.1, -1.4, 1.4, coll=True, grp=g)
    for z in (-1.1, 1.1):
        f.box(timber, -2.9, -2.5, 0, 2.8, z - 0.2, z + 0.2)
    f.box(timber, 1.1, 2.9, 0, 2.8, -1.3, 1.3, grp=g)
    for (y0_, y1_) in ((0.2, 0.95), (1.05, 1.8), (1.9, 2.65)):
        f.box(stucco, 1.2, 2.8, y0_, y1_, 1.3, 1.38, grp=g)
        handle(f, 2.0, (y0_ + y1_) / 2, 1.38, g)
    f.box(slab_d, -1.2, 1.2, 3.1, 4.9, -1.0, -0.85)
    f.box(screen, -1.1, 1.1, 3.3, 4.8, -0.85, -0.8)
    f.cyl(lamp_g, -2.2, -0.8, 3.1, 4.2, 0.5, 0.3, segs=8)
    f.box(slab_d, -0.9, 0.9, 1.7, 2.0, 1.9, 3.5)
    f.box(slab_d, -0.9, 0.9, 2.0, 4.5, 3.3, 3.5)
    f.cyl(metal, 0, 2.7, 0, 1.7, 0.15, segs=5)


def safe(L, a, b, y, r):
    """The villa's main loot: a steel safe on the floor. Returns the world position of its door (the rob zone)."""
    f = F(L, a, b, y, r)
    g = reg(L, f, "Seif", 0, 2.0, 2.4)
    f.box(vault_m, -1.7, 1.7, 0, 3.8, -1.5, 1.4, coll=True, grp=g)
    f.box(metal, -1.4, 1.4, 0.3, 3.5, 1.4, 1.5, grp=g)
    f.box(chrome, 0.1, 0.9, 1.6, 2.4, 1.5, 1.7, grp=g)
    f.box(gold, -1.1, -0.5, 1.7, 2.3, 1.5, 1.6, grp=g)
    return f.pos(0, 2.0, 2.2)


def dresser(L, a, b, y, r, w=5.0, mirror=True, jewel=True, m=stucco):
    """Chest of drawers (Comoda) with a mirror over it and a lootable jewellery box on top."""
    f, h = F(L, a, b, y, r), w / 2
    g = reg(L, f, "Comoda", -0.6, 1.8, 2.1)
    f.box(timber, -h, h, 0.4, 3.4, -1.1, 0.9, coll=True, grp=g)
    for x in (-h + 0.25, h - 0.25):
        for z in (-0.85, 0.65):
            f.box(timber, x - 0.15, x + 0.15, 0, 0.4, z - 0.15, z + 0.15, grp=g)
    for c in range(2):
        x0 = -h + 0.15 + c * (w - 0.3) / 2
        x1 = x0 + (w - 0.3) / 2 - 0.1
        for (y0_, y1_) in ((0.55, 1.45), (1.5, 2.4), (2.45, 3.3)):
            f.box(m, x0, x1, y0_, y1_, 0.9, 0.98, grp=g)
            handle(f, (x0 + x1) / 2, (y0_ + y1_) / 2, 0.98, g)
    f.box(marble, -h - 0.1, h + 0.1, 3.4, 3.6, -1.2, 1.0, grp=g)
    if mirror:
        f.box(timber, -h + 0.4, h - 0.4, 4.2, 8.4, -1.25, -1.1)
        f.box(mirror_m, -h + 0.6, h - 0.6, 4.4, 8.2, -1.1, -1.05)
    f.cyl(turq, -h + 0.8, -0.3, 3.6, 4.6, 0.35, 0.25, segs=8)
    f.blob(flower_p, -h + 0.8, 5.0, -0.3, 0.6, 0.5, 0.6)
    if jewel:
        g2 = reg(L, f, "Bijuterii", h - 1.1, 4.0, 1.3)
        f.box(coral, h - 1.8, h - 0.4, 3.6, 4.3, -0.5, 0.4, grp=g2)
        f.box(gold, h - 1.85, h - 0.35, 4.3, 4.45, -0.55, 0.45, grp=g2)
        f.box(gold, h - 1.2, h - 1.0, 3.95, 4.15, 0.4, 0.48, grp=g2)


def vitrina(L, a, b, y, r, w=4.4):
    """Glass display cabinet with watches, vases and trophies. Lootable (rar)."""
    f, h = F(L, a, b, y, r), w / 2
    g = reg(L, f, "Vitrina", 0, 3.5, 2.0)
    f.box(timber, -h, h, 0, 0.5, -1.0, 0.9, coll=True, grp=g)
    f.box(timber, -h, h, 8.0, 8.5, -1.0, 0.9, grp=g)
    for x in (-h, h - 0.25):
        f.box(timber, x, x + 0.25, 0.5, 8.0, -1.0, 0.9, grp=g)
    f.box(timber, -h, h, 0.5, 8.0, -1.0, -0.85, coll=True, grp=g)
    f.box(glass, -h + 0.25, h - 0.25, 0.5, 8.0, 0.8, 0.88, coll=True, grp=g)
    f.box(timber, -0.06, 0.06, 0.5, 8.0, 0.86, 0.92, grp=g)
    for k, yy in enumerate((0.5, 2.4, 4.3, 6.2)):
        if k:
            f.box(glass, -h + 0.25, h - 0.25, yy - 0.1, yy, -0.85, 0.8, grp=g)
        f.cyl([gold, turq, coral, chrome][k], -h + 1.0, 0, yy, yy + 1.3 - 0.15 * k, 0.35, 0.2, segs=8, grp=g)
        f.box([lemon, gold, deep, gold][k], 0.1, 0.9, yy, yy + 0.5, -0.3, 0.3, grp=g)
        f.cyl([chrome, gold, gold, lilac][k], h - 0.9, 0, yy, yy + 0.25, 0.4, segs=10, grp=g)
    handle(f, -0.3, 4.0, 0.88, g, vert=True)
    handle(f, 0.3, 4.0, 0.88, g, vert=True)
    f.light(0, 7.6, 0, (255, 230, 190), 8)


def wine_rack(L, a, b, y, r, w=3.6):
    f, h = F(L, a, b, y, r), w / 2
    g = reg(L, f, "RaftVinuri", 0, 3.5, 1.9)
    f.box(timber, -h, h, 0, 7.6, -0.9, -0.7, coll=True, grp=g)
    for x in (-h, h - 0.2):
        f.box(timber, x, x + 0.2, 0, 7.6, -0.9, 0.7, grp=g)
    f.box(timber, -h, h, 7.4, 7.6, -0.9, 0.7, grp=g)
    yy = 0.3
    while yy < 6.8:
        f.box(timber, -h, h, yy - 0.12, yy, -0.9, 0.7, grp=g)
        x = -h + 0.6
        while x < h - 0.4:
            f.box(wine_b, x - 0.28, x + 0.28, yy + 0.02, yy + 0.58, -0.7, 0.45, grp=g)
            f.box(cork, x - 0.1, x + 0.1, yy + 0.2, yy + 0.4, 0.45, 0.68, grp=g)
            x += 0.75
        yy += 0.95


def bar(L, a, b, y, r, w=4.4):
    """Drinks cabinet with a mirror and bottles. Lootable (rar)."""
    f, h = F(L, a, b, y, r), w / 2
    g = reg(L, f, "Bar", 0, 1.8, 2.1)
    f.box(deep, -h, h, 0.2, 3.2, -1.0, 0.8, coll=True, grp=g)
    for (x0, x1) in ((-h + 0.15, -0.05), (0.05, h - 0.15)):
        f.box(stucco, x0, x1, 0.4, 3.0, 0.8, 0.88, grp=g)
    for x in (-0.3, 0.3):
        handle(f, x, 1.9, 0.88, g, vert=True)
    f.box(marble, -h - 0.1, h + 0.1, 3.2, 3.4, -1.1, 0.9, grp=g)
    f.box(timber, -h, h, 3.9, 7.8, -1.1, -1.0)
    f.box(mirror_m, -h + 0.2, h - 0.2, 4.1, 7.6, -1.0, -0.95)
    f.box(timber, -h, h, 5.6, 5.75, -1.0, -0.2)
    for i, (x, hh, mm) in enumerate(((-1.6, 1.6, wine_b), (-1.0, 1.2, gold), (-0.4, 1.8, glass), (0.5, 1.4, coral), (1.2, 1.7, wine_b))):
        f.cyl(mm, x, -0.4, 3.4, 3.4 + hh, 0.25, 0.2, segs=8, grp=g)
        f.cyl(mm, x, -0.4, 3.4 + hh, 3.4 + hh + 0.5, 0.08, segs=5, grp=g)
    for x in (-1.4, -0.6, 0.2, 1.0):
        f.cyl(glass, x, -0.6, 5.75, 6.35, 0.18, 0.12, segs=6)


def console(L, a, b, y, r, w=3.0):
    """Hall console with a drawer (keys, wallet), a bowl and a mirror. Lootable."""
    f, h = F(L, a, b, y, r), w / 2
    g = reg(L, f, "ConsolaHol", 0, 2.4, 1.7)
    f.box(timber, -h, h, 2.9, 3.2, -0.7, 0.7, coll=True, grp=g)
    f.box(timber, -h + 0.1, h - 0.1, 2.2, 2.9, -0.6, 0.6, grp=g)
    f.box(stucco, -h + 0.3, h - 0.3, 2.3, 2.8, 0.6, 0.66, grp=g)
    handle(f, 0, 2.55, 0.66, g)
    for x in (-h + 0.2, h - 0.2):
        for z in (-0.5, 0.5):
            f.box(timber, x - 0.1, x + 0.1, 0, 2.9, z - 0.1, z + 0.1, grp=g)
    f.cyl(turq, -0.5, 0, 3.2, 3.6, 0.6, 0.4, segs=10, grp=g)
    f.box(gold, -0.7, -0.3, 3.4, 3.55, -0.2, 0.1, grp=g)
    f.box(timber, -h + 0.2, h - 0.2, 4.0, 7.2, -0.75, -0.62)
    f.box(mirror_m, -h + 0.4, h - 0.4, 4.2, 7.0, -0.62, -0.58)


def bath_vanity(L, a, b, y, r, w=3.2):
    """Washbasin unit with a mirror cabinet over it. Lootable (DulapBaie)."""
    f, h = F(L, a, b, y, r), w / 2
    g = reg(L, f, "DulapBaie", 0, 1.6, 1.8)
    f.box(stucco, -h, h, 0.3, 2.8, -0.8, 0.8, coll=True, grp=g)
    for (x0, x1) in ((-h + 0.1, -0.05), (0.05, h - 0.1)):
        f.box(turq, x0, x1, 0.4, 2.6, 0.8, 0.86, grp=g)
    for x in (-0.3, 0.3):
        handle(f, x, 1.9, 0.86, g, vert=True)
    f.box(marble, -h - 0.1, h + 0.1, 2.8, 3.0, -0.8, 0.9, grp=g)
    f.cyl(stucco, 0, 0.1, 3.0, 3.4, 0.75, 0.85, segs=12, grp=g)
    f.cyl(chrome, 0, -0.6, 3.0, 3.9, 0.08, segs=5, grp=g)
    f.box(stucco, -h + 0.3, h - 0.3, 4.4, 7.4, -0.8, -0.25, grp=g)
    f.box(mirror_m, -h + 0.4, h - 0.4, 4.5, 7.3, -0.25, -0.2, grp=g)
    f.box(neon_w, -h + 0.5, h - 0.5, 7.5, 7.7, -0.8, -0.45)


def toilet(L, a, b, y, r):
    f = F(L, a, b, y, r)
    f.box(stucco, -1.0, 1.0, 1.4, 3.6, -1.2, -0.5, coll=True)
    f.box(stucco, -0.7, 0.7, 0, 1.6, -0.6, 1.2, coll=True)
    f.box(stucco, -0.8, 0.8, 1.6, 1.75, -0.6, 1.3)
    f.box(chrome, -0.2, 0.2, 3.6, 3.7, -1.0, -0.7)


def chest(L, a, b, y, r):
    f = F(L, a, b, y, r)
    g = reg(L, f, "Cufar", 0, 1.0, 1.9)
    f.box(timber, -1.6, 1.6, 0, 1.6, -1.0, 1.0, coll=True, grp=g)
    f.box(deep, -1.7, 1.7, 1.6, 2.1, -1.1, 1.1, grp=g)
    for x in (-1.0, 1.0):
        f.box(brass, x - 0.15, x + 0.15, 0, 2.15, -1.12, 1.12, grp=g)
    f.box(brass, -0.25, 0.25, 1.1, 1.7, 1.1, 1.2, grp=g)


def painting_safe(L, a, b, y, r, w=3.0, h=2.4):
    """A painting that hides a wall safe (its steel door shows round the frame). Lootable (epic)."""
    f = F(L, a, b, y, r)
    g = reg(L, f, "SeifTablou", 0, 0, 1.4)
    f.box(vault_m, -w / 2 - 0.5, w / 2 + 0.5, -h / 2 - 0.5, h / 2 + 0.5, -0.05, 0.05, grp=g)
    f.box(timber, -w / 2 - 0.3, w / 2 + 0.3, -h / 2 - 0.3, h / 2 + 0.3, 0.05, 0.25, grp=g)
    f.box(deep, -w / 2, w / 2, -h / 2, h / 2, 0.25, 0.3, grp=g)
    f.box(lemon, -w / 2 + 0.4, -0.2, 0.1, h / 2 - 0.4, 0.3, 0.34, grp=g)
    f.box(coral, -w / 2, w / 2, -h / 2, -0.3, 0.3, 0.34, grp=g)
    f.box(chrome, w / 2 + 0.32, w / 2 + 0.45, -0.4, 0.4, 0.0, 0.25, grp=g)


def floor_lamp(L, a, b, y):
    L.cyl(metal, a, b, y, y + 0.2, 0.7, segs=10, grp="_Interior")
    L.cyl(metal, a, b, y + 0.2, y + 6.2, 0.1, segs=5, grp="_Interior")
    L.cyl(lamp_g, a, b, y + 6.0, y + 7.4, 1.1, 0.7, segs=12, grp="_Interior")
    L.light(a, y + 6.5, b, (255, 210, 160), 14)


def curtains(L, axis, at, c, w, y0, y1, inward, m=fabric2):
    """Two drapes and a rod inside a window on the wall 'at' (inward = side of the room)."""
    d0, d1 = sorted((at + inward * 0.5, at + inward * 0.8))
    for (p0, p1) in ((c - w / 2 - 1.2, c - w / 2 + 0.25), (c + w / 2 - 0.25, c + w / 2 + 1.2)):
        if axis == "a":
            L.box(m, p0, p1, y0, y1, d0, d1, coll=False, grp="_Interior")
        else:
            L.box(m, d0, d1, y0, y1, p0, p1, coll=False, grp="_Interior")
    r0, r1 = sorted((at + inward * 0.55, at + inward * 0.7))
    if axis == "a":
        L.box(chrome, c - w / 2 - 1.5, c + w / 2 + 1.5, y1, y1 + 0.15, r0, r1, coll=False, grp="_Interior")
    else:
        L.box(chrome, r0, r1, y1, y1 + 0.15, c - w / 2 - 1.5, c + w / 2 + 1.5, coll=False, grp="_Interior")



# ---------------------------------------------------------------- Mediterranean (and Vila Panorama, big=True)
def villa_med(L, big=False):
    k = 1.25 if big else 1.0
    a0, a1, b0, b1 = -22 * k, 22 * k, -38 * k, -12
    G, Y2, TOPY = 10.0, 10.4, 19.0
    u1 = a0 + 30 * k
    ub1 = b1 - 4
    pa = 6 * k                                                            # ground floor partition
    pu = a0 + 20                                                          # upper floor partition
    W = L.wall
    floor_m = marble if big else parquet
    # ground floor
    L.box(sandst, a0 - 0.4, a1 + 0.4, -0.3, FL, b0 - 0.4, b1 + 0.4, coll=True, grp="_Casa")
    L.box(floor_m, a0 + 0.4, a1 - 0.4, FL - 0.02, FL + 0.02, b0 + 0.4, b1 - 0.4, coll=False, grp="_Interior")
    step = (a1 - a0 - 4) / 5
    fw = [a0 + 2 + step * (i + 0.5) for i in range(5)]
    wins = lambda xs, y0, y1: [(x, step * 0.5, y0, y1, "win") for x in xs]
    wall(L, "a", b1, a0, a1, 0, G, W, wins([x for x in fw if abs(x) > 4], 3.2, 7.6) + [(0, 4.4, FL, 7.6, "door")], out=1, shut=True)
    if big:
        wall(L, "a", b0, a0, a1, 0, G, W, wins(fw, 3.2, 7.6), out=-1, shut=True)
    else:                                                                 # behind the stair: none; one over the sink
        wall(L, "a", b0, a0, a1, 0, G, W, [(1.5, 3.0, 3.2, 7.6, "win"), (10.5, 3.6, 4.6, 7.6, "win")], out=-1, shut=True)
    sb = [b0 + 2 + (b1 - b0 - 4) * (i + 0.5) / 2 for i in range(2)]
    wall(L, "b", a0, b0, b1, 0, G, W, [(b_, 6, 3.2, 7.6, "win") for b_ in sb], out=-1, shut=True)
    TA0, TA1, TB0, TB1 = 20, 32, -46, -34                                 # Panorama: tower (secret room at its base)
    if big:
        wall(L, "b", a1, b0, TB0, 0, G, W, out=1)
        wall(L, "b", a1, TB1, b1, 0, G, W, [((TB1 + b1) / 2, 6, 3.2, 7.6, "win")], out=1, shut=True)
    else:
        wall(L, "b", a1, b0, b1, 0, G, W, [(b_, 6, 3.2, 7.6, "win") for b_ in sb], out=1, shut=True)
    bm_ = (b0 + b1) / 2
    wall(L, "b", pa, b0, b1, 0, G, stucco, [(bm_, 4.4, FL, 7.6, "door")])
    # stair along the back wall of the living room, rising towards +a
    st0 = a0 + 2
    stairs(L, "a", st0, 1, b0 + 0.4, b0 + 4.6, FL, Y2)
    hole = (a0 + 7, a0 + 18, b0 + 0.4, b0 + 5.0)
    tube(L.g + "_Scara", timber, [L.P(st0, FL + 3.6, b0 + 4.7), L.P(st0 + 16, Y2 + 3.6, b0 + 4.7)], 0.18, 6)
    for i in range(6):
        s_ = st0 + 1 + i * 3
        L.cyl(stucco, s_, b0 + 4.7, FL + (s_ - st0) / 1.6, FL + (s_ - st0) / 1.6 + 3.6, 0.12, segs=5, grp="_Scara")
    # first floor slab (ceiling of the ground floor and the loggia roof)
    slab(L, a0 - 0.5, a1 + 0.5, b0 - 0.5, b1 + 0.5, 9.6, Y2, stucco, hole=hole)
    slab(L, a0 + 0.4, u1 - 0.4, b0 + 0.4, ub1 - 0.4, Y2, Y2 + 0.05, floor_m, hole=hole, coll=False, grp="_Interior")
    railing(L, "a", hole[3], hole[0], hole[1] - 1.6, Y2)
    railing(L, "b", hole[0], hole[2], hole[3], Y2)
    # upper floor
    if big:
        ustep = (u1 - a0 - 4) / 3
        uw = [a0 + 2 + ustep * (i + 0.5) for i in range(3)]
        wall(L, "a", ub1, a0, u1, Y2, TOPY, W, [(uw[0], ustep * 0.5, 12.4, 16.8, "win"), (uw[1], 4.4, Y2, 17.4, "door"), (uw[2], ustep * 0.5, 12.4, 16.8, "win")], out=1, shut=True, grp="_Etaj")
        wall(L, "a", b0, a0, u1, Y2, TOPY, W, [(x, ustep * 0.5, 12.4, 16.8, "win") for x in uw], out=-1, shut=True, grp="_Etaj")
        wall(L, "b", a0, b0, ub1, Y2, TOPY, W, [(b0 + 3.0, 3.6, 12.4, 16.8, "win")], out=-1, shut=True, grp="_Etaj")
        wall(L, "b", u1, b0, ub1, Y2, TOPY, W, [((b0 + ub1) / 2 - 6, 5, 12.4, 16.8, "win")], out=1, shut=True, grp="_Etaj")
        wall(L, "b", pu, b0, ub1, Y2, TOPY, stucco, [((b0 + 5 + ub1) / 2, 4.4, Y2, 17.4, "door")], grp="_Etaj")

    else:
        # hall along the back (over the stair), then master bedroom | bathroom | walk-in dressing
        HW = -28.8
        wall(L, "a", ub1, a0, u1, Y2, TOPY, W, [(-17.5, 3.0, 12.4, 16.8, "win"), (-11.5, 4.4, Y2, 17.4, "door"),
                                               (-3.5, 2.4, 14.0, 16.8, "win"), (4, 3.0, 12.4, 16.8, "win")], out=1, shut=True, grp="_Etaj")
        wall(L, "a", b0, a0, u1, Y2, TOPY, W, [(-18.3, 3.6, 12.4, 16.8, "win"), (-9.5, 4.0, 12.4, 16.8, "win"), (1.5, 3.0, 12.4, 16.8, "win")], out=-1, shut=True, grp="_Etaj")
        wall(L, "b", a0, b0, ub1, Y2, TOPY, W, [(-35.4, 3.0, 12.4, 16.8, "win")], out=-1, shut=True, grp="_Etaj")
        wall(L, "b", u1, b0, ub1, Y2, TOPY, W, [(-31, 3.0, 12.4, 16.8, "win")], out=1, shut=True, grp="_Etaj")
        wall(L, "a", HW, a0, u1, Y2, TOPY, stucco, [(-9.7, 3.0, Y2, 17.4, "door"), (-3.5, 3.0, Y2, 17.4, "door"), (4, 3.0, Y2, 17.4, "door")], grp="_Etaj", t=0.5)
        wall(L, "b", -7, HW, ub1, Y2, TOPY, stucco, grp="_Etaj", t=0.5)
        wall(L, "b", 0, HW, ub1, Y2, TOPY, stucco, grp="_Etaj", t=0.5)
    L.box(stucco, a0 - 0.4, u1 + 0.4, TOPY - 0.6, TOPY, b0 - 0.4, ub1 + 0.4, grp="_Capac")
    L.hip(tile_r, a0, u1, b0, ub1, TOPY, 6.5)
    L.hip(tile_r, u1, a1, b0, b1, Y2, 5.0)
    L.box(stucco, a1 - 8, a1 - 5, 14, 22, b0 + 4, b0 + 7, grp="_Casa")
    L.box(tile_d, a1 - 8.4, a1 - 4.6, 22, 22.6, b0 + 3.6, b0 + 7.4, coll=False, grp="_Casa")
    # loggia + balcony (front)
    L.box(sandst, a0 + 2, a0 + 30 * k - 2, 0, 0.6, b1, b1 + 7, grp="_Loggia")
    for i in range(5):
        a = a0 + 4 + i * (30 * k - 8) / 4
        L.cyl(stucco, a, b1 + 6, 0.6, 9.4, 0.8, segs=12, coll=True, grp="_Loggia")
        L.cyl(sandst, a, b1 + 6, 8.6, 9.4, 1.1, segs=12, grp="_Loggia")
    L.box(stucco, a0 + 2, a0 + 30 * k - 2, 9.4, 10.4, b1, b1 + 7, grp="_Loggia")
    for i in range(int(30 * k / 2) - 1):
        L.cyl(stucco, a0 + 3 + i * 2, b1 + 6.5, 10.4, 12.6, 0.3, segs=6, grp="_Loggia")
    L.box(stucco, a0 + 2, a0 + 30 * k - 2, 12.6, 13.1, b1 + 6, b1 + 7, grp="_Loggia")
    collide(L.P(a0 + 15 * k, 12, b1 + 6.5), (30 * k - 4, 4, 1.0))
    L.box(tile_r, -3, 3, 7.9, 8.4, b1, b1 + 2.5, coll=False, grp="_Usa")
    f = F(L, -2.2, b1 - 0.6, FL, 0)                                        # front door leaf, swung open inwards
    f.box(turq, -0.1, 0.15, 0, 7.1, -4.2, 0, grp="_Usa")
    L.light(0, 8, b1 + 3, (255, 210, 160), 24)

    if not big:
        villa_med_interior(L, a0, a1, b0, b1, pa, u1, ub1, G, Y2, TOPY)
    else:
        villa_top_interior(L, a0, a1, b0, b1, pa, u1, ub1, pu, G, Y2, TOPY, (TA0, TA1, TB0, TB1))
    pool(L, -13 * k, 13 * k, 2, 14)


def villa_med_interior(L, a0, a1, b0, b1, pa, u1, ub1, G, Y2, TOPY):
    """The fully detailed villa (Vila Aristocrat / Vila Orhideea): every room has lootable furniture."""
    UY = Y2 + 0.05
    # ---- entrance: console with keys + mirror, coat hooks, shoe bench, umbrella stand
    console(L, -4.1, b1 - 0.4 - 0.7, FL, 2, 2.4)
    for x in (2.8, 3.6, 4.4):
        L.box(brass, x - 0.08, x + 0.08, 6.2, 6.4, b1 - 0.7, b1 - 0.4, coll=False, grp="_Interior")
        L.box([coral, deep, lemon][int((x - 2.8) / 0.8 + 0.1)], x - 0.35, x + 0.35, 3.8, 6.2, b1 - 1.0, b1 - 0.7, coll=False, grp="_Interior")
    L.box(timber, 2.4, 4.8, 1.6, 1.9, b1 - 1.6, b1 - 0.4, grp="_Interior")
    L.box(timber, 2.5, 4.7, FL, 1.6, b1 - 1.5, b1 - 0.5, coll=False, grp="_Interior")
    for x in (2.9, 3.6, 4.3):
        L.box(slab_d, x - 0.25, x + 0.25, FL + 0.1, FL + 0.5, b1 - 1.4, b1 - 0.7, coll=False, grp="_Interior")
    L.cyl(turq, 5.2, b1 - 1.0, FL, FL + 2.2, 0.35, segs=8, grp="_Interior")
    L.cyl(coral, 5.2, b1 - 1.0, FL + 1.2, FL + 4.0, 0.08, segs=4, grp="_Interior")
    L.box(fabric2, -3, 3, FL, FL + 0.06, b1 - 4.0, b1 - 0.5, coll=False, grp="_Interior")       # door mat
    # ---- living room (a0..pa): ONE sofa facing the TV, the drinks bar, a display cabinet
    lb = -18.5
    tv(L, pa - 1.3, lb, FL, 3)
    sofa(L, -10, lb, FL, 1, fabric, 8)
    coffee_table(L, -4.5, lb, FL, 1)
    rug(L, -13, 0.5, lb - 5, lb + 5, FL, fabric2)
    L.box(timber, -11.4, -9.4, FL, FL + 2.2, -24.6, -23.4, grp="_Interior")                # side table + lamp
    L.cyl(lamp_g, -10.4, -24.0, FL + 2.2, FL + 3.6, 0.6, 0.4, segs=10, grp="_Interior")
    L.light(-10.4, FL + 3.4, -24.0, (255, 200, 150), 10)
    floor_lamp(L, -10.2, -13.6, FL)
    vitrina(L, a0 + 1.4, -25, FL, 1)
    bar(L, pa - 1.5, -31, FL, 3, 4.4)
    plant(L, -20.2, b1 - 1.8, FL, 1.1)
    plant(L, 1.6, -24.5, FL, 0.8)
    pendant(L, -6, lb, G - 0.4)
    L.box(timber, -9.0, -6.6, FL, FL + 4.4, b0 + 4.62, b0 + 4.72, coll=False, grp="_Interior")      # under-stair cupboard door
    L.box(brass, -6.9, -6.75, FL + 2.0, FL + 2.6, b0 + 4.72, b0 + 4.8, coll=False, grp="_Interior")
    curtains(L, "a", b1, -16, 4, FL + 2.6, FL + 7.6, -1)
    curtains(L, "a", b1, -8, 4, FL + 2.6, FL + 7.6, -1)
    # ---- kitchen + dining (pa..a1): drawers, fridge, pantry, wine rack
    kitchen(L, 14, b0 + 0.4 + 1.3, FL, 0, w=14.4, sink_x=-3.5)
    L.box(chrome, 6.9, 8.1, FL + 3.3, FL + 4.4, b0 + 0.9, b0 + 1.9, grp="_Interior")      # kettle, board, pots, fruit
    L.box(timber, 11.8, 13.1, FL + 3.3, FL + 3.45, b0 + 1.2, b0 + 2.6, coll=False, grp="_Interior")
    L.cyl(metal, 14.0, b0 + 1.7, FL + 3.45, FL + 4.2, 0.55, segs=10, grp="_Interior")
    L.cyl(coral, 14.0, b0 + 1.7, FL + 4.2, FL + 4.35, 0.6, segs=10, grp="_Interior")
    island(L, 13.5, -29.5, FL, 0, 6)
    dining(L, 14, -18.5, FL, 0)
    wine_rack(L, pa + 1.3, -31.5, FL, 1)
    wardrobe(L, a1 - 1.6, -25, FL, 3, 4, kind="Camara")
    pendant(L, 11.5, -29.5, G - 0.4, rng_=12)
    pendant(L, 15.5, -29.5, G - 0.4, rng_=12)
    pendant(L, 14, -18.5, G - 0.4, big=True)
    for x in (8, 16):
        curtains(L, "a", b1, x, 4, FL + 2.6, FL + 7.6, -1, lemon)
    # ---- upstairs hall (over the stair): chest, the painting-safe, linen cupboard
    chest(L, -18.3, b0 + 1.4, UY, 0)
    painting_safe(L, a0 + 0.45, -31.6, UY + 5.4, 1, 2.8, 2.2)
    wardrobe(L, u1 - 1.6, -35.5, UY, 3, 4, kind="DulapLenjerie")
    plant(L, -20.4, -30.4, UY, 0.8)
    L.box(fabric, -14.6, 6.6, UY, UY + 0.06, -32.4, -29.6, coll=False, grp="_Interior")        # runner
    pendant(L, -18, -32, TOPY - 0.6, rng_=14)
    pendant(L, 2, -31, TOPY - 0.6, rng_=14)
    for x in (-15.5, 0.6):
        painting(L, x, -28.8 - 0.3, UY + 5.6, 2, 2.6, 2.0, [lilac, mint][int(x > 0)])
    # ---- master bedroom (a0..-7): bed + 2 nightstands, wardrobe, dresser with the jewellery box
    bed(L, a0 + 0.4 + 4.8, -22.4, UY, 1, turq, 6.4)
    wardrobe(L, -14.5, -27.35, UY, 0, 5)
    dresser(L, -8.45, -23, UY, 3, 4.5)
    rug(L, -18, -10.5, -27, -17.8, UY, cushion)
    painting(L, a0 + 0.45, -22.4, UY + 6.6, 1, 5.0, 2.2, coral)
    curtains(L, "a", ub1, -11.5, 4.4, UY + 0.2, UY + 7.2, -1, cushion)
    pendant(L, -14.5, -22.4, TOPY - 0.6)
    # ---- bathroom (-7..0): tub, washbasin with a mirror cabinet, toilet, towels
    bathtub(L, -3.5, -21.4, UY, 2)
    bath_vanity(L, -5.95, -25.5, UY, 1)
    toilet(L, -1.45, -23, UY, 3)
    L.box(mint, -6.7, -0.3, UY, UY + 0.04, -28.5, -16.4, coll=False, grp="_Interior")       # tiles
    L.box(mint, -6.75, -6.7, UY, UY + 4.0, -28.5, -16.4, coll=False, grp="_Interior")
    L.box(mint, -0.3, -0.25, UY, UY + 4.0, -28.5, -16.4, coll=False, grp="_Interior")
    L.box(chrome, -0.45, -0.3, UY + 4.6, UY + 4.75, -27.6, -25.6, coll=False, grp="_Interior")      # towel rail + towels
    L.box(coral, -0.7, -0.45, UY + 3.0, UY + 4.75, -27.4, -26.6, coll=False, grp="_Interior")
    L.box(lemon, -0.7, -0.45, UY + 3.3, UY + 4.75, -26.5, -25.8, coll=False, grp="_Interior")
    L.box(fabric2, -5.2, -1.8, UY, UY + 0.06, -23.8, -22.2, coll=False, grp="_Interior")
    plant(L, -1.2, -17.4, UY, 0.6)
    pendant(L, -3.5, -24, TOPY - 0.6, rng_=12)
    # ---- walk-in dressing (0..8): two wardrobes, shoe shelves, the main safe
    wardrobe(L, 1.45, -25, UY, 1, 5)
    wardrobe(L, 6.55, -25, UY, 3, 5)
    LOOT[L.name] = safe(L, 6.25, -18.6, UY, 3)
    for k in range(4):
        y_ = UY + 0.4 + k * 1.3
        L.box(timber, 0.25, 2.2, y_ - 0.12, y_, -21.6, -16.6, grp="_Interior")
        for j in range(3):
            bz = -21.0 + j * 1.6
            L.box([coral, slab_d, lemon, turq][(j + k) % 4], 0.5, 1.9, y_, y_ + 0.5, bz, bz + 1.1, coll=False, grp="_Interior")
    L.box(timber, 0.25, 0.45, UY, UY + 5.4, -21.6, -16.6, grp="_Interior")
    L.cyl(cushion, 3.9, -21.5, UY, UY + 1.6, 1.0, segs=12, coll=True, grp="_Interior")       # pouf
    pendant(L, 4, -22.5, TOPY - 0.6, big=True, rng_=14)


def villa_top_interior(L, a0, a1, b0, b1, pa, u1, ub1, pu, G, Y2, TOPY, T):
    TA0, TA1, TB0, TB1 = T
    # open-plan living + dining + kitchen (a0..pa): marble, chandeliers
    lb = (b0 + b1) / 2 + 1
    tv(L, a0 + 1.3, lb, FL, 1)
    sofa(L, a0 + 13, lb, FL, 3, deep, 10)
    bar(L, a0 + 3.3, b1 - 1.5, FL, 2, 3.6)
    coffee_table(L, a0 + 7.5, lb, FL, 1)
    rug(L, a0 + 3, a0 + 16, lb - 7, lb + 7, FL, fabric2)
    pendant(L, a0 + 8, lb, G - 0.4, big=True, rng_=26)
    kitchen(L, (a0 + 20 + pa) / 2, b0 + 0.4 + 1.3, FL, 0, w=pa - a0 - 22)
    island(L, (a0 + 20 + pa) / 2, b0 + 10, FL, 0, 9)
    dining(L, (a0 + 16 + pa) / 2, b1 - 8, FL, 0, 4)
    pendant(L, (a0 + 16 + pa) / 2, b1 - 8, G - 0.4, big=True)
    for p in ((pa - 1.8, b1 - 1.8),):
        plant(L, p[0], p[1], FL, 1.1)
    # study / library (pa..a1): desk, armchair, bookshelves - one of them on the tower wall is the secret door
    sc = (pa + TA0) / 2
    desk(L, sc, b1 - 5, FL, 2)
    vitrina(L, pa + 1.4, (TB1 + b1) / 2 - 2, FL, 1)
    bookshelf(L, pa + 1.3, b0 + 5, FL, 1)
    bookshelf(L, pa + 1.3, b0 + 12, FL, 1)
    bookshelf(L, (pa + TA0) / 2, b0 + 1.3, FL, 0, 8)
    rug(L, pa + 2, TA0 - 2, b1 - 14, b1 - 2, FL, deep)
    pendant(L, sc, (b0 + b1) / 2, G - 0.4)
    painting(L, a1 - 0.45, b1 - 3.5, FL + 5.5, 3, 4, 3, tile_r)
    # tower: hollow walls, the ground floor is the secret vault, reachable only through the bookshelf door
    dc = (TB0 + TB1) / 2
    wall(L, "b", TA0, TB0, TB1, 0, 28, stucco, [(dc, 4.0, FL, 7.6, "door")], grp="_Turn", frame=timber)
    wall(L, "b", TA1, TB0, TB1, 0, 28, stucco, grp="_Turn")
    wall(L, "a", TB0, TA0, TA1, 0, 28, stucco, grp="_Turn")
    wall(L, "a", TB1, TA0, TA1, 0, 28, stucco, grp="_Turn")
    L.hip(tile_r, TA0, TA1, TB0, TB1, 28, 6)
    L.box(stucco, TA0 - 0.4, TA1 + 0.4, 27.4, 28, TB0 - 0.4, TB1 + 0.4, grp="_Turn")
    for bb_ in (TB0 - 0.45, TB1 + 0.45):
        L.box(win_w, TA0 + 2, TA1 - 2, 21, 26, bb_ - 0.06, bb_ + 0.06, coll=False, grp="_Ferestre")
    L.light((TA0 + TA1) / 2, 30, (TB0 + TB1) / 2, (255, 196, 140), 40, "flood")
    VA0, VA1, VB0, VB1 = TA0 + 0.4, TA1 - 0.4, TB0 + 0.4, TB1 - 0.4
    L.box(vault_m, VA0, VA1, 0, FL, VB0, VB1, grp="_CameraSecreta")
    L.box(vault_m, VA0, VA1, 9.4, 9.6, VB0, VB1, grp="_Planseu_Seif")
    for (p0, p1, q0, q1) in ((VA0, VA1, VB0, VB0 + 0.15), (VA0, VA1, VB1 - 0.15, VB1), (VA1 - 0.15, VA1, VB0, VB1)):
        L.box(vault_m, p0, p1, FL, 9.4, q0, q1, coll=False, grp="_CameraSecreta")       # steel lining
    L.box(vault_m, VA0, VA0 + 0.15, FL, 9.4, VB0, dc - 2.3, coll=False, grp="_CameraSecreta")
    L.box(vault_m, VA0, VA0 + 0.15, FL, 9.4, dc + 2.3, VB1, coll=False, grp="_CameraSecreta")
    L.box(vault_m, VA0, VA0 + 0.15, 7.9, 9.4, dc - 2.3, dc + 2.3, coll=False, grp="_CameraSecreta")
    # the bookshelf door (moved by the game, so no static colliders) + matching fixed shelves either side
    bookshelf(L, TA0 - 1.3, dc, FL, 3, 4.0, grp="_UsaSecreta", coll=False)
    L.box(timber, TA0 - 0.35, TA0 + 0.35, FL, 7.6, dc - 2, dc + 2, coll=False, grp="_UsaSecreta")
    bookshelf(L, TA0 - 1.3, TB0 + 2.1, FL, 3, 3.6)
    bookshelf(L, TA0 - 1.3, TB1 - 2.1, FL, 3, 3.6)
    # inside: laser curtain behind the door, gold, cash, a diamond, the big vault door
    lasers = []
    for yy in (1.4, 3.0, 4.6, 6.2):
        a = VA0 + 2.2
        L.box(laser, a - 0.06, a + 0.06, FL + yy - 0.06, FL + yy + 0.06, VB0 + 0.2, VB1 - 0.2, coll=False, grp="_CameraSecreta_Laser")
        u, yw, w = L.P(a, FL + yy, (VB0 + VB1) / 2)
        lasers.append((u, yw, w))
    for b_ in (VB0 + 0.3, VB1 - 0.3):
        L.box(metal, VA0 + 1.9, VA0 + 2.5, FL, 7.4, b_ - 0.3, b_ + 0.3, coll=False, grp="_CameraSecreta")
    for (a, b_) in ((VA1 - 2.2, VB0 + 2.0), (VA1 - 2.2, VB1 - 2.0)):    # gold bar pyramids on steel tables
        L.box(vault_m, a - 1.6, a + 1.6, FL, FL + 2.6, b_ - 1.4, b_ + 1.4, grp="_CameraSecreta")
        for lvl in range(3):
            for i in range(3 - lvl):
                for j in range(2):
                    x = a - 1.0 + i * 1.0 + lvl * 0.5
                    z = b_ - 0.55 + j * 1.1
                    L.box(gold, x - 0.45, x + 0.45, FL + 2.6 + lvl * 0.5, FL + 3.1 + lvl * 0.5, z - 0.3, z + 0.3, coll=False, grp="_CameraSecreta_Aur")
    for (a, b_) in ((VA0 + 5.2, VB0 + 1.6), (VA0 + 5.2, VB1 - 1.6)):    # cash bundles on pallets
        L.box(timber, a - 1.6, a + 1.6, FL, FL + 0.6, b_ - 1.2, b_ + 1.2, grp="_CameraSecreta")
        for lvl in range(4):
            L.box(cash, a - 1.4, a + 1.4, FL + 0.6 + lvl * 0.7, FL + 1.25 + lvl * 0.7, b_ - 1.0, b_ + 1.0, coll=lvl == 0, grp="_CameraSecreta_Bani")
            L.box(stucco, a - 0.15, a + 0.15, FL + 0.6 + lvl * 0.7, FL + 1.27 + lvl * 0.7, b_ - 1.02, b_ + 1.02, coll=False, grp="_CameraSecreta_Bani")
    dm = (VA0 + 7.4, (VB0 + VB1) / 2)                                    # diamond in a glass case in the middle
    L.box(stucco, dm[0] - 1, dm[0] + 1, FL, FL + 3.4, dm[1] - 1, dm[1] + 1, grp="_CameraSecreta")
    L.box(glass, dm[0] - 0.9, dm[0] + 0.9, FL + 3.4, FL + 5.6, dm[1] - 0.9, dm[1] + 0.9, coll=False, grp="_CameraSecreta")
    u, yy, w = L.P(dm[0], FL + 4.3, dm[1])
    blob(L.g + "_CameraSecreta_Diamant", neon_c, u, yy, w, 0.55, 0.75, 0.55, 1)
    L.box(vault_m, VA1 - 1.3, VA1 - 0.15, FL, 8.4, dm[1] - 2.0, dm[1] + 2.0, grp="_CameraSecreta")   # vault door on the back wall
    L.box(chrome, VA1 - 1.55, VA1 - 1.3, FL + 4.0, FL + 4.4, dm[1] - 1.5, dm[1] + 1.5, coll=False, grp="_CameraSecreta")
    L.box(chrome, VA1 - 1.55, VA1 - 1.3, FL + 2.7, FL + 5.7, dm[1] - 0.2, dm[1] + 0.2, coll=False, grp="_CameraSecreta")
    L.box(gold, VA1 - 1.6, VA1 - 1.3, FL + 3.9, FL + 4.5, dm[1] - 0.3, dm[1] + 0.3, coll=False, grp="_CameraSecreta")
    L.light((VA0 + VA1) / 2, 8.5, (VB0 + VB1) / 2, (255, 70, 70), 16)
    L.light(dm[0], FL + 7, dm[1], (120, 230, 255), 10)
    SECRET.update(name=L.name, loot=L.P(dm[0], FL + 4.3, dm[1]), door=L.P(TA0, FL + 3.6, dc), door_size=(0.7, 7.2, 4.0),
                  lasers=lasers, laser_len=VB1 - VB0 - 0.4,
                  room=L.P((VA0 + VA1) / 2, 5, (VB0 + VB1) / 2), room_size=(VA1 - VA0, 9.2, VB1 - VB0))
    # upper floor: master suite (a0..pu) + dressing / bath (pu..u1)
    mb = (b0 + 5 + ub1) / 2
    bed(L, a0 + 0.4 + 4.8, mb, Y2, 1, deep, 8)
    rug(L, a0 + 6, a0 + 18, mb - 6, mb + 6, Y2 + 0.05, cushion)
    dresser(L, pu - 1.6, ub1 - 4, Y2, 3, 4.5)
    LOOT[L.name] = safe(L, pu - 2.2, b0 + 6.8, Y2, 3)
    painting(L, a0 + 0.45, mb + 9, Y2 + 6.5, 1, 4, 3, coral)
    pendant(L, a0 + 10, mb, TOPY - 0.6, big=True)
    bathtub(L, u1 - 5.4, (b0 + ub1) / 2 + 2, Y2, 3)
    wardrobe(L, pu + 1.6, b0 + 5, Y2, 1, 7)
    wardrobe(L, pu + 1.6, ub1 - 5, Y2, 1, 7)
    plant(L, 2, ub1 - 2, Y2)
    bath_vanity(L, u1 - 1.2, ub1 - 4, Y2, 3)
    toilet(L, u1 - 1.6, ub1 - 8, Y2, 3)
    pendant(L, (pu + u1) / 2, (b0 + ub1) / 2, TOPY - 0.6)


# ---------------------------------------------------------------- Modern
def villa_mod(L):
    W = L.wall
    # ground floor shell (-24..8, -38..-14), polished concrete
    L.box(sandst, -24.4, 8.4, -0.3, FL, -38.4, -13.6, grp="_Casa")
    L.box(conc, -23.6, 7.6, FL - 0.02, FL + 0.02, -37.6, -14.4, coll=False, grp="_Interior")
    wall(L, "a", -38, -24, 8, 0, 9, stucco, [(-14, 12, 5.2, 7.8, "win"), (0, 8, 5.2, 7.8, "win")], out=-1, frame=slab_d)
    wall(L, "a", -14, -24, 8, 0, 9, stucco, [(-17, 9, 1.2, 7.8, "win"), (-9.5, 5, FL, 7.8, "door"), (0, 13, 1.2, 7.8, "win")], out=1, frame=slab_d)
    wall(L, "b", -24, -38, -14, 0, 9, stucco, [(-26, 8, 2.0, 7.8, "win")], out=-1, frame=slab_d)
    wall(L, "b", 8, -38, -14, 0, 9, stucco, [(-18, 5, 2.0, 7.8, "win")], out=1, frame=slab_d)
    # garage (10..24, -34..-20), hollow, with a car inside
    wall(L, "a", -34, 10, 24, 0, 9, stucco, out=-1, grp="_Garaj")
    wall(L, "b", 10, -34, -20, 0, 9, stucco, out=-1, grp="_Garaj")
    wall(L, "b", 24, -34, -20, 0, 9, stucco, out=1, grp="_Garaj")
    wall(L, "a", -20, 10, 24, 0, 9, stucco, [(17, 10, 0.2, 7.2, "door")], out=1, grp="_Garaj", frame=slab_d)
    L.box(timber, 12, 22, 0.2, 7.2, -19.85, -19.55, grp="_Garaj")
    L.box(conc, 10.4, 23.6, -0.2, 0.2, -33.6, -20.4, grp="_Garaj")
    f = F(L, 17, -27, 0.2, 0)
    f.box(coral, -2.6, 2.6, 0.8, 3.0, -5.5, 5.5)
    f.box(coral, -2.4, 2.4, 3.0, 4.6, -2.5, 2.0)
    f.box(win_g, -2.3, 2.3, 3.2, 4.4, 2.0, 2.2)
    for x in (-2.4, 2.4):
        for z in (-3.6, 3.6):
            f.box(slab_d, x - 0.45, x + 0.45, 0, 1.7, z - 0.85, z + 0.85)
    # stair from the living room to the upper floor (along +b)
    stairs(L, "b", -37.2, 1, 2, 7, FL, 10.0)
    hole = (1.8, 7.4, -33.6, -20.4)
    # roof of the ground floor (terrace) + floor of the upper storey, split so nothing overlaps
    L.box(slab_d, -25.5, -6, 9, 10, -39.5, -12.5, grp="_Planseu")
    L.box(slab_d, -6, 9.5, 9, 10, -39.5, -34, grp="_Planseu")
    slab(L, -6, 24, -34, -4, 9, 10, slab_d, hole=hole)
    slab(L, -5.6, 23.6, -33.6, -4.4, 10, 10.05, parquet, hole=hole, coll=False, grp="_Interior")
    railing(L, "b", hole[0], hole[2], hole[3], 10.0, chrome)
    railing(L, "b", hole[1], hole[2], hole[3] - 2.5, 10.0, chrome)
    # upper floor (-6..24, -34..-4), glass to the sea side, timber cladding, door to the roof terrace
    wall(L, "a", -4, -6, 24, 10, 18.5, W, [(9, 26, 11.2, 17.6, "win")], out=1, grp="_Etaj", frame=slab_d)
    wall(L, "a", -34, -6, 24, 10, 18.5, W, [(16, 10, 14.5, 17.2, "win")], out=-1, grp="_Etaj", frame=slab_d)
    wall(L, "b", -6, -34, -4, 10, 18.5, W, [(-20, 4.4, 10, 17.4, "door"), (-9, 5, 11.5, 17, "win")], out=-1, grp="_Etaj", frame=slab_d)
    wall(L, "b", 24, -34, -4, 10, 18.5, W, [(-12, 6, 11.5, 17, "win")], out=1, grp="_Etaj", frame=slab_d)
    L.box(timber, 24.4, 24.7, 10, 18.5, -34, -15, coll=False, grp="_Lemn")
    L.box(timber, -6.7, -6.4, 10, 18.5, -34, -23, coll=False, grp="_Lemn")
    wall(L, "b", 9, -34, -18, 10, 18.5, stucco, grp="_Etaj", t=0.5)                 # partition: hall / suite
    L.box(slab_d, -7.5, 25.5, 18.5, 19.6, -35.5, -2.5, grp="_Capac")
    for a in (-4, 22):
        L.cyl(slab_d, a, -5, 0, 9, 0.45, segs=8, coll=True, grp="_Casa")
    # roof terrace on the ground floor slab
    L.box(glass, -25.3, -7.7, 10, 12.4, -12.7, -12.5, coll=True, grp="_Terasa")
    L.box(slab_d, -25.3, -7.7, 12.4, 12.7, -12.8, -12.4, coll=False, grp="_Terasa")
    L.box(glass, -25.5, -25.3, 10, 12.4, -39.3, -12.7, coll=True, grp="_Terasa")
    L.box(glass, -25.3, -6, 10, 12.4, -39.3, -39.1, coll=True, grp="_Terasa")
    L.box(turq, -24.5, -18, 10, 10.25, -20, -13, coll=False, grp="_Terasa")
    armchair(L, -21, -30, 10.0, 0, cushion)
    armchair(L, -14, -30, 10.0, 0, cushion)
    L.box(sandst, -24, 24, 0, 0.5, -14, -2, coll=False, grp="_Terasa")
    # ground floor: open kitchen + a lounge facing the glass
    kitchen(L, -15, -37.6 + 1.3, FL, 0, 14)
    island(L, -15, -29.5, FL, 0)
    sofa(L, -3, -25, FL, 0, fabric2, 10)
    coffee_table(L, -3, -20, FL)
    rug(L, -10, 4, -27, -16, FL, deep)
    vitrina(L, -22.6, -18.5, FL, 1)
    plant(L, 6, -16, FL, 0.8)
    pendant(L, -15, -29.5, 9, rng_=16)
    pendant(L, -3, -21, 9, rng_=18)
    # upper floor: suite with bed, lounge chairs at the glass, bath, safe
    bed(L, 16.5, -33.6 + 4.8, 10.0, 0, deep, 8)
    dresser(L, 22.4, -26, 10.0, 3, 4.5)
    bathtub(L, 21, -16, 10.0, 0)
    LOOT[L.name] = safe(L, 10.8, -24, 10.0, 1)
    desk(L, -2, -31.6, 10.0, 0)
    bookshelf(L, -5.1, -26.5, 10.0, 1, 6)
    painting(L, 9.3, -28, 15.5, 1, 4, 3, coral)
    pendant(L, 16, -22, 18.5)
    pendant(L, 1.5, -14, 18.5, rng_=14)
    L.light(8, 8.5, -8, (255, 214, 170), 26)
    pool(L, -20, 6, 4, 14)


# ---------------------------------------------------------------- Hacienda
def villa_hac(L):
    W = L.wall
    L.box(sandst, -26.4, 26.4, -0.3, FL, -38.4, -25.6, grp="_Casa")
    L.box(sandst, 11.6, 26.4, -0.3, FL, -26.4, -5.6, grp="_Casa")
    L.box(sandst, -26.4, -11.6, -0.3, FL, -25.6, -23.6, grp="_Casa")
    L.box(terracotta_f, -25.6, 25.6, FL - 0.02, FL + 0.02, -37.6, -26.4, coll=False, grp="_Interior")
    L.box(terracotta_f, 12.4, 25.6, FL - 0.02, FL + 0.02, -26.4, -6.4, coll=False, grp="_Interior")
    L.box(terracotta_f, -25.6, -12.4, FL - 0.02, FL + 0.02, -26.4, -24.4, coll=False, grp="_Interior")
    win = lambda c, w=4.2: (c, w, 2.8, 7.0, "win")
    # long wing + side wing (single storey, 0..9)
    wall(L, "a", -38, -12, 26, 0, 9, W, [win(-6), win(6), win(19)], out=-1, shut=True)
    wall(L, "a", -26, -12, 12, 0, 9, W, [(-4, 4.4, FL, 7.4, "door"), (4, 4.4, FL, 7.4, "door")], out=1)
    wall(L, "b", 26, -38, -6, 0, 9, W, [win(-32)], out=1, shut=True)
    wall(L, "a", -6, 12, 26, 0, 9, W, [win(15, 3.4), (20.5, 4.4, FL, 7.4, "door")], out=1, shut=True)
    wall(L, "b", 12, -26, -6, 0, 9, W, [win(-16), win(-10)], out=-1, shut=True)
    wall(L, "b", 12, -38, -26, 0, 9, stucco, [(-32, 4.4, FL, 7.4, "door")])
    wall(L, "a", -26, 12, 26, 0, 9, stucco, [(15.5, 4.4, FL, 7.4, "door")])
    # tower (-26..-12, -38..-24), two storeys
    for (y0, y1) in ((0, 9.4), (9.4, 18)):
        up = y0 > 0
        tg = "_Etaj" if up else "_Parter"
        wy = (y0 + 2.0, y0 + 6.6) if up else (2.8, 7.0)
        wall(L, "a", -38, -26, -12, y0, y1, W, [(-19, 4.2, wy[0], wy[1], "win")], out=-1, shut=True, grp=tg)
        wall(L, "b", -26, -38, -24, y0, y1, W, [(-31, 4.2, wy[0], wy[1], "win")], out=-1, shut=True, grp=tg)
        wall(L, "a", -24, -26, -12, y0, y1, W, [(-19, 4.2, wy[0], wy[1], "win")], out=1, shut=True, grp=tg)
        wall(L, "b", -12, -38, -24, y0, y1, W, [(-35.5, 3.6, FL, 7.4, "door")] if not up else [(-31, 4.2, wy[0], wy[1], "win")], out=1, shut=up, grp=tg)
    stairs(L, "b", -37.2, 1, -25.2, -21.2, FL, 9.4, run=1.3)
    hole = (-25.4, -20.8, -35.4, -24.4)
    slab(L, -26.4, -11.6, -38.4, -23.6, 8.6, 9.4, timber, hole=hole)
    railing(L, "b", hole[1], hole[2], -28.5, 9.4)
    railing(L, "a", hole[2], hole[0], hole[1], 9.4)
    tube(L.g + "_Scara", timber, [L.P(-21.1, FL + 3.6, -37.2), L.P(-21.1, 9.4 + 3.6, -25.5)], 0.18, 6)
    L.hip(tile_r, -26, 26, -38, -26, 9, 4.2)
    L.hip(tile_r, 12, 26, -26, -6, 9, 4.2)
    L.hip(tile_r, -26, -12, -38, -24, 18, 5.5)
    for a in range(-10, 26, 4):                                         # exposed ceiling beams
        L.box(timber, a - 0.35, a + 0.35, 7.9, 8.5, -37.6, -26.4, coll=False, grp="_Grinzi")
    for b_ in range(-24, -6, 4):
        L.box(timber, 12.4, 25.6, 7.9, 8.5, b_ - 0.35, b_ + 0.35, coll=False, grp="_Grinzi")
    # arcade, courtyard, pergola (outside)
    for a in (-8, 0, 8):
        L.cyl(stucco, a, -24.5, 0, 7.2, 0.9, segs=12, coll=True, grp="_Arcade")
    L.box(sandst, -12, 12, 7.2, 8.0, -25.6, -23.6, grp="_Arcade")
    L.box(sandst, -26, 12, 0, 0.5, -23.6, -6, coll=False, grp="_Curte")
    for a in range(-24, 12, 4):
        L.box(timber, a - 0.4, a + 0.4, 8.0, 8.8, -23.6, -6, coll=False, grp="_Pergola")
    for b in (-22, -8):
        L.box(timber, -24.5, 11, 7.2, 8.0, b - 0.5, b + 0.5, coll=False, grp="_Pergola")
    for (a, b) in ((-24, -8), (-8, -8)):
        L.cyl(timber, a, b, 0, 7.2, 0.5, segs=8, coll=True, grp="_Pergola")
    for k in range(6):
        u, y, w = L.P(-22 + k * 6, 9.2, -16 + (k % 2) * 6)
        blob(L.g + "_Pergola", flower_p, u, y, w, 2.2, 0.9, 2.0, 1)
    f = F(L, 18.3, -6.6, FL, 0)
    f.box(turq, -0.1, 0.15, 0, 7.0, -4.2, 0, grp="_Usa")
    # living room (-12..12): fireplace, sofa, armchairs, rug
    fireplace(L, 0, -36.0, FL, 0)
    sofa(L, 0, -30.5, FL, 2, fabric2, 10)
    coffee_table(L, 0, -33.8, FL)
    rug(L, -7, 7, -36.5, -28, FL, tile_r)
    bar(L, 9.5, -27.5, FL, 2, 4.4)
    vitrina(L, -9.5, -27.4, FL, 2)
    pendant(L, 0, -32, 8.3)
    # tower ground floor: dining; upper floor: reading room with a telescope
    dining(L, -16.4, -29.5, FL, 1, 2)
    pendant(L, -16.4, -29.5, 8.6, rng_=14)
    bookshelf(L, -14.5, -36.7, 9.4, 0, 4)
    chest(L, -15, -29, 9.4, 3)
    f = F(L, -19, -26.2, 9.4, 0)
    for k in range(3):
        f.box(timber, -0.1 + (k - 1) * 0.9, 0.1 + (k - 1) * 0.9, 0, 4.2, -0.6 + abs(k - 1) * 0.3, -0.4 + abs(k - 1) * 0.3)
    f.box(chrome, -0.3, 0.3, 4.2, 4.8, -1.6, 1.4)
    L.light(-18, 16.5, -31, (255, 200, 150), 16)
    # kitchen (12..26, -38..-26)
    kitchen(L, 19, -37.6 + 1.3, FL, 0, 12)
    island(L, 19, -30.5, FL, 0, 6)
    pendant(L, 19, -31, 8.3, rng_=14)
    # master bedroom in the side wing, the safe by the front door
    bed(L, 25.6 - 4.8, -16, FL, 3, cushion, 6)
    wardrobe(L, 13.6, -22.5, FL, 1, 4)
    LOOT[L.name] = safe(L, 24.1, -8.6, FL, 3)
    dresser(L, 21.5, -24.5, FL, 0, 5)
    rug(L, 14, 23, -19, -13, FL, fabric2)
    painting(L, 25.55, -16, FL + 6.6, 3, 4, 2.2, turq)
    pendant(L, 18, -16, 8.3)
    pool(L, -22, 2, 2, 12)


def villa_top(L):
    villa_med(L, big=True)
    for s in (-1, 1):                                                         # flagpoles + a fountain at the entry
        L.cyl(stucco, s * 18, 40, 0, 14, 0.3, segs=8, grp="_Fantana")
        L.box(coral, s * 18 + 0.3, s * 18 + 4.3, 11, 13.6, 39.9, 40.1, coll=False, grp="_Fantana")
    L.cyl(sandst, 0, 30, 0, 1.2, 6, segs=24, coll=True, grp="_Fantana")
    L.cyl(water, 0, 30, 1.0, 1.15, 5.2, segs=24, grp="_Fantana")
    L.cyl(sandst, 0, 30, 1.2, 4.5, 0.8, segs=12, grp="_Fantana")
    L.cyl(water, 0, 30, 4.5, 5.2, 2.2, 0.6, segs=16, grp="_Fantana")


for l in LOTS:
    L = Lot(l)
    lot_base(L)
    {"med": villa_med, "mod": villa_mod, "hac": villa_hac, "top": villa_top}[L.style](L)

# ================================================================ roads: asphalt ribbon, curbs, centre line, lamps
RG = "Drum_Deal"


def ribbon(pts, half, y_off, y_th, m, group, coll=False):
    b = bm(group, m)
    prev = None
    for i in range(len(pts)):
        p = pts[i]
        q0, q1 = pts[max(i - 1, 0)], pts[min(i + 1, len(pts) - 1)]
        du, dw = q1[0] - q0[0], q1[2] - q0[2]
        n = math.hypot(du, dw) or 1
        nu, nw = -dw / n, du / n
        a = [(p[0] + nu * o, p[1] + y_off, p[2] + nw * o) for o in half]
        vt = [b.verts.new(B(u, y, w)) for u, y, w in a]
        vb = [b.verts.new(B(u, y - y_th, w)) for u, y, w in a]
        if prev:
            pt, pb = prev
            b.faces.new((pt[0], pt[1], vt[1], vt[0]))
            b.faces.new((pb[1], pb[0], vb[0], vb[1]))
            b.faces.new((pt[0], vt[0], vb[0], pb[0]))
            b.faces.new((vt[1], pt[1], pb[1], vb[1]))
        prev = (vt, vb)


for r in ROADS:
    ribbon(r, (-RW_ / 2, RW_ / 2), 0.0, 3.0, asph, RG)
    k0 = next(i for i, p in enumerate(r) if math.hypot(p[0] + CUT_C, p[2] - (TW_ - CUT_C)) > R_OUT - 0.05)
    rk = r[k0:]
    ribbon(rk, (-RW_ / 2 - 1.4, -RW_ / 2), 0.45, 3.4, curb, RG)
    ribbon(rk, (RW_ / 2, RW_ / 2 + 1.4), 0.45, 3.4, curb, RG)
    ribbon(rk, (-RW_ / 2 - 5.4, -RW_ / 2 - 1.4), 0.35, 3.3, paver_p, RG + "_Trotuar")
    ribbon(rk, (RW_ / 2 + 1.4, RW_ / 2 + 5.4), 0.35, 3.3, paver_p, RG + "_Trotuar")
    # fill the thin slivers between the straight start of the road and the curved edge of the ring road
    th0 = math.atan2(r[k0][2] - (TW_ - CUT_C), r[k0][0] + CUT_C)
    for side_ in (-1, 1):
        for (o0, o1, m_, yt) in ((0, RW_ / 2, asph, 0.2), (RW_ / 2, RW_ / 2 + 5.4, paver_p, 0.35)):
            dth0, dth1 = math.asin(o0 / R_OUT), math.asin(o1 / R_OUT)
            arcp = [(-CUT_C + R_OUT * math.cos(th0 + side_ * (dth0 + (dth1 - dth0) * t / 6)), TW_ - CUT_C + R_OUT * math.sin(th0 + side_ * (dth0 + (dth1 - dth0) * t / 6))) for t in range(7)]
            tu, tw_ = -math.sin(th0), math.cos(th0)
            cu0, cw0 = -CUT_C + R_OUT * math.cos(th0), TW_ - CUT_C + R_OUT * math.sin(th0)
            line = [(cu0 + tu * side_ * o1 + math.cos(th0) * 2.0, cw0 + tw_ * side_ * o1 + math.sin(th0) * 2.0),
                    (cu0 + tu * side_ * o0 + math.cos(th0) * 2.0, cw0 + tw_ * side_ * o0 + math.sin(th0) * 2.0)]
            poly = arcp + line
            area = sum(poly[i][0] * poly[(i + 1) % len(poly)][1] - poly[(i + 1) % len(poly)][0] * poly[i][1] for i in range(len(poly)))
            prism(RG, m_, poly if area > 0 else poly[::-1], -3.0, yt)
    dash_acc = 0.0
    for i in range(1, len(r)):                                                 # colliders + dashed centre line
        a, c = r[i - 1], r[i]
        L_ = math.dist((a[0], a[2]), (c[0], c[2]))
        if L_ < 0.5:
            continue
        yaw = -math.atan2(c[2] - a[2], c[0] - a[0])
        roll = math.atan2(c[1] - a[1], L_)
        mid = ((a[0] + c[0]) / 2, (a[1] + c[1]) / 2 - 1.5, (a[2] + c[2]) / 2)
        collide(mid, (math.hypot(L_, c[1] - a[1]) + 0.6, 3.0, RW_ + 10.8), yaw, roll)
        n_ = max(1, int(round(L_)))
        k0 = None
        for k in range(n_ + 1):
            on_ = k < n_ and ((dash_acc + (k + 0.5) * L_ / n_) % 13.0) < 6.0
            if on_ and k0 is None:
                k0 = k
            elif not on_ and k0 is not None:
                t0, t1 = k0 / n_, k / n_
                pa = [a[j] + (c[j] - a[j]) * t0 for j in range(3)]
                pb = [a[j] + (c[j] - a[j]) * t1 for j in range(3)]
                obox(RG + "_Marcaj", line_w, ((pa[0] + pb[0]) / 2, (pa[1] + pb[1]) / 2 + 0.03, (pa[2] + pb[2]) / 2), (math.dist(pa, pb) + 0.02, 0.06, 0.6), yaw=yaw, roll=roll, coll=False)
                k0 = None
        dash_acc += L_
    acc = 0.0                                                                  # coastal lamps: white pole, peach lantern
    side = 1
    for i in range(1, len(r)):
        acc += math.dist((r[i - 1][0], r[i - 1][2]), (r[i][0], r[i][2]))
        if acc > 42:
            acc = 0.0
            p, q = r[i], r[i - 1]
            du, dw = p[0] - q[0], p[2] - q[2]
            n = math.hypot(du, dw) or 1
            nu, nw = -dw / n * side, du / n * side
            u, w = p[0] + nu * (RW_ / 2 + 3.6), p[2] + nw * (RW_ / 2 + 3.6)
            y = p[1] + 0.35
            if any(lot_dist(u, w, l) < 1 for l in LOTS):
                continue
            cyl(RG + "_Felinare", stucco, u, w, y, y + 1.2, 0.7, 0.55, segs=10, coll=True)
            cyl(RG + "_Felinare", stucco, u, w, y + 1.2, y + 10, 0.28, segs=8)
            tube(RG + "_Felinare", stucco, [(u, y + 10, w), (u - nu * 1.0, y + 11, w - nw * 1.0), (u - nu * 2.2, y + 10.8, w - nw * 2.2)], 0.2, 6)
            cyl(RG + "_Felinare", lamp_g, u - nu * 2.2, w - nw * 2.2, y + 9.4, y + 10.6, 0.7, 0.5, segs=8)
            cyl(RG + "_Felinare", deep, u - nu * 2.2, w - nw * 2.2, y + 10.6, y + 11.1, 0.95, 0.2, segs=8)
            LIGHTS.append((u - nu * 2.2, y + 9.2, w - nw * 2.2, 255, 196, 140, 30, "lamp"))
            side = -side
# street name sign at the start of the villa street
u, y, w = -192, STREET[0][1] + 0.35, ZS + 14
cyl(RG + "_Firma", stucco, u, w, y, y + 7, 0.3, segs=8, coll=True)
obox(RG + "_Firma", deep, (u, y + 7.6, w), (0.3, 2.0, 9.0), coll=False)
text("STRADA VILELOR", (u - 0.2, y + 7.6, w), 0.8, neon_w, RG + "_Firma", yaw=math.pi / 2, depth=0.1)
text("STRADA VILELOR", (u + 0.2, y + 7.6, w), 0.8, neon_w, RG + "_Firma", yaw=-math.pi / 2, depth=0.1)

# guard rails on the hill road: outer side of every bend, steel W-beam on posts with coral reflectors
GR = "Drum_Parapet"
r = ROADS[0]
OFF = RW_ / 2 + 5.4 + 0.7


def heading(i):
    a, c = r[max(i - 1, 0)], r[min(i + 1, len(r) - 1)]
    return math.atan2(c[2] - a[2], c[0] - a[0])


cum = [0.0]
for i in range(1, len(r)):
    cum.append(cum[-1] + math.dist((r[i - 1][0], r[i - 1][2]), (r[i][0], r[i][2])))
turn = []
for i in range(len(r)):
    j0 = max(0, i - 3)
    j1 = min(len(r) - 1, i + 3)
    d = (heading(j1) - heading(j0) + math.pi) % math.tau - math.pi
    turn.append(d / max(cum[j1] - cum[j0], 1))
on = []
for i in range(len(r)):
    x, z = r[i][0], r[i][2]
    ok = abs(turn[i]) > 0.006 and not in_town(x, z, 24) and cum[i] > 30 and cum[-1] - cum[i] > 22
    on.append(ok)
for _ in range(2):                                                    # grow each run a little so it starts before the bend
    on = [on[i] or (i > 0 and on[i - 1]) or (i + 1 < len(on) and on[i + 1]) for i in range(len(on))]
post = 0.0
for i in range(1, len(r)):
    if not (on[i] and on[i - 1]):
        continue
    sgn = -1 if (turn[i] + turn[i - 1]) > 0 else 1                     # outer side of the bend
    pts = []
    for p, k in ((r[i - 1], i - 1), (r[i], i)):
        h = heading(k)
        nu, nw = -math.sin(h), math.cos(h)
        pts.append((p[0] + nu * OFF * sgn, p[1] + 0.35, p[2] + nw * OFF * sgn))
    a, c = pts
    L = math.dist((a[0], a[2]), (c[0], c[2]))
    yaw = -math.atan2(c[2] - a[2], c[0] - a[0])
    roll = math.atan2(c[1] - a[1], L)
    mid = ((a[0] + c[0]) / 2, (a[1] + c[1]) / 2, (a[2] + c[2]) / 2)
    obox(GR, chrome, (mid[0], mid[1] + 2.3, mid[2]), (math.hypot(L, c[1] - a[1]) + 0.35, 1.0, 0.35), yaw=yaw, roll=roll, coll=False)
    obox(GR, metal, (mid[0], mid[1] + 2.3, mid[2]), (math.hypot(L, c[1] - a[1]) + 0.35, 0.3, 0.5), yaw=yaw, roll=roll, coll=False)
    collide((mid[0], mid[1] + 1.6, mid[2]), (math.hypot(L, c[1] - a[1]) + 0.4, 3.6, 0.8), yaw, roll)
    post += L
    if post > 5.5 or not on[i - 2 if i > 1 else 0]:
        post = 0.0
        box(GR, metal, a[0] - 0.3, a[0] + 0.3, a[1] - 0.6, a[1] + 2.9, a[2] - 0.3, a[2] + 0.3, coll=False)
        obox(GR, coral, (a[0], a[1] + 2.3, a[2]), (0.5, 0.5, 0.62), yaw=yaw, coll=False)

# ================================================================ vegetation on the hill
VG = "Vegetatie_Deal"
placed = []
for _ in range(900):
    x, z = rng.uniform(-NAT["AX"], NAT["AX"]), rng.uniform(NAT["Z0"] - NAT["AZ"], -20)
    s = inland(x, z)
    if s < 0.04 or hill_height(x, z) < 2 or in_town(x, z, 10) or near_road(x, z, 18):
        continue
    if any(lot_dist(x, z, l) < 8 for l in LOTS):
        continue
    if any((x - a) ** 2 + (z - b_) ** 2 < 14 ** 2 for a, b_ in placed):
        continue
    placed.append((x, z))
    y = ground(x, z)
    if s < 0.15 or rng.random() < 0.25:
        palm(x, z, y, group=VG)
    elif rng.random() < 0.75:
        round_tree(x, z, y, group=VG, s=rng.uniform(0.9, 1.3))
    else:
        blob(VG, bushm, x, y + 1.0, z, 3.0, 2.0, 2.6, 1)
    if len(placed) > 170:
        break
VILLA_DATA = [(l[0],) + tuple(LOOT[l[0]]) + ("mare" if l[1] == "top" else "mediu",) for l in LOTS]   # rob zone = the safe

# ================================================================ THE TOWN (3 x 3 blocks below the hill) - streets, sidewalks, park, gateways
TW = 185.0                               # town centre w (hill frame); the game builds its landmarks + buildings
RU_ = [-189, -63, 63, 189]
RW_T = [-4, 122, 248, 374]
BOUL_W = 122
BLK = [(bu, bw) for bw in (59, 185, 311) for bu in (-126, 0, 126)]
LANDM = {(-126, 59): (64, 54, 80, "Hotel Grand Sunset"), (126, 59): (50, 44, 55, "Hotel Coral"),
         (-126, 185): (50, 40, 18, "Bar Velvet"), (126, 185): (44, 36, 16, "Armurerie Vest"),
         (-126, 311): (46, 38, 20, "Bijuterii Vest"), (0, 311): (44, 36, 16, "Boutique Flamingo"),
         (126, 311): (14, 10, 10, "Bancomat Plaja")}
PARK_B = (0, 185)


def lm_foot(key, pad=2.5):
    bu, bw = key
    W, D, H, _ = LANDM[key]
    sx = -1 if bu < 0 else (1 if bu > 0 else 0)
    sz = -1 if bw < TW - 1 else (1 if bw > TW + 1 else 0)
    if sx and sz:
        bu, bw = bu - sx * 12, bw - sz * 12
    return (bu - W / 2 - pad, bu + W / 2 + pad, bw - D / 2 - pad, bw + D / 2 + pad)


FOOT_T = [lm_foot(k) for k in LANDM]
GEN_FOOT = [(-50, 50, 9, 109)]           # block 1,3: generic game buildings fill most of it


def on_bldg(u, w, r=0.0):
    return any(a - r < u < b + r and c - r < w < d + r for a, b, c, d in FOOT_T + GEN_FOOT)


TG = "Oras"
town_poly = rrect(0, TW, 202, 202, R_OUT, 12)
prism(TG + "_Strada", asph, town_poly, -1.0, 0.2)
poly_colliders(town_poly, -1.0, 0.2, 8)
inner = rrect(0, TW, 176, 176, 47, 10)
# sidewalks: warm sand pavers with stone kerbs; the park block is lawn
for (bu, bw) in BLK:
    poly = clip(inner, bu - 50, bu + 50, bw - 50, bw + 50)
    if len(poly) < 3:
        continue
    m_ = lawn if (bu, bw) == PARK_B else paver_p
    prism(TG + "_Trotuar", curb, poly, 0.2, 0.85)
    top = clip(rrect(bu, bw, 49, 49, 2, 2), *(lambda p: (min(q[0] for q in p) + 0.8, max(q[0] for q in p) - 0.8, min(q[1] for q in p) + 0.8, max(q[1] for q in p) - 0.8))(poly)) if False else poly
    prism(TG + "_Trotuar", m_, [(u + (bu - u) * 0.016, w + (bw - w) * 0.016) for u, w in poly], 0.85, 1.0)
    poly_colliders(poly, 0.2, 1.0, 6)
# lane markings - the same system as Palm Civic, in town-local coordinates (w measured from the town centre TW)
GM = "Oras_Marcaje"
HXT = 202.0
FIL = 60.0
CUT = HXT - R_OUT                         # centre of the rounded corners (both axes, the town is square)
RL = [-189.0, -63.0, 63.0, 189.0]         # road axes, both directions (local)
BOUL_L = BOUL_W - TW
JUNC = [(u, w) for u in RL for w in RL if not (abs(u) == RL[-1] and abs(w) == RL[-1])]
LANE = ROAD / 4


def tbox(g, m, u0, u1, y0, y1, w0, w1):
    box(g, m, u0, u1, y0, y1, w0 + TW, w1 + TW, coll=False)


def tprism(g, m, pts, y0, y1):
    prism(g, m, [(u, w + TW) for u, w in pts], y0, y1)


JUNC_ACCESS = (-129 - 60 * 0.7071, CUT - TW + TW - 60 * 0.7071 - TW + TW)   # where the hill road leaves the NW corner arc


def jd(u, w):
    d = min(math.hypot(u - ju, w - jw) for ju, jw in JUNC)
    return min(d, math.hypot(u - JUNC_ACCESS[0], w - (-CUT - 60 * 0.7071)) + 6)


def line_path(pts, mats, offs, width, mode):
    on = []
    acc = 0.0
    for i in range(len(pts) - 1):
        a, b_ = pts[i], pts[i + 1]
        L = math.dist(a, b_)
        d = jd((a[0] + b_[0]) / 2, (a[1] + b_[1]) / 2)
        if d < 24:
            s = False
        elif d < 38 or mode == "solid":
            s = True
        else:
            s = (acc % 13.0) < 6.0
        on.append(s)
        acc += L
    i, n = 0, len(on)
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
            obox(GM, m, ((a[0] + b_[0]) / 2 + nu * off, 0.23, (a[1] + b_[1]) / 2 + nw * off + TW), (L + 0.05, 0.06, width), yaw=yaw, coll=False)
        i = j + 1


def straight(a, b_):
    n = max(1, int(math.dist(a, b_)))
    return [(a[0] + (b_[0] - a[0]) * k / n, a[1] + (b_[1] - a[1]) * k / n) for k in range(n + 1)]


def arc(cu, cw, r, a0, a1):
    n = max(2, int(abs(a1 - a0) * r))
    return [(cu + r * math.cos(a0 + (a1 - a0) * k / n), cw + r * math.sin(a0 + (a1 - a0) * k / n)) for k in range(n + 1)]


ring = []
ring += straight((-CUT, RL[0]), (CUT, RL[0]))
ring += arc(CUT, -CUT, FIL, -math.pi / 2, 0.0)[1:]
ring += straight((RL[-1], -CUT), (RL[-1], CUT))[1:]
ring += arc(CUT, CUT, FIL, 0.0, math.pi / 2)[1:]
ring += straight((CUT, RL[-1]), (-CUT, RL[-1]))[1:]
ring += arc(-CUT, CUT, FIL, math.pi / 2, math.pi)[1:]
ring += straight((RL[0], CUT), (RL[0], -CUT))[1:]
ring += arc(-CUT, -CUT, FIL, math.pi, 1.5 * math.pi)[1:]
line_path(ring, [line_w], [0.0], 0.6, "centre")
for w in RL[1:-1]:
    if abs(w - BOUL_L) < 1:
        line_path(straight((-HXT + 1, w), (HXT - 1, w)), [line_y, line_y], [-0.7, 0.7], 0.45, "solid")
    else:
        line_path(straight((-HXT + 1, w), (HXT - 1, w)), [line_w], [0.0], 0.6, "centre")
for u in RL[1:-1]:
    line_path(straight((u, RL[0]), (u, RL[-1])), [line_w], [0.0], 0.6, "centre")


def arm_ok(u, w, ou, ow):
    pu, pw = u + ou * 40, w + ow * 40
    return abs(pu) < HXT - 2 and abs(pw) < HXT - 2


def arrow(cu, cw, du, dw):
    ru, rw = -dw, du
    P = lambda x, y: (cu + du * x + ru * y, cw + dw * x + rw * y)
    tprism(GM, line_w, [P(-3.6, -0.35), P(0.8, -0.35), P(0.8, 0.35), P(-3.6, 0.35)], 0.2, 0.26)
    tprism(GM, line_w, [P(0.8, -1.25), P(3.6, 0.0), P(0.8, 1.25)], 0.2, 0.26)


for ju, jw in JUNC:
    for ou, ow in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        cu, cw = ju + ou * 19, jw + ow * 19
        if abs(cu) <= HXT - 6 and abs(cw) <= HXT - 6:
            for k in range(-5, 6):
                if ou:
                    tbox(GM, line_w, cu - 2.5, cu + 2.5, 0.2, 0.26, jw + k * 2.2 - 0.7, jw + k * 2.2 + 0.7)
                else:
                    tbox(GM, line_w, ju + k * 2.2 - 0.7, ju + k * 2.2 + 0.7, 0.2, 0.26, cw - 2.5, cw + 2.5)
        if not arm_ok(ju, jw, ou, ow):
            continue
        du, dw = -ou, -ow
        ru, rw = -dw, du
        su, sw = ju + ou * 23.6 + ru * LANE, jw + ow * 23.6 + rw * LANE
        if ou:
            tbox(GM, line_w, su - 0.45, su + 0.45, 0.2, 0.26, sw - LANE + 0.6, sw + LANE - 0.6)
        else:
            tbox(GM, line_w, su - LANE + 0.6, su + LANE - 0.6, 0.2, 0.26, sw - 0.45, sw + 0.45)
        arrow(ju + ou * 33 + ru * LANE, jw + ow * 33 + rw * LANE, du, dw)


def coast_lamp(u, w, y, nu, nw, group):
    cyl(group, stucco, u, w, y, y + 1.2, 0.7, 0.55, segs=10, coll=True)
    cyl(group, stucco, u, w, y + 1.2, y + 10, 0.28, segs=8)
    tube(group, stucco, [(u, y + 10, w), (u + nu * 1.0, y + 11, w + nw * 1.0), (u + nu * 2.2, y + 10.8, w + nw * 2.2)], 0.2, 6)
    cyl(group, lamp_g, u + nu * 2.2, w + nw * 2.2, y + 9.4, y + 10.6, 0.7, 0.5, segs=8)
    cyl(group, deep, u + nu * 2.2, w + nw * 2.2, y + 10.6, y + 11.1, 0.95, 0.2, segs=8)
    LIGHTS.append((u + nu * 2.2, y + 9.2, w + nw * 2.2, 255, 196, 140, 30, "lamp"))


def pit_palm(u, w):
    box(TG + "_Gropi", soil, u - 2.2, u + 2.2, 0.95, 1.1, w - 2.2, w + 2.2, coll=False)
    for (a0, a1, b0, b1) in ((-2.5, 2.5, -2.5, -2.2), (-2.5, 2.5, 2.2, 2.5), (-2.5, -2.2, -2.2, 2.2), (2.2, 2.5, -2.2, 2.2)):
        box(TG + "_Gropi", sandst, u + a0, u + a1, 0.95, 1.3, w + b0, w + b1, coll=False)
    palm(u, w, 1.0, group=TG + "_Palmieri")


def bench(u, w, yaw_u, group):
    """Slatted timber bench with white stucco ends; yaw_u: True = runs along u."""
    if yaw_u:
        box(group, stucco, u - 2.6, u - 2.0, 1.0, 2.6, w - 0.9, w + 0.9)
        box(group, stucco, u + 2.0, u + 2.6, 1.0, 2.6, w - 0.9, w + 0.9)
        box(group, timber, u - 2.4, u + 2.4, 2.0, 2.3, w - 0.9, w + 0.9, coll=False)
    else:
        box(group, stucco, u - 0.9, u + 0.9, 1.0, 2.6, w - 2.6, w - 2.0)
        box(group, stucco, u - 0.9, u + 0.9, 1.0, 2.6, w + 2.0, w + 2.6)
        box(group, timber, u - 0.9, u + 0.9, 2.0, 2.3, w - 2.4, w + 2.4, coll=False)


for (bu, bw) in BLK:
    poly = clip(inner, bu - 50, bu + 50, bw - 50, bw + 50)
    for side in range(4):
        for k in (-26, 0, 26):
            pu, pw = [(bu + k, bw - 46.8), (bu + k, bw + 46.8), (bu - 46.8, bw + k), (bu + 46.8, bw + k)][side]
            if not inside_rounded(pu, pw - TW, 176, 176, 47, -4):
                continue
            if on_bldg(pu, pw, 3) or ((bu, bw) == PARK_B):
                continue
            pit_palm(pu, pw)
    for su in (-1, 1):
        for sw in (-1, 1):
            pu, pw = bu + su * 47, bw + sw * 47
            if not inside_rounded(pu, pw - TW, 176, 176, 47, -1.5) or on_bldg(pu, pw, 1):
                continue
            coast_lamp(pu, pw, 1.0, -su * 0.7, -sw * 0.7, TG + "_Felinare")
for bu in (-126, 126):                   # benches + bins facing the boulevard
    for bw, s in ((59, 1), (185, -1)):
        ew = bw + s * 46.5
        for k in (-13, 13):
            if not on_bldg(bu + k, ew, 3):
                bench(bu + k, ew, True, TG + "_Mobilier")

# ---- grass verge around the town (north, west, east sides): stone kerb, lawn, palms, oleander bushes
VE = "Margine"
OUT_R, VW = 202.0, 26.0
o_ring = rrect(0, TW, OUT_R + VW, OUT_R + VW, R_OUT + VW, 24)
i_ring = rrect(0, TW, OUT_R, OUT_R, R_OUT, 24)


def dense(poly, step=6.0):
    out = []
    for i in range(len(poly)):
        a, b_ = poly[i], poly[(i + 1) % len(poly)]
        n = max(1, int(math.dist(a, b_) / step))
        for k in range(n):
            t = k / n
            out.append((a[0] + (b_[0] - a[0]) * t, a[1] + (b_[1] - a[1]) * t))
    return out


oi, ii = dense(o_ring), dense(i_ring)


def nearest(p, pts):
    return min(pts, key=lambda q: (q[0] - p[0]) ** 2 + (q[1] - p[1]) ** 2)


def verge_gap(u, w):
    if w > TW + CUT:                     # the south side (corners included) is the seafront promenade
        return True
    if abs(w - BOUL_W) < 17 and abs(u) > 190:   # boulevard link roads
        return True
    return False


for i in range(len(ii)):
    a, b_ = ii[i], ii[(i + 1) % len(ii)]
    oa, ob = nearest(a, oi), nearest(b_, oi)
    mu, mw = (a[0] + b_[0]) / 2, (a[1] + b_[1]) / 2
    if verge_gap(mu, mw) or near_road(mu, mw, 16):
        continue
    prism(VE, lawn, [a, b_, ob, oa], -3.0, 0.9)
    L = math.dist(a, b_)
    if L > 0.1:
        yaw = -math.atan2(b_[1] - a[1], b_[0] - a[0])
        nu, nw = (oa[0] - a[0]), (oa[1] - a[1])
        n = math.hypot(nu, nw) or 1
        nu, nw = nu / n, nw / n
        obox(VE, curb, (mu + nu * 0.6, 0.55, mw + nw * 0.6), (L + 0.1, 1.1, 1.2), yaw=yaw)
        collide((mu + nu * VW / 2, -1.0, mw + nw * VW / 2), (L + 0.4, 3.8, VW - 1), yaw)
for k, p in enumerate(dense(rrect(0, TW, OUT_R + 13, OUT_R + 13, R_OUT + 13, 24), 15)):
    if verge_gap(*p) or near_road(p[0], p[1], 18):
        continue
    if k % 3 == 0:
        palm(p[0], p[1], 0.9, group=VE + "_Palmieri")
    elif k % 3 == 1:
        for j in range(3):
            blob(VE + "_Leandri", hedge, p[0] + (j - 1) * 2.2, 2.0, p[1], 2.2, 1.6, 2.0, 1)
            blob(VE + "_Leandri", flower_p if j % 2 else blush, p[0] + (j - 1) * 2.2, 3.3, p[1] + 0.4, 1.0, 0.6, 1.0, 1)

# ---- PARCUL FLAMINGO (block 1,4): curved paths, a pink flamingo fountain, bandstand, palms
PK = "Parc_Flamingo"
pc_u, pc_w = PARK_B
for (a, b_) in (((-46, 0), (46, 0)), ((0, -46), (0, 46))):
    box(PK + "_Alei", paver_p, pc_u + min(a[0], b_[0]) - (0 if a[0] != b_[0] else 3.5), pc_u + max(a[0], b_[0]) + (0 if a[0] != b_[0] else 3.5), 1.0, 1.12,
        pc_w + min(a[1], b_[1]) - (0 if a[1] != b_[1] else 3.5), pc_w + max(a[1], b_[1]) + (0 if a[1] != b_[1] else 3.5), coll=False)
cyl(PK + "_Alei", paver_p, pc_u, pc_w, 1.0, 1.14, 17, segs=40)
cyl(PK, sandst, pc_u, pc_w, 1.0, 2.6, 11, segs=40, coll=True)
cyl(PK, water, pc_u, pc_w, 2.3, 2.45, 10.2, segs=40)
cyl(PK, sandst, pc_u, pc_w, 2.4, 4.2, 2.2, segs=16, coll=True)
pink = mat("RozFlamingo", (250, 120, 160), rough=0.5)
for k, a in enumerate((0.3, 2.4, 4.5)):                 # three flamingos around the column
    fu, fw = pc_u + math.cos(a) * 4.5, pc_w + math.sin(a) * 4.5
    for s in (-0.25, 0.25):
        tube(PK + "_Flamingo", pink, [(fu + s, 2.5, fw), (fu + s * 0.6, 5.4, fw)], 0.13, 6)
    blob(PK + "_Flamingo", pink, fu, 6.4, fw, 1.6, 1.1, 1.0, 1)
    nu, nw = math.cos(a + 1.2), math.sin(a + 1.2)
    tube(PK + "_Flamingo", pink, [(fu + nu * 1.2, 6.8, fw + nw * 1.2), (fu + nu * 1.6, 8.6, fw + nw * 1.6), (fu + nu * 1.2, 9.8, fw + nw * 1.2)], [0.35, 0.28, 0.3], 6)
    blob(PK + "_Flamingo", pink, fu + nu * 1.4, 10.0, fw + nw * 1.4, 0.55, 0.5, 0.5, 1)
    tube(PK + "_Flamingo", ramp_k, [(fu + nu * 1.8, 10.0, fw + nw * 1.8), (fu + nu * 2.4, 9.5, fw + nw * 2.4)], 0.18, 5)
LIGHTS.append((pc_u, 4, pc_w, 255, 150, 190, 26, "lamp"))
gz_u, gz_w = pc_u + 30, pc_w - 30                         # bandstand (white gazebo, coral dome)
cyl(PK + "_Foisor", stucco, gz_u, gz_w, 1.0, 2.2, 8, segs=8, coll=True)
for k in range(8):
    a = k * math.tau / 8
    cyl(PK + "_Foisor", stucco, gz_u + math.cos(a) * 7, gz_w + math.sin(a) * 7, 2.2, 10, 0.4, segs=8, coll=True)
cyl(PK + "_Foisor", stucco, gz_u, gz_w, 10, 11, 8.4, segs=8)
cyl(PK + "_Foisor", coral, gz_u, gz_w, 11, 15, 8.4, 0.6, segs=8)
blob(PK + "_Foisor", gold if "gold" in dir() else lemon, gz_u, 15.5, gz_w, 0.7, 0.7, 0.7, 1)
LIGHTS.append((gz_u, 9, gz_w, 255, 214, 170, 20, "lamp"))
for (du, dw) in ((-30, -30), (-30, 30), (30, 30)):          # palm clusters + flower beds in the other quadrants
    for k in range(3):
        a = k * 2.1
        palm(pc_u + du + math.cos(a) * 6, pc_w + dw + math.sin(a) * 6, 1.0, group=PK + "_Palmieri")
    cyl(PK, soil, pc_u + du, pc_w + dw, 1.0, 1.5, 4.5, segs=16)
    for k in range(6):
        a = k * math.tau / 6
        blob(PK, flower_p if k % 2 else flower_y, pc_u + du + math.cos(a) * 3, 2.0, pc_w + dw + math.sin(a) * 3, 1.0, 0.7, 1.0, 1)
for (u, w) in ((pc_u - 20, pc_w - 4.5), (pc_u + 20, pc_w + 4.5)):
    bench(u, w, True, PK)
for (u, w) in ((pc_u - 4.5, pc_w + 22), (pc_u + 4.5, pc_w - 22)):
    bench(u, w, False, PK)
obox(PK + "_Firma", deep, (pc_u, 4.2, pc_w - 47.5), (14, 2.6, 0.4), coll=False)
text("PARCUL FLAMINGO", (pc_u, 4.2, pc_w - 47.75), 1.1, neon_w, PK + "_Firma")
for s in (-6.5, 6.5):
    cyl(PK + "_Firma", stucco, pc_u + s, pc_w - 47.5, 1.0, 5.5, 0.35, segs=8, coll=True)

# ---- SUNSET BEACH gateways: on the boulevard (west exit, east towards Palm Civic) and the beach road (south)
AR = "Arcada"


def gateway(cu, cw, along_u):
    """Two sandstone towers with tile caps, a coral beam and the neon name on both faces."""
    for s in (-1, 1):
        pu, pw = (cu, cw + s * 18) if along_u else (cu + s * 18, cw)
        box(AR, sandst, pu - 2.5, pu + 2.5, 0.0, 15, pw - 2.5, pw + 2.5)
        box(AR, stucco, pu - 2.9, pu + 2.9, 0.0, 1.5, pw - 2.9, pw + 2.9, coll=False)
        box(AR, tile_r, pu - 3.2, pu + 3.2, 15, 16, pw - 3.2, pw + 3.2, coll=False)
        cyl(AR, tile_r, pu, pw, 16, 19, 3.0, 0.3, segs=4)
        LIGHTS.append((pu, 13, pw, 255, 180, 130, 22, "lamp"))
    if along_u:
        box(AR, coral, cu - 1.4, cu + 1.4, 11.5, 14.5, cw - 18, cw + 18, coll=False)
        for s in (-1, 1):
            text("SUNSET BEACH", (cu + s * 1.45, 13, cw), 1.7, neon_w, AR, yaw=-s * math.pi / 2, depth=0.15)
    else:
        box(AR, coral, cu - 18, cu + 18, 11.5, 14.5, cw - 1.4, cw + 1.4, coll=False)
        for s in (-1, 1):
            text("SUNSET BEACH", (cu, 13, cw + s * 1.45), 1.7, neon_w, AR, yaw=0.0 if s < 0 else math.pi, depth=0.15)


gateway(-214, BOUL_W, True)
gateway(214, BOUL_W, True)
gateway(63, 424, False)

# ================================================================ THE BEACH: promenade, pier + cafe + ferris wheel, lifeguards, umbrellas
def coast_along_w(x):
    z = 0.0
    while inland(x, z) > 0.02 and z < 2000:
        z += 2
    return z


BEACH_TOP = 387.0
BP = "Plaja"
# ---- the seafront promenade: follows the town's south edge and both rounded corners, joins the grass verge on the sides,
# opens for the beach road, has stairs-free openings to the sand and a boardwalk out to the pier
PIER_U = -85.0                           # on the straight part of the promenade, square to it
SHORE = coast_along_w(PIER_U) - 6
P0, P1 = SHORE - 20, SHORE + 160
PROM_W0 = TW + CUT                        # where the corners start: the verge ends here and the promenade begins
p_in = dense(rrect(0, TW, OUT_R, OUT_R, R_OUT, 24), 4)
p_mid = dense(rrect(0, TW, OUT_R + 1.4, OUT_R + 1.4, R_OUT + 1.4, 24), 4)
p_out = dense(rrect(0, TW, OUT_R + 14, OUT_R + 14, R_OUT + 14, 24), 4)


def prom_gap(u, w):
    return abs(u - 63) < 16                       # the beach road to Podul de Sud


seg = 0
for i in range(len(p_in)):
    a, b_ = p_in[i], p_in[(i + 1) % len(p_in)]
    mu, mw = (a[0] + b_[0]) / 2, (a[1] + b_[1]) / 2
    if mw < PROM_W0 or prom_gap(mu, mw):
        continue
    ma, mb = nearest(a, p_mid), nearest(b_, p_mid)
    oa, ob = nearest(a, p_out), nearest(b_, p_out)
    prism(BP + "_Promenada", curb, [a, b_, mb, ma], -3.0, 0.9)              # kerb along the road
    prism(BP + "_Promenada", wood, [ma, mb, ob, oa], -3.0, 0.6)             # timber deck
    L = math.dist(a, b_)
    yaw = -math.atan2(b_[1] - a[1], b_[0] - a[0])
    nu, nw = oa[0] - a[0], oa[1] - a[1]
    n = math.hypot(nu, nw) or 1
    nu, nw = nu / n, nw / n
    collide((mu + nu * 7.7, -1.2, mw + nw * 7.7), (L + 0.4, 3.6, 13.6), yaw)
    seg += 1
    ou, ow = (oa[0] + ob[0]) / 2, (oa[1] + ob[1]) / 2
    opening = (seg % 18 in (0, 1)) or abs(ou - PIER_U) < 16
    if not opening:                                                           # low stucco balustrade with a coping
        obox(BP + "_Balustrada", stucco, (ou - nu * 0.5, 1.6, ow - nw * 0.5), (L + 0.08, 2.0, 0.8), yaw=yaw)
        obox(BP + "_Balustrada", tile_r, (ou - nu * 0.5, 2.75, ow - nw * 0.5), (L + 0.1, 0.3, 1.1), yaw=yaw, coll=False)
    if seg % 9 == 4 and abs(ou - PIER_U) > 20:                                                          # lamp + palm planter on the deck
        coast_lamp(ou - nu * 2.0, ow - nw * 2.0, 0.6, -nu * 0.7, -nw * 0.7, BP + "_Felinare")
    if seg % 9 == 7 and abs(ou - PIER_U) > 22:
        cu, cw = mu + nu * 7.5, mw + nw * 7.5
        cyl(BP + "_Jardiniere", sandst, cu, cw, 0.6, 2.0, 2.4, segs=12, coll=True)
        palm(cu, cw, 2.0, group=BP + "_Palmieri")
    if seg % 9 == 2 and abs(ou - PIER_U) > 22:
        cu, cw = mu + nu * 9.5, mw + nw * 9.5
        if abs(nw) > 0.9:
            bench(cu, cw, True, BP + "_Mobilier")
# the boardwalk from the promenade to the pier
pw0 = TW + OUT_R + 14                    # outer edge of the promenade deck (straight part)
# lifeguard towers (game positions), stylised: stilts, red hut, white roof, ramp
for lu in (-215, -20, 112, 190):
    lw_ = BEACH_TOP + 70
    y0 = ground(lu, lw_) if lw_ < coast_along_w(lu) else 0.0
    for su in (-2.2, 2.2):
        for sw in (-2.2, 2.2):
            cyl(BP + "_Salvamar", stucco, lu + su, lw_ + sw, y0 - 1, y0 + 8, 0.35, segs=6, coll=True)
    box(BP + "_Salvamar", stucco, lu - 3.4, lu + 3.4, y0 + 8, y0 + 8.6, lw_ - 3.4, lw_ + 3.4)
    box(BP + "_Salvamar", coral, lu - 3, lu + 3, y0 + 8.6, y0 + 12.4, lw_ - 3, lw_ + 3)
    box(BP + "_Salvamar", win_g, lu - 2.4, lu + 2.4, y0 + 10, y0 + 11.8, lw_ + 3, lw_ + 3.1, coll=False)
    box(BP + "_Salvamar", stucco, lu - 3.8, lu + 3.8, y0 + 12.4, y0 + 13.0, lw_ - 3.8, lw_ + 3.8, coll=False)
    cyl(BP + "_Salvamar", stucco, lu + 3, lw_ - 3, y0 + 13, y0 + 17, 0.12, segs=5)
    box(BP + "_Salvamar", coral, lu + 3.1, lu + 5.4, y0 + 15.6, y0 + 16.9, lw_ - 3.05, lw_ - 2.95, coll=False)
    for k in range(8):                                                # wooden stairs up to the hut
        box(BP + "_Salvamar", wood, lu - 1.5, lu + 1.5, y0 - 0.5, y0 + k + 1, lw_ - 3.4 - (8 - k) * 1.3, lw_ - 3.4 - (7 - k) * 1.3)
    for s_ in (-1.6, 1.6):
        tube(BP + "_Salvamar", stucco, [(lu + s_, y0 + 3, lw_ - 3.4 - 10.4), (lu + s_, y0 + 11, lw_ - 3.4)], 0.15, 5)
# umbrellas, loungers, towels (seeded like the game, but our own spacing)
for xx in range(-180, 181, 30):
    bx = xx + rng.uniform(-6, 6)
    cz = coast_along_w(bx)
    if abs(bx - 63) < 22 or abs(bx - PIER_U) < 40 or -192 < bx < -118 or min(abs(bx - q) for q in (-215, -20, 112, 190)) < 10:
        continue
    for row in range(2):
        bw_ = BEACH_TOP + 30 + row * 34 + rng.uniform(-4, 4)
        if bw_ > cz - 14:
            continue
        y0 = ground(bx, bw_)
        cyl(BP + "_Umbrele", stucco, bx, bw_, y0 - 1, y0 + 8.5, 0.2, segs=6)
        col = [coral, turq, lemon, blush][int((bx + row * 7) / 30) % 4]
        cyl(BP + "_Umbrele", col, bx, bw_, y0 + 7.6, y0 + 9.4, 6.2, 0.3, segs=12)
        for s in (-1, 1):
            box(BP + "_Sezlong", stucco, bx + s * 3.4 - 1.1, bx + s * 3.4 + 1.1, y0, y0 + 0.9, bw_ + 1, bw_ + 6.5)
            box(BP + "_Sezlong", col, bx + s * 3.4 - 1.0, bx + s * 3.4 + 1.0, y0 + 0.9, y0 + 1.2, bw_ + 1.2, bw_ + 6.3, coll=False)
# beach huts (cabine) along the west beach, pastel stripes
for k in range(5):
    hu_ = -182 + k * 14
    hw_ = BEACH_TOP + 36
    box(BP + "_Cabine", WALLS[k % len(WALLS)], hu_ - 5, hu_ + 5, 0, 8, hw_ - 4, hw_ + 4)
    box(BP + "_Cabine", stucco, hu_ - 1.8, hu_ + 1.8, 0.2, 6.5, hw_ + 4, hw_ + 4.15, coll=False)
    wedge(BP + "_Cabine", tile_r, (hu_ - 2.75, 8, hw_), 5.5, 9.6, 2.2, yaw=0.0, coll=False)
    wedge(BP + "_Cabine", tile_r, (hu_ + 2.75, 8, hw_), 5.5, 9.6, 2.2, yaw=math.pi, coll=False)
# volleyball court
vu, vw = 140, BEACH_TOP + 40
for s in (-1, 1):
    cyl(BP + "_Volei", stucco, vu + s * 9, vw, -0.5, 8, 0.25, segs=6, coll=True)
box(BP + "_Volei", stucco, vu - 9, vu + 9, 6.4, 7.6, vw - 0.05, vw + 0.05, coll=False)
for (a0, a1, b0, b1) in ((-9, 9, -18, -17.7), (-9, 9, 17.7, 18), (-9, -8.7, -18, 18), (8.7, 9, -18, 18)):
    box(BP + "_Volei", line_w, vu + a0, vu + a1, ground(vu, vw) - 0.05, ground(vu, vw) + 0.05, vw + b0, vw + b1, coll=False)

# ---- the pier: starts at the promenade, narrow part with Cafeneaua Ocean Breeze, then a wide platform for the ferris wheel
PD = "Ponton"
P0 = pw0 - 0.6
PLAT0, P1 = SHORE + 100, SHORE + 178
PH = 34.0
PY = -0.13                                                            # deck top (PY + 0.75) flush with the promenade
box(PD, wood, PIER_U - 15, PIER_U + 15, PY - 0.75, PY + 0.75, P0, PLAT0 + 1)
box(PD, wood, PIER_U - PH, PIER_U + PH, PY - 0.75, PY + 0.75, PLAT0, P1)


def rail(u0, w0, u1, w1):
    L = math.dist((u0, w0), (u1, w1))
    yaw = -math.atan2(w1 - w0, u1 - u0)
    obox(PD + "_Balustrada", stucco, ((u0 + u1) / 2, PY + 3.4, (w0 + w1) / 2), (L + 0.4, 0.4, 0.6), yaw=yaw)
    collide(((u0 + u1) / 2, PY + 3.0, (w0 + w1) / 2), (L + 0.4, 4.6, 0.8), yaw)
    n = max(1, int(L / 4))
    for k in range(n + 1):
        t = k / n
        cyl(PD + "_Balustrada", stucco, u0 + (u1 - u0) * t, w0 + (w1 - w0) * t, PY + 0.75, PY + 3.2, 0.18, segs=5)


E = PH - 0.4
for s in (-1, 1):
    rail(PIER_U + s * 14.6, pw0 + 4, PIER_U + s * 14.6, PLAT0)
    cyl(PD, stucco, PIER_U + s * 14.6, pw0 + 1.8, PY + 0.75, PY + 11, 1.1, segs=10, coll=True)          # entrance pillars
    cyl(PD, tile_r, PIER_U + s * 14.6, pw0 + 1.8, PY + 11, PY + 11.8, 1.5, segs=10)
    cyl(PD, lamp_g, PIER_U + s * 14.6, pw0 + 1.8, PY + 11.8, PY + 13.2, 0.8, 0.6, segs=8)
    LIGHTS.append((PIER_U + s * 14.6, PY + 12.5, pw0 + 1.8, 255, 196, 140, 24, "lamp"))
    rail(PIER_U + s * 14.6, PLAT0, PIER_U + s * E, PLAT0)
    rail(PIER_U + s * E, PLAT0, PIER_U + s * E, P1 - 0.4)
rail(PIER_U - E, P1 - 0.4, PIER_U + E, P1 - 0.4)
for w in range(int(SHORE) - 10, int(P1), 18):                        # piles down to the sea bed
    for s in ((-13, 13) if w < PLAT0 else (-31, -11, 11, 31)):
        cyl(PD + "_Piloni", timber, PIER_U + s, w, -40, PY - 0.75, 0.9, segs=10, coll=True)
    hw = 14 if w < PLAT0 else 32
    box(PD + "_Piloni", timber, PIER_U - hw, PIER_U + hw, PY - 2.2, PY - 0.75, w - 0.6, w + 0.6, coll=False)
for w in range(int(P0) + 14, int(PLAT0) - 8, 30):
    for s in (-1, 1):
        coast_lamp(PIER_U + s * 13.6, w, PY + 0.75, -s * 0.7, 0, PD + "_Felinare")
obox(PD + "_Firma", deep, (PIER_U, PY + 10, pw0 + 1.8), (27, 2.8, 0.6), coll=False)                  # entrance arch
text("PONTONUL SUNSET", (PIER_U, PY + 10, pw0 + 1.45), 1.3, neon_w, PD + "_Firma")
text("PONTONUL SUNSET", (PIER_U, PY + 10, pw0 + 2.15), 1.3, neon_w, PD + "_Firma", yaw=math.pi)
# cafe at shore + 40
cu_, cw_ = PIER_U, SHORE + 40
CF = "Cafenea_OceanBreeze"
box(CF, lemon, cu_ - 11, cu_ + 11, PY + 0.75, PY + 9.5, cw_ - 8, cw_ + 8)
box(CF, win_w, cu_ - 9, cu_ + 9, PY + 2.5, PY + 7, cw_ - 8.1, cw_ - 7.9, coll=False)
box(CF, stucco, cu_ - 12, cu_ + 12, PY + 9.5, PY + 10.5, cw_ - 9, cw_ + 9)
for k in range(8):                                                      # striped awnings both sides
    m_ = coral if k % 2 == 0 else stucco
    a = cu_ - 11 + k * 2.75
    wedge(CF + "_Copertina", m_, (a + 1.375, PY + 7.6, cw_ - 10.5), 5, 2.75, 1.6, yaw=-math.pi / 2, coll=False)
    wedge(CF + "_Copertina", m_, (a + 1.375, PY + 7.6, cw_ + 10.5), 5, 2.75, 1.6, yaw=math.pi / 2, coll=False)
obox(CF + "_Firma", deep, (cu_, PY + 12.4, cw_ - 6), (18, 3.4, 0.6), coll=False)
text("OCEAN BREEZE", (cu_, PY + 12.4, cw_ - 6.4), 1.6, neon_w, CF + "_Firma")
for s in (-1, 1):                                                       # surfboards leaning by the door
    obox(CF + "_Surf", [turq, coral][s > 0], (cu_ + s * 13, PY + 4.6, cw_ - 8.6), (1.8, 7.4, 0.35), roll=s * 0.12, coll=False)
for k in range(3):                                                      # cafe tables on the deck
    tu, tw = cu_ - 8 + k * 8, cw_ - 14
    cyl(CF + "_Mese", stucco, tu, tw, PY + 0.75, PY + 3.2, 1.6, segs=12, coll=True)
    cyl(CF + "_Mese", turq, tu, tw, PY + 3.0, PY + 8.5, 0.12, segs=5)
    cyl(CF + "_Mese", [coral, lemon, turq][k], tu, tw, PY + 7.6, PY + 9.0, 4.2, 0.3, segs=10)
LIGHTS.append((cu_, PY + 6, cw_ - 12, 255, 200, 150, 26, "lamp"))

# ferris wheel on the platform: the wheel turns in the pier's direction (axle across the pier), A-frames on both sides
FW = "RoataMare"
fw_w = SHORE + 140
R = 28.0
D0 = PY + 0.75
hub_y = D0 + R + 6
for s in (-1, 1):
    for f in (-1, 1):
        tube(FW, stucco, [(PIER_U + s * 10, D0, fw_w + f * 17), (PIER_U + s * 4.4, hub_y, fw_w)], 0.8, 8)
    t = 7.25 / (hub_y - D0)
    bu, bw = 10 - 5.6 * t, 17 * (1 - t)
    tube(FW, stucco, [(PIER_U + s * bu, D0 + 7.25, fw_w - bw), (PIER_U + s * bu, D0 + 7.25, fw_w + bw)], 0.45, 6)
    box(FW, sandst, PIER_U + s * 10 - 2.2, PIER_U + s * 10 + 2.2, D0, D0 + 0.8, fw_w - 19.5, fw_w + 19.5)
tube(FW, metal, [(PIER_U - 4.8, hub_y, fw_w), (PIER_U + 4.8, hub_y, fw_w)], 0.7, 10)
tube(FW + "_Rotor", coral, [(PIER_U - 1.8, hub_y, fw_w), (PIER_U + 1.8, hub_y, fw_w)], 2.0, 16)
N = 48
for s in (-2.6, 2.6):
    for rr, th_ in ((R, 0.45), (R * 0.62, 0.3)):
        ring = [(PIER_U + s, hub_y + math.sin(a) * rr, fw_w + math.cos(a) * rr) for a in (k * math.tau / N for k in range(N + 1))]
        tube(FW + "_Rotor", stucco, ring, th_, 6)
for k in range(16):
    a = k * math.tau / 16
    ry, rw = hub_y + math.sin(a) * R, fw_w + math.cos(a) * R
    for s in (-2.6, 2.6):
        tube(FW + "_Rotor", stucco, [(PIER_U + s * 0.65, hub_y, fw_w), (PIER_U + s, ry, rw)], 0.2, 5)
    for j in range(3):
        b_ = a + j * math.tau / 48
        for s in (-3.2, 3.2):
            blob(FW + "_Becuri", [neon_p, neon_c, lamp_g][(k + j) % 3], PIER_U + s, hub_y + math.sin(b_) * R, fw_w + math.cos(b_) * R, 0.45, 0.45, 0.45, 1)
    if k % 2 == 0:                                                     # gondola hanging between the two rims
        gy = ry - 3.2
        tube(FW + "_Rotor", stucco, [(PIER_U - 2.6, ry, rw), (PIER_U + 2.6, ry, rw)], 0.2, 5)
        tube(FW + "_Rotor", stucco, [(PIER_U, ry, rw), (PIER_U, gy + 1.6, rw)], 0.15, 5)
        cab = WALLS[(k // 2) % len(WALLS)]
        box(FW + "_Cabine", cab, PIER_U - 1.9, PIER_U + 1.9, gy - 2, gy + 1.2, rw - 2.2, rw + 2.2, coll=False)
        box(FW + "_Cabine", win_g, PIER_U - 1.95, PIER_U + 1.95, gy - 0.6, gy + 0.8, rw - 1.6, rw + 1.6, coll=False)
        box(FW + "_Cabine", coral, PIER_U - 2.1, PIER_U + 2.1, gy + 1.2, gy + 1.7, rw - 2.5, rw + 2.5, coll=False)
LIGHTS.append((PIER_U + 8, hub_y, fw_w, 255, 120, 200, 60, "flood"))
# boarding deck under the lowest gondola, queue rails back towards the pier, ticket booth
box(FW + "_Imbarcare", sandst, PIER_U - 7, PIER_U + 7, D0, D0 + 0.6, fw_w - 5, fw_w + 5)
for s in (-1, 1):
    rail(PIER_U + s * 5, fw_w - 7, PIER_U + s * 5, fw_w - 26)
box(FW + "_Casa", blush, PIER_U + 15, PIER_U + 23, D0, D0 + 7, fw_w - 34, fw_w - 27)
box(FW + "_Casa", coral, PIER_U + 14.5, PIER_U + 23.5, D0 + 7, D0 + 7.8, fw_w - 34.5, fw_w - 26.5, coll=False)
box(FW + "_Casa", win_g, PIER_U + 16, PIER_U + 22, D0 + 2.5, D0 + 5, fw_w - 34.08, fw_w - 34, coll=False)
text("BILETE", (PIER_U + 19, D0 + 6, fw_w - 34.15), 0.8, neon_w, FW + "_Casa")
obox(FW + "_Firma", deep, (PIER_U, D0 + 9, PLAT0 + 3), (20, 3.0, 0.5), coll=False)
text("ROATA MARE", (PIER_U, D0 + 9, PLAT0 + 2.7), 1.4, neon_w, FW + "_Firma")
for s in (-1, 1):
    cyl(FW + "_Firma", stucco, PIER_U + s * 9.5, PLAT0 + 3, D0, D0 + 10.5, 0.3, segs=8, coll=True)
    for w in (PLAT0 + 3, P1 - 3):
        coast_lamp(PIER_U + s * (PH - 3), w, D0, -s * 0.7, 0, PD + "_Felinare")
    bench(PIER_U + s * 26, fw_w, False, PD + "_Mobilier")
CAFE_ZONE = (cu_, PY + 16, cw_)


# ================================================================ THE LIGHTHOUSE on the northern tip, rocks along the north coast
tip_w = NAT["Z0"] - NAT["AZ"] * (1 + coast_noise(-math.pi / 2)) + 40
fy = ground(0, tip_w)
FR = "Far"
cyl(FR, sandst, 0, tip_w, fy - 4, fy + 1.5, 11, segs=24, coll=True)
for k in range(6):
    cyl(FR, stucco if k % 2 == 0 else coral, 0, tip_w, fy + 1.5 + k * 6, fy + 7.5 + k * 6, 6.2 - k * 0.35, 6.2 - (k + 1) * 0.35, segs=24, coll=True)
cyl(FR, deep, 0, tip_w, fy + 37.5, fy + 38.5, 5.4, segs=24, coll=True)
for k in range(16):
    a = k * math.tau / 16
    cyl(FR, stucco, math.cos(a) * 5.0, tip_w + math.sin(a) * 5.0, fy + 38.5, fy + 40.5, 0.12, segs=4)
cyl(FR, win_g, 0, tip_w, fy + 38.5, fy + 43, 3.2, segs=16)
cyl(FR, lamp_g, 0, tip_w, fy + 39.5, fy + 42, 1.6, segs=12)
cyl(FR, coral, 0, tip_w, fy + 43, fy + 46.5, 3.8, 0.4, segs=16)
LIGHTS.append((0, fy + 41, tip_w, 255, 230, 170, 80, "flood"))
box(FR + "_Casuta", stucco, 10, 22, fy, fy + 7, tip_w - 4, tip_w + 6)
L_ = Lot(("Far", "x", 16, tip_w + 1, 6, 5, fy, 1, stucco))
L_.hip(tile_r, -6, 6, -5, 5, 7, 3.4)
for _ in range(40):                                                    # rocks on the north shore
    a = rng.uniform(math.pi * 1.05, math.pi * 1.95)
    r = 1 + coast_noise(a)
    x, z = math.cos(a) * NAT["AX"] * r * 0.97, NAT["Z0"] + math.sin(a) * NAT["AZ"] * r * 0.97
    s = rng.uniform(4, 11)
    blob("Natura_Stanci", rock, x, (3.5 - SEA_DROP if SEA_DROP > 2 else -1) + s * 0.2, z, s, s * 0.6, s * 0.9, 1)

# ================================================================ the island ground as a mesh (game: looks like the preview; Roblox
# terrain stays underneath only for walking), in 96-stud tiles, coloured grass / sand / wet rock like the preview
if EXPORT or os.environ.get("MESH_GROUND"):
    G_SEA = -SEA_DROP
    t_grass = mat("TerenIarba", (112, 176, 90), rough=1)
    t_sand = mat("TerenNisip", (240, 214, 160), rough=1)
    t_rock = mat("TerenStanca", (176, 150, 132), rough=1)

    def g_height(x, z):
        s_ = inland(x, z)
        if s_ < 0:
            return max(G_SEA + 2.5 + s_ * 260, G_SEA - 10)
        g = ground(x, z)
        if in_town(x, z, 2):
            return -1.0
        if s_ < 0.12 and SEA_DROP > 2:
            t = clamp(s_ / 0.12, 0, 1)
            g = (G_SEA + 2.5) + (g - (G_SEA + 2.5)) * (t * t * (3 - 2 * t))
        return g

    GS, TILE = 6.0, 16
    gx = [x * GS for x in range(int(-400 / GS), int(400 / GS) + 1)]
    gz = [z * GS for z in range(int(-720 / GS), int(640 / GS) + 1)]
    GH = {(i, j): g_height(x, z) for i, x in enumerate(gx) for j, z in enumerate(gz)}
    def clip(poly, k):
        """Split a polygon of (x, y, z, fg, fs) points where field k crosses 0: returns (>= 0 part, < 0 part)."""
        pos, neg = [], []
        n = len(poly)
        for q in range(n):
            p0, p1 = poly[q], poly[(q + 1) % n]
            (pos if p0[k] >= 0 else neg).append(p0)
            if (p0[k] >= 0) != (p1[k] >= 0):
                t = p0[k] / (p0[k] - p1[k])
                pm = tuple(p0[c] + (p1[c] - p0[c]) * t for c in range(5))
                pos.append(pm)
                neg.append(pm)
        return pos, neg

    GP = {}
    for i in range(len(gx)):
        for j in range(len(gz)):
            x, z, y = gx[i], gz[j], GH[i, j]
            GP[i, j] = (x, y, z, min(hill_height(x, z) - 1.5, y - (G_SEA + 4)), y - (G_SEA + 3.0))
    for i in range(len(gx) - 1):
        for j in range(len(gz) - 1):
            if inland(gx[i] + GS / 2, gz[j] + GS / 2) < -0.2:
                continue
            grp = "Teren_%d_%d" % (i // TILE, j // TILE)
            quad = [GP[i, j], GP[i, j + 1], GP[i + 1, j + 1], GP[i + 1, j]]
            gpart, rest = clip(quad, 3)
            spart, rpart = clip(rest, 4)
            for poly, m_ in ((gpart, t_grass), (spart, t_sand), (rpart, t_rock)):
                if len(poly) < 3:
                    continue
                b_ = bm(grp, m_)
                f_ = b_.faces.new([b_.verts.new(B(pt[0], pt[1], pt[2])) for pt in poly])
                f_.smooth = True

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
    if group.startswith("Teren_"):
        bmesh.ops.remove_doubles(b, verts=b.verts[:], dist=0.002)
        b.normal_update()
        for f_ in b.faces:
            if f_.normal.z < 0:
                f_.normal_flip()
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
print("PADS", [(l[0], l[6]) for l in LOTS])

mn = [1e9, 1e9, 1e9]; mx = [-1e9, -1e9, -1e9]
for o in OBJ:
    for v in o.data.vertices:
        co = o.matrix_world @ v.co
        r = (-co.x / S, co.z / S, co.y / S)
        mn = [min(a, b_) for a, b_ in zip(mn, r)]
        mx = [max(a, b_) for a, b_ in zip(mx, r)]


def fmt(v):
    s = ("%.2f" % v).rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


SRC = os.path.join(HERE, "..", "..", "src", "server", "Services")
if EXPORT:
    out = ["--!strict", "-- GENERATED by blender/insule/sunset_beach.py - do not edit by hand.",
           "-- Local frame: origin = the Sunset Beach hill origin (NAT frame in MapBuilders), x = east, z = south, studs.", "local D = {}",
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
    out += ["}", "-- villa lots (terrain is flattened to h under them): name, centre x, z, half x, half z, pad height", "D.Lots = {"]
    for l in LOTS:
        out.append('\t{ "%s", %s, %s, %s, %s, %s },' % (l[0], fmt(l[2]), fmt(l[3]), fmt(l[4]), fmt(l[5]), fmt(l[6])))
    out += ["}", "-- villa rob zones: name, x, y, z, risk", "D.Villas = {"]
    for v in VILLA_DATA:
        out.append('\t{ "%s", %s, %s, %s, "%s" },' % (v[0], fmt(v[1]), fmt(v[2]), fmt(v[3]), v[4]))
    out += ["}", "-- lootable furniture (press E -> loot UI): villa, object prefix of its meshes, kind, tier, press point x, y, z, facing dx, dz",
            "D.Loot = {"]
    for l_ in LOOTS:
        out.append('\t{ "%s", "%s", "%s", "%s", %s, %s, %s, %s, %s },' % (l_[0], l_[1], l_[2], l_[3], fmt(l_[4][0]), fmt(l_[4][1]), fmt(l_[4][2]), fmt(l_[5][0]), fmt(l_[5][1])))
    sx = SECRET
    out += ["}", "-- Vila Panorama secret room: the bookshelf door (moves in the game; it has no static collider), the laser curtain",
            "-- (x, y, z of each beam, running along z for LaserLength), the top loot (the diamond + gold + cash) and the room box",
            "D.Secret = {",
            '\tVilla = "%s", Risk = "extrem",' % sx["name"],
            "\tLoot = { %s, %s, %s }," % tuple(fmt(v) for v in sx["loot"]),
            "\tDoor = { %s, %s, %s }, DoorSize = { %s, %s, %s }," % (tuple(fmt(v) for v in sx["door"]) + tuple(fmt(v) for v in sx["door_size"])),
            "\tRoom = { %s, %s, %s }, RoomSize = { %s, %s, %s }," % (tuple(fmt(v) for v in sx["room"]) + tuple(fmt(v) for v in sx["room_size"])),
            "\tLaserLength = %s," % fmt(sx["laser_len"]),
            "\tLasers = { " + ", ".join("{ %s, %s, %s }" % tuple(fmt(v) for v in l_) for l_ in sx["lasers"]) + " },"]
    out += ["}", "-- road centre lines (x, y, z) - the terrain is cut / filled along them", "D.Roads = {"]
    for r in ROADS:
        out.append("\t{ " + ", ".join("%s, %s, %s" % (fmt(p[0]), fmt(p[1]), fmt(p[2])) for p in r) + " },")
    out += ["}", "-- Blender material -> colour, Roblox material hint, textured", "D.Materials = {"]
    for name, (rgb, kind, tex) in COLORS.items():
        out.append('\t%s = { Color3.fromRGB(%d, %d, %d), "%s", %s },' % (name, rgb[0], rgb[1], rgb[2], kind, "true" if tex else "false"))
    out += ["}", "return D", ""]
    with open(os.path.join(SRC, "SunsetBeachData.luau"), "w", encoding="utf-8", newline="\n") as fh:
        fh.write("\n".join(out))
    bpy.ops.object.select_all(action="DESELECT")
    for o in OBJ:
        o.select_set(True)
    bpy.ops.export_scene.fbx(filepath=os.path.join(HERE, "sunset_beach.fbx"), use_selection=True, object_types={"MESH"},
                             apply_unit_scale=True, path_mode="COPY", embed_textures=True)
    print("EXPORTED")
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "sunset_beach.blend"))
if not argv:
    sys.exit(0)

# ================================================================ preview only: smooth terrain, sea, a stand-in town, light
SEA = -SEA_DROP
grass = mat("PV_Iarba", (112, 176, 90), rough=1)
sand = mat("PV_Nisip", (240, 214, 160), rough=1)
rockp = mat("PV_Stanca", (176, 150, 132), rough=1)
sea = mat("PV_Mare", (30, 150, 185), rough=0.05)
seab = mat("PV_FundMare", (60, 140, 150), rough=1)
town = mat("PV_Oras", (190, 186, 196), rough=0.9)


def pv_ground(x, z):
    s = inland(x, z)
    g = ground(x, z)
    if in_town(x, z, 2):
        return -1.0
    if s < 0.12 and SEA_DROP > 2:        # raised island: the shore drops to a rocky bank at the water
        t = clamp(s / 0.12, 0, 1)
        g = (SEA + 2.5) + (g - (SEA + 2.5)) * (t * t * (3 - 2 * t))
    return g


STEP = 6.0
xs = [x * STEP for x in range(int(-400 / STEP), int(400 / STEP) + 1)]
zs = [z * STEP for z in range(int(-720 / STEP), int(640 / STEP) + 1)]
me = bpy.data.meshes.new("PV_Teren")
bb = bmesh.new()
V = {}
for i, x in enumerate(xs):
    for j, z in enumerate(zs):
        s_ = inland(x, z)
        V[i, j] = bb.verts.new(B(x, pv_ground(x, z) if s_ >= 0 else max(SEA + 2.5 + s_ * 260, SEA - 10), z))
for i in range(len(xs) - 1):
    for j in range(len(zs) - 1):
        x, z = xs[i] + STEP / 2, zs[j] + STEP / 2
        if inland(x, z) < -0.2:
            continue
        f = bb.faces.new((V[i, j], V[i + 1, j], V[i + 1, j + 1], V[i, j + 1]))
        y = sum(v.co.z for v in f.verts) / 4 / S
        f.material_index = 0 if (hill_height(x, z) > 1.5 and y > SEA + 4) else 1
if os.environ.get("DBG_ROAD"):                 # check: the terrain never rises above the road surface
    worst = (0, None)
    for r in ROADS:
        for i in range(1, len(r)):
            p_, q_ = r[i - 1], r[i]
            h = math.atan2(q_[2] - p_[2], q_[0] - p_[0])
            for o, t_ in ((o, t_) for o in range(-15, 16, 1) for t_ in (0.0, 0.25, 0.5, 0.75)):
                x, z = p_[0] + (q_[0] - p_[0]) * t_ - math.sin(h) * o, p_[2] + (q_[2] - p_[2]) * t_ + math.cos(h) * o
                if in_town(x, z, 2):
                    continue
                fi, fj = (x - xs[0]) / STEP, (z - zs[0]) / STEP
                i0, j0 = int(fi), int(fj)
                tx, tz = fi - i0, fj - j0
                hh = [V[i0 + a_, j0 + b_].co.z / S for a_, b_ in ((0, 0), (1, 0), (0, 1), (1, 1))]
                y = (hh[0] * (1 - tx) + hh[1] * tx) * (1 - tz) + (hh[2] * (1 - tx) + hh[3] * tx) * tz
                lim = p_[1] + (q_[1] - p_[1]) * t_ + (0.0 if abs(o) <= 10 else 0.35)
                if y - lim > worst[0]:
                    worst = (y - lim, (round(x), round(z), o))
    print("ROADCHECK", worst)
bmesh.ops.recalc_face_normals(bb, faces=bb.faces[:])
for f in bb.faces:
    if f.normal.z < 0:
        f.normal_flip()
    f.smooth = True
bb.to_mesh(me)
bb.free()
# sand fades smoothly into the wet rocky bank by height (no stair-stepped colour edge along the shore)
shore_m = bpy.data.materials.new("PV_NisipMal")
shore_m.use_nodes = True
nt = shore_m.node_tree
bsdf = nt.nodes.get("Principled BSDF")
geo = nt.nodes.new("ShaderNodeNewGeometry")
sep = nt.nodes.new("ShaderNodeSeparateXYZ")
mr = nt.nodes.new("ShaderNodeMapRange")
mr.inputs["From Min"].default_value = (SEA + 1.0) * S
mr.inputs["From Max"].default_value = (SEA + 4.5) * S
mix = nt.nodes.new("ShaderNodeMix")
mix.data_type = "RGBA"
mix.inputs["A"].default_value = (176 / 255) ** 2.2, (150 / 255) ** 2.2, (132 / 255) ** 2.2, 1
mix.inputs["B"].default_value = (240 / 255) ** 2.2, (214 / 255) ** 2.2, (160 / 255) ** 2.2, 1
nt.links.new(geo.outputs["Position"], sep.inputs[0])
nt.links.new(sep.outputs["Z"], mr.inputs["Value"])
nt.links.new(mr.outputs["Result"], mix.inputs["Factor"])
nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
bsdf.inputs["Roughness"].default_value = 1.0
for m_ in (grass, shore_m):
    me.materials.append(m_)
o = bpy.data.objects.new("PV_Teren", me)
if not os.environ.get("MESH_GROUND"):            # MESH_GROUND=1: preview with the exported ground mesh instead
    scene.collection.objects.link(o)
for lw_, su in ((BOUL_W, -1), (BOUL_W, 1)):      # stand-in link roads (the game builds them)
    box("PV_Drum", asph, min(su * 202, su * 330), max(su * 202, su * 330), -1, 0.2, lw_ - 13, lw_ + 13, coll=False)
box("PV_Drum", asph, 50, 76, -1, 0.2, 387, coast_along_w(63) + 4, coll=False)
for (bu, bw), (W, D, H, nm) in LANDM.items():
    a_, b_, c_, d_ = lm_foot((bu, bw), 0)
    box("PV_Cladiri", rng.choice([stucco, peach, blush, mint, lemon]), a_, b_, 1, 1 + H, c_, d_, coll=False)
    for y in range(5, int(H) - 2, 6):
        box("PV_Cladiri", win_g, a_ - 0.15, b_ + 0.15, 1 + y, 3.4 + y, c_ - 0.15, d_ + 0.15, coll=False)
for lu in (-25, 25):
    for lw in (-25, 25):
        W, D, H = rng.uniform(26, 40), rng.uniform(26, 40), rng.uniform(16, 40)
        box("PV_Cladiri", rng.choice([stucco, peach, mint, lilac]), lu - W / 2, lu + W / 2, 1, 1 + H, 59 + lw - D / 2, 59 + lw + D / 2, coll=False)
box("PV_Mare", sea, -1400, 1400, SEA - 0.9, SEA - 0.8, -1400, 1400, coll=False)
box("PV_Mare", seab, -1400, 1400, SEA - 16, SEA - 15, -1400, 1400, coll=False)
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
for attr, val in (("sky_type", "MULTIPLE_SCATTERING"), ("sun_elevation", math.radians(14)), ("sun_rotation", math.radians(230))):
    try:
        setattr(sky, attr, val)
    except Exception:
        pass
nt.links.new(sky.outputs["Color"], nt.nodes["Background"].inputs["Color"])
nt.nodes["Background"].inputs["Strength"].default_value = 0.45
sun = bpy.data.objects.new("Soare", bpy.data.lights.new("Soare", "SUN"))
sun.data.energy = 3.2
sun.data.color = (1.0, 0.76, 0.58)
sun.data.angle = math.radians(2)
sun.rotation_euler = (math.radians(62), 0, math.radians(215))
scene.collection.objects.link(sun)
for l in LIGHTS:
    o = bpy.data.objects.new("L", bpy.data.lights.new("L", "POINT"))
    o.data.energy = {"lamp": 120, "pool": 60, "flood": 900}[l[7]]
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
HD = "hd" in argv
scene.cycles.samples = 80 if HD else 20
scene.cycles.use_denoising = True
scene.render.resolution_x, scene.render.resolution_y = (1600, 900) if HD else (960, 540)
scene.view_settings.view_transform = "AgX"
try:
    scene.view_settings.look = "AgX - Punchy"
except Exception:
    pass


def shot(name, pos, target, lens=28, exposure=0.0):
    cam = bpy.data.objects.new("Cam_" + name, bpy.data.cameras.new("Cam_" + name))
    scene.collection.objects.link(cam)
    cam.location = B(*pos)
    cam.rotation_euler = (B(*target) - B(*pos)).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = lens
    cam.data.clip_start = 0.05
    cam.data.clip_end = 4000
    scene.camera = cam
    scene.view_settings.exposure = exposure
    scene.render.filepath = os.path.join(HERE, "sunset_%s.png" % name)
    bpy.ops.render.render(write_still=True)
    print("SHOT", scene.render.filepath)


def cut(name, nm, hide, dist=70, up=80, lens=28, side=1):
    l = next(l_ for l_ in LOTS if nm in l_[0])
    hidden = []
    for o in scene.objects:
        if o.name.startswith(Lot(l).g) and any(t in o.name for t in hide):
            o.hide_render = True
            hidden.append(o)
    cw = l[3] - l[7] * 25
    shot(name, (l[2] + side * dist * 0.6, l[6] + up, cw + l[7] * dist), (l[2], l[6] + 2, cw), lens)
    for o in hidden:
        o.hide_render = False


def inside(name, nm, a, y, b, ta, ty, tb, lens=18):
    l = next(l_ for l_ in LOTS if nm in l_[0])
    L_ = Lot(l)
    shot(name, L_.P(a, y, b), L_.P(ta, ty, tb), lens, exposure=0.6)


ROOF = ("_Capac", "_Acoperis", "_Etaj", "_Planseu", "_Turn", "_Loggia", "_Lemn", "_Grinzi", "_Pergola", "_Interior__Coroana")
SHOTS = {
    "plan_med": lambda: cut("plan_med", "Aristocrat", ROOF),
    "plan_med2": lambda: cut("plan_med2", "Aristocrat", ("_Acoperis", "_Capac"), up=75),
    "plan_mod": lambda: cut("plan_mod", "Lavanda", ROOF),
    "plan_mod2": lambda: cut("plan_mod2", "Lavanda", ("_Acoperis", "_Capac"), up=75),
    "plan_hac": lambda: cut("plan_hac", "Flamingo", ROOF),
    "plan_top": lambda: cut("plan_top", "Panorama", ROOF, dist=80, up=95),
    "plan_top2": lambda: cut("plan_top2", "Panorama", ("_Acoperis", "_Capac"), dist=80, up=95),
    "plan_aris": lambda: cut("plan_aris", "Aristocrat", ROOF, dist=42, up=62, lens=30),
    "plan_aris2": lambda: cut("plan_aris2", "Aristocrat", ("_Acoperis", "_Capac"), dist=42, up=62, lens=30),
    "a_vitrina": lambda: inside("a_vitrina", "Aristocrat", -3, 7.0, -30, -21, 4, -24),
    "a_living": lambda: inside("a_living", "Aristocrat", -20.5, 7.5, -13.2, 4, 3, -27),
    "a_living2": lambda: inside("a_living2", "Aristocrat", 4.5, 7.5, -14, -18, 3, -28),
    "a_bucatarie": lambda: inside("a_bucatarie", "Aristocrat", 7.5, 7.5, -13.5, 17, 3, -34),
    "a_dormitor": lambda: inside("a_dormitor", "Aristocrat", -10.6, 15.0, -26.6, -16, 12.5, -18.5),
    "a_dressing": lambda: inside("a_dressing", "Aristocrat", 4, 15.0, -30.5, 5, 12, -17),
    "a_baie": lambda: inside("a_baie", "Aristocrat", -3.5, 15.0, -31, -3.5, 12.5, -18),
    "a_hol": lambda: inside("a_hol", "Aristocrat", 6.5, 15.0, -31, -21, 14, -33),
    "in_living": lambda: inside("in_living", "Aristocrat", -15, 7, -14.5, 6, 3, -26),
    "in_birou": lambda: inside("in_birou", "Panorama", 9, 6, -14, 20, 3, -40),
    "in_seif": lambda: inside("in_seif", "Panorama", 20.8, 6.5, -44.8, 31, 3, -37, 16),
    "in_hac": lambda: inside("in_hac", "Flamingo", -9, 6, -27.5, 8, 3, -36),
    "in_mod": lambda: inside("in_mod", "Lavanda", -22, 15, -6, 20, 12, -30),
    "aerian": lambda: shot("aerian", (330, 260, 120), (0, 10, -230), 26),
    "sus": lambda: shot("sus", (0, 620, -230.5), (0, 0, -230), 30),
    "strada": lambda: shot("strada", (-205, 30, ZS + 6), (40, 18, ZS), 26),
    "vile": lambda: shot("vile", (60, 46, ZS + 80), (-40, 18, ZS - 40), 26),
    "varf": lambda: shot("varf", (90, 70, -200), (0, 40, -340), 26),
    "insula": lambda: shot("insula", (620, 520, 700), (0, 0, 0), 30),
    "faleza": lambda: shot("faleza", (-60, 40, 470), (-150, 2, 380), 26),
    "acces": lambda: shot("acces", (-150, 45, 60), (-215, 10, -60), 26),
    "jonctiune": lambda: shot("jonctiune", (150, 60, -110), (215, 25, -180), 26),
    "marcaje": lambda: shot("marcaje", (20, 70, 150), (63, 0, 248), 26),
    "intrare": lambda: shot("intrare", (-140, 30, 40), (-190, 2, 0), 26),
    "ponton": lambda: shot("ponton", (30, 60, 470), (-85, 14, 560), 26),
    "parapet": lambda: shot("parapet", (300, 70, -150), (230, 30, -240), 26),
    "serp": lambda: shot("serp", (200, 70, -250), (40, 40, -290), 26),
    "drumdeal": lambda: shot("drumdeal", (160, 50, -100), (220, 25, -170), 26),
    "intrponton": lambda: shot("intrponton", (-40, 22, 360), (-85, 6, 420), 26),
    "oras": lambda: shot("oras", (330, 160, 520), (0, 0, 200), 26),
    "parc": lambda: shot("parc", (36, 26, 140), (0, 4, 185), 26),
    "plaja": lambda: shot("plaja", (60, 30, 560), (-150, 10, 480), 26),
    "roata": lambda: shot("roata", (-20, 22, 660), (-85, 28, 620), 26),
    "far": lambda: shot("far", (60, 50, -560), (0, 30, -620), 26),
    "poarta": lambda: shot("poarta", (-280, 12, 128), (-200, 10, 122), 26),
    "vila": lambda: shot("vila", (-60, 40, ZS + 20), (-130, 26, ZS + 70), 24),
    "vila2": lambda: shot("vila2", (60, 40, ZS - 20), (0, 28, ZS - 75), 24),
}
for a in argv:
    if a in SHOTS:
        SHOTS[a]()
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "sunset_beach_preview.blend"))
