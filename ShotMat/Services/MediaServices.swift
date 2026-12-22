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

    /// The newest screenshot available on this platform. On the Mac that is a file in the watched
    /// screenshot folder; on iOS it comes from the photo library.
    static func latestScreenshot() async -> UIImage? {
        #if os(macOS)
        return ScreenshotLibrary.latestImage()
        #else
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        guard status == .authorized || status == .limited else { return nil }
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "(mediaSubtypes & %d) != 0", PHAssetMediaSubtype.photoScreenshot.rawValue)
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.fetchLimit = 1
        var asset = PHAsset.fetchAssets(with: .image, options: options).firstObject
        if asset == nil {
            let anyImage = PHFetchOptions()
            anyImage.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
            anyImage.fetchLimit = 1
            asset = PHAsset.fetchAssets(with: .image, options: anyImage).firstObject
        }
        guard let asset else { return nil }
        let request = PHImageRequestOptions()
        request.isNetworkAccessAllowed = true
        request.deliveryMode = .highQualityFormat
        request.version = .current
        return await withCheckedContinuation { continuation in
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: request) { data, _, _, _ in
                continuation.resume(returning: data.flatMap(UIImage.init(data:)))
            }
        }
        #endif
    }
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

    static func copy(pngData: [Data]) {
        #if os(macOS)
        let board = NSPasteboard.general
        board.clearContents()
        let items = pngData.map { data -> NSPasteboardItem in
            let item = NSPasteboardItem()
            item.setData(data, forType: .png)
            return item
        }
        if !items.isEmpty { board.writeObjects(items) }
        #else
        UIPasteboard.general.items = pngData.map { [UTType.png.identifier: $0] }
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
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
#endif
