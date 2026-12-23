# Interaction animations

Baseline, unchanged: `StreetKidMove.client.luau` (walk speed, joints on `PreSimulation`), `ShoulderCamera.client.luau` (render step Camera+1), `Rifle.client.luau` (Camera+3), clip data in `StreetKidMotion.luau` and `StreetKidRifleJump.luau`.
Added to the controller: one call to `HandPose.Apply` at the end of its own step, a speed cap (`SpeedCap`) and no sprint or cover while the hands are busy.

New movement is drawn in code (`src/client/HandPose.luau`, table `src/shared/Actions.luau`). There are no new clips, so nothing had to be uploaded. It works on the 15 `AnimationConstraint` joints of the R15 rig. The Street Kid model is not part of the Rojo project, so contact was measured on the default test character; **the real Street Kid still has to be looked at**. Nobody has seen these poses on a screen yet: the screen was locked all night.

"Seen by others" means the pose is drawn from replicated attributes on every client within 180 studs.

| Interaction | English label | Pose | Contact and end | Cancelled by | Sound | State |
|---|---|---|---|---|---|---|
| Loose item | Pick up • name | PickSmall, PickBottle, PickMedicine, PickCash, PickLow, PickHigh, PickWide (0.42–0.85 s) | hand within 0.6 studs, measured; the server gives the item at contact | death, distance, taken by somebody else | MISSING: rustle, glass, cash | VERIFIED_IN_LOCAL_STUDIO, look not seen |
| Cargo | Lift, Put down, Load, Unload | Lift 1.05 s, Carry, CarryHeavy, PutDown, Stow | both hands on the crate sides, measured; the server moves the crate | death, car leaves, no room | MISSING: heavy lift, set down | VERIFIED_IN_LOCAL_STUDIO, look not seen |
| Drawer, cabinet, fridge | Search | none, existing window | existing 1–2 s per item | distance, closing | existing | NOT_STARTED |
| Home safe and keyed room | Unlock | door opens 15° | server | distance | MISSING | BLOCKED, homes are not connected in the game |
| Large safe with Mini Drill | Drill | none | server | distance | MISSING: drill motor | BLOCKED, see STATUS |
| Alarm box | Cut the alarm | FuseBox: both hands at the box, small movement | server judges every press | distance 10, death | MISSING: siren, click | VERIFIED_IN_LOCAL_STUDIO, look not seen |
| Decoder, fuse | – | none | server rules only | – | MISSING | NOT_STARTED, raids are closed |
| Workbench | Process, Assemble | none, station window | server clock | – | MISSING | NOT_STARTED |
| Bandage, kits, plate | hotbar | none, progress on the server | effect over time | moving (Medkit), death | MISSING | IMPLEMENTED_UNTESTED look |
| Mask, vest, bag | Equip | none | inventory | – | MISSING | NOT_STARTED |
| Weapon change, reload | R | existing AK pose | existing | existing | existing | unchanged |
| Vault, mantle, ladder | – | – | – | – | – | NOT_STARTED |
| Hands up | Surrender (H) | Surrendered: both hands above the head, measured | 20 s, or cuffs | leaving the city | MISSING | VERIFIED_IN_LOCAL_STUDIO, look not seen |
| Knocked down | – | Downed: crouched, bent, one hand on the ground, 12% speed | revive, cuffs, or 45 s | – | MISSING | VERIFIED_IN_LOCAL_STUDIO with two clients |
| Revive | Help or arrest | Revive: kneels, both hands on the chest | 5 s, 3 s with a Field Dressing Bag | distance, a hit | MISSING | VERIFIED_IN_LOCAL_STUDIO with two clients |
| Cuffs | Help or arrest | Cuff: standing or kneeling, by the height of the suspect | 2.5 s | distance | MISSING: click | VERIFIED_IN_LOCAL_STUDIO with two clients |
| Bank vault | Use the terminal | door turns 100° in 3 s | server | – | MISSING | VERIFIED_IN_LOCAL_STUDIO |
| Vehicle | Drive, Trunk | existing | existing | – | existing | unchanged |
| Phone, map | – | – | – | – | – | NOT_STARTED |
| Job, buyer | Deliver, Sell goods | carry poses; the cash lies on the counter | picked up by hand, once | – | MISSING | VERIFIED_IN_LOCAL_STUDIO |
| Grow station, machines | Open … | models change with the state | server clock | – | MISSING | logic verified, look not seen |
| Construction | Place | building frame, then the finished model | server clock | Escape | MISSING | logic verified, look not seen |
| Title, Rebirth | Buy, Rebirth | window only | after the save | – | MISSING | NOT_STARTED cinematic |
| Social emotes | – | – | – | – | – | NOT_STARTED |
