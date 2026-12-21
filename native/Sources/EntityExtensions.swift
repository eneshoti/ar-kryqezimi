// ======================================================================
// EntityExtensions.swift
// Funksione ndihmëse për RealityKit: gjen entitetet sipas emrit në të gjithë pemën e skenës.
// ======================================================================

import RealityKit

extension Entity {
    /// Every entity below this one, depth first.
    func allDescendants() -> [Entity] {
        children.flatMap { [$0] + $0.allDescendants() }
    }

    /// True when `ancestor` is somewhere above this entity in the hierarchy.
    func isDescendant(of ancestor: Entity) -> Bool {
        var node = parent
        while let current = node {
            if current === ancestor { return true }
            node = current.parent
        }
        return false
    }

    /// First entity (this one included) with the given name, searching depth first.
    func findRecursively(named target: String) -> Entity? {
        if name == target { return self }
        for child in children {
            if let match = child.findRecursively(named: target) { return match }
        }
        return nil
    }
}
