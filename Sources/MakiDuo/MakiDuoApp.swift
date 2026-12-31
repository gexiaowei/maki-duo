import AppKit
import MakiDuoCore
import SwiftUI

@MainActor
final class MakiAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = true
        AppSettingsStore.shared.applySystemAppearance()

        // Ensure foreground regular app activation even when launched via `swift run` CLI
        NSApp.setActivationPolicy(.regular)
        if let iconURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns")
            ?? Bundle.module.url(forResource: "AppIcon", withExtension: "icns"),
           let appIcon = NSImage(contentsOf: iconURL) {
            NSApp.applicationIconImage = appIcon
        }
        NSApp.activate(ignoringOtherApps: true)
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            UpdateCheckController.shared.performLaunchCheckIfNeeded(settings: AppSettingsStore.shared)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}

@main
struct MakiDuoApp: App {
    @NSApplicationDelegateAdaptor(MakiAppDelegate.self) private var appDelegate
    @Bindable private var settings = AppSettingsStore.shared

    var body: some Scene {
        let _ = settings.languageRevision

        // Primary Document Window Group
        WindowGroup("Maki Duo") {
            MainWindowView(initialURL: Self.commandLineMarkdownURL())
                .frame(minWidth: 740, idealWidth: 1180, minHeight: 520, idealHeight: 780)
                .environment(\.locale, settings.effectiveLocale)
        }
        .windowToolbarStyle(.unified(showsTitle: false))
        .commands {
            MakiMenuCommands()
        }

        // Additional Window Group for opening linked local `.md` files in a new window/tab (`⌘+Click`)
        WindowGroup(L10n.tr("common.window_document_title"), for: URL.self) { $fileURL in
            MainWindowView(initialURL: fileURL)
                .frame(minWidth: 740, idealWidth: 1140, minHeight: 520, idealHeight: 760)
                .environment(\.locale, settings.effectiveLocale)
        }
        .windowToolbarStyle(.unified(showsTitle: false))

        // Native Apple HIG Settings Scene (`⌘,`)
        Settings {
            SettingsView(settings: AppSettingsStore.shared)
                .environment(\.locale, settings.effectiveLocale)
        }
    }

    private static func commandLineMarkdownURL() -> URL? {
        for arg in CommandLine.arguments.dropFirst() where !arg.hasPrefix("-") {
            let url = URL(fileURLWithPath: arg).standardizedFileURL
            if FileManager.default.fileExists(atPath: url.path) {
                return url
            }
        }
        return nil
    }
}

// MARK: - Complete Apple HIG Menu Bar Equivalence (`文件 / 插入 / 格式 / 视图`)

struct MakiMenuCommands: Commands {
    @FocusedValue(\.activeDocumentSession) private var session
    @Environment(\.openWindow) private var openWindow
    @Bindable private var settings = AppSettingsStore.shared

