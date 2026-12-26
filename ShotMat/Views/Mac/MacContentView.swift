#if os(macOS)
import AppKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// The Mac editor. Native window toolbar and inspector, a stage that owns the canvas, and an
/// export path built on the Mac's save panel and sharing services rather than an iOS share sheet.
struct MacContentView: View {
    @Environment(ShotMatDocument.self) private var doc
    @Environment(\.openWindow) private var openWindow
    @Environment(\.displayScale) private var displayScale
    @Environment(\.undoManager) private var undoManager

    @AppStorage("inspectorVisible") private var inspectorVisible = true
    @AppStorage("inspectorWidth") private var inspectorWidth = 380.0
    @AppStorage("inspectorTab") private var inspectorTabRaw = InspectorTab.frame.rawValue
    @AppStorage(ScreenshotLibrary.autoFrameDefaultsKey) private var autoFrame = true
    @AppStorage(ScreenshotLibrary.bookmarkDefaultsKey) private var folderBookmark: Data?
    @AppStorage(ScreenshotLibrary.appearanceDefaultsKey) private var appearanceRaw = MacAppearance.system.rawValue

    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showImporter = false
    @State private var showPhotoPicker = false
    @State private var confirmClear = false
    @State private var exportStatus: String?
    @State private var toast: String?
    @State private var errorMessage: String?
    @State private var dropTargeted = false
    @State private var zoom: CGFloat = 1
    @State private var fitScale: CGFloat = 1
    @State private var renderCache: MacRenderCache?
    @State private var watcher = ScreenshotWatcher()
    @State private var dividerStartWidth: CGFloat?
    @State private var dividerHovered = false

    private var tab: Binding<InspectorTab> {
        Binding(get: { InspectorTab(rawValue: inspectorTabRaw) ?? .frame },
                set: { inspectorTabRaw = $0.rawValue })
    }

    private var showsInspector: Bool {
        inspectorVisible && !doc.screenshots.isEmpty
    }

    private var resolvedInspectorWidth: CGFloat {
        min(max(inspectorWidth, 340), 520)
    }

