import RealityKit
import SwiftUI
import UniformTypeIdentifiers

struct ImmersiveView: View {
    @Environment(AppModel.self) private var model
    @Binding var immersionStyle: ImmersionStyle
    @State private var fusion = FusionController()
    @AppStorage(StudioTutorial.completionKey) private var hasSeenQuickTour = false
    @GestureState private var isDragging = false
    @GestureState private var isScaling = false
    @GestureState private var isRotating = false

    var body: some View {
        RealityView { content, attachments in
            fusion.configure(content: content, model: model)
            attachPanels(attachments)
        } update: { _, attachments in
            fusion.consumeCommands(model: model)
            attachPanels(attachments)
        } attachments: {
            Attachment(id: "objectHeader") {
                CatalogPager(model: model)
            }
            ForEach(FusionController.availableAssets, id: \.self) { asset in
                Attachment(id: asset) {
                    CatalogCard(asset: asset).allowsHitTesting(false)
                }
            }
            Attachment(id: "editPalette") { EditPalette(model: model) }
            Attachment(id: "quickTour") {
                if let step = model.tutorial.step {
                    StudioTutorialCard(step: step,
                        back: { model.tutorial.goBack() },
                        next: { model.tutorial.advance() },
                        close: { model.tutorial.dismiss() })
                }
            }
            Attachment(id: "objectDeleteZone") {
                ObjectDeleteTarget(model: model).allowsHitTesting(false)
            }
        }
        .preferredSurroundingsEffect(model.tutorial.isPresented ? .dim(intensity: StudioTutorial.Layout.surroundingsDim) : nil)
        .gesture(
            DragGesture(minimumDistance: 2)
                // The automatic behavior also accepts direct touch-and-drag with
                // an open hand. Require the system's pinch for both input distances.
                .handActivationBehavior(.pinch)
                .targetedToEntity(where: .has(StudioInputTarget.self))
                .updating($isDragging) { _, state, _ in state = true }
                .onChanged { fusion.drag($0) }
                .onEnded { fusion.finishDrag($0) }
        )
        .simultaneousGesture(
            MagnifyGesture()
                .targetedToEntity(where: .has(StudioPlacedObject.self))
                .updating($isScaling) { _, state, _ in state = true }
                .onChanged { fusion.scaleObject($0) }
                .onEnded { fusion.scaleObject($0); fusion.finishScaling() }
        )
        .simultaneousGesture(
            RotateGesture3D()
                .targetedToEntity(where: .has(StudioPlacedObject.self))
                .updating($isRotating) { _, state, _ in state = true }
                .onChanged { fusion.rotateObject($0) }
                .onEnded { fusion.rotateObject($0); fusion.finishRotation() }
        )
        .onChange(of: isScaling) { _, active in
            if !active { fusion.finishScaling() }
        }
        .onChange(of: isRotating) { _, active in
            if !active { fusion.finishRotation() }
        }
        .onChange(of: isDragging) { _, active in
            // GestureState resets for cancellations too; onEnded alone does not.
            if !active { fusion.endDrag() }
        }
        .onChange(of: model.viewMode, initial: true) { _, mode in
            fusion.endInteraction()
            updateImmersionStyle()
            fusion.setViewMode(mode)
        }
        .onChange(of: model.scaledBackground) { _, _ in
            fusion.endInteraction()
            updateImmersionStyle()
        }
        .onAppear {
            if !hasSeenQuickTour, model.tutorial.step == nil { model.tutorial.start() }
        }
        .onChange(of: model.tutorial.step) { previous, current in
            if previous != nil, current == nil { hasSeenQuickTour = true }
        }
        .onDisappear {
            fusion.stop()
            model.isImmersive = false
        }
    }

    private func updateImmersionStyle() {
        // The system updates the camera/viewpoint as the user moves. Keep the
        // composition world-fixed so walking around reveals different sides.
        immersionStyle = model.viewMode == .inside || (model.viewMode == .large && model.scaledBackground.hdri != nil) ? .full : .mixed
    }

