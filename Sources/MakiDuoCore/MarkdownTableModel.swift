import Foundation

public enum TableColumnAlignment: String, CaseIterable, Codable, Equatable, Sendable {
    case left
    case center
    case right

    public var displayName: String {
        switch self {
        case .left: return L10n.tr("table.align.left")
        case .center: return L10n.tr("table.align.center")
        case .right: return L10n.tr("table.align.right")
        }
    }

    public var separatorToken: String {
        switch self {
        case .left: return "---"
        case .center: return ":---:"
        case .right: return "---:"
        }
    }
}

public struct MarkdownTable: Equatable, Sendable {
    public var headers: [String]
    public var alignments: [TableColumnAlignment]
    public var rows: [[String]]

    public init(
        headers: [String],
        alignments: [TableColumnAlignment]? = nil,
        rows: [[String]]
    ) {
        let colCount = max(1, max(headers.count, rows.map(\.count).max() ?? 0))
        self.headers = Self.padRow(headers, to: colCount, defaultPrefix: L10n.tr("table.column_prefix"))
        if let alignments {
            var a = Array(alignments.prefix(colCount))
            while a.count < colCount { a.append(.left) }
            self.alignments = a
        } else {
            self.alignments = Array(repeating: .left, count: colCount)
        }
        self.rows = rows.map { Self.padRow($0, to: colCount) }
    }

    public static func blank(columns: Int = 3, rows: Int = 3) -> MarkdownTable {
        let c = max(1, min(20, columns))
        let r = max(1, min(100, rows))
        let headers = (1...c).map { L10n.tr("table.column_numbered", $0) }
        let body = (0..<r).map { _ in Array(repeating: "", count: c) }
        return MarkdownTable(headers: headers, alignments: Array(repeating: .left, count: c), rows: body)
    }

    public var columnCount: Int { headers.count }
    public var rowCount: Int { rows.count }

    public mutating func addRow(at index: Int? = nil) {
        let newRow = Array(repeating: "", count: columnCount)
        if let index, index >= 0, index <= rows.count {
            rows.insert(newRow, at: index)
        } else {
            rows.append(newRow)
        }
    }

    public mutating func removeRow(at index: Int) {
        guard rows.count > 1, index >= 0, index < rows.count else { return }
        rows.remove(at: index)
    }

    public mutating func moveRow(from sourceIndex: Int, to destinationIndex: Int) {
        guard sourceIndex != destinationIndex,
              sourceIndex >= 0, sourceIndex < rows.count,
              destinationIndex >= 0, destinationIndex < rows.count else { return }
        let row = rows.remove(at: sourceIndex)
        rows.insert(row, at: destinationIndex)
    }

    public mutating func addColumn(at index: Int? = nil) {
        let insertIdx = min(max(0, index ?? columnCount), columnCount)
        headers.insert(L10n.tr("table.column_numbered", columnCount + 1), at: insertIdx)
        alignments.insert(.left, at: insertIdx)
        for i in rows.indices {
            rows[i].insert("", at: insertIdx)
        }
    }

    public mutating func removeColumn(at index: Int) {
        guard columnCount > 1, index >= 0, index < columnCount else { return }
        headers.remove(at: index)
        alignments.remove(at: index)
        for i in rows.indices {
            if index < rows[i].count {
                rows[i].remove(at: index)
            }
        }
    }

    public mutating func setAlignment(_ alignment: TableColumnAlignment, forColumn index: Int) {
        guard index >= 0, index < alignments.count else { return }
        alignments[index] = alignment
    }

    private static func padRow(_ row: [String], to count: Int, defaultPrefix: String? = nil) -> [String] {
        var copy = Array(row.prefix(count))
        while copy.count < count {
            if let prefix = defaultPrefix {
                copy.append("\(prefix) \(copy.count + 1)")
            } else {
                copy.append("")
            }
        }
        return copy
    }
}

public struct LocatedMarkdownTable: Equatable, Sendable {
    public let table: MarkdownTable
    public let utf16Range: NSRange
    public let startLine: Int // 1-based inclusive
    public let endLine: Int   // 1-based inclusive

    public init(table: MarkdownTable, utf16Range: NSRange, startLine: Int, endLine: Int) {
        self.table = table
        self.utf16Range = utf16Range
        self.startLine = startLine
        self.endLine = endLine
    }
}

public enum MarkdownTableEngine {
    private static let separatorRegex = try! NSRegularExpression(
        pattern: #"^\s*\|?(?:\s*:?-{1,}:?\s*\|)+\s*:?-{1,}:?\s*\|?\s*$|^\s*\|(?:\s*:?-{1,}:?\s*\|)+\s*$"#
    )

