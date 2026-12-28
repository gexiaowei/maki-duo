import AppKit
import CoreGraphics
import Foundation

let outDir = URL(fileURLWithPath: "/Users/gexiaowei/Documents/work/chaibai/maki-duo/assets/logos")
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

func rgba(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1.0) -> CGColor {
    CGColor(colorSpace: CGColorSpaceCreateDeviceRGB(), components: [r / 255.0, g / 255.0, b / 255.0, a])!
}

func appleSquirclePath(in rect: CGRect, n: Double = 4.6) -> CGPath {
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

func drawGlassCapsule(_ cg: CGContext, from p1: CGPoint, to p2: CGPoint, width: CGFloat, c1: CGColor, c2: CGColor, shadowColor: CGColor) {
    let path = capsulePath(from: p1, to: p2, width: width)
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: 14), blur: 28, color: shadowColor)
    cg.addPath(path)
    cg.setFillColor(c1)
    cg.fillPath()
    cg.restoreGState()

    cg.saveGState()
    cg.addPath(path)
    cg.clip()
    let cs = CGColorSpaceCreateDeviceRGB()
    if let grad = CGGradient(colorsSpace: cs, colors: [c1, c2] as CFArray, locations: [0.0, 1.0]) {
        cg.drawLinearGradient(grad, start: p1, end: p2, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
    cg.addPath(path)
    cg.setLineWidth(5.5)
    cg.setStrokeColor(rgba(255, 255, 255, 0.58))
    cg.strokePath()
    cg.restoreGState()
}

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

cg.saveGState()
cg.setShadow(offset: CGSize(width: 0, height: 22), blur: 38, color: rgba(0, 0, 0, 0.22))
cg.addPath(squircle)
cg.setFillColor(rgba(255, 255, 255, 1))
cg.fillPath()
cg.restoreGState()

cg.saveGState()
cg.addPath(squircle)
cg.clip()

let cs = CGColorSpaceCreateDeviceRGB()
if let bg = CGGradient(colorsSpace: cs, colors: [rgba(255, 255, 255), rgba(240, 243, 249)] as CFArray, locations: [0.0, 1.0]) {
    cg.drawLinearGradient(bg, start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924), options: [])
}

// 3-Capsule minimal 'M' (Stroke 2 removed as requested by user!)
// Balanced optical centering inside 1024x1024
let w: CGFloat = 134
let p1Bottom = CGPoint(x: 282, y: 666)
let p1Top    = CGPoint(x: 372, y: 350)

let p3Bottom = CGPoint(x: 492, y: 594)
let p3Top    = CGPoint(x: 648, y: 350)

let p4Bottom = CGPoint(x: 738, y: 666)

// 1. Left tilted capsule `/` (Apple Indigo-Violet)
drawGlassCapsule(
    cg, from: p1Bottom, to: p1Top, width: w,
    c1: rgba(96, 82, 238, 0.86), c2: rgba(124, 108, 252, 0.82),
    shadowColor: rgba(88, 86, 214, 0.26)
)

// 2. Right downward capsule `\` (Mint-Emerald Teal)
drawGlassCapsule(
    cg, from: p3Top, to: p4Bottom, width: w,
    c1: rgba(16, 212, 194, 0.82), c2: rgba(0, 182, 174, 0.86),
    shadowColor: rgba(0, 190, 180, 0.25)
)

// 3. Center rising diagonal capsule `/` overlapping cleanly at top-right peak (Azure -> Sky Cyan)
drawGlassCapsule(
    cg, from: p3Bottom, to: p3Top, width: w,
    c1: rgba(36, 134, 255, 0.82), c2: rgba(36, 206, 238, 0.82),
    shadowColor: rgba(20, 160, 245, 0.24)
)

cg.addPath(squircle)
cg.setLineWidth(5)
cg.setStrokeColor(rgba(180, 195, 215, 0.38))
cg.strokePath()
cg.restoreGState()

NSGraphicsContext.restoreGraphicsState()

let png = rep.representation(using: .png, properties: [:])!
let outURL = outDir.appendingPathComponent("capsule-m-3stroke-1024.png")
try png.write(to: outURL)
print("Saved \(outURL.path)")
