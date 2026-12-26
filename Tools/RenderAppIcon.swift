// From the repository root on macOS:
// swiftc -D RENDER_APP_ICON ShotMat/Model/{Primitives,DeviceCatalog}.swift ShotMat/Rendering/FrameGeometry.swift ShotMat/Views/SplashView.swift Tools/RenderAppIcon.swift -o /tmp/render-icons && /tmp/render-icons
import SwiftUI
import AppKit

@main
struct RenderAppIcon {
    enum Style {
        case light, dark, tinted

        var colors: [Color] {
            switch self {
            case .light: [Color(red: 0.42, green: 0.35, blue: 0.88), Color(red: 0.94, green: 0.55, blue: 0.72)]
            case .dark: [Color(red: 0.1, green: 0.08, blue: 0.44), Color(red: 0.46, green: 0.1, blue: 0.35)]
            case .tinted: [Color(white: 0.02), Color(white: 0.18)]
            }
        }
    }

    @MainActor static func icon(_ style: Style) -> some View {
        ZStack {
            LinearGradient(colors: style.colors, startPoint: .topLeading, endPoint: .bottomTrailing)
            if style == .dark {
                Ellipse().fill(.pink.opacity(0.65)).frame(width: 385, height: 18)
                    .blur(radius: 14).offset(y: 145)
            }
            SplashView.iconArtwork()
                .grayscale(style == .tinted ? 1 : 0)
                .shadow(color: .white.opacity(style == .light ? 0 : 0.6), radius: 1)
                .offset(y: -10)
        }
        .frame(width: 512, height: 512)
    }

    @MainActor static func write(_ view: some View, _ name: String, pixels: Int = 1024, opaque: Bool = true) throws {
        let renderer = ImageRenderer(content: view)
        renderer.scale = CGFloat(pixels) / 512
        renderer.isOpaque = opaque
        let bitmap = NSBitmapImageRep(cgImage: renderer.cgImage!)
        let url = URL(fileURLWithPath: "ShotMat/Assets.xcassets/AppIcon.appiconset/\(name).png")
        try bitmap.representation(using: .png, properties: [:])!.write(to: url, options: .atomic)
    }

    @MainActor static func main() throws {
        try write(icon(.light), "AppIcon")
        try write(icon(.dark), "AppIcon-Dark")
        try write(icon(.tinted), "AppIcon-Tinted")
        let mac = icon(.light)
            .clipShape(RoundedRectangle(cornerRadius: 118, style: .continuous))
            .scaleEffect(0.805)
            .shadow(color: .black.opacity(0.25), radius: 6, y: 5)
        for size in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let suffix = scale == 2 ? "@2x" : ""
                try write(mac, "icon_\(size)x\(size)\(suffix)", pixels: size * scale, opaque: false)
            }
        }
    }
}
