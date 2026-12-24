#if os(macOS)
import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - App lifecycle

extension Notification.Name {
    static let shotMatOpenURLs = Notification.Name("ShotMatOpenURLs")
}

/// Finder, "Open With" and drops on the Dock icon all arrive here; the window picks them up.
@MainActor
final class OpenURLQueue {
    static let shared = OpenURLQueue()
    private var pending: [URL] = []

    func enqueue(_ urls: [URL]) {
        let images = urls.filter { url in
            UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true
        }
        guard !images.isEmpty else { return }
        pending.append(contentsOf: images)
        NotificationCenter.default.post(name: .shotMatOpenURLs, object: nil)
    }

    func take() -> [URL] {
        let urls = pending
        pending.removeAll()
        return urls
    }
}

final class ShotMatMacAppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        // A screenshot utility uses one editor window; tabs would split the inspector across them.
        NSWindow.allowsAutomaticWindowTabbing = false
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        Task { @MainActor in OpenURLQueue.shared.enqueue(urls) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag, let window = NSApp.windows.first(where: { $0.title == "ShotMats" }) {
            window.makeKeyAndOrderFront(nil)
        }
        return true
    }
}

// MARK: - Screenshot folder

enum ScreenshotLibrary {
    static let folderDefaultsKey = "screenshotFolderPath"
    static let bookmarkDefaultsKey = "screenshotFolderBookmark"
    static let autoFrameDefaultsKey = "autoFrameNewScreenshots"
    static let appearanceDefaultsKey = "appearancePreference"

    private static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "heic", "tif", "tiff", "gif", "bmp", "webp"]

    // Keep one folder grant open for the watcher and recent image previews.
    private static let folderLock = NSLock()
    private static var activeFolder: (bookmark: Data, url: URL)?

    static func resolvedFolder() -> URL? {
        folderLock.lock()
        defer { folderLock.unlock() }
        let data = UserDefaults.standard.data(forKey: bookmarkDefaultsKey)
        if let activeFolder, activeFolder.bookmark == data { return activeFolder.url }
        activeFolder?.url.stopAccessingSecurityScopedResource()
        activeFolder = nil

        guard let data else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: [.withSecurityScope],
                                 relativeTo: nil, bookmarkDataIsStale: &stale),
              url.startAccessingSecurityScopedResource() else { return nil }
        activeFolder = (data, url)
        return url
    }

    @MainActor
    static func chooseFolder() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"
        panel.message = "Choose the folder where macOS saves your screenshots."
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        guard let data = try? url.bookmarkData(options: [.withSecurityScope],
                                            includingResourceValuesForKeys: nil, relativeTo: nil) else { return nil }
        UserDefaults.standard.set(url.path, forKey: folderDefaultsKey)
        UserDefaults.standard.set(data, forKey: bookmarkDefaultsKey)
        return url
    }

    static func imageFiles(in folder: URL) -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles])) ?? []
        return files.filter { imageExtensions.contains($0.pathExtension.lowercased()) }
    }

    /// macOS names captures "Screenshot …" / "Screen Shot …"; other images in the folder are ignored
    /// by the watcher but still usable as manual recent imports.
    static func looksLikeScreenshot(_ url: URL) -> Bool {
        let name = url.deletingPathExtension().lastPathComponent.lowercased()
        return name.contains("screenshot") || name.contains("screen shot") || name.contains("screen capture")
    }

    static func sortedByDate(_ files: [URL]) -> [URL] {
        files.sorted { a, b in
            let da = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let db = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return da > db
        }
    }

    /// Most recent screenshots in the watched folder, newest first.
    static func recent(limit: Int = 4) -> [URL] {
        guard let folder = resolvedFolder() else { return [] }
        let screenshots = imageFiles(in: folder).filter(looksLikeScreenshot)
        let candidates = screenshots.isEmpty ? imageFiles(in: folder) : screenshots
        return Array(sortedByDate(candidates).prefix(limit))
    }

    static func latestURL() -> URL? { recent(limit: 1).first }

    static func latestImage() -> UIImage? {
        guard let url = latestURL() else { return nil }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return UIImage(contentsOfFile: url.path)
    }

    static func loadImage(at url: URL) -> UIImage? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return UIImage(contentsOfFile: url.path)
    }
}

/// Watches the screenshot folder and reports captures created while ShotMat is running.
@MainActor
final class ScreenshotWatcher {
    var onNewScreenshot: ((URL) -> Void)?

