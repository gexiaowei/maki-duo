import AppKit
import CoreGraphics
import Foundation

let srcURL = URL(fileURLWithPath: "/Users/gexiaowei/.t3/userdata/providers/antigravity/ac0a3dfd6dddb20962cecff6ee5fe65e19d3923be20e52c5ab52ff877f7e4c32/antigravity-acp/brain/bfe9376b-9dbe-43de-abb3-8ad7c35e95b6/duet_m_3stroke_liquid_glass_1798380077109.jpg")
let outURL = URL(fileURLWithPath: "/Users/gexiaowei/Documents/work/chaibai/maki-duo/assets/logos/app-icon-1024.png")

func appleSquirclePath(in rect: CGRect, exponent n: Double = 4.35) -> CGPath {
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

let nsImg = NSImage(contentsOf: srcURL)!
let cgImg = nsImg.cgImage(forProposedRect: nil, context: nil, hints: nil)!
let w = cgImg.width, h = cgImg.height
var raw = [UInt8](repeating: 0, count: w * h * 4)
let cs = CGColorSpaceCreateDeviceRGB()
let ctx = CGContext(
    data: &raw, width: w, height: h,
    bitsPerComponent: 8, bytesPerRow: w * 4, space: cs,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
)!
ctx.draw(cgImg, in: CGRect(x: 0, y: 0, width: w, height: h))

// Print luminance profile near top/left/right/bottom to find exact silver border peak!
func lum(_ x: Int, _ y: Int) -> Int {
    let i = (y * w + x) * 4
    return (Int(raw[i]) + Int(raw[i + 1]) + Int(raw[i + 2])) / 3
}

// Find darkest border rim pixel along top, left, right (within 130..230 from edge)
var bestTop = 165, minTopLum = 255
for y in 120..<240 {
    let l = lum(w / 2, y)
    if l < minTopLum { minTopLum = l; bestTop = y }
}
var bestLeft = 165, minLeftLum = 255
for x in 120..<240 {
    let l = lum(x, h / 2)
    if l < minLeftLum { minLeftLum = l; bestLeft = x }
}
var bestRight = w - 165, minRightLum = 255
for x in (w - 240)..<(w - 120) {
    let l = lum(x, h / 2)
    if l < minRightLum { minRightLum = l; bestRight = x }
}
var bestBottom = h - 165, minBottomLum = 255
for y in (h - 240)..<(h - 120) {
    let l = lum(w / 2, y)
    if l < minBottomLum { minBottomLum = l; bestBottom = y }
}

print("Detected silver rim peaks -> left:\(bestLeft)(lum \(minLeftLum)) right:\(bestRight)(lum \(minRightLum)) top:\(bestTop)(lum \(minTopLum)) bottom:\(bestBottom)(lum \(minBottomLum))")

let inset = 2
let cropRect = CGRect(
    x: bestLeft + inset,
    y: bestTop + inset,
    width: (bestRight - bestLeft) - inset * 2,
    height: (bestBottom - bestTop) - inset * 2
)
print("Using exact cropRect: \(cropRect)")
let cropped = cgImg.cropping(to: cropRect)!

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

// Authentic macOS icon drop shadow on transparent canvas
cg.saveGState()
cg.setShadow(offset: CGSize(width: 0, height: -22), blur: 38, color: NSColor(calibratedWhite: 0, alpha: 0.24).cgColor)
cg.addPath(squircle)
cg.setFillColor(NSColor.white.cgColor)
cg.fillPath()
cg.restoreGState()

cg.saveGState()
cg.addPath(squircle)
cg.clip()
cg.interpolationQuality = .high
cg.draw(cropped, in: targetRect)

// Crisp delicate outer glass rim
cg.addPath(squircle)
cg.setLineWidth(4.5)
cg.setStrokeColor(NSColor(calibratedRed: 0.72, green: 0.76, blue: 0.82, alpha: 0.55).cgColor)
cg.strokePath()
cg.restoreGState()

NSGraphicsContext.restoreGraphicsState()

let png = rep.representation(using: .png, properties: [:])!
try png.write(to: outURL)
print("Saved \(outURL.path)")
