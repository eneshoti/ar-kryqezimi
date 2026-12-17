import RealityKit
import UIKit

enum IntersectionScene {
    static func make() -> Entity {
        let root = Entity()
        root.name = "IntersectionPrototype"

        // A compact tabletop square; roads sit slightly above the sidewalk base.
        addBox(
            to: root,
            name: "SidewalkBase",
            size: SIMD3<Float>(0.92, 0.018, 0.92),
            position: SIMD3<Float>(0, -0.009, 0),
            color: UIColor(red: 0.66, green: 0.67, blue: 0.64, alpha: 1)
        )

        let asphalt = UIColor(red: 0.19, green: 0.21, blue: 0.23, alpha: 1)
        addBox(to: root, name: "RoadEastWest", size: [0.92, 0.008, 0.30], position: [0, 0.004, 0], color: asphalt)
        addBox(to: root, name: "RoadNorthSouth", size: [0.30, 0.009, 0.92], position: [0, 0.005, 0], color: asphalt)

        let paint = UIColor(white: 0.94, alpha: 1)
        // Zebra crossings on all four approaches.
        for index in 0..<5 {
            let offset = Float(index) * 0.027
            for side: Float in [-1, 1] {
                addBox(
                    to: root,
                    name: "CrosswalkNorthSouth_\(index)_\(side)",
                    size: [0.235, 0.002, 0.012],
                    position: [0, 0.012, side * (0.235 + offset)],
                    color: paint
                )
                addBox(
                    to: root,
                    name: "CrosswalkEastWest_\(index)_\(side)",
                    size: [0.012, 0.002, 0.235],
                    position: [side * (0.235 + offset), 0.012, 0],
                    color: paint
                )
            }
        }

        // Road-edge markings separate asphalt from the sidewalk.
        for edge: Float in [-0.151, 0.151] {
            addBox(to: root, name: "RoadEdgeEW_\(edge)", size: [0.92, 0.002, 0.004], position: [0, 0.012, edge], color: paint)
            addBox(to: root, name: "RoadEdgeNS_\(edge)", size: [0.004, 0.002, 0.92], position: [edge, 0.012, 0], color: paint)
        }

        // Stop lines at all four approaches.
        addBox(to: root, name: "StopLineNorth", size: [0.23, 0.002, 0.009], position: [0, 0.011, -0.205], color: paint)
        addBox(to: root, name: "StopLineSouth", size: [0.23, 0.002, 0.009], position: [0, 0.011, 0.205], color: paint)
        addBox(to: root, name: "StopLineEast", size: [0.009, 0.002, 0.23], position: [0.205, 0.011, 0], color: paint)
        addBox(to: root, name: "StopLineWest", size: [0.009, 0.002, 0.23], position: [-0.205, 0.011, 0], color: paint)

        // Dashed center markings on the four approaches.
        for offset: Float in [-0.37, -0.29, 0.29, 0.37] {
            addBox(to: root, name: "LaneMarkEW_\(offset)", size: [0.045, 0.002, 0.006], position: [offset, 0.011, 0], color: paint)
            addBox(to: root, name: "LaneMarkNS_\(offset)", size: [0.006, 0.002, 0.045], position: [0, 0.011, offset], color: paint)
        }

        let redCar = makeCar(color: UIColor(red: 0.78, green: 0.12, blue: 0.10, alpha: 1))
        redCar.position = [-0.10, 0.014, -0.30]
        redCar.orientation = simd_quatf(angle: .pi, axis: [0, 1, 0])
        root.addChild(redCar)

        let blueCar = makeCar(color: UIColor(red: 0.10, green: 0.32, blue: 0.78, alpha: 1))
        blueCar.position = [0.30, 0.014, 0.10]
        blueCar.orientation = simd_quatf(angle: -.pi / 2, axis: [0, 1, 0])
        root.addChild(blueCar)

        return root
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
                // A slightly flattened sphere creates a rounded tire shape and works on iOS 17.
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

    private static func addBox(
        to parent: Entity,
        name: String,
        size: SIMD3<Float>,
        position: SIMD3<Float>,
        color: UIColor
    ) {
        let material = SimpleMaterial(color: color, isMetallic: false)
        let entity = ModelEntity(mesh: .generateBox(size: size), materials: [material])
        entity.name = name
        entity.position = position
        parent.addChild(entity)
    }
}
