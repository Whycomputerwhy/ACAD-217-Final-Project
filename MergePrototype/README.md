# MergePrototype — developer handoff

Updated: 2026-12-04

**Local testing constraint: do not boot or launch an Apple Vision Pro / visionOS simulator on this computer. The user reports severe slowdown and explicitly prohibited this on 2026-12-04. Use compilation and host-side file/resource checks. Simulator builds do not authorize running a simulator.**

visionOS tabletop composition prototype. Sixteen bundled USDZ assets in two groups can be arranged on a 0.4 × 0.4 m white grid with a 12% translucent white base. New objects normalize to a 0.224 m longest axis. Large presents a live 52.5× copy in the distance with the selected HDRI. **Merge generates a closed union surface, with a pure-white, double-sided material.** Return to Edit restores the original objects. Physical wall thickness is not implemented. Export saves both the unmerged composition and merged mesh as USDZ files inside one ZIP.

## Latest change: broad Inside uplighting and Normal lighting cleanup

Inside's yellow forward spotlight is replaced by four distributed warm-white/neutral point lights: three below the entry eye for upward surface gradients and one weaker overhead fill. No spotlight cone or dynamic shadow map remains. The lining is slightly rougher (0.88) with restrained near-white emission (0.018). Light separation can grow to 6 m; squared-clearance intensity now has a higher cap so the greatly enlarged interior does not inherit the old 20,000 lm ceiling. The intended result is broad readable curvature, ridges and connections rather than a yellow disk on the forward wall.

**Return to Edit from Inside still returns to Normal.** The user clarified that this is desired; the issue is suspected darkening of all objects afterward. A briefly considered retained-Inside editing flow was discarded before commit. Exit now explicitly removes PointLightComponent/legacy spotlight-shadow components and detaches the old rig children instead of only disabling their parent. After restoring original source visibility, receiver state is reapplied and parent opacity is reconciled with actual tutorial state, removing obsolete dimming while preserving a genuine active tutorial. Original materials/transforms remain intact. No normal-lighting preset or background-mode change was added.

Device Release compilation and the optimized host export suite passed without launching a simulator. Four-light placement/containment checks and 20 production-helper exit cleanups passed: no old light registrations, stale IBL receivers or parent opacity remained; source material/transform stayed unchanged. All-asset original/merged exports, dense normals and cancellation also passed. A small SceneKit architectural fixture was visually inspected for the new gradients; it is an exposure-calibrated diagnostic, not a headset screenshot. The user's exact darkening symptom has not been reproduced, so actual Normal recovery and Inside brightness still need observation on their runtime.

Current recipe, formulas, complete parameter inventory, layer/exit order, tuning and validation limits are in [Docs/PresentationTuning.md](Docs/PresentationTuning.md).

## Previous change: visible modal tutorial and full-width Edit controls

The tour's first card now prefers the right side of Objects. Its third/fourth/fifth cards sit much lower, inward beside Edit; the workbench card is also lower. Directional pointers follow these placements. Every step is clamped to the tracked view's reading cone and comfortable depth. Cards stay stable while reading/pressing buttons, but a substantial turn/walk recovers an out-of-view card. Menu/workbench centers are unaffected.

During the tutorial, a native surroundings dim preference covers passthrough, while the workbench, menus, model presentations and sky branches fade to 32% opacity. The bright tutorial is parented separately from these faded branches. Only the tutorial's Back/Next/Done/Skip/Close controls accept app interaction. Starting it ends captured manipulation and invalidates pending insertions; disabled input targets/hover, guarded handlers, disabled SwiftUI controls and consumed command tokens prevent click-through or delayed actions after dismissal. Closing restores interaction according to Merge state. Initial scene reset and background work can still complete without unlocking editing. Replay is disabled during active export/save presentation.

The Large environment selector and Merge button now fill Edit's content width; Cancel Merge/Return to Edit use the same width. Environment titles are Day environment, Night environment and Galaxy environment. Asset names and Night's rotation are unchanged.

Settings, rendering hierarchy, input/lifecycle behavior and validation limits are documented in [Docs/TutorialPresentation.md](Docs/TutorialPresentation.md). Device Release compilation passed without running a simulator. New host checks passed 135 view-cone placements, turn-away recovery, modal view/add rejection and restoration, tour navigation/replay and environment title/resource mappings. Headset observation is still needed for actual surroundings dimming, native input focus and comfort.

## Previous change: grounded, farther/taller Large and Night rotation

Large is uniformly twice its previous size (52.5× the miniature; a default model has an 11.76 m longest axis). Inside keeps its established twice-Large rule, now 105× the miniature. The horizontal center distance is three times the previous placement distance for the same composition, compensating for doubled bounds when computing that reference. It is at least 10.8 m at entry; the existing 1 m protected-workspace clearance can move an unusually wide composition farther. Large still captures its heading/entry viewpoint once and remains world-fixed while the user walks. The workbench and menu centers keep their current sizes/positions.

The complete Large composition now aligns its lowest mesh point to the floor beneath/nearest the entry viewpoint. The existing horizontal plane provider collects `.floor` anchors in all view modes, including after initial table placement is locked; it does not treat the detected table as a floor. Floor candidates use their transformed extent rectangles to rank proximity beneath the eye, rejecting planes above eye height and preferring the higher level if eligible footprints overlap. Until a floor is available, height falls back to the last known ground, initially scene Y=0. Ground refinements above 5 mm update vertical placement only; missing/removed planes retain the known ground rather than jumping to zero.

For editable originals, immutable mesh vertices (including child and mesh-instance transforms) are captured once per presentation rebuild. Only the transformed object's minimum Y is recalculated on live edits; other minima remain cached. This prevents a rotated sphere/scanned model from floating above the floor because of a loose rotated bounding box. The locked merged surface has its rotations baked into its mesh, so its axis-aligned Y bound is already exact and its dense vertices are not separately cached. The group receives one common vertical translation, preserving relative heights between objects. Floor alignment is refreshed after edits and Merge/rebuild. Contact-shadow height/fading uses the same floor and cached per-object bottom values. No opaque floor replaces the HDRI ground image.

