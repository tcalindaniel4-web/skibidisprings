# Motel Grounds Overhaul Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the plain sand/asphalt ground around Triple T Motel with a Blender-made, textured "MotelGrounds" model built from the owner's `Texturi/` photos, used by the game when it is imported.

**Architecture:** `tools/grade_textures.py` makes colour-graded copies of the photos. `blender/motel_grounds.py` builds flat, tiled ground meshes in the in-game layout, renders previews and exports an FBX with embedded textures. The owner imports that FBX in Studio and saves it as `assets/MotelGroundsBlender.rbxmx`; `MapBuilders.BuildMotel` uses `ServerStorage.MotelGroundsBlender` when present and keeps today's terrain and parts otherwise.

**Tech Stack:** Python 3 + numpy/Pillow (grading), Blender 5.3.1 (`C:/Program Files (x86)/Steam/steamapps/common/Blender/blender.exe`, background mode), Luau/Rojo.

**Spec:** `docs/superpowers/specs/2026-12-15-motel-grounds-overhaul-design.md`

## Global Constraints
- Originals in `Texturi/` are never modified; graded copies go to `blender/tex/grounds/<name>.png`, 1024x1024.
- Roblox axes: x east, y up, z south; motel origin `o`. Blender mapping as in `blender/motel.py`: `(bx, by, bz) = (-x, z, y) * 0.28`.
- Layout (studs, relative to `o`): building bottom `(0,-1.5,40)` facing -Z; parking centre `(20,0,5)` 140x50; Title Office `(84,0,-5)` 16x14; trailer `(-84,0,-5)` 10x22; pool `(0,0,175)` 34x20; road x = 0, 20 wide, z from -20 to -180.
- Ground top surface at y = 0 (sand), raised surfaces (road, parking, tiles, pads, deck) top at y = 0.2–0.4; nothing above 1 stud except kerbs.
- Model name in ServerStorage: `MotelGroundsBlender`. Every MeshPart Anchored, CanCollide true, `CollisionFidelity` Box.
- Texture tiling: about one texture repeat per 16–24 studs; road texture: one repeat per 20 studs along, full width across.

## Review Focus
- Model missing from ServerStorage (owner hasn't imported yet): the motel must look exactly like today.
- Model present: no double ground (terrain sand and Parking/Road parts must not z-fight with the mesh).
- Player walking off the model's edge: lands on terrain sand at the same height, no step or gap.
- The 3D importer rescales or recentres meshes: placement must use the model's bounding box, like `MotelBlender`.
- Pool water and the TitleOffice/BlackMarket parts must sit on top of the new pads, not sink into them.

---

### Task 1: Graded texture copies
**Files:** Create `tools/grade_textures.py`; outputs `blender/tex/grounds/*.png`.
**Interfaces:** Produces files `sand.png, dirt.png, road2.png, road4.png, asphalt.png, tiles.png, concrete.png, wood.png, grass.png` (mapping: textura_6, texture_3, textura_9, textura_1, textura_4, textura_2, textura_8, textura_7, textura_5).
- [ ] Step 1: Write `tools/grade_textures.py` (run `python -I tools/grade_textures.py`): for the photo-style ones (sand, road2, road4, asphalt) raise saturation ~15% and posterize slightly toward the cartoon look; others copied as PNG.
- [ ] Step 2: Run it. Expected: 9 files, each 1024x1024, originals' mtime unchanged.
- [ ] Step 3: Commit.

### Task 2: Blender grounds script, renders and FBX
**Files:** Create `blender/motel_grounds.py`; outputs `blender/motel_grounds.blend`, `blender/motel_grounds.fbx`, `preview/motel_grounds_*.png`.
**Interfaces:** Consumes Task 1 files. Produces FBX with one object per surface, named `Sand, DirtPath_*, Road, Parking, ParkingLines, Walkway, PoolDeck, Grass_*, OfficePad, TrailerPad, TrailerDeck`, textures embedded.
- [ ] Step 1: Write the script: flat meshes with world-scaled UVs (per Global Constraints), sand disc radius 300 with soft edge at y = 0, dirt paths as curved strips, motel building footprint shown as a grey placeholder block for previews only (not exported).
- [ ] Step 2: Run `blender --background --python blender/motel_grounds.py`. Expected: no Python errors; FBX + 3 renders (overview, parking/trailer, pool).
- [ ] Step 3: Look at the renders; fix stretching/z-fighting; rerun.
- [ ] Step 4: Commit the script and renders (not the .blend/.fbx if over 20 MB — check size).

### Task 3: Game uses the grounds model
**Files:** Modify `src/server/Services/MapBuilders.luau` (`BuildMotel`, `BuildMotelSurroundings`).
**Interfaces:** Consumes `ServerStorage.MotelGroundsBlender` (Model).
- [ ] Step 1: In `BuildMotel`, if the model exists: clone, place by bounding box so its top sits at `o.Y + 0.4` centred at `o + (0,_,  centre from script)`, set collisions, parent to map; skip the `Parking`/`ParkingLine` parts and the `Road` part; keep the terrain `organicGround` (safety floor under the mesh, top at y = 0).
- [ ] Step 2: Pool edge, office and trailer stay as parts, raised by the pad height when the model is present.
- [ ] Step 3: Review both paths (model present / missing) against the Review Focus. Commit.

### Task 4: Owner import checklist
**Files:** Create `docs/motel-grounds-import.md`.
- [ ] Step 1: Steps: Studio → Avatar/Home → Import 3D → `blender/motel_grounds.fbx`, name `MotelGroundsBlender`, move to ServerStorage, right-click → Save to File → `assets/MotelGroundsBlender.rbxmx`, Play.
- [ ] Step 2: Commit.
