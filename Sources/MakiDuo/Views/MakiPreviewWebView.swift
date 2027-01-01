import AppKit
import Foundation
import MakiDuoCore
import SwiftUI
import WebKit

// MARK: - Resource Bundle Helper (Works in both `swift run` SPM Bundle.module and packaged `.app/Contents/Resources`)

enum MakiResourceLocator {
    static func previewAssetsDirectory() -> URL? {
        if let appRes = Bundle.main.resourceURL?.appendingPathComponent("PreviewAssets"),
           FileManager.default.fileExists(atPath: appRes.path) {
            return appRes
        }
        if let spmRes = Bundle.module.url(forResource: "PreviewAssets", withExtension: nil),
           FileManager.default.fileExists(atPath: spmRes.path) {
            return spmRes
        }
        return nil
    }

    static func customIconsDirectory() -> URL? {
        if let appRes = Bundle.main.resourceURL?.appendingPathComponent("CustomIcons"),
           FileManager.default.fileExists(atPath: appRes.path) {
            return appRes
        }
        if let spmRes = Bundle.module.url(forResource: "CustomIcons", withExtension: nil),
           FileManager.default.fileExists(atPath: spmRes.path) {
            return spmRes
        }
        return nil
    }
}

// MARK: - Custom `maki://` WKURLSchemeHandler (Serves Offline Bundle Assets & Cross-Directory Local Images)

@MainActor
final class MakiURLSchemeHandler: NSObject, WKURLSchemeHandler {
    private let imageQueue = OperationQueue()
    private var imageLoads: [ObjectIdentifier: Operation] = [:]
    private var allowedBaseDirectoryURL: URL?
    private var additionalAllowedDirectories: [URL] = []

    override init() {
        super.init()
        imageQueue.maxConcurrentOperationCount = 4
        imageQueue.qualityOfService = .userInitiated
    }

    func updateAllowedDirectories(baseDirectoryURL: URL?, additionalDirectories: [URL] = []) {
        self.allowedBaseDirectoryURL = baseDirectoryURL
        self.additionalAllowedDirectories = additionalDirectories
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: any WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url else {
            urlSchemeTask.didFailWithError(URLError(.badURL))
            return
        }

        let host = url.host ?? ""
        if host == "bundle" {
            serveBundledAsset(url: url, task: urlSchemeTask)
        } else if host == "local" {
            serveLocalDocumentAsset(url: url, task: urlSchemeTask)
        } else {
            urlSchemeTask.didFailWithError(URLError(.fileDoesNotExist))
        }
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: any WKURLSchemeTask) {
        imageLoads.removeValue(forKey: ObjectIdentifier(urlSchemeTask))?.cancel()
    }

    private func serveBundledAsset(url: URL, task: any WKURLSchemeTask) {
        guard let assetsDir = MakiResourceLocator.previewAssetsDirectory() else {
            task.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        let relativePath = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let resolvedAssetsRoot = assetsDir.standardizedFileURL.resolvingSymlinksInPath()
        let fileURL = resolvedAssetsRoot.appendingPathComponent(relativePath).standardizedFileURL.resolvingSymlinksInPath()
        let rootPrefix = resolvedAssetsRoot.path.hasSuffix("/") ? resolvedAssetsRoot.path : (resolvedAssetsRoot.path + "/")
        // Prevent path or symlink traversal outside PreviewAssets
        guard fileURL.path.hasPrefix(rootPrefix),
              let data = try? Data(contentsOf: fileURL) else {
            task.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        respond(
            task: task,
            url: url,
            data: data,
            mimeType: mimeType(for: fileURL.pathExtension),
            cacheControl: "private, max-age=3600"
        )
    }

    private func serveLocalDocumentAsset(url: URL, task: any WKURLSchemeTask) {
        guard let comps = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            task.didFailWithError(URLError(.badURL))
            return
        }
        let rawPath = comps.queryItems?.first(where: { $0.name == "path" })?.value ?? ""
        guard !rawPath.isEmpty else {
            task.didFailWithError(URLError(.fileDoesNotExist))
            return
        }

        let baseDirSnapshot = self.allowedBaseDirectoryURL
        let extraDirsSnapshot = self.additionalAllowedDirectories

        // Resolving a path or opening an image may wait for a macOS permission prompt.
        // Keep both off the UI thread and deliver only to a still-active WebKit task.
        let id = ObjectIdentifier(task)
        let complete: @MainActor @Sendable (URL?, Data?, String?) -> Void = { [weak self] fileURL, data, etag in
            guard let self, self.imageLoads.removeValue(forKey: id) != nil else { return }
            guard let fileURL, let data else {
                task.didFailWithError(URLError(.noPermissionsToReadFile))
                return
            }
            self.respond(
                task: task,
                url: url,
                data: data,
                mimeType: self.mimeType(for: fileURL.pathExtension),
                cacheControl: "private, max-age=30",
                etag: etag
            )
        }
        let operation = BlockOperation {
            guard let fileURL = PreviewSecurityPolicy.resolveScopedLocalImageURL(
                rawPath: rawPath,
                baseDirectoryURL: baseDirSnapshot,
                additionalAllowedDirectories: extraDirsSnapshot
            ),
            let rawData = try? Data(contentsOf: fileURL),
            PreviewSecurityPolicy.isValidImagePayload(rawData, fileExtension: fileURL.pathExtension) else {
                DispatchQueue.main.async { complete(nil, nil, nil) }
                return
            }

            let ext = fileURL.pathExtension.lowercased()
            let finalData: Data?
            if ext == "svg" {
                finalData = PreviewSecurityPolicy.sanitizeSVGData(rawData)
            } else {
                finalData = rawData
            }
            let mtime = (try? fileURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate?.timeIntervalSince1970) ?? 0
            let etag = "\"\(Int64(mtime * 1000))-\(rawData.count)\""
            DispatchQueue.main.async { complete(fileURL, finalData, etag) }
        }
        imageLoads[id] = operation
        imageQueue.addOperation(operation)
    }

    private func respond(
        task: any WKURLSchemeTask,
        url: URL,
        data: Data,
        mimeType: String,
        cacheControl: String,
        etag: String? = nil
    ) {
        var headers: [String: String] = [
            "Content-Type": mimeType,
            "Content-Length": "\(data.count)",
            "Cache-Control": cacheControl,
            "X-Content-Type-Options": "nosniff"
        ]
        if let etag {
            headers["ETag"] = etag
        }
        if let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers) {
            task.didReceive(response)
        }
        task.didReceive(data)
        task.didFinish()
    }

