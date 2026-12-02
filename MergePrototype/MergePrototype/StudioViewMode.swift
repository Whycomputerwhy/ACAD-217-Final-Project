import Foundation
import simd

enum StudioViewMode: Int, CaseIterable, Identifiable {
    case normal, large, inside
    var id: Int { rawValue }
    var title: String {
        switch self { case .normal: "Normal"; case .large: "Large"; case .inside: "Inside" }
    }
    var scaleFactor: Float {
        switch self { case .normal: 1; case .large: 12; case .inside: 24 }
    }
    func isAvailable(hasMergedSurface: Bool) -> Bool { self != .inside || hasMergedSurface }
}

/// Positions the entire scaled footprint beyond the real workbench, regardless
/// of where the source objects sit relative to the workbench's local origin.
enum LargeViewPlacement {
    static let centerDistance: Float = 3.6
    static let workbenchHalfExtent: Float = 0.5 // Includes the adjacent menus.
    static let gap: Float = 1

    static func forward(eye: SIMD3<Float>, workbench: SIMD3<Float>, fallback: SIMD3<Float>) -> SIMD3<Float> {
        let towardDesk = SIMD3<Float>(workbench.x - eye.x, 0, workbench.z - eye.z)
        if simd_length_squared(towardDesk) > 0.01 { return simd_normalize(towardDesk) }
        let heading = SIMD3<Float>(fallback.x, 0, fallback.z)
        return simd_length_squared(heading) > 0.001 ? simd_normalize(heading) : [0, 0, -1]
    }

    static func translation(min: SIMD3<Float>, max: SIMD3<Float>, eye: SIMD3<Float>, workbench: SIMD3<Float>, forward: SIMD3<Float>) -> SIMD3<Float> {
        let center = (min + max) * 0.5
        let half = (max - min) * 0.5
        let projectedHalf = half.x * abs(forward.x) + half.z * abs(forward.z)
        let deskEdge = simd_dot(workbench - eye, forward) + workbenchHalfExtent * (abs(forward.x) + abs(forward.z))
        let distance = Swift.max(centerDistance, deskEdge + gap + projectedHalf)
        let target = eye + forward * distance
        return [target.x - center.x, 0, target.z - center.z]
    }

    static func clearanceOffset(min: SIMD3<Float>, max: SIMD3<Float>, workbench: SIMD3<Float>, forward: SIMD3<Float>) -> SIMD3<Float> {
        let center = (min + max) * 0.5
        let half = (max - min) * 0.5
        let nearest = simd_dot(center - workbench, forward) - half.x * abs(forward.x) - half.z * abs(forward.z)
        let required = workbenchHalfExtent * (abs(forward.x) + abs(forward.z)) + gap
        return forward * Swift.max(0, required - nearest)
    }
}
