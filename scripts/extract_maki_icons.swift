import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let workspace = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .path

let sheets: [(src: String, grid: [[String]])] = [
    (
        "\(workspace)/assets/ui-icons/raw-sheet-1-nav.jpg",
        [
            ["nav-back", "nav-forward", "doc-markdown"],
            ["mode-source", "mode-split", "mode-preview"]
        ]
    ),
    (
        "\(workspace)/assets/ui-icons/raw-sheet-2-actions.jpg",
        [
            ["action-insert", "action-aux-open", "action-aux-dock"],
            ["action-export", "action-options", "nav-sidebar"]
        ]
    ),
    (
        "\(workspace)/assets/ui-icons/raw-sheet-3-formats.jpg",
        [
            ["fmt-pdf", "fmt-html", "fmt-png"],
            ["tab-appearance", "tab-links", "tab-engines"]
        ]
    ),
    (
        "\(workspace)/assets/ui-icons/raw-sheet-4-tools.jpg",
        [
            ["action-format", "action-lint", "action-command"],
            ["action-autofix", "tab-commands", "tab-format"]
        ]
    )
]

let outDir = "\(workspace)/Sources/MakiDuo/Resources/CustomIcons"
let assetDir = "\(workspace)/assets/ui-icons"

try FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
try FileManager.default.createDirectory(atPath: assetDir, withIntermediateDirectories: true)
try? FileManager.default.removeItem(atPath: "\(workspace)/scripts/extract_maki_icons.py")

func savePNG(_ cgImage: CGImage, to path: String) throws {
    let url = URL(fileURLWithPath: path) as CFURL
    guard let dest = CGImageDestinationCreateWithURL(url, UTType.png.identifier as CFString, 1, nil) else {
        throw NSError(domain: "IconExtract", code: 1)
    }
    CGImageDestinationAddImage(dest, cgImage, nil)
    if !CGImageDestinationFinalize(dest) {
        throw NSError(domain: "IconExtract", code: 2)
    }
}

