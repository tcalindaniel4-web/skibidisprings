# Black Market – design (short)

Approved in chat on 2026-12-15.

## Intent
Make the Black Market from the design document real: the only place to get weapons, armor, tools,
defense, vehicles and base blueprints. Each item is unlocked once ("cercetare", permanent) and then
bought as many times as needed, only if the player's Settlement level allows it.

## Goals
- Window in the same style as the rest of the new UI: category tabs on the left, item cards on the right.
- Each card shows one state: locked ("Necesită Settlement nivel X"), research ("Cercetează $X"),
  or buy ("Cumpără $Y"), plus how many the player owns.
- Opened by holding E at the Black Market trailer in Triple T Motel. The side-menu button (B) opens it
  to browse; from Settlement level 4 it can also trade from the player's base (the "laptop").
- Server checks everything: money, Settlement level, research done, near the trailer (or L4+ at base).
- Unlocks and owned counts are saved in player data.
- All items, prices and levels in `Config.BlackMarket`, so the economy is tuned in one file.

## Non-goals
- Items do nothing yet: weapons, vehicles, farm, raids, lab don't exist. Bought items go to the inventory.
- No Robux purchases. Red fuse and red decoder are never sold (design doc).

## Approaches
1. Separate service + window, state sent by RemoteEvents (chosen): matches TitleService/TravelService.
2. Everything in player attributes: attributes can't hold tables cleanly; rejected.
3. RemoteFunction for state: works, but events already used everywhere; kept one style.

## Calls made by Claude (prices are placeholders to tune)
- Research cost ≈ 2–3× item price for gear, 25% of price for vehicles; vehicle prices from the doc.
- A few basics (bandage, light ammo) are available at Settlement 0 so new players can try the shop.
- Fuse "Rar" placed at level 4 as in the Settlement table (the fuse table says 5; the doc conflicts).
