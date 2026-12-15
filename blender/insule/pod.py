# Bridge kit export: one 50-stud bridge segment (pod_kit.py) -> pod.fbx + src/server/Services/PodData.luau.
# Run:  blender --background --python pod.py -- [pod pod_jos]     (ROBLOX_EXPORT=1 -> export)
# The game (MapBuilders.bridge) repeats this segment along every bridge and keeps its own invisible deck/railing colliders.
# Blender gets (bx, by, bz) = (-u, w, y) * S, the same axis mapping as the islands (Roblox x = -bx, y = bz, z = by).
# Blender gets (bx, by, bz) = (-u, w, y) * S, the same axis mapping as the motel import (Roblox x = -bx, y = bz, z = by).
import bpy, bmesh, math, os, random, sys
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
TEX2 = os.path.join(HERE, "tex")
S = 0.28
EXPORT = bool(os.environ.get("ROBLOX_EXPORT"))
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
rng = random.Random(77)
OX, OY, OZ = 0, 0, 0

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


# ================================================================ the segment
exec(open(os.path.join(HERE, "pod_kit.py"), encoding="utf-8").read())
pod_segment(0.0, 0.0, math.pi / 2, POD_SEG, 0.0, "all")    # runs along +w (Roblox +Z), deck top at y = 0
LAMPS = [(l[0], l[1], l[2]) for l in LIGHTS]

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
    out = ["--!strict", "-- GENERATED by blender/insule/pod.py - do not edit by hand.",
           "-- One bridge segment. Local frame: origin = middle of the segment on the road surface, z = along the bridge.",
           "local D = {}",
           "D.Seg = %s" % fmt(POD_SEG),
           "D.BoxMin = Vector3.new(%s, %s, %s)" % tuple(fmt(c) for c in mn),
           "D.BoxMax = Vector3.new(%s, %s, %s)" % tuple(fmt(c) for c in mx),
           "-- lamp lights: x, y, z offsets in the segment frame", "D.Lights = {"]
    for l in LAMPS:
        out.append("\t{ %s, %s, %s }," % (fmt(l[0]), fmt(l[1]), fmt(l[2])))
    out += ["}", "-- parts whose name starts with these belong to one variant only",
            'D.Variants = { bulevard = "PodBulevard_", linie = "PodLinie_" }',
            "-- Blender material -> colour, Roblox material hint, textured", "D.Materials = {"]
    for name, (rgb, kind, tex) in COLORS.items():
        if any(o.name.endswith("__" + name) for o in OBJ):
            out.append('\t%s = { Color3.fromRGB(%d, %d, %d), "%s", %s },' % (name, rgb[0], rgb[1], rgb[2], kind, "true" if tex else "false"))
    out += ["}", "return D", ""]
    with open(os.path.join(SRC, "PodData.luau"), "w", encoding="utf-8", newline="\n") as fh:
        fh.write("\n".join(out))
    bpy.ops.object.select_all(action="DESELECT")
    for o in OBJ:
        o.select_set(True)
    bpy.ops.export_scene.fbx(filepath=os.path.join(HERE, "pod.fbx"), use_selection=True, object_types={"MESH"},
                             apply_unit_scale=True, path_mode="COPY", embed_textures=True)
    print("EXPORTED")
if not argv:
    sys.exit(0)

# ================================================================ preview: a 4-segment bridge over the sea between two banks
for k in range(4):
    pod_segment(0.0, -50.0 + 50.0 * k, math.pi / 2, POD_SEG, 0.0, "bulevard", prefix="PV_Pod")
sea = mat("PV_Mare", (30, 150, 185), rough=0.05)
seab = mat("PV_FundMare", (60, 140, 150), rough=1)
sand = mat("PV_Nisip", (240, 214, 160), rough=1)
grass = mat("PV_Iarba", (112, 176, 90), rough=1)
box("PV_Mare", sea, -1400, 1400, -2.0, -1.9, -1400, 1400, coll=False)
box("PV_Mare", seab, -1400, 1400, -30, -29, -1400, 1400, coll=False)
box("PV_Mal", sand, -120, 120, -30, -0.6, -160, -75, coll=False)
box("PV_Mal", grass, -120, 120, -30, 1.9, -200, -95, coll=False)
box("PV_Mal", asph, -13, 13, -1, -0.1, -200, -74, coll=False)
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
    o.data.energy = {"lamp": 120, "under": 90, "flood": 900, "neon": 300}.get(l[7], 120)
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
    scene.render.filepath = os.path.join(HERE, "pod_%s.png" % name)
    bpy.ops.render.render(write_still=True)
    for o in hidden:
        o.hide_render = False
    print("SHOT", scene.render.filepath)


SHOTS = {
    "pod": lambda: shot("pod", (70, 22, -40), (-5, 0, 60), 26, hide=("Pod",)),
    "pod_jos": lambda: shot("pod_jos", (-45, 1.5, 120), (0, 2, 40), 24, hide=("Pod",)),
    "pod_sus": lambda: shot("pod_sus", (3, 9, -60), (0, 4, 80), 24, hide=("Pod",)),
}
for a in (SHOTS if CAM_ONLY else argv):
    if a in SHOTS:
        SHOTS[a]()
# the whole preview scene (terrain, sea, stand-in buildings, cameras) to open and check in Blender
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "pod_preview.blend"))
