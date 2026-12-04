# Tutorial presentation and modal input

The five explanatory steps retain their existing text/navigation and first-run completion key. Step one prefers the right side of Objects; steps three through five prefer the lower-left side of Edit at nearly its center height. Workbench has a lower central card. Left/right/down pointers identify the relevant area without an extra system window.

`StudioTutorial.Layout` is the authoritative settings block. Preferred positions are measured in workbench meters, then converted into the tracked view's coordinates. The initial position is clamped to a 25° horizontal / 16° vertical reading cone with 0.65–1.15 m forward depth. A card remains fixed while comfortably visible. A substantial turn or walk (40° horizontal / 32° vertical; depth outside 0.45–1.55 m) recovers it into that reading cone. The first valid device pose and an actual workbench relocation also refresh placement. Orientation faces the viewer continuously; the workbench and both menu centers do not follow the head.

| Setting | Value | Purpose |
| --- | --- | --- |
| objectOffset | (0.23, 0.04, 0.07) m | Right of Objects, near its height |
| workbenchPosition | (0, 0.20, 0.08) m | Low central workbench explanation |
| editOffset | (-0.18, 0.035, 0.12) m | Inward/lower beside Edit |
| minimumDepth / maximumDepth | 0.65 / 1.15 m | Readable forward placement |
| horizontalAngle / verticalAngle | 25° / 16° | Initial center cone |
| recoveryHorizontalAngle / recoveryVerticalAngle | 40° / 32° | Hysteresis avoids a constantly chasing panel |
| recoveryMinimumDepth / recoveryMaximumDepth | 0.45 / 1.55 m | Recover after walking too close/far |
| surroundingsDim | 0.62 | Native full-surround passthrough dim preference |
| sceneOpacity | 0.32 | Fade non-tutorial virtual content while focused |

The tutorial attachment is now a sibling of the workbench under the scene root. This is deliberate: the workbench, distant model branch, Inside lining and both sky branches receive the temporary opacity, while the tutorial keeps full opacity. Existing geometry, per-card merged opacity, materials/textures, IBL settings and view mode remain intact. Passthrough uses SwiftUI's native [preferredSurroundingsEffect](https://developer.apple.com/documentation/swiftui/view/preferredsurroundingseffect(_:)) with [dim(intensity:)](https://developer.apple.com/documentation/swiftui/surroundingseffect/dim(intensity:)); the operating system controls whether/how it honors this preference. In full immersion, fading the sky/model branches darkens the virtual surroundings. This is a modal fade rather than destructive edits to each material. The bright card can therefore be kept readable in Normal, Large and Inside.

Opening the tour ends captured drags/two-hand transforms, invalidates non-gesture insertion revisions and disables native input targets/hover on cards and sources. SwiftUI catalog and Edit controls are disabled and excluded from hit testing; Credits gets the same treatment if already open. Controller entry points reject manipulation, creation, deletion, Merge and Export while active. Both pending insertion paths recheck tutorial state after loading. User command tokens arriving during the modal are consumed without executing, so closing it cannot replay an accidental action. The initial reset path remains available for scene initialization.

AppModel's view-mode and asset-add methods also reject modal requests. The environment picker's binding refuses late changes, error alerts are deferred, and a prepared export dialog waits until the tour closes. Replay is unavailable while an export/save dialog is active. Existing background geometry work can finish; its state changes cannot re-enable editing because input restoration is always gated by tutorial and Merge state. Closing/Skip/Done removes the temporary branch opacity and restores input/hover according to the current Merge state. No action is required to advance any step.

The Large environment selector uses an explicit full-width Menu label, and Merge/Cancel Merge/Return to Edit use full-width button labels. Display titles are `Day environment`, `Night environment`, and `Galaxy environment`; asset/resource identifiers and Night's +90° yaw keep their original mappings.

Validation: device Release compilation passed without launching a simulator. 135 translated/rotated view-cone cases passed, covering behind-user and distant preferences, stable in-cone placement and turn-away recovery. Actual AppModel methods rejected modal view/add requests and accepted them after dismissal. Navigation/replay and environment display/resource mappings passed. Native gaze/touch focus, surroundings dimming and spatial readability need headset observation; host math/component checks cannot establish those visual/input outcomes.
