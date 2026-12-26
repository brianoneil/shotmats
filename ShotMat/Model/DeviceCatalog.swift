import CoreGraphics
import Foundation

enum DeviceKind: String, Codable, CaseIterable {
    case phone, tablet, laptop, watch

    var family: String {
        switch self {
        case .phone: "iPhone"
        case .tablet: "iPad"
        case .laptop: "Mac"
        case .watch: "Apple Watch"
        }
    }

    var symbol: String {
        switch self {
        case .phone: "iphone"
        case .tablet: "ipad"
        case .laptop: "laptopcomputer"
        case .watch: "applewatch"
        }
    }
}

/// How a foldable is posed in its frame. A screenshot cannot reveal the hinge angle (the unfolded
/// panel captures 2007×2853 whether flat or half open), so the user picks it.
enum FoldPosture: String, Codable {
    /// Fully open and flat.
    case flat
    /// Half open like a book: fold runs vertically (landscape shots), both pages angled toward the viewer.
    case book
    /// Half open on a table (Flex): fold runs horizontally (portrait shots), the lower half lies flat.
    case tabletop
    /// Stylized tent: an upside-down V with the hinge along the top; each leg is half the panel
    /// (2007×1426, wider than tall), so it takes landscape shots. The Duo folds inward and can't
    /// really stand this way; offered for marketing shots.
    case tent
}

enum Cutout: String, Codable {
    case dynamicIsland, compactIsland, notch, homeButton, holePunch, none
}

struct DeviceFinish: Identifiable, Hashable {
    let id: String
    let body: RGBAColor
    var face: RGBAColor? = nil
    var band: RGBAColor? = nil
    var name: String { id }
}

/// Parametric description of a device. Frames are drawn procedurally from this.
struct DeviceSpec: Identifiable, Hashable {
    let id: String
    let name: String
    let kind: DeviceKind
    /// Native screenshot size in its natural orientation
    /// (portrait for phone/tablet/watch, landscape for Mac).
    let screen: PixelSize
    let cutout: Cutout
    /// Display corner radius divided by the screen's short side.
    let cornerRatio: Double
    let year: Int
    var actionButton = false
    var cameraControl = false
    var cameraOnLongEdge = false
    var isUltra = false
    /// Foldables: corner radius on the hinge (leading) side / screen short side.
    var hingeCornerRatio: Double? = nil
    /// Foldables: draw the fold crease down the middle of the display.
    var crease = false
    /// Foldables: posture the frame is drawn in (`nil` for devices that don't fold).
    var posture: FoldPosture? = nil
    /// `.holePunch` camera: centre (fractions of screen width) and diameter (fraction of width).
    var camera: CGPoint = CGPoint(x: 0.75, y: 0.022)
    var cameraDiameter: Double = 0.028
    let finishes: [DeviceFinish]

    static func == (lhs: DeviceSpec, rhs: DeviceSpec) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    var rotatable: Bool { kind == .phone || kind == .tablet }

    /// Screen sizes this frame matches. Half-open postures only exist in one orientation:
    /// Book needs the fold vertical (landscape), Tabletop needs it horizontal (portrait).
    var matchSizes: [PixelSize] {
        switch posture {
        case .book, .tent: [screen.rotated]
        case .tabletop: [screen]
        default: rotatable ? [screen, screen.rotated] : [screen]
        }
    }

    var isDuo: Bool { id.hasPrefix("iphoneduo") }

    func finish(named name: String) -> DeviceFinish {
        finishes.first { $0.id == name } ?? finishes[0]
    }
}

private func f(_ name: String, _ hex: UInt32, face: UInt32? = nil, band: UInt32? = nil) -> DeviceFinish {
    DeviceFinish(id: name, body: RGBAColor(hex: hex),
                 face: face.map { RGBAColor(hex: $0) },
                 band: band.map { RGBAColor(hex: $0) })
}

enum DeviceCatalog {
    // MARK: Finishes

