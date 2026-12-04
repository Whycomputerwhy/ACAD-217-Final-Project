# Tabletop scale and classical Inside lighting

For the later modal tutorial dimming, adaptive card placement, and temporary input lock, see [TutorialPresentation.md](TutorialPresentation.md). The scene fade is separate from the lighting/material controls below.

Subsequent menu update: the menus now face the tracked viewer around fixed visual centers. Static tilt remains only the initial/fallback pose used to derive the Objects center. See the latest README change entry for viewer-facing transforms, dynamic Delete bounds and the five-step tutorial.

## Visual intent

The editor is a compact 40 cm square with a faint white wash behind its grid. Newly created objects have a 22.4 cm longest axis; preview cards retain their previous size. The distant Large composition now grows to 3.5× the historical world size despite the smaller editor models (twice the previous 1.75× setting), with three times the previous horizontal viewing distance. Its true lowest mesh point sits on detected ground near the entry viewpoint. Inside remains twice Large.

Inside uses golden light from high left, weak warm fill and an amber edge light against a dark umber background. Broad planes should read as illuminated masses with darker recesses, rather than a uniformly glowing white cavity. No bloom, noise, texture, animation or exposure post-process is added. This is a local lighting treatment; its appearance depends on the merged shape, surface normals and entry direction.

## System breakdown

| Stage | Visible role | Inputs | Process | Output | Feeds into |
| --- | --- | --- | --- | --- | --- |
| Editor sizing | Smaller physical workspace | Baseline dimensions, editorScale | Multiply mesh/normalizer dimensions; leave roots at scale 1 | Meter-sized grid and sources | Drag/snap, Boolean, export |
| White wash | Makes the working area legible | Surface opacity, roughness, width | Flat transparent white PBR plane below grid; no depth writes | Subtle lit background | Existing workbench HDRI/system lighting |
| Distant composition | Monumental presentation | Source bounds, largeHeightMultiplier, previousLargeGrowth, editorScale | Compensated magnification, three-times prior distance and bounds clearance | Distant Large copy | Ground alignment, HDRI and shadows |
| Ground alignment | Stable footing | Floor extent rectangles, entry eye, cached mesh vertices/minima | Select nearby floor; translate the complete group so its lowest vertex touches ground | Grounded Large and matching shadows | Final presentation |
| Night orientation | Rotated initial panorama | HDRI.yaw | Assign identical yaw to the sky and rotation-inheriting IBL | +90° Night backdrop/lighting | Native PBR illumination |
| Interior geometry | Physically readable cavity | Existing closed Boolean surface and InteriorSample | Invert winding/normals; white rough material | Inward-facing lining | Warm rig and shadows |
| Entry frame | Stable lighting relative to the form | Current eye position and horizontal entry heading | Capture translation/yaw once per entry | Fixed world-space rig | All three lights |
| Warm key | Principal bright planes and shadows | Clearance, key palette, cone/aim | One upper-left spotlight with a two-sided shadow map | Directional gold illumination | PBR lining |
| Fill and rim | Readable shade and amber edges | Clearance, fill/rim palette | Two much weaker point lights | Secondary form cues | PBR lining |
| Background/emission | Quiet backdrop, minimum recess readability | Umber background, small warm emission | Inward unlit sky plus low lining emission | Dark surround with restrained shadow floor | Native RealityKit rendering |

## Formula map

All geometric coordinates are meters, Y-up. The grid lies in workbench XZ; the workbench and each source root retain scale 1. The lighting frame starts at the entry eye position, with +X to the right, +Y up, -Z along the entry's horizontal heading. It then remains world-fixed. There is no time variable, random seed, simulation or head-following update.

