import Foundation

// MARK: - AST Code & Diagram Placeholder Vault (Guarantees 0% Code Corruption on Re-layout / Polish / Translate)

public struct AIMarkdownVault: Sendable {
    public struct LockedEntry: Equatable, Sendable {
        public let placeholder: String
        public let originalContent: String
        public let language: String
        public let isDiagram: Bool
    }

    public let maskedMarkdown: String
    public let entries: [LockedEntry]

    private static let diagramLangs: Set<String> = [
        "mermaid", "dot", "graphviz", "nomnoml", "markmap", "plantuml", "puml"
    ]

    /// Replaces fenced code blocks (and optionally diagram blocks) with compact placeholders
    /// so AI re-layout/polish/translate cannot corrupt source code and uses far fewer tokens.
    public static func lockFencedBlocks(
        in markdown: String,
        lockDiagrams: Bool = true
    ) -> AIMarkdownVault {
        let analysis = MarkdownAnalyzer.analyze(markdown)
        let ns = markdown as NSString

        struct Candidate {
            let range: NSRange
            let lang: String
            let isDiagram: Bool
        }

        var candidates: [Candidate] = []
        for token in analysis.tokens {
            guard case let .fencedCodeBlock(language, _, fenceRanges) = token.kind,
                  fenceRanges.count == 2 else { continue }
            let lowerLang = language.lowercased()
            let isDiag = diagramLangs.contains(lowerLang)
            if isDiag && !lockDiagrams {
                continue
            }
            if token.range.location >= 0, NSMaxRange(token.range) <= ns.length {
                candidates.append(Candidate(range: token.range, lang: lowerLang, isDiagram: isDiag))
            }
        }

        guard !candidates.isEmpty else {
            return AIMarkdownVault(maskedMarkdown: markdown, entries: [])
        }

        candidates.sort { $0.range.location < $1.range.location }

        let result = NSMutableString()
        var entries: [LockedEntry] = []
        var cursor = 0

        for (idx, item) in candidates.enumerated() {
            if item.range.location < cursor { continue }
            if item.range.location > cursor {
                result.append(ns.substring(with: NSRange(location: cursor, length: item.range.location - cursor)))
            }
            let placeholder = String(format: "@@MAKI_LOCKED_BLOCK_%04d@@", idx + 1)
            let rawBlock = ns.substring(with: item.range)
            entries.append(LockedEntry(
                placeholder: placeholder,
                originalContent: rawBlock,
                language: item.lang,
                isDiagram: item.isDiagram
            ))
            result.append(placeholder)
            cursor = NSMaxRange(item.range)
        }

        if cursor < ns.length {
            result.append(ns.substring(with: NSRange(location: cursor, length: ns.length - cursor)))
        }

        return AIMarkdownVault(maskedMarkdown: result as String, entries: entries)
    }

    public struct RestoreResult: Equatable, Sendable {
        public let restoredMarkdown: String
        public let missingPlaceholders: [String]
    }

    /// Restores all locked code/diagram blocks into the AI's transformed Markdown.
    /// Tolerates accidental inline backtick or code-fence wrapping around a placeholder.
    public func restore(in transformedMarkdown: String) -> RestoreResult {
        guard !entries.isEmpty else {
            return RestoreResult(restoredMarkdown: transformedMarkdown, missingPlaceholders: [])
        }

        var working = transformedMarkdown
        var missing: [String] = []

        for entry in entries {
            let token = NSRegularExpression.escapedPattern(for: entry.placeholder)
            // Match optional accidental fenced wrapper or inline backticks around the placeholder
            let fencedPattern = "(?m)^[ \\t]*```[^\\n]*\\n[ \\t]*\(token)[ \\t]*\\n[ \\t]*```[ \\t]*$"
            let inlineBacktickPattern = "`+\(token)`+"

            if let fencedRegex = try? NSRegularExpression(pattern: fencedPattern),
               fencedRegex.firstMatch(in: working, range: NSRange(location: 0, length: (working as NSString).length)) != nil {
                working = replaceFirstLiteral(regex: fencedRegex, in: working, with: entry.originalContent)
            } else if let backtickRegex = try? NSRegularExpression(pattern: inlineBacktickPattern),
                      backtickRegex.firstMatch(in: working, range: NSRange(location: 0, length: (working as NSString).length)) != nil {
                working = replaceFirstLiteral(regex: backtickRegex, in: working, with: entry.originalContent)
            } else if let range = working.range(of: entry.placeholder) {
                working.replaceSubrange(range, with: entry.originalContent)
            } else {
                missing.append(entry.placeholder)
            }
        }

        return RestoreResult(restoredMarkdown: working, missingPlaceholders: missing)
    }

