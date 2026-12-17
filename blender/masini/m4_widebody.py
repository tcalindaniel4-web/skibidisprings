"""M4 G82 widebody, built from the owner's references (blender/masini/ref/).

Run:  blender --background --python blender/masini/m4_widebody.py -- [stage=N] [render] [views=a,b] [fbx]
  stage 2 base body · 3 + widebody kit · 4 + wheels · 5 + final materials (default 5)
  render  -> preview/m4_s<stage>_<view>.png  (+ preview/m4_s<stage>_side_overlay.png)
  fbx     -> blender/masini/m4_widebody.fbx (+ _light.fbx), .blend saved next to it

Car frame: 1 unit = 1 m, X forward (+X = nose), Y left, Z up, ground Z = 0,
X = 0 halfway between the axles. The model is built as the left half (+Y) and mirrored.
Profile numbers come from m4_profile.json (traced from the side drawing by m4_trace.py).
"""
import bpy, bmesh, json, math, os, sys
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
PREVIEW = os.path.join(ROOT, "preview")
PROF = json.load(open(os.path.join(HERE, "m4_profile.json")))
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OPT = dict(a.split("=", 1) for a in ARGS if "=" in a)
STAGE = int(OPT.get("stage", 5))
DO_RENDER = "render" in ARGS
DO_FBX = "fbx" in ARGS

# ---------------------------------------------------------------- dimensions
TYRE_R = 0.328                      # traced tyre radius (0.655 m tyre)
WHEELS = {"FL": (PROF["wheels"][0][0], +1), "FR": (PROF["wheels"][0][0], -1),
          "RL": (PROF["wheels"][1][0], +1), "RR": (PROF["wheels"][1][0], -1)}
ARCH_C = {"F": (PROF["wheels"][0][0], PROF["wheels"][0][1]), "R": (PROF["wheels"][1][0], PROF["wheels"][1][1])}
ARCH_R = PROF["arch_r"]             # 0.39 m arch opening (traced)
ARCH_RS = {"F": ARCH_R + 0.01, "R": ARCH_R}  # front 1 cm larger: room for the tyre at 30 deg steer
WB_SIDE = 0.925                     # body half width along the doors
WB_ARCH = 1.0035                    # 1.887/2 + 0.06 widebody at the arches
X_FRONT, X_REAR = PROF["front_face_x"], PROF["rear_face_x"]
TRACK_OUT = WB_ARCH - 0.035         # outer face of the tyres
TYRE_W = 0.30


def lerp(a, b, t):
	return a + (b - a) * t


def smoothstep(t):
	t = min(max(t, 0.0), 1.0)
	return t * t * (3 - 2 * t)


def table(points, smooth=0):
	pts = sorted(points)
	xs = np.array([p[0] for p in pts]); zs = np.array([p[1] for p in pts])
	if smooth:
		k = np.ones(2 * smooth + 1) / (2 * smooth + 1)
		zs = np.convolve(np.pad(zs, smooth, mode="edge"), k, mode="valid")
	return lambda x: float(np.interp(x, xs, zs))


# the roof fin is its own part: drop its bump from the traced roof line
z_top = table([p for p in PROF["top"] if not (-1.08 < p[0] < -0.78)], smooth=2)
z_shoulder = table(PROF["shoulder"])
z_belt = table(PROF["belt"])
z_bottom_base = table([(-2.5, 0.31), (-1.92, 0.30), (-1.80, 0.19), (1.80, 0.19), (1.92, 0.225), (2.5, 0.225)])


def plateau(d, inner, outer):
	d = abs(d)
	if d <= inner:
		return 1.0
	if d >= outer:
		return 0.0
	return 0.5 * (1 + math.cos(math.pi * (d - inner) / (outer - inner)))


def half_width(x):
	f = plateau(x - ARCH_C["F"][0], 0.30, 0.66)
	r = plateau(x - ARCH_C["R"][0], 0.34, 0.74)
	return WB_SIDE + (WB_ARCH - WB_SIDE) * max(f, r)


def z_bottom(x):
	z = z_bottom_base(x)
	for key, (cx, cz) in ARCH_C.items():
		d, R = x - cx, ARCH_RS[key]
		if abs(d) < R:
			z = max(z, cz + math.sqrt(R * R - d * d))
	return z


WS_BASE_X = PROF["windscreen_base"][0]
DECK_X = PROF["deck_front"][0]


def cabin(x):
	"""1 where the greenhouse (glass + roof) sits on the body, 0 over the bonnet and boot."""
	return smoothstep((WS_BASE_X + 0.25 - x) / 0.25) * smoothstep((x - DECK_X + 0.22) / 0.22)


def nose_pull(x, y):
	"""Plan-view rounding of the nose and tail corners (how far a point at |y| sits back)."""
	a = abs(y)
	front = 0.30 * smoothstep((x - 1.70) / (X_FRONT - 1.70)) * (a / 1.0) ** 2.5
	rear = 0.20 * smoothstep((-1.86 - x) / (-1.86 - X_REAR)) * (a / 1.0) ** 2.6
	return -front + rear


def chaikin(pts, tags, it=1):
	for _ in range(it):
		out, ot = [pts[0]], [tags[0]]
		for i in range(len(pts) - 1):
			p, q = np.array(pts[i]), np.array(pts[i + 1])
			out += [tuple(0.75 * p + 0.25 * q), tuple(0.25 * p + 0.75 * q)]
			ot += [tags[i], tags[i]]
		out.append(pts[-1]); ot.append(tags[-1])
		pts, tags = out, ot
	return pts, tags


def section_half(x):
	"""Control points (y, z) of the left half section at x, bottom centre to top centre."""
	zt = z_top(x)
	zs = min(z_shoulder(x), zt - 0.06)
	zb = z_bottom(x)
	w = half_width(x)
	c = cabin(x)
	zu1 = max(min(z_belt(x) + 0.01, zt - 0.03), zs + 0.02)
	h = zt - zu1
	zl = max(0.42, zb + 0.035)
	zm = max(zs - 0.10, zl + 0.02)
	pts = [(0, zb), (0.55 * w, zb), (0.90 * w, zb + 0.004), (0.975 * w, zb + 0.035), (w, zl), (0.997 * w, zm),
	       (0.978 * w, zs - 0.012), (0.945 * w, zs + 0.012),
	       (lerp(0.885 * w, 0.86 * WB_SIDE, c), zu1), (lerp(0.74 * w, 0.63, c), zu1 + 0.78 * h),
	       (lerp(0.42 * w, 0.43, c), zu1 + 0.955 * h), (0, zt)]
	tags = list(range(len(pts)))
	return chaikin(pts, tags, 1)


# ---------------------------------------------------------------- scene & materials
def reset():
	bpy.ops.wm.read_factory_settings(use_empty=True)
	sc = bpy.context.scene
	sc.unit_settings.system = "METRIC"
	return sc


MATS = {}


def mat(name, rgb, metal=0.0, rough=0.5, coat=0.0, emit=None, emit_k=0.0):
	m = bpy.data.materials.new(name)
	m.use_nodes = True
	b = m.node_tree.nodes["Principled BSDF"]
	b.inputs["Base Color"].default_value = (*rgb, 1)
	b.inputs["Metallic"].default_value = metal
	b.inputs["Roughness"].default_value = rough
	if coat:
		b.inputs["Coat Weight"].default_value = coat
		b.inputs["Coat Roughness"].default_value = 0.05
	if emit:
		b.inputs["Emission Color"].default_value = (*emit, 1)
		b.inputs["Emission Strength"].default_value = emit_k
	m.diffuse_color = (*rgb, 1)
	MATS[name] = m
	return m


def srgb(hexstr):
	v = [int(hexstr[i:i + 2], 16) / 255 for i in (0, 2, 4)]
	return tuple(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in v)


def make_materials():
	mat("Paint", srgb("8E4FC9"), metal=0.3, rough=0.45, coat=0.35)
	mat("Under", srgb("101113"), rough=0.9)
	mat("Trim", srgb("17181A"), rough=0.55)
	mat("Glass", srgb("0A0D12"), metal=0.0, rough=0.35)
	mat("Grille", srgb("0B0B0C"), rough=0.6)
	mat("LightHousing", srgb("121416"), metal=0.6, rough=0.2)
	mat("LED", (1, 1, 1), emit=(0.85, 0.92, 1.0), emit_k=6.0)
	mat("TailRed", srgb("8E0B0B"), rough=0.2, emit=(1.0, 0.05, 0.03), emit_k=2.5)
	mat("Carbon", srgb("141517"), metal=0.05, rough=0.7)
	mat("Tyre", srgb("16181B"), rough=0.85)
	mat("Rim", srgb("1F2126"), metal=0.6, rough=0.35)
	mat("Bronze", srgb("3D382B"), metal=0.8, rough=0.35)
	mat("Caliper", srgb("C89B32"), metal=0.3, rough=0.4)
	mat("Disc", srgb("4A4C50"), metal=0.9, rough=0.4)
	mat("Chrome", srgb("8C8F94"), metal=1.0, rough=0.15)
	mat("Ground", srgb("151615"), rough=1.0)


COLL = None


