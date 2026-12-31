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
                markdownRevision &+= 1
                lineIndex.update(from: oldValue, to: markdownText)
                if isDirty {
                    scheduleDraftAutosave()
                }
                if isFindBarPresented {
                    let loc = pendingFindLocationAfterEdit ?? cursorLocation
                    let shouldScroll = pendingFindScrollAfterEdit
                    pendingFindLocationAfterEdit = nil
                    pendingFindScrollAfterEdit = false
                    recomputeFindMatches(preferredLocation: loc, shouldScrollToMatch: shouldScroll)
                }
            }
        }
    }
    public var isDirty: Bool = false {
        didSet {
            if isDirty {
                scheduleDraftAutosave()
            } else {
                draftAutosaveTask?.cancel()
                draftAutosaveTask = nil
            }
        }
    }
    var documentRevision: UInt64 = 0
    public private(set) var markdownRevision: UInt64 = 0
    public private(set) var lineIndex: LineIndex = .empty
    private static var didCheckUntitledRecoveryOnLaunch = false

    struct DeferredMarkdownNavigation {
        let targetURL: URL
        let anchor: String?
        let pushBackHistory: Bool
        let pendingBackStack: [URL]?
        let pendingForwardStack: [URL]?
    }
    var pendingDeferredNavigation: DeferredMarkdownNavigation?

    public var viewMode: EditorViewMode = .split
    var previousPreviewMode: EditorViewMode = .split
    var modeBeforeAuxiliaryDetach: EditorViewMode?

    public enum SidebarTab: String, CaseIterable, Identifiable {
        case outline
        case diagnostics

        public var id: String { rawValue }

        public var displayName: String {
            switch self {
            case .outline: return L10n.tr("sidebar.tab.outline")
            case .diagnostics: return L10n.tr("sidebar.tab.diagnostics")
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

    public struct TableEditorContext: Identifiable, Equatable {
        public let id = UUID()
        public let table: MarkdownTable
        public let targetUTF16Range: NSRange?
        public let isEditingExisting: Bool
        public let preserveViewportOnCommit: Bool

        public init(
            table: MarkdownTable,
            targetUTF16Range: NSRange?,
            isEditingExisting: Bool,
            preserveViewportOnCommit: Bool = false
        ) {
            self.table = table
            self.targetUTF16Range = targetUTF16Range
            self.isEditingExisting = isEditingExisting
            self.preserveViewportOnCommit = preserveViewportOnCommit
        }
    }

    public var isSidebarVisible: Bool = true
    public var sidebarTab: SidebarTab = .outline
    public var isAuxiliaryPreviewOpen: Bool = false
    public var isQuickInsertPresented: Bool = false
    public var isExportSheetPresented: Bool = false
    public var isCommandPalettePresented: Bool = false
    public var isCustomCommandsManagerPresented: Bool = false
    public var customCommandEditorDraft: CustomCommand?
    public var tableEditorContext: TableEditorContext?
    public var commandOutputPresentation: CommandOutputPresentation?
    public var isRunningShellCommand: Bool = false
    public var isUploadingImage: Bool = false
    public var preferredExportFormat: ExportFormat = .pdf

    // Integrated Non-Modal AI Studio & Live Candidate Preview state
    public let aiStudio = AIStudioController()
    public var aiPreviewRevision: UInt64 = 0

    public var effectivePreviewMarkdown: String {
        aiStudio.candidatePreviewMarkdown(for: markdownText) ?? markdownText
    }

    public var isShowingAICandidatePreview: Bool {
        aiStudio.candidatePreviewMarkdown(for: markdownText) != nil
    }

    public func notifyAIPreviewChanged() {
        aiPreviewRevision &+= 1
    }

    public func restoreEditorKeyboardFocus() {
        editorFocusRestoreToken &+= 1
    }

    public var analysis: MarkdownAnalysis
    public var lintReport: MarkdownLintReport = .empty
    public var topVisibleLine: Double = 1.0
    public var previewDrivenScrollLine: Double = 1.0
    public var previewScrollToken: Int = 0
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

    // Preview-mode inline block editing & document undo/redo stack
    public var isPreviewInlineEditing: Bool = false
    public var previewInlineFormatToken: Int = 0
    public var pendingPreviewInlineFormatAction: String?
    var previewInlineFlushHandler: (() async -> Void)?
    private var previewUndoStack: [String] = []
    private var previewRedoStack: [String] = []
    private static let maxPreviewUndoDepth = 60

    // In-document Find & Replace state (shared across Source, Split, and Preview modes)
    public var isFindBarPresented: Bool = false
    public var isReplaceBarExpanded: Bool = false
    public var findQuery: String = ""
    public var replaceText: String = ""
    public var findCaseSensitive: Bool = false
    public var findUseRegex: Bool = false
    public var findWholeWord: Bool = false
    public var findMatches: [DocumentSearchMatch] = []
    public var activeFindMatchIndex: Int? = nil
    public var findRegexError: String? = nil
    public var previewFindMatchCount: Int = 0
    public var previewActiveFindMatchIndex: Int? = nil
    public var findBarFocusToken: Int = 0
    public var findHighlightRevision: Int = 0
    public var findScrollRequestToken: Int = 0
    public var editorFocusRestoreToken: Int = 0
    var pendingFindLocationAfterEdit: Int? = nil
    var pendingFindScrollAfterEdit: Bool = false

    // Local .md navigation history stack (◀ / ▶)
    public var backStack: [URL] = []
    public var forwardStack: [URL] = []

    // Missing relative .md creation prompt
    public var missingMarkdownCandidateURL: URL?

    // Non-Markdown local file open confirmation prompt
    public var pendingLocalFileOpenURL: URL?

    // External file modification conflict & crash-recovery draft prompts
    public var hasExternalFileConflict: Bool = false
    public var pendingRecoveryDraft: RecoveryDraft?

    // Transient HUD toast feedback
    public var toastMessage: String?
    public var toastIsWarning: Bool = false

    var parseTask: Task<Void, Never>?
    var toastTask: Task<Void, Never>?
    var draftAutosaveTask: Task<Void, Never>?
    var deferredWatcherCheckTask: Task<Void, Never>?
    var fileWatcher: FileModificationWatcher?
    var lastKnownDiskModificationDate: Date?
    var lastKnownDiskContent: String?
    var suppressFileWatcherUntilUptime: TimeInterval = 0

    public enum PendingEditorAction: Equatable {
        case toggleBold
        case toggleItalic
        case toggleUnderline
        case toggleInlineCode
        case toggleStrikethrough
        case toggleHighlight
        case wrapLink
        case clearFormatting
        case setHeading(Int)
        case setParagraph
        case toggleBlockquote
        case toggleOrderedList
        case toggleUnorderedList
        case toggleTaskList
        case insertCodeBlock
        case insertMathBlock
        case insertHorizontalRule
        case insertParagraphAbove
        case insertParagraphBelow
        case pasteAsPlainText
        case smartPasteMarkdown
        case insertSnippet(String)
        case replaceRange(TextReplacement)
        case replaceRangePreservingViewport(TextReplacement)
    }

    public init(initialURL: URL? = nil) {
        let lintOptions = AppSettingsStore.shared.lintOptions
        DraftRecoveryStore.shared.pruneStaleDrafts()
        if let initialURL, let loaded = try? String(contentsOf: initialURL, encoding: .utf8) {
            self.fileURL = initialURL
            self.markdownText = loaded
            self.lineIndex = LineIndex(loaded)
            self.analysis = MarkdownAnalyzer.analyze(loaded)
            self.lintReport = MarkdownLinter.lint(
                loaded,
                baseDirectoryURL: initialURL.deletingLastPathComponent(),
                options: lintOptions
            )
            self.activeOutlineID = analysis.outline.first?.id
            setupFileWatcherIfNeeded()
            recordDiskBaseline(for: initialURL, content: loaded)
            fileWatcher?.watch(url: initialURL)
            if let draft = DraftRecoveryStore.shared.findRecoverableDraft(forFileURL: initialURL, currentDiskContent: loaded) {
                self.pendingRecoveryDraft = draft
            }
        } else {
            let sample = Self.welcomeSampleMarkdown
            self.fileURL = nil
            self.markdownText = sample
            self.lineIndex = LineIndex(sample)
            self.analysis = MarkdownAnalyzer.analyze(sample)
            self.lintReport = MarkdownLinter.lint(
                sample,
                baseDirectoryURL: nil,
                options: lintOptions
            )
            self.activeOutlineID = analysis.outline.first?.id
            setupFileWatcherIfNeeded()
            if initialURL == nil && !Self.didCheckUntitledRecoveryOnLaunch {
                Self.didCheckUntitledRecoveryOnLaunch = true
                if let draft = DraftRecoveryStore.shared.latestUntitledDraft() {
                    self.pendingRecoveryDraft = draft
                }
            }
        }
    }

    public var displayTitle: String {
        fileURL?.lastPathComponent ?? L10n.tr("common.untitled_md")
    }

    public var parentFolderDisplayPath: String {
        guard let dir = fileURL?.deletingLastPathComponent().path else {
            return L10n.tr("common.unsaved")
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
        clearPreviewUndoHistory()
        markdownText = newText
        isDirty = true
        scheduleAnalysis(for: newText)
    }

    // MARK: - Preview-Mode Undo / Redo

    public var canPreviewUndo: Bool { !previewUndoStack.isEmpty }
    public var canPreviewRedo: Bool { !previewRedoStack.isEmpty }

    func recordPreviewUndoSnapshot(_ previousText: String) {
        if previewUndoStack.last == previousText { return }
        previewUndoStack.append(previousText)
        if previewUndoStack.count > Self.maxPreviewUndoDepth {
            previewUndoStack.removeFirst(previewUndoStack.count - Self.maxPreviewUndoDepth)
        }
        previewRedoStack.removeAll()
    }

    public func clearPreviewUndoHistory() {
        previewUndoStack.removeAll()
        previewRedoStack.removeAll()
    }

    public func performPreviewUndo() {
        guard !isShowingAICandidatePreview, let previous = previewUndoStack.popLast() else { return }
        previewRedoStack.append(markdownText)
        applyPreviewUndoRedoText(previous)
    }

    public func performPreviewRedo() {
        guard !isShowingAICandidatePreview, let next = previewRedoStack.popLast() else { return }
        previewUndoStack.append(markdownText)
        applyPreviewUndoRedoText(next)
    }

    private func applyPreviewUndoRedoText(_ restored: String) {
        guard restored != markdownText else { return }
        markdownText = restored
        isDirty = true
        let maxLen = (restored as NSString).length
        let safeLoc = max(0, min(selectedRange.location, maxLen))
        updateSelection(NSRange(location: safeLoc, length: 0))
        analysis = MarkdownAnalyzer.analyze(restored)
        lintReport = MarkdownLinter.lint(
            restored,
            baseDirectoryURL: fileURL?.deletingLastPathComponent(),
            options: AppSettingsStore.shared.lintOptions
        )
    }

    public func updateSelection(_ range: NSRange) {
        selectedRange = range
        updateCursor(utf16Location: range.location)
        aiStudio.syncScopeWithLiveSelectionIfIdle(in: self)
    }

    public func updateCursor(utf16Location: Int) {
        cursorLocation = utf16Location
        let lc = lineIndex.lineAndColumn(forUTF16Location: utf16Location)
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
        let snapshot = markdownText
        let revSnapshot = markdownRevision
        Task { [weak self] in
            let report = await Task.detached(priority: .userInitiated) {
                MarkdownLinter.lint(snapshot, baseDirectoryURL: baseDir, options: lintOptions)
            }.value
            guard let self, self.markdownRevision == revSnapshot else { return }
            self.lintReport = report
            if announceResult {
                if !lintOptions.enabled {
                    self.showToast(L10n.tr("toast.lint_disabled"))
                } else if report.isEmpty {
                    self.showToast(L10n.tr("toast.lint_passed"))
                } else {
                    self.showToast(L10n.tr("toast.lint_found", report.diagnostics.count, report.errorCount, report.warningCount))
                }
            }
        }
    }

    public func flushPreviewInlineEditIfNeeded() async {
        guard isPreviewInlineEditing, let flush = previewInlineFlushHandler else { return }
        await flush()
    }

    // MARK: - View Modes & Auxiliary Dual-Screen Window

    public func setViewMode(_ mode: EditorViewMode) {
        if mode != .previewOnly, viewMode == .previewOnly, isPreviewInlineEditing, previewInlineFlushHandler != nil {
            Task { @MainActor in
                await self.flushPreviewInlineEditIfNeeded()
                self.applyViewModeImmediately(mode)
            }
            return
        }
        applyViewModeImmediately(mode)
    }

    private func applyViewModeImmediately(_ mode: EditorViewMode) {
        if mode != .editorOnly {
            previousPreviewMode = mode
        }
        if mode != .previewOnly {
            isPreviewInlineEditing = false
        }
        viewMode = mode
        if isFindBarPresented {
            recomputeFindMatches(preferredLocation: cursorLocation, shouldScrollToMatch: false)
        }
    }

    /// Typora-inspired `⌘/` instant toggle between Source Only and Split/Preview
    public func toggleSourceAndPreview() {
        let target: EditorViewMode = (viewMode == .editorOnly) ? previousPreviewMode : .editorOnly
        if target == .editorOnly, viewMode == .previewOnly, isPreviewInlineEditing, previewInlineFlushHandler != nil {
            Task { @MainActor in
                await self.flushPreviewInlineEditIfNeeded()
                self.previousPreviewMode = self.viewMode
                self.applyViewModeImmediately(.editorOnly)
            }
            return
        }
        if viewMode == .editorOnly {
            applyViewModeImmediately(previousPreviewMode)
        } else {
            previousPreviewMode = viewMode
            applyViewModeImmediately(.editorOnly)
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
        let offset = lineIndex.utf16Offset(forOneBasedLine: targetLine)
        let ns = markdownText as NSString
        let safeOffset = max(0, min(offset, ns.length))
        pendingJumpRange = NSRange(location: safeOffset, length: 0)
        jumpRequestToken &+= 1
        if viewMode == .previewOnly {
            viewMode = .split
        }
    }

    public func handlePreviewScrolled(toSourceLine line: Double) {
        let clamped = max(1.0, line)
        topVisibleLine = clamped
        previewDrivenScrollLine = clamped
        previewScrollToken &+= 1
    }

    public func dispatchEditorAction(_ action: PendingEditorAction) {
        if viewMode == .previewOnly {
            if isPreviewInlineEditing, let inlineActionName = Self.previewInlineFormatActionName(for: action) {
                pendingPreviewInlineFormatAction = inlineActionName
                previewInlineFormatToken &+= 1
                return
            }
            isPreviewInlineEditing = false
            viewMode = .split
        }
        pendingEditorAction = action
        commandToken &+= 1
    }

    private static func previewInlineFormatActionName(for action: PendingEditorAction) -> String? {
        switch action {
        case .toggleBold: return "bold"
        case .toggleItalic: return "italic"
        case .toggleUnderline: return "underline"
        case .toggleInlineCode: return "code"
        case .toggleStrikethrough: return "strikethrough"
        case .toggleHighlight: return "highlight"
        case .wrapLink: return "link"
        default: return nil
        }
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
}
