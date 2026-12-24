#if os(macOS)
import AppKit
import SwiftUI

/// First-run and empty state for the Mac editor. The whole window is a drop target; this view
/// teaches the keyboard paths, offers the watched folder's latest captures, and shows the product
/// with the real frame renderer.
struct MacEmptyState: View {
    let onOpenImages: () -> Void
    let onChooseFromPhotos: () -> Void
    let onPaste: () -> Void
    let onFrameLatest: () -> Void
    let onAddImage: (UIImage) -> Void

    @AppStorage(ScreenshotLibrary.autoFrameDefaultsKey) private var autoFrame = true
    @AppStorage(ScreenshotLibrary.folderDefaultsKey) private var screenshotFolderPath = ""

    @AppStorage(ScreenshotLibrary.bookmarkDefaultsKey) private var folderBookmark: Data?
    @State private var recents: [URL] = []

    var body: some View {
        GeometryReader { geo in
            HStack(alignment: .center, spacing: geo.size.width > 1080 ? 56 : 32) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Frame your screenshots.")
                        .font(.system(size: geo.size.width > 1080 ? 46 : 38, weight: .black, design: .rounded))
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, 14)

                    Text("Drop a screenshot anywhere in this window. ShotMats matches the device automatically, then gives you the frame, background and export controls.")
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.ink.opacity(0.62))
                        .lineSpacing(3)
                        .frame(maxWidth: 500, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, 26)

                    HStack(spacing: 10) {
                        Button(action: onOpenImages) {
                            Label("Open Images…", systemImage: "folder")
                                .frame(minWidth: 118)
                        }
                        .buttonStyle(MacEmptyPrimaryButtonStyle())

                        Button(action: onPaste) {
                            Label("Paste", systemImage: "doc.on.clipboard")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                        .help("Paste an image from the clipboard (⇧⌘V)")

                        Button(action: onFrameLatest) {
                            Label("Latest Screenshot", systemImage: "camera.viewfinder")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                        .help("Frame the newest screenshot in the watched folder (⇧⌘S)")
                    }
                    .padding(.bottom, 12)

                    Button(action: onChooseFromPhotos) {
                        Label("Choose from Photos…", systemImage: "photo.on.rectangle")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .buttonStyle(.link)
                    .foregroundStyle(Theme.accent)
                    .padding(.bottom, 22)

                    watcherNote
                        .padding(.bottom, 24)

                    if !recents.isEmpty {
                        recentStrip
                    }
                }
                .frame(maxWidth: 560, alignment: .leading)

                HeroIllustration()
                    .frame(width: 300, height: 420)
                    .clipped()
                    .shadow(color: .black.opacity(0.08), radius: 40, y: 24)
                    .opacity(geo.size.width > 900 ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, geo.size.width > 1080 ? 56 : 32)
            .padding(.vertical, 32)
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .background(Theme.stage)
        .task(id: folderBookmark) {
            let files = await Task.detached(priority: .utility) {
                ScreenshotLibrary.recent(limit: 4)
            }.value
            if !Task.isCancelled { recents = files }
        }
    }

    @ViewBuilder
    private var watcherNote: some View {
        if autoFrame && folderBookmark == nil {
            Button("Choose Screenshot Folder…") { _ = ScreenshotLibrary.chooseFolder() }
        } else {
            watcherStatus
        }
    }

    private var watcherStatus: some View {
        HStack(spacing: 7) {
            Image(systemName: autoFrame ? "dot.radiowaves.left.and.right" : "pause.circle")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(autoFrame ? Theme.accent : Theme.ink.opacity(0.4))
            Text(autoFrame
                 ? "Watching \(folderName) for new screenshots"
                 : "Automatic framing is off — turn it on in Settings")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.ink.opacity(0.5))
        }
        .accessibilityElement(children: .combine)
    }

    private var folderName: String {
        URL(fileURLWithPath: screenshotFolderPath, isDirectory: true).lastPathComponent
    }

    private var recentStrip: some View {
        VStack(alignment: .leading, spacing: 9) {
            SectionTitle("Recent Screenshots")
            HStack(spacing: 9) {
                ForEach(recents, id: \.self) { url in
                    Button {
                        if let image = ScreenshotLibrary.loadImage(at: url) {
                            onAddImage(image)
                        }
                    } label: {
                        recentTile(url)
                    }
                    .buttonStyle(.plain)
                    .help(url.lastPathComponent)
                    .accessibilityLabel("Frame \(url.deletingPathExtension().lastPathComponent)")
                }
            }
        }
    }

    private func recentTile(_ url: URL) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Group {
                if let image = NSImage(contentsOf: url) {
                    Image(platformImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    RoundedRectangle(cornerRadius: 8).fill(Theme.ink.opacity(0.06))
                }
            }
            .frame(width: 96, height: 62)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.hairline))
            Text(url.deletingPathExtension().lastPathComponent)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(Theme.ink.opacity(0.45))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: 96, alignment: .leading)
        }
        .contentShape(Rectangle())
    }
}

/// The empty state's primary action: the brand accent, at a Mac-appropriate height.
private struct MacEmptyPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 15)
            .frame(height: 32)
            .background(Theme.accent.opacity(configuration.isPressed ? 0.82 : 1),
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
    }
}
#endif
