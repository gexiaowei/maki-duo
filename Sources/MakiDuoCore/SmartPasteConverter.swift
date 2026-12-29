import Foundation

public struct SmartPasteResult: Equatable, Sendable {
    public let markdown: String
    public let remoteImageURLs: [String]
    public let isSingleImageOnly: Bool

    public init(markdown: String, remoteImageURLs: [String] = [], isSingleImageOnly: Bool = false) {
        self.markdown = markdown
        self.remoteImageURLs = remoteImageURLs
        self.isSingleImageOnly = isSingleImageOnly
    }
}

public enum SmartPasteConverter {
    /// Converts clipboard HTML (from browsers, Notion, Feishu, Apple Notes, Word, etc.) into clean GFM Markdown.
    public static func convertHTMLToMarkdown(_ html: String) -> SmartPasteResult? {
        let trimmed = html.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Wrap fragment in an HTML document with explicit UTF-8 meta and numeric entities for non-ASCII
        // (Foundation XMLDocument's `.documentTidyHTML` parser treats raw UTF-8 bytes as Latin-1 and strips HTML5 `<mark>`).
        let preservedHTML = trimmed
            .replacingOccurrences(of: #"<mark(\b[^>]*)>"#, with: "<span data-maki-mark=\"1\"$1>", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"</mark>"#, with: "</span>", options: [.regularExpression, .caseInsensitive])
        let encodedHTML = encodeNonASCIIAsNumericEntities(preservedHTML)
        let wrappedHTML: String
        if encodedHTML.lowercased().contains("<html") {
            wrappedHTML = encodedHTML
        } else {
            wrappedHTML = "<!DOCTYPE html><html><head><meta http-equiv=\"Content-Type\" content=\"text/html; charset=utf-8\"></head><body>\(encodedHTML)</body></html>"
        }

        guard let data = wrappedHTML.data(using: .utf8),
              let doc = try? XMLDocument(data: data, options: [.documentTidyHTML, .nodePreserveWhitespace]) else {
            return nil
        }

        let rootNode: XMLNode
        if let body = (try? doc.nodes(forXPath: "//body"))?.first {
            rootNode = body
        } else if let rootEl = doc.rootElement() {
            rootNode = rootEl
        } else {
            return nil
        }

        var remoteImages: [String] = []
        let rendered = renderChildren(of: rootNode, listDepth: 0, remoteImages: &remoteImages)
        let cleaned = normalizeMarkdownOutput(rendered)
        guard !cleaned.isEmpty else { return nil }

        let singleImageOnly = isOnlySingleImageMarkdown(cleaned)
        return SmartPasteResult(
            markdown: cleaned,
            remoteImageURLs: Array(NSOrderedSet(array: remoteImages).compactMap { $0 as? String }),
            isSingleImageOnly: singleImageOnly
        )
    }

    /// Lightweight Markdown-to-HTML serializer for "Copy as HTML" action.
    public static func convertMarkdownToHTML(_ markdown: String) -> String {
        let lines = markdown
            .replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n")

        var html: [String] = []
        var i = 0
        var inCodeFence = false
        var codeLang = ""
        var codeBuffer: [String] = []
        var paragraphBuffer: [String] = []

        func flushParagraph() {
            guard !paragraphBuffer.isEmpty else { return }
            let joined = paragraphBuffer.map { renderInlineHTML($0) }.joined(separator: "<br>")
            html.append("<p>\(joined)</p>")
            paragraphBuffer.removeAll()
        }

        while i < lines.count {
            let line = lines[i]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("```") {
                if !inCodeFence {
                    flushParagraph()
                    inCodeFence = true
                    codeLang = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                    codeBuffer.removeAll()
                } else {
                    inCodeFence = false
                    let cls = codeLang.isEmpty ? "" : " class=\"language-\(escapeHTML(codeLang))\""
                    html.append("<pre><code\(cls)>\(escapeHTML(codeBuffer.joined(separator: "\n")))</code></pre>")
                }
                i += 1
                continue
            }

            if inCodeFence {
                codeBuffer.append(line)
                i += 1
                continue
            }

            if trimmed.isEmpty {
                flushParagraph()
                i += 1
                continue
            }

            // Table
            if i + 1 < lines.count,
               let located = MarkdownTableEngine.locateTable(in: lines[i...].joined(separator: "\n"), startLine: 1, endLine: 2) {
                flushParagraph()
                html.append(renderTableHTML(located.table))
                i += (located.endLine - located.startLine + 1)
                continue
            }

            // Headings
            if let m = trimmed.range(of: #"^#{1,6}\s+"#, options: .regularExpression) {
                flushParagraph()
                let hashes = trimmed[m].trimmingCharacters(in: .whitespaces).count
                let content = String(trimmed[m.upperBound...])
                html.append("<h\(hashes)>\(renderInlineHTML(content))</h\(hashes)>")
                i += 1
                continue
            }

            // Horizontal rule
            if trimmed == "---" || trimmed == "***" || trimmed == "___" {
                flushParagraph()
                html.append("<hr>")
                i += 1
                continue
            }

            // Blockquote
            if trimmed.hasPrefix(">") {
                flushParagraph()
                var quoteLines: [String] = []
                while i < lines.count && lines[i].trimmingCharacters(in: .whitespaces).hasPrefix(">") {
                    let q = lines[i].replacingOccurrences(of: #"^\s*>\s?"#, with: "", options: .regularExpression)
                    quoteLines.append(renderInlineHTML(q))
                    i += 1
                }
                html.append("<blockquote><p>\(quoteLines.joined(separator: "<br>"))</p></blockquote>")
                continue
            }

            // Unordered list
            if trimmed.range(of: #"^[-*+]\s+"#, options: .regularExpression) != nil {
                flushParagraph()
                var items: [String] = []
                while i < lines.count {
                    let t = lines[i].trimmingCharacters(in: .whitespaces)
                    guard let r = t.range(of: #"^[-*+]\s+"#, options: .regularExpression) else { break }
                    items.append("<li>\(renderInlineHTML(String(t[r.upperBound...])))</li>")
                    i += 1
                }
                html.append("<ul>\(items.joined())</ul>")
                continue
            }

            // Ordered list
            if trimmed.range(of: #"^\d+\.\s+"#, options: .regularExpression) != nil {
                flushParagraph()
                var items: [String] = []
                while i < lines.count {
                    let t = lines[i].trimmingCharacters(in: .whitespaces)
                    guard let r = t.range(of: #"^\d+\.\s+"#, options: .regularExpression) else { break }
                    items.append("<li>\(renderInlineHTML(String(t[r.upperBound...])))</li>")
                    i += 1
                }
                html.append("<ol>\(items.joined())</ol>")
                continue
            }

            paragraphBuffer.append(line)
            i += 1
        }
        flushParagraph()
        return html.joined(separator: "\n")
    }

    // MARK: - HTML DOM -> Markdown Recursive Renderer

    private static let ignoredTags: Set<String> = [
        "script", "style", "head", "meta", "link", "noscript", "template", "title", "svg"
    ]

    private static func renderChildren(
        of node: XMLNode,
        listDepth: Int,
        remoteImages: inout [String]
    ) -> String {
        guard let children = node.children else { return "" }
        var out = ""
        for child in children {
            out += renderNode(child, listDepth: listDepth, remoteImages: &remoteImages)
        }
        return out
    }

    private static func renderNode(
        _ node: XMLNode,
        listDepth: Int,
        remoteImages: inout [String]
    ) -> String {
        switch node.kind {
        case .text:
            let raw = node.stringValue ?? ""
            return collapseInlineWhitespace(raw)

        case .element:
            guard let el = node as? XMLElement else { return "" }
            let tag = (el.name ?? "").lowercased()
            if ignoredTags.contains(tag) { return "" }

            switch tag {
            case "h1", "h2", "h3", "h4", "h5", "h6":
                let level = Int(tag.dropFirst()) ?? 1
                let inner = cleanInlineBlock(renderChildren(of: el, listDepth: listDepth, remoteImages: &remoteImages))
                guard !inner.isEmpty else { return "" }
                return "\n\n\(String(repeating: "#", count: level)) \(inner)\n\n"

            case "p":
                let inner = cleanInlineBlock(renderChildren(of: el, listDepth: listDepth, remoteImages: &remoteImages))
                guard !inner.isEmpty else { return "" }
                return "\n\n\(inner)\n\n"

            case "div", "section", "article", "main", "header", "footer", "aside", "figure", "figcaption":
                let inner = renderChildren(of: el, listDepth: listDepth, remoteImages: &remoteImages)
                if inner.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "" }
                return "\n\(inner)\n"

            case "br":
                return "  \n"

            case "hr":
                return "\n\n---\n\n"

            case "strong", "b":
                let inner = renderChildren(of: el, listDepth: listDepth, remoteImages: &remoteImages).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !inner.isEmpty else { return "" }
                return "**\(inner)**"

            case "em", "i":
                let inner = renderChildren(of: el, listDepth: listDepth, remoteImages: &remoteImages).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !inner.isEmpty else { return "" }
                return "*\(inner)*"

            case "u", "ins":
                let inner = renderChildren(of: el, listDepth: listDepth, remoteImages: &remoteImages).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !inner.isEmpty else { return "" }
                return "<u>\(inner)</u>"

            case "del", "s", "strike":
                let inner = renderChildren(of: el, listDepth: listDepth, remoteImages: &remoteImages).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !inner.isEmpty else { return "" }
                return "~~\(inner)~~"

            case "mark":
                let inner = renderChildren(of: el, listDepth: listDepth, remoteImages: &remoteImages).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !inner.isEmpty else { return "" }
                return "==\(inner)=="

            case "code":
                // Handled by `pre` if inside a preformatted code block
                let rawCode = el.stringValue ?? ""
                let cleaned = rawCode.trimmingCharacters(in: .newlines)
                guard !cleaned.isEmpty else { return "" }
                if cleaned.contains("`") {
                    return "`` \(cleaned) ``"
                }
                return "`\(cleaned)`"

            case "pre":
                let codeEl = el.elements(forName: "code").first
                let lang = extractCodeLanguage(from: codeEl ?? el)
                let raw = (codeEl?.stringValue ?? el.stringValue ?? "")
                    .replacingOccurrences(of: "\r\n", with: "\n")
                    .trimmingCharacters(in: CharacterSet(charactersIn: "\n"))
                let fence = raw.contains("```") ? "~~~~" : "```"
                return "\n\n\(fence)\(lang)\n\(raw)\n\(fence)\n\n"

            case "blockquote":
                let inner = normalizeMarkdownOutput(renderChildren(of: el, listDepth: listDepth, remoteImages: &remoteImages))
                guard !inner.isEmpty else { return "" }
                let quoted = inner.components(separatedBy: "\n").map { $0.isEmpty ? ">" : "> \($0)" }.joined(separator: "\n")
                return "\n\n\(quoted)\n\n"

            case "a":
                let href = (el.attribute(forName: "href")?.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let inner = cleanInlineBlock(renderChildren(of: el, listDepth: listDepth, remoteImages: &remoteImages))
                guard !href.isEmpty, !href.lowercased().hasPrefix("javascript:") else { return inner }
                let label = inner.isEmpty ? href : inner
                if label == href {
                    return "[\(label)](\(href))"
                }
                return "[\(label)](\(href))"

            case "img":
                let src = (el.attribute(forName: "src")?.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard !src.isEmpty else { return "" }
                let alt = (el.attribute(forName: "alt")?.stringValue ?? "")
                    .replacingOccurrences(of: "\n", with: " ")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if src.lowercased().hasPrefix("http://") || src.lowercased().hasPrefix("https://") {
                    remoteImages.append(src)
                }
                return "![\(alt)](\(src))"

            case "ul":
                return renderList(el, ordered: false, listDepth: listDepth, remoteImages: &remoteImages)

            case "ol":
                return renderList(el, ordered: true, listDepth: listDepth, remoteImages: &remoteImages)

            case "table":
                let mdTable = renderHTMLTable(el, remoteImages: &remoteImages)
                guard !mdTable.isEmpty else { return "" }
                return "\n\n\(mdTable)\n\n"

            case "span":
                let isMark = el.attribute(forName: "data-maki-mark")?.stringValue == "1"
                let inner = renderChildren(of: el, listDepth: listDepth, remoteImages: &remoteImages)
                guard !inner.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return inner }
                if isMark {
                    return "==\(inner.trimmingCharacters(in: .whitespacesAndNewlines))=="
                }
                // Check common inline styles (bold / italic / strikethrough / underline) from Word/Notion/Feishu
                let style = (el.attribute(forName: "style")?.stringValue ?? "").lowercased()
                var wrapped = inner
                if style.contains("font-weight:bold") || style.contains("font-weight: bold") ||
                   style.contains("font-weight:700") || style.contains("font-weight: 700") ||
                   style.contains("font-weight:600") || style.contains("font-weight: 600") {
                    wrapped = "**\(wrapped.trimmingCharacters(in: .whitespaces))**"
                }
                if style.contains("font-style:italic") || style.contains("font-style: italic") {
                    wrapped = "*\(wrapped.trimmingCharacters(in: .whitespaces))*"
                }
                if style.contains("line-through") {
                    wrapped = "~~\(wrapped.trimmingCharacters(in: .whitespaces))~~"
                }
                return wrapped

            default:
                return renderChildren(of: el, listDepth: listDepth, remoteImages: &remoteImages)
            }

        default:
            return ""
        }
    }

    private static func renderList(
        _ listEl: XMLElement,
        ordered: Bool,
        listDepth: Int,
        remoteImages: inout [String]
    ) -> String {
        let indent = String(repeating: "  ", count: listDepth)
        let children = listEl.children ?? []
        var lines: [String] = []
        var orderCounter = Int(listEl.attribute(forName: "start")?.stringValue ?? "") ?? 1

        for child in children {
            guard let li = child as? XMLElement, (li.name ?? "").lowercased() == "li" else { continue }

            // Check for task list checkbox input
            var checkboxPrefix: String?
            var nonNestedParts: [String] = []
            var nestedBlocks: [String] = []

            for sub in li.children ?? [] {
                if let subEl = sub as? XMLElement {
                    let subTag = (subEl.name ?? "").lowercased()
                    if subTag == "input",
                       (subEl.attribute(forName: "type")?.stringValue ?? "").lowercased() == "checkbox" {
                        let isChecked = subEl.attribute(forName: "checked") != nil
                        checkboxPrefix = isChecked ? "[x] " : "[ ] "
                        continue
                    }
                    if subTag == "ul" || subTag == "ol" {
                        let nested = renderList(
                            subEl,
                            ordered: subTag == "ol",
                            listDepth: listDepth + 1,
                            remoteImages: &remoteImages
                        ).trimmingCharacters(in: CharacterSet(charactersIn: "\n"))
                        if !nested.isEmpty {
                            nestedBlocks.append(nested)
                        }
                        continue
                    }
                }
                nonNestedParts.append(renderNode(sub, listDepth: listDepth + 1, remoteImages: &remoteImages))
            }

            let itemText = cleanInlineBlock(nonNestedParts.joined())
            let marker: String
            if let cb = checkboxPrefix {
                marker = "- \(cb)"
            } else if ordered {
                marker = "\(orderCounter). "
                orderCounter += 1
            } else {
                marker = "- "
            }

            if !itemText.isEmpty || nestedBlocks.isEmpty {
                lines.append("\(indent)\(marker)\(itemText)")
            }
            for nb in nestedBlocks {
                lines.append(nb)
            }
        }

        guard !lines.isEmpty else { return "" }
        let block = lines.joined(separator: "\n")
        return listDepth == 0 ? "\n\n\(block)\n\n" : "\n\(block)"
    }

    private static func renderHTMLTable(
        _ tableEl: XMLElement,
        remoteImages: inout [String]
    ) -> String {
        let trNodes = (try? tableEl.nodes(forXPath: ".//tr"))?.compactMap { $0 as? XMLElement } ?? []
        guard !trNodes.isEmpty else { return "" }

        var allRows: [[String]] = []
        var alignments: [TableColumnAlignment] = []

        for (rowIdx, tr) in trNodes.enumerated() {
            let cells = (tr.children ?? []).compactMap { $0 as? XMLElement }.filter {
                let n = ($0.name ?? "").lowercased()
                return n == "th" || n == "td"
            }
            guard !cells.isEmpty else { continue }
            var rowText: [String] = []
            for (colIdx, cell) in cells.enumerated() {
                let text = cleanInlineBlock(renderChildren(of: cell, listDepth: 0, remoteImages: &remoteImages))
                    .replacingOccurrences(of: "\n", with: "<br>")
                rowText.append(text)
                if rowIdx == 0 {
                    alignments.append(extractAlignment(from: cell))
                } else if colIdx >= alignments.count {
                    alignments.append(extractAlignment(from: cell))
                }
            }
            allRows.append(rowText)
        }

        guard !allRows.isEmpty else { return "" }
        let headers = allRows[0]
        let body = allRows.count > 1 ? Array(allRows.dropFirst()) : [Array(repeating: "", count: headers.count)]
        let table = MarkdownTable(headers: headers, alignments: alignments, rows: body)
        return MarkdownTableEngine.serialize(table, alignColumns: true)
    }

    private static func extractAlignment(from cell: XMLElement) -> TableColumnAlignment {
        let alignAttr = (cell.attribute(forName: "align")?.stringValue ?? "").lowercased()
        let styleAttr = (cell.attribute(forName: "style")?.stringValue ?? "").lowercased()
        if alignAttr == "center" || styleAttr.contains("text-align:center") || styleAttr.contains("text-align: center") {
            return .center
        }
        if alignAttr == "right" || styleAttr.contains("text-align:right") || styleAttr.contains("text-align: right") {
            return .right
        }
        return .left
    }

    private static func extractCodeLanguage(from el: XMLElement) -> String {
        let cls = el.attribute(forName: "class")?.stringValue ?? ""
        for token in cls.split(whereSeparator: \.isWhitespace) {
            let s = String(token)
            if s.hasPrefix("language-") { return String(s.dropFirst("language-".count)) }
            if s.hasPrefix("lang-") { return String(s.dropFirst("lang-".count)) }
        }
        if let dataLang = el.attribute(forName: "data-language")?.stringValue, !dataLang.isEmpty {
            return dataLang
        }
        return ""
    }

    private static func collapseInlineWhitespace(_ raw: String) -> String {
        guard !raw.isEmpty else { return "" }
        let replaced = raw
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .replacingOccurrences(of: #"[\t\r\n]+"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #" {2,}"#, with: " ", options: .regularExpression)
        return replaced
    }

    private static func cleanInlineBlock(_ raw: String) -> String {
        raw
            .replacingOccurrences(of: #"[ \t]+\n"#, with: "\n", options: .regularExpression)
            .replacingOccurrences(of: #"\n[ \t]+"#, with: "\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func normalizeMarkdownOutput(_ raw: String) -> String {
        raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: #"[ \t]+\n"#, with: "\n", options: .regularExpression)
            .replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func isOnlySingleImageMarkdown(_ markdown: String) -> Bool {
        let trimmed = markdown.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.range(of: #"^!\[[^\]]*\]\([^)]+\)$"#, options: .regularExpression) != nil
    }

    // MARK: - Markdown -> HTML Helpers

    private static func renderTableHTML(_ table: MarkdownTable) -> String {
        let ths = table.headers.enumerated().map { idx, text -> String in
            let align = table.alignments[idx].rawValue
            return "<th style=\"text-align:\(align)\">\(renderInlineHTML(text))</th>"
        }.joined()
        let trs = table.rows.map { row -> String in
            let tds = row.enumerated().map { idx, text -> String in
                let align = table.alignments[idx].rawValue
                return "<td style=\"text-align:\(align)\">\(renderInlineHTML(text))</td>"
            }.joined()
            return "<tr>\(tds)</tr>"
        }.joined()
        return "<table><thead><tr>\(ths)</tr></thead><tbody>\(trs)</tbody></table>"
    }

    private static func renderInlineHTML(_ raw: String) -> String {
        var s = escapeHTML(raw)
        // Restore explicit <u> tags
        s = s.replacingOccurrences(of: "&lt;u&gt;", with: "<u>")
        s = s.replacingOccurrences(of: "&lt;/u&gt;", with: "</u>")
        let rules: [(String, String)] = [
            (#"!\[([^\]]*)\]\(([^)]+)\)"#, "<img src=\"$2\" alt=\"$1\">"),
            (#"\[([^\]]+)\]\(([^)]+)\)"#, "<a href=\"$2\">$1</a>"),
            (#"`([^`]+)`"#, "<code>$1</code>"),
            (#"\*\*([^\*]+)\*\*"#, "<strong>$1</strong>"),
            (#"==([^=]+)=="#, "<mark>$1</mark>"),
            (#"~~([^~]+)~~"#, "<del>$1</del>"),
            (#"(?<!\*)\*([^\*]+)\*(?!\*)"#, "<em>$1</em>")
        ]
        for (pattern, replacement) in rules {
            s = s.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
        }
        return s
    }

    private static func encodeNonASCIIAsNumericEntities(_ raw: String) -> String {
        var out = ""
        out.reserveCapacity(raw.utf8.count)
        for scalar in raw.unicodeScalars {
            if scalar.value <= 0x7F {
                out.unicodeScalars.append(scalar)
            } else {
                out += "&#x\(String(scalar.value, radix: 16));"
            }
        }
        return out
    }

    private static func escapeHTML(_ raw: String) -> String {
        raw
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}
