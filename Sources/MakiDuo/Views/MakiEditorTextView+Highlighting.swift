import AppKit
import MakiDuoCore

extension MakiEditorTextView.Coordinator {
    public func layoutManager(
        _ layoutManager: NSLayoutManager,
        shouldSetLineFragmentRect lineFragmentRect: UnsafeMutablePointer<NSRect>,
        lineFragmentUsedRect: UnsafeMutablePointer<NSRect>,
        baselineOffset: UnsafeMutablePointer<CGFloat>,
        in textContainer: NSTextContainer,
        forGlyphRange glyphRange: NSRange
    ) -> Bool {
        // Put the extra leading above the text, outside the bounds AppKit uses for the caret.
        let leading = lineFragmentUsedRect.pointee.height * CGFloat(settings.lineHeightMultiple - 1)
        guard leading > 0 else { return false }
        lineFragmentRect.pointee.size.height += leading
        lineFragmentUsedRect.pointee.origin.y += leading
        baselineOffset.pointee += leading
        return true
    }

    // MARK: - Live Incremental Block Syntax Highlighting + Temporary Layout Overlays

    func applySyntaxHighlighting(force: Bool, previousText: String? = nil) {
        guard let textView, !textView.hasMarkedText(), let storage = textView.textStorage else { return }
        let newNS = textView.string as NSString
        let fullLen = storage.length
        let baseSize = CGFloat(settings.editorFontSize)
        let baseFont: NSFont = settings.useMonospaceEditorFont
            ? NSFont.monospacedSystemFont(ofSize: baseSize, weight: .regular)
            : NSFont.systemFont(ofSize: baseSize, weight: .regular)
        let paraStyle = NSMutableParagraphStyle()
        paraStyle.paragraphSpacing = round(baseSize * 0.42)
        let primaryFG = NSColor.labelColor
        let baseAttributes: [NSAttributedString.Key: Any] = [
            .font: baseFont,
            .foregroundColor: primaryFG,
            .paragraphStyle: paraStyle
        ]

        guard fullLen > 0, newNS.length == fullLen else {
            textView.typingAttributes = baseAttributes
            cachedCodeFenceRanges = []
            appliedLintRanges = []
            lastFocusActiveParagraphRange = nil
            lastFocusDocumentLength = 0
            return
        }

        let fullRange = NSRange(location: 0, length: fullLen)
        let boldBaseFont: NSFont = settings.useMonospaceEditorFont
            ? NSFont.monospacedSystemFont(ofSize: baseSize, weight: .bold)
            : NSFont.systemFont(ofSize: baseSize, weight: .bold)
        let italicBaseFont: NSFont = NSFontManager.shared.convert(baseFont, toHaveTrait: .italicFontMask)
        let monoFont = NSFont.monospacedSystemFont(ofSize: max(11, baseSize * 0.93), weight: .regular)

        let isDark = textView.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let punctColor = NSColor.tertiaryLabelColor
        let codeBlockBG = isDark
            ? NSColor(calibratedWhite: 1.0, alpha: 0.055)
            : NSColor(calibratedRed: 0.95, green: 0.96, blue: 0.98, alpha: 1.0)
        let inlineCodeFG = isDark
            ? NSColor(calibratedRed: 0.98, green: 0.56, blue: 0.52, alpha: 1.0)
            : NSColor(calibratedRed: 0.76, green: 0.16, blue: 0.32, alpha: 1.0)
        let quoteFG = NSColor.secondaryLabelColor

        // Determine minimal safe block range to re-highlight
        let targetRange: NSRange
        let sliceTokens: [SyntaxToken]

        if !force,
           let previousText,
           let diff = LineIndex.changedUTF16Span(from: previousText as NSString, to: newNS) {
            let prevNS = previousText as NSString
            let delta = diff.newRange.length - diff.oldRange.length

            let blockStart = expandBlockStart(in: prevNS, from: diff.oldRange.location, fences: cachedCodeFenceRanges)
            var oldBlockEnd = expandBlockEnd(in: prevNS, from: NSMaxRange(diff.oldRange), fences: cachedCodeFenceRanges)
            oldBlockEnd = max(blockStart, min(prevNS.length, oldBlockEnd))
            var newBlockEnd = max(blockStart, min(fullLen, oldBlockEnd + delta))

            let oldFenceExit = MarkdownAnalyzer.evaluateFenceExitState(
                in: prevNS,
                range: NSRange(location: blockStart, length: oldBlockEnd - blockStart)
            )
            var analyzed = MarkdownAnalyzer.analyzeSlice(
                newNS,
                range: NSRange(location: blockStart, length: newBlockEnd - blockStart)
            )

            if analyzed.exitFenceState != oldFenceExit {
                // An unmatched ``` or ~~~ fence delimiter was opened or closed; re-style through EOF
                oldBlockEnd = prevNS.length
                newBlockEnd = fullLen
                analyzed = MarkdownAnalyzer.analyzeSlice(
                    newNS,
                    range: NSRange(location: blockStart, length: fullLen - blockStart)
                )
            }

            // Incrementally splice updated code fence ranges
            var updatedFences: [NSRange] = []
            updatedFences.reserveCapacity(cachedCodeFenceRanges.count + analyzed.codeFenceRanges.count)
            for f in cachedCodeFenceRanges where NSMaxRange(f) <= blockStart {
                updatedFences.append(f)
            }
            updatedFences.append(contentsOf: analyzed.codeFenceRanges)
            for f in cachedCodeFenceRanges where f.location >= oldBlockEnd {
                updatedFences.append(NSRange(location: f.location + delta, length: f.length))
            }
            cachedCodeFenceRanges = updatedFences

            targetRange = NSRange(location: blockStart, length: newBlockEnd - blockStart)
            sliceTokens = analyzed.tokens
        } else if !force, let previousText, (previousText as NSString).length == fullLen {
            // Zero text diff
            return
        } else {
            let analyzed = MarkdownAnalyzer.analyzeSlice(newNS, range: fullRange)
            cachedCodeFenceRanges = analyzed.codeFenceRanges
            targetRange = fullRange
            sliceTokens = analyzed.tokens
        }

        if targetRange.length > 0 {
            storage.beginEditing()
            storage.setAttributes(baseAttributes, range: targetRange)

            func safe(_ r: NSRange) -> NSRange? {
                let clipped = NSIntersectionRange(r, targetRange)
                guard clipped.location >= 0 && NSMaxRange(clipped) <= fullLen && clipped.length > 0 else { return nil }
                return clipped
            }

            for token in sliceTokens {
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

            storage.endEditing()
        }

        // Keep typingAttributes clean so next typed character doesn't inherit code background
        textView.typingAttributes = baseAttributes

        updateFocusModeDimming(forceFull: true)
        applyLintHighlights()
        if session.isFindBarPresented {
            applyFindHighlights()
        }
    }

    private func expandBlockStart(in ns: NSString, from location: Int, fences: [NSRange]) -> Int {
        let len = ns.length
        guard len > 0 else { return 0 }
        var pos = max(0, min(location, len))
        if let enclosing = fences.first(where: { pos >= $0.location && pos <= NSMaxRange($0) }) {
            pos = enclosing.location
        }
        pos = ns.lineRange(for: NSRange(location: pos, length: 0)).location
        while pos > 0 {
            let prevLine = ns.lineRange(for: NSRange(location: pos - 1, length: 0))
            if fences.contains(where: { prevLine.location >= $0.location && prevLine.location < NSMaxRange($0) }) {
                if let f = fences.first(where: { prevLine.location >= $0.location && prevLine.location < NSMaxRange($0) }) {
                    pos = ns.lineRange(for: NSRange(location: f.location, length: 0)).location
                    continue
                }
            }
            if isBlankLine(in: ns, lineRange: prevLine) {
                break
            }
            pos = prevLine.location
        }
        return pos
    }

    private func expandBlockEnd(in ns: NSString, from location: Int, fences: [NSRange]) -> Int {
        let len = ns.length
        guard len > 0 else { return 0 }
        var pos = max(0, min(location, len))
        if let enclosing = fences.first(where: { pos >= $0.location && pos <= NSMaxRange($0) }) {
            pos = min(len, NSMaxRange(enclosing))
        }
        if pos < len {
            pos = NSMaxRange(ns.lineRange(for: NSRange(location: pos, length: 0)))
        }
        while pos < len {
            let nextLine = ns.lineRange(for: NSRange(location: pos, length: 0))
            if nextLine.length == 0 { break }
            if let f = fences.first(where: { nextLine.location >= $0.location && nextLine.location < NSMaxRange($0) }) {
                pos = min(len, NSMaxRange(ns.lineRange(for: NSRange(location: max(0, NSMaxRange(f) - 1), length: 0))))
                continue
            }
            if isBlankLine(in: ns, lineRange: nextLine) {
                break
            }
            pos = NSMaxRange(nextLine)
        }
        return pos
    }

    private func isBlankLine(in ns: NSString, lineRange: NSRange) -> Bool {
        let end = NSMaxRange(lineRange)
        var idx = lineRange.location
        while idx < end {
            let ch = ns.character(at: idx)
            if ch != 32 && ch != 9 && ch != 10 && ch != 13 {
                return false
            }
            idx += 1
        }
        return true
    }

    /// Computes the active Focus Mode paragraph around `cursorLocation` in O(paragraph length).
    private func computeLocalActiveParagraphRange(in ns: NSString, cursorLocation: Int) -> NSRange? {
        let len = ns.length
        guard len > 0 else { return nil }
        let clamped = max(0, min(cursorLocation, len))

        if let fence = cachedCodeFenceRanges.first(where: { clamped >= $0.location && clamped <= NSMaxRange($0) }) {
            let start = expandBlockStart(in: ns, from: fence.location, fences: cachedCodeFenceRanges)
            let end = expandBlockEnd(in: ns, from: NSMaxRange(fence), fences: cachedCodeFenceRanges)
            return end > start ? NSRange(location: start, length: end - start) : nil
        }

        let curLine = ns.lineRange(for: NSRange(location: min(clamped, max(0, len - 1)), length: 0))
        if isBlankLine(in: ns, lineRange: curLine) {
            // Match MarkdownAnalyzer.activeParagraphRange: right after a paragraph's trailing '\n' stays in that paragraph
            if clamped == curLine.location && clamped > 0 {
                let prevLine = ns.lineRange(for: NSRange(location: clamped - 1, length: 0))
                if !isBlankLine(in: ns, lineRange: prevLine) {
                    let start = expandBlockStart(in: ns, from: prevLine.location, fences: cachedCodeFenceRanges)
                    return clamped > start ? NSRange(location: start, length: clamped - start) : nil
                }
            }
            return nil
        }

        let start = expandBlockStart(in: ns, from: curLine.location, fences: cachedCodeFenceRanges)
        let end = expandBlockEnd(in: ns, from: NSMaxRange(curLine), fences: cachedCodeFenceRanges)
        return end > start ? NSRange(location: start, length: end - start) : nil
    }

    /// Updates Focus Mode paragraph dimming via `NSLayoutManager` temporary attributes.
    /// Moving the cursor only updates the old and new active paragraphs (O(1), zero layout pass).
    func updateFocusModeDimming(forceFull: Bool) {
        guard let textView, let layoutManager = textView.layoutManager else { return }
        let ns = textView.string as NSString
        let fullLen = ns.length
        guard fullLen > 0 else {
            lastFocusActiveParagraphRange = nil
            lastFocusDocumentLength = 0
            return
        }
        let fullRange = NSRange(location: 0, length: fullLen)

        guard settings.focusMode else {
            if lastFocusActiveParagraphRange != nil || forceFull {
                layoutManager.removeTemporaryAttribute(.foregroundColor, forCharacterRange: fullRange)
                lastFocusActiveParagraphRange = nil
                lastFocusDocumentLength = fullLen
            }
            return
        }

        let cursor = textView.selectedRange().location
        let newActive = computeLocalActiveParagraphRange(in: ns, cursorLocation: cursor)
        let dimmed = NSColor.labelColor.withAlphaComponent(0.28)

        if !forceFull && lastFocusDocumentLength == fullLen {
            if newActive == lastFocusActiveParagraphRange {
                return
            }
            // Incremental O(1) swap: dim the previous active paragraph, undim the new one
            if let oldActive = lastFocusActiveParagraphRange {
                let clippedOld = NSIntersectionRange(oldActive, fullRange)
                if clippedOld.length > 0 {
                    layoutManager.addTemporaryAttribute(.foregroundColor, value: dimmed, forCharacterRange: clippedOld)
                }
            } else {
                layoutManager.addTemporaryAttribute(.foregroundColor, value: dimmed, forCharacterRange: fullRange)
            }
            if let newActive {
                let clippedNew = NSIntersectionRange(newActive, fullRange)
                if clippedNew.length > 0 {
                    layoutManager.removeTemporaryAttribute(.foregroundColor, forCharacterRange: clippedNew)
                }
            } else {
                // Blank-line cursor fallback: match legacy behavior (no dimming when activePara is nil)
                layoutManager.removeTemporaryAttribute(.foregroundColor, forCharacterRange: fullRange)
            }
            lastFocusActiveParagraphRange = newActive
            return
        }

        layoutManager.removeTemporaryAttribute(.foregroundColor, forCharacterRange: fullRange)
        if let activePara = newActive {
            if activePara.location > 0 {
                layoutManager.addTemporaryAttribute(
                    .foregroundColor,
                    value: dimmed,
                    forCharacterRange: NSRange(location: 0, length: activePara.location)
                )
            }
            let afterStart = NSMaxRange(activePara)
            if afterStart < fullLen {
                layoutManager.addTemporaryAttribute(
                    .foregroundColor,
                    value: dimmed,
                    forCharacterRange: NSRange(location: afterStart, length: fullLen - afterStart)
                )
            }
        }
        lastFocusActiveParagraphRange = newActive
        lastFocusDocumentLength = fullLen
    }

    /// Applies inline syntax lint squiggles & hover tooltips via `NSLayoutManager` temporary attributes,
    /// avoiding any `NSTextStorage` mutation or glyph layout invalidation.
    func applyLintHighlights() {
        guard let textView, let layoutManager = textView.layoutManager else { return }
        let fullLen = (textView.string as NSString).length
        let fullRange = NSRange(location: 0, length: fullLen)

        for oldRange in appliedLintRanges {
            let clipped = NSIntersectionRange(oldRange, fullRange)
            if clipped.length > 0 {
                layoutManager.removeTemporaryAttribute(.underlineStyle, forCharacterRange: clipped)
                layoutManager.removeTemporaryAttribute(.underlineColor, forCharacterRange: clipped)
                layoutManager.removeTemporaryAttribute(.toolTip, forCharacterRange: clipped)
            }
        }
        appliedLintRanges.removeAll(keepingCapacity: true)

        guard fullLen > 0, settings.lintOptions.enabled, !session.lintReport.isEmpty else { return }

        let style = NSUnderlineStyle.single.rawValue | NSUnderlineStyle.patternDot.rawValue
        for diag in session.lintReport.diagnostics {
            let clipped = NSIntersectionRange(diag.range, fullRange)
            guard clipped.length > 0 else { continue }
            let underlineColor: NSColor
            switch diag.severity {
            case .error: underlineColor = .systemRed
            case .warning: underlineColor = .systemOrange
            case .info: underlineColor = .systemBlue.withAlphaComponent(0.75)
            }
            layoutManager.addTemporaryAttributes([
                .underlineStyle: style,
                .underlineColor: underlineColor,
                .toolTip: "[\(diag.severity.displayName)] \(diag.message)"
            ], forCharacterRange: clipped)
            appliedLintRanges.append(clipped)
        }
    }
}
