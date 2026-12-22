# =====================================================================================================
#  SKIBIDI SPRINGS - city base generator (terrain, beaches, canals, roads, bridges, docks, lots, palms)
# -----------------------------------------------------------------------------------------------------
#  The layout is traced straight from the top-down concept map `concept.jpg` (next to this script), so
#  every coastline, canal, road, lot and pier sits exactly where the drawing has it:
#    1. each pixel is classified by colour (water / sand / grass / asphalt / concrete / wood / palm),
#    2. each class is turned into smooth vector outlines (marching squares + simplification),
#    3. the outlines become filled, extruded 2D curves -> clean meshes at the heights below,
#    4. bridges, docks and palms are detected as separate shapes and modelled procedurally.
#
#  Scale: 1 Blender metre = 1 Roblox stud.  Z up, island centred on (0, 0, 0).
#    ocean 0.0 | sand 0.5-1.2 | island 1.5 | grass 1.6 | road 1.65 | sidewalk 1.85 | port 1.8
#
#  The base layout is always rebuilt from concept.jpg (so nothing drifts); the detail phases below are
#  separate functions that can be switched on/off one by one:
#    RUN_TERRAIN  seawall coping, grass curbs, park paths, coastal boulders, palm variety, water shader
#    RUN_ROADS    curbs, lane dashes, edge lines, crosswalks, street lamps, traffic lights, parking stalls
#    RUN_BRIDGES  exit bridges: deck + girders + barriers + piers + abutments + lane markings;
#                 canal bridges: arched underside, abutments on both banks, railings, centre line
#    RUN_PORT     quay edge, bollards, container stacks, gantry cranes, loading zones, planked piers,
#                 pilings, cleats, moored boats
#
#  Run from a terminal:  blender --background --python teren_oras.py -- [render] [hd] [fbx]
#  Run from Blender:     Scripting tab -> Open teren_oras.py -> (set PROJECT_DIR if needed) -> Run Script
# =====================================================================================================
import bpy, bmesh, math, os, sys, random
from collections import deque
import numpy as np
from mathutils import Vector, Matrix

RUN_TERRAIN = True
RUN_ROADS = True
RUN_BRIDGES = True
RUN_PORT = True
# repair & polish pass (each one only changes HOW things are built - the traced layout stays put)
FIX_WATER_AND_SHORES = True     # marina piers detected as piers (not land blobs), specks removed, clean seawall band
FIX_ROADS_AND_MARKINGS = True   # uniform sidewalks with curb faces, markings only on straight driving surface, props off lanes
FIX_BRIDGES = True              # exits start at the shoreline (no deck over the junction), no coplanar road/deck faces
FIX_PORT_AND_PROPS = True       # detailed ISO containers in a laned yard, proper yacht hulls clear of piers
PROJECT_DIR = r""    # folder holding concept.jpg; leave empty when the .py sits next to it


def project_dir():
    if PROJECT_DIR:
        return PROJECT_DIR
    cands = []
    try:
        cands.append(os.path.dirname(os.path.abspath(__file__)))
    except NameError:
        pass
    for t in bpy.data.texts:
        if t.filepath:
            cands.append(os.path.dirname(bpy.path.abspath(t.filepath)))
    if bpy.data.filepath:
        cands.append(os.path.dirname(bpy.data.filepath))
    for d in cands:
        if os.path.exists(os.path.join(d, "concept.jpg")):
            return d
    raise RuntimeError("concept.jpg not found - set PROJECT_DIR at the top of the script")


HERE = project_dir()
ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
CONCEPT = os.path.join(HERE, "concept.jpg")
# ---------------------------------------------------------------- road network configuration (studs)
ISLAND_SCALE = 1.25     # studs per concept pixel -> island ~1100 studs wide, traced roads ~18-20 studs
ROAD_WIDTH = 18.0       # standard two-lane road (graph mode); without the graph: min. width of the highway bridges
ROAD_WIDEN = 0.0        # widen (+) / narrow (-) every traced island road by this many studs in total
SIDEWALK_WIDTH = 5.0    # constant sidewalk band along every road
ROAD_GRAPH = True       # rebuild every road from its centre-line graph (constant widths, square junctions)
ROAD_GRAPH_AUTO = False # False: the hand-authored network in road_network(); True: traced from the concept
STREET_WIDTH = 14.0     # narrow city streets (graph mode)
AVENUE_WIDTH = 22.0     # the ring road and the cross-town avenues (graph mode)
EXIT_WIDTH = 30.0       # the two highway exits to the mainland (graph mode)
TERRAIN_Z = 1.50        # grass / terrain top
ASPHALT_Z = 1.62        # driving surface (below the sidewalk, above the grass)
MARKING_Z = 1.64        # top of every lane dash / edge line / zebra stripe (asphalt + 0.02)
ROAD_SMOOTH = 2         # Chaikin passes on road + sidewalk outlines (0 = raw traced polygon)
SC = ISLAND_SCALE

# ---- raised sidewalks + curbs.  Values in ROBLOX STUDS (Import 3D scales this map by ROBLOX_STUDS_PER_UNIT).
ROBLOX_STUDS_PER_UNIT = 1.8   # measured in Studio: imported MeshPart Size / MeshSize, road widths x1.8
CURB_HEIGHT_STUDS = 0.6       # sidewalk top above the asphalt
CURB_WIDTH_STUDS = 0.8        # curb band on the road side of every sidewalk (own material, vertical face)
CORNER_RADIUS_STUDS = 6.0     # rounding of the sidewalk corners at junctions
RAMP_LENGTH_STUDS = 3.0       # curb ramp at each zebra end: asphalt level -> sidewalk level over this run
RAMP_MARGIN_STUDS = 1.0       # ramp is this much wider than the zebra on each side
CURB_RAMPS = False            # curb ramps at the zebra ends (off: the user found them pointless)
CROSSWALK_MIN_ARMS = 4         # zebras on every arm of junctions with at least this many arms (crossroads)
EDGE_LINES = False             # white edge lines along the kerb (off: the raised curb marks the edge)
CROSSWALK_MIN_ROAD_WIDTH = 22.0  # zebras only where every road of the crossroads is at least this wide (no street grids)
GUARDRAILS = True             # road guardrails where the road runs right next to water and on tight curves
GUARDRAIL_WATER_STUDS = 12.0  # water closer than this to the outer edge of the road/sidewalk gets a guardrail
GUARDRAIL_CURVE_RADIUS_STUDS = 110.0  # outside of curves tighter than this (avenues and roads only)
BRIDGE_WALKWAYS = True        # canal bridges carry the sidewalk across (raised walkway on both sides)
SIDEWALK_TILE = 60.0          # Blender units: sidewalk/curb meshes are cut into tiles this size (better collision)
_U = 1.0 / ROBLOX_STUDS_PER_UNIT
CURB_H = CURB_HEIGHT_STUDS * _U
SIDEWALK_Z = ASPHALT_Z + CURB_H   # sidewalk + curb top
PORT_APRON_Z = 1.65               # the port apron keeps its old level (trucks drive onto it from the road)

Z_SEA, Z_GRASS, Z_ROAD, Z_WALK = 0.0, TERRAIN_Z, ASPHALT_Z, SIDEWALK_Z
Z_LAND = TERRAIN_Z - 0.04   # bare island slab, just under the lawns so they never share a plane
Z_PORT = PORT_APRON_Z       # paved port apron, nearly flush with the road
Z_LOT = ASPHALT_Z + 0.01    # building lots: flush with the road, but never coplanar with it
Z_SAND_LO, Z_SAND_HI, Z_DOCK = 0.5, 1.2, 1.8
BRIDGE_EDGE_Z, CANAL_CLEAR = 8.0, 4.2

PALETTE = {                                   # hex colours -> one material slot each in Roblox
    "Ocean": "#1FA6C9", "Canal": "#38C6D6", "SeaBed": "#2C8FA8", "Sand": "#F2D29B", "Grass": "#7CC95A",
    "Ground": "#B9AE98", "QuayStone": "#9C958B", "Asphalt": "#4B505B", "RoadLine": "#F4F1E6",
    "Sidewalk": "#C9CED4", "PortConcrete": "#B7BCC4", "Parking": "#6F7580", "Wood": "#A8693B",
    "Rock": "#8B5E3E", "Guardrail": "#E9EBEF", "Pillar": "#A3A8AF", "Lot_Bank": "#F2C14E",
    "Lot_Downtown": "#E58FB8", "Lot_Marina": "#5FD0C4", "Lot_Plaza": "#D8D3C4", "PalmTrunk": "#9C6B43",
    "PalmLeaf": "#3E9B4F", "Coconut": "#6B4A2B", "PalmLeafDark": "#2F7E3E", "RockLight": "#A88464",
    "Coping": "#D9D4C7", "Curb": "#EFEDE6", "ParkPath": "#E3CF9E", "RoadYellow": "#F2C230",
    "SafetyYellow": "#F5C518", "Bollard": "#353840", "BridgeConcrete": "#C9C6BE", "LampPole": "#3B3F48",
    "LampLight": "#FFE7A3", "SignalBox": "#2A2D34", "SignalRed": "#FF3B3B", "SignalAmber": "#FFB23B",
    "SignalGreen": "#3BFF7A", "WoodDark": "#6E4426", "CraneYellow": "#F2B632", "CraneDark": "#454A54",
    "BoatHull": "#F7F7F4", "BoatStripe": "#2E7FD0", "BoatGlass": "#26384A",
    "Cont_Red": "#D9574A", "Cont_Blue": "#4A7FD9", "Cont_Teal": "#3FB8A8", "Cont_Orange": "#F08A3C",
    "Cont_Pink": "#E88FB4", "Cont_Green": "#6BBF59", "Cont_Sand": "#D8C08A", "ContFrame": "#4A4F58",
    "BoatStripeRed": "#D9574A", "BoatDeck": "#D8B98A",
    "Bld_Glass": "#7FB3D5", "Bld_GlassDark": "#4F7FA8", "Bld_Concrete": "#D9D4CC", "Bld_Concrete2": "#BFC5CC",
    "Bld_Roof": "#5E636D", "Bld_Club": "#9B5BD4", "Bld_Jewel": "#C58BE0", "Bld_Bank": "#EADFC2",
    "Bld_Police": "#4E72B0", "Bld_Casino": "#E07AB8", "Bld_Hotel": "#F3C9A2", "Bld_Shop": "#E9B98C",
    "Bld_Shop2": "#9ED2C6", "Bld_Office": "#C9D3DE", "Bld_House": "#F4E6C8", "Bld_House2": "#F2C9C0",
    "Bld_House3": "#CFE3F0", "Bld_RoofRed": "#B5523B", "Bld_RoofBrown": "#8A5A3C", "Bld_Gold": "#F2C14E",
    "Club_Wall": "#4E2A80", "Club_Panel": "#B04BC4", "QuayTile": "#EDE5D3", "QuayJoint": "#8F8676", "QuayWet": "#7F9C9A", "Paving": "#DDD4C1", "PavingJoint": "#B3A993", "Boulder": "#8F959E", "BoulderDark": "#737985", "Lifebuoy": "#E2393A", "Surf1": "#43B0E8",
    "Surf2": "#F5C84C", "SeatBlue": "#2D5DB3", "Club_PillarHi": "#646A86", "SpeakerFace": "#2F3139",
    "Bomb": "#1E2A5E", "BombHi": "#A9BCF2", "Neon_Orange": "#FF8A1E", "SofaTop": "#9A62DE", "ChairRed": "#B5485A",
    "Club_Trim": "#2D2A3C", "Club_Pillar": "#4A4D64", "Club_Glass": "#27304A",
    "Neon_Pink": "#FF4FD8", "Neon_Cyan": "#3FF2FF", "Neon_Yellow": "#FFD84A", "Neon_Purple": "#B65CFF",
    "Speaker": "#1D1E23", "SpeakerCone": "#5A5D66", "Carpet": "#C4232C", "RopeRed": "#A8142A", "Hedge": "#4F9A3C",
    "Planter": "#8C919B", "Flowers": "#F28AC0", "Umbrella": "#F7F7F4", "UmbrellaBlue": "#3B7FD8", "Sofa": "#6A2FA0",
    "AC_Unit": "#C9CED4",
}
EMISSIVE = {"LampLight": 2.5, "SignalRed": 3.0, "SignalAmber": 3.0, "SignalGreen": 3.0,
            "Neon_Pink": 4.0, "Neon_Cyan": 4.0, "Neon_Yellow": 4.0, "Neon_Purple": 4.0, "Neon_Orange": 3.5}


# ----------------------------------------------------------------------------------------------- scene
def reset_scene():
    """Remove every object/collection and orphan data (safe inside Blender's UI), metric units, 1 m = 1 stud."""
    sc = bpy.context.scene
    try:
        if bpy.context.object and bpy.context.object.mode != "OBJECT":
            bpy.ops.object.mode_set(mode="OBJECT")
    except Exception:
        pass
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for c in list(bpy.data.collections):
        bpy.data.collections.remove(c)
    for coll in (bpy.data.meshes, bpy.data.curves, bpy.data.materials, bpy.data.cameras, bpy.data.lights,
                 bpy.data.images, bpy.data.worlds):
        for d in list(coll):
            if d.users == 0:
                coll.remove(d)
    sc.unit_settings.system = "METRIC"
    sc.unit_settings.scale_length = 1.0
    return sc


SCENE = reset_scene()
COLL = {}
for cname in ("01_Ocean_And_Canals", "02_Terrain_And_Beaches", "03_Road_Network", "04_Bridges_And_Exits",
              "05_Port_And_Props", "06_Building_Lots"):
    c = bpy.data.collections.new(cname)
    SCENE.collection.children.link(c)
    COLL[cname[:2]] = c
MATS = {}


def mat(name):
    """One Principled material per palette entry (shared)."""
    if name in MATS:
        return MATS[name]
    h = PALETTE[name].lstrip("#")
    rgb = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    lin = [(c / 12.92) if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in rgb]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*lin, 1)
    b.inputs["Roughness"].default_value = 0.08 if name in ("Ocean", "Canal") else 0.8
    m.diffuse_color = (*lin, 1)
    if name in EMISSIVE:
        b.inputs["Emission Color"].default_value = (*lin, 1)
        b.inputs["Emission Strength"].default_value = EMISSIVE[name]
    if name in ("Ocean", "Canal") and RUN_TERRAIN:
        # stylised water: soft wave bump + lighter colour at grazing angles (render/viewport only)
        nt = m.node_tree
        tc = nt.nodes.new("ShaderNodeTexCoord")
        mp = nt.nodes.new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = (0.08, 0.14, 0.08) if name == "Ocean" else (0.16, 0.16, 0.16)
        nz = nt.nodes.new("ShaderNodeTexNoise")
        nz.inputs["Scale"].default_value = 6.0
        nz.inputs["Detail"].default_value = 3.0
        bu = nt.nodes.new("ShaderNodeBump")
        bu.inputs["Strength"].default_value = 0.18
        lw = nt.nodes.new("ShaderNodeLayerWeight")
        lw.inputs["Blend"].default_value = 0.35
        mx = nt.nodes.new("ShaderNodeMix")
        mx.data_type = "RGBA"
        mx.inputs["A"].default_value = (*lin, 1)
        mx.inputs["B"].default_value = tuple(min(1.0, c * 1.9 + 0.04) for c in lin) + (1,)
        nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])
        nt.links.new(mp.outputs["Vector"], nz.inputs["Vector"])
        nt.links.new(nz.outputs["Fac"], bu.inputs["Height"])
        nt.links.new(bu.outputs["Normal"], b.inputs["Normal"])
        nt.links.new(lw.outputs["Facing"], mx.inputs["Factor"])
        nt.links.new(mx.outputs["Result"], b.inputs["Base Color"])
    MATS[name] = m
    return m


# --------------------------------------------------------------------------------- image + classes
def load_concept():
    img = bpy.data.images.load(CONCEPT)
    w, h = img.size
    px = np.array(img.pixels[:], np.float32).reshape(h, w, 4)[::-1, :, :3]   # 8-bit images: stored sRGB values
    bpy.data.images.remove(img)
    return px


def box(a, r):
    """Box mean filter (one pass) with edge padding."""
    a = a.astype(np.float32)
    for ax in (0, 1):
        pad = [(0, 0), (0, 0)]
        pad[ax] = (r + 1, r)
        c = np.cumsum(np.pad(a, pad, mode="edge"), axis=ax)
        a = (c[2 * r + 1:] - c[:-2 * r - 1]) if ax == 0 else (c[:, 2 * r + 1:] - c[:, :-2 * r - 1])
        a /= (2 * r + 1)
    return a


def blur(a, r):
    for _ in range(3):
        a = box(a, r)
    return a


def erode(m, r):
    return box(m, r) > 0.999


def dilate(m, r):
    return box(m, r) > 0.001


