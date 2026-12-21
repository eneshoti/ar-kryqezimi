// ======================================================================
// RoadSigns.swift
// Shenjat e trafikut të krijuara me kod: STOP (tetëkëndësh), rrugë me përparësi (romb),
// jep përparësi (trekëndësh), teksti në asfalt dhe "dhëmbët e peshkaqenit" (vija e lëshimit të përparësisë).
// ======================================================================

import RealityKit
import UIKit

/// Road signs built from plain geometry (no image files), so their shape and colours are exact.
/// Every sign entity has its FRONT toward -Z, like vehicles; `orientation(heading:)` turns it.
enum RoadSigns {
    private static func material(_ color: UIColor, roughness: Float = 0.5) -> SimpleMaterial {
        SimpleMaterial(color: color, roughness: .float(roughness), isMetallic: false)
    }

    private static func pole(height: Float) -> ModelEntity {
        let pole = ModelEntity(mesh: .generateBox(size: [0.0042, height, 0.0042]),
                               materials: [SimpleMaterial(color: UIColor(white: 0.62, alpha: 1), roughness: .float(0.35), isMetallic: true)])
        pole.position = [0, height / 2, 0]
        return pole
    }

    /// Regular octagon with flat sides, built as four overlapping bars (one per pair of flats).
    /// `apothem` is the distance from the centre to a flat side.
    private static func octagon(apothem: Float, thickness: Float, color: UIColor, z: Float) -> Entity {
        let group = Entity()
        let mat = material(color)
        let barHeight = 2 * apothem * tan(Float.pi / 8)
        for index in 0..<4 {
            let bar = ModelEntity(mesh: .generateBox(size: [2 * apothem, barHeight, thickness]), materials: [mat])
            bar.orientation = simd_quatf(angle: Float(index) * Float.pi / 4, axis: [0, 0, 1])
            group.addChild(bar)
        }
        group.position = [0, 0, z]
        return group
    }

    /// Square turned 45 degrees (diamond); `half` is half of the diagonal.
    private static func diamond(half: Float, thickness: Float, color: UIColor, z: Float) -> ModelEntity {
        let side = half * 2 / sqrt(2)
        let plate = ModelEntity(mesh: .generateBox(size: [side, side, thickness]), materials: [material(color)])
        plate.orientation = simd_quatf(angle: Float.pi / 4, axis: [0, 0, 1])
        plate.position = [0, 0, z]
        return plate
    }

    /// Red octagonal STOP sign with white border and white lettering, on a pole.
    static func makeStop() -> Entity {
        let sign = Entity()
        let poleHeight: Float = 0.085
        let apothem: Float = 0.027
        let centreY = poleHeight + apothem * 0.6
        sign.addChild(pole(height: poleHeight + 0.01))

        let face = Entity()
        face.position = [0, centreY, -0.0035]
        // Back plate (grey), white border, red field. Layers are pushed toward the front (-Z).
        face.addChild(octagon(apothem: apothem + 0.0012, thickness: 0.0016,
                              color: UIColor(white: 0.55, alpha: 1), z: 0.0016))
        face.addChild(octagon(apothem: apothem, thickness: 0.0012, color: UIColor(white: 0.97, alpha: 1), z: -0.0002))
        face.addChild(octagon(apothem: apothem * 0.90, thickness: 0.0012,
                              color: UIColor(red: 0.78, green: 0.05, blue: 0.07, alpha: 1), z: -0.0010))

        let mesh = MeshResource.generateText("STOP", extrusionDepth: 0.0008,
                                             font: .systemFont(ofSize: 0.0155, weight: .black))
        let text = ModelEntity(mesh: mesh, materials: [UnlitMaterial(color: .white)])
        let bounds = mesh.bounds
        // Text reads correctly when seen from -Z, so it is turned half a revolution around Y.
        text.orientation = simd_quatf(angle: .pi, axis: [0, 1, 0])
        text.position = [bounds.center.x, -bounds.center.y, -0.0022]
        face.addChild(text)
        sign.addChild(face)
        return sign
    }

