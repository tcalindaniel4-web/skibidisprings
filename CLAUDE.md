@AGENTS.md

Follow the collaboration and release instructions in README.md.

# PERMANENT RULE: ENGLISH ONLY

The official language of Skibidi Springs is English. This applies to every current and future task.

- Write all in-game content in natural, consistent English for an international gaming audience: building, business, street and district names, road and traffic signs, billboards, storefront, bridge, checkpoint and interior signage, warning labels, item names and descriptions, UI, menus, notifications, interaction prompts, missions, objectives and NPC dialogue.
- Name all development assets in English: Blender objects and collections, Roblox instances, files, scripts, variables and code comments.
- When you change existing content, translate Romanian text that players can see. Keep its meaning and function.
- Preserve established proper names, internal identifiers and saved-data keys.
- Chat with the project owner can stay in Romanian. Everything that goes into the game or the asset files is in English.

# Contextul proiectului

Actualizat în urma integrării catalogului de loot V2. Acest document este un punct de pornire pentru Claude pe calculatorul proprietarului. Citește codul actual și verifică Studio înainte de a modifica funcționalități existente.

## Proiectul activ și colaborarea

- Repository local: `C:\Users\tcali\Desktop\rub cacat\ssr`. GitHub: `tcalindaniel4-web/skibidisprings`.
- Experiența comună din Roblox Studio: `rob ccacat`, PlaceId `129525890351031`, UniverseId `10788286289`. Verifică ID-urile înainte de orice editare. Ultima inspecție a raportat versiunea 102.
- Branch verificat: `feature/oras-blender`, ultimul commit local `cb5caf4`. La momentul predării existau multe modificări și fișiere noi necomise, inclusiv loot, inventar, animații, shooting, mașini și modele. Acestea reprezintă muncă existentă. Păstrează-le înainte de orice schimbare de branch, merge sau sincronizare.
- Git gestionează scripturile și asset-urile mapate prin `default.project.json`. Studio gestionează scena completă, Maps, Terrain, Lighting și Inputs. Fișierele .rbxlx și .rbxl vechi sunt referințe sau copii de test. Folosește experiența identificată prin PlaceId pentru verificarea scenei actuale.
- Colegul lucrează pe aceeași experiență. Urmați regulile din AGENTS.md și README.md pentru branch-uri, testare, review și sincronizare. Nu suprascrie scena comună printr-un build Rojo sau o copie veche.
- Codul local și Studio pot fi temporar diferite. Compară sursele și păstrează modificările ambilor colaboratori. Publicarea cere o solicitare explicită.

## Economia V3 (branch `feature/economy-v3`, 23 decembrie 2026)

Lucrată în folderul `ssr-overnight`, pornind de la `7ca1f76`. Este doar locală: netrimisă, neunită, nepublicată. Citește întâi `docs/overnight/STATUS.md`, apoi `docs/overnight/MAP-HANDOFF.md`.

- Obiecte: `src/shared/Items` este generat. Schimbă textele din `tools/catalog/v3` și rulează `node tools/catalog/build.cjs`. Un obiect se vinde sau se găsește doar în starea `live`.
- Reguli: module simple în `src/server/Core`, fiecare cu un fișier în `tests`. Serviciile din `src/server/Services` verifică jucătorul și cheamă regula. Numerele sunt în `src/shared/Rules.luau`.
- Fiecare cerere care mută bani sau obiecte are un id unic (`Ops.Seen`, `Ops.Keep`). Un câmp nou salvat trebuie numit în `Rebirth.Keep` sau `Rebirth.Wipe`.
- Funcțiile din oraș apar prin etichete CollectionService. Fără etichetă, funcția lipsește.
- Teste: `tests.project.json` (reguli), `play.project.json` (joc real, unul sau doi jucători), `demo.project.json` (două platforme de încercat cu mâna).
- Evenimentele jucătorului trec prin `ShiftService.Note(player, cheie, cât, ce)`. Misiunile, realizările și primii pași ascultă acolo; o misiune nouă se scrie doar în `Rules.Missions`.
- Paginile din fereastra lobby-ului (Missions, Outfits, Settings, Battle Pass) se deschid cu atributul `LobbyPage` pe PlayerGui, apoi `SeasonOpen = true`.
- Oprite până la o decizie: jefuirea bazelor, Rebirth și clanurile pe servere publice, partea plătită a sezonului.
- Secțiunile de mai jos despre catalogul V2, prețuri și Black Market descriu starea dinainte.

