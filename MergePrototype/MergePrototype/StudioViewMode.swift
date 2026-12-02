import Foundation

enum StudioViewMode: Int, CaseIterable, Identifiable {
    case normal, large, inside
    var id: Int { rawValue }
    var title: String {
        switch self { case .normal: "Normal"; case .large: "Large"; case .inside: "Inside" }
    }
    var scaleFactor: Float {
        switch self { case .normal: 1; case .large: 12; case .inside: 24 }
    }
    func isAvailable(hasMergedSurface: Bool) -> Bool { self != .inside || hasMergedSurface }
}
