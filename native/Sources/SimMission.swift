// ======================================================================
// SimMission.swift
// Detyrat e simulatorit: rruga që duhet ndjekur, udhëzimet si GPS dhe finishi.
// project(_:from:to:) gjen sa metra ke ecur përgjatë rrugës, që udhëzimi i radhës të shfaqet në kohë.
// ======================================================================

import Foundation
import simd

/// One instruction along a mission route, shown like a navigator ("Pas 80 m: …").
struct SimStep {
    let point: SIMD2<Float>
    let text: String
    let icon: String
    /// When the car passes this point the right indicator must have been on during the last 40 m.
    var needsRightSignal = false
    /// Distance along the route (filled in by SimMission).
    var s: Float = 0
}

/// A short guided drive that trains one rule, with a route, instructions and a finish line.
struct SimMission: Identifiable {
    let id: Int
    let title: String
    let lesson: String
    let goal: String
    /// x, z, heading (0 = north, clockwise positive).
    let spawn: [Float]
    /// Lane centre line the car should follow (empty = free drive).
    let route: [SIMD2<Float>]
    var steps: [SimStep]
    let minutes: Int

    var isFree: Bool { route.count < 2 }
    var finish: SIMD2<Float>? { route.last }

    /// Cumulative length of the route at every point.
    let lengths: [Float]
    var total: Float { lengths.last ?? 0 }

    init(id: Int, title: String, lesson: String, goal: String, spawn: [Float], route: [SIMD2<Float>],
         steps: [SimStep], minutes: Int) {
        self.id = id
        self.title = title
        self.lesson = lesson
        self.goal = goal
        self.spawn = spawn
        self.route = route
        self.minutes = minutes
        var acc: [Float] = route.isEmpty ? [] : [0]
        if route.count > 1 {
            for i in 1..<route.count { acc.append(acc[i - 1] + simd_distance(route[i - 1], route[i])) }
        }
        lengths = acc
        self.steps = steps
        for i in self.steps.indices {
            self.steps[i].s = project(self.steps[i].point, from: 0, to: acc.last ?? 0).s
        }
    }

    /// Nearest point of the route to `p`, searched only between `from` and `to` metres along it.
    // SHPJEGIM: projekton pozicionin e makinës mbi vijën e rrugës: s = metra të ecur, distance = sa larg rrugës je.
    func project(_ p: SIMD2<Float>, from: Float, to: Float) -> (s: Float, distance: Float) {
        guard route.count > 1 else { return (0, 0) }
        var best: (Float, Float) = (0, .infinity)
        for i in 0..<(route.count - 1) where lengths[i + 1] >= from && lengths[i] <= to {
            let a = route[i], b = route[i + 1]
            let ab = b - a
            let len2 = max(simd_length_squared(ab), 0.0001)
            let t = max(0, min(1, simd_dot(p - a, ab) / len2))
            let d = simd_distance(p, a + ab * t)
            let s = lengths[i] + sqrt(len2) * t
            if d < best.1 && s >= from - 0.01 && s <= to + 0.01 { best = (s, d) }
        }
        return best
    }

    /// Point and direction of travel at distance `s` along the route.
    func pose(at s: Float) -> (SIMD2<Float>, SIMD2<Float>) {
        guard route.count > 1 else { return (route.first ?? .zero, [0, -1]) }
        let clamped = max(0, min(total, s))
        var i = 0
        while i < lengths.count - 2 && lengths[i + 1] < clamped { i += 1 }
        let segment = max(lengths[i + 1] - lengths[i], 0.001)
        let t = (clamped - lengths[i]) / segment
        return (route[i] + (route[i + 1] - route[i]) * t, simd_normalize(route[i + 1] - route[i]))
    }
}

extension SimMission {
    /// Points of an arc of the roundabout (angles in the x–z plane: 0 = east, +π/2 = south).
    private static func arc(centre: SIMD2<Float>, radius: Float, from a0: Float, to a1: Float, count: Int = 14) -> [SIMD2<Float>] {
        (0...count).map { i in
            let a = a0 + (a1 - a0) * Float(i) / Float(count)
            return centre + SIMD2<Float>(cos(a), sin(a)) * radius
        }
    }

    private static let roundaboutRoute: [SIMD2<Float>] = {
        var points: [SIMD2<Float>] = [SIMD2<Float>(2, 92), SIMD2<Float>(2, 30)]
        points.append(contentsOf: arc(centre: SIMD2<Float>(0, 0), radius: 22, from: Float.pi / 2, to: -Float.pi / 2))
        points.append(SIMD2<Float>(2, -32))
        points.append(SIMD2<Float>(2, -105))
        return points
    }()

