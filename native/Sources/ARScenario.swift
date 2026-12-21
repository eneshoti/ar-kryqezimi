// ======================================================================
// ARScenario.swift
// Të dhënat e 8 mësimeve (skenarëve).
// Për secilin: kush merr pjesë, RADHA e saktë (rank: 1 kalon i pari, i njëjti rank = kalojnë bashkë),
// arsyeja kur gabon, shpjegimi pozitiv, fraza "Mbaj mend" dhe pyetja e kujtesës.
// `variant` e rrotullon situatën me 90°, 180° ose 270°: rregulli mbetet i njëjtë, por makinat ndërrojnë vendet,
// që studenti të mos e mësojë përmendësh pozicionin.
// ======================================================================

import Foundation
import RealityKit
import UIKit

/// The five interactive lessons. In every lesson the learner taps the vehicles (and pedestrians)
/// in the order in which they may pass through the intersection.
enum ARScenario: String, CaseIterable, Identifiable {
    case priority = "Përparësia"
    case leftTurn = "Kthimi majtas"
    case stop = "STOP"
    case pedestrians = "Këmbësorët"
    case trafficLights = "Semafori"
    case overtaking = "Parakalimi"
    case giveWay = "Jep përparësi"
    case emergency = "Automjeti urgjent"

    var id: String { rawValue }

    /// One tappable thing. Lower `rank` passes first; equal ranks may pass in any order.
    struct Participant {
        let name: String
        let rank: Int
        /// Shown when the learner taps it too early.
        let reason: String
        /// Seconds until it has cleared the junction (the next rank may be tapped after that).
        let clearDelay: Double
        /// Why it goes at this moment (shown on the AR card when it is right and in the AR explanation).
        var why: String = ""
    }

    private static let vehicleClear = 1.9
    private static let pedestrianClear = 4.4

    // MARK: - Variants (the same rule, a different situation)

    /// The whole situation is rotated by `variant` × 90° around the junction, so each role is played by a
    /// different vehicle from a different side. Memorising "the truck goes first" no longer works.
    /// Set by LessonSession on every reset (0 for the overtaking lesson).
    // SHPJEGIM: 0, 1, 2 ose 3 → rrotullim 0°, 90°, 180°, 270°.
    static var variant = 0

    static var variantRotation: simd_quatf {
        simd_quatf(angle: Float(variant) * .pi / 2, axis: [0, 1, 0])
    }

    /// Physical vehicle that plays the role written as `name` in the base lesson.
    static func mapped(_ name: String) -> String {
        guard variant != 0, let spec = IntersectionScene.spec(named: name) else { return name }
        let h = variantRotation.act(SIMD3<Float>(spec.heading.x, 0, spec.heading.y))
        return IntersectionScene.vehicleSpecs.first {
            abs($0.heading.x - h.x) < 0.1 && abs($0.heading.y - h.z) < 0.1
        }?.name ?? name
    }

    private static let signalVehicles = ["N": "Vehicle_North", "S": "Vehicle_South", "W": "Vehicle_West", "E": "Vehicle_East"]

    /// Signal id (N, S, W, E) of the approach that plays the role of `id` in the base lesson.
    static func mappedSignal(_ id: String) -> String {
        guard let vehicle = signalVehicles[id] else { return id }
        let physical = mapped(vehicle)
        return signalVehicles.first { $0.value == physical }?.key ?? id
    }

    // SHPJEGIM: lista e pjesëmarrësve me rank (radha e kalimit) pas rrotullimit të variantit.
    var participants: [Participant] {
        let texts = whyTexts
        return baseParticipants.map {
            Participant(name: ARScenario.mapped($0.name), rank: $0.rank, reason: $0.reason, clearDelay: $0.clearDelay,
                        why: texts[$0.name] ?? "")
        }
    }

