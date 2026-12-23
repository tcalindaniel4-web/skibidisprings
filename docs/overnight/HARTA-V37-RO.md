# Harta v37: interioare mai mici și case de jefuit

Sursa: `blender/Skibidi-Springs-v37.blend`. Pentru Roblox: `blender/overhaul37/roblox`. Poze: `blender/overhaul37/captures`. Nu e importată și nici publicată.

## Mobila

- 218 feluri de obiecte micșorate din 251, adică 1.878 de piese așezate.
- O piesă ocupă în medie cu 47% mai puțin loc pe podea și are 76% din înălțimea veche.
- Scaunele nu depășesc personajul, iar seiful mare e cât un personaj Roblox.
- Mai mult loc liber în fiecare interior verificat. Exemple, cât din podea e liber înainte și după: Brrr Arms 68% → 77%, livingul Tralala 53% → 62%, Capi Karat 68% → 76%, Family Home 01 44% → 51%.

## Casele

| Casă | Nivel | Loc securizat | Containere |
|---|---|---|---|
| Family Home 01 | Green | un seif | 7 |
| Family Home 02 | Green | un seif | 5 |
| Family Home 03 | Green | un seif | 7 |
| Villa Solana | Green | un seif | 7 |
| Villa Glassmaxx | Purple | cameră de securitate | 15 |
| The Sigma Lookout | Purple | cameră de securitate | 15 |
| Palm Fever Lodge | Purple | cameră de securitate | 15 |
| Capi Manor | Legendary | seif-cameră cu 4 seifuri mari | 25 |
| Villa Tralala | Legendary | seif-cameră cu 3 seifuri mari | 22 |

În total 118 containere. Seifurile și dulapurile se deschid 15 grade și rămân așa după jaf. Ușile camerelor se deschid complet.

## Verificat

Doi jucători reali, într-o copie locală: 89 din 89. Fără cheie, cu cheia greșită, de departe sau prin perete, serverul refuză. Un obiect ajunge la un singur jucător. Toate cele 28 de treceri de ușă sunt libere.

Dimensiune față de v36: 1.481 de modele în loc de 1.433 și 2.404.324 de triunghiuri în loc de 2.394.479. Trei case se încarcă în Studio în 6,3 secunde.

## Cutiile de coliziune au fost corectate

Pe 23 decembrie la 10:07 am refăcut `blender/overhaul37/roblox/Solids.luau` (16.578 de cutii). Dacă ai copiat fișierul înainte de ora asta, ia-l pe cel nou: cu cel vechi, unele locuri nu se puteau atinge pe jos.

La 13:49 l-am completat încă o dată (16.662 de cutii). Pontoanele și docurile se vedeau, dar nu aveau podea, deci jucătorul cădea prin ele. Cutiile noi sunt la sfârșitul fișierului, sub `#Pier_decks`. După un export nou se adaugă cu `node blender/overhaul37/city/decks37.js write`. Măsurat în Studio pe copia hărții: podeaua există pe toate pontoanele, iar un corp de mărimea personajului nu cade. Rosturile dintre scânduri au fost închise după aceea, verificat prin calcul.

## Neverificat

- Importul real al fișierelor în Roblox, condusul pe hartă și viteza jocului cu orașul întreg.
- Fereastra de jaf lângă modelele adevărate.
- În branch-ul nou, restul orașului v37 e legat de joc într-o copie privată, dar casele încă nu. Jaful lor a fost testat separat, cu fișierele din `overhaul37/roblox`.

## Lucruri existente pe care le-am schimbat

- **Arhivate, nu șterse:** 131 de obiecte de la Capi Beach Bar și Brain Freeze, seifurile mici vechi din cele patru case verzi, mașina din garajul Lookout, un scaun de bar și patru puncte de jaf la Solana, un poster, câteva dulapuri și valize.
- **Șterse:** 40 de piese de test rămase din v36.
- **Mutate:** o bancă, câteva lămpi, un hidrant, trecerea de pietoni de lângă Family Home 02, stația de autobuz de la muzeu, 23 de plante, mobila care stătea în fața ușilor.
- **Refăcute:** tejghelele din secție, bijuterie, farmacii și cele șase magazine; paturile din casele de familie sunt acum de o persoană.
- Parcarea băncii a rămas exact cum era.
