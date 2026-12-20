import Foundation
import RealityKit
import UIKit
import Combine
import CoreMotion

/// One broken rule during a drive, as in the practical driving test.
struct SimViolation: Identifiable {
    let id = UUID()
    let time: Double
    let title: String
    let penalty: Int
    let critical: Bool
}

/// What the cockpit shows; published about 10 times a second (not every frame).
final class SimState: ObservableObject {
    @Published var kmh: Int = 0
    @Published var gear = 0
    @Published var rpm: Float = 0
    @Published var engineOn = false
    @Published var limit = 50
    @Published var roadName = ""
    @Published var score = 100
    @Published var violations: [SimViolation] = []
    @Published var toast: String?
    @Published var toastIsError = true
    @Published var portalOpen = false
    @Published var leftIndicator = false
    @Published var rightIndicator = false
    @Published var steer: Float = 0
    @Published var mapName = ""
    @Published var hint: String?
    @Published var actualGear = 0
    @Published var transmission: Transmission = .automatic

    var passed: Bool { score >= 80 && !violations.contains { $0.critical } }
}

/// Runs the drive: physics, traffic, pedestrians, traffic lights, rule checks, and the world transform
/// that keeps the car's driver eye exactly where the phone was when the window opened.
final class SimEngine {
    let map: SimMap
    let state: SimState
    let inputs = SimInputs()
    var car = SimCar()

    private(set) var world: Entity
    private var anchor: AnchorEntity?
    private var portal: [ModelEntity] = []
    private var frame: Entity?
    private var openProgress: Float = 0
    private var elapsed: Double = 0
    private var publishTimer: Double = 0

    private let motion = CMMotionManager()
    private var neutralTilt: Float?

    /// Steering angle from the phone held like a wheel (landscape), measured against the pose at the start.
    private var tilt: Float {
        guard let g = motion.deviceMotion?.gravity else { return 0 }
        let angle = Float(atan2(g.x, g.y))
        guard let neutral = neutralTilt else { neutralTilt = angle; return 0 }
        var d = angle - neutral
        if d > .pi { d -= 2 * .pi }
        if d < -.pi { d += 2 * .pi }
        return -d
    }

    func recalibrateTilt() { neutralTilt = nil }

    func setTransmission(_ mode: Transmission) {
        inputs.transmission = mode
        car.gear = mode == .automatic ? 1 : 0   // automatic starts in D, manual in neutral
        if mode != .manual && !car.engineOn { inputs.startEngine = true }
        DispatchQueue.main.async { self.state.transmission = mode }
    }

    static let eyeHeight: Float = 1.2
    static let windowDistance: Float = 0.9
    static let windowSize = SIMD2<Float>(1.6, 0.85)
    static let windowCentreY: Float = 0.05

    init(map: SimMap, state: SimState) {
        self.map = map
        self.state = state
        world = SimWorld.make(from: map)
        car.position = SIMD2<Float>(map.spawn[0], map.spawn[1])
        car.heading = map.spawn.count > 2 ? map.spawn[2] : 0
        car.gear = 1   // automatic, D
        state.mapName = map.name
        buildRoadTables()
        stopDirections = map.stops.map { s in map.nearestRoad(to: SimMap.point(s))?.direction ?? SIMD2<Float>(0, -1) }
        spawnTraffic()
        spawnWalkers()
    }

    // MARK: - Portal ("the big window that opens onto Ulcinj")

