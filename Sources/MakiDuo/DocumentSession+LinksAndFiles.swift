import AppKit
import Foundation
import MakiDuoCore
import UniformTypeIdentifiers

extension DocumentSession {
    // MARK: - Local Relative Link Routing & ◀/▶ Navigation History

    public func handleActivatedLink(href: String, forceNewWindow: Bool = false, openNewWindowHandler: ((URL) -> Void)? = nil) {
        let action = LocalLinkRouter.resolve(href: href, baseDirectoryURL: effectiveBaseDirectoryURL)
        switch action {
        case .scrollToAnchor(let slug):
            pendingPreviewAnchor = slug
            if let match = analysis.outline.first(where: { $0.slug == slug }) {
                pendingJumpRange = match.contentRange
            }
            jumpRequestToken &+= 1

        case .openMarkdownDocument(let targetURL, let anchor):
            let openInNew = forceNewWindow || (AppSettingsStore.shared.localMarkdownBehavior == .newWindowOrTab)
            if openInNew, let openNewWindowHandler {
                openNewWindowHandler(targetURL)
            } else {
                navigateToMarkdownFile(targetURL, anchor: anchor, pushBackHistory: true)
            }

        case .promptCreateMarkdownDocument(let candidateURL):
            missingMarkdownCandidateURL = candidateURL

        case .openLocalFileWithSystem(let localURL):
            pendingLocalFileOpenURL = localURL

        case .openExternalURL(let webURL):
            NSWorkspace.shared.open(webURL)

        case .ignore:
            break
        }
    }

    public func confirmOpenPendingLocalFile() {
        guard let targetURL = pendingLocalFileOpenURL else { return }
        pendingLocalFileOpenURL = nil
        NSWorkspace.shared.open(targetURL)
    }

    public func revealPendingLocalFileInFinder() {
        guard let targetURL = pendingLocalFileOpenURL else { return }
        pendingLocalFileOpenURL = nil
        NSWorkspace.shared.activateFileViewerSelecting([targetURL])
    }

    public func createAndOpenMissingMarkdown(_ targetURL: URL) {
        do {
            let parent = targetURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
            let title = targetURL.deletingPathExtension().lastPathComponent
            let initial = "# \(title)\n\n"
            try initial.write(to: targetURL, atomically: true, encoding: .utf8)
            MarkdownLinter.invalidateFileExistenceCache()
            missingMarkdownCandidateURL = nil
            navigateToMarkdownFile(targetURL, anchor: nil, pushBackHistory: true)
            showToast(L10n.tr("toast.created_and_opened", targetURL.lastPathComponent))
        } catch {
            showToast(L10n.tr("toast.create_file_failed", error.localizedDescription))
        }
    }

    public func navigateToMarkdownFile(_ targetURL: URL, anchor: String? = nil, pushBackHistory: Bool) {
        if isDirty, let currentURL = fileURL, !hasDiskDivergedSinceBaseline(url: currentURL) {
            _ = writeToDisk(url: currentURL, migrateStaging: false)
        }
        if pushBackHistory, let currentURL = fileURL, currentURL != targetURL {
            backStack.append(currentURL)
            forwardStack.removeAll()
        }
        do {
            let content = try String(contentsOf: targetURL, encoding: .utf8)
            fileURL = targetURL
            markdownText = content
            hasExternalFileConflict = false
            isDirty = false
            recordDiskBaseline(for: targetURL, content: content)
            fileWatcher?.watch(url: targetURL)
            analysis = MarkdownAnalyzer.analyze(content)
            lintReport = MarkdownLinter.lint(
                content,
                baseDirectoryURL: targetURL.deletingLastPathComponent(),
                options: AppSettingsStore.shared.lintOptions
            )
            selectedRange = NSRange(location: 0, length: 0)
            cursorLocation = 0
            topVisibleLine = 1.0
            activeOutlineID = analysis.outline.first?.id
            if let draft = DraftRecoveryStore.shared.findRecoverableDraft(forFileURL: targetURL, currentDiskContent: content) {
                pendingRecoveryDraft = draft
            }
            if let anchor {
                pendingPreviewAnchor = anchor
                jumpRequestToken &+= 1
            }
            NSDocumentController.shared.noteNewRecentDocumentURL(targetURL)
        } catch {
            showToast(L10n.tr("toast.read_file_failed", error.localizedDescription))
        }
    }

