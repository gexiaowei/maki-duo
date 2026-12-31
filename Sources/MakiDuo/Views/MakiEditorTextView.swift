import AppKit
import MakiDuoCore
import SwiftUI
import UniformTypeIdentifiers

public struct MakiEditorTextView: NSViewRepresentable {
    public var session: DocumentSession
    public var settings: AppSettingsStore
    public var isSingleCenteredColumn: Bool
    public var onOpenMarkdownInNewWindow: ((URL) -> Void)?

    // Track explicit dependencies so SwiftUI calls updateNSView whenever any of these change
    private var textSnapshot: String { session.markdownText }
    private var lintSnapshot: MarkdownLintReport { session.lintReport }
    private var jumpToken: Int { session.jumpRequestToken }
    private var previewScrollToken: Int { session.previewScrollToken }
    private var cmdToken: Int { session.commandToken }
    private var findHighlightRev: Int { session.findHighlightRevision }
    private var findScrollToken: Int { session.findScrollRequestToken }
    private var aiPreviewRev: UInt64 { session.aiPreviewRevision }
    private var editorFocusToken: Int { session.editorFocusRestoreToken }
    private var fontSize: Double { settings.editorFontSize }
    private var lineHeight: Double { settings.lineHeightMultiple }
    private var maxWidth: Double { settings.maxContentWidth }
    private var useMono: Bool { settings.useMonospaceEditorFont }
    private var focusMode: Bool { settings.focusMode }
    private var typewriterMode: Bool { settings.typewriterScrolling }
    private var lintEnabled: Bool { settings.lintOptions.enabled }
    private var languageRevision: Int { settings.languageRevision }

    public init(
        session: DocumentSession,
        settings: AppSettingsStore,
        isSingleCenteredColumn: Bool,
        onOpenMarkdownInNewWindow: ((URL) -> Void)? = nil
    ) {
        self.session = session
        self.settings = settings
        self.isSingleCenteredColumn = isSingleCenteredColumn
        self.onOpenMarkdownInNewWindow = onOpenMarkdownInNewWindow
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(session: session, settings: settings, onOpenMarkdownInNewWindow: onOpenMarkdownInNewWindow)
    }

    public func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = true
        scrollView.backgroundColor = NSColor.textBackgroundColor
        scrollView.borderType = .noBorder

        let textStorage = NSTextStorage()
        let layoutManager = NSLayoutManager()
        layoutManager.allowsNonContiguousLayout = true
        layoutManager.delegate = context.coordinator
        textStorage.addLayoutManager(layoutManager)

        let textContainer = NSTextContainer(containerSize: NSSize(width: 600, height: CGFloat.greatestFiniteMagnitude))
        textContainer.widthTracksTextView = true
        textContainer.lineFragmentPadding = 6
        layoutManager.addTextContainer(textContainer)

        let textView = MakiNativeTextView(frame: .zero, textContainer: textContainer)
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.isRichText = false
        textView.allowsUndo = true
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.drawsBackground = true
        textView.backgroundColor = NSColor.textBackgroundColor
        textView.insertionPointColor = NSColor.controlAccentColor

        textView.delegate = context.coordinator
        textView.coordinator = context.coordinator

        scrollView.documentView = textView
        scrollView.contentView.postsBoundsChangedNotifications = true

        context.coordinator.scrollView = scrollView
        context.coordinator.textView = textView
        context.coordinator.startObservingScroll()

        textView.string = session.markdownText
        context.coordinator.updateContainerInsets(isSingleColumn: isSingleCenteredColumn)
        context.coordinator.applySyntaxHighlighting(force: true)