    /// Yellow diamond "priority road" sign with white and black borders, on a pole.
    static func makePriority() -> Entity {
        let sign = Entity()
        let poleHeight: Float = 0.085
        let half: Float = 0.036
        sign.addChild(pole(height: poleHeight + 0.01))

        let face = Entity()
        face.position = [0, poleHeight + half * 0.55, -0.0035]
        face.addChild(diamond(half: half + 0.0015, thickness: 0.0016, color: UIColor(white: 0.55, alpha: 1), z: 0.0016))
        face.addChild(diamond(half: half, thickness: 0.0012, color: UIColor(white: 0.08, alpha: 1), z: -0.0002))
        face.addChild(diamond(half: half * 0.90, thickness: 0.0012, color: UIColor(white: 0.98, alpha: 1), z: -0.0008))
        face.addChild(diamond(half: half * 0.76, thickness: 0.0012,
                              color: UIColor(red: 0.98, green: 0.78, blue: 0.05, alpha: 1), z: -0.0014))
        sign.addChild(face)
        return sign
    }

    // MARK: - Give way (triangle) and road markings

    /// Flat triangle in the XY plane, visible from both sides. `points` are (x, y) corners.
    static func flatTriangle(_ points: [SIMD2<Float>], color: UIColor, z: Float, unlit: Bool = false) -> ModelEntity? {
        var descriptor = MeshDescriptor(name: "triangle")
        let p = points.map { SIMD3<Float>($0.x, $0.y, z) }
        descriptor.positions = MeshBuffers.Positions(p + p)
        descriptor.normals = MeshBuffers.Normals([SIMD3<Float>](repeating: [0, 0, -1], count: 3) + [SIMD3<Float>](repeating: [0, 0, 1], count: 3))
        descriptor.primitives = .triangles([0, 1, 2, 5, 4, 3])
        guard let mesh = try? MeshResource.generate(from: [descriptor]) else { return nil }
        let surface: Material = unlit ? UnlitMaterial(color: color) : RoadSigns.material(color)
        return ModelEntity(mesh: mesh, materials: [surface])
    }

    /// Red-bordered white triangle pointing down: "Give way" (Jep përparësi), on a pole.
    static func makeGiveWay() -> Entity {
        let sign = Entity()
        let poleHeight: Float = 0.082
        sign.addChild(pole(height: poleHeight + 0.01))
        let face = Entity()
        let side: Float = 0.062
        face.position = [0, poleHeight + side * 0.30, -0.0035]
        func corners(_ s: Float) -> [SIMD2<Float>] {
            let h = s * sqrt(3) / 2
            return [[-s / 2, h / 3], [s / 2, h / 3], [0, -2 * h / 3]]
        }
        let layers: [(Float, UIColor, Float)] = [
            (side + 0.004, UIColor(white: 0.55, alpha: 1), 0.0012),
            (side, UIColor(red: 0.80, green: 0.06, blue: 0.08, alpha: 1), -0.0004),
            (side * 0.66, UIColor(white: 0.97, alpha: 1), -0.0012)
        ]
        for (size, color, z) in layers {
            if let triangle = flatTriangle(corners(size), color: color, z: z) { face.addChild(triangle) }
        }
        sign.addChild(face)
        return sign
    }

    /// "STOP" written on the asphalt, elongated along the lane and readable by the driver approaching.
    /// The returned entity lies flat; the letters read toward its local -Z (orient it with the driving direction).
    static func makeRoadText(_ text: String) -> Entity {
        let container = Entity()
        let mesh = MeshResource.generateText(text, extrusionDepth: 0.0002,
                                             font: .systemFont(ofSize: 0.026, weight: .heavy))
        let letters = ModelEntity(mesh: mesh, materials: [UnlitMaterial(color: UIColor(white: 0.93, alpha: 1))])
        let bounds = mesh.bounds
        let holder = Entity()
        letters.position = [-bounds.center.x, -bounds.center.y, 0]
        holder.addChild(letters)
        holder.scale = [1, 1.7, 1]
        // Lie flat: the letters' up (+Y) points along the driving direction (-Z of the container).
        holder.orientation = simd_quatf(angle: -.pi / 2, axis: [1, 0, 0])
        container.addChild(holder)
        return container
    }

    /// Row of triangles across a lane ("shark teeth"), apexes toward the approaching driver.
    /// Built in the container's XZ plane: the row runs along X, the driver comes from +Z.
    static func makeSharkTeeth(width: Float) -> Entity {
        let container = Entity()
        let count = 5
        let tooth = width / Float(count)
        for index in 0..<count {
            let x0 = -width / 2 + tooth * Float(index) + tooth * 0.12
            let x1 = x0 + tooth * 0.76
            if let t = flatTriangle([[x0, 0], [x1, 0], [(x0 + x1) / 2, tooth * 0.95]],
                                    color: UIColor(white: 0.93, alpha: 1), z: 0, unlit: true) {
                t.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])   // +Y (apex) → +Z, toward the driver
                container.addChild(t)
            }
        }
        return container
    }
}
