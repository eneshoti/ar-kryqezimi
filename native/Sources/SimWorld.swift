// ======================================================================
// SimWorld.swift
// Ndërton botën 3D të simulatorit nga harta: rrugë, vija, vendkalime, ndërtesa, deti, pemë, mure, shenja.
// Të gjitha format me të njëjtin material bashkohen në një mesh (njësoj si BuildingFactory) për performancë.
// Ndërtesat janë poligone që ndahen në trekëndësha me metodën "ear clipping".
// ======================================================================

import RealityKit
import UIKit

/// Builds the 3D town of the simulator from a SimMap at real scale (metres). Everything of one material
/// is merged into a single mesh (MeshBatch / triangle lists) so thousands of OSM shapes stay fast.
enum SimWorld {
    static let roadY: Float = 0.03

    private final class Triangles {
        var positions: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        var indices: [UInt32] = []

        func add(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, normal: SIMD3<Float>) {
            let base = UInt32(positions.count)
            positions += [a, b, c]
            normals += [normal, normal, normal]
            // Both windings, so the face shows from above whatever order the source polygon had.
            indices += [base, base + 1, base + 2, base, base + 2, base + 1]
        }

        func quad(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>, normal: SIMD3<Float>) {
            add(a, b, c, normal: normal)
            add(a, c, d, normal: normal)
        }

        func entity(_ material: Material, name: String) -> ModelEntity? {
            guard !indices.isEmpty else { return nil }
            var descriptor = MeshDescriptor(name: name)
            descriptor.positions = MeshBuffers.Positions(positions)
            descriptor.normals = MeshBuffers.Normals(normals)
            descriptor.primitives = .triangles(indices)
            guard let mesh = try? MeshResource.generate(from: [descriptor]) else { return nil }
            let entity = ModelEntity(mesh: mesh, materials: [material])
            entity.name = name
            return entity
        }
    }

    private static func mat(_ color: UIColor, rough: Float = 0.9) -> SimpleMaterial {
        SimpleMaterial(color: color, roughness: .float(rough), isMetallic: false)
    }

    /// Route of a mission: green chevrons on the lane every 6 m and a chequered finish line.
    static func makeRoute(for mission: SimMission) -> Entity {
        let holder = Entity()
        holder.name = "SimRoute"
        guard mission.route.count > 1 else { return holder }
        let arrows = Triangles(), white = Triangles(), black = Triangles()
        let y = roadY + 0.03
        func v(_ p: SIMD2<Float>) -> SIMD3<Float> { SIMD3<Float>(p.x, y, p.y) }
        var s: Float = 8
        while s < mission.total - 4 {
            let (p, t) = mission.pose(at: s)
            let r = SIMD2<Float>(-t.y, t.x)
            let tip = p + t * 0.7
            let left = p - r * 0.75 - t * 0.2
            let right = p + r * 0.75 - t * 0.2
            let back = t * 0.4
            arrows.quad(v(left), v(tip), v(tip - back), v(left - back), normal: [0, 1, 0])
            arrows.quad(v(tip), v(right), v(right - back), v(tip - back), normal: [0, 1, 0])
            s += 6
        }
        // Finish: two rows of squares across the lane, alternating colours.
        let (end, t) = mission.pose(at: mission.total)
        let r = SIMD2<Float>(-t.y, t.x)
        let cell: Float = 0.55
        for row in 0..<2 {
            for column in -3..<3 {
                let a = end + r * (Float(column) * cell) + t * (Float(row) * cell)
                let quad = (v(a), v(a + r * cell), v(a + r * cell + t * cell), v(a + t * cell))
                let target = (row + column) % 2 == 0 ? white : black
                target.quad(quad.0, quad.1, quad.2, quad.3, normal: [0, 1, 0])
            }
        }
        if let e = arrows.entity(UnlitMaterial(color: UIColor(red: 0.23, green: 0.82, blue: 0.66, alpha: 1)), name: "RouteArrows") { holder.addChild(e) }
        if let e = white.entity(UnlitMaterial(color: .white), name: "FinishWhite") { holder.addChild(e) }
        if let e = black.entity(UnlitMaterial(color: UIColor(white: 0.05, alpha: 1)), name: "FinishBlack") { holder.addChild(e) }
        return holder
    }