```
width = originalWorkbenchWidth × editorScale = 0.40 m
modelExtent = originalModelExtent × editorScale = 0.224 m
normalizerScale = modelExtent / importedLongestAxis
gridPitch = width / gridDivisions = 0.04 m
menuInset = (originalWorkbenchWidth − width) / 2 = 0.05 m
largeGrowth = previousLargeGrowth × largeHeightMultiplier = 3.5
largeScale = originalLargeScale × largeGrowth / editorScale = 52.5
insideScale = largeScale × insideToLarge = 105
actualLargeExtent = 0.224 × 52.5 = 11.76 m (single default object)
previousDistance = max(centerDistance, deskEdge + gap + projectedHalf / largeHeightMultiplier)
largeDistance = max(previousDistance × distanceMultiplier, deskEdge + gap + projectedHalf)
largeRootY = selectedFloorY − minimumTransformedMeshY
shadowRootY = minimumTransformedMeshY
nightYaw = +π/2; dayYaw = galaxyYaw = 0
c = InteriorSample.clearance × insideScale
spread = min(lightSpreadLimit, c × lightSpreadFraction)
baseLumens = clamp(lumensPerClearanceSquared × c², minimumLumens, maximumLumens)
lightPosition = entryEye + entryYaw × (light.offset × spread)
lightLumens = baseLumens × light.strength
lightReach = max(minimumLightReach, insideBoundsDiagonal × lightReachFactor)
keyDirection = normalize(keyTarget × c − key.offset × spread)
```

`c` is the radius of local interior clearance around the selected entry point. All light offsets stay below `0.5c` at the defaults, avoiding a fixed minimum spread that could place lights outside a narrow cavity. Squared-clearance intensity compensates approximately for inverse-square illumination when the object scale changes, with brightness bounds. Large placement still protects a conservative half-meter workbench/menu envelope and leaves a 1 m gap; larger footprints move farther away as needed. The base centerDistance is 3.6 m before the new three-times distance multiplier; minimum initial center distance is therefore 10.8 m. Ground candidates are horizontal floor extent rectangles near/beneath the captured entry eye, not the distant model footprint. Initial fallback height is zero; later missing detections retain known ground. Per-object minima are recomputed only for an edited object; the complete group translates together. Plane refinements below 5 mm are ignored.

The lighting/material pipeline uses native PBR shading and native color conversion/tone mapping. Background is opaque. The workbench white plane uses standard transparent blending and disabled depth writes; the grid remains above it. Warm lining emission adds a small floor to the shadows rather than replacing the lights.

## Complete variable inventory

All new runtime art controls are together in `StudioVisualSettings` near the top of `StudioViewMode.swift`. Ranges below are tuning guidance, not UI limits. Derived values above are intentionally not independent controls.

