"""Triple T Motel rebuild: two storeys, hollow blockout rooms, walk-in lobby.

Spec: docs/superpowers/specs/2026-12-19-triple-t-motel-rebuild-design.md
Plan: docs/superpowers/plans/2026-12-19-triple-t-motel-rebuild.md

  build: blender -b <original Triple-T-Motel.blend> --python-exit-code 1 -P motel_rebuild.py -- build <out.blend> [stage]
         stage = 1..6 (stop after that plan task; default 6 = everything + checks)
  swap:  blender -b <Town-Map-v3.blend> --python-exit-code 1 -P motel_rebuild.py -- swap <new motel.blend> <out.blend>

Local axes: front of the motel faces -Y, metres, ground z = 0.
"""
import math
import os
import sys
from collections import defaultdict

import bmesh
import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import fix_town_map as ftm  # noqa: E402  (bug checks shared with the town map fix)

ARGS = sys.argv[sys.argv.index("--") + 1:]
sc = bpy.context.scene


def log(*a):
    print("MOTEL", *a)


# ------------------------------------------------------------------ layout (spec + ledger rulings)
GF, UF, RF = 0.2, 3.6, 7.0          # finished ground floor, upper floor, roof top
SLAB = 0.2
CEIL = UF - SLAB - GF               # 3.2 m clear
T = 0.2                             # wall thickness
WX0, WX1 = 10.0, 16.5               # wing |x| span (6.5 m deep rooms)
WY0, WY1 = -7.5, 10.5               # wing rooms (3 x 6 m)
RY0, RY1 = 10.5, 17.5               # rear block (7 m deep)
LOBX, LOBY0 = 4.0, 4.5              # lobby half width, lobby front
WALK = 1.5
STAIR_Y0, STAIR_Y1 = -9.15, -7.7
RISERS = 20

FOOT = {
    "wing_w": (-WX1, WY0, -WX0, RY0), "wing_e": (WX0, WY0, WX1, RY0),
    "rear": (-WX1, RY0, WX1, RY1), "lobby": (-LOBX, LOBY0, LOBX, RY0),
    "walk_w": (-WX0, STAIR_Y0, -WX0 + WALK, RY0), "walk_e": (WX0 - WALK, STAIR_Y0, WX0, RY0),
    "walk_rw": (-(WX0 - WALK), RY0 - WALK, -LOBX, RY0), "walk_re": (LOBX, RY0 - WALK, WX0 - WALK, RY0),
    "stair_w": (-WX1, STAIR_Y0, -WX0, STAIR_Y1), "stair_e": (WX0, STAIR_Y0, WX1, STAIR_Y1),
}
BUILDING = ("wing_w", "wing_e", "rear", "lobby")
ROOF_RECTS = ("wing_w", "wing_e", "rear")


def in_rect(x, y, r, pad=0.0):
    return r[0] - pad <= x <= r[2] + pad and r[1] - pad <= y <= r[3] + pad


def rects_hit(a, b, pad=0.0):
    return a[0] < b[2] + pad and a[2] > b[0] - pad and a[1] < b[3] + pad and a[3] > b[1] - pad


# ------------------------------------------------------------------ helpers
_MAT = {}


def mat(prefix):
    if prefix not in _MAT:
        m = next((m for m in bpy.data.materials if m.name.startswith(prefix)), None)
        if m is None:
            raise KeyError("material " + prefix)
        _MAT[prefix] = m
    return _MAT[prefix]


def flat(name, rgb, rough=0.6, metal=0.0, emit=None):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    try:
        m.use_nodes = True
    except Exception:
        pass
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*rgb, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emit:
        b.inputs["Emission Color"].default_value = (*emit[0], 1)
        b.inputs["Emission Strength"].default_value = emit[1]
    m.diffuse_color = (*rgb, 1)
    _MAT[name] = m
    return m


def coll(name, parent=None):
    c = bpy.data.collections.get(name)
    if c is None:
        c = bpy.data.collections.new(name)
        (parent or sc.collection).children.link(c)
    return c


class Mesh:
    """Accumulates boxes and prisms into one object (one per logical part keeps the outliner tidy)."""

    def __init__(self, name, collection, mats):
        self.bm = bmesh.new()
        self.name, self.coll, self.mats = name, collection, list(mats)

    def box(self, x0, y0, z0, x1, y1, z1, mi=0, face_mi=None):
        x0, x1 = sorted((x0, x1))
        y0, y1 = sorted((y0, y1))
        z0, z1 = sorted((z0, z1))
        if min(x1 - x0, y1 - y0, z1 - z0) < 1e-4:
            return
        v = [self.bm.verts.new((x, y, z)) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)]
        c = ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
        faces = (((0, 1, 3, 2), (-1, 0, 0), x0), ((4, 6, 7, 5), (1, 0, 0), x1), ((0, 4, 5, 1), (0, -1, 0), y0),
                 ((2, 3, 7, 6), (0, 1, 0), y1), ((0, 2, 6, 4), (0, 0, -1), z0), ((1, 5, 7, 3), (0, 0, 1), z1))
        for idx, n, _ in faces:
            f = self.bm.faces.new([v[i] for i in idx])
            if face_mi:
                fc = Vector(c)
                for ax in range(3):
                    if n[ax]:
                        fc[ax] = (x0, y0, z0)[ax] if n[ax] < 0 else (x1, y1, z1)[ax]
                f.material_index = face_mi(Vector(n), fc)
            else:
                f.material_index = mi

    def prism_xz(self, pts, y0, y1, mi=0):
        """Convex polygon in the XZ plane (x, z) extruded along Y."""
        a = [self.bm.verts.new((x, y0, z)) for x, z in pts]
        b = [self.bm.verts.new((x, y1, z)) for x, z in pts]
        n = len(pts)
        for f in [self.bm.faces.new(a), self.bm.faces.new(b[::-1])] + \
                 [self.bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i])) for i in range(n)]:
            f.material_index = mi

    def finish(self):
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
        self.coll.objects.link(o)
        return o


def point_light(name, loc, watts, colr=(1.0, 0.72, 0.42), radius=0.1, shadow=True, collection=None):
    ld = bpy.data.lights.new(name, "POINT")
    ld.energy, ld.color, ld.shadow_soft_size = watts, colr, radius
    ld.use_shadow = shadow
    o = bpy.data.objects.new(name, ld)
    o.location = loc
    (collection or sc.collection).objects.link(o)
    return o


def world_bbox(o):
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


def cols_starting(prefix):
    return [c for c in bpy.data.collections if c.name.startswith(prefix)]


def objs_in(prefix):
    return [o for c in cols_starting(prefix) for o in c.all_objects]


# ------------------------------------------------------------------ Task 1: demolish + site
ROOF_KEEP = ("HVAC", "Front vent", "Top grate", "Top louvre", "Front louvre", "Fan grille", "Fan guard",
             "Satellite dish", "Dish", "Receiver", "Square planter", "Planter rim", "Planter soil")
