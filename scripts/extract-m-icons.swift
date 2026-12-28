import AppKit
import CoreGraphics
import Foundation

let brainDir = URL(fileURLWithPath: "/Users/gexiaowei/.t3/userdata/providers/antigravity/ac0a3dfd6dddb20962cecff6ee5fe65e19d3923be20e52c5ab52ff877f7e4c32/antigravity-acp/brain/bfe9376b-9dbe-43de-abb3-8ad7c35e95b6")
let outDir = URL(fileURLWithPath: "/Users/gexiaowei/Documents/work/chaibai/maki-duo/assets/logos")
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

let targets: [(src: String, dst: String)] = [
    ("nb_slate_m_icon_1798377623175.jpg", "m-glass-tile-1024.png"),
    ("slate_liquid_glass_m_icon_1798377620969.jpg", "m-liquid-ribbon-1024.png"),
]

func appleSquirclePath(in rect: CGRect, exponent n: Double = 4.35) -> CGPath {
    let path = CGMutablePath()
    let cx = rect.midX, cy = rect.midY
    let a = rect.width / 2.0, b = rect.height / 2.0
    let steps = 360
    for i in 0...steps {
        let t = Double(i) / Double(steps) * 2.0 * Double.pi
        let ct = cos(t), st = sin(t)
        let x = Double(cx) + Double(a) * (ct >= 0 ? 1 : -1) * pow(abs(ct), 2.0 / n)
        let y = Double(cy) + Double(b) * (st >= 0 ? 1 : -1) * pow(abs(st), 2.0 / n)
        if i == 0 { path.move(to: CGPoint(x: x, y: y)) }
        else { path.addLine(to: CGPoint(x: x, y: y)) }
    }
    path.closeSubpath()
    return path
}

/// Precisely detects the dark titanium squircle body (ignoring soft outer white drop shadow!)
func detectDarkSquircleRect(cgImage: CGImage) -> CGRect {
    let w = cgImage.width, h = cgImage.height
    var raw = [UInt8](repeating: 0, count: w * h * 4)
    let cs = CGColorSpaceCreateDeviceRGB()
    let ctx = CGContext(
        data: &raw, width: w, height: h,
        bitsPerComponent: 8, bytesPerRow: w * 4, space: cs,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))

    func rgbSum(_ x: Int, _ y: Int) -> Int {
        let idx = (y * w + x) * 4
        return Int(raw[idx]) + Int(raw[idx + 1]) + Int(raw[idx + 2])
    }

    let midX = w / 2, midY = h / 2
    // Dark titanium rim has rgbSum < 420 (whereas outer shadow on white is > 550)
    var left = 160, right = w - 160, top = 160, bottom = h - 160
    for x in 10..<midX {
        if rgbSum(x, midY) < 420 { left = x; break }
    }
    for x in stride(from: w - 10, through: midX, by: -1) {
        if rgbSum(x, midY) < 420 { right = x; break }
    }
    for y in 10..<midY {
        if rgbSum(midX, y) < 420 { top = y; break }
    }
    for y in stride(from: h - 10, through: midY, by: -1) {
        if rgbSum(midX, y) < 420 { bottom = y; break }
    }

    // Inset by 3px so zero anti-aliased white background pixels leak inside the squircle mask
    let inset = 3
    return CGRect(
        x: left + inset,
        y: top + inset,
        width: (right - left) - inset * 2,
        height: (bottom - top) - inset * 2
    )
}

for item in targets {
    let srcURL = brainDir.appendingPathComponent(item.src)
    guard let nsImg = NSImage(contentsOf: srcURL),
          let cgImg = nsImg.cgImage(forProposedRect: nil, context: nil, hints: nil) else { continue }

    let cropRect = detectDarkSquircleRect(cgImage: cgImg)
    print("\(item.src) -> exact dark squircle rect: \(cropRect)")
    guard let cropped = cgImg.cropping(to: cropRect) else { continue }

    let outSize = 1024
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: outSize, pixelsHigh: outSize,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!

    NSGraphicsContext.saveGraphicsState()
    let nsCtx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = nsCtx
    let cg = nsCtx.cgContext

    let targetRect = CGRect(x: 100, y: 100, width: 824, height: 824)
    let squircle = appleSquirclePath(in: targetRect, exponent: 4.35)

    // True macOS drop shadow on transparent alpha background
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -22), blur: 38, color: NSColor(calibratedWhite: 0, alpha: 0.34).cgColor)
    cg.addPath(squircle)
    cg.setFillColor(NSColor(calibratedRed: 0.16, green: 0.19, blue: 0.24, alpha: 1.0).cgColor)
    cg.fillPath()
    cg.restoreGState()

    // Clip to superellipse and draw cropped dark titanium artwork
    cg.saveGState()
    cg.addPath(squircle)
    cg.clip()
    cg.interpolationQuality = .high
    cg.draw(cropped, in: targetRect)

    // Subtle brushed titanium inner specular rim
    cg.addPath(squircle)
    cg.setLineWidth(5)
    cg.setStrokeColor(NSColor(calibratedWhite: 1.0, alpha: 0.22).cgColor)
    cg.strokePath()
    cg.restoreGState()

    NSGraphicsContext.restoreGraphicsState()

    if let png = rep.representation(using: .png, properties: [:]) {
        let dstURL = outDir.appendingPathComponent(item.dst)
        try png.write(to: dstURL)
        print("Saved \(dstURL.path)")
    }
}
