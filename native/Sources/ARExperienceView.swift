import SwiftUI
import RealityKit
import ARKit
import UIKit

struct ARExperienceView: UIViewRepresentable {
    let resetID: UUID
    @Binding var status: String
    @Binding var isPlaced: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(status: $status, isPlaced: $isPlaced)
    }

    func makeUIView(context: Context) -> ARView {
        let arView = ARView(frame: .zero)
        context.coordinator.arView = arView

        arView.automaticallyConfigureSession = false
        arView.environment.sceneUnderstanding.options.insert(.occlusion)
        arView.environment.sceneUnderstanding.options.insert(.receivesLighting)
        arView.debugOptions.insert(.showSceneUnderstanding)

        let configuration = ARWorldTrackingConfiguration()
        configuration.planeDetection = [.horizontal, .vertical]

        if ARWorldTrackingConfiguration.supportsSceneReconstruction(.meshWithClassification) {
            configuration.sceneReconstruction = .meshWithClassification
            context.coordinator.hasLiDARMesh = true
        } else if ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) {
            configuration.sceneReconstruction = .mesh
            context.coordinator.hasLiDARMesh = true
        } else {
            context.coordinator.hasLiDARMesh = false
        }

        if ARWorldTrackingConfiguration.supportsFrameSemantics(.smoothedSceneDepth) {
            configuration.frameSemantics.insert(.smoothedSceneDepth)
        }

        arView.session.run(configuration, options: [.resetTracking, .removeExistingAnchors])

        let tap = UITapGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleTap(_:))
        )
        arView.addGestureRecognizer(tap)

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
    }

    static func dismantleUIView(_ uiView: ARView, coordinator: Coordinator) {
        uiView.session.pause()
    }

    final class Coordinator: NSObject {
        weak var arView: ARView?
        var status: Binding<String>
        var isPlaced: Binding<Bool>
        var hasLiDARMesh = false
        var lastResetID = UUID()
        private var placedAnchor: AnchorEntity?

        init(status: Binding<String>, isPlaced: Binding<Bool>) {
            self.status = status
            self.isPlaced = isPlaced
        }

        func updateStatusForCapabilities() {
            if hasLiDARMesh {
                status.wrappedValue = "LiDAR aktiv. Lëviz telefonin ngadalë dhe prek tavolinën për vendosje."
            } else {
                status.wrappedValue = "U aktivizua AR bazik. Ky pajisje nuk raporton mbështetje për LiDAR mesh."
            }
        }

        @objc func handleTap(_ recognizer: UITapGestureRecognizer) {
            guard let arView else { return }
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
                status.wrappedValue = "Nuk u gjet tavolina. Lëviz kamerën ngadalë, ndriço sipërfaqen dhe provo përsëri."
                return
            }

            removePlacedScene()

            let anchor = AnchorEntity(world: result.worldTransform)
            let intersection = IntersectionScene.make()
            anchor.addChild(intersection)
            arView.scene.addAnchor(anchor)
            placedAnchor = anchor
            isPlaced.wrappedValue = true

            status.wrappedValue = hasLiDARMesh
                ? "Kryqëzimi u vendos. Provo të kalosh dorën ose një objekt përpara makinës virtuale për të testuar occlusion."
                : "Kryqëzimi u vendos. Occlusion e plotë kërkon pajisje me LiDAR."
        }

        func removePlacedScene() {
            placedAnchor?.removeFromParent()
            placedAnchor = nil
            isPlaced.wrappedValue = false
        }
    }
}
