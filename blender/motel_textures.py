# Puts high-quality PBR textures (Poly Haven, CC0, in textures/pbr/) on the motel interior.
# Run after motel.py:  blender --background --python motel_textures.py
# Reads motel.blend, writes motel_pbr.blend, motel_pbr.fbx and preview renders of room 104.
import bpy, math, os
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
PBR = os.path.join(HERE, "..", "textures", "pbr")
S = 0.28
bpy.ops.wm.open_mainfile(filepath=os.path.join(HERE, "motel.blend"))
scene = bpy.context.scene

# material name in motel.py -> (Poly Haven set, tint multiplier, studs per repeat)
SETS = {
    "Perete_Crem": ("painted_plaster_wall", (1.45, 1.30, 1.08), 10),
    "Tavan_Alb": ("ceiling_interior", (1.0, 1.0, 1.0), 10),
    "Mocheta": ("dirty_carpet", (0.8, 1.15, 1.2), 8),
    "Lemn_Inchis": ("lacquered_cherry_wood", (1.6, 1.3, 1.05), 8),
    "Lemn_Deschis": ("lacquered_cherry_wood", (2.6, 2.2, 1.8), 8),
    "Traversa_Pat": ("quatrefoil_jacquard_fabric", (1.1, 0.9, 1.0), 4),
    "Draperie": ("quatrefoil_jacquard_fabric", (1.6, 1.4, 0.9), 4),
    "Tapiterie": ("quatrefoil_jacquard_fabric", (0.8, 1.3, 1.4), 4),
    "Gresie_Baie": ("floor_tiles_02", (1.0, 1.0, 1.0), 6),
}


def img(name, noncolor):
    i = bpy.data.images.load(os.path.join(PBR, name), check_existing=True)
    if noncolor:
        i.colorspace_settings.name = "Non-Color"
    return i


for mname, (set_id, tint, tile) in SETS.items():
    m = bpy.data.materials.get(mname)
    if not m:
        continue
    nt = m.node_tree
    for n in list(nt.nodes):
        if n.type == "TEX_IMAGE":
            nt.nodes.remove(n)
    b = nt.nodes["Principled BSDF"]
    # motel.py UVs repeat every m["tile"] studs; rescale to this set's repeat size
    old = m.get("tile", 8.0) or 8.0
    uvm = nt.nodes.new("ShaderNodeMapping")
    uvm.inputs["Scale"].default_value = (old / tile, old / tile, 1)
    tc = nt.nodes.new("ShaderNodeTexCoord")
    nt.links.new(tc.outputs["UV"], uvm.inputs["Vector"])
    diff = nt.nodes.new("ShaderNodeTexImage"); diff.image = img(f"{set_id}_diff.jpg", False)
    rough = nt.nodes.new("ShaderNodeTexImage"); rough.image = img(f"{set_id}_rough.jpg", True)
    nor = nt.nodes.new("ShaderNodeTexImage"); nor.image = img(f"{set_id}_nor.jpg", True)
    for t in (diff, rough, nor):
        nt.links.new(uvm.outputs["Vector"], t.inputs["Vector"])
    mix = nt.nodes.new("ShaderNodeMix"); mix.data_type = "RGBA"; mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = 1.0
    mix.inputs["B"].default_value = (*tint, 1)
    nt.links.new(diff.outputs["Color"], mix.inputs["A"])
    nt.links.new(mix.outputs["Result"], b.inputs["Base Color"])
    nt.links.new(rough.outputs["Color"], b.inputs["Roughness"])
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(nor.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])

# ---------------------------------------------------------------- imported bed (assets/bed.blend) in every room
import bmesh
BED = os.path.join(HERE, "assets", "bed.blend")
BED_MATS = {"bed frame": "Lemn_Inchis", "Circle": "Lemn_Inchis", "blanket": "Pilota", "matress": "Lenjerie", "pillow": "Lenjerie"}
BED_TRIS = {"bed frame": 600, "Circle": 600, "blanket": 2600, "matress": 500, "pillow": 1200}
with bpy.data.libraries.load(BED, link=False) as (src, dst):
    dst.objects = [n for n in src.objects if n in BED_MATS]
dg = bpy.context.evaluated_depsgraph_get()


def bake(o):
    dg.update()
    me = bpy.data.meshes.new_from_object(o.evaluated_get(dg))
    o.modifiers.clear()
    o.data = me


