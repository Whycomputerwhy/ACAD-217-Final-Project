import Foundation

/// A recognized system drag owns one target until release or cancellation.
/// Loading completion cannot start a new interaction or unlock the current one.
struct InteractionSession {
    struct Drag {
        let id: UUID
        let target: String
        let start: SIMD3<Float>
        var latest: SIMD3<Float>
    }

    private(set) var active: Drag?

    mutating func update(target: String, position: SIMD3<Float>) -> Bool {
        if var drag = active {
            guard drag.target == target else { return false }
            drag.latest = position
            active = drag
            return false
        }
        active = Drag(id: UUID(), target: target, start: position, latest: position)
        return true
    }

    func accepts(_ id: UUID) -> Bool { active?.id == id }

    @discardableResult
    mutating func end() -> Drag? {
        defer { active = nil }
        return active
    }
}

/// Workbench-space drop indicator below the two-column object catalog.
/// The extra depth accepts both direct and indirect system drag locations.
struct ObjectDeleteZone {
    let center: SIMD3<Float>
    let halfExtents = SIMD3<Float>(0.087, 0.032, 0.10)
    static let rowSpacing: Float = 0.075
    let catalogTopY: Float

    init(catalogRows: Int) {
        // Keep the drop surface above the real desk; grow the catalog upward.
        center = [-0.36, 0.04, 0.06]
        catalogTopY = center.y + Float(max(1, catalogRows)) * Self.rowSpacing + 0.009
    }

    func contains(_ point: SIMD3<Float>) -> Bool {
        let delta = point - center
        return abs(delta.x) <= halfExtents.x && abs(delta.y) <= halfExtents.y && abs(delta.z) <= halfExtents.z
    }
}
