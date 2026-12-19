import Combine
import Foundation
import RealityKit

/// Loads bundled USDZ assets without blocking scene creation or the AR session.
enum ModelAssetLoader {
    static func loadBuilding(named assetName: String, into building: Entity, targetFootprint: Float = 0.17) {
        guard let url = Bundle.main.url(
            forResource: assetName,
            withExtension: "usdz",
            subdirectory: "Models"
        ) else {
            print("[ModelAssetLoader] Missing bundled building asset: Models/\(assetName).usdz")
            return
        }

        Task { @MainActor in
            do {
                let loadRequest = Entity.loadAsync(contentsOf: url)
                for try await model in loadRequest.values {
                    let bounds = model.visualBounds(relativeTo: model)
                    let dimensions = bounds.extents
                    let footprint = max(dimensions.x, dimensions.z)
                    guard footprint.isFinite, footprint > 0, dimensions.y.isFinite, dimensions.y > 0 else {
                        print("[ModelAssetLoader] Invalid bounds in \(assetName).usdz; keeping procedural building")
                        return
                    }
                    let scale = targetFootprint / footprint
                    model.scale = SIMD3<Float>(repeating: scale)
                    model.position = SIMD3<Float>(
                        -bounds.center.x * scale,
                        -bounds.min.y * scale,
                        -bounds.center.z * scale
                    )
                    model.name = "\(assetName)_USDZ"
                    for child in Array(building.children) { child.removeFromParent() }
                    building.addChild(model)
                    break
                }
            } catch {
                print("[ModelAssetLoader] Failed to load \(assetName).usdz: \(error)")
            }
        }
    }

    /// Loads `Models/kiri.usdz` and normalizes its footprint to the procedural car.
    /// The asset is centered over the same ground contact point as the fallback.
    static func loadKiri(into vehicle: Entity) {
        guard let url = Bundle.main.url(
            forResource: "kiri",
            withExtension: "usdz",
            subdirectory: "Models"
        ) else {
            print("[ModelAssetLoader] Missing bundled asset: Models/kiri.usdz")
            return
        }

        Task { @MainActor in
            do {
                let loadRequest = Entity.loadAsync(contentsOf: url)
                for try await model in loadRequest.values {
                    install(model, into: vehicle)
                    break
                }
            } catch {
                // Keep the procedural children in place when loading fails.
                print("[ModelAssetLoader] Failed to load Models/kiri.usdz: \(error)")
            }
        }
    }

    @MainActor
    private static func install(_ model: Entity, into vehicle: Entity) {
        let bounds = model.visualBounds(relativeTo: model)
        let dimensions = bounds.extents
        let longestFootprintDimension = max(dimensions.x, dimensions.z)

        guard longestFootprintDimension.isFinite,
              longestFootprintDimension > 0,
              dimensions.y.isFinite,
              dimensions.y > 0 else {
            print("[ModelAssetLoader] Invalid bounds in Models/kiri.usdz; using procedural fallback")
            return
        }

        // Existing procedural cars are 0.19 m long and 0.112 m wide.
        let scale = 0.19 / longestFootprintDimension
        model.scale = SIMD3<Float>(repeating: scale)

        // Keep the asset's measured orientation unless device inspection
        // shows a need for a local yaw correction.
        let center = bounds.center
        model.position = SIMD3<Float>(
            -center.x * scale,
            -bounds.min.y * scale,
            -center.z * scale
        )
        model.name = "KiriUSDZ"

        // Replace only the red procedural car's geometry; its parent entity
        // retains the original world position and orientation.
        for child in Array(vehicle.children) {
            child.removeFromParent()
        }
        vehicle.addChild(model)
    }
}