    private var source: DispatchSourceFileSystemObject?
    private var descriptor: CInt = -1
    private var knownPaths: Set<String> = []
    private var folder: URL?
    private var pendingScan: DispatchWorkItem?
    private var baselineReady = false

    func start(folder url: URL) {
        stop()
        folder = url
        baselineReady = false

        // Opening a protected folder can wait on privacy consent. Do it off the main thread so the
        // editor appears immediately; install the source on the main actor once the FD is ready.
        Task { [weak self] in
            let fd = await Task.detached(priority: .utility) { open(url.path, O_EVTONLY) }.value
            self?.install(descriptor: fd, folder: url)
        }
    }

    private func install(descriptor fd: CInt, folder url: URL) {
        guard folder == url else {
            if fd >= 0 { close(fd) }
            return
        }
        guard fd >= 0 else { return }
        descriptor = fd
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd,
                                                               eventMask: [.write, .delete, .rename],
                                                               queue: .main)
        source.setEventHandler { [weak self] in
            guard let self else { return }
            if self.source?.data.contains(.delete) == true || self.source?.data.contains(.rename) == true {
                self.stop()
                return
            }
            self.scheduleScan()
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        self.source = source

        Task { [weak self] in
            let paths = await Task.detached(priority: .utility) {
                Set(ScreenshotLibrary.imageFiles(in: url).map(\.path))
            }.value
            guard let self, self.folder == url else { return }
            self.knownPaths = paths
            self.baselineReady = true
        }
    }

    func stop() {
        pendingScan?.cancel()
        pendingScan = nil
        source?.cancel()
        source = nil
        descriptor = -1
        folder = nil
        baselineReady = false
    }

    private func scheduleScan() {
        pendingScan?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.scan() }
        pendingScan = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: work)
    }

    private func scan() {
        guard baselineReady, let folder else { return }
        Task { [weak self] in
            let files = await Task.detached(priority: .utility) {
                ScreenshotLibrary.imageFiles(in: folder)
            }.value
            self?.process(files)
        }
    }

    private func process(_ files: [URL]) {
        guard folder != nil else { return }
        let newFiles = files.filter { !knownPaths.contains($0.path) }
        knownPaths.formUnion(files.map(\.path))
        let captures = ScreenshotLibrary.sortedByDate(newFiles).filter(ScreenshotLibrary.looksLikeScreenshot)
        for url in captures.prefix(4) { onNewScreenshot?(url) }
    }
}

// MARK: - Export

enum MacExportError: LocalizedError {
    case cancelled
    case nothingToExport
    case writeFailed(String)

    var errorDescription: String? {
        switch self {
        case .cancelled: "Export cancelled."
        case .nothingToExport: "Nothing to export."
        case let .writeFailed(name): "Couldn’t write \(name)."
        }
    }
}

@MainActor
enum MacExporter {
    /// Native save panel for one image; folder chooser for a separate-image export.
    static func export(pngData: [Data]) async throws -> [URL] {
        guard !pngData.isEmpty else { throw MacExportError.nothingToExport }
        if pngData.count == 1 {
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.png]
            panel.nameFieldStringValue = "Framed Screenshot.png"
            panel.canCreateDirectories = true
            panel.isExtensionHidden = false
            panel.title = "Export Framed Screenshot"
            panel.prompt = "Export"
            guard await respond(panel) == .OK, let url = panel.url else { throw MacExportError.cancelled }
            try await write(pngData[0], to: url)
            return [url]
        }

        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Export"
        panel.message = "Choose a folder for \(pngData.count) images."
        guard await respond(panel) == .OK, let folder = panel.url else { throw MacExportError.cancelled }

        var urls: [URL] = []
        for (index, data) in pngData.enumerated() {
            let url = folder.appendingPathComponent("Framed Screenshot \(index + 1).png")
            try await write(data, to: url)
            urls.append(url)
        }
        return urls
    }

    private static func write(_ data: Data, to url: URL) async throws {
        do {
            try await Task.detached(priority: .userInitiated) {
                try data.write(to: url, options: .atomic)
            }.value
        } catch {
            throw MacExportError.writeFailed(url.lastPathComponent)
        }
    }

    private static func respond(_ panel: NSSavePanel) async -> NSApplication.ModalResponse {
        if let window = NSApp.keyWindow {
            return await withCheckedContinuation { continuation in
                panel.beginSheetModal(for: window) { continuation.resume(returning: $0) }
            }
        }
        return panel.runModal()
    }
}

