import Euclid
import Foundation
import RealityKit
import simd

struct StudioSourceAsset: Component { let asset: String }

/// A frozen tabletop export. No menus, environment, or room placement are included.
enum StudioExport {
    struct Source: Sendable {
        let asset: String
        let url: URL
        let transform: simd_float4x4
    }
    struct MeshPart: Sendable {
        let positions: [SIMD3<Float>]
        let normals: [SIMD3<Float>]?
        let indices: [UInt32]
        let transform: simd_float4x4
    }
    enum Failure: LocalizedError {
        case invalidSource, tooLarge, invalidMesh
        var errorDescription: String? {
            switch self {
            case .invalidSource: "An original model could not be included in the export."
            case .tooLarge: "The export is too large for this file format."
            case .invalidMesh: "The model could not be written as a valid mesh."
            }
        }
    }

    @MainActor static func captureSources(_ sources: [Entity], relativeTo space: Entity, resources: URL? = nil) throws -> [Source] {
        try sources.map { source in
            guard let asset = source.components[StudioSourceAsset.self]?.asset,
                  ObjectCatalogGroup.allAssets.contains(asset),
                  let normalizer = source.children.first,
                  let geometry = normalizer.children.first,
                  let url = resources?.appendingPathComponent(asset + ".usdz") ?? Bundle.main.url(forResource: asset, withExtension: "usdz") else {
                throw Failure.invalidSource
            }
            // RealityKit's synthetic import root carries USD up-axis/unit conversion.
            // The referenced USDZ already includes the authored hierarchy beneath it.
            let transform = source.transformMatrix(relativeTo: space) * normalizer.transform.matrix * geometry.transform.matrix
            return Source(asset: asset, url: url, transform: transform)
        }
    }

    @MainActor static func captureMerged(_ root: Entity, relativeTo space: Entity) throws -> [MeshPart] {
        var result: [MeshPart] = []
        func visit(_ entity: Entity) throws {
            if let model = entity.components[ModelComponent.self] {
                let contents = model.mesh.contents
                for instance in contents.instances {
                    guard let mesh = contents.models[instance.model] else { throw Failure.invalidMesh }
                    for part in mesh.parts {
                        guard let indices = part.triangleIndices?.elements else { throw Failure.invalidMesh }
                        result.append(MeshPart(positions: part.positions.elements, normals: part.normals?.elements,
                                               indices: indices, transform: entity.transformMatrix(relativeTo: space) * instance.transform))
                    }
                }
            }
            for child in entity.children { try visit(child) }
        }
        try visit(root)
        guard !result.isEmpty else { throw Failure.invalidMesh }
        return result
    }