    // Apple’s iPhone 18 Pro color picker swatches.
    private static let pro18 = [f("Burgundy", 0x2E0F14), f("Glacier", 0xA3B1C4), f("Silver", 0xC4C4C4), f("Black", 0x242424)]
    private static let pro17 = [f("Cosmic Orange", 0xE0702F), f("Deep Blue", 0x2E3B55), f("Silver", 0xD8D9DB)]
    private static let air = [f("Space Black", 0x2A2A2D), f("Cloud White", 0xEDEDE9), f("Light Gold", 0xE6D7BC), f("Sky Blue", 0xC5D8E8)]
    private static let base17 = [f("Black", 0x2F2F31), f("White", 0xF1F1EF), f("Mist Blue", 0xA8BBD2), f("Sage", 0xB5C1A4), f("Lavender", 0xC8BBDC)]
    private static let pro16 = [f("Black Titanium", 0x3C3B39), f("White Titanium", 0xE7E5E0), f("Natural Titanium", 0xBDB5A9), f("Desert Titanium", 0xC5A88B)]
    private static let base16 = [f("Black", 0x3A3A3C), f("White", 0xF4F4F0), f("Pink", 0xF1B5C5), f("Teal", 0x9FCCC5), f("Ultramarine", 0x6B7BE0)]
    private static let pro15 = [f("Black Titanium", 0x3B3B3D), f("White Titanium", 0xE5E3DE), f("Blue Titanium", 0x3F4858), f("Natural Titanium", 0xB9B3A8)]
    private static let base15 = [f("Black", 0x3B3E42), f("Blue", 0xCFDDE6), f("Green", 0xD3E0CC), f("Yellow", 0xF2E5B8), f("Pink", 0xF2D3D8)]
    private static let base14 = [f("Midnight", 0x262A33), f("Starlight", 0xF1EBE2), f("Blue", 0xA2B8CF), f("Purple", 0xC9BFD9), f("Red", 0xC8102E)]
    private static let classic = [f("Black", 0x2C2C2E, face: 0x0B0B0C), f("White", 0xE9E9EB, face: 0x0B0B0C), f("Red", 0xBA0C2F, face: 0x0B0B0C)]
    private static let classicPlus = [f("Space Gray", 0x6E6E73, face: 0x0B0B0C), f("Silver", 0xDADBDD, face: 0xF7F7F7), f("Gold", 0xE8D3BE, face: 0xF7F7F7)]
    private static let ipadPro = [f("Space Black", 0x3A3A3C), f("Silver", 0xE2E3E5)]
    private static let ipadAir = [f("Space Gray", 0x5E5E62), f("Blue", 0x9DB2C7), f("Purple", 0xC2B6D3), f("Starlight", 0xE8E1D6)]
    private static let ipadMini = [f("Space Gray", 0x5E5E62), f("Starlight", 0xE8E1D6), f("Blue", 0xA7B7C9), f("Purple", 0xC9BDD8)]
    private static let mbp = [f("Space Black", 0x2E2E30), f("Silver", 0xE2E3E4)]
    private static let mba = [f("Midnight", 0x2E3642), f("Starlight", 0xE6DFD3), f("Sky Blue", 0xBFD2DF), f("Silver", 0xE2E3E4)]
    private static let duo = [f("Space Black", 0x2B2B2E), f("Silver", 0xDCDDE0), f("Light Gold", 0xE5D6BD), f("Deep Blue", 0x2F3D58)]
    private static let watch = [
        f("Jet Black", 0x1E1E20, band: 0x1C1C1E), f("Rose Gold", 0xE9C9B9, band: 0xEBC9C3),
        f("Silver", 0xDCDDDF, band: 0xC9C7D9), f("Space Gray", 0x5A5B60, band: 0x2E3C55),
    ]
    private static let ultra = [f("Natural", 0xC9C3B7, band: 0x2D3C5A), f("Black", 0x2A2A2C, band: 0x1C1C1E)]

    // MARK: Devices

    static let duoInner = DeviceSpec(id: "iphoneduoinner", name: "iPhone Duo – Unfolded", kind: .phone, screen: PixelSize(2007, 2853), cutout: .none, cornerRatio: 165.0 / 2007, year: 2026, crease: true, posture: .flat, finishes: duo)

