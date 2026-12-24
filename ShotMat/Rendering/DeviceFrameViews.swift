import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Screenshot pixels inside a frame, optionally rotated 90° clockwise
/// (used when a portrait frame is drawn and then rotated for landscape).
struct ScreenContent: View {
    let image: UIImage
    let size: CGSize
    let rotate: Bool

    var body: some View {
        if rotate {
            Image(platformImage: image).resizable().interpolation(.high)
                .frame(width: size.height, height: size.width)
                .rotationEffect(.degrees(90))
                .frame(width: size.width, height: size.height)
        } else {
            Image(platformImage: image).resizable().interpolation(.high)
                .frame(width: size.width, height: size.height)
        }
    }
}

private func metal(_ c: RGBAColor) -> LinearGradient {
    LinearGradient(colors: [c.adjusted(0.22).color, c.color, c.adjusted(-0.16).color, c.adjusted(0.08).color],
                   startPoint: .topLeading, endPoint: .bottomTrailing)
}

private func buttonFill(_ c: RGBAColor) -> LinearGradient {
    LinearGradient(colors: [c.adjusted(-0.2).color, c.adjusted(0.12).color, c.adjusted(-0.2).color],
                   startPoint: .leading, endPoint: .trailing)
}

struct NotchShape: Shape {
    func path(in rect: CGRect) -> Path {
        let r = rect.height * 0.5, ear = rect.height * 0.22
        var p = Path()
        p.move(to: CGPoint(x: rect.minX - ear, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.minY + ear), control: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - r))
        p.addQuadCurve(to: CGPoint(x: rect.minX + r, y: rect.maxY), control: CGPoint(x: rect.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX - r, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY - r), control: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + ear))
        p.addQuadCurve(to: CGPoint(x: rect.maxX + ear, y: rect.minY), control: CGPoint(x: rect.maxX, y: rect.minY))
        p.closeSubpath()
        return p
    }
}

// MARK: - Phone

struct PhoneParams {
    var cutout: Cutout
    var cornerRatio: Double
    var finish: DeviceFinish
    var actionButton: Bool
    var cameraControl: Bool
    var hingeCornerRatio: Double? = nil
    var crease = false
    var camera = CGPoint(x: 0.75, y: 0.022)
    var cameraDiameter: Double = 0.028
    /// Foldables drawn half open (`.book` / `.tabletop`); `.flat` for everything else.
    var fold: FoldPosture = .flat
}

/// Rounded rect with separate leading (hinge) and trailing radii.
private func sides(_ leading: CGFloat, _ trailing: CGFloat) -> UnevenRoundedRectangle {
    UnevenRoundedRectangle(topLeadingRadius: max(leading, 0), bottomLeadingRadius: max(leading, 0),
                           bottomTrailingRadius: max(trailing, 0), topTrailingRadius: max(trailing, 0), style: .continuous)
}

struct PhoneFrameView: View {
    let screen: CGSize // portrait, render units
    let params: PhoneParams
    let image: UIImage
    let rotateImage: Bool

