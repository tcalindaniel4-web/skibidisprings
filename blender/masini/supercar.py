# Supercar: turns the owner's Meshy AI car (one fused 1.2M-triangle mesh) into a Roblox-ready car.
#   blender -b --python-exit-code 1 -P blender/masini/supercar.py [-- render]
# Output (next to this script): supercar.fbx, supercar.blend, supercar_tex/*.png, preview/supercar_*.png
# Pieces: Body_1..Body_N (under 20k triangles each) and Wheel_FL/FR/RL/RR (separate, so they can spin
# and steer). Front faces Blender +Y (= Roblox -Z, LookVector), right side +X, ground at z 0, origin at
# the middle of the wheelbase. Units: metres (the game rescales the model to 17.1 studs).
import bpy, bmesh, os, sys, math
import numpy as np
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
SRC = os.path.join(ROOT, "masini", "Meshy_AI_Purple_Sports_Coupe_20261216_image-to-3d-texture_fbx")
NAME = "Meshy_AI_Purple_Sports_Coupe_20261216_image-to-3d-texture"
TEX_OUT = os.path.join(HERE, "supercar_tex")
PREVIEW = os.path.join(ROOT, "preview")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []

LENGTH = 4.79          # metres, same as the M4
MAX_TRIS = 19000       # Roblox limit is 20k per MeshPart
BODY_TRIS = 52000      # whole body after reduction
WHEEL_TRIS = 3500      # each wheel after reduction
TEX_SIZE = 1024

# Wheels, in the Meshy file's own units/axes (front = -X, right side = +Y), measured from slices.
WHEEL_X = 0.548        # axles at x = -0.548 (front) and +0.548 (rear)
WHEEL_Z = -0.131       # axle height
WHEEL_R = 0.146        # cut radius (tyre ~0.14, wheel-arch lip starts ~0.16)
WHEEL_Y_IN = 0.265     # tyre inner face; the wheel-well liner is inside this


def log(*a):
	print("SUPERCAR", *a, flush=True)


def tris(ob):
	return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def select_only(obs):
	bpy.ops.object.select_all(action="DESELECT")
	for o in obs:
		o.select_set(True)
	bpy.context.view_layer.objects.active = obs[0]


def separate_faces(ob, face_mask, name):
	"""Move the faces where face_mask is True into a new object called name."""
	me = ob.data
	select_only([ob])
	before = set(bpy.data.objects)
	bpy.ops.object.mode_set(mode="EDIT")
	bpy.ops.mesh.select_mode(type="FACE")
	bpy.ops.mesh.select_all(action="DESELECT")
	bpy.ops.object.mode_set(mode="OBJECT")
	me.vertices.foreach_set("select", np.zeros(len(me.vertices), bool))
	me.edges.foreach_set("select", np.zeros(len(me.edges), bool))
	me.polygons.foreach_set("select", face_mask)
	bpy.ops.object.mode_set(mode="EDIT")
	bpy.ops.mesh.separate(type="SELECTED")
	bpy.ops.object.mode_set(mode="OBJECT")
	new = [o for o in bpy.data.objects if o not in before][0]
	for o in (ob, new):  # drop vertices/edges left without faces
		select_only([o])
		bpy.ops.object.mode_set(mode="EDIT")
		bpy.ops.mesh.select_all(action="SELECT")
		bpy.ops.mesh.delete_loose()
		bpy.ops.object.mode_set(mode="OBJECT")
	new.name = name
	new.data.name = name
	return new


def face_data(ob):
	me = ob.data
	co = np.empty(len(me.vertices) * 3)
	me.vertices.foreach_get("co", co)
	co = co.reshape(-1, 3)
	n = len(me.polygons)
	loop_start = np.empty(n, int)
	loop_total = np.empty(n, int)
	me.polygons.foreach_get("loop_start", loop_start)
	me.polygons.foreach_get("loop_total", loop_total)
	verts = np.empty(len(me.loops), int)
	me.loops.foreach_get("vertex_index", verts)
	return co, loop_start, loop_total, verts


