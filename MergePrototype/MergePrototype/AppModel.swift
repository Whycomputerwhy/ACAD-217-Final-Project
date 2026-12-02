import Foundation
import Observation

@MainActor
@Observable
final class AppModel {
    static let playSpaceID = "FusionStudio"

    enum HDRI: String, CaseIterable, Identifiable {
        case morning = "Morning"
        case night = "Night"
        case grass = "Grass"
        var id: String { rawValue }
        var resourceName: String {
            switch self {
            case .morning: "MorningSky"
            case .night: "NightSky"
            case .grass: "NoonGrass"
            }
        }
    }

    enum Phase: String {
        case ready = "Place two forms close together to begin fusing"
        case isolated = "Move a form near another to preview the union"
        case fusing = "Live fusion preview — release to keep the composition"
        case inspecting = "Interior preview — the final shell will have a unified lining"
    }

    enum ScaledBackground: String, CaseIterable, Identifiable {
        case system = "System Environment"
        case morning = "Morning"
        case night = "Night"
        case grass = "Grass"

        var id: String { rawValue }
        var hdri: HDRI? {
            switch self {
            case .system: nil
            case .morning: .morning
            case .night: .night
            case .grass: .grass
            }
        }
    }

    var phase: Phase = .ready
    var isImmersive = false
    var resetToken = 0
    var addAppleToken = 0
    var addElephantToken = 0
    var addCrateToken = 0
    var undoToken = 0
    var clearToken = 0
    var makeWhiteToken = 0
    enum MergeState { case editing, processing, merged }
    var mergeState: MergeState = .editing
    var objectCount = 0
    var isDeleteTargeted = false
    var catalogGroup: ObjectCatalogGroup = .objects
    var mergeToken = 0
    var returnToEditToken = 0
    var mergeError: String?
    var addAssetToken = 0
    var assetToAdd = "apple"
    var viewMode: StudioViewMode = .normal
    var scaledBackground: ScaledBackground = .morning
    var inspectionEnabled = false
    var fusionCount = 0

    func selectViewMode(_ mode: StudioViewMode) {
        guard mode.isAvailable(hasMergedSurface: mergeState == .merged) else { return }
        viewMode = mode
    }

    func addAsset(_ asset: String) {
        assetToAdd = asset
        addAssetToken += 1
    }


}