    private func mimeType(for ext: String) -> String {
        switch ext.lowercased() {
        case "html": return "text/html; charset=utf-8"
        case "js", "mjs": return "application/javascript; charset=utf-8"
        case "css": return "text/css; charset=utf-8"
        case "woff2": return "font/woff2"
        case "woff": return "font/woff"
        case "ttf": return "font/ttf"
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "gif": return "image/gif"
        case "webp": return "image/webp"
        case "svg": return "image/svg+xml"
        case "heic", "heif": return "image/heic"
        case "avif": return "image/avif"
        case "bmp": return "image/bmp"
        case "tiff", "tif": return "image/tiff"
        case "ico": return "image/x-icon"
        default: return "application/octet-stream"
        }
    }
}

// MARK: - Custom WKWebView Subclass (Routes Preview-Mode ⌘Z / ⇧⌘Z Undo/Redo When Not Inside an Active Text Editor)

@MainActor
final class MakiPreviewWKWebView: WKWebView {
    var isInlineTextEditingActive: Bool = false
    var canPerformPreviewUndo: (() -> Bool)?
    var canPerformPreviewRedo: (() -> Bool)?
    var onPerformPreviewUndo: (() -> Void)?
    var onPerformPreviewRedo: (() -> Void)?

    override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(undo(_:)) {
            if !isInlineTextEditingActive && (canPerformPreviewUndo?() == true) {
                return true
            }
            return super.validateUserInterfaceItem(item)
        }
        if item.action == #selector(redo(_:)) {
            if !isInlineTextEditingActive && (canPerformPreviewRedo?() == true) {
                return true
            }
            return super.validateUserInterfaceItem(item)
        }
        return super.validateUserInterfaceItem(item)
    }

    @objc func undo(_ sender: Any?) {
        if !isInlineTextEditingActive && (canPerformPreviewUndo?() == true) {
            onPerformPreviewUndo?()
        }
    }

    @objc func redo(_ sender: Any?) {
        if !isInlineTextEditingActive && (canPerformPreviewRedo?() == true) {
            onPerformPreviewRedo?()
        }
    }
}

// MARK: - SwiftUI WKWebView Wrapper (`MakiPreviewWebView`)

public struct MakiPreviewWebView: NSViewRepresentable {
    public var session: DocumentSession
    public var settings: AppSettingsStore
    public var isAuxiliaryPreview: Bool = false
    public var onOpenMarkdownInNewWindow: ((URL) -> Void)?

