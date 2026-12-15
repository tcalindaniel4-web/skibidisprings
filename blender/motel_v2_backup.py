# Triple T Motel - realistic two-floor roadside motel with furnished rooms.
# Run:  blender --background --python motel.py
# Output (next to this file): motel.blend, motel.fbx, motel_*.png previews.
#
# Room wing: 12 rooms per floor (180 x 24 studs, 2 floors of 12). Reception hall attached at the west end
# (84 x 56 studs, 20 high) with an open floor and 4 marked shop areas (ZonaShop_1..4).
# Everything is modelled in studs and written in metres (1 stud = 0.28 m).
# Front of the building = -Y in Blender (doors, balcony). Ground floor rooms 101-112, upper 201-212.
import bpy, bmesh, math, os
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
TEX = os.path.join(HERE, "..", "textures", "final")
S = 0.28  # metres per stud

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

# ---------------------------------------------------------------- materials
MATS = {}


def mat(name, color, img=None, tile=8.0, rough=0.8, metal=0.0, emit=0.0, glass=False):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.diffuse_color = (*color, 1)
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if img:
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(os.path.join(TEX, img), check_existing=True)
        nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
    if emit:
        b.inputs["Emission Color"].default_value = (*color, 1)
        b.inputs["Emission Strength"].default_value = emit
    if glass:
        b.inputs["Transmission Weight"].default_value = 1.0
        b.inputs["Roughness"].default_value = 0.05
        m.diffuse_color = (*color, 0.35)
    m["tile"] = tile  # studs per texture repeat; 0 = stretch the image over each face
    MATS[name] = m
    return m


stucco = mat("Stucco_Roz", (0.96, 0.72, 0.70), "stucco_pink.png", tile=14)
trim = mat("Vopsea_Alba", (0.93, 0.92, 0.88), rough=0.6)
teal = mat("Metal_Turcoaz", (0.10, 0.55, 0.58), rough=0.4, metal=0.6)
paint = mat("Perete_Crem", (0.80, 0.70, 0.56), rough=0.9)
ceiling = mat("Tavan_Alb", (0.95, 0.95, 0.93), rough=0.9)
carpet = mat("Mocheta", (0.16, 0.30, 0.34), rough=1.0)
tiles = mat("Gresie_Baie", (0.85, 0.92, 0.95), "pool_tiles.png", tile=6, rough=0.3)
concrete = mat("Beton", (0.72, 0.70, 0.67), "cracked_concrete.png", tile=14)
gravel = mat("Acoperis_Pietris", (0.6, 0.58, 0.55), "roof_gravel.png", tile=16)
door_m = mat("Usa_Vopsita", (0.78, 0.30, 0.38), rough=0.45)
wood = mat("Lemn", (0.55, 0.38, 0.24), "wood_planks.png", tile=6, rough=0.6)
sheet = mat("Cearsaf", (0.95, 0.95, 0.95), rough=1.0)
blanket = mat("Patura", (0.75, 0.25, 0.35), rough=1.0)
curtain = mat("Draperie", (0.85, 0.65, 0.35), rough=1.0)
fabric = mat("Tapiterie", (0.25, 0.45, 0.50), rough=1.0)
black = mat("Negru_Lucios", (0.03, 0.03, 0.035), rough=0.2)
porcelain = mat("Portelan", (0.97, 0.97, 0.97), rough=0.15)
enamel = mat("Email_Cada", (0.80, 0.84, 0.86), rough=0.1)
chrome = mat("Crom", (0.85, 0.85, 0.85), rough=0.1, metal=1.0)
mirror = mat("Oglinda", (0.9, 0.95, 1.0), rough=0.0, metal=1.0)
glass = mat("Geam", (0.55, 0.75, 0.85), glass=True)
lamp_warm = mat("Lumina_Calda", (1.0, 0.82, 0.55), emit=4.0)
art = mat("Tablou", (0.95, 0.55, 0.30), "billboard_ad.png", tile=0)
vend = mat("Automat_Rosu", (0.80, 0.10, 0.12), rough=0.4)
vend_glow = mat("Automat_Lumina", (0.55, 0.85, 1.0), emit=3.0)

DIRS = {"+x": Vector((1, 0, 0)), "-x": Vector((-1, 0, 0)), "+y": Vector((0, 1, 0)),
        "-y": Vector((0, -1, 0)), "+z": Vector((0, 0, 1)), "-z": Vector((0, 0, -1))}

# ---------------------------------------------------------------- geometry
OBJS = []  # (object, group)


def rbox(name, size, M, m, group, faces=None):
    """Box of `size` (studs) placed by world matrix M (studs). faces: {'+y': material} per side."""
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    slots = [m] + [fm for fm in (faces or {}).values() if fm is not m]
    for f in bm.faces:
        n = f.normal
        f.material_index = 0
        for d, fm in (faces or {}).items():
            if n.dot(DIRS[d]) > 0.9:
                f.material_index = slots.index(fm)
    for v in bm.verts:
        v.co = (M @ Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))) * S
    # world-space box UVs, tiled by each face's material (or stretched when tile == 0)
    uv = bm.loops.layers.uv.verify()
    bm.normal_update()
    for f in bm.faces:
        tile = slots[f.material_index].get("tile", 8.0)
        n = f.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        pick = [(1, 2), (0, 2), (0, 1)][ax]
        pts = [(l.vert.co[pick[0]] / S, l.vert.co[pick[1]] / S) for l in f.loops]
        if tile:
            for l, (u, v) in zip(f.loops, pts):
                l[uv].uv = (u / tile, v / tile)
        else:
            us, vs = [p[0] for p in pts], [p[1] for p in pts]
            u0, u1, v0, v1 = min(us), max(us), min(vs), max(vs)
            flip = (ax == 0 and n[0] < 0) or (ax == 1 and n[1] > 0)
            for l, (u, v) in zip(f.loops, pts):
                uu = (u - u0) / max(u1 - u0, 1e-6)
                l[uv].uv = (1 - uu if flip else uu, (v - v0) / max(v1 - v0, 1e-6))
    bm.to_mesh(me)
    bm.free()
    for s in slots:
        me.materials.append(s)
    o = bpy.data.objects.new(name, me)
    scene.collection.objects.link(o)
    OBJS.append((o, group))
    return o


