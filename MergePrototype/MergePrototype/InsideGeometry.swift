import Euclid
import Foundation
import simd

struct MergedGeometry: Sendable {
    let mesh: Euclid.Mesh
    let interior: InteriorSample
}

struct InteriorSample: Sendable {
    let point: SIMD3<Float>
    let clearance: Float

    func translation(placingAt eye: SIMD3<Float>, scale: Float) -> SIMD3<Float> {
        eye - point * scale
    }
}

/// Finds an interior point with room around it, including concave/disconnected unions.
/// The bounding-box center can lie completely outside the actual mesh.
enum InsideGeometry {
    private struct Triangle {
        let a, b, c: SIMD3<Double>
        let min, max: SIMD3<Double>
    }
    private struct Crossing { let x: Double; let delta: Int }
    private struct Candidate { let point: SIMD3<Double>; let halfSpan: Double }

    static func sample(_ mesh: Euclid.Mesh) throws -> InteriorSample {
        let triangles = mesh.triangulate(isCancelled: { Task.isCancelled }).polygons.map { p in
            let v = p.vertices.map { SIMD3<Double>($0.position.x, $0.position.y, $0.position.z) }
            return Triangle(a: v[0], b: v[1], c: v[2], min: simd_min(v[0], simd_min(v[1], v[2])), max: simd_max(v[0], simd_max(v[1], v[2])))
        }
        let bounds = mesh.bounds
        let lo = SIMD3<Double>(bounds.min.x, bounds.min.y, bounds.min.z)
        let extent = SIMD3<Double>(bounds.size.x, bounds.size.y, bounds.size.z)
        let count = 32
        let dy = extent.y / Double(count), dz = extent.z / Double(count)
        guard !triangles.isEmpty, dy > 0, dz > 0 else { throw MeshBoolean.Failure.invalidResult }
        let yOrigin = lo.y + dy * 0.371, zOrigin = lo.z + dz * 0.619
        var rows = [[Crossing]](repeating: [], count: count * count)
        for (index, t) in triangles.enumerated() {
            if index.isMultiple(of: 1024) { try Task.checkCancellation() }
            let u = t.b - t.a, v = t.c - t.a
            let area = u.y * v.z - u.z * v.y
            if abs(area) < 1e-15 { continue }
            let y0 = max(0, Int(ceil((t.min.y - yOrigin) / dy)))
            let y1 = min(count - 1, Int(floor((t.max.y - yOrigin) / dy)))
            let z0 = max(0, Int(ceil((t.min.z - zOrigin) / dz)))
            let z1 = min(count - 1, Int(floor((t.max.z - zOrigin) / dz)))
            if y0 > y1 || z0 > z1 { continue }
            for z in z0...z1 {
                for y in y0...y1 {
                    let py = yOrigin + Double(y) * dy - t.a.y
                    let pz = zOrigin + Double(z) * dz - t.a.z
                    let s = (py * v.z - pz * v.y) / area
                    let r = (u.y * pz - u.z * py) / area
                    if s >= 0, r >= 0, s + r <= 1 {
                        rows[y + count * z].append(Crossing(x: t.a.x + s * u.x + r * v.x, delta: area < 0 ? 1 : -1))
                    }
                }
            }
        }
        var candidates: [Candidate] = []
        for z in 0..<count {
            for y in 0..<count {
                var winding = 0
                var start = 0.0
                for crossing in rows[y + count * z].sorted(by: { $0.x < $1.x }) {
                    let previous = winding
                    winding += crossing.delta
                    if previous == 0, winding != 0 { start = crossing.x }
                    if previous != 0, winding == 0, crossing.x > start {
                        candidates.append(Candidate(point: [(start + crossing.x) / 2, yOrigin + Double(y) * dy, zOrigin + Double(z) * dz], halfSpan: (crossing.x - start) / 2))
                    }
                }
            }
        }
        // Retain a spatially distributed set so dense meshes have bounded cost.
        var regions: [Int: Candidate] = [:]
        for candidate in candidates {
            let y = min(7, Int((candidate.point.y - lo.y) / extent.y * 8))
            let z = min(7, Int((candidate.point.z - lo.z) / extent.z * 8))
            let key = y + z * 8
            if regions[key].map({ $0.halfSpan >= candidate.halfSpan }) != true { regions[key] = candidate }
        }
        candidates = Array(regions.values)
        // Start with the widest intervals; evaluate exact boundary distances to
        // select a roomy point instead of the middle of a narrow overlapping sheet.
        candidates.sort { $0.halfSpan > $1.halfSpan }
        var best: Candidate?
        var bestDistance = 0.0
        for candidate in candidates {
            try Task.checkCancellation()
            if candidate.halfSpan <= bestDistance { break }
            var distanceSquared = candidate.halfSpan * candidate.halfSpan
            for t in triangles {
                let delta = simd_max(simd_max(t.min - candidate.point, candidate.point - t.max), .zero)
                if simd_length_squared(delta) >= distanceSquared { continue }
                distanceSquared = min(distanceSquared, squaredDistance(candidate.point, t))
                if distanceSquared <= bestDistance * bestDistance { break }
            }
            if distanceSquared > bestDistance * bestDistance {
                bestDistance = sqrt(distanceSquared)
                best = candidate
            }
        }
        guard let best, bestDistance > 1e-8 else { throw MeshBoolean.Failure.invalidResult }
        return InteriorSample(point: SIMD3<Float>(best.point), clearance: Float(bestDistance))
    }

    private static func squaredDistance(_ p: SIMD3<Double>, _ t: Triangle) -> Double {
        let ab = t.b - t.a, ac = t.c - t.a, ap = p - t.a
        let d1 = simd_dot(ab, ap), d2 = simd_dot(ac, ap)
        if d1 <= 0, d2 <= 0 { return simd_length_squared(ap) }
        let bp = p - t.b, d3 = simd_dot(ab, bp), d4 = simd_dot(ac, bp)
        if d3 >= 0, d4 <= d3 { return simd_length_squared(bp) }
        let vc = d1 * d4 - d3 * d2
        if vc <= 0, d1 >= 0, d3 <= 0 {
            return simd_length_squared(p - (t.a + ab * (d1 / (d1 - d3))))
        }
        let cp = p - t.c, d5 = simd_dot(ab, cp), d6 = simd_dot(ac, cp)
        if d6 >= 0, d5 <= d6 { return simd_length_squared(cp) }
        let vb = d5 * d2 - d1 * d6
        if vb <= 0, d2 >= 0, d6 <= 0 {
            return simd_length_squared(p - (t.a + ac * (d2 / (d2 - d6))))
        }
        let va = d3 * d6 - d5 * d4
        if va <= 0, d4 - d3 >= 0, d5 - d6 >= 0 {
            return simd_length_squared(p - (t.b + (t.c - t.b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6)))))
        }
        let denominator = 1 / (va + vb + vc)
        return simd_length_squared(p - (t.a + ab * (vb * denominator) + ac * (vc * denominator)))
    }
}
