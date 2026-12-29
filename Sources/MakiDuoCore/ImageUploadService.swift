import Foundation

public enum ImageUploadProvider: String, CaseIterable, Identifiable, Codable, Sendable {
    case none = "none"
    case picGoHTTP = "picgo_http"
    case customCommand = "custom_command"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .none: return L10n.tr("image_upload.provider.none")
        case .picGoHTTP: return L10n.tr("image_upload.provider.picgo")
        case .customCommand: return L10n.tr("image_upload.provider.custom")
        }
    }
}

public struct ImageUploadConfig: Codable, Equatable, Sendable {
    public var provider: ImageUploadProvider
    public var picGoEndpoint: String
    public var customCommandTemplate: String
    public var keepLocalCopyOnUpload: Bool

    public init(
        provider: ImageUploadProvider = .none,
        picGoEndpoint: String = "http://127.0.0.1:36677/upload",
        customCommandTemplate: String = "/opt/homebrew/bin/picgo upload {{filePath}}",
        keepLocalCopyOnUpload: Bool = true
    ) {
        self.provider = provider
        self.picGoEndpoint = picGoEndpoint
        self.customCommandTemplate = customCommandTemplate
        self.keepLocalCopyOnUpload = keepLocalCopyOnUpload
    }

    public static let `default` = ImageUploadConfig()

    public var isUploadEnabled: Bool {
        provider != .none
    }
}

public enum ImageUploadError: LocalizedError, Sendable {
    case disabled
    case invalidEndpoint(String)
    case httpFailure(Int, String)
    case missingURLInResponse(String)
    case commandEmpty
    case commandFailed(Int32, String)

    public var errorDescription: String? {
        switch self {
        case .disabled:
            return L10n.tr("image_upload.error.disabled")
        case .invalidEndpoint(let raw):
            return L10n.tr("image_upload.error.invalid_endpoint", raw)
        case .httpFailure(let status, let body):
            return L10n.tr("image_upload.error.http_failure", status, String(body.prefix(120)))
        case .missingURLInResponse(let detail):
            return L10n.tr("image_upload.error.missing_url", String(detail.prefix(120)))
        case .commandEmpty:
            return L10n.tr("image_upload.error.command_empty")
        case .commandFailed(let code, let stderr):
            return L10n.tr("image_upload.error.command_failed", Int(code), String(stderr.prefix(140)))
        }
    }
}

public struct MarkdownImageReference: Equatable, Sendable {
    public let fullRange: NSRange
    public let destinationRange: NSRange
    public let altText: String
    public let destination: String
    public let isRemote: Bool

    public init(
        fullRange: NSRange,
        destinationRange: NSRange = NSRange(location: 0, length: 0),
        altText: String,
        destination: String,
        isRemote: Bool
    ) {
        self.fullRange = fullRange
        self.destinationRange = destinationRange
        self.altText = altText
        self.destination = destination
        self.isRemote = isRemote
    }
}

