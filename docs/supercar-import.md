# Supercar: putting the model into the game

The drivable Supercar is the Meshy AI model in `masini/`, made Roblox-ready by `blender/masini/supercar.py`.

## 1. Rebuild the FBX (only if the model changed)

```
blender -b --python-exit-code 1 -P blender/masini/supercar.py -- render
```

It writes `blender/masini/supercar.fbx` (Body_1..3 and Wheel_FL/FR/RL/RR, textures inside) and check renders in
`preview/supercar_*.png`. It stops with an error if a piece goes over 20,000 triangles or the wheels are not
mirror images.

## 2. Import into Studio

1. File → Import 3D → `blender/masini/supercar.fbx`.
2. In the importer: keep the pieces separate (do not merge meshes), anchored. Size does not matter: the game
   rescales the car to 17.1 studs.
3. Move the imported model to **ServerStorage** and name it **Supercar**. Keep the part names.
4. Right-click it → Save to File → `assets/Supercar.rbxmx` (Rojo maps that file to ServerStorage.Supercar).

## 3. In game

- Buy a Supercar at the Black Market (in Studio you always have one).
- The **Mașina** button on the left (or V) puts it next to you, with you in the driver's seat.
- W/S accelerate and brake, A/D steer, Space handbrake (drifts), F get out. Gamepad and phone thumbstick work too.
- Driving tune: `CarPhysics.Tune` in `src/shared/CarPhysics.luau` (top speed, grip, drift, steering).
