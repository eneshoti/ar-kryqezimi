// ======================================================================
// SimMap.swift
// Harta e simulatorit, e lexuar nga Resources/Map/ulqin.json (rrugët, ndërtesat, deti, shenjat).
// nearestRoad(to:) gjen rrugën më të afërt dhe sa larg qendrës je: përdoret për rregullat (korsia, dalja nga rruga).
// ======================================================================

import Foundation
import simd

/// Map of the driving simulator in metres: +X east, +Z south (north is -Z), y = 0 is the ground.
/// It is produced from an OpenStreetMap export by tools/osm_to_sim.py and bundled as Map/ulqin.json.
struct SimMap: Decodable {
    struct Road: Decodable {
        let name: String?
        let type: String
        let width: Float
        let oneway: Bool
        let maxspeed: Int?
        let pts: [[Float]]

        var points: [SIMD2<Float>] { pts.map { SIMD2<Float>($0[0], $0[1]) } }
    }

    struct Building: Decodable {
        let h: Float
        let pts: [[Float]]
        var points: [SIMD2<Float>] { pts.map { SIMD2<Float>($0[0], $0[1]) } }
    }

    let name: String
    let roads: [Road]
    let buildings: [Building]
    let stops: [[Float]]
    let giveways: [[Float]]
    let signals: [[Float]]
    let crossings: [[Float]]
    /// Sea polygons (each a closed ring).
    let sea: [[[Float]]]
    /// Beach / sand polygons.
    let beach: [[[Float]]]
    /// Start position and heading (radians, 0 = north, clockwise positive).
    let spawn: [Float]
    /// Trees: [x, z, kind] (kind 0 = palm, 1 = pine, 2 = round tree).
    var trees: [[Float]]? = nil
    /// Speed-limit signs: [x, z, km/h, heading of the traffic that reads it].
    var speedSigns: [[Float]]? = nil
    /// Stone walls (old town): polylines.
    var walls: [[[Float]]]? = nil

    static func point(_ p: [Float]) -> SIMD2<Float> { SIMD2<Float>(p[0], p[1]) }

    static func loadBundled() -> SimMap? {
        guard let url = Bundle.main.url(forResource: "ulqin", withExtension: "json", subdirectory: "Map"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(SimMap.self, from: data)
    }

    // MARK: - Geometry queries used by the rules and the traffic

    struct RoadHit {
        let road: Int
        let segment: Int
        /// Signed distance from the centre line: positive = right of the road's drawing direction.
        let lateral: Float
        let distance: Float
        let direction: SIMD2<Float>
    }

    /// Nearest road centre line to `p`.
    // SHPJEGIM: kalon nëpër çdo segment rruge dhe gjen pikën më të afërt; lateral > 0 do të thotë djathtas vijës.
    func nearestRoad(to p: SIMD2<Float>) -> RoadHit? {
        var best: RoadHit?
        for (r, road) in roads.enumerated() {
            let pts = road.points
            guard pts.count >= 2 else { continue }
            for i in 0..<(pts.count - 1) {
                let a = pts[i], b = pts[i + 1]
                let ab = b - a
                let len2 = simd_length_squared(ab)
                guard len2 > 0.0001 else { continue }
                let t = max(0, min(1, simd_dot(p - a, ab) / len2))
                let closest = a + ab * t
                let d = simd_distance(p, closest)
                if best == nil || d < best!.distance {
                    let dir = ab / sqrt(len2)
                    // Right of direction (x, z) is (-z, x) in this frame (z points south).
                    let right = SIMD2<Float>(-dir.y, dir.x)
                    best = RoadHit(road: r, segment: i, lateral: simd_dot(p - closest, right), distance: d, direction: dir)
                }
            }
        }
        return best
    }

    /// Speed limit (km/h) of a road: the OSM tag, or a default for its type (Montenegro: 50 in towns).
    func limit(of road: Int) -> Int {
        let r = roads[road]
        if let max = r.maxspeed { return max }
        switch r.type {
        case "living_street": return 20
        case "service", "track": return 30
        case "residential", "unclassified", "tertiary", "secondary", "primary": return 50
        default: return 50
        }
    }
}

/// Small road loop used until the real OpenStreetMap export of Ulcinj is bundled.
extension SimMap {
    static let fallback = SimMap(
        name: "Hartë provë",
        roads: [
            Road(name: "Bulevardi", type: "primary", width: 8, oneway: false, maxspeed: 50,
                 pts: [[-200, 0], [0, 0], [200, 0]]),
            Road(name: "Rruga e Kalasë", type: "residential", width: 6, oneway: false, maxspeed: 40,
                 pts: [[0, 0], [0, -150], [-120, -150], [-200, 0]]),
            Road(name: "Rruga e Plazhit", type: "residential", width: 6, oneway: false, maxspeed: 30,
                 pts: [[200, 0], [200, -150], [0, -150]])
        ],
        buildings: [],
        stops: [[0, -6]], giveways: [], signals: [], crossings: [[100, 0]],
        sea: [[[-400, 60], [400, 60], [400, 500], [-400, 500]]], beach: [],
        spawn: [-150, 2, Float.pi / 2])
}
