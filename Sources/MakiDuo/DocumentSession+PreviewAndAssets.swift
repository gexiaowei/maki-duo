import AppKit
import Foundation
import MakiDuoCore
import UniformTypeIdentifiers

extension DocumentSession {
    // MARK: - Preview Checkbox & Inline Table Writeback

    public func toggleCheckboxFromPreview(oneBasedLine: Int) {
        guard !isShowingAICandidatePreview, oneBasedLine >= 1, AppSettingsStore.shared.checkboxWritebackEnabled else { return }
        if let updated = EditorCommands.toggleTaskCheckbox(in: markdownText, oneBasedLine: oneBasedLine) {
            if let rep = MinimalTextDiff.computeMinimalReplacement(
                from: markdownText,
                to: updated,
                preservingSelection: selectedRange
            ) {
                applyProgrammaticReplacement(rep, preserveViewport: true)
            } else {
                if viewMode == .previewOnly, updated != markdownText {
                    recordPreviewUndoSnapshot(markdownText)
                }
                markdownText = updated
                isDirty = true
                analysis = MarkdownAnalyzer.analyze(updated)
            }
        }
    }

    public func presentTableEditorAtCursor() {
        if let located = MarkdownTableEngine.locateTable(in: markdownText, atUTF16Location: selectedRange.location) {
            tableEditorContext = TableEditorContext(
                table: located.table,
                targetUTF16Range: located.utf16Range,
                isEditingExisting: true
            )
        } else {
            tableEditorContext = TableEditorContext(
                table: .blank(columns: 3, rows: 3),
                targetUTF16Range: nil,
                isEditingExisting: false
            )
        }
    }

    public func presentTableEditorFromPreview(startLine: Int, endLine: Int) {
        guard !isShowingAICandidatePreview else { return }
        if let located = MarkdownTableEngine.locateTable(in: markdownText, startLine: startLine, endLine: endLine) {
            tableEditorContext = TableEditorContext(
                table: located.table,
                targetUTF16Range: located.utf16Range,
                isEditingExisting: true,
                preserveViewportOnCommit: true
            )
        } else {
            presentTableEditorAtCursor()
        }
    }

    public func commitTableEditor(table: MarkdownTable, context: TableEditorContext) {
        let serialized = MarkdownTableEngine.serialize(table, alignColumns: true)
        if let range = context.targetUTF16Range,
           NSMaxRange(range) <= (markdownText as NSString).length {
            if context.preserveViewportOnCommit {
                let updated = (markdownText as NSString).replacingCharacters(in: range, with: serialized)
                if updated != markdownText {
                    let rep = MinimalTextDiff.computeMinimalReplacement(
                        from: markdownText,
                        to: updated,
                        preservingSelection: selectedRange
                    ) ?? TextReplacement(
                        replaceRange: range,
                        replacementText: serialized,
                        newSelectedRange: NSRange(
                            location: min(selectedRange.location, (updated as NSString).length),
                            length: 0
                        )
                    )
                    applyProgrammaticReplacement(rep, preserveViewport: true)
                }
            } else {
                let rep = TextReplacement(
                    replaceRange: range,
                    replacementText: serialized,
                    newSelectedRange: NSRange(location: range.location + (serialized as NSString).length, length: 0)
                )
                applyProgrammaticReplacement(rep)
            }
            showToast(L10n.tr("toast.table_updated"))
        } else {
            dispatchEditorAction(.insertSnippet(serialized))
            showToast(L10n.tr("toast.table_inserted"))
        }
        tableEditorContext = nil
    }

    public func updateTableFromPreview(startLine: Int, endLine: Int, newMarkdownTable: String) {
        guard !isShowingAICandidatePreview, startLine >= 1, endLine >= startLine,
              AppSettingsStore.shared.previewTableInlineEditEnabled else { return }
        guard let located = MarkdownTableEngine.locateTable(in: markdownText, startLine: startLine, endLine: endLine),
              let parsed = MarkdownTableEngine.parse(lines: newMarkdownTable.components(separatedBy: "\n")) else {
            return
        }
        let formatted = MarkdownTableEngine.serialize(parsed, alignColumns: true)

        let currentSlice = (markdownText as NSString).substring(with: located.utf16Range)
        guard formatted != currentSlice else { return }

        let updated = (markdownText as NSString).replacingCharacters(in: located.utf16Range, with: formatted)
        let rep = MinimalTextDiff.computeMinimalReplacement(
            from: markdownText,
            to: updated,
            preservingSelection: selectedRange
        ) ?? TextReplacement(
            replaceRange: located.utf16Range,
            replacementText: formatted,
            newSelectedRange: NSRange(
                location: min(selectedRange.location, (updated as NSString).length),
                length: 0
            )
        )
        applyProgrammaticReplacement(rep, preserveViewport: true)
    }