def new_obj(name, verts, faces, mats, mat_idx=None, smooth=True, sharp_deg=38, parent=None):
	me = bpy.data.meshes.new(name)
	me.from_pydata([tuple(v) for v in verts], [], [tuple(f) for f in faces])
	me.validate(clean_customdata=False)
	for m in mats:
		me.materials.append(MATS[m])
	if mat_idx is not None:
		me.polygons.foreach_set("material_index", mat_idx)
	ob = bpy.data.objects.new(name, me)
	COLL.objects.link(ob)
	bm = bmesh.new(); bm.from_mesh(me)
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	bm.to_mesh(me); bm.free()
	if smooth:
		me.shade_smooth()
		me.set_sharp_from_angle(angle=math.radians(sharp_deg))
	if parent:
		ob.parent = parent
	return ob


def mirror_y(verts, faces):
	"""Left half -> both halves (mirrored copy with flipped winding)."""
	n = len(verts)
	v2 = list(verts) + [(x, -y, z) for (x, y, z) in verts]
	f2 = list(faces) + [tuple(i + n for i in reversed(f)) for f in faces]
	return v2, f2


# ---------------------------------------------------------------- body
def x_samples():
	xs = list(np.arange(X_REAR, X_FRONT, 0.04)) + [X_FRONT]
	for key, (cx, _) in ARCH_C.items():
		R = ARCH_RS[key]
		xs = [x for x in xs if abs(x - cx) > R + 0.01]
		xs += [cx + R * math.cos(a) for a in np.radians(np.arange(0, 180.1, 6))]
		xs += [cx - R - 0.003, cx + R + 0.003, cx - R - 0.03, cx + R + 0.03]
	xs = sorted(set(round(x, 5) for x in xs))
	out = [xs[0]]
	for x in xs[1:]:
		if x - out[-1] > 0.002:
			out.append(x)
	return out


def build_body():
	xs = x_samples()
	rings, tags = [], None
	for x in xs:
		half, tg = section_half(x)
		tags = tg
		ring = [(x, y, z) for (y, z) in half] + [(x, -y, z) for (y, z) in reversed(half[1:-1])]
		rings.append(ring)
	n = len(rings[0])
	half_n = len(half)

	def ring_tag(j):
		return tags[j] if j < half_n else tags[n - j]

	# closing caps: shrink the end section toward its middle
	def cap(ring, dirn, k):
		zs_ = [p[2] for p in ring]
		zc = 0.5 * (min(zs_) + max(zs_))
		out = []
		for s, dx in k:
			out.append([(p[0] + dirn * dx, p[1] * s, zc + (p[2] - zc) * s) for p in ring])
		return out

	front = cap(rings[-1], +1, [(0.96, 0.006), (0.85, 0.013), (0.62, 0.018), (0.32, 0.021)])
	rear = cap(rings[0], -1, [(0.96, 0.006), (0.85, 0.012), (0.62, 0.016), (0.32, 0.018)])
	all_rings = list(reversed(rear)) + rings + front
	verts, faces, mi = [], [], []
	for r in all_rings:
		for (x, y, z) in r:
			verts.append((x + nose_pull(x, y), y, z))
	R = len(all_rings)
	for i in range(R - 1):
		for j in range(n):
			a, b = i * n + j, i * n + (j + 1) % n
			c_, d = (i + 1) * n + (j + 1) % n, (i + 1) * n + j
			faces.append((a, b, c_, d))
			t = ring_tag(j)
			mi.append(1 if t <= 1 else 0)  # underside -> Under
	# end fans
	for ri, sign in ((0, -1), (R - 1, +1)):
		cx_ = sum(verts[ri * n + j][0] for j in range(n)) / n + sign * 0.002
		cz_ = sum(verts[ri * n + j][2] for j in range(n)) / n
		verts.append((cx_, 0.0, cz_))
		ci = len(verts) - 1
		for j in range(n):
			faces.append((ri * n + j, ri * n + (j + 1) % n, ci))
			mi.append(0)
	ob = new_obj("Body", verts, faces, ["Paint", "Under"], mi, sharp_deg=50)
	me = ob.data
	up = max(me.polygons, key=lambda p: p.center.z).normal.z > 0  # are the normals outward?
	for p in me.polygons:
		nz = p.normal.z if up else -p.normal.z
		p.material_index = 1 if nz < -0.55 else 0
	return ob


def bvh_of(ob):
	bm = bmesh.new(); bm.from_mesh(ob.data)
	bm.transform(ob.matrix_world)
	t = BVHTree.FromBMesh(bm)
	bm.free()
	return t


# ---------------------------------------------------------------- conforming patches
def densify(poly, step, closed=True):
	out = []
	m = len(poly)
	for i in range(m if closed else m - 1):
		p, q = np.array(poly[i], float), np.array(poly[(i + 1) % m], float)
		k = max(1, int(math.ceil(np.linalg.norm(q - p) / step)))
		for t in range(k):
			out.append(tuple(p + (q - p) * t / k))
	if not closed:
		out.append(tuple(poly[-1]))
	return out


def inside_poly(pts, poly):
	"""Even-odd test for many points (n, 2) against a closed polygon."""
	x, y = pts[:, 0], pts[:, 1]
	res = np.zeros(len(pts), bool)
	px, py = poly[:, 0], poly[:, 1]
	qx, qy = np.roll(px, -1), np.roll(py, -1)
	for ax, ay, bx, by in zip(px, py, qx, qy):
		c = ((ay > y) != (by > y)) & (x < (bx - ax) * (y - ay) / (by - ay + 1e-12) + ax)
		res ^= c
	return res


def fill_polygon(poly, subdiv=1):
	"""2D polygon -> even triangles: the boundary plus an interior grid, constrained Delaunay.
	Grid spacing = the boundary spacing x 1.6 (subdiv=1) — no long slivers, so a patch laid on a
	curved panel follows it instead of cutting under it."""
	from mathutils.geometry import delaunay_2d_cdt
	b = np.array(poly, float)
	seg = np.linalg.norm(np.roll(b, -1, 0) - b, axis=1)
	step = float(np.median(seg)) * (1.6 if subdiv else 3.0)
	lo, hi = b.min(0), b.max(0)
	gx, gy = np.meshgrid(np.arange(lo[0] + step / 2, hi[0], step), np.arange(lo[1] + step / 2, hi[1], step))
	g = np.c_[gx.ravel(), gy.ravel()]
	g = g[inside_poly(g, b)]
	if len(g):  # keep grid points away from the boundary
		d = np.min(np.linalg.norm(g[:, None, :] - b[None, :, :], axis=2), axis=1)
		g = g[d > step * 0.55]
	pts = [Vector((u, v)) for (u, v) in b] + [Vector((u, v)) for (u, v) in g]
	n = len(b)
	edges = [(i, (i + 1) % n) for i in range(n)]
	vs, _, faces, _, _, _ = delaunay_2d_cdt(pts, edges, [], 0, 1e-7)
	verts = [(v.x, v.y) for v in vs]
	keep = []
	for f in faces:
		c = np.mean([verts[i] for i in f], axis=0)
		if inside_poly(np.array([c]), b)[0]:
			keep.append(tuple(f))
	return verts, keep


class Projector:
	"""Places 2D points onto the body surface. Modes:
	side  (u=x, v=z) ray along -Y from the left;  top (u=x, v=y) ray along -Z;
	front (u=y, v=z) ray along -X;  rear (u=y, v=z) ray along +X;
	wrap  (u=angle rad, v=z) ray toward an axis at x=ox (nose corners / tail corners)."""

	def __init__(self, bvh):
		self.bvh = bvh
		self._cache = {}

	def ray(self, mode, u, v, ox=0.0, sign=1):
		if mode == "side":
			o, d = Vector((u, 4, v)), Vector((0, -1, 0))
		elif mode == "top":
			o, d = Vector((u, v, 5)), Vector((0, 0, -1))
		elif mode == "front":
			o, d = Vector((5, u, v)), Vector((-1, 0, 0))
		elif mode == "rear":
			o, d = Vector((-5, u, v)), Vector((1, 0, 0))
		else:
			dirv = Vector((sign * math.cos(u), math.sin(u), 0))
			o, d = Vector((ox, 0, v)) + dirv * 4, -dirv
		return o, d

	def place(self, mode, u, v, off, **kw):
		o, d = self.ray(mode, u, v, **kw)
		loc, nrm, _, _ = self.bvh.ray_cast(o, d)
		if loc is None:
			return None
		if nrm.dot(d) > 0:  # always offset toward the side the ray came from (outside)
			nrm = -nrm
		return loc + nrm * off

	def wrap_table(self, z, ox, sign):
		key = (round(z, 3), ox, sign)
		if key not in self._cache:
			rows = []
			for a in np.radians(np.arange(0, 100.01, 0.25)):
				o, d = self.ray("wrap", a, z, ox=ox, sign=sign)
				loc, _, _, _ = self.bvh.ray_cast(o, d)
				if loc is not None:
					rows.append((a, loc.x, loc.y))
			self._cache[key] = np.array(rows)
		return self._cache[key]

	def wrap_angle(self, kind, val, z, ox, sign):
		"""kind 'F' = a y position on the end face, 'S' = an x position on the side."""
		t = self.wrap_table(z, ox, sign)
		a, xs, ys = t[:, 0], t[:, 1], t[:, 2]
		if kind == "F":
			i = int(np.argmax(ys >= val))
			if i == 0:
				return a[0]
			return float(np.interp(val, [ys[i - 1], ys[i]], [a[i - 1], a[i]]))
		sx = sign * xs
		ok = np.nonzero((ys > 0.5) & (sx <= sign * val))[0]
		i = int(ok[0]) if len(ok) else len(a) - 1
		return float(np.interp(sign * val, [sx[i], sx[i - 1]], [a[i], a[i - 1]]))


