# Putting the new motel grounds into the game (Roblox Studio)

The game uses the textured motel grounds as soon as a model called `MotelGroundsBlender` is in **ServerStorage**.
Until then the motel looks exactly like before.

1. Open your place in Studio.
2. **Avatar** tab (or **Home**) → **Import 3D** → pick `blender/motel_grounds.fbx` from the project folder.
3. In the import window:
   - leave **Upload textures** / **Import textures** on (the 9 textures are packed inside the file; Studio uploads them for you),
   - leave the scale as it is (the game resizes the grounds by itself),
   - keep the pieces separate: do **not** tick "merge meshes" / "combine" (the game needs a Model of separate parts),
   - click **Import**.
4. The import lands in Workspace as a Model. Rename it to exactly `MotelGroundsBlender`.
5. Drag it from Workspace into **ServerStorage**.
6. **File → Save** (or Publish) the place, so the model stays.
7. Connect Rojo and press **Play**. Walk around the motel: road, parking, paths, pads, the trailer porch and the pool deck
   should now have your textures.

Optional, so the model is also in git for your teammate: right-click `MotelGroundsBlender` in ServerStorage →
**Save to File…** → `assets/MotelGroundsBlender.rbxmx` in the project folder, then ask Claude to add it to
`default.project.json` (Rojo refuses to start if that line points at a file that isn't there yet, so it is added afterwards).

If something looks wrong (grounds floating, sunk, or turned), tell Claude what you see, or send a screenshot.
To change the layout or textures: edit `blender/motel_grounds.py`, run
`blender --background --python blender/motel_grounds.py`, and import the new FBX the same way (delete the old model first).
