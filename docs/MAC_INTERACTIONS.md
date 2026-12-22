# ShotMat on the Mac

The Mac is not an enlarged iPhone. It is a desk where screenshots arrive from the whole system,
several apps are open at once, and the output is dragged somewhere else. The Mac target keeps the
iPhone's renderer and design language but changes the chrome, input model and workflow.

## Window and chrome

- **One editor window.** A SwiftUI `Window` scene (`main`) instead of a stack of documents; the app is
  a utility, not a document browser. Closing it leaves ShotMat in the menu bar; clicking the Dock icon
  brings it back. Window tabs are disabled.
- **Native toolbar.** Unified compact title bar with the system traffic lights. The title carries the
  app name and a live subtitle (`3 screenshots · iPhone 17 Pro`). The trailing toolbar has an Add
  menu, Preview and the coral **Export** menu; the leading button shows/hides the inspector.
- **Resizable inspector.** A 9 pt hit target on the hairline divider changes to the left/right resize
  cursor, drags between 340 and 520 pt (380 pt default), and double-click resets to 380. The width is
  persisted in `@AppStorage("inspectorWidth")`. The panel uses a purpose-built dense scroll layout,
  not a stock macOS `Form`, so segmented pickers and sliders never clip at narrow widths.
- **Warm stage.** `Theme.stage` is a warm tinted neutral in both appearances; the framed screenshot is
  always the hero. The inspector uses `Theme.panel`, and the status bar uses the same panel tone with
  a hairline.
- **Status bar.** Left: a coral count badge, the count, and the selected frame's name. Right: the
  exact PNG size (grouped digits) and a **Drag to share** chip that drags a rendered PNG out.
- **Zoom cluster.** Bottom-right `− Fit +` control. The label shows Fit or the real on-screen scale
  (output pixels per screen pixel); clicking it zooms to fit. Pinch with the trackpad or use the
  View menu shortcuts.
- **Full screen.** The green title-bar button and `⌃⌘F` use native macOS full screen.

## Menu bar

The menu bar is the complete command surface, not a duplicate of the toolbar. A shared
`MacCommandCenter` publishes the editor's live actions; menu validation therefore stays correct as
screenshots are added, reordered or removed. The standard **Edit** menu is left intact so text fields
keep their normal ⌘C/⌘V; screenshot copy and paste use the shifted variants.

| Menu | Items |
|---|---|
| File | New Session (⌘N), Open Images… (⌘O), Choose from Photos…, Export Images… (⌘E) |
| Edit | Standard editing, including document undo/redo + Paste Screenshot (⇧⌘V), Copy Framed Image (⇧⌘C), Share Framed Image… (⇧⌘E) |
| View | Show Preview (⇧⌘P), Show/Hide Inspector (⌥⌘I), Zoom In/Out/Fit/Actual Size, the five inspector tabs (⌘1–⌘5) |
| Screenshot | Frame Latest Screenshot (⇧⌘S), Move Left/Right (⌥⌘←/→), Remove Selected (⌘⌫), Remove All… (⇧⌘⌫) |

`New Session` and `Remove All` ask before clearing the canvas. `Export Images…` is disabled while a
render is in flight.

## Undo and redo

Document edits use the window's `UndoManager`, so the standard Edit menu's Undo/Redo items work, show
the action name ("Undo Remove Screenshot") and keep text-field undo intact. Each discrete action
(add, remove, reorder, frame change, tent flip, apply-to-all) closes its own undo group, so one
action is one step. Two kinds of burst coalesce:

- A drag-to-reorder (which swaps neighbours repeatedly) or a move command within 0.6 s is one step.
- Continuous style edits (sliders, colour wells) are one step per 0.6 s burst, recorded from the
  state before the burst.

Undo restores the full document snapshot (screenshots, selection, style and background photo) and
registers the inverse for redo.

## Canvas and pointer

- **No long-press.** A device can be dragged directly with the mouse; neighbouring devices swap as its
  centre crosses them. Clicking selects; double-clicking selects and opens the Frame inspector.
- **Hover tells the truth.** Hovering a device draws an accent outline and switches to the pointing
  hand; `help` tooltips name the interaction. Selected devices keep a coral underline.
- **Context menu.** Move Left, Move Right, Inspect Frame and Remove (disabled at the ends). The same
  actions are exposed as accessibility actions.
