import Foundation
import simd

@main
struct LargeViewPlacementChecks {
    static func corners(_ min: SIMD3<Float>, _ max: SIMD3<Float>) -> [SIMD3<Float>] {
        [min.x, max.x].flatMap { x in [min.z, max.z].map { SIMD3<Float>(x, 0, $0) } }
    }

    static func verify(min: SIMD3<Float>, max: SIMD3<Float>, eye: SIMD3<Float>, desk: SIMD3<Float>) {
        let forward = LargeViewPlacement.forward(eye: eye, workbench: desk, fallback: [0, 0, -1])
        let floor: Float = -0.35
        let offset = LargeViewPlacement.translation(min: min, max: max, eye: eye, workbench: desk, forward: forward, floorHeight: floor)
        let deskCorners = corners(desk - [0.5, 0, 0.5], desk + [0.5, 0, 0.5])
        let farthestDesk = deskCorners.map { simd_dot($0, forward) }.max()!
        let nearestModel = corners(min, max).map { simd_dot($0 + offset, forward) }.min()!
        precondition(nearestModel - farthestDesk >= 1 - 1e-4, "Large must leave a meter beyond the workbench and menus")
        let center = (min + max) * 0.5 + offset
        let projectedHalf = (max.x - min.x) / 2 * abs(forward.x) + (max.z - min.z) / 2 * abs(forward.z)
        let deskEdge = simd_dot(desk - eye, forward) + 0.5 * (abs(forward.x) + abs(forward.z))
        let previousDistance = Swift.max(3.6, deskEdge + 1 + projectedHalf / 2)
        precondition(abs(simd_dot(center - eye, forward) / previousDistance - 3) < 1e-4, "Large must be three times its previous distance")
        precondition(abs(min.y + offset.y - floor) < 1e-5, "Actual lowest vertex must meet the user's floor")
        let towardDesk = -forward * 3
        let shiftedMin = min + offset + towardDesk, shiftedMax = max + offset + towardDesk
        let push = LargeViewPlacement.clearanceOffset(min: shiftedMin, max: shiftedMax, workbench: desk, forward: forward)
        let after = corners(shiftedMin, shiftedMax).map { simd_dot($0 + push, forward) }.min()!
        precondition(after - farthestDesk >= 1 - 1e-4, "Live edits must preserve separation")
        let settled = LargeViewPlacement.clearanceOffset(min: shiftedMin + push, max: shiftedMax + push, workbench: desk, forward: forward)
        precondition(simd_length(settled) < 1e-4, "Settled presentation must remain fixed")
    }

    static func checkFloors() {
        func floor(_ center: SIMD3<Float>, width: Float = 4, yaw: Float = 0) -> LargeViewPlacement.FloorSurface {
            var transform = matrix_identity_float4x4
            let rotation = simd_float3x3(simd_quatf(angle: yaw, axis: [0, 1, 0]))
            transform.columns.0 = SIMD4(rotation.columns.0, 0)
            transform.columns.1 = SIMD4(rotation.columns.1, 0)
            transform.columns.2 = SIMD4(rotation.columns.2, 0)
            transform.columns.3 = SIMD4(center, 1)
            return .init(originFromExtent: transform, extent: [width, width])
        }
        let eye = SIMD3<Float>(0, 1.6, 0)
        precondition(LargeViewPlacement.floorHeight(surfaces: [], eye: eye) == 0)
        precondition(LargeViewPlacement.floorHeight(surfaces: [], eye: eye, fallback: -0.35) == -0.35)
        let beneath = floor([0, -0.35, 0], yaw: 0.7)
        let distant = floor([10, 0.4, 0])
        let overhead = floor([0, 3, 0])
        precondition(LargeViewPlacement.floorHeight(surfaces: [distant, overhead, beneath], eye: eye) == -0.35)
        precondition(LargeViewPlacement.floorHeight(surfaces: [beneath, floor([0, 0.2, 0])], eye: eye) == 0.2)
        precondition(abs(3.7 + LargeViewPlacement.groundedY(minimumY: 3.7, floorHeight: 0.2) - 0.2) < 1e-5)
        precondition(abs(-4 + LargeViewPlacement.groundedY(minimumY: -4, floorHeight: -0.35) + 0.35) < 1e-5)
        print("PASS: nearby/rotated/overlapping floors; reject overhead floor; fallback; positive/negative model minima")
    }

    static func main() {
        precondition(abs(StudioVisualSettings.workbenchWidth - 0.4) < 1e-6)
        precondition(abs(StudioVisualSettings.modelExtent - 0.224) < 1e-6)
        precondition(abs(StudioVisualSettings.modelExtent * StudioViewMode.large.scaleFactor / (0.28 * 12) - 3.5) < 1e-5)
        precondition(StudioViewMode.inside.scaleFactor == StudioViewMode.large.scaleFactor * 2)
        for z in [Float(-5), 0, 2.4, 6] {
            for size in [Float(1), 11.76, 36] {
                for desk in [SIMD3<Float>(0, 0.72, -0.9), [2, 0.8, -2], [-1, 0.75, 0.5]] {
                    verify(min: [-size / 2 + 3, -1.7, z - size / 2], max: [size / 2 + 3, 4.3, z + size / 2], eye: [0, 1.6, 0], desk: desk)
                }
            }
        }
        checkFloors()
        let fallback = LargeViewPlacement.forward(eye: [0, 1.6, 0], workbench: [0, 0.7, 0], fallback: [0, 1, 0])
        precondition(fallback == [0, 0, -1])
        print("PASS: 36 shifted/large/relocated-workbench cases; live-edit clearance; stable placement; measured floor alignment")
    }
}