def box(name, x0, x1, y0, y1, z0, z1, m, group, faces=None):
    if x1 - x0 <= 0.01 or y1 - y0 <= 0.01 or z1 - z0 <= 0.01:
        return None
    c = Vector(((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2))
    return rbox(name, (x1 - x0, y1 - y0, z1 - z0), Matrix.Translation(c), m, group, faces)


def text(body, loc, size, m, group):
    bpy.ops.object.text_add(location=(loc[0] * S, loc[1] * S, loc[2] * S), rotation=(math.radians(90), 0, 0))
    t = bpy.context.object
    t.data.body = body
    t.data.size = size * S
    t.data.extrude = 0.05 * S
    t.data.align_x = "CENTER"
    t.data.align_y = "CENTER"
    t.data.materials.append(m)
    bpy.ops.object.convert(target="MESH")
    OBJS.append((t, group))
    return t


# ---------------------------------------------------------------- building
ROOMS = 12  # rooms per floor
W, D, FH = ROOMS * 15, 24, 12  # length, depth, floor height
RW = W / ROOMS  # 15 studs per room
X0 = -W / 2
WALL, PART = 0.8, 0.6  # exterior / partition wall thickness
TOP = 2 * FH + 0.4  # top of the upper floor walls (24.4)

for f in range(2):
    zA = f * FH
    zB = zA + FH + (0.4 if f == 1 else 0)
    ft = zA + 0.4  # finished floor
    ceil = zA + FH - 0.8 if f == 0 else TOP - 1.2
    F = f"F{f + 1}"
    # slab under this floor (the ground floor sits on a foundation)
    box(f"{F}_Slab", X0, -X0, WALL, D - WALL, zA - (0.6 if f == 0 else 0.8), ft, concrete, f"{F}_Slab",
        faces={"-z": ceiling})
    # end walls
    for side in (-1, 1):
        x = side * W / 2
        box(f"{F}_EndWall", min(x, x - side * WALL), max(x, x - side * WALL), 0, D, zA - (0.6 if f == 0 else 0), zB,
            stucco, f"{F}_Shell", faces={("+x" if side < 0 else "-x"): paint})

    for i in range(ROOMS):
        num = f"{f + 1}{i + 1:02d}"
        G = f"{F}_Camera{num}"
        x0 = X0 + i * RW
        x1 = x0 + RW
        ix0 = x0 + (WALL if i == 0 else PART / 2)  # inside faces of the room
        ix1 = x1 - (WALL if i == ROOMS - 1 else PART / 2)
        d0, d1 = x0 + 2.0, x0 + 6.5  # door opening
        w0, w1 = x0 + 8.5, x0 + 13.5  # window opening
        dz, wz0, wz1 = ft + 8.0, ft + 3.2, ft + 8.0
        fz0 = zA - (0.6 if f == 0 else 0)
        front = {"+y": paint}
        # --- front facade around the door and the window
        for a, b in ((x0, d0), (d1, w0), (w1, x1)):
            box(f"{G}_Fatada", a, b, 0, WALL, fz0, zB, stucco, G, front)
        box(f"{G}_Fatada", d0, d1, 0, WALL, dz, zB, stucco, G, front)
        box(f"{G}_Fatada", w0, w1, 0, WALL, wz1, zB, stucco, G, front)
        box(f"{G}_Fatada", w0, w1, 0, WALL, fz0, wz0, stucco, G, front)
        # door frame, window frame, glass, sill
        box(f"{G}_TocUsa", d0 - 0.3, d0, -0.15, WALL, ft, dz + 0.3, trim, G)
        box(f"{G}_TocUsa", d1, d1 + 0.3, -0.15, WALL, ft, dz + 0.3, trim, G)
        box(f"{G}_TocUsa", d0 - 0.3, d1 + 0.3, -0.15, WALL, dz, dz + 0.3, trim, G)
        for (a, b, c, e) in ((w0, w1, wz0, wz0 + 0.3), (w0, w1, wz1 - 0.3, wz1), (w0, w0 + 0.3, wz0, wz1),
                             (w1 - 0.3, w1, wz0, wz1), ((w0 + w1) / 2 - 0.12, (w0 + w1) / 2 + 0.12, wz0, wz1)):
            box(f"{G}_TocGeam", a, b, 0.25, 0.55, c, e, trim, G)
        box(f"{G}_Geam", w0, w1, 0.38, 0.42, wz0, wz1, glass, f"{F}_Geamuri")
        box(f"{G}_Pervaz", w0 - 0.4, w1 + 0.4, -0.5, 0.3, wz0 - 0.3, wz0, trim, G)
        # door: open 70 degrees into the room, hinge on the left (separate object, ready to script)
        dw, dh = d1 - d0 - 0.2, 7.8
        hinge = Vector((d0 + 0.1, WALL - 0.1, ft))
        M = Matrix.Translation(hinge) @ Matrix.Rotation(math.radians(70), 4, "Z") @ Matrix.Translation((dw / 2, 0.12, dh / 2))
        rbox(f"Usa_{num}", (dw, 0.25, dh), M, door_m, f"{F}_Usa{num}", faces={"+x": door_m, "-x": door_m, "+z": trim, "-z": trim})
        Mh = Matrix.Translation(hinge) @ Matrix.Rotation(math.radians(70), 4, "Z") @ Matrix.Translation((dw - 0.5, -0.25, 3.6))
        rbox(f"Clanta_{num}", (0.25, 0.4, 0.25), Mh, chrome, f"{F}_Usa{num}")
        Mp = Matrix.Translation(hinge) @ Matrix.Rotation(math.radians(70), 4, "Z") @ Matrix.Translation((dw / 2, -0.05, 6.0))
        rbox(f"Vizor_{num}", (0.3, 0.12, 0.3), Mp, chrome, f"{F}_Usa{num}")
        Mk = Matrix.Translation(hinge) @ Matrix.Rotation(math.radians(70), 4, "Z") @ Matrix.Translation((dw / 2, -0.04, 0.6))
        rbox(f"Placa_{num}", (dw - 0.4, 0.08, 1.0), Mk, chrome, f"{F}_Usa{num}")
        # outside: room number, wall light
        text(num, (d0 + (d1 - d0) / 2, -0.2, dz + 1.3), 1.4, black, G)
        box(f"{G}_Aplica", d1 + 0.6, d1 + 1.3, -0.5, 0, ft + 6.2, ft + 7.2, lamp_warm, G)
        # --- back wall with a small bathroom window
        back = {"-y": paint}
        bw0, bw1, bz0, bz1 = x0 + 2.0, x0 + 5.0, ft + 6.0, ft + 8.5
        box(f"{G}_Spate", x0, bw0, D - WALL, D, fz0, zB, stucco, G, back)
        box(f"{G}_Spate", bw1, x1, D - WALL, D, fz0, zB, stucco, G, back)
        box(f"{G}_Spate", bw0, bw1, D - WALL, D, fz0, bz0, stucco, G, back)
        box(f"{G}_Spate", bw0, bw1, D - WALL, D, bz1, zB, stucco, G, back)
        box(f"{G}_GeamBaie", bw0, bw1, D - 0.42, D - 0.38, bz0, bz1, glass, f"{F}_Geamuri")
        # --- partition to the next room
        if i < ROOMS - 1:
            box(f"{G}_Perete", x1 - PART / 2, x1 + PART / 2, WALL, D - WALL, ft, ceil, paint, G)
        # --- floors: carpet in the bedroom, tiles in the bathroom
        BY = 16.0  # bathroom wall (y)
        box(f"{G}_Mocheta", ix0, ix1, WALL, BY, ft, ft + 0.05, carpet, G)
        box(f"{G}_Gresie", ix0, x0 + 7.6, BY, D - WALL, ft, ft + 0.05, tiles, G)
        box(f"{G}_Gresie", x0 + 7.6, ix1, BY, D - WALL, ft, ft + 0.05, carpet, G)
        fl = ft + 0.05
        # --- bathroom walls (door opening 3..5.8)
        bx1 = x0 + 7.6
        box(f"{G}_PereteBaie", ix0, x0 + 3.0, BY, BY + 0.5, fl, ceil, paint, G)
        box(f"{G}_PereteBaie", x0 + 5.8, bx1, BY, BY + 0.5, fl, ceil, paint, G)
        box(f"{G}_PereteBaie", x0 + 3.0, x0 + 5.8, BY, BY + 0.5, fl + 7.5, ceil, paint, G)
        box(f"{G}_PereteBaie", bx1 - 0.5, bx1, BY + 0.5, D - WALL, fl, ceil, paint, G)
        # closet niche next to the bathroom: rail and shelf
        box(f"{G}_Bara", bx1 + 0.4, ix1 - 0.4, 19.0, 19.2, fl + 6.6, fl + 6.8, chrome, G)
        box(f"{G}_Raft", bx1, ix1, 17.5, D - WALL, fl + 7.4, fl + 7.6, wood, G)
        # --- bedroom furniture
        by0, by1 = 6.2, 11.8  # bed width (y)
        box(f"{G}_PatCadru", ix1 - 7.6, ix1 - 0.3, by0, by1, fl, fl + 1.3, wood, G)
        box(f"{G}_Saltea", ix1 - 7.5, ix1 - 0.3, by0 + 0.1, by1 - 0.1, fl + 1.3, fl + 2.3, sheet, G)
        box(f"{G}_Patura", ix1 - 7.7, ix1 - 2.2, by0 - 0.1, by1 + 0.1, fl + 1.1, fl + 2.5, blanket, G)
        for py0, py1 in ((by0 + 0.4, 8.8), (9.2, by1 - 0.4)):
            box(f"{G}_Perna", ix1 - 1.9, ix1 - 0.5, py0, py1, fl + 2.3, fl + 3.0, sheet, G)
        box(f"{G}_Tablie", ix1 - 0.3, ix1, by0 - 0.3, by1 + 0.3, fl, fl + 4.8, wood, G)
        box(f"{G}_Tablou", ix1 - 0.08, ix1, 7.4, 10.6, fl + 5.6, fl + 7.8, art, G)
        for ny0, ny1 in ((4.3, 5.9), (12.1, 13.7)):
            box(f"{G}_Noptiera", ix1 - 1.7, ix1, ny0, ny1, fl, fl + 2.2, wood, G)
            cy = (ny0 + ny1) / 2
            box(f"{G}_Veioza", ix1 - 1.1, ix1 - 0.6, cy - 0.25, cy + 0.25, fl + 2.2, fl + 3.2, chrome, G)
            box(f"{G}_Abajur", ix1 - 1.45, ix1 - 0.25, cy - 0.6, cy + 0.6, fl + 3.2, fl + 4.1, lamp_warm, G)
        box(f"{G}_Comoda", ix0, ix0 + 1.9, 7.4, 13.4, fl, fl + 3.0, wood, G)
        box(f"{G}_TVStand", ix0 + 0.6, ix0 + 1.0, 9.9, 10.9, fl + 3.0, fl + 3.5, black, G)
        box(f"{G}_TV", ix0 + 0.7, ix0 + 0.95, 8.2, 12.6, fl + 3.5, fl + 6.0, black, G)
        box(f"{G}_AerConditionat", w0 + 1.0, w1 - 1.0, WALL, WALL + 1.3, fl, fl + 2.4, trim, G)
        box(f"{G}_Grila", w0 + 1.2, w1 - 1.2, WALL + 1.3, WALL + 1.35, fl + 1.4, fl + 2.2, black, G)
        for cx0, cx1 in ((w0 - 1.2, w0 + 0.6), (w1 - 0.6, w1 + 1.2)):
            box(f"{G}_Draperie", cx0, cx1, WALL + 0.1, WALL + 0.5, wz0 - 0.6, wz1 + 0.6, curtain, G)
        box(f"{G}_Galerie", w0 - 1.4, w1 + 1.4, WALL + 0.2, WALL + 0.4, wz1 + 0.6, wz1 + 0.8, chrome, G)
        # armchair + small table by the window
        ax0 = x0 + 7.0
        box(f"{G}_Fotoliu", ax0, ax0 + 2.2, 2.6, 4.8, fl, fl + 1.6, fabric, G)
        box(f"{G}_Fotoliu", ax0, ax0 + 2.2, 2.6, 3.1, fl + 1.6, fl + 3.6, fabric, G)
        box(f"{G}_Masuta", ax0 + 2.6, ax0 + 3.8, 3.0, 4.2, fl, fl + 2.0, wood, G)
        box(f"{G}_Lustra", x0 + 6.5, x0 + 8.5, 7.0, 9.0, ceil - 0.3, ceil, lamp_warm, G)
        # --- bathroom fixtures
        box(f"{G}_Cada", ix0, bx1 - 0.5, D - WALL - 2.6, D - WALL, fl, fl + 1.8, porcelain, G)
        box(f"{G}_CadaInterior", ix0 + 0.3, bx1 - 0.8, D - WALL - 2.3, D - WALL - 0.3, fl + 1.2, fl + 1.81, enamel, G)
        box(f"{G}_BaraDus", ix0, bx1 - 0.5, D - WALL - 2.5, D - WALL - 2.4, fl + 7.0, fl + 7.15, chrome, G)
        box(f"{G}_PerdeaDus", ix0 + 0.2, ix0 + 3.0, D - WALL - 2.6, D - WALL - 2.4, fl + 2.0, fl + 7.0, sheet, G)
        box(f"{G}_Rezervor", ix0, ix0 + 0.8, 17.4, 19.0, fl + 1.6, fl + 3.2, porcelain, G)
        box(f"{G}_Toaleta", ix0, ix0 + 2.4, 17.7, 18.7, fl, fl + 1.5, porcelain, G)
        box(f"{G}_Lavoar", bx1 - 2.0, bx1 - 0.5, 16.9, 19.6, fl, fl + 2.7, wood, G)
        box(f"{G}_Blat", bx1 - 2.1, bx1 - 0.5, 16.8, 19.7, fl + 2.7, fl + 2.9, porcelain, G)
        box(f"{G}_Robinet", bx1 - 0.9, bx1 - 0.6, 18.1, 18.4, fl + 2.9, fl + 3.4, chrome, G)
        box(f"{G}_Oglinda", bx1 - 0.58, bx1 - 0.5, 17.0, 19.5, fl + 4.0, fl + 6.6, mirror, G)

# ---------------------------------------------------------------- walkways, balcony, roof, stairs
box("F1_Alee", X0, -X0 + 8, -8, 0, -0.6, 0.4, concrete, "F1_Alee")
box("F2_Balcon", X0, -X0 + 7, -7.5, 0, FH - 0.8, FH + 0.4, concrete, "F2_Balcon", faces={"-z": ceiling})
box("F2_PalierScara", -X0, -X0 + 7, 0, 4, FH - 0.8, FH + 0.4, concrete, "F2_Balcon", faces={"-z": ceiling})
for k in range(ROOMS + 1):
    x = X0 + k * RW
    box("Stalp", x - 0.35, x + 0.35, -7.6, -6.9, 0.4, TOP, trim, "Stalpi")
box("Stalp", -X0 + 6.65, -X0 + 7.35, -7.6, -6.9, 0.4, TOP, trim, "Stalpi")
# railing along the balcony: top rail, bottom rail, balusters
rz = FH + 0.4
box("F2_Balustrada", X0, -X0 + 7, -7.45, -7.15, rz + 3.3, rz + 3.6, teal, "F2_Balustrada")
box("F2_Balustrada", X0, -X0 + 7, -7.4, -7.2, rz + 0.5, rz + 0.7, teal, "F2_Balustrada")
x = X0 + 0.6
while x < -X0 + 7:
    box("F2_Balustrada", x - 0.08, x + 0.08, -7.38, -7.22, rz + 0.7, rz + 3.3, teal, "F2_Balustrada")
    x += 1.0
# roof: slab with overhang over the balcony, white soffit, teal fascia, AC units
box("Acoperis", X0 - 1, -X0 + 8, -8.6, D + 0.6, TOP, TOP + 0.8, gravel, "Acoperis", faces={"-z": ceiling})
box("Atic", X0 - 1, -X0 + 8, -8.9, -8.6, TOP - 0.4, TOP + 1.6, teal, "Acoperis")
box("Atic", X0 - 1, -X0 + 8, D + 0.6, D + 0.9, TOP - 0.4, TOP + 1.6, teal, "Acoperis")
for x in range(int(X0) + 12, int(-X0) - 10, 34):
    box("AC_Acoperis", x, x + 5, 8, 13, TOP + 0.8, TOP + 3.6, trim, "Acoperis")
    box("AC_Grila", x + 0.5, x + 4.5, 7.95, 8.0, TOP + 1.2, TOP + 3.2, black, "Acoperis")
# stairs from the ground to the upper walkway, outside the east end
SX0, SX1 = -X0 + 1.0, -X0 + 6.5
steps = 15
rise = FH / steps
run = 1.45
for s in range(steps):
    y1 = -8 - s * run
    box("Treapta", SX0, SX1, y1 - run, y1, 0.4 + s * rise, 0.4 + (s + 1) * rise, concrete, "Scara")
L = math.hypot(steps * run, FH)
ang = math.atan2(FH, steps * run)
for x in (SX0 + 0.1, SX1 - 0.1):
    mid = Vector((x, -8 - steps * run / 2, 0.4 + FH / 2 + 3.2))
    M = Matrix.Translation(mid) @ Matrix.Rotation(-ang, 4, "X")
    rbox("ManaCurenta", (0.25, L, 0.25), M, teal, "Scara")
    for s in range(0, steps + 1, 3):
        y = -8 - s * run
        box("StalpScara", x - 0.1, x + 0.1, y - 0.1, y + 0.1, 0.4 + s * rise, 0.4 + s * rise + 3.2, teal, "Scara")
# ice + vending machines on the ground walkway, against the east end wall
box("Automat", -X0 + 0.0, -X0 + 2.6, 2.0, 5.5, 0.4, 7.4, vend, "F1_Automate", faces={"+x": vend_glow})
box("MasinaGheata", -X0 + 0.0, -X0 + 2.8, 6.5, 10.5, 0.4, 6.0, trim, "F1_Automate")
ice = text("ICE", (-X0 + 2.85, 8.5, 4.6), 1.3, teal, "F1_Automate")
ice.rotation_euler = (math.radians(90), 0, math.radians(90))

# ---------------------------------------------------------------- reception hall (west end)
# Big single-storey hall: glass storefront + canopy at the front, reception desk, lounge,
# and an open floor with 4 marked shop areas (ZonaShop_1..4) along the back wall.
terrazzo = mat("Pardoseala_Receptie", (0.86, 0.83, 0.78), "sidewalk.png", tile=10, rough=0.35)
shop_pad = mat("Zona_Shop", (0.30, 0.62, 0.66), rough=0.5)
leather = mat("Piele_Canapea", (0.55, 0.30, 0.20), rough=0.6)
rug = mat("Covor", (0.70, 0.35, 0.40), rough=1.0)
leaf = mat("Frunze", (0.20, 0.50, 0.25), rough=0.8)
pot = mat("Ghiveci", (0.85, 0.55, 0.35), rough=0.7)
neon_pink = mat("Neon_Roz", (1.0, 0.25, 0.65), emit=6.0)
panel_light = mat("Panou_Lumina", (1.0, 0.97, 0.90), emit=5.0)


def blob(name, c, r, m, group):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=r * S)
    for v in bm.verts:
        v.co += Vector(c) * S
    bm.to_mesh(me)
    bm.free()
    me.materials.append(m)
    o = bpy.data.objects.new(name, me)
    scene.collection.objects.link(o)
    OBJS.append((o, group))