    /// Locates the GFM table surrounding `utf16Location`, if any.
    public static func locateTable(in text: String, atUTF16Location utf16Location: Int) -> LocatedMarkdownTable? {
        let lines = splitLinesWithRanges(text)
        guard !lines.isEmpty else { return nil }
        let clamped = max(0, min(utf16Location, (text as NSString).length))

        var cursorLineIndex = lines.count - 1
        for (idx, info) in lines.enumerated() {
            if clamped >= info.range.location && clamped <= NSMaxRange(info.fullLineRange) {
                cursorLineIndex = idx
                break
            }
        }

        for block in allTableBlocks(in: lines) {
            if cursorLineIndex >= block.startIndex && cursorLineIndex <= block.endIndex {
                return buildLocatedTable(from: lines, startIndex: block.startIndex, endIndex: block.endIndex)
            }
        }
        return nil
    }

    /// Locates the GFM table corresponding to 1-based line bounds from preview (`data-line-start` / `data-line-end`).
    public static func locateTable(in text: String, startLine: Int, endLine: Int) -> LocatedMarkdownTable? {
        let lines = splitLinesWithRanges(text)
        guard !lines.isEmpty else { return nil }
        let targetStart = max(0, startLine - 1)
        let targetEnd = max(targetStart, min(lines.count - 1, endLine - 1))

        let blocks = allTableBlocks(in: lines)
        // Prefer exact start match, then overlapping block
        if let exact = blocks.first(where: { $0.startIndex == targetStart }) {
            return buildLocatedTable(from: lines, startIndex: exact.startIndex, endIndex: exact.endIndex)
        }
        if let overlap = blocks.first(where: { $0.startIndex <= targetEnd && $0.endIndex >= targetStart }) {
            return buildLocatedTable(from: lines, startIndex: overlap.startIndex, endIndex: overlap.endIndex)
        }
        return nil
    }

    /// Parses raw GFM table lines into a `MarkdownTable`.
    public static func parse(lines: [String]) -> MarkdownTable? {
        guard lines.count >= 2 else { return nil }
        guard isPotentialTableRow(lines[0]), isSeparatorLine(lines[1]) else { return nil }

        let headerCells = splitCells(lines[0])
        let sepCells = splitCells(lines[1])
        let colCount = max(1, max(headerCells.count, sepCells.count))

        var alignments: [TableColumnAlignment] = []
        for idx in 0..<colCount {
            let token = idx < sepCells.count ? sepCells[idx].trimmingCharacters(in: .whitespaces) : "---"
            let startsColon = token.hasPrefix(":")
            let endsColon = token.hasSuffix(":")
            if startsColon && endsColon {
                alignments.append(.center)
            } else if endsColon {
                alignments.append(.right)
            } else {
                alignments.append(.left)
            }
        }

        var bodyRows: [[String]] = []
        for rowLine in lines.dropFirst(2) {
            bodyRows.append(splitCells(rowLine))
        }
        if bodyRows.isEmpty {
            bodyRows.append(Array(repeating: "", count: colCount))
        }

        return MarkdownTable(headers: headerCells, alignments: alignments, rows: bodyRows)
    }

    /// Serializes a `MarkdownTable` into clean, CJK-display-width-aligned GFM Markdown.
    public static func serialize(_ table: MarkdownTable, alignColumns: Bool = true) -> String {
        let colCount = max(1, table.columnCount)
        let escapedHeaders = table.headers.map { escapeCell($0) }
        let escapedRows = table.rows.map { row in
            (0..<colCount).map { idx in
                escapeCell(idx < row.count ? row[idx] : "")
            }
        }

        var colWidths = Array(repeating: 3, count: colCount)
        if alignColumns {
            for c in 0..<colCount {
                colWidths[c] = max(colWidths[c], displayWidth(escapedHeaders[c]))
                for r in escapedRows {
                    colWidths[c] = max(colWidths[c], displayWidth(r[c]))
                }
            }
        }

        func formatRow(_ cells: [String]) -> String {
            let padded = (0..<colCount).map { c -> String in
                let text = cells[c]
                guard alignColumns else { return text }
                let pad = max(0, colWidths[c] - displayWidth(text))
                switch table.alignments[c] {
                case .left:
                    return text + String(repeating: " ", count: pad)
                case .right:
                    return String(repeating: " ", count: pad) + text
                case .center:
                    let leftPad = pad / 2
                    let rightPad = pad - leftPad
                    return String(repeating: " ", count: leftPad) + text + String(repeating: " ", count: rightPad)
                }
            }
            return "| " + padded.joined(separator: " | ") + " |"
        }

        let sepCells = (0..<colCount).map { c -> String in
            let w = max(3, colWidths[c])
            switch table.alignments[c] {
            case .left:
                return String(repeating: "-", count: w)
            case .right:
                return String(repeating: "-", count: max(2, w - 1)) + ":"
            case .center:
                return ":" + String(repeating: "-", count: max(1, w - 2)) + ":"
            }
        }
        let sepLine = "| " + sepCells.joined(separator: " | ") + " |"

        var out: [String] = [formatRow(escapedHeaders), sepLine]
        for row in escapedRows {
            out.append(formatRow(row))
        }
        return out.joined(separator: "\n")
    }

