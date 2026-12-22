"""Fix pass for the Meshy town map (Town-Map-v3.blend; the fixed map is saved back under the same name).

Run:  blender -b Town-Map-v3.blend --python-exit-code 1 -P fix_town_map.py -- <out.blend>

What it fixes (each step prints what it changed):
  1. Roads: the 8 road boxes overlapped at every crossing with their top faces at the same height
     (z-fighting: the asphalt flickered / switched pattern depending on the camera angle). They are
     rebuilt as ONE mesh covering the same area, with no hidden faces inside.
  2. Inside-out meshes: closed meshes whose normals pointed inwards (shrubs, the paved slab, exit
     arrows, shop details). With backface culling (Roblox, game engines) these vanish from the
     front and only show from behind. Normals are recalculated to point outwards.
  3. Road markings: crosswalk bars and arrows sat exactly on the road surface; lifted 3 mm.
  4. Coplanar overlaps: any two surfaces of different materials lying in the same plane and
     overlapping (another z-fighting source) get the smaller object nudged 3 mm out of the plane.
  5. Misplaced objects: two palms standing in the middle of the south cross road are moved onto
     the pavement; four tool-cart casters 6 m underground in the Tuning Shop are put back under
     their cart (they were turned about the shop origin instead of about themselves).
  6. Tweaks: the South-west flats get the roof neon strip every other tower has; every 3D view's
     near clip goes from 0.01 to 0.1 m so the viewport itself stops z-fighting at a distance; the
     Eevee shadow pool is doubled so the 48 lights' shadows stop dropping out as the view turns.
"""
import sys
from collections import defaultdict

import bmesh
import bpy
from mathutils import Matrix, Vector

sc = bpy.context.scene
NUDGE = 0.003


def log(*a):
    print("FIX", *a)


def world_bbox(o, M=None):
    M = M or o.matrix_world
    p = [M @ Vector(c) for c in o.bound_box]
    return (Vector((min(q.x for q in p), min(q.y for q in p), min(q.z for q in p))),
            Vector((max(q.x for q in p), max(q.y for q in p), max(q.z for q in p))))


# ---------------------------------------------------------------- 1. roads -> one mesh
def merge_roads():
    roads = sorted((o for o in sc.objects if o.type == "MESH" and o.name.startswith("City road")),
                   key=lambda o: o.name)
    rects = []
    z0 = z1 = None
    for o in roads:
        mn, mx = world_bbox(o)
        rects.append((mn.x, mn.y, mx.x, mx.y))
        z0, z1 = mn.z, mx.z
    xs = sorted({round(v, 4) for r in rects for v in (r[0], r[2])})
    ys = sorted({round(v, 4) for r in rects for v in (r[1], r[3])})

    def covered(i, j):
        cx, cy = (xs[i] + xs[i + 1]) / 2, (ys[j] + ys[j + 1]) / 2
        return any(r[0] < cx < r[2] and r[1] < cy < r[3] for r in rects)

    cells = {(i, j) for i in range(len(xs) - 1) for j in range(len(ys) - 1) if covered(i, j)}
    keep = roads[0]
    inv = keep.matrix_world.inverted()
    bm = bmesh.new()
    vt, vb = {}, {}

    def v(i, j, top):
        d = vt if top else vb
        if (i, j) not in d:
            d[(i, j)] = bm.verts.new(inv @ Vector((xs[i], ys[j], z1 if top else z0)))
        return d[(i, j)]

    for (i, j) in cells:
        bm.faces.new((v(i, j, 1), v(i + 1, j, 1), v(i + 1, j + 1, 1), v(i, j + 1, 1)))
        bm.faces.new((v(i, j + 1, 0), v(i + 1, j + 1, 0), v(i + 1, j, 0), v(i, j, 0)))
        # side walls only where the neighbour cell is empty
        for (di, dj, a, b) in ((0, -1, (i, j), (i + 1, j)), (1, 0, (i + 1, j), (i + 1, j + 1)),
                               (0, 1, (i + 1, j + 1), (i, j + 1)), (-1, 0, (i, j + 1), (i, j))):
            if (i + di, j + dj) not in cells:
                bm.faces.new((v(*a, 1), v(*a, 0), v(*b, 0), v(*b, 1)))
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    # merge the per-cell quads of each flat region so the mesh stays light
    bmesh.ops.dissolve_limit(bm, angle_limit=0.01, verts=bm.verts, edges=bm.edges)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(keep.data.name)
    bm.to_mesh(me)
    bm.free()
    for m in keep.data.materials:
        me.materials.append(m)
    keep.data = me
    for o in roads[1:]:
        bpy.data.objects.remove(o, do_unlink=True)
    log("roads: merged", len(roads), "boxes into", keep.name, "with", len(me.polygons), "faces")