    var body: some View {
        let g = PhoneGeometry(screen: screen, cutout: params.cutout, cornerRatio: params.cornerRatio,
                              hingeCornerRatio: params.hingeCornerRatio)
        let body = params.finish.body
        let face = params.finish.face ?? RGBAColor(hex: 0x050505)
        ZStack(alignment: .topLeading) {
            ForEach(Array(g.buttons(action: params.actionButton, cameraControl: params.cameraControl).enumerated()), id: \.offset) { _, rect in
                RoundedRectangle(cornerRadius: g.buttonOut, style: .continuous)
                    .fill(buttonFill(body))
                    .place(rect)
            }
            sides(g.bodyHingeCorner, g.bodyCorner)
                .fill(metal(body))
                .place(g.body)
            sides(g.bodyHingeCorner - g.rim, g.bodyCorner - g.rim)
                .fill(face.color)
                .place(g.body.insetBy(dx: g.rim, dy: g.rim))
            ScreenContent(image: image, size: g.screenRect.size, rotate: rotateImage)
                .clipShape(sides(g.screenHingeCorner, g.screenCorner))
                .place(g.screenRect)
            if params.crease {
                // The Duo's inner panel is natively landscape and folds down its vertical centre line.
                // Frames are drawn in portrait, so the crease runs across the portrait mid-height.
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.10), location: 0.42),
                                       .init(color: .white.opacity(0.10), location: 0.5), .init(color: .black.opacity(0.10), location: 0.58),
                                       .init(color: .clear, location: 1)],
                               startPoint: .top, endPoint: .bottom)
                    .place(CGRect(x: g.screenRect.minX, y: g.screenRect.midY - screen.width * 0.02,
                                  width: g.screenRect.width, height: screen.width * 0.04))
            }
            cutout(g, face: face, body: body)
            sides(g.bodyHingeCorner, g.bodyCorner)
                .strokeBorder(Color.white.opacity(0.25), lineWidth: max(g.rim * 0.22, 0.3))
                .place(g.body)
        }
        .frame(width: g.outer.width, height: g.outer.height, alignment: .topLeading)
    }

    @ViewBuilder
    private func cutout(_ g: PhoneGeometry, face: RGBAColor, body: RGBAColor) -> some View {
        let w = screen.width
        let sr = g.screenRect
        switch params.cutout {
        case .dynamicIsland, .compactIsland:
            let iw = w * (params.cutout == .compactIsland ? 0.20 : 0.31)
            let ih = w * 0.092
            let island = CGRect(x: sr.midX - iw / 2, y: sr.minY + w * 0.03, width: iw, height: ih)
            Capsule().fill(Color.black).place(island)
            Circle()
                .fill(RadialGradient(colors: [Color(red: 0.16, green: 0.18, blue: 0.3), .black],
                                     center: .center, startRadius: 0, endRadius: ih * 0.3))
                .place(CGRect(x: island.maxX - ih * 0.8, y: island.minY + ih * 0.2, width: ih * 0.6, height: ih * 0.6))
        case .notch:
            let nw = w * 0.42, nh = w * 0.08
            let notch = CGRect(x: sr.midX - nw / 2, y: sr.minY, width: nw, height: nh)
            NotchShape().fill(Color.black).place(notch)
            Capsule().fill(Color(white: 0.14))
                .place(CGRect(x: sr.midX - w * 0.06, y: notch.minY + nh * 0.25, width: w * 0.12, height: w * 0.013))
            Circle().fill(Color(red: 0.08, green: 0.09, blue: 0.16))
                .place(CGRect(x: sr.midX + w * 0.09, y: notch.minY + nh * 0.18, width: w * 0.032, height: w * 0.032))
        case .homeButton:
            let cap = sr.minY
            let grille = face.luminance > 0.5 ? Color(white: 0.75) : Color(white: 0.2)
            Capsule().fill(grille)
                .place(CGRect(x: sr.midX - w * 0.07, y: cap * 0.48, width: w * 0.14, height: w * 0.018))
            Circle().fill(Color(white: 0.1))
                .place(CGRect(x: sr.midX - w * 0.2, y: cap * 0.48 - w * 0.009, width: w * 0.036, height: w * 0.036))
            let d = w * 0.17
            let bottomCap = g.body.maxY - sr.maxY
            Circle()
                .fill(face.adjusted(face.luminance > 0.5 ? -0.03 : 0.04).color)
                .overlay(Circle().strokeBorder(body.adjusted(-0.1).color, lineWidth: w * 0.009))
                .place(CGRect(x: sr.midX - d / 2, y: sr.maxY + (bottomCap - d) / 2, width: d, height: d))
        case .holePunch:
            let d = w * params.cameraDiameter
            Circle().fill(Color.black)
                .place(CGRect(x: sr.minX + w * params.camera.x - d / 2, y: sr.minY + w * params.camera.y - d / 2, width: d, height: d))
        case .none:
            EmptyView()
        }
    }
}

// MARK: - Tablet

struct TabletParams {
    var cornerRatio: Double
    var finish: DeviceFinish
    var cameraOnLongEdge: Bool
}

struct TabletFrameView: View {
    let screen: CGSize // portrait
    let params: TabletParams
    let image: UIImage
    let rotateImage: Bool

