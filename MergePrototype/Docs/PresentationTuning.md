# Tabletop scale and Inside structure lighting

For modal tutorial dimming, adaptive card placement and temporary input lock, see [TutorialPresentation.md](TutorialPresentation.md). Its focus fade is separate from the light/material controls below.

## Visual intent

The editor is a 40 cm grid with a faint white base; new objects have a 22.4 cm longest axis. Large is a distant, grounded 52.5× presentation; Inside uses an inward-facing white shell at 105×. Inside should make the object's internal curvature, ridges and connections readable as an enclosing space. Broad overlapping light from below replaces the previous yellow forward spotlight. Warm-white and near-neutral tints keep the lining recognizable as white.

Return to Edit from Inside **still returns to Normal**. The user clarified that this mode change is correct; the concern is all objects becoming dark afterward. Do not retain the Inside environment/snapshot as an editing backdrop. The fix explicitly clears the interior light registrations and restores Normal receiver/focus state after the original objects become visible.

## System breakdown

| Stage | Visible role | Inputs | Process / formula | Output | Feeds into |
| --- | --- | --- | --- | --- | --- |
| Editor sizing | Compact workspace | Baseline dimensions, editorScale | Scale geometry/normalizers; retain meter-scale roots | 0.4 m grid, 0.224 m sources | Drag/snap, Merge, export |
| White wash | Legible working area | Opacity/roughness/width | Flat transparent lit plane below grid; no depth writes | Subtle white background | Workbench lighting |
| Large | Monumental distant composition | Source bounds, scale, entry viewpoint, floor extents | 52.5×; triple previous reference distance; align lowest actual point to floor | Grounded distant models and matching shadows | Selected HDRI |
| Inside shell | Readable inner surfaces | Closed union and InteriorSample | Invert winding/normals; rough white material | Inward lining | Four local lights |
| Entry frame | Stable environmental lighting | Entry eye and horizontal heading | Capture translation/yaw once; positions in meters | World-fixed rig | All lights |
| Lower wash | Broad upward form cues | Three low offsets, warm-white/neutral palettes | Three omnidirectional point lights; no spotlight cone | Overlapping curved-surface gradients | White PBR lining |
| Upper fill | Readable lower/recessed surfaces | Weaker upper offset | Fourth point light | Low-contrast fill without flattening the main wash | Lining |
| Background/emission | Quiet surround and readable recesses | Warm-gray backdrop, low emission | Unlit inward sky plus tiny near-white lining emission | Shadow floor | Native PBR rendering |
| Exit cleanup | Initial Normal appearance after inspection | Interior rig, original source subtree, focus state | Remove light components/entities, clear explicit IBL receivers, reconcile parent opacity | Normal/system illumination with unchanged materials | Editing |

## Formula map

Coordinates are meters, Y-up. Workbench XZ is the grid plane. Interaction roots remain scale 1. The Inside lighting frame starts at the entry eye: +X right, +Y up, -Z along the captured horizontal heading. The rig/model stay world-fixed while the user turns or walks. There is no animation, random seed or head-following light.

```
width = originalWorkbenchWidth × editorScale = 0.4 m
modelExtent = originalModelExtent × editorScale = 0.224 m
normalizerScale = modelExtent / importedLongestAxis
gridPitch = width / gridDivisions = 0.04 m
menuInset = (originalWorkbenchWidth − width) / 2 = 0.05 m
largeGrowth = previousLargeGrowth × largeHeightMultiplier = 3.5
largeScale = originalLargeScale × largeGrowth / editorScale = 52.5
insideScale = largeScale × insideToLarge = 105
previousDistance = max(centerDistance, deskEdge + gap + projectedHalf / largeHeightMultiplier)
largeDistance = max(previousDistance × distanceMultiplier, deskEdge + gap + projectedHalf)
largeRootY = selectedFloorY − minimumTransformedMeshY
nightYaw = +π/2; dayYaw = galaxyYaw = 0
c = InteriorSample.clearance × insideScale
spread = min(lightSpreadLimit, c × lightSpreadFraction)
baseLumens = clamp(lumensPerClearanceSquared × c², minimumLumens, maximumLumens)
lightPosition = entryEye + entryYaw × (light.offset × spread)
lightLumens = baseLumens × light.strength
lightReach = max(minimumLightReach, insideBoundsDiagonal × lightReachFactor)
```

`c` is local interior clearance around the chosen entry point. Default offsets stay within `0.70c`, keeping all emitters within its inscribed sphere. Three emitters sit below that point, one above. Squared-clearance intensity approximately compensates inverse-square illumination as the object grows; the raised cap avoids the previous 20,000 lm ceiling underlighting the now much larger Inside. Very small cavities no longer inherit the old 50 lm minimum. Spread can reach 6 m instead of clustering within 1.6 m of the eye in a large space.