def plant(x, y, group):
    box("Ghiveci", x - 1, x + 1, y - 1, y + 1, 0.4, 2.4, pot, group)
    for dx, dy, dz, r in ((0, 0, 4.5, 1.8), (0.8, 0.4, 3.4, 1.3), (-0.7, -0.5, 5.6, 1.2)):
        blob("Planta", (x + dx, y + dy, dz), r, leaf, group)


LX0, LX1 = X0 - 84, X0  # -174 .. -90
LY0, LY1 = -14, 42
LH = 20.4  # top of the walls
LW = 1.0
RS = "Receptie_Structura"
inside_n = {"+y": paint}
# floor and roof
box("Receptie_Podea", LX0, LX1, LY0, LY1, -0.6, 0.4, terrazzo, RS)
box("Receptie_Acoperis", LX0 - 1, LX1, LY0 - 1, LY1 + 1, LH, LH + 1.0, gravel, "Receptie_Acoperis", faces={"-z": ceiling})
box("Receptie_Atic", LX0 - 1, LX1, LY0 - 1.3, LY0 - 1, LH - 0.6, LH + 2.6, teal, "Receptie_Acoperis")
box("Receptie_Atic", LX0 - 1.3, LX0 - 1, LY0 - 1.3, LY1 + 1, LH - 0.6, LH + 2.6, teal, "Receptie_Acoperis")
# back wall (solid) and west wall with three tall windows
box("Receptie_PereteSpate", LX0, LX1, LY1 - LW, LY1, -0.6, LH, stucco, RS, faces={"-y": paint})
wx = [(LY0 + 8, LY0 + 18), (LY0 + 24, LY0 + 34), (LY0 + 40, LY0 + 50)]
prev = LY0
for a, b in wx:
    box("Receptie_PereteVest", LX0, LX0 + LW, prev, a, -0.6, LH, stucco, RS, faces={"+x": paint})
    box("Receptie_PereteVest", LX0, LX0 + LW, a, b, -0.6, 3.0, stucco, RS, faces={"+x": paint})
    box("Receptie_PereteVest", LX0, LX0 + LW, a, b, 13.0, LH, stucco, RS, faces={"+x": paint})
    box("Receptie_GeamVest", LX0 + 0.45, LX0 + 0.55, a, b, 3.0, 13.0, glass, "Receptie_Geamuri")
    for yy in (a, (a + b) / 2, b):
        box("Receptie_Montant", LX0 + 0.3, LX0 + 0.7, yy - 0.2, yy + 0.2, 3.0, 13.0, trim, RS)
    prev = b
