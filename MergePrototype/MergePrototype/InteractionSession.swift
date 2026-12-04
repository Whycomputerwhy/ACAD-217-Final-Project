import Foundation
import simd

enum ObjectCatalogGroup: Int, CaseIterable, Identifiable {
    case objects, shapes
    var id: Int { rawValue }
    var title: String { self == .objects ? "Objects" : "Basic shapes" }
    var assets: [String] {
        switch self {
        case .objects: ["apple", "chair", "table", "clock", "candlestick", "ukulele", "eraser", "pen"]
        case .shapes: ["shape_box", "shape_sphere", "shape_cylinder", "shape_cone", "shape_cuboid", "shape_prism", "shape_capsule", "shape_torus"]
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
        case "shape_cuboid": "Cuboid"
        case "shape_prism": "Triangular prism"
        case "shape_capsule": "Capsule"
        case "shape_torus": "Torus"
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

    mutating func rebase() {
        guard let drag = active else { return }
        active = Drag(id: drag.id, target: drag.target, start: drag.latest, latest: drag.latest)
    }

    @discardableResult
    mutating func end() -> Drag? {
        defer { active = nil }
        return active
    }
}

/// Fixed visual centers in workbench axes; initial poses preserve the prior layout.
/// objectPivot is the legacy Delete origin, not the live rotation pivot.
enum StudioMenuLayout {
    static let objectPivot = SIMD3<Float>(-0.36 + StudioVisualSettings.menuInset, 0.05, 0.06)
    private static let tilt = simd_quatf(angle: -Float.pi / 15, axis: [1, 0, 0])
    static let objectOrientation = simd_quatf(angle: Float.pi * 25 / 180, axis: [0, 1, 0]) * tilt
    static let editOrientation = simd_quatf(angle: -Float.pi * 25 / 180, axis: [0, 1, 0]) * tilt
    static let editPosition = SIMD3<Float>(0.34 - StudioVisualSettings.menuInset, 0.18, 0.06)
    static let headerGap: Float = 0.04875
    static var objectCenterY: Float {
        (ObjectDeleteZone(catalogRows: ObjectCatalogGroup.catalogRows).catalogTopY - objectPivot.y + headerGap) / 2
    }
    static var objectContentOffset: SIMD3<Float> { [0, -objectCenterY, 0] }
    static var objectPosition: SIMD3<Float> { objectPivot + objectOrientation.act([0, objectCenterY, 0]) }

    /// +Z faces the viewer. Keep text upright without moving the fixed center.
    /// At a vertical viewing pole, retain the prior horizontal axis to avoid roll flips.
    static func facing(position: SIMD3<Float>, viewer: SIMD3<Float>, fallback: simd_quatf) -> simd_quatf {
        let delta = viewer - position
        let lengthSquared = simd_length_squared(delta)
        guard lengthSquared.isFinite, lengthSquared > 1e-8 else { return fallback }
        let front = simd_normalize(delta)
        var right = simd_cross(SIMD3<Float>(0, 1, 0), front)
        if simd_length_squared(right) < 1e-6 {
            let previous = fallback.act([1, 0, 0])
            right = previous - front * simd_dot(previous, front)
            if simd_length_squared(right) < 1e-6 { right = simd_cross(SIMD3<Float>(0, 0, 1), front) }
        }
        right = simd_normalize(right)
        let up = simd_cross(front, right)
        return simd_quatf(simd_float3x3(columns: (right, up, front))).normalized
    }
}

/// Workbench-space drop indicator below the two-column object catalog.
/// The extra depth accepts both direct and indirect system drag locations.
struct ObjectDeleteZone {
    let center: SIMD3<Float>
    let halfExtents = SIMD3<Float>(0.06525, 0.024, 0.10)
    static let rowSpacing: Float = 0.05625
    let catalogTopY: Float

    init(catalogRows: Int) {
        // Keep the drop surface above the real desk; grow the catalog upward.
        center = StudioMenuLayout.objectPivot
        catalogTopY = center.y + Float(max(1, catalogRows)) * Self.rowSpacing + 0.00675
    }

    func contains(_ point: SIMD3<Float>, center currentCenter: SIMD3<Float>? = nil,
                  orientation: simd_quatf = StudioMenuLayout.objectOrientation) -> Bool {
        let delta = orientation.inverse.act(point - (currentCenter ?? center))
        return abs(delta.x) <= halfExtents.x && abs(delta.y) <= halfExtents.y && abs(delta.z) <= halfExtents.z
    }
}

/// Cumulative system gesture values are always applied to a captured baseline.
/// Scale and rotation may overlap, but may never own different objects.
struct ObjectTransformSession {
    private(set) var target: String?
    private var startScale: SIMD3<Float>?
    private var startOrientation: simd_quatf?
    var isActive: Bool { target != nil }

    mutating func scale(target name: String, current: SIMD3<Float>, magnification: Float) -> SIMD3<Float>? {
        guard target == nil || target == name,
              magnification.isFinite, magnification > 0,
              current.x.isFinite, current.y.isFinite, current.z.isFinite,
              current.min() > 0 else { return nil }
        target = name
        if startScale == nil { startScale = current }
        let baseline = startScale!
        let largest = baseline.max()
        let factor = min(3 / largest, max(0.25 / largest, magnification))
        return baseline * factor
    }

    mutating func rotate(target name: String, current: simd_quatf, delta: simd_quatf) -> simd_quatf? {
        guard target == nil || target == name,
              current.vector.x.isFinite, current.vector.y.isFinite, current.vector.z.isFinite, current.vector.w.isFinite,
              delta.vector.x.isFinite, delta.vector.y.isFinite, delta.vector.z.isFinite, delta.vector.w.isFinite,
              simd_length(current.vector) > 0, simd_length(delta.vector) > 0 else { return nil }
        target = name
        if startOrientation == nil { startOrientation = current.normalized }
        return (delta.normalized * startOrientation!).normalized
    }

    mutating func endScaling() { startScale = nil; releaseIfFinished() }
    mutating func endRotation() { startOrientation = nil; releaseIfFinished() }
    mutating func end() { target = nil; startScale = nil; startOrientation = nil }
    private mutating func releaseIfFinished() {
        if startScale == nil && startOrientation == nil { target = nil }
    }
}

/// The caller supplies visual bounds measured in workbench coordinates.
struct ObjectSurfaceSnap {
    static func position(requested: SIMD3<Float>, current: SIMD3<Float>, minimumY: Float,
                         surfaceHeight: Float = 0.001, releaseHeight: Float = 0.05) -> SIMD3<Float> {
        let bottomOffset = minimumY - current.y
        guard bottomOffset.isFinite, requested.y + bottomOffset <= surfaceHeight + releaseHeight else { return requested }
        var result = requested
        result.y = surfaceHeight - bottomOffset
        return result
    }
}
