#if os(iOS)
#if DEBUG
import SwiftUI
import UIKit

/// Debug-only verification hook. Launch with `-ShotMatRenderSelfTest` to render representative
/// exports, check their dimensions and sample their pixels, then write `RenderSelfTest.json`
/// (and the two largest renders) into the app's Documents folder.
@MainActor
enum RenderSelfTest {
    struct Check: Codable {
        let name: String
        let pass: Bool
        let detail: String
    }

    private struct Stats {
        let width: Int
        let height: Int
        let nonBlack: Double
        let distinctColors: Int
    }

    static func runIfRequested() {
        guard ProcessInfo.processInfo.arguments.contains("-ShotMatRenderSelfTest") else { return }
        Task { @MainActor in
            await run()
        }
    }

    static func run() async {
        var checks: [Check] = []
        func check(_ name: String, _ pass: Bool, _ detail: String) {
            checks.append(Check(name: name, pass: pass, detail: detail))
        }

        // MARK: Layout resolution (covers the Duo postures, including Flex)
        let insets = EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0)
        let studio = EditorLayout.resolve(size: CGSize(width: 951, height: 669), insets: insets,
                                          posture: .fullyOpen, isPad: false)
        if case let .studio(sidebarWidth) = studio {
            check("Duo open landscape is Studio", sidebarWidth >= 290, "\(studio)")
        } else {
            check("Duo open landscape is Studio", false, "\(studio)")
        }
        let book = EditorLayout.resolve(size: CGSize(width: 951, height: 669), insets: insets,
                                        posture: .partiallyOpen, isPad: false)
        if case let .book(hingeX) = book {
            check("Duo half-open is Book", abs(hingeX - 475.5) < 0.5, "\(book)")
        } else {
            check("Duo half-open is Book", false, "\(book)")
        }
        let flex = EditorLayout.resolve(size: CGSize(width: 669, height: 951), insets: insets,
                                        posture: .fullyOpen, isPad: false)
        if case let .flex(hingeY) = flex {
            // The hinge sits at the physical midpoint: (951 + top 62 + bottom 34) / 2 - top 62.
            check("Duo open portrait is Flex", abs(hingeY - 461.5) < 1, "\(flex)")
        } else {
            check("Duo open portrait is Flex", false, "\(flex)")
        }
        check("iPhone portrait is Stacked",
              EditorLayout.resolve(size: CGSize(width: 402, height: 830), insets: insets,
                                   posture: .unavailable, isPad: false) == .stacked, "stacked")

        // MARK: Pixel rendering
        let shots = [
            Screenshot(image: testImage(CGSize(width: 1206, height: 2622), hue: 0.60)),
            Screenshot(image: testImage(CGSize(width: 2048, height: 2732), hue: 0.38)),
            Screenshot(image: testImage(CGSize(width: 2560, height: 1600), hue: 0.08)),
        ]

        var combinedStyle = FrameStyle()
        combinedStyle.canvasAspect = .automatic
        combinedStyle.exportScale = 1
        combinedStyle.multiOutput = .combined
        let combinedLayout = CompositionLayout(shots: shots, style: combinedStyle)
        let combinedTarget = FrameRenderer.outputSize(for: combinedLayout, style: combinedStyle)
        let combined = FrameRenderer.render(shots: shots, style: combinedStyle, photo: nil)
        if let stats = combined.flatMap(stats) {
            let dimensionsOK = stats.width == Int(combinedTarget.width) && stats.height == Int(combinedTarget.height)
            let capped = max(stats.width, stats.height) <= Int(FrameRenderer.maxDimension)
            check("Combined 3-image export is not black",
                  stats.nonBlack > 0.9 && stats.distinctColors > 20,
                  "\(stats.width)x\(stats.height) nonBlack=\(String(format: "%.3f", stats.nonBlack)) colors=\(stats.distinctColors)")
            check("Combined 3-image export is exact and capped",
                  dimensionsOK && capped,
                  "\(stats.width)x\(stats.height) target=\(Int(combinedTarget.width))x\(Int(combinedTarget.height)) cap=\(Int(FrameRenderer.maxDimension))")
            if let combined { write(combined, name: "SelfTest-Combined.png") }
        } else {
            check("Combined 3-image export is not black", false, "render returned nil")
            check("Combined 3-image export is exact and capped", false, "render returned nil")
        }