box("Receptie_PereteVest", LX0, LX0 + LW, prev, LY1 - LW, -0.6, LH, stucco, RS, faces={"+x": paint})
# east wall (against the room wing) with a door onto the room walkway
box("Receptie_PereteEst", LX1 - LW, LX1, LY0, -7, -0.6, LH, stucco, RS, faces={"-x": paint})
box("Receptie_PereteEst", LX1 - LW, LX1, -1, LY1 - LW, -0.6, LH, stucco, RS, faces={"-x": paint})
box("Receptie_PereteEst", LX1 - LW, LX1, -7, -1, 9.4, LH, stucco, RS, faces={"-x": paint})
# front: glass storefront with an automatic sliding door in the middle
DX0, DX1 = (LX0 + LX1) / 2 - 5, (LX0 + LX1) / 2 + 5
box("Receptie_Fatada", LX0, LX0 + 2, LY0, LY0 + LW, -0.6, LH, stucco, RS, faces=inside_n)
box("Receptie_Fatada", LX1 - 2, LX1, LY0, LY0 + LW, -0.6, LH, stucco, RS, faces=inside_n)
box("Receptie_Fatada", LX0 + 2, LX1 - 2, LY0, LY0 + LW, 12.0, LH, stucco, RS, faces=inside_n)
for a, b in ((LX0 + 2, DX0), (DX1, LX1 - 2)):
    box("Receptie_Soclu", a, b, LY0, LY0 + LW, -0.6, 1.2, trim, RS)
    box("Receptie_Vitrina", a, b, LY0 + 0.45, LY0 + 0.55, 1.2, 12.0, glass, "Receptie_Geamuri")
    n = max(1, round((b - a) / 6))
    for k in range(n + 1):
        x = a + k * (b - a) / n
        box("Receptie_Montant", x - 0.2, x + 0.2, LY0 + 0.2, LY0 + 0.8, 1.2, 12.0, chrome, RS)
    box("Receptie_Montant", a, b, LY0 + 0.2, LY0 + 0.8, 11.6, 12.0, chrome, RS)
