// ======================================================================
// OvertakeScene.swift
// Mësimi i parakalimit: rrugë me dy kahje dhe makina që vijnë përballë.
// isSafe(at:) llogarit nëse korsia përballë mbetet e lirë gjatë GJITHË manovrës nga momenti i prekjes.
// Lëvizja llogaritet në çdo kornizë (jo me animacione të gatshme) që të jetë e butë.
// ======================================================================

import RealityKit
import UIKit

/// Two-way country road. The learner's car (blue frame, "Vehicle_Overtake") sits behind a slow truck.
/// The learner must tap it when the oncoming lane is free for the whole overtaking manoeuvre.
///
/// Everything is deterministic: cars move at constant speed along straight lines, so whether a tap
/// is safe is computed exactly from the elapsed time of the current cycle (`isSafe(at:)`).
/// The numbers were tuned with a simulation (safe window ≈ 6.6 s ... 8.4 s after the cycle starts).
enum OvertakeScene {
    // Metres in scene units. +X is the direction of the learner's travel, right-hand traffic.
    static let k: Float = 0.6
    static let lane: Float = 0.065 * k            // lane centre offset from the road centre
    static let learnerStartX: Float = -0.60 * k
    static let followSpeed: Float = 0.03 * k      // learner and truck speed while following
    static let truckGap: Float = 0.22             // truck centre ahead of the learner
    static let clearance: Float = 0.27 * k        // centre distance below which cars collide
    static let roadEnd: Float = 0.74
    static let pathDuration = 1.9
    /// Forward distance gained on top of the following speed during the manoeuvre.
    static let manoeuvreExtra: Float = 0.86 * k - followSpeed * Float(pathDuration)

    private static func smoothstep(_ u: Double) -> Float {
        let c = Float(min(max(u, 0), 1))
        return c * c * (3 - 2 * c)
    }

    /// The driver signals left for this long before pulling out (and the safety model accounts for it).
    static let signalLead = 0.5
    /// Whole manoeuvre: signal, pull out, pass, pull back in.
    static var manoeuvreDuration: Double { signalLead + pathDuration }

    /// Smooth overtaking manoeuvre (no sharp corners): forward distance and lateral position at time t
    /// after the tap. 0...0.5 s: indicator on, still following. Then the car leaves its lane in 0.7 s,
    /// passes, and returns during the last 0.75 s.
    static func learnerPose(at t: Double) -> (dx: Float, z: Float) {
        guard t > signalLead else { return (followSpeed * Float(max(t, 0)), lane) }
        let m = t - signalLead
        let dx = followSpeed * Float(t) + manoeuvreExtra * smoothstep(m / pathDuration)
        let out = smoothstep(m / 0.7)
        let back = smoothstep((m - 1.15) / (pathDuration - 1.15))
        return (dx, lane - 2 * lane * (out - back))
    }

    struct Oncoming {
        let name: String
        let spawn: Double
        let startX: Float
        let speed: Float
        let asset: String
    }

    static let oncoming: [Oncoming] = [
        Oncoming(name: "Oncoming_0", spawn: 0, startX: 0.30 * k, speed: 0.14 * k, asset: "zuk"),
        // Spawned at the far end of the road; same trajectory as spawning at 0.54 nine/sixteen seconds in.
        Oncoming(name: "Oncoming_1", spawn: 5.310, startX: 0.85, speed: 0.14 * k, asset: "kiri"),
        Oncoming(name: "Oncoming_2", spawn: 12.310, startX: 0.85, speed: 0.14 * k, asset: "zuk")
    ]
    static let cycleLength = 24.0

    // MARK: - Safety model

    private static func isSafeExactly(at tap: Double) -> Bool {
        let x0 = learnerStartX + followSpeed * Float(tap)
        var t = 0.0
        while t <= manoeuvreDuration + 1e-9 {
            let (dx, z) = learnerPose(at: t)
            let learnerX = x0 + dx
            if z < 0.02 * k {   // learner is in (or entering) the oncoming lane
                for car in oncoming {
                    let now = tap + t
                    guard now >= car.spawn else { continue }
                    let carX = car.startX - car.speed * Float(now - car.spawn)
                    if abs(carX - learnerX) < clearance { return false }
                }
            }
            t += 0.05
        }
        return true
    }

