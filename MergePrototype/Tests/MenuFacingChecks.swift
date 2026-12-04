import Foundation
import RealityKit
import simd

@main struct MenuFacingChecks {
    @MainActor static func main() {
        let bench = Entity(), palette = Entity(), objects = Entity(), edit = Entity(), source = Entity()
        bench.position = [1.2, 0.72, -1.8]
        bench.orientation = simd_quatf(angle: 0.8, axis: [0, 1, 0])
        bench.addChild(palette); bench.addChild(source)
        palette.addChild(objects); palette.addChild(edit)
        objects.position = StudioMenuLayout.objectPosition
        objects.orientation = StudioMenuLayout.objectOrientation
        edit.position = StudioMenuLayout.editPosition
        edit.orientation = StudioMenuLayout.editOrientation
        source.position = [0.1, 0.15, -0.05]
        let tableTransform = bench.transform, sourceTransform = source.transform
        let objectPosition = objects.position(relativeTo: nil), editPosition = edit.position(relativeTo: nil)
        let drop = ObjectDeleteZone(catalogRows: ObjectCatalogGroup.catalogRows)
        let delete = Entity(); delete.position = StudioMenuLayout.objectContentOffset; objects.addChild(delete)
        let header = Entity()
        header.position = SIMD3<Float>(0, drop.catalogTopY - drop.center.y + StudioMenuLayout.headerGap, 0) + StudioMenuLayout.objectContentOffset
        objects.addChild(header)
        let oldDelete = StudioMenuLayout.objectPivot
        let oldHeader = oldDelete + StudioMenuLayout.objectOrientation.act([0, drop.catalogTopY - drop.center.y + StudioMenuLayout.headerGap, 0])
        precondition(simd_distance(delete.position(relativeTo: bench), oldDelete) < 1e-6)
        precondition(simd_distance(header.position(relativeTo: bench), oldHeader) < 1e-6, "Center pivot conversion must preserve old content positions")
        let catalog = Entity(); catalog.position = [0.03, 0.04, 0]; objects.addChild(catalog)
        let cardOffset = catalog.position
        let viewers: [SIMD3<Float>] = [[0,1.6,0], [-2,1.6,0], [2,1.6,-2], [0,1.6,-3], [0,-0.3,0], objects.position + [0,1,0], objects.position - [0,1,0]]
        for eye in viewers {
            // The controller converts the tracked world eye into these parent axes.
            let worldEye = palette.convert(position: eye, to: nil)
            let localEye = palette.convert(position: worldEye, from: nil)
            for menu in [objects, edit] {
                menu.orientation = StudioMenuLayout.facing(position: menu.position, viewer: localEye, fallback: menu.orientation)
                let front = menu.orientation.act([0,0,1])
                precondition(simd_dot(front, simd_normalize(localEye - menu.position)) > 0.99999)
                precondition(menu.orientation.act([0,1,0]).y >= -1e-5, "Text must stay upright")
            }
            let center = delete.position(relativeTo: bench)
            let rotation = objects.orientation(relativeTo: bench)
            let hit = delete.convert(position: [0.06,0.02,0.09], to: bench)
            let miss = delete.convert(position: [0.075,0,0], to: bench)
            precondition(drop.contains(hit, center: center, orientation: rotation))
            precondition(!drop.contains(miss, center: center, orientation: rotation))
            precondition(catalog.position == cardOffset, "Cards and colliders stay in one rotating group")
            precondition(simd_distance(objects.position(relativeTo: nil), objectPosition) < 1e-6)
            precondition(simd_distance(edit.position(relativeTo: nil), editPosition) < 1e-6)
            precondition(bench.transform == tableTransform && source.transform == sourceTransform)
        }
        let fallback = objects.orientation
        for invalid: SIMD3<Float> in [objects.position, [.nan,0,0], [.infinity,0,0]] {
            let rotation = StudioMenuLayout.facing(position: objects.position, viewer: invalid, fallback: fallback)
            precondition(rotation == fallback, "Missing/invalid pose must retain a valid orientation")
        }
        print("PASS: fixed menu centers; front-facing/upright from seven viewpoints including vertical poles; transformed workbench; live Delete bounds; untouched sources; invalid-pose fallback")
    }
}
