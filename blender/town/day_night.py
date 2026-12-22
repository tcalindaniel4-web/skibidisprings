"""Time of day for the Meshy town map (Town-Map-v3.blend).

  blender -b Town-Map-v3.blend --python-exit-code 1 -P day_night.py -- <out.blend> [start hour, default 22]

One control: Scene properties > Custom Properties > "Time" (hours, 0-24). Everything follows it through
drivers (simple expressions, so they run without enabling Python scripts in Blender):
  - the sun's direction, strength and colour (warm at sunrise and sunset, white at noon)
  - the sky: clear physical sky by day, deep purple at night, blended through dusk
  - every lamp, lantern, glow light and neon/window emission switches on at dusk and off at dawn
    on ONE shared curve ("Lamps"), so nothing is ever out of step
  - purple and red street washes over every street lamp (night vibe), on the same curve
  - the night-only moonlight rig fades with the dark ("Night")
  - the wet asphalt dries off a bit in daylight
The derived values live on the empty "Time of day" (Elevation, Night, Lamps, Warm) so you can see them.
Re-running is safe: base strengths are stored once on each light / socket and reused.
"""
import math
import sys

import bpy
from mathutils import Vector

ARGS = sys.argv[sys.argv.index("--") + 1:]
OUT = ARGS[0]
START = float(ARGS[1]) if len(ARGS) > 1 else 22.0
sc = bpy.context.scene


def log(*a):
    print("DAYNIGHT", *a)


# ------------------------------------------------------------------ curves (degrees / 0..1)
# sun elevation: rises 06:00, peaks 60 deg at 12:00, sets 18:00
ELEV = "60*sin(pi*(t-6)/12)"
# lamps: start coming on when the sun drops under 6 deg, fully on at the horizon (and the reverse at dawn)
LAMPS = f"min(max((6-({ELEV}))/6,0),1)"
# night: sky/moonlight fully night once the sun is 8 deg under the horizon, fully day above 4 deg
NIGHT = f"min(max((4-({ELEV}))/12,0),1)"
# warmth of the sun: 0 = golden (low sun), 1 = white (high sun)
WARM = f"min(max(({ELEV})/25,0),1)"

NON_SIMPLE = []


def drive(owner, path, expr, variables, index=-1):
    try:
        owner.driver_remove(path, index)
    except TypeError:
        pass
    fc = owner.driver_add(path, index) if index >= 0 else owner.driver_add(path)
    for m in list(fc.modifiers):
        fc.modifiers.remove(m)
    d = fc.driver
    d.type = "SCRIPTED"
    for name, idt, idv, dp in variables:
        v = d.variables.new()
        v.name, v.type = name, "SINGLE_PROP"
        v.targets[0].id_type = idt
        v.targets[0].id = idv
        v.targets[0].data_path = dp
    d.expression = expr
    if not d.is_simple_expression:
        NON_SIMPLE.append((owner, path, expr))
    return d


def clock_holder():
    col = bpy.data.collections.get("Time of day") or bpy.data.collections.new("Time of day")
    if col.name not in sc.collection.children:
        sc.collection.children.link(col)
    sc["Time"] = sc.get("Time", START) if "Time" in sc else START
    ui = sc.id_properties_ui("Time")
    ui.update(min=0.0, max=24.0, soft_min=0.0, soft_max=24.0, step=25, precision=2,
              description="Time of day in hours. Sun, sky, lamps and neon all follow it")
    h = bpy.data.objects.get("Time of day")
    if h is None:
        h = bpy.data.objects.new("Time of day", None)
        h.empty_display_type = "SPHERE"
        h.location = (0, 0, 40)
        col.objects.link(h)
    t = [("t", "SCENE", sc, '["Time"]')]
    for key, expr, desc in (("Elevation", ELEV, "Sun elevation in degrees (driven by Scene > Time)"),
                            ("Lamps", LAMPS, "0 = lamps and neon off, 1 = on (driven by Scene > Time)"),
                            ("Night", NIGHT, "0 = day sky, 1 = night sky (driven by Scene > Time)"),
                            ("Warm", WARM, "0 = golden low sun, 1 = white high sun (driven by Scene > Time)")):
        h[key] = 0.0
        h.id_properties_ui(key).update(description=desc)
        drive(h, f'["{key}"]', expr, t)
    return col, h