    private func replaceFirstLiteral(regex: NSRegularExpression, in text: String, with literal: String) -> String {
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else {
            return text
        }
        let mutable = NSMutableString(string: text)
        mutable.replaceCharacters(in: match.range, with: literal)
        return mutable as String
    }
}

// MARK: - Paragraph / Block Diff Hunk Engine (Per-Hunk Accept / Keep Original + Live Preview Reassembly)

public struct AIDiffHunk: Identifiable, Equatable, Sendable {
    public let id: Int
    public let originalStartLine: Int      // 1-based line in original slice/doc
    public let originalUTF16Range: NSRange // Range in original slice/doc for editor highlight & jump
    public let originalLines: [String]
    public let proposedLines: [String]
    public var isAccepted: Bool

    public init(
        id: Int,
        originalStartLine: Int,
        originalUTF16Range: NSRange,
        originalLines: [String],
        proposedLines: [String],
        isAccepted: Bool = true
    ) {
        self.id = id
        self.originalStartLine = originalStartLine
        self.originalUTF16Range = originalUTF16Range
        self.originalLines = originalLines
        self.proposedLines = proposedLines
        self.isAccepted = isAccepted
    }

    public var displayNumber: Int { id + 1 }

    public var originalEndLine: Int {
        max(originalStartLine, originalStartLine + max(0, originalLines.count - 1))
    }

    public var summaryLineRangeText: String {
        if originalLines.count <= 1 {
            return "L\(originalStartLine)"
        }
        return "L\(originalStartLine)–\(originalEndLine)"
    }
}

public enum AIDiffSegment: Equatable, Sendable {
    case unchanged([String])
    case hunk(AIDiffHunk)
}

public struct AIDiffPlan: Equatable, Sendable {
    public let originalText: String
    public var segments: [AIDiffSegment]
    public let usesCRLF: Bool
    public let originalHadTrailingNewline: Bool
    public let proposedHadTrailingNewline: Bool

    public var hunks: [AIDiffHunk] {
        segments.compactMap {
            if case .hunk(let h) = $0 { return h }
            return nil
        }
    }

    public var acceptedHunkCount: Int {
        hunks.filter(\.isAccepted).count
    }

    public var hasChanges: Bool {
        !hunks.isEmpty
    }

    public mutating func toggleHunk(id: Int) {
        for idx in segments.indices {
            if case var .hunk(h) = segments[idx], h.id == id {
                h.isAccepted.toggle()
                segments[idx] = .hunk(h)
                return
            }
        }
    }

    public mutating func setAllHunks(accepted: Bool) {
        for idx in segments.indices {
            if case var .hunk(h) = segments[idx] {
                h.isAccepted = accepted
                segments[idx] = .hunk(h)
            }
        }
    }

    /// Reconstructs the candidate text reflecting each hunk's current accept/reject toggle.
    public func assembleText() -> String {
        guard hasChanges else { return originalText }
        if acceptedHunkCount == 0 { return originalText }

        var outLines: [String] = []
        for seg in segments {
            switch seg {
            case .unchanged(let lines):
                outLines.append(contentsOf: lines)
            case .hunk(let h):
                outLines.append(contentsOf: h.isAccepted ? h.proposedLines : h.originalLines)
            }
        }

        let sep = usesCRLF ? "\r\n" : "\n"
        var joined = outLines.joined(separator: sep)
        let shouldHaveTrailing = (acceptedHunkCount == hunks.count)
            ? (originalHadTrailingNewline || proposedHadTrailingNewline)
            : originalHadTrailingNewline
        if shouldHaveTrailing && !joined.hasSuffix(sep) && !joined.isEmpty {
            joined += sep
        }
        return joined
    }
}

