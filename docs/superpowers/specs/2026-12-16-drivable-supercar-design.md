# Drivable Supercar (Meshy model) — design

**Intent.** The owner's Meshy AI car (`masini/Meshy_AI_Purple_Sports_Coupe_...fbx`) becomes the game's
"Supercar": bought at the Black Market, spawned from the side menu, drivable, with drifting, tyre marks and smoke.

**Goals**
- Model fits Roblox: real size (~17 studs long), body split into pieces under 20k triangles, four separate
  wheels that spin and steer, textures at 1024 px.
- Arcade driving that feels good: 240 km/h top speed (Config: Supercar), springy suspension, grip that lets go
  on the handbrake or hard turns at speed so the rear slides, a drift you can catch.
- Effects: black tyre marks while sliding (fade after ~10 s), tyre smoke, wheels spin/steer for everyone.
- Works on keyboard (W/S, A/D, Space handbrake, F exit), gamepad and phone thumbstick.

**Non-goals.** Other vehicles, damage, fuel, trunk storage, sounds, garage.
**Anti-goals.** Car flipping/jittering at rest; Space making the driver jump out; anyone spawning
a car they don't own (outside Studio).

**Approaches**
1. *Raycast car (chosen):* one invisible chassis box, four suspension rays, forces applied by the driver's
   computer (network owner). Responsive, tunable drifting.
2. Roblox hinge/spring wheels: real physics but drifting is twitchy and hard to tune.

**Decisions**
- Access: needs `Inventory.Supercar >= 1` (Black Market buy); always allowed in Studio. One car per player;
  spawning again replaces it; it is removed when the player leaves.
- Model prep in Blender (`blender/masini/supercar.py`), front along Blender +Y so it faces -Z (LookVector) in Roblox.
  Wheels cut out of the fused mesh by a cylinder test around each axle; the body is decimated and split.
- The server rescales the imported model to 17.1 studs, so the import unit setting cannot break the size.
- Shared physics module runs on the driver's client; the server runs it for parked cars so they rest on
  their springs. Wheel motion, tyre marks and smoke are computed by every client from the replicated car.