    private func attachPanels(_ attachments: RealityViewAttachments) {
        fusion.attachHeader(attachments.entity(for: "objectHeader"))
        fusion.attachEditPalette(attachments.entity(for: "editPalette"))
        fusion.attachDeleteZone(attachments.entity(for: "objectDeleteZone"))
        fusion.attachTutorial(attachments.entity(for: "quickTour"), step: model.tutorial.step)
        for group in ObjectCatalogGroup.allCases {
            for (index, asset) in group.assets.enumerated() {
                fusion.attachCatalogCard(attachments.entity(for: asset), asset: asset, index: index, group: group)
            }
        }
    }
}

/// A spatial attachment above the relevant area, not a separate system window.
private struct StudioTutorialCard: View {
    let step: StudioTutorial.Step
    let back: () -> Void
    let next: () -> Void
    let close: () -> Void

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 5) {
                if step.area == .objects { pointer("arrowtriangle.left.fill") }
                panel
                if step.area == .edit { pointer("arrowtriangle.right.fill") }
            }
            if step.area == .workbench { pointer("arrowtriangle.down.fill") }
        }
    }

    private func pointer(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 18)).foregroundStyle(.white.opacity(0.75))
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Quick tour · \(step.number) of \(StudioTutorial.Step.allCases.count)")
                    .font(.system(size: 13)).foregroundStyle(.secondary)
                Spacer()
                Button(action: close) { Image(systemName: "xmark").frame(width: 30, height: 30) }
                    .buttonStyle(.plain).accessibilityLabel("Close tutorial")
            }
            Label(step.title, systemImage: step.symbol).font(.system(size: 21, weight: .semibold))
            Text(step.message).font(.system(size: 17)).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Back", action: back).disabled(step == .objects)
                Spacer()
                Button("Skip", action: close).buttonStyle(.plain)
                Button(step == .export ? "Done" : "Next", action: next).buttonStyle(.borderedProminent)
            }
            .controlSize(.small)
        }
        .padding(20).frame(width: 340).glassBackgroundEffect()
    }
}

private struct CatalogPager: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                Button { model.catalogGroup = .objects } label: { Image(systemName: "chevron.left").frame(width: 28, height: 28) }
                    .disabled(model.catalogGroup == .objects)
                Text(model.catalogGroup.title).font(.system(size: 14, weight: .semibold)).frame(maxWidth: .infinity)
                Button { model.catalogGroup = .shapes } label: { Image(systemName: "chevron.right").frame(width: 28, height: 28) }
                    .disabled(model.catalogGroup == .shapes)
            }
            .buttonStyle(.plain)
            HStack(spacing: 6) {
                ForEach(ObjectCatalogGroup.allCases) { group in
                    Circle().fill(model.catalogGroup == group ? Color.white : Color.white.opacity(0.25)).frame(width: 5, height: 5)
                }
            }
        }
        .padding(.horizontal, 10).frame(width: 177, height: 54).glassBackgroundEffect()
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 20).handActivationBehavior(.pinch).onEnded { value in
            guard !model.tutorial.isPresented, model.mergeState == .editing else { return }
            model.catalogGroup = model.catalogGroup.swiped(horizontal: value.translation.width, vertical: value.translation.height)
        })
        .disabled(model.tutorial.isPresented || model.mergeState != .editing)
        .allowsHitTesting(!model.tutorial.isPresented && model.mergeState == .editing)
        .opacity(model.mergeState == .editing ? 1 : 0.35)
    }
}

private struct ObjectDeleteTarget: View {
    let model: AppModel

    var body: some View {
        Label("Delete", systemImage: "trash")
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(model.isDeleteTargeted ? Color.red : Color.white)
            .frame(width: 177, height: 54)
            .background(model.isDeleteTargeted ? Color.red.opacity(0.25) : Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
            .glassBackgroundEffect()
            .opacity(model.mergeState == .editing ? 1 : 0.35)
    }
}

private struct CatalogCard: View {
    let asset: String

