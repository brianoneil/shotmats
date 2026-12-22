import CoreGraphics
import Foundation
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

#if os(macOS)
import AppKit
/// The app draws in pixels everywhere; on the Mac an `NSImage` is the same currency as a `UIImage`.
/// The alias keeps the shared renderer readable without sprinkling `#if` through every view.
typealias UIImage = NSImage
#else
import UIKit
#endif

// MARK: - Pixel-accurate image access

extension UIImage {
    /// Pixel dimensions, independent of points/scale/DPI metadata.
    var pixelWidth: Int {
        #if os(macOS)
        if let rep = representations.first(where: { $0.pixelsWide > 0 }) { return rep.pixelsWide }
        return Int(size.width.rounded())
        #else
        return cgImage?.width ?? Int((size.width * scale).rounded())
        #endif
    }

    var pixelHeight: Int {
        #if os(macOS)
        if let rep = representations.first(where: { $0.pixelsHigh > 0 }) { return rep.pixelsHigh }
        return Int(size.height.rounded())
        #else
        return cgImage?.height ?? Int((size.height * scale).rounded())
        #endif
    }

    var pixelDimensions: CGSize { CGSize(width: pixelWidth, height: pixelHeight) }

    /// The full-resolution bitmap, used by the renderer and encoder.
    func pixelCGImage() -> CGImage? {
        #if os(macOS)
        if let bitmap = representations.compactMap({ $0 as? NSBitmapImageRep }).first(where: { $0.cgImage != nil }),
           let image = bitmap.cgImage {
            return image
        }
        var rect = NSRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight)
        return cgImage(forProposedRect: &rect, context: nil, hints: nil)
        #else
        return cgImage
        #endif
    }

    /// Wrap a device-independent bitmap as an image at 1× (one pixel per point).
    convenience init(pixels cgImage: CGImage) {
        #if os(macOS)
        self.init(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
        #else
        self.init(cgImage: cgImage, scale: 1, orientation: .up)
        #endif
    }
}

#if os(macOS)
extension NSImage {
    /// PNG data for the full-resolution bitmap (the iOS API has this built in).
    func pngData() -> Data? { ImageCoding.pngData(self) }

    /// JPEG data for the full-resolution bitmap.
    func jpegData(compressionQuality: CGFloat) -> Data? {
        ImageCoding.jpegData(self, quality: Double(compressionQuality))
    }
}
#endif

// MARK: - Encoding

enum ImageCoding {
    static func pngData(_ image: UIImage) -> Data? {
        encode(image, type: UTType.png.identifier as CFString)
    }

    static func jpegData(_ image: UIImage, quality: Double = 0.9) -> Data? {
        encode(image, type: UTType.jpeg.identifier as CFString,
               properties: [kCGImageDestinationLossyCompressionQuality: quality])
    }

    private static func encode(_ image: UIImage, type: CFString,
                               properties: [CFString: Any] = [:]) -> Data? {
        guard let cgImage = image.pixelCGImage() else { return nil }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, type, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, cgImage, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }
}

// MARK: - Bitmap canvas

/// Renders into a plain sRGB bitmap. Core Graphics is the one drawing surface both platforms share,
/// so exports stay identical on iPhone, iPad and Mac.
enum ImageCanvas {
    static func cgImage(width: Int, height: Int, opaque: Bool = false,
                        draw: (CGContext) -> Void) -> CGImage? {
        guard width > 0, height > 0 else { return nil }
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: bitmapInfo) else { return nil }
        context.interpolationQuality = .high
        if !opaque { context.clear(CGRect(x: 0, y: 0, width: width, height: height)) }
        draw(context)
        return context.makeImage()
    }

    static func image(size: CGSize, opaque: Bool = false, draw: (CGContext) -> Void) -> UIImage? {
        cgImage(width: max(Int(size.width.rounded()), 1), height: max(Int(size.height.rounded()), 1),
                opaque: opaque, draw: draw)
            .map { UIImage(pixels: $0) }
    }

    static func resized(_ image: UIImage, toPixelSize target: CGSize) -> UIImage? {
        guard let source = image.pixelCGImage() else { return nil }
        return self.image(size: target) { context in
            context.interpolationQuality = .high
            context.draw(source, in: CGRect(origin: .zero, size: target))
        }
    }
}

// MARK: - SwiftUI bridging

extension Image {
    /// Shows a screenshot or rendered bitmap on either platform.
    init(platformImage: UIImage) {
        #if os(macOS)
        self.init(nsImage: platformImage)
        #else
        self.init(uiImage: platformImage)
        #endif
    }
}