parts = []
for o in dst.objects:
    scene.collection.objects.link(o)
    for md in list(o.modifiers):
        if md.type == "COLLISION":
            o.modifiers.remove(md)
    if o.name == "blanket":  # thin out the cloth before it gets thickness
        d = o.modifiers.new("Dec", "DECIMATE"); d.ratio = BED_TRIS["blanket"] / 161312
        while o.modifiers.find("Dec") > 0:
            with bpy.context.temp_override(object=o):
                bpy.ops.object.modifier_move_up(modifier="Dec")
    bake(o)
    tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
    if o.name != "blanket" and tris > BED_TRIS[o.name]:
        d = o.modifiers.new("Dec", "DECIMATE"); d.ratio = BED_TRIS[o.name] / tris
        bake(o)
    o.data.materials.clear()
    o.data.materials.append(bpy.data.materials[BED_MATS[o.name]])
    o.data.transform(o.matrix_world); o.matrix_world.identity()
    parts.append(o)

# one mesh, head end towards +x, bottom centre at the origin, sized in studs
bed = parts[0]
with bpy.context.temp_override(active_object=bed, selected_editable_objects=parts, object=bed):
    bpy.ops.object.join()
bed.name = "Pat_Model"
me = bed.data
pil = [v.co for p in me.polygons if me.materials[p.material_index].name == "Lenjerie" for v in [me.vertices[p.vertices[0]]]]
vs = [v.co for v in me.vertices]
lo = Vector([min(v[i] for v in vs) for i in range(3)]); hi = Vector([max(v[i] for v in vs) for i in range(3)])
mid = (lo + hi) / 2
head = 1 if sum(v.x for v in pil) / len(pil) > mid.x else -1
from mathutils import Matrix
L, Wd, H = 7.6, 5.8, 1.0  # target length/width in studs, height scale factor
sx, sy = L / (hi.x - lo.x), Wd / (hi.y - lo.y)
sz = (sx + sy) / 2 * H
me.transform(Matrix.Translation(-Vector((mid.x, mid.y, lo.z))))
me.transform(Matrix.Diagonal((sx * head, sy * head, sz, 1)))  # studs; mirror both x,y = 180 deg turn
me.transform(Matrix.Translation((-L / 2, 0, 0)))  # head end at x = 0
# box UVs in studs like motel.py
bm = bmesh.new(); bm.from_mesh(me)
uvl = bm.loops.layers.uv.verify()
for f in bm.faces:
    t = me.materials[f.material_index].get("tile", 8.0) or 8.0
    n = f.normal; ax = max(range(3), key=lambda i: abs(n[i]))
    a, b = [(1, 2), (0, 2), (0, 1)][ax]
    for l in f.loops:
        l[uvl].uv = (l.vert.co[a] / t, l.vert.co[b] / t)
bm.to_mesh(me); bm.free()
me.transform(Matrix.Diagonal((S, S, S, 1)))
bed_tris = sum(len(p.vertices) - 2 for p in me.polygons)

# remove the old box bed from every room and drop in an instance of the model
WOOD, SOFT = {"Lemn_Inchis"}, {"Lenjerie", "Pilota", "Traversa_Pat"}
n_beds = 0
for ob in [o for o in bpy.data.objects if o.type == "MESH" and "_Camera" in o.name]:
    m2 = ob.data
    bl = [ob.matrix_world @ m2.vertices[i].co for p in m2.polygons if m2.materials[p.material_index].name == "Pilota" for i in p.vertices]
    if not bl:
        continue
    bx = [v.x / S for v in bl]; byy = [v.y / S for v in bl]; bz = [v.z / S for v in bl]
    ix1, by0, by1, fl = max(bx) + 2.3, min(byy) + 0.2, max(byy) - 0.2, min(bz) - 1.5
    bxh = ix1 - 0.4
    bm = bmesh.new(); bm.from_mesh(m2)
    kill = []
    for f in bm.faces:
        c = (ob.matrix_world @ f.calc_center_median()) / S
        mn = m2.materials[f.material_index].name
        if (bxh - 7.6 < c.x < bxh - 0.01 and fl - 0.01 < c.z < fl + 3.75 and
                ((mn in WOOD and by0 - 0.15 < c.y < by1 + 0.15) or (mn in SOFT and by0 - 0.35 < c.y < by1 + 0.35))):
            kill.append(f)
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bm.to_mesh(m2); bm.free()
    inst = bpy.data.objects.new(f"{ob.name}_Pat", me)
    inst.location = Vector((bxh, (by0 + by1) / 2, fl)) * S
    scene.collection.objects.link(inst)
    n_beds += 1