def patch(name, P, mode, outline, off, mats, step=0.02, subdiv=1, ox=0.0, sign=1, mirror=True, parent=None,
          smooth=True):
	"""Outline (in the mode's 2D coordinates) filled and laid on the body, offset along its normal."""
	poly = densify(outline, step)
	uv, faces = fill_polygon(poly, subdiv)
	verts = []
	for (u, v) in uv:
		p = P.place(mode, u, v, off, ox=ox, sign=sign)
		if p is None:
			p = Vector((u, 0, v))
			print("PATCH-MISS", name, round(u, 3), round(v, 3))
		verts.append(tuple(p))
	if mirror:
		verts, faces = mirror_y(verts, faces)
	return new_obj(name, verts, faces, mats, parent=parent, smooth=smooth)


def wrap_outline(P, pts, ox, sign):
	"""Mixed ('F', y, z) / ('S', x, z) points -> (angle*0.9, z) for the wrap projector."""
	return [(P.wrap_angle(k, a, z, ox, sign) * 0.9, z) for (k, a, z) in pts]


def strip(name, P, mode, line, width, off, mats, closed=False, step=0.015, ox=0.0, sign=1, mirror=True,
          scale_u=1.0):
	"""A thin band along a 2D line, laid on the body (shut lines, LED rings, seams)."""
	pts = densify(line, step, closed=closed)
	m = len(pts)
	verts, faces = [], []
	for i, p in enumerate(pts):
		a = np.array(pts[(i - 1) % m] if (closed or i > 0) else p)
		b = np.array(pts[(i + 1) % m] if (closed or i < m - 1) else p)
		t = b - a
		t = t / (np.linalg.norm(t) + 1e-9)
		nrm = np.array([-t[1], t[0]])
		for s in (-0.5, 0.5):
			q = np.array(p) + nrm * width * s * np.array([1 / scale_u, 1])
			v = P.place(mode, q[0], q[1], off, ox=ox, sign=sign)
			verts.append(tuple(v) if v is not None else (q[0], 0, q[1]))
	for i in range(m if closed else m - 1):
		j = (i + 1) % m
		faces.append((2 * i, 2 * i + 1, 2 * j + 1, 2 * j))
	if mirror:
		verts, faces = mirror_y(verts, faces)
	return new_obj(name, verts, faces, mats, smooth=True)


# ---------------------------------------------------------------- base-body details
def rrect(y0, y1, z0, z1, r, n=6, r_tl=None):
	"""Rounded rectangle outline in (y, z), counter-clockwise; r_tl = top-outer corner radius."""
	corners = [((y1 - r, z0 + r), r, -90), ((y1 - (r_tl or r), z1 - (r_tl or r)), r_tl or r, 0),
	           ((y0 + r, z1 - r), r, 90), ((y0 + r, z0 + r), r, 180)]
	out = []
	for (cy, cz), rr, a0 in corners:
		for a in np.radians(np.linspace(a0, a0 + 90, n)):
			out.append((cy + rr * math.cos(a), cz + rr * math.sin(a)))
	return out


def build_kidneys(P):
	"""Two tall kidney grilles: body-colour frame, black recess, horizontal slats."""
	parts = []
	y0, y1, z0, z1 = 0.048, 0.327, 0.235, 0.620
	o = rrect(y0, y1, z0, z1, 0.05, 7, r_tl=0.085)
	inner = rrect(y0 + 0.022, y1 - 0.022, z0 + 0.022, z1 - 0.022, 0.032, 7, r_tl=0.066)
	xc = P.place("front", (y0 + y1) / 2, (z0 + z1) / 2, 0).x
	xf, xb, xr = xc + 0.03, xc - 0.04, xc - 0.045
	verts, faces, mi = [], [], []
	n = len(o)

	def add_ring(pts, x):
		base = len(verts)
		verts.extend((x, y, z) for (y, z) in pts)
		return base

	a = add_ring(o, xf); b = add_ring(inner, xf); c = add_ring(o, xb); d = add_ring(inner, xb); e = add_ring(inner, xr)
	for i in range(n):
		j = (i + 1) % n
		faces.append((a + i, a + j, b + j, b + i)); mi.append(0)   # frame face
		faces.append((c + i, c + j, a + j, a + i)); mi.append(0)   # frame outer wall
		faces.append((b + i, b + j, e + j, e + i)); mi.append(1)   # recess wall
	verts.append((xr, (y0 + y1) / 2, (z0 + z1) / 2)); ci = len(verts) - 1
	for i in range(n):
		faces.append((e + (i + 1) % n, e + i, ci)); mi.append(1)
	# slats
	for k in range(9):
		z = lerp(z0 + 0.045, z1 - 0.045, k / 8)
		ys = [p[0] for p in inner if abs(p[1] - z) < 0.06] or [y0 + 0.03, y1 - 0.03]
		ya, yb = y0 + 0.024, y1 - 0.024
		if z > z1 - 0.09:
			yb = y1 - 0.06
		base = len(verts)
		for (y, zz, xx) in ((ya, z - 0.007, xr), (yb, z - 0.007, xr), (yb, z + 0.007, xr), (ya, z + 0.007, xr),
		                    (ya, z - 0.007, xf - 0.012), (yb, z - 0.007, xf - 0.012), (yb, z + 0.007, xf - 0.02),
		                    (ya, z + 0.007, xf - 0.02)):
			verts.append((xx, y, zz))
		for f in ((0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (4, 5, 6, 7)):
			faces.append(tuple(base + i for i in f)); mi.append(1)
	verts, faces = mirror_y(verts, faces)
	mi = mi + mi
	return new_obj("Grille", verts, faces, ["Paint", "Grille"], mi, sharp_deg=30)


def build_headlights(P):
	ox, sg = 1.55, 1
	pts = [("F", 0.385, 0.585), ("F", 0.50, 0.624), ("F", 0.665, 0.677), ("F", 0.80, 0.712), ("S", 2.04, 0.716),
	       ("S", 1.90, 0.705), ("S", 1.80, 0.688), ("S", 1.86, 0.662), ("S", 2.04, 0.600), ("F", 0.774, 0.592),
	       ("F", 0.698, 0.568), ("F", 0.533, 0.548), ("F", 0.395, 0.542)]
	out = wrap_outline(P, pts, ox, sg)
	h = patch("HeadLights", P, "wrap", out, 0.006, ["LightHousing"], step=0.012, subdiv=1, ox=ox, sign=sg)
	# two LED rings ("angel eyes") and an LED brow along the top edge
	rings = []
	for (yc, zc, r) in ((0.745, 0.662, 0.034), (0.585, 0.612, 0.034)):
		a_c = P.wrap_angle("F", yc, zc, ox, sg) * 0.9
		loop = [(a_c + 0.9 * r * math.cos(t) / 0.95, zc + r * math.sin(t))
		        for t in np.radians(np.arange(30, 331, 30))]  # open C facing inward
		rings.append(strip("LED_Ring", P, "wrap", loop, 0.006, 0.010, ["LED"], ox=ox, sign=sg))
	brow = [(a, z - 0.010) for (a, z) in out[1:4]]
	rings.append(strip("LED_Brow", P, "wrap", brow, 0.005, 0.010, ["LED"], ox=ox, sign=sg))
	return [h] + rings


def build_intakes(P):
	"""Dark openings in the front bumper: outer vertical air curtains and the lower side intakes."""
	ox, sg = 1.55, 1
	cur = wrap_outline(P, [("F", 0.80, 0.52), ("F", 0.872, 0.50), ("F", 0.888, 0.275), ("F", 0.815, 0.262)], ox, sg)
	low = wrap_outline(P, [("F", 0.36, 0.40), ("F", 0.62, 0.40), ("F", 0.76, 0.34), ("F", 0.78, 0.245), ("F", 0.36, 0.245)], ox, sg)
	return [patch("Intake_Curtain", P, "wrap", cur, 0.003, ["Grille"], step=0.012, ox=ox, sign=sg),
	        patch("Intake_Lower", P, "wrap", low, 0.003, ["Grille"], step=0.012, ox=ox, sign=sg)]


def build_taillights(P):
	ox, sg = -1.55, -1
	pts = [("F", 0.33, 0.900), ("F", 0.60, 0.912), ("F", 0.80, 0.918), ("S", -2.12, 0.918), ("S", -1.93, 0.902),
	       ("S", -1.97, 0.878), ("S", -2.14, 0.79), ("F", 0.86, 0.765), ("F", 0.72, 0.775), ("F", 0.66, 0.848),
	       ("F", 0.45, 0.852), ("F", 0.33, 0.868)]
	out = wrap_outline(P, pts, ox, sg)
	t = patch("TailLights", P, "wrap", out, 0.006, ["TailRed"], step=0.012, subdiv=1, ox=ox, sign=sg)
	return [t]


def build_glass(P):
	g = []
	win = PROF["window"]
	g.append(patch("Glass_Side", P, "side", win, 0.008, ["Glass"], step=0.025))
	# windscreen and rear window, laid from above (u = x, v = y)
	xb, xt = WS_BASE_X - 0.03, PROF["roof_front"][0] + 0.03
	ws = [(xb, 0.0), (xb, 0.66), (lerp(xb, xt, 0.5), 0.63), (xt, 0.57), (xt, 0.0)]
	g.append(patch("Glass_Windscreen", P, "top", densify(ws, 0.03, closed=True), 0.008, ["Glass"], step=0.035))
	xa, xd = PROF["roof_rear"][0] - 0.03, DECK_X + 0.04
	rw = [(xa, 0.0), (xa, 0.56), (lerp(xa, xd, 0.5), 0.62), (xd, 0.64), (xd, 0.0)]
	g.append(patch("Glass_Rear", P, "top", densify(rw, 0.03, closed=True), 0.008, ["Glass"], step=0.035))
	# black frame around the side window
	g.append(strip("WindowFrame", P, "side", win, 0.016, 0.009, ["Trim"], closed=True))
	return g


def build_shutlines(P):
	lines = []
	door = [(0.80, 0.93), (0.79, 0.55), (0.76, 0.26), (-0.42, 0.26), (-0.48, 0.55), (-0.52, 0.93)]
	lines.append(strip("ShutLines", P, "side", door, 0.005, 0.0012, ["Trim"]))
	handle = [(-0.30, 0.80), (-0.16, 0.80)]
	lines.append(strip("DoorHandle", P, "side", handle, 0.024, 0.008, ["Trim"]))
	return lines


def build_mirrors(P):
	"""Mirror housing on a short arm at the front corner of the side window."""
	(xa, za), (xb, zb) = PROF["mirror"]
	verts, faces = [], []
	ys = P.place("side", (xa + xb) / 2, za - 0.02, 0).y
	# housing: a lofted rounded box from the arm (inner) to the cap (outer)
	prof = [(math.cos(t), math.sin(t)) for t in np.radians(np.arange(0, 360, 30))]
	secs = [(ys - 0.01, 0.45), (ys + 0.05, 0.85), (ys + 0.15, 1.0), (ys + 0.21, 0.93), (ys + 0.225, 0.6)]
	cx, cz = (xa + xb) / 2, (za + zb) / 2 + 0.01
	hx, hz = (xa - xb) / 2 * 1.25, (za - zb) / 2 * 1.45
	for (y, s) in secs:
		for (c, sn) in prof:
			verts.append((cx + c * hx * s - (y - ys) * 0.12, y, cz + sn * hz * s))
	m = len(prof)
	for i in range(len(secs) - 1):
		for j in range(m):
			faces.append((i * m + j, i * m + (j + 1) % m, (i + 1) * m + (j + 1) % m, (i + 1) * m + j))
	verts.append((cx - 0.225 * 0.12, secs[-1][0] + 0.004, cz)); c_ = len(verts) - 1
	k = (len(secs) - 1) * m
	for j in range(m):
		faces.append((k + j, k + (j + 1) % m, c_))
	verts, faces = mirror_y(verts, faces)
	return new_obj("Mirrors", verts, faces, ["Carbon"], sharp_deg=50)


def build_wheel_wells(body_half):
	"""Dark liners so the arches show a wheel well, not the far side of the car."""
	verts, faces = [], []
	for key, (cx, cz) in ARCH_C.items():
		r = ARCH_RS[key] - 0.006
		yi, yo = 0.45, WB_ARCH - 0.02
		base = len(verts)
		angs = np.radians(np.arange(0, 180.1, 7.5))
		for a in angs:
			for y in (yi, yo):
				verts.append((cx + r * math.cos(a), y, cz + r * math.sin(a)))
		for i in range(len(angs) - 1):
			faces.append((base + 2 * i, base + 2 * i + 1, base + 2 * i + 3, base + 2 * i + 2))
		# inner wall (disc segment down to the sill)
		b2 = len(verts)
		for a in angs:
			verts.append((cx + r * math.cos(a), yi, cz + r * math.sin(a)))
		verts.append((cx + r, yi, 0.17)); verts.append((cx - r, yi, 0.17))
		cidx = len(verts); verts.append((cx, yi, 0.25))
		pts = list(range(b2, b2 + len(angs))) + [len(verts) - 2, len(verts) - 3]
		ring = [b2 + i for i in range(len(angs))] + [cidx - 1, cidx - 2]
		for i in range(len(ring)):
			faces.append((ring[i], ring[(i + 1) % len(ring)], cidx))
	verts, faces = mirror_y(verts, faces)
	return new_obj("WheelWells", verts, faces, ["Under"], smooth=False)


def build_placeholder_wheels():
	obs = []
	for name, (cx, side) in WHEELS.items():
		bpy.ops.mesh.primitive_cylinder_add(vertices=40, radius=TYRE_R, depth=TYRE_W,
		                                    location=(cx, side * (TRACK_OUT - TYRE_W / 2), TYRE_R),
		                                    rotation=(math.pi / 2, 0, 0))
		ob = bpy.context.active_object
		ob.name = "Tyre_" + name
		ob.data.materials.append(MATS["Tyre"])
		obs.append(ob)
	return obs


# ---------------------------------------------------------------- widebody kit (stage 3)
def prism(outline, axis, a0, a1):
	"""Closed 2D outline extruded between a0 and a1 along an axis ('y': outline is (x, z); 'z': (x, y);
	'x': (y, z)). Returns verts, faces (one solid, capped)."""
	n = len(outline)
	verts = []
	for a in (a0, a1):
		for (u, v) in outline:
			verts.append({"y": (u, a, v), "z": (u, v, a), "x": (a, u, v)}[axis])
	faces = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))]
	for i in range(n):
		j = (i + 1) % n
		faces.append((i, j, n + j, n + i))
	return verts, faces


