# AR Kryqëzimi

**Aplikacion iOS në Realitet të Shtuar që i mëson kandidatët për patentë se kush kalon i pari në kryqëzim, duke e vendosur kryqëzimin 3D mbi tavolinë.**

Projekt semestral individual, lënda *Virtual Reality and Augmented Reality*, Universiteti AAB.
Autor: Enes Hoti · Platforma: iPhone (ARKit / RealityKit) · Lloji XR: AR pa marker

Ky README është edhe raporti i projektit. Seksionet ndjekin kërkesat e lëndës: qëllimi dhe përdoruesit, dizajni dhe XR, implementimi, kufizimet dhe reflektimi. Referencat janë më vete, në fund.

---

## 1. Qëllimi dhe përdoruesit

**Qëllimi në një fjali:** kandidati për patentë ta shohë një kryqëzim të vërtetë në 3D para vetes, të vendosë vetë radhën e kalimit dhe ta kuptojë pse rregulli është ashtu, jo vetëm ta mësojë përmendësh.

**Përdoruesi:** kandidat 18–25 vjeç në një autoshkollë në Ulqin (Mal i Zi) ose Kosovë, që përgatitet për provimin teorik. E ka telefonin gjithmonë me vete, por rregullat e përparësisë i ka parë vetëm si figura statike 2D në libër dhe në testet online. Gabimi i tij tipik: e mëson përgjigjen e një figure dhe ngec kur e njëjta situatë shfaqet e rrotulluar ose nga një kënd tjetër.

**Nevoja:** të praktikojë *vendimin*, kush kalon i pari, në një situatë hapësinore, dhe ta shohë menjëherë pasojën kur gabon.

**Rezultati:** pas një seance, përdoruesi:
- e zgjidh radhën e kalimit në 8 lloje situatash: përparësia nga e djathta, kthimi majtas, STOP, këmbësorët, semafori, parakalimi, jep përparësi dhe automjeti urgjent;
- e njeh të njëjtin rregull edhe kur situata rrotullohet;
- di ta shpjegojë rregullin me një frazë të shkurtër (*"Djathtas i lirë? Kalo."*).

**Konteksti i lëndës:** *Education & training*, pra ndihmë për të mësuar dhe praktikuar një proces.

---

## 2. Rrjedha e përvojës

| Hapi | Çfarë ndodh |
|---|---|
| **Hyrja** | Hapet aplikacioni → "Hap laboratorin AR". Telefoni skanon tavolinën (ARKit plane detection, LiDAR kur ka). Me një prekje vendoset kryqëzimi 3D, rreth 60 cm i gjerë. |
| **Ndërveprimi** | Pyetja: *"Kush kalon i pari? Prek automjetet sipas radhës."* Studenti prek makinat ose këmbësorët drejtpërdrejt në AR. Prekja e saktë e çon automjetin përmes kryqëzimit me numër rendor. Prekja e gabuar shfaq kartë 3D "Jo ende" me rregullin dhe një "pothuajse përplasje": makinat hyjnë, frenojnë fort, me bori dhe dridhje. |
| **Fundi** | Paneli i rezultatit: yjet, fraza "Mbaj mend", një pyetje kujtese para shpjegimit dhe "Shpjegimi në AR" hap pas hapi (Para / Mbrapa). Pastaj mësimi tjetër ose provimi. |

Rruga kryesore (*Enter → Interact → Complete*) zgjat rreth 1–2 minuta për mësim. Gjithçka tjetër është shtojcë rreth saj:

- **Shiko si:** shembull i zgjidhur para se të provosh vetë.
- **Mëso sot:** përsëritje me intervale të mësimeve ku ke gabuar.
- **Provim:** 5 situata të rastësishme pa ndihmë. Kalohet me 80%.
- **Pamja e shoferit:** dritare e vogël mbi skenë, nga xhami i makinës së zgjedhur.
- **Hyr në kryqëzim:** skena zmadhohet 6 herë dhe përdoruesi qëndron "në trotuar".
- **Simulatori i ngasjes:** dritare AR rreth 1 m para përdoruesit, pas së cilës shihet një qytet bregdetar. Ka 4 detyra të udhëhequra (nisja, zona e shkollës, rrethrrotullimi, semafori dhe STOP) dhe ngasje të lirë me pikë si në provimin praktik.