box("Receptie_Transom", DX0, DX1, LY0 + 0.45, LY0 + 0.55, 9.4, 12.0, glass, "Receptie_Geamuri")
box("Receptie_TocUsa", DX0, DX1, LY0 + 0.2, LY0 + 0.8, 9.2, 9.6, chrome, RS)
# the two door leaves, slid open behind the glass (separate object, ready to script)
for a, b in ((DX0 - 5, DX0), (DX1, DX1 + 5)):
    box("Receptie_Usa", a, b, LY0 + 1.0, LY0 + 1.2, 0.4, 9.2, glass, "Receptie_Usi")
    box("Receptie_UsaRama", a, b, LY0 + 0.95, LY0 + 1.25, 0.4, 0.8, chrome, "Receptie_Usi")
    box("Receptie_UsaRama", a, b, LY0 + 0.95, LY0 + 1.25, 8.8, 9.2, chrome, "Receptie_Usi")
box("Receptie_Pres", DX0, DX1, LY0 + 1.5, LY0 + 6.5, 0.4, 0.45, black, RS)
# canopy over the entrance (drive-up) with two posts, and signs
CX0, CX1 = DX0 - 10, DX1 + 10
box("Receptie_Copertina", CX0, CX1, LY0 - 18, LY0, 13.0, 14.0, trim, "Receptie_Acoperis", faces={"-z": ceiling})
box("Receptie_CopertinaBand", CX0, CX1, LY0 - 18.3, LY0 - 18, 12.6, 14.6, teal, "Receptie_Acoperis")
for x in (CX0 + 1, CX1 - 1):
    box("Receptie_StalpCopertina", x - 0.6, x + 0.6, LY0 - 17.4, LY0 - 16.2, 0.4, 13.0, stucco, RS)
