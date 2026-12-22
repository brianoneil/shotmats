import SwiftUI

/// Perspective layout of a half-open foldable (iPhone Duo Book / Tabletop).
///
/// The flat framed device is split at its fold into two halves; each half is rotated about the
/// hinge in 3D and projected with a simple pinhole camera. Because a rotated plane seen in
/// perspective is exactly a homography, each half is drawn as the flat pixels pushed through one
/// `ProjectionTransform`. Every length scales with the flat size, so the geometry stays linear in
/// the render scale like the other frame geometries (`geometry(size * s) == geometry(size) * s`).
struct FoldGeometry {
    struct Half {
        /// The half's rect inside the flat frame.
        let source: CGRect
        /// Where the source corners land: top-left, top-right, bottom-right, bottom-left.
        let quad: [CGPoint]
        /// Maps the half's local coordinates (origin at its top-left) onto `quad`.
        let transform: ProjectionTransform
        /// Shading opacity at the hinge side and at the far edge.
        let shadeAtHinge: Double
        let shadeAtEdge: Double
        /// Gradient direction for the shading, in the half's local unit space.
        let shadeFrom: UnitPoint
        let shadeTo: UnitPoint
        /// Visible body thickness drawn under this half (0 for none), in render units.
        let thickness: CGFloat
    }

    /// First half is leading (vertical fold) or top (horizontal fold).
    let halves: [Half]
    let hingeStart: CGPoint
    let hingeEnd: CGPoint
    let outer: CGSize
    let verticalFold: Bool

    /// - Parameters:
    ///   - flat: outer size of the flat frame as displayed (landscape for landscape shots).
    ///   - posture: `.book` angles both halves toward the viewer; `.tabletop` stands the first
    ///     half up (leaning back slightly) and lays the second half down on the table.
    ///   - verticalFold: the fold runs top-to-bottom (landscape Duo shots) or side-to-side (portrait).
    init(flat: CGSize, posture: FoldPosture, verticalFold: Bool) {
        self.verticalFold = verticalFold
        // Canonical space: the fold is the vertical line a = 0, `along` runs across it.
        let along = verticalFold ? flat.width : flat.height
        let across = verticalFold ? flat.height : flat.width
        let half = along / 2
        let camera = 2.6 * max(flat.width, flat.height)
        let angles: (Double, Double)
        switch posture {
        case .tabletop: angles = (-10, 62)
        default: angles = (30, 30)
        }
        let thickness = 0.016 * min(flat.width, flat.height)

        /// Canonical (along, across) for a point `u` from the hinge on side `sign`, `t` from the centre line.
        func project(u: CGFloat, t: CGFloat, sign: CGFloat, degrees: Double) -> CGPoint {
            let theta = degrees * .pi / 180
            let z = u * CGFloat(sin(theta))
            let p = camera / (camera - z)
            let a = sign * u * CGFloat(cos(theta)) * p
            let c = t * p
            return verticalFold ? CGPoint(x: a, y: c) : CGPoint(x: c, y: a)
        }

        // Each half's local rect corners (TL, TR, BR, BL) as (u from hinge, t from centre).
        struct Raw { var source: CGRect; var quad: [CGPoint]; var sign: CGFloat; var degrees: Double }
        var raws: [Raw] = []
        for (index, sign) in [CGFloat(-1), 1].enumerated() {
            let degrees = index == 0 ? angles.0 : angles.1
            let source: CGRect
            if verticalFold {
                source = CGRect(x: index == 0 ? 0 : half, y: 0, width: half, height: across)
            } else {
                source = CGRect(x: 0, y: index == 0 ? 0 : half, width: across, height: half)
            }
            let local = [CGPoint(x: 0, y: 0), CGPoint(x: source.width, y: 0),
                         CGPoint(x: source.width, y: source.height), CGPoint(x: 0, y: source.height)]
            let quad = local.map { pt -> CGPoint in
                // Local along-coordinate and across-coordinate of this corner.
                let l = verticalFold ? pt.x : pt.y
                let m = verticalFold ? pt.y : pt.x
                let u = index == 0 ? half - l : l
                return project(u: u, t: m - across / 2, sign: sign, degrees: degrees)
            }
            raws.append(Raw(source: source, quad: quad, sign: sign, degrees: degrees))
        }

        // Thickness shows under the halves that come toward the viewer and face up.
        let thicknesses: [CGFloat] = posture == .tabletop ? [0, thickness] : [thickness * 0.7, thickness * 0.7]
        // Translate everything so the bounding box starts at the origin.
        var points = raws.flatMap(\.quad)
        for (raw, t) in zip(raws, thicknesses) where t > 0 {
            points += raw.quad.map { CGPoint(x: $0.x, y: $0.y + t) }
        }
        let minX = points.map(\.x).min() ?? 0, maxX = points.map(\.x).max() ?? 0
        let minY = points.map(\.y).min() ?? 0, maxY = points.map(\.y).max() ?? 0
        let shift = { (p: CGPoint) in CGPoint(x: p.x - minX, y: p.y - minY) }
        outer = CGSize(width: maxX - minX, height: maxY - minY)
        hingeStart = shift(project(u: 0, t: -across / 2, sign: 1, degrees: 0))
        hingeEnd = shift(project(u: 0, t: across / 2, sign: 1, degrees: 0))

        halves = raws.enumerated().map { index, raw in
            let quad = raw.quad.map(shift)
            let hinge: UnitPoint, edge: UnitPoint
            if verticalFold {
                hinge = index == 0 ? .trailing : .leading
                edge = index == 0 ? .leading : .trailing
            } else {
                hinge = index == 0 ? .bottom : .top
                edge = index == 0 ? .top : .bottom
            }
            let shade: (Double, Double)
            switch posture {
            case .tabletop: shade = index == 0 ? (0.10, 0) : (0.26, 0.04)
            default: shade = (0.22, 0)
            }
            return Half(source: raw.source, quad: quad,
                        transform: FoldGeometry.homography(from: raw.source.size, to: quad),
                        shadeAtHinge: shade.0, shadeAtEdge: shade.1,
                        shadeFrom: hinge, shadeTo: edge, thickness: thicknesses[index])
        }
    }

