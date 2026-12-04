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
        entity.components.set(DynamicLightShadowComponent(castsShadow: false))
        entity.name = "InteriorSurface"
        return entity
    }

    private static func color(_ rgb: SIMD3<Float>) -> PointLightComponent.Color {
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

    static func applyImageBasedLighting(to entity: Entity, source: Entity?) {
        if entity.components.has(ModelComponent.self), let source {
            entity.components.set(ImageBasedLightReceiverComponent(imageBasedLight: source))
        } else {
            entity.components.remove(ImageBasedLightReceiverComponent.self)
        }
        for child in entity.children { applyImageBasedLighting(to: child, source: source) }
    }

    static func setPresentationOpacity(_ opacity: Float?, on branches: [Entity]) {
        for branch in branches {
            if let opacity { branch.components.set(OpacityComponent(opacity: opacity)) }
            else { branch.components.remove(OpacityComponent.self) }
        }
    }

    /// Explicitly unregister custom lights instead of relying on a disabled parent
    /// to restore the renderer's automatic Normal lighting.
    static func removeInteriorLights(from root: Entity) {
        func strip(_ entity: Entity) {
            entity.components.remove(PointLightComponent.self)
            entity.components.remove(SpotLightComponent.self)
            entity.components.remove(SpotLightComponent.Shadow.self)
            for child in entity.children { strip(child) }
        }
        for light in root.children { strip(light) }
        root.children.removeAll()
    }

    /// Entry-heading space, in meters. No tracking, animation or interaction state.
    static func interiorLights(clearance: Float, extent: Float) -> [Entity] {
        let spread = StudioVisualSettings.lightSpread(clearance: clearance)
        let intensity = StudioVisualSettings.lightIntensity(clearance: clearance)
        let radius = StudioVisualSettings.lightReach(extent: extent)
        var lights: [Entity] = []
        for (name, spec) in [("InsideUplightLeft", StudioVisualSettings.uplightLeft),
                             ("InsideUplightRight", StudioVisualSettings.uplightRight),
                             ("InsideUplightBack", StudioVisualSettings.uplightBack),
                             ("InsideOverheadFill", StudioVisualSettings.overheadFill)] {
            let light = Entity()
            light.name = name
            light.position = spec.offset * spread
            // Omnidirectional sources have no cone boundary or circular projection.
            // Their separated low positions create broad, overlapping upward gradients.
            light.components.set(PointLightComponent(color: color(spec.rgb), intensity: intensity * spec.strength, attenuationRadius: radius))
            lights.append(light)
        }
        return lights
    }

}
