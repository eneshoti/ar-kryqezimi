import RealityKit
import UIKit

/// Procedural buildings with a consistent human scale: one scene metre of height is
/// 1/0.044 = 22.7 real metres, a person is 0.08 tall, a door 0.095 tall, a floor 0.105 tall.
/// Because everything is built from boxes in code, nothing can be mis-centred or mis-rotated the way an
/// imported model can, and a person is exactly small enough to walk through the front door.
enum BuildingFactory {
    enum Style { case apartment, shop, house, cafe }

    static let floorHeight: Float = 0.105
    static let doorHeight: Float = 0.092
    static let doorWidth: Float = 0.036

    private static func mat(_ color: UIColor, rough: Float = 0.85, metal: Bool = false) -> SimpleMaterial {
        SimpleMaterial(color: color, roughness: .float(rough), isMetallic: metal)
    }

    /// Identical boxes (all windows, frames, bars) share one mesh instead of hundreds of copies.
    private static var meshCache: [SIMD3<Float>: MeshResource] = [:]
    static func boxMesh(_ size: SIMD3<Float>) -> MeshResource {
        let key = (size * 10000).rounded(.toNearestOrAwayFromZero) / 10000
        if let mesh = meshCache[key] { return mesh }
        let mesh = MeshResource.generateBox(size: key)
        meshCache[key] = mesh
        return mesh
    }

    private static func box(_ size: SIMD3<Float>, _ position: SIMD3<Float>, _ material: SimpleMaterial, to parent: Entity) {
        let entity = ModelEntity(mesh: boxMesh(size), materials: [material])
        entity.position = position
        parent.addChild(entity)
    }

