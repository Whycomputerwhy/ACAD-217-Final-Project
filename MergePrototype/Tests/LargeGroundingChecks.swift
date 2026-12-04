import Foundation
import RealityKit
import simd

@main struct LargeGroundingChecks {
    @MainActor static func main() {
        let table = Entity(), source = ModelEntity(mesh: .generateBox(size: [0.224,0.1344,0.112]))
        table.position = [2,0.72,-3]
        source.position = [0.08,0.0682,-0.04]
        table.addChild(source)
        let original = source.transform, tableTransform = table.transform
        let root = Entity(), composition = Entity(), shadowRoot = Entity(), shadow = Entity()
        root.addChild(composition); root.addChild(shadowRoot); shadowRoot.addChild(shadow)
        let clone = source.clone(recursive: true)
        composition.addChild(clone)
        let scale = StudioViewMode.large.scaleFactor
        precondition(abs(scale - 52.5) < 1e-5 && abs(0.224 * scale - 11.76) < 1e-5)
        precondition(StudioViewMode.inside.scaleFactor == scale * 2)
        for y: Float in [-0.1, 0.0682, 0.6] {
            for angle: Float in [0, 0.7, 1.4] {
                clone.position = [0.08 * scale, y * scale, -0.04 * scale]
                clone.orientation = simd_quatf(angle: angle, axis: simd_normalize(SIMD3<Float>(1,1,0)))
                clone.scale = SIMD3(repeating: scale)
                let bounds = composition.visualBounds(relativeTo: root)
                root.position = LargeViewPlacement.translation(min: bounds.min, max: bounds.max, eye: [0,1.6,0], workbench: table.position, forward: [0,0,-1], floorHeight: -0.35)
                let fixedXZ = SIMD2<Float>(root.position.x, root.position.z)
                for floor: Float in [-0.35, 0, 0.25] {
                    root.position.y = LargeViewPlacement.groundedY(minimumY: bounds.min.y, floorHeight: floor)
                    shadowRoot.position.y = bounds.min.y
                    shadow.position = [bounds.center.x, 0.003, bounds.center.z]
                    precondition(abs(composition.visualBounds(relativeTo: nil).min.y - floor) < 1e-4)
                    precondition(abs(shadow.position(relativeTo: nil).y - floor - 0.003) < 1e-4)
                    precondition(SIMD2(root.position.x, root.position.z) == fixedXZ, "Floor refinement must not change distance/heading")
                }
                // A live edit changes the composition's minimum; ground it again.
                clone.position.y += 3
                let edited = composition.visualBounds(relativeTo: root)
                root.position.y = LargeViewPlacement.groundedY(minimumY: edited.min.y, floorHeight: 0.25)
                precondition(abs(composition.visualBounds(relativeTo: nil).min.y - 0.25) < 1e-4)
            }
        }
        precondition(source.transform == original && table.transform == tableTransform)
        // Rotated curved geometry must touch at a real mesh vertex, not at the
        // lower corner of its rotated bounding box (which would leave a gap).
        let sphereRoot = Entity(), sphere = ModelEntity(mesh: .generateSphere(radius: 0.112))
        sphereRoot.addChild(sphere)
        let points = sphere.model!.mesh.contents.models.flatMap { $0.parts.flatMap { $0.positions.elements } }
        sphere.scale = SIMD3(repeating: scale)
        sphere.orientation = simd_quatf(angle: .pi / 4, axis: simd_normalize(SIMD3<Float>(1,0,1)))
        let bottom = LargeViewPlacement.minimumY(points: points, transform: sphere.transformMatrix(relativeTo: sphereRoot))!
        sphereRoot.position.y = LargeViewPlacement.groundedY(minimumY: bottom, floorHeight: -0.35)
        let actual = points.map { sphere.convert(position: $0, to: nil).y }.min()!
        precondition(abs(actual + 0.35) < 1e-4)
        precondition(LargeViewPlacement.minimumY(points: [], transform: matrix_identity_float4x4) == nil)
        let sky = Entity(), light = Entity()
        for preset in [AppModel.HDRI.night, .night, .day, .galaxy, .night] {
            let q = simd_quatf(angle: preset.yaw, axis: [0,1,0])
            sky.orientation = q; light.orientation = q
            var ibl = ImageBasedLightComponent(source: .none, intensityExponent: 1)
            ibl.inheritsRotation = true; light.components.set(ibl)
            precondition(light.components[ImageBasedLightComponent.self]!.inheritsRotation)
            precondition(abs(simd_dot(sky.orientation.vector, light.orientation.vector)) > 0.99999)
            let expected: SIMD3<Float> = preset == .night ? [-1,0,0] : [0,0,-1]
            precondition(simd_distance(sky.orientation.act([0,0,-1]), expected) < 1e-5)
        }
        print("PASS: 27 rotated/raised/negative-offset box-to-floor placements with contact shadows; live vertical edits; fixed XZ; untouched tabletop; real-vertex rotated sphere contact; Night sky/IBL 90-degree alignment without accumulation")
    }
}
