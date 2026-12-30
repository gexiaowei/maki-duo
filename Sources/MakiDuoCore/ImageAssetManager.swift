import Foundation

public struct SavedImageAsset: Equatable, Sendable {
    public let absoluteURL: URL
    public let relativeMarkdownPath: String
    public let markdownSnippet: String

    public init(absoluteURL: URL, relativeMarkdownPath: String, markdownSnippet: String) {
        self.absoluteURL = absoluteURL
        self.relativeMarkdownPath = relativeMarkdownPath
        self.markdownSnippet = markdownSnippet
    }
}

public final class ImageAssetManager: @unchecked Sendable {
    public let stagingSessionID: String
    public let stagingRootDirectory: URL

    public init(
        stagingSessionID: String = UUID().uuidString,
        customStagingBase: URL? = nil
    ) {
        self.stagingSessionID = stagingSessionID
        if let customStagingBase {
            self.stagingRootDirectory = customStagingBase.appendingPathComponent(stagingSessionID, isDirectory: true)
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            self.stagingRootDirectory = appSupport
                .appendingPathComponent("MakiDuo", isDirectory: true)
                .appendingPathComponent("Staging", isDirectory: true)
                .appendingPathComponent(stagingSessionID, isDirectory: true)
        }
    }

    /// Returns the effective base directory for resolving and saving relative assets
    public func effectiveBaseDirectory(for documentURL: URL?) -> URL {
        if let documentURL {
            return documentURL.deletingLastPathComponent()
        }
        return stagingRootDirectory
    }

    /// Saves raw PNG image data according to user's AssetFolderPolicy and returns relative Markdown snippet
    public func saveImageData(
        _ imageData: Data,
        fileExtension: String = "png",
        documentURL: URL?,
        policy: AssetFolderPolicy,
        altText: String = "",
        now: Date = Date()
    ) throws -> SavedImageAsset {
        let baseDir = effectiveBaseDirectory(for: documentURL)
        let docName = documentURL?.lastPathComponent ?? "Untitled.md"
        let subfolder = policy.relativeFolder(forDocumentName: docName)

        let targetDir: URL
        if let subfolder {
            targetDir = baseDir.appendingPathComponent(subfolder, isDirectory: true)
        } else {
            targetDir = baseDir
        }
        try FileManager.default.createDirectory(at: targetDir, withIntermediateDirectories: true)

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let stamp = formatter.string(from: now)

        let cleanExt = fileExtension.trimmingCharacters(in: CharacterSet(charactersIn: ".")).lowercased()
        var candidateName = "img-\(stamp).\(cleanExt.isEmpty ? "png" : cleanExt)"
        var counter = 2
        while FileManager.default.fileExists(atPath: targetDir.appendingPathComponent(candidateName).path) {
            candidateName = "img-\(stamp)-\(counter).\(cleanExt.isEmpty ? "png" : cleanExt)"
            counter += 1
        }

        let destURL = targetDir.appendingPathComponent(candidateName)
        try imageData.write(to: destURL, options: .atomic)

        let relPath: String
        if let subfolder {
            relPath = "\(encodePathComponent(subfolder))/\(encodePathComponent(candidateName))"
        } else {
            relPath = encodePathComponent(candidateName)
        }

        let snippet = "![\(altText)](\(relPath))"
        return SavedImageAsset(absoluteURL: destURL, relativeMarkdownPath: relPath, markdownSnippet: snippet)
    }

    /// Copies an existing external local image file into the document's asset directory
    public func importExternalImageFile(
        from sourceURL: URL,
        documentURL: URL?,
        policy: AssetFolderPolicy,
        now: Date = Date()
    ) throws -> SavedImageAsset {
        let data = try Data(contentsOf: sourceURL)
        let ext = sourceURL.pathExtension.isEmpty ? "png" : sourceURL.pathExtension
        let alt = sourceURL.deletingPathExtension().lastPathComponent
        return try saveImageData(data, fileExtension: ext, documentURL: documentURL, policy: policy, altText: alt, now: now)
    }

