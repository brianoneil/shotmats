# ShotMats for iPhone, iPad and Mac

ShotMats is a SwiftUI app that wraps screenshots in device frames. It re-creates the functionality of
the Mac app Framous (`/Applications/Framous.app`) and runs on iPhone, iPad and Mac from the same
renderer.

Two targets share the source:

| Target | Scheme | Platform |
|---|---|---|
| `ShotMat` | `ShotMat` | iOS 17+, iPhone and iPad |
| `ShotMat-macOS` | `ShotMat-macOS` | macOS 14+ |

See [docs/REVERSE_ENGINEERING.md](docs/REVERSE_ENGINEERING.md) for how the original was studied and
[docs/MAC_INTERACTIONS.md](docs/MAC_INTERACTIONS.md) for every Mac-specific behaviour.

## Mac app

The Mac editor is a native single-window utility, not an iPad layout in a window.

- **Window and chrome.** Unified compact toolbar with Add, Preview and the brand Export capsule; a
  window subtitle names the selection; a slim status bar shows the screenshot count, the selected
  frame and the exact output size.
- **Resizable inspector.** Drag the hairline to resize (340–520 pt, 380 pt default); double-click it
  to reset. The width is remembered. Show or hide it with **⌥⌘I**.
- **Canvas.** Hover outlines and a pointing-hand cursor over each device; click to select; drag
  directly to reorder (no long-press); double-click to edit the frame; right-click for Move
  Left/Right, Inspect Frame and Remove. Pinch or double-click the stage to zoom; a compact
  **− Fit +** cluster reports the real on-screen percentage. Drag the stage background to pan.
- **Screenshot workflow.** ShotMat watches the Desktop (or a folder you choose) and frames new
  captures automatically; the watcher bypasses folder access on a background thread so the window
  always appears instantly. **⇧⌘S** frames the newest screenshot, **⇧⌘V** pastes, **⌘O** opens files,
  and images can be dropped anywhere in the window or opened from Finder.
- **Export.** **⌘E** opens the native save panel (a folder chooser for separate images), **⇧⌘E** uses
  macOS sharing services, **⇧⌘C** copies PNGs to the general pasteboard, and Save to Photos is
  available from the Export inspector. The status bar's **Drag to share** chip drags a rendered PNG
  into Finder, Messages or another app.
- **Preview window.** A dedicated window with a dark stage, arrow-key paging, pinch/double-click
  zoom and native full screen (**⇧⌘P** to open, Esc to close).
- **Settings (⌘,).** Automatic framing, screenshot-folder chooser (stored as a security-scoped
  bookmark) and System/Light/Dark appearance.
- **Undo and redo.** Every document action — add, remove, reorder, frame change, style change — is
  undoable from the standard Edit menu (**⌘Z** / **⇧⌘Z**) with a descriptive action name. Slider
  bursts and a single drag-to-reorder gesture coalesce into one undo step.
- **Sandbox.** The Mac target is sandboxed with user-selected read/write, Desktop/Downloads
  read-only, app-scoped bookmarks and Photos-library add access. No network access is required.

### Mac menu shortcuts

| Command | Shortcut |
|---|---|
| Undo / Redo | ⌘Z / ⇧⌘Z |
| New Session (clears the canvas) | ⌘N |
| Open Images… | ⌘O |
| Frame Latest Screenshot | ⇧⌘S |
| Paste Screenshot | ⇧⌘V |
| Export Images… | ⌘E |
| Share Framed Image… | ⇧⌘E |
| Copy Framed Image | ⇧⌘C |
| Move Selected Screenshot Left/Right | ⌥⌘← / ⌥⌘→ |
| Remove Selected Screenshot | ⌘⌫ |
| Remove All Screenshots… | ⇧⌘⌫ |
| Show Preview | ⇧⌘P |
| Show/Hide Inspector | ⌥⌘I |
| Frame / Layout / Background / Shadow / Export Inspector | ⌘1–⌘5 |
| Zoom In / Out / Fit / Actual Size | ⌘+ / ⌘− / ⌘0 / ⌥⌘0 |
| Settings, Full Screen, Close | ⌘, / ⌃⌘F / ⌘W |

## iPhone and iPad

Automatic frame matching: "Exact Resolution Matches" first, then "Aspect Ratio Matches". Covers
iPhone (SE → 17 Pro Max, Air, **iPhone Duo cover and unfolded**), iPad, MacBook, Apple Watch, plus
generic phone/tablet, browser window and no frame. Landscape is supported, and each device offers
several finish colours.

**iPhone Duo postures:** Closed (cover display), Open (flat), **Book** (half open, landscape, pages
angled toward the viewer), **Tabletop** (half open, portrait, lower half lying flat) and a stylized
**Tent** (landscape: an upside-down V whose front leg, half the panel and wider than tall, carries the
screenshot; the real Duo folds inward and can't stand this way; a portrait shot is turned a quarter
clockwise to lie along the leg; *Facing Left / Facing Right* turns it either way without mirroring
the screen). A screenshot can't record the hinge angle, so Duo shots default to flat and a *Duo
Posture* toggle in the Frame inspector switches between the modes that fit the shot's orientation.
Half-open frames split the flat device at the fold and project each half with an exact homography
(`ShotMat/Rendering/FoldGeometry.swift`).

- All bezels are drawn in code, so frames stay sharp at any export scale and no Apple artwork is
  shipped.
- Backgrounds: none (transparent), colour, linear/radial gradient, photo, or a blurred copy of the
  screenshot.
