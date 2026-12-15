# Top-down 2D map of the whole Skibidi Springs city: the Blender islands (Sunset Beach, Palm Civic, Neon Strip) at
# their game positions, a sketch of Downtown (not rebuilt in Blender yet), the bridges and the exits.
# Run: blender --background --python harta_skibidi.py      -> harta_skibidi.png
# City frame = Config City Offset (3000, 300, 0): u = east, w = south, studs. Blender (bx, by, bz) = (-u, w, y) * S.
import bpy, bmesh, math, os
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
INS = os.path.join(HERE, "insule")
S = 0.28
SEA = -12.0
GAP = 130
bpy.ops.wm.open_mainfile(filepath=os.path.join(INS, "sunset_beach_preview.blend"))
scene = bpy.context.scene
for o in list(scene.objects):
    if o.type == "CAMERA" or o.name.startswith(("PV_PV_Mare", "PV_Mare")):
        bpy.data.objects.remove(o)


def land_x(objs, cond=lambda v: True):
    xs = [-(o.matrix_world @ v.co).x / S for o in objs for v in o.data.vertices
          if (o.matrix_world @ v.co).z / S > SEA + 1.5 and cond(o.matrix_world @ v.co)]
    return min(xs), max(xs)


def append(blend, du, dw):
    with bpy.data.libraries.load(os.path.join(INS, blend)) as (src, dst):
        dst.objects = [n for n in src.objects if "Mare" not in n]
    out = []
    for o in dst.objects:
        if o is None or o.type not in ("MESH", "FONT", "CURVE"):
            continue
        scene.collection.objects.link(o)
        o.location += Vector((-du * S, dw * S, 0))
        out.append(o)
    return out


ground_sun = [o for o in scene.objects if o.name.startswith("Teren_") and o.type == "MESH"]
sun_w, sun_e = land_x(ground_sun)
PALM = (-313.0, 0.0)
NEON = (295.0, 63.0)
palm = append("palm_civic_preview.blend", *PALM)
neon = append("neon_strip_preview.blend", *NEON)
bpy.context.view_layer.update()
palm_w, _ = land_x([o for o in palm if o.name.startswith("PV_PV_Teren")])
_, neon_e = land_x([o for o in neon if o.name.startswith("PV_PV_Teren")])
SUN_X = palm_w - GAP - sun_e                     # Sunset hill origin (world x); its z = -122
for o in scene.objects:
    if o not in palm and o not in neon and o.type in ("MESH", "FONT", "CURVE"):
        o.location += Vector((-SUN_X * S, -122 * S, 0))
bpy.context.view_layer.update()
print("SUNSET X", SUN_X, "palm west", palm_w, "neon east", neon_e)


def mat(name, rgb, emit=0.0, rough=0.8):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    c = tuple((v / 255) ** 2.2 for v in rgb) + (1,)
    b.inputs["Base Color"].default_value = c
    b.inputs["Roughness"].default_value = rough
    if emit:
        b.inputs["Emission Color"].default_value = c
        b.inputs["Emission Strength"].default_value = emit
    return m


M = {k: mat("H_" + k, v) for k, v in dict(sand=(240, 214, 160), grass=(112, 176, 90), asph=(62, 64, 74), side=(214, 206, 196),
                                         dash=(255, 255, 255), rock=(176, 150, 132), quay=(150, 150, 160)).items()}
B_COLS = [(245, 240, 225), (180, 200, 230), (150, 170, 200), (120, 140, 170), (200, 210, 220), (240, 200, 230), (200, 240, 255)]


def B(u, y, w):
    return Vector((-u * S, w * S, y * S))


def box(m, u0, u1, y0, y1, w0, w1):
    me = bpy.data.meshes.new("b")
    bb = bmesh.new()
    bmesh.ops.create_cube(bb, size=1.0)
    for v in bb.verts:
        v.co = B(u0 if v.co.x < 0 else u1, y0 if v.co.z < 0 else y1, w0 if v.co.y < 0 else w1)
    bb.to_mesh(me)
    bb.free()
    me.materials.append(m)
    o = bpy.data.objects.new("H_" + m.name, me)
    scene.collection.objects.link(o)
    return o