    /// Positive explanation per road user (base names; the words are relative, so they fit every variant).
    private var whyTexts: [String: String] {
        switch self {
        case .priority:
            return ["Vehicle_East": "Në të djathtë të tij nuk vjen askush, prandaj kalon i pari.",
                    "Vehicle_South": "Automjeti në të djathtën e tij kaloi. Tani rruga është e lirë.",
                    "Vehicle_West": "Priti automjetin nga e djathta. Kalon i fundit."]
        case .leftTurn:
            return ["Vehicle_East": "Shkon drejt. Automjeti përballë kthen majtas dhe duhet t'i lërë përparësi.",
                    "Vehicle_West": "Kthen majtas, prandaj priti automjetin që vinte përballë."]
        case .stop:
            return ["Vehicle_South": "Është në rrugën kryesore (shenja e verdhë). Kalon pa u ndalur.",
                    "Vehicle_North": "Është në rrugën kryesore (shenja e verdhë). Kalon pa u ndalur.",
                    "Vehicle_West": "Shenja STOP: ndaloi plotësisht dhe kalon kur rruga kryesore është e lirë."]
        case .pedestrians:
            return ["Pedestrian_A": "Këmbësori në vendkalim ka përparësi.",
                    "Pedestrian_B": "Këmbësori në vendkalim ka përparësi.",
                    "Vehicle_West": "Priti para vendkalimit derisa këmbësorët ta lirojnë.",
                    "Vehicle_East": "Priti para vendkalimit derisa këmbësorët ta lirojnë."]
        case .trafficLights:
            return ["Vehicle_North": "Ka dritë jeshile: kalon.",
                    "Vehicle_South": "Ka dritë jeshile: kalon.",
                    "Vehicle_West": "Priti në të kuqe. Tani ka jeshile dhe kalon.",
                    "Vehicle_East": "Priti në të kuqe. Tani ka jeshile dhe kalon."]
        case .overtaking:
            return ["Vehicle_Overtake": "Korsia përballë mbeti e lirë për gjithë manovrën."]
        case .giveWay:
            return ["Vehicle_South": "Është në rrugën kryesore (shenja e verdhë). Kalon i pari.",
                    "Vehicle_North": "Është në rrugën kryesore (shenja e verdhë). Kalon i pari.",
                    "Vehicle_West": "\"Jep përparësi\": nuk detyrohet të ndalet nëse rruga është e lirë, por pret automjetet e rrugës kryesore."]
        case .emergency:
            return ["Vehicle_West": "Ka sirenë dhe drita blu të ndezura: të gjithë i lënë rrugë, pavarësisht shenjave dhe të djathtës.",
                    "Vehicle_East": "Pas automjetit urgjent vlen rregulli i së djathtës: në të djathtë të tij nuk ka askënd.",
                    "Vehicle_South": "Priti automjetin urgjent dhe atë që vinte nga e djathta e tij."]
        }
    }