    /// Safe only if the manoeuvre also works a little earlier and later: human and animation timing slack.
    // SHPJEGIM: a është e sigurt të fillosh parakalimin në këtë sekondë? (korsia përballë e lirë gjatë gjithë manovrës)
    static func isSafe(at tap: Double) -> Bool {
        tap >= 0 && tap < cycleLength - manoeuvreDuration
            && isSafeExactly(at: tap - 0.25) && isSafeExactly(at: tap) && isSafeExactly(at: tap + 0.25)
    }

    // MARK: - Scene

    static func make() -> Entity {
        let root = Entity()
        root.name = "RoadScene"

        let basePlate = UIColor(white: 0.10, alpha: 1)
        let asphalt = UIColor(red: 0.17, green: 0.18, blue: 0.20, alpha: 1)
        let grass = UIColor(red: 0.22, green: 0.40, blue: 0.22, alpha: 1)
        let white = UIColor(white: 0.95, alpha: 1)

        IntersectionScene.addBox(to: root, name: "BasePlate", size: [1.82, 0.010, 0.62], position: [0, -0.005, 0],
                                 color: basePlate, roughness: 0.8)
        IntersectionScene.addBox(to: root, name: "Verge", size: [1.80, 0.008, 0.60], position: [0, 0.004, 0],
                                 color: grass, roughness: 0.95)
        IntersectionScene.addBox(to: root, name: "Asphalt", size: [1.80, 0.0066, 0.17], position: [0, 0.0033 + 0.0012, 0],
                                 color: asphalt, roughness: 0.95)

        // Broken centre line: overtaking is allowed. Solid edge lines.
        let y: Float = 0.0090
        var x: Float = -0.86
        while x < 0.87 {
            IntersectionScene.addBox(to: root, name: "CentreLine", size: [0.04, 0.001, 0.004],
                                     position: [x, y, 0], color: white)
            x += 0.07
        }
        for side: Float in [-1, 1] {
            IntersectionScene.addBox(to: root, name: "EdgeLine", size: [1.78, 0.001, 0.003],
                                     position: [0, y, side * 0.078], color: white)
        }

        // A tunnel at each end of the road: cars drive into the hill and out of it, so nothing pops into view.
        let hill = UIColor(red: 0.20, green: 0.42, blue: 0.20, alpha: 1)
        let stone = UIColor(red: 0.58, green: 0.56, blue: 0.52, alpha: 1)
        for side: Float in [-1, 1] {
            IntersectionScene.addBox(to: root, name: "TunnelHill", size: [0.24, 0.075, 0.60],
                                     position: [side * 0.79, 0.0455, 0], color: hill, roughness: 0.95)
            IntersectionScene.addBox(to: root, name: "TunnelHill", size: [0.16, 0.035, 0.46],
                                     position: [side * 0.81, 0.1005, 0], color: hill, roughness: 0.95)
            let face = side * (0.79 - 0.12 - 0.002)
            IntersectionScene.addBox(to: root, name: "TunnelMouth", size: [0.004, 0.062, 0.17],
                                     position: [face, 0.039, 0], color: UIColor(white: 0.04, alpha: 1))
            for z: Float in [-0.095, 0.095] {
                IntersectionScene.addBox(to: root, name: "TunnelStone", size: [0.012, 0.072, 0.022],
                                         position: [face - side * 0.002, 0.044, z], color: stone)
            }
            IntersectionScene.addBox(to: root, name: "TunnelStone", size: [0.012, 0.016, 0.212],
                                     position: [face - side * 0.002, 0.084, 0], color: stone)
        }

        // Scenery on both verges.
        IntersectionScene.addBuilding(to: root, name: "RoadBuildingA", style: .house, position: [-0.30, 0.008, -0.205],
                                      width: 0.21, depth: 0.19, floors: 2,
                                      wall: UIColor(red: 0.89, green: 0.69, blue: 0.58, alpha: 1), trim: UIColor(white: 0.94, alpha: 1),
                                      accent: UIColor(red: 0.45, green: 0.26, blue: 0.16, alpha: 1), doorNormal: [0, 1])
        IntersectionScene.addBuilding(to: root, name: "RoadBuildingB", style: .shop, position: [0.30, 0.008, -0.205],
                                      width: 0.23, depth: 0.19, floors: 2,
                                      wall: UIColor(red: 0.70, green: 0.80, blue: 0.86, alpha: 1), trim: UIColor(white: 0.92, alpha: 1),
                                      accent: UIColor(red: 0.78, green: 0.15, blue: 0.15, alpha: 1), doorNormal: [0, 1])
        let treeSpots: [SIMD2<Float>] = [
            [-0.55, -0.16], [-0.06, -0.20], [0.50, -0.20],
            [-0.40, 0.16], [0.00, 0.20], [0.55, 0.15]
        ]
        for spot in treeSpots {
            IntersectionScene.addTree(to: root, at: [spot.x, 0.008, spot.y])
        }
        IntersectionScene.addProp(to: root, name: "StreetLight", asset: "streetlight", fit: .height(0.17),
                                  position: [-0.05, 0.008, -0.11], facing: [0, 1], lamp: true)
        IntersectionScene.addProp(to: root, name: "StreetLight", asset: "streetlight", fit: .height(0.17),
                                  position: [0.40, 0.008, 0.11], facing: [0, -1], lamp: true)

        // Traffic.
        let learner = IntersectionScene.makeVehicleEntity(name: "Vehicle_Overtake", asset: "jeep", length: 0.14,
                                                          halfWidth: 0.030, tappable: true)
        root.addChild(learner)
        let truck = IntersectionScene.makeVehicleEntity(name: "Truck_Slow", asset: "tata", length: 0.16,
                                                        halfWidth: 0.032, tappable: false)
        root.addChild(truck)
        for car in oncoming {
            let entity = IntersectionScene.makeVehicleEntity(name: car.name, asset: car.asset, length: 0.14,
                                                             halfWidth: 0.029, tappable: false)
            root.addChild(entity)
        }

        IntersectionScene.addSun(to: root)
        root.findRecursively(named: "Sun")?.name = "RoadSun"
        reset(in: root)
        return root
    }

