import AppKit
import Foundation
import MakiDuoCore
import UniformTypeIdentifiers
import WebKit

public enum ExportFormat: String, CaseIterable, Identifiable, Sendable {
    case pdf = "pdf"
    case html = "html"
    case png = "png"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .pdf: return "PDF"
        case .html: return "HTML"
        case .png: return "PNG"
        }
    }

    public var subtitle: String {
        switch self {
        case .pdf: return L10n.tr("export.format.pdf.subtitle")
        case .html: return L10n.tr("export.format.html.subtitle")
        case .png: return L10n.tr("export.format.png.subtitle")
        }
    }

    public var symbolName: String {
        switch self {
        case .pdf: return "doc.richtext"
        case .html: return "globe"
        case .png: return "photo"
        }
    }

    public var fileExtension: String { rawValue }

    public var utType: UTType {
        switch self {
        case .pdf: return .pdf
        case .html: return .html
        case .png: return .png
        }
    }
}

public enum PDFPaginationStyle: String, CaseIterable, Identifiable, Sendable {
    case continuousSinglePage = "continuous"
    case paginatedA4 = "a4"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .continuousSinglePage: return L10n.tr("export.pagination.continuous")
        case .paginatedA4: return L10n.tr("export.pagination.a4")
        }
    }
}

public enum ExportColorAppearance: String, CaseIterable, Identifiable, Sendable {
    case forceLightPaper = "light_paper"
    case matchCurrentWindow = "current"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .forceLightPaper: return L10n.tr("export.appearance.light")
        case .matchCurrentWindow: return L10n.tr("export.appearance.current")
        }
    }
}

public struct ExportOptions: Sendable {
    public var format: ExportFormat
    public var pdfPagination: PDFPaginationStyle
    public var colorAppearance: ExportColorAppearance
    public var themeSelectionID: String?
    public var includeTableOfContents: Bool
    public var openAfterExport: Bool

    public init(
        format: ExportFormat = .pdf,
        pdfPagination: PDFPaginationStyle = .continuousSinglePage,
        colorAppearance: ExportColorAppearance = .forceLightPaper,
        themeSelectionID: String? = nil,
        includeTableOfContents: Bool = false,
        openAfterExport: Bool = true
    ) {
        self.format = format
        self.pdfPagination = pdfPagination
        self.colorAppearance = colorAppearance
        self.themeSelectionID = themeSelectionID
        self.includeTableOfContents = includeTableOfContents
        self.openAfterExport = openAfterExport
    }
}

// MARK: - Dedicated Offscreen WebKit Export Engine (`DocumentExporter`)