        // Two wide, high-resolution screenshots force the canvas past the 12000 px cap: this is
        // the exact shape that used to come out of ImageRenderer as a black PNG.
        let hugeShots = [
            Screenshot(image: testImage(CGSize(width: 5512, height: 3000), hue: 0.55)),
            Screenshot(image: testImage(CGSize(width: 5512, height: 3000), hue: 0.02)),
        ]
        var hugeStyle = FrameStyle()
        hugeStyle.canvasAspect = .automatic
        hugeStyle.exportScale = 1
        hugeStyle.multiOutput = .combined
        let hugeLayout = CompositionLayout(shots: hugeShots, style: hugeStyle)
        let hugeTarget = FrameRenderer.outputSize(for: hugeLayout, style: hugeStyle)
        let huge = FrameRenderer.render(shots: hugeShots, style: hugeStyle, photo: nil)
        if let stats = huge.flatMap(stats) {
            check("12000 px capped export is not black",
                  stats.nonBlack > 0.9 && stats.distinctColors > 20,
                  "\(stats.width)x\(stats.height) nonBlack=\(String(format: "%.3f", stats.nonBlack)) colors=\(stats.distinctColors)")
            check("12000 px capped export respects the cap",
                  max(stats.width, stats.height) == 12000
                      && stats.width == Int(hugeTarget.width) && stats.height == Int(hugeTarget.height),
                  "\(stats.width)x\(stats.height) target=\(Int(hugeTarget.width))x\(Int(hugeTarget.height))")
            if let huge { write(huge, name: "SelfTest-12000.png") }
        } else {
            check("12000 px capped export is not black", false, "render returned nil")
            check("12000 px capped export respects the cap", false, "render returned nil")
        }

        // The export actions use the async tiled compositor (it yields between tiles); check that
        // path produces the same clean bitmap as the synchronous one.
        let asyncHuge = await FrameRenderer.renderOutputsAsync(shots: hugeShots, style: hugeStyle, photo: nil).first
        if let asyncHuge, let stats = stats(asyncHuge) {
            check("Async tiled export is not black",
                  stats.nonBlack > 0.9 && stats.distinctColors > 20
                      && stats.width == Int(hugeTarget.width) && stats.height == Int(hugeTarget.height),
                  "\(stats.width)x\(stats.height) nonBlack=\(String(format: "%.3f", stats.nonBlack))")
            write(asyncHuge, name: "SelfTest-12000-Async.png")
        } else {
            check("Async tiled export is not black", false, "render returned nil")
        }

        var storeStyle = FrameStyle()
        storeStyle.canvasAspect = .appStore69
        storeStyle.multiOutput = .combined
        let storeShots = [shots[0]]
        let storeTarget = FrameRenderer.outputSize(shots: storeShots, style: storeStyle)
        let store = FrameRenderer.render(shots: storeShots, style: storeStyle, photo: nil)
        if let stats = store.flatMap(stats) {
            check("App Store 6.9\" export is 1320x2868 and not black",
                  stats.width == 1320 && stats.height == 2868 && stats.nonBlack > 0.9,
                  "\(stats.width)x\(stats.height) nonBlack=\(String(format: "%.3f", stats.nonBlack))")
            if let store { write(store, name: "SelfTest-AppStore.png") }
        } else {
            check("App Store 6.9\" export is 1320x2868 and not black", false,
                  "render returned nil target=\(Int(storeTarget.width))x\(Int(storeTarget.height))")
        }

        var separateStyle = combinedStyle
        separateStyle.multiOutput = .separate
        let separate = FrameRenderer.renderOutputs(shots: shots, style: separateStyle, photo: nil)
        let separateOK = separate.count == shots.count && separate.allSatisfy { image in
            guard let stats = stats(image) else { return false }
            return stats.nonBlack > 0.9 && max(stats.width, stats.height) <= Int(FrameRenderer.maxDimension)
        }
        check("Separate export renders every screenshot", separateOK, "\(separate.count) images")

