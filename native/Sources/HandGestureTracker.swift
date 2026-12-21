// ======================================================================
// HandGestureTracker.swift
// Gjestet me dorë (opsionale) me Apple Vision.
// Pëllëmbë e hapur = situata tjetër, gishti tregues = zgjidh. Funksionon vetëm me dritë të mirë, prandaj është shtesë.
// ======================================================================

import ARKit
import UIKit
import Vision

/// Recognises two hand poses in the camera image with Apple's Vision hand-pose model (21 joints):
/// - open palm (all four fingers stretched)  → next lesson
/// - pointing (only the index finger out)     → the fingertip acts like a finger on the screen
/// The phone is held in one hand; the other hand makes the gesture in front of the camera.
final class HandGestureTracker {
    enum Pose: Equatable { case none, openPalm, pointing }

    struct Reading {
        let pose: Pose
        /// Index fingertip in view coordinates (points), if found.
        let indexTip: CGPoint?
    }

    private let queue = DispatchQueue(label: "ar-kryqezimi.handpose", qos: .userInitiated)
    private let request: VNDetectHumanHandPoseRequest = {
        let request = VNDetectHumanHandPoseRequest()
        request.maximumHandCount = 1
        return request
    }()
    private var busy = false            // main thread only
    private var lastRun = Date.distantPast

    /// Main thread. Runs about 9 times a second; `completion` is called on the main thread.
    func process(frame: ARFrame, viewSize: CGSize, orientation: UIInterfaceOrientation,
                 completion: @escaping (Reading) -> Void) {
        let now = Date()
        guard !busy, now.timeIntervalSince(lastRun) > 0.11, viewSize.width > 0 else { return }
        busy = true
        lastRun = now
        let buffer = frame.capturedImage
        let transform = frame.displayTransform(for: orientation, viewportSize: viewSize)
        let request = self.request
        queue.async { [weak self] in
            var reading = Reading(pose: .none, indexTip: nil)
            let handler = VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .up, options: [:])
            if (try? handler.perform([request])) != nil, let observation = request.results?.first {
                reading = HandGestureTracker.classify(observation, transform: transform, viewSize: viewSize)
            }
            DispatchQueue.main.async {
                self?.busy = false
                completion(reading)
            }
        }
    }

    private static func classify(_ observation: VNHumanHandPoseObservation, transform: CGAffineTransform,
                                 viewSize: CGSize) -> Reading {
        guard let points = try? observation.recognizedPoints(.all) else { return Reading(pose: .none, indexTip: nil) }
        func point(_ joint: VNHumanHandPoseObservation.JointName) -> CGPoint? {
            guard let p = points[joint], p.confidence > 0.35 else { return nil }
            return p.location
        }
        func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }

        var tipInView: CGPoint?
        if let tip = point(.indexTip) {
            // Vision: origin bottom-left of the camera buffer. displayTransform expects origin top-left.
            let image = CGPoint(x: tip.x, y: 1 - tip.y)
            let normalized = image.applying(transform)
            tipInView = CGPoint(x: normalized.x * viewSize.width, y: normalized.y * viewSize.height)
        }
        guard let wrist = point(.wrist) else { return Reading(pose: .none, indexTip: tipInView) }

        func extended(_ tip: VNHumanHandPoseObservation.JointName, _ pip: VNHumanHandPoseObservation.JointName) -> Bool? {
            guard let t = point(tip), let p = point(pip) else { return nil }
            return distance(t, wrist) > distance(p, wrist) * 1.12
        }
        let index = extended(.indexTip, .indexPIP)
        let middle = extended(.middleTip, .middlePIP)
        let ring = extended(.ringTip, .ringPIP)
        let little = extended(.littleTip, .littlePIP)

        var pose = Pose.none
        if index == true && middle == true && ring == true && little == true {
            pose = .openPalm
        } else if index == true && middle == false && ring == false {
            pose = .pointing
        }
        return Reading(pose: pose, indexTip: tipInView)
    }
}