    var body: some Commands {
        let _ = settings.languageRevision

        // App Menu: Check for Updates…
        CommandGroup(after: .appInfo) {
            Button(L10n.tr("menu.app.check_updates")) {
                UpdateCheckController.shared.checkForUpdates(userInitiated: true, settings: settings)
            }
            .disabled(UpdateCheckController.shared.isChecking)
        }

        // File Menu
        CommandGroup(replacing: .newItem) {
            Button(L10n.tr("menu.file.new_window")) {
                openWindow(value: URL(fileURLWithPath: "/nonexistent-\(UUID().uuidString).md"))
            }
            .keyboardShortcut("n", modifiers: [.command])

            Button(L10n.tr("menu.file.open")) {
                session?.promptOpenPanel()
            }
            .keyboardShortcut("o", modifiers: [.command])
        }

        CommandGroup(replacing: .printItem) {
            Button(L10n.tr("menu.file.save")) {
                guard let s = session else { return }
                Task { @MainActor in
                    _ = await s.saveFlushingInlineEdits()
                }
            }
            .keyboardShortcut("s", modifiers: [.command])
            .disabled(session == nil)

            Button(L10n.tr("menu.file.save_as")) {
                guard let s = session else { return }
                Task { @MainActor in
                    _ = await s.saveAsFlushingInlineEdits()
                }
            }
            .keyboardShortcut("s", modifiers: [.command, .shift])
            .disabled(session == nil)

            Button(L10n.tr("menu.file.move_to")) {
                session?.moveCurrentFile()
            }
            .disabled(session == nil)

            Divider()

            Button(L10n.tr("menu.file.export")) {
                session?.presentExportSheet()
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .exportDocument))
            .disabled(session == nil)

            Menu(L10n.tr("menu.file.export_as")) {
                Button(L10n.tr("menu.file.export_pdf_continuous")) {
                    guard let s = session else { return }
                    Task {
                        await s.flushPreviewInlineEditIfNeeded()
                        _ = await DocumentExporter.promptAndExport(
                            session: s,
                            settings: settings,
                            options: ExportOptions(format: .pdf, pdfPagination: .continuousSinglePage)
                        )
                    }
                }
                Button(L10n.tr("menu.file.export_pdf_a4")) {
                    guard let s = session else { return }
                    Task {
                        await s.flushPreviewInlineEditIfNeeded()
                        _ = await DocumentExporter.promptAndExport(
                            session: s,
                            settings: settings,
                            options: ExportOptions(format: .pdf, pdfPagination: .paginatedA4)
                        )
                    }
                }
                Divider()
                Button(L10n.tr("menu.file.export_html")) {
                    guard let s = session else { return }
                    Task {
                        await s.flushPreviewInlineEditIfNeeded()
                        _ = await DocumentExporter.promptAndExport(
                            session: s,
                            settings: settings,
                            options: ExportOptions(format: .html)
                        )
                    }
                }
                Button(L10n.tr("menu.file.export_png")) {
                    guard let s = session else { return }
                    Task {
                        await s.flushPreviewInlineEditIfNeeded()
                        _ = await DocumentExporter.promptAndExport(
                            session: s,
                            settings: settings,
                            options: ExportOptions(format: .png)
                        )
                    }
                }
            }
            .disabled(session == nil)

            Divider()

            Button(L10n.tr("menu.file.reveal_in_finder")) {
                session?.revealInFinder()
            }
            .disabled(session == nil)

            Button(L10n.tr("menu.file.copy_path")) {
                session?.copyFilePath()
            }
            .disabled(session == nil)

            Divider()

            Button(L10n.tr("menu.file.print")) {
                guard let s = session else { return }
                Task {
                    await s.flushPreviewInlineEditIfNeeded()
                    await DocumentExporter.runPrintOperation(session: s, settings: settings)
                }
            }
            .keyboardShortcut("p", modifiers: [.command])
            .disabled(session == nil)
        }

        // Edit Menu Enhancements (Paste as Plain Text, Copy as Plain/HTML, Image Batch Tools)
        CommandGroup(after: .pasteboard) {
            Button(L10n.tr("menu.edit.paste_plain")) {
                session?.dispatchEditorAction(.pasteAsPlainText)
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .pasteAsPlainText))
            .disabled(session == nil)

            Button(L10n.tr("menu.edit.smart_paste")) {
                session?.dispatchEditorAction(.smartPasteMarkdown)
            }
            .disabled(session == nil)

            Menu(L10n.tr("menu.edit.copy_as")) {
                Button(L10n.tr("menu.edit.copy_plain")) {
                    session?.copySelectionAsPlainText()
                }
                Button(L10n.tr("menu.edit.copy_html")) {
                    session?.copySelectionAsHTML()
                }
            }
            .disabled(session == nil)

            Divider()

