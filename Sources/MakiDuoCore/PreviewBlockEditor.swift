import Foundation

/// Deterministic source-line block slicing, replacement, and appending for inline editing in preview mode.
public enum PreviewBlockEditor {
    public struct LocatedBlock: Equatable, Sendable {
        /// 1-based inclusive start line
        public let startLine: Int
        /// 1-based inclusive end line (trailing blank separator lines trimmed)
        public let endLine: Int
        /// UTF-16 character range of lines `startLine...endLine` (excluding the final line break)
        public let utf16Range: NSRange
        /// Exact raw Markdown slice corresponding to `utf16Range`
        public let rawMarkdown: String
    }

    private struct LineRecord {
        /// UTF-16 location where the line starts
        let start: Int
        /// UTF-16 length excluding line break (`\r\n`, `\n`, or `\r`)
        let contentLength: Int
        /// UTF-16 length including line break
        let totalLength: Int
        let content: String

        var contentEnd: Int { start + contentLength }
        var totalEnd: Int { start + totalLength }
        var isBlank: Bool { content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    /// Locates the 1-based inclusive line span `startLine...endLine` in `text`,
    /// trimming any trailing blank separator lines that `markdown-it`'s `token.map` may include.
    public static func locateBlock(in text: String, startLine: Int, endLine: Int) -> LocatedBlock? {
        guard startLine >= 1, endLine >= startLine else { return nil }
        let records = parseLineRecords(in: text)
        guard !records.isEmpty, startLine <= records.count else { return nil }

        let clampedStart = max(1, min(startLine, records.count))
        var clampedEnd = max(clampedStart, min(endLine, records.count))

        // Trim trailing whitespace-only separator lines so editing a list/blockquote preserves spacing below it.
        while clampedEnd > clampedStart && records[clampedEnd - 1].isBlank {
            clampedEnd -= 1
        }

        let startOffset = records[clampedStart - 1].start
        let endOffset = records[clampedEnd - 1].contentEnd
        let range = NSRange(location: startOffset, length: max(0, endOffset - startOffset))
        let raw = (text as NSString).substring(with: range)

        return LocatedBlock(
            startLine: clampedStart,
            endLine: clampedEnd,
            utf16Range: range,
            rawMarkdown: raw
        )
    }

    /// Replaces the located block with `newMarkdown`.
    /// - Preserves the document's line-ending convention (`\r\n` vs `\n`).
    /// - Preserves trailing spaces (e.g., Markdown hard line breaks), trimming only accidental trailing line breaks.
    /// - If `newMarkdown` is empty or whitespace-only, deletes the block cleanly along with one adjacent blank separator line.
    /// - Returns `nil` if the range is invalid or no change occurred.
    public static func replaceBlock(
        in text: String,
        startLine: Int,
        endLine: Int,
        newMarkdown: String
    ) -> String? {
        let records = parseLineRecords(in: text)
        guard !records.isEmpty, startLine >= 1, endLine >= startLine, startLine <= records.count else {
            return nil
        }

        let clampedStart = max(1, min(startLine, records.count))
        var clampedEnd = max(clampedStart, min(endLine, records.count))
        while clampedEnd > clampedStart && records[clampedEnd - 1].isBlank {
            clampedEnd -= 1
        }

        let lineEnding = detectLineEnding(in: text)
        let normalizedInput = normalizeLineEndings(newMarkdown, to: lineEnding)
        let trimmedLineBreaks = trimTrailingLineBreaks(normalizedInput)

        let ns = text as NSString

        // Deletion case: remove the block and collapse one adjacent separator line so no triple blank lines remain.
        if trimmedLineBreaks.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let startIdx = clampedStart - 1
            let endIdx = clampedEnd - 1

            var deleteStart = records[startIdx].start
            var deleteEnd = records[endIdx].totalEnd

            // Prefer consuming a following blank separator line; if at EOF, consume one preceding blank line instead.
            if endIdx + 1 < records.count && records[endIdx + 1].isBlank {
                deleteEnd = records[endIdx + 1].totalEnd
            } else if startIdx > 0 && records[startIdx - 1].isBlank {
                deleteStart = records[startIdx - 1].start
                // If deleting up to EOF, also avoid leaving a stray trailing blank line before deleted block
                if endIdx == records.count - 1 && startIdx >= 2 {
                    deleteStart = records[startIdx - 2].contentEnd
                }
            } else if startIdx > 0 && endIdx == records.count - 1 && records[endIdx].totalLength == records[endIdx].contentLength {
                // Deleting last line with no trailing newline: also remove the newline at the end of the previous line.
                deleteStart = records[startIdx - 1].contentEnd
            }

            let deleteRange = NSRange(location: deleteStart, length: max(0, deleteEnd - deleteStart))
            let updated = ns.replacingCharacters(in: deleteRange, with: "")
            return updated == text ? nil : updated
        }

        let startOffset = records[clampedStart - 1].start
        let endOffset = records[clampedEnd - 1].contentEnd
        let replaceRange = NSRange(location: startOffset, length: max(0, endOffset - startOffset))
        let currentSlice = ns.substring(with: replaceRange)
        guard trimmedLineBreaks != currentSlice else { return nil }

        return ns.replacingCharacters(in: replaceRange, with: trimmedLineBreaks)
    }

