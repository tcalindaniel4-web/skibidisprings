# Test: a small pastel 80s beach building, built from Python (run with blender --background --python)
import bpy, math, os, sys
out = os.path.dirname(os.path.abspath(__file__))
bpy.ops.wm.read_factory_settings(use_empty=True)
S = 0.28  # 1 stud ~ 0.28 m

def mat(name, rgb, emit=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.diffuse_color = (*rgb, 1)  # viewport/Workbench colour
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*rgb, 1)
    b.inputs["Roughness"].default_value = 0.7
    if emit:
        b.inputs["Emission Color"].default_value = (*rgb, 1)
        b.inputs["Emission Strength"].default_value = emit
    return m

def box(name, size, loc, m):
    bpy.ops.mesh.primitive_cube_add(size=1, location=[v * S for v in loc])
    o = bpy.context.object
    o.name = name
    o.scale = [v * S for v in size]
    bpy.ops.object.transform_apply(scale=True)
    o.data.materials.append(m)
    return o

pink = mat("Tencuiala_Roz", (0.95, 0.62, 0.72))
white = mat("Alb", (0.95, 0.95, 0.93))
glass = mat("Geam", (0.35, 0.75, 0.9))
neon = mat("Neon_Cyan", (0.1, 0.95, 1.0), emit=6)
w, d, floors, fh = 40, 24, 3, 12
box("Corp", (w, d, floors * fh), (0, 0, floors * fh / 2), pink)
box("Acoperis", (w + 2, d + 2, 1.5), (0, 0, floors * fh + 0.75), white)
for f in range(floors):
    z = f * fh + fh / 2 + 1
    box(f"Brau_{f}", (w + 0.6, d + 0.6, 0.8), (0, 0, f * fh), white)
    for i in range(5):
        x = -w / 2 + 4 + i * 8
        box(f"Geam_{f}_{i}", (5, 0.4, 6), (x, -d / 2 - 0.1, z), glass)
box("Firma_Neon", (24, 0.6, 2.5), (0, -d / 2 - 0.4, floors * fh - 1.5), neon)
box("Usa", (6, 0.4, 8), (0, -d / 2 - 0.15, 4), white)

# render a preview (Workbench, fast) with camera + sun
bpy.ops.object.camera_add(location=(28 * S * 2.2, -40 * S * 2.2, 30 * S * 1.6))
cam = bpy.context.object
direction = bpy.context.scene.cursor.location.copy()
target = (0, 0, floors * fh / 2 * S)
import mathutils
v = mathutils.Vector(target) - cam.location
cam.rotation_euler = v.to_track_quat('-Z', 'Y').to_euler()
sc = bpy.context.scene
sc.camera = cam
sc.render.engine = 'BLENDER_WORKBENCH'
sc.display.shading.light = 'STUDIO'
sc.display.shading.color_type = 'MATERIAL'
sc.display.shading.show_shadows = True
sc.render.resolution_x, sc.render.resolution_y = 900, 700
sc.render.filepath = os.path.join(out, "test_cladire.png")
bpy.ops.render.render(write_still=True)

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out, "test_cladire.blend"))
bpy.ops.object.select_all(action='DESELECT')
for o in bpy.data.objects:
    if o.type == 'MESH':
        o.select_set(True)
bpy.ops.export_scene.fbx(filepath=os.path.join(out, "test_cladire.fbx"), use_selection=True, apply_unit_scale=True)
tris = sum(len(p.vertices) - 2 for o in bpy.data.objects if o.type == 'MESH' for p in o.data.polygons)
print("DONE tris=", tris)
