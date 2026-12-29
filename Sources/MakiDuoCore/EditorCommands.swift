import Foundation

public struct TextReplacement: Equatable, Sendable {
    public let replaceRange: NSRange
    public let replacementText: String
    public let newSelectedRange: NSRange

    public init(replaceRange: NSRange, replacementText: String, newSelectedRange: NSRange) {
        self.replaceRange = replaceRange
        self.replacementText = replacementText
        self.newSelectedRange = newSelectedRange
    }
}

public enum ParagraphBlockKind: Equatable, Sendable {
    case paragraph
    case heading(Int)
    case blockquote
    case orderedList
    case unorderedList
    case taskList
}

public enum EditorCommands {
    private static let taskPrefixRegex = try! NSRegularExpression(pattern: #"^(\s*)([-*+])\s+\[[ xX]\]\s+(.*)$"#)
    private static let emptyTaskRegex = try! NSRegularExpression(pattern: #"^(\s*)([-*+])\s+\[[ xX]\]\s*$"#)
    private static let orderedPrefixRegex = try! NSRegularExpression(pattern: #"^(\s*)(\d+)\.\s+(.*)$"#)
    private static let emptyOrderedRegex = try! NSRegularExpression(pattern: #"^(\s*)(\d+)\.\s*$"#)
    private static let bulletPrefixRegex = try! NSRegularExpression(pattern: #"^(\s*)([-*+])\s+(.*)$"#)
    private static let emptyBulletRegex = try! NSRegularExpression(pattern: #"^(\s*)([-*+])\s*$"#)
    private static let headingPrefixRegex = try! NSRegularExpression(pattern: #"^\s*(#{1,6})(?:\s+(.*)|\s*)$"#)
    private static let blockquotePrefixRegex = try! NSRegularExpression(pattern: #"^(\s*)>\s?(.*)$"#)

    /// Detects the active block/paragraph type for the line containing the cursor (used for context menu checkmarks).
    public static func detectParagraphKind(in text: String, atUTF16Location location: Int) -> ParagraphBlockKind {
        let ns = text as NSString
        let clamped = max(0, min(location, ns.length))
        let contentRange = cleanLineContentRange(in: ns, at: clamped)
        let line = ns.substring(with: contentRange)
        let nsLine = line as NSString
        let full = NSRange(location: 0, length: nsLine.length)

        if let m = headingPrefixRegex.firstMatch(in: line, range: full) {
            let level = m.range(at: 1).length
            return .heading(max(1, min(6, level)))
        }
        if blockquotePrefixRegex.firstMatch(in: line, range: full) != nil {
            return .blockquote
        }
        if taskPrefixRegex.firstMatch(in: line, range: full) != nil ||
           emptyTaskRegex.firstMatch(in: line, range: full) != nil {
            return .taskList
        }
        if orderedPrefixRegex.firstMatch(in: line, range: full) != nil ||
           emptyOrderedRegex.firstMatch(in: line, range: full) != nil {
            return .orderedList
        }
        if bulletPrefixRegex.firstMatch(in: line, range: full) != nil ||
           emptyBulletRegex.firstMatch(in: line, range: full) != nil {
            return .unorderedList
        }
        return .paragraph
    }

    /// Handles smart list & task continuation on Enter key. Returns nil if standard newline should be inserted.
    public static func smartNewline(in text: String, selectedRange: NSRange) -> TextReplacement? {
        guard selectedRange.length == 0 else { return nil }
        let ns = text as NSString
        guard selectedRange.location <= ns.length else { return nil }

        let lineContentRange = cleanLineContentRange(in: ns, at: selectedRange.location)
        let lineStr = ns.substring(with: lineContentRange)
        let nsLine = lineStr as NSString
        let localFull = NSRange(location: 0, length: nsLine.length)

        // 1. Empty list item -> exit list cleanly by removing the prefix
        if emptyTaskRegex.firstMatch(in: lineStr, range: localFull) != nil ||
           emptyOrderedRegex.firstMatch(in: lineStr, range: localFull) != nil ||
           emptyBulletRegex.firstMatch(in: lineStr, range: localFull) != nil {
            return TextReplacement(
                replaceRange: lineContentRange,
                replacementText: "",
                newSelectedRange: NSRange(location: lineContentRange.location, length: 0)
            )
        }

        // Only continue list when cursor is at or after the marker
        let cursorOffsetInLine = selectedRange.location - lineContentRange.location
        guard cursorOffsetInLine > 0 else { return nil }

        // 2. Task list `- [ ] item` -> `\n- [ ] `
        if let m = taskPrefixRegex.firstMatch(in: lineStr, range: localFull) {
            let indent = nsLine.substring(with: m.range(at: 1))
            let bullet = nsLine.substring(with: m.range(at: 2))
            let ins = "\n\(indent)\(bullet) [ ] "
            return TextReplacement(
                replaceRange: selectedRange,
                replacementText: ins,
                newSelectedRange: NSRange(location: selectedRange.location + (ins as NSString).length, length: 0)
            )
        }

        // 3. Ordered list `1. item` -> `\n2. `
        if let m = orderedPrefixRegex.firstMatch(in: lineStr, range: localFull) {
            let indent = nsLine.substring(with: m.range(at: 1))
            let numStr = nsLine.substring(with: m.range(at: 2))
            let nextNum = (Int(numStr) ?? 1) + 1
            let ins = "\n\(indent)\(nextNum). "
            return TextReplacement(
                replaceRange: selectedRange,
                replacementText: ins,
                newSelectedRange: NSRange(location: selectedRange.location + (ins as NSString).length, length: 0)
            )
        }

        // 4. Unordered list `- item` -> `\n- `
        if let m = bulletPrefixRegex.firstMatch(in: lineStr, range: localFull) {
            let indent = nsLine.substring(with: m.range(at: 1))
            let bullet = nsLine.substring(with: m.range(at: 2))
            let ins = "\n\(indent)\(bullet) "
            return TextReplacement(
                replaceRange: selectedRange,
                replacementText: ins,
                newSelectedRange: NSRange(location: selectedRange.location + (ins as NSString).length, length: 0)
            )
        }

        return nil
    }

    // MARK: - Inline Formatting

    /// Toggles symmetrical inline markers like `**`, `*`, `` ` ``, `~~`, `==` around the current selection.
    public static func toggleInlineWrap(in text: String, selectedRange: NSRange, marker: String) -> TextReplacement {
        toggleAsymmetricInlineWrap(in: text, selectedRange: selectedRange, openMarker: marker, closeMarker: marker)
    }

    /// Toggles paired inline markers such as `<u>` / `</u>`.
    public static func toggleAsymmetricInlineWrap(
        in text: String,
        selectedRange: NSRange,
        openMarker: String,
        closeMarker: String
    ) -> TextReplacement {
        let ns = text as NSString
        let clamped = clampRange(selectedRange, maxLength: ns.length)
        let oLen = (openMarker as NSString).length
        let cLen = (closeMarker as NSString).length
        let selText = ns.substring(with: clamped)

        // Case A: selection itself starts & ends with markers
        if selText.hasPrefix(openMarker) && selText.hasSuffix(closeMarker) && (selText as NSString).length >= oLen + cLen {
            let inner = (selText as NSString).substring(
                with: NSRange(location: oLen, length: (selText as NSString).length - oLen - cLen)
            )
            return TextReplacement(
                replaceRange: clamped,
                replacementText: inner,
                newSelectedRange: NSRange(location: clamped.location, length: (inner as NSString).length)
            )
        }

        // Case B: immediately surrounded by markers outside selection
        if clamped.location >= oLen && NSMaxRange(clamped) + cLen <= ns.length {
            let before = ns.substring(with: NSRange(location: clamped.location - oLen, length: oLen))
            let after = ns.substring(with: NSRange(location: NSMaxRange(clamped), length: cLen))
            if before == openMarker && after == closeMarker {
                let outerRange = NSRange(location: clamped.location - oLen, length: clamped.length + oLen + cLen)
                return TextReplacement(
                    replaceRange: outerRange,
                    replacementText: selText,
                    newSelectedRange: NSRange(location: outerRange.location, length: clamped.length)
                )
            }
        }

        let wrapped = "\(openMarker)\(selText)\(closeMarker)"
        return TextReplacement(
            replaceRange: clamped,
            replacementText: wrapped,
            newSelectedRange: NSRange(location: clamped.location + oLen, length: clamped.length)
        )
    }

    public static func toggleUnderline(in text: String, selectedRange: NSRange) -> TextReplacement {
        toggleAsymmetricInlineWrap(in: text, selectedRange: selectedRange, openMarker: "<u>", closeMarker: "</u>")
    }

    public static func toggleHighlight(in text: String, selectedRange: NSRange) -> TextReplacement {
        toggleInlineWrap(in: text, selectedRange: selectedRange, marker: "==")
    }

    /// Removes common inline Markdown & HTML formatting from the selection (or current line if nothing is selected).
    public static func clearFormatting(in text: String, selectedRange: NSRange) -> TextReplacement {
        let ns = text as NSString
        let clamped = clampRange(selectedRange, maxLength: ns.length)
        let targetRange: NSRange
        if clamped.length > 0 {
            targetRange = clamped
        } else {
            targetRange = cleanLineContentRange(in: ns, at: clamped.location)
        }

        let original = ns.substring(with: targetRange)
        let cleaned = stripInlineFormatting(original)
        let newSel = clamped.length > 0
            ? NSRange(location: targetRange.location, length: (cleaned as NSString).length)
            : NSRange(location: min(clamped.location, targetRange.location + (cleaned as NSString).length), length: 0)
        return TextReplacement(
            replaceRange: targetRange,
            replacementText: cleaned,
            newSelectedRange: newSel
        )
    }

    /// Inserts `[selection](url)` and selects `url` for immediate typing
    public static func wrapLink(in text: String, selectedRange: NSRange) -> TextReplacement {
        let ns = text as NSString
        let clamped = clampRange(selectedRange, maxLength: ns.length)
        let selText = ns.substring(with: clamped)
        let label = selText.isEmpty ? L10n.tr("editor.default_link_label") : selText
        let urlPlaceholder = "https://"
        let inserted = "[\(label)](\(urlPlaceholder))"
        let urlOffset = clamped.location + 1 + (label as NSString).length + 2
        return TextReplacement(
            replaceRange: clamped,
            replacementText: inserted,
            newSelectedRange: NSRange(location: urlOffset, length: (urlPlaceholder as NSString).length)
        )
    }

    /// When a non-empty text selection is pasted with a URL, turns it into `[selection](url)`.
    public static func smartPasteURL(in text: String, selectedRange: NSRange, urlString: String) -> TextReplacement? {
        let trimmedURL = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isWebOrMailURL(trimmedURL) else { return nil }

        let ns = text as NSString
        let clamped = clampRange(selectedRange, maxLength: ns.length)
        guard clamped.length > 0 else { return nil }

        let selText = ns.substring(with: clamped)
        guard !selText.contains("\n"), !selText.contains("\r") else { return nil }
        let trimmedSel = selText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSel.isEmpty, !isWebOrMailURL(trimmedSel) else { return nil }
        // Don't double-wrap an already-formatted Markdown link
        if trimmedSel.hasPrefix("[") && trimmedSel.contains("](") && trimmedSel.hasSuffix(")") {
            return nil
        }

        let escapedLabel = selText.replacingOccurrences(of: "]", with: "\\]")
        let wrapped = "[\(escapedLabel)](\(trimmedURL))"
        return TextReplacement(
            replaceRange: clamped,
            replacementText: wrapped,
            newSelectedRange: NSRange(location: clamped.location + (wrapped as NSString).length, length: 0)
        )
    }

    public static func isWebOrMailURL(_ raw: String) -> Bool {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty, !s.contains(where: \.isWhitespace) else { return false }
        let lower = s.lowercased()
        guard lower.hasPrefix("http://") || lower.hasPrefix("https://") || lower.hasPrefix("mailto:") else {
            return false
        }
        guard let url = URL(string: s), let scheme = url.scheme else { return false }
        if scheme == "mailto" {
            return s.contains("@")
        }
        return (url.host?.isEmpty == false)
    }

    // MARK: - Block & Paragraph Formatting

    /// Sets or toggles ATX heading level (1...6) on the current line
    public static func setHeadingLevel(in text: String, selectedRange: NSRange, level: Int) -> TextReplacement {
        let ns = text as NSString
        let clamped = clampRange(selectedRange, maxLength: ns.length)
        let cleanRange = cleanLineContentRange(in: ns, at: clamped.location)
        let line = ns.substring(with: cleanRange)

        let stripped = stripBlockPrefix(from: line)
        let targetPrefix = String(repeating: "#", count: max(1, min(6, level))) + " "
        let updated: String
        if line.trimmingCharacters(in: .whitespaces).hasPrefix(targetPrefix) {
            updated = stripped
        } else {
            updated = targetPrefix + stripped
        }
        return TextReplacement(
            replaceRange: cleanRange,
            replacementText: updated,
            newSelectedRange: NSRange(location: cleanRange.location + (updated as NSString).length, length: 0)
        )
    }

    /// Converts current line or selected lines back to plain paragraphs (strips heading/quote/list markers).
    public static func setParagraph(in text: String, selectedRange: NSRange) -> TextReplacement {
        transformSelectedLines(in: text, selectedRange: selectedRange) { lines in
            lines.map { stripBlockPrefix(from: $0) }
        }
    }

    /// Toggles `> ` blockquote prefix on the active line or all selected lines.
    public static func toggleBlockquote(in text: String, selectedRange: NSRange) -> TextReplacement {
        transformSelectedLines(in: text, selectedRange: selectedRange) { lines in
            let nonEmpty = lines.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            let allQuoted = !nonEmpty.isEmpty && nonEmpty.allSatisfy {
                $0.trimmingCharacters(in: .whitespaces).hasPrefix(">")
            }
            return lines.map { line in
                if allQuoted {
                    return line.replacingOccurrences(of: #"^(\s*)>\s?"#, with: "$1", options: .regularExpression)
                } else {
                    if line.trimmingCharacters(in: .whitespaces).isEmpty { return ">" }
                    let cleaned = stripBlockPrefix(from: line)
                    return "> \(cleaned)"
                }
            }
        }
    }

    /// Toggles unordered list (`- ` or `* `) on the active line or selected lines.
    public static func toggleUnorderedList(
        in text: String,
        selectedRange: NSRange,
        marker: String = "-"
    ) -> TextReplacement {
        let m = marker.isEmpty ? "-" : marker
        return transformSelectedLines(in: text, selectedRange: selectedRange) { lines in
            let nonEmpty = lines.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            let allUnordered = !nonEmpty.isEmpty && nonEmpty.allSatisfy { line in
                let full = NSRange(location: 0, length: (line as NSString).length)
                let isTask = taskPrefixRegex.firstMatch(in: line, range: full) != nil ||
                             emptyTaskRegex.firstMatch(in: line, range: full) != nil
                if isTask { return false }
                return bulletPrefixRegex.firstMatch(in: line, range: full) != nil ||
                       emptyBulletRegex.firstMatch(in: line, range: full) != nil
            }
            return lines.map { line in
                if allUnordered {
                    return stripBlockPrefix(from: line)
                } else {
                    let indent = leadingWhitespace(of: line)
                    let body = stripBlockPrefix(from: line)
                    return "\(indent)\(m) \(body)"
                }
            }
        }
    }

    /// Toggles ordered list (`1. `, `2. `, ...) on the active line or selected lines.
    public static func toggleOrderedList(in text: String, selectedRange: NSRange) -> TextReplacement {
        transformSelectedLines(in: text, selectedRange: selectedRange) { lines in
            let nonEmpty = lines.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            let allOrdered = !nonEmpty.isEmpty && nonEmpty.allSatisfy { line in
                let full = NSRange(location: 0, length: (line as NSString).length)
                return orderedPrefixRegex.firstMatch(in: line, range: full) != nil ||
                       emptyOrderedRegex.firstMatch(in: line, range: full) != nil
            }
            var idx = 1
            return lines.map { line in
                if allOrdered {
                    return stripBlockPrefix(from: line)
                } else {
                    let indent = leadingWhitespace(of: line)
                    let body = stripBlockPrefix(from: line)
                    defer { idx += 1 }
                    return "\(indent)\(idx). \(body)"
                }
            }
        }
    }

    /// Toggles GFM task list (`- [ ] `) on the active line or selected lines.
    public static func toggleTaskList(in text: String, selectedRange: NSRange) -> TextReplacement {
        transformSelectedLines(in: text, selectedRange: selectedRange) { lines in
            let nonEmpty = lines.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            let allTasks = !nonEmpty.isEmpty && nonEmpty.allSatisfy { line in
                let full = NSRange(location: 0, length: (line as NSString).length)
                return taskPrefixRegex.firstMatch(in: line, range: full) != nil ||
                       emptyTaskRegex.firstMatch(in: line, range: full) != nil
            }
            return lines.map { line in
                if allTasks {
                    return stripBlockPrefix(from: line)
                } else {
                    let indent = leadingWhitespace(of: line)
                    let body = stripBlockPrefix(from: line)
                    return "\(indent)- [ ] \(body)"
                }
            }
        }
    }

    // MARK: - Block Insertion

    public static func insertCodeBlock(
        in text: String,
        selectedRange: NSRange,
        language: String = ""
    ) -> TextReplacement {
        let ns = text as NSString
        let clamped = clampRange(selectedRange, maxLength: ns.length)
        let selected = ns.substring(with: clamped)
        let needsLeadingNewline = clamped.location > 0 && ns.character(at: clamped.location - 1) != 10
        let prefix = needsLeadingNewline ? "\n\n" : ""

        if !selected.isEmpty {
            let block = "\(prefix)```\(language)\n\(selected)\n```\n"
            let langPos = clamped.location + (prefix as NSString).length + 3
            return TextReplacement(
                replaceRange: clamped,
                replacementText: block,
                newSelectedRange: NSRange(location: langPos, length: (language as NSString).length)
            )
        } else {
            let block = "\(prefix)```\(language)\n\n```\n"
            let cursorPos = clamped.location + (prefix as NSString).length + 3 + (language as NSString).length
            return TextReplacement(
                replaceRange: clamped,
                replacementText: block,
                newSelectedRange: NSRange(location: cursorPos, length: 0)
            )
        }
    }

    public static func insertMathBlock(in text: String, selectedRange: NSRange) -> TextReplacement {
        let ns = text as NSString
        let clamped = clampRange(selectedRange, maxLength: ns.length)
        let selected = ns.substring(with: clamped)
        let needsLeadingNewline = clamped.location > 0 && ns.character(at: clamped.location - 1) != 10
        let prefix = needsLeadingNewline ? "\n\n" : ""
        let body = selected.isEmpty ? "" : selected
        let block = "\(prefix)$$\n\(body)\n$$\n"
        let cursorPos = clamped.location + (prefix as NSString).length + 3
        return TextReplacement(
            replaceRange: clamped,
            replacementText: block,
            newSelectedRange: NSRange(location: cursorPos, length: (body as NSString).length)
        )
    }

    public static func insertHorizontalRule(in text: String, selectedRange: NSRange) -> TextReplacement {
        let ns = text as NSString
        let clamped = clampRange(selectedRange, maxLength: ns.length)
        let needsLeadingNewline = clamped.location > 0 && ns.character(at: clamped.location - 1) != 10
        let prefix = needsLeadingNewline ? "\n\n" : ""
        let inserted = "\(prefix)---\n\n"
        return TextReplacement(
            replaceRange: clamped,
            replacementText: inserted,
            newSelectedRange: NSRange(location: clamped.location + (inserted as NSString).length, length: 0)
        )
    }

    public static func insertParagraphAbove(in text: String, selectedRange: NSRange) -> TextReplacement {
        let ns = text as NSString
        let clamped = clampRange(selectedRange, maxLength: ns.length)
        let lineRange = ns.lineRange(for: NSRange(location: clamped.location, length: 0))
        let insertRange = NSRange(location: lineRange.location, length: 0)
        return TextReplacement(
            replaceRange: insertRange,
            replacementText: "\n\n",
            newSelectedRange: NSRange(location: lineRange.location, length: 0)
        )
    }

    public static func insertParagraphBelow(in text: String, selectedRange: NSRange) -> TextReplacement {
        let ns = text as NSString
        let clamped = clampRange(selectedRange, maxLength: ns.length)
        let lineRange = ns.lineRange(for: NSRange(location: NSMaxRange(clamped), length: 0))
        let lineEnd = NSMaxRange(lineRange)
        let endsWithNewline = lineEnd > lineRange.location && ns.character(at: lineEnd - 1) == 10
        let insertion = endsWithNewline ? "\n\n" : "\n\n"
        let cursorPos = endsWithNewline ? lineEnd + 1 : lineEnd + 2
        return TextReplacement(
            replaceRange: NSRange(location: lineEnd, length: 0),
            replacementText: insertion,
            newSelectedRange: NSRange(location: cursorPos, length: 0)
        )
    }

    /// Toggles a task checkbox `- [ ]` <-> `- [x]` on a specific 1-based line number (triggered from WebView click!)
    public static func toggleTaskCheckbox(in text: String, oneBasedLine: Int) -> String? {
        guard oneBasedLine >= 1 else { return nil }
        var lines = text.components(separatedBy: "\n")
        let idx = oneBasedLine - 1
        guard idx < lines.count else { return nil }

        let line = lines[idx]
        if let range = line.range(of: #"\[ \]"#, options: .regularExpression) {
            lines[idx].replaceSubrange(range, with: "[x]")
            return lines.joined(separator: "\n")
        } else if let range = line.range(of: #"\[[xX]\]"#, options: .regularExpression) {
            lines[idx].replaceSubrange(range, with: "[ ]")
            return lines.joined(separator: "\n")
        }
        return nil
    }

    /// Strips Markdown syntax to readable plain text (used for "Copy as Plain Text").
    public static func stripMarkdownToPlainText(_ markdown: String) -> String {
        let lines = markdown
            .replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n")
        var result: [String] = []
        var inCodeFence = false

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                inCodeFence.toggle()
                continue
            }
            if inCodeFence {
                result.append(line)
                continue
            }
            if trimmed == "---" || trimmed == "***" || trimmed == "___" {
                result.append("")
                continue
            }
            let blockStripped = stripBlockPrefix(from: line)
            result.append(stripInlineFormatting(blockStripped))
        }
        return result.joined(separator: "\n")
    }

    // MARK: - Private Helpers

    private static func clampRange(_ range: NSRange, maxLength: Int) -> NSRange {
        let loc = max(0, min(range.location, maxLength))
        let len = max(0, min(range.length, maxLength - loc))
        return NSRange(location: loc, length: len)
    }

    private static func cleanLineContentRange(in ns: NSString, at location: Int) -> NSRange {
        let fullLineRange = ns.lineRange(for: NSRange(location: location, length: 0))
        var lineEnd = NSMaxRange(fullLineRange)
        while lineEnd > fullLineRange.location {
            let ch = ns.character(at: lineEnd - 1)
            if ch == 10 || ch == 13 { lineEnd -= 1 } else { break }
        }
        return NSRange(location: fullLineRange.location, length: lineEnd - fullLineRange.location)
    }

    private static func transformSelectedLines(
        in text: String,
        selectedRange: NSRange,
        transform: ([String]) -> [String]
    ) -> TextReplacement {
        let ns = text as NSString
        let clamped = clampRange(selectedRange, maxLength: ns.length)

        let lineRange: NSRange
        if clamped.length > 0 && NSMaxRange(clamped) > clamped.location && ns.character(at: NSMaxRange(clamped) - 1) == 10 {
            lineRange = ns.lineRange(for: NSRange(location: clamped.location, length: max(0, clamped.length - 1)))
        } else {
            lineRange = ns.lineRange(for: clamped)
        }

        var contentEnd = NSMaxRange(lineRange)
        while contentEnd > lineRange.location {
            let ch = ns.character(at: contentEnd - 1)
            if ch == 10 || ch == 13 { contentEnd -= 1 } else { break }
        }
        let targetRange = NSRange(location: lineRange.location, length: contentEnd - lineRange.location)
        let rawSlice = ns.substring(with: targetRange)
        let lines = rawSlice.components(separatedBy: "\n")
        let updatedLines = transform(lines)
        let updatedText = updatedLines.joined(separator: "\n")
        let newSel: NSRange
        if clamped.length == 0 {
            newSel = NSRange(location: targetRange.location + (updatedText as NSString).length, length: 0)
        } else {
            newSel = NSRange(location: targetRange.location, length: (updatedText as NSString).length)
        }
        return TextReplacement(
            replaceRange: targetRange,
            replacementText: updatedText,
            newSelectedRange: newSel
        )
    }

    private static func leadingWhitespace(of line: String) -> String {
        var idx = line.startIndex
        while idx < line.endIndex && (line[idx] == " " || line[idx] == "\t") {
            idx = line.index(after: idx)
        }
        return String(line[..<idx])
    }

    private static func stripBlockPrefix(from line: String) -> String {
        var s = line
        // Strip heading
        s = s.replacingOccurrences(of: #"^\s*#{1,6}\s+"#, with: "", options: .regularExpression)
        if s.trimmingCharacters(in: .whitespaces).range(of: #"^#{1,6}$"#, options: .regularExpression) != nil {
            return ""
        }
        // Strip blockquote(s)
        s = s.replacingOccurrences(of: #"^(\s*>\s?)+"#, with: "", options: .regularExpression)
        // Strip task list
        s = s.replacingOccurrences(of: #"^\s*[-*+]\s+\[[ xX]\]\s*"#, with: "", options: .regularExpression)
        // Strip ordered list
        s = s.replacingOccurrences(of: #"^\s*\d+\.\s*"#, with: "", options: .regularExpression)
        // Strip unordered list
        s = s.replacingOccurrences(of: #"^\s*[-*+]\s+"#, with: "", options: .regularExpression)
        if s.trimmingCharacters(in: .whitespaces).range(of: #"^[-*+]$"#, options: .regularExpression) != nil {
            return ""
        }
        return s
    }

    private static func stripInlineFormatting(_ input: String) -> String {
        var s = input
        let patterns: [(String, String)] = [
            // Images ![alt](url) -> alt
            (#"!\[([^\]]*)\]\([^)]+\)"#, "$1"),
            // Links [label](url) -> label
            (#"\[([^\]]+)\]\([^)]+\)"#, "$1"),
            // HTML underline & highlight tags
            (#"</?(?:u|mark|strong|b|em|i|del|s|code)\b[^>]*>"#, ""),
            // Bold+Italic ***text***
            (#"\*\*\*([^\*]+)\*\*\*"#, "$1"),
            (#"___([^_]+)___"#, "$1"),
            // Bold **text** / __text__
            (#"\*\*([^\*]+)\*\*"#, "$1"),
            (#"__([^_]+)__"#, "$1"),
            // Highlight ==text==
            (#"==([^=]+)=="#, "$1"),
            // Strikethrough ~~text~~
            (#"~~([^~]+)~~"#, "$1"),
            // Inline code `text`
            (#"`([^`]+)`"#, "$1"),
            // Italic *text* / _text_
            (#"(?<!\*)\*([^\*\n]+)\*(?!\*)"#, "$1"),
            (#"(?<![A-Za-z0-9_])_([^_\n]+)_(?![A-Za-z0-9_])"#, "$1")
        ]
        for (pattern, template) in patterns {
            s = s.replacingOccurrences(of: pattern, with: template, options: .regularExpression)
        }
        return s
    }
}