    /// Parses tab-separated (Excel / Numbers) or comma-separated text into a `MarkdownTable`.
    public static func parseDelimitedText(_ raw: String) -> MarkdownTable? {
        let normalized = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { return nil }

        let rawLines = normalized.components(separatedBy: "\n").filter {
            !$0.trimmingCharacters(in: .whitespaces).isEmpty
        }
        guard !rawLines.isEmpty else { return nil }

        let useTab = rawLines.contains(where: { $0.contains("\t") })
        let parsedRows: [[String]] = rawLines.map { line in
            if useTab {
                return line.components(separatedBy: "\t").map { $0.trimmingCharacters(in: .whitespaces) }
            } else {
                return parseCSVLine(line)
            }
        }

        let maxCols = parsedRows.map(\.count).max() ?? 0
        guard maxCols >= 2 || parsedRows.count >= 2 else { return nil }

        let headers = parsedRows[0]
        let body = parsedRows.count > 1
            ? Array(parsedRows.dropFirst())
            : [Array(repeating: "", count: max(1, headers.count))]
        return MarkdownTable(headers: headers, rows: body)
    }

    /// Source editor Tab / Shift+Tab navigation across GFM table cells.
    /// Pressing Tab on the last cell appends a new empty row and focuses its first cell.
    public static func navigateCell(
        in text: String,
        selectedRange: NSRange,
        backward: Bool
    ) -> TextReplacement? {
        guard let located = locateTable(in: text, atUTF16Location: selectedRange.location) else {
            return nil
        }

        let ns = text as NSString
        let tableText = ns.substring(with: located.utf16Range)
        let rawLines = tableText.components(separatedBy: "\n")
        guard rawLines.count >= 2 else { return nil }

        // Collect UTF-16 ranges of every editable cell (header row 0 + body rows 2..end)
        var cellRanges: [NSRange] = []
        var lineOffset = located.utf16Range.location

        for (lineIdx, line) in rawLines.enumerated() {
            let lineLen = (line as NSString).length
            if lineIdx != 1 { // skip separator line
                let spans = cellUTF16Ranges(in: line, lineBaseOffset: lineOffset)
                cellRanges.append(contentsOf: spans)
            }
            lineOffset += lineLen + 1 // +1 for "\n"
        }

        guard !cellRanges.isEmpty else { return nil }

        let cursor = selectedRange.location
        var currentIndex: Int?
        for (idx, r) in cellRanges.enumerated() {
            if cursor >= r.location && cursor <= NSMaxRange(r) {
                currentIndex = idx
                break
            }
        }
        if currentIndex == nil {
            // Find closest preceding cell
            currentIndex = cellRanges.lastIndex(where: { $0.location <= cursor }) ?? 0
        }

        guard let cur = currentIndex else { return nil }

        if backward {
            let prev = max(0, cur - 1)
            let target = trimmedInnerCellRange(in: ns, cellRange: cellRanges[prev])
            return TextReplacement(
                replaceRange: NSRange(location: target.location, length: 0),
                replacementText: "",
                newSelectedRange: target
            )
        } else {
            if cur + 1 < cellRanges.count {
                let target = trimmedInnerCellRange(in: ns, cellRange: cellRanges[cur + 1])
                return TextReplacement(
                    replaceRange: NSRange(location: target.location, length: 0),
                    replacementText: "",
                    newSelectedRange: target
                )
            } else {
                // Append a new row at the end of the table and focus its first cell
                var updatedTable = located.table
                updatedTable.addRow()
                let serialized = serialize(updatedTable, alignColumns: true)
                let newLines = serialized.components(separatedBy: "\n")
                let lastLineOffset = located.utf16Range.location + (newLines.dropLast().joined(separator: "\n") as NSString).length + 1
                let firstCellCursor = lastLineOffset + 2 // right after "| "
                return TextReplacement(
                    replaceRange: located.utf16Range,
                    replacementText: serialized,
                    newSelectedRange: NSRange(location: firstCellCursor, length: 0)
                )
            }
        }
    }

