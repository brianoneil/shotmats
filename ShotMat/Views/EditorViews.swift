#if os(iOS)
import SwiftUI
import UniformTypeIdentifiers

struct EmptyStateView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var colorScheme
    let onPhotos: () -> Void
    let onFiles: () -> Void
    let onPaste: () -> Void
    let onLatest: () -> Void
    let onHelp: () -> Void

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width > geo.size.height && geo.size.width >= 560 && !typeSize.isAccessibilitySize
            let layout = wide ? AnyLayout(HStackLayout(spacing: Theme.Space.xl))
                              : AnyLayout(VStackLayout(spacing: Theme.Space.lg))
            ScrollView {
                layout {
                    WelcomeArtwork()
                        .frame(maxWidth: 440)
                        .frame(height: min(geo.size.height * (wide ? 0.65 : 0.35), 320))
                    VStack(spacing: Theme.Space.xl) {
                        VStack(spacing: Theme.Space.sm) {
                            Text("ShotMats")
                                .font(.system(.largeTitle, design: .rounded, weight: .black))
                            Text("Choose a screenshot and we’ll match it to a device frame.")
                                .font(.body.weight(.medium))
                                .foregroundStyle(Theme.ink.opacity(0.7))
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: 310)
                        }
                        actions
                    }
                    .frame(maxWidth: wide ? min(360, geo.size.width * 0.48) : 360)
                    .layoutPriority(1)
                }
                .padding(.horizontal, wide ? Theme.Space.lg : Theme.Space.xl)
                .padding(.vertical, Theme.Space.xl)
                .frame(maxWidth: .infinity, minHeight: geo.size.height)
                .overlay(alignment: .topLeading) {
                    Button(action: onHelp) {
                        Image(systemName: "questionmark.circle")
                            .font(.title2.weight(.medium))
                            .foregroundStyle(Theme.ink.opacity(0.6))
                            .frame(width: 44, height: 44)
                    }
                    .padding(Theme.Space.sm)
                    .accessibilityLabel("How to use ShotMats")
                }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .foregroundStyle(Theme.ink)
        .background(Theme.panel.ignoresSafeArea())
    }

    private var actions: some View {
        VStack(spacing: Theme.Space.md) {
            Button(action: onPhotos) {
                Label("Choose from Photos", systemImage: "photo.on.rectangle")
                    .padding(.horizontal, Theme.Space.md)
                    .padding(.vertical, Theme.Space.sm)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .foregroundStyle(colorScheme == .dark ? Theme.panel : .white)
                    .background(colorScheme == .dark ? Theme.accent : Color(red: 0.82, green: 0.235, blue: 0.09), in: Capsule())
            }
            Button(action: onLatest) {
                Label("Latest Screenshot", systemImage: "camera.viewfinder")
                    .padding(.horizontal, Theme.Space.md)
                    .padding(.vertical, Theme.Space.sm)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Theme.raised, in: Capsule())
                    .overlay(Capsule().strokeBorder(Theme.hairline))
            }
            HStack(spacing: 0) {
                Button(action: onFiles) {
                    Label("Files", systemImage: "folder")
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                Rectangle().fill(Theme.hairline).frame(width: 1, height: Theme.Space.lg)
                Button(action: onPaste) {
                    Label("Paste", systemImage: "doc.on.clipboard")
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
            }
            .font(.subheadline.bold())
        }
        .font(.headline)
        .multilineTextAlignment(.center)
        .buttonStyle(.plain)
    }
}

/// The two Duo displays show the same landscape at different times of day.
private struct WelcomeArtwork: View {
    var body: some View {
        GeometryReader { geo in
            let unit = min(geo.size.width / 320, geo.size.height / 220)
            ZStack {
                device(Self.day, width: 228 * unit)
                    .rotationEffect(.degrees(-7))
                    .offset(x: -30 * unit, y: -6 * unit)
                device(Self.night, width: 110 * unit)
                    .rotationEffect(.degrees(9))
                    .offset(x: 85 * unit, y: 18 * unit)
                Image(systemName: "sparkles")
                    .font(.system(size: 29 * unit, weight: .bold))
                    .foregroundStyle(Theme.accent)
                    .offset(x: 118 * unit, y: -76 * unit)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .accessibilityHidden(true)
    }

    private func device(_ shot: Screenshot, width: CGFloat) -> some View {
        let style = FrameStyle()
        let scale = width / FrameResolver.outerSize(for: shot, style: style).width
        return FramedScreenshotView(shot: shot, style: style, scale: scale)
            .shadow(color: .black.opacity(0.2), radius: width * 0.06, y: width * 0.06)
    }

    private static let day = sample(night: false)
    private static let night = sample(night: true)

    private static func sample(night: Bool) -> Screenshot {
        let size = night ? CGSize(width: 280, height: 407) : CGSize(width: 570, height: 401)
        let sky: [UInt32] = night ? [0x192455, 0x7269C8, 0xFF9D9C] : [0xFF8456, 0xFFD98A, 0xFFF1AF]
        let hills: [UInt32] = night ? [0x655DB7, 0x393F8B, 0x192455] : [0xFF9260, 0xEB4D34, 0x842544]
        let artwork = ZStack {
            LinearGradient(colors: sky.map { RGBAColor(hex: $0).color }, startPoint: .top, endPoint: .bottom)
            if night {
                Image(systemName: "moon.stars.fill").font(.system(size: 82))
                    .foregroundStyle(.white).offset(x: -24, y: -72)
            } else {
                Circle().fill(Color(red: 1, green: 0.97, blue: 0.78))
                    .frame(width: 148).offset(x: -68, y: -30)
            }
            ForEach(0..<3) { i in
                Path { path in
                    let y = size.height * (0.55 + CGFloat(i) * 0.13)
                    let wave: CGFloat = i == 1 ? -92 : 84
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addCurve(to: CGPoint(x: size.width, y: y - wave / 2),
                                  control1: CGPoint(x: size.width * 0.38, y: y + wave),
                                  control2: CGPoint(x: size.width * 0.65, y: y - wave * 1.8))
                    path.addLine(to: CGPoint(x: size.width, y: size.height))
                    path.addLine(to: CGPoint(x: 0, y: size.height))
                    path.closeSubpath()
                }
                .fill(RGBAColor(hex: hills[i]).color)
            }
        }
        let renderer = ImageRenderer(content: artwork.frame(width: size.width, height: size.height))
        var shot = Screenshot(image: renderer.uiImage ?? UIImage())
        shot.frame = .device(id: night ? "iphoneduocover" : "iphoneduoinner", finish: "Space Black")
        return shot
    }
}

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
        ScrollView {
            VStack(spacing: 28) {
                Text("Welcome to ShotMats").font(.largeTitle.bold()).multilineTextAlignment(.center)
                VStack(alignment: .leading, spacing: 22) {
                    row("iphone.gen3", "Automatic device frames", "ShotMats matches each screenshot to the right iPhone, iPad, Mac or Apple Watch by its exact resolution.")
                    row("paintpalette", "Backgrounds and shadows", "Add colours, gradients, photos or a blurred backdrop, with adjustable shadow and padding.")
                    row("square.stack.3d.up", "Many screenshots at once", "Combine several screenshots side by side or export them separately.")
                    row("bolt.fill", "Shortcuts ready", "Use the “Frame Screenshot(s)” action to automate framing.")
                }
                .padding(.horizontal, 28)
                Button(action: onContinue) { Text("Done").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 24)
            }
            .padding(.top, Theme.Space.xl)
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
