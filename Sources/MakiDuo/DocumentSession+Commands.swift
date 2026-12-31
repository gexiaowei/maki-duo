import AppKit
import Foundation
import MakiDuoCore

extension DocumentSession {
    // MARK: - Formatting, Linting & Custom Commands

    public func formatDocument(silentIfUnchanged: Bool = false) {
        let options = AppSettingsStore.shared.formatOptions
        let result = MarkdownFormatter.format(markdownText, options: options, isSelectionFragment: false)
        guard result.didChange,
              let rep = MinimalTextDiff.computeMinimalReplacement(
                  from: markdownText,
                  to: result.formattedText,
                  preservingSelection: selectedRange
              ) else {
            if !silentIfUnchanged {
                showToast("✓ \(result.summary)")
            }
            return
        }
        applyProgrammaticReplacement(rep, preserveViewport: true)
        showToast("✓ \(result.summary)")
    }

    public func formatSelection() {
        let ns = markdownText as NSString
        let loc = max(0, min(selectedRange.location, ns.length))
        let len = max(0, min(selectedRange.length, ns.length - loc))
        guard len > 0 else {
            formatDocument()
            return
        }
        let clamped = NSRange(location: loc, length: len)
        let slice = ns.substring(with: clamped)
        let options = AppSettingsStore.shared.formatOptions
        let result = MarkdownFormatter.format(slice, options: options, isSelectionFragment: true)
        guard result.didChange else {
            showToast(L10n.tr("toast.selection_formatted_clean"))
            return
        }
        let rep = TextReplacement(
            replaceRange: clamped,
            replacementText: result.formattedText,
            newSelectedRange: NSRange(location: clamped.location, length: (result.formattedText as NSString).length)
        )
        applyProgrammaticReplacement(rep)
        showToast("✓ \(result.summary)")
    }

    public func openDiagnosticsPanel() {
        runLintNow()
        isSidebarVisible = true
        sidebarTab = .diagnostics
    }

    public func toggleDiagnosticsPanel() {
        if isSidebarVisible && sidebarTab == .diagnostics {
            sidebarTab = .outline
        } else {
            openDiagnosticsPanel()
        }
    }

    public func jumpToDiagnostic(_ diagnostic: MarkdownDiagnostic) {
        pendingJumpRange = diagnostic.range
        pendingPreviewScrollLine = diagnostic.line
        jumpRequestToken &+= 1
        if viewMode == .previewOnly {
            viewMode = .split
        }
    }

    public func applyDiagnosticFix(_ diagnostic: MarkdownDiagnostic) {
        guard let fix = diagnostic.fix else { return }
        applyProgrammaticReplacement(fix)
        runLintNow()
        showToast(L10n.tr("toast.fixed_single", diagnostic.fixTitle ?? diagnostic.ruleID.displayName))
    }

    public func fixAllDiagnostics() {
        let freshReport = MarkdownLinter.lint(
            markdownText,
            baseDirectoryURL: fileURL?.deletingLastPathComponent(),
            options: AppSettingsStore.shared.lintOptions
        )
        lintReport = freshReport
        let (updated, fixedCount) = MarkdownLinter.applyAllAutoFixes(
            in: markdownText,
            diagnostics: freshReport.diagnostics
        )
        guard fixedCount > 0,
              updated != markdownText,
              let rep = MinimalTextDiff.computeMinimalReplacement(
                  from: markdownText,
                  to: updated,
                  preservingSelection: selectedRange
              ) else {
            showToast(L10n.tr("toast.no_fixable_lint"))
            return
        }
        applyProgrammaticReplacement(rep, preserveViewport: true)
        runLintNow()
        showToast(L10n.tr("toast.fixed_all", fixedCount))
    }

    public func applyProgrammaticReplacement(_ replacement: TextReplacement, preserveViewport: Bool = false) {
        if viewMode == .previewOnly {
            let previousText = markdownText
            let mutable = NSMutableString(string: previousText)
            if replacement.replaceRange.location >= 0,
               NSMaxRange(replacement.replaceRange) <= mutable.length {
                mutable.replaceCharacters(in: replacement.replaceRange, with: replacement.replacementText)
                let updated = mutable as String
                if updated != previousText {
                    recordPreviewUndoSnapshot(previousText)
                }
                markdownText = updated
                isDirty = true
                let maxLen = (updated as NSString).length
                let safeLoc = max(0, min(replacement.newSelectedRange.location, maxLen))
                let safeLen = max(0, min(replacement.newSelectedRange.length, maxLen - safeLoc))
                updateSelection(NSRange(location: safeLoc, length: safeLen))
                analysis = MarkdownAnalyzer.analyze(updated)
                lintReport = MarkdownLinter.lint(
                    updated,
                    baseDirectoryURL: fileURL?.deletingLastPathComponent(),
                    options: AppSettingsStore.shared.lintOptions
                )
            }
        } else {
            dispatchEditorAction(preserveViewport ? .replaceRangePreservingViewport(replacement) : .replaceRange(replacement))
        }
    }

