import SwiftUI
import RealityKit
import ARKit
import Combine
import UIKit

struct ARExperienceView: UIViewRepresentable {
    let resetID: UUID
    @Binding var status: String
    @Binding var isPlaced: Bool
    @ObservedObject var session: LessonSession

    func makeCoordinator() -> Coordinator {
        Coordinator(status: $status, isPlaced: $isPlaced, session: session)
    }

    func makeUIView(context: Context) -> ARView {
        let arView = ARView(frame: .zero)
        context.coordinator.arView = arView
        arView.automaticallyConfigureSession = false
        // Keep environment lighting, but disable RealityKit's LiDAR mesh occlusion.
        // The current device test showed false mesh intersections hiding virtual geometry.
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

        // Reposition the placed intersection by dragging with one finger on the road base.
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

        // Per-frame work: badges face the camera, selection frames pulse, turn signal blinks.
        context.coordinator.updateSubscription = arView.scene.subscribe(to: SceneEvents.Update.self) { [weak coordinator = context.coordinator] event in
            coordinator?.tick(deltaTime: Float(event.deltaTime))
        }

        context.coordinator.updateStatusForCapabilities()
        return arView
    }

    func updateUIView(_ uiView: ARView, context: Context) {
        context.coordinator.status = $status
        context.coordinator.isPlaced = $isPlaced

        if context.coordinator.lastResetID != resetID {
            context.coordinator.lastResetID = resetID
            context.coordinator.removePlacedScene()
        }
        context.coordinator.syncLesson()
    }

    static func dismantleUIView(_ uiView: ARView, coordinator: Coordinator) {
        coordinator.shutdown()
        uiView.session.delegate = nil
        uiView.session.pause()
    }

    final class Coordinator: NSObject, ARSessionDelegate, UIGestureRecognizerDelegate {
        private enum RingMode {
            case hidden, idle, accepted, wrong, hint
        }

        weak var arView: ARView?
        var status: Binding<String>
        var isPlaced: Binding<Bool>
        let lesson: LessonSession
        var hasLiDARMesh = false
        var hasSmoothedDepth = false
        var hasPersonSegmentation = false
        var lastResetID = UUID()
        var updateSubscription: Cancellable?

        private var placedAnchor: AnchorEntity?
        private var placedScene: Entity?
        private var lastAppliedScenario: ARScenario?
        private var lastRestartToken: UUID?
        private var lastHintToken: UUID?
        private var pinchStartScale: Float = 0.60
        private var isDraggingPlacedScene = false
        private var rotationStartOrientation = simd_quatf(angle: 0, axis: [0, 1, 0])
        private let minimumSceneScale: Float = 0.25
        private let maximumSceneScale: Float = 2.0
        private var meshAnchorIDs = Set<UUID>()
        // Shared depth snapshot for the upcoming GPU occlusion pass.
        private let depthFrameStore = RealWorldDepthFrameStore()
        private var lastDiagnosticsUpdate = Date.distantPast

        // Lesson visuals
        private var elapsed: Float = 0
        private var rings: [String: Entity] = [:]
        private var ringModes: [String: RingMode] = [:]
        private var badges: [String: Entity] = [:]
        private var blinkers: [Entity] = []
        private var lessonTasks: [Task<Void, Never>] = []
        private let overtake = OvertakeDirector()
        private let driver = DriverViewController()
        private var lastDriverName: String?
        private var lastBlinkOn = false

        init(status: Binding<String>, isPlaced: Binding<Bool>, session: LessonSession) {
            self.status = status
            self.isPlaced = isPlaced
            self.lesson = session
        }

        func shutdown() {
            driver.hide()
            overtake.stop()
            cancelLessonTasks()
            updateSubscription?.cancel()
            updateSubscription = nil
        }

        func updateStatusForCapabilities() {
            status.wrappedValue = "Lëviz telefonin ngadalë për të skanuar sipërfaqen."
        }

        // MARK: - Lesson state <-> scene

        /// Called on every SwiftUI update: re-lays the scene when the lesson or restart token changed.
        func syncLesson() {
            guard let placedScene else { return }
            if lastAppliedScenario != lesson.scenario || lastRestartToken != lesson.restartToken {
                resetLessonVisuals(on: placedScene)
            }
            if lastDriverName != lesson.driverView {
                lastDriverName = lesson.driverView
                if let name = lesson.driverView, let arView {
                    driver.show(vehicle: name, sourceRoot: placedScene, host: arView, environment: lesson.environment)
                } else {
                    driver.hide()
                }
            }
            if lastHintToken != lesson.hintToken {
                lastHintToken = lesson.hintToken
                showHint(names: lesson.hintNames)
            }
        }

