import Foundation

public struct OutlineItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let level: Int
    public let title: String
    public let slug: String
    public let lineNumber: Int      // 1-based line number
    public let range: NSRange       // UTF-16 range in NSTextStorage
    public let contentRange: NSRange

    public init(id: String, level: Int, title: String, slug: String, lineNumber: Int, range: NSRange, contentRange: NSRange) {
        self.id = id
        self.level = level
        self.title = title
        self.slug = slug
        self.lineNumber = lineNumber
        self.range = range
        self.contentRange = contentRange
    }
}

public enum SyntaxTokenKind: Equatable, Sendable {
    case heading(level: Int, markerRange: NSRange, titleRange: NSRange)
    case fencedCodeBlock(language: String, filePath: String?, fenceRanges: [NSRange])
    case blockquote(calloutType: String?)
    case listMarker
    case taskCheckbox(checked: Bool)
    case horizontalRule
    case bold(markerRanges: [NSRange], innerRange: NSRange)
    case italic(markerRanges: [NSRange], innerRange: NSRange)
    case strikethrough(markerRanges: [NSRange], innerRange: NSRange)
    case inlineCode
    case link(labelRange: NSRange, urlRange: NSRange, destination: String, isImage: Bool)
}

public struct SyntaxToken: Equatable, Sendable {
    public let kind: SyntaxTokenKind
    public let range: NSRange

    public init(kind: SyntaxTokenKind, range: NSRange) {
        self.kind = kind
        self.range = range
    }
}

public struct DocumentStatistics: Equatable, Sendable {
    public let wordCount: Int
    public let characterCount: Int
    public let lineCount: Int
    public let diagramCount: Int
    public let estimatedReadingMinutes: Int

    public init(wordCount: Int, characterCount: Int, lineCount: Int, diagramCount: Int, estimatedReadingMinutes: Int) {
        self.wordCount = wordCount
        self.characterCount = characterCount
        self.lineCount = lineCount
        self.diagramCount = diagramCount
        self.estimatedReadingMinutes = estimatedReadingMinutes
    }
}

public struct MarkdownAnalysis: Equatable, Sendable {
    public let outline: [OutlineItem]
    public let tokens: [SyntaxToken]
    public let paragraphRanges: [NSRange]
    public let statistics: DocumentStatistics

    public static let empty = MarkdownAnalysis(
        outline: [],
        tokens: [],
        paragraphRanges: [],
        statistics: DocumentStatistics(wordCount: 0, characterCount: 0, lineCount: 1, diagramCount: 0, estimatedReadingMinutes: 1)
    )
}

public enum MarkdownAnalyzer {
    private static let diagramLanguages: Set<String> = [
        "mermaid", "dot", "graphviz", "nomnoml", "markmap", "plantuml", "puml"
    ]

