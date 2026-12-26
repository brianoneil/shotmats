#if os(iOS)
import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// Expanded editor stage of the framed output. Separate-image mode pages through
/// each framed screenshot; combined mode shows the single combined image.
struct ExpandedPreview: View {
    let doc: ShotMatDocument
    let dismiss: () -> Void
    @State private var page = 0
    @State private var showChrome = true
    @State private var dismissOffset: CGFloat = 0
    @State private var pageEdge: Edge = .trailing
    @State private var dropTargeted = false

    private var pages: [[Screenshot]] {
        if doc.style.multiOutput == .separate, doc.screenshots.count > 1 {
            return doc.screenshots.map { [$0] }
        }
        return [doc.screenshots]
    }

    var body: some View {
        let pages = pages
        ZStack {
            Theme.stage.opacity(1 - min(abs(dismissOffset) / 600, 0.6)).ignoresSafeArea()

            // Custom paging (not TabView): a paged TabView applies its own safe-area handling,
            // which offset the image by the iPhone Duo's side status column.
            if pages.indices.contains(page) {
                ZoomableComposition(doc: doc, shots: pages[page], style: doc.style, photo: doc.backgroundPhoto,
                                    onSingleTap: { withAnimation(.easeInOut(duration: 0.2)) { showChrome.toggle() } },
                                    onDismissDrag: { dismissOffset = $0 },
                                    onDismiss: { dismiss() },
                                    onPage: { step in turnPage(step, count: pages.count) },
                                    onShowShot: showShot)
                    .id(page)
                    .transition(.asymmetric(insertion: .move(edge: pageEdge == .trailing ? .trailing : .leading),
                                            removal: .move(edge: pageEdge == .trailing ? .leading : .trailing)))
                    .offset(y: dismissOffset)
            }

            if showChrome {
                VStack {
                    HStack {
                        if pages.count > 1 {
                            Text("\(page + 1) of \(pages.count)")
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                                .padding(.horizontal, 12).padding(.vertical, 7)
                                .background(.ultraThinMaterial, in: Capsule())
                        }
                        Spacer()
                        Button { dismiss() } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 15, weight: Theme.controlIconWeight))
                                .frame(width: 38, height: 38)
                                .background(.ultraThinMaterial, in: Circle())
                        }
                        .accessibilityLabel("Collapse preview")
                    }
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    Spacer()
                    if pages.count > 1 {
                        HStack(spacing: 7) {
                            ForEach(pages.indices, id: \.self) { i in
                                Circle().fill(.white.opacity(i == page ? 1 : 0.4)).frame(width: 7, height: 7)
                                    .padding(4)
                                    .contentShape(Rectangle())
                                    .onTapGesture { turnPage(i - page, count: pages.count) }
                            }
                        }
                        .padding(.bottom, 12)
                    }
                }
                .transition(.opacity)
            }

            if dropTargeted {
                FullScreenDropHighlight()
                    .transition(.opacity)
            }
        }
        .dropDestination(for: Data.self) { items, _ in
            let images = items.compactMap(UIImage.init(data:))
            guard !images.isEmpty else { return false }
            doc.add(images)
            showChrome = true
            if let selected = doc.selectedIndex, pagesForCurrentDocument.count > 1 {
                page = selected
            }
            return true
        } isTargeted: { dropTargeted = $0 }
        .animation(.easeInOut(duration: 0.18), value: dropTargeted)
        .onAppear {
            if let selected = doc.selectedIndex, pages.count > 1 { page = selected }
        }
        .onChange(of: doc.screenshots.map(\.id)) { _, ids in
            if ids.isEmpty {
                dismiss()
                return
            }
            page = min(page, max(pagesForCurrentDocument.count - 1, 0))
        }
    }

    /// Re-read after a drop or reorder; `pages` in `body` is a snapshot from the start of the update.
    private var pagesForCurrentDocument: [[Screenshot]] {
        if doc.style.multiOutput == .separate, doc.screenshots.count > 1 {
            return doc.screenshots.map { [$0] }
        }
        return [doc.screenshots]
    }

    private func turnPage(_ step: Int, count: Int) {
        let next = min(max(page + step, 0), count - 1)
        guard next != page else { return }
        pageEdge = step > 0 ? .trailing : .leading
        withAnimation(.spring(duration: 0.35)) { page = next }
    }

    /// Keeps the moved screenshot on screen after a separate-mode reorder.
    private func showShot(_ id: UUID) {
        guard pagesForCurrentDocument.count > 1,
              let index = doc.screenshots.firstIndex(where: { $0.id == id }) else { return }
        guard index != page else { return }
        pageEdge = index > page ? .trailing : .leading
        withAnimation(.spring(duration: 0.35)) { page = index }
    }
}

