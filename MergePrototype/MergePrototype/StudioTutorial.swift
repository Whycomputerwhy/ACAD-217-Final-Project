import Foundation
import simd

/// An explanatory tour: progression never depends on manipulating the scene.
struct StudioTutorial {
    static let completionKey = "studio.quickTour.completed.v1"

    enum Area { case objects, workbench, edit }

    enum Layout {
        static let sceneOpacity: Float = 0.32
        static let surroundingsDim = 0.62
        static let objectOffset = SIMD3<Float>(0.23, 0.04, 0.07)
        static let workbenchPosition = SIMD3<Float>(0, 0.20, 0.08)
        static let editOffset = SIMD3<Float>(-0.18, 0.035, 0.12)
        static let minimumDepth: Float = 0.65
        static let maximumDepth: Float = 1.15
        static let horizontalAngle: Float = 25 * .pi / 180
        static let verticalAngle: Float = 16 * .pi / 180
        static let recoveryHorizontalAngle: Float = 40 * .pi / 180
        static let recoveryVerticalAngle: Float = 32 * .pi / 180
        static let recoveryMinimumDepth: Float = 0.45
        static let recoveryMaximumDepth: Float = 1.55

        static func preferredPosition(area: Area, objectCenter: SIMD3<Float>, editCenter: SIMD3<Float>) -> SIMD3<Float> {
            switch area {
            case .objects: objectCenter + objectOffset
            case .workbench: workbenchPosition
            case .edit: editCenter + editOffset
            }
        }

        /// Preserve the menu-adjacent preference when visible. Otherwise project it
        /// into a comfortable reading cone in the current tracked view frame.
        static func visiblePosition(preferred: SIMD3<Float>, viewer: simd_float4x4) -> SIMD3<Float> {
            let local = viewer.inverse * SIMD4<Float>(preferred, 1)
            let depth = min(maximumDepth, max(minimumDepth, -local.z))
            let ratio: Float = local.z < -0.05 ? depth / -local.z : 0
            let x = min(depth * tan(horizontalAngle), max(-depth * tan(horizontalAngle), local.x * ratio))
            let y = min(depth * tan(verticalAngle), max(-depth * tan(verticalAngle), local.y * ratio))
            let world = viewer * SIMD4<Float>(x, y, -depth, 1)
            return [world.x, world.y, world.z]
        }

        /// Wide hysteresis: the card stays still while reading/pressing buttons,
        /// and is recovered only after a substantial turn or walk away.
        static func needsRecovery(position: SIMD3<Float>, viewer: simd_float4x4) -> Bool {
            let p = viewer.inverse * SIMD4<Float>(position, 1)
            let depth = -p.z
            return depth < recoveryMinimumDepth || depth > recoveryMaximumDepth
                || abs(p.x) > depth * tan(recoveryHorizontalAngle)
                || abs(p.y) > depth * tan(recoveryVerticalAngle)
        }
    }
    enum Step: Int, CaseIterable, Identifiable {
        case objects, workbench, merge, views, export
        var id: Int { rawValue }
        var number: Int { rawValue + 1 }
        var area: Area {
            switch self { case .objects: .objects; case .workbench: .workbench; default: .edit }
        }
        var title: String {
            switch self {
            case .objects: "Choose a model"
            case .workbench: "Build on the grid"
            case .merge: "Merge your composition"
            case .views: "Large & Inside"
            case .export: "Export both versions"
            }
        }
        var symbol: String {
            switch self {
            case .objects: "square.grid.2x2"
            case .workbench: "hand.pinch"
            case .merge: "square.on.square"
            case .views: "view.3d"
            case .export: "square.and.arrow.up"
            }
        }
        var message: String {
            switch self {
            case .objects:
                "Pinch and drag a model out of this menu. Swipe the heading or use the arrows to explore Basic shapes."
            case .workbench:
                "Arrange models on the grid. Pinch to move, use two hands to rotate or resize, and drag a model to Delete to remove it."
            case .merge:
                "Overlap at least two models, then choose Merge to create one white form. Return to Edit restores the separate models."
            case .views:
                "Use the slider to see your composition at full scale in Large. Once you have merged, Inside lets you explore the interior."
            case .export:
                "Export saves a ZIP containing both the separate models and the merged white mesh. You can export before or after Merge."
            }
        }
    }

    private(set) var step: Step?
    var isPresented: Bool { step != nil }
    mutating func start() { step = .objects }
    mutating func advance() {
        guard let step else { return }
        self.step = Step(rawValue: step.rawValue + 1)
    }
    mutating func goBack() {
        guard let step, step != .objects else { return }
        self.step = Step(rawValue: step.rawValue - 1)
    }
    mutating func dismiss() { step = nil }
}
