import CoreGraphics

// All geometry is linear in the screen size, so geometry(screen * s) == geometry(screen) * s.
// Layout uses scale 1 (pixels); views use the same structs at their render scale.

struct PhoneGeometry {
    static let modernBezelRatio: CGFloat = 0.045

    let body: CGRect
    let screenRect: CGRect
    let bodyCorner: CGFloat
    let screenCorner: CGFloat
    /// Leading-side (hinge) corners; equal to the normal corners for non-foldables.
    let bodyHingeCorner: CGFloat
    let screenHingeCorner: CGFloat
    let rim: CGFloat
    let buttonOut: CGFloat
    let outer: CGSize
    let classic: Bool

    init(screen: CGSize, cutout: Cutout, cornerRatio: Double, hingeCornerRatio: Double? = nil) {
        let w = screen.width
        buttonOut = w * 0.011
        classic = cutout == .homeButton
        if classic {
            let side = w * 0.075, cap = w * 0.30
            body = CGRect(x: buttonOut, y: 0, width: w + 2 * side, height: screen.height + 2 * cap)
            screenRect = CGRect(x: buttonOut + side, y: cap, width: w, height: screen.height)
            bodyCorner = w * 0.17
            screenCorner = 0
            rim = w * 0.012
        } else {
            let b = w * Self.modernBezelRatio
            body = CGRect(x: buttonOut, y: 0, width: w + 2 * b, height: screen.height + 2 * b)
            screenRect = CGRect(x: buttonOut + b, y: b, width: w, height: screen.height)
            screenCorner = w * cornerRatio
            bodyCorner = screenCorner + b
            rim = w * 0.014
        }
        if let hinge = hingeCornerRatio {
            screenHingeCorner = w * hinge
            bodyHingeCorner = screenHingeCorner + (bodyCorner - screenCorner) * 0.6
        } else {
            screenHingeCorner = screenCorner
            bodyHingeCorner = bodyCorner
        }
        outer = CGSize(width: body.width + 2 * buttonOut, height: body.height)
    }

    func buttons(action: Bool, cameraControl: Bool) -> [CGRect] {
        let h = body.height, t = buttonOut * 1.7
        let leftX = body.minX - buttonOut, rightX = body.maxX - buttonOut * 0.7
        func r(_ x: CGFloat, _ y: Double, _ len: Double) -> CGRect {
            CGRect(x: x, y: body.minY + h * y, width: t, height: h * len)
        }
        if classic {
            return [r(leftX, 0.155, 0.03), r(leftX, 0.215, 0.055), r(leftX, 0.29, 0.055), r(rightX, 0.215, 0.07)]
        }
        var result = [r(leftX, 0.185, action ? 0.04 : 0.028), r(leftX, 0.25, 0.062), r(leftX, 0.33, 0.062), r(rightX, 0.27, 0.095)]
        if cameraControl { result.append(r(rightX, 0.57, 0.05)) }
        return result
    }
}

struct TabletGeometry {
    let body: CGRect
    let screenRect: CGRect
    let bodyCorner: CGFloat
    let screenCorner: CGFloat
    let rim: CGFloat
    let buttonOut: CGFloat
    let outer: CGSize
    let camera: CGRect

    init(screen: CGSize, cornerRatio: Double, cameraOnLongEdge: Bool) {
        let w = screen.width
        let b = w * 0.05
        buttonOut = w * 0.007
        body = CGRect(x: buttonOut, y: buttonOut, width: w + 2 * b, height: screen.height + 2 * b)
        screenRect = CGRect(x: body.minX + b, y: body.minY + b, width: w, height: screen.height)
        screenCorner = w * cornerRatio
        bodyCorner = screenCorner + b
        rim = w * 0.008
        outer = CGSize(width: body.width + 2 * buttonOut, height: body.height + 2 * buttonOut)
        let d = b * 0.22
        camera = cameraOnLongEdge
            ? CGRect(x: body.maxX - b / 2 - d / 2, y: screenRect.midY - d / 2, width: d, height: d)
            : CGRect(x: screenRect.midX - d / 2, y: body.minY + b / 2 - d / 2, width: d, height: d)
    }