/// Track scale and motion together. A pinch's original anchor alone loses translations
/// when both fingers move in the same direction.
private struct PreviewMagnification: ViewModifier {
    @Binding var zoom: ZoomState
    @Binding var start: ZoomState?
    let contentSize: CGSize
    let viewport: CGSize
    let maxScale: CGFloat
    let onBegin: () -> Void
    let onCollapse: () -> Void

    func body(content: Content) -> some View {
        if #available(iOS 18, *) {
            content.gesture(PreviewTouches(canPan: zoom.scale > 1.01, change: update, end: finish))
        } else {
            content.simultaneousGesture(MagnifyGesture()
                .onChanged { update($0.startLocation, $0.startLocation, $0.magnification, start == nil) }
                .onEnded { _ in finish(false) })
        }
    }

    private func update(_ anchor: CGPoint, _ current: CGPoint, _ ratio: CGFloat, _ rebase: Bool) {
        if start == nil { onBegin() }
        if rebase || start == nil { start = zoom }
        guard let start else { return }
        let scale = ZoomState.rubberBand(start.scale * ratio, maxScale: maxScale)
        var next = start.zoomed(to: scale, about: anchor, in: viewport)
        next.offset.width += current.x - anchor.x
        next.offset.height += current.y - anchor.y
        if ratio == 1 {
            next.offset = ZoomState.rubberBand(next.offset, limit: next.offsetLimit(content: contentSize, view: viewport))
        }
        zoom = next
    }

    private func finish(_ cancelled: Bool) {
        start = nil
        if !cancelled && zoom.scale < ZoomState.rubberBand(0.88, maxScale: maxScale) {
            onCollapse()
            return
        }
        let settled = zoom.clamped(content: contentSize, view: viewport, maxScale: maxScale)
        if settled != zoom {
            withAnimation(.spring(duration: 0.3)) { zoom = settled }
        }
    }
}

@available(iOS 18, *)
private struct PreviewTouches: UIGestureRecognizerRepresentable {
    let canPan: Bool
    let change: (CGPoint, CGPoint, CGFloat, Bool) -> Void
    let end: (Bool) -> Void

    func makeUIGestureRecognizer(context: Context) -> PreviewTouchRecognizer {
        let recognizer = PreviewTouchRecognizer()
        recognizer.canPan = canPan
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: PreviewTouchRecognizer, context: Context) {
        recognizer.canPan = canPan
    }

    func handleUIGestureRecognizerAction(_ recognizer: PreviewTouchRecognizer, context: Context) {
        switch recognizer.state {
        case .began, .changed, .ended:
            let anchor = context.converter.convert(globalPoint: recognizer.origin)
            let current = context.converter.convert(globalPoint: recognizer.center)
            change(anchor, current, recognizer.ratio, recognizer.rebase)
            if recognizer.state == .ended { end(false) }
        case .cancelled: end(true)
        default: break
        }
    }
}

/// Re-anchor whenever a finger joins or leaves so the remaining finger can continue the pan.
private final class PreviewTouchRecognizer: UIGestureRecognizer {
    var canPan = false
    private var fingers = Set<UITouch>()
    private(set) var origin = CGPoint.zero
    private var span: CGFloat = 0
    private(set) var center = CGPoint.zero
    private(set) var ratio: CGFloat = 1
    private(set) var rebase = true

