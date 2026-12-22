#if os(iOS)
import SwiftUI

/// Maps composition-pixel item rects into the full-screen preview's fitted, unzoomed canvas.
enum FullScreenReorder {
    static let coordinateSpace = "fullScreenPreview"

    static func canvasOrigin(layout: CompositionLayout, fit: CGFloat, in size: CGSize) -> CGPoint {
        let canvas = layout.canvas * fit
        return CGPoint(x: (size.width - canvas.width) / 2, y: (size.height - canvas.height) / 2)
    }

    static func frame(for item: CompositionLayout.Item, fit: CGFloat, origin: CGPoint) -> CGRect {
        CGRect(x: origin.x + item.rect.minX * fit,
               y: origin.y + item.rect.minY * fit,
               width: item.rect.width * fit,
               height: item.rect.height * fit)
    }
}

/// Per-device hit target in full screen: long-press lifts a shot so it can be reordered.
struct FullScreenReorderHandle: View {
    let doc: ShotMatDocument
    let item: CompositionLayout.Item
    let index: Int
    let liveReorder: Bool
    let dragID: UUID?
    let onLift: (UUID, CGFloat) -> Void
    let onDrag: (CGSize, CGFloat) -> Void
    let onDrop: (CGSize) -> Void
    let onMoved: (UUID) -> Void

    var body: some View {
        let id = item.id
        let lifted = dragID == id
        let reorder = LongPressGesture(minimumDuration: 0.25)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named(FullScreenReorder.coordinateSpace)))
            .onChanged { value in
                guard case let .second(true, drag) = value else { return }
                if dragID == nil {
                    onLift(id, drag?.location.x ?? 0)
                }
                onDrag(drag?.translation ?? .zero, drag?.location.x ?? 0)
            }
            .onEnded { value in
                let translation: CGSize
                if case let .second(true, drag) = value {
                    translation = drag?.translation ?? .zero
                } else {
                    translation = .zero
                }
                onDrop(translation)
            }

        Color.clear
            .contentShape(Rectangle())
            .highPriorityGesture(reorder)
            .contextMenu {
                Button {
                    move(id, by: -1)
                } label: {
                    Label("Move Left", systemImage: "arrow.left")
                }
                .disabled(index == 0)
                Button {
                    move(id, by: 1)
                } label: {
                    Label("Move Right", systemImage: "arrow.right")
                }
                .disabled(index == doc.screenshots.count - 1)
            }
            .accessibilityElement()
            .accessibilityLabel("Screenshot \(index + 1) of \(doc.screenshots.count), \(item.shot.frame.title)")
            .accessibilityHint(liveReorder
                               ? "Touch and hold, then drag to reorder."
                               : "Touch and hold, then drag left or right to reorder.")
            .accessibilityAddTraits(lifted ? [.isSelected, .isButton] : .isButton)
            .accessibilityActions {
                Button("Move Left") { move(id, by: -1) }
                Button("Move Right") { move(id, by: 1) }
            }
    }

    private func move(_ id: UUID, by offset: Int) {
        withAnimation(.spring(duration: 0.3, bounce: 0.2)) { doc.move(id, by: offset) }
        onMoved(id)
    }
}

#endif
