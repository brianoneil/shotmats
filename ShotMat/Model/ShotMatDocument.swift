import Observation
import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

struct Screenshot: Identifiable {
    let id = UUID()
    let image: UIImage
    let pixelSize: PixelSize
    var frame: FrameChoice
    /// Tent frames only: turn the tent the other way (rear leg on the right). The screen isn't mirrored.
    var tentFacingLeft = false

    init(image: UIImage) {
        let normalized = Screenshot.normalize(image)
        self.image = normalized
        let size = PixelSize(normalized.pixelWidth, normalized.pixelHeight)
        pixelSize = size
        frame = FrameMatcher.defaultChoice(for: size)
    }

    /// Bakes EXIF orientation into the pixels so width/height are trustworthy.
    private static func normalize(_ image: UIImage) -> UIImage {
        #if os(macOS)
        // AppKit applies EXIF orientation when the file is loaded, so the bitmap is already upright.
        return image
        #else
        guard image.imageOrientation != .up else { return image }
        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        return UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }
        #endif
    }
}

@Observable
final class ShotMatDocument {
    var screenshots: [Screenshot] = []
    var selectedID: UUID?
    var style: FrameStyle {
        didSet {
            guard style != oldValue else { return }
            var before = snapshot()
            before.style = oldValue
            registerUndo("Edit Settings", from: before, coalescing: true)
            if !isRestoring { Analytics.shared.styleChanged(from: oldValue, to: style) }
            style.save()
        }
    }
    var backgroundPhoto: UIImage? {
        didSet {
            if backgroundPhoto !== oldValue {
                var before = snapshot()
                before.backgroundPhoto = oldValue
                registerUndo("Change Background Photo", from: before)
            }
            BackgroundPhotoStore.save(backgroundPhoto)
        }
    }

    /// Set by the Mac editor from the window's undo manager; nil on iPhone.
    @ObservationIgnored var undoManager: UndoManager?

    private var isRestoring = false
    private var lastCoalesceKey: String?
    private var lastCoalesceTime = Date.distantPast

    init() {
        style = FrameStyle.load()
        backgroundPhoto = BackgroundPhotoStore.load()
    }

    var selectedIndex: Int? {
        guard let id = selectedID else { return nil }
        return screenshots.firstIndex { $0.id == id }
    }

    func add(_ images: [UIImage]) {
        let new = images.map(Screenshot.init)
        guard !new.isEmpty else { return }
        registerUndo("Add Screenshot", from: snapshot())
        screenshots.append(contentsOf: new)
        Analytics.shared.capture("screenshots_imported", ["image_count": new.count])
        selectedID = new.first?.id
    }

    func remove(_ id: UUID) {
        registerUndo("Remove Screenshot", from: snapshot())
        screenshots.removeAll { $0.id == id }
        if selectedID == id { selectedID = screenshots.first?.id }
    }

    func clear() {
        guard !screenshots.isEmpty else { return }
        registerUndo("Remove All Screenshots", from: snapshot())
        screenshots.removeAll()
        selectedID = nil
    }

    func move(_ id: UUID, by offset: Int) {
        guard let i = screenshots.firstIndex(where: { $0.id == id }) else { return }
        let j = i + offset
        guard screenshots.indices.contains(j) else { return }
        registerUndo("Move Screenshot", from: snapshot(), coalescing: true)
        screenshots.swapAt(i, j)
    }

    /// Moves `id` into the slot currently held by `target` (used by drag-to-reorder).
    func move(_ id: UUID, onto target: UUID) {
        guard id != target,
              let from = screenshots.firstIndex(where: { $0.id == id }),
              let to = screenshots.firstIndex(where: { $0.id == target }) else { return }
        registerUndo("Move Screenshot", from: snapshot(), coalescing: true)
        screenshots.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
    }

    func setFrame(_ choice: FrameChoice, for id: UUID) {
        guard let i = screenshots.firstIndex(where: { $0.id == id }),
              screenshots[i].frame != choice else { return }
        registerUndo("Change Frame", from: snapshot())
        screenshots[i].frame = choice
        let size = screenshots[i].pixelSize
        Analytics.shared.capture("device_frame_changed", [
            "frame": choice.analyticsID, "image_count": 1,
            "orientation": size.width == size.height ? "square" : (size.isLandscape ? "landscape" : "portrait")
        ])
    }

    func setTentFacingLeft(_ left: Bool, for id: UUID) {
        guard let i = screenshots.firstIndex(where: { $0.id == id }),
              screenshots[i].tentFacingLeft != left else { return }
        registerUndo("Flip Tent", from: snapshot())
        screenshots[i].tentFacingLeft = left
    }

    func applyFrameToAll(_ choice: FrameChoice) {
        let changed = screenshots.filter { $0.frame != choice }.count
        guard changed > 0 else { return }
        Analytics.shared.capture("device_frame_changed", ["frame": choice.analyticsID, "image_count": changed])
        registerUndo("Apply Frame to All", from: snapshot())
        for i in screenshots.indices { screenshots[i].frame = choice }
    }

    func resetStyle() {
        style = FrameStyle()
    }

    // MARK: Undo

    private struct DocumentState {
        var screenshots: [Screenshot]
        var selectedID: UUID?
        var style: FrameStyle
        var backgroundPhoto: UIImage?
    }

    private func snapshot() -> DocumentState {
        DocumentState(screenshots: screenshots, selectedID: selectedID,
                      style: style, backgroundPhoto: backgroundPhoto)
    }

    private func registerUndo(_ name: String, from state: DocumentState, coalescing: Bool = false) {
        guard !isRestoring, let undoManager else { return }
        let now = Date()
        if coalescing, lastCoalesceKey == name, now.timeIntervalSince(lastCoalesceTime) < 0.6 {
            lastCoalesceTime = now
            return
        }
        lastCoalesceKey = coalescing ? name : nil
        lastCoalesceTime = now
        // Close any open event group so one document action is one undo step, then make our own
        // group. Text fields keep the window manager's normal event grouping.
        while undoManager.groupingLevel > 0 { undoManager.endUndoGrouping() }
        undoManager.beginUndoGrouping()
        undoManager.registerUndo(withTarget: self) { target in
            target.restore(state, name: name)
        }
        undoManager.setActionName(name)
        undoManager.endUndoGrouping()
    }

    private func restore(_ state: DocumentState, name: String) {
        guard let undoManager else { return }
        let current = snapshot()
        isRestoring = true
        screenshots = state.screenshots
        selectedID = state.selectedID
        style = state.style
        backgroundPhoto = state.backgroundPhoto
        isRestoring = false
        lastCoalesceKey = nil
        undoManager.registerUndo(withTarget: self) { target in
            target.restore(current, name: name)
        }
        undoManager.setActionName(name)
    }
}

enum BackgroundPhotoStore {
    private static var url: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("background-photo.jpg")
    }

    static func save(_ image: UIImage?) {
        if let data = image?.jpegData(compressionQuality: 0.9) {
            try? data.write(to: url, options: .atomic)
        } else {
            try? FileManager.default.removeItem(at: url)
        }
    }

    static func load() -> UIImage? { UIImage(contentsOfFile: url.path) }
}
