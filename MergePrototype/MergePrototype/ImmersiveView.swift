import RealityKit
import SwiftUI

struct ImmersiveView: View {
    @Environment(AppModel.self) private var model
    @Binding var immersionStyle: ImmersionStyle
    @State private var fusion = FusionController()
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
            Attachment(id: "objectDeleteZone") {
                ObjectDeleteTarget(model: model).allowsHitTesting(false)
            }
        }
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
        for group in ObjectCatalogGroup.allCases {
            for (index, asset) in group.assets.enumerated() {
                fusion.attachCatalogCard(attachments.entity(for: asset), asset: asset, index: index, group: group)
            }
        }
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
                Text("Swipe to switch").font(.system(size: 10)).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10).frame(width: 177, height: 54).glassBackgroundEffect()
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 20).handActivationBehavior(.pinch).onEnded { value in
            guard model.mergeState == .editing else { return }
            model.catalogGroup = model.catalogGroup.swiped(horizontal: value.translation.width, vertical: value.translation.height)
        })
        .disabled(model.mergeState != .editing)
        .allowsHitTesting(model.mergeState == .editing)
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
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(model.isDeleteTargeted ? Color.red : Color.white.opacity(0.35), lineWidth: model.isDeleteTargeted ? 3 : 1)
            }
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

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("EDIT").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            ViewModeSlider(model: model)
            Picker("Background", selection: $model.scaledBackground) {
                if #available(visionOS 26.0, *) {
                    Text("System Environment").tag(AppModel.ScaledBackground.system)
                }
                Text("Morning HDRI").tag(AppModel.ScaledBackground.morning)
                Text("Night HDRI").tag(AppModel.ScaledBackground.night)
                Text("Grass HDRI").tag(AppModel.ScaledBackground.grass)
            }
            .pickerStyle(.menu).disabled(model.viewMode == .inside)
            if model.mergeState == .editing {
                Button("Merge") { model.mergeToken += 1 }
                    .disabled(model.objectCount < 2)
                    .buttonStyle(.borderedProminent)
            } else {
                HStack {
                    if model.mergeState == .processing { ProgressView().controlSize(.small) }
                    Button(model.mergeState == .processing ? "Cancel Merge" : "Return to Edit") {
                        model.returnToEditToken += 1
                    }
                }.buttonStyle(.borderedProminent)
            }
            HStack {
                Button("Make White") { model.makeWhiteToken += 1 }
                Button("Undo") { model.undoToken += 1 }
                Button("Clear") { model.clearToken += 1 }
            }.buttonStyle(.bordered).disabled(model.mergeState != .editing)
        }
        .padding(16).frame(width: 290).glassBackgroundEffect()
        .alert("Unable to Merge", isPresented: Binding(
            get: { model.mergeError != nil }, set: { if !$0 { model.mergeError = nil } }
        )) {
            Button("OK") { model.mergeError = nil }
        } message: { Text(model.mergeError ?? "") }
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
            if model.mergeState != .merged {
                Text("Merge to unlock Inside").font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}
