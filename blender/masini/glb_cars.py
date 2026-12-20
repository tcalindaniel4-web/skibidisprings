# Meshy GLB cars -> Roblox-ready cars with separate wheels.
#   blender -b --python-exit-code 1 -P blender/masini/glb_cars.py
# Reads <Meshy project>/Roblox-Import/Cars/<Name>-roblox.glb (one fused mesh each) and writes
# <same folder>/split/<Id>.glb with Body and Wheel_FL/FR/RL/RR as separate meshes (so the game can spin
# and steer the wheels), plus check renders <Id>_check.png. Ids are the car Ids in src/shared/VehicleTuning.luau.
# The Meshy files face -X (front), +Y is the car's right side, ground at z 0. The wheels are found from the
# geometry: tyre contact patches on the ground give each axle's x/y, the tread ring gives the radius.
import bpy, os, math
import numpy as np
from mathutils import Vector

SRC = r"C:\Users\Adrian\OneDrive\Documents\Meshy\Projects\project_03ec055a-3af1-46c0-884b-cd228153cf2d\Roblox-Import\Cars"
OUT = os.path.join(SRC, "split")
CARS = {"Corvette": "CorvetteC8", "GClass": "GWagon", "Sedan": "Corolla"}


def log(*a):
	print("CARS", *a, flush=True)


def world_verts(ob):
	me = ob.data
	co = np.empty(len(me.vertices) * 3)
	me.vertices.foreach_get("co", co)
	co = co.reshape(-1, 3)
	m = np.array(ob.matrix_world)
	return co @ m[:3, :3].T + m[:3, 3]


def find_wheels(co):
	"""{key: (x, y_outer, y_inner, radius)} from the tyre contact patches and tread rings."""
	ground = co[:, 2].min()
	low = co[co[:, 2] < ground + 0.03]
	wheels = {}
	for key, sx, sy in (("FL", -1, -1), ("FR", -1, 1), ("RL", 1, -1), ("RR", 1, 1)):
		patch = low[(np.sign(low[:, 0]) == sx) & (np.sign(low[:, 1]) == sy)]
		xc = patch[:, 0].mean()
		y_in = np.abs(patch[:, 1]).min() - 0.03
		y_out = np.abs(patch[:, 1]).max() + 0.03
		side = co[(np.abs(co[:, 1]) > y_in) & (np.sign(co[:, 1]) == sy) & (np.abs(co[:, 0] - xc) < 0.6)]
		best, best_r = -1, 0.3
		for r in np.arange(0.22, 0.55, 0.005):
			d = np.hypot(side[:, 0] - xc, side[:, 2] - (ground + r))
			score = np.count_nonzero(np.abs(d - r) < 0.012) / r  # tread ring: points on the circle
			if score > best:
				best, best_r = score, r
		wheels[key] = (xc, sy, y_in, y_out, best_r, ground)
		log(key, "x %.3f y_in %.3f y_out %.3f radius %.3f" % (xc, sy * y_in, sy * y_out, best_r))
	return wheels