SIGN = ("Stepped marquee", "Marquee", "Sign badge", "Sign star", "Badge", "TRIPLE T", "MOTEL")
FLAT = ("Paved slab", "Paver tiles", "Curb stone", "Painted line", "Hatch", "Entrance mat")
BIG_GROUND = ("Site foundation", "Wet asphalt lot", "Night render surround")


def clusters(objs, gap=0.3):
    """Group objects whose XY boxes touch (a lantern's parts, a palm and its planter...)."""
    bb = {o.name: world_bbox(o) for o in objs}
    parent = {o.name: o.name for o in objs}

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    names = sorted(bb, key=lambda n: bb[n][0].x)
    for i, a in enumerate(names):
        amn, amx = bb[a]
        for b in names[i + 1:]:
            bmn, bmx = bb[b]
            if bmn.x > amx.x + gap:
                break
            if bmn.y <= amx.y + gap and bmx.y >= amn.y - gap:
                parent[find(a)] = find(b)
    out = defaultdict(list)
    for o in objs:
        out[find(o.name)].append(o)
    res = []
    for grp in out.values():
        mn = Vector((min(bb[o.name][0][i] for o in grp) for i in range(3)))
        mx = Vector((max(bb[o.name][1][i] for o in grp) for i in range(3)))
        res.append((grp, mn, mx))
    return res


def move(objs, d):
    for o in objs:
        o.location += d   # every kept object here is unparented (checked by the inspection)
    bpy.context.view_layer.update()   # matrix_world (and so world_bbox) is stale until this runs


def demolish():
    # capture materials before their users go
    for p in ("Warm glazing", "Charcoal frames", "Parapet coping edge", "Dark bronze handles", "Facade block 0",
              "Facade block 1", "Facade block 2", "Facade block 3", "Blue parapet stone", "Blue-black roof membrane",
              "Office walnut", "Slate curb stone", "Galvanized equipment", "Crimson woven mat", "Doormat binding",
              "Warm lantern glass", "Safety yellow", "Scarlet neon"):
        mat(p)
    dead = []
    for o in objs_in("02 •") + objs_in("04 •"):
        dead.append(o)
    for o in objs_in("03 •"):
        if not o.name.startswith(ROOF_KEEP):
            dead.append(o)
    dead += [o for o in sc.objects if o.name.startswith(("Wing tip", "Tip planter", "Lobby interior glow"))]
    log("DEMOLISH removed", kill(set(dead)), "objects of the old shell")


def roof_items():
    """Call once, before anything moves: membership is by the OLD roof position."""
    keep3 = [o for o in objs_in("03 •") if o.type in ("MESH", "CURVE")]
    old_roof = ((-16.1, 6.7, 16.1, 12.1), (-16.1, -8.1, -11.6, 12.1), (11.6, -8.1, 16.1, 12.1))
    palms = []
    for o in objs_in("06 •") + [o for o in objs_in("05 •") if not o.name.startswith(SIGN)]:
        if o.type == "MESH" and world_bbox(o)[0].z > 3.0:
            a, b = world_bbox(o)
            c = (a + b) / 2
            if any(in_rect(c.x, c.y, r) for r in old_roof):   # a lot palm's crown is also above 3 m
                palms.append(o)
    return keep3 + palms


def place_roof_items(roof):
    """Old roofs were at 3.63 (rooms) and 4.32 (lobby); the new roof top is RF. Move whole clusters + their lights."""
    moved = dropped = 0
    lights = [o for o in sc.objects if o.type == "LIGHT" and o.matrix_world.translation.z > 3.0
              and not o.name.startswith(("Marquee", "Badge"))]
    for grp, mn, mx in clusters(roof, gap=0.4):
        dz = RF - (4.32 if mn.z >= 4.25 else 3.63)
        c = (mn + mx) / 2
        dx = dy = 0.0
        inward = -1.0 if c.x > 0 else 1.0
        for cx, cy in ((0.0, 0.0), (0.8 * inward, 0.0), (0.0, 5.0), (0.8 * inward, 5.0), (0.0, 7.0)):
            if any(in_rect(c.x + cx, c.y + cy, FOOT[r], pad=-0.6) and
                   all(in_rect(px + cx, py + cy, FOOT[r], pad=-0.2) for px in (mn.x, mx.x) for py in (mn.y, mx.y))
                   for r in ROOF_RECTS):
                dx, dy = cx, cy
                break
        else:
            log("   roof cluster dropped", sorted(set(o.name.split(".")[0] for o in grp))[:5], [round(v, 1) for v in (mn.x, mn.y, mx.x, mx.y)])
            dropped += kill(grp)
            continue   # (their lights go with the lantern cores in clear_site)
        own = [lo for lo in lights if mn.x - 0.3 <= lo.matrix_world.translation.x <= mx.x + 0.3
               and mn.y - 0.3 <= lo.matrix_world.translation.y <= mx.y + 0.3
               and mn.z - 0.3 <= lo.matrix_world.translation.z <= mx.z + 0.6]
        move(grp + own, Vector((dx, dy, dz)))
        moved += 1
    log("roof equipment: moved", moved, "clusters onto the new roof, dropped", dropped, "objects")


