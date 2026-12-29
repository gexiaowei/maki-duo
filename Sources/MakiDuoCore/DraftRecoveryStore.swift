import Foundation

public struct RecoveryDraft: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let originalFilePath: String?
    public let displayTitle: String
    public let markdownText: String
    public let savedAt: Date
    public let baseDiskModificationTimestamp: TimeInterval?
    public let stagingSessionID: String?

    public init(
        id: String,
        originalFilePath: String?,
        displayTitle: String,
        markdownText: String,
        savedAt: Date = Date(),
        baseDiskModificationTimestamp: TimeInterval? = nil,
        stagingSessionID: String? = nil
    ) {
        self.id = id
        self.originalFilePath = originalFilePath
        self.displayTitle = displayTitle
        self.markdownText = markdownText
        self.savedAt = savedAt
        self.baseDiskModificationTimestamp = baseDiskModificationTimestamp
        self.stagingSessionID = stagingSessionID
    }

    /// Resolves the untitled staging session ID either from `stagingSessionID` or from an `"untitled-<id>"` draft key.
    public var resolvedUntitledStagingSessionID: String? {
        if let stagingSessionID, !stagingSessionID.isEmpty {
            return stagingSessionID
        }
        if originalFilePath == nil, id.hasPrefix("untitled-") {
            let suffix = String(id.dropFirst("untitled-".count))
            return suffix.isEmpty ? nil : suffix
        }
        return nil
    }
}

public final class DraftRecoveryStore: @unchecked Sendable {
    public static let shared = DraftRecoveryStore()

    public let recoveryDirectoryURL: URL
    private let fm = FileManager.default
    private let lock = NSLock()

    public init(recoveryDirectoryURL: URL? = nil) {
        if let recoveryDirectoryURL {
            self.recoveryDirectoryURL = recoveryDirectoryURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            self.recoveryDirectoryURL = appSupport
                .appendingPathComponent("MakiDuo", isDirectory: true)
                .appendingPathComponent("Recovery", isDirectory: true)
        }
    }

    public static func recoveryKey(forFileURL fileURL: URL?, untitledSessionID: String) -> String {
        guard let fileURL else {
            return "untitled-\(untitledSessionID)"
        }
        let canonical = fileURL.standardizedFileURL.resolvingSymlinksInPath().path
        // Deterministic 64-bit FNV-1a hash
        var hash: UInt64 = 14695981039346656037
        for byte in canonical.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1099511628211
        }
        return String(format: "file-%016llx", hash)
    }

    public func saveDraft(_ draft: RecoveryDraft) {
        lock.lock()
        defer { lock.unlock() }
        do {
            try fm.createDirectory(at: recoveryDirectoryURL, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .secondsSince1970
            let data = try encoder.encode(draft)
            let fileURL = draftFileURL(forKey: draft.id)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            // Non-fatal background recovery snapshot
        }
    }

    public func loadDraft(forKey key: String) -> RecoveryDraft? {
        lock.lock()
        defer { lock.unlock() }
        return readDraftUnlocked(at: draftFileURL(forKey: key))
    }

    public func findRecoverableDraft(forFileURL fileURL: URL, currentDiskContent: String) -> RecoveryDraft? {
        let key = Self.recoveryKey(forFileURL: fileURL, untitledSessionID: "")
        guard let draft = loadDraft(forKey: key) else { return nil }
        let canonical = fileURL.standardizedFileURL.resolvingSymlinksInPath().path
        let draftPath = draft.originalFilePath.map { URL(fileURLWithPath: $0).standardizedFileURL.resolvingSymlinksInPath().path }
        guard draftPath == canonical else { return nil }
        if draft.markdownText == currentDiskContent {
            removeDraft(forKey: key)
            return nil
        }
        return draft
    }

    public func latestUntitledDraft() -> RecoveryDraft? {
        lock.lock()
        defer { lock.unlock() }
        guard let urls = try? fm.contentsOfDirectory(at: recoveryDirectoryURL, includingPropertiesForKeys: nil) else {
            return nil
        }
        var candidates: [RecoveryDraft] = []
        for url in urls where url.pathExtension == "json" && url.lastPathComponent.hasPrefix("untitled-") {
            if let draft = readDraftUnlocked(at: url), draft.originalFilePath == nil, !draft.markdownText.isEmpty {
                candidates.append(draft)
            }
        }
        return candidates.max(by: { $0.savedAt < $1.savedAt })
    }

    public func removeDraft(forKey key: String) {
        lock.lock()
        defer { lock.unlock() }
        let url = draftFileURL(forKey: key)
        try? fm.removeItem(at: url)
    }

    public func pruneStaleDrafts(olderThan maxAgeSeconds: TimeInterval = 14 * 24 * 3600, now: Date = Date()) {
        lock.lock()
        defer { lock.unlock() }
        guard let urls = try? fm.contentsOfDirectory(at: recoveryDirectoryURL, includingPropertiesForKeys: nil) else {
            return
        }
        for url in urls where url.pathExtension == "json" {
            if let draft = readDraftUnlocked(at: url),
               now.timeIntervalSince(draft.savedAt) > maxAgeSeconds {
                try? fm.removeItem(at: url)
            }
        }
    }

    private func draftFileURL(forKey key: String) -> URL {
        let safeName = key.replacingOccurrences(of: "/", with: "_")
        return recoveryDirectoryURL.appendingPathComponent("\(safeName).json")
    }

    private func readDraftUnlocked(at url: URL) -> RecoveryDraft? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try? decoder.decode(RecoveryDraft.self, from: data)
    }
}
