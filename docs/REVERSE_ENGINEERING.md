# Framous.app → ShotMat (iPhone) — reverse‑engineering notes

Target: `/Applications/Framous.app`, the Mac app ShotMat re-creates. (This project was first called "ShotMat".)
Bundle ID `com.charliemchapman.ScreenFrames`, v1.3.3, macOS 14.1+, universal Mach‑O (x86_64 + arm64),
SwiftUI app with RevenueCat for purchases. No source available; everything below comes from
the shipped bundle. The app was **not executed**; all findings are static.

## Evidence sources

| # | Source | Method |
|---|--------|--------|
| E1 | `Contents/Info.plist` | `plutil -p` |
| E2 | `Contents/Resources/Metadata.appintents/extract.actionsdata` | JSON (App Intents metadata) |
| E3 | `Contents/Resources/Screen Frames.storekit` | JSON (StoreKit config) |
| E4 | `Contents/Resources/Assets.car` (56 MB) | `xcrun assetutil --info` (asset names only) |
| E5 | `Contents/MacOS/Framous` arm64 slice | `strings` (Swift type names, `@State` backing names `_foo`, UI strings) |

## Finding ledger

Labels: **O** = observed directly, **I** = inferred from names and strings, **U** = unknown.

| Feature | Evidence | Label |
|---|---|---|
| Wraps screenshots in device frames ("The quickest way to add device frames to your screenshots.") | E5 | O |
| Frame library: iPhone SE → iPhone 17 Pro Max / Air, iPad Pro M4 / mini, MacBook Air/Pro, iMac, Apple Watch S9–S11 / Ultra 1–3, Apple TV, Nexus. Each has colour variants (e.g. "iPhone 17 Pro - Cosmic Orange - Portrait") | E4 asset names | O |
| Frames are bitmaps (Apple marketing bezels) in the asset catalog | E4 (56 MB catalog, one image per model+colour) | O |
| Automatic frame matching, grouped as **"Exact Resolution Matches"** and **"Aspect Ratio Matches"** | E5 strings, `_frameMatches` | O (strings) / I (algorithm) |
| Landscape support (`_isLandscape`, "iPhone Landscape") | E5 | I |
| **Generic frames** (free tier): `GenericFramedView`, `GenericBrowserFramedView`, `NoFrameView`, `_noFrameRoundedCorners`, `_noFrameCornerRadius`, `Notch`, "Generic Frame Options" | E5 | O |
| Background types: `solidColor`, `gradient` (`linear`/`radial`, `_gradientAngle`, `_gradientColors`, start/end %), `photo` (`_backgroundPhotoBlur/Brightness/Scale`), blurred screenshot (`_blurredBackgroundRadius/Brightness/Scale`) | E5 | O (names) |
| Shadow: `_shadowColor`, `_shadowRadius`, `_shadowDistance`, `_shadowDirection` | E5 | O (names) |
| Padding: `_uniformPadding`, `_padding`, top/bottom/leading/trailing, "Document Padding", `_groupedPadding` | E5 | O (names) |
| Multiple screenshots: `CombinedFramesView`, `_spacing`, `_interImagePadding`, `ScreenshotAlignment`, "Multi-Frame Settings", "Save Multiple As" = Combined Image / Multiple Separate Images | E2, E5 | O |
| Output resolution: `ResolutionInspectorView`, `_resolutionWidth/Height`, `FitToAspectRatio`, `ScaleMode`/`FitMode` (fit/fill); "For low resolution screenshots, you may want to artificially increase the resolution for better rendering." | E5 | O (names) |
| Input: open from Files, paste ("Paste an image from the clipboard"), drag & drop ("Drop screenshots") | E5 | O |
| Output: "Copy image to clipboard", "Copy Separate Images", "Save image to files", drag out ("Drag to create image and drop in another app"), PNG | E5 | O |
| Shortcuts action **"Frame Screenshot(s)"**: params `screenshots: [File public.image]`, `multiScreenshotType` (combined\|multiple, default combined), `spacing: Int` (default 0); returns `[File]` | E2 | O |
| Inspector UI with tabs (`InspectorTab`, `FrameInspectorView`, `BackgroundSettingsInspectorView`, `PaddingInspectorView`, `ResolutionInspectorView`, `DocumentInspectorView`), "Reset Document Settings", onboarding | E5 | O (names) |
| Monetisation: generic frames free; non‑consumable "Unlock 2025/2026 frames" ($14.99/$19.99) or subscription via RevenueCat | E3, E5 | O |
| Exact pixel geometry of each bezel, default values of each setting | — | U |

## How the iPhone version reproduces it (design choices)

* **Procedural device frames instead of bitmaps.** The Mac app ships Apple's marketing bezel images, which
  aren't ours to redistribute. ShotMat draws every bezel in SwiftUI from a parametric model
  (screen pixel size, display corner radius, cutout type, buttons, finish colours). Frames stay sharp at any
  export scale and the app stays small.
* Device catalogue keyed by **native screenshot pixel size**, so the exact/aspect matching works like the original.
* Same feature set: generic phone/tablet/browser/no‑frame, five background types, shadow, uniform or per‑edge
  padding, multi‑screenshot combined/separate with spacing, alignment and height matching, canvas aspect with fit/fill,
  export scale 1–3× plus App Store presets, Photos/Files/paste/drop/latest‑screenshot input, and
  Photos/Files/clipboard/share/drag output.
* Same Shortcuts action (`FrameScreenshotsIntent`, same parameters) so it works in iOS Shortcuts and
  share‑sheet automations.
* No paywall: all frames are available.

## Target device: iPhone Duo

The user's target device "iPhone Duo" is the foldable `iPhone19,4` simulator (iOS 27.2). These facts come from
`/Library/Developer/CoreSimulator/Profiles/DeviceTypes/iPhone Duo.simdevicetype/.../capabilities.plist` and from
simulator screenshots:

| Fact | Value | Label |
|---|---|---|
| Cover (outer) display | 1398×2034 px @3× (466×678 pt); corners 8 pt on the hinge (left) side, 59 pt on the outer side | O |
| Cover camera | round cutout at the top right, centre ≈ (1255, 142) px, ⌀ ≈ 112 px; status bar runs down the right edge | O (screenshot) |
| Inner display | 2007×2853 px @3×, presented landscape 2853×2007 (951×669 pt) when open; 55 pt corners | O |
| Inner cutout | none visible in screenshots | O |
| Fold line | vertical centre of the landscape inner display | I |

How ShotMat handles it:
* The editor is stacked on the cover display and side by side on the inner display, and it moves between the two when the
  device folds or unfolds.
* There are two Duo frames, "Cover Display" and "Unfolded". A screenshot taken on either display matches its frame exactly.

## Verification (simulator, iPhone Duo)

* Built with Xcode 27.2 for the iPhone Duo simulator; no build errors.
* Folded: onboarding → Photos import → automatic frames (SE home‑button frame, MacBook Pro 14″ notch frame, no frame for a square).
  A real cover screenshot matched "iPhone Duo – Cover Display" exactly.
* Save to Photos: the PNG was written to the simulator's library; its size matched the layout for the settings in effect.
* Unfolded (`agent-device fold open`): side-by-side editor; a real inner screenshot matched "iPhone Duo – Unfolded" exactly and was framed in landscape.
* Not exercised: the Shortcuts action at runtime, Files export, share sheet, paste, drag out.