        private func cancelLessonTasks() {
            lessonTasks.forEach { $0.cancel() }
            lessonTasks.removeAll()
        }

        private func resetLessonVisuals(on root: Entity) {
            cancelLessonTasks()
            overtake.stop()
            let scenario = lesson.scenario
            scenario.apply(to: root)
            lesson.environment.apply(to: root)
            IntersectionScene.shuffleDecor(in: root)
            if scenario == .overtaking { overtake.start(in: root) }
            lastAppliedScenario = scenario
            lastRestartToken = lesson.restartToken
            lastHintToken = lesson.hintToken

            badges.removeAll()
            rings.removeAll()
            ringModes.removeAll()
            blinkers.removeAll()

            for participant in scenario.participants {
                guard let entity = root.findRecursively(named: participant.name),
                      let ring = entity.findRecursively(named: "TapRing") else { continue }
                rings[participant.name] = ring
                setRing(participant.name, .idle)
            }
            if let name = scenario.blinkingVehicle,
               let blinker = root.findRecursively(named: name)?.findRecursively(named: "Blinker") {
                blinkers = [blinker]
            }
        }

        private func setRing(_ name: String, _ mode: RingMode) {
            guard let ring = rings[name] else { return }
            ringModes[name] = mode
            ring.isEnabled = (mode != .hidden)
            let color: UIColor
            switch mode {
            case .hidden, .idle: color = IntersectionScene.mint
            case .accepted: color = UIColor(red: 0.20, green: 0.90, blue: 0.40, alpha: 1)
            case .wrong: color = UIColor(red: 1.0, green: 0.25, blue: 0.20, alpha: 1)
            case .hint: color = UIColor(red: 1.0, green: 0.80, blue: 0.10, alpha: 1)
            }
            for child in ring.children {
                (child as? ModelEntity)?.model?.materials = [UnlitMaterial(color: color)]
            }
            if mode != .idle && mode != .hint { ring.scale = SIMD3<Float>(repeating: 1) }
        }

