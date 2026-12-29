import Foundation

public enum LinkRouteAction: Equatable, Sendable {
    /// Scroll to an in-document heading anchor (`#section-slug`)
    case scrollToAnchor(String)
    /// Open an existing local Markdown file (`targetURL`) with an optional `#anchor`
    case openMarkdownDocument(url: URL, anchor: String?)
    /// Offer to create & open a non-existent relative Markdown file
    case promptCreateMarkdownDocument(url: URL)
    /// Open another local file or directory in macOS Finder / default application
    case openLocalFileWithSystem(url: URL)
    /// Open an external web or mail URL in default browser
    case openExternalURL(url: URL)
    /// Unresolvable or empty link
    case ignore
}

public enum LocalLinkRouter {
    private static let markdownExtensions: Set<String> = ["md", "markdown", "mdown", "mkd"]

    public static func resolve(href: String, baseDirectoryURL: URL) -> LinkRouteAction {
        let trimmed = href.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .ignore }

        // 1. Pure in-document anchor `#heading`
        if trimmed.hasPrefix("#") {
            let slug = String(trimmed.dropFirst()).removingPercentEncoding ?? String(trimmed.dropFirst())
            return slug.isEmpty ? .ignore : .scrollToAnchor(slug)
        }

        // 2. External schemes (`http`, `https`, `mailto`, `file`); block all other schemes (`javascript:`, `data:`, etc.)
        if let schemeRange = trimmed.range(of: #"^[a-zA-Z][a-zA-Z0-9+.-]*:"#, options: .regularExpression) {
            let scheme = trimmed[schemeRange].dropLast().lowercased()
            if scheme == "http" || scheme == "https" || scheme == "mailto" {
                if let url = URL(string: trimmed) {
                    return .openExternalURL(url: url)
                }
                return .ignore
            }
            if scheme == "file", let fileURL = URL(string: trimmed), fileURL.isFileURL {
                return classifyLocalURL(fileURL.standardizedFileURL, anchor: fileURL.fragment)
            }
            return .ignore
        }

        // 3. Relative or absolute local path (possibly with `#anchor` fragment, e.g. `./api.md#auth`)
        let parts = trimmed.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
        let rawPath = String(parts[0]).removingPercentEncoding ?? String(parts[0])
        let anchor: String? = parts.count > 1 && !parts[1].isEmpty
            ? (String(parts[1]).removingPercentEncoding ?? String(parts[1]))
            : nil

        guard !rawPath.isEmpty else {
            if let anchor { return .scrollToAnchor(anchor) }
            return .ignore
        }

        let resolvedURL: URL
        if rawPath.hasPrefix("/") {
            resolvedURL = URL(fileURLWithPath: rawPath).standardizedFileURL
        } else if rawPath.hasPrefix("~/") {
            let expanded = (rawPath as NSString).expandingTildeInPath
            resolvedURL = URL(fileURLWithPath: expanded).standardizedFileURL
        } else {
            resolvedURL = baseDirectoryURL.appendingPathComponent(rawPath).standardizedFileURL
        }

        return classifyLocalURL(resolvedURL, anchor: anchor)
    }

    private static func classifyLocalURL(_ url: URL, anchor: String?) -> LinkRouteAction {
        let ext = url.pathExtension.lowercased()
        let exists = FileManager.default.fileExists(atPath: url.path)

        if markdownExtensions.contains(ext) {
            if exists {
                return .openMarkdownDocument(url: url, anchor: anchor)
            } else {
                return .promptCreateMarkdownDocument(url: url)
            }
        }

        if exists {
            return .openLocalFileWithSystem(url: url)
        }

        // Extensionless relative wiki-style link `./chapter2` -> check if `chapter2.md` exists!
        if ext.isEmpty {
            let mdCandidate = url.appendingPathExtension("md")
            if FileManager.default.fileExists(atPath: mdCandidate.path) {
                return .openMarkdownDocument(url: mdCandidate, anchor: anchor)
            }
            return .promptCreateMarkdownDocument(url: mdCandidate)
        }

        return .openLocalFileWithSystem(url: url)
    }
}