    private var baseParticipants: [Participant] {
        let car = ARScenario.vehicleClear
        let walk = ARScenario.pedestrianClear
        switch self {
        case .priority:
            // Right-hand rule chain: East has nobody on its right, South has East, West has South.
            return [
                Participant(name: "Vehicle_East", rank: 0, reason: "", clearDelay: car),
                Participant(name: "Vehicle_South", rank: 1,
                            reason: "Në të djathtë të tij vjen një automjet. Ai ka përparësi.", clearDelay: car),
                Participant(name: "Vehicle_West", rank: 2,
                            reason: "Në të djathtë të tij vjen një automjet. Ai kalon para teje.", clearDelay: car)
            ]
        case .leftTurn:
            return [
                Participant(name: "Vehicle_East", rank: 0, reason: "", clearDelay: car),
                Participant(name: "Vehicle_West", rank: 1,
                            reason: "Kthen majtas, prandaj i lë përparësi automjetit që vjen përballë.", clearDelay: car + 1.3)
            ]
        case .stop:
            return [
                Participant(name: "Vehicle_South", rank: 0, reason: "", clearDelay: car),
                Participant(name: "Vehicle_North", rank: 0, reason: "", clearDelay: car),
                Participant(name: "Vehicle_West", rank: 1,
                            reason: "Ka shenjën STOP. Ndalon dhe i lë të kalojnë automjetet në rrugën kryesore.", clearDelay: car)
            ]
        case .pedestrians:
            return [
                Participant(name: "Pedestrian_A", rank: 0, reason: "", clearDelay: walk),
                Participant(name: "Pedestrian_B", rank: 0, reason: "", clearDelay: walk),
                Participant(name: "Vehicle_West", rank: 1,
                            reason: "Këmbësorët në vendkalim kalojnë i pari. Ndalo para vijës.", clearDelay: car),
                Participant(name: "Vehicle_East", rank: 1,
                            reason: "Këmbësorët në vendkalim kalojnë i pari. Ndalo para vijës.", clearDelay: car)
            ]
        case .overtaking:
            return [
                Participant(name: "Vehicle_Overtake", rank: 0, reason: "", clearDelay: 2.0)
            ]
        case .giveWay:
            return [
                Participant(name: "Vehicle_South", rank: 0, reason: "", clearDelay: car),
                Participant(name: "Vehicle_North", rank: 0, reason: "", clearDelay: car),
                Participant(name: "Vehicle_West", rank: 1,
                            reason: "Ka shenjën \"Jep përparësi\". I lë të kalojnë automjetet në rrugën kryesore.", clearDelay: car)
            ]
        case .emergency:
            return [
                Participant(name: "Vehicle_West", rank: 0, reason: "", clearDelay: car + 0.4),
                Participant(name: "Vehicle_East", rank: 1,
                            reason: "Automjeti me sirenë dhe drita blu kalon i pari, edhe pse vjen nga e majta.", clearDelay: car),
                Participant(name: "Vehicle_South", rank: 2,
                            reason: "Kalon pasi të kalojë automjeti urgjent dhe ai që vjen nga e djathta jote.", clearDelay: car)
            ]
        case .trafficLights:
            return [
                Participant(name: "Vehicle_North", rank: 0, reason: "", clearDelay: car),
                Participant(name: "Vehicle_South", rank: 0, reason: "", clearDelay: car),
                Participant(name: "Vehicle_West", rank: 1,
                            reason: "Drita jote është e kuqe. Ndalo para vijës.", clearDelay: car),
                Participant(name: "Vehicle_East", rank: 1,
                            reason: "Drita jote është e kuqe. Ndalo para vijës.", clearDelay: car)
            ]
        }
    }

    var prompt: String {
        switch self {
        case .priority: return "Kush kalon i pari? Prek automjetet sipas radhës së kalimit."
        case .leftTurn: return "Automjeti me sinjal portokalli kthehet majtas. Prek automjetet sipas radhës së kalimit."
        case .stop: return "Njëri automjet ka shenjën STOP. Prek automjetet sipas radhës së kalimit."
        case .pedestrians: return "Prek këmbësorët dhe automjetet sipas radhës së kalimit."
        case .trafficLights: return "Shiko semaforët. Prek automjetet sipas radhës së kalimit."
        case .overtaking: return "Prek makinën tënde (me kornizë) në momentin kur parakalimi është i sigurt. Vlerëso vetë trafikun përballë."
        case .giveWay: return "Njëri automjet ka shenjën trekëndësh \"Jep përparësi\". Prek automjetet sipas radhës së kalimit."
        case .emergency: return "Një automjet ka sirenë dhe drita blu. Prek automjetet sipas radhës së kalimit."
        }
    }

    /// Short phrase that is easy to remember (shown in the lesson, on the result and on the home card).
    var memory: String {
        switch self {
        case .priority: return "Djathtas i lirë? Kalo. Ke dikë djathtas? Prit."
        case .leftTurn: return "Majtas = prit atë që vjen përballë."
        case .stop: return "STOP = rrotat ndalen plotësisht."
        case .pedestrians: return "Vija e bardhë = këmbësori i pari."
        case .trafficLights: return "Shiko dritën tënde: e kuqe ndal, jeshile ec."
        case .overtaking: return "Parakalo vetëm kur e sheh të lirë deri në fund."
        case .giveWay: return "Trekëndëshi poshtë = jep rrugë; ndal vetëm po duhet."
        case .emergency: return "Sirenë + blu = të gjithë i lënë rrugë."
        }
    }

