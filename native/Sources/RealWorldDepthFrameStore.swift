// ======================================================================
// RealWorldDepthFrameStore.swift
// Ruan kornizën e fundit të thellësisë nga LiDAR për ekranin e diagnostikimit.
// ======================================================================

import ARKit
import CoreGraphics
import Foundation
import CoreVideo
import simd

/// A retained, thread-safe snapshot of the real-world LiDAR depth for the latest AR frame.
/// The render callback can read this without retaining the entire ARFrame object.
struct RealWorldDepthSnapshot {
    let depthMap: CVPixelBuffer
    let confidenceMap: CVPixelBuffer?
    let timestamp: TimeInterval
    let cameraTransform: simd_float4x4
    let intrinsics: simd_float3x3
    let imageResolution: CGSize
}

final class RealWorldDepthFrameStore {
    private let lock = NSLock()
    private var latestSnapshot: RealWorldDepthSnapshot?

    func update(from frame: ARFrame) {
        guard let depthData = frame.smoothedSceneDepth ?? frame.sceneDepth else {
            return
        }

        let camera = frame.camera
        let snapshot = RealWorldDepthSnapshot(
            depthMap: depthData.depthMap,
            confidenceMap: depthData.confidenceMap,
            timestamp: frame.timestamp,
            cameraTransform: camera.transform,
            intrinsics: camera.intrinsics,
            imageResolution: camera.imageResolution
        )

        lock.lock()
        latestSnapshot = snapshot
        lock.unlock()
    }

    func latest() -> RealWorldDepthSnapshot? {
        lock.lock()
        defer { lock.unlock() }
        return latestSnapshot
    }

    func clear() {
        lock.lock()
        latestSnapshot = nil
        lock.unlock()
    }
}
