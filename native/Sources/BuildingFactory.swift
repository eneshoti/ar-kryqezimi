// ======================================================================
// BuildingFactory.swift
// Ndërtesat procedurale (apartament, dyqan, shtëpi, kafe) të krijuara me kuti.
// E RËNDËSISHME: MeshBatch i bashkon të gjitha kutitë me të njëjtin material në NJË mesh.
// Pa këtë, skena kishte rreth 900 entitete dhe aplikacioni rrëzohej nga memoria pas kornizës së parë.
// ======================================================================

import RealityKit
import UIKit

/// Collects many boxes into ONE mesh per material, so a building is ~10 draw calls instead of hundreds
/// of separate entities (which made the first frames allocate memory fast and kill the app).
// SHPJEGIM: mbledh shumë kuti në një mesh të vetëm. 1 entitet me 1000 trekëndësha është shumë më i lehtë
// për telefonin se 100 entitete me 10 trekëndësha secili.
final class MeshBatch {
    private var positions: [SIMD3<Float>] = []
    private var normals: [SIMD3<Float>] = []
    private var indices: [UInt32] = []

    var isEmpty: Bool { indices.isEmpty }

    /// Adds a box of `size` centred at the origin of `transform` (rotation + translation only).
    func addBox(size: SIMD3<Float>, transform: float4x4) {
        let h = size / 2
        let x = SIMD3<Float>(1, 0, 0), y = SIMD3<Float>(0, 1, 0), z = SIMD3<Float>(0, 0, 1)
        // (normal, u, v) with u × v = normal, so the corners below run counter-clockwise seen from outside.
        let faces: [(SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)] = [
            (x, y, z), (-x, z, y), (y, z, x), (-y, x, z), (z, x, y), (-z, y, x)
        ]
        for (n, u, v) in faces {
            let centre = n * simd_dot(simd_abs(n), h)
            let su = u * simd_dot(simd_abs(u), h)
            let sv = v * simd_dot(simd_abs(v), h)
            let corners = [centre - su - sv, centre + su - sv, centre + su + sv, centre - su + sv]
            let base = UInt32(positions.count)
            let worldNormal = simd_normalize(SIMD3<Float>(
                (transform * SIMD4<Float>(n.x, n.y, n.z, 0)).x,
                (transform * SIMD4<Float>(n.x, n.y, n.z, 0)).y,
                (transform * SIMD4<Float>(n.x, n.y, n.z, 0)).z))
            for corner in corners {
                let p = transform * SIMD4<Float>(corner.x, corner.y, corner.z, 1)
                positions.append(SIMD3<Float>(p.x, p.y, p.z))
                normals.append(worldNormal)
            }
            indices += [base, base + 1, base + 2, base, base + 2, base + 3]
        }
    }

    func makeEntity(material: Material) -> ModelEntity? {
        guard !isEmpty else { return nil }
        var descriptor = MeshDescriptor(name: "batch")
        descriptor.positions = MeshBuffers.Positions(positions)
        descriptor.normals = MeshBuffers.Normals(normals)
        descriptor.primitives = .triangles(indices)
        guard let mesh = try? MeshResource.generate(from: [descriptor]) else { return nil }
        return ModelEntity(mesh: mesh, materials: [material])
    }
}

/// Procedural buildings with a consistent human scale: one scene metre of height is
/// 1/0.044 = 22.7 real metres, a person is 0.08 tall, a door 0.092 tall, a floor 0.105 tall.
enum BuildingFactory {
    enum Style { case apartment, shop, house, cafe }

    static let floorHeight: Float = 0.105
    static let doorHeight: Float = 0.092
    static let doorWidth: Float = 0.036

    private static func mat(_ color: UIColor, rough: Float = 0.85, metal: Bool = false) -> SimpleMaterial {
        SimpleMaterial(color: color, roughness: .float(rough), isMetallic: metal)
    }

    private static func move(_ p: SIMD3<Float>, _ q: simd_quatf = simd_quatf(angle: 0, axis: [0, 1, 0])) -> float4x4 {
        var m = float4x4(q)
        m.columns.3 = SIMD4<Float>(p.x, p.y, p.z, 1)
        return m
    }

    /// One batch per material.
    private final class Parts {
        private var order: [String] = []
        private var batches: [String: (SimpleMaterial, MeshBatch)] = [:]

        func add(_ key: String, _ material: @autoclosure () -> SimpleMaterial, size: SIMD3<Float>, at transform: float4x4) {
            if batches[key] == nil {
                batches[key] = (material(), MeshBatch())
                order.append(key)
            }
            batches[key]?.1.addBox(size: size, transform: transform)
        }