    /// One retrieval question after the lesson (recalling a rule makes it stick much better than re-reading it).
    var recall: (question: String, options: [String], correct: Int) {
        switch self {
        case .priority:
            return ("Në kryqëzim pa shenja, kush kalon i pari?",
                    ["Ai që nuk ka askënd në të djathtë", "Automjeti më i madh", "Ai që arriti i pari"], 0)
        case .leftTurn:
            return ("Kthehesh majtas dhe përballë vjen një makinë drejt. Çfarë bën?",
                    ["Kaloj i pari se sinjalizova", "E lë të kalojë, pastaj kthehem", "Kalojmë njëkohësisht"], 1)
        case .stop:
            return ("Te shenja STOP rruga është plotësisht e lirë. A duhet të ndalesh?",
                    ["Jo, mjafton të ngadalësoj", "Po, ndalem plotësisht te vija", "Vetëm natën"], 1)
        case .pedestrians:
            return ("Një këmbësor ka hyrë në vendkalim. Çfarë bën?",
                    ["I bie borisë dhe kaloj", "Kaloj nëse ka hapësirë", "Ndalem para vendkalimit derisa të kalojë"], 2)
        case .trafficLights:
            return ("Drita jote është e kuqe, kryqëzimi duket bosh. Çfarë bën?",
                    ["Pres jeshilen", "Kaloj ngadalë", "Kaloj nëse nuk ka polici"], 0)
        case .overtaking:
            return ("Kur lejohet parakalimi?",
                    ["Kur makina para shkon ngadalë", "Kur korsia përballë mbetet e lirë për gjithë manovrën", "Kur i bie borisë"], 1)
        case .giveWay:
            return ("Cili është ndryshimi mes \"Jep përparësi\" dhe STOP?",
                    ["Asnjë ndryshim", "Te trekëndëshi nuk detyrohesh të ndalesh nëse rruga është e lirë", "Te trekëndëshi ke gjithmonë përparësi"], 1)
        case .emergency:
            return ("Vjen një ambulancë me sirenë dhe drita blu nga e majta jote. Kush kalon?",
                    ["Unë, se e kam nga e djathta", "Ambulanca, para të gjithëve", "Kush arrin i pari"], 1)
        }
    }

    /// One-line rule shown permanently in the lesson panel.
    var rule: String {
        switch self {
        case .priority: return "Rregulli: përparësi ka ai që vjen nga e djathta jote."
        case .leftTurn: return "Rregulli: kthimi majtas i lë përparësi atij që vjen përballë."
        case .stop: return "Rregulli: te STOP ndal plotësisht dhe lër rrugën kryesore."
        case .pedestrians: return "Rregulli: këmbësori në vendkalim kalon i pari."
        case .trafficLights: return "Rregulli: jeshile kalo, e kuqe ndalo para vijës."
        case .overtaking: return "Rregulli: parakalo vetëm kur korsia përballë mbetet e lirë për gjithë manovrën."
        case .giveWay: return "Rregulli: te trekëndëshi lëri përparësi rrugës kryesore; ndal vetëm nëse duhet."
        case .emergency: return "Rregulli: automjeti me sirenë dhe drita blu kalon i pari; pastaj vlejnë rregullat e zakonshme."
        }
    }

    var subtitle: String {
        switch self {
        case .priority: return "Kryqëzim pa shenja: përparësia nga e djathta."
        case .leftTurn: return "Kthimi majtas: lëri përparësi automjeteve përballë."
        case .stop: return "STOP: ndal plotësisht dhe lëri përparësi rrugës kryesore."
        case .pedestrians: return "Vendkalimi: këmbësorët kalojnë i pari."
        case .trafficLights: return "Semafori: kuq ndalo, jeshil vazhdo."
        case .overtaking: return "Rrugë me dy kahje: parakalo vetëm kur korsia përballë është e lirë."
        case .giveWay: return "Jep përparësi: lëri rrugë automjeteve në rrugën kryesore."
        case .emergency: return "Automjeti urgjent: sirena dhe drita blu kanë përparësi."
        }
    }