    private func sample() -> (CGPoint, CGFloat) {
        var iterator = fingers.makeIterator()
        guard let a = iterator.next()?.location(in: nil) else { return (center, span) }
        let b = iterator.next()?.location(in: nil) ?? a
        return (CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2), hypot(a.x - b.x, a.y - b.y))
    }

    private func resetAnchor() {
        (origin, span) = sample()
        center = origin
        ratio = 1
        rebase = true
        if state != .possible { state = .changed }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        fingers.formUnion(touches)
        resetAnchor()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard fingers.count > 1 || canPan || state != .possible else { return }
        measure()
        if state == .possible && fingers.count == 1 && hypot(center.x - origin.x, center.y - origin.y) < 1 { return }
        state = state == .possible ? .began : .changed
        rebase = false
    }

    private func measure() {
        let (point, distance) = sample()
        center = point
        ratio = span > 0 ? distance / span : 1
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        // UIKit can deliver the last few points of a fast pan only on touch-up.
        measure()
        fingers.subtract(touches)
        if fingers.isEmpty { state = state == .possible ? .failed : .ended }
        else { resetAnchor() }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        state = .cancelled
    }

    override func reset() {
        fingers.removeAll()
        super.reset()
    }
}

private struct ZoomableComposition: View {
    let doc: ShotMatDocument
    let shots: [Screenshot]
    let style: FrameStyle
    let photo: UIImage?
    let onSingleTap: () -> Void
    let onDismissDrag: (CGFloat) -> Void
    let onDismiss: () -> Void
    let onPage: (Int) -> Void
    let onShowShot: (UUID) -> Void

    /// The live zoom, applied as-is: gestures write it directly (no separate gesture-state factor
    /// that snaps back on release), and their ends only settle it inside the limits.
    @State private var zoom = ZoomState()
    /// Zoom when the current pinch began, and the drag offset base (re-taken after a pinch).
    @State private var pinchStart: ZoomState?
    @State private var panStart: CGSize?
    /// Live reorder drag: which device is lifted, where the finger is, and where it started.
    @State private var dragID: UUID?
    @State private var dragTranslation: CGSize = .zero
    @State private var dragStartMidX: CGFloat = 0

    private let maxScale: CGFloat = 5

