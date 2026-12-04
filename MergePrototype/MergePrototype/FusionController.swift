import ARKit
import Euclid
import ImageIO
import QuartzCore
import RealityKit
import SwiftUI

/// Only explicitly tagged card / source roots participate in the studio drag.
struct StudioInputTarget: Component {}
/// Only released tabletop sources receive two-hand transforms; never catalog cards.
struct StudioPlacedObject: Component {}

@MainActor
final class FusionController {
    static let availableAssets = ObjectCatalogGroup.allAssets
    private let workSurfaceHeight: Float = 0.001
    private let snapReleaseHeight: Float = 0.05
    private let fullScaleFactor = StudioViewMode.large.scaleFactor
    private let root = Entity()
    private let workbench = Entity()
    private let paletteRoot = Entity()
    private let objectMenuRoot = Entity()
    private var editPalette: Entity?
    private let tutorialRoot = Entity()
    private var appliedTutorialModal = false
    private var activeTutorialStep: StudioTutorial.Step?
    private var tutorialNeedsPlacement = false
    private var tutorialWorkbenchTransform: simd_float4x4?
    private var lastMenuPose = Transform(translation: [0, 1.6, 0]).matrix
    private var hasTrackedMenuPose = false
    private var isTutorialPresented: Bool { appModel?.tutorial.isPresented == true }
    private var presentationSubscription: EventSubscription?
    private var lastMenuEye = SIMD3<Float>(0, 1.6, 0)
    private let fullScaleRoot = Entity()
    private let fullScaleComposition = Entity()
    private let fullScaleSky = ModelEntity()
    private let insideRoot = Entity()
    private let insideLightingRoot = Entity()
    private let insideSky = ModelEntity()
    private var interiorEntity: Entity?
    private var interiorSample: InteriorSample?
    private var presentationMode: StudioViewMode = .normal
    private var needsLargePlacement = false
    private var largeForward = SIMD3<Float>(0, 0, -1)
    private var largeEntryEye = SIMD3<Float>(0, 1.6, 0)
    private var largeFloorHeight: Float = 0
    private var floorSurfaces: [UUID: LargeViewPlacement.FloorSurface] = [:]
    private let contactShadowRoot = Entity()
    private var contactShadowMaterial: UnlitMaterial?
    private var contactShadows: [ObjectIdentifier: ModelEntity] = [:]
    // Lighting must outlive the full-scale visual root, which is disabled in mixed mode.
    private let environmentLight = Entity()
    private let session = ARKitSession()
    private let planeProvider = PlaneDetectionProvider(alignments: [.horizontal])
    private let worldProvider = WorldTrackingProvider()

    private var sources: [Entity] = []
    private var mergedEntity: Entity?
    private var mergeTask: Task<Void, Never>?
    private var mergeWorker: Task<MergedGeometry, Error>?
    private var mergeRequest = UUID()
    private var lastMerge = 0
    private var lastReturnToEdit = 0
    private var templates: [String: Entity] = [:]
    private var templateLoads: [String: Task<Entity?, Never>] = [:]
    private var warmupTasks: [Task<Void, Never>] = []
    private var planeTask: Task<Void, Never>?
    private var interaction = InteractionSession()
    private var draggedEntity: Entity?
    private var transforms = ObjectTransformSession()
    private var transformedEntity: Entity?
    private var dragWasTransformed = false
    private var objectStart = SIMD3<Float>.zero
    private var usesHandPose = false
    private var sceneRevision = UUID()
    private var catalogCards: [String: Entity] = [:]
    private var appliedCatalogGroup: ObjectCatalogGroup?
    private var headerAttached = false
    private var editAttached = false
    private var deleteZoneAttached = false
    private var deleteZone: ObjectDeleteZone { ObjectDeleteZone(catalogRows: ObjectCatalogGroup.catalogRows) }
    private var placementLocked = false
    private var configured = false
    private var isFullScale = false
    private var appModel: AppModel?
    private var lastReset = -1
    private var lastUndo = 0
    private var lastClear = 0
    private var lastExport = 0
    private var exportTask: Task<Void, Never>?
    private var exportWorker: Task<URL, Error>?
    private var exportRequest = UUID()
    private var exportDirectory: URL?
    private var lastAdd = 0
    private var lastApple = 0
    private var fullScaleClones: [ObjectIdentifier: Entity] = [:]
    private var fullScaleSupportPoints: [ObjectIdentifier: [SIMD3<Float>]] = [:]
    private var fullScaleMinimumYs: [ObjectIdentifier: Float] = [:]
    private struct EnvironmentPreset {
        let texture: TextureResource
        let lighting: EnvironmentResource
    }
    private var activeEnvironment: (hdri: AppModel.HDRI, preset: EnvironmentPreset)?
    private var environmentTask: Task<Void, Never>?
    private var requestedHDRI: AppModel.HDRI?
    private var environmentRequest = UUID()
    private var hasEnvironment = false
    private var appliedBackground: AppModel.ScaledBackground?

