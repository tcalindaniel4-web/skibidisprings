# Overnight status

| | |
|---|---|
| Worktree | `ssr-overnight` (next to `ssr`) |
| Branch | `feature/economy-v3`, local only, never pushed |
| Baseline | `7ca1f76` (`test/unire-masini-adrian`): the newest local systems; its merge base with `origin/main` is `cb5caf4`, which is `origin/main` itself |
| Test places | built with Rojo into the scratch folder, PlaceId 0, no data store, temporary profiles |
| Shared place | opened on 2026-12-23 to read, version 115, not changed. The branch is pushed on the owner's word. Nothing merged, published, uploaded or bought |
| Next runnable task | run the two-player test and the city copy again (build 48 changed only jobs and pier floors). Then the phone with a small map |

States: VERIFIED_IN_LOCAL_STUDIO (real Play session), VERIFIED_OFFLINE (rule tests), IMPLEMENTED_UNTESTED, BLOCKED, NOT_STARTED, WAITING_FOR_TEAMMATE_MAP.
"Look not seen": the screen was locked all night, so windows, poses and models were checked by numbers, never by eye. No key was pressed by a hand: the tests call what the key calls.

## Before the code goes into the shared place

- Every live script of version 115 is already in Git, so no work of the teammate would be lost.
- `ServerScriptService.Server.RifleServer` is our `Rifle` under another name. It has to go when `Rifle` comes, or two scripts answer every shot.
- `default.project.json` also writes `ServerStorage.MotelBlender`. Use `team.project.json` instead: code and the three cars, nothing of the motel, nothing of the map.
- The Rojo plugin is not installed in the owner's Studio.
- Order: a downloaded copy, sync and test there, then the shared place.

## Counters

| What | Count |
|---|---|
| Original items revised | 495 of 495 (258 playable, 146 with rules but no world action, 91 planned) |
| New items | 157 (94 playable, 50 with rules, 13 planned) |
| Pictures | 661 drawn (652 items, 9 vehicles), 11 atlas pages, not uploaded |
| On sale now | 112. An item is only sold or found when it does something |
| New animation clips | 0; 7 hand pickups, 5 cargo poses and 5 body poses are drawn in code |
| City locations connected | 157 places of map v37, placed by `CityService` from `Core/CityAnchors`, all reachable on foot or by lift in a private copy. The shared place has none of it |
| Saved per account | missions, achievements, collection, settings, five outfits, first steps; all of it survives a Rebirth |

## Milestones

| Part | State | Where | Still open |
|---|---|---|---|
| Map v37, residential interiors | VERIFIED_IN_LOCAL_STUDIO, two clients | `blender/overhaul37` | real import, driving, import scale 1.3 or 1.9 |
| Item registry, migration of old saves | VERIFIED_OFFLINE | `src/shared/Items`, `Core/Migration`, `tools/catalog` | a real saved profile |
| Shop: research once, buy, upgrade one copy | VERIFIED_IN_LOCAL_STUDIO | `Core/Shop`, `UI/BlackMarket` | look not seen |
| Hand pickup, drawer, cargo carry, trunk | VERIFIED_IN_LOCAL_STUDIO, two clients | `WorldItemService`, `HandPose`, `Actions` | real E key, look not seen |
| Weapons | AK Mk I–III VERIFIED; other 43 weapons have rules only | `Rifle.*`, `Core` guns | models, poses, sounds |
| Plots, Build Mode, saved layouts | VERIFIED_IN_LOCAL_STUDIO | `PlotService`, `BuildMode`, `LayoutPanel` | fine placement of decor, real mouse, look not seen |
| Farms, machines, counting | VERIFIED_IN_LOCAL_STUDIO | `Core/Farm`, `Works`, `Counting`, `UI/Station` | collection table, medstation, workbench functions |
| Counting machine at the motel | VERIFIED_IN_LOCAL_STUDIO | tag `MotelCounter`, `DeskService` | WAITING_FOR_TEAMMATE_MAP |
| Day and Night, no exit delay | VERIFIED_IN_LOCAL_STUDIO | `ShiftService`, `TravelService` | travel between servers (needs an approved place) |
| Alarms and wanted level | VERIFIED_IN_LOCAL_STUDIO, also on map v37 | `AlarmService` | siren sound |
| First three deaths, tickets, Safe Patch | VERIFIED_IN_LOCAL_STUDIO | `Core/Deaths`, `DeathService` | – |
| Night buyers, cash on the counter, bank | VERIFIED_IN_LOCAL_STUDIO | `Core/Fence`, `Wallet`, `DeskService` | – |
| Day jobs: fishing, taxi, road service, crane | VERIFIED_IN_LOCAL_STUDIO | `Core/Jobs`, `DeskService`, `tests/play/Jobs.luau`: 50 of 50; whole play test 550 of 550; rules 3341 of 3341 (build 48) | taxi tested with a seat that is moved, not with a real drive. Towing and bus NOT_STARTED |
| Day jobs: courier, recycling, restaurant, fragile, warehouse, freight | VERIFIED_IN_LOCAL_STUDIO (courier), the others VERIFIED_OFFLINE | `Core/Jobs` | |
| Rebirth, token tree | VERIFIED_IN_LOCAL_STUDIO, closed on public servers | `Core/Rebirth` | owner review |
| Police, wanted, arrest | VERIFIED_IN_LOCAL_STUDIO, two clients | `Core/Police`, `PoliceService` | patrol car, taser, badges, road equipment, abuse reports |
| Squads, revive, joint travel | VERIFIED_IN_LOCAL_STUDIO, two clients | `Core/Squads`, `Downs` | three and four players |
| Clans | VERIFIED_IN_LOCAL_STUDIO, records only in memory, closed on public servers | `Core/Clans` | shared store, HQ, leaderboard, territories |
| Bank heist and the six other major heists | VERIFIED_IN_LOCAL_STUDIO, all seven also on map v37 | `Core/Heist`, `Puzzles`, `HeistService`, `PuzzleScreens` | look of the terminals, real props |
| Lifts in the tall buildings | VERIFIED_IN_LOCAL_STUDIO, also on map v37 | `Core/Lifts`, `LiftService` | – |
| Season, 50 levels | VERIFIED_IN_LOCAL_STUDIO, paid lane closed | `Core/Season`, `SeasonPage` | cosmetic art |
| Daily and weekly missions, achievements, collection | VERIFIED_IN_LOCAL_STUDIO | `Core/Missions`, `MissionService`, `UI/MissionsPage` | look not seen |
| Settings: view, mouse, shoulder, interface size, reduced motion | VERIFIED_IN_LOCAL_STUDIO | `Shared/Preferences`, `PersonalService`, `UI/SettingsPage` | sound groups come with the first sounds; keys cannot be changed yet; feel of the mouse not tried by a hand |
| Five saved outfits, buying what is missing | VERIFIED_IN_LOCAL_STUDIO | `Core/Presets`, `UI/PresetsPage` | a purchase through the page at a real trailer: only the rule is tested |
| First steps for a new player | VERIFIED_IN_LOCAL_STUDIO | `Core/Guide`, `UI/GuideCard` | opening a home with a Green Key is left out while the locks are blocked |
| Raids on bases | rules VERIFIED_OFFLINE, `Rules.Raid.Open = false`, no service | `Core/Raid` | one owner per base across servers |
| Home locks that use up a key, one Mini Drill per large safe | BLOCKED | `Core/Locks` is ready and tested | the edit of the home robbery script was refused by the permission check twice; it needs a yes from the owner. Homes are not connected in the game, Green Key and Mini Drill are off sale |
| Bounties, trading, phone, minimap, showcase | NOT_STARTED | – | – |
| Motel scene, menu camera, full trip through the real hub | WAITING_FOR_TEAMMATE_MAP | `MAP-HANDOFF.md` | – |