def clear_site(roof):
    keep_out = [FOOT[k] for k in FOOT]
    roof_ids = {id(o) for o in roof}
    site = [o for o in objs_in("01 •") + objs_in("05 •") + objs_in("06 •")
            if o.type in ("MESH", "CURVE", "FONT") and o.name in bpy.data.objects]
    sign = [o for o in site if o.name.startswith(SIGN)]
    flat_items = [o for o in site if o.name.startswith(FLAT)]
    # the two corner palms stood in the old wing-tip planters (top 1.47 m): replant them on the paving
    # in front of the new stairs, and drop the planters' shrubs with the planters
    tip = [o for o in objs_in("06 •") if o.type == "MESH" and 11.5 < abs(world_bbox(o)[0].x + world_bbox(o)[1].x) / 2 < 16.5
           and -11.0 < (world_bbox(o)[0].y + world_bbox(o)[1].y) / 2 < -7.5 and world_bbox(o)[0].z > 1.3]
    shrubs = [o for o in tip if o.name.startswith("Shrub")]
    palm_parts = [o for o in tip if o not in shrubs]
    move(palm_parts, Vector((0, -2.45, -1.42)))
    gone_ids = {id(o) for o in shrubs}
    site = [o for o in site if id(o) not in gone_ids]
    log("site: replanted", len(palm_parts), "corner-palm parts in front of the stairs, dropped", kill(shrubs), "tip shrubs")
    cores = [(o.name, (sum(world_bbox(o), Vector()) / 2).xy) for o in site if o.name.startswith("Glowing lantern core")]
    rest = [o for o in site if o not in sign and o not in flat_items and id(o) not in roof_ids
            and not o.name.startswith(BIG_GROUND)]
    # sign moves onto the new lobby front
    mn = Vector((min(world_bbox(o)[0].y for o in sign), 0, 0))
    mx = Vector((max(world_bbox(o)[1].y for o in sign), 0, 0))
    dy = LOBY0 - (mn.x + mx.x) / 2
    move(sign, Vector((0, dy, 0)))
    sign_lights = [o for o in sc.objects if o.type == "LIGHT" and o.name.startswith(("Marquee", "Badge"))]
    move(sign_lights, Vector((0, dy, 0)))
    log("sign: moved", len(sign), "parts and", len(sign_lights), "glows by dy", round(dy, 2))
    gone = shifted = 0
    walks = [FOOT[k] for k in WALK_RECTS]
    for o in flat_items:
        a, b = world_bbox(o)
        r = (a.x, a.y, b.x, b.y)
        if o.name.startswith("Painted line") and abs(a.y - b.y) < 0.2:   # side bay lines: pull clear of the walkway
            hit = [w for w in walks if rects_hit(r, w, 0.05)]
            if hit and not any(rects_hit(r, FOOT[k], 0.05) for k in BUILDING):
                move([o], Vector((-0.45 if a.x > 0 else 0.45, 0, 0)))
                shifted += 1
                continue
        if any(rects_hit(r, k, 0.05) for k in keep_out):
            gone += kill([o])
    log("site: removed", gone, "paving / curb / line pieces under the new building; bay lines pulled in", shifted)
    dead_spots = []
    lamps = 0
    for grp, mn, mx in clusters(rest, gap=0.02):
        c = (mn + mx) / 2
        if abs(c.x) < 3.5 and 3.5 < c.y < 5.5 and mn.z < 0.5:   # the planters that flanked the old door
            wall = [o for o in grp if world_bbox(o)[0].z > 1.2]   # the old door lantern above it has no wall now
            for o in wall:
                dead_spots.append(sum(world_bbox(o), Vector()) / 2)
            lamps += 1 if wall else 0
            grp = [o for o in grp if all(o is not w for w in wall)]
            kill(wall)
            move(grp, Vector((2.3 if c.x > 0 else -2.3, 0, 0)))
            log("site: lobby planter moved to flank the new entrance at x", round(c.x + (2.3 if c.x > 0 else -2.3), 1))
            continue
        r = (mn.x, mn.y, mx.x, mx.y)
        wall_lamp = mn.z > 1.2 and any(o.name.startswith("Lantern") or o.name.startswith("Glowing") for o in grp)
        if wall_lamp:  # every old wall is gone; sconces replace these
            dead_spots.append((mn + mx) / 2)
            lamps += 1
            kill(grp)
            continue
        if not any(rects_hit(r, k, 0.1) for k in keep_out):
            continue
        # per object: what sits on the new footprint goes, the rest of the planter row stays
        hit = []
        for o in grp:
            a, b = world_bbox(o)
            if any(rects_hit((a.x, a.y, b.x, b.y), k, 0.1) for k in keep_out):
                hit.append(o)
        fixtures = [o for o in grp if o.name.startswith(("Lantern", "Glowing", "Bollard"))]
        for o in [h for h in hit if h in fixtures]:
            p = (sum(world_bbox(o), Vector()) / 2).xy
            hit += [f for f in fixtures if f not in hit and ((sum(world_bbox(f), Vector()) / 2).xy - p).length < 0.35]
        for o in hit:
            dead_spots.append(sum(world_bbox(o), Vector()) / 2)
        log("   cleared", len(hit), "of", len(grp), "objects from the cluster at", [round(v, 1) for v in r])
        kill(hit)
    lights_gone = 0
    for lo in [o for o in sc.objects if o.type == "LIGHT"]:
        p = lo.matrix_world.translation
        if lo.name.startswith(("Marquee", "Badge")):
            continue
        near_dead = any((p.xy - d.xy).length < 0.6 for d in dead_spots)
        inside = p.z < RF + 0.5 and any(in_rect(p.x, p.y, FOOT[k], 0.05) for k in FOOT)
        if near_dead or inside:
            lights_gone += kill([lo])
    for name, xy in cores:
        if name not in bpy.data.objects:
            for lo in [o for o in sc.objects if o.type == "LIGHT"]:
                if (lo.matrix_world.translation.xy - xy).length < 0.5:
                    lights_gone += kill([lo])
    log("site: wall lanterns removed", lamps, "| objects cleared from the footprint", len(dead_spots) - lamps, "| lights removed", lights_gone)
    # foundation grows north with the building
    f = sc.objects.get("Site foundation")
    if f:
        for v in f.data.vertices:
            if (f.matrix_world @ v.co).y > 0:
                v.co.y += 5.0
        log("site: foundation now reaches y", round(max((f.matrix_world @ v.co).y for v in f.data.vertices), 2))


# ------------------------------------------------------------------ Task 2: rooms, walls, lobby, roof
def make_rooms():
    rooms = []

    def add(num, floor, o, u, v, W, D, door_u, win_u, kind):
        rooms.append(dict(num=num, floor=floor, o=Vector(o), u=Vector(u), v=Vector(v), W=W, D=D,
                          door_u=door_u, win_u=win_u, kind=kind))

    for floor, base in ((0, 100), (1, 200)):
        n = base
        for i in range(3):                                   # west wing, front -> back
            n += 1
            add(n, floor, (-WX0, WY0 + 6 * i), (0, 1), (-1, 0), 6.0, WX1 - WX0, 1.2, 4.6, "wing")
        n += 1
        add(n, floor, (-LOBX, RY0), (-1, 0), (0, 1), WX1 - LOBX, RY1 - RY0, 1.5, 5.0, "rear")
        if floor == 1:
            n += 1
            add(n, floor, (-LOBX, RY0), (1, 0), (0, 1), 2 * LOBX, RY1 - RY0, 2.5, 5.6, "suite")
        n += 1
        add(n, floor, (LOBX, RY0), (1, 0), (0, 1), WX1 - LOBX, RY1 - RY0, 1.5, 5.0, "rear")
        for i in range(3):                                   # east wing, back -> front
            n += 1
            add(n, floor, (WX0, WY1 - 6 * (i + 1)), (0, 1), (1, 0), 6.0, WX1 - WX0, 1.2, 4.6, "wing")
    nums = [r["num"] for r in rooms]
    assert len(rooms) == 17 and nums == list(range(101, 109)) + list(range(201, 210)), nums
    for r in rooms:
        r["rect"] = room_rect(r)
    for f in (0, 1):
        rs = [r for r in rooms if r["floor"] == f]
        for i, a in enumerate(rs):
            for b in rs[i + 1:]:
                assert not rects_hit(a["rect"], b["rect"], -0.01), (a["num"], b["num"])
    return rooms


def room_rect(r):
    p = [r["o"], r["o"] + r["u"] * r["W"], r["o"] + r["v"] * r["D"], r["o"] + r["u"] * r["W"] + r["v"] * r["D"]]
    return (min(q.x for q in p), min(q.y for q in p), max(q.x for q in p), max(q.y for q in p))


def at(r, u, v):
    return r["o"] + r["u"] * u + r["v"] * v


def floor_z(f):
    return GF if f == 0 else UF


LOBBY_RECTS = [(-LOBX, LOBY0, LOBX, RY0), (-LOBX, RY0, LOBX, RY1)]   # hall, back office (ground only)