            Menu(L10n.tr("menu.edit.find")) {
                Button(L10n.tr("menu.edit.find_ellipsis")) {
                    session?.openFindBar(showReplace: false)
                }
                .optionalKeyboardShortcut(settings.shortcut(for: .findInDocument))

                Button(L10n.tr("menu.edit.find_replace_ellipsis")) {
                    session?.openFindBar(showReplace: true)
                }
                .optionalKeyboardShortcut(settings.shortcut(for: .findAndReplace))

                Divider()

                Button(L10n.tr("menu.edit.find_next")) {
                    session?.findNext()
                }
                .optionalKeyboardShortcut(settings.shortcut(for: .findNext))

                Button(L10n.tr("menu.edit.find_previous")) {
                    session?.findPrevious()
                }
                .optionalKeyboardShortcut(settings.shortcut(for: .findPrevious))
            }
            .disabled(session == nil)
        }

        // Insert Menu
        CommandMenu(L10n.tr("menu.insert")) {
            Button(L10n.tr("menu.insert.image_ellipsis")) {
                session?.promptInsertImagePanel()
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .insertImage))
            .disabled(session == nil)

            Divider()

            Button(L10n.tr("menu.insert.code_block")) {
                session?.dispatchEditorAction(.insertCodeBlock)
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .insertCodeBlock))
            .disabled(session == nil)

            Button(L10n.tr("menu.insert.math_block")) {
                session?.dispatchEditorAction(.insertMathBlock)
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .insertMathBlock))
            .disabled(session == nil)

            Button(L10n.tr("menu.insert.table_ellipsis")) {
                session?.presentTableEditorAtCursor()
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .insertOrEditTable))
            .disabled(session == nil)

            Divider()

            Button(L10n.tr("menu.insert.horizontal_rule")) {
                session?.dispatchEditorAction(.insertHorizontalRule)
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .insertHorizontalRule))
            .disabled(session == nil)

            Button(L10n.tr("menu.insert.paragraph_above")) {
                session?.dispatchEditorAction(.insertParagraphAbove)
            }
            .disabled(session == nil)

            Button(L10n.tr("menu.insert.paragraph_below")) {
                session?.dispatchEditorAction(.insertParagraphBelow)
            }
            .disabled(session == nil)

            Divider()

            Button(L10n.tr("menu.insert.hyperlink")) {
                session?.dispatchEditorAction(.wrapLink)
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .wrapLink))
            .disabled(session == nil)

            Button(L10n.tr("menu.insert.templates_ellipsis")) {
                session?.isQuickInsertPresented = true
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .quickInsert))
            .disabled(session == nil)

            Menu(L10n.tr("menu.insert.quick_diagram")) {
                ForEach(DiagramTemplates.all.prefix(6)) { tpl in
                    Button(tpl.title) {
                        session?.dispatchEditorAction(.insertSnippet(tpl.snippet))
                    }
                }
            }
            .disabled(session == nil)

            Divider()

            Menu(L10n.tr("menu.insert.image_batch")) {
                Button(L10n.tr("menu.insert.upload_all_local")) {
                    session?.uploadAllLocalImagesToImageHost()
                }
                Button(L10n.tr("menu.insert.download_all_remote")) {
                    session?.downloadAllRemoteImagesToLocal()
                }
            }
            .disabled(session == nil)
        }

        // Format Menu
        CommandMenu(L10n.tr("menu.format")) {
            Button(L10n.tr("menu.format.bold")) {
                session?.dispatchEditorAction(.toggleBold)
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .toggleBold))
            .disabled(session == nil)

            Button(L10n.tr("menu.format.italic")) {
                session?.dispatchEditorAction(.toggleItalic)
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .toggleItalic))
            .disabled(session == nil)

            Button(L10n.tr("menu.format.underline")) {
                session?.dispatchEditorAction(.toggleUnderline)
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .toggleUnderline))
            .disabled(session == nil)

            Button(L10n.tr("menu.format.inline_code")) {
                session?.dispatchEditorAction(.toggleInlineCode)
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .toggleInlineCode))
            .disabled(session == nil)

            Button(L10n.tr("menu.format.strikethrough")) {
                session?.dispatchEditorAction(.toggleStrikethrough)
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .toggleStrikethrough))
            .disabled(session == nil)

            Button(L10n.tr("menu.format.highlight")) {
                session?.dispatchEditorAction(.toggleHighlight)
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .toggleHighlight))
            .disabled(session == nil)

            Divider()

            Button(L10n.tr("menu.format.clear")) {
                session?.dispatchEditorAction(.clearFormatting)
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .clearFormatting))
            .disabled(session == nil)

            Divider()

            Menu(L10n.tr("menu.format.paragraph")) {
                ForEach(1...6, id: \.self) { level in
                    Button(L10n.tr("menu.format.heading_level", level)) {
                        session?.dispatchEditorAction(.setHeading(level))
                    }
                    .keyboardShortcut(KeyEquivalent(Character("\(level)")), modifiers: [.command, .control])
                }
                Divider()
                Button(L10n.tr("menu.format.blockquote")) {
                    session?.dispatchEditorAction(.toggleBlockquote)
                }
                .optionalKeyboardShortcut(settings.shortcut(for: .toggleBlockquote))
                Button(L10n.tr("menu.format.ordered_list")) {
                    session?.dispatchEditorAction(.toggleOrderedList)
                }
                .optionalKeyboardShortcut(settings.shortcut(for: .toggleOrderedList))
                Button(L10n.tr("menu.format.unordered_list")) {
                    session?.dispatchEditorAction(.toggleUnorderedList)
                }
                .optionalKeyboardShortcut(settings.shortcut(for: .toggleUnorderedList))
                Button(L10n.tr("menu.format.task_list")) {
                    session?.dispatchEditorAction(.toggleTaskList)
                }
                .optionalKeyboardShortcut(settings.shortcut(for: .toggleTaskList))
                Divider()
                Button(L10n.tr("menu.format.set_paragraph")) {
                    session?.dispatchEditorAction(.setParagraph)
                }
                .optionalKeyboardShortcut(settings.shortcut(for: .setParagraph))
            }
            .disabled(session == nil)

            Divider()

            Button(L10n.tr("menu.format.format_doc")) {
                session?.formatDocument()
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .formatDocument))
            .disabled(session == nil)

            Button(L10n.tr("menu.format.format_selection")) {
                session?.formatSelection()
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .formatSelection))
            .disabled(session == nil)

            Divider()

            Button(L10n.tr("menu.format.lint_panel")) {
                session?.toggleDiagnosticsPanel()
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .toggleDiagnostics))
            .disabled(session == nil)

            Button(L10n.tr("menu.format.fix_all_lint")) {
                session?.fixAllDiagnostics()
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .fixAllDiagnostics))
            .disabled(session == nil)
        }

        // Commands Menu (AI Studio + Command Palette + User Custom Commands)
        CommandMenu(L10n.tr("menu.commands")) {
            Button(L10n.tr("menu.ai.open_bar")) {
                if let session {
                    session.aiStudio.present(in: session)
                }
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .aiAssistant))
            .disabled(session == nil)

            Menu(L10n.tr("menu.ai")) {
                Button(L10n.tr("ai.scenario.relayout")) {
                    if let session { session.aiStudio.present(in: session, preferredScenario: .relayout) }
                }
                Button(L10n.tr("ai.scenario.smart_diagram")) {
                    if let session { session.aiStudio.present(in: session, preferredScenario: .smartDiagram) }
                }
                Button(L10n.tr("ai.scenario.polish")) {
                    if let session { session.aiStudio.present(in: session, preferredScenario: .polish) }
                }
                Button(L10n.tr("ai.scenario.translate")) {
                    if let session { session.aiStudio.present(in: session, preferredScenario: .translate) }
                }
            }
            .disabled(session == nil)

            Divider()

            Button(L10n.tr("menu.commands.palette")) {
                session?.isCommandPalettePresented = true
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .commandPalette))
            .disabled(session == nil)

            Divider()

            let menuCustomCommands = settings.customCommands.filter { $0.isEnabled && $0.showInMenu }
            if menuCustomCommands.isEmpty {
                Button(L10n.tr("menu.commands.empty")) {}
                    .disabled(true)
            } else {
                ForEach(menuCustomCommands) { cmd in
                    Button(cmd.name) {
                        session?.executeCustomCommand(cmd)
                    }
                    .disabled(session == nil)
                }
            }

            Divider()

            Button(L10n.tr("menu.commands.new")) {
                session?.customCommandEditorDraft = CustomCommand(
                    name: "",
                    subtitle: "",
                    kind: .insertSnippet,
                    snippetTemplate: ""
                )
            }
            .disabled(session == nil)

            Button(L10n.tr("menu.commands.manage")) {
                session?.isCustomCommandsManagerPresented = true
            }
            .disabled(session == nil)
        }

        // View Menu
        CommandGroup(after: .sidebar) {
            Button(session?.isSidebarVisible == false ? L10n.tr("menu.view.show_sidebar") : L10n.tr("menu.view.hide_sidebar")) {
                session?.isSidebarVisible.toggle()
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .toggleSidebar))
            .disabled(session == nil)

            Divider()

            Button(L10n.tr("view_mode.source")) {
                session?.setViewMode(.editorOnly)
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .viewSource))
            .disabled(session == nil)

            Button(L10n.tr("view_mode.split")) {
                session?.setViewMode(.split)
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .viewSplit))
            .disabled(session == nil)

            Button(L10n.tr("view_mode.preview")) {
                session?.setViewMode(.previewOnly)
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .viewPreview))
            .disabled(session == nil)

            Button(L10n.tr("menu.view.toggle_view")) {
                session?.toggleSourceAndPreview()
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .toggleSourceAndPreview))
            .disabled(session == nil)

            Divider()

            Button(session?.isAuxiliaryPreviewOpen == true ? L10n.tr("menu.view.close_aux_preview") : L10n.tr("menu.view.aux_preview")) {
                if let session {
                    AuxiliaryPreviewWindowManager.shared.toggleAuxiliaryPreview(
                        for: session,
                        onOpenNewMarkdown: { url in openWindow(value: url) }
                    )
                }
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .toggleAuxiliaryPreview))
            .disabled(session == nil)

            Divider()

            Toggle(L10n.tr("menu.view.typewriter"), isOn: $settings.typewriterScrolling)
                .optionalKeyboardShortcut(settings.shortcut(for: .toggleTypewriter))

            Toggle(L10n.tr("menu.view.focus_mode"), isOn: $settings.focusMode)
                .optionalKeyboardShortcut(settings.shortcut(for: .toggleFocusMode))

            Toggle(L10n.tr("menu.view.word_count"), isOn: $settings.showWordCountHUD)
                .optionalKeyboardShortcut(settings.shortcut(for: .toggleWordCountHUD))

            Divider()

            Menu(L10n.tr("menu.view.theme")) {
                ForEach(PreviewTheme.allCases) { builtin in
                    Toggle(builtin.displayName, isOn: Binding(
                        get: { settings.selectedThemeID == builtin.rawValue },
                        set: { if $0 { settings.selectedThemeID = builtin.rawValue } }
                    ))
                }

                if !settings.customThemes.isEmpty || !settings.cssThemes.isEmpty {
                    Divider()
                    ForEach(settings.customThemes) { custom in
                        Toggle(custom.name, isOn: Binding(
                            get: { settings.selectedThemeID == custom.selectionID },
                            set: { if $0 { settings.selectedThemeID = custom.selectionID } }
                        ))
                    }
                    ForEach(settings.cssThemes) { css in
                        Toggle("\(css.name) (CSS)", isOn: Binding(
                            get: { settings.selectedThemeID == css.id },
                            set: { if $0 { settings.selectedThemeID = css.id } }
                        ))
                    }
                }

                Divider()

                Button(L10n.tr("menu.view.open_themes_folder")) {
                    settings.openThemesFolder()
                }
                Button(L10n.tr("menu.view.reload_themes")) {
                    settings.reloadThemesFromDisk(bumpRevision: true, forceBump: true)
                }
            }
        }
    }
}