| Parameter | Group | Default | Useful range / units | Visible effect / consumer |
| --- | --- | --- | --- | --- |
| originalWorkbenchWidth | Composition baseline | 0.5 | m; historical baseline | Source for workbenchWidth and menuInset |
| originalModelExtent | Composition baseline | 0.28 | m; historical baseline | Source normalizer |
| editorScale | Composition | 0.8 | 0.6–1 | Workbench/source size together; Large compensation |
| originalLargeScale | Composition baseline | 12 | ratio; historical baseline | Source for largeScale |
| previousLargeGrowth | Composition baseline | 1.75 | Historical ratio | Previous actual Large growth |
| largeHeightMultiplier | Composition | 2 | 1–3 ratio | Uniform new enlargement; reference footprint compensation for distance |
| largeSkyRadius | Composition | 180 | m; keep beyond farthest geometry | Large panorama sphere coverage |
| LargeViewPlacement.centerDistance | Placement baseline | 3.6 | m | Prior minimum distance before tripling |
| LargeViewPlacement.distanceMultiplier | Placement | 3 | 1–5 ratio | Horizontal center distance versus previous composition placement |
| LargeViewPlacement.workbenchHalfExtent | Placement | 0.5 | m | Conservative editor/menu protection envelope |
| LargeViewPlacement.gap | Placement | 1 | m | Minimum additional separation from editor |
| LargeViewPlacement.floorUpdateTolerance | Placement | 0.005 | m | Ground refinement threshold |
| AppModel.HDRI.yaw | Environment | Night +π/2, others 0 | Radians | Synchronized sky/IBL orientation |
| insideToLarge | Composition | 2 | 1–3 | Inside magnification relative to Large |
| gridDivisions | Grid | 10 | 5–20 integer | Number of intervals across width |
| gridLineWidth | Grid | 0.00096 | 0.0005–0.002 m | Line width |
| gridLineThickness | Grid | 0.0005 | 0.0002–0.001 m | Line geometry thickness |
| gridLineHeight | Grid | 0.00075 | m | Center of grid lines; keep top at snap height 0.001 m |
| gridMajorInterval | Grid | 5 | 1–10 integer, >0 | Period of stronger lines |
| gridMajorOpacity | Grid | 0.78 | 0–1 | Major grid visibility |
| gridMinorOpacity | Grid | 0.46 | 0–1 | Minor grid visibility |
| surfaceHeight | Surface | 0.0002 | m; above origin, below grid | White plane placement, avoids coplanar flicker |
| surfaceOpacity | Surface | 0.12 | 0.05–0.25 | Strength of white wash |
| surfaceRoughness | Surface | 0.9 | 0.7–1 | Diffuse rather than glossy white wash |
| backdropRGB | Inside material | (0.025,0.016,0.010) | sRGB 0–1 per channel | Dark warm surround |
| liningRoughness | Inside material | 0.82 | 0.6–1 | Broad, soft highlights on white lining |
| emissionRGB | Inside material | (1,0.72,0.5) | sRGB 0–1 per channel | Warm shadow floor |
| emissionIntensity | Inside material | 0.012 | 0–0.03 | Minimum recess visibility; too high flattens contrast |
| key.offset | Lighting | (-0.65,0.85,0.35) | Spread multiples; keep length × lightSpreadFraction <1 | High-left key position |
| key.rgb | Lighting | (1,0.76,0.5) | sRGB 0–1 per channel | Golden principal illumination |
| key.strength | Lighting | 1.4 | 0.5–2 | Main light brightness relative to baseLumens |
| fill.offset | Lighting | (0.6,-0.12,0.2) | Spread multiples; same containment rule | Low-right fill position |
| fill.rgb | Lighting | (1,0.9,0.75) | sRGB 0–1 per channel | Restrained warm fill |
| fill.strength | Lighting | 0.07 | 0.02–0.15 | Shadow readability; key/fill default intensity ratio 20:1 |
| rim.offset | Lighting | (0.35,0.5,-0.7) | Spread multiples; same containment rule | Forward-right amber light position |
| rim.rgb | Lighting | (1,0.49,0.22) | sRGB 0–1 per channel | Amber edge tint |
| rim.strength | Lighting | 0.28 | 0.1–0.5 | Secondary edge separation |
| lightSpreadFraction | Lighting layout | 0.42 | 0.2–0.6; respect offset containment | Separation of lights around entry point |
| lightSpreadLimit | Lighting layout | 1.6 | 0.5–3 m | Caps light separation in very large interiors |
| lumensPerClearanceSquared | Lighting exposure | 1200 | 500–2000 lm/m² | Brightness as cavity size changes |
| minimumLumens | Lighting exposure | 50 | 0–100 lm | Small-cavity brightness floor |
| maximumLumens | Lighting exposure | 20000 | 10000–40000 lm | Large-cavity brightness cap before per-light strength |
| lightReachFactor | Lighting layout | 1.25 | 1–2 × bounds diagonal | Attenuation reach across whole model |
| minimumLightReach | Lighting layout | 2 | 1–4 m | Minimum local attenuation radius |
| keyTarget | Lighting direction | (0,0.12,-1) | Clearance multiples; noncoincident with key | Slightly elevated forward focus |
| keyInnerAngle | Lighting direction | 32 | 20–45 degrees | Bright center of key beam |
| keyOuterAngle | Lighting direction | 62 | 50–90 degrees, >inner | Beam falloff width |
| keyCastsShadows | Lighting/performance | true | Boolean | One shadow map for structural depth; fill/rim do not cast shadows |

The cuboid is an offline asset: `GenerateBasicShapes.swift` defines its raw width/height/depth as 1/0.6/0.5 m with zero chamfer. The template pipeline normalizes it to a longest axis of 0.224 m. It replaces the square pyramid without changing the eight-card group count. Preview sizes, fixed menu centers, pinch activation, source scale limits and the 5 cm snap release threshold retain their existing settings.

## Layer / execution order