        var transparentStyle = combinedStyle
        transparentStyle.backgroundType = .none
        let transparent = FrameRenderer.render(shots: [shots[0]], style: transparentStyle, photo: nil)
        check("Transparent export keeps an alpha channel",
              transparent?.cgImage.map { hasAlpha($0) } ?? false,
              transparent.map { "\($0.cgImage?.width ?? 0)x\($0.cgImage?.height ?? 0)" } ?? "nil")

        // MARK: iPhone Duo postures (Closed / Open / Book / Tabletop)
        let duoLandscape = PixelSize(2853, 2007), duoPortrait = PixelSize(2007, 2853)
        let landscapeIDs = FrameMatcher.matches(for: duoLandscape).exact.map(\.id)
        let portraitIDs = FrameMatcher.matches(for: duoPortrait).exact.map(\.id)
        check("Duo landscape matches Unfolded then Book, not Tabletop",
              landscapeIDs.first == "iphoneduoinner" && landscapeIDs.contains("iphoneduobook")
                  && !landscapeIDs.contains("iphoneduotabletop"),
              landscapeIDs.joined(separator: ","))
        check("Duo portrait matches Unfolded then Tabletop, not Book",
              portraitIDs.first == "iphoneduoinner" && portraitIDs.contains("iphoneduotabletop")
                  && !portraitIDs.contains("iphoneduobook"),
              portraitIDs.joined(separator: ","))
        check("Duo screenshots default to the flat frame",
              FrameMatcher.defaultChoice(for: duoLandscape).deviceID == "iphoneduoinner"
                  && FrameMatcher.defaultChoice(for: duoPortrait).deviceID == "iphoneduoinner"
                  && FrameMatcher.defaultChoice(for: PixelSize(1398, 2034)).deviceID == "iphoneduocover",
              "ok")
        check("Duo posture toggle offers the physical modes",
              DuoMode.options(forLandscape: true) == [.closed, .open, .book, .tent]
                  && DuoMode.options(forLandscape: false) == [.closed, .open, .tabletop, .tent]
                  && DuoMode.allCases.allSatisfy { DuoMode(specID: $0.specID) == $0 && DeviceCatalog.spec($0.specID) != nil },
              "ok")

        // The homography must land every source corner exactly on its quad corner.
        var worstCorner: CGFloat = 0
        for (posture, vertical) in [(FoldPosture.book, true), (.tabletop, false), (.book, false), (.tabletop, true)] {
            let g = FoldGeometry(flat: CGSize(width: vertical ? 3000 : 2100, height: vertical ? 2100 : 3000),
                                 posture: posture, verticalFold: vertical)
            for half in g.halves {
                let s = half.source.size
                let corners = [CGPoint.zero, CGPoint(x: s.width, y: 0), CGPoint(x: s.width, y: s.height), CGPoint(x: 0, y: s.height)]
                for (c, q) in zip(corners, half.quad) {
                    let p = FoldGeometry.apply(half.transform, to: c)
                    worstCorner = max(worstCorner, hypot(p.x - q.x, p.y - q.y))
                }
            }
            // Both halves meet at the hinge.
            let a = g.halves[0].quad, b = g.halves[1].quad
            let seam = vertical ? max(hypot(a[1].x - b[0].x, a[1].y - b[0].y), hypot(a[2].x - b[3].x, a[2].y - b[3].y))
                                : max(hypot(a[3].x - b[0].x, a[3].y - b[0].y), hypot(a[2].x - b[1].x, a[2].y - b[1].y))
            worstCorner = max(worstCorner, seam)
        }
        check("Fold homography maps corners exactly and halves share the hinge", worstCorner < 0.01,
              String(format: "worst %.5f px", worstCorner))

