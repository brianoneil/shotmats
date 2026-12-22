import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Empty-state artwork drawn with the real frame renderer, so the app shows exactly what it makes.
/// Shared by the iPhone empty state and the Mac drop zone.
struct HeroIllustration: View {
    var body: some View {
        GeometryReader { geo in
            let shot = Screenshot(image: HeroIllustration.sampleScreen)
            let style = FrameStyle()
            let outer = FrameResolver.outerSize(for: shot, style: style)
            let s = min(geo.size.width / outer.width, geo.size.height / outer.height)
            FramedScreenshotView(shot: shot, style: style, scale: s)
                .shadow(color: .black.opacity(0.25), radius: 18, y: 10)
                .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    /// A stand-in app screen in the brand's violet-to-pink gradient, built once.
    @MainActor
    static let sampleScreen: UIImage = {
        let size = CGSize(width: 1206, height: 2622)
        let renderer = ImageRenderer(content: HeroScreenArtwork().frame(width: size.width, height: size.height))
        renderer.scale = 1
        return renderer.cgImage.map(UIImage.init(pixels:)) ?? UIImage()
    }()
}

/// The fake app screen inside the hero device. Deliberately typographic, no icon grid clichés.
private struct HeroScreenArtwork: View {
    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [Color(red: 0.42, green: 0.35, blue: 0.88),
                                    Color(red: 0.94, green: 0.55, blue: 0.72)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(alignment: .leading, spacing: 34) {
                Text("ShotMats")
                    .font(.system(size: 150, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                Spacer(minLength: 40)
                ForEach(0..<4, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 60, style: .continuous)
                        .fill(.white.opacity(0.9))
                        .frame(height: 300)
                        .overlay(alignment: .leading) {
                            Circle()
                                .fill(Color.black.opacity(0.08))
                                .frame(width: 96, height: 96)
                                .padding(.leading, 48)
                        }
                        .opacity(1 - Double(index) * 0.14)
                }
            }
            .padding(90)
        }
    }
}