- **Zoom and pan.** Trackpad pinch changes the stage zoom; double-clicking the stage background toggles
  between fit and 2×; dragging the background pans when zoomed. `⌘+`, `⌘−`, `⌘0` and `⌥⌘0` (Actual
  Size) are available from the View menu. All zoom percentages are real output-pixel scales, not
  arbitrary multipliers.
- **Drag out.** The status-bar chip uses the same lazy PNG renderer as the iPhone preview, so dragging
  into Finder, Mail or Messages produces the final framed image without opening the Export panel.

## Getting screenshots in

| Path | Mac behaviour |
|---|---|
| Watched folder | Desktop by default (or any folder chosen in Settings). A `DispatchSource` watches for writes; new files whose names look like macOS captures are loaded and framed. Folder enumeration and `open()` run off the main thread so a privacy prompt can never hold up the window. |
| Frame Latest Screenshot | Newest image in the watched folder (screenshot name preferred, newest image otherwise). |
| Open Images… | Native open panel, multiple selection. |
| Choose from Photos… | SwiftUI `PhotosPicker` / Photos library. |
| Paste Screenshot | General pasteboard: file URLs first, then images. Multiple images are supported. |
| Finder and Dock | `CFBundleDocumentTypes` registers `public.image`; `NSApplicationDelegate.application(_:open:)` queues URLs, and Finder/Dock drops arrive in the editor. |
| Drag and drop | Drop files or image data anywhere in the window; an accent dashed overlay reads “Drop to frame”. |

New captures are added automatically only when **Settings › Frame new screenshots automatically** is
on (default). The app bounces the Dock icon to request attention if it is not active rather than
stealing focus.

## Getting images out

| Action | Mac behaviour |
|---|---|
| Export Images… (⌘E) | `NSSavePanel` for one image, `NSOpenPanel` folder chooser for separate images. File names are human-readable (`Framed Screenshot 2.png`). |
| Share… (⇧⌘E) | Renders PNGs to a temporary folder, then `NSSharingServicePicker` anchored to the window (AirDrop, Mail, Messages, Notes, etc.). |
| Copy Framed Image (⇧⌘C) | Each PNG becomes its own general-pasteboard item. |
| Save to Photos | `PHPhotoLibrary` add-only, with macOS permission copy. |
| Drag to share | Status-bar chip drags a lazily rendered PNG out. |

All rendering uses the shared tiled `FrameRenderer`; the progress overlay appears before the first
frame is drawn, and encoding/temp writes happen off the main actor.

## Preview window

A separate `Window` scene (`preview`) rather than an iOS full-screen cover: dark warm stage, native
full screen, arrow keys and the toolbar chevrons page through separate-image output, pinch or
double-click zooms, and Esc closes. A compact `− Fit +` control mirrors the editor. The preview reads
the same document, so edits appear live.

## Settings

⌘, opens a native grouped Settings window:

- Frame new screenshots automatically (default on).
- Screenshot folder, chosen through `NSOpenPanel`; the path and a security-scoped bookmark are stored
  so access survives relaunches. “Use Desktop” restores the default.
- Appearance: System / Light / Dark. Applied to the editor with `preferredColorScheme`; the preview
  stays intentionally dark.

## Sandboxing and permissions

`Mac/ShotMat.entitlements` enables:

- App Sandbox.
- User-selected files read/write (open and save panels, drag and drop).
- Desktop and Downloads read-only (screenshot watching).
- App-scoped bookmarks (custom screenshot folders).
- Photos library add access.

No network entitlement is requested. The app is ad-hoc runnable via a Debug build; distribution needs
the normal Signing & Capabilities team.

## Platform-specific debugging

- `-ShotMatWindowShot <path>` writes the editor's content, Core Animation layer and window frame to
  PNGs. This is how the Mac UI is reviewed from a terminal where screen recording is unavailable.
- `-ShotMatPreviewShot <path>` captures the preview window.
- `-ShotMatOpenPreview` opens the preview window at launch.
- `-ShotMatDemoImages <folder>` still works for unsigned debug builds; the sandboxed app needs the
  images chosen through the app.

## What intentionally did not carry over

- The iOS photo-library “latest screenshot” lookup, share sheet and action sheets. The Mac uses the
  watched folder, `NSSharingServicePicker` and a native save panel.
- Long-press gestures, navigation bars, sheets used as primary chrome, presentation detents and the
  Duo hinge layouts. The Mac editor is a single arrangement: stage plus resizable inspector.
- A splash screen on every launch. The Mac opens straight into the editor; the iPhone keeps its
  branded launch animation.
