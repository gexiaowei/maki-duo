import Foundation

public enum UnorderedListMarker: String, CaseIterable, Identifiable, Codable, Sendable {
    case dash = "-"
    case asterisk = "*"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .dash: return L10n.tr("format.unordered_marker.dash")
        case .asterisk: return L10n.tr("format.unordered_marker.asterisk")
        }
    }
}

public struct MarkdownFormatOptions: Codable, Equatable, Sendable {
    public var normalizeHeadings: Bool
    public var normalizeListMarkers: Bool
    public var unorderedListMarker: UnorderedListMarker
    public var renumberOrderedLists: Bool
    public var alignTables: Bool
    public var spaceCJKAndLatin: Bool
    public var trimTrailingWhitespace: Bool
    public var normalizeBlankLines: Bool
    public var formatOnSave: Bool

    public init(
        normalizeHeadings: Bool = true,
        normalizeListMarkers: Bool = true,
        unorderedListMarker: UnorderedListMarker = .dash,
        renumberOrderedLists: Bool = true,
        alignTables: Bool = true,
        spaceCJKAndLatin: Bool = true,
        trimTrailingWhitespace: Bool = true,
        normalizeBlankLines: Bool = true,
        formatOnSave: Bool = false
    ) {
        self.normalizeHeadings = normalizeHeadings
        self.normalizeListMarkers = normalizeListMarkers
        self.unorderedListMarker = unorderedListMarker
        self.renumberOrderedLists = renumberOrderedLists
        self.alignTables = alignTables
        self.spaceCJKAndLatin = spaceCJKAndLatin
        self.trimTrailingWhitespace = trimTrailingWhitespace
        self.normalizeBlankLines = normalizeBlankLines
        self.formatOnSave = formatOnSave
    }

    public static let `default` = MarkdownFormatOptions()
}

public struct MarkdownFormatResult: Equatable, Sendable {
    public let formattedText: String
    public let didChange: Bool
    public let formattedTablesCount: Int
    public let normalizedHeadingsCount: Int
    public let normalizedListsCount: Int
    public let cjkSpacingFixesCount: Int
    public let whitespaceFixesCount: Int

    public var summary: String {
        guard didChange else {
            return L10n.tr("format.summary.unchanged")
        }
        var parts: [String] = []
        if formattedTablesCount > 0 { parts.append(L10n.tr("format.summary.tables", formattedTablesCount)) }
        if normalizedHeadingsCount > 0 { parts.append(L10n.tr("format.summary.headings", normalizedHeadingsCount)) }
        if normalizedListsCount > 0 { parts.append(L10n.tr("format.summary.lists", normalizedListsCount)) }
        if cjkSpacingFixesCount > 0 { parts.append(L10n.tr("format.summary.cjk_spacing", cjkSpacingFixesCount)) }
        if whitespaceFixesCount > 0 { parts.append(L10n.tr("format.summary.whitespace", whitespaceFixesCount)) }
        if parts.isEmpty {
            return L10n.tr("format.summary.done")
        }
        return L10n.tr("format.summary.prefix", parts.joined(separator: L10n.tr("common.list_separator")))
    }
}