def merge(parts):
	verts, faces = [], []
	for v, f in parts:
		b = len(verts)
		verts += list(v)
		faces += [tuple(i + b for i in ff) for ff in f]
	return verts, faces


def loft_x(sections):
	"""Closed (y, z) polygons at increasing x -> capped solid (all sections same point count)."""
	n = len(sections[0][1])
	verts = [(x, y, z) for (x, poly) in sections for (y, z) in poly]
	faces = [tuple(range(n - 1, -1, -1))]
	k = len(sections)
	faces.append(tuple((k - 1) * n + i for i in range(n)))
	for s_ in range(k - 1):
		for i in range(n):
			j = (i + 1) % n
			faces.append((s_ * n + i, s_ * n + j, (s_ + 1) * n + j, (s_ + 1) * n + i))
	return verts, faces


def build_rivets_and_seams(P):
	objs, rv, rf = [], [], []

	def rivet(x, z):
		o = Vector((x, 4, z)); d = Vector((0, -1, 0))
		loc, nrm, _, _ = P.bvh.ray_cast(o, d)
		if loc is None:
			return
		if nrm.dot(d) > 0:
			nrm = -nrm
		t1 = nrm.cross(Vector((0, 0, 1))).normalized(); t2 = nrm.cross(t1)
		b = len(rv)
		for k in range(8):
			a = 2 * math.pi * k / 8
			rv.append(tuple(loc + nrm * 0.002 + (t1 * math.cos(a) + t2 * math.sin(a)) * 0.0085))
		rv.append(tuple(loc + nrm * 0.0065))
		for k in range(8):
			rf.append((b + k, b + (k + 1) % 8, b + 8))

	for key, (cx, cz) in ARCH_C.items():
		rs = ARCH_RS[key] + (0.085 if key == "F" else 0.105)
		arc = [(cx + rs * math.cos(a), cz + rs * math.sin(a)) for a in np.radians(np.arange(0, 180.1, 5))]
		line = [(arc[0][0], 0.21)] + arc + [(arc[-1][0], 0.21)]
		objs.append(strip("FenderSeam_" + key, P, "side", line, 0.006, 0.0015, ["Trim"]))
		rr = ARCH_RS[key] + (0.052 if key == "F" else 0.07)
		for a in np.radians(np.linspace(8, 172, 11)):
			rivet(cx + rr * math.cos(a), cz + rr * math.sin(a))
		for z in (0.24, 0.30):
			rivet(cx + rr + 0.01, z); rivet(cx - rr - 0.01, z)
	v, f = mirror_y(rv, rf)
	objs.append(new_obj("Rivets", v, f, ["Disc"], smooth=False))
	return objs


def build_splitter():
	"""Carbon front splitter: blade under the bumper, vertical lip, and end fences."""
	ys = np.linspace(0, 0.95, 20)
	tip = [X_FRONT + 0.095 - 0.30 * (y ** 2.5) for y in ys]
	plan = [(1.86, 0.0)] + [(1.86, 0.95)] + [(t, y) for t, y in reversed(list(zip(tip, ys)))]
	plan = [(x, y) for (x, y) in plan]
	full = plan + [(x, -y) for (x, y) in reversed(plan[1:-1])]
	parts = [prism(full, "z", 0.125, 0.152)]
	# vertical lip between the bumper bottom and the blade, following the nose curve
	lip_pts = [(t - 0.06, y) for t, y in zip(tip, ys)]
	lip = [(x, y) for (x, y) in lip_pts] + [(x - 0.02, y) for (x, y) in reversed(lip_pts)]
	lip_full = lip  # left half only, mirrored below with the fences
	fence = [(1.88, 0.125), (2.20, 0.125), (2.26, 0.17), (2.10, 0.245), (1.88, 0.24)]
	vl, fl = merge([prism(lip_full, "z", 0.15, 0.232), prism(fence, "y", 0.925, 0.94)])
	vl, fl = mirror_y(vl, fl)
	v, f = merge(parts + [(vl, fl)])
	return new_obj("Splitter", v, f, ["Carbon"], sharp_deg=30)


