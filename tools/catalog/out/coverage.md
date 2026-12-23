# Feature coverage

Every link an item can have, what consumes it and where the player sees it. `live` = playable in this branch, `data` = rules and tests exist, world action still missing, `planned` = not started; planned items never enter sale or loot tables.

| Link | Chapter | Consumed or used by | Screen | State | Items |
|---|---|---|---|---|---|
| set | §10 | Collection Table packs a full set, every piece also sells alone | Collection | data | 159: SS001, SS002, SS003, SS004 … |
| salv | §19 | Salvage turns it into the listed materials | Workbench | data | 89: SS002, SS003, SS004, SS005 … |
| mat | §06 | Recipes, weapon upgrades and building stages consume it | Workbench | live | 21: SS050, SS066, SS069, SS070 … |
| dust | §12 | Fusion recipes and Aura upgrades consume it | Fusion Machine | live | 4: SS110, SS111, SS112, SS341 |
| buy | §06 | Bought at the Black Market or the laptop | Black Market | live | 218: SS010, SS015, SS016, SS017 … |
| up | §06 | Upgrades one owned copy in place | Black Market | live | 29: SS026, SS027, SS078, SS079 … |
| wpn:AK-47 | §06 | Weapon slots 1 and 2, fires with its own model | Inventory, hotbar | live | 3: SS232, SS233, SS234 |
| wpn | §06 | Weapon slots 1 and 2, model and firing pending | Inventory, hotbar | data | 43: SS025, SS026, SS027, SS077 … |
| ammo | §06 | Reload of the matching weapon family | Hotbar | live | 5: SS029, SS323, SS404, SS413 … |
| armor | §05 | Armor slot, absorbs damage | Inventory | live | 9: SS028, SS039, SS193, SS223 … |
| slots | §05 | Sports bag slot, sets the bag size | Inventory | live | 4: SS419, SS420, SS421, SS652 |
| mask | §05 | Mask slot | Inventory | live | 1: SS509 |
| heal | §23 | Used from the hotbar, heals over time | Hotbar | live | 11: SS010, SS212, SS213, SS278 … |
| revive | §05 | Shortens a squad revive | Hotbar | planned | 1: SS508 |
| armorfix | §23 | Repairs the worn vest | Hotbar | live | 3: SS480, SS505, SS506 |
| stam | §19 | Eaten from the bag, restores stamina | Hotbar | data | 35: SS018, SS021, SS044, SS055 … |
| repair | §23 | Restores weapon condition | Workbench | planned | 9: SS038, SS180, SS181, SS348 … |
| key:green | §05 | Opens one small home safe | World prompt | data | 14: SS383, SS384, SS385, SS386 … |
| key:purple | §05 | Opens one security room | World prompt | live | 11: SS365, SS366, SS367, SS368 … |
| key:legendary | §05 | Opens one private vault | World prompt | live | 2: SS376, SS377 |
| key:exotic | §05 | Opens one metal cage in a vault | World prompt | data | 1: SS512 |
| key:creature | §12 | Opens creature lockers in a raid | World prompt | planned | 1: SS273 |
| key:depositpart | §11 | Half of a bank deposit key | Bank heist | planned | 1: SS122 |
| key:deposit | §11 | Opens bank deposit boxes | Bank heist | planned | 1: SS123 |
| key:evidence | §11 | Opens evidence lockers at the station | Police station | planned | 2: SS199, SS200 |
| key:exchange | §11 | Opens offices of the Sigma Exchange | Sigma Exchange | planned | 4: SS227, SS228, SS229, SS230 |
| key:yacht | §11 | Opens a captain's locker at the marina | Marina | planned | 1: SS493 |
| key:bankvault | §11 | Bank heist objective | Bank heist | planned | 1: SS632 |
| key:bankpower | §11 | Bank heist objective | Bank heist | planned | 1: SS633 |
| key:museum | §11 | Museum heist objective | Art Museum | planned | 1: SS634 |
| drill | §05 | Opens exactly one large safe | World prompt | data | 1: SS290 |
| decoder | §05 | Lowers the defense of one building | Raid | data | 3: SS117, SS119, SS511 |
| decoder:3 | §21 | Starts the bank heist | Terminal | live | 1: SS118 |
| fuse | §05 | Raises the defense of one socket | Settlement | data | 4: SS141, SS142, SS143, SS144 |
| alarm | §05 | Sends base alerts | Settlement | data | 4: SS015, SS016, SS017, SS446 |
| pick | §05 | Opens a trunk that may be robbed | World prompt | planned | 2: SS259, SS260 |
| cut | §11 | Opens the matching obstacle once | World prompt | planned | 4: SS046, SS047, SS167, SS325 |
| hack | §11 | Skips symbols of a heist terminal | Terminal | planned | 4: SS093, SS094, SS465, SS466 |
| quiet | §05 | Extends one alarm or silences one door | World prompt | planned | 2: SS217, SS514 |
| scan | §20 | Marks landmarks in range | Hotbar | planned | 6: SS043, SS252, SS291, SS292 … |
| spark | §18 | Lights sparklers and campfires | Hotbar | planned | 5: SS092, SS255, SS356, SS406 … |
| throw | §06 | Thrown effect without damage | Hotbar | planned | 4: SS157, SS161, SS166, SS414 |
| light | §20 | Hand light | Hotbar | planned | 1: SS342 |
| salvbonus | §19 | Passive bonus while carried when salvaging | Workbench | data | 3: SS095, SS346, SS445 |
| appraise | §10 | Shows exact sale values | Sale window | data | 1: SS121 |
| carry | §05 | Faster cargo carry | Inventory | data | 1: SS515 |
| police | §08 | Duty equipment of the current shift | Police locker | planned | 7: SS338, SS339, SS626, SS627 … |
| cosmetic | §20 | Look only | Wardrobe | planned | 11: SS107, SS160, SS183, SS328 … |
| car:trunk | §23 | Adds trunk slots | Garage | planned | 3: SS251, SS416, SS460 |
| car | §23 | Installed in a vehicle or redeemed for its class | Garage | planned | 31: SS049, SS054, SS059, SS061 … |
| kit:house | §09 | Building stage of the house | Building | live | 6: SS271, SS408, SS456, SS586 … |
| kit:furniture | §09 | Furniture pack | Building | live | 4: SS282, SS409, SS596, SS597 |
| kit:counting | §10 | Turns Dirty Cash into money | Money Launder | live | 6: SS034, SS035, SS036, SS569 … |
| kit:fence | §09 | Perimeter stage | Building | live | 7: SS037, SS102, SS152, SS287 … |
| kit:gate | §09 | Perimeter gate | Building | live | 3: SS600, SS601, SS602 |
| kit:fence2b | §09 | Perimeter stage that slows climbers | Building | data | 1: SS140 |
| kit:storage | §09 | Shelves of the plot storage | Building | live | 6: SS067, SS248, SS283, SS360 … |
| kit:cold | §12 | Jars and snacks of the plot | Building | live | 3: SS207, SS208, SS209 |
| kit:safe | §09 | Protected cells of the plot storage | Building | live | 3: SS249, SS284, SS411 |
| kit:cabinet | §09 | Protected cells of the plot storage | Building | live | 3: SS250, SS285, SS412 |
| kit:garage | §09 | Covered parking bay on the plot | Building | live | 3: SS060, SS245, SS610 |
| kit:cargobench | §10 | Opens cargo crates for processed loot | Cargo Bench | live | 1: SS075 |
| kit:assembler | §12 | Presses Aura Orbs into cores | Assembler | live | 1: SS083 |
| kit:harvester | §12 | Moves ripe jars to the Cold Lockers | Farm | live | 1: SS556 |
| kit:conveyor | §12 | Lends rack jars to the machines | Farm | live | 1: SS557 |
| kit:irrigation | §12 | Faster growth of one station | Farm | live | 1: SS203 |
| kit:lights | §09 | Decor of the plot | Building | live | 1: SS598 |
| kit:sign | §09 | Decor with the owner's name | Building | live | 1: SS599 |
| kit:trophy | §09 | Decor of the plot | Building | live | 1: SS584 |
| kit:frames | §09 | Decor of the plot | Building | live | 1: SS585 |
| kit:turntable | §09 | Decor of the plot | Building | data | 1: SS614 |
| kit:door | §09 | Base door | Building | data | 2: SS608, SS609 |
| kit:farm | §12 | Grow station stage | Farm | live | 5: SS175, SS176, SS563, SS564 … |
| kit:aura | §12 | Aura Factory | Aura Factory | live | 3: SS084, SS085, SS086 |
| kit:fusion | §12 | Fusion Machine | Fusion Machine | live | 3: SS082, SS558, SS559 |
| kit | §09 | Placed on the plot | Building | data | 32: SS056, SS062, SS096, SS105 … |
| castle | §09 | Castle module | Building | data | 7: SS588, SS589, SS590, SS591 … |
| track | §12 | Upgrade step of a grow station | Farm | live | 5: SS550, SS551, SS552, SS553 … |
| counting:speed | §10 | Module socket of a Counting Desk | Money Launder | live | 1: SS572 |
| counting:capacity | §10 | Module socket of a Counting Desk | Money Launder | live | 1: SS573 |
| counting:efficiency | §10 | Module socket of a Counting Desk | Money Launder | live | 1: SS574 |
| counting:storage | §10 | Module socket of a Counting Desk | Money Launder | live | 1: SS575 |
| counting | §10 | Module socket of a Counting Desk | Money Launder | data | 3: SS576, SS577, SS578 |
| bench | §12 | Socket of a workbench or Cargo Bench | Workbench | data | 14: SS041, SS068, SS129, SS136 … |
| farm:3 | §12 | Planted in a grow station | Farm | live | 2: SS526, SS527 |
| farm:4 | §12 | Planted in a grow station | Farm | live | 2: SS528, SS529 |
| farm:5 | §12 | Planted in a grow station | Farm | live | 2: SS530, SS531 |
| farm:boost | §12 | Shortens one growth | Farm | live | 1: SS555 |
| farm | §12 | Planted or installed in a grow station | Farm | data | 5: SS151, SS289, SS468, SS485 … |
| aura | §12 | Loaded into an Aura Factory | Aura Factory | live | 6: SS532, SS533, SS534, SS535 … |
| mut | §12 | Adds mutation luck | Aura Factory | data | 1: SS537 |
| essence | §12 | Fusion and delivery input | Fusion Machine | live | 7: SS476, SS477, SS538, SS539 … |
| orb | §12 | Pressed into Aura Cores | Assembler | live | 1: SS543 |
| core | §12 | Packed into shipping crates or used for Fusion | Shipping | live | 1: SS544 |
| mutation | §12 | Fusion result, sold or displayed | Collection | data | 3: SS546, SS547, SS548 |
| pack | §12 | Packing material | Shipping | live | 2: SS341, SS560 |
| lab | §12 | Fusion catalyst or instrument | Fusion Machine | data | 6: SS045, SS168, SS304, SS452 … |
| stolen | §05 | Night receivers only | Sale window | live | 7: SS520, SS521, SS522, SS523 … |
| sealed | §10 | Sold sealed at night | Sale window | live | 7: SS520, SS521, SS522, SS523 … |
| process | §10 | Opened at a Cargo Bench for a higher value | Cargo Bench | live | 5: SS520, SS521, SS522, SS524 … |
| legal | §04 | Belongs to a Day contract | Contracts | live | 4: SS516, SS517, SS518, SS519 |
| job | §04 | Belongs to a Day or Night contract | Contracts | live | 4: SS516, SS517, SS518, SS644 |
| job:any | §04 | Lists the stops of the current contract | Contracts | data | 1: SS519 |
| dirty | §10 | Becomes money at a Counting Desk or a bank fee | Money Launder | live | 5: SS076, SS265, SS566, SS567 … |
| return | §04 | Returned by Day for a reward | Contracts | planned | 1: SS265 |
| evid | §08 | Logged at the police station | Police station | planned | 3: SS149, SS337, SS629 |
| office | §09 | Handed in at the Title Office | Title Office | data | 1: SS148 |
| deed | §09 | Required for a Settlement title | Title Office | live | 4: SS242, SS243, SS244, SS513 |
| permit | §09 | Shortens a running expansion | Title Office | data | 3: SS398, SS399, SS400 |
| patch | §05 | Unlocks Safe Patch cells | Inventory | data | 1: SS510 |
| layout | §09 | Extra layout slot | Building | data | 2: SS624, SS625 |
| contracts | §04 | Extra contract slot | Contracts | data | 1: SS646 |
| ticket | §05 | Recovery of a lost bag | Death screen | live | 1: SS645 |
| season | §14 | Season reward | Battle Pass | planned | 2: SS647, SS648 |
| utility | §09 | Plot service | Building | data | 1: SS579 |
| legacy | §06 | Found in the city only, never sold | - | live | 16: SS028, SS039, SS193, SS220 … |
