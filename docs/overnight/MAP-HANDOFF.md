# Map hand-off: anchors the game looks for

Status for the motel: **WAITING_FOR_TEAMMATE_MAP**. No motel file, scene or copy was opened for editing. Nothing below exists in the shared place yet.

**The city wires itself.** Once a model named `SkibidiSpringsV37` (made by `blender/overhaul37/roblox/Place_Map.luau`) is in Workspace, `CityService` puts all city anchors of the table below in place, at any position, turn or scale. Nothing has to be tagged by hand. The places are in `src/server/Core/CityAnchors.luau`, made by `blender/overhaul37/city/build.js`. Without that model the service does nothing. The table still tells what each tag means, for other maps and for the motel.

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
| `TaxiStop` | `Title` | taxi; at least 5 signs at the curb, some of them 200 studs apart; a car must be able to stop within 26 studs |
| `BrokenCar` | `Title` | road service; at least 4 parked cars, 120 studs apart, one side free to stand at |
| `FishingSpot` | `Title` | fishing; the pier hands out the contract, no job board needed |
| `CraneDesk` | `Title` | crane work on the quay |
| `CourierDepot`, `DeliveryPoint` | `Title` | courier jobs; at least 6 doors, 120 studs apart from the depot |
| `RecyclePile`, `RecycleBin` | `Title` | recycling |
| `KitchenCounter`, `CustomerTable` | `Title` | restaurant |
| `PalletRow`, `FreightBay`, `FreightDrop` | `Title` | warehouse and freight |
| `PoliceDesk`, `EvidenceDesk` | – | end of a patrol; stolen cargo handed in |
| `HeistConsole` | `Heist` = bank, station, exchange, hotel, casino, club or museum | terminal that starts the heist, one per place |
| `HeistPanel` | `Heist`, `Panel` A or B | the two colour panels of the bank; panel A alone for the exchange, hotel, casino and museum |
| `HeistClue` | `Heist` = hotel, `Index` 1 to 4 | a note with one digit of the guest code |
| `HeistVault` | `Heist`, `Angle` | door that opens; its pivot must be the hinge. Without one, the inner doors of the building are the lock |
| `HeistBox` | `Heist`, `Title`, `Theme` | vault container |
| `HeistCash` | `Heist`, `Id` (unique in its heist), `Amount` | cash pile |
| `HeistCargo` | `Heist`, `Id`, `Item` (a stolen cargo id) | spot on the floor where the cargo stands once the heist is open |
| `Lift` | `Line`, `Index` 1, 2, …, `Floor`, `Heist` (optional) | E brings a player to the next open floor; a floor with `Heist` opens only while that heist runs |

Every major heist needs one Rare Decoder. It is on sale only while the place has a `HeistConsole` (attribute `MajorHeist` on ReplicatedStorage), so nobody buys a ticket for a bank that is not there.

### The seven major places in map v37

All positions come from `src/server/Core/CityAnchors.luau`. Every place was played from the ticket to the exit in the private copy of the map. The objects marked "stand-in" work, but use a general model.

| Place | Puzzle | Reward besides the boxes | Still missing as an own object |
|---|---|---|---|
| Bank of Skibidi Springs | colour panels, then the wheel | $125,000 cash | – |
| Skibidi PD | put six things on their evidence shelves | $60,000 cash, 1 Electronics Crate | evidence shelf with labels (stand-in: screen) |
| Sigma Exchange | turn nine data tiles | $90,000 cash, 2 Electronics Crates | game drive (stand-in: Electronics Crate) |
| Lagoon Grand Resort | four notes with one digit each | $30,000 cash, Penguin Crown safe | luggage, notes as paper models (stand-in: card) |
| Pixel Crown Casino | six pairs of tiles | $75,000 cash, 1 Portable Safe | chip rack |
| Luna Rizz | repeat a light pattern, three rounds | $50,000 cash, 1 Portable Safe | mixing desk with four lit pads (stand-in: screen) |
| Museum of Modern Art | find the authentic picture, three rounds | $20,000 gold leaf, Golden Duck Statue, Last Brain Cell crate | separate paintings and sculptures as cargo |

CityService also uses what map v37 brings itself:

| In the map | What it becomes |
|---|---|
| 249 doors | an E prompt; public doors always, staff doors only for officers, forced at night by holding E for 2.5 to 8 seconds; the seven places with a major heist keep their inner doors shut until that heist runs |
| 409 shop and street containers | searched at night, their drawers, lids and safe doors move; 88 vault things of the major places are left to their heists |
| 16 fuse boxes and 99 alarm zones of the shops | the alarm of that shop |
| 16 checkpoint points | arrival in the city; officers arrive in the lobby of the police station |
| lamps | on at night, off by day |

`Rules.City.Homes = false` keeps the nine homes closed (no doors, no alarm, no loot) until their lock rules are decided.

## Merge checklist

1. Save a backup of the shared place. 2. Import the motel of the teammate. 3. Add the motel anchors above and check them in a local copy (PlaceId 0). 4. Import city map v37 from `blender/overhaul37/roblox`, with the box colliders. 5. The city tags come by themselves; the server prints `[CityService] 249 doors, 409 containers, 16 alarms, …`. 6. Run `tests` and the play test; in a copy with the map the part `city` of the play test walks to every place. 7. Only then sync with `tools/team-sync.ps1` after a review.
