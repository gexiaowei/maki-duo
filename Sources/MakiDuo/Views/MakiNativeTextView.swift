import AppKit
import MakiDuoCore
import UniformTypeIdentifiers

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

        if settings.aiConfig.isEnabled {
            menu.addItem(.separator())
            let aiItem = NSMenuItem(title: L10n.tr("menu.ai"), action: nil, keyEquivalent: "")
            let aiSub = NSMenu(title: L10n.tr("menu.ai"))
            aiSub.autoenablesItems = false
            aiSub.addItem(makeActionItem(L10n.tr("ai.scenario.relayout"), action: #selector(ctxAIRelayout), shortcut: settings.shortcut(for: .aiAssistant)))
            aiSub.addItem(makeActionItem(L10n.tr("ai.scenario.smart_diagram"), action: #selector(ctxAISmartDiagram)))
            aiSub.addItem(makeActionItem(L10n.tr("ai.scenario.polish"), action: #selector(ctxAIPolish)))
            aiSub.addItem(makeActionItem(L10n.tr("ai.scenario.translate"), action: #selector(ctxAITranslate)))
            aiItem.submenu = aiSub
            menu.addItem(aiItem)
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

    @objc private func ctxAIRelayout() {
        guard let session = coordinator?.session else { return }
        session.aiStudio.present(in: session, preferredScenario: .relayout)
    }

    @objc private func ctxAISmartDiagram() {
        guard let session = coordinator?.session else { return }
        session.aiStudio.present(in: session, preferredScenario: .smartDiagram)
    }

    @objc private func ctxAIPolish() {
        guard let session = coordinator?.session else { return }
        session.aiStudio.present(in: session, preferredScenario: .polish)
    }

    @objc private func ctxAITranslate() {
        guard let session = coordinator?.session else { return }
        session.aiStudio.present(in: session, preferredScenario: .translate)
    }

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
