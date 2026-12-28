import AppKit
import CoreGraphics
import Foundation

let outputDir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    .appendingPathComponent("assets/logos", isDirectory: true)
try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

// Remove previous non-Apple drafts
for old in ["tecton-1024.png", "parall-1024.png", "kanso-1024.png", "meridian-1024.png"] {
    try? FileManager.default.removeItem(at: outputDir.appendingPathComponent(old))
}

func rgba(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1.0) -> CGColor {
    CGColor(colorSpace: CGColorSpaceCreateDeviceRGB(), components: [r / 255.0, g / 255.0, b / 255.0, a])!
}

func drawLinear(_ cg: CGContext, colors: [CGColor], locations: [CGFloat]? = nil, start: CGPoint, end: CGPoint) {
    let cs = CGColorSpaceCreateDeviceRGB()
    if let grad = CGGradient(colorsSpace: cs, colors: colors as CFArray, locations: locations) {
        cg.drawLinearGradient(grad, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
}

func drawRadial(_ cg: CGContext, colors: [CGColor], center: CGPoint, endRadius: CGFloat) {
    let cs = CGColorSpaceCreateDeviceRGB()
    if let grad = CGGradient(colorsSpace: cs, colors: colors as CFArray, locations: nil) {
        cg.drawRadialGradient(grad, startCenter: center, startRadius: 0, endCenter: center, endRadius: endRadius, options: [.drawsAfterEndLocation])
    }
}

/// Apple HIG Continuous-Curvature Squircle (Superellipse n ≈ 4.6) inside 824x824 rect on 1024x1024 canvas
func appleSquirclePath(in rect: CGRect) -> CGPath {
    let path = CGMutablePath()
    let cx = rect.midX
    let cy = rect.midY
    let a = rect.width / 2.0
    let b = rect.height / 2.0
    let n: Double = 4.65
    let steps = 360
    for i in 0...steps {
        let theta = Double(i) / Double(steps) * 2.0 * Double.pi
        let cosT = cos(theta)
        let sinT = sin(theta)
        let x = Double(cx) + Double(a) * (cosT >= 0 ? 1 : -1) * pow(abs(cosT), 2.0 / n)
        let y = Double(cy) + Double(b) * (sinT >= 0 ? 1 : -1) * pow(abs(sinT), 2.0 / n)
        if i == 0 {
            path.move(to: CGPoint(x: x, y: y))
        } else {
            path.addLine(to: CGPoint(x: x, y: y))
        }
    }
    path.closeSubpath()
    return path
}

func renderAppleIcon(name: String, draw: (CGContext, CGRect) -> Void) throws {
    let size = 1024
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return }

    NSGraphicsContext.saveGraphicsState()
    guard let nsCtx = NSGraphicsContext(bitmapImageRep: rep) else { return }
    NSGraphicsContext.current = nsCtx
    let cg = nsCtx.cgContext

    // Top-left coordinate system (0,0 top-left)
    cg.translateBy(x: 0, y: CGFloat(size))
    cg.scaleBy(x: 1, y: -1)

    let rect = CGRect(x: 100, y: 100, width: 824, height: 824)
    let squircle = appleSquirclePath(in: rect)

    // Apple HIG dual ambient + key drop shadow
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: 24), blur: 42, color: rgba(0, 0, 0, 0.24))
    cg.addPath(squircle)
    cg.setFillColor(rgba(255, 255, 255, 1))
    cg.fillPath()
    cg.restoreGState()

    // Clip to true Apple continuous superellipse
    cg.saveGState()
    cg.addPath(squircle)
    cg.clip()

    draw(cg, rect)

    // Subtle top-down Apple Liquid Glass specular inner border
    cg.saveGState()
    cg.addPath(squircle)
    cg.setLineWidth(5)
    cg.setStrokeColor(rgba(255, 255, 255, 0.36))
    cg.strokePath()
    cg.restoreGState()

    cg.restoreGState()
    NSGraphicsContext.restoreGraphicsState()

    if let png = rep.representation(using: .png, properties: [:]) {
        let url = outputDir.appendingPathComponent("\(name).png")
        try png.write(to: url)
        print("Saved \(url.path)")
    }
}

