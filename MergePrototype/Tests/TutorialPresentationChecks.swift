import Foundation
import simd

@main struct TutorialPresentationChecks {
    @MainActor static func main() {
        let objectCenter = StudioMenuLayout.objectPosition, editCenter = StudioMenuLayout.editPosition
        let objectCard = StudioTutorial.Layout.preferredPosition(area: .objects, objectCenter: objectCenter, editCenter: editCenter)
        let editCard = StudioTutorial.Layout.preferredPosition(area: .edit, objectCenter: objectCenter, editCenter: editCenter)
        precondition(objectCard.x > objectCenter.x, "Step 1 belongs to the right of Objects")
        precondition(abs(editCard.y - editCenter.y) < 0.1, "Steps 3–5 must remain near Edit's height")
        var checks = 0
        for eye: SIMD3<Float> in [[0,1.6,0],[2,1.2,-1],[-1,1.8,2]] {
            for yaw: Float in [-2.1,0,1.3] {
                for pitch: Float in [-0.7,-0.25,0.1] {
                    let rotation = simd_float3x3(simd_quatf(angle: yaw, axis: [0,1,0]) * simd_quatf(angle: pitch, axis: [1,0,0]))
                    let pose = simd_float4x4(columns: (SIMD4(rotation.columns.0,0),SIMD4(rotation.columns.1,0),SIMD4(rotation.columns.2,0),SIMD4(eye,1)))
                    let targets = [objectCard + [0,0.72,-0.9], editCard + [0,0.72,-0.9], SIMD3<Float>(0,0.92,-0.82), [30,40,20], eye + [0,0,1]]
                    for target in targets {
                        let point = StudioTutorial.Layout.visiblePosition(preferred: target, viewer: pose)
                        let p = pose.inverse * SIMD4<Float>(point,1)
                        let depth = -p.z
                        precondition(depth >= 0.65 - 1e-4 && depth <= 1.15 + 1e-4)
                        precondition(abs(p.x) <= depth * tan(StudioTutorial.Layout.horizontalAngle) + 1e-4)
                        precondition(abs(p.y) <= depth * tan(StudioTutorial.Layout.verticalAngle) + 1e-4)
                        precondition(!StudioTutorial.Layout.needsRecovery(position: point, viewer: pose))
                        checks += 1
                    }
                }
            }
        }
        let comfortablyPlaced = SIMD3<Float>(0.1,-0.05,-0.9)
        precondition(simd_distance(StudioTutorial.Layout.visiblePosition(preferred: comfortablyPlaced, viewer: matrix_identity_float4x4), comfortablyPlaced) < 1e-5)
        var turned = matrix_identity_float4x4
        let yaw = simd_float3x3(simd_quatf(angle: .pi / 2, axis: [0,1,0]))
        turned.columns.0 = SIMD4(yaw.columns.0,0); turned.columns.2 = SIMD4(yaw.columns.2,0)
        precondition(StudioTutorial.Layout.needsRecovery(position: comfortablyPlaced, viewer: turned))
        let model = AppModel()
        model.mergeState = .merged
        model.selectViewMode(.inside)
        precondition(model.viewMode == .inside)
        model.tutorial.start()
        let token = model.addAssetToken, asset = model.assetToAdd
        model.selectViewMode(.large); model.addAsset("chair")
        precondition(model.viewMode == .inside && model.addAssetToken == token && model.assetToAdd == asset)
        model.tutorial.advance(); model.tutorial.goBack()
        precondition(model.tutorial.step == .objects && model.tutorial.isPresented)
        model.tutorial.dismiss()
        model.selectViewMode(.large); model.addAsset("chair")
        precondition(model.viewMode == .large && model.addAssetToken == token + 1 && model.assetToAdd == "chair")
        precondition(AppModel.HDRI.allCases.map(\.title) == ["Day environment","Night environment","Galaxy environment"])
        precondition(AppModel.HDRI.allCases.map(\.resourceName) == ["Day","Night","Galaxy"])
        precondition(AppModel.ScaledBackground.night.title == "Night environment")
        print("PASS: \(checks) translated/rotated view-cone placements; low/menu-adjacent anchors; stable readable position; turn-away recovery; modal view/add lock and restoration; environment titles preserve asset IDs")
    }
}
