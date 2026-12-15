# AR · Përparësia në kryqëzim

Aplikacion AR për telefon që mëson rregullin e përparësisë në kryqëzim, pa marker: telefoni njeh sipërfaqen e tavolinës (WebXR hit-test).
Projekt semestral, lënda Virtual Reality and Augmented Reality, AAB. Autor: Enes Hoti.

## Si ta ekzekutosh
1. Vendos folderin në një hosting me **https** (Netlify Drop, GitHub Pages).
2. **Android (Chrome):** hape linkun dhe shtyp "Nis AR".
3. **iPhone:** Safari nuk ka WebXR. Hape linkun në Safari dhe shtyp "Hap AR në iPhone". Hapet Needle Go (App Clip me ARKit), që e ngarkon këtë faqe me njohje sipërfaqeje.
4. Drejtoje telefonin te tavolina, prek kur del rrethi i verdhë për ta vendosur kryqëzimin.
5. "Pamje 3D pa AR" punon kudo si rezervë (tërhiq për rrotullim, prek makinat).

## Struktura
- `index.html`: nisja e aplikacionit, skena 3D, ndërfaqja dhe rrjedha e përvojës AR.
- `js/scenarios.js`: të dhënat e 12 skenarëve të kryqëzimit.
- `js/traffic-rules.js`: logjika e pavarur për rendin e kalimit dhe validimin e varësive.
- `js/progress.js`: ruajtja lokale e yjeve të fituar në pajisje (`localStorage`).
- `tests/traffic-rules.test.js`: testet automatike të rregullave dhe skenarëve të trafikut.
- `lib/`: three.js r137, GLTFLoader, RGBELoader.
- `models/`: modelet 3D (automjete, ndërtesa dhe objekte nga Sketchfab, `sky.hdr` nga Poly Haven). Nëse nuk ngarkohen, aplikacioni përdor modele të thjeshta të krijuara me kod.
- `CREDITS.md`: burimet dhe licencat.

## Çfarë është krijuar nga unë dhe çfarë është marrë
- Marrë: three.js (MIT), Needle Go App Clip si urë WebXR për iOS (shërbim i palës së tretë).
- Krijuar: skenarët, logjika e përparësisë, modelet e thjeshta (kuti), ndërfaqja, rrjedha e lojës.

## Ndriçimi
Nëse faqja duket shumë e ndritshme ose e errët, shto `?exp=0.6` (më e errët) ose `?exp=1.0` (më e ndritshme) në fund të linkut.

## Testet automatike

Kërkohet Node.js 18 ose më i ri. Nga rrënja e projektit ekzekuto:

```bash
node --test tests/*.test.js
```

Testet kontrollojnë rendin e kalimit, automjetet bllokuese, varësitë rrethore, referencat që mungojnë dhe vlefshmërinë e tre skenarëve të projektit dhe normalizimin e progresit.