// ============================================================================
// 1. FOLIO (文册) — Porcelain Studio White + Translucent Dual-Page Liquid Glass Book & Precision Nib
// ============================================================================
try renderAppleIcon(name: "folio-1024") { cg, r in
    // Porcelain white -> cool studio mist gradient (like Apple Freeform / Notes / Shortcuts)
    drawLinear(
        cg,
        colors: [rgba(255, 255, 255), rgba(242, 246, 252), rgba(228, 236, 247)],
        locations: [0.0, 0.55, 1.0],
        start: CGPoint(x: 512, y: r.minY),
        end: CGPoint(x: 512, y: r.maxY)
    )
    // Subtle soft sky radial glow behind center object
    drawRadial(cg, colors: [rgba(56, 189, 248, 0.18), rgba(56, 189, 248, 0.0)], center: CGPoint(x: 530, y: 520), endRadius: 360)

    // Soft cast shadow under the open folio
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: 26), blur: 44, color: rgba(15, 45, 95, 0.20))

    // Left Folio Wing (Crisp frosted pure white page tilted slightly in perspective)
    let leftPage = CGMutablePath()
    leftPage.move(to: CGPoint(x: 506, y: 274))
    leftPage.addLine(to: CGPoint(x: 256, y: 314))
    leftPage.addArc(tangent1End: CGPoint(x: 224, y: 319), tangent2End: CGPoint(x: 224, y: 355), radius: 34)
    leftPage.addLine(to: CGPoint(x: 224, y: 706))
    leftPage.addArc(tangent1End: CGPoint(x: 224, y: 742), tangent2End: CGPoint(x: 260, y: 736), radius: 34)
    leftPage.addLine(to: CGPoint(x: 506, y: 696))
    leftPage.closeSubpath()

    cg.addPath(leftPage)
    cg.setFillColor(rgba(255, 255, 255, 0.98))
    cg.fillPath()
    cg.restoreGState()

    // Subtle border & typography lines on Left Page (Markdown lines)
    cg.saveGState()
    cg.addPath(leftPage)
    cg.setStrokeColor(rgba(180, 198, 220, 0.55))
    cg.setLineWidth(3)
    cg.strokePath()

    let bars: [(CGFloat, CGFloat, CGColor)] = [
        (376, 130, rgba(0, 122, 255, 0.85)),
        (444, 178, rgba(60, 80, 110, 0.28)),
        (498, 152, rgba(60, 80, 110, 0.28)),
        (552, 168, rgba(60, 80, 110, 0.22)),
        (616, 112, rgba(0, 180, 195, 0.55))
    ]
    for b in bars {
        let p = CGPath(roundedRect: CGRect(x: 274, y: b.0, width: b.1, height: 22), cornerWidth: 11, cornerHeight: 11, transform: nil)
        cg.addPath(p)
        cg.setFillColor(b.2)
        cg.fillPath()
    }
    cg.restoreGState()

    // Right Folio Wing (Translucent Apple Azure -> Mint Cyan Liquid Glass Page!)
    let rightPage = CGMutablePath()
    rightPage.move(to: CGPoint(x: 506, y: 274))
    rightPage.addLine(to: CGPoint(x: 768, y: 244))
    rightPage.addArc(tangent1End: CGPoint(x: 804, y: 240), tangent2End: CGPoint(x: 804, y: 276), radius: 34)
    rightPage.addLine(to: CGPoint(x: 804, y: 668))
    rightPage.addArc(tangent1End: CGPoint(x: 804, y: 704), tangent2End: CGPoint(x: 768, y: 708), radius: 34)
    rightPage.addLine(to: CGPoint(x: 506, y: 696))
    rightPage.closeSubpath()

    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 8, height: 22), blur: 36, color: rgba(0, 110, 235, 0.28))
    cg.addPath(rightPage)
    cg.setFillColor(rgba(0, 136, 255, 1))
    cg.fillPath()
    cg.restoreGState()

    cg.saveGState()
    cg.addPath(rightPage)
    cg.clip()
    drawLinear(
        cg,
        colors: [rgba(48, 209, 235, 0.96), rgba(0, 122, 255, 0.95), rgba(72, 92, 236, 0.96)],
        locations: [0.0, 0.55, 1.0],
        start: CGPoint(x: 506, y: 244),
        end: CGPoint(x: 804, y: 708)
    )

    // Flowing architecture nodes & bezier curve inside the right glass wing
    cg.setStrokeColor(rgba(255, 255, 255, 0.88))
    cg.setLineWidth(11)
    cg.setLineCap(.round)
    cg.move(to: CGPoint(x: 654, y: 392))
    cg.addLine(to: CGPoint(x: 654, y: 484))
    cg.move(to: CGPoint(x: 654, y: 484))
    cg.addCurve(to: CGPoint(x: 594, y: 572), control1: CGPoint(x: 654, y: 528), control2: CGPoint(x: 594, y: 526))
    cg.move(to: CGPoint(x: 654, y: 484))
    cg.addCurve(to: CGPoint(x: 718, y: 572), control1: CGPoint(x: 654, y: 528), control2: CGPoint(x: 718, y: 526))
    cg.strokePath()

    // Glowing white glass nodes
    let topPill = CGPath(roundedRect: CGRect(x: 594, y: 336, width: 120, height: 58), cornerWidth: 18, cornerHeight: 18, transform: nil)
    cg.addPath(topPill)
    cg.setFillColor(rgba(255, 255, 255, 0.96))
    cg.fillPath()

    cg.setFillColor(rgba(255, 255, 255, 0.96))
    cg.fillEllipse(in: CGRect(x: 564, y: 556, width: 60, height: 60))
    cg.setFillColor(rgba(165, 248, 232, 0.98))
    cg.fillEllipse(in: CGRect(x: 688, y: 556, width: 60, height: 60))

    // Glass rim highlight
    cg.addPath(rightPage)
    cg.setStrokeColor(rgba(255, 255, 255, 0.45))
    cg.setLineWidth(4)
    cg.strokePath()
    cg.restoreGState()

    // Center spine crease shadow (strictly clipped to spine strip!)
    cg.saveGState()
    cg.clip(to: CGRect(x: 482, y: 274, width: 25, height: 424))
    if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [rgba(0, 45, 110, 0.0), rgba(0, 45, 110, 0.14)] as CFArray, locations: [0.0, 1.0]) {
        cg.drawLinearGradient(grad, start: CGPoint(x: 482, y: 480), end: CGPoint(x: 507, y: 480), options: [])
    }
    cg.restoreGState()
}