def build_skirts():
	sec = [(0.84, 0.205), (0.93, 0.205), (0.985, 0.14), (1.002, 0.088), (0.97, 0.082), (0.86, 0.10)]
	xs = np.linspace(-1.02, 1.00, 24)
	sections = []
	for x in xs:
		e = min(1.0, (x + 1.02) / 0.10, (1.00 - x) / 0.10)
		sections.append((x, [(0.84 + (y - 0.84) * (0.4 + 0.6 * e), z) for (y, z) in sec]))
	v1, f1 = loft_x(sections)
	fin = [(-0.80, 0.088), (-1.03, 0.088), (-1.03, 0.19), (-0.98, 0.19)]
	v, f = merge([(v1, f1), prism(fin, "y", 0.99, 1.003)])
	v, f = mirror_y(v, f)
	return new_obj("SideSkirts", v, f, ["Carbon"], sharp_deg=30)


def build_diffuser():
	parts = []
	# main body: sloped floor rising to the rear, flat top against the bumper
	prof = [(-1.84, 0.305), (-1.84, 0.16), (-2.36, 0.215), (-2.36, 0.305)]
	parts.append(prism(prof, "y", -0.88, 0.88))
	for y in (0.0, 0.22, -0.22, 0.80, -0.80):
		fin = [(-1.96, 0.30), (-1.96, 0.15), (-2.39, 0.20), (-2.39, 0.30)]
		parts.append(prism(fin, "y", y - 0.006, y + 0.006))
	v, f = merge(parts)
	return new_obj("Diffuser", v, f, ["Carbon"], sharp_deg=30)


def build_exhausts():
	parts_o, parts_i = [], []
	for yc in (0.50, 0.625, -0.50, -0.625):
		zc, r = 0.255, 0.046
		circ = [(yc + r * math.cos(a), zc + r * math.sin(a)) for a in np.radians(np.arange(0, 360, 20))]
		inner = [(yc + (r - 0.006) * math.cos(a), zc + (r - 0.006) * math.sin(a)) for a in np.radians(np.arange(0, 360, 20))]
		n = len(circ)
		verts = [(-2.22, y, z) for (y, z) in circ] + [(-2.41, y, z) for (y, z) in circ] + \
		        [(-2.41, y, z) for (y, z) in inner] + [(-2.30, y, z) for (y, z) in inner]
		faces = []
		for i in range(n):
			j = (i + 1) % n
			faces += [(i, j, n + j, n + i), (n + i, n + j, 2 * n + j, 2 * n + i), (2 * n + i, 2 * n + j, 3 * n + j, 3 * n + i)]
		parts_o.append((verts, faces))
		parts_i.append(([(-2.30, y, z) for (y, z) in inner], [tuple(range(n))]))
	v, f = merge(parts_o)
	ob = new_obj("Exhausts", v, f, ["Chrome"], sharp_deg=60)
	v, f = merge(parts_i)
	ob2 = new_obj("ExhaustInner", v, f, ["Under"], smooth=False)
	return [ob, ob2]


def build_wing():
	"""GT wing: airfoil main plane, end plates, two swan-neck mounts."""
	parts = []
	le, te, zc, aoa = -1.93, -2.35, 1.300, math.radians(7)
	foil = []
	for t in np.linspace(0, 1, 14):
		x = lerp(le, te, t)
		th = 0.036 * (1 - t) ** 0.6 * (t ** 0.35) * 2.2 + 0.004
		foil.append((x, zc + (x - le) * -math.tan(aoa) + th * 0.65))
	for t in np.linspace(1, 0, 14)[1:-1]:
		x = lerp(le, te, t)
		th = 0.036 * (1 - t) ** 0.6 * (t ** 0.35) * 2.2 + 0.004
		foil.append((x, zc + (x - le) * -math.tan(aoa) - th * 0.35))
	parts.append(prism(foil, "y", -0.90, 0.90))
	gurney = [(te + 0.004, zc + (te - le) * -math.tan(aoa)), (te - 0.006, zc + (te - le) * -math.tan(aoa)),
	          (te - 0.006, zc + (te - le) * -math.tan(aoa) + 0.035), (te + 0.004, zc + (te - le) * -math.tan(aoa) + 0.035)]
	parts.append(prism(gurney, "y", -0.90, 0.90))
	plate = [(-1.99, 1.12), (-2.30, 1.08), (-2.385, 1.13), (-2.385, 1.40), (-2.06, 1.395), (-1.98, 1.35)]
	for y in (0.90, -0.912):
		parts.append(prism(plate, "y", y, y + 0.012))
	neck = [(-1.86, 0.975), (-1.99, 0.975), (-2.05, 1.18), (-2.13, 1.31), (-2.21, 1.345), (-2.24, 1.37),
	        (-2.15, 1.395), (-2.05, 1.37), (-1.96, 1.22)]
	for y in (0.33, -0.344):
		parts.append(prism(neck, "y", y, y + 0.014))
	v, f = merge(parts)
	return new_obj("Wing", v, f, ["Carbon"], sharp_deg=30)


def build_vents(P):
	objs = []
	# bonnet vents (laid from above): trapezoids either side of the centre bulge, with carbon louvres
	bv = [(1.64, 0.10), (1.64, 0.33), (1.34, 0.29), (1.34, 0.125)]
	objs.append(patch("BonnetVents", P, "top", densify(bv, 0.02), 0.003, ["Grille"], step=0.02))
	for k, x in enumerate((1.39, 1.46, 1.53, 1.60)):
		objs.append(strip(f"BonnetLouvre{k}", P, "top", [(x, 0.115), (x, 0.315)], 0.014, 0.007, ["Carbon"]))
	# bonnet shut lines and the centre bulge creases
	objs.append(strip("BonnetLine", P, "top", [(2.18, 0.40), (1.85, 0.62), (1.40, 0.70), (0.93, 0.72)], 0.005,
	                  0.0015, ["Trim"]))
	objs.append(strip("BonnetCrease", P, "top", [(2.16, 0.075), (1.70, 0.09), (1.10, 0.13)], 0.004, 0.0015, ["Trim"]))
	# vent in each front fender, behind the wheel
	(xa, za), (xb, zb) = PROF["fender_vent"]
	fv = [(xa - 0.01, za - 0.01), (xa - 0.075, za), (xb + 0.005, zb + 0.005), (xb + 0.07, zb - 0.005)]
	objs.append(patch("FenderVents", P, "side", densify(fv, 0.015), 0.003, ["Grille"], step=0.015))
	objs.append(strip("FenderVentFin", P, "side", [(xa - 0.035, za - 0.02), (xb + 0.04, zb + 0.01)], 0.012, 0.008, ["Carbon"]))
	return objs


def build_roof(P):
	x0, x1 = PROF["roof_front"][0] - 0.02, PROF["roof_rear"][0] + 0.03
	r, w = 0.12, 0.555
	outline = [(x0, 0.0)] + [(x0 - r + r * math.cos(a), w - r + r * math.sin(a)) for a in np.radians(np.linspace(0, 90, 6))] + \
	          [(x1 + r + r * math.cos(a), w - r + r * math.sin(a)) for a in np.radians(np.linspace(90, 180, 6))] + [(x1, 0.0)]
	ob = patch("CarbonRoof", P, "top", densify(outline, 0.03), 0.003, ["Carbon"], step=0.03)
	# small antenna fin at the back of the roof
	fin = [(-0.86, 0.0), (-1.02, 0.0), (-0.99, 0.045), (-0.94, 0.05)]
	zr = P.place("top", -0.94, 0.0, 0).z
	v, f = prism([(x, z + zr - 0.01) for (x, z) in fin], "y", -0.03, 0.03)
	return [ob, new_obj("RoofFin", v, f, ["Carbon"], sharp_deg=30)]


def build_rear_details(P):
	objs = []
	# red reflectors at the bumper corners and the boot lid shut line
	objs.append(strip("RearReflector", P, "rear", [(0.86, 0.36), (0.86, 0.50)], 0.012, 0.004, ["TailRed"]))
	objs.append(strip("BootLine", P, "rear", [(0.0, 0.64), (0.27, 0.64), (0.33, 0.70), (0.33, 0.985)], 0.005, 0.0015,
	                  ["Trim"]))
	return objs

# ---------------------------------------------------------------- wheels (stage 4)
FACETS = 12                                    # the wheel sheet's low-poly tyre: 12 flat facets
TYRE_RV = TYRE_R / math.cos(math.pi / FACETS)  # vertex radius so a flat facet sits on the ground
PHASE = math.pi / FACETS                       # flat facet at the bottom


def revolve(profile, n, phase=0.0, closed=True):
	"""(r, y) profile turned about the wheel axle (local Y, outward +). x = forward, z = up."""
	m = len(profile)
	verts, faces = [], []
	for k in range(n):
		a = phase + 2 * math.pi * k / n
		for (r, y) in profile:
			verts.append((r * math.cos(a), y, r * math.sin(a)))
	for k in range(n):
		k2 = (k + 1) % n
		for i in range(m if closed else m - 1):
			j = (i + 1) % m
			faces.append((k * m + i, k * m + j, k2 * m + j, k2 * m + i))
	return verts, faces


