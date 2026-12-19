import Foundation
import RealityKit

/// The five interactive lessons. In every lesson the learner taps the vehicles (and pedestrians)
/// in the order in which they may pass through the intersection.
enum ARScenario: String, CaseIterable, Identifiable {
    case priority = "Përparësia"
    case leftTurn = "Kthimi majtas"
    case stop = "STOP"
    case pedestrians = "Këmbësorët"
    case trafficLights = "Semafori"

    var id: String { rawValue }

    /// One tappable thing. Lower `rank` passes first; equal ranks may pass in any order.
    struct Participant {
        let name: String
        let rank: Int
        /// Shown when the learner taps it too early.
        let reason: String
        /// Seconds until it has cleared the junction (the next rank may be tapped after that).
        let clearDelay: Double
    }

    private static let vehicleClear = 1.9
    private static let pedestrianClear = 4.4

    var participants: [Participant] {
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
        }
    }

    var subtitle: String {
        switch self {
        case .priority: return "Kryqëzim pa shenja: përparësia nga e djathta."
        case .leftTurn: return "Kthimi majtas: lëri përparësi automjeteve përballë."
        case .stop: return "STOP: ndal plotësisht dhe lëri përparësi rrugës kryesore."
        case .pedestrians: return "Vendkalimi: këmbësorët kalojnë i pari."
        case .trafficLights: return "Semafori: kuq ndalo, jeshil vazhdo."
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
        }
    }

    /// Seconds between the last accepted tap and the result card.
    var finishDelay: Double {
        switch self {
        case .pedestrians: return 5.6
        case .leftTurn: return 5.0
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

        for spec in IntersectionScene.vehicleSpecs {
            guard let vehicle = root.findRecursively(named: spec.name) else { continue }
            vehicle.stopAllAnimations()
            vehicle.position = spec.waitPosition
            vehicle.orientation = IntersectionScene.orientation(heading: spec.heading)
            vehicle.isEnabled = active.contains(spec.name)
            vehicle.findRecursively(named: "Badge")?.removeFromParent()
            vehicle.findRecursively(named: "TapRing")?.isEnabled = false
            vehicle.findRecursively(named: "Blinker")?.isEnabled = false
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

        root.allDescendants().filter { $0.name == "StopSign" }.forEach { $0.isEnabled = (self == .stop) }

        // Signals exist only in the traffic-light lesson: north/south green, east/west red.
        for id in ["N", "S", "W", "E"] {
            guard let signal = root.findRecursively(named: "TrafficSignal_\(id)") else { continue }
            signal.isEnabled = (self == .trafficLights)
            setLamp(on: signal, to: (id == "N" || id == "S") ? "SignalGreen" : "SignalRed")
        }
    }

    /// The entity whose turn-signal should blink in this lesson, if any.
    var blinkingVehicle: String? {
        self == .leftTurn ? "Vehicle_West" : nil
    }

    // MARK: - Animation

    /// Drives the named vehicle (or walks the named pedestrian) through the junction.
    @MainActor
    func depart(_ name: String, in root: Entity) async {
        if name.hasPrefix("Pedestrian_") {
            await walk(name, in: root)
            return
        }
        guard let spec = IntersectionScene.spec(named: name) else { return }
        if self == .leftTurn && name == "Vehicle_West" {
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
        for id in ["N", "S"] {
            if let signal = root.findRecursively(named: "TrafficSignal_\(id)") { setLamp(on: signal, to: "SignalAmber") }
        }
        guard await wait(1.0) else { return }
        for id in ["N", "S"] {
            if let signal = root.findRecursively(named: "TrafficSignal_\(id)") { setLamp(on: signal, to: "SignalRed") }
        }
        for id in ["W", "E"] {
            if let signal = root.findRecursively(named: "TrafficSignal_\(id)") { setLamp(on: signal, to: "SignalGreen") }
        }
    }

    @MainActor
    private func turnLeft(_ spec: VehicleSpec, in root: Entity) async {
        let y = IntersectionScene.groundY
        let lane = IntersectionScene.laneOffset
        let path: [(SIMD3<Float>, SIMD2<Float>, Double)] = [
            ([-0.07, y, lane], [1, 0], 1.3),
            ([0.03, y, 0.045], [1, -0.9], 0.8),
            ([lane, y, -0.045], [0.25, -1], 0.7),
            ([lane, y, -0.46], [0, -1], 1.8)
        ]
        for (point, heading, duration) in path {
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
        for (point, duration) in path {
            move(root, name, to: point, heading: heading, duration: duration, timing: .linear)
            guard await wait(duration) else { return }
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
