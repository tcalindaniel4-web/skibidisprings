# Skibidi Springs – proiect Roblox (Rojo)

## Ce conține prima versiune
- **Salvarea datelor**: bani, nivel de Settlement, Rebirth-uri, inventar (DataStore, cu protecție să nu se încarce același cont pe două servere).
- **Trei hărți**: Triple T Motel, Skibidi Springs și Zona de Settlement-uri (deocamdată în același place, la distanță una de alta).
- **Harta lumii**: porțile galbene „Ieșire” deschid un meniu din care alegi unde mergi. Skibidi Springs cere alegerea Solo/Duo/Trio (doar Solo merge acum). Settlement-ul e blocat până îți cumperi titlul.
- **Biroul de Titluri** (cubul albastru din Triple T Motel): cumperi titlul de Settlement următor. Primul costă $50.000.
- **HUD**: bani, locația, nivelul de Criminal în oraș și titlul de Settlement.

În Studio primești automat **$100.000 de test** (doar în Studio, nu în jocul publicat).

## Pași de instalare (o singură dată)
1. Deschide **VS Code** → Extensions (Ctrl+Shift+X) → caută **Rojo** (autor: evaera) → Install.
2. Extensia îți oferă să instaleze **Rojo** și **pluginul Rojo pentru Roblox Studio**. Acceptă amândouă.
3. În VS Code: File → Open Folder → alege folderul `skibidi-springs`.

## Cum pornești jocul de fiecare dată
1. În VS Code apasă Ctrl+Shift+P → scrie **Rojo: Open menu** → apasă pe `default.project.json` ca să pornească serverul Rojo.
2. Deschide **Roblox Studio** → New → **Baseplate**.
3. În Studio: tab-ul **Plugins** → **Rojo** → **Connect**. Scripturile apar automat în joc.
4. Ca să se salveze datele în Studio: **Home → Game Settings → Security → Enable Studio Access to API Services** (jocul trebuie salvat/publicat pe Roblox o dată: File → Publish to Roblox).
5. Apasă **Play**.

## Ce să testezi
1. Apari la Triple T Motel cu $100.000.
2. Mergi la cubul albastru „Biroul de Titluri” și ține apăsat E → cumperi „Teren Gol” cu $50.000.
3. Mergi la poarta galbenă „Ieșire” și ține apăsat E → se deschide harta lumii.
4. Încearcă Skibidi Springs → Solo, apoi Zona de Settlement-uri.
5. Ieși din joc și reintră: banii și titlul trebuie să fie salvate (dacă ai activat API Services).

## Hărțile generate automat
Când apeși **Play**, serverul construiește singur hărțile:
- **Skibidi Springs**: oraș pe plajă la apus, cu clădiri pastel, neoane, palmieri, plajă și ocean, felinare colorate, 7 clădiri importante (Banca Skibidi, Muzeul Brainrot, Mall-ul Neon, Secția de Poliție, Hotel Flamingo, Bijuteria Diamant, Benzinăria Sunset) și cele 5 dube de stash în locuri fixe.
- **Triple T Motel**: motel cu două etaje în deșert, firmă mare cu neon, parcare, piscină, Biroul de Titluri și remorca Black Market.
- **Zona de Settlement-uri**: iarbă, 16 terenuri cu garduri, palmieri și felinare.

Orașul arată la fel de fiecare dată, deci stash-urile și clădirile importante nu se mută.

**Vrei să le modifici de mână?** Apasă Play, în Explorer copiază `Workspace/Maps`, oprește jocul și lipește-l în `Workspace`. De acum scriptul folosește hărțile tale și nu le mai generează.

## Hărțile tale
Hărțile de acum sunt doar plăci de test. Când îți construiești harta în Studio, pune-o în `Workspace/Maps/Motel` (sau `City`, `Settlement`) și păstrează piesele cu aceste nume:
- `Spawn` – unde apar jucătorii
- `ExitGate` – poarta care deschide harta lumii
- `TitleOffice` – doar la Motel, biroul de titluri

Scriptul le folosește pe ale tale și construiește doar ce lipsește.

## Structura
- `src/shared` – lucruri folosite de server și client (`Config.luau` are toate prețurile și cifrele jocului)
- `src/server` – logica de pe server (`Services/`)
- `src/client` – interfața jucătorului