def box_between(p0, p1, w0, w1, t, up=(0, 1, 0)):
	"""Tapered bar from p0 to p1 (local), width w0 -> w1 across, thickness t along local Y (toward -Y)."""
	p0, p1 = Vector(p0), Vector(p1)
	d = (p1 - p0).normalized()
	side = d.cross(Vector(up)).normalized()
	vs = []
	for p, w in ((p0, w0), (p1, w1)):
		for s_ in (-0.5, 0.5):
			for dy in (0.0, -t):
				vs.append(tuple(p + side * w * s_ + Vector((0, dy, 0))))
	f = [(0, 2, 6, 4), (1, 5, 7, 3), (0, 4, 5, 1), (2, 3, 7, 6), (0, 1, 3, 2), (4, 6, 7, 5)]
	return vs, f


def nut(cx, cz, y0, y1, r, sides=6):
	ring = [(cx + r * math.cos(a), cz + r * math.sin(a)) for a in np.radians(np.arange(0, 360, 360 / sides))]
	n = len(ring)
	vs = [(x, y0, z) for (x, z) in ring] + [(x, y1, z) for (x, z) in ring]
	f = [tuple(range(n - 1, -1, -1)), tuple(range(n, 2 * n))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
	return vs, f


def wheel_parts():
	"""Left-hand wheel parts in wheel-local coordinates: {part: (verts, faces, material)}."""
	parts = {}
	tyre = [(0.276, 0.135), (0.300, 0.150), (0.323, 0.146), (TYRE_RV - 0.004, 0.128), (TYRE_RV, 0.10),
	        (TYRE_RV, -0.10), (TYRE_RV - 0.004, -0.128), (0.323, -0.146), (0.300, -0.150), (0.276, -0.135)]
	parts["Tyre"] = (*revolve(tyre, FACETS, PHASE), "Tyre")
	# rim: barrel, six spokes, hub, centre nut
	barrel = [(0.262, 0.126), (0.243, 0.118), (0.243, -0.12), (0.262, -0.13), (0.268, -0.13), (0.268, 0.126)]
	rim = [revolve(barrel, 24)]
	for k in range(6):
		a = math.radians(90 + 60 * k)
		u = (math.cos(a), math.sin(a))
		rim.append(box_between((u[0] * 0.062, 0.084, u[1] * 0.062), (u[0] * 0.248, 0.124, u[1] * 0.248),
		                       0.060, 0.044, 0.028, up=(0, 1, 0)))
	rim.append(revolve([(0.001, 0.088), (0.078, 0.088), (0.082, 0.062), (0.001, 0.062)], 12, PHASE))
	rim.append(nut(0, 0, 0.088, 0.112, 0.030))
	parts["Rim"] = (*merge(rim), "Rim")
	# bronze outer ring with rivets, and the five lug nuts
	lip = [(0.2745, 0.149), (0.247, 0.149), (0.243, 0.136), (0.243, 0.124), (0.2745, 0.124)]
	ring = [revolve(lip, FACETS, PHASE)]
	for k in range(30):
		a = 2 * math.pi * k / 30
		ring.append(nut(0.259 * math.cos(a), 0.259 * math.sin(a), 0.149, 0.155, 0.0045, 5))
	for k in range(5):
		a = math.radians(90 + 72 * k)
		ring.append(nut(0.050 * math.cos(a), 0.050 * math.sin(a), 0.088, 0.101, 0.010))
	parts["RimRing"] = (*merge(ring), "Bronze")
	# brake disc with its hat
	disc = [(0.200, 0.020), (0.200, -0.008), (0.088, -0.008), (0.088, 0.020)]
	hat = [(0.088, 0.062), (0.088, 0.020), (0.070, 0.020), (0.070, 0.062)]
	parts["Disc"] = (*merge([revolve(disc, 32), revolve(hat, 16)]), "Disc")
	# caliper on the rear of the disc (stays put when the wheel spins)
	secs = []
	for a in np.radians(np.linspace(137, 193, 8)):
		c, s_ = math.cos(a), math.sin(a)
		poly = [(0.132, -0.040), (0.218, -0.040), (0.218, 0.046), (0.132, 0.046)]
		secs.append([(r * c, y, r * s_) for (r, y) in poly])
	n = 4
	cv = [v for sec in secs for v in sec]
	cf = [(3, 2, 1, 0), tuple((len(secs) - 1) * n + i for i in range(n))]
	for i in range(len(secs) - 1):
		for j in range(n):
			k = (j + 1) % n
			cf.append((i * n + j, i * n + k, (i + 1) * n + k, (i + 1) * n + j))
	parts["Caliper"] = (cv, cf, "Caliper")
	return parts


def build_wheels():
	"""Four wheels. Wheel_XX (steers, at the wheel centre) > Spin_XX (spins) > Tyre/Rim/RimRing/Disc;
	the Caliper hangs on Wheel_XX so it steers but does not spin."""
	parts = wheel_parts()
	out = {}
	for name, (cx, side) in WHEELS.items():
		w = bpy.data.objects.new("Wheel_" + name, None)
		COLL.objects.link(w)
		w.empty_display_size = 0.35
		w.location = (cx, side * (TRACK_OUT - TYRE_W / 2), TYRE_R)
		spin = bpy.data.objects.new("Spin_" + name, None)
		COLL.objects.link(spin)
		spin.parent = w
		for pname, (v, f, m) in parts.items():
			if side < 0:
				v = [(x, -y, z) for (x, y, z) in v]
				f = [tuple(reversed(ff)) for ff in f]
			sharp = 25 if pname in ("Tyre", "RimRing") else 40
			ob = new_obj(f"{pname}_{name}", v, f, [m], parent=spin if pname != "Caliper" else w, sharp_deg=sharp)
		out[name] = w
	bpy.context.view_layer.update()
	return out


def steer(wheels, deg):
	for name in ("FL", "FR"):
		wheels[name].rotation_euler.z = math.radians(deg)
	bpy.context.view_layer.update()


def check_clearance(body, wheels):
	"""Gap between every tyre vertex and the body: distance to the nearest body surface, negative when the
	vertex is inside the body (odd number of crossings on a ray going up)."""
	bvh = bvh_of(body)
	up = Vector((0.013, 0.021, 1.0)).normalized()

	def inside(p):
		n, o = 0, p.copy()
		while True:
			loc, _, _, _ = bvh.ray_cast(o, up)
			if loc is None:
				return n % 2 == 1
			n += 1
			o = loc + up * 1e-4

	ok = True
	for deg in (0, 30):
		steer(wheels, deg)
		worst, where = 9.0, None
		for name in WHEELS:
			ob = bpy.data.objects["Tyre_" + name]
			for v in ob.data.vertices:
				w = ob.matrix_world @ v.co
				loc, _, _, dist = bvh.find_nearest(w)
				d = -dist if inside(w) else dist
				if d < worst:
					worst, where = d, (name, tuple(round(c, 3) for c in w), tuple(round(c, 3) for c in loc))
		print(f"CHECK tyre clearance at {deg:2d} deg steer: {worst * 1000:.1f} mm  (worst: wheel, tyre point, body point) {where}")
		if worst < 0.02:
			ok = False
	steer(wheels, 0)
	sizes = {round(bpy.data.objects["Tyre_" + n].dimensions.z, 4) for n in WHEELS}
	print("CHECK tyre sizes", sizes)
	return ok and len(sizes) == 1

# ---------------------------------------------------------------- materials, textures, export groups (stage 5)
TEX = os.path.join(HERE, "tex")


def save_png(name, rgb):
	"""rgb: float array (h, w, 3) in 0..1, row 0 = top. Written to blender/masini/tex/<name>.png."""
	os.makedirs(TEX, exist_ok=True)
	h, w, _ = rgb.shape
	img = bpy.data.images.new(name, w, h)
	rgba = np.concatenate([np.clip(rgb, 0, 1), np.ones((h, w, 1))], -1)[::-1].astype(np.float32)
	img.pixels[:] = rgba.ravel()
	img.filepath_raw = os.path.join(TEX, name + ".png")
	img.file_format = "PNG"
	img.save()
	return img


def make_textures():
	rng = np.random.default_rng(7)
	# carbon: 2x2 twill, 8 tows per tile
	n = 256
	y, x = np.mgrid[0:n, 0:n]
	cell = 16
	cx, cy = x // cell, y // cell
	horiz = ((cx + cy) // 2) % 2 == 0
	t = np.where(horiz, (y % cell) / cell, (x % cell) / cell)
	v = 0.075 + 0.05 * np.sin(np.pi * t) + 0.012 * rng.standard_normal((n, n))
	carbon = np.dstack([v * 0.95, v * 0.97, v * 1.05])
	# tyre: v runs along the tyre profile (outer sidewall, tread, inner sidewall, inside); u around
	w, h = 1024, 256
	y, x = np.mgrid[0:h, 0:w]
	vv = 1 - y / h
	base = 0.085 + 0.01 * rng.standard_normal((h, w))
	tyre = np.dstack([base * 0.95, base * 0.97, base * 1.05])
	lo, hi = TYRE_V_TREAD
	tread = (vv > lo) & (vv < hi)
	k = (vv - lo) / (hi - lo)                        # 0..1 across the tread
	blocks = 48
	phase = (x / w * blocks + np.where(k < 0.5, 0.0, 0.5) + (k - 0.5) * 0.6) % 1.0
	groove = (phase < 0.16) | (np.abs(k - 0.5) < 0.035) | (np.abs(k - 0.2) < 0.02) | (np.abs(k - 0.8) < 0.02)
	g = tread & groove
	tyre[g] *= 0.35
	tyre[tread & ~groove] *= 1.15
	ring = (~tread) & (np.abs(vv - (lo * 0.55)) < 0.012)
	tyre[ring] = 0.16                                 # thin raised ring on the sidewall
	# disc: drilled holes in arcs, planar UV over the disc (0.4 m square)
	n = 256
	y, x = np.mgrid[0:n, 0:n]
	px = (x / n - 0.5) * 0.4; pz = (0.5 - y / n) * 0.4
	r = np.hypot(px, pz); a = np.arctan2(pz, px)
	disc = np.full((n, n, 3), 0.30) + 0.03 * rng.standard_normal((n, n, 1))
	disc *= (0.85 + 0.15 * np.cos(r * 220))[..., None]  # turned grooves
	for arm in range(12):
		for j, rr in enumerate((0.115, 0.135, 0.155, 0.175)):
			aa = 2 * np.pi * arm / 12 + j * 0.10
			hx, hz = rr * np.cos(aa), rr * np.sin(aa)
			disc[np.hypot(px - hx, pz - hz) < 0.0055] = 0.05
	disc[r < 0.088] = 0.18
	return {"carbon": save_png("m4_carbon", carbon), "tyre": save_png("m4_tyre", tyre),
	        "disc": save_png("m4_disc", disc)}


def textured(matname, img):
	m = MATS[matname]
	nt = m.node_tree
	tex = nt.nodes.new("ShaderNodeTexImage")
	tex.image = img
	nt.links.new(tex.outputs["Color"], nt.nodes["Principled BSDF"].inputs["Base Color"])


def uv_box(me, tile=0.25):
	"""Box projection: each face takes the two world axes across its main normal."""
	uv = me.uv_layers.new(name="UVMap") if not me.uv_layers else me.uv_layers[0]
	for p in me.polygons:
		n = p.normal
		ax = max(range(3), key=lambda i: abs(n[i]))
		i, j = [(1, 2), (0, 2), (0, 1)][ax]
		for li in p.loop_indices:
			co = me.vertices[me.loops[li].vertex_index].co
			uv.data[li].uv = (co[i] / tile, co[j] / tile)


def uv_wheel(me, kind, out=1):
	"""Tyre: u = angle around the axle, v = position along the tyre profile. Disc: planar over x/z."""
	uv = me.uv_layers.new(name="UVMap") if not me.uv_layers else me.uv_layers[0]
	for p in me.polygons:
		us = []
		for li in p.loop_indices:
			co = me.vertices[me.loops[li].vertex_index].co
			if kind == "disc":
				uv.data[li].uv = (co.x / 0.4 + 0.5, co.z / 0.4 + 0.5)
				continue
			a = (math.atan2(co.z, co.x) / (2 * math.pi)) % 1.0
			us.append((li, a, co))
		if kind == "tyre" and us:
			amax = max(a for _, a, _ in us)
			for li, a, co in us:
				if amax - a > 0.5:
					a += 1.0  # face across the seam
				uv.data[li].uv = (a, tyre_v(co, out))


TYRE_V_TREAD = (0.34, 0.60)


def tyre_v(co, out=1):
	"""v along the profile: outer bead 0 -> outer sidewall -> tread (TYRE_V_TREAD) -> inner sidewall -> 0.9."""
	r = math.hypot(co.x, co.z)
	y = co.y * out  # + toward the outside of the car on both sides
	lo, hi = TYRE_V_TREAD
	if r > TYRE_R * 0.995:                     # tread band, y from +0.10 (outer) to -0.10 (inner)
		return lo + (0.10 - y) / 0.20 * (hi - lo)
	f = (r - 0.276) / (TYRE_R - 0.276)         # 0 at the bead, 1 at the shoulder
	return lo * f if y > 0 else 1 - 0.1 - (1 - 0.1 - hi) * f


def apply_finish(objs):
	imgs = make_textures()
	textured("Carbon", imgs["carbon"]); textured("Tyre", imgs["tyre"]); textured("Disc", imgs["disc"])
	for ob in objs:
		if ob.type != "MESH":
			continue
		name = ob.name.split("_")[0]
		if name == "Tyre":
			# the right-hand wheels are mirrored: use |y| so both get the same tyre map
			uv_wheel(ob.data, "tyre", 1 if ob.name.endswith("L") else -1)
		elif name == "Disc":
			uv_wheel(ob.data, "disc")
		else:
			uv_box(ob.data)


def group_by_material(objs):
	"""Body parts -> one object per material ('Body_Paint', 'Body_Carbon', ...). Wheel parts stay as they are."""
	groups = {}
	for ob in [o for o in objs if o.type == "MESH" and o.parent is None]:
		me = ob.data
		for mi, m in enumerate(me.materials):
			bm = bmesh.new(); bm.from_mesh(me)
			bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index != mi], context="FACES")
			if bm.faces:
				groups.setdefault(m.name, bmesh.new())
				tmp = bpy.data.meshes.new("tmp"); bm.to_mesh(tmp)
				groups[m.name].from_mesh(tmp)
				bpy.data.meshes.remove(tmp)
			bm.free()
		bpy.data.objects.remove(ob)
	out = []
	for mname, bm in groups.items():
		me = bpy.data.meshes.new("Body_" + mname)
		bm.to_mesh(me); bm.free()
		me.materials.append(MATS[mname])
		for p in me.polygons:
			p.material_index = 0
		ob = bpy.data.objects.new("Body_" + mname, me)
		COLL.objects.link(ob)
		me.shade_smooth()
		me.set_sharp_from_angle(angle=math.radians(40 if mname == "Paint" else 30))
		out.append(ob)
	return out

