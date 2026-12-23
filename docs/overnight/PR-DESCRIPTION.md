# Economy V3: items, base, day and night, police, clans, bank heist

Branch `feature/economy-v3` → `main`, pushed on 2026-12-23. Needs one teammate review, as AGENTS.md asks.

## What it does

- **Items.** One registry for 652 items (495 revised, 157 new), built from text files in `tools/catalog/v3`. Old ids and saves keep working through `Core/Migration`. An item is sold or found only when it does something.
- **Hands.** Loose items are picked up with E and no window. Cargo is carried in both hands and goes into trunks. The search window for containers is unchanged.
- **Base.** Plots, Build Mode, saved layouts, farms, machines, counting Dirty Cash, Rebirth.
- **City.** Day Shift with honest jobs and a bank. Night Shift with alarms, buyers, deaths, wanted level, SSPD patrol, squads, clans, seven major heists with puzzles, lifts.
- **Account.** Daily and weekly missions, achievements, a collection of found items, settings, five saved outfits, first steps for new players.
- **Season.** 50 levels, free lane. The paid lane is closed.
- **English.** All player texts that were still Romanian are translated.

## Tests

Rules 3341 of 3341, whole play test 550 of 550 (build 48, local place, PlaceId 0). Two players 72 of 72 and the city copy 258 of 258 on build 44, before the last four day jobs; not repeated since. Not tested: the shared place itself, the real Street Kid character, real keys, a phone, a gamepad.

## How it is built

Rules are plain modules in `src/server/Core`, each with a spec in `tests`. Services in `src/server/Services` only check the player, call a rule and answer. Numbers are in `src/shared/Rules.luau`. The city features look for tags, listed in `docs/overnight/MAP-HANDOFF.md`; without a tag a feature is not there.

## Closed until somebody decides

`Rules.Raid.Open` is false. Rebirth and clan records are closed on public servers. The paid season lane has no product id. Heist keys, taser, patrol car and 43 weapons are data only.

## Changed behaviour of existing systems

- Player damage is only possible in the city at night, or against a wanted player.
- City containers are closed during the Day Shift.
- The pocket became the six-cell Safe Patch.
- The world map asks for a shift.
- Season XP moved from the old five-reward code into `SeasonService`; earned XP and claims are carried over.
- The first character of a session now appears at the right place. Before, Roblox moved it back to the default spawn.

## Before the merge

1. The motel map of the teammate, with the anchors in `MAP-HANDOFF.md`.
2. The 11 atlas pages uploaded and their ids in `src/shared/Items/IconPages.luau`.
3. A real saved profile opened in a private copy.
4. Eyes on every new window and pose: they were only checked by numbers.
