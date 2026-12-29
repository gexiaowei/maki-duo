import Foundation

public enum DiagnosticSeverity: String, CaseIterable, Codable, Comparable, Sendable {
    case error = "error"
    case warning = "warning"
    case info = "info"

    public static func < (lhs: DiagnosticSeverity, rhs: DiagnosticSeverity) -> Bool {
        lhs.rank < rhs.rank
    }

    private var rank: Int {
        switch self {
        case .error: return 0
        case .warning: return 1
        case .info: return 2
        }
    }

    public var displayName: String {
        switch self {
        case .error: return "错误"
        case .warning: return "警告"
        case .info: return "提示"
        }
    }
}

public enum MarkdownLintRuleID: String, CaseIterable, Codable, Identifiable, Sendable {
    case unclosedCodeFence = "unclosed-code-fence"
    case unclosedMathBlock = "unclosed-math-block"
    case unclosedInlineCode = "unclosed-inline-code"
    case brokenLinkSyntax = "broken-link-syntax"
    case brokenLocalLink = "broken-local-link"
    case tableColumnMismatch = "table-column-mismatch"
    case headingMissingSpace = "heading-missing-space"
    case headingLevelSkip = "heading-level-skip"
    case duplicateHeading = "duplicate-heading"
    case multipleH1 = "multiple-h1"
    case emptyImageAlt = "empty-image-alt"
    case inconsistentListMarker = "inconsistent-list-marker"
    case trailingWhitespace = "trailing-whitespace"
    case multipleBlankLines = "multiple-blank-lines"
    case emptyCodeFenceLanguage = "empty-code-fence-language"
    case diagramSyntaxIssue = "diagram-syntax-issue"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .unclosedCodeFence: return "未闭合代码块"
        case .unclosedMathBlock: return "未闭合数学公式块"
        case .unclosedInlineCode: return "未闭合行内代码"
        case .brokenLinkSyntax: return "链接语法残缺"
        case .brokenLocalLink: return "本地链接失效"
        case .tableColumnMismatch: return "表格列数不一致"
        case .headingMissingSpace: return "标题缺少空格"
        case .headingLevelSkip: return "标题层级跳跃"
        case .duplicateHeading: return "重复标题"
        case .multipleH1: return "多个一级标题"
        case .emptyImageAlt: return "图片缺少说明"
        case .inconsistentListMarker: return "列表符号不统一"
        case .trailingWhitespace: return "行尾多余空白"
        case .multipleBlankLines: return "连续多余空行"
        case .emptyCodeFenceLanguage: return "代码块未指定语言"
        case .diagramSyntaxIssue: return "图表语法异常"
        }
    }
}

public struct MarkdownLintOptions: Codable, Equatable, Sendable {
    public var enabled: Bool
    public var checkLocalLinks: Bool
    public var checkHeadingHierarchy: Bool
    public var checkWhitespaceAndStyle: Bool
    public var checkDiagramBlocks: Bool
    public var checkEmptyCodeFenceLanguage: Bool
    public var preferredUnorderedMarker: UnorderedListMarker

    public init(
        enabled: Bool = true,
        checkLocalLinks: Bool = true,
        checkHeadingHierarchy: Bool = true,
        checkWhitespaceAndStyle: Bool = true,
        checkDiagramBlocks: Bool = true,
        checkEmptyCodeFenceLanguage: Bool = false,
        preferredUnorderedMarker: UnorderedListMarker = .dash
    ) {
        self.enabled = enabled
        self.checkLocalLinks = checkLocalLinks
        self.checkHeadingHierarchy = checkHeadingHierarchy
        self.checkWhitespaceAndStyle = checkWhitespaceAndStyle
        self.checkDiagramBlocks = checkDiagramBlocks
        self.checkEmptyCodeFenceLanguage = checkEmptyCodeFenceLanguage
        self.preferredUnorderedMarker = preferredUnorderedMarker
    }

    public static let `default` = MarkdownLintOptions()
}