Night now uses a fixed +90° world-Y yaw; Day and Galaxy use zero. Sky and IBL transforms are assigned together only when the current load successfully commits, so repeated selection does not accumulate rotation and older cancelled loads cannot apply an orientation. ImageBasedLightComponent.inheritsRotation is explicitly enabled so illumination follows the environment entity's rotation ([Apple API reference](https://developer.apple.com/documentation/realitykit/imagebasedlightcomponent)). The Large sky sphere grows from 60 to 180 m radius to cover the more distant composition.

Validation: device Release compilation passed, with no simulator launch. The 36-case placement regression verifies three-times reference distance, editor clearance, fixed settled XZ and floor height for negative mesh minima. Floor selection covers rotated/nearby/overlapping/overhead candidates and unavailable-floor fallback. Host RealityKit checks cover 27 rotated/raised/negative-offset box-to-floor/shadow cases, live vertical edits, fixed XZ and unchanged tabletop sources, plus actual vertex contact for a rotated sphere. Night sky/IBL yaw and repeated Night/Day/Galaxy switching were checked for matching, nonaccumulating transforms. Real-world plane availability/precision and HDRI visual alignment still require headset observation.

## Previous change: fixed-center viewer-facing menus and a quick tour

Both menus now continuously face the tracked viewer while retaining their workbench-space centers. Only their orientation changes: the workbench, source models, Large/Inside geometry and lights are unaffected. The Objects group rotates around its complete visual center rather than its old Delete pivot, so turning does not swing the whole menu into a different location. Its existing header, cards, collider targets and Delete attachment are recentered locally to preserve their previous initial positions. Edit retains its existing center/scale. Text keeps a world-up orientation, with a stable fallback at vertical viewing poles and for invalid/coincident eye positions.

FusionController retains one SceneEvents.Update subscription, queries the already-running WorldTrackingProvider and converts the last valid world eye into the palette parent's axes. No extra tracking provider, per-frame Task, billboard renderer override or head-following translation is added. Until tracking is available it uses the existing [0, 1.6, 0] fallback; tracking loss retains the last valid eye. The subscription is cancelled on stop. Delete tests use the current attachment center/orientation, including while the viewer moves during a drag; static layout values are not used as the runtime drop volume. Existing captured system pinch, release and one-clone-per-gesture handling are unchanged.

A five-card English quick tour appears on first workspace entry: Objects pickup/group switching; workbench move/two-hand transforms/Delete; Merge/Return to Edit; Large plus Inside once merged; Export of both versions. Objects and workbench get their own spatial anchors; the final three cards appear above Edit. These are facing SwiftUI attachments with a small downward pointer, not extra system windows. Exactly one card is shown at a time, with Back, Next/Done, Skip and Close. Nothing is generated, merged, exported or switched automatically, and Inside remains an explanation rather than a required action or unlock gate for the tour.

Finishing or explicitly closing/skipping persists `studio.quickTour.completed.v1` through AppStorage. A question-mark button to the left of the Edit title restarts the tour at step one at any time. The credits info button stays on the right. If the app exits mid-tour, it has not recorded completion; the next fresh launch can show the tour again. `StudioTutorial.swift` holds pure step content/navigation; AppModel owns its active state, ImmersiveView owns completion persistence/rendering, and FusionController positions the attachment above the relevant area. Merely entering Large/Inside does not open a new tutorial or window.

Validation: visionOS device Release build passed without launching a simulator. Seven host RealityKit viewpoints (including side/back and vertical poles) verified fixed world centers, front-facing/upright orientation, transformed-parent eye conversion, unchanged workbench/source transforms, preserved initial header/Delete positions and live rotated Delete hit/miss behavior. Pure tour checks covered all five steps without scene actions, Back/Next, repeated dismissal, replay and area mapping. Existing 10,000-update/single-spawn, cancellation, late-load rejection, pickup offset, scale/rotation ownership and Delete checks passed. Actual gaze/touch comfort and spatial popup readability still require headset observation.

## Previous change: compact tabletop, monumental Large and warm Inside

The working surface and newly dragged models are 80% of their previous dimensions: 40 × 40 cm and a 22.4 cm default longest axis. A zero-thickness white PBR plane with 12% opacity sits below the grid without depth writes, shadows or input targets. It participates in the workbench's existing lighting. Both menu positions move 5 cm inward; preview/card sizes and rotations remain unchanged. The object menu's square pyramid is replaced by a rectangular cuboid (raw proportions 1 : 0.6 : 0.5), retaining eight shapes. Only that USDZ resource is replaced.

Large now has 1.75× its previous actual world size, compensating for the smaller source normalization: the multiplier becomes 26.25 rather than 12. A single default object reaches about 5.88 m along its longest axis. Existing distant placement, live synchronization, floor alignment and the protected editor gap remain. Inside stays twice Large (52.5× the miniature), captures its entry pose once, and uses a golden upper-left shadow-casting spotlight, very weak warm fill and amber rim light. Its background is dark umber and its former white 0.08 emission is reduced to a warm 0.012 for stronger light/shade contrast. The rig stays world-fixed after entry. No extra UI is added.

All adjustable values, formulas, coordinate conventions, the complete parameter inventory, layer order and tuning advice are documented in [Docs/PresentationTuning.md](Docs/PresentationTuning.md); settings live together in StudioVisualSettings at the top of StudioViewMode.swift. Workbench/source roots remain scale 1. Existing system pinch, drag ownership, gaze hover, 5 cm snap release, Merge smoothing and export behavior are preserved.

Validation: device Release compilation passed. Host checks passed for the flat noninteractive 40 cm surface, three bounded/aimed Inside lights, closed cuboid and inward lining, all 16 assets plus a duplicate exported/reloaded with original materials/transforms, Merge-before/after export, dense smooth-normal export and cancellation. Interaction ownership/release/Delete checks, nine actual rotated/scaled snap cases and 36 Large placement cases passed. A single small SceneKit offscreen architectural fixture was inspected for warm directional contrast with calibrated diagnostic exposure; it is not a RealityKit/headset screenshot or brightness prediction. Headset exposure, touch comfort and shadow performance still need device observation. No AVP simulator was launched. Earlier change entries below are historical; dimensions, catalog contents and Inside lighting in this section take precedence over their original values.