    /// Opens the window 0.9 m in front of the phone, upright and facing it, and starts the drive.
    func openPortal(in arView: ARView) {
        anchor?.removeFromParent()
        let camera = arView.cameraTransform
        let column = camera.matrix.columns.2
        let yaw = atan2(column.x, column.z)   // turns the anchor so its -Z is the camera forward on the floor
        let holder = AnchorEntity(world: Transform(scale: .one, rotation: simd_quatf(angle: yaw, axis: [0, 1, 0]),
                                                   translation: camera.translation).matrix)
        arView.scene.addAnchor(holder)
        anchor = holder

        // Occluders: a box around the user with a hole in the front wall. The town is visible only
        // through the hole; everywhere else the real room stays visible.
        portal = []
        let occlusion = OcclusionMaterial()
        for _ in 0..<4 {
            let piece = ModelEntity(mesh: .generateBox(size: [40, 40, 0.02]), materials: [occlusion])
            holder.addChild(piece)
            portal.append(piece)
        }
        let shell: [(SIMD3<Float>, SIMD3<Float>)] = [
            ([0.02, 6, 6], [-1.4, 0, 2]), ([0.02, 6, 6], [1.4, 0, 2]),
            ([6, 0.02, 6], [0, 1.4, 2]), ([6, 0.02, 6], [0, -1.05, 2]), ([6, 6, 0.02], [0, 0, 2.0])
        ]
        for (size, position) in shell {
            let wall = ModelEntity(mesh: .generateBox(size: size), materials: [occlusion])
            wall.position = position
            holder.addChild(wall)
        }

        // Sky: walls far away that travel with the viewer, so the horizon never shows the room.
        let skyColor = UnlitMaterial(color: UIColor(red: 0.55, green: 0.76, blue: 0.95, alpha: 1))
        let d: Float = 280
        for (size, position) in [(SIMD3<Float>(2 * d, d, 1), SIMD3<Float>(0, 0, -d)), (SIMD3<Float>(1, d, 2 * d), SIMD3<Float>(-d, 0, 0)),
                                 (SIMD3<Float>(1, d, 2 * d), SIMD3<Float>(d, 0, 0)), (SIMD3<Float>(2 * d, 1, 2 * d), SIMD3<Float>(0, d / 2, 0))] {
            let wall = ModelEntity(mesh: .generateBox(size: size), materials: [skyColor])
            wall.position = position
            holder.addChild(wall)
        }

        // Windscreen frame: pillars, roof edge and dashboard, so the window reads as a car's windscreen.
        let frame = Entity()
        let dark = SimpleMaterial(color: UIColor(white: 0.08, alpha: 1), roughness: .float(0.6), isMetallic: false)
        let w = SimEngine.windowSize.x, h = SimEngine.windowSize.y, cy = SimEngine.windowCentreY
        let z = -SimEngine.windowDistance + 0.01
        let pieces: [(SIMD3<Float>, SIMD3<Float>)] = [
            ([0.09, h + 0.2, 0.04], [-w / 2 - 0.045, cy, z]), ([0.09, h + 0.2, 0.04], [w / 2 + 0.045, cy, z]),
            ([w + 0.2, 0.08, 0.04], [0, cy + h / 2 + 0.04, z]), ([w + 0.3, 0.22, 0.25], [0, cy - h / 2 - 0.11, z + 0.1])
        ]
        for (size, position) in pieces {
            let piece = ModelEntity(mesh: .generateBox(size: size), materials: [dark])
            piece.position = position
            frame.addChild(piece)
        }
        frame.isEnabled = false
        holder.addChild(frame)
        self.frame = frame

        holder.addChild(world)
        if motion.isDeviceMotionAvailable && !motion.isDeviceMotionActive {
            motion.deviceMotionUpdateInterval = 1.0 / 60
            motion.startDeviceMotionUpdates()
        }
        neutralTilt = nil
        if inputs.transmission != .manual { inputs.startEngine = true }
        openProgress = 0
        layoutPortal()
        DispatchQueue.main.async { self.state.portalOpen = true }
    }

    func closePortal() {
        motion.stopDeviceMotionUpdates()
        anchor?.removeFromParent()
        anchor = nil
        state.portalOpen = false
    }

    private func layoutPortal() {
        guard portal.count == 4 else { return }
        let ease = openProgress * openProgress * (3 - 2 * openProgress)
        let w = max(0.02, SimEngine.windowSize.x * ease), h = max(0.02, SimEngine.windowSize.y * ease)
        let cy = SimEngine.windowCentreY, z = -SimEngine.windowDistance
        portal[0].position = [-w / 2 - 20, cy, z]
        portal[1].position = [w / 2 + 20, cy, z]
        portal[2].position = [0, cy + h / 2 + 20, z]
        portal[3].position = [0, cy - h / 2 - 20, z]
        frame?.isEnabled = openProgress >= 1
    }

    // MARK: - Per-frame update