box("Receptie_Rampa", CX0, CX1, LY0 - 18, LY0, -0.6, 0.4, concrete, RS)
text("TRIPLE T MOTEL", ((LX0 + LX1) / 2, LY0 - 0.15, 15.3), 3.4, neon_pink, RS)
text("RECEPȚIE", ((LX0 + LX1) / 2, LY0 - 18.45, 13.6), 1.5, black, RS)
# ceiling light panels
for x in range(int(LX0) + 8, int(LX1) - 4, 12):
    for y in range(LY0 + 6, LY1 - 4, 12):
        box("Receptie_Panou", x - 2, x + 2, y - 2, y + 2, LH - 0.15, LH, panel_light, "Receptie_AcoperisLumini")
# two columns
for x in (LX0 + 28, LX0 + 56):
    box("Receptie_Coloana", x - 0.9, x + 0.9, 15.1, 16.9, 0.4, LH, trim, RS)
# reception desk (east side, facing the entrance) with key cabinet and sign
RM = "Receptie_Mobilier"
KX0, KX1 = LX1 - 26, LX1 - 6
box("Birou_Fata", KX0, KX1, 2.0, 3.6, 0.4, 4.2, wood, RM)
box("Birou_Retur", KX1 - 1.6, KX1, 3.6, 11.0, 0.4, 4.2, wood, RM)
box("Birou_Blat", KX0 - 0.5, KX1 + 0.5, 1.6, 4.0, 4.2, 4.5, porcelain, RM)
box("Birou_Blat", KX1 - 2.0, KX1 + 0.5, 4.0, 11.4, 4.2, 4.5, porcelain, RM)
box("Birou_Interior", KX0, KX1 - 1.6, 3.6, 4.6, 0.4, 3.0, wood, RM)
box("Monitor", KX0 + 5, KX0 + 7.6, 3.4, 3.6, 4.9, 6.6, black, RM)
box("Monitor_Picior", KX0 + 6.1, KX0 + 6.5, 3.6, 4.0, 4.5, 4.9, black, RM)
box("Clopotel", KX0 + 12, KX0 + 12.8, 2.4, 3.2, 4.5, 5.0, chrome, RM)
box("Dulap_Chei", KX0, KX1 - 2, 12.6, 14.0, 0.4, 9.0, wood, RM)
for c in range(10):
    for r in range(3):
        cx = KX0 + 1.2 + c * 1.6
        box("Cutie_Cheie", cx, cx + 1.1, 12.5, 12.6, 5.0 + r * 1.3, 6.0 + r * 1.3, black, RM)
