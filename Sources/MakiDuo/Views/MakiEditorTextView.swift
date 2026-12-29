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
    private var analysisSnapshot: MarkdownAnalysis { session.analysis }
    private var lintSnapshot: MarkdownLintReport { session.lintReport }
    private var jumpToken: Int { session.jumpRequestToken }
    private var cmdToken: Int { session.commandToken }
    private var findHighlightRev: Int { session.findHighlightRevision }
    private var findScrollToken: Int { session.findScrollRequestToken }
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

        // Re-apply styling if typography, focus mode, analysis, or lint diagnostics changed
        let lintSig = lintEnabled ? lintSnapshot.diagnostics.map(\.id).joined(separator: ",") : "off"
        let styleSignature = "\(fontSize)-\(lineHeight)-\(useMono)-\(focusMode)-\(analysisSnapshot.tokens.count)-\(analysisSnapshot.outline.count)-\(lintSig)-\(languageRevision)"
        if styleSignature != coord.lastStyleSignature && !textView.hasMarkedText() {
            coord.lastStyleSignature = styleSignature
            coord.applySyntaxHighlighting(force: false)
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

        // Handle in-document Find & Replace highlights (temporary layout attributes, zero re-parse lag)
        if findHighlightRev != coord.lastHandledFindHighlightRev {
            coord.lastHandledFindHighlightRev = findHighlightRev
            coord.applyFindHighlights()
        }

        // Scroll active Find match into view without stealing focus from the search bar
        if findScrollToken != coord.lastHandledFindScrollToken {
            coord.lastHandledFindScrollToken = findScrollToken
            coord.scrollToActiveFindMatch()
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
    public final class Coordinator: NSObject, NSTextViewDelegate {
        var session: DocumentSession
        var settings: AppSettingsStore
        var onOpenMarkdownInNewWindow: ((URL) -> Void)?

        weak var scrollView: NSScrollView?
        weak var textView: MakiNativeTextView?

        var isUpdatingFromDelegate = false
        var lastStyleSignature = ""
        var lastHandledJumpToken = 0
        var lastHandledCommandToken = 0
        var lastHandledFindHighlightRev = 0
        var lastHandledFindScrollToken = 0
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
            isUpdatingFromDelegate = true
            session.updateMarkdownFromEditor(textView.string)
            isUpdatingFromDelegate = false

            if !textView.hasMarkedText() {
                applySyntaxHighlighting(force: false)
                if settings.typewriterScrolling {
                    centerCaretInViewport()
                }
            }
        }

        public func textViewDidChangeSelection(_ notification: Notification) {
            guard let textView else { return }
            session.updateSelection(textView.selectedRange())
            if settings.focusMode && !textView.hasMarkedText() {
                applySyntaxHighlighting(force: false)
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
            let lineInt = MarkdownAnalyzer.lineAndColumn(in: textView.string, utf16Location: clampedChar).line
            let lineGlyphRange = layoutManager.glyphRange(
                forCharacterRange: ns.lineRange(for: NSRange(location: clampedChar, length: 0)),
                actualCharacterRange: nil
            )
            let lineRect = layoutManager.boundingRect(forGlyphRange: lineGlyphRange, in: textContainer)
            var fraction = 0.0
            if lineRect.height > 1 {
                fraction = Double(max(0, min(1, (topYInContainer - lineRect.minY) / lineRect.height)))
            }
            session.topVisibleLine = Double(lineInt) + fraction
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
            }

            applyTextReplacement(rep, in: textView)
        }

        func applyTextReplacement(_ rep: TextReplacement, in textView: NSTextView) {
            if textView.shouldChangeText(in: rep.replaceRange, replacementString: rep.replacementText) {
                textView.textStorage?.replaceCharacters(in: rep.replaceRange, with: rep.replacementText)
                textView.didChangeText()
                let maxLen = (textView.string as NSString).length
                let loc = min(rep.newSelectedRange.location, maxLen)
                let len = min(rep.newSelectedRange.length, maxLen - loc)
                textView.setSelectedRange(NSRange(location: loc, length: max(0, len)))
                textView.scrollRangeToVisible(textView.selectedRange())
            }
        }

        // MARK: - Live AST/Token Syntax Highlighting (Light & Dark Adaptive + Focus Mode)

        func applySyntaxHighlighting(force: Bool) {
            guard let textView, !textView.hasMarkedText(), let storage = textView.textStorage else { return }
            let fullLen = storage.length
            guard fullLen > 0 else { return }

            let fullRange = NSRange(location: 0, length: fullLen)
            let baseSize = CGFloat(settings.editorFontSize)
            let baseFont: NSFont = settings.useMonospaceEditorFont
                ? NSFont.monospacedSystemFont(ofSize: baseSize, weight: .regular)
                : NSFont.systemFont(ofSize: baseSize, weight: .regular)
            let boldBaseFont: NSFont = settings.useMonospaceEditorFont
                ? NSFont.monospacedSystemFont(ofSize: baseSize, weight: .bold)
                : NSFont.systemFont(ofSize: baseSize, weight: .bold)
            let italicBaseFont: NSFont = NSFontManager.shared.convert(baseFont, toHaveTrait: .italicFontMask)
            let monoFont = NSFont.monospacedSystemFont(ofSize: max(11, baseSize * 0.93), weight: .regular)

            let paraStyle = NSMutableParagraphStyle()
            paraStyle.lineHeightMultiple = CGFloat(settings.lineHeightMultiple)
            paraStyle.paragraphSpacing = round(baseSize * 0.42)

            let isDark = textView.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let primaryFG = NSColor.labelColor
            let punctColor = NSColor.tertiaryLabelColor
            let codeBlockBG = isDark
                ? NSColor(calibratedWhite: 1.0, alpha: 0.055)
                : NSColor(calibratedRed: 0.95, green: 0.96, blue: 0.98, alpha: 1.0)
            let inlineCodeFG = isDark
                ? NSColor(calibratedRed: 0.98, green: 0.56, blue: 0.52, alpha: 1.0)
                : NSColor(calibratedRed: 0.76, green: 0.16, blue: 0.32, alpha: 1.0)
            let quoteFG = NSColor.secondaryLabelColor

            // Compute fast local analysis on current text so keystrokes highlight with 0ms lag
            let liveAnalysis = MarkdownAnalyzer.analyze(textView.string)

            storage.beginEditing()
            storage.setAttributes([
                .font: baseFont,
                .foregroundColor: primaryFG,
                .paragraphStyle: paraStyle
            ], range: fullRange)

            func safe(_ r: NSRange) -> NSRange? {
                guard r.location >= 0 && NSMaxRange(r) <= fullLen && r.length > 0 else { return nil }
                return r
            }

            for token in liveAnalysis.tokens {
                guard let tr = safe(token.range) else { continue }
                switch token.kind {
                case let .heading(level, markerRange, titleRange):
                    let scales: [CGFloat] = [1.56, 1.35, 1.20, 1.10, 1.04, 1.0]
                    let scale = scales[max(0, min(5, level - 1))]
                    let hFont = NSFont.systemFont(ofSize: round(baseSize * scale), weight: level <= 2 ? .bold : .semibold)
                    if let titleR = safe(titleRange) {
                        storage.addAttributes([.font: hFont, .foregroundColor: primaryFG], range: titleR)
                    }
                    if let markR = safe(markerRange) {
                        let mFont = NSFont.monospacedSystemFont(ofSize: max(12, round(baseSize * scale * 0.78)), weight: .regular)
                        storage.addAttributes([.font: mFont, .foregroundColor: punctColor], range: markR)
                    }

                case let .fencedCodeBlock(_, _, fenceRanges):
                    storage.addAttributes([
                        .font: monoFont,
                        .backgroundColor: codeBlockBG
                    ], range: tr)
                    for fr in fenceRanges {
                        if let sfr = safe(fr) {
                            storage.addAttribute(.foregroundColor, value: punctColor, range: sfr)
                        }
                    }

                case let .blockquote(callout):
                    let color: NSColor
                    switch callout {
                    case "WARNING": color = .systemOrange
                    case "CAUTION": color = .systemRed
                    case "IMPORTANT": color = .systemPurple
                    case "TIP": color = .systemGreen
                    case "NOTE": color = .systemBlue
                    default: color = quoteFG
                    }
                    storage.addAttribute(.foregroundColor, value: color, range: tr)

                case .listMarker:
                    storage.addAttribute(.foregroundColor, value: NSColor.controlAccentColor, range: tr)

                case let .taskCheckbox(checked):
                    storage.addAttributes([
                        .font: monoFont,
                        .foregroundColor: checked ? NSColor.systemGreen : NSColor.controlAccentColor
                    ], range: tr)

                case .horizontalRule:
                    storage.addAttribute(.foregroundColor, value: punctColor, range: tr)

                case let .bold(markers, inner):
                    if let ir = safe(inner) {
                        storage.addAttribute(.font, value: boldBaseFont, range: ir)
                    }
                    for mr in markers {
                        if let smr = safe(mr) { storage.addAttribute(.foregroundColor, value: punctColor, range: smr) }
                    }

                case let .italic(markers, inner):
                    if let ir = safe(inner) {
                        storage.addAttribute(.font, value: italicBaseFont, range: ir)
                    }
                    for mr in markers {
                        if let smr = safe(mr) { storage.addAttribute(.foregroundColor, value: punctColor, range: smr) }
                    }

                case let .strikethrough(markers, inner):
                    if let ir = safe(inner) {
                        storage.addAttributes([
                            .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                            .foregroundColor: NSColor.secondaryLabelColor
                        ], range: ir)
                    }
                    for mr in markers {
                        if let smr = safe(mr) { storage.addAttribute(.foregroundColor, value: punctColor, range: smr) }
                    }

                case .inlineCode:
                    storage.addAttributes([
                        .font: monoFont,
                        .foregroundColor: inlineCodeFG,
                        .backgroundColor: codeBlockBG
                    ], range: tr)

                case let .link(labelRange, urlRange, _, isImage):
                    storage.addAttribute(.foregroundColor, value: punctColor, range: tr)
                    if let lr = safe(labelRange) {
                        storage.addAttributes([
                            .foregroundColor: isImage ? NSColor.systemTeal : NSColor.controlAccentColor,
                            .underlineStyle: NSUnderlineStyle.single.rawValue
                        ], range: lr)
                    }
                    if let ur = safe(urlRange) {
                        storage.addAttributes([
                            .font: monoFont,
                            .foregroundColor: NSColor.secondaryLabelColor
                        ], range: ur)
                    }
                }
            }

            // Inline Syntax Lint Underlines & Hover Tooltips
            if settings.lintOptions.enabled && !session.lintReport.isEmpty {
                for diag in session.lintReport.diagnostics {
                    guard let dr = safe(diag.range) else { continue }
                    let underlineColor: NSColor
                    switch diag.severity {
                    case .error: underlineColor = .systemRed
                    case .warning: underlineColor = .systemOrange
                    case .info: underlineColor = .systemBlue.withAlphaComponent(0.75)
                    }
                    let style = NSUnderlineStyle.single.rawValue | NSUnderlineStyle.patternDot.rawValue
                    storage.addAttributes([
                        .underlineStyle: style,
                        .underlineColor: underlineColor,
                        .toolTip: "[\(diag.severity.displayName)] \(diag.message)"
                    ], range: dr)
                }
            }

            // Focus Mode: dim all paragraphs except the active paragraph containing the cursor
            if settings.focusMode {
                let cursor = textView.selectedRange().location
                if let activePara = MarkdownAnalyzer.activeParagraphRange(in: liveAnalysis.paragraphRanges, cursorLocation: cursor) {
                    let dimmed = primaryFG.withAlphaComponent(0.28)
                    if activePara.location > 0 {
                        storage.addAttribute(.foregroundColor, value: dimmed, range: NSRange(location: 0, length: activePara.location))
                    }
                    let afterStart = NSMaxRange(activePara)
                    if afterStart < fullLen {
                        storage.addAttribute(.foregroundColor, value: dimmed, range: NSRange(location: afterStart, length: fullLen - afterStart))
                    }
                }
            }

            storage.endEditing()

            // Keep typingAttributes clean so next typed character doesn't inherit dim/code background
            textView.typingAttributes = [
                .font: baseFont,
                .foregroundColor: primaryFG,
                .paragraphStyle: paraStyle
            ]

            applyFindHighlights()
        }

        func applyFindHighlights() {
            guard let textView, let layoutManager = textView.layoutManager else { return }
            let fullLen = (textView.string as NSString).length
            guard fullLen > 0 else { return }

            let fullRange = NSRange(location: 0, length: fullLen)
            layoutManager.removeTemporaryAttribute(.backgroundColor, forCharacterRange: fullRange)

            guard session.isFindBarPresented, !session.findMatches.isEmpty else { return }

            let isDark = textView.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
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

// MARK: - Custom Native NSTextView Subclass (Smart Paste, Image Paste, Table Keys, Typora Context Menu)

@MainActor
public final class MakiNativeTextView: NSTextView {
    weak var coordinator: MakiEditorTextView.Coordinator?

    private static let internalSourcePasteboardType = NSPasteboard.PasteboardType("com.makiduo.internal-markdown-source")

    public override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        // AppKit can switch the editor's appearance without a SwiftUI update.
        coordinator?.applySyntaxHighlighting(force: true)
    }

    private static let supportedImageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "gif", "webp", "svg", "heic", "tiff", "bmp"
    ]

    public override func copy(_ sender: Any?) {
        super.copy(sender)
        NSPasteboard.general.setData(Data([1]), forType: Self.internalSourcePasteboardType)
    }

    public override func cut(_ sender: Any?) {
        super.cut(sender)
        NSPasteboard.general.setData(Data([1]), forType: Self.internalSourcePasteboardType)
    }

    public override func insertNewline(_ sender: Any?) {
        if let coord = coordinator,
           coord.settings.smartListContinuation,
           !hasMarkedText(),
           let rep = EditorCommands.smartNewline(in: self.string, selectedRange: self.selectedRange()) {
            coord.applyTextReplacement(rep, in: self)
            return
        }
        super.insertNewline(sender)
    }

    public override func keyDown(with event: NSEvent) {
        if let coord = coordinator, !hasMarkedText() {
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

            // Tab / Shift+Tab inside GFM table navigates cells (and appends row on last cell)
            if event.keyCode == 48 && flags.subtracting([.shift]).isEmpty {
                let isShift = flags.contains(.shift)
                if let rep = MarkdownTableEngine.navigateCell(
                    in: self.string,
                    selectedRange: self.selectedRange(),
                    backward: isShift
                ) {
                    if rep.replaceRange.length > 0 || !rep.replacementText.isEmpty {
                        coord.applyTextReplacement(rep, in: self)
                    } else {
                        setSelectedRange(rep.newSelectedRange)
                        scrollRangeToVisible(rep.newSelectedRange)
                    }
                    return
                }
            }

            // ⌘↩ inside GFM table inserts a new blank row below
            if event.keyCode == 36 && flags == [.command] {
                if let rep = MarkdownTableEngine.insertRowBelow(in: self.string, selectedRange: self.selectedRange()) {
                    coord.applyTextReplacement(rep, in: self)
                    return
                }
            }
        }
        super.keyDown(with: event)
    }

    public override func paste(_ sender: Any?) {
        performSmartPaste(forceSmartHTML: false)
    }

    @objc public func pasteAsPlainTextAction(_ sender: Any?) {
        guard let plain = NSPasteboard.general.string(forType: .string) else {
            super.pasteAsPlainText(sender)
            return
        }
        insertSnippetAtSelection(plain)
    }

    func performSmartPaste(forceSmartHTML: Bool) {
        guard let coord = coordinator else {
            super.paste(nil)
            return
        }
        let pb = NSPasteboard.general

        // 1. Finder image file URL(s)
        if !forceSmartHTML,
           let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           !urls.isEmpty {
            let imageURLs = urls.filter { Self.supportedImageExtensions.contains($0.pathExtension.lowercased()) }
            if !imageURLs.isEmpty {
                let snippets = imageURLs.compactMap { coord.session.importDroppedImageFile($0) }
                if !snippets.isEmpty {
                    insertSnippetAtSelection(snippets.joined(separator: "\n"))
                    return
                }
            }
        }

        let plainText = pb.string(forType: .string)
        let htmlText = pb.string(forType: .html)
        let isInternalCopy = pb.data(forType: Self.internalSourcePasteboardType) != nil

        // 2. Raw bitmap screenshot / browser "Copy Image" / WeChat & Feishu copied image
        // Fix compound clipboard edge case: copying an image often puts both image bytes AND a filename/URL string or single <img> HTML!
        if !forceSmartHTML, shouldTreatClipboardAsImage(pb: pb, plainText: plainText, htmlText: htmlText) {
            if let pngData = extractClipboardPNGData(from: pb),
               let snippet = coord.session.savePastedImageData(pngData, fileExtension: "png") {
                insertSnippetAtSelection(snippet)
                return
            }
        }

        // 3. Pasting a URL onto selected text -> `[selectedText](url)`
        if !forceSmartHTML,
           coord.settings.smartPasteAutoLinkURL,
           let plainText,
           let linkRep = EditorCommands.smartPasteURL(in: self.string, selectedRange: self.selectedRange(), urlString: plainText) {
            coord.applyTextReplacement(linkRep, in: self)
            coord.session.showToast(L10n.tr("toast.smart_url_link"))
            return
        }

        // 4. Smart Paste: HTML -> Clean GFM Markdown
        let shouldConvertHTML = forceSmartHTML || (coord.settings.smartPasteEnabled && !isInternalCopy)
        if shouldConvertHTML,
           let htmlText,
           let converted = SmartPasteConverter.convertHTMLToMarkdown(htmlText) {
            insertSnippetAtSelection(converted.markdown)
            if coord.settings.smartPasteDownloadRemoteImages && !converted.remoteImageURLs.isEmpty {
                coord.session.localizeRemoteImages(converted.remoteImageURLs)
            }
            if forceSmartHTML {
                coord.session.showToast(L10n.tr("toast.smart_paste_markdown"))
            }
            return
        }

        // 5. Fallback to standard plain paste
        if let plainText {
            insertSnippetAtSelection(plainText)
        } else {
            super.paste(nil)
        }
    }

    private func shouldTreatClipboardAsImage(pb: NSPasteboard, plainText: String?, htmlText: String?) -> Bool {
        let hasBitmap = (pb.data(forType: .png) != nil) || (pb.data(forType: .tiff) != nil)
        guard hasBitmap else { return false }

        // Pure screenshot / image data with no text
        guard let rawText = plainText?.trimmingCharacters(in: .whitespacesAndNewlines), !rawText.isEmpty else {
            return true
        }

        // If HTML is present and represents ONLY a single image (browser "Copy Image")
        if let htmlText,
           let parsed = SmartPasteConverter.convertHTMLToMarkdown(htmlText),
           parsed.isSingleImageOnly {
            return true
        }

        // If plain text is just an image filename (e.g. `image.png`, `截屏2026.png`) or an image URL
        if !rawText.contains("\n") && rawText.count < 512 {
            let lower = rawText.lowercased()
            if Self.supportedImageExtensions.contains(where: { lower.hasSuffix(".\($0)") }) {
                return true
            }
            if let url = URL(string: rawText),
               Self.supportedImageExtensions.contains(url.pathExtension.lowercased()) {
                return true
            }
        }

        return false
    }

    private func extractClipboardPNGData(from pb: NSPasteboard) -> Data? {
        if let pngData = pb.data(forType: .png) {
            return pngData
        }
        if let tiffData = pb.data(forType: .tiff),
           let rep = NSBitmapImageRep(data: tiffData),
           let pngData = rep.representation(using: .png, properties: [:]) {
            return pngData
        }
        return nil
    }

    // MARK: - Typora-Inspired Native Context Menu

    public override func menu(for event: NSEvent) -> NSMenu? {
        guard let coord = coordinator else { return super.menu(for: event) }

        // Move caret to right-click location if there is no active selection covering it
        let clickPoint = convert(event.locationInWindow, from: nil)
        let charIdx = characterIndexForInsertion(at: clickPoint)
        let curSel = selectedRange()
        if curSel.length == 0 || !NSLocationInRange(charIdx, curSel) {
            let clamped = max(0, min(charIdx, (self.string as NSString).length))
            setSelectedRange(NSRange(location: clamped, length: 0))
        }

        let menu = NSMenu(title: L10n.tr("context.menu.edit"))
        menu.autoenablesItems = false
        let settings = coord.settings
        let hasSelection = selectedRange().length > 0
        let activeSelLoc = selectedRange().location
        let currentParaKind = EditorCommands.detectParagraphKind(in: self.string, atUTF16Location: activeSelLoc)
        let locatedTable = MarkdownTableEngine.locateTable(in: self.string, atUTF16Location: activeSelLoc)

        // 1. Standard Clipboard Group
        let cutItem = NSMenuItem(title: L10n.tr("context.menu.cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "")
        cutItem.target = self
        cutItem.isEnabled = hasSelection
        menu.addItem(cutItem)

        let copyItem = NSMenuItem(title: L10n.tr("context.menu.copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "")
        copyItem.target = self
        copyItem.isEnabled = hasSelection
        menu.addItem(copyItem)

        let pasteItem = NSMenuItem(title: L10n.tr("context.menu.paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "")
        pasteItem.target = self
        menu.addItem(pasteItem)

        // Copy / Paste As... Submenu
        let copyPasteAsItem = NSMenuItem(title: L10n.tr("context.menu.copy_paste_as"), action: nil, keyEquivalent: "")
        let copyPasteSub = NSMenu(title: L10n.tr("context.menu.copy_paste_as"))
        copyPasteSub.autoenablesItems = false
        copyPasteSub.addItem(makeActionItem(L10n.tr("menu.edit.paste_plain"), action: #selector(ctxPastePlainText), shortcut: settings.shortcut(for: .pasteAsPlainText)))
        copyPasteSub.addItem(makeActionItem(L10n.tr("menu.edit.smart_paste"), action: #selector(ctxSmartPasteMarkdown)))
        copyPasteSub.addItem(.separator())
        copyPasteSub.addItem(makeActionItem(L10n.tr("menu.edit.copy_plain"), action: #selector(ctxCopyAsPlainText)))
        copyPasteSub.addItem(makeActionItem(L10n.tr("menu.edit.copy_html"), action: #selector(ctxCopyAsHTML)))
        copyPasteAsItem.submenu = copyPasteSub
        menu.addItem(copyPasteAsItem)

        // Table Context Shortcut (when right-clicking inside a Markdown table)
        if locatedTable != nil {
            menu.addItem(.separator())
            menu.addItem(makeActionItem(L10n.tr("context.menu.edit_table"), action: #selector(ctxInsertOrEditTable), shortcut: settings.shortcut(for: .insertOrEditTable)))
            menu.addItem(makeActionItem(L10n.tr("context.menu.insert_table_row"), action: #selector(ctxInsertTableRowBelow)))
        }

        menu.addItem(.separator())

        // 2. Paragraph Submenu (matches Typora screenshot with active ✓ checkmark!)
        let paraMenuItem = NSMenuItem(title: L10n.tr("menu.format.paragraph"), action: nil, keyEquivalent: "")
        let paraSub = NSMenu(title: L10n.tr("menu.format.paragraph"))
        paraSub.autoenablesItems = false

        let headingTitles = [
            L10n.tr("context.menu.heading_1"),
            L10n.tr("context.menu.heading_2"),
            L10n.tr("context.menu.heading_3"),
            L10n.tr("context.menu.heading_4"),
            L10n.tr("context.menu.heading_5"),
            L10n.tr("context.menu.heading_6")
        ]
        for (idx, title) in headingTitles.enumerated() {
            let level = idx + 1
            let item = makeActionItem(
                title,
                action: #selector(ctxSetHeading(_:)),
                tag: level,
                shortcut: KeyShortcut(key: "\(level)", modifiers: [.command, .control])
            )
            item.state = (currentParaKind == .heading(level)) ? .on : .off
            paraSub.addItem(item)
        }

        paraSub.addItem(.separator())

        let quoteItem = makeActionItem(L10n.tr("menu.format.blockquote"), action: #selector(ctxToggleBlockquote), shortcut: settings.shortcut(for: .toggleBlockquote))
        quoteItem.state = (currentParaKind == .blockquote) ? .on : .off
        paraSub.addItem(quoteItem)

        let olItem = makeActionItem(L10n.tr("menu.format.ordered_list"), action: #selector(ctxToggleOrderedList), shortcut: settings.shortcut(for: .toggleOrderedList))
        olItem.state = (currentParaKind == .orderedList) ? .on : .off
        paraSub.addItem(olItem)

        let ulItem = makeActionItem(L10n.tr("menu.format.unordered_list"), action: #selector(ctxToggleUnorderedList), shortcut: settings.shortcut(for: .toggleUnorderedList))
        ulItem.state = (currentParaKind == .unorderedList) ? .on : .off
        paraSub.addItem(ulItem)

        let taskItem = makeActionItem(L10n.tr("menu.format.task_list"), action: #selector(ctxToggleTaskList), shortcut: settings.shortcut(for: .toggleTaskList))
        taskItem.state = (currentParaKind == .taskList) ? .on : .off
        paraSub.addItem(taskItem)

        paraSub.addItem(.separator())

        let normalParaItem = makeActionItem(L10n.tr("menu.format.paragraph"), action: #selector(ctxSetParagraph), shortcut: settings.shortcut(for: .setParagraph))
        normalParaItem.state = (currentParaKind == .paragraph) ? .on : .off
        paraSub.addItem(normalParaItem)

        paraMenuItem.submenu = paraSub
        menu.addItem(paraMenuItem)

        // 3. Format Submenu
        let formatMenuItem = NSMenuItem(title: L10n.tr("menu.format"), action: nil, keyEquivalent: "")
        let formatSub = NSMenu(title: L10n.tr("menu.format"))
        formatSub.autoenablesItems = false
        formatSub.addItem(makeActionItem(L10n.tr("menu.format.bold"), action: #selector(ctxToggleBold), shortcut: settings.shortcut(for: .toggleBold)))
        formatSub.addItem(makeActionItem(L10n.tr("menu.format.italic"), action: #selector(ctxToggleItalic), shortcut: settings.shortcut(for: .toggleItalic)))
        formatSub.addItem(makeActionItem(L10n.tr("menu.format.underline"), action: #selector(ctxToggleUnderline), shortcut: settings.shortcut(for: .toggleUnderline)))
        formatSub.addItem(makeActionItem(L10n.tr("context.menu.code"), action: #selector(ctxToggleInlineCode), shortcut: settings.shortcut(for: .toggleInlineCode)))
        formatSub.addItem(makeActionItem(L10n.tr("menu.format.strikethrough"), action: #selector(ctxToggleStrikethrough), shortcut: settings.shortcut(for: .toggleStrikethrough)))
        formatSub.addItem(makeActionItem(L10n.tr("menu.format.highlight"), action: #selector(ctxToggleHighlight), shortcut: settings.shortcut(for: .toggleHighlight)))
        formatSub.addItem(.separator())
        formatSub.addItem(makeActionItem(L10n.tr("menu.insert.hyperlink"), action: #selector(ctxWrapLink), shortcut: settings.shortcut(for: .wrapLink)))
        formatSub.addItem(.separator())
        formatSub.addItem(makeActionItem(L10n.tr("menu.format.clear"), action: #selector(ctxClearFormatting), shortcut: settings.shortcut(for: .clearFormatting)))
        formatMenuItem.submenu = formatSub
        menu.addItem(formatMenuItem)

        // 4. Insert Submenu
        let insertMenuItem = NSMenuItem(title: L10n.tr("menu.insert"), action: nil, keyEquivalent: "")
        let insertSub = NSMenu(title: L10n.tr("menu.insert"))
        insertSub.autoenablesItems = false
        insertSub.addItem(makeActionItem(L10n.tr("context.menu.image"), action: #selector(ctxInsertImage), shortcut: settings.shortcut(for: .insertImage)))
        insertSub.addItem(.separator())
        insertSub.addItem(makeActionItem(L10n.tr("menu.insert.code_block"), action: #selector(ctxInsertCodeBlock), shortcut: settings.shortcut(for: .insertCodeBlock)))
        insertSub.addItem(makeActionItem(L10n.tr("menu.insert.math_block"), action: #selector(ctxInsertMathBlock), shortcut: settings.shortcut(for: .insertMathBlock)))
        insertSub.addItem(makeActionItem(L10n.tr("context.menu.table"), action: #selector(ctxInsertOrEditTable), shortcut: settings.shortcut(for: .insertOrEditTable)))
        insertSub.addItem(.separator())
        insertSub.addItem(makeActionItem(L10n.tr("menu.insert.horizontal_rule"), action: #selector(ctxInsertHorizontalRule), shortcut: settings.shortcut(for: .insertHorizontalRule)))
        insertSub.addItem(makeActionItem(L10n.tr("menu.insert.paragraph_above"), action: #selector(ctxInsertParagraphAbove)))
        insertSub.addItem(makeActionItem(L10n.tr("menu.insert.paragraph_below"), action: #selector(ctxInsertParagraphBelow)))
        insertMenuItem.submenu = insertSub
        menu.addItem(insertMenuItem)

        // 5. Preserve useful macOS system items (AutoFill, Continuity Camera) without letting
        // `super.menu(for:)` mutate the current selection (AppKit's NSTextView.menu(for:) auto-selects
        // the clicked word or entire empty newline, causing an unwanted blue highlight bar!).
        let desiredSelection = selectedRange()
        if let baseMenu = super.menu(for: event) {
            if selectedRange() != desiredSelection {
                setSelectedRange(desiredSelection)
            }
            let systemItems = extractNativeContinuityAndAutoFillItems(from: baseMenu)
            if !systemItems.isEmpty {
                menu.addItem(.separator())
                for item in systemItems {
                    baseMenu.removeItem(item)
                    menu.addItem(item)
                }
            }
        }

        return menu
    }

    private func makeActionItem(
        _ title: String,
        action: Selector,
        tag: Int = 0,
        shortcut: KeyShortcut? = nil
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.tag = tag
        if let shortcut {
            applyShortcut(shortcut, to: item)
        }
        return item
    }

    private func applyShortcut(_ shortcut: KeyShortcut, to item: NSMenuItem) {
        let keyEq: String
        switch shortcut.key {
        case "return": keyEq = "\r"
        case "tab": keyEq = "\t"
        case "space": keyEq = " "
        case "escape": keyEq = "\u{1b}"
        case "delete": keyEq = "\u{08}"
        default:
            keyEq = shortcut.key
        }
        item.keyEquivalent = keyEq
        var mask: NSEvent.ModifierFlags = []
        for mod in shortcut.modifiers {
            switch mod {
            case .command: mask.insert(.command)
            case .option: mask.insert(.option)
            case .shift: mask.insert(.shift)
            case .control: mask.insert(.control)
            }
        }
        item.keyEquivalentModifierMask = mask
    }

    private func extractNativeContinuityAndAutoFillItems(from baseMenu: NSMenu) -> [NSMenuItem] {
        var kept: [NSMenuItem] = []
        let keepKeywords = ["自动填充", "AutoFill", "拍照", "Take Photo", "扫描文稿", "Scan Documents", "添加速绘", "Add Sketch", "从 iPhone", "Import from"]
        for item in baseMenu.items {
            if item.isSeparatorItem { continue }
            let title = item.title
            let matchesTitle = keepKeywords.contains { title.localizedCaseInsensitiveContains($0) }
            let isHeaderForDevice = !item.isEnabled && item.action == nil && !title.isEmpty && (item.submenu == nil)
            if matchesTitle || isHeaderForDevice {
                kept.append(item)
            }
        }
        return kept
    }

    // MARK: - Context Menu Action Handlers

    @objc private func ctxPastePlainText() { pasteAsPlainTextAction(nil) }
    @objc private func ctxSmartPasteMarkdown() { performSmartPaste(forceSmartHTML: true) }
    @objc private func ctxCopyAsPlainText() { coordinator?.session.copySelectionAsPlainText() }
    @objc private func ctxCopyAsHTML() { coordinator?.session.copySelectionAsHTML() }

    @objc private func ctxSetHeading(_ sender: NSMenuItem) {
        coordinator?.performEditorAction(.setHeading(sender.tag))
    }
    @objc private func ctxSetParagraph() { coordinator?.performEditorAction(.setParagraph) }
    @objc private func ctxToggleBlockquote() { coordinator?.performEditorAction(.toggleBlockquote) }
    @objc private func ctxToggleOrderedList() { coordinator?.performEditorAction(.toggleOrderedList) }
    @objc private func ctxToggleUnorderedList() { coordinator?.performEditorAction(.toggleUnorderedList) }
    @objc private func ctxToggleTaskList() { coordinator?.performEditorAction(.toggleTaskList) }

    @objc private func ctxToggleBold() { coordinator?.performEditorAction(.toggleBold) }
    @objc private func ctxToggleItalic() { coordinator?.performEditorAction(.toggleItalic) }
    @objc private func ctxToggleUnderline() { coordinator?.performEditorAction(.toggleUnderline) }
    @objc private func ctxToggleInlineCode() { coordinator?.performEditorAction(.toggleInlineCode) }
    @objc private func ctxToggleStrikethrough() { coordinator?.performEditorAction(.toggleStrikethrough) }
    @objc private func ctxToggleHighlight() { coordinator?.performEditorAction(.toggleHighlight) }
    @objc private func ctxWrapLink() { coordinator?.performEditorAction(.wrapLink) }
    @objc private func ctxClearFormatting() { coordinator?.performEditorAction(.clearFormatting) }

    @objc private func ctxInsertImage() { coordinator?.session.promptInsertImagePanel() }
    @objc private func ctxInsertCodeBlock() { coordinator?.performEditorAction(.insertCodeBlock) }
    @objc private func ctxInsertMathBlock() { coordinator?.performEditorAction(.insertMathBlock) }
    @objc private func ctxInsertOrEditTable() { coordinator?.session.presentTableEditorAtCursor() }
    @objc private func ctxInsertHorizontalRule() { coordinator?.performEditorAction(.insertHorizontalRule) }
    @objc private func ctxInsertParagraphAbove() { coordinator?.performEditorAction(.insertParagraphAbove) }
    @objc private func ctxInsertParagraphBelow() { coordinator?.performEditorAction(.insertParagraphBelow) }

    @objc private func ctxInsertTableRowBelow() {
        guard let coord = coordinator,
              let rep = MarkdownTableEngine.insertRowBelow(in: self.string, selectedRange: self.selectedRange()) else { return }
        coord.applyTextReplacement(rep, in: self)
    }

    public override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let coord = coordinator else { return super.performDragOperation(sender) }
        let pb = sender.draggingPasteboard
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           !urls.isEmpty {
            // Dragging a .md file onto editor opens it!
            if let mdURL = urls.first(where: { ["md", "markdown"].contains($0.pathExtension.lowercased()) }) {
                coord.session.navigateToMarkdownFile(mdURL, pushBackHistory: true)
                return true
            }
            // Dragging image files imports & inserts relative Markdown image links!
            let imgURLs = urls.filter { Self.supportedImageExtensions.contains($0.pathExtension.lowercased()) }
            if !imgURLs.isEmpty {
                let snippets = imgURLs.compactMap { coord.session.importDroppedImageFile($0) }
                if !snippets.isEmpty {
                    insertSnippetAtSelection(snippets.joined(separator: "\n"))
                    return true
                }
            }
        }
        return super.performDragOperation(sender)
    }

    /// Support `⌘ + Click` on Markdown links `[label](./other.md)` directly inside the source editor!
    public override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.command),
           let coord = coordinator,
           let layoutManager = self.layoutManager,
           let textContainer = self.textContainer {
            let localPt = convert(event.locationInWindow, from: nil)
            let containerPt = NSPoint(x: localPt.x - textContainerOrigin.x, y: localPt.y - textContainerOrigin.y)
            let glyphIndex = layoutManager.glyphIndex(for: containerPt, in: textContainer)
            let charIndex = layoutManager.characterIndexForGlyph(at: glyphIndex)

            let analysis = MarkdownAnalyzer.analyze(self.string)
            for tok in analysis.tokens {
                if case let .link(_, _, destination, _) = tok.kind,
                   NSLocationInRange(charIndex, tok.range) {
                    let openNew = event.modifierFlags.contains(.shift)
                    coord.session.handleActivatedLink(
                        href: destination,
                        forceNewWindow: openNew,
                        openNewWindowHandler: coord.onOpenMarkdownInNewWindow
                    )
                    return
                }
            }
        }
        super.mouseDown(with: event)
    }

    private func insertSnippetAtSelection(_ snippet: String) {
        guard let coord = coordinator else { return }
        let sel = selectedRange()
        let rep = TextReplacement(
            replaceRange: sel,
            replacementText: snippet,
            newSelectedRange: NSRange(location: sel.location + (snippet as NSString).length, length: 0)
        )
        coord.applyTextReplacement(rep, in: self)
    }
}