// ============================================================================
// 2. BLUEPRINT (蓝图) — Apple Sky-to-Ocean Blue (Xcode/Safari DNA) + Tilted Paper Sheet & Precision Fountain Nib
// ============================================================================
try renderAppleIcon(name: "blueprint-1024") { cg, r in
    // Classic Apple macOS First-Party Sky -> Deep Azure gradient (Xcode / Safari / Mail palette)
    drawLinear(
        cg,
        colors: [rgba(72, 198, 255), rgba(10, 132, 255), rgba(0, 82, 204)],
        locations: [0.0, 0.52, 1.0],
        start: CGPoint(x: 512, y: r.minY),
        end: CGPoint(x: 512, y: r.maxY)
    )

    // Delicate architectural compass arcs & drafting hairlines (very subtle Apple Preview/Xcode touch)
    cg.setStrokeColor(rgba(255, 255, 255, 0.16))
    cg.setLineWidth(2.5)
    cg.strokeEllipse(in: CGRect(x: 212, y: 212, width: 600, height: 600))
    cg.strokeEllipse(in: CGRect(x: 302, y: 302, width: 420, height: 420))

    // Tilted (-6 deg) tactile white studio document card
    cg.saveGState()
    cg.translateBy(x: 492, y: 516)
    cg.rotate(by: -0.095)

    let docRect = CGRect(x: -215, y: -255, width: 430, height: 510)
    let docPath = CGPath(roundedRect: docRect, cornerWidth: 46, cornerHeight: 46, transform: nil)

    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: 24), blur: 40, color: rgba(0, 32, 96, 0.34))
    cg.addPath(docPath)
    cg.setFillColor(rgba(255, 255, 255, 0.97))
    cg.fillPath()
    cg.restoreGState()

    // Clean flowchart diagram etched onto the white paper in Apple Azure & Teal
    cg.setStrokeColor(rgba(10, 132, 255, 0.45))
    cg.setLineWidth(10)
    cg.setLineCap(.round)
    cg.move(to: CGPoint(x: 0, y: -96))
    cg.addLine(to: CGPoint(x: 0, y: -20))
    cg.move(to: CGPoint(x: 0, y: 74))
    cg.addLine(to: CGPoint(x: -92, y: 146))
    cg.move(to: CGPoint(x: 0, y: 74))
    cg.addLine(to: CGPoint(x: 92, y: 146))
    cg.strokePath()

    // Top rounded rectangle node
    let n1 = CGPath(roundedRect: CGRect(x: -108, y: -176, width: 216, height: 80), cornerWidth: 22, cornerHeight: 22, transform: nil)
    cg.addPath(n1)
    cg.setFillColor(rgba(10, 132, 255, 0.92))
    cg.fillPath()

    // Center diamond decision node
    cg.move(to: CGPoint(x: 0, y: -24))
    cg.addLine(to: CGPoint(x: 84, y: 28))
    cg.addLine(to: CGPoint(x: 0, y: 80))
    cg.addLine(to: CGPoint(x: -84, y: 28))
    cg.closePath()
    cg.setFillColor(rgba(0, 199, 190, 0.95))
    cg.fillPath()

    // Bottom two leaf pills
    let nL = CGPath(roundedRect: CGRect(x: -158, y: 138, width: 128, height: 58), cornerWidth: 18, cornerHeight: 18, transform: nil)
    let nR = CGPath(roundedRect: CGRect(x: 30, y: 138, width: 128, height: 58), cornerWidth: 18, cornerHeight: 18, transform: nil)
    cg.addPath(nL)
    cg.addPath(nR)
    cg.setFillColor(rgba(10, 132, 255, 0.18))
    cg.fillPath()
    cg.addPath(nL)
    cg.addPath(nR)
    cg.setStrokeColor(rgba(10, 132, 255, 0.70))
    cg.setLineWidth(6)
    cg.strokePath()

    cg.restoreGState()

    // Tactile Apple Pages-style Fountain Pen hovering at bottom-right
    cg.saveGState()
    cg.translateBy(x: 690, y: 634)
    cg.rotate(by: -0.66)
    cg.setShadow(offset: CGSize(width: -8, height: 18), blur: 28, color: rgba(0, 25, 80, 0.36))

    // Gold precision fountain nib cone (overlaps seamlessly behind collar)
    let nib = CGMutablePath()
    nib.move(to: CGPoint(x: -28, y: -74))
    nib.addLine(to: CGPoint(x: -36, y: -116))
    nib.addLine(to: CGPoint(x: 0, y: -186))
    nib.addLine(to: CGPoint(x: 36, y: -116))
    nib.addLine(to: CGPoint(x: 28, y: -74))
    nib.closeSubpath()
    cg.addPath(nib)
    cg.setFillColor(rgba(255, 198, 76, 1.0))
    cg.fillPath()

    // Sleek white-silver pen barrel (flat top at collar, rounded bottom)
    let barrel = CGPath(roundedRect: CGRect(x: -36, y: -82, width: 72, height: 224), cornerWidth: 32, cornerHeight: 32, transform: nil)
    cg.addPath(barrel)
    cg.setFillColor(rgba(248, 250, 255, 1.0))
    cg.fillPath()

    // Seamless metallic collar ring covering barrel top edge
    let collar = CGPath(roundedRect: CGRect(x: -37, y: -90, width: 74, height: 28), cornerWidth: 8, cornerHeight: 8, transform: nil)
    cg.addPath(collar)
    cg.setFillColor(rgba(255, 170, 48, 1.0))
    cg.fillPath()

    // Nib breather hole & slit
    cg.setStrokeColor(rgba(115, 62, 0, 0.72))
    cg.setLineWidth(4.5)
    cg.move(to: CGPoint(x: 0, y: -183))
    cg.addLine(to: CGPoint(x: 0, y: -130))
    cg.strokePath()
    cg.setFillColor(rgba(115, 62, 0, 0.75))
    cg.fillEllipse(in: CGRect(x: -6, y: -134, width: 12, height: 12))
    cg.restoreGState()
}