    func update(dt rawDt: Float, cameraRoll: Float) {
        guard anchor != nil else { return }
        let dt = min(rawDt, 0.05)
        elapsed += Double(dt)
        if openProgress < 1 {
            openProgress = min(1, openProgress + dt / 1.6)
            layoutPortal()
        }

        for event in car.step(dt: dt, input: inputs, tilt: tilt) {
            switch event {
            case .stalled: record("Motori u fik: friksioni u lëshua gabim", penalty: 2)
            case .grind: record("Ndërrim marshi pa friksion", penalty: 3)
            case .started: toast("Motori u ndez", error: false)
            case .needFirstGear: toast("Për t'u nisur, vendos marshin 1", error: false)
            }
        }

        updateTraffic(dt: dt)
        updateWalkers(dt: dt)
        updateSignals()
        checkRules(dt: dt)

        // World transform: the driver's eye sits at the anchor origin, looking along -Z.
        let rotation = simd_quatf(angle: car.heading, axis: [0, 1, 0])
        let eye = SIMD3<Float>(car.position.x, SimEngine.eyeHeight, car.position.y)
        world.transform = Transform(scale: .one, rotation: rotation, translation: -rotation.act(eye))

        publishTimer += Double(dt)
        if publishTimer > 0.1 {
            publishTimer = 0
            publish()
        }
    }

    private func publish() {
        let hit = map.nearestRoad(to: car.position)
        let kmh = Int(car.kmh.rounded())
        let gear = car.gear, rpm = car.rpm, engine = car.engineOn, steer = car.steer
        let actual = car.actualGear
        let hint = car.suggestion(inputs.transmission)
        let left = inputs.leftIndicator, right = inputs.rightIndicator
        let limit = hit.map { map.limit(of: $0.road) } ?? 50
        let name = hit.flatMap { map.roads[$0.road].name } ?? ""
        DispatchQueue.main.async {
            let s = self.state
            if s.kmh != kmh { s.kmh = kmh }
            if s.gear != gear { s.gear = gear }
            s.rpm = rpm
            if s.engineOn != engine { s.engineOn = engine }
            if s.limit != limit { s.limit = limit }
            if s.roadName != name { s.roadName = name }
            if s.leftIndicator != left { s.leftIndicator = left }
            if s.rightIndicator != right { s.rightIndicator = right }
            s.steer = steer
            if s.actualGear != actual { s.actualGear = actual }
            if s.hint != hint { s.hint = hint }
        }
    }

    // MARK: - Violations

    private var cooldown: [String: Double] = [:]

    private func record(_ title: String, penalty: Int, critical: Bool = false, key: String? = nil, every: Double = 6) {
        let k = key ?? title
        if let last = cooldown[k], elapsed - last < every { return }
        cooldown[k] = elapsed
        let violation = SimViolation(time: elapsed, title: title, penalty: penalty, critical: critical)
        DispatchQueue.main.async {
            self.state.violations.append(violation)
            self.state.score = max(0, self.state.score - penalty)
        }
        toast(title, error: true)
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }

    private var toastToken = UUID()
    private func toast(_ text: String, error: Bool) {
        let token = UUID()
        toastToken = token
        DispatchQueue.main.async {
            self.state.toast = text
            self.state.toastIsError = error
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) {
            if self.toastToken == token { self.state.toast = nil }
        }
    }

    // MARK: - Rules

    private var overLimitTime: Float = 0
    private var wrongSideTime: Float = 0
    private var stopMinimum: [Int: Float] = [:]
    /// Direction of the traffic that has to stop at each STOP sign (the road's drawing direction).
    private var stopDirections: [SIMD2<Float>] = []
    private var turnSamples: [(distance: Float, heading: Float, left: Bool, right: Bool)] = []
    private var travelled: Float = 0
    private var ruleTick = 0

