import AppKit
import CoreGraphics
import Foundation

let outDir = URL(fileURLWithPath: "/Users/gexiaowei/Documents/work/chaibai/maki-duo/assets/logos")

func rgba(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1.0) -> CGColor {
    CGColor(colorSpace: CGColorSpaceCreateDeviceRGB(), components: [r / 255.0, g / 255.0, b / 255.0, a])!
}

func appleSquirclePath(in rect: CGRect, n: Double = 4.45) -> CGPath {
    let path = CGMutablePath()
    let cx = rect.midX, cy = rect.midY
    let a = rect.width / 2.0, b = rect.height / 2.0
    for i in 0...360 {
        let t = Double(i) / 360.0 * 2.0 * Double.pi
        let ct = cos(t), st = sin(t)
        let x = Double(cx) + Double(a) * (ct >= 0 ? 1 : -1) * pow(abs(ct), 2.0 / n)
        let y = Double(cy) + Double(b) * (st >= 0 ? 1 : -1) * pow(abs(st), 2.0 / n)
        if i == 0 { path.move(to: CGPoint(x: x, y: y)) }
        else { path.addLine(to: CGPoint(x: x, y: y)) }
    }
    path.closeSubpath()
    return path
}

func capsulePath(from p1: CGPoint, to p2: CGPoint, width: CGFloat) -> CGPath {
    let dx = p2.x - p1.x, dy = p2.y - p1.y
    let len = hypot(dx, dy), angle = atan2(dy, dx), r = width / 2.0
    let localRect = CGRect(x: -r, y: -r, width: len + width, height: width)
    var transform = CGAffineTransform(translationX: p1.x, y: p1.y).rotated(by: angle)
    return CGPath(roundedRect: localRect, cornerWidth: r, cornerHeight: r, transform: &transform)
}

