import Euclid
import Foundation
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

    /// Capture immutable mesh positions in the source root's canonical axes once.
    /// Includes imported child/mesh-instance transforms without the movable root.
    static func supportPoints(_ source: Entity) throws -> [SIMD3<Float>] {
        let parts = try snapshot(source, relativeTo: source)
        var points: [SIMD3<Float>] = []
        points.reserveCapacity(parts.reduce(0) { $0 + $1.positions.count })
        for part in parts {
            for position in part.positions {
                let p = part.transform * SIMD4<Float>(position, 1)
                points.append([p.x, p.y, p.z])
            }
        }
        return points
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
        lining.roughness = .init(floatLiteral: StudioVisualSettings.liningRoughness)
        lining.faceCulling = .back // Actual inward-facing normals for local interior lights.
        lining.emissiveColor = .init(color: color(StudioVisualSettings.emissionRGB))
        lining.emissiveIntensity = StudioVisualSettings.emissionIntensity
        entity.model?.materials = [lining]
        entity.components.set(DynamicLightShadowComponent(castsShadow: true))
        entity.name = "InteriorSurface"
        return entity
    }

    private static func color(_ rgb: SIMD3<Float>) -> SpotLightComponent.Color {
        .init(red: CGFloat(rgb.x), green: CGFloat(rgb.y), blue: CGFloat(rgb.z), alpha: 1)
    }

    static func workbenchSurface() -> ModelEntity {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: .white)
        material.roughness = .init(floatLiteral: StudioVisualSettings.surfaceRoughness)
        material.blending = .transparent(opacity: .init(floatLiteral: StudioVisualSettings.surfaceOpacity))
        material.writesDepth = false
        let plane = ModelEntity(mesh: .generatePlane(width: StudioVisualSettings.workbenchWidth,
                                                    depth: StudioVisualSettings.workbenchWidth), materials: [material])
        plane.name = "TranslucentWorkbenchSurface"
        plane.position.y = StudioVisualSettings.surfaceHeight
        plane.components.set(GroundingShadowComponent(castsShadow: false, receivesShadow: false))
        plane.components.set(DynamicLightShadowComponent(castsShadow: false))
        return plane
    }

    static func interiorBackdrop() -> UnlitMaterial {
        var material = UnlitMaterial(color: color(StudioVisualSettings.backdropRGB))
        material.faceCulling = .front
        return material
    }

    /// Entry-heading space, in meters. No tracking, animation or interaction state.
    static func interiorLights(clearance: Float, extent: Float) -> [Entity] {
        let spread = StudioVisualSettings.lightSpread(clearance: clearance)
        let intensity = StudioVisualSettings.lightIntensity(clearance: clearance)
        let radius = StudioVisualSettings.lightReach(extent: extent)
        let key = Entity()
        key.name = "InsideWarmKey"
        key.position = StudioVisualSettings.key.offset * spread
        key.orientation = simd_quatf(from: [0, 0, -1], to: simd_normalize(StudioVisualSettings.keyTarget * clearance - key.position))
        key.components.set(SpotLightComponent(color: color(StudioVisualSettings.key.rgb),
            intensity: intensity * StudioVisualSettings.key.strength,
            innerAngleInDegrees: StudioVisualSettings.keyInnerAngle,
            outerAngleInDegrees: StudioVisualSettings.keyOuterAngle, attenuationRadius: radius))
        if StudioVisualSettings.keyCastsShadows {
            var shadow = SpotLightComponent.Shadow()
            // The wall has no thickness: render both faces into the shadow map.
            shadow.cullModeOverride = .some(.none)
            key.components.set(shadow)
        }
        var lights = [key]
        for (name, spec) in [("InsideWarmFill", StudioVisualSettings.fill), ("InsideAmberRim", StudioVisualSettings.rim)] {
            let light = Entity()
            light.name = name
            light.position = spec.offset * spread
            light.components.set(PointLightComponent(color: color(spec.rgb), intensity: intensity * spec.strength, attenuationRadius: radius))
            lights.append(light)
        }
        return lights
    }

}