def var(h, key, name=None):
    return (name or key.lower(), "OBJECT", h, f'["{key}"]')


# ------------------------------------------------------------------ sun + sky
def build_sun(col, h):
    sun = bpy.data.objects.get("Sun")
    if sun is None:
        sd = bpy.data.lights.new("Sun", "SUN")
        sun = bpy.data.objects.new("Sun", sd)
        col.objects.link(sun)
    sd = sun.data
    sd.angle = math.radians(1.2)
    sd.use_shadow = True
    t = [("t", "SCENE", sc, '["Time"]')]
    # light travels along the sun's -Z: tilt down by the elevation, turn with the clock
    # (east at 06:00, south = -Y at 12:00 so the motel and shop fronts get the midday sun, west at 18:00)
    drive(sun, "rotation_euler", f"pi/2-radians(max({ELEV},0))", t, 0)
    drive(sun, "rotation_euler", "0", t, 1)
    drive(sun, "rotation_euler", "pi*(12-t)/12", t, 2)
    drive(sd, "energy", "4.6*min(max((elevation+1)/9,0),1)", [var(h, "Elevation")])
    w = [var(h, "Warm")]
    drive(sd, "color", "1", w, 0)
    drive(sd, "color", "0.55+0.37*warm", w, 1)
    drive(sd, "color", "0.3+0.45*warm", w, 2)
    return sun


def build_sky(h):
    """Designed sky: blue gradient by day, orange/violet when the sun is low, deep purple at night."""
    w = sc.world
    nt = w.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    N = nt.nodes.new

    def ramp(name, loc, stops):
        r = N("ShaderNodeValToRGB")
        r.name = r.label = name
        r.location = loc
        els = r.color_ramp.elements
        els[0].position, els[0].color = stops[0][0], (*stops[0][1], 1)
        els[1].position, els[1].color = stops[-1][0], (*stops[-1][1], 1)
        for pos, c in stops[1:-1]:
            e = els.new(pos)
            e.color = (*c, 1)
        return r

    coord = N("ShaderNodeTexCoord")
    coord.location = (-1000, 0)
    sep = N("ShaderNodeSeparateXYZ")
    sep.location = (-800, 0)
    nt.links.new(coord.outputs["Generated"], sep.inputs[0])   # world "Generated" = view direction
    day = ramp("Day sky (horizon -> zenith)", (-550, 250),
               [(0.0, (0.62, 0.80, 1.0)), (0.15, (0.30, 0.56, 0.98)), (0.55, (0.05, 0.24, 0.86))])
    gold = ramp("Sunset sky (horizon -> zenith)", (-550, -50),
                [(0.0, (1.0, 0.42, 0.14)), (0.12, (0.95, 0.3, 0.32)), (0.45, (0.33, 0.2, 0.55))])
    for r in (day, gold):
        nt.links.new(sep.outputs["Z"], r.inputs["Fac"])
    mixc = N("ShaderNodeMix")
    mixc.data_type = "RGBA"
    mixc.name = mixc.label = "Low sun tint"
    mixc.location = (-250, 150)
    nt.links.new(day.outputs["Color"], mixc.inputs[6])
    nt.links.new(gold.outputs["Color"], mixc.inputs[7])
    bg_day = N("ShaderNodeBackground")
    bg_day.name = bg_day.label = "Day background"
    bg_day.location = (0, 150)
    nt.links.new(mixc.outputs[2], bg_day.inputs["Color"])
    night = N("ShaderNodeBackground")
    night.name = night.label = "Night background (purple)"
    night.location = (0, -100)
    night.inputs["Color"].default_value = (0.13, 0.045, 0.3, 1.0)
    night.inputs["Strength"].default_value = 0.42
    mix = N("ShaderNodeMixShader")
    mix.name = mix.label = "Day / night"
    mix.location = (250, 0)
    out = N("ShaderNodeOutputWorld")
    out.location = (480, 0)
    nt.links.new(bg_day.outputs["Background"], mix.inputs[1])
    nt.links.new(night.outputs["Background"], mix.inputs[2])
    nt.links.new(mix.outputs["Shader"], out.inputs["Surface"])
    drive(mixc.inputs[0], "default_value", "1-warm", [var(h, "Warm")])
    drive(bg_day.inputs["Strength"], "default_value", "0.85*(1-night)", [var(h, "Night")])
    drive(mix.inputs["Fac"], "default_value", "night", [var(h, "Night")])
    w.name = "Time of day sky"