public enum AIDiffEngine {
    public static func buildDiffPlan(original: String, proposed: String) -> AIDiffPlan {
        let usesCRLF = original.contains("\r\n")
        let normOrig = original.replacingOccurrences(of: "\r\n", with: "\n")
        let normProp = proposed.replacingOccurrences(of: "\r\n", with: "\n")

        let origTrailing = normOrig.hasSuffix("\n")
        let propTrailing = normProp.hasSuffix("\n")

        if normOrig == normProp {
            let lines = splitLogicalLines(normOrig)
            return AIDiffPlan(
                originalText: original,
                segments: [.unchanged(lines)],
                usesCRLF: usesCRLF,
                originalHadTrailingNewline: origTrailing,
                proposedHadTrailingNewline: propTrailing
            )
        }

        let origLines = splitLogicalLines(normOrig)
        let propLines = splitLogicalLines(normProp)
        let lineOffsets = computeLineUTF16Ranges(in: original, lineCount: origLines.count)

        let rawOps = computeLineDiffOps(oldLines: origLines, newLines: propLines)
        let coalesced = coalesceDiffOps(rawOps)

        var segments: [AIDiffSegment] = []
        var hunkSeq = 0
        var origCursor = 0

        for block in coalesced {
            switch block {
            case .same(let lines):
                if !lines.isEmpty {
                    segments.append(.unchanged(lines))
                    origCursor += lines.count
                }
            case .changed(let oldSlice, let newSlice):
                let startLine = origCursor + 1
                let utf16Range = utf16Span(
                    lineRanges: lineOffsets,
                    startIndex: origCursor,
                    count: oldSlice.count,
                    totalLength: (original as NSString).length
                )
                let hunk = AIDiffHunk(
                    id: hunkSeq,
                    originalStartLine: max(1, startLine),
                    originalUTF16Range: utf16Range,
                    originalLines: oldSlice,
                    proposedLines: newSlice,
                    isAccepted: true
                )
                hunkSeq += 1
                origCursor += oldSlice.count
                segments.append(.hunk(hunk))
            }
        }

        return AIDiffPlan(
            originalText: original,
            segments: segments,
            usesCRLF: usesCRLF,
            originalHadTrailingNewline: origTrailing,
            proposedHadTrailingNewline: propTrailing
        )
    }

    private enum RawBlock {
        case same([String])
        case changed([String], [String])
    }

    private static func splitLogicalLines(_ normalizedLF: String) -> [String] {
        guard !normalizedLF.isEmpty else { return [] }
        var body = normalizedLF
        if body.hasSuffix("\n") {
            body.removeLast()
        }
        if body.isEmpty { return [""] }
        return body.components(separatedBy: "\n")
    }

    private static func computeLineUTF16Ranges(in text: String, lineCount: Int) -> [NSRange] {
        guard lineCount > 0 else { return [] }
        let ns = text as NSString
        var ranges: [NSRange] = []
        ranges.reserveCapacity(lineCount)
        var offset = 0
        while offset < ns.length && ranges.count < lineCount {
            let r = ns.lineRange(for: NSRange(location: offset, length: 0))
            ranges.append(r)
            if r.length == 0 { break }
            offset = NSMaxRange(r)
        }
        while ranges.count < lineCount {
            ranges.append(NSRange(location: ns.length, length: 0))
        }
        return ranges
    }