    static let all: [DeviceSpec] = [
        // iPhone Duo (foldable). Sizes and corner radii come from the iPhone Duo simulator
        // device profile (capabilities.plist): cover 1398×2034 @3x, corners 8pt hinge / 59pt outer;
        // inner 2007×2853 @3x (shown landscape 2853×2007 when open), corners 55pt, no visible cutout.
        // Cover camera position measured from a simulator screenshot.
        DeviceSpec(id: "iphoneduocover", name: "iPhone Duo – Cover Display", kind: .phone, screen: PixelSize(1398, 2034), cutout: .holePunch, cornerRatio: 177.0 / 1398, year: 2026, hingeCornerRatio: 24.0 / 1398, camera: CGPoint(x: 0.898, y: 0.1016), cameraDiameter: 0.08, finishes: duo),
        duoInner,
        // Half-open postures of the same inner panel (drawn in perspective, split at the fold).
        DeviceSpec(id: "iphoneduobook", name: "iPhone Duo – Book (Half Open)", kind: .phone, screen: PixelSize(2007, 2853), cutout: .none, cornerRatio: 165.0 / 2007, year: 2026, crease: true, posture: .book, finishes: duo),
        DeviceSpec(id: "iphoneduotabletop", name: "iPhone Duo – Tabletop (Half Open)", kind: .phone, screen: PixelSize(2007, 2853), cutout: .none, cornerRatio: 165.0 / 2007, year: 2026, crease: true, posture: .tabletop, finishes: duo),
        DeviceSpec(id: "iphoneduotent", name: "iPhone Duo – Tent", kind: .phone, screen: PixelSize(2007, 2853), cutout: .none, cornerRatio: 165.0 / 2007, year: 2026, posture: .tent, finishes: duo),
        // iPhone
        // Both 18 Pro simulator profiles specify 62 pt display corners at 3×.
        DeviceSpec(id: "iphone18promax", name: "iPhone 18 Pro Max", kind: .phone, screen: PixelSize(1320, 2868), cutout: .compactIsland, cornerRatio: 186.0 / 1320, year: 2026, actionButton: true, cameraControl: true, finishes: pro18),
        DeviceSpec(id: "iphone18pro", name: "iPhone 18 Pro", kind: .phone, screen: PixelSize(1206, 2622), cutout: .compactIsland, cornerRatio: 186.0 / 1206, year: 2026, actionButton: true, cameraControl: true, finishes: pro18),
        DeviceSpec(id: "iphone17promax", name: "iPhone 17 Pro Max", kind: .phone, screen: PixelSize(1320, 2868), cutout: .dynamicIsland, cornerRatio: 0.154, year: 2025, actionButton: true, cameraControl: true, finishes: pro17),
        DeviceSpec(id: "iphone17pro", name: "iPhone 17 Pro", kind: .phone, screen: PixelSize(1206, 2622), cutout: .dynamicIsland, cornerRatio: 0.154, year: 2025, actionButton: true, cameraControl: true, finishes: pro17),
        DeviceSpec(id: "iphoneair", name: "iPhone Air", kind: .phone, screen: PixelSize(1260, 2736), cutout: .dynamicIsland, cornerRatio: 0.152, year: 2025, actionButton: true, cameraControl: true, finishes: air),
        DeviceSpec(id: "iphone17", name: "iPhone 17", kind: .phone, screen: PixelSize(1206, 2622), cutout: .dynamicIsland, cornerRatio: 0.154, year: 2025, actionButton: true, cameraControl: true, finishes: base17),
        DeviceSpec(id: "iphone16promax", name: "iPhone 16 Pro Max", kind: .phone, screen: PixelSize(1320, 2868), cutout: .dynamicIsland, cornerRatio: 0.154, year: 2024, actionButton: true, cameraControl: true, finishes: pro16),
        DeviceSpec(id: "iphone16pro", name: "iPhone 16 Pro", kind: .phone, screen: PixelSize(1206, 2622), cutout: .dynamicIsland, cornerRatio: 0.154, year: 2024, actionButton: true, cameraControl: true, finishes: pro16),
        DeviceSpec(id: "iphone16plus", name: "iPhone 16 Plus", kind: .phone, screen: PixelSize(1290, 2796), cutout: .dynamicIsland, cornerRatio: 0.14, year: 2024, actionButton: true, cameraControl: true, finishes: base16),
        DeviceSpec(id: "iphone16", name: "iPhone 16", kind: .phone, screen: PixelSize(1179, 2556), cutout: .dynamicIsland, cornerRatio: 0.14, year: 2024, actionButton: true, cameraControl: true, finishes: base16),
        DeviceSpec(id: "iphone15promax", name: "iPhone 15 Pro Max", kind: .phone, screen: PixelSize(1290, 2796), cutout: .dynamicIsland, cornerRatio: 0.14, year: 2023, actionButton: true, finishes: pro15),
        DeviceSpec(id: "iphone15pro", name: "iPhone 15 Pro", kind: .phone, screen: PixelSize(1179, 2556), cutout: .dynamicIsland, cornerRatio: 0.14, year: 2023, actionButton: true, finishes: pro15),
        DeviceSpec(id: "iphone15", name: "iPhone 15", kind: .phone, screen: PixelSize(1179, 2556), cutout: .dynamicIsland, cornerRatio: 0.14, year: 2023, finishes: base15),
        DeviceSpec(id: "iphone14plus", name: "iPhone 14 Plus", kind: .phone, screen: PixelSize(1284, 2778), cutout: .notch, cornerRatio: 0.126, year: 2022, finishes: base14),
        DeviceSpec(id: "iphone14", name: "iPhone 14", kind: .phone, screen: PixelSize(1170, 2532), cutout: .notch, cornerRatio: 0.121, year: 2022, finishes: base14),
        DeviceSpec(id: "iphone13mini", name: "iPhone 13 mini", kind: .phone, screen: PixelSize(1080, 2340), cutout: .notch, cornerRatio: 0.117, year: 2021, finishes: base14),
        DeviceSpec(id: "iphone11promax", name: "iPhone 11 Pro Max", kind: .phone, screen: PixelSize(1242, 2688), cutout: .notch, cornerRatio: 0.104, year: 2019, finishes: [f("Midnight Green", 0x4E5851), f("Space Gray", 0x535150), f("Silver", 0xEBEBE3), f("Gold", 0xF3DFC9)]),
        DeviceSpec(id: "iphone11pro", name: "iPhone 11 Pro / X / XS", kind: .phone, screen: PixelSize(1125, 2436), cutout: .notch, cornerRatio: 0.104, year: 2019, finishes: [f("Midnight Green", 0x4E5851), f("Space Gray", 0x535150), f("Silver", 0xEBEBE3), f("Gold", 0xF3DFC9)]),
        DeviceSpec(id: "iphone11", name: "iPhone 11 / XR", kind: .phone, screen: PixelSize(828, 1792), cutout: .notch, cornerRatio: 0.1, year: 2019, finishes: [f("Black", 0x1F2020), f("White", 0xF8F8F8), f("Purple", 0xD1CDDA), f("Green", 0xAEE1CD), f("Yellow", 0xFFE681), f("Red", 0xBA0C2E)]),
        DeviceSpec(id: "iphonese", name: "iPhone SE", kind: .phone, screen: PixelSize(750, 1334), cutout: .homeButton, cornerRatio: 0, year: 2022, finishes: classic),
        DeviceSpec(id: "iphone8plus", name: "iPhone 8 Plus", kind: .phone, screen: PixelSize(1242, 2208), cutout: .homeButton, cornerRatio: 0, year: 2017, finishes: classicPlus),

        // iPad
        DeviceSpec(id: "ipadpro13m4", name: "iPad Pro 13″ (M4)", kind: .tablet, screen: PixelSize(2064, 2752), cutout: .none, cornerRatio: 0.022, year: 2024, cameraOnLongEdge: true, finishes: ipadPro),
        DeviceSpec(id: "ipadpro11m4", name: "iPad Pro 11″ (M4)", kind: .tablet, screen: PixelSize(1668, 2420), cutout: .none, cornerRatio: 0.022, year: 2024, cameraOnLongEdge: true, finishes: ipadPro),
        DeviceSpec(id: "ipadair13", name: "iPad Air 13″ / Pro 12.9″", kind: .tablet, screen: PixelSize(2048, 2732), cutout: .none, cornerRatio: 0.0215, year: 2024, cameraOnLongEdge: true, finishes: ipadAir),
        DeviceSpec(id: "ipadair11", name: "iPad Air 11″ / iPad", kind: .tablet, screen: PixelSize(1640, 2360), cutout: .none, cornerRatio: 0.022, year: 2024, cameraOnLongEdge: true, finishes: ipadAir),
        DeviceSpec(id: "ipadmini", name: "iPad mini", kind: .tablet, screen: PixelSize(1488, 2266), cutout: .none, cornerRatio: 0.028, year: 2024, finishes: ipadMini),

        // Mac
        DeviceSpec(id: "mbp16", name: "MacBook Pro 16″", kind: .laptop, screen: PixelSize(3456, 2234), cutout: .notch, cornerRatio: 0.006, year: 2024, finishes: mbp),
        DeviceSpec(id: "mbp14", name: "MacBook Pro 14″", kind: .laptop, screen: PixelSize(3024, 1964), cutout: .notch, cornerRatio: 0.006, year: 2024, finishes: mbp),
        DeviceSpec(id: "mba15", name: "MacBook Air 15″", kind: .laptop, screen: PixelSize(2880, 1864), cutout: .notch, cornerRatio: 0.006, year: 2025, finishes: mba),
        DeviceSpec(id: "mba13", name: "MacBook Air 13″", kind: .laptop, screen: PixelSize(2560, 1664), cutout: .notch, cornerRatio: 0.006, year: 2025, finishes: mba),

        // Apple Watch
        DeviceSpec(id: "watchultra3", name: "Apple Watch Ultra 3", kind: .watch, screen: PixelSize(422, 514), cutout: .none, cornerRatio: 0.2, year: 2025, isUltra: true, finishes: ultra),
        DeviceSpec(id: "watchultra2", name: "Apple Watch Ultra 2", kind: .watch, screen: PixelSize(410, 502), cutout: .none, cornerRatio: 0.2, year: 2023, isUltra: true, finishes: ultra),
        DeviceSpec(id: "watch46", name: "Apple Watch S11 / S10 46mm", kind: .watch, screen: PixelSize(416, 496), cutout: .none, cornerRatio: 0.25, year: 2025, finishes: watch),
        DeviceSpec(id: "watch42", name: "Apple Watch S11 / S10 42mm", kind: .watch, screen: PixelSize(374, 446), cutout: .none, cornerRatio: 0.25, year: 2025, finishes: watch),
        DeviceSpec(id: "watch45", name: "Apple Watch S9 45mm", kind: .watch, screen: PixelSize(396, 484), cutout: .none, cornerRatio: 0.22, year: 2023, finishes: watch),
        DeviceSpec(id: "watch41", name: "Apple Watch S9 41mm", kind: .watch, screen: PixelSize(352, 430), cutout: .none, cornerRatio: 0.22, year: 2023, finishes: watch),
    ]