    var body: some View {
        Model3D(named: asset, bundle: .main) { model in
            model.resizable().aspectRatio(contentMode: .fit)
        } placeholder: {
            Color.clear
        }
        // Keep the preview's original size and enough canvas width to avoid clipping.
        // The separate RealityKit card and its hit area are 25% smaller.
        .frame(width: 92, height: 66)
        .frame(width: 92, height: 72)
        .accessibilityLabel(ObjectCatalogGroup.title(for: asset))
    }
}

private struct EditPalette: View {
    @Bindable var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack {
                Text("Edit").font(.system(size: 19, weight: .semibold)).frame(maxWidth: .infinity)
                HStack {
                    Button { model.tutorial.start() } label: {
                        Image(systemName: "questionmark.circle").font(.system(size: 16)).frame(width: 36, height: 36)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Show quick tour")
                    .disabled(model.isExporting || model.isExportWindowOpen || model.exportURL != nil)
                    Spacer()
                    Button {
                        guard !model.isCreditsWindowOpen else { return }
                        model.isCreditsWindowOpen = true
                        openWindow(id: AppModel.creditsWindowID)
                    } label: {
                        Image(systemName: "info.circle").font(.system(size: 16)).frame(width: 36, height: 36)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Credits")
                    .disabled(model.isCreditsWindowOpen)
                }
            }
            ViewModeSlider(model: model)
            if model.viewMode == .large {
                Menu {
                    Picker("Environment", selection: Binding(
                        get: { model.scaledBackground },
                        set: { if !model.tutorial.isPresented { model.scaledBackground = $0 } }
                    )) {
                        Text(AppModel.HDRI.day.title).tag(AppModel.ScaledBackground.day)
                        Text(AppModel.HDRI.night.title).tag(AppModel.ScaledBackground.night)
                        Text(AppModel.HDRI.galaxy.title).tag(AppModel.ScaledBackground.galaxy)
                    }.pickerStyle(.inline)
                } label: {
                    HStack {
                        Text(model.scaledBackground.title)
                        Spacer()
                        Image(systemName: "chevron.down")
                    }.frame(maxWidth: .infinity)
                }.buttonStyle(.bordered)
            }
            if model.mergeState == .editing {
                Button { model.mergeToken += 1 } label: { Text("Merge").frame(maxWidth: .infinity) }
                    .disabled(model.objectCount < 2 || model.isExporting)
                    .buttonStyle(.borderedProminent)
            } else {
                Button { model.returnToEditToken += 1 } label: {
                    HStack {
                        if model.mergeState == .processing { ProgressView().controlSize(.small) }
                        Text(model.mergeState == .processing ? "Cancel Merge" : "Return to Edit")
                    }.frame(maxWidth: .infinity)
                }.buttonStyle(.borderedProminent)
            }
            HStack {
                Button { model.exportToken += 1 } label: {
                    HStack(spacing: 5) {
                        if model.isExporting { ProgressView().controlSize(.mini) }
                        Text("Export")
                    }
                }
                .disabled(model.objectCount == 0 || model.mergeState == .processing || model.isExporting || model.exportURL != nil)
                Button("Undo") { model.undoToken += 1 }.disabled(model.mergeState != .editing)
                Button("Clear") { model.clearToken += 1 }.disabled(model.mergeState != .editing)
            }.buttonStyle(.bordered)
        }
        .padding(16).frame(width: 290).glassBackgroundEffect()
        .disabled(model.tutorial.isPresented)
        .allowsHitTesting(!model.tutorial.isPresented)
        .onChange(of: model.exportURL, initial: true) { _, _ in presentExportIfReady() }
        .onChange(of: model.tutorial.isPresented) { _, presented in
            if !presented { presentExportIfReady() }
        }
        .alert(model.exportError != nil ? "Unable to Export" : "Unable to Merge", isPresented: Binding(
            get: { !model.tutorial.isPresented && (model.exportError != nil || model.mergeError != nil) },
            set: { if !$0 { model.exportError = nil; model.mergeError = nil } }
        )) {
            Button("OK") { model.exportError = nil; model.mergeError = nil }
        } message: { Text(model.exportError ?? model.mergeError ?? "") }
    }

