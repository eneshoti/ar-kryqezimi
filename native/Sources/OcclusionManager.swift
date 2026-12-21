// ======================================================================
// OcclusionManager.swift
// Occlusion me LiDAR: objektet reale (dora, muri) fshehin skenën virtuale kur janë para saj.
// Problemi i parë: vetë tavolina e "priste" kryqëzimin. Zgjidhja: makeDescriptor hedh faqet e dyshemesë,
// tavolinës dhe tavanit, dhe faqet e sheshta afër rrafshit të tavolinës; mbeten vetëm objektet që dalin lart.
// ======================================================================

import ARKit
import Metal
import RealityKit

/// Occlusion that hides the virtual scene behind REAL things (walls, furniture, a cup, a chair) using the
/// LiDAR mesh, but WITHOUT the table or floor the scene stands on. RealityKit's built-in mesh occlusion
/// includes that support surface, and because the LiDAR mesh is 1–3 cm noisy it cut holes into the road.
/// Here every mesh face classified as floor/table/ceiling, and every flat face lying within 6 cm of the
/// placement plane, is dropped before the occluder mesh is built. People and hands are handled by
/// ARKit's person segmentation, which is already enabled in the session.
final class OcclusionManager {
    private weak var arView: ARView?
    private var occluders: [UUID: AnchorEntity] = [:]
    private var lastBuilt: [UUID: Date] = [:]
    private var pending = Set<UUID>()
    private let queue = DispatchQueue(label: "ar-kryqezimi.occlusion", qos: .utility)
    private(set) var isEnabled = true

    init(arView: ARView?) {
        self.arView = arView
    }

    func attach(_ arView: ARView) { self.arView = arView }

    func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        isEnabled = enabled
        occluders.values.forEach { $0.isEnabled = enabled }
    }

    /// Main thread. `planeY` is the world height of the surface the intersection stands on.
    func update(_ anchors: [ARAnchor], planeY: Float, force: Bool = false) {
        let now = Date()
        for case let mesh as ARMeshAnchor in anchors {
            let id = mesh.identifier
            if pending.contains(id) { continue }
            if !force, let last = lastBuilt[id], now.timeIntervalSince(last) < 1.5 { continue }
            pending.insert(id)
            lastBuilt[id] = now
            queue.async { [weak self] in
                let descriptor = OcclusionManager.makeDescriptor(from: mesh, planeY: planeY)
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.pending.remove(id)
                    self.apply(descriptor, for: mesh)
                }
            }
        }
    }

    func remove(_ anchors: [ARAnchor]) {
        for anchor in anchors {
            occluders[anchor.identifier]?.removeFromParent()
            occluders[anchor.identifier] = nil
            lastBuilt[anchor.identifier] = nil
        }
    }

    func removeAll() {
        occluders.values.forEach { $0.removeFromParent() }
        occluders.removeAll()
        lastBuilt.removeAll()
    }

    private func apply(_ descriptor: MeshDescriptor?, for anchor: ARMeshAnchor) {
        guard let arView else { return }
        guard let descriptor, let mesh = try? MeshResource.generate(from: [descriptor]) else {
            occluders[anchor.identifier]?.removeFromParent()
            occluders[anchor.identifier] = nil
            return
        }
        if let existing = occluders[anchor.identifier],
           let model = existing.children.first as? ModelEntity {
            existing.transform = Transform(matrix: anchor.transform)
            model.model?.mesh = mesh
            return
        }
        let holder = AnchorEntity(world: anchor.transform)
        let model = ModelEntity(mesh: mesh, materials: [OcclusionMaterial()])
        model.name = "Occluder"
        holder.addChild(model)
        holder.isEnabled = isEnabled
        arView.scene.addAnchor(holder)
        occluders[anchor.identifier] = holder
    }

    /// Background thread: reads the LiDAR mesh and keeps only the faces that should hide the scene.
    // SHPJEGIM: lexon pikat dhe trekëndëshat e LiDAR-it, i kthen në koordinata të botës dhe i mban vetëm
    // ato që nuk janë dysheme/tavolinë. Ekzekutohet në thread të veçantë që të mos ngrijë kamera.
    private static func makeDescriptor(from anchor: ARMeshAnchor, planeY: Float) -> MeshDescriptor? {
        let geometry = anchor.geometry
        let vertices = geometry.vertices
        let faces = geometry.faces
        guard vertices.count > 0, faces.count > 0, faces.indexCountPerPrimitive == 3 else { return nil }

        let vertexPointer = vertices.buffer.contents().advanced(by: vertices.offset)
        var positions = [SIMD3<Float>]()
        positions.reserveCapacity(vertices.count)
        for index in 0..<vertices.count {
            let p = vertexPointer.advanced(by: vertices.stride * index).assumingMemoryBound(to: (Float, Float, Float).self).pointee
            positions.append(SIMD3<Float>(p.0, p.1, p.2))
        }

        let transform = anchor.transform
        func world(_ p: SIMD3<Float>) -> SIMD3<Float> {
            let w = transform * SIMD4<Float>(p.x, p.y, p.z, 1)
            return SIMD3<Float>(w.x, w.y, w.z)
        }

        let facePointer = faces.buffer.contents()
        let bytesPerIndex = faces.bytesPerIndex
        func index(_ face: Int, _ corner: Int) -> UInt32 {
            let offset = (face * 3 + corner) * bytesPerIndex
            if bytesPerIndex == 2 {
                return UInt32(facePointer.advanced(by: offset).assumingMemoryBound(to: UInt16.self).pointee)
            }
            return facePointer.advanced(by: offset).assumingMemoryBound(to: UInt32.self).pointee
        }

        let classes = geometry.classification
        let skipped: Set<UInt8> = [UInt8(ARMeshClassification.floor.rawValue),
                                   UInt8(ARMeshClassification.table.rawValue),
                                   UInt8(ARMeshClassification.ceiling.rawValue)]

        var indices = [UInt32]()
        indices.reserveCapacity(faces.count * 3)
        for face in 0..<faces.count {
            if let classes {
                let value = classes.buffer.contents().advanced(by: classes.offset + classes.stride * face)
                    .assumingMemoryBound(to: UInt8.self).pointee
                if skipped.contains(value) { continue }
            }
            let i0 = index(face, 0), i1 = index(face, 1), i2 = index(face, 2)
            guard Int(i0) < positions.count, Int(i1) < positions.count, Int(i2) < positions.count else { continue }
            let a = world(positions[Int(i0)]), b = world(positions[Int(i1)]), c = world(positions[Int(i2)])
            let normal = simd_normalize(simd_cross(b - a, c - a))
            let centreY = (a.y + b.y + c.y) / 3
            // Flat face at the height of the placement surface: that is the table itself, never an occluder.
            if abs(normal.y) > 0.8 && abs(centreY - planeY) < 0.06 { continue }
            indices += [i0, i1, i2]
        }
        guard !indices.isEmpty else { return nil }
        var descriptor = MeshDescriptor(name: "occluder")
        descriptor.positions = MeshBuffers.Positions(positions)
        descriptor.primitives = .triangles(indices)
        return descriptor
    }
}