    var body: some View {
        let g = TabletGeometry(screen: screen, cornerRatio: params.cornerRatio, cameraOnLongEdge: params.cameraOnLongEdge)
        let body = params.finish.body
        ZStack(alignment: .topLeading) {
            ForEach(Array(g.buttons.enumerated()), id: \.offset) { _, rect in
                RoundedRectangle(cornerRadius: g.buttonOut, style: .continuous).fill(buttonFill(body)).place(rect)
            }
            RoundedRectangle(cornerRadius: g.bodyCorner, style: .continuous).fill(metal(body)).place(g.body)
            RoundedRectangle(cornerRadius: max(g.bodyCorner - g.rim, 0), style: .continuous)
                .fill(Color(white: 0.03))
                .place(g.body.insetBy(dx: g.rim, dy: g.rim))
            ScreenContent(image: image, size: g.screenRect.size, rotate: rotateImage)
                .clipShape(RoundedRectangle(cornerRadius: g.screenCorner, style: .continuous))
                .place(g.screenRect)
            Circle().fill(Color(red: 0.1, green: 0.11, blue: 0.18)).place(g.camera)
            RoundedRectangle(cornerRadius: g.bodyCorner, style: .continuous)
                .strokeBorder(Color.white.opacity(0.25), lineWidth: max(g.rim * 0.3, 0.3))
                .place(g.body)
        }
        .frame(width: g.outer.width, height: g.outer.height, alignment: .topLeading)
    }
}

// MARK: - Laptop

struct LaptopFrameView: View {
    let screen: CGSize
    let finish: DeviceFinish
    let hasNotch: Bool
    let image: UIImage

    var body: some View {
        let g = LaptopGeometry(screen: screen, hasNotch: hasNotch)
        let c = finish.body
        let screenCorner = screen.width * 0.008
        ZStack(alignment: .topLeading) {
            UnevenRoundedRectangle(topLeadingRadius: g.lidCorner, bottomLeadingRadius: g.lidCorner * 0.3,
                                   bottomTrailingRadius: g.lidCorner * 0.3, topTrailingRadius: g.lidCorner, style: .continuous)
                .fill(metal(c))
                .place(g.lid)
            UnevenRoundedRectangle(topLeadingRadius: g.lidCorner - g.rim, bottomLeadingRadius: g.lidCorner * 0.2,
                                   bottomTrailingRadius: g.lidCorner * 0.2, topTrailingRadius: g.lidCorner - g.rim, style: .continuous)
                .fill(Color(white: 0.04))
                .place(g.lid.insetBy(dx: g.rim, dy: g.rim))
            ScreenContent(image: image, size: g.screenRect.size, rotate: false)
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: screenCorner, bottomLeadingRadius: 0,
                                                  bottomTrailingRadius: 0, topTrailingRadius: screenCorner, style: .continuous))
                .place(g.screenRect)
            if let notch = g.notch {
                UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: notch.height * 0.45,
                                       bottomTrailingRadius: notch.height * 0.45, topTrailingRadius: 0, style: .continuous)
                    .fill(Color(white: 0.04))
                    .place(notch)
            }
            UnevenRoundedRectangle(topLeadingRadius: g.base.height * 0.15, bottomLeadingRadius: g.base.height * 0.9,
                                   bottomTrailingRadius: g.base.height * 0.9, topTrailingRadius: g.base.height * 0.15, style: .continuous)
                .fill(LinearGradient(colors: [c.adjusted(0.25).color, c.color, c.adjusted(-0.3).color],
                                     startPoint: .top, endPoint: .bottom))
                .place(g.base)
            UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: g.base.height * 0.3,
                                   bottomTrailingRadius: g.base.height * 0.3, topTrailingRadius: 0, style: .continuous)
                .fill(c.adjusted(-0.22).color)
                .place(CGRect(x: g.base.midX - screen.width * 0.08, y: g.base.minY,
                              width: screen.width * 0.16, height: g.base.height * 0.3))
        }
        .frame(width: g.outer.width, height: g.outer.height, alignment: .topLeading)
    }
}

// MARK: - Watch

struct WatchFrameView: View {
    let screen: CGSize
    let finish: DeviceFinish
    let cornerRatio: Double
    let ultra: Bool
    let image: UIImage