    // MARK: - Positions and motion

    private static func place(_ root: Entity, _ name: String, x: Float, z: Float, heading: SIMD2<Float>, visible: Bool) {
        guard let entity = root.findRecursively(named: name) else { return }
        entity.stopAllAnimations()
        entity.position = [x, IntersectionScene.groundY + 0.0012, z]
        entity.orientation = IntersectionScene.orientation(heading: heading)
        entity.isEnabled = visible
        entity.findRecursively(named: "Badge")?.removeFromParent()
        entity.findRecursively(named: "TapRing")?.isEnabled = false
    }

    /// Cycle start state: learner behind the truck, first oncoming car already on the road.
    static func reset(in root: Entity) {
        place(root, "Vehicle_Overtake", x: learnerStartX, z: lane, heading: [1, 0], visible: true)
        place(root, "Truck_Slow", x: learnerStartX + truckGap, z: lane, heading: [1, 0], visible: true)
        for car in oncoming {
            place(root, car.name, x: car.startX, z: -lane, heading: [-1, 0], visible: car.spawn == 0)
        }
    }

    @MainActor
    private static func glide(_ root: Entity, _ name: String, to x: Float, z: Float, heading: SIMD2<Float>,
                              duration: Double, timing: AnimationTimingFunction = .linear) {
        guard let entity = root.findRecursively(named: name), let parent = entity.parent else { return }
        var target = entity.transform
        target.translation = [x, IntersectionScene.groundY + 0.0012, z]
        target.rotation = IntersectionScene.orientation(heading: heading)
        entity.move(to: target, relativeTo: parent, duration: duration, timingFunction: timing)
    }

    /// Starts the motion of one cycle: learner and truck crawl forward, oncoming car 0 drives past.
    @MainActor
    static func beginCycle(in root: Entity) {
        reset(in: root)
        let end = learnerStartX + followSpeed * Float(cycleLength)
        glide(root, "Vehicle_Overtake", to: end, z: lane, heading: [1, 0], duration: cycleLength)
        glide(root, "Truck_Slow", to: end + truckGap, z: lane, heading: [1, 0], duration: cycleLength)
        launch(oncoming[0], in: root)
    }

    @MainActor
    static func launch(_ car: Oncoming, in root: Entity) {
        guard let entity = root.findRecursively(named: car.name) else { return }
        entity.stopAllAnimations()
        entity.position = [car.startX, IntersectionScene.groundY + 0.0012, -lane]
        entity.isEnabled = true
        let distance = car.startX - (-roadEnd - 0.12)
        glide(root, car.name, to: -roadEnd - 0.12, z: -lane, heading: [-1, 0], duration: Double(distance / car.speed))
        if car.spawn > 0 { SoundManager.shared.play("engine_drive", volume: 0.35) }
    }

