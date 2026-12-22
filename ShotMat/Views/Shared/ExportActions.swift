import SwiftUI
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// The four ways to get the framed image out of the app. The labels change per platform
/// (Files vs a save panel, share sheet vs sharing services) but the destinations are the same.
struct ExportActions {
    let share: () -> Void
    let saveToPhotos: () -> Void
    let copy: () -> Void
    let saveToFiles: () -> Void
}

enum ExportKind {
    case share, photos, copy, files
}

/// Lazily renders a PNG for drag-out. Used by the iPhone canvas and the Mac drag-to-share chip.
func pngProvider(_ image: @escaping @MainActor () -> UIImage?) -> NSItemProvider {
    let provider = NSItemProvider()
    provider.suggestedName = "Framed Screenshot"
    provider.registerDataRepresentation(forTypeIdentifier: UTType.png.identifier, visibility: .all) { completion in
        Task { @MainActor in completion(image()?.pngData(), nil) }
        return nil
    }
    return provider
}

/// Async version for large Mac renders: the provider's completion waits while the renderer yields
/// between tiles, so the app stays responsive during a drag.
func asyncPNGProvider(_ image: @escaping @MainActor () async -> UIImage?) -> NSItemProvider {
    let provider = NSItemProvider()
    provider.suggestedName = "Framed Screenshot"
    provider.registerDataRepresentation(forTypeIdentifier: UTType.png.identifier, visibility: .all) { completion in
        Task { @MainActor in
            let rendered = await image()
            completion(rendered?.pngData(), nil)
        }
        return nil
    }
    return provider
}