        return scrollView
    }

    public func updateNSView(_ scrollView: NSScrollView, context: Context) {
        let coord = context.coordinator
        coord.session = session
        coord.settings = settings
        coord.onOpenMarkdownInNewWindow = onOpenMarkdownInNewWindow

        guard let textView = coord.textView else { return }

        // Sync external text mutations (e.g. file open, back/forward navigation, preview checkbox toggle)
        if !coord.isUpdatingFromDelegate && textView.string != textSnapshot && !textView.hasMarkedText() {
            let oldSelected = textView.selectedRange()
            textView.string = textSnapshot
            let safeLoc = min(oldSelected.location, (textSnapshot as NSString).length)
            textView.setSelectedRange(NSRange(location: safeLoc, length: 0))
            coord.applySyntaxHighlighting(force: true)
        }

        // Update insets if layout / typewriter / maxWidth changed
        coord.updateContainerInsets(isSingleColumn: isSingleCenteredColumn)

        // Re-apply full NSTextStorage typography only when font, lineHeight, or monospace setting changes
        let typographySignature = "\(fontSize)-\(lineHeight)-\(useMono)"
        if typographySignature != coord.lastTypographySignature && !textView.hasMarkedText() {
            coord.lastTypographySignature = typographySignature
            coord.applySyntaxHighlighting(force: true)
        }

        // Update Focus Mode temporary paragraph dimming without invalidating NSTextStorage layout
        if focusMode != coord.lastFocusModeEnabled && !textView.hasMarkedText() {
            coord.lastFocusModeEnabled = focusMode
            coord.updateFocusModeDimming(forceFull: true)
        }

        // Update Lint squiggles via NSLayoutManager temporary attributes (zero re-parse & zero layout invalidation)
        if (lintEnabled != coord.lastLintEnabled ||
            languageRevision != coord.lastLanguageRevision ||
            lintSnapshot != coord.lastAppliedLintReport) && !textView.hasMarkedText() {
            coord.lastLintEnabled = lintEnabled
            coord.lastLanguageRevision = languageRevision
            coord.lastAppliedLintReport = lintSnapshot
            coord.applyLintHighlights()
        }

        // Handle pending TOC / Diagram jump requests
        if jumpToken != coord.lastHandledJumpToken {
            coord.lastHandledJumpToken = jumpToken
            if let range = session.pendingJumpRange {
                let clampedLoc = min(range.location, (textView.string as NSString).length)
                let clampedLen = min(range.length, (textView.string as NSString).length - clampedLoc)
                let targetRange = NSRange(location: clampedLoc, length: max(0, clampedLen))
                textView.window?.makeFirstResponder(textView)
                textView.setSelectedRange(targetRange)
                textView.scrollRangeToVisible(targetRange)
                textView.showFindIndicator(for: targetRange)
            }
        }

        // Handle formatting & template insertion commands from Menu Bar / Toolbar
        if cmdToken != coord.lastHandledCommandToken {
            coord.lastHandledCommandToken = cmdToken
            if let action = session.pendingEditorAction {
                coord.performEditorAction(action)
            }
        }

        // Handle in-document Find & Replace or AI Review hunk highlights (temporary layout attributes, zero re-parse lag)
        if findHighlightRev != coord.lastHandledFindHighlightRev || aiPreviewRev != coord.lastHandledAIPreviewRev {
            coord.lastHandledFindHighlightRev = findHighlightRev
            coord.lastHandledAIPreviewRev = aiPreviewRev
            coord.applyFindHighlights()
        }

        // Scroll active Find match into view without stealing focus from the search bar
        if findScrollToken != coord.lastHandledFindScrollToken {
            coord.lastHandledFindScrollToken = findScrollToken
            coord.scrollToActiveFindMatch()
        }

        // Sync reverse scroll from Preview -> Editor when user scrolls the preview pane
        if previewScrollToken != coord.lastHandledPreviewScrollToken {
            coord.lastHandledPreviewScrollToken = previewScrollToken
            if settings.syncScrollEnabled {
                coord.scrollEditorToSourceLine(session.previewDrivenScrollLine)
            }
        }

        // Restore editor keyboard focus when Find bar closes
        if editorFocusToken != coord.lastHandledEditorFocusToken {
            coord.lastHandledEditorFocusToken = editorFocusToken
            textView.window?.makeFirstResponder(textView)
            if let range = session.pendingJumpRange {
                let len = (textView.string as NSString).length
                let clampedLoc = max(0, min(range.location, len))
                let clampedLen = max(0, min(range.length, len - clampedLoc))
                let targetRange = NSRange(location: clampedLoc, length: clampedLen)
                textView.setSelectedRange(targetRange)
                textView.scrollRangeToVisible(targetRange)
                session.pendingJumpRange = nil
            }
        }
    }

    // MARK: - Coordinator

    @MainActor
    public final class Coordinator: NSObject, NSTextViewDelegate, @preconcurrency NSLayoutManagerDelegate {
        var session: DocumentSession
        var settings: AppSettingsStore
        var onOpenMarkdownInNewWindow: ((URL) -> Void)?

        weak var scrollView: NSScrollView?
        weak var textView: MakiNativeTextView?

        var isUpdatingFromDelegate = false
        var isPreservingViewportReplacement = false
        var lastTypographySignature = ""
        var lastFocusModeEnabled = false
        var lastLintEnabled = true
        var lastLanguageRevision = -1
        var lastAppliedLintReport: MarkdownLintReport = .empty
        var appliedLintRanges: [NSRange] = []
        var cachedCodeFenceRanges: [NSRange] = []
        var lastFocusActiveParagraphRange: NSRange?
        var lastFocusDocumentLength: Int = -1
        var isScrollSyncCoalesced = false
        var suppressPreviewScrollEchoUntil: TimeInterval = 0
        var lastHandledJumpToken = 0
        var lastHandledPreviewScrollToken = 0
        var lastHandledCommandToken = 0
        var lastHandledFindHighlightRev = 0
        var lastHandledFindScrollToken = 0
        var lastHandledAIPreviewRev: UInt64 = 0
        var lastHandledEditorFocusToken = 0
        private var scrollObserver: NSObjectProtocol?

        init(session: DocumentSession, settings: AppSettingsStore, onOpenMarkdownInNewWindow: ((URL) -> Void)?) {
            self.session = session
            self.settings = settings
            self.onOpenMarkdownInNewWindow = onOpenMarkdownInNewWindow
        }

        deinit {
            if let scrollObserver {
                NotificationCenter.default.removeObserver(scrollObserver)
            }
        }

        func startObservingScroll() {
            guard let clipView = scrollView?.contentView else { return }
            scrollObserver = NotificationCenter.default.addObserver(
                forName: NSView.boundsDidChangeNotification,
                object: clipView,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.handleScrollBoundsChanged()
                }
            }
        }

        func updateContainerInsets(isSingleColumn: Bool) {
            guard let textView, let scrollView else { return }
            let viewWidth = scrollView.contentSize.width
            let horizontalPad: CGFloat
            if isSingleColumn && viewWidth > CGFloat(settings.maxContentWidth) + 56 {
                horizontalPad = floor((viewWidth - CGFloat(settings.maxContentWidth)) / 2.0)
            } else {
                horizontalPad = 26
            }
            let verticalPad: CGFloat = settings.typewriterScrolling
                ? max(120, floor(scrollView.contentSize.height * 0.42))
                : 26

            let targetInset = NSSize(width: max(20, horizontalPad), height: verticalPad)
            if textView.textContainerInset != targetInset {
                textView.textContainerInset = targetInset
            }
        }

        public func textDidChange(_ notification: Notification) {
            guard let textView else { return }
            let previousText = session.markdownText
            isUpdatingFromDelegate = true
            session.updateMarkdownFromEditor(textView.string)
            isUpdatingFromDelegate = false

            if !textView.hasMarkedText() {
                applySyntaxHighlighting(force: false, previousText: previousText)
                if settings.typewriterScrolling && !isPreservingViewportReplacement {
                    centerCaretInViewport()
                }
            }
        }

        public func textViewDidChangeSelection(_ notification: Notification) {
            guard let textView else { return }
            session.updateSelection(textView.selectedRange())
            if settings.focusMode && !textView.hasMarkedText() {
                updateFocusModeDimming(forceFull: false)
            }
        }

        func centerCaretInViewport() {
            guard let textView,
                  let scrollView,
                  let layoutManager = textView.layoutManager,
                  let textContainer = textView.textContainer else { return }
            let sel = textView.selectedRange()
            let glyphRange = layoutManager.glyphRange(forCharacterRange: sel, actualCharacterRange: nil)
            var rect = layoutManager.boundingRect(forGlyphRange: glyphRange, in: textContainer)
            if rect.height == 0 {
                rect.size.height = CGFloat(settings.editorFontSize * settings.lineHeightMultiple)
            }
            let caretY = rect.midY + textView.textContainerOrigin.y
            let viewportHeight = scrollView.contentSize.height
            let targetY = max(0, caretY - viewportHeight * 0.46)
            scrollView.contentView.scroll(to: NSPoint(x: 0, y: targetY))
            scrollView.reflectScrolledClipView(scrollView.contentView)
        }

        func handleScrollBoundsChanged() {
            guard ProcessInfo.processInfo.systemUptime >= suppressPreviewScrollEchoUntil else { return }
            guard !isScrollSyncCoalesced else { return }
            isScrollSyncCoalesced = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.isScrollSyncCoalesced = false
                self.flushTopVisibleLineFromViewport()
            }
        }

        private func flushTopVisibleLineFromViewport() {
            guard ProcessInfo.processInfo.systemUptime >= suppressPreviewScrollEchoUntil else { return }
            guard let textView,
                  let scrollView,
                  let layoutManager = textView.layoutManager,
                  let textContainer = textView.textContainer else { return }

            let visibleRect = scrollView.documentVisibleRect
            let topYInContainer = max(0, visibleRect.minY - textView.textContainerOrigin.y + 8)
            let probePoint = NSPoint(x: 12, y: topYInContainer)
            let glyphIdx = layoutManager.glyphIndex(for: probePoint, in: textContainer)
            let charIdx = layoutManager.characterIndexForGlyph(at: glyphIdx)

            let ns = textView.string as NSString
            guard ns.length > 0 else {
                session.topVisibleLine = 1.0
                return
            }

            let clampedChar = min(charIdx, ns.length - 1)
            let lineInt = session.lineIndex.lineAndColumn(forUTF16Location: clampedChar).line
            let lineCharRange = session.lineIndex.lineRange(forOneBasedLine: lineInt)
            let lineGlyphRange = layoutManager.glyphRange(
                forCharacterRange: lineCharRange,
                actualCharacterRange: nil
            )
            let lineRect = layoutManager.boundingRect(forGlyphRange: lineGlyphRange, in: textContainer)
            var fraction = 0.0
            if lineRect.height > 1 {
                fraction = Double(max(0, min(1, (topYInContainer - lineRect.minY) / lineRect.height)))
            }
            session.topVisibleLine = Double(lineInt) + fraction
        }

        func scrollEditorToSourceLine(_ targetLine: Double) {
            guard let textView,
                  let scrollView,
                  let layoutManager = textView.layoutManager,
                  let textContainer = textView.textContainer else { return }

            suppressPreviewScrollEchoUntil = ProcessInfo.processInfo.systemUptime + 0.16
            if targetLine <= 1.08 {
                scrollView.contentView.scroll(to: .zero)
                scrollView.reflectScrolledClipView(scrollView.contentView)
                return
            }

            let wholeLine = max(1, Int(floor(targetLine)))
            let fraction = CGFloat(max(0.0, min(1.0, targetLine - Double(wholeLine))))
            let lineCharRange = session.lineIndex.lineRange(forOneBasedLine: wholeLine)
            layoutManager.ensureLayout(forCharacterRange: lineCharRange)
            let lineGlyphRange = layoutManager.glyphRange(forCharacterRange: lineCharRange, actualCharacterRange: nil)
            let lineRect = layoutManager.boundingRect(forGlyphRange: lineGlyphRange, in: textContainer)

            let targetYInDoc = max(0, textView.textContainerOrigin.y + lineRect.minY + lineRect.height * fraction - 8)
            let maxScrollY = max(0, textView.frame.height - scrollView.contentSize.height)
            let clampedY = min(targetYInDoc, maxScrollY)
            scrollView.contentView.scroll(to: NSPoint(x: 0, y: clampedY))
            scrollView.reflectScrolledClipView(scrollView.contentView)
        }

        // MARK: - Formatting & Quick-Insert Actions

        func performEditorAction(_ action: DocumentSession.PendingEditorAction) {
            guard let textView else { return }
            let current = textView.string
            let sel = textView.selectedRange()

            let rep: TextReplacement
            switch action {
            case .toggleBold:
                rep = EditorCommands.toggleInlineWrap(in: current, selectedRange: sel, marker: "**")
            case .toggleItalic:
                rep = EditorCommands.toggleInlineWrap(in: current, selectedRange: sel, marker: "*")
            case .toggleUnderline:
                rep = EditorCommands.toggleUnderline(in: current, selectedRange: sel)
            case .toggleInlineCode:
                rep = EditorCommands.toggleInlineWrap(in: current, selectedRange: sel, marker: "`")
            case .toggleStrikethrough:
                rep = EditorCommands.toggleInlineWrap(in: current, selectedRange: sel, marker: "~~")
            case .toggleHighlight:
                rep = EditorCommands.toggleHighlight(in: current, selectedRange: sel)
            case .wrapLink:
                rep = EditorCommands.wrapLink(in: current, selectedRange: sel)
            case .clearFormatting:
                rep = EditorCommands.clearFormatting(in: current, selectedRange: sel)
            case .setHeading(let lvl):
                rep = EditorCommands.setHeadingLevel(in: current, selectedRange: sel, level: lvl)
            case .setParagraph:
                rep = EditorCommands.setParagraph(in: current, selectedRange: sel)
            case .toggleBlockquote:
                rep = EditorCommands.toggleBlockquote(in: current, selectedRange: sel)
            case .toggleOrderedList:
                rep = EditorCommands.toggleOrderedList(in: current, selectedRange: sel)
            case .toggleUnorderedList:
                let marker = settings.formatOptions.unorderedListMarker.rawValue
                rep = EditorCommands.toggleUnorderedList(in: current, selectedRange: sel, marker: marker)
            case .toggleTaskList:
                rep = EditorCommands.toggleTaskList(in: current, selectedRange: sel)
            case .insertCodeBlock:
                rep = EditorCommands.insertCodeBlock(in: current, selectedRange: sel)
            case .insertMathBlock:
                rep = EditorCommands.insertMathBlock(in: current, selectedRange: sel)
            case .insertHorizontalRule:
                rep = EditorCommands.insertHorizontalRule(in: current, selectedRange: sel)
            case .insertParagraphAbove:
                rep = EditorCommands.insertParagraphAbove(in: current, selectedRange: sel)
            case .insertParagraphBelow:
                rep = EditorCommands.insertParagraphBelow(in: current, selectedRange: sel)
            case .pasteAsPlainText:
                textView.pasteAsPlainTextAction(nil)
                return
            case .smartPasteMarkdown:
                textView.performSmartPaste(forceSmartHTML: true)
                return
            case .insertSnippet(let snippet):
                let prefix = (sel.location > 0 && (current as NSString).character(at: sel.location - 1) != 10) ? "\n\n" : ""
                let full = "\(prefix)\(snippet)\n"
                rep = TextReplacement(
                    replaceRange: sel,
                    replacementText: full,
                    newSelectedRange: NSRange(location: sel.location + (full as NSString).length, length: 0)
                )
            case .replaceRange(let explicit):
                rep = explicit
            case .replaceRangePreservingViewport(let explicit):
                applyTextReplacement(explicit, in: textView, preserveViewport: true)
                return
            }

            applyTextReplacement(rep, in: textView, preserveViewport: false)
        }

        private struct ViewportAnchorSnapshot {
            let visibleOriginY: CGFloat
            let anchorCharOffset: Int?
            let anchorGlyphMinY: CGFloat
        }

        private func captureViewportAnchorSnapshot(for replaceRange: NSRange, in textView: NSTextView) -> ViewportAnchorSnapshot? {
            guard let scrollView,
                  let layoutManager = textView.layoutManager,
                  let textContainer = textView.textContainer else { return nil }
            let originY = scrollView.documentVisibleRect.origin.y
            let oldLen = (textView.string as NSString).length
            guard oldLen > 0, originY > 0.5 else {
                return ViewportAnchorSnapshot(visibleOriginY: originY, anchorCharOffset: nil, anchorGlyphMinY: 0)
            }
            let topYInContainer = max(0, originY - textView.textContainerOrigin.y + 8)
            let topGlyph = layoutManager.glyphIndex(for: NSPoint(x: 12, y: topYInContainer), in: textContainer)
            let topChar = min(oldLen - 1, layoutManager.characterIndexForGlyph(at: topGlyph))
            if NSMaxRange(replaceRange) <= topChar {
                let anchorGlyph = layoutManager.glyphIndexForCharacter(at: topChar)
                let anchorMinY = layoutManager.lineFragmentRect(forGlyphAt: anchorGlyph, effectiveRange: nil).minY
                return ViewportAnchorSnapshot(visibleOriginY: originY, anchorCharOffset: topChar, anchorGlyphMinY: anchorMinY)
            }
            return ViewportAnchorSnapshot(visibleOriginY: originY, anchorCharOffset: nil, anchorGlyphMinY: 0)
        }

        private func restoreEditorViewport(
            snapshot: ViewportAnchorSnapshot?,
            replaceRange: NSRange,
            replacementLength: Int,
            savedTopLine: Double
        ) {
            suppressPreviewScrollEchoUntil = ProcessInfo.processInfo.systemUptime + 0.20
            defer {
                session.topVisibleLine = savedTopLine
            }
            guard let textView,
                  let scrollView,
                  let layoutManager = textView.layoutManager,
                  let textContainer = textView.textContainer,
                  let snapshot else { return }

            var targetY = snapshot.visibleOriginY
            let newLen = (textView.string as NSString).length
            let deltaUTF16 = replacementLength - replaceRange.length

            if let oldAnchorChar = snapshot.anchorCharOffset, newLen > 0 {
                let newAnchorChar = max(0, min(newLen - 1, oldAnchorChar + deltaUTF16))
                layoutManager.ensureLayout(forCharacterRange: NSRange(location: 0, length: newAnchorChar + 1))
                let newAnchorGlyph = layoutManager.glyphIndexForCharacter(at: newAnchorChar)
                let newAnchorMinY = layoutManager.lineFragmentRect(forGlyphAt: newAnchorGlyph, effectiveRange: nil).minY
                targetY += (newAnchorMinY - snapshot.anchorGlyphMinY)
            }

            targetY = max(0, targetY)
            let ensureRect = NSRect(
                x: 0,
                y: max(0, targetY - textView.textContainerOrigin.y),
                width: max(1, textContainer.containerSize.width),
                height: scrollView.contentSize.height + 240
            )
            layoutManager.ensureLayout(forBoundingRect: ensureRect, in: textContainer)
            textView.layoutSubtreeIfNeeded()

            let maxScrollY = max(0, textView.frame.height - scrollView.contentSize.height)
            let clampedY = max(0, min(targetY, maxScrollY))
            if abs(scrollView.documentVisibleRect.origin.y - clampedY) > 0.5 {
                scrollView.contentView.scroll(to: NSPoint(x: 0, y: clampedY))
                scrollView.reflectScrolledClipView(scrollView.contentView)
            }
        }

        func applyTextReplacement(_ rep: TextReplacement, in textView: NSTextView, preserveViewport: Bool = false) {
            let savedTopLine = session.topVisibleLine
            let viewportSnapshot = preserveViewport ? captureViewportAnchorSnapshot(for: rep.replaceRange, in: textView) : nil
            if preserveViewport {
                suppressPreviewScrollEchoUntil = ProcessInfo.processInfo.systemUptime + 0.20
                isPreservingViewportReplacement = true
            }
            defer {
                isPreservingViewportReplacement = false
            }
            if textView.shouldChangeText(in: rep.replaceRange, replacementString: rep.replacementText) {
                textView.textStorage?.replaceCharacters(in: rep.replaceRange, with: rep.replacementText)
                textView.didChangeText()
                let maxLen = (textView.string as NSString).length
                let loc = min(rep.newSelectedRange.location, maxLen)
                let len = min(rep.newSelectedRange.length, maxLen - loc)
                textView.setSelectedRange(NSRange(location: loc, length: max(0, len)))
                if preserveViewport {
                    restoreEditorViewport(
                        snapshot: viewportSnapshot,
                        replaceRange: rep.replaceRange,
                        replacementLength: (rep.replacementText as NSString).length,
                        savedTopLine: savedTopLine
                    )
                } else {
                    textView.scrollRangeToVisible(textView.selectedRange())
                }
            }
        }

        func applyFindHighlights() {
            guard let textView, let layoutManager = textView.layoutManager else { return }
            let fullLen = (textView.string as NSString).length
            guard fullLen > 0 else { return }

            let fullRange = NSRange(location: 0, length: fullLen)
            layoutManager.removeTemporaryAttribute(.backgroundColor, forCharacterRange: fullRange)

            let isDark = textView.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua

            if session.isFindBarPresented, !session.findMatches.isEmpty {
                let normalBG = NSColor.systemYellow.withAlphaComponent(isDark ? 0.28 : 0.34)
                let activeBG = NSColor.systemOrange.withAlphaComponent(isDark ? 0.62 : 0.56)
                let activeIndex = session.activeFindMatchIndex

                for (idx, match) in session.findMatches.enumerated() {
                    let r = match.range
                    guard r.location >= 0, r.length > 0, NSMaxRange(r) <= fullLen else { continue }
                    layoutManager.addTemporaryAttribute(
                        .backgroundColor,
                        value: (idx == activeIndex) ? activeBG : normalBG,
                        forCharacterRange: r
                    )
                }
                return
            }

            // Highlight changed source blocks while AI Review is active
            let aiHighlights = session.aiStudio.activeEditorHighlightRanges
            if !aiHighlights.all.isEmpty {
                let hunkBG = NSColor.controlAccentColor.withAlphaComponent(isDark ? 0.14 : 0.10)
                let focusedHunkBG = NSColor.controlAccentColor.withAlphaComponent(isDark ? 0.28 : 0.20)
                for r in aiHighlights.all {
                    guard r.location >= 0, r.length > 0, NSMaxRange(r) <= fullLen else { continue }
                    let isFocused = (aiHighlights.focused == r)
                    layoutManager.addTemporaryAttribute(
                        .backgroundColor,
                        value: isFocused ? focusedHunkBG : hunkBG,
                        forCharacterRange: r
                    )
                }
            }
        }

        func scrollToActiveFindMatch() {
            guard let textView,
                  session.isFindBarPresented,
                  let match = session.activeFindMatch else { return }
            let fullLen = (textView.string as NSString).length
            let loc = max(0, min(match.range.location, fullLen))
            let len = max(0, min(match.range.length, fullLen - loc))
            let targetRange = NSRange(location: loc, length: len)
            textView.setSelectedRange(targetRange)
            textView.scrollRangeToVisible(targetRange)
            if targetRange.length > 0 {
                textView.showFindIndicator(for: targetRange)
            }
        }
    }
}
