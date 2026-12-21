// ======================================================================
// DriverView.swift
// "Pamja e shoferit": një ARView e dytë e vogël që tregon kryqëzimin nga xhami i makinës së zgjedhur.
// Dritarja qëndron pezull mbi skenë në AR, jo e ngjitur në ekran.
// ======================================================================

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
    private weak var target: Entity?
    private var leader: CAShapeLayer?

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
        view.layer.borderColor = UIColor(red: 0.20, green: 0.55, blue: 1.0, alpha: 1).cgColor
        view.layer.borderWidth = 2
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

        // Dashcam at the driver's eye height, just behind the windscreen, looking along the front (-Z).
        // The vehicle's own body is hidden in the copy, so the view is never blocked by the hood or the cab.
        if let vehicleCopy = copy.findRecursively(named: name) {
            let length = IntersectionScene.spec(named: name)?.length ?? 0.14
            if let body = vehicleCopy.findRecursively(named: "Body") {
                pairs.removeAll { $0.copy === body || $0.copy.isDescendant(of: body) }
                body.isEnabled = false
            }
            let camera = PerspectiveCamera()
            camera.camera.fieldOfViewInDegrees = 75
            camera.camera.near = 0.004
            camera.camera.far = 6
            camera.position = [0, length * 0.36, -length * 0.30]
            camera.orientation = simd_quatf(angle: -0.10, axis: [1, 0, 0])
            vehicleCopy.addChild(camera)
        }
        target = sourceVehicle

        // Dashed line from the floating view down to the car it shows.
        let line = CAShapeLayer()
        line.strokeColor = UIColor(red: 0.20, green: 0.55, blue: 1.0, alpha: 0.95).cgColor
        line.fillColor = UIColor(red: 0.20, green: 0.55, blue: 1.0, alpha: 0.95).cgColor
        line.lineWidth = 2
        line.lineDashPattern = [5, 4]
        host.layer.addSublayer(line)
        leader = line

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
        leader?.removeFromSuperlayer()
        leader = nil
        target = nil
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
        let top = centre + SIMD3<Float>(0, 0.38 * scale, 0)
        let edge = top + right * (0.30 * scale)
        guard let p = host.project(top), let q = host.project(edge) else { return }
        var width = CGFloat(abs(q.x - p.x)) * 2
        width = min(max(width, 170), 300)
        let height = width * 148 / 220
        var x = CGFloat(p.x) - width / 2
        var y = CGFloat(p.y) - height
        let inset = host.safeAreaInsets
        x = min(max(x, 8), host.bounds.width - width - 8)
        y = min(max(y, inset.top + 70), host.bounds.height - height - 330)
        view.frame = CGRect(x: x, y: y, width: width, height: height)

        if let leader, let target, let car = host.project(target.position(relativeTo: nil)) {
            let start = CGPoint(x: view.frame.midX, y: view.frame.maxY)
            let end = CGPoint(x: CGFloat(car.x), y: CGFloat(car.y))
            let path = UIBezierPath()
            path.move(to: start)
            path.addLine(to: end)
            path.append(UIBezierPath(ovalIn: CGRect(x: end.x - 4, y: end.y - 4, width: 8, height: 8)))
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            leader.path = path.cgPath
            CATransaction.commit()
        }
    }
}