    // Observed properties
    private var markdownRevision: UInt64 { session.markdownRevision }
    private var aiPreviewRevision: UInt64 { session.aiPreviewRevision }
    private var viewMode: EditorViewMode { session.viewMode }
    private var previewInlineFormatToken: Int { session.previewInlineFormatToken }
    private var baseDirPath: String { session.effectiveBaseDirectoryURL.path }
    private var scrollLine: Double { session.topVisibleLine }
    private var jumpToken: Int { session.jumpRequestToken }
    private var findHighlightRev: Int { session.findHighlightRevision }
    private var findScrollToken: Int { session.findScrollRequestToken }
    private var selectedThemeID: String { settings.selectedThemeID }
    private var themeRevision: Int { settings.themeRevision }
    private var fontSize: Double { settings.editorFontSize }
    private var lineHeight: Double { settings.lineHeightMultiple }
    private var maxWidth: Double { settings.maxContentWidth }
    private var syncScroll: Bool { settings.syncScrollEnabled }
    private var enableKaTeX: Bool { settings.enableKaTeX }
    private var enableMermaid: Bool { settings.enableMermaid }
    private var enableGraphviz: Bool { settings.enableGraphviz }
    private var enableMarkmap: Bool { settings.enableMarkmap }
    private var enableNomnoml: Bool { settings.enableNomnoml }
    private var plantUMLMode: PlantUMLRenderMode { settings.plantUMLMode }
    private var plantUMLServer: String { settings.plantUMLCustomServerURL }
    private var enableTableInlineEdit: Bool { settings.previewTableInlineEditEnabled }
    private var enableBlockInlineEdit: Bool {
        !isAuxiliaryPreview && viewMode == .previewOnly && !session.isShowingAICandidatePreview
    }
    private var enableAI: Bool { settings.aiConfig.isEnabled }
    private var languageRevision: Int { settings.languageRevision }

    static func localizedPreviewStrings() -> [String: String] {
        [
            "lightboxTitle": L10n.tr("preview.lightbox_title"),
            "close": L10n.tr("preview.close"),
            "zoomOut": L10n.tr("preview.zoom_out"),
            "zoomIn": L10n.tr("preview.zoom_in"),
            "fullscreen": L10n.tr("preview.fullscreen"),
            "source": L10n.tr("preview.source"),
            "locate": L10n.tr("preview.locate"),
            "aiEdit": L10n.tr("preview.ai_edit"),
            "aiEditTip": L10n.tr("preview.ai_edit_tip"),
            "aiRepair": L10n.tr("preview.ai_repair"),
            "aiRepairTip": L10n.tr("preview.ai_repair_tip"),
            "aiCandidateBanner": L10n.tr("preview.ai_candidate_banner"),
            "copy": L10n.tr("preview.copy"),
            "copied": L10n.tr("preview.copied"),
            "addRow": L10n.tr("preview.table.add_row"),
            "addRowTip": L10n.tr("preview.table.add_row_tip"),
            "delRow": L10n.tr("preview.table.del_row"),
            "delRowTip": L10n.tr("preview.table.del_row_tip"),
            "moveUpTip": L10n.tr("preview.table.move_up_tip"),
            "moveDownTip": L10n.tr("preview.table.move_down_tip"),
            "addCol": L10n.tr("preview.table.add_col"),
            "addColTip": L10n.tr("preview.table.add_col_tip"),
            "colPrefix": L10n.tr("preview.table.col_prefix"),
            "delCol": L10n.tr("preview.table.del_col"),
            "delColTip": L10n.tr("preview.table.del_col_tip"),
            "alignLeft": L10n.tr("preview.table.align_left"),
            "alignLeftTip": L10n.tr("preview.table.align_left_tip"),
            "alignCenter": L10n.tr("preview.table.align_center"),
            "alignCenterTip": L10n.tr("preview.table.align_center_tip"),
            "alignRight": L10n.tr("preview.table.align_right"),
            "alignRightTip": L10n.tr("preview.table.align_right_tip"),
            "editModal": L10n.tr("preview.table.edit_modal"),
            "editModalTip": L10n.tr("preview.table.edit_modal_tip"),
            "sourceTip": L10n.tr("preview.table.source_tip"),
            "markmapRoot": L10n.tr("preview.markmap_default_root"),
            "plantumlRendering": L10n.tr("preview.plantuml_rendering", "%@"),
            "diagramStalePrefix": L10n.tr("preview.diagram_stale_prefix"),
            "diagramWaiting": L10n.tr("preview.diagram_waiting"),
            "diagramSyntaxPrefix": L10n.tr("preview.diagram_syntax_prefix"),
            "plantumlNotFound": L10n.tr("preview.plantuml_not_found"),
            "invalidRegex": L10n.tr("preview.invalid_regex"),
            "editBlock": L10n.tr("preview.block_edit.edit"),
            "editBlockTip": L10n.tr("preview.block_edit.edit_tip"),
            "editDone": L10n.tr("preview.block_edit.done"),
            "editCancel": L10n.tr("preview.block_edit.cancel"),
            "appendBlockPlaceholder": L10n.tr("preview.block_edit.append_placeholder"),
            "newBlockTag": L10n.tr("preview.block_edit.new_block"),
            "editTextareaPlaceholder": L10n.tr("preview.block_edit.textarea_placeholder")
        ]
    }

