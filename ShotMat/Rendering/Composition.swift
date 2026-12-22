import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Pure layout of one output image, in pixels (scale 1).
struct CompositionLayout {
    struct Item: Identifiable {
        let shot: Screenshot
        /// Position and size of the framed screenshot on the canvas.
        let rect: CGRect
        /// Multiplier applied to the screenshot's native pixels.
        let factor: CGFloat
        var id: UUID { shot.id }
    }

    let items: [Item]
    let canvas: CGSize
    /// Reference length (content's longest side) that relative style values multiply.
    let unit: CGFloat

    init(shots: [Screenshot], style: FrameStyle) {
        guard !shots.isEmpty else {
            items = []; canvas = CGSize(width: 1, height: 1); unit = 1
            return
        }
        let outers = shots.map { FrameResolver.outerSize(for: $0, style: style) }
        let tallest = outers.map(\.height).max() ?? 1
        let factors = outers.map { style.matchHeights ? tallest / max($0.height, 1) : 1 }
        let sizes = zip(outers, factors).map { $0 * $1 }

        let contentH = sizes.map(\.height).max() ?? 1
        let gap = shots.count > 1 ? style.spacing * contentH : 0
        let contentW = sizes.map(\.width).reduce(0, +) + gap * CGFloat(shots.count - 1)
        let unit = max(contentW, contentH)

        let top = (style.uniformPadding ? style.padding : style.paddingTop) * unit
        let bottom = (style.uniformPadding ? style.padding : style.paddingBottom) * unit
        let leading = (style.uniformPadding ? style.padding : style.paddingLeading) * unit
        let trailing = (style.uniformPadding ? style.padding : style.paddingTrailing) * unit

        let box = CGSize(width: contentW + leading + trailing, height: contentH + top + bottom)
        var canvas = box
        if let ratio = style.canvasAspect.ratio {
            let boxRatio = box.width / box.height
            let widen = boxRatio < ratio
            switch style.scaleMode {
            case .fit:
                canvas = widen ? CGSize(width: box.height * ratio, height: box.height) : CGSize(width: box.width, height: box.width / ratio)
            case .fill:
                canvas = widen ? CGSize(width: box.width, height: box.width / ratio) : CGSize(width: box.height * ratio, height: box.height)
            }
        }
        let origin = CGPoint(x: (canvas.width - box.width) / 2 + leading, y: (canvas.height - box.height) / 2 + top)

        var x = origin.x
        var items: [Item] = []
        for (i, shot) in shots.enumerated() {
            let size = sizes[i]
            let y: CGFloat
            switch style.alignment {
            case .top: y = origin.y
            case .center: y = origin.y + (contentH - size.height) / 2
            case .bottom: y = origin.y + contentH - size.height
            }
            items.append(Item(shot: shot, rect: CGRect(x: x, y: y, width: size.width, height: size.height), factor: factors[i]))
            x += size.width + gap
        }
        self.items = items
        self.canvas = CGSize(width: canvas.width.rounded(), height: canvas.height.rounded())
        self.unit = unit
    }
}

struct BackgroundView: View {
    let style: FrameStyle
    let photo: UIImage?
    let firstShot: UIImage?
    let size: CGSize
    let checkerboard: Bool

    var body: some View {
        switch style.backgroundType {
        case .none:
            if checkerboard { Checkerboard(cell: max(size.width, size.height) / 40) } else { Color.clear }
        case .solid:
            style.backgroundColor.color
        case .gradient:
            gradient
        case .photo:
            if let photo {
                imageFill(photo, blur: style.photoBlur, brightness: style.photoBrightness, scale: style.photoScale)
            } else {
                Color(white: 0.85)
            }
        case .blurred:
            if let firstShot {
                imageFill(firstShot, blur: style.blurRadius, brightness: style.blurBrightness, scale: style.blurScale)
            } else {
                Color(white: 0.85)
            }
        }
    }

    @ViewBuilder
    private var gradient: some View {
        let colors = [style.gradientStart.color, style.gradientEnd.color]
        switch style.gradientType {
        case .linear:
            let a = (style.gradientAngle - 90) * .pi / 180
            let dx = cos(a) / 2, dy = sin(a) / 2
            LinearGradient(colors: colors,
                           startPoint: UnitPoint(x: 0.5 - dx, y: 0.5 - dy),
                           endPoint: UnitPoint(x: 0.5 + dx, y: 0.5 + dy))
        case .radial:
            RadialGradient(colors: colors, center: .center, startRadius: 0,
                           endRadius: max(size.width, size.height) * 0.7)
        }
    }