## Direcția jocului

Joc Roblox third-person de tip crime sandbox/extraction, cu identitate Brainrot proprie și decor urban low-poly. Skibidi Springs este orașul principal, iar Triple T Motel este zona de start și hub. Hărțile și clădirile au fost lucrate în Blender, cu modele Meshy și corecții manuale. UI-ul are culori mov, roșu, cyan, contururi neon, font îngroșat și un HUD compact. Păstrează coerența stilului.

## Sisteme și fișiere importante

Toate căile de mai jos sunt relative la repository-ul ssr.

| Sistem | Fișiere |
|---|---|
| Cameră over-the-shoulder, mouse lock, FOV, shoulder swap | src/client/ShoulderCamera.client.luau |
| Mișcare în opt direcții, sprint, crouch, slide, jump, cover | src/client/StreetKidMove.client.luau, StreetKidMotion.luau, StreetKidRifleJump.luau, src/server/StreetKidStance.server.luau |
| Shooting AK de test, crosshair, muniție și admin menu | src/client/Rifle.client.luau, src/server/Rifle.server.luau, assets/StreetAK.rbxmx |
| Main menu și UI | src/client/Lobby.client.luau, Main.client.luau, UI/Hud.luau, UI/SideMenu.luau, UI/Theme.luau, UI/Kit.luau |
| Inventar și hotbar | src/client/UI/Inventory.luau, InventoryState.luau, Hotbar.luau, src/server/Services/InventoryService.luau |
| Loot și drag-and-drop | src/client/UI/Drawer.luau, ItemDrag.luau, src/server/Services/LootService.luau |
| Catalog, dimensiuni și iconițe | src/shared/Config.luau, LootPage1.luau–LootPage5.luau, Icons.luau |
| DataStore și salvări | src/server/Services/DataService.luau |
| Black Market | src/client/UI/BlackMarket.luau, src/server/Services/BlackMarketService.luau |
| Mașini | src/client/Cars.client.luau, src/server/Services/CarService.luau, Vehicles.luau, src/shared/CarPhysics.luau, assets/Cayenne.rbxmx, Supercar.rbxm |
| Hartă și deplasare între zone | src/server/Services/WorldBuilder.luau, MapBuilders.luau, MotelColliders.luau, TravelService.luau, src/client/UI/WorldMap.luau |

Comenzi de joc utile pentru testare: G inventar, 1–5 hotbar, E interacțiune/loot, V mașină, X schimbă umărul camerei, Q cover, C/Ctrl crouch (slide în sprint), Shift sprint, click dreapta aim, R reload, F6 admin menu. Verifică keybind-urile efective în scripturi dacă le modifici.

## Ultima implementare — catalogul V2

