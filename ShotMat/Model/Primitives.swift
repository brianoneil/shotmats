import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// A Codable sRGB colour.
struct RGBAColor: Codable, Hashable {
    var r: Double
    var g: Double
    var b: Double
    var a: Double

    init(r: Double, g: Double, b: Double, a: Double = 1) {
        self.r = r; self.g = g; self.b = b; self.a = a
    }

    init(hex: UInt32, alpha: Double = 1) {
        r = Double((hex >> 16) & 0xFF) / 255
        g = Double((hex >> 8) & 0xFF) / 255
        b = Double(hex & 0xFF) / 255
        a = alpha
    }

    init(_ color: Color) {
        var rr: CGFloat = 0, gg: CGFloat = 0, bb: CGFloat = 0, aa: CGFloat = 0
        #if os(macOS)
        let resolved = NSColor(color).usingColorSpace(.sRGB)
        rr = resolved?.redComponent ?? 0
        gg = resolved?.greenComponent ?? 0
        bb = resolved?.blueComponent ?? 0
        aa = resolved?.alphaComponent ?? 1
        #else
        UIColor(color).getRed(&rr, green: &gg, blue: &bb, alpha: &aa)
        #endif
        r = min(max(Double(rr), 0), 1)
        g = min(max(Double(gg), 0), 1)
        b = min(max(Double(bb), 0), 1)
        a = min(max(Double(aa), 0), 1)
    }

    var color: Color { Color(.sRGB, red: r, green: g, blue: b, opacity: a) }

    /// Positive values mix toward white, negative toward black.
    func adjusted(_ amount: Double) -> RGBAColor {
        func f(_ c: Double) -> Double { amount >= 0 ? c + (1 - c) * amount : c * (1 + amount) }
        return RGBAColor(r: f(r), g: f(g), b: f(b), a: a)
    }

    func opacity(_ value: Double) -> RGBAColor { RGBAColor(r: r, g: g, b: b, a: value) }

    var luminance: Double { 0.2126 * r + 0.7152 * g + 0.0722 * b }

    static let black = RGBAColor(hex: 0x000000)
    static let white = RGBAColor(hex: 0xFFFFFF)
}

extension Binding where Value == RGBAColor {
    var color: Binding<Color> {
        Binding<Color>(get: { wrappedValue.color }, set: { wrappedValue = RGBAColor($0) })
    }
}

/// Integer pixel dimensions of a screenshot or device display.
struct PixelSize: Hashable, Codable {
    var width: Int
    var height: Int

    init(_ width: Int, _ height: Int) { self.width = width; self.height = height }

    var rotated: PixelSize { PixelSize(height, width) }
    var aspect: Double { Double(width) / Double(max(height, 1)) }
    var isLandscape: Bool { width > height }
    var cgSize: CGSize { CGSize(width: width, height: height) }
    var label: String { "\(width) × \(height)" }
}

extension CGSize {
    static func * (lhs: CGSize, rhs: CGFloat) -> CGSize { CGSize(width: lhs.width * rhs, height: lhs.height * rhs) }
    var swapped: CGSize { CGSize(width: height, height: width) }
    var isLandscape: Bool { width > height }
}

extension CGRect {
    static func * (lhs: CGRect, rhs: CGFloat) -> CGRect {
        CGRect(x: lhs.minX * rhs, y: lhs.minY * rhs, width: lhs.width * rhs, height: lhs.height * rhs)
    }
}

extension View {
    /// Places a view at an absolute rect inside a `.topLeading` ZStack.
    func place(_ rect: CGRect) -> some View {
        frame(width: max(rect.width, 0), height: max(rect.height, 0))
            .offset(x: rect.minX, y: rect.minY)
    }
}