These are point lights with smooth spatial falloff, **not physical area lights or baked global illumination**. No spotlight/cone or dynamic shadow map is used. This removes the circular forward projection and avoids a dense-mesh shadow pass. Overlapping normal/distance gradients provide the soft form cues; occluded cavities do not receive true indirect bounce or shadowed GI. Native RealityKit performs PBR/color conversion/tone mapping. No application exposure adjustment, bloom or post-process is added.

## Complete variable inventory

Runtime visual controls are together in `StudioVisualSettings` at the top of `StudioViewMode.swift`; placement constants are in `LargeViewPlacement` in the same file. Ranges below are tuning guidance/units, not new UI sliders. Derived quantities above are not independent controls.

| Variable | Group | Default | Range / units | Visual effect | Used by |
| --- | --- | --- | --- | --- | --- |
| originalWorkbenchWidth | Baseline | 0.5 | m | Prior grid width | Sizing/menu inset |
| originalModelExtent | Baseline | 0.28 | m | Prior source longest axis | Normalization |
| editorScale | Composition | 0.8 | 0.6–1 ratio | Grid/source sizes together | Editor and Large compensation |
| originalLargeScale | Baseline | 12 | ratio | Prior magnification | largeScale |
| previousLargeGrowth | Baseline | 1.75 | ratio | Previous actual growth | largeGrowth |
| largeHeightMultiplier | Composition | 2 | 1–3 ratio | Uniform enlargement | Large/Inside, reference footprint |
| largeSkyRadius | Composition | 180 | m | Distant sky coverage | Large sky |
| insideToLarge | Composition | 2 | 1–3 ratio | Interior magnification | Inside |
| gridDivisions | Grid | 10 | positive integer | Intervals across width | Grid mesh |
| gridLineWidth | Grid | 0.00096 | m | Stroke width | Grid mesh |
| gridLineThickness | Grid | 0.0005 | m | Thin line geometry | Grid mesh |
| gridLineHeight | Grid | 0.00075 | m | Keep top at snap height 0.001 m | Grid mesh |
| gridMajorInterval | Grid | 5 | positive integer | Strong-line period | Grid opacity |
| gridMajorOpacity | Grid | 0.78 | 0–1 | Strong lines | Grid opacity |
| gridMinorOpacity | Grid | 0.46 | 0–1 | Secondary lines | Grid opacity |
| surfaceHeight | Surface | 0.0002 | m | White plane below lines | Workbench base |
| surfaceOpacity | Surface | 0.12 | 0.05–0.25 | White wash strength | Workbench base |
| surfaceRoughness | Surface | 0.9 | 0.7–1 | Diffuse surface | Workbench base |
| backdropRGB | Inside material | (0.035,0.029,0.025) | sRGB 0–1/channel | Dark warm-gray surround | Inside sky |
| liningRoughness | Inside material | 0.88 | 0.6–1 | Suppress sharp glossy highlights | Lining PBR |
| emissionRGB | Inside material | (1,0.97,0.92) | sRGB 0–1/channel | Near-white recess floor | Lining PBR |
| emissionIntensity | Inside material | 0.018 | 0–0.03 | Minimum readability; too much flattens form | Lining PBR |
| uplightLeft.offset | Light layout | (-0.70,-0.80,0.45) | spread multiples | Low left principal light | Left point light |
| uplightLeft.rgb | Light palette | (1,0.94,0.86) | sRGB 0–1/channel | Subtle warm-white | Left point light |
| uplightLeft.strength | Light gain | 1.2 | 0.5–2 ratio | Principal upward brightness | Left point light |
| uplightRight.offset | Light layout | (0.70,-0.65,-0.25) | spread multiples | Low right complementary light | Right point light |
| uplightRight.rgb | Light palette | (0.92,0.96,1) | sRGB 0–1/channel | Neutral balance against yellow tint | Right point light |
| uplightRight.strength | Light gain | 0.8 | 0.3–1.5 ratio | Secondary upward wash | Right point light |
| uplightBack.offset | Light layout | (0.05,-0.55,-0.75) | spread multiples | Low forward/backside separation | Back point light |
| uplightBack.rgb | Light palette | (1,0.89,0.76) | sRGB 0–1/channel | Mild warmth on secondary planes | Back point light |
| uplightBack.strength | Light gain | 0.5 | 0.2–1 ratio | Rear structure readability | Back point light |
| overheadFill.offset | Light layout | (0,0.45,0.25) | spread multiples | Upper fill position | Upper point light |
| overheadFill.rgb | Light palette | (1,0.98,0.94) | sRGB 0–1/channel | Near-white fill | Upper point light |
| overheadFill.strength | Light gain | 0.18 | 0.05–0.4 ratio | Lower-surface/recess visibility | Upper point light |
| lightSpreadFraction | Light layout | 0.6 | 0.3–0.7 ratio | Separate sources; keep offset norm × fraction <1 | Light positions |
| lightSpreadLimit | Light layout | 6 | m | Avoid a tiny eye-local cluster in huge models | Light positions |
| lumensPerClearanceSquared | Light exposure | 1200 | lm/m² | Size-compensated scene brightness | All point lights |
| minimumLumens | Light exposure | 0.01 | lm | Tiny-cavity floor | All point lights |
| maximumLumens | Light exposure | 1000000 | lm | High cap for enlarged interiors | All point lights |
| lightReachFactor | Light layout | 1.25 | × bounds diagonal | Reach across whole form | Attenuation radius |
| minimumLightReach | Light layout | 2 | m | Minimum radius | Attenuation radius |
| LargeViewPlacement.centerDistance | Placement baseline | 3.6 | m | Prior minimum before tripling | Large placement |
| LargeViewPlacement.distanceMultiplier | Placement | 3 | ratio | Distance versus previous-size footprint | Large placement |
| LargeViewPlacement.workbenchHalfExtent | Placement | 0.5 | m | Conservative editor protection | Large clearance |
| LargeViewPlacement.gap | Placement | 1 | m | Extra workspace separation | Large clearance |
| LargeViewPlacement.floorUpdateTolerance | Placement | 0.005 | m | Ignore tiny detected-floor jitter | Floor refinement |
| AppModel.HDRI.yaw | Environment | Night +π/2, others 0 | radians | Matching panorama/IBL orientation | Large sky and IBL |