public enum MarkdownFormatter {
    private static let hrRegex = try! NSRegularExpression(pattern: #"^\s{0,3}(?:-\s*-\s*-[- ]*|\*\s*\*\s*\*[* ]*|_\s*_\s*_[_ ]*)\s*$"#)
    private static let tableSeparatorRegex = try! NSRegularExpression(pattern: #"^\s*\|?(?:\s*:?-{1,}:?\s*\|)+\s*:?-{1,}:?\s*\|?\s*$|^\s*\|(?:\s*:?-{1,}:?\s*\|)+\s*$"#)
    private static let atxHeadingRegex = try! NSRegularExpression(pattern: #"^([ \t]*)(#{1,6})([ \t]*)(.*)$"#)
    private static let unorderedListRegex = try! NSRegularExpression(pattern: #"^(\s*)([-*+])([ \t]+)(.*)$"#)
    private static let taskCheckboxRegex = try! NSRegularExpression(pattern: #"^\[([ xX])\]([ \t]+)(.*)$"#)
    private static let orderedListRegex = try! NSRegularExpression(pattern: #"^(\s*)(\d+)\.([ \t]+)(.*)$"#)

    /// Formats a full Markdown document or a selected fragment.
    public static func format(
        _ input: String,
        options: MarkdownFormatOptions = .default,
        isSelectionFragment: Bool = false
    ) -> MarkdownFormatResult {
        guard !input.isEmpty else {
            return MarkdownFormatResult(
                formattedText: input,
                didChange: false,
                formattedTablesCount: 0,
                normalizedHeadingsCount: 0,
                normalizedListsCount: 0,
                cjkSpacingFixesCount: 0,
                whitespaceFixesCount: 0
            )
        }

        let normalizedEOL = input
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let hadTrailingNewline = normalizedEOL.hasSuffix("\n")
        var lines = normalizedEOL.components(separatedBy: "\n")
        if hadTrailingNewline, lines.last == "" {
            lines.removeLast()
        }

        var output: [String] = []
        var tablesCount = 0
        var headingsCount = 0
        var listsCount = 0
        var cjkFixes = 0
        var whitespaceFixes = 0

        var idx = 0

        // 1. Preserve YAML frontmatter if present at start of full document
        if !isSelectionFragment, lines.count >= 2, lines[0].trimmingCharacters(in: .whitespaces) == "---" {
            var closingIdx: Int? = nil
            for j in 1..<lines.count {
                let t = lines[j].trimmingCharacters(in: .whitespaces)
                if t == "---" || t == "..." {
                    closingIdx = j
                    break
                }
            }
            if let endIdx = closingIdx {
                for j in 0...endIdx {
                    output.append(lines[j])
                }
                idx = endIdx + 1
            }
        }

        var inCodeFence = false
        var fenceChar: Character = "`"
        var fenceLen = 0
        var inMathBlock = false
        var inIndentedCodeBlock = false
        var prevLineWasBlankOrStart = true
        var activeListContentIndent: Int? = nil

        // Track ordered list counters keyed by indentation width
        var orderedCounters: [Int: Int] = [:]

        func resetOrderedCounters() {
            orderedCounters.removeAll()
        }

        while idx < lines.count {
            let rawLine = lines[idx]
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            let leadCols = leadingColumnWidth(of: rawLine)

            // Handle fenced code blocks verbatim
            if !inMathBlock && !inIndentedCodeBlock, let (ch, count, info) = parseFenceLine(rawLine) {
                if !inCodeFence {
                    resetOrderedCounters()
                    if leadCols < (activeListContentIndent ?? 1) {
                        activeListContentIndent = nil
                    }
                    if options.normalizeBlankLines,
                       let last = output.last,
                       !last.trimmingCharacters(in: .whitespaces).isEmpty,
                       !last.trimmingCharacters(in: .whitespaces).hasPrefix(">") {
                        output.append("")
                        whitespaceFixes += 1
                    }
                    inCodeFence = true
                    fenceChar = ch
                    fenceLen = count
                    let cleaned = options.trimTrailingWhitespace ? trimTrailing(rawLine, preserveHardBreak: false) : rawLine
                    if cleaned != rawLine { whitespaceFixes += 1 }
                    output.append(cleaned)
                    prevLineWasBlankOrStart = false
                    idx += 1
                    continue
                } else if ch == fenceChar && count >= fenceLen && info.isEmpty {
                    inCodeFence = false
                    let cleaned = options.trimTrailingWhitespace ? trimTrailing(rawLine, preserveHardBreak: false) : rawLine
                    if cleaned != rawLine { whitespaceFixes += 1 }
                    output.append(cleaned)
                    if options.normalizeBlankLines,
                       idx + 1 < lines.count,
                       !lines[idx + 1].trimmingCharacters(in: .whitespaces).isEmpty {
                        output.append("")
                        whitespaceFixes += 1
                        prevLineWasBlankOrStart = true
                    } else {
                        prevLineWasBlankOrStart = false
                    }
                    idx += 1
                    continue
                }
            }

            if inCodeFence {
                output.append(rawLine)
                idx += 1
                continue
            }

            // Handle display math blocks ($$ ... $$) verbatim
            if !inIndentedCodeBlock && trimmed == "$$" {
                resetOrderedCounters()
                if leadCols < (activeListContentIndent ?? 1) {
                    activeListContentIndent = nil
                }
                if !inMathBlock {
                    if options.normalizeBlankLines,
                       let last = output.last,
                       !last.trimmingCharacters(in: .whitespaces).isEmpty {
                        output.append("")
                        whitespaceFixes += 1
                    }
                    inMathBlock = true
                    output.append("$$")
                    prevLineWasBlankOrStart = false
                } else {
                    inMathBlock = false
                    output.append("$$")
                    if options.normalizeBlankLines,
                       idx + 1 < lines.count,
                       !lines[idx + 1].trimmingCharacters(in: .whitespaces).isEmpty {
                        output.append("")
                        whitespaceFixes += 1
                        prevLineWasBlankOrStart = true
                    } else {
                        prevLineWasBlankOrStart = false
                    }
                }
                idx += 1
                continue
            }

            if inMathBlock {
                output.append(rawLine)
                idx += 1
                continue
            }

            // Handle CommonMark indented code blocks (4+ spaces or tab outside active list continuation)
            let codeIndentThreshold = (activeListContentIndent ?? 0) + 4
            if inIndentedCodeBlock {
                if trimmed.isEmpty {
                    // Stay in indented code block if a following non-blank line continues at code indent
                    var lookahead = idx + 1
                    while lookahead < lines.count && lines[lookahead].trimmingCharacters(in: .whitespaces).isEmpty {
                        lookahead += 1
                    }
                    if lookahead < lines.count && leadingColumnWidth(of: lines[lookahead]) >= codeIndentThreshold {
                        output.append(rawLine)
                        prevLineWasBlankOrStart = true
                        idx += 1
                        continue
                    } else {
                        inIndentedCodeBlock = false
                    }
                } else if leadCols >= codeIndentThreshold {
                    output.append(rawLine)
                    prevLineWasBlankOrStart = false
                    idx += 1
                    continue
                } else {
                    inIndentedCodeBlock = false
                }
            } else if !trimmed.isEmpty && prevLineWasBlankOrStart && leadCols >= codeIndentThreshold {
                inIndentedCodeBlock = true
                resetOrderedCounters()
                output.append(rawLine)
                prevLineWasBlankOrStart = false
                idx += 1
                continue
            }

            // Handle GFM tables as a cohesive block (preserving any enclosing list indentation)
            if options.alignTables,
               idx + 1 < lines.count,
               isPotentialTableHeader(rawLine),
               isTableSeparatorLine(lines[idx + 1]) {
                resetOrderedCounters()
                let tableIndent = leadingWhitespacePrefix(of: rawLine)
                let isNestedTable = !tableIndent.isEmpty
                if !isNestedTable {
                    activeListContentIndent = nil
                }
                var tableEnd = idx + 2
                while tableEnd < lines.count {
                    let candidate = lines[tableEnd]
                    let cTrim = candidate.trimmingCharacters(in: .whitespaces)
                    if cTrim.isEmpty || !candidate.contains("|") || parseFenceLine(candidate) != nil {
                        break
                    }
                    tableEnd += 1
                }

                let tableSlice = Array(lines[idx..<tableEnd])
                let (formattedTable, tableChanged, cellCjkFixes) = formatTable(
                    tableSlice,
                    spaceCJK: options.spaceCJKAndLatin,
                    indent: tableIndent
                )
                if tableChanged {
                    tablesCount += 1
                }
                cjkFixes += cellCjkFixes

                if options.normalizeBlankLines,
                   !isNestedTable,
                   let last = output.last,
                   !last.trimmingCharacters(in: .whitespaces).isEmpty {
                    output.append("")
                    whitespaceFixes += 1
                }
                output.append(contentsOf: formattedTable)
                if options.normalizeBlankLines,
                   !isNestedTable,
                   tableEnd < lines.count,
                   !lines[tableEnd].trimmingCharacters(in: .whitespaces).isEmpty {
                    output.append("")
                    whitespaceFixes += 1
                    prevLineWasBlankOrStart = true
                } else {
                    prevLineWasBlankOrStart = false
                }

                idx = tableEnd
                continue
            }

            // Blank line handling
            if trimmed.isEmpty {
                if options.trimTrailingWhitespace && !rawLine.isEmpty {
                    whitespaceFixes += 1
                }
                prevLineWasBlankOrStart = true
                if options.normalizeBlankLines {
                    if output.isEmpty && !isSelectionFragment {
                        whitespaceFixes += 1
                        idx += 1
                        continue
                    }
                    if output.last == "" {
                        whitespaceFixes += 1
                        idx += 1
                        continue
                    }
                }
                output.append("")
                idx += 1
                continue
            }

            // Determine whether this line can carry a semantic Markdown hard break (trailing 2 spaces)
            let nextLineContinuesParagraph: Bool = {
                guard idx + 1 < lines.count else { return false }
                let nextTrim = lines[idx + 1].trimmingCharacters(in: .whitespaces)
                guard !nextTrim.isEmpty else { return false }
                if parseFenceLine(lines[idx + 1]) != nil || nextTrim == "$$" { return false }
                return true
            }()

            let nsRaw = rawLine as NSString
            let isHeadingCandidate = atxHeadingRegex.firstMatch(in: rawLine, range: NSRange(location: 0, length: nsRaw.length)) != nil
            let isHRCandidate = hrRegex.firstMatch(in: rawLine, range: NSRange(location: 0, length: nsRaw.length)) != nil

            var line = rawLine
            if options.trimTrailingWhitespace {
                let preserveBreak = nextLineContinuesParagraph && !isHeadingCandidate && !isHRCandidate
                let t = trimTrailing(line, preserveHardBreak: preserveBreak)
                if t != line {
                    whitespaceFixes += 1
                    line = t
                }
            }

            // Horizontal rule (don't treat as unordered list!)
            let nsLine = line as NSString
            if hrRegex.firstMatch(in: line, range: NSRange(location: 0, length: nsLine.length)) != nil {
                resetOrderedCounters()
                if leadCols < (activeListContentIndent ?? 1) {
                    activeListContentIndent = nil
                }
                output.append(line)
                prevLineWasBlankOrStart = false
                idx += 1
                continue
            }

            // ATX Headings (preserving enclosing list indentation when nested)
            if options.normalizeHeadings,
               let m = atxHeadingRegex.firstMatch(in: line, range: NSRange(location: 0, length: nsLine.length)) {
                let leadingIndent = nsLine.substring(with: m.range(at: 1))
                let headingIndentCols = leadingColumnWidth(of: leadingIndent)
                let isValidTopLevelHeading = headingIndentCols <= 3
                let isValidNestedHeading = activeListContentIndent.map { headingIndentCols >= $0 && headingIndentCols < $0 + 4 } ?? false
                if isValidTopLevelHeading || isValidNestedHeading {
                    let hashes = nsLine.substring(with: m.range(at: 2))
                    var content = nsLine.substring(with: m.range(at: 4))
                    let hadValidContent = !content.trimmingCharacters(in: .whitespaces).isEmpty && !content.hasPrefix("#")
                    if hadValidContent {
                        resetOrderedCounters()
                        let isNestedInList = activeListContentIndent != nil && headingIndentCols >= (activeListContentIndent ?? Int.max)
                        if !isNestedInList {
                            activeListContentIndent = nil
                        }
                        // Strip trailing closing hashes like `Title ##`
                        content = content.replacingOccurrences(of: #"[ \t]+#+[ \t]*$"#, with: "", options: .regularExpression)
                        content = content.trimmingCharacters(in: .whitespaces)
                        if options.spaceCJKAndLatin {
                            let (spaced, fixes) = applyCJKSpacing(to: content)
                            content = spaced
                            cjkFixes += fixes
                        }
                        let preservedIndent = isNestedInList ? leadingIndent : ""
                        let rebuilt = "\(preservedIndent)\(hashes) \(content)"
                        if rebuilt != line {
                            headingsCount += 1
                        }
                        if options.normalizeBlankLines,
                           !isNestedInList,
                           let last = output.last,
                           !last.trimmingCharacters(in: .whitespaces).isEmpty {
                            output.append("")
                            whitespaceFixes += 1
                        }
                        output.append(rebuilt)
                        if options.normalizeBlankLines,
                           !isNestedInList,
                           idx + 1 < lines.count,
                           !lines[idx + 1].trimmingCharacters(in: .whitespaces).isEmpty {
                            output.append("")
                            whitespaceFixes += 1
                            prevLineWasBlankOrStart = true
                        } else {
                            prevLineWasBlankOrStart = false
                        }
                        idx += 1
                        continue
                    }
                }
            }

            // Unordered lists & task lists
            if options.normalizeListMarkers,
               let m = unorderedListRegex.firstMatch(in: line, range: NSRange(location: 0, length: nsLine.length)) {
                let indent = nsLine.substring(with: m.range(at: 1))
                var body = nsLine.substring(with: m.range(at: 4))
                let bullet = options.unorderedListMarker.rawValue
                let hasTrailingHardBreak = body.hasSuffix("  ") && nextLineContinuesParagraph
                if hasTrailingHardBreak {
                    body = String(body.dropLast(2))
                }

                let nsBody = body as NSString
                if let tm = taskCheckboxRegex.firstMatch(in: body, range: NSRange(location: 0, length: nsBody.length)) {
                    let checkRaw = nsBody.substring(with: tm.range(at: 1))
                    let checkNorm = (checkRaw == "x" || checkRaw == "X") ? "x" : " "
                    var taskContent = nsBody.substring(with: tm.range(at: 3))
                    if options.spaceCJKAndLatin {
                        let (spaced, fixes) = applyCJKSpacing(to: taskContent)
                        taskContent = spaced
                        cjkFixes += fixes
                    }
                    let rebuilt = "\(indent)\(bullet) [\(checkNorm)] \(taskContent)\(hasTrailingHardBreak ? "  " : "")"
                    if rebuilt != line { listsCount += 1 }
                    output.append(rebuilt)
                } else {
                    if options.spaceCJKAndLatin {
                        let (spaced, fixes) = applyCJKSpacing(to: body)
                        body = spaced
                        cjkFixes += fixes
                    }
                    let rebuilt = "\(indent)\(bullet) \(body)\(hasTrailingHardBreak ? "  " : "")"
                    if rebuilt != line { listsCount += 1 }
                    output.append(rebuilt)
                }
                // Update list container indent & clear ordered list counters at same or deeper indent
                let indentWidth = leadingColumnWidth(of: indent)
                activeListContentIndent = indentWidth + 2
                orderedCounters = orderedCounters.filter { $0.key < indentWidth }
                prevLineWasBlankOrStart = false
                idx += 1
                continue
            }

            // Ordered lists
            if let m = orderedListRegex.firstMatch(in: line, range: NSRange(location: 0, length: nsLine.length)) {
                let indent = nsLine.substring(with: m.range(at: 1))
                let origNum = nsLine.substring(with: m.range(at: 2))
                var body = nsLine.substring(with: m.range(at: 4))
                let hasTrailingHardBreak = body.hasSuffix("  ") && nextLineContinuesParagraph
                if hasTrailingHardBreak {
                    body = String(body.dropLast(2))
                }
                let indentWidth = leadingColumnWidth(of: indent)

                // Reset counters for deeper nested lists
                orderedCounters = orderedCounters.filter { $0.key <= indentWidth }
                let numString: String
                if options.renumberOrderedLists {
                    let nextNum = (orderedCounters[indentWidth] ?? 0) + 1
                    orderedCounters[indentWidth] = nextNum
                    numString = "\(nextNum)"
                } else {
                    numString = origNum
                }

                if options.spaceCJKAndLatin {
                    let (spaced, fixes) = applyCJKSpacing(to: body)
                    body = spaced
                    cjkFixes += fixes
                }

                let rebuilt = "\(indent)\(numString). \(body)\(hasTrailingHardBreak ? "  " : "")"
                if rebuilt != line { listsCount += 1 }
                activeListContentIndent = indentWidth + numString.count + 2
                output.append(rebuilt)
                prevLineWasBlankOrStart = false
                idx += 1
                continue
            }

            // Regular line / blockquote
            if let listIndent = activeListContentIndent {
                if leadCols < listIndent {
                    activeListContentIndent = nil
                    resetOrderedCounters()
                }
            } else if !line.hasPrefix("  ") && !line.hasPrefix("\t") {
                resetOrderedCounters()
            }

            // Normalize blockquote leading space (`>text` -> `> text`, preserving callouts `> [!NOTE]`)
            if line.trimmingCharacters(in: .whitespaces).hasPrefix(">") {
                if let normalizedQuote = normalizeBlockquoteLine(line) {
                    if normalizedQuote != line { whitespaceFixes += 1 }
                    line = normalizedQuote
                }
            }

            if options.spaceCJKAndLatin {
                let (spaced, fixes) = applyCJKSpacing(to: line)
                line = spaced
                cjkFixes += fixes
            }

            output.append(line)
            prevLineWasBlankOrStart = false
            idx += 1
        }

        // Clean trailing blank lines if normalizeBlankLines
        if options.normalizeBlankLines && !isSelectionFragment {
            while output.last == "" {
                output.removeLast()
                whitespaceFixes += 1
            }
        }

        var resultText = output.joined(separator: "\n")
        if !isSelectionFragment {
            if options.normalizeBlankLines && !resultText.isEmpty {
                resultText.append("\n")
            } else if hadTrailingNewline {
                resultText.append("\n")
            }
        } else if hadTrailingNewline {
            resultText.append("\n")
        }

        let didChange = (resultText != input)
        return MarkdownFormatResult(
            formattedText: resultText,
            didChange: didChange,
            formattedTablesCount: tablesCount,
            normalizedHeadingsCount: headingsCount,
            normalizedListsCount: listsCount,
            cjkSpacingFixesCount: cjkFixes,
            whitespaceFixesCount: whitespaceFixes
        )
    }

    // MARK: - Helpers

    private static func trimTrailing(_ s: String, preserveHardBreak: Bool = false) -> String {
        var end = s.endIndex
        var trailingSpaces = 0
        var hasTab = false
        while end > s.startIndex {
            let prev = s.index(before: end)
            if s[prev] == " " {
                trailingSpaces += 1
                end = prev
            } else if s[prev] == "\t" {
                hasTab = true
                end = prev
            } else {
                break
            }
        }
        let base = String(s[..<end])
        if preserveHardBreak && !base.isEmpty && !hasTab && trailingSpaces >= 2 {
            return base + "  "
        }
        return base
    }

    private static func leadingColumnWidth(of line: String) -> Int {
        var cols = 0
        for ch in line {
            if ch == " " {
                cols += 1
            } else if ch == "\t" {
                cols += 4 - (cols % 4)
            } else {
                break
            }
        }
        return cols
    }

    private static func leadingWhitespacePrefix(of line: String) -> String {
        var end = line.startIndex
        while end < line.endIndex && (line[end] == " " || line[end] == "\t") {
            end = line.index(after: end)
        }
        return String(line[..<end])
    }

    private static func normalizeBlockquoteLine(_ line: String) -> String? {
        // Only normalize simple leading `>` missing a space before non-space non-`>` content
        var idx = line.startIndex
        while idx < line.endIndex && line[idx] == " " { idx = line.index(after: idx) }
        guard idx < line.endIndex && line[idx] == ">" else { return nil }
        let prefixEnd = line.index(after: idx)
        guard prefixEnd < line.endIndex else { return line }
        let next = line[prefixEnd]
        if next != " " && next != ">" && next != "\t" {
            return String(line[..<prefixEnd]) + " " + String(line[prefixEnd...])
        }
        return line
    }

    private static func parseFenceLine(_ line: String) -> (Character, Int, String)? {
        var idx = line.startIndex
        var leadingSpaces = 0
        while idx < line.endIndex && line[idx] == " " && leadingSpaces < 3 {
            leadingSpaces += 1
            idx = line.index(after: idx)
        }
        guard idx < line.endIndex else { return nil }
        let ch = line[idx]
        guard ch == "`" || ch == "~" else { return nil }

        var count = 0
        while idx < line.endIndex && line[idx] == ch {
            count += 1
            idx = line.index(after: idx)
        }
        guard count >= 3 else { return nil }
        let rest = String(line[idx...])
        if ch == "`" && rest.contains("`") { return nil }
        return (ch, count, rest.trimmingCharacters(in: .whitespaces))
    }

    // MARK: - GFM Table Alignment

    private enum ColumnAlignment {
        case none, left, center, right
    }

    private static func isPotentialTableHeader(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        return !trimmed.isEmpty && trimmed.contains("|")
    }

    private static func isTableSeparatorLine(_ line: String) -> Bool {
        guard line.contains("|") else { return false }
        let ns = line as NSString
        return tableSeparatorRegex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) != nil
    }

    /// Splits a Markdown table row into trimmed cell contents, respecting escaped `\|` and inline `` `code` ``.
    public static func splitTableCells(_ line: String) -> [String] {
        var trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("|") {
            trimmed.removeFirst()
        }
        if trimmed.hasSuffix("|") && !trimmed.hasSuffix("\\|") {
            trimmed.removeLast()
        }

        var cells: [String] = []
        var current = ""
        var inCode = false
        var escaped = false

        for ch in trimmed {
            if escaped {
                current.append(ch)
                escaped = false
                continue
            }
            if ch == "\\" {
                current.append(ch)
                escaped = true
                continue
            }
            if ch == "`" {
                inCode.toggle()
                current.append(ch)
                continue
            }
            if ch == "|" && !inCode {
                cells.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            } else {
                current.append(ch)
            }
        }
        cells.append(current.trimmingCharacters(in: .whitespaces))
        return cells
    }

    private static func parseAlignment(_ cell: String) -> ColumnAlignment {
        let t = cell.trimmingCharacters(in: .whitespaces)
        let left = t.hasPrefix(":")
        let right = t.hasSuffix(":")
        switch (left, right) {
        case (true, true): return .center
        case (true, false): return .left
        case (false, true): return .right
        case (false, false): return .none
        }
    }

    private static func formatTable(_ rows: [String], spaceCJK: Bool, indent: String = "") -> ([String], Bool, Int) {
        guard rows.count >= 2 else { return (rows, false, 0) }
        var totalCJKFixes = 0
        var parsedRows: [[String]] = []
        for (i, row) in rows.enumerated() {
            var cells = splitTableCells(row)
            if i != 1 && spaceCJK {
                for c in 0..<cells.count {
                    let (spaced, fixes) = applyCJKSpacing(to: cells[c])
                    cells[c] = spaced
                    totalCJKFixes += fixes
                }
            }
            parsedRows.append(cells)
        }

        let colCount = parsedRows.map(\.count).max() ?? 0
        guard colCount > 0 else { return (rows, false, totalCJKFixes) }

        // Parse alignments from separator row (index 1)
        let sepRaw = parsedRows[1]
        var alignments: [ColumnAlignment] = []
        for col in 0..<colCount {
            let cell = col < sepRaw.count ? sepRaw[col] : "---"
            alignments.append(parseAlignment(cell))
        }

        // Compute visual widths per column (excluding separator row)
        var colWidths = Array(repeating: 3, count: colCount)
        for (rowIdx, cells) in parsedRows.enumerated() where rowIdx != 1 {
            for col in 0..<colCount {
                let text = col < cells.count ? cells[col] : ""
                colWidths[col] = max(colWidths[col], displayWidth(of: text))
            }
        }
        // Ensure minimum width for alignment colons
        for col in 0..<colCount {
            switch alignments[col] {
            case .center: colWidths[col] = max(colWidths[col], 3)
            case .left, .right: colWidths[col] = max(colWidths[col], 3)
            case .none: colWidths[col] = max(colWidths[col], 3)
            }
        }

        var formatted: [String] = []
        for (rowIdx, cells) in parsedRows.enumerated() {
            if rowIdx == 1 {
                let sepCells = (0..<colCount).map { col -> String in
                    let w = colWidths[col]
                    switch alignments[col] {
                    case .left:
                        return ":" + String(repeating: "-", count: max(2, w - 1))
                    case .right:
                        return String(repeating: "-", count: max(2, w - 1)) + ":"
                    case .center:
                        return ":" + String(repeating: "-", count: max(1, w - 2)) + ":"
                    case .none:
                        return String(repeating: "-", count: max(3, w))
                    }
                }
                formatted.append(indent + "| " + sepCells.joined(separator: " | ") + " |")
            } else {
                let rowCells = (0..<colCount).map { col -> String in
                    let text = col < cells.count ? cells[col] : ""
                    let w = displayWidth(of: text)
                    let pad = max(0, colWidths[col] - w)
                    switch alignments[col] {
                    case .right:
                        return String(repeating: " ", count: pad) + text
                    case .center:
                        let leftPad = pad / 2
                        let rightPad = pad - leftPad
                        return String(repeating: " ", count: leftPad) + text + String(repeating: " ", count: rightPad)
                    case .left, .none:
                        return text + String(repeating: " ", count: pad)
                    }
                }
                formatted.append(indent + "| " + rowCells.joined(separator: " | ") + " |")
            }
        }

        let changed = (formatted != rows)
        return (formatted, changed, totalCJKFixes)
    }

    /// Computes terminal/monospace display width (CJK & fullwidth = 2, ASCII = 1).
    public static func displayWidth(of text: String) -> Int {
        var width = 0
        for scalar in text.unicodeScalars {
            let v = scalar.value
            if isWideScalar(v) {
                width += 2
            } else if scalar.properties.generalCategory == .nonspacingMark ||
                      scalar.properties.generalCategory == .enclosingMark ||
                      scalar.properties.generalCategory == .format {
                width += 0
            } else {
                width += 1
            }
        }
        return width
    }

    private static func isWideScalar(_ v: UInt32) -> Bool {
        (v >= 0x1100 && v <= 0x115F) ||
        (v >= 0x2E80 && v <= 0x303E) ||
        (v >= 0x3041 && v <= 0x33FF) ||
        (v >= 0x3400 && v <= 0x4DBF) ||
        (v >= 0x4E00 && v <= 0x9FFF) ||
        (v >= 0xA000 && v <= 0xA4CF) ||
        (v >= 0xAC00 && v <= 0xD7A3) ||
        (v >= 0xF900 && v <= 0xFAFF) ||
        (v >= 0xFE10 && v <= 0xFE19) ||
        (v >= 0xFE30 && v <= 0xFE6F) ||
        (v >= 0xFF01 && v <= 0xFF60) ||
        (v >= 0xFFE0 && v <= 0xFFE6) ||
        (v >= 0x1F300 && v <= 0x1FAFF) ||
        (v >= 0x20000 && v <= 0x2FFFD)
    }

    // MARK: - CJK / Latin Spacing (Safe Inline Protection)

    private static let protectedInlineRegex = try! NSRegularExpression(
        pattern: #"(?:(`+)[^`\n]+?\1|\$[^$\n]+?\$|\]\([^)\n]+\)|<[^>\n]+>|https?://\S+)"#
    )

    public static func applyCJKSpacing(to line: String) -> (String, Int) {
        let ns = line as NSString
        guard ns.length >= 2 else { return (line, 0) }
        let matches = protectedInlineRegex.matches(in: line, range: NSRange(location: 0, length: ns.length))

        var result = ""
        var fixes = 0
        var cursor = 0

        for match in matches {
            if match.range.location > cursor {
                let plain = ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
                let (spaced, count) = insertSpacesBetweenCJKAndLatin(plain)
                result.append(spaced)
                fixes += count
            }
            result.append(ns.substring(with: match.range))
            cursor = NSMaxRange(match.range)
        }

        if cursor < ns.length {
            let tail = ns.substring(from: cursor)
            let (spaced, count) = insertSpacesBetweenCJKAndLatin(tail)
            result.append(spaced)
            fixes += count
        }

        return (result, fixes)
    }

    private static func insertSpacesBetweenCJKAndLatin(_ segment: String) -> (String, Int) {
        let scalars = Array(segment.unicodeScalars)
        guard scalars.count >= 2 else { return (segment, 0) }

        var out = String.UnicodeScalarView()
        out.reserveCapacity(scalars.count + 8)
        var fixes = 0

        for i in 0..<scalars.count {
            let cur = scalars[i]
            out.append(cur)
            if i + 1 < scalars.count {
                let next = scalars[i + 1]
                if (isCJKUnified(cur) && isHalfWidthAlphaNum(next)) ||
                   (isHalfWidthAlphaNum(cur) && isCJKUnified(next)) {
                    out.append(" ")
                    fixes += 1
                }
            }
        }
        return (String(out), fixes)
    }

    private static func isCJKUnified(_ scalar: UnicodeScalar) -> Bool {
        let v = scalar.value
        return (v >= 0x4E00 && v <= 0x9FFF) || (v >= 0x3400 && v <= 0x4DBF)
    }

    private static func isHalfWidthAlphaNum(_ scalar: UnicodeScalar) -> Bool {
        let v = scalar.value
        return (v >= 0x30 && v <= 0x39) || (v >= 0x41 && v <= 0x5A) || (v >= 0x61 && v <= 0x7A)
    }
}