    static func make(from map: SimMap) -> Entity {
        let world = Entity()
        world.name = "SimWorld"

        // Ground.
        let ground = Triangles()
        let g: Float = 1500
        ground.quad([-g, 0, -g], [g, 0, -g], [g, 0, g], [-g, 0, g], normal: [0, 1, 0])
        if let e = ground.entity(mat(UIColor(red: 0.55, green: 0.56, blue: 0.48, alpha: 1)), name: "Ground") { world.addChild(e) }

        // Sea and beach polygons (slightly above the ground so they cover it).
        let sea = Triangles(), sand = Triangles()
        for ring in map.sea { fill(ring.map(SimMap.point), y: 0.012, into: sea) }
        for ring in map.beach { fill(ring.map(SimMap.point), y: 0.008, into: sand) }
        if let e = sea.entity(SimpleMaterial(color: UIColor(red: 0.10, green: 0.42, blue: 0.62, alpha: 1), roughness: .float(0.15), isMetallic: false), name: "Sea") { world.addChild(e) }
        if let e = sand.entity(mat(UIColor(red: 0.86, green: 0.78, blue: 0.60, alpha: 1)), name: "Beach") { world.addChild(e) }

        // Roads, centre lines, kerbs.
        let asphalt = Triangles(), paint = Triangles(), kerb = Triangles()
        for (index, road) in map.roads.enumerated() {
            let pts = road.points
            guard pts.count >= 2 else { continue }
            let y = roadY + Float(index % 7) * 0.0015   // tiny offsets: overlapping roads never flicker
            strip(pts, halfWidth: road.width / 2, y: y, into: asphalt)
            strip(pts, halfWidth: road.width / 2 + 0.35, y: y - 0.005, into: kerb)
            if !road.oneway && road.width >= 5.5 {
                dashes(pts, y: y + 0.004, into: paint)
            }
        }
        if let e = kerb.entity(mat(UIColor(white: 0.62, alpha: 1)), name: "Kerbs") { world.addChild(e) }
        if let e = asphalt.entity(mat(UIColor(red: 0.20, green: 0.21, blue: 0.23, alpha: 1), rough: 0.95), name: "Roads") { world.addChild(e) }
        if let e = paint.entity(UnlitMaterial(color: UIColor(white: 0.92, alpha: 1)), name: "Markings") { world.addChild(e) }

        // Zebra crossings across the nearest road.
        let zebra = Triangles()
        for c in map.crossings {
            let p = SimMap.point(c)
            guard let hit = map.nearestRoad(to: p), hit.distance < 6 else { continue }
            let width = map.roads[hit.road].width
            let dir = hit.direction
            let across = SIMD2<Float>(-dir.y, dir.x)
            var offset: Float = -width / 2 + 0.3
            while offset < width / 2 - 0.3 {
                let centre = p + across * offset
                let a = centre - dir * 1.6 - across * 0.25, b = centre + dir * 1.6 - across * 0.25
                let c2 = centre + dir * 1.6 + across * 0.25, d = centre - dir * 1.6 + across * 0.25
                let y = roadY + 0.015
                zebra.quad([a.x, y, a.y], [b.x, y, b.y], [c2.x, y, c2.y], [d.x, y, d.y], normal: [0, 1, 0])
                offset += 1.0
            }
        }
        if let e = zebra.entity(UnlitMaterial(color: UIColor(white: 0.95, alpha: 1)), name: "Crossings") { world.addChild(e) }

        // Buildings: Ulcinj-like white and cream walls, terracotta roofs.
        let wallColors = [UIColor(white: 0.93, alpha: 1), UIColor(red: 0.93, green: 0.88, blue: 0.78, alpha: 1),
                          UIColor(red: 0.86, green: 0.80, blue: 0.70, alpha: 1)]
        let walls = wallColors.map { _ in Triangles() }
        let roofs = Triangles(), flatRoofs = Triangles()
        for (index, building) in map.buildings.enumerated() {
            var pts = building.points
            if pts.count > 2, pts.first == pts.last { pts.removeLast() }
            guard pts.count >= 3 else { continue }
            let h = max(3, building.h)
            let wall = walls[index % walls.count]
            for i in 0..<pts.count {
                let a = pts[i], b = pts[(i + 1) % pts.count]
                let edge = b - a
                guard simd_length(edge) > 0.05 else { continue }
                let n = simd_normalize(SIMD2<Float>(edge.y, -edge.x))
                wall.quad([a.x, 0, a.y], [b.x, 0, b.y], [b.x, h, b.y], [a.x, h, a.y], normal: [n.x, 0, n.y])
            }
            fill(pts, y: h, into: index % 3 == 0 ? flatRoofs : roofs)
        }
        for (i, wall) in walls.enumerated() {
            if let e = wall.entity(mat(wallColors[i]), name: "Walls\(i)") { world.addChild(e) }
        }
        if let e = roofs.entity(mat(UIColor(red: 0.70, green: 0.33, blue: 0.22, alpha: 1)), name: "Roofs") { world.addChild(e) }
        if let e = flatRoofs.entity(mat(UIColor(white: 0.55, alpha: 1)), name: "FlatRoofs") { world.addChild(e) }

        // Signs and traffic lights at real size (the tabletop signs scaled up 25 times).
        for s in map.stops { addSign(RoadSigns.makeStop(), at: SimMap.point(s), map: map, to: world) }
        for s in map.giveways { addSign(RoadSigns.makeGiveWay(), at: SimMap.point(s), map: map, to: world) }
        for (index, s) in map.signals.enumerated() {
            let light = makeTrafficLight()
            light.name = "SimSignal_\(index)"
            place(light, at: SimMap.point(s), map: map, to: world)
        }

        // Trees: trunks and crowns merged per material.
        let trunks = MeshBatch(), palms = MeshBatch(), pines = MeshBatch(), rounds = MeshBatch()
        for tree in map.trees ?? [] {
            let x = tree[0], z = tree[1], kind = tree.count > 2 ? Int(tree[2]) : 2
            func at(_ y: Float) -> float4x4 {
                var m = matrix_identity_float4x4
                m.columns.3 = SIMD4<Float>(x, y, z, 1)
                return m
            }
            switch kind {
            case 0:   // palm: tall thin trunk, flat wide crown
                trunks.addBox(size: [0.35, 7, 0.35], transform: at(3.5))
                for k in 0..<4 {
                    var m = float4x4(simd_quatf(angle: Float(k) * .pi / 4, axis: [0, 1, 0]))
                    m.columns.3 = SIMD4<Float>(x, 7.1, z, 1)
                    palms.addBox(size: [5.2, 0.25, 0.9], transform: m)
                }
            case 1:   // pine: stacked narrowing boxes
                trunks.addBox(size: [0.4, 3, 0.4], transform: at(1.5))
                for (i, size) in [Float(3.6), 2.7, 1.8].enumerated() {
                    pines.addBox(size: [size, 1.6, size], transform: at(3.2 + Float(i) * 1.4))
                }
            default:  // round tree
                trunks.addBox(size: [0.4, 2.6, 0.4], transform: at(1.3))
                rounds.addBox(size: [3.4, 3.0, 3.4], transform: at(4.0))
                rounds.addBox(size: [2.4, 1.2, 2.4], transform: at(5.9))
            }
        }
        if let e = trunks.makeEntity(material: mat(UIColor(red: 0.42, green: 0.30, blue: 0.20, alpha: 1))) { world.addChild(e) }
        if let e = palms.makeEntity(material: mat(UIColor(red: 0.25, green: 0.55, blue: 0.22, alpha: 1))) { world.addChild(e) }
        if let e = pines.makeEntity(material: mat(UIColor(red: 0.12, green: 0.36, blue: 0.20, alpha: 1))) { world.addChild(e) }
        if let e = rounds.makeEntity(material: mat(UIColor(red: 0.30, green: 0.52, blue: 0.24, alpha: 1))) { world.addChild(e) }

        // Old-town stone walls with battlements.
        let stone = MeshBatch()
        for wall in map.walls ?? [] {
            let pts = wall.map(SimMap.point)
            guard pts.count >= 2 else { continue }
            for i in 0..<(pts.count - 1) {
                let a = pts[i], b = pts[i + 1]
                let len = simd_distance(a, b)
                guard len > 0.1 else { continue }
                let dir = (b - a) / len
                var m = float4x4(IntersectionScene.orientation(heading: dir))
                let mid = (a + b) / 2
                m.columns.3 = SIMD4<Float>(mid.x, 2.5, mid.y, 1)
                stone.addBox(size: [1.6, 5, len + 1.6], transform: m)
                var s: Float = 1
                while s < len - 1 {
                    let p = a + dir * s
                    var t = float4x4(IntersectionScene.orientation(heading: dir))
                    t.columns.3 = SIMD4<Float>(p.x, 5.5, p.y, 1)
                    stone.addBox(size: [1.6, 1, 1.2], transform: t)
                    s += 2.4
                }
            }
        }
        if let e = stone.makeEntity(material: mat(UIColor(red: 0.74, green: 0.66, blue: 0.52, alpha: 1))) { world.addChild(e) }

        // Speed-limit signs.
        for sign in map.speedSigns ?? [] where sign.count >= 4 {
            let entity = makeSpeedSign(Int(sign[2]))
            entity.position = [sign[0], 0, sign[1]]
            // Face the drivers who travel with heading sign[3] (0 = north, clockwise).
            entity.orientation = IntersectionScene.orientation(heading: SIMD2<Float>(-sin(sign[3]), cos(sign[3])))
            world.addChild(entity)
        }

        // Sun.
        let sun = DirectionalLight()
        sun.light.intensity = 3200
        sun.shadow = DirectionalLightComponent.Shadow(maximumDistance: 60, depthBias: 2)
        sun.orientation = simd_quatf(angle: -0.9, axis: [1, 0, 0]) * simd_quatf(angle: 0.6, axis: [0, 1, 0])
        world.addChild(sun)
        return world
    }