    /// Inserts a new blank row immediately below the current row inside a source GFM table (`⌘↩`).
    public static func insertRowBelow(in text: String, selectedRange: NSRange) -> TextReplacement? {
        guard let located = locateTable(in: text, atUTF16Location: selectedRange.location) else {
            return nil
        }

        let currentLine = MarkdownAnalyzer.lineAndColumn(in: text, utf16Location: selectedRange.location).line
        let relativeLine = currentLine - located.startLine // 0=header, 1=sep, 2+=body
        let insertRowIndex: Int
        if relativeLine <= 1 {
            insertRowIndex = 0
        } else {
            insertRowIndex = min(located.table.rows.count, (relativeLine - 2) + 1)
        }

        var updated = located.table
        updated.addRow(at: insertRowIndex)
        let serialized = serialize(updated, alignColumns: true)
        let newLines = serialized.components(separatedBy: "\n")
        let targetLineIdx = 2 + insertRowIndex
        let prefixLen = (newLines.prefix(targetLineIdx).joined(separator: "\n") as NSString).length
        let newLineStart = located.utf16Range.location + prefixLen + 1
        return TextReplacement(
            replaceRange: located.utf16Range,
            replacementText: serialized,
            newSelectedRange: NSRange(location: newLineStart + 2, length: 0)
        )
    }

    // MARK: - Internal Parsing Helpers

    private struct LineInfo {
        let text: String
        let range: NSRange         // excluding trailing \n
        let fullLineRange: NSRange // including trailing \n
    }

    private struct TableBlockSpan {
        let startIndex: Int
        let endIndex: Int
    }

    private static func splitLinesWithRanges(_ text: String) -> [LineInfo] {
        let ns = text as NSString
        var result: [LineInfo] = []
        var offset = 0
        while offset < ns.length {
            let full = ns.lineRange(for: NSRange(location: offset, length: 0))
            var contentLen = full.length
            while contentLen > 0 {
                let c = ns.character(at: full.location + contentLen - 1)
                if c == 10 || c == 13 { contentLen -= 1 } else { break }
            }
            let contentRange = NSRange(location: full.location, length: contentLen)
            result.append(LineInfo(
                text: ns.substring(with: contentRange),
                range: contentRange,
                fullLineRange: full
            ))
            offset = NSMaxRange(full)
        }
        return result
    }

    private static func allTableBlocks(in lines: [LineInfo]) -> [TableBlockSpan] {
        var blocks: [TableBlockSpan] = []
        var inCodeFence = false
        var fenceChar: Character = "`"
        var fenceLen = 0
        var i = 0

        while i < lines.count {
            let line = lines[i].text
            if let (ch, count, info) = parseFence(line) {
                if !inCodeFence {
                    inCodeFence = true
                    fenceChar = ch
                    fenceLen = count
                    i += 1
                    continue
                } else if ch == fenceChar && count >= fenceLen && info.isEmpty {
                    inCodeFence = false
                    i += 1
                    continue
                }
            }
            if inCodeFence {
                i += 1
                continue
            }

            if i + 1 < lines.count,
               isPotentialTableRow(line),
               isSeparatorLine(lines[i + 1].text) {
                var endIdx = i + 1
                var j = i + 2
                while j < lines.count {
                    let cand = lines[j].text
                    if cand.trimmingCharacters(in: .whitespaces).isEmpty ||
                       !cand.contains("|") ||
                       parseFence(cand) != nil {
                        break
                    }
                    endIdx = j
                    j += 1
                }
                blocks.append(TableBlockSpan(startIndex: i, endIndex: endIdx))
                i = endIdx + 1
                continue
            }
            i += 1
        }
        return blocks
    }

    private static func buildLocatedTable(
        from lines: [LineInfo],
        startIndex: Int,
        endIndex: Int
    ) -> LocatedMarkdownTable? {
        let slice = (startIndex...endIndex).map { lines[$0].text }
        guard let table = parse(lines: slice) else { return nil }
        let startLoc = lines[startIndex].range.location
        let endLoc = NSMaxRange(lines[endIndex].range)
        return LocatedMarkdownTable(
            table: table,
            utf16Range: NSRange(location: startLoc, length: max(0, endLoc - startLoc)),
            startLine: startIndex + 1,
            endLine: endIndex + 1
        )
    }

