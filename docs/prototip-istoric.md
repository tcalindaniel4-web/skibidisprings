# Skibidi Springs – proiect Roblox (Rojo)

Joc Roblox scris în Luau și sincronizat în Studio cu Rojo. Hărțile sunt făcute în Blender și cu texturile din `Texturi/`.

## Ce conține jocul acum
- **Salvarea datelor**: bani, nivel de Settlement, Rebirth-uri, inventar și ce ai deblocat la Black Market (DataStore, cu protecție să nu se încarce același cont pe două servere).
- **Trei hărți**: Triple T Motel, Skibidi Springs și Zona de Settlement-uri (deocamdată în același place, la distanță una de alta).
- **Harta lumii**: porțile galbene „Ieșire” deschid un meniu din care alegi unde mergi. Skibidi Springs cere alegerea Solo/Duo/Trio (doar Solo merge acum). Settlement-ul e blocat până îți cumperi titlul.
- **Biroul de Titluri** (Triple T Motel): cumperi titlul de Settlement următor. Primul („Teren Gol”) costă $50.000; titlurile mari cer Rebirth-uri.
- **Black Market** (remorca de lângă motel): obiectele se **cercetează** o dată (le deblochezi pentru totdeauna) și apoi se **cumpără** de câte ori vrei. Fiecare obiect cere un nivel de Settlement. Categorii: arme, armură și medicale, unelte de hoț, apărare, vehicule, blueprinturi. De la nivelul 4 de Settlement poți cumpăra și de la laptopul din bază.
- **Interfața**: meniul din stânga (bani, Inventar `G`, Black Market `B`, Settlement `T`, Rebirth), sus locația și titlul, în oraș rolul, nivelul de Criminal și stelele de wanted, plus notificări.
- **Orașul**: insule făcute în Blender, poduri cu bariere de poliție (polițiștii le închid, criminalii le pot sparge), catapulte de evadare pe insule și ușile camerelor de motel care se deschid.

În Studio primești automat **$100.000 de test** (doar în Studio, nu în jocul publicat).

## Retexturările cu pozele din `Texturi/`
- **Motelul (Motel Re-texture)**: parcarea, drumul, aleile, curtea piscinei, platformele biroului și ale remorcii, potecile și iarba sunt un model din Blender (`blender/motel_grounds.py` → `blender/motel_grounds.fbx`). Jocul îl folosește când găsește `ServerStorage.MotelGroundsBlender`. Cum se importă: [docs/motel-grounds-import.md](docs/motel-grounds-import.md).
- **Orașul (City Re-texture)**: materialele place-ului (nisip, pământ, iarbă, asfalt, trotuar, beton, lemn) folosesc pozele tale. Când se încarcă orașul, piesele de teren din `Workspace/Maps/City/SkibidiSprings_Map` trec pe materialul potrivit (`MapBuilders.RetextureCity`).
  - Materialele sunt comune tuturor hărților, deci și piesele de pe motel și Settlement cu aceste materiale arată pozele tale.
  - ID-urile pozelor încărcate pe Roblox sunt în `src/shared/Textures.luau` (`owner_*`).

## Pași de instalare (o singură dată)
1. Instalează **Rojo** (github.com/rojo-rbx/rojo) și **pluginul Rojo** pentru Roblox Studio. Merge și extensia Rojo din VS Code, care le instalează pe amândouă.
2. Opțional, pentru modelele 3D: **Blender** (scripturile rulează cu `blender --background --python <script>.py`).

## Cum pornești jocul de fiecare dată
1. Pornește serverul Rojo din folderul proiectului: `rojo serve default.project.json` (port 34872).
2. Deschide place-ul jocului în **Roblox Studio** (are deja hărțile, modelele importate și materialele).
3. În Studio: tab-ul **Plugins** → **Rojo** → **Connect**. Scripturile se sincronizează automat.
4. Ca să se salveze datele în Studio: **Home → Game Settings → Security → Enable Studio Access to API Services**.
5. Apasă **Play**.

Un place nou se poate face și fără Rojo: `python tools/build_place.py` scrie `SkibidiSprings.rbxlx`, cu scripturile, modelele din `assets/` și materialele cu pozele tale.

## Ce să testezi
1. Apari la Triple T Motel cu $100.000.
2. Mergi la Biroul de Titluri și ține apăsat E → cumperi „Teren Gol” cu $50.000.
3. Apasă `B` sau mergi la remorca Black Market → cercetează și cumpără un obiect.
4. Mergi la poarta galbenă „Ieșire” și ține apăsat E → se deschide harta lumii.
5. Încearcă Skibidi Springs → Solo, apoi Zona de Settlement-uri.
6. Ieși din joc și reintră: banii, titlul și obiectele trebuie să fie salvate (dacă ai activat API Services).

## Hărțile
`WorldBuilder` construiește o hartă doar dacă `Workspace/Maps/<nume>` e gol, iar piesele lipsă (spawn, poartă) le adaugă oricum. Dacă construiești o hartă de mână, pune-o în `Workspace/Maps/Motel` (sau `City`, `Settlement`) și păstrează piesele cu aceste nume:
- `Spawn` – unde apar jucătorii
- `ExitGate` – poarta care deschide harta lumii
- `TitleOffice` – doar la Motel, biroul de titluri

Modelele din Blender stau în `ServerStorage` și jocul le folosește când le găsește:

| Model în ServerStorage | Din | Ce face |
|---|---|---|
| `MotelBlender` | `assets/MotelBlender.rbxmx` (sincronizat de Rojo) | clădirea motelului |
| `MotelGroundsBlender` | `blender/motel_grounds.fbx` (import manual) | terenul motelului cu texturile tale |
| `NeonStripBlender`, `PalmCivicBlender` | `blender/insule/*.fbx` (import manual) | străzile, trotuarele și decorul insulelor |

## Structura
- `src/shared` – folosit de server și client: `Config.luau` (prețuri, titluri, Black Market), `Textures.luau` (ID-urile texturilor), `Format.luau`
- `src/server` – logica de pe server (`Services/`: date, titluri, călătorie, Black Market, poduri, catapulte, uși, construirea hărților)
- `src/client` – interfața jucătorului (`UI/`) și catapultele
- `blender/` – scripturile și modelele Blender (motelul, terenul motelului, insulele, orașul)
- `Texturi/` – pozele tale pentru texturi; `blender/tex/grounds/` are copiile ajustate de `tools/grade_textures.py`
- `docs/` – instrucțiuni de import și planurile/design-urile fiecărei schimbări (`docs/superpowers/`)
- `preview/` – randări și capturi pentru verificare
- `tools/` – `build_place.py` (place fără Rojo), `grade_textures.py`

## Ramuri pe GitHub
- `main` – versiunea stabilă (ultimele: „Motel Re-texture”, „City Re-texture”)
- `muiuirl` – ramura de lucru
- `toma` – ramura proprietarului