    private func imageFill(_ image: UIImage, blur: Double, brightness: Double, scale: Double) -> some View {
        Image(platformImage: image)
            .resizable()
            .scaledToFill()
            .frame(width: size.width, height: size.height)
            .scaleEffect(scale)
            .blur(radius: blur * min(size.width, size.height))
            .brightness(brightness)
            .frame(width: size.width, height: size.height)
            .clipped()
    }
}

struct Checkerboard: View {
    let cell: CGFloat
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(white: 0.96)))
            let cols = Int(ceil(size.width / cell)), rows = Int(ceil(size.height / cell))
            for r in 0..<rows {
                for c in 0..<cols where (r + c).isMultiple(of: 2) {
                    ctx.fill(Path(CGRect(x: CGFloat(c) * cell, y: CGFloat(r) * cell, width: cell, height: cell)),
                             with: .color(Color(white: 0.86)))
                }
            }
        }
    }
}

private extension View {
    /// Attach the editor's reorder spring only when a caller asks for it. Without the early
    /// return, `.animation(nil, value:)` would suppress the iPhone preview's own order animation.
    @ViewBuilder
    func reorderAnimation(_ animation: Animation?, isDragging: Bool, order: [UUID]) -> some View {
        if let animation {
            self.animation(isDragging ? nil : animation, value: order)
        } else {
            self
        }
    }
}

/// The complete output image at `scale` render units per pixel.
struct CompositionView: View {
    let layout: CompositionLayout
    let style: FrameStyle
    let photo: UIImage?
    let scale: CGFloat
    var checkerboard = false
    /// Editor-only interaction layer drawn over each framed screenshot (select, reorder, context menu).
    var itemOverlay: ((CompositionLayout.Item) -> AnyView)? = nil
    /// Editor-only live drag state: extra offset and whether the item is lifted.
    var itemDrag: ((UUID) -> (offset: CGSize, lifted: Bool))? = nil
    /// Editor-only: the item currently under the pointer. It jumps between slots instead of
    /// animating, so its drag offset can keep it exactly under the cursor.
    var draggingID: UUID? = nil
    /// Editor-only: animation applied to the other items when their order changes.
    var reorderAnimation: Animation? = nil
    /// Tiled export only: render just the items that can touch this rect (in output pixels).
    var visibleRect: CGRect? = nil

