import RealityKit
import UIKit

/// Procedural tabletop city intersection. All dimensions are in metres.
enum IntersectionScene {
    static func make() -> Entity {
        let root = Entity()
        root.name = "ARCityIntersection"

        let concrete = UIColor(red: 0.68, green: 0.69, blue: 0.66, alpha: 1)
        let asphalt = UIColor(red: 0.16, green: 0.18, blue: 0.20, alpha: 1)
        let white = UIColor(white: 0.96, alpha: 1)
        let curb = UIColor(red: 0.82, green: 0.82, blue: 0.78, alpha: 1)

        // Raised city base and four-way road.
        addBox(to: root, name: "CityBase", size: [0.92, 0.025, 0.92],
               position: [0, -0.013, 0], color: concrete)
        addBox(to: root, name: "RoadEastWest", size: [0.92, 0.009, 0.30],
               position: [0, 0.002, 0], color: asphalt)
        addBox(to: root, name: "RoadNorthSouth", size: [0.30, 0.010, 0.92],
               position: [0, 0.003, 0], color: asphalt)

        // Raised curb strips frame the sidewalks.
        for edge: Float in [-0.158, 0.158] {
            addBox(to: root, name: "CurbEW_\(edge)", size: [0.92, 0.012, 0.012],
                   position: [0, 0.010, edge], color: curb)
            addBox(to: root, name: "CurbNS_\(edge)", size: [0.012, 0.012, 0.92],
                   position: [edge, 0.010, 0], color: curb)
        }

        // Four zebra crossings and stop lines.
        for index in 0..<6 {
            let offset = Float(index) * 0.025
            for side: Float in [-1, 1] {
                addBox(to: root, name: "ZebraNS_\(index)_\(side)",
                       size: [0.235, 0.0025, 0.010],
                       position: [0, 0.010, side * (0.205 + offset)], color: white)
                addBox(to: root, name: "ZebraEW_\(index)_\(side)",
                       size: [0.010, 0.0025, 0.235],
                       position: [side * (0.205 + offset), 0.010, 0], color: white)
            }
        }
        addBox(to: root, name: "StopLineNorth", size: [0.23, 0.002, 0.008], position: [0, 0.010, -0.184], color: white)
        addBox(to: root, name: "StopLineSouth", size: [0.23, 0.002, 0.008], position: [0, 0.010, 0.184], color: white)
        addBox(to: root, name: "StopLineEast", size: [0.008, 0.002, 0.23], position: [0.184, 0.010, 0], color: white)
        addBox(to: root, name: "StopLineWest", size: [0.008, 0.002, 0.23], position: [-0.184, 0.010, 0], color: white)

        // Broken centre lane markings on each approach.
        for offset: Float in [-0.39, -0.32, 0.32, 0.39] {
            addBox(to: root, name: "LaneEW_\(offset)", size: [0.035, 0.002, 0.004], position: [offset, 0.009, 0], color: white)
            addBox(to: root, name: "LaneNS_\(offset)", size: [0.004, 0.002, 0.035], position: [0, 0.009, offset], color: white)
        }

        // Four small city blocks, kept outside the carriageways.
        addBuilding(to: root, name: "CornerBuildingNW", position: [-0.345, 0.075, -0.345],
                    size: [0.19, 0.15, 0.19], wall: UIColor(red: 0.82, green: 0.72, blue: 0.57, alpha: 1))
        addBuilding(to: root, name: "CornerBuildingNE", position: [0.345, 0.060, -0.345],
                    size: [0.19, 0.12, 0.19], wall: UIColor(red: 0.68, green: 0.76, blue: 0.82, alpha: 1))
        addBuilding(to: root, name: "CornerBuildingSW", position: [-0.345, 0.065, 0.345],
                    size: [0.19, 0.13, 0.19], wall: UIColor(red: 0.78, green: 0.66, blue: 0.62, alpha: 1))
        addBuilding(to: root, name: "CornerBuildingSE", position: [0.345, 0.085, 0.345],
                    size: [0.19, 0.17, 0.19], wall: UIColor(red: 0.77, green: 0.78, blue: 0.68, alpha: 1))

        // Windows on the street-facing sides of each building.
        addWindows(to: root, x: -0.345, z: -0.245, color: UIColor(red: 0.20, green: 0.43, blue: 0.56, alpha: 1))
        addWindows(to: root, x: 0.345, z: -0.245, color: UIColor(red: 0.20, green: 0.43, blue: 0.56, alpha: 1))
        addWindows(to: root, x: -0.345, z: 0.245, color: UIColor(red: 0.20, green: 0.43, blue: 0.56, alpha: 1))
        addWindows(to: root, x: 0.345, z: 0.245, color: UIColor(red: 0.20, green: 0.43, blue: 0.56, alpha: 1))

        // Trees and planters add depth without blocking the roads.
        addTree(to: root, at: [-0.235, 0.012, -0.355])
        addTree(to: root, at: [0.235, 0.012, -0.355])
        addTree(to: root, at: [-0.235, 0.012, 0.355])
        addTree(to: root, at: [0.235, 0.012, 0.355])

        // Four signal heads with clearly visible red / amber / green lenses.
        addTrafficLight(to: root, position: [-0.185, 0.012, -0.185], rotation: 0)
        addTrafficLight(to: root, position: [0.185, 0.012, -0.185], rotation: .pi / 2)
        addTrafficLight(to: root, position: [0.185, 0.012, 0.185], rotation: .pi)
        addTrafficLight(to: root, position: [-0.185, 0.012, 0.185], rotation: -.pi / 2)

        // STOP signs on two approaches; the sign face is deliberately oversized for AR readability.
        addStopSign(to: root, position: [-0.245, 0.012, -0.205], rotation: 0)
        addStopSign(to: root, position: [0.245, 0.012, 0.205], rotation: .pi)

        // Four vehicles approaching from different directions.
        let redCar = makeCar(color: UIColor(red: 0.82, green: 0.12, blue: 0.10, alpha: 1))
        redCar.name = "Vehicle_West"
        redCar.position = [-0.315, 0.014, -0.075]
        // Car front points toward the centre of the intersection (+X from the west). 
        redCar.orientation = simd_quatf(angle: -.pi / 2, axis: [0, 1, 0])
        root.addChild(redCar)
        ModelAssetLoader.loadKiri(into: redCar)

        let blueCar = makeCar(color: UIColor(red: 0.10, green: 0.34, blue: 0.78, alpha: 1))
        blueCar.name = "Vehicle_East"
        blueCar.position = [0.315, 0.014, 0.075]
        // Car front points toward the centre of the intersection (-X from the east).
        blueCar.orientation = simd_quatf(angle: .pi / 2, axis: [0, 1, 0])
        root.addChild(blueCar)

        let yellowCar = makeCar(color: UIColor(red: 0.92, green: 0.62, blue: 0.08, alpha: 1))
        yellowCar.name = "Vehicle_North"
        yellowCar.position = [0.075, 0.014, -0.315]
        // Car front points toward the centre of the intersection (+Z from the north).
        yellowCar.orientation = simd_quatf(angle: .pi, axis: [0, 1, 0])
        root.addChild(yellowCar)

        let whiteCar = makeCar(color: UIColor(white: 0.88, alpha: 1))
        whiteCar.name = "Vehicle_South"
        whiteCar.position = [-0.075, 0.014, 0.315]
        // Car front points toward the centre of the intersection (-Z from the south).
        whiteCar.orientation = simd_quatf(angle: 0, axis: [0, 1, 0])
        root.addChild(whiteCar)

        // Pedestrians waiting near two zebra crossings.
        addPedestrian(to: root, position: [-0.205, 0.014, -0.275], shirt: UIColor(red: 0.15, green: 0.42, blue: 0.78, alpha: 1))
        addPedestrian(to: root, position: [0.205, 0.014, 0.275], shirt: UIColor(red: 0.78, green: 0.20, blue: 0.16, alpha: 1))

        return root
    }

