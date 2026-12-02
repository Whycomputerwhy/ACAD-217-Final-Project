import Foundation

enum ObjectCatalogGroup: Int, CaseIterable, Identifiable {
    case objects, shapes
    var id: Int { rawValue }
    var title: String { self == .objects ? "Objects" : "Basic shapes" }
    var assets: [String] {
        switch self {
        case .objects: ["apple", "elephant", "crate", "chair", "table", "clock", "candlestick", "ukulele", "eraser", "pen"]
        case .shapes: ["shape_box", "shape_sphere", "shape_cylinder", "shape_cone", "shape_pyramid", "shape_prism", "shape_capsule", "shape_torus", "shape_cuboid", "shape_tetrahedron"]
        }
    }
    static var allAssets: [String] { allCases.flatMap(\.assets) }
    static var catalogRows: Int { (allCases.map { $0.assets.count }.max()! + 1) / 2 }
    func swiped(horizontal: Double, vertical: Double) -> Self {
        guard abs(horizontal) >= 30, abs(horizontal) > abs(vertical) * 1.3 else { return self }
        return horizontal < 0 ? .shapes : .objects
    }
    static func title(for asset: String) -> String {
        switch asset {
        case "shape_box": "Cube"
        case "shape_sphere": "Sphere"
        case "shape_cylinder": "Cylinder"
        case "shape_cone": "Cone"
        case "shape_pyramid": "Pyramid"
        case "shape_prism": "Triangular prism"
        case "shape_capsule": "Capsule"
        case "shape_torus": "Torus"
        case "shape_cuboid": "Cuboid"
        case "shape_tetrahedron": "Tetrahedron"
        default: asset.capitalized
        }
    }
}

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