# ------------------------------------------------------------------ lamps, neon, washes
NIGHT_RIG = ("Blue moonlight key", "Cool front fill")
ALWAYS_ON = ("Lobby screen", "Blue crew", "Green crew", "Pink crew", "Vending glow", "Crown gold", "Shark",
             "Sunglasses", "Awning", "Interior")   # screens, icons, decor glints, shop interiors: not lamps
INTERIOR = "Interior"   # poi_interiors.py names shop lights and glows like this: they stay on all day
WASH_COL = ((0.62, 0.12, 1.0), (1.0, 0.07, 0.16))   # purple, red


def build_lights(h, col):
    n_lamp = n_rig = 0
    for ld in bpy.data.lights:
        if ld.type == "SUN" or ld.get("time_of_day") == "wash":
            continue
        users = [o for o in bpy.data.objects if o.data is ld]
        name = users[0].name if users else ld.name
        if name.startswith(INTERIOR):
            continue
        if "base_energy" not in ld:
            ld["base_energy"] = ld.energy
        base = ld["base_energy"]
        if name.startswith(NIGHT_RIG):
            drive(ld, "energy", f"{base:.4f}*night", [var(h, "Night")])
            n_rig += 1
        else:
            drive(ld, "energy", f"{base:.4f}*lamps", [var(h, "Lamps")])
            n_lamp += 1
    log("lights on the lamp curve:", n_lamp, "| night-only rig:", n_rig)


def build_emission(h):
    n = 0
    for m in bpy.data.materials:
        if not m.node_tree or m.name.startswith(ALWAYS_ON):
            continue
        for node in m.node_tree.nodes:
            if node.type == "BSDF_PRINCIPLED":
                sock = node.inputs["Emission Strength"]
                col = node.inputs["Emission Color"]
                if sock.is_linked:
                    continue
                if sock.default_value <= 0 and "base_emission" not in m:
                    continue
                if not col.is_linked and max(col.default_value[:3]) <= 0:
                    continue
            elif node.type == "EMISSION":
                sock = node.inputs["Strength"]
                if sock.is_linked:
                    continue
            else:
                continue
            key = f"base_emission_{node.name}"
            if key not in m:
                m[key] = sock.default_value
            drive(sock, "default_value", f"{m[key]:.4f}*lamps", [var(h, "Lamps")])
            n += 1
    log("glowing materials on the lamp curve:", n)


def street_lamps():
    """Lens centre of every street lamp, and which way its arm points (towards the road)."""
    out = []
    for o in sc.objects:
        if o.name.startswith("Street lamp lens"):
            pole = sc.objects.get(o.name.replace("lens", "pole"))
            if pole is None:
                continue
            lens = o.matrix_world @ (sum((Vector(c) for c in o.bound_box), Vector()) / 8)
            base = pole.matrix_world @ (sum((Vector(c) for c in pole.bound_box), Vector()) / 8)
            d = (lens - base).xy
            out.append((lens, d.normalized() if d.length > 1e-3 else Vector((0, 0))))
    return out