    private static let byID: [String: DeviceSpec] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    static func spec(_ id: String) -> DeviceSpec? { byID[id] }

    static func devices(of kind: DeviceKind) -> [DeviceSpec] { all.filter { $0.kind == kind } }

    /// Position in the catalog; breaks ties when sorting matches so the order is stable.
    static func order(of id: String) -> Int { all.firstIndex { $0.id == id } ?? .max }
}

/// The ways an iPhone Duo can be held, as offered by the posture toggle.
/// Closed uses the cover display frame; the others use the inner (unfolded) panel.
enum DuoMode: String, CaseIterable, Identifiable {
    case closed, open, book, tabletop, tent

    var id: String { rawValue }

    var specID: String {
        switch self {
        case .closed: "iphoneduocover"
        case .open: "iphoneduoinner"
        case .book: "iphoneduobook"
        case .tabletop: "iphoneduotabletop"
        case .tent: "iphoneduotent"
        }
    }

    var title: String {
        switch self {
        case .closed: "Closed"
        case .open: "Open"
        case .book: "Book"
        case .tabletop: "Tabletop"
        case .tent: "Tent"
        }
    }

    init?(specID: String) {
        guard let mode = DuoMode.allCases.first(where: { $0.specID == specID }) else { return nil }
        self = mode
    }

    /// Modes that make physical sense for a screenshot: a half-open Duo shows Book in landscape
    /// and Tabletop in portrait, never both. Tent's leg is always landscape; a portrait shot
    /// (the cover display often stays portrait in a tent) is turned to fit it.
    static func options(forLandscape landscape: Bool) -> [DuoMode] {
        landscape ? [.closed, .open, .book, .tent] : [.closed, .open, .tabletop, .tent]
    }
}