    private static func utf16Span(lineRanges: [NSRange], startIndex: Int, count: Int, totalLength: Int) -> NSRange {
        guard !lineRanges.isEmpty else {
            return NSRange(location: 0, length: 0)
        }
        if count == 0 {
            if startIndex < lineRanges.count {
                return NSRange(location: lineRanges[startIndex].location, length: 0)
            }
            return NSRange(location: totalLength, length: 0)
        }
        let clampedStart = max(0, min(startIndex, lineRanges.count - 1))
        let clampedEnd = max(clampedStart, min(startIndex + count - 1, lineRanges.count - 1))
        let loc = lineRanges[clampedStart].location
        let end = NSMaxRange(lineRanges[clampedEnd])
        return NSRange(location: loc, length: max(0, end - loc))
    }

    private static func computeLineDiffOps(oldLines: [String], newLines: [String]) -> [RawBlock] {
        // 1. Trim identical prefix & suffix lines in O(N)
        var prefix = 0
        let minCount = min(oldLines.count, newLines.count)
        while prefix < minCount && oldLines[prefix] == newLines[prefix] {
            prefix += 1
        }

        var oldEnd = oldLines.count
        var newEnd = newLines.count
        while oldEnd > prefix && newEnd > prefix && oldLines[oldEnd - 1] == newLines[newEnd - 1] {
            oldEnd -= 1
            newEnd -= 1
        }

        var blocks: [RawBlock] = []
        if prefix > 0 {
            blocks.append(.same(Array(oldLines[0..<prefix])))
        }

        let midOld = Array(oldLines[prefix..<oldEnd])
        let midNew = Array(newLines[prefix..<newEnd])

        if !midOld.isEmpty || !midNew.isEmpty {
            blocks.append(contentsOf: diffMiddleWindow(midOld: midOld, midNew: midNew))
        }

        if oldEnd < oldLines.count {
            blocks.append(.same(Array(oldLines[oldEnd..<oldLines.count])))
        }
        return blocks
    }