def build_washes(h, col):
    for o in [o for o in col.objects if o.name.startswith("Night wash")]:
        bpy.data.objects.remove(o, do_unlink=True)
    spots = []
    for lens, d in street_lamps():
        p = lens.xy + d * 3.2          # over the road, past the lamp head
        if abs(p.x) < 3.5:             # boulevard: one wash on the centre line per lamp pair
            p.x = 0.0
        if any((p - q).length < 1.5 for q in spots):
            continue
        spots.append(p)
    spots.sort(key=lambda v: (round(v.y), v.x))
    for i, p in enumerate(spots):
        ld = bpy.data.lights.new(f"Night wash {i:02d}", "AREA")
        ld["time_of_day"] = "wash"
        ld.shape, ld.size = "DISK", 5.0
        ld.color = WASH_COL[i % 2]
        ld.use_shadow = False
        if hasattr(ld, "spread"):
            ld.spread = math.radians(120)
        o = bpy.data.objects.new(f"Night wash {i:02d} {'purple' if i % 2 == 0 else 'red'}", ld)
        o.location = (p.x, p.y, 6.0)
        col.objects.link(o)
        drive(ld, "energy", f"{1500 if i % 2 == 0 else 2100}*lamps", [var(h, "Lamps")])   # red reads darker
    log("purple/red street washes:", len(spots))


def dry_asphalt(h):
    """Wet look at night, drier by day: add roughness after whatever feeds it."""
    n = 0
    for m in bpy.data.materials:
        if not m.node_tree or "asphalt" not in m.name.lower():
            continue
        nt = m.node_tree
        for node in list(nt.nodes):
            if node.type != "BSDF_PRINCIPLED":
                continue
            sock = node.inputs["Roughness"]
            add = nt.nodes.get("Dry by day")
            if add is None:
                add = nt.nodes.new("ShaderNodeMath")
                add.name = add.label = "Dry by day"
                add.operation = "ADD"
                add.use_clamp = True
                add.location = (node.location.x - 200, node.location.y - 300)
                if sock.is_linked:
                    src = sock.links[0].from_socket
                    nt.links.remove(sock.links[0])
                    nt.links.new(src, add.inputs[0])
                else:
                    add.inputs[0].default_value = sock.default_value
                nt.links.new(add.outputs[0], sock)
            drive(add.inputs[1], "default_value", "0.45*(1-night)", [var(h, "Night")])
            n += 1
    log("asphalt materials drying by day:", n)


def exposure(h):
    """A little brighter by day (the town's materials were made for night)."""
    if "base_exposure" not in sc:
        sc["base_exposure"] = sc.view_settings.exposure
    drive(sc.view_settings, "exposure", f"{sc['base_exposure']:.3f}+0.35*(1-night)", [var(h, "Night")])


col, h = clock_holder()
build_sun(col, h)
build_sky(h)
build_lights(h, col)
build_emission(h)
build_washes(h, col)
dry_asphalt(h)
exposure(h)
if hasattr(sc.eevee, "shadow_pool_size"):
    sc.eevee.shadow_pool_size = "1024"
sc["Time"] = START
sc.frame_set(sc.frame_current)   # re-evaluate the drivers for the start hour
log("non-simple driver expressions:", len(NON_SIMPLE), [e for _, _, e in NON_SIMPLE][:3])
log("Time", sc["Time"], "-> elevation", round(h["Elevation"], 1), "lamps", round(h["Lamps"], 2),
    "night", round(h["Night"], 2))
bpy.ops.wm.save_as_mainfile(filepath=OUT, copy=False)
log("saved", OUT)
if NON_SIMPLE:
    raise SystemExit("some driver expressions need Python auto-run")