- 495 de obiecte și variante, cu nume și descrieri noi Brainrot, iconițe stilizate originale și rarități. Catalogul interactiv și sursele grafice sunt în directorul părinte, `../LootLab/Catalog-V2.html`, `../LootLab/V2/catalog.json`, `../LootLab/V2/png/`, `../LootLab/V2/svg/`. Pachetul complet este `../LootLab/Loot-V2.zip`.
- Toate intrările au fost integrate în cele cinci module LootPage. ID-urile vechi pentru obiectele echivalente au fost păstrate pentru compatibilitate cu inventarele salvate.
- Opt planșe Roblox de câte 1024×1024, fiecare cu 64 de celule de 128×128. Asset ID-urile și indexul sunt în `src/shared/Config.luau`. `Kit.luau` folosește ImageRectOffset și ImageRectSize pentru a afișa iconița. Nu reîncărca planșele existente fără motiv.
- Dimensiunile sunt 1×1, 2×1, 1×2, 2×2, 3×2, 4×1 și 4×2. Pentru 492 de intrări au fost verificate dimensiunile referinței, iar trei au dimensiuni propuse. `Config.Shape`, `Config.Area` și `Config.Pack` sunt folosite pe client și server. Păstrează această logică comună.
- Inventarul are șase coloane. Capacitate fără geantă 18, Sport Bag mic 24, mare 30, expediție 36, legendar 42. Armura și Sport Bag ocupă 2×2 înainte de echipare și eliberează spațiu când sunt echipate.
- Containere: sertar mic 18 sloturi, sertar mare 24, seif 24, seif mare 30. Serverul generează aleatoriu cantitatea, tipul și raritatea, păstrează conținutul la redeschidere și dezvăluie obiectele pe rând (1–2 secunde). Containerele golite se reumplu după 5 minute. Există containere de test în Triple T Motel.
- Drag-and-drop între container, ghiozdan și echipament. Serverul validează distanța, vizibilitatea, capacitatea, disponibilitatea obiectului și compatibilitatea slotului. Inventarul este împachetat automat, deci poziția exactă a unui obiect în grilă nu este persistentă.
- Ultimele verificări: Rojo build și `node tools/check.cjs` au trecut; s-au încărcat toate cele opt planșe în Studio; 1000 de grile, 4000 de generări de loot și toate cele 495 de intrări au fost verificate. S-a inspectat vizual un seif de test cu toate cele șapte formate. Testele acestea descriu starea de la predare și trebuie repetate după modificări.

## Ce rămâne de făcut

- Asigurarea sincronizării complete cu GitHub: conservă toate schimbările locale, verifică diferențele cu Studio, grupează modificările coerent și folosește branch-uri și pull request-uri conform regulilor de colaborare.
- Modele 3D și comportamente distincte pentru armele noi. În prezent există shooting AK de test. Catalogul afișează armele, dar acesta nu garantează că fiecare armă are model, profil de tragere, animații sau efecte proprii.
- Economia obiectelor V2: prețuri, vânzare, echilibrare rarități, loot specific pe tip de locație și funcționalități de colecție. Intrările LootOnly sunt excluse din cumpărarea Black Market.
- Obiectele speciale, vehiculele și construcțiile din catalog necesită încă mecanici specifice. Verifică funcționalitatea înainte de a o declara completă.
- Extinderea containerelor din toate hărțile, test multiplayer cu ambii colaboratori, verificarea salvării obiectelor noi după deconectare/reconectare.
- Testarea tuturor combinațiilor drag-and-drop, inclusiv inventar plin, echipament ocupat și două persoane care lootează același container.

## Reguli de lucru și verificare

- Începe cu `git status -sb`, citește AGENTS.md și README.md. Verifică sursele înainte de editare, în special fiindcă există modificări necomise.
- Folosește `node tools/check.cjs` și `tools/rojo-7.8.0/rojo.exe build -o <cale-fișier-temporar.rbxl>` pentru verificare locală, dacă executabilul este disponibil. Pentru test complet folosește o copie locală Studio și verifică gameplay-ul.
- DataStore studio: `PlayerData_Studio_v1`. DataStore public: `PlayerData_v1`. Păstrează separarea și datele jucătorilor.
- Preferă scripturi mici, schimbări punctuale și validare pe server. Mapează asset-urile prin Rojo unde este potrivit și păstrează obiectele necunoscute ale scenei.
- Consemnează ce ai testat efectiv, ce lipsește și ce fișiere ai schimbat. Actualizează această secțiune la schimbări semnificative, astfel încât proprietarul să poată continua între Claude și Codex.