def blob(m, cu, cw, ru, rw, y0, y1, n=4.0):
    """Superellipse slab (the Downtown island sketch)."""
    me = bpy.data.meshes.new("i")
    bb = bmesh.new()
    top, bot = [], []
    for k in range(96):
        a = k / 96 * math.tau
        c, s_ = math.cos(a), math.sin(a)
        u = cu + ru * math.copysign(abs(c) ** (2 / n), c)
        w = cw + rw * math.copysign(abs(s_) ** (2 / n), s_)
        top.append(bb.verts.new(B(u, y1, w)))
        bot.append(bb.verts.new(B(u, y0, w)))
    bb.faces.new(top)
    for k in range(96):
        bb.faces.new((bot[k], bot[(k + 1) % 96], top[(k + 1) % 96], top[k]))
    bb.to_mesh(me)
    bb.free()
    me.materials.append(m)
    o = bpy.data.objects.new("H_insula", me)
    scene.collection.objects.link(o)


# ---- Downtown sketch: 3 x 6 blocks, boulevard on row 4 (z = 0), the port in the north
DT_HX, DT_HZ = (300 + 4 * 26) / 2, (600 + 7 * 26) / 2
margin = neon_e - NEON[0] - (200 + 3 * 26) / 2
DT_X = NEON[0] + neon_e - NEON[0] + GAP + DT_HX + margin
DT_Z = -126
blob(M["sand"], DT_X, DT_Z - 30, DT_HX + margin, DT_HZ + margin + 30, SEA - 2, 0.5)
blob(M["grass"], DT_X, DT_Z, DT_HX + margin - 18, DT_HZ + margin - 14, SEA - 2, 1.0)
box(M["quay"], DT_X - DT_HX - 10, DT_X + DT_HX + 10, SEA - 2, 1.2, DT_Z - DT_HZ - 120, DT_Z - DT_HZ - 2)
for k in range(4):
    x = DT_X - DT_HX + 13 + k * 126
    box(M["asph"], x - 13, x + 13, 1.0, 1.3, DT_Z - DT_HZ, DT_Z + DT_HZ)
for k in range(7):
    z = DT_Z - DT_HZ + 13 + k * 126
    box(M["asph"], DT_X - DT_HX, DT_X + DT_HX, 1.0, 1.32, z - 13, z + 13)
import random
rng = random.Random(7)
for i in range(3):
    for j in range(6):
        bx_ = DT_X - DT_HX + 26 + 50 + i * 126
        bz_ = DT_Z - DT_HZ + 26 + 50 + j * 126
        box(M["side"], bx_ - 50, bx_ + 50, 1.0, 1.4, bz_ - 50, bz_ + 50)
        if (i, j) == (2, 0):
            box(mat("H_santier", (230, 180, 60)), bx_ - 40, bx_ + 40, 1.4, 6, bz_ - 40, bz_ + 40)
            continue
        for (ou, ow) in ((-22, -22), (22, -22), (-22, 22), (22, 22)):
            h = 150 if (i, j) == (1, 0) else rng.uniform(30, 140)
            col = (255, 215, 90) if (i, j) == (1, 0) else B_COLS[rng.randrange(len(B_COLS))]
            if (i, j) == (1, 0):
                box(mat("H_banca", col), bx_ - 38, bx_ + 38, 1.4, h, bz_ - 33, bz_ + 33)
                break
            box(mat("H_c%d" % rng.randrange(999), col), bx_ + ou - 18, bx_ + ou + 18, 1.4, h, bz_ + ow - 18, bz_ + ow + 18)
for k in range(5):                                   # containers on the quay
    box(mat("H_cont%d" % k, [(220, 80, 60), (60, 120, 200), (240, 180, 50), (60, 160, 110), (200, 90, 160)][k]),
        DT_X - 150 + k * 60, DT_X - 110 + k * 60, 1.2, 9, DT_Z - DT_HZ - 90, DT_Z - DT_HZ - 70)

# ---- bridges: the boulevard between Neon Strip and Downtown, Podul de Nord, and the 3 exits with police barriers
def deck(p, q, wid=26, col=M["asph"]):
    d = (q - p)
    L_ = d.length
    ang = math.atan2(d.y, d.x)
    me = bpy.data.meshes.new("d")
    bb = bmesh.new()
    bmesh.ops.create_cube(bb, size=1.0)
    bmesh.ops.scale(bb, vec=(L_ * S, wid * S, 1.2 * S), verts=bb.verts)
    bb.to_mesh(me)
    bb.free()
    me.materials.append(col)
    o = bpy.data.objects.new("H_pod", me)
    o.location = B((p.x + q.x) / 2, 1.6, (p.y + q.y) / 2)
    o.rotation_euler = (0, 0, -ang)
    scene.collection.objects.link(o)


