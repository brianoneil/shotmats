#if os(iOS)
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct EmptyStateView: View {
    @Binding var pickerItems: [PhotosPickerItem]
    let onFiles: () -> Void
    let onPaste: () -> Void
    let onLatest: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                HeroIllustration()
                    .frame(height: 220)
                    .padding(.top, 24)
                VStack(spacing: 8) {
                    Text("Frame your screenshots")
                        .font(.title2.bold())
                    Text("The quickest way to add device frames to your screenshots. Open one to begin.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 32)

                VStack(spacing: 12) {
                    Button(action: onLatest) {
                        Label("Frame Latest Screenshot", systemImage: "camera.viewfinder")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)

                    PhotosPicker(selection: $pickerItems, maxSelectionCount: 10, matching: .images) {
                        Label("Choose from Photos", systemImage: "photo.on.rectangle")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)

                    HStack(spacing: 12) {
                        Button(action: onFiles) {
                            Label("Files", systemImage: "folder").frame(maxWidth: .infinity)
                        }
                        Button(action: onPaste) {
                            Label("Paste", systemImage: "doc.on.clipboard").frame(maxWidth: .infinity)
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }
                .padding(.horizontal, 24)

                Text("Tip: you can also drop images here, or use the “Frame Screenshot(s)” action in Shortcuts.")
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }
            .padding(.bottom, 32)
        }
    }
}

/// Demo phone drawn with the real frame renderer.

struct CanvasPreview: View {
    @Environment(ShotMatDocument.self) private var doc
    /// Live reorder drag: which device is lifted, where the finger is, and where it started.
    @State private var dragID: UUID?
    @State private var dragTranslation: CGSize = .zero
    @State private var dragStartMidX: CGFloat = 0

    private let captionHeight: CGFloat = 26

    var body: some View {
        GeometryReader { geo in
            let area = CGSize(width: geo.size.width, height: geo.size.height - captionHeight)
            // Always one combined view: every screenshot together on the shared background.
            let layout = CompositionLayout(shots: doc.screenshots, style: doc.style)
            let s = min(area.width / layout.canvas.width, area.height / layout.canvas.height)
            VStack(alignment: .leading, spacing: Theme.Space.sm) {
                CompositionView(layout: layout, style: doc.style, photo: doc.backgroundPhoto, scale: s,
                                checkerboard: true,
                                itemOverlay: doc.screenshots.count > 1 ? { AnyView(handle(for: $0, layout: layout, scale: s)) } : nil,
                                itemDrag: { id in dragState(id, layout: layout, scale: s) })
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .shadow(color: .black.opacity(0.18), radius: 24, y: 12)
                    .sensoryFeedback(.impact(weight: .medium), trigger: dragID) { _, new in new != nil }
                    .sensoryFeedback(.selection, trigger: doc.screenshots.map(\.id))
                Text(caption)
                    .font(.system(size: 11, weight: .heavy, design: .rounded).monospacedDigit())
                    .tracking(0.6)
                    .foregroundStyle(Theme.ink.opacity(0.4))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(height: captionHeight - 10)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            // Drag the preview (or its caption) out as a rendered PNG.
            .onDrag {
                pngProvider {
                    FrameRenderer.render(shots: doc.screenshots, style: doc.style, photo: doc.backgroundPhoto)
                }
            }
            .animation(.smooth(duration: 0.25), value: doc.style)
            .animation(.spring(duration: 0.35, bounce: 0.2), value: doc.screenshots.map(\.id))
        }
    }

    /// Offset that keeps the lifted device under the finger even after neighbours swap places.
    private func dragState(_ id: UUID, layout: CompositionLayout, scale s: CGFloat) -> (offset: CGSize, lifted: Bool) {
        guard id == dragID, let item = layout.items.first(where: { $0.id == id }) else { return (.zero, false) }
        let currentMidX = item.rect.midX * s
        return (CGSize(width: dragStartMidX + dragTranslation.width - currentMidX, height: dragTranslation.height), true)
    }

    /// Interaction layer over one device: tap selects; press-and-hold lifts it, then drag to reorder.
    private func handle(for item: CompositionLayout.Item, layout: CompositionLayout, scale s: CGFloat) -> some View {
        let id = item.id
        let index = doc.screenshots.firstIndex { $0.id == id } ?? 0
        let selected = doc.selectedID == id
        let lifted = dragID == id
        let reorder = LongPressGesture(minimumDuration: 0.25)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .global))
            .onChanged { value in
                guard case let .second(true, drag) = value else { return }
                if dragID == nil {
                    withAnimation(.spring(duration: 0.25, bounce: 0.3)) {
                        dragID = id
                        doc.selectedID = id
                    }
                    dragStartMidX = item.rect.midX * s
                }
                dragTranslation = drag?.translation ?? .zero
                reorderIfNeeded(layout: layout, scale: s)
            }
            .onEnded { _ in
                withAnimation(.spring(duration: 0.35, bounce: 0.25)) {
                    dragID = nil
                    dragTranslation = .zero
                }
            }
        return Color.clear
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) {
                Capsule()
                    .fill(Theme.accent)
                    .frame(width: selected && !lifted ? 34 : 0, height: 5)
                    .offset(y: 13)
                    .animation(.spring(duration: 0.3, bounce: 0.3), value: selected)
            }
            .onTapGesture {
                withAnimation(.spring(duration: 0.3, bounce: 0.25)) { doc.selectedID = id }
            }
            .gesture(reorder)
            .contextMenu {
                Button {
                    withAnimation(.spring(duration: 0.3, bounce: 0.2)) { doc.move(id, by: -1) }
                } label: {
                    Label("Move Left", systemImage: "arrow.left")
                }
                .disabled(index == 0)
                Button {
                    withAnimation(.spring(duration: 0.3, bounce: 0.2)) { doc.move(id, by: 1) }
                } label: {
                    Label("Move Right", systemImage: "arrow.right")
                }
                .disabled(index == doc.screenshots.count - 1)
                Divider()
                Button(role: .destructive) {
                    withAnimation(.spring(duration: 0.3)) { doc.remove(id) }
                } label: {
                    Label("Remove", systemImage: "trash")
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Screenshot \(index + 1) of \(doc.screenshots.count), \(item.shot.frame.title)")
            .accessibilityHint("Double-tap to select. Touch and hold, then drag to reorder.")
            .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
            .accessibilityActions {
                Button("Move Left") { doc.move(id, by: -1) }
                Button("Move Right") { doc.move(id, by: 1) }
                Button("Remove") { doc.remove(id) }
            }
    }

    /// Swaps the lifted device with whichever neighbour its centre has crossed into.
    private func reorderIfNeeded(layout: CompositionLayout, scale s: CGFloat) {
        guard let dragID, let from = layout.items.firstIndex(where: { $0.id == dragID }) else { return }
        let fingerX = dragStartMidX + dragTranslation.width
        guard let to = layout.items.firstIndex(where: { fingerX >= $0.rect.minX * s && fingerX <= $0.rect.maxX * s }),
              to != from else { return }
        withAnimation(.spring(duration: 0.3, bounce: 0.2)) {
            doc.move(dragID, onto: layout.items[to].id)
        }
    }

    private var caption: String {
        let count = doc.screenshots.count
        if doc.style.multiOutput == .separate, count > 1 {
            return "Exports \(count) separate images · hold a device to drag it"
        }
        let out = FrameRenderer.outputSize(shots: doc.screenshots, style: doc.style)
        let size = "\(String(Int(out.width))) × \(String(Int(out.height))) PNG"
        return count > 1 ? size + " · hold a device to drag it" : size
    }
}

struct OnboardingView: View {
    let onContinue: () -> Void

    var body: some View {
        VStack(spacing: 28) {
            Spacer()
            Text("Welcome to ShotMats").font(.largeTitle.bold()).multilineTextAlignment(.center)
            VStack(alignment: .leading, spacing: 22) {
                row("iphone.gen3", "Automatic device frames", "ShotMats matches each screenshot to the right iPhone, iPad, Mac or Apple Watch by its exact resolution.")
                row("paintpalette", "Backgrounds and shadows", "Add colours, gradients, photos or a blurred backdrop, with adjustable shadow and padding.")
                row("square.stack.3d.up", "Many screenshots at once", "Combine several screenshots side by side or export them separately.")
                row("bolt.fill", "Shortcuts ready", "Use the “Frame Screenshot(s)” action to automate framing.")
            }
            .padding(.horizontal, 28)
            Spacer()
            Button(action: onContinue) { Text("Continue").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
        }
    }

    private func row(_ icon: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: icon).font(.title2).foregroundStyle(Color.accentColor).frame(width: 34)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(text).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}

#endif