---

## 3. Dizajni XR dhe konceptet e lëndës

**Pse AR dhe jo VR.** Kandidati mëson në shtëpi ose në klasë, me telefonin që ka tashmë. Me kufje VR do të ishte vetëm, pa instruktorin pranë dhe pa material shtesë. AR-i e lë në dhomën e tij dhe i jep situatës një vend fizik: mund të ecë rreth tavolinës dhe ta shohë kryqëzimin nga ana e secilit shofer.

**Hapësira dhe shkalla**
- Kryqëzimi vendoset mbi sipërfaqe horizontale të njohur nga ARKit, pa marker, dhe mbetet i fiksuar në botë ndërsa përdoruesi lëviz.
- Përmasat janë proporcionale: ndërtesat kanë dyer sa një njeri, korsitë sa makinat. Kjo u ndreq pasi në versionin e parë ndërtesat dukeshin si lodra pranë makinave.
- Butonat "Rregullo" lëvizin, rrotullojnë dhe zmadhojnë skenën me hapa të saktë. Gjestet me gishta u hoqën, sepse e lëviznin skenën pa dashje.
- "Hyr në kryqëzim" e ndryshon shkallën nga tavolinë në nivel rruge.

**Hyrja dhe gjurmimi (Input & tracking)**
- Prekja (raycast) mbi entitetet 3D është ndërveprimi kryesor.
- Gjurmimi i telefonit (6DoF) jep pamjen. Kamera virtuale nuk lëviz kurrë veçmas.
- *Opsionale:* pozicioni i dorës me Apple Vision (`VNDetectHumanHandPoseRequest`): pëllëmba e hapur = situata tjetër, gishti = zgjidh.
- Në simulator, telefoni mund të përdoret si timon me CoreMotion.

**Perceptimi**
- **Occlusion me LiDAR:** muret dhe dora e përdoruesit fshehin skenën virtuale kur janë para saj. Mesh-i i dyshemesë dhe i tavolinës filtrohet, që skena të mos "pritet" nga vetë tavolina.
- Hije kontakti nën automjete, drita frenimi dhe dritë drejtimi (diell) me hije: objektet duken të vendosura, jo pezull.
- Zë 3D (spatial audio): motori, bori dhe sirena vijnë nga automjeti përkatës.
- Coaching overlay i Apple-it e udhëzon përdoruesin derisa të gjendet sipërfaqja.

**Ndërveprimi dhe UX**
- Reagim në 3 nivele për çdo prekje: animacion, kartë teksti në AR që kthehet gjithmonë nga përdoruesi (billboard), dhe tingull me dridhje.
- Shigjeta rrugëtimi në asfalt tregojnë ku do të shkojë secili automjet, si në figurat e testit zyrtar.
- Asnjë tekst nuk e jep përgjigjen para kohe. Shenja "KALO / PRIT" u hoq qëllimisht, që studenti të vendosë vetë.
- Mësimi i bazuar në kujtesë: shembull i zgjidhur → provë → pyetje kujtese → shpjegim. Situatat rrotullohen (0°, 90°, 180°, 270°) që studenti të mos mësojë përmendësh pozicionin.
- Ndërfaqja: një shirit i vetëm sipër dhe një panel poshtë. Kontrollet e rralla janë te menyja "⋯".

**Asetet dhe performanca**
- 16 modele USDZ (automjete, ndërtesa, shenja), të normalizuara me skript Python: Y lart, metra, përpara në −Z, mbi tokë.
- Ndërtesat e qytetit krijohen me kod dhe **bashkohen në një mesh për çdo material** (`MeshBatch`). Versioni i parë kishte rreth 900 entitete të veçanta dhe rrëzohej pas kornizës së parë për mungesë memorieje. Pas bashkimit, skena hapet pa probleme.
- Simulatori: rrugët, vijat, ndërtesat (poligone të trianguluara me ear-clipping), deti dhe pemët janë gjithashtu mesh-e të bashkuara.
- Animacionet e automjeteve llogariten në çdo kornizë (`SceneEvents.Update`), pa timer-a, që të mos ketë kërcime.

