#if os(macOS)
import AppKit
import SwiftUI

/// A dedicated preview window: dark stage, native full-screen, arrow-key paging and zoom.
/// This replaces the iPhone's edge-to-edge full-screen cover on the Mac.
struct MacPreviewWindow: View {
    @Environment(ShotMatDocument.self) private var doc
    @Environment(\.dismissWindow) private var dismissWindow

    @State private var page = 0
    @State private var zoom: CGFloat = 1
    @State private var pan: CGSize = .zero
    @State private var magnifyStart: CGFloat?
    @State private var panStart: CGSize?
    @State private var exportStatus: String?
    @State private var errorMessage: String?

    private let padding: CGFloat = 36

    private var pages: [[Screenshot]] {
        if doc.style.multiOutput == .separate, doc.screenshots.count > 1 {
            return doc.screenshots.map { [$0] }
        }
        return [doc.screenshots]
    }

    var body: some View {
        ZStack {
            Color(red: 0.07, green: 0.065, blue: 0.058).ignoresSafeArea()

            if doc.screenshots.isEmpty {
                emptyState
            } else if pages.indices.contains(page) {
                GeometryReader { geo in
                    let layout = CompositionLayout(shots: pages[page], style: doc.style)
                    let fit = fitScale(for: layout, in: geo.size)
                    let scale = fit * zoom
                    let canvas = CGSize(width: layout.canvas.width * scale, height: layout.canvas.height * scale)
                    let visiblePan = clamp(pan, canvas: canvas, view: geo.size)

                    CompositionView(layout: layout, style: doc.style, photo: doc.backgroundPhoto,
                                    scale: scale, checkerboard: true)
                        .frame(width: canvas.width, height: canvas.height)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .shadow(color: .black.opacity(0.5), radius: 36, y: 20)
                        .offset(visiblePan)
                        .gesture(panGesture(canvas: canvas, view: geo.size))
                        .simultaneousGesture(doubleClickToZoom)
                        .simultaneousGesture(magnifyGesture)
                        .onChange(of: zoom) { _, new in if new <= 1.001 { pan = .zero } }
                        .animation(.snappy(duration: 0.24), value: page)
                        .frame(width: geo.size.width, height: geo.size.height)

                    pagerArrows(size: geo.size)
                    pagerDots
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .bottom)
                        .padding(.bottom, 16)
                    MacZoomControl(zoom: $zoom, fitScale: fit, onFit: { resetZoom() })
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .bottomTrailing)
                        .padding(.trailing, 16)
                        .padding(.bottom, 14)
                }
            }