    private static func addBuilding(to root: Entity, name: String, position: SIMD3<Float>, size: SIMD3<Float>, wall: UIColor) {
        let building = Entity()
        building.name = name
        addBox(to: building, name: "Facade", size: size, position: [0, size.y / 2, 0], color: wall)
        addBox(to: building, name: "Roof", size: [size.x + 0.012, 0.012, size.z + 0.012],
               position: [0, size.y + 0.006, 0], color: UIColor(red: 0.27, green: 0.29, blue: 0.31, alpha: 1))
        building.position = SIMD3<Float>(position.x, 0.012, position.z)
        root.addChild(building)

        let assetName: String
        switch name {
        case "CornerBuildingNW": assetName = "apartment"
        case "CornerBuildingNE": assetName = "shop"
        case "CornerBuildingSW": assetName = "house"
        default: assetName = "icecream"
        }
        ModelAssetLoader.loadBuilding(named: assetName, into: building, targetFootprint: min(size.x, size.z) * 0.92)
    }

    private static func addWindows(to root: Entity, x: Float, z: Float, color: UIColor) {
        for level: Float in [0.055, 0.105] {
            for offset: Float in [-0.045, 0.045] {
                addBox(to: root, name: "Window", size: [0.035, 0.026, 0.003],
                       position: [x + offset, level, z], color: color)
            }
        }
    }