    var explanation: String {
        switch self {
        case .priority:
            return "Në kryqëzim pa shenja secili i lë përparësi automjetit që vjen nga e djathta e tij. Kalon i pari ai që nuk ka askënd në të djathtë, pastaj ai që e kishte atë në të djathtë, e kështu me radhë. Kontrollo gjithmonë shenjat dhe rregullat lokale."
        case .leftTurn:
            return "Kur kthehesh majtas, i lë përparësi automjetit që vjen përballë dhe vazhdon drejt. Hyr në kryqëzim vetëm kur është i lirë."
        case .stop:
            return "Te STOP ndal plotësisht te vija dhe i lë të kalojnë të gjitha automjetet në rrugën kryesore. Vetëm pastaj vazhdon."
        case .pedestrians:
            return "Këmbësorët që kalojnë në vendkalim kanë përparësi. Ndalo para vendkalimit dhe prit derisa të kalojnë plotësisht."
        case .trafficLights:
            return "Drita jeshile të lejon të kalosh, e kuqja të ndalon para vijës. Kur një drejtim ka jeshile, drejtimi tjetër ka të kuqe."
        case .giveWay:
            return "Shenja trekëndësh \"Jep përparësi\" të detyron t'u lësh rrugë automjeteve në rrugën kryesore. Ndryshe nga STOP, nuk detyrohesh të ndalesh plotësisht nëse shikimi është i lirë dhe nuk vjen askush."
        case .emergency:
            return "Automjetet e policisë, ambulancës dhe zjarrfikësve, me sirenë dhe drita blu të ndezura njëkohësisht, kanë përparësi para të gjithëve. Lëri rrugë, pastaj vazhdo sipas rregullave të zakonshme të kryqëzimit."
        case .overtaking:
            return "Parakalo vetëm kur shikimi përpara është i lirë dhe korsia përballë mbetet e lirë gjatë gjithë manovrës, përfshirë kthimin në korsinë tënde. Vija e ndërprerë e lejon parakalimin, por përgjegjësia është e jotja. Kontrollo gjithmonë shenjat dhe ligjin lokal."
        }
    }

    /// Seconds between the last accepted tap and the result card.
    var finishDelay: Double {
        switch self {
        case .pedestrians: return 5.6
        case .leftTurn: return 5.0
        case .overtaking: return 5.0
        case .emergency: return 4.2
        default: return 3.8
        }
    }

    // MARK: - Layout (no animation)

    private static let pedestrianStarts: [(name: String, position: SIMD3<Float>, heading: SIMD2<Float>)] = [
        ("Pedestrian_A", [-0.17, 0.014, -0.19], [0, 1]),
        ("Pedestrian_B", [-0.19, 0.014, 0.19], [0, -1])
    ]