        let bookShot = { () -> Screenshot in
            var s = Screenshot(image: testImage(CGSize(width: 2853, height: 2007), hue: 0.62))
            s.frame = .device(id: "iphoneduobook", finish: "Silver"); return s
        }()
        let tableShot = { () -> Screenshot in
            var s = Screenshot(image: testImage(CGSize(width: 2007, height: 2853), hue: 0.12))
            s.frame = .device(id: "iphoneduotabletop", finish: "Deep Blue"); return s
        }()
        let outer1 = FrameResolver.outerSize(for: bookShot, style: FrameStyle())
        let scaled = FrameResolver.outerSize(FrameResolver.resolve(bookShot.frame, style: FrameStyle()),
                                             screen: bookShot.pixelSize.cgSize * 0.25)
        check("Folded frame size is linear in scale",
              abs(scaled.width - outer1.width * 0.25) < 0.01 && abs(scaled.height - outer1.height * 0.25) < 0.01,
              "\(outer1) vs \(scaled)")

        var bare = FrameStyle()
        bare.backgroundType = .none
        bare.shadowEnabled = false
        bare.uniformPadding = true
        bare.padding = 0
        bare.canvasAspect = .automatic
        bare.exportScale = 1
        if let book = FrameRenderer.render(shots: [bookShot], style: bare, photo: nil), let cg = book.cgImage {
            // Book: outer edges come toward the viewer, so the hinge is shorter than the page edges.
            let aboveHinge = alpha(cg, at: CGPoint(x: 0.5, y: 0.01))
            let hinge = alpha(cg, at: CGPoint(x: 0.5, y: 0.5))
            let leftPage = alpha(cg, at: CGPoint(x: 0.2, y: 0.5)), rightPage = alpha(cg, at: CGPoint(x: 0.8, y: 0.5))
            let pageTop = alpha(cg, at: CGPoint(x: 0.12, y: 0.04))
            let sized = cg.width == Int(outer1.width.rounded()) && cg.height == Int(outer1.height.rounded())
            check("Book export draws two angled pages",
                  aboveHinge == 0 && hinge > 200 && leftPage > 200 && rightPage > 200 && pageTop > 200 && sized
                      && (stats(book)?.distinctColors ?? 0) > 20,
                  "\(cg.width)x\(cg.height) aboveHinge=\(aboveHinge) hinge=\(hinge) pages=\(leftPage)/\(rightPage) pageTop=\(pageTop)")
            write(book, name: "SelfTest-DuoBook.png")
        } else {
            check("Book export draws two angled pages", false, "render returned nil")
        }
        if let table = FrameRenderer.render(shots: [tableShot], style: bare, photo: nil), let cg = table.cgImage {
            // Tabletop: the upright half leans back (narrower), the half on the table is widest at the front.
            let topCorner = alpha(cg, at: CGPoint(x: 0.015, y: 0.06))
            let upright = alpha(cg, at: CGPoint(x: 0.5, y: 0.3))
            let lying = alpha(cg, at: CGPoint(x: 0.5, y: 0.85))
            let frontEdge = alpha(cg, at: CGPoint(x: 0.04, y: 0.9))
            let tall = cg.height < Int(Double(cg.width) * 2853 / 2007) // the lying half is foreshortened
            check("Tabletop export stands one half up and lays the other flat",
                  topCorner == 0 && upright > 200 && lying > 200 && frontEdge > 200 && tall,
                  "\(cg.width)x\(cg.height) topCorner=\(topCorner) upright=\(upright) lying=\(lying) front=\(frontEdge)")
            write(table, name: "SelfTest-DuoTabletop.png")
        } else {
            check("Tabletop export stands one half up and lays the other flat", false, "render returned nil")
        }
        // Tent: whole screenshot on the front leg, rear leg showing beside it; either orientation.
        check("Tent matches landscape only and never becomes the default",
              landscapeIDs.contains("iphoneduotent") && !portraitIDs.contains("iphoneduotent")
                  && FrameMatcher.defaultChoice(for: duoLandscape).deviceID == "iphoneduoinner",
              "ok")
        var tentWorst: CGFloat = 0
        let tentFlat = CGSize(width: 2100, height: 3000)
        let tg = TentGeometry(flat: tentFlat)
        let flatCorners = [CGPoint.zero, CGPoint(x: tentFlat.width, y: 0),
                           CGPoint(x: tentFlat.width, y: tentFlat.height), CGPoint(x: 0, y: tentFlat.height)]
        for (c, q) in zip(flatCorners, tg.frontQuad) { let p = FoldGeometry.apply(tg.front, to: c); tentWorst = max(tentWorst, hypot(p.x - q.x, p.y - q.y)) }
        for (c, q) in zip(flatCorners, tg.rearQuad) { let p = FoldGeometry.apply(tg.rear, to: c); tentWorst = max(tentWorst, hypot(p.x - q.x, p.y - q.y)) }
        // Legs share the hinge (top edge); the rear leg's foot sticks out past the front leg.
        let hingeShared = hypot(tg.frontQuad[0].x - tg.rearQuad[0].x, tg.frontQuad[0].y - tg.rearQuad[0].y) < 0.01
            && hypot(tg.frontQuad[1].x - tg.rearQuad[1].x, tg.frontQuad[1].y - tg.rearQuad[1].y) < 0.01
        let rearShows = tg.rearQuad[3].x < tg.frontQuad.map(\.x).min()! - 1
        check("Tent geometry: exact corners, shared hinge, rear leg visible",
              tentWorst < 0.01 && hingeShared && rearShows,
              String(format: "worst %.5f hinge=%@ rearFoot=%.0f frontMin=%.0f", tentWorst, "\(hingeShared)",
                     tg.rearQuad[3].x, tg.frontQuad.map(\.x).min()!))
        // A tent leg is half the panel: the face must be wider than tall, matching the half-panel aspect.
        let tentScreen = CGSize(width: 2853, height: 2007)
        let face = TentFaceGeometry(screen: tentScreen, cornerRatio: 165.0 / 2007)
        let halfPanel = (2007.0 + 2 * 1426 * 0.045) / (1426.0 + 2 * 1426 * 0.045)
        let faceAspect = face.size.width / face.size.height
        check("Tent leg has half-panel proportions (wider than tall)",
              faceAspect > 1.3 && abs(Double(faceAspect) - halfPanel) / halfPanel < 0.03,
              String(format: "face %.3f half panel %.3f", faceAspect, halfPanel))
        var tentLand = Screenshot(image: testImage(tentScreen, hue: 0.5))
        tentLand.frame = .device(id: "iphoneduotent", finish: "Silver")
        let tentOuter = FrameResolver.outerSize(for: tentLand, style: bare)
        if let img = FrameRenderer.render(shots: [tentLand], style: bare, photo: nil), let cg = img.cgImage {
            let g = TentGeometry(flat: face.size)
            // Just inside the rear leg's foot, left of the front leg: grey body, not screen.
            let foot = g.rearQuad[3], top = g.rearQuad[0]
            let probe = CGPoint(x: foot.x + (top.x - foot.x) * 0.25 + g.outer.width * 0.03, y: foot.y + (top.y - foot.y) * 0.25)
            let px = rgba(cg, at: CGPoint(x: probe.x / g.outer.width, y: probe.y / g.outer.height))
            let grey = px.3 > 200 && abs(Int(px.0) - Int(px.1)) < 24 && abs(Int(px.1) - Int(px.2)) < 24
            let centre = rgba(cg, at: CGPoint(x: 0.55, y: 0.45))
            let sized = cg.width == Int(tentOuter.width.rounded()) && cg.height == Int(tentOuter.height.rounded())
            check("Tent export shows the screen and the rear leg, wider than tall",
                  grey && centre.3 > 200 && sized && cg.width > cg.height && (stats(img)?.distinctColors ?? 0) > 20,
                  "\(cg.width)x\(cg.height) rear=\(px) centre=\(centre)")
            write(img, name: "SelfTest-DuoTent.png")
        } else {
            check("Tent export shows the screen and the rear leg, wider than tall", false, "render returned nil")
        }

