import Euclid
import RealityKit

@MainActor
enum RealityMeshBridge {
    static func snapshot(_ source: Entity, relativeTo space: Entity) throws -> [BooleanPart] {
        var parts: [BooleanPart] = []
        func visit(_ entity: Entity) throws {
            if let component = entity.components[ModelComponent.self] {
                let contents = component.mesh.contents
                let transform = entity.transformMatrix(relativeTo: space)
                for instance in contents.instances {
                    guard let model = contents.models[instance.model] else { throw MeshBoolean.Failure.missingGeometry }
                    for part in model.parts {
                        guard let indices = part.triangleIndices?.elements else { throw MeshBoolean.Failure.missingGeometry }
                        parts.append(BooleanPart(positions: part.positions.elements, indices: indices,
                                                 transform: transform * instance.transform))
                    }
                }
            }
            for child in entity.children { try visit(child) }
        }
        try visit(source)
        guard !parts.isEmpty else { throw MeshBoolean.Failure.missingGeometry }
        return parts
    }

    static func entity(from mesh: Euclid.Mesh) async throws -> ModelEntity {
        let resource = try await MeshResource.generate(triangles: mesh)
        var white = PhysicallyBasedMaterial()
        white.baseColor = .init(tint: .white)
        white.roughness = .init(floatLiteral: 0.7)
        // Render the same zero-thickness boundary from outside and inside.
        white.faceCulling = .none
        let entity = ModelEntity(mesh: resource, materials: [white])
        entity.name = "MergedSurface"
        return entity
    }

    static func interiorEntity(from mesh: Euclid.Mesh) async throws -> ModelEntity {
        let entity = try await entity(from: mesh.inverted())
        var lining = PhysicallyBasedMaterial()
        lining.baseColor = .init(tint: .white)
        lining.roughness = .init(floatLiteral: 0.85)
        lining.faceCulling = .back // Actual inward-facing normals for local interior lights.
        lining.emissiveColor = .init(color: .white)
        lining.emissiveIntensity = 0.08
        entity.model?.materials = [lining]
        entity.name = "InteriorSurface"
        return entity
    }
}