    private static func addTree(to root: Entity, at position: SIMD3<Float>) {
        let tree = Entity()
        tree.name = "StreetTree"
        let trunk = ModelEntity(mesh: .generateBox(size: [0.018, 0.075, 0.018]),
                                materials: [SimpleMaterial(color: UIColor(red: 0.34, green: 0.21, blue: 0.12, alpha: 1), isMetallic: false)])
        trunk.position = [0, 0.037, 0]
        tree.addChild(trunk)
        let crown = ModelEntity(mesh: .generateSphere(radius: 0.043),
                                materials: [SimpleMaterial(color: UIColor(red: 0.16, green: 0.43, blue: 0.22, alpha: 1), isMetallic: false)])
        crown.position = [0, 0.105, 0]
        tree.addChild(crown)
        tree.position = position
        root.addChild(tree)
        ModelAssetLoader.loadBuilding(named: "tree", into: tree, targetFootprint: 0.075)
    }

    private static func addTrafficLight(to root: Entity, position: SIMD3<Float>, rotation: Float) {
        let poleMaterial = SimpleMaterial(color: UIColor(white: 0.22, alpha: 1), isMetallic: true)
        // Keep the pole and signal head under one parent so scenarios can hide
        // the complete traffic light rather than leaving a floating pole behind.
        let head = Entity()
        head.name = "TrafficSignal"
        head.position = position
        head.orientation = simd_quatf(angle: rotation, axis: [0, 1, 0])

        let pole = ModelEntity(mesh: .generateBox(size: [0.008, 0.115, 0.008]), materials: [poleMaterial])
        pole.position = [0, 0.058, 0]
        head.addChild(pole)
        let housing = ModelEntity(mesh: .generateBox(size: [0.026, 0.064, 0.018]),
                                  materials: [SimpleMaterial(color: UIColor(white: 0.08, alpha: 1), isMetallic: false)])
        head.addChild(housing)
        let lensColors = [
            UIColor(red: 0.95, green: 0.06, blue: 0.04, alpha: 1),
            UIColor(red: 1.0, green: 0.62, blue: 0.04, alpha: 1),
            UIColor(red: 0.08, green: 0.78, blue: 0.22, alpha: 1)
        ]
        for (index, color) in lensColors.enumerated() {
            let lens = ModelEntity(mesh: .generateSphere(radius: 0.006),
                                   materials: [SimpleMaterial(color: color, isMetallic: false)])
            lens.name = ["SignalRed", "SignalAmber", "SignalGreen"][index]
            lens.position = [0, 0.021 - Float(index) * 0.021, -0.011]
            lens.isEnabled = index == 0
            head.addChild(lens)
        }
        root.addChild(head)
    }

    private static func addStopSign(to root: Entity, position: SIMD3<Float>, rotation: Float) {
        // Parent the pole to the sign so disabling STOP also hides its pole.
        let sign = Entity()
        sign.name = "StopSign"
        sign.position = position
        sign.orientation = simd_quatf(angle: rotation, axis: [0, 1, 0])

        let pole = ModelEntity(mesh: .generateBox(size: [0.007, 0.095, 0.007]),
                               materials: [SimpleMaterial(color: UIColor(white: 0.25, alpha: 1), isMetallic: true)])
        pole.position = [0, 0.048, 0]
        sign.addChild(pole)
        let red = ModelEntity(mesh: .generateBox(size: [0.052, 0.052, 0.006]),
                              materials: [SimpleMaterial(color: UIColor(red: 0.86, green: 0.035, blue: 0.035, alpha: 1), isMetallic: false)])
        red.position.z = -0.002
        sign.addChild(red)
        let inset = ModelEntity(mesh: .generateBox(size: [0.040, 0.040, 0.003]),
                                materials: [SimpleMaterial(color: UIColor(white: 0.96, alpha: 1), isMetallic: false)])
        inset.position.z = -0.006
        sign.addChild(inset)
        root.addChild(sign)
    }