    // MARK: - Geometry helpers

    /// Road surface along a polyline with mitred corners.
    private static func strip(_ pts: [SIMD2<Float>], halfWidth: Float, y: Float, into tris: Triangles) {
        var left: [SIMD2<Float>] = [], right: [SIMD2<Float>] = []
        for i in 0..<pts.count {
            let prev = pts[max(i - 1, 0)], next = pts[min(i + 1, pts.count - 1)]
            var dir = next - prev
            if simd_length(dir) < 0.001 { dir = [1, 0] }
            dir = simd_normalize(dir)
            let side = SIMD2<Float>(-dir.y, dir.x)
            var scale: Float = 1
            if i > 0 && i < pts.count - 1 {
                let d1 = simd_normalize(pts[i] - pts[i - 1]), d2 = simd_normalize(pts[i + 1] - pts[i])
                let cosHalf = sqrt(max(0.2, (1 + simd_dot(d1, d2)) / 2))
                scale = min(1 / cosHalf, 2.2)
            }
            right.append(pts[i] + side * halfWidth * scale)
            left.append(pts[i] - side * halfWidth * scale)
        }
        for i in 0..<(pts.count - 1) {
            tris.quad([left[i].x, y, left[i].y], [left[i + 1].x, y, left[i + 1].y],
                      [right[i + 1].x, y, right[i + 1].y], [right[i].x, y, right[i].y], normal: [0, 1, 0])
        }
    }