# ---------------------------------------------------------------- Roblox export (stage 5 + fbx)
COLLISION_BOXES = {
	# name: (x0, x1, half width, z0, z1) — invisible boxes the game collides with
	"Collision_Lower": (-2.38, 2.40, 1.00, 0.10, 0.82),
	"Collision_Upper": (-1.80, 0.92, 0.80, 0.82, 1.42),
	"Collision_Wing": (-2.39, -1.90, 0.91, 1.08, 1.40),
}


def build_collision():
	obs = []
	for name, (x0, x1, hw, z0, z1) in COLLISION_BOXES.items():
		v, f = prism([(x0, z0), (x1, z0), (x1, z1), (x0, z1)], "y", -hw, hw)
		obs.append(new_obj(name, v, f, ["Under"], smooth=False))
	return obs


def export_fbx(path, light=False):
	if light:
		for ob in COLL.objects:
			if ob.type == "MESH" and not ob.name.startswith("Collision") and tri_count(ob) > 1000:
				m = ob.modifiers.new("Light", "DECIMATE")
				m.ratio = 0.25
	bpy.ops.object.select_all(action="DESELECT")
	for ob in COLL.objects:
		ob.select_set(True)
	bpy.ops.export_scene.fbx(filepath=path, use_selection=True, object_types={"MESH", "EMPTY"},
	                         apply_unit_scale=True, use_mesh_modifiers=True, path_mode="COPY", embed_textures=True)
	tris = 0
	dg = bpy.context.evaluated_depsgraph_get()
	for ob in COLL.objects:
		if ob.type == "MESH" and not ob.name.startswith("Collision"):
			me = ob.evaluated_get(dg).to_mesh()
			tris += sum(len(p.vertices) - 2 for p in me.polygons)
			ob.evaluated_get(dg).to_mesh_clear()
	print(f"EXPORTED {path} ({os.path.getsize(path) // 1024} KB, {tris} visible tris)")
	if light:
		for ob in COLL.objects:
			for m in list(ob.modifiers):
				ob.modifiers.remove(m)

