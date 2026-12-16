# M4 G82 Widebody — first game car (design)

## Intent
The first car for the game, and the quality bar every later car (Lamborghini, Audi, Mercedes, Porsche, Nissan)
must match: a purple BMW M4 G82 coupe with a custom widebody kit, matching the owner's five reference images
(`blender/masini/ref/`) from every angle. It is the visual model for the Black Market's sports car; driving it
comes later and is out of scope here.

## Goals
- One 3D model, recognisable as an M4 G82 without badges, that matches the references from front 3/4, rear 3/4,
  side, front, rear, top, and side with the wheels turned.
- Widebody kit as drawn: riveted front/rear over-fenders, aggressive front bumper and large splitter, side skirts
  with winglets, vented front fenders, vented bonnet, carbon roof, fixed GT wing on swan-neck mounts, diffuser,
  quad exhaust, dark rear detailing. Proportional to the drawings, not exaggerated.
- Wheels from the wheel sheet: 6 spokes `#1F2126`, bronze inner ring with rivets `#3D382B`, tyre `#16181B` with
  sidewall and tread, gold caliper `#C89B32`, drilled disc. Rim, tyre, disc and caliper are separate objects;
  each wheel turns about its own centre.
- Ready for Roblox: sensible MeshPart count, invisible collision boxes, a clean hierarchy, import steps.

## Non-goals
- Driving, spawning, ownership, sounds (later, own design).
- Openable doors/bonnet/boot (panels are separate meshes so they can be made to open later).
- Interior beyond a dark silhouette visible through the tinted glass.

## Anti-goals (a failure even if it "works")
- A generic sports car that only vaguely looks like a BMW; proportions that change between views.
- Blocky primitive-looking geometry, stretched or intersecting parts, floating pieces, arches not centred on wheels.
- Flat discs painted to look like wheels.
- Declaring it done because a script ran: every stage is judged on renders against the references.

## Constraints
- Built by a Blender Python script (Blender 5.3.1, background mode) — the model is regenerated from code.
- Real size in metres (Blender unit = 1 m): length 4.794, wheelbase 2.857, height 1.393, stock body width 1.887;
  widebody adds about 0.06 per side at the arches. Tyres ~0.68 m diameter. In Roblox (1 stud = 0.28 m) that is
  about 17.1 studs long; imported with Scale Unit **CM** (Studio reads 28 cm per stud).
- Roblox: each MeshPart ≤ 20k triangles, one material/texture per MeshPart; target ≤ 45k triangles for the whole car.
- Brand: no BMW badges or logos anywhere (Roblox may act on real brands); in-game name decided later.

## Approaches
1. **Profile-traced loft (chosen).** The body is a loft of cross-sections. The side profile (roof line, belt line,
   sill, bumper ends) is traced automatically from the side reference by colour (purple body vs dark background),
   scaled so the two wheel centres are 2.857 m apart; widths come from the front reference and the real width.
   Smooth with subdivision, then add separate detail meshes (grille, lights, glass, kit, wheels). Consistent by
   construction because every view comes from the same mesh, and tied to the drawings rather than eyeballed.
2. Hand-placed box modelling from numbers only — no link to the references; proportions drift.
3. Downloading an existing M4 model — not ours to ship, and the brief asks for a model built for the game.

## Look
- Paint: purple metallic (base around `#8E4FC9`, lighter in highlights), clear-coat roughness ~0.25.
- Carbon (roof, splitter, skirts, diffuser, wing, mirror caps): near-black with a small weave texture.
- Glass: dark tint. Lights: LED "angel-eye" headlights (white), L-shaped red taillights, emissive.
- The references are illustrated with ink outlines and light scuffs. The renders may use Blender's line drawing
  (Freestyle) to compare like for like; in Roblox the look comes from geometry, colours and textures
  (outlines are not shipped).

## Roblox shape
`M4Widebody` (Model)
- `Body` (Model): Paint, Carbon, Trim (black plastic), Glass, Grille, HeadLights, TailLights (Neon), Exhaust,
  Mirrors, Wing, … one MeshPart per material group.
- `Wheels` (Model): `FL`, `FR`, `RL`, `RR` (Models, pivot at wheel centre, axle along the car's width), each with
  Rim, Tyre, Disc (turn with the wheel) and Caliper (stays with the car).
- `Collision` (Folder): 3–5 invisible boxes for the body; visual MeshParts don't collide.
- A light version (≈ a quarter of the triangles) for far away / traffic use.

## Delivered
`blender/masini/m4_widebody.py` (the script), `.blend`, `.fbx` (textures embedded), `blender/masini/tex/`
(textures), renders `preview/m4_*.png` and a sheet of all 7 views, `docs/m4-import.md` (Studio import steps).

## Stages (each judged on renders before the next)
1 references traced → 2 base body (silhouette check against side/front) → 3 widebody kit → 4 wheels →
5 materials → 6 all 7 views + sheet, fix differences → 7 export, Studio import, hierarchy, collision.

## Left to the builder
Exact cross-section shapes, detail mesh densities, texture sizes, the light version's method.
Anything the references don't show (the top view, the underside) follows the real car.