**Etika dhe konteksti**
- Kamera përdoret vetëm lokalisht për AR. Nuk ruhet dhe nuk dërgohet asnjë imazh. Progresi ruhet vetëm në pajisje (`AppStorage`).
- Rregullat bazohen në ligjin e trafikut të Malit të Zi (trafik në të djathtë). Ato janë **material mësimor, jo pyetje zyrtare provimi**, deri sa t'i kontrollojë një instruktor i licencuar.
- Simulatori nuk zëvendëson orët praktike. Në të përdoret vetëm ndenjur, sepse dritarja AR e mbulon pjesën qendrore të pamjes.

---

## 4. Implementimi

### Platforma dhe mjetet

| Zgjedhja | Pse |
|---|---|
| **iOS native: Swift, SwiftUI, ARKit, RealityKit** | Versioni i parë ishte web (three.js + WebXR). Safari në iPhone nuk e mbështet WebXR, ndaj duhej Needle Go si urë, me ngarkim të ngadaltë dhe pa LiDAR. Native jep plane detection të qëndrueshëm, occlusion me LiDAR, zë 3D dhe performancë. |
| **iPhone 17 Pro Max (LiDAR)** | Pajisja e demos. Aplikacioni punon edhe pa LiDAR, por pa occlusion. |
| **XcodeGen** (`native/project.yml`) | Projekti Xcode krijohet nga një skedar teksti. Kështu nuk ka konflikte në `.xcodeproj` dhe mund të ndërtohet në cloud. |
| **Codemagic** (`codemagic.yaml`) | Zhvillimi u bë në Windows, pa Mac. Codemagic ndërton IPA-n e panënshkruar në Mac mini M2. |
| **Sideloadly** | Instalon IPA-n në iPhone me Apple ID personale. |
| **Python** (`native/tools/`) | Normalizimi i modeleve, gjenerimi i tingujve dhe gjenerimi i hartës së simulatorit. |

### Arkitektura (`native/Sources/`, rreth 8 100 rreshta Swift)

| Skedari | Roli |
|---|---|
| `ARKryqezimiNativeApp.swift`, `ContentView.swift` | Nisja, ekrani kryesor ("Mëso sot", Simulatori, laboratori AR), panelet e mësimit dhe rezultatit, kyçja e orientimit. |
| `ARExperienceView.swift` | ARView, vendosja në tavolinë, prekjet, kartat 3D, pothuajse-përplasja, pamja e shoferit, niveli i rrugës, gjestet. |
| `ARScenario.swift` | Të dhënat e 8 mësimeve: pjesëmarrësit, radha e saktë, arsyet, rrotullimi i variantit, frazat "Mbaj mend", pyetjet e kujtesës. |
| `LessonSession.swift` | Gjendja e mësimit dhe e provimit: fazat, pikët, kalimi në 80%, hapat e shpjegimit. |
| `IntersectionScene.swift`, `BuildingFactory.swift`, `RoadSigns.swift` | Ndërtimi i kryqëzimit 3D: rrugë, shenja, këmbësorë, automjete, drita, ndërtesa të bashkuara në mesh. |
| `OvertakeScene.swift` | Mësimi i parakalimit (rrugë me dy kahje, sinjalet). |
| `DriverView.swift` | Kamera e dytë për pamjen nga shoferi. |
| `OcclusionManager.swift` | Filtrimi i mesh-it LiDAR për occlusion. |
| `SpatialSound.swift`, `SoundManager.swift` | Zëri 3D dhe tingujt e ndërfaqes. |
| `HandGestureTracker.swift` | Gjestet me dorë (Vision). |
| `Sim*.swift`, `DrivingSimulatorView.swift` | Simulatori: harta, fizika e makinës (automatik, manual i lehtë, manual real), bota 3D, detyrat, rregullat, trafiku, dritarja AR, kabina. |

