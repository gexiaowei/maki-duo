import AppKit
import CoreGraphics
import Foundation

let outDir = URL(fileURLWithPath: "/Users/gexiaowei/Documents/work/chaibai/maki-duo/assets/logos")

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

// Strict Parallel `//\` geometry:
// Stroke 1 `/` and Stroke 2 `/` have the EXACT same tilt dx = +116, dy = -316, same bottom y = 670, same top y = 354!
// Stroke 3 `\` goes from Stroke 2's top peak (622, 354) down-right dx = +116 to (738, 670)!
// Notice horizontal bounding box: left foot x=286 .. right foot x=738 -> center = (286+738)/2 = 512.0 (DEAD CENTER!)
let w: CGFloat = 132
let yBot: CGFloat = 670
let yTop: CGFloat = 354

let s1Bot = CGPoint(x: 286, y: yBot)
let s1Top = CGPoint(x: 402, y: yTop)

let s2Bot = CGPoint(x: 506, y: yBot)
let s2Top = CGPoint(x: 622, y: yTop)

let s3Bot = CGPoint(x: 738, y: yBot)

// 1. First `/` (Apple Indigo-Violet)
drawGlassCapsule(
    cg, from: s1Bot, to: s1Top, width: w,
    c1: rgba(96, 82, 238, 0.86), c2: rgba(124, 108, 252, 0.82),
    shadowColor: rgba(88, 86, 214, 0.25)
)

// 3. Third `\` (Mint-Teal, drawn beneath Stroke 2's top cap so `/` overlaps `\` cleanly at top peak)
drawGlassCapsule(
    cg, from: s2Top, to: s3Bot, width: w,
    c1: rgba(16, 212, 194, 0.82), c2: rgba(0, 182, 174, 0.86),
    shadowColor: rgba(0, 190, 180, 0.24)
)

// 2. Second `/` (Strictly parallel to First `/`! Azure -> Sky Cyan)
drawGlassCapsule(
    cg, from: s2Bot, to: s2Top, width: w,
    c1: rgba(30, 128, 255, 0.84), c2: rgba(36, 206, 238, 0.82),
    shadowColor: rgba(20, 160, 245, 0.24)
)

cg.addPath(squircle)
cg.setLineWidth(5)
cg.setStrokeColor(rgba(180, 195, 215, 0.38))
cg.strokePath()
cg.restoreGState()

NSGraphicsContext.restoreGraphicsState()

let png = rep.representation(using: .png, properties: [:])!
let outURL = outDir.appendingPathComponent("parallel-m-ref-1024.png")
try png.write(to: outURL)
print("Saved \(outURL.path)")
