import Foundation
import Observation

@MainActor
@Observable
final class AppModel {
    static let playSpaceID = "FusionStudio"
    static let creditsWindowID = "credits"
    static let exportWindowID = "export-save"

    enum HDRI: String, CaseIterable, Identifiable {
        case day = "Day"
        case night = "Night"
        case galaxy = "Galaxy"
        var id: String { rawValue }
        var yaw: Float { self == .night ? .pi / 2 : 0 }
        var title: String { rawValue + " environment" }
        var resourceName: String {
            switch self {
            case .day: "Day"
            case .night: "Night"
            case .galaxy: "Galaxy"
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
        case day = "Day"
        case night = "Night"
        case galaxy = "Galaxy"

        var id: String { rawValue }
        var title: String { hdri?.title ?? rawValue }
        var hdri: HDRI? {
            switch self {
            case .system: nil
            case .day: .day
            case .night: .night
            case .galaxy: .galaxy
            }
        }
    }

    var phase: Phase = .ready
    var isImmersive = false
    var tutorial = StudioTutorial()
    var resetToken = 0
    var addAppleToken = 0
    var undoToken = 0
    var clearToken = 0
    enum MergeState { case editing, processing, merged }
    var mergeState: MergeState = .editing
    var objectCount = 0
    var isDeleteTargeted = false
    var catalogGroup: ObjectCatalogGroup = .objects
    var exportToken = 0
    var isExporting = false
    var isCreditsWindowOpen = false
    var isExportWindowOpen = false
    var exportURL: URL?
    var exportError: String?
    var mergeToken = 0
    var returnToEditToken = 0
    var mergeError: String?
    var addAssetToken = 0
    var assetToAdd = "apple"
    var viewMode: StudioViewMode = .normal
    var scaledBackground: ScaledBackground = .day
    var inspectionEnabled = false
    var fusionCount = 0

    func selectViewMode(_ mode: StudioViewMode) {
        guard !tutorial.isPresented, mode.isAvailable(hasMergedSurface: mergeState == .merged) else { return }
        viewMode = mode
    }

    func addAsset(_ asset: String) {
        guard !tutorial.isPresented else { return }
        assetToAdd = asset
        addAssetToken += 1
    }


}