    var body: some View {
        GeometryReader { geo in
            let layout = CompositionLayout(shots: shots, style: style)
            let fit = min(geo.size.width / layout.canvas.width, geo.size.height / layout.canvas.height)
            let zoomed = zoom.scale > 1.01 || pinchStart != nil
            let content = CGSize(width: layout.canvas.width * fit, height: layout.canvas.height * fit)
            let canReorder = doc.screenshots.count > 1 && !zoomed
            let origin = FullScreenReorder.canvasOrigin(layout: layout, fit: fit, in: geo.size)
            CompositionView(layout: layout, style: style, photo: photo, scale: fit, checkerboard: true,
                            itemOverlay: canReorder ? { item in
                                AnyView(handle(for: item, layout: layout, fit: fit, origin: origin, liveReorder: shots.count > 1))
                            } : nil,
                            itemDrag: { id in dragState(id, layout: layout, fit: fit, origin: origin) })
                .scaleEffect(zoom.scale)
                .offset(zoom.offset)
                .frame(width: geo.size.width, height: geo.size.height)
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { location in
                    withAnimation(.spring(duration: 0.35)) {
                        zoom = zoomed ? ZoomState()
                            : zoom.zoomed(to: 2.5, about: location, in: geo.size).clamped(content: content, view: geo.size, maxScale: maxScale)
                    }
                }
                .onTapGesture(count: 1, perform: onSingleTap)
                // Folding/unfolding (or rotating) changes the fit, so start again unzoomed.
                .onChange(of: geo.size) { _, _ in
                    zoom = ZoomState()
                    pinchStart = nil
                    panStart = nil
                }
                .modifier(PreviewMagnification(zoom: $zoom, start: $pinchStart,
                                               contentSize: content, viewport: geo.size,
                                               maxScale: maxScale, onBegin: { onDismissDrag(0) },
                                               onCollapse: onDismiss))
                // Pan while zoomed; otherwise swipe sideways to page or down/up to close.
                // Reorder owns the finger once a device is lifted, so paging/dismiss stay idle.
                .simultaneousGesture(
                    DragGesture(minimumDistance: zoomed ? 1 : 10, coordinateSpace: .global)
                        .onChanged { value in
                            guard dragID == nil, pinchStart == nil else { return }
                            let t = value.translation
                            if zoomed {
                                if #available(iOS 18, *) { return }
                                let base = panStart ?? zoom.offset
                                if panStart == nil { panStart = base }
                                zoom.offset = ZoomState.rubberBand(CGSize(width: base.width + t.width, height: base.height + t.height),
                                                                   limit: zoom.offsetLimit(content: content, view: geo.size))
                                return
                            }
                            // Only a clearly vertical drag previews the swipe-to-close.
                            guard abs(t.height) > 20, abs(t.height) > abs(t.width) * 1.5 else {
                                onDismissDrag(0)
                                return
                            }
                            onDismissDrag(t.height)
                        }
                        .onEnded { value in
                            let wasPanning = panStart != nil
                            panStart = nil
                            guard dragID == nil, pinchStart == nil else { return }
                            if zoomed || wasPanning {
                                if #available(iOS 18, *) { return }
                                withAnimation(.spring(duration: 0.3)) {
                                    zoom = zoom.clamped(content: content, view: geo.size, maxScale: maxScale)
                                }
                            } else if abs(value.translation.width) > abs(value.translation.height) {
                                onDismissDrag(0)
                                if abs(value.translation.width) > 70 { onPage(value.translation.width < 0 ? 1 : -1) }
                            } else if abs(value.translation.height) > 140 {
                                onDismiss()
                            } else {
                                withAnimation(.spring(duration: 0.3)) { onDismissDrag(0) }
                            }
                        }
                )
        }
        .coordinateSpace(name: FullScreenReorder.coordinateSpace)
        .sensoryFeedback(.impact(weight: .medium), trigger: dragID) { _, new in new != nil }
        .sensoryFeedback(.selection, trigger: doc.screenshots.map(\.id))
        .accessibilityElement(children: doc.screenshots.count > 1 ? .contain : .combine)
        .accessibilityLabel("Framed screenshot preview")
        .accessibilityHint(doc.screenshots.count > 1
                           ? "Double-tap to zoom. Touch and hold a device, then drag to reorder."
                           : "Double-tap to zoom")
    }

    /// Offset that keeps the lifted device under the finger even after neighbours swap places.
    private func dragState(_ id: UUID, layout: CompositionLayout, fit: CGFloat, origin: CGPoint) -> (offset: CGSize, lifted: Bool) {
        guard id == dragID, let item = layout.items.first(where: { $0.id == id }) else { return (.zero, false) }
        let currentMidX = FullScreenReorder.frame(for: item, fit: fit, origin: origin).midX
        return (CGSize(width: dragStartMidX + dragTranslation.width - currentMidX, height: dragTranslation.height), true)
    }

    private func handle(for item: CompositionLayout.Item, layout: CompositionLayout, fit: CGFloat,
                        origin: CGPoint, liveReorder: Bool) -> some View {
        let index = doc.screenshots.firstIndex { $0.id == item.id } ?? 0
        return FullScreenReorderHandle(
            doc: doc, item: item, index: index, liveReorder: liveReorder, dragID: dragID,
            onLift: { id, _ in
                withAnimation(.spring(duration: 0.25, bounce: 0.3)) {
                    dragID = id
                    doc.selectedID = id
                }
                dragStartMidX = FullScreenReorder.frame(for: item, fit: fit, origin: origin).midX
            },
            onDrag: { translation, fingerX in
                dragTranslation = translation
                if liveReorder {
                    reorderIfNeeded(layout: layout, fit: fit, origin: origin, fingerX: fingerX)
                }
            },
            onDrop: { translation in
                if !liveReorder, let id = dragID {
                    finishSeparateReorder(id: id, translation: translation)
                }
                withAnimation(.spring(duration: 0.35, bounce: 0.25)) {
                    dragID = nil
                    dragTranslation = .zero
                }
            },
            onMoved: onShowShot)
    }

