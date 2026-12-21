// ======================================================================
// SimEngine.swift
// Motori i simulatorit. Në çdo kornizë: lëviz makinën, kontrollon rregullat, lëviz trafikun dhe këmbësorët,
// dhe ia jep ndërfaqes gjendjen (SimState).
// - openPortal: krijon "dritaren" AR 1 m para përdoruesit; qyteti shihet vetëm përmes saj.
// - checkRules: shpejtësia, korsia, STOP, semafori, këmbësorët, sinjalet, përplasjet. Çdo gabim ka edhe "pse"-në.
// - Detyrat: start(_:) nis një detyrë, updateMission() ndjek rrugën dhe finishin.
// ======================================================================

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
    /// The rule in one sentence, so the student understands why it was wrong.
    var why: String = ""
}

/// Result of a guided drive.
struct SimResult {
    let mission: Int
    let stars: Int
    let score: Int
    let finished: Bool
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
    @Published var toastDetail: String?
    @Published var mission: SimMission?
    @Published var instruction = ""
    @Published var instructionIcon = "arrow.up"
    @Published var instructionDistance = 0
    @Published var progress: Float = 0
    @Published var offRoute = false
    @Published var result: SimResult?
    @Published var carX: Double = 0
    @Published var carZ: Double = 0
    @Published var carHeading: Double = 0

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