scene.collection.objects.unlink(bed)
print(f"BED tris={bed_tris} beds={n_beds}")

from mathutils import Matrix
# ---------------------------------------------------------------- user props (assets/*): CRT TV, lamps, table, bathroom door, blind
A = os.path.join(HERE, "assets")


def newmat(name, col, rough=0.5, metal=0.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*col, 1); b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal; m.diffuse_color = (*col, 1)
    return m


def load(path, keep=lambda n: True, budget=None, matfn=lambda o, m: m):
    before = set(bpy.data.objects)
    if path.lower().endswith(".obj"):
        bpy.ops.wm.obj_import(filepath=path)
    else:
        bpy.ops.import_scene.fbx(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    parts = []
    for o in new:
        if o.type == "MESH" and keep(o.name):
            mw = o.matrix_world.copy()
            o.parent = None
            o.data = o.data.copy(); o.data.transform(mw); o.matrix_world.identity()
            for i, m in enumerate(o.data.materials):
                o.data.materials[i] = matfn(o.name, m)
            parts.append(o)
    for o in new:
        if o not in parts:
            bpy.data.objects.remove(o)
    # textures that point at the author's own disk: use a copy next to the model, else drop the node
    for o in parts:
        for m in o.data.materials:
            if not m or not m.use_nodes:
                continue
            for n in list(m.node_tree.nodes):
                if n.type == "TEX_IMAGE" and n.image and not os.path.exists(bpy.path.abspath(n.image.filepath)):
                    alt = os.path.join(os.path.dirname(path), os.path.basename(n.image.filepath.replace("\\", "/")))
                    if os.path.exists(alt):
                        n.image.filepath = alt; n.image.reload()
                    else:
                        m.node_tree.nodes.remove(n)
    with bpy.context.temp_override(active_object=parts[0], selected_editable_objects=parts, object=parts[0]):
        bpy.ops.object.join()
    o = parts[0]
    tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
    if budget and tris > budget:
        d = o.modifiers.new("Dec", "DECIMATE"); d.ratio = budget / tris
        bake(o)
    return o


def turn(me, deg):
    me.transform(Matrix.Rotation(math.radians(deg), 4, "Z"))


def fit(me, axis, size, scale_s=True):
    """uniform scale so extent on axis == size (studs); origin at bottom centre"""
    vs = [v.co for v in me.vertices]
    lo = Vector([min(v[i] for v in vs) for i in range(3)]); hi = Vector([max(v[i] for v in vs) for i in range(3)])
    s = size / (hi - lo)[axis]
    me.transform(Matrix.Translation(-Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))))
    me.transform(Matrix.Diagonal((s, s, s, 1)))
    return (hi - lo) * s


def boxuv(me):
    bm = bmesh.new(); bm.from_mesh(me)
    uvl = bm.loops.layers.uv.verify()
    for f in bm.faces:
        mm = me.materials[f.material_index] if f.material_index < len(me.materials) else None
        t = (mm.get("tile", 8.0) if mm else 8.0) or 8.0
        ax = max(range(3), key=lambda i: abs(f.normal[i]))
        a, b = [(1, 2), (0, 2), (0, 1)][ax]
        for l in f.loops:
            l[uvl].uv = (l.vert.co[a] / t, l.vert.co[b] / t)
    bm.to_mesh(me); bm.free()


def finish(o, name, uv=False):
    o.name = name
    if uv:
        boxuv(o.data)
    o.data.transform(Matrix.Diagonal((S, S, S, 1)))
    scene.collection.objects.unlink(o)
    return o.data


def facing(me, test):
    n = Vector()
    for p in me.polygons:
        if test(me.materials[p.material_index].name):
            n += p.normal * p.area
    return math.degrees(math.atan2(n.y, n.x))


M = bpy.data.materials
# CRT TV, screen towards +x, 2.0 studs wide
o = load(os.path.join(A, "tv", "TV.obj"), matfn=lambda on, m: m)
for m in o.data.materials:
    m.name = "TV_" + m.name
    if "Tela" in m.name:
        m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.03, 0.035, 0.035, 1)
        m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.08
turn(o.data, -facing(o.data, lambda n: "Tela" in n))
tv_dim = fit(o.data, 1, 2.6)
tv = finish(o, "TV_Model")
# table lamp, 2.4 studs tall
shade = M["Abajur"]
o = load(os.path.join(A, "lampa", "Polyester Masa Lambası-Free3D.obj"), keep=lambda n: n.startswith(("Polyester", "Şapka")),
         budget=1800, matfn=lambda on, m: shade if on.startswith("Şapka") else M["Portelan"])