    /// The projective transform taking the rect (0, 0, size) onto `quad` (TL, TR, BR, BL).
    /// Heckbert's square-to-quad mapping, pre-scaled from the rect to the unit square.
    static func homography(from size: CGSize, to quad: [CGPoint]) -> ProjectionTransform {
        let (x0, y0) = (quad[0].x, quad[0].y), (x1, y1) = (quad[1].x, quad[1].y)
        let (x2, y2) = (quad[2].x, quad[2].y), (x3, y3) = (quad[3].x, quad[3].y)
        let dx1 = x1 - x2, dx2 = x3 - x2, dx3 = x0 - x1 + x2 - x3
        let dy1 = y1 - y2, dy2 = y3 - y2, dy3 = y0 - y1 + y2 - y3
        var g: CGFloat = 0, h: CGFloat = 0
        let det = dx1 * dy2 - dx2 * dy1
        if abs(dx3) > 1e-9 || abs(dy3) > 1e-9, abs(det) > 1e-12 {
            g = (dx3 * dy2 - dx2 * dy3) / det
            h = (dx1 * dy3 - dx3 * dy1) / det
        }
        let a = x1 - x0 + g * x1, b = x3 - x0 + h * x3, c = x0
        let d = y1 - y0 + g * y1, e = y3 - y0 + h * y3, f = y0
        let w = max(size.width, 1e-9), hh = max(size.height, 1e-9)
        // SwiftUI uses row vectors: [x y 1] · M, with column 3 as the projective divisor.
        var m = ProjectionTransform()
        m.m11 = a / w; m.m12 = d / w; m.m13 = g / w
        m.m21 = b / hh; m.m22 = e / hh; m.m23 = h / hh
        m.m31 = c; m.m32 = f; m.m33 = 1
        return m
    }

    /// Applies `transform` to a point (used by tests).
    static func apply(_ m: ProjectionTransform, to p: CGPoint) -> CGPoint {
        let w = m.m13 * p.x + m.m23 * p.y + m.m33
        return CGPoint(x: (m.m11 * p.x + m.m21 * p.y + m.m31) / w,
                       y: (m.m12 * p.x + m.m22 * p.y + m.m32) / w)
    }
}

/// A half-open foldable: the flat frame cut at its fold, each half drawn in perspective.
struct FoldedFrameView<Flat: View>: View {
    let flatSize: CGSize
    let geometry: FoldGeometry
    let body_: RGBAColor
    let flat: Flat

    init(flatSize: CGSize, geometry: FoldGeometry, bodyColor: RGBAColor, @ViewBuilder flat: () -> Flat) {
        self.flatSize = flatSize
        self.geometry = geometry
        self.body_ = bodyColor
        self.flat = flat()
    }

