import RealityKit
import UIKit

/// Static description of one vehicle slot in the intersection.
/// Traffic drives on the RIGHT (Montenegro / Kosovo): a vehicle heading +X uses the +Z lane.
struct VehicleSpec {
    let name: String
    let asset: String
    /// Target length of the 3D model inside the miniature scene (metres).
    let length: Float
    let halfWidth: Float
    /// Horizontal heading (x, z) of the vehicle's front.
    let heading: SIMD2<Float>
    /// Lane coordinate: z for east-west vehicles, x for north-south vehicles.
    let lateral: Float

    /// Waiting position: front bumper just behind the stop line.
    var waitPosition: SIMD3<Float> {
        let back = IntersectionScene.stopLineDistance + 0.012 + length / 2
        if heading.x != 0 {
            return SIMD3<Float>(-heading.x * back, IntersectionScene.groundY, lateral)
        }
        return SIMD3<Float>(lateral, IntersectionScene.groundY, -heading.y * back)
    }

    /// Where the vehicle ends up after driving straight through the junction.
    var exitPosition: SIMD3<Float> {
        let out: Float = 0.46
        if heading.x != 0 {
            return SIMD3<Float>(heading.x * out, IntersectionScene.groundY, lateral)
        }
        return SIMD3<Float>(lateral, IntersectionScene.groundY, heading.y * out)
    }
}

/// Miniature tabletop city intersection. All dimensions are in scene metres (1.0 × 1.0 m footprint).
/// Axes: +X east, +Z south (toward the viewer when the scene faces north), +Y up.
enum IntersectionScene {
    static let groundY: Float = 0.0065
    static let laneOffset: Float = 0.075
    static let stopLineDistance: Float = 0.215
    static let crosswalkDistance: Float = 0.18
    static let mint = UIColor(red: 0.23, green: 0.82, blue: 0.66, alpha: 1)

    static let vehicleSpecs: [VehicleSpec] = [
        VehicleSpec(name: "Vehicle_West", asset: "kiri", length: 0.185, halfWidth: 0.040,
                    heading: [1, 0], lateral: laneOffset),
        VehicleSpec(name: "Vehicle_East", asset: "jeep", length: 0.20, halfWidth: 0.046,
                    heading: [-1, 0], lateral: -laneOffset),
        VehicleSpec(name: "Vehicle_North", asset: "tata", length: 0.23, halfWidth: 0.024,
                    heading: [0, 1], lateral: -laneOffset),
        VehicleSpec(name: "Vehicle_South", asset: "zuk", length: 0.19, halfWidth: 0.046,
                    heading: [0, -1], lateral: laneOffset)
    ]

    static func spec(named name: String) -> VehicleSpec? {
        vehicleSpecs.first { $0.name == name }
    }

    /// Rotation that points an entity's front (-Z) along the horizontal `heading` (x, z).
    static func orientation(heading: SIMD2<Float>) -> simd_quatf {
        simd_quatf(angle: atan2(-heading.x, -heading.y), axis: [0, 1, 0])
    }

