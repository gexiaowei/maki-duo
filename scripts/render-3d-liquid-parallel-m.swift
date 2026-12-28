import AppKit
import CoreGraphics
import CoreImage
import Foundation

let outDir = URL(fileURLWithPath: "/Users/gexiaowei/Documents/work/chaibai/maki-duo/assets/logos")

func rgba(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1.0) -> CGColor {
    CGColor(colorSpace: CGColorSpaceCreateDeviceRGB(), components: [r / 255.0, g / 255.0, b / 255.0, a])!
}

func appleSquirclePath(in rect: CGRect, n: Double = 4.38) -> CGPath {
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

/// Draws a lush 3D Apple Liquid Glass frosted capsule matching Nano Banana's multi-bevel optical finish
func draw3DLiquidGlassCapsule(
    _ cg: CGContext,
    from p1: CGPoint,
    to p2: CGPoint,
    width: CGFloat,
    topColor: CGColor,
    midColor: CGColor,
    botColor: CGColor,
    rimDark: CGColor,
    causticShadow: CGColor
) {
    let outerPath = capsulePath(from: p1, to: p2, width: width)
    let innerHighlightPath = capsulePath(from: p1, to: p2, width: width - 14)
    let coreGlowPath = capsulePath(from: p1, to: p2, width: width - 46)
    let cs = CGColorSpaceCreateDeviceRGB()

    // 1. Soft colored caustic drop shadow onto pearl-white tile
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: 18), blur: 34, color: causticShadow)
    cg.addPath(outerPath)
    cg.setFillColor(midColor)
    cg.fillPath()
    cg.restoreGState()

    // 2. Main translucent frosted glass body gradient
    cg.saveGState()
    cg.addPath(outerPath)
    cg.clip()

    if let grad = CGGradient(colorsSpace: cs, colors: [topColor, midColor, botColor] as CFArray, locations: [0.0, 0.52, 1.0]) {
        // Determine top-to-bottom endpoints regardless of stroke direction
        let topPt = p1.y < p2.y ? p1 : p2
        let botPt = p1.y < p2.y ? p2 : p1
        cg.drawLinearGradient(grad, start: topPt, end: botPt, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    // 3. Soft internal radial luminance (3D cylindrical glass thickness!)
    cg.saveGState()
    cg.addPath(coreGlowPath)
    cg.setShadow(offset: .zero, blur: 24, color: rgba(255, 255, 255, 0.34))
    cg.setFillColor(rgba(255, 255, 255, 0.14))
    cg.fillPath()
    cg.restoreGState()

    // 4. Top-left specular inner highlight bevel (offset slightly down-right clip difference)
    cg.saveGState()
    cg.addPath(innerHighlightPath)
    cg.setLineWidth(5.5)
    cg.setStrokeColor(rgba(255, 255, 255, 0.52))
    cg.strokePath()
    cg.restoreGState()

    // 5. Crisp deeper refractive outer edge rim (just like Nano Banana's frosted capsule rim!)
    cg.addPath(outerPath)
    cg.setLineWidth(7.0)
    cg.setStrokeColor(rimDark)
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
let cs = CGColorSpaceCreateDeviceRGB()

// Outer macOS icon drop shadow on transparent canvas
cg.saveGState()
cg.setShadow(offset: CGSize(width: 0, height: 22), blur: 38, color: rgba(0, 0, 0, 0.23))
cg.addPath(squircle)
cg.setFillColor(rgba(255, 255, 255, 1))
cg.fillPath()
cg.restoreGState()

cg.saveGState()
cg.addPath(squircle)
cg.clip()

// Pearl-white studio ceramic surface
if let bg = CGGradient(
    colorsSpace: cs,
    colors: [rgba(252, 253, 255), rgba(243, 245, 250), rgba(235, 239, 246)] as CFArray,
    locations: [0.0, 0.6, 1.0]
) {
    cg.drawLinearGradient(bg, start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924), options: [])
}

// Strict Parallel `//\` geometry (All 3 capsules equal height, equal baseline, first two strictly parallel `//`!)
let w: CGFloat = 136
let yBot: CGFloat = 672
let yTop: CGFloat = 352

let s1Bot = CGPoint(x: 282, y: yBot)
let s1Top = CGPoint(x: 396, y: yTop)   // dx = +114, dy = -320

let s2Bot = CGPoint(x: 510, y: yBot)
let s2Top = CGPoint(x: 624, y: yTop)   // dx = +114, dy = -320 (100% parallel to s1!)

let s3Bot = CGPoint(x: 738, y: yBot)   // dx = +114, dy = +320 (symmetric descent from s2Top!)
// Center check: (282 + 738) / 2 = 510 (~512 dead center!)

// Capsule 1: Left `/` (Apple Indigo-Violet 3D Frosted Glass)
draw3DLiquidGlassCapsule(
    cg, from: s1Bot, to: s1Top, width: w,
    topColor: rgba(132, 114, 248, 0.88),
    midColor: rgba(102, 86, 234, 0.90),
    botColor: rgba(82, 68, 218, 0.92),
    rimDark: rgba(74, 58, 206, 0.72),
    causticShadow: rgba(94, 80, 228, 0.30)
)

// Capsule 3: Right `\` (Mint-Emerald Teal 3D Frosted Glass — drawn beneath Capsule 2's top cap!)
draw3DLiquidGlassCapsule(
    cg, from: s2Top, to: s3Bot, width: w,
    topColor: rgba(42, 222, 204, 0.84),
    midColor: rgba(18, 204, 188, 0.88),
    botColor: rgba(8, 182, 170, 0.92),
    rimDark: rgba(4, 158, 148, 0.68),
    causticShadow: rgba(12, 194, 180, 0.28)
)

// Capsule 2: Middle `/` (Strictly parallel to Capsule 1! Translucent Sky-Cyan -> Cobalt Azure overlapping Capsule 3 at top peak!)
draw3DLiquidGlassCapsule(
    cg, from: s2Bot, to: s2Top, width: w,
    topColor: rgba(58, 204, 238, 0.76),
    midColor: rgba(34, 160, 245, 0.84),
    botColor: rgba(18, 118, 242, 0.92),
    rimDark: rgba(16, 128, 226, 0.66),
    causticShadow: rgba(24, 142, 242, 0.28)
)

// Outer pearl-white squircle bevel rim (inner white highlight + crisp silver edge)
let innerSquircle = appleSquirclePath(in: tileRect.insetBy(dx: 4, dy: 4))
cg.addPath(innerSquircle)
cg.setLineWidth(4)
cg.setStrokeColor(rgba(255, 255, 255, 0.85))
cg.strokePath()

cg.addPath(squircle)
cg.setLineWidth(5)
cg.setStrokeColor(rgba(186, 194, 206, 0.68))
cg.strokePath()

cg.restoreGState()
NSGraphicsContext.restoreGraphicsState()

let png = rep.representation(using: .png, properties: [:])!
let outURL = outDir.appendingPathComponent("parallel-m-liquid-1024.png")
try png.write(to: outURL)
print("Saved \(outURL.path)")
