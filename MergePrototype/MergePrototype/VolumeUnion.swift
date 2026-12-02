import Euclid
import Foundation

/// Robust fallback for scanned assets with self-intersections or troublesome coplanar faces.
/// Samples the union's interior, then extracts one shared boundary. No connecting geometry.
enum VolumeUnion {
    private struct Crossing { let x: Double; let delta: Int }
    private struct Sample { let position: Vector; let normal: Vector }

    static func generate(_ solids: [Euclid.Mesh]) throws -> Euclid.Mesh {
        let bounds = solids.reduce(Bounds.empty) { $0.union($1.bounds) }
        let size = bounds.size
        // Bound memory and retain roughly millimeter-scale detail on the tabletop.
        let step = max(max(size.x, max(size.y, size.z)) / 176, 0.0008)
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
                var previous = 0.0
                for crossing in crossings {
                    if winding != 0 {
                        let start = max(0, Int(ceil(previous)))
                        let end = min(nx - 1, Int(floor(crossing.x)))
                        if start <= end {
                            for x in start...end { field[x + y * nx + z * plane] = 1 }
                        }
                    }
                    winding += crossing.delta
                    previous = crossing.x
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
        let iso: Float = 0.47 // Avoid samples exactly on the extraction threshold.
        let offsets = [0, 1, nx + 1, nx, plane, plane + 1, plane + nx + 1, plane + nx]
        let cubeEdges = [(0, 1), (1, 2), (2, 3), (3, 0), (4, 5), (5, 6), (6, 7), (7, 4), (0, 4), (1, 5), (2, 6), (3, 7)]
        var cells: [Int: Sample] = [:]
        var edges: [UInt64: Sample] = [:]
        var polygons: [Polygon] = []
        func coordinate(_ i: Int) -> Vector { Vector(Double(i % nx), Double((i / nx) % ny), Double(i / plane)) }
        func gradient(_ i: Int) -> Vector {
            Vector(Double(field[i - 1] - field[i + 1]), Double(field[i - nx] - field[i + nx]), Double(field[i - plane] - field[i + plane]))
        }
        func intersection(_ a: Int, _ b: Int) -> Sample {
            let lo = min(a, b), hi = max(a, b)
            let key = UInt64(lo) << 32 | UInt64(hi)
            if let value = edges[key] { return value }
            let t = Double((iso - field[lo]) / (field[hi] - field[lo]))
            let p = coordinate(lo), q = coordinate(hi)
            let normal = gradient(lo) * (1 - t) + gradient(hi) * t
            let sample = Sample(position: origin + (p + (q - p) * t) * step, normal: normal.normalized())
            edges[key] = sample
            return sample
        }
        func triangle(_ a: Sample, _ b: Sample, _ c: Sample, outward: Vector) {
            let reversed = (b.position - a.position).cross(c.position - a.position).dot(outward) < 0
            let points = reversed ? [a, c, b] : [a, b, c]
            if let face = Polygon(points.map { Vertex($0.position, $0.normal) }) { polygons.append(face) }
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
                    let points = cubeEdges.compactMap { a, b in
                        values[a] != values[b] ? intersection(nodes[a], nodes[b]) : nil
                    }
                    let position = points.reduce(Vector.zero) { $0 + $1.position } / Double(points.count)
                    let normal = points.reduce(Vector.zero) { $0 + $1.normal }.normalized()
                    cells[base] = Sample(position: position, normal: normal)
                }
            }
        }
        edges.removeAll()
        // Surface nets: one vertex per boundary cell, joined around each crossed edge.
        // Shared vertices keep the result closed and use far fewer triangles than tetrahedra.
        let directions = [
            (1, [0, -nx, -nx - plane, -plane], Vector(1, 0, 0)),
            (nx, [0, -plane, -plane - 1, -1], Vector(0, 1, 0)),
            (plane, [0, -1, -1 - nx, -nx], Vector(0, 0, 1))
        ]
        for (index, base) in cells.keys.sorted().enumerated() {
            if index.isMultiple(of: 1024) { try Task.checkCancellation() }
            let state = field[base] > iso
            for (stride, neighbors, axis) in directions {
                if (field[base + stride] > iso) == state { continue }
                let points = neighbors.compactMap { cells[base + $0] }
                guard points.count == 4 else { throw MeshBoolean.Failure.invalidResult }
                let outward = state ? axis : -axis
                triangle(points[0], points[1], points[2], outward: outward)
                triangle(points[0], points[2], points[3], outward: outward)
            }
        }
        try Task.checkCancellation()
        let result = Euclid.Mesh(polygons)
        guard !result.isEmpty, result.isWatertight else { throw MeshBoolean.Failure.invalidResult }
        return result
    }
}