        // Opposite angle: a mirror of the tent (same size, rear leg on the other side), screen unmirrored.
        let left = TentGeometry(flat: face.size, facingLeft: true), right = TentGeometry(flat: face.size)
        // Mirroring swaps the corners across: TL<->TR, BR<->BL.
        let swapLR = { (q: [CGPoint]) in [q[1], q[0], q[3], q[2]] }
        let mirrored = zip(left.frontQuad + left.rearQuad, swapLR(right.frontQuad) + swapLR(right.rearQuad)).allSatisfy {
            abs($0.x - (right.outer.width - $1.x)) < 0.01 && abs($0.y - $1.y) < 0.01
        }
        // The front leg's top-left corner stays top-left (the screenshot reads normally, not mirrored).
        let readable = left.frontQuad[0].x < left.frontQuad[1].x && left.frontQuad[3].x < left.frontQuad[2].x
        let rearOnRight = left.rearQuad[2].x > left.frontQuad.map(\.x).max()! + 1
        check("Tent facing left mirrors the angle, not the screen",
              mirrored && readable && rearOnRight && left.outer == right.outer,
              "mirrored=\(mirrored) readable=\(readable) rearOnRight=\(rearOnRight)")
        var tentLeft = tentLand
        tentLeft.tentFacingLeft = true
        let leftOuter = FrameResolver.outerSize(for: tentLeft, style: bare)
        if let img = FrameRenderer.render(shots: [tentLeft], style: bare, photo: nil), let cg = img.cgImage {
            // Mirror of the earlier probe: just inside the rear leg's foot, right of the front leg.
            let foot = left.rearQuad[2], top = left.rearQuad[1]
            let probe = CGPoint(x: foot.x + (top.x - foot.x) * 0.25 - left.outer.width * 0.03, y: foot.y + (top.y - foot.y) * 0.25)
            let px = rgba(cg, at: CGPoint(x: probe.x / left.outer.width, y: probe.y / left.outer.height))
            let grey = px.3 > 200 && abs(Int(px.0) - Int(px.1)) < 24 && abs(Int(px.1) - Int(px.2)) < 24
            let sized = cg.width == Int(leftOuter.width.rounded()) && cg.height == Int(leftOuter.height.rounded())
                && leftOuter == tentOuter
            check("Tent facing left export shows the rear leg on the right", grey && sized,
                  "\(cg.width)x\(cg.height) rear=\(px)")
            write(img, name: "SelfTest-DuoTent-Left.png")
        } else {
            check("Tent facing left export shows the rear leg on the right", false, "render returned nil")
        }

