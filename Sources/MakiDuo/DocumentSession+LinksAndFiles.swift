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

    @discardableResult
    public func navigateToMarkdownFile(_ targetURL: URL, anchor: String? = nil, pushBackHistory: Bool) -> Bool {
        performMarkdownNavigation(
            targetURL,
            anchor: anchor,
            pushBackHistory: pushBackHistory,
            precomputedBackStack: nil,
            precomputedForwardStack: nil
        )
    }

    @discardableResult
    func performMarkdownNavigation(
        _ targetURL: URL,
        anchor: String?,
        pushBackHistory: Bool,
        precomputedBackStack: [URL]?,
        precomputedForwardStack: [URL]?
    ) -> Bool {
        if isDirty {
            if let currentURL = fileURL {
                if hasDiskDivergedSinceBaseline(url: currentURL) {
                    persistCurrentDraftSynchronously()
                    pendingDeferredNavigation = DeferredMarkdownNavigation(
                        targetURL: targetURL,
                        anchor: anchor,
                        pushBackHistory: pushBackHistory,
                        pendingBackStack: precomputedBackStack,
                        pendingForwardStack: precomputedForwardStack
                    )
                    hasExternalFileConflict = true
                    return false
                }
                guard writeToDisk(url: currentURL, migrateStaging: false) else {
                    return false
                }
            } else {
                persistCurrentDraftSynchronously()
            }
        }

        let content: String
        do {
            content = try String(contentsOf: targetURL, encoding: .utf8)
        } catch {
            showToast(L10n.tr("toast.read_file_failed", error.localizedDescription))
            return false
        }

        pendingDeferredNavigation = nil
        deferredWatcherCheckTask?.cancel()
        deferredWatcherCheckTask = nil
        if let precomputedBackStack, let precomputedForwardStack {
            backStack = precomputedBackStack
            forwardStack = precomputedForwardStack
        } else if pushBackHistory, let currentURL = fileURL, currentURL != targetURL {
            backStack.append(currentURL)
            forwardStack.removeAll()
        }

        clearPreviewUndoHistory()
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
        pendingRecoveryDraft = DraftRecoveryStore.shared.findRecoverableDraft(
            forFileURL: targetURL,
            currentDiskContent: content
        )
        if let anchor {
            pendingPreviewAnchor = anchor
            jumpRequestToken &+= 1
        }
        NSDocumentController.shared.noteNewRecentDocumentURL(targetURL)
        return true
    }

    public func goBack() {
        var nextBack = backStack
        guard let prev = nextBack.popLast() else { return }
        var nextForward = forwardStack
        if let cur = fileURL { nextForward.append(cur) }
        _ = performMarkdownNavigation(
            prev,
            anchor: nil,
            pushBackHistory: false,
            precomputedBackStack: nextBack,
            precomputedForwardStack: nextForward
        )
    }

    public func goForward() {
        var nextForward = forwardStack
        guard let next = nextForward.popLast() else { return }
        var nextBack = backStack
        if let cur = fileURL { nextBack.append(cur) }
        _ = performMarkdownNavigation(
            next,
            anchor: nil,
            pushBackHistory: false,
            precomputedBackStack: nextBack,
            precomputedForwardStack: nextForward
        )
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
    public func saveFlushingInlineEdits() async -> Bool {
        await flushPreviewInlineEditIfNeeded()
        return save()
    }

    @discardableResult
    public func saveAsFlushingInlineEdits() async -> Bool {
        await flushPreviewInlineEditIfNeeded()
        return saveAs()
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
            DraftRecoveryStore.shared.removeDraft(forKey: currentRecoveryKey)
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
        let now = ProcessInfo.processInfo.systemUptime
        if now < suppressFileWatcherUntilUptime {
            let remainingSeconds = max(0.05, suppressFileWatcherUntilUptime - now + 0.03)
            let remainingNs = UInt64(remainingSeconds * 1_000_000_000)
            deferredWatcherCheckTask?.cancel()
            deferredWatcherCheckTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: remainingNs)
                guard !Task.isCancelled else { return }
                self?.handleExternalFileChangeCandidate()
            }
            return
        }
        deferredWatcherCheckTask?.cancel()
        deferredWatcherCheckTask = nil

        guard let url = fileURL,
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
            DraftRecoveryStore.shared.removeDraft(forKey: currentRecoveryKey)
            return
        }

        guard diskText != lastKnownDiskContent else {
            return
        }

        if !isDirty {
            clearPreviewUndoHistory()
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
        let saved: Bool
        if let existingURL = fileURL {
            saved = writeToDisk(url: existingURL, migrateStaging: false)
        } else {
            saved = saveAs()
        }
        if saved {
            resumeDeferredNavigationIfNeeded()
        }
    }

    public func reloadFromDiskDiscardingLocalChanges() {
        hasExternalFileConflict = false
        guard let url = fileURL else {
            pendingDeferredNavigation = nil
            return
        }
        do {
            let diskText = try String(contentsOf: url, encoding: .utf8)
            clearPreviewUndoHistory()
            markdownText = diskText
            recordDiskBaseline(for: url, content: diskText)
            isDirty = false
            DraftRecoveryStore.shared.removeDraft(forKey: currentRecoveryKey)
            analysis = MarkdownAnalyzer.analyze(diskText)
            runLintNow()
            showToast(L10n.tr("toast.reloaded_external_changes"))
            resumeDeferredNavigationIfNeeded()
        } catch {
            pendingDeferredNavigation = nil
            showToast(L10n.tr("toast.read_file_failed", error.localizedDescription))
        }
    }

    public func saveAsResolvingExternalConflict() {
        hasExternalFileConflict = false
        let deferred = pendingDeferredNavigation
        let originalURL = fileURL
        let originalRecoveryKey = currentRecoveryKey
        if saveAs() {
            if originalURL != nil {
                DraftRecoveryStore.shared.removeDraft(forKey: originalRecoveryKey)
            }
            if let deferred {
                pendingDeferredNavigation = nil
                _ = performMarkdownNavigation(
                    deferred.targetURL,
                    anchor: deferred.anchor,
                    pushBackHistory: deferred.pushBackHistory,
                    precomputedBackStack: deferred.pendingBackStack,
                    precomputedForwardStack: deferred.pendingForwardStack
                )
            }
        }
    }

    public func cancelExternalConflictResolution() {
        hasExternalFileConflict = false
        pendingDeferredNavigation = nil
    }

    private func resumeDeferredNavigationIfNeeded() {
        guard let deferred = pendingDeferredNavigation else { return }
        pendingDeferredNavigation = nil
        _ = performMarkdownNavigation(
            deferred.targetURL,
            anchor: deferred.anchor,
            pushBackHistory: deferred.pushBackHistory,
            precomputedBackStack: deferred.pendingBackStack,
            precomputedForwardStack: deferred.pendingForwardStack
        )
    }

    func persistCurrentDraftSynchronously() {
        draftAutosaveTask?.cancel()
        draftAutosaveTask = nil
        guard isDirty else { return }
        let draft = RecoveryDraft(
            id: currentRecoveryKey,
            originalFilePath: fileURL?.standardizedFileURL.path,
            displayTitle: displayTitle,
            markdownText: markdownText,
            savedAt: Date(),
            baseDiskModificationTimestamp: lastKnownDiskModificationDate?.timeIntervalSince1970,
            stagingSessionID: fileURL == nil ? assetManager.stagingSessionID : nil
        )
        DraftRecoveryStore.shared.saveDraft(draft)
    }

    func scheduleDraftAutosave() {
        draftAutosaveTask?.cancel()
        let key = currentRecoveryKey
        let path = fileURL?.standardizedFileURL.path
        let title = displayTitle
        let snapshot = markdownText
        let baseMTime = lastKnownDiskModificationDate?.timeIntervalSince1970
        let stagingID = (fileURL == nil) ? assetManager.stagingSessionID : nil

        draftAutosaveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled, let self, self.isDirty else { return }
            let draft = RecoveryDraft(
                id: key,
                originalFilePath: path,
                displayTitle: title,
                markdownText: snapshot,
                savedAt: Date(),
                baseDiskModificationTimestamp: baseMTime,
                stagingSessionID: stagingID
            )
            await Task.detached(priority: .utility) {
                DraftRecoveryStore.shared.saveDraft(draft)
            }.value
        }
    }

    public func restorePendingRecoveryDraft() {
        guard let draft = pendingRecoveryDraft else { return }
        pendingRecoveryDraft = nil
        if fileURL == nil, let prevStagingID = draft.resolvedUntitledStagingSessionID {
            assetManager.adoptStagedAssets(fromPreviousSessionID: prevStagingID)
        }
        clearPreviewUndoHistory()
        markdownText = draft.markdownText
        isDirty = true
        persistCurrentDraftSynchronously()
        if draft.id != currentRecoveryKey {
            DraftRecoveryStore.shared.removeDraft(forKey: draft.id)
        }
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
        if isDirty && hasDiskDivergedSinceBaseline(url: oldURL) {
            persistCurrentDraftSynchronously()
            hasExternalFileConflict = true
            return
        }
        let oldRecoveryKey = currentRecoveryKey
        do {
            suppressFileWatcherUntilUptime = ProcessInfo.processInfo.systemUptime + 0.5
            if isDirty {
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
        if isDirty && hasDiskDivergedSinceBaseline(url: oldURL) {
            persistCurrentDraftSynchronously()
            hasExternalFileConflict = true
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
            let priorDiskBaseline = lastKnownDiskContent
            do {
                suppressFileWatcherUntilUptime = ProcessInfo.processInfo.systemUptime + 0.5
                try FileManager.default.moveItem(at: oldURL, to: destURL)
                MarkdownLinter.invalidateFileExistenceCache()
                fileURL = destURL
                let movedDiskContent = (try? String(contentsOf: destURL, encoding: .utf8)) ?? priorDiskBaseline ?? markdownText
                recordDiskBaseline(for: destURL, content: movedDiskContent)
                if isDirty {
                    persistCurrentDraftSynchronously()
                }
                if currentRecoveryKey != oldRecoveryKey {
                    DraftRecoveryStore.shared.removeDraft(forKey: oldRecoveryKey)
                }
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
        if isPreviewInlineEditing, previewInlineFlushHandler != nil {
            Task { @MainActor in
                await self.flushPreviewInlineEditIfNeeded()
                self.isExportSheetPresented = true
            }
            return
        }
        isExportSheetPresented = true
    }
}
