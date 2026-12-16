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
        let bodyMaterial = SimpleMaterial(color: color, isMetallic: true)
        let glassMaterial = SimpleMaterial(color: UIColor(red: 0.12, green: 0.18, blue: 0.23, alpha: 1), isMetallic: false)
        let tireMaterial = SimpleMaterial(color: .black, isMetallic: true)

        let body = ModelEntity(mesh: .generateBox(size: [0.105, 0.045, 0.19]), materials: [bodyMaterial])
        body.position.y = 0.035
        car.addChild(body)

        let cabin = ModelEntity(mesh: .generateBox(size: [0.078, 0.038, 0.092]), materials: [glassMaterial])
        cabin.position = [0, 0.075, -0.012]
        car.addChild(cabin)

        for x: Float in [-0.055, 0.055] {
            for z: Float in [-0.062, 0.062] {
                let wheel = ModelEntity(mesh: .generateSphere(radius: 0.018), materials: [tireMaterial])
                wheel.position = [x, 0.018, z]
                car.addChild(wheel)
            }
        }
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
