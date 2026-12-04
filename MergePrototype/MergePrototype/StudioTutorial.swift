/// An explanatory tour: progression never depends on manipulating the scene.
struct StudioTutorial {
    static let completionKey = "studio.quickTour.completed.v1"

    enum Area { case objects, workbench, edit }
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