    private func presentExportIfReady() {
        guard !model.tutorial.isPresented, model.exportURL != nil, !model.isExportWindowOpen else { return }
        model.isExportWindowOpen = true
        openWindow(id: AppModel.exportWindowID)
    }

}

struct CreditsWindow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("Credits").font(.title3.weight(.semibold))
                Spacer()
                Button { dismissWindow(id: AppModel.creditsWindowID) } label: {
                    Image(systemName: "xmark.circle.fill").font(.title3)
                }.buttonStyle(.plain).accessibilityLabel("Close credits")
            }
            HStack { Text("HDRI from"); Link("ambientCG", destination: URL(string: "https://ambientcg.com/")!) }
            HStack { Text("Models from"); Link("Poly Haven", destination: URL(string: "https://polyhaven.com/")!) }
        }
        .padding(24).frame(width: 340).glassBackgroundEffect()
        .disabled(model.tutorial.isPresented)
        .allowsHitTesting(!model.tutorial.isPresented)
        .opacity(model.tutorial.isPresented ? Double(StudioTutorial.Layout.sceneOpacity) : 1)
        .onAppear { model.isCreditsWindowOpen = true }
        .onDisappear { model.isCreditsWindowOpen = false }
    }
}

/// A transient standard window hosts Files presentation, including on visionOS 2.
struct ExportSaveWindow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismissWindow) private var dismissWindow
    @State private var showExporter = false

    var body: some View {
        Color.clear.frame(width: 1, height: 1)
            .task {
                guard model.exportURL != nil else { finish(); return }
                await Task.yield()
                showExporter = true
            }
            .fileExporter(isPresented: $showExporter, document: model.exportURL.map(ModelExportDocument.init), contentType: .zip, defaultFilename: "MergeModels") { result in
                if case let .failure(error) = result { model.exportError = error.localizedDescription }
                finish()
            }
            .onChange(of: showExporter) { _, visible in
                if !visible { finish() }
            }
            .onChange(of: model.exportURL) { _, url in
                if url == nil { showExporter = false; finish() }
            }
            .onDisappear {
                model.isExportWindowOpen = false
                model.exportURL = nil
            }
    }

    private func finish() {
        model.exportURL = nil
        model.isExportWindowOpen = false
        dismissWindow(id: AppModel.exportWindowID)
    }
}

private struct ModelExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.zip] }
    let url: URL
    init(_ url: URL) { self.url = url }
    init(configuration: ReadConfiguration) throws { throw CocoaError(.fileReadUnsupportedScheme) }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        try FileWrapper(url: url, options: .immediate)
    }
}

private struct ViewModeSlider: View {
    @Bindable var model: AppModel
    @State private var sliderPosition = 0.0

    var body: some View {
        VStack(spacing: 4) {
            Slider(value: $sliderPosition, in: 0...2, step: 1) {
                Text("View mode")
            } onEditingChanged: { editing in
                // A locked Inside stop must not leave the thumb showing a mode
                // that the controller did not enter.
                if !editing { sliderPosition = Double(model.viewMode.rawValue) }
            }
            .onChange(of: sliderPosition) { _, value in
                model.selectViewMode(StudioViewMode(rawValue: Int(value.rounded())) ?? .normal)
            }
            .onChange(of: model.viewMode, initial: true) { _, mode in sliderPosition = Double(mode.rawValue) }
            .accessibilityValue(model.viewMode.title)
            .disabled(model.mergeState == .processing)
            HStack {
                ForEach(StudioViewMode.allCases) { mode in
                    Text(mode.title).font(.caption)
                        .foregroundStyle(model.viewMode == mode ? .primary : .secondary)
                        .opacity(mode.isAvailable(hasMergedSurface: model.mergeState == .merged) ? 1 : 0.35)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }
}