    // Precompiled inline regexes
    private static let inlineCodeRegex = try! NSRegularExpression(pattern: #"(`+)([^`\n]+?)\1"#)
    private static let linkOrImageRegex = try! NSRegularExpression(pattern: #"(!?)\[([^\]]*)\]\(([^)\n]+)\)"#)
    private static let boldRegex = try! NSRegularExpression(pattern: #"(\*\*|__)(?=\S)(.+?)(?<=\S)\1"#)
    private static let strikeRegex = try! NSRegularExpression(pattern: #"(~~)(?=\S)(.+?)(?<=\S)\1"#)
    private static let italicRegex = try! NSRegularExpression(pattern: #"(?<![\*_])(\*|_)(?=\S)([^\*_\n]+?)(?<=\S)\1(?![\*_])"#)
    private static let calloutHeaderRegex = try! NSRegularExpression(pattern: #"^\s*>\s*\[!(NOTE|TIP|IMPORTANT|WARNING|CAUTION)\]"#, options: [.caseInsensitive])
    private static let taskListRegex = try! NSRegularExpression(pattern: #"^(\s*(?:[-*+]|\d+\.)\s+\[([ xX])\])\s+"#)
    private static let bulletListRegex = try! NSRegularExpression(pattern: #"^(\s*(?:[-*+]|\d+\.))\s+"#)
    private static let hrRegex = try! NSRegularExpression(pattern: #"^\s*(?:-\s*-\s*-[- ]*|\*\s*\*\s*\*[* ]*|_\s*_\s*_[_ ]*)\s*$"#)

    public static func analyze(_ text: String) -> MarkdownAnalysis {
        let nsText = text as NSString
        let totalLength = nsText.length
        if totalLength == 0 {
            return .empty
        }

        var outline: [OutlineItem] = []
        var tokens: [SyntaxToken] = []
        var paragraphRanges: [NSRange] = []
        var slugCounts: [String: Int] = [:]

        var lineIndex = 0
        var offset = 0

        // Fence tracking state
        var inFence = false
        var fenceChar: Character = "`"
        var fenceLen: Int = 0
        var fenceStartOffset: Int = 0
        var fenceOpenLineRange: NSRange = NSRange(location: 0, length: 0)
        var fenceLang: String = ""
        var fenceFilePath: String? = nil
        var diagramCount = 0

        // Paragraph grouping state (blank-line separated blocks for Focus Mode)
        var currentParaStart: Int? = nil

        while offset <= totalLength {
            if offset == totalLength {
                if let pStart = currentParaStart, totalLength > pStart {
                    paragraphRanges.append(NSRange(location: pStart, length: totalLength - pStart))
                    currentParaStart = nil
                }
                break
            }

            lineIndex += 1
            let fullLineRange = nsText.lineRange(for: NSRange(location: offset, length: 0))
            var contentLength = fullLineRange.length
            while contentLength > 0 {
                let ch = nsText.character(at: fullLineRange.location + contentLength - 1)
                if ch == 10 || ch == 13 { // \n or \r
                    contentLength -= 1
                } else {
                    break
                }
            }
            let lineRange = NSRange(location: fullLineRange.location, length: contentLength)
            let lineStr = nsText.substring(with: lineRange)
            let trimmed = lineStr.trimmingCharacters(in: .whitespaces)

            // Paragraph tracking
            if trimmed.isEmpty && !inFence {
                if let pStart = currentParaStart, lineRange.location > pStart {
                    paragraphRanges.append(NSRange(location: pStart, length: lineRange.location - pStart))
                    currentParaStart = nil
                }
            } else if currentParaStart == nil {
                currentParaStart = lineRange.location
            }

            // 1. Check fenced code block open / close (``` or ~~~)
            if let (fChar, fCount, infoString) = parseFenceLine(lineStr) {
                if !inFence {
                    inFence = true
                    fenceChar = fChar
                    fenceLen = fCount
                    fenceStartOffset = lineRange.location
                    fenceOpenLineRange = lineRange
                    let (lang, fp) = parseCodeInfo(infoString)
                    fenceLang = lang
                    fenceFilePath = fp
                    if diagramLanguages.contains(lang.lowercased()) {
                        diagramCount += 1
                    }
                    offset = NSMaxRange(fullLineRange)
                    if fullLineRange.length == 0 { break }
                    continue
                } else if fChar == fenceChar && fCount >= fenceLen && infoString.trimmingCharacters(in: .whitespaces).isEmpty {
                    let blockRange = NSRange(location: fenceStartOffset, length: NSMaxRange(lineRange) - fenceStartOffset)
                    tokens.append(SyntaxToken(
                        kind: .fencedCodeBlock(
                            language: fenceLang,
                            filePath: fenceFilePath,
                            fenceRanges: [fenceOpenLineRange, lineRange]
                        ),
                        range: blockRange
                    ))
                    inFence = false
                    offset = NSMaxRange(fullLineRange)
                    if fullLineRange.length == 0 { break }
                    continue
                }
            }

            if inFence {
                offset = NSMaxRange(fullLineRange)
                if fullLineRange.length == 0 { break }
                continue
            }

            // 2. Outside code fence: ATX Headings (# ~ ######)
            if let heading = parseHeading(lineStr: lineStr, lineRange: lineRange, lineNumber: lineIndex, slugCounts: &slugCounts) {
                outline.append(heading.item)
                tokens.append(heading.token)
                parseInlineTokens(in: lineStr, baseOffset: lineRange.location, into: &tokens)
                offset = NSMaxRange(fullLineRange)
                if fullLineRange.length == 0 { break }
                continue
            }

            // 3. Horizontal rule
            if hrRegex.firstMatch(in: lineStr, range: NSRange(location: 0, length: (lineStr as NSString).length)) != nil {
                tokens.append(SyntaxToken(kind: .horizontalRule, range: lineRange))
                offset = NSMaxRange(fullLineRange)
                if fullLineRange.length == 0 { break }
                continue
            }

            // 4. Blockquote / GitHub Callouts
            if trimmed.hasPrefix(">") {
                let nsLine = lineStr as NSString
                var callout: String? = nil
                if let m = calloutHeaderRegex.firstMatch(in: lineStr, range: NSRange(location: 0, length: nsLine.length)),
                   m.numberOfRanges > 1 {
                    callout = nsLine.substring(with: m.range(at: 1)).uppercased()
                }
                tokens.append(SyntaxToken(kind: .blockquote(calloutType: callout), range: lineRange))
            }

            // 5. Task lists & normal lists
            let nsLine = lineStr as NSString
            let localFull = NSRange(location: 0, length: nsLine.length)
            if let tm = taskListRegex.firstMatch(in: lineStr, range: localFull) {
                let markerLocal = tm.range(at: 1)
                let stateStr = nsLine.substring(with: tm.range(at: 2))
                let isChecked = (stateStr == "x" || stateStr == "X")
                tokens.append(SyntaxToken(
                    kind: .taskCheckbox(checked: isChecked),
                    range: NSRange(location: lineRange.location + markerLocal.location, length: markerLocal.length)
                ))
            } else if let lm = bulletListRegex.firstMatch(in: lineStr, range: localFull) {
                let markerLocal = lm.range(at: 1)
                tokens.append(SyntaxToken(
                    kind: .listMarker,
                    range: NSRange(location: lineRange.location + markerLocal.location, length: markerLocal.length)
                ))
            }

            // 6. Inline tokens (code, links/images, bold, italic, strikethrough)
            parseInlineTokens(in: lineStr, baseOffset: lineRange.location, into: &tokens)

            offset = NSMaxRange(fullLineRange)
            if fullLineRange.length == 0 { break }
        }

        // Unclosed code fence at EOF
        if inFence {
            let blockRange = NSRange(location: fenceStartOffset, length: totalLength - fenceStartOffset)
            tokens.append(SyntaxToken(
                kind: .fencedCodeBlock(language: fenceLang, filePath: fenceFilePath, fenceRanges: [fenceOpenLineRange]),
                range: blockRange
            ))
        }

        let stats = computeStatistics(text: text, lineCount: max(1, lineIndex), diagramCount: diagramCount)
        return MarkdownAnalysis(outline: outline, tokens: tokens, paragraphRanges: paragraphRanges, statistics: stats)
    }

    /// Finds the active OutlineItem ID for a given UTF-16 cursor location
    public static func activeOutlineItemID(in outline: [OutlineItem], cursorLocation: Int) -> String? {
        var active: OutlineItem? = nil
        for item in outline {
            if item.range.location <= cursorLocation {
                active = item
            } else {
                break
            }
        }
        return active?.id
    }

    /// Finds the paragraph NSRange containing `cursorLocation` (used by Focus Mode)
    public static func activeParagraphRange(in paragraphRanges: [NSRange], cursorLocation: Int) -> NSRange? {
        for r in paragraphRanges {
            if cursorLocation >= r.location && cursorLocation <= NSMaxRange(r) {
                return r
            }
        }
        return nil
    }

    public struct FenceState: Equatable, Sendable {
        public let inFence: Bool
        public let fenceChar: Character
        public let fenceLength: Int

        public static let outside = FenceState(inFence: false, fenceChar: "`", fenceLength: 0)
    }

    public struct SliceTokenAnalysis: Equatable, Sendable {
        public let tokens: [SyntaxToken]
        public let codeFenceRanges: [NSRange]
        public let exitFenceState: FenceState
    }

    /// Tokenizes a subrange of `nsText` (whose start offset is guaranteed outside any code fence)
    /// and returns document-relative `SyntaxToken`s plus the exiting fence state.
    /// Used by the incremental syntax highlighter so single-paragraph edits highlight in <0.1ms.
    public static func analyzeSlice(_ nsText: NSString, range: NSRange) -> SliceTokenAnalysis {
        let totalLen = nsText.length
        let clampedLoc = max(0, min(range.location, totalLen))
        let clampedLen = max(0, min(range.length, totalLen - clampedLoc))
        let endOffset = clampedLoc + clampedLen
        if clampedLen == 0 {
            return SliceTokenAnalysis(tokens: [], codeFenceRanges: [], exitFenceState: .outside)
        }

        var tokens: [SyntaxToken] = []
        var codeFences: [NSRange] = []
        var dummySlugs: [String: Int] = [:]

        var inFence = false
        var fenceChar: Character = "`"
        var fenceLen = 0
        var fenceStartOffset = 0
        var fenceOpenLineRange = NSRange(location: 0, length: 0)
        var fenceLang = ""
        var fenceFilePath: String? = nil

        var offset = clampedLoc
        while offset < endOffset {
            let fullLineRange = nsText.lineRange(for: NSRange(location: offset, length: 0))
            let clippedEnd = min(NSMaxRange(fullLineRange), endOffset)
            var contentLength = max(0, clippedEnd - fullLineRange.location)
            while contentLength > 0 {
                let ch = nsText.character(at: fullLineRange.location + contentLength - 1)
                if ch == 10 || ch == 13 {
                    contentLength -= 1
                } else {
                    break
                }
            }
            let lineRange = NSRange(location: fullLineRange.location, length: contentLength)
            let lineStr = nsText.substring(with: lineRange)
            let trimmed = lineStr.trimmingCharacters(in: .whitespaces)

            if let (fChar, fCount, infoString) = parseFenceLine(lineStr) {
                if !inFence {
                    inFence = true
                    fenceChar = fChar
                    fenceLen = fCount
                    fenceStartOffset = lineRange.location
                    fenceOpenLineRange = lineRange
                    let (lang, fp) = parseCodeInfo(infoString)
                    fenceLang = lang
                    fenceFilePath = fp
                    offset = NSMaxRange(fullLineRange)
                    if fullLineRange.length == 0 { break }
                    continue
                } else if fChar == fenceChar && fCount >= fenceLen && infoString.trimmingCharacters(in: .whitespaces).isEmpty {
                    let blockRange = NSRange(location: fenceStartOffset, length: NSMaxRange(lineRange) - fenceStartOffset)
                    codeFences.append(blockRange)
                    tokens.append(SyntaxToken(
                        kind: .fencedCodeBlock(
                            language: fenceLang,
                            filePath: fenceFilePath,
                            fenceRanges: [fenceOpenLineRange, lineRange]
                        ),
                        range: blockRange
                    ))
                    inFence = false
                    offset = NSMaxRange(fullLineRange)
                    if fullLineRange.length == 0 { break }
                    continue
                }
            }

            if inFence {
                offset = NSMaxRange(fullLineRange)
                if fullLineRange.length == 0 { break }
                continue
            }

            if let heading = parseHeading(lineStr: lineStr, lineRange: lineRange, lineNumber: 1, slugCounts: &dummySlugs) {
                tokens.append(heading.token)
                parseInlineTokens(in: lineStr, baseOffset: lineRange.location, into: &tokens)
                offset = NSMaxRange(fullLineRange)
                if fullLineRange.length == 0 { break }
                continue
            }

            if hrRegex.firstMatch(in: lineStr, range: NSRange(location: 0, length: (lineStr as NSString).length)) != nil {
                tokens.append(SyntaxToken(kind: .horizontalRule, range: lineRange))
                offset = NSMaxRange(fullLineRange)
                if fullLineRange.length == 0 { break }
                continue
            }

            if trimmed.hasPrefix(">") {
                let nsLine = lineStr as NSString
                var callout: String? = nil
                if let m = calloutHeaderRegex.firstMatch(in: lineStr, range: NSRange(location: 0, length: nsLine.length)),
                   m.numberOfRanges > 1 {
                    callout = nsLine.substring(with: m.range(at: 1)).uppercased()
                }
                tokens.append(SyntaxToken(kind: .blockquote(calloutType: callout), range: lineRange))
            }

            let nsLine = lineStr as NSString
            let localFull = NSRange(location: 0, length: nsLine.length)
            if let tm = taskListRegex.firstMatch(in: lineStr, range: localFull) {
                let markerLocal = tm.range(at: 1)
                let stateStr = nsLine.substring(with: tm.range(at: 2))
                let isChecked = (stateStr == "x" || stateStr == "X")
                tokens.append(SyntaxToken(
                    kind: .taskCheckbox(checked: isChecked),
                    range: NSRange(location: lineRange.location + markerLocal.location, length: markerLocal.length)
                ))
            } else if let lm = bulletListRegex.firstMatch(in: lineStr, range: localFull) {
                let markerLocal = lm.range(at: 1)
                tokens.append(SyntaxToken(
                    kind: .listMarker,
                    range: NSRange(location: lineRange.location + markerLocal.location, length: markerLocal.length)
                ))
            }

            parseInlineTokens(in: lineStr, baseOffset: lineRange.location, into: &tokens)

            offset = NSMaxRange(fullLineRange)
            if fullLineRange.length == 0 { break }
        }

        if inFence {
            let blockRange = NSRange(location: fenceStartOffset, length: endOffset - fenceStartOffset)
            codeFences.append(blockRange)
            tokens.append(SyntaxToken(
                kind: .fencedCodeBlock(language: fenceLang, filePath: fenceFilePath, fenceRanges: [fenceOpenLineRange]),
                range: blockRange
            ))
        }

        let exitState = inFence
            ? FenceState(inFence: true, fenceChar: fenceChar, fenceLength: fenceLen)
            : .outside
        return SliceTokenAnalysis(tokens: tokens, codeFenceRanges: codeFences, exitFenceState: exitState)
    }

    /// Evaluates only the exiting fence state of a slice starting outside any fence.
    public static func evaluateFenceExitState(in nsText: NSString, range: NSRange) -> FenceState {
        let totalLen = nsText.length
        let clampedLoc = max(0, min(range.location, totalLen))
        let clampedLen = max(0, min(range.length, totalLen - clampedLoc))
        let endOffset = clampedLoc + clampedLen
        if clampedLen == 0 { return .outside }

        var inFence = false
        var fenceChar: Character = "`"
        var fenceLen = 0
        var offset = clampedLoc

        while offset < endOffset {
            let fullLineRange = nsText.lineRange(for: NSRange(location: offset, length: 0))
            let clippedEnd = min(NSMaxRange(fullLineRange), endOffset)
            var contentLength = max(0, clippedEnd - fullLineRange.location)
            while contentLength > 0 {
                let ch = nsText.character(at: fullLineRange.location + contentLength - 1)
                if ch == 10 || ch == 13 { contentLength -= 1 } else { break }
            }
            let lineStr = nsText.substring(with: NSRange(location: fullLineRange.location, length: contentLength))
            if let (fChar, fCount, infoString) = parseFenceLine(lineStr) {
                if !inFence {
                    inFence = true
                    fenceChar = fChar
                    fenceLen = fCount
                } else if fChar == fenceChar && fCount >= fenceLen && infoString.trimmingCharacters(in: .whitespaces).isEmpty {
                    inFence = false
                }
            }
            offset = NSMaxRange(fullLineRange)
            if fullLineRange.length == 0 { break }
        }

        return inFence ? FenceState(inFence: true, fenceChar: fenceChar, fenceLength: fenceLen) : .outside
    }

    /// Converts UTF-16 cursor location into 1-based (line, column) using fast chunked UTF-16 buffer scanning.
    public static func lineAndColumn(in text: String, utf16Location: Int) -> (line: Int, column: Int) {
        let ns = text as NSString
        let clamped = max(0, min(utf16Location, ns.length))
        if clamped == 0 {
            return (1, 1)
        }
        var line = 1
        var lineStart = 0
        let chunkSize = 4096
        withUnsafeTemporaryAllocation(of: UInt16.self, capacity: chunkSize) { buf in
            let ptr = buf.baseAddress!
            var cursor = 0
            while cursor < clamped {
                let count = min(chunkSize, clamped - cursor)
                ns.getCharacters(ptr, range: NSRange(location: cursor, length: count))
                for i in 0..<count where ptr[i] == 10 {
                    line += 1
                    lineStart = cursor + i + 1
                }
                cursor += count
            }
        }
        return (line, clamped - lineStart + 1)
    }

    public static func makeSlug(_ rawTitle: String, existingCounts: inout [String: Int]) -> String {
        let lowered = rawTitle.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        var cleaned = ""
        var prevHyphen = false
        for scalar in lowered.unicodeScalars {
            if CharacterSet.alphanumerics.contains(scalar) || (scalar.value >= 0x4E00 && scalar.value <= 0x9FFF) {
                cleaned.unicodeScalars.append(scalar)
                prevHyphen = false
            } else if CharacterSet.whitespaces.contains(scalar) || scalar == "-" || scalar == "_" {
                if !prevHyphen && !cleaned.isEmpty {
                    cleaned.append("-")
                    prevHyphen = true
                }
            }
        }
        if cleaned.hasSuffix("-") { cleaned.removeLast() }
        if cleaned.isEmpty { cleaned = "section" }
        let count = existingCounts[cleaned, default: 0]
        existingCounts[cleaned] = count + 1
        return count == 0 ? cleaned : "\(cleaned)-\(count)"
    }

    // MARK: - Private Helpers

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

    private static func parseCodeInfo(_ info: String) -> (language: String, filePath: String?) {
        guard !info.isEmpty else { return ("", nil) }
        let firstToken = info.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? info
        if let colon = firstToken.firstIndex(of: ":") {
            let lang = String(firstToken[..<colon])
            let path = String(firstToken[firstToken.index(after: colon)...])
            return (lang, path.isEmpty ? nil : path)
        }
        return (firstToken, nil)
    }

    private static func parseHeading(
        lineStr: String,
        lineRange: NSRange,
        lineNumber: Int,
        slugCounts: inout [String: Int]
    ) -> (item: OutlineItem, token: SyntaxToken)? {
        let ns = lineStr as NSString
        let len = ns.length
        guard len > 0 else { return nil }

        var pos = 0
        while pos < len && pos < 3 && ns.character(at: pos) == 32 { pos += 1 }
        let hashStart = pos
        var hashes = 0
        while pos < len && ns.character(at: pos) == 35 { // '#'
            hashes += 1
            pos += 1
        }
        guard (1...6).contains(hashes), pos < len, ns.character(at: pos) == 32 else {
            return nil
        }
        pos += 1 // consume mandatory space after '#'

        let markerRange = NSRange(location: lineRange.location + hashStart, length: pos - hashStart)
        let titleRange = NSRange(location: lineRange.location + pos, length: len - pos)
        var rawTitle = ns.substring(from: pos).trimmingCharacters(in: .whitespaces)
        // Strip optional trailing ATX hashes ` ##`
        if let trailingRange = rawTitle.range(of: #"\s+#+\s*$"#, options: .regularExpression) {
            rawTitle.removeSubrange(trailingRange)
        }
        guard !rawTitle.isEmpty else { return nil }

        let slug = makeSlug(rawTitle, existingCounts: &slugCounts)
        let item = OutlineItem(
            id: "\(lineNumber)-\(slug)",
            level: hashes,
            title: rawTitle,
            slug: slug,
            lineNumber: lineNumber,
            range: lineRange,
            contentRange: titleRange
        )
        let token = SyntaxToken(
            kind: .heading(level: hashes, markerRange: markerRange, titleRange: titleRange),
            range: lineRange
        )
        return (item, token)
    }

    private static func parseInlineTokens(in lineStr: String, baseOffset: Int, into tokens: inout [SyntaxToken]) {
        let ns = lineStr as NSString
        let full = NSRange(location: 0, length: ns.length)
        guard full.length > 0 else { return }

        var codeSpans: [NSRange] = []
        for m in inlineCodeRegex.matches(in: lineStr, range: full) {
            codeSpans.append(m.range)
            tokens.append(SyntaxToken(
                kind: .inlineCode,
                range: NSRange(location: baseOffset + m.range.location, length: m.range.length)
            ))
        }

        func overlapsCode(_ r: NSRange) -> Bool {
            codeSpans.contains { NSIntersectionRange($0, r).length > 0 }
        }

        for m in linkOrImageRegex.matches(in: lineStr, range: full) where !overlapsCode(m.range) {
            let bang = ns.substring(with: m.range(at: 1))
            let labelLocal = m.range(at: 2)
            let urlLocal = m.range(at: 3)
            let rawDest = ns.substring(with: urlLocal).trimmingCharacters(in: .whitespaces)
            // Strip optional link title `"title"`
            let cleanDest = rawDest.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? rawDest
            tokens.append(SyntaxToken(
                kind: .link(
                    labelRange: NSRange(location: baseOffset + labelLocal.location, length: labelLocal.length),
                    urlRange: NSRange(location: baseOffset + urlLocal.location, length: urlLocal.length),
                    destination: cleanDest,
                    isImage: bang == "!"
                ),
                range: NSRange(location: baseOffset + m.range.location, length: m.range.length)
            ))
        }

        for m in boldRegex.matches(in: lineStr, range: full) where !overlapsCode(m.range) {
            let mLen = m.range(at: 1).length
            let innerLocal = m.range(at: 2)
            let openR = NSRange(location: baseOffset + m.range.location, length: mLen)
            let closeR = NSRange(location: baseOffset + NSMaxRange(m.range) - mLen, length: mLen)
            let innerR = NSRange(location: baseOffset + innerLocal.location, length: innerLocal.length)
            tokens.append(SyntaxToken(
                kind: .bold(markerRanges: [openR, closeR], innerRange: innerR),
                range: NSRange(location: baseOffset + m.range.location, length: m.range.length)
            ))
        }

        for m in strikeRegex.matches(in: lineStr, range: full) where !overlapsCode(m.range) {
            let openR = NSRange(location: baseOffset + m.range.location, length: 2)
            let closeR = NSRange(location: baseOffset + NSMaxRange(m.range) - 2, length: 2)
            let innerLocal = m.range(at: 2)
            let innerR = NSRange(location: baseOffset + innerLocal.location, length: innerLocal.length)
            tokens.append(SyntaxToken(
                kind: .strikethrough(markerRanges: [openR, closeR], innerRange: innerR),
                range: NSRange(location: baseOffset + m.range.location, length: m.range.length)
            ))
        }

        for m in italicRegex.matches(in: lineStr, range: full) where !overlapsCode(m.range) {
            let openR = NSRange(location: baseOffset + m.range.location, length: 1)
            let closeR = NSRange(location: baseOffset + NSMaxRange(m.range) - 1, length: 1)
            let innerLocal = m.range(at: 2)
            let innerR = NSRange(location: baseOffset + innerLocal.location, length: innerLocal.length)
            tokens.append(SyntaxToken(
                kind: .italic(markerRanges: [openR, closeR], innerRange: innerR),
                range: NSRange(location: baseOffset + m.range.location, length: m.range.length)
            ))
        }
    }

    private static func computeStatistics(text: String, lineCount: Int, diagramCount: Int) -> DocumentStatistics {
        var cjkCount = 0
        var asciiInWord = false
        var latinWords = 0
        var nonSpaceChars = 0

        for scalar in text.unicodeScalars {
            if !CharacterSet.whitespacesAndNewlines.contains(scalar) {
                nonSpaceChars += 1
            }
            let v = scalar.value
            let isCJK = (v >= 0x4E00 && v <= 0x9FFF) || (v >= 0x3400 && v <= 0x4DBF) || (v >= 0x3040 && v <= 0x30FF)
            if isCJK {
                cjkCount += 1
                if asciiInWord { asciiInWord = false }
            } else if CharacterSet.alphanumerics.contains(scalar) {
                if !asciiInWord {
                    latinWords += 1
                    asciiInWord = true
                }
            } else {
                asciiInWord = false
            }
        }

        let totalWords = cjkCount + latinWords
        let minutes = max(1, Int(ceil(Double(max(1, totalWords)) / 320.0)))
        return DocumentStatistics(
            wordCount: totalWords,
            characterCount: nonSpaceChars,
            lineCount: lineCount,
            diagramCount: diagramCount,
            estimatedReadingMinutes: minutes
        )
    }
}
