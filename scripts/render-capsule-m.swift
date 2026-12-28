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

/// Builds a rounded capsule path connecting point A to point B with thickness `width`
func capsulePath(from p1: CGPoint, to p2: CGPoint, width: CGFloat) -> CGPath {
    let dx = p2.x - p1.x
    let dy = p2.y - p1.y
    let len = hypot(dx, dy)
    let angle = atan2(dy, dx)
    let r = width / 2.0
    let localRect = CGRect(x: -r, y: -r, width: len + width, height: width)
    var transform = CGAffineTransform(translationX: p1.x, y: p1.y).rotated(by: angle)
    return CGPath(roundedRect: localRect, cornerWidth: r, cornerHeight: r, transform: &transform)
}

func drawGlassCapsule(
    _ cg: CGContext,
    from p1: CGPoint,
    to p2: CGPoint,
    width: CGFloat,
    c1: CGColor,
    c2: CGColor,
    shadowColor: CGColor
) {
    let path = capsulePath(from: p1, to: p2, width: width)

    // Soft ambient colored glow
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: 14), blur: 28, color: shadowColor)
    cg.addPath(path)
    cg.setFillColor(c1)
    cg.fillPath()
    cg.restoreGState()

    // Translucent glass gradient body
    cg.saveGState()
    cg.addPath(path)
    cg.clip()
    let cs = CGColorSpaceCreateDeviceRGB()
    if let grad = CGGradient(colorsSpace: cs, colors: [c1, c2] as CFArray, locations: [0.0, 1.0]) {
        cg.drawLinearGradient(grad, start: p1, end: p2, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    // Specular frosted rim inside capsule
    cg.addPath(path)
    cg.setLineWidth(5.0)
    cg.setStrokeColor(rgba(255, 255, 255, 0.55))
    cg.strokePath()
    cg.restoreGState()
}

// Render precision CoreGraphics Overlapping Translucent Capsules 'M' on Pearl-White Squircle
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

// Apple macOS drop shadow
cg.saveGState()
cg.setShadow(offset: CGSize(width: 0, height: 22), blur: 38, color: rgba(0, 0, 0, 0.22))
cg.addPath(squircle)
cg.setFillColor(rgba(255, 255, 255, 1))
cg.fillPath()
cg.restoreGState()

cg.saveGState()
cg.addPath(squircle)
cg.clip()

// Pearl-white studio tile gradient
let cs = CGColorSpaceCreateDeviceRGB()
if let bg = CGGradient(colorsSpace: cs, colors: [rgba(255, 255, 255), rgba(240, 243, 249)] as CFArray, locations: [0.0, 1.0]) {
    cg.drawLinearGradient(bg, start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924), options: [])
}

// 4 overlapping translucent tilted capsules forming a smooth italic 'M' (matching user's tilted capsule sketch!)
let w: CGFloat = 128
let pBL = CGPoint(x: 274, y: 666)
let pTL = CGPoint(x: 356, y: 350)
let pVM = CGPoint(x: 504, y: 584)
let pTR = CGPoint(x: 660, y: 350)
let pBR = CGPoint(x: 742, y: 666)

// Stroke 1: Left tilted capsule (Apple Indigo-Violet)
drawGlassCapsule(
    cg, from: pBL, to: pTL, width: w,
    c1: rgba(98, 84, 238, 0.84), c2: rgba(124, 108, 250, 0.80),
    shadowColor: rgba(88, 86, 214, 0.24)
)

// Stroke 4: Right tilted capsule (Mint-Emerald Cyan)
drawGlassCapsule(
    cg, from: pTR, to: pBR, width: w,
    c1: rgba(16, 212, 194, 0.80), c2: rgba(0, 182, 174, 0.84),
    shadowColor: rgba(0, 190, 180, 0.24)
)

// Stroke 2: Inner-left diagonal capsule (Cobalt -> Sky Blue)
drawGlassCapsule(
    cg, from: pTL, to: pVM, width: w,
    c1: rgba(64, 118, 255, 0.76), c2: rgba(32, 168, 255, 0.78),
    shadowColor: rgba(0, 122, 255, 0.20)
)

// Stroke 3: Inner-right diagonal capsule (Sky Cyan -> Aqua Mint)
drawGlassCapsule(
    cg, from: pVM, to: pTR, width: w,
    c1: rgba(40, 188, 246, 0.78), c2: rgba(24, 218, 202, 0.78),
    shadowColor: rgba(32, 195, 220, 0.20)
)

// Subtle outer glass rim
cg.addPath(squircle)
cg.setLineWidth(5)
cg.setStrokeColor(rgba(180, 195, 215, 0.38))
cg.strokePath()
cg.restoreGState()

NSGraphicsContext.restoreGraphicsState()

let png = rep.representation(using: .png, properties: [:])!
let outURL = outDir.appendingPathComponent("capsule-m-vector-1024.png")
try png.write(to: outURL)
print("Saved \(outURL.path)")