    static func make() -> Entity {
        let root = Entity()
        root.name = "ARCityIntersection"

        let basePlate = UIColor(white: 0.10, alpha: 1)
        let asphalt = UIColor(red: 0.17, green: 0.18, blue: 0.20, alpha: 1)
        let pavement = UIColor(red: 0.66, green: 0.67, blue: 0.64, alpha: 1)
        let white = UIColor(white: 0.95, alpha: 1)

        // Dark base plate, one asphalt slab and four raised corner pavements (the curbs).
        addBox(to: root, name: "BasePlate", size: [1.02, 0.010, 1.02], position: [0, -0.005, 0],
               color: basePlate, roughness: 0.8)
        addBox(to: root, name: "Asphalt", size: [1.0, 0.006, 1.0], position: [0, 0.003, 0],
               color: asphalt, roughness: 0.95)
        for sx: Float in [-1, 1] {
            for sz: Float in [-1, 1] {
                addBox(to: root, name: "Pavement", size: [0.31, 0.014, 0.31],
                       position: [sx * 0.305, 0.007, sz * 0.305], color: pavement, roughness: 0.85)
            }
        }

        addRoadMarkings(to: root, color: white)

        // Corner buildings (real USDZ assets; boxes are only a fallback while loading / on failure).
        addBuilding(to: root, name: "CornerBuildingNW", asset: "apartment", position: [-0.33, 0.014, -0.33],
                    wall: UIColor(red: 0.82, green: 0.72, blue: 0.57, alpha: 1), height: 0.15)
        addBuilding(to: root, name: "CornerBuildingNE", asset: "shop", position: [0.33, 0.014, -0.33],
                    wall: UIColor(red: 0.68, green: 0.76, blue: 0.82, alpha: 1), height: 0.12)
        addBuilding(to: root, name: "CornerBuildingSW", asset: "house", position: [-0.33, 0.014, 0.33],
                    wall: UIColor(red: 0.78, green: 0.66, blue: 0.62, alpha: 1), height: 0.13)
        addBuilding(to: root, name: "CornerBuildingSE", asset: "icecream", position: [0.33, 0.014, 0.33],
                    wall: UIColor(red: 0.77, green: 0.78, blue: 0.68, alpha: 1), height: 0.15)

        // Street furniture with a purpose: trees, two street lights and a bench.
        for sx: Float in [-1, 1] {
            for sz: Float in [-1, 1] {
                addTree(to: root, at: [sx * 0.43, 0.014, sz * 0.21])
            }
        }
        addProp(to: root, name: "StreetLight", asset: "streetlight", fit: .height(0.17),
                position: [0.215, 0.014, -0.215], facing: [-1, 1])
        addProp(to: root, name: "StreetLight", asset: "streetlight", fit: .height(0.17),
                position: [-0.215, 0.014, 0.215], facing: [1, -1])
        addProp(to: root, name: "Bench", asset: "bench", fit: .footprint(0.07),
                position: [0.33, 0.014, 0.205], facing: [0, -1])

        // One signal per approach, on the driver's right-hand side, facing oncoming traffic.
        addTrafficSignal(to: root, id: "W", position: [-0.18, 0.014, 0.18], facing: [-1, 0])
        addTrafficSignal(to: root, id: "E", position: [0.18, 0.014, -0.18], facing: [1, 0])
        addTrafficSignal(to: root, id: "N", position: [-0.18, 0.014, -0.18], facing: [0, -1])
        addTrafficSignal(to: root, id: "S", position: [0.18, 0.014, 0.18], facing: [0, 1])

        // STOP sign for the west approach (visible only in the STOP lesson).
        addStopSign(to: root, position: [-0.235, 0.014, 0.185], facing: [-1, 0])

        // Vehicles.
        for spec in vehicleSpecs {
            addVehicle(to: root, spec: spec)
        }

        // Pedestrians crossing the west crosswalk (visible only in the pedestrian lesson).
        addPedestrian(to: root, name: "Pedestrian_A", position: [-0.17, 0.014, -0.19], heading: [0, 1],
                      shirt: UIColor(red: 0.15, green: 0.42, blue: 0.78, alpha: 1))
        addPedestrian(to: root, name: "Pedestrian_B", position: [-0.19, 0.014, 0.19], heading: [0, -1],
                      shirt: UIColor(red: 0.85, green: 0.30, blue: 0.20, alpha: 1))

        addSun(to: root)
        return root
    }

    // MARK: - Lighting

    private static func addSun(to root: Entity) {
        let sun = DirectionalLight()
        sun.name = "Sun"
        sun.light.intensity = 2200
        sun.light.color = UIColor(red: 1.0, green: 0.96, blue: 0.90, alpha: 1)
        sun.shadow = DirectionalLightComponent.Shadow(maximumDistance: 4, depthBias: 2)
        root.addChild(sun)
        sun.look(at: [0, 0, 0], from: [0.45, 0.9, 0.35], relativeTo: root)
    }

    // MARK: - Road markings