    var buttons: [CGRect] {
        let t = buttonOut * 1.7
        return [
            CGRect(x: body.maxX - body.width * 0.22, y: body.minY - buttonOut, width: body.width * 0.09, height: t),
            CGRect(x: body.maxX - buttonOut * 0.7, y: body.minY + body.height * 0.07, width: t, height: body.height * 0.05),
            CGRect(x: body.maxX - buttonOut * 0.7, y: body.minY + body.height * 0.13, width: t, height: body.height * 0.05),
        ]
    }
}

struct LaptopGeometry {
    let lid: CGRect
    let screenRect: CGRect
    let lidCorner: CGFloat
    let rim: CGFloat
    let base: CGRect
    let notch: CGRect?
    let outer: CGSize

    init(screen: CGSize, hasNotch: Bool) {
        let w = screen.width
        let side = w * 0.014, top = w * 0.024, bottom = w * 0.024
        let lidW = screen.width + 2 * side
        let baseW = lidW * 1.14, baseH = w * 0.028
        lid = CGRect(x: (baseW - lidW) / 2, y: 0, width: lidW, height: screen.height + top + bottom)
        screenRect = CGRect(x: lid.minX + side, y: top, width: screen.width, height: screen.height)
        lidCorner = w * 0.024
        rim = w * 0.0035
        base = CGRect(x: 0, y: lid.maxY, width: baseW, height: baseH)
        notch = hasNotch
            ? CGRect(x: screenRect.midX - w * 0.034, y: screenRect.minY - 0.5, width: w * 0.068, height: w * 0.0115)
            : nil
        outer = CGSize(width: baseW, height: base.maxY)
    }
}

struct WatchGeometry {
    let caseRect: CGRect
    let screenRect: CGRect
    let caseCorner: CGFloat
    let screenCorner: CGFloat
    let bezel: CGFloat
    let topBand: CGRect
    let bottomBand: CGRect
    let crown: CGRect
    let sideButton: CGRect
    let actionButton: CGRect?
    let outer: CGSize

    init(screen: CGSize, cornerRatio: Double, ultra: Bool) {
        let w = screen.width, h = screen.height
        let bezelW = w * 0.09, rimW = ultra ? w * 0.085 : w * 0.055
        bezel = bezelW
        let caseW = w + 2 * (bezelW + rimW), caseH = h + 2 * (bezelW + rimW)
        let crownW = w * 0.08
        let bandLen = h * 0.45
        caseRect = CGRect(x: crownW, y: bandLen, width: caseW, height: caseH)
        screenRect = CGRect(x: caseRect.minX + bezelW + rimW, y: caseRect.minY + bezelW + rimW, width: w, height: h)
        screenCorner = w * cornerRatio
        caseCorner = ultra ? screenCorner + bezelW + rimW * 0.4 : screenCorner + bezelW + rimW
        let bandW = caseW * (ultra ? 0.78 : 0.74)
        let overlap = caseH * 0.3
        topBand = CGRect(x: caseRect.midX - bandW / 2, y: 0, width: bandW, height: bandLen + overlap)
        bottomBand = CGRect(x: caseRect.midX - bandW / 2, y: caseRect.maxY - overlap, width: bandW, height: bandLen + overlap)
        crown = CGRect(x: caseRect.maxX - crownW * 0.3, y: caseRect.minY + caseH * 0.22, width: crownW * 1.25, height: caseH * 0.2)
        sideButton = CGRect(x: caseRect.maxX - crownW * 0.4, y: caseRect.minY + caseH * 0.52, width: crownW * 0.75, height: caseH * 0.24)
        actionButton = ultra
            ? CGRect(x: caseRect.minX - crownW * 0.55, y: caseRect.minY + caseH * 0.26, width: crownW * 0.85, height: caseH * 0.2)
            : nil
        outer = CGSize(width: caseW + 2 * crownW, height: caseH + 2 * bandLen)
    }
}

struct BrowserGeometry {
    let bar: CGFloat
    let corner: CGFloat
    let screenRect: CGRect
    let outer: CGSize

    init(screen: CGSize) {
        bar = screen.width * (screen.width > screen.height ? 0.034 : 0.11)
        corner = bar * 0.4
        screenRect = CGRect(x: 0, y: bar, width: screen.width, height: screen.height)
        outer = CGSize(width: screen.width, height: screen.height + bar)
    }
}