def interior(rooms, f, x, y):
    if any(in_rect(x, y, r["rect"], -0.05) for r in rooms if r["floor"] == f):
        return True
    return f == 0 and any(in_rect(x, y, q, -0.05) for q in LOBBY_RECTS)


def wall_lines(rooms):
    lines = defaultdict(lambda: {"segs": [], "open": []})

    def add(f, p0, p1, openings=()):
        if abs(p0.x - p1.x) < 1e-6:     # runs along Y at x = const
            key, a0, a1 = (f, "x", round(p0.x, 3)), p0.y, p1.y
        else:
            key, a0, a1 = (f, "y", round(p0.y, 3)), p0.x, p1.x
        lines[key]["segs"].append((min(a0, a1), max(a0, a1)))
        lines[key]["open"] += list(openings)

    def along(r, u):
        p = at(r, u, 0)
        return p.y if abs(r["u"].y) > 0.5 else p.x

    for r in rooms:
        f, W, D = r["floor"], r["W"], r["D"]
        add(f, at(r, 0, 0), at(r, W, 0), [(along(r, r["door_u"]), 1.0, 0.0, 2.2, "door"),
                                          (along(r, r["win_u"]), 1.6, 0.9, 2.1, "win")])
        backs = [W / 2] if W < 9 else [W * 0.3, W * 0.7]
        add(f, at(r, 0, D), at(r, W, D), [(along(r, u), 1.6, 0.9, 2.1, "win") for u in backs])
        add(f, at(r, 0, 0), at(r, 0, D))
        add(f, at(r, W, 0), at(r, W, D))
    # lobby hall + back office (ground floor); the hall front is glazing, built separately
    add(0, Vector((-LOBX, LOBY0)), Vector((-LOBX, RY0)), [(7.5, 2.0, 0.9, 2.6, "win")])
    add(0, Vector((LOBX, LOBY0)), Vector((LOBX, RY0)), [(7.5, 2.0, 0.9, 2.6, "win")])
    add(0, Vector((-LOBX, RY0)), Vector((LOBX, RY0)), [(0.0, 1.2, 0.0, 2.4, "door")])
    add(0, Vector((-LOBX, RY1)), Vector((LOBX, RY1)), [(0.0, 1.6, 0.9, 2.1, "win")])
    add(0, Vector((-LOBX, RY0)), Vector((-LOBX, RY1)))
    add(0, Vector((LOBX, RY0)), Vector((LOBX, RY1)))
    merged = {}
    for key, L in lines.items():
        segs = sorted(L["segs"])
        out = [list(segs[0])]
        for a, b in segs[1:]:
            if a <= out[-1][1] + 0.01:
                out[-1][1] = max(out[-1][1], b)
            else:
                out.append([a, b])
        ops = {}
        for o in L["open"]:
            ops[round(o[0], 2)] = o
        merged[key] = (out, sorted(ops.values()))
    return merged


def build_walls(rooms, shell):
    lines = wall_lines(rooms)
    fac = {0: mat("Facade block 1"), 1: mat("Facade block 0")}
    plaster = flat("Room plaster", (0.86, 0.83, 0.78), 0.8)
    glass, frame, dframe = mat("Warm glazing"), mat("Charcoal frames"), mat("Parapet coping edge")
    n_open = 0
    for (f, axis, c), (ranges, ops) in sorted(lines.items()):
        z0 = floor_z(f)
        z1 = z0 + CEIL
        m = Mesh(f"Wall F{f + 1} {axis}={c}", shell, [fac[f], plaster, glass, frame, dframe])

        def face_mi(n, fc, f=f):
            if abs(n.z) > 0.5:
                return 0
            p = fc + n * 0.15
            return 1 if interior(rooms, f, p.x, p.y) else 0

        cuts = sorted({round(v, 4) for r in rooms if r["floor"] == f
                       for v in ((r["rect"][1], r["rect"][3]) if axis == "x" else (r["rect"][0], r["rect"][2]))} |
                      ({round(v, 4) for q in LOBBY_RECTS for v in ((q[1], q[3]) if axis == "x" else (q[0], q[2]))}
                       if f == 0 else set()))

        def B(a0, a1, za, zb, mi=None, depth=T):
            if a1 - a0 < 1e-4:
                return
            if mi is None:   # split where the room/outdoor side changes, so each face gets the right material
                inner = [v for v in cuts if a0 + 1e-4 < v < a1 - 1e-4]
                if inner:
                    pts = [a0] + inner + [a1]
                    for u0, u1 in zip(pts, pts[1:]):
                        B(u0, u1, za, zb, None, depth)
                    return
            if axis == "x":
                m.box(c - depth / 2, a0, za, c + depth / 2, a1, zb, mi=mi or 0, face_mi=None if mi is not None else face_mi)
            else:
                m.box(a0, c - depth / 2, za, a1, c + depth / 2, zb, mi=mi or 0, face_mi=None if mi is not None else face_mi)

        for a0, a1 in ranges:
            a0e, a1e = a0 - T / 2, a1 + T / 2
            cur = a0e
            for (oc, w, sill, head, kind) in ops:
                o0, o1 = oc - w / 2, oc + w / 2
                if o1 <= a0 or o0 >= a1:
                    continue
                fr = 0.06
                fm = 3 if kind == "win" else 4
                # the frame replaces the wall around the opening: nothing overlaps, so nothing flickers
                B(cur, o0 - fr, z0, z1)
                if sill > 0:
                    B(o0 - fr, o1 + fr, z0, z0 + sill - 0.05)
                    B(o0 - fr, o1 + fr, z0 + sill - 0.05, z0 + sill, mi=4, depth=T + 0.12)     # sill ledge
                B(o0 - fr, o1 + fr, z0 + head + fr, z1)
                B(o0 - fr, o0, z0 + sill, z0 + head + fr, mi=fm, depth=T + 0.04)
                B(o1, o1 + fr, z0 + sill, z0 + head + fr, mi=fm, depth=T + 0.04)
                B(o0, o1, z0 + head, z0 + head + fr, mi=fm, depth=T + 0.04)
                if kind == "win":
                    B(o0, o1, z0 + sill, z0 + sill + fr, mi=3, depth=T + 0.04)
                    B(o0, o1, z0 + sill + fr, z0 + head, mi=2, depth=0.02)
                n_open += 1
                cur = o1 + fr
            B(cur, a1e, z0, z1)
        m.finish()
    log("walls:", len(lines), "wall lines,", n_open, "doorways and windows")