## Evidence

| ID | Evidence | Result |
|---|---|---|
| QA-01 | branch, baseline and test places above | no shared scene or live profile touched |
| QA-02 | `tools/catalog/out/`: manifest, checklist, coverage, `gallery.html`, contact sheets | 495 accounted for, 157 new counted apart |
| QA-03 | `tests/Shop`, `Registry`, `Balance` specs | pass |
| QA-04 | play test parts `main` and `duo` | pass; two clients reach for one bottle four times and for one crate once: always one owner. The look was NOT compared |
| QA-05 | controller files unchanged except the hooks in `ANIMATIONS.md` | both shoulders NOT compared by eye |
| QA-06 | play test parts `day`, `night` | pass; real bridges NOT tested |
| QA-07 | play test parts `settlement`, `cycle` | pass, no screenshots |
| QA-08 | `tests/Money`, `Night`, `Raid` specs, play test `counter`, `night` | pass |
| QA-09 | play test parts `night`, `crew`, `duo` | pass |
| QA-10 | – | interrupted saves NOT tested; performance with the full city NOT measured |
| QA-11 | `tests/Night`, `Crew` specs, play test `night`, `crew` | pass, no live product exists |
| QA-12 | `MAP-HANDOFF.md` | written |

Last results, 23 December 2026:

| Check | Result |
|---|---|
| Rule tests, 20 files | 3157 passed, 0 failed |
| Full play test, one real client | 503 of 504 passed; the last one was a mistake in the test, its part was repeated after the fix with 100 of 100 |
| Play test `duo`, two real clients | 72 passed, 0 failed |
| Play test `city` in a private copy of map v37 | 258 passed, 0 failed; 157 of 157 places reached |
| Map v37 home robbery, two real clients | 89 passed, 0 failed |
| `node tools/check.cjs`, three Rojo builds | pass |
| Demo floor, walked by a script | every booth reachable; pickups, crate, title, research, plot, courier parcel, alarm, fuse box, buyer, heist start |

Balance, simulated with the real rules: courier $48,000 clean an hour; a beginner at night $62,000 clean an hour, held back by counting at the motel; a well equipped player $208,000. Reaching Rebirth 10 takes about 1,700 hours, and the last title alone 259.

## How to run the checks

1. `node tools/check.cjs`
2. Try it by hand: `rojo build demo.project.json -o demo/Demo.rbxl`, open it, press Play.
3. `rojo build tests.project.json -o <scratch>/Tests.rbxl`, open it, command bar: `print((require(game.ServerStorage.Tests.Spec).Run(game.ServerStorage.Tests)))`
4. `rojo build play.project.json -o <scratch>/Play.rbxl`, open it, press Play, read `ReplicatedStorage.PlayReport` after about five minutes. Only some parts: workspace attribute `PlayParts`, names with a space between them (`pages crew`). Two clients: set the workspace attribute `PlayParts` to `duo`, then `game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(2, "duo")`.

## Decisions taken, all in one place each

Numbers of every system: `src/shared/Rules.luau`. Prices and texts of items: `tools/catalog/v3/*.txt`, then `node tools/catalog/build.cjs`.