    private func isDark(in context: Context) -> Bool {
        let resolved = settings.resolvedActiveTheme
        let windowDark: Bool
        switch settings.appearanceMode {
        case .system: windowDark = context.environment.colorScheme == .dark
        case .dark: windowDark = true
        case .light: windowDark = false
        }
        return resolved.effectiveDark(windowIsDark: windowDark)
    }

    public init(
        session: DocumentSession,
        settings: AppSettingsStore,
        isAuxiliaryPreview: Bool = false,
        onOpenMarkdownInNewWindow: ((URL) -> Void)? = nil
    ) {
        self.session = session
        self.settings = settings
        self.isAuxiliaryPreview = isAuxiliaryPreview
        self.onOpenMarkdownInNewWindow = onOpenMarkdownInNewWindow
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(
            session: session,
            settings: settings,
            isAuxiliaryPreview: isAuxiliaryPreview,
            onOpenMarkdownInNewWindow: onOpenMarkdownInNewWindow
        )
    }

    public func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        let schemeHandler = MakiURLSchemeHandler()
        schemeHandler.updateAllowedDirectories(
            baseDirectoryURL: session.effectiveBaseDirectoryURL,
            additionalDirectories: [session.assetManager.stagingRootDirectory]
        )
        context.coordinator.schemeHandler = schemeHandler
        config.setURLSchemeHandler(schemeHandler, forURLScheme: "maki")
        let contentController = WKUserContentController()
        // Apply the initial palette before WebKit can paint the shell or load diagram scripts.
        let resolved = settings.resolvedActiveTheme
        let dark = isDark(in: context)
        context.coordinator.isDark = dark
        let escapedTheme = resolved.dataThemeAttr
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "'", with: "\\'")
        contentController.addUserScript(WKUserScript(source: """
            document.documentElement.dataset.dark = '\(dark)';
            document.documentElement.dataset.theme = '\(escapedTheme)';
            """, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        contentController.add(LeakSafeScriptHandler(delegate: context.coordinator), name: "makiBridge")
        config.userContentController = contentController

        let webView = MakiPreviewWKWebView(frame: .zero, configuration: config)
        webView.setValue(false, forKey: "drawsBackground")
        webView.navigationDelegate = context.coordinator
        configureUndoHooks(on: webView, coordinator: context.coordinator)
        context.coordinator.webView = webView
        if !isAuxiliaryPreview {
            registerInlineFlushHandler(on: session, coordinator: context.coordinator)
        }

        if let shellURL = URL(string: "maki://bundle/preview.html") {
            webView.load(URLRequest(url: shellURL))
        }
        return webView
    }

    public static func dismantleNSView(_ nsView: WKWebView, coordinator: Coordinator) {
        if !coordinator.isAuxiliaryPreview {
            coordinator.session.previewInlineFlushHandler = nil
            coordinator.session.isPreviewInlineEditing = false
        }
    }

    private func registerInlineFlushHandler(on session: DocumentSession, coordinator: Coordinator) {
        session.previewInlineFlushHandler = { [weak coordinator] in
            await coordinator?.flushPendingInlineEdit()
        }
    }

    private func configureUndoHooks(on webView: MakiPreviewWKWebView, coordinator: Coordinator) {
        webView.canPerformPreviewUndo = { [weak coordinator] in
            guard let coordinator,
                  !coordinator.isAuxiliaryPreview,
                  coordinator.session.viewMode == .previewOnly,
                  !coordinator.session.isShowingAICandidatePreview else { return false }
            return coordinator.session.canPreviewUndo
        }
        webView.canPerformPreviewRedo = { [weak coordinator] in
            guard let coordinator,
                  !coordinator.isAuxiliaryPreview,
                  coordinator.session.viewMode == .previewOnly,
                  !coordinator.session.isShowingAICandidatePreview else { return false }
            return coordinator.session.canPreviewRedo
        }
        webView.onPerformPreviewUndo = { [weak coordinator] in
            guard let coordinator else { return }
            coordinator.preferImmediateNextRender = true
            coordinator.session.performPreviewUndo()
        }
        webView.onPerformPreviewRedo = { [weak coordinator] in
            guard let coordinator else { return }
            coordinator.preferImmediateNextRender = true
            coordinator.session.performPreviewRedo()
        }
    }

    public func updateNSView(_ webView: WKWebView, context: Context) {
        let coord = context.coordinator
        coord.session = session
        coord.settings = settings
        coord.isAuxiliaryPreview = isAuxiliaryPreview
        coord.onOpenMarkdownInNewWindow = onOpenMarkdownInNewWindow
        if let makiWebView = webView as? MakiPreviewWKWebView {
            configureUndoHooks(on: makiWebView, coordinator: coord)
        }
        if !isAuxiliaryPreview {
            registerInlineFlushHandler(on: session, coordinator: coord)
        }
        coord.schemeHandler?.updateAllowedDirectories(
            baseDirectoryURL: session.effectiveBaseDirectoryURL,
            additionalDirectories: [session.assetManager.stagingRootDirectory]
        )

        coord.isDark = isDark(in: context)
        let renderSignature = "\(markdownRevision)|\(aiPreviewRevision)|\(session.isShowingAICandidatePreview)|\(enableBlockInlineEdit)|\(baseDirPath)|\(selectedThemeID)|\(themeRevision)|\(coord.isDark)|\(fontSize)|\(lineHeight)|\(maxWidth)|\(enableKaTeX)|\(enableMermaid)|\(enableGraphviz)|\(enableMarkmap)|\(enableNomnoml)|\(plantUMLMode.rawValue)|\(plantUMLServer)|\(enableTableInlineEdit)|\(enableAI)|\(languageRevision)"

        if renderSignature != coord.lastRenderSignature {
            coord.lastRenderSignature = renderSignature
            coord.lastPreviewFindQuerySignature = ""
            if coord.preferImmediateNextRender {
                coord.preferImmediateNextRender = false
                coord.pushRenderImmediately()
            } else {
                coord.scheduleRender()
            }
        }

        if previewInlineFormatToken != coord.lastHandledInlineFormatToken {
            coord.lastHandledInlineFormatToken = previewInlineFormatToken
            if enableBlockInlineEdit, let actionName = session.pendingPreviewInlineFormatAction {
                coord.applyInlineFormatAction(actionName)
            }
        }

        if syncScroll && abs(scrollLine - coord.lastSyncedLine) > 0.05 {
            coord.lastSyncedLine = scrollLine
            coord.syncScroll(to: scrollLine)
        }

        if jumpToken != coord.lastHandledJumpToken {
            coord.lastHandledJumpToken = jumpToken
            if let slug = session.pendingPreviewAnchor {
                coord.scrollToAnchor(slug)
            } else if let targetLine = session.pendingPreviewScrollLine {
                coord.syncScroll(to: Double(targetLine))
            }
        }

        let findRevChanged = (findHighlightRev != coord.lastHandledFindHighlightRev)
        let findScrollChanged = (findScrollToken != coord.lastHandledFindScrollToken)
        if findRevChanged || findScrollChanged {
            coord.lastHandledFindHighlightRev = findHighlightRev
            coord.lastHandledFindScrollToken = findScrollToken
            coord.pushFindState(shouldScroll: findScrollChanged)
        }
    }

    // Weak wrapper avoiding WKUserContentController retain cycle
    private final class LeakSafeScriptHandler: NSObject, WKScriptMessageHandler {
        weak var delegate: WKScriptMessageHandler?
        init(delegate: WKScriptMessageHandler) { self.delegate = delegate }
        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            delegate?.userContentController(userContentController, didReceive: message)
        }
    }

    // MARK: - Coordinator

    @MainActor
    public final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var session: DocumentSession
        var settings: AppSettingsStore
        var isAuxiliaryPreview: Bool
        var onOpenMarkdownInNewWindow: ((URL) -> Void)?
        weak var webView: WKWebView?
        var schemeHandler: MakiURLSchemeHandler?

        var isWebReady = false
        var isDark = false
        var lastRenderSignature = ""
        var lastSyncedLine: Double = 1.0
        var lastHandledJumpToken: Int = 0
        var lastHandledFindHighlightRev: Int = 0
        var lastHandledFindScrollToken: Int = 0
        var lastHandledInlineFormatToken: Int = 0
        var lastPreviewFindQuerySignature: String = ""
        var preferImmediateNextRender = false
        private var renderedAICandidate = false
        private var renderDebounceTask: Task<Void, Never>?

        init(
            session: DocumentSession,
            settings: AppSettingsStore,
            isAuxiliaryPreview: Bool,
            onOpenMarkdownInNewWindow: ((URL) -> Void)?
        ) {
            self.session = session
            self.settings = settings
            self.isAuxiliaryPreview = isAuxiliaryPreview
            self.onOpenMarkdownInNewWindow = onOpenMarkdownInNewWindow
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
                return
            }
            if navigationAction.navigationType == .linkActivated {
                session.handleActivatedLink(
                    href: url.absoluteString,
                    forceNewWindow: navigationAction.modifierFlags.contains(.command),
                    openNewWindowHandler: onOpenMarkdownInNewWindow
                )
            }
            decisionHandler(.cancel)
        }

        public func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.frameInfo.isMainFrame,
                  message.webView?.url?.scheme == "maki",
                  message.webView?.url?.host == "bundle",
                  let body = message.body as? [String: Any],
                  let type = body["type"] as? String else { return }

            switch type {
            case "ready":
                isWebReady = true
                pushRenderImmediately()
                if settings.syncScrollEnabled {
                    syncScroll(to: session.topVisibleLine)
                }
                if session.isFindBarPresented {
                    pushFindState(shouldScroll: false)
                }

            case "previewFindState":
                let total = (body["total"] as? Int) ?? 0
                let rawIdx = body["activeIndex"] as? Int
                let activeIdx = (rawIdx != nil && rawIdx! >= 0) ? rawIdx : nil
                let err = body["error"] as? String
                session.updatePreviewFindState(total: total, activeIndex: activeIdx, error: err)

            case "openLink":
                if let href = body["href"] as? String {
                    let metaKey = (body["metaKey"] as? Bool) ?? false
                    session.handleActivatedLink(
                        href: href,
                        forceNewWindow: metaKey,
                        openNewWindowHandler: onOpenMarkdownInNewWindow
                    )
                }

            case "toggleCheckbox":
                guard !renderedAICandidate else { return }
                if let line = body["line"] as? Int {
                    session.toggleCheckboxFromPreview(oneBasedLine: line)
                }

            case "updateTable":
                guard !renderedAICandidate else { return }
                if let startLine = body["startLine"] as? Int,
                   let endLine = body["endLine"] as? Int,
                   let markdownTable = body["markdown"] as? String {
                    session.updateTableFromPreview(
                        startLine: startLine,
                        endLine: endLine,
                        newMarkdownTable: markdownTable
                    )
                }

            case "updateBlock":
                guard !renderedAICandidate, !isAuxiliaryPreview, session.viewMode == .previewOnly else { return }
                if let startLine = body["startLine"] as? Int,
                   let endLine = body["endLine"] as? Int,
                   let markdown = body["markdown"] as? String {
                    preferImmediateNextRender = true
                    session.updateBlockFromPreview(
                        startLine: startLine,
                        endLine: endLine,
                        newMarkdown: markdown
                    )
                }

            case "appendBlock":
                guard !renderedAICandidate, !isAuxiliaryPreview, session.viewMode == .previewOnly else { return }
                if let markdown = body["markdown"] as? String {
                    preferImmediateNextRender = true
                    session.appendBlockFromPreview(newMarkdown: markdown)
                }

            case "inlineEditState":
                guard !isAuxiliaryPreview else { return }
                let active = (body["active"] as? Bool) ?? false
                session.isPreviewInlineEditing = active
                (webView as? MakiPreviewWKWebView)?.isInlineTextEditingActive = active

            case "openTableEditor":
                guard !renderedAICandidate else { return }
                if let startLine = body["startLine"] as? Int,
                   let endLine = body["endLine"] as? Int {
                    session.presentTableEditorFromPreview(startLine: startLine, endLine: endLine)
                }

            case "jumpToLine":
                if let line = body["line"] as? Int {
                    session.jumpEditorToOneBasedLine(line)
                }

            case "aiEditDiagram":
                if let line = body["line"] as? Int {
                    if session.viewMode != .previewOnly {
                        session.jumpEditorToOneBasedLine(line)
                    }
                    session.aiStudio.present(
                        in: session,
                        preferredScenario: .smartDiagram,
                        diagramLine: line
                    )
                }

            case "aiRepairDiagram":
                if let line = body["line"] as? Int {
                    let rawErr = (body["error"] as? String) ?? ""
                    if session.viewMode != .previewOnly {
                        session.jumpEditorToOneBasedLine(line)
                    }
                    session.aiStudio.present(
                        in: session,
                        preferredScenario: .smartDiagram,
                        diagramLine: line,
                        syntaxError: rawErr,
                        autoStart: true
                    )
                }

            case "previewScrolled":
                if settings.syncScrollEnabled,
                   let line = (body["line"] as? Double) ?? (body["line"] as? Int).map(Double.init) {
                    lastSyncedLine = line
                    session.handlePreviewScrolled(toSourceLine: line)
                }

            case "copyText":
                if let text = body["text"] as? String {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                    session.showToast(L10n.tr("toast.copied_clipboard"))
                }

            case "copyPNGDataURL":
                if let dataURL = body["dataURL"] as? String,
                   let comma = dataURL.firstIndex(of: ","),
                   let pngData = Data(base64Encoded: String(dataURL[dataURL.index(after: comma)...])) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setData(pngData, forType: .png)
                    session.showToast(L10n.tr("toast.copied_diagram_png"))
                }

            case "renderPlantUML":
                if let slotId = body["slotId"] as? String,
                   let code = body["code"] as? String {
                    handlePlantUMLRequest(slotId: slotId, code: code)
                }

            default:
                break
            }
        }

        func scheduleRender() {
            guard isWebReady else { return }
            renderDebounceTask?.cancel()
            renderDebounceTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 50_000_000) // 50ms smooth typing debounce
                guard !Task.isCancelled else { return }
                self?.pushRenderImmediately()
            }
        }

        func pushRenderImmediately() {
            guard isWebReady, let webView else { return }
            let resolved = settings.resolvedActiveTheme
            let effectiveDark = resolved.effectiveDark(windowIsDark: isDark)
            var configObj: [String: Any] = [
                "theme": resolved.dataThemeAttr,
                "forceDark": resolved.forceDark,
                "isDark": effectiveDark,
                "customCSS": resolved.injectedCSS,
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
                "enableTableInlineEdit": settings.previewTableInlineEditEnabled,
                "enableBlockInlineEdit": !isAuxiliaryPreview && session.viewMode == .previewOnly && !session.isShowingAICandidatePreview,
                "enableAI": settings.aiConfig.isEnabled,
                "isAICandidatePreview": session.isShowingAICandidatePreview,
                "htmlLang": settings.resolvedLanguage.htmlLang,
                "i18n": MakiPreviewWebView.localizedPreviewStrings()
            ]
            if let accent = resolved.accentHex(isDark: effectiveDark) {
                configObj["diagramAccent"] = accent
                configObj["diagramCanvas"] = resolved.backgroundHex(isDark: effectiveDark)
            }
            let payload: [String: Any] = [
                "markdown": session.effectivePreviewMarkdown,
                "config": configObj
            ]
            guard let jsonData = try? JSONSerialization.data(withJSONObject: payload),
                  let jsonStr = String(data: jsonData, encoding: .utf8) else { return }
            renderedAICandidate = session.isShowingAICandidatePreview
            webView.evaluateJavaScript("window.renderMakiDocument(\(jsonStr));", completionHandler: nil)
        }

        func syncScroll(to line: Double) {
            guard isWebReady, let webView else { return }
            webView.evaluateJavaScript("window.scrollToSourceLine(\(line));", completionHandler: nil)
        }

        func scrollToAnchor(_ slug: String) {
            guard isWebReady, let webView else { return }
            let escaped = slug.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "'", with: "\\'")
            webView.evaluateJavaScript("window.scrollToHeadingAnchor('\(escaped)');", completionHandler: nil)
        }

        func applyInlineFormatAction(_ actionName: String) {
            guard isWebReady, let webView else { return }
            let escaped = actionName.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "'", with: "\\'")
            webView.evaluateJavaScript("window.applyMakiInlineFormat('\(escaped)');", completionHandler: nil)
        }

        func flushPendingInlineEdit() async {
            guard isWebReady, !isAuxiliaryPreview, let webView else { return }
            let rawResult: Any? = await withCheckedContinuation { continuation in
                webView.evaluateJavaScript("window.flushMakiInlineEdit ? window.flushMakiInlineEdit() : null;") { value, _ in
                    continuation.resume(returning: value)
                }
            }
            session.isPreviewInlineEditing = false
            (webView as? MakiPreviewWKWebView)?.isInlineTextEditingActive = false

            guard !renderedAICandidate,
                  let payload = rawResult as? [String: Any],
                  let kind = payload["kind"] as? String else { return }

            switch kind {
            case "updateBlock":
                guard session.viewMode == .previewOnly,
                      let startLine = (payload["startLine"] as? NSNumber)?.intValue,
                      let endLine = (payload["endLine"] as? NSNumber)?.intValue,
                      let markdown = payload["markdown"] as? String else { return }
                preferImmediateNextRender = true
                session.updateBlockFromPreview(
                    startLine: startLine,
                    endLine: endLine,
                    newMarkdown: markdown
                )

            case "appendBlock":
                guard session.viewMode == .previewOnly,
                      let markdown = payload["markdown"] as? String else { return }
                preferImmediateNextRender = true
                session.appendBlockFromPreview(newMarkdown: markdown)

            case "updateTable":
                guard let startLine = (payload["startLine"] as? NSNumber)?.intValue,
                      let endLine = (payload["endLine"] as? NSNumber)?.intValue,
                      let markdownTable = payload["markdown"] as? String else { return }
                session.updateTableFromPreview(
                    startLine: startLine,
                    endLine: endLine,
                    newMarkdownTable: markdownTable
                )

            default:
                break
            }
        }

        func pushFindState(shouldScroll: Bool) {
            guard isWebReady, let webView else { return }
            let isActive = session.isFindBarPresented && !session.findQuery.isEmpty
            let querySig = "\(isActive)|\(session.findQuery)|\(session.findCaseSensitive)|\(session.findUseRegex)|\(session.findWholeWord)|\(session.usesPreviewDOMSearch)"

            if isActive,
               session.usesPreviewDOMSearch,
               querySig == lastPreviewFindQuerySignature,
               let activeIdx = session.previewActiveFindMatchIndex {
                webView.evaluateJavaScript("window.focusMakiFindMatch(\(activeIdx), \(shouldScroll ? "true" : "false"));", completionHandler: nil)
                return
            }

            lastPreviewFindQuerySignature = querySig
            let activeIndex: Int = {
                if session.usesPreviewDOMSearch {
                    return session.previewActiveFindMatchIndex ?? 0
                }
                return session.activeFindMatchIndex ?? 0
            }()
            let targetLine = session.activeFindMatch?.line ?? 0
            let occurrenceOnLine: Int = {
                guard let activeIdx = session.activeFindMatchIndex,
                      activeIdx >= 0, activeIdx < session.findMatches.count else { return 0 }
                let line = session.findMatches[activeIdx].line
                return session.findMatches[..<activeIdx].filter { $0.line == line }.count
            }()
            let payload: [String: Any] = [
                "active": isActive,
                "query": session.findQuery,
                "caseSensitive": session.findCaseSensitive,
                "useRegex": session.findUseRegex,
                "wholeWord": session.findWholeWord,
                "mode": session.usesPreviewDOMSearch ? "previewDOM" : "syncLine",
                "activeIndex": activeIndex,
                "targetLine": targetLine,
                "occurrenceOnLine": occurrenceOnLine,
                "scroll": shouldScroll,
                "reportState": session.usesPreviewDOMSearch
            ]
            guard let jsonData = try? JSONSerialization.data(withJSONObject: payload),
                  let jsonStr = String(data: jsonData, encoding: .utf8) else { return }
            webView.evaluateJavaScript("window.setMakiFindState(\(jsonStr));", completionHandler: nil)
        }

        // MARK: - Privacy-First PlantUML Renderer (Local CLI First, Optional Intranet/Public)

        private func handlePlantUMLRequest(slotId: String, code: String) {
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
                guard let self, let webView = self.webView else { return }
                await PlantUMLRenderer.deliverResult(to: webView, slotId: slotId, svg: result.svg, error: result.err)
            }
        }
    }
}

