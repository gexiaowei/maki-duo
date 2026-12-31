#!/usr/bin/env swift
// Generates HiDPI (1x + 2x) DMG Finder background artwork for Maki Duo.
// Uses pure CoreGraphics + CoreText + ImageIO (no AppKit/WindowServer required),
// so it runs reliably on headless CI runners.
// Usage: swift scripts/generate-dmg-assets.swift [output-dir]

import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

let widthPt: CGFloat = 660
let heightPt: CGFloat = 400

// Layout geometry (top-left origin, matching Finder .DS_Store Iloc coordinates)
let leftIconCenter = CGPoint(x: 180, y: 212)
let rightIconCenter = CGPoint(x: 480, y: 212)

func flipY(_ y: CGFloat) -> CGFloat {
    heightPt - y
}

func makeSystemFont(size: CGFloat, weight: CGFloat) -> CTFont {
    let base = CTFontCreateUIFontForLanguage(.system, size, nil)
        ?? CTFontCreateWithName("HelveticaNeue" as CFString, size, nil)
    let traits: [CFString: Any] = [kCTFontWeightTrait: weight]
    let attrs: [CFString: Any] = [kCTFontTraitsAttribute: traits]
    let desc = CTFontDescriptorCreateCopyWithAttributes(CTFontCopyFontDescriptor(base), attrs as CFDictionary)
    return CTFontCreateWithFontDescriptor(desc, size, nil)
}

