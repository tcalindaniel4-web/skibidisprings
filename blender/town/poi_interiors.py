"""Walk-in interiors for the town map's places (Black Market, Tuning Shop, Brainrot Shop, Title Office, Entrance kiosk).

Usage (Blender 5.x, headless):
    blender -b <Place>.blend   --python-exit-code 1 -P poi_interiors.py -- place "<Place name>" <out.blend>
    blender -b Town-Map-v3.blend --python-exit-code 1 -P poi_interiors.py -- town <out.blend>

Both modes run the same builders on the place's objects (its own scene, or its "LOC - <Place>" collection in the town),
all in the place's local coordinates (front = -y). Design: docs/superpowers/specs/2026-12-19-poi-interiors-design.md.
"""
import bpy
import bmesh
import math
import os
import sys
from collections import defaultdict
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import fix_town_map as ftm  # noqa: E402

sc = bpy.context.scene
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
TOWN_COLL = {"Black Market": "LOC - Black Market", "Tuning Shop": "LOC - Tuning Shop",
             "Brainrot Shop": "LOC - Brainrot Shop", "Title Office": "LOC - Title Office",
             "Entrance": "LOC - Entrance"}
R90 = math.pi / 2


def log(*a):
    print("POI", *a, flush=True)


# ------------------------------------------------------------------ materials
PAL = {
    "wall dark": dict(rgb=(0.12, 0.115, 0.14), rough=0.8),
    "floor polished": dict(rgb=(0.07, 0.07, 0.08), rough=0.22),
    "ceiling": dict(rgb=(0.17, 0.17, 0.18), rough=0.9),
    "plaster": dict(rgb=(0.62, 0.6, 0.56), rough=0.85),
    "workshop wall": dict(rgb=(0.46, 0.5, 0.55), rough=0.8),
    "epoxy floor": dict(rgb=(0.2, 0.21, 0.23), rough=0.3),
    "oak floor": dict(rgb=(0.4, 0.27, 0.15), rough=0.45),
    "carpet": dict(rgb=(0.14, 0.17, 0.26), rough=1.0),
    "steel": dict(rgb=(0.6, 0.61, 0.63), rough=0.3, metal=0.9),
    "dark steel": dict(rgb=(0.05, 0.05, 0.06), rough=0.45, metal=0.6),
    "black": dict(rgb=(0.02, 0.02, 0.025), rough=0.5),
    "gunmetal": dict(rgb=(0.1, 0.1, 0.11), rough=0.35, metal=0.7),
    "wood": dict(rgb=(0.33, 0.19, 0.09), rough=0.55),
    "light wood": dict(rgb=(0.62, 0.45, 0.28), rough=0.6),
    "pegboard": dict(rgb=(0.09, 0.085, 0.1), rough=0.7),
    "glass": dict(rgb=(0.7, 0.85, 0.95), rough=0.05, alpha=0.15),
    "wire mesh": dict(rgb=(0.4, 0.4, 0.42), rough=0.4, metal=0.8, alpha=0.4),
    "white": dict(rgb=(0.85, 0.85, 0.83), rough=0.6),
    "paper": dict(rgb=(0.92, 0.9, 0.84), rough=0.9),
    "red": dict(rgb=(0.75, 0.05, 0.06), rough=0.45),
    "green": dict(rgb=(0.1, 0.55, 0.18), rough=0.5),
    "blue": dict(rgb=(0.08, 0.25, 0.75), rough=0.45),
    "purple": dict(rgb=(0.45, 0.1, 0.7), rough=0.45),
    "pink": dict(rgb=(0.95, 0.35, 0.6), rough=0.6),
    "teal": dict(rgb=(0.1, 0.55, 0.55), rough=0.6),
    "gold": dict(rgb=(1.0, 0.7, 0.2), rough=0.25, metal=1.0),
    "gold bright": dict(rgb=(1.0, 0.76, 0.28), rough=0.3, metal=0.5, emit=((1.0, 0.7, 0.25), 0.8)),
    "yellow": dict(rgb=(0.95, 0.75, 0.05), rough=0.5),
    "orange": dict(rgb=(0.95, 0.4, 0.05), rough=0.5),
    "olive": dict(rgb=(0.3, 0.33, 0.15), rough=0.6),
    "felt": dict(rgb=(0.35, 0.03, 0.06), rough=1.0),
    "blueprint": dict(rgb=(0.1, 0.3, 0.75), rough=0.8),
    "concrete": dict(rgb=(0.45, 0.45, 0.44), rough=0.95),
    "rubber": dict(rgb=(0.03, 0.03, 0.03), rough=0.85),
    "chrome": dict(rgb=(0.9, 0.9, 0.92), rough=0.12, metal=1.0),
    "bronze": dict(rgb=(0.55, 0.35, 0.18), rough=0.35, metal=0.9),
    "leather": dict(rgb=(0.05, 0.045, 0.045), rough=0.55),
    "fabric grey": dict(rgb=(0.3, 0.31, 0.33), rough=1.0),
    "fabric navy": dict(rgb=(0.06, 0.09, 0.2), rough=1.0),
    "shark blue": dict(rgb=(0.25, 0.45, 0.75), rough=0.8),
    "plant": dict(rgb=(0.1, 0.38, 0.12), rough=0.8),
    "neon purple": dict(rgb=(0.62, 0.12, 1.0), emit=((0.62, 0.12, 1.0), 14)),
    "neon red": dict(rgb=(1.0, 0.07, 0.16), emit=((1.0, 0.07, 0.16), 14)),
    "neon pink": dict(rgb=(1.0, 0.2, 0.6), emit=((1.0, 0.2, 0.6), 12)),
    "neon gold": dict(rgb=(1.0, 0.7, 0.2), emit=((1.0, 0.65, 0.2), 10)),
    "neon cyan": dict(rgb=(0.2, 0.9, 1.0), emit=((0.2, 0.9, 1.0), 10)),
    "light panel": dict(rgb=(1.0, 1.0, 1.0), emit=((1.0, 0.96, 0.9), 8)),
    "screen": dict(rgb=(0.1, 0.3, 0.5), emit=((0.35, 0.7, 1.0), 3)),
    "screen purple": dict(rgb=(0.3, 0.1, 0.5), emit=((0.6, 0.25, 1.0), 3)),
    "screen green": dict(rgb=(0.1, 0.5, 0.2), emit=((0.2, 1.0, 0.4), 3)),
    "screen pink": dict(rgb=(0.5, 0.1, 0.3), emit=((1.0, 0.3, 0.7), 3)),
    "red lens": dict(rgb=(1.0, 0.05, 0.05), emit=((1.0, 0.05, 0.05), 6)),
    "led green": dict(rgb=(0.1, 1.0, 0.3), emit=((0.1, 1.0, 0.3), 6)),
    "led blue": dict(rgb=(0.1, 0.4, 1.0), emit=((0.1, 0.4, 1.0), 6)),
    "led purple": dict(rgb=(0.6, 0.1, 1.0), emit=((0.6, 0.1, 1.0), 6)),
}


def P(key):
    """Interior palette material (created once, shared by every place in the file)."""
    name = "Interior " + key
    m = bpy.data.materials.get(name)
    if m is not None:
        return m
    spec = PAL[key]
    m = bpy.data.materials.new(name)
    try:
        m.use_nodes = True
    except Exception:
        pass
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*spec["rgb"], 1)
    b.inputs["Roughness"].default_value = spec.get("rough", 0.6)
    b.inputs["Metallic"].default_value = spec.get("metal", 0.0)
    if "emit" in spec:
        b.inputs["Emission Color"].default_value = (*spec["emit"][0], 1)
        b.inputs["Emission Strength"].default_value = spec["emit"][1]
    if "alpha" in spec:
        b.inputs["Alpha"].default_value = spec["alpha"]
    m.diffuse_color = (*spec["rgb"], spec.get("alpha", 1.0))
    return m