def split(ob, wheels):
	me = ob.data
	co = world_verts(ob)
	polys = me.polygons
	n = len(polys)
	starts = np.empty(n, int); polys.foreach_get("loop_start", starts)
	totals = np.empty(n, int); polys.foreach_get("loop_total", totals)
	loops = np.empty(len(me.loops), int); me.loops.foreach_get("vertex_index", loops)
	owner = np.full(n, "", dtype=object)
	for key, (xc, sy, y_in, y_out, r, ground) in wheels.items():
		cut = r * 1.04
		inside_v = (np.hypot(co[:, 0] - xc, co[:, 2] - (ground + r)) < cut) & (np.sign(co[:, 1]) == sy) \
			& (np.abs(co[:, 1]) > y_in - 0.06) & (np.abs(co[:, 1]) < y_out + 0.05)
		for i in range(n):
			if owner[i] == "" and inside_v[loops[starts[i]:starts[i] + totals[i]]].all():
				owner[i] = key
	parts = {}
	for key in wheels:
		mask = owner == key
		log(key, int(mask.sum()), "faces")
		bpy.ops.object.select_all(action="DESELECT")
		ob.select_set(True)
		bpy.context.view_layer.objects.active = ob
		before = set(bpy.data.objects)
		bpy.ops.object.mode_set(mode="EDIT")
		bpy.ops.mesh.select_mode(type="FACE")
		bpy.ops.mesh.select_all(action="DESELECT")
		bpy.ops.object.mode_set(mode="OBJECT")
		cur = np.array([owner[i] == key for i in range(len(ob.data.polygons))])
		ob.data.polygons.foreach_set("select", cur)
		bpy.ops.object.mode_set(mode="EDIT")
		bpy.ops.mesh.separate(type="SELECTED")
		bpy.ops.object.mode_set(mode="OBJECT")
		new = [o for o in bpy.data.objects if o not in before][0]
		new.name = new.data.name = "Wheel_" + key
		parts[key] = new
		owner = owner[~mask]  # faces left in the body, same order
	ob.name = ob.data.name = "Body"
	return parts


def origin_to(ob, point):
	bpy.context.scene.cursor.location = point
	bpy.ops.object.select_all(action="DESELECT")
	ob.select_set(True)
	bpy.context.view_layer.objects.active = ob
	bpy.ops.object.origin_set(type="ORIGIN_CURSOR")


def render(path):
	scene = bpy.context.scene
	scene.render.resolution_x, scene.render.resolution_y = 1000, 500
	if not scene.world:
		scene.world = bpy.data.worlds.new("w")
	scene.world.use_nodes = True
	scene.world.node_tree.nodes["Background"].inputs[1].default_value = 2.0
	cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
	scene.collection.objects.link(cam)
	scene.camera = cam
	cam.location = (-5.5, -6.5, 2.6)
	direction = Vector((0, 0, 0.5)) - cam.location
	cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
	cam.data.lens = 40
	scene.render.filepath = path
	bpy.ops.render.render(write_still=True)
	bpy.data.objects.remove(cam)


def main():
	os.makedirs(OUT, exist_ok=True)
	for name, car_id in CARS.items():
		bpy.ops.wm.read_factory_settings(use_empty=True)
		bpy.ops.import_scene.gltf(filepath=os.path.join(SRC, name + "-roblox.glb"))
		ob = [o for o in bpy.context.scene.objects if o.type == "MESH"][0]
		# apply any import transform so world = mesh coordinates
		bpy.ops.object.select_all(action="DESELECT")
		ob.select_set(True)
		bpy.context.view_layer.objects.active = ob
		bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
		bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
		for o in list(bpy.context.scene.objects):
			if o.type != "MESH":
				bpy.data.objects.remove(o)
		log("==", name, "->", car_id, len(ob.data.polygons), "faces")
		wheels = find_wheels(world_verts(ob))
		parts = split(ob, wheels)
		for key, w in parts.items():
			xc, sy, y_in, y_out, r, ground = wheels[key]
			origin_to(w, (xc, sy * (y_in + y_out) / 2, ground + r))
			if len(w.data.polygons) < 100:
				raise RuntimeError("%s %s: only %d faces cut out" % (car_id, key, len(w.data.polygons)))
		origin_to(ob, (0, 0, 0))
		# show the cut: front wheels steered 25 degrees, the rest lifted a little
		for key in ("FL", "FR"):
			parts[key].rotation_euler[2] = math.radians(25)
		render(os.path.join(OUT, car_id + "_check.png"))
		for key in ("FL", "FR"):
			parts[key].rotation_euler[2] = 0
		bpy.ops.object.select_all(action="SELECT")
		bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, car_id + ".glb"), export_format="GLB", use_selection=True)
		log("wrote", car_id, {k: len(p.data.polygons) for k, p in parts.items()}, "body", len(ob.data.polygons))


main()
