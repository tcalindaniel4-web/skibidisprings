# M4 G82 Widebody Car Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A game-ready purple M4 G82 widebody built by a Blender script from the owner's references, imported into Roblox Studio.

**Architecture:** `m4_trace.py` turns the side and front references into a numeric profile (JSON, metres). `m4_widebody.py` builds the car from that profile in stages (body → kit → wheels → materials), runs numeric checks, renders the 7 views and a sheet, and exports the FBX. A small Luau module prepares the imported model in the game (collision, hierarchy, wheel pivots).

**Tech Stack:** Blender 5.3.1 Python (bpy, bmesh, numpy), Eevee renders, FBX export; Luau (Rojo) for the game side.

**Spec:** `docs/superpowers/specs/2026-12-16-m4-widebody-car-design.md`

## Global Constraints
- Blender: `C:/Program Files (x86)/Steam/steamapps/common/Blender/blender.exe --background --python <script> -- <args>`.
- 1 Blender unit = 1 m. Length 4.794, wheelbase 2.857, height 1.393, stock width 1.887, arches +0.06 per side, tyre Ø ≈ 0.68.
- Axes: X = car length (+X forward), Y = width (left +Y), Z = up; ground at Z = 0; origin under the middle of the wheelbase.
- Model is exactly mirror-symmetric in Y (built as a half and mirrored), except nothing.
- Palette: rim `#1F2126`, bronze ring `#3D382B`, tyre `#16181B`, caliper `#C89B32`, paint ≈ `#8E4FC9`.
- Roblox: ≤ 20k triangles per exported object, ≤ 45k for the whole car; one material per exported object.
- No BMW badges, roundels or "M" logos.
- FBX: `apply_unit_scale=True, apply_scale_options="FBX_SCALE_ALL", axis_forward="-Z", axis_up="Y", path_mode="COPY", embed_textures=True`; Studio import with Scale Unit CM (→ ~17.1 studs long).

## Review Focus
- Proportions drifting from the side reference: the render overlay must match the traced outline (checked in Task 2/6).
- Wheels not centred in arches / tyre poking through a fender when steered 30°: `check()` measures clearance (Task 4).
- Asymmetry (grille, lights, wing off-centre): `check()` mirror test (Task 2).
- Triangle budget blown by subdivision: `check()` prints per-object and total triangles and fails above budget (Task 5).
- Imported model in Studio at the wrong size or wheels rotating about the wrong axis: Task 7 import check.

---

### Task 1: Trace the references

**Files:** Create `blender/masini/m4_trace.py`; output `blender/masini/m4_profile.json`, `preview/m4_trace_side.png`, `preview/m4_trace_front.png`.

**Interfaces:** Produces `m4_profile.json`:
`{"side": {"top": [[x,z],...], "bottom": [[x,z],...], "wheels": [[xf,zf,r],[xr,zr,r]], "front_x": f, "rear_x": f, "greenhouse": [[x,z],...]}, "front": {"half_width": [[z,w],...]}}` in metres, car frame of the Global Constraints.

- [ ] Body mask by colour (purple/magenta hue, saturation > 0.25) and dark-parts mask (carbon, tyres: value 0.08–0.35 inside the car's bounding box), per column top and bottom edges.
- [ ] Wheel centres: fit circles to the tyre/rim region under the arches; scale so their distance = 2.857 m; check the resulting length ≈ 4.794 ± 3 % and height ≈ 1.393 ± 4 % and print them.
- [ ] Front view: half-width per height, scaled so the widest body point = 1.887/2 + 0.06.
- [ ] Overlay PNGs (traced lines drawn on the reference). Run → Expected: printed `wheelbase 2.857 length ~4.79 height ~1.39`, overlays hug the drawing.
- [ ] Commit.

### Task 2: Base body

**Files:** Create `blender/masini/m4_widebody.py` (args: `stage=<1-5>`, `render`, `fbx`).

**Interfaces:** Consumes `m4_profile.json`. Produces `build_body(prof) -> dict[str, Object]` (Paint shell, Glass, Grille, Lights) and `check(objs) -> bool` (prints dims, symmetry error, triangles).

- [ ] Body = loft of cross-sections every ~5 cm along X between `front_x` and `rear_x`: each section is a half-profile from sill to roof, its height from the traced top/bottom, its width from the front half-width table, with tumblehome above the belt line; mirrored, subdivision level 1–2 applied, shade smooth with auto-smooth.
- [ ] Greenhouse from the traced window line; glass meshes inset 3 mm; wheel openings cut as arcs around the traced centres (radius tyre + 0.05).
- [ ] Kidney grille (two tall rounded frames with slats), headlights (angular units with two LED "C" rings each), L-shaped taillights, door/bonnet/boot panel grooves 6 mm.
- [ ] `check()`: overall dims vs constraints ±3 %, mirror error < 2 mm, no object > 20k triangles.
- [ ] `stage=2 render` → side, front, 3/4 renders + side overlay on the reference (`preview/m4_s2_*.png`). Inspect against refs; fix before continuing. Commit.

### Task 3: Widebody kit

- [ ] Over-fenders front and rear (+0.06 m), with ~12 rivets each, following the arch arc; vented front fender (gill), bonnet vents (two pairs), carbon roof panel, front bumper with large splitter (protrudes ~6 cm), side skirts with winglets, rear diffuser with 5 strakes, quad exhausts (two pairs, ~9 cm round tips), GT wing on two swan-neck mounts with end plates (width = body width at the boot, height per the rear-3/4 ref).
- [ ] `stage=3 render` → compare with all three car refs; commit.

### Task 4: Wheels

**Interfaces:** Produces `build_wheel(name, centre, steer_deg) -> Object` (empty at the wheel centre; children Rim, Tyre, Disc, Caliper).

- [ ] Rim: 6 spokes, centre-lock-style hub with 5 nuts, inner barrel, bronze ring with 24 rivets; Tyre: sidewall bulge + tread blocks; drilled disc; gold caliper at the rear-top of the disc (caliper parented to the car side, not spinning).
- [ ] `check()` adds: 4 wheels identical size, arch clearance ≥ 2 cm straight and at 30° steer (front).
- [ ] Render the wheel close-up vs `wheel_sheet.jpg`; commit.

### Task 5: Materials

- [ ] Paint (metallic, clearcoat), carbon (weave texture 256 px written to `blender/masini/tex/`), trim, glass, lights (emissive), rim/ring/tyre/caliper with the palette; tyre sidewall/tread texture; join meshes per material for export (one object per material group per wheel/body).
- [ ] `check()` total triangles ≤ 45k. Commit.

### Task 6: All views and sheet

- [ ] `render` → `preview/m4_front34.png, m4_rear34.png, m4_front.png, m4_rear.png, m4_side.png, m4_top.png, m4_side_steer.png` (dark studio, same model, Freestyle ink lines on to compare like for like with the drawings), plus `preview/m4_sheet.png` (all 7 tiled).
- [ ] Compare each with its reference; fix and re-run until they match. Commit.

### Task 7: Roblox

**Files:** Create `docs/m4-import.md`; `src/server/Services/Vehicles.luau` with `Vehicles.Prepare(model: Model) -> Model` (Collision_* boxes invisible + collide, visual parts no collide, anchored for display, wheel models' pivots kept).

- [ ] `fbx` → `blender/masini/m4_widebody.fbx`; collision boxes exported as `Collision_*` meshes; a light version `m4_widebody_light.fbx` (decimated ≈ 25 %).
- [ ] Import in Studio (CM), into ServerStorage as `M4Widebody`; check size ≈ 17.1 studs, wheel axis along the width. Write the steps. Commit and report.