    /// Swaps the lifted device with whichever neighbour its centre has crossed into.
    private func reorderIfNeeded(layout: CompositionLayout, fit: CGFloat, origin: CGPoint, fingerX: CGFloat) {
        guard let dragID, let from = layout.items.firstIndex(where: { $0.id == dragID }) else { return }
        guard let to = layout.items.firstIndex(where: {
            let frame = FullScreenReorder.frame(for: $0, fit: fit, origin: origin)
            return fingerX >= frame.minX && fingerX <= frame.maxX
        }), to != from else { return }
        withAnimation(.spring(duration: 0.3, bounce: 0.2)) {
            doc.move(dragID, onto: layout.items[to].id)
        }
    }

    /// Separate-image pages show one device, so a left/right drag moves that shot in the set.
    private func finishSeparateReorder(id: UUID, translation: CGSize) {
        guard abs(translation.width) > abs(translation.height), abs(translation.width) > 70 else { return }
        withAnimation(.spring(duration: 0.3, bounce: 0.2)) {
            doc.move(id, by: translation.width < 0 ? -1 : 1)
        }
        onShowShot(id)
    }
}

/// Zoom and pan for the full-screen preview. The content is centred in the view, scaled about the
/// view's centre, then offset: a content point `p` lands at `centre + (p - centre) * scale + offset`.
struct ZoomState: Equatable {
    var scale: CGFloat = 1
    var offset: CGSize = .zero

    /// Same view point stays put while the scale changes to `newScale`.
    func zoomed(to newScale: CGFloat, about point: CGPoint, in view: CGSize) -> ZoomState {
        let cx = view.width / 2, cy = view.height / 2
        // Where `point` sits in unscaled content space, relative to the centre.
        let ux = (point.x - cx - offset.width) / scale, uy = (point.y - cy - offset.height) / scale
        return ZoomState(scale: newScale,
                         offset: CGSize(width: point.x - cx - ux * newScale, height: point.y - cy - uy * newScale))
    }

    /// How far the scaled content may move before an edge comes inside the view.
    func offsetLimit(content: CGSize, view: CGSize) -> CGSize {
        CGSize(width: max(0, (content.width * scale - view.width) / 2),
               height: max(0, (content.height * scale - view.height) / 2))
    }

    /// Settled state: scale within 1…max (1 recentres), offset within the content's edges.
    func clamped(content: CGSize, view: CGSize, maxScale: CGFloat) -> ZoomState {
        let s = min(max(scale, 1), maxScale)
        guard s > 1.01 else { return ZoomState() }
        // Keep the view centre fixed while pulling an over-zoom back to the maximum.
        var result = s == scale ? self : zoomed(to: s, about: CGPoint(x: view.width / 2, y: view.height / 2), in: view)
        let limit = result.offsetLimit(content: content, view: view)
        result.offset = CGSize(width: min(max(result.offset.width, -limit.width), limit.width),
                               height: min(max(result.offset.height, -limit.height), limit.height))
        return result
    }

    /// Lets a pinch go a little past the limits, with resistance, so the release can settle back.
    static func rubberBand(_ scale: CGFloat, maxScale: CGFloat) -> CGFloat {
        if scale < 1 { return 1 - (1 - scale) * 0.4 }
        if scale > maxScale { return maxScale + (scale - maxScale) * 0.3 }
        return scale
    }

    static func rubberBand(_ offset: CGSize, limit: CGSize) -> CGSize {
        func band(_ v: CGFloat, _ l: CGFloat) -> CGFloat {
            if v > l { return l + (v - l) * 0.35 }
            if v < -l { return -l + (v + l) * 0.35 }
            return v
        }
        return CGSize(width: band(offset.width, limit.width), height: band(offset.height, limit.height))
    }
}

#endif