def build_slabs(shell):
    carpet = flat("Room carpet", (0.32, 0.27, 0.36), 0.95)
    plaster = flat("Room plaster", (0.86, 0.83, 0.78), 0.8)
    deck, roofm = mat("Slate curb stone"), mat("Blue-black roof membrane")
    m = Mesh("Floor slabs", shell, [carpet, plaster, deck, roofm])

    def fm(top_mi):
        return lambda n, fc: top_mi if n.z > 0.5 else (1 if n.z < -0.5 else 2)

    def ext(k):   # grow by half a wall on outer edges only; the wings and lobby stop where the rear slab starts
        x0, y0, x1, y1 = FOOT[k]
        return x0 - T / 2, y0 - T / 2, x1 + T / 2, (y1 - T / 2 if k != "rear" else y1 + T / 2)

    for k in BUILDING:
        x0, y0, x1, y1 = ext(k)
        m.box(x0, y0, 0.05, x1, y1, GF, face_mi=fm(0))
        m.box(x0, y0, UF - SLAB, x1, y1, UF, face_mi=fm(2 if k == "lobby" else 0))
    for k in ROOF_RECTS:
        x0, y0, x1, y1 = ext(k)
        m.box(x0, y0, RF - SLAB, x1, y1, RF, face_mi=fm(3))
    m.finish()


OUTLINE = [(-WX1, WY0), (-WX0, WY0), (-WX0, RY0), (WX0, RY0), (WX0, WY0), (WX1, WY0), (WX1, RY1), (-WX1, RY1)]


def edges(poly):
    return [(Vector(poly[i]), Vector(poly[(i + 1) % len(poly)])) for i in range(len(poly))]


def strip(m, p0, p1, z0, z1, depth, mi=0, ext=0.0):
    if abs(p0.x - p1.x) < 1e-6:
        a, b = sorted((p0.y, p1.y))
        m.box(p0.x - depth / 2, a - ext, z0, p0.x + depth / 2, b + ext, z1, mi=mi)
    else:
        a, b = sorted((p0.x, p1.x))
        m.box(a - ext, p0.y - depth / 2, z0, b + ext, p0.y + depth / 2, z1, mi=mi)


def build_roof(shell):
    m = Mesh("Roof parapet", shell, [mat("Facade block 2"), mat("Blue parapet stone")])
    for p0, p1 in edges(OUTLINE):
        strip(m, p0, p1, RF, RF + 0.6, 0.25, 0, ext=0.125)
        strip(m, p0, p1, RF + 0.6, RF + 0.7, 0.4, 1, ext=0.2)
    # low parapet round the lobby roof terrace (in front of the rear walkway)
    for p0, p1 in ((Vector((-LOBX, LOBY0)), Vector((LOBX, LOBY0))), (Vector((-LOBX, LOBY0)), Vector((-LOBX, RY0 - WALK))),
                   (Vector((LOBX, LOBY0)), Vector((LOBX, RY0 - WALK)))):
        strip(m, p0, p1, UF, UF + 0.5, 0.25, 0, ext=0.125)
        strip(m, p0, p1, UF + 0.5, UF + 0.58, 0.35, 1, ext=0.17)
    m.finish()


def build_lobby(shell, rooms_col):
    lob = coll("Lobby", rooms_col)
    glass, frame = mat("Warm glazing"), mat("Charcoal frames")
    walnut, slate = mat("Office walnut"), mat("Slate curb stone")
    fabric = flat("Lobby teal fabric", (0.08, 0.35, 0.38), 0.9)
    m = Mesh("Lobby glazing", shell, [glass, frame, mat("Facade block 2"), mat("Crimson woven mat")])
    y = LOBY0
    m.box(-LOBX + 0.1, y - 0.01, GF + 0.1, -1.0, y + 0.01, 2.95, mi=0)
    m.box(1.0, y - 0.01, GF + 0.1, LOBX - 0.1, y + 0.01, 2.95, mi=0)
    m.box(-1.0, y - 0.01, 2.65, 1.0, y + 0.01, 2.95, mi=0)
    for x in (-LOBX + 0.05, -2.5, -1.0, 1.0, 2.5, LOBX - 0.05):
        m.box(x - 0.05, y - 0.06, GF, x + 0.05, y + 0.06, 3.0, mi=1)
    m.box(-LOBX, y - 0.06, GF, LOBX, y + 0.06, GF + 0.1, mi=1)
    m.box(-1.0, y - 0.06, 2.6, 1.0, y + 0.06, 2.65, mi=1)
    m.box(-LOBX, y - 0.06, 2.95, LOBX, y + 0.06, 3.05, mi=1)
    m.box(-LOBX - 0.2, y - 0.3, 3.05, LOBX + 0.2, y + 0.1, 3.9, mi=2)          # fascia under the marquee
    m.box(-1.0, y - 0.9, 0.05, 1.0, y - 0.1, 0.215, mi=3)                      # entrance mat
    m.finish()
    f = Mesh("Lobby furniture", lob, [walnut, fabric, slate, flat("Lobby screen", (0.02, 0.02, 0.03), 0.3,
                                                                  emit=((0.2, 0.5, 1.0), 2.0))])
    f.box(-LOBX + 0.15, LOBY0 + 0.15, GF, LOBX - 0.15, RY0 - 0.15, GF + 0.02, mi=0)   # hall floor
    f.box(-LOBX + 0.15, RY0 + 0.15, GF, LOBX - 0.15, RY1 - 0.15, GF + 0.02, mi=0)     # office floor
    f.box(-1.8, 8.2, GF + 0.02, 1.8, 8.8, GF + 1.05, mi=0)                             # reception desk
    f.box(-1.9, 8.15, GF + 1.05, 1.9, 8.85, GF + 1.1, mi=2)
    f.box(-0.3, 8.45, GF + 1.1, 0.3, 8.5, GF + 1.5, mi=3)                              # check-in screen
    f.box(-LOBX + 0.15, 5.5, GF + 0.02, -LOBX + 0.95, 7.5, GF + 0.45, mi=1)            # sofa seat
    f.box(-LOBX + 0.15, 5.5, GF + 0.45, -LOBX + 0.35, 7.5, GF + 0.95, mi=1)            # sofa back
    f.box(-2.8, 6.0, GF + 0.02, -2.0, 7.0, GF + 0.42, mi=0)                            # coffee table
    for cy in (5.6, 7.0):                                                               # two armchairs
        f.box(2.7, cy, GF + 0.02, 3.6, cy + 0.9, GF + 0.45, mi=1)
        f.box(3.4, cy, GF + 0.45, 3.6, cy + 0.9, GF + 0.95, mi=1)
    f.box(-1.0, 15.5, GF + 0.02, 1.0, 16.3, GF + 0.77, mi=0)                           # office desk
    f.box(1.9, RY1 - 0.5, GF + 0.02, 3.7, RY1 - 0.15, GF + 2.0, mi=0)                  # shelf
    f.finish()
    for x in (-2.0, 2.0):
        point_light(f"Lobby light {x:+.0f}", (x, 7.5, UF - SLAB - 0.3), 120, collection=lob)
    point_light("Office light", (0, 14.0, UF - SLAB - 0.3), 60, collection=lob)
    log("LOBBY ok")


# ------------------------------------------------------------------ Task 3: walkways, balconies, stairs
WALK_RECTS = ("walk_w", "walk_e", "walk_rw", "walk_re")


