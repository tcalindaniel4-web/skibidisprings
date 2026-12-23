# Raport de dimineață

**Încearcă întâi asta:** deschide [demo/Demo.rbxl](../../demo/Demo.rbxl) în Roblox Studio și apasă Play. Sunt două platforme simple cu câte un stand marcat pentru fiecare funcție nouă. Nu e o hartă, nu e motelul și nu salvează nimic. Traseul de cinci minute e mai jos.

## Pe scurt

- Toate cele 495 de obiecte au fost revizuite, iar 157 sunt noi. 112 se vând acum în joc. Restul sunt găsite la jaf sau rămân ascunse până au o funcție reală.
- Bucla principală merge cap-coadă în copia locală: muncă de zi, bancă, titlu, teren, construcție, fermă, numărat bani, noapte, jaf, vândut, Rebirth.
- Poliția, echipele, clanurile și sezonul cu 50 de niveluri merg și ele, testate cu doi jucători.
- Toate cele șapte jafuri mari merg, fiecare cu puzzle-ul lui: banca, secția de poliție, bursa, hotelul, cazinoul, clubul și muzeul.
- Orașul v37 e legat de joc într-o copie privată: 157 de locuri, toate accesibile pe jos sau cu liftul.
- Noi: misiuni zilnice și săptămânale, realizări, colecție, setări, cinci ținute salvate și primii pași pentru un jucător nou.
- **Nimic nu e în jocul comun.** Totul e doar pe calculatorul tău, pe un branch local. Colegul tău nu vede nimic din asta.
- **Nimeni nu a văzut încă ferestrele și mișcările cu ochiul liber.** Ecranul a fost blocat toată noaptea, așa că le-am verificat prin cifre și prin textul de pe ecran. La fel și tasta E: testele cheamă ce cheamă ea.

## Unde este

| | |
|---|---|
| Folder | `ssr-overnight`, lângă `ssr` |
| Branch | `feature/economy-v3`, local, netrimis pe GitHub |
| Pornit din | `7ca1f76`, cea mai nouă versiune locală a jocului |
| Harta v37 | `blender/Skibidi-Springs-v37.blend`, fișierele pentru Roblox în `blender/overhaul37/roblox` |
| Catalogul cu poze | [gallery.html](../../tools/catalog/out/gallery.html), se deschide în browser |
| Raportul hărții | [HARTA-V37-RO.md](HARTA-V37-RO.md) |
| Stadiul complet | [STATUS.md](STATUS.md), [ANIMATIONS.md](ANIMATIONS.md), [MAP-HANDOFF.md](MAP-HANDOFF.md) |

## Traseul de cinci minute în Demo.rbxl

1. **PICK UP AND SEARCH**: uită-te la sticlă și apasă E, apoi la medicament, apoi la sertar. Sticla intră direct în geantă, sertarul deschide fereastra de căutare.
2. **CARRY**: ridică lada cu E, mergi cu ea, pune-o jos cu E.
3. **TEST BOX**: ia armă, gloanțe, lucruri de vândut, bani murdari și un milion.
4. **BLACK MARKET**: cercetează o vestă, apoi cumpăr-o.
5. **TITLE OFFICE**: cumpără primul titlu. Primești teren.
6. **COUNTING STATION**: pune la numărat 20.000 de bani murdari.
7. **WORLD MAP → Settlement**: apasă N pe terenul tău și construiește.
8. **WORLD MAP → Skibidi Springs → Night Shift**: intră în camera deschisă la culoare de la TEST HOME, taie alarma la FUSE BOX, caută în sertar, vinde la NIGHT BUYER și ia banii de pe tejghea.
9. **BANK HEIST**: pornește jaful de la terminal.
10. **Meniul din stânga**: deschide Missions, Outfits și Settings. Schimbă câmpul vizual și vezi dacă îți place mișcarea mouse-ului.

Dacă vrei ziua, ieși din oraș și alege Day Shift: banca și curieratul merg doar atunci.

## Ce s-a schimbat

| Parte | Stare |
|---|---|
| Harta v37, interioare și case de jefuit | VERIFIED_IN_LOCAL_STUDIO cu doi jucători; import real neverificat |
| Obiecte, magazin, îmbunătățiri | VERIFIED_IN_LOCAL_STUDIO |
| Luat cu mâna, căutat, cărat, portbagaj | VERIFIED_IN_LOCAL_STUDIO |
| Teren, construcție, ferme, mașini de producție, numărat bani | VERIFIED_IN_LOCAL_STUDIO |
| Zi și noapte, alarme, primele trei morți protejate | VERIFIED_IN_LOCAL_STUDIO |
| Vândut, bancă, curierat | VERIFIED_IN_LOCAL_STUDIO |
| Celelalte cinci munci de zi | VERIFIED_OFFLINE |
| Rebirth | VERIFIED_IN_LOCAL_STUDIO, închis pe servere publice |
| Poliție, echipe, jaf de bancă | VERIFIED_IN_LOCAL_STUDIO cu doi jucători |
| Celelalte șase jafuri mari, lifturi | VERIFIED_IN_LOCAL_STUDIO, și pe harta v37 |
| Orașul v37 legat de joc | VERIFIED_IN_LOCAL_STUDIO în copie privată |
| Misiuni, realizări, colecție, setări, ținute, primii pași | VERIFIED_IN_LOCAL_STUDIO |
| Clanuri | VERIFIED_IN_LOCAL_STUDIO, închise pe servere publice, evidența doar în memorie |
| Sezon cu 50 de niveluri | VERIFIED_IN_LOCAL_STUDIO, partea plătită închisă |
| Jefuirea bazelor | doar regulile, VERIFIED_OFFLINE, oprită |
| Încuietori care consumă cheia și drill-ul | BLOCKED, așteaptă un da de la tine |
| Motelul, camera de meniu, drumul complet prin hub | WAITING_FOR_TEAMMATE_MAP |