// ============================================================================
// 3. DUET (双生) — Apple Shortcuts / Liquid Glass Translucent Overlapping Panes
// ============================================================================
try renderAppleIcon(name: "duet-1024") { cg, r in
    // Soft Pearl White studio surface
    drawLinear(
        cg,
        colors: [rgba(255, 255, 255), rgba(244, 245, 250), rgba(232, 235, 245)],
        start: CGPoint(x: 512, y: r.minY),
        end: CGPoint(x: 512, y: r.maxY)
    )

    // Back Left Pane: Warm Indigo-Blue Liquid Glass Sheet (tilted -7 deg)
    cg.saveGState()
    cg.translateBy(x: 425, y: 506)
    cg.rotate(by: -0.11)
    let backRect = CGRect(x: -175, y: -235, width: 350, height: 470)
    let backPath = CGPath(roundedRect: backRect, cornerWidth: 64, cornerHeight: 64, transform: nil)

    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: 22), blur: 38, color: rgba(70, 80, 220, 0.26))
    cg.addPath(backPath)
    cg.setFillColor(rgba(88, 86, 214, 1))
    cg.fillPath()
    cg.restoreGState()

    cg.addPath(backPath)
    cg.clip()
    drawLinear(
        cg,
        colors: [rgba(94, 92, 230, 0.94), rgba(0, 122, 255, 0.92)],
        start: CGPoint(x: -175, y: -235),
        end: CGPoint(x: 175, y: 235)
    )
    // Crisp white text strokes inside left glass sheet
    for i in 0..<4 {
        let w: CGFloat = (i % 2 == 0) ? 140 : 190
        let line = CGPath(roundedRect: CGRect(x: -115, y: -130 + CGFloat(i) * 72, width: w, height: 24), cornerWidth: 12, cornerHeight: 12, transform: nil)
        cg.addPath(line)
        cg.setFillColor(rgba(255, 255, 255, i == 0 ? 0.92 : 0.55))
        cg.fillPath()
    }
    cg.restoreGState()

    // Front Right Pane: Translucent Cyan-Teal Liquid Glass Sheet overlapping smoothly (tilted +6 deg)
    cg.saveGState()
    cg.translateBy(x: 604, y: 526)
    cg.rotate(by: 0.095)
    let frontRect = CGRect(x: -175, y: -235, width: 350, height: 470)
    let frontPath = CGPath(roundedRect: frontRect, cornerWidth: 64, cornerHeight: 64, transform: nil)

    cg.saveGState()
    cg.setShadow(offset: CGSize(width: -6, height: 22), blur: 36, color: rgba(0, 150, 180, 0.25))
    cg.addPath(frontPath)
    cg.setFillColor(rgba(40, 205, 225, 0.82))
    cg.fillPath()
    cg.restoreGState()

    cg.saveGState()
    cg.addPath(frontPath)
    cg.clip()
    drawLinear(
        cg,
        colors: [rgba(100, 232, 245, 0.84), rgba(0, 180, 216, 0.86), rgba(10, 132, 255, 0.82)],
        start: CGPoint(x: -175, y: -235),
        end: CGPoint(x: 175, y: 235)
    )

    // Connected clean white diagram rings inside right glass sheet
    cg.setStrokeColor(rgba(255, 255, 255, 0.94))
    cg.setLineWidth(12)
    cg.move(to: CGPoint(x: 10, y: -74))
    cg.addLine(to: CGPoint(x: 10, y: 42))
    cg.strokePath()

    let pill = CGPath(roundedRect: CGRect(x: -66, y: -146, width: 152, height: 74), cornerWidth: 24, cornerHeight: 24, transform: nil)
    cg.addPath(pill)
    cg.setFillColor(rgba(255, 255, 255, 0.96))
    cg.fillPath()

    // Diamond node
    cg.move(to: CGPoint(x: 10, y: 38))
    cg.addLine(to: CGPoint(x: 84, y: 98))
    cg.addLine(to: CGPoint(x: 10, y: 158))
    cg.addLine(to: CGPoint(x: -64, y: 98))
    cg.closePath()
    cg.setFillColor(rgba(255, 255, 255, 0.96))
    cg.fillPath()
    cg.restoreGState()

    // Specular white glass edge on overlapping sheet
    cg.addPath(frontPath)
    cg.setStrokeColor(rgba(255, 255, 255, 0.68))
    cg.setLineWidth(5)
    cg.strokePath()
    cg.restoreGState()
}