fit(o.data, 2, 2.4)
lamp = finish(o, "Veioza_Model")
# rectangular side table, long side along x
o = load(os.path.join(A, "masa", "table.obj"))
tm = o.data.materials[0]; tm.name = "Masa_Lemn"
if not any(n.type == "TEX_IMAGE" for n in tm.node_tree.nodes):
    t = tm.node_tree.nodes.new("ShaderNodeTexImage")
    t.image = bpy.data.images.load(os.path.join(A, "masa", "table_color.jpg"))
    tm.node_tree.links.new(t.outputs["Color"], tm.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
dims = [o.dimensions.x, o.dimensions.y]
if dims[1] > dims[0]:
    turn(o.data, 90)
vs = [v.co for v in o.data.vertices]
ex = [max(v[i] for v in vs) - min(v[i] for v in vs) for i in range(3)]
o.data.transform(Matrix.Diagonal((3.4 / ex[0], 2.0 / ex[1], 2.45 / ex[2], 1)))
fit(o.data, 2, 2.45)
table = finish(o, "Masa_Model")
# bathroom door leaf (no frame): thin along x, 2.7 wide along y
o = load(os.path.join(A, "usa_baie", "Door_Component_BI3.obj"), keep=lambda n: n.startswith(("Plane.001", "Circle")))
for m in o.data.materials:
    m.name = "UsaBaie_" + m.name
vs = [v.co for v in o.data.vertices]
ex = [max(v[i] for v in vs) - min(v[i] for v in vs) for i in range(2)]
if ex[1] > ex[0]:
    pass
else:
    turn(o.data, 90)
fit(o.data, 2, 7.45)
door = finish(o, "UsaBaie_Model")
# roller blind, thin along y, 5.6 wide x 3.2 tall
blind_m = newmat("Jaluzea", (0.86, 0.84, 0.78), rough=1.0); blind_m["tile"] = 4.0
plast = newmat("Plastic_Alb", (0.9, 0.9, 0.88), rough=0.35); plast["tile"] = 4.0
o = load(os.path.join(A, "jaluzea", "clic duo.FBX"), budget=1500,
         matfn=lambda on, m: blind_m if ("rulon" in on or "f00" in on) else plast)
vs = [v.co for v in o.data.vertices]
ex = [max(v[i] for v in vs) - min(v[i] for v in vs) for i in range(3)]
if ex[0] < ex[1]:
    turn(o.data, 90); ex[0], ex[1] = ex[1], ex[0]
o.data.transform(Matrix.Diagonal((5.6 / ex[0], 1 / ex[1] * 0.25, 3.2 / ex[2], 1)))
fit(o.data, 0, 5.6)
blind = finish(o, "Jaluzea_Model", uv=True)


def carve(ob, mats, test):
    m2 = ob.data
    bm = bmesh.new(); bm.from_mesh(m2)
    kill = [f for f in bm.faces if m2.materials[f.material_index].name in mats
            and test((ob.matrix_world @ f.calc_center_median()) / S)]
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bm.to_mesh(m2); bm.free()
    return len(kill)


def put(me, name, x, y, z, rot=0):
    inst = bpy.data.objects.new(name, me)
    inst.location = Vector((x, y, z)) * S
    inst.rotation_euler = (0, 0, math.radians(rot))
    scene.collection.objects.link(inst)


n_rooms = 0
for ob in [o for o in bpy.data.objects if o.type == "MESH" and o.name.endswith(tuple("0123456789")) and "_Camera" in o.name]:
    pat = bpy.data.objects.get(ob.name + "_Pat")
    if not pat:
        continue
    ix1 = pat.location.x / S + 0.4; fl = pat.location.z / S; my = pat.location.y / S
    by0, by1 = my - 2.9, my + 2.9
    x0 = min((ob.matrix_world @ v.co).x for v in ob.data.vertices) / S
    ix0 = x0 + 0.3
    BY = 16.0
    # TV: old flat TV + stand off the dresser, CRT on top, back against the wall
    carve(ob, {"Metal_Negru"}, lambda c: x0 - 0.1 < c.x < x0 + 2.2 and 7.5 < c.y < 13.2 and fl + 2.95 < c.z < fl + 6.5)
    carve(ob, {"Negru_Lucios"}, lambda c: x0 - 0.1 < c.x < x0 + 2.2 and 7.5 < c.y < 13.2 and fl + 3.12 < c.z < fl + 6.5)
    put(tv, ob.name + "_TV", ix0 + 0.1 + tv_dim.x / 2, 10.3, fl + 3.0)
    # lamps on the nightstands
    for ny0, ny1 in ((by0 - 1.9, by0 - 0.3), (by1 + 0.3, by1 + 1.9)):
        carve(ob, {"Portelan", "Abajur"}, lambda c: ix1 - 1.8 < c.x < ix1 and ny0 < c.y < ny1 and fl + 2.05 < c.z < fl + 4.6)
        put(lamp, ob.name + "_Veioza", ix1 - 0.95, (ny0 + ny1) / 2, fl + 2.1)
    # round table -> rectangular table
    carve(ob, {"Lemn_Inchis", "Lemn_Deschis", "Metal_Negru"}, lambda c: (c.x - x0 - 10.2) ** 2 + (c.y - 3.2) ** 2 < 1.15 ** 2 and fl - 0.01 < c.z < fl + 2.55)
    put(table, ob.name + "_Masa", x0 + 10.2, 3.2, fl)
    # bathroom door leaf
    carve(ob, {"Vopsea_Alba", "Crom"}, lambda c: x0 + 2.7 < c.x < x0 + 3.5 and BY - 2.8 < c.y < BY - 0.15 and fl < c.z < fl + 7.6)
    put(door, ob.name + "_UsaBaie", x0 + 3.1, BY - 1.4, fl + 0.05)
    # roller blind, half down, inside the window
    put(blind, ob.name + "_Jaluzea", x0 + 11.1, 0.8 + 0.25, fl + 8.35 - 3.2)
    n_rooms += 1
print(f"PROPS rooms={n_rooms} tv={len(tv.polygons)} lamp={len(lamp.polygons)} table={len(table.polygons)} door={len(door.polygons)} blind={len(blind.polygons)}")

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "motel_pbr.blend"))
bpy.ops.export_scene.fbx(filepath=os.path.join(HERE, "motel_pbr.fbx"), object_types={"MESH"},
                         apply_unit_scale=True, path_mode="COPY", embed_textures=True)

