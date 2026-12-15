# Triple T Motel grounds overhaul (Blender + Texturi)

## Intent
The motel is the first place every player sees. Today the ground around the Blender motel building is
plain Roblox terrain sand, a flat grey asphalt slab for parking, a grey road part and a white block pool edge.
The goal is a finished, consistent look made in Blender with the owner's own textures (`Texturi/`),
first for the motel, later the city and the Settlement zone (separate jobs).

## Goals
- One Blender-made "MotelGrounds" model that covers the ground around the existing motel building:
  - desert ground: sand (`textura_6`), dirt paths with rocks (`texture_3`) leading to the trailer, the office and the road
  - entry road towards the exit gate: two-lane road (`textura_9`)
  - parking lot: plain asphalt (`textura_4`) with painted bays
  - walkways in front of the motel and the pool deck: stone tiles (`textura_2`)
  - pads under the Title Office and the Black Market trailer: concrete panels (`textura_8`)
  - a wooden porch deck in front of the Black Market trailer: wood planks (`textura_7`)
  - grass beds around the pool and the palms: grass (`textura_5`)
  - `textura_1` (four-lane road) is kept for the city boulevard job
- The photo-style textures (roads, asphalt, sand) get a light colour-grade towards the cartoon ones
  (grass, dirt, wood, tiles) so the styles don't clash. The originals in `Texturi/` are never changed.
- Preview renders of the grounds before anything goes in the game.
- The game uses the model when it is in ServerStorage (`MotelGroundsBlender`), and falls back to
  today's terrain and parts when it isn't, the same way `MotelBlender` works.

## Non-goals
- No change to the motel building itself, the city or the Settlement zone in this job.
- No new gameplay. Every named part the scripts look for (`TitleOffice`, `BlackMarket`, the travel gate) stays.

## Anti-goals
- Players must never fall through the ground or get stuck: the grounds are flat or gently sloped,
  walkable, with simple collision.
- The texture files must not be stretched or blurry at walking height: each surface tiles at a sensible scale.

## Approaches
1. **Blender grounds model, imported once (picked).** Full control of shapes (curved paths, rounded parking
   corners, edges), the textures are embedded in the FBX, so Studio's 3D Importer uploads them by itself
   and no separate upload of the photos is needed for the motel.
2. Keep Roblox parts and put Roblox `Texture` objects on them. No import step, but blocky shapes only,
   and every photo must first be uploaded by hand for an ID.
3. Paint Roblox terrain with custom MaterialVariants. Natural blending, but needs the uploads, and terrain
   materials can't do road markings or parking bays.

## Decided
- Motel first; city and Settlement later as separate jobs.
- Built with Blender (installed: Steam, Blender 5.3.1), driven by a script in `blender/`, like the motel.
- Layout follows the current in-game positions (motel origin `o`, building bottom at `o + (0,-1.5,40)`
  facing -Z, parking centre `o + (20,0,5)` 140x50, Title Office `o + (84,0,-5)`, trailer `o + (-84,0,-5)`,
  pool `o + (0,0,175)`, road from `z = -20` to `-180` along x = 0).

## Left to the builder (Claude's calls)
- Exact path shapes, sizes of the beds and decks, texture tiling scale (about 1 texture per 16–24 studs).
- The colour grade strength.
- Ground collision: the model's MeshParts collide with `CollisionFidelity = Box`/`Hull` per piece,
  plus terrain sand stays underneath as a safety floor beyond the model's edge.
