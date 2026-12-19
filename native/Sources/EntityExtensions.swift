import RealityKit

extension Entity {
    /// Every entity below this one, depth first.
    func allDescendants() -> [Entity] {
        children.flatMap { [$0] + $0.allDescendants() }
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
