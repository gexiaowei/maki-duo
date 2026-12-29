import AppKit
import Foundation
import MakiDuoCore
import Observation
import UniformTypeIdentifiers

@Observable
@MainActor
public final class DocumentSession: Identifiable {
    public let id = UUID()
    public let assetManager = ImageAssetManager()

    public var fileURL: URL? {
        didSet {
            if fileURL != oldValue {
                documentRevision &+= 1
            }
        }
    }
    public var markdownText: String {
        didSet {
            if markdownText != oldValue {
                documentRevision &+= 1
            }
        }
    }
    public var isDirty: Bool = false
    private var documentRevision: UInt64 = 0

    public var viewMode: EditorViewMode = .split
    private var previousPreviewMode: EditorViewMode = .split
    private var modeBeforeAuxiliaryDetach: EditorViewMode?

    public enum SidebarTab: String, CaseIterable, Identifiable {
        case outline
        case diagnostics

        public var id: String { rawValue }

        public var displayName: String {
            switch self {
            case .outline: return "大纲"
            case .diagnostics: return "检查"
            }
        }
    }

    public struct CommandOutputPresentation: Identifiable, Equatable {
        public let id = UUID()
        public let commandName: String
        public let exitCode: Int32
        public let stdout: String
        public let stderr: String
        public let timedOut: Bool
    }

    public var isSidebarVisible: Bool = true
    public var sidebarTab: SidebarTab = .outline
    public var isAuxiliaryPreviewOpen: Bool = false
    public var isQuickInsertPresented: Bool = false
    public var isExportSheetPresented: Bool = false
    public var isCommandPalettePresented: Bool = false
    public var isCustomCommandsManagerPresented: Bool = false
    public var customCommandEditorDraft: CustomCommand?
    public var commandOutputPresentation: CommandOutputPresentation?
    public var isRunningShellCommand: Bool = false
    public var preferredExportFormat: ExportFormat = .pdf

    public var analysis: MarkdownAnalysis
    public var lintReport: MarkdownLintReport = .empty
    public var topVisibleLine: Double = 1.0
    public var selectedRange: NSRange = NSRange(location: 0, length: 0)
    public var cursorLocation: Int = 0
    public var cursorLine: Int = 1
    public var cursorColumn: Int = 1
    public var activeOutlineID: String?

    // One-shot commands bridged to NSTextView / WKWebView
    public var jumpRequestToken: Int = 0
    public var pendingJumpRange: NSRange?
    public var pendingPreviewAnchor: String?
    public var pendingPreviewScrollLine: Int?

    public var commandToken: Int = 0
    public var pendingEditorAction: PendingEditorAction?

    // Local .md navigation history stack (◀ / ▶)
    public var backStack: [URL] = []
    public var forwardStack: [URL] = []

    // Missing relative .md creation prompt
    public var missingMarkdownCandidateURL: URL?

    // Transient HUD toast feedback
    public var toastMessage: String?
    public var toastIsWarning: Bool = false

    private var parseTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?

    public enum PendingEditorAction: Equatable {
        case toggleBold
        case toggleItalic
        case toggleInlineCode
        case toggleStrikethrough
        case wrapLink
        case setHeading(Int)
        case insertSnippet(String)
        case replaceRange(TextReplacement)
    }

    public init(initialURL: URL? = nil) {
        let lintOptions = AppSettingsStore.shared.lintOptions
        if let initialURL, let loaded = try? String(contentsOf: initialURL, encoding: .utf8) {
            self.fileURL = initialURL
            self.markdownText = loaded
            self.analysis = MarkdownAnalyzer.analyze(loaded)
            self.lintReport = MarkdownLinter.lint(
                loaded,
                baseDirectoryURL: initialURL.deletingLastPathComponent(),
                options: lintOptions
            )
        } else {
            let sample = Self.welcomeSampleMarkdown
            self.fileURL = nil
            self.markdownText = sample
            self.analysis = MarkdownAnalyzer.analyze(sample)
            self.lintReport = MarkdownLinter.lint(
                sample,
                baseDirectoryURL: nil,
                options: lintOptions
            )
        }
        self.activeOutlineID = analysis.outline.first?.id
    }

    public var displayTitle: String {
        fileURL?.lastPathComponent ?? "未命名.md"
    }

    public var parentFolderDisplayPath: String {
        guard let dir = fileURL?.deletingLastPathComponent().path else {
            return "未保存"
        }
        return (dir as NSString).abbreviatingWithTildeInPath
    }

    public var effectiveBaseDirectoryURL: URL {
        assetManager.effectiveBaseDirectory(for: fileURL)
    }

    public var canGoBack: Bool { !backStack.isEmpty }
    public var canGoForward: Bool { !forwardStack.isEmpty }