    /// Puts every object back to its waiting position for this lesson.
    func apply(to root: Entity) {
        let active = Set(participants.map { $0.name })

        // The two-way road is a second scene inside the same root; only one is visible at a time.
        for child in root.children {
            child.isEnabled = (child.name == "RoadScene") ? (self == .overtaking) : (self != .overtaking)
        }
        if self == .overtaking {
            OvertakeScene.reset(in: root)
            root.findRecursively(named: "Vehicle_Overtake")?.findRecursively(named: "Blinker")?.isEnabled = false
            for name in ["Vehicle_Overtake", "Truck_Slow", "Oncoming_0", "Oncoming_1", "Oncoming_2"] {
                root.findRecursively(named: name)?.findRecursively(named: "BrakeLights")?.isEnabled = false
            }
        }

        for spec in IntersectionScene.vehicleSpecs {
            guard let vehicle = root.findRecursively(named: spec.name) else { continue }
            vehicle.stopAllAnimations()
            vehicle.position = spec.waitPosition
            vehicle.orientation = IntersectionScene.orientation(heading: spec.heading)
            vehicle.isEnabled = active.contains(spec.name)
            vehicle.findRecursively(named: "Badge")?.removeFromParent()
            vehicle.findRecursively(named: "TapRing")?.isEnabled = false
            vehicle.findRecursively(named: "Blinker")?.isEnabled = false
            vehicle.findRecursively(named: "BrakeLights")?.isEnabled = true
        }

        for start in ARScenario.pedestrianStarts {
            guard let person = root.findRecursively(named: start.name) else { continue }
            person.stopAllAnimations()
            person.position = start.position
            person.orientation = IntersectionScene.orientation(heading: start.heading)
            person.isEnabled = active.contains(start.name)
            person.findRecursively(named: "Badge")?.removeFromParent()
            person.findRecursively(named: "TapRing")?.isEnabled = false
        }

        // Signs and crossing pedestrians live under one pivot that turns with the variant.
        root.findRecursively(named: "LessonPivot")?.orientation = ARScenario.variantRotation

        root.allDescendants().filter { $0.name == "StopSign" }.forEach { $0.isEnabled = (self == .stop) }
        for marking in ["GiveWaySign", "GiveWayMarking", "StopMarking"] {
            root.findRecursively(named: marking)?.isEnabled = (self == .stop)
        }
        root.allDescendants().filter { $0.name == "PrioritySign" }.forEach { $0.isEnabled = (self == .stop || self == .giveWay) }
        for marking in ["GiveWaySignWest", "GiveWayMarkingWest"] {
            root.findRecursively(named: marking)?.isEnabled = (self == .giveWay)
        }
        for spec in IntersectionScene.vehicleSpecs {
            root.findRecursively(named: spec.name)?.findRecursively(named: "Siren")?.isEnabled =
                (self == .emergency && spec.name == ARScenario.mapped("Vehicle_West"))
        }

        // Signals exist only in the traffic-light lesson: north/south green, east/west red.
        for id in ["N", "S", "W", "E"] {
            guard let signal = root.findRecursively(named: "TrafficSignal_\(id)") else { continue }
            signal.isEnabled = (self == .trafficLights)
            let greens: Set<String> = [ARScenario.mappedSignal("N"), ARScenario.mappedSignal("S")]
            setLamp(on: signal, to: greens.contains(id) ? "SignalGreen" : "SignalRed")
        }

        root.findRecursively(named: "RouteArrows")?.removeFromParent()
        if self != .overtaking {
            root.addChild(makeRouteArrows())
        }
    }

    // MARK: - Route arrows (where each road user wants to go, like the pictures in the driving test)

    private static let arrowY: Float = 0.0079

    private func routePoints(for name: String) -> [SIMD3<Float>] {
        let y = ARScenario.arrowY
        if name.hasPrefix("Pedestrian_") {
            let base: [SIMD3<Float>] = name == "Pedestrian_A"
                ? [[-0.17, y, -0.15], [-0.17, y, 0.15]]
                : [[-0.19, y, 0.15], [-0.19, y, -0.15]]
            return base.map { ARScenario.variantRotation.act($0) }
        }
        guard let spec = IntersectionScene.spec(named: name) else { return [] }
        let forward = SIMD3<Float>(spec.heading.x, 0, spec.heading.y)
        var start = spec.waitPosition + forward * (spec.length / 2 + 0.012)
        start.y = y
        if self == .leftTurn && name == ARScenario.mapped("Vehicle_West") {
            return [start] + ARScenario.leftTurnPath().prefix(3).map { SIMD3<Float>($0.0.x, y, $0.0.z) }
                + [ARScenario.variantRotation.act(SIMD3<Float>(IntersectionScene.laneOffset, y, -0.30))]
        }
        return [start, start + forward * 0.34]
    }

