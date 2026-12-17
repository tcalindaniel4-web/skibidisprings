# Drivable Supercar — plan

**Spec:** docs/superpowers/specs/2026-12-16-drivable-supercar-design.md

1. `blender/masini/supercar.py`: import the Meshy FBX, turn to face +Y, scale to 4.79 m, cut out Wheel_FL/FR/RL/RR,
   decimate + split the body into Body_1..N (< 20k tris each), textures to 1024, export `supercar.fbx` + `.blend`,
   render a check image. Verify: tris per piece, wheel centres symmetric, render looks right.
2. `src/shared/CarPhysics.luau` (suspension, drive, brake, grip/drift, steering, anti-flip),
   `src/server/Services/CarService.luau` (prepare template, spawn/replace/remove, ownership, Studio bypass, parked
   physics), `src/client/Cars.client.luau` (driver input + physics, wheel visuals, tyre marks, smoke),
   SpawnCar remote, side-menu button (key V).
3. Import into Studio as ServerStorage.Supercar, save to `assets/Supercar.rbxmx`, map it in default.project.json.
4. Play-test in Studio: spawn, drive, drift, marks, exit; tune; commit.