// MARK: - Shared PlantUML Renderer (Used by both Live Preview and Offscreen DocumentExporter)

enum PlantUMLRenderer {
    static func render(
        code: String,
        mode: PlantUMLRenderMode,
        cliPath: String?,
        serverBase: String
    ) async -> (svg: String?, err: String?) {
        await Task.detached(priority: .userInitiated) {
            switch mode {
            case .localCLIOnly:
                guard let cliPath else {
                    return (nil, L10n.tr("plantuml.error.cli_missing"))
                }
                return runLocalPlantUMLCLI(executablePath: cliPath, source: code)

            case .customIntranetServer:
                return await fetchRemotePlantUML(serverBase: serverBase, source: code)

            case .publicServer:
                return await fetchRemotePlantUML(serverBase: "https://kroki.io/plantuml/svg", source: code)
            }
        }.value
    }

    @MainActor
    static func deliverResult(to webView: WKWebView, slotId: String, svg: String?, error: String?) async {
        let args: [String: Any] = [
            "slotId": slotId,
            "svg": svg as Any,
            "err": error as Any
        ]
        if let data = try? JSONSerialization.data(withJSONObject: args),
           let json = String(data: data, encoding: .utf8) {
            let js = "(function(d){ window.receivePlantUMLResult(d.slotId, d.svg || null, d.err || null); })(\(json));"
            _ = try? await webView.evaluateJavaScript(js)
        }
    }