func renderBackground(scale: CGFloat) -> CGImage {
    let pixelW = Int(widthPt * scale)
    let pixelH = Int(heightPt * scale)
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

    guard let ctx = CGContext(
        data: nil,
        width: pixelW,
        height: pixelH,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        fatalError("Failed to create CGContext")
    }

    ctx.scaleBy(x: scale, y: scale)
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.setAllowsFontSmoothing(true)
    ctx.setShouldSmoothFonts(true)

    let bounds = CGRect(x: 0, y: 0, width: widthPt, height: heightPt)

    // 1. Clean light pearl-slate gradient base
    let bgColors = [
        CGColor(srgbRed: 0.968, green: 0.973, blue: 0.988, alpha: 1.0), // top #F7F8FC
        CGColor(srgbRed: 0.935, green: 0.945, blue: 0.972, alpha: 1.0)  // bottom #EEF1F8
    ] as CFArray
    let bgGrad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 1.0])!
    ctx.drawLinearGradient(
        bgGrad,
        start: CGPoint(x: widthPt / 2, y: heightPt),
        end: CGPoint(x: widthPt / 2, y: 0),
        options: []
    )

    // 2. Soft brand ambient glows (echoing Maki Duo's overlapping indigo + teal capsules)
    func drawRadialGlow(center: CGPoint, radius: CGFloat, r: CGFloat, g: CGFloat, b: CGFloat, alpha: CGFloat) {
        let colors = [
            CGColor(srgbRed: r, green: g, blue: b, alpha: alpha),
            CGColor(srgbRed: r, green: g, blue: b, alpha: alpha * 0.35),
            CGColor(srgbRed: r, green: g, blue: b, alpha: 0.0)
        ] as CFArray
        let grad = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 0.45, 1.0])!
        ctx.drawRadialGradient(
            grad,
            startCenter: center,
            startRadius: 0,
            endCenter: center,
            endRadius: radius,
            options: []
        )
    }

    drawRadialGlow(
        center: CGPoint(x: leftIconCenter.x - 24, y: flipY(leftIconCenter.y - 20)),
        radius: 250,
        r: 0.455, g: 0.443, b: 0.961, alpha: 0.16 // Indigo #7471F5
    )
    drawRadialGlow(
        center: CGPoint(x: rightIconCenter.x + 24, y: flipY(rightIconCenter.y - 10)),
        radius: 250,
        r: 0.196, g: 0.831, b: 0.745, alpha: 0.15 // Teal #32D4BE
    )
    drawRadialGlow(
        center: CGPoint(x: widthPt / 2, y: flipY(110)),
        radius: 220,
        r: 0.384, g: 0.745, b: 1.0, alpha: 0.09 // Sky #62BEFF
    )

    // 3. Subtle engineering dot-grid texture fading smoothly toward the edges
    let spacing: CGFloat = 22
    let gridCenter = CGPoint(x: widthPt / 2, y: flipY(210))
    let maxDist: CGFloat = 310
    for gx in stride(from: spacing, to: widthPt, by: spacing) {
        for gy in stride(from: spacing, to: heightPt, by: spacing) {
            let dx = gx - gridCenter.x
            let dy = gy - gridCenter.y
            let dist = sqrt(dx * dx + dy * dy)
            let fade = max(0.0, 1.0 - dist / maxDist)
            if fade > 0.02 {
                ctx.setFillColor(CGColor(srgbRed: 0.35, green: 0.40, blue: 0.55, alpha: 0.11 * fade * fade))
                ctx.fillEllipse(in: CGRect(x: gx - 0.85, y: gy - 0.85, width: 1.7, height: 1.7))
            }
        }
    }

    // 4. Frosted icon slot cards (centered horizontally on icon positions, extending slightly lower for Finder label)
    let cardW: CGFloat = 172
    let cardH: CGFloat = 184
    let cardCenterYTop: CGFloat = 222 // encloses 120pt icon (y 152..272) + Finder label (y 280..298)
    let cardRadius: CGFloat = 24

    func cardRect(centerX: CGFloat) -> CGRect {
        let bottomY = flipY(cardCenterYTop + cardH / 2)
        return CGRect(x: centerX - cardW / 2, y: bottomY, width: cardW, height: cardH)
    }

    func fillFrostedCard(
        rect: CGRect,
        path: CGPath,
        topAlpha: CGFloat,
        bottomTint: (CGFloat, CGFloat, CGFloat, CGFloat),
        shadowColor: CGColor
    ) {
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 22, color: shadowColor)
        ctx.addPath(path)
        ctx.setFillColor(CGColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: topAlpha))
        ctx.fillPath()
        ctx.restoreGState()

        // Vertical glass gradient (luminous top -> cool-mist bottom for label contrast in Light & Dark modes)
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        let gradColors = [
            CGColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: topAlpha),
            CGColor(srgbRed: bottomTint.0, green: bottomTint.1, blue: bottomTint.2, alpha: bottomTint.3)
        ] as CFArray
        let grad = CGGradient(colorsSpace: colorSpace, colors: gradColors, locations: [0.0, 1.0])!
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: rect.midX, y: rect.maxY),
            end: CGPoint(x: rect.midX, y: rect.minY),
            options: []
        )
        ctx.restoreGState()
    }

    // Left card: Maki Duo app pedestal
    let leftCard = cardRect(centerX: leftIconCenter.x)
    let leftPath = CGPath(roundedRect: leftCard, cornerWidth: cardRadius, cornerHeight: cardRadius, transform: nil)
    fillFrostedCard(
        rect: leftCard,
        path: leftPath,
        topAlpha: 0.78,
        bottomTint: (0.895, 0.908, 0.955, 0.74),
        shadowColor: CGColor(srgbRed: 0.25, green: 0.27, blue: 0.48, alpha: 0.08)
    )

    ctx.saveGState()
    ctx.addPath(leftPath)
    ctx.setStrokeColor(CGColor(srgbRed: 0.455, green: 0.443, blue: 0.961, alpha: 0.22))
    ctx.setLineWidth(1.0)
    ctx.strokePath()
    ctx.restoreGState()

    // Right card: Applications drop target with refined dashed outline
    let rightCard = cardRect(centerX: rightIconCenter.x)
    let rightPath = CGPath(roundedRect: rightCard, cornerWidth: cardRadius, cornerHeight: cardRadius, transform: nil)
    fillFrostedCard(
        rect: rightCard,
        path: rightPath,
        topAlpha: 0.62,
        bottomTint: (0.885, 0.925, 0.935, 0.68),
        shadowColor: CGColor(srgbRed: 0.14, green: 0.45, blue: 0.42, alpha: 0.06)
    )

    ctx.saveGState()
    ctx.addPath(rightPath)
    ctx.setStrokeColor(CGColor(srgbRed: 0.18, green: 0.68, blue: 0.63, alpha: 0.42))
    ctx.setLineWidth(1.25)
    ctx.setLineDash(phase: 0, lengths: [5.5, 4.5])
    ctx.strokePath()
    ctx.restoreGState()

    // 5. Center directional transfer arrow (aligned with icon centers at y = 212)
    let arrowY = flipY(leftIconCenter.y)
    let arrowStartX: CGFloat = 296
    let arrowEndX: CGFloat = 364
    let headLen: CGFloat = 9.5
    let headHalfH: CGFloat = 8.5

    let pillRect = CGRect(x: 282, y: arrowY - 17, width: 96, height: 34)
    let pillPath = CGPath(roundedRect: pillRect, cornerWidth: 17, cornerHeight: 17, transform: nil)
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -3),
        blur: 10,
        color: CGColor(srgbRed: 0.25, green: 0.30, blue: 0.48, alpha: 0.07)
    )
    ctx.addPath(pillPath)
    ctx.setFillColor(CGColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.74))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(pillPath)
    ctx.setStrokeColor(CGColor(srgbRed: 0.48, green: 0.54, blue: 0.72, alpha: 0.16))
    ctx.setLineWidth(1.0)
    ctx.strokePath()
    ctx.restoreGState()

    // Trailing motion dots + gradient shaft + chevron head
    let arrowGradColors = [
        CGColor(srgbRed: 0.455, green: 0.443, blue: 0.961, alpha: 1.0), // Indigo
        CGColor(srgbRed: 0.357, green: 0.643, blue: 0.973, alpha: 1.0), // Sky
        CGColor(srgbRed: 0.196, green: 0.831, blue: 0.745, alpha: 1.0)  // Teal
    ] as CFArray
    let arrowGrad = CGGradient(colorsSpace: colorSpace, colors: arrowGradColors, locations: [0.0, 0.5, 1.0])!

    let dots: [(CGFloat, CGFloat, CGFloat)] = [
        (arrowStartX + 3, 2.0, 0.38),
        (arrowStartX + 12, 2.4, 0.62)
    ]
    for (dx, radius, alpha) in dots {
        ctx.setFillColor(CGColor(srgbRed: 0.455, green: 0.443, blue: 0.961, alpha: alpha))
        ctx.fillEllipse(in: CGRect(x: dx - radius, y: arrowY - radius, width: radius * 2, height: radius * 2))
    }

    let shaftPath = CGMutablePath()
    shaftPath.move(to: CGPoint(x: arrowStartX + 22, y: arrowY))
    shaftPath.addLine(to: CGPoint(x: arrowEndX - 2, y: arrowY))
    shaftPath.move(to: CGPoint(x: arrowEndX - headLen, y: arrowY + headHalfH))
    shaftPath.addLine(to: CGPoint(x: arrowEndX - 1, y: arrowY))
    shaftPath.addLine(to: CGPoint(x: arrowEndX - headLen, y: arrowY - headHalfH))

    ctx.saveGState()
    let stroked = shaftPath.copy(
        strokingWithWidth: 3.0,
        lineCap: .round,
        lineJoin: .round,
        miterLimit: 4
    )
    ctx.addPath(stroked)
    ctx.clip()
    ctx.drawLinearGradient(
        arrowGrad,
        start: CGPoint(x: arrowStartX, y: arrowY),
        end: CGPoint(x: arrowEndX + 2, y: arrowY),
        options: []
    )
    ctx.restoreGState()

    // 6. Top brand header (pure CoreText rendering)
    func drawCenteredText(
        _ text: String,
        topY: CGFloat,
        fontSize: CGFloat,
        weight: CGFloat,
        color: CGColor,
        kern: CGFloat = 0
    ) {
        let font = makeSystemFont(size: fontSize, weight: weight)
        let attrs: [CFString: Any] = [
            kCTFontAttributeName: font,
            kCTForegroundColorAttributeName: color,
            kCTKernAttributeName: kern
        ]
        let attrStr = CFAttributedStringCreate(kCFAllocatorDefault, text as CFString, attrs as CFDictionary)!
        let line = CTLineCreateWithAttributedString(attrStr)
        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        var leading: CGFloat = 0
        let lineWidth = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
        let x = (widthPt - lineWidth) / 2
        let baselineY = flipY(topY + ascent)
        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.textPosition = CGPoint(x: x, y: baselineY)
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }

    // Subtle accent bar at top center
    let accentW: CGFloat = 34
    let accentH: CGFloat = 4
    let accentRect = CGRect(x: (widthPt - accentW) / 2, y: flipY(30 + accentH), width: accentW, height: accentH)
    let accentPath = CGPath(roundedRect: accentRect, cornerWidth: 2, cornerHeight: 2, transform: nil)
    ctx.saveGState()
    ctx.addPath(accentPath)
    ctx.clip()
    ctx.drawLinearGradient(
        arrowGrad,
        start: CGPoint(x: accentRect.minX, y: accentRect.midY),
        end: CGPoint(x: accentRect.maxX, y: accentRect.midY),
        options: []
    )
    ctx.restoreGState()

    drawCenteredText(
        "Maki Duo",
        topY: 44,
        fontSize: 25,
        weight: 0.30, // semibold
        color: CGColor(srgbRed: 0.105, green: 0.118, blue: 0.165, alpha: 1.0),
        kern: -0.4
    )

    drawCenteredText(
        "Drag Maki Duo to Applications to install",
        topY: 78,
        fontSize: 13,
        weight: 0.0, // regular
        color: CGColor(srgbRed: 0.40, green: 0.43, blue: 0.51, alpha: 1.0),
        kern: 0.1
    )

    // 7. Subtle footer caption
    drawCenteredText(
        "Native macOS Dual-Screen Markdown Editor",
        topY: 356,
        fontSize: 11.5,
        weight: 0.18, // medium
        color: CGColor(srgbRed: 0.52, green: 0.55, blue: 0.63, alpha: 0.90),
        kern: 0.15
    )

    // Very subtle inner hairline border around the canvas
    ctx.setStrokeColor(CGColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.6))
    ctx.setLineWidth(1.0)
    ctx.stroke(bounds.insetBy(dx: 0.5, dy: 0.5))

    guard let image = ctx.makeImage() else {
        fatalError("Failed to make CGImage")
    }
    return image
}