# ---------------------------------------------------------------- 2. inside-out meshes
def fix_normals():
    fixed = defaultdict(int)
    for me in bpy.data.meshes:
        if me.users == 0:
            continue
        bm = bmesh.new()
        bm.from_mesh(me)
        if not bm.faces or any(e.is_boundary for e in bm.edges):
            bm.free()
            continue  # open surfaces (window planes, fronds) have no inside/outside
        before = [f.normal.copy() for f in bm.faces]
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        changed = sum(1 for f, n in zip(bm.faces, before) if f.normal.dot(n) < 0)
        if changed:
            bm.to_mesh(me)
            me.update()
            fixed[me.name.split(".")[0]] += 1
        bm.free()
    log("normals: fixed", sum(fixed.values()), "meshes:", dict(fixed))


# ---------------------------------------------------------------- 3. road markings
def lift_markings():
    n = 0
    for o in sc.objects:
        if o.name.startswith(("Crosswalk bar", "Exit arrow", "Inbound arrow")):
            o.location.z += NUDGE
            n += 1
    log("markings: lifted", n, "crosswalk bars / arrows by", NUDGE, "m")


# ---------------------------------------------------------------- 4. coplanar overlaps
def placements():
    """(object, world matrix, instancing empty or None) for every mesh, shops included."""
    out = [(o, o.matrix_world.copy(), None) for o in sc.objects if o.type == "MESH"]
    for e in sc.objects:
        if e.type == "EMPTY" and e.instance_collection:
            col = e.instance_collection
            base = e.matrix_world @ Matrix.Translation(-col.instance_offset)
            out += [(o, base @ o.matrix_world, e) for o in col.all_objects if o.type == "MESH"]
    return out


def find_coplanar(pl):
    dg = bpy.context.evaluated_depsgraph_get()
    buckets = defaultdict(list)
    size = {}
    for idx, (o, M, _) in enumerate(pl):
        bm = bmesh.new()
        bm.from_object(o, dg)
        bm.transform(M)
        bm.normal_update()
        mn, mx = world_bbox(o, M)
        size[idx] = (mx - mn).length
        mats = [m.name if m else "" for m in o.data.materials] or [""]
        for f in bm.faces:
            if f.calc_area() < 0.01:
                continue
            nrm = f.normal
            for ax in (2, 0, 1):
                if abs(nrm[ax]) > 0.999 and not (ax == 2 and nrm[ax] < 0):  # undersides sit on the ground, unseen
                    c = f.calc_center_median()
                    o1, o2 = [a for a in (0, 1, 2) if a != ax]
                    u = [vv.co[o1] for vv in f.verts]
                    w = [vv.co[o2] for vv in f.verts]
                    poly = list(zip(u, w))
                    if nrm[ax] < 0:
                        poly.reverse()  # keep every polygon counter-clockwise in (u, w)
                    buckets[(ax, nrm[ax] > 0, round(c[ax] * 400))].append(
                        (idx, mats[min(f.material_index, len(mats) - 1)], min(u), min(w), max(u), max(w), c[ax], poly))
                    break
        bm.free()
    edges = {}
    for (ax, pos, k), lst in buckets.items():
        cand = lst + buckets.get((ax, pos, k + 1), [])
        for a in lst:
            for b in cand:
                if a[0] >= b[0] or a[1] == b[1] or abs(a[6] - b[6]) > 0.0012:  # truly flush, different paint
                    continue
                ou = min(a[4], b[4]) - max(a[2], b[2])
                ow = min(a[5], b[5]) - max(a[3], b[3])
                if ou > 0.03 and ow > 0.03 and overlap_area(a[7], b[7]) > 0.005:
                    d = Vector((0, 0, 0))
                    d[ax] = 1.0 if pos else -1.0
                    edges[(a[0], b[0], ax, pos)] = d
    return edges, size


