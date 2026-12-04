import Foundation
import simd

@main
struct InteractionSessionChecks {
    static func main() {
        var state = InteractionSession()
        var starts = 0
        for index in 0..<10_000 {
            if state.update(target: "Catalog-apple", position: [Float(index), 1, 2]) { starts += 1 }
        }
        precondition(starts == 1, "Repeated updates must never create additional models")
        let original = state.active!.id
        precondition(state.active!.latest.x == 9_999)
        precondition(!state.update(target: "Catalog-chair", position: [100, 200, 300]))
        precondition(state.active!.target == "Catalog-apple", "Gaze changes must not steal a drag")
        precondition(state.active!.latest.x == 9_999)
        precondition(state.accepts(original), "Loading during the same drag is valid")
        state.end()
        precondition(!state.accepts(original), "Late USDZ loads after release must not spawn")
        precondition(state.end() == nil, "Repeated end/cancel cleanup must be harmless")
        precondition(state.update(target: "Source-A", position: [3, 4, 5]))
        precondition(state.active!.id != original, "The next pinch must have a new identity")
        precondition(!state.accepts(original), "Old load completion must not affect a new pinch")
        let initialObject: SIMD3<Float> = [0.1, 0.2, 0.3]
        let first = state.active!
        precondition(initialObject + (first.latest - first.start) == initialObject, "Pickup preserves the grab offset")
        _ = state.update(target: "Source-A", position: [3.25, 4.5, 5.75])
        let moved = state.active!
        let position = initialObject + (moved.latest - moved.start)
        precondition(abs(position.x - 0.35) < 0.00001 && abs(position.y - 0.7) < 0.00001)
        state.rebase()
        precondition(state.active!.id == moved.id, "Rebasing must preserve gesture ownership")
        precondition(state.active!.start == moved.latest)
        _ = state.update(target: "Source-A", position: moved.latest + [0.1, 0, 0])
        precondition(abs((state.active!.latest - state.active!.start).x - 0.1) < 0.00001)
        state.end()
        var transform = ObjectTransformSession()
        var scale = SIMD3<Float>(repeating: 1)
        for _ in 0..<1_000 {
            scale = transform.scale(target: "A", current: scale, magnification: 1.5)!
        }
        precondition(scale == SIMD3<Float>(repeating: 1.5), "Cumulative values must not compound")
        precondition(transform.scale(target: "B", current: scale, magnification: 2) == nil)
        let originalRotation = simd_quatf(angle: 0.4, axis: [1,0,0])
        let delta = simd_quatf(angle: 0.7, axis: [0,1,0])
        var orientation = originalRotation
        for _ in 0..<1_000 {
            orientation = transform.rotate(target: "A", current: orientation, delta: delta)!
        }
        precondition(abs(simd_dot(orientation.vector, (delta * originalRotation).normalized.vector)) > 0.99999)
        transform.endScaling()
        precondition(transform.target == "A", "Ending scaling must not cancel an active rotation")
        precondition(transform.rotate(target: "B", current: originalRotation, delta: delta) == nil)
        transform.endRotation()
        precondition(!transform.isActive)
        precondition(transform.scale(target: "B", current: scale, magnification: 10) == SIMD3<Float>(repeating: 3))
        transform.end()
        precondition(transform.scale(target: "C", current: scale, magnification: 0.001) == SIMD3<Float>(repeating: 0.25))
        transform.end()
        precondition(transform.scale(target: "C", current: scale, magnification: .nan) == nil)
        precondition(transform.scale(target: "C", current: scale, magnification: 0) == nil)
        precondition(!transform.isActive, "Invalid events must not acquire a lock")
        transform.endRotation(); transform.endScaling(); transform.end()
        precondition(!transform.isActive, "Repeated release/cancellation must be harmless")
        let floating: SIMD3<Float> = [0.2, 0.5, 0.1]
        precondition(ObjectSurfaceSnap.position(requested: floating, current: floating, minimumY: 0.1) == floating)
        print("PASS: scale/rotation baselines; simultaneous ownership; scale limits; rebase; cancellation")
        let trash = ObjectDeleteZone(catalogRows: ObjectCatalogGroup.catalogRows)
        precondition(trash.contains(trash.center), "The Delete center must accept a drop")
        let rotation = StudioMenuLayout.objectOrientation
        precondition(trash.contains(trash.center + rotation.act([0.06, 0.02, 0.09])), "Tilted Delete accepts local hits")
        precondition(!trash.contains(trash.center + rotation.act([0.07, 0, 0])), "Tilted Delete rejects outside its width")
        let upExtent = abs(rotation.act([1,0,0]).y)*trash.halfExtents.x + abs(rotation.act([0,1,0]).y)*trash.halfExtents.y + abs(rotation.act([0,0,1]).y)*trash.halfExtents.z
        precondition(trash.center.y - upExtent > 0, "The rotated target stays above the real desk")
        precondition(rotation.act([0,0,1]).x > 0 && StudioMenuLayout.editOrientation.act([0,0,1]).x < 0, "Menus face inward")
        let lastRowY = trash.catalogTopY - Float(ObjectCatalogGroup.catalogRows - 1) * ObjectDeleteZone.rowSpacing
        precondition(!trash.contains([-0.39, lastRowY, 0.06]), "The last catalog row must not overlap Delete")
        precondition(trash.center.y - trash.halfExtents.y > 0, "Delete must remain above the real desk")
        precondition(!trash.contains([0, 0.14, 0]), "Normal tabletop drags must not target Delete")
        precondition(!trash.contains(trash.center + [0.10, 0, 0]))
        precondition(!trash.contains(trash.center + [0, 0.05, 0]))
        precondition(!trash.contains(trash.center + [0, 0, 0.12]))
        precondition(ObjectDeleteZone(catalogRows: 6).catalogTopY > trash.catalogTopY, "New catalog rows must leave room for Delete")
        _ = state.update(target: "Source-delete", position: trash.center)
        let captured = state.active!.id
        precondition(!state.update(target: "Delete", position: trash.center), "Drop indicators cannot steal the drag")
        precondition(state.active!.id == captured)
        state.end()
        precondition(!state.accepts(captured), "Cancelled/released drops cannot act on a later gesture")
        precondition(ObjectCatalogGroup.objects.swiped(horizontal: -80, vertical: 8) == .shapes)
        precondition(ObjectCatalogGroup.shapes.swiped(horizontal: 80, vertical: -8) == .objects)
        precondition(ObjectCatalogGroup.objects.swiped(horizontal: -20, vertical: 0) == .objects)
        precondition(ObjectCatalogGroup.objects.swiped(horizontal: -40, vertical: 80) == .objects)
        precondition(Set(ObjectCatalogGroup.allAssets).count == ObjectCatalogGroup.allAssets.count)
        precondition(ObjectCatalogGroup.shapes.assets.contains("shape_cuboid"))
        precondition(ObjectCatalogGroup.catalogRows == 4)
        precondition(ObjectCatalogGroup.allCases.allSatisfy { $0.assets.count == 8 })
        precondition(Set(ObjectCatalogGroup.allAssets).isDisjoint(with: ["crate", "elephant", "shape_pyramid", "shape_tetrahedron"]))
        print("PASS: 10,000 updates / one spawn; target ownership; release; cancellation; late-load rejection; pickup offset")
        print("PASS: Delete bounds; no catalog/tabletop overlap; captured source ownership; catalog-row placement")
    }
}
