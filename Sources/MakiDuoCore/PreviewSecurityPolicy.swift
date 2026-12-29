import Foundation

public enum PreviewSecurityPolicy {
    public static let allowedImageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "gif", "webp", "svg",
        "heic", "heif", "bmp", "tiff", "tif", "ico", "avif"
    ]

    private static let highRiskLocalExtensions: Set<String> = [
        "app", "command", "tool", "terminal", "sh", "zsh", "bash", "csh", "ksh",
        "applescript", "scpt", "scptd", "workflow", "action", "pkg", "mpkg", "dmg",
        "jar", "py", "rb", "pl", "js", "webloc", "inetloc", "fileloc"
    ]

    private static let sensitiveDotComponentNames: Set<String> = [
        ".ssh", ".gnupg", ".aws", ".kube", ".docker", ".config",
        ".netrc", ".npmrc", ".pypirc", ".git-credentials", ".env"
    ]

    /// Computes the set of allowed root directories for resolving local preview images for a document.
    /// Includes `baseDirectoryURL`, `additionalDirectories` (such as untitled staging), and an enclosing
    /// Git workspace root if one exists strictly below the user's home directory.
    public static func allowedImageRoots(
        baseDirectoryURL: URL?,
        additionalDirectories: [URL] = []
    ) -> [URL] {
        var roots: [URL] = []
        let homePath = canonicalDirectoryPath(FileManager.default.homeDirectoryForCurrentUser)

        func appendIfSafe(_ url: URL) {
            let resolved = url.standardizedFileURL.resolvingSymlinksInPath()
            let path = resolved.path
            guard path != "/", path != "/Users", path != "/System", path != "/Library",
                  path != "/etc", path != "/private/etc", path != "/var", path != "/private/var" else {
                return
            }
            if !roots.contains(where: { $0.path == path }) {
                roots.append(resolved)
            }
        }

        if let baseDirectoryURL {
            appendIfSafe(baseDirectoryURL)
            if let gitRoot = enclosingGitWorkspaceRoot(startingAt: baseDirectoryURL, stoppingBeforePath: homePath) {
                appendIfSafe(gitRoot)
            }
        }

        for extra in additionalDirectories {
            appendIfSafe(extra)
        }

        return roots
    }

    /// Safely resolves a Markdown image path against allowed root directories, enforcing:
    /// 1. No dangerous URI schemes or null bytes.
    /// 2. Symlink resolution stays strictly inside one of the allowed root directories.
    /// 3. No sensitive dot-directories (`.ssh`, `.aws`, `.gnupg`, etc.).
    /// 4. Recognized image file extension.
    public static func resolveScopedLocalImageURL(
        rawPath: String,
        baseDirectoryURL: URL?,
        additionalAllowedDirectories: [URL] = []
    ) -> URL? {
        let trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("\0") else { return nil }

        // Reject URI schemes except file://
        var workingPath = trimmed
        if let schemeRange = workingPath.range(of: #"^[a-zA-Z][a-zA-Z0-9+.-]*:"#, options: .regularExpression) {
            let scheme = workingPath[schemeRange].dropLast().lowercased()
            if scheme == "file", let fileURL = URL(string: workingPath), fileURL.isFileURL {
                workingPath = fileURL.path
            } else {
                return nil
            }
        } else {
            // Strip query or fragment suffixes (`./diagram.png?v=2#light`)
            if let qIdx = workingPath.firstIndex(where: { $0 == "?" || $0 == "#" }) {
                workingPath = String(workingPath[..<qIdx])
            }
            workingPath = workingPath.removingPercentEncoding ?? workingPath
        }

        guard !workingPath.isEmpty else { return nil }

        let roots = allowedImageRoots(
            baseDirectoryURL: baseDirectoryURL,
            additionalDirectories: additionalAllowedDirectories
        )
        guard !roots.isEmpty else { return nil }

        let candidate: URL
        if workingPath.hasPrefix("/") {
            candidate = URL(fileURLWithPath: workingPath)
        } else if workingPath.hasPrefix("~/") {
            candidate = URL(fileURLWithPath: (workingPath as NSString).expandingTildeInPath)
        } else if let baseDirectoryURL {
            candidate = baseDirectoryURL.appendingPathComponent(workingPath)
        } else {
            candidate = roots[0].appendingPathComponent(workingPath)
        }

        let resolved = candidate.standardizedFileURL.resolvingSymlinksInPath()
        let ext = resolved.pathExtension.lowercased()
        guard allowedImageExtensions.contains(ext) else {
            return nil
        }

        for component in resolved.pathComponents {
            if sensitiveDotComponentNames.contains(component.lowercased()) {
                return nil
            }
        }

        let resolvedPath = resolved.path
        let isInsideAllowedRoot = roots.contains { root in
            let prefix = canonicalDirectoryPath(root)
            return resolvedPath.hasPrefix(prefix)
        }
        guard isInsideAllowedRoot else {
            return nil
        }

        return resolved
    }

    /// Verifies that loaded bytes match a recognized image header so renamed non-image files
    /// (e.g. a secret key renamed to `key.png`) are never served or inlined into exports.
    public static func isValidImagePayload(_ data: Data, fileExtension: String) -> Bool {
        guard !data.isEmpty else { return false }
        let ext = fileExtension.lowercased()
        let bytes = [UInt8](data.prefix(64))

        switch ext {
        case "png":
            return bytes.count >= 8 && Array(bytes.prefix(8)) == [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
        case "jpg", "jpeg":
            return bytes.count >= 3 && bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF
        case "gif":
            return bytes.count >= 6 && (
                Array(bytes.prefix(6)) == Array("GIF87a".utf8) ||
                Array(bytes.prefix(6)) == Array("GIF89a".utf8)
            )
        case "webp":
            return bytes.count >= 12 &&
                Array(bytes[0..<4]) == Array("RIFF".utf8) &&
                Array(bytes[8..<12]) == Array("WEBP".utf8)
        case "bmp":
            return bytes.count >= 2 && bytes[0] == 0x42 && bytes[1] == 0x4D
        case "tiff", "tif":
            return bytes.count >= 4 && (
                Array(bytes.prefix(4)) == [0x49, 0x49, 0x2A, 0x00] ||
                Array(bytes.prefix(4)) == [0x4D, 0x4D, 0x00, 0x2A]
            )
        case "ico":
            return bytes.count >= 4 && Array(bytes.prefix(4)) == [0x00, 0x00, 0x01, 0x00]
        case "heic", "heif", "avif":
            return bytes.count >= 12 && Array(bytes[4..<8]) == Array("ftyp".utf8)
        case "svg":
            // Decode full UTF-8 document (never slicing mid-multibyte scalar!) and verify XML prolog + root <svg> element;
            // any <script> / <foreignObject> / inline handlers are stripped downstream by sanitizeSVGData(_:).
            guard let fullText = String(data: data, encoding: .utf8) else { return false }
            let svgPrologPattern = #"^\u{FEFF}?(?:\s|<!--[\s\S]*?-->|<\?[\s\S]*?\?>|<!DOCTYPE\s+svg\b(?:[^>\[]|\[[\s\S]*?\])*>)*<svg\b"#
            return fullText.range(of: svgPrologPattern, options: [.regularExpression, .caseInsensitive]) != nil
        default:
            return false
        }
    }

    /// Sanitizes raw SVG bytes by rejecting or stripping embedded `<script>` / `foreignObject` / inline `on*` handlers.
    public static func sanitizeSVGData(_ data: Data) -> Data? {
        guard var svg = String(data: data, encoding: .utf8) else { return nil }
        let lower = svg.lowercased()
        guard lower.contains("<svg") else { return nil }

        // Remove <script>...</script> and <foreignObject>...</foreignObject> blocks
        svg = svg.replacingOccurrences(
            of: #"<script\b[^>]*>[\s\S]*?</script>"#,
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )
        svg = svg.replacingOccurrences(
            of: #"<script\b[^>]*/?>"#,
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )
        svg = svg.replacingOccurrences(
            of: #"<foreignObject\b[^>]*>[\s\S]*?</foreignObject>"#,
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )
        // Remove inline on*="..." / on*='...' / on*=unquoted event handlers
        svg = svg.replacingOccurrences(
            of: #"\s+on[a-zA-Z0-9_-]+\s*=\s*(?:"[^"]*"|'[^']*'|[^\s>]+)"#,
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )
        // Neutralize javascript: / data:text/html in href / xlink:href
        svg = svg.replacingOccurrences(
            of: #"((?:xlink:)?href\s*=\s*["'])\s*(?:javascript:|vbscript:|data:text/html)[^"']*(['"])"#,
            with: "$1#$2",
            options: [.regularExpression, .caseInsensitive]
        )
        return svg.data(using: .utf8)
    }

    /// Classifies whether a non-Markdown local URL is an application, script, installer, or executable binary.
    public static func isHighRiskLocalTarget(_ url: URL) -> Bool {
        let resolved = url.standardizedFileURL.resolvingSymlinksInPath()
        let ext = resolved.pathExtension.lowercased()
        if highRiskLocalExtensions.contains(ext) {
            return true
        }
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: resolved.path, isDirectory: &isDir) {
            if isDir.boolValue {
                // `.app`, `.workflow`, `.scptd`, `.pkg` bundles are caught by extension above; plain folders open in Finder
                return false
            }
            if FileManager.default.isExecutableFile(atPath: resolved.path) {
                return true
            }
        }
        return false
    }

    private static func canonicalDirectoryPath(_ url: URL) -> String {
        let p = url.standardizedFileURL.resolvingSymlinksInPath().path
        return p.hasSuffix("/") ? p : (p + "/")
    }

    private static func enclosingGitWorkspaceRoot(startingAt directoryURL: URL, stoppingBeforePath stopPrefix: String) -> URL? {
        var current = directoryURL.standardizedFileURL.resolvingSymlinksInPath()
        let cleanStop = stopPrefix.hasSuffix("/") ? String(stopPrefix.dropLast()) : stopPrefix

        for _ in 0..<12 {
            let path = current.path
            if path.isEmpty || path == "/" || path == "/Users" || path == cleanStop {
                break
            }
            let gitEntry = current.appendingPathComponent(".git").path
            if FileManager.default.fileExists(atPath: gitEntry) {
                return current
            }
            let parent = current.deletingLastPathComponent()
            if parent.path == path {
                break
            }
            current = parent
        }
        return nil
    }
}
