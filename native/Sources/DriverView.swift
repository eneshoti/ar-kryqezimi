import ARKit
import RealityKit
import UIKit

/// Picture-in-picture "driver's view": a second, non-AR RealityKit view that shows a copy of the
/// scene as seen from the windscreen of one vehicle. The copy is made when the view is opened
/// (all models are loaded by then) and its moving parts are mirrored from the real scene each frame,
/// so it shows exactly what happens in the lesson.
final class DriverViewController {
    private(set) var currentName: String?
    private var pip: ARView?
    private var pairs: [(source: Entity, copy: Entity)] = []

    private static let titles: [String: String] = [
        "Vehicle_West": "Nga makina e perëndimit",
        "Vehicle_East": "Nga makina e lindjes",
        "Vehicle_North": "Nga makina e veriut",
        "Vehicle_South": "Nga makina e jugut",
        "Vehicle_Overtake": "Nga makina jote"
    ]

    func show(vehicle name: String, sourceRoot: Entity, host: UIView, environment: SceneEnvironment) {
        hide()
        guard let sourceVehicle = sourceRoot.findRecursively(named: name) else { return }

        let view = ARView(frame: CGRect(x: 14, y: host.safeAreaInsets.top + 134, width: 220, height: 148),
                          cameraMode: .nonAR, automaticallyConfigureSession: false)
        view.layer.cornerRadius = 14
        view.layer.masksToBounds = true
        view.layer.borderWidth = 1.5
        view.layer.borderColor = UIColor.white.withAlphaComponent(0.85).cgColor
        view.isUserInteractionEnabled = false
        let sky: UIColor
        switch environment {
        case .day: sky = UIColor(red: 0.58, green: 0.76, blue: 0.93, alpha: 1)
        case .overcast: sky = UIColor(red: 0.62, green: 0.67, blue: 0.72, alpha: 1)
        case .dusk: sky = UIColor(red: 0.85, green: 0.52, blue: 0.36, alpha: 1)
        case .night: sky = UIColor(red: 0.04, green: 0.06, blue: 0.14, alpha: 1)
        }
        view.environment.background = .color(sky)

        let copy = sourceRoot.clone(recursive: true)
        copy.transform = Transform()
        let anchor = AnchorEntity(world: .zero)
        anchor.addChild(copy)
        view.scene.addAnchor(anchor)

        pairs.removeAll()
        collect(source: sourceRoot, copy: copy)

        // Camera at the windscreen, looking along the vehicle's front (-Z), a little downward.
        if let vehicleCopy = copy.findRecursively(named: name) {
            let length = IntersectionScene.spec(named: name)?.length ?? 0.14
            let camera = PerspectiveCamera()
            camera.camera.fieldOfViewInDegrees = 80
            camera.camera.near = 0.003
            camera.camera.far = 6
            camera.position = [0, 0.052, -length * 0.18]
            camera.orientation = simd_quatf(angle: -0.07, axis: [1, 0, 0])
            vehicleCopy.addChild(camera)
        }
        _ = sourceVehicle

        let label = UILabel(frame: CGRect(x: 0, y: 148 - 24, width: 220, height: 24))
        label.autoresizingMask = [.flexibleWidth, .flexibleTopMargin]
        label.tag = 77
        label.text = "  " + (DriverViewController.titles[name] ?? "Pamja e shoferit")
        label.font = .systemFont(ofSize: 11, weight: .semibold)
        label.textColor = .white
        label.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        view.addSubview(label)

        host.addSubview(view)
        pip = view
        currentName = name
    }

    func hide() {
        pip?.removeFromSuperview()
        pip = nil
        pairs.removeAll()
        currentName = nil
    }

    /// Entities inside loaded models never change, so their subtrees are not mirrored (keeps it cheap).
    private func collect(source: Entity, copy: Entity) {
        for (s, c) in zip(source.children, copy.children) {
            pairs.append((s, c))
            if !s.name.hasSuffix("_USDZ") && !s.name.hasPrefix("Building_") { collect(source: s, copy: c) }
        }
    }

    /// Called every frame: copies position, rotation and visibility from the real scene.
    func mirror(host: ARView? = nil, sceneRoot: Entity? = nil) {
        guard let pip else { return }
        if let host, let sceneRoot { float(pip, in: host, above: sceneRoot) }
        for pair in pairs {
            pair.copy.transform = pair.source.transform
            pair.copy.isEnabled = pair.source.isEnabled
        }
    }
}

extension DriverViewController {
    /// Keeps the driver's view standing upright (90°, facing the viewer) like a screen floating above the scene.
    fileprivate func float(_ view: ARView, in host: ARView, above root: Entity) {
        let centre = root.position(relativeTo: nil)
        let scale = root.scale(relativeTo: nil).x
        let cam = host.cameraTransform.matrix
        let right = simd_normalize(SIMD3<Float>(cam.columns.0.x, 0, cam.columns.0.z))
        let top = centre + SIMD3<Float>(0, 0.62 * scale, 0)
        let edge = top + right * (0.30 * scale)
        guard let p = host.project(top), let q = host.project(edge) else { return }
        var width = CGFloat(abs(q.x - p.x)) * 2
        width = min(max(width, 170), 300)
        let height = width * 148 / 220
        var x = CGFloat(p.x) - width / 2
        var y = CGFloat(p.y) - height
        let inset = host.safeAreaInsets
        x = min(max(x, 8), host.bounds.width - width - 8)
        y = min(max(y, inset.top + 150), host.bounds.height - height - 340)
        view.frame = CGRect(x: x, y: y, width: width, height: height)
    }
}