    /// Appends a new Markdown block at the end of `text`, ensuring clean blank-line separation.
    /// Returns `nil` when `newMarkdown` is blank.
    public static func appendBlock(in text: String, newMarkdown: String) -> String? {
        let lineEnding = detectLineEnding(in: text)
        let normalizedInput = normalizeLineEndings(newMarkdown, to: lineEnding)
        let cleaned = trimTrailingLineBreaks(normalizedInput)
        guard !cleaned.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }

        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let hadTrailingNewline = text.hasSuffix("\n") || text.hasSuffix("\r")
            return hadTrailingNewline ? (cleaned + lineEnding) : cleaned
        }

        let hadTrailingNewline = text.hasSuffix("\n") || text.hasSuffix("\r")
        let bodyWithoutTrailingBreaks = trimTrailingLineBreaks(text)
        let suffix = hadTrailingNewline ? lineEnding : ""
        return bodyWithoutTrailingBreaks + lineEnding + lineEnding + cleaned + suffix
    }

    // MARK: - Helpers

    private static func detectLineEnding(in text: String) -> String {
        text.contains("\r\n") ? "\r\n" : "\n"
    }

    private static func normalizeLineEndings(_ s: String, to lineEnding: String) -> String {
        let lf = s.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        return lineEnding == "\n" ? lf : lf.replacingOccurrences(of: "\n", with: lineEnding)
    }

    private static func trimTrailingLineBreaks(_ s: String) -> String {
        var result = s
        while result.hasSuffix("\n") || result.hasSuffix("\r") {
            result.removeLast()
        }
        return result
    }

    private static func parseLineRecords(in text: String) -> [LineRecord] {
        let ns = text as NSString
        let totalLen = ns.length
        guard totalLen > 0 else { return [] }

        var records: [LineRecord] = []
        var loc = 0
        while loc < totalLen {
            let lineRange = ns.lineRange(for: NSRange(location: loc, length: 0))
            var contentLen = lineRange.length
            if contentLen > 0 {
                let lastChar = ns.character(at: lineRange.location + contentLen - 1)
                if lastChar == 0x0A { // \n
                    contentLen -= 1
                    if contentLen > 0 && ns.character(at: lineRange.location + contentLen - 1) == 0x0D { // \r\n
                        contentLen -= 1
                    }
                } else if lastChar == 0x0D { // \r
                    contentLen -= 1
                }
            }
            let content = ns.substring(with: NSRange(location: lineRange.location, length: contentLen))
            records.append(LineRecord(
                start: lineRange.location,
                contentLength: contentLen,
                totalLength: lineRange.length,
                content: content
            ))
            let nextLoc = NSMaxRange(lineRange)
            if nextLoc <= loc { break }
            loc = nextLoc
        }
        return records
    }
}
