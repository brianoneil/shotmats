import CoreGraphics
import Foundation

enum BackgroundType: String, Codable, CaseIterable, Identifiable {
    case none, solid, gradient, photo, blurred
    var id: String { rawValue }
    var title: String {
        switch self {
        case .none: "None"
        case .solid: "Color"
        case .gradient: "Gradient"
        case .photo: "Photo"
        case .blurred: "Blur"
        }
    }
}

enum GradientType: String, Codable, CaseIterable, Identifiable {
    case linear, radial
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

enum MultiOutput: String, Codable, CaseIterable, Identifiable {
    case combined, separate
    var id: String { rawValue }
    var title: String { self == .combined ? "Combined Image" : "Separate Images" }
}

enum ItemAlignment: String, Codable, CaseIterable, Identifiable {
    case top, center, bottom
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

enum ScaleMode: String, Codable, CaseIterable, Identifiable {
    case fit, fill
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

enum CanvasAspect: String, Codable, CaseIterable, Identifiable {
    case automatic, square, portrait4x5, portrait9x16, landscape16x9, landscape4x3
    case appStore69, appStore65, appStoreIPad13

    var id: String { rawValue }

    var title: String {
        switch self {
        case .automatic: "Automatic"
        case .square: "Square 1:1"
        case .portrait4x5: "Portrait 4:5"
        case .portrait9x16: "Story 9:16"
        case .landscape16x9: "Landscape 16:9"
        case .landscape4x3: "Landscape 4:3"
        case .appStore69: "App Store iPhone 6.9″"
        case .appStore65: "App Store iPhone 6.5″"
        case .appStoreIPad13: "App Store iPad 13″"
        }
    }

    /// Exact output pixels for App Store presets.
    var pixelSize: CGSize? {
        switch self {
        case .appStore69: CGSize(width: 1320, height: 2868)
        case .appStore65: CGSize(width: 1284, height: 2778)
        case .appStoreIPad13: CGSize(width: 2064, height: 2752)
        default: nil
        }
    }

    /// width / height
    var ratio: CGFloat? {
        if let p = pixelSize { return p.width / p.height }
        switch self {
        case .automatic: return nil
        case .square: return 1
        case .portrait4x5: return 4.0 / 5.0
        case .portrait9x16: return 9.0 / 16.0
        case .landscape16x9: return 16.0 / 9.0
        case .landscape4x3: return 4.0 / 3.0
        default: return nil
        }
    }
}

struct GradientPreset: Identifiable {
    let id: Int
    let start: RGBAColor
    let end: RGBAColor
    let angle: Double

    static let all: [GradientPreset] = [
        GradientPreset(id: 0, start: RGBAColor(hex: 0x6A5AE0), end: RGBAColor(hex: 0xF08BB8), angle: 135),
        GradientPreset(id: 1, start: RGBAColor(hex: 0x0F2027), end: RGBAColor(hex: 0x2C5364), angle: 160),
        GradientPreset(id: 2, start: RGBAColor(hex: 0xFF9A5A), end: RGBAColor(hex: 0xFF4E7A), angle: 120),
        GradientPreset(id: 3, start: RGBAColor(hex: 0x43E97B), end: RGBAColor(hex: 0x38F9D7), angle: 135),
        GradientPreset(id: 4, start: RGBAColor(hex: 0x4FACFE), end: RGBAColor(hex: 0x00F2FE), angle: 90),
        GradientPreset(id: 5, start: RGBAColor(hex: 0xF5F7FA), end: RGBAColor(hex: 0xC3CFE2), angle: 180),
        GradientPreset(id: 6, start: RGBAColor(hex: 0x232526), end: RGBAColor(hex: 0x414345), angle: 135),
        GradientPreset(id: 7, start: RGBAColor(hex: 0xFDDB92), end: RGBAColor(hex: 0xD1FDFF), angle: 45),
    ]
}

/// Every document-level setting. Lengths are fractions of the content's
/// longest side, so a style looks the same at any screenshot resolution.
struct FrameStyle: Codable, Equatable {
    // Background
    var backgroundType: BackgroundType = .gradient
    var backgroundColor = RGBAColor(hex: 0xF2F2F7)
    var gradientType: GradientType = .linear
    var gradientStart = RGBAColor(hex: 0x6A5AE0)
    var gradientEnd = RGBAColor(hex: 0xF08BB8)
    var gradientAngle: Double = 135
    var photoBlur: Double = 0
    var photoBrightness: Double = 0
    var photoScale: Double = 1
    var blurRadius: Double = 0.06
    var blurBrightness: Double = -0.08
    var blurScale: Double = 1.4

    // Shadow
    var shadowEnabled = true
    var shadowColor = RGBAColor(hex: 0x000000, alpha: 0.35)
    var shadowRadius: Double = 0.03
    var shadowDistance: Double = 0.012
    var shadowDirection: Double = 90

    // Padding & layout
    var uniformPadding = true
    var padding: Double = 0.08
    var paddingTop: Double = 0.08
    var paddingBottom: Double = 0.08
    var paddingLeading: Double = 0.08
    var paddingTrailing: Double = 0.08
    var spacing: Double = 0.05
    var matchHeights = true
    var alignment: ItemAlignment = .center
    var multiOutput: MultiOutput = .combined

    // Canvas & export
    var canvasAspect: CanvasAspect = .automatic
    var scaleMode: ScaleMode = .fit
    var exportScale: Double = 1

    // Generic frames
    var noFrameRounded = true
    var noFrameCornerRatio: Double = 0.05
    var genericColor = RGBAColor(hex: 0x1C1C1E)
    var genericIsland = true
    var genericCornerRatio: Double = 0.14
    var browserDark = false
    var browserURL = "shotmats.com"

    // MARK: Persistence (shared with the Shortcuts action)

    private static let key = "frameStyle.v1"

    static func load() -> FrameStyle {
        guard let data = UserDefaults.standard.data(forKey: key),
              let style = try? JSONDecoder().decode(FrameStyle.self, from: data) else { return FrameStyle() }
        return style
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }
}