            if let exportStatus {
                ZStack {
                    Color.black.opacity(0.3).ignoresSafeArea()
                    VStack(spacing: 12) {
                        ProgressView().controlSize(.large).tint(.white)
                        Text(exportStatus).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                    }
                    .padding(.horizontal, 26).padding(.vertical, 22)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
        }
        .frame(minWidth: 520, minHeight: 420)
        .preferredColorScheme(.dark)
        .navigationTitle("Preview")
        .navigationSubtitle(subtitle)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button { dismissWindow(id: "preview") } label: {
                    Image(systemName: "xmark")
                }
                .help("Close preview (Esc)")
            }
            ToolbarItemGroup(placement: .primaryAction) {
                Button { turn(by: -1) } label: { Image(systemName: "chevron.left") }
                    .disabled(pages.count <= 1 || page == 0)
                    .help("Previous image (←)")
                    .keyboardShortcut(.leftArrow, modifiers: [])
                Button { turn(by: 1) } label: { Image(systemName: "chevron.right") }
                    .disabled(pages.count <= 1 || page >= pages.count - 1)
                    .help("Next image (→)")
                    .keyboardShortcut(.rightArrow, modifiers: [])
                exportMenu
            }
        }
        .alert("ShotMats", isPresented: Binding(get: { errorMessage != nil },
                                              set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
        .onExitCommand { dismissWindow(id: "preview") }
        .onMoveCommand { direction in
            switch direction {
            case .left: turn(by: -1)
            case .right: turn(by: 1)
            default: break
            }
        }
        .onAppear {
            if let selected = doc.selectedIndex, pages.count > 1 { page = selected }
            MacWindowSnapshot.capturePreviewIfRequested()
        }
        .onChange(of: doc.screenshots.map(\.id)) { _, ids in
            page = min(page, max(pages.count - 1, 0))
            if ids.isEmpty { dismissWindow(id: "preview") }
        }
        .onChange(of: doc.style.multiOutput) { _, _ in
            page = min(page, max(pages.count - 1, 0))
        }
        .animation(.snappy(duration: 0.2), value: exportStatus)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "photo.on.rectangle")
                .font(.system(size: 34, weight: .light))
            Text("Nothing to preview")
                .font(.system(size: 18, weight: .heavy, design: .rounded))
            Text("Add a screenshot in the editor, then open Preview again.")
                .font(.system(size: 12))
            Button("Close") { dismissWindow(id: "preview") }
                .padding(.top, 6)
        }
        .foregroundStyle(.white.opacity(0.7))
    }

    private var subtitle: String {
        guard !doc.screenshots.isEmpty else { return "" }
        var parts: [String] = []
        if pages.count > 1 { parts.append("\(page + 1) of \(pages.count)") }
        if doc.style.multiOutput == .separate, doc.screenshots.count > 1 {
            parts.append("\(doc.screenshots.count) separate images")
        } else {
            let size = FrameRenderer.outputSize(shots: doc.screenshots, style: doc.style)
            parts.append("\(Int(size.width)) × \(Int(size.height)) PNG")
        }
        return parts.joined(separator: " · ")
    }

    private var exportMenu: some View {
        Menu {
            Button { startExport(.files) } label: { Label("Export PNG…", systemImage: "square.and.arrow.down") }
            Button { startExport(.copy) } label: { Label("Copy Image", systemImage: "doc.on.doc") }
            Button { startExport(.share) } label: { Label("Share…", systemImage: "square.and.arrow.up") }
            Divider()
            Button { startExport(.photos) } label: { Label("Save to Photos", systemImage: "photo.badge.arrow.down") }
        } label: {
            Label("Export", systemImage: "square.and.arrow.up")
        }
        .disabled(doc.screenshots.isEmpty || exportStatus != nil)
    }

    private func pagerArrows(size: CGSize) -> some View {
        HStack {
            if pages.count > 1 {
                pageButton("chevron.left", enabled: page > 0) { turn(by: -1) }
            }
            Spacer()
            if pages.count > 1 {
                pageButton("chevron.right", enabled: page < pages.count - 1) { turn(by: 1) }
            }
        }
        .padding(.horizontal, 18)
        .frame(width: size.width, height: size.height)
    }

    private func pageButton(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: Theme.controlIconWeight))
                .foregroundStyle(.white.opacity(enabled ? 0.9 : 0.25))
                .frame(width: 34, height: 34)
                .background(.ultraThinMaterial, in: Circle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(symbol == "chevron.left" ? "Previous image" : "Next image")
    }

    private var pagerDots: some View {
        HStack(spacing: 7) {
            if pages.count > 1 {
                ForEach(pages.indices, id: \.self) { i in
                    Circle()
                        .fill(.white.opacity(i == page ? 0.95 : 0.35))
                        .frame(width: 6, height: 6)
                        .padding(4)
                        .contentShape(Rectangle())
                        .onTapGesture { withAnimation(.snappy(duration: 0.2)) { page = i } }
                        .accessibilityLabel("Image \(i + 1)")
                        .accessibilityAddTraits(i == page ? [.isButton, .isSelected] : .isButton)
                }
            }
        }
    }

    private func turn(by step: Int) {
        let next = min(max(page + step, 0), pages.count - 1)
        guard next != page else { return }
        withAnimation(.snappy(duration: 0.22)) { page = next }
    }

    private func resetZoom() {
        withAnimation(.snappy(duration: 0.22)) {
            zoom = 1
            pan = .zero
        }
    }

    private func fitScale(for layout: CompositionLayout, in size: CGSize) -> CGFloat {
        let width = max(size.width - padding * 2, 80)
        let height = max(size.height - padding * 2, 80)
        return min(width / max(layout.canvas.width, 1), height / max(layout.canvas.height, 1))
    }

    private func clamp(_ proposed: CGSize, canvas: CGSize, view: CGSize) -> CGSize {
        let maxX = max(0, (canvas.width - view.width) / 2 + padding)
        let maxY = max(0, (canvas.height - view.height) / 2 + padding)
        return CGSize(width: min(max(proposed.width, -maxX), maxX),
                      height: min(max(proposed.height, -maxY), maxY))
    }

    private var magnifyGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                if magnifyStart == nil { magnifyStart = zoom }
                let start = magnifyStart ?? zoom
                zoom = min(max(start * value.magnification, 0.1), 16)
            }
            .onEnded { _ in
                magnifyStart = nil
                zoom = min(max(zoom, 0.1), 16)
            }
    }

    private var doubleClickToZoom: some Gesture {
        SpatialTapGesture(count: 2)
            .onEnded { _ in
                withAnimation(.snappy(duration: 0.22)) {
                    if zoom > 1.001 { zoom = 1; pan = .zero } else { zoom = 2 }
                }
            }
    }

    private func panGesture(canvas: CGSize, view: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 3)
            .onChanged { value in
                guard zoom > 1.001 else { return }
                if panStart == nil { panStart = pan }
                let start = panStart ?? .zero
                pan = clamp(CGSize(width: start.width + value.translation.width,
                                   height: start.height + value.translation.height),
                            canvas: canvas, view: view)
            }
            .onEnded { _ in panStart = nil }
    }

    // MARK: Export

    private func startExport(_ kind: ExportKind) {
        guard exportStatus == nil, !doc.screenshots.isEmpty else { return }
        let attempt = ExportAttempt(kind, document: doc)
        exportStatus = "Preparing export…"
        Task { @MainActor in
            await Task.yield()
            try? await Task.sleep(for: .milliseconds(60))
            let images = await FrameRenderer.renderOutputsAsync(shots: doc.screenshots, style: doc.style,
                                                                photo: doc.backgroundPhoto)
            guard images.count == attempt.expectedCount else {
                attempt.fail(.render)
                exportStatus = nil
                errorMessage = "Couldn’t render the export."
                return
            }
            let pngData = await Task.detached(priority: .userInitiated) {
                images.compactMap { $0.pngData() }
            }.value
            guard pngData.count == images.count else {
                attempt.fail(.encode)
                exportStatus = nil
                errorMessage = "Couldn’t encode the export."
                return
            }

            switch kind {
            case .files:
                exportStatus = nil
                do {
                    _ = try await MacExporter.export(pngData: pngData)
                    attempt.complete()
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
                exportStatus = nil
                if urls.count != pngData.count {
                    attempt.fail(.sharePreparation)
                    errorMessage = "Couldn’t prepare the share."
                } else {
                    MacSharing.present(urls: urls, attempt: attempt)
                }
            case .copy:
                guard ImageExporter.copy(pngData: pngData) else {
                    attempt.fail(.copy)
                    exportStatus = nil
                    errorMessage = "Couldn’t copy the export."
                    return
                }
                attempt.complete()
                exportStatus = nil
            case .photos:
                exportStatus = "Saving to Photos…"
                do {
                    try await ImageExporter.saveToPhotos(pngData: pngData)
                    attempt.complete()
                } catch {
                    attempt.fail(.photos, error: error)
                    errorMessage = error.localizedDescription
                }
                exportStatus = nil
            }
        }
    }
}
#endif