    // SHPJEGIM: shigjetat në asfalt që tregojnë ku do të shkojë çdo makinë (si në figurat e testit zyrtar).
    func makeRouteArrows() -> Entity {
        let container = Entity()
        container.name = "RouteArrows"
        for participant in participants {
            let points = routePoints(for: participant.name)
            guard points.count >= 2 else { continue }
            let batch = MeshBatch()
            let width: Float = participant.name.hasPrefix("Pedestrian_") ? 0.008 : 0.011
            for index in 0..<(points.count - 1) {
                let a = points[index], b = points[index + 1]
                let delta = b - a
                let length = simd_length(SIMD2<Float>(delta.x, delta.z))
                guard length > 0.001 else { continue }
                let heading = SIMD2<Float>(delta.x, delta.z) / length
                var m = float4x4(IntersectionScene.orientation(heading: heading))
                let mid = (a + b) / 2
                m.columns.3 = SIMD4<Float>(mid.x, mid.y, mid.z, 1)
                batch.addBox(size: [width, 0.0012, length + width], transform: m)
            }
            // Arrow head: two short bars at ±35° behind the tip.
            let tip = points[points.count - 1], before = points[points.count - 2]
            let d = simd_normalize(SIMD2<Float>(tip.x - before.x, tip.z - before.z))
            for side: Float in [-1, 1] {
                let angle = side * 0.62
                let back = SIMD2<Float>(-d.x * cos(angle) + d.y * sin(angle), -d.y * cos(angle) - d.x * sin(angle))
                let length: Float = 0.034
                var m = float4x4(IntersectionScene.orientation(heading: back))
                let centre = SIMD3<Float>(tip.x + back.x * length / 2, tip.y, tip.z + back.y * length / 2)
                m.columns.3 = SIMD4<Float>(centre.x, centre.y, centre.z, 1)
                batch.addBox(size: [width, 0.0012, length], transform: m)
            }
            let color = participant.name.hasPrefix("Pedestrian_")
                ? UIColor(red: 0.45, green: 0.80, blue: 1.0, alpha: 1)
                : UIColor(red: 1.0, green: 0.84, blue: 0.25, alpha: 1)
            if let arrow = batch.makeEntity(material: UnlitMaterial(color: color)) {
                arrow.name = "Route_\(participant.name)"
                container.addChild(arrow)
            }
        }
        return container
    }

    /// The entity whose turn-signal should blink in this lesson, if any.
    var blinkingVehicle: String? {
        self == .leftTurn ? ARScenario.mapped("Vehicle_West") : nil
    }

    // MARK: - Animation

    /// Drives the named vehicle (or walks the named pedestrian) through the junction.
    @MainActor
    func depart(_ name: String, in root: Entity) async {
        if name.hasPrefix("Pedestrian_") {
            await walk(name, in: root)
            return
        }
        if self == .overtaking {
            return  // driven by OvertakeScene.overtake(in:tapTime:), which needs the cycle time
        }
        guard let spec = IntersectionScene.spec(named: name) else { return }
        root.findRecursively(named: name)?.findRecursively(named: "BrakeLights")?.isEnabled = false
        if self == .leftTurn && name == ARScenario.mapped("Vehicle_West") {
            await turnLeft(spec, in: root)
            return
        }
        move(root, name, to: spec.exitPosition, heading: spec.heading, duration: 3.0, timing: .easeIn)
    }

    /// Traffic-light lesson: north/south go amber then red, east/west turn green.
    @MainActor
    func changeSignals(in root: Entity) async {
        guard self == .trafficLights else { return }
        guard await wait(0.8) else { return }
        SoundManager.shared.play("signal_change")
        let mainRoad = ["N", "S"].map(ARScenario.mappedSignal)
        let sideRoad = ["W", "E"].map(ARScenario.mappedSignal)
        for id in mainRoad {
            if let signal = root.findRecursively(named: "TrafficSignal_\(id)") { setLamp(on: signal, to: "SignalAmber") }
        }
        guard await wait(1.0) else { return }
        SoundManager.shared.play("signal_change")
        for id in mainRoad {
            if let signal = root.findRecursively(named: "TrafficSignal_\(id)") { setLamp(on: signal, to: "SignalRed") }
        }
        for id in sideRoad {
            if let signal = root.findRecursively(named: "TrafficSignal_\(id)") { setLamp(on: signal, to: "SignalGreen") }
        }
    }

    /// Left turn of the base west vehicle, rotated into the current variant.
    static func leftTurnPath() -> [(SIMD3<Float>, SIMD2<Float>, Double)] {
        let y = IntersectionScene.groundY
        let lane = IntersectionScene.laneOffset
        let base: [(SIMD3<Float>, SIMD2<Float>, Double)] = [
            ([-0.07, y, lane], [1, 0], 1.3),
            ([0.03, y, 0.045], [1, -0.9], 0.8),
            ([lane, y, -0.045], [0.25, -1], 0.7),
            ([lane, y, -0.46], [0, -1], 1.8)
        ]
        let r = variantRotation
        return base.map { point, heading, duration in
            let h = r.act(SIMD3<Float>(heading.x, 0, heading.y))
            return (r.act(point), SIMD2<Float>(h.x, h.z), duration)
        }
    }