    var body: some View {
        GeometryReader { geo in
            HStack(alignment: .top, spacing: 0) {
                VStack(spacing: 0) {
                    if doc.screenshots.isEmpty {
                        MacEmptyState(onOpenImages: { showImporter = true },
                                      onChooseFromPhotos: { showPhotoPicker = true },
                                      onPaste: paste,
                                      onFrameLatest: frameLatest,
                                      onAddImage: { doc.add([$0]) })
                    } else {
                        MacCanvasStage(zoom: $zoom, onInspect: { id in
                            doc.selectedID = id
                            tab.wrappedValue = .frame
                            if !inspectorVisible { inspectorVisible = true }
                        }, onFitScaleChange: { fitScale = $0 })
                        MacStatusBar(renderForDrag: {
                        await FrameRenderer.renderAsync(shots: doc.screenshots, style: doc.style,
                                                        photo: doc.backgroundPhoto)
                    })
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if showsInspector {
                    inspectorDivider
                    MacInspectorPanel(tab: tab, actions: exportActions)
                        .frame(width: resolvedInspectorWidth, height: geo.size.height)
                        .background(Theme.panel)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .animation(.snappy(duration: 0.22), value: showsInspector)
        .background(Theme.stage)
        .tint(Theme.accent)
        .preferredColorScheme(MacAppearance(rawValue: appearanceRaw)?.colorScheme)
        .navigationTitle("ShotMats")
        .navigationSubtitle(subtitle)
        .toolbar { toolbar }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.image], allowsMultipleSelection: true) { result in
            if case let .success(urls) = result { doc.add(ImageImporter.load(urls: urls)) }
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $pickerItems, maxSelectionCount: 10, matching: .images)
        .onChange(of: pickerItems) { _, items in
            guard !items.isEmpty else { return }
            Task {
                let images = await ImageImporter.load(items)
                doc.add(images)
                pickerItems = []
            }
        }
        .alert("Remove all screenshots?", isPresented: $confirmClear) {
            Button("Remove All", role: .destructive) {
                withAnimation(.snappy(duration: 0.25)) { doc.clear() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This clears the canvas. Your frame, background and layout settings are kept.")
        }
        .alert("ShotMats", isPresented: Binding(get: { errorMessage != nil },
                                              set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
        .overlay(alignment: .bottomLeading) {
            if let toast {
                Text(toast)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(.regularMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08)))
                    .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
                    .padding(.leading, 16)
                    .padding(.bottom, 42)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .overlay {
            if let exportStatus {
                ZStack {
                    Color.black.opacity(0.12).ignoresSafeArea()
                    VStack(spacing: 12) {
                        ProgressView().controlSize(.large)
                        Text(exportStatus).font(.system(size: 12, weight: .semibold))
                    }
                    .padding(.horizontal, 26).padding(.vertical, 22)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .shadow(color: .black.opacity(0.22), radius: 24, y: 10)
                    .accessibilityElement(children: .combine)
                }
                .transition(.opacity)
            }
        }
        .overlay {
            if dropTargeted {
                dropHighlight
            }
        }
        .onDrop(of: [.fileURL, .image], isTargeted: $dropTargeted) { providers in
            loadDropped(providers)
        }
        .onOpenURL { url in
            doc.add(ImageImporter.load(urls: [url]))
        }
        .onReceive(NotificationCenter.default.publisher(for: .shotMatOpenURLs)) { _ in
            importQueuedURLs()
        }
        .onAppear {
            Task {
                // Let the window appear before touching the screenshot folder.
                try? await Task.sleep(for: .milliseconds(600))
                doc.undoManager = undoManager ?? NSApp.keyWindow?.undoManager
                loadDemoImagesIfRequested()
                importQueuedURLs()
                startWatching()
                MacWindowSnapshot.captureIfRequested()
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("-ShotMatOpenPreview") {
                    try? await Task.sleep(for: .milliseconds(400))
                    openWindow(id: "preview")
                }
                #endif
            }
        }
        .onDisappear {
            watcher.stop()
            MacCommandCenter.shared.actions = ShotMatActions()
        }
        .onChange(of: folderBookmark) { _, _ in startWatching() }
        .onChange(of: doc.screenshots.count) { old, new in
            if old == 0, new > 0 { inspectorVisible = true }
        }
        .animation(.snappy(duration: 0.2), value: exportStatus)
        .animation(.snappy(duration: 0.22), value: toast)
        .animation(.snappy(duration: 0.2), value: dropTargeted)
        .onChange(of: commandState, initial: true) { _, _ in publishCommands() }
    }

    // MARK: Chrome

    /// Thin hairline with a wide invisible drag target. Drag to resize, double-click to reset.
    private var inspectorDivider: some View {
        ZStack {
            Rectangle()
                .fill(dividerHovered ? Theme.accent.opacity(0.55) : Theme.hairline)
                .frame(width: 1)
            Color.clear
                .frame(width: 9)
                .contentShape(Rectangle())
        }
        .frame(width: 9)
        .frame(maxHeight: .infinity)
        .contentShape(Rectangle())
        .onHover { inside in
            dividerHovered = inside
            if inside { NSCursor.resizeLeftRight.set() } else { NSCursor.arrow.set() }
        }
        .gesture(
            DragGesture(minimumDistance: 1)
                .onChanged { value in
                    if dividerStartWidth == nil { dividerStartWidth = inspectorWidth }
                    let start = dividerStartWidth ?? resolvedInspectorWidth
                    inspectorWidth = min(max(start - value.translation.width, 340), 520)
                }
                .onEnded { _ in dividerStartWidth = nil }
        )
        .onTapGesture(count: 2) {
            withAnimation(.snappy(duration: 0.2)) { inspectorWidth = 380 }
        }
        .help("Drag to resize the inspector; double-click to reset")
        .accessibilityLabel("Inspector divider")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: inspectorWidth = min(resolvedInspectorWidth + 20, 520)
            case .decrement: inspectorWidth = max(resolvedInspectorWidth - 20, 340)
            @unknown default: break
            }
        }
    }

    private var commandState: CommandState {
        CommandState(ids: doc.screenshots.map(\.id), selected: doc.selectedID,
                     inspector: showsInspector, exporting: exportStatus != nil)
    }

    private struct CommandState: Equatable {
        let ids: [UUID]
        let selected: UUID?
        let inspector: Bool
        let exporting: Bool
    }

    private func publishCommands() {
        MacCommandCenter.shared.actions = menuActions
    }

    private var subtitle: String {
        guard !doc.screenshots.isEmpty else { return "Drop a screenshot to begin" }
        let count = doc.screenshots.count
        let noun = count == 1 ? "screenshot" : "screenshots"
        if let index = doc.selectedIndex {
            return "\(count) \(noun) · \(doc.screenshots[index].frame.title)"
        }
        return "\(count) \(noun)"
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            Button {
                inspectorVisible.toggle()
            } label: {
                Image(systemName: "sidebar.right")
            }
            .help(showsInspector ? "Hide the inspector (⌥⌘I)" : "Show the inspector (⌥⌘I)")
            .disabled(doc.screenshots.isEmpty)
        }

        ToolbarItemGroup(placement: .primaryAction) {
            Menu {
                Button { showImporter = true } label: { Label("Open Images…", systemImage: "folder") }
                Button { showPhotoPicker = true } label: { Label("Choose from Photos…", systemImage: "photo.on.rectangle") }
                Button(action: paste) { Label("Paste Screenshot", systemImage: "doc.on.clipboard") }
                Button(action: frameLatest) { Label("Frame Latest Screenshot", systemImage: "camera.viewfinder") }
            } label: {
                Label("Add Screenshots", systemImage: "plus")
                    .labelStyle(.iconOnly)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Add screenshots")

            Button {
                openWindow(id: "preview")
            } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
            }
            .help("Open the preview window (⇧⌘P)")
            .disabled(doc.screenshots.isEmpty)

            exportMenu
        }
    }

    private var exportMenu: some View {
        Menu {
            Button { startExport(.files) } label: { Label("Export PNG…", systemImage: "square.and.arrow.down") }
            Button { startExport(.copy) } label: { Label("Copy Image", systemImage: "doc.on.doc") }
            Button { startExport(.share) } label: { Label("Share…", systemImage: "square.and.arrow.up") }
            Divider()
            Button { startExport(.photos) } label: { Label("Save to Photos", systemImage: "photo.badge.arrow.down") }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "square.and.arrow.up").fontWeight(Theme.controlIconWeight)
                Text("Export")
                Image(systemName: "chevron.down").font(.system(size: 8, weight: Theme.controlIconWeight))
            }
            .font(.system(size: 12, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 11)
            .frame(height: 26)
            .background(Theme.accent, in: Capsule())
            .opacity(doc.screenshots.isEmpty || exportStatus != nil ? 0.5 : 1)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .disabled(doc.screenshots.isEmpty || exportStatus != nil)
        .help("Export the framed image (⌘E)")
    }

    private var dropHighlight: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 2.5, dash: [10, 6]))
            .background(Theme.accent.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                VStack(spacing: 8) {
                    Image(systemName: "square.and.arrow.down.on.square")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(Theme.accent)
                    Text("Drop to frame")
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(Theme.ink)
                }
            }
            .padding(12)
            .allowsHitTesting(false)
            .transition(.opacity)
    }

    // MARK: Actions

    private var exportActions: ExportActions {
        ExportActions(share: { startExport(.share) },
                      saveToPhotos: { startExport(.photos) },
                      copy: { startExport(.copy) },
                      saveToFiles: { startExport(.files) })
    }

    private var menuActions: ShotMatActions {
        let selected = doc.selectedIndex
        return ShotMatActions(
            hasScreenshots: !doc.screenshots.isEmpty,
            hasSelection: selected != nil,
            canMoveLeft: (selected ?? 0) > 0,
            canMoveRight: selected.map { $0 < doc.screenshots.count - 1 } ?? false,
            isInspectorVisible: showsInspector,
            isExporting: exportStatus != nil,
            newSession: { if !doc.screenshots.isEmpty { confirmClear = true } },
            openImages: { showImporter = true },
            chooseFromPhotos: { showPhotoPicker = true },
            pasteScreenshot: paste,
            frameLatest: frameLatest,
            exportImages: { startExport(.files) },
            copyImage: { startExport(.copy) },
            shareImage: { startExport(.share) },
            saveToPhotos: { startExport(.photos) },
            removeSelected: {
                if let id = doc.selectedID {
                    withAnimation(.snappy(duration: 0.22)) { doc.remove(id) }
                }
            },
            removeAll: { confirmClear = true },
            moveLeft: {
                if let id = doc.selectedID { withAnimation(.snappy(duration: 0.22)) { doc.move(id, by: -1) } }
            },
            moveRight: {
                if let id = doc.selectedID { withAnimation(.snappy(duration: 0.22)) { doc.move(id, by: 1) } }
            },
            showPreview: { openWindow(id: "preview") },
            toggleInspector: {
                if !doc.screenshots.isEmpty { inspectorVisible.toggle() }
            },
            selectTab: { newTab in
                tab.wrappedValue = newTab
                if !inspectorVisible { inspectorVisible = true }
            },
            zoomIn: { zoom = min(max(zoom * 1.25, 0.1), 16) },
            zoomOut: { zoom = min(max(zoom / 1.25, 0.1), 16) },
            zoomToFit: { zoom = 1 },
            actualSize: {
                let scale = max(fitScale * displayScale, 0.0001)
                zoom = min(max(1 / scale, 0.1), 16)
            }
        )
    }

    // MARK: Import

    private func paste() {
        let images = ImageImporter.pasteboardImages()
        if images.isEmpty {
            show("No image on the clipboard")
        } else {
            doc.add(images)
        }
    }

    private func frameLatest() {
        if folderBookmark == nil, ScreenshotLibrary.chooseFolder() == nil { return }
        Task {
            guard let image = await ImageImporter.latestScreenshot() else {
                errorMessage = "No screenshots found. Check the screenshot folder in Settings."
                return
            }
            doc.add([image])
            show("Framed the latest screenshot")
        }
    }

    private func importQueuedURLs() {
        let urls = OpenURLQueue.shared.take()
        guard !urls.isEmpty else { return }
        doc.add(ImageImporter.load(urls: urls))
    }

    private func startWatching() {
        watcher.onNewScreenshot = { url in
            let autoFrame = UserDefaults.standard.object(forKey: ScreenshotLibrary.autoFrameDefaultsKey) as? Bool ?? true
            guard autoFrame else { return }
            if let image = ScreenshotLibrary.loadImage(at: url) {
                doc.add([image])
                show("Added \(url.deletingPathExtension().lastPathComponent)")
                if !NSApp.isActive {
                    NSApp.requestUserAttention(.informationalRequest)
                }
            }
        }
        guard let folder = ScreenshotLibrary.resolvedFolder() else { watcher.stop(); return }
        watcher.start(folder: folder)
    }

    private func loadDropped(_ providers: [NSItemProvider]) -> Bool {
        guard !providers.isEmpty else { return false }
        let collector = DropCollector()
        collector.onComplete = { images in
            guard !images.isEmpty else {
                show("Couldn’t read those images")
                return
            }
            doc.add(images)
        }
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                collector.expect()
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    var url: URL?
                    if let data = item as? Data { url = URL(dataRepresentation: data, relativeTo: nil) }
                    if let direct = item as? URL { url = direct }
                    if let nsurl = item as? NSURL { url = nsurl as URL }
                    let images = url.map { ImageImporter.load(urls: [$0]) } ?? []
                    collector.finish(images)
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                collector.expect()
                provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                    let image = data.flatMap(UIImage.init(data:))
                    collector.finish(image.map { [$0] } ?? [])
                }
            }
        }
        collector.begin()
        return true
    }

    private func loadDemoImagesIfRequested() {
        #if DEBUG
        guard doc.screenshots.isEmpty else { return }
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-ShotMatDemoImages"), args.indices.contains(i + 1) else { return }
        let folder = URL(fileURLWithPath: args[i + 1], isDirectory: true)
        let files = (try? FileManager.default.contentsOfDirectory(at: folder,
                                                                  includingPropertiesForKeys: nil)) ?? []
        let images = files.filter { ["png", "jpg", "jpeg"].contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .compactMap { UIImage(contentsOfFile: $0.path) }
        doc.add(images)
        #endif
    }

    // MARK: Export

    private var renderFingerprint: MacRenderFingerprint {
        MacRenderFingerprint(ids: doc.screenshots.map(\.id),
                             sizes: doc.screenshots.map(\.pixelSize),
                             frames: doc.screenshots.map(\.frame),
                             style: doc.style,
                             photo: doc.backgroundPhoto.map(ObjectIdentifier.init))
    }

    private func renderOutputs() async -> [UIImage] {
        let fingerprint = renderFingerprint
        if let renderCache, renderCache.fingerprint == fingerprint { return renderCache.images }
        let images = await FrameRenderer.renderOutputsAsync(shots: doc.screenshots, style: doc.style,
                                                            photo: doc.backgroundPhoto)
        let pixels = images.reduce(0) { $0 + $1.pixelWidth * $1.pixelHeight }
        renderCache = pixels <= 30_000_000 ? MacRenderCache(fingerprint: fingerprint, images: images) : nil
        return images
    }

    private func startExport(_ kind: ExportKind) {
        guard exportStatus == nil, !doc.screenshots.isEmpty else { return }
        let attempt = ExportAttempt(kind, document: doc)
        exportStatus = "Preparing export…"
        Task { @MainActor in
            await Task.yield()
            try? await Task.sleep(for: .milliseconds(60))
            let images = await renderOutputs()
            guard images.count == attempt.expectedCount else {
                attempt.fail(.render)
                finishExport()
                errorMessage = "Couldn’t render the export."
                return
            }
            let pngData = await Task.detached(priority: .userInitiated) {
                images.compactMap { $0.pngData() }
            }.value
            guard pngData.count == images.count else {
                attempt.fail(.encode)
                finishExport()
                errorMessage = "Couldn’t encode the export."
                return
            }

            switch kind {
            case .files:
                finishExport()
                do {
                    let urls = try await MacExporter.export(pngData: pngData)
                    attempt.complete()
                    show(urls.count == 1 ? "Exported \(urls[0].lastPathComponent)" : "Exported \(urls.count) images")
                } catch MacExportError.cancelled {
                    attempt.cancel()
                } catch {
                    attempt.fail(.files, error: error)
                    errorMessage = error.localizedDescription
                }
            case .share:
                let urls = await Task.detached(priority: .userInitiated) {
                    ImageExporter.temporaryFiles(pngData: pngData)
                }.value
                finishExport()
                guard urls.count == pngData.count else {
                    attempt.fail(.sharePreparation)
                    errorMessage = "Couldn’t prepare the share."
                    return
                }
                MacSharing.present(urls: urls, attempt: attempt)
            case .copy:
                guard ImageExporter.copy(pngData: pngData) else {
                    attempt.fail(.copy)
                    exportStatus = nil
                    errorMessage = "Couldn’t copy the export."
                    return
                }
                attempt.complete()
                finishExport()
                show(pngData.count == 1 ? "Copied image" : "Copied \(pngData.count) images")
            case .photos:
                exportStatus = "Saving to Photos…"
                do {
                    try await ImageExporter.saveToPhotos(pngData: pngData)
                    attempt.complete()
                    finishExport()
                    show(pngData.count == 1 ? "Saved to Photos" : "Saved \(pngData.count) images to Photos")
                } catch {
                    attempt.fail(.photos, error: error)
                    finishExport()
                    errorMessage = error.localizedDescription
                }
            }
        }
    }

    private func finishExport() { exportStatus = nil }

    private func show(_ message: String) {
        toast = message
        Task {
            try? await Task.sleep(for: .seconds(2.2))
            if toast == message { toast = nil }
        }
    }
}

