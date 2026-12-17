# Skibidi Springs

**Începe din main și testează într-o copie locală.** Jocul complet se află în Roblox Studio. Fișierul vechi SkibidiSprings.rbxlx din repository este un prototip. Păstrează-l doar ca referință.

| Ce modifici | Unde lucrezi |
| --- | --- |
| Scripturi, UI și module | Git, în src |
| MotelBlender, PalmTree, Supercar | Git, în assets. Stabiliți cine editează fiecare model |
| Oraș, teren, lumini, Inputs și restul scenei | Roblox Studio, cu o copie înainte de schimbări mari |

## Prima configurare pe fiecare calculator

Instalează Git, Node.js 22 sau mai nou, [Rojo 7.8.0](https://github.com/rojo-rbx/rojo/releases/tag/v7.8.0) și pluginul Rojo pentru Studio. Deschide terminalul în clonă. Dacă ai deja un hook pre-push, integrează regulile lui înainte de a schimba directorul hooks.

~~~powershell
git status -sb
git fetch origin
git config --local core.hooksPath .githooks
git config --local pull.ff only
~~~

Dacă ai modificări locale, salvează-le întâi pe o ramură proprie. Pentru test, folosește File → Download a Copy în Team Create și deschide copia .rbxl prin Open from File. Păstrează originalul separat. Nu urca harta completă pe GitHub.

## Exemplu pentru o modificare

~~~powershell
git fetch origin
git switch --no-track -c feature/masina-frane origin/main
node tools/check.cjs
rojo serve default.project.json
~~~

Alege alt nume pentru fiecare modificare. În Studio conectează pluginul pe portul 34872 numai în copia locală (PlaceId 0). Verifică diferențele înainte de acceptare. Oprește Rojo cu Ctrl+C înainte de schimbarea ramurii. Pentru un test rapid, verifică G, tastele 1–5, V și Motel → Skibidi Springs → Solo. Fișierul local poate folosi date temporare. Testează persistența în Studio pe experiența cu API activ, folosind PlayerData_Studio_v1. Jocul public folosește PlayerData_v1.

~~~powershell
git status -sb
git add -p
git diff --cached
git commit -m "Reglez frânarea mașinii"
git fetch origin
git merge origin/main
node tools/check.cjs
git push -u origin HEAD
~~~

Adaugă separat fișierele noi cu git add urmat de calea exactă. În caz de conflict, comparați ambele modificări și retestați rezultatul. Deschide un [pull request](https://github.com/tcalindaniel4-web/skibidisprings/compare) spre main. Celălalt coleg verifică diferențele și aprobă după ce trece Rojo build. Acest test verifică structura și construirea proiectului. Gameplay-ul se verifică în Studio.

## Sincronizarea comună

Un singur integrator pe sesiune. După merge, anunțați-vă reciproc, faceți o copie a hărții și verificați că nimeni nu editează scripturile direct în Studio. Pe Windows, dintr-o clonă curată, folosiți PowerShell.

~~~powershell
git switch main
git pull --ff-only origin main
git log -1 --format=%H
~~~

Compară identificatorul cu cel aprobat pe GitHub. Folosește-l în comanda următoare.

~~~powershell
.\tools\team-sync.ps1 -ExpectedCommit <înlocuiește-cu-hash-ul-complet>
~~~

Conectează Rojo pe portul 34873 la experiența comună. Scriptul servește o copie fixă a surselor din main. Respinge modificările neașteptate, în special ștergerea obiectelor create în Studio. Deconectează pluginul, oprește serverul, testează și salvează cu o notă care include commitul. Publicarea este o decizie separată.

## Revenire

Pentru cod, creează o ramură de remediere și folosește git revert pe commitul problematic (pentru un merge verifică părintele principal). Trimite remedierea la review. Pentru hartă, deschide separat o copie sau versiunea potrivită din istoricul Roblox și recuperează doar obiectele afectate. Păstrează grupul ContururTest în ServerStorage. Copiile .rbxl nu includ înregistrările DataStore.

[Notele prototipului](docs/prototip-istoric.md) sunt arhivate și nu descriu fluxul actual.