    public func updateBlockFromPreview(startLine: Int, endLine: Int, newMarkdown: String) {
        guard !isShowingAICandidatePreview,
              viewMode == .previewOnly,
              startLine >= 1,
              endLine >= startLine else { return }
        guard let updated = PreviewBlockEditor.replaceBlock(
            in: markdownText,
            startLine: startLine,
            endLine: endLine,
            newMarkdown: newMarkdown
        ) else {
            return
        }
        let fullRange = NSRange(location: 0, length: (markdownText as NSString).length)
        let rep = MinimalTextDiff.computeMinimalReplacement(
            from: markdownText,
            to: updated,
            preservingSelection: selectedRange
        ) ?? TextReplacement(
            replaceRange: fullRange,
            replacementText: updated,
            newSelectedRange: NSRange(
                location: min(selectedRange.location, (updated as NSString).length),
                length: 0
            )
        )
        applyProgrammaticReplacement(rep, preserveViewport: true)
    }

    public func appendBlockFromPreview(newMarkdown: String) {
        guard !isShowingAICandidatePreview, viewMode == .previewOnly else { return }
        guard let updated = PreviewBlockEditor.appendBlock(in: markdownText, newMarkdown: newMarkdown) else {
            return
        }
        let fullRange = NSRange(location: 0, length: (markdownText as NSString).length)
        let rep = MinimalTextDiff.computeMinimalReplacement(
            from: markdownText,
            to: updated,
            preservingSelection: selectedRange
        ) ?? TextReplacement(
            replaceRange: fullRange,
            replacementText: updated,
            newSelectedRange: NSRange(location: (updated as NSString).length, length: 0)
        )
        applyProgrammaticReplacement(rep, preserveViewport: true)
    }

    // MARK: - Copy Helpers (Plain Text / HTML)

    public func copySelectionAsPlainText() {
        let source = activeSelectionOrDocumentText()
        let plain = EditorCommands.stripMarkdownToPlainText(source)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(plain, forType: .string)
        showToast(L10n.tr("toast.copied_plain"))
    }

    public func copySelectionAsHTML() {
        let source = activeSelectionOrDocumentText()
        let html = SmartPasteConverter.convertMarkdownToHTML(source)
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(html, forType: .html)
        pb.setString(html, forType: .string)
        showToast(L10n.tr("toast.copied_html"))
    }

    private func activeSelectionOrDocumentText() -> String {
        let ns = markdownText as NSString
        let loc = max(0, min(selectedRange.location, ns.length))
        let len = max(0, min(selectedRange.length, ns.length - loc))
        if len > 0 {
            return ns.substring(with: NSRange(location: loc, length: len))
        }
        return markdownText
    }

    // MARK: - Clipboard / Drag-Drop Image Saving & Image Host Upload

    public func savePastedImageData(_ pngData: Data, fileExtension: String = "png", altText: String? = nil) -> String? {
        do {
            let saved = try assetManager.saveImageData(
                pngData,
                fileExtension: fileExtension,
                documentURL: fileURL,
                policy: AppSettingsStore.shared.assetFolderPolicy,
                altText: altText ?? L10n.tr("asset_policy.screenshot_alt")
            )
            let uploadConfig = AppSettingsStore.shared.imageUploadConfig
            if uploadConfig.isUploadEnabled {
                showToast(L10n.tr("toast.image_saved_uploading"))
                scheduleImageUpload(for: saved, config: uploadConfig)
            } else {
                showToast(L10n.tr("toast.image_saved", saved.relativeMarkdownPath))
            }
            return saved.markdownSnippet
        } catch {
            showToast(L10n.tr("toast.image_save_failed", error.localizedDescription))
            return nil
        }
    }