    /// The guided drives, in teaching order, built for the designed coastal town (Map/ulqin.json).
    static let all: [SimMission] = [
        SimMission(
            id: 1, title: "Nisja e parë", lesson: "Korsia e djathtë · këmbësorët",
            goal: "Nisu, qëndro në korsinë e djathtë, lëre këmbësorin të kalojë dhe ndalo te finishi.",
            spawn: [-450, 102.25, .pi / 2],
            route: [[-450, 102.25], [-70, 102.25]],
            steps: [
                SimStep(point: [-445, 102.25], text: "Shtyp Gaz. Qëndro djathtas vijës së mesit", icon: "arrow.up"),
                SimStep(point: [-185, 102.25], text: "Vendkalim: ngadalëso, këmbësori ka përparësi", icon: "figure.walk"),
                SimStep(point: [-70, 102.25], text: "Ndalo te vija e finishit", icon: "flag.checkered")
            ],
            minutes: 1),
        SimMission(
            id: 2, title: "Zona e shkollës", lesson: "Kufiri 30 · vendkalimi",
            goal: "Para shkollës kufiri është 30 km/h. Ndalo para vendkalimit kur kalon dikush.",
            spawn: [238, -1.75, -.pi / 2],
            route: [[238, -1.75], [50, -1.75]],
            steps: [
                SimStep(point: [232, -1.75], text: "Zonë shkolle: mbaje nën 30 km/h", icon: "graduationcap.fill"),
                SimStep(point: [125, -1.75], text: "Vendkalim: ndalo nëse dikush kalon", icon: "figure.walk"),
                SimStep(point: [50, -1.75], text: "Ndalo te vija e finishit", icon: "flag.checkered")
            ],
            minutes: 1),
        SimMission(
            id: 3, title: "Rrethrrotullimi", lesson: "Jep përparësi · dalja e 2-të",
            goal: "Jep përparësi atyre që janë në rreth, merr daljen e dytë (veri) dhe sinjalizo djathtas para daljes.",
            spawn: [2, 92, 0],
            route: roundaboutRoute,
            steps: [
                SimStep(point: [2, 88], text: "Drejt rrethrrotullimit; kujdes vendkalimin", icon: "arrow.up"),
                SimStep(point: [2, 40], text: "Trekëndëshi: jep përparësi atyre në rreth", icon: "exclamationmark.triangle.fill"),
                SimStep(point: [15.6, -15.6], text: "Dalja e 2-të: ndiz sinjalin djathtas tani", icon: "arrow.turn.up.right"),
                SimStep(point: [0, -22], text: "Dil nga rrethi", icon: "arrow.turn.up.right", needsRightSignal: true),
                SimStep(point: [2, -105], text: "Ndalo te vija e finishit", icon: "flag.checkered")
            ],
            minutes: 1),
        SimMission(
            id: 4, title: "Semafori dhe STOP", lesson: "Drita · STOP · kthesa djathtas",
            goal: "Kalo vetëm me dritë të gjelbër, ndalo plotësisht te STOP dhe kthehu djathtas me sinjal.",
            spawn: [248.5, -120, .pi],
            route: [[248.5, -120], [248.5, 90], [247.5, 94.5], [244.5, 97.2], [240, 97.75], [175, 97.75]],
            steps: [
                SimStep(point: [248.5, -114], text: "Rruga e Tregut: kufiri 40 km/h", icon: "speedometer"),
                SimStep(point: [248.5, -72], text: "Vendkalim përpara", icon: "figure.walk"),
                SimStep(point: [248.5, -14], text: "Semafor: kalo vetëm me të gjelbër", icon: "lightbulb.fill"),
                SimStep(point: [248.5, 66], text: "STOP përpara: ndalo plotësisht, ndiz sinjalin djathtas", icon: "hand.raised.fill"),
                SimStep(point: [244.5, 97.2], text: "Kthehu djathtas në bulevard", icon: "arrow.turn.up.right"),
                SimStep(point: [175, 97.75], text: "Ndalo te vija e finishit", icon: "flag.checkered")
            ],
            minutes: 2),
        SimMission(
            id: 5, title: "Ngasje e lirë", lesson: "Provimi praktik",
            goal: "Ngit ku të duash nëpër qytet. Çdo gabim llogaritet si në provimin praktik.",
            spawn: [-450, 102.25, .pi / 2], route: [], steps: [], minutes: 5)
    ]
}