    private static func addRoadMarkings(to root: Entity, color: UIColor) {
        let y: Float = 0.0066
        let thin: Float = 0.001

        // Zebra crossings: bars run parallel to the traffic they cross.
        for index in 0..<10 {
            let across = (Float(index) - 4.5) * 0.026
            for side: Float in [-1, 1] {
                // Crossing the east-west road (bars along X, spread along Z).
                addBox(to: root, name: "ZebraEW", size: [0.036, thin, 0.014],
                       position: [side * crosswalkDistance, y, across], color: color)
                // Crossing the north-south road (bars along Z, spread along X).
                addBox(to: root, name: "ZebraNS", size: [0.014, thin, 0.036],
                       position: [across, y, side * crosswalkDistance], color: color)
            }
        }

        // Stop lines span only the approaching (right-hand) lane of each arm.
        let d = stopLineDistance
        addBox(to: root, name: "StopLineW", size: [0.008, thin, 0.15], position: [-d, y, laneOffset * 1.0], color: color)
        addBox(to: root, name: "StopLineE", size: [0.008, thin, 0.15], position: [d, y, -laneOffset], color: color)
        addBox(to: root, name: "StopLineN", size: [0.15, thin, 0.008], position: [-laneOffset, y, -d], color: color)
        addBox(to: root, name: "StopLineS", size: [0.15, thin, 0.008], position: [laneOffset, y, d], color: color)

        // Broken centre lines on the four arms only (never inside the junction).
        for step in 0..<4 {
            let offset = 0.26 + Float(step) * 0.07
            for side: Float in [-1, 1] {
                addBox(to: root, name: "CentreLineEW", size: [0.04, thin, 0.004],
                       position: [side * offset, y, 0], color: color)
                addBox(to: root, name: "CentreLineNS", size: [0.004, thin, 0.04],
                       position: [0, y, side * offset], color: color)
            }
        }
    }

    // MARK: - Buildings, trees and props

    private static func addBuilding(to root: Entity, name: String, asset: String, position: SIMD3<Float>,
                                    wall: UIColor, height: Float) {
        let building = Entity()
        building.name = name
        building.position = position

        let body = Entity()
        body.name = "Body"
        addBox(to: body, name: "Facade", size: [0.17, height, 0.17], position: [0, height / 2, 0], color: wall)
        addBox(to: body, name: "Roof", size: [0.18, 0.010, 0.18], position: [0, height + 0.005, 0],
               color: UIColor(red: 0.27, green: 0.29, blue: 0.31, alpha: 1))
        building.addChild(body)
        root.addChild(building)
        ModelAssetLoader.load(asset, into: body, fit: .footprint(0.18))
    }

    private static func addTree(to root: Entity, at position: SIMD3<Float>) {
        let tree = Entity()
        tree.name = "StreetTree"
        tree.position = position
        let body = Entity()
        body.name = "Body"
        let trunk = ModelEntity(mesh: .generateBox(size: [0.014, 0.05, 0.014]),
                                materials: [SimpleMaterial(color: UIColor(red: 0.34, green: 0.21, blue: 0.12, alpha: 1), isMetallic: false)])
        trunk.position = [0, 0.025, 0]
        body.addChild(trunk)
        let crown = ModelEntity(mesh: .generateSphere(radius: 0.035),
                                materials: [SimpleMaterial(color: UIColor(red: 0.16, green: 0.43, blue: 0.22, alpha: 1), isMetallic: false)])
        crown.position = [0, 0.07, 0]
        body.addChild(crown)
        tree.addChild(body)
        root.addChild(tree)
        ModelAssetLoader.load("tree", into: body, fit: .footprint(0.085))
    }

    private static func addProp(to root: Entity, name: String, asset: String, fit: ModelAssetLoader.Fit,
                                position: SIMD3<Float>, facing: SIMD2<Float>) {
        let prop = Entity()
        prop.name = name
        prop.position = position
        prop.orientation = orientation(heading: facing)
        let body = Entity()
        body.name = "Body"
        // Small neutral fallback so a missing asset leaves a visible, harmless post.
        addBox(to: body, name: "Fallback", size: [0.008, 0.08, 0.008], position: [0, 0.04, 0],
               color: UIColor(white: 0.30, alpha: 1))
        prop.addChild(body)
        root.addChild(prop)
        ModelAssetLoader.load(asset, into: body, fit: fit)
    }