    public func executeCustomCommand(_ command: CustomCommand) {
        if let validationError = command.validationError {
            showToast(L10n.tr("toast.invalid_command_config", validationError))
            return
        }

        let clipboard = NSPasteboard.general.string(forType: .string) ?? ""
        let ctx = CustomCommandContext(
            documentText: markdownText,
            selectedRange: selectedRange,
            fileURL: fileURL,
            baseDirectoryURL: effectiveBaseDirectoryURL,
            documentTitle: displayTitle,
            clipboardText: clipboard,
            cursorLine: cursorLine
        )

        switch command.kind {
        case .insertSnippet:
            let rep = CustomCommandEngine.renderSnippet(command.snippetTemplate, context: ctx)
            if viewMode == .previewOnly { viewMode = .split }
            applyProgrammaticReplacement(rep)
            showToast(L10n.tr("toast.command_executed", command.name))

        case .transformText:
            do {
                let res = try CustomCommandEngine.applyTextTransform(command: command, context: ctx)
                guard res.didChange else {
                    showToast(L10n.tr("toast.command_no_match", command.name))
                    return
                }
                applyProgrammaticReplacement(res.replacement)
                showToast(L10n.tr("toast.command_replaced", command.name, res.matchCount))
            } catch {
                showToast("⚠ \(error.localizedDescription)")
            }

        case .shellCommand:
            guard !isRunningShellCommand else {
                showToast(L10n.tr("toast.shell_already_running"))
                return
            }
            isRunningShellCommand = true
            let capturedRevision = documentRevision
            let capturedFileURL = fileURL
            let capturedDocumentText = markdownText
            let capturedSelection = ctx.clampedSelectedRange
            Task { @MainActor [weak self] in
                let result = await CustomCommandEngine.runShellCommand(command: command, context: ctx)
                guard let self else { return }
                self.isRunningShellCommand = false

                guard result.succeeded else {
                    self.commandOutputPresentation = CommandOutputPresentation(
                        commandName: command.name,
                        exitCode: result.exitCode,
                        stdout: result.stdout,
                        stderr: result.stderr,
                        timedOut: result.timedOut
                    )
                    self.showToast(L10n.tr("toast.command_failed", command.name, Int(result.exitCode)))
                    return
                }

                let documentChanged = (
                    self.documentRevision != capturedRevision ||
                    self.fileURL != capturedFileURL ||
                    self.markdownText != capturedDocumentText
                )

                switch command.shellOutputMode {
                case .replaceSelectionOrDocument:
                    if documentChanged {
                        let notice = L10n.tr("toast.doc_changed_notice")
                        let combinedStderr = result.stderr.isEmpty ? notice : "\(result.stderr)\n\n\(notice)"
                        self.commandOutputPresentation = CommandOutputPresentation(
                            commandName: command.name,
                            exitCode: result.exitCode,
                            stdout: result.stdout,
                            stderr: combinedStderr,
                            timedOut: false
                        )
                        self.showToast(L10n.tr("toast.doc_changed_toast", command.name))
                        return
                    }
                    let targetRange: NSRange
                    if capturedSelection.length > 0 {
                        targetRange = capturedSelection
                    } else {
                        targetRange = NSRange(location: 0, length: (self.markdownText as NSString).length)
                    }
                    let outputText = result.stdout
                    let newSel = capturedSelection.length > 0
                        ? NSRange(location: targetRange.location, length: (outputText as NSString).length)
                        : NSRange(location: min(self.cursorLocation, (outputText as NSString).length), length: 0)
                    self.applyProgrammaticReplacement(TextReplacement(
                        replaceRange: targetRange,
                        replacementText: outputText,
                        newSelectedRange: newSel
                    ))
                    self.showToast(L10n.tr("toast.command_executed", command.name))

                case .insertAtCursor:
                    if self.fileURL != capturedFileURL {
                        let notice = L10n.tr("toast.doc_switched_notice")
                        let combinedStderr = result.stderr.isEmpty ? notice : "\(result.stderr)\n\n\(notice)"
                        self.commandOutputPresentation = CommandOutputPresentation(
                            commandName: command.name,
                            exitCode: result.exitCode,
                            stdout: result.stdout,
                            stderr: combinedStderr,
                            timedOut: false
                        )
                        self.showToast(L10n.tr("toast.doc_switched_toast", command.name))
                        return
                    }
                    let ns = self.markdownText as NSString
                    let loc = min(self.selectedRange.location, ns.length)
                    let len = min(self.selectedRange.length, ns.length - loc)
                    let rep = TextReplacement(
                        replaceRange: NSRange(location: loc, length: len),
                        replacementText: result.stdout,
                        newSelectedRange: NSRange(location: loc + (result.stdout as NSString).length, length: 0)
                    )
                    self.applyProgrammaticReplacement(rep)
                    self.showToast(L10n.tr("toast.command_inserted", command.name))

                case .copyToClipboard:
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(result.stdout, forType: .string)
                    self.showToast(L10n.tr("toast.command_copied", command.name))

                case .showOutput:
                    self.commandOutputPresentation = CommandOutputPresentation(
                        commandName: command.name,
                        exitCode: result.exitCode,
                        stdout: result.stdout,
                        stderr: result.stderr,
                        timedOut: result.timedOut
                    )

                case .toastOnly:
                    let preview = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
                    if preview.isEmpty {
                        self.showToast(L10n.tr("toast.command_completed", command.name))
                    } else {
                        self.showToast("✓ \(String(preview.prefix(64)))")
                    }
                }
            }
        }
    }