    static func write(sources: [Source], originals: [[BooleanPart]], merged: [MeshPart]?, to directory: URL) throws -> URL {
        guard !sources.isEmpty else { throw Failure.invalidSource }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        do {
            try Task.checkCancellation()
            let mesh = try merged.map(meshFromSnapshot) ?? MeshBoolean.union(originals)
            let unmerged = try unmergedArchive(sources)
            let mergedArchive = try StoredArchive.encode([.init(name: "Merged.usda", data: mergedUSD(mesh))])
            let archive = try StoredArchive.encode([
                .init(name: "Unmerged.usdz", data: unmerged), .init(name: "Merged.usdz", data: mergedArchive)
            ])
            try Task.checkCancellation()
            let url = directory.appendingPathComponent("MergeModels.zip")
            try archive.write(to: url, options: .atomic)
            try Task.checkCancellation()
            return url
        } catch {
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
    }

    static func unmergedArchive(_ sources: [Source]) throws -> Data {
        var usd = header(root: "Composition") + "def Xform \"Composition\" {\n"
        for (index, source) in sources.enumerated() {
            try Task.checkCancellation()
            let m = source.transform
            let matrix = [m.columns.0, m.columns.1, m.columns.2, m.columns.3].map {
                "(\($0.x),\($0.y),\($0.z),\($0.w))"
            }.joined(separator: ",")
            usd += "def Xform \"Object_\(index + 1)_\(source.asset)\" (prepend references = @Assets/\(source.asset).usdz@) {\n"
            usd += "matrix4d xformOp:transform = (\(matrix))\nuniform token[] xformOpOrder = [\"xformOp:transform\"]\n}\n"
        }
        usd += "}\n"
        var entries = [StoredArchive.Entry(name: "Composition.usda", data: Data(usd.utf8))]
        var added = Set<String>()
        for source in sources where added.insert(source.asset).inserted {
            try Task.checkCancellation()
            entries.append(.init(name: "Assets/\(source.asset).usdz", data: try Data(contentsOf: source.url, options: .mappedIfSafe)))
        }
        return try StoredArchive.encode(entries)
    }

    static func meshFromSnapshot(_ parts: [MeshPart]) throws -> Euclid.Mesh {
        var polygons: [Polygon] = []
        for part in parts {
            try Task.checkCancellation()
            guard part.indices.count.isMultiple(of: 3), part.indices.allSatisfy({ Int($0) < part.positions.count }) else { throw Failure.invalidMesh }
            let m = part.transform
            let linear = simd_float3x3(SIMD3(m.columns.0.x,m.columns.0.y,m.columns.0.z), SIMD3(m.columns.1.x,m.columns.1.y,m.columns.1.z), SIMD3(m.columns.2.x,m.columns.2.y,m.columns.2.z))
            let normalMatrix = simd_transpose(simd_inverse(linear))
            let positions = part.positions.map { p -> Vector in
                let q = m * SIMD4<Float>(p, 1)
                return Vector(Double(q.x),Double(q.y),Double(q.z))
            }
            let normals = part.normals?.map { n -> Vector in
                let q = simd_normalize(normalMatrix * n)
                return Vector(Double(q.x),Double(q.y),Double(q.z))
            }
            for i in stride(from: 0, to: part.indices.count, by: 3) {
                if i.isMultiple(of: 3072) { try Task.checkCancellation() }
                let ids = (0..<3).map { Int(part.indices[i + $0]) }
                let polygon: Polygon?
                if let normals, normals.count == positions.count {
                    polygon = Polygon(ids.map { Vertex(positions[$0], normal: normals[$0]) })
                } else { polygon = Polygon(ids.map { positions[$0] }) }
                guard let polygon else { throw Failure.invalidMesh }
                polygons.append(polygon)
            }
        }
        guard !polygons.isEmpty else { throw Failure.invalidMesh }
        return Euclid.Mesh(polygons)
    }

    private static func header(root: String) -> String {
        "#usda 1.0\n(defaultPrim = \"\(root)\"\nmetersPerUnit = 1\nupAxis = \"Y\")\n"
    }

    private static func mergedUSD(_ mesh: Euclid.Mesh) throws -> Data {
        var vertices: [Vertex] = [], ids: [Vertex: Int] = [:], indices: [Int] = []
        for (i, face) in mesh.triangulate(isCancelled: { Task.isCancelled }).polygons.enumerated() {
            if i.isMultiple(of: 1024) { try Task.checkCancellation() }
            for vertex in face.vertices {
                if let id = ids[vertex] { indices.append(id) }
                else { let id = vertices.count; ids[vertex] = id; vertices.append(vertex); indices.append(id) }
            }
        }
        guard !indices.isEmpty else { throw Failure.invalidMesh }
        ids.removeAll()
        var text = header(root: "Composition") + """
        def Xform "Composition" {
        def Scope "Looks" {
        def Material "White" {
        token outputs:surface.connect = </Composition/Looks/White/Surface.outputs:surface>
        def Shader "Surface" {
        uniform token info:id = "UsdPreviewSurface"
        color3f inputs:diffuseColor = (1,1,1)
        float inputs:roughness = 0.7
        float inputs:metallic = 0
        token outputs:surface
        }
        }
        }
        def Mesh "Merged" (prepend apiSchemas = ["MaterialBindingAPI"]) {
        uniform token subdivisionScheme = "none"
        uniform bool doubleSided = 1
        rel material:binding = </Composition/Looks/White>
        point3f[] points = [
        """
        for (i, vertex) in vertices.enumerated() {
            if i.isMultiple(of: 1024) { try Task.checkCancellation() }
            let p = vertex.position
            text += "\(i == 0 ? "" : ",")(\(Float(p.x)),\(Float(p.y)),\(Float(p.z)))"
        }
        text += "]\nnormal3f[] normals = ["
        for (i, vertex) in vertices.enumerated() {
            if i.isMultiple(of: 1024) { try Task.checkCancellation() }
            let n = vertex.normal
            text += "\(i == 0 ? "" : ",")(\(Float(n.x)),\(Float(n.y)),\(Float(n.z)))"
        }
        text += "] (interpolation = \"vertex\")\nint[] faceVertexCounts = ["
        for i in 0..<(indices.count / 3) { text += i == 0 ? "3" : ",3" }
        text += "]\nint[] faceVertexIndices = ["
        for (i, id) in indices.enumerated() {
            if i.isMultiple(of: 4096) { try Task.checkCancellation() }
            text += "\(i == 0 ? "" : ",")\(id)"
        }
        text += "]\n}\n}\n"
        return Data(text.utf8)
    }
}

/// Stored ZIP records with USDZ's 64-byte payload alignment. No external tools run in-app.
enum StoredArchive {
    struct Entry { let name: String; let data: Data }
    private static let crcTable: [UInt32] = (0..<256).map { value in
        var crc = UInt32(value)
        for _ in 0..<8 { crc = crc & 1 == 0 ? crc >> 1 : (crc >> 1) ^ 0xedb88320 }
        return crc
    }
    private static func crc32(_ data: Data) throws -> UInt32 {
        var crc = UInt32.max
        for (i, byte) in data.enumerated() {
            if i.isMultiple(of: 1_048_576) { try Task.checkCancellation() }
            crc = crcTable[Int((crc ^ UInt32(byte)) & 255)] ^ (crc >> 8)
        }
        return crc ^ UInt32.max
    }
    static func encode(_ entries: [Entry]) throws -> Data {
        guard entries.count < Int(UInt16.max) else { throw StudioExport.Failure.tooLarge }
        var data = Data(), central = Data()
        for entry in entries {
            try Task.checkCancellation()
            let name = Data(entry.name.utf8)
            guard name.count < Int(UInt16.max), entry.data.count < Int(UInt32.max), data.count < Int(UInt32.max) else { throw StudioExport.Failure.tooLarge }
            let offset = UInt32(data.count), size = UInt32(entry.data.count), crc = try crc32(entry.data)
            var padding = (64 - (data.count + 30 + name.count) % 64) % 64
            if padding > 0 && padding < 4 { padding += 64 }
            var extra = Data()
            if padding > 0 { extra.le(UInt16(0x1986)); extra.le(UInt16(padding - 4)); extra.append(Data(count: padding - 4)) }
            data.le(UInt32(0x04034b50)); data.le(UInt16(20)); data.le(UInt16(0x800)); data.le(UInt16(0))
            data.le(UInt16(0)); data.le(UInt16(33)); data.le(crc); data.le(size); data.le(size)
            data.le(UInt16(name.count)); data.le(UInt16(extra.count)); data.append(name); data.append(extra); data.append(entry.data)
            central.le(UInt32(0x02014b50)); central.le(UInt16(20)); central.le(UInt16(20)); central.le(UInt16(0x800)); central.le(UInt16(0))
            central.le(UInt16(0)); central.le(UInt16(33)); central.le(crc); central.le(size); central.le(size)
            central.le(UInt16(name.count)); central.le(UInt16(0)); central.le(UInt16(0)); central.le(UInt16(0)); central.le(UInt16(0))
            central.le(UInt32(0)); central.le(offset); central.append(name)
        }
        guard data.count + central.count + 22 < Int(UInt32.max) else { throw StudioExport.Failure.tooLarge }
        let start = UInt32(data.count)
        data.append(central); data.le(UInt32(0x06054b50)); data.le(UInt16(0)); data.le(UInt16(0))
        data.le(UInt16(entries.count)); data.le(UInt16(entries.count)); data.le(UInt32(central.count)); data.le(start); data.le(UInt16(0))
        return data
    }
}
private extension Data {
    mutating func le<T: FixedWidthInteger>(_ value: T) {
        var value = value.littleEndian
        Swift.withUnsafeBytes(of: &value) { append(contentsOf: $0) }
    }
}