    /// Migrates all staged assets when an Untitled document is saved to disk for the first time (`⌘S`).
    /// Also rewrites `Untitled.assets/` -> `<SavedName>.assets/` in Markdown if `.perDocumentAssets` was active!
    @discardableResult
    public func migrateStagedAssetsUponSave(to savedDocumentURL: URL, currentMarkdown: String) throws -> String {
        let fm = FileManager.default
        guard fm.fileExists(atPath: stagingRootDirectory.path) else {
            return currentMarkdown
        }

        let targetBaseDir = savedDocumentURL.deletingLastPathComponent()
        try fm.createDirectory(at: targetBaseDir, withIntermediateDirectories: true)

        let savedDocBaseName = savedDocumentURL.deletingPathExtension().lastPathComponent
        var updatedMarkdown = currentMarkdown

        let items = try fm.contentsOfDirectory(at: stagingRootDirectory, includingPropertiesForKeys: nil)
        for item in items {
            let itemName = item.lastPathComponent
            let destFolderName: String
            if itemName == "Untitled.assets" && savedDocBaseName != "Untitled" {
                destFolderName = "\(savedDocBaseName).assets"
                updatedMarkdown = updatedMarkdown.replacingOccurrences(
                    of: "Untitled.assets/",
                    with: "\(encodePathComponent(destFolderName))/"
                )
            } else {
                destFolderName = itemName
            }

            let destURL = targetBaseDir.appendingPathComponent(destFolderName)
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: item.path, isDirectory: &isDir), isDir.boolValue {
                try fm.createDirectory(at: destURL, withIntermediateDirectories: true)
                let children = try fm.contentsOfDirectory(at: item, includingPropertiesForKeys: nil)
                for child in children {
                    let targetChild = destURL.appendingPathComponent(child.lastPathComponent)
                    if !fm.fileExists(atPath: targetChild.path) {
                        try fm.moveItem(at: child, to: targetChild)
                    }
                }
            } else {
                if !fm.fileExists(atPath: destURL.path) {
                    try fm.moveItem(at: item, to: destURL)
                }
            }
        }

        try? fm.removeItem(at: stagingRootDirectory)
        return updatedMarkdown
    }

    /// Adopts staged untitled image assets from a previous session's staging directory into this session's staging root
    /// (used when restoring an unsaved untitled crash-recovery draft after an app restart).
    public func adoptStagedAssets(fromPreviousSessionID previousSessionID: String) {
        let trimmed = previousSessionID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != stagingSessionID, !trimmed.contains("/"), !trimmed.contains("..") else {
            return
        }
        let fm = FileManager.default
        let stagingParent = stagingRootDirectory.deletingLastPathComponent()
        let previousRoot = stagingParent.appendingPathComponent(trimmed, isDirectory: true)
        guard fm.fileExists(atPath: previousRoot.path) else { return }

        do {
            try fm.createDirectory(at: stagingRootDirectory, withIntermediateDirectories: true)
            let items = try fm.contentsOfDirectory(at: previousRoot, includingPropertiesForKeys: nil)
            for item in items {
                let destURL = stagingRootDirectory.appendingPathComponent(item.lastPathComponent)
                var isDir: ObjCBool = false
                if fm.fileExists(atPath: item.path, isDirectory: &isDir), isDir.boolValue {
                    try fm.createDirectory(at: destURL, withIntermediateDirectories: true)
                    let children = try fm.contentsOfDirectory(at: item, includingPropertiesForKeys: nil)
                    for child in children {
                        let targetChild = destURL.appendingPathComponent(child.lastPathComponent)
                        if !fm.fileExists(atPath: targetChild.path) {
                            try fm.moveItem(at: child, to: targetChild)
                        }
                    }
                } else if !fm.fileExists(atPath: destURL.path) {
                    try fm.moveItem(at: item, to: destURL)
                }
            }
            try? fm.removeItem(at: previousRoot)
        } catch {
            // Keep existing staging untouched on non-fatal migration failure
        }
    }

    private func encodePathComponent(_ raw: String) -> String {
        raw.replacingOccurrences(of: " ", with: "%20")
    }
}