public struct MarkdownDiagnostic: Identifiable, Equatable, Sendable {
    public let id: String
    public let ruleID: MarkdownLintRuleID
    public let severity: DiagnosticSeverity
    public let message: String
    public let line: Int
    public let column: Int
    public let range: NSRange
    public let fix: TextReplacement?
    public let fixTitle: String?

    public var isAutoFixable: Bool { fix != nil }

    public init(
        ruleID: MarkdownLintRuleID,
        severity: DiagnosticSeverity,
        message: String,
        line: Int,
        column: Int,
        range: NSRange,
        fix: TextReplacement? = nil,
        fixTitle: String? = nil
    ) {
        self.id = "\(ruleID.rawValue)-\(range.location)-\(range.length)-\(line)"
        self.ruleID = ruleID
        self.severity = severity
        self.message = message
        self.line = line
        self.column = column
        self.range = range
        self.fix = fix
        self.fixTitle = fixTitle
    }
}

public struct MarkdownLintReport: Equatable, Sendable {
    public let diagnostics: [MarkdownDiagnostic]

    public var errorCount: Int { diagnostics.filter { $0.severity == .error }.count }
    public var warningCount: Int { diagnostics.filter { $0.severity == .warning }.count }
    public var infoCount: Int { diagnostics.filter { $0.severity == .info }.count }
    public var fixableCount: Int { diagnostics.filter(\.isAutoFixable).count }
    public var isEmpty: Bool { diagnostics.isEmpty }

    public static let empty = MarkdownLintReport(diagnostics: [])

    public init(diagnostics: [MarkdownDiagnostic]) {
        self.diagnostics = diagnostics
    }
}

public enum MarkdownLinter {
    private static let diagramLanguages: Set<String> = [
        "mermaid", "dot", "graphviz", "nomnoml", "markmap", "plantuml", "puml"
    ]
    private static let mermaidKeywords: [String] = [
        "flowchart", "graph", "sequenceDiagram", "classDiagram", "stateDiagram",
        "erDiagram", "gantt", "pie", "mindmap", "timeline", "gitGraph", "journey",
        "quadrantChart", "requirementDiagram", "C4Context", "C4Container",
        "C4Component", "C4Dynamic", "C4Deployment", "sankey-beta", "xychart-beta",
        "block-beta", "packet-beta", "kanban", "architecture-beta", "radar-beta",
        "zenuml", "info"
    ]