    // MARK: - Reactive Text & Cursor Updates

    public func updateMarkdownFromEditor(_ newText: String) {
        guard newText != markdownText else { return }
        markdownText = newText
        isDirty = true
        scheduleAnalysis(for: newText)
    }

    public func updateSelection(_ range: NSRange) {
        selectedRange = range
        updateCursor(utf16Location: range.location)
    }

    public func updateCursor(utf16Location: Int) {
        cursorLocation = utf16Location
        let lc = MarkdownAnalyzer.lineAndColumn(in: markdownText, utf16Location: utf16Location)
        cursorLine = lc.line
        cursorColumn = lc.column
        activeOutlineID = MarkdownAnalyzer.activeOutlineItemID(in: analysis.outline, cursorLocation: utf16Location)
    }

    private func scheduleAnalysis(for textSnapshot: String) {
        let baseDir = fileURL?.deletingLastPathComponent()
        let lintOptions = AppSettingsStore.shared.lintOptions
        parseTask?.cancel()
        parseTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 55_000_000) // 55ms debounce
            guard !Task.isCancelled else { return }
            let (result, lint) = await Task.detached(priority: .userInitiated) {
                (
                    MarkdownAnalyzer.analyze(textSnapshot),
                    MarkdownLinter.lint(textSnapshot, baseDirectoryURL: baseDir, options: lintOptions)
                )
            }.value
            guard !Task.isCancelled, let self else { return }
            self.analysis = result
            self.lintReport = lint
            self.activeOutlineID = MarkdownAnalyzer.activeOutlineItemID(
                in: result.outline,
                cursorLocation: self.cursorLocation
            )
        }
    }

    public func runLintNow(announceResult: Bool = false) {
        let lintOptions = AppSettingsStore.shared.lintOptions
        let baseDir = fileURL?.deletingLastPathComponent()
        let report = MarkdownLinter.lint(markdownText, baseDirectoryURL: baseDir, options: lintOptions)
        lintReport = report
        if announceResult {
            if !lintOptions.enabled {
                showToast("⚠ 语法检查已在设置中关闭")
            } else if report.isEmpty {
                showToast("✓ 语法检查通过，未发现问题")
            } else {
                showToast("⚠ 发现 \(report.diagnostics.count) 处语法问题（\(report.errorCount) 错误，\(report.warningCount) 警告）")
            }
        }
    }

    // MARK: - Formatting, Linting & Custom Commands

    public func formatDocument(silentIfUnchanged: Bool = false) {
        let options = AppSettingsStore.shared.formatOptions
        let result = MarkdownFormatter.format(markdownText, options: options, isSelectionFragment: false)
        guard result.didChange else {
            if !silentIfUnchanged {
                showToast("✓ \(result.summary)")
            }
            return
        }
        let fullRange = NSRange(location: 0, length: (markdownText as NSString).length)
        let safeCursor = min(cursorLocation, (result.formattedText as NSString).length)
        let rep = TextReplacement(
            replaceRange: fullRange,
            replacementText: result.formattedText,
            newSelectedRange: NSRange(location: safeCursor, length: 0)
        )
        applyProgrammaticReplacement(rep)
        showToast("✓ \(result.summary)")
    }

    public func formatSelection() {
        let ns = markdownText as NSString
        let loc = max(0, min(selectedRange.location, ns.length))
        let len = max(0, min(selectedRange.length, ns.length - loc))
        guard len > 0 else {
            formatDocument()
            return
        }
        let clamped = NSRange(location: loc, length: len)
        let slice = ns.substring(with: clamped)
        let options = AppSettingsStore.shared.formatOptions
        let result = MarkdownFormatter.format(slice, options: options, isSelectionFragment: true)
        guard result.didChange else {
            showToast("✓ 选中内容格式已规范")
            return
        }
        let rep = TextReplacement(
            replaceRange: clamped,
            replacementText: result.formattedText,
            newSelectedRange: NSRange(location: clamped.location, length: (result.formattedText as NSString).length)
        )
        applyProgrammaticReplacement(rep)
        showToast("✓ \(result.summary)")
    }

    public func openDiagnosticsPanel() {
        runLintNow()
        isSidebarVisible = true
        sidebarTab = .diagnostics
    }

    public func toggleDiagnosticsPanel() {
        if isSidebarVisible && sidebarTab == .diagnostics {
            sidebarTab = .outline
        } else {
            openDiagnosticsPanel()
        }
    }

    public func jumpToDiagnostic(_ diagnostic: MarkdownDiagnostic) {
        pendingJumpRange = diagnostic.range
        pendingPreviewScrollLine = diagnostic.line
        jumpRequestToken &+= 1
        if viewMode == .previewOnly {
            viewMode = .split
        }
    }

    public func applyDiagnosticFix(_ diagnostic: MarkdownDiagnostic) {
        guard let fix = diagnostic.fix else { return }
        applyProgrammaticReplacement(fix)
        runLintNow()
        showToast("✓ 已修复：\(diagnostic.fixTitle ?? diagnostic.ruleID.displayName)")
    }

    public func fixAllDiagnostics() {
        runLintNow()
        let (updated, fixedCount) = MarkdownLinter.applyAllAutoFixes(
            in: markdownText,
            diagnostics: lintReport.diagnostics
        )
        guard fixedCount > 0, updated != markdownText else {
            showToast("当前没有可自动修复的语法问题")
            return
        }
        let fullRange = NSRange(location: 0, length: (markdownText as NSString).length)
        let safeCursor = min(cursorLocation, (updated as NSString).length)
        applyProgrammaticReplacement(TextReplacement(
            replaceRange: fullRange,
            replacementText: updated,
            newSelectedRange: NSRange(location: safeCursor, length: 0)
        ))
        runLintNow()
        showToast("✓ 已自动修复 \(fixedCount) 处语法问题")
    }

    public func applyProgrammaticReplacement(_ replacement: TextReplacement) {
        if viewMode == .previewOnly {
            let mutable = NSMutableString(string: markdownText)
            if replacement.replaceRange.location >= 0,
               NSMaxRange(replacement.replaceRange) <= mutable.length {
                mutable.replaceCharacters(in: replacement.replaceRange, with: replacement.replacementText)
                let updated = mutable as String
                markdownText = updated
                isDirty = true
                analysis = MarkdownAnalyzer.analyze(updated)
                lintReport = MarkdownLinter.lint(
                    updated,
                    baseDirectoryURL: fileURL?.deletingLastPathComponent(),
                    options: AppSettingsStore.shared.lintOptions
                )
            }
        } else {
            dispatchEditorAction(.replaceRange(replacement))
        }
    }

    public func executeCustomCommand(_ command: CustomCommand) {
        if let validationError = command.validationError {
            showToast("⚠ 命令配置无效：\(validationError)")
            return
        }

        let clipboard = NSPasteboard.general.string(forType: .string) ?? ""
        let ctx = CustomCommandContext(
            documentText: markdownText,
            selectedRange: selectedRange,
            fileURL: fileURL,
            baseDirectoryURL: effectiveBaseDirectoryURL,
            documentTitle: displayTitle,
            clipboardText: clipboard,
            cursorLine: cursorLine
        )

        switch command.kind {
        case .insertSnippet:
            let rep = CustomCommandEngine.renderSnippet(command.snippetTemplate, context: ctx)
            if viewMode == .previewOnly { viewMode = .split }
            applyProgrammaticReplacement(rep)
            showToast("✓ 已执行：\(command.name)")

        case .transformText:
            do {
                let res = try CustomCommandEngine.applyTextTransform(command: command, context: ctx)
                guard res.didChange else {
                    showToast("「\(command.name)」未匹配到需要替换的内容")
                    return
                }
                applyProgrammaticReplacement(res.replacement)
                showToast("✓ 「\(command.name)」已替换 \(res.matchCount) 处")
            } catch {
                showToast("⚠ \(error.localizedDescription)")
            }

        case .shellCommand:
            guard !isRunningShellCommand else {
                showToast("⚠ 已有 Shell 命令正在执行，请稍候")
                return
            }
            isRunningShellCommand = true
            let capturedRevision = documentRevision
            let capturedFileURL = fileURL
            let capturedDocumentText = markdownText
            let capturedSelection = ctx.clampedSelectedRange
            Task { @MainActor [weak self] in
                let result = await CustomCommandEngine.runShellCommand(command: command, context: ctx)
                guard let self else { return }
                self.isRunningShellCommand = false

                guard result.succeeded else {
                    self.commandOutputPresentation = CommandOutputPresentation(
                        commandName: command.name,
                        exitCode: result.exitCode,
                        stdout: result.stdout,
                        stderr: result.stderr,
                        timedOut: result.timedOut
                    )
                    self.showToast("⚠ 「\(command.name)」执行失败（退出码 \(result.exitCode)）")
                    return
                }

                let documentChanged = (
                    self.documentRevision != capturedRevision ||
                    self.fileURL != capturedFileURL ||
                    self.markdownText != capturedDocumentText
                )

                switch command.shellOutputMode {
                case .replaceSelectionOrDocument:
                    if documentChanged {
                        let notice = "文稿在命令执行期间已修改或切换，为避免覆盖最新内容，请手动查看、复制或插入输出。"
                        let combinedStderr = result.stderr.isEmpty ? notice : "\(result.stderr)\n\n\(notice)"
                        self.commandOutputPresentation = CommandOutputPresentation(
                            commandName: command.name,
                            exitCode: result.exitCode,
                            stdout: result.stdout,
                            stderr: combinedStderr,
                            timedOut: false
                        )
                        self.showToast("⚠ 文稿已变更，已改为弹窗展示「\(command.name)」输出")
                        return
                    }
                    let targetRange: NSRange
                    if capturedSelection.length > 0 {
                        targetRange = capturedSelection
                    } else {
                        targetRange = NSRange(location: 0, length: (self.markdownText as NSString).length)
                    }
                    let outputText = result.stdout
                    let newSel = capturedSelection.length > 0
                        ? NSRange(location: targetRange.location, length: (outputText as NSString).length)
                        : NSRange(location: min(self.cursorLocation, (outputText as NSString).length), length: 0)
                    self.applyProgrammaticReplacement(TextReplacement(
                        replaceRange: targetRange,
                        replacementText: outputText,
                        newSelectedRange: newSel
                    ))
                    self.showToast("✓ 已执行：\(command.name)")

                case .insertAtCursor:
                    if self.fileURL != capturedFileURL {
                        let notice = "当前已切换至其他文稿，为避免误插入，请手动查看或复制输出。"
                        let combinedStderr = result.stderr.isEmpty ? notice : "\(result.stderr)\n\n\(notice)"
                        self.commandOutputPresentation = CommandOutputPresentation(
                            commandName: command.name,
                            exitCode: result.exitCode,
                            stdout: result.stdout,
                            stderr: combinedStderr,
                            timedOut: false
                        )
                        self.showToast("⚠ 文稿已切换，已改为弹窗展示「\(command.name)」输出")
                        return
                    }
                    let ns = self.markdownText as NSString
                    let loc = min(self.selectedRange.location, ns.length)
                    let len = min(self.selectedRange.length, ns.length - loc)
                    let rep = TextReplacement(
                        replaceRange: NSRange(location: loc, length: len),
                        replacementText: result.stdout,
                        newSelectedRange: NSRange(location: loc + (result.stdout as NSString).length, length: 0)
                    )
                    self.applyProgrammaticReplacement(rep)
                    self.showToast("✓ 已插入命令输出：\(command.name)")

                case .copyToClipboard:
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(result.stdout, forType: .string)
                    self.showToast("✓ 已复制「\(command.name)」的输出到剪贴板")

                case .showOutput:
                    self.commandOutputPresentation = CommandOutputPresentation(
                        commandName: command.name,
                        exitCode: result.exitCode,
                        stdout: result.stdout,
                        stderr: result.stderr,
                        timedOut: result.timedOut
                    )

                case .toastOnly:
                    let preview = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
                    if preview.isEmpty {
                        self.showToast("✓ 「\(command.name)」执行完成")
                    } else {
                        self.showToast("✓ \(String(preview.prefix(64)))")
                    }
                }
            }
        }
    }

    public func executePaletteAction(
        _ action: CommandPaletteAction,
        settings: AppSettingsStore,
        openNewWindowHandler: ((URL) -> Void)? = nil
    ) {
        switch action {
        case .runCustomCommand(let id):
            if let cmd = settings.customCommands.first(where: { $0.id == id }) {
                executeCustomCommand(cmd)
            }
        case .createCustomCommand:
            customCommandEditorDraft = CustomCommand(
                name: "",
                subtitle: "",
                kind: .insertSnippet,
                snippetTemplate: ""
            )
        case .manageCustomCommands:
            isCustomCommandsManagerPresented = true

        case .formatDocument:
            formatDocument()
        case .formatSelection:
            formatSelection()
        case .runLintCheck:
            runLintNow(announceResult: true)
            if !lintReport.isEmpty {
                isSidebarVisible = true
                sidebarTab = .diagnostics
            }
        case .toggleDiagnosticsPanel:
            openDiagnosticsPanel()
        case .fixAllDiagnostics:
            fixAllDiagnostics()

        case .saveDocument:
            _ = save()
        case .saveAsDocument:
            _ = saveAs()
        case .openDocument:
            promptOpenPanel()
        case .presentExport(let fmt):
            switch fmt {
            case "html": presentExportSheet(format: .html)
            case "png": presentExportSheet(format: .png)
            default: presentExportSheet(format: .pdf)
            }

        case .setViewMode(let mode):
            setViewMode(mode)
        case .toggleSourceAndPreview:
            toggleSourceAndPreview()
        case .toggleSidebar:
            isSidebarVisible.toggle()
        case .toggleAuxiliaryPreview:
            AuxiliaryPreviewWindowManager.shared.toggleAuxiliaryPreview(
                for: self,
                onOpenNewMarkdown: openNewWindowHandler
            )
        case .toggleTypewriter:
            settings.typewriterScrolling.toggle()
        case .toggleFocusMode:
            settings.focusMode.toggle()
        case .toggleWordCountHUD:
            settings.showWordCountHUD.toggle()
        case .toggleSyncScroll:
            settings.syncScrollEnabled.toggle()

        case .toggleBold:
            dispatchEditorAction(.toggleBold)
        case .toggleItalic:
            dispatchEditorAction(.toggleItalic)
        case .toggleInlineCode:
            dispatchEditorAction(.toggleInlineCode)
        case .toggleStrikethrough:
            dispatchEditorAction(.toggleStrikethrough)
        case .wrapLink:
            dispatchEditorAction(.wrapLink)
        case .setHeading(let level):
            dispatchEditorAction(.setHeading(level))

        case .insertTemplate(let id):
            if let tpl = DiagramTemplates.all.first(where: { $0.id == id }) {
                dispatchEditorAction(.insertSnippet(tpl.snippet))
            }
        case .selectTheme(let theme):
            settings.previewTheme = theme
            showToast("✓ 已切换主题：\(theme.displayName)")
        }
    }

    // MARK: - View Modes & Auxiliary Dual-Screen Window

    public func setViewMode(_ mode: EditorViewMode) {
        if mode != .editorOnly {
            previousPreviewMode = mode
        }
        viewMode = mode
    }

    /// Typora-inspired `⌘/` instant toggle between Source Only and Split/Preview
    public func toggleSourceAndPreview() {
        if viewMode == .editorOnly {
            viewMode = previousPreviewMode
        } else {
            previousPreviewMode = viewMode
            viewMode = .editorOnly
        }
    }

    public func willOpenAuxiliaryPreview() {
        if !isAuxiliaryPreviewOpen {
            modeBeforeAuxiliaryDetach = viewMode
            if viewMode == .split {
                viewMode = .editorOnly
            }
            isAuxiliaryPreviewOpen = true
        }
    }

    public func didCloseAuxiliaryPreview() {
        isAuxiliaryPreviewOpen = false
        if let prior = modeBeforeAuxiliaryDetach, viewMode == .editorOnly {
            viewMode = prior
        }
        modeBeforeAuxiliaryDetach = nil
    }

    // MARK: - Outline & Diagram Source Jump

    public func jumpToOutlineItem(_ item: OutlineItem) {
        activeOutlineID = item.id
        pendingJumpRange = item.contentRange
        pendingPreviewAnchor = item.slug
        pendingPreviewScrollLine = item.lineNumber
        jumpRequestToken &+= 1
    }

    public func jumpEditorToOneBasedLine(_ targetLine: Int) {
        let ns = markdownText as NSString
        var currentLine = 1
        var idx = 0
        while idx < ns.length && currentLine < targetLine {
            if ns.character(at: idx) == 10 {
                currentLine += 1
            }
            idx += 1
        }
        let lineRange = ns.lineRange(for: NSRange(location: min(idx, ns.length), length: 0))
        pendingJumpRange = NSRange(location: lineRange.location, length: 0)
        jumpRequestToken &+= 1
        if viewMode == .previewOnly {
            viewMode = .split
        }
    }

    public func dispatchEditorAction(_ action: PendingEditorAction) {
        if viewMode == .previewOnly {
            viewMode = .split
        }
        pendingEditorAction = action
        commandToken &+= 1
    }

    // MARK: - Preview Checkbox Writeback

    public func toggleCheckboxFromPreview(oneBasedLine: Int) {
        guard AppSettingsStore.shared.checkboxWritebackEnabled else { return }
        if let updated = EditorCommands.toggleTaskCheckbox(in: markdownText, oneBasedLine: oneBasedLine) {
            markdownText = updated
            isDirty = true
            analysis = MarkdownAnalyzer.analyze(updated)
        }
    }

    // MARK: - Clipboard / Drag-Drop Image Saving

    public func savePastedImageData(_ pngData: Data, fileExtension: String = "png", altText: String = "截图") -> String? {
        do {
            let saved = try assetManager.saveImageData(
                pngData,
                fileExtension: fileExtension,
                documentURL: fileURL,
                policy: AppSettingsStore.shared.assetFolderPolicy,
                altText: altText
            )
            showToast("✓ 图片已保存至 \(saved.relativeMarkdownPath)")
            return saved.markdownSnippet
        } catch {
            showToast("⚠ 图片保存失败：\(error.localizedDescription)")
            return nil
        }
    }

    public func importDroppedImageFile(_ url: URL) -> String? {
        do {
            let saved = try assetManager.importExternalImageFile(
                from: url,
                documentURL: fileURL,
                policy: AppSettingsStore.shared.assetFolderPolicy
            )
            showToast("✓ 已导入图片 \(saved.relativeMarkdownPath)")
            return saved.markdownSnippet
        } catch {
            showToast("⚠ 导入图片失败：\(error.localizedDescription)")
            return nil
        }
    }

    // MARK: - Local Relative Link Routing & ◀/▶ Navigation History

    public func handleActivatedLink(href: String, forceNewWindow: Bool = false, openNewWindowHandler: ((URL) -> Void)? = nil) {
        let action = LocalLinkRouter.resolve(href: href, baseDirectoryURL: effectiveBaseDirectoryURL)
        switch action {
        case .scrollToAnchor(let slug):
            pendingPreviewAnchor = slug
            if let match = analysis.outline.first(where: { $0.slug == slug }) {
                pendingJumpRange = match.contentRange
            }
            jumpRequestToken &+= 1

        case .openMarkdownDocument(let targetURL, let anchor):
            let openInNew = forceNewWindow || (AppSettingsStore.shared.localMarkdownBehavior == .newWindowOrTab)
            if openInNew, let openNewWindowHandler {
                openNewWindowHandler(targetURL)
            } else {
                navigateToMarkdownFile(targetURL, anchor: anchor, pushBackHistory: true)
            }

        case .promptCreateMarkdownDocument(let candidateURL):
            missingMarkdownCandidateURL = candidateURL

        case .openLocalFileWithSystem(let localURL):
            NSWorkspace.shared.open(localURL)

        case .openExternalURL(let webURL):
            NSWorkspace.shared.open(webURL)

        case .ignore:
            break
        }
    }

    public func createAndOpenMissingMarkdown(_ targetURL: URL) {
        do {
            let parent = targetURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
            let title = targetURL.deletingPathExtension().lastPathComponent
            let initial = "# \(title)\n\n"
            try initial.write(to: targetURL, atomically: true, encoding: .utf8)
            missingMarkdownCandidateURL = nil
            navigateToMarkdownFile(targetURL, anchor: nil, pushBackHistory: true)
            showToast("✓ 已创建并打开 \(targetURL.lastPathComponent)")
        } catch {
            showToast("⚠ 创建文件失败：\(error.localizedDescription)")
        }
    }

    public func navigateToMarkdownFile(_ targetURL: URL, anchor: String? = nil, pushBackHistory: Bool) {
        if isDirty, let currentURL = fileURL {
            try? markdownText.write(to: currentURL, atomically: true, encoding: .utf8)
            isDirty = false
        }
        if pushBackHistory, let currentURL = fileURL, currentURL != targetURL {
            backStack.append(currentURL)
            forwardStack.removeAll()
        }
        do {
            let content = try String(contentsOf: targetURL, encoding: .utf8)
            fileURL = targetURL
            markdownText = content
            isDirty = false
            analysis = MarkdownAnalyzer.analyze(content)
            lintReport = MarkdownLinter.lint(
                content,
                baseDirectoryURL: targetURL.deletingLastPathComponent(),
                options: AppSettingsStore.shared.lintOptions
            )
            selectedRange = NSRange(location: 0, length: 0)
            cursorLocation = 0
            topVisibleLine = 1.0
            activeOutlineID = analysis.outline.first?.id
            if let anchor {
                pendingPreviewAnchor = anchor
                jumpRequestToken &+= 1
            }
            NSDocumentController.shared.noteNewRecentDocumentURL(targetURL)
        } catch {
            showToast("⚠ 无法读取文件：\(error.localizedDescription)")
        }
    }

    public func goBack() {
        guard let prev = backStack.popLast() else { return }
        if let cur = fileURL { forwardStack.append(cur) }
        navigateToMarkdownFile(prev, pushBackHistory: false)
    }

    public func goForward() {
        guard let next = forwardStack.popLast() else { return }
        if let cur = fileURL { backStack.append(cur) }
        navigateToMarkdownFile(next, pushBackHistory: false)
    }

    // MARK: - File Open / Save / Save As / Rename / Reveal / Export

    public func promptOpenPanel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [
            UTType(filenameExtension: "md") ?? .plainText,
            UTType(filenameExtension: "markdown") ?? .plainText,
            .plainText
        ]
        if panel.runModal() == .OK, let picked = panel.url {
            navigateToMarkdownFile(picked, pushBackHistory: fileURL != nil)
        }
    }

    @discardableResult
    public func save() -> Bool {
        if let existingURL = fileURL {
            return writeToDisk(url: existingURL, migrateStaging: false)
        } else {
            return saveAs()
        }
    }

    @discardableResult
    public func saveAs() -> Bool {
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = fileURL?.lastPathComponent ?? "architecture.md"
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        guard panel.runModal() == .OK, let targetURL = panel.url else {
            return false
        }
        let wasUntitled = (fileURL == nil)
        return writeToDisk(url: targetURL, migrateStaging: wasUntitled)
    }

    private func writeToDisk(url: URL, migrateStaging: Bool) -> Bool {
        do {
            if AppSettingsStore.shared.formatOptions.formatOnSave {
                let fmtRes = MarkdownFormatter.format(
                    markdownText,
                    options: AppSettingsStore.shared.formatOptions,
                    isSelectionFragment: false
                )
                if fmtRes.didChange {
                    markdownText = fmtRes.formattedText
                    analysis = MarkdownAnalyzer.analyze(markdownText)
                }
            }
            if migrateStaging {
                markdownText = try assetManager.migrateStagedAssetsUponSave(to: url, currentMarkdown: markdownText)
            }
            try markdownText.write(to: url, atomically: true, encoding: .utf8)
            fileURL = url
            isDirty = false
            lintReport = MarkdownLinter.lint(
                markdownText,
                baseDirectoryURL: url.deletingLastPathComponent(),
                options: AppSettingsStore.shared.lintOptions
            )
            NSDocumentController.shared.noteNewRecentDocumentURL(url)
            showToast("✓ 已保存 \(url.lastPathComponent)")
            return true
        } catch {
            showToast("⚠ 保存失败：\(error.localizedDescription)")
            return false
        }
    }

    public func duplicateDocument() {
        _ = saveAs()
    }

    public func renameCurrentFile(to newFilename: String) {
        let trimmed = newFilename.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let finalName = trimmed.contains(".") ? trimmed : "\(trimmed).md"
        guard let oldURL = fileURL else {
            // If unsaved, trigger Save As with the desired name
            let panel = NSSavePanel()
            panel.canCreateDirectories = true
            panel.nameFieldStringValue = finalName
            if panel.runModal() == .OK, let dest = panel.url {
                _ = writeToDisk(url: dest, migrateStaging: true)
            }
            return
        }
        let newURL = oldURL.deletingLastPathComponent().appendingPathComponent(finalName)
        guard newURL != oldURL else { return }
        do {
            if isDirty {
                try markdownText.write(to: oldURL, atomically: true, encoding: .utf8)
                isDirty = false
            }
            try FileManager.default.moveItem(at: oldURL, to: newURL)
            fileURL = newURL
            showToast("✓ 已重命名为 \(finalName)")
        } catch {
            showToast("⚠ 重命名失败：\(error.localizedDescription)")
        }
    }

    public func moveCurrentFile() {
        guard let oldURL = fileURL else {
            _ = saveAs()
            return
        }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "移至此文件夹"
        if panel.runModal() == .OK, let folder = panel.url {
            let destURL = folder.appendingPathComponent(oldURL.lastPathComponent)
            do {
                try FileManager.default.moveItem(at: oldURL, to: destURL)
                fileURL = destURL
                showToast("✓ 已移动至 \(destURL.deletingLastPathComponent().lastPathComponent)")
            } catch {
                showToast("⚠ 移动失败：\(error.localizedDescription)")
            }
        }
    }

    public func revealInFinder() {
        if let fileURL {
            NSWorkspace.shared.activateFileViewerSelecting([fileURL])
        } else {
            NSWorkspace.shared.open(effectiveBaseDirectoryURL)
        }
    }

    public func copyFilePath() {
        let path = fileURL?.path ?? effectiveBaseDirectoryURL.path
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(path, forType: .string)
        showToast("✓ 已拷贝路径")
    }

    public func presentExportSheet(format: ExportFormat = .pdf) {
        preferredExportFormat = format
        isExportSheetPresented = true
    }

    public func showToast(_ text: String, isWarning: Bool? = nil) {
        var cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var inferredWarn = false
        if cleaned.hasPrefix("⚠") {
            inferredWarn = true
            cleaned = cleaned.dropFirst().trimmingCharacters(in: .whitespaces)
        } else if cleaned.hasPrefix("✓") {
            cleaned = cleaned.dropFirst().trimmingCharacters(in: .whitespaces)
        }
        toastIsWarning = isWarning ?? inferredWarn
        toastMessage = cleaned
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            guard !Task.isCancelled else { return }
            self?.toastMessage = nil
        }
    }

    // MARK: - Default Engineering Showcase Sample

    public static let welcomeSampleMarkdown = #"""
    # Maki Duo 系统架构设计示例

    欢迎使用 **Maki Duo** —— 专为程序设计打造的原生 macOS 双屏 Markdown 创作工具。支持 `⌘1` 沉浸源码、`⌘2` 双栏同步对照、`⌘3` 纯净阅读，以及 **`⇧⌘P` 弹出独立副屏辅助预览窗口**。

    > [!IMPORTANT]
    > **全离线高对比度图表栈**：内置 `Mermaid`、`Graphviz (DOT)`、`Nomnoml`、`Markmap` 与 `KaTeX` 离线引擎。双击任意图表可打开**全屏无级缩放平移检视器**，或一键复制 `2x Retina PNG`。

    ## 1. 业务链路纵向流程图 (Mermaid TD)

    ```mermaid
    flowchart TD
        A["1. CRM 后台发起问卷推送任务<br/>（生成 taskId 并绑定问卷 ID）"] --> B{"2. 消息触达通道"}
        B -->|"已授权订阅"| B2["小程序订阅消息<br/>点击直达小程序引导页"]
        B2 --> C1["自动识别当前登录会员 userId<br/>校验是否已完成填写 / 展示奖励说明"]
        C1 -->|"用户点击「立即参与」按钮"| D["4. 半屏拉起问卷星小程序<br/>透传 activityId + sojumpparm(userId_taskId)"]
        D --> E["5. 用户在半屏浮层内完成答题并提交"]
        E -->|"客户端关闭/返回"| F["6. 回到自有小程序引导页<br/>onShow 自动刷新填写状态"]
    ```

    ## 2. 微服务调用拓扑图 (Graphviz DOT)

    ```dot
    digraph MicroserviceDAG {
        rankdir=LR;
        graph [pad="0.2", nodesep="0.45", ranksep="0.7"];
        node [shape=box, style="rounded,filled", fontname="PingFang SC"];
        edge [fontname="PingFang SC", fontsize=11];

        Gateway [label="API Gateway"];
        Auth    [label="Auth Service"];
        Order   [label="Order Engine"];
        Worker  [label="Async Worker"];
        Redis   [label="Redis Cluster"];
        Kafka   [label="Kafka Topic"];
        PG      [label="Primary DB"];

        Gateway -> { Auth Order };
        Order -> Redis [label="Lua 预扣减"];
        Order -> PG [label="主事务"];
        Order -> Kafka [label="Outbox"];
        Kafka -> Worker -> PG;
    }
    ```

    ## 3. 领域模型与方案脑图

    ```nomnoml
    #direction: right
    [DocumentSession|+fileURL: URL?;+topVisibleLine: Double|+save();+goBack()]
    [<abstract>DiagramRenderer|+renderSVG(code);+retainLastValidFrame()]
    [DocumentSession] -> [DiagramRenderer]
    ```

    ```markmap
    # Maki Duo 核心特性
    ## 原生 macOS 体验
    - 全高毛玻璃大纲边栏 (⌃⌘S)
    - 剪贴板 ⌘V 截图自动落盘与草稿迁移
    - 本地相对 .md 链接跳转与 ◀/▶ 历史栈
    ## 架构师专属增强
    - 语法未闭合时保留上一帧图表不炸屏
    - 双击大图无级缩放与 2x PNG 复制
    - PlantUML 本地隐私安全锁
    ```

    ## 4. 接口参数规范表与契约变更

    | 参数名 | 类型 | 必填 | 对齐/默认值 | 业务语义与边界约束 |
    | :--- | :--- | :---: | :---: | :--- |
    | `taskId` | `string` | 是 | — | CRM 推送任务唯一标识，绑定问卷批次 |
    | `activityId` | `string` | 是 | — | 问卷星小程序目标问卷 ID |
    | `sojumpparm` | `string` | 是 | `userId_taskId` | 透传自定义追踪参数，回调幂等校验主键 |
    | `amount_cents` | `int64` | 否 | `0` | 答题奖励积分/金额（统一以「分」存储） |
    | `retry_limit` | `int32` | 否 | `3` | 状态刷新指数退避最大重试次数 |

    > [!WARNING]
    > **金额字段精度迁移**：请勿在下游结算中使用 `double`，统一读取 `amount_cents` 整型字段。

    ```diff:api/order/v1/order.proto
     message CreateOrderRequest {
       string account_id = 1;
    -  double amount_yuan = 2; // 已废弃：浮点舍入风险
    +  int64 amount_cents = 2; // 统一使用分（int64）存储
    +  string idempotency_key = 3;
     }
    ```

    单节点峰值吞吐边界估算：

    $$
    QPS_{\max} = \frac{N_{\text{threads}} \times 1000}{T_{\text{db}} + T_{\text{cache}}} \approx 14,200 \text{ req/s}
    $$

    ## 5. 上线检查清单（可直接在预览区点击勾选）

    - [x] 原生 `NSTextView` 语法染色与专注/打字机模式
    - [x] `⇧⌘P` 独立副屏辅助预览窗口与行号同步滚动
    - [ ] 试试按 `⌘V` 直接粘贴一张截图，或点击关联文档 [下一篇设计稿](./next-module.md)
    """#
}