    private var mission: SimMission?
    private var routeS: Float = 0
    private var passedSteps = 0
    private var missionDone = false
    private var routeEntity: Entity?
    private var lastRightSignal: Float = -1000
    /// Roundabouts (closed one-way rings): centre and radius. Turn-signal checks are different there.
    private var roundabouts: [(centre: SIMD2<Float>, radius: Float)] = []
    /// Traffic-light group per signal: 0 = north–south approaches, 1 = east–west.
    private var signalGroup: [Int] = []
    private var signalCentre: [SIMD2<Float>] = []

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
        findRoundabouts()
        groupSignals()
        spawnTraffic()
        spawnWalkers()
    }

    // MARK: - Missions

    /// Starts (or restarts) a guided drive: puts the car at its start, clears the score and draws the route.
    func start(_ mission: SimMission) {
        self.mission = mission
        car = SimCar()
        car.position = SIMD2<Float>(mission.spawn[0], mission.spawn[1])
        car.heading = mission.spawn[2]
        car.gear = inputs.transmission == .automatic ? 1 : 0
        car.engineOn = inputs.transmission != .manual
        inputs.throttle = 0
        inputs.brake = 0
        inputs.leftIndicator = false
        inputs.rightIndicator = false
        routeS = 0
        passedSteps = 0
        missionDone = false
        lastRightSignal = -1000
        elapsed = 0
        travelled = 0
        cooldown = [:]
        stopMinimum = [:]
        turnSamples = []
        overLimitTime = 0
        wrongSideTime = 0
        routeEntity?.removeFromParent()
        let route = SimWorld.makeRoute(for: mission)
        world.addChild(route)
        routeEntity = route
        let first = mission.steps.first
        DispatchQueue.main.async {
            let s = self.state
            s.mission = mission
            s.result = nil
            s.score = 100
            s.violations = []
            s.offRoute = false
            s.progress = 0
            s.instruction = first?.text ?? mission.goal
            s.instructionIcon = first?.icon ?? "car.fill"
            s.instructionDistance = 0
            s.toast = nil
        }
    }

    func restart() {
        if let mission { start(mission) }
    }

    private func updateMission() {
        guard let mission, !mission.isFree, !missionDone else { return }
        let hit = mission.project(car.position, from: routeS - 5, to: routeS + 30)
        if hit.distance < 12 { routeS = max(routeS, hit.s) }
        let off = hit.distance > 18
        if inputs.rightIndicator { lastRightSignal = travelled }

        // Steps the car has just passed.
        while passedSteps < mission.steps.count && routeS >= mission.steps[passedSteps].s - 1 {
            let step = mission.steps[passedSteps]
            if step.needsRightSignal && travelled - lastRightSignal > 40 {
                record("Nuk sinjalizove daljen nga rrethrrotullimi", penalty: 8,
                       why: "Para daljes nga rrethi ndiz sinjalin djathtas, që të tjerët ta dinë se po del.")
            }
            if passedSteps == mission.steps.count - 1 { break }   // the finish is handled below
            passedSteps += 1
        }

        // Finish: stop on the chequered line (or drive past it).
        let toFinish = mission.total - routeS
        if toFinish < 6 && car.kmh < 2 {
            finishMission()
        } else if let end = mission.finish, simd_dot(car.position - end, mission.pose(at: mission.total).1) > 10 {
            record("Nuk ndalove te finishi", penalty: 5, why: "Në provim, ndalesa bëhet aty ku të thotë instruktori.")
            finishMission()
        }

        let next = mission.steps[min(passedSteps, mission.steps.count - 1)]
        let distance = Int(max(0, next.s - routeS).rounded())
        let progress = mission.total > 0 ? routeS / mission.total : 0
        DispatchQueue.main.async {
            let s = self.state
            if s.instruction != next.text { s.instruction = next.text }
            if s.instructionIcon != next.icon { s.instructionIcon = next.icon }
            s.instructionDistance = distance
            s.progress = progress
            if s.offRoute != off { s.offRoute = off }
        }
    }

    private func finishMission() {
        guard let mission, !missionDone else { return }
        missionDone = true
        car.speed = 0
        inputs.throttle = 0
        DispatchQueue.main.async {
            let s = self.state
            let critical = s.violations.contains { $0.critical }
            let stars = critical ? 1 : (s.violations.isEmpty ? 3 : (s.score >= 80 ? 2 : 1))
            s.result = SimResult(mission: mission.id, stars: stars, score: s.score, finished: true)
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    // MARK: - Lane assist

    /// Small steering correction toward the centre of the lane (right lane on two-way roads).
    // SHPJEGIM (ndihma e korsisë): sa larg qendrës së korsisë së djathtë je dhe sa i shtrembër je ndaj rrugës;
    // kthen një korrigjim të vogël timoni. Punon vetëm kur studenti nuk e prek timonin.
    private func assistSteer() -> Float {
        guard car.speed > 1, let hit = map.nearestRoad(to: car.position) else { return 0 }
        let road = map.roads[hit.road]
        guard hit.distance < road.width / 2 + 1 else { return 0 }
        let sign: Float = simd_dot(car.forward, hit.direction) >= 0 ? 1 : -1
        let target: Float = road.oneway ? 0 : sign * road.width / 4
        let offsetRight = (hit.lateral - target) * sign
        let travel = hit.direction * sign
        var headingError = car.heading - atan2(travel.x, -travel.y)
        while headingError > .pi { headingError -= 2 * .pi }
        while headingError < -.pi { headingError += 2 * .pi }
        guard abs(headingError) < 0.6 else { return 0 }   // the driver is turning onto another road
        return max(-0.35, min(0.35, -0.12 * offsetRight - 1.4 * headingError))
    }

    private func findRoundabouts() {
        for road in map.roads where road.oneway {
            let pts = road.points
            guard pts.count > 6, let first = pts.first, let last = pts.last, simd_distance(first, last) < 2 else { continue }
            let xs = pts.map(\.x), zs = pts.map(\.y)
            let centre = SIMD2<Float>(((xs.min() ?? 0) + (xs.max() ?? 0)) / 2, ((zs.min() ?? 0) + (zs.max() ?? 0)) / 2)
            let radius = pts.map { simd_distance($0, centre) }.reduce(0, +) / Float(pts.count)
            roundabouts.append((centre, radius))
        }
    }

    private func inRoundabout(_ p: SIMD2<Float>) -> Bool {
        roundabouts.contains { simd_distance(p, $0.centre) < $0.radius + 10 }
    }

    /// Signals of one junction share a centre; a signal north or south of it faces the north–south traffic.
    private func groupSignals() {
        let points = map.signals.map(SimMap.point)
        for p in points {
            let near = points.filter { simd_distance($0, p) < 40 }
            let centre = near.reduce(SIMD2<Float>(0, 0), +) / Float(max(near.count, 1))
            let d = p - centre
            signalCentre.append(centre)
            signalGroup.append(abs(d.y) >= abs(d.x) ? 0 : 1)
        }
    }

    // MARK: - Portal ("the big window that opens onto Ulcinj")

    /// Opens the window 0.9 m in front of the phone, upright and facing it, and starts the drive.
    // SHPJEGIM: "dritarja" AR. Rreth përdoruesit vendosim mure me OcclusionMaterial (të padukshme, por fshehin
    // çdo gjë virtuale pas tyre) me një vrimë përpara. Qyteti shihet vetëm nga vrima, dhoma reale kudo tjetër.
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
        state.result = nil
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

    // SHPJEGIM: cikli kryesor, në çdo kornizë: ndihma e korsisë → fizika e makinës → rregullat → detyra → trafiku.
    func update(dt rawDt: Float, cameraRoll: Float) {
        guard anchor != nil else { return }
        let dt = min(rawDt, 0.05)
        elapsed += Double(dt)
        if openProgress < 1 {
            openProgress = min(1, openProgress + dt / 1.6)
            layoutPortal()
        }

        let userWheel = inputs.wheel
        if inputs.laneAssist && !inputs.tiltSteering && abs(userWheel) < 0.02 {
            inputs.wheel = assistSteer()
        }
        let events: [SimCar.Event] = missionDone ? [] : car.step(dt: dt, input: inputs, tilt: tilt)
        inputs.wheel = userWheel
        for event in events {
            switch event {
            case .stalled: record("Motori u fik", penalty: 2, why: "Shtyp friksionin kur ndalon, dhe lëshoje ngadalë me pak gaz kur niset.")
            case .grind: record("Ndërrim marshi pa friksion", penalty: 3, why: "Në manual: friksioni poshtë, ndërro marshin, pastaj lësho friksionin.")
            case .started: toast("Motori u ndez", error: false)
            case .needFirstGear: toast("Për t'u nisur, vendos marshin 1", error: false)
            }
        }

        updateTraffic(dt: dt)
        updateWalkers(dt: dt)
        updateSignals()
        if !missionDone {
            checkRules(dt: dt)
            if ruleTick % 3 == 0 { updateMission() }
        }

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
        let x = Double(car.position.x), z = Double(car.position.y), heading = Double(car.heading)
        DispatchQueue.main.async {
            let s = self.state
            s.carX = x
            s.carZ = z
            s.carHeading = heading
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

    private func record(_ title: String, penalty: Int, critical: Bool = false, key: String? = nil, every: Double = 6, why: String = "") {
        let k = key ?? title
        if let last = cooldown[k], elapsed - last < every { return }
        cooldown[k] = elapsed
        let violation = SimViolation(time: elapsed, title: title, penalty: penalty, critical: critical, why: why)
        DispatchQueue.main.async {
            self.state.violations.append(violation)
            self.state.score = max(0, self.state.score - penalty)
        }
        toast(title, error: true, detail: why.isEmpty ? nil : why)
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }

    private var toastToken = UUID()
    private func toast(_ text: String, error: Bool, detail: String? = nil) {
        let token = UUID()
        toastToken = token
        DispatchQueue.main.async {
            self.state.toast = text
            self.state.toastDetail = detail
            self.state.toastIsError = error
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + (detail == nil ? 2.6 : 4.5)) {
            if self.toastToken == token {
                self.state.toast = nil
                self.state.toastDetail = nil
            }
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
    private var wasInRoundabout = false

    // SHPJEGIM: kontrolli i rregullave si në provimin praktik. Çdo shkelje → record(): pikë të humbura + "pse".
    private func checkRules(dt: Float) {
        travelled += abs(car.speed) * dt
        ruleTick += 1
        let p = car.position

        // Indicators: a turn of more than ~50° within 30 m needs the indicator on that side.
        // Inside a roundabout only the exit needs a signal (checked by the mission step).
        if inRoundabout(p) {
            turnSamples.removeAll()
            wasInRoundabout = true
        } else if wasInRoundabout {
            wasInRoundabout = false
            inputs.leftIndicator = false
            inputs.rightIndicator = false
        } else if turnSamples.isEmpty || travelled - turnSamples[turnSamples.count - 1].distance > 1 {
            turnSamples.append((travelled, car.heading, inputs.leftIndicator, inputs.rightIndicator))
            turnSamples.removeAll { travelled - $0.distance > 30 }
            if let first = turnSamples.first, car.kmh > 5 {
                let turn = car.heading - first.heading
                if abs(turn) > 0.9 {
                    let signalled = turnSamples.contains { turn > 0 ? $0.right : $0.left }
                    if !signalled {
                        record("Nuk sinjalizove kthesën \(turn > 0 ? "djathtas" : "majtas")", penalty: 8, every: 8,
                               why: "Ndiz sinjalin para kthesës, jo gjatë saj: të tjerët duhet ta dinë paraprakisht.")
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
        if overLimitTime > 2 { record("Tejkalim i shpejtësisë (kufiri \(Int(limit)) km/h)", penalty: 10, every: 12,
                                         why: "Shiko shenjën rrethore: numri është shpejtësia maksimale. Ngadalëso para se ta arrish.") }

        // Off the road.
        if hit.distance > road.width / 2 + 1.5 && car.kmh > 3 {
            record("Dole nga rruga", penalty: 10, every: 6, why: "Drejto herët dhe butë; në kthesë ngadalëso para se të kthehesh.")
        }

        // Right-hand traffic: on two-way roads stay right of the centre line.
        if !road.oneway && road.width >= 5.5 && car.kmh > 10 {
            let along = simd_dot(car.forward, hit.direction) * (car.speed >= 0 ? 1 : -1)
            let wrong = along > 0 ? hit.lateral < -0.4 : hit.lateral > 0.4
            if wrong { wrongSideTime += dt * 3 } else { wrongSideTime = 0 }
            if wrongSideTime > 2.5 { record("Ngasje në korsinë e kundërt", penalty: 15, every: 10,
                                                   why: "Në Mal të Zi ngitet djathtas: makina jote rri djathtas vijës së mesit.") }
        } else {
            wrongSideTime = 0
        }

        // One-way roads and the roundabout: never against the direction of travel.
        if road.oneway && car.kmh > 5 && hit.distance < road.width / 2 + 0.5 {
            let along = simd_dot(car.forward, hit.direction) * (car.speed >= 0 ? 1 : -1)
            if along < -0.5 { record("Ngasje kundër drejtimit (rrugë njëkahëshe)", penalty: 20, critical: true, every: 10,
                                         why: "Në rrethrrotullim lëvizet kundër akrepave të orës, gjithmonë me rrethin djathtas.") }
        }

        // STOP: the car must come to a full stop within 15 m before the sign.
        for (index, s) in map.stops.enumerated() {
            let d = simd_distance(p, SimMap.point(s))
            let approaching = index < stopDirections.count && simd_dot(car.forward, stopDirections[index]) > 0.5
            if d < 18 && approaching {
                stopMinimum[index] = min(stopMinimum[index] ?? .infinity, car.kmh)
                if d < 3, (stopMinimum[index] ?? 0) > 1.5, car.kmh > 2 {
                    record("Nuk ndalove plotësisht te shenja STOP", penalty: 20, critical: true, key: "stop\(index)", every: 15,
                           why: "STOP do të thotë 0 km/h, rrotat ndalen plotësisht, edhe kur rruga duket e lirë.")
                }
            } else if d > 25 {
                stopMinimum[index] = nil
            }
        }

        // Red light.
        let axis = abs(car.forward.x) > abs(car.forward.y) ? 1 : 0
        for (index, s) in map.signals.enumerated() where index < signalGroup.count && signalGroup[index] == axis {
            guard signalPhase(index) == .red, simd_distance(p, SimMap.point(s)) < 7, car.kmh > 3 else { continue }
            let toCentre = signalCentre[index] - p
            if simd_length(toCentre) > 1, simd_dot(car.forward, simd_normalize(toCentre)) > 0.6 {
                record("Kalove në dritë të kuqe", penalty: 25, critical: true, key: "red\(index)", every: 12,
                       why: "E kuqja dhe e verdha do të thonë ndalo para vijës. Kalohet vetëm me të gjelbër.")
            }
        }

        // Pedestrian on a zebra crossing.
        for walker in walkers where walker.active {
            if simd_distance(p, walker.crossing) < 3.2, car.kmh > 2 {
                record("Nuk i le përparësi këmbësorit në vendkalim", penalty: 25, critical: true, key: "walk", every: 8,
                       why: "Kur dikush është në vijat e bardha, ndalo para tyre dhe prit sa të kalojë.")
            }
        }

        // Collision with traffic.
        for other in traffic where simd_distance(p, other.position) < 2.6 {
            record("Përplasje me një automjet", penalty: 30, critical: true, key: "crash", every: 5,
                   why: "Mbaj distancë: të paktën 2 sekonda pas makinës përpara.")
            car.speed = 0
        }
    }

    // MARK: - Traffic lights

    enum Phase { case green, amber, red }

    /// 32 s cycle: north–south green 0–12, amber 12–15; east–west green 16–28, amber 28–31; 1 s all red between.
    // SHPJEGIM: semaforët veri-jug dhe lindje-perëndim ndërrohen, me 1 s të kuqe për të gjithë në mes.
    func signalPhase(_ index: Int) -> Phase {
        let group = index < signalGroup.count ? signalGroup[index] : 0
        let t = (elapsed + (group == 0 ? 0 : 16)).truncatingRemainder(dividingBy: 32)
        if t < 12 { return .green }
        if t < 15 { return .amber }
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