def _area(poly):
    return 0.5 * sum(poly[i - 1][0] * poly[i][1] - poly[i][0] * poly[i - 1][1] for i in range(len(poly)))


def _ccw(poly):
    return poly if _area(poly) >= 0 else poly[::-1]


def overlap_area(p, q):
    """Area shared by two convex polygons (Sutherland-Hodgman clip of p by q)."""
    out = _ccw(p)
    q = _ccw(q)
    for i in range(len(q)):
        a, b = q[i - 1], q[i]
        inp, out = out, []
        if not inp:
            return 0.0

        def inside(pt):
            return (b[0] - a[0]) * (pt[1] - a[1]) - (b[1] - a[1]) * (pt[0] - a[0]) >= -1e-9

        def cross(p1, p2):
            x1, y1 = p1
            x2, y2 = p2
            dx, dy = x2 - x1, y2 - y1
            ex, ey = b[0] - a[0], b[1] - a[1]
            den = dx * ey - dy * ex
            if abs(den) < 1e-12:
                return p2
            t = ((a[0] - x1) * ey - (a[1] - y1) * ex) / den
            return (x1 + t * dx, y1 + t * dy)

        for j in range(len(inp)):
            cur, prev = inp[j], inp[j - 1]
            if inside(cur):
                if not inside(prev):
                    out.append(cross(prev, cur))
                out.append(cur)
            elif inside(prev):
                out.append(cross(prev, cur))
    return abs(_area(out)) if len(out) >= 3 else 0.0


def family(name):
    return name.split(".")[0]


def fix_coplanar():
    """Each flush pair gets exactly one 3 mm push, never a chain of them: within a family of
    identical pieces (alternating curb stones, crossing hatch stripes) every other piece is pushed;
    otherwise the smaller object of the pair moves."""
    pl = placements()
    edges, size = find_coplanar(pl)
    # 2-colour each family's flush graph so neighbours alternate
    adj = defaultdict(set)
    for (i, j, ax, pos) in edges:
        if family(pl[i][0].name) == family(pl[j][0].name):
            adj[i].add(j)
            adj[j].add(i)
    colour = {}
    for start in adj:
        if start in colour:
            continue
        colour[start] = 0
        stack = [start]
        while stack:
            n = stack.pop()
            for m in adj[n]:
                if m not in colour:
                    colour[m] = 1 - colour[n]
                    stack.append(m)
    push = defaultdict(lambda: Vector((0, 0, 0)))
    for (i, j, ax, pos), d in edges.items():
        if i in push and push[i][ax] or j in push and push[j][ax]:
            continue  # one of them already moved off this plane
        if family(pl[i][0].name) == family(pl[j][0].name) and colour.get(i) != colour.get(j):
            mover = i if colour[i] == 1 else j
        else:
            mover = i if size[i] <= size[j] else j
        push[mover][ax] = d[ax]
    shown = 0
    for idx, d in push.items():
        o, _, e = pl[idx]
        delta = d * NUDGE
        if e is not None:
            delta = e.matrix_world.to_3x3().inverted() @ delta
        o.matrix_world = Matrix.Translation(delta) @ o.matrix_world
        if shown < 25:
            log("  coplanar:", o.name, ("in " + e.name) if e else "", "moved", tuple(round(x, 3) for x in d * NUDGE))
            shown += 1
    left, _ = find_coplanar(placements())
    log("coplanar:", len(edges), "flush pairs,", len(push), "objects moved 3 mm, still flush afterwards:", len(left))
    for (i, j, ax, pos) in list(left)[:10]:
        log("   left:", pl[i][0].name, "/", pl[j][0].name, "axis", ax)