    /// Plays the overtaking manoeuvre frame by frame (no chained animations, so no jerks): the position
    /// and heading come straight from `learnerPose`, the left indicator blinks while pulling out and the
    /// right one while pulling back in, then the car drives on and slows down before the tunnel.
    @MainActor
    static func overtake(in root: Entity, tapTime: Double) async {
        guard let car = root.findRecursively(named: "Vehicle_Overtake") else { return }
        car.stopAllAnimations()
        let left = car.findRecursively(named: "Blinker")
        let right = car.findRecursively(named: "BlinkerRight")
        let x0 = learnerStartX + followSpeed * Float(tapTime)
        let y = IntersectionScene.groundY + 0.0012
        let started = Date()
        var lastBlink = false

        func pose(_ t: Double) -> SIMD3<Float> {
            let p = learnerPose(at: t)
            return SIMD3<Float>(x0 + p.dx, y, p.z)
        }

        // 1. Manoeuvre.
        while true {
            let t = Date().timeIntervalSince(started)
            if Task.isCancelled { return }
            let clamped = min(t, manoeuvreDuration)
            let here = pose(clamped)
            let ahead = pose(clamped + 0.03)
            var heading = SIMD2<Float>(ahead.x - here.x, ahead.z - here.z)
            if simd_length(heading) < 1e-5 { heading = [1, 0] }
            car.position = here
            car.orientation = IntersectionScene.orientation(heading: simd_normalize(heading))

            let on = Int(t * 2.8) % 2 == 0
            let m = t - signalLead
            left?.isEnabled = on && m < 0.75
            right?.isEnabled = on && m > 1.0 && t < manoeuvreDuration + 0.4
            if on != lastBlink && (left?.isEnabled == true || right?.isEnabled == true) {
                SoundManager.shared.play("tick", volume: 0.4)
            }
            lastBlink = on
            if t >= manoeuvreDuration + 0.4 { break }
            try? await Task.sleep(nanoseconds: 16_000_000)
        }
        left?.isEnabled = false
        right?.isEnabled = false

        // 2. Drive on, gently slowing down before the tunnel.
        var x = car.position.x
        var speed = followSpeed * 1.25
        let stopX = roadEnd - 0.2
        var last = Date()
        while x < stopX - 0.001 && !Task.isCancelled {
            let now = Date()
            let dt = Float(now.timeIntervalSince(last))
            last = now
            let remaining = stopX - x
            speed = min(speed, max(remaining * 0.9, 0.004))
            x += speed * dt
            car.position = [x, y, lane]
            car.orientation = IntersectionScene.orientation(heading: [1, 0])
            try? await Task.sleep(nanoseconds: 16_000_000)
        }
    }
}

/// Runs the repeating traffic of the overtaking lesson and answers "is it safe right now?".
/// Not actor-isolated itself (the AR coordinator owns it); all scene work happens inside @MainActor tasks.
final class OvertakeDirector {
    private var task: Task<Void, Never>?
    private var cycleStart = Date()
    private var hold = false

    var cycleTime: Double { Date().timeIntervalSince(cycleStart) }

    func isSafeNow() -> Bool { OvertakeScene.isSafe(at: cycleTime) }

    /// The learner started the manoeuvre: let this cycle finish, but never start another.
    func freeze() { hold = true }

    func stop() {
        task?.cancel()
        task = nil
    }

    func start(in root: Entity) {
        stop()
        hold = false
        task = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                self.cycleStart = Date()
                OvertakeScene.beginCycle(in: root)
                var elapsed = 0.0
                for car in OvertakeScene.oncoming.dropFirst() {
                    try? await Task.sleep(nanoseconds: UInt64((car.spawn - elapsed) * 1_000_000_000))
                    if Task.isCancelled { return }
                    OvertakeScene.launch(car, in: root)
                    elapsed = car.spawn
                }
                try? await Task.sleep(nanoseconds: UInt64((OvertakeScene.cycleLength - elapsed) * 1_000_000_000))
                if Task.isCancelled || self.hold { return }
            }
        }
    }
}