    nonisolated private static func runLocalPlantUMLCLI(executablePath: String, source: String) -> (String?, String?) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: executablePath)
        proc.arguments = ["-tsvg", "-pipe", "-charset", "UTF-8"]
        let inPipe = Pipe()
        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardInput = inPipe
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        do {
            try proc.run()
            if let data = source.data(using: .utf8) {
                inPipe.fileHandleForWriting.write(data)
            }
            try? inPipe.fileHandleForWriting.close()
            let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
            let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
            proc.waitUntilExit()

            if proc.terminationStatus == 0, let svg = String(data: outData, encoding: .utf8), svg.contains("<svg") {
                return (svg, nil)
            } else {
                let errStr = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
                return (nil, errStr?.isEmpty == false ? errStr : L10n.tr("plantuml.error.syntax"))
            }
        } catch {
            return (nil, error.localizedDescription)
        }
    }

    nonisolated private static func fetchRemotePlantUML(serverBase: String, source: String) async -> (String?, String?) {
        let cleanURLStr = serverBase.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: cleanURLStr) else {
            return (nil, L10n.tr("plantuml.error.invalid_url"))
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("text/plain; charset=utf-8", forHTTPHeaderField: "Content-Type")
        req.httpBody = source.data(using: .utf8)
        req.timeoutInterval = 8
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            if let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
               let svg = String(data: data, encoding: .utf8), svg.contains("<svg") {
                return (svg, nil)
            }
            return (nil, L10n.tr("plantuml.error.non_200"))
        } catch {
            return (nil, L10n.tr("plantuml.error.request_failed", error.localizedDescription))
        }
    }
}
