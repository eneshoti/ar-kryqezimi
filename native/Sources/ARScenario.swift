import RealityKit

enum ARScenario: String, CaseIterable, Identifiable {
    case priority = "Përparësia"
    case leftTurn = "Kthimi majtas"
    case stop = "STOP"
    case pedestrians = "Këmbësorët"
    case trafficLights = "Semafori"

    var id: String { rawValue }

    var subtitle: String {
        switch self {
        case .priority: return "Kontrollo automjetin që vjen nga e djathta."
        case .leftTurn: return "Kthehu majtas vetëm pasi të kalojë trafiku përballë."
        case .stop: return "Ndal plotësisht te vija STOP dhe kontrollo rrugën."
        case .pedestrians: return "Jep përparësi këmbësorëve në vendkalim."
        case .trafficLights: return "Respekto sinjalin: kuq ndalo, verdhë përgatitu, gjelbër vazhdo."
        }
    }

    func apply(to root: Entity) {
        let west = root.findRecursively(named: "Vehicle_West")
        let east = root.findRecursively(named: "Vehicle_East")
        let north = root.findRecursively(named: "Vehicle_North")
        let south = root.findRecursively(named: "Vehicle_South")
        let people = root.allDescendants().filter { $0.name.hasPrefix("Pedestrian_") }
        let signs = root.allDescendants().filter { $0.name == "StopSign" }
        let signals = root.allDescendants().filter { $0.name == "TrafficSignal" }

        [west, east, north, south].compactMap { $0 }.forEach { $0.isEnabled = true }
        people.forEach { $0.isEnabled = false }
        signs.forEach { $0.isEnabled = false }

        switch self {
        case .priority:
            west?.position = [-0.315, 0.014, -0.075]
            east?.position = [0.315, 0.014, 0.075]
            north?.isEnabled = false
            south?.isEnabled = false
            setSignals(signals, color: "SignalRed")
        case .leftTurn:
            west?.position = [-0.235, 0.014, -0.075]
            east?.position = [0.235, 0.014, 0.075]
            north?.isEnabled = true
            south?.isEnabled = false
            setSignals(signals, color: "SignalAmber")
        case .stop:
            west?.isEnabled = true
            east?.isEnabled = false
            north?.isEnabled = true
            south?.isEnabled = false
            signs.forEach { $0.isEnabled = true }
            setSignals(signals, color: "SignalRed")
        case .pedestrians:
            west?.isEnabled = true
            east?.isEnabled = true
            north?.isEnabled = false
            south?.isEnabled = false
            people.forEach { $0.isEnabled = true }
            setSignals(signals, color: "SignalRed")
        case .trafficLights:
            west?.isEnabled = true
            east?.isEnabled = true
            north?.isEnabled = true
            south?.isEnabled = true
            setSignals(signals, color: "SignalGreen")
        }
    }

    private func setSignals(_ signals: [Entity], color: String) {
        for signal in signals {
            for lens in signal.children {
                lens.isEnabled = lens.name == color
            }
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
