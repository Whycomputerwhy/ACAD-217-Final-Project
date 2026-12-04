import Foundation
import simd

@main
struct LargeViewPlacementChecks {
    static func corners(_ min: SIMD3<Float>, _ max: SIMD3<Float>) -> [SIMD3<Float>] {
        [min.x, max.x].flatMap { x in [min.z, max.z].map { SIMD3<Float>(x, 0, $0) } }
    }

    static func verify(min: SIMD3<Float>, max: SIMD3<Float>, eye: SIMD3<Float>, desk: SIMD3<Float>) {
        let forward = LargeViewPlacement.forward(eye: eye, workbench: desk, fallback: [0, 0, -1])
        let offset = LargeViewPlacement.translation(min: min, max: max, eye: eye, workbench: desk, forward: forward)
        let deskCorners = corners(desk - [0.5, 0, 0.5], desk + [0.5, 0, 0.5])
        let farthestDesk = deskCorners.map { simd_dot($0, forward) }.max()!
        let nearestModel = corners(min, max).map { simd_dot($0 + offset, forward) }.min()!
        precondition(nearestModel - farthestDesk >= 1 - 1e-4, "Large must leave a meter beyond the workbench and menus")
        let center = (min + max) * 0.5 + offset
        precondition(simd_dot(center - eye, forward) >= 3.6 - 1e-4, "Large must stay in the distance")
        precondition(offset.y == 0, "Keep the existing floor alignment")
        let towardDesk = -forward * 3
        let shiftedMin = min + offset + towardDesk, shiftedMax = max + offset + towardDesk
        let push = LargeViewPlacement.clearanceOffset(min: shiftedMin, max: shiftedMax, workbench: desk, forward: forward)
        let after = corners(shiftedMin, shiftedMax).map { simd_dot($0 + push, forward) }.min()!
        precondition(after - farthestDesk >= 1 - 1e-4, "Live edits must preserve separation")
        let settled = LargeViewPlacement.clearanceOffset(min: shiftedMin + push, max: shiftedMax + push, workbench: desk, forward: forward)
        precondition(simd_length(settled) < 1e-4, "Settled presentation must remain fixed")
    }

    static func main() {
        precondition(abs(StudioVisualSettings.workbenchWidth - 0.4) < 1e-6)
        precondition(abs(StudioVisualSettings.modelExtent - 0.224) < 1e-6)
        precondition(abs(StudioVisualSettings.modelExtent * StudioViewMode.large.scaleFactor / (0.28 * 12) - 1.75) < 1e-5)
        precondition(StudioViewMode.inside.scaleFactor == StudioViewMode.large.scaleFactor * 2)
        for z in [Float(-5), 0, 2.4, 6] {
            for size in [Float(1), 5.88, 18] {
                for desk in [SIMD3<Float>(0, 0.72, -0.9), [2, 0.8, -2], [-1, 0.75, 0.5]] {
                    verify(min: [-size / 2 + 3, 0, z - size / 2], max: [size / 2 + 3, 3, z + size / 2], eye: [0, 1.6, 0], desk: desk)
                }
            }
        }
        let fallback = LargeViewPlacement.forward(eye: [0, 1.6, 0], workbench: [0, 0.7, 0], fallback: [0, 1, 0])
        precondition(fallback == [0, 0, -1])
        print("PASS: 36 shifted/large/relocated-workbench cases; live-edit clearance; stable placement; floor alignment")
    }
}