# ---------------------------------------------------------------- preview of room 104
room = bpy.data.objects["F1_Camera104"]
xs = [(room.matrix_world @ v.co).x / S for v in room.data.vertices]
rx = min(xs)  # left edge of the room (studs)
scene.render.engine = "BLENDER_EEVEE"
scene.eevee.taa_render_samples = 64
try:
    scene.eevee.use_raytracing = True
except Exception:
    pass
scene.render.resolution_x, scene.render.resolution_y = 1280, 800
try:
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
except Exception:
    pass
world = bpy.data.worlds.new("Cer"); world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.55, 0.70, 0.95, 1)
scene.world = world
sun = bpy.data.objects.new("Soare", bpy.data.lights.new("Soare", "SUN"))
sun.data.energy = 4.0
sun.rotation_euler = (math.radians(55), 0, math.radians(-25))
scene.collection.objects.link(sun)
for pos, e in (((rx + 7.5, 8, 9.5), 30), ((rx + 13.5, 5, 4.5), 6), ((rx + 13.5, 13, 4.5), 6), ((rx + 4, 20, 9), 12)):
    lt = bpy.data.objects.new("Bec", bpy.data.lights.new("Bec", "POINT"))
    lt.data.energy = e
    lt.data.color = (1.0, 0.82, 0.6)
    lt.location = Vector(pos) * S
    scene.collection.objects.link(lt)
cam = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
scene.collection.objects.link(cam)
scene.camera = cam


def shot(fname, pos, target, lens, exposure):
    cam.location = Vector(pos) * S
    cam.rotation_euler = (Vector(target) * S - cam.location).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = lens
    scene.view_settings.exposure = exposure
    scene.render.filepath = os.path.join(HERE, fname)
    bpy.ops.render.render(write_still=True)


shot("pbr_interior.png", (rx + 3.6, 14.6, 7.2), (rx + 11.5, 3.5, 2.6), 16, -1.0)
shot("pbr_interior2.png", (rx + 13.8, 2.2, 7.0), (rx + 2.0, 11.0, 3.0), 16, -1.0)
shot("pbr_baie.png", (rx + 6.6, 17.2, 7.6), (rx + 1.8, 22.0, 1.5), 14, -1.2)
shot("pbr_detaliu_pat.png", (rx + 8.0, 5.0, 4.5), (rx + 12.5, 9.0, 2.0), 24, -1.0)
print("DONE")
