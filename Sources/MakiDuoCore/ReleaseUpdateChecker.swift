import Foundation

public struct SemanticVersion: Comparable, Equatable, CustomStringConvertible, Sendable {
    public let major: Int
    public let minor: Int
    public let patch: Int
    public let prerelease: String?

    public var description: String {
        let core = "\(major).\(minor).\(patch)"
        if let prerelease, !prerelease.isEmpty {
            return "\(core)-\(prerelease)"
        }
        return core
    }

    public init(major: Int, minor: Int, patch: Int, prerelease: String? = nil) {
        self.major = major
        self.minor = minor
        self.patch = patch
        self.prerelease = (prerelease?.isEmpty == true) ? nil : prerelease
    }

    public init?(parsing raw: String) {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("v") || trimmed.hasPrefix("V") {
            trimmed.removeFirst()
        }
        // Strip build metadata (+...)
        if let plusIdx = trimmed.firstIndex(of: "+") {
            trimmed = String(trimmed[..<plusIdx])
        }
        var prereleasePart: String? = nil
        if let dashIdx = trimmed.firstIndex(of: "-") {
            prereleasePart = String(trimmed[trimmed.index(after: dashIdx)...])
            trimmed = String(trimmed[..<dashIdx])
        }

        let parts = trimmed.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...3).contains(parts.count) else { return nil }
        guard let maj = Int(parts[0]), maj >= 0 else { return nil }
        let minVer: Int
        if parts.count >= 2 {
            guard let m = Int(parts[1]), m >= 0 else { return nil }
            minVer = m
        } else {
            minVer = 0
        }
        let patVer: Int
        if parts.count == 3 {
            guard let p = Int(parts[2]), p >= 0 else { return nil }
            patVer = p
        } else {
            patVer = 0
        }
        self.init(major: maj, minor: minVer, patch: patVer, prerelease: prereleasePart)
    }

    public static func < (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        if lhs.patch != rhs.patch { return lhs.patch < rhs.patch }
        switch (lhs.prerelease, rhs.prerelease) {
        case (nil, nil):
            return false
        case (.some, nil):
            // Pre-release has lower precedence than normal release (1.0.0-rc1 < 1.0.0)
            return true
        case (nil, .some):
            return false
        case let (.some(lPre), .some(rPre)):
            return lPre.localizedStandardCompare(rPre) == .orderedAscending
        }
    }
}

public enum MacArchitecture: String, Sendable {
    case arm64 = "arm64"
    case x86_64 = "x86_64"

    public static var current: MacArchitecture {
        #if arch(arm64)
        return .arm64
        #else
        return .x86_64
        #endif
    }
}

public struct ReleaseAssetInfo: Equatable, Sendable {
    public let name: String
    public let downloadURL: URL
    public let sizeBytes: Int64

    public init(name: String, downloadURL: URL, sizeBytes: Int64) {
        self.name = name
        self.downloadURL = downloadURL
        self.sizeBytes = sizeBytes
    }
}

public struct ReleaseUpdateInfo: Equatable, Sendable {
    public let tagName: String
    public let version: SemanticVersion
    public let title: String
    public let releaseNotes: String
    public let releasePageURL: URL
    public let assets: [ReleaseAssetInfo]

    public init(
        tagName: String,
        version: SemanticVersion,
        title: String,
        releaseNotes: String,
        releasePageURL: URL,
        assets: [ReleaseAssetInfo]
    ) {
        self.tagName = tagName
        self.version = version
        self.title = title
        self.releaseNotes = releaseNotes
        self.releasePageURL = releasePageURL
        self.assets = assets
    }

