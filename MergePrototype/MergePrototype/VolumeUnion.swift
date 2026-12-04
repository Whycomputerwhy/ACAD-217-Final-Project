import Euclid
import Foundation

/// Robust fallback for scanned assets with self-intersections or troublesome coplanar faces.
/// Samples the union's interior, then extracts one shared boundary. No connecting geometry.
enum VolumeUnion {
    private static let gridResolution = 160.0
    private static let minimumStep = 0.0005
    private static let isoLevel: Float = 0.47
    private static let intersectionMargin = 0.002
    private static let normalSmoothingPasses = 16
    private static let surfaceSmoothingCycles = 4
    private static let surfaceSmoothingFactors = [0.45, -0.47]
    private static let maximumDisplacementInCells = 0.25
    private static let creaseAgreement = 0.25
    private struct Crossing { let x: Double; let delta: Int }
    private struct Sample { let position: Vector; let id: UInt32 }
    private struct EdgeUse { var count = 0; var winding = 0 }

    static func generate(_ solids: [Euclid.Mesh]) throws -> Euclid.Mesh {
        let bounds = solids.reduce(Bounds.empty) { $0.union($1.bounds) }
        let size = bounds.size
        // Use finer default sampling while bounding the longest grid dimension.
        let step = max(max(size.x, max(size.y, size.z)) / gridResolution, minimumStep)
        let origin = bounds.min - Vector(3.173, 3.371, 3.619) * step
        let nx = Int(ceil(size.x / step)) + 8
        let ny = Int(ceil(size.y / step)) + 8
        let nz = Int(ceil(size.z / step)) + 8
        let plane = nx * ny
        var field = [Float](repeating: 0, count: plane * nz)

        // Nonzero winding along parallel rays keeps overlapping solids filled.
        var rows = [[Crossing]](repeating: [], count: ny * nz)
        for solid in solids {
            try Task.checkCancellation()
            for (index, polygon) in solid.triangulate(isCancelled: { Task.isCancelled }).polygons.enumerated() {
                if index.isMultiple(of: 256) { try Task.checkCancellation() }
                let vertices = polygon.vertices
                let a = (vertices[0].position - origin) / step
                let b = (vertices[1].position - origin) / step
                let c = (vertices[2].position - origin) / step
                let area = (b.y - a.y) * (c.z - a.z) - (b.z - a.z) * (c.y - a.y)
                if abs(area) < 1e-12 { continue }
                let y0 = max(0, Int(ceil(min(a.y, min(b.y, c.y)))))
                let y1 = min(ny - 1, Int(floor(max(a.y, max(b.y, c.y)))))
                let z0 = max(0, Int(ceil(min(a.z, min(b.z, c.z)))))
                let z1 = min(nz - 1, Int(floor(max(a.z, max(b.z, c.z)))))
                if y0 > y1 || z0 > z1 { continue }
                for z in z0...z1 {
                    for y in y0...y1 {
                        let dy = Double(y) - a.y, dz = Double(z) - a.z
                        let u = (dy * (c.z - a.z) - dz * (c.y - a.y)) / area
                        let v = ((b.y - a.y) * dz - (b.z - a.z) * dy) / area
                        if u >= 0, v >= 0, u + v <= 1 {
                            rows[y + ny * z].append(Crossing(x: a.x + u * (b.x - a.x) + v * (c.x - a.x), delta: area < 0 ? 1 : -1))
                        }
                    }
                }
            }
        }
        for z in 0..<nz {
            try Task.checkCancellation()
            for y in 0..<ny {
                let crossings = rows[y + ny * z].sorted { $0.x < $1.x }
                var winding = 0
                var entry = 0.0
                for crossing in crossings {
                    let previous = winding
                    winding += crossing.delta
                    if previous == 0, winding != 0 { entry = crossing.x }
                    if previous != 0, winding == 0 {
                        let start = max(0, Int(ceil(entry - 0.5)))
                        let end = min(nx - 1, Int(floor(crossing.x + 0.5)))
                        if start <= end {
                            for x in start...end {
                                // Sub-voxel coverage preserves the actual crossing
                                // location instead of rounding every row to blocks.
                                let coverage = Float(min(1, max(0, min(Double(x) - entry, crossing.x - Double(x)) + 0.5)))
                                let i = x + y * nx + z * plane
                                field[i] = max(field[i], coverage)
                            }
                        }
                    }
                }
            }
        }
        rows.removeAll()
        // Suppress grid artifacts. Features and gaps below the sample spacing may disappear.
        var buffer = field
        for stride in [1, nx, plane] {
            for z in 1..<(nz - 1) {
                try Task.checkCancellation()
                for y in 1..<(ny - 1) {
                    let row = z * plane + y * nx
                    for x in 1..<(nx - 1) {
                        let i = row + x
                        buffer[i] = (field[i - stride] + 2 * field[i] + field[i + stride]) * 0.25
                    }
                }
            }
            swap(&field, &buffer)
        }
        buffer.removeAll()
        let iso = isoLevel
        let offsets = [0, 1, nx + 1, nx, plane, plane + 1, plane + nx + 1, plane + nx]
        // Six tetrahedra share the same body diagonal in every grid cell.
        // This resolves ambiguous saddle cells without folded surface-net quads.
        let tetrahedra = [[0, 5, 1, 6], [0, 1, 2, 6], [0, 2, 3, 6], [0, 3, 7, 6], [0, 7, 4, 6], [0, 4, 5, 6]]
        var edges: [UInt64: Sample] = [:]
        var edgeUses: [UInt64: EdgeUse] = [:]
        var polygons: [Polygon] = []
        func coordinate(_ i: Int) -> Vector { Vector(Double(i % nx), Double((i / nx) % ny), Double(i / plane)) }
        func intersection(_ a: Int, _ b: Int) -> Sample {
            let lo = min(a, b), hi = max(a, b)
            let key = UInt64(lo) << 32 | UInt64(hi)
            if let value = edges[key] { return value }
            let fraction = Double((iso - field[lo]) / (field[hi] - field[lo]))
            // Keep distinct intersections safely apart after Float32 upload.
            let t = min(1 - intersectionMargin, max(intersectionMargin, fraction))
            let p = coordinate(lo), q = coordinate(hi)
            let sample = Sample(position: origin + (p + (q - p) * t) * step, id: UInt32(edges.count))
            edges[key] = sample
            return sample
        }
        func triangle(_ a: Sample, _ b: Sample, _ c: Sample, outward: Vector) {
            let reversed = (b.position - a.position).cross(c.position - a.position).dot(outward) < 0
            let points = reversed ? [a, c, b] : [a, b, c]
            if let face = Polygon(points.map(\.position)) {
                polygons.append(face)
                for i in 0..<3 {
                    let a = points[i].id, b = points[(i + 1) % 3].id
                    let key = UInt64(min(a, b)) << 32 | UInt64(max(a, b))
                    edgeUses[key, default: EdgeUse()].count += 1
                    edgeUses[key, default: EdgeUse()].winding += a < b ? 1 : -1
                }
            }
        }
        for z in 1..<(nz - 2) {
            try Task.checkCancellation()
            for y in 1..<(ny - 2) {
                for x in 1..<(nx - 2) {
                    let base = x + y * nx + z * plane
                    let state = field[base] > iso
                    if offsets.dropFirst().allSatisfy({ (field[base + $0] > iso) == state }) { continue }
                    let nodes = offsets.map { base + $0 }
                    let values = nodes.map { field[$0] > iso }
                    for tetrahedron in tetrahedra {
                        let inside = tetrahedron.filter { values[$0] }.map { nodes[$0] }
                        let outside = tetrahedron.filter { !values[$0] }.map { nodes[$0] }
                        if inside.isEmpty || outside.isEmpty { continue }
                        let inner = inside.reduce(Vector.zero) { $0 + coordinate($1) } / Double(inside.count)
                        let outer = outside.reduce(Vector.zero) { $0 + coordinate($1) } / Double(outside.count)
                        let outward = outer - inner
                        if inside.count == 1 {
                            let points = outside.map { intersection(inside[0], $0) }
                            triangle(points[0], points[1], points[2], outward: outward)
                        } else if outside.count == 1 {
                            let points = inside.map { intersection(outside[0], $0) }
                            triangle(points[0], points[1], points[2], outward: outward)
                        } else {
                            let a = intersection(inside[0], outside[0]), b = intersection(inside[0], outside[1])
                            let c = intersection(inside[1], outside[0]), d = intersection(inside[1], outside[1])
                            if (a.position - d.position).lengthSquared < (b.position - c.position).lengthSquared {
                                triangle(a, b, d, outward: outward)
                                triangle(a, d, c, outward: outward)
                            } else {
                                triangle(a, b, c, outward: outward)
                                triangle(b, d, c, outward: outward)
                            }
                        }
                    }
                }
            }
        }
        edges.removeAll()
        try Task.checkCancellation()
        // Watertightness alone accepts edges used four times; require a closed,
        // consistently oriented two-manifold before displaying the surface.
        guard edgeUses.values.allSatisfy({ $0.count == 2 && $0.winding == 0 }) else { throw MeshBoolean.Failure.invalidResult }
        edgeUses.removeAll()
        // Optional fairing may never make an otherwise valid merge fail.
        do {
            let result = Euclid.Mesh(try shadingNormals(polygons, step: step))
            if !result.isEmpty, result.isWatertight { return result }
        } catch is CancellationError { throw CancellationError() }
        catch { /* Use the original surface if optional fairing degenerates a face. */ }
        let fallback = Euclid.Mesh(try shadingNormals(polygons, step: 0))
        guard !fallback.isEmpty, fallback.isWatertight else { throw MeshBoolean.Failure.invalidResult }
        return fallback
    }

