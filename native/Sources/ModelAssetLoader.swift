// ======================================================================
// ModelAssetLoader.swift
// Ngarkon modelet USDZ (makina, shenja) dhe i përshtat në madhësinë e duhur.
// Nëse një model mungon, aplikacioni përdor formë të thjeshtë me kod dhe nuk rrëzohet.
// ======================================================================

import Combine
import Foundation
import RealityKit

/// Loads bundled USDZ assets without blocking scene creation or the AR session.
///
/// All files in `Resources/Models` are pre-normalised offline (see ASSET_PIPELINE.md):
/// Y-up, real-world metres, front toward -Z, base at y = 0, centred on X/Z.
/// The loader therefore only applies ONE uniform scale per asset and never rotates it.
enum ModelAssetLoader {
    /// How an asset is scaled into the miniature scene.
    enum Fit {
        /// Target size (scene metres) along the model's front/back axis (Z).
        case length(Float)
        /// Target size (scene metres) of the model's height (Y).
        case height(Float)
        /// Target size (scene metres) of the larger of the model's X / Z extents.
        case footprint(Float)
        /// Length along Z, but never wider than `maxWidth` along X (keeps boxy vans realistic).
        case vehicle(length: Float, maxWidth: Float)
    }

    /// Loads `Models/<asset>.usdz` and, on success, replaces every child of `holder`
    /// (the procedural fallback geometry) with the loaded model. On any failure the
    /// fallback stays in place so the scene is never empty.
    static func load(_ asset: String, into holder: Entity, fit: Fit) {
        guard let url = Bundle.main.url(
            forResource: asset,
            withExtension: "usdz",
            subdirectory: "Models"
        ) else {
            print("[ModelAssetLoader] Missing bundled asset: Models/\(asset).usdz")
            return
        }

        Task { @MainActor in
            do {
                let request = Entity.loadAsync(contentsOf: url)
                for try await model in request.values {
                    install(model, named: asset, into: holder, fit: fit)
                    break
                }
            } catch {
                print("[ModelAssetLoader] Failed to load Models/\(asset).usdz: \(error)")
            }
        }
    }

    @MainActor
    private static func install(_ model: Entity, named asset: String, into holder: Entity, fit: Fit) {
        let bounds = model.visualBounds(relativeTo: model)
        let extents = bounds.extents

        let reference: Float
        let target: Float
        switch fit {
        case .vehicle(let length, let maxWidth):
            // Smaller of the two scales: the vehicle fits both the length and the width budget.
            let byLength = extents.z > 0.0001 ? length / extents.z : 1
            let byWidth = extents.x > 0.0001 ? maxWidth / extents.x : 1
            reference = 1
            target = min(byLength, byWidth)
        case .length(let value):
            reference = extents.z
            target = value
        case .height(let value):
            reference = extents.y
            target = value
        case .footprint(let value):
            reference = max(extents.x, extents.z)
            target = value
        }

        guard reference.isFinite, reference > 0.0001, extents.y.isFinite, extents.y > 0.0001 else {
            print("[ModelAssetLoader] Invalid bounds in \(asset).usdz; keeping procedural fallback")
            return
        }

        let scale = target / reference
        model.scale = SIMD3<Float>(repeating: scale)
        // Centre on X/Z and rest the base on the holder's origin.
        model.position = SIMD3<Float>(
            -bounds.center.x * scale,
            -bounds.min.y * scale,
            -bounds.center.z * scale
        )
        model.name = "\(asset)_USDZ"

        for child in Array(holder.children) {
            child.removeFromParent()
        }
        holder.addChild(model)
    }
}