# ------------------------------------------------------------------ geometry
class Mesh:
    """Boxes, cylinders and blobs accumulated into one object. Materials are given as objects."""

    def __init__(self, name, coll):
        self.bm = bmesh.new()
        self.name, self.coll, self.mats = name, coll, []

    def mi(self, m):
        if isinstance(m, str):
            m = P(m)
        if m not in self.mats:
            self.mats.append(m)
        return self.mats.index(m)

    def box(self, x0, y0, z0, x1, y1, z1, m="white", face_m=None):
        x0, x1 = sorted((x0, x1))
        y0, y1 = sorted((y0, y1))
        z0, z1 = sorted((z0, z1))
        if min(x1 - x0, y1 - y0, z1 - z0) < 1e-4:
            return
        v = [self.bm.verts.new((x, y, z)) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)]
        faces = (((0, 1, 3, 2), (-1, 0, 0)), ((4, 6, 7, 5), (1, 0, 0)), ((0, 4, 5, 1), (0, -1, 0)),
                 ((2, 3, 7, 6), (0, 1, 0)), ((0, 2, 6, 4), (0, 0, -1)), ((1, 5, 7, 3), (0, 0, 1)))
        lo, hi = (x0, y0, z0), (x1, y1, z1)
        for idx, n in faces:
            f = self.bm.faces.new([v[i] for i in idx])
            if face_m:
                fc = Vector(((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2))
                for ax in range(3):
                    if n[ax]:
                        fc[ax] = lo[ax] if n[ax] < 0 else hi[ax]
                f.material_index = self.mi(face_m(Vector(n), fc))
            else:
                f.material_index = self.mi(m)

    def _tag(self, verts, m):
        i = self.mi(m)
        for f in {f for v in verts for f in v.link_faces}:
            f.material_index = i

    def cyl(self, c, r, h, axis="z", m="steel", seg=16, r2=None):
        rot = {"z": Matrix(), "x": Matrix.Rotation(R90, 4, "Y"), "y": Matrix.Rotation(R90, 4, "X")}[axis]
        res = bmesh.ops.create_cone(self.bm, cap_ends=True, cap_tris=False, segments=seg, radius1=r,
                                    radius2=r if r2 is None else r2, depth=h,
                                    matrix=Matrix.Translation(Vector(c)) @ rot)
        self._tag(res["verts"], m)

    def blob(self, c, r, m="white", scale=(1, 1, 1), sub=2):
        M = Matrix.Translation(Vector(c)) @ Matrix.Diagonal((*scale, 1))
        res = bmesh.ops.create_icosphere(self.bm, subdivisions=sub, radius=r, matrix=M)
        self._tag(res["verts"], m)

    def prism_yz(self, pts, x0, x1, m="white"):
        """Convex polygon in the YZ plane (y, z) extruded along X."""
        a = [self.bm.verts.new((x0, y, z)) for y, z in pts]
        b = [self.bm.verts.new((x1, y, z)) for y, z in pts]
        n = len(pts)
        i = self.mi(m)
        for f in [self.bm.faces.new(a), self.bm.faces.new(b[::-1])] + \
                 [self.bm.faces.new((a[k], a[(k + 1) % n], b[(k + 1) % n], b[k])) for k in range(n)]:
            f.material_index = i

    def finish(self, loc=(0, 0, 0), rot_z=0.0):
        if not self.bm.faces:
            self.bm.free()
            return None
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        me = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(me)
        self.bm.free()
        for m in self.mats:
            me.materials.append(m)
        o = bpy.data.objects.new(self.name, me)
        o.location = loc
        o.rotation_euler.z = rot_z
        self.coll.objects.link(o)
        return o


def item(name, coll, build, loc, rot_z=0.0, **kw):
    """One buyable (or one group of the same buyable) as its own object, built around its own origin, front = -y."""
    m = Mesh(name, coll)
    build(m, **kw)
    return m.finish(loc, rot_z)


FACE_FRONT = {"-y": 0.0, "+x": R90, "-x": -R90, "+y": math.pi}   # rot_z that turns an item's front (-y) to face that way


_FONT = []


def text(body, loc, size, facing, mat, coll, extrude=0.012):
    if not _FONT:
        _FONT.append(next((o.data.font for o in bpy.data.objects if o.type == "FONT" and o.data.font), None))
    cu = bpy.data.curves.new("Sign: " + body, "FONT")
    cu.body, cu.size, cu.extrude = body, size, extrude
    cu.align_x, cu.align_y = "CENTER", "CENTER"
    if _FONT[0]:
        cu.font = _FONT[0]
    o = bpy.data.objects.new("Sign: " + body, cu)
    o.location = loc
    o.rotation_euler = (R90, 0, FACE_FRONT[facing])
    o.data.materials.append(P(mat) if isinstance(mat, str) else mat)
    coll.objects.link(o)
    return o


def light(name, kind, loc, watts, coll, colr=(1.0, 0.95, 0.88), size=1.0, size_y=None, rot=(0, 0, 0), spot=None):
    ld = bpy.data.lights.new("Interior " + name, kind)
    ld.energy, ld.color = watts, colr
    if kind == "AREA":
        ld.shape = "RECTANGLE"
        ld.size, ld.size_y = size, size_y or size
    elif kind in ("POINT", "SPOT"):
        ld.shadow_soft_size = size
    if kind == "SPOT" and spot:
        ld.spot_size = spot
        ld.spot_blend = 0.4
    o = bpy.data.objects.new("Interior " + name, ld)
    o.location, o.rotation_euler = loc, rot
    coll.objects.link(o)
    return o


# ------------------------------------------------------------------ place access + edits
class Place:
    def __init__(self, key, root):
        self.key, self.root = key, root

    def objs(self):
        return list(self.root.all_objects)

    def find(self, *prefixes):
        return [o for o in self.root.all_objects if o.name.startswith(prefixes)]

    def one(self, prefix):
        hits = sorted(self.find(prefix), key=lambda o: o.name)
        if not hits:
            raise KeyError(f"{self.key}: no object {prefix!r}")
        return hits[0]

    def coll(self, label):
        name = f"{label} ({self.key})"
        c = bpy.data.collections.get(name)
        if c is None:
            c = bpy.data.collections.new(name)
            self.root.children.link(c)
        return c


def world_bbox(o):
    if o.type not in ("MESH", "CURVE", "FONT", "SURFACE", "META"):
        t = o.matrix_world.translation
        return t.copy(), t.copy()
    p = [o.matrix_world @ Vector(c) for c in o.bound_box]
    return (Vector((min(q.x for q in p), min(q.y for q in p), min(q.z for q in p))),
            Vector((max(q.x for q in p), max(q.y for q in p), max(q.z for q in p))))


def kill(objs):
    n = 0
    for o in list(objs):
        if o.name in bpy.data.objects:
            bpy.data.objects.remove(o, do_unlink=True)
            n += 1
    return n


def slide(objs, dx):
    for o in objs:
        o.matrix_world = Matrix.Translation((dx, 0, 0)) @ o.matrix_world


def swing(objs, hinge, angle):
    """Turn door parts about a vertical hinge line (doors open inward, +y)."""
    h = Vector(hinge)
    R = Matrix.Translation(h) @ Matrix.Rotation(angle, 4, "Z") @ Matrix.Translation(-h)
    for o in objs:
        o.matrix_world = R @ o.matrix_world


def _own_data(o):
    if o.data.users > 1:
        o.data = o.data.copy()


STRETCHED = []


def stretch(objs, cut, ext, axis=1, long=2.5, always=()):
    """Everything past `cut` on `axis` moves `ext`. Long parts that straddle the cut (decks, edging, fence runs) are
    stretched (their far vertices move); short ones (roof units, dishes) move whole if their middle is past the cut."""
    moved = stretched = 0
    for o in objs:
        a, b = world_bbox(o)
        rigid = (b[axis] - a[axis]) < long and not o.name.startswith(always)
        if a[axis] >= cut or (rigid and (a[axis] + b[axis]) / 2 >= cut):
            t = Vector((0, 0, 0))
            t[axis] = ext
            o.matrix_world = Matrix.Translation(t) @ o.matrix_world
            moved += 1
        elif b[axis] > cut and not rigid and o.type in ("MESH", "CURVE"):
            STRETCHED.append(o.name)
            _own_data(o)
            M = o.matrix_world
            Mi = M.inverted()

            def shift(co):
                w = M @ Vector(co[:3])
                if w[axis] > cut:
                    w[axis] += ext
                return Mi @ w
            if o.type == "MESH":
                for v in o.data.vertices:
                    v.co = shift(v.co)
            else:
                for sp in o.data.splines:
                    for p in sp.points:
                        p.co = (*shift(p.co), p.co[3])
                    for p in sp.bezier_points:
                        p.co, p.handle_left, p.handle_right = shift(p.co), shift(p.handle_left), shift(p.handle_right)
            o.data.update_tag()
            stretched += 1
    return moved, stretched


def detach_from_clock(place, rect, zmax):
    """Lights and glow materials inside the shop stay on all day: drop day_night drivers, restore base values,
    rename (lights) / give a private copy (materials) with the 'Interior ' prefix that day_night.py skips."""
    x0, y0, x1, y1 = rect
    n_l = n_m = 0
    for o in place.objs():
        a, b = world_bbox(o)
        c = (a + b) / 2
        if not (x0 <= c.x <= x1 and y0 <= c.y <= y1 and c.z <= zmax):
            continue
        if o.type == "LIGHT":
            ld = o.data
            if ld.animation_data:
                ld.driver_remove("energy")
            if "base_energy" in ld:
                ld.energy = ld["base_energy"]
            if not o.name.startswith("Interior"):
                o.name = "Interior " + o.name
            n_l += 1
        elif o.type in ("MESH", "FONT", "CURVE"):
            for slot in o.material_slots:
                m = slot.material
                if not m or m.name.startswith("Interior") or not m.node_tree:
                    continue
                nt = m.node_tree
                if not (nt.animation_data and nt.animation_data.drivers):
                    continue
                cp = bpy.data.materials.get("Interior " + m.name) or m.copy()
                if not cp.name.startswith("Interior"):
                    cp.name = "Interior " + m.name
                    for d in list(cp.node_tree.animation_data.drivers):
                        cp.node_tree.driver_remove(d.data_path, d.array_index)
                    for node in cp.node_tree.nodes:
                        key = f"base_emission_{node.name}"
                        if key in m:
                            sock = node.inputs["Emission Strength" if node.type == "BSDF_PRINCIPLED" else "Strength"]
                            sock.default_value = m[key]
                slot.material = cp
                n_m += 1
    log(place.key, "detached from the clock:", n_l, "lights,", n_m, "glow slots")


# ------------------------------------------------------------------ shared fixtures
def shelf_unit(m, x0, y0, x1, y1, levels, frame="dark steel", board="steel", back=None):
    """Free-standing or wall shelving: 4 uprights, a board at each level (z of the board's top).
    back: side that gets a back panel ("+y", "-y", "+x", "-x") or None."""
    t = 0.035
    top = max(levels) + 0.05
    z0 = min(levels) - 0.25
    for x in (x0, x1 - t):
        for y in (y0, y1 - t):
            m.box(x, y, z0, x + t, y + t, top, m=frame)
    for z in levels:
        m.box(x0 + 0.005, y0 + 0.005, z - 0.025, x1 - 0.005, y1 - 0.005, z, m=board)
    if back:
        side, mat = back
        t2 = 0.012
        box = {"+y": (x0, y1 - t2, x1, y1), "-y": (x0, y0, x1, y0 + t2),
               "+x": (x1 - t2, y0, x1, y1), "-x": (x0, y0, x0 + t2, y1)}[side]
        m.box(box[0], box[1], z0, box[2], box[3], top, m=mat)


def counter(m, x0, y0, x1, y1, h, z0, body="wood", top="dark steel", lip=0.03):
    m.box(x0 + lip, y0 + lip, z0, x1 - lip, y1 - lip, z0 + h - 0.04, m=body)
    m.box(x0, y0, z0 + h - 0.04, x1, y1, z0 + h, m=top)


def ceiling_fixture(fix, lights, name, x, y, cz, length=1.6, watts=90, axis="x", colr=(0.86, 0.92, 1.0)):
    hx, hy = (length / 2, 0.07) if axis == "x" else (0.07, length / 2)
    fix.box(x - hx - 0.03, y - hy - 0.03, cz - 0.03, x + hx + 0.03, y + hy + 0.03, cz, m="dark steel")
    fix.box(x - hx, y - hy, cz - 0.075, x + hx, y + hy, cz - 0.03, m="light panel")
    sx, sy = (length, 0.3) if axis == "x" else (0.3, length)
    light(name, "AREA", (x, y, cz - 0.09), watts, lights, colr=colr, size=sx, size_y=sy)


# ------------------------------------------------------------------ buyable items (front = -y, origin = base)
def gun(m, kind="AR", L=1.05):
    """Hangs on a wall at y=0 (the item's back), muzzle to -x. Origin at the gun's middle height."""
    y0, y1 = -0.11, -0.05
    x0 = -L / 2
    body, metal = ("gold bright", "black") if kind == "LEG" else ("gunmetal", "black")

    inset = {body: 0.0, metal: 0.004, "wood": 0.008}

    def b(a0, a1, z0, z1, mat=body):
        k = inset.get(mat, 0.006)
        m.box(x0 + a0 * L, y0 + k, z0, x0 + a1 * L, y1 - k, z1, m=mat)
    if kind in ("AR", "LEG"):
        b(0.0, 0.3, 0.02, 0.05, metal)
        b(0.25, 0.5, -0.02, 0.07)
        b(0.5, 0.75, -0.04, 0.08)
        b(0.52, 0.6, -0.22, -0.04, metal)
        b(0.66, 0.71, -0.17, -0.04, metal)
        b(0.75, 1.0, -0.06, 0.06)
        b(0.9, 1.0, -0.1, 0.07)
        b(0.5, 0.62, 0.08, 0.11, metal)
    elif kind == "SHOT":
        b(0.0, 0.55, 0.02, 0.055, metal)
        b(0.08, 0.5, -0.02, 0.02, metal)
        b(0.2, 0.38, -0.045, 0.045, "wood")
        b(0.55, 0.72, -0.04, 0.07)
        b(0.72, 0.86, -0.07, 0.05, "wood")
        b(0.86, 1.0, -0.1, 0.06, "wood")
    elif kind == "SMG":
        b(0.0, 0.18, 0.01, 0.04, metal)
        b(0.18, 0.78, -0.04, 0.07)
        b(0.36, 0.44, -0.27, -0.04, metal)
        b(0.6, 0.66, -0.17, -0.04, metal)
        b(0.78, 1.0, 0.0, 0.025, metal)
        b(0.96, 1.0, -0.08, 0.025, metal)
    elif kind == "SNIPER":
        b(0.0, 0.47, 0.015, 0.04, metal)
        b(0.45, 0.7, -0.04, 0.07)
        b(0.55, 0.6, -0.12, -0.04, metal)
        b(0.64, 0.68, -0.16, -0.04, metal)
        b(0.7, 1.0, -0.06, 0.05)
        b(0.88, 1.0, -0.12, 0.06)
        b(0.72, 0.84, 0.05, 0.09)
        m.cyl((x0 + 0.55 * L, (y0 + y1) / 2, 0.135), 0.035, 0.28 * L, axis="x", m="black", seg=10)
        b(0.5, 0.52, 0.07, 0.11, metal)
        b(0.6, 0.62, 0.07, 0.11, metal)
    # hooks into the wall + price tag
    for a in (0.3, 0.75):
        m.box(x0 + a * L - 0.015, y1, -0.05, x0 + a * L + 0.015, 0.0, -0.02, m="steel")
    m.box(-0.06, y1 - 0.005, -0.33, 0.06, 0.0, -0.27, m="paper")


def pistol(m):
    """Lying flat (in a case), muzzle to -x."""
    m.box(-0.11, -0.016, 0.0, 0.08, 0.016, 0.035, m="gunmetal")
    m.box(-0.1, -0.012, 0.035, 0.07, 0.012, 0.045, m="black")
    m.box(0.02, -0.13, 0.0, 0.075, 0.0, 0.03, m="black")
    m.box(-0.01, -0.06, 0.0, 0.03, -0.02, 0.012, m="black")


def ammo_boxes(m, n, w, colr, deep=0.28):
    """A row of n ammo boxes along x, width w each."""
    for i in range(n):
        x = -n * w / 2 + i * w
        m.box(x + 0.01, -deep, 0.0, x + w - 0.01, 0.0, 0.14, m=colr)
        m.box(x + 0.03, -deep - 0.003, 0.05, x + w - 0.03, -deep, 0.1, m="paper")


def vest(m, colr):
    """On a torso stand. Front -y."""
    m.box(-0.18, -0.18, 0.0, 0.18, 0.18, 0.03, m="dark steel")
    m.cyl((0, 0, 0.5), 0.02, 0.95, m="dark steel", seg=8)
    m.box(-0.2, -0.11, 0.95, 0.2, 0.11, 1.55, m="black")
    m.box(-0.23, -0.15, 1.0, 0.23, -0.11, 1.5, m=colr)
    m.box(-0.23, 0.11, 1.0, 0.23, 0.15, 1.5, m=colr)
    for x in (-0.18, 0.1):
        m.box(x, -0.15, 1.5, x + 0.08, 0.15, 1.6, m=colr)
    for x in (-0.15, 0.0):
        m.box(x, -0.165, 1.08, x + 0.12, -0.15, 1.24, m="olive" if colr != "olive" else "black")
    m.box(-0.08, -0.17, 1.33, 0.08, -0.15, 1.42, m="paper")


def medkit(m, n=3):
    for i in range(n):
        x = -n * 0.26 / 2 + i * 0.26
        m.box(x + 0.02, -0.2, 0.0, x + 0.24, 0.0, 0.16, m="red")
        m.box(x + 0.11, -0.205, 0.03, x + 0.15, -0.2, 0.13, m="white")
        m.box(x + 0.08, -0.205, 0.06, x + 0.18, -0.2, 0.1, m="white")


def bandages(m, n=5):
    for i in range(n):
        m.cyl((-n * 0.1 / 2 + i * 0.1 + 0.05, -0.1, 0.045), 0.04, 0.09, m="paper", seg=10)


def decoder(m, led):
    m.box(-0.09, -0.06, 0.0, 0.09, 0.0, 0.2, m="dark steel")
    m.box(-0.06, -0.065, 0.1, 0.06, -0.06, 0.17, m=led)
    m.box(-0.06, -0.065, 0.03, 0.06, -0.06, 0.07, m="black")
    m.cyl((0.06, -0.03, 0.26), 0.008, 0.12, m="black", seg=6)


def lockpicks(m):
    m.box(-0.14, -0.03, 0.0, 0.14, 0.0, 0.18, m="leather")
    for i in range(6):
        x = -0.11 + i * 0.044
        m.box(x, -0.04, 0.12, x + 0.012, -0.03, 0.3 - (i % 3) * 0.03, m="steel")


def drill(m):
    m.cyl((0.0, -0.06, 0.22), 0.045, 0.22, axis="x", m="orange", seg=12)
    m.box(0.02, -0.09, 0.02, 0.08, -0.03, 0.2, m="black")
    m.box(-0.01, -0.1, 0.0, 0.11, -0.02, 0.05, m="dark steel")
    m.cyl((-0.17, -0.06, 0.22), 0.008, 0.14, axis="x", m="steel", seg=6)


def big_key(m):
    m.cyl((0.0, -0.03, 0.32), 0.09, 0.03, axis="y", m="gold", seg=16)
    m.cyl((0.0, -0.03, 0.32), 0.045, 0.035, axis="y", m="pegboard", seg=12)
    m.box(-0.015, -0.045, 0.0, 0.015, -0.015, 0.23, m="gold")
    for z in (0.02, 0.08):
        m.box(0.015, -0.045, z, 0.07, -0.015, z + 0.04, m="gold")


def fuses(m, colr, n=4):
    for i in range(n):
        x = -n * 0.12 / 2 + i * 0.12 + 0.06
        m.cyl((x, -0.12, 0.05), 0.04, 0.1, axis="z", m="steel", seg=10)
        m.cyl((x, -0.12, 0.17), 0.04, 0.14, axis="z", m=colr, seg=10)
        m.cyl((x, -0.12, 0.27), 0.04, 0.06, axis="z", m="steel", seg=10)


def alarm(m, n=2):
    for i in range(n):
        x = -n * 0.3 / 2 + i * 0.3 + 0.15
        m.box(x - 0.1, -0.25, 0.0, x + 0.1, -0.05, 0.14, m="white")
        m.blob((x, -0.15, 0.15), 0.07, m="red lens", scale=(1, 1, 0.8), sub=1)


def laser_trap(m, n=2):
    for i in range(n):
        x = -n * 0.3 / 2 + i * 0.3 + 0.15
        m.box(x - 0.08, -0.25, 0.0, x + 0.08, -0.05, 0.2, m="dark steel")
        m.cyl((x, -0.26, 0.13), 0.03, 0.03, axis="y", m="red lens", seg=10)


def concrete_pallet(m):
    m.box(-0.5, -0.4, 0.0, 0.5, 0.4, 0.12, m="light wood")
    for i, (x, y) in enumerate([(-0.48, -0.38), (0.0, -0.38), (-0.48, 0.0), (0.0, 0.0)]):
        for k in range(3 - i % 2):
            m.box(x + 0.01, y + 0.01, 0.12 + k * 0.2, x + 0.47, y + 0.37, 0.12 + k * 0.2 + 0.19, m="concrete")


def blueprints(m):
    for i in range(5):
        m.cyl((-0.55 + i * 0.09, -0.15, 0.04), 0.035, 0.7, axis="y", m="blueprint", seg=10)
    m.box(-0.05, -0.32, 0.0, 0.55, 0.12, 0.004, m="blueprint")
    for k in range(4):
        m.box(0.0, -0.25 + k * 0.08, 0.004, 0.5, -0.244 + k * 0.08, 0.006, m="white")


def house_model(m):
    m.box(-0.18, -0.14, 0.0, 0.18, 0.14, 0.18, m="paper")
    m.prism_yz([(-0.16, 0.18), (0.16, 0.18), (0.0, 0.32)], -0.2, 0.2, m="red")
    m.box(-0.04, -0.145, 0.0, 0.04, -0.14, 0.11, m="wood")


def garage_model(m):
    m.box(-0.2, -0.15, 0.0, 0.2, 0.15, 0.16, m="concrete")
    m.box(-0.14, -0.155, 0.0, 0.14, -0.15, 0.12, m="steel")
    m.box(-0.22, -0.17, 0.16, 0.22, 0.17, 0.19, m="dark steel")


def grow_station(m):
    m.cyl((0, 0, 0.06), 0.1, 0.12, m="dark steel", seg=12)
    m.blob((0, 0, 0.2), 0.11, m="plant", sub=1)
    m.cyl((0, 0, 0.36), 0.12, 0.02, m="led green", seg=12)


def flask(m):
    m.cyl((0, 0, 0.08), 0.08, 0.16, m="glass", seg=12, r2=0.03)
    m.cyl((0, 0, 0.21), 0.025, 0.1, m="glass", seg=8)
    m.cyl((0, 0, 0.04), 0.07, 0.06, m="neon cyan", seg=12, r2=0.045)


def key_cabinet(m, colours):
    m.box(-0.9, -0.12, 0.0, 0.9, 0.0, 1.4, m="dark steel")
    m.box(-0.86, -0.125, 0.04, 0.86, -0.12, 1.36, m="pegboard")
    for i, c in enumerate(colours):
        x = -0.7 + (i % 5) * 0.35
        z = 1.05 - (i // 5) * 0.55
        m.box(x - 0.01, -0.17, z, x + 0.01, -0.125, z + 0.02, m="steel")
        m.box(x - 0.025, -0.16, z - 0.12, x + 0.025, -0.145, z - 0.01, m="black")
        m.box(x - 0.04, -0.165, z - 0.24, x + 0.04, -0.15, z - 0.13, m=c)


def flight_case(m, w, d, h):
    m.box(-w / 2, -d / 2, 0.0, w / 2, d / 2, h, m="black")
    for z in (0.03, h - 0.06):
        m.box(-w / 2 - 0.01, -d / 2 - 0.01, z, w / 2 + 0.01, d / 2 + 0.01, z + 0.03, m="steel")


# ================================================================== BLACK MARKET
def black_market(pl):
    X0, X1, Y0, OLD_BACK, EXT, T = -7.4, 10.6, 4.5, 10.2, 1.3, 0.25
    Y1 = OLD_BACK + EXT
    Z0, ZR = 0.17, 4.30
    LX, RX, FY, BY, FZ, CZ = X0 + T, X1 - T, Y0 + T, Y1 - T, 0.25, 4.12
    DX0, DX1, DZ = -1.1, 4.1, 3.1

    core = pl.find("Warehouse core")
    outer = core[0].active_material
    gone = core + pl.find("Shop floor", "Shop back wall", "Glass display counter", "Counter glass top", "Shelf board",
                          "Shelf goods box", "Wall shelving unit", "Neon poster", "Door centre mullion")
    log("Black Market: removed", kill(gone), "solid cores and old shop-window props")

    # 1.3 m deeper: back wall, roof edge, back fence and corner pillars move back; side runs stretch.
    ground = ("Site foundation", "Wet asphalt lot", "Paved slab", "Paver tiles", "Side planting bed", "Drain",
              "Night render surround", "Back-left", "Back-right", "Steel storage", "Locker", "Oil drum", "Drum",
              "Crate", "Wooden crate", "Rafter", "Lean-to", "Corrugated lean-to", "Back wall corrugation", "Red ")
    bx0, bx1 = X0 - 0.6, X1 + 0.4      # roof edge reaches 11.06; the back-right planter soil starts at 11.05
    moving = []
    for o in pl.objs():
        if o.name.startswith(ground) or o.type in ("CAMERA",):
            continue
        a, b = world_bbox(o)
        in_building = bx0 <= a.x < bx1      # starts over the building (not the lean-to next to it)
        if a.y >= OLD_BACK + 0.05:
            moving.append(o)            # behind the building: fence, corner pillars, their lanterns
        elif in_building and b.y > 7.0 and a.z > -0.1:
            moving.append(o)            # roof deck, parapets, side joints, roof gear, beacons
        elif b.y > OLD_BACK + 0.3 and o.name.startswith(("Chain-link", "Fence", "Post cap")):
            moving.append(o)            # side fence runs
    mv, st = stretch(moving, 7.0, EXT, always=("Parapet coping",))
    log("Black Market: back moved 1.3 m:", mv, "moved,", st, "stretched:",
        sorted(set(n.split(".")[0] for n in STRETCHED)))

    # doors slide open
    door = [o for o in pl.find("Glass entry door", "Door stile", "Door rail", "Long door pull")
            if -1.2 < (world_bbox(o)[0].x + world_bbox(o)[1].x) / 2 < 4.2 and 4.2 < world_bbox(o)[0].y < 4.5]
    left = [o for o in door if (world_bbox(o)[0].x + world_bbox(o)[1].x) / 2 < 1.5]
    slide(left, -2.5)                                    # pocket doors: slide into the wall behind the facade
    slide([o for o in door if o not in left], 2.5)

    shell_c, fix_c = pl.coll("10 • Interior shell"), pl.coll("11 • Interior fixtures")
    items_c, lights_c = pl.coll("12 • Shop items"), pl.coll("13 • Interior lights")

    inner = P("wall dark")

    def face_m(n, fc):
        return inner if (LX - 0.01 <= fc.x <= RX + 0.01 and FY - 0.01 <= fc.y <= BY + 0.01) else outer
    s = Mesh("Black Market warehouse walls", shell_c)
    s.box(X0, Y0, Z0, LX, Y1, ZR, face_m=face_m)
    s.box(RX, Y0, Z0, X1, Y1, ZR, face_m=face_m)
    s.box(LX, BY, Z0, RX, Y1, ZR, face_m=face_m)
    s.box(LX, Y0, Z0, DX0, FY, ZR, face_m=face_m)
    s.box(DX1, Y0, Z0, RX, FY, ZR, face_m=face_m)
    s.box(DX0, Y0, DZ, DX1, FY, ZR, face_m=face_m)
    s.finish()
    f = Mesh("Black Market floor", shell_c)
    f.box(LX, FY, Z0, RX, BY, FZ, m="floor polished")
    f.box(DX0, 4.57, Z0, DX1, FY, FZ, m="floor polished")
    f.finish()
    c = Mesh("Black Market ceiling", shell_c)
    c.box(LX, FY, CZ, RX, BY, ZR - 0.01, m="ceiling")
    c.finish()

    fx = Mesh("Black Market fixtures", fix_c)
    # gun wall
    fx.box(-6.9, BY - 0.04, 0.75, 3.4, BY, 3.55, m="pegboard")
    fx.box(-6.9, BY - 0.06, 3.56, 3.4, BY, 3.6, m="neon purple")
    fx.box(-2.8, BY - 0.12, 1.25, -0.2, BY - 0.045, 3.05, m="felt")
    for x0, x1, z0, z1 in ((-2.85, -2.75, 1.2, 3.1), (-0.25, -0.15, 1.2, 3.1), (-2.85, -0.15, 1.2, 1.28),
                           (-2.85, -0.15, 3.02, 3.1)):
        fx.box(x0, BY - 0.16, z0, x1, BY - 0.04, z1, m="neon gold")
    # pistol case
    counter(fx, -5.0, 7.5, -1.8, 8.3, 0.85 - FZ, FZ, body="wood", top="felt", lip=0.0)
    for x0, x1, y0, y1 in ((-5.0, -1.8, 7.5, 7.51), (-5.0, -1.8, 8.29, 8.3), (-5.0, -4.99, 7.51, 8.29),
                           (-1.81, -1.8, 7.51, 8.29)):
        fx.box(x0, y0, 0.85, x1, y1, 1.17, m="glass")
    fx.box(-5.0, 7.5, 1.17, -1.8, 8.3, 1.18, m="glass")
    for x in (-5.0, -1.8):
        for y in (7.5, 8.3):
            fx.box(x - 0.015, y - 0.015, 0.85, x + 0.015, y + 0.015, 1.185, m="steel")
    # ammo shelving (left wall) and defence shelving (right wall)
    shelf_unit(fx, LX, 7.9, LX + 0.45, 10.9, (0.3, 0.85, 1.4, 1.95))
    shelf_unit(fx, RX - 0.45, 6.0, RX, 8.3, (0.3, 0.85, 1.4, 1.95))
    # medical wall shelf by the door
    for z in (0.95, 1.45, 1.95):
        fx.box(-6.3, FY, z - 0.03, -3.3, FY + 0.32, z, m="steel")
    for x in (-6.32, -4.83, -3.31):
        fx.box(x, FY, 0.9, x + 0.03, FY + 0.31, 1.97, m="dark steel")
    # blueprint table
    fx.box(0.6, 7.5, 0.88, 3.0, 8.3, 0.93, m="light wood")
    for x in (0.65, 2.9):
        for y in (7.55, 8.2):
            fx.box(x, y, FZ, x + 0.05, y + 0.05, 0.88, m="dark steel")
    # checkout counter with a neon lip, dealer stool
    counter(fx, 4.6, 8.6, 8.0, 9.3, 1.05, FZ, body="dark steel", top="wood")
    fx.box(4.6, 8.615, 0.95, 8.0, 8.63, 0.98, m="neon purple")
    fx.cyl((5.0, 9.75, FZ + 0.33), 0.04, 0.66, m="dark steel", seg=8)
    fx.cyl((5.0, 9.75, FZ + 0.69), 0.18, 0.06, m="leather", seg=14)
    # tools pegboard behind the counter
    fx.box(4.0, BY - 0.04, 1.0, 6.4, BY, 2.6, m="pegboard")
    # wire cage in the back-right corner, door on the dealer side
    for x, y in ((8.8, 9.4), (RX - 0.05, 9.4), (8.8, BY - 0.05)):
        fx.box(x, y, FZ, x + 0.05, y + 0.05, 2.6, m="dark steel")
    fx.box(8.8, 9.4, 2.55, RX, 9.45, 2.6, m="dark steel")
    fx.box(8.8, 9.4, 2.55, 8.85, BY, 2.6, m="dark steel")
    fx.box(8.825, 9.45, FZ, 8.835, 9.9, 2.55, m="wire mesh")
    fx.box(8.825, 10.6, FZ, 8.835, BY - 0.05, 2.55, m="wire mesh")
    fx.box(8.8, 9.9, FZ, 8.85, 9.95, 2.55, m="dark steel")
    fx.box(8.8, 10.55, FZ, 8.85, 10.6, 2.55, m="dark steel")
    fx.box(8.85, 9.42, FZ, RX - 0.05, 9.43, 2.55, m="wire mesh")
    fx.finish()

    # ---- items: gun wall
    wall_y = BY - 0.04
    rows = (("Sniper", "SNIPER", 3.15, 1.45, 1.3), ("AssaultRifle", "AR", 2.5, 1.05, 1.0),
            ("Shotgun", "SHOT", 1.85, 1.1, 1.05), ("SMG", "SMG", 1.2, 0.7, 0.7))
    n_guns = 0
    for gid, kind, z, L_left, L_right in rows:
        for x, L in ((-5.85, L_left), (-3.95, L_left), (1.0, L_right), (2.6, L_right)):
            item("Item:" + gid, items_c, gun, (x, wall_y, z), kind=kind, L=L)
            n_guns += 1
    item("Item:LegendaryRifle", items_c, gun, (-1.5, BY - 0.08, 2.2), kind="LEG", L=1.15)
    # pistols + light ammo in the glass case
    for i in range(3):
        for j in range(2):
            item("Item:Pistol", items_c, pistol, (-4.4 + i * 0.95, 7.95 + j * 0.25, 0.87))
    # ammo shelves (left wall, facing +x)
    for z, gid, colr in ((0.3, "AmmoLight", "orange"), (0.85, "AmmoLight", "orange"), (1.4, "AmmoMedium", "olive"),
                         (1.95, "AmmoMedium", "olive")):
        item("Item:" + gid, items_c, ammo_boxes, (LX + 0.03, 9.4, z), FACE_FRONT["+x"], n=10, w=0.28, colr=colr)
    # vests (left wall)
    for y, gid, colr in ((5.35, "VestCommon", "green"), (6.0, "VestRare", "blue"), (6.65, "VestEpic", "purple"),
                         (7.3, "VestLegendary", "gold")):
        item("Item:" + gid, items_c, vest, (LX + 0.45, y, FZ), FACE_FRONT["+x"], colr=colr)
    # medical shelf by the door (front wall, facing +y)
    for z, gid in ((1.95, "Medkit"), (1.45, "Medkit"), (0.95, "Bandage")):
        build = medkit if gid == "Medkit" else bandages
        for x in (-5.55, -4.05):
            item("Item:" + gid, items_c, build, (x, FY + 0.02, z), FACE_FRONT["+y"])
    # defence shelf (right wall, facing -x)
    for z, y, gid, build, kw in ((1.95, 6.6, "FuseGreen", fuses, dict(colr="green")),
                                 (1.95, 7.7, "FuseRare", fuses, dict(colr="blue")),
                                 (1.4, 6.6, "FuseEpic", fuses, dict(colr="purple")),
                                 (1.4, 7.7, "AlarmPersonal", alarm, {}), (0.85, 6.6, "AlarmClan", alarm, {}),
                                 (0.85, 7.7, "LaserTrap", laser_trap, {}), (0.3, 7.15, "LaserTrap", laser_trap, {})):
        item("Item:" + gid, items_c, build, (RX - 0.03, y, z), FACE_FRONT["-x"], **kw)
    item("Item:ConcreteWalls", items_c, concrete_pallet, (9.7, 5.4, FZ))
    # blueprints on the table
    item("Item:Base", items_c, blueprints, (1.8, 7.9, 0.93))
    item("Item:SmallHouse", items_c, house_model, (0.95, 7.75, 0.93))
    item("Item:Garage", items_c, garage_model, (2.7, 8.05, 0.93))
    item("Item:GrowCommon", items_c, grow_station, (2.75, 7.65, 0.93))
    item("Item:Lab1", items_c, flask, (0.85, 8.15, 0.93))
    # behind the counter: thief tools + vehicle keys
    for x, gid, build, kw in ((4.35, "Lockpick", lockpicks, {}), (4.85, "DecoderGreen", decoder, dict(led="led green")),
                              (5.25, "DecoderRare", decoder, dict(led="led blue")),
                              (5.65, "DecoderEpic", decoder, dict(led="led purple")), (6.05, "MiniDrill", drill, {})):
        item("Item:" + gid, items_c, build, (x, BY - 0.04, 1.75), **kw)
    item("Item:UniversalKey", items_c, big_key, (5.2, BY - 0.04, 1.15))
    item("Item:Vehicles", items_c, key_cabinet, (7.5, BY, 1.05),
         colours=["red", "blue", "green", "yellow", "orange", "purple", "pink", "teal", "gold"])
    # counter-top: register + research laptop + bell
    reg = Mesh("Register", fix_c)
    reg.box(-0.22, -0.2, 0.0, 0.22, 0.2, 0.12)
    reg.box(-0.2, -0.22, 0.02, 0.2, -0.2, 0.1, m="dark steel")
    reg.box(-0.15, 0.0, 0.12, 0.15, 0.04, 0.34, m="black")
    reg.box(-0.13, -0.005, 0.15, 0.13, 0.0, 0.31, m="screen")
    reg.finish((5.2, 9.0, FZ + 1.05))
    lap = Mesh("Research laptop", fix_c)
    lap.box(-0.18, -0.13, 0.0, 0.18, 0.13, 0.02, m="dark steel")
    lap.box(-0.18, 0.11, 0.02, 0.18, 0.13, 0.26, m="dark steel")
    lap.box(-0.16, 0.105, 0.04, 0.16, 0.11, 0.24, m="screen purple")
    lap.finish((6.7, 8.95, FZ + 1.05), math.pi)
    # flight cases in the cage
    for (x, y, z, w, d, h) in ((9.6, 10.95, FZ, 1.2, 0.55, 0.7), (9.6, 10.95, FZ + 0.73, 1.1, 0.5, 0.55),
                               (9.95, 10.1, FZ, 0.7, 0.6, 0.9)):
        item("Flight case", fix_c, flight_case, (x, y, z), w=w, d=d, h=h)

    # ---- signs (Romanian, like the game)
    text("ARME", (-1.5, BY - 0.05, 3.85), 0.34, "-y", "neon purple", fix_c)
    text("MUNIȚIE", (LX + 0.05, 9.4, 2.55), 0.26, "+x", "neon red", fix_c)
    text("ARMURĂ", (LX + 0.05, 6.3, 2.35), 0.26, "+x", "neon purple", fix_c)
    text("MEDICALE", (-4.8, FY + 0.05, 2.35), 0.22, "+y", "neon red", fix_c)
    text("APĂRARE", (RX - 0.05, 7.15, 2.55), 0.26, "-x", "neon red", fix_c)
    text("UNELTE", (5.2, BY - 0.05, 2.85), 0.22, "-y", "neon purple", fix_c)
    text("VEHICULE", (7.5, BY - 0.05, 2.85), 0.2, "-y", "neon red", fix_c)
    hang = Mesh("Blueprint sign hanger", fix_c)
    for x in (1.0, 2.6):
        hang.box(x - 0.005, 7.895, 3.4, x + 0.005, 7.905, CZ, m="steel")
    hang.box(0.85, 7.88, 3.05, 2.75, 7.92, 3.4, m="black")
    hang.finish()
    text("BLUEPRINTURI", (1.8, 7.86, 3.22), 0.2, "-y", "neon purple", fix_c)

    # ---- lights
    cf = Mesh("Black Market ceiling lights", fix_c)
    for x in (-4.5, 1.5, 7.0):
        for y in (6.5, 9.6):
            ceiling_fixture(cf, lights_c, f"ceiling {x:+.1f} {y:.1f}", x, y, CZ, watts=150)
    cf.finish()
    for x in (-5.2, -1.5, 2.0):
        light(f"gun wall purple {x:+.1f}", "POINT", (x, BY - 0.7, 3.3), 45, lights_c, colr=(0.62, 0.12, 1.0), size=0.3)
    light("legendary spot", "SPOT", (-1.5, BY - 1.6, 3.95), 80, lights_c, colr=(1.0, 0.75, 0.35), size=0.05,
          rot=(math.radians(52), 0, math.pi), spot=math.radians(35))
    detach_from_clock(pl, (LX, FY - 0.3, RX, BY), ZR)

    return dict(floor=FZ, routes=[
        [(1.5, 2.6), (1.5, 4.6), (1.5, 6.5), (-0.6, 7.0), (-0.6, 10.6), (-6.2, 10.6), (-6.2, 5.3)],
        [(1.5, 6.5), (6.0, 6.5), (9.0, 7.5), (8.4, 8.2), (8.4, 9.8), (6.0, 10.1), (8.4, 10.25), (9.3, 10.25)],
    ])


# ------------------------------------------------------------------ more items (front = -y, origin = back / base)
def _spread(n, gap):
    return [-n * gap / 2 + i * gap + gap / 2 for i in range(n)]


def turbos(m, n=5, gap=0.42):
    for x in _spread(n, gap):
        m.cyl((x, -0.16, 0.13), 0.12, 0.09, axis="y", m="steel", seg=16)
        m.cyl((x + 0.03, -0.06, 0.12), 0.1, 0.1, axis="y", m="bronze", seg=14)
        m.cyl((x, -0.235, 0.13), 0.06, 0.06, axis="y", m="chrome", seg=12)
        m.cyl((x - 0.16, -0.16, 0.2), 0.04, 0.12, axis="x", m="steel", seg=10)


def brake_kits(m, n=5, gap=0.42):
    for x in _spread(n, gap):
        m.cyl((x, -0.12, 0.17), 0.16, 0.03, axis="y", m="steel", seg=20)
        m.cyl((x, -0.145, 0.17), 0.06, 0.03, axis="y", m="dark steel", seg=12)
        m.box(x + 0.04, -0.175, 0.22, x + 0.15, -0.07, 0.31, m="red")


def intakes(m, n=6, gap=0.35):
    for x in _spread(n, gap):
        m.cyl((x - 0.05, -0.15, 0.09), 0.08, 0.14, axis="x", m="red", seg=14, r2=0.055)
        m.cyl((x + 0.09, -0.15, 0.09), 0.04, 0.14, axis="x", m="chrome", seg=10)


def ecus(m, n=6, gap=0.3):
    for x in _spread(n, gap):
        m.box(x - 0.1, -0.22, 0.0, x + 0.1, -0.04, 0.06, m="dark steel")
        m.box(x - 0.06, -0.225, 0.015, x + 0.06, -0.22, 0.045, m="led blue")


def exhaust(m):
    m.cyl((0.0, -0.09, 0.0), 0.035, 1.6, axis="x", m="chrome", seg=12)
    m.cyl((0.3, -0.09, 0.0), 0.1, 0.45, axis="x", m="steel", seg=14)
    m.cyl((0.86, -0.09, 0.0), 0.05, 0.12, axis="x", m="chrome", seg=12)
    for x in (-0.55, 0.0):
        m.box(x - 0.02, -0.11, -0.065, x + 0.02, 0.0, -0.04, m="dark steel")


def coilovers(m, n=8, gap=0.3, colour="red"):
    for x in _spread(n, gap):
        m.cyl((x, -0.12, 0.27), 0.024, 0.5, m="dark steel", seg=10)
        for k in range(6):
            m.cyl((x, -0.12, 0.08 + k * 0.055), 0.055, 0.016, m=colour, seg=12)
        m.cyl((x, -0.12, 0.53), 0.06, 0.025, m="steel", seg=12)
        m.cyl((x, -0.12, 0.02), 0.04, 0.04, m="steel", seg=10)


def nos_bottles(m, n=5, gap=0.17, y=-0.1):
    for x in _spread(n, gap):
        m.cyl((x, y, 0.22), 0.06, 0.44, m="blue", seg=14)
        m.cyl((x, y, 0.47), 0.022, 0.06, m="chrome", seg=8)
        m.box(x - 0.03, y - 0.015, 0.5, x + 0.03, y + 0.015, 0.54, m="chrome")


def rim(m, colour="chrome"):
    m.cyl((0.0, -0.035, 0.0), 0.22, 0.04, axis="y", m="dark steel", seg=20)
    m.cyl((0.0, -0.075, 0.0), 0.25, 0.04, axis="y", m=colour, seg=24)
    m.box(-0.21, -0.105, -0.025, 0.21, -0.095, 0.025, m=colour)
    m.box(-0.025, -0.105, -0.21, 0.025, -0.095, 0.21, m=colour)
    m.cyl((0.0, -0.12, 0.0), 0.06, 0.03, axis="y", m="chrome", seg=12)
    m.box(-0.02, -0.015, 0.2, 0.02, 0.0, 0.3, m="dark steel")


def tyre_stack(m, n=4):
    for k in range(n):
        z = 0.11 + k * 0.225
        m.cyl((0.0, 0.0, z), 0.33, 0.22, m="rubber", seg=22)
        m.cyl((0.0, 0.0, z), 0.19, 0.226, m="dark steel", seg=16)


def spoiler(m):
    m.box(-0.6, -0.32, 0.25, 0.6, -0.06, 0.3, m="black")
    for x in (-0.625, 0.6):
        m.box(x, -0.34, 0.16, x + 0.025, -0.04, 0.35, m="red")
    for x in (-0.35, 0.31):
        m.box(x, -0.22, 0.02, x + 0.04, -0.15, 0.25, m="dark steel")
        m.box(x, -0.3, -0.02, x + 0.04, 0.0, 0.0, m="steel")


def shark_plush(m, x=0.0):
    m.blob((x, -0.15, 0.13), 0.12, m="shark blue", scale=(1.5, 0.9, 0.95))
    m.blob((x, -0.235, 0.1), 0.08, m="white", scale=(1.3, 0.4, 0.6))
    m.box(x - 0.03, -0.17, 0.22, x + 0.05, -0.13, 0.32, m="shark blue")
    m.box(x + 0.16, -0.17, 0.1, x + 0.25, -0.13, 0.24, m="shark blue")
    for dx in (-0.12, 0.0):
        m.box(x + dx, -0.27, 0.15, x + dx + 0.1, -0.24, 0.19, m="black")
    m.box(x - 0.03, -0.27, 0.17, x + 0.01, -0.245, 0.18, m="black")


def banana_plush(m, x=0.0):
    m.blob((x, -0.12, 0.17), 0.08, m="yellow", scale=(0.85, 0.85, 2.0))
    m.blob((x, -0.12, 0.33), 0.025, m="wood")
    for dx in (-0.075, 0.005):
        m.box(x + dx, -0.205, 0.2, x + dx + 0.07, -0.18, 0.24, m="black")


def plush_row(m, n, gap, kind):
    for x in _spread(n, gap):
        (shark_plush if kind == "shark" else banana_plush)(m, x)


def hoodies(m, n=16, gap=0.13):
    cols = ("purple", "fabric grey", "pink", "teal", "black", "shark blue")
    m.box(-n * gap / 2 - 0.05, -0.32, -0.03, n * gap / 2 + 0.05, -0.28, 0.0, m="chrome")
    for i, x in enumerate(_spread(n, gap)):
        c = cols[i % len(cols)]
        m.box(x - 0.04, -0.56, -0.72, x + 0.04, -0.05, -0.1, m=c)
        m.box(x - 0.035, -0.6, -0.68, x + 0.035, -0.56, -0.16, m=c)
        m.box(x - 0.005, -0.31, -0.1, x + 0.005, -0.29, -0.03, m="chrome")
    for x in (-n * gap / 2 - 0.05, n * gap / 2 + 0.03):
        m.box(x, -0.28, -0.03, x + 0.02, 0.0, 0.0, m="chrome")


def tee_stacks(m):
    cols = ("white", "black", "pink", "teal", "purple", "yellow")
    for i in range(6):
        x = -0.45 + (i % 3) * 0.45
        y = -0.25 + (i // 3) * 0.5
        for k in range(4):
            m.box(x - 0.15, y - 0.12, k * 0.04, x + 0.15, y + 0.12, k * 0.04 + 0.035, m=cols[(i + k) % len(cols)])


def caps(m, n=6, gap=0.38, colours=("red", "black", "pink", "teal", "purple", "yellow")):
    for i, x in enumerate(_spread(n, gap)):
        c = colours[i % len(colours)]
        m.box(x - 0.01, -0.06, -0.01, x + 0.01, 0.0, 0.01, m="chrome")
        m.blob((x, -0.15, 0.0), 0.1, m=c, scale=(1, 1, 0.75), sub=1)
        m.box(x - 0.08, -0.3, -0.04, x + 0.08, -0.2, -0.02, m=c)


def spinner(m):
    m.cyl((0, 0, 0.025), 0.26, 0.05, m="dark steel", seg=16)
    m.cyl((0, 0, 0.9), 0.025, 1.7, m="chrome", seg=8)
    for z in (0.8, 1.2, 1.6):
        m.cyl((0, 0, z), 0.28, 0.02, m="chrome", seg=16)
        for dx, dy in ((0.0, -0.2), (0.0, 0.2), (-0.2, 0.0), (0.2, 0.0)):
            if dx == 0:
                m.box(-0.08, dy - 0.012, z + 0.03, -0.01, dy + 0.012, z + 0.07, m="black")
                m.box(0.01, dy - 0.012, z + 0.03, 0.08, dy + 0.012, z + 0.07, m="black")
            else:
                m.box(dx - 0.012, -0.08, z + 0.03, dx + 0.012, -0.01, z + 0.07, m="black")
                m.box(dx - 0.012, 0.01, z + 0.03, dx + 0.012, 0.08, z + 0.07, m="black")


def car(m):
    """Low-poly coupe for the lift, nose +y, origin at the tyres' bottom."""
    body = "purple"
    m.box(-0.9, 0.0, 0.18, 0.9, 3.5, 0.6, m=body)
    m.prism_yz([(3.5, 0.18), (4.3, 0.18), (4.3, 0.36), (3.5, 0.6)], -0.88, 0.88, m=body)
    m.prism_yz([(0.85, 0.6), (3.2, 0.6), (2.55, 1.03), (1.35, 1.03)], -0.74, 0.74, m="glass")
    m.box(-0.64, 1.35, 1.03, 0.64, 2.55, 1.07, m=body)
    for x in (-0.42, 0.38):
        m.box(x, 0.02, 0.6, x + 0.04, 0.3, 0.82, m="black")
    m.box(-0.86, 0.0, 0.82, 0.86, 0.32, 0.86, m="black")
    for x in (-0.82, 0.48):
        m.box(x, 4.3, 0.24, x + 0.34, 4.32, 0.32, m="light panel")
        m.box(x, -0.02, 0.4, x + 0.34, 0.0, 0.5, m="red lens")
    for x in (-0.86, 0.86):
        for y in (0.85, 3.45):
            m.cyl((x, y, 0.32), 0.32, 0.24, axis="x", m="rubber", seg=20)
            m.cyl((x * 1.03, y, 0.32), 0.2, 0.24, axis="x", m="chrome", seg=16)


def sofa(m, w=2.2):
    m.box(-w / 2, -0.45, 0.0, w / 2, 0.3, 0.42, m="leather")
    m.box(-w / 2 + 0.15, 0.1, 0.42, w / 2 - 0.15, 0.3, 0.85, m="leather")
    for x in (-w / 2, w / 2 - 0.15):
        m.box(x, -0.45, 0.42, x + 0.15, 0.3, 0.62, m="leather")


def vending(m, glow="neon cyan"):
    m.box(-0.45, -0.4, 0.0, 0.45, 0.4, 1.9, m="dark steel")
    m.box(-0.38, -0.405, 0.5, 0.2, -0.4, 1.8, m=glow)
    m.box(0.25, -0.405, 1.1, 0.4, -0.4, 1.5, m="black")


def coffee_station(m):
    m.box(-0.6, -0.5, 0.0, 0.6, 0.0, 0.9, m="wood")
    m.box(-0.62, -0.52, 0.9, 0.62, 0.0, 0.93, m="dark steel")
    m.box(-0.3, -0.35, 0.93, 0.1, -0.05, 1.4, m="black")
    m.box(-0.25, -0.355, 1.2, 0.05, -0.35, 1.32, m="screen")
    for i in range(3):
        m.cyl((0.25 + i * 0.1, -0.25, 0.98), 0.035, 0.1, m="white", seg=10)


def tv(m, w=1.3, h=0.75, glow="screen"):
    m.box(-w / 2, -0.06, 0.0, w / 2, 0.0, h, m="black")
    m.box(-w / 2 + 0.04, -0.065, 0.04, w / 2 - 0.04, -0.06, h - 0.04, m=glow)


def register(m):
    m.box(-0.22, -0.2, 0.0, 0.22, 0.2, 0.12, m="white")
    m.box(-0.2, -0.22, 0.02, 0.2, -0.2, 0.1, m="dark steel")
    m.box(-0.15, 0.0, 0.12, 0.15, 0.04, 0.34, m="black")
    m.box(-0.13, -0.005, 0.15, 0.13, 0.0, 0.31, m="screen")


def monitor(m):
    m.box(-0.08, -0.08, 0.0, 0.08, 0.08, 0.02, m="dark steel")
    m.box(-0.02, -0.02, 0.02, 0.02, 0.02, 0.15, m="dark steel")
    m.box(-0.3, -0.05, 0.15, 0.3, -0.02, 0.5, m="black")
    m.box(-0.28, -0.055, 0.17, 0.28, -0.05, 0.48, m="screen")


def office_chair(m):
    m.cyl((0, 0, 0.03), 0.28, 0.04, m="dark steel", seg=10)
    m.cyl((0, 0, 0.25), 0.03, 0.4, m="dark steel", seg=8)
    m.box(-0.25, -0.25, 0.45, 0.25, 0.25, 0.53, m="leather")
    m.box(-0.23, 0.2, 0.53, 0.23, 0.26, 1.05, m="leather")


def chair_row(m, n=4, gap=0.7):
    x0 = -(n - 1) * gap / 2
    m.box(x0 - 0.3, -0.04, 0.22, -x0 + 0.3, 0.04, 0.27, m="steel")
    for x in (x0 - 0.25, -x0 + 0.21):
        m.box(x, -0.25, 0.0, x + 0.04, 0.25, 0.22, m="steel")
    for i in range(n):
        x = x0 + i * gap
        m.box(x - 0.26, -0.25, 0.42, x + 0.26, 0.25, 0.48, m="fabric navy")
        m.box(x - 0.26, 0.2, 0.48, x + 0.26, 0.25, 0.95, m="fabric navy")
        m.box(x - 0.02, -0.02, 0.27, x + 0.02, 0.02, 0.42, m="steel")


def stanchion_line(m, pts, z_rope=0.9):
    for (x, y) in pts:
        m.cyl((x, y, 0.015), 0.15, 0.03, m="chrome", seg=14)
        m.cyl((x, y, 0.5), 0.025, 0.95, m="chrome", seg=8)
        m.cyl((x, y, 0.99), 0.04, 0.04, m="chrome", seg=8)
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        lo_x, hi_x = sorted((x0, x1))
        lo_y, hi_y = sorted((y0, y1))
        m.box(lo_x - 0.012, lo_y + 0.03, z_rope - 0.012, hi_x + 0.012, hi_y - 0.03, z_rope + 0.012, m="red")


def filing_cabinets(m, n=8, w=0.55):
    for i in range(n):
        x = -n * w / 2 + i * w
        m.box(x + 0.01, -0.6, 0.0, x + w - 0.01, 0.0, 1.3, m="fabric grey")
        for k in range(4):
            m.box(x + 0.05, -0.605, 0.08 + k * 0.31, x + w - 0.05, -0.6, 0.33 + k * 0.31, m="steel")
            m.box(x + w / 2 - 0.06, -0.62, 0.27 + k * 0.31, x + w / 2 + 0.06, -0.605, 0.29 + k * 0.31, m="dark steel")


def plant(m, h=1.1):
    m.cyl((0, 0, 0.2), 0.22, 0.4, m="concrete", seg=14, r2=0.17)
    m.blob((0, 0, 0.4 + h * 0.45), 0.3, m="plant", scale=(1, 1, h * 1.6), sub=1)


def water_cooler(m):
    m.box(-0.18, -0.18, 0.0, 0.18, 0.18, 1.0, m="white")
    m.cyl((0, 0, 1.2), 0.15, 0.4, m="glass", seg=14)
    m.box(-0.06, -0.19, 0.75, 0.06, -0.18, 0.85, m="led blue")


def safe(m):
    m.box(-0.35, -0.35, 0.0, 0.35, 0.35, 0.9, m="dark steel")
    m.cyl((0.0, -0.37, 0.55), 0.07, 0.04, axis="y", m="chrome", seg=14)
    m.box(0.15, -0.38, 0.35, 0.2, -0.35, 0.65, m="chrome")


def ticket_machine(m):
    m.box(-0.25, -0.2, 0.0, 0.25, 0.2, 1.35, m="white")
    m.box(-0.2, -0.205, 0.85, 0.2, -0.2, 1.25, m="screen")
    m.box(-0.08, -0.215, 0.7, 0.08, -0.2, 0.74, m="black")


def deed(m):
    m.box(-0.95, -0.03, -0.36, 0.95, 0.0, 0.36, m="gold")
    m.box(-0.9, -0.04, -0.31, 0.9, -0.03, 0.31, m="paper")


def jumpsuits(m, colours=("green", "blue", "pink")):
    m.box(-0.85, -0.32, -0.03, 0.85, -0.28, 0.0, m="chrome")
    for i, c in enumerate(colours):
        x = -0.55 + i * 0.55
        m.box(x - 0.2, -0.34, -1.45, x + 0.2, -0.26, -0.1, m=c)
        m.box(x - 0.24, -0.33, -0.75, x - 0.2, -0.27, -0.15, m=c)
        m.box(x + 0.2, -0.33, -0.75, x + 0.24, -0.27, -0.15, m=c)
    for x in (-0.87, 0.83):
        m.box(x, -0.28, -0.03, x + 0.04, 0.0, 0.0, m="chrome")


# ================================================================== TUNING SHOP
def tuning_shop(pl):
    X1, Y0, Y1, T, Z0, ZR = 10.5, 2.0, 8.5, 0.25, 0.05, 3.2
    RX, BY, FZ, CZ = X1 - T, Y1 - T, 0.17, 3.08
    WALL_IN = 2.12   # inner face of the lining on the alcove back walls

    outer = pl.one("Wing building mass").active_material
    inner_pillars = [o for o in pl.find("Facade pillar")
                     if 4.0 < abs((world_bbox(o)[0].x + world_bbox(o)[1].x) / 2) < 5.6]
    pillar_mat = inner_pillars[0].active_material
    bay_mat = pl.one("Bay back wall").active_material
    log("Tuning Shop: removed", kill(pl.find("Wing building mass", "Rear building mass", "Bay back wall") + inner_pillars),
        "solid wing/rear blocks, bay back wall and side pillars (rebuilt hollow, with doorways)")

    shell_c, fix_c = pl.coll("10 • Interior shell"), pl.coll("11 • Interior fixtures")
    items_c, lights_c = pl.coll("12 • Shop items"), pl.coll("13 • Interior lights")
    paint = P("workshop wall")

    def inside(fc):
        wings = (5.3 - 0.01 <= abs(fc.x) <= RX + 0.01) and (WALL_IN - 0.05 <= fc.y <= BY + 0.01)
        corridor = abs(fc.x) <= RX + 0.01 and (6.5 - 0.01 <= fc.y <= BY + 0.01)
        return wings or corridor

    def fm(out):
        return lambda n, fc: paint if inside(fc) else out

    def mirror(sx, x0, x1):
        return (x0, x1) if sx > 0 else (-x1, -x0)

    s = Mesh("Tuning Shop walls", shell_c)
    for sx in (-1, 1):
        a, b = mirror(sx, RX, X1)
        s.box(a, Y0, Z0, b, Y1, ZR, face_m=fm(outer))
        a, b = mirror(sx, 9.8, RX)
        s.box(a, Y0, Z0, b, 2.1, ZR, face_m=fm(outer))
        a, b = mirror(sx, 5.3, RX)
        s.box(a, 2.1, FZ, b, WALL_IN, CZ, m=paint)
        a, b = mirror(sx, 4.3, 5.3)            # side pillar between bay and wing, doorway y 3.3..4.8
        s.box(a, -1.3, 0.17, b, 3.3, ZR, face_m=fm(pillar_mat))
        s.box(a, 4.8, 0.17, b, 6.5, ZR, face_m=fm(pillar_mat))
        s.box(a, 3.3, 2.5, b, 4.8, ZR, face_m=fm(pillar_mat))
    s.box(-RX, BY, Z0, RX, Y1, ZR, face_m=fm(outer))
    s.box(-4.3, 6.4, Z0, -0.75, 6.5, 3.19, face_m=fm(bay_mat))
    s.box(0.75, 6.4, Z0, 4.3, 6.5, 3.19, face_m=fm(bay_mat))
    s.box(-0.75, 6.4, 2.3, 0.75, 6.5, 3.19, face_m=fm(bay_mat))
    s.finish()
    f = Mesh("Tuning Shop floors", shell_c)
    for sx in (-1, 1):
        a, b = mirror(sx, 5.3, RX)
        f.box(a, WALL_IN, Z0, b, 6.5, FZ, m="epoxy floor")
        a, b = mirror(sx, 4.3, 5.3)
        f.box(a, 3.3, Z0, b, 4.8, FZ, m="epoxy floor")
    f.box(-RX, 6.5, Z0, RX, BY, FZ, m="epoxy floor")
    f.box(-0.75, 6.4, Z0, 0.75, 6.5, FZ, m="epoxy floor")
    f.finish()
    c = Mesh("Tuning Shop ceilings", shell_c)
    for sx in (-1, 1):
        a, b = mirror(sx, 5.3, RX)
        c.box(a, WALL_IN, CZ, b, 6.5, ZR - 0.01, m="ceiling")
    c.box(-RX, 6.5, CZ, RX, BY, ZR - 0.01, m="ceiling")
    c.finish()

    fx = Mesh("Tuning Shop fixtures", fix_c)
    for y0, y1 in ((2.5, 5.2), (5.35, 6.4)):                  # PARTS: left-wall shelving
        shelf_unit(fx, -RX, y0, -RX + 0.5, y1, (0.45, 1.05, 1.65, 2.25))
    shelf_unit(fx, -8.4, 3.4, -7.2, 5.6, (0.45, 1.0, 1.5))   # NOS island
    counter(fx, -9.9, 6.9, -7.7, 7.5, 1.05, FZ, body="dark steel", top="steel")
    fx.box(-9.9, 6.915, 0.9, -7.7, 6.93, 0.93, m="neon purple")
    for z in (1.0, 1.7):                                       # coilover wall shelves
        fx.box(-7.2, BY - 0.32, z - 0.03, -4.5, BY, z, m="steel")
    for x in (-7.23, -5.865, -4.5):
        fx.box(x, BY - 0.31, 0.95, x + 0.03, BY, 1.72, m="dark steel")
    fx.box(RX - 0.03, 2.5, 0.5, RX, 8.0, 2.75, m="pegboard")  # ROȚI: rim wall
    counter(fx, 6.2, 6.9, 9.0, 7.5, 1.05, FZ, body="dark steel", top="steel")
    fx.box(6.2, 6.915, 0.9, 9.0, 6.93, 0.93, m="neon red")
    for x0 in (-1.6, 1.3):                                     # two-post lift standing in the pit
        fx.box(x0, 2.25, 0.1, x0 + 0.3, 2.55, 2.9, m="red")
        fx.box(x0 - 0.1, 2.15, 0.07, x0 + 0.4, 2.65, 0.1, m="dark steel")
        xa, xb = (x0 + 0.3, -0.55) if x0 < 0 else (0.55, x0)
        lo, hi = sorted((xa, xb))
        fx.box(lo, 1.3, 1.0, hi, 1.38, 1.07, m="dark steel")
        fx.box(lo, 3.42, 1.0, hi, 3.5, 1.07, m="dark steel")
        fx.box(x0 + 0.05, 1.38, 1.0, x0 + 0.25, 2.25, 1.07, m="dark steel")
        fx.box(x0 + 0.05, 2.55, 1.0, x0 + 0.25, 3.42, 1.07, m="dark steel")
    fx.box(-1.6, 2.25, 2.9, 1.6, 2.55, 3.0, m="red")
    fx.finish()
    item("Customer car on the lift", fix_c, car, (0.0, 0.25, 0.92))

    for (y, z, gid, build, kw) in ((3.85, 2.25, "Turbo", turbos, dict(n=6)), (5.875, 2.25, "Turbo", turbos, dict(n=2)),
                                    (3.85, 1.65, "Brakes", brake_kits, dict(n=6)),
                                    (5.875, 1.65, "Brakes", brake_kits, dict(n=2)),
                                    (3.85, 1.05, "Intake", intakes, dict(n=7)), (5.875, 1.05, "Intake", intakes, dict(n=2)),
                                    (3.85, 0.45, "ECU", ecus, dict(n=8)), (5.875, 0.45, "ECU", ecus, dict(n=3))):
        item("Item:" + gid, items_c, build, (-RX + 0.03, y, z), FACE_FRONT["+x"], **kw)
    for z in (0.45, 1.0, 1.5):
        for y0, face in ((3.4, "-y"), (5.6, "+y")):
            item("Item:NOS", items_c, nos_bottles, (-7.8, y0, z), FACE_FRONT[face], n=6, gap=0.19, y=0.16)
    for z, colour in ((1.0, "red"), (1.7, "yellow")):
        item("Item:Suspension", items_c, coilovers, (-5.85, BY - 0.02, z), n=8, gap=0.32, colour=colour)
    for z in (1.0, 1.45, 1.9):
        item("Item:Exhaust", items_c, exhaust, (-7.6, WALL_IN, z), FACE_FRONT["+y"])
    cols = ("chrome", "gunmetal", "gold", "red", "chrome", "black")
    for i in range(6):
        for j, z in enumerate((0.95, 1.65, 2.35)):
            item("Item:Rims", items_c, rim, (RX - 0.03, 2.9 + i * 0.9, z), FACE_FRONT["-x"], colour=cols[(i + j) % 6])
    for x in (6.0, 6.75):
        item("Item:Tyres", items_c, tyre_stack, (x, 2.55, FZ))
    for x in (6.3, 7.75, 9.2):
        item("Item:Spoiler", items_c, spoiler, (x, WALL_IN, 2.3), FACE_FRONT["+y"])
    item("Register", fix_c, register, (-8.8, 7.2, FZ + 1.05))
    item("Register", fix_c, register, (7.6, 7.2, FZ + 1.05))
    item("Parts catalogue screen", fix_c, tv, (-8.8, BY, 1.5), w=1.6, h=0.9)
    item("Lounge sofa", fix_c, sofa, (-2.75, BY - 0.35, FZ), w=2.2)
    item("Coffee station", fix_c, coffee_station, (1.9, BY, FZ))
    item("Vending machine", fix_c, vending, (3.4, BY - 0.42, FZ), glow="neon red")
    item("Lounge TV", fix_c, tv, (-2.75, BY, 1.55))
    tb = Mesh("Lounge table", fix_c)
    tb.box(-3.4, 6.85, 0.4, -2.1, 7.3, 0.45, m="light wood")
    for x in (-3.35, -2.2):
        tb.box(x, 6.9, FZ, x + 0.05, 7.25, 0.4, m="dark steel")
    tb.finish()

    text("PIESE", (-8.8, BY - 0.02, 2.65), 0.3, "-y", "neon purple", fix_c)
    text("TURBO • FRÂNE • ADMISIE", (-RX + 0.04, 4.45, 2.72), 0.16, "+x", "neon red", fix_c)
    text("EVACUĂRI", (-7.6, WALL_IN + 0.02, 2.6), 0.2, "+y", "neon purple", fix_c)
    text("SUSPENSII", (-5.85, BY - 0.02, 2.2), 0.16, "-y", "neon red", fix_c)
    text("ROȚI & JANTE", (RX - 0.04, 5.25, 2.88), 0.2, "-x", "neon red", fix_c)
    text("SPOILERE", (7.75, WALL_IN + 0.02, 2.88), 0.16, "+y", "neon purple", fix_c)
    text("LOUNGE", (0.0, BY - 0.02, 2.6), 0.22, "-y", "neon purple", fix_c)

    cf = Mesh("Tuning Shop ceiling lights", fix_c)
    for x, y, ax in ((-7.8, 3.6, "y"), (-7.8, 6.1, "y"), (7.8, 3.6, "y"), (7.8, 6.1, "y"), (-6.5, 7.4, "x"),
                     (0.0, 7.4, "x"), (6.5, 7.4, "x")):
        ceiling_fixture(cf, lights_c, f"ceiling {x:+.1f} {y:.1f}", x, y, CZ, watts=110, axis=ax, length=1.4)
    cf.finish()
    detach_from_clock(pl, (-RX, -1.25, RX, BY), ZR)
    return dict(floor=FZ, routes=[
        [(-2.8, -3.0), (-2.8, 4.0), (-6.0, 4.0), (-6.0, 6.3), (-6.0, 6.7), (0.0, 6.7), (0.0, 5.0)],
        [(2.8, -3.0), (2.8, 4.0), (6.0, 4.0), (6.0, 6.3), (9.6, 6.3), (9.6, 7.9), (6.0, 7.9)],
    ])


# ================================================================== BRAINROT SHOP
def brainrot_shop(pl):
    LX, RX, FY, BY, FZ, CZ = -8.68, 8.68, 2.5, 8.66, 0.21, 4.08
    log("Brainrot Shop: removed", kill(pl.find("Shop partition behind door", "Shop counter", "Counter top", "Clothes rail",
                                              "Hanging shirt", "Floor merch stack")),
        "objects (incl. the partition wall that blocked the door)")
    door = [o for o in pl.find("Door glass leaf", "Door stile", "Door push bar", "Door bottom rail", "Door top rail")
            if abs((world_bbox(o)[0].x + world_bbox(o)[1].x) / 2) < 1.6]
    left = [o for o in door if (world_bbox(o)[0].x + world_bbox(o)[1].x) / 2 < 0]
    swing(left, (-1.53, 2.35, 0), R90)
    swing([o for o in door if o not in left], (1.53, 2.35, 0), -R90)

    fix_c, items_c, lights_c = pl.coll("11 • Interior fixtures"), pl.coll("12 • Shop items"), pl.coll("13 • Interior lights")
    fx = Mesh("Brainrot Shop fixtures", fix_c)
    counter(fx, -1.8, 7.0, 1.8, 7.6, 1.05, FZ, body="pink", top="white")
    fx.box(-1.8, 7.015, 0.9, 1.8, 7.03, 0.93, m="neon pink")
    for z in (1.1, 1.7, 2.3):                                   # plush wall behind the counter
        fx.box(-3.2, BY - 0.35, z - 0.03, 3.2, BY, z, m="white")
    for x in (-3.23, -0.015, 3.2):
        fx.box(x, BY - 0.34, 1.0, x + 0.03, BY, 2.33, m="chrome")
    for z in (0.6, 1.2, 1.8, 2.4):                              # plush shelves, right wall
        fx.box(RX - 0.4, 4.2, z - 0.03, RX, 7.8, z, m="white")
    for y in (4.17, 5.985, 7.8):
        fx.box(RX - 0.39, y, 0.3, RX, y + 0.03, 2.43, m="chrome")
    fx.box(-5.6, 4.8, 0.75, -4.0, 5.8, 0.8, m="light wood")    # tee table
    for x in (-5.55, -4.1):
        for y in (4.85, 5.7):
            fx.box(x, y, FZ, x + 0.05, y + 0.05, 0.75, m="chrome")
    for x in (-7.3, -5.9):                                      # fitting rooms
        fx.box(x - 0.03, 6.72, FZ, x + 0.03, BY, 2.4, m="white")
    fx.box(LX, 6.68, 2.4, -5.87, 6.72, 2.43, m="chrome")
    fx.box(LX + 0.02, 6.69, 0.35, -7.85, 6.71, 2.38, m="pink")
    fx.box(-7.25, 6.69, 0.35, -6.9, 6.71, 2.38, m="pink")
    for x0, x1 in ((LX + 0.1, -7.4), (-7.2, -6.0)):
        fx.box(x0, BY - 0.02, 0.5, x1, BY, 2.1, m="chrome")
    fx.finish()
    item("Register", fix_c, register, (0.6, 7.3, FZ + 1.05))
    for z, kind in ((1.1, "shark"), (1.7, "banana"), (2.3, "shark")):
        item("Item:SharkPlush" if kind == "shark" else "Item:BananaPlush", items_c, plush_row, (0.0, BY - 0.02, z),
             n=10 if kind == "shark" else 16, gap=0.6 if kind == "shark" else 0.38, kind=kind)
    for z, kind in ((0.6, "banana"), (1.2, "shark"), (1.8, "banana"), (2.4, "shark")):
        item("Item:SharkPlush" if kind == "shark" else "Item:BananaPlush", items_c, plush_row, (RX - 0.02, 6.0, z),
             FACE_FRONT["-x"], n=6 if kind == "shark" else 9, gap=0.58 if kind == "shark" else 0.38, kind=kind)
    item("Item:Hoodie", items_c, hoodies, (LX, 5.3, 1.85), FACE_FRONT["+x"], n=16, gap=0.13)
    item("Item:Tee", items_c, tee_stacks, (-4.8, 5.3, 0.8))
    item("Item:Sunglasses", items_c, spinner, (4.3, 5.6, FZ))
    for z in (1.5, 2.2):
        item("Item:Cap", items_c, caps, (6.1, BY, z), n=10, gap=0.4)
    text("BRAINROT", (0.0, BY - 0.02, 3.2), 0.45, "-y", "neon pink", fix_c)
    text("PLUȘURI", (RX - 0.03, 6.0, 2.95), 0.24, "-x", "neon pink", fix_c)
    text("HANORACE", (LX + 0.03, 5.3, 2.75), 0.22, "+x", "neon cyan", fix_c)
    text("CABINE", (-6.6, 6.66, 2.65), 0.18, "-y", "neon cyan", fix_c)
    light("counter", "AREA", (0.0, 7.6, CZ - 0.05), 120, lights_c, size=3.0, size_y=0.6)
    light("plush wall", "AREA", (RX - 1.0, 6.0, CZ - 0.05), 90, lights_c, size=0.6, size_y=3.0)
    detach_from_clock(pl, (LX, FY - 0.3, RX, BY), CZ + 0.1)
    return dict(floor=FZ, routes=[
        [(0.0, 0.8), (0.0, 2.2), (0.0, 4.4), (0.0, 6.6), (-2.5, 6.6), (-2.5, 4.4), (-6.5, 4.4), (-6.4, 6.2),
         (-6.4, 7.8)],
        [(0.0, 4.4), (6.5, 4.4), (7.6, 6.6), (2.5, 6.6), (2.5, 8.0), (0.0, 8.0)],
        [(7.6, 6.6), (7.6, 8.1)],
    ])


# ================================================================== TITLE OFFICE
DEEDS = (("Teren Gol", "50.000"), ("Tabără", "150.000"), ("Cartier", "400.000"), ("Stradă Privată", "1.000.000"),
         ("Mini-Fortăreață", "2.500.000"), ("Complex", "6.000.000"), ("Vilă", "15.000.000"), ("Domeniu", "35.000.000"),
         ("Citadelă", "80.000.000"), ("Imperiu Brainrot", "200.000.000"))


def title_office(pl):
    LX, RX, FY, BY, FZ, CZ, ZR = -12.55, 12.55, 0.39, 7.99, 0.85, 4.12, 4.25
    log("Title Office: removed", kill(pl.find("Office bay display back", "Office back panel joint", "Lobby rear wall",
                                             "Reception desk top", "Desk plinth", "Keyboard", "Computer monitor",
                                             "Monitor riser", "Filing cabinet", "Filing drawer pull",
                                             "Filing drawer seam")),
        "fake window-backdrop objects")
    door = [o for o in pl.find("Glass entry door", "Door rail", "Vertical door pull")
            if abs((world_bbox(o)[0].x + world_bbox(o)[1].x) / 2) < 1.3]
    left = [o for o in door if (world_bbox(o)[0].x + world_bbox(o)[1].x) / 2 < 0]
    swing(left, (-1.25, -0.19, 0), R90)
    swing([o for o in door if o not in left], (1.25, -0.19, 0), -R90)

    shell_c, fix_c = pl.coll("10 • Interior shell"), pl.coll("11 • Interior fixtures")
    items_c, lights_c = pl.coll("12 • Shop items"), pl.coll("13 • Interior lights")
    s = Mesh("Title Office linings", shell_c)
    s.box(LX, FY, FZ, LX + 0.03, BY, CZ, m="plaster")
    s.box(RX - 0.03, FY, FZ, RX, BY, CZ, m="plaster")
    s.box(LX + 0.03, BY - 0.03, FZ, RX - 0.03, BY, CZ, m="plaster")
    s.finish()
    c = Mesh("Title Office ceiling", shell_c)
    c.box(LX, FY, CZ, RX, BY, ZR - 0.01, m="plaster")
    c.finish()
    BYI = BY - 0.03
    fx = Mesh("Title Office fixtures", fix_c)
    fx.box(-1.1, 0.5, FZ, 1.1, 4.4, FZ + 0.01, m="felt")
    fx.box(-11.6, 1.2, FZ, -4.0, 4.3, FZ + 0.01, m="carpet")
    counter(fx, -6.0, 5.0, 6.0, 5.7, 1.1, FZ, body="wood", top="white")
    for x in (-6.0, -2.0, 2.0, 5.97):
        fx.box(x, 5.0, FZ + 1.1, x + 0.03, 5.06, FZ + 1.75, m="glass")
    fx.box(-6.2, BYI - 0.03, 1.55, 6.2, BYI, 4.0, m="wood")
    fx.finish()
    for i, (name, price) in enumerate(DEEDS):
        x = -4.8 + (i % 5) * 2.4
        z = 3.1 if i < 5 else 2.15
        item("Item:Deed:" + name, items_c, deed, (x, BYI - 0.03, z))
        text(name, (x, BYI - 0.075, z + 0.1), 0.17, "-y", "black", fix_c, extrude=0.003)
        text(price, (x, BYI - 0.075, z - 0.14), 0.13, "-y", "red", fix_c, extrude=0.003)
    text("TITLURI DE PROPRIETATE", (0.0, BYI - 0.045, 3.73), 0.26, "-y", "neon gold", fix_c)
    for k, x in enumerate((-4.0, 0.0, 4.0)):
        item("Item:TitleCounter", items_c, monitor, (x, 5.45, FZ + 1.1), math.pi)
        item("Clerk chair", fix_c, office_chair, (x, 6.25, FZ), math.pi)
        hang = Mesh(f"Station sign {k + 1}", fix_c)
        hang.box(x - 0.3, 5.33, 2.9, x + 0.3, 5.37, 3.3, m="black")
        for dx in (-0.25, 0.25):
            hang.box(x + dx - 0.005, 5.345, 3.3, x + dx + 0.005, 5.355, CZ, m="steel")
        hang.finish()
        text(f"GHIȘEU {k + 1}", (x, 5.31, 3.1), 0.12, "-y", "neon gold", fix_c, extrude=0.005)
    item("Queue posts", fix_c, stanchion_line, (0, 0, FZ), pts=[(-1.2, 1.6), (-1.2, 2.45), (-1.2, 3.3), (-1.2, 4.15)])
    item("Queue posts", fix_c, stanchion_line, (0, 0, FZ), pts=[(1.2, 1.6), (1.2, 2.45), (1.2, 3.3), (1.2, 4.15)])
    item("Ticket machine", fix_c, ticket_machine, (2.45, 1.4, FZ))
    for y in (1.8, 2.8, 3.8):
        for x in (-9.6, -5.8):
            item("Waiting chairs", fix_c, chair_row, (x, y, FZ), n=4)
    item("Waiting room TV", fix_c, tv, (LX + 0.03, 2.8, 2.2), FACE_FRONT["+x"], w=1.6, h=0.9)
    item("Water cooler", fix_c, water_cooler, (-12.1, 5.0, FZ))
    item("Filing cabinets", fix_c, filing_cabinets, (-9.6, BYI, FZ), n=8)
    for x, y in ((-12.0, 0.9), (-3.4, 0.9), (3.4, 0.9), (12.0, 0.9)):
        item("Plant", fix_c, plant, (x, y, FZ))
    fd = Mesh("Form desks", fix_c)
    for x0 in (4.5, 8.5):
        counter(fd, x0, 1.6, x0 + 2.5, 2.2, 1.1, FZ, body="wood", top="white")
        for k in range(3):
            fd.box(x0 + 0.3 + k * 0.8, 1.75, FZ + 1.1, x0 + 0.6 + k * 0.8, 2.05, FZ + 1.105, m="paper")
    fd.finish()
    g = Mesh("Manager's office glass walls", fix_c)
    for y in (4.6, 5.94, 7.28, BYI - 0.04):
        g.box(8.18, y, FZ, 8.22, y + 0.04, CZ, m="dark steel")
    g.box(8.19, 4.64, FZ, 8.21, BYI - 0.04, CZ, m="glass")
    for x in (9.3, 10.9, RX - 0.07):
        g.box(x, 4.58, FZ, x + 0.04, 4.62, CZ, m="dark steel")
    g.box(8.22, 4.58, FZ, 8.4, 4.62, CZ, m="dark steel")
    g.box(9.34, 4.59, FZ, RX - 0.07, 4.61, CZ, m="glass")
    g.box(8.4, 4.58, 3.05, 9.3, 4.62, CZ, m="dark steel")
    g.finish()
    md = Mesh("Manager's desk", fix_c)
    counter(md, 10.0, 6.0, 11.8, 6.8, 0.78, FZ, body="wood", top="wood")
    md.finish()
    item("Manager's chair", fix_c, office_chair, (10.9, 7.2, FZ), math.pi)
    item("Manager's monitor", fix_c, monitor, (10.9, 6.45, FZ + 0.78), math.pi)
    item("Office safe", fix_c, safe, (12.05, 5.2, FZ), FACE_FRONT["-x"])
    item("Plant", fix_c, plant, (8.7, 7.5, FZ))
    pn = Mesh("Ceiling panels", fix_c)
    for x in (-10.0, -5.0, 0.0, 5.0, 10.0):
        for y in (2.0, 4.4, 6.6):
            pn.box(x - 0.6, y - 0.6, CZ - 0.02, x + 0.6, y + 0.6, CZ, m="light panel")
            light(f"panel {x:+.0f} {y:.1f}", "AREA", (x, y, CZ - 0.05), 70, lights_c, size=1.2)
    pn.finish()
    detach_from_clock(pl, (LX, 0.0, RX, BY), CZ + 0.1)
    return dict(floor=FZ, routes=[
        [(0.6, -1.2), (0.6, 0.5), (0.0, 1.2), (0.0, 4.4), (-6.5, 4.6), (-11.5, 4.6), (-11.5, 6.8), (-6.5, 6.75), (5.0, 6.75),
         (7.6, 6.75), (7.6, 4.3), (8.85, 4.3), (8.85, 5.2), (10.0, 5.4)],
        [(0.0, 4.4), (5.5, 3.4), (11.5, 3.4)],
    ])


# ================================================================== ENTRANCE KIOSK (Crew Select)
def entrance_kiosk(pl):
    X0, X1, Y0, Y1, T, Z0, ZT = 8.8, 15.3, -1.6, 1.6, 0.2, 0.17, 3.85
    LX, RX, FY, BY, FZ, CZ = X0 + T, X1 - T, Y0 + T, Y1 - T, 0.22, 3.55
    DX0, DX1, DZ = 11.55, 12.55, 2.4
    shellobj = pl.one("Kiosk shell")
    outer = shellobj.active_material
    bands = pl.find("Kiosk course band")
    band_mat = bands[0].active_material
    band_z = sorted(world_bbox(o)[0].z for o in bands)
    log("Entrance: removed", kill([shellobj] + bands), "solid kiosk shell + course bands (rebuilt hollow, back door)")

    def centre_inside(o):
        lo, hi = world_bbox(o)
        c = (lo + hi) / 2
        return X0 < c.x < X1 and Y0 < c.y < Y1 and c.z < ZT
    log("Entrance: removed", kill([o for o in pl.find("Shrub clump", "Fern") if centre_inside(o)]),
        "foliage pieces that were hidden inside the old solid kiosk")
    shell_c, fix_c = pl.coll("10 • Interior shell"), pl.coll("11 • Interior fixtures")
    items_c, lights_c = pl.coll("12 • Shop items"), pl.coll("13 • Interior lights")
    inner = P("wall dark")

    def face_m(n, fc):
        return inner if (LX - 0.01 <= fc.x <= RX + 0.01 and FY - 0.01 <= fc.y <= BY + 0.01) else outer
    s = Mesh("Kiosk walls", shell_c)
    s.box(X0, Y0, Z0, LX, Y1, ZT, face_m=face_m)
    s.box(RX, Y0, Z0, X1, Y1, ZT, face_m=face_m)
    s.box(LX, Y0, Z0, RX, FY, ZT, face_m=face_m)
    s.box(LX, BY, Z0, DX0, Y1, ZT, face_m=face_m)
    s.box(DX1, BY, Z0, RX, Y1, ZT, face_m=face_m)
    s.box(DX0, BY, DZ, DX1, Y1, ZT, face_m=face_m)
    s.box(LX, FY, CZ, RX, BY, ZT - 0.01, face_m=lambda n, fc: P("ceiling") if n.z < 0 else outer)
    s.finish()
    b = Mesh("Kiosk course bands", shell_c)
    for z in band_z:
        z1 = z + 0.06
        b.box(X0 - 0.03, Y0 - 0.02, z, X1 + 0.03, Y0, z1, m=band_mat)
        b.box(X0 - 0.03, Y0, z, X0, Y1, z1, m=band_mat)
        b.box(X1, Y0, z, X1 + 0.03, Y1, z1, m=band_mat)
        if z < DZ:
            b.box(X0 - 0.03, Y1, z, DX0, Y1 + 0.02, z1, m=band_mat)
            b.box(DX1, Y1, z, X1 + 0.03, Y1 + 0.02, z1, m=band_mat)
        else:
            b.box(X0 - 0.03, Y1, z, X1 + 0.03, Y1 + 0.02, z1, m=band_mat)
    b.finish()
    f = Mesh("Kiosk floor", shell_c)
    f.box(LX, FY, Z0, RX, BY, FZ, m="carpet")
    f.box(DX0, BY, Z0, DX1, Y1, FZ, m="carpet")
    f.finish()
    fx = Mesh("Kiosk fixtures", fix_c)
    for x0 in (9.4, 11.3, 13.2):
        counter(fx, x0, FY, x0 + 1.5, FY + 0.55, 0.8, FZ, body="dark steel", top="black")
    counter(fx, LX + 0.15, 0.95, 11.3, BY, 0.45, FZ, body="fabric navy", top="fabric navy", lip=0.0)
    fx.finish()
    for x, gid, glow in ((10.15, "CrewGreen", "screen green"), (12.05, "CrewBlue", "screen"),
                         (13.95, "CrewPink", "screen pink")):
        item("Item:" + gid, items_c, tv, (x, FY + 0.35, FZ + 0.8), math.pi, w=1.0, h=0.6, glow=glow)
        item("Crew chair", fix_c, office_chair, (x, -0.35, FZ), math.pi)
    item("Item:CrewOutfits", items_c, jumpsuits, (14.0, BY, 2.15))
    text("CREW SELECT", (10.35, BY - 0.02, 2.6), 0.2, "-y", "neon cyan", fix_c)
    light("kiosk", "AREA", ((LX + RX) / 2, 0.0, CZ - 0.05), 120, lights_c, size=4.5, size_y=1.6)
    lt = Mesh("Kiosk ceiling panel", fix_c)
    lt.box(LX + 0.6, -0.6, CZ - 0.02, RX - 0.6, 0.6, CZ, m="light panel")
    lt.finish()
    detach_from_clock(pl, (LX, FY, RX, BY), CZ)
    return dict(floor=FZ, routes=[[(12.05, 2.8), (12.05, 1.5), (12.05, 0.2), (10.2, 0.2), (14.0, 0.2)]])


BUILDERS = {"Black Market": black_market, "Tuning Shop": tuning_shop, "Brainrot Shop": brainrot_shop,
            "Title Office": title_office, "Entrance": entrance_kiosk}


# ------------------------------------------------------------------ checks
def self_flush(objs):
    bad = []
    for o in objs:
        if o.type != "MESH":
            continue
        me = o.data
        bins = defaultdict(list)
        for f in me.polygons:
            n = f.normal
            ax = max(range(3), key=lambda i: abs(n[i]))
            if abs(n[ax]) < 0.999:
                continue
            pos = round(me.vertices[f.vertices[0]].co[ax] / 0.001)
            keep = [i for i in range(3) if i != ax]
            poly = [(me.vertices[v].co[keep[0]], me.vertices[v].co[keep[1]]) for v in f.vertices]
            bins[(ax, n[ax] > 0, pos)].append((f.material_index, poly))
        for key, faces in bins.items():
            for i, (ma, pa) in enumerate(faces):
                for mb, pb in faces[i + 1:]:
                    if ma != mb and ftm.overlap_area(pa, pb) > 0.002:
                        bad.append(f"{o.name} {'xyz'[key[0]]}={key[2] * 0.001:.3f} "
                                   f"{me.materials[ma].name[9:]}/{me.materials[mb].name[9:]}")
    return bad


def inverted(objs):
    dg = bpy.context.evaluated_depsgraph_get()
    out = []
    for o in objs:
        if o.type != "MESH":
            continue
        bm = bmesh.new()
        bm.from_object(o, dg)
        if bm.faces and not any(e.is_boundary for e in bm.edges) and bm.calc_volume(signed=True) < -1e-6:
            out.append(o.name)
        bm.free()
    return out


def blocked_routes(routes, floor, M):
    """Ray-cast every leg of every walking route at knee and chest height."""
    dg = bpy.context.evaluated_depsgraph_get()
    bad = []
    for route in routes:
        for p, q in zip(route, route[1:]):
            for dz in (0.45, 1.2):
                a = M @ Vector((p[0], p[1], floor + dz))
                b = M @ Vector((q[0], q[1], floor + dz))
                d = b - a
                hit, loc, n, i, ob, mx = sc.ray_cast(dg, a, d.normalized(), distance=d.length)
                if hit:
                    bad.append(f"{p}->{q} @{dz}: {ob.name}")
    return bad


def run(places, mode):
    results = {}
    before = set(o.name for o in bpy.data.objects)
    for key in places:
        if mode == "town":
            root = bpy.data.collections[TOWN_COLL[key]]
            inst = next(o for o in sc.objects if o.type == "EMPTY" and o.instance_collection == root)
            M = inst.matrix_world.copy()
        else:
            root, M = sc.collection, Matrix()
        res = BUILDERS[key](Place(key, root))
        results[key] = (res, M)
    bpy.context.view_layer.update()
    ftm.fix_normals()
    ftm.fix_coplanar()
    ftm.fix_coplanar()
    bpy.context.view_layer.update()
    new = [o for o in bpy.data.objects if o.name not in before]
    left, _ = ftm.find_coplanar(ftm.placements())
    summary = dict(new_objects=len(new), items=sum(o.name.startswith("Item:") for o in new),
                   inverted=len(inverted(new)), self_flush=len(self_flush(new)), flush=len(left), blocked=0)
    for key, (res, M) in results.items():
        bad = blocked_routes(res["routes"], res["floor"], M)
        summary["blocked"] += len(bad)
        for b in bad[:12]:
            log("   blocked", key, b)
    for n in (inverted(new)[:5] + sorted(set(self_flush(new)))[:25]):
        log("   offender:", n)
    log("CHECK", summary)
    return summary


def main():
    mode = ARGS[0]
    if mode == "place":
        places, out = [ARGS[1]], ARGS[2]
    elif mode == "town":
        places, out = [k for k in TOWN_COLL if k in BUILDERS], ARGS[1]
    else:
        raise SystemExit("usage: place <name> <out> | town <out>")
    summary = run(places, mode)
    bpy.ops.wm.save_as_mainfile(filepath=out, copy=False)
    log("saved", out)
    if any(summary[k] for k in ("inverted", "self_flush", "flush", "blocked")):
        raise SystemExit("INTERIOR CHECK FAILED")


if __name__ == "__main__":
    main()
