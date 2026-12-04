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
    static let previousLargeGrowth: Float = 1.75
    static let largeHeightMultiplier: Float = 2
    static let largeSkyRadius: Float = 180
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

    // Inside: broad warm-white uplighting, not a forward-facing cone.
    static let backdropRGB = SIMD3<Float>(0.035, 0.029, 0.025)
    static let liningRoughness: Float = 0.88
    static let emissionRGB = SIMD3<Float>(1, 0.97, 0.92)
    static let emissionIntensity: Float = 0.018

    struct InteriorLight {
        let offset: SIMD3<Float> // Multiples of the clearance-derived spread.
        let rgb: SIMD3<Float>
        let strength: Float
    }
    // Fixed in entry-heading space: +X right, +Y up, -Z forward.
    // Three separated sources below the eye wash upper surfaces from underneath.
    static let uplightLeft = InteriorLight(offset: [-0.70, -0.80, 0.45], rgb: [1, 0.94, 0.86], strength: 1.2)
    static let uplightRight = InteriorLight(offset: [0.70, -0.65, -0.25], rgb: [0.92, 0.96, 1], strength: 0.8)
    static let uplightBack = InteriorLight(offset: [0.05, -0.55, -0.75], rgb: [1, 0.89, 0.76], strength: 0.5)
    static let overheadFill = InteriorLight(offset: [0, 0.45, 0.25], rgb: [1, 0.98, 0.94], strength: 0.18)
    static let lightSpreadFraction: Float = 0.6
    static let lightSpreadLimit: Float = 6
    static let lumensPerClearanceSquared: Float = 1_200
    static let minimumLumens: Float = 0.01
    static let maximumLumens: Float = 1_000_000
    static let lightReachFactor: Float = 1.25
    static let minimumLightReach: Float = 2

    // DERIVED: source root and workbench root remain scale 1 for interaction.
    static var workbenchWidth: Float { originalWorkbenchWidth * editorScale }
    static var modelExtent: Float { originalModelExtent * editorScale }
    static var gridPitch: Float { workbenchWidth / Float(gridDivisions) }
    static var menuInset: Float { (originalWorkbenchWidth - workbenchWidth) / 2 }
    static var largeGrowth: Float { previousLargeGrowth * largeHeightMultiplier }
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
    static let centerDistance: Float = 3.6 // Previous layout, before the distance multiplier.
    static let distanceMultiplier: Float = 3
    static let floorUpdateTolerance: Float = 0.005 // Ignore sub-5mm plane refinement noise.
    static let workbenchHalfExtent: Float = 0.5 // Includes the adjacent menus.
    static let gap: Float = 1

    struct FloorSurface {
        let originFromExtent: simd_float4x4
        let extent: SIMD2<Float> // Horizontal extent X/Z, in meters.
        var height: Float { originFromExtent.columns.3.y }
        func distanceSquared(to eye: SIMD3<Float>) -> Float {
            let local = originFromExtent.inverse * SIMD4<Float>(eye, 1)
            let outside = simd_max(SIMD2<Float>(abs(local.x), abs(local.z)) - extent / 2, .zero)
            return simd_length_squared(outside)
        }
    }

    /// Prefer a floor footprint under/nearest the entry viewpoint, below the eye.
    /// Overlapping levels choose the highest eligible floor. Never infer floor from a table.
    static func floorHeight(surfaces: [FloorSurface], eye: SIMD3<Float>, fallback: Float = 0) -> Float {
        var bestDistance = Float.infinity
        var bestHeight: Float?
        for surface in surfaces {
            guard surface.extent.x > 0, surface.extent.y > 0,
                  surface.height.isFinite, surface.height < eye.y else { continue }
            let distance = surface.distanceSquared(to: eye)
            guard distance.isFinite else { continue }
            if distance < bestDistance || (distance == bestDistance && surface.height > (bestHeight ?? -.infinity)) {
                bestDistance = distance
                bestHeight = surface.height
            }
        }
        return bestHeight ?? fallback
    }

    static func minimumY(points: [SIMD3<Float>], transform: simd_float4x4) -> Float? {
        let row = SIMD4<Float>(transform.columns.0.y, transform.columns.1.y, transform.columns.2.y, transform.columns.3.y)
        var minimum = Float.infinity
        for point in points {
            let y = simd_dot(row, SIMD4<Float>(point, 1))
            if y.isFinite { minimum = min(minimum, y) }
        }
        return minimum.isFinite ? minimum : nil
    }

    static func groundedY(minimumY: Float, floorHeight: Float) -> Float { floorHeight - minimumY }

    static func forward(eye: SIMD3<Float>, workbench: SIMD3<Float>, fallback: SIMD3<Float>) -> SIMD3<Float> {
        let towardDesk = SIMD3<Float>(workbench.x - eye.x, 0, workbench.z - eye.z)
        if simd_length_squared(towardDesk) > 0.01 { return simd_normalize(towardDesk) }
        let heading = SIMD3<Float>(fallback.x, 0, fallback.z)
        return simd_length_squared(heading) > 0.001 ? simd_normalize(heading) : [0, 0, -1]
    }

    static func translation(min: SIMD3<Float>, max: SIMD3<Float>, eye: SIMD3<Float>, workbench: SIMD3<Float>, forward: SIMD3<Float>, floorHeight: Float = 0) -> SIMD3<Float> {
        let center = (min + max) * 0.5
        let half = (max - min) * 0.5
        let projectedHalf = half.x * abs(forward.x) + half.z * abs(forward.z)
        let deskEdge = simd_dot(workbench - eye, forward) + workbenchHalfExtent * (abs(forward.x) + abs(forward.z))
        // Compare against the previous placement of this exact composition, before
        // doubling its size, so distance really triples for wide compositions too.
        let previousHalf = projectedHalf / StudioVisualSettings.largeHeightMultiplier
        let previousDistance = Swift.max(centerDistance, deskEdge + gap + previousHalf)
        let distance = Swift.max(previousDistance * distanceMultiplier, deskEdge + gap + projectedHalf)
        let target = eye + forward * distance
        return [target.x - center.x, groundedY(minimumY: min.y, floorHeight: floorHeight), target.z - center.z]
    }

    static func clearanceOffset(min: SIMD3<Float>, max: SIMD3<Float>, workbench: SIMD3<Float>, forward: SIMD3<Float>) -> SIMD3<Float> {
        let center = (min + max) * 0.5
        let half = (max - min) * 0.5
        let nearest = simd_dot(center - workbench, forward) - half.x * abs(forward.x) - half.z * abs(forward.z)
        let required = workbenchHalfExtent * (abs(forward.x) + abs(forward.z)) + gap
        return forward * Swift.max(0, required - nearest)
    }
}
