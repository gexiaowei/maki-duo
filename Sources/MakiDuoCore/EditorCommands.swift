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

public enum EditorCommands {
    private static let taskPrefixRegex = try! NSRegularExpression(pattern: #"^(\s*)([-*+])\s+\[[ xX]\]\s+(.*)$"#)
    private static let emptyTaskRegex = try! NSRegularExpression(pattern: #"^(\s*)([-*+])\s+\[[ xX]\]\s*$"#)
    private static let orderedPrefixRegex = try! NSRegularExpression(pattern: #"^(\s*)(\d+)\.\s+(.*)$"#)
    private static let emptyOrderedRegex = try! NSRegularExpression(pattern: #"^(\s*)(\d+)\.\s*$"#)
    private static let bulletPrefixRegex = try! NSRegularExpression(pattern: #"^(\s*)([-*+])\s+(.*)$"#)
    private static let emptyBulletRegex = try! NSRegularExpression(pattern: #"^(\s*)([-*+])\s*$"#)

    /// Handles smart list & task continuation on Enter key. Returns nil if standard newline should be inserted.
    public static func smartNewline(in text: String, selectedRange: NSRange) -> TextReplacement? {
        guard selectedRange.length == 0 else { return nil }
        let ns = text as NSString
        guard selectedRange.location <= ns.length else { return nil }

        let fullLineRange = ns.lineRange(for: NSRange(location: selectedRange.location, length: 0))
        var lineEnd = NSMaxRange(fullLineRange)
        while lineEnd > fullLineRange.location {
            let ch = ns.character(at: lineEnd - 1)
            if ch == 10 || ch == 13 { lineEnd -= 1 } else { break }
        }
        let lineContentRange = NSRange(location: fullLineRange.location, length: lineEnd - fullLineRange.location)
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

    /// Toggles symmetrical inline markers like `**`, `*`, `` ` ``, `~~` around the current selection
    public static func toggleInlineWrap(in text: String, selectedRange: NSRange, marker: String) -> TextReplacement {
        let ns = text as NSString
        let mLen = (marker as NSString).length
        let selText = ns.substring(with: selectedRange)

        // Case A: selection itself starts & ends with marker
        if selText.hasPrefix(marker) && selText.hasSuffix(marker) && (selText as NSString).length >= mLen * 2 {
            let inner = (selText as NSString).substring(with: NSRange(location: mLen, length: (selText as NSString).length - mLen * 2))
            return TextReplacement(
                replaceRange: selectedRange,
                replacementText: inner,
                newSelectedRange: NSRange(location: selectedRange.location, length: (inner as NSString).length)
            )
        }

        // Case B: immediately surrounded by marker outside selection
        if selectedRange.location >= mLen && NSMaxRange(selectedRange) + mLen <= ns.length {
            let before = ns.substring(with: NSRange(location: selectedRange.location - mLen, length: mLen))
            let after = ns.substring(with: NSRange(location: NSMaxRange(selectedRange), length: mLen))
            if before == marker && after == marker {
                let outerRange = NSRange(location: selectedRange.location - mLen, length: selectedRange.length + mLen * 2)
                return TextReplacement(
                    replaceRange: outerRange,
                    replacementText: selText,
                    newSelectedRange: NSRange(location: outerRange.location, length: selectedRange.length)
                )
            }
        }

        let wrapped = "\(marker)\(selText)\(marker)"
        return TextReplacement(
            replaceRange: selectedRange,
            replacementText: wrapped,
            newSelectedRange: NSRange(location: selectedRange.location + mLen, length: selectedRange.length)
        )
    }

    /// Inserts `[selection](url)` and selects `url` for immediate typing
    public static func wrapLink(in text: String, selectedRange: NSRange) -> TextReplacement {
        let ns = text as NSString
        let selText = ns.substring(with: selectedRange)
        let label = selText.isEmpty ? "链接标题" : selText
        let urlPlaceholder = "https://"
        let inserted = "[\(label)](\(urlPlaceholder))"
        let urlOffset = selectedRange.location + 1 + (label as NSString).length + 2
        return TextReplacement(
            replaceRange: selectedRange,
            replacementText: inserted,
            newSelectedRange: NSRange(location: urlOffset, length: (urlPlaceholder as NSString).length)
        )
    }

    /// Sets or toggles ATX heading level (1...6) on the current line
    public static func setHeadingLevel(in text: String, selectedRange: NSRange, level: Int) -> TextReplacement {
        let ns = text as NSString
        let lineRange = ns.lineRange(for: NSRange(location: selectedRange.location, length: 0))
        var contentLen = lineRange.length
        while contentLen > 0 {
            let c = ns.character(at: lineRange.location + contentLen - 1)
            if c == 10 || c == 13 { contentLen -= 1 } else { break }
        }
        let cleanRange = NSRange(location: lineRange.location, length: contentLen)
        let line = ns.substring(with: cleanRange)

        let stripped = line.replacingOccurrences(of: #"^\s*#{1,6}\s+"#, with: "", options: .regularExpression)
        let targetPrefix = String(repeating: "#", count: max(1, min(6, level))) + " "
        let updated: String
        if line.hasPrefix(targetPrefix) {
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
}