        private func showHint(names: [String]) {
            for name in names { setRing(name, .hint) }
            let task = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 2_800_000_000)
                guard !Task.isCancelled, let self else { return }
                for name in names where self.ringModes[name] == .hint { self.setRing(name, .idle) }
            }
            lessonTasks.append(task)
        }

        /// Per-frame update (main thread).
        func tick(deltaTime: Float) {
            elapsed += deltaTime
            guard let arView else { return }
            driver.mirror()

            let camera = arView.cameraTransform.translation
            for badge in badges.values {
                let position = badge.position(relativeTo: nil)
                // Look AWAY from the camera so the badge's +Z face (the number) points at the viewer.
                badge.look(at: position + (position - camera), from: position, relativeTo: nil)
            }

            let idlePulse = 1 + 0.07 * sin(elapsed * 4.5)
            let hintPulse = 1 + 0.16 * sin(elapsed * 9)
            for (name, ring) in rings {
                switch ringModes[name] ?? .hidden {
                case .idle: ring.scale = SIMD3<Float>(idlePulse, 1, idlePulse)
                case .hint: ring.scale = SIMD3<Float>(hintPulse, 1, hintPulse)
                default: break
                }
            }

            if !blinkers.isEmpty {
                let on = Int(elapsed * 2.6) % 2 == 0
                for blinker in blinkers { blinker.isEnabled = on }
                if on != lastBlinkOn {
                    lastBlinkOn = on
                    Task { @MainActor in SoundManager.shared.play("tick", volume: 0.45) }
                }
            }
        }

        // MARK: - Tapping a vehicle or pedestrian

        private func lessonTargetName(at point: CGPoint) -> String? {
            guard let arView else { return nil }
            for hit in arView.hitTest(point, query: .all, mask: .all) {
                var entity: Entity? = hit.entity
                while let current = entity {
                    if current.name.hasPrefix("Vehicle_") || current.name.hasPrefix("Pedestrian_") {
                        return current.name
                    }
                    entity = current.parent
                }
            }
            return nil
        }

        @MainActor
        private func processTap(on name: String) {
            guard let root = placedScene else { return }
            let scenario = lesson.scenario
            let tapTime = overtake.cycleTime

            // Overtaking: the tap is right only while the oncoming lane stays free for the whole manoeuvre.
            if scenario == .overtaking, name == "Vehicle_Overtake", lesson.phase == .answering,
               !lesson.accepted.contains(name), !overtake.isSafeNow() {
                lesson.registerMistake("Korsia përballë nuk është e lirë për gjithë manovrën. Prit të kalojë automjeti që vjen.")
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                SoundManager.shared.play("horn")
                setRing(name, .wrong)
                if let entity = root.findRecursively(named: name) { shake(entity) }
                lessonTasks.append(Task { @MainActor [weak self] in
                    try? await Task.sleep(nanoseconds: 900_000_000)
                    guard !Task.isCancelled, let self, self.ringModes[name] == .wrong else { return }
                    self.setRing(name, .idle)
                })
                return
            }

            switch lesson.handleTap(name) {
            case .ignored:
                break

            case .tooEarly:
                UINotificationFeedbackGenerator().notificationOccurred(.warning)
                SoundManager.shared.play("blip_low")

            case .wrong:
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                SoundManager.shared.play("horn_short")
                setRing(name, .wrong)
                if let entity = root.findRecursively(named: name) { shake(entity) }
                let task = Task { @MainActor [weak self] in
                    try? await Task.sleep(nanoseconds: 900_000_000)
                    guard !Task.isCancelled, let self, self.ringModes[name] == .wrong else { return }
                    self.setRing(name, .idle)
                }
                lessonTasks.append(task)

            case .accepted(let order, let completedRank, let isLast):
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                SoundManager.shared.play("tap_ok")
                if name.hasPrefix("Vehicle_") { SoundManager.shared.play("engine_drive", volume: 0.5) }
                setRing(name, .accepted)
                if scenario == .overtaking { overtake.freeze() }

                if let host = root.findRecursively(named: name) {
                    let badge = IntersectionScene.makeBadge(number: order)
                    badge.position = [0, name.hasPrefix("Vehicle_") ? 0.14 : 0.13, 0]
                    host.addChild(badge)
                    badges[name] = badge
                }

                lessonTasks.append(Task { @MainActor in
                    if scenario == .overtaking {
                        await OvertakeScene.overtake(in: root, tapTime: tapTime)
                    } else {
                        await scenario.depart(name, in: root)
                    }
                })

                if completedRank == 0 && scenario == .trafficLights {
                    lessonTasks.append(Task { @MainActor in
                        await scenario.changeSignals(in: root)
                    })
                }

                if isLast {
                    lessonTasks.append(Task { @MainActor [weak self] in
                        try? await Task.sleep(nanoseconds: UInt64(scenario.finishDelay * 1_000_000_000))
                        guard !Task.isCancelled, let self else { return }
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        SoundManager.shared.play("success")
                        self.lesson.showResult()
                    })
                }
            }
        }

        /// Short left-right wobble to show a refused choice.
        @MainActor
        private func shake(_ entity: Entity) {
            guard let parent = entity.parent else { return }
            let home = entity.transform
            let task = Task { @MainActor in
                for offset: Float in [0.008, -0.008, 0.005, -0.005, 0] {
                    var target = home
                    target.translation += entity.orientation.act(SIMD3<Float>(offset, 0, 0))
                    entity.move(to: target, relativeTo: parent, duration: 0.06, timingFunction: .linear)
                    try? await Task.sleep(nanoseconds: 65_000_000)
                    if Task.isCancelled { return }
                }
                entity.move(to: home, relativeTo: parent, duration: 0.05, timingFunction: .linear)
            }
            lessonTasks.append(task)
        }

        // MARK: - AR session delegate

        func session(_ session: ARSession, didAdd anchors: [ARAnchor]) {
            for anchor in anchors {
                if anchor is ARMeshAnchor {
                    meshAnchorIDs.insert(anchor.identifier)
                }
            }
        }

        func session(_ session: ARSession, didRemove anchors: [ARAnchor]) {
            for anchor in anchors {
                meshAnchorIDs.remove(anchor.identifier)
            }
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
                    trackingDescription = "nevojitet më shumë dritë ose detaje"
                case .relocalizing:
                    trackingDescription = "duke rikthyer pozicionin"
                @unknown default:
                    trackingDescription = "tracking i kufizuar"
                }
            }

            let now = Date()
            guard now.timeIntervalSince(lastDiagnosticsUpdate) >= 1.0 else { return }
            lastDiagnosticsUpdate = now

            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                let placementDescription = self.isPlaced.wrappedValue
                    ? "Kryqëzimi i ankoruar"
                    : "Duke skanuar sipërfaqen"
                self.status.wrappedValue = "\(placementDescription) · \(trackingDescription)"
            }
        }

        func session(_ session: ARSession, didFailWithError error: Error) {
            let message = "ARKit raportoi gabim: \(error.localizedDescription)"
            DispatchQueue.main.async { [weak self] in
                self?.status.wrappedValue = message
                self?.isPlaced.wrappedValue = false
                self?.lesson.setPlaced(false)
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
            arView.session.run(configuration, options: [])
            DispatchQueue.main.async { [weak self] in
                self?.status.wrappedValue = "AR po rikthen tracking-un. Mbaje telefonin të palëvizshëm për pak çaste."
            }
        }

        // MARK: - Gestures

        @objc func handleTap(_ recognizer: UITapGestureRecognizer) {
            guard let arView else { return }
            let point = recognizer.location(in: arView)

            // Once placed, taps are lesson answers.
            if placedScene != nil {
                if let name = lessonTargetName(at: point) {
                    Task { @MainActor [weak self] in self?.processTap(on: name) }
                }
                return
            }

            guard let frame = arView.session.currentFrame,
                  case .normal = frame.camera.trackingState else {
                status.wrappedValue = "Tracking ende nuk është stabil. Lëviz ngadalë dhe provo kur kamera të stabilizohet."
                return
            }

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
            anchor.addChild(intersection)
            arView.scene.addAnchor(anchor)
            placedAnchor = anchor
            placedScene = intersection
            intersection.scale = SIMD3<Float>(repeating: 0.60)
            pinchStartScale = 0.60
            isPlaced.wrappedValue = true
            lesson.setPlaced(true)
            Task { @MainActor in SoundManager.shared.play("place") }
            resetLessonVisuals(on: intersection)
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            status.wrappedValue = "Kryqëzimi u vendos."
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
            case .changed:
                // UIKit counts clockwise (as seen on screen) as positive. Seen from above,
                // clockwise is a NEGATIVE turn about +Y, so the sign is flipped. The rotation is
                // applied incrementally, so the scene follows the fingers exactly.
                let step = simd_quatf(angle: -Float(recognizer.rotation), axis: [0, 1, 0])
                placedScene.orientation = step * placedScene.orientation
                recognizer.rotation = 0
            case .ended, .cancelled, .failed:
                // Gentle magnet: within 8 degrees of a right angle it snaps, so the road lines up
                // with the table edges.
                let yaw = atan2(2 * (placedScene.orientation.real * placedScene.orientation.imag.y),
                                1 - 2 * placedScene.orientation.imag.y * placedScene.orientation.imag.y)
                let quarter = Float.pi / 2
                let snapped = (yaw / quarter).rounded() * quarter
                if abs(yaw - snapped) < 8 * Float.pi / 180 {
                    var target = placedScene.transform
                    target.rotation = simd_quatf(angle: snapped, axis: [0, 1, 0])
                    placedScene.move(to: target, relativeTo: placedScene.parent, duration: 0.15, timingFunction: .easeInOut)
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
                status.wrappedValue = "Orientimi i kryqëzimit u ndryshua."
            default:
                break
            }
        }

        /// Point where the finger's ray meets the horizontal plane through the anchor.
        private func worldPoint(at point: CGPoint, planeY: Float) -> SIMD3<Float>? {
            guard let arView, let ray = arView.ray(through: point), abs(ray.direction.y) > 0.0001 else { return nil }
            let t = (planeY - ray.origin.y) / ray.direction.y
            guard t > 0 else { return nil }
            return ray.origin + ray.direction * t
        }

        private var dragOffset = SIMD3<Float>(repeating: 0)

        @objc func handlePan(_ recognizer: UIPanGestureRecognizer) {
            guard let arView, let placedAnchor, let placedScene else { return }
            let anchorWorld = placedAnchor.position(relativeTo: nil)

            switch recognizer.state {
            case .began:
                // Drag only when the finger starts on the base of the scene (a ray test against the
                // table plane, because the base has no collision shape) and not on a vehicle or
                // pedestrian: those are answer buttons.
                let point = recognizer.location(in: arView)
                var onBase = false
                if let hit = worldPoint(at: point, planeY: anchorWorld.y) {
                    let local = placedScene.convert(position: hit, from: nil)
                    onBase = abs(local.x) < 0.62 && abs(local.z) < 0.62
                    dragOffset = anchorWorld - hit
                }
                isDraggingPlacedScene = onBase && lessonTargetName(at: point) == nil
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
                // Keep the grab point under the finger (no jump) and keep the anchor's own orientation.
                let hit = SIMD3<Float>(result.worldTransform.columns.3.x,
                                       result.worldTransform.columns.3.y,
                                       result.worldTransform.columns.3.z)
                placedAnchor.setPosition(hit + SIMD3<Float>(dragOffset.x, 0, dragOffset.z), relativeTo: nil)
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
            driver.hide()
            lastDriverName = nil
            overtake.stop()
            cancelLessonTasks()
            placedAnchor?.removeFromParent()
            placedAnchor = nil
            placedScene = nil
            lastAppliedScenario = nil
            lastRestartToken = nil
            badges.removeAll()
            rings.removeAll()
            ringModes.removeAll()
            blinkers.removeAll()
            pinchStartScale = 0.60
            isPlaced.wrappedValue = false
        }
    }
}