    // MARK: - Traffic control

    /// Pole + signal head. The head sits at the TOP of the pole and its lenses face -Z (rotated by `facing`).
    private static func addTrafficSignal(to root: Entity, id: String, position: SIMD3<Float>, facing: SIMD2<Float>) {
        let signal = Entity()
        signal.name = "TrafficSignal_\(id)"
        signal.position = position
        signal.orientation = orientation(heading: facing)

        let pole = ModelEntity(mesh: .generateBox(size: [0.007, 0.12, 0.007]),
                               materials: [SimpleMaterial(color: UIColor(white: 0.30, alpha: 1), roughness: 0.5, isMetallic: true)])
        pole.position = [0, 0.06, 0]
        signal.addChild(pole)

        let headY: Float = 0.108
        let housing = ModelEntity(mesh: .generateBox(size: [0.024, 0.062, 0.016], cornerRadius: 0.003),
                                  materials: [SimpleMaterial(color: UIColor(white: 0.07, alpha: 1), roughness: 0.6, isMetallic: false)])
        housing.position = [0, headY, 0]
        signal.addChild(housing)

        let lensY: [Float] = [headY + 0.020, headY, headY - 0.020]
        let lensNames = ["SignalRed", "SignalAmber", "SignalGreen"]
        let lensColors = [
            UIColor(red: 1.00, green: 0.10, blue: 0.06, alpha: 1),
            UIColor(red: 1.00, green: 0.68, blue: 0.04, alpha: 1),
            UIColor(red: 0.10, green: 0.90, blue: 0.30, alpha: 1)
        ]
        for index in 0..<3 {
            // Dark "unlit" lens, always visible.
            let off = ModelEntity(mesh: .generateSphere(radius: 0.0062),
                                  materials: [SimpleMaterial(color: UIColor(white: 0.16, alpha: 1), roughness: 0.4, isMetallic: false)])
            off.name = "SignalOff"
            off.position = [0, lensY[index], -0.0085]
            signal.addChild(off)

            // Bright lens, toggled by the scenario.
            let lens = ModelEntity(mesh: .generateSphere(radius: 0.0068),
                                   materials: [UnlitMaterial(color: lensColors[index])])
            lens.name = lensNames[index]
            lens.position = [0, lensY[index], -0.0090]
            lens.isEnabled = false
            signal.addChild(lens)
        }
        root.addChild(signal)
    }

    private static func addStopSign(to root: Entity, position: SIMD3<Float>, facing: SIMD2<Float>) {
        let sign = Entity()
        sign.name = "StopSign"
        sign.position = position
        sign.orientation = orientation(heading: facing)

        let body = Entity()
        body.name = "Body"
        let pole = ModelEntity(mesh: .generateBox(size: [0.006, 0.09, 0.006]),
                               materials: [SimpleMaterial(color: UIColor(white: 0.30, alpha: 1), roughness: 0.5, isMetallic: true)])
        pole.position = [0, 0.045, 0]
        body.addChild(pole)
        let face = ModelEntity(mesh: .generateBox(size: [0.045, 0.045, 0.004]),
                               materials: [SimpleMaterial(color: UIColor(red: 0.80, green: 0.04, blue: 0.04, alpha: 1), roughness: 0.4, isMetallic: false)])
        face.position = [0, 0.095, 0]
        body.addChild(face)
        sign.addChild(body)
        root.addChild(sign)
        ModelAssetLoader.load("stopsign", into: body, fit: .height(0.115))
    }

    // MARK: - Vehicles and people