@MainActor
public final class DocumentExporter: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    private static var activePrintCoordinators: [ObjectIdentifier: PrintCoordinator] = [:]

    private var activeWebView: WKWebView?
    private weak var activeSettings: AppSettingsStore?
    private var readyContinuation: CheckedContinuation<Void, Error>?
    private var readyTimeoutTask: Task<Void, Never>?

    private final class PrintCoordinator: NSObject {
        let exporter: DocumentExporter
        let onFinish: () -> Void

        init(exporter: DocumentExporter, onFinish: @escaping () -> Void) {
            self.exporter = exporter
            self.onFinish = onFinish
        }

        @objc func printOperationDidRun(
            _ printOperation: NSPrintOperation,
            success: Bool,
            contextInfo: UnsafeMutableRawPointer?
        ) {
            Task { @MainActor in
                self.exporter.teardown()
                self.onFinish()
            }
        }
    }

    public func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame,
              message.webView?.url?.scheme == "maki",
              message.webView?.url?.host == "bundle",
              let body = message.body as? [String: Any],
              let type = body["type"] as? String else { return }

        switch type {
        case "ready":
            completeReady(with: .success(()))

        case "renderPlantUML":
            guard let slotId = body["slotId"] as? String,
                  let code = body["code"] as? String,
                  let settings = activeSettings else { return }
            let mode = settings.plantUMLMode
            let cliPath = settings.detectedPlantUMLCLIPath
            let serverBase = settings.plantUMLCustomServerURL
            Task { [weak self] in
                let result = await PlantUMLRenderer.render(
                    code: code,
                    mode: mode,
                    cliPath: cliPath,
                    serverBase: serverBase
                )
                guard let self, let webView = self.activeWebView else { return }
                await PlantUMLRenderer.deliverResult(to: webView, slotId: slotId, svg: result.svg, error: result.err)
            }

        default:
            break
        }
    }

    public func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
    ) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.cancel)
            return
        }
        if url.scheme == "maki", url.host == "bundle" {
            decisionHandler(.allow)
        } else {
            decisionHandler(.cancel)
        }
    }

    public func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        completeReady(with: .failure(error))
    }

    public func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        completeReady(with: .failure(error))
    }

    public func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        completeReady(with: .failure(NSError(
            domain: "MakiDuoExport",
            code: 4,
            userInfo: [NSLocalizedDescriptionKey: L10n.tr("export.error.process_terminated")]
        )))
    }

    private func completeReady(with result: Result<Void, Error>) {
        readyTimeoutTask?.cancel()
        readyTimeoutTask = nil
        guard let cont = readyContinuation else { return }
        readyContinuation = nil
        cont.resume(with: result)
    }

    /// Opens standard macOS Save Panel and returns the chosen destination URL (or nil if cancelled)
    public static func chooseDestinationURL(
        session: DocumentSession,
        options: ExportOptions
    ) -> URL? {
        let baseName = ((session.displayTitle as NSString).deletingPathExtension)
        let cleanBase = baseName.isEmpty ? "architecture" : baseName

        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "\(cleanBase).\(options.format.fileExtension)"
        panel.allowedContentTypes = [options.format.utType]
        panel.prompt = L10n.tr("export.panel.prompt", options.format.title)

        guard panel.runModal() == .OK else {
            return nil
        }
        return panel.url
    }

    /// Exports directly to a previously chosen destination URL with toast & optional open
    public static func exportToDestination(
        session: DocumentSession,
        settings: AppSettingsStore,
        options: ExportOptions,
        destinationURL: URL
    ) async -> Error? {
        let exporter = DocumentExporter()
        do {
            try await exporter.export(
                session: session,
                settings: settings,
                options: options,
                destinationURL: destinationURL
            )
            session.showToast(L10n.tr("export.toast.success", destinationURL.lastPathComponent))
            if options.openAfterExport {
                NSWorkspace.shared.open(destinationURL)
            }
            return nil
        } catch {
            session.showToast(L10n.tr("export.toast.failed", error.localizedDescription))
            return error
        }
    }

    /// Prompts standard macOS Save Panel and exports the document in the chosen format
    public static func promptAndExport(
        session: DocumentSession,
        settings: AppSettingsStore,
        options: ExportOptions
    ) async -> Bool {
        guard let destURL = chooseDestinationURL(session: session, options: options) else {
            return false
        }
        session.showToast(L10n.tr("export.toast.exporting", options.format.title))
        let error = await exportToDestination(
            session: session,
            settings: settings,
            options: options,
            destinationURL: destURL
        )
        return error == nil
    }

    /// Opens native macOS Print Dialog (`⌘P`) with clean print layout
    public static func runPrintOperation(session: DocumentSession, settings: AppSettingsStore) async {
        let exporter = DocumentExporter()
        do {
            let options = ExportOptions(
                format: .pdf,
                pdfPagination: .paginatedA4,
                colorAppearance: .forceLightPaper,
                includeTableOfContents: false,
                openAfterExport: false
            )
            let (webView, _) = try await exporter.renderOffscreenSnapshot(session: session, settings: settings, options: options)
            let printInfo = NSPrintInfo.shared.copy() as! NSPrintInfo
            printInfo.horizontalPagination = .fit
            printInfo.verticalPagination = .automatic
            printInfo.topMargin = 36
            printInfo.bottomMargin = 36
            printInfo.leftMargin = 36
            printInfo.rightMargin = 36
            let op = webView.printOperation(with: printInfo)
            op.showsPrintPanel = true
            op.showsProgressPanel = true
            if let window = NSApp.mainWindow ?? NSApp.keyWindow {
                var coordKey: ObjectIdentifier?
                let coordinator = PrintCoordinator(exporter: exporter) {
                    if let key = coordKey {
                        activePrintCoordinators.removeValue(forKey: key)
                    }
                }
                let key = ObjectIdentifier(coordinator)
                coordKey = key
                activePrintCoordinators[key] = coordinator
                op.runModal(
                    for: window,
                    delegate: coordinator,
                    didRun: #selector(PrintCoordinator.printOperationDidRun(_:success:contextInfo:)),
                    contextInfo: nil
                )
            } else {
                op.run()
                exporter.teardown()
            }
        } catch {
            session.showToast(L10n.tr("export.toast.print_failed", error.localizedDescription))
            exporter.teardown()
        }
    }

    public func export(
        session: DocumentSession,
        settings: AppSettingsStore,
        options: ExportOptions,
        destinationURL: URL
    ) async throws {
        defer { teardown() }

        let (webView, meta) = try await renderOffscreenSnapshot(session: session, settings: settings, options: options)

        switch options.format {
        case .pdf:
            let pdfData = try await generatePDFData(webView: webView, meta: meta, pagination: options.pdfPagination)
            try pdfData.write(to: destinationURL, options: .atomic)

        case .html:
            let standaloneHTML = buildStandaloneSingleFileHTML(
                title: session.displayTitle,
                meta: meta,
                baseDirectoryURL: session.effectiveBaseDirectoryURL,
                additionalAllowedDirectories: [session.assetManager.stagingRootDirectory],
                settings: settings
            )
            try standaloneHTML.write(to: destinationURL, atomically: true, encoding: .utf8)

        case .png:
            let pngData = try await generateRetinaLongPNGData(webView: webView, meta: meta)
            try pngData.write(to: destinationURL, options: .atomic)
        }
    }

    // MARK: - Offscreen Rendering & Measurement

    private struct SnapshotMeta {
        let width: CGFloat
        let height: CGFloat
        let bodyHTML: String
        let themeAttr: String
        let isDark: Bool
        let backgroundHex: String
        let inlineStyleText: String
    }

    private func renderOffscreenSnapshot(
        session: DocumentSession,
        settings: AppSettingsStore,
        options: ExportOptions
    ) async throws -> (WKWebView, SnapshotMeta) {
        let exportWidth: CGFloat = max(840, CGFloat(settings.maxContentWidth) + 96)

        let config = WKWebViewConfiguration()
        let schemeHandler = MakiURLSchemeHandler()
        schemeHandler.updateAllowedDirectories(
            baseDirectoryURL: session.effectiveBaseDirectoryURL,
            additionalDirectories: [session.assetManager.stagingRootDirectory]
        )
        config.setURLSchemeHandler(schemeHandler, forURLScheme: "maki")
        let ucc = WKUserContentController()
        ucc.add(self, name: "makiBridge")
        config.userContentController = ucc

        let webView = WKWebView(frame: NSRect(x: 0, y: 0, width: exportWidth, height: 100), configuration: config)
        webView.navigationDelegate = self
        self.activeWebView = webView
        self.activeSettings = settings

        let isWindowDark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let chosenSelectionID = options.themeSelectionID ?? settings.selectedThemeID
        let baseResolved = settings.resolveTheme(selectionID: chosenSelectionID)
        let exportDark: Bool
        let resolvedTheme: ResolvedThemeStyle
        switch options.colorAppearance {
        case .forceLightPaper:
            exportDark = false
            resolvedTheme = baseResolved.forceDark
                ? settings.resolveTheme(selectionID: PreviewTheme.typoraClean.rawValue)
                : baseResolved
            webView.appearance = NSAppearance(named: .aqua)
        case .matchCurrentWindow:
            resolvedTheme = baseResolved
            exportDark = resolvedTheme.effectiveDark(windowIsDark: isWindowDark)
        }

        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            self.readyContinuation = cont
            self.readyTimeoutTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 15_000_000_000)
                guard !Task.isCancelled else { return }
                self?.completeReady(with: .failure(NSError(
                    domain: "MakiDuoExport",
                    code: 5,
                    userInfo: [NSLocalizedDescriptionKey: L10n.tr("export.error.init_timeout")]
                )))
            }
            if let url = URL(string: "maki://bundle/preview.html") {
                webView.load(URLRequest(url: url))
            } else {
                self.completeReady(with: .failure(NSError(
                    domain: "MakiDuoExport",
                    code: 6,
                    userInfo: [NSLocalizedDescriptionKey: L10n.tr("export.error.invalid_template_url")]
                )))
            }
        }

        let finalMarkdown: String
        if options.includeTableOfContents && !session.analysis.outline.isEmpty {
            let tocLines = session.analysis.outline.map { item -> String in
                let indent = String(repeating: "  ", count: max(0, item.level - 1))
                return "\(indent)- [\(item.title)](#\(item.slug))"
            }.joined(separator: "\n")
            finalMarkdown = "## \(L10n.tr("export.toc_heading"))\n\n\(tocLines)\n\n---\n\n\(session.markdownText)"
        } else {
            finalMarkdown = session.markdownText
        }

        var exportConfig: [String: Any] = [
            "theme": resolvedTheme.dataThemeAttr,
            "forceDark": exportDark ? resolvedTheme.forceDark : false,
            "isDark": exportDark,
            "customCSS": resolvedTheme.injectedCSS,
            "fontSize": settings.editorFontSize,
            "lineHeight": settings.lineHeightMultiple,
            "maxWidth": settings.maxContentWidth,
            "baseDir": session.effectiveBaseDirectoryURL.path,
            "enableKaTeX": settings.enableKaTeX,
            "enableMermaid": settings.enableMermaid,
            "enableGraphviz": settings.enableGraphviz,
            "enableMarkmap": settings.enableMarkmap,
            "enableNomnoml": settings.enableNomnoml,
            "plantUMLMode": settings.plantUMLMode.displayName,
            "plantUMLServer": settings.plantUMLCustomServerURL,
            "i18n": MakiPreviewWebView.localizedPreviewStrings()
        ]
        if let accent = resolvedTheme.accentHex(isDark: exportDark) {
            exportConfig["diagramAccent"] = accent
            exportConfig["diagramCanvas"] = resolvedTheme.backgroundHex(isDark: exportDark)
        }
        let payload: [String: Any] = [
            "markdown": finalMarkdown,
            "config": exportConfig
        ]

        let jsonData = try JSONSerialization.data(withJSONObject: payload)
        let jsonStr = String(data: jsonData, encoding: .utf8) ?? "{}"

        let rawResult: Any = try await withCheckedThrowingContinuation { continuation in
            webView.callAsyncJavaScript(
                "return await window.prepareMakiExport(JSON.parse(jsonStr));",
                arguments: ["jsonStr": jsonStr],
                in: nil,
                in: .page
            ) { result in
                continuation.resume(with: result)
            }
        }

        guard let dict = rawResult as? [String: Any] else {
            throw NSError(domain: "MakiDuoExport", code: 1, userInfo: [NSLocalizedDescriptionKey: L10n.tr("export.error.snapshot_size")])
        }

        let measuredWidth = CGFloat((dict["width"] as? Double) ?? Double(exportWidth))
        let measuredHeight = max(240, CGFloat((dict["height"] as? Double) ?? 900))
        let bodyHTML = (dict["bodyHTML"] as? String) ?? ""
        let themeAttr = (dict["themeAttr"] as? String) ?? resolvedTheme.dataThemeAttr
        let darkAttr = (dict["darkAttr"] as? String) ?? "false"
        let inlineStyle = (dict["inlineStyleText"] as? String) ?? ""
        let rawComputedBg = (dict["computedBackgroundHex"] as? String) ?? ""
        let resolvedBgHex = ThemeColorPalette.isValidHex(rawComputedBg)
            ? rawComputedBg
            : resolvedTheme.backgroundHex(isDark: darkAttr == "true")

        let finalWidth = max(exportWidth, measuredWidth)
        webView.setFrameSize(NSSize(width: finalWidth, height: measuredHeight))
        try? await Task.sleep(nanoseconds: 100_000_000)

        let meta = SnapshotMeta(
            width: finalWidth,
            height: measuredHeight,
            bodyHTML: bodyHTML,
            themeAttr: themeAttr,
            isDark: darkAttr == "true",
            backgroundHex: resolvedBgHex,
            inlineStyleText: inlineStyle
        )
        return (webView, meta)
    }

    // MARK: - 1. Vector PDF Generator (Continuous Single-Page OR A4 Paginated)

    private func generatePDFData(webView: WKWebView, meta: SnapshotMeta, pagination: PDFPaginationStyle) async throws -> Data {
        switch pagination {
        case .continuousSinglePage:
            let pdfConfig = WKPDFConfiguration()
            pdfConfig.rect = CGRect(x: 0, y: 0, width: meta.width, height: meta.height)
            return try await webView.pdf(configuration: pdfConfig)

        case .paginatedA4:
            // Slice continuous vector PDF cleanly into A4-proportioned pages (595 x 842 pt aspect ratio at full width)
            let fullConfig = WKPDFConfiguration()
            fullConfig.rect = CGRect(x: 0, y: 0, width: meta.width, height: meta.height)
            let continuousData = try await webView.pdf(configuration: fullConfig)
            guard let provider = CGDataProvider(data: continuousData as CFData),
                  let srcDoc = CGPDFDocument(provider),
                  let srcPage = srcDoc.page(at: 1) else {
                return continuousData
            }

            let srcBox = srcPage.getBoxRect(.mediaBox)
            let pageW: CGFloat = 595.28 // Standard A4 width in pt
            let pageH: CGFloat = 841.89 // Standard A4 height in pt
            let margin: CGFloat = 28.0
            let printableW = pageW - margin * 2
            let printableH = pageH - margin * 2
            let scale = printableW / max(1, srcBox.width)
            let sliceSrcH = printableH / scale

            let totalPages = max(1, Int(ceil(srcBox.height / sliceSrcH)))
            let outData = NSMutableData()
            var mediaBox = CGRect(x: 0, y: 0, width: pageW, height: pageH)
            guard let consumer = CGDataConsumer(data: outData as CFMutableData),
                  let pdfCtx = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
                return continuousData
            }

            let bgColor: CGColor
            if let rgb = ThemeColorPalette.rgbComponents(from: meta.backgroundHex) {
                bgColor = CGColor(red: rgb.r, green: rgb.g, blue: rgb.b, alpha: 1.0)
            } else {
                bgColor = meta.isDark
                    ? CGColor(red: 0.094, green: 0.102, blue: 0.125, alpha: 1.0)
                    : CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0)
            }

            for pageIndex in 0..<totalPages {
                pdfCtx.beginPDFPage(nil)
                pdfCtx.setFillColor(bgColor)
                pdfCtx.fill(mediaBox)

                pdfCtx.saveGState()
                pdfCtx.clip(to: CGRect(x: margin, y: margin, width: printableW, height: printableH))
                // CGPDF origin is bottom-left: top of document is at `srcBox.height`
                let topInSrc = srcBox.height - CGFloat(pageIndex) * sliceSrcH
                let bottomInSrc = topInSrc - sliceSrcH
                pdfCtx.translateBy(x: margin, y: margin - bottomInSrc * scale)
                pdfCtx.scaleBy(x: scale, y: scale)
                pdfCtx.drawPDFPage(srcPage)
                pdfCtx.restoreGState()

                pdfCtx.endPDFPage()
            }
            pdfCtx.closePDF()
            return outData as Data
        }
    }

    // MARK: - 2. Self-Contained Offline Single-File HTML Generator (Inlines SVG, KaTeX Fonts, & Local Images!)

    private func buildStandaloneSingleFileHTML(
        title: String,
        meta: SnapshotMeta,
        baseDirectoryURL: URL,
        additionalAllowedDirectories: [URL],
        settings: AppSettingsStore
    ) -> String {
        let assetsDir = MakiResourceLocator.previewAssetsDirectory()

        // 1. Inline KaTeX CSS + Base64 `.woff2` math fonts so formulas work 100% offline anywhere!
        var katexCSS = ""
        if let dir = assetsDir,
           let rawKatex = try? String(contentsOf: dir.appendingPathComponent("katex.min.css"), encoding: .utf8) {
            let katexNotice = "/*! KaTeX v0.16.11 (MIT License) & KaTeX Fonts (SIL Open Font License 1.1) | Copyright (c) 2013-2020 Khan Academy | https://github.com/KaTeX/KaTeX */\n"
            katexCSS = katexNotice + rawKatex.replacingOccurrences(
                of: #"url\(fonts/([^)]+\.woff2)\)\s*format\(['"]woff2['"]\)"#,
                with: "url(fonts/$1) format(\"woff2\")",
                options: .regularExpression
            )
            if let fontsDir = try? FileManager.default.contentsOfDirectory(at: dir.appendingPathComponent("fonts"), includingPropertiesForKeys: nil) {
                for fontURL in fontsDir where fontURL.pathExtension.lowercased() == "woff2" {
                    if let fontData = try? Data(contentsOf: fontURL) {
                        let b64 = fontData.base64EncodedString()
                        katexCSS = katexCSS.replacingOccurrences(
                            of: "fonts/\(fontURL.lastPathComponent)",
                            with: "data:font/woff2;base64,\(b64)"
                        )
                    }
                }
            }
        }

        // 2. Inline active Highlight.js theme CSS
        let hljsFile = meta.isDark ? "hljs-dark.min.css" : "hljs-light.min.css"
        let rawHljsCSS = (assetsDir.flatMap { try? String(contentsOf: $0.appendingPathComponent(hljsFile), encoding: .utf8) }) ?? ""
        let hljsCSS = rawHljsCSS.isEmpty
            ? ""
            : "/*! Highlight.js v11.10.0 (BSD-3-Clause) | (c) 2006-2024 Josh Goebel & contributors | Primer GitHub Syntax (MIT) */\n" + rawHljsCSS

        // 3. Replace all `maki://local/?path=...&base=...` image URLs with inline Base64 data URIs!
        var bodyWithInlinedImages = meta.bodyHTML
        if let regex = try? NSRegularExpression(pattern: #"src="maki://local/\?([^"]+)""#) {
            let nsBody = bodyWithInlinedImages as NSString
            let matches = regex.matches(in: bodyWithInlinedImages, range: NSRange(location: 0, length: nsBody.length)).reversed()
            for match in matches {
                let rawQueryStr = nsBody.substring(with: match.range(at: 1))
                let queryStr = rawQueryStr.replacingOccurrences(of: "&amp;", with: "&")
                if let comps = URLComponents(string: "maki://local/?\(queryStr)"),
                   let rawPath = comps.queryItems?.first(where: { $0.name == "path" })?.value {
                    if let fileURL = PreviewSecurityPolicy.resolveScopedLocalImageURL(
                        rawPath: rawPath,
                        baseDirectoryURL: baseDirectoryURL,
                        additionalAllowedDirectories: additionalAllowedDirectories
                    ),
                    let rawData = try? Data(contentsOf: fileURL),
                    PreviewSecurityPolicy.isValidImagePayload(rawData, fileExtension: fileURL.pathExtension) {
                        let ext = fileURL.pathExtension.lowercased()
                        let imgData = (ext == "svg") ? (PreviewSecurityPolicy.sanitizeSVGData(rawData) ?? Data()) : rawData
                        guard !imgData.isEmpty else { continue }
                        let mime: String = {
                            switch ext {
                            case "jpg", "jpeg": return "image/jpeg"
                            case "gif": return "image/gif"
                            case "webp": return "image/webp"
                            case "svg": return "image/svg+xml"
                            case "bmp": return "image/bmp"
                            case "avif": return "image/avif"
                            case "heic", "heif": return "image/heic"
                            case "tiff", "tif": return "image/tiff"
                            case "ico": return "image/x-icon"
                            default: return "image/png"
                            }
                        }()
                        let dataURI = "src=\"data:\(mime);base64,\(imgData.base64EncodedString())\""
                        bodyWithInlinedImages = (bodyWithInlinedImages as NSString).replacingCharacters(in: match.range, with: dataURI)
                    }
                }
            }
        }

        let cleanTitle = title.replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
        let darkStr = meta.isDark ? "true" : "false"
        let htmlLang = settings.resolvedLanguage.htmlLang

        return """
        <!DOCTYPE html>
        <html lang="\(htmlLang)" class="maki-export-clean" data-theme="\(meta.themeAttr)" data-dark="\(darkStr)" style="--base-size:\(Int(settings.editorFontSize))px;--line-height:\(settings.lineHeightMultiple);--max-width:\(Int(settings.maxContentWidth))px;">
        <head>
        <meta charset="UTF-8">
        <meta name="viewport" content="width=device-width, initial-scale=1.0">
        <meta name="generator" content="Maki Duo for macOS">
        <title>\(cleanTitle)</title>
        <style>\(katexCSS)</style>
        <style>\(hljsCSS)</style>
        <style>\(meta.inlineStyleText)</style>
        <style>
          .maki-diagram-stage { cursor: zoom-in; }
          #standalone-zoom-modal {
            display: none; position: fixed; inset: 0; z-index: 9999;
            background: rgba(15, 23, 42, 0.82); backdrop-filter: blur(8px);
            align-items: center; justify-content: center; padding: 28px; cursor: zoom-out;
          }
          #standalone-zoom-modal.open { display: flex; }
          #standalone-zoom-inner {
            background: var(--bg); border: 1px solid var(--border); border-radius: 12px;
            padding: 24px; max-width: 95vw; max-height: 92vh; overflow: auto;
          }
          #standalone-zoom-inner svg { width: auto !important; max-width: none !important; height: auto !important; }
        </style>
        </head>
        <body>
          <main id="doc-container">\(bodyWithInlinedImages)</main>
          <div id="standalone-zoom-modal" onclick="this.classList.remove('open')">
            <div id="standalone-zoom-inner"></div>
          </div>
          <script>
            document.querySelectorAll('.maki-diagram-stage').forEach(st => {
              st.addEventListener('click', () => {
                const svg = st.querySelector('svg');
                if (!svg) return;
                const inner = document.getElementById('standalone-zoom-inner');
                inner.innerHTML = '';
                inner.appendChild(svg.cloneNode(true));
                document.getElementById('standalone-zoom-modal').classList.add('open');
              });
            });
            window.addEventListener('keydown', e => {
              if (e.key === 'Escape') document.getElementById('standalone-zoom-modal').classList.remove('open');
            });
          </script>
        </body>
        </html>
        """
    }

    // MARK: - 3. Tiled 2x Retina Long-Image PNG Generator (Bypasses 8192px Metal Texture Limit!)

    private func generateRetinaLongPNGData(webView: WKWebView, meta: SnapshotMeta) async throws -> Data {
        let totalW = Int(ceil(meta.width))
        let totalH = Int(ceil(meta.height))
        let scale = 2
        let pixelW = totalW * scale
        let pixelH = totalH * scale

        guard let combinedRep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelW,
            pixelsHigh: pixelH,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            throw NSError(domain: "MakiDuoExport", code: 2, userInfo: [NSLocalizedDescriptionKey: L10n.tr("export.error.png_canvas")])
        }

        // Capture in 2400pt vertical tiles so ultra-long 15,000px documents never hit GPU texture size caps
        let backingScale = max(1.0, NSScreen.main?.backingScaleFactor ?? 2.0)
        let targetSnapshotWidth = Double(totalW) * (Double(scale) / backingScale)
        let tilePtHeight = 2400
        var offsetY = 0
        var tiles: [(yPt: Int, hPt: Int, image: NSImage)] = []

        while offsetY < totalH {
            let sliceH = min(tilePtHeight, totalH - offsetY)
            let snapConfig = WKSnapshotConfiguration()
            snapConfig.rect = CGRect(x: 0, y: CGFloat(offsetY), width: CGFloat(totalW), height: CGFloat(sliceH))
            snapConfig.snapshotWidth = NSNumber(value: targetSnapshotWidth)
            let img = try await webView.takeSnapshot(configuration: snapConfig)
            tiles.append((offsetY, sliceH, img))
            offsetY += sliceH
        }

        NSGraphicsContext.saveGraphicsState()
        if let ctx = NSGraphicsContext(bitmapImageRep: combinedRep) {
            NSGraphicsContext.current = ctx
            let cg = ctx.cgContext
            cg.interpolationQuality = .high
            for tile in tiles {
                // Unflipped bitmap coordinates: y=0 is bottom
                let destYPx = pixelH - (tile.yPt + tile.hPt) * scale
                let destRect = NSRect(x: 0, y: destYPx, width: pixelW, height: tile.hPt * scale)
                tile.image.draw(in: destRect)
            }
        }
        NSGraphicsContext.restoreGraphicsState()

        guard let pngData = combinedRep.representation(using: .png, properties: [:]) else {
            throw NSError(domain: "MakiDuoExport", code: 3, userInfo: [NSLocalizedDescriptionKey: L10n.tr("export.error.png_encode")])
        }
        return pngData
    }

    private func teardown() {
        readyTimeoutTask?.cancel()
        readyTimeoutTask = nil
        readyContinuation = nil
        activeSettings = nil
        activeWebView?.navigationDelegate = nil
        activeWebView?.configuration.userContentController.removeScriptMessageHandler(forName: "makiBridge")
        activeWebView = nil
    }
}