    private static let hrRegex = try! NSRegularExpression(pattern: #"^\s{0,3}(?:-\s*-\s*-[- ]*|\*\s*\*\s*\*[* ]*|_\s*_\s*_[_ ]*)\s*$"#)
    private static let tableSeparatorRegex = try! NSRegularExpression(pattern: #"^\s*\|?(?:\s*:?-{1,}:?\s*\|)+\s*:?-{1,}:?\s*\|?\s*$|^\s*\|(?:\s*:?-{1,}:?\s*\|)+\s*$"#)
    private static let missingHeadingSpaceRegex = try! NSRegularExpression(pattern: #"^(\s{0,3})(#{1,6})([^\s#].*)$"#)
    private static let validHeadingRegex = try! NSRegularExpression(pattern: #"^(\s{0,3})(#{1,6})[ \t]+(.+)$"#)
    private static let unorderedListRegex = try! NSRegularExpression(pattern: #"^(\s*)([-*+])[ \t]+(.*)$"#)
    private static let linkOrImageRegex = try! NSRegularExpression(pattern: #"(!?)\[([^\]]*)\]\(([^)\n]*)\)"#)
    private static let unclosedLinkRegex = try! NSRegularExpression(pattern: #"!?\[[^\]\n]+\]\([^)\n]*$"#)
    private static let inlineCodeRegex = try! NSRegularExpression(pattern: #"(`+)([^`\n]+?)\1"#)

    private struct LineInfo {
        let number: Int
        let fullRange: NSRange
        let contentRange: NSRange
        let text: String
    }

    public static func lint(
        _ text: String,
        baseDirectoryURL: URL? = nil,
        options: MarkdownLintOptions = .default
    ) -> MarkdownLintReport {
        guard options.enabled, !text.isEmpty else {
            return .empty
        }

        let ns = text as NSString
        let totalLength = ns.length
        var lines: [LineInfo] = []

        var offset = 0
        var lineNum = 0
        while offset < totalLength {
            lineNum += 1
            let fullRange = ns.lineRange(for: NSRange(location: offset, length: 0))
            var contentLen = fullRange.length
            while contentLen > 0 {
                let ch = ns.character(at: fullRange.location + contentLen - 1)
                if ch == 10 || ch == 13 { contentLen -= 1 } else { break }
            }
            let contentRange = NSRange(location: fullRange.location, length: contentLen)
            let lineStr = ns.substring(with: contentRange)
            lines.append(LineInfo(number: lineNum, fullRange: fullRange, contentRange: contentRange, text: lineStr))
            offset = NSMaxRange(fullRange)
            if fullRange.length == 0 { break }
        }

        var diagnostics: [MarkdownDiagnostic] = []

        // Skip YAML frontmatter
        var startIdx = 0
        if lines.count >= 2, lines[0].text.trimmingCharacters(in: .whitespaces) == "---" {
            for j in 1..<lines.count {
                let t = lines[j].text.trimmingCharacters(in: .whitespaces)
                if t == "---" || t == "..." {
                    startIdx = j + 1
                    break
                }
            }
        }

        // Fence & Math state
        var inCodeFence = false
        var fenceChar: Character = "`"
        var fenceLen = 0
        var fenceLang = ""
        var fenceOpenLine: LineInfo? = nil
        var fenceBodyLines: [String] = []

        var inMathBlock = false
        var mathOpenLine: LineInfo? = nil

        // Heading tracking
        var lastHeadingLevel: Int? = nil
        var h1Count = 0
        var seenHeadings: [String: Int] = [:]

        // Blank lines tracking
        var consecutiveBlankCount = 0

        // Table tracking
        var activeTableExpectedCols: Int? = nil
        var skipNextLineAsTableSep = false

        var idx = startIdx
        while idx < lines.count {
            let line = lines[idx]
            let trimmed = line.text.trimmingCharacters(in: .whitespaces)

            // 1. Code fence open / close
            if !inMathBlock, let (ch, count, info) = parseFenceLine(line.text) {
                if !inCodeFence {
                    inCodeFence = true
                    fenceChar = ch
                    fenceLen = count
                    fenceOpenLine = line
                    fenceBodyLines = []
                    activeTableExpectedCols = nil
                    consecutiveBlankCount = 0

                    let firstToken = info.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? ""
                    if let colon = firstToken.firstIndex(of: ":") {
                        fenceLang = String(firstToken[..<colon]).lowercased()
                    } else {
                        fenceLang = firstToken.lowercased()
                    }

                    if options.checkEmptyCodeFenceLanguage && fenceLang.isEmpty {
                        diagnostics.append(MarkdownDiagnostic(
                            ruleID: .emptyCodeFenceLanguage,
                            severity: .info,
                            message: "代码块未指定语言标识（如 ```swift、```json），建议补充以启用语法高亮",
                            line: line.number,
                            column: 1,
                            range: line.contentRange
                        ))
                    }
                    idx += 1
                    continue
                } else if ch == fenceChar && count >= fenceLen && info.isEmpty {
                    if options.checkDiagramBlocks, let openLine = fenceOpenLine, diagramLanguages.contains(fenceLang) {
                        checkDiagramBlock(
                            lang: fenceLang,
                            bodyLines: fenceBodyLines,
                            openLine: openLine,
                            into: &diagnostics
                        )
                    }
                    inCodeFence = false
                    fenceOpenLine = nil
                    fenceBodyLines = []
                    idx += 1
                    continue
                }
            }

            if inCodeFence {
                fenceBodyLines.append(line.text)
                idx += 1
                continue
            }

            // 2. Display math block `$$`
            if trimmed == "$$" {
                activeTableExpectedCols = nil
                consecutiveBlankCount = 0
                if !inMathBlock {
                    inMathBlock = true
                    mathOpenLine = line
                } else {
                    inMathBlock = false
                    mathOpenLine = nil
                }
                idx += 1
                continue
            }

            if inMathBlock {
                idx += 1
                continue
            }

            // 3. Blank lines check
            if trimmed.isEmpty {
                activeTableExpectedCols = nil
                consecutiveBlankCount += 1
                if options.checkWhitespaceAndStyle && consecutiveBlankCount >= 2 {
                    diagnostics.append(MarkdownDiagnostic(
                        ruleID: .multipleBlankLines,
                        severity: .warning,
                        message: "存在连续多余空行",
                        line: line.number,
                        column: 1,
                        range: line.fullRange,
                        fix: TextReplacement(
                            replaceRange: line.fullRange,
                            replacementText: "",
                            newSelectedRange: NSRange(location: line.fullRange.location, length: 0)
                        ),
                        fixTitle: "删除多余空行"
                    ))
                }
                idx += 1
                continue
            } else {
                consecutiveBlankCount = 0
            }

        // Trailing whitespace check (preserving semantic Markdown hard breaks: exact 2 trailing spaces before a non-blank line)
            let nsLine = line.text as NSString
            if options.checkWhitespaceAndStyle {
                var trailingLen = 0
                var trailingTabs = false
                var pos = nsLine.length - 1
                while pos >= 0 {
                    let c = nsLine.character(at: pos)
                    if c == 32 {
                        trailingLen += 1
                        pos -= 1
                    } else if c == 9 {
                        trailingLen += 1
                        trailingTabs = true
                        pos -= 1
                    } else {
                        break
                    }
                }
                let nextIsNonBlank = (idx + 1 < lines.count) && !lines[idx + 1].text.trimmingCharacters(in: .whitespaces).isEmpty
                let isHeadingOrHR = validHeadingRegex.firstMatch(in: line.text, range: NSRange(location: 0, length: nsLine.length)) != nil ||
                    missingHeadingSpaceRegex.firstMatch(in: line.text, range: NSRange(location: 0, length: nsLine.length)) != nil ||
                    hrRegex.firstMatch(in: line.text, range: NSRange(location: 0, length: nsLine.length)) != nil
                let isSemanticHardBreak = (!trailingTabs && trailingLen == 2 && nextIsNonBlank && !isHeadingOrHR && !line.text.contains("|"))

                if trailingLen > 0 && !isSemanticHardBreak {
                    let trailRange = NSRange(location: NSMaxRange(line.contentRange) - trailingLen, length: trailingLen)
                    let preserveTwo = (!trailingTabs && trailingLen > 2 && nextIsNonBlank && !isHeadingOrHR && !line.text.contains("|"))
                    diagnostics.append(MarkdownDiagnostic(
                        ruleID: .trailingWhitespace,
                        severity: .warning,
                        message: "行尾存在 \(trailingLen) 个多余空白字符",
                        line: line.number,
                        column: nsLine.length - trailingLen + 1,
                        range: trailRange,
                        fix: TextReplacement(
                            replaceRange: trailRange,
                            replacementText: preserveTwo ? "  " : "",
                            newSelectedRange: NSRange(location: trailRange.location + (preserveTwo ? 2 : 0), length: 0)
                        ),
                        fixTitle: preserveTwo ? "规范为硬换行(2空格)" : "清除行尾空白"
                    ))
                }
            }

            // 5. GFM Table consistency check
            if skipNextLineAsTableSep {
                skipNextLineAsTableSep = false
                idx += 1
                continue
            }
            if activeTableExpectedCols == nil,
               idx + 1 < lines.count,
               line.text.contains("|"),
               isTableSeparatorLine(lines[idx + 1].text) {
                let headerCols = MarkdownFormatter.splitTableCells(line.text).count
                let sepCols = MarkdownFormatter.splitTableCells(lines[idx + 1].text).count
                activeTableExpectedCols = headerCols
                if sepCols != headerCols {
                    diagnostics.append(MarkdownDiagnostic(
                        ruleID: .tableColumnMismatch,
                        severity: .error,
                        message: "表格分隔行列数（\(sepCols)）与表头列数（\(headerCols)）不一致",
                        line: lines[idx + 1].number,
                        column: 1,
                        range: lines[idx + 1].contentRange
                    ))
                }
                skipNextLineAsTableSep = true
            } else if let expectedCols = activeTableExpectedCols {
                if line.text.contains("|") {
                    let rowCols = MarkdownFormatter.splitTableCells(line.text).count
                    if rowCols != expectedCols {
                        diagnostics.append(MarkdownDiagnostic(
                            ruleID: .tableColumnMismatch,
                            severity: .error,
                            message: "表格当前行列数（\(rowCols)）与表头列数（\(expectedCols)）不一致",
                            line: line.number,
                            column: 1,
                            range: line.contentRange
                        ))
                    }
                } else {
                    activeTableExpectedCols = nil
                }
            }

            // 6. ATX Headings checks
            let localFull = NSRange(location: 0, length: nsLine.length)
            if let m = missingHeadingSpaceRegex.firstMatch(in: line.text, range: localFull) {
                let hashesRange = m.range(at: 2)
                let insertOffset = line.contentRange.location + NSMaxRange(hashesRange)
                diagnostics.append(MarkdownDiagnostic(
                    ruleID: .headingMissingSpace,
                    severity: .warning,
                    message: "标题符号「\(nsLine.substring(with: hashesRange))」后缺少空格",
                    line: line.number,
                    column: NSMaxRange(hashesRange) + 1,
                    range: line.contentRange,
                    fix: TextReplacement(
                        replaceRange: NSRange(location: insertOffset, length: 0),
                        replacementText: " ",
                        newSelectedRange: NSRange(location: insertOffset + 1, length: 0)
                    ),
                    fixTitle: "补充空格"
                ))
            } else if let m = validHeadingRegex.firstMatch(in: line.text, range: localFull) {
                let level = m.range(at: 2).length
                let title = nsLine.substring(with: m.range(at: 3))
                    .replacingOccurrences(of: #"[ \t]+#+[ \t]*$"#, with: "", options: .regularExpression)
                    .trimmingCharacters(in: .whitespaces)

                if options.checkHeadingHierarchy {
                    if level == 1 {
                        h1Count += 1
                        if h1Count > 1 {
                            diagnostics.append(MarkdownDiagnostic(
                                ruleID: .multipleH1,
                                severity: .warning,
                                message: "文稿中存在多个一级标题（#），建议仅保留一个主标题",
                                line: line.number,
                                column: 1,
                                range: line.contentRange
                            ))
                        }
                    }

                    if let prev = lastHeadingLevel, level > prev + 1 {
                        diagnostics.append(MarkdownDiagnostic(
                            ruleID: .headingLevelSkip,
                            severity: .warning,
                            message: "标题层级从 H\(prev) 直接跳至 H\(level)，建议按顺序递增",
                            line: line.number,
                            column: 1,
                            range: line.contentRange
                        ))
                    }
                    lastHeadingLevel = level

                    let normalizedTitle = title.lowercased()
                    if let firstLine = seenHeadings[normalizedTitle] {
                        diagnostics.append(MarkdownDiagnostic(
                            ruleID: .duplicateHeading,
                            severity: .warning,
                            message: "标题「\(title)」与第 \(firstLine) 行重复，可能导致目录锚点冲突",
                            line: line.number,
                            column: 1,
                            range: line.contentRange
                        ))
                    } else {
                        seenHeadings[normalizedTitle] = line.number
                    }
                }
            }

            // 7. Unordered list marker consistency
            if options.checkWhitespaceAndStyle,
               hrRegex.firstMatch(in: line.text, range: localFull) == nil,
               let m = unorderedListRegex.firstMatch(in: line.text, range: localFull) {
                let markerLocal = m.range(at: 2)
                let marker = nsLine.substring(with: markerLocal)
                let preferred = options.preferredUnorderedMarker.rawValue
                if marker != preferred {
                    let absRange = NSRange(location: line.contentRange.location + markerLocal.location, length: markerLocal.length)
                    diagnostics.append(MarkdownDiagnostic(
                        ruleID: .inconsistentListMarker,
                        severity: .warning,
                        message: "无序列表使用了「\(marker)」，建议统一为「\(preferred)」",
                        line: line.number,
                        column: markerLocal.location + 1,
                        range: absRange,
                        fix: TextReplacement(
                            replaceRange: absRange,
                            replacementText: preferred,
                            newSelectedRange: NSRange(location: absRange.location + 1, length: 0)
                        ),
                        fixTitle: "改为「\(preferred)」"
                    ))
                }
            }

            // 8. Inline checks: unclosed inline code, links, images, local link validation
            checkInlineSyntax(
                in: line,
                baseDirectoryURL: baseDirectoryURL,
                options: options,
                into: &diagnostics
            )

            idx += 1
        }

        // Unclosed blocks at EOF
        if inCodeFence, let openLine = fenceOpenLine {
            diagnostics.append(MarkdownDiagnostic(
                ruleID: .unclosedCodeFence,
                severity: .error,
                message: "第 \(openLine.number) 行开启的代码块未闭合（缺少对应的 \(String(repeating: fenceChar, count: fenceLen))）",
                line: openLine.number,
                column: 1,
                range: openLine.contentRange
            ))
        }

        if inMathBlock, let openLine = mathOpenLine {
            diagnostics.append(MarkdownDiagnostic(
                ruleID: .unclosedMathBlock,
                severity: .error,
                message: "第 \(openLine.number) 行开启的数学公式块（$$）未闭合",
                line: openLine.number,
                column: 1,
                range: openLine.contentRange
            ))
        }

        let sorted = diagnostics.sorted {
            if $0.line != $1.line { return $0.line < $1.line }
            if $0.severity != $1.severity { return $0.severity < $1.severity }
            return $0.column < $1.column
        }
        return MarkdownLintReport(diagnostics: sorted)
    }

    /// Applies all auto-fixable diagnostics safely in a single pass (bottom-to-top to preserve ranges).
    public static func applyAllAutoFixes(
        in text: String,
        diagnostics: [MarkdownDiagnostic]
    ) -> (updatedText: String, fixedCount: Int) {
        let fixable = diagnostics
            .compactMap(\.fix)
            .sorted { lhs, rhs in
                if lhs.replaceRange.location != rhs.replaceRange.location {
                    return lhs.replaceRange.location > rhs.replaceRange.location
                }
                return lhs.replaceRange.length > rhs.replaceRange.length
            }

        guard !fixable.isEmpty else { return (text, 0) }

        let mutable = NSMutableString(string: text)
        var lastAppliedStart = mutable.length + 1
        var fixedCount = 0

        for fix in fixable {
            let range = fix.replaceRange
            guard range.location >= 0,
                  NSMaxRange(range) <= mutable.length,
                  NSMaxRange(range) <= lastAppliedStart else {
                continue
            }
            mutable.replaceCharacters(in: range, with: fix.replacementText)
            lastAppliedStart = range.location
            fixedCount += 1
        }

        return (mutable as String, fixedCount)
    }

    // MARK: - Inline & Diagram Helpers

    private static func checkInlineSyntax(
        in line: LineInfo,
        baseDirectoryURL: URL?,
        options: MarkdownLintOptions,
        into diagnostics: inout [MarkdownDiagnostic]
    ) {
        let nsLine = line.text as NSString
        let full = NSRange(location: 0, length: nsLine.length)
        guard full.length > 0 else { return }

        // Collect valid inline code spans
        var codeSpans: [NSRange] = []
        for m in inlineCodeRegex.matches(in: line.text, range: full) {
            codeSpans.append(m.range)
        }
        func overlapsCode(_ r: NSRange) -> Bool {
            codeSpans.contains { NSIntersectionRange($0, r).length > 0 }
        }

        // Detect unmatched backticks outside valid inline code spans
        var idx = 0
        while idx < nsLine.length {
            if nsLine.character(at: idx) == 96 { // '`'
                let probe = NSRange(location: idx, length: 1)
                if !overlapsCode(probe) {
                    // Check if escaped \`
                    if idx == 0 || nsLine.character(at: idx - 1) != 92 {
                        let absRange = NSRange(location: line.contentRange.location + idx, length: 1)
                        diagnostics.append(MarkdownDiagnostic(
                            ruleID: .unclosedInlineCode,
                            severity: .warning,
                            message: "存在未成对闭合的反引号（`）",
                            line: line.number,
                            column: idx + 1,
                            range: absRange
                        ))
                        break
                    }
                }
            }
            idx += 1
        }

        // Check links & images
        var matchedLinkRanges: [NSRange] = []
        for m in linkOrImageRegex.matches(in: line.text, range: full) where !overlapsCode(m.range) {
            matchedLinkRanges.append(m.range)
            let isImage = nsLine.substring(with: m.range(at: 1)) == "!"
            let label = nsLine.substring(with: m.range(at: 2)).trimmingCharacters(in: .whitespaces)
            let rawDest = nsLine.substring(with: m.range(at: 3)).trimmingCharacters(in: .whitespaces)
            let absRange = NSRange(location: line.contentRange.location + m.range.location, length: m.range.length)

            if rawDest.isEmpty {
                diagnostics.append(MarkdownDiagnostic(
                    ruleID: .brokenLinkSyntax,
                    severity: .error,
                    message: isImage ? "图片地址为空" : "链接目标地址为空",
                    line: line.number,
                    column: m.range.location + 1,
                    range: absRange
                ))
                continue
            }

            if isImage && label.isEmpty && options.checkWhitespaceAndStyle {
                diagnostics.append(MarkdownDiagnostic(
                    ruleID: .emptyImageAlt,
                    severity: .info,
                    message: "图片缺少替代文本（alt），建议补充简短描述",
                    line: line.number,
                    column: m.range.location + 1,
                    range: absRange
                ))
            }

            // Local file link existence check
            if options.checkLocalLinks, let baseDir = baseDirectoryURL {
                let cleanDest = rawDest
                    .split(whereSeparator: \.isWhitespace)
                    .first
                    .map(String.init) ?? rawDest
                if !cleanDest.hasPrefix("#") &&
                   !cleanDest.contains("://") &&
                   !cleanDest.hasPrefix("mailto:") &&
                   !cleanDest.hasPrefix("data:") {
                    let pathPart = cleanDest
                        .components(separatedBy: "#").first?
                        .components(separatedBy: "?").first ?? cleanDest
                    let decoded = pathPart.removingPercentEncoding ?? pathPart
                    if !decoded.isEmpty {
                        let resolvedURL: URL
                        if decoded.hasPrefix("/") {
                            resolvedURL = URL(fileURLWithPath: decoded).standardizedFileURL
                        } else {
                            resolvedURL = baseDir.appendingPathComponent(decoded).standardizedFileURL
                        }
                        if !FileManager.default.fileExists(atPath: resolvedURL.path) {
                            diagnostics.append(MarkdownDiagnostic(
                                ruleID: .brokenLocalLink,
                                severity: .warning,
                                message: isImage
                                    ? "本地图片文件不存在：\(decoded)"
                                    : "本地关联文件不存在：\(decoded)",
                                line: line.number,
                                column: m.range.location + 1,
                                range: absRange
                            ))
                        }
                    }
                }
            }
        }

        // Check unclosed `[text](...` at end of line
        for m in unclosedLinkRegex.matches(in: line.text, range: full) where !overlapsCode(m.range) {
            let overlapsComplete = matchedLinkRanges.contains { NSIntersectionRange($0, m.range).length > 0 }
            if !overlapsComplete {
                let absRange = NSRange(location: line.contentRange.location + m.range.location, length: m.range.length)
                diagnostics.append(MarkdownDiagnostic(
                    ruleID: .brokenLinkSyntax,
                    severity: .error,
                    message: "链接语法未闭合（缺少右括号 ））",
                    line: line.number,
                    column: m.range.location + 1,
                    range: absRange
                ))
            }
        }
    }

    private static func checkDiagramBlock(
        lang: String,
        bodyLines: [String],
        openLine: LineInfo,
        into diagnostics: inout [MarkdownDiagnostic]
    ) {
        let nonEmpty = bodyLines
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        if nonEmpty.isEmpty {
            diagnostics.append(MarkdownDiagnostic(
                ruleID: .diagramSyntaxIssue,
                severity: .warning,
                message: "\(lang.uppercased()) 图表代码块内容为空",
                line: openLine.number,
                column: 1,
                range: openLine.contentRange
            ))
            return
        }

        switch lang {
        case "mermaid":
            // Skip leading `%%` comments and optional `---` YAML config header
            var checkIdx = 0
            if nonEmpty.first == "---" {
                checkIdx = 1
                while checkIdx < nonEmpty.count && nonEmpty[checkIdx] != "---" {
                    checkIdx += 1
                }
                checkIdx += 1
            }
            while checkIdx < nonEmpty.count && nonEmpty[checkIdx].hasPrefix("%%") {
                checkIdx += 1
            }
            if checkIdx < nonEmpty.count {
                let firstStmt = nonEmpty[checkIdx]
                let matchesKnown = mermaidKeywords.contains { kw in
                    firstStmt == kw || firstStmt.hasPrefix(kw + " ") || firstStmt.hasPrefix(kw + "-") || firstStmt.hasPrefix(kw + "\t")
                }
                if !matchesKnown {
                    diagnostics.append(MarkdownDiagnostic(
                        ruleID: .diagramSyntaxIssue,
                        severity: .warning,
                        message: "Mermaid 图表首行「\(firstStmt.prefix(24))」未识别为标准图表类型声明",
                        line: openLine.number,
                        column: 1,
                        range: openLine.contentRange
                    ))
                }
            }

        case "dot", "graphviz":
            let joined = bodyLines.joined(separator: "\n")
            var depth = 0
            var inQuotes = false
            var escaped = false
            for ch in joined {
                if escaped { escaped = false; continue }
                if ch == "\\" { escaped = true; continue }
                if ch == "\"" { inQuotes.toggle(); continue }
                if !inQuotes {
                    if ch == "{" { depth += 1 }
                    else if ch == "}" { depth -= 1 }
                }
            }
            if depth != 0 {
                diagnostics.append(MarkdownDiagnostic(
                    ruleID: .diagramSyntaxIssue,
                    severity: .error,
                    message: "Graphviz (DOT) 图表花括号 `{}` 未成对闭合",
                    line: openLine.number,
                    column: 1,
                    range: openLine.contentRange
                ))
            }

        case "plantuml", "puml":
            let joinedLower = bodyLines.joined(separator: "\n").lowercased()
            let hasStart = joinedLower.contains("@start")
            let hasEnd = joinedLower.contains("@end")
            if hasStart != hasEnd {
                diagnostics.append(MarkdownDiagnostic(
                    ruleID: .diagramSyntaxIssue,
                    severity: .error,
                    message: "PlantUML 代码块的 @start 与 @end 声明不成对",
                    line: openLine.number,
                    column: 1,
                    range: openLine.contentRange
                ))
            }

        default:
            break
        }
    }

    private static func isTableSeparatorLine(_ line: String) -> Bool {
        guard line.contains("|") else { return false }
        let ns = line as NSString
        return tableSeparatorRegex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) != nil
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
}