func extractCellIcon(
    fullPremul: [UInt8],
    fullW: Int,
    fullH: Int,
    xStart: Int,
    yStart: Int,
    cellW: Int,
    cellH: Int,
    forDarkMode: Bool,
    canvasSize: Int = 128,
    targetBox: Double = 98.0
) -> CGImage? {
    // Find tight bounding box of non-transparent pixels in cell
    var minX = cellW, maxX = -1, minY = cellH, maxY = -1
    for cy in 0..<cellH {
        let gy = yStart + cy
        for cx in 0..<cellW {
            let gx = xStart + cx
            let a = fullPremul[(gy * fullW + gx) * 4 + 3]
            if a > 22 {
                if cx < minX { minX = cx }
                if cx > maxX { maxX = cx }
                if cy < minY { minY = cy }
                if cy > maxY { maxY = cy }
            }
        }
    }
    guard maxX >= minX, maxY >= minY else { return nil }

    let pad = 2
    let bx0 = max(0, minX - pad)
    let by0 = max(0, minY - pad)
    let bx1 = min(cellW - 1, maxX + pad)
    let by1 = min(cellH - 1, maxY + pad)
    let cropW = bx1 - bx0 + 1
    let cropH = by1 - by0 + 1

    var cropBuf = [UInt8](repeating: 0, count: cropW * cropH * 4)
    for y in 0..<cropH {
        let gy = yStart + by0 + y
        for x in 0..<cropW {
            let gx = xStart + bx0 + x
            let srcIdx = (gy * fullW + gx) * 4
            let dstIdx = (y * cropW + x) * 4
            let aByte = fullPremul[srcIdx + 3]
            if aByte == 0 { continue }
            let a = Double(aByte) / 255.0
            var r = min(1.0, (Double(fullPremul[srcIdx]) / 255.0) / a)
            var g = min(1.0, (Double(fullPremul[srcIdx + 1]) / 255.0) / a)
            var b = min(1.0, (Double(fullPremul[srcIdx + 2]) / 255.0) / a)

            if forDarkMode {
                // Lift deep indigo (#332DA8) to high-contrast luminous lavender-indigo (#A5B4FC) + vibrant cyan (#38E8FF)
                // so dark-mode macOS toolbars (#34353A) have crisp >4.8:1 contrast!
                r = 1.0 - (1.0 - r) * 0.46
                g = 1.0 - (1.0 - g) * 0.44
                b = min(1.0, 1.0 - (1.0 - b) * 0.25)
            }

            cropBuf[dstIdx]     = UInt8(clamping: Int((r * a * 255.0).rounded()))
            cropBuf[dstIdx + 1] = UInt8(clamping: Int((g * a * 255.0).rounded()))
            cropBuf[dstIdx + 2] = UInt8(clamping: Int((b * a * 255.0).rounded()))
            cropBuf[dstIdx + 3] = aByte
        }
    }

    let cs = CGColorSpaceCreateDeviceRGB()
    let bitmapInfo = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
    guard let cropCtx = CGContext(
        data: &cropBuf,
        width: cropW,
        height: cropH,
        bitsPerComponent: 8,
        bytesPerRow: cropW * 4,
        space: cs,
        bitmapInfo: bitmapInfo
    ), let cropCG = cropCtx.makeImage() else {
        return nil
    }

    // Equalize optical visual weight across square (`+`, `export`), wide (`</> `, `eye`, `sliders`), and tall (`<<`, `doc`) glyphs:
    // Normalize by geometric-mean area sqrt(W * H) = 90px, while capping height <= 92px and width <= 106px inside 128x128!
    let cw = Double(cropW)
    let ch = Double(cropH)
    let geomMean = sqrt(cw * ch)
    let scaleByArea = 90.0 / max(1.0, geomMean)
    let scaleByMaxW = 106.0 / max(1.0, cw)
    let scaleByMaxH = 92.0 / max(1.0, ch)
    let scale = min(scaleByArea, min(scaleByMaxW, scaleByMaxH))
    let drawW = max(1.0, (cw * scale).rounded())
    let drawH = max(1.0, (ch * scale).rounded())
    let ox = ((Double(canvasSize) - drawW) / 2.0).rounded()
    let oy = ((Double(canvasSize) - drawH) / 2.0).rounded()

    guard let outCtx = CGContext(
        data: nil,
        width: canvasSize,
        height: canvasSize,
        bitsPerComponent: 8,
        bytesPerRow: canvasSize * 4,
        space: cs,
        bitmapInfo: bitmapInfo
    ) else { return nil }

    outCtx.interpolationQuality = .high
    outCtx.draw(cropCG, in: CGRect(x: ox, y: oy, width: drawW, height: drawH))
    return outCtx.makeImage()
}

var lightIcons: [(String, CGImage)] = []
var darkIcons: [(String, CGImage)] = []