        func build(into root: Entity) {
            for key in order {
                guard let pair = batches[key], let entity = pair.1.makeEntity(material: pair.0) else { continue }
                entity.name = "Part_\(key)"
                root.addChild(entity)
            }
        }
    }

    /// `doorNormal` is the horizontal direction the front door faces, (±1, 0) or (0, ±1).
    /// The result stands on y = 0, centred on X/Z.
    static func make(style: Style, width: Float, depth: Float, floors: Int, wall: UIColor,
                     trim: UIColor, accent: UIColor, doorNormal: SIMD2<Float>) -> Entity {
        let root = Entity()
        root.name = "Building_\(style)"
        let parts = Parts()
        let height = Float(floors) * floorHeight

        let wallMat = mat(wall)
        let trimMat = mat(trim, rough: 0.7)
        let glassMat = mat(UIColor(red: 0.20, green: 0.32, blue: 0.42, alpha: 1), rough: 0.15)
        let frameMat = mat(UIColor(white: 0.93, alpha: 1), rough: 0.6)
        let doorMat = mat(UIColor(red: 0.33, green: 0.20, blue: 0.12, alpha: 1), rough: 0.6)
        let accentMat = mat(accent, rough: 0.55)

        // Plinth, body, floor bands.
        parts.add("plinth", mat(UIColor(white: 0.45, alpha: 1)), size: [width + 0.006, 0.010, depth + 0.006], at: move([0, 0.005, 0]))
        parts.add("wall", wallMat, size: [width, height, depth], at: move([0, height / 2 + 0.005, 0]))
        if floors > 1 {
            for floor in 1..<floors {
                let y = 0.005 + Float(floor) * floorHeight
                parts.add("trim", trimMat, size: [width + 0.004, 0.003, depth + 0.004], at: move([0, y, 0]))
            }
        }

        // Roof: gable for houses, flat roof with parapet otherwise.
        let roofY = 0.005 + height
        if style == .house {
            let pitch: Float = 0.45
            let run = depth / 2 + 0.008
            let slope = run / cos(pitch)
            for side: Float in [-1, 1] {
                parts.add("roofTile", mat(UIColor(red: 0.48, green: 0.22, blue: 0.16, alpha: 1)),
                          size: [width + 0.012, 0.004, slope],
                          at: move([0, roofY + sin(pitch) * slope / 2, side * run / 2],
                                   simd_quatf(angle: side * pitch, axis: [1, 0, 0])))
            }
            parts.add("chimney", mat(UIColor(white: 0.35, alpha: 1)), size: [0.012, 0.026, 0.012], at: move([width * 0.25, roofY + 0.05, 0]))
        } else {
            parts.add("roofDark", mat(UIColor(white: 0.30, alpha: 1)), size: [width + 0.006, 0.006, depth + 0.006], at: move([0, roofY + 0.003, 0]))
            let parapet = mat(UIColor(white: 0.62, alpha: 1))
            parts.add("parapet", parapet, size: [width + 0.006, 0.010, 0.004], at: move([0, roofY + 0.011, depth / 2 + 0.001]))
            parts.add("parapet", parapet, size: [width + 0.006, 0.010, 0.004], at: move([0, roofY + 0.011, -depth / 2 - 0.001]))
            parts.add("parapet", parapet, size: [0.004, 0.010, depth + 0.006], at: move([width / 2 + 0.001, roofY + 0.011, 0]))
            parts.add("parapet", parapet, size: [0.004, 0.010, depth + 0.006], at: move([-width / 2 - 0.001, roofY + 0.011, 0]))
            parts.add("roofUnit", mat(UIColor(white: 0.72, alpha: 1)), size: [0.028, 0.016, 0.020], at: move([-width * 0.2, roofY + 0.014, depth * 0.15]))
        }

        // Windows and the door on all four faces.
        let faces: [(normal: SIMD2<Float>, span: Float)] = [
            ([0, 1], width), ([0, -1], width), ([1, 0], depth), ([-1, 0], depth)
        ]
        for face in faces {
            let isDoorFace = (face.normal == doorNormal)
            let facing = simd_quatf(angle: atan2(face.normal.x, face.normal.y), axis: [0, 1, 0])
            let count = max(2, Int((face.span / 0.062).rounded()))
            let spacing = face.span / Float(count)
            for floor in 0..<floors {
                let baseY = 0.005 + Float(floor) * floorHeight
                for index in 0..<count {
                    if isDoorFace && floor == 0 && index == count / 2 { continue }   // door gap
                    if isDoorFace && floor == 0 && count % 2 == 0 && index == count / 2 - 1 { continue }
                    let along = -face.span / 2 + spacing * (Float(index) + 0.5)
                    let isShopWindow = (style == .shop || style == .cafe) && floor == 0
                    let w: Float = isShopWindow ? spacing * 0.78 : 0.026
                    let h: Float = isShopWindow ? 0.060 : 0.042
                    let centre = facePoint(face: face.normal, along: along, y: baseY + floorHeight * 0.52, out: 0.0008,
                                           halfWidth: width / 2, halfDepth: depth / 2)
                    let holder = move(centre, facing)
                    parts.add("frame", frameMat, size: [w + 0.006, h + 0.006, 0.0016], at: holder)
                    parts.add("glass", glassMat, size: [w, h, 0.0022], at: holder * move([0, 0, 0.0006]))
                    parts.add("frame", frameMat, size: [0.0016, h, 0.0026], at: holder * move([0, 0, 0.0008]))
                }
            }

            if isDoorFace {
                let holder = move(facePoint(face: face.normal, along: 0, y: 0.005, out: 0.001,
                                            halfWidth: width / 2, halfDepth: depth / 2), facing)
                parts.add("frame", frameMat, size: [doorWidth + 0.008, doorHeight + 0.004, 0.0018],
                          at: holder * move([0, (doorHeight + 0.004) / 2, 0]))
                parts.add("door", doorMat, size: [doorWidth, doorHeight, 0.003], at: holder * move([0, doorHeight / 2, 0.0008]))
                parts.add("handle", mat(UIColor(white: 0.85, alpha: 1), rough: 0.25), size: [0.003, 0.003, 0.004],
                          at: holder * move([doorWidth * 0.32, doorHeight * 0.48, 0.002]))
                parts.add("accent", accentMat, size: [doorWidth + 0.026, 0.004, 0.020], at: holder * move([0, doorHeight + 0.012, 0.010]))
                parts.add("step", mat(UIColor(white: 0.55, alpha: 1), rough: 0.9), size: [doorWidth + 0.014, 0.004, 0.014],
                          at: holder * move([0, 0.002, 0.007]))

                if style == .shop || style == .cafe {
                    let awning = move(facePoint(face: face.normal, along: 0, y: 0.005 + doorHeight + 0.020, out: 0.010,
                                                halfWidth: width / 2, halfDepth: depth / 2), facing)
                    let stripes = 9
                    let stripeWidth = (face.span * 0.92) / Float(stripes)
                    for index in 0..<stripes {
                        let local = move([-face.span * 0.46 + stripeWidth * (Float(index) + 0.5), 0, 0],
                                         simd_quatf(angle: -0.25, axis: [1, 0, 0]))
                        if index % 2 == 0 {
                            parts.add("accent", accentMat, size: [stripeWidth, 0.003, 0.022], at: awning * local)
                        } else {
                            parts.add("frame", frameMat, size: [stripeWidth, 0.003, 0.022], at: awning * local)
                        }
                    }
                }

                // Balconies on the upper floors of apartment blocks.
                if style == .apartment && floors > 1 {
                    for floor in 1..<floors {
                        let y = 0.005 + Float(floor) * floorHeight + 0.003
                        let offset = SIMD3<Float>(face.normal.x * (width / 2 + 0.008), y, face.normal.y * (depth / 2 + 0.008))
                        let slab: SIMD3<Float> = face.normal.x != 0 ? [0.016, 0.003, face.span * 0.6] : [face.span * 0.6, 0.003, 0.016]
                        parts.add("trim", trimMat, size: slab, at: move(offset))
                        let rail: SIMD3<Float> = face.normal.x != 0 ? [0.002, 0.016, face.span * 0.6] : [face.span * 0.6, 0.016, 0.002]
                        parts.add("accent", accentMat, size: rail,
                                  at: move(offset + SIMD3<Float>(face.normal.x * 0.007, 0.0095, face.normal.y * 0.007)))
                    }
                }
            }
        }

        parts.build(into: root)
        return root
    }

    /// Point on a face: `along` runs along the face, `out` pushes outward from the wall.
    private static func facePoint(face: SIMD2<Float>, along: Float, y: Float, out: Float,
                                  halfWidth: Float, halfDepth: Float) -> SIMD3<Float> {
        if face.x != 0 {
            return [face.x * (halfWidth + out), y, along]
        }
        return [along, y, face.y * (halfDepth + out)]
    }
}