func savePNG(_ image: CGImage, to url: URL, dpi: CGFloat) throws {
    guard let dest = CGImageDestinationCreateWithURL(
        url as CFURL,
        UTType.png.identifier as CFString,
        1,
        nil
    ) else {
        throw NSError(domain: "DMGAssets", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to create PNG destination"])
    }
    let props: [CFString: Any] = [
        kCGImagePropertyDPIWidth: dpi,
        kCGImagePropertyDPIHeight: dpi
    ]
    CGImageDestinationAddImage(dest, image, props as CFDictionary)
    guard CGImageDestinationFinalize(dest) else {
        throw NSError(domain: "DMGAssets", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to finalize PNG"])
    }
}

let outputDirPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "assets/dmg"
let outputDir = URL(fileURLWithPath: outputDirPath, isDirectory: true)
try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

let png1x = outputDir.appendingPathComponent("background@1x.png")
let png2x = outputDir.appendingPathComponent("background@2x.png")
let tiffOut = outputDir.appendingPathComponent("background.tiff")

try savePNG(renderBackground(scale: 1.0), to: png1x, dpi: 72)
try savePNG(renderBackground(scale: 2.0), to: png2x, dpi: 144)

let tiffProc = Process()
tiffProc.executableURL = URL(fileURLWithPath: "/usr/bin/tiffutil")
tiffProc.arguments = ["-cathidpicheck", png1x.path, png2x.path, "-out", tiffOut.path]
try tiffProc.run()
tiffProc.waitUntilExit()
guard tiffProc.terminationStatus == 0 else {
    fatalError("tiffutil failed with status \(tiffProc.terminationStatus)")
}

print("Generated DMG backgrounds in \(outputDir.path):")
print("  - \(png1x.lastPathComponent) (660x400 @1x)")
print("  - \(png2x.lastPathComponent) (1320x800 @2x)")
print("  - \(tiffOut.lastPathComponent) (HiDPI multi-resolution TIFF)")
