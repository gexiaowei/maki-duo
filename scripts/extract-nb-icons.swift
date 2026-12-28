import AppKit
import CoreGraphics
import Foundation

let brainDir = URL(fileURLWithPath: "/Users/gexiaowei/.t3/userdata/providers/antigravity/ac0a3dfd6dddb20962cecff6ee5fe65e19d3923be20e52c5ab52ff877f7e4c32/antigravity-acp/brain/bfe9376b-9dbe-43de-abb3-8ad7c35e95b6")
let outDir = URL(fileURLWithPath: "/Users/gexiaowei/Documents/work/chaibai/maki-duo/assets/logos")
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

let items: [(src: String, dst: String)] = [
    ("nb_folio_1798377329236.jpg", "folio-1024.png"),
    ("nb_duet_1798377342870.jpg", "duet-1024.png"),
    ("nb_quill_1798377329533.jpg", "quill-1024.png"),
    ("nb_slate_1798377337987.jpg", "slate-1024.png"),
]

// Remove older drafts
for old in ["blueprint-1024.png", "verse-1024.png"] {
    try? FileManager.default.removeItem(at: outDir.appendingPathComponent(old))
}

func appleSquirclePath(in rect: CGRect) -> CGPath {
    let path = CGMutablePath()
    let cx = rect.midX, cy = rect.midY
    let a = rect.width / 2.0, b = rect.height / 2.0
    let n: Double = 4.65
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

/// Detects the tile rect inside the white studio background JPEG by scanning gradient transitions along center axes
func detectTileRect(cgImage: CGImage) -> CGRect {
    let w = cgImage.width, h = cgImage.height
    var raw = [UInt8](repeating: 0, count: w * h * 4)
    let cs = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: &raw, width: w, height: h,
        bitsPerComponent: 8, bytesPerRow: w * 4, space: cs,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        return CGRect(x: Double(w) * 0.16, y: Double(h) * 0.16, width: Double(w) * 0.68, height: Double(h) * 0.68)
    }
    ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))

    func diffFromWhite(_ x: Int, _ y: Int) -> Int {
        let idx = (y * w + x) * 4
        let r = Int(raw[idx]), g = Int(raw[idx + 1]), b = Int(raw[idx + 2])
        return (255 - r) + (255 - g) + (255 - b)
    }

    // Use top & left edge scan (top has almost no drop shadow compared to bottom!)
    let midX = w / 2, midY = h / 2
    var left = Int(Double(w) * 0.15)
    for x in 10..<midX {
        if diffFromWhite(x, midY) > 20 { left = x; break }
    }
    var right = Int(Double(w) * 0.85)
    for x in stride(from: w - 10, through: midX, by: -1) {
        if diffFromWhite(x, midY) > 20 { right = x; break }
    }
    var top = Int(Double(h) * 0.15)
    for y in 10..<midY {
        if diffFromWhite(midX, y) > 18 { top = y; break }
    }

    // Since drop shadow is stronger at bottom, derive symmetric square size from horizontal span & top
    let spanX = right - left
    // Inset by 10px on each side so soft outer shadow / white anti-alias fringe is 100% excluded
    let inset = 12
    let cleanLeft = left + inset
    let cleanWidth = max(400, spanX - inset * 2)
    let cleanTop = top + inset
    return CGRect(x: cleanLeft, y: cleanTop, width: cleanWidth, height: cleanWidth)
}

for item in items {
    let srcURL = brainDir.appendingPathComponent(item.src)
    guard let nsImg = NSImage(contentsOf: srcURL),
          let cgImg = nsImg.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
        print("Failed to load \(srcURL.path)")
        continue
    }

    let cropRect = detectTileRect(cgImage: cgImg)
    print("\(item.src) (\(cgImg.width)x\(cgImg.height)) -> cropRect: \(cropRect)")
    guard let cropped = cgImg.cropping(to: cropRect) else { continue }

    let outSize = 1024
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: outSize, pixelsHigh: outSize,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    ) else { continue }

    NSGraphicsContext.saveGraphicsState()
    let nsCtx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = nsCtx
    let cg = nsCtx.cgContext

    let targetRect = CGRect(x: 100, y: 100, width: 824, height: 824)
    let squircle = appleSquirclePath(in: targetRect)

    // Standard macOS HIG icon drop shadow (note: unflipped CG has y=0 at bottom, so negative height offset = downward shadow!)
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -22), blur: 38, color: NSColor(calibratedWhite: 0, alpha: 0.26).cgColor)
    cg.addPath(squircle)
    cg.setFillColor(NSColor.white.cgColor)
    cg.fillPath()
    cg.restoreGState()

    // Clip to continuous-curvature Apple squircle and draw Nano Banana artwork
    cg.saveGState()
    cg.addPath(squircle)
    cg.clip()
    cg.interpolationQuality = .high
    cg.draw(cropped, in: targetRect)

    // Subtle crisp glass rim border so white icons pop cleanly on white backgrounds too
    cg.addPath(squircle)
    cg.setLineWidth(4)
    cg.setStrokeColor(NSColor(calibratedWhite: 0.5, alpha: 0.16).cgColor)
    cg.strokePath()
    cg.restoreGState()

    NSGraphicsContext.restoreGraphicsState()

    if let png = rep.representation(using: .png, properties: [:]) {
        let dstURL = outDir.appendingPathComponent(item.dst)
        try png.write(to: dstURL)
        print("Saved transparent squircle PNG: \(dstURL.path)")
    }
}
