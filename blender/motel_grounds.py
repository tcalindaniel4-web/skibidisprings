# Triple T Motel grounds: textured ground around the existing motel building, from the owner's Texturi/ photos
# (graded copies in tex/grounds/, made by tools/grade_textures.py).
# Run:  blender --background --python motel_grounds.py -- [shots...]
# Output (next to this file): motel_grounds.blend, motel_grounds.fbx; previews in ../preview/motel_grounds_*.png
#
# Design frame = the game's frame around the motel origin o (studs): u = x (east), y = up, w = z (south).
# Same axis mapping as motel.py: Blender (bx, by, bz) = (-u, w, y) * S.
# Every piece is a slab from y = -1 up to its top, so its sides hide in the terrain sand (top y = 0) underneath.
# Layout must match MapBuilders.BuildMotel / BuildMotelSurroundings (parking, office, trailer, pool, road).
import bpy, bmesh, math, os, sys
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
TEX = os.path.join(HERE, "tex", "grounds")
PREVIEW = os.path.join(HERE, "..", "preview")
S = 0.28
BOTTOM = -1.0

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def B(u, y, w):
    return Vector((-u * S, w * S, y * S))


# ================================================================ materials (one per texture)
def mat(name, image=None, color=(1, 1, 1), rough=0.9):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nodes = m.node_tree.nodes
    bsdf = nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Base Color"].default_value = (*color, 1)
    if image:
        img = bpy.data.images.load(os.path.join(TEX, image + ".png"))
        img.pack()  # embedded in the .blend and the FBX
        t = nodes.new("ShaderNodeTexImage")
        t.image = img
        m.node_tree.links.new(t.outputs["Color"], bsdf.inputs["Base Color"])
    return m


M = {k: mat(k.capitalize(), k) for k in ("sand", "dirt", "road2", "asphalt", "tiles", "concrete", "wood", "grass")}
M["paint"] = mat("Paint", None, (0.95, 0.95, 0.92), 0.6)