// ============================================================================
// 4. VERSE (篇章) — Apple Warm Amber-Coral (Pages/Books/Swift DNA) + Folded Crisp Paper & Ink Spark
// ============================================================================
try renderAppleIcon(name: "verse-1024") { cg, r in
    // Warm Apple Sunlit Amber -> Coral Orange gradient (Pages / Books palette)
    drawLinear(
        cg,
        colors: [rgba(255, 198, 76), rgba(255, 138, 36), rgba(244, 88, 34)],
        locations: [0.0, 0.55, 1.0],
        start: CGPoint(x: 512, y: r.minY),
        end: CGPoint(x: 512, y: r.maxY)
    )

    // Crisp white rounded sheet with top-right tactile folded dog-ear corner
    let x0: CGFloat = 282, y0: CGFloat = 228, w: CGFloat = 460, h: CGFloat = 568
    let fold: CGFloat = 118
    let cr: CGFloat = 48

    let sheet = CGMutablePath()
    sheet.move(to: CGPoint(x: x0 + cr, y: y0))
    sheet.addLine(to: CGPoint(x: x0 + w - fold, y: y0))
    sheet.addLine(to: CGPoint(x: x0 + w, y: y0 + fold))
    sheet.addLine(to: CGPoint(x: x0 + w, y: y0 + h - cr))
    sheet.addArc(tangent1End: CGPoint(x: x0 + w, y: y0 + h), tangent2End: CGPoint(x: x0 + w - cr, y: y0 + h), radius: cr)
    sheet.addLine(to: CGPoint(x: x0 + cr, y: y0 + h))
    sheet.addArc(tangent1End: CGPoint(x: x0, y: y0 + h), tangent2End: CGPoint(x: x0, y: y0 + h - cr), radius: cr)
    sheet.addLine(to: CGPoint(x: x0, y: y0 + cr))
    sheet.addArc(tangent1End: CGPoint(x: x0, y: y0), tangent2End: CGPoint(x: x0 + cr, y: y0), radius: cr)
    sheet.closeSubpath()

    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: 24), blur: 40, color: rgba(130, 35, 0, 0.30))
    cg.addPath(sheet)
    cg.setFillColor(rgba(255, 255, 255, 0.98))
    cg.fillPath()
    cg.restoreGState()

    // Dog-ear flap shadow & fold
    let flap = CGMutablePath()
    flap.move(to: CGPoint(x: x0 + w - fold, y: y0))
    flap.addLine(to: CGPoint(x: x0 + w - fold, y: y0 + fold - 26))
    flap.addArc(tangent1End: CGPoint(x: x0 + w - fold, y: y0 + fold), tangent2End: CGPoint(x: x0 + w - fold + 26, y: y0 + fold), radius: 26)
    flap.addLine(to: CGPoint(x: x0 + w, y: y0 + fold))
    flap.closeSubpath()

    cg.saveGState()
    cg.setShadow(offset: CGSize(width: -6, height: 10), blur: 16, color: rgba(160, 60, 10, 0.18))
    cg.addPath(flap)
    cg.setFillColor(rgba(245, 240, 235, 1.0))
    cg.fillPath()
    cg.restoreGState()

    // Clean warm Markdown heading + split diagram motif on the white sheet
    let hBar = CGPath(roundedRect: CGRect(x: 344, y: 334, width: 196, height: 32), cornerWidth: 16, cornerHeight: 16, transform: nil)
    cg.addPath(hBar)
    cg.setFillColor(rgba(244, 98, 34, 0.92))
    cg.fillPath()

    for idx in 0..<2 {
        let pBar = CGPath(roundedRect: CGRect(x: 344, y: 404 + CGFloat(idx) * 52, width: idx == 0 ? 310 : 250, height: 22), cornerWidth: 11, cornerHeight: 11, transform: nil)
        cg.addPath(pBar)
        cg.setFillColor(rgba(60, 50, 45, 0.22))
        cg.fillPath()
    }

    // Crisp mini flow diagram at bottom of sheet
    cg.setStrokeColor(rgba(244, 105, 34, 0.55))
    cg.setLineWidth(9)
    cg.move(to: CGPoint(x: 424, y: 614))
    cg.addLine(to: CGPoint(x: 544, y: 614))
    cg.strokePath()

    let b1 = CGPath(roundedRect: CGRect(x: 344, y: 572, width: 104, height: 84), cornerWidth: 22, cornerHeight: 22, transform: nil)
    cg.addPath(b1)
    cg.setFillColor(rgba(255, 149, 0, 0.22))
    cg.fillPath()
    cg.addPath(b1)
    cg.setStrokeColor(rgba(255, 138, 36, 0.85))
    cg.setLineWidth(6)
    cg.strokePath()

    // Diamond right
    cg.move(to: CGPoint(x: 600, y: 564))
    cg.addLine(to: CGPoint(x: 666, y: 614))
    cg.addLine(to: CGPoint(x: 600, y: 664))
    cg.addLine(to: CGPoint(x: 534, y: 614))
    cg.closePath()
    cg.setFillColor(rgba(244, 98, 34, 0.94))
    cg.fillPath()
}