    /// Selects the architecture-matched `.dmg` asset URL (falling back to universal `.dmg`, then the release HTML page).
    public func preferredDownloadURL(for architecture: MacArchitecture = .current) -> URL {
        let dmgAssets = assets.filter { $0.name.lowercased().hasSuffix(".dmg") }
        let archMatch: ReleaseAssetInfo?
        switch architecture {
        case .arm64:
            archMatch = dmgAssets.first {
                let lower = $0.name.lowercased()
                return lower.contains("arm64") || lower.contains("aarch64")
            }
        case .x86_64:
            archMatch = dmgAssets.first {
                let lower = $0.name.lowercased()
                return lower.contains("x86_64") || lower.contains("x64") || lower.contains("intel")
            }
        }
        if let archMatch {
            return archMatch.downloadURL
        }
        if let universal = dmgAssets.first(where: { $0.name.lowercased().contains("universal") }) {
            return universal.downloadURL
        }
        return releasePageURL
    }
}

public enum ReleaseCheckResult: Equatable, Sendable {
    case updateAvailable(ReleaseUpdateInfo)
    case upToDate(current: SemanticVersion, latest: SemanticVersion)
}

public enum ReleaseUpdateError: LocalizedError, Equatable, Sendable {
    case invalidCurrentVersion(String)
    case invalidResponseStatus(Int)
    case malformedReleasePayload

    public var errorDescription: String? {
        switch self {
        case .invalidCurrentVersion(let raw):
            return "Invalid current app version: \(raw)"
        case .invalidResponseStatus(let code):
            return "GitHub Releases returned HTTP \(code)"
        case .malformedReleasePayload:
            return "Could not parse GitHub Release metadata"
        }
    }
}

public enum ReleaseUpdateChecker {
    public static let defaultRepository = "gexiaowei/maki-duo"

    private struct GitHubReleaseDTO: Decodable {
        struct AssetDTO: Decodable {
            let name: String
            let browser_download_url: String
            let size: Int64?
        }
        let tag_name: String
        let name: String?
        let body: String?
        let html_url: String
        let draft: Bool?
        let prerelease: Bool?
        let assets: [AssetDTO]?
    }

    public static func evaluateReleaseJSON(
        _ data: Data,
        currentVersionString: String
    ) throws -> ReleaseCheckResult {
        guard let currentVersion = SemanticVersion(parsing: currentVersionString) else {
            throw ReleaseUpdateError.invalidCurrentVersion(currentVersionString)
        }
        guard let dto = try? JSONDecoder().decode(GitHubReleaseDTO.self, from: data),
              dto.draft != true,
              dto.prerelease != true,
              let latestVersion = SemanticVersion(parsing: dto.tag_name),
              let pageURL = URL(string: dto.html_url) else {
            throw ReleaseUpdateError.malformedReleasePayload
        }

        if latestVersion > currentVersion {
            let parsedAssets: [ReleaseAssetInfo] = (dto.assets ?? []).compactMap { a in
                guard let url = URL(string: a.browser_download_url) else { return nil }
                return ReleaseAssetInfo(name: a.name, downloadURL: url, sizeBytes: a.size ?? 0)
            }
            let info = ReleaseUpdateInfo(
                tagName: dto.tag_name,
                version: latestVersion,
                title: (dto.name?.isEmpty == false) ? dto.name! : "Maki Duo \(dto.tag_name)",
                releaseNotes: (dto.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                releasePageURL: pageURL,
                assets: parsedAssets
            )
            return .updateAvailable(info)
        } else {
            return .upToDate(current: currentVersion, latest: latestVersion)
        }
    }

    public static func checkLatestRelease(
        currentVersionString: String,
        repository: String = defaultRepository
    ) async throws -> ReleaseCheckResult {
        guard SemanticVersion(parsing: currentVersionString) != nil else {
            throw ReleaseUpdateError.invalidCurrentVersion(currentVersionString)
        }
        guard let apiURL = URL(string: "https://api.github.com/repos/\(repository)/releases/latest") else {
            throw ReleaseUpdateError.malformedReleasePayload
        }
        var request = URLRequest(url: apiURL)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("MakiDuo-macOS/\(currentVersionString)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 10

        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw ReleaseUpdateError.invalidResponseStatus(http.statusCode)
        }
        return try evaluateReleaseJSON(data, currentVersionString: currentVersionString)
    }
}