def decimate(ob, target):
	t = tris(ob)
	if t <= target:
		return
	m = ob.modifiers.new("Reduce", "DECIMATE")
	m.ratio = target / t
	m.use_collapse_triangulate = True
	select_only([ob])
	bpy.ops.object.modifier_apply(modifier=m.name)


def shrink_textures():
	os.makedirs(TEX_OUT, exist_ok=True)
	for img in bpy.data.images:
		if img.size[0] == 0:
			continue
		role = "color"
		low = img.name.lower()
		if "metal" in low:
			role = "metallic"
		elif "rough" in low:
			role = "roughness"
		elif img.name == "Image_2" or "normal" in low:
			role = "normal"
		if img.size[0] > TEX_SIZE:
			img.scale(TEX_SIZE, TEX_SIZE)
		path = os.path.join(TEX_OUT, f"supercar_{role}.png")
		img.filepath_raw = path
		img.file_format = "PNG"
		img.save()
		img.name = f"supercar_{role}"
		log("texture", role, tuple(img.size), os.path.relpath(path, ROOT))


def main():
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bpy.ops.import_scene.fbx(filepath=os.path.join(SRC, NAME + ".fbx"))
	src = [o for o in bpy.context.scene.objects if o.type == "MESH"][0]
	src.name = "Body"
	select_only([src])
	bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
	log("imported", tris(src), "triangles")

	# --- cut the four wheels out (all-vertices-inside test on a cylinder around each axle)
	wheels = {}
	for key, wx, side in [("FR", -WHEEL_X, 1), ("FL", -WHEEL_X, -1), ("RR", WHEEL_X, 1), ("RL", WHEEL_X, -1)]:
		co, ls, lt, lv = face_data(src)
		inside = (np.hypot(co[:, 0] - wx, co[:, 2] - WHEEL_Z) < WHEEL_R) & (co[:, 1] * side > WHEEL_Y_IN)
		ok_loop = inside[lv]
		face_in = np.minimum.reduceat(ok_loop.astype(np.int8), ls).astype(bool)
		w = separate_faces(src, face_in, "Wheel_" + key)
		wheels[key] = w
		log("wheel", key, tris(w), "triangles cut out")

	# --- turn to face +Y, scale to real size, ground at 0, origin mid-wheelbase
	everything = [src] + list(wheels.values())
	mn = np.array([1e9] * 3)
	mx = -mn
	for o in everything:
		co, *_ = face_data(o)
		mn = np.minimum(mn, co.min(0))
		mx = np.maximum(mx, co.max(0))
	s = LENGTH / (mx[0] - mn[0])
	M = Matrix.Scale(s, 4) @ Matrix.Rotation(-math.pi / 2, 4, "Z")  # x -> -y (front -X -> +Y)
	M = Matrix.Translation((0, 0, -mn[2] * s)) @ M
	for o in everything:
		o.data.transform(M)
		o.data.update()
	log("scale", round(s, 4))

	# --- reduce
	for w in wheels.values():
		decimate(w, WHEEL_TRIS)
	decimate(src, BODY_TRIS)

	# --- split the body along its length into pieces under MAX_TRIS
	n = math.ceil(tris(src) / (MAX_TRIS * 0.92))
	co, ls, lt, lv = face_data(src)
	cy = np.add.reduceat(co[lv, 1], ls) / lt  # face centre along the length
	order = np.sort(cy)
	cuts = [order[int(len(order) * k / n)] for k in range(1, n)]
	bins = np.digitize(cy, cuts)
	pieces = []
	for k in range(n - 1, 0, -1):
		co, ls, lt, lv = face_data(src)
		cy = np.add.reduceat(co[lv, 1], ls) / lt
		bins = np.digitize(cy, cuts)
		pieces.append(separate_faces(src, bins == k, f"Body_{k + 1}"))
	src.name = "Body_1"
	src.data.name = "Body_1"
	pieces.append(src)

	# --- origins at each piece's own centre (wheels: the axle)
	for o in pieces + list(wheels.values()):
		select_only([o])
		bpy.ops.object.origin_set(type="ORIGIN_GEOMETRY", center="BOUNDS")

	shrink_textures()

	# --- checks
	bad = []
	total = 0
	for o in sorted(pieces + list(wheels.values()), key=lambda o: o.name):
		t = tris(o)
		total += t
		log(f"piece {o.name:9s} tris {t:6d}  centre {tuple(round(v, 3) for v in o.location)}  size {tuple(round(v, 3) for v in o.dimensions)}")
		if t > 20000:
			bad.append(o.name + " over 20k triangles")
	for f, r in [("FL", "FR"), ("RL", "RR")]:
		a, b = wheels[f].location, wheels[r].location
		if abs(a.x + b.x) > 0.01 or abs(a.y - b.y) > 0.01 or abs(a.z - b.z) > 0.01:
			bad.append(f"{f}/{r} not mirror images: {a} vs {b}")
	if wheels["FL"].location.y <= 0 or wheels["FL"].location.x >= 0:
		bad.append("FL is not front-left")
	for w in wheels.values():
		d = w.dimensions
		if not (0.55 < d.z < 0.85 and 0.2 < d.x < 0.45):
			bad.append(f"{w.name} has an odd size {tuple(d)}")
	log("total tris", total)
	if bad:
		raise RuntimeError("; ".join(bad))
	log("CHECK PASS")

	bpy.ops.object.select_all(action="SELECT")
	bpy.ops.export_scene.fbx(filepath=os.path.join(HERE, "supercar.fbx"), use_selection=True, object_types={"MESH"},
	                         apply_unit_scale=True, path_mode="COPY", embed_textures=True)
	bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "supercar.blend"))
	log("EXPORTED", os.path.join(HERE, "supercar.fbx"), os.path.getsize(os.path.join(HERE, "supercar.fbx")) // 1024, "KB")

	if "render" in ARGS:
		render(wheels)


def render(wheels):
	sc = bpy.context.scene
	sc.render.engine = "BLENDER_EEVEE"
	sc.render.resolution_x, sc.render.resolution_y = 1280, 720
	sc.view_settings.view_transform = "Standard"
	w = bpy.data.worlds.new("W")
	sc.world = w
	w.color = (0.32, 0.32, 0.34)
	ld = bpy.data.lights.new("Sun", "SUN")
	ld.energy = 3.5
	lo = bpy.data.objects.new("Sun", ld)
	sc.collection.objects.link(lo)
	lo.rotation_euler = (0.8, 0.2, 2.2)
	cd = bpy.data.cameras.new("Cam")
	cam = bpy.data.objects.new("Cam", cd)
	sc.collection.objects.link(cam)
	sc.camera = cam
	os.makedirs(PREVIEW, exist_ok=True)
	# turn the front wheels 25 degrees about their own axle centre, to show they are separate
	for k in ("FL", "FR"):
		o = wheels[k]
		o.rotation_euler.z = math.radians(25)
	for name, loc, ortho in [("front34", (4.6, 5.4, 1.9), False), ("rear34", (-4.6, -5.4, 2.1), False),
	                         ("side", (9, 0, 0.7), True), ("top", (0, 0, 9), True)]:
		cam.location = Vector(loc)
		target = Vector((0, 0, 0.6)) if not ortho else Vector((0, 0, loc[2] if name == "side" else 0))
		cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
		cd.type = "ORTHO" if ortho else "PERSP"
		cd.ortho_scale = 5.4
		cd.lens = 40
		sc.render.filepath = os.path.join(PREVIEW, f"supercar_{name}.png")
		bpy.ops.render.render(write_still=True)
		log("render", sc.render.filepath)


main()
