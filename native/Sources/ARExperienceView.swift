// ======================================================================
// ARExperienceView.swift
// Zemra e AR-it. Lidh ARKit/RealityKit me SwiftUI.
// 1. makeUIView: nis sesionin ARKit (gjen sipërfaqe horizontale, LiDAR mesh kur ka).
// 2. handleTap: prekja e parë vendos kryqëzimin në tavolinë (raycast), prekjet e tjera janë përgjigje.
// 3. processTap: e dërgon përgjigjen te LessonSession dhe shfaq pasojën (makina kalon / kartë "Jo ende" / pothuajse përplasje).
// 4. tick: thirret në çdo kornizë (rreth 60 herë në sekondë) për animacionet dhe gjestet.
// Coordinator është "truri" që merr ngjarjet nga ARKit (anchors, frames) dhe nga prekjet.
// ======================================================================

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

    // SHPJEGIM: konfigurimi i ARKit. planeDetection gjen tavolinën; sceneReconstruction (LiDAR) jep mesh-in
    // e dhomës për occlusion; personSegmentation lejon që dora të fshehë skenën.
    func makeUIView(context: Context) -> ARView {
        let arView = ARView(frame: .zero)
        context.coordinator.arView = arView
        arView.automaticallyConfigureSession = false
        // SHËNIM: occlusion-i i RealityKit mbetet i fikur, sepse priste skenën gabimisht. Në vend të tij
        // përdorim OcclusionManager, që e filtron mesh-in (tavolina nuk e fsheh më kryqëzimin).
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

        // Apple's standard scanning guide (the animated phone) until a horizontal surface is found.
        let coaching = ARCoachingOverlayView()
        coaching.session = arView.session
        coaching.goal = .horizontalPlane
        coaching.activatesAutomatically = true
        coaching.frame = arView.bounds
        coaching.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        arView.addSubview(coaching)

        let tap = UITapGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleTap(_:))
        )
        tap.numberOfTouchesRequired = 1
        tap.numberOfTapsRequired = 1
        arView.addGestureRecognizer(tap)

        // Finger move/rotate/pinch were removed on purpose: repositioning uses the adjust panel buttons.

        // Per-frame work: badges face the camera, selection frames pulse, turn signal blinks.
        context.coordinator.updateSubscription = arView.scene.subscribe(to: SceneEvents.Update.self) { [weak coordinator = context.coordinator] event in
            coordinator?.tick(deltaTime: Float(event.deltaTime))
        }

        context.coordinator.updateStatusForCapabilities()
        return arView
    }

    func updateUIView(_ uiView: ARView, context: Context) {
        if context.coordinator.isTracingUpdates { CrashTrail.mark("updateUIView") }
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
            case hidden, idle, accepted, wrong, hint, driver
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
        private var lastAdjustToken: UUID?
        private var highlightedDriver: String?
        private var lastReplayToken: UUID?
        private var lastExplainStep: Int?
        private var cards: [Entity] = []
        private var transientCard: Entity?
        lazy var occlusion = OcclusionManager(arView: arView)
        private var lastStreetLevel = false
        private var savedSceneTransform: Transform?
        // Hand gestures
        private let handTracker = HandGestureTracker()
        private var handPose: HandGestureTracker.Pose = .none
        private var handTarget: String?
        private var handPoseSince = Date()
        private var handCooldownUntil = Date.distantPast
        private var handCursor: CAShapeLayer?
        private var framesAfterPlacement = -1
        var isTracingUpdates: Bool { framesAfterPlacement >= 0 }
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
        private var sirenLamps: [(Entity, Entity)] = []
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
            if isTracingUpdates { CrashTrail.mark("syncLesson") }
            if lastAppliedScenario != lesson.scenario || lastRestartToken != lesson.restartToken {
                resetLessonVisuals(on: placedScene)
            }
            if lastDriverName != lesson.driverView {
                lastDriverName = lesson.driverView
                if let name = lesson.driverView, let arView {
                    if let old = highlightedDriver, ringModes[old] == .driver { setRing(old, .idle) }
                    driver.show(vehicle: name, sourceRoot: placedScene, host: arView, environment: lesson.environment)
                    highlightedDriver = name
                    setRing(name, .driver)
                } else {
                    driver.hide()
                    if let old = highlightedDriver, ringModes[old] == .driver { setRing(old, .idle) }
                    highlightedDriver = nil
                }
            }
            if let command = lesson.adjust, lastAdjustToken != lesson.adjustToken {
                lastAdjustToken = lesson.adjustToken
                applyAdjust(command)
            }
            if lastHintToken != lesson.hintToken {
                lastHintToken = lesson.hintToken
                showHint(names: lesson.hintNames)
            }
            if lastReplayToken != lesson.replayToken {
                let first = lastReplayToken == nil
                lastReplayToken = lesson.replayToken
                if !first {
                    Task { @MainActor [weak self] in self?.runReplay() }
                }
            }
            if lastStreetLevel != lesson.streetLevel {
                lastStreetLevel = lesson.streetLevel
                setStreetLevel(lesson.streetLevel)
            }
            if !lesson.handGestures { hideHandCursor() }
            occlusion.setEnabled(lesson.occlusion)
            if lastExplainStep != lesson.explainStep {
                lastExplainStep = lesson.explainStep
                let step = lesson.explainStep
                Task { @MainActor [weak self] in self?.showExplanation(step: step) }
            }
        }

        // MARK: - Explanation in AR (step by step, cards floating above the road users)

        private func removeCards() {
            cards.forEach { $0.removeFromParent() }
            cards.removeAll()
            transientCard = nil
        }

        @MainActor
        private func addCard(_ card: Entity, at position: SIMD3<Float>, in root: Entity) {
            card.position = position
            root.addChild(card)
            cards.append(card)
        }

        @MainActor
        private func showExplanation(step: Int?) {
            guard let root = placedScene else { return }
            removeCards()
            guard let step else { return }
            let scenario = lesson.scenario
            cancelLessonTasks()
            scenario.apply(to: root)
            badges.removeAll()
            let order = lesson.explainOrder
            let arrows = root.findRecursively(named: "RouteArrows")

            if step == 0 {
                for name in rings.keys { setRing(name, .idle) }
                let rule = scenario.rule.replacingOccurrences(of: "Rregulli: ", with: "")
                addCard(IntersectionScene.makeCard(title: "Rregulli", body: rule, color: IntersectionScene.mint, width: 0.30),
                        at: [0, 0.26, 0], in: root)
                return
            }
            guard step - 1 < order.count else { return }
            let current = order[step - 1]

            // Those who already passed are gone; the current one is highlighted; the rest still wait.
            for passed in order.prefix(step - 1) {
                root.findRecursively(named: passed.name)?.isEnabled = false
                setRing(passed.name, .hidden)
            }
            for waiting in order.dropFirst(step) { setRing(waiting.name, .idle) }
            setRing(current.name, .accepted)
            arrows?.children.forEach { $0.isEnabled = ($0.name == "Route_\(current.name)") }
            scenario.setSignals(changed: scenario == .trafficLights && current.rank > 0, in: root)

            guard let host = root.findRecursively(named: current.name) else { return }
            let badge = IntersectionScene.makeBadge(number: step)
            badge.position = [0, current.name.hasPrefix("Vehicle_") ? 0.14 : 0.13, 0]
            host.addChild(badge)
            badges[current.name] = badge
            let title = (step - 1 < LessonSession.ordinals.count ? LessonSession.ordinals[step - 1] : "\(step).") + " kalon"
            addCard(IntersectionScene.makeCard(title: title, body: current.why,
                                               color: UIColor(red: 0.20, green: 0.90, blue: 0.40, alpha: 1)),
                    at: host.position(relativeTo: root) + [0, 0.25, 0], in: root)

            // Let the student see it drive after reading.
            lessonTasks.append(Task { @MainActor in
                try? await Task.sleep(nanoseconds: 1_800_000_000)
                guard !Task.isCancelled else { return }
                if current.name.hasPrefix("Vehicle_") { SpatialSound.play("engine_drive", on: host, gain: -4) }
                await scenario.depart(current.name, in: root)
            })
        }

        /// Short-lived card above a road user right after a tap: why it is right, or why not yet.
        @MainActor
        private func flashCard(over name: String, title: String, body: String, color: UIColor, seconds: Double) {
            guard let root = placedScene, let entity = root.findRecursively(named: name), !body.isEmpty else { return }
            if let old = transientCard {
                old.removeFromParent()
                cards.removeAll { $0 === old }
            }
            let card = IntersectionScene.makeCard(title: title, body: body, color: color)
            addCard(card, at: entity.position(relativeTo: root) + [0, 0.25, 0], in: root)
            transientCard = card
            lessonTasks.append(Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                card.removeFromParent()
                self?.cards.removeAll { $0 === card }
            })
        }

        // MARK: - Replay of the correct order

        /// Puts everyone back and lets them go in the correct order, with the order numbers on top.
        @MainActor
        private func runReplay() {
            guard let root = placedScene else { return }
            let scenario = lesson.scenario
            guard scenario != .overtaking else { return }
            cancelLessonTasks()
            scenario.apply(to: root)
            root.findRecursively(named: "RouteArrows")?.isEnabled = false
            badges.removeAll()
            for name in rings.keys { setRing(name, .idle) }

            let groups = Dictionary(grouping: scenario.participants, by: { $0.rank }).sorted { $0.key < $1.key }
            lessonTasks.append(Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 700_000_000)
                var order = 0
                for (rank, members) in groups {
                    guard !Task.isCancelled, let self else { return }
                    for member in members {
                        order += 1
                        self.setRing(member.name, .accepted)
                        if let host = root.findRecursively(named: member.name) {
                            let badge = IntersectionScene.makeBadge(number: order)
                            badge.position = [0, member.name.hasPrefix("Vehicle_") ? 0.14 : 0.13, 0]
                            host.addChild(badge)
                            self.badges[member.name] = badge
                            if member.name.hasPrefix("Vehicle_") { SpatialSound.play("engine_drive", on: host, gain: -4) }
                        }
                        let name = member.name
                        self.lessonTasks.append(Task { @MainActor in await scenario.depart(name, in: root) })
                    }
                    if rank == 0 && scenario == .trafficLights {
                        self.lessonTasks.append(Task { @MainActor in await scenario.changeSignals(in: root) })
                    }
                    let wait = (members.map { $0.clearDelay }.max() ?? 1.9) + 0.5
                    try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                }
            })
        }

        // MARK: - Consequence of a wrong choice

        /// The wrongly chosen vehicle pulls into the junction, the one with priority does too, both brake hard
        /// with a horn, then roll back. A near miss is remembered far better than a red ring.
        @MainActor
        private func nearMiss(wrong: String, in root: Entity) {
            let blocker = lesson.nextNames().first { $0.hasPrefix("Vehicle_") }
            lurch(wrong, distance: 0.075, in: root)
            if let blocker {
                lurch(blocker, distance: 0.05, in: root)
                setRing(blocker, .hint)
            }
            let hornSource = root.findRecursively(named: blocker ?? wrong)
            lessonTasks.append(Task { @MainActor in
                try? await Task.sleep(nanoseconds: 380_000_000)
                SpatialSound.play("horn", on: hornSource)
                UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
            })
            lessonTasks.append(Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 1_700_000_000)
                guard !Task.isCancelled, let self else { return }
                if self.ringModes[wrong] == .wrong { self.setRing(wrong, .idle) }
                if let blocker, self.ringModes[blocker] == .hint { self.setRing(blocker, .idle) }
            })
        }

        @MainActor
        // SHPJEGIM: "pothuajse përplasja" pas një gabimi: makina hyn pak në kryqëzim dhe frenon fort.
        private func lurch(_ name: String, distance: Float, in root: Entity) {
            guard let spec = IntersectionScene.spec(named: name),
                  let entity = root.findRecursively(named: name), let parent = entity.parent else { return }
            var home = entity.transform
            home.translation = spec.waitPosition
            home.rotation = IntersectionScene.orientation(heading: spec.heading)
            var out = home
            out.translation += SIMD3<Float>(spec.heading.x, 0, spec.heading.y) * distance
            entity.move(to: out, relativeTo: parent, duration: 0.42, timingFunction: .easeIn)
            lessonTasks.append(Task { @MainActor in
                try? await Task.sleep(nanoseconds: 1_050_000_000)
                guard !Task.isCancelled else { return }
                entity.move(to: home, relativeTo: parent, duration: 0.8, timingFunction: .easeInOut)
            })
        }

        // MARK: - "Hyr në kryqëzim" (street level)

        /// Grows the scene around the user so they stand on the south-west pavement looking into the junction.
        private func setStreetLevel(_ on: Bool) {
            guard let scene = placedScene, let anchor = placedAnchor, let arView else { return }
            if on {
                savedSceneTransform = scene.transform
                let scale: Float = 6
                let camera = arView.cameraTransform
                let cameraLocal = anchor.convert(position: camera.translation, from: nil)
                let column = camera.matrix.columns.2
                let forward = anchor.convert(direction: SIMD3<Float>(-column.x, -column.y, -column.z), from: nil)
                let viewer = SIMD3<Float>(-0.24, 0, 0.27)
                let toCentre = -viewer
                let theta = atan2(forward.x, forward.z) - atan2(toCentre.x, toCentre.z)
                let rotation = simd_quatf(angle: theta, axis: [0, 1, 0])
                let floor = SIMD3<Float>(cameraLocal.x, 0, cameraLocal.z)
                let target = Transform(scale: SIMD3<Float>(repeating: scale), rotation: rotation,
                                       translation: floor - rotation.act(viewer * scale))
                scene.move(to: target, relativeTo: anchor, duration: 1.4, timingFunction: .easeInOut)
            } else if let saved = savedSceneTransform {
                scene.move(to: saved, relativeTo: anchor, duration: 1.2, timingFunction: .easeInOut)
                savedSceneTransform = nil
            }
        }

        // MARK: - Hand gestures

        private func handleHand(_ reading: HandGestureTracker.Reading) {
            guard lesson.handGestures, placedScene != nil else { hideHandCursor(); return }
            let now = Date()
            var target: String?
            if reading.pose == .pointing, let tip = reading.indexTip { target = lessonTargetName(at: tip) }

            if reading.pose != handPose || target != handTarget {
                handPose = reading.pose
                handTarget = target
                handPoseSince = now
            }
            let held = now.timeIntervalSince(handPoseSince)
            let cooling = now < handCooldownUntil

            switch reading.pose {
            case .openPalm:
                drawHandCursor(at: reading.indexTip, progress: cooling ? 0 : min(held / 0.9, 1), palm: true)
                if !cooling && held >= 0.9 && lesson.phase != .scanning {
                    handCooldownUntil = now.addingTimeInterval(1.6)
                    handPoseSince = now
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    lesson.requestAdvance()
                }
            case .pointing:
                drawHandCursor(at: reading.indexTip, progress: (cooling || target == nil) ? 0 : min(held / 0.6, 1), palm: false)
                if !cooling, let target, held >= 0.6, lesson.phase == .answering {
                    handCooldownUntil = now.addingTimeInterval(1.0)
                    handPoseSince = now
                    Task { @MainActor [weak self] in self?.processTap(on: target) }
                }
            case .none:
                hideHandCursor()
            }
        }

        private func drawHandCursor(at point: CGPoint?, progress: Double, palm: Bool) {
            guard let arView, let point else { hideHandCursor(); return }
            let layer: CAShapeLayer
            if let existing = handCursor {
                layer = existing
            } else {
                layer = CAShapeLayer()
                layer.fillColor = UIColor.white.withAlphaComponent(0.18).cgColor
                layer.lineWidth = 4
                layer.lineCap = .round
                arView.layer.addSublayer(layer)
                handCursor = layer
            }
            let radius: CGFloat = palm ? 30 : 20
            let path = UIBezierPath(arcCenter: point, radius: radius, startAngle: -.pi / 2,
                                    endAngle: -.pi / 2 + CGFloat(max(progress, 0.02)) * 2 * .pi, clockwise: true)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.strokeColor = (palm ? UIColor.white : UIColor(red: 0.23, green: 0.82, blue: 0.66, alpha: 1)).cgColor
            layer.path = path.cgPath
            layer.isHidden = false
            CATransaction.commit()
        }

        private func hideHandCursor() {
            handCursor?.isHidden = true
        }

        private func cancelLessonTasks() {
            lessonTasks.forEach { $0.cancel() }
            lessonTasks.removeAll()
        }

        private func resetLessonVisuals(on root: Entity) {
            cancelLessonTasks()
            removeCards()
            overtake.stop()
            let scenario = lesson.scenario
            CrashTrail.mark("Skenari \(scenario.rawValue): apply")
            scenario.apply(to: root)
            CrashTrail.mark("Skenari: mjedisi \(lesson.environment.label)")
            lesson.environment.apply(to: root)
            IntersectionScene.shuffleDecor(in: root)
            CrashTrail.mark("Skenari: dekori gati")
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
            sirenLamps.removeAll()
            if scenario == .emergency,
               let siren = root.findRecursively(named: ARScenario.mapped("Vehicle_West"))?.findRecursively(named: "Siren"),
               let lampA = siren.findRecursively(named: "SirenA"), let lampB = siren.findRecursively(named: "SirenB") {
                sirenLamps = [(lampA, lampB)]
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
            case .driver: color = UIColor(red: 0.20, green: 0.55, blue: 1.0, alpha: 1)
            }
            for child in ring.children {
                (child as? ModelEntity)?.model?.materials = [UnlitMaterial(color: color)]
            }
            if mode != .idle && mode != .hint && mode != .driver { ring.scale = SIMD3<Float>(repeating: 1) }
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
        // SHPJEGIM: thirret në çdo kornizë. Përditëson animacionet e parakalimit, kartat që kthehen nga kamera dhe gjestet.
        func tick(deltaTime: Float) {
            elapsed += deltaTime
            guard let arView else { return }
            if framesAfterPlacement >= 0 {
                framesAfterPlacement += 1
                if framesAfterPlacement <= 12 || framesAfterPlacement % 20 == 0 {
                    CrashTrail.mark("Kuadri \(framesAfterPlacement) pas vendosjes")
                }
                if framesAfterPlacement > 120 { framesAfterPlacement = -1 }
            }
            driver.mirror(host: arView, sceneRoot: placedScene)

            let camera = arView.cameraTransform.translation
            for card in cards {
                let position = card.position(relativeTo: nil)
                card.look(at: position + (position - camera), from: position, relativeTo: nil)
            }
            for badge in badges.values {
                let position = badge.position(relativeTo: nil)
                // Look AWAY from the camera so the badge's +Z face (the number) points at the viewer.
                badge.look(at: position + (position - camera), from: position, relativeTo: nil)
            }

            let idlePulse = 1 + 0.07 * sin(elapsed * 4.5)
            let hintPulse = 1 + 0.16 * sin(elapsed * 9)
            for (name, ring) in rings {
                switch ringModes[name] ?? .hidden {
                case .idle, .driver: ring.scale = SIMD3<Float>(idlePulse, 1, idlePulse)
                case .hint: ring.scale = SIMD3<Float>(hintPulse, 1, hintPulse)
                default: break
                }
            }

            let sirenOn = Int(elapsed * 6) % 2 == 0
            for (lampA, lampB) in sirenLamps {
                lampA.isEnabled = sirenOn
                lampB.isEnabled = !sirenOn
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

        // SHPJEGIM: nga pika 2D e ekranit gjen entitetin 3D të prekur (hit test) dhe kthen emrin e makinës/këmbësorit.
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
        // SHPJEGIM: përgjigja e studentit. LessonSession vendos nëse është e saktë; këtu shfaqim pasojën:
        // saktë = makina kalon me numër; gabim = kartë e kuqe, bori, dridhje dhe pothuajse përplasje (lurch).
        private func processTap(on name: String) {
            guard let root = placedScene else { return }
            let scenario = lesson.scenario
            let tapTime = overtake.cycleTime

            // Overtaking: the tap is right only while the oncoming lane stays free for the whole manoeuvre.
            if scenario == .overtaking, name == "Vehicle_Overtake", lesson.phase == .answering,
               !lesson.accepted.contains(name), !overtake.isSafeNow() {
                lesson.registerMistake("Korsia përballë nuk është e lirë për gjithë manovrën. Prit të kalojë automjeti që vjen.")
                flashCard(over: name, title: "Jo tani", body: "Automjeti përballë do të ishte në korsinë tënde gjatë manovrës.",
                          color: UIColor(red: 1.0, green: 0.35, blue: 0.25, alpha: 1), seconds: 3.0)
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                SpatialSound.play("horn", on: root.findRecursively(named: "Oncoming_0"))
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

            case .wrong(let reason):
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                setRing(name, .wrong)
                flashCard(over: name, title: "Jo ende", body: reason,
                          color: UIColor(red: 1.0, green: 0.35, blue: 0.25, alpha: 1), seconds: 3.2)
                if name.hasPrefix("Vehicle_") {
                    nearMiss(wrong: name, in: root)
                } else {
                    SpatialSound.play("horn_short", on: root.findRecursively(named: name))
                    if let entity = root.findRecursively(named: name) { shake(entity) }
                    let task = Task { @MainActor [weak self] in
                        try? await Task.sleep(nanoseconds: 900_000_000)
                        guard !Task.isCancelled, let self, self.ringModes[name] == .wrong else { return }
                        self.setRing(name, .idle)
                    }
                    lessonTasks.append(task)
                }

            case .accepted(let order, let completedRank, let isLast):
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                SoundManager.shared.play("tap_ok")
                if name.hasPrefix("Vehicle_") { SpatialSound.play("engine_drive", on: root.findRecursively(named: name), gain: -4) }
                if scenario == .emergency && name == ARScenario.mapped("Vehicle_West") {
                    SpatialSound.play("siren", on: root.findRecursively(named: name))
                }
                root.findRecursively(named: "Route_\(name)")?.isEnabled = false
                setRing(name, .accepted)
                if let why = scenario.participants.first(where: { $0.name == name })?.why {
                    flashCard(over: name, title: "Saktë", body: why,
                              color: UIColor(red: 0.20, green: 0.90, blue: 0.40, alpha: 1), seconds: 2.6)
                }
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
            updateOcclusion(anchors)
        }

        func session(_ session: ARSession, didUpdate anchors: [ARAnchor]) {
            updateOcclusion(anchors)
        }

        func session(_ session: ARSession, didRemove anchors: [ARAnchor]) {
            for anchor in anchors {
                meshAnchorIDs.remove(anchor.identifier)
            }
            occlusion.remove(anchors)
        }

        /// Occluders are only needed once the scene is placed (they need the height of its surface).
        private func updateOcclusion(_ anchors: [ARAnchor], force: Bool = false) {
            guard lesson.occlusion, let anchor = placedAnchor else { return }
            occlusion.update(anchors, planeY: anchor.position(relativeTo: nil).y, force: force)
        }

        func session(_ session: ARSession, didUpdate frame: ARFrame) {
            if lesson.handGestures, placedScene != nil, let arView {
                let orientation = arView.window?.windowScene?.interfaceOrientation ?? .portrait
                handTracker.process(frame: frame, viewSize: arView.bounds.size, orientation: orientation) { [weak self] reading in
                    self?.handleHand(reading)
                }
            }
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

        // SHPJEGIM: çdo prekje në ekran vjen këtu. Para vendosjes: raycast nga pika e prekjes drejt
        // sipërfaqes horizontale dhe vendos kryqëzimin (AnchorEntity). Pas vendosjes: gjen makinën e prekur.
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

            CrashTrail.mark("Vendosja: prekje e pranuar")
            removePlacedScene()

            let anchor = AnchorEntity(world: result.worldTransform)
            CrashTrail.mark("Vendosja: ndërtimi i skenës")
            let intersection = IntersectionScene.make()
            CrashTrail.mark("Vendosja: skena u ndërtua")
            anchor.addChild(intersection)
            arView.scene.addAnchor(anchor)
            CrashTrail.mark("Vendosja: skena u shtua në AR")
            placedAnchor = anchor
            placedScene = intersection
            intersection.scale = SIMD3<Float>(repeating: 0.60)
            isPlaced.wrappedValue = true
            lesson.setPlaced(true)
            CrashTrail.mark("Vendosja: mësimi u nis")
            Task { @MainActor in SoundManager.shared.play("place") }
            resetLessonVisuals(on: intersection)
            CrashTrail.mark("Vendosja: skenari u aplikua")
            occlusion.attach(arView)
            if let anchors = arView.session.currentFrame?.anchors { updateOcclusion(anchors, force: true) }
            framesAfterPlacement = 0
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            status.wrappedValue = "Kryqëzimi u vendos."
        }

        /// Applies one button command from the adjust panel to the placed scene (camera-relative moves).
        func applyAdjust(_ command: AdjustCommand) {
            guard let placedScene, let arView, !lesson.streetLevel else { return }
            let cam = arView.cameraTransform.matrix
            var forward = SIMD3<Float>(-cam.columns.2.x, 0, -cam.columns.2.z)
            if simd_length(forward) < 0.001 { forward = [0, 0, -1] }
            forward = simd_normalize(forward)
            let right = SIMD3<Float>(-forward.z, 0, forward.x)
            let step: Float = 0.03
            switch command {
            case .forward: placedScene.position += forward * step
            case .back: placedScene.position -= forward * step
            case .left: placedScene.position -= right * step
            case .right: placedScene.position += right * step
            case .rotateLeft: rotateScene(placedScene, degrees: 15)
            case .rotateRight: rotateScene(placedScene, degrees: -15)
            case .quarterTurn: rotateScene(placedScene, degrees: 90)
            case .bigger: setScale(placedScene, placedScene.scale.x * 1.1)
            case .smaller: setScale(placedScene, placedScene.scale.x / 1.1)
            case .faceMe:
                let toCamera = SIMD3<Float>(cam.columns.3.x, 0, cam.columns.3.z) - placedScene.position(relativeTo: nil)
                if simd_length(toCamera) > 0.01 {
                    placedScene.orientation = simd_quatf(angle: atan2(toCamera.x, toCamera.z), axis: [0, 1, 0])
                }
            }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }

        private func rotateScene(_ scene: Entity, degrees: Float) {
            let delta = simd_quatf(angle: degrees * .pi / 180, axis: [0, 1, 0])
            scene.orientation = delta * scene.orientation
        }

        private func setScale(_ scene: Entity, _ value: Float) {
            scene.scale = SIMD3<Float>(repeating: min(max(value, minimumSceneScale), maximumSceneScale))
        }

        func removePlacedScene() {
            occlusion.removeAll()
            savedSceneTransform = nil
            lastStreetLevel = false
            hideHandCursor()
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
            isPlaced.wrappedValue = false
        }
    }
}