        // A portrait cover shot set to Tent is turned a quarter clockwise into the landscape leg:
        // its left edge (the hinge side) runs along the tent's top.
        let coverSize = CGSize(width: 1398, height: 2034)
        let halves = UIGraphicsImageRenderer(size: coverSize, format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = true; return f }()).image { ctx in
            UIColor.red.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: coverSize.width / 2, height: coverSize.height))
            UIColor.blue.setFill(); ctx.fill(CGRect(x: coverSize.width / 2, y: 0, width: coverSize.width / 2, height: coverSize.height))
        }
        var tentPortrait = Screenshot(image: halves)
        tentPortrait.frame = .device(id: "iphoneduotent", finish: "Silver")
        var tentPortraitAsLandscape = Screenshot(image: testImage(coverSize.swapped, hue: 0.2))
        tentPortraitAsLandscape.frame = tentPortrait.frame
        let portraitOuter = FrameResolver.outerSize(for: tentPortrait, style: bare)
        if let img = FrameRenderer.render(shots: [tentPortrait], style: bare, photo: nil), let cg = img.cgImage {
            let g = TentGeometry(flat: TentFaceGeometry(screen: coverSize.swapped, cornerRatio: 165.0 / 2007).size)
            let q = g.frontQuad
            func at(_ u: CGFloat, _ v: CGFloat) -> CGPoint {
                let top = CGPoint(x: q[0].x + (q[1].x - q[0].x) * u, y: q[0].y + (q[1].y - q[0].y) * u)
                let bottom = CGPoint(x: q[3].x + (q[2].x - q[3].x) * u, y: q[3].y + (q[2].y - q[3].y) * u)
                let p = CGPoint(x: top.x + (bottom.x - top.x) * v, y: top.y + (bottom.y - top.y) * v)
                return CGPoint(x: p.x / g.outer.width, y: p.y / g.outer.height)
            }
            let upper = rgba(cg, at: at(0.5, 0.3)), lower = rgba(cg, at: at(0.5, 0.75))
            let rotated = upper.0 > 120 && upper.2 < 80 && lower.2 > 120 && lower.0 < 80
            check("Tent turns a portrait shot to lie along the leg (hinge edge on top)",
                  rotated && portraitOuter == FrameResolver.outerSize(for: tentPortraitAsLandscape, style: bare)
                      && cg.width > cg.height,
                  "\(cg.width)x\(cg.height) upper=\(upper) lower=\(lower)")
            write(img, name: "SelfTest-DuoTent-Portrait.png")
        } else {
            check("Tent turns a portrait shot to lie along the leg (hinge edge on top)", false, "render returned nil")
        }

        // Full-screen zoom: the pinch focus stays under the fingers, settling keeps edges in view,
        // and a release inside the limits doesn't move anything (no jump when letting go).
        do {
            let view = CGSize(width: 400, height: 800), content = CGSize(width: 400, height: 600), wide = CGSize(width: 400, height: 300)
            func screen(_ z: ZoomState, _ p: CGPoint) -> CGPoint {
                CGPoint(x: view.width / 2 + (p.x - view.width / 2) * z.scale + z.offset.width,
                        y: view.height / 2 + (p.y - view.height / 2) * z.scale + z.offset.height)
            }
            let focus = CGPoint(x: 90, y: 330)
            let z1 = ZoomState().zoomed(to: 2.5, about: focus, in: view)
            let p1 = screen(z1, focus)
            // A second pinch from a zoomed state, about another point, keeps that point fixed too.
            let focus2 = CGPoint(x: 300, y: 420)
            let before = CGPoint(x: (focus2.x - view.width / 2 - z1.offset.width) / z1.scale + view.width / 2,
                                 y: (focus2.y - view.height / 2 - z1.offset.height) / z1.scale + view.height / 2)
            let z2 = z1.zoomed(to: 4, about: focus2, in: view)
            let p2 = screen(z2, before)
            let anchored = hypot(p1.x - focus.x, p1.y - focus.y) < 0.001 && hypot(p2.x - focus2.x, p2.y - focus2.y) < 0.001
            let settledInside = z1.clamped(content: content, view: view, maxScale: 5) == z1
            // Content 750 tall at 2.5× in an 800 view: no vertical room, so it centres vertically.
            let tall = ZoomState(scale: 2.5, offset: CGSize(width: 900, height: -200)).clamped(content: wide, view: view, maxScale: 5)
            let edges = abs(tall.offset.width - 300) < 0.001 && tall.offset.height == 0
            let under = ZoomState(scale: 0.8, offset: CGSize(width: 40, height: 10)).clamped(content: content, view: view, maxScale: 5) == ZoomState()
            let over = ZoomState(scale: 6.5).clamped(content: content, view: view, maxScale: 5).scale == 5
            let band = ZoomState.rubberBand(0.5, maxScale: 5) > 0.5 && ZoomState.rubberBand(2, maxScale: 5) == 2
            check("Full-screen zoom anchors on the pinch and settles without jumping",
                  anchored && settledInside && edges && under && over && band,
                  "anchored=\(anchored) settled=\(settledInside) edges=\(edges) under=\(under) over=\(over) band=\(band)")
        }

        var gradientStyle = FrameStyle()
        gradientStyle.multiOutput = .combined
        var tentShot = Screenshot(image: testImage(CGSize(width: 2853, height: 2007), hue: 0.33))
        tentShot.frame = .device(id: "iphoneduotent", finish: "Light Gold")
        var tentShot2 = tentShot
        tentShot2 = Screenshot(image: testImage(CGSize(width: 2853, height: 2007), hue: 0.9))
        tentShot2.frame = .device(id: "iphoneduotent", finish: "Deep Blue")
        tentShot2.tentFacingLeft = true
        let duoSet = [tentShot, tentShot2]
        if let set = FrameRenderer.render(shots: duoSet, style: gradientStyle, photo: nil) {
            check("Duo posture set renders on a background", (stats(set)?.nonBlack ?? 0) > 0.9, "\(set.size)")
            write(set, name: "SelfTest-DuoSet.png")
        }

        let passed = checks.allSatisfy(\.pass)
        let report = Report(passed: passed, checks: checks)
        if let data = try? JSONEncoder().encode(report) {
            let folder = documentsFolder()
            try? data.write(to: folder.appendingPathComponent("RenderSelfTest.json"), options: .atomic)
        }
        print("SELFTEST \(passed ? "PASS" : "FAIL")")
        for check in checks {
            print("SELFTEST \(check.pass ? "ok" : "FAIL") \(check.name): \(check.detail)")
        }
    }

    private struct Report: Codable {
        let passed: Bool
        let checks: [Check]
    }

    // MARK: Helpers

    private static func documentsFolder() -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    private static func write(_ image: UIImage, name: String) {
        guard let data = image.pngData() else { return }
        try? data.write(to: documentsFolder().appendingPathComponent(name), options: .atomic)
    }

    private static func testImage(_ size: CGSize, hue: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let cg = context.cgContext
            let colors = [UIColor(hue: hue, saturation: 0.72, brightness: 0.95, alpha: 1).cgColor,
                          UIColor(hue: fmod(hue + 0.14, 1), saturation: 0.85, brightness: 0.55, alpha: 1).cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                cg.drawLinearGradient(gradient, start: .zero,
                                      end: CGPoint(x: size.width, y: size.height), options: [])
            }
            UIColor.white.withAlphaComponent(0.88).setFill()
            for i in 0..<4 {
                let row = CGRect(x: size.width * 0.08,
                                 y: size.height * (0.10 + CGFloat(i) * 0.16),
                                 width: size.width * 0.84, height: size.height * 0.11)
                UIBezierPath(roundedRect: row, cornerRadius: size.width * 0.02).fill()
            }
            ("ShotMat" as NSString).draw(at: CGPoint(x: size.width * 0.08, y: size.height * 0.80),
                                        withAttributes: [
                                            .font: UIFont.systemFont(ofSize: min(size.width, size.height) * 0.07,
                                                                     weight: .heavy),
                                            .foregroundColor: UIColor.white,
                                        ])
        }
    }

    /// Downsamples the image and measures its ink so a black render cannot pass.
    private static func stats(_ image: UIImage) -> Stats? {
        guard let cgImage = image.cgImage else { return nil }
        let width = 64, height = 64
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(data: &pixels, width: width, height: height,
                                      bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .low
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        var nonBlack = 0
        var colors = Set<UInt32>()
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let r = pixels[i], g = pixels[i + 1], b = pixels[i + 2], a = pixels[i + 3]
            if a > 0 && Int(r) + Int(g) + Int(b) > 12 { nonBlack += 1 }
            colors.insert(UInt32(r) << 24 | UInt32(g) << 16 | UInt32(b) << 8 | UInt32(a))
        }
        return Stats(width: cgImage.width, height: cgImage.height,
                     nonBlack: Double(nonBlack) / Double(width * height),
                     distinctColors: colors.count)
    }

    /// Alpha of the pixel at a unit-space point.
    private static func alpha(_ image: CGImage, at unit: CGPoint) -> UInt8 { rgba(image, at: unit).3 }

    /// Premultiplied RGBA of the pixel at a unit-space point.
    private static func rgba(_ image: CGImage, at unit: CGPoint) -> (UInt8, UInt8, UInt8, UInt8) {
        let x = min(max(Int(unit.x * CGFloat(image.width)), 0), image.width - 1)
        let y = min(max(Int(unit.y * CGFloat(image.height)), 0), image.height - 1)
        guard let pixel = image.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)) else { return (0, 0, 0, 0) }
        var data = [UInt8](repeating: 0, count: 4)
        guard let context = CGContext(data: &data, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return (0, 0, 0, 0) }
        context.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return (data[0], data[1], data[2], data[3])
    }

    private static func hasAlpha(_ image: CGImage) -> Bool {
        switch image.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: false
        default: true
        }
    }
}
#endif

#endif
