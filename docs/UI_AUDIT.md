# ShotMat UI audit — all controls, all form factors

Date: 2026-12-21
Update: all P0–P2 items are fixed; see [Resolution](#resolution-2026-12-21) at the end.
Build: `xcodebuild -scheme ShotMat` from this tree, Debug-iphonesimulator, installed by `agent-device`.
Methods: `agent-device` snapshots, taps, long-presses, drags, coordinate probes, screenshots; exported
PNGs inspected on disk with `sips` and by eye.

Primary device was the iPhone Duo (`5DA00432…`), but that simulator was claimed by another
agent-device session for the whole run, so the identical second Duo (`A682486C…`, iOS 27.2,
iPhone19,4) was used. Standard iPhone (iPhone 17, iOS 26.5) and iPad Pro 11-inch M4 (iOS 18.0)
were also exercised. The Duo was folded closed, half-open (book) and fully open (studio).

## Verdict

The app is broadly functional: every editor tab, most controls, import, copy/paste, share,
Save to Photos, Save to Files, full-screen preview and the fold-aware layouts all work.

Three issues explain the "Share does nothing" report and should drive the plan:

1. **Very large exports are all black.** A 3-image combined canvas (output `12000 × 4461`) saved
   through *Save to Files* and *Save to Photos* is a black PNG. The same composition at an App
   Store preset (`1320 × 2868`) is correct, and a single iPad screenshot (`5512 × 6880`) is
   correct. The renderer (`ImageRenderer` in `ShotMat/Rendering/Composition.swift`) fails above
   some size between ~38 MP and ~54 MP.
2. **Export actions block the UI for seconds with no feedback.** `share()`, `saveToPhotos()`,
   `copy()` and `saveToFiles()` all call `FrameRenderer.renderOutputs` synchronously on the
   main actor and write PNGs synchronously before showing anything. Measured tap-to-sheet:
   4.8 s for a small `2015 × 1615`, 6.1–8.9 s for `5512 × 6880`, ~4.1–4.4 s for two
   App-Store-sized images. Tapping Share and seeing nothing for that long reads as "broken".
3. **The export menu is hidden behind a long-press.** In compact toolbars and on the stage
   header the `Menu` has a `primaryAction`, so the visible share glyph triggers Share directly;
   *Save to Photos*, *Copy* and *Save to Files* only appear on long-press (or in the Export
   inspector tab). There is no visible chevron/menu affordance.

Two features described in `README.md` do not exist in the code:

* Canvas context menu with *Move Left / Move Right / Remove* — there is no `.contextMenu`; only
  drag-to-reorder and VoiceOver actions (`CanvasPreview.handle`).
* Drag the preview out — `pngProvider` is defined in `EditorViews.swift` but never attached to
  any view; there is no `.onDrag`.

## Form-factor matrix

| Surface | Window | Layout | Result |
|---|---|---|---|
| Duo closed (cover) | 466 × 678 | stacked | ✅ fully exercised |
| Duo half-open | 951 × 669 | book | ✅ layout, hinge gutter, share, full screen |
| Duo fully open, landscape | 951 × 669 | studio | ✅ layout, More menu, share, dialogs |
| Duo fully open, portrait | 669 × 951 | flex | ⏳ not reachable: `orientation portrait` left the window at 951 × 669 (screenshot stayed 2853 × 2007) |
| iPhone 17 portrait | 402 × 874 | stacked | ✅ onboarding, photo import, share, tabs |
| iPhone 17 landscape | 874 × 402 | studio | ⚠️ layout renders; automated taps unreliable (even Apple's photo-picker Cancel did not respond) — needs manual QA |
| iPad Pro 11 portrait | 834 × 1210 | stacked | ✅ onboarding, photo import, editor |
| iPad Pro 11 landscape | 1210 × 834 | studio | ⚠️ layout renders; header/tab taps suspect under automation — needs manual QA |

Landscape Studio caveat: taps on the stage header (Add/More/Full screen/Export) and the
inspector tab bar did not land on iPhone 17 / iOS 26.5 and iPad / iOS 18.0, while canvas and
inspector-content interactions did. Because taps also failed on system UI (Photo picker
Cancel) in that state, this is not yet attributable to the app. Verify by hand on both devices
before treating it as a bug: if it reproduces, an invisible navigation-bar hit area from
`.toolbar(.hidden, for: .navigationBar)` is the prime suspect.

## Checklist

Legend: ✅ works (tested) · ⚠️ works with caveat · ❌ missing/broken · ⏳ not exercised ·
ℹ️ static/non-interactive

### Onboarding & empty state

| Element | Status | Notes |
|---|---|---|
| Continue | ✅ | Duo, iPhone, iPad |
| Frame Latest Screenshot | ⚠️ | error path shows "No screenshots found"; success path untestable (no asset with screenshot subtype). No fallback to the newest photo |
| Choose from Photos | ✅ | multi-select up to 10, imports |
| Files | ✅ | imported a PNG saved earlier by the app |
| Paste | ✅ | copy → clear → paste roundtrip restored the image |
| Drag images onto the app | ⏳ | not driveable with agent-device |
| Shortcuts tip | ℹ️ | intent exists in code |

### Editor chrome

| Element | Status | Notes |
|---|---|---|
| Toolbar trash / Remove all | ✅ | confirmation, then empty state |
| Toolbar plus / Add screenshots | ✅ | PhotosPicker |
| Toolbar full screen | ✅ | |
| Toolbar Export / Share | ⚠️ | share works but 4–9 s blocking delay; menu only on long-press; duplicate "Export" and "Share" AX elements share one frame |
| Stage wordmark + count badge | ℹ️ | updates |
| Stage Add / More / Full screen / Export | ✅ on Duo book/studio | More opens Remove All; Export shares |
| Duo-closed toolbar | ⚠️ | nav-bar items render as a vertical rail down the right edge over the stage (iOS 27 foldable side column?). Functional, but confirm intended |

### Canvas

| Element | Status | Notes |
|---|---|---|
| Tap to select | ✅ | |
| Long-press + drag to reorder | ✅ | first item dropped onto third reordered correctly |
| Context menu Move Left/Right/Remove | ❌ | README claims it; no `.contextMenu` in `CanvasPreview` |
| VoiceOver Move Left/Right/Remove | ⏳ | `.accessibilityActions` present, not exercised with VoiceOver |
| Drag the preview out | ❌ | `pngProvider` is dead code; no `.onDrag` |
| Caption / selection pill | ✅ | output size updates live |

### Frame tab

| Element | Status | Notes |
|---|---|---|
| Header thumbnail, name, finish, resolution | ✅ | |
| Move Left / Move Right | ✅ | disabled states correct |
| "N of N" | ✅ | |
| Remove screenshot | ⏳ | same `doc.remove` as tested elsewhere |
| Apply to all | ✅ | all 3 frames changed |
| Finish swatches (device colors) | ✅ | Space Black → Silver |
| Exact resolution matches | ✅ | used to pick iPad Pro 13 |
| Aspect ratio matches | ✅ | |
| Generic Phone | ✅ | frame applies |
| · Frame Color | ⏳ | ColorPicker opens; shared with tested pickers |
| · Dynamic Island | ✅ | toggles |
| · Corner Radius | ⏳ | shared SliderRow |
| Generic Tablet | ⏳ | only Frame Color |
| Browser Window | ✅ | |
| · Dark Appearance | ✅ | canvas title bar turns dark |
| · Address field | ⏳ | text entry not exercised |
| No Frame | ✅ | |
| · Rounded Corners + radius | ✅ | toggle hides row; slider changed 5% → 17.5% |
| All Devices disclosure | ✅ | opened iPhone list; selected iPhone 14 |
| Watch / Mac frames | ⏳ | rows present; catalog selection path tested with iPhone |

### Background tab

| Element | Status | Notes |
|---|---|---|
| None / Color / Gradient / Photo / Blur segmented control | ✅ | all five modes render |
| Solid color picker + presets | ✅ | preset ring selected, canvas recolored |
| Gradient presets | ✅ | |
| Gradient type Linear/Radial | ✅ | radial applied |
| Start/End color pickers | ✅ | start color changed to blue |
| Gradient angle | ⏳ | shared SliderRow |
| Photo: choose / replace / remove | ⚠️ | choose applied; single-select picker stayed up a few seconds before dismissing |
| Photo Blur/Brightness/Scale | ⏳ | shared SliderRow |
| Blur mode Blur/Brightness/Scale | ⏳ | sliders present with defaults |

### Shadow / Layout / Export

| Element | Status | Notes |
|---|---|---|
| Shadow toggle | ✅ | hides/shows the section |
| Shadow color / radius / distance / direction | ⏳ | shared controls; radius value visible |
| Uniform Padding toggle | ✅ | reveals per-edge sliders |
| Padding sliders (uniform + 4 edges) | ✅ | uniform value 8% |
| Aspect Ratio picker | ✅ | App Store iPhone 6.9" applied |
| Scale Mode Fit/Fill | ✅ | Fill visibly crops |
| Save As Combined / Separate | ✅ | caption switches to "Exports N separate images" |
| Spacing / Match Heights / Alignment | ✅ | heights toggle reveals alignment; Top applied |
| Resolution 1× / 2× / 3× | ⏳ | only shown for Automatic canvas; 1× default used |
| Output size / Images labels | ✅ | update with style |
| Share… | ⚠️ | works from the inspector too; 4 s blocking delay |
| Save to Photos | ✅ | permission prompt, toast |
| Copy to Clipboard | ✅ | verified by Paste |
| Save to Files | ✅ | 1 document and 2 documents both saved |
| Reset Document Settings | ✅ | confirmation, defaults restored |

### Full screen

| Element | Status | Notes |
|---|---|---|
| Close X | ✅ | |
| Tap to hide/show chrome | ✅ | |
| Double-tap zoom | ✅ | 2.5× |
| Pinch zoom | ⏳ | not driveable |
| Pan while zoomed | ✅ | gesture consumed, no dismiss |
| Swipe to page (separate mode) | ✅ | 2 of 2 → 1 of 2 → 2 of 2 |
| Page dots | ⏳ | tap handler present |
| Swipe down to close | ✅ | requires zoomed-out state |

## Defects and gaps

| # | Severity | Item | Evidence |
|---|---|---|---|
| D1 | **P0** | Large exports are all black | 3-image combined canvas, Automatic, 1× → `12000 × 4461`; Save to Files produced a `12001 × 4461` all-black PNG; Save to Photos produced `12000 × 5853` all-black. App Store 6.9 preset (`1320 × 2868`) and single-iPad `5512 × 6880` render correctly |
| D2 | **P0** | Export actions block main thread, no progress | `share()` / `saveToPhotos()` / `copy()` / `saveToFiles()` call `renderOutputs()` + `pngData()`/temp writes synchronously. Measured 4.8 s for `2015 × 1615`, 6.1–8.9 s for `5512 × 6880`; no spinner or disabled state |
| D3 | **P1** | Export menu undiscoverable | Tap on the toolbar Export uses `primaryAction` (Share); only long-press shows Share… / Save to Photos / Copy / Save to Files. No chevron |
| D4 | P1 | Canvas context menu missing | README says Move Left/Right/Remove in the context menu; no `.contextMenu` exists |
| D5 | P1 | Drag-out missing | README says drag the preview out; `pngProvider` is never used |
| D6 | P2 | Duo-closed toolbar vertical rail | Toolbar items stack vertically over the stage (iOS 27 side column). Functional; confirm this is desired |
| D7 | P2 | Flex layout untestable | `orientation portrait` did not give the open Duo a portrait window; `.flex` code path was not observed |
| D8 | P1? | Landscape Studio taps unverified | Header/tab taps did not land on iPhone 17 / iPad; system picker Cancel also failed, so manual QA required |
| D9 | P2 | Save to Files names | Files land as "Exported PNG image.png"/"… 2.png"; `defaultFilename` not set |
| D10 | P2 | 1 px over the cap | `maxDimension = 12_000` but rounding produced `12001` and `12000×5853`; clamp with floor/+1 guard |
| D11 | P2 | Duplicate AX "Export"/"Share" | Both accessibility elements expose the same frame; VoiceOver users get two buttons at one spot |
| D12 | P2 | Frame Latest success path | Only searches `PHAssetMediaSubtype.photoScreenshot`; no fallback to newest image; not verified |
| D13 | P3 | Stale container AX labels | Segmented controls keep the initial label ("Fit" after Fill selected; "Linear" after Radial; "Space Black" scroll area after Silver) |
| D14 | P3 | `compactTabs` unused | `InspectorPanel.compactTabs` is never passed/used |
| D15 | P3 | Photo background picker lag | Single-select picker took seconds to dismiss after choosing |

## Implementation plan

### P0 — export correctness and responsiveness

1. **Replace the large-render path.** Render with `UIGraphicsImageRenderer`/CGContext (or tile
   the composition and stitch) instead of `ImageRenderer` for outputs above a safe size; or
   lower `FrameRenderer.maxDimension` to a verified-safe value and surface the downscale.
   Add a regression test that renders at widths 1320, 2048, 4096, 5512, 8192 and 12000 and
   samples pixels (must contain background color and non-black screenshot content).
2. **Clamp exactly.** `exportScale` returns a fractional scale; round the output down and
   guard against exceeding `maxDimension` (12001 → 12000).
3. **Move render + encode + temp writes off the main actor**, or present a blocking
   "Preparing export…" HUD immediately, then hand off to the share sheet. Cache the last
   render keyed by style/screenshots; debounce pre-render after edits. For very large PNGs,
   consider JPEG/HEIC for Share and keep PNG for Save to Files/Photos.
4. **Make export options visible.** Drop `primaryAction` from the toolbar `Menu` (or add a
   visible chevron) so Share / Save to Photos / Copy / Save to Files are one tap away; keep
   the separate Share button if the split control renders correctly on iOS 27.

### P1 — missing/documented functionality

5. Add `.contextMenu` to `CanvasPreview.handle` with Move Left/Right/Remove (parse
   `doc.screenshots` count to disable edges).
6. Attach `.onDrag { pngProvider { FrameRenderer.render(...) } }` to the composition preview
   (or `.draggable` with a transferable) to implement drag-out.
7. Manual QA pass for iPhone/iPad landscape Studio: verify header and tab-bar taps. If broken,
   move the stage header/tab bar into a `safeAreaInset` or stop wrapping wide layouts in a
   `NavigationStack`; test on iOS 18, 26 and 27.
8. Verify the Duo Flex layout by rotating the open device to portrait on hardware or a
   simulator that reports a 669 × 951 window; document or fix `EditorLayout.resolve`.

### P2 — polish and accessibility

9. `defaultFilename: "Framed Screenshot"` on `fileExporter`; name multi-document files.
10. Merge the duplicate Export/Share accessibility elements; fix stale container labels;
    give preset swatches/preset tiles accessibility labels.
11. Downscale background photos on import (e.g., to 2048 px) and decode off-main; this also
    reduces the picker dismissal lag.
12. Either implement or delete `compactTabs`; update `README.md` for the context menu and
    drag-out status.
13. Add a UI-test matrix (agent-device script or XCUITest) covering: each tab, each
    background type, combined vs separate share/save, full-screen paging, fold postures.
    Include a pixel assertion for exports.

## Reproduction: black large export

1. Add 3 screenshots of differing sizes (e.g., 2048×2732, 800×600, 2560×1600).
2. Leave *Layout → Aspect Ratio* Automatic, *Save As* Combined, *Export → Resolution* 1×.
   The caption reads `12000 × 4461 PNG`.
3. Export → Save to Files (or Save to Photos), save.
4. Inspect the saved PNG: dimensions 12001×4461 (or 12000×5853) and every pixel black.
5. Change Aspect Ratio to App Store iPhone 6.9" (1320×2868) and repeat: correct image.

## Reproduction: "Share does nothing"

1. Add a single iPad screenshot (`5512 × 6880` render) or two App-Store-sized images.
2. Tap the toolbar Share (or Export inspector → Share…).
3. Nothing appears for roughly 4–9 s while the main thread renders and writes PNGs; then the
   share sheet appears. There is no spinner, progress, or pressed state.

## Resolution (2026-12-21)

All P0–P2 items below were fixed in the same session and re-tested on the Duo (iOS 27.2),
iPhone 18 Pro (iOS 27.2), iPhone 17 (iOS 26.5, portrait), iPad Pro 13 (iOS 27.2) and iPad Pro
11-inch (iOS 18.0). Debug builds now expose two verification
hooks: `-ShotMatRenderSelfTest` (renders and pixel-samples representative exports, writes
`RenderSelfTest.json` plus the large renders to Documents) and `-ShotMatForceLayout flex`.

| # | Status | Change | Verification |
|---|---|---|---|
| D1 | **Fixed** | `FrameRenderer` renders exports above 40 MP or 8192 px as overlapping 4600 px tiles and stitches them; each tile only includes items that intersect it. `outputSize` returns exact integer pixels. | `-ShotMatRenderSelfTest`: 12000 × 4604 and 9900 × 4331 encodings are 98.4–100% non-black with ~1800–2100 distinct colours. A UI export saved via Files measured 12000 × 5250 and was inspected on disk. |
| D2 | **Fixed** | Every export action shows a "Preparing export…" HUD before rendering, renders asynchronously (yielding between tiles), encodes and writes PNGs off the main actor, and caches renders up to 30 MP. | HUD captured during a 12000 px Save to Files; share sheet, Save to Photos (library newest asset updated), Copy → clear → Paste roundtrip all verified. |
| D3 | **Fixed** | The Export control is a plain Button that opens an action sheet with Share… / Save to Photos / Copy / Save to Files; the stage capsule has a chevron. | One tap opens all four actions on the Duo and on iPhone portrait. |
| D4 | **Fixed** | `.contextMenu` on canvas items with Move Left / Move Right / Remove, disabled at the ends. | Long-press opens the menu; Move Right reordered the canvas. |
| D5 | **Fixed** | `.onDrag` on the preview + caption uses `pngProvider`; a DEBUG `-ShotMatDragProbe` drop target makes the drag testable in-app. | A scripted drag from the preview caption onto the probe target reported `Dropped 3556 × 6335`; drag-to-reorder still works. |
| D6 | **Fixed** | The Duo-cover stacked layout uses the in-page compact header and no navigation bar. | Cover screenshot: one-line "ShotMat 3" header with all actions, no vertical rail. |
| D7 | **Verified** | `EditorLayout.resolve(669 × 951, fullyOpen)` returns `.flex`; the view was rendered with the debug override. | Self-test assertion plus a Flex screenshot showing the stage above the hinge and the inspector below. |
| D8 | **Fixed / verified** | Wide layouts no longer sit inside a `NavigationStack` (removing the hidden nav-bar hit area); the stage header now occupies its own fixed, opaque, top layer above the flexible preview (`fixedSize` + `zIndex`), and the inspector tab bar is layered above its Form. | iPhone 18 Pro (iOS 27.2) and iPad Pro 13 (iOS 27.2) landscape: the Layout tab switches and the header Export opens the action sheet. The Duo Studio header/tabs/canvas/export also all work. Older simulators (iPhone 17 / iOS 26.5, iPad Pro 11 / iOS 18.0) still ignore agent-device input everywhere, including system UI, which is an automation limitation of those OS versions. |
| D9 | **Fixed** | `PNGDocument` supplies `preferredFilename`; the file exporter shows "Framed Screenshot". | Save panel showed the default name and the saved file is `Framed Screenshot.png`. |
| D10 | **Fixed** | `outputSize` floors and clamps to exactly `maxDimension`; renders are fitted to the target. | Self-test exact-size checks (12000 × 4604, 9900 × 4331, 1320 × 2868). |
| D11 | **Fixed** | The export-menu wrapper was replaced by a single Button; the nested "Export" duplicate is gone. | AX tree has one "Export options" at the header frame. |
| D12 | **Fixed** | `latestScreenshot` falls back to the newest image when nothing has the screenshot subtype. | Frame Latest imported a library image after Add Media. |
| D13 | **Fixed** | Explicit accessibility labels and values on segmented pickers, and a label on the finish strip. | AX now reports container "Scale mode" with value "Fill"; background type reports "Background type". |
| D14 | **Fixed** | Removed the unused `compactTabs` property. | Clean build. |
| D15 | **Fixed** | Background photos are downscaled to 2048 px on import. | Choose Photo applied to the canvas; the picker dismissed and the app stayed responsive. |

Known remaining limitation: agent-device cannot dispatch touches on the older iOS 26.5 / 18.0
simulators in this environment (even the system photo picker is unresponsive there), so those two
OS versions could not be automated. Landscape Studio is verified on iPhone 18 Pro and iPad Pro 13
(iOS 27.2), on the Duo, and the hidden NavigationStack and header/preview hit-area problems found
during this work have been removed.