def build_walkways(ext):
    deck, steel = mat("Slate curb stone"), mat("Charcoal frames")
    glow = mat("Warm lantern glass")
    m = Mesh("Walkways and balconies", ext, [deck, steel, glow, mat("Facade block 3")])
    for k in WALK_RECTS:
        x0, y0, x1, y1 = FOOT[k]
        m.box(x0, y0, 0.05, x1, y1, GF, mi=0)                    # ground walkway paving
        m.box(x0, y0, UF - SLAB, x1, y1, UF, mi=0)               # upper balcony
    # landing strip between the balcony and the top tread
    for s in (-1, 1):
        m.box(s * WX0, STAIR_Y0, UF - SLAB, s * (WX0 + 0.42), STAIR_Y1, UF, mi=0)
    # posts under the balcony edge and balcony railings
    rails = [((-(WX0 - WALK), STAIR_Y0), (-(WX0 - WALK), RY0 - WALK)), (((WX0 - WALK), STAIR_Y0), ((WX0 - WALK), RY0 - WALK)),
             ((-(WX0 - WALK), RY0 - WALK), (-LOBX, RY0 - WALK)), ((LOBX, RY0 - WALK), ((WX0 - WALK), RY0 - WALK)),
             ((-WX0 - 0.42, STAIR_Y0), (-(WX0 - WALK), STAIR_Y0)), ((WX0 + 0.42, STAIR_Y0), ((WX0 - WALK), STAIR_Y0))]
    placed = set()

    def post(p, r, z0, z1, mi):
        key = (round(p.x, 2), round(p.y, 2), r)
        if key not in placed:
            placed.add(key)
            m.box(p.x - r, p.y - r, z0, p.x + r, p.y + r, z1, mi=mi)

    for (ax, ay), (bx, by) in rails:
        p0, p1 = Vector((ax, ay)), Vector((bx, by))
        L = (p1 - p0).length
        d = (p1 - p0) / L
        inset = Vector((0, 0))
        for i in range(int(L // 1.5) + 1):
            p = p0 + d * min(i * 1.5, L)
            post(p, 0.03, UF, UF + 1.0, 1)
        strip(m, p0, p1, UF + 0.95, UF + 1.02, 0.07, 1, ext=0.03)
        strip(m, p0, p1, UF + 0.48, UF + 0.52, 0.04, 1)
        if not (abs(ay - STAIR_Y0) < 1e-6 and abs(by - STAIR_Y0) < 1e-6):   # posts that hold the balcony up
            for i in range(int(L // 3.0) + 1):
                post(p0 + d * min(i * 3.0, L) + inset, 0.1, GF, UF - SLAB, 3)
        # downlights under the balcony every 3 m
        for i in range(int(L // 3.0)):
            p = p0 + d * (i * 3.0 + 1.5)
            q = p + Vector((0.75 if ax > 0 and abs(ax - bx) < 1e-6 else (-0.75 if abs(ax - bx) < 1e-6 else 0),
                            0.75 if abs(ay - by) < 1e-6 and ay > 0 else 0))
            m.box(q.x - 0.15, q.y - 0.15, UF - SLAB - 0.03, q.x + 0.15, q.y + 0.15, UF - SLAB, mi=2)
    m.finish()
    log("walkways: ground paving + balcony on", len(WALK_RECTS), "runs,", len(rails), "railings")


def build_stairs(ext):
    rise = (UF - GF) / RISERS
    tread = 0.32
    tops = {}
    for s in (-1, 1):
        name = "West" if s < 0 else "East"
        m = Mesh(f"{name} stair", ext, [mat("Slate curb stone"), mat("Charcoal frames")])
        top = None
        for i in range(1, RISERS):
            a = WX1 - (i - 1) * tread
            b = WX1 - i * tread
            z = GF + i * rise
            m.box(s * a, STAIR_Y0 + 0.08, z - 0.05, s * b, STAIR_Y1 - 0.08, z, mi=0)
            top = z
        last_x = WX1 - (RISERS - 1) * tread
        for y0, y1 in ((STAIR_Y0, STAIR_Y0 + 0.08), (STAIR_Y1 - 0.08, STAIR_Y1)):   # stringers
            pts = [(WX1 + 0.1, 0.05), (last_x, UF - 0.3), (last_x, UF), (WX1 + 0.1, GF + 0.3)]
            if s < 0:
                pts = [(-x, z) for x, z in pts][::-1]
            m.prism_xz(pts, y0, y1, mi=1)
        # sloped handrail + posts on the open side
        for i in range(1, RISERS, 4):
            x = WX1 - (i - 0.5) * tread
            z = GF + i * rise
            m.box(s * (x - 0.03), STAIR_Y0 + 0.01, z, s * (x + 0.03), STAIR_Y0 + 0.07, z + 0.95, mi=1)
        rail = [(WX1 - 0.2, GF + rise + 0.9), (last_x, UF + 0.9), (last_x, UF + 0.97), (WX1 - 0.2, GF + rise + 0.97)]
        if s < 0:
            rail = [(-x, z) for x, z in rail][::-1]
        m.prism_xz(rail, STAIR_Y0 + 0.01, STAIR_Y0 + 0.07, mi=1)
        m.box(s * WX0, STAIR_Y0 - 0.02, 0.05, s * WX1, STAIR_Y1 + 0.1, GF, mi=0)   # pad under the stair
        m.finish()
        tops[name] = top + rise
        assert abs(top + rise - UF) < 0.02, (name, top + rise)
    log("STAIRS top", ", ".join(f"{k} {v:.2f}" for k, v in tops.items()))


# ------------------------------------------------------------------ Task 4: blockout interiors
def furnish(r, parent):
    c = coll(f"Room {r['num']}", parent)
    f0 = floor_z(r["floor"])
    W, D = r["W"], r["D"]
    walnut = mat("Office walnut")
    bedding = flat("Bedding white", (0.92, 0.9, 0.86), 0.85)
    throw = flat("Bed throw crimson", (0.5, 0.06, 0.1), 0.9)
    tile = flat("Bathroom tile", (0.8, 0.84, 0.86), 0.3)
    porcelain = flat("Porcelain", (0.95, 0.95, 0.95), 0.2)
    screen = flat("TV screen", (0.01, 0.01, 0.015), 0.15)
    fabric = flat("Lobby teal fabric", (0.08, 0.35, 0.38), 0.9)
    m = Mesh(f"Room {r['num']} furniture", c, [walnut, bedding, throw, tile, porcelain, screen, fabric])

    def B(u0, v0, z0, u1, v1, z1, mi):
        a, b = at(r, u0, v0), at(r, u1, v1)
        m.box(a.x, a.y, f0 + z0, b.x, b.y, f0 + z1, mi=mi)

    back = D - T / 2

    def bed(uc):
        B(uc - 0.8, back - 2.0, 0.0, uc + 0.8, back, 0.35, 0)
        B(uc - 0.8, back - 2.0, 0.35, uc + 0.8, back - 0.1, 0.58, 1)
        B(uc - 0.82, back - 1.2, 0.58, uc + 0.82, back - 2.02, 0.62, 2)    # throw over the foot
        B(uc - 0.65, back - 0.55, 0.58, uc + 0.65, back - 0.2, 0.7, 1)     # pillows
        B(uc - 0.85, back - 0.08, 0.0, uc + 0.85, back, 0.85, 0)           # headboard (under the window sill)

    def nightstand(uc):
        B(uc - 0.25, back - 0.45, 0.0, uc + 0.25, back, 0.55, 0)

    bath_u0 = W - T / 2 - 2.0
    bath_v0 = back - 2.5
    beds = [2.0] if r["kind"] == "wing" else ([2.0, 4.4] if r["kind"] == "suite" else [2.0, 5.8])
    for uc in beds:
        bed(uc)
    nightstand(0.6)
    if len(beds) > 1:
        nightstand((beds[0] + beds[1]) / 2)
    # dresser + TV on the door wall, facing the beds
    dc = r["door_u"] + 1.7
    B(dc - 0.6, T / 2 + 0.02, 0.0, dc + 0.6, T / 2 + 0.52, 0.8, 0)
    B(dc - 0.1, T / 2 + 0.15, 0.8, dc + 0.1, T / 2 + 0.3, 0.86, 0)
    B(dc - 0.5, T / 2 + 0.2, 0.86, dc + 0.5, T / 2 + 0.25, 1.45, 5)
    # armchair by the window (the suite's sofa sits there, so its chair goes in the other corner)
    cu = 1.0 if r["kind"] == "suite" else r["win_u"]
    B(cu - 0.4, 1.4, 0.0, cu + 0.4, 2.1, 0.45, 6)
    B(cu - 0.4, 2.0, 0.45, cu + 0.4, 2.1, 0.9, 6)
    if r["kind"] != "wing":   # sofa + low table in the big rooms
        B(W - 4.6, 1.0, 0.0, W - 2.6, 1.85, 0.45, 6)
        B(W - 4.6, 1.0, 0.45, W - 2.6, 1.2, 0.9, 6)
        B(W - 4.2, 2.3, 0.0, W - 3.0, 2.9, 0.4, 0)
    # bathroom corner: tiled floor, two thin walls (doorway gap 0.8 m), toilet, shower tray, sink
    B(bath_u0, bath_v0, 0.0, W - T / 2, back, 0.012, 3)
    gap0, gap1 = bath_u0 + 0.35, bath_u0 + 1.15
    B(bath_u0, bath_v0 - 0.05, 0.012, gap0, bath_v0 + 0.05, CEIL, 3)
    B(gap1, bath_v0 - 0.05, 0.012, W - T / 2, bath_v0 + 0.05, CEIL, 3)
    B(gap0, bath_v0 - 0.05, 2.1, gap1, bath_v0 + 0.05, CEIL, 3)
    B(bath_u0 - 0.05, bath_v0, 0.012, bath_u0 + 0.05, back, CEIL, 3)
    B(bath_u0 + 0.3, back - 0.7, 0.012, bath_u0 + 0.75, back - 0.05, 0.45, 4)
    B(bath_u0 + 0.3, back - 0.2, 0.45, bath_u0 + 0.75, back - 0.05, 0.85, 4)
    B(W - T / 2 - 0.9, back - 0.95, 0.012, W - T / 2 - 0.02, back - 0.02, 0.09, 4)
    B(bath_u0 + 0.06, bath_v0 + 0.6, 0.75, bath_u0 + 0.5, bath_v0 + 1.1, 0.9, 4)
    m.finish()
    # ceiling light, number plate + text, doormat, sconce and its light, wall AC unit (outside)
    p = at(r, W / 2, D / 2)
    point_light(f"Room {r['num']} light", (p.x, p.y, f0 + CEIL - 0.3), 70, collection=c)
    out = Mesh(f"Room {r['num']} door kit", c, [mat("Dark bronze handles"), mat("Crimson woven mat"),
                                                 mat("Warm lantern glass"), mat("Galvanized equipment")])

    def O(u0, v0, z0, u1, v1, z1, mi):
        a, b = at(r, u0, v0), at(r, u1, v1)
        out.box(a.x, a.y, f0 + z0, b.x, b.y, f0 + z1, mi=mi)

    du = r["door_u"]
    O(du - 0.95, -T / 2 - 0.02, 1.45, du - 0.65, -T / 2, 1.65, 0)          # number plate
    O(du - 0.45, -T / 2 - 0.55, 0.0, du + 0.45, -T / 2 - 0.05, 0.015, 1)    # doormat
    O(du + 0.7, -T / 2 - 0.1, 1.95, du + 0.85, -T / 2, 2.25, 2)              # sconce
    O(r["win_u"] - 0.35, -T / 2 - 0.3, 0.3, r["win_u"] + 0.35, -T / 2, 0.75, 3)   # AC unit
    out.finish()
    s = at(r, du + 0.78, -0.45)
    point_light(f"Room {r['num']} door light", (s.x, s.y, f0 + 2.1), 18, radius=0.05, shadow=False, collection=c)
    plate = at(r, du - 0.8, -T / 2 - 0.025)
    cu = bpy.data.curves.new(f"Room {r['num']} number", "FONT")
    cu.body, cu.size, cu.align_x, cu.align_y = str(r["num"]), 0.11, "CENTER", "CENTER"
    cu.extrude = 0.004
    cu.materials.append(mat("Safety yellow"))
    t = bpy.data.objects.new(f"Room {r['num']} number", cu)
    t.location = (plate.x, plate.y, f0 + 1.55)
    face = -r["v"]                                   # text faces out of the room
    t.rotation_euler = (math.pi / 2, 0, math.atan2(face.y, face.x) + math.pi / 2)
    c.objects.link(t)


# ------------------------------------------------------------------ Task 5: exterior detail
def build_detail(ext):
    m = Mesh("Ice and vending", ext, [flat("Ice machine white", (0.85, 0.88, 0.9), 0.35),
                                      flat("Vending red", (0.6, 0.05, 0.06), 0.4),
                                      flat("Vending glow", (0.9, 0.95, 1.0), 0.2, emit=((0.6, 0.85, 1.0), 4.0)),
                                      mat("Charcoal frames")])
    for s in (-1, 1):
        y0, y1 = STAIR_Y1 - 0.75, STAIR_Y1 - 0.02
        m.box(s * 10.6, y0, GF, s * 11.6, y1, GF + 1.9, mi=1)                  # vending machine
        m.box(s * 10.75, y0 - 0.01, GF + 0.6, s * 11.45, y0, GF + 1.75, mi=2)   # lit front
        m.box(s * 11.8, y0 + 0.05, GF, s * 12.6, y1, GF + 1.75, mi=0)          # ice machine
        m.box(s * 11.9, y0 + 0.04, GF + 1.2, s * 12.5, y0 + 0.05, GF + 1.6, mi=3)
        point_light(f"Vending glow {'W' if s < 0 else 'E'}", (s * 11.1, y0 - 0.5, GF + 1.2), 25,
                    colr=(0.6, 0.85, 1.0), shadow=False, collection=ext)
    m.finish()
    b = Mesh("Base course and floor band", ext, [mat("Facade block 3"), mat("Blue parapet stone")])
    outer = [((-WX1, WY0), (-WX1, RY1)), ((WX1, WY0), (WX1, RY1)), ((-WX1, RY1), (WX1, RY1)),
             ((-WX1, WY0), (-WX0, WY0)), ((WX0, WY0), (WX1, WY0))]
    for (ax, ay), (bx, by) in outer:
        p0, p1 = Vector((ax, ay)), Vector((bx, by))
        if abs(ax - bx) < 1e-6:
            out = Vector((1 if ax > 0 else -1, 0))
        else:
            out = Vector((0, 1 if ay > 0 else -1))
        for z0, z1, proud, mi in ((0.05, GF + 0.35, 0.04, 0), (UF - SLAB - 0.05, UF + 0.1, 0.07, 1)):
            # from 2 cm inside the outer wall face to `proud` outside it; ends run round the corners
            depth = proud + 0.02
            shift = out * (T / 2 - 0.02 + depth / 2)
            strip(b, p0 + shift, p1 + shift, z0, z1, depth, mi, ext=T / 2 + proud)
    b.finish()
    s = Mesh("Front sidewalk", ext, [mat("Slate curb stone")])
    s.box(-(WX0 - WALK), LOBY0 - 0.6, 0.05, WX0 - WALK, LOBY0, GF, mi=0)
    s.finish()
    log("detail: ice + vending under both stairs, base course, floor band, front sidewalk")


# ------------------------------------------------------------------ Task 6: checks
def self_flush(objs=None):
    """Same-object faces on one plane, facing the same way, different materials, overlapping: they flicker.
    (ftm.find_coplanar only compares different objects.)"""
    bad = []
    for o in objs or [o for o in sc.objects if o.type == "MESH"]:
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
                        bad.append((o.name, key))
    return bad


def check_motel(rooms):
    ftm.fix_normals()
    ftm.fix_coplanar()
    ftm.fix_coplanar()
    left, _ = ftm.find_coplanar(ftm.placements())
    dg = bpy.context.evaluated_depsgraph_get()
    inverted = []
    for o in sc.objects:
        if o.type != "MESH":
            continue
        bm = bmesh.new()
        bm.from_object(o, dg)
        if bm.faces and not any(e.is_boundary for e in bm.edges) and bm.calc_volume(signed=True) < -1e-6:
            inverted.append(o.name)
        bm.free()
    extreme = [o.name for o in sc.objects if o.type == "MESH" and not o.name.startswith(BIG_GROUND)
               and (world_bbox(o)[0].z < -0.5 or world_bbox(o)[1].z > RF + 5.0)]
    site = [o for o in objs_in("01 •") + objs_in("05 •") + objs_in("06 •") if o.type == "MESH"
            and not o.name.startswith(BIG_GROUND)]
    inside = []
    for o in site:
        a, b = world_bbox(o)
        cx, cy = (a.x + b.x) / 2, (a.y + b.y) / 2
        if a.z < UF and any(in_rect(cx, cy, FOOT[k], -0.3) for k in BUILDING):
            inside.append(o.name)
    selfl = self_flush()
    res = dict(rooms=len(rooms), inverted=len(inverted), flush=len(left), self_flush=len(selfl), extreme=len(extreme),
               inside=len(inside))
    log("CHECK", res)
    for n in (inverted[:5] + extreme[:5] + inside[:10] + sorted(set(b[0] for b in selfl))[:10]):
        log("   offender:", n)
    for r in rooms:
        log(f"   room {r['num']}: {r['W']:.1f} x {r['D']:.1f} m ({r['kind']})")
    return res


def shadow_pool():
    if hasattr(sc.eevee, "shadow_pool_size"):
        sc.eevee.shadow_pool_size = "1024"


# ------------------------------------------------------------------ main
def build(out, stage):
    demolish()
    roof = roof_items()
    place_roof_items(roof)
    clear_site(roof)   # roof is only used by identity there, so dropped (deleted) entries are harmless
    for c in list(cols_starting("02 •") + cols_starting("04 •")):   # old shell + glazing: emptied by demolish
        if not c.all_objects and not c.children:
            bpy.data.collections.remove(c)
    rooms = make_rooms()
    if stage >= 2:
        shell = coll("02 • Building shell (rebuilt)")
        rooms_col = coll("08 • Rooms")
        build_walls(rooms, shell)
        build_slabs(shell)
        build_roof(shell)
        build_lobby(shell, rooms_col)
        log("ROOMS", len(rooms))
    if stage >= 3:
        ext = coll("09 • Walkways, stairs and detail")
        build_walkways(ext)
        build_stairs(ext)
    if stage >= 4:
        for r in rooms:
            furnish(r, rooms_col)
        log("FURNISHED", len(rooms))
    if stage >= 5:
        build_detail(ext)
    shadow_pool()
    bad = False
    if stage >= 6:
        res = check_motel(rooms)
        bad = res["rooms"] != 17 or any(res[k] for k in ("inverted", "flush", "self_flush", "extreme", "inside"))
    bpy.ops.wm.save_as_mainfile(filepath=out, copy=False)
    log("saved", out)
    if bad:
        raise SystemExit("MOTEL CHECK FAILED")


RENDER_ONLY = ("Night render surround", "Blue moonlight key", "Cool front fill")


def swap(motel_path, out):
    col = bpy.data.collections["LOC - Triple T Motel"]
    old = list(col.all_objects)
    for ch in list(col.children_recursive):
        bpy.data.collections.remove(ch)
    log("swap: removed", kill(old), "old motel objects")
    with bpy.data.libraries.load(motel_path, link=False) as (src, dst):
        dst.collections = list(src.collections)
    n = 0
    tops = [c for c in dst.collections if c is not None]
    child_names = {ch.name for c in tops for ch in c.children}
    for c in tops:
        if c.name not in child_names:
            col.children.link(c)
    bpy.context.view_layer.update()   # appended objects read identity matrix_world until this runs
    for o in list(col.all_objects):
        if o.type == "CAMERA" or o.name.startswith(RENDER_ONLY):   # the town copy never had the render rig
            for uc in list(o.users_collection):
                uc.objects.unlink(o)
            bpy.data.objects.remove(o)
        else:
            n += 1
    log("swap: appended", n, "objects in", len(tops), "collections")
    ftm.fix_normals()
    ftm.fix_coplanar()
    ftm.fix_coplanar()
    if hasattr(sc.eevee, "shadow_pool_size"):
        sc.eevee.shadow_pool_size = "1024"
    bpy.ops.wm.save_as_mainfile(filepath=out, copy=False)
    log("saved", out)


if ARGS[0] == "check":   # read-only: same-object flicker count on an existing file
    selfl = self_flush()
    log("SELF_FLUSH", len(selfl), sorted(set(b[0].split(".")[0] for b in selfl)))
elif ARGS[0] == "build":
    build(ARGS[1], int(ARGS[2]) if len(ARGS) > 2 else 6)
elif ARGS[0] == "swap":
    swap(ARGS[1], ARGS[2])