    /// `doorNormal` is the horizontal direction the front door faces, (±1, 0) or (0, ±1).
    /// The result stands on y = 0, centred on X/Z, and is named "Building_<style>" so it is never mirrored per frame.
    static func make(style: Style, width: Float, depth: Float, floors: Int, wall: UIColor,
                     trim: UIColor, accent: UIColor, doorNormal: SIMD2<Float>) -> Entity {
        let root = Entity()
        root.name = "Building_\(style)"
        let height = Float(floors) * floorHeight
        let wallMat = mat(wall)
        let trimMat = mat(trim, rough: 0.7)
        let glass = mat(UIColor(red: 0.20, green: 0.32, blue: 0.42, alpha: 1), rough: 0.12, metal: true)
        let frameMat = mat(UIColor(white: 0.93, alpha: 1), rough: 0.6)
        let doorMat = mat(UIColor(red: 0.33, green: 0.20, blue: 0.12, alpha: 1), rough: 0.6)
        let accentMat = mat(accent, rough: 0.55)

        // Plinth, body, floor bands.
        box([width + 0.006, 0.010, depth + 0.006], [0, 0.005, 0], mat(UIColor(white: 0.45, alpha: 1)), to: root)
        box([width, height, depth], [0, height / 2 + 0.005, 0], wallMat, to: root)
        for floor in 1..<max(floors, 1) {
            let y = 0.005 + Float(floor) * floorHeight
            box([width + 0.004, 0.003, depth + 0.004], [0, y, 0], trimMat, to: root)
        }

        // Roof: slab, parapet (or gable for houses), a chimney or air-conditioning unit.
        let roofY = 0.005 + height
        if style == .house {
            let pitch: Float = 0.45
            let run = depth / 2 + 0.008
            let slope = run / cos(pitch)
            for side: Float in [-1, 1] {
                let slab = ModelEntity(mesh: boxMesh([width + 0.012, 0.004, slope]),
                                       materials: [mat(UIColor(red: 0.48, green: 0.22, blue: 0.16, alpha: 1))])
                slab.orientation = simd_quatf(angle: side * pitch, axis: [1, 0, 0])
                slab.position = [0, roofY + sin(pitch) * slope / 2, side * run / 2]
                root.addChild(slab)
            }
            box([0.012, 0.026, 0.012], [width * 0.25, roofY + 0.05, 0], mat(UIColor(white: 0.35, alpha: 1)), to: root)
        } else {
            box([width + 0.006, 0.006, depth + 0.006], [0, roofY + 0.003, 0], mat(UIColor(white: 0.30, alpha: 1)), to: root)
            let parapet = mat(UIColor(white: 0.62, alpha: 1))
            box([width + 0.006, 0.010, 0.004], [0, roofY + 0.011, depth / 2 + 0.001], parapet, to: root)
            box([width + 0.006, 0.010, 0.004], [0, roofY + 0.011, -depth / 2 - 0.001], parapet, to: root)
            box([0.004, 0.010, depth + 0.006], [width / 2 + 0.001, roofY + 0.011, 0], parapet, to: root)
            box([0.004, 0.010, depth + 0.006], [-width / 2 - 0.001, roofY + 0.011, 0], parapet, to: root)
            box([0.028, 0.016, 0.020], [-width * 0.2, roofY + 0.014, depth * 0.15], mat(UIColor(white: 0.72, alpha: 1)), to: root)
        }

        // Windows and the door, side by side on all four faces.
        let faces: [(normal: SIMD2<Float>, span: Float)] = [
            ([0, 1], width), ([0, -1], width), ([1, 0], depth), ([-1, 0], depth)
        ]
        for face in faces {
            let isDoorFace = (face.normal == doorNormal)
            let count = max(2, Int((face.span / 0.062).rounded()))
            let spacing = face.span / Float(count)
            for floor in 0..<floors {
                let baseY = 0.005 + Float(floor) * floorHeight
                for index in 0..<count {
                    let along = -face.span / 2 + spacing * (Float(index) + 0.5)
                    if isDoorFace && floor == 0 && index == count / 2 { continue }   // door gap
                    if isDoorFace && floor == 0 && index == count / 2 - 1 && count % 2 == 0 { continue }
                    let winY = baseY + floorHeight * 0.52
                    let isShopWindow = (style == .shop || style == .cafe) && floor == 0
                    let w: Float = isShopWindow ? spacing * 0.78 : 0.026
                    let h: Float = isShopWindow ? 0.060 : 0.042
                    place(window: [w, h], frame: frameMat, glass: glass, face: face.normal,
                          along: along, y: winY, halfWidth: width / 2, halfDepth: depth / 2, parent: root)
                }
            }
            if isDoorFace {
                place(door: doorMat, frame: frameMat, accent: accentMat, face: face.normal,
                      halfWidth: width / 2, halfDepth: depth / 2, parent: root)
                if style == .shop || style == .cafe {
                    awning(accent: accentMat, white: frameMat, face: face.normal, span: face.span,
                           halfWidth: width / 2, halfDepth: depth / 2, parent: root)
                }
            }
            // Balconies on the upper floors of apartment blocks.
            if style == .apartment && face.normal == doorNormal && floors > 1 {
                for floor in 1..<floors {
                    let y = 0.005 + Float(floor) * floorHeight + 0.003
                    let offset = SIMD3<Float>(face.normal.x * (width / 2 + 0.008), y, face.normal.y * (depth / 2 + 0.008))
                    let size: SIMD3<Float> = face.normal.x != 0 ? [0.016, 0.003, face.span * 0.6] : [face.span * 0.6, 0.003, 0.016]
                    box(size, offset, trimMat, to: root)
                    let rail: SIMD3<Float> = face.normal.x != 0 ? [0.002, 0.016, face.span * 0.6] : [face.span * 0.6, 0.016, 0.002]
                    box(rail, offset + [face.normal.x * 0.007, 0.0095, face.normal.y * 0.007], accentMat, to: root)
                }
            }
        }
        return root
    }

    /// World offset of a point on a face: `along` runs along the face, `out` pushes outward from the wall.
    private static func facePoint(face: SIMD2<Float>, along: Float, y: Float, out: Float,
                                  halfWidth: Float, halfDepth: Float) -> SIMD3<Float> {
        if face.x != 0 {
            return [face.x * (halfWidth + out), y, along]
        }
        return [along, y, face.y * (halfDepth + out)]
    }