    public func goBack() {
        guard let prev = backStack.popLast() else { return }
        if let cur = fileURL { forwardStack.append(cur) }
        navigateToMarkdownFile(prev, pushBackHistory: false)
    }

    public func goForward() {
        guard let next = forwardStack.popLast() else { return }
        if let cur = fileURL { backStack.append(cur) }
        navigateToMarkdownFile(next, pushBackHistory: false)
    }

    // MARK: - File Open / Save / Save As / Rename / Reveal / Export

    public func promptOpenPanel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [
            UTType(filenameExtension: "md") ?? .plainText,
            UTType(filenameExtension: "markdown") ?? .plainText,
            .plainText
        ]
        if panel.runModal() == .OK, let picked = panel.url {
            navigateToMarkdownFile(picked, pushBackHistory: fileURL != nil)
        }
    }

    @discardableResult
    public func save() -> Bool {
        if let existingURL = fileURL {
            if hasDiskDivergedSinceBaseline(url: existingURL) {
                hasExternalFileConflict = true
                return false
            }
            return writeToDisk(url: existingURL, migrateStaging: false)
        } else {
            return saveAs()
        }
    }

    @discardableResult
    public func saveAs() -> Bool {
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = fileURL?.lastPathComponent ?? "architecture.md"
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        guard panel.runModal() == .OK, let targetURL = panel.url else {
            return false
        }
        let wasUntitled = (fileURL == nil)
        let oldRecoveryKey = currentRecoveryKey
        let saved = writeToDisk(url: targetURL, migrateStaging: wasUntitled)
        if saved && wasUntitled {
            DraftRecoveryStore.shared.removeDraft(forKey: oldRecoveryKey)
        }
        return saved
    }

    private func writeToDisk(url: URL, migrateStaging: Bool) -> Bool {
        do {
            if AppSettingsStore.shared.formatOptions.formatOnSave {
                let fmtRes = MarkdownFormatter.format(
                    markdownText,
                    options: AppSettingsStore.shared.formatOptions,
                    isSelectionFragment: false
                )
                if fmtRes.didChange {
                    markdownText = fmtRes.formattedText
                    analysis = MarkdownAnalyzer.analyze(markdownText)
                }
            }
            if migrateStaging {
                markdownText = try assetManager.migrateStagedAssetsUponSave(to: url, currentMarkdown: markdownText)
            }
            suppressFileWatcherUntilUptime = ProcessInfo.processInfo.systemUptime + 0.5
            try markdownText.write(to: url, atomically: true, encoding: .utf8)
            MarkdownLinter.invalidateFileExistenceCache()
            fileURL = url
            hasExternalFileConflict = false
            recordDiskBaseline(for: url, content: markdownText)
            fileWatcher?.watch(url: url)
            isDirty = false
            lintReport = MarkdownLinter.lint(
                markdownText,
                baseDirectoryURL: url.deletingLastPathComponent(),
                options: AppSettingsStore.shared.lintOptions
            )
            NSDocumentController.shared.noteNewRecentDocumentURL(url)
            showToast(L10n.tr("toast.saved_file", url.lastPathComponent))
            return true
        } catch {
            showToast(L10n.tr("toast.save_failed", error.localizedDescription))
            return false
        }
    }

    // MARK: - External File Modification & Crash-Recovery Draft Management

    var currentRecoveryKey: String {
        DraftRecoveryStore.recoveryKey(forFileURL: fileURL, untitledSessionID: assetManager.stagingSessionID)
    }

    func setupFileWatcherIfNeeded() {
        guard fileWatcher == nil else { return }
        fileWatcher = FileModificationWatcher { [weak self] in
            self?.handleExternalFileChangeCandidate()
        }
    }

    private func diskModificationDate(for url: URL) -> Date? {
        try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    }

    func recordDiskBaseline(for url: URL, content: String) {
        var cleanURL = url
        cleanURL.removeAllCachedResourceValues()
        lastKnownDiskModificationDate = diskModificationDate(for: cleanURL)
        lastKnownDiskContent = content
    }

    private func hasDiskDivergedSinceBaseline(url: URL) -> Bool {
        var cleanURL = url
        cleanURL.removeAllCachedResourceValues()
        guard FileManager.default.fileExists(atPath: cleanURL.path) else {
            return false
        }
        let currentMTime = diskModificationDate(for: cleanURL)
        if let knownMTime = lastKnownDiskModificationDate,
           let currentMTime,
           abs(currentMTime.timeIntervalSince(knownMTime)) < 0.001 {
            return false
        }
        guard let diskText = try? String(contentsOf: cleanURL, encoding: .utf8) else {
            return false
        }
        if diskText == markdownText || diskText == lastKnownDiskContent {
            recordDiskBaseline(for: cleanURL, content: diskText)
            return false
        }
        return true
    }

    private func handleExternalFileChangeCandidate() {
        guard ProcessInfo.processInfo.systemUptime >= suppressFileWatcherUntilUptime,
              let url = fileURL,
              FileManager.default.fileExists(atPath: url.path),
              let diskText = try? String(contentsOf: url, encoding: .utf8) else {
            return
        }

        if diskText == markdownText {
            recordDiskBaseline(for: url, content: diskText)
            hasExternalFileConflict = false
            if isDirty {
                isDirty = false
            }
            return
        }

        guard diskText != lastKnownDiskContent else {
            return
        }

        if !isDirty {
            markdownText = diskText
            recordDiskBaseline(for: url, content: diskText)
            hasExternalFileConflict = false
            analysis = MarkdownAnalyzer.analyze(diskText)
            runLintNow()
            showToast(L10n.tr("toast.reloaded_external_changes"))
        } else {
            hasExternalFileConflict = true
        }
    }

    public func overwriteExternalChangesAndSave() {
        hasExternalFileConflict = false
        if let existingURL = fileURL {
            _ = writeToDisk(url: existingURL, migrateStaging: false)
        } else {
            _ = saveAs()
        }
    }

    public func reloadFromDiskDiscardingLocalChanges() {
        hasExternalFileConflict = false
        guard let url = fileURL else { return }
        do {
            let diskText = try String(contentsOf: url, encoding: .utf8)
            markdownText = diskText
            recordDiskBaseline(for: url, content: diskText)
            isDirty = false
            analysis = MarkdownAnalyzer.analyze(diskText)
            runLintNow()
            showToast(L10n.tr("toast.reloaded_external_changes"))
        } catch {
            showToast(L10n.tr("toast.read_file_failed", error.localizedDescription))
        }
    }

    public func saveAsResolvingExternalConflict() {
        hasExternalFileConflict = false
        _ = saveAs()
    }

    func scheduleDraftAutosave() {
        draftAutosaveTask?.cancel()
        let key = currentRecoveryKey
        let path = fileURL?.standardizedFileURL.path
        let title = displayTitle
        let snapshot = markdownText
        let baseMTime = lastKnownDiskModificationDate?.timeIntervalSince1970

        draftAutosaveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled, let self, self.isDirty else { return }
            let draft = RecoveryDraft(
                id: key,
                originalFilePath: path,
                displayTitle: title,
                markdownText: snapshot,
                savedAt: Date(),
                baseDiskModificationTimestamp: baseMTime
            )
            await Task.detached(priority: .utility) {
                DraftRecoveryStore.shared.saveDraft(draft)
            }.value
        }
    }

    func cancelAndRemoveCurrentDraft() {
        draftAutosaveTask?.cancel()
        draftAutosaveTask = nil
        let key = currentRecoveryKey
        Task.detached(priority: .utility) {
            DraftRecoveryStore.shared.removeDraft(forKey: key)
        }
    }

    public func restorePendingRecoveryDraft() {
        guard let draft = pendingRecoveryDraft else { return }
        pendingRecoveryDraft = nil
        markdownText = draft.markdownText
        isDirty = true
        analysis = MarkdownAnalyzer.analyze(draft.markdownText)
        runLintNow()
        showToast(L10n.tr("toast.restored_recovery_draft", draft.displayTitle))
    }

    public func discardPendingRecoveryDraft() {
        guard let draft = pendingRecoveryDraft else { return }
        pendingRecoveryDraft = nil
        DraftRecoveryStore.shared.removeDraft(forKey: draft.id)
    }

    public func duplicateDocument() {
        _ = saveAs()
    }

    public func renameCurrentFile(to newFilename: String) {
        let trimmed = newFilename.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let finalName = trimmed.contains(".") ? trimmed : "\(trimmed).md"
        guard let oldURL = fileURL else {
            // If unsaved, trigger Save As with the desired name
            let panel = NSSavePanel()
            panel.canCreateDirectories = true
            panel.nameFieldStringValue = finalName
            if panel.runModal() == .OK, let dest = panel.url {
                _ = writeToDisk(url: dest, migrateStaging: true)
            }
            return
        }
        let newURL = oldURL.deletingLastPathComponent().appendingPathComponent(finalName)
        guard newURL != oldURL else { return }
        let oldRecoveryKey = currentRecoveryKey
        do {
            suppressFileWatcherUntilUptime = ProcessInfo.processInfo.systemUptime + 0.5
            if isDirty && !hasDiskDivergedSinceBaseline(url: oldURL) {
                try markdownText.write(to: oldURL, atomically: true, encoding: .utf8)
                isDirty = false
            }
            try FileManager.default.moveItem(at: oldURL, to: newURL)
            DraftRecoveryStore.shared.removeDraft(forKey: oldRecoveryKey)
            MarkdownLinter.invalidateFileExistenceCache()
            fileURL = newURL
            recordDiskBaseline(for: newURL, content: markdownText)
            fileWatcher?.watch(url: newURL)
            showToast(L10n.tr("toast.renamed_file", finalName))
        } catch {
            showToast(L10n.tr("toast.rename_failed", error.localizedDescription))
        }
    }

    public func moveCurrentFile() {
        guard let oldURL = fileURL else {
            _ = saveAs()
            return
        }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = L10n.tr("panel.move_prompt")
        if panel.runModal() == .OK, let folder = panel.url {
            let destURL = folder.appendingPathComponent(oldURL.lastPathComponent)
            let oldRecoveryKey = currentRecoveryKey
            do {
                suppressFileWatcherUntilUptime = ProcessInfo.processInfo.systemUptime + 0.5
                try FileManager.default.moveItem(at: oldURL, to: destURL)
                DraftRecoveryStore.shared.removeDraft(forKey: oldRecoveryKey)
                MarkdownLinter.invalidateFileExistenceCache()
                fileURL = destURL
                recordDiskBaseline(for: destURL, content: markdownText)
                fileWatcher?.watch(url: destURL)
                showToast(L10n.tr("toast.moved_file", destURL.deletingLastPathComponent().lastPathComponent))
            } catch {
                showToast(L10n.tr("toast.move_failed", error.localizedDescription))
            }
        }
    }

    public func revealInFinder() {
        if let fileURL {
            NSWorkspace.shared.activateFileViewerSelecting([fileURL])
        } else {
            NSWorkspace.shared.open(effectiveBaseDirectoryURL)
        }
    }

    public func copyFilePath() {
        let path = fileURL?.path ?? effectiveBaseDirectoryURL.path
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(path, forType: .string)
        showToast(L10n.tr("toast.copied_path"))
    }

    public func presentExportSheet(format: ExportFormat = .pdf) {
        preferredExportFormat = format
        isExportSheetPresented = true
    }
}