# ================================================================ geometry
def slab(name, outline, top, m, tile, uv_fn=None, bottom=BOTTOM):
    """Prism over a polygon outline [(u, w), ...] (counter-clockwise seen from above in game space),
    from BOTTOM to top. Top UVs = world position / tile (or uv_fn(u, w))."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    lo = [bm.verts.new(B(u, bottom, w)) for u, w in outline]
    hi = [bm.verts.new(B(u, top, w)) for u, w in outline]
    topf = bm.faces.new(hi)
    n = len(outline)
    sides = [bm.faces.new((lo[i], lo[(i + 1) % n], hi[(i + 1) % n], hi[i])) for i in range(n)]
    for loop in topf.loops:
        p = loop.vert.co
        u, w = -p.x / S, p.y / S
        loop[uv].uv = uv_fn(u, w) if uv_fn else (u / tile, w / tile)
    for f in sides:
        for loop in f.loops:
            p = loop.vert.co
            loop[uv].uv = ((-p.x / S + p.y / S) / tile, p.z / S / tile)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return finish(name, bm, m)


def strip(name, pts, width, top, m, tile):
    """Path of constant width along a smoothed polyline [(u, w), ...]; UV v runs along the path."""
    pts = smooth(pts, 4)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    left, right, dist = [], [], [0.0]
    for i, (u, w) in enumerate(pts):
        a = pts[max(i - 1, 0)]
        b = pts[min(i + 1, len(pts) - 1)]
        d = Vector((b[0] - a[0], b[1] - a[1])).normalized()
        nx, nw = -d.y * width / 2, d.x * width / 2
        left.append((u + nx, w + nw))
        right.append((u - nx, w - nw))
        if i:
            dist.append(dist[-1] + math.dist(pts[i - 1], pts[i]))
    for i in range(len(pts) - 1):
        quad = [left[i], right[i], right[i + 1], left[i + 1]]
        vs = [bm.verts.new(B(u, top, w)) for u, w in quad]
        f = bm.faces.new(vs)
        coords = [(0, dist[i]), (width, dist[i]), (width, dist[i + 1]), (0, dist[i + 1])]
        for loop, (a, b) in zip(f.loops, coords):
            loop[uv].uv = (a / tile, b / tile)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.001)
    bm.normal_update()
    # skirt down to BOTTOM along both edges so the path never shows a gap at the sand
    edges = [e for e in bm.edges if e.is_boundary]
    bmesh.ops.extrude_edge_only(bm, edges=edges)
    for v in [v for v in bm.verts if not any(abs(f.normal.z) > 0.5 for f in v.link_faces)]:
        v.co.z = BOTTOM * S
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return finish(name, bm, m)


def smooth(pts, n):
    """Chaikin corner cutting, keeps both ends."""
    for _ in range(n):
        out = [pts[0]]
        for a, b in zip(pts, pts[1:]):
            out.append((0.75 * a[0] + 0.25 * b[0], 0.75 * a[1] + 0.25 * b[1]))
            out.append((0.25 * a[0] + 0.75 * b[0], 0.25 * a[1] + 0.75 * b[1]))
        out.append(pts[-1])
        pts = out
    return pts


def finish(name, bm, m):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(m)
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    return ob


def rrect(u0, u1, w0, w1, r, seg=6):
    """Rounded rectangle outline, counter-clockwise seen from above (+y) in game space."""
    pts = []
    for cu, cw, a0 in ((u1 - r, w0 + r, -90), (u1 - r, w1 - r, 0), (u0 + r, w1 - r, 90), (u0 + r, w0 + r, 180)):
        for k in range(seg + 1):
            a = math.radians(a0 + 90 * k / seg)
            pts.append((cu + r * math.cos(a), cw + r * math.sin(a)))
    return pts


def rect(u0, u1, w0, w1):
    return [(u0, w0), (u1, w0), (u1, w1), (u0, w1)]


def circle(cu, cw, r, seg=20):
    return [(cu + r * math.cos(2 * math.pi * k / seg), cw + r * math.sin(2 * math.pi * k / seg)) for k in range(seg)]


# ================================================================ the grounds (heights: see the game's colliders)
H = {"sand": 0.05, "dirt": 0.12, "grass": 0.15, "road": 0.3, "paint": 0.4, "tiles": 0.4, "pad": 0.5, "deck": 0.9}

# a disc of radius 300 round the motel origin: its edge ends under the rising dunes of the terrain
slab("Sand", circle(0, 0, 300, 72), H["sand"], M["sand"], 32)

# road to the exit gate: lane lines run along the road (texture V), one repeat per 20 studs
slab("Road", rect(-10, 10, -200, -20), H["road"], M["road2"], 20, uv_fn=lambda u, w: ((u + 10) / 20, w / 20))

# parking lot between the road and the motel front; office and trailer stand beside it
slab("Parking", rrect(-45, 65, -20, 30, 5), H["road"], M["asphalt"], 20)
lines = bmesh.new()
for x in range(-39, 66, 12):
    for w0, w1 in ((14, 28), (-18, -4)):
        if w0 < 0 and -14 < x < 14:
            continue  # keep the road entrance clear
        bmesh.ops.create_cube(lines, size=1.0)
        lines.verts.ensure_lookup_table()
        for v in lines.verts[-8:]:
            v.co = B(x + v.co.x * 0.6, H["paint"] if v.co.z > 0 else H["road"] - 0.05, (w0 + w1) / 2 + v.co.y * (w1 - w0))
lines.verts.ensure_lookup_table()
finish("ParkingLines", lines, M["paint"])

# tiled walkway along the motel front and the pool deck (4 sides around the pool)
slab("Walkway", rrect(-140, 140, 30, 52, 2), H["tiles"], M["tiles"], 16)  # up to the canopy pad (z 50)
for name, r in (("PoolDeck_N", rect(-32, 32, 158, 165)), ("PoolDeck_S", rect(-32, 32, 185, 192)),
                ("PoolDeck_W", rect(-32, -17, 165, 185)), ("PoolDeck_E", rect(17, 32, 165, 185))):
    slab(name, r, H["tiles"], M["tiles"], 16)

# concrete pads under the Title Office (84, -5) and the Black Market trailer (-84, -5); porch deck at the trailer
slab("OfficePad", rrect(72, 96, -16, 6, 2), H["pad"], M["concrete"], 16)
slab("TrailerPad", rrect(-94, -74, -20, 10, 2), H["pad"], M["concrete"], 16)
slab("TrailerDeck", rect(-74, -62, -14, 4), H["deck"], M["wood"], 12)

# dirt paths: road -> trailer porch, road -> office, and round both wings to the pool
PATHS = [
    [(-10, -80), (-35, -70), (-55, -45), (-62, -20), (-66, -6)],
    [(10, -80), (35, -70), (60, -50), (80, -30), (84, -18)],
    [(-140, 34), (-152, 80), (-145, 140), (-90, 168), (-33, 175)],
    [(140, 34), (160, 80), (147, 140), (90, 168), (33, 175)],  # wide of the decor pole at x 145..154, z 62
]
for i, pts in enumerate(PATHS, 1):
    strip(f"DirtPath_{i}", pts, 8, H["dirt"], M["dirt"], 16)

# grass: a bed behind the pool deck (palms at (+-25, 193)) and rings round the other palms
slab("Grass_Pool", rrect(-44, 44, 192, 206, 6), H["grass"], M["grass"], 16)
for i, (u, w) in enumerate(((-110, -30), (110, -30), (-200, 20), (200, 20)), 1):
    slab(f"Grass_{i}", circle(u, w, 8), H["grass"], M["grass"], 16)

# ================================================================ export
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "motel_grounds.blend"))
bpy.ops.export_scene.fbx(filepath=os.path.join(HERE, "motel_grounds.fbx"), use_selection=False, object_types={"MESH"},
                         apply_unit_scale=True, path_mode="COPY", embed_textures=True)
print("EXPORTED", sum(1 for o in scene.objects if o.type == "MESH"), "objects")


# ================================================================ preview only: stand-ins for the buildings, light, camera
def block(name, u0, u1, w0, w1, h, color):
    slab("Preview_" + name, rect(u0, u1, w0, w1), h, mat("P_" + name, None, color, 0.8), 16)


leaves = mat("P_Leaves", None, (0.2, 0.6, 0.25))
block("WingWest", -126, -36, 88, 112, 24.4, (0.95, 0.62, 0.55))
block("WingEast", 36, 126, 88, 112, 24.4, (0.95, 0.62, 0.55))
block("Reception", -36, 36, 70, 132, 26, (0.98, 0.78, 0.6))
block("Canopy", -60, 60, 50, 70, 1.9, (0.95, 0.55, 0.3))
block("TitleOffice", 76, 92, -12, 2, 10.5, (0.27, 0.43, 0.78))
block("BlackMarket", -89, -79, -16, 6, 9.5, (0.18, 0.16, 0.2))
block("PoolEdge", -17, 17, 165, 185, 1.0, (0.94, 0.94, 0.92))
block("PoolWater", -15, 15, 167, 183, 1.05, (0.2, 0.75, 0.9))
for u, w in ((-25, 193), (25, 193), (-110, -30), (110, -30), (-200, 20), (200, 20)):
    block(f"Palm_{u}_{w}", u - 1, u + 1, w - 1, w + 1, 22, (0.45, 0.32, 0.2))
    slab(f"Preview_Leaves_{u}_{w}", circle(u, w, 8, 7), 23, leaves, 16, bottom=20.5)
slab("Preview_Desert", rrect(-1200, 1200, -1200, 1200, 10), 0.0, M["sand"], 32)

world = bpy.data.worlds.new("Sky")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.55, 0.75, 1.0, 1)
world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.9
scene.world = world
sun_data = bpy.data.lights.new("Sun", "SUN")
sun_data.energy = 4.0
sun_data.angle = math.radians(3)
sun = bpy.data.objects.new("Sun", sun_data)
sun.rotation_euler = (math.radians(50), 0, math.radians(35))
scene.collection.objects.link(sun)
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
scene.collection.objects.link(cam)
scene.camera = cam
scene.render.resolution_x, scene.render.resolution_y = 1600, 900
try:
    scene.render.engine = "BLENDER_EEVEE"
except TypeError:
    scene.render.engine = "BLENDER_EEVEE_NEXT"
scene.view_settings.view_transform = "Standard"


def shot(fname, pos, target, lens=28):
    cam.location = B(*pos)
    cam.rotation_euler = (B(*target) - cam.location).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = lens
    cam.data.clip_end = 2000
    scene.render.filepath = os.path.join(PREVIEW, fname)
    bpy.ops.render.render(write_still=True)
    print("SHOT", fname)


SHOTS = {
    "overview": lambda: shot("motel_grounds_overview.png", (140, 170, -330), (0, 0, 10), lens=26),
    "parking": lambda: shot("motel_grounds_parking.png", (10, 22, -95), (-55, 2, -5), lens=26),
    "office": lambda: shot("motel_grounds_office.png", (40, 16, -60), (84, 2, -5), lens=28),
    "pool": lambda: shot("motel_grounds_pool.png", (70, 40, 260), (0, 0, 175), lens=26),
}
only = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
for k, fn in SHOTS.items():
    if not only or k in only:
        fn()
print("DONE")