    private static func place(window size: SIMD2<Float>, frame: SimpleMaterial, glass: SimpleMaterial, face: SIMD2<Float>,
                              along: Float, y: Float, halfWidth: Float, halfDepth: Float, parent: Entity) {
        let outer = Entity()
        outer.position = facePoint(face: face, along: along, y: y, out: 0.0008, halfWidth: halfWidth, halfDepth: halfDepth)
        let frameBox = ModelEntity(mesh: boxMesh([size.x + 0.006, size.y + 0.006, 0.0016]), materials: [frame])
        let glassBox = ModelEntity(mesh: boxMesh([size.x, size.y, 0.0022]), materials: [glass])
        glassBox.position = [0, 0, 0.0006]
        let bar = ModelEntity(mesh: boxMesh([0.0016, size.y, 0.0026]), materials: [frame])
        bar.position = [0, 0, 0.0008]
        outer.addChild(frameBox)
        outer.addChild(glassBox)
        outer.addChild(bar)
        // The window's local +Z must point out of the wall.
        outer.orientation = simd_quatf(angle: atan2(face.x, face.y), axis: [0, 1, 0])
        parent.addChild(outer)
    }

    private static func place(door: SimpleMaterial, frame: SimpleMaterial, accent: SimpleMaterial, face: SIMD2<Float>,
                              halfWidth: Float, halfDepth: Float, parent: Entity) {
        let holder = Entity()
        holder.position = facePoint(face: face, along: 0, y: 0.005, out: 0.001, halfWidth: halfWidth, halfDepth: halfDepth)
        holder.orientation = simd_quatf(angle: atan2(face.x, face.y), axis: [0, 1, 0])
        let frameBox = ModelEntity(mesh: boxMesh([doorWidth + 0.008, doorHeight + 0.004, 0.0018]), materials: [frame])
        frameBox.position = [0, (doorHeight + 0.004) / 2, 0]
        let leaf = ModelEntity(mesh: boxMesh([doorWidth, doorHeight, 0.003]), materials: [door])
        leaf.position = [0, doorHeight / 2, 0.0008]
        let handle = ModelEntity(mesh: boxMesh([0.003, 0.003, 0.004]),
                                 materials: [SimpleMaterial(color: UIColor(white: 0.85, alpha: 1), roughness: 0.2, isMetallic: true)])
        handle.position = [doorWidth * 0.32, doorHeight * 0.48, 0.002]
        let canopy = ModelEntity(mesh: boxMesh([doorWidth + 0.026, 0.004, 0.020]), materials: [accent])
        canopy.position = [0, doorHeight + 0.012, 0.010]
        let step = ModelEntity(mesh: boxMesh([doorWidth + 0.014, 0.004, 0.014]),
                               materials: [SimpleMaterial(color: UIColor(white: 0.55, alpha: 1), roughness: 0.9, isMetallic: false)])
        step.position = [0, 0.002, 0.007]
        for child in [frameBox, leaf, handle, canopy, step] { holder.addChild(child) }
        parent.addChild(holder)
    }

    private static func awning(accent: SimpleMaterial, white: SimpleMaterial, face: SIMD2<Float>, span: Float,
                               halfWidth: Float, halfDepth: Float, parent: Entity) {
        let holder = Entity()
        holder.position = facePoint(face: face, along: 0, y: 0.005 + doorHeight + 0.020, out: 0.010,
                                    halfWidth: halfWidth, halfDepth: halfDepth)
        holder.orientation = simd_quatf(angle: atan2(face.x, face.y), axis: [0, 1, 0])
        let stripes = 9
        let stripeWidth = (span * 0.92) / Float(stripes)
        for index in 0..<stripes {
            let stripe = ModelEntity(mesh: boxMesh([stripeWidth, 0.003, 0.022]),
                                     materials: [index % 2 == 0 ? accent : white])
            stripe.position = [-span * 0.46 + stripeWidth * (Float(index) + 0.5), 0, 0]
            stripe.orientation = simd_quatf(angle: -0.25, axis: [1, 0, 0])
            holder.addChild(stripe)
        }
        parent.addChild(holder)
    }
}