// MARK: - Status bar

private struct MacStatusBar: View {
    @Environment(ShotMatDocument.self) private var doc
    let renderForDrag: @MainActor () async -> UIImage?

    var body: some View {
        HStack(spacing: 8) {
            Text("\(doc.screenshots.count)")
                .font(.system(size: 10, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(Theme.accent)
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(Theme.accent.opacity(0.13), in: Capsule())
            Text(doc.screenshots.count == 1 ? "screenshot" : "screenshots")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.ink.opacity(0.5))

            if let index = doc.selectedIndex {
                Text("·").foregroundStyle(Theme.ink.opacity(0.25))
                Text(doc.screenshots[index].frame.title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.ink.opacity(0.6))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 12)

            dragChip
                .onDrag { asyncPNGProvider(renderForDrag) }
                .help("Drag the framed image to Finder, Messages or another app")

            Text(outputSummary)
                .font(.system(size: 11, weight: .medium).monospacedDigit())
                .foregroundStyle(Theme.ink.opacity(0.45))
                .lineLimit(1)
        }
        .padding(.horizontal, 16)
        .frame(height: 30)
        .background(Theme.panel)
        .overlay(alignment: .top) { Rectangle().fill(Theme.hairline).frame(height: 1) }
    }

    private var dragChip: some View {
        HStack(spacing: 4) {
            Image(systemName: "hand.draw")
                .font(.system(size: 10, weight: .semibold))
            Text("Drag to share")
                .font(.system(size: 10, weight: .semibold))
        }
        .foregroundStyle(Theme.ink.opacity(0.45))
        .padding(.horizontal, 8).padding(.vertical, 3)
        .background(Theme.ink.opacity(0.05), in: Capsule())
        .contentShape(Capsule())
        .accessibilityLabel("Drag framed image out of the window")
    }

    private var outputSummary: String {
        guard !doc.screenshots.isEmpty else { return "" }
        if doc.style.multiOutput == .separate, doc.screenshots.count > 1 {
            return "\(doc.screenshots.count) separate PNGs"
        }
        let size = FrameRenderer.outputSize(shots: doc.screenshots, style: doc.style)
        return "\(size.width.formatted()) × \(size.height.formatted()) PNG"
    }
}

// MARK: - Drop helper

/// Collects asynchronous NSItemProvider loads before adding them to the document.
private final class DropCollector {
    private var pending = 0
    private var images: [UIImage] = []
    var onComplete: (([UIImage]) -> Void)?

    func expect() { pending += 1 }

    func finish(_ newImages: [UIImage]) {
        DispatchQueue.main.async {
            self.images.append(contentsOf: newImages)
            self.pending -= 1
            self.check()
        }
    }

    func begin() { check() }

    private func check() {
        guard pending == 0, let onComplete else { return }
        self.onComplete = nil
        onComplete(images)
    }
}

// MARK: - Render cache

private struct MacRenderFingerprint: Equatable {
    let ids: [UUID]
    let sizes: [PixelSize]
    let frames: [FrameChoice]
    let style: FrameStyle
    let photo: ObjectIdentifier?
}

private struct MacRenderCache {
    let fingerprint: MacRenderFingerprint
    let images: [UIImage]
}
#endif
