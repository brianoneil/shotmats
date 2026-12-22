import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// A FrameChoice resolved against the style into concrete drawing parameters.
enum ResolvedFrame {
    case phone(PhoneParams)
    case tablet(TabletParams)
    case laptop(finish: DeviceFinish, notch: Bool)
    case watch(finish: DeviceFinish, cornerRatio: Double, ultra: Bool)
    case browser(dark: Bool, url: String)
    case plain(cornerRatio: Double)
}

enum FrameResolver {
    static func resolve(_ choice: FrameChoice, style: FrameStyle) -> ResolvedFrame {
        let generic = DeviceFinish(id: "Generic", body: style.genericColor)
        switch choice {
        case let .device(id, finishName):
            guard let spec = DeviceCatalog.spec(id) else { return .plain(cornerRatio: 0) }
            let finish = spec.finish(named: finishName)
            switch spec.kind {
            case .phone:
                return .phone(PhoneParams(cutout: spec.cutout, cornerRatio: spec.cornerRatio, finish: finish,
                                          actionButton: spec.actionButton, cameraControl: spec.cameraControl,
                                          hingeCornerRatio: spec.hingeCornerRatio, crease: spec.crease,
                                          camera: spec.camera, cameraDiameter: spec.cameraDiameter,
                                          fold: spec.posture ?? .flat))
            case .tablet:
                return .tablet(TabletParams(cornerRatio: spec.cornerRatio, finish: finish, cameraOnLongEdge: spec.cameraOnLongEdge))
            case .laptop:
                return .laptop(finish: finish, notch: spec.cutout == .notch)
            case .watch:
                return .watch(finish: finish, cornerRatio: spec.cornerRatio, ultra: spec.isUltra)
            }
        case .genericPhone:
            return .phone(PhoneParams(cutout: style.genericIsland ? .dynamicIsland : .none,
                                      cornerRatio: style.genericCornerRatio, finish: generic,
                                      actionButton: false, cameraControl: false))
        case .genericTablet:
            return .tablet(TabletParams(cornerRatio: 0.03, finish: generic, cameraOnLongEdge: true))
        case .browser:
            return .browser(dark: style.browserDark, url: style.browserURL)
        case .none:
            return .plain(cornerRatio: style.noFrameRounded ? style.noFrameCornerRatio : 0)
        }
    }

    /// Outer size of the framed screenshot for a screen of `screen` units.
    static func outerSize(_ frame: ResolvedFrame, screen: CGSize) -> CGSize {
        let landscape = screen.isLandscape
        switch frame {
        case let .phone(p):
            let g = PhoneGeometry(screen: landscape ? screen.swapped : screen, cutout: p.cutout, cornerRatio: p.cornerRatio, hingeCornerRatio: p.hingeCornerRatio)
            if p.fold == .tent {
                // A tent leg is always landscape; a portrait shot is turned to lie along it.
                return TentGeometry(flat: TentFaceGeometry(screen: landscape ? screen : screen.swapped, cornerRatio: p.cornerRatio).size).outer
            }
            let flat = landscape ? g.outer.swapped : g.outer
            guard p.fold != .flat else { return flat }
            return FoldGeometry(flat: flat, posture: p.fold, verticalFold: landscape).outer
        case let .tablet(p):
            let g = TabletGeometry(screen: landscape ? screen.swapped : screen, cornerRatio: p.cornerRatio, cameraOnLongEdge: p.cameraOnLongEdge)
            return landscape ? g.outer.swapped : g.outer
        case let .laptop(_, notch):
            return LaptopGeometry(screen: screen, hasNotch: notch).outer
        case let .watch(_, corner, ultra):
            return WatchGeometry(screen: screen, cornerRatio: corner, ultra: ultra).outer
        case .browser:
            return BrowserGeometry(screen: screen).outer
        case .plain:
            return screen
        }
    }

    static func outerSize(for shot: Screenshot, style: FrameStyle) -> CGSize {
        outerSize(resolve(shot.frame, style: style), screen: shot.pixelSize.cgSize)
    }
}

/// One screenshot inside its frame, drawn at `scale` render units per pixel.
struct FramedScreenshotView: View {
    let shot: Screenshot
    let style: FrameStyle
    let scale: CGFloat

    var body: some View {
        let screen = shot.pixelSize.cgSize * scale
        let landscape = screen.isLandscape
        let resolved = FrameResolver.resolve(shot.frame, style: style)
        let outer = FrameResolver.outerSize(resolved, screen: screen)
        Group {
            switch resolved {
            case let .phone(p):
                if p.fold == .tent {
                    TentFrameView(screen: landscape ? screen : screen.swapped, params: p, image: shot.image,
                                  facingLeft: shot.tentFacingLeft, rotateImage: !landscape)
                } else if p.fold != .flat {
                    let flatSize = FrameResolver.outerSize(.phone(PhoneParams(cutout: p.cutout, cornerRatio: p.cornerRatio, finish: p.finish,
                                                                              actionButton: p.actionButton, cameraControl: p.cameraControl,
                                                                              hingeCornerRatio: p.hingeCornerRatio)), screen: screen)
                    FoldedFrameView(flatSize: flatSize,
                                    geometry: FoldGeometry(flat: flatSize, posture: p.fold, verticalFold: landscape),
                                    bodyColor: p.finish.body) {
                        flatPhone(p, screen: screen, landscape: landscape)
                    }
                } else {
                    flatPhone(p, screen: screen, landscape: landscape)
                }
            case let .tablet(p):
                if landscape {
                    TabletFrameView(screen: screen.swapped, params: p, image: shot.image, rotateImage: true)
                        .rotationEffect(.degrees(-90))
                } else {
                    TabletFrameView(screen: screen, params: p, image: shot.image, rotateImage: false)
                }
            case let .laptop(finish, notch):
                LaptopFrameView(screen: screen, finish: finish, hasNotch: notch, image: shot.image)
            case let .watch(finish, corner, ultra):
                WatchFrameView(screen: screen, finish: finish, cornerRatio: corner, ultra: ultra, image: shot.image)
            case let .browser(dark, url):
                BrowserFrameView(screen: screen, dark: dark, url: url, image: shot.image)
            case let .plain(corner):
                ScreenContent(image: shot.image, size: screen, rotate: false)
                    .clipShape(RoundedRectangle(cornerRadius: min(screen.width, screen.height) * corner, style: .continuous))
            }
        }
        .frame(width: outer.width, height: outer.height)
    }

    /// A phone frame lying flat; landscape shots draw the portrait frame and rotate it.
    @ViewBuilder
    private func flatPhone(_ p: PhoneParams, screen: CGSize, landscape: Bool) -> some View {
        if landscape {
            PhoneFrameView(screen: screen.swapped, params: p, image: shot.image, rotateImage: true)
                .rotationEffect(.degrees(-90))
        } else {
            PhoneFrameView(screen: screen, params: p, image: shot.image, rotateImage: false)
        }
    }
}