    private static func addVehicle(to root: Entity, spec: VehicleSpec) {
        let vehicle = Entity()
        vehicle.name = spec.name
        vehicle.position = spec.waitPosition
        vehicle.orientation = orientation(heading: spec.heading)

        let body = makeCar(color: fallbackColor(for: spec.name))
        body.name = "Body"
        vehicle.addChild(body)

        // Selection frame shown while the learner may tap this vehicle.
        let ring = makeRing(width: 0.13, length: spec.length + 0.04)
        ring.name = "TapRing"
        ring.position = [0, 0.0012, 0]
        ring.isEnabled = false
        vehicle.addChild(ring)

        // Blinking turn signal on the left side (used by the left-turn lesson).
        let blinker = Entity()
        blinker.name = "Blinker"
        blinker.isEnabled = false
        for z: Float in [-spec.length / 2 + 0.012, spec.length / 2 - 0.012] {
            let lamp = ModelEntity(mesh: .generateSphere(radius: 0.0075),
                                   materials: [UnlitMaterial(color: UIColor(red: 1.0, green: 0.62, blue: 0.05, alpha: 1))])
            lamp.position = [-spec.halfWidth - 0.002, 0.032, z]
            blinker.addChild(lamp)
        }
        vehicle.addChild(blinker)

        // Generous invisible touch target: the models are tiny on a phone screen.
        let touchBox = ShapeResource.generateBox(size: [0.13, 0.09, spec.length + 0.04])
            .offsetBy(translation: [0, 0.045, 0])
        vehicle.components.set(CollisionComponent(shapes: [touchBox]))

        root.addChild(vehicle)
        ModelAssetLoader.load(spec.asset, into: body, fit: .length(spec.length))
    }

    /// Four thin bars forming a rectangular frame lying flat on the road.
    static func makeRing(width: Float, length: Float) -> Entity {
        let ring = Entity()
        let thickness: Float = 0.004
        let material = UnlitMaterial(color: mint)
        let bars: [(SIMD3<Float>, SIMD3<Float>)] = [
            (SIMD3<Float>(width, 0.0016, thickness), SIMD3<Float>(0, 0, length / 2)),
            (SIMD3<Float>(width, 0.0016, thickness), SIMD3<Float>(0, 0, -length / 2)),
            (SIMD3<Float>(thickness, 0.0016, length), SIMD3<Float>(width / 2, 0, 0)),
            (SIMD3<Float>(thickness, 0.0016, length), SIMD3<Float>(-width / 2, 0, 0))
        ]
        for (size, position) in bars {
            let bar = ModelEntity(mesh: .generateBox(size: size), materials: [material])
            bar.position = position
            ring.addChild(bar)
        }
        return ring
    }

    /// Numbered badge that floats above an entity once the learner has chosen it.
    /// Its +Z face carries the number; the AR coordinator keeps that face turned to the camera.
    static func makeBadge(number: Int) -> Entity {
        let badge = Entity()
        badge.name = "Badge"
        let disc = ModelEntity(mesh: .generateSphere(radius: 0.017), materials: [UnlitMaterial(color: mint)])
        disc.scale = [1, 1, 0.4]
        badge.addChild(disc)
        let textMesh = MeshResource.generateText("\(number)", extrusionDepth: 0.002,
                                                 font: .systemFont(ofSize: 0.022, weight: .heavy))
        let text = ModelEntity(mesh: textMesh, materials: [UnlitMaterial(color: UIColor(white: 0.05, alpha: 1))])
        let bounds = textMesh.bounds
        text.position = [-bounds.center.x, -bounds.center.y, 0.0072]
        badge.addChild(text)
        return badge
    }

    private static func fallbackColor(for name: String) -> UIColor {
        switch name {
        case "Vehicle_West": return UIColor(red: 0.82, green: 0.12, blue: 0.10, alpha: 1)
        case "Vehicle_East": return UIColor(red: 0.10, green: 0.34, blue: 0.78, alpha: 1)
        case "Vehicle_North": return UIColor(red: 0.92, green: 0.62, blue: 0.08, alpha: 1)
        default: return UIColor(white: 0.88, alpha: 1)
        }
    }