    public func importDroppedImageFile(_ url: URL) -> String? {
        do {
            let saved = try assetManager.importExternalImageFile(
                from: url,
                documentURL: fileURL,
                policy: AppSettingsStore.shared.assetFolderPolicy
            )
            let uploadConfig = AppSettingsStore.shared.imageUploadConfig
            if uploadConfig.isUploadEnabled {
                showToast(L10n.tr("toast.image_imported_uploading"))
                scheduleImageUpload(for: saved, config: uploadConfig)
            } else {
                showToast(L10n.tr("toast.image_imported", saved.relativeMarkdownPath))
            }
            return saved.markdownSnippet
        } catch {
            showToast(L10n.tr("toast.image_import_failed", error.localizedDescription))
            return nil
        }
    }

    public func promptInsertImagePanel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.image]
        panel.prompt = L10n.tr("panel.insert_image_prompt")
        guard panel.runModal() == .OK, !panel.urls.isEmpty else { return }
        let snippets = panel.urls.compactMap { importDroppedImageFile($0) }
        guard !snippets.isEmpty else { return }
        dispatchEditorAction(.insertSnippet(snippets.joined(separator: "\n")))
    }

    private func scheduleImageUpload(for saved: SavedImageAsset, config: ImageUploadConfig) {
        let localURL = saved.absoluteURL
        let localRelPath = saved.relativeMarkdownPath
        isUploadingImage = true
        Task { @MainActor [weak self] in
            defer { self?.isUploadingImage = false }
            do {
                let remoteURL = try await ImageUploadService.upload(localFileURL: localURL, config: config)
                guard let self else { return }
                self.replaceImageDestination(from: localRelPath, to: remoteURL)
                if !config.keepLocalCopyOnUpload {
                    try? FileManager.default.removeItem(at: localURL)
                }
                self.showToast(L10n.tr("toast.image_uploaded"))
            } catch {
                self?.showToast(L10n.tr("toast.image_upload_failed", error.localizedDescription))
            }
        }
    }

    public func localizeRemoteImages(_ urls: [String]) {
        guard !urls.isEmpty else { return }
        let policy = AppSettingsStore.shared.assetFolderPolicy
        let uploadConfig = AppSettingsStore.shared.imageUploadConfig
        Task { @MainActor [weak self] in
            guard let self else { return }
            var localizedCount = 0
            for remoteURL in urls {
                do {
                    let (data, ext) = try await ImageUploadService.downloadRemoteImage(urlString: remoteURL)
                    let saved = try self.assetManager.saveImageData(
                        data,
                        fileExtension: ext,
                        documentURL: self.fileURL,
                        policy: policy,
                        altText: ""
                    )
                    if uploadConfig.isUploadEnabled {
                        if let uploaded = try? await ImageUploadService.upload(localFileURL: saved.absoluteURL, config: uploadConfig) {
                            let updatedAfterWrite = self.replaceImageDestination(from: remoteURL, to: uploaded)
                            if let updatedAfterWrite,
                               !uploadConfig.keepLocalCopyOnUpload,
                               !ImageUploadService.hasRemainingLocalReference(
                                in: updatedAfterWrite,
                                toLocalFileURL: saved.absoluteURL,
                                baseDirectoryURL: self.effectiveBaseDirectoryURL
                               ) {
                                try? FileManager.default.removeItem(at: saved.absoluteURL)
                            }
                        } else {
                            self.replaceImageDestination(from: remoteURL, to: saved.relativeMarkdownPath)
                        }
                    } else {
                        self.replaceImageDestination(from: remoteURL, to: saved.relativeMarkdownPath)
                    }
                    localizedCount += 1
                } catch {
                    continue
                }
            }
            if localizedCount > 0 {
                self.showToast(L10n.tr("toast.localized_remote_images", localizedCount))
            }
        }
    }

    public func uploadAllLocalImagesToImageHost() {
        let config = AppSettingsStore.shared.imageUploadConfig
        guard config.isUploadEnabled else {
            showToast(L10n.tr("toast.configure_image_host_first"))
            return
        }
        let refs = ImageUploadService.findImageReferences(in: markdownText).filter { !$0.isRemote }
        guard !refs.isEmpty else {
            showToast(L10n.tr("toast.no_local_images"))
            return
        }

        let uniqueDestinations = Array(NSOrderedSet(array: refs.map(\.destination)).compactMap { $0 as? String })
        let baseDir = effectiveBaseDirectoryURL
        isUploadingImage = true
        showToast(L10n.tr("toast.uploading_local_images", uniqueDestinations.count))

        Task { @MainActor [weak self] in
            defer { self?.isUploadingImage = false }
            var uploadedCount = 0
            var failedCount = 0

            for dest in uniqueDestinations {
                let decodedPath = dest.removingPercentEncoding ?? dest
                let localURL: URL
                if decodedPath.hasPrefix("/") || decodedPath.hasPrefix("~/") {
                    localURL = URL(fileURLWithPath: (decodedPath as NSString).expandingTildeInPath)
                } else {
                    localURL = baseDir.appendingPathComponent(decodedPath).standardizedFileURL
                }
                guard FileManager.default.fileExists(atPath: localURL.path) else {
                    failedCount += 1
                    continue
                }
                do {
                    let remoteURL = try await ImageUploadService.upload(localFileURL: localURL, config: config)
                    guard let self else { return }
                    if let updatedMarkdown = self.replaceImageDestination(from: dest, to: remoteURL) {
                        if !config.keepLocalCopyOnUpload,
                           !ImageUploadService.hasRemainingLocalReference(
                            in: updatedMarkdown,
                            toLocalFileURL: localURL,
                            baseDirectoryURL: baseDir
                           ) {
                            try? FileManager.default.removeItem(at: localURL)
                        }
                        uploadedCount += 1
                    } else {
                        failedCount += 1
                    }
                } catch {
                    failedCount += 1
                }
            }

            if failedCount == 0 {
                self?.showToast(L10n.tr("toast.uploaded_local_images", uploadedCount))
            } else {
                self?.showToast(L10n.tr("toast.uploaded_local_images_partial", uploadedCount, failedCount))
            }
        }
    }

    public func downloadAllRemoteImagesToLocal() {
        let refs = ImageUploadService.findImageReferences(in: markdownText).filter(\.isRemote)
        guard !refs.isEmpty else {
            showToast(L10n.tr("toast.no_remote_images"))
            return
        }
        let uniqueURLs = Array(NSOrderedSet(array: refs.map(\.destination)).compactMap { $0 as? String })
        showToast(L10n.tr("toast.downloading_remote_images", uniqueURLs.count))
        let policy = AppSettingsStore.shared.assetFolderPolicy

        Task { @MainActor [weak self] in
            guard let self else { return }
            var okCount = 0
            var failCount = 0
            for remoteURL in uniqueURLs {
                do {
                    let (data, ext) = try await ImageUploadService.downloadRemoteImage(urlString: remoteURL)
                    let saved = try self.assetManager.saveImageData(
                        data,
                        fileExtension: ext,
                        documentURL: self.fileURL,
                        policy: policy,
                        altText: ""
                    )
                    self.replaceImageDestination(from: remoteURL, to: saved.relativeMarkdownPath)
                    okCount += 1
                } catch {
                    failCount += 1
                }
            }
            if failCount == 0 {
                self.showToast(L10n.tr("toast.downloaded_remote_images", okCount))
            } else {
                self.showToast(L10n.tr("toast.downloaded_remote_images_partial", okCount, failCount))
            }
        }
    }

    @discardableResult
    private func replaceImageDestination(from oldDest: String, to newDest: String) -> String? {
        guard oldDest != newDest else { return nil }
        let (updated, replacedCount) = ImageUploadService.replaceImageDestination(
            in: markdownText,
            from: oldDest,
            to: newDest
        )
        guard replacedCount > 0, updated != markdownText else { return nil }
        let fullRange = NSRange(location: 0, length: (markdownText as NSString).length)
        let safeCursor = min(cursorLocation, (updated as NSString).length)
        applyProgrammaticReplacement(TextReplacement(
            replaceRange: fullRange,
            replacementText: updated,
            newSelectedRange: NSRange(location: safeCursor, length: 0)
        ))
        return updated
    }
}