    private static func parseFence(_ line: String) -> (Character, Int, String)? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard let first = trimmed.first, first == "`" || first == "~" else { return nil }
        var count = 0
        for ch in trimmed {
            if ch == first { count += 1 } else { break }
        }
        guard count >= 3 else { return nil }
        let info = String(trimmed.dropFirst(count)).trimmingCharacters(in: .whitespaces)
        return (first, count, info)
    }

    private static func isPotentialTableRow(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, trimmed.contains("|") else { return false }
        return !trimmed.hasPrefix(">") && !trimmed.hasPrefix("#")
    }

    private static func isSeparatorLine(_ line: String) -> Bool {
        let ns = line as NSString
        return separatorRegex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) != nil
    }

    private static func splitCells(_ line: String) -> [String] {
        var s = line.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("|") { s.removeFirst() }
        if s.hasSuffix("|") && !s.hasSuffix("\\|") { s.removeLast() }

        var cells: [String] = []
        var current = ""
        var escaping = false
        for ch in s {
            if escaping {
                if ch == "|" {
                    current.append("|")
                } else {
                    current.append("\\")
                    current.append(ch)
                }
                escaping = false
            } else if ch == "\\" {
                escaping = true
            } else if ch == "|" {
                cells.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            } else {
                current.append(ch)
            }
        }
        if escaping { current.append("\\") }
        cells.append(current.trimmingCharacters(in: .whitespaces))
        return cells
    }

    private static func cellUTF16Ranges(in line: String, lineBaseOffset: Int) -> [NSRange] {
        let ns = line as NSString
        var pipePositions: [Int] = []
        var idx = 0
        while idx < ns.length {
            let ch = ns.character(at: idx)
            if ch == 92 { // backslash
                idx += 2
                continue
            }
            if ch == 124 { // '|'
                pipePositions.append(idx)
            }
            idx += 1
        }

        guard pipePositions.count >= 2 else { return [] }
        var ranges: [NSRange] = []
        for p in 0..<(pipePositions.count - 1) {
            let start = pipePositions[p] + 1
            let end = pipePositions[p + 1]
            ranges.append(NSRange(location: lineBaseOffset + start, length: max(0, end - start)))
        }
        return ranges
    }

    private static func trimmedInnerCellRange(in ns: NSString, cellRange: NSRange) -> NSRange {
        guard cellRange.length > 0 else { return cellRange }
        var start = cellRange.location
        var end = NSMaxRange(cellRange)
        while start < end && ns.character(at: start) == 32 { start += 1 }
        while end > start && ns.character(at: end - 1) == 32 { end -= 1 }
        if start == end {
            // Empty cell: put cursor after the single leading space if available
            let pos = min(cellRange.location + 1, NSMaxRange(cellRange))
            return NSRange(location: pos, length: 0)
        }
        return NSRange(location: start, length: end - start)
    }

    private static func escapeCell(_ raw: String) -> String {
        raw
            .replacingOccurrences(of: "\r\n", with: "<br>")
            .replacingOccurrences(of: "\n", with: "<br>")
            .trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: "|", with: "\\|")
    }

    private static func parseCSVLine(_ line: String) -> [String] {
        var result: [String] = []
        var current = ""
        var inQuotes = false
        let chars = Array(line)
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if inQuotes {
                if ch == "\"" {
                    if i + 1 < chars.count && chars[i + 1] == "\"" {
                        current.append("\"")
                        i += 2
                        continue
                    } else {
                        inQuotes = false
                    }
                } else {
                    current.append(ch)
                }
            } else {
                if ch == "\"" {
                    inQuotes = true
                } else if ch == "," {
                    result.append(current.trimmingCharacters(in: .whitespaces))
                    current = ""
                } else {
                    current.append(ch)
                }
            }
            i += 1
        }
        result.append(current.trimmingCharacters(in: .whitespaces))
        return result
    }

    /// Computes terminal/monospace visual display width (CJK wide characters count as 2).
    private static func displayWidth(_ text: String) -> Int {
        var w = 0
        for scalar in text.unicodeScalars {
            let v = scalar.value
            if (0x1100...0x115F).contains(v) ||
               (0x2E80...0x9FFF).contains(v) ||
               (0xAC00...0xD7A3).contains(v) ||
               (0xF900...0xFAFF).contains(v) ||
               (0xFE10...0xFE6F).contains(v) ||
               (0xFF00...0xFF60).contains(v) ||
               (0xFFE0...0xFFE6).contains(v) ||
               (0x1F300...0x1FAFF).contains(v) {
                w += 2
            } else {
                w += 1
            }
        }
        return w
    }
}