text("RECEPȚIE", ((KX0 + KX1 - 2) / 2, 12.4, 10.6), 1.6, neon_pink, RM)
box("Scaun_Receptie", KX0 + 8, KX0 + 10, 6.5, 8.5, 0.4, 3.0, black, RM)
# lounge (west front corner): rug, two sofas facing each other, coffee table, plants
LXc, LYc = LX0 + 14, LY0 + 12
box("Covor_Lounge", LXc - 10, LXc + 10, LYc - 7, LYc + 7, 0.4, 0.5, rug, RM)
for side in (-1, 1):
    y = LYc + side * 5.0
    box("Canapea", LXc - 6, LXc + 6, y - 1.5, y + 1.5, 0.5, 2.2, leather, RM)
    yb = y + side * 1.0
    box("Canapea_Spatar", LXc - 6, LXc + 6, min(yb, yb + side * 1.0), max(yb, yb + side * 1.0), 2.2, 4.4, leather, RM)
    for xa in (LXc - 6.8, LXc + 6.0):
        box("Canapea_Brat", xa, xa + 0.8, y - 1.5, y + 1.5, 0.5, 3.2, leather, RM)
box("Masuta_Cafea", LXc - 3, LXc + 3, LYc - 1.5, LYc + 1.5, 0.5, 1.9, wood, RM)
box("Revista", LXc - 1, LXc + 0.6, LYc - 0.6, LYc + 0.6, 1.9, 2.0, blanket, RM)
for x, y in ((LX0 + 3, LY0 + 3), (LX0 + 3, LY0 + 21), (DX0 - 3, LY0 + 4), (DX1 + 3, LY0 + 4), (LX1 - 4, LY1 - 4)):
    plant(x, y, RM)
# water cooler + luggage cart near the desk
box("Dozator", KX0 - 6, KX0 - 4, 11.5, 13.5, 0.4, 5.6, trim, RM)
box("Dozator_Bidon", KX0 - 5.7, KX0 - 4.3, 11.8, 13.2, 5.6, 7.6, glass, RM)
box("Carucior_Baza", KX0 - 12, KX0 - 7, 3.0, 6.0, 0.8, 1.3, chrome, RM)
for xx in (KX0 - 12, KX0 - 7.3):
    box("Carucior_Bara", xx, xx + 0.3, 4.3, 4.7, 1.3, 8.0, chrome, RM)
