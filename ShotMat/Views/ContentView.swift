#if os(iOS)
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct ShareItem: Identifiable {
    let id = UUID()
    let urls: [URL]
    let attempt: ExportAttempt
}

struct ContentView: View {
    @Environment(ShotMatDocument.self) private var doc
    @Environment(\.openURL) private var openURL
    @State private var loadingLatest = false
    @State private var screenshotError: ImageImporter.ScreenshotError?

    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var tab: InspectorTab = .frame
    @State private var showImporter = false
    @State private var showPhotoPicker = false
    @State private var fileAttempt: ExportAttempt?
    @State private var showExporter = false
    @State private var exportDocuments: [PNGDocument] = []
    @State private var shareItem: ShareItem?
    @State private var toast: String?
    @State private var confirmClear = false
    @State private var showOnboarding = false
    @State private var previewExpanded = false
    @GestureState private var expansion: CGFloat = 0
    @State private var posture: HingePosture = .unavailable
    @State private var exportStatus: String?
    @State private var renderCache: RenderCache?
    @State private var showExportOptions = false
    #if DEBUG
    @State private var dragProbeResult: String?
    @State private var dragProbeTargeted = false
    #endif

    var body: some View {
        Group {
            if doc.screenshots.isEmpty {
                EmptyStateView(onPhotos: { showPhotoPicker = true },
                               onFiles: { showImporter = true },
                               onPaste: paste,
                               onLatest: latestScreenshot,
                               onHelp: { showOnboarding = true })
            } else {
                editor
            }
        }
        .dropDestination(for: Data.self) { items, _ in
            let images = items.compactMap(UIImage.init(data:))
            doc.add(images)
            return !images.isEmpty
        }
        .onChange(of: pickerItems) { _, items in
            guard !items.isEmpty else { return }
            Task {
                let images = await ImageImporter.load(items)
                doc.add(images)
                pickerItems = []
            }
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $pickerItems, maxSelectionCount: 10, matching: .images)
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.image], allowsMultipleSelection: true) { result in
            if case let .success(urls) = result { doc.add(ImageImporter.load(urls: urls)) }
        }
        .fileExporter(isPresented: $showExporter, documents: exportDocuments, contentTypes: [.png]) { result in
            defer { fileAttempt = nil }
            switch result {
            case .success(let urls) where urls.count == exportDocuments.count:
                fileAttempt?.complete()
                show("Saved to Files")
            case .success: fileAttempt?.fail(.files)
            case .failure(let error): fileAttempt?.fail(.files, error: error)
            }
        } onCancellation: {
            fileAttempt?.cancel()
            fileAttempt = nil
        }
        .sheet(item: $shareItem) { item in
            ActivityView(items: item.urls, attempt: item.attempt).presentationDetents([.medium, .large])
        }
        .onChange(of: doc.screenshots.isEmpty) { _, empty in
            if empty { previewExpanded = false }
        }
        .sheet(isPresented: $showOnboarding) {
            OnboardingView { showOnboarding = false }
        }
        .alert(screenshotError?.title ?? "", isPresented: Binding(
            get: { screenshotError != nil },
            set: { if !$0 { screenshotError = nil } }
        ), presenting: screenshotError) { error in
            if error == .restricted {
                Button("Open Files") { showImporter = true }
            } else {
                Button("Choose from Photos") { showPhotoPicker = true }
            }
            if error == .denied || error == .limited {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { error in
            Text(error.message)
        }
        .confirmationDialog("Remove all screenshots?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Remove All", role: .destructive) { doc.clear() }
        }
        .confirmationDialog("Export", isPresented: $showExportOptions, titleVisibility: .visible) {
            Button { startExport(.share) } label: { Label("Share…", systemImage: "square.and.arrow.up") }
            Button { startExport(.photos) } label: { Label("Save to Photos", systemImage: "photo.badge.arrow.down") }
            Button { startExport(.copy) } label: { Label("Copy", systemImage: "doc.on.doc") }
            Button { startExport(.files) } label: { Label("Save to Files", systemImage: "folder") }
            Button("Export Settings…") {
                previewExpanded = false
                tab = .export
            }
            Button("Cancel", role: .cancel) {}
        }
        .overlay(alignment: .top) {
            if let toast {
                Text(toast)
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(.regularMaterial, in: Capsule())
                    .shadow(radius: 8, y: 4)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .overlay {
            if let exportStatus = loadingLatest ? "Loading screenshot…" : exportStatus {
                ZStack {
                    Color.black.opacity(0.18).ignoresSafeArea()
                    VStack(spacing: 12) {
                        ProgressView().controlSize(.large)
                        Text(exportStatus).font(.subheadline.weight(.semibold))
                    }
                    .padding(.horizontal, 26).padding(.vertical, 22)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .shadow(color: .black.opacity(0.2), radius: 20, y: 8)
                    .accessibilityElement(children: .combine)
                }
                .transition(.opacity)
            }
        }
        #if DEBUG
        .overlay(alignment: .bottomTrailing) {
            if ProcessInfo.processInfo.arguments.contains("-ShotMatDragProbe") {
                dragProbeTarget
            }
        }
        #endif
        .animation(.easeInOut(duration: 0.18), value: exportStatus)
        .animation(.spring(duration: 0.35), value: toast)
        .fontDesign(.rounded)
        .tint(Theme.accent)
    }

    // MARK: Editor

    private var editor: some View {
        GeometryReader { geo in
            let layout = EditorLayout.resolve(size: geo.size, insets: geo.safeAreaInsets, posture: posture,
                                              isPad: UIDevice.current.userInterfaceIdiom == .pad)
            let sideControls = posture == .closed || (posture != .unavailable && geo.size.width > geo.size.height)
            Group {
                if sideControls {
                    NavigationStack {
                        arrangement(layout, size: geo.size, sideControls: true)
                            .toolbar { toolbar(sideControls: true, compactInspector: layout.compactInspector) }
                    }
                } else if layout == .stacked {
                    NavigationStack {
                        arrangement(layout, size: geo.size, sideControls: false)
                            .navigationTitle("ShotMats")
                            .navigationBarTitleDisplayMode(.inline)
                            .toolbar { toolbar(sideControls: false) }
                    }
                } else {
                    arrangement(layout, size: geo.size, sideControls: false)
                }
            }
            .animation(.smooth(duration: 0.28), value: previewExpanded)
            .onChange(of: tab) { _, _ in previewExpanded = false }
            .animation(.spring(duration: 0.45, bounce: 0.15), value: layout)
        }
        .background { HingeReader(posture: $posture) }
    }

    @ViewBuilder
    private func arrangement(_ layout: EditorLayout, size: CGSize, sideControls: Bool) -> some View {
        let inspector = InspectorPanel(tab: $tab, actions: exportActions, showsTabs: !sideControls,
                                       compactInspector: sideControls && layout.compactInspector)
        switch layout {
        case .stacked:
            let height = stackedStageHeight(in: size)
            VStack(spacing: 0) {
                preview.frame(height: previewExpanded ? nil : height + expansion * (size.height - height))
                if !previewExpanded { inspector.frame(maxHeight: .infinity) }
            }
            .background(Theme.stage.ignoresSafeArea())

        case let .studio(sidebarWidth):
            HStack(spacing: 0) {
                stagePage(showsHeader: !sideControls)
                if !previewExpanded {
                    inspector
                        .frame(width: sidebarWidth)
                        .frame(width: sidebarWidth * (1 - expansion), alignment: .leading)
                        .clipped()
                        .overlay(alignment: .leading) { Rectangle().fill(Theme.hairline).frame(width: 1) }
                }
            }

        case let .book(hingeX):
            // Two pages meeting at the fold; a clear gutter keeps controls off the crease.
            HStack(spacing: 0) {
                stagePage(showsHeader: !sideControls)
                    .padding(.trailing, previewExpanded ? 0 : EditorLayout.hingeGutter)
                    .frame(width: previewExpanded ? nil : max(hingeX + expansion * (size.width - hingeX), 0))
                    .background(Theme.stage.ignoresSafeArea())
                if !previewExpanded {
                    inspector
                        .padding(.leading, EditorLayout.hingeGutter)
                        .frame(maxWidth: .infinity)
                        .background(Theme.panel.ignoresSafeArea())
                }
            }
            .overlay(alignment: .topLeading) {
                if !previewExpanded {
                    foldShadow(vertical: true).offset(x: hingeX - 12).opacity(1 - expansion)
                }
            }

        case let .flex(hingeY):
            // Fold runs across the screen: stage on the top half, controls on the bottom half.
            VStack(spacing: 0) {
                stagePage(showsHeader: !sideControls)
                    .padding(.bottom, previewExpanded ? 0 : EditorLayout.hingeGutter)
                    .frame(height: previewExpanded ? nil : max(hingeY + expansion * (size.height - hingeY), 0))
                    .background(Theme.stage.ignoresSafeArea())
                if !previewExpanded {
                    inspector
                        .padding(.top, EditorLayout.hingeGutter)
                        .frame(maxHeight: .infinity)
                        .background(Theme.panel.ignoresSafeArea())
                }
            }
            .overlay(alignment: .topLeading) {
                if !previewExpanded {
                    foldShadow(vertical: false).offset(y: hingeY - 12).opacity(1 - expansion)
                }
            }
        }
    }

    private func stackedStageHeight(in size: CGSize) -> CGFloat {
        let canvas = CompositionLayout(shots: doc.screenshots, style: doc.style).canvas
        let fittedCanvas = (size.width - 2 * Theme.Space.lg) * canvas.height / max(canvas.width, 1)
        // + preview padding (top md, bottom xxl) + caption row
        let needed = fittedCanvas + Theme.Space.md + Theme.Space.xxl + 26 + Theme.Space.sm
        return min(max(needed, size.height * 0.34), size.height * 0.56)
    }

    /// Stage with its own header (used whenever the navigation bar is hidden).
    private func stagePage(showsHeader: Bool) -> some View {
        VStack(spacing: 0) {
            if showsHeader {
                stageHeader
                    // Keep the header in its own band above the flexible preview, with an opaque
                    // backing so its buttons always own their hit area.
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.stage)
                    .zIndex(1)
            }
            preview
        }
        .background(Theme.stage.ignoresSafeArea())
    }

    /// A soft shading that marks where the device folds.
    private func foldShadow(vertical: Bool) -> some View {
        let gradient = LinearGradient(colors: [.clear, Theme.ink.opacity(0.08), .clear],
                                      startPoint: vertical ? .leading : .top, endPoint: vertical ? .trailing : .bottom)
        return Rectangle().fill(gradient)
            .frame(width: vertical ? 24 : nil, height: vertical ? nil : 24)
            .frame(maxWidth: vertical ? nil : .infinity, maxHeight: vertical ? .infinity : nil)
            .allowsHitTesting(false)
            .ignoresSafeArea()
    }

    /// Header for the stage when the navigation bar is hidden: wordmark, screenshot count and the
    /// export actions in one row.
    private var stageHeader: some View {
        let side: CGFloat = 38
        return HStack(spacing: Theme.Space.sm) {
            Text("ShotMats")
                .font(Theme.display(26))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            Text("\(doc.screenshots.count)")
                .font(.system(size: 13, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(Theme.accent)
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(Theme.accent.opacity(0.14), in: Capsule())
                .accessibilityLabel("\(doc.screenshots.count) screenshot\(doc.screenshots.count == 1 ? "" : "s")")
            Spacer(minLength: 4)
            addMenu {
                Image(systemName: "plus")
                    .font(.system(size: 16, weight: Theme.controlIconWeight))
                    .foregroundStyle(Theme.accent)
                    .frame(width: side, height: side)
                    .background(Theme.accent.opacity(0.14), in: Circle())
            }
            Menu {
                Button(role: .destructive) { confirmClear = true } label: { Label("Remove All Screenshots", systemImage: "trash") }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: Theme.controlIconWeight))
                    .foregroundStyle(Theme.ink)
                    .frame(width: side, height: side)
                    .background(Theme.ink.opacity(0.07), in: Circle())
            }
            .accessibilityLabel("More")
            exportButton {
                // The worded pill needs room; a narrow page (a Duo book page, Display Zoom, larger
                // text) gets the icon-only pill instead of a wrapped label.
                ViewThatFits(in: .horizontal) {
                    exportPill(worded: true, side: side)
                    exportPill(worded: false, side: side)
                }
            }
        }
        .padding(.horizontal, Theme.Space.lg)
        .padding(.top, Theme.Space.md)
    }

    /// Every way to bring in a screenshot, the same set the empty state offers.
    private func addMenu<L: View>(@ViewBuilder label: () -> L) -> some View {
        Menu {
            Button { showPhotoPicker = true } label: { Label("Choose from Photos", systemImage: "photo.on.rectangle") }
            Button(action: latestScreenshot) { Label("Latest Screenshot", systemImage: "camera.viewfinder") }
            Button(action: paste) { Label("Paste", systemImage: "doc.on.clipboard") }
            Button { showImporter = true } label: { Label("Files", systemImage: "folder") }
        } label: {
            label()
        }
        .accessibilityLabel("Add screenshots")
        .accessibilityIdentifier("addScreenshots")
    }

    private func exportPill(worded: Bool, side: CGFloat) -> some View {
        HStack(spacing: 6) {
            if worded {
                Label { Text("Export") } icon: {
                    Image(systemName: "square.and.arrow.up").fontWeight(Theme.controlIconWeight)
                }
            } else {
                Image(systemName: "square.and.arrow.up").fontWeight(Theme.controlIconWeight)
            }
            Image(systemName: "chevron.down").font(.system(size: 9, weight: Theme.controlIconWeight))
        }
        .font(.system(size: 15, weight: .heavy, design: .rounded))
        .lineLimit(1)
        .fixedSize()
        .foregroundStyle(.white)
        .padding(.horizontal, !worded ? 11 : 16)
        .frame(height: side)
        .background(Theme.accent, in: Capsule())
    }

    /// One visible control that opens the export actions; using an action sheet instead of a
    /// `Menu` keeps VoiceOver's focus on a single button.
    private func exportButton<L: View>(@ViewBuilder label: () -> L) -> some View {
        Button {
            showExportOptions = true
        } label: {
            label()
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Export options")
    }

    @ViewBuilder
    private var preview: some View {
        if previewExpanded {
            ExpandedPreview(doc: doc) { previewExpanded = false }
                .clipped()
        } else {
            CanvasPreview()
                .padding(.horizontal, Theme.Space.lg * (1 - expansion))
                .padding(.top, Theme.Space.md * (1 - expansion))
                .padding(.bottom, Theme.Space.xxl * (1 - expansion))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .simultaneousGesture(
                    MagnifyGesture()
                        .updating($expansion) { value, progress, _ in
                            progress = min(1, max(0, (value.magnification - 1) / 0.5))
                        }
                        .onEnded { value in
                            if value.magnification > 1.12 { previewExpanded = true }
                        }
                )
                .onTapGesture(count: 2) { previewExpanded = true }
                .accessibilityAction(named: "Expand preview") { previewExpanded = true }
        }
    }

    @ToolbarContentBuilder
    private func toolbar(sideControls: Bool, compactInspector: Bool = false) -> some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button { confirmClear = true } label: { Image(systemName: "trash").fontWeight(.regular) }
                .accessibilityLabel("Remove all screenshots")
        }
        ToolbarItem(placement: .topBarTrailing) {
            addMenu { Image(systemName: "plus").fontWeight(.regular) }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button { showExportOptions = true } label: { Image(systemName: "square.and.arrow.up").fontWeight(.regular) }
                .accessibilityLabel("Export options")
        }
        if compactInspector {
            ToolbarItem(placement: .bottomBar) {
                Menu {
                    Picker("Inspector", selection: $tab) {
                        ForEach(InspectorTab.allCases) { item in
                            Label(item.rawValue, systemImage: item.icon).tag(item)
                        }
                    }
                } label: {
                    Label(tab.rawValue, systemImage: tab.icon).fontWeight(.regular)
                }
                .accessibilityLabel("Inspector, \(tab.rawValue)")
            }
        } else if sideControls {
            ToolbarItemGroup(placement: .bottomBar) {
                ForEach(InspectorTab.allCases.filter { $0 != .export }) { item in
                    Button {
                        previewExpanded = false
                        tab = item
                    } label: {
                        Label(item.rawValue, systemImage: item.icon)
                            .fontWeight(.regular)
                    }
                    .tint(tab == item ? Theme.accent : Theme.ink)
                    .accessibilityAddTraits(tab == item ? .isSelected : [])
                }
            }
        }
    }

    // MARK: Actions

    private var exportActions: ExportActions {
        ExportActions(share: { startExport(.share) },
                      saveToPhotos: { startExport(.photos) },
                      copy: { startExport(.copy) },
                      saveToFiles: { startExport(.files) })
    }

    private var renderFingerprint: RenderFingerprint {
        RenderFingerprint(ids: doc.screenshots.map(\.id),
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
        let pixels = images.reduce(0) { total, image in
            total + Int((image.size.width * image.scale) * (image.size.height * image.scale))
        }
        // Keep only modest exports in memory; a 12000 px canvas would hold hundreds of MB.
        renderCache = pixels <= 30_000_000 ? RenderCache(fingerprint: fingerprint, images: images) : nil
        return images
    }

    /// Renders, encodes and writes off the main actor where possible, with immediate feedback so
    /// a multi-second export never looks like a dead button.
    private func startExport(_ kind: ExportKind) {
        guard exportStatus == nil, !doc.screenshots.isEmpty else { return }
        let attempt = ExportAttempt(kind, document: doc)
        exportStatus = "Preparing export…"
        Task { @MainActor in
            // Let the progress overlay draw before rendering takes over the main actor.
            await Task.yield()
            try? await Task.sleep(for: .milliseconds(80))
            let images = await renderOutputs()
            guard images.count == attempt.expectedCount else {
                attempt.fail(.render)
                finishExport()
                show("Couldn’t render the export")
                return
            }
            let pngData = await Task.detached(priority: .userInitiated) {
                images.compactMap { $0.pngData() }
            }.value
            guard pngData.count == images.count else {
                attempt.fail(.encode)
                finishExport()
                show("Couldn’t encode the export")
                return
            }
            switch kind {
            case .share:
                let urls = await Task.detached(priority: .userInitiated) {
                    ImageExporter.temporaryFiles(pngData: pngData)
                }.value
                finishExport()
                guard urls.count == pngData.count else {
                    attempt.fail(.sharePreparation)
                    show("Couldn’t prepare the export")
                    return
                }
                shareItem = ShareItem(urls: urls, attempt: attempt)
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
                    show(error.localizedDescription)
                }
            case .copy:
                guard ImageExporter.copy(pngData: pngData) else {
                    attempt.fail(.copy)
                    exportStatus = nil
                    show("Couldn’t copy the export")
                    return
                }
                attempt.complete()
                finishExport()
                show(pngData.count == 1 ? "Copied image" : "Copied \(pngData.count) images")
            case .files:
                fileAttempt = attempt
                exportDocuments = pngData.enumerated().map { index, data in
                    PNGDocument(data: data,
                                filename: pngData.count == 1
                                    ? "Framed Screenshot.png"
                                    : "Framed Screenshot \(index + 1).png")
                }
                finishExport()
                showExporter = !exportDocuments.isEmpty
            }
        }
    }

    private func finishExport() {
        exportStatus = nil
    }

    private func paste() {
        let images = ImageImporter.pasteboardImages()
        if images.isEmpty { show("No image on the clipboard") } else { doc.add(images) }
    }

    private func latestScreenshot() {
        guard !loadingLatest else { return }
        loadingLatest = true
        Task {
            defer { loadingLatest = false }
            do throws(ImageImporter.ScreenshotError) {
                let image = try await ImageImporter.latestScreenshot()
                doc.add([image])
            } catch {
                screenshotError = error
            }
        }
    }

    #if DEBUG
    /// Debug-only drop target (`-ShotMatDragProbe`) used to verify drag-the-preview-out end to end.
    private var dragProbeTarget: some View {
        VStack(spacing: 4) {
            Text(dragProbeResult ?? "Drop test target")
                .font(.caption.weight(.bold))
                .monospacedDigit()
            Text(dragProbeResult == nil ? "Drag the preview here" : "PNG received")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .frame(width: 200, height: 90)
        .background(dragProbeTargeted ? Theme.accent.opacity(0.2) : Theme.panel,
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
        }
        .padding(24)
        .onDrop(of: [UTType.png], isTargeted: $dragProbeTargeted) { providers in
            guard let provider = providers.first else { return false }
            provider.loadDataRepresentation(forTypeIdentifier: UTType.png.identifier) { data, _ in
                let result: String?
                if let data, let image = UIImage(data: data) {
                    let width = image.cgImage?.width ?? Int(image.size.width)
                    let height = image.cgImage?.height ?? Int(image.size.height)
                    result = "Dropped \(width) × \(height)"
                } else {
                    result = nil
                }
                DispatchQueue.main.async {
                    dragProbeResult = result ?? "No PNG data"
                }
            }
            return true
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Drop test target")
        .accessibilityValue(dragProbeResult ?? "waiting")
    }
    #endif

    private func show(_ message: String) {
        toast = message
        Task {
            try? await Task.sleep(for: .seconds(2))
            if toast == message { toast = nil }
        }
    }
}

/// Everything that changes the rendered pixels. Re-exporting an unchanged document reuses the
/// last render instead of repeating a multi-second render.
private struct RenderFingerprint: Equatable {
    let ids: [UUID]
    let sizes: [PixelSize]
    let frames: [FrameChoice]
    let style: FrameStyle
    let photo: ObjectIdentifier?
}

private struct RenderCache {
    let fingerprint: RenderFingerprint
    let images: [UIImage]
}

#endif
