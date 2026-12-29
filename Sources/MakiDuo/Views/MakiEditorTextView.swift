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
    private var fontSize: Double { settings.editorFontSize }
    private var lineHeight: Double { settings.lineHeightMultiple }
    private var maxWidth: Double { settings.maxContentWidth }
    private var useMono: Bool { settings.useMonospaceEditorFont }
    private var focusMode: Bool { settings.focusMode }
    private var typewriterMode: Bool { settings.typewriterScrolling }
    private var lintEnabled: Bool { settings.lintOptions.enabled }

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
        let styleSignature = "\(fontSize)-\(lineHeight)-\(useMono)-\(focusMode)-\(analysisSnapshot.tokens.count)-\(analysisSnapshot.outline.count)-\(lintSig)"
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
            case .toggleInlineCode:
                rep = EditorCommands.toggleInlineWrap(in: current, selectedRange: sel, marker: "`")
            case .toggleStrikethrough:
                rep = EditorCommands.toggleInlineWrap(in: current, selectedRange: sel, marker: "~~")
            case .wrapLink:
                rep = EditorCommands.wrapLink(in: current, selectedRange: sel)
            case .setHeading(let lvl):
                rep = EditorCommands.setHeadingLevel(in: current, selectedRange: sel, level: lvl)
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
        }
    }
}

// MARK: - Custom Native NSTextView Subclass (⌘V Image Paste, Smart Enter, ⌘+Click Link Routing)

@MainActor
public final class MakiNativeTextView: NSTextView {
    weak var coordinator: MakiEditorTextView.Coordinator?

    public override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        // AppKit can switch the editor's appearance without a SwiftUI update.
        coordinator?.applySyntaxHighlighting(force: true)
    }

    private static let supportedImageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "gif", "webp", "svg", "heic", "tiff", "bmp"
    ]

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

    public override func paste(_ sender: Any?) {
        guard let coord = coordinator else {
            super.paste(sender)
            return
        }
        let pb = NSPasteboard.general

        // 1. Check if Finder image file URL(s) were copied
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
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

        // 2. Check if raw bitmap screenshot / copied web image data exists (when no plain text is prioritized)
        let hasPlainString = (pb.string(forType: .string) != nil)
        if !hasPlainString {
            if let pngData = pb.data(forType: .png),
               let snippet = coord.session.savePastedImageData(pngData, fileExtension: "png") {
                insertSnippetAtSelection(snippet)
                return
            }
            if let tiffData = pb.data(forType: .tiff),
               let rep = NSBitmapImageRep(data: tiffData),
               let pngData = rep.representation(using: .png, properties: [:]),
               let snippet = coord.session.savePastedImageData(pngData, fileExtension: "png") {
                insertSnippetAtSelection(snippet)
                return
            }
        }

        super.paste(sender)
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
