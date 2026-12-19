import Foundation
import RealityKit

enum ARScenario: String, CaseIterable, Identifiable {
    case priority = "Përparësia"
    case leftTurn = "Kthimi majtas"
    case stop = "STOP"
    case pedestrians = "Këmbësorët"
    case trafficLights = "Semafori"

    var id: String { rawValue }

    var question: String {
        switch self {
        case .priority: return "Në këtë situatë pa shenja, cili automjet ka përparësi?"
        case .leftTurn: return "Kur mund të përfundosh kthimin majtas?"
        case .stop: return "Çfarë duhet të bësh te shenja STOP?"
        case .pedestrians: return "Kë duhet të lejosh të kalojë i pari?"
        case .trafficLights: return "Çfarë do të thotë drita e kuqe?"
        }
    }

    var answers: [String] {
        switch self {
        case .priority: return ["Automjeti që vjen nga e djathta", "Automjeti më i madh", "Automjeti që ecën më shpejt"]
        case .leftTurn: return ["Menjëherë, pa kontrolluar", "Pasi të sigurohem se trafiku përballë nuk pengohet", "Vetëm duke i rënë borisë"]
        case .stop: return ["Ngadalësoj dhe vazhdoj", "Ndal plotësisht dhe kontrolloj", "Vazhdoj nëse nuk shoh polici"]
        case .pedestrians: return ["Automjetet", "Këmbësorët në vendkalim", "Automjeti që është më afër"]
        case .trafficLights: return ["Vazhdo me kujdes", "Përgatitu të përshpejtosh", "Ndalo para vijës së ndalimit"]
        }
    }

    var correctIndex: Int {
        switch self {
        case .priority: return 0
        case .leftTurn, .stop, .pedestrians: return 1
        case .trafficLights: return 2
        }
    }

    var explanation: String {
        switch self {
        case .priority: return "Në kryqëzim të barabartë zbatohet përparësia nga e djathta. Kontrollo gjithmonë shenjat dhe rregullat lokale."
        case .leftTurn: return "Kthimi majtas lejohet vetëm kur mund të kryhet pa rrezikuar ose penguar trafikun përballë."
        case .stop: return "Te STOP duhet ndalim i plotë në vijën e ndalimit ose para kryqëzimit, pastaj kontrollo të gjitha drejtimet."
        case .pedestrians: return "Këmbësorëve që kalojnë në vendkalim duhet t'u jepet përparësi sipas rregullave të zbatueshme."
        case .trafficLights: return "Drita e kuqe ndalon kalimin. Ndal para vijës së ndalimit."
        }
    }

    var subtitle: String {
        switch self {
        case .priority: return "Ti je automjeti me shënuesin gjelbër. Kush vjen nga e djathta jote ka përparësi."
        case .leftTurn: return "Ti kthehesh majtas. Lëri përparësi automjeteve që vijnë përballë."
        case .stop: return "Ndal plotësisht te vija STOP, kontrollo rrugën, pastaj vazhdo."
        case .pedestrians: return "Ndalo para vendkalimit dhe lër këmbësorët të kalojnë."
        case .trafficLights: return "Respekto sinjalin: kuq ndalo, verdhë përgatitu, gjelbër vazhdo."
        }
    }

    // MARK: - Lesson layout

    /// Vehicles that take part in this lesson.
    private var activeVehicles: Set<String> {
        switch self {
        case .priority: return ["Vehicle_East", "Vehicle_South"]
        case .leftTurn: return ["Vehicle_West", "Vehicle_East"]
        case .stop: return ["Vehicle_West", "Vehicle_South"]
        case .pedestrians: return ["Vehicle_West"]
        case .trafficLights: return ["Vehicle_West", "Vehicle_East", "Vehicle_North", "Vehicle_South"]
        }
    }

    /// The learner's own vehicle (gets the mint marker), if the lesson has one.
    private var heroVehicle: String? {
        switch self {
        case .priority: return "Vehicle_South"
        case .leftTurn, .stop, .pedestrians: return "Vehicle_West"
        case .trafficLights: return nil
        }
    }

    private static let pedestrianStarts: [(name: String, position: SIMD3<Float>, heading: SIMD2<Float>)] = [
        ("Pedestrian_A", [-0.17, 0.012, -0.19], [0, 1]),
        ("Pedestrian_B", [-0.19, 0.012, 0.19], [0, -1])
    ]

    /// Puts every object back in its starting state for this lesson (no animation).
    func apply(to root: Entity) {
        for spec in IntersectionScene.vehicleSpecs {
            guard let vehicle = root.findRecursively(named: spec.name) else { continue }
            vehicle.stopAllAnimations()
            vehicle.position = spec.start
            vehicle.orientation = IntersectionScene.orientation(heading: spec.heading)
            vehicle.isEnabled = activeVehicles.contains(spec.name)
            vehicle.findRecursively(named: "YouMarker")?.isEnabled = (spec.name == heroVehicle)
        }

        for start in ARScenario.pedestrianStarts {
            guard let person = root.findRecursively(named: start.name) else { continue }
            person.stopAllAnimations()
            person.position = start.position
            person.orientation = IntersectionScene.orientation(heading: start.heading)
            person.isEnabled = (self == .pedestrians)
        }

        root.allDescendants().filter { $0.name == "StopSign" }.forEach { $0.isEnabled = (self == .stop) }

        // Signals are shown only in the traffic-light lesson (N/S green, E/W red at the start).
        for id in ["N", "S", "W", "E"] {
            guard let signal = root.findRecursively(named: "TrafficSignal_\(id)") else { continue }
            signal.isEnabled = (self == .trafficLights)
            let isGreen = (id == "N" || id == "S")
            setLamp(on: signal, to: isGreen ? "SignalGreen" : "SignalRed")
        }
    }