    /// Derive lighting normals from the triangles actually rendered, not the
    /// coarse occupancy gradient (which can point through a nearby thin sheet).
    private static func shadingNormals(_ polygons: [Polygon], step: Double) throws -> [Polygon] {
        var vertexIDs: [Vector: Int] = [:]
        var positions: [Vector] = []
        var triangles: [SIMD3<Int32>] = []
        var weights: [Double] = []
        triangles.reserveCapacity(polygons.count)
        weights.reserveCapacity(polygons.count)
        func id(_ point: Vector) -> Int {
            if let id = vertexIDs[point] { return id }
            let id = positions.count
            vertexIDs[point] = id
            positions.append(point)
            return id
        }
        for (index, face) in polygons.enumerated() {
            if index.isMultiple(of: 1024) { try Task.checkCancellation() }
            let p = face.vertices
            let a = id(p[0].position), b = id(p[1].position), c = id(p[2].position)
            triangles.append([Int32(a), Int32(b), Int32(c)])
        }
        vertexIDs.removeAll()
        if step > 0 { positions = try smoothPositions(positions, triangles: triangles, step: step) }
        var sums = [Vector](repeating: .zero, count: positions.count)
        for (index, t) in triangles.enumerated() {
            if index.isMultiple(of: 1024) { try Task.checkCancellation() }
            let a = Int(t.x), b = Int(t.y), c = Int(t.z)
            let weighted = (positions[b] - positions[a]).cross(positions[c] - positions[a])
            sums[a] += weighted
            sums[b] += weighted
            sums[c] += weighted
            weights.append(weighted.length)
        }
        var normals = sums.map { $0.normalized() }
        sums.removeAll()
        // Smooth only lighting normals over indexed adjacency. This removes
        // voxel lighting bands without moving or shrinking the actual surface.
        for _ in 0..<normalSmoothingPasses {
            var next = [Vector](repeating: .zero, count: normals.count)
            for (index, triangle) in triangles.enumerated() {
                if index.isMultiple(of: 1024) { try Task.checkCancellation() }
                let a = Int(triangle.x), b = Int(triangle.y), c = Int(triangle.z)
                let mean = (normals[a] + normals[b] + normals[c]) * weights[index]
                next[a] += mean
                next[b] += mean
                next[c] += mean
            }
            for i in normals.indices { normals[i] = (normals[i] + next[i].normalized()).normalized() }
        }
        return try polygons.enumerated().map { index, face in
            if index.isMultiple(of: 1024) { try Task.checkCancellation() }
            let ids = triangles[index]
            let a = positions[Int(ids.x)], b = positions[Int(ids.y)], c = positions[Int(ids.z)]
            let faceNormal = (b - a).cross(c - a).normalized()
            let vertices = face.vertices.enumerated().map { corner, _ in
                let smooth = normals[Int(ids[corner])]
                // Preserve a crease when the smoothed normal would face away.
                let id = Int(ids[corner])
                let normal = smooth.dot(faceNormal) > creaseAgreement ? smooth : faceNormal
                return Vertex(positions[id], normal)
            }
            guard let result = Polygon(vertices) else { throw MeshBoolean.Failure.invalidResult }
            return result
        }
    }