    private func checkRules(dt: Float) {
        travelled += abs(car.speed) * dt
        ruleTick += 1
        let p = car.position

        // Indicators: a turn of more than ~50° within 30 m needs the indicator on that side.
        if turnSamples.isEmpty || travelled - turnSamples[turnSamples.count - 1].distance > 1 {
            turnSamples.append((travelled, car.heading, inputs.leftIndicator, inputs.rightIndicator))
            turnSamples.removeAll { travelled - $0.distance > 30 }
            if let first = turnSamples.first, car.kmh > 5 {
                let turn = car.heading - first.heading
                if abs(turn) > 0.9 {
                    let signalled = turnSamples.contains { turn > 0 ? $0.right : $0.left }
                    if !signalled {
                        record("Nuk sinjalizove kthesën \(turn > 0 ? "djathtas" : "majtas")", penalty: 8, every: 8)
                    }
                    turnSamples.removeAll()
                    // Indicators cancel themselves after the turn, as in a real car.
                    inputs.leftIndicator = false
                    inputs.rightIndicator = false
                }
            }
        }

        guard ruleTick % 3 == 0, let hit = map.nearestRoad(to: p) else { return }
        let road = map.roads[hit.road]
        let limit = Float(map.limit(of: hit.road))

        // Speed limit (+5 km/h tolerance for 2 s).
        if car.kmh > limit + 5 { overLimitTime += dt * 3 } else { overLimitTime = 0 }
        if overLimitTime > 2 { record("Tejkalim i shpejtësisë (kufiri \(Int(limit)) km/h)", penalty: 10, every: 12) }

        // Off the road.
        if hit.distance > road.width / 2 + 1.5 && car.kmh > 3 {
            record("Dole nga rruga", penalty: 10, every: 6)
        }

        // Right-hand traffic: on two-way roads stay right of the centre line.
        if !road.oneway && road.width >= 5.5 && car.kmh > 10 {
            let along = simd_dot(car.forward, hit.direction) * (car.speed >= 0 ? 1 : -1)
            let wrong = along > 0 ? hit.lateral < -0.4 : hit.lateral > 0.4
            if wrong { wrongSideTime += dt * 3 } else { wrongSideTime = 0 }
            if wrongSideTime > 2.5 { record("Ngasje në korsinë e kundërt", penalty: 15, every: 10) }
        } else {
            wrongSideTime = 0
        }

        // One-way roads and the roundabout: never against the direction of travel.
        if road.oneway && car.kmh > 5 && hit.distance < road.width / 2 + 0.5 {
            let along = simd_dot(car.forward, hit.direction) * (car.speed >= 0 ? 1 : -1)
            if along < -0.5 { record("Ngasje kundër drejtimit (rrugë njëkahëshe)", penalty: 20, critical: true, every: 10) }
        }

        // STOP: the car must come to a full stop within 15 m before the sign.
        for (index, s) in map.stops.enumerated() {
            let d = simd_distance(p, SimMap.point(s))
            let approaching = index < stopDirections.count && simd_dot(car.forward, stopDirections[index]) > 0.5
            if d < 18 && approaching {
                stopMinimum[index] = min(stopMinimum[index] ?? .infinity, car.kmh)
                if d < 3, (stopMinimum[index] ?? 0) > 1.5, car.kmh > 2 {
                    record("Nuk ndalove plotësisht te shenja STOP", penalty: 20, critical: true, key: "stop\(index)", every: 15)
                }
            } else if d > 25 {
                stopMinimum[index] = nil
            }
        }

        // Red light.
        for (index, s) in map.signals.enumerated() where signalPhase(index) == .red {
            if simd_distance(p, SimMap.point(s)) < 4, car.kmh > 3 {
                record("Kalove në dritë të kuqe", penalty: 25, critical: true, key: "red\(index)", every: 12)
            }
        }

        // Pedestrian on a zebra crossing.
        for walker in walkers where walker.active {
            if simd_distance(p, walker.crossing) < 3.2, car.kmh > 2 {
                record("Nuk i le përparësi këmbësorit në vendkalim", penalty: 25, critical: true, key: "walk", every: 8)
            }
        }

        // Collision with traffic.
        for other in traffic where simd_distance(p, other.position) < 2.6 {
            record("Përplasje me një automjet", penalty: 30, critical: true, key: "crash", every: 5)
            car.speed = 0
        }
    }

    // MARK: - Traffic lights

    enum Phase { case green, amber, red }

    func signalPhase(_ index: Int) -> Phase {
        let t = (elapsed + Double(index) * 7).truncatingRemainder(dividingBy: 30)
        if t < 13 { return .green }
        if t < 16 { return .amber }
        return .red
    }

    private func updateSignals() {
        for index in map.signals.indices {
            guard let light = world.findRecursively(named: "SimSignal_\(index)") else { continue }
            let phase = signalPhase(index)
            light.findRecursively(named: "Red")?.isEnabled = phase == .red
            light.findRecursively(named: "Amber")?.isEnabled = phase == .amber
            light.findRecursively(named: "Green")?.isEnabled = phase == .green
        }
    }

    // MARK: - Traffic

    private struct TrafficCar {
        let road: Int
        var s: Float
        var direction: Float
        var speed: Float
        let entity: Entity
        var position = SIMD2<Float>(0, 0)
    }

    private var lengths: [[Float]] = []   // cumulative length per road point
    private var traffic: [TrafficCar] = []

    private func buildRoadTables() {
        lengths = map.roads.map { road in
            var acc: [Float] = [0]
            let pts = road.points
            if pts.count > 1 {
                for i in 1..<pts.count { acc.append(acc[i - 1] + simd_distance(pts[i - 1], pts[i])) }
            }
            return acc
        }
    }

