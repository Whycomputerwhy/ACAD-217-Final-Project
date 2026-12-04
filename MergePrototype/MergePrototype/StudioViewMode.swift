import Foundation
import simd

// Art direction controls. Distances are meters; RGB values are sRGB tints.
// Keep derived scales below separate so shrinking the editor cannot shrink Large.
enum StudioVisualSettings {
    // Composition / tabletop.
    static let originalWorkbenchWidth: Float = 0.5
    static let originalModelExtent: Float = 0.28
    static let editorScale: Float = 0.8
    static let originalLargeScale: Float = 12
    static let largeGrowth: Float = 1.75
    static let insideToLarge: Float = 2
    static let gridDivisions = 10
    static let gridLineWidth: Float = 0.00096
    static let gridLineThickness: Float = 0.0005
    static let gridLineHeight: Float = 0.00075
    static let gridMajorInterval = 5
    static let gridMajorOpacity: Float = 0.78
    static let gridMinorOpacity: Float = 0.46
    static let surfaceHeight: Float = 0.0002
    static let surfaceOpacity: Float = 0.12
    static let surfaceRoughness: Float = 0.9

    // Inside material / palette. The lining remains a white material.
    static let backdropRGB = SIMD3<Float>(0.025, 0.016, 0.010)
    static let liningRoughness: Float = 0.82
    static let emissionRGB = SIMD3<Float>(1, 0.72, 0.5)
    static let emissionIntensity: Float = 0.012

    struct InteriorLight {
        let offset: SIMD3<Float> // Multiples of the clearance-derived spread.
        let rgb: SIMD3<Float>
        let strength: Float
    }
    // Fixed in entry-heading space: +X right, +Y up, -Z forward.
    static let key = InteriorLight(offset: [-0.65, 0.85, 0.35], rgb: [1, 0.76, 0.5], strength: 1.4)
    static let fill = InteriorLight(offset: [0.6, -0.12, 0.2], rgb: [1, 0.9, 0.75], strength: 0.07)
    static let rim = InteriorLight(offset: [0.35, 0.5, -0.7], rgb: [1, 0.49, 0.22], strength: 0.28)
    static let lightSpreadFraction: Float = 0.42
    static let lightSpreadLimit: Float = 1.6
    static let lumensPerClearanceSquared: Float = 1_200
    static let minimumLumens: Float = 50
    static let maximumLumens: Float = 20_000
    static let lightReachFactor: Float = 1.25
    static let minimumLightReach: Float = 2
    static let keyTarget = SIMD3<Float>(0, 0.12, -1) // Multiples of clearance.
    static let keyInnerAngle: Float = 32 // Degrees.
    static let keyOuterAngle: Float = 62
    static let keyCastsShadows = true

    // DERIVED: source root and workbench root remain scale 1 for interaction.
    static var workbenchWidth: Float { originalWorkbenchWidth * editorScale }
    static var modelExtent: Float { originalModelExtent * editorScale }
    static var gridPitch: Float { workbenchWidth / Float(gridDivisions) }
    static var menuInset: Float { (originalWorkbenchWidth - workbenchWidth) / 2 }
    static var largeScale: Float { originalLargeScale * largeGrowth / editorScale }
    static var insideScale: Float { largeScale * insideToLarge }
    static func lightSpread(clearance: Float) -> Float { min(lightSpreadLimit, clearance * lightSpreadFraction) }
    static func lightIntensity(clearance: Float) -> Float {
        min(maximumLumens, max(minimumLumens, lumensPerClearanceSquared * clearance * clearance))
    }
    static func lightReach(extent: Float) -> Float { max(minimumLightReach, extent * lightReachFactor) }
}

enum StudioViewMode: Int, CaseIterable, Identifiable {
    case normal, large, inside
    var id: Int { rawValue }
    var title: String {
        switch self { case .normal: "Normal"; case .large: "Large"; case .inside: "Inside" }
    }
    var scaleFactor: Float {
        switch self { case .normal: 1; case .large: StudioVisualSettings.largeScale; case .inside: StudioVisualSettings.insideScale }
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