    /// Bounded Taubin-style fairing removes voxel stair steps without subdivision.
    /// Local backtracking rejects flips; connected components/indices never change.
    static func smoothPositions(_ original: [Vector], triangles: [SIMD3<Int32>], step: Double) throws -> [Vector] {
        var positions = original
        let limit = step * maximumDisplacementInCells
        var counts = [Double](repeating: 0, count: positions.count)
        for t in triangles {
            counts[Int(t.x)] += 2; counts[Int(t.y)] += 2; counts[Int(t.z)] += 2
        }
        for _ in 0..<surfaceSmoothingCycles {
            for factor in surfaceSmoothingFactors {
                var sums = [Vector](repeating: .zero, count: positions.count)
                for (i, t) in triangles.enumerated() {
                    if i.isMultiple(of: 1024) { try Task.checkCancellation() }
                    let a = Int(t.x), b = Int(t.y), c = Int(t.z)
                    sums[a] += positions[b] + positions[c]
                    sums[b] += positions[a] + positions[c]
                    sums[c] += positions[a] + positions[b]
                }
                var moves = [Vector](repeating: .zero, count: positions.count)
                for i in positions.indices where counts[i] > 0 {
                    let proposed = positions[i] + (sums[i] / counts[i] - positions[i]) * factor
                    let displacement = proposed - original[i]
                    let bounded = displacement.length > limit ? original[i] + displacement.normalized() * limit : proposed
                    moves[i] = bounded - positions[i]
                }
                sums.removeAll()
                var accepted: [Vector]?
                for _ in 0..<12 {
                    try Task.checkCancellation()
                    let next = positions.indices.map { positions[$0] + moves[$0] }
                    var reduce = [Bool](repeating: false, count: positions.count)
                    var valid = true
                    for (i, t) in triangles.enumerated() {
                        if i.isMultiple(of: 1024) { try Task.checkCancellation() }
                        let a = Int(t.x), b = Int(t.y), c = Int(t.z)
                        let reference = (original[b] - original[a]).cross(original[c] - original[a])
                        let face = (next[b] - next[a]).cross(next[c] - next[a])
                        if face.dot(reference) <= reference.lengthSquared * 0.05 {
                            valid = false; reduce[a] = true; reduce[b] = true; reduce[c] = true
                        }
                    }
                    if valid { accepted = next; break }
                    for i in positions.indices where reduce[i] { moves[i] *= 0.5 }
                }
                if let accepted { positions = accepted }
            }
        }
        guard Set(positions).count == positions.count else { return original }
        return positions
    }

}