for sheet in sheets {
    guard let nsImg = NSImage(contentsOfFile: sheet.src),
          let cgImg = nsImg.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
        fatalError("Failed to load \(sheet.src)")
    }

    let w = cgImg.width
    let h = cgImg.height
    var raw = [UInt8](repeating: 255, count: w * h * 4)
    let cs = CGColorSpaceCreateDeviceRGB()
    let bitmapInfo = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
    guard let ctx = CGContext(data: &raw, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs, bitmapInfo: bitmapInfo) else {
        fatalError("Context failed")
    }
    ctx.draw(cgImg, in: CGRect(x: 0, y: 0, width: w, height: h))

    // Analytical white-background unmixing into premultiplied RGBA
    var unmixed = [UInt8](repeating: 0, count: w * h * 4)
    let whiteCeil = 0.962
    let fullInk = 0.76
    for i in 0..<(w * h) {
        let idx = i * 4
        let r = Double(raw[idx]) / 255.0
        let g = Double(raw[idx + 1]) / 255.0
        let b = Double(raw[idx + 2]) / 255.0
        let minC = min(r, min(g, b))
        let d = max(0.0, min(1.0, (whiteCeil - minC) / whiteCeil))
        var alpha = min(1.0, d / fullInk)
        if alpha < 0.048 { alpha = 0.0 }
        if alpha == 0.0 { continue }

        let fgR = max(0.0, min(1.0, (r - (1.0 - alpha)) / alpha))
        let fgG = max(0.0, min(1.0, (g - (1.0 - alpha)) / alpha))
        let fgB = max(0.0, min(1.0, (b - (1.0 - alpha)) / alpha))

        unmixed[idx]     = UInt8(clamping: Int((fgR * alpha * 255.0).rounded()))
        unmixed[idx + 1] = UInt8(clamping: Int((fgG * alpha * 255.0).rounded()))
        unmixed[idx + 2] = UInt8(clamping: Int((fgB * alpha * 255.0).rounded()))
        unmixed[idx + 3] = UInt8(clamping: Int((alpha * 255.0).rounded()))
    }

    let cellW = w / 3
    let cellH = h / 2
    for row in 0..<2 {
        for col in 0..<3 {
            let name = sheet.grid[row][col]
            let padX = Int(Double(cellW) * 0.045)
            let padY = Int(Double(cellH) * 0.045)
            let xs = col * cellW + padX
            let ys = row * cellH + padY
            let cw = cellW - padX * 2
            let ch = cellH - padY * 2

            if let lightCG = extractCellIcon(fullPremul: unmixed, fullW: w, fullH: h, xStart: xs, yStart: ys, cellW: cw, cellH: ch, forDarkMode: false),
               let darkCG = extractCellIcon(fullPremul: unmixed, fullW: w, fullH: h, xStart: xs, yStart: ys, cellW: cw, cellH: ch, forDarkMode: true) {
                try savePNG(lightCG, to: "\(outDir)/\(name).png")
                try savePNG(darkCG, to: "\(outDir)/\(name)-dark.png")
                lightIcons.append((name, lightCG))
                darkIcons.append((name, darkCG))
                print("Extracted \(name).png + \(name)-dark.png")
            }
        }
    }
}

// Render Light + Dark verification contact sheet
let cols = 6, rows = 4, tile = 92
let halfW = cols * tile + 32
let sheetH = rows * tile + 48
let cs = CGColorSpaceCreateDeviceRGB()
let bmInfo = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
if let vCtx = CGContext(data: nil, width: halfW * 2, height: sheetH, bitsPerComponent: 8, bytesPerRow: halfW * 2 * 4, space: cs, bitmapInfo: bmInfo) {
    vCtx.interpolationQuality = .high
    vCtx.setFillColor(CGColor(red: 0.96, green: 0.965, blue: 0.976, alpha: 1.0))
    vCtx.fill(CGRect(x: 0, y: 0, width: halfW, height: sheetH))
    vCtx.setFillColor(CGColor(red: 0.118, green: 0.125, blue: 0.157, alpha: 1.0))
    vCtx.fill(CGRect(x: halfW, y: 0, width: halfW, height: sheetH))

    for i in 0..<lightIcons.count {
        let r = i / cols
        let c = i % cols
        let lx = 16 + c * tile + (tile - 52) / 2
        let ly = sheetH - (24 + r * tile + (tile - 52) / 2) - 52
        vCtx.draw(lightIcons[i].1, in: CGRect(x: lx, y: ly, width: 52, height: 52))
        vCtx.draw(darkIcons[i].1, in: CGRect(x: halfW + lx, y: ly, width: 52, height: 52))
    }
    if let verifyCG = vCtx.makeImage() {
        try savePNG(verifyCG, to: "\(assetDir)/verified-contact-sheet.png")
        print("✅ Verification contact sheet generated!")
    }
}
