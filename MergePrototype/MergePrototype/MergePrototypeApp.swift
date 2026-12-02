import SwiftUI

@main
struct MergePrototypeApp: App {
    @State private var model = AppModel()
    @State private var immersionStyle: ImmersionStyle = .mixed

    var body: some Scene {
        WindowGroup(id: "launch") {
            ContentView()
                .environment(model)
        }
        .windowStyle(.plain)
        .defaultSize(width: 1, height: 1)

        availableStudioSpace
    }

    private var availableStudioSpace: some Scene {
        // SceneBuilder supports availability-only optional scenes, not if/else.
        // Its public availability wrapper keeps exactly one space on every OS.
        if #available(visionOS 26.0, *) {
            return SceneBuilder.buildOptional(SceneBuilder.buildLimitedAvailability(
                studioSpace.immersiveEnvironmentBehavior(.coexist)
            ))
        } else {
            return SceneBuilder.buildOptional(SceneBuilder.buildLimitedAvailability(studioSpace))
        }
    }

    private var studioSpace: some Scene {
        ImmersiveSpace(id: AppModel.playSpaceID) {
            ImmersiveView(immersionStyle: $immersionStyle)
                .environment(model)
        }
        .immersionStyle(selection: $immersionStyle, in: .mixed, .full)
    }
}

