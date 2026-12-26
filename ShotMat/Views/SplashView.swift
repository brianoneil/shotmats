#if os(iOS) || RENDER_APP_ICON
import SwiftUI

/// Launch animation in the style of the app icon: a blocky "screenshot" (icon C's yellow chart screen) drops onto the default
/// violet-to-pink canvas, a slim bezel snaps around it, and the unfolded Duo slides in beside
/// it to complete the icon. Tap to skip. With Reduce Motion it shows the finished picture and fades.
struct SplashView: View {
    /// Called once, when the splash should be removed.
    let onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dropped = false      // screenshot card has landed
    @State private var framed = false       // phone bezel has snapped on
    @State private var paired = false       // foldable has joined; phone shifted left
    @State private var titled = false       // wordmark visible
    @State private var landingPulse = false // brief squash when the card lands
    @State private var finished = false

    #if DEBUG
    /// `-ShotMatSplashLoop` replays the animation forever, for recording and review.
    private static let loops = ProcessInfo.processInfo.arguments.contains("-ShotMatSplashLoop")
    #else
    private static let loops = false
    #endif

    var body: some View {
        GeometryReader { geo in
            let m = Metrics(container: geo.size)
            ZStack {
                LinearGradient(colors: [Palette.violet, Palette.pink],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                    .ignoresSafeArea()

                VStack(spacing: m.unit * 0.42) {
                    devices(m)
                    Text("ShotMats")
                        .font(.system(size: m.unit * 0.40, weight: .black, design: .rounded))
                        .foregroundStyle(Palette.cream)
                        .opacity(titled ? 1 : 0)
                        .offset(y: titled ? 0 : m.unit * 0.12)
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
        // Centre on the whole screen, not the safe area (the Duo's status column sits to one side).
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture { finish() }
        .accessibilityElement()
        .accessibilityLabel("ShotMats")
        .accessibilityAddTraits(.isImage)
        .task { await run() }
    }

    #if RENDER_APP_ICON
    // Render the settled artwork without starting the launch timeline.
    static func iconArtwork() -> some View {
        var splash = SplashView(onFinished: {})
        splash._dropped = State(initialValue: true)
        splash._framed = State(initialValue: true)
        splash._paired = State(initialValue: true)
        let metrics = Metrics(container: CGSize(width: 600, height: 750))
        return splash.devices(metrics)
    }
    #endif

    // MARK: - Scene

    private func devices(_ m: Metrics) -> some View {
        ZStack {
            // Shared soft shadow under the pair.
            Ellipse()
                .fill(Color.black.opacity(0.28))
                .frame(width: paired ? m.pairWidth * 0.92 : m.phone.width * 0.9, height: m.unit * 0.16)
                .blur(radius: m.unit * 0.09)
                .offset(y: m.phone.height / 2 + m.unit * 0.10)
                .opacity(dropped ? 1 : 0)

            foldable(m)
                .geometryGroup()
                .offset(x: paired ? m.foldableX : m.foldableX + m.unit * 1.6,
                        y: (m.phone.height - m.foldable.height) / 2)
                .opacity(paired ? 1 : 0)

            // geometryGroup: the bezel and card inside move as one unit when the phone slides left,
            // even while their own springs are still settling.
            phone(m)
                .geometryGroup()
                .offset(x: paired ? m.phoneX : 0)
        }
        .frame(width: m.pairWidth, height: m.phone.height)
    }

    /// The phone: bezel grows out from behind the screenshot card once it has landed.
    private func phone(_ m: Metrics) -> some View {
        let screen = m.phoneFrame.screenRect.size
        return ZStack {
            RoundedRectangle(cornerRadius: m.phoneFrame.bodyCorner, style: .continuous)
                .fill(Palette.bezel)
                .frame(width: m.phone.width, height: m.phone.height)
                .scaleEffect(framed ? 1 : 0.86)
                .opacity(framed ? 1 : 0)

            // The dropped screenshot.
            ZStack {
                RoundedRectangle(cornerRadius: m.phoneFrame.screenCorner, style: .continuous)
                    .fill(Palette.yellow)
                // The icon's little chart: three coral bars between two green ones.
                HStack(alignment: .bottom, spacing: screen.width * 0.045) {
                    bar(Palette.green, width: screen.width * 0.115, height: screen.height * 0.19)
                    bar(Palette.coral, width: screen.width * 0.115, height: screen.height * 0.30)
                    bar(Palette.coral, width: screen.width * 0.115, height: screen.height * 0.37)
                    bar(Palette.coral, width: screen.width * 0.115, height: screen.height * 0.30)
                    bar(Palette.green, width: screen.width * 0.115, height: screen.height * 0.19)
                }
                .offset(y: screen.height * 0.04)
                Capsule()
                    .fill(Palette.bezel)
                    .frame(width: screen.width * 0.31, height: screen.width * 0.092)
                    .offset(y: -screen.height / 2 + screen.width * 0.076)
                    .scaleEffect(framed ? 1 : 0.2)
                    .opacity(framed ? 1 : 0)
            }
            .frame(width: screen.width, height: screen.height)
            .compositingGroup() // one shadow for the whole card, not one per bar
            .shadow(color: .black.opacity(framed ? 0 : 0.30), radius: m.unit * 0.14, y: m.unit * 0.10)
            .scaleEffect(x: landingPulse ? 1.06 : 1, y: landingPulse ? 0.95 : 1)
            .scaleEffect(dropped ? 1 : 1.25)
            .rotationEffect(.degrees(dropped ? 0 : -16))
            .offset(x: dropped ? 0 : -m.unit * 0.5, y: dropped ? 0 : -m.container.height * 0.75)
        }
    }

    /// The unfolded Duo, bent slightly at its hinge like the icon.
    private func foldable(_ m: Metrics) -> some View {
        let half = CGSize(width: m.foldable.width / 2, height: m.foldable.height)
        let outer = (half.height - 2 * m.bezel) * DeviceCatalog.duoInner.cornerRatio + m.bezel
        let inner = half.width - m.bezel
        return HStack(spacing: 0) {
            // Left page: dark green with three bars.
            ZStack {
                UnevenRoundedRectangle(topLeadingRadius: outer, bottomLeadingRadius: outer, style: .continuous)
                    .fill(Palette.bezel)
                ZStack {
                    UnevenRoundedRectangle(topLeadingRadius: outer - m.bezel, bottomLeadingRadius: outer - m.bezel, style: .continuous)
                        .fill(Palette.green)
                    VStack(spacing: inner * 0.11) {
                        block(width: inner * 0.66, height: inner * 0.20, m)
                        block(width: inner * 0.66, height: inner * 0.20, m)
                        block(width: inner * 0.66, height: inner * 0.20, m)
                    }
                }
                .padding(.leading, m.bezel).padding(.vertical, m.bezel)
            }
            .frame(width: half.width, height: half.height)
            .rotation3DEffect(.degrees(13), axis: (x: 0, y: 1, z: 0), anchor: .trailing, perspective: 0.5)

            // Right page: cream with the yellow dot.
            ZStack {
                UnevenRoundedRectangle(bottomTrailingRadius: outer, topTrailingRadius: outer, style: .continuous)
                    .fill(Palette.bezel)
                ZStack {
                    UnevenRoundedRectangle(bottomTrailingRadius: outer - m.bezel, topTrailingRadius: outer - m.bezel, style: .continuous)
                        .fill(Palette.cream)
                    Circle()
                        .fill(Palette.yellow)
                        .frame(width: inner * 0.56)
                        .overlay {
                            Sprout()
                                .fill(Palette.green)
                                .frame(width: inner * 0.34, height: inner * 0.30)
                        }
                        .offset(y: -half.height * 0.16)
                }
                .padding(.trailing, m.bezel).padding(.vertical, m.bezel)
            }
            .frame(width: half.width, height: half.height)
            .rotation3DEffect(.degrees(-13), axis: (x: 0, y: 1, z: 0), anchor: .leading, perspective: 0.5)
        }
    }

    private func bar(_ color: Color, width: CGFloat, height: CGFloat) -> some View {
        Capsule().fill(color).frame(width: width, height: height)
    }

    /// Two leaves on a short stem, as in the icon.
    private struct Sprout: Shape {
        func path(in r: CGRect) -> Path {
            var p = Path()
            let base = CGPoint(x: r.midX, y: r.minY + r.height * 0.52)
            // Left leaf.
            p.move(to: base)
            p.addQuadCurve(to: CGPoint(x: r.minX, y: r.minY), control: CGPoint(x: r.minX, y: r.minY + r.height * 0.62))
            p.addQuadCurve(to: base, control: CGPoint(x: r.midX - r.width * 0.02, y: r.minY))
            // Right leaf.
            p.move(to: base)
            p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY), control: CGPoint(x: r.maxX, y: r.minY + r.height * 0.62))
            p.addQuadCurve(to: base, control: CGPoint(x: r.midX + r.width * 0.02, y: r.minY))
            // Stem.
            let w = r.width * 0.11
            p.addRoundedRect(in: CGRect(x: r.midX - w / 2, y: r.minY + r.height * 0.40, width: w, height: r.height * 0.60),
                             cornerSize: CGSize(width: w / 2, height: w / 2))
            return p
        }
    }

    private func block(width: CGFloat, height: CGFloat, _ m: Metrics) -> some View {
        RoundedRectangle(cornerRadius: min(height * 0.42, m.unit * 0.12), style: .continuous)
            .fill(Palette.cream)
            .frame(width: width, height: height)
    }

    // MARK: - Timeline

    private func run() async {
        repeat {
            reset()
            if reduceMotion {
                dropped = true; framed = true; paired = true; titled = true
                await pause(1.0)
            } else {
                await pause(0.25)
                withAnimation(.spring(duration: 0.55, bounce: 0.28)) { dropped = true }
                await pause(0.34)
                withAnimation(.easeOut(duration: 0.10)) { landingPulse = true }
                await pause(0.10)
                withAnimation(.spring(duration: 0.30, bounce: 0.5)) { landingPulse = false }
                await pause(0.16)
                withAnimation(.spring(duration: 0.38, bounce: 0.45)) { framed = true }
                await pause(0.36)
                withAnimation(.spring(duration: 0.55, bounce: 0.22)) { paired = true }
                await pause(0.30)
                withAnimation(.easeOut(duration: 0.35)) { titled = true }
                await pause(0.95)
            }
            if Self.loops { await pause(0.8) }
        } while Self.loops && !Task.isCancelled
        finish()
    }

    private func reset() {
        var t = Transaction(); t.disablesAnimations = true
        withTransaction(t) {
            dropped = false; framed = false; paired = false; titled = false; landingPulse = false
        }
    }

    private func pause(_ seconds: Double) async {
        try? await Task.sleep(for: .seconds(seconds))
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        onFinished()
    }

    // MARK: - Tokens

    /// Sizes derived from the window, so the scene fits the cover display, the open Duo and iPad alike.
    private struct Metrics {
        let container: CGSize
        /// Base length: the phone's width.
        let unit: CGFloat
        let phone: CGSize
        let foldable: CGSize
        let phoneFrame: PhoneGeometry
        var bezel: CGFloat { phoneFrame.screenRect.minY }
        let gap: CGFloat

        init(container: CGSize) {
            self.container = container
            let duoWidth: CGFloat = 2.1
            let spacing: CGFloat = 0.14
            let byWidth = container.width * 0.70 / (1 + spacing + duoWidth)      // whole pair fits the width, clear of the Duo status column
            let byHeight = container.height * 0.52 / 2.6     // pair plus wordmark must fit the height
            unit = max(min(byWidth, byHeight, 150), 40)
            phone = CGSize(width: unit, height: unit * 1.94)
            // Fit the editor’s modern phone frame inside the icon silhouette.
            // Keep the same border weight on both devices at splash scale.
            let width = unit / (1 + 2 * PhoneGeometry.modernBezelRatio)
            let screen = CGSize(width: width, height: phone.height - (unit - width))
            phoneFrame = PhoneGeometry(screen: screen, cutout: .dynamicIsland, cornerRatio: 0.154)
            // The open Duo is landscape. Apply the panel aspect before adding the bezel.
            let border = 2 * phoneFrame.screenRect.minY
            let panelWidth = unit * duoWidth - border
            foldable = CGSize(width: unit * duoWidth,
                              height: panelWidth * DeviceCatalog.duoInner.screen.aspect + border)
            gap = unit * spacing
        }

        var pairWidth: CGFloat { phone.width + gap + foldable.width }
        var phoneX: CGFloat { -pairWidth / 2 + phone.width / 2 }
        var foldableX: CGFloat { pairWidth / 2 - foldable.width / 2 }
    }

    /// The icon's colours. Fixed (not theme-dependent): the splash always looks like the icon.
    private enum Palette {
        static let violet = Color(red: 0x6A / 255, green: 0x5A / 255, blue: 0xE0 / 255)
        static let pink = Color(red: 0xF0 / 255, green: 0x8B / 255, blue: 0xB8 / 255)
        static let bezel = Color(red: 0x16 / 255, green: 0x13 / 255, blue: 0x12 / 255)
        static let coral = Color(red: 0xF2 / 255, green: 0x54 / 255, blue: 0x2D / 255)
        static let cream = Color(red: 0xFB / 255, green: 0xF3 / 255, blue: 0xE4 / 255)
        static let green = Color(red: 0x1E / 255, green: 0x5A / 255, blue: 0x3E / 255)
        static let yellow = Color(red: 0xFF / 255, green: 0xC6 / 255, blue: 0x3A / 255)
    }
}

#if !RENDER_APP_ICON
#Preview {
    SplashView {}
}
#endif

#endif