func renderMasterIcon(filename: String, isDarkTile: Bool) throws {
    let size = 1024
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!

    NSGraphicsContext.saveGraphicsState()
    let nsCtx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = nsCtx
    let cg = nsCtx.cgContext
    cg.translateBy(x: 0, y: CGFloat(size))
    cg.scaleBy(x: 1, y: -1)

    let tileRect = CGRect(x: 100, y: 100, width: 824, height: 824)
    let squircle = appleSquirclePath(in: tileRect)
    let cs = CGColorSpaceCreateDeviceRGB()

    // 1. Clean macOS HIG ambient drop shadow
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: 22), blur: 40, color: rgba(10, 16, 30, isDarkTile ? 0.38 : 0.23))
    cg.addPath(squircle)
    cg.setFillColor(isDarkTile ? rgba(24, 28, 38, 1) : rgba(255, 255, 255, 1))
    cg.fillPath()
    cg.restoreGState()

    cg.saveGState()
    cg.addPath(squircle)
    cg.clip()

    // 2. Studio Ceramic White OR Apple Dark Mode Graphite Surface
    let bgColors: [CGColor] = isDarkTile
        ? [rgba(36, 40, 52), rgba(24, 27, 36), rgba(17, 19, 27)]
        : [rgba(255, 255, 255), rgba(247, 249, 253), rgba(236, 241, 250)]
    if let bg = CGGradient(colorsSpace: cs, colors: bgColors as CFArray, locations: [0.0, 0.55, 1.0]) {
        cg.drawLinearGradient(bg, start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924), options: [])
    }

    // Subtle soft ambient aura behind center mark
    if let aura = CGGradient(
        colorsSpace: cs,
        colors: [rgba(36, 168, 250, isDarkTile ? 0.14 : 0.08), rgba(36, 168, 250, 0.0)] as CFArray,
        locations: [0.0, 1.0]
    ) {
        cg.drawRadialGradient(aura, startCenter: CGPoint(x: 520, y: 512), startRadius: 0, endCenter: CGPoint(x: 520, y: 512), endRadius: 340, options: [])
    }

    // Optically balanced `//\` geometry (dead-center 512.0, parallel twin `/` + `/`, symmetric `\`)
    let w: CGFloat = 134
    let yBot: CGFloat = 660
    let yTop: CGFloat = 364

    let s1Bot = CGPoint(x: 262, y: yBot)
    let s1Top = CGPoint(x: 390, y: yTop)

    let s2Bot = CGPoint(x: 492, y: yBot)
    let s2Top = CGPoint(x: 620, y: yTop)

    let s3Bot = CGPoint(x: 762, y: yBot)

    let path1 = capsulePath(from: s1Bot, to: s1Top, width: w)
    let path2 = capsulePath(from: s2Bot, to: s2Top, width: w)
    let path3 = capsulePath(from: s2Top, to: s3Bot, width: w)

    func fillSilkyGlassPill(_ path: CGPath, topPt: CGPoint, botPt: CGPoint, cTop: CGColor, cMid: CGColor, cBot: CGColor, shadowCol: CGColor) {
        cg.saveGState()
        cg.setShadow(offset: CGSize(width: 0, height: 18), blur: 32, color: shadowCol)
        cg.addPath(path)
        cg.setFillColor(cMid)
        cg.fillPath()
        cg.restoreGState()

        cg.saveGState()
        cg.addPath(path)
        cg.clip()
        if let grad = CGGradient(colorsSpace: cs, colors: [cTop, cMid, cBot] as CFArray, locations: [0.0, 0.52, 1.0]) {
            cg.drawLinearGradient(grad, start: topPt, end: botPt, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        // Seamless radial top-cap studio gloss (zero hard seam!)
        if let gloss = CGGradient(colorsSpace: cs, colors: [rgba(255, 255, 255, 0.32), rgba(255, 255, 255, 0.0)] as CFArray, locations: [0.0, 1.0]) {
            cg.drawRadialGradient(
                gloss,
                startCenter: CGPoint(x: topPt.x - 18, y: topPt.y - 18), startRadius: 0,
                endCenter: CGPoint(x: topPt.x - 10, y: topPt.y + 10), endRadius: 155,
                options: []
            )
        }
        // Delicate translucent specular glass rim
        cg.addPath(path)
        cg.setLineWidth(3.5)
        cg.setStrokeColor(rgba(255, 255, 255, isDarkTile ? 0.36 : 0.48))
        cg.strokePath()
        cg.restoreGState()
    }

    // 1. Left `/` (Apple Indigo -> Royal Violet)
    fillSilkyGlassPill(
        path1, topPt: s1Top, botPt: s1Bot,
        cTop: rgba(134, 114, 255, 0.96),
        cMid: rgba(96, 82, 240, 0.96),
        cBot: rgba(74, 60, 214, 0.98),
        shadowCol: rgba(88, 72, 228, isDarkTile ? 0.38 : 0.25)
    )

    // 3. Right `\` (Mint Aqua -> Emerald Teal)
    fillSilkyGlassPill(
        path3, topPt: s2Top, botPt: s3Bot,
        cTop: rgba(42, 228, 204, 0.94),
        cMid: rgba(10, 202, 184, 0.95),
        cBot: rgba(0, 168, 158, 0.98),
        shadowCol: rgba(8, 190, 176, isDarkTile ? 0.36 : 0.23)
    )

    // 2. Middle `/` (Sky Cyan -> Apple Azure Blue)
    fillSilkyGlassPill(
        path2, topPt: s2Top, botPt: s2Bot,
        cTop: rgba(66, 210, 252, 0.88),
        cMid: rgba(20, 150, 252, 0.91),
        cBot: rgba(0, 106, 238, 0.97),
        shadowCol: rgba(14, 136, 246, isDarkTile ? 0.38 : 0.24)
    )

    // Optical Refractive Overlap Lens (`path2 ∩ path3`)
    cg.saveGState()
    cg.addPath(path2)
    cg.clip()
    cg.addPath(path3)
    cg.clip()

    if let lensGrad = CGGradient(
        colorsSpace: cs,
        colors: [rgba(14, 152, 216, 0.56), rgba(4, 120, 188, 0.72)] as CFArray,
        locations: [0.0, 1.0]
    ) {
        cg.drawLinearGradient(lensGrad, start: CGPoint(x: s2Top.x, y: s2Top.y - 60), end: CGPoint(x: s2Top.x + 36, y: s2Top.y + 92), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
    cg.addPath(path3)
    cg.setLineWidth(2.8)
    cg.setStrokeColor(rgba(190, 250, 255, 0.42))
    cg.strokePath()
    cg.restoreGState()

    // Outer Squircle Bevel
    cg.addPath(squircle)
    cg.setLineWidth(4.5)
    cg.setStrokeColor(isDarkTile ? rgba(255, 255, 255, 0.18) : rgba(196, 205, 218, 0.65))
    cg.strokePath()

    cg.restoreGState()
    NSGraphicsContext.restoreGraphicsState()

    let png = rep.representation(using: .png, properties: [:])!
    let outURL = outDir.appendingPathComponent(filename)
    try png.write(to: outURL)
    print("Saved \(outURL.path)")
}

try renderMasterIcon(filename: "optical-m-1024.png", isDarkTile: false)
try renderMasterIcon(filename: "optical-m-dark-1024.png", isDarkTile: true)
