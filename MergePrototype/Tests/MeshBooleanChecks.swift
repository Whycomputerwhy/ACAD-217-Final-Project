import Euclid
import Foundation
import RealityKit
import simd

@main
struct MeshBooleanChecks {
    private struct Edge: Hashable { let lo, hi: Int }
    private struct Face: Hashable { let a, b, c: Int }
    static func check(_ name: String, _ condition: @autoclosure () -> Bool) {
        precondition(condition(), name)
        FileHandle.standardOutput.write(Data(("PASS \(name)\n").utf8))
    }

    @MainActor static func main() async throws {
        let model = AppModel()
        model.selectViewMode(.inside)
        check("Inside requires a completed merge", model.viewMode == .normal)
        model.selectViewMode(.large)
        model.mergeState = .processing
        model.selectViewMode(.inside)
        check("processing cannot enter Inside", model.viewMode == .large)
        model.mergeState = .merged
        model.selectViewMode(.inside)
        check("merged model unlocks Inside", model.viewMode == .inside)
        check("Inside is twice Large", StudioViewMode.inside.scaleFactor == StudioViewMode.large.scaleFactor * 2)
        let cube = Euclid.Mesh.cube(size: 1)
        let sample = try InsideGeometry.sample(cube)
        check("cube interior has clearance", sample.clearance > 0.45)
        let eye = SIMD3<Float>(1.2, 1.65, -0.8)
        let translation = sample.translation(placingAt: eye, scale: StudioViewMode.inside.scaleFactor)
        check("chosen interior maps to current eyes", simd_length(sample.point * StudioViewMode.inside.scaleFactor + translation - eye) < 1e-5)
        let separatedCubes = Euclid.Mesh.merge([cube.translated(by: Vector(-2, 0, 0)), cube.translated(by: Vector(2, 0, 0))])
        let separateSample = try InsideGeometry.sample(separatedCubes)
        check("disconnected union does not place eyes in center gap", abs(separateSample.point.x) > 1.5 && separateSample.clearance > 0.45)
        let concave = try MeshBoolean.unionMeshes([
            cube.scaled(by: Vector(1, 3, 1)).translated(by: Vector(-1.5, 0, 0)),
            cube.scaled(by: Vector(1, 3, 1)).translated(by: Vector(1.5, 0, 0)),
            cube.scaled(by: Vector(4, 1, 1)).translated(by: Vector(0, -1, 0))
        ])
        let concaveSample = try InsideGeometry.sample(concave)
        check("concave union avoids empty bounding-box center", abs(concaveSample.point.x) > 1 || concaveSample.point.y < -0.5)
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
        let cylinder = Euclid.Mesh.cylinder(radius: 0.07, height: 0.18, slices: 32).flatteningNormals()
        let smoothCylinder = try MeshBoolean.unionMeshes([cylinder, cylinder])
        check("exact curved sides use smooth normals", smoothCylinder.polygons.contains { f in
            abs(f.plane.normal.y) < 0.01 && f.vertices.contains { $0.normal.dot(f.plane.normal) < 0.9999 }
        })
        check("exact smoothing preserves cylinder volume", abs(smoothCylinder.signedVolume - cylinder.signedVolume) < 1e-9)
        check("exact caps stay flat", smoothCylinder.polygons.filter { abs($0.plane.normal.y) > 0.99 }.allSatisfy { f in
            f.vertices.allSatisfy { $0.normal.dot(f.plane.normal) > 0.9999 }
        })
        check("exact box edges stay crisp", identical.polygons.allSatisfy { f in f.vertices.allSatisfy { $0.normal.dot(f.plane.normal) > 0.9999 } })
        checkSurface(smoothCylinder, label: "smooth cylinder")

        // Independent rippled plane fixture checks fairing quality and its safety limits.
        let grid = 13
        let ripple = (0..<(grid * grid)).map { i in
            Vector(Double(i % grid) * 0.1, Double(i / grid) * 0.1, (i % grid + i / grid).isMultiple(of: 2) ? 0.008 : -0.008)
        }
        var rippleTriangles: [SIMD3<Int32>] = []
        for y in 0..<(grid - 1) { for x in 0..<(grid - 1) {
            let a = Int32(x + y * grid), b = a + 1, c = a + Int32(grid), d = c + 1
            rippleTriangles += [[a,b,d], [a,d,c]]
        } }
        let fair = try VolumeUnion.smoothPositions(ripple, triangles: rippleTriangles, step: 0.1)
        let interior = (0..<ripple.count).filter { (2...10).contains($0 % grid) && (2...10).contains($0 / grid) }
        let beforeRipple = interior.reduce(0) { $0 + pow(ripple[$1].z, 2) }
        let afterRipple = interior.reduce(0) { $0 + pow(fair[$1].z, 2) }
        check("surface fairing reduces stair-step roughness", afterRipple < beforeRipple * 0.64)
        check("surface movement stays within quarter cell", zip(ripple, fair).allSatisfy { ($0 - $1).length <= 0.025000001 })
        check("surface fairing never flips faces", rippleTriangles.allSatisfy { t in
            let a = Int(t.x), b = Int(t.y), c = Int(t.z)
            return (fair[b] - fair[a]).cross(fair[c] - fair[a]).dot((ripple[b] - ripple[a]).cross(ripple[c] - ripple[a])) > 0
        })

        let rebuilt = try VolumeUnion.generate([cube, shifted])
        check("reconstruction closed", rebuilt.isWatertight)
        checkSurface(rebuilt, label: "reconstruction")
        check("reconstruction volume", abs(rebuilt.signedVolume - 1.5) / 1.5 < 0.02)
        check("reconstruction internal faces removed", abs(rebuilt.surfaceArea - 8) / 8 < 0.03)
        let separate = try VolumeUnion.generate([cube, cube.translated(by: Vector(2, 0, 0))])
        check("separate forms stay separate", componentCount(separate) == 2)
        let contained = try VolumeUnion.generate([cube, cube.scaled(by: 0.5)])
        check("contained surfaces removed", componentCount(contained) == 1 && abs(contained.signedVolume - 1) < 0.02)

        // The old 128-cell reconstruction bridged this 2.5 mm gap. Keep the
        // physical feature open instead of merely producing more triangles.
        let gap = 0.0025
        let railWidth = (0.28 - gap) / 2
        let rail = cube.scaled(by: Vector(railWidth, 0.06, 0.06))
        let fineGap = try VolumeUnion.generate([
            rail.translated(by: Vector(-(railWidth + gap) / 2, 0, 0)),
            rail.translated(by: Vector((railWidth + gap) / 2, 0, 0))
        ])
        check("2.5 mm gap remains open", componentCount(fineGap) == 2)
        let railVolume = 2 * railWidth * 0.06 * 0.06
        check("fine-feature volume error below one percent", abs(fineGap.signedVolume / railVolume - 1) < 0.01)
        checkSurface(fineGap, label: "fine gap")

        // A smallest-scale tabletop object also exercises the 0.5 mm floor.
        let smallCube = Euclid.Mesh.cube(size: 0.07)
        let smallDetail = try VolumeUnion.generate([smallCube])
        check("small-scale reconstruction volume", abs(smallDetail.signedVolume / pow(0.07, 3) - 1) < 0.03)
        checkSurface(smallDetail, label: "small-scale reconstruction")

        // A two-hand edit changes the source root, not its normalized mesh child.
        let editedSpace = Entity()
        let edited = Entity()
        edited.addChild(ModelEntity(mesh: .generateBox(size: 1)))
        editedSpace.addChild(edited)
        edited.scale = SIMD3(repeating: 0.2)
        edited.orientation = simd_quatf(angle: 0.7, axis: simd_normalize(SIMD3<Float>(1,2,3)))
        edited.position = [0.1, 0.2, -0.1]
        let editedFirst = try RealityMeshBridge.snapshot(edited, relativeTo: editedSpace)
        edited.position += edited.orientation.act(SIMD3<Float>(0.1,0,0))
        let editedTransform = edited.transform
        let editedSecond = try RealityMeshBridge.snapshot(edited, relativeTo: editedSpace)
        let editedUnion = try await Task.detached { try MeshBoolean.union([editedFirst, editedSecond]) }.value
        check("rotated scaled sources merge at edited transforms", abs(editedUnion.signedVolume - 0.012) / 0.012 < 0.03)
        checkSurface(editedUnion, label: "rotated scaled sources")
        check("Merge preserves edited source transform", edited.transform == editedTransform)

        let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["MERGE_ASSET_DIRECTORY"]!)
        let space = Entity()
        var mixed: [[BooleanPart]] = []
        let assets = ObjectCatalogGroup.allAssets
        for asset in assets {
            let source = try await Entity(contentsOf: folder.appendingPathComponent(asset + ".usdz"))
            let bounds = source.visualBounds(relativeTo: source)
            let scale = StudioVisualSettings.modelExtent / max(bounds.extents.x, max(bounds.extents.y, bounds.extents.z))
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
            checkSurface(mesh, label: asset)
            let rendered = try await RealityMeshBridge.entity(from: mesh)
            if asset == "apple" || asset == "chair" {
                let uploaded = await Euclid.Mesh(rendered.model!.mesh)
                checkSurface(uploaded, label: asset + " RealityKit upload")
            }
            let white = rendered.model!.materials[0] as! PhysicallyBasedMaterial
            check("\(asset) double-sided white render", white.faceCulling == .none && rendered.model!.materials.count == 1)
            check("\(asset) original untouched", source.transform == originalTransform)
            let interior = try await Task.detached { try InsideGeometry.sample(mesh) }.value
            check("\(asset) eyes inside merged boundary", contains(interior.point, in: mesh))
            check("\(asset) interior clearance", interior.clearance > 0)
            let lining = try await RealityMeshBridge.interiorEntity(from: mesh)
            let interiorWhite = lining.model!.materials[0] as! PhysicallyBasedMaterial
            check("\(asset) inward lit material", interiorWhite.faceCulling == .back && interiorWhite.emissiveIntensity > 0)
            FileHandle.standardOutput.write(Data(("TIME \(asset): \(started.duration(to: .now)); polygons=\(mesh.polygons.count)\n").utf8))
            wrapper.removeFromParent()
        }
        let all = try await Task.detached { [mixed] in try MeshBoolean.union(mixed) }.value
        check("all catalog assets together", all.isWatertight && !all.isEmpty)
        checkSurface(all, label: "mixed catalog assets")
        let mixedInterior = try await Task.detached { try InsideGeometry.sample(all) }.value
        check("mixed model interior", contains(mixedInterior.point, in: all))
        let cancelled = Task.detached { [mixed] in try MeshBoolean.union(mixed) }
        cancelled.cancel()
        do {
            _ = try await cancelled.value
            preconditionFailure("Cancelled work must not produce a result")
        } catch is CancellationError { check("cancellation", true) }
        check("ALL BOOLEAN CHECKS", true)
    }

    /// The previous surface-net output was watertight but still contained flipped
    /// triangles and edges used four times. Audit actual rendered triangles too.
    static func checkSurface(_ mesh: Euclid.Mesh, label: String) {
        var vertexIDs: [Vector: Int] = [:]
        var edges: [Edge: (count: Int, winding: Int)] = [:]
        var faces: Set<Face> = []
        var badNormals = 0
        var duplicateFaces = 0
        for face in mesh.triangulate().polygons {
            let indices = face.vertices.map { vertex -> Int in
                let n = vertex.normal
                if !n.x.isFinite || !n.y.isFinite || !n.z.isFinite || abs(n.length - 1) > 1e-4 || n.dot(face.plane.normal) <= 0 {
                    badNormals += 1
                }
                if let id = vertexIDs[vertex.position] { return id }
                let id = vertexIDs.count
                vertexIDs[vertex.position] = id
                return id
            }
            let sorted = indices.sorted()
            if !faces.insert(Face(a: sorted[0], b: sorted[1], c: sorted[2])).inserted { duplicateFaces += 1 }
            for i in 0..<3 {
                let a = indices[i], b = indices[(i + 1) % 3]
                let edge = Edge(lo: min(a, b), hi: max(a, b))
                let previous = edges[edge] ?? (0, 0)
                edges[edge] = (previous.count + 1, previous.winding + (a < b ? 1 : -1))
            }
        }
        check("\(label) oriented two-manifold", edges.values.allSatisfy { $0.count == 2 && $0.winding == 0 })
        check("\(label) outward finite normals", badNormals == 0)
        check("\(label) no duplicate triangles", duplicateFaces == 0)
    }

    /// Indexed union-find avoids quadratic coplanar grouping on dense surfaces.
    static func componentCount(_ mesh: Euclid.Mesh) -> Int {
        var ids: [Vector: Int] = [:]
        var parents: [Int] = []
        func id(_ point: Vector) -> Int {
            if let id = ids[point] { return id }
            let id = parents.count
            ids[point] = id; parents.append(id)
            return id
        }
        func root(_ id: Int) -> Int {
            var node = id
            while parents[node] != node {
                let ancestor = parents[parents[node]]
                parents[node] = ancestor
                node = ancestor
            }
            return node
        }
        for face in mesh.polygons {
            let vertices = face.vertices.map { id($0.position) }
            for vertex in vertices.dropFirst() {
                let a = root(vertices[0]), b = root(vertex)
                if a != b { parents[max(a, b)] = min(a, b) }
            }
        }
        return Set(parents.indices.map { root($0) }).count
    }

    /// Independent oblique-ray parity check; deduplicate shared-edge intersections.
    static func contains(_ point: SIMD3<Float>, in mesh: Euclid.Mesh) -> Bool {
        let p = SIMD3<Double>(point)
        let direction = simd_normalize(SIMD3<Double>(1, 0.217, 0.139))
        var hits: [Double] = []
        for face in mesh.triangulate().polygons {
            let vertices = face.vertices.map { SIMD3<Double>($0.position.x, $0.position.y, $0.position.z) }
            let edge1 = vertices[1] - vertices[0], edge2 = vertices[2] - vertices[0]
            let h = simd_cross(direction, edge2), a = simd_dot(edge1, h)
            if abs(a) < 1e-12 { continue }
            let s = p - vertices[0], u = simd_dot(s, h) / a
            if u < 0 || u > 1 { continue }
            let q = simd_cross(s, edge1), v = simd_dot(direction, q) / a
            if v < 0 || u + v > 1 { continue }
            let t = simd_dot(edge2, q) / a
            if t > 1e-8 { hits.append(t) }
        }
        let sorted = hits.sorted()
        let unique = sorted.enumerated().filter { i, value in i == 0 || value - sorted[i - 1] > 1e-7 }
        return !unique.count.isMultiple(of: 2)
    }
}