    public func executePaletteAction(
        _ action: CommandPaletteAction,
        settings: AppSettingsStore,
        openNewWindowHandler: ((URL) -> Void)? = nil
    ) {
        switch action {
        case .openAIAssistant(let scenario):
            aiStudio.present(in: self, preferredScenario: scenario)

        case .runCustomCommand(let id):
            if let cmd = settings.customCommands.first(where: { $0.id == id }) {
                executeCustomCommand(cmd)
            }
        case .createCustomCommand:
            customCommandEditorDraft = CustomCommand(
                name: "",
                subtitle: "",
                kind: .insertSnippet,
                snippetTemplate: ""
            )
        case .manageCustomCommands:
            isCustomCommandsManagerPresented = true

        case .formatDocument:
            formatDocument()
        case .formatSelection:
            formatSelection()
        case .runLintCheck:
            runLintNow(announceResult: true)
            if !lintReport.isEmpty {
                isSidebarVisible = true
                sidebarTab = .diagnostics
            }
        case .toggleDiagnosticsPanel:
            openDiagnosticsPanel()
        case .fixAllDiagnostics:
            fixAllDiagnostics()

        case .saveDocument:
            Task { @MainActor in
                _ = await self.saveFlushingInlineEdits()
            }
        case .saveAsDocument:
            Task { @MainActor in
                _ = await self.saveAsFlushingInlineEdits()
            }
        case .openDocument:
            promptOpenPanel()
        case .findInDocument:
            openFindBar(showReplace: false)
        case .findAndReplace:
            openFindBar(showReplace: true)
        case .presentExport(let fmt):
            switch fmt {
            case "html": presentExportSheet(format: .html)
            case "png": presentExportSheet(format: .png)
            default: presentExportSheet(format: .pdf)
            }

        case .setViewMode(let mode):
            setViewMode(mode)
        case .toggleSourceAndPreview:
            toggleSourceAndPreview()
        case .toggleSidebar:
            isSidebarVisible.toggle()
        case .toggleAuxiliaryPreview:
            AuxiliaryPreviewWindowManager.shared.toggleAuxiliaryPreview(
                for: self,
                onOpenNewMarkdown: openNewWindowHandler
            )
        case .toggleTypewriter:
            settings.typewriterScrolling.toggle()
        case .toggleFocusMode:
            settings.focusMode.toggle()
        case .toggleWordCountHUD:
            settings.showWordCountHUD.toggle()
        case .toggleSyncScroll:
            settings.syncScrollEnabled.toggle()

        case .toggleBold:
            dispatchEditorAction(.toggleBold)
        case .toggleItalic:
            dispatchEditorAction(.toggleItalic)
        case .toggleUnderline:
            dispatchEditorAction(.toggleUnderline)
        case .toggleInlineCode:
            dispatchEditorAction(.toggleInlineCode)
        case .toggleStrikethrough:
            dispatchEditorAction(.toggleStrikethrough)
        case .toggleHighlight:
            dispatchEditorAction(.toggleHighlight)
        case .wrapLink:
            dispatchEditorAction(.wrapLink)
        case .clearFormatting:
            dispatchEditorAction(.clearFormatting)
        case .setHeading(let level):
            dispatchEditorAction(.setHeading(level))
        case .setParagraph:
            dispatchEditorAction(.setParagraph)
        case .toggleBlockquote:
            dispatchEditorAction(.toggleBlockquote)
        case .toggleOrderedList:
            dispatchEditorAction(.toggleOrderedList)
        case .toggleUnorderedList:
            dispatchEditorAction(.toggleUnorderedList)
        case .toggleTaskList:
            dispatchEditorAction(.toggleTaskList)
        case .insertImage:
            promptInsertImagePanel()
        case .insertCodeBlock:
            dispatchEditorAction(.insertCodeBlock)
        case .insertMathBlock:
            dispatchEditorAction(.insertMathBlock)
        case .insertOrEditTable:
            presentTableEditorAtCursor()
        case .insertHorizontalRule:
            dispatchEditorAction(.insertHorizontalRule)
        case .pasteAsPlainText:
            dispatchEditorAction(.pasteAsPlainText)
        case .uploadAllLocalImages:
            uploadAllLocalImagesToImageHost()
        case .downloadAllRemoteImages:
            downloadAllRemoteImagesToLocal()

        case .insertTemplate(let id):
            if let tpl = DiagramTemplates.all.first(where: { $0.id == id }) {
                dispatchEditorAction(.insertSnippet(tpl.snippet))
            }
        case .selectTheme(let theme):
            settings.previewTheme = theme
            showToast(L10n.tr("toast.theme_switched", theme.displayName))
        }
    }
}