# ---------------------------------------------------------------- 5. misplaced objects
def move_road_palms():
    roads = [world_bbox(o) for o in sc.objects if o.name.startswith("City road")]

    def on_road(x, y):
        return any(mn.x < x < mx.x and mn.y < y < mx.y for mn, mx in roads)

    bases = [o for o in sc.objects if o.name.startswith("Trunk collar")]
    roots = []
    for o in bases:
        mn, mx = world_bbox(o)
        c = (mn + mx) / 2
        if on_road(c.x, c.y) and not any((c.xy - r).length < 1.5 for r in roots):
            roots.append(c.xy.copy())
    for r in roots:
        parts = [o for o in sc.objects if o.type == "MESH" and o.name.startswith(("Palm", "Trunk"))
                 and ((world_bbox(o)[0] + world_bbox(o)[1]) / 2).xy.__sub__(r).length < 4.0]
        # out of the road onto the pavement on the south side of the road it stands in
        road = next((mn, mx) for mn, mx in roads if mn.x < r.x < mx.x and mn.y < r.y < mx.y)
        dy = (road[0].y - 2.5) - r.y
        for o in parts:
            o.matrix_world = Matrix.Translation((0, dy, 0)) @ o.matrix_world
        log("palm at", tuple(round(v, 1) for v in r), "was in the road: moved", round(dy, 2), "m south,", len(parts), "parts")


def fix_casters():
    """The Tuning Shop cart casters were built in place and then turned 90 degrees about the
    shop origin instead of about themselves, throwing them 6-8 m above and below the floor.
    Turn each one about its own centre instead, which puts it back under its cart."""
    col = bpy.data.collections.get("LOC - Tuning Shop")
    if not col:
        return
    for o in col.all_objects:
        if not o.name.startswith("Cart caster") or o.location.length > 1e-4:
            continue
        mn, mx = world_bbox(o)
        if -0.5 < mn.z < 3.0:
            continue
        c = sum((Vector(v) for v in o.bound_box), Vector()) / 8  # mesh centre in its own space
        R = o.matrix_world.to_3x3().to_4x4()
        o.matrix_world = Matrix.Translation(c) @ R @ Matrix.Translation(-c)
        n0, n1 = world_bbox(o)
        log("caster", o.name, "from z", round(mn.z, 2), "to", tuple(round(v, 2) for v in (n0 + n1) / 2))


# ---------------------------------------------------------------- 6. tweaks
def add_sw_neon():
    if sc.objects.get("South-west flats roof neon"):
        return
    src, light = sc.objects.get("East apartments roof neon"), sc.objects.get("East apartments roof neon glow")
    a, b = sc.objects.get("East apartments body"), sc.objects.get("South-west flats body")
    if not (src and a and b):
        return
    amn, amx = world_bbox(a)
    bmn, bmx = world_bbox(b)
    if abs((amx.x - amn.x) - (bmx.x - bmn.x)) > 0.05:
        log("SW neon skipped: building widths differ")
        return
    d = Vector((bmn.x - amn.x, bmn.y - amn.y, bmx.z - amx.z))
    for o, name in ((src, "South-west flats roof neon"), (light, "South-west flats roof neon glow")):
        if not o:
            continue
        n = o.copy()
        n.data = o.data.copy()
        n.name = name
        for c in o.users_collection:
            c.objects.link(n)
        n.matrix_world = Matrix.Translation(d) @ o.matrix_world
    log("added South-west flats roof neon (copy of East apartments', moved", tuple(round(v, 2) for v in d), ")")


def shadow_pool():
    """48 lights overflow Eevee's default 512 MB shadow pool ('Shadow buffer full'): shadows then
    drop in and out as the camera turns. 1024 MB holds them all."""
    ee = sc.eevee
    if hasattr(ee, "shadow_pool_size") and int(ee.shadow_pool_size) < 1024:
        ee.shadow_pool_size = "1024"
        log("Eevee shadow pool -> 1024 MB")


def viewport_clip():
    n = 0
    for scr in bpy.data.screens:
        for area in scr.areas:
            for sp in area.spaces:
                if sp.type == "VIEW_3D" and sp.clip_start < 0.1:
                    sp.clip_start = 0.1
                    n += 1
    log("viewport near clip -> 0.1 m in", n, "3D views")


if __name__ == "__main__":
    OUT = sys.argv[sys.argv.index("--") + 1]
    move_road_palms()  # before the merge: needs the separate road rectangles
    merge_roads()
    fix_normals()
    lift_markings()
    fix_casters()
    add_sw_neon()
    fix_coplanar()
    fix_coplanar()  # second pass for pieces flush on both sides
    shadow_pool()
    viewport_clip()
    bpy.ops.wm.save_as_mainfile(filepath=OUT, copy=False)
    log("saved", OUT)