    /// Sets the lights instantly: before (main road green) or after the change (side road green).
    func setSignals(changed: Bool, in root: Entity) {
        guard self == .trafficLights else { return }
        let mainRoad = Set(["N", "S"].map(ARScenario.mappedSignal))
        for id in ["N", "S", "W", "E"] {
            guard let signal = root.findRecursively(named: "TrafficSignal_\(id)") else { continue }
            let green = mainRoad.contains(id) != changed
            setLamp(on: signal, to: green ? "SignalGreen" : "SignalRed")
        }
    }

    @MainActor
    private func turnLeft(_ spec: VehicleSpec, in root: Entity) async {
        for (point, heading, duration) in ARScenario.leftTurnPath() {
            move(root, spec.name, to: point, heading: heading, duration: duration, timing: .linear)
            guard await wait(duration) else { return }
        }
    }

    @MainActor
    private func walk(_ name: String, in root: Entity) async {
        guard let person = root.findRecursively(named: name) else { return }
        let x = person.position.x
        let direction: Float = (name == "Pedestrian_A") ? 1 : -1
        let road: Float = 0.0072
        let heading = SIMD2<Float>(0, direction)
        let path: [(SIMD3<Float>, Double)] = [
            ([x, road, direction * -0.135], 0.6),
            ([x, road, direction * 0.135], 2.6),
            ([x, 0.014, direction * 0.19], 0.6)
        ]
        let swing = Task { @MainActor in await ARScenario.swingLimbs(of: person, duration: 3.8) }
        defer { swing.cancel() }
        for (point, duration) in path {
            move(root, name, to: point, heading: heading, duration: duration, timing: .linear)
            guard await wait(duration) else { return }
        }
        swing.cancel()
        ARScenario.restLimbs(of: person)
    }

    /// Arms and legs swing in opposition while a person walks.
    @MainActor
    private static func swingLimbs(of person: Entity, duration: Double) async {
        var phase: Float = 1
        var elapsed = 0.0
        let step = 0.32
        while elapsed < duration && !Task.isCancelled {
            for label in ["LegL", "LegR", "ArmL", "ArmR"] {
                guard let limb = person.findRecursively(named: label) else { continue }
                let side: Float = label.hasSuffix("L") ? 1 : -1
                let kind: Float = label.hasPrefix("Leg") ? 1 : -1
                var target = limb.transform
                target.rotation = simd_quatf(angle: side * kind * phase * 0.6, axis: [1, 0, 0])
                limb.move(to: target, relativeTo: limb.parent, duration: step, timingFunction: .easeInOut)
            }
            phase = -phase
            try? await Task.sleep(nanoseconds: UInt64(step * 1_000_000_000))
            elapsed += step
        }
    }

    @MainActor
    private static func restLimbs(of person: Entity) {
        for label in ["LegL", "LegR", "ArmL", "ArmR"] {
            guard let limb = person.findRecursively(named: label) else { continue }
            limb.stopAllAnimations()
            limb.orientation = simd_quatf(angle: 0, axis: [1, 0, 0])
        }
    }

    /// Starts a smooth move of the named entity (does not wait for it to finish).
    @MainActor
    private func move(_ root: Entity, _ name: String, to point: SIMD3<Float>, heading: SIMD2<Float>,
                      duration: Double, timing: AnimationTimingFunction) {
        guard let entity = root.findRecursively(named: name), let parent = entity.parent else { return }
        var target = entity.transform
        target.translation = point
        target.rotation = IntersectionScene.orientation(heading: heading)
        entity.move(to: target, relativeTo: parent, duration: duration, timingFunction: timing)
    }

    private func wait(_ seconds: Double) async -> Bool {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
        return !Task.isCancelled
    }

    private func setLamp(on signal: Entity, to lamp: String) {
        let lamps: Set<String> = ["SignalRed", "SignalAmber", "SignalGreen"]
        for child in signal.children where lamps.contains(child.name) {
            child.isEnabled = (child.name == lamp)
        }
    }
}
