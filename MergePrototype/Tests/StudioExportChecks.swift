import Euclid
import Foundation
import RealityKit
import simd

@main struct StudioExportChecks {
    @MainActor static func main() async throws {
        StudioSourceAsset.registerComponent()
        let resources = URL(fileURLWithPath: ProcessInfo.processInfo.environment["MERGE_ASSET_DIRECTORY"]!, isDirectory: true)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("MergeExportChecks-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let space = Entity()
        space.position = [2,0.72,-3]
        space.orientation = simd_quatf(angle: 0.8, axis: [0,1,0])
        var sources: [Entity] = []
        for (i, asset) in (ObjectCatalogGroup.allAssets + ["apple"]).enumerated() {
            let source = try await placed(asset, resources: resources)
            source.position = [Float(i)*0.4,0.2,0.1]
            source.orientation = simd_quatf(angle: 0.3, axis: simd_normalize(SIMD3<Float>(1,2,0)))
            source.scale = SIMD3(repeating: 0.7 + Float(i % 3)*0.25)
            space.addChild(source); sources.append(source)
        }
        let transforms = sources.map(\.transform)
        let expected = space.visualBounds(relativeTo: space)
        let sourceMaterials = materialCounts(space)
        let captures = try StudioExport.captureSources(sources, relativeTo: space, resources: resources)
        let package = try await Task.detached { try StudioExport.unmergedArchive(captures) }.value
        let unmergedURL = directory.appendingPathComponent("AllAssets.usdz")
        try package.write(to: unmergedURL)
        let reloaded = try await Entity(contentsOf: unmergedURL)
        sameBounds(expected, reloaded.visualBounds(relativeTo: reloaded))
        precondition(materialCounts(reloaded) == sourceMaterials, "Original textures/materials must remain attached")
        precondition(sources.map(\.transform) == transforms)
        print("PASS: all 16 assets plus duplicate; transformed bounds; material/texture counts; original transforms")

        let cubesSpace = Entity()
        let a = try await placed("shape_box", resources: resources)
        let b = try await placed("shape_box", resources: resources)
        a.position = [0,0.141,0]; b.position = [0.1,0.141,0]
        cubesSpace.addChild(a); cubesSpace.addChild(b)
        let records = try StudioExport.captureSources([a,b], relativeTo: cubesSpace, resources: resources)
        let originalGeometry = try [a,b].map { try RealityMeshBridge.snapshot($0, relativeTo: cubesSpace) }
        let url = try await Task.detached {
            try StudioExport.write(sources: records, originals: originalGeometry, merged: nil, to: directory.appendingPathComponent("BeforeMerge"))
        }.value
        try unpack(url)
        let union = try await Task.detached { try MeshBoolean.union(originalGeometry) }.value
        try await checkMerged(directory.appendingPathComponent("BeforeMerge/Merged.usdz"), expected: union)
        let unmerged = try await Entity(contentsOf: directory.appendingPathComponent("BeforeMerge/Unmerged.usdz"))
        sameBounds(cubesSpace.visualBounds(relativeTo: cubesSpace), unmerged.visualBounds(relativeTo: unmerged))
        print("PASS: Export before Merge creates separate editable originals and a merged white USDZ")

        let merged = try await RealityMeshBridge.entity(from: union)
        cubesSpace.addChild(merged)
        a.isEnabled = false; b.isEnabled = false
        let mergedSnapshot = try StudioExport.captureMerged(merged, relativeTo: cubesSpace)
        let after = try await Task.detached {
            try StudioExport.write(sources: records, originals: [], merged: mergedSnapshot, to: directory.appendingPathComponent("AfterMerge"))
        }.value
        try unpack(after)
        try await checkMerged(directory.appendingPathComponent("AfterMerge/Merged.usdz"), expected: union)
        precondition(!a.isEnabled && !b.isEnabled, "Export must not change editing visibility")
        print("PASS: Export after Merge reuses visible geometry and preserves hidden originals")

        // Exercise a mesh with more than 65,535 vertices and smooth normals.
        let denseMesh = Euclid.Mesh.sphere(radius: 0.14, slices: 384, stacks: 192)
        precondition(denseMesh.polygons.contains { face in face.vertices.contains { $0.normal.dot(face.plane.normal) < 0.999999 } }, "Dense fixture must exercise smooth normals")
        let denseEntity = try await RealityMeshBridge.entity(from: denseMesh)
        let denseSnapshot = try StudioExport.captureMerged(denseEntity, relativeTo: denseEntity)
        precondition(denseSnapshot.reduce(0) { $0 + $1.positions.count } > 65_535)
        let denseURL = try await Task.detached {
            try StudioExport.write(sources: records, originals: [], merged: denseSnapshot, to: directory.appendingPathComponent("Dense"))
        }.value
        try unpack(denseURL)
        try await checkMerged(directory.appendingPathComponent("Dense/Merged.usdz"), expected: denseMesh)
        print("PASS: dense mesh above 65,535 vertices; bounds, volume, smooth normals and full-width indices")

        let cancelledDirectory = directory.appendingPathComponent("Cancelled")
        let cancelled = Task.detached {
            while !Task.isCancelled { await Task.yield() }
            return try StudioExport.write(sources: records, originals: originalGeometry, merged: nil, to: cancelledDirectory)
        }
        cancelled.cancel()
        do { _ = try await cancelled.value; preconditionFailure("Cancelled export must not succeed") }
        catch is CancellationError { precondition(!FileManager.default.fileExists(atPath: cancelledDirectory.path)) }
        print("PASS: cancellation clears partial export files")
        print("PASS ALL EXPORT CHECKS")
    }

    @MainActor static func placed(_ asset: String, resources: URL) async throws -> Entity {
        let geometry = try await Entity(contentsOf: resources.appendingPathComponent(asset + ".usdz"))
        let source = Entity(), normalizer = Entity()
        source.addChild(normalizer); normalizer.addChild(geometry)
        let bounds = geometry.visualBounds(relativeTo: source)
        let scale: Float = 0.28 / max(bounds.extents.x,max(bounds.extents.y,bounds.extents.z))
        normalizer.scale = SIMD3(repeating: scale); normalizer.position = -bounds.center*scale
        source.components.set(StudioSourceAsset(asset: asset))
        return source
    }
    static func sameBounds(_ a: BoundingBox, _ b: BoundingBox) {
        precondition(simd_length(a.min-b.min)<0.0001 && simd_length(a.max-b.max)<0.0001,"Export must preserve bounds in tabletop meters")
    }
    @MainActor static func materialCounts(_ entity: Entity) -> SIMD3<Int> {
        var result = SIMD3<Int>.zero
        if let model = entity.components[ModelComponent.self] {
            result.x += 1; result.y += model.materials.count
            result.z += model.materials.filter { ($0 as? PhysicallyBasedMaterial)?.baseColor.texture != nil }.count
        }
        for child in entity.children { result &+= materialCounts(child) }
        return result
    }
    static func unpack(_ url: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        process.arguments = ["-q",url.path,"-d",url.deletingLastPathComponent().path]
        try process.run(); process.waitUntilExit(); precondition(process.terminationStatus == 0)
    }
    @MainActor static func checkMerged(_ url: URL, expected: Euclid.Mesh) async throws {
        let entity = try await Entity(contentsOf: url)
        let snapshot = try StudioExport.captureMerged(entity, relativeTo: entity)
        let mesh = try StudioExport.meshFromSnapshot(snapshot)
        precondition(mesh.isWatertight && abs(mesh.signedVolume / expected.signedVolume-1)<0.0001)
        precondition(mesh.triangulate().polygons.count == expected.triangulate().polygons.count)
        precondition(mesh.polygons.allSatisfy { face in face.vertices.allSatisfy { $0.normal.length.isFinite && $0.normal.dot(face.plane.normal)>0 } })
        if expected.polygons.contains(where: { face in face.vertices.contains { $0.normal.dot(face.plane.normal) < 0.999999 } }) {
            precondition(mesh.polygons.contains { face in face.vertices.contains { $0.normal.dot(face.plane.normal) < 0.999999 } }, "Export must retain smooth normals instead of flattening them")
        }
        precondition(materialCounts(entity).z == 0, "The merged model must use an untextured white material")
    }
}
