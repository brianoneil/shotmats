#if os(macOS)
import AppKit
import SwiftUI

/// The editor canvas on the Mac: framed image on the warm stage, direct drag-to-reorder,
/// hover affordances and trackpad/keyboard zoom.
struct MacCanvasStage: View {
    @Environment(ShotMatDocument.self) private var doc
    @Binding var zoom: CGFloat
    /// Double-clicking a device selects it and opens the Frame inspector.
    let onInspect: (UUID) -> Void
    /// Reports the fit scale (points per image pixel) so menu commands can offer Actual Size.
    let onFitScaleChange: (CGFloat) -> Void

    @State private var pan: CGSize = .zero
    @State private var panStart: CGSize?
    @State private var magnifyStart: CGFloat?
    @State private var dragID: UUID?
    @State private var dragTranslation: CGSize = .zero
    @State private var dragStartMidX: CGFloat = 0
    @State private var hoveredID: UUID?

    private let padding: CGFloat = 28
    /// A fixed coordinate space for pointer input. The items themselves move and scale while
    /// dragging, so measuring the drag in the item's local space makes the card trail the cursor.
    private let canvasSpace = "ShotMatMacCanvas"

    var body: some View {
        GeometryReader { geo in
            let layout = CompositionLayout(shots: doc.screenshots, style: doc.style)
            let fit = fitScale(for: layout, in: geo.size)
            let scale = fit * zoom
            let canvas = CGSize(width: layout.canvas.width * scale, height: layout.canvas.height * scale)
            let visiblePan = clamp(pan, canvas: canvas, view: geo.size)

            ZStack {
                Theme.stage

                CompositionView(layout: layout, style: doc.style, photo: doc.backgroundPhoto, scale: scale,
                                checkerboard: true,
                                itemOverlay: { item in
                                    AnyView(itemHandle(item, scale: scale))
                                },
                                itemDrag: { id in dragState(id, layout: layout, scale: scale) },
                                draggingID: dragID,
                                reorderAnimation: .spring(duration: 0.28, bounce: 0.16))
                    .frame(width: canvas.width, height: canvas.height)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(Theme.ink.opacity(0.06), lineWidth: 1)
                    }
                    .shadow(color: .black.opacity(0.22), radius: 28, y: 16)
                    .offset(visiblePan)
                    .gesture(panGesture(canvas: canvas, view: geo.size))
                    .simultaneousGesture(doubleClickToZoom)
                    .animation(.snappy(duration: 0.24), value: doc.style)
                    .onAppear { onFitScaleChange(fit) }
                    .onChange(of: fit) { _, newFit in onFitScaleChange(newFit) }
                    .onChange(of: zoom) { _, new in
                        if new <= 1.001 { pan = .zero }
                    }

                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        MacZoomControl(zoom: $zoom, fitScale: fit, onFit: { resetZoom() })
                            .padding(.trailing, 14)
                            .padding(.bottom, 12)
                    }
                }
                .allowsHitTesting(true)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .coordinateSpace(.named(canvasSpace))
            .simultaneousGesture(magnifyGesture)
            .clipped()
        }
    }

    private func fitScale(for layout: CompositionLayout, in size: CGSize) -> CGFloat {
        let width = max(size.width - padding * 2, 80)
        let height = max(size.height - padding * 2, 80)
        return min(width / max(layout.canvas.width, 1), height / max(layout.canvas.height, 1))
    }

    private func resetZoom() {
        withAnimation(.snappy(duration: 0.24)) {
            zoom = 1
            pan = .zero
        }
    }

    // MARK: Gestures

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
                withAnimation(.snappy(duration: 0.24)) {
                    if zoom > 1.001 {
                        zoom = 1
                        pan = .zero
                    } else {
                        zoom = 2
                    }
                }
            }
    }

    private func panGesture(canvas: CGSize, view: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 3)
            .onChanged { value in
                guard dragID == nil, zoom > 1.001 else { return }
                if panStart == nil { panStart = pan }
                let start = panStart ?? .zero
                pan = clamp(CGSize(width: start.width + value.translation.width,
                                   height: start.height + value.translation.height),
                            canvas: canvas, view: view)
            }
            .onEnded { _ in panStart = nil }
    }

    private func clamp(_ proposed: CGSize, canvas: CGSize, view: CGSize) -> CGSize {
        let maxX = max(0, (canvas.width - view.width) / 2 + padding)
        let maxY = max(0, (canvas.height - view.height) / 2 + padding)
        return CGSize(width: min(max(proposed.width, -maxX), maxX),
                      height: min(max(proposed.height, -maxY), maxY))
    }

    // MARK: Reordering

    private func dragState(_ id: UUID, layout: CompositionLayout, scale: CGFloat) -> (offset: CGSize, lifted: Bool) {
        guard id == dragID, let item = layout.items.first(where: { $0.id == id }) else { return (.zero, false) }
        let currentMidX = item.rect.midX * scale
        return (CGSize(width: dragStartMidX + dragTranslation.width - currentMidX,
                       height: dragTranslation.height), true)
    }

    private func reorderIfNeeded(scale: CGFloat) {
        guard let dragID else { return }
        // Use the document's current order, not the layout captured by the body. Drag events can
        // arrive faster than SwiftUI re-renders; a stale layout would ask to move the card into
        // the slot it already occupies, which reverses the move on the next event.
        let current = CompositionLayout(shots: doc.screenshots, style: doc.style)
        guard let from = current.items.firstIndex(where: { $0.id == dragID }) else { return }

        // Compare the floating card's centre against the other cards' centres. Comparing the
        // finger against whole rects is unstable when cards have different widths: after a swap
        // the finger can still be inside the neighbour's rect and immediately swap back.
        let floatingMidX = dragStartMidX + dragTranslation.width
        let insertion = current.items.reduce(into: 0) { count, item in
            guard item.id != dragID else { return }
            if item.rect.midX * scale < floatingMidX { count += 1 }
        }
        guard insertion != from else { return }
        doc.move(dragID, onto: current.items[insertion].id)
    }

    // MARK: Item interaction

    private func itemHandle(_ item: CompositionLayout.Item, scale: CGFloat) -> some View {
        let id = item.id
        let index = doc.screenshots.firstIndex { $0.id == id } ?? 0
        let selected = doc.selectedID == id
        let hovered = hoveredID == id
        let lifted = dragID == id

        let reorder = DragGesture(minimumDistance: 4, coordinateSpace: .named(canvasSpace))
            .onChanged { value in
                if dragID == nil {
                    withAnimation(.spring(duration: 0.2, bounce: 0.2)) {
                        dragID = id
                        doc.selectedID = id
                    }
                    dragStartMidX = item.rect.midX * scale
                }
                dragTranslation = value.translation
                reorderIfNeeded(scale: scale)
            }
            .onEnded { _ in
                withAnimation(.spring(duration: 0.3, bounce: 0.18)) {
                    dragID = nil
                    dragTranslation = .zero
                }
            }

        return ZStack {
            Color.clear.contentShape(Rectangle())
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(hovered && !lifted ? Theme.accent.opacity(0.7) : (selected ? Theme.accent.opacity(0.35) : .clear),
                              lineWidth: hovered && !lifted ? 1.5 : 1)
            VStack {
                Spacer()
                Capsule()
                    .fill(Theme.accent)
                    .frame(width: selected && !lifted ? 30 : 0, height: 4)
                    .offset(y: 11)
                    .animation(.snappy(duration: 0.2), value: selected)
            }
        }
        .onTapGesture(count: 2) {
            withAnimation(.snappy(duration: 0.2)) { doc.selectedID = id }
            onInspect(id)
        }
        .onTapGesture {
            withAnimation(.snappy(duration: 0.2)) { doc.selectedID = id }
        }
        .highPriorityGesture(reorder)
        .onContinuousHover { phase in
            switch phase {
            case .active:
                if hoveredID != id {
                    hoveredID = id
                    NSCursor.pointingHand.push()
                }
            case .ended:
                if hoveredID == id {
                    hoveredID = nil
                    NSCursor.pop()
                }
            }
        }
        .help("Screenshot \(index + 1) — click to select, drag to reorder, double-click to edit the frame")
        .contextMenu {
            Button {
                withAnimation(.spring(duration: 0.28, bounce: 0.16)) { doc.move(id, by: -1) }
            } label: {
                Label("Move Left", systemImage: "arrow.left")
            }
            .disabled(index == 0)
            Button {
                withAnimation(.spring(duration: 0.28, bounce: 0.16)) { doc.move(id, by: 1) }
            } label: {
                Label("Move Right", systemImage: "arrow.right")
            }
            .disabled(index == doc.screenshots.count - 1)
            Divider()
            Button {
                doc.selectedID = id
                onInspect(id)
            } label: {
                Label("Inspect Frame", systemImage: "slider.horizontal.3")
            }
            Divider()
            Button(role: .destructive) {
                withAnimation(.spring(duration: 0.28)) { doc.remove(id) }
            } label: {
                Label("Remove", systemImage: "trash")
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Screenshot \(index + 1) of \(doc.screenshots.count), \(item.shot.frame.title)")
        .accessibilityHint("Click to select. Drag to reorder. Double-click to edit the frame.")
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
        .accessibilityActions {
            Button("Move Left") { doc.move(id, by: -1) }
            Button("Move Right") { doc.move(id, by: 1) }
            Button("Remove") { doc.remove(id) }
        }
    }
}

/// Compact zoom cluster: `−  Fit  +`. The label is the real on-screen percentage, so "Actual Size"
/// and pinch zoom read the same way as in a professional image editor.
struct MacZoomControl: View {
    @Binding var zoom: CGFloat
    let fitScale: CGFloat
    let onFit: () -> Void
    @Environment(\.displayScale) private var displayScale

    private var label: String {
        if abs(zoom - 1) < 0.001 { return "Fit" }
        let percent = max(1, Int((fitScale * zoom * displayScale * 100).rounded()))
        return "\(percent)%"
    }

    var body: some View {
        HStack(spacing: 0) {
            stepButton("minus", help: "Zoom out (⌘−)") { zoom = min(max(zoom / 1.25, 0.1), 16) }
            Button(action: onFit) {
                Text(label)
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Theme.ink.opacity(0.75))
                    .frame(minWidth: 48, minHeight: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Zoom to fit (⌘0)")
            stepButton("plus", help: "Zoom in (⌘+)") { zoom = min(max(zoom * 1.25, 0.1), 16) }
        }
        .padding(.horizontal, 3)
        .padding(.vertical, 3)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08)))
        .shadow(color: .black.opacity(0.14), radius: 7, y: 2)
    }

    private func stepButton(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Theme.ink.opacity(0.7))
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(symbol == "plus" ? "Zoom in" : "Zoom out")
    }
}
#endif
