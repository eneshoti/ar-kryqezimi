import SwiftUI
import RealityKit
import ARKit
import UIKit

struct ARExperienceView: UIViewRepresentable {
    let resetID: UUID
    @Binding var status: String
    @Binding var isPlaced: Bool
    @Binding var selectedScenario: ARScenario

    func makeCoordinator() -> Coordinator {
        Coordinator(status: $status, isPlaced: $isPlaced, selectedScenario: selectedScenario)
    }

    func makeUIView(context: Context) -> ARView {
        let arView = ARView(frame: .zero)
        context.coordinator.arView = arView
        arView.automaticallyConfigureSession = false
        // Keep environment lighting, but disable RealityKit's LiDAR mesh occlusion.
        // The current device test showed false mesh intersections hiding virtual geometry.
        // Person segmentation remains enabled below; arbitrary-object occlusion is not
        // claimed until a stable depth-based implementation is added.
        arView.environment.sceneUnderstanding.options.insert(.receivesLighting)

        let configuration = ARWorldTrackingConfiguration()
        configuration.planeDetection = [.horizontal]

        if ARWorldTrackingConfiguration.supportsSceneReconstruction(.meshWithClassification) {
            configuration.sceneReconstruction = .meshWithClassification
            context.coordinator.hasLiDARMesh = true
        } else if ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) {
            configuration.sceneReconstruction = .mesh
            context.coordinator.hasLiDARMesh = true
        } else {
            context.coordinator.hasLiDARMesh = false
        }

        if ARWorldTrackingConfiguration.supportsFrameSemantics(.personSegmentationWithDepth) {
            configuration.frameSemantics.insert(.personSegmentationWithDepth)
            context.coordinator.hasPersonSegmentation = true
        }