    var body: some View {
        let size = layout.canvas * scale
        let unit = layout.unit * scale
        let angle = style.shadowDirection * .pi / 180
        let distance = style.shadowDistance * unit
        let items = visibleRect.map { rect in
            layout.items.filter { ($0.rect * scale).intersects(rect) }
        } ?? layout.items
        let order = layout.items.map(\.id)
        ZStack(alignment: .topLeading) {
            BackgroundView(style: style, photo: photo, firstShot: layout.items.first?.shot.image,
                           size: size, checkerboard: checkerboard)
                .frame(width: size.width, height: size.height)
            ForEach(items) { item in
                let rect = item.rect * scale
                let drag = itemDrag?(item.id)
                FramedScreenshotView(shot: item.shot, style: style, scale: scale * item.factor)
                    .compositingGroup()
                    .shadow(color: style.shadowEnabled ? style.shadowColor.color : .clear,
                            radius: style.shadowEnabled ? style.shadowRadius * unit : 0,
                            x: cos(angle) * distance, y: sin(angle) * distance)
                    .overlay { itemOverlay?(item) }
                    // Scale the card itself before placing it. The drag offset is applied outside,
                    // so the pointer can pin it one-to-one instead of the offset getting scaled.
                    .scaleEffect(drag?.lifted == true ? 1.06 : 1)
                    .place(rect)
                    .offset(drag?.offset ?? .zero)
                    .zIndex(drag?.lifted == true ? 1 : 0)
                    // The lifted card must not animate between slots: its offset already follows
                    // the pointer. Its neighbours still spring to their new positions.
                    .reorderAnimation(reorderAnimation, isDragging: item.id == draggingID, order: order)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipped()
    }
}

@MainActor
enum FrameRenderer {
    static let maxDimension: CGFloat = 12_000
    /// `ImageRenderer` silently produces all-black images once the render target gets too large
    /// (above roughly 40 MP, or 8192 px on a side). Bigger exports are rendered as clipped tiles
    /// and stitched into the final bitmap instead.
    static let maxSinglePassDimension: CGFloat = 8_192
    static let maxSinglePassPixels: CGFloat = 40_000_000
    static let tileLength: CGFloat = 4_600
    static let maxTileOverlap: CGFloat = 768

    static func exportScale(for layout: CompositionLayout, style: FrameStyle) -> CGFloat {
        if let target = style.canvasAspect.pixelSize {
            return target.width / layout.canvas.width
        }
        let s = CGFloat(style.exportScale)
        let largest = max(layout.canvas.width, layout.canvas.height) * s
        return largest > maxDimension ? s * maxDimension / largest : s
    }

    /// Exact integer pixel size of an export. Never exceeds `maxDimension` on either side.
    static func outputSize(for layout: CompositionLayout, style: FrameStyle) -> CGSize {
        let s = exportScale(for: layout, style: style)
        var width = (layout.canvas.width * s).rounded()
        var height = (layout.canvas.height * s).rounded()
        let largest = max(width, height)
        if largest > maxDimension {
            let shrink = maxDimension / largest
            width = (width * shrink).rounded(.down)
            height = (height * shrink).rounded(.down)
        }
        return CGSize(width: max(width, 1), height: max(height, 1))
    }

    static func outputSize(shots: [Screenshot], style: FrameStyle) -> CGSize {
        outputSize(for: CompositionLayout(shots: shots, style: style), style: style)
    }

    static func render(shots: [Screenshot], style: FrameStyle, photo: UIImage?) -> UIImage? {
        guard !shots.isEmpty else { return nil }
        let layout = CompositionLayout(shots: shots, style: style)
        let scale = exportScale(for: layout, style: style)
        let target = outputSize(for: layout, style: style)
        let image = shouldTile(target)
            ? renderTiled(layout: layout, style: style, photo: photo, scale: scale, target: target)
            : renderSinglePass(layout: layout, style: style, photo: photo, scale: scale, target: target)
        return image.map { fit($0, to: target) }
    }

    /// Async variant used by the export actions: between tiles the main actor gets a chance to
    /// update the progress UI, so the spinner keeps moving on a long render.
    static func renderAsync(shots: [Screenshot], style: FrameStyle, photo: UIImage?) async -> UIImage? {
        guard !shots.isEmpty else { return nil }
        let layout = CompositionLayout(shots: shots, style: style)
        let scale = exportScale(for: layout, style: style)
        let target = outputSize(for: layout, style: style)
        guard shouldTile(target) else {
            return renderSinglePass(layout: layout, style: style, photo: photo, scale: scale, target: target)
                .map { fit($0, to: target) }
        }
        return await renderTiledAsync(layout: layout, style: style, photo: photo, scale: scale, target: target)
    }

    private static func shouldTile(_ target: CGSize) -> Bool {
        max(target.width, target.height) > maxSinglePassDimension
            || target.width * target.height > maxSinglePassPixels
    }

    private static func renderSinglePass(layout: CompositionLayout, style: FrameStyle, photo: UIImage?,
                                         scale: CGFloat, target: CGSize) -> UIImage? {
        let renderer = ImageRenderer(content: CompositionView(layout: layout, style: style, photo: photo, scale: 1))
        renderer.scale = scale
        renderer.isOpaque = style.backgroundType != .none
        return renderer.cgImage.map(UIImage.init(pixels:))
    }

    /// Overlapping tile rects, in output pixels, covering the canvas.
    private static func tileRects(layout: CompositionLayout, style: FrameStyle, scale: CGFloat,
                                  target: CGSize) -> [CGRect] {
        // Each tile is rendered with a margin around its core so a soft shadow that crosses the
        // seam is present on both sides of it.
        let shadowReach = style.shadowEnabled
            ? (style.shadowRadius + style.shadowDistance) * layout.unit * scale + 24
            : 0
        let overlap = min(max(shadowReach.rounded(), 64), maxTileOverlap)
        let bounds = CGRect(origin: .zero, size: target)
        var rects: [CGRect] = []
        var x: CGFloat = 0
        while x < target.width {
            var y: CGFloat = 0
            while y < target.height {
                let core = CGRect(x: x, y: y,
                                  width: min(tileLength, target.width - x),
                                  height: min(tileLength, target.height - y))
                rects.append(core.insetBy(dx: -overlap, dy: -overlap).intersection(bounds))
                y += tileLength
            }
            x += tileLength
        }
        return rects
    }

    /// Renders the composition in overlapping tiles so no single `ImageRenderer` pass is oversized.
    private static func renderTiled(layout: CompositionLayout, style: FrameStyle, photo: UIImage?,
                                    scale: CGFloat, target: CGSize) -> UIImage? {
        let opaque = style.backgroundType != .none
        let bounds = CGRect(origin: .zero, size: target)
        let rects = tileRects(layout: layout, style: style, scale: scale, target: target)

        return ImageCanvas.image(size: target, opaque: opaque) { context in
            if !opaque {
                context.clear(bounds)
            }
            for rect in rects {
                let tile: UIImage? = autoreleasepool {
                    renderTile(layout: layout, style: style, photo: photo, scale: scale, target: target, rect: rect)
                }
                guard let cgImage = tile?.pixelCGImage() else { continue }
                // CGContext's origin is bottom-left; flip each tile's destination, not the images.
                let destination = CGRect(x: rect.minX, y: target.height - rect.maxY,
                                         width: rect.width, height: rect.height)
                context.draw(cgImage, in: destination)
            }
        }
    }

    private static func renderTiledAsync(layout: CompositionLayout, style: FrameStyle, photo: UIImage?,
                                         scale: CGFloat, target: CGSize) async -> UIImage? {
        let opaque = style.backgroundType != .none
        let rects = tileRects(layout: layout, style: style, scale: scale, target: target)
        guard let context = CGContext(data: nil,
                                      width: Int(target.width), height: Int(target.height),
                                      bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        if !opaque {
            context.clear(CGRect(origin: .zero, size: target))
        }
        for rect in rects {
            let tile: UIImage? = autoreleasepool {
                renderTile(layout: layout, style: style, photo: photo, scale: scale, target: target, rect: rect)
            }
            if let cgImage = tile?.pixelCGImage() {
                // CGContext's origin is bottom-left; flip each tile's destination, not the images.
                let destination = CGRect(x: rect.minX, y: target.height - rect.maxY,
                                         width: rect.width, height: rect.height)
                context.draw(cgImage, in: destination)
            }
            await Task.yield()
        }
        guard let image = context.makeImage() else { return nil }
        return fit(UIImage(pixels: image), to: target)
    }

    private static func renderTile(layout: CompositionLayout, style: FrameStyle, photo: UIImage?,
                                   scale: CGFloat, target: CGSize, rect: CGRect) -> UIImage? {
        let content = CompositionView(layout: layout, style: style, photo: photo, scale: scale, visibleRect: rect)
            .frame(width: target.width, height: target.height, alignment: .topLeading)
            .offset(x: -rect.minX, y: -rect.minY)
            .frame(width: rect.width, height: rect.height, alignment: .topLeading)
            .clipped()
        let renderer = ImageRenderer(content: content)
        renderer.scale = 1
        renderer.isOpaque = style.backgroundType != .none
        return renderer.cgImage.map(UIImage.init(pixels:))
    }

    /// Guarantees the bitmap is exactly `target` pixels (ImageRenderer can round a hair over the cap).
    private static func fit(_ image: UIImage, to target: CGSize) -> UIImage {
        if let cgImage = image.pixelCGImage(),
           cgImage.width == Int(target.width), cgImage.height == Int(target.height) {
            return image
        }
        return ImageCanvas.resized(image, toPixelSize: target) ?? image
    }

    /// One image (combined) or one per screenshot (separate), per the style.
    static func renderOutputs(shots: [Screenshot], style: FrameStyle, photo: UIImage?) -> [UIImage] {
        if style.multiOutput == .separate || shots.count == 1 {
            return shots.compactMap { render(shots: [$0], style: style, photo: photo) }
        }
        return render(shots: shots, style: style, photo: photo).map { [$0] } ?? []
    }

    /// Async output rendering for the export actions; yields between separate images and tiles.
    static func renderOutputsAsync(shots: [Screenshot], style: FrameStyle, photo: UIImage?) async -> [UIImage] {
        if style.multiOutput == .separate || shots.count == 1 {
            var images: [UIImage] = []
            for shot in shots {
                if let image = await renderAsync(shots: [shot], style: style, photo: photo) {
                    images.append(image)
                }
            }
            return images
        }
        guard let image = await renderAsync(shots: shots, style: style, photo: photo) else { return [] }
        return [image]
    }
}
