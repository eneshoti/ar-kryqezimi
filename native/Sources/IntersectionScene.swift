// ======================================================================
// IntersectionScene.swift
// Ndërton kryqëzimin 3D me kod: rrugët, vijat, trotuaret, semaforët, shenjat, makinat, këmbësorët, ndërtesat.
// Njësitë janë metra (skena reduktohet për tavolinë me `scale`). Boshtet: +X lindje, +Z jug, +Y lart.
// Makinat shikojnë nga -Z; `orientation(heading:)` i rrotullon drejt drejtimit të lëvizjes.
// ======================================================================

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
        VehicleSpec(name: "Vehicle_West", asset: "kiri", length: 0.185, halfWidth: 0.041,
                    heading: [1, 0], lateral: laneOffset),
        VehicleSpec(name: "Vehicle_East", asset: "jeep", length: 0.205, halfWidth: 0.043,
                    heading: [-1, 0], lateral: -laneOffset),
        VehicleSpec(name: "Vehicle_North", asset: "tata", length: 0.26, halfWidth: 0.052,
                    heading: [0, 1], lateral: -laneOffset),
        VehicleSpec(name: "Vehicle_South", asset: "zuk", length: 0.19, halfWidth: 0.041,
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
                addBox(to: root, name: "Pavement", size: [0.35, 0.014, 0.35],
                       position: [sx * 0.325, 0.007, sz * 0.325], color: pavement, roughness: 0.85)
                // Paving joints.
                let joint = UIColor(white: 0.52, alpha: 1)
                for step in 1..<7 {
                    let offset = 0.15 + Float(step) * 0.05
                    addBox(to: root, name: "PavingJoint", size: [0.35, 0.0006, 0.0014],
                           position: [sx * 0.325, 0.0143, sz * offset], color: joint)
                    addBox(to: root, name: "PavingJoint", size: [0.0014, 0.0006, 0.35],
                           position: [sx * offset, 0.0143, sz * 0.325], color: joint)
                }
                // Light kerb stones along the two edges facing the road.
                let kerb = UIColor(white: 0.84, alpha: 1)
                addBox(to: root, name: "Kerb", size: [0.007, 0.0155, 0.35],
                       position: [sx * 0.1535, 0.00775, sz * 0.325], color: kerb)
                addBox(to: root, name: "Kerb", size: [0.35, 0.0155, 0.007],
                       position: [sx * 0.325, 0.00775, sz * 0.1535], color: kerb)
            }
        }

        addRoadMarkings(to: root, color: white)

        CrashTrail.mark("Skena: rrugët gati, ndërtesat")
        // Four corner blocks with a human scale: a person fits through the front door.
        addBuilding(to: root, name: "CornerBuildingNW", style: .apartment, position: [-0.365, 0.014, -0.365],
                    width: 0.23, depth: 0.23, floors: 4,
                    wall: UIColor(red: 0.86, green: 0.78, blue: 0.64, alpha: 1), trim: UIColor(white: 0.90, alpha: 1),
                    accent: UIColor(red: 0.25, green: 0.38, blue: 0.55, alpha: 1), doorNormal: [0, 1])
        addBuilding(to: root, name: "CornerBuildingNE", style: .shop, position: [0.365, 0.014, -0.365],
                    width: 0.23, depth: 0.23, floors: 2,
                    wall: UIColor(red: 0.70, green: 0.80, blue: 0.86, alpha: 1), trim: UIColor(white: 0.92, alpha: 1),
                    accent: UIColor(red: 0.78, green: 0.15, blue: 0.15, alpha: 1), doorNormal: [0, 1])
        addBuilding(to: root, name: "CornerBuildingSW", style: .house, position: [-0.365, 0.014, 0.365],
                    width: 0.21, depth: 0.19, floors: 2,
                    wall: UIColor(red: 0.89, green: 0.69, blue: 0.58, alpha: 1), trim: UIColor(white: 0.94, alpha: 1),
                    accent: UIColor(red: 0.45, green: 0.26, blue: 0.16, alpha: 1), doorNormal: [0, -1])
        addBuilding(to: root, name: "CornerBuildingSE", style: .cafe, position: [0.365, 0.014, 0.365],
                    width: 0.23, depth: 0.21, floors: 3,
                    wall: UIColor(red: 0.93, green: 0.78, blue: 0.82, alpha: 1), trim: UIColor(white: 0.95, alpha: 1),
                    accent: UIColor(red: 0.25, green: 0.55, blue: 0.45, alpha: 1), doorNormal: [0, -1])

        CrashTrail.mark("Skena: ndërtesat gati")
        // Low hedges in front of every block (with a gap at the door) and a path to each door.
        let hedge = UIColor(red: 0.16, green: 0.38, blue: 0.19, alpha: 1)
        for sx: Float in [-1, 1] {
            for sz: Float in [-1, 1] {
                addBox(to: root, name: "Hedge", size: [0.008, 0.016, 0.22],
                       position: [sx * 0.2365, 0.022, sz * 0.365], color: hedge, roughness: 0.95)
                for side: Float in [-1, 1] {
                    addBox(to: root, name: "Hedge", size: [0.085, 0.016, 0.008],
                           position: [sx * 0.365 + side * 0.0675, 0.022, sz * 0.2365], color: hedge, roughness: 0.95)
                }
                addBox(to: root, name: "DoorPath", size: [0.040, 0.0008, 0.060],
                       position: [sx * 0.365, 0.0144, sz * 0.205], color: UIColor(white: 0.80, alpha: 1))
            }
        }

        // Trees along the kerbs, street lights at two corners and a bench.
        for sx: Float in [-1, 1] {
            for sz: Float in [-1, 1] {
                addTree(to: root, at: [sx * 0.45, 0.014, sz * 0.19])
                addTree(to: root, at: [sx * 0.19, 0.014, sz * 0.45])
            }
        }
        addProp(to: root, name: "StreetLight", asset: "streetlight", fit: .height(0.17),
                position: [0.215, 0.014, -0.215], facing: [-1, 1], lamp: true)
        addProp(to: root, name: "StreetLight", asset: "streetlight", fit: .height(0.17),
                position: [-0.215, 0.014, 0.215], facing: [1, -1], lamp: true)
        addProp(to: root, name: "Bench", asset: "bench", fit: .footprint(0.07),
                position: [0.33, 0.014, 0.205], facing: [0, -1])

        // One signal per approach, on the driver's right-hand side, facing oncoming traffic.
        addTrafficSignal(to: root, id: "W", position: [-0.18, 0.014, 0.18], facing: [-1, 0])
        addTrafficSignal(to: root, id: "E", position: [0.18, 0.014, -0.18], facing: [1, 0])
        addTrafficSignal(to: root, id: "N", position: [-0.18, 0.014, -0.18], facing: [0, -1])
        addTrafficSignal(to: root, id: "S", position: [0.18, 0.014, 0.18], facing: [0, 1])

        // Signs and crossing pedestrians hang under one pivot that the lesson variant rotates.
        let pivot = Entity()
        pivot.name = "LessonPivot"
        root.addChild(pivot)

        // STOP sign for the west approach (visible only in the STOP lesson).
        addStopSign(to: pivot, position: [-0.235, 0.014, 0.185], facing: [-1, 0])

        // Priority-road signs on the main (north-south) road, shown in the STOP lesson.
        addPrioritySign(to: pivot, position: [-0.19, 0.014, -0.235], facing: [0, -1])
        addPrioritySign(to: pivot, position: [0.19, 0.014, 0.235], facing: [0, 1])

        // The other side road gets "give way" (sign + shark teeth); the STOP approach gets STOP on the asphalt.
        let giveWay = RoadSigns.makeGiveWay()
        giveWay.name = "GiveWaySign"
        giveWay.position = [0.235, 0.014, -0.185]
        giveWay.orientation = orientation(heading: [1, 0])
        pivot.addChild(giveWay)

        let teeth = RoadSigns.makeSharkTeeth(width: 0.13)
        teeth.name = "GiveWayMarking"
        teeth.position = [stopLineDistance + 0.004, 0.0072, -laneOffset]
        teeth.orientation = simd_quatf(angle: .pi / 2, axis: [0, 1, 0])   // row along Z, apexes toward +X (east)
        pivot.addChild(teeth)

        // Give-way lesson: triangle and shark teeth on the west approach instead of STOP.
        let giveWayWest = RoadSigns.makeGiveWay()
        giveWayWest.name = "GiveWaySignWest"
        giveWayWest.position = [-0.235, 0.014, 0.185]
        giveWayWest.orientation = orientation(heading: [-1, 0])
        pivot.addChild(giveWayWest)

        let teethWest = RoadSigns.makeSharkTeeth(width: 0.13)
        teethWest.name = "GiveWayMarkingWest"
        teethWest.position = [-stopLineDistance - 0.004, 0.0072, laneOffset]
        teethWest.orientation = simd_quatf(angle: -.pi / 2, axis: [0, 1, 0])   // apexes toward -X (west)
        pivot.addChild(teethWest)

        let stopText = RoadSigns.makeRoadText("STOP")
        stopText.name = "StopMarking"
        stopText.position = [-0.455, 0.0073, laneOffset]   // behind the waiting car, so it stays visible
        stopText.orientation = orientation(heading: [1, 0])               // reads toward the junction (+X)
        pivot.addChild(stopText)

        // People standing on the pavements keep the street alive in every lesson.
        addPedestrian(to: root, name: "Bystander_A", position: [0.30, 0.014, -0.19], heading: [-1, 0],
                      shirt: UIColor(red: 0.90, green: 0.75, blue: 0.20, alpha: 1), tappable: false)
        addPedestrian(to: root, name: "Bystander_B", position: [-0.30, 0.014, 0.20], heading: [1, 0],
                      shirt: UIColor(red: 0.30, green: 0.60, blue: 0.40, alpha: 1), tappable: false)
        addPedestrian(to: root, name: "Bystander_C", position: [0.20, 0.014, 0.40], heading: [0, -1],
                      shirt: UIColor(red: 0.55, green: 0.30, blue: 0.65, alpha: 1), tappable: false)

        // Vehicles.
        for spec in vehicleSpecs {
            addVehicle(to: root, spec: spec)
        }

        // Pedestrians crossing the west crosswalk (visible only in the pedestrian lesson).
        addPedestrian(to: pivot, name: "Pedestrian_A", position: [-0.17, 0.014, -0.19], heading: [0, 1],
                      shirt: UIColor(red: 0.15, green: 0.42, blue: 0.78, alpha: 1))
        addPedestrian(to: pivot, name: "Pedestrian_B", position: [-0.19, 0.014, 0.19], heading: [0, -1],
                      shirt: UIColor(red: 0.85, green: 0.30, blue: 0.20, alpha: 1))

        addSun(to: root)

        CrashTrail.mark("Skena: rruga e parakalimit")
        let road = OvertakeScene.make()
        CrashTrail.mark("Skena: rruga e parakalimit gati")
        road.isEnabled = false
        root.addChild(road)
        return root
    }

    // MARK: - Variation

    /// Pavement spots where bystanders may stand (never on a crossing or in a lane).
    private static let bystanderSpots: [SIMD2<Float>] = [
        [0.30, -0.20], [-0.30, 0.20], [0.21, 0.33], [-0.21, -0.33],
        [0.21, -0.30], [-0.21, 0.30], [0.33, 0.20], [-0.33, -0.20]
    ]

    /// Different people in different places on every restart, so the street never looks the same twice.
    static func shuffleDecor(in root: Entity) {
        let spots = bystanderSpots.shuffled()
        let headings: [SIMD2<Float>] = [[1, 0], [-1, 0], [0, 1], [0, -1]]
        for (index, name) in ["Bystander_A", "Bystander_B", "Bystander_C"].enumerated() {
            guard let person = root.findRecursively(named: name) else { continue }
            let spot = spots[index]
            person.position = [spot.x, 0.014, spot.y]
            person.orientation = orientation(heading: headings.randomElement() ?? [1, 0])
        }
    }

    // MARK: - Lighting

    static func addSun(to root: Entity) {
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

    static func addBuilding(to root: Entity, name: String, style: BuildingFactory.Style, position: SIMD3<Float>,
                            width: Float, depth: Float, floors: Int, wall: UIColor, trim: UIColor,
                            accent: UIColor, doorNormal: SIMD2<Float>) {
        CrashTrail.mark("Ndërtesa \(name)")
        let building = BuildingFactory.make(style: style, width: width, depth: depth, floors: floors,
                                            wall: wall, trim: trim, accent: accent, doorNormal: doorNormal)
        building.name = name
        building.position = position
        root.addChild(building)
    }

    static func addTree(to root: Entity, at position: SIMD3<Float>) {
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

    static func addProp(to root: Entity, name: String, asset: String, fit: ModelAssetLoader.Fit,
                        position: SIMD3<Float>, facing: SIMD2<Float>, lamp: Bool = false) {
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
        if lamp {
            let light = PointLight()
            light.name = "LampLight"
            light.light.intensity = 400
            light.light.color = UIColor(red: 1.0, green: 0.82, blue: 0.55, alpha: 1)
            light.light.attenuationRadius = 0.5
            light.position = [0, 0.155, 0]
            light.isEnabled = false
            prop.addChild(light)
        }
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

        // White-bordered black backplate, as on real signal heads.
        let borderPlate = ModelEntity(mesh: .generateBox(size: [0.034, 0.074, 0.0012]),
                                      materials: [SimpleMaterial(color: UIColor(white: 0.92, alpha: 1), roughness: .float(0.6), isMetallic: false)])
        borderPlate.position = [0, headY, -0.0086]
        signal.addChild(borderPlate)
        let blackPlate = ModelEntity(mesh: .generateBox(size: [0.031, 0.071, 0.0012]),
                                     materials: [SimpleMaterial(color: UIColor(white: 0.05, alpha: 1), roughness: .float(0.7), isMetallic: false)])
        blackPlate.position = [0, headY, -0.0092]
        signal.addChild(blackPlate)

        // Visor hood over every lens (also stops glare, so the lit lens reads clearly).
        let visorMaterial = SimpleMaterial(color: UIColor(white: 0.04, alpha: 1), roughness: .float(0.7), isMetallic: false)
        for y in lensY {
            let top = ModelEntity(mesh: .generateBox(size: [0.017, 0.0015, 0.010]), materials: [visorMaterial])
            top.position = [0, y + 0.0085, -0.0125]
            signal.addChild(top)
            for side: Float in [-1, 1] {
                let wall = ModelEntity(mesh: .generateBox(size: [0.0015, 0.012, 0.010]), materials: [visorMaterial])
                wall.position = [side * 0.0085, y, -0.0125]
                signal.addChild(wall)
            }
        }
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

    static func addPrioritySign(to root: Entity, position: SIMD3<Float>, facing: SIMD2<Float>) {
        let sign = RoadSigns.makePriority()
        sign.name = "PrioritySign"
        sign.position = position
        sign.orientation = orientation(heading: facing)
        root.addChild(sign)
    }

    private static func addStopSign(to root: Entity, position: SIMD3<Float>, facing: SIMD2<Float>) {
        let sign = RoadSigns.makeStop()
        sign.name = "StopSign"
        sign.position = position
        sign.orientation = orientation(heading: facing)
        root.addChild(sign)
    }

    // MARK: - Vehicles and people

    private static func addVehicle(to root: Entity, spec: VehicleSpec) {
        let vehicle = makeVehicleEntity(name: spec.name, asset: spec.asset, length: spec.length,
                                        halfWidth: spec.halfWidth, tappable: true)
        vehicle.position = spec.waitPosition
        vehicle.orientation = orientation(heading: spec.heading)
        root.addChild(vehicle)
    }

    /// One complete vehicle (body, selection frame, turn signal, headlights, touch target),
    /// not yet positioned. Shared by the intersection and the two-way road scenes.
    static func makeVehicleEntity(name: String, asset: String, length: Float, halfWidth: Float,
                                  tappable: Bool) -> Entity {
        let vehicle = Entity()
        vehicle.name = name

        let body = makeCar(color: fallbackColor(for: name))
        body.name = "Body"
        vehicle.addChild(body)

        // Headlights: switched on at dusk, at night and in the rain.
        let headlights = Entity()
        headlights.name = "Headlight"
        headlights.isEnabled = false
        for side: Float in [-1, 1] {
            let lamp = ModelEntity(mesh: .generateSphere(radius: 0.0055),
                                   materials: [UnlitMaterial(color: UIColor(red: 1.0, green: 0.95, blue: 0.75, alpha: 1))])
            lamp.position = [side * halfWidth * 0.62, 0.026, -length / 2 + 0.004]
            headlights.addChild(lamp)
        }
        vehicle.addChild(headlights)

        // Soft contact shadow right under the body: without it the model seems to float above the road.
        vehicle.addChild(contactShadow(width: halfWidth * 2.15, depth: length * 1.02))

        // Brake lights: on while the vehicle waits at the line, off when it drives away.
        let brake = Entity()
        brake.name = "BrakeLights"
        for side: Float in [-1, 1] {
            let lamp = ModelEntity(mesh: .generateBox(size: [0.011, 0.006, 0.002]),
                                   materials: [UnlitMaterial(color: UIColor(red: 1.0, green: 0.08, blue: 0.06, alpha: 1))])
            lamp.position = [side * halfWidth * 0.62, 0.027, length / 2 + 0.0015]
            brake.addChild(lamp)
        }
        vehicle.addChild(brake)

        // Blinking turn signal on the left side (left-turn lesson).
        let blinker = Entity()
        blinker.name = "Blinker"
        blinker.isEnabled = false
        for z: Float in [-length / 2 + 0.012, length / 2 - 0.012] {
            let lamp = ModelEntity(mesh: .generateSphere(radius: 0.0075),
                                   materials: [UnlitMaterial(color: UIColor(red: 1.0, green: 0.62, blue: 0.05, alpha: 1))])
            lamp.position = [-halfWidth - 0.002, 0.032, z]
            blinker.addChild(lamp)
        }
        vehicle.addChild(blinker)

        let blinkerRight = Entity()
        blinkerRight.name = "BlinkerRight"
        blinkerRight.isEnabled = false
        for z: Float in [-length / 2 + 0.012, length / 2 - 0.012] {
            let lamp = ModelEntity(mesh: .generateSphere(radius: 0.0075),
                                   materials: [UnlitMaterial(color: UIColor(red: 1.0, green: 0.62, blue: 0.05, alpha: 1))])
            lamp.position = [halfWidth + 0.002, 0.032, z]
            blinkerRight.addChild(lamp)
        }
        vehicle.addChild(blinkerRight)

        // Blue flashing lights on the roof (emergency-vehicle lesson); two halves alternate.
        let siren = Entity()
        siren.name = "Siren"
        siren.isEnabled = false
        for (index, side) in [Float(-1), Float(1)].enumerated() {
            let lamp = ModelEntity(mesh: .generateBox(size: [0.016, 0.008, 0.012], cornerRadius: 0.002),
                                   materials: [UnlitMaterial(color: UIColor(red: 0.10, green: 0.35, blue: 1.0, alpha: 1))])
            lamp.name = index == 0 ? "SirenA" : "SirenB"
            lamp.position = [side * 0.011, 0.066, -length * 0.12]
            siren.addChild(lamp)
        }
        vehicle.addChild(siren)

        if tappable {
            // Selection frame shown while the learner may tap this vehicle.
            let ring = makeRing(width: 0.13, length: length + 0.04)
            ring.name = "TapRing"
            ring.position = [0, 0.0012, 0]
            ring.isEnabled = false
            vehicle.addChild(ring)

            // Generous invisible touch target: the models are tiny on a phone screen.
            let touchBox = ShapeResource.generateBox(size: [0.13, 0.09, length + 0.04])
                .offsetBy(translation: [0, 0.045, 0])
            vehicle.components.set(CollisionComponent(shapes: [touchBox]))
        }

        ModelAssetLoader.load(asset, into: body, fit: .vehicle(length: length, maxWidth: halfWidth * 2))
        return vehicle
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
    /// Two stacked translucent dark planes: a darker core and a lighter fringe.
    static func contactShadow(width: Float, depth: Float) -> Entity {
        let shadow = Entity()
        shadow.name = "ContactShadow"
        for (grow, opacity, y) in [(Float(0.016), Float(0.16), Float(0.0004)), (Float(0), Float(0.34), Float(0.0007))] {
            var material = UnlitMaterial(color: .black)
            material.blending = .transparent(opacity: PhysicallyBasedMaterial.Opacity(scale: opacity))
            let w = width + grow, d = depth + grow
            let plane = ModelEntity(mesh: .generatePlane(width: w, depth: d, cornerRadius: min(w, d) * 0.45),
                                    materials: [material])
            plane.position = [0, y, 0]
            shadow.addChild(plane)
        }
        return shadow
    }

    /// Floating explanation card (dark panel, coloured title, wrapped text). Its front faces +Z;
    /// the coordinator turns it toward the camera every frame.
    static func makeCard(title: String, body: String, color: UIColor, width: Float = 0.26) -> Entity {
        let card = Entity()
        card.name = "ExplainCard"
        let pad: Float = 0.010
        let titleMesh = MeshResource.generateText(title, extrusionDepth: 0.0004,
                                                  font: .systemFont(ofSize: 0.016, weight: .heavy))
        let bodyMesh = MeshResource.generateText(body, extrusionDepth: 0.0004,
                                                 font: .systemFont(ofSize: 0.0125, weight: .semibold),
                                                 containerFrame: CGRect(x: 0, y: -0.3, width: CGFloat(width - 2 * pad), height: 0.3),
                                                 alignment: .left, lineBreakMode: .byWordWrapping)
        let tb = titleMesh.bounds, bb = bodyMesh.bounds
        let titleHeight = tb.extents.y
        let bodyHeight = bb.extents.y
        let height = pad * 3 + titleHeight + bodyHeight
        let panel = ModelEntity(mesh: .generateBox(size: [width, height, 0.003]),
                                materials: [UnlitMaterial(color: UIColor(white: 0.07, alpha: 1))])
        card.addChild(panel)
        let stripe = ModelEntity(mesh: .generateBox(size: [0.004, height, 0.0034]), materials: [UnlitMaterial(color: color)])
        stripe.position = [-width / 2 + 0.002, 0, 0]
        card.addChild(stripe)
        let titleEntity = ModelEntity(mesh: titleMesh, materials: [UnlitMaterial(color: color)])
        titleEntity.position = [-width / 2 + pad - tb.min.x, height / 2 - pad - tb.max.y, 0.0018]
        card.addChild(titleEntity)
        let bodyEntity = ModelEntity(mesh: bodyMesh, materials: [UnlitMaterial(color: UIColor(white: 0.95, alpha: 1))])
        bodyEntity.position = [-width / 2 + pad - bb.min.x, height / 2 - 2 * pad - titleHeight - bb.max.y, 0.0018]
        card.addChild(bodyEntity)
        return card
    }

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

    static func fallbackColor(for name: String) -> UIColor {
        switch name {
        case "Vehicle_West": return UIColor(red: 0.82, green: 0.12, blue: 0.10, alpha: 1)
        case "Vehicle_East": return UIColor(red: 0.10, green: 0.34, blue: 0.78, alpha: 1)
        case "Vehicle_North": return UIColor(red: 0.92, green: 0.62, blue: 0.08, alpha: 1)
        default: return UIColor(white: 0.88, alpha: 1)
        }
    }

    static func addPedestrian(to root: Entity, name: String, position: SIMD3<Float>,
                              heading: SIMD2<Float>, shirt: UIColor, tappable: Bool = true) {
        let person = makePerson(shirt: shirt, trousers: UIColor(white: 0.14, alpha: 1))
        person.name = name
        person.addChild(contactShadow(width: 0.026, depth: 0.020))
        person.position = position
        person.orientation = orientation(heading: heading)

        if tappable {
            let ring = makeRing(width: 0.055, length: 0.055)
            ring.name = "TapRing"
            ring.position = [0, 0.0012, 0]
            ring.isEnabled = false
            person.addChild(ring)
            let touchBox = ShapeResource.generateBox(size: [0.07, 0.11, 0.07]).offsetBy(translation: [0, 0.055, 0])
            person.components.set(CollisionComponent(shapes: [touchBox]))
        }
        root.addChild(person)
    }

    /// Simple articulated figure (about 8 cm tall). Arms and legs are separate pivots named
    /// ArmL / ArmR / LegL / LegR so the walk animation can swing them around the X axis.
    static func makePerson(shirt: UIColor, trousers: UIColor) -> Entity {
        let person = Entity()
        let shirtMaterial = SimpleMaterial(color: shirt, roughness: .float(0.7), isMetallic: false)
        let trouserMaterial = SimpleMaterial(color: trousers, roughness: .float(0.8), isMetallic: false)
        let skin = SimpleMaterial(color: UIColor(red: 0.80, green: 0.60, blue: 0.45, alpha: 1), roughness: .float(0.7), isMetallic: false)
        let hair = SimpleMaterial(color: UIColor(white: 0.10, alpha: 1), roughness: .float(0.9), isMetallic: false)
        let shoes = SimpleMaterial(color: UIColor(white: 0.06, alpha: 1), roughness: .float(0.6), isMetallic: false)

        let torso = ModelEntity(mesh: .generateBox(size: [0.020, 0.030, 0.011], cornerRadius: 0.003), materials: [shirtMaterial])
        torso.position = [0, 0.046, 0]
        person.addChild(torso)
        let head = ModelEntity(mesh: .generateSphere(radius: 0.0105), materials: [skin])
        head.position = [0, 0.0725, 0]
        person.addChild(head)
        let hairCap = ModelEntity(mesh: .generateSphere(radius: 0.0108), materials: [hair])
        hairCap.scale = [1, 0.62, 1.05]
        hairCap.position = [0, 0.0770, 0.0012]
        person.addChild(hairCap)

        for (side, label) in [(Float(-1), "L"), (Float(1), "R")] {
            let leg = Entity()
            leg.name = "Leg\(label)"
            leg.position = [side * 0.0058, 0.031, 0]
            let legMesh = ModelEntity(mesh: .generateBox(size: [0.0075, 0.031, 0.0085]), materials: [trouserMaterial])
            legMesh.position = [0, -0.0155, 0]
            leg.addChild(legMesh)
            let shoe = ModelEntity(mesh: .generateBox(size: [0.0085, 0.004, 0.013]), materials: [shoes])
            shoe.position = [0, -0.029, -0.0015]
            leg.addChild(shoe)
            person.addChild(leg)

            let arm = Entity()
            arm.name = "Arm\(label)"
            arm.position = [side * 0.0135, 0.0605, 0]
            let armMesh = ModelEntity(mesh: .generateBox(size: [0.0055, 0.026, 0.007]), materials: [shirtMaterial])
            armMesh.position = [0, -0.013, 0]
            arm.addChild(armMesh)
            let hand = ModelEntity(mesh: .generateSphere(radius: 0.0036), materials: [skin])
            hand.position = [0, -0.0275, 0]
            arm.addChild(hand)
            person.addChild(arm)
        }
        return person
    }

    /// Procedural fallback car (0.19 m long, front toward -Z). Replaced by the USDZ model when it loads.
    static func makeCar(color: UIColor) -> Entity {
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

    static func addBox(to parent: Entity, name: String, size: SIMD3<Float>, position: SIMD3<Float>,
                               color: UIColor, roughness: Float = 0.8) {
        let material = SimpleMaterial(color: color, roughness: .float(roughness), isMetallic: false)
        let entity = ModelEntity(mesh: .generateBox(size: size), materials: [material])
        entity.name = name
        entity.position = position
        parent.addChild(entity)
    }
}