The cuboid remains an offline asset of raw proportions 1 : 0.6 : 0.5, normalized through the same source pipeline. Menu preview/card sizes, system pinch behavior, source scale limits and 5 cm snap release are unchanged by the lighting update.

## Layer and execution order

1. Build the noninteractive flat white plane and 22 grid lines; retain workbench/source interaction roots at scale 1. The plane is 0.2 mm above origin; lines span 0.5–1 mm. Existing HDRI/system illumination applies.
2. Large builds copies, caches original mesh support points/minima and uses the actual group bottom for user-side floor alignment. Contact shadows share that ground. Night sky and IBL yaw are assigned together.
3. Merge prepares outward and inverted versions of the closed surface. The inward material is rough white, with back-face culling and low near-white emission.
4. On Inside entry, capture eye/yaw, clear any previous rig's components/entities, and install three lower point lights plus one upper fill. The rig stays world-fixed. No forward spotlight or dense-mesh shadow pass remains.
5. On leaving Inside, explicitly remove PointLightComponent, legacy SpotLightComponent and its Shadow from the old rig, then detach all light children. Merely disabling the rig parent is no longer the only cleanup.
6. Return to Edit restores Normal, releases the lining, and re-enables original sources. Reapply the selected Normal/IBL receiver policy after originals are visible, and reconcile temporary parent opacity with the actual tutorial state. Materials, transforms, menus and normal environment selection are preserved. Tutorial-only dimming remains when a tutorial is genuinely open; otherwise its parent opacity override is removed.

## Implementation

`StudioViewMode.swift` holds the settings/formulas. `RealityMeshBridge.swift` constructs the lining, backdrop and four-light rig, and owns reusable cleanup/receiver/opacity helpers. `FusionController.swift` captures entry poses, explicitly clears the rig on exit and reconciles the restored sources after unmerging. No Normal-return mode change or retained-Inside editing state was introduced. No new menu or system window appears.

## Tuning guide

Raise/lower `lumensPerClearanceSquared` for overall brightness. Change `uplightLeft/Right/Back.strength` together to strengthen under-lighting; raise `overheadFill.strength` modestly for dark lower surfaces, avoiding a flat evenly lit cavity. More blue/green in the warmer palettes reduces yellow tint. Keep the three main Y offsets negative and all emitter positions within the clearance sphere. Adjust `lightSpreadFraction` before increasing lumens if the light is too concentrated; maintain the containment rule. Keep emission low to retain surface gradients. Point lights do not cast occlusion shadows here; consider any future shadowed/area-light change separately with hardware profiling.

## Verification

The device Release build and optimized macOS RealityKit export suite passed without launching a simulator. Tests check four finite point lights, three lower/one upper placements, clearance containment, no spotlight component, and the upward/fill intensity ratio. Twenty cycles of the production exit-cleanup helpers retain references to the old emitters and verify their light components are removed, the rig is empty, IBL receivers and parent dimming are gone, and original material/transform are preserved. All 16 asset/duplicate export round trips, dense smooth-normal export and cancellation checks passed.

A 512 × 384 SceneKit offscreen room/column/beam fixture was inspected for broad upward gradients and absence of the old yellow forward cone. Its diagnostic-only exposure was calibrated to -10 EV for the omnidirectional wash; SceneKit exposure/light units differ from RealityKit, so this is a qualitative form/light-direction check, not a prediction of headset brightness or an app screenshot. No application exposure setting changed. The exact reported darkening has not been reproduced in the user's simulator/headset; these changes eliminate suspect residual state without claiming a confirmed renderer-specific root cause. Real hardware is still needed to confirm final brightness, deep-cavity readability and frame rate.