    private static func addPedestrian(to root: Entity, name: String, position: SIMD3<Float>,
                                      heading: SIMD2<Float>, shirt: UIColor) {
        let torso = SimpleMaterial(color: shirt, roughness: 0.7, isMetallic: false)
        let skin = SimpleMaterial(color: UIColor(red: 0.80, green: 0.60, blue: 0.45, alpha: 1), roughness: 0.7, isMetallic: false)
        let legs = SimpleMaterial(color: UIColor(white: 0.14, alpha: 1), roughness: 0.8, isMetallic: false)

        let person = Entity()
        person.name = name
        person.position = position
        person.orientation = orientation(heading: heading)

        let body = ModelEntity(mesh: .generateBox(size: [0.020, 0.030, 0.012], cornerRadius: 0.003), materials: [torso])
        body.position = [0, 0.046, 0]
        person.addChild(body)
        let head = ModelEntity(mesh: .generateSphere(radius: 0.0105), materials: [skin])
        head.position = [0, 0.070, 0]
        person.addChild(head)
        for side: Float in [-1, 1] {
            let leg = ModelEntity(mesh: .generateBox(size: [0.007, 0.031, 0.008]), materials: [legs])
            leg.position = [side * 0.0055, 0.0155, 0]
            person.addChild(leg)
            let arm = ModelEntity(mesh: .generateBox(size: [0.0055, 0.026, 0.007]), materials: [torso])
            arm.position = [side * 0.0135, 0.046, 0]
            person.addChild(arm)
        }
        let ring = makeRing(width: 0.055, length: 0.055)
        ring.name = "TapRing"
        ring.position = [0, 0.0012, 0]
        ring.isEnabled = false
        person.addChild(ring)
        let touchBox = ShapeResource.generateBox(size: [0.07, 0.11, 0.07]).offsetBy(translation: [0, 0.055, 0])
        person.components.set(CollisionComponent(shapes: [touchBox]))
        root.addChild(person)
    }

    /// Procedural fallback car (0.19 m long, front toward -Z). Replaced by the USDZ model when it loads.
    private static func makeCar(color: UIColor) -> Entity {
        let car = Entity()
        let bodyMaterial = SimpleMaterial(color: color, roughness: 0.35, isMetallic: true)
        let glassMaterial = SimpleMaterial(color: UIColor(red: 0.10, green: 0.17, blue: 0.22, alpha: 1), roughness: 0.2, isMetallic: true)
        let tireMaterial = SimpleMaterial(color: UIColor(white: 0.035, alpha: 1), roughness: 0.9, isMetallic: false)

        let lowerBody = ModelEntity(mesh: .generateBox(size: [0.085, 0.030, 0.19], cornerRadius: 0.004), materials: [bodyMaterial])
        lowerBody.position.y = 0.028
        car.addChild(lowerBody)
        let cabin = ModelEntity(mesh: .generateBox(size: [0.070, 0.028, 0.095], cornerRadius: 0.004), materials: [glassMaterial])
        cabin.position = [0, 0.057, 0.012]
        car.addChild(cabin)
        let roof = ModelEntity(mesh: .generateBox(size: [0.066, 0.005, 0.070], cornerRadius: 0.002), materials: [bodyMaterial])
        roof.position = [0, 0.0735, 0.012]
        car.addChild(roof)
        for x: Float in [-0.043, 0.043] {
            for z: Float in [-0.060, 0.060] {
                let wheel = ModelEntity(mesh: .generateSphere(radius: 0.015), materials: [tireMaterial])
                wheel.position = [x, 0.015, z]
                wheel.scale = [0.5, 1.0, 1.0]
                car.addChild(wheel)
            }
        }
        return car
    }

    private static func addBox(to parent: Entity, name: String, size: SIMD3<Float>, position: SIMD3<Float>,
                               color: UIColor, roughness: Float = 0.8) {
        let material = SimpleMaterial(color: color, roughness: .float(roughness), isMetallic: false)
        let entity = ModelEntity(mesh: .generateBox(size: size), materials: [material])
        entity.name = name
        entity.position = position
        parent.addChild(entity)
    }
}
