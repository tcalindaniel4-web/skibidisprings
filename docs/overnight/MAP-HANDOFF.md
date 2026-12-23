# Map hand-off: anchors the game looks for

Status for the motel: **WAITING_FOR_TEAMMATE_MAP**. No motel file, scene or copy was opened for editing. Nothing below exists in the shared place yet.

How to use it: give an anchored part the tag, set the attributes, done. The prompt, the window and the rules appear by themselves, also when the part is added while the game runs. Without a tag the feature is simply not there and nothing breaks. All parts must be `BasePart`. Tags are read by `CollectionService`.

## Triple T Motel

| Anchor | What it must be | Service | Without it |
|---|---|---|---|
| `Maps.Motel.Spawn` | part named Spawn | TravelService | WorldBuilder makes a plain pad |
| `Maps.Motel.ExitGate` | part with a ProximityPrompt | TravelService | plain gate |
| `Maps.Motel.TitleOffice` | part with a ProximityPrompt | TitleService | plain block with the label "Title Office"; a warning if it is not a part |
| `Maps.Motel.BlackMarket` | part with a ProximityPrompt | BlackMarketService | plain block; a warning if it is not a part |
| tag `MotelCounter` | front of the counting machine, stand within 8 studs | DeskService | **players without land cannot turn Dirty Cash into money** |
| four search cabinets | fixed places in `LootService.Start` | LootService | they stand at the coordinates of the old motel: check them against the new map |
| lobby camera path | – | Lobby.client | current menu camera stays |

Check alone: open a local copy, put one part with the tag `MotelCounter` near the spawn, give yourself Dirty Cash with F6, press E.

## Skibidi Springs

| Tag | Attributes | What it does |
|---|---|---|
| `AlarmBox` | `Building` (unique), `Kind` home or store, `Title` | fuse box; 10 seconds to cut the alarm |
| `AlarmZone` | `Building` | invisible box; entering it starts the countdown |
| `FenceStop` | `Site` Sunset, Underground or Midnight | night buyer (0%, +5%, +10%) |
| `CargoReceiver` | `Site` | buys sealed cargo; ground floor of the parking garage and Harbor Freight |
| `NightVendor` | on the van or person model | hidden during the Day Shift |
| `BankDesk`, `Atm` | – | account desk; ATMs never take Dirty Cash |
| `JobBoard` | – | list of day jobs |
| `CourierDepot`, `DeliveryPoint` | `Title` | courier jobs; at least 6 doors, 120 studs apart from the depot |
| `RecyclePile`, `RecycleBin` | `Title` | recycling |
| `KitchenCounter`, `CustomerTable` | `Title` | restaurant |
| `PalletRow`, `FreightBay`, `FreightDrop` | `Title` | warehouse and freight |
| `PoliceDesk`, `EvidenceDesk` | – | end of a patrol; stolen cargo handed in |
| `HeistConsole` | `Heist` = bank | terminal that starts the heist |
| `HeistPanel` | `Heist`, `Panel` A or B | the two colour panels |
| `HeistVault` | `Heist`, `Angle` | door that opens; its pivot must be the hinge |
| `HeistBox` | `Heist`, `Title`, `Theme` | vault container |
| `HeistCash` | `Heist`, `Id` (unique), `Amount` | cash pile |

When the bank carries its heist tags, also add the line `decoder:5|10|Starts the bank heist|Terminal|live` to `tools/catalog/v3/mechanics.txt` and run `node tools/catalog/build.cjs`: the heist needs one Epic Decoder, and it is off sale until there is a bank to use it on.
Map v37 already names its loot points, alarm boxes and doors; the names are in `blender/overhaul37`. They are not tags yet.

## Merge checklist

1. Save a backup of the shared place. 2. Import the motel of the teammate. 3. Add the motel anchors above and check them in a local copy (PlaceId 0). 4. Import city map v37 from `blender/overhaul37/roblox`, with the box colliders. 5. Add the city tags. 6. Run `tests` and the play test. 7. Only then sync with `tools/team-sync.ps1` after a review.
