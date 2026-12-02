import Euclid
import Foundation
import RealityKit

@main
struct MeshBooleanChecks {
    static func check(_ name: String, _ condition: @autoclosure () -> Bool) {
        precondition(condition(), name)
        FileHandle.standardOutput.write(Data(("PASS \(name)\n").utf8))
    }

    @MainActor static func main() async throws {
        let cube = Euclid.Mesh.cube(size: 1)
        let shifted = cube.translated(by: Vector(0.5, 0, 0))
        let union = try MeshBoolean.unionMeshes([cube, shifted])
        check("exact union volume", abs(union.signedVolume - 1.5) < 1e-6)
        check("internal faces removed", abs(union.surfaceArea - 8) < 1e-6)
        let identical = try MeshBoolean.unionMeshes([cube, cube])
        check("identical operands", abs(identical.signedVolume - 1) < 1e-6)
        let touching = try MeshBoolean.unionMeshes([cube, cube.translated(by: Vector(1, 0, 0))])
        check("touching operands", touching.isWatertight && abs(touching.surfaceArea - 10) < 1e-6)
        let reversed = try MeshBoolean.unionMeshes([cube.inverted(), shifted])
        check("winding repair", abs(reversed.signedVolume - 1.5) < 1e-6)
        let rebuilt = try VolumeUnion.generate([cube, shifted])
        check("reconstruction closed", rebuilt.isWatertight)
        check("reconstruction volume", abs(rebuilt.signedVolume - 1.5) / 1.5 < 0.02)
        check("reconstruction internal faces removed", abs(rebuilt.surfaceArea - 8) / 8 < 0.03)
        let separate = try VolumeUnion.generate([cube, cube.translated(by: Vector(2, 0, 0))])
        check("separate forms stay separate", separate.submeshes.count == 2)
        let contained = try VolumeUnion.generate([cube, cube.scaled(by: 0.5)])
        check("contained surfaces removed", contained.submeshes.count == 1 && abs(contained.signedVolume - 1) < 0.02)

        let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["MERGE_ASSET_DIRECTORY"]!)
        let space = Entity()
        var mixed: [[BooleanPart]] = []
        let assets = ["apple", "elephant", "crate", "chair", "table", "clock", "candlestick", "ukulele", "eraser", "pen"]
        for asset in assets {
            let source = try await Entity(contentsOf: folder.appendingPathComponent(asset + ".usdz"))
            let bounds = source.visualBounds(relativeTo: source)
            let scale = 0.28 / max(bounds.extents.x, max(bounds.extents.y, bounds.extents.z))
            let normalizer = Entity()
            normalizer.addChild(source)
            normalizer.scale = SIMD3(repeating: scale)
            normalizer.position = -bounds.center * scale
            let wrapper = Entity()
            wrapper.addChild(normalizer)
            space.addChild(wrapper)
            let originalTransform = source.transform
            let first = try RealityMeshBridge.snapshot(wrapper, relativeTo: space)
            mixed.append(first)
            wrapper.position.x = 0.10
            let second = try RealityMeshBridge.snapshot(wrapper, relativeTo: space)
            let started = ContinuousClock.now
            let mesh = try await Task.detached { try MeshBoolean.union([first, second]) }.value
            check("\(asset) overlapping pair closed", mesh.isWatertight && !mesh.isEmpty)
            let rendered = try await RealityMeshBridge.entity(from: mesh)
            let white = rendered.model!.materials[0] as! PhysicallyBasedMaterial
            check("\(asset) double-sided white render", white.faceCulling == .none && rendered.model!.materials.count == 1)
            check("\(asset) original untouched", source.transform == originalTransform)
            FileHandle.standardOutput.write(Data(("TIME \(asset): \(started.duration(to: .now)); polygons=\(mesh.polygons.count)\n").utf8))
            wrapper.removeFromParent()
        }
        let all = try await Task.detached { [mixed] in try MeshBoolean.union(mixed) }.value
        check("all ten different assets together", all.isWatertight && !all.isEmpty)
        let cancelled = Task.detached { [mixed] in try MeshBoolean.union(mixed) }
        cancelled.cancel()
        do {
            _ = try await cancelled.value
            preconditionFailure("Cancelled work must not produce a result")
        } catch is CancellationError { check("cancellation", true) }
        check("ALL BOOLEAN CHECKS", true)
    }
}