    // MARK: - Animation

    /// Plays this lesson's traffic situation in a loop until the surrounding task is cancelled.
    @MainActor
    func play(on root: Entity) async {
        while !Task.isCancelled {
            apply(to: root)
            guard await wait(0.8) else { return }
            guard await runSequence(on: root) else { return }
            guard await wait(1.8) else { return }
        }
    }

    @MainActor
    private func runSequence(on root: Entity) async -> Bool {
        let lane = IntersectionScene.laneOffset
        let stopCentre: Float = 0.32   // vehicle centre when its front is just behind the stop line

        switch self {
        case .priority:
            // The jeep comes from the zuk's RIGHT, so it goes first.
            go(root, "Vehicle_South", to: [lane, 0.315], heading: [0, -1], 1.0)
            go(root, "Vehicle_East", to: [-0.40, -lane], heading: [-1, 0], 4.0)
            guard await wait(2.4) else { return false }
            go(root, "Vehicle_South", to: [lane, -0.40], heading: [0, -1], 3.0)
            return await wait(3.2)

        case .leftTurn:
            go(root, "Vehicle_West", to: [-stopCentre, lane], heading: [1, 0], 1.2)
            go(root, "Vehicle_East", to: [-0.40, -lane], heading: [-1, 0], 3.8)
            guard await wait(2.3) else { return false }
            go(root, "Vehicle_West", to: [-0.04, 0.05], heading: [1, -0.35], 1.1)
            guard await wait(1.1) else { return false }
            go(root, "Vehicle_West", to: [0.06, -0.06], heading: [0.35, -1], 0.8)
            guard await wait(0.8) else { return false }
            go(root, "Vehicle_West", to: [lane, -0.40], heading: [0, -1], 1.7)
            return await wait(1.9)

        case .stop:
            go(root, "Vehicle_West", to: [-stopCentre, lane], heading: [1, 0], 1.6)
            go(root, "Vehicle_South", to: [lane, -0.40], heading: [0, -1], 4.2)
            guard await wait(3.8) else { return false }   // full stop, then check the road
            go(root, "Vehicle_West", to: [0.40, lane], heading: [1, 0], 3.6)
            return await wait(3.8)

        case .pedestrians:
            go(root, "Pedestrian_A", to: [-0.17, 0.19], heading: [0, 1], 4.0)
            go(root, "Pedestrian_B", to: [-0.19, -0.19], heading: [0, -1], 4.0)
            go(root, "Vehicle_West", to: [-stopCentre, lane], heading: [1, 0], 1.4)
            guard await wait(4.4) else { return false }
            go(root, "Vehicle_West", to: [0.40, lane], heading: [1, 0], 3.6)
            return await wait(3.8)

        case .trafficLights:
            go(root, "Vehicle_South", to: [lane, -0.40], heading: [0, -1], 3.4)
            go(root, "Vehicle_North", to: [-lane, 0.40], heading: [0, 1], 3.4)
            go(root, "Vehicle_West", to: [-stopCentre, lane], heading: [1, 0], 1.3)
            go(root, "Vehicle_East", to: [stopCentre, -lane], heading: [-1, 0], 1.3)
            guard await wait(3.0) else { return false }
            setSignals(root, ids: ["N", "S"], lamp: "SignalAmber")
            guard await wait(1.2) else { return false }
            setSignals(root, ids: ["N", "S"], lamp: "SignalRed")
            setSignals(root, ids: ["W", "E"], lamp: "SignalGreen")
            go(root, "Vehicle_West", to: [0.40, lane], heading: [1, 0], 3.2)
            go(root, "Vehicle_East", to: [-0.40, -lane], heading: [-1, 0], 3.2)
            return await wait(3.4)
        }
    }

    /// Starts a smooth move of the named entity (does not wait for it to finish).
    @MainActor
    private func go(_ root: Entity, _ name: String, to point: SIMD2<Float>, heading: SIMD2<Float>, _ duration: Double) {
        guard let entity = root.findRecursively(named: name), let parent = entity.parent else { return }
        var target = entity.transform
        target.translation = SIMD3<Float>(point.x, target.translation.y, point.y)
        target.rotation = IntersectionScene.orientation(heading: heading)
        entity.move(to: target, relativeTo: parent, duration: duration, timingFunction: .linear)
    }

    /// Sleeps for `seconds`; returns false when the lesson was cancelled meanwhile.
    private func wait(_ seconds: Double) async -> Bool {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
        return !Task.isCancelled
    }

    // MARK: - Signals

    private func setSignals(_ root: Entity, ids: [String], lamp: String) {
        for id in ids {
            guard let signal = root.findRecursively(named: "TrafficSignal_\(id)") else { continue }
            setLamp(on: signal, to: lamp)
        }
    }

    private func setLamp(on signal: Entity, to lamp: String) {
        let lamps: Set<String> = ["SignalRed", "SignalAmber", "SignalGreen"]
        for child in signal.children where lamps.contains(child.name) {
            child.isEnabled = (child.name == lamp)
        }
    }
}

private extension Entity {
    func allDescendants() -> [Entity] {
        children.flatMap { [$0] + $0.allDescendants() }
    }

    func findRecursively(named target: String) -> Entity? {
        if name == target { return self }
        for child in children {
            if let match = child.findRecursively(named: target) { return match }
        }
        return nil
    }
}
