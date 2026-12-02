import Foundation
import RealityKit
import simd

@main
struct ObjectTransformChecks {
    @MainActor static func main() {
        let workbench = Entity()
        workbench.position = [2, 0.74, -3]
        workbench.orientation = simd_quatf(angle: 0.6, axis: [0,1,0])
        let source = Entity()
        let geometry = ModelEntity(mesh: .generateBox(size: [0.28, 0.12, 0.08]))
        geometry.position.y = 0.025
        source.addChild(geometry)
        workbench.addChild(source)
        var count = 0
        for scale: Float in [0.25, 1, 3] {
            for angle: Float in [0, .pi / 4, .pi / 2] {
                source.position = [0.1, 0.01, -0.1]
                source.scale = SIMD3(repeating: scale)
                source.orientation = simd_quatf(angle: angle, axis: simd_normalize(SIMD3<Float>(1,0,1)))
                let before = source.visualBounds(relativeTo: workbench)
                let offset = before.min.y - source.position.y
                source.position = ObjectSurfaceSnap.position(requested: source.position, current: source.position, minimumY: before.min.y)
                precondition(abs(source.visualBounds(relativeTo: workbench).min.y - 0.001) < 0.00001,
                             "Rotated/scaled visual bottom must meet the grid")
                let near = SIMD3<Float>(0.1, 0.001 - offset + 0.049, -0.1)
                let far = SIMD3<Float>(0.1, 0.001 - offset + 0.051, -0.1)
                let bounds = source.visualBounds(relativeTo: workbench)
                let snapped = ObjectSurfaceSnap.position(requested: near, current: source.position, minimumY: bounds.min.y)
                precondition(abs(snapped.y + offset - 0.001) < 0.00001)
                precondition(ObjectSurfaceSnap.position(requested: far, current: source.position, minimumY: bounds.min.y) == far,
                             "Objects more than 5 cm above the grid must remain free")
                count += 1
            }
        }
        print("PASS: \(count) rotated/scaled RealityKit bounds; table contact; 5 cm release; transformed workbench")
    }
}