V2 = lambda x, z: Vector((x, z))
dt_w = DT_X - DT_HX - margin
deck(V2(neon_e - 6, 0), V2(dt_w + 6, 0))
pa, pb = V2(palm_w + 400, 0), None
west_x = SUN_X + sun_w
deck(V2(west_x - 200, 0), V2(west_x + 8, 0))
box(mat("H_bariera", (40, 80, 200)), west_x - 205, west_x - 198, 1, 6, -14, 14)
east_x = DT_X + DT_HX + margin
deck(V2(east_x - 8, 0), V2(east_x + 200, 0))
box(mat("H_bariera2", (40, 80, 200)), east_x + 198, east_x + 205, 1, 6, -14, 14)
south = [o for o in ground_sun]
sx = SUN_X + (-202 + 13 + 2 * 126)
sz = max((o.matrix_world @ v.co).y / S for o in ground_sun for v in o.data.vertices if (o.matrix_world @ v.co).z / S > SEA + 1.5)
deck(V2(sx, sz - 6), V2(sx, sz + 200))
box(mat("H_bariera3", (40, 80, 200)), sx - 14, sx + 14, 1, 6, sz + 198, sz + 205)
# Podul de Nord: Palm Civic street 1 (z = -63... from its east coast) curving north of Neon Strip to Downtown street 1
p_a = V2(PALM[0] + 202 - 20, -126 + 0) if False else None

# ---- sea, light, camera, labels
sea = box(mat("H_mare", (30, 150, 185), rough=0.05), -4000, 4000, SEA - 0.9, SEA - 0.8, -3000, 3000)
fl = box(mat("H_fund", (60, 140, 150)), -4000, 4000, SEA - 16, SEA - 15, -3000, 3000)


def label(txt, u, w, size, col=(255, 255, 255)):
    for k, (dc, dz, c_) in enumerate(((2.2, 0.5, (20, 20, 30)), (0, 1.0, col))):
        cu = bpy.data.curves.new("t", "FONT")
        cu.body = txt
        cu.size = size * S
        cu.align_x = "CENTER"
        cu.align_y = "CENTER"
        cu.extrude = 0.02
        o = bpy.data.objects.new("H_text", cu)
        o.location = B(u + dc * size / 40, 160 + dz, w + dc * size / 40)
        o.rotation_euler = (0, 0, math.pi)
        o.data.materials.append(mat("H_t%d" % k, c_, emit=0 if k == 0 else 1.5))
        scene.collection.objects.link(o)


label("SUNSET BEACH", SUN_X, 330, 46)
label("PALM CIVIC", PALM[0], 330, 46)
label("NEON STRIP", NEON[0], 330, 46)
label("DOWNTOWN", DT_X, 330, 46)
label("(schiță - urmează în Blender)", DT_X, 368, 22, (255, 230, 160))
label("Podul de Vest", west_x - 110, -40, 22, (180, 210, 255))
label("Podul de Est", east_x + 110, -40, 22, (180, 210, 255))
label("Podul de Sud", sx + 120, sz + 130, 22, (180, 210, 255))
label("Vila Panorama", SUN_X, -400, 18, (255, 230, 160))
label("Portul", DT_X, DT_Z - DT_HZ - 60, 22, (255, 230, 160))

xs = [west_x - 230, east_x + 230]
zs = [-760, 640]
cam = bpy.data.objects.new("CamHarta", bpy.data.cameras.new("CamHarta"))
cam.data.type = "ORTHO"
cam.data.ortho_scale = (xs[1] - xs[0]) * S
cam.data.clip_end = 5000
cam.location = B((xs[0] + xs[1]) / 2, 900, (zs[0] + zs[1]) / 2)
cam.rotation_euler = (0, 0, math.pi)
scene.collection.objects.link(cam)
scene.camera = cam
scene.render.resolution_x = 3200
scene.render.resolution_y = int(3200 * (zs[1] - zs[0]) / (xs[1] - xs[0]))
scene.cycles.samples = 48
scene.view_settings.exposure = 0.0
scene.render.filepath = os.path.join(HERE, "harta_skibidi.png")
bpy.ops.render.render(write_still=True)
print("MAP", scene.render.filepath, "DT_X", DT_X)