box("Carucior_Sus", KX0 - 12, KX0 - 7, 4.3, 4.7, 7.7, 8.0, chrome, RM)
box("Bagaj", KX0 - 11.5, KX0 - 8.5, 3.4, 5.6, 1.3, 4.5, blanket, RM)
# 4 shop areas along the back wall: floor pad + blank sign board (the shops go here)
SW, SG = 16.0, 3.0
sx = LX0 + (LX1 - LX0 - (4 * SW + 3 * SG)) / 2
for k in range(4):
    a = sx + k * (SW + SG)
    box(f"ZonaShop_{k + 1}", a, a + SW, LY1 - LW - 14, LY1 - LW, 0.4, 0.5, shop_pad, f"ZonaShop_{k + 1}")
    box(f"FirmaShop_{k + 1}", a + 1, a + SW - 1, LY1 - LW - 0.4, LY1 - LW, 10.5, 13.5, trim, f"FirmaShop_{k + 1}")
    box(f"FirmaShopRama_{k + 1}", a + 0.7, a + SW - 0.7, LY1 - LW - 0.3, LY1 - LW, 10.2, 13.8, teal, f"FirmaShop_{k + 1}")
    text(f"SHOP {k + 1}", (a + SW / 2, LY1 - LW - 0.5, 12.0), 1.4, black, f"FirmaShop_{k + 1}")

# ---------------------------------------------------------------- join per group (one object per room etc.)
groups = {}
for o, g in OBJS:
    groups.setdefault(g, []).append(o)
for g, objs in groups.items():
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    objs[0].name = g
    objs[0].data.name = g
bpy.ops.object.select_all(action="DESELECT")

tris = {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in scene.objects if o.type == "MESH"}
print("OBJECTS", len(tris), "TRIS", sum(tris.values()), "MAX", max(tris.items(), key=lambda kv: kv[1]))

# ---------------------------------------------------------------- export (before adding preview lights/camera)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "motel.blend"))
bpy.ops.export_scene.fbx(filepath=os.path.join(HERE, "motel.fbx"), use_selection=False, object_types={"MESH"},
                         apply_unit_scale=True, path_mode="COPY", embed_textures=True)

# ---------------------------------------------------------------- preview renders
scene.render.engine = "BLENDER_EEVEE"
scene.eevee.taa_render_samples = 48
try:
    scene.eevee.use_raytracing = True
except Exception:
    pass
scene.render.resolution_x, scene.render.resolution_y = 1280, 800
world = bpy.data.worlds.new("Cer")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.55, 0.70, 0.95, 1)
world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.9
scene.world = world
sun = bpy.data.objects.new("Soare", bpy.data.lights.new("Soare", "SUN"))
sun.data.energy = 4.0
sun.data.angle = math.radians(3)
sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(-35))
scene.collection.objects.link(sun)
ground = bpy.data.meshes.new("Desert")
bm = bmesh.new()
bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=400 * S)
bm.to_mesh(ground)
bm.free()
g_obj = bpy.data.objects.new("Desert", ground)
g_obj.location.z = -0.6 * S
ground.materials.append(mat("Nisip", (0.85, 0.72, 0.52)))
scene.collection.objects.link(g_obj)
# a warm light inside every room (only for the preview; in Roblox use PointLights)
for f in range(2):
    for i in range(ROOMS):
        lt = bpy.data.objects.new("Bec", bpy.data.lights.new("Bec", "POINT"))
        lt.data.energy = 25
        lt.data.use_shadow = False
        lt.data.color = (1.0, 0.85, 0.65)
        lt.location = Vector((X0 + i * RW + 7.5, 8, f * FH + 9)) * S
        scene.collection.objects.link(lt)

for x in range(int(LX0) + 10, int(LX1) - 4, 16):
    for y in range(LY0 + 8, LY1 - 4, 14):
        lt = bpy.data.objects.new("BecReceptie", bpy.data.lights.new("BecReceptie", "POINT"))
        lt.data.energy = 120
        lt.data.color = (1.0, 0.93, 0.82)
        lt.location = Vector((x, y, LH - 3)) * S
        scene.collection.objects.link(lt)

cam = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
scene.collection.objects.link(cam)
scene.camera = cam


try:
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
except Exception:
    pass


def shot(fname, pos, target, lens=28, hide=(), exposure=0.0):
    scene.view_settings.exposure = exposure
    cam.location = Vector(pos) * S
    cam.rotation_euler = (Vector(target) * S - cam.location).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = lens
    for o in scene.objects:
        o.hide_render = any(o.name.startswith(h) for h in hide)
    scene.render.filepath = os.path.join(HERE, fname)
    bpy.ops.render.render(write_still=True)


shot("motel_exterior.png", (40, -175, 50), (-40, 0, 8), lens=26)
shot("motel_receptie.png", ((LX0 + LX1) / 2 - 4, LY0 + 2.5, 9.0), ((LX0 + LX1) / 2 + 2, LY1, 3.0), lens=14, exposure=-0.8)
shot("motel_receptie2.png", (LX1 - 3, LY1 - 3, 12.0), (LX0 + 12, LY0 + 6, 2.0), lens=14, exposure=-0.8)
rx = X0 + 3 * RW  # room 104
shot("motel_interior.png", (rx + 3.6, 14.6, 7.2), (rx + 11.5, 3.5, 2.6), lens=16, exposure=-1.0)
shot("motel_interior2.png", (rx + 13.8, 2.2, 7.0), (rx + 2.0, 11.0, 3.0), lens=16, exposure=-1.0)
shot("motel_baie.png", (rx + 6.6, 17.2, 7.6), (rx + 1.8, 22.0, 1.5), lens=14, exposure=-1.2)
shot("motel_sectiune.png", (-60, -150, 175), (-35, 8, 0), lens=24,
     hide=("F2_", "Acoperis", "Stalpi", "Receptie_Acoperis"))
print("DONE")