### Çfarë është punë e imja dhe çfarë është marrë

**E krijuar për këtë projekt:**
- dizajni i përvojës dhe skenarët;
- logjika e përparësisë dhe e provimit;
- e gjithë ndërfaqja SwiftUI dhe skena 3D e kryqëzimit: rrugët, shenjat, ndërtesat procedurale, këmbësorët;
- simulatori (fizika, rregullat, detyrat, harta e qytetit të projektuar);
- skriptet Python dhe tingujt e gjeneruar me kod.

**E marrë nga jashtë:**
- 16 modele 3D nga Sketchfab, të konvertuara në USDZ dhe të normalizuara (lista: `CREDITS.md`);
- framework-et e Apple-it (ARKit, RealityKit, SwiftUI, Vision, CoreMotion);
- XcodeGen, Codemagic, Sideloadly;
- prototipi i parë web përdorte three.js r137, GLTFLoader, RGBELoader, Needle Go dhe një HDRI nga Poly Haven.

**Asistencë AI:** gjatë zhvillimit u përdor Claude (Anthropic) si asistent programimi për pjesë të kodit Swift, auditimin dhe gjetjen e gabimeve. Kërkesat, dizajni, vendimet, testimi në pajisje dhe kontrolli i rregullave janë të miat.

### Si ta ndërtosh dhe ta instalosh

**Kërkesat:** iPhone me iOS 17+ dhe ARKit (për occlusion duhet LiDAR, p.sh. iPhone 12 Pro ose më i ri Pro).