    private func pose(road: Int, s: Float) -> (SIMD2<Float>, SIMD2<Float>) {
        let pts = map.roads[road].points
        let acc = lengths[road]
        guard pts.count > 1, let total = acc.last, total > 0 else { return (pts.first ?? .zero, [0, -1]) }
        let clamped = max(0, min(total, s))
        var i = 0
        while i < acc.count - 2 && acc[i + 1] < clamped { i += 1 }
        let segment = max(acc[i + 1] - acc[i], 0.001)
        let t = (clamped - acc[i]) / segment
        let dir = simd_normalize(pts[i + 1] - pts[i])
        return (pts[i] + (pts[i + 1] - pts[i]) * t, dir)
    }

    private func spawnTraffic() {
        let candidates = map.roads.indices.filter { (lengths[$0].last ?? 0) > 120 && !map.roads[$0].oneway }
        let colors: [UIColor] = [.systemRed, .systemBlue, .white, .darkGray, .systemYellow, .systemGreen]
        for (n, road) in candidates.prefix(8).enumerated() {
            let car = IntersectionScene.makeCar(color: colors[n % colors.count])
            car.scale = SIMD3<Float>(repeating: 24)
            world.addChild(car)
            let total = lengths[road].last ?? 0
            traffic.append(TrafficCar(road: road, s: total * Float(n % 3 + 1) / 4, direction: n % 2 == 0 ? 1 : -1,
                                      speed: 8.3, entity: car))
        }
    }

    private func updateTraffic(dt: Float) {
        for i in traffic.indices {
            var other = traffic[i]
            let width = map.roads[other.road].width
            let (centre, roadDir) = pose(road: other.road, s: other.s)
            let travel = roadDir * other.direction
            let right = SIMD2<Float>(-travel.y, travel.x)
            let position = centre + right * (width / 4)

            // Brake for the learner's car ahead in the same lane.
            let toCar = car.position - position
            let ahead = simd_dot(toCar, travel)
            let side = abs(simd_dot(toCar, right))
            let target: Float = (ahead > 0 && ahead < 10 && side < 2.5) ? 0 : 8.3
            other.speed += (target - other.speed) * min(1, dt * 1.5)
            other.s += other.speed * other.direction * dt

            let total = lengths[other.road].last ?? 0
            if other.s > total { other.s = total; other.direction = -1 }
            if other.s < 0 { other.s = 0; other.direction = 1 }

            other.position = position
            other.entity.position = [position.x, SimWorld.roadY + 0.02, position.y]
            other.entity.orientation = IntersectionScene.orientation(heading: travel)
            traffic[i] = other
        }
    }

    // MARK: - Pedestrians on zebra crossings

    private struct Walker {
        let crossing: SIMD2<Float>
        let across: SIMD2<Float>
        let halfWidth: Float
        let entity: Entity
        var clock: Double
        var active = false
    }

    private var walkers: [Walker] = []

    private func spawnWalkers() {
        for (n, c) in map.crossings.prefix(8).enumerated() {
            let p = SimMap.point(c)
            guard let hit = map.nearestRoad(to: p), hit.distance < 6 else { continue }
            let person = IntersectionScene.makePerson(shirt: [UIColor.systemTeal, .systemOrange, .systemPink][n % 3],
                                                      trousers: UIColor(white: 0.15, alpha: 1))
            person.scale = SIMD3<Float>(repeating: 22)
            person.isEnabled = false
            world.addChild(person)
            let across = SIMD2<Float>(-hit.direction.y, hit.direction.x)
            walkers.append(Walker(crossing: p, across: across, halfWidth: map.roads[hit.road].width / 2 + 1,
                                  entity: person, clock: Double(n) * 5))
        }
    }

    private func updateWalkers(dt: Float) {
        for i in walkers.indices {
            var w = walkers[i]
            w.clock += Double(dt)
            let cycle = w.clock.truncatingRemainder(dividingBy: 16)
            let crossingTime = 6.5
            w.active = cycle < crossingTime
            w.entity.isEnabled = cycle < crossingTime + 0.5
            if w.entity.isEnabled {
                let t = Float(min(cycle / crossingTime, 1))
                let p = w.crossing + w.across * (-w.halfWidth + 2 * w.halfWidth * t)
                w.entity.position = [p.x, SimWorld.roadY, p.y]
                w.entity.orientation = IntersectionScene.orientation(heading: w.across)
            }
            walkers[i] = w
        }
    }
}
