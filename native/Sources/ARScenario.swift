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
        // An uncontrolled intersection must not display active traffic signals.
        signals.forEach { $0.isEnabled = true }

        switch self {
        case .priority:
            west?.position = [-0.315, 0.014, -0.075]
            east?.position = [0.315, 0.014, 0.075]
            north?.isEnabled = false
            south?.isEnabled = false
            signals.forEach { $0.isEnabled = false }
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
            // North/south approaches receive green; east/west approaches remain red.
            // Signal order follows IntersectionScene: NW, NE, SE, SW.
            west?.isEnabled = true
            east?.isEnabled = true
            north?.isEnabled = true
            south?.isEnabled = true
            setSignalPhases(signals, greenIndices: [0, 2])
        }
    }

    private func setSignals(_ signals: [Entity], color: String) {
        for signal in signals {
            setLens(on: signal, color: color)
        }
    }

    private func setSignalPhases(_ signals: [Entity], greenIndices: Set<Int>) {
        for (index, signal) in signals.enumerated() {
            setLens(on: signal, color: greenIndices.contains(index) ? "SignalGreen" : "SignalRed")
        }
    }

    private func setLens(on signal: Entity, color: String) {
        for lens in signal.children where lens.name.hasPrefix("Signal") {
            lens.isEnabled = lens.name == color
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