**A. Pa Mac (mënyra e përdorur në projekt)**
1. Lidh repository-n me [Codemagic](https://codemagic.io) dhe nis workflow-n `ios-native-ipa` në branch-in `feature/ar-city-intersection`.
2. Workflow-i instalon XcodeGen, gjeneron projektin dhe ndërton IPA-n e panënshkruar. Kontrollon gjithashtu që të 16 modelet dhe të 10 tingujt janë brenda.
3. Shkarko `ARKryqezimiNative.ipa` nga artifacts.
4. Në kompjuter, hap [Sideloadly](https://sideloadly.io), lidh iPhone-in me kabllo, zgjidh IPA-n dhe hyr me Apple ID.
5. Në iPhone: *Settings → General → VPN & Device Management* → beso profilin. Nga iOS 16 e tutje aktivizo edhe *Developer Mode*.

**B. Me Mac dhe Xcode**
```bash
brew install xcodegen
cd native
xcodegen generate --spec project.yml
open ARKryqezimiNative.xcodeproj   # zgjidh ekipin tënd te Signing dhe ekzekuto në iPhone
```

**Përdorimi:** "Hap laboratorin AR" → drejtoje telefonin te tavolina me dritë të mirë → prek kur shfaqet sipërfaqja → zgjidh mësimin nga shiriti sipër.

### Struktura e repository-t

- `native/`: aplikacioni iOS (**dorëzimi kryesor**). Burimet, modelet USDZ, tingujt, harta dhe skriptet.
- `index.html`, `js/`, `lib/`, `models/`, `tests/`: prototipi i parë web (three.js + WebXR), i ruajtur si histori e projektit. Testet e logjikës: `node --test tests/*.test.js`.
- `codemagic.yaml`: build-i në cloud.
- `CREDITS.md`: lista e modeleve të jashtme.

---

## 5. Kufizimet dhe kompromiset

- **Pajisja:** vetëm iPhone. Occlusion-i kërkon LiDAR. Në dritë të dobët ose mbi tavolinë pa tekstura (xham, e bardhë e plotë), ARKit e gjen sipërfaqen me vonesë.
- **Instalimi:** pa llogari developer me pagesë, aplikacioni i instaluar me Sideloadly skadon pas 7 ditësh dhe duhet instaluar përsëri.
- **Hapësira:** "Hyr në kryqëzim" dhe simulatori kërkojnë hapësirë rreth përdoruesit. Gjestet me dorë varen nga drita dhe janë më pak të besueshme se prekja, prandaj janë opsionale.
- **Rregullat:** janë shkruar sipas ligjit të Malit të Zi, por nuk janë krahasuar ende pyetje për pyetje me katalogun zyrtar të provimit.
- **Simulatori:** automjetet e tjera lëvizin para-mbrapa në një rrugë dhe nuk respektojnë semaforët. Harta është qytet bregdetar i projektuar sipas Ulqinit, jo harta e saktë e qytetit.
- **Kompromisi kryesor:** zgjodha prekjen si ndërveprim kryesor, jo gjestet, sepse funksionon për çdo përdorues dhe në çdo dritë. Zgjodha gjithashtu forma procedurale për ndërtesat e qytetit në vend të modeleve të shumta, që skena të mos rrëzohet.

---

## 6. Reflektimi

**Çfarë nuk funksionoi**
- Versioni web me WebXR: në iPhone kërkonte aplikacion të jashtëm dhe nuk kishte LiDAR. Kalimi në native më kushtoi kohë, por ishte vendimi i duhur.
- Occlusion-i i parë i priste makinat sepse vetë tavolina fshihte skenën. U zgjidh me filtrimin e mesh-it.
- Qyteti me qindra ndërtesa të veçanta rrëzonte aplikacionin. Mësimi: në AR mobile numri i entiteteve ka më shumë rëndësi se numri i trekëndëshave.
- Shenja "KALO / PRIT" ndihmonte shumë dhe e linte studentin pa menduar. U hoq.
- Harta reale nga OpenStreetMap ishte e rëndë dhe e vështirë për t'u lexuar në dritaren e simulatorit. U zëvendësua me një qytet të projektuar me rrethrrotullim, semaforë dhe zonë shkolle.

**Çfarë mësova**
- Shkalla dhe proporcionet në AR vendosin besueshmërinë më shumë se cilësia e modeleve.
- Reagimi menjëhershëm në hapësirë (karta te automjeti, pasoja e gabimit) mëson më shumë se teksti në ekran.
- Scope-i: shumë veçori shtesë e bëjnë më të vështirë një demo të qëndrueshme. Rruga kryesore duhet të jetë e qëndrueshme para çdo shtese.
- Zhvillimi pa Mac është i mundur (XcodeGen + Codemagic + Sideloadly), por çdo gabim kompilimi kushton një cikël të plotë build-i.

**Çfarë do të përmirësoja**
1. Krahasimin e çdo skenari me katalogun zyrtar të provimit të Malit të Zi dhe kontrollin nga një instruktor.
2. Testimin me 5–10 kandidatë realë (test para dhe pas) për të matur nëse mësojnë më shpejt.
3. Trafik më të zgjuar në simulator (ndalim te semafori, hyrje në rrethrrotullim).
4. Përkthimin në malazezisht dhe anglisht, dhe versionin për Android (ARCore).

---

## Referencat

1. Apple Developer Documentation: ARKit. https://developer.apple.com/documentation/arkit
2. Apple Developer Documentation: RealityKit. https://developer.apple.com/documentation/realitykit
3. Apple Developer Documentation: Vision, *Detecting Hand Poses with Vision*. https://developer.apple.com/documentation/vision
4. Apple Developer Documentation: SwiftUI, CoreMotion. https://developer.apple.com/documentation
5. XcodeGen. https://github.com/yonaskolb/XcodeGen
6. Codemagic CI/CD. https://codemagic.io
7. Sideloadly. https://sideloadly.io
8. Sketchfab: modelet 3D të listuara në `CREDITS.md`. https://sketchfab.com
9. three.js r137 dhe Needle Go (vetëm prototipi web). https://threejs.org · https://needle.tools
10. Poly Haven: HDRI (vetëm prototipi web). https://polyhaven.com
11. OpenStreetMap: të dhënat e Ulqinit për konvertuesin `native/tools/osm_to_sim.py`. © OpenStreetMap contributors, ODbL. https://www.openstreetmap.org
12. *Zakon o bezbjednosti saobraćaja na putevima* (Ligji për sigurinë e trafikut rrugor), Mali i Zi.
13. Autoškola Online Crna Gora: teste praktike. https://www.autoskolaonline.me/cnr/