- Shadow (colour, radius, distance, direction); uniform or per-edge padding.
- Several screenshots at once: one combined image or separate images, with spacing, height matching
  and alignment.
- Canvas aspect presets, including App Store sizes, with fit or fill. Export at 1×, 2× or 3×.
- Large combined canvases export at up to 12,000 px: oversized renders are drawn in overlapping
  tiles so they never come out black, with an immediate "Preparing export…" overlay while they
  render.
- One combined canvas shows every screenshot together on the background. Tap a device to select it;
  long-press and drag it onto another to reorder (Move Left/Right/Remove are also in its context menu
  and VoiceOver actions).
- Pinch outward or double-tap the preview to expand it in place. Pinch again to zoom,
  swipe sideways to page through separate images, or pinch inward at fit size to collapse.
  On Duo, the side toolbar groups Frame, Layout, Background and Shadow. Open Export Settings
  from the Export menu to adjust resolution.
- Input: Photos, "Frame Latest Screenshot", Files, paste, drag and drop — from the empty state or the
  editor's **+** menu.
- Output: the Export button opens Share, Save to Photos, Copy and Save to Files in one tap; you can
  also drag the preview out.
- Shortcuts action **Frame Screenshot(s)**, with the same parameters as the Mac app.

### iPhone layouts

The editor picks one of four arrangements from the window size and, on the iPhone Duo, the hinge
posture (`UIHingeInteraction`, iOS 27.1+). See `ShotMat/Views/EditorLayout.swift`.

| Device / posture | Layout |
|---|---|
| iPhone portrait, Duo closed (cover display), iPad portrait / narrow windows | **Stacked**: canvas over inspector; the split adapts to the canvas (34–56% stage) |
| Duo fully open, iPhone landscape, iPad landscape | **Studio**: big canvas and a slim sidebar (290–340 pt, 320–400 pt on iPad) |
| Duo half-open (book posture) | **Book**: split exactly at the hinge, stage on the left page, inspector on the right, with a clear gutter on the crease |
| Duo open, rotated to portrait | **Flex**: the fold runs horizontally, so the stage takes the top half and the inspector the bottom |

## Build

```
open ShotMat.xcodeproj      # targets: ShotMat (iOS) and ShotMat-macOS

xcodebuild -project ShotMat.xcodeproj -scheme ShotMat \
  -destination 'platform=iOS Simulator,name=iPhone Duo' build

xcodebuild -project ShotMat.xcodeproj -scheme ShotMat-macOS \
  -destination 'platform=macOS' build
```

Set your development team in Signing & Capabilities to run on a device or distribute the Mac app.
The Mac target is sandboxed; its entitlements live in `Mac/ShotMat.entitlements` and its Info.plist in
`Mac/Info.plist`.

> The iOS target uses a synchronized `ShotMat` folder, while the macOS target uses explicit source
> references (Xcode does not let two targets share one synchronized folder). When you add a Swift
> file, add it to both targets.

## Debug hooks

Debug builds accept:

- `-ShotMatDemoImages <folder>` — preload PNG/JPEG files (unsigned Mac builds or simulators).
- `-ShotMatForceLayout flex|book|studio|stacked` — preview an iPhone Duo layout the simulator cannot produce.
- `-ShotMatDragProbe` — add a drop target that verifies drag-the-preview-out.
- `-ShotMatRenderSelfTest` — render representative exports, sample pixels and write
  `RenderSelfTest.json` plus large renders to Documents.
- `-ShotMatWindowShot <path>` — Mac only: write the editor window's content, layer and window
  captures as PNGs (useful when screen recording is unavailable).
- `-ShotMatPreviewShot <path>` — Mac only: capture the preview window.
- `-ShotMatOpenPreview` — Mac only: open the preview window at launch.
- `-ShotMatSkipSplash`, `-ShotMatSplashLoop` — control the iPhone launch animation.

`-ShotMatDemoImages` relies on file access outside the sandbox; use an unsigned build, or copy the
images into a folder chosen through the app, when testing the sandboxed Mac app.

## PostHog analytics and feature flags

The site and both Apple targets use [ShotMats on PostHog US](https://us.posthog.com/project/843374). The public project token appears in `website/public/analytics.js` and `ShotMat/ShotMatApp.swift`. Keep them in sync. Never put a personal API key in either client.

Ask an agent in this checkout “How many installations completed an export last week?” or “Which frames appear most in Mac exports?” The [analytics skill](.agents/skills/shotmats-analytics/SKILL.md) includes metric definitions and read-only queries for the authenticated hog CLI.

- Release builds capture lifecycle events, imports, selected editing actions and explicit export starts and outcomes. Debug builds stay offline unless the scheme sets `SHOTMATS_ANALYTICS=1`. Schema 2 labels opted-in debug events for exclusion.
- The site tracks visits, invite opens, accepted form submissions and outbound download clicks on shotmats.com and www.shotmats.com. Duplicate requests can receive an accepted response.
- Each installation and browser has its own random identifier. We do not link a site visit to an app install. Keep images, filenames, paths and user-entered content out of events.

Create a boolean [feature flag](https://us.posthog.com/project/843374/feature_flags) and use its exact key. SwiftUI views can read `Analytics.shared.isEnabled("new-editor")` inside `body`. They refresh when flags arrive. Website scripts loaded after analytics.js can call `window.shotMatsFlags.isEnabled("new-editor")` at first render and again on the window event `shotmats:flags`. Both default to false until a value is available. Keep the existing experience usable offline and when analytics is blocked.