    private static func addPedestrian(to root: Entity, position: SIMD3<Float>, shirt: UIColor) {
        let bodyMaterial = SimpleMaterial(color: shirt, isMetallic: false)
        let skin = SimpleMaterial(color: UIColor(red: 0.78, green: 0.58, blue: 0.43, alpha: 1), isMetallic: false)
        let legs = SimpleMaterial(color: UIColor(white: 0.12, alpha: 1), isMetallic: false)

        let person = Entity()
        person.name = "Pedestrian_\(Int(abs(position.x * 1000)))_\(Int(abs(position.z * 1000)))"
        let body = ModelEntity(mesh: .generateBox(size: [0.018, 0.042, 0.014]), materials: [bodyMaterial])
        body.position = [0, 0.043, 0]
        person.addChild(body)
        let head = ModelEntity(mesh: .generateSphere(radius: 0.012), materials: [skin])
        head.position = [0, 0.073, 0]
        person.addChild(head)
        for side: Float in [-1, 1] {
            let leg = ModelEntity(mesh: .generateBox(size: [0.006, 0.025, 0.008]), materials: [legs])
            leg.position = [side * 0.005, 0.012, 0]
            person.addChild(leg)
        }
        person.position = position
        root.addChild(person)
    }

    private static func makeCar(color: UIColor) -> Entity {
        let car = Entity()
        car.name = "Vehicle"
        let bodyMaterial = SimpleMaterial(color: color, isMetallic: true)
        let glassMaterial = SimpleMaterial(color: UIColor(red: 0.10, green: 0.17, blue: 0.22, alpha: 1), isMetallic: true)
        let tireMaterial = SimpleMaterial(color: UIColor(white: 0.035, alpha: 1), isMetallic: true)
        let trimMaterial = SimpleMaterial(color: UIColor(white: 0.72, alpha: 1), isMetallic: true)
        let headlightMaterial = SimpleMaterial(color: UIColor(red: 1, green: 0.91, blue: 0.62, alpha: 1), isMetallic: false)
        let tailLightMaterial = SimpleMaterial(color: UIColor(red: 0.85, green: 0.035, blue: 0.025, alpha: 1), isMetallic: false)

        let lowerBody = ModelEntity(mesh: .generateBox(size: [0.112, 0.038, 0.19]), materials: [bodyMaterial])
        lowerBody.position.y = 0.035
        car.addChild(lowerBody)
        let hood = ModelEntity(mesh: .generateBox(size: [0.102, 0.018, 0.052]), materials: [bodyMaterial])
        hood.position = [0, 0.055, -0.067]
        car.addChild(hood)
        let cabin = ModelEntity(mesh: .generateBox(size: [0.078, 0.038, 0.092]), materials: [glassMaterial])
        cabin.position = [0, 0.074, 0.012]
        car.addChild(cabin)
        let roof = ModelEntity(mesh: .generateBox(size: [0.073, 0.006, 0.065]), materials: [bodyMaterial])
        roof.position = [0, 0.096, 0.012]
        car.addChild(roof)

        for x: Float in [-0.056, 0.056] {
            for z: Float in [-0.061, 0.061] {
                let wheel = ModelEntity(mesh: .generateSphere(radius: 0.018), materials: [tireMaterial])
                wheel.position = [x, 0.019, z]
                wheel.scale = [0.5, 1.0, 1.0]
                car.addChild(wheel)
            }
        }
        for x: Float in [-0.034, 0.034] {
            let frontLight = ModelEntity(mesh: .generateBox(size: [0.022, 0.009, 0.004]), materials: [headlightMaterial])
            frontLight.position = [x, 0.046, -0.096]
            car.addChild(frontLight)
            let rearLight = ModelEntity(mesh: .generateBox(size: [0.018, 0.009, 0.004]), materials: [tailLightMaterial])
            rearLight.position = [x, 0.046, 0.096]
            car.addChild(rearLight)
        }
        let frontBumper = ModelEntity(mesh: .generateBox(size: [0.095, 0.012, 0.009]), materials: [trimMaterial])
        frontBumper.position = [0, 0.026, -0.098]
        car.addChild(frontBumper)
        let rearBumper = ModelEntity(mesh: .generateBox(size: [0.095, 0.012, 0.009]), materials: [trimMaterial])
        rearBumper.position = [0, 0.026, 0.098]
        car.addChild(rearBumper)
        return car
    }

    private static func addBox(to parent: Entity, name: String, size: SIMD3<Float>, position: SIMD3<Float>, color: UIColor) {
        let material = SimpleMaterial(color: color, isMetallic: false)
        let entity = ModelEntity(mesh: .generateBox(size: size), materials: [material])
        entity.name = name
        entity.position = position
        parent.addChild(entity)
    }
}