        if ARWorldTrackingConfiguration.supportsFrameSemantics(.smoothedSceneDepth) {
            configuration.frameSemantics.insert(.smoothedSceneDepth)
            context.coordinator.hasSmoothedDepth = true
        } else if ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) {
            configuration.frameSemantics.insert(.sceneDepth)
            context.coordinator.hasSmoothedDepth = false
        } else {
            context.coordinator.hasSmoothedDepth = false
        }

        arView.session.delegate = context.coordinator
        arView.session.run(configuration, options: [.resetTracking, .removeExistingAnchors])

        let tap = UITapGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleTap(_:))
        )
        tap.numberOfTouchesRequired = 1
        tap.numberOfTapsRequired = 1
        arView.addGestureRecognizer(tap)

        // Two-finger pinch scales the placed intersection without moving the AR camera.
        let pinch = UIPinchGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handlePinch(_:))
        )
        pinch.delegate = context.coordinator
        arView.addGestureRecognizer(pinch)

        // Rotate the placed intersection with a two-finger twist.
        let rotation = UIRotationGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleRotation(_:))
        )
        rotation.delegate = context.coordinator
        arView.addGestureRecognizer(rotation)

        // Reposition the placed intersection by dragging with one finger.
        let pan = UIPanGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handlePan(_:))
        )
        pan.minimumNumberOfTouches = 1
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        arView.addGestureRecognizer(pan)

        tap.delegate = context.coordinator
        tap.require(toFail: pan)
        context.coordinator.updateStatusForCapabilities()
        return arView
    }

    func updateUIView(_ uiView: ARView, context: Context) {
        context.coordinator.status = $status
        context.coordinator.isPlaced = $isPlaced
        context.coordinator.updateSelectedScenario(selectedScenario)

        if context.coordinator.lastResetID != resetID {
            context.coordinator.lastResetID = resetID
            context.coordinator.removePlacedScene()
        }
    }

    static func dismantleUIView(_ uiView: ARView, coordinator: Coordinator) {
        coordinator.stopLesson()
        uiView.session.delegate = nil
        uiView.session.pause()
    }

    final class Coordinator: NSObject, ARSessionDelegate, UIGestureRecognizerDelegate {
        weak var arView: ARView?
        var status: Binding<String>
        var isPlaced: Binding<Bool>
        var selectedScenario: ARScenario
        var hasLiDARMesh = false
        var hasSmoothedDepth = false
        var hasPersonSegmentation = false
        var lastResetID = UUID()
        private var placedAnchor: AnchorEntity?
        private var placedScene: Entity?
        private var lastAppliedScenario: ARScenario?
        private var lessonTask: Task<Void, Never>?
        private var pinchStartScale: Float = 0.60
        private var isDraggingPlacedScene = false
        private var rotationStartOrientation = simd_quatf(angle: 0, axis: [0, 1, 0])
        private let minimumSceneScale: Float = 0.25
        private let maximumSceneScale: Float = 2.0
        private var meshAnchorIDs = Set<UUID>()
        // Shared depth snapshot for the upcoming GPU occlusion pass.
        private let depthFrameStore = RealWorldDepthFrameStore()
        private var lastDiagnosticsUpdate = Date.distantPast

        init(status: Binding<String>, isPlaced: Binding<Bool>, selectedScenario: ARScenario) {
            self.status = status
            self.isPlaced = isPlaced
            self.selectedScenario = selectedScenario
        }

        func updateSelectedScenario(_ scenario: ARScenario) {
            selectedScenario = scenario
            guard lastAppliedScenario != scenario, let placedScene else { return }
            scenario.apply(to: placedScene)
            lastAppliedScenario = scenario
            restartLesson()
        }

        /// (Re)starts the looping traffic animation of the selected lesson on the placed scene.
        private func restartLesson() {
            lessonTask?.cancel()
            lessonTask = nil
            guard let placedScene else { return }
            let scenario = selectedScenario
            lessonTask = Task { @MainActor in
                await scenario.play(on: placedScene)
            }
        }

        func stopLesson() {
            lessonTask?.cancel()
            lessonTask = nil
        }

        func updateStatusForCapabilities() {
            guard hasLiDARMesh else {
                status.wrappedValue = "AR aktiv · pa LiDAR mesh; occlusion e përgjithshme kërkon pajisje me LiDAR."
                return
            }

            let depthText = hasSmoothedDepth ? "depth i filtruar" : "depth standard"
            let peopleText = hasPersonSegmentation ? "person occlusion aktiv" : "person occlusion jo i disponueshëm"
            status.wrappedValue = "Mesh occlusion çaktivizuar për stabilitet · \(peopleText) · \(depthText)."
        }

        func session(_ session: ARSession, didAdd anchors: [ARAnchor]) {
            for anchor in anchors {
                if anchor is ARMeshAnchor {
                    meshAnchorIDs.insert(anchor.identifier)
                }
            }
            publishDiagnosticsIfNeeded(force: true)
        }

        func session(_ session: ARSession, didUpdate anchors: [ARAnchor]) {
            let containsMesh = anchors.contains { $0 is ARMeshAnchor }
            if containsMesh {
                publishDiagnosticsIfNeeded(force: false)
            }
        }

        func session(_ session: ARSession, didRemove anchors: [ARAnchor]) {
            for anchor in anchors {
                meshAnchorIDs.remove(anchor.identifier)
            }
            publishDiagnosticsIfNeeded(force: true)
        }

        func session(_ session: ARSession, didUpdate frame: ARFrame) {
            let hasDepthFrame = frame.smoothedSceneDepth != nil || frame.sceneDepth != nil
            if hasDepthFrame {
                depthFrameStore.update(from: frame)
            } else {
                depthFrameStore.clear()
            }
            let trackingDescription: String

            switch frame.camera.trackingState {
            case .normal:
                trackingDescription = "tracking stabil"
            case .notAvailable:
                trackingDescription = "tracking jo i disponueshëm"
            case .limited(let reason):
                switch reason {
                case .initializing:
                    trackingDescription = "duke inicializuar"
                case .excessiveMotion:
                    trackingDescription = "lëviz telefonin më ngadalë"
                case .insufficientFeatures:
                    trackingDescription = "nevojitet më shumë dritë/detaje"
                case .relocalizing:
                    trackingDescription = "duke rikthyer pozicionin"
                @unknown default:
                    trackingDescription = "tracking i kufizuar"
                }
            }

            let now = Date()
            guard now.timeIntervalSince(lastDiagnosticsUpdate) >= 1.0 else { return }
            lastDiagnosticsUpdate = now

            let meshCount = meshAnchorIDs.count
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                let depthDescription = hasDepthFrame ? "depth OK" : "depth në pritje"
                let meshDescription = self.hasLiDARMesh ? "LiDAR mesh për skanim (pa occlusion)" : "pa LiDAR mesh"
                let placementDescription = self.isPlaced.wrappedValue
                    ? "Kryqëzimi u vendos"
                    : "Duke skanuar sipërfaqen"
                self.status.wrappedValue = "\(placementDescription) · \(meshDescription) · \(depthDescription) · \(trackingDescription)"
            }
        }

        func session(_ session: ARSession, didFailWithError error: Error) {
            let message = "ARKit raportoi gabim: \(error.localizedDescription)"
            DispatchQueue.main.async { [weak self] in
                self?.status.wrappedValue = message
                self?.isPlaced.wrappedValue = false
            }
        }

        func sessionWasInterrupted(_ session: ARSession) {
            depthFrameStore.clear()
            DispatchQueue.main.async { [weak self] in
                self?.status.wrappedValue = "Skanimi u ndërpre. Ktheje aplikacionin në pamje të kamerës për të vazhduar."
            }
        }

        func sessionInterruptionEnded(_ session: ARSession) {
            guard let arView else { return }
            let configuration = ARWorldTrackingConfiguration()
            configuration.planeDetection = [.horizontal]

            if hasLiDARMesh {
                configuration.sceneReconstruction = ARWorldTrackingConfiguration.supportsSceneReconstruction(.meshWithClassification)
                    ? .meshWithClassification
                    : .mesh
            }

            if hasPersonSegmentation,
               ARWorldTrackingConfiguration.supportsFrameSemantics(.personSegmentationWithDepth) {
                configuration.frameSemantics.insert(.personSegmentationWithDepth)
            }

            if hasSmoothedDepth,
               ARWorldTrackingConfiguration.supportsFrameSemantics(.smoothedSceneDepth) {
                configuration.frameSemantics.insert(.smoothedSceneDepth)
            } else if ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) {
                configuration.frameSemantics.insert(.sceneDepth)
            }

            // Resume without resetting the world origin or deleting anchors.
            // This gives ARKit a chance to preserve/relocalize the existing placement.
            arView.session.run(configuration, options: [])
            DispatchQueue.main.async { [weak self] in
                self?.status.wrappedValue = "AR po rikthen tracking-un. Mbaje telefonin të palëvizshëm për pak çaste."
            }
        }

        private func publishDiagnosticsIfNeeded(force: Bool) {
            let now = Date()
            guard force || now.timeIntervalSince(lastDiagnosticsUpdate) >= 1.0 else { return }
            lastDiagnosticsUpdate = now
            let meshCount = meshAnchorIDs.count

            DispatchQueue.main.async { [weak self] in
                guard let self, !self.isPlaced.wrappedValue else { return }
                let depthText = self.hasSmoothedDepth ? "depth aktiv" : "depth jo i disponueshëm"
                self.status.wrappedValue = "LiDAR aktiv · \(meshCount) zona mesh (pa occlusion) · \(depthText)"
            }
        }

        @objc func handleTap(_ recognizer: UITapGestureRecognizer) {
            guard let arView else { return }

            guard let frame = arView.session.currentFrame,
                  case .normal = frame.camera.trackingState else {
                status.wrappedValue = "Tracking ende nuk është stabil. Lëviz ngadalë dhe provo kur kamera të stabilizohet."
                return
            }

            let point = recognizer.location(in: arView)

            let result = arView.raycast(
                from: point,
                allowing: .existingPlaneGeometry,
                alignment: .horizontal
            ).first ?? arView.raycast(
                from: point,
                allowing: .estimatedPlane,
                alignment: .horizontal
            ).first

            guard let result else {
                status.wrappedValue = "Nuk u gjet sipërfaqja. Lëviz kamerën ngadalë, përmirëso ndriçimin dhe provo përsëri."
                return
            }

            removePlacedScene()

            let anchor = AnchorEntity(world: result.worldTransform)
            let intersection = IntersectionScene.make()
            selectedScenario.apply(to: intersection)
            lastAppliedScenario = selectedScenario
            anchor.addChild(intersection)
            arView.scene.addAnchor(anchor)
            placedAnchor = anchor
            placedScene = intersection
            intersection.scale = SIMD3<Float>(repeating: 0.60)
            pinchStartScale = 0.60
            restartLesson()
            isPlaced.wrappedValue = true
            status.wrappedValue = selectedScenario.subtitle + (hasLiDARMesh
                ? " · Kryqëzimi u vendos në sipërfaqe."
                : " · Kryqëzimi u vendos; LiDAR mesh nuk është i disponueshëm.")
        }

        @objc func handlePinch(_ recognizer: UIPinchGestureRecognizer) {
            guard let placedScene else { return }

            switch recognizer.state {
            case .began:
                pinchStartScale = placedScene.scale.x
            case .changed:
                let proposedScale = pinchStartScale * Float(recognizer.scale)
                let boundedScale = min(max(proposedScale, minimumSceneScale), maximumSceneScale)
                placedScene.scale = SIMD3<Float>(repeating: boundedScale)
            case .ended, .cancelled, .failed:
                let finalScale = placedScene.scale.x
                status.wrappedValue = String(
                    format: "Madhësia: %.0f%% · Kryqëzimi mbetet i ankoruar.",
                    finalScale * 100
                )
            default:
                break
            }
        }

        @objc func handleRotation(_ recognizer: UIRotationGestureRecognizer) {
            guard let placedScene else { return }

            switch recognizer.state {
            case .began:
                rotationStartOrientation = placedScene.orientation
            case .changed:
                let delta = simd_quatf(angle: Float(recognizer.rotation), axis: [0, 1, 0])
                placedScene.orientation = delta * rotationStartOrientation
            case .ended, .cancelled, .failed:
                status.wrappedValue = "Orientimi i kryqëzimit u ndryshua."
            default:
                break
            }
        }

        @objc func handlePan(_ recognizer: UIPanGestureRecognizer) {
            guard let arView, let placedAnchor, let placedScene else { return }

            switch recognizer.state {
            case .began:
                // Drag only when the user's finger starts on the virtual intersection.
                // This prevents ordinary camera exploration from being interpreted as object movement.
                let point = recognizer.location(in: arView)
                let hits = arView.hitTest(point)
                isDraggingPlacedScene = hits.contains { hit in
                    var entity: Entity? = hit.entity
                    while let current = entity {
                        if current === placedScene { return true }
                        entity = current.parent
                    }
                    return false
                }
                if isDraggingPlacedScene {
                    status.wrappedValue = "Kryqëzimi u kap. Tërhiqe në sipërfaqen e re."
                }

            case .changed:
                guard isDraggingPlacedScene else { return }
                let point = recognizer.location(in: arView)
                let result = arView.raycast(
                    from: point,
                    allowing: .existingPlaneGeometry,
                    alignment: .horizontal
                ).first ?? arView.raycast(
                    from: point,
                    allowing: .estimatedPlane,
                    alignment: .horizontal
                ).first

                guard let result else { return }
                // Move the existing world anchor; do not recreate it or parent it to the camera.
                placedAnchor.transform = Transform(matrix: result.worldTransform)
                status.wrappedValue = "Duke zhvendosur kryqëzimin në sipërfaqe."

            case .ended, .cancelled, .failed:
                if isDraggingPlacedScene {
                    status.wrappedValue = "Kryqëzimi u zhvendos dhe mbetet i ankoruar në botën reale."
                }
                isDraggingPlacedScene = false

            default:
                break
            }
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            // Allow pinch + rotation to work together; one-finger drag remains separate.
            let isTransformGesture = gestureRecognizer is UIPinchGestureRecognizer
                || gestureRecognizer is UIRotationGestureRecognizer
            let isOtherTransformGesture = otherGestureRecognizer is UIPinchGestureRecognizer
                || otherGestureRecognizer is UIRotationGestureRecognizer
            return isTransformGesture && isOtherTransformGesture
        }

        func removePlacedScene() {
            stopLesson()
            placedAnchor?.removeFromParent()
            placedAnchor = nil
            placedScene = nil
            lastAppliedScenario = nil
            pinchStartScale = 1.0
            isPlaced.wrappedValue = false
        }
    }
}
