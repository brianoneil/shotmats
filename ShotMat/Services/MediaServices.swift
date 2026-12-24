import Photos
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

#if os(macOS)
import AppKit
#else
import UIKit
#endif

enum ImageImporter {
    static func load(_ items: [PhotosPickerItem]) async -> [UIImage] {
        var images: [UIImage] = []
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                images.append(image)
            }
        }
        return images
    }

    static func load(urls: [URL]) -> [UIImage] {
        urls.compactMap { url in
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            return (try? Data(contentsOf: url)).flatMap(UIImage.init(data:))
        }
    }

    static func pasteboardImages() -> [UIImage] {
        #if os(macOS)
        let board = NSPasteboard.general
        if let urls = board.readObjects(forClasses: [NSURL.self],
                                        options: [.urlReadingFileURLsOnly: true]) as? [URL],
           !urls.isEmpty {
            let images = load(urls: urls)
            if !images.isEmpty { return images }
        }
        if let images = board.readObjects(forClasses: [NSImage.self], options: nil) as? [NSImage],
           !images.isEmpty {
            return images
        }
        if let data = board.data(forType: .png), let image = NSImage(data: data) {
            return [image]
        }
        if let data = board.data(forType: .tiff), let image = NSImage(data: data) {
            return [image]
        }
        return []
        #else
        let board = UIPasteboard.general
        if let images = board.images, !images.isEmpty { return images }
        if let url = board.url, url.isFileURL, let image = UIImage(contentsOfFile: url.path) { return [image] }
        return []
        #endif
    }

    /// A copy small enough to use as a background without decoding the original on every frame.
    static func downscaled(_ image: UIImage, maxDimension: CGFloat = 2048) -> UIImage {
        let pixelWidth = image.pixelWidth
        let pixelHeight = image.pixelHeight
        let longest = max(pixelWidth, pixelHeight)
        guard longest > Int(maxDimension) else { return image }
        let factor = maxDimension / CGFloat(longest)
        let target = CGSize(width: (CGFloat(pixelWidth) * factor).rounded(),
                            height: (CGFloat(pixelHeight) * factor).rounded())
        return ImageCanvas.resized(image, toPixelSize: target) ?? image
    }

    #if os(macOS)
    static func latestScreenshot() async -> UIImage? {
        ScreenshotLibrary.latestImage()
    }
    #else
    enum ScreenshotError: Error {
        case denied, restricted, limited, empty, unavailable

        var title: String {
            switch self {
            case .denied, .restricted: "Photo access is off"
            case .limited: "No shared screenshots"
            case .empty: "No screenshots found"
            case .unavailable: "Couldn’t load the screenshot"
            }
        }

        var message: String {
            switch self {
            case .denied: "Choose a screenshot yourself or allow photo access in Settings to use Latest Screenshot."
            case .restricted: "This device restricts photo access. You can still import a screenshot from Files."
            case .limited: "ShotMats can only see selected photos. Choose a screenshot from your library or change access in Settings."
            case .empty: "Take a screenshot and save it to Photos, or choose another image to frame."
            case .unavailable: "Check your connection if the screenshot is in iCloud, or choose another image."
            }
        }
    }

    static func latestScreenshot() async throws(ScreenshotError) -> UIImage {
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        if status == .restricted { throw .restricted }
        guard status == .authorized || status == .limited else { throw .denied }
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "(mediaSubtypes & %d) != 0", PHAssetMediaSubtype.photoScreenshot.rawValue)
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.fetchLimit = 1
        guard let asset = PHAsset.fetchAssets(with: .image, options: options).firstObject else {
            throw status == .limited ? .limited : .empty
        }
        let request = PHImageRequestOptions()
        request.isNetworkAccessAllowed = true
        request.deliveryMode = .highQualityFormat
        request.version = .current
        let data: Data? = await withCheckedContinuation { continuation in
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: request) { data, _, _, _ in
                continuation.resume(returning: data)
            }
        }
        guard let data, let image = UIImage(data: data) else { throw .unavailable }
        return image
    }
    #endif
}

enum ImageExporter {
    enum ExportError: LocalizedError {
        case denied
        var errorDescription: String? {
            #if os(macOS)
            "ShotMats needs permission to add photos. Allow it in System Settings › Privacy & Security › Photos."
            #else
            "ShotMats needs permission to add photos. Enable it in Settings."
            #endif
        }
    }

    static func saveToPhotos(pngData: [Data]) async throws {
        guard !pngData.isEmpty else { return }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { throw ExportError.denied }
        try await PHPhotoLibrary.shared().performChanges {
            for data in pngData {
                PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
            }
        }
    }

    static func copy(pngData: [Data]) -> Bool {
        #if os(macOS)
        let board = NSPasteboard.general
        board.clearContents()
        let items = pngData.map { data -> NSPasteboardItem in
            let item = NSPasteboardItem()
            item.setData(data, forType: .png)
            return item
        }
        return !items.isEmpty && board.writeObjects(items)
        #else
        UIPasteboard.general.items = pngData.map { [UTType.png.identifier: $0] }
        return true
        #endif
    }

    /// Writes PNGs to a temp folder with friendly names (keeps transparency when shared).
    static func temporaryFiles(pngData: [Data]) -> [URL] {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Framed", isDirectory: true)
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return pngData.enumerated().compactMap { i, data in
            let name = pngData.count == 1 ? "Framed Screenshot.png" : "Framed Screenshot \(i + 1).png"
            let url = dir.appendingPathComponent(name)
            guard (try? data.write(to: url)) != nil else { return nil }
            return url
        }
    }
}

struct PNGDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.png] }
    let data: Data
    var filename: String?

    init(data: Data, filename: String? = nil) {
        self.data = data
        self.filename = filename
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
        filename = configuration.file.preferredFilename
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        let wrapper = FileWrapper(regularFileWithContents: data)
        wrapper.preferredFilename = filename
        return wrapper
    }
}

#if os(iOS)
struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]
    let attempt: ExportAttempt
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        controller.completionWithItemsHandler = { _, completed, _, error in
            if let error { attempt.fail(.share, error: error) }
            else if completed { attempt.complete() }
            else { attempt.cancel() }
        }
        return controller
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
#endif