public enum ImageUploadService {
    private static let markdownImageRegex = try! NSRegularExpression(pattern: #"!\[([^\]]*)\]\(([^)\s]+)(?:\s+(?:"[^"]*"|'[^']*'))?\)"#)
    private static let markdownLinkOrImageRegex = try! NSRegularExpression(pattern: #"!?\[[^\]]*\]\(\s*<?([^)>\s]+)>?(?:\s+(?:"[^"]*"|'[^']*'))?\s*\)"#)
    private static let htmlSrcOrHrefRegex = try! NSRegularExpression(pattern: #"\b(?:src|href)\s*=\s*(?:"([^"]+)"|'([^']+)')"#, options: [.caseInsensitive])
    private static let httpURLRegex = try! NSRegularExpression(pattern: #"https?://[^\s"'<>)\]]+"#)

    /// Uploads a local image file according to `ImageUploadConfig` and returns the remote URL string.
    public static func upload(
        localFileURL: URL,
        config: ImageUploadConfig
    ) async throws -> String {
        switch config.provider {
        case .none:
            throw ImageUploadError.disabled
        case .picGoHTTP:
            return try await uploadViaPicGoHTTP(localFileURL: localFileURL, endpoint: config.picGoEndpoint)
        case .customCommand:
            return try await uploadViaCustomCommand(localFileURL: localFileURL, template: config.customCommandTemplate)
        }
    }

    /// Parses standard PicGo / PicList JSON response (`{"success":true,"result":["https://..."]}`).
    public static func parsePicGoResponse(_ data: Data) throws -> String {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            let raw = String(data: data, encoding: .utf8) ?? ""
            if let extracted = extractFirstHTTPURL(from: raw) {
                return extracted
            }
            throw ImageUploadError.missingURLInResponse(raw)
        }
        if let resultArr = obj["result"] as? [String], let first = resultArr.first, !first.isEmpty {
            return first
        }
        if let resultStr = obj["result"] as? String, !resultStr.isEmpty {
            return resultStr
        }
        if let msg = obj["message"] as? String {
            throw ImageUploadError.missingURLInResponse(msg)
        }
        throw ImageUploadError.missingURLInResponse(String(data: data, encoding: .utf8) ?? "")
    }

    /// Extracts the last HTTP(S) URL from stdout (PicGo CLI / custom scripts often print logs then the final URL).
    public static func extractUploadedURL(from stdout: String) -> String? {
        let ns = stdout as NSString
        let matches = httpURLRegex.matches(in: stdout, range: NSRange(location: 0, length: ns.length))
        guard let last = matches.last else { return nil }
        return ns.substring(with: last.range)
    }

    private static func extractFirstHTTPURL(from text: String) -> String? {
        let ns = text as NSString
        guard let match = httpURLRegex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else {
            return nil
        }
        return ns.substring(with: match.range)
    }

    private static func uploadViaPicGoHTTP(localFileURL: URL, endpoint: String) async throws -> String {
        let trimmed = endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), url.scheme == "http" || url.scheme == "https" else {
            throw ImageUploadError.invalidEndpoint(trimmed)
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let payload: [String: Any] = ["list": [localFileURL.path]]
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw ImageUploadError.httpFailure(http.statusCode, body)
        }
        return try parsePicGoResponse(data)
    }

    private static func uploadViaCustomCommand(localFileURL: URL, template: String) async throws -> String {
        let trimmed = template.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw ImageUploadError.commandEmpty
        }

        let escapedPath = shellEscape(localFileURL.path)
        let commandString: String
        if trimmed.contains("{{filePath}}") {
            commandString = trimmed.replacingOccurrences(of: "{{filePath}}", with: escapedPath)
        } else {
            commandString = "\(trimmed) \(escapedPath)"
        }

        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/bin/zsh")
                proc.arguments = ["-lc", commandString]

                let outPipe = Pipe()
                let errPipe = Pipe()
                proc.standardOutput = outPipe
                proc.standardError = errPipe

                do {
                    try proc.run()
                    proc.waitUntilExit()
                    let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
                    let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                    let stdout = String(data: outData, encoding: .utf8) ?? ""
                    let stderr = String(data: errData, encoding: .utf8) ?? ""

                    guard proc.terminationStatus == 0 else {
                        continuation.resume(throwing: ImageUploadError.commandFailed(proc.terminationStatus, stderr.isEmpty ? stdout : stderr))
                        return
                    }

                    if let url = extractUploadedURL(from: stdout) {
                        continuation.resume(returning: url)
                    } else {
                        continuation.resume(throwing: ImageUploadError.missingURLInResponse(stdout))
                    }
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private static func shellEscape(_ path: String) -> String {
        "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// Scans all Markdown image references `![alt](dest)` outside fenced code blocks.
    public static func findImageReferences(in markdown: String) -> [MarkdownImageReference] {
        let ns = markdown as NSString
        var refs: [MarkdownImageReference] = []

        // Build fenced code block ranges to ignore
        let analysis = MarkdownAnalyzer.analyze(markdown)
        let fencedRanges: [NSRange] = analysis.tokens.compactMap { tok in
            if case .fencedCodeBlock = tok.kind { return tok.range }
            return nil
        }

        let matches = markdownImageRegex.matches(in: markdown, range: NSRange(location: 0, length: ns.length))
        for m in matches {
            let fullRange = m.range
            if fencedRanges.contains(where: { NSLocationInRange(fullRange.location, $0) }) {
                continue
            }
            let alt = ns.substring(with: m.range(at: 1))
            let destRange = m.range(at: 2)
            let dest = ns.substring(with: destRange)
            let lower = dest.lowercased()
            let isRemote = lower.hasPrefix("http://") || lower.hasPrefix("https://")
            refs.append(MarkdownImageReference(
                fullRange: fullRange,
                destinationRange: destRange,
                altText: alt,
                destination: dest,
                isRemote: isRemote
            ))
        }
        return refs
    }

    /// Replaces matching destinations inside parsed Markdown image references while preserving optional titles
    /// (e.g. `![alt](path.png "caption")`) and ignoring fenced code blocks.
    public static func replaceImageDestination(
        in markdown: String,
        from oldDestination: String,
        to newDestination: String
    ) -> (updatedMarkdown: String, replacedCount: Int) {
        guard !oldDestination.isEmpty, oldDestination != newDestination else {
            return (markdown, 0)
        }
        let matching = findImageReferences(in: markdown).filter { $0.destination == oldDestination }
        guard !matching.isEmpty else {
            return (markdown, 0)
        }
        let mutable = NSMutableString(string: markdown)
        for ref in matching.reversed() {
            guard ref.destinationRange.location >= 0,
                  NSMaxRange(ref.destinationRange) <= mutable.length else { continue }
            mutable.replaceCharacters(in: ref.destinationRange, with: newDestination)
        }
        return (mutable as String, matching.count)
    }

    /// Resolves a Markdown/HTML local file destination relative to `baseDirectoryURL`.
    public static func resolveLocalFileURL(destination: String, baseDirectoryURL: URL) -> URL? {
        let trimmed = destination.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let lower = trimmed.lowercased()
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") || lower.hasPrefix("mailto:") || lower.hasPrefix("data:") || trimmed.hasPrefix("#") {
            return nil
        }
        // Strip optional query / fragment
        let withoutFragment = trimmed.split(separator: "#", maxSplits: 1).first.map(String.init) ?? trimmed
        let withoutQuery = withoutFragment.split(separator: "?", maxSplits: 1).first.map(String.init) ?? withoutFragment
        guard !withoutQuery.isEmpty else { return nil }
        let decoded = withoutQuery.removingPercentEncoding ?? withoutQuery
        if decoded.hasPrefix("/") || decoded.hasPrefix("~/") {
            return URL(fileURLWithPath: (decoded as NSString).expandingTildeInPath).standardizedFileURL
        }
        return baseDirectoryURL.appendingPathComponent(decoded).standardizedFileURL
    }

    /// Returns `true` if `markdown` (outside fenced code blocks) still contains any Markdown link/image
    /// or HTML `src`/`href` pointing to `targetFileURL`.
    public static func hasRemainingLocalReference(
        in markdown: String,
        toLocalFileURL targetFileURL: URL,
        baseDirectoryURL: URL
    ) -> Bool {
        let ns = markdown as NSString
        guard ns.length > 0 else { return false }
        let targetStandardized = targetFileURL.standardizedFileURL

        let analysis = MarkdownAnalyzer.analyze(markdown)
        let fencedRanges: [NSRange] = analysis.tokens.compactMap { tok in
            if case .fencedCodeBlock = tok.kind { return tok.range }
            return nil
        }
        let fullRange = NSRange(location: 0, length: ns.length)

        for match in markdownLinkOrImageRegex.matches(in: markdown, range: fullRange) {
            if fencedRanges.contains(where: { NSLocationInRange(match.range.location, $0) }) { continue }
            let dest = ns.substring(with: match.range(at: 1))
            if let resolved = resolveLocalFileURL(destination: dest, baseDirectoryURL: baseDirectoryURL),
               resolved == targetStandardized {
                return true
            }
        }

        for match in htmlSrcOrHrefRegex.matches(in: markdown, range: fullRange) {
            if fencedRanges.contains(where: { NSLocationInRange(match.range.location, $0) }) { continue }
            let r1 = match.range(at: 1)
            let r2 = match.range(at: 2)
            let dest = r1.location != NSNotFound ? ns.substring(with: r1) : ns.substring(with: r2)
            if let resolved = resolveLocalFileURL(destination: dest, baseDirectoryURL: baseDirectoryURL),
               resolved == targetStandardized {
                return true
            }
        }

        return false
    }

    /// Downloads a remote image URL and returns raw bytes plus inferred file extension.
    public static func downloadRemoteImage(urlString: String) async throws -> (Data, String) {
        guard let url = URL(string: urlString),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            throw ImageUploadError.invalidEndpoint(urlString)
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 25
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw ImageUploadError.httpFailure(http.statusCode, urlString)
        }
        let ext = inferImageExtension(from: url, mimeType: response.mimeType)
        return (data, ext)
    }

    public static func inferImageExtension(from url: URL, mimeType: String?) -> String {
        if let mime = mimeType?.lowercased() {
            if mime.contains("jpeg") || mime.contains("jpg") { return "jpg" }
            if mime.contains("webp") { return "webp" }
            if mime.contains("gif") { return "gif" }
            if mime.contains("svg") { return "svg" }
            if mime.contains("png") { return "png" }
        }
        let pathExt = url.pathExtension.lowercased()
        if ["png", "jpg", "jpeg", "gif", "webp", "svg", "heic"].contains(pathExt) {
            return pathExt
        }
        return "png"
    }
}
