import Euclid
import Foundation
import simd

/// Value-only geometry snapshots; no RealityKit entities cross into the worker task.
struct BooleanPart: Sendable {
    let positions: [SIMD3<Float>]
    let indices: [UInt32]
    let transform: simd_float4x4
}

enum MeshBoolean {
    enum Failure: LocalizedError {
        case missingGeometry, openSurface, invalidResult
        var errorDescription: String? {
            switch self {
            case .missingGeometry: "A model has no readable triangle mesh. Your originals are unchanged."
            case .openSurface: "A model has open or invalid surfaces that could not be repaired. Your originals are unchanged."
            case .invalidResult: "The merge could not produce a closed surface. Your originals are unchanged."
            }
        }
    }

    static func union(_ objects: [[BooleanPart]]) throws -> Euclid.Mesh {
        let inputs = try objects.map { parts -> Euclid.Mesh in
            var polygons: [Polygon] = []
            for part in parts {
                try Task.checkCancellation()
                let positions = part.positions.map { p -> Vector in
                    let v = part.transform * SIMD4<Float>(p, 1)
                    return Vector(Double(v.x), Double(v.y), Double(v.z))
                }
                guard part.indices.count.isMultiple(of: 3),
                      part.indices.allSatisfy({ Int($0) < positions.count }) else {
                    throw Failure.missingGeometry
                }
                for i in stride(from: 0, to: part.indices.count, by: 3) {
                    if let face = Polygon((0..<3).map { positions[Int(part.indices[i + $0])] }) {
                        polygons.append(face)
                    }
                }
            }
            guard !polygons.isEmpty else { throw Failure.missingGeometry }
            return Euclid.Mesh(polygons)
        }
        return try unionMeshes(inputs)
    }

    static func unionMeshes(_ inputs: [Euclid.Mesh]) throws -> Euclid.Mesh {
        let cancelled: @Sendable () -> Bool = { Task.isCancelled }
        var solids: [Euclid.Mesh] = []
        for input in inputs {
            try Task.checkCancellation()
            guard !input.isEmpty else { throw Failure.missingGeometry }
            var repaired = input.withConsistentWinding(isCancelled: cancelled)
            if !repaired.isWatertight { repaired = repaired.makeWatertight(isCancelled: cancelled) }
            repaired = repaired.withConsistentWinding(isCancelled: cancelled)
            try Task.checkCancellation()
            guard repaired.isWatertight else { throw Failure.openSurface }
            // Imported assets may themselves contain overlapping, disconnected solids.
            solids.append(contentsOf: repaired.submeshes)
        }
        guard !solids.isEmpty else { throw Failure.missingGeometry }
        // Scanned triangle soups violate BSP coplanarity assumptions (including
        // fatal assertions in Euclid's Debug builds). Route complex meshes directly
        // to reconstruction; only small convex inputs use the exact path.
        let faceCount = solids.reduce(0) { $0 + $1.polygons.count }
        guard faceCount <= 512, solids.allSatisfy({ mesh in
            let vertices = mesh.polygons.flatMap(\.vertices)
            return mesh.polygons.allSatisfy { face in
                vertices.allSatisfy { face.plane.normal.dot($0.position) - face.plane.w <= 1e-8 }
            }
        }) else {
            return try VolumeUnion.generate(solids)
        }
        // Exact BSP operations can struggle with scanned, self-intersecting geometry.
        // Keep them bounded; volumetric union is the reliable fallback.
        let deadline = ContinuousClock.now.advanced(by: .seconds(3))
        let stopExact: @Sendable () -> Bool = { Task.isCancelled || ContinuousClock.now >= deadline }
        var result = Euclid.Mesh.union(solids, isCancelled: stopExact)
        try Task.checkCancellation()
        if !stopExact(), !result.isWatertight { result = result.makeWatertight(isCancelled: stopExact) }
        if !stopExact() { result = result.withConsistentWinding(isCancelled: stopExact) }
        try Task.checkCancellation()
        if !stopExact(), !result.isEmpty, result.isWatertight {
            // Blend curved faces while keeping right-angle box/cap edges crisp.
            return result.smoothingNormals(forAnglesGreaterThan: .degrees(35))
        }
        return try VolumeUnion.generate(solids)
    }
}