    var body: some View {
        let spine = min(flatSize.width, flatSize.height) * 0.02
        ZStack(alignment: .topLeading) {
            // Body thickness: a darkened copy of each half, nudged down, under the screen.
            ForEach(Array(geometry.halves.enumerated()), id: \.offset) { _, half in
                if half.thickness > 0 {
                    piece(half, shaded: false)
                        .colorMultiply(body_.adjusted(-0.45).color)
                        .projectionEffect(half.transform)
                        .offset(y: half.thickness)
                }
            }
            // The hinge spine fills the hairline seam between the halves.
            // Inset from the ends so it never pokes past the body's edge at the fold.
            Path { p in
                let s = geometry.hingeStart, e = geometry.hingeEnd
                let inset = spine * 1.5 / max(hypot(e.x - s.x, e.y - s.y), 1)
                p.move(to: CGPoint(x: s.x + (e.x - s.x) * inset, y: s.y + (e.y - s.y) * inset))
                p.addLine(to: CGPoint(x: e.x - (e.x - s.x) * inset, y: e.y - (e.y - s.y) * inset))
            }
            .stroke(body_.adjusted(-0.35).color, style: StrokeStyle(lineWidth: spine, lineCap: .butt))
            ForEach(Array(geometry.halves.enumerated()), id: \.offset) { _, half in
                piece(half, shaded: true)
                    .projectionEffect(half.transform)
            }
        }
        .frame(width: geometry.outer.width, height: geometry.outer.height, alignment: .topLeading)
    }

    /// One half of the flat frame, cropped to its own origin, optionally shaded toward the hinge.
    private func piece(_ half: FoldGeometry.Half, shaded: Bool) -> some View {
        flat
            .frame(width: flatSize.width, height: flatSize.height)
            .offset(x: -half.source.minX, y: -half.source.minY)
            .frame(width: half.source.width, height: half.source.height, alignment: .topLeading)
            .clipped()
            .overlay {
                if shaded {
                    LinearGradient(colors: [.black.opacity(half.shadeAtHinge), .black.opacity(half.shadeAtEdge)],
                                   startPoint: half.shadeFrom, endPoint: half.shadeTo)
                        .blendMode(.sourceAtop)
                }
            }
            .compositingGroup()
    }
}

/// Perspective layout of a foldable standing as a tent (an upside-down V, hinge on top).
///
/// The whole flat frame is the front leg, leaning back from the hinge; the rear leg leans the
/// other way. The tent is turned (yawed) toward the camera so the rear leg shows beside the
/// front face, which is what makes the shape read as a tent. Linear in the flat size.
struct TentGeometry {
    /// Maps the flat frame (origin top-left) onto the front and rear legs.
    let front: ProjectionTransform
    let rear: ProjectionTransform
    let frontQuad: [CGPoint]
    let rearQuad: [CGPoint]
    /// Body thickness shown under the front leg's bottom edge.
    let thickness: CGFloat
    let outer: CGSize

    static let lean: Double = 24   // each leg's angle from vertical, degrees
    static let yaw: Double = 28    // turn toward the camera, degrees

    /// - Parameter facingLeft: turn the tent the other way. By default the front leg faces right
    ///   and the rear leg shows on the left; mirrored, the rear leg shows on the right. The bounding
    ///   size is identical either way, so layout never depends on it.
    init(flat: CGSize, facingLeft: Bool = false) {
        let w = flat.width, h = flat.height
        let camera = 2.6 * max(w, h)
        let lean = Self.lean * .pi / 180, yaw = (facingLeft ? -Self.yaw : Self.yaw) * .pi / 180
        let thick = 0.016 * min(w, h)
        thickness = thick

        /// A point `x` across and `d` down the leg from the hinge; `leg` +1 front, -1 rear.
        func project(_ x: CGFloat, _ d: CGFloat, leg: CGFloat) -> CGPoint {
            let X = x - w / 2
            let Y = d * CGFloat(cos(lean))
            let Z = leg * d * CGFloat(sin(lean))
            let xr = X * CGFloat(cos(yaw)) + Z * CGFloat(sin(yaw))
            let zr = -X * CGFloat(sin(yaw)) + Z * CGFloat(cos(yaw))
            let p = camera / (camera - zr)
            return CGPoint(x: xr * p, y: Y * p)
        }
        let corners = [(CGFloat(0), CGFloat(0)), (w, 0), (w, h), (0, h)]
        let rawFront = corners.map { project($0.0, $0.1, leg: 1) }
        let rawRear = corners.map { project($0.0, $0.1, leg: -1) }
        let points = rawFront + rawRear + rawFront.map { CGPoint(x: $0.x, y: $0.y + thick) }
        let minX = points.map(\.x).min() ?? 0, maxX = points.map(\.x).max() ?? 0
        let minY = points.map(\.y).min() ?? 0, maxY = points.map(\.y).max() ?? 0
        let shift = { (p: CGPoint) in CGPoint(x: p.x - minX, y: p.y - minY) }
        frontQuad = rawFront.map(shift)
        rearQuad = rawRear.map(shift)
        front = FoldGeometry.homography(from: flat, to: frontQuad)
        rear = FoldGeometry.homography(from: flat, to: rearQuad)
        outer = CGSize(width: maxX - minX, height: maxY - minY)
    }
}

