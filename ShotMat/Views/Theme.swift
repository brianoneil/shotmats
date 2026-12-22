import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Design tokens (see .impeccable.md): one hot accent on warm, tinted neutrals.
/// Neutrals are never pure black/white; everything adapts to light & dark.
enum Theme {
    /// Hot coral, the one loud colour in the chrome.
    static let accent = dynamic(light: 0xF2542D, dark: 0xFF6A45)
    /// Backdrop behind the canvas: a warm "studio" grey, so framed images pop.
    static let stage = dynamic(light: 0xECE8E3, dark: 0x171514)
    /// Sidebar / inspector surface.
    static let panel = dynamic(light: 0xF8F6F3, dark: 0x211E1C)
    /// Raised controls inside the panel (rows, chips).
    static let raised = dynamic(light: 0xFFFDFB, dark: 0x2C2826)
    /// Primary text, a warm near-black / near-white.
    static let ink = dynamic(light: 0x1F1A17, dark: 0xF3EEEA)
    /// Hairlines.
    static let hairline = dynamic(light: 0x1F1A17, dark: 0xF3EEEA, alpha: 0.10)

    /// Spacing scale. Tight within groups (xs–md), generous between groups (lg–xxl).
    enum Space {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 20
        static let xl: CGFloat = 32
        static let xxl: CGFloat = 48
    }

    static func display(_ size: CGFloat) -> Font { .system(size: size, weight: .black, design: .rounded) }

    private static func dynamic(light: UInt32, dark: UInt32, alpha: CGFloat = 1) -> Color {
        #if os(macOS)
        return Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let hex = isDark ? dark : light
            return NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                           green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
        })
        #else
        return Color(UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
        })
        #endif
    }
}

/// Compact circular icon button used on the stage header.
struct StageIconButton: View {
    let systemImage: String
    let label: String
    var size: CGFloat = 38
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: size < 36 ? 13 : 15, weight: .bold))
                .foregroundStyle(Theme.ink)
                .frame(width: size, height: size)
                .background(Theme.ink.opacity(0.07), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