def components(mask, min_area=1):
    """4-connected components -> list of (rows, cols) arrays."""
    h, w = mask.shape
    lab = np.zeros(mask.shape, np.int32)
    flat = mask.ravel()
    labf = lab.ravel()
    out = []
    for start in np.flatnonzero(flat):
        if labf[start]:
            continue
        n = len(out) + 1
        labf[start] = n
        q, cells = deque([start]), [start]
        while q:
            k = q.popleft()
            i, j = divmod(k, w)
            for nb, ok in ((k - w, i > 0), (k + w, i < h - 1), (k - 1, j > 0), (k + 1, j < w - 1)):
                if ok and flat[nb] and not labf[nb]:
                    labf[nb] = n
                    q.append(nb)
                    cells.append(nb)
        cells = np.array(cells)
        out.append((cells // w, cells % w))
    return [c for c in out if len(c[0]) >= min_area]


def classify(px):
    r, g, b = px[..., 0], px[..., 1], px[..., 2]
    L = px.mean(-1)
    cls = {}
    cls["water"] = (b - r > 0.22) & (b >= g - 0.08)
    greenish = (g - r > 0.08) & (g - b > 0.08)
    cls["palm"] = greenish & (L < 0.42)
    cls["grass"] = greenish & ~cls["palm"]
    warm = ~cls["water"] & ~greenish & (r - b > 0.18) & (r >= g - 0.02)
    cls["sand"] = warm & (r > 0.86)
    cls["wood"] = warm & ~cls["sand"]
    grey = ~cls["water"] & ~greenish & ~warm
    cls["white"] = grey & (L > 0.86)
    cls["dark"] = grey & (L <= 0.56)
    cls["light"] = grey & (L > 0.56) & ~cls["white"]
    return cls


def tidy(cls):
    """Majority-fill palms and tiny specks so every pixel belongs to a surface class."""
    keys = ["water", "grass", "sand", "wood", "dark", "light", "white"]
    known = ~cls["palm"]
    for k in keys:
        cls[k] = cls[k] & known
    votes = np.stack([blur(cls[k], 3) for k in keys])
    best = np.argmax(votes, 0)
    for n, k in enumerate(keys):
        cls[k] = cls[k] | (~known & (best == n))
    return cls


# ----------------------------------------------------------------------------- outlines -> meshes
SEG = {1: [("L", "B")], 2: [("B", "R")], 3: [("L", "R")], 4: [("T", "R")], 6: [("T", "B")], 7: [("T", "L")],
       8: [("T", "L")], 9: [("T", "B")], 11: [("T", "R")], 12: [("L", "R")], 13: [("R", "B")], 14: [("L", "B")]}


def contours(field, t=0.5):
    """Marching squares on a [0..1] field -> closed loops of (x, y) in pixel coordinates."""
    F = np.pad(field.astype(np.float32), 1)
    a, b, c, d = F[:-1, :-1] > t, F[:-1, 1:] > t, F[1:, 1:] > t, F[1:, :-1] > t
    case = a * 8 + b * 4 + c * 2 + d * 1
    key = {"T": lambda i, j: (0, i, j), "B": lambda i, j: (0, i + 1, j), "L": lambda i, j: (1, i, j), "R": lambda i, j: (1, i, j + 1)}
    adj = {}
    for i, j in zip(*np.nonzero((case > 0) & (case < 15))):
        cs = int(case[i, j])
        if cs in (5, 10):
            centre = (F[i, j] + F[i, j + 1] + F[i + 1, j] + F[i + 1, j + 1]) / 4 > t
            segs = ([("T", "L"), ("R", "B")] if centre else [("T", "R"), ("L", "B")]) if cs == 5 else \
                   ([("T", "R"), ("L", "B")] if centre else [("T", "L"), ("R", "B")])
        else:
            segs = SEG[cs]
        for e1, e2 in segs:
            k1, k2 = key[e1](i, j), key[e2](i, j)
            adj.setdefault(k1, []).append(k2)
            adj.setdefault(k2, []).append(k1)

    def pos(k):
        o, i, j = k
        if o == 0:
            v0, v1 = F[i, j], F[i, j + 1]
            return (j + (t - v0) / (v1 - v0) - 1, i - 1)
        v0, v1 = F[i, j], F[i + 1, j]
        return (j - 1, i + (t - v0) / (v1 - v0) - 1)

    seen, loops = set(), []
    for k0 in adj:
        if k0 in seen:
            continue
        loop, prev, cur = [], None, k0
        while cur not in seen:
            seen.add(cur)
            loop.append(pos(cur))
            nxt = [n for n in adj[cur] if n != prev and n not in seen]
            if not nxt:
                break
            prev, cur = cur, nxt[0]
        if len(loop) >= 4:
            loops.append(np.array(loop))
    return loops


def simplify(p, tol):
    """Ramer-Douglas-Peucker on a closed loop."""
    def rdp(q):
        keep = np.zeros(len(q), bool)
        keep[0] = keep[-1] = True
        stack = [(0, len(q) - 1)]
        while stack:
            s, e = stack.pop()
            if e <= s + 1:
                continue
            a, b = q[s], q[e]
            ab = b - a
            n = np.hypot(*ab)
            seg = q[s + 1:e]
            d = np.abs(ab[0] * (seg[:, 1] - a[1]) - ab[1] * (seg[:, 0] - a[0])) / n if n > 1e-9 else np.hypot(*(seg - a).T)
            k = int(np.argmax(d))
            if d[k] > tol:
                keep[s + 1 + k] = True
                stack += [(s, s + 1 + k), (s + 1 + k, e)]
        return q[keep]
    h = len(p) // 2
    return np.vstack([rdp(p[:h + 1])[:-1], rdp(np.vstack([p[h:], p[:1]]))[:-1]])


CENTER = (0.0, 0.0)


def to_world(x, y):
    return ((x - CENTER[0]) * SC, -(y - CENTER[1]) * SC)


def link(obj, ck):
    for c in obj.users_collection:
        c.objects.unlink(obj)
    COLL[ck].objects.link(obj)


def finalize(obj):
    """Apply transforms and make normals consistent (outward) - no scale/flip surprises in Roblox."""
    me = obj.data
    if obj.location.length or obj.scale != Vector((1, 1, 1)) or obj.rotation_euler.to_quaternion().angle:
        me.transform(obj.matrix_basis)
        obj.matrix_basis.identity()
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.01)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()


def chaikin(loop, passes):
    """Corner cutting on a closed polygon: rounds pinched corners and pixel zig-zags into even curves."""
    for _ in range(passes):
        nxt = np.roll(loop, -1, 0)
        loop = np.stack([0.75 * loop + 0.25 * nxt, 0.25 * loop + 0.75 * nxt], 1).reshape(-1, 2)
    return loop


def upsample(field, k):
    """Bilinear k-times upsampling of a smooth field (pixel centres stay aligned)."""
    H_, W_ = field.shape
    ys = np.clip((np.arange(H_ * k) + 0.5) / k - 0.5, 0, H_ - 1)
    xs = np.clip((np.arange(W_ * k) + 0.5) / k - 0.5, 0, W_ - 1)
    y0 = np.floor(ys).astype(int); x0 = np.floor(xs).astype(int)
    y1 = np.minimum(y0 + 1, H_ - 1); x1 = np.minimum(x0 + 1, W_ - 1)
    ty = (ys - y0)[:, None].astype(np.float32); tx = (xs - x0)[None, :].astype(np.float32)
    f = field.astype(np.float32)
    top = f[y0][:, x0] * (1 - tx) + f[y0][:, x1] * tx
    bot = f[y1][:, x0] * (1 - tx) + f[y1][:, x1] * tx
    return top * (1 - ty) + bot * ty


def slab(name, mask, z_top, z_bot, material, ck, tol=0.45, min_area=6, smooth=1, rounds=0, ss=1):
    """Filled outline of `mask` extruded between z_bot and z_top -> mesh object.
    ss > 1 contours an ss-times upsampled field: thin bands (curbs) keep their exact width."""
    if not mask.any():
        return None
    field = blur(mask, smooth) if smooth else mask.astype(np.float32)     # a float mask is used as the field
    if ss > 1:
        if field.shape[0] == IH:                  # base-resolution field: upsample here (else it is already fine)
            field = upsample(field, ss)
        min_area, tol = min_area * ss * ss, tol * ss
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "2D"
    cu.fill_mode = "BOTH"
    cu.extrude = (z_top - z_bot) / 2
    cu.resolution_u = 1
    n = 0
    for loop in contours(field):
        area = 0.5 * abs(np.dot(loop[:, 0], np.roll(loop[:, 1], 1)) - np.dot(loop[:, 1], np.roll(loop[:, 0], 1)))
        if area < min_area:
            continue
        loop = simplify(loop, tol)
        if rounds and len(loop) >= 3:
            loop = chaikin(loop, rounds)
        if len(loop) < 3:
            continue
        sp = cu.splines.new("POLY")
        sp.points.add(len(loop) - 1)
        for k, (x, y) in enumerate(loop):
            if ss > 1:
                x, y = (x + 0.5) / ss - 0.5, (y + 0.5) / ss - 0.5
            wx, wy = to_world(x, y)
            sp.points[k].co = (wx, wy, 0, 1)
        sp.use_cyclic_u = True
        n += 1
    if not n:
        bpy.data.curves.remove(cu)
        return None
    cobj = bpy.data.objects.new(name + "_curve", cu)
    SCENE.collection.objects.link(cobj)
    cobj.location.z = (z_top + z_bot) / 2
    bpy.context.view_layer.update()
    me = bpy.data.meshes.new_from_object(cobj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    me.name = name
    obj = bpy.data.objects.new(name, me)
    obj.location.z = cobj.location.z
    bpy.data.objects.remove(cobj)
    bpy.data.curves.remove(cu)
    me.materials.clear()
    me.materials.append(mat(material))
    link(obj, ck)
    finalize(obj)
    return obj


def split_for_roblox(obj, tile=280.0, max_tris=18000, force=False):
    """Roblox MeshParts have a triangle limit: cut big meshes into tiles (seams are coplanar, invisible).
    force=True always tiles (small tiles = tighter Roblox collision for thin concave slabs)."""
    if obj is None:
        return []
    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    if tris <= max_tris and not force:
        return [obj]
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    xs = [v.co.x for v in bm.verts]
    ys = [v.co.y for v in bm.verts]
    for axis, lo, hi in ((Vector((1, 0, 0)), min(xs), max(xs)), (Vector((0, 1, 0)), min(ys), max(ys))):
        k = math.floor(lo / tile) + 1
        while k * tile < hi:
            geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
            res = bmesh.ops.bisect_plane(bm, geom=geom, plane_co=axis * (k * tile), plane_no=axis)
            cut = [e for e in res["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
            bmesh.ops.split_edges(bm, edges=cut)
            k += 1
    buckets = {}
    for f in bm.faces:
        c = f.calc_center_median()
        buckets.setdefault((math.floor(c.x / tile), math.floor(c.y / tile)), []).append(f.index)
    bm.free()
    parts = []
    src = obj.data
    for (tx, ty), idx in buckets.items():
        bm = bmesh.new()
        bm.from_mesh(src)
        keep = set(idx)
        bm.faces.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index not in keep], context="FACES")
        me = bpy.data.meshes.new("%s_%d_%d" % (obj.name, tx, ty))
        bm.to_mesh(me)
        bm.free()
        for m in src.materials:
            me.materials.append(m)
        o = bpy.data.objects.new(me.name, me)
        for c in obj.users_collection:
            c.objects.link(o)
        parts.append(o)
    bpy.data.objects.remove(obj)
    out = []
    for o in parts:                      # a dense tile (e.g. a container stack) is cut again, finer
        if tile > 40 and sum(len(q.vertices) - 2 for q in o.data.polygons) > max_tris:
            o.name = o.data.name = o.name + "_"
            out += split_for_roblox(o, tile / 2, max_tris)
        else:
            out.append(o)
    return out


# ------------------------------------------------------------------------------------- the map
PX = load_concept()
IH, IW = PX.shape[:2]
CLS = tidy(classify(PX))
water = CLS["water"]
land = ~water
openness = blur(land, 14)
thin = land & (openness < 0.55) & ~CLS["sand"] & ~CLS["grass"]
greyall = (CLS["dark"] | CLS["light"] | CLS["white"]) & land
nongrey = ~greyall
over_water = greyall & (blur(water & nongrey, 10) / np.maximum(blur(nongrey, 10), 1e-3) > 0.85)
edge_comp = [c for c in components(over_water, 150)
             if c[0].min() == 0 or c[0].max() == IH - 1 or c[1].min() == 0 or c[1].max() == IW - 1]
EXIT = np.zeros(land.shape, bool)
for rr, cc in edge_comp:
    EXIT[rr, cc] = True
EXIT = dilate(EXIT, 3) & (greyall | water)
nonwood = ~CLS["wood"]
wood_over = CLS["wood"] & (blur(water & nonwood, 6) / np.maximum(blur(nonwood, 6), 1e-3) > 0.7)
DOCK = dilate(wood_over, 1) & (CLS["wood"] | water) & ~EXIT
if FIX_WATER_AND_SHORES:
    # Marina piers / finger jetties are drawn as thin wood+grey combs inside the canals.  Closing the water
    # mask swallows them: whatever the closing adds (that is not road, sand or grass) is a pier, not land.
    roadish = np.zeros(land.shape, bool)
    for rr, cc in components((CLS["dark"] | CLS["white"]) & land, 300):
        roadish[rr, cc] = True
    closed = erode(dilate(water, 7), 7)
    pier = closed & ~water & ~dilate(roadish | EXIT, 2) & ~CLS["sand"] & ~CLS["grass"]
    PIER = np.zeros(land.shape, bool)
    for rr, cc in components(pier, 25):
        DOCK[rr, cc] = True
        PIER[rr, cc] = True
else:
    PIER = np.zeros(land.shape, bool)
# the basin behind the club is rebuilt by create_marina_zone(): drop the traced docks there (pier pixels become water)
_mz = np.zeros(land.shape, bool)
_mz[334:426, 864:918] = True                      # same box as MARINA_PX
water = water | (_mz & (DOCK | PIER) & ~CLS["sand"])
land = ~water
DOCK &= ~_mz
PIER &= ~_mz
ground = land & ~EXIT & ~DOCK
ground = blur(ground, 1) > 0.5
# thin water slivers traced between two pieces of land (lawn vs road, sand vs lawn): fill them with land.
# Only strips that are mostly enclosed by land; the edges of real water bodies are left alone.
_wthin = ~ground & ~dilate(erode(~ground, 3), 4) & ~EXIT & ~DOCK & ~PIER
WATER_FILL = np.zeros(land.shape, bool)
for rr, cc in components(_wthin, 4):
    _c = np.zeros(land.shape, bool)
    _c[rr, cc] = True
    _ring = dilate(_c, 1) & ~_c
    if len(rr) < 900 and (_ring & ground).sum() > 0.7 * max(_ring.sum(), 1):
        WATER_FILL |= _c
ground |= WATER_FILL
water = water & ~WATER_FILL
land = ~water
print("WATER_FILL slivers: %d px" % WATER_FILL.sum())
rows, cols = np.nonzero(ground)
CENTER = ((cols.min() + cols.max()) / 2, (rows.min() + rows.max()) / 2)

road_px = (CLS["dark"] | CLS["white"]) & ground
lot_core = erode(CLS["dark"] & ground, 10)
PARKING = dilate(lot_core, 10) & CLS["dark"] & ground
big_light = dilate(erode(CLS["light"] & ground, 9), 9) & CLS["light"]
light_comps = components(big_light, 400)
PORT = np.zeros(land.shape, bool)
PLAZA = np.zeros(land.shape, bool)
if light_comps:
    biggest = max(light_comps, key=lambda c: len(c[0]))
    for c in light_comps:
        is_port = c is biggest or (c[1].mean() < biggest[1].mean() + 60 and abs(c[0].mean() - biggest[0].mean()) < 90)
        (PORT if is_port else PLAZA)[c] = True
ROAD = road_px & ~PARKING & ~dilate(PARKING & ~road_px, 0)
ROAD = (blur(ROAD | (CLS["white"] & dilate(ROAD, 3)), 1) > 0.5) & ~PARKING
for c in components(ROAD):                       # stray dark specks (shadows on piers etc.) are not roads
    if len(c[0]) < 300:
        ROAD[c] = False

# canal bridges: road pixels whose non-road surroundings are water (the drawing paints the road over the canal)
nonroad = ~ROAD
wfrac = blur(water & nonroad, 7) / np.maximum(blur(nonroad, 7), 1e-3)
crossing = ROAD & (wfrac > 0.64)
CANAL_BR = []
for c in components(crossing, 50):              # a real canal bridge carries a road on both banks
    near = np.zeros(land.shape, bool)
    near[c] = True
    if (dilate(near, 4) & ROAD & ~crossing).sum() >= 30:
        CANAL_BR.append(c)
SIDEWALK = CLS["light"] & ground & ~PORT & ~PLAZA
SAND = CLS["sand"] & ground
_rim = np.zeros(land.shape, bool)                # beach behind the club: the traced grey rims become sand
_rim[340:450, 868:926] = True
_rim &= ground & ~CLS["grass"] & ~CLS["dark"]
SAND |= _rim
SIDEWALK &= ~_rim
GRASS = CLS["grass"] & ground
WOOD_LAND = CLS["wood"] & ground
ROCK = WOOD_LAND & (blur(water, 4) > 0.25)
BOARD = WOOD_LAND & ~ROCK
CANAL_W = water & (blur(land, 22) > 0.55)


def save_debug():
    dbg = np.zeros((IH, IW, 3), np.float32)
    dbg[water] = (0.1, 0.4, 0.8)
    dbg[CANAL_W] = (0.2, 0.75, 0.9)
    dbg[SAND] = (0.95, 0.85, 0.5)
    dbg[GRASS] = (0.35, 0.75, 0.3)
    dbg[SIDEWALK] = (0.82, 0.82, 0.82)
    dbg[ROAD] = (0.25, 0.25, 0.28)
    dbg[PARKING] = (0.5, 0.5, 0.6)
    dbg[PLAZA] = (0.95, 0.95, 0.85)
    dbg[PORT] = (0.65, 0.68, 0.75)
    dbg[ROCK] = (0.45, 0.25, 0.1)
    dbg[BOARD] = (0.7, 0.45, 0.2)
    dbg[EXIT] = (1, 0.15, 0.15)
    dbg[DOCK] = (1, 0.8, 0)
    for rr, cc in CANAL_BR:
        dbg[rr, cc] = (1, 0, 1)
    im = bpy.data.images.new("clase", IW, IH)
    im.pixels.foreach_set(np.concatenate([dbg[::-1], np.ones((IH, IW, 1), np.float32)], -1).ravel())
    im.filepath_raw = os.path.join(HERE, "clase.png")
    im.file_format = "PNG"
    im.save()


save_debug()
CBR_MASK = np.zeros(land.shape, bool)
for rr, cc in CANAL_BR:            # the canal runs under these bridges
    ROAD[rr, cc] = False
    ground[rr, cc] = False
    CBR_MASK[rr, cc] = True

if FIX_WATER_AND_SHORES:
    for rr, cc in components(ground):                  # detached specks in the water
        if len(rr) < 400:
            ground[rr, cc] = False
    SAND &= ground
    GRASS &= ground
    for rr, cc in components(SAND):
        if len(rr) < 60:
            SAND[rr, cc] = False
    ocean = water & ~CANAL_W
    rock_ok = np.zeros(land.shape, bool)                # rocks only on the open-sea coast, in real clusters
    for rr, cc in components(ROCK & ground, 40):
        y0, y1, x0, x1 = max(0, rr.min() - 5), rr.max() + 6, max(0, cc.min() - 5), cc.max() + 6
        if ocean[y0:y1, x0:x1].any():
            rock_ok[rr, cc] = True
    ROCK = rock_ok

if ROAD_WIDEN:
    r_ = max(1, int(round(abs(ROAD_WIDEN) / 2 / SC)))
    ROAD = (dilate(ROAD, r_) & ground & ~PARKING & ~PORT) if ROAD_WIDEN > 0 else (ROAD & erode(ROAD, r_) | (ROAD & ~dilate(~ROAD, r_)))

if FIX_ROADS_AND_MARKINGS:
    # one clean, constant-width sidewalk along every road; stray light patches become lawn
    old_sw = SIDEWALK
    band = dilate(ROAD, max(1, int(round(SIDEWALK_WIDTH / SC)))) & ~ROAD & ground & ~PORT & ~PLAZA & ~PARKING & ~SAND & ~ROCK
    SIDEWALK = (blur(band, 1) > 0.5) & band
    GRASS = (GRASS | (old_sw & ~SIDEWALK)) & ~SIDEWALK & ~ROAD & ~PARKING & ground
    holes = (blur(GRASS, 3) > 0.55) & ground & ~ROAD & ~SIDEWALK & ~SAND & ~PARKING & ~PLAZA & ~PORT & ~ROCK
    GRASS |= holes                                   # fill the bare spots left where palms were painted

# =============================================================== ROAD GRAPH (centre-line architecture)
# The painted roads are turned into a real road network: centre lines + junction nodes.  Every road is
# then rebuilt from that graph with a constant width, parallel sidewalks, rounded kerb corners, markings
# that follow the centre line and bridges that sit on the same line as the road they carry.
def thin_mask(m):
    """Zhang-Suen skeleton."""
    m = m.astype(np.uint8)
    while True:
        changed = False
        for step in (0, 1):
            P = np.pad(m, 1)
            p2, p3, p4, p5 = P[:-2, 1:-1], P[:-2, 2:], P[1:-1, 2:], P[2:, 2:]
            p6, p7, p8, p9 = P[2:, 1:-1], P[2:, :-2], P[1:-1, :-2], P[:-2, :-2]
            nb = [p2, p3, p4, p5, p6, p7, p8, p9]
            Bn = sum(x.astype(np.int16) for x in nb)
            An = sum(((nb[k] == 0) & (nb[(k + 1) % 8] == 1)).astype(np.int16) for k in range(8))
            c = ((p2 * p4 * p6 == 0) & (p4 * p6 * p8 == 0)) if step == 0 else ((p2 * p4 * p8 == 0) & (p2 * p6 * p8 == 0))
            rm = (m == 1) & (Bn >= 2) & (Bn <= 6) & (An == 1) & c
            if rm.any():
                m[rm] = 0
                changed = True
        if not changed:
            return m.astype(bool)


def neighbours(m):
    P = np.pad(m.astype(np.int16), 1)
    h, w = m.shape
    return sum(P[1 + dy:1 + dy + h, 1 + dx:1 + dx + w] for dy in (-1, 0, 1) for dx in (-1, 0, 1) if dy or dx)


N8 = ((-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1), (1, 0), (1, 1))


def junction_mask(sk):
    """Real junctions of a skeleton: clusters of >=3-neighbour pixels from which at least 3 separate
    branches leave.  Staircase corners (also 3 neighbours) have only 2 branches and are dropped."""
    J0 = sk & (neighbours(sk) >= 3)
    out = np.zeros(sk.shape, bool)
    for rr, cc in components(dilate(J0, 1)):
        y0, y1, x0, x1 = max(0, rr.min() - 4), min(IH, rr.max() + 5), max(0, cc.min() - 4), min(IW, cc.max() + 5)
        R = np.zeros((y1 - y0, x1 - x0), bool)
        R[rr - y0, cc - x0] = True
        loc = sk[y0:y1, x0:x1]
        shell = loc & ~R & dilate(R, 3)
        n = 0
        for br, bc in components(shell):
            t = np.zeros(R.shape, bool)
            t[br, bc] = True
            if (dilate(t, 1) & R).any():
                n += 1
        if n >= 3:
            out[rr, cc] = True
    return out


def trace_chains(mask):
    """8-connected pixel chains of a 1-px skeleton, each ordered end to end -> list of [(y, x), ...]."""
    pix = set(zip(*[a.tolist() for a in np.nonzero(mask)]))
    seen, chains = set(), []

    def nb(p, within):
        return [(p[0] + dy, p[1] + dx) for dy, dx in N8 if (p[0] + dy, p[1] + dx) in within]

    def far_end(start, within):
        dist, q, last = {start: 0}, [start], start
        while q:
            nq = []
            for c in q:
                for n in nb(c, within):
                    if n not in dist:
                        dist[n] = dist[c] + 1
                        nq.append(n)
                        last = n
            q = nq
        return last
    for p in list(pix):
        if p in seen:
            continue
        comp, q = [p], [p]
        seen.add(p)
        while q:
            c = q.pop()
            for n in nb(c, pix):
                if n not in seen:
                    seen.add(n)
                    comp.append(n)
                    q.append(n)
        rest = set(comp)
        while len(rest) >= 2:
            cur = far_end(far_end(next(iter(rest)), rest), rest)      # a true end of the longest run
            order, used = [cur], {cur}
            while True:
                nx = sorted([n for n in nb(cur, rest) if n not in used],
                            key=lambda n: abs(n[0] - cur[0]) + abs(n[1] - cur[1]))
                if not nx:
                    break
                cur = nx[0]
                used.add(cur)
                order.append(cur)
            chains.append(order)
            # the walk leaves staircase partners behind: they are not chains of their own
            rest -= used
            rest -= {r for r in rest if any(n in used for n in nb(r, used))}
        if len(comp) == 1:
            chains.append(comp)
    return chains


def rdp_open(p, tol):
    keep = np.zeros(len(p), bool)
    keep[0] = keep[-1] = True
    stack = [(0, len(p) - 1)]
    while stack:
        s_, e_ = stack.pop()
        if e_ <= s_ + 1:
            continue
        a, b = p[s_], p[e_]
        ab = b - a
        n = np.hypot(*ab)
        seg = p[s_ + 1:e_]
        d = np.abs(ab[0] * (seg[:, 1] - a[1]) - ab[1] * (seg[:, 0] - a[0])) / n if n > 1e-9 else np.hypot(*(seg - a).T)
        k = int(np.argmax(d))
        if d[k] > tol:
            keep[s_ + 1 + k] = True
            stack += [(s_, s_ + 1 + k), (s_ + 1 + k, e_)]
    return p[keep]


def chaikin_open(p, passes):
    for _ in range(passes):
        a, b = p[:-1], p[1:]
        q = np.stack([0.75 * a + 0.25 * b, 0.25 * a + 0.75 * b], 1).reshape(-1, 2)
        p = np.vstack([p[:1], q, p[-1:]])
    return p


def build_road_graph(src):
    """-> nodes {id: np.array([x, y])}, roads [{'pts', 'a', 'b', 'depth'}] (pixel coordinates)."""
    depth = np.zeros(src.shape, np.int16)                 # half-width of the painted road at every pixel
    for r in range(1, 16):
        e = erode(src, r)
        if not e.any():
            break
        depth += e
    sk = thin_mask(src)
    for it in range(6):                                   # find junctions, trace chains, prune spurs, repeat
        jc = junction_mask(sk)
        lab = np.zeros(sk.shape, np.int32)
        cents = {}
        for k, (rr, cc) in enumerate(components(jc), 1):
            lab[rr, cc] = k
            cents[k] = np.array([cc.mean(), rr.mean()])
        info = []
        for ch in trace_chains(sk & ~jc):
            ends = []
            for (y, x) in (ch[0], ch[-1]):
                win = lab[max(0, y - 2):y + 3, max(0, x - 2):x + 3]
                ids = win[win > 0]
                if len(ids):
                    ends.append(("n", int(np.bincount(ids).argmax())))
                elif y <= 4 or x <= 4 or y >= IH - 5 or x >= IW - 5:
                    ends.append(("b", None))
                else:
                    ends.append(("f", None))
            info.append((ch, ends))
        changed = False
        for ch, ends in info:
            free = sum(e[0] == "f" for e in ends)
            if (free == 1 and len(ch) < 18) or (free == 2 and len(ch) < 40):
                for y, x in ch:
                    sk[y, x] = False
                changed = True
        if not changed:
            break
    # nodes: merge junction clusters joined by very short chains (one crossing drawn as two branch points)
    parent = {k: k for k in cents}

    def find(k):
        while parent[k] != k:
            parent[k] = parent[parent[k]]
            k = parent[k]
        return k
    for ch, ends in info:
        if ends[0][0] == "n" and ends[1][0] == "n" and len(ch) < 12:
            parent[find(ends[0][1])] = find(ends[1][1])
    groups = {}
    for k in cents:
        groups.setdefault(find(k), []).append(cents[k])
    nodes = {g: np.mean(v, 0) for g, v in groups.items()}
    roads = []
    for ch, ends in info:
        a = find(ends[0][1]) if ends[0][0] == "n" else None
        b = find(ends[1][1]) if ends[1][0] == "n" else None
        if a is not None and a == b and len(ch) < 40:
            continue
        if a is not None and b is not None and len(ch) < 12:
            continue
        pts = np.array([(x, y) for y, x in ch], float)
        if a is not None:
            pts = np.vstack([nodes[a], pts])
        if b is not None:
            pts = np.vstack([pts, nodes[b]])
        dd = depth[tuple(np.array(ch).T)]
        roads.append({"pts": pts, "a": a, "b": b, "depth": float(np.median(dd))})
    return join_degree2(nodes, roads)


def join_degree2(nodes, roads):
    # degree-2 nodes are not junctions: join their two roads into one
    while True:
        deg = {}
        for i, r in enumerate(roads):
            for e in ("a", "b"):
                if r[e] is not None:
                    deg.setdefault(r[e], []).append((i, e))
        two = [(n, v) for n, v in deg.items() if len(v) == 2 and v[0][0] != v[1][0]]
        if not two:
            break
        n, ((i, ei), (j, ej)) = two[0]
        ri, rj = roads[i], roads[j]
        pi = ri["pts"] if ei == "b" else ri["pts"][::-1]
        pj = rj["pts"] if ej == "a" else rj["pts"][::-1]
        na = ri["a"] if ei == "b" else ri["b"]
        nb_ = rj["b"] if ej == "a" else rj["a"]
        li, lj = len(pi), len(pj)
        merged = {"pts": np.vstack([pi, pj[1:]]), "a": na, "b": nb_,
                  "depth": (ri["depth"] * li + rj["depth"] * lj) / (li + lj)}
        roads = [r for k, r in enumerate(roads) if k not in (i, j)] + [merged]
        del nodes[n]
    used = {r[e] for r in roads for e in ("a", "b") if r[e] is not None}
    nodes = {k: v for k, v in nodes.items() if k in used}
    return nodes, roads


def polylen(p):
    return float(np.hypot(*np.diff(p, axis=0).T).sum()) if len(p) > 1 else 0.0


def merge_close_nodes(nodes, roads, dist):
    """Junctions closer than `dist` px are one junction (medians / islands painted inside a crossing)."""
    ids = list(nodes)
    parent = {k: k for k in ids}

    def find(k):
        while parent[k] != k:
            parent[k] = parent[parent[k]]
            k = parent[k]
        return k
    for i, a in enumerate(ids):
        for b in ids[i + 1:]:
            if np.hypot(*(nodes[a] - nodes[b])) < dist:
                parent[find(a)] = find(b)
    groups = {}
    for k in ids:
        groups.setdefault(find(k), []).append(nodes[k])
    new_nodes = {g: np.mean(v, 0) for g, v in groups.items()}
    out = []
    for r in roads:
        a = find(r["a"]) if r["a"] is not None else None
        b = find(r["b"]) if r["b"] is not None else None
        if a is not None and a == b and polylen(r["pts"]) < 60:
            continue
        r = dict(r, a=a, b=b)
        if a is not None:
            r["pts"] = np.vstack([new_nodes[a], r["pts"][1:]])
        if b is not None:
            r["pts"] = np.vstack([r["pts"][:-1], new_nodes[b]])
        out.append(r)
    return new_nodes, out


def fillet(p, radius):
    """Round every interior corner of an open polyline with an arc of up to `radius` px."""
    if len(p) < 3:
        return p
    out = [p[0]]
    for i in range(1, len(p) - 1):
        a, v, b = p[i - 1], p[i], p[i + 1]
        lin, lout = np.hypot(*(v - a)), np.hypot(*(b - v))
        if lin < 1e-6 or lout < 1e-6:
            continue
        ui, uo = (v - a) / lin, (b - v) / lout
        if abs(ui @ uo) > 0.999:
            out.append(v)
            continue
        d = min(radius, lin * 0.5, lout * 0.5)
        p0, p2 = v - ui * d, v + uo * d
        for t in np.linspace(0, 1, 7):
            out.append((1 - t) ** 2 * p0 + 2 * (1 - t) * t * v + t * t * p2)
    out.append(p[-1])
    return np.array(out)


def tidy_road_graph(nodes, roads):
    """Make the network read like real roads:
    1. junctions closer than 10 px merge, tiny loops/driveways/marking artefacts are dropped;
    2. each road becomes a few straight runs (RDP 3 px); runs within 8 deg of the grid snap exactly
       horizontal/vertical, and the junctions move with them so crossings stay square;
    3. corners get a fixed kerb-friendly radius, real curves come out smooth."""
    nodes, roads = merge_close_nodes(nodes, roads, 10.0)
    keep = []
    for r in roads:
        painted = (2 * r["depth"] + 1) * SC
        free = (r["a"] is None) + (r["b"] is None)
        L = polylen(r["pts"])
        border = any(min(q[0], q[1], IW - 1 - q[0], IH - 1 - q[1]) < 6 for q in (r["pts"][0], r["pts"][-1]))
        if painted < 8.0 and L < 60:
            continue                                   # parking aisles, painted arrows, shadows
        if free and not border and L < 70:
            continue                                   # driveways / stubs into lots
        keep.append(r)
    nodes, roads = join_degree2(nodes, keep)
    used = {r[e] for r in roads for e in ("a", "b") if r[e] is not None}
    nodes = {k: v for k, v in nodes.items() if k in used}
    for r in roads:
        r["pts"] = rdp_open(r["pts"], 3.0).astype(float)
        r["straight"] = len(r["pts"]) == 2
    tan8 = math.tan(math.radians(8))
    for _ in range(4):
        for r in roads:
            p = r["pts"]
            last = len(p) - 1
            for k in range(last):
                dx, dy = p[k + 1] - p[k]
                for axis, small, big in ((1, dy, dx), (0, dx, dy)):
                    if abs(small) <= tan8 * abs(big):
                        v = (p[k][axis] + p[k + 1][axis]) / 2
                        p[k][axis] = p[k + 1][axis] = v
                        if k == 0 and r["a"] is not None:
                            nodes[r["a"]][axis] = v
                        if k + 1 == last and r["b"] is not None:
                            nodes[r["b"]][axis] = v
        for r in roads:
            if r["a"] is not None:
                r["pts"][0] = nodes[r["a"]]
            if r["b"] is not None:
                r["pts"][-1] = nodes[r["b"]]
    for r in roads:
        r["pts"] = fillet(r["pts"], 9.0)
    return nodes, roads


def excess_field(roads, pad):
    """min over roads of (distance to centre line - half width), in pixels: <= 0 on asphalt."""
    F = np.full((IH, IW), 1e3, np.float32)
    for r in roads:
        hw = r["w"] / 2 / SC
        p = r["pts"]
        for a, b in zip(p[:-1], p[1:]):
            x0 = int(max(0, min(a[0], b[0]) - hw - pad))
            x1 = int(min(IW, max(a[0], b[0]) + hw + pad + 1))
            y0 = int(max(0, min(a[1], b[1]) - hw - pad))
            y1 = int(min(IH, max(a[1], b[1]) + hw + pad + 1))
            if x1 <= x0 or y1 <= y0:
                continue
            yy, xx = np.mgrid[y0:y1, x0:x1].astype(np.float32)
            ab = b - a
            L2 = float(ab @ ab) or 1e-9
            t = np.clip(((xx - a[0]) * ab[0] + (yy - a[1]) * ab[1]) / L2, 0, 1)
            d = np.hypot(xx - (a[0] + t * ab[0]), yy - (a[1] + t * ab[1])) - hw
            F[y0:y1, x0:x1] = np.minimum(F[y0:y1, x0:x1], d)
    return F


# ============================================================= ROAD NETWORK REBUILT FROM THE GRAPH
def _inside(mask, x, y):
    i, j = int(round(y)), int(round(x))
    return 0 <= i < IH and 0 <= j < IW and bool(mask[i, j])


def road_source():
    """Asphalt only (no outlines, kerbs or sidewalks), lane paint filled in, parking lots split off."""
    lum = PX.mean(-1)
    sat = PX.max(-1) - PX.min(-1)
    asph = (lum > 0.37) & (lum < 0.545) & (sat < 0.12) & ~PARKING & ~water
    asph |= (CLS["white"] & dilate(asph, 4) & ~PARKING) | CBR_MASK     # zebra stripes, lane paint, canal bridge decks
    asph = erode(dilate(asph, 1), 1)
    asph = dilate(erode(asph, 1), 1) & ~PARKING
    src = np.zeros(asph.shape, bool)
    for rr, cc in components(asph, 300):
        src[rr, cc] = True
    core = np.zeros(src.shape, bool)                                 # > 24 px thick over a big area = parking lot;
    for rr, cc in components(erode(src, 12), 150):                   # wide junctions have only a tiny core
        core[rr, cc] = True
    lots = dilate(core, 13) & src
    src &= ~lots
    src = dilate(erode(src, 1), 1)
    keep = np.zeros(src.shape, bool)
    for rr, cc in components(src, 200):
        keep[rr, cc] = True
    src = keep
    for rr, cc in components(~src):                                  # holes from lane paint / arrows
        if len(rr) < 160 and rr.min() > 0 and cc.min() > 0 and rr.max() < IH - 1 and cc.max() < IW - 1:
            src[rr, cc] = True
    for rr, cc in edge_comp:                                         # highway exits: one straight band each
        pts = np.stack([cc, rr], 1).astype(float)
        m = pts.mean(0)
        _, _, vt = np.linalg.svd(pts - m, full_matrices=False)
        pr = (pts - m) @ vt[0]
        wpx = 2 * np.sqrt(3) * np.std((pts - m) @ vt[1])
        band = excess_field([{"pts": np.array([m + vt[0] * pr.min(), m + vt[0] * pr.max()]), "w": wpx * SC}], 2)
        src |= band <= 0
    return src, lots


def standard_width(r):
    """Every road gets one of a few real widths; the two highway exits are the widest."""
    ends = (r["pts"][0], r["pts"][-1])
    if any(min(q[0], q[1], IW - 1 - q[0], IH - 1 - q[1]) < 6 for q in ends):
        return EXIT_WIDTH
    painted = (2 * r["depth"] + 1) * SC
    if painted < STREET_WIDTH + 2:
        return STREET_WIDTH
    if painted < ROAD_WIDTH + 2:
        return ROAD_WIDTH
    return AVENUE_WIDTH


def sample_line(P, step=1.0):
    seg = np.hypot(*np.diff(P, axis=0).T)
    s = np.concatenate([[0.0], np.cumsum(seg)])
    ss = np.linspace(0, s[-1], max(2, int(s[-1] / step) + 1))
    return ss, np.interp(ss, s, P[:, 0]), np.interp(ss, s, P[:, 1])


def graph_bridges(roads, clear=None):
    """Where a road's centre line leaves the island it becomes a bridge on exactly that line:
    runs ending at the map border are the highway exits, runs between two banks are canal bridges."""
    out = []
    ramp = 12.0 / SC
    clear = clear or {}
    for r in roads:
        P = r["pts"]
        hw = r["w"] / 2 / SC
        ss, X, Y = sample_line(P)
        lo_k = int(math.ceil(clear.get(r["a"], 0.0))) if r["a"] is not None else 0     # never ramp inside a junction
        hi_k = len(X) - 1 - (int(math.ceil(clear.get(r["b"], 0.0))) if r["b"] is not None else 0)
        TX, TY = np.gradient(X), np.gradient(Y)
        TL = np.maximum(np.hypot(TX, TY), 1e-6)
        NX, NY = -TY / TL, TX / TL
        side = hw + SIDEWALK_WIDTH / SC + 2.0                 # just outside the sidewalk, both sides
        on = np.array([_inside(ground, x, y) and (_inside(ground, x + nx * side, y + ny * side) or
                                                 _inside(ground, x - nx * side, y - ny * side))
                       for x, y, nx, ny in zip(X, Y, NX, NY)])
        n = len(on)
        for _ in range(2):                                  # one crossing drawn in pieces = one bridge
            gaps = np.flatnonzero(~on)
            for g0, g1 in zip(gaps[:-1], gaps[1:]):
                if 1 < g1 - g0 <= 14:
                    on[g0:g1] = False
        k = 0
        while k < n:
            if on[k]:
                k += 1
                continue
            k2 = k
            while k2 + 1 < n and not on[k2 + 1]:
                k2 += 1
            first, last = k == 0, k2 == n - 1
            bord = [min(q[0], q[1], IW - 1 - q[0], IH - 1 - q[1]) < 6 for q in (P[0], P[-1])]
            if (first and bord[0]) or (last and bord[1]):           # highway exit to the map edge
                if first and last:                                  # road entirely over water
                    i_sh, i_end = (n - 1, 0) if bord[0] else (0, n - 1)
                elif last:
                    i_sh, i_end = max(0, k - 3), n - 1
                else:
                    i_sh, i_end = min(n - 1, k2 + 3), 0
                p_sh = np.array([X[i_sh], Y[i_sh]])
                p_end = np.array([X[i_end], Y[i_end]])
                d = p_end - p_sh
                d /= max(np.hypot(*d), 1e-6)
                ts = [t for t in ((0 - p_end[0]) / d[0] if d[0] else 1e9, (IW - 1 - p_end[0]) / d[0] if d[0] else 1e9,
                                  (0 - p_end[1]) / d[1] if d[1] else 1e9, (IH - 1 - p_end[1]) / d[1] if d[1] else 1e9) if t >= 0]
                p_end = p_end + d * (min(ts) if ts else 0)
                out.append({"kind": "exit", "p0": p_sh, "p1": p_end, "w": r["w"]})
            elif not (first or last) and k2 - k >= 2:              # the centre line is over water: a bridge
                k0, k1 = max(0, k - 2), min(n - 1, k2 + 2)         # bank to bank, 2 px onto land each side
                rl = min(int(ramp), k0 - lo_k, hi_k - k1)          # same ramp both sides, never in a junction
                if rl < 3:                                          # water right at a junction: solid causeway
                    k = k2 + 1
                    continue
                i0, i1 = max(0, k0 - rl), min(n - 1, k1 + rl)
                p0, p1 = np.array([X[i0], Y[i0]]), np.array([X[i1], Y[i1]])
                L = max(np.hypot(*(p1 - p0)), 1e-6)
                rf = min(0.45, (k0 - i0) / L)
                out.append({"kind": "canal", "p0": p0, "p1": p1, "w": r["w"], "rf": rf,
                            "w0": np.array([X[k0], Y[k0]]), "w1": np.array([X[k1], Y[k1]])})
            k = k2 + 1
    return out


def road_network():
    """The Skibidi Springs road network as data, read off the concept map (pixel coordinates).
    Nodes are junctions; every road runs node -> node (or to a dead end / the map edge) through
    a few control points.  Corners are rounded afterwards with a fixed radius."""
    N = {
        "X": (425, 175),  "S": (545, 597), "S2": (515, 567),    # exit junctions NW / SW, x=512 on the ring
        "R1": (627, 150), "R2": (757, 150), "R3": (957, 272), "R4": (957, 450),
        "R5": (757, 622), "R6": (670, 622), "R7": (625, 622), "R9": (370, 535),
        "R10": (346, 374), "R12": (346, 272),
        "A13": (386, 272), "A14": (424, 272), "A15": (627, 272), "A16": (690, 272), "A17": (757, 272),
        "V18": (627, 207), "V22": (690, 207), "V23": (757, 207), "C": (627, 322), "V24": (757, 347),
        "D": (552, 388), "H28": (512, 450), "H29": (582, 450), "H19": (625, 450), "H30": (690, 450),
        "H25": (757, 450), "H38": (812, 450),
        "G20": (625, 505), "G34": (690, 505), "G35": (722, 505), "G26": (757, 505),
        "G21": (625, 545), "G37": (670, 545), "G36": (722, 545), "G27": (757, 545),
        "W31": (386, 330), "W33": (424, 330), "W32": (386, 374), "W34": (424, 374),
    }
    AV, RD, ST, EX_ = AVENUE_WIDTH, ROAD_WIDTH, STREET_WIDTH, EXIT_WIDTH
    # the two highway bridges: from their landing junction to where the drawn deck leaves the map
    ex_end = {"X": (255.0, 0.0), "S": (365.0, 755.0)}
    R = [
        # exits to the mainland (the bridge part is found where the line leaves the island)
        ("X", None, [ex_end["X"]], EX_),
        ("S", None, [ex_end["S"]], EX_),
        # outer ring, clockwise from the NW exit junction
        ("X", "R1", [(455, 162), (500, 152), (560, 150)], AV),
        ("R1", "R2", [], AV),
        ("R2", "R3", [(870, 150), (925, 165), (950, 200), (957, 240)], AV),
        ("R3", "R4", [], AV),
        ("R4", "R5", [(957, 520), (940, 575), (895, 610), (840, 622)], AV),
        ("R5", "R6", [], AV),
        ("R6", "R7", [], AV),
        ("R7", "S", [(585, 620)], AV),
        ("S", "S2", [], AV),
        ("S2", "R9", [(470, 562), (415, 555)], AV),
        ("R9", "R10", [(350, 500), (346, 460)], AV),
        ("R10", "R12", [], AV),
        ("R12", "X", [(347, 240), (372, 200)], AV),
        # the two cross-town avenues
        ("R12", "A13", [], AV), ("A13", "A14", [], AV), ("A14", "A15", [], AV), ("A15", "A16", [], AV),
        ("A16", "A17", [], AV), ("A17", "R3", [], AV),
        ("H28", "H29", [], AV), ("H29", "H19", [], AV), ("H19", "H30", [], AV), ("H30", "H25", [], AV),
        ("H25", "H38", [], AV), ("H38", "R4", [], AV),
        # north-south avenue x=625 and the diagonal boulevard
        ("R1", "V18", [], AV), ("V18", "A15", [], AV), ("A15", "C", [], AV), ("C", "H19", [], AV),
        ("H19", "G20", [], AV), ("G20", "G21", [], AV), ("G21", "R7", [], AV),
        ("C", "D", [], AV),
        ("D", "H28", [(522, 418)], RD), ("D", "H29", [(578, 415)], RD),
        # second north-south road x=757
        ("R2", "V23", [], RD), ("V23", "A17", [], RD), ("A17", "V24", [], RD), ("V24", "H25", [], RD),
        ("H25", "G26", [], RD), ("G26", "G27", [], RD), ("G27", "R5", [], RD),
        ("C", "V24", [(648, 342), (680, 347)], RD),
        # west: link from the exit junction, diagonal to the south-west, x=512, port spur
        ("X", "A14", [(425, 215)], RD),
        ("W34", "H28", [(460, 405)], RD),
        ("H28", "S2", [], RD),
        ("R9", None, [(338, 560), (300, 568), (276, 580)], ST),
        # street grids
        ("V18", "V22", [], ST), ("V22", "V23", [], ST), ("V22", "A16", [], ST),
        ("A13", "W31", [], ST), ("W31", "W32", [], ST), ("A14", "W33", [], ST), ("W33", "W34", [], ST),
        ("W31", "W33", [], ST), ("R10", "W32", [], ST), ("W32", "W34", [], ST),
        ("H30", "G34", [], ST), ("G20", "G34", [], ST), ("G34", "G35", [], ST), ("G35", "G26", [], ST),
        ("G35", "G36", [], ST), ("G21", "G37", [], ST), ("G37", "G36", [], ST), ("G36", "G27", [], ST),
        ("G37", "R6", [], ST),
        ("H38", "G26", [(813, 495), (795, 505)], ST),
    ]
    nodes = {k: np.array(v, float) for k, v in N.items()}
    roads = []
    for a, b, mid, w in R:
        pts = [N[a]] + list(mid) + ([N[b]] if b else [])
        roads.append({"pts": fillet(np.array(pts, float), 14.0), "a": a, "b": b, "w": w, "depth": 0.0,
                      "straight": len(pts) == 2, "exit": w == EX_})
    return nodes, roads


# ================================================================= CITY: parking lots + simple buildings
# Positions are read off concept.jpg (the final map); what stands where follows the first concept:
# towers downtown, landmark buildings (club, jewellery store, bank, police, casino, beach hotel),
# shops in the north-west blocks, houses in the residential blocks and along the beach.
LOT_DEFS = [   # name, rect px (x0, y0, x1, y1), side of the driveway to the street
    ("North", (500, 200, 612, 258), "s"),
    ("NorthEast", (770, 205, 850, 258), "s"),
    ("Bank", (640, 402, 745, 435), "s"),
    ("Police", (530, 512, 610, 552), "w"),
    ("South", (700, 560, 745, 606), "s"),
    ("Marina", (775, 568, 822, 606), "s"),
    ("MarinaNorth", (769, 465, 807, 493), "n"),
    ("Jewel", (482, 290, 558, 320), "n"),
    ("Casino", (770, 408, 835, 435), "s"),
]
BLD_DEFS = [   # rect px, height (studs), wall material, kind
    ((645, 167, 675, 193), 60, "Bld_Glass", "tower"),
    ((680, 167, 710, 193), 84, "Bld_GlassDark", "tower"),
    ((715, 167, 742, 193), 52, "Bld_Concrete", "tower"),
    ((644, 221, 677, 256), 72, "Bld_Concrete2", "tower"),
    ((703, 221, 742, 256), 96, "Bld_Glass", "tower"),
    ((642, 289, 690, 335), 78, "Bld_GlassDark", "tower"),
    ((697, 289, 743, 335), 110, "Bld_Glass", "tower"),
    ((772, 163, 850, 198), 26, "Bld_Casino", "landmark"),     # casino (swapped with the club, 2026-12-16)
    ((566, 288, 612, 320), 12, "Bld_Jewel", "landmark"),      # jewellery store
    ((652, 356, 730, 396), 24, "Bld_Bank", "bank"),           # the bank (main heist)
    ((540, 467, 602, 505), 18, "Bld_Police", "landmark"),     # police HQ
    ((780, 288, 852, 326), 16, "Bld_Club", "club"),           # Bombardilo Club: built in detail by create_club_zone()
    ((898, 300, 935, 425), 30, "Bld_Hotel", "landmark"),      # beach hotel
    ((357, 287, 377, 362), 14, "Bld_Shop", "block"),
    ((395, 287, 416, 319), 20, "Bld_Office", "block"),
    ((396, 341, 416, 362), 12, "Bld_Shop2", "block"),
    ((362, 386, 428, 402), 10, "Bld_Shop", "block"),
    ((772, 515, 818, 560), 14, "Bld_Office", "block"),
    ((282, 584, 300, 600), 8, "Bld_House", "house"),         # getaway safehouse
]
HOUSE_BLOCKS = [(659, 479), (722, 479), (675, 525), (649, 581), (690, 581), (550, 425), (597, 404),
                (515, 379), (911, 525), (914, 219), (565, 580)]
BEACH_HOUSES = [(980, 185), (980, 228), (980, 322), (980, 366), (980, 410), (980, 505), (980, 550), (978, 595)]


def rect_mask(r):
    m = np.zeros(land.shape, bool)
    x0, y0, x1, y1 = [int(round(v)) for v in r]
    m[max(0, y0):min(IH, y1 + 1), max(0, x0):min(IW, x1 + 1)] = True
    return m


def fit_rect(r, ok, tries=6, min_px=6):
    """Shrink a rectangle side by side (the side with most bad pixels first) until it lies on `ok`."""
    x0, y0, x1, y1 = [int(round(v)) for v in r]
    for _ in range(tries * 6 + 1):
        if x1 - x0 < min_px or y1 - y0 < min_px:
            return None
        sub = ~ok[max(0, y0):y1 + 1, max(0, x0):x1 + 1]
        if not sub.any():
            return (x0, y0, x1, y1)
        bad = [sub[:, :2].sum(), sub[:2, :].sum(), sub[:, -2:].sum(), sub[-2:, :].sum()]   # left top right bottom
        k = int(np.argmax(bad))
        if k == 0:
            x0 += 1
        elif k == 1:
            y0 += 1
        elif k == 2:
            x1 -= 1
        else:
            y1 -= 1
    return None


def city_layout(EX, SW_PX):
    """-> lots [(name, rect, driveway rect)], buildings [(rect, h, mat, kind)], LOT, DRIVE, PAD masks."""
    block = ground & (EX > SW_PX + 0.5) & ~water & ~PORT & ~DOCK & ~SAND & ~ROCK
    lots, LOT, DRIVE = [], np.zeros(land.shape, bool), np.zeros(land.shape, bool)
    for name, r, side in LOT_DEFS:
        fr = fit_rect(r, block, tries=8, min_px=14)
        if not fr:
            print("CITY lot skipped", name)
            continue
        x0, y0, x1, y1 = fr
        dx, dy = {"n": (0, -1), "s": (0, 1), "w": (-1, 0), "e": (1, 0)}[side]
        cx, cy = ((x0 + x1) / 2, y0) if side == "n" else ((x0 + x1) / 2, y1) if side == "s" else \
                 (x0, (y0 + y1) / 2) if side == "w" else (x1, (y0 + y1) / 2)
        k = 1
        while k < 30 and not _inside(EX <= -1.0, cx + dx * k, cy + dy * k):
            k += 1
        half = 5
        if dx == 0:
            dr = (cx - half, min(cy, cy + dy * k), cx + half, max(cy, cy + dy * k))
        else:
            dr = (min(cx, cx + dx * k), cy - half, max(cx, cx + dx * k), cy + half)
        dm = rect_mask(dr) & ground
        if k >= 30 or (rect_mask(dr) & water).any():
            dr, dm = None, np.zeros(land.shape, bool)
        LOT |= rect_mask(fr)
        DRIVE |= dm
        lots.append((name, fr, dr))
    buildable = erode(block & ~LOT & ~dilate(DRIVE, 1), 1)
    blds, PAD = [], np.zeros(land.shape, bool)
    for r, h, m, kind in BLD_DEFS:
        fr = fit_rect(r, buildable)
        if not fr:
            print("CITY building skipped", r)
            continue
        blds.append((fr, h, m, kind))
        if kind != "house":
            PAD |= dilate(rect_mask(fr), 2) & block & ~LOT & ~DRIVE
        buildable &= ~dilate(rect_mask(fr), 2)
    rng = random.Random(21)
    walls = ["Bld_House", "Bld_House2", "Bld_House3", "Bld_Shop"]
    labels = np.zeros(land.shape, np.int32)
    comps = components(erode(buildable, 1), 60)
    for k, (rr, cc) in enumerate(comps, 1):
        labels[rr, cc] = k
    hb = erode(buildable, 1)
    spots = list(HOUSE_BLOCKS)
    for px_, py_ in spots:
        lab = labels[int(py_), int(px_)]
        if not lab:
            print("CITY no free block at", (px_, py_))
            continue
        rr, cc = comps[lab - 1]
        S = 11
        for y in range(rr.min(), rr.max() - S + 2, S + 4):
            for x in range(cc.min(), cc.max() - S + 2, S + 4):
                fr = (x, y, x + S - 1, y + S - 1)
                if hb[y:y + S, x:x + S].all() and (labels[y:y + S, x:x + S] == lab).all():
                    blds.append((fr, rng.choice([6.5, 7.5, 9.0]), rng.choice(walls), "house"))
                    hb &= ~dilate(rect_mask(fr), 2)
    for cx, cy in BEACH_HOUSES:
        fr = fit_rect((cx - 6, cy - 7, cx + 6, cy + 7), ground & (EX > SW_PX + 1.5) & ~water & ~DOCK, tries=4)
        if fr:
            blds.append((fr, 8.0, rng.choice(walls), "house"))
    print("CITY lots", len(lots), "buildings", len(blds), "houses", sum(b[3] == "house" for b in blds))
    return lots, blds, LOT, DRIVE, PAD


def gable(B, cx, cy, w, d, z, rh, m):
    """Closed gable roof (triangular prism) with the ridge along the longer side."""
    along_x = w >= d
    L, H = (w / 2, d / 2) if along_x else (d / 2, w / 2)

    def P(a, b, zz):                                   # a: along the ridge, b: across
        return B.bm.verts.new((cx + a, cy + b, zz) if along_x else (cx + b, cy + a, zz))
    e0 = [P(-L, -H, z), P(-L, H, z), P(-L, 0.0, z + rh)]
    e1 = [P(L, -H, z), P(L, H, z), P(L, 0.0, z + rh)]
    faces = [B.bm.faces.new(e0), B.bm.faces.new(e1[::-1]),
             B.bm.faces.new((e0[0], e1[0], e1[2], e0[2])), B.bm.faces.new((e0[2], e1[2], e1[1], e0[1])),
             B.bm.faces.new((e0[1], e1[1], e1[0], e0[0]))]
    idx = B.mats.index(m)
    for f in faces:
        f.material_index = idx
    bmesh.ops.recalc_face_normals(B.bm, faces=faces)


def create_city():
    """Parking lots (surface, stall lines, a few parked cars) and simple massing buildings."""
    rng = random.Random(33)
    split_for_roblox(slab("Parking_Lots", CITY_LOT | CITY_DRIVE, Z_LOT, Z_LAND - 0.3, "Parking", "06", min_area=20))
    if CITY_PAD.any():
        slab("Building_Pads", CITY_PAD, Z_GRASS + 0.06, Z_LAND - 0.3, "Lot_Plaza", "06", min_area=20)
    L = Builder("Parking_Stall_Lines", ["RoadLine"])
    C = Builder("Parked_Cars", ["Cont_Red", "Cont_Blue", "Cont_Teal", "Cont_Orange", "BoatHull", "BoatGlass", "Bollard"])
    zl = Z_LOT + 0.015
    n_st = n_car = 0
    for name, (x0, y0, x1, y1), dr in CITY_LOTS:
        a0, a1 = to_world(x0, y0), to_world(x1 + 1, y1 + 1)
        wx0, wx1 = min(a0[0], a1[0]), max(a0[0], a1[0])
        wy0, wy1 = min(a0[1], a1[1]), max(a0[1], a1[1])
        horiz = (wx1 - wx0) >= (wy1 - wy0)
        lo_l, hi_l = (wx0, wx1) if horiz else (wy0, wy1)       # along the stall rows
        lo_s, hi_s = (wy0, wy1) if horiz else (wx0, wx1)       # across: stall / aisle / stall
        SD, AW, SW_ = 17.0, 20.0, 9.0
        span = hi_s - lo_s - 1.0
        rows = []                                              # (start, facing) of each stall row
        units = int(span // (2 * SD + AW))
        rest = span - units * (2 * SD + AW)
        v = lo_s + 0.5 + (rest - (SD + AW if rest >= SD + AW else 0)) / 2
        for _ in range(units):
            rows += [(v, 1), (v + SD + AW, -1)]
            v += 2 * SD + AW
        if rest >= SD + AW:
            rows.append((v + AW, -1))
        elif not rows and span >= SD + 4:                      # small lot: one row along the far side
            rows.append((hi_s - 0.5 - SD, -1))
        print("CITY lot %-12s %5.0f x %5.0f studs rows %d" % (name, wx1 - wx0, wy1 - wy0, len(rows)))
        for s0, facing in rows:
            t = lo_l + 2.0
            while t + SW_ <= hi_l - 2.0 + 1e-6:
                for e in (t, t + SW_):                           # stall separators
                    c = ((e, (s0 + s0 + SD) / 2) if horiz else ((s0 + s0 + SD) / 2, e))
                    L.box((c[0], c[1], zl), (0.3, SD, 0.03) if horiz else (SD, 0.3, 0.03), 0, "RoadLine")
                n_st += 1
                if rng.random() < 0.45:                          # a parked car
                    cc = ((t + SW_ / 2, s0 + SD / 2) if horiz else (s0 + SD / 2, t + SW_ / 2))
                    yaw = math.pi / 2 if horiz else 0.0
                    col = rng.choice(["Cont_Red", "Cont_Blue", "Cont_Teal", "Cont_Orange", "BoatHull"])
                    C.box((cc[0], cc[1], Z_LOT + 1.3), (13.0, 6.2, 2.2), yaw, col)
                    C.box((cc[0], cc[1], Z_LOT + 3.1), (6.5, 5.4, 1.6), yaw, "BoatGlass")
                    for sx in (-4.2, 4.2):
                        off = (sx, 0) if not horiz else (0, sx)
                        C.box((cc[0] + off[0], cc[1] + off[1], Z_LOT + 0.55), (2.2, 6.6, 1.1) if not horiz else (6.6, 2.2, 1.1),
                              0, "Bollard")
                    n_car += 1
                t += SW_
    L.finish("06")
    C.finish("06")
    B = Builder("Buildings", ["Bld_Glass", "Bld_GlassDark", "Bld_Concrete", "Bld_Concrete2", "Bld_Roof", "Bld_Club",
                              "Bld_Jewel", "Bld_Bank", "Bld_Police", "Bld_Casino", "Bld_Hotel", "Bld_Shop", "Bld_Shop2",
                              "Bld_Office", "Bld_House", "Bld_House2", "Bld_House3", "Bld_RoofRed", "Bld_RoofBrown",
                              "Bld_Gold"])
    for (x0, y0, x1, y1), h, m, kind in CITY_BLDS:
        a0, a1 = to_world(x0, y0), to_world(x1 + 1, y1 + 1)
        cx, cy = (a0[0] + a1[0]) / 2, (a0[1] + a1[1]) / 2
        w, d = abs(a1[0] - a0[0]), abs(a1[1] - a0[1])
        top = Z_GRASS + h
        if kind == "club":                                                       # detailed: create_club_zone()
            continue
        if kind == "house":
            B.box((cx, cy, top / 2), (w, d, top), 0, m)
            gable(B, cx, cy, w + 1.6, d + 1.6, top, min(w, d) * 0.35, rng.choice(["Bld_RoofRed", "Bld_RoofBrown"]))
            continue
        B.box((cx, cy, top / 2), (w, d, top), 0, m)
        B.box((cx, cy, top + 0.5), (w - 1.6, d - 1.6, 1.0), 0, "Bld_Roof")         # roof with parapet edge
        if kind == "tower" and h > 70:                                           # setback crown
            B.box((cx, cy, top + 5.0), (w * 0.6, d * 0.6, 10.0), 0, m)
            B.box((cx, cy, top + 10.4), (w * 0.6 - 1.2, d * 0.6 - 1.2, 0.8), 0, "Bld_Roof")
        if kind == "bank":
            B.box((cx, cy, top + 1.2), (w * 0.5, d * 0.5, 2.4), 0, "Bld_Gold")
    B.finish("06")
    print("CITY stalls", n_st, "cars", n_car)


if ROAD_GRAPH:
    RG_SRC, RG_LOTS = road_source()
    if ROAD_GRAPH_AUTO:                                          # experimental: trace the graph from the pixels
        RG_NODES, RG_ROADS = tidy_road_graph(*build_road_graph(RG_SRC))
        for r in RG_ROADS:
            r["w"] = standard_width(r)
    else:
        RG_NODES, RG_ROADS = road_network()
    SW_PX = SIDEWALK_WIDTH / SC
    widest = {}
    for r in RG_ROADS:
        for e in ("a", "b"):
            if r[e] is not None and not r.get("exit"):
                widest[r[e]] = max(widest.get(r[e], 0.0), r["w"])
    yy_, xx_ = np.mgrid[0:IH, 0:IW]
    for k, v in RG_NODES.items():                                # a junction is always solid ground
        rad = (widest.get(k, ROAD_WIDTH) / 2 + 2.0) / SC
        ground |= ((xx_ - v[0]) ** 2 + (yy_ - v[1]) ** 2 <= rad * rad) & land
    # highway exits: a short asphalt stub into the junction, then one straight bridge to the map edge
    field_roads, RG_BRIDGES = [], []
    for r in RG_ROADS:
        if r.get("exit"):
            a_ = RG_NODES[r["a"]]
            e_ = r["pts"][-1]
            d_ = (e_ - a_) / np.hypot(*(e_ - a_))
            p0_ = a_ + d_ * ((widest.get(r["a"], ROAD_WIDTH) / 2 + 3.0) / SC)
            field_roads.append(dict(r, pts=np.array([a_, p0_])))
            RG_BRIDGES.append({"kind": "exit", "p0": p0_, "p1": e_, "w": r["w"]})
        else:
            field_roads.append(r)
    RG_BRIDGES += graph_bridges([r for r in RG_ROADS if not r.get("exit")],
                                {k: (w / 2 + 3.0) / SC for k, w in widest.items()})
    EX = np.clip(excess_field(field_roads, SW_PX + 12), -30, 30)
    EX = blur(EX, max(1, int(round(CORNER_RADIUS_STUDS * _U / SC))))   # rounds every kerb corner, keeps straights exact

    def strip(p0_, p1_, width_px):
        """Rectangle (no round caps) of `width_px` along p0 -> p1."""
        d_ = p1_ - p0_
        L_ = max(np.hypot(*d_), 1e-6)
        u_ = d_ / L_
        rx, ry = xx_ - p0_[0], yy_ - p0_[1]
        al = rx * u_[0] + ry * u_[1]
        ac = -rx * u_[1] + ry * u_[0]
        return (al >= 0) & (al <= L_) & (np.abs(ac) <= width_px / 2)
    # under a bridge the canal runs free (no land, no sidewalk); everywhere else the road and both
    # sidewalks always stand on solid ground, with the quay wall outside the sidewalk
    UNDER_BR = np.zeros(land.shape, bool)
    for b_ in RG_BRIDGES:
        if b_["kind"] == "canal":
            UNDER_BR |= strip(b_["w0"], b_["w1"], (b_["w"] + 2 * SIDEWALK_WIDTH + 6.0) / SC)
    EXIT_DECK = np.zeros(land.shape, bool)
    for b_ in RG_BRIDGES:
        if b_["kind"] == "exit":
            EXIT_DECK |= strip(b_["p0"], b_["p1"], (b_["w"] + 2 * SIDEWALK_WIDTH + 6.0) / SC)
    ground |= (EX <= SW_PX + 3.0) & ~UNDER_BR & ~EXIT_DECK
    ground &= ~UNDER_BR
    CBR_MASK |= UNDER_BR
    ground_f = blur(ground, 1)
    BR_BAND = np.zeros(land.shape, bool)
    for b_ in RG_BRIDGES:
        BR_BAND |= excess_field([{"pts": np.array([b_["p0"], b_["p1"]]), "w": b_["w"] + 2.5}], 2) <= 0
    ROAD = (EX <= 0) & ground
    PORT &= ~ROAD
    CITY_LOTS, CITY_BLDS, CITY_LOT, CITY_DRIVE, CITY_PAD = city_layout(EX, SW_PX)
    PARKING = (CITY_LOT | CITY_DRIVE) & ~ROAD                    # the lots of the concept, nothing traced
    PLAZA = CITY_PAD
    _thin_sand = SAND & ~dilate(erode(SAND, 2), 3)                 # thin traced sand rims become lawn:
    _thin_sand &= ((~_rim & dilate(water, 4)) | ~dilate(water, 4)   # on the shore (quay), between lawn and road,
                   | dilate(CLS["grass"] & ground, 2))              # and the rims squeezed against a lawn
    SAND &= ~_thin_sand
    allow_sw = ground & ~PORT & ~PARKING & ~PLAZA & ~SAND & ~ROCK & ~DOCK & ~BR_BAND
    # ---- curb ramps: one at each end of every zebra (same placement rule as the zebras in detail_roads_graph)
    RAMPS = []                                                   # (kerb point world Vector, T, N_out, width)
    RAMP_MASK = np.zeros(land.shape, bool)
    _deg, _arms = {}, {}
    for r in RG_ROADS:
        for e in ("a", "b"):
            if r[e] is not None:
                _deg[r[e]] = _deg.get(r[e], 0) + 1
                _arms.setdefault(r[e], []).append((r, e))
    _near_br = dilate(CBR_MASK | EXIT, 3)
    _sw0 = (EX > 0) & (EX <= SW_PX) & allow_sw                   # the sidewalk band before any ramp notch
    _br_zone = dilate(BR_BAND | EXIT_DECK | UNDER_BR, 2)
    _skip = {}

    def _exb(x, y):
        """EX sampled bilinearly (pixel units)."""
        x = min(max(x, 0.0), IW - 1.001); y = min(max(y, 0.0), IH - 1.001)
        j, i = int(x), int(y); tx, ty = x - j, y - i
        return float((EX[i, j] * (1 - tx) + EX[i, j + 1] * tx) * (1 - ty) + (EX[i + 1, j] * (1 - tx) + EX[i + 1, j + 1] * tx) * ty)

    def _kerb_s(o_, d_, s0, s1, step=0.05):
        """Distance along d_ from o_ where EX first crosses 0 (the kerb line), or None."""
        s_, prev = s0, _exb(*(o_ + d_ * s0))
        while s_ < s1:
            s2 = s_ + step
            v = _exb(*(o_ + d_ * s2))
            if prev <= 0 < v:
                return s_ + step * (-prev) / (v - prev)
            s_, prev = s2, v
        return None
    _rl, _rm = RAMP_LENGTH_STUDS * _U, RAMP_MARGIN_STUDS * _U
    for n_ in [n_ for n_, d_ in _deg.items() if d_ >= 3 and CURB_RAMPS]:
        clear_ = max(rr_["w"] for rr_, _ in _arms[n_]) / 2 + 5.5
        for r, e in _arms[n_]:
            P = r["pts"] if e == "a" else r["pts"][::-1]
            L = polylen(P) * SC
            d = clear_ - 3.0
            if L < d + 6:
                continue
            seg = np.hypot(*np.diff(P, axis=0).T) * SC
            S = np.concatenate([[0.0], np.cumsum(seg)])
            k = max(0, min(int(np.searchsorted(S, d) - 1), len(P) - 2))
            q = P[k] + (P[k + 1] - P[k]) * ((d - S[k]) / max(seg[k], 1e-6))
            if not _inside(ROAD & ~_near_br, q[0], q[1]):
                continue
            tpx = (P[k + 1] - P[k]) / max(np.hypot(*(P[k + 1] - P[k])), 1e-6)
            npx = np.array([-tpx[1], tpx[0]])
            hw_px = r["w"] / 2 / SC
            width = 4.4 + 2 * _rm
            for sgn in (1, -1):
                # the real kerb line along this side: first point (from the zebra end outward) with EX > 0.
                # Near a junction corner the kerb curves away, so it can lie a little beyond the zebra end.
                ks = []
                for side in (-0.5, 0.0, 0.5):
                    o_ = q + tpx * side * width / SC
                    s_ = _kerb_s(o_, npx * sgn, 0.4 * hw_px, hw_px + 1.5 * SW_PX)
                    ks.append(s_)
                if ks[1] is None:
                    _skip["no_kerb"] = _skip.get("no_kerb", 0) + 1
                    continue                                     # no sidewalk on that side
                # side lines that fall into the junction's corner curve are ignored (the corner is a separate kerb)
                ks = [s_ for s_ in ks if s_ is not None and abs(s_ - ks[1]) <= 2.0]
                k0, k1 = min(ks), max(ks)
                body = strip(q + npx * sgn * (k1 + 0.25 * SW_PX), q + npx * sgn * (k1 + 0.6 * SW_PX), width / SC)
                if not body.any() or (body & _sw0).sum() < 0.6 * body.sum():
                    _skip["no_sidewalk"] = _skip.get("no_sidewalk", 0) + 1
                    continue                                     # not a real sidewalk there (lot, quay)
                if _inside(_br_zone, *(q + npx * sgn * k0)):
                    _skip["bridge"] = _skip.get("bridge", 0) + 1
                    continue                                     # kerb point on a bridge band
                # ramp built on the asphalt in front of the kerb: slope up to the kerb top, then a short flat
                # lip over the sidewalk edge.  The sidewalk and curb are not cut, so their edges stay clean.
                a_ = q + npx * sgn * (k0 - _rl / SC)
                kw = to_world(*a_)
                tw = Vector((tpx[0], -tpx[1], 0)).normalized()
                nw = Vector((npx[0] * sgn, -npx[1] * sgn, 0)).normalized()
                # (start, T, N, width, slope length, total length) in world units
                RAMPS.append((Vector((kw[0], kw[1], 0)), tw, nw, width, _rl, _rl + (k1 - k0) * SC + 0.25))
    print("RAMP skips", _skip)
    allow_sw &= ~RAMP_MASK
    SIDEWALK = (EX > 0) & (EX <= SW_PX) & allow_sw
    GRASS = ground & ~ROAD & ~SIDEWALK & ~SAND & ~ROCK & ~PARKING & ~PLAZA & ~PORT & ~DOCK & ~RAMP_MASK
    # slab fields (0.5 iso-line = exact edge): asphalt tucks 1 px under the kerb, sidewalk is an exact band.
    # Curb + sidewalk are built on a 4x finer field so the 0.8-stud curb band keeps its exact width.
    ASPH_F = np.minimum(np.clip(0.5 + (1.0 - EX), -1, 2), ground_f)
    SS_WALK = 4
    CURB_PX = CURB_WIDTH_STUDS * _U / SC
    _EXu = upsample(EX, SS_WALK) * SS_WALK                       # distances in fine pixels
    _ALu = upsample(blur(allow_sw, 1), SS_WALK)
    _cw, _sw = CURB_PX * SS_WALK, SW_PX * SS_WALK
    CURB_F = np.minimum.reduce([np.clip(0.5 + _EXu, -1, 2), np.clip(0.5 + (_cw - _EXu), -1, 2), _ALu])
    SW_F = np.minimum.reduce([np.clip(0.5 + (_EXu - _cw), -1, 2), np.clip(0.5 + (_sw - _EXu), -1, 2), _ALu])
    del _EXu, _ALu
    for b_ in RG_BRIDGES:                                        # coping / boats / lamps keep clear of the bridges
        band = excess_field([{"pts": np.array([b_["p0"], b_["p1"]]), "w": b_["w"]}], 2) <= 0
        CBR_MASK |= band & water
    deg = {}
    for r in RG_ROADS:
        for e in ("a", "b"):
            if r[e] is not None:
                deg[r[e]] = deg.get(r[e], 0) + 1
    kinds = [b_["kind"] for b_ in RG_BRIDGES]
    print("ROADGRAPH nodes", len(RG_NODES), "roads", len(RG_ROADS), "junctions", sum(v >= 3 for v in deg.values()),
          "canal bridges", kinds.count("canal"), "exits", kinds.count("exit"))


# --------------------------------------------------------------------------- 01 ocean and canals
def create_water():
    me = bpy.data.meshes.new("Ocean")
    a = 4000.0
    me.from_pydata([(-a, -a, Z_SEA), (a, -a, Z_SEA), (a, a, Z_SEA), (-a, a, Z_SEA)], [], [(0, 1, 2, 3)])
    me.materials.append(mat("Ocean"))
    o = bpy.data.objects.new("Ocean", me)
    COLL["01"].objects.link(o)
    slab("Canals", CANAL_W | (dilate(CANAL_W, 3) & ~ground), Z_SEA + 0.02, Z_SEA - 0.02, "Canal", "01", min_area=30)


# --------------------------------------------------------------------- 02 terrain and beaches
def create_island_base():
    """Height-field terrain: island plateau, sloped beaches, quay walls along canals, sea bed."""
    K = 2                                    # pixels per terrain cell (2.5 studs)
    h, w = IH // K * K, IW // K * K

    def down(m):
        return m.astype(np.float32)[:h, :w].reshape(h // K, K, w // K, K).mean((1, 3))
    g, s = down(ground), down(SAND)
    nz, nx = g.shape
    wet = g < 0.5
    dist = np.where(wet, 0.0, 999.0)
    for _ in range(30):
        m = dist.copy()
        for sh in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            m = np.minimum(m, np.roll(dist, sh, (0, 1)) + 1)
        dist = np.where(wet, 0.0, m)
    cell = K * SC
    sand_h = Z_SAND_LO + (Z_SAND_HI - Z_SAND_LO) * np.clip(dist * cell / 40.0, 0, 1)
    if RUN_TERRAIN:                          # gentle dunes so the beach is not a flat ramp
        jj, ii = np.meshgrid(np.arange(nx), np.arange(nz))
        sand_h = sand_h + 0.14 * (np.sin(jj * 0.31) * np.cos(ii * 0.27) + 0.5 * np.sin(jj * 0.13 + ii * 0.21)) \
            * np.clip(dist * cell / 12.0, 0, 1)
    sandy = blur(s, 1)
    base = np.where(dist >= 3, Z_LAND - 0.15, -1.0)      # inland (sand meets lawn): no dip below the water line
    top = base * (1 - sandy) + sand_h * sandy        # the plateau itself is the Island_Base slab (clean quay walls)
    beachy = blur(s > 0.3, 4)
    seabed = -7.0 + 4.0 * blur(g > 0.5, 6) + 3.5 * beachy
    cover = np.clip((blur(g, 1) - 0.25) / 0.45, 0, 1)
    soft = np.clip((blur(g, 3) - 0.05) / 0.6, 0, 1)
    cover = np.where(beachy > 0.2, soft, cover)
    H = seabed + (top - seabed) * cover
    xs = (np.arange(nx) + 0.5) * K - 0.5
    ys = (np.arange(nz) + 0.5) * K - 0.5
    X, Y = np.meshgrid(xs, ys)
    WX, WY = (X - CENTER[0]) * SC, -(Y - CENTER[1]) * SC
    T = 48                                   # cells per tile -> <= 4.6k quads per Roblox MeshPart
    names = ["Sand", "Ground", "QuayStone", "SeaBed", "Rock"]
    rock = down(ROCK)
    for ti in range(0, nz - 1, T):
        for tj in range(0, nx - 1, T):
            i1, j1 = min(ti + T, nz - 1), min(tj + T, nx - 1)
            sub = np.s_[ti:i1 + 1, tj:j1 + 1]
            hh = H[sub]
            if hh.max() < -1.0:
                continue                      # open sea tile: the flat sea floor plane covers it
            if sandy[sub].max() < 0.02 and dist[sub].min() >= 3:
                continue                      # inland tile without sand: hidden under the Island_Base slab
            ny_, nx_ = hh.shape
            verts = np.stack([WX[sub], WY[sub], hh], -1).reshape(-1, 3)
            ii = np.arange(ny_ * nx_).reshape(ny_, nx_)
            q = np.stack([ii[:-1, :-1], ii[1:, :-1], ii[1:, 1:], ii[:-1, 1:]], -1).reshape(-1, 4)
            hc = (hh[:-1, :-1] + hh[1:, :-1] + hh[1:, 1:] + hh[:-1, 1:]) / 4
            spread = np.maximum.reduce([hh[:-1, :-1], hh[1:, :-1], hh[1:, 1:], hh[:-1, 1:]]) - \
                     np.minimum.reduce([hh[:-1, :-1], hh[1:, :-1], hh[1:, 1:], hh[:-1, 1:]])
            sc_ = sandy[ti:i1, tj:j1]
            rk = rock[ti:i1, tj:j1]
            mi = np.where(hc < -0.3, 3, np.where(sc_ > 0.4, 0, np.where(spread > 1.2, 2, 1)))
            mi = np.where((rk > 0.3) & (hc > -2), 4, mi).ravel()
            hidden = ((sandy[ti:i1, tj:j1] < 0.02) & (dist[ti:i1, tj:j1] >= 4)).ravel()   # under the Island_Base slab
            q, mi = q[~hidden], mi[~hidden]
            if not len(q):
                continue
            me = bpy.data.meshes.new("Terrain_%d_%d" % (ti // T, tj // T))
            me.from_pydata(verts.tolist(), [], q.tolist())
            for nm in names:
                me.materials.append(mat(nm))
            me.polygons.foreach_set("material_index", mi.astype(np.int32))
            o = bpy.data.objects.new(me.name, me)
            COLL["02"].objects.link(o)
            finalize(o)
            # an open height-field has no inside: recalc_face_normals may point it down, and Roblox
            # culls back faces, so the beach would vanish from above. Force every face to face the sky.
            bm = bmesh.new()
            bm.from_mesh(o.data)
            bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
            down = [f for f in bm.faces if f.normal.z < 0]
            if down:
                bmesh.ops.reverse_faces(bm, faces=down)
            bm.to_mesh(o.data)
            bm.free()
    me = bpy.data.meshes.new("SeaFloor")
    a = 4000.0
    me.from_pydata([(-a, -a, -7.2), (a, -a, -7.2), (a, a, -7.2), (-a, a, -7.2)], [], [(0, 1, 2, 3)])
    me.materials.append(mat("SeaBed"))
    COLL["02"].objects.link(bpy.data.objects.new("SeaFloor", me))
    mbox = np.zeros(land.shape, bool)                    # marina beach: no raised island rim around the sand
    mbox[MARINA_BOX_PX[1]:MARINA_BOX_PX[3], MARINA_BOX_PX[0]:MARINA_BOX_PX[2] + 30] = True
    base = slab("Island_Base", ground & ~(SAND & (erode(SAND, 1) | mbox)), Z_LAND, -4.0, "Ground", "02", tol=0.4, min_area=20)
    base.data.materials.append(mat("QuayStone"))
    for f in base.data.polygons:
        if abs(f.normal.z) < 0.5:
            f.material_index = 1
    split_for_roblox(base)
    lawn = (GRASS | (dilate(GRASS, 1) & SIDEWALK)) & ~ROAD if FIX_ROADS_AND_MARKINGS else GRASS & ~dilate(ROAD, 0)
    lawn &= ~(dilate(water, 1) & ~dilate(SAND, 3))         # the quay profile owns every hard water edge
    for o in split_for_roblox(slab("Grass", lawn, Z_GRASS, Z_LAND - 0.3, "Grass", "02", min_area=20)):
        pass
    slab("Rocks", ROCK, Z_LAND + 0.6, -3.0, "Rock", "02", min_area=10)
    return H


# ----------------------------------------------------------------------------- 03 road network
def create_roads():
    if ROAD_GRAPH:
        split_for_roblox(slab("Roads_Asphalt", ASPH_F, Z_ROAD, Z_LAND - 0.3, "Asphalt", "03", tol=0.35, min_area=60, smooth=0))
        sw = slab("Roads_Sidewalks", SW_F, Z_WALK, Z_LAND - 0.3, "Sidewalk", "03", tol=0.35, min_area=12, smooth=0,
                  ss=SS_WALK)
        if sw:
            sw.data.materials.append(mat("Curb"))
            for f in sw.data.polygons:
                if abs(f.normal.z) < 0.5:
                    f.material_index = 1
            split_for_roblox(sw, tile=SIDEWALK_TILE, force=True)
        # curb band: road side of every sidewalk, same top as the sidewalk, vertical face down to the asphalt
        split_for_roblox(slab("Roads_Curbs", CURB_F, Z_WALK, Z_LAND - 0.3, "Curb", "03", tol=0.2, min_area=1,
                              smooth=0, ss=SS_WALK), tile=SIDEWALK_TILE, force=True)
        # curb ramps at the zebra ends: asphalt level at the kerb line -> sidewalk level RAMP_LENGTH inside
        if RAMPS:
            B = Builder("Curb_Ramps", ["Sidewalk"])
            zr = Z_ROAD + 0.01
            for kp, T, N, width, slope, total in RAMPS:
                fs = slope / total                       # slope from the road up to the kerb top, then a flat lip
                B.sweep(kp, N * total, T, 4, width / 2, -width / 2,
                        lambda f, fs=fs: zr + (Z_WALK + 0.01 - zr) * min(f / fs, 1.0), lambda f: Z_ROAD - 0.05, "Sidewalk",
                        f0=0.0, f1=fs)
                B.sweep(kp, N * total, T, 1, width / 2, -width / 2, lambda f: Z_WALK + 0.01, lambda f: Z_ROAD - 0.05,
                        "Sidewalk", f0=fs, f1=1.0)
            B.finish("03")
            print("RAMPS", len(RAMPS))
        split_for_roblox(slab("Port_Platform", PORT, Z_PORT, Z_LAND - 0.3, "PortConcrete", "03", min_area=50))
        return
    road_m = (dilate(ROAD, 1) & ~PARKING & ~PLAZA & ~PORT & ground) | ROAD if FIX_ROADS_AND_MARKINGS else ROAD
    split_for_roblox(slab("Roads_Asphalt", road_m, Z_ROAD, Z_LAND - 0.3, "Asphalt", "03", tol=0.4, min_area=60,
                          rounds=ROAD_SMOOTH if FIX_ROADS_AND_MARKINGS else 0))
    sw = slab("Roads_Sidewalks", SIDEWALK, Z_WALK, Z_LAND - 0.3, "Sidewalk", "03", tol=0.4, min_area=30,
              rounds=ROAD_SMOOTH if FIX_ROADS_AND_MARKINGS else 0)
    if sw and FIX_ROADS_AND_MARKINGS:                  # the sidewalk's own side faces are the curb (no extra overlay)
        sw.data.materials.append(mat("Curb"))
        for f in sw.data.polygons:
            if abs(f.normal.z) < 0.5:
                f.material_index = 1
    split_for_roblox(sw)
    if RUN_ROADS:
        split_for_roblox(slab("Port_Platform", PORT, Z_PORT, Z_LAND - 0.3, "PortConcrete", "03", min_area=50))
        return
    lines = CLS["white"] & ROAD & ~erode(CLS["white"], 3)
    split_for_roblox(slab("Road_Markings", lines, Z_ROAD + 0.03, Z_ROAD - 0.05, "RoadLine", "03", tol=0.35, min_area=3, smooth=0))
    split_for_roblox(slab("Port_Platform", PORT, Z_PORT, Z_LAND - 0.3, "PortConcrete", "03", min_area=50))


# ---------------------------------------------------------------- 04 bridges (exits + canal bridges)
def axis_of(rr, cc):
    pts = np.stack([cc, rr], 1).astype(np.float64)
    m = pts.mean(0)
    u, s_, vt = np.linalg.svd(pts - m, full_matrices=False)
    return m, vt[0], vt[1], pts


def box_obj(name, p0, p1, width, z0a, z0b, thick, material, ck, n=1):
    """Deck-like box from p0 to p1 (world XY), top height ramps z0a -> z0b with n segments."""
    d = Vector((p1[0] - p0[0], p1[1] - p0[1], 0))
    L = d.length
    t = d.normalized()
    side = Vector((-t.y, t.x, 0)) * (width / 2)
    bm = bmesh.new()
    rings = []
    for k in range(n + 1):
        f = k / n
        c = Vector((p0[0], p0[1], 0)) + d * f
        z = z0a + (z0b - z0a) * f if n == 1 else z0a + (z0b - z0a) * (f * f * (3 - 2 * f))
        ring = [bm.verts.new(c - side + Vector((0, 0, z))), bm.verts.new(c + side + Vector((0, 0, z))),
                bm.verts.new(c + side + Vector((0, 0, z - thick))), bm.verts.new(c - side + Vector((0, 0, z - thick)))]
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        for k in range(4):
            bm.faces.new((a[k], a[(k + 1) % 4], b[(k + 1) % 4], b[k]))
    bm.faces.new(rings[0][::-1])
    bm.faces.new(rings[-1])
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat(material))
    o = bpy.data.objects.new(name, me)
    COLL[ck].objects.link(o)
    finalize(o)
    return o


def bridge_profile(name, p0, p1, width, zfun, n, ck="04", rails=True, pillars_every=0.0, deck_mat="Asphalt"):
    """Bridge along p0->p1 with height zfun(f): deck, guardrails, pillars."""
    d = Vector((p1[0] - p0[0], p1[1] - p0[1], 0))
    t = d.normalized()
    nrm = Vector((-t.y, t.x, 0))
    bm = bmesh.new()

    def strip(off_a, off_b, top_add, thick):
        rings = []
        for k in range(n + 1):
            f = k / n
            c = Vector((p0[0], p0[1], 0)) + d * f
            z = zfun(f) + top_add
            rings.append([bm.verts.new(c + nrm * off_a + Vector((0, 0, z))), bm.verts.new(c + nrm * off_b + Vector((0, 0, z))),
                          bm.verts.new(c + nrm * off_b + Vector((0, 0, z - thick))), bm.verts.new(c + nrm * off_a + Vector((0, 0, z - thick)))])
        for a, b in zip(rings, rings[1:]):
            for k in range(4):
                bm.faces.new((a[k], b[k], b[(k + 1) % 4], a[(k + 1) % 4]))
        bm.faces.new(rings[0])
        bm.faces.new(rings[-1][::-1])
    strip(width / 2, -width / 2, 0.0, 1.2)
    me = bpy.data.meshes.new(name + "_Deck")
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat(deck_mat))
    deck = bpy.data.objects.new(me.name, me)
    COLL[ck].objects.link(deck)
    finalize(deck)
    if rails:
        bm = bmesh.new()
        strip(width / 2 + 0.6, width / 2, 1.1, 1.1)
        strip(-width / 2, -width / 2 - 0.6, 1.1, 1.1)
        me = bpy.data.meshes.new(name + "_Guardrails")
        bm.to_mesh(me)
        bm.free()
        me.materials.append(mat("Guardrail"))
        o = bpy.data.objects.new(me.name, me)
        COLL[ck].objects.link(o)
        finalize(o)
    if pillars_every:
        L = d.length
        k = 1
        while k * pillars_every < L - 2:
            f = k * pillars_every / L
            c = Vector((p0[0], p0[1], 0)) + d * f
            z = zfun(f) - 1.2
            if z > Z_LAND + 0.5:
                bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=1.4, depth=z + 7.0, location=(c.x, c.y, (z - 7.0) / 2))
                p = bpy.context.object
                p.name = name + "_Pillar"
                p.data.materials.append(mat("Pillar"))
                link(p, ck)
                finalize(p)
            k += 1
    return deck


def create_bridges():
    if ROAD_GRAPH:
        z0 = Z_ROAD + 0.03                               # never coplanar with the road it lands on
        nc = 0
        for b_ in RG_BRIDGES:
            p0, p1 = to_world(*b_["p0"]), to_world(*b_["p1"])
            if b_["kind"] == "exit":
                nm = "Exit_Bridge_%s" % ("NW" if b_["p1"][1] < IH / 2 else "SW")
                zexit = lambda f: z0 + (BRIDGE_EDGE_Z - z0) * (f * f * (3 - 2 * f))
                bridge_detailed(nm, p0, p1, b_["w"], zexit, 48, "highway")
            else:
                nc += 1
                rf = b_["rf"]

                def zf(f, rf=rf):
                    u = f / rf if f < rf else ((1 - f) / rf if f > 1 - rf else 1.0)
                    return z0 + (CANAL_CLEAR + 1.2 - z0) * (u * u * (3 - 2 * u))
                bridge_detailed("Canal_Bridge_%02d" % nc, p0, p1, b_["w"], zf, 28, "canal", ends=(rf, 1 - rf))
        return
    # two highway exits to the mainland (NW and SW), rising to BRIDGE_EDGE_Z at the edge of the map
    for n, (rr, cc) in enumerate(edge_comp):
        m, ax, perp, pts = axis_of(rr, cc)
        proj = (pts - m) @ ax
        ends = [m + ax * proj.min(), m + ax * proj.max()]
        ic = np.array(CENTER)
        inner, outer = sorted(ends, key=lambda p: np.hypot(*(p - ic)))
        dirv = (outer - inner) / np.hypot(*(outer - inner))
        inner = inner - dirv * 6                        # tie into the coastal road
        ts = [t_ for t_ in ((0 - outer[0]) / dirv[0] if dirv[0] else 1e9, (IW - 1 - outer[0]) / dirv[0] if dirv[0] else 1e9,
                            (0 - outer[1]) / dirv[1] if dirv[1] else 1e9, (IH - 1 - outer[1]) / dirv[1] if dirv[1] else 1e9) if t_ >= 0]
        outer = outer + dirv * (min(ts) if ts else 0)
        width = max(ROAD_WIDTH, 2 * np.sqrt(3) * np.std((pts - m) @ perp) * SC)
        nm = "Exit_Bridge_%s" % ("NW" if outer[1] < IH / 2 else "SW")
        if FIX_BRIDGES:                                 # start at the shoreline: no deck/barriers over the junction
            k = 1
            while k < 200 and inside(ground, *(inner + (outer - inner) * k / 200)):
                k += 1
            inner = inner + (outer - inner) * max(0, k - 3) / 200
        z0 = Z_ROAD + (0.03 if FIX_BRIDGES else 0.0)
        zexit = lambda f, z0=z0: z0 + (BRIDGE_EDGE_Z - z0) * (f * f * (3 - 2 * f))
        if RUN_BRIDGES:
            bridge_detailed(nm, to_world(*inner), to_world(*outer), width, zexit, 48, "highway")
        else:
            bridge_profile(nm, to_world(*inner), to_world(*outer), width, zexit, 40, pillars_every=36.0)
        lines = None
    # canal bridges: arch over the water with clearance for boats
    for n, (rr, cc) in enumerate(CANAL_BR):
        m, ax, perp, pts = axis_of(rr, cc)
        best = None
        for a_ in (ax, perp):
            pr = (pts - m) @ a_
            other = np.array([-a_[1], a_[0]])
            wid = 2 * np.sqrt(3) * np.std((pts - m) @ other)
            span = pr.max() - pr.min()
            score = 0
            for sgn in (-1, 1):
                p = m + a_ * (pr.max() if sgn > 0 else pr.min()) + a_ * sgn * 6
                i, j = int(round(p[1])), int(round(p[0]))
                if 0 <= i < IH and 0 <= j < IW and not water[i, j]:
                    score += 1
            cand = (score, a_, pr.min(), pr.max(), wid)
            if best is None or cand[0] > best[0]:
                best = cand
        _, a_, lo, hi, wid = best
        ramp = 12.0 / SC
        p0 = m + a_ * (lo - ramp)
        p1 = m + a_ * (hi + ramp)
        span_px = hi - lo + 2 * ramp

        def zf(f, rf=ramp / span_px):
            if f < rf:
                u = f / rf
            elif f > 1 - rf:
                u = (1 - f) / rf
            else:
                u = 1.0
            z0 = Z_ROAD + (0.03 if FIX_BRIDGES else 0.0)      # never coplanar with the road it lands on
            return z0 + (CANAL_CLEAR + 1.2 - z0) * (u * u * (3 - 2 * u))
        if RUN_BRIDGES:
            rf = ramp / span_px
            bridge_detailed("Canal_Bridge_%02d" % (n + 1), to_world(*p0), to_world(*p1), max(wid * SC, 16.0), zf, 28,
                            "canal", ends=(rf, 1 - rf))
        else:
            bridge_profile("Canal_Bridge_%02d" % (n + 1), to_world(*p0), to_world(*p1), max(wid * SC, 16.0), zf, 24)


# ----------------------------------------------------------------------------------- docks
def create_docks(H):
    deck = slab("Docks_Wood", DOCK & ~PIER, Z_DOCK, Z_DOCK - 0.5, "Wood", "05", tol=0.3, min_area=40, smooth=0)
    if PIER.any():
        # marina combs / finger jetties: rebuilt as straight plank decks on posts along their centre lines
        B = Builder("Marina_Piers", ["Wood", "WoodDark"])
        def plank_deck(c0, c1, width):
            """Straight deck from pixel c0 to c1: frame, plank seams, posts every ~6 studs."""
            d = (c1 - c0) * SC
            L = max(float(np.hypot(*d)), 2.0)
            mid = (c0 + c1) / 2
            yw = math.atan2(-d[1], d[0])
            t_, n_ = Vector((math.cos(yw), math.sin(yw), 0)), Vector((-math.sin(yw), math.cos(yw), 0))
            B.box(wpos(mid[0], mid[1], Z_DOCK - 0.25), (L, width, 0.5), yw, "Wood")
            for k in range(int(L / 1.25)):
                B.box(wpos(mid[0], mid[1], Z_DOCK + 0.01) + t_ * (-L / 2 + 0.6 + k * 1.25), (0.12, width - 0.1, 0.05), yw, "WoodDark")
            for k in range(int(L / 6.0) + 1):
                for sg in (-1, 1):
                    q = wpos(mid[0], mid[1], 0) + t_ * (-L / 2 + 0.4 + k * min(6.0, L - 0.8)) + n_ * (sg * (width / 2 - 0.2))
                    B.cyl((q.x, q.y, (Z_DOCK - 7.0) / 2), 0.3, Z_DOCK + 7.0, "WoodDark", seg=6)
        n_spine = n_fing = 0
        for rr, cc in components(PIER, 25):
            m, ax, perp, pts = axis_of(rr, cc)
            u = np.round((pts - m) @ ax).astype(int)
            v = np.round((pts - m) @ perp).astype(int)
            vs, vc = np.unique(v, return_counts=True)
            vs_ = vs[np.argmax(vc)]                        # spine = most populated row along the main axis
            on = np.abs(v - vs_) <= 1
            plank_deck(m + ax * u[on].min() + perp * vs_, m + ax * u[on].max() + perp * vs_, 3.2)
            n_spine += 1
            off = ~on                                      # fingers = columns that stick out of the spine
            if off.sum() < 8:
                continue
            u0 = u.min()
            for side in (v > vs_ + 1, v < vs_ - 1):        # fingers = peaks of the per-column profile
                ss = off & side
                if ss.sum() < 4:
                    continue
                prof = np.bincount(u[ss] - u0, minlength=u.max() - u0 + 1).astype(float)
                sm = np.convolve(prof, [0.25, 0.5, 0.25], "same")
                peaks = [k for k in range(len(sm)) if sm[k] >= max(3.0, 0.5 * sm.max())
                         and sm[k] >= sm[max(0, k - 1)] and sm[k] > sm[min(len(sm) - 1, k + 1)] - 1e-9]
                chosen = []
                for k in sorted(peaks, key=lambda k: -sm[k]):
                    if all(abs(k - q) >= 4 for q in chosen):
                        chosen.append(k)
                for k in chosen:
                    col = ss & (np.abs(u - (u0 + k)) <= 1)
                    if col.sum() < 3:
                        continue
                    vend = v[col].max() if v[col].mean() > vs_ else v[col].min()
                    if abs(vend - vs_) < 3:
                        continue
                    plank_deck(m + ax * (u0 + k) + perp * vs_, m + ax * (u0 + k) + perp * vend, 2.4)
                    n_fing += 1
        print("MARINA piers:", n_spine, "fingers:", n_fing)
        B.finish("05")
    slab("Boardwalk", BOARD, Z_DOCK - 0.1, Z_SAND_LO - 0.2, "Wood", "05", tol=0.35, min_area=10)
    if RUN_PORT:
        return                                  # detail_port() adds proper pilings
    rr, cc = np.nonzero(erode(DOCK, 1) & water)
    sel = (rr % 9 == 0) & (cc % 9 == 0)
    for i, j in zip(rr[sel], cc[sel]):
        x, y = to_world(j, i)
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.35, depth=8.0, location=(x, y, Z_DOCK - 4.3))
        p = bpy.context.object
        p.name = "Dock_Post"
        p.data.materials.append(mat("Wood"))
        link(p, "05")
        finalize(p)


# ------------------------------------------------------------------------------- 05 lots + palms
def create_lots():
    if ROAD_GRAPH:
        return create_city()
    cx0, cy0 = CENTER
    for n, (rr, cc) in enumerate(components(PARKING | PLAZA, 300)):
        m = np.zeros(land.shape, bool)
        m[rr, cc] = True
        x, y = cc.mean(), rr.mean()
        rx, ry = (x - cx0) / (IW * 0.33), (y - cy0) / (IH * 0.45)
        if PLAZA[rr, cc].mean() > 0.5:
            zone = "Lot_Plaza"
        elif abs(x - 685) < 70 and abs(y - 397) < 55:
            zone = "Lot_Bank"
        elif x > 760 and y > 450:
            zone = "Lot_Marina"
        else:
            zone = "Lot_Downtown"
        slab("%s_%02d" % (zone, n + 1), m, Z_LOT, Z_LAND - 0.3, zone if zone != "Lot_Downtown" or PARKING[rr, cc].mean() < 0.5 else "Parking",
             "06", min_area=40)


def palm_mesh(variant=0):
    """Stylised low-poly palm: ringed curved trunk, folded drooping fronds, young upright fronds, coconuts."""
    Ht, lean, nfr, flen = ((13.5, 1.4, 8, 7.0), (16.5, 2.6, 9, 8.0), (19.5, 3.6, 10, 8.6))[variant % 3]
    bm = bmesh.new()
    seg, rings = 7, 10
    prev, tf = None, []
    for k in range(rings + 1):
        f = k / rings
        cx, z = lean * f * f, Ht * f
        r = (0.78 - 0.34 * f) * (1.07 if k % 2 else 1.0)
        ring = [bm.verts.new((cx + r * math.cos(a_ * math.tau / seg), r * math.sin(a_ * math.tau / seg), z)) for a_ in range(seg)]
        if prev:
            for a_ in range(seg):
                tf.append(bm.faces.new((prev[a_], prev[(a_ + 1) % seg], ring[(a_ + 1) % seg], ring[a_])))
        prev = ring
    tf.append(bm.faces.new(prev))
    top = Vector((lean, 0, Ht))
    leaf, leaf2 = [], []
    for k in range(nfr + 3):
        young = k >= nfr
        a_ = (k / nfr * math.tau + 0.2 * (k % 2)) if not young else (k - nfr) / 3 * math.tau + 0.5
        dvec = Vector((math.cos(a_), math.sin(a_), 0))
        side = Vector((-dvec.y, dvec.x, 0))
        L = flen * (0.45 if young else (0.9 + 0.1 * (k % 3) / 2))
        pts = []
        for s_ in range(7):
            f = s_ / 6
            rise = (2.2 * math.sin(f * 1.9) - 4.2 * f * f) if not young else 2.6 * f
            c = top + dvec * (L * f) + Vector((0, 0, rise))
            wdt = (1.25 if not young else 0.7) * math.sin(math.pi * min(f + 0.1, 1.0)) + 0.04
            fold = Vector((0, 0, 0.35 * wdt))                       # V-fold along the mid rib
            pts.append((bm.verts.new(c - side * wdt), bm.verts.new(c + fold), bm.verts.new(c + side * wdt)))
        for p_, q in zip(pts, pts[1:]):
            for fc in (bm.faces.new((p_[0], q[0], q[1], p_[1])), bm.faces.new((p_[1], q[1], q[2], p_[2]))):
                (leaf2 if k % 2 else leaf).append(fc)
    nuts = []
    for k in range(4):
        a_ = k / 4 * math.tau
        r_ = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.42,
                                        matrix=Matrix.Translation(top + Vector((0.65 * math.cos(a_), 0.65 * math.sin(a_), -0.55))))
        nuts += list({f for v in r_["verts"] for f in v.link_faces})
    for fl, idx in ((tf, 0), (leaf, 1), (leaf2, 2), (nuts, 3)):
        for f in fl:
            f.material_index = idx
    me = bpy.data.meshes.new("Palm%d" % variant)
    bm.to_mesh(me)
    bm.free()
    for nm in ("PalmTrunk", "PalmLeaf", "PalmLeafDark", "Coconut"):
        me.materials.append(mat(nm))
    return me


def scatter_palms(H):
    """One palm per palm drawn on the concept (+ small clusters when RUN_TERRAIN), merged per Roblox tile."""
    variants = [palm_mesh(v) for v in range(3)]
    rng = random.Random(11)
    out = bmesh.new()
    K = 2
    spots = []
    for rr, cc in components(CLASS_PALM, 12):
        if len(rr) > 600:
            continue
        y, x = rr.mean(), cc.mean()
        spots.append((x, y))
        if RUN_TERRAIN and rng.random() < 0.35:            # clusters of 2-3 palms
            for _ in range(rng.randint(1, 2)):
                a_, d_ = rng.uniform(0, math.tau), rng.uniform(2.6, 4.5)
                xx, yy = x + d_ * math.cos(a_), y + d_ * math.sin(a_)
                if inside((GRASS | SAND) & ~ROAD, xx, yy):
                    spots.append((xx, yy))
    no_palm = dilate(PARKING | PLAZA, 2) if ROAD_GRAPH else np.zeros(land.shape, bool)
    if ROAD_GRAPH:
        for r_, h_, m_, k_ in CITY_BLDS:
            no_palm |= dilate(rect_mask(r_), 3)
    club_spots = [to_px(*p) for p in CLUB_PALMS]
    for x, y in spots + club_spots:
        own = (x, y) in club_spots
        if not own and inside(marina_pave_dilated(), x, y):
            continue
        if not own and inside(no_palm, x, y):
            continue
        if not own:                                                # areas that place their own props
            wx0_, wy0_ = to_world(x, y)
            if any(r_[0] <= wx0_ <= r_[2] and r_[1] <= wy0_ <= r_[3] for r_ in NO_PALM_RECTS):
                continue
        if not own and CLUB_ZONE:                                  # the club block places its own palms
            wx_, wy_ = to_world(x, y)
            if CLUB_ZONE[0] <= wx_ <= CLUB_ZONE[2] and CLUB_ZONE[1] <= wy_ <= CLUB_ZONE[3]:
                continue
        i, j = min(int(y / K), H.shape[0] - 1), min(int(x / K), H.shape[1] - 1)
        z = Z_WALK + 0.32 if own else Z_GRASS if inside(GRASS, x, y) else max(H[i, j], Z_SAND_LO)
        if z < 0.2:
            continue
        wx, wy = to_world(x, y)
        s_ = rng.uniform(0.85, 1.15)
        mtx = Matrix.LocRotScale(Vector((wx, wy, z - 0.3)), __import__("mathutils").Euler((0, 0, rng.uniform(0, math.tau))),
                                 Vector((s_, s_, s_)))
        me = variants[rng.randrange(3)] if RUN_TERRAIN else variants[1]
        tmp = bmesh.new()
        tmp.from_mesh(me)
        bmesh.ops.transform(tmp, matrix=mtx, verts=tmp.verts)
        tmp_me = bpy.data.meshes.new("tmp")
        tmp.to_mesh(tmp_me)
        tmp.free()
        out.from_mesh(tmp_me)
        bpy.data.meshes.remove(tmp_me)
    pm = bpy.data.meshes.new("Palms")
    out.to_mesh(pm)
    out.free()
    for m_ in variants[0].materials:
        pm.materials.append(m_)
    for v in variants:
        bpy.data.meshes.remove(v)
    o = bpy.data.objects.new("Palms", pm)
    COLL["02"].objects.link(o)
    split_for_roblox(o)


CLASS_PALM = classify(PX)["palm"] & ground


# ===================================================================================== DETAIL PHASES
# Shared helpers --------------------------------------------------------------------------------------
class Builder:
    """Collects many small low-poly parts (boxes, cylinders, sweeps) into ONE mesh with material slots,
    so props do not explode into thousands of Roblox parts."""

    def __init__(self, name, mats):
        self.name, self.mats, self.bm = name, list(mats), bmesh.new()

    def _tag(self, verts, m):
        idx = self.mats.index(m) if m else 0
        for v in verts:
            for f in v.link_faces:
                f.material_index = idx

    def box(self, c, size, yaw=0.0, m=None):
        mtx = Matrix.Translation(Vector(c)) @ Matrix.Rotation(yaw, 4, "Z") @ Matrix.Diagonal((size[0], size[1], size[2], 1.0))
        self._tag(bmesh.ops.create_cube(self.bm, size=1.0, matrix=mtx)["verts"], m)

    def cyl(self, c, r, h, m=None, seg=8, r2=None):
        res = bmesh.ops.create_cone(self.bm, cap_ends=True, cap_tris=False, segments=seg, radius1=r,
                                    radius2=r if r2 is None else r2, depth=h, matrix=Matrix.Translation(Vector(c)))
        self._tag(res["verts"], m)

    def rock(self, c, r, rng, m):
        c = Vector(c)
        res = bmesh.ops.create_icosphere(self.bm, subdivisions=1, radius=1.0, matrix=Matrix.Translation(c))
        sx, sy, sz = r * rng.uniform(0.8, 1.3), r * rng.uniform(0.8, 1.3), r * rng.uniform(0.45, 0.8)
        rot = Matrix.Rotation(rng.uniform(0, math.tau), 3, "Z")
        for v in res["verts"]:
            d = v.co - c
            v.co = c + rot @ Vector((d.x * sx, d.y * sy, d.z * sz)) * rng.uniform(0.85, 1.15)
        self._tag(res["verts"], m)

    def sweep(self, P0, D, N, n, off_a, off_b, top, bot, m, f0=0.0, f1=1.0):
        """Closed box-section strip along P0 + D*f between side offsets off_a/off_b, heights top(f)/bot(f)."""
        rings = []
        for k in range(n + 1):
            f = f0 + (f1 - f0) * k / n
            c = P0 + D * f
            zt, zb = top(f), bot(f)
            rings.append([self.bm.verts.new(c + N * off_a + Vector((0, 0, zt))), self.bm.verts.new(c + N * off_b + Vector((0, 0, zt))),
                          self.bm.verts.new(c + N * off_b + Vector((0, 0, zb))), self.bm.verts.new(c + N * off_a + Vector((0, 0, zb)))])
        faces = []
        for a_, b_ in zip(rings, rings[1:]):
            for k in range(4):
                faces.append(self.bm.faces.new((a_[k], b_[k], b_[(k + 1) % 4], a_[(k + 1) % 4])))
        faces += [self.bm.faces.new(rings[0]), self.bm.faces.new(rings[-1][::-1])]
        idx = self.mats.index(m)
        for f in faces:
            f.material_index = idx

    def finish(self, ck, split=True):
        if not len(self.bm.faces):
            self.bm.free()
            return []
        me = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(me)
        self.bm.free()
        for nm in self.mats:
            me.materials.append(mat(nm))
        o = bpy.data.objects.new(self.name, me)
        COLL[ck].objects.link(o)
        finalize(o)
        return split_for_roblox(o) if split else [o]


def inside(mask, x, y):
    i, j = int(round(y)), int(round(x))
    return 0 <= i < IH and 0 <= j < IW and bool(mask[i, j])


def greedy(mask, spacing, rng=None, limit=None):
    """Points of `mask` (pixel x, y) at least `spacing` pixels apart."""
    ys, xs = np.nonzero(mask)
    order = np.arange(len(xs))
    if rng:
        rng.shuffle(order)
    keep, grid = [], {}
    for k in order:
        x, y = xs[k], ys[k]
        gx, gy = int(x // spacing), int(y // spacing)
        ok = True
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                for (qx, qy) in grid.get((gx + dx, gy + dy), ()):
                    if (qx - x) ** 2 + (qy - y) ** 2 < spacing * spacing:
                        ok = False
                        break
                if not ok:
                    break
            if not ok:
                break
        if ok:
            keep.append((float(x), float(y)))
            grid.setdefault((gx, gy), []).append((x, y))
            if limit and len(keep) >= limit:
                break
    return keep


def direction_field(mask, r):
    """Unit vectors (pixel space) pointing towards `mask`."""
    f = blur(mask, r)
    gy, gx = np.gradient(f)
    n = np.hypot(gx, gy) + 1e-9
    return gx / n, gy / n


def wvec(dx, dy):
    """Pixel-space direction -> world XY unit vector."""
    v = Vector((dx, -dy, 0))
    return v.normalized() if v.length > 1e-9 else Vector((1, 0, 0))


def wpos(x, y, z):
    wx, wy = to_world(x, y)
    return Vector((wx, wy, z))


def to_px(wx, wy):
    return (wx / SC + CENTER[0], -wy / SC + CENTER[1])


# ------------------------------------------------------------------------------------ bridges (detailed)
def bridge_detailed(name, p0, p1, width, zfun, n, style, ends=(0.0, 1.0)):
    """Highway exits: thick deck on twin girders, jersey barriers + rail, lane markings, piers with caps,
    abutment where it lands on the island.  Canal bridges: arched underside, abutments on both banks,
    post-and-rail railings, centre dashes.  Bridge endpoints are unchanged."""
    P0 = Vector((p0[0], p0[1], 0))
    D = Vector((p1[0] - p0[0], p1[1] - p0[1], 0))
    L = D.length
    T = D.normalized()
    N = Vector((-T.y, T.x, 0))
    yaw = math.atan2(T.y, T.x)
    hw = width / 2
    B = Builder(name, ["Asphalt", "BridgeConcrete", "Guardrail", "RoadLine", "RoadYellow", "Pillar", "Sidewalk", "Curb"])
    B.sweep(P0, D, N, n, hw, -hw, lambda f: zfun(f), lambda f: zfun(f) - 0.35, "Asphalt")

    def dashes(off, dash, gap, mtl, w=0.4):
        s0 = 3.0
        while s0 + dash < L - 3.0:
            B.sweep(P0, D, N, 2, off + w / 2, off - w / 2, lambda f: zfun(f) + 0.02, lambda f: zfun(f) - 0.05, mtl,
                    f0=s0 / L, f1=(s0 + dash) / L)
            s0 += dash + gap

    if style == "highway":
        deck_t = 2.4
        B.sweep(P0, D, N, n, hw + 1.1, -hw - 1.1, lambda f: zfun(f) - 0.35, lambda f: zfun(f) - deck_t, "BridgeConcrete")
        for sgn in (1, -1):
            B.sweep(P0, D, N, n, sgn * (hw + 1.1), sgn * (hw + 0.15), lambda f: zfun(f) + 1.1, lambda f: zfun(f) - 0.35, "BridgeConcrete")
            B.sweep(P0, D, N, n, sgn * (hw + 0.8), sgn * (hw + 0.45), lambda f: zfun(f) + 1.7, lambda f: zfun(f) + 1.1, "Guardrail")
            B.sweep(P0, D, N, n, sgn * (hw * 0.55 + 0.9), sgn * (hw * 0.55 - 0.9), lambda f: zfun(f) - deck_t,
                    lambda f: zfun(f) - deck_t - 1.6, "BridgeConcrete")
            B.sweep(P0, D, N, n, sgn * 0.5, sgn * 0.2, lambda f: zfun(f) + 0.02, lambda f: zfun(f) - 0.05, "RoadYellow")
            B.sweep(P0, D, N, n, sgn * (hw - 0.7), sgn * (hw - 1.1), lambda f: zfun(f) + 0.02, lambda f: zfun(f) - 0.05, "RoadLine")
            dashes(sgn * hw / 2, 4.0, 6.0, "RoadLine")
        s0 = 14.0
        while s0 < L - 6:
            f = s0 / L
            c = P0 + D * f
            if not inside(ground, *to_px(c.x, c.y)):
                zb = zfun(f) - deck_t - 1.6
                B.box((c.x, c.y, zb - 0.6), (2.6, width + 1.6, 1.2), yaw, "Pillar")         # pier cap
                for sgn in (1, -1):
                    q = c + N * (sgn * hw * 0.55)
                    h_ = zb - 1.2 + 7.5
                    B.cyl((q.x, q.y, -7.5 + h_ / 2), 1.15, h_, "Pillar", seg=10)
                    B.cyl((q.x, q.y, 0.1), 1.8, 1.2, "BridgeConcrete", seg=10)          # pile cap at the waterline
            s0 += 30.0
        c = P0 + T * 3.0                                                                   # abutment on the island
        B.box((c.x, c.y, (zfun(0) - 0.4 - 4.0) / 2), (6.0, width + 3.0, zfun(0) - 0.4 + 4.0), yaw, "BridgeConcrete")
    else:
        deck_t = 0.9
        arch = lambda f: 1.5 * ((2 * f - 1) ** 2)
        # raised walkway (sidewalk + curb) on both sides; the railing moves to its outer edge
        ww = SIDEWALK_WIDTH if BRIDGE_WALKWAYS else 0.0
        ow = hw + ww                                                   # outer edge of the walkway
        cw = CURB_WIDTH_STUDS * _U
        B.sweep(P0, D, N, n, ow + 0.6, -ow - 0.6, lambda f: zfun(f) - 0.35, lambda f: zfun(f) - deck_t - arch(f), "BridgeConcrete")
        for sgn in (1, -1):
            if ww:
                B.sweep(P0, D, N, n, sgn * (hw + cw), sgn * ow, lambda f: zfun(f) + CURB_H, lambda f: zfun(f) - 0.35, "Sidewalk")
                B.sweep(P0, D, N, n, sgn * hw, sgn * (hw + cw), lambda f: zfun(f) + CURB_H, lambda f: zfun(f) - 0.35, "Curb")
            B.sweep(P0, D, N, n, sgn * (ow + 0.55), sgn * (ow + 0.2), lambda f: zfun(f) + 1.25 + (CURB_H if ww else 0),
                    lambda f: zfun(f) + 1.0 + (CURB_H if ww else 0), "Guardrail")
            B.sweep(P0, D, N, n, sgn * (ow + 0.6), sgn * (ow - 0.1), lambda f: zfun(f) + 0.25 + (CURB_H if ww else 0),
                    lambda f: zfun(f) - 0.35, "BridgeConcrete")
            s0 = 1.0
            while s0 < L - 0.5:
                f = s0 / L
                q = P0 + D * f + N * (sgn * (ow + 0.37))
                B.box((q.x, q.y, zfun(f) + 0.62 + (CURB_H if ww else 0)), (0.28, 0.28, 0.8), yaw, "Guardrail")
                s0 += 2.2
        dashes(0.0, 2.5, 3.5, "RoadLine", w=0.35)
        for f in ends:                                                                    # abutments on both banks
            c = P0 + D * f
            top_ = zfun(f) - 0.4
            B.box((c.x, c.y, (top_ - 4.5) / 2), (3.2, 2 * ow + 2.4, top_ + 4.5), yaw, "BridgeConcrete")
    B.finish("04")


# ------------------------------------------------------------------------------- phase 1: terrain
def detail_terrain(H):
    rng = random.Random(5)
    wet = water | CBR_MASK
    keep_open = dilate(CBR_MASK, 9) | dilate(EXIT, 12) | dilate(DOCK, 4)
    # concrete coping on every quay / retaining wall where hard ground meets water
    if FIX_WATER_AND_SHORES:
        # constant-width (2.5 stud) coping ring that follows the quay edge, cut cleanly near bridges/piers
        gm = ground & ~SAND & ~PORT & ~ROCK
        outer_f = blur(gm, 1)
        inner_f = blur(erode(gm, 2), 1)
        mbox = np.zeros(land.shape, bool)                # the marina builds its own tiled quay (create_marina_seawall)
        mbox[:] = True                                    # replaced map-wide by the tiled quay (create_marina_seawall)
        field = np.minimum.reduce([outer_f, 1 - inner_f, blur(dilate(wet, 3), 1), 1 - blur(keep_open, 1), 1 - blur(mbox, 1)])
        slab("Seawall_Coping", field, Z_WALK + 0.15, Z_LAND - 0.6, "Coping", "02", tol=0.3, min_area=8, smooth=0)
    else:
        coping = ground & ~SAND & ~PORT & dilate(wet, 1) & ~(keep_open & ROAD)
        slab("Seawall_Coping", coping, Z_WALK + 0.15, Z_LAND - 0.6, "Coping", "02", tol=0.35, min_area=8)
    # raised curbs around grass blocks / parks
    curb = GRASS & ~erode(GRASS, 1) & ~dilate(wet, 2)
    if not FIX_ROADS_AND_MARKINGS:                     # with the fix the sidewalks already frame every lawn
        split_for_roblox(slab("Grass_Curbs", curb, Z_GRASS + 0.22, Z_LAND - 0.2, "Curb", "02", tol=0.35, min_area=10))
    # paths across the bigger parks
    paths = np.zeros(land.shape, bool)
    for rr, cc in components(erode(GRASS, 3), 2800):
        if MARINA_BOX_PX[0] <= cc.mean() <= MARINA_BOX_PX[2] and MARINA_BOX_PX[1] <= rr.mean() <= MARINA_BOX_PX[3]:
            continue                                   # the marina park has its own paving (create_marina_paving)
        comp = np.zeros(land.shape, bool)
        comp[rr, cc] = True
        comp = dilate(comp, 3) & GRASS
        m, ax, perp, pts = axis_of(rr, cc)
        r0, r1 = max(0, rr.min() - 4), min(IH, rr.max() + 5)
        c0, c1 = max(0, cc.min() - 4), min(IW, cc.max() + 5)
        yy, xx = np.mgrid[r0:r1, c0:c1]
        rel = np.stack([xx - m[0], yy - m[1]], -1)
        along, across = rel @ ax, rel @ perp
        rad = np.hypot(along, across)
        pmask = ((np.abs(across) < 1.6) | (np.abs(along) < 1.6) | (rad < 6)) & ~(rad < 3.2)
        paths[r0:r1, c0:c1] |= pmask & comp[r0:r1, c0:c1]
    slab("Park_Paths", paths & ~curb, Z_GRASS + 0.05, Z_GRASS - 0.1, "ParkPath", "02", tol=0.35, min_area=6)
    # coastal boulders on the beach edge and around the cliffs
    B = Builder("Coastal_Rocks", ["Rock", "RockLight"])
    shore = water & dilate(SAND | ROCK, 3) & ~dilate(DOCK | EXIT | CBR_MASK, 8) & ~CANAL_W
    mb = np.zeros(land.shape, bool)                       # the marina seats its own boulders
    mb[MARINA_BOX_PX[1]:MARINA_BOX_PX[3], MARINA_BOX_PX[0]:MARINA_BOX_PX[2] + 30] = True
    shore &= ~mb
    for x, y in greedy(shore, 15, rng):
        if rng.random() < 0.35:
            continue
        for k in range(rng.randint(1, 3)):
            ox, oy = (rng.uniform(-2.2, 2.2), rng.uniform(-2.2, 2.2)) if k else (0, 0)
            B.rock(wpos(x + ox, y + oy, -0.5), rng.uniform(1.2, 3.0), rng, rng.choice(["Rock", "RockLight"]))
    for x, y in greedy(ROCK, 10, rng):
        B.rock(wpos(x, y, Z_LAND + 0.4), rng.uniform(1.5, 3.2), rng, rng.choice(["Rock", "RockLight"]))
    B.finish("02")


# --------------------------------------------------------------------------------- phase 2: roads
def intersections():
    sk = thin_mask(ROAD)
    for _ in range(10):                                         # prune short spurs
        sk &= ~(neighbours(sk) == 1)
    branch = sk & (neighbours(sk) >= 3)
    centres = []
    for rr, cc in components(dilate(branch, 6)):
        cx, cy = cc.mean(), rr.mean()
        hits = [inside(ROAD, cx + 20 * math.cos(a), cy + 20 * math.sin(a)) for a in np.linspace(0, math.tau, 32, endpoint=False)]
        runs = sum(1 for k in range(32) if hits[k] and not hits[k - 1])
        if runs >= 3:
            centres.append((cx, cy))
    zone = np.zeros(land.shape, bool)
    for cx, cy in centres:
        r0, r1 = max(0, int(cy) - 20), min(IH, int(cy) + 21)
        c0, c1 = max(0, int(cx) - 20), min(IW, int(cx) + 21)
        yy, xx = np.mgrid[r0:r1, c0:c1]
        zone[r0:r1, c0:c1] |= (xx - cx) ** 2 + (yy - cy) ** 2 < 15 ** 2
    return sk, centres, zone


def straight_pieces(mask, cell, min_px, max_dev):
    """Split `mask` into grid cells and keep the pieces that are straight lines:
    -> list of (centre px, unit axis px, along-min, along-max).  Curves and blobs are dropped."""
    out = []
    ys, xs = np.nonzero(mask)
    if not len(xs):
        return out
    key = (ys // cell) * 10000 + (xs // cell)
    order = np.argsort(key, kind="stable")
    ys, xs, key = ys[order], xs[order], key[order]
    cuts = np.flatnonzero(np.diff(key)) + 1
    for gy, gx in zip(np.split(ys, cuts), np.split(xs, cuts)):
        y0, x0 = gy.min(), gx.min()
        loc = np.zeros((gy.max() - y0 + 1, gx.max() - x0 + 1), bool)
        loc[gy - y0, gx - x0] = True
        for rr, cc in components(loc, min_px):
            m, ax, perp, pts = axis_of(rr + y0, cc + x0)
            dev = np.abs((pts - m) @ perp)
            pr = (pts - m) @ ax
            if dev.max() <= max_dev and pr.max() - pr.min() >= min_px * 0.6:
                out.append((m, ax, pr.min(), pr.max()))
    return out


def yaw_px(ax):
    return math.atan2(-ax[1], ax[0])


def detail_roads(H):
    if ROAD_GRAPH:
        return detail_roads_graph(H)
    rng = random.Random(9)
    sk, centres, zone = intersections()
    print("ROADS intersections:", len(centres))
    near_br = dilate(CBR_MASK | EXIT, 4)
    zl = MARKING_Z - 0.015                             # 0.03-thick stripes: top = MARKING_Z, bottom inside the asphalt
    clean = FIX_ROADS_AND_MARKINGS
    drive = erode(ROAD, 2) & ~SIDEWALK                     # markings never leave the driving surface
    if not clean:
        curb = SIDEWALK & dilate(ROAD, 2) & ~ROAD
        split_for_roblox(slab("Curbs", curb, Z_WALK + 0.08, Z_LAND - 0.2, "Curb", "03", tol=0.35, min_area=6))
    # ---- lane centre dashes: only on straight stretches of the wider roads, evenly spaced
    B = Builder("Road_Lane_Dashes", ["RoadLine"])
    if clean:
        centre = sk & erode(ROAD, 4) & ~dilate(zone, 3) & ~near_br
        for m, ax, a0, a1 in straight_pieces(centre, 24, 8, 1.2):
            s0 = a0 * SC + 1.0
            while s0 + 3.0 <= a1 * SC - 1.0:
                c = m + ax * ((s0 + 1.5) / SC)
                if inside(drive, *c):
                    B.box(wpos(c[0], c[1], zl), (3.0, 0.45, 0.03), yaw_px(ax))
                s0 += 7.5
    else:
        ys, xs = np.nonzero(sk & ~zone & ~near_br)
        on = ((xs + ys) // 6) % 2 == 0
        dash = np.zeros(land.shape, bool)
        dash[ys[on], xs[on]] = True
        for rr, cc in components(dilate(dash, 1), 4):
            sel = dash[rr, cc]
            if sel.sum() < 3:
                continue
            m, ax, perp, pts = axis_of(rr[sel], cc[sel])
            pr = (pts - m) @ ax
            B.box(wpos(m[0], m[1], zl), ((pr.max() - pr.min() + 1) * SC, 0.45, 0.03), yaw_px(ax))
    B.finish("03")
    # ---- solid edge lines 2.5 studs inside the curb, straight stretches only
    if clean:
        B = Builder("Road_Edge_Lines", ["RoadLine"])
        band = erode(ROAD, 2) & ~erode(ROAD, 3) & dilate(erode(ROAD, 5), 4) & ~dilate(zone, 5) & ~near_br
        for m, ax, a0, a1 in straight_pieces(band, 30, 10, 1.0):
            c = m + ax * ((a0 + a1) / 2)
            B.box(wpos(c[0], c[1], zl), ((a1 - a0 + 1) * SC, 0.35, 0.03), yaw_px(ax))
        B.finish("03")
    else:
        f = blur(ROAD, 2)
        edge_field = np.clip(1 - np.abs(f - 0.86) / 0.06, 0, 1) * (ROAD & ~zone & ~near_br)
        split_for_roblox(slab("Road_Edge_Lines", edge_field, zl, Z_ROAD - 0.05, "RoadLine", "03", tol=0.3, min_area=3, smooth=0))
    # ---- zebra crossings: every stripe must lie fully on the driving surface
    B = Builder("Crosswalks", ["RoadLine"])
    for cx, cy in centres:
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            if not all(inside(ROAD, cx + dx * k, cy + dy * k) for k in range(10, 21, 2)):
                continue
            ax_, ay_ = cx + dx * 13.5, cy + dy * 13.5
            sp = sm = 0
            while sp < 20 and inside(ROAD, ax_ - dy * (sp + 1), ay_ + dx * (sp + 1)):
                sp += 1
            while sm < 20 and inside(ROAD, ax_ + dy * (sm + 1), ay_ - dx * (sm + 1)):
                sm += 1
            if sp + sm < 8:
                continue
            u = wvec(dx, dy)
            v = Vector((-u.y, u.x, 0))
            base = wpos(ax_, ay_, zl) + v * ((sp - sm) / 2 * SC)
            nstr = int(((sp + sm) * SC - 2.0) / 2.4)
            for k in range(nstr):
                c = base + v * (-(nstr - 1) * 1.2 + k * 2.4)
                ends = [c + u * 2.3 + v * 0.6, c - u * 2.3 - v * 0.6, c + u * 2.3 - v * 0.6, c - u * 2.3 + v * 0.6]
                if clean and not all(inside(ROAD & ~SIDEWALK & ~near_br, *to_px(e.x, e.y)) for e in ends):
                    continue
                B.box(c, (4.6, 1.2, 0.03), math.atan2(u.y, u.x))
    B.finish("03")
    # ---- street lamps: on the sidewalk, 2-3 px back from the kerb, away from crossings
    B = Builder("Street_Lamps", ["LampPole", "LampLight"])
    gx, gy = direction_field(ROAD, 3)
    if clean:
        cand = SIDEWALK & dilate(ROAD, 3) & ~dilate(ROAD, 2) & ~dilate(zone, 8) & ~PORT & ~near_br
    else:
        cand = SIDEWALK & dilate(ROAD, 2) & ~ROAD & ~dilate(zone, 4) & ~PORT
    for x, y in greedy(cand, 26, rng):
        i, j = int(y), int(x)
        u = wvec(gx[i, j], gy[i, j])
        yw = math.atan2(u.y, u.x)
        p = wpos(x, y, Z_WALK)
        B.cyl(p + Vector((0, 0, 0.3)), 0.45, 0.6, "LampPole", seg=8)
        B.cyl(p + Vector((0, 0, 6.0)), 0.22, 11.4, "LampPole", seg=8, r2=0.16)
        B.box(p + u * 1.6 + Vector((0, 0, 11.5)), (3.4, 0.25, 0.25), yw, "LampPole")
        B.box(p + u * 3.2 + Vector((0, 0, 11.35)), (1.6, 0.8, 0.4), yw, "LampPole")
        B.box(p + u * 3.2 + Vector((0, 0, 11.1)), (1.3, 0.6, 0.12), yw, "LampLight")
    B.finish("03")
    # ---- traffic lights: on the sidewalk corner (never on the road), arm reaching over the junction
    B = Builder("Traffic_Lights", ["LampPole", "SignalBox", "SignalRed", "SignalAmber", "SignalGreen"])
    walkable = (SIDEWALK & ~dilate(ROAD, 1)) if clean else (SIDEWALK | PLAZA | (GRASS & ~ROAD))
    for cx, cy in centres:
        for sx, sy in ((1, 1), (-1, -1)):
            spot = None
            for k in np.arange(10, 26, 0.7):
                x, y = cx + sx * k * 0.7071, cy + sy * k * 0.7071
                if inside(walkable, x, y) and not inside(ROAD, x, y):
                    spot = (x, y)
                    break
            if not spot:
                continue
            p = wpos(spot[0], spot[1], Z_WALK)
            u = (wpos(cx, cy, Z_WALK) - p).normalized()
            yw = math.atan2(u.y, u.x)
            B.cyl(p + Vector((0, 0, 4.5)), 0.25, 9.0, "LampPole", seg=8)
            B.box(p + u * 2.6 + Vector((0, 0, 8.6)), (5.2, 0.25, 0.25), yw, "LampPole")
            c = p + u * 4.8 + Vector((0, 0, 7.4))
            B.box(c, (0.8, 0.8, 2.4), yw, "SignalBox")
            n_ = Vector((-u.y, u.x, 0))
            for lz, lm in ((0.7, "SignalRed"), (0.0, "SignalAmber"), (-0.7, "SignalGreen")):
                for sgn in (1, -1):
                    B.box(c + n_ * (sgn * 0.42) + Vector((0, 0, lz)), (0.45, 0.06, 0.45), yw, lm)
    B.finish("03")
    parking_lines()


def parking_lines():
    B = Builder("Parking_Stall_Lines", ["RoadLine"])
    for rr, cc in components(PARKING, 300):
        if abs(cc.mean() - 685) < 70 and abs(rr.mean() - 397) < 55:
            continue                                   # the gold heist pad stays clean
        comp = np.zeros(land.shape, bool)
        comp[rr, cc] = True
        inner = erode(comp, 2)
        m, ax, perp, pts = axis_of(rr, cc)
        pu, pv = (pts - m) @ ax, (pts - m) @ perp
        rows, v = [], pv.min() + 2
        while v + 11 <= pv.max() - 2:
            rows.append(v)
            v += 11
            if v + 11 <= pv.max() - 2:
                rows.append(v)
                v += 11
            v += 13
        for v0 in rows:
            for uu in np.arange(pu.min() + 2, pu.max() - 1, 7.0):
                a_, b_ = m + ax * uu + perp * v0, m + ax * uu + perp * (v0 + 10)
                if inside(inner, *a_) and inside(inner, *b_):
                    c = (a_ + b_) / 2
                    B.box(wpos(c[0], c[1], Z_LOT + 0.005), (10 * SC, 0.35, 0.03), yaw_px(perp))
    B.finish("03")


def detail_roads_graph(H):
    """Markings and street furniture placed on the road graph itself:
    centre line (dashed white on streets, double yellow + lane dashes on avenues), solid edge lines,
    zebra crossings on every junction arm, lamps at a fixed rhythm on alternating sides, traffic lights
    on the junction corners.  Nothing is guessed from pixels, so nothing ends up off the asphalt."""
    rng = random.Random(9)
    zl = MARKING_Z - 0.015
    deg, arms = {}, {}
    for r in RG_ROADS:
        for e in ("a", "b"):
            if r[e] is not None:
                deg[r[e]] = deg.get(r[e], 0) + 1
                arms.setdefault(r[e], []).append((r, e))
    junction = {n for n, d in deg.items() if d >= 3}
    # clear zone around a junction (studs): half the widest crossing road + room for the zebra
    clear = {n: max(rr_["w"] for rr_, _ in arms[n]) / 2 + 5.5 for n in junction}
    # zebras only at real crossroads (CROSSWALK_MIN_ARMS or more arms), on every arm, so they read as a
    # pattern.  Where an arm has no zebra its markings run on up to the edge of the junction box.
    ZEBRA = set()
    for n in junction:
        if deg[n] >= CROSSWALK_MIN_ARMS and min(rr_["w"] for rr_, _ in arms[n]) >= CROSSWALK_MIN_ROAD_WIDTH - 0.1:
            for r, e in arms[n]:
                ZEBRA.add((n, id(r), e))
    box = {}

    def arm_dir(r, e):
        P = r["pts"] if e == "a" else r["pts"][::-1]
        v = P[min(len(P) - 1, 1)] - P[0]
        return v / max(np.hypot(*v), 1e-6)

    for n in junction:
        for r, e in arms[n]:
            u = arm_dir(r, e)
            # the junction box edge is set by the roads that cross this arm, not by its own continuation
            cross = [rr_["w"] for rr_, ee_ in arms[n] if not (rr_ is r and ee_ == e) and float(u @ arm_dir(rr_, ee_)) > -0.9]
            box[(n, id(r), e)] = max(cross or [r["w"]]) / 2 + 1.5

    def cut(n, r, e):
        """Distance (studs) from junction n along road r that stays free of lane markings."""
        if n is None or n not in junction:
            return 0.0
        return clear[n] if (n, id(r), e) in ZEBRA else box[(n, id(r), e)]
    near_br = dilate(CBR_MASK | EXIT, 3)
    drive = ROAD & ~near_br

    def runs(r):
        """Straight pieces (studs) of a road between its junction clear zones, as (P0, T, N, s0, s1)."""
        P = r["pts"]
        seg = np.hypot(*np.diff(P, axis=0).T) * SC
        S = np.concatenate([[0.0], np.cumsum(seg)])
        L = S[-1]
        lo = cut(r["a"], r, "a")
        hi = L - cut(r["b"], r, "b")
        out = []
        for k in range(len(P) - 1):
            a0, a1 = max(S[k], lo), min(S[k + 1], hi)
            if a1 - a0 < 0.5 or seg[k] < 1e-6:
                continue
            P0 = wpos(P[k][0], P[k][1], 0)
            T = (wpos(P[k + 1][0], P[k + 1][1], 0) - P0).normalized()
            out.append((P0 - T * S[k], T, Vector((-T.y, T.x, 0)), a0, a1))
        return out, L

    def on_road(p, extra=None):
        x, y = to_px(p.x, p.y)
        return inside(drive if extra is None else extra, x, y)

    B = Builder("Road_Markings_Graph", ["RoadLine", "RoadYellow"])
    n_dash = 0
    for r in RG_ROADS:
        hw = r["w"] / 2
        avenue = r["w"] >= AVENUE_WIDTH - 0.1
        pieces, L = runs(r)
        for P0, T, N, a0, a1 in pieces:
            yaw = math.atan2(T.y, T.x)
            # solid lines are cut into <= 6 stud boxes so each one can be checked against the asphalt
            def solid(off, w, m):
                s = a0
                while s < a1 - 0.2:
                    e = min(a1, s + 6.0)
                    c = P0 + T * ((s + e) / 2) + N * off
                    if on_road(c + T * ((e - s) / 2)) and on_road(c - T * ((e - s) / 2)):
                        B.box((c.x, c.y, zl), (e - s + 0.02, w, 0.03), yaw, m)
                    s = e
            for sgn in ((1, -1) if EDGE_LINES else ()):
                solid(sgn * (hw - 1.4), 0.35, "RoadLine")                      # edge lines
            if avenue:
                for sgn in (1, -1):
                    solid(sgn * 0.35, 0.25, "RoadYellow")                      # double yellow centre
            # dashes: global rhythm along the road so they line up across segment joints
            # lane divider exactly halfway between the inner edge of the double yellow and the inner edge of
            # the edge line (or the kerb when there are no edge lines), so both lanes of a direction match
            mid = ((0.35 + 0.125) + ((hw - 1.4 - 0.175) if EDGE_LINES else hw)) / 2
            offs = (mid, -mid) if avenue else (0.0,)
            s = math.ceil((a0 + 1.0) / 7.5) * 7.5
            while s + 3.0 <= a1 - 1.0:
                for off in offs:
                    c = P0 + T * (s + 1.5) + N * off
                    if on_road(c + T * 1.5) and on_road(c - T * 1.5):
                        B.box((c.x, c.y, zl), (3.0, 0.45, 0.03), yaw, "RoadLine")
                        n_dash += 1
                s += 7.5
    B.finish("03")
    # ---- zebra crossings on every arm of the crossroads in ZEBRA, just outside the crossing box
    B = Builder("Crosswalks", ["RoadLine"])
    n_zebra = 0
    for n in junction:
        for r, e in arms[n]:
            if (n, id(r), e) not in ZEBRA:
                continue
            P = r["pts"] if e == "a" else r["pts"][::-1]
            L = polylen(P) * SC
            d = clear[n] - 3.0
            if L < d + 6:
                continue
            seg = np.hypot(*np.diff(P, axis=0).T) * SC
            S = np.concatenate([[0.0], np.cumsum(seg)])
            k = int(np.searchsorted(S, d) - 1)
            k = max(0, min(k, len(P) - 2))
            f = (d - S[k]) / max(seg[k], 1e-6)
            q = P[k] + (P[k + 1] - P[k]) * f
            c0 = wpos(q[0], q[1], zl)
            T = (wpos(P[k + 1][0], P[k + 1][1], 0) - wpos(P[k][0], P[k][1], 0)).normalized()
            N = Vector((-T.y, T.x, 0))
            nstr = int((r["w"] - 3.0) / 2.4)
            ok = 0
            for j in range(nstr):
                c = c0 + N * (-(nstr - 1) * 1.2 + j * 2.4)
                if on_road(c + T * 2.2) and on_road(c - T * 2.2):
                    B.box(c, (4.4, 1.2, 0.03), math.atan2(T.y, T.x))
                    ok += 1
            if ok:
                n_zebra += 1
    print("CROSSWALKS", n_zebra)
    B.finish("03")
    # ---- street lamps: every 36 studs, alternating sides, in the middle of the sidewalk
    B = Builder("Street_Lamps", ["LampPole", "LampLight"])
    lamp_ok = SIDEWALK & ~near_br & ~PORT
    jpts = [RG_NODES[n] for n in junction]
    n_lamp = 0
    placed = []
    for r in RG_ROADS:
        pieces, L = runs(r)
        side = 1
        for P0, T, N, a0, a1 in pieces:
            s = math.ceil((a0 + 6.0) / 36.0) * 36.0
            while s <= a1 - 6.0:
                side = -side
                p = P0 + T * s + N * (side * (r["w"] / 2 + SIDEWALK_WIDTH * 0.55))
                x, y = to_px(p.x, p.y)
                far = all(np.hypot(x - j[0], y - j[1]) * SC > 14 for j in jpts)
                spaced = all((p - q).length > 20 for q in placed)
                if inside(lamp_ok, x, y) and far and spaced:
                    u = -N * side                                       # arm reaches over the road
                    yw = math.atan2(u.y, u.x)
                    p = Vector((p.x, p.y, Z_WALK))
                    B.cyl(p + Vector((0, 0, 0.3)), 0.45, 0.6, "LampPole", seg=8)
                    B.cyl(p + Vector((0, 0, 6.0)), 0.22, 11.4, "LampPole", seg=8, r2=0.16)
                    B.box(p + u * 1.6 + Vector((0, 0, 11.5)), (3.4, 0.25, 0.25), yw, "LampPole")
                    B.box(p + u * 3.2 + Vector((0, 0, 11.35)), (1.6, 0.8, 0.4), yw, "LampPole")
                    B.box(p + u * 3.2 + Vector((0, 0, 11.1)), (1.3, 0.6, 0.12), yw, "LampLight")
                    placed.append(p)
                    n_lamp += 1
                s += 36.0
    B.finish("03")
    # ---- traffic lights on two opposite corners of every junction, on the sidewalk, arm over the road
    B = Builder("Traffic_Lights", ["LampPole", "SignalBox", "SignalRed", "SignalAmber", "SignalGreen"])
    walk = SIDEWALK & ~dilate(ROAD, 1)
    n_sig = 0
    for n in junction:
        c = RG_NODES[n]
        dirs = []
        for r, e in arms[n]:
            P = r["pts"] if e == "a" else r["pts"][::-1]
            v = P[min(len(P) - 1, 1)] - P[0]
            dirs.append(math.atan2(v[1], v[0]))
        dirs.sort()
        gaps = [(dirs[(k + 1) % len(dirs)] - dirs[k]) % math.tau for k in range(len(dirs))]
        corners = [dirs[k] + gaps[k] / 2 for k in range(len(dirs)) if gaps[k] > 0.6]
        for a in corners[::2][:2]:
            spot = None
            for kk in np.arange(4, 30, 0.5):
                x, y = c[0] + math.cos(a) * kk, c[1] + math.sin(a) * kk
                if inside(walk, x, y):
                    spot = (x, y)
                    break
            if not spot:
                continue
            p = wpos(spot[0], spot[1], Z_WALK)
            u = (wpos(c[0], c[1], Z_WALK) - p).normalized()
            yw = math.atan2(u.y, u.x)
            B.cyl(p + Vector((0, 0, 4.5)), 0.25, 9.0, "LampPole", seg=8)
            B.box(p + u * 2.6 + Vector((0, 0, 8.6)), (5.2, 0.25, 0.25), yw, "LampPole")
            q = p + u * 4.8 + Vector((0, 0, 7.4))
            B.box(q, (0.8, 0.8, 2.4), yw, "SignalBox")
            n_ = Vector((-u.y, u.x, 0))
            for lz, lm in ((0.7, "SignalRed"), (0.0, "SignalAmber"), (-0.7, "SignalGreen")):
                for sgn in (1, -1):
                    B.box(q + n_ * (sgn * 0.42) + Vector((0, 0, lz)), (0.45, 0.06, 0.45), yw, lm)
            n_sig += 1
    B.finish("03")
    print("ROADS graph: junctions", len(junction), "dashes", n_dash, "crosswalks", n_zebra, "lamps", n_lamp, "signals", n_sig)


# ------------------------------------------------------------------------- phase 4: port + piers
def container(B, base, yaw, col):
    """Stylised low-poly ISO container standing on `base`: inset body, corrugated side ribs, frame rails,
    corner posts with castings, twin end doors with locking bars (~450 tris)."""
    L, W, Hc = 15.6, 6.2, 6.4
    R = Matrix.Rotation(yaw, 3, "Z")

    def at(x, y, z):
        return base + R @ Vector((x, y, z))
    B.box(at(0, 0, Hc / 2), (L - 0.5, W - 0.3, Hc - 0.5), yaw, col)
    for k in range(9):                                          # corrugation ribs on both long walls
        x = -L / 2 + 1.4 + k * (L - 2.8) / 8
        for s in (1, -1):
            B.box(at(x, s * (W / 2 - 0.12), Hc / 2), (0.55, 0.24, Hc - 0.95), yaw, col)
    for z in (0.22, Hc - 0.22):                                 # top + bottom frame rails
        for s in (1, -1):
            B.box(at(0, s * (W / 2 - 0.12), z), (L, 0.3, 0.44), yaw, "ContFrame")
            B.box(at(s * (L / 2 - 0.15), 0, z), (0.3, W, 0.44), yaw, "ContFrame")
    for sx in (1, -1):                                          # corner posts + castings
        for sy in (1, -1):
            B.box(at(sx * (L / 2 - 0.2), sy * (W / 2 - 0.2), Hc / 2), (0.4, 0.4, Hc), yaw, "ContFrame")
            for z in (0.25, Hc - 0.25):
                B.box(at(sx * (L / 2 - 0.22), sy * (W / 2 - 0.22), z), (0.56, 0.56, 0.5), yaw, "ContFrame")
    for sy in (1, -1):                                          # twin doors with locking bars
        B.box(at(L / 2 - 0.05, sy * W / 4, Hc / 2), (0.2, W / 2 - 0.4, Hc - 1.0), yaw, col)
        for k in (-0.55, 0.55):
            B.box(at(L / 2 + 0.1, sy * W / 4 + k, Hc / 2), (0.12, 0.14, Hc - 1.2), yaw, "ContFrame")


def prism(B, frame, top, bot, zt, zb, m):
    """Closed solid between outline `top` at zt and outline `bot` at zb (same vertex count, local XY)."""
    o, t, n = frame
    up = [B.bm.verts.new(o + t * x + n * y + Vector((0, 0, zt))) for x, y in top]
    dn = [B.bm.verts.new(o + t * x + n * y + Vector((0, 0, zb))) for x, y in bot]
    faces = [B.bm.faces.new(up), B.bm.faces.new(dn[::-1])]
    k = len(up)
    for i in range(k):
        faces.append(B.bm.faces.new((up[i], dn[i], dn[(i + 1) % k], up[(i + 1) % k])))
    idx = B.mats.index(m)
    for f in faces:
        f.material_index = idx


def boat(B, p, t_, s_, rng):
    """Small motor yacht: pointed hull narrowing to the keel, coloured sheer stripe, deck, cabin, windscreen."""
    n_ = Vector((-t_.y, t_.x, 0))
    L, W = 13.0 * s_, 4.6 * s_
    hull = [(-L / 2, -W / 2), (L * 0.15, -W / 2), (L * 0.38, -W * 0.3), (L / 2, 0), (L * 0.38, W * 0.3),
            (L * 0.15, W / 2), (-L / 2, W / 2)]
    keel = [(x * 0.88, y * 0.5) for x, y in hull]
    fr = (p, t_, n_)
    prism(B, fr, hull, keel, 1.4, -0.6, "BoatHull")
    stripe = [(x * 1.01 + (0.04 if x < 0 else 0), y * 1.04) for x, y in hull]
    prism(B, fr, stripe, stripe, 1.0, 0.7, rng.choice(["BoatStripe", "BoatStripeRed"]))
    deck = [(x * 0.92, y * 0.86) for x, y in hull]
    prism(B, fr, deck, deck, 1.55, 1.35, "BoatDeck")
    cab = [(-L * 0.28, -W * 0.32), (L * 0.1, -W * 0.32), (L * 0.18, 0), (L * 0.1, W * 0.32), (-L * 0.28, W * 0.32)]
    cab_top = [(x * 0.9 - 0.2, y * 0.9) for x, y in cab]
    prism(B, fr, cab_top, cab, 3.1, 1.5, "BoatHull")
    glass = [(L * 0.1 + 0.05, -W * 0.3), (L * 0.18 + 0.05, 0), (L * 0.1 + 0.05, W * 0.3)]
    glass_b = [(x - 0.15, y) for x, y in glass]
    prism(B, fr, [(x - 0.9, y * 0.9) for x, y in glass], glass_b, 2.9, 1.7, "BoatGlass")


CONTAINER_MATS = ["Cont_Red", "Cont_Blue", "Cont_Teal", "Cont_Orange", "Cont_Pink", "Cont_Green", "Cont_Sand"]


def detail_port(H):
    rng = random.Random(21)
    wet = water
    # quay edge + yellow safety line + bollards
    quay = PORT & dilate(wet, 1)
    slab("Port_Quay_Edge", quay, Z_PORT + 0.35, Z_LAND - 0.6, "Coping", "05", tol=0.35, min_area=6)
    safety = PORT & dilate(wet, 6) & ~dilate(wet, 4)
    slab("Port_Safety_Line", safety, Z_PORT + 0.03, Z_PORT - 0.05, "SafetyYellow", "05", tol=0.35, min_area=6)
    B = Builder("Port_Bollards", ["Bollard", "SafetyYellow"])
    edge = PORT & dilate(wet, 3) & ~dilate(wet, 2)
    qpts = greedy(edge, 9)
    for x, y in qpts:
        p = wpos(x, y, Z_PORT)
        B.cyl(p + Vector((0, 0, 0.55)), 0.45, 1.1, "Bollard", seg=8)
        B.cyl(p + Vector((0, 0, 1.15)), 0.62, 0.2, "Bollard", seg=8)
    B.finish("05")
    free = erode(PORT & ~dilate(ROAD, 6) & ~dilate(wet, 10), 2)
    if FIX_PORT_AND_PROPS:
        # yard of 4-container bays in double rows, 12-stud cross lanes and 14-stud aisles for trucks
        B = Builder("Port_Containers", CONTAINER_MATS + ["ContFrame", "SafetyYellow"])
        rr, cc = np.nonzero(free)
        cl, cw = 16.4 / SC, 6.8 / SC
        y, row, n_c = rr.min(), 0, 0
        while y + cw <= rr.max():
            x, col = cc.min(), 0
            while x + cl <= cc.max():
                if all(inside(free, *q) for q in ((x, y), (x + cl, y), (x, y + cw), (x + cl, y + cw))):
                    ctr = wpos(x + cl / 2, y + cw / 2, Z_PORT)
                    if rng.random() < 0.15:                  # painted, empty loading bay
                        for ox, oy, sx_, sy_ in ((0, 3.1, 15.6, 0.3), (0, -3.1, 15.6, 0.3), (7.8, 0, 0.3, 6.2), (-7.8, 0, 0.3, 6.2)):
                            B.box(ctr + Vector((ox, oy, 0.03)), (sx_, sy_, 0.06), 0, "SafetyYellow")
                    else:
                        for k in range(rng.choice([1, 2, 2, 3])):
                            container(B, ctr + Vector((0, 0, k * 6.45)), 0, rng.choice(CONTAINER_MATS))
                            n_c += 1
                col += 1
                x += cl + (12.0 / SC if col % 4 == 0 else 0)
            row += 1
            y += cw + (14.0 / SC if row % 2 == 0 else 0)
        print("PORT containers:", n_c)
        B.finish("05")
    else:
        free = erode(PORT & ~dilate(ROAD, 6) & ~dilate(wet, 10), 2)
        B = Builder("Port_Containers", CONTAINER_MATS + ["SafetyYellow"])
        rr, cc = np.nonzero(PORT)
        cl, cw, gap_r = 16.0 / SC, 7.0 / SC, 11.0 / SC
        y = rr.min() + 4
        row = 0
        while y < rr.max():
            x = cc.min() + 4
            while x < cc.max():
                corners = [(x, y), (x + cl, y), (x, y + cw), (x + cl, y + cw), (x + cl / 2, y + cw / 2)]
                if all(inside(free, *q) for q in corners):
                    ctr = wpos(x + cl / 2, y + cw / 2, Z_PORT)
                    if rng.random() < 0.18:                     # painted loading bay
                        for (ox, oy, sx_, sy_) in ((0, cw * SC / 2, cl * SC, 0.3), (0, -cw * SC / 2, cl * SC, 0.3),
                                                   (cl * SC / 2, 0, 0.3, cw * SC), (-cl * SC / 2, 0, 0.3, cw * SC)):
                            B.box(ctr + Vector((ox, oy, 0.03)), (sx_, sy_, 0.06), 0, "SafetyYellow")
                    else:
                        for k in range(rng.choice([1, 2, 2, 3])):
                            B.box(ctr + Vector((0, 0, 3.25 + k * 6.6)), (15.4, 6.2, 6.4), 0, rng.choice(CONTAINER_MATS))
                x += cl + 0.6 / SC
            row += 1
            y += cw + (gap_r if row % 3 == 0 else 0.5 / SC)
        B.finish("05")
    # two gantry cranes on the longest straight stretch of quay
    gx, gy = direction_field(wet, 4)
    if qpts:
        angs = np.array([math.atan2(gy[int(y), int(x)], gx[int(y), int(x)]) for x, y in qpts])
        bins = np.round(angs / (math.pi / 6)).astype(int)
        best = np.bincount(bins - bins.min()).argmax() + bins.min()
        cand = [q for q, b_ in zip(qpts, bins) if b_ == best]
        no_crane = dilate(CBR_MASK | ROAD, 30)                 # the 46-stud boom must never reach a road or bridge
        cand = [q for q in cand if not inside(no_crane, *q)] or cand
        picks = [cand[0]]
        for q in cand[1:]:
            if all(math.hypot(q[0] - p_[0], q[1] - p_[1]) > 30 for p_ in picks):
                picks.append(q)
            if len(picks) == 2:
                break
        B = Builder("Port_Cranes", ["CraneYellow", "CraneDark"])
        for x, y in picks:
            out_ = wvec(gx[int(y), int(x)], gy[int(y), int(x)])
            tan = Vector((-out_.y, out_.x, 0))
            yw = math.atan2(out_.y, out_.x)
            base = wpos(x, y, Z_PORT)
            for a_ in (-9.0, 1.0):
                for b_ in (-5.0, 5.0):
                    q = base + out_ * a_ + tan * b_
                    B.box(q + Vector((0, 0, 15)), (1.0, 1.0, 30), yw, "CraneYellow")
                q = base + out_ * a_
                B.box(q + Vector((0, 0, 5)), (1.0, 11.0, 0.9), yw, "CraneYellow")
                B.box(q + Vector((0, 0, 29.5)), (1.2, 11.0, 1.2), yw, "CraneYellow")
            for b_ in (-5.0, 5.0):
                q = base + tan * b_
                B.box(q + out_ * 4.0 + Vector((0, 0, 31)), (46.0, 1.0, 1.6), yw, "CraneYellow")   # boom over the water
            B.box(base + out_ * -16.0 + Vector((0, 0, 30.5)), (5.0, 9.0, 3.5), yw, "CraneDark")   # counterweight
            B.box(base + out_ * 2.5 + Vector((0, 0, 28.2)), (3.0, 3.2, 2.6), yw, "CraneDark")     # cab
            B.box(base + out_ * 18.0 + Vector((0, 0, 30.0)), (2.2, 2.2, 1.0), yw, "CraneDark")    # trolley
            B.box(base + out_ * 18.0 + Vector((0, 0, 22.0)), (0.15, 0.15, 15.0), yw, "CraneDark")  # hoist cable
            B.box(base + out_ * 18.0 + Vector((0, 0, 14.0)), (3.2, 7.0, 0.6), yw, "CraneDark")    # spreader
        B.finish("05")
    # wooden piers: plank seams, pilings, cleats
    B = Builder("Dock_Details", ["WoodDark", "Wood", "Bollard"])
    for rr, cc in components(DOCK & ~PIER, 30):
        m, ax, perp, pts = axis_of(rr, cc)
        pu = (pts - m) @ ax
        vs = np.arange(-40, 40, 0.5)
        for uu in np.arange(pu.min() + 0.6, pu.max(), 1.25 / SC):
            P = m + ax * uu + np.outer(vs, perp)
            ii, jj = np.round(P[:, 1]).astype(int), np.round(P[:, 0]).astype(int)
            ok = (ii >= 0) & (ii < IH) & (jj >= 0) & (jj < IW)
            ins = np.zeros(len(vs), bool)
            ins[ok] = DOCK[ii[ok], jj[ok]]
            k = 0
            while k < len(vs):
                if ins[k]:
                    k2 = k
                    while k2 + 1 < len(vs) and ins[k2 + 1]:
                        k2 += 1
                    if k2 - k >= 2:
                        a_, b_ = P[k] + perp * 0.3, P[k2] - perp * 0.3
                        c = (a_ + b_) / 2
                        B.box(wpos(c[0], c[1], Z_DOCK + 0.01), (np.hypot(*(b_ - a_)) * SC, 0.14, 0.05),
                              math.atan2(-perp[1], perp[0]), "WoodDark")
                    k = k2 + 1
                else:
                    k += 1
    dedge = DOCK & ~PIER & ~erode(DOCK, 1) & water
    for x, y in greedy(dedge, 5):
        p = wpos(x, y, 0)
        B.cyl((p.x, p.y, (Z_DOCK + 0.7 - 7.0) / 2), 0.42, Z_DOCK + 0.7 + 7.0, "Wood", seg=8)
    for x, y in greedy(dedge, 13, random.Random(3)):
        B.box(wpos(x, y, Z_DOCK + 0.15), (0.9, 0.3, 0.25), 0, "Bollard")
    B.finish("05")
    # moored boats along the piers and marina slips
    gx, gy = direction_field(DOCK, 5)
    berth = water & dilate(DOCK, 7) & ~dilate(DOCK, 4) & ~dilate(EXIT | CBR_MASK, 12)
    if FIX_PORT_AND_PROPS:
        B = Builder("Boats", ["BoatHull", "BoatStripe", "BoatStripeRed", "BoatDeck", "BoatGlass"])
        clear = water & ~dilate(DOCK | ground | EXIT | CBR_MASK, 1)
        nb = 0
        for x, y in greedy(berth, 22, rng, limit=40):
            n_ = wvec(gx[int(y), int(x)], gy[int(y), int(x)])
            t_ = Vector((-n_.y, n_.x, 0))
            if rng.random() < 0.5:
                t_ = -t_
            s_ = rng.uniform(0.8, 1.15)
            p = wpos(x, y, 0)
            hl, hw = 6.6 * s_, 2.5 * s_
            if MARINA_PX[0] - 10 <= x <= MARINA_PX[2] + 10 and MARINA_PX[1] - 10 <= y <= MARINA_PX[3] + 10:
                continue                                  # create_marina_zone() moors its own boats there
            if all(inside(clear, *to_px(q.x, q.y)) for q in (p + t_ * hl + n_ * hw, p + t_ * hl - n_ * hw,
                                                            p - t_ * hl + n_ * hw, p - t_ * hl - n_ * hw, p)):
                boat(B, p, t_, s_, rng)
                nb += 1
        print("BOATS:", nb)
        B.finish("05")
        return
    B = Builder("Boats", ["BoatHull", "BoatStripe", "BoatGlass"])
    for x, y in greedy(berth, 24, rng, limit=18):
        n_ = wvec(gx[int(y), int(x)], gy[int(y), int(x)])
        t_ = Vector((-n_.y, n_.x, 0))
        yw = math.atan2(t_.y, t_.x)
        p = wpos(x, y, 0)
        s_ = rng.uniform(0.8, 1.2)
        B.box(p + Vector((0, 0, 0.55)), (13 * s_, 4.6 * s_, 1.7), yw, "BoatHull")
        B.box(p + t_ * (7.6 * s_) + Vector((0, 0, 0.65)), (2.6 * s_, 3.2 * s_, 1.5), yw, "BoatHull")
        B.box(p + t_ * (9.4 * s_) + Vector((0, 0, 0.75)), (1.4 * s_, 1.6 * s_, 1.3), yw, "BoatHull")
        B.box(p + Vector((0, 0, 0.95)), (13.1 * s_, 4.7 * s_, 0.35), yw, "BoatStripe")
        B.box(p - t_ * (1.0 * s_) + Vector((0, 0, 2.4)), (5.5 * s_, 3.4 * s_, 1.6), yw, "BoatHull")
        B.box(p + t_ * (1.9 * s_) + Vector((0, 0, 2.5)), (0.6, 3.0 * s_, 1.1), yw, "BoatGlass")
    B.finish("05")


# ----------------------------------------------------------------------- 03_Road_Network_Clean
def merge_objects(objs, name, coll):
    """Join meshes into one (material slots remapped by name), then re-split under Roblox's limit."""
    bm, mats = bmesh.new(), []
    for o in objs:
        tmp = bmesh.new()
        tmp.from_mesh(o.data)
        remap = []
        for m_ in o.data.materials:
            if m_ not in mats:
                mats.append(m_)
            remap.append(mats.index(m_))
        for f in tmp.faces:
            f.material_index = remap[f.material_index] if remap else 0
        me = bpy.data.meshes.new("tmp")
        tmp.to_mesh(me)
        tmp.free()
        bm.from_mesh(me)
        bpy.data.meshes.remove(me)
        bpy.data.objects.remove(o)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for m_ in mats:
        me.materials.append(m_)
    o = bpy.data.objects.new(name, me)
    coll.objects.link(o)
    finalize(o)
    return split_for_roblox(o)


def organize_road_network():
    """One collection holds the whole drivable network, one object family per surface: no duplicate strips."""
    root = bpy.data.collections.new("03_Road_Network_Clean")
    SCENE.collection.children.link(root)
    sub = {}
    for nm in ("Roads_Asphalt", "Roads_Sidewalks", "Roads_Markings", "Bridge_Decks_And_Rails", "Road_Props"):
        sub[nm] = bpy.data.collections.new(nm)
        root.children.link(sub[nm])
    rules = (("Roads_Asphalt", "Roads_Asphalt"), ("Roads_Sidewalks", "Roads_Sidewalks"),
             ("Road_Lane_Dashes", "Roads_Markings"), ("Road_Edge_Lines", "Roads_Markings"),
             ("Crosswalks", "Roads_Markings"), ("Parking_Stall_Lines", "Roads_Markings"),
             ("Road_Markings", "Roads_Markings"), ("Exit_Bridge", "Bridge_Decks_And_Rails"),
             ("Canal_Bridge", "Bridge_Decks_And_Rails"), ("Street_Lamps", "Road_Props"),
             ("Traffic_Lights", "Road_Props"), ("Curbs", "Roads_Sidewalks"))
    marks = []
    for o in list(bpy.data.objects):
        for pre, dst in rules:
            if o.name.startswith(pre):
                for c in list(o.users_collection):
                    c.objects.unlink(o)
                if dst == "Roads_Markings":
                    marks.append(o)
                sub[dst].objects.link(o)
                break
    if marks:
        merge_objects(marks, "Roads_Markings", sub["Roads_Markings"])
    port = [o for o in bpy.data.objects if o.name.startswith("Port_Platform")]
    for o in port:                                     # the apron belongs with the port
        for c in list(o.users_collection):
            c.objects.unlink(o)
        COLL["05"].objects.link(o)
    for key in ("03", "04"):                           # old collections are now empty
        c = COLL[key]
        if not c.objects and not c.children:
            bpy.data.collections.remove(c)
    for nm, c in sub.items():
        print("ROADNET %-24s objects=%3d tris=%6d" % (nm, len(c.objects),
              sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in c.objects)))


# ------------------------------------------------------------------------------------ mesh check
def check_meshes():
    """Report what breaks Roblox imports: too many triangles per MeshPart, zero-area faces, loose
    vertices, unapplied transforms.  Normals are recalculated outward for every mesh in finalize()."""
    issues = 0
    for o in bpy.data.objects:
        if o.type != "MESH":
            continue
        me = o.data
        tris = sum(len(p.vertices) - 2 for p in me.polygons)
        bm = bmesh.new()
        bm.from_mesh(me)
        zero = sum(1 for f in bm.faces if f.calc_area() < 1e-7)
        loose = sum(1 for v in bm.verts if not v.link_faces)
        bm.free()
        applied = o.matrix_world == Matrix.Identity(4)
        if tris > 20000 or zero or loose or not applied:
            issues += 1
            print("CHECK %-28s tris=%6d zero_area=%d loose=%d transform_applied=%s" % (o.name, tris, zero, loose, applied))
    print("CHECK done:", issues, "objects with issues")


def create_guardrails():
    """Steel guardrails along the outer edge of the road (or of its sidewalk) where water is right next to it,
    and on the outside of tight curves of the bigger roads.  Bridges keep their own railings; junctions,
    lots, the port apron and the docks stay open."""
    if not (GUARDRAILS and ROAD_GRAPH):
        return []
    deg, arms_w = {}, {}
    for r in RG_ROADS:
        for e in ("a", "b"):
            if r[e] is not None:
                deg[r[e]] = deg.get(r[e], 0) + 1
                arms_w[r[e]] = max(arms_w.get(r[e], 0.0), r["w"])
    junctions = [(RG_NODES[n], (arms_w[n] / 2 + SIDEWALK_WIDTH + 3.0) / SC) for n, d in deg.items() if d >= 2]
    blocked = dilate(BR_BAND | EXIT_DECK | UNDER_BR | CBR_MASK | EXIT, 4) | PORT | DOCK | PARKING | PLAZA
    reach = GUARDRAIL_WATER_STUDS * _U / SC                      # pixels of look-out beyond the rail
    r_min = GUARDRAIL_CURVE_RADIUS_STUDS * _U / SC               # pixels

    def at(mask, p):
        j, i = int(round(p[0])), int(round(p[1]))
        return 0 <= i < IH and 0 <= j < IW and bool(mask[i, j])

    B = Builder("Road_Guardrails", ["Guardrail", "Pillar"])
    stats = {"water": 0, "curve": 0, "runs": 0}
    for r in RG_ROADS:
        if r.get("exit"):
            continue
        P = r["pts"]
        seg = np.diff(P, axis=0)
        sl = np.hypot(seg[:, 0], seg[:, 1])
        cum = np.concatenate([[0.0], np.cumsum(sl)])
        if cum[-1] < 4:
            continue
        S = np.arange(0.0, cum[-1], 0.8)                          # resample every 0.8 px (1 world unit)
        Q = np.stack([np.interp(S, cum, P[:, 0]), np.interp(S, cum, P[:, 1])], 1)
        Tg = np.gradient(Q, axis=0)
        Tg /= np.maximum(np.hypot(Tg[:, 0], Tg[:, 1]), 1e-6)[:, None]
        Nn = np.stack([-Tg[:, 1], Tg[:, 0]], 1)
        ang = np.unwrap(np.arctan2(Tg[:, 1], Tg[:, 0]))
        kap = np.gradient(ang) / 0.8                              # signed curvature, 1/px
        kap = np.convolve(kap, np.ones(5) / 5, mode="same")
        hw = r["w"] / 2 / SC
        for sgn in (1, -1):
            flag, offs, zs = [], [], []
            for k in range(len(Q)):
                q, n = Q[k], Nn[k] * sgn
                has_sw = at(SIDEWALK, q + n * (hw + 0.5 * SW_PX))
                off = hw + SW_PX - 0.3 / SC if has_sw else hw + 0.4 / SC
                edge = q + n * off
                ok = not any(np.hypot(*(q - c)) < rad for c, rad in junctions) and not at(blocked, edge) \
                    and not at(blocked, q + n * (off + 1.0))
                wet = ok and any(at(water, edge + n * t) for t in np.arange(0.5, reach + 0.01, 0.5))
                # curve outside: the road turns away from this side (curvature sign opposite to the side)
                bend = ok and r["w"] >= ROAD_WIDTH and abs(kap[k]) > 1.0 / r_min and np.sign(kap[k]) == -sgn
                flag.append(wet or bend)
                stats["water"] += wet
                stats["curve"] += bend and not wet
                offs.append(off)
                zs.append(Z_WALK if has_sw else Z_ROAD)
            # close gaps of up to 2 samples, drop runs shorter than 6 units
            f = np.array(flag)
            for k in range(1, len(f) - 2):
                if not f[k] and f[k - 1] and (f[k + 1] or f[k + 2]):
                    f[k] = True
            k = 0
            while k < len(f):
                if not f[k]:
                    k += 1
                    continue
                k2 = k
                while k2 + 1 < len(f) and f[k2 + 1]:
                    k2 += 1
                if k2 - k >= 6:
                    stats["runs"] += 1
                    pts = []
                    for j in range(k, k2 + 1):
                        x, y = to_world(*(Q[j] + Nn[j] * sgn * offs[j]))
                        pts.append((Vector((x, y, 0)), zs[j]))
                    for (a, za), (b, zb) in zip(pts, pts[1:]):
                        D = b - a
                        if D.length < 1e-4:
                            continue
                        T = D.normalized()
                        N = Vector((-T.y, T.x, 0))
                        z0 = max(za, zb)
                        B.sweep(a - T * 0.06, D + T * 0.12, N, 1, 0.06, -0.06,
                                lambda f_, z0=z0: z0 + 0.85, lambda f_, z0=z0: z0 + 0.55, "Guardrail")
                    s_acc = 0.0
                    for j, (a, za) in enumerate(pts):
                        if j and j < len(pts) - 1 and s_acc < 2.0:
                            s_acc += (pts[j][0] - pts[j - 1][0]).length
                            continue
                        s_acc = 0.0
                        bot = Z_LAND - 0.3
                        B.box((a.x, a.y, (za + 0.8 + bot) / 2), (0.16, 0.16, za + 0.8 - bot), 0.0, "Pillar")
                k = k2 + 1
    print("GUARDRAILS samples water %(water)d curve %(curve)d runs %(runs)d" % stats)
    return B.finish("03")


def _text_mesh(body, size, extrude, offset=0.0):
    """Blender text -> mesh (centred on the origin, reading along +X, facing +Z)."""
    cu = bpy.data.curves.new("txt_" + body, "FONT")
    cu.body, cu.size, cu.extrude, cu.offset = body, size, extrude, offset
    cu.align_x, cu.align_y = "CENTER", "CENTER"
    ob = bpy.data.objects.new("txt_" + body, cu)
    bpy.context.scene.collection.objects.link(ob)
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    bpy.data.objects.remove(ob)
    bpy.data.curves.remove(cu)
    return me


def create_club_zone():
    """The Bombardilo Club block (east of downtown, on the marina channel): a detailed two-storey nightclub with
    neon art, rooftop sign and lights, VIP entrance with red carpet and ropes, a waterside lounge terrace with DJ
    booth, sofas and parasols, and a timber boardwalk with railing, string lights and a small pier."""
    global CLUB_ZONE, CLUB_PALMS, CLUB_DECKS
    clubs = [r_ for r_, h_, m_, k_ in CITY_BLDS if k_ == "club"]
    if not clubs:
        return []
    x0p, y0p, x1p, y1p = clubs[0]
    a0, a1 = to_world(x0p, y0p), to_world(x1p + 1, y1p + 1)
    X0, X1 = min(a0[0], a1[0]), max(a0[0], a1[0])
    Y0, Y1 = min(a0[1], a1[1]), max(a0[1], a1[1])
    # outer edge of the sidewalk north of the lot, and the bank of the channel east of it
    xm, ym = (x0p + x1p) / 2, (y0p + y1p) / 2
    k = 0
    while k < 40 and not (EX[int(y0p - k), int(xm)] <= SW_PX):
        k += 1
    YS = to_world(xm, y0p - k + 1)[1]
    k = 0
    while k < 60 and not water[int(ym), int(x1p + k)]:
        k += 1
    XW = to_world(x1p + k - 0.5, ym)[0]
    print("CLUB lot x %.1f..%.1f y %.1f..%.1f sidewalk %.1f water %.1f" % (X0, X1, Y0, Y1, YS, XW))

    M = ["Club_Wall", "Club_Panel", "Club_PillarHi", "SpeakerFace", "Bomb", "BombHi", "Neon_Orange", "SofaTop",
         "ChairRed", "Club_Trim", "Club_Pillar", "Club_Glass", "Neon_Pink", "Neon_Cyan", "Neon_Yellow",
         "Neon_Purple", "Speaker", "SpeakerCone", "Carpet", "Bld_Gold", "RopeRed", "Hedge", "Planter", "Flowers",
         "Lot_Plaza", "Wood", "WoodDark", "Umbrella", "UmbrellaBlue", "Sofa", "LampPole", "LampLight", "AC_Unit",
         "Bollard", "Coping"]
    B = Builder("Club_Bombardilo", M)
    rng = random.Random(77)
    zg = Z_WALK + 0.02                        # plaza / terrace / club floor
    H = 19.0                                  # wall height (two storeys, like the reference)
    top = zg + H
    cx1 = XW - 15.0                           # narrow terrace between the club and the boardwalk
    cx0 = cx1 - 48.0
    cy1 = Y1 - 2.0
    cy0 = cy1 - 32.0
    W = cx1 - cx0

    def boxm(mtx, m):
        B._tag(bmesh.ops.create_cube(B.bm, size=1.0, matrix=mtx)["verts"], m)

    def seg3(p, q, t, m, d=None):
        """Square bar of thickness t from p to q (any direction)."""
        p, q = Vector(p), Vector(q)
        v = q - p
        L = v.length
        if L < 1e-5:
            return
        rot = v.normalized().to_track_quat("X", "Z").to_matrix().to_4x4()
        boxm(Matrix.Translation((p + q) / 2) @ rot @ Matrix.Diagonal((L + t * 0.6, t, d or t, 1.0)), m)

    def cylax(c, r, h, axis, m, seg=12, r2=None):
        """Cylinder (or cone) whose axis is 'X', 'Y' or 'Z'."""
        rot = {"X": Matrix.Rotation(math.pi / 2, 4, "Y"), "Y": Matrix.Rotation(math.pi / 2, 4, "X"),
               "Z": Matrix.Identity(4)}[axis]
        res = bmesh.ops.create_cone(B.bm, cap_ends=True, cap_tris=False, segments=seg, radius1=r,
                                    radius2=r if r2 is None else r2, depth=h, matrix=Matrix.Translation(Vector(c)) @ rot)
        B._tag(res["verts"], m)

    # wall frames: u runs along the wall (left -> right as seen from outside), n = outward normal
    # (seen from outside, standing in front of the wall: u grows to the right)
    FACES = {"N": (Vector((cx1, cy1, 0)), Vector((-1, 0, 0)), Vector((0, 1, 0))),
             "E": (Vector((cx1, cy0, 0)), Vector((0, 1, 0)), Vector((1, 0, 0))),
             "S": (Vector((cx0, cy0, 0)), Vector((1, 0, 0)), Vector((0, -1, 0))),
             "W": (Vector((cx0, cy1, 0)), Vector((0, -1, 0)), Vector((-1, 0, 0)))}

    def wp(face, u, z, off=0.0):
        o, ud, nd = FACES[face]
        return o + ud * u + nd * off + Vector((0, 0, z))

    def panel(face, u0, u1, z0, z1, off, depth, m):
        """Box on a wall: from u0..u1 along it, z0..z1 high, standing `off` out, `depth` thick."""
        o, ud, nd = FACES[face]
        c = wp(face, (u0 + u1) / 2, (z0 + z1) / 2, off + depth / 2)
        rot = Matrix((ud, nd, Vector((0, 0, 1)))).transposed().to_4x4()
        boxm(Matrix.Translation(c) @ rot @ Matrix.Diagonal((abs(u1 - u0), depth, abs(z1 - z0), 1.0)), m)

    def neon(face, pts, m, t=0.22, off=0.08):
        """Neon tube along a polyline of (u, z) points on a wall."""
        for (u0, z0_), (u1, z1_) in zip(pts, pts[1:]):
            seg3(wp(face, u0, z0_, off + t / 2), wp(face, u1, z1_, off + t / 2), t, m)

    def ring(face, u, z, r, m, t=0.22, off=0.08, a0=0.0, a1=math.tau, n=20):
        pts = [(u + r * math.cos(a0 + (a1 - a0) * i / n), z + r * math.sin(a0 + (a1 - a0) * i / n)) for i in range(n + 1)]
        neon(face, pts, m, t, off)

    def note(face, u, z, s, m, off=0.08):
        """A music note in neon: head ring, stem, flag."""
        ring(face, u, z, 0.45 * s, m, 0.2, off, n=10)
        neon(face, [(u + 0.45 * s, z), (u + 0.45 * s, z + 2.0 * s), (u + 1.2 * s, z + 1.5 * s)], m, 0.2, off)

    def bolt(face, u, z, s, m, off=0.08):
        neon(face, [(u - 0.3 * s, z + 1.2 * s), (u + 0.35 * s, z + 0.1 * s), (u - 0.2 * s, z), (u + 0.4 * s, z - 1.2 * s)],
             m, 0.24, off)

    def disc(face, u, z, off, r_in, r_out, h, m, seg=16):
        """Cylinder / cone standing out of a wall: r_in on the wall side, r_out on the outer side."""
        o, ud, nd = FACES[face]
        rot = nd.to_track_quat("Z", "Y").to_matrix().to_4x4()
        res = bmesh.ops.create_cone(B.bm, cap_ends=True, cap_tris=False, segments=seg, radius1=r_in, radius2=r_out,
                                    depth=h, matrix=Matrix.Translation(wp(face, u, z, off + h / 2)) @ rot)
        B._tag(res["verts"], m)

    def speaker(face, u, z, w, h, off=0.0):
        """Speaker as in the reference close-up: black cabinet with a bevelled face, a tweeter on top, a big woofer
        (light surround, dark cone with a ring, dust cap) below and a small badge in the corner."""
        d = 0.9
        panel(face, u - w / 2, u + w / 2, z - h / 2, z + h / 2, off, d, "Speaker")
        panel(face, u - w / 2 + 0.1, u + w / 2 - 0.1, z - h / 2 + 0.1, z + h / 2 - 0.1, off + d, 0.05, "SpeakerFace")
        f = off + d + 0.05
        zt, rt = z + h * 0.29, w * 0.17
        disc(face, u, zt, f, rt, rt, 0.05, "SpeakerCone", 14)
        disc(face, u, zt, f + 0.05, rt * 0.78, rt * 0.78, 0.03, "Speaker", 12)
        disc(face, u, zt, f + 0.08, rt * 0.45, rt * 0.2, 0.12, "SpeakerCone", 10)
        zw, rw = z - h * 0.13, w * 0.37
        disc(face, u, zw, f, rw, rw, 0.06, "SpeakerCone", 22)                      # surround
        disc(face, u, zw, f + 0.06, rw * 0.86, rw * 0.86, 0.03, "Speaker", 22)        # cone
        disc(face, u, zw, f + 0.09, rw * 0.56, rw * 0.56, 0.015, "SpeakerCone", 18)   # ring on the cone
        disc(face, u, zw, f + 0.105, rw * 0.5, rw * 0.5, 0.015, "Speaker", 18)
        disc(face, u, zw, f + 0.12, rw * 0.26, rw * 0.18, 0.16, "SpeakerFace", 12)    # dust cap
        panel(face, u + w / 2 - 0.5, u + w / 2 - 0.22, z - h / 2 + 0.22, z - h / 2 + 0.36, f, 0.03, "AC_Unit")

    # ---------------------------------------------------------------- ground: plaza + terrace + boardwalk
    B.box(((X0 + XW) / 2, (cy1 + YS) / 2, (zg + Z_LAND - 0.3) / 2), (XW - X0, YS - cy1 + 0.2, zg - Z_LAND + 0.3),
          0, "Lot_Plaza")
    B.box(((cx1 + XW) / 2, (Y0 - 4 + cy1) / 2, (zg + Z_LAND - 0.3) / 2), (XW - cx1, cy1 - Y0 + 4, zg - Z_LAND + 0.3),
          0, "Lot_Plaza")
    for u in np.arange(X0 + 2, XW - 1, 6.0):                       # paving joints
        B.box((u, (cy1 + YS) / 2, zg + 0.005), (0.12, YS - cy1, 0.02), 0, "Coping")
    bw0, bw1 = XW - 1.0, XW + 9.0                                 # boardwalk over the channel
    by0, by1 = Y0 - 12.0, YS - 1.0
    B.box(((bw0 + bw1) / 2, (by0 + by1) / 2, zg - 0.15), (bw1 - bw0, by1 - by0, 0.3), 0, "Wood")
    for y in np.arange(by0 + 0.5, by1, 1.2):                       # plank seams
        B.box(((bw0 + bw1) / 2, y, zg + 0.005), (bw1 - bw0 - 0.2, 0.08, 0.02), 0, "WoodDark")
    for y in np.arange(by0 + 1.0, by1, 6.0):                       # pilings
        for x in (bw0 + 2.0, bw1 - 0.6):
            B.cyl((x, y, (zg - 0.3 - 1.5) / 2), 0.35, zg - 0.3 + 1.5, "WoodDark", 8)
    pier_y = Y0 + 6.0                                              # small pier with two bistro tables
    px0, px1 = bw1, bw1 + 16.0
    B.box(((px0 + px1) / 2, pier_y, zg - 0.15), (px1 - px0, 6.0, 0.3), 0, "Wood")
    for x in np.arange(px0 + 3, px1, 5.0):
        for y in (pier_y - 2.6, pier_y + 2.6):
            B.cyl((x, y, (zg - 0.3 - 1.5) / 2), 0.3, zg - 0.3 + 1.5, "WoodDark", 8)

    def railing(p, q, posts=2.0):
        p, q = Vector(p), Vector(q)
        L = (q - p).length
        n = max(1, int(L / posts))
        for i in range(n + 1):
            c = p + (q - p) * (i / n)
            B.box((c.x, c.y, zg + 0.55), (0.22, 0.22, 1.1), 0, "WoodDark")
        seg3((p.x, p.y, zg + 1.1), (q.x, q.y, zg + 1.1), 0.22, "WoodDark")
        seg3((p.x, p.y, zg + 0.6), (q.x, q.y, zg + 0.6), 0.12, "WoodDark")

    railing((bw1, by0, 0), (bw1, pier_y - 3.0, 0))
    railing((bw1, pier_y + 3.0, 0), (bw1, by1, 0))
    railing((bw0, by0, 0), (bw1, by0, 0))
    railing((px0, pier_y - 3.0, 0), (px1, pier_y - 3.0, 0))
    railing((px0, pier_y + 3.0, 0), (px1, pier_y + 3.0, 0))
    railing((px1, pier_y - 3.0, 0), (px1, pier_y + 3.0, 0))
    # string lights: poles along the boardwalk railing, a sagging line of bulbs between them
    poles = [Vector((bw1 - 0.3, y, 0)) for y in np.arange(by0 + 1.0, by1, 9.0)]
    for p in poles:
        B.cyl((p.x, p.y, zg + 2.4), 0.12, 4.8, "LampPole", 6)
    for p, q in zip(poles, poles[1:]):
        prev = None
        for i in range(13):
            f = i / 12
            c = p + (q - p) * f
            z = zg + 4.7 - 1.1 * 4 * f * (1 - f)
            cur = Vector((c.x, c.y, z))
            if prev is not None:
                seg3(prev, cur, 0.04, "LampPole")
            if 0 < i < 12:
                B.box((cur.x, cur.y, z - 0.18), (0.22, 0.22, 0.26), 0, "LampLight")
            prev = cur
    # classic lamp posts on the boardwalk and the terrace
    for x, y in [(bw0 + 1.2, y) for y in np.arange(by0 + 5.0, by1, 14.0)] + [(cx1 + 3.0, Y0 - 2.0)]:
        B.cyl((x, y, zg + 0.25), 0.35, 0.5, "LampPole", 8)
        B.cyl((x, y, zg + 2.6), 0.13, 5.0, "LampPole", 8)
        B.box((x, y, zg + 5.45), (0.75, 0.75, 0.9), 0, "LampLight")
        B.box((x, y, zg + 6.0), (0.95, 0.95, 0.2), 0, "LampPole")
    for x in np.arange(px0 + 4, px1 - 1, 7.0):                    # pier tables
        B.cyl((x, pier_y, zg + 1.0), 0.9, 0.12, "WoodDark", 12)
        B.cyl((x, pier_y, zg + 0.5), 0.1, 1.0, "LampPole", 6)
        for dx in (-1.4, 1.4):
            B.box((x + dx, pier_y, zg + 0.45), (0.8, 0.8, 0.9), 0, "WoodDark")

    # ---------------------------------------------------------------- club body
    # Read off the reference picture: a compact two-storey box, dark-purple frame with recessed magenta panels,
    # slate pillars with cyan neon edges (wide on the corners, narrow between the bays), a purple frieze under a
    # thick dark cornice with a pink and a cyan neon line, a pink neon band at the floor line, three bays on the
    # street side (waveform + circuits | bomb emblem + entrance | waveform + stage window).
    D = cy1 - cy0
    z1 = zg + 7.0                                           # first-floor line
    zu = (z1 + 0.5 + top - 1.8) / 2                         # middle of the upper storey
    B.box(((cx0 + cx1) / 2, (cy0 + cy1) / 2, (zg - 0.5 + top) / 2), (W - 0.7, D - 0.7, top - zg + 0.5), 0, "Club_Panel")
    for face, L in (("N", W), ("E", D), ("S", W), ("W", D)):
        panel(face, 0, L, zg - 0.3, zg + 1.0, -0.35, 0.6, "Club_Wall")              # plinth
        panel(face, 0, L, z1 - 0.3, z1 + 0.5, -0.35, 0.5, "Club_Wall")              # floor band
        panel(face, 0, L, top - 1.8, top, -0.35, 0.55, "Club_Wall")                  # frieze
        neon(face, [(0.0, z1 + 0.1), (L, z1 + 0.1)], "Neon_Pink", 0.16, 0.2)
    B.box(((cx0 + cx1) / 2, (cy0 + cy1) / 2, top + 0.7), (W + 1.6, D + 1.6, 1.4), 0, "Club_Trim")              # cornice
    B.box(((cx0 + cx1) / 2, (cy0 + cy1) / 2, top + 1.55), (W + 1.2, D + 1.2, 0.3), 0, "Club_Pillar")
    for face, L in (("N", W), ("E", D), ("S", W), ("W", D)):
        neon(face, [(-0.8, top + 1.05), (L + 0.8, top + 1.05)], "Neon_Pink", 0.24, 0.8)
        neon(face, [(-0.8, top + 0.4), (L + 0.8, top + 0.4)], "Neon_Cyan", 0.2, 0.8)

    def pillar(face, u, w, corner=False):
        """Slate pillar as in the reference close-up: stepped base, a shaft with a recessed centre channel holding a
        cyan tube, a pink tube on each flat strip beside it, light edge mouldings and a stepped capital."""
        cw = w * 0.36
        zs0, zs1 = zg + 1.3, top - 1.7
        for s in (-1, 1):
            panel(face, *sorted((u + s * cw / 2, u + s * w / 2)), zs0, zs1, -0.2, 1.1, "Club_Pillar")
            ue = u + s * (w / 2 - 0.06)
            panel(face, ue - 0.07, ue + 0.07, zs0, zs1, -0.2, 1.13, "Club_PillarHi")              # edge moulding
            up = u + s * (cw / 2 + (w - cw) / 4)
            panel(face, up - 0.07, up + 0.07, zs0 + 0.35, zs1 - 0.35, 0.9, 0.12, "Neon_Pink")
        panel(face, u - cw / 2, u + cw / 2, zs0, zs1, -0.2, 0.8, "Club_Trim")                       # channel
        panel(face, u - 0.11, u + 0.11, zs0 + 0.25, zs1 - 0.25, 0.6, 0.22, "Neon_Cyan")
        # base: three steps
        panel(face, u - w / 2 - 0.35, u + w / 2 + 0.35, zg - 0.3, zg + 0.55, -0.2, 1.55, "Club_Pillar")
        panel(face, u - w / 2 - 0.2, u + w / 2 + 0.2, zg + 0.55, zg + 0.95, -0.2, 1.4, "Club_PillarHi")
        panel(face, u - w / 2 - 0.08, u + w / 2 + 0.08, zg + 0.95, zs0, -0.2, 1.22, "Club_Pillar")
        # capital: three steps growing outwards
        panel(face, u - w / 2 - 0.08, u + w / 2 + 0.08, zs1, zs1 + 0.35, -0.2, 1.22, "Club_Pillar")
        panel(face, u - w / 2 - 0.2, u + w / 2 + 0.2, zs1 + 0.35, zs1 + 0.75, -0.2, 1.35, "Club_PillarHi")
        panel(face, u - w / 2 - 0.35, u + w / 2 + 0.35, zs1 + 0.75, top, -0.2, 1.5, "Club_Pillar")

    PW, pw = 2.6, 1.6                                       # corner / bay pillar widths
    e1, e2 = W * 0.33, W * 0.66                             # bay pillars on the street side
    for face, L, mids in (("N", W, (e1, e2)), ("E", D, ()), ("S", W, ()), ("W", D, ())):
        pillar(face, PW / 2, PW, True)
        pillar(face, L - PW / 2, PW, True)
        for u in mids:
            pillar(face, u, pw)
    bays = [(PW, e1 - pw / 2), (e1 + pw / 2, e2 - pw / 2), (e2 + pw / 2, W - PW)]
    bays_n = [0.0, e1, e2, W]                               # used by the planters below

    def waveform(face, u0, u1, zc, amp, m, n=21, mirror=None, t=0.2):
        for i in range(n):
            u = u0 + (u1 - u0) * i / (n - 1)
            f = 1 - abs(i - (n - 1) / 2) / ((n - 1) / 2)
            h = 0.15 + amp * f * (0.55 + 0.45 * abs(math.sin(i * 1.7)))
            panel(face, u - t / 2, u + t / 2, zc - (0 if mirror else h), zc + h, 0.1, 0.16, m)
            if mirror:
                panel(face, u - t / 2, u + t / 2, zc - h * 0.8, zc - 0.05, 0.1, 0.16, mirror)

    # bay 1 (street, left): cyan waveform upstairs, neon circuit squiggles + bolt + note downstairs
    a, b = bays[0]
    waveform("N", a + 1.4, b - 1.4, zu, 1.7, "Neon_Cyan")
    neon("N", [(a + 0.6, zg + 4.8), (a + 2.0, zg + 4.8), (a + 2.6, zg + 3.8), (a + 4.4, zg + 3.8), (a + 5.0, zg + 5.0),
               (b - 0.6, zg + 5.0)], "Neon_Cyan", 0.16)
    neon("N", [(a + 0.6, zg + 2.8), (a + 1.6, zg + 3.4), (a + 3.0, zg + 2.6), (a + 4.6, zg + 3.3), (b - 0.6, zg + 2.5)],
         "Neon_Pink", 0.16)
    bolt("N", a + 4.0, zg + 5.8, 0.7, "Neon_Yellow")
    note("N", b - 2.4, zg + 5.3, 0.6, "Neon_Pink")
    speaker("N", a + 1.1, top - 3.2, 1.6, 2.4)                                     # wall speaker, top left
    # bay 2 (street, centre): bomb mascot emblem, canopy, glass doors, speakers
    a, b = bays[1]
    uc = (a + b) / 2
    ze = zu + 0.3
    cylax(wp("N", uc, ze, 0.3), 1.6, 0.6, "Y", "Club_Trim", 20)                    # bomb body
    ring("N", uc, ze, 1.65, "Neon_Cyan", 0.2, 0.62, n=20)
    ring("N", uc, ze + 0.15, 1.85, "Neon_Pink", 0.24, 0.66, a0=0.35, a1=math.pi - 0.35, n=12)   # headphone band
    for s in (-1, 1):
        panel("N", uc + s * 1.8 - 0.35, uc + s * 1.8 + 0.35, ze - 0.6, ze + 0.5, 0.6, 0.3, "Neon_Pink")
        bolt("N", uc + s * 3.4, ze, 0.9, "Neon_Yellow")
    neon("N", [(uc + 0.9, ze + 1.4), (uc + 1.4, ze + 2.0), (uc + 2.0, ze + 2.1)], "LampPole", 0.12, 0.62)   # fuse
    for i in range(6):
        aa = math.tau * i / 6
        neon("N", [(uc + 2.1, ze + 2.15), (uc + 2.1 + 0.55 * math.cos(aa), ze + 2.15 + 0.55 * math.sin(aa))],
             "Neon_Yellow", 0.14, 0.62)
    dw = 5.6
    panel("N", uc - dw / 2 - 0.3, uc + dw / 2 + 0.3, zg, zg + 5.0, -0.1, 0.35, "LampPole")       # door frame
    panel("N", uc - dw / 2, uc + dw / 2, zg, zg + 4.75, 0.0, 0.32, "Club_Glass")
    for u in (uc - dw / 2 + 0.08, uc - 0.08, uc + 0.08, uc + dw / 2 - 0.08):
        panel("N", u - 0.08, u + 0.08, zg, zg + 4.75, 0.3, 0.06, "LampPole")
    for s in (-1, 1):
        panel("N", uc + s * 0.45 - 0.06, uc + s * 0.45 + 0.06, zg + 1.8, zg + 3.0, 0.36, 0.12, "AC_Unit")   # handles
    zc = zg + 5.6                                                                   # canopy
    panel("N", uc - dw / 2 - 1.4, uc + dw / 2 + 1.4, zc, zc + 0.75, 0.0, 3.0, "Club_Trim")
    neon("N", [(uc - dw / 2 - 1.4, zc + 0.5), (uc + dw / 2 + 1.4, zc + 0.5)], "Neon_Pink", 0.22, 3.0)
    neon("N", [(uc - dw / 2 - 1.4, zc + 0.15), (uc + dw / 2 + 1.4, zc + 0.15)], "Neon_Purple", 0.18, 3.0)
    for s in (-1, 1):
        seg3(wp("N", uc + s * (dw / 2 + 0.6), zc + 2.6, 0.1), wp("N", uc + s * (dw / 2 + 0.6), zc + 0.75, 2.8), 0.1,
             "LampPole")
        speaker("N", uc + s * (dw / 2 + 1.1), zg + 1.6, 1.4, 3.0, 0.0)
    # bay 3 (street, right): pink + cyan mirrored waveform upstairs, stage window with light beams downstairs
    a, b = bays[2]
    waveform("N", a + 1.2, b - 1.2, zu, 1.3, "Neon_Pink", mirror="Neon_Cyan")
    panel("N", a + 0.7, b - 0.7, zg + 1.3, z1 - 0.6, -0.05, 0.2, "Club_Glass")
    neon("N", [(a + 0.7, zg + 1.3), (a + 0.7, z1 - 0.6), (b - 0.7, z1 - 0.6), (b - 0.7, zg + 1.3)], "Neon_Purple", 0.16)
    for i, m_ in enumerate(("Neon_Cyan", "Neon_Purple", "Neon_Cyan", "Neon_Purple")):
        u = a + 1.8 + i * (b - a - 3.6) / 3
        panel("N", u - 0.3, u + 0.3, z1 - 1.3, z1 - 0.7, 0.2, 0.4, "Speaker")           # stage lamp
        for s in (-0.9, 0.9):
            neon("N", [(u, z1 - 1.3), (u + s, zg + 1.6)], m_, 0.12, 0.2)
    speaker("N", b - 1.1, top - 3.2, 1.6, 2.4)
    # red carpet to the sidewalk, gold stanchions with red ropes
    ucx = wp("N", uc, 0).x
    B.box((ucx, (cy1 + YS - 0.6) / 2, zg + 0.03), (3.0, YS - 0.6 - cy1, 0.04), 0, "Carpet")
    for s in (-1, 1):
        ys = list(np.arange(cy1 + 1.2, YS - 0.8, 2.2))
        for y in ys:
            B.cyl((ucx + s * 2.2, y, zg + 0.05), 0.35, 0.1, "Bld_Gold", 10)
            B.cyl((ucx + s * 2.2, y, zg + 0.65), 0.09, 1.2, "Bld_Gold", 8)
            B.cyl((ucx + s * 2.2, y, zg + 1.32), 0.17, 0.2, "Bld_Gold", 8)
        for ya, yb in zip(ys, ys[1:]):
            for i in range(6):
                f0, f1 = i / 6, (i + 1) / 6
                z0_ = zg + 1.15 - 0.35 * 4 * f0 * (1 - f0)
                z1_ = zg + 1.15 - 0.35 * 4 * f1 * (1 - f1)
                seg3((ucx + s * 2.2, ya + (yb - ya) * f0, z0_), (ucx + s * 2.2, ya + (yb - ya) * f1, z1_),
                     0.1, "RopeRed")
    # planters with hedges and flowers along the front, bollards at the plaza edge
    for u0, u1 in ((bays_n[0] + 1.6, bays_n[1] - 1.6), (bays_n[2] + 1.6, bays_n[3] - 1.6)):
        panel("N", u0, u1, zg, zg + 0.8, 0.0, 1.4, "Planter")
        n_ = int((u1 - u0) / 1.2)
        for i in range(n_):
            u = u0 + 0.6 + i * (u1 - u0 - 1.2) / max(n_ - 1, 1)
            hh = rng.uniform(0.6, 0.95)
            panel("N", u - 0.62, u + 0.62, zg + 0.8, zg + 0.8 + hh, 0.1, 1.2, "Hedge")
            if i % 2:
                panel("N", u - 0.2, u + 0.2, zg + 0.8 + hh, zg + 1.0 + hh, 0.4, 0.4, "Flowers")
    for x in np.arange(X0 + 2.0, XW - 2.0, 4.0):
        if abs(x - ucx) < 3.5:
            continue
        B.cyl((x, YS - 0.5, zg + 0.5), 0.22, 1.0, "Bollard", 8)
    # terrace side (E, u = 0 at the back corner): big neon headphones upstairs, notes, side door, fire escape
    a, b = PW, D - PW
    uc = a + (b - a) * 0.55
    ring("E", uc, zu, 2.4, "Neon_Cyan", 0.28, a0=0.15, a1=math.pi - 0.15, n=16)
    ring("E", uc, zu, 2.0, "Neon_Pink", 0.16, a0=0.3, a1=math.pi - 0.3, n=14)
    for s in (-1, 1):
        panel("E", uc + s * 2.4 - 0.75, uc + s * 2.4 + 0.75, zu - 2.0, zu + 0.2, 0.1, 0.35, "Neon_Pink")
        panel("E", uc + s * 2.4 - 0.45, uc + s * 2.4 + 0.45, zu - 1.7, zu - 0.1, 0.45, 0.12, "Club_Trim")
    note("E", uc - 4.0, zu + 0.6, 0.7, "Neon_Yellow")
    note("E", uc + 4.2, zu - 0.4, 0.6, "Neon_Pink")
    note("E", b - 3.0, zg + 3.6, 0.9, "Neon_Yellow")
    neon("E", [(a + 14.0, zg + 5.4), (a + 15.8, zg + 6.2), (a + 17.4, zg + 5.4), (a + 19.0, zg + 6.2)], "Neon_Cyan", 0.15)
    speaker("E", b - 1.2, top - 3.2, 1.6, 2.4)
    panel("E", a + 9.6, a + 12.2, zg, zg + 4.2, -0.05, 0.25, "LampPole")                 # side door
    panel("E", a + 9.8, a + 12.0, zg, zg + 4.0, 0.0, 0.22, "Club_Glass")
    bz = z1 + 0.5                                                                       # fire-escape landing
    fa, fb = a + 0.2, a + 4.6
    panel("E", fa, fb, bz - 0.15, bz, 0.0, 2.2, "LampPole")
    for u in np.arange(fa, fb + 0.01, (fb - fa) / 6):
        panel("E", u - 0.05, u + 0.05, bz, bz + 1.1, 2.1, 0.1, "LampPole")
    panel("E", fa, fb, bz + 1.05, bz + 1.15, 2.1, 0.1, "LampPole")
    panel("E", fa + 1.0, fb - 1.0, bz, bz + 3.6, 0.02, 0.12, "Club_Glass")
    # back and west walls: a few neon accents so no side is blank
    note("S", W * 0.3, zu - 1.0, 1.0, "Neon_Cyan")
    waveform("S", W * 0.45, W * 0.8, zu, 1.0, "Neon_Pink", n=13)
    ring("W", D / 2, zu, 1.8, "Neon_Cyan", 0.22, n=18)
    bolt("W", D / 2 - 4.0, zu, 0.9, "Neon_Yellow")

    # ---------------------------------------------------------------- rooftop: AC units, spotlights, dish, the sign
    def ac(x, y):
        B.box((x, y, top + 2.7), (3.2, 2.4, 2.0), 0, "AC_Unit")
        cylax((x, y + 1.22, top + 2.7), 0.75, 0.06, "Y", "Speaker", 14)
        for k_ in range(4):
            B.box((x, y + 1.24, top + 2.15 + k_ * 0.35), (2.6, 0.04, 0.06), 0, "AC_Unit")

    ac(cx1 - 5.0, cy1 - 3.5)                                # the two units the picture shows by the sign
    ac(cx0 + 5.0, cy1 - 3.5)
    ac(cx0 + 9.0, cy0 + 4.0)

    def spot(x, y, aim):
        B.box((x, y, top + 2.0), (0.8, 0.8, 0.6), 0, "Speaker")
        seg3((x - 0.35, y, top + 2.2), (x - 0.35, y, top + 3.0), 0.12, "Speaker")
        seg3((x + 0.35, y, top + 2.2), (x + 0.35, y, top + 3.0), 0.12, "Speaker")
        m_ = Matrix.Translation(Vector((x, y, top + 3.0))) @ aim
        res = bmesh.ops.create_cone(B.bm, cap_ends=True, cap_tris=False, segments=12, radius1=0.5, radius2=0.7,
                                    depth=1.3, matrix=m_)
        B._tag(res["verts"], "Speaker")
        cap = m_ @ Matrix.Translation(Vector((0, 0, 0.66)))
        res = bmesh.ops.create_cone(B.bm, cap_ends=True, cap_tris=False, segments=12, radius1=0.62, radius2=0.62,
                                    depth=0.06, matrix=cap)
        B._tag(res["verts"], "LampLight")

    spot(cx1 - 1.3, cy1 - 1.3, Matrix.Rotation(-0.45, 4, "X") @ Matrix.Rotation(-0.3, 4, "Y"))
    spot(cx0 + 1.3, cy1 - 1.3, Matrix.Rotation(-0.45, 4, "X") @ Matrix.Rotation(0.3, 4, "Y"))
    spot(cx0 + 1.3, cy0 + 1.3, Matrix.Rotation(0.4, 4, "X") @ Matrix.Rotation(0.3, 4, "Y"))
    spot(cx1 - 1.3, cy0 + 1.3, Matrix.Rotation(0.4, 4, "X") @ Matrix.Rotation(-0.3, 4, "Y"))
    dish = Matrix.Translation(Vector((cx0 + 2.4, cy1 - 8.0, top + 3.6))) @ Matrix.Rotation(-0.8, 4, "Y")
    res = bmesh.ops.create_cone(B.bm, cap_ends=True, cap_tris=False, segments=14, radius1=0.15, radius2=1.1,
                                depth=0.45, matrix=dish)
    B._tag(res["verts"], "AC_Unit")
    B.cyl((cx0 + 2.4, cy1 - 8.0, top + 2.6), 0.1, 2.0, "LampPole", 6)
    B.cyl((cx0 + 4.0, cy1 - 9.5, top + 4.2), 0.05, 5.0, "LampPole", 4)                  # antenna mast
    for k_ in range(3):
        B.box((cx0 + 4.0, cy1 - 9.5, top + 5.0 + k_ * 0.8), (1.4 - k_ * 0.3, 0.06, 0.06), 0, "LampPole")

    # the sign (reference close-up): a dark badge shaped like a wide rounded panel with the bomb's round body rising
    # out of its top, outlined by a pink neon tube with a cyan one inside; the bomb dome with fuse and a yellow star
    # spark; BOMBARDILO in yellow with an orange rim across the middle, CLUB in cyan below; notes and a bolt in the
    # corners; standing on two splayed lattice legs. Sign-local coordinates: u to the viewer's right, v up.
    SW = W * 0.46
    Hs = SW * 0.5
    rc = Hs * 0.3
    Rb = SW * 0.19
    sx = wp("N", W * 0.5, 0).x
    sy = cy1 - 2.2
    zb = top + 3.6                                          # bottom edge of the panel
    bc = (0.0, Hs + 0.3)                                    # bomb centre
    yf = sy + 0.45                                          # front face of the badge

    def to_w(u, v, y):
        return Vector((sx - u, y, zb + v))                  # the sign faces +Y: the viewer's right is -X

    def in_shape(u, v):
        if (u - bc[0]) ** 2 + (v - bc[1]) ** 2 <= Rb * Rb:
            return True
        if abs(u) > SW / 2 or v < 0 or v > Hs:
            return False
        du = max(abs(u) - (SW / 2 - rc), 0.0)
        dv = max(rc - v, v - (Hs - rc), 0.0)
        return du * du + dv * dv <= rc * rc

    def prism(pts, c, y0, y1, m):
        """Flat shape (fan around c, which must see every point) extruded between y0 and y1."""
        cf, cb = B.bm.verts.new(to_w(c[0], c[1], y1)), B.bm.verts.new(to_w(c[0], c[1], y0))
        vf = [B.bm.verts.new(to_w(u, v, y1)) for u, v in pts]
        vb = [B.bm.verts.new(to_w(u, v, y0)) for u, v in pts]
        fs = []
        for i in range(len(pts)):
            j = (i + 1) % len(pts)
            fs += [B.bm.faces.new((cf, vf[i], vf[j])), B.bm.faces.new((cb, vb[j], vb[i])),
                   B.bm.faces.new((vf[i], vb[i], vb[j], vf[j]))]
        for f in fs:
            f.material_index = M.index(m)
        bmesh.ops.recalc_face_normals(B.bm, faces=fs)

    c0 = (0.0, Hs * 0.55)
    outline = []
    NS = 160
    for i in range(NS):
        th = math.tau * i / NS
        lo, hi = 0.0, SW
        for _ in range(28):
            mid = (lo + hi) / 2
            if in_shape(c0[0] + mid * math.cos(th), c0[1] + mid * math.sin(th)):
                lo = mid
            else:
                hi = mid
        outline.append((c0[0] + lo * math.cos(th), c0[1] + lo * math.sin(th)))
    prism(outline, c0, sy - 0.45, yf, "Club_Trim")

    def offset_line(pts, d):
        out_ = []
        n = len(pts)
        for i in range(n):
            (pu, pv), (qu, qv) = pts[i - 1], pts[(i + 1) % n]
            L = math.hypot(qu - pu, qv - pv) or 1.0
            out_.append((pts[i][0] + d * (qv - pv) / L, pts[i][1] - d * (qu - pu) / L))
        return out_

    def tube(pts, y, t, m):
        for i in range(len(pts)):
            (au, av), (bu_, bv_) = pts[i], pts[(i + 1) % len(pts)]
            seg3(to_w(au, av, y), to_w(bu_, bv_, y), t, m)

    tube(offset_line(outline, -0.3), yf + 0.22, 0.44, "Neon_Pink")
    tube(offset_line(outline, -1.05), yf + 0.15, 0.26, "Neon_Cyan")
    # bomb dome with a highlight, fuse cap, fuse and the star spark
    sph = bmesh.ops.create_uvsphere(B.bm, u_segments=24, v_segments=14, radius=Rb * 0.74,
                                    matrix=Matrix.Translation(to_w(bc[0], bc[1], yf)) @ Matrix.Diagonal((1, 0.42, 1, 1)))
    B._tag(sph["verts"], "Bomb")
    sph = bmesh.ops.create_uvsphere(B.bm, u_segments=10, v_segments=6, radius=Rb * 0.16,
                                    matrix=Matrix.Translation(to_w(bc[0] - Rb * 0.3, bc[1] + Rb * 0.32, yf + Rb * 0.22))
                                    @ Matrix.Diagonal((1.3, 0.4, 0.8, 1)))
    B._tag(sph["verts"], "BombHi")
    fa_ = math.radians(52)
    p1 = (bc[0] + Rb * 0.7 * math.cos(fa_), bc[1] + Rb * 0.7 * math.sin(fa_))
    p2 = (bc[0] + Rb * 0.95 * math.cos(fa_), bc[1] + Rb * 0.95 * math.sin(fa_))
    seg3(to_w(*p1, yf), to_w(*p2, yf), 0.9, "Club_Pillar", 0.9)
    p3 = (p2[0] + 0.5, p2[1] + 0.9)
    seg3(to_w(*p2, yf), to_w(*p3, yf), 0.16, "Bld_Gold")
    sc_c = (p3[0] + 0.6, p3[1] + 0.8)
    for r_o, r_i, m_, y0_, y1_ in ((1.9, 0.85, "Neon_Orange", yf - 0.1, yf + 0.2), (1.5, 0.65, "Neon_Yellow", yf, yf + 0.35)):
        star = [(sc_c[0] + (r_o if k % 2 == 0 else r_i) * math.cos(math.pi / 2 + k * math.pi / 5),
                 sc_c[1] + (r_o if k % 2 == 0 else r_i) * math.sin(math.pi / 2 + k * math.pi / 5)) for k in range(10)]
        prism(star, sc_c, y0_, y1_, m_)
    # lettering: yellow with an orange rim, cyan with a purple rim
    rot = Matrix.Rotation(math.pi, 4, "Z") @ Matrix.Rotation(math.pi / 2, 4, "X")
    for txt, wfrac, v, m_, rim in (("BOMBARDILO", 0.84, Hs * 0.47, "Neon_Yellow", "Neon_Orange"),
                                   ("CLUB", 0.34, Hs * 0.17, "Neon_Cyan", "Neon_Purple")):
        base = _text_mesh(txt, 1.0, 0.1)
        xs = [p.co.x for p in base.vertices]
        ys_ = [p.co.y for p in base.vertices]
        sc_ = SW * wfrac / max(max(xs) - min(xs), 1e-3)
        cxx, cyy = (max(xs) + min(xs)) / 2, (max(ys_) + min(ys_)) / 2
        bpy.data.meshes.remove(base)
        for off_, mat_, yy in ((0.07, rim, yf + 0.2), (0.0, m_, yf + 0.42)):
            me = _text_mesh(txt, 1.0, 0.1, off_)
            tmp = bmesh.new()
            tmp.from_mesh(me)
            bmesh.ops.transform(tmp, matrix=Matrix.Translation(to_w(0.0, v, yy)) @ rot @
                                Matrix.Diagonal((sc_, sc_, 1.0, 1.0)) @ Matrix.Translation(Vector((-cxx, -cyy, 0))),
                                verts=tmp.verts)
            tmp_me = bpy.data.meshes.new("tmp_txt")
            tmp.to_mesh(tmp_me)
            tmp.free()
            nv = len(B.bm.verts)
            B.bm.from_mesh(tmp_me)
            B.bm.verts.ensure_lookup_table()
            B._tag(B.bm.verts[nv:], mat_)
            bpy.data.meshes.remove(tmp_me)
            bpy.data.meshes.remove(me)

    def snote(u, v, s, m, double=False):
        y = yf + 0.3
        cylax(to_w(u, v, y), 0.55 * s, 0.32, "Y", m, 14)
        seg3(to_w(u + 0.48 * s, v, y), to_w(u + 0.48 * s, v + 2.3 * s, y), 0.26 * s, m)
        if double:
            cylax(to_w(u + 1.6 * s, v - 0.3 * s, y), 0.55 * s, 0.32, "Y", m, 14)
            seg3(to_w(u + 2.08 * s, v - 0.3 * s, y), to_w(u + 2.08 * s, v + 2.0 * s, y), 0.26 * s, m)
            seg3(to_w(u + 0.48 * s, v + 2.3 * s, y), to_w(u + 2.08 * s, v + 2.0 * s, y), 0.5 * s, m)
        else:
            seg3(to_w(u + 0.48 * s, v + 2.3 * s, y), to_w(u + 1.25 * s, v + 1.6 * s, y), 0.24 * s, m)

    snote(-SW * 0.4, Hs * 0.68, 1.1, "Neon_Pink", True)       # top left
    snote(-SW * 0.36, Hs * 0.06, 1.0, "Neon_Pink", True)      # bottom left
    snote(SW * 0.2, Hs * 0.7, 1.0, "Neon_Pink", True)         # top right, beside the bomb
    snote(SW * 0.27, Hs * 0.08, 1.0, "Neon_Yellow")           # right of CLUB
    bu0, bv0 = SW * 0.38, Hs * 0.82                            # bolt, top right
    for (a_u, a_v), (b_u, b_v) in (((0.5, 1.7), (-0.5, 0.0)), ((-0.5, 0.0), (0.5, 0.0)), ((0.5, 0.0), (-0.4, -1.7))):
        for mm, tt, yy in (("Neon_Orange", 0.62, yf + 0.2), ("Neon_Yellow", 0.42, yf + 0.35)):
            seg3(to_w(bu0 + a_u, bv0 + a_v, yy), to_w(bu0 + b_u, bv0 + b_v, yy), tt, mm)
    # two splayed lattice legs, each a pair of trusses with cross ties
    zf = top + 1.7
    for s in (-1, 1):
        xa = sx + s * SW * 0.3
        planes = (sy - 0.9, sy - 2.6)
        for yy in planes:
            o_a, o_b = Vector((xa + s * 2.4, yy, zf)), Vector((xa - s * 0.6, yy, zf))
            i_a, i_b = Vector((xa + s * 0.7, yy, zb + 1.2)), Vector((xa - s * 0.5, yy, zb + 1.2))
            seg3(o_a, i_a, 0.3, "LampPole")
            seg3(o_b, i_b, 0.3, "LampPole")
            for k_ in range(6):
                f0, f1 = k_ / 6, (k_ + 1) / 6
                seg3(o_a.lerp(i_a, f0), o_b.lerp(i_b, f1), 0.12, "LampPole")
                seg3(o_b.lerp(i_b, f1), o_a.lerp(i_a, f1), 0.12, "LampPole")
        for k_ in range(4):
            f0 = (k_ + 0.5) / 4
            pa = Vector((xa + s * 2.4, 0, zf)).lerp(Vector((xa + s * 0.7, 0, zb + 1.2)), f0)
            seg3((pa.x, planes[0], pa.z), (pa.x, planes[1], pa.z), 0.12, "LampPole")
        B.box((xa + s * 0.9, (planes[0] + planes[1]) / 2, zf - 0.05), (4.2, 2.4, 0.2), 0, "LampPole")      # foot plate

    # ---------------------------------------------------------------- terrace (reference close-up)
    # A narrow strip between the club's side wall and the boardwalk: lounge booths against the wall, a column of
    # parasol tables, an L-shaped hedge in a concrete planter closing it to the street and to the boardwalk, the DJ
    # kiosk at the back under the fire-escape landing; on the boardwalk: tall bar tables with stools, topiary pots.
    tx0, tx1 = cx1 + 0.8, XW - 1.0
    # DJ kiosk at the back of the terrace, open towards the street like in the reference: back wall at the back,
    # one side against the club wall, the desk along the open front, speakers on the front corners, stools before it
    kx0, kx1 = tx0 + 0.2, tx0 + 7.4
    ky0, ky1 = cy0 + 4.0, cy0 + 10.0
    kx, ky = (kx0 + kx1) / 2, (ky0 + ky1) / 2
    B.box((kx, ky + 0.3, zg + 0.2), (kx1 - kx0 + 0.6, ky1 - ky0 + 0.6, 0.4), 0, "Club_Trim")          # stage step
    B.box((kx, ky0 + 0.25, zg + 2.6), (kx1 - kx0, 0.5, 4.4), 0, "Club_Trim")                         # back wall
    for xx in (kx0 + 0.25, kx1 - 0.25):
        B.box((xx, ky, zg + 2.6), (0.5, ky1 - ky0, 4.4), 0, "Club_Trim")                             # side walls
    B.box((kx, ky0 + 0.53, zg + 3.3), (kx1 - kx0 - 1.6, 0.06, 2.2), 0, "Club_Glass")                 # glowing window
    for i, m_ in enumerate(("Neon_Pink", "Neon_Cyan")):
        B.box((kx, ky0 + 0.58, zg + 2.1 + i * 2.5), (kx1 - kx0 - 1.4, 0.08, 0.14), 0, m_)
    B.box((kx, ky + 0.3, zg + 5.0), (kx1 - kx0 + 1.2, ky1 - ky0 + 1.4, 0.4), 0, "Club_Trim")         # roof
    B.box((kx, ky1 + 1.0, zg + 5.05), (kx1 - kx0 + 1.2, 0.14, 0.3), 0, "Neon_Pink")
    B.box((kx, ky1 + 1.0, zg + 4.72), (kx1 - kx0 + 1.2, 0.1, 0.16), 0, "Neon_Cyan")
    B.box((kx, ky1 - 1.2, zg + 1.05), (kx1 - kx0 - 1.8, 1.4, 1.3), 0, "Speaker")                      # DJ desk
    B.box((kx, ky1 - 1.2, zg + 1.75), (kx1 - kx0 - 1.6, 1.6, 0.1), 0, "Club_Trim")
    for i, m_ in enumerate(("Neon_Cyan", "Neon_Pink")):
        B.box((kx, ky1 - 0.48, zg + 0.75 + i * 0.5), (kx1 - kx0 - 2.0, 0.06, 0.14), 0, m_)
    for s in (-1, 1):
        B.cyl((kx + s * 1.2, ky1 - 1.2, zg + 1.85), 0.5, 0.08, "SpeakerCone", 14)                   # decks
        sxk = kx + s * ((kx1 - kx0) / 2 + 0.2)
        B.box((sxk, ky1 + 0.4, zg + 1.6), (1.3, 1.0, 2.8), 0, "Speaker")                             # floor speakers
        for zz, rr in ((zg + 2.3, 0.3), (zg + 1.3, 0.45)):
            cylax((sxk, ky1 + 0.92, zz), rr, 0.06, "Y", "SpeakerCone", 12)
    for k_ in range(3):                                                                              # bar stools
        x = kx - 2.0 + k_ * 2.0
        B.cyl((x, ky1 + 2.4, zg + 0.6), 0.07, 1.2, "LampPole", 6)
        B.cyl((x, ky1 + 2.4, zg + 1.25), 0.38, 0.14, "Sofa", 10)
    # lounge booths against the wall: U-shaped, light cushion tops, coloured under-glow, black table with a candle
    for i, yc in enumerate((cy1 - 3.6, cy1 - 9.2, cy1 - 14.8)):
        bx0, L_ = tx0 + 0.2, 4.6
        B.box((bx0 + 1.6, yc, zg + 0.06), (3.1, L_ + 0.3, 0.08), 0, "Neon_Purple" if i % 2 == 0 else "Neon_Cyan")
        B.box((bx0 + 0.35, yc, zg + 1.0), (0.7, L_, 2.0), 0, "Sofa")                                 # back
        B.box((bx0 + 0.35, yc, zg + 2.05), (0.8, L_ + 0.05, 0.14), 0, "SofaTop")
        B.box((bx0 + 1.4, yc, zg + 0.4), (1.6, L_ - 1.2, 0.7), 0, "Sofa")                            # seat
        B.box((bx0 + 1.4, yc, zg + 0.8), (1.6, L_ - 1.2, 0.14), 0, "SofaTop")
        for s in (-1, 1):                                                                            # arms
            B.box((bx0 + 1.6, yc + s * (L_ / 2 - 0.3), zg + 0.65), (2.6, 0.6, 1.2), 0, "Sofa")
            B.box((bx0 + 1.6, yc + s * (L_ / 2 - 0.3), zg + 1.3), (2.65, 0.65, 0.12), 0, "SofaTop")
        B.box((bx0 + 3.9, yc, zg + 0.42), (1.3, 1.8, 0.8), 0, "Speaker")                            # coffee table
        B.box((bx0 + 3.9, yc, zg + 0.85), (1.45, 1.95, 0.06), 0, "Club_Trim")
        B.cyl((bx0 + 3.9, yc, zg + 1.03), 0.16, 0.3, "LampLight", 8)                                # candle
    # parasol tables in one column
    ux = tx0 + 8.0
    for yc in (cy1 - 4.2, cy1 - 10.0, cy1 - 15.8):
        B.cyl((ux, yc, zg + 0.05), 0.45, 0.1, "LampPole", 10)
        B.cyl((ux, yc, zg + 0.5), 0.09, 1.0, "LampPole", 6)
        B.cyl((ux, yc, zg + 1.05), 1.0, 0.12, "Wood", 14)
        for a in range(4):
            aa = a * math.pi / 2 + math.pi / 4
            px_, py_ = ux + 1.55 * math.cos(aa), yc + 1.55 * math.sin(aa)
            B.box((px_, py_, zg + 0.38), (0.7, 0.7, 0.76), aa, "WoodDark")
            B.box((px_, py_, zg + 0.8), (0.75, 0.75, 0.1), aa, "ChairRed")
            B.box((ux + 1.9 * math.cos(aa), yc + 1.9 * math.sin(aa), zg + 1.25), (0.12, 0.75, 0.9), aa, "WoodDark")
        B.cyl((ux, yc, zg + 2.3), 0.07, 3.6, "LampPole", 6)
        n_ = 12
        for k_ in range(n_):                                                                         # canopy + valance
            a, b = math.tau * k_ / n_, math.tau * (k_ + 1) / n_
            m_ = M.index("Umbrella" if k_ % 2 else "UmbrellaBlue")
            ra, rb_ = (ux + 2.5 * math.cos(a), yc + 2.5 * math.sin(a)), (ux + 2.5 * math.cos(b), yc + 2.5 * math.sin(b))
            quads = [[(ux, yc, zg + 4.3), (ra[0], ra[1], zg + 3.45), (rb_[0], rb_[1], zg + 3.45)],
                     [(ra[0], ra[1], zg + 3.45), (ra[0], ra[1], zg + 3.15), (rb_[0], rb_[1], zg + 3.15),
                      (rb_[0], rb_[1], zg + 3.45)]]
            for q in quads:
                v = [B.bm.verts.new(Vector(p)) for p in q]
                f = B.bm.faces.new(v)
                f.material_index = m_
                f2 = B.bm.faces.new([B.bm.verts.new(p.co - Vector((0, 0, 0.04))) for p in v[::-1]])
                f2.material_index = m_
        B.box((ux, yc, zg + 4.35), (0.2, 0.2, 0.2), 0, "Umbrella")

    def hedge_run(xa, ya, xb, yb):
        """Boxy hedge in a concrete planter between two points (axis aligned), with soft bumps on top."""
        cx_, cy_ = (xa + xb) / 2, (ya + yb) / 2
        lx, ly = abs(xb - xa) + 1.6, abs(yb - ya) + 1.6
        B.box((cx_, cy_, zg + 0.4), (lx, ly, 0.8), 0, "Planter")
        B.box((cx_, cy_, zg + 0.82), (lx + 0.1, ly + 0.1, 0.06), 0, "Coping")
        B.box((cx_, cy_, zg + 1.35), (lx - 0.3, ly - 0.3, 1.1), 0, "Hedge")
        L = max(abs(xb - xa), abs(yb - ya))
        for k_ in range(int(L / 1.3) + 1):
            f = k_ / max(int(L / 1.3), 1)
            B.rock((xa + (xb - xa) * f, ya + (yb - ya) * f, zg + 1.95), 0.6, rng, "Hedge")

    hx, hy = tx1 - 0.9, cy1 + 1.0                                     # L hedge: street side, then the boardwalk side
    hedge_run(tx0 + 5.8, hy, hx, hy)
    hedge_run(hx, hy - 1.6, hx, cy1 - 12.0)
    for y in np.arange(cy1 - 15.0, Y0 - 1.0, -4.0):                   # topiary pots further back
        B.cyl((hx, y, zg + 0.5), 0.65, 1.0, "Planter", 12)
        B.cyl((hx, y, zg + 1.02), 0.72, 0.08, "Coping", 12)
        B.rock((hx, y, zg + 1.85), 0.95, rng, "Hedge")
    for x in np.arange(tx0, tx1 - 2.0, 1.4):                       # hedge along the south edge
        B.box((x, Y0 - 3.4, zg + 0.45), (1.3, 1.0, 0.9), 0, "Planter")
        B.box((x, Y0 - 3.4, zg + 1.25), (1.3, 1.1, rng.uniform(0.6, 0.9)), 0, "Hedge")
    # boardwalk bar tables: tall round tables with two stools each, away from the pier
    bxm = (bw0 + bw1) / 2 + 0.4
    for y in np.arange(by0 + 4.0, by1 - 2.0, 5.5):
        if abs(y - pier_y) < 4.5:
            continue
        B.cyl((bxm, y, zg + 0.05), 0.5, 0.1, "LampPole", 10)
        B.cyl((bxm, y, zg + 1.05), 0.1, 2.0, "LampPole", 6)
        B.cyl((bxm, y, zg + 2.1), 0.85, 0.12, "Wood", 14)
        for s in (-1, 1):
            B.cyl((bxm, y + s * 1.45, zg + 0.75), 0.07, 1.5, "LampPole", 6)
            B.cyl((bxm, y + s * 1.45, zg + 1.55), 0.42, 0.14, "WoodDark", 10)
            B.cyl((bxm, y + s * 1.45, zg + 0.55), 0.3, 0.05, "LampPole", 8)
    for x, y in ((X0 + 2.5, cy1 + 2.0), (cx0 - 2.0, cy1 + 2.0)):      # potted shrubs on the street plaza
        B.cyl((x, y, zg + 0.5), 0.6, 1.0, "Planter", 10)
        B.rock((x, y, zg + 1.6), 0.95, rng, "Hedge")
    out = B.finish("06")
    CLUB_ZONE = (X0 - 2, Y0 - 14, XW + 30, YS)
    CLUB_DECKS = [(bw0, by0, bw1, by1), (px0, pier_y - 3.0, px1, pier_y + 3.0)]   # the seawall stays off these
    CLUB_PALMS = [(tx0 + 9.0, cy0 + 1.5), (X0 + 8.0, cy1 - 6.0), (X0 + 20.0, cy0 + 5.0), (X0 + 33.0, cy1 - 17.0)]
    print("CLUB built: %d objects" % len(out))
    return out


def speedboat(B, p, t_, s_):
    """Open runabout as in the marina reference: white hull with a navy stripe, blue seats, windscreen, outboard."""
    n_ = Vector((-t_.y, t_.x, 0))
    L, W = 9.0 * s_, 3.3 * s_
    hull = [(-L / 2, -W / 2), (L * 0.2, -W / 2), (L * 0.4, -W * 0.28), (L / 2, 0), (L * 0.4, W * 0.28),
            (L * 0.2, W / 2), (-L / 2, W / 2)]
    fr = (p, t_, n_)
    prism(B, fr, hull, [(x * 0.86, y * 0.45) for x, y in hull], 1.15, -0.45, "BoatHull")
    stripe = [(x * 1.01 + (0.03 if x < 0 else 0), y * 1.04) for x, y in hull]
    prism(B, fr, stripe, stripe, 0.8, 0.5, "BoatStripe")
    inner = [(x * 0.86, y * 0.78) for x, y in hull]
    prism(B, fr, inner, inner, 1.2, 1.1, "BoatDeck")

    def at(a, b, z):
        return p + t_ * a + n_ * b + Vector((0, 0, z))
    yaw = math.atan2(t_.y, t_.x)
    B.box(at(-L * 0.34, 0, 1.55), (1.0 * s_, W * 0.7, 0.7), yaw, "SeatBlue")           # rear bench
    B.box(at(-L * 0.42, 0, 2.0), (0.35 * s_, W * 0.7, 0.9), yaw, "SeatBlue")
    for s in (-1, 1):                                                                   # two front seats
        B.box(at(-L * 0.06, s * W * 0.2, 1.5), (0.8 * s_, 0.8 * s_, 0.6), yaw, "SeatBlue")
        B.box(at(-L * 0.12, s * W * 0.2, 1.95), (0.2 * s_, 0.8 * s_, 0.8), yaw, "SeatBlue")
    B.box(at(L * 0.1, -W * 0.18, 1.6), (0.7 * s_, 0.8 * s_, 0.9), yaw, "BoatHull")       # console
    glass = [(L * 0.15, -W * 0.36), (L * 0.22, -W * 0.12), (L * 0.22, W * 0.12), (L * 0.15, W * 0.36)]
    prism(B, fr, [(x - 0.25, y) for x, y in glass], glass, 2.2, 1.2, "BoatGlass")
    B.box(at(L * 0.33, 0, 1.25), (L * 0.18, W * 0.4, 0.12), yaw, "SeatBlue")           # bow cushion
    B.box(at(-L / 2 - 0.35, 0, 1.0), (0.8, 0.8, 1.6), yaw, "Bollard")                  # outboard motor
    B.box(at(-L / 2 - 0.35, 0, 1.95), (1.0, 0.95, 0.5), yaw, "BoatHull")


MARINA_PX = (864, 334, 918, 426)          # pixel box (x0, y0, x1, y1) where the traced docks are replaced
NO_PALM_RECTS = [(207.0, 42.0, 281.0, 63.0), (169.0, 46.0, 181.0, 58.0)]   # world: dock + pergola, fountain


def create_marina_zone(H):
    """The basin behind the club, styled after the marina reference: a timber dock across the canal mouth with
    finger slips, two runabouts, lanterns and lifebuoys, a pergola deck with string lights, tables, crates and
    barrels; a stone coping with a black railing, benches and classic lamps along the park shore; a rock
    fountain with benches on the park; a lifeguard tower, parasols with loungers, surfboards, grey boulders and
    shrubs on the beach."""
    rng = random.Random(404)
    M = ["Wood", "WoodDark", "LampPole", "LampLight", "Coping", "Boulder", "Hedge", "Umbrella", "UmbrellaBlue",
         "Lifebuoy", "Surf1", "Surf2", "BoatHull", "BoatStripe", "BoatStripeRed", "BoatDeck", "BoatGlass",
         "SeatBlue", "Canal", "Bollard", "Planter"]
    B = Builder("Marina_Zone", M)

    def boxm(mtx, m):
        B._tag(bmesh.ops.create_cube(B.bm, size=1.0, matrix=mtx)["verts"], m)

    def seg3(p, q, t, m):
        p, q = Vector(p), Vector(q)
        v = q - p
        if v.length < 1e-5:
            return
        rot = v.normalized().to_track_quat("X", "Z").to_matrix().to_4x4()
        boxm(Matrix.Translation((p + q) / 2) @ rot @ Matrix.Diagonal((v.length + t * 0.6, t, t, 1.0)), m)

    def hz(wx, wy):
        x, y = to_px(wx, wy)
        i, j = min(int(y / 2), H.shape[0] - 1), min(int(x / 2), H.shape[1] - 1)
        if inside(SAND, x, y):
            return max(float(H[i, j]), Z_SAND_LO)
        return Z_WALK if inside(PLAZA | SIDEWALK, x, y) else Z_GRASS

    def lifebuoy(c, f):
        """Red and white ring standing upright, facing f."""
        side = Vector((-f.y, f.x, 0))
        for k in range(8):
            a, b = math.tau * k / 8, math.tau * (k + 1) / 8
            seg3(c + side * (0.55 * math.cos(a)) + Vector((0, 0, 0.55 * math.sin(a))),
                 c + side * (0.55 * math.cos(b)) + Vector((0, 0, 0.55 * math.sin(b))), 0.26,
                 "Lifebuoy" if k % 2 == 0 else "Umbrella")

    def lantern(x, y, z):
        B.box((x, y, z + 0.45), (0.18, 0.18, 0.9), 0, "LampPole")
        B.box((x, y, z + 1.05), (0.38, 0.38, 0.38), 0, "LampLight")
        B.box((x, y, z + 1.3), (0.48, 0.48, 0.1), 0, "LampPole")

    def lamp(x, y, z):
        """Classic black park lamp with a warm lantern."""
        B.cyl((x, y, z + 0.25), 0.35, 0.5, "LampPole", 8)
        B.cyl((x, y, z + 2.6), 0.12, 4.6, "LampPole", 8)
        B.cyl((x, y, z + 5.0), 0.22, 0.25, "LampPole", 8)
        B.box((x, y, z + 5.55), (0.7, 0.7, 0.85), 0, "LampLight")
        B.cyl((x, y, z + 6.1), 0.55, 0.3, "LampPole", 4, r2=0.12)

    def bench(c, f):
        """Wooden park bench on black iron legs, its seat facing direction f."""
        f = Vector((f.x, f.y, 0)).normalized()
        lat = Vector((-f.y, f.x, 0))
        yaw = math.atan2(f.y, f.x)
        for k in range(3):                                                    # seat slats
            B.box(c + f * (0.32 - k * 0.32) + Vector((0, 0, 0.78)), (0.26, 2.8, 0.1), yaw, "Wood")
        for zz in (1.15, 1.5):                                                # back slats
            B.box(c - f * 0.58 + Vector((0, 0, zz)), (0.1, 2.8, 0.24), yaw, "Wood")
        for s in (-1, 1):
            B.box(c + lat * (s * 1.2) + Vector((0, 0, 0.38)), (1.1, 0.12, 0.76), yaw, "LampPole")      # legs
            B.box(c + lat * (s * 1.2) - f * 0.62 + Vector((0, 0, 1.1)), (0.12, 0.12, 0.9), yaw, "LampPole")
            B.box(c + lat * (s * 1.2) + Vector((0, 0, 1.12)), (1.0, 0.12, 0.1), yaw, "LampPole")      # arm

    def deck(x0, y0, x1, y1, posts=4.0, tall_piles=()):
        """Axis-aligned plank deck at Z_DOCK with seams across the long axis and posts under the long edges."""
        lx, ly = x1 - x0, y1 - y0
        B.box(((x0 + x1) / 2, (y0 + y1) / 2, Z_DOCK - 0.25), (lx, ly, 0.5), 0, "Wood")
        along_x = lx >= ly
        L = lx if along_x else ly
        for k in range(int(L / 1.1)):
            t = (x0 if along_x else y0) + 0.55 + k * 1.1
            if along_x:
                B.box((t, (y0 + y1) / 2, Z_DOCK + 0.005), (0.08, ly - 0.15, 0.03), 0, "WoodDark")
            else:
                B.box(((x0 + x1) / 2, t, Z_DOCK + 0.005), (lx - 0.15, 0.08, 0.03), 0, "WoodDark")
        for k in range(int(L / posts) + 1):
            t = min(k * posts, L)
            for s in (0, 1):
                if along_x:
                    px_, py_ = x0 + t, (y0 + 0.25) if s == 0 else (y1 - 0.25)
                else:
                    px_, py_ = (x0 + 0.25) if s == 0 else (x1 - 0.25), y0 + t
                B.cyl((px_, py_, (Z_DOCK - 6.5) / 2), 0.28, Z_DOCK + 6.5, "WoodDark", 6)
        for px_, py_ in tall_piles:                                                    # mooring piles
            B.cyl((px_, py_, (Z_DOCK + 1.4 - 6.5) / 2), 0.32, Z_DOCK + 1.4 + 6.5, "WoodDark", 8)
            B.cyl((px_, py_, Z_DOCK + 1.45), 0.36, 0.1, "Bollard", 8)

    # ------------------------------------------------------------------ the dock across the canal mouth
    ys0, ys1 = 48.0, 52.0                                   # spine
    sx0, sx1 = 238.0, 279.0
    deck(sx0, ys0, sx1, ys1)
    fingers = (246.0, 256.0, 266.0)
    fy = 35.0
    for fx in fingers:
        deck(fx - 1.1, fy, fx + 1.1, ys0, tall_piles=[(fx - 1.35, fy + 0.4), (fx + 1.35, fy + 0.4)])
    for x in np.arange(sx0 + 3.0, sx1 - 1.0, 7.0):                                    # lanterns along the spine
        for y in (ys0 + 0.25, ys1 - 0.25):
            if any(abs(x - fx) < 1.6 for fx in fingers) and y < 50:
                continue
            lantern(x, y, Z_DOCK)
    for fx in fingers:
        lantern(fx, fy + 0.3, Z_DOCK)
        for y in np.arange(fy + 3.0, ys0, 4.5):                                       # cleats on the fingers
            for s in (-1, 1):
                B.box((fx + s * 0.95, y, Z_DOCK + 0.12), (0.2, 0.7, 0.24), 0, "Bollard")
    B.cyl((sx1 - 3.0, ys0 + 0.3, Z_DOCK + 0.9), 0.12, 1.8, "WoodDark", 6)            # lifebuoy posts
    lifebuoy(Vector((sx1 - 3.0, ys0 + 0.0, Z_DOCK + 1.3)), Vector((0, -1, 0)))
    B.cyl((fingers[0] - 0.8, fy + 1.2, Z_DOCK + 0.9), 0.12, 1.8, "WoodDark", 6)
    lifebuoy(Vector((fingers[0] - 1.05, fy + 1.2, Z_DOCK + 1.3)), Vector((-1, 0, 0)))
    for k_, fx in enumerate(fingers[:2]):                                             # runabouts in the slips
        speedboat(B, Vector((fx + 5.0, 41.5, 0)), Vector((0, -1, 0)), 1.0 - 0.06 * k_)
    boat(B, Vector((196.0, -10.0, 0)), Vector((0.96, 0.28, 0)).normalized(), 1.0, rng)   # yacht in the basin

    # ------------------------------------------------------------------ pergola deck at the park end of the dock
    px0, px1, py0, py1 = PERGOLA_RECT[0], PERGOLA_RECT[1], PERGOLA_RECT[2], PERGOLA_RECT[3]
    deck(px0, py0, px1, py1, posts=3.5)
    B.box(((px0 + px1) / 2, (py0 + py1) / 2, (Z_DOCK + Z_GRASS - 0.6) / 2),
          (px1 - px0, py1 - py0, Z_DOCK - Z_GRASS + 0.6), 0, "WoodDark")              # skirt down to the lawn
    zt = Z_DOCK + 4.4
    cols = [(x, y) for x in (px0 + 0.6, (px0 + px1) / 2, px1 - 0.6) for y in (py0 + 0.6, py1 - 0.6)]
    for x, y in cols:
        B.box((x, y, (Z_DOCK + zt) / 2), (0.45, 0.45, zt - Z_DOCK), 0, "WoodDark")
    for y in (py0 + 0.6, py1 - 0.6):                                                  # beams
        B.box(((px0 + px1) / 2, y, zt + 0.25), (px1 - px0 + 0.8, 0.4, 0.5), 0, "WoodDark")
    for x in np.arange(px0 - 0.2, px1 + 0.3, 0.9):                                    # rafters
        B.box((x, (py0 + py1) / 2, zt + 0.62), (0.22, py1 - py0 + 1.4, 0.26), 0, "Wood")
    for y in np.arange(py0 + 0.2, py1, 1.6):                                          # purlins on top
        B.box(((px0 + px1) / 2, y, zt + 0.85), (px1 - px0 + 0.6, 0.16, 0.16), 0, "WoodDark")
    for y in (py0 + 0.6, py1 - 0.6):                                                  # string lights
        for (xa, xb) in ((px0 + 0.6, (px0 + px1) / 2), ((px0 + px1) / 2, px1 - 0.6)):
            prev = None
            for i in range(11):
                f = i / 10
                c = Vector((xa + (xb - xa) * f, y, zt - 0.1 - 0.7 * 4 * f * (1 - f)))
                if prev is not None:
                    seg3(prev, c, 0.04, "LampPole")
                if 0 < i < 10:
                    B.box((c.x, c.y, c.z - 0.15), (0.2, 0.2, 0.24), 0, "LampLight")
                prev = c
    for x in (px0 + 4.5, px1 - 5.0):                                                  # picnic tables
        y = (py0 + py1) / 2
        B.box((x, y, Z_DOCK + 1.0), (3.6, 1.4, 0.14), 0, "Wood")
        for s in (-1, 1):
            B.box((x + s * 1.4, y, Z_DOCK + 0.5), (0.18, 1.1, 1.0), 0, "WoodDark")
            B.box((x, y + s * 1.35, Z_DOCK + 0.6), (3.6, 0.5, 0.1), 0, "Wood")
            B.box((x, y + s * 1.35, Z_DOCK + 0.3), (3.0, 0.12, 0.6), 0, "WoodDark")
    for (x, y, sz) in ((px1 - 1.2, py1 - 1.6, 1.0), (px1 - 2.4, py1 - 1.5, 0.8), (px1 - 1.3, py1 - 2.7, 0.7)):
        B.box((x, y, Z_DOCK + sz / 2), (sz, sz, sz), rng.uniform(0, 0.4), "Wood")        # crates
    for (x, y) in ((px0 + 1.4, py1 - 1.5), (px0 + 2.4, py1 - 1.3)):                     # barrels
        B.cyl((x, y, Z_DOCK + 0.65), 0.5, 1.3, "WoodDark", 10)
        for zz in (0.25, 1.05):
            B.cyl((x, y, Z_DOCK + zz), 0.53, 0.1, "Bollard", 10)
    lamp(px0 - 1.5, py0 - 1.5, MARINA_PAVE_Z)
    lamp(px1 + 1.5, py0 - 1.5, MARINA_PAVE_Z)

    # ------------------------------------------------------------------ quay (separate model) + benches and lamps on it
    runs, stairs = create_marina_seawall()
    create_marina_paving()
    landish = (GRASS | PLAZA | SIDEWALK | PARKING) & ~SAND
    seat_ok = landish & ~dilate(ROAD, 2) & ~dilate(SAND, 8)
    busy = {(ri, k) for ri, a, b in stairs for k in range(a - 3, b + 3)}
    nb = nl = 0
    for ri, run in enumerate(runs):
        acc = 6.0
        for k, (A, Bw, nW) in enumerate(run):
            acc += (Bw - A).length
            if acc < 15.0 or (ri, k) in busy:
                continue
            cw = (A + Bw) / 2
            pxq, pyq = to_px(cw.x, cw.y)
            if not (MARINA_BOX_PX[0] <= pxq <= MARINA_BOX_PX[2] and MARINA_BOX_PX[1] <= pyq <= MARINA_BOX_PX[3]):
                continue                                     # benches only along the marina quay
            r0 = NO_PALM_RECTS[0]
            if r0[0] - 3 <= cw.x <= r0[2] + 3 and r0[1] - 3 <= cw.y <= r0[3] + 3:
                continue
            sp = cw - nW * 2.6
            if not inside(seat_ok, *to_px(sp.x, sp.y)):
                continue
            acc = 0.0
            if (nb + nl) % 2 == 0:
                bench(Vector((sp.x, sp.y, MARINA_PAVE_Z)), nW)
                nb += 1
            else:
                lp = cw - nW * 1.5
                lamp(lp.x, lp.y, MARINA_PAVE_Z)
                nl += 1
    # rock fountain on the park crossing, ringed by benches
    fx_, fy_ = 175.0, 52.0
    zf = MARINA_PAVE_Z - 0.1
    B.cyl((fx_, fy_, zf + 0.1), 4.4, 0.25, "Coping", 24)
    B.cyl((fx_, fy_, zf + 0.5), 3.7, 0.9, "Planter", 24)
    for k in range(20):                                                          # coping ring on the rim
        a = math.tau * k / 20
        B.box((fx_ + 3.55 * math.cos(a), fy_ + 3.55 * math.sin(a), zf + 1.0), (1.2, 0.55, 0.14), a + math.pi / 2, "Coping")
    B.cyl((fx_, fy_, zf + 0.98), 3.3, 0.06, "Canal", 24)
    B.cyl((fx_, fy_, zf + 1.05), 1.6, 1.1, "Coping", 8)                               # plinth in the basin
    B.cyl((fx_, fy_, zf + 1.66), 1.8, 0.14, "Coping", 8)
    B.rock((fx_ - 1.3, fy_ + 1.0, zf + 0.95), 1.0, rng, "Boulder")
    B.rock((fx_ + 1.4, fy_ - 0.9, zf + 0.9), 0.85, rng, "Boulder")
    place_john_porc(fx_, fy_, zf + 1.73, math.radians(30))                           # statue instead of the rock
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        c = Vector((fx_ + 7.0 * math.cos(a), fy_ + 7.0 * math.sin(a), zf))
        bench(c, Vector((-math.cos(a), -math.sin(a), 0)))
        nb += 1
        B.rock((fx_ + 5.6 * math.cos(a + math.pi / 4), fy_ + 5.6 * math.sin(a + math.pi / 4), zf + 0.5), 0.9, rng,
               "Hedge")

    # ------------------------------------------------------------------ beach: lifeguard tower, parasols, boulders
    box_m = np.zeros(SAND.shape, bool)
    box_m[330:450, 860:1000] = True
    sand_in = erode(SAND, 3) & box_m & ~dilate(ROAD | SIDEWALK, 3)
    spots = greedy(sand_in, 16, random.Random(5))
    spots.sort(key=lambda p: p[1])
    gx, gy = direction_field(water & box_m, 12)
    placed = 0
    for x, y in spots:
        c = wpos(x, y, 0)
        f = wvec(gx[int(y), int(x)], gy[int(y), int(x)])                           # towards the water
        f = Vector((f.x, f.y, 0)).normalized()
        lat = Vector((-f.y, f.x, 0))
        z = hz(c.x, c.y)
        yaw = math.atan2(f.y, f.x)
        if placed == 0:                                                             # lifeguard tower
            for s1 in (-1, 1):
                for s2 in (-1, 1):
                    B.box(c + f * (s1 * 1.3) + lat * (s2 * 1.3) + Vector((0, 0, z + 1.6)), (0.28, 0.28, 3.4), yaw,
                          "WoodDark")
                seg3(c + f * (s1 * 1.3) + lat * 1.3 + Vector((0, 0, z + 0.4)),
                     c + f * (s1 * 1.3) - lat * 1.3 + Vector((0, 0, z + 2.8)), 0.16, "WoodDark")
            zp = z + 3.3
            B.box(c + Vector((0, 0, zp)), (3.4, 3.4, 0.25), yaw, "Wood")
            for s in (-1, 1):
                B.box(c + lat * (s * 1.55) + Vector((0, 0, zp + 1.2)), (3.2, 0.2, 2.2), yaw, "Wood")
            B.box(c - f * 1.55 + Vector((0, 0, zp + 1.2)), (0.2, 3.2, 2.2), yaw, "Wood")
            B.box(c + f * 1.6 + Vector((0, 0, zp + 0.6)), (0.15, 3.3, 0.15), yaw, "WoodDark")   # front rail
            res = bmesh.ops.create_cone(B.bm, cap_ends=True, cap_tris=False, segments=4, radius1=3.1,
                                        radius2=0.2, depth=1.3,
                                        matrix=Matrix.Translation(c + Vector((0, 0, zp + 2.95)))
                                        @ Matrix.Rotation(yaw + math.pi / 4, 4, "Z"))
            B._tag(res["verts"], "WoodDark")
            lifebuoy(c + f * 1.75 + Vector((0, 0, zp + 0.2)), f)
            for i in range(9):                                                      # stairs down the side
                t = i / 8
                B.box(c + lat * 2.1 + f * (1.0 - t * 4.0) + Vector((0, 0, zp - 0.1 - t * (zp - z - 0.2))),
                      (0.45, 1.1, 0.12), yaw, "Wood")
            for s in (-1, 1):
                seg3(c + lat * (2.1 + s * 0.55) + f * 1.0 + Vector((0, 0, zp + 0.9)),
                     c + lat * (2.1 + s * 0.55) - f * 3.0 + Vector((0, 0, z + 1.0)), 0.12, "WoodDark")
            for k, m_ in enumerate(("Surf1", "Surf2")):                             # surfboards leaning on it
                q = c - lat * 2.2 - f * (0.6 - k * 1.1)
                rot = Matrix.Rotation(yaw, 4, "Z") @ Matrix.Rotation(0.35, 4, "Y")
                boxm(Matrix.Translation(q + Vector((0, 0, z + 1.35))) @ rot @ Matrix.Diagonal((0.18, 0.9, 2.9, 1)), m_)
        elif placed <= 4:                                                           # parasol + two loungers
            B.cyl((c.x, c.y, z + 1.6), 0.07, 3.3, "LampPole", 6)
            for k_ in range(10):
                a, b = math.tau * k_ / 10, math.tau * (k_ + 1) / 10
                v = [B.bm.verts.new(Vector((c.x, c.y, z + 3.5))),
                     B.bm.verts.new(Vector((c.x + 2.2 * math.cos(a), c.y + 2.2 * math.sin(a), z + 2.75))),
                     B.bm.verts.new(Vector((c.x + 2.2 * math.cos(b), c.y + 2.2 * math.sin(b), z + 2.75)))]
                fc = B.bm.faces.new(v)
                fc.material_index = M.index("Umbrella" if k_ % 2 else "UmbrellaBlue")
                f2 = B.bm.faces.new([B.bm.verts.new(p.co - Vector((0, 0, 0.04))) for p in v[::-1]])
                f2.material_index = fc.material_index
            for s in (-1, 1):
                q = c + lat * (s * 1.2) - f * 0.4
                B.box(q + Vector((0, 0, z + 0.4)), (2.2, 0.85, 0.14), yaw, "Umbrella")
                B.box(q + Vector((0, 0, z + 0.52)), (1.6, 0.7, 0.1), yaw, "UmbrellaBlue")
                for sg in (-1, 1):
                    B.box(q + f * (sg * 0.9) + Vector((0, 0, z + 0.2)), (0.1, 0.8, 0.4), yaw, "Umbrella")
                rot = Matrix.Rotation(yaw, 4, "Z") @ Matrix.Rotation(-0.7, 4, "Y")
                boxm(Matrix.Translation(q - f * 1.2 + Vector((0, 0, z + 0.85))) @ rot @
                     Matrix.Diagonal((0.9, 0.8, 0.12, 1)), "UmbrellaBlue")
        else:                                                                       # shrub clumps
            for k in range(3):
                B.rock((c.x + rng.uniform(-1.5, 1.5), c.y + rng.uniform(-1.5, 1.5), z + 0.5), rng.uniform(0.7, 1.1),
                       rng, "Hedge")
        placed += 1
    out = B.finish("06")
    create_marina_boulders(hz)
    print("MARINA built: benches %d lamps %d beach spots %d objects %d" % (nb, nl, placed, len(out)))
    return out


MARINA_BOX_PX = (760, 338, 905, 445)      # pixel box of the whole marina (park shore, basin, beach, south channel)
MARINA_STAIRS = []                        # world points for stairs down to the water (removed at the user's request)


def marina_shore_lines(step=1.0):
    """Hard (non-sand) quay edges inside the marina as open world polylines that follow EXACTLY the outline of the
    Island_Base slab (same blurred field, same contour level, same simplification), resampled every `step` studs.
    Returns [(pts, ns)]: points and mitered unit normals pointing to the water."""
    x0, y0, x1, y1 = (0, 0, IW, IH)                       # the whole map: every hard edge on the water
    real_br = np.zeros(land.shape, bool)                   # CBR strips that only hug the shore are not bridges
    for rr, cc in components(CBR_MASK):
        comp = np.zeros(land.shape, bool)
        comp[rr, cc] = True
        ring = dilate(comp, 1) & ~comp
        if (ring & ground).sum() < 0.3 * max(ring.sum(), 1):
            real_br |= comp
    KO_PARTS = [dilate(real_br, 3), EXIT & ~dilate(ground, 2)]      # only real bridge decks and the exit causeways break the wall
    keep_open = KO_PARTS[0] | KO_PARTS[1]
    for nm_ in ("BR_BAND", "UNDER_BR", "EXIT_DECK"):              # bridges and their ramps stay open
        if isinstance(globals().get(nm_), np.ndarray):
            KO_PARTS.append(dilate(globals()[nm_], 1))
            keep_open |= KO_PARTS[-1]
    beach = SAND & dilate(erode(SAND, 2), 3)                      # real beaches; thin traced sand rims get the quay too
    hard = ground & ~dilate(beach, 1) & ~ROCK                      # beaches and wooden cliffs keep their edges
    wet = ~ground                                                   # everything that is not island counts as water
    lines = []
    for loop in contours(blur(ground, 1), 0.5):
        if len(loop) < 30:
            continue
        P = simplify(np.asarray(loop, float), 0.4)
        n_ = len(P)
        ok, whys = [], []
        for i in range(n_):
            a, b = P[i], P[(i + 1) % n_]
            m = (a + b) / 2
            d = b - a
            Ld = float(np.hypot(*d))
            good = x0 <= m[0] <= x1 and y0 <= m[1] <= y1 and Ld > 1e-3 and not inside(keep_open, *m)
            why = 1 if good else (([10 + k_ for k_, P_ in enumerate(KO_PARTS) if inside(P_, *m)] or [5])[0])
            if good:
                nrm = np.array([-d[1], d[0]]) / Ld
                wa, wb = inside(wet, *(m + nrm * 2.0)), inside(wet, *(m - nrm * 2.0))
                good = wa != wb and inside(hard, *(m - nrm * 2.0 if wa else m + nrm * 2.0))
                why = 1 if good else (3 if wa == wb else 4)
            ok.append(good)
            whys.append(why)
        for i in range(n_):                              # short gaps at rounded corners / canal ends: close them
            if ok[i] or not ok[i - 1]:
                continue
            j = 0
            while j < 4 and not ok[(i + j) % n_]:
                j += 1
            if 0 < j < 4 and ok[(i + j) % n_] and all(whys[(i + t) % n_] in (3, 4) for t in range(j)):
                for t in range(j):
                    ok[(i + t) % n_] = True
        if not any(ok):
            continue
        starts = [0] if all(ok) else [i for i in range(n_) if ok[i] and not ok[i - 1]]
        for s in starts:
            pts, i = [P[s]], s
            while ok[i % n_] and len(pts) <= n_:
                i += 1
                pts.append(P[i % n_])
            W = [wpos(p[0], p[1], 0) for p in pts]
            cum = [0.0]
            for p, q in zip(W, W[1:]):
                cum.append(cum[-1] + (q - p).length)
            if cum[-1] < 4.0:
                continue
            k = max(2, int(round(cum[-1] / step)))
            st, j = [], 0
            for t in np.linspace(0, cum[-1], k + 1):
                while j < len(cum) - 2 and cum[j + 1] < t:
                    j += 1
                f = (t - cum[j]) / max(cum[j + 1] - cum[j], 1e-6)
                st.append(W[j].lerp(W[j + 1], min(max(f, 0.0), 1.0)))
            for _ in range(2):                                   # light smoothing of the pixel steps
                st = [st[0]] + [(st[i - 1] + st[i] * 2 + st[i + 1]) / 4 for i in range(1, len(st) - 1)] + [st[-1]]
            sn = []
            votes = 0
            for A, B_ in zip(st, st[1:]):
                d = (B_ - A).normalized()
                n = Vector((-d.y, d.x, 0))
                votes += 1 if inside(wet, *to_px(*((A + B_) / 2 + n * 2.0).xy)) else -1
                sn.append(n)
            if votes < 0:
                sn = [-n for n in sn]
            ns = [sn[0]]
            for a_, b_ in zip(sn, sn[1:]):
                m = (a_ + b_).normalized()
                ns.append(m / max(0.55, m.dot(a_)))              # miter, clipped on sharp bends
            ns.append(sn[-1])
            lines.append((st, ns))
    return lines


def create_marina_seawall():
    """Separate model of the marina quay, after the close-up reference. Everything is extruded as ONE continuous
    profile along each shore line (no loose boxes, no gaps at bends): a thick coping with a rounded nose, a wall
    of large cream tiles with dark joints, a darker wet course into the water, a black railing with continuous
    rails, and stone stairs down to the water with wooden posts and a handrail."""
    B = Builder("Quay_Seawall", ["QuayTile", "QuayJoint", "QuayWet", "Coping", "LampPole", "WoodDark", "Wood"])
    MI = {m: i for i, m in enumerate(B.mats)}
    zc = Z_WALK + 0.08                                   # coping top
    zu = zc - 0.34                                       # coping underside = top of the tiled face
    FACE = 0.32                                          # wall face, outside the island slab edge

    def extrude(pts, ns, prof, mats, cap="Coping"):
        rings = [[B.bm.verts.new(Vector((p.x + n.x * o, p.y + n.y * o, z))) for (o, z) in prof] for p, n in zip(pts, ns)]
        for r0, r1 in zip(rings, rings[1:]):
            for i in range(len(prof)):
                f = B.bm.faces.new((r0[i], r1[i], r1[(i + 1) % len(prof)], r0[(i + 1) % len(prof)]))
                f.material_index = MI[mats[i]]
        for r in (rings[0], rings[-1][::-1]):
            B.bm.faces.new(r).material_index = MI[cap]

    wall_prof = [(-1.9, TERRAIN_Z - 0.5), (-1.9, MARINA_PAVE_Z + 0.01), (-1.0, MARINA_PAVE_Z + 0.01), (-1.0, zc),
                 (FACE - 0.17, zc), (FACE + 0.04, zc - 0.05), (FACE + 0.15, zc - 0.17), (FACE + 0.04, zc - 0.29),
                 (FACE, zu), (FACE, 0.25), (FACE, -2.8), (-1.9, -2.8)]
    wall_mats = ["Coping", "Coping", "Coping", "Coping", "Coping", "Coping", "Coping", "Coping",
                 "QuayTile", "QuayWet", "Coping", "Coping"]

    def sub(pts, ns, keep):
        """Split a line into the runs of consecutive kept vertices."""
        out, cur = [], []
        for p, n, k in zip(pts, ns, keep):
            if k:
                cur.append((p, n))
            elif cur:
                out.append(cur)
                cur = []
        if cur:
            out.append(cur)
        return [([p for p, _ in c], [n for _, n in c]) for c in out if len(c) >= 2]

    global ROAD_NEAR
    ROAD_NEAR = dilate(ROAD, 2) | dilate(PORT, 2) | dilate(DOCK | PIER, 2)   # guardrail / cargo quay / dock access: no railing
    lines = marina_shore_lines()

    def near_deck(p, pad):
        return any(a - pad <= p.x <= c + pad and b - pad <= p.y <= d + pad for a, b, c, d in CLUB_DECKS)
    cut = []
    for pts, ns in lines:                                  # the club boardwalk IS the edge there: no wall under it
        for rp, rn in sub(pts, ns, [not near_deck(p, 1.5) for p in pts]):
            if sum((q - p).length for p, q in zip(rp, rp[1:])) >= 4.0:
                cut.append((rp, rn))
    lines = cut
    runs, stairs = [], []
    for li, (pts, ns) in enumerate(lines):
        extrude(pts, ns, wall_prof, wall_mats)
        for zj in (0.98,):                                                       # horizontal tile joint
            extrude(pts, ns, [(FACE - 0.02, zj - 0.035), (FACE + 0.035, zj - 0.035), (FACE + 0.035, zj + 0.035),
                              (FACE - 0.02, zj + 0.035)], ["QuayJoint"] * 4, "QuayJoint")
        cum = [0.0]
        for p, q in zip(pts, pts[1:]):
            cum.append(cum[-1] + (q - p).length)
        for s in np.arange(0.8, cum[-1] - 0.3, 1.6):                             # vertical tile joints
            j = min(int(np.searchsorted(cum, s)), len(pts) - 1)
            j = max(j, 1)
            f = (s - cum[j - 1]) / max(cum[j] - cum[j - 1], 1e-6)
            p = pts[j - 1].lerp(pts[j], f)
            n = ns[j - 1].lerp(ns[j], f).normalized()
            yaw = math.atan2(n.x, -n.y)
            B.box(p + n * (FACE + 0.01) + Vector((0, 0, (zu - 0.6) / 2)), (0.07, 0.06, zu + 0.6), yaw, "QuayJoint")
        # stairs: picked by the closest vertex to each requested point
        open_v = [False] * len(pts)
        for sx, sy in MARINA_STAIRS:
            dists = [(p - Vector((sx, sy, 0))).length for p in pts]
            k = int(np.argmin(dists))
            if dists[k] > 8 or cum[-1] < 12:
                continue
            s0 = min(max(cum[k] - 2.8, 1.0), cum[-1] - 6.8)
            s1 = s0 + 5.6
            stairs.append((li, s0, s1))
            for v in range(len(pts)):
                if s0 - 0.6 <= cum[v] <= s1 + 0.4:
                    open_v[v] = True
        for v, p in enumerate(pts):
            if 233.0 <= p.x <= 242.0 and 46.5 <= p.y <= 53.5:                    # dock entrance stays open
                open_v[v] = True
        # railing: continuous rails, posts every 2.4 studs, on the coping
        road_side = [inside(ROAD_NEAR, *to_px(*(p - n * 1.6).xy)) or near_deck(p, 3.5)       # guardrail / boardwalk
                     for p, n in zip(pts, ns)]
        for rp, rn in sub(pts, ns, [not (o or r_) for o, r_ in zip(open_v, road_side)]):
            for zr in (zc + 1.05, zc + 0.55):
                extrude(rp, rn, [(-0.6, zr - 0.05), (-0.5, zr - 0.05), (-0.5, zr + 0.05), (-0.6, zr + 0.05)],
                        ["LampPole"] * 4, "LampPole")
            acc = 99.0
            for i in range(len(rp)):
                acc += (rp[i] - rp[i - 1]).length if i else 0.0
                if acc >= 2.4 or i == len(rp) - 1:
                    acc = 0.0
                    B.box(rp[i] + rn[i] * -0.55 + Vector((0, 0, zc + 0.56)), (0.13, 0.13, 1.12), 0, "LampPole")
        # pieces for the benches / lamps placed by create_marina_zone
        run = []
        for i in range(len(pts) - 1):
            run.append((pts[i], pts[i + 1], (ns[i] + ns[i + 1]).normalized()))
        runs.append(run)

    def at_arc(pts, cum, s):
        j = max(1, min(int(np.searchsorted(cum, s)), len(pts) - 1))
        f = (s - cum[j - 1]) / max(cum[j] - cum[j - 1], 1e-6)
        p = pts[j - 1].lerp(pts[j], min(max(f, 0), 1))
        t = (pts[j] - pts[j - 1]).normalized()
        return p, t

    stair_pieces = []
    for li, s0, s1 in stairs:                                                     # stone stairs down to the water
        pts, ns = lines[li]
        cum = [0.0]
        for p, q in zip(pts, pts[1:]):
            cum.append(cum[-1] + (q - p).length)
        _, t0 = at_arc(pts, cum, (s0 + s1) / 2)
        n = Vector((-t0.y, t0.x, 0))
        mid = at_arc(pts, cum, (s0 + s1) / 2)[0]
        if not inside(water, *to_px(*(mid + n * 2.5).xy)):
            n = -n
        steps, land_len = 7, 1.6
        z_top, z_low = zc - 0.12, 0.25
        run_len = (s1 - s0 - land_len) / steps
        for i in range(steps + 1):
            a = s0 + run_len * i
            ln = run_len if i < steps else land_len
            p, t = at_arc(pts, cum, a + ln / 2)
            z = z_top - (i + 1) * (z_top - z_low) / (steps + 1) if i < steps else z_low
            yaw = math.atan2(t.y, t.x)
            B.box(p + n * (FACE + 1.0) + Vector((0, 0, (z - 2.8) / 2)), (ln + 0.03, 2.0, z + 2.8), yaw, "Coping")
            B.box(p + n * (FACE + 1.0) + Vector((0, 0, z + 0.005)), (ln - 0.06, 1.9, 0.02), yaw, "QuayTile")
        tops = []
        for f in (0.08, 0.5, 0.92):                                               # wooden posts on the water side
            p, t = at_arc(pts, cum, s0 + (s1 - s0) * f)
            zt = z_top - f * (z_top - z_low) + 1.35
            q = p + n * (FACE + 2.15)
            B.box(q + Vector((0, 0, (zt - 2.8) / 2)), (0.34, 0.34, zt + 2.8), math.atan2(t.y, t.x), "WoodDark")
            B.box(q + Vector((0, 0, zt + 0.08)), (0.42, 0.42, 0.16), math.atan2(t.y, t.x), "LampPole")
            tops.append(q + Vector((0, 0, zt - 0.15)))
        for a_, b_ in zip(tops, tops[1:]):                                        # handrail
            v = b_ - a_
            rot = v.normalized().to_track_quat("Z", "Y").to_matrix().to_4x4()
            res = bmesh.ops.create_cone(B.bm, cap_ends=True, cap_tris=False, segments=6, radius1=0.09, radius2=0.09,
                                        depth=v.length, matrix=Matrix.Translation((a_ + b_) / 2) @ rot)
            B._tag(res["verts"], "Wood")
        k0 = max(0, int(np.searchsorted(cum, s0)) - 1)
        k1 = min(len(runs[li]) - 1, int(np.searchsorted(cum, s1)))
        stair_pieces.append((li, k0, k1))
    B.finish("06")
    print("SEAWALL built: lines %d length %.0f stairs %d" % (len(lines), sum(
        sum((q - p).length for p, q in zip(l[0], l[0][1:])) for l in lines), len(stairs)))
    return runs, stair_pieces


def place_john_porc(x, y, z, yaw, voxel=0.1):
    """The John Porc statue comes from its own model file (blender/personaje/john_porc.py)."""
    import importlib.util
    here = project_dir()
    cands = [os.path.join(here, p, "john_porc.py") for p in (os.path.join("..", "personaje"), "personaje",
                                                              os.path.join("blender", "personaje"))]
    path = next((os.path.normpath(p) for p in cands if os.path.exists(p)), None)
    if not path:
        print("JOHN_PORC model file not found near", here)
        return []
    spec = importlib.util.spec_from_file_location("john_porc", path)
    jp = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(jp)
    PALETTE.update(jp.JP_PALETTE)
    o = jp.john_porc_object("Statue_JohnPorc", voxel, mat)
    o.location = (x, y, z)
    o.rotation_euler = (0, 0, yaw)
    COLL["06"].objects.link(o)
    finalize(o)
    return split_for_roblox(o)


MARINA_PAVE_Z = TERRAIN_Z + 0.22          # top of the marina paving (a low step above the lawn)
PERGOLA_RECT = (213.0, 233.0, 48.0, 59.0)  # world x0, x1, y0, y1 of the pergola deck, square on the plaza
_MPAVE = None
_MPAVE_D = None


def marina_paving_mask():
    """Paving layout of the marina park (px mask), laid out square to the pergola: a stone promenade along the
    quay, a rectangular plaza holding the pergola and meeting the dock, a round plaza around the John Porc
    fountain, and two straight paths crossing at the fountain (east one runs straight into the pergola plaza)."""
    global _MPAVE
    if _MPAVE is not None:
        return _MPAVE
    x0, y0, x1, y1 = MARINA_BOX_PX
    yy, xx = np.mgrid[y0:y1, x0:x1]
    WX, WY = (xx - CENTER[0]) * SC, -(yy - CENTER[1]) * SC

    def seg(ax, ay, bx, by, w):
        dx, dy = bx - ax, by - ay
        t = np.clip(((WX - ax) * dx + (WY - ay) * dy) / (dx * dx + dy * dy), 0, 1)
        return np.hypot(WX - ax - t * dx, WY - ay - t * dy) <= w / 2

    m = seg(126, 52, 212, 52, 3.4) | seg(175, 12, 175, 66, 3.4)                     # cross paths
    m |= np.hypot(WX - 175, WY - 52) <= 8.6                                         # fountain plaza
    px_ = PERGOLA_RECT
    m |= (WX >= px_[0] - 4) & (WX <= 240) & (WY >= px_[2] - 3.5) & (WY <= px_[3] + 3)  # pergola plaza
    full = np.zeros(land.shape, bool)
    full[y0:y1, x0:x1] = m
    region = np.zeros(land.shape, bool)
    region[y0:y1, x0:x1] = WX < 240
    ok = ground & ~SAND & ~dilate(SAND, 4) & ~ROAD & ~PARKING & ~DOCK & ~PIER & region
    prom = dilate(water, 3) & ~water                                                # promenade along the quay
    _MPAVE = (full | prom) & ok & ~dilate(water, 1)        # the quay profile covers the last 1.9 studs
    return _MPAVE


def marina_pave_dilated():
    global _MPAVE_D
    if _MPAVE_D is None:
        _MPAVE_D = dilate(marina_paving_mask(), 2)
    return _MPAVE_D


def create_marina_paving():
    """Separate model: stone paving with a tile grid, curbs to the lawn and low box hedges along the paths."""
    MP = marina_paving_mask()
    split_for_roblox(slab("Marina_Paving", MP, MARINA_PAVE_Z, TERRAIN_Z - 0.3, "Paving", "06", tol=0.3, min_area=4,
                          smooth=0))
    x0, y0, x1, y1 = MARINA_BOX_PX
    box_ = np.zeros(land.shape, bool)
    box_[y0:y1, x0:x1] = True
    hedge = dilate(MP, 1) & ~MP & GRASS & box_ & ~dilate(water, 5)     # never on the quay side
    keep_gap = np.zeros(land.shape, bool)                       # openings in the hedges onto the lawns
    for wx, wy in ((150, 52), (200, 52), (175, 36), (140, 20), (205, 22), (160, 20)):
        px, py = to_px(wx, wy)
        keep_gap[int(py) - 3:int(py) + 4, int(px) - 3:int(px) + 4] = True
    hedge &= ~keep_gap
    split_for_roblox(slab("Marina_Hedges", hedge, TERRAIN_Z + 0.95, TERRAIN_Z - 0.1, "Hedge", "06", tol=0.35, smooth=0, ss=3,
                          min_area=3))
    B = Builder("Marina_Paving_Joints", ["PavingJoint"])
    wx0, wy1 = to_world(x0, y0)
    wx1, wy0 = to_world(x1, y1)
    for axis in (0, 1):
        lines = np.arange(math.floor(wx0 / 2.0) * 2.0, wx1, 2.0) if axis == 0 else np.arange(math.floor(wy0 / 2.0) * 2.0, wy1, 2.0)
        lo, hi = (wy0, wy1) if axis == 0 else (wx0, wx1)
        for g in lines:
            start = None
            for t in np.arange(lo, hi + 0.5, 0.5):
                x, y = (g, t) if axis == 0 else (t, g)
                on = inside(MP, *to_px(x, y)) and inside(MP, *to_px(*((x + 0.6, y) if axis else (x, y + 0.6))))
                if on and start is None:
                    start = t
                if (not on or t >= hi) and start is not None:
                    if t - start > 0.8:
                        c = ((g, (start + t) / 2) if axis == 0 else ((start + t) / 2, g))
                        size = (0.07, t - start, 0.02) if axis == 0 else (t - start, 0.07, 0.02)
                        B.box((c[0], c[1], MARINA_PAVE_Z + 0.006), size, 0, "PavingJoint")
                    start = None
    B.finish("06")
    print("PAVING built: cells %d hedge cells %d" % (int(MP.sum()), int(hedge.sum())))


def create_marina_boulders(hz):
    """Separate model: grey boulders placed on purpose, never floating: a low rock breakwater on the thin sand
    spit in the basin, and clusters where the beach meets the water or the quay. Every rock is seated with its
    base under the sand / water line."""
    rng = random.Random(31)
    B = Builder("Marina_Boulders", ["Boulder", "BoulderDark"])
    x0, y0, x1, y1 = MARINA_BOX_PX
    box_ = np.zeros(land.shape, bool)
    box_[y0:y1, x0:x1] = True
    spit = SAND & box_ & ~dilate(erode(SAND, 2), 2)          # sand thinner than ~5 px: the spit in the basin
    spit_comp = np.zeros(land.shape, bool)
    for rr, cc in components(spit, 6):
        if len(rr) < 300:
            spit_comp[rr, cc] = True
    n_spit = 0
    beach = SAND & box_ & ~spit_comp
    edge = beach & dilate(water, 2)
    centers = greedy(edge, 13, random.Random(9))
    n_cl = 0
    for x, y in centers[:7]:
        c0 = wpos(x, y, 0)
        gx, gy = 0.0, 0.0
        for dx in (-3, 0, 3):
            for dy in (-3, 0, 3):
                if inside(water, x + dx, y + dy):
                    gx, gy = gx + dx, gy + dy
        f = wvec(gx, gy) if (gx or gy) else Vector((1, 0, 0))
        f = Vector((f.x, f.y, 0)).normalized()
        for k in range(rng.randint(3, 5)):
            p = c0 + f * rng.uniform(-0.8, 1.8) + Vector((-f.y, f.x, 0)) * rng.uniform(-2.2, 2.2)
            r = rng.uniform(0.8, 1.9) if k else rng.uniform(1.6, 2.2)
            zb = min(hz(p.x, p.y), 0.4)
            B.rock((p.x, p.y, zb - 0.25 + r * 0.45), r, rng, rng.choice(["Boulder", "Boulder", "BoulderDark"]))
        n_cl += 1
    B.finish("06")
    print("BOULDERS built: clusters %d" % n_cl)


CLUB_ZONE = None
CLUB_PALMS = []
CLUB_DECKS = []

# ------------------------------------------------------------------------------------- build
create_water()
HEIGHTS = create_island_base()
create_roads()
create_guardrails()
create_bridges()
create_docks(HEIGHTS)
create_lots()
create_club_zone()
scatter_palms(HEIGHTS)
for flag, phase in ((RUN_TERRAIN, detail_terrain), (RUN_ROADS, detail_roads), (RUN_PORT, detail_port)):
    if flag:
        phase(HEIGHTS)
create_marina_zone(HEIGHTS)
organize_road_network()
check_meshes()
print("OBJECTS", len(bpy.data.objects), "TRIS", sum(sum(len(p.vertices) - 2 for p in o.data.polygons)
                                                 for o in bpy.data.objects if o.type == "MESH"))


# ----------------------------------------------------------------------------- preview renders
def preview():
    sc = SCENE
    world = bpy.data.worlds.new("Sky")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.6, 0.78, 1.0, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.5
    sc.world = world
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy = 4.0
    sun.data.angle = math.radians(2)
    sun.rotation_euler = (math.radians(35), math.radians(8), math.radians(-30))
    sc.collection.objects.link(sun)
    MATS["Ocean"].node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = 0.55
    MATS["Canal"].node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = 0.0
    sc.render.engine = "CYCLES"
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        prefs.compute_device_type = "OPTIX"
        prefs.get_devices()
        for d in prefs.devices:
            d.use = True
        sc.cycles.device = "GPU"
    except Exception as e:
        print("GPU", e)
    sc.cycles.samples = 64 if "hd" in ARGV else 24
    sc.cycles.use_denoising = True
    sc.view_settings.view_transform = "Standard"

    def shot(fn, cam, rx, ry):
        sc.camera = cam
        sc.render.resolution_x, sc.render.resolution_y = rx, ry
        sc.render.filepath = os.path.join(HERE, fn)
        bpy.ops.render.render(write_still=True)
        print("SHOT", sc.render.filepath)
    top = bpy.data.objects.new("CamTop", bpy.data.cameras.new("CamTop"))
    top.data.type = "ORTHO"
    top.data.ortho_scale = IW * SC
    top.data.clip_end = 5000
    cx, cy = to_world(IW / 2 - 0.5, IH / 2 - 0.5)
    top.location = (cx, cy, 400)
    sc.collection.objects.link(top)
    shot("harta_3d_sus.png", top, IW, IH)
    cam = bpy.data.objects.new("Cam3D", bpy.data.cameras.new("Cam3D"))
    cam.data.lens = 28
    cam.data.clip_end = 6000
    cam.location = (260, -980, 560)
    cam.rotation_euler = (Vector((20, -40, 0)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(cam)
    shot("harta_3d.png", cam, 1600, 900)
    cam2 = bpy.data.objects.new("CamClose", bpy.data.cameras.new("CamClose"))
    cam2.data.lens = 26
    cam2.data.clip_end = 6000
    cam2.location = (330, -260, 95)
    cam2.rotation_euler = (Vector((120, 40, 0)) - cam2.location).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(cam2)
    shot("harta_3d_aproape.png", cam2, 1600, 900)
    if PORT.any():                                         # close-up on the container port
        pr_, pc_ = np.nonzero(PORT)
        tx, ty = to_world(pc_.mean(), pr_.mean())
        cam3 = bpy.data.objects.new("CamPort", bpy.data.cameras.new("CamPort"))
        cam3.data.lens = 24
        cam3.data.clip_end = 6000
        cam3.location = (tx + 110, ty - 150, 85)
        cam3.rotation_euler = (Vector((tx, ty, 0)) - cam3.location).to_track_quat("-Z", "Y").to_euler()
        sc.collection.objects.link(cam3)
        shot("harta_3d_port.png", cam3, 1600, 900)


if "render" in ARGV:
    preview()
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "skibidi_springs_baza.blend"))
if "fbx" in ARGV:
    bpy.ops.export_scene.fbx(filepath=os.path.join(HERE, "skibidi_springs_baza.fbx"), object_types={"MESH"},
                             apply_unit_scale=True, apply_scale_options="FBX_SCALE_ALL", axis_forward="-Z", axis_up="Y",
                             mesh_smooth_type="FACE", use_mesh_modifiers=True)
    print("FBX", os.path.join(HERE, "skibidi_springs_baza.fbx"))