@MainActor
final class MacSharing: NSObject, @MainActor NSSharingServicePickerDelegate, NSSharingServiceDelegate {
    // AppKit holds delegates weakly. Each window can have a share in flight.
    private static var active: [ObjectIdentifier: MacSharing] = [:]
    private let picker: NSSharingServicePicker
    private let attempt: ExportAttempt

    private init(picker: NSSharingServicePicker, attempt: ExportAttempt) {
        self.picker = picker
        self.attempt = attempt
    }

    func sharingServicePicker(_ picker: NSSharingServicePicker,
                              delegateFor service: NSSharingService) -> NSSharingServiceDelegate? { self }

    func sharingServicePicker(_ picker: NSSharingServicePicker, didChoose service: NSSharingService?) {
        if service == nil {
            attempt.cancel()
            Self.active[ObjectIdentifier(self)] = nil
        }
    }

    func sharingService(_ service: NSSharingService, didShareItems items: [Any]) {
        attempt.complete()
        Self.active[ObjectIdentifier(self)] = nil
    }

    func sharingService(_ service: NSSharingService, didFailToShareItems items: [Any], error: Error) {
        attempt.fail(.share, error: error)
        Self.active[ObjectIdentifier(self)] = nil
    }

    static func present(urls: [URL], attempt: ExportAttempt) {
        guard !urls.isEmpty, let view = NSApp.keyWindow?.contentView else {
            attempt.fail(.sharePreparation)
            return
        }
        let picker = NSSharingServicePicker(items: urls)
        let delegate = MacSharing(picker: picker, attempt: attempt)
        active[ObjectIdentifier(delegate)] = delegate
        picker.delegate = delegate
        let bounds = view.bounds
        let anchor = NSRect(x: bounds.maxX - 56, y: bounds.maxY - 48, width: 2, height: 2)
        picker.show(relativeTo: anchor, of: view, preferredEdge: .minY)
    }
}

// MARK: - Debug window snapshot

/// DEBUG-only QA hooks: `-ShotMatWindowShot <path>` captures the editor window and
/// `-ShotMatPreviewShot <path>` the preview window to PNGs, so the Mac UI can be reviewed from a
/// terminal where screen recording is unavailable.
enum MacWindowSnapshot {
    static func captureIfRequested() {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "-ShotMatWindowShot"), args.indices.contains(index + 1) else { return }
        let path = args[index + 1]
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            guard let window = NSApp.windows.first(where: { $0.isVisible && $0.contentView != nil }) else { return }
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            capture(window, to: path, includeWindowFrame: true)
        }
        #endif
    }

    static func capturePreviewIfRequested() {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "-ShotMatPreviewShot"), args.indices.contains(index + 1) else { return }
        let path = args[index + 1]
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            guard let window = NSApp.windows.first(where: { $0.isVisible && $0.title == "Preview" && $0.contentView != nil }) else { return }
            capture(window, to: path, includeWindowFrame: false)
        }
        #endif
    }

    private static func capture(_ window: NSWindow, to path: String, includeWindowFrame: Bool) {
        guard let content = window.contentView else { return }
        let bounds = content.bounds
        if let rep = content.bitmapImageRepForCachingDisplay(in: bounds) {
            content.cacheDisplay(in: bounds, to: rep)
            if let data = rep.representation(using: .png, properties: [:]) {
                try? data.write(to: URL(fileURLWithPath: path + "-content.png"))
            }
        }
        if let layer = content.layer, let data = layerPNG(layer, scale: window.backingScaleFactor) {
            try? data.write(to: URL(fileURLWithPath: path + "-layer.png"))
        }
        if includeWindowFrame, let frame = content.superview, let layer = frame.layer,
           let data = layerPNG(layer, scale: window.backingScaleFactor) {
            try? data.write(to: URL(fileURLWithPath: path + "-window.png"))
        }
    }

    private static func layerPNG(_ layer: CALayer, scale: CGFloat) -> Data? {
        let width = max(Int(layer.bounds.width * scale), 1)
        let height = max(Int(layer.bounds.height * scale), 1)
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.setFillColor(NSColor.windowBackgroundColor.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: scale, y: -scale)
        layer.render(in: context)
        guard let image = context.makeImage() else { return nil }
        return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    }
}

// MARK: - Appearance

enum MacAppearance: String, CaseIterable, Identifiable {    case system, light, dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}
#endif