1. Build the noninteractive translucent plane, then its 22 grid lines and unchanged menu attachments. Plane Y=0.2 mm; lines span Y=0.5–1 mm. Their root has no rescaling.
2. Load/normalize assets; catalog dragging creates one source per captured pinch gesture as before.
3. Large builds 52.5× copies and captures canonical vertices for editable originals. It triples the previous bounds-based distance, selects the user-side detected floor, aligns its lowest mesh point and contact shadows, and applies HDRI lighting. Night rotates the sky and IBL together +90°. Live edits update only the edited object's minimum before realigning the group. The merged mesh remains locked and uses its exact axis-aligned Y bound.
4. Merge retains the original sources and prepares outward and inward versions of the same closed surface.
5. Inside entry enables the inward version/backdrop, captures eye position and yaw, clears the previous light collection and installs one key plus two point lights. The key casts shadows with no shadow-map face culling, appropriate to a zero-thickness shell.
6. Turning/walking changes viewing perspective naturally; neither model nor lights follow the head. Leaving Inside disables the rig/backdrop and restores the selected Large environment when appropriate. No new menu/window appears.

## Implementation

- `StudioViewMode.swift`: authoritative art controls, derived dimensions and magnification.
- `FusionController.swift`: mesh sizing, grid, menu positions, entry-pose capture and light installation. Header/cards are positioned relative to the moved Objects pivot so Delete, cards and header stay aligned.
- `RealityMeshBridge.swift`: flat white surface, warm backdrop, inward material and three-light rig. All are free of input/collision targets.
- `InteractionSession.swift`: cuboid catalog mapping and inset Objects pivot. No gesture algorithm changes.
- `Tools/GenerateBasicShapes.swift`, app resources and Xcode resource list: cuboid replaces pyramid. Other seven USDZ binaries are unchanged.
- `Tests/StudioExportChecks.swift`: actual RealityKit component construction, light containment/aim under entry transforms, cuboid dimensions/closedness, inward material and original export checks.

## Tuning guide

If Inside is too dark, raise `fill.strength` from 0.07 toward 0.10 first; raising `emissionIntensity` toward 0.02 is a secondary option but reduces contrast everywhere. If too orange, move the key's green/blue toward 0.85/0.65 and the rim's blue toward 0.35. If the illuminated area is too concentrated, widen `keyOuterAngle` before increasing lumens. Change `keyTarget` to move the focal patch. Keep light offsets within the clearance sphere. Disable `keyCastsShadows` if a dense merged surface makes its shadow pass too costly on hardware.

`largeGrowth` is now derived from `previousLargeGrowth × largeHeightMultiplier` independently of `editorScale`; Inside follows Large through `insideToLarge`. `distanceMultiplier` operates on the previous-size reference footprint so a larger composition also receives the intended distance increase. Raising source/template size alone would undo this separation. Increasing grid thickness requires adjusting snap height with its top; opacity changes do not.

## Validation notes

The visionOS device Release build passed without launching a simulator. Pure interaction checks passed, including 10,000 drag updates/one spawn, cancellation, late-load rejection, pickup offsets, rotated Delete bounds and simultaneous transform ownership. Thirty-six Large placement cases now include the new 11.76 m default and 36 m wide fixture, live-edit separation, fixed settled placement and floor alignment.

Host RealityKit surface/light/material checks passed across clearance radii of 1 cm, 0.5 m, 3 m and 20 m, including transformed rig containment and key aim. Actual imported cuboid dimensions, closed geometry and original-material all-asset export round-tripping passed. The existing dense-mesh, Merge-before/after and export cancellation checks also passed. Nine actual RealityKit snap fixtures passed. A 512 × 384 SceneKit offscreen architectural fixture showed warm principal planes, amber edges and strong column shadows after diagnostic-only exposure calibration (−8 EV); SceneKit lighting/exposure differs from RealityKit, so this is a qualitative composition check rather than a prediction of application brightness. Compilation/host checks cannot establish headset comfort, actual interior exposure or shadow performance. An isolated dense/concave interior can still require lighting adjustment; no wall thickness or indirect bounce simulation is introduced.

The later grounding update also passed actual rotated-sphere vertex contact, 27 host box/shadow floor placements, live-edit/floor-height translation, negative/off-center geometry minima and synchronized +90° Night sky/IBL transforms. These are host geometry/component checks, not a headset frame-rate or real-floor-detection guarantee.