# ---------------------------------------------------------------- checks
def tri_count(ob):
	return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def mirror_error(vs):
	kd = KDTree(len(vs))
	for i, v in enumerate(vs):
		kd.insert(v, i)
	kd.balance()
	worst = 0.0
	for v in vs[:: max(1, len(vs) // 3000)]:
		_, _, d = kd.find(Vector((v.x, -v.y, v.z)))
		worst = max(worst, d)
	return worst


def check(objs):
	ok = True
	mins = Vector((1e9, 1e9, 1e9)); maxs = -mins
	total = 0
	allv = []
	for ob in objs:
		if ob.type != "MESH":
			continue
		for c in ob.bound_box:
			w = ob.matrix_world @ Vector(c)
			mins = Vector(map(min, mins, w)); maxs = Vector(map(max, maxs, w))
		t = tri_count(ob)
		total += t
		allv += [ob.matrix_world @ v.co for v in ob.data.vertices]
		flag = ""
		if t > 20000:
			flag += " OVER-20k"; ok = False
		print(f"CHECK {ob.name:22s} tris {t:6d}{flag}")
	me = mirror_error(allv)  # whole car: one-sided parts (a wheel) have their twin on the other side
	print(f"CHECK mirror error (whole car) {me * 1000:.2f} mm")
	if me > 0.002:
		print("CHECK FAIL asymmetric"); ok = False
	size = maxs - mins
	body = next(o for o in objs if o.name in ("Body", "Body_Paint"))
	size.z = max((body.matrix_world @ Vector(c)).z for c in body.bound_box)  # body height: no fin, no wing
	print(f"CHECK size L {size.x:.3f} W {size.y:.3f} H {size.z:.3f}  (ref L 4.794 / H 1.393; W 2.007 at arches)"
	      f"  total tris {total}")
	# before the kit (stage 2) the length is the traced bumper face to bumper face
	ref_len = 4.794 if STAGE >= 3 else X_FRONT - X_REAR + 0.04
	for v, ref, tol in ((size.x, ref_len, 0.03), (size.z, 1.393, 0.05)):
		if abs(v - ref) / ref > tol:
			print(f"CHECK FAIL size {v:.3f} vs {ref}"); ok = False
	if total > 45000:
		print(f"CHECK FAIL total triangles {total} > 45000"); ok = False
	print("CHECK", "PASS" if ok else "FAIL")
	return ok


# ---------------------------------------------------------------- render
def setup_render(sc):
	for eng in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
		try:
			sc.render.engine = eng
			break
		except TypeError:
			pass
	sc.render.resolution_x, sc.render.resolution_y = 1344, 756
	sc.view_settings.view_transform = "Standard"
	try:
		sc.eevee.taa_render_samples = 48
	except AttributeError:
		pass
	w = bpy.data.worlds.new("W"); sc.world = w
	w.use_nodes = True
	w.node_tree.nodes["Background"].inputs[0].default_value = (0.011, 0.012, 0.011, 1)
	w.node_tree.nodes["Background"].inputs[1].default_value = 1.0

	def light(name, loc, energy, size, rot_to=(0, 0, 0.6)):
		ld = bpy.data.lights.new(name, "AREA"); ld.energy = energy; ld.size = size
		ob = bpy.data.objects.new(name, ld); COLL.objects.link(ob); ob.location = loc
		d = Vector(rot_to) - Vector(loc)
		ob.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()

	light("Softbox", (0.5, 1.5, 6), 230, 5)
	light("Key", (6, 5, 3.5), 420, 4)
	light("Fill", (-5, -6, 3), 300, 4)
	light("Rim", (-7, 3, 2.5), 300, 3)
	light("FrontFill", (7, -3, 1.5), 220, 3)
	light("RearFill", (-7, -2, 1.5), 200, 3)
	bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, 0))
	g = bpy.context.active_object; g.name = "Ground"; g.data.materials.append(MATS["Ground"])
	sc.render.use_freestyle = True
	sc.render.line_thickness_mode = "ABSOLUTE"
	sc.render.line_thickness = 1.4
	vl = sc.view_layers[0]
	vl.use_freestyle = True
	ls = vl.freestyle_settings.linesets[0] if vl.freestyle_settings.linesets else vl.freestyle_settings.linesets.new("L")
	ls.select_silhouette = True; ls.select_border = True; ls.select_crease = False
	ls.select_material_boundary = True; ls.select_external_contour = True
	ls.select_by_collection = True; ls.collection = COLL
	if ls.linestyle is None:
		ls.linestyle = bpy.data.linestyles.new("Ink")
	ls.linestyle.color = (0.02, 0.02, 0.03)
	ls.linestyle.thickness = 1.1


S_PX = PROF["scale_m_per_px"]
WHEELS_OBJ = None


def camera(sc, name, loc, target, lens=50, ortho=None):
	cd = bpy.data.cameras.new(name)
	cam = bpy.data.objects.new(name, cd)
	sc.collection.objects.link(cam)
	cam.location = loc
	d = Vector(target) - Vector(loc)
	cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
	if ortho:
		cd.type = "ORTHO"; cd.ortho_scale = ortho
	else:
		cd.lens = lens
	return cam


VIEWS = {
	# side matches the reference picture's scale and framing exactly (for the overlay)
	"side": dict(loc=((689.5 - 672) * S_PX, 12, (569.5 - 378) * S_PX), target=((689.5 - 672) * S_PX, 0, (569.5 - 378) * S_PX),
	             ortho=1344 * S_PX),
	"front": dict(loc=(6.0, 0, 1.55), target=(0, 0, 0.70), lens=42),
	"rear": dict(loc=(-7.4, 0, 1.85), target=(0, 0, 0.68), lens=55),
	"front34": dict(loc=(7.6, 6.2, 2.6), target=(0, 0, 0.55), lens=50),
	"rear34": dict(loc=(-7.6, -6.2, 2.9), target=(0, 0, 0.55), lens=50),
	"top": dict(loc=(0, 0, 14), target=(0, 0, 0), ortho=5.6),
	"wheel": dict(loc=(2.25, 2.75, 0.55), target=(1.43, 0.85, 0.33), lens=55),
	"side_steer": dict(loc=(5.2, 8.6, 1.25), target=(0.35, 0, 0.52), lens=50),
}


def render_views(sc, names):
	out = []
	for v in names:
		cfg = VIEWS[v]
		cam = camera(sc, "Cam_" + v, cfg["loc"], cfg["target"], cfg.get("lens", 50), cfg.get("ortho"))
		if v == "top":
			cam.rotation_euler = (0, 0, math.pi)  # nose to the left, like the side view
		sc.camera = cam
		if WHEELS_OBJ:
			steer(WHEELS_OBJ, 25 if v == "side_steer" else 0)
		path = os.path.join(PREVIEW, f"m4_s{STAGE}_{v}.png")
		sc.render.filepath = path
		bpy.ops.render.render(write_still=True)
		out.append(path)
		print("RENDER", path)
	return out


def overlay_side(path):
	ref = bpy.data.images.load(os.path.join(HERE, "ref", "m4_side.jpg"))
	ren = bpy.data.images.load(path)
	w, h = ref.size
	a = np.array(ref.pixels[:], np.float32).reshape(h, w, 4)
	b = np.array(ren.pixels[:], np.float32).reshape(h, w, 4)
	mix = a * 0.5 + b * 0.5
	mix[..., 3] = 1
	o = bpy.data.images.new("ov", w, h); o.pixels[:] = mix.ravel()
	o.filepath_raw = path.replace("_side.png", "_side_overlay.png"); o.file_format = "PNG"; o.save()
	print("RENDER", o.filepath_raw)
	return o.filepath_raw


def make_sheet(paths):
	"""All views on one 3x3 sheet (half size each): preview/m4_sheet.png."""
	tiles = []
	for pth in paths:
		im = bpy.data.images.load(pth)
		w, h = im.size
		a = np.array(im.pixels[:], np.float32).reshape(h, w, 4)
		a = a[: h // 2 * 2, : w // 2 * 2].reshape(h // 2, 2, w // 2, 2, 4).mean((1, 3))
		tiles.append(a)
	th, tw = tiles[0].shape[:2]
	sheet = np.zeros((th * 3, tw * 3, 4), np.float32)
	for i, t in enumerate(tiles):
		r, c = 2 - i // 3, i % 3  # first tile top-left (image rows are bottom-up)
		sheet[r * th:(r + 1) * th, c * tw:(c + 1) * tw] = t
	sheet[..., 3] = 1
	o = bpy.data.images.new("sheet", tw * 3, th * 3); o.pixels[:] = sheet.ravel()
	o.filepath_raw = os.path.join(PREVIEW, "m4_sheet.png"); o.file_format = "PNG"; o.save()
	print("RENDER", o.filepath_raw)


# ---------------------------------------------------------------- main
def main():
	global COLL
	sc = reset()
	make_materials()
	COLL = bpy.data.collections.new("M4Widebody"); sc.collection.children.link(COLL)
	body = build_body()
	P = Projector(bvh_of(body))
	objs = [body, build_kidneys(P), build_mirrors(P), build_wheel_wells(body)]
	objs += build_headlights(P) + build_intakes(P) + build_taillights(P) + build_glass(P) + build_shutlines(P)
	if STAGE >= 3:
		objs += build_rivets_and_seams(P) + [build_splitter(), build_skirts(), build_diffuser(), build_wing()]
		objs += build_exhausts() + build_vents(P) + build_roof(P) + build_rear_details(P)
	wheels = None
	if STAGE >= 4:
		wheels = build_wheels()
		objs += [o for o in COLL.objects if o.type == "MESH" and o.parent and o not in objs]
	else:
		objs += build_placeholder_wheels()
	good = True
	if wheels and not check_clearance(body, wheels):
		print("CHECK FAIL clearance"); good = False
	if STAGE >= 5:
		apply_finish(objs)
		wheel_parts_ = [o for o in objs if o.parent]
		objs = group_by_material(objs) + wheel_parts_
	good = check(objs) and good
	if not good:
		raise RuntimeError("CHECK FAIL")
	if DO_FBX:
		if STAGE < 5:
			raise RuntimeError("fbx needs stage 5")
		build_collision()
		export_fbx(os.path.join(HERE, "m4_widebody.fbx"))
		bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "m4_widebody.blend"))
		print("SAVED", os.path.join(HERE, "m4_widebody.blend"))
		export_fbx(os.path.join(HERE, "m4_widebody_light.fbx"), light=True)
	global WHEELS_OBJ
	WHEELS_OBJ = wheels
	if DO_RENDER:
		setup_render(sc)
		names = OPT.get("views", "front34,rear34,side,front,rear,top,side_steer,wheel").split(",")
		paths = render_views(sc, names)
		if "side" in names:
			paths.append(overlay_side(paths[names.index("side")]))
		if len(paths) >= 9:
			make_sheet(paths[:9])


main()