    /// Dashed centre line: 3 m paint, 6 m gap.
    private static func dashes(_ pts: [SIMD2<Float>], y: Float, into tris: Triangles) {
        var carry: Float = 0
        for i in 0..<(pts.count - 1) {
            let a = pts[i], b = pts[i + 1]
            let len = simd_distance(a, b)
            guard len > 0.01 else { continue }
            let dir = (b - a) / len
            let side = SIMD2<Float>(-dir.y, dir.x) * 0.06
            var s = carry
            while s < len {
                let e = min(s + 3, len)
                let p = a + dir * s, q = a + dir * e
                tris.quad([p.x - side.x, y, p.y - side.y], [q.x - side.x, y, q.y - side.y],
                          [q.x + side.x, y, q.y + side.y], [p.x + side.x, y, p.y + side.y], normal: [0, 1, 0])
                s += 9
            }
            carry = s - len
        }
    }

    /// Fills a simple polygon (convex or concave) with ear clipping.
    // SHPJEGIM: "ear clipping": pret nga poligoni një trekëndësh "vesh" në një kohë, deri sa të mbetet asgjë.
    private static func fill(_ ring: [SIMD2<Float>], y: Float, into tris: Triangles) {
        var pts = ring
        if pts.count > 2, pts.first == pts.last { pts.removeLast() }
        guard pts.count >= 3 else { return }
        var area: Float = 0
        for i in 0..<pts.count {
            let a = pts[i], b = pts[(i + 1) % pts.count]
            area += a.x * b.y - b.x * a.y
        }
        if area < 0 { pts.reverse() }
        func cross(_ o: SIMD2<Float>, _ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Float {
            (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x)
        }
        var guardCount = 0
        while pts.count > 3 && guardCount < 10_000 {
            guardCount += 1
            var clipped = false
            for i in 0..<pts.count {
                let a = pts[(i + pts.count - 1) % pts.count], b = pts[i], c = pts[(i + 1) % pts.count]
                guard cross(a, b, c) > 0 else { continue }
                var inside = false
                for p in pts where p != a && p != b && p != c {
                    if cross(a, b, p) >= 0 && cross(b, c, p) >= 0 && cross(c, a, p) >= 0 { inside = true; break }
                }
                if inside { continue }
                tris.add([a.x, y, a.y], [b.x, y, b.y], [c.x, y, c.y], normal: [0, 1, 0])
                pts.remove(at: i)
                clipped = true
                break
            }
            if !clipped { break }
        }
        if pts.count == 3 {
            tris.add([pts[0].x, y, pts[0].y], [pts[1].x, y, pts[1].y], [pts[2].x, y, pts[2].y], normal: [0, 1, 0])
        }
    }

    /// Puts a sign at the right edge of the nearest road, facing the traffic that drives toward it.
    private static func addSign(_ sign: Entity, at p: SIMD2<Float>, map: SimMap, to world: Entity) {
        sign.scale = SIMD3<Float>(repeating: 25)
        place(sign, at: p, map: map, to: world)
    }

    private static func place(_ entity: Entity, at p: SIMD2<Float>, map: SimMap, to world: Entity) {
        guard let hit = map.nearestRoad(to: p) else {
            entity.position = [p.x, 0, p.y]
            world.addChild(entity)
            return
        }
        let width = map.roads[hit.road].width
        let right = SIMD2<Float>(-hit.direction.y, hit.direction.x)
        let spot = p + right * (width / 2 + 1.2)
        entity.position = [spot.x, 0, spot.y]
        // Face the drivers coming along the road direction (they look along +direction).
        entity.orientation = IntersectionScene.orientation(heading: -hit.direction)
        world.addChild(entity)
    }

    /// Round speed-limit sign (white disc, red ring, black number) on a pole, front toward -Z.
    static func makeSpeedSign(_ kmh: Int) -> Entity {
        let sign = Entity()
        let pole = ModelEntity(mesh: .generateBox(size: [0.08, 2.4, 0.08]), materials: [mat(UIColor(white: 0.6, alpha: 1))])
        pole.position = [0, 1.2, 0]
        sign.addChild(pole)
        let ring = ModelEntity(mesh: .generateSphere(radius: 0.42), materials: [UnlitMaterial(color: UIColor(red: 0.85, green: 0.1, blue: 0.1, alpha: 1))])
        ring.scale = [1, 1, 0.06]
        ring.position = [0, 2.7, -0.05]
        sign.addChild(ring)
        let disc = ModelEntity(mesh: .generateSphere(radius: 0.32), materials: [UnlitMaterial(color: .white)])
        disc.scale = [1, 1, 0.06]
        disc.position = [0, 2.7, -0.08]
        sign.addChild(disc)
        let mesh = MeshResource.generateText("\(kmh)", extrusionDepth: 0.01, font: .systemFont(ofSize: 0.3, weight: .heavy))
        let text = ModelEntity(mesh: mesh, materials: [UnlitMaterial(color: .black)])
        text.orientation = simd_quatf(angle: .pi, axis: [0, 1, 0])
        text.position = [mesh.bounds.center.x, 2.7 - mesh.bounds.center.y, -0.11]
        sign.addChild(text)
        return sign
    }

    /// Real-size traffic light: pole and a three-lamp head whose lamps the simulator switches.
    static func makeTrafficLight() -> Entity {
        let light = Entity()
        let pole = ModelEntity(mesh: .generateBox(size: [0.12, 3.2, 0.12]), materials: [mat(UIColor(white: 0.25, alpha: 1))])
        pole.position = [0, 1.6, 0]
        light.addChild(pole)
        let head = ModelEntity(mesh: .generateBox(size: [0.38, 1.0, 0.30]), materials: [mat(UIColor(white: 0.1, alpha: 1))])
        head.position = [0, 3.6, 0]
        light.addChild(head)
        let colors: [(String, UIColor, Float)] = [("Red", .red, 3.92), ("Amber", .orange, 3.6), ("Green", .green, 3.28)]
        for (name, color, y) in colors {
            let lamp = ModelEntity(mesh: .generateSphere(radius: 0.12), materials: [UnlitMaterial(color: color)])
            lamp.name = name
            lamp.position = [0, y, -0.16]
            light.addChild(lamp)
        }
        return light
    }
}