## Previous change: smooth Boolean shading and bounded surface fairing

New Merge results automatically use smoother shading. The exact small-convex path previously retained face normals after geometry-only input snapshots; it now uses a 35° normal-smoothing threshold so round cylinder/cone sides blend while box edges and cylinder caps remain crisp. This changes lighting normals, not exact Boolean positions. No extra control was added.

The volumetric path retains the /160 grid and 0.5 mm floor. After validating its shared tetrahedral boundary, it applies four bounded Taubin-style cycles (0.45 / -0.47) to reduce voxel stair steps without adding triangles. Each vertex stays within 0.25 grid cells of its extracted position. Local backtracking halves unsafe moves until every triangle retains positive oriented area relative to the original; rejected passes leave the previous valid positions intact. Duplicate vertex positions are rejected. If optional fairing would create a degenerate/non-watertight result, the original extracted geometry is used. Cancellation propagates through both paths. See [Taubin's surface-fairing reference](https://research.ibm.com/publications/signal-processing-approach-to-fair-surface-design).

Geometric normals are rebuilt from the resulting triangles, with 16 adjacency smoothing passes (previously eight) and the existing outward-facing crease fallback. The live miniature, Large, inward Inside mesh and white USDZ export all derive from the same processed surface/normals. Original source models remain unchanged; Return to Edit still restores them. Existing merged results need Return to Edit and Merge again to acquire the new shading. Low-resolution source silhouettes and features below the sampling spacing can still be visible; this is not subdivision or an exact CAD reconstruction.

A static macOS diagnostic on a reconstructed 0.14 m-radius sphere retained 721,680 triangles, had no reversed faces and moved vertices at most 0.4375 mm (the quarter-cell cap). Radial-normal RMS error against the analytic sphere decreased from about 3.06° to 2.06°; volume changed by about 0.0022%. These are one-fixture host measurements, not headset rendering/performance claims. Static offscreen before/after renders were inspected for the sphere and cylinder; no AVP simulator was started. Geometry checks now cover smooth curved sides, flat caps/box edges, ripple reduction, displacement bounds and no face reversal alongside the existing thin-gap/manifold checks. The complete 16-asset and mixed-union geometry suite passed, including the 2.5 mm gap, small-scale object, uploaded RealityKit normals, Inside containment and cancellation. Export round-tripping passed with an explicit smooth-normal preservation assertion. The device Release build passed. No simulator runtime was launched.

## Credits, menu layout and model export

The right menu has a centered Edit title sized to match the apparent Objects heading, plus a small info button. Info opens an on-demand closable Credits window with ambientCG (HDRI) and Poly Haven (models) links. The object pager keeps its dots and arrows without the swipe hint. Delete no longer has the explicit outline. The Inside unlock hint is removed. The HDRI picker appears only in Large and offers Day, Night and Galaxy; the System Environment choice is no longer exposed. Make White was removed.

The complete object menu rotates 25° inward with 12° upward facing tilt around its Delete pivot; the edit menu uses the mirrored inward angle and the same tilt. Object cards, header and Delete move together. Delete tests convert the captured workbench-space grab point into the rotated target's axes. The pivot is 5 cm above the grid so the padded rotated hit volume remains above a physical desk. Source/model transforms, system pinch handling and the 5 cm object snap release rule are unchanged.

Export is available with one or more objects, before or after Merge. It freezes the tabletop composition when pressed and prepares MergeModels.zip off the main actor. Unmerged.usdz retains independently transformed source instances and their original embedded materials/textures by referencing packaged original USDZ assets (one copy per unique asset). Merged.usdz contains the white, double-sided union mesh with indexed positions and vertex normals. Both use Y-up tabletop coordinates in meters and exclude room placement, editor UI, HDRI and interaction components. If Merge already exists, its displayed mesh is reused; otherwise the standard Merge algorithm runs for the captured source geometry without changing editing mode. Merge is temporarily disabled during export preparation to avoid running both expensive jobs together. Editing can continue after the snapshot.

The system save dialog uses a transient standard window, supporting presentation from the immersive editor even on older visionOS versions. The 1 × 1 point save host dismisses after Save or Cancel; it is not a new persistent control panel. Credits and export windows open only in response to their controls, never merely from switching to Inside. Closing/cancelling export clears staged temporary files; leaving the editor cancels in-flight export requests and rejects late completions. Archive output is ZIP32 (with a size guard), with CRC checksums and USDZ-aligned 64-byte payloads; no external executable runs inside the app.

Validation: host-side RealityKit round-tripping passed for all 16 source assets plus a duplicate, including arbitrary rotations/scales, a transformed workbench, original material/texture counts and unchanged source transforms. Export before Merge and export from an existing merged result both produced reopenable USDZs. A dense mesh above 65,535 vertices verified full-width indices, volume and smooth normals. Cancelled exports removed partial files. An independent ZIP reader verified CRCs, stored encoding, unique asset packaging and 64-byte payload alignment. Existing interaction checks passed with additional rotated Delete bounds and above-table checks. The final device Release build passed. Earlier simulator-target compilation passed without validating the native dialogs. These do not establish headset touch comfort or end-to-end native dialog behavior. The attempted isolated simulator UI run was stopped and its temporary device deleted at the user's request; do not repeat it.

## Day / Night / Galaxy in 4K

The three HDRI choices are now Day, Night and Galaxy. They bundle the supplied DayEnvironmentHDRI112_4K_HDR.exr, NightEnvironmentHDRI001_4K_HDR.exr and NightSkyHDRI002_4K_HDR.exr as Day.skybox/Day.exr, Night.skybox/Night.exr and Galaxy.skybox/Galaxy.exr. All three source images are 4096 × 2048. Day is the default selection. The background loads at source resolution; image-based lighting still uses 512 × 512 cube faces. The previous System Environment choice has been removed from the menu.

FusionController now retains only one active environment preset. A replacement is committed only after its request identity/cancellation guard passes; superseded loads cannot repopulate the cache or change the displayed environment. While switching, the previous valid sky remains until the replacement is ready. Leaving HDRI Large mode for Normal, Inside or System Environment releases the active preset, sky material and IBL source references; returning reloads the selected environment. Teardown releases the same references. This removes the previous cache that retained every visited environment. Temporary overlap during loading and renderer-managed allocations can still exist.

Validation: all three new EXRs decoded and loaded as 4096 × 2048 RealityKit textures on macOS, generated 512-face HDR lighting resources and constructed inward sky materials. Menu mappings/defaults and System Environment mapping passed. Device Release and simulator Debug builds passed; bundled EXRs match the supplied originals byte-for-byte. HDRIResourceChecks.swift retains this resource check. It does not establish headset appearance or measure actual device memory release.


## Finer default Merge reconstruction

The volumetric fallback now uses max(longest dimension / 160, 0.5 mm), up from /128 with a 0.8 mm floor. This is 25% more samples along the longest dimension (20% smaller cells for ordinary compositions). No setting or extra menu was added. Small convex inputs still use the existing exact path; topology validation, white materials, cancellation, Return to Edit and interaction behavior are unchanged. This retains more of the source geometry but cannot create detail missing from the input or make sampled reconstruction exact.

A 280 mm-wide two-rail fixture with a 2.5 mm gap was incorrectly joined by the previous reconstruction. The selected default retains two separate closed components and reduces volume error from 1.73% to 0.84%. This fixture is now covered by MeshBooleanChecks, including oriented-edge, normals and duplicate-triangle checks. This is evidence for that fixture, not a guarantee that every 2.5 mm feature survives in all model sizes or orientations.

Offline macOS testing on the same overlapping chair pair compared /128, /160 and /192. Their output triangle counts were 492,636 / 824,452 / 1,269,560. Reconstruction plus interior sampling and creation of both RealityKit render meshes took approximately 2.9 / 5.1 / 9.3 seconds; process peak footprints were about 0.73 / 1.54 / 2.22 GB in this benchmark. /160 was selected to improve detail while containing the extra rendering and memory cost. These are host measurements, not Vision Pro performance claims. Fine gaps and sharp corners can still be softened by the field filtering and sample spacing.

Validation: all sixteen bundled overlapping pairs and their mixed union passed the Release geometry suite, including surface orientation/manifoldness, normals, duplicate triangles, material setup, Inside containment and cancellation. The new gap regression and a separate 70 mm object/floor-spacing regression passed. Device Release and simulator Debug app builds passed.

## Compact, unlabeled model catalog

Model names are no longer displayed; accessible labels remain. Model3D keeps its exact 92 × 66 point preview frame and 0.65 attachment scale. The transparent RealityKit cards and their collision regions are 25% narrower and shorter (74 × 68 mm → 55.5 × 51 mm). Column/row pitch is also reduced by 25% (80/75 mm → 60/56.25 mm), centered on the same left-menu X position. The SwiftUI canvas is 92 × 72 points so the unchanged preview is not cropped by the narrower hit region. No source/template normalization scale is changed.

The paging header and Delete visual use matching 177 × 54 point panels (previously 236 × 72). Their spacing follows the compact rows; Delete remains above the real table and its hit width/height shrink with its visual. Model cards retain transparent backgrounds, the same pinch-drag handling and Merge-disabled opacity. Existing interaction/Delete bounds checks passed, and device Release plus simulator Debug builds passed for this layout change.

## Transparent model cards

The catalog no longer draws black rectangular backing plates or the SwiftUI rounded card background. The existing RealityKit card mesh uses a fully transparent unlit material with depth writes disabled; its collision/input handling is retained (see the later compact layout above for current dimensions). Model3D previews remain visible, and the parent card's Merge opacity still dims that content. Header, edit controls and Delete styling are unchanged. Device Release and simulator Debug compilation passed for this appearance change.

## Eight models per group and Merge availability

Objects now contains apple, chair, table, clock, candlestick, ukulele, eraser and pen. Basic shapes now contains cube, sphere, cylinder, cone, cuboid, triangular prism, capsule and torus. Crate/elephant and pyramid/tetrahedron have been removed from the catalog and app resources. Both groups use four rows of two cards; the existing catalog layout follows the new row count. The offline shape generator now emits the eight retained shapes.

While Merge is processing and after a successful Merge, all catalog cards (Model3D previews and backing plates) use 35% opacity and have their RealityKit input targets disabled. The header is equally faded, its buttons and swipe input are disabled, and late header swipe completions cannot change pages. Return to Edit, Cancel Merge or a failed Merge restores full opacity and input. Cards attached during a Merge get the same disabled appearance immediately. Source manipulation, geometry generation and two-hand gestures are unchanged.

For this update, catalog/resource checks confirmed two groups of eight and four rows, the existing drag/transform/target-ownership checks passed, and the app compiled for device Release and simulator Debug. The Boolean algorithm is unchanged; the full geometry suite was not rerun for this catalog-only change.

## Two-hand model rotation and scale

After dragging a model onto the workbench and releasing it, use the system two-hand pinch gesture on that model: spread/bring hands together to scale; turn the hands to rotate in 3D. This applies to individual unmerged tabletop sources. Return to Edit before manipulating merged originals. Catalog pickup remains the original single targeted pinch drag. No hand-tracking distances or new ManipulationComponent are added.

ImmersiveView adds simultaneous MagnifyGesture and RotateGesture3D recognizers, filtered by StudioPlacedObject. Only released source roots receive that marker; templates, catalog cards, new copies during their first drag, distant Large copies and the Inside mesh do not. Controller ownership rejects a second object while a drag/transform is captured. Scale/rotation each capture their own baseline and use the cumulative system value, avoiding frame-by-frame compounding. Uniform root scale is limited to 0.25–3 (7–84 cm maximum extent for the normalized assets). Rotation deltas are converted into workbench axes before composing with the initial orientation.

Each recognizer has independent GestureState cancellation cleanup. Finishing translation does not cancel an ongoing rotation/scale. Finishing a transform rebases any remaining drag to the current object position. A drag that included a two-hand transform skips its ambiguous final drag-location update and cannot commit Delete; release and make a new ordinary drag to delete. Changing mode, Merge, Undo, Clear and teardown still terminate all captured operations. Live edits continue through the existing Large transform synchronization and mesh snapshot paths.

Table snapping now measures visual bounds in workbench coordinates, including rotation and scale, rather than multiplying an unrotated minimum Y. The 5 cm release rule is unchanged. ObjectSurfaceSnap and ObjectTransformSession are in InteractionSession.swift. Regression checks cover 1,000 cumulative updates without compounding, target ownership, independent releases, cancellation, scale limits and drag rebasing. ObjectTransformChecks uses actual RealityKit bounds at nine scale/rotation combinations under a translated/rotated workbench, checking contact and 5 cm release. MeshBooleanChecks includes rotated/scaled RealityKit source snapshots with a known union volume and checks the edited source transform is preserved.

The interaction regression checks, nine RealityKit snap cases and full twenty-asset Merge suite passed, including the rotated/scaled fixture. Device Release and simulator Debug compilation passed. Standard gesture recognition follows [Apple's transform-gesture sample](https://developer.apple.com/documentation/realitykit/transforming-realitykit-entities-with-gestures). Physical two-hand targeting, release feel and rotation direction still need headset testing; host checks are not a claim of verified headset interaction.

## Basic-shapes catalog

The left catalog now has Objects and Basic shapes pages, each with eight models and the same four-row layout. Pinch-drag horizontally on the catalog header to switch pages (left for shapes, right for objects), or use its arrow buttons. Cards retain their existing one-gesture drag-out behavior. Paging is deliberately restricted to the header so sideways object pickup does not also change pages. Inactive card entities are disabled, including their collision/input targets; changing pages ends any captured drag.

Basic shapes: cube, sphere, cylinder, cone, cuboid, triangular prism, capsule and torus. They are small bundled USDZ meshes, normalized through the same 0.224 m template pipeline, with white physically based materials. They support snapping, Delete, Large synchronization and Merge. The grid and Delete target do not move when changing groups. Catalog definitions and swipe thresholds live in ObjectCatalogGroup in InteractionSession.swift.

Tools/GenerateBasicShapes.swift is the offline SceneKit generator. It rounds shared seam positions before export to avoid precision cracks and writes explicit mesh geometry. Regenerate on macOS with `swiftc -parse-as-library Tools/GenerateBasicShapes.swift -o /tmp/generate-basic-shapes` then `/tmp/generate-basic-shapes MergePrototype/Resources`. All generated meshes were checked after actual RealityKit import for watertightness and expected volume. The geometry regression suite includes both catalog groups. The twenty imported overlapping pairs and combined twenty-asset union passed topology, normals, interior and material checks. Device Release and simulator Debug builds passed. Headset swipe/pickup feel still requires device testing.

## Merged triangle artifacts

The previous custom surface-net extractor split warped quads on a fixed diagonal and flipped individual triangles against an axis. It also used occupancy gradients as lighting normals. Watertightness alone missed inconsistent orientation and edges used by four faces. On the actual overlapping chair pair, the old output contained 570 non-manifold edges, 1,535 winding-conflict edges and 7,576 vertex-normal/face disagreements; this is a diagnosed mesh defect, not evidence of a RealityKit lighting failure.

VolumeUnion now uses a consistent six-tetrahedron cell decomposition, shared edge intersections, shorter internal diagonals and explicit edge-incidence/orientation validation before display. The scalar field uses fractional scanline coverage and merged winding intervals. Intersections stay away from nearly coincident Float32 endpoints. Lighting normals are rebuilt from the actual triangles, then smoothed over indexed adjacency; a crease fallback prevents normals pointing through a face. Geometry is not moved by this normal filter. That topology update used max(longest dimension / 128, 0.8 mm); the finer-default update above supersedes it, keeping roughly millimeter-scale tabletop precision while controlling the higher triangle count of tetrahedral extraction. Thin details/gaps below this spacing can still disappear; this remains an approximate reconstruction.

Diagnostics on all ten same-asset pairs found zero non-manifold edges, winding conflicts, invalid/reversed normals or duplicate triangles. Apple/chair checks also round-trip through actual RealityKit MeshResource buffers. Additional offscreen shaded renders were inspected on macOS; they are not headset screenshots. Some sampling softness/banding can remain, so do not describe the reconstruction as exact CAD-quality geometry or promise a headset frame rate from host tests. The extended MeshBooleanChecks suite now verifies these topology/normal invariants alongside the existing union, containment, interior material and cancellation checks.

Euclid remains pinned to 0.10.8. Its remote tags were checked on 2026-12-02 and this was the latest tag; upgrading the same library would not replace the app's custom surface extraction. Manifold-Swift (https://github.com/tomasf/manifold-swift) is another solid-geometry option whose manifest includes visionOS, but its C++ interoperability/dependencies need a separate integration and asset validation. It is not used by this change.

## Drag objects to Delete

A Delete rectangle is attached below the left Objects catalog. It is part of the existing world-fixed menu, not a window or an Inside popup. The Delete pivot stays 5 cm above the workbench; catalog rows and their header grow upward to leave room, keeping the target above a physical table. The SwiftUI attachment is display-only and has no collision/input target. ObjectDeleteZone shares the menu layout and supplies a padded workbench-space hit volume.

During the existing captured system drag, the latest grab location highlights the target red. Only normal finishDrag/onEnded may commit deletion, and only for that gesture's captured source. endInteraction clears the highlight and never deletes, so GestureState cancellation, scene changes, Merge, Undo and Clear cannot accidentally drop-delete an object. The existing drag movement, snap, pinch activation and async clone guards are unchanged. Removing a source updates object count, Merge availability and the distant Large composition. Duplicate release/removal requests cannot delete another source. Catalog templates/resources are retained. Merged objects remain locked as before; Return to Edit re-enables individual drag deletion.

InteractionSessionChecks now covers drop-zone bounds, separation from catalog cards/tabletop, above-table placement, additional catalog rows and drag ownership alongside the existing 10,000-update/pickup/release/cancellation checks. Debug --verify-studio additionally checks single-source deletion, repeated deletion and Large synchronization; that interactive diagnostic path remains available but unexecuted here.

## Remove stale objects from the distant Boolean presentation

RealityKit's Entity.ChildCollection is live. Calling children.forEach { $0.removeFromParent() } while iterating skips children: a standalone reproduction with two originals left one attached. The old rebuild could therefore display the Boolean result alongside leftover original copies. Large now clears the composition and shadow collections with children.removeAll() before adding the selected objects. After Merge the selected set contains only the Boolean result. Repeated Inside entry uses the same whole-collection clearing for its lights, avoiding accumulated lights.

The mistaken tabletop-hiding change has been reverted: the merged tabletop preview remains visible in Large as well as Normal/Inside. The distant Large composition alone switches from original copies to the single merged result. Return to Edit still restores the source objects. Tests/PresentationCleanupChecks.swift exercises 40 replacements across 2/3/5/10 source objects, verifies every old parent is detached, and checks shadow/light cleanup. Run with `swiftc -parse-as-library Tests/PresentationCleanupChecks.swift -o /tmp/presentation-cleanup-checks` and execute that binary.

## No duplicate Inside menu

Inside no longer creates an additional menu attachment, menu entity or near-eye panel. The existing workbench controls retain their original transforms; no new window is opened on entry. Inside lighting and geometry are unchanged.

After Merge, the tabletop displays the merged miniature and the distant Large presentation displays only its Boolean copy. Source entities remain retained for Return to Edit. Display clones explicitly enable their roots so presentation visibility is independent of the editing source. This also covers merging while already in Large.

## Large stays beyond the workbench

Large previously used a fixed world origin at z = -3.6 while multiplying each source's local position by 12. A source placed toward the near edge, or a relocated workbench, could therefore put the giant geometry back over the editor. On entering Large, placement now centers the actual scaled bounds horizontally and positions the complete footprint beyond the current workbench/menu area with a 1 m gap. Its center remains at least 3.6 m from the entry viewpoint; wide/deep compositions move farther away as needed. Original tabletop, menu, Inside and vertical transforms are preserved.

Placement captures its heading on entry and stays world-fixed. Live source transforms still synchronize at 12×; if an edit extends the giant footprint into the protected workspace area, the presentation is pushed farther along the captured heading. It is not recentered on every frame or made head-following. An empty Large view waits for the first object before positioning. The HDRI sky is parented independently so model placement never moves the panorama.

Tests/LargeViewPlacementChecks.swift checks 36 offset/size/workbench-position combinations, live-edit separation, settled-position stability and unchanged vertical alignment. Run with `swiftc MergePrototype/StudioViewMode.swift Tests/LargeViewPlacementChecks.swift -o /tmp/large-placement-checks` and execute that binary. Headset appearance still needs observation.

## Latest change: Normal / Large / Inside slider

The right panel now has a discrete three-position slider in place of the full-scale toggle. Normal shows the original tabletop, Large shows a distant 12× composition, and Inside shows the merged surface at 24×. Inside is locked until Merge completes; its endpoint is dimmed with a locked appearance. Moving toward a locked endpoint does not change the current mode. Mode changes finish any captured object drag.

Merge now also prepares a separate inward-facing mesh and an InteriorSample off the UI thread. InsideGeometry scans the closed surface, distributes candidate points across its cross-section, and compares exact point-to-triangle clearances to choose an interior location. It does not assume that the bounding-box center lies inside a concave or disconnected form. The chosen point maps to the user's current tracked device position when entering Inside. WorldTrackingProvider runs alongside plane detection; denying plane sensing does not disable device tracking. If device tracking is unavailable (including unsupported simulator configurations), placement falls back to [0, 1.6, 0].

Inside captures the entry pose once, translates the 24× model around that point, and leaves it fixed while the user turns or walks. This translates the virtual object, not the physical user or a continuously moving camera. The original workbench and its menus keep their world transforms. There is no duplicate Inside panel. Return to Edit from Inside restores Normal before releasing the merged resources. Switching to Large preserves the merged surface and returns to the original distant presentation.

Inside uses full immersion, a dark neutral backdrop, an inward-wound white rough material, three local non-shadowing point lights, and a small emissive fill (0.08) for readable recesses. Light offsets/intensity scale with available clearance. No physical thickness is added. HDRI/system background selection is retained for Large but disabled during Inside; pending HDRI loads and explicit receiver overrides are removed. Leaving Inside disables its lighting/backdrop and restores the selected Large background when appropriate. Narrow original shapes can still have narrow interiors at the fixed 24× scale.

The extended optimized macOS checks passed for actual containment, inward material creation, and all ten same-asset pairs plus a mixed composition. Concave/disconnected fixtures check that the entry point avoids an empty bounding-box center, and placement checks map the chosen point to an arbitrary eye position. Device-pose behavior, interior appearance, UI visibility and comfort still require simulator/headset observation; compilation and mesh tests do not establish these visual outcomes.

## Merge / Return to Edit

Place at least two objects, then choose Merge on the right panel. Geometry is captured in workbench coordinates, including nested entity normalization and MeshResource instance transforms. Expensive work runs in a detached task. A small progress indicator and Cancel Merge replace the button while processing. Catalog input and individual editing are disabled until cancellation or Return to Edit. The original objects remain visible during processing and are hidden only after a valid result is ready.

Euclid 0.10.8 is pinned through Swift Package Manager. Input faces are repaired and consistently oriented. Only small convex inputs (at most 512 faces total) attempt a bounded exact Boolean union. Supplied scanned meshes defeat BSP coplanarity assumptions, including a Debug assertion in Euclid/Polygon+CSG.swift; they go directly to volumetric union instead of entering that unstable path. Invalid exact results or an expired three-second exact-operation budget also use reconstruction. Volumetric union uses fractional nonzero-winding scanlines, grid filtering and a consistently oriented marching-tetrahedron boundary, with a grid spacing of max(longest composition dimension / 128, 0.8 mm). Small details and gaps below this spacing may disappear or merge. Reconstruction can produce more triangles than the source models; it is not an export-quality decimator or a promise of exact topology.

Only nonempty, watertight results are displayed. Pure-white PhysicallyBasedMaterial uses faceCulling = none, so the same zero-thickness boundary is visible from either side. This provides an interior surface view without constructing a second wall or thickness. Existing HDRI/system lighting applies to the result. Both tabletop and full-scale copies switch to the merged surface together.

Original entities, transforms, and materials are retained rather than replaced. Return to Edit removes the preview and restores input/visibility. Editing invalidates pending work; cancellation checks and a request ID prevent old results from appearing later. No drag/pinch thresholds or gesture ownership rules were changed for this feature.

Local optimized macOS RealityKit checks passed for all ten overlapping same-asset pairs and a ten-asset mixed composition. Final same-asset pair runs were about 0.1–2 seconds after routing scanned assets directly to reconstruction; these are host measurements, not AVP timing guarantees. An unoptimized Debug run took about 20 seconds for the apple pair, versus roughly 1 second optimized. The shared Xcode scheme therefore uses Release for Run. Debug is retained for Test/Analyze and can be selected manually for step debugging or --verify-studio diagnostics; optimized stepping has limitations. Full-scale/headset appearance and frame rate still need device testing.

## Interaction

The left catalog uses individually placed SwiftUI Model3D cards. Each card has one transparent RealityKit backing target and one exact, non-overlapping collision target. The SwiftUI card is display-only; a single targeted system DragGesture owns catalog pickup and source translation. Separate simultaneous system scale/rotation gestures apply only to released tabletop sources. There are no hand-distance thresholds, low-level SpatialEventGesture handlers, invisible estimated grid overlays, or timed re-grab delays.

The shared drag explicitly uses `handActivationBehavior(.pinch)` for both catalog cards and placed objects. SwiftUI's default `.automatic` also recognizes direct touch-and-drag, which allows an open hand to push/drag nearby objects. Do not revert to automatic activation or restrict input to indirect-only: direct and indirect pinch should both remain available. Gaze hover highlights a target without moving it.

Dragging a card starts one InteractionSession. It requests at most one clone for the entire gesture. If the system supplies a hand pose, that pose is converted through EntityTargetValue into workbench meters. Otherwise the simulator's normal 3D gesture location is used. A new instance has no input target until release. Gaze changes cannot change the session's target.

Releasing or cancelling clears the session. A model that finishes loading after its creating gesture has ended is discarded rather than appearing unexpectedly. Existing objects preserve their original grab offset. Their visual bottoms snap within 5 cm of the grid. Changing immersion mode, clearing, undoing, or leaving the view also ends the current interaction.

The right SwiftUI panel contains the Normal / Large / Inside slider, Merge / Return to Edit, Export, Undo (delete last), and Clear. Its HDRI menu appears only in Large and offers Day / Night / Galaxy. It remains beside the grid.

## Assets and collisions

Every cached template has a scale-1 interaction root and a separate centered geometry child normalized to 0.224 m maximum extent. The root owns one fitted box collision. Do not place a fixed 0.30 m collision box on an arbitrarily scaled imported USDZ root: its effective world size can be enormous or tiny.

Each asset has one shared in-flight load task. Two startup warmup lanes prepare the templates without convex-mesh collision generation; concurrent requests for the same asset share the same task. A card preview and a workbench instance must never share a cache entry normalized for different target sizes.

Imported input, collision, hover, physics, manipulation, and image-light receiver components are stripped from the geometry. Authored visual materials remain intact. Full-scale presentation clones are also stripped of all interaction components, so they cannot capture pinch or gaze targeting.

## Lighting

HDRI images are copied inside Day.skybox, Night.skybox, and Galaxy.skybox. They are loaded explicitly from the bundled EXR URLs. The equirectangular image is used both for an inward-facing unlit sky sphere and for generated HDR cubemap lighting.

The IBL source is a separate, enabled entity under the scene root. It is not under the full-scale root that is disabled in mixed mode. Only entities with actual ModelComponents receive explicit HDRI lighting, and only when full-scale view, an HDRI background, and a valid environment resource are active. Leaving the HDRI background removes those receiver overrides and restores system lighting. There is no artificial floor plane covering the panorama.

Full-scale model leaves now carry GroundingShadowComponent. Because the panorama has no local planar floor to receive a contact shadow, each displayed source also gets a non-interactive, transparent radial shadow footprint at floor height. Footprints follow live x/z bounds and fade quadratically as the object rises, disappearing at 1.5 m. These are lightweight visual contact cues, not physically traced shadows or reconstructed HDRI ground. The sky never casts or receives grounding shadows.

The model transform is world-relative, not head-locked: there is no per-frame device/head pose update that repositions the full-scale composition. visionOS updates the viewing cameras automatically as the person moves, providing different views around the stationary model.

System Environment uses mixed immersion with immersiveEnvironmentBehavior(.coexist) on visionOS 26+. Full-scale models and the editor stay at the same scene transforms while Apple's user-selected environment remains visible. This mode hides the custom panorama and approximate shadow footprints, cancels pending HDRI loads, and removes custom IBL and receiver overrides. Native grounding shadows remain enabled. Returning to an HDRI selects full immersion and reloads the selected HDRI. The system option is omitted on older visionOS versions.

The former Background → System Environment menu route is no longer exposed. The internal system case remains for compatibility; an Apple environment can still be selected outside the app through Home View → Environments. Adjust immersion using the Digital Crown. The app requests coexistence; it does not programmatically select or download a particular Apple scene. Without an active system environment, mixed immersion shows passthrough. Apple may decline the coexistence preference. The normal editor also permits a user-selected system environment to coexist while in mixed mode.

## Files

- MergePrototype/ImmersiveView.swift — paged cards, control attachment, filtered drag/scale/rotation gestures and cancellation cleanup.
- MergePrototype/InteractionSession.swift — catalog definitions, drag identity, transform ownership/baselines and snap math.
- MergePrototype/FusionController.swift — canonical template loading, fitted collisions, drag transforms, plane placement, full-scale copies, HDRI.
- MergePrototype/MeshBoolean.swift — value-only geometry snapshots, input repair, bounded exact Boolean union and fallback selection.
- MergePrototype/VolumeUnion.swift — volumetric union, manifold tetrahedral boundary extraction and geometry-based smooth lighting normals.
- MergePrototype/RealityMeshBridge.swift — nested RealityKit mesh extraction, white double-sided result creation.
- MergePrototype/StudioExport.swift — frozen source/mesh snapshots, USDZ composition and white mesh writing, aligned ZIP packaging.
- MergePrototype/InsideGeometry.swift — interior-point sampling, clearance estimation, entry translation and merged geometry metadata.
- MergePrototype/StudioViewMode.swift — three view modes, centralized visual settings, scales and Inside availability.
- MergePrototype/StudioTutorial.swift — five explanatory steps, spatial area mapping and navigation without scene-action requirements.
- MergePrototype/AppModel.swift — observable scene/UI state and edit commands.
- MergePrototype/MergePrototypeApp.swift — required bootstrap, on-demand credits/save windows and mixed/full ImmersiveSpace.
- Tests/InteractionSessionChecks.swift — drag/transform ownership, baselines, limits, releases, cancellation, paging and Delete regression checks.
- Tests/ObjectTransformChecks.swift — rotated/scaled RealityKit bounds and 5 cm table release.
- Tests/StudioExportChecks.swift + run-export-checks.sh — real asset/material round-trips, merged export, dense indices and cancellation.
- Tests/MeshBooleanChecks.swift + run-boolean-checks.sh — macOS geometry, real USDZ, rendering-resource and cancellation checks.
- Packages/RealityKitContent — retained Reality Composer Pro package.
- TossGameController.swift — excluded legacy file; do not reactivate.

## Verification

Open MergePrototype.xcodeproj and run the MergePrototype scheme.

Run the framework-independent regression checks from this directory:

```sh
swiftc -o /tmp/merge-session-checks MergePrototype/StudioViewMode.swift MergePrototype/InteractionSession.swift Tests/InteractionSessionChecks.swift
/tmp/merge-session-checks
```

Check the explanatory tour and fixed-center menu transforms (the latter uses host RealityKit, not a simulator):

```sh
swiftc MergePrototype/StudioTutorial.swift Tests/StudioTutorialChecks.swift -o /tmp/merge-tutorial-checks
/tmp/merge-tutorial-checks
swiftc MergePrototype/StudioViewMode.swift MergePrototype/InteractionSession.swift Tests/MenuFacingChecks.swift -o /tmp/merge-menu-facing-checks
/tmp/merge-menu-facing-checks
```

Check tutorial visibility/recovery, modal AppModel guards and environment labels:

```sh
swiftc MergePrototype/StudioViewMode.swift MergePrototype/InteractionSession.swift MergePrototype/StudioTutorial.swift MergePrototype/AppModel.swift Tests/TutorialPresentationChecks.swift -o /tmp/tutorial-presentation-checks
/tmp/tutorial-presentation-checks
```

Check Large placement, measured-floor selection and host geometry/sky transforms:

```sh
swiftc MergePrototype/StudioViewMode.swift Tests/LargeViewPlacementChecks.swift -o /tmp/large-placement-checks
/tmp/large-placement-checks
swiftc MergePrototype/StudioViewMode.swift MergePrototype/InteractionSession.swift MergePrototype/StudioTutorial.swift MergePrototype/AppModel.swift Tests/LargeGroundingChecks.swift -o /tmp/large-grounding-checks
/tmp/large-grounding-checks
```

Check snapping against actual RealityKit visual bounds on macOS:

```sh
swiftc -parse-as-library MergePrototype/StudioViewMode.swift MergePrototype/InteractionSession.swift Tests/ObjectTransformChecks.swift -o /tmp/merge-transform-checks
/tmp/merge-transform-checks
```

Check the bundled HDRI textures and lighting on macOS 26+:

```sh
swiftc -parse-as-library MergePrototype/StudioTutorial.swift MergePrototype/AppModel.swift MergePrototype/StudioViewMode.swift MergePrototype/InteractionSession.swift Tests/HDRIResourceChecks.swift -o /tmp/merge-hdri-checks
MERGE_HDRI_DIRECTORY="$PWD/MergePrototype/Resources" /tmp/merge-hdri-checks
```

Run model-export checks on the host without launching a simulator:

```sh
bash Tests/run-export-checks.sh
```

Run geometry checks on macOS 15+ (downloads the pinned Swift package on first use):

```sh
bash Tests/run-boolean-checks.sh
```

These check exact overlapping/identical/touching unions, reversed winding, reconstructed volume and surface area, removal of contained surfaces, separated components, all sixteen current RealityKit USDZ pairs, a mixed sixteen-model union, double-sided material setup, preservation of imported transforms, and cancellation.

The geometry suite additionally checks Inside unlock behavior, 24× versus 12× scale, concave/disconnected entry points, device-relative placement math, independent ray containment against all merged asset pairs, and inward lighting material settings. It was run in Release for this update. The earlier Merge-only suite passed Debug as recorded below.

For this Inside update, the extended standalone suite passed Release, and the final app compiled for visionOS device in Release and simulator in Debug. Existing InteractionSession regression checks passed unchanged. The earlier Merge-only suite had also passed Release and Debug, with device/simulator Release builds verified at that point.

In a Debug build, launch with --verify-studio to run bundled-resource checks in the simulator. It checks all sixteen current normalized USDZ templates, reports clone timings, loads all three HDRI lighting resources, checks IBL receiver wiring, ensures full-scale copies cannot receive input, and verifies lighting overrides are removed in mixed mode. It also exercises Merge, Return to Edit, cancellation, original-transform restoration, Large/Inside mutual exclusion, miniature visibility restoration, visible Large clones, Inside scale/lights, workbench placement preservation, and return from Inside to Normal. Results are printed with [StudioChecks]. This simulator-only diagnostic path is available but has not been executed for this change; the standalone macOS geometry checks were executed for the earlier geometry update.

These checks verify state and resource correctness. They do not substitute for headset pinch/release testing. Do not describe a successful compilation as proof that interaction feels correct.

## Plane placement

A classified table supplies world position and height once. Its arbitrary local rotation is not copied to the UI. Placement is frozen while manipulating or after objects exist. Without a detected table, the fallback is [0, 0.72, -0.9]. Viewer-relative plane ranking/extent fitting remains future work.