    var body: some View {
        let g = WatchGeometry(screen: screen, cornerRatio: cornerRatio, ultra: ultra)
        let c = finish.body
        let band = finish.band ?? c.adjusted(-0.3)
        let bandFill = LinearGradient(colors: [band.adjusted(-0.15).color, band.adjusted(0.08).color, band.adjusted(-0.15).color],
                                      startPoint: .leading, endPoint: .trailing)
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: g.topBand.width * 0.18, style: .continuous).fill(bandFill).place(g.topBand)
            RoundedRectangle(cornerRadius: g.bottomBand.width * 0.18, style: .continuous).fill(bandFill).place(g.bottomBand)
            RoundedRectangle(cornerRadius: g.sideButton.width * 0.4, style: .continuous).fill(buttonFill(c)).place(g.sideButton)
            RoundedRectangle(cornerRadius: g.crown.width * 0.3, style: .continuous)
                .fill(buttonFill(c))
                .overlay(
                    HStack(spacing: g.crown.width * 0.05) {
                        ForEach(0..<6, id: \.self) { _ in Rectangle().fill(Color.black.opacity(0.18)) }
                    }
                    .padding(.vertical, g.crown.height * 0.08)
                    .padding(.leading, g.crown.width * 0.45)
                )
                .place(g.crown)
            if let action = g.actionButton {
                RoundedRectangle(cornerRadius: action.width * 0.35, style: .continuous)
                    .fill(Color(red: 0.98, green: 0.42, blue: 0.13))
                    .place(action)
            }
            RoundedRectangle(cornerRadius: g.caseCorner, style: .continuous).fill(metal(c)).place(g.caseRect)
            RoundedRectangle(cornerRadius: g.screenCorner + g.bezel, style: .continuous)
                .fill(Color.black)
                .place(g.screenRect.insetBy(dx: -g.bezel, dy: -g.bezel))
            ScreenContent(image: image, size: g.screenRect.size, rotate: false)
                .clipShape(RoundedRectangle(cornerRadius: g.screenCorner, style: .continuous))
                .place(g.screenRect)
            RoundedRectangle(cornerRadius: g.caseCorner, style: .continuous)
                .strokeBorder(Color.white.opacity(0.25), lineWidth: max(screen.width * 0.006, 0.3))
                .place(g.caseRect)
        }
        .frame(width: g.outer.width, height: g.outer.height, alignment: .topLeading)
    }
}

// MARK: - Browser

struct BrowserFrameView: View {
    let screen: CGSize
    let dark: Bool
    let url: String
    let image: UIImage

    var body: some View {
        let g = BrowserGeometry(screen: screen)
        let barColor = dark ? Color(red: 0.17, green: 0.17, blue: 0.18) : Color(red: 0.94, green: 0.94, blue: 0.95)
        let pillColor = dark ? Color(red: 0.25, green: 0.25, blue: 0.27) : Color(red: 0.86, green: 0.86, blue: 0.88)
        let textColor = dark ? Color(white: 0.8) : Color(white: 0.3)
        let d = g.bar * 0.26
        let lights: [Color] = [Color(red: 1, green: 0.37, blue: 0.34), Color(red: 1, green: 0.74, blue: 0.18), Color(red: 0.16, green: 0.79, blue: 0.25)]
        let pillW = min(screen.width * (screen.width > screen.height ? 0.42 : 0.62), screen.width - g.bar * 5)
        ZStack(alignment: .topLeading) {
            UnevenRoundedRectangle(topLeadingRadius: g.corner, bottomLeadingRadius: g.corner,
                                   bottomTrailingRadius: g.corner, topTrailingRadius: g.corner, style: .continuous)
                .fill(barColor)
                .place(CGRect(origin: .zero, size: g.outer))
            ForEach(0..<3, id: \.self) { i in
                Circle().fill(lights[i])
                    .place(CGRect(x: g.bar * 0.42 + CGFloat(i) * d * 1.65, y: (g.bar - d) / 2, width: d, height: d))
            }
            HStack(spacing: g.bar * 0.1) {
                Image(systemName: "lock.fill").font(.system(size: g.bar * 0.22))
                Text(url).font(.system(size: g.bar * 0.3, weight: .medium)).lineLimit(1)
            }
            .foregroundStyle(textColor)
            .frame(width: pillW, height: g.bar * 0.58)
            .background(RoundedRectangle(cornerRadius: g.bar * 0.16, style: .continuous).fill(pillColor))
            .offset(x: (screen.width - pillW) / 2, y: g.bar * 0.21)
            ScreenContent(image: image, size: g.screenRect.size, rotate: false)
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: g.corner,
                                                  bottomTrailingRadius: g.corner, topTrailingRadius: 0, style: .continuous))
                .place(g.screenRect)
            UnevenRoundedRectangle(topLeadingRadius: g.corner, bottomLeadingRadius: g.corner,
                                   bottomTrailingRadius: g.corner, topTrailingRadius: g.corner, style: .continuous)
                .strokeBorder(Color.black.opacity(dark ? 0.6 : 0.12), lineWidth: max(g.bar * 0.012, 0.3))
                .place(CGRect(origin: .zero, size: g.outer))
        }
        .frame(width: g.outer.width, height: g.outer.height, alignment: .topLeading)
    }
}