## Neterminat

- **Arme:** doar AK-47 are model și trage. Celelalte 43 au reguli, dar nu se vând și nu apar în joc.
- **Animații:** nicio animație nouă încărcată. Pozele de mână, cărat, reanimare și arest sunt desenate din cod. Lipsesc cele pentru seif, drill, banc de lucru, mască, vestă, urcat peste obstacole și emoji.
- **Sunete:** lipsesc foșnet, sticlă, bani, sirenă, cătușe, drill.
- **Neîncepute:** telefon, minihartă, schimburi între jucători, recompense pe capul cuiva, munca de autobuz și tractare, clasamente de clan și poliție.
- **Patru munci noi:** taxi, mecanic, macaragiu și pescuit merg în joc, 50 din 50 de verificări. Taxiul a fost încercat cu un scaun mutat, nu condus de cineva.
- **Orașul:** în jocul comun nu e încă nimic din el. Când importăm harta v37, funcțiile se așază singure; restul e în [MAP-HANDOFF.md](MAP-HANDOFF.md).
- **Setări:** fără volum, fiindcă jocul nu are încă sunete, și fără schimbarea tastelor.
- **Primii pași:** lipsește casa deschisă cu Green Key, care așteaptă decizia despre încuietori.
- **Neverificat:** salvări întrerupte, călătorie între servere, viteza cu orașul întreg, telefon și controller, avatarul Street Kid adevărat (nu e în proiectul Rojo).

## Teste

| Test | Rezultat |
|---|---|
| Regulile jocului | 3157 din 3157 |
| Test complet în joc, un jucător | 503 din 504; ultima era o greșeală în test, iar partea ei, repetată, a trecut 100 din 100 |
| Test cu doi jucători reali | 72 din 72 |
| Orașul v37 în copie privată, inclusiv cele șapte jafuri | 258 din 258 |
| Jefuirea caselor pe harta v37, doi jucători | 89 din 89 |
| Verificarea proiectului și construirea fișierelor | în regulă |

Doi jucători au întins mâna de patru ori după aceeași sticlă și o dată după aceeași ladă. De fiecare dată a luat-o unul singur.

O singură verificare a picat la ultima rundă, cu doi jucători. Cauza era ordinea din test, am corectat-o și am rulat testul din nou.

Ce câștigă un jucător, simulat cu regulile reale: curier 48.000 pe oră; începător noaptea 62.000 pe oră, cât îl lasă numărătoarea de la motel; jucător echipat 208.000 pe oră.

## Greșeli găsite și reparate

- La prima intrare în joc personajul ajungea la punctul implicit Roblox, nu la locul lui. Un jucător cu teren nu apărea pe teren.
- Un jucător fără teren nu avea unde să-și numere banii murdari.
- Două plante de început pierdeau bani, iar bateriile valorau mai puțin după procesare.
- Fereastra de planuri rămânea deschisă peste modul de construcție.
- Lucrurile pe care le pui tu într-un sertar nu mai contează ca pradă când le iei înapoi.
- Texte românești rămase în joc au fost traduse.

## Ce trebuie să hotărăști

1. **Încuietorile caselor.** Scriptul pregătit face ca fiecare ușă să consume cheia și fiecare seif mare un drill. Verificarea automată de permisiuni l-a refuzat de două ori, așa că nu l-am rulat.
2. **Titlurile târzii sunt foarte lungi.** Zece Rebirth-uri cer cam 1.700 de ore; doar ultimul titlu cere 259. Aș scădea prețurile de la Citadel în sus.
3. **Pozele obiectelor.** Cele 11 planșe trebuie încărcate pe Roblox, din `tools/catalog/out/icons/atlas`. Numerele primite merg în `src/shared/Items/IconPages.luau`. Până atunci obiectele noi au un desen simplu.
4. **Mărimea hărții la import:** 1,3 (folosită la teste) sau 1,9.
5. **Când deschidem** Rebirth, clanurile și jefuirea bazelor pentru public.

## Presupuneri folosite

O unealtă sau o armă se vinde cu 10% din preț. Producția stă pe loc ziua și când ieși din joc. Biletele de recuperare nu cad la moarte și rămân după Rebirth. Nivelul de muncă și de poliție rămâne după Rebirth, la fel misiunile, colecția, ținutele și setările. Polițiștii nu au salariu și nu pierd lucruri personale. Arestul ia prada și banii murdari, nu armele și cheile. Toate numerele sunt în `src/shared/Rules.luau`.

## Dacă vrei înapoi

Folderul `ssr` nu a fost atins. Ca să renunți la tot, nu uni branch-ul. Ca să revii la un pas anume, fiecare pas are propriul commit. Nimic nu a fost trimis, publicat, încărcat sau cumpărat.

## Următorii trei pași, în ordine

1. **Cel mai important:** harta v37 într-o copie privată, cu marcajele din MAP-HANDOFF, și prima buclă jucată de la cap la coadă pe ea.
2. Motelul colegului, cu cele șase puncte ale lui, apoi review și unire în jocul comun.
3. Modele, poze de ținut și sunete pentru următoarele trei arme (pistol, SMG, shotgun).