    private static func diffMiddleWindow(midOld: [String], midNew: [String]) -> [RawBlock] {
        if midOld.isEmpty { return [.changed([], midNew)] }
        if midNew.isEmpty { return [.changed(midOld, [])] }

        let n = midOld.count
        let m = midNew.count

        // Fast integer-interned LCS DP for up to 1,600 x 1,600 lines
        if n * m <= 2_560_000 {
            var dict: [String: Int] = [:]
            var nextID = 1
            let oldIDs = midOld.map { line -> Int in
                if let id = dict[line] { return id }
                dict[line] = nextID
                defer { nextID += 1 }
                return nextID
            }
            let newIDs = midNew.map { line -> Int in
                if let id = dict[line] { return id }
                dict[line] = nextID
                defer { nextID += 1 }
                return nextID
            }

            let cols = m + 1
            var dp = [Int32](repeating: 0, count: (n + 1) * cols)
            for i in stride(from: n - 1, through: 0, by: -1) {
                let rowBase = i * cols
                let nextRowBase = (i + 1) * cols
                let oid = oldIDs[i]
                for j in stride(from: m - 1, through: 0, by: -1) {
                    if oid == newIDs[j] {
                        dp[rowBase + j] = dp[nextRowBase + j + 1] + 1
                    } else {
                        let a = dp[nextRowBase + j]
                        let b = dp[rowBase + j + 1]
                        dp[rowBase + j] = a >= b ? a : b
                    }
                }
            }

            var out: [RawBlock] = []
            var curSame: [String] = []
            var curOld: [String] = []
            var curNew: [String] = []

            func flushChanged() {
                if !curOld.isEmpty || !curNew.isEmpty {
                    out.append(.changed(curOld, curNew))
                    curOld.removeAll(keepingCapacity: true)
                    curNew.removeAll(keepingCapacity: true)
                }
            }
            func flushSame() {
                if !curSame.isEmpty {
                    out.append(.same(curSame))
                    curSame.removeAll(keepingCapacity: true)
                }
            }

            var i = 0
            var j = 0
            while i < n && j < m {
                if oldIDs[i] == newIDs[j] {
                    flushChanged()
                    curSame.append(midOld[i])
                    i += 1
                    j += 1
                } else if dp[(i + 1) * cols + j] >= dp[i * cols + j + 1] {
                    flushSame()
                    curOld.append(midOld[i])
                    i += 1
                } else {
                    flushSame()
                    curNew.append(midNew[j])
                    j += 1
                }
            }
            if i < n || j < m {
                flushSame()
                while i < n { curOld.append(midOld[i]); i += 1 }
                while j < m { curNew.append(midNew[j]); j += 1 }
            }
            flushChanged()
            flushSame()
            return out
        }

        // Fallback for giant >1600-line full rewrites: anchor on unique non-empty headings/lines
        var oldCounts: [String: (count: Int, idx: Int)] = [:]
        for (i, l) in midOld.enumerated() where !l.trimmingCharacters(in: .whitespaces).isEmpty {
            oldCounts[l] = ((oldCounts[l]?.count ?? 0) + 1, i)
        }
        var newCounts: [String: (count: Int, idx: Int)] = [:]
        for (j, l) in midNew.enumerated() where !l.trimmingCharacters(in: .whitespaces).isEmpty {
            newCounts[l] = ((newCounts[l]?.count ?? 0) + 1, j)
        }

        // Find monotonic unique anchors
        var anchors: [(oldIdx: Int, newIdx: Int)] = []
        var lastNew = -1
        for (i, l) in midOld.enumerated() {
            if let oc = oldCounts[l], oc.count == 1,
               let nc = newCounts[l], nc.count == 1,
               nc.idx > lastNew {
                anchors.append((i, nc.idx))
                lastNew = nc.idx
            }
        }

        guard !anchors.isEmpty else {
            return [.changed(midOld, midNew)]
        }

        var result: [RawBlock] = []
        var prevOld = 0
        var prevNew = 0
        for anchor in anchors {
            let subOld = Array(midOld[prevOld..<anchor.oldIdx])
            let subNew = Array(midNew[prevNew..<anchor.newIdx])
            if !subOld.isEmpty || !subNew.isEmpty {
                if subOld.count * subNew.count <= 2_560_000 {
                    result.append(contentsOf: diffMiddleWindow(midOld: subOld, midNew: subNew))
                } else {
                    result.append(.changed(subOld, subNew))
                }
            }
            result.append(.same([midOld[anchor.oldIdx]]))
            prevOld = anchor.oldIdx + 1
            prevNew = anchor.newIdx + 1
        }
        let tailOld = Array(midOld[prevOld..<n])
        let tailNew = Array(midNew[prevNew..<m])
        if !tailOld.isEmpty || !tailNew.isEmpty {
            result.append(.changed(tailOld, tailNew))
        }
        return result
    }

    /// Merges adjacent changed blocks that are separated only by a single blank line,
    /// producing clean paragraph-level hunks instead of fragmented micro-hunks.
    private static func coalesceDiffOps(_ raw: [RawBlock]) -> [RawBlock] {
        guard raw.count > 1 else { return raw }
        var merged: [RawBlock] = []

        var i = 0
        while i < raw.count {
            let cur = raw[i]
            switch cur {
            case .same(let lines):
                if case .same(let prevLines) = merged.last {
                    merged[merged.count - 1] = .same(prevLines + lines)
                } else {
                    merged.append(.same(lines))
                }
                i += 1

            case .changed(var oldAcc, var newAcc):
                i += 1
                while i < raw.count {
                    if case .changed(let nextOld, let nextNew) = raw[i] {
                        oldAcc.append(contentsOf: nextOld)
                        newAcc.append(contentsOf: nextNew)
                        i += 1
                    } else if i + 1 < raw.count,
                              case .same(let gapLines) = raw[i],
                              gapLines.count == 1,
                              gapLines[0].trimmingCharacters(in: .whitespaces).isEmpty,
                              case .changed(let nextOld, let nextNew) = raw[i + 1] {
                        oldAcc.append(contentsOf: gapLines)
                        oldAcc.append(contentsOf: nextOld)
                        newAcc.append(contentsOf: gapLines)
                        newAcc.append(contentsOf: nextNew)
                        i += 2
                    } else {
                        break
                    }
                }
                merged.append(.changed(oldAcc, newAcc))
            }
        }
        return merged
    }
}