    func configure(content: RealityViewContent, model: AppModel) {
        guard !configured else { return }
        configured = true
        appModel = model
        StudioInputTarget.registerComponent()
        StudioPlacedObject.registerComponent()
        StudioSourceAsset.registerComponent()
        workbench.name = "Workbench"
        workbench.position = [0, 0.72, -0.9]
        root.addChild(workbench)
        root.addChild(fullScaleRoot)
        root.addChild(environmentLight)
        root.addChild(insideRoot)
        root.addChild(insideLightingRoot)
        root.addChild(insideSky)
        insideRoot.isEnabled = false
        insideLightingRoot.isEnabled = false
        insideSky.isEnabled = false
        insideSky.model = ModelComponent(mesh: .generateSphere(radius: 60), materials: [RealityMeshBridge.interiorBackdrop()])
        workbench.addChild(paletteRoot)
        objectMenuRoot.position = StudioMenuLayout.objectPosition
        objectMenuRoot.orientation = StudioMenuLayout.objectOrientation
        paletteRoot.addChild(objectMenuRoot)
        root.addChild(tutorialRoot)
        tutorialRoot.isEnabled = false
        fullScaleRoot.addChild(fullScaleComposition)
        root.addChild(fullScaleSky)
        fullScaleRoot.addChild(contactShadowRoot)
        fullScaleRoot.position = [0, 0, -3.6]
        fullScaleRoot.isEnabled = false
        fullScaleSky.name = "HDRISky"
        fullScaleSky.isEnabled = false
        fullScaleSky.components.set(GroundingShadowComponent(castsShadow: false, receivesShadow: false))
        fullScaleSky.components.set(ModelSortGroupComponent(group: .planarUIAlwaysBehind, order: -100))
        makeWorkbench()
        content.add(root)
        presentationSubscription = content.subscribe(to: SceneEvents.Update.self) { [weak self] _ in
            self?.updateMenuFacing()
        }
        consumeCommands(model: model)
        startPlaneDetection()
        Task { @MainActor in await prepareContactShadow() }
        setViewMode(model.viewMode)

        // Templates have one canonical size. Two lanes warm the cache; a user
        // request for an in-flight model shares that same task.
        warmupTasks = (0..<2).map { lane in
            Task { @MainActor in
                for index in stride(from: lane, to: Self.availableAssets.count, by: 2) {
                    guard !Task.isCancelled else { return }
                    _ = await template(for: Self.availableAssets[index])
                }
            }
        }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--verify-studio") {
            Task { @MainActor in await runDiagnostics() }
        }
        #endif
    }

    func attachHeader(_ attachment: Entity?) {
        guard let attachment, !headerAttached else { return }
        headerAttached = true
        attachment.position = SIMD3<Float>(0, deleteZone.catalogTopY + StudioMenuLayout.headerGap - StudioMenuLayout.objectPivot.y, 0) + StudioMenuLayout.objectContentOffset
        attachment.scale = SIMD3(repeating: 0.65)
        objectMenuRoot.addChild(attachment)
    }

    func attachEditPalette(_ attachment: Entity?) {
        guard let attachment, !editAttached else { return }
        editAttached = true
        editPalette = attachment
        attachment.position = StudioMenuLayout.editPosition
        attachment.orientation = StudioMenuLayout.editOrientation
        attachment.scale = SIMD3(repeating: 0.48)
        paletteRoot.addChild(attachment)
    }

    func attachCatalogCard(_ attachment: Entity?, asset: String, index: Int, group: ObjectCatalogGroup) {
        guard let attachment, catalogCards[asset] == nil else { return }
        attachment.scale = SIMD3(repeating: 0.65)
        // Keep the same drag/hover target without drawing a background or depth.
        var cardMaterial = UnlitMaterial(color: .clear)
        cardMaterial.blending = .transparent(opacity: .init(floatLiteral: 0))
        cardMaterial.writesDepth = false
        let card = ModelEntity(
            mesh: .generateBox(size: [0.0555, 0.051, 0.003], cornerRadius: 0.006),
            materials: [cardMaterial]
        )
        card.name = "Catalog-\(asset)"
        card.isEnabled = group == appModel?.catalogGroup
        card.position = SIMD3<Float>(Float(index % 2) * 0.06 - 0.03, deleteZone.catalogTopY - Float(index / 2) * ObjectDeleteZone.rowSpacing - StudioMenuLayout.objectPivot.y, 0) + StudioMenuLayout.objectContentOffset
        card.addChild(attachment)
        attachment.position.z = 0.003
        // Each attachment has its own target. No estimates of rows in a large panel,
        // no overlapping boxes, and no second SwiftUI gesture on the same card.
        card.components.set(CollisionComponent(shapes: [.generateBox(size: [0.0555, 0.051, 0.008])]))
        enableInput(on: card)
        setCatalogCardEnabled(appModel?.mergeState == .editing, card: card)
        objectMenuRoot.addChild(card)
        catalogCards[asset] = card
    }

    func attachDeleteZone(_ attachment: Entity?) {
        guard let attachment, !deleteZoneAttached else { return }
        deleteZoneAttached = true
        attachment.position = StudioMenuLayout.objectContentOffset
        attachment.scale = SIMD3(repeating: 0.65)
        // No collider or input target: the source keeps the same drag until release.
        objectMenuRoot.addChild(attachment)
    }

    func attachTutorial(_ attachment: Entity?, step: StudioTutorial.Step?) {
        guard let step, let attachment else {
            tutorialRoot.isEnabled = false
            activeTutorialStep = nil
            return
        }
        if attachment.parent !== tutorialRoot {
            tutorialRoot.children.removeAll()
            attachment.position = .zero
            attachment.scale = SIMD3(repeating: 0.75)
            tutorialRoot.addChild(attachment)
        }
        if activeTutorialStep != step {
            activeTutorialStep = step
            tutorialNeedsPlacement = true
        }
        tutorialRoot.isEnabled = true
        updateMenuFacing()
    }

    private func updateMenuFacing() {
        if worldProvider.state == .running,
           let device = worldProvider.queryDeviceAnchor(atTimestamp: CACurrentMediaTime()), device.isTracked {
            if !hasTrackedMenuPose { tutorialNeedsPlacement = true }
            hasTrackedMenuPose = true
            lastMenuPose = device.originFromAnchorTransform
            let position = lastMenuPose.columns.3
            lastMenuEye = [position.x, position.y, position.z]
        }
        let viewer = paletteRoot.convert(position: lastMenuEye, from: nil)
        objectMenuRoot.orientation = StudioMenuLayout.facing(position: objectMenuRoot.position, viewer: viewer, fallback: objectMenuRoot.orientation)
        if let menu = editPalette {
            menu.orientation = StudioMenuLayout.facing(position: menu.position, viewer: viewer, fallback: menu.orientation)
        }
        if tutorialRoot.isEnabled, let step = activeTutorialStep {
            let benchTransform = workbench.transformMatrix(relativeTo: root)
            let position = tutorialRoot.position(relativeTo: nil)
            if tutorialNeedsPlacement || tutorialWorkbenchTransform != benchTransform
                || StudioTutorial.Layout.needsRecovery(position: position, viewer: lastMenuPose) {
                let preferred = StudioTutorial.Layout.preferredPosition(area: step.area,
                    objectCenter: StudioMenuLayout.objectPosition, editCenter: StudioMenuLayout.editPosition)
                let world = workbench.convert(position: preferred, to: nil)
                let visible = StudioTutorial.Layout.visiblePosition(preferred: world, viewer: lastMenuPose)
                tutorialRoot.position = root.convert(position: visible, from: nil)
                tutorialNeedsPlacement = false
                tutorialWorkbenchTransform = benchTransform
            }
            let eye = root.convert(position: lastMenuEye, from: nil)
            tutorialRoot.orientation = StudioMenuLayout.facing(position: tutorialRoot.position, viewer: eye, fallback: tutorialRoot.orientation)
        }
        updateDeleteHover()
    }

    private func updateDeleteHover() {
        guard !isTutorialPresented, let drag = interaction.active, draggedEntity != nil else { return }
        let center = objectMenuRoot.convert(position: StudioMenuLayout.objectContentOffset, to: workbench)
        let orientation = objectMenuRoot.orientation(relativeTo: workbench)
        setDeleteTargeted(!transforms.isActive && !dragWasTransformed && deleteZone.contains(drag.latest, center: center, orientation: orientation))
    }

    private func setTutorialModal(_ presented: Bool) {
        guard appliedTutorialModal != presented else { return }
        appliedTutorialModal = presented
        if presented {
            endInteraction() // Invalidates captured gestures and pending drag clones.
            sceneRevision = UUID() // Reject pending non-gesture insertions too.
        }
        applyTutorialOpacity(presented)
        setEditorInputEnabled(appModel?.mergeState == .editing)
    }

    private func applyTutorialOpacity(_ presented: Bool) {
        RealityMeshBridge.setPresentationOpacity(presented ? StudioTutorial.Layout.sceneOpacity : nil,
            on: [workbench, fullScaleRoot, fullScaleSky, insideRoot, insideSky])
    }

    func consumeCommands(model: AppModel) {
        guard configured else { return }
        setTutorialModal(model.tutorial.isPresented)
        if model.resetToken != lastReset {
            lastReset = model.resetToken
            clearSources()
        }
        if model.tutorial.isPresented {
            // Consume, rather than defer, commands that raced with opening the tour.
            lastReturnToEdit = model.returnToEditToken
            lastClear = model.clearToken
            lastUndo = model.undoToken
            lastExport = model.exportToken
            lastAdd = model.addAssetToken
            lastApple = model.addAppleToken
            lastMerge = model.mergeToken
            return
        }
        if appliedCatalogGroup != model.catalogGroup {
            endInteraction()
            appliedCatalogGroup = model.catalogGroup
            for group in ObjectCatalogGroup.allCases {
                for asset in group.assets { catalogCards[asset]?.isEnabled = group == model.catalogGroup }
            }
        }
        if model.returnToEditToken != lastReturnToEdit {
            lastReturnToEdit = model.returnToEditToken
            returnToEditing()
        }
        if model.clearToken != lastClear { lastClear = model.clearToken; clearSources() }
        if model.undoToken != lastUndo {
            lastUndo = model.undoToken
            if model.mergeState == .editing {
                endInteraction()
                sources.popLast()?.removeFromParent()
                rebuildFullScaleComposition()
                refreshState()
            }
        }
        if model.exportURL == nil, !model.isExporting { clearExportFiles() }
        if model.exportToken != lastExport {
            lastExport = model.exportToken
            beginExport()
        }
        if model.addAssetToken != lastAdd { lastAdd = model.addAssetToken; addAsset(model.assetToAdd) }
        if model.addAppleToken != lastApple { lastApple = model.addAppleToken; addAsset("apple") }
        if model.mergeToken != lastMerge {
            lastMerge = model.mergeToken
            beginMerge()
        }
        if appliedBackground != model.scaledBackground { configureBackground(model.scaledBackground) }
        // Do not write observable UI state on every RealityView update.
    }

    func drag(_ value: EntityTargetValue<DragGesture.Value>) {
        guard !isTutorialPresented, appModel?.mergeState == .editing else { return }
        let target = value.entity
        guard target.components.has(StudioInputTarget.self) else { return }
        if let owned = transforms.target, owned != target.name { return }
        if let active = interaction.active, active.target != target.name { return }
        let asset = target.name.hasPrefix("Catalog-") ? String(target.name.dropFirst(8)) : nil
        if interaction.active == nil {
            usesHandPose = asset != nil && value.inputDevicePose3D != nil
        }
        let point: SIMD3<Float>
        if usesHandPose {
            guard let pose = value.inputDevicePose3D else { return }
            point = value.convert(pose.position, from: .local, to: workbench)
        } else {
            point = value.convert(value.location3D, from: .local, to: workbench)
        }
        let didBegin = interaction.update(target: target.name, position: point)
        guard let drag = interaction.active else { return }
        if didBegin {
            dragWasTransformed = transforms.isActive
            if let asset {
                let id = drag.id
                Task { @MainActor in
                    guard let template = await template(for: asset), interaction.accepts(id),
                          !isTutorialPresented, appModel?.mergeState == .editing else { return }
                    // This task is launched once per gesture, not once per loading interval.
                    let entity = template.clone(recursive: true)
                    entity.name = "Source-\(UUID().uuidString)"
                    guard let current = interaction.active else { return }
                    entity.position = current.latest
                    workbench.addChild(entity)
                    sources.append(entity)
                    draggedEntity = entity
                    objectStart = current.start
                    updateLighting()
                    updateDraggedEntity()
                    rebuildFullScaleComposition()
                    refreshState()
                }
            } else if sources.contains(where: { $0 === target }) {
                draggedEntity = target
                objectStart = target.position
            }
        }
        updateDraggedEntity()
    }

    func finishDrag(_ value: EntityTargetValue<DragGesture.Value>) {
        guard !isTutorialPresented else { return }
        var droppedEntity: Entity?
        // Consume the last event before dropping the captured target.
        if let active = interaction.active, active.target == value.entity.name {
            let point = usesHandPose ? value.inputDevicePose3D?.position : value.location3D
            // A final drag location can change reference when the second hand releases.
            if let point, !dragWasTransformed {
                _ = interaction.update(target: active.target, position: value.convert(point, from: .local, to: workbench))
                updateDraggedEntity()
            }
            if appModel?.isDeleteTargeted == true, !dragWasTransformed, !transforms.isActive { droppedEntity = draggedEntity }
        }
        endDrag()
        if let droppedEntity { deleteSource(droppedEntity) }
    }

    func endInteraction() {
        endDrag()
        transforms.end()
        settleTransformedObject()
    }

    func endDrag() {
        setDeleteTargeted(false)
        guard interaction.end() != nil else { return }
        if let entity = draggedEntity, entity.parent != nil {
            entity.position = snappedPosition(for: entity, requested: entity.position)
            enableInput(on: entity)
            syncFullScaleTransform(for: entity)
        }
        draggedEntity = nil
        usesHandPose = false
        dragWasTransformed = false
        refreshState()
    }

    func scaleObject(_ value: EntityTargetValue<MagnifyGesture.Value>) {
        let entity = value.entity
        guard canTransform(entity),
              let scale = transforms.scale(target: entity.name, current: entity.scale, magnification: Float(value.magnification)) else { return }
        transformedEntity = entity
        entity.scale = scale
        updateTransformedObject(entity)
    }

    func rotateObject(_ value: EntityTargetValue<RotateGesture3D.Value>) {
        let entity = value.entity
        guard canTransform(entity) else { return }
        // Remove the converted identity frame, leaving only the rotation delta
        // in workbench axes. This also handles SwiftUI/RealityKit handedness.
        let frame = value.convert(Rotation3D.identity, from: .local, to: workbench)
        let converted = value.convert(value.rotation, from: .local, to: workbench)
        guard let orientation = transforms.rotate(target: entity.name, current: entity.orientation, delta: converted * frame.inverse) else { return }
        transformedEntity = entity
        entity.orientation = orientation
        updateTransformedObject(entity)
    }

    private func canTransform(_ entity: Entity) -> Bool {
        guard !isTutorialPresented, appModel?.mergeState == .editing,
              entity.components.has(StudioPlacedObject.self),
              sources.contains(where: { $0 === entity }),
              transforms.target == nil || transforms.target == entity.name else { return false }
        if let drag = interaction.active {
            return drag.target == entity.name && draggedEntity === entity
        }
        return true
    }

    private func updateTransformedObject(_ entity: Entity) {
        if interaction.active != nil { dragWasTransformed = true }
        setDeleteTargeted(false)
        entity.position = snappedPosition(for: entity, requested: entity.position)
        syncFullScaleTransform(for: entity)
    }

    func finishScaling() {
        transforms.endScaling()
        settleTransformedObject()
    }

    func finishRotation() {
        transforms.endRotation()
        settleTransformedObject()
    }

    private func settleTransformedObject() {
        guard let entity = transformedEntity else { return }
        if entity.parent != nil {
            entity.position = snappedPosition(for: entity, requested: entity.position)
            syncFullScaleTransform(for: entity)
            if draggedEntity === entity {
                // Continue a remaining single-hand drag from this exact transform.
                objectStart = entity.position
                interaction.rebase()
            }
        }
        if !transforms.isActive { transformedEntity = nil }
    }

    private func updateDraggedEntity() {
        guard let drag = interaction.active, let entity = draggedEntity else { return }
        let position = objectStart + (drag.latest - drag.start)
        entity.position = snappedPosition(for: entity, requested: position)
        updateDeleteHover()
        syncFullScaleTransform(for: entity)
    }

    private func setDeleteTargeted(_ targeted: Bool) {
        if let model = appModel, model.isDeleteTargeted != targeted { model.isDeleteTargeted = targeted }
    }

    private func deleteSource(_ entity: Entity) {
        guard !isTutorialPresented, appModel?.mergeState == .editing,
              let index = sources.firstIndex(where: { $0 === entity }) else { return }
        sources.remove(at: index).removeFromParent()
        rebuildFullScaleComposition()
        refreshState()
    }

    private func template(for asset: String) async -> Entity? {
        if let template = templates[asset] { return template }
        if let pending = templateLoads[asset] { return await pending.value }
        let task = Task { @MainActor () -> Entity? in
            let started = ContinuousClock.now
            do {
                guard let url = Bundle.main.url(forResource: asset, withExtension: "usdz") else { return nil }
                let geometry = try await Entity(contentsOf: url)
                removeRuntimeComponents(from: geometry)
                let wrapper = Entity()
                let normalizer = Entity()
                wrapper.addChild(normalizer)
                normalizer.addChild(geometry)
                let bounds = geometry.visualBounds(relativeTo: wrapper)
                let longest = max(bounds.extents.x, max(bounds.extents.y, bounds.extents.z))
                guard longest.isFinite, longest > 0 else { return nil }
                let scale: Float = StudioVisualSettings.modelExtent / longest
                // Geometry alone is scaled. The interactive root is ALWAYS scale 1.
                normalizer.scale = SIMD3(repeating: scale)
                normalizer.position = -bounds.center * scale
                let size = simd_max(bounds.extents * scale, SIMD3(repeating: 0.012))
                wrapper.components.set(CollisionComponent(shapes: [.generateBox(size: size)]))
                wrapper.components.set(StudioSourceAsset(asset: asset))
                templates[asset] = wrapper
                #if DEBUG
                print("[MergePrototype] template \(asset) ready in \(started.duration(to: .now))")
                #endif
                return wrapper
            } catch {
                print("[MergePrototype] model \(asset) failed: \(error)")
                return nil
            }
        }
        templateLoads[asset] = task
        let result = await task.value
        templateLoads[asset] = nil
        return result
    }

    private func addAsset(_ asset: String) {
        guard !isTutorialPresented, appModel?.mergeState == .editing else { return }
        let revision = sceneRevision
        Task { @MainActor in
            guard let template = await template(for: asset), sceneRevision == revision,
                  !isTutorialPresented, appModel?.mergeState == .editing else { return }
            let entity = template.clone(recursive: true)
            entity.name = "Source-\(UUID().uuidString)"
            workbench.addChild(entity)
            entity.position = snappedPosition(for: entity, requested: [0, 0.001, 0])
            enableInput(on: entity)
            sources.append(entity)
            updateLighting()
            rebuildFullScaleComposition()
            refreshState()
        }
    }

    private func enableInput(on entity: Entity) {
        entity.components.set(StudioInputTarget())
        if entity.name.hasPrefix("Source-") { entity.components.set(StudioPlacedObject()) }
        setTargetInputEnabled(!isTutorialPresented && appModel?.mergeState == .editing, on: entity)
    }

    private func setTargetInputEnabled(_ enabled: Bool, on entity: Entity) {
        var target = entity.components[InputTargetComponent.self] ?? InputTargetComponent()
        target.isEnabled = enabled
        entity.components.set(target)
        guard enabled else { entity.components.remove(HoverEffectComponent.self); return }
        var highlight = HoverEffectComponent.HighlightHoverEffectStyle.default
        highlight.strength = 0.35
        entity.components.set(HoverEffectComponent(.highlight(highlight)))
    }

    private func removeRuntimeComponents(from entity: Entity) {
        entity.components.remove(StudioInputTarget.self)
        entity.components.remove(StudioPlacedObject.self)
        entity.components.remove(StudioSourceAsset.self)
        entity.components.remove(InputTargetComponent.self)
        entity.components.remove(HoverEffectComponent.self)
        entity.components.remove(CollisionComponent.self)
        entity.components.remove(PhysicsBodyComponent.self)
        entity.components.remove(PhysicsMotionComponent.self)
        entity.components.remove(ImageBasedLightReceiverComponent.self)
        if #available(visionOS 26.0, *) { entity.components.remove(ManipulationComponent.self) }
        for child in entity.children { removeRuntimeComponents(from: child) }
    }

    private func clearExportFiles() {
        if let directory = exportDirectory { try? FileManager.default.removeItem(at: directory) }
        exportDirectory = nil
    }

    private func cancelExport() {
        exportRequest = UUID()
        exportWorker?.cancel()
        exportTask?.cancel()
        exportWorker = nil
        exportTask = nil
        appModel?.isExporting = false
        appModel?.exportURL = nil
        clearExportFiles()
    }

    private func beginExport() {
        guard !isTutorialPresented, let model = appModel, !sources.isEmpty, model.mergeState != .processing,
              !model.isExporting, model.exportURL == nil else { return }
        endInteraction()
        clearExportFiles()
        model.exportError = nil
        do {
            let originals = try StudioExport.captureSources(sources, relativeTo: workbench)
            let geometry = try sources.map { try RealityMeshBridge.snapshot($0, relativeTo: workbench) }
            let merged = try mergedEntity.map { try StudioExport.captureMerged($0, relativeTo: workbench) }
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent("MergeExport-" + UUID().uuidString, isDirectory: true)
            exportDirectory = directory
            model.isExporting = true
            let request = UUID()
            exportRequest = request
            let worker = Task.detached(priority: .userInitiated) {
                try StudioExport.write(sources: originals, originals: geometry, merged: merged, to: directory)
            }
            exportWorker = worker
            exportTask = Task { @MainActor [weak self] in
                do {
                    let url = try await worker.value
                    guard let self, self.exportRequest == request, !Task.isCancelled else {
                        try? FileManager.default.removeItem(at: directory)
                        return
                    }
                    self.exportWorker = nil
                    self.exportTask = nil
                    model.exportURL = url
                    model.isExporting = false
                } catch {
                    try? FileManager.default.removeItem(at: directory)
                    guard let self, self.exportRequest == request else { return }
                    self.exportWorker = nil
                    self.exportTask = nil
                    self.exportDirectory = nil
                    model.isExporting = false
                    if !(error is CancellationError) { model.exportError = error.localizedDescription }
                }
            }
        } catch { model.exportError = error.localizedDescription }
    }

    private func beginMerge() {
        guard !isTutorialPresented, let model = appModel, model.mergeState == .editing, !model.isExporting, sources.count >= 2 else { return }
        endInteraction()
        sceneRevision = UUID() // Invalidate any pending non-gesture insertion.
        let request = UUID()
        mergeRequest = request
        model.mergeError = nil
        model.mergeState = .processing
        setEditorInputEnabled(false)
        do {
            let snapshot = try sources.map { try RealityMeshBridge.snapshot($0, relativeTo: workbench) }
            let worker = Task.detached(priority: .userInitiated) {
                let mesh = try MeshBoolean.union(snapshot)
                return MergedGeometry(mesh: mesh, interior: try InsideGeometry.sample(mesh))
            }
            mergeWorker = worker
            mergeTask = Task { @MainActor [weak self] in
                do {
                    let geometry = try await worker.value
                    try Task.checkCancellation()
                    let entity = try await RealityMeshBridge.entity(from: geometry.mesh)
                    try Task.checkCancellation()
                    let lining = try await RealityMeshBridge.interiorEntity(from: geometry.mesh)
                    guard let self, self.mergeRequest == request, !Task.isCancelled else { return }
                    self.mergedEntity = entity
                    self.interiorSample = geometry.interior
                    self.interiorEntity = lining
                    lining.scale = SIMD3(repeating: StudioViewMode.inside.scaleFactor)
                    self.insideRoot.addChild(lining)
                    self.workbench.addChild(entity)
                    self.updateWorkbenchModelVisibility()
                    model.mergeState = .merged
                    self.mergeWorker = nil
                    self.mergeTask = nil
                    self.rebuildFullScaleComposition()
                    self.updateLighting()
                } catch {
                    guard let self, self.mergeRequest == request else { return }
                    self.returnToEditing()
                    if !(error is CancellationError) { model.mergeError = error.localizedDescription }
                }
            }
        } catch {
            returnToEditing()
            model.mergeError = error.localizedDescription
        }
    }

    private func returnToEditing() {
        if presentationMode == .inside {
            appModel?.viewMode = .normal
            setViewMode(.normal)
        }
        mergeRequest = UUID()
        mergeWorker?.cancel()
        mergeTask?.cancel()
        mergeWorker = nil
        mergeTask = nil
        mergedEntity?.removeFromParent()
        mergedEntity = nil
        interiorEntity?.removeFromParent()
        interiorEntity = nil
        interiorSample = nil
        sources.forEach { $0.isEnabled = true }
        appModel?.mergeState = .editing
        setEditorInputEnabled(true)
        rebuildFullScaleComposition()
        // Originals were hidden while leaving Inside. Reconcile their receivers
        // after making them visible, and remove any obsolete modal parent fade.
        updateLighting()
        applyTutorialOpacity(isTutorialPresented)
    }

    private func setCatalogCardEnabled(_ enabled: Bool, card: Entity) {
        // Fade the whole card subtree, including Model3D and its backing plate.
        card.components.set(OpacityComponent(opacity: enabled ? 1 : 0.35))
        setTargetInputEnabled(enabled && !isTutorialPresented, on: card)
    }

    private func setEditorInputEnabled(_ enabled: Bool) {
        for card in catalogCards.values { setCatalogCardEnabled(enabled, card: card) }
        for entity in sources where entity.components.has(InputTargetComponent.self) {
            setTargetInputEnabled(enabled && !isTutorialPresented, on: entity)
        }
    }

    private func updateWorkbenchModelVisibility() {
        sources.forEach { $0.isEnabled = mergedEntity == nil }
        mergedEntity?.isEnabled = true
    }

    private func clearSources() {
        returnToEditing()
        sceneRevision = UUID()
        endInteraction()
        sources.forEach { $0.removeFromParent() }
        sources.removeAll()
        rebuildFullScaleComposition()
        refreshState()
    }

    private func snappedPosition(for entity: Entity, requested: SIMD3<Float>) -> SIMD3<Float> {
        // Bounds in workbench axes include both the new rotation and scale.
        let bounds = entity.visualBounds(relativeTo: workbench)
        return ObjectSurfaceSnap.position(requested: requested, current: entity.position, minimumY: bounds.min.y,
                                          surfaceHeight: workSurfaceHeight, releaseHeight: snapReleaseHeight)
    }

    private func makeWorkbench() {
        workbench.addChild(RealityMeshBridge.workbenchSurface())
        let material = SimpleMaterial(color: .white, isMetallic: false)
        let width = StudioVisualSettings.workbenchWidth
        let lineWidth = StudioVisualSettings.gridLineWidth
        let thickness = StudioVisualSettings.gridLineThickness
        for index in 0...StudioVisualSettings.gridDivisions {
            let offset = -width / 2 + Float(index) * StudioVisualSettings.gridPitch
            for vertical in [true, false] {
                let line = ModelEntity(mesh: .generateBox(size: vertical ? [lineWidth, thickness, width] : [width, thickness, lineWidth]), materials: [material])
                line.position = vertical ? [offset, StudioVisualSettings.gridLineHeight, 0] : [0, StudioVisualSettings.gridLineHeight, offset]
                line.components.set(OpacityComponent(opacity: index % StudioVisualSettings.gridMajorInterval == 0 ? StudioVisualSettings.gridMajorOpacity : StudioVisualSettings.gridMinorOpacity))
                workbench.addChild(line)
            }
        }
    }

    private func refreshState() {
        guard let model = appModel else { return }
        if model.objectCount != sources.count { model.objectCount = sources.count }
        var count = 0
        for a in sources.indices {
            for b in sources.indices where b > a {
                if simd_distance(sources[a].position, sources[b].position) < 0.34 { count += 1 }
            }
        }
        if model.fusionCount != count { model.fusionCount = count }
        let phase: AppModel.Phase = sources.isEmpty ? .ready : (count > 0 ? .fusing : .isolated)
        if model.phase != phase { model.phase = phase }
    }

    func setViewMode(_ mode: StudioViewMode) {
        guard configured, mode != presentationMode else { return }
        guard mode != .inside || (interiorEntity != nil && interiorSample != nil) else { return }
        endInteraction()
        if presentationMode == .inside, mode != .inside {
            RealityMeshBridge.removeInteriorLights(from: insideLightingRoot)
        }
        presentationMode = mode
        isFullScale = mode == .large
        needsLargePlacement = isFullScale
        fullScaleRoot.isEnabled = isFullScale
        insideRoot.isEnabled = mode == .inside
        insideLightingRoot.isEnabled = mode == .inside
        insideSky.isEnabled = mode == .inside
        updateWorkbenchModelVisibility()
        if mode == .inside { positionInsideView() }
        rebuildFullScaleComposition()
        configureBackground(appModel?.scaledBackground ?? .day)
        applyTutorialOpacity(isTutorialPresented)
    }

    private func positionInsideView() {
        guard let sample = interiorSample else { return }
        let device = worldProvider.state == .running ? worldProvider.queryDeviceAnchor(atTimestamp: CACurrentMediaTime()) : nil
        let pose = device?.isTracked == true ? device?.originFromAnchorTransform : nil
        let eye = pose.map { SIMD3<Float>($0.columns.3.x, $0.columns.3.y, $0.columns.3.z) } ?? [0, 1.6, 0]
        insideRoot.position = sample.translation(placingAt: eye, scale: StudioViewMode.inside.scaleFactor)
        insideSky.position = eye
        // Capture the pose only on entry. Turning/walking never moves the model.
        let clearance = sample.clearance * StudioViewMode.inside.scaleFactor
        insideLightingRoot.position = eye
        RealityMeshBridge.removeInteriorLights(from: insideLightingRoot)
        let heading = pose.map { -SIMD3<Float>($0.columns.2.x, 0, $0.columns.2.z) } ?? [0, 0, -1]
        let forward = simd_length_squared(heading) > 0.001 ? simd_normalize(heading) : SIMD3<Float>(0, 0, -1)
        insideLightingRoot.orientation = simd_quatf(from: [0, 0, -1], to: forward)
        let extent = simd_length(insideRoot.visualBounds(relativeTo: insideRoot).extents)
        for light in RealityMeshBridge.interiorLights(clearance: clearance, extent: extent) {
            insideLightingRoot.addChild(light)
        }
    }

    private func positionLargeView() {
        let device = worldProvider.state == .running ? worldProvider.queryDeviceAnchor(atTimestamp: CACurrentMediaTime()) : nil
        let pose = device?.isTracked == true ? device?.originFromAnchorTransform : nil
        let eye = pose.map { SIMD3<Float>($0.columns.3.x, $0.columns.3.y, $0.columns.3.z) } ?? [0, 1.6, 0]
        let heading = pose.map { -SIMD3<Float>($0.columns.2.x, 0, $0.columns.2.z) } ?? [0, 0, -1]
        let desk = workbench.position(relativeTo: root)
        largeEntryEye = eye
        largeFloorHeight = LargeViewPlacement.floorHeight(surfaces: Array(floorSurfaces.values), eye: eye, fallback: largeFloorHeight)
        largeForward = LargeViewPlacement.forward(eye: eye, workbench: desk, fallback: heading)
        let bounds = fullScaleComposition.visualBounds(relativeTo: fullScaleRoot)
        fullScaleRoot.position = LargeViewPlacement.translation(min: bounds.min, max: bounds.max, eye: eye, workbench: desk, forward: largeForward, floorHeight: largeFloorHeight)
        needsLargePlacement = false
    }

    private func refreshLargeFloor() {
        guard isFullScale else { return }
        let height = LargeViewPlacement.floorHeight(surfaces: Array(floorSurfaces.values), eye: largeEntryEye, fallback: largeFloorHeight)
        guard abs(height - largeFloorHeight) > LargeViewPlacement.floorUpdateTolerance else { return }
        largeFloorHeight = height
        alignLargeToGround()
    }

    private func alignLargeToGround() {
        guard isFullScale, !fullScaleClones.isEmpty else { return }
        guard let minimumY = fullScaleMinimumYs.values.min() else { return }
        fullScaleRoot.position.y = LargeViewPlacement.groundedY(minimumY: minimumY, floorHeight: largeFloorHeight)
        // Shadows share the actual composition's ground, even for centered meshes
        // and floating source objects whose minimum Y is not the tabletop origin.
        contactShadowRoot.position.y = minimumY
        for source in mergedEntity.map({ [$0] }) ?? sources {
            let key = ObjectIdentifier(source)
            if let clone = fullScaleClones[key], let bottom = fullScaleMinimumYs[key] {
                updateContactShadow(for: source, clone: clone, minimumY: bottom)
            }
        }
    }

    private func keepLargeViewClearOfWorkbench() {
        guard isFullScale, !fullScaleClones.isEmpty else { return }
        let bounds = fullScaleComposition.visualBounds(relativeTo: root)
        fullScaleRoot.position += LargeViewPlacement.clearanceOffset(min: bounds.min, max: bounds.max, workbench: workbench.position(relativeTo: root), forward: largeForward)
    }

    private func configureBackground(_ background: AppModel.ScaledBackground) {
        appliedBackground = background
        let usesHDRI = isFullScale && background.hdri != nil
        fullScaleSky.isEnabled = usesHDRI
        // Our approximate HDRI shadow patches must not overlay Apple's ground.
        // The model leaves retain their native grounding shadows in system mode.
        contactShadowRoot.isEnabled = usesHDRI
        if usesHDRI, let hdri = background.hdri {
            if requestedHDRI != hdri { loadHDRI(hdri) }
        } else {
            unloadEnvironment()
        }
        updateLighting()
    }

    private func rebuildFullScaleComposition() {
        // ChildCollection is live: removing during forEach skips old children.
        // Clear the entire group so only the selected source set is displayed.
        fullScaleComposition.children.removeAll()
        contactShadowRoot.children.removeAll()
        contactShadows.removeAll()
        fullScaleClones.removeAll()
        fullScaleSupportPoints.removeAll()
        fullScaleMinimumYs.removeAll()
        guard isFullScale else { return }
        for source in mergedEntity.map({ [$0] }) ?? sources {
            let clone = source.clone(recursive: true)
            // Presentation visibility is independent of the editing source.
            clone.isEnabled = true
            // Presentation copies must never steal gaze, pinch, or drag input.
            removeRuntimeComponents(from: clone)
            enableGroundingShadows(on: clone)
            applyFullScaleTransform(from: source, to: clone)
            fullScaleComposition.addChild(clone)
            let key = ObjectIdentifier(source)
            fullScaleClones[key] = clone
            // Originals may rotate, so a rotated box bound is not a valid floor
            // contact for a sphere/scanned mesh. The merged mesh stays axis-aligned
            // and locked; its Y bound is exact without caching its dense vertices.
            if mergedEntity == nil { fullScaleSupportPoints[key] = try? RealityMeshBridge.supportPoints(clone) }
            updateLargeMinimum(for: source, clone: clone)
            if let material = contactShadowMaterial {
                let shadow = ModelEntity(mesh: .generatePlane(width: 1, depth: 1), materials: [material])
                shadow.name = "ContactShadow"
                contactShadowRoot.addChild(shadow)
                contactShadows[ObjectIdentifier(source)] = shadow
            }
        }
        if !fullScaleClones.isEmpty {
            if needsLargePlacement { positionLargeView() }
            alignLargeToGround()
            keepLargeViewClearOfWorkbench()
        } else {
            needsLargePlacement = true
        }
        updateLighting()
    }

    private func syncFullScaleTransform(for source: Entity) {
        guard isFullScale, let clone = fullScaleClones[ObjectIdentifier(source)] else { return }
        applyFullScaleTransform(from: source, to: clone)
        updateLargeMinimum(for: source, clone: clone)
        alignLargeToGround()
        keepLargeViewClearOfWorkbench()
    }

    private func updateLargeMinimum(for source: Entity, clone: Entity) {
        let key = ObjectIdentifier(source)
        if let points = fullScaleSupportPoints[key],
           let y = LargeViewPlacement.minimumY(points: points, transform: clone.transformMatrix(relativeTo: fullScaleRoot)) {
            fullScaleMinimumYs[key] = y
        } else {
            fullScaleMinimumYs[key] = clone.visualBounds(relativeTo: fullScaleRoot).min.y
        }
    }

    private func enableGroundingShadows(on entity: Entity) {
        if entity.components.has(ModelComponent.self) {
            entity.components.set(GroundingShadowComponent(castsShadow: true, receivesShadow: true))
        }
        for child in entity.children { enableGroundingShadows(on: child) }
    }

    private func updateContactShadow(for source: Entity, clone: Entity, minimumY: Float) {
        guard let shadow = contactShadows[ObjectIdentifier(source)] else { return }
        let bounds = clone.visualBounds(relativeTo: fullScaleRoot)
        let height = max(0, minimumY - contactShadowRoot.position.y)
        // A panorama has no planar shadow receiver. This soft footprint supplies
        // a contact cue without covering the HDRI with an opaque floor.
        let fade = max(0, 1 - height / 1.5)
        shadow.isEnabled = fade > 0
        shadow.position = [bounds.center.x, 0.003, bounds.center.z]
        let spread: Float = 1.12 + height * 0.15
        shadow.scale = [max(0.18, bounds.extents.x) * spread, 1, max(0.18, bounds.extents.z) * spread]
        shadow.components.set(OpacityComponent(opacity: fade * fade))
    }

    private func prepareContactShadow() async {
        let size = 128
        guard let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                                      bytesPerRow: size * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                        colors: [CGColor(gray: 0, alpha: 0.30), CGColor(gray: 0, alpha: 0.12), CGColor(gray: 0, alpha: 0)] as CFArray,
                                        locations: [0, 0.42, 1]) else { return }
        let center = CGPoint(x: size / 2, y: size / 2)
        context.drawRadialGradient(gradient, startCenter: center, startRadius: 0,
                                   endCenter: center, endRadius: CGFloat(size / 2), options: [])
        guard let image = context.makeImage() else { return }
        do {
            let texture = try await TextureResource(image: image, options: .init(semantic: .color))
            var material = UnlitMaterial(texture: texture)
            material.blending = .transparent(opacity: .init(floatLiteral: 1))
            material.writesDepth = false
            contactShadowMaterial = material
            if isFullScale { rebuildFullScaleComposition() }
        } catch { print("[MergePrototype] contact shadow texture failed: \(error)") }
    }

    private func applyFullScaleTransform(from source: Entity, to clone: Entity) {
        clone.position = source.position * fullScaleFactor
        clone.orientation = source.orientation
        clone.scale = source.scale * SIMD3(repeating: fullScaleFactor)
    }

    private func updateLighting() {
        let usesHDRI = isFullScale && hasEnvironment && appliedBackground?.hdri != nil
        applyLighting(to: workbench, enabled: usesHDRI)
        applyLighting(to: fullScaleComposition, enabled: usesHDRI)
    }

    private func applyLighting(to entity: Entity, enabled: Bool) {
        RealityMeshBridge.applyImageBasedLighting(to: entity, source: enabled ? environmentLight : nil)
    }

    private func unloadEnvironment() {
        environmentRequest = UUID()
        environmentTask?.cancel()
        environmentTask = nil
        requestedHDRI = nil
        hasEnvironment = false
        activeEnvironment = nil
        fullScaleSky.model = nil
        environmentLight.components.remove(ImageBasedLightComponent.self)
    }

    private func loadHDRI(_ hdri: AppModel.HDRI) {
        requestedHDRI = hdri
        environmentRequest = UUID()
        let request = environmentRequest
        environmentTask?.cancel()
        environmentTask = Task { @MainActor in
            defer {
                if environmentRequest == request { environmentTask = nil }
            }
            do {
                let preset: EnvironmentPreset
                if let cached = activeEnvironment, cached.hdri == hdri {
                    preset = cached.preset
                } else {
                    guard let url = Bundle.main.url(forResource: hdri.resourceName, withExtension: "exr", subdirectory: "\(hdri.resourceName).skybox") else {
                        throw CocoaError(.fileNoSuchFile)
                    }
                    let texture = try await TextureResource(contentsOf: url, withName: hdri.resourceName, options: .init(semantic: .hdrColor))
                    try Task.checkCancellation()
                    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                          let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldAllowFloat: true] as CFDictionary) else {
                        throw CocoaError(.fileReadCorruptFile)
                    }
                    let cube = try await TextureResource(cubeFromEquirectangular: image, named: "\(hdri.resourceName)-light", quality: .normal, faceSize: 512, options: .init(semantic: .hdrColor))
                    try Task.checkCancellation()
                    let lighting = try await EnvironmentResource(cube: cube, options: .init())
                    preset = EnvironmentPreset(texture: texture, lighting: lighting)
                }
                // A cancelled or older load must never replace the active scene/cache.
                guard environmentRequest == request, !Task.isCancelled else { return }
                activeEnvironment = (hdri, preset)
                var ibl = ImageBasedLightComponent(source: .single(preset.lighting), intensityExponent: 1)
                ibl.inheritsRotation = true
                let orientation = simd_quatf(angle: hdri.yaw, axis: [0, 1, 0])
                environmentLight.orientation = orientation
                environmentLight.components.set(ibl)
                fullScaleSky.orientation = orientation
                hasEnvironment = true
                var material = UnlitMaterial(texture: preset.texture)
                material.faceCulling = .front
                fullScaleSky.model = ModelComponent(mesh: .generateSphere(radius: StudioVisualSettings.largeSkyRadius), materials: [material])
                updateLighting()
            } catch {
                guard environmentRequest == request, !Task.isCancelled else { return }
                requestedHDRI = nil
                print("[MergePrototype] HDRI \(hdri.resourceName) failed: \(error)")
                // Preserve the previous valid environment, or system illumination.
            }
        }
    }

    private func startPlaneDetection() {
        planeTask = Task { @MainActor in
            var providers: [any DataProvider] = []
            if WorldTrackingProvider.isSupported { providers.append(worldProvider) }
            var detectPlanes = false
            if PlaneDetectionProvider.isSupported {
                let authorization = await session.requestAuthorization(for: PlaneDetectionProvider.requiredAuthorizations)
                detectPlanes = authorization[.worldSensing] == .allowed
                if detectPlanes { providers.append(planeProvider) }
            }
            guard !providers.isEmpty else { return }
            do {
                try await session.run(providers)
                guard detectPlanes else { return }
                for await update in planeProvider.anchorUpdates {
                    guard !Task.isCancelled else { return }
                    let anchor = update.anchor
                    if update.event != .removed, anchor.classification == .floor {
                        let extent = anchor.geometry.extent
                        floorSurfaces[anchor.id] = .init(originFromExtent: anchor.originFromAnchorTransform * extent.anchorFromExtentTransform,
                                                         extent: [extent.width, extent.height])
                        refreshLargeFloor()
                        continue
                    }
                    if floorSurfaces.removeValue(forKey: anchor.id) != nil { refreshLargeFloor() }
                    guard update.event != .removed, anchor.classification == .table,
                          presentationMode == .normal, !placementLocked, interaction.active == nil, sources.isEmpty else { continue }
                    let plane = update.anchor.originFromAnchorTransform.columns.3
                    workbench.transform = Transform(translation: [plane.x, plane.y + 0.002, plane.z - 0.10])
                    placementLocked = true
                }
            } catch { print("[MergePrototype] plane tracking: \(error)") }
        }
    }

    func stop() {
        presentationSubscription?.cancel()
        presentationSubscription = nil
        tutorialRoot.isEnabled = false
        returnToEditing()
        endInteraction()
        planeTask?.cancel()
        cancelExport()
        unloadEnvironment()
        updateLighting()
        warmupTasks.forEach { $0.cancel() }
        templateLoads.values.forEach { $0.cancel() }
        session.stop()
    }

    #if DEBUG
    /// Run in the simulator with --verify-studio. Exercises real USDZ / EXR resources.
    private func runDiagnostics() async {
        for asset in Self.availableAssets {
            guard let value = await template(for: asset) else {
                assertionFailure("Missing template: \(asset)"); return
            }
            let bounds = value.visualBounds(relativeTo: value)
            let longest = max(bounds.extents.x, max(bounds.extents.y, bounds.extents.z))
            precondition(abs(longest - StudioVisualSettings.modelExtent) < 0.001, "Incorrect model size: \(asset) \(longest)")
            precondition(simd_length(bounds.center) < 0.001, "Off-center geometry: \(asset)")
            precondition(value.scale == .one, "Interactive root must be meter-scale")
            precondition(value.components.has(CollisionComponent.self), "Missing root collision")
            precondition(!value.components.has(InputTargetComponent.self), "Cached model must not receive input")
            let started = ContinuousClock.now
            for _ in 0..<100 { _ = value.clone(recursive: true) }
            print("[StudioChecks] \(asset): size=\(longest)m, 100 clones=\(started.duration(to: .now))")
        }
        if let value = templates["apple"] {
            let sample = value.clone(recursive: true)
            sample.name = "Source-diagnostic"
            workbench.addChild(sample)
            sample.position = snappedPosition(for: sample, requested: [0, 0, 0])
            sources.append(sample)
            enableInput(on: sample)
            setViewMode(.large)
            for hdri in AppModel.HDRI.allCases {
                loadHDRI(hdri)
                await environmentTask?.value
                precondition(activeEnvironment?.hdri == hdri, "HDRI failed: \(hdri.resourceName)")
                precondition(environmentLight.isEnabledInHierarchy, "IBL must be enabled")
                precondition(hasReceiver(in: sample), "Workbench model must receive HDRI")
                precondition(!hasInput(in: fullScaleComposition), "Full-scale copies must never capture gestures")
                print("[StudioChecks] HDRI \(hdri.resourceName): sky + lighting + model receiver PASS")
            }
            setViewMode(.normal)
            precondition(!hasReceiver(in: sample), "Mixed mode must restore default lighting")
            let second = value.clone(recursive: true)
            second.position = sample.position + [0.10, 0, 0]
            workbench.addChild(second)
            sources.append(second)
            enableInput(on: second)
            refreshState()
            let transforms = sources.map(\.transform)
            setViewMode(.large)
            precondition(fullScaleComposition.children.count == 2, "Prepare two original Large copies before merging")
            beginMerge()
            await mergeTask?.value
            precondition(appModel?.mergeState == .merged, appModel?.mergeError ?? "Merge failed")
            precondition(mergedEntity != nil && sources.allSatisfy { !$0.isEnabled }, "Originals must be hidden")
            setViewMode(.large)
            precondition(fullScaleComposition.children.count == 1, "Full-scale must show the merged result")
            precondition(mergedEntity?.isEnabled == true && sources.allSatisfy { !$0.isEnabled }, "Large must keep the merged tabletop preview")
            precondition(fullScaleComposition.children.allSatisfy { $0.name == "MergedSurface" }, "Large must contain only the Boolean result")
            precondition(fullScaleComposition.children.allSatisfy(\.isEnabled), "Large clone must stay visible")
            for _ in 0..<3 {
                rebuildFullScaleComposition()
                precondition(fullScaleComposition.children.count == 1, "Rebuild must not retain old models")
            }
            setViewMode(.normal)
            precondition(mergedEntity?.isEnabled == true, "Normal must restore the merged tabletop model")
            setViewMode(.large)
            precondition(!hasInput(in: fullScaleComposition), "Merged presentation must not capture input")
            let workbenchTransform = workbench.transform
            setViewMode(.inside)
            precondition(insideRoot.isEnabled && !fullScaleRoot.isEnabled, "Inside must replace the distant copy")
            precondition(interiorEntity?.scale == SIMD3(repeating: StudioViewMode.large.scaleFactor * 2), "Inside must be twice Large")
            precondition(insideLightingRoot.children.count == 4, "Inside needs its inspection lights")
            precondition(mergedEntity?.isEnabled == true, "Inside must preserve the tabletop preview")
            precondition(workbench.transform == workbenchTransform, "Inside must preserve the original workbench placement")
            precondition(!hasInput(in: insideRoot), "Interior geometry must not capture input")
            returnToEditing()
            precondition(sources.map(\.transform) == transforms && sources.allSatisfy(\.isEnabled), "Return must preserve the originals")
            precondition(presentationMode == .normal && !insideRoot.isEnabled, "Return from Inside must restore Normal")
            setViewMode(.large)
            precondition(fullScaleComposition.children.count == 2, "Large must restore editable full-scale copies")
            beginMerge()
            let cancelledTask = mergeTask
            returnToEditing()
            await cancelledTask?.value
            precondition(mergedEntity == nil && appModel?.mergeState == .editing, "Cancelled results must not reappear")
            precondition(sources.allSatisfy { $0.components[InputTargetComponent.self]?.isEnabled == true }, "Input must be restored")
            let removed = sources[0]
            deleteSource(removed)
            precondition(sources.count == 1 && removed.parent == nil, "Delete must remove only the selected source")
            precondition(fullScaleComposition.children.count == 1, "Delete must update the distant composition")
            deleteSource(removed)
            precondition(sources.count == 1, "A repeated drop must not remove another source")
            setViewMode(.normal)
            print("[StudioChecks] MERGE / RETURN / CANCEL / FULL-SCALE CHECKS PASSED")
            clearSources()
        }
        print("[StudioChecks] ALL RESOURCE / SCALE / COLLISION / LIGHTING CHECKS PASSED")
    }

    private func hasReceiver(in entity: Entity) -> Bool {
        entity.components.has(ImageBasedLightReceiverComponent.self) || entity.children.contains { hasReceiver(in: $0) }
    }

    private func hasInput(in entity: Entity) -> Bool {
        entity.components.has(InputTargetComponent.self) || entity.components.has(CollisionComponent.self)
            || entity.children.contains { hasInput(in: $0) }
    }
    #endif
}