/// One leg of a tent: half of the unfolded panel, cut at the fold. The fold (hinge) runs along
/// the top edge, so those corners are tight; the free bottom edge keeps the display's rounded
/// corners. No side buttons: a tent leg is half a device, not a whole phone.
/// A landscape Duo screenshot (2853×2007, 1.42:1) has the proportions of one leg (2007×1426, 1.41:1).
struct TentFaceGeometry {
    let size: CGSize
    let screenRect: CGRect
    let bezel: CGFloat
    let rim: CGFloat
    let screenCorner: CGFloat
    let screenHingeCorner: CGFloat
    let bodyCorner: CGFloat
    let bodyHingeCorner: CGFloat

    init(screen: CGSize, cornerRatio: Double) {
        let short = min(screen.width, screen.height)
        bezel = short * 0.045
        rim = short * 0.014
        size = CGSize(width: screen.width + 2 * bezel, height: screen.height + 2 * bezel)
        screenRect = CGRect(x: bezel, y: bezel, width: screen.width, height: screen.height)
        screenCorner = short * cornerRatio
        bodyCorner = screenCorner + bezel
        screenHingeCorner = short * 0.012
        bodyHingeCorner = screenHingeCorner + bezel * 0.6
    }

    /// Body outline with tight top (hinge) corners and rounded bottom corners, inset by `inset`.
    func outline(inset: CGFloat = 0) -> UnevenRoundedRectangle {
        let top = max(bodyHingeCorner - inset, 0), bottom = max(bodyCorner - inset, 0)
        return UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: bottom,
                                      bottomTrailingRadius: bottom, topTrailingRadius: top, style: .continuous)
    }

    var screenShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: screenHingeCorner, bottomLeadingRadius: screenCorner,
                               bottomTrailingRadius: screenCorner, topTrailingRadius: screenHingeCorner, style: .continuous)
    }
}

/// A foldable standing as a tent: the screenshot on the front leg, the device's back on the rear leg.
struct TentFrameView: View {
    let screen: CGSize
    let params: PhoneParams
    let image: UIImage
    var facingLeft = false
    /// A portrait screenshot turned a quarter clockwise so its hinge edge (the left in portrait)
    /// runs along the tent's top.
    var rotateImage = false

    var body: some View {
        let face = TentFaceGeometry(screen: screen, cornerRatio: params.cornerRatio)
        let geometry = TentGeometry(flat: face.size, facingLeft: facingLeft)
        let c = params.finish.body
        ZStack(alignment: .topLeading) {
            // Rear leg: the inside of the V, i.e. the device's back, in shadow.
            face.outline()
                .fill(LinearGradient(colors: [c.adjusted(-0.2).color, c.adjusted(-0.5).color], startPoint: .top, endPoint: .bottom))
                .frame(width: face.size.width, height: face.size.height)
                .projectionEffect(geometry.rear)
            // Thickness along the front leg's bottom edge.
            face.outline()
                .fill(c.adjusted(-0.45).color)
                .frame(width: face.size.width, height: face.size.height)
                .projectionEffect(geometry.front)
                .offset(y: geometry.thickness)
            // Front leg: the screenshot, slightly shaded under the hinge.
            frontFace(face, body: c)
                .overlay {
                    LinearGradient(colors: [.black.opacity(0.16), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.35))
                        .blendMode(.sourceAtop)
                }
                .compositingGroup()
                .projectionEffect(geometry.front)
        }
        .frame(width: geometry.outer.width, height: geometry.outer.height, alignment: .topLeading)
    }

    private func frontFace(_ face: TentFaceGeometry, body c: RGBAColor) -> some View {
        ZStack(alignment: .topLeading) {
            face.outline()
                .fill(LinearGradient(colors: [c.adjusted(0.22).color, c.color, c.adjusted(-0.16).color, c.adjusted(0.08).color],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: face.size.width, height: face.size.height)
            face.outline(inset: face.rim)
                .fill((params.finish.face ?? RGBAColor(hex: 0x050505)).color)
                .place(CGRect(origin: .zero, size: face.size).insetBy(dx: face.rim, dy: face.rim))
            ScreenContent(image: image, size: face.screenRect.size, rotate: rotateImage)
                .clipShape(face.screenShape)
                .place(face.screenRect)
            face.outline()
                .strokeBorder(Color.white.opacity(0.25), lineWidth: max(face.rim * 0.22, 0.3))
                .frame(width: face.size.width, height: face.size.height)
        }
        .frame(width: face.size.width, height: face.size.height, alignment: .topLeading)
    }
}
