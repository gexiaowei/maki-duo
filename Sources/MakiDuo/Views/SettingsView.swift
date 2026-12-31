import AppKit
import MakiDuoCore
import Observation
import SwiftUI
import UniformTypeIdentifiers

struct ThemeEditorPresentation: Identifiable {
    let id = UUID()
    let theme: CustomThemeDefinition
    let isNew: Bool
}

enum PendingThemeDeletion: Identifiable {
    case custom(CustomThemeDefinition)
    case css(CSSThemeFile)

    var id: String {
        switch self {
        case .custom(let t): return "custom:\(t.id)"
        case .css(let f): return f.id
        }
    }

    var displayName: String {
        switch self {
        case .custom(let t): return t.name
        case .css(let f): return f.name
        }
    }
}

@Observable
@MainActor
final class SettingsLocalState {
    var editorPresentation: ThemeEditorPresentation?
    var pendingDeletion: PendingThemeDeletion?
    var themeStatusError: String?
}

public struct SettingsView: View {
    @Bindable var settings: AppSettingsStore
    @StateObject private var localHolder = ObservableHolder { SettingsLocalState() }

    private var local: SettingsLocalState { localHolder.value }

    public init(settings: AppSettingsStore) {
        self.settings = settings
    }

    public var body: some View {
        @Bindable var bindableLocal = local
        let _ = settings.languageRevision

        TabView {
            appearanceTab
                .tabItem {
                    MakiIconLabel(L10n.tr("settings.tab.appearance"), icon: .tabAppearance, size: 18)
                }

            editorTab
                .tabItem {
                    MakiIconLabel(L10n.tr("settings.tab.editor"), icon: .modeSource, size: 18)
                }

            formatAndLintTab
                .tabItem {
                    MakiIconLabel(L10n.tr("settings.tab.format_lint"), icon: .tabFormat, size: 18)
                }

            customCommandsTab
                .tabItem {
                    MakiIconLabel(L10n.tr("settings.tab.commands"), icon: .tabCommands, size: 18)
                }

            shortcutsTab
                .tabItem {
                    MakiIconLabel(L10n.tr("settings.tab.shortcuts"), icon: .actionCommand, size: 18)
                }

            assetsAndLinksTab
                .tabItem {
                    MakiIconLabel(L10n.tr("settings.tab.files_links"), icon: .tabLinks, size: 18)
                }

            diagramsAndPrivacyTab
                .tabItem {
                    MakiIconLabel(L10n.tr("settings.tab.engines"), icon: .tabEngines, size: 18)
                }

            AISettingsTabView(settings: settings)
                .tabItem {
                    MakiIconLabel(L10n.tr("settings.tab.ai"), icon: .tabAI, size: 18)
                }
        }
        .frame(width: 650, height: 560)
        .sheet(item: $bindableLocal.editorPresentation) { item in
            CustomThemeEditorSheet(
                initialTheme: item.theme,
                isNew: item.isNew,
                onSave: { updated, applyNow in
                    do {
                        try settings.saveCustomTheme(updated, selectAfterSave: applyNow)
                        local.themeStatusError = nil
                        local.editorPresentation = nil
                    } catch {
                        local.themeStatusError = L10n.tr("settings.appearance.save_error", error.localizedDescription)
                    }
                },
                onCancel: {
                    local.editorPresentation = nil
                }
            )
        }
        .alert(
            L10n.tr("settings.appearance.delete_alert_title"),
            isPresented: Binding(
                get: { local.pendingDeletion != nil },
                set: { if !$0 { local.pendingDeletion = nil } }
            ),
            presenting: local.pendingDeletion
        ) { target in
            Button(L10n.tr("common.cancel"), role: .cancel) {
                local.pendingDeletion = nil
            }
            Button(L10n.tr("common.delete"), role: .destructive) {
                performDelete(target)
                local.pendingDeletion = nil
            }
        } message: { target in
            switch target {
            case .custom(let t):
                Text(L10n.tr("settings.appearance.delete_custom_msg", t.name))
            case .css(let f):
                Text(L10n.tr("settings.appearance.delete_css_msg", f.fileURL.lastPathComponent))
            }
        }
    }

    // MARK: - Tab 1: Appearance

    private var appearanceTab: some View {
        let allItems = settings.allThemeCatalogItems
        let builtinItems = allItems.filter { $0.source == .builtin }
        let userItems = allItems.filter { $0.source != .builtin }

        return Form {
            Section(L10n.tr("settings.appearance.section_main")) {
                Picker(L10n.tr("language.label"), selection: $settings.appLanguage) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(lang.displayName).tag(lang)
                    }
                }
                Text(L10n.tr("language.restart_hint"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)

                Picker(L10n.tr("settings.appearance.mode"), selection: $settings.appearanceMode) {
                    ForEach(AppearanceMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.tr("settings.appearance.builtin_themes"))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                        ForEach(builtinItems) { item in
                            ThemeSwatchCard(
                                item: item,
                                isSelected: settings.selectedThemeID == item.id
                            ) {
                                settings.selectedThemeID = item.id
                            }
                            .contextMenu {
                                Button(L10n.tr("settings.appearance.duplicate_customize")) {
                                    openNewEditor(basedOn: item.id)
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
            }

            Section {
                VStack(alignment: .leading, spacing: 10) {
                    // Action bar
                    HStack(spacing: 6) {
                        Button {
                            openNewEditor(basedOn: settings.selectedThemeID)
                        } label: {
                            Label(L10n.tr("settings.appearance.new_theme"), systemImage: "plus")
                                .font(.system(size: 11.5))
                        }

                        Button {
                            promptImportTheme()
                        } label: {
                            Label(L10n.tr("common.import_ellipsis"), systemImage: "square.and.arrow.down")
                                .font(.system(size: 11.5))
                        }
                        .help(L10n.tr("settings.appearance.import_tooltip"))

                        Menu {
                            Button(L10n.tr("settings.appearance.new_css_template")) {
                                do {
                                    _ = try settings.createStarterCSSTheme(named: "Custom Style", selectAndOpen: true)
                                    local.themeStatusError = nil
                                } catch {
                                    local.themeStatusError = L10n.tr("settings.appearance.css_create_error", error.localizedDescription)
                                }
                            }
                            Button(settings.hasBaseUserCSS ? L10n.tr("settings.appearance.edit_base_css") : L10n.tr("settings.appearance.create_base_css")) {
                                settings.openBaseUserCSS()
                            }
                            Divider()
                            Button(L10n.tr("settings.appearance.open_themes_dir")) {
                                settings.openThemesFolder()
                            }
                            Button(L10n.tr("settings.appearance.rescan_themes")) {
                                settings.reloadThemesFromDisk(bumpRevision: true, forceBump: true)
                            }
                        } label: {
                            Label(L10n.tr("settings.appearance.css_themes_menu"), systemImage: "folder")
                                .font(.system(size: 11.5))
                        }
                        .fixedSize()

                        Spacer()

                        Button {
                            settings.reloadThemesFromDisk(bumpRevision: true, forceBump: true)
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 11.5))
                        }
                        .buttonStyle(.borderless)
                        .help(L10n.tr("settings.appearance.refresh_tooltip"))
                    }

                    if userItems.isEmpty {
                        HStack(spacing: 8) {
                            Image(systemName: "swatchpalette")
                                .foregroundStyle(.secondary)
                                .font(.system(size: 13))
                            Text(L10n.tr("settings.appearance.empty_custom_hint"))
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 6)
                    } else {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                            ForEach(userItems) { item in
                                ThemeSwatchCard(
                                    item: item,
                                    isSelected: settings.selectedThemeID == item.id
                                ) {
                                    settings.selectedThemeID = item.id
                                }
                                .contextMenu {
                                    contextMenuItems(for: item)
                                }
                            }
                        }
                    }

                    // Active theme management strip
                    activeThemeActionBar

                    if settings.hasBaseUserCSS {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(.green)
                            Text(L10n.tr("settings.appearance.base_css_active"))
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button(L10n.tr("common.edit")) {
                                settings.openBaseUserCSS()
                            }
                            .buttonStyle(.link)
                            .font(.system(size: 11))
                        }
                    }

                    if let themeStatusError = local.themeStatusError {
                        Text(themeStatusError)
                            .font(.system(size: 11))
                            .foregroundStyle(.orange)
                    }
                }
                .padding(.vertical, 3)
            } header: {
                HStack {
                    Text(L10n.tr("settings.appearance.section_custom_themes"))
                    Spacer()
                    if !userItems.isEmpty {
                        Text(L10n.tr("settings.appearance.theme_count", userItems.count))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section(L10n.tr("settings.appearance.section_typography")) {
                HStack {
                    Text(L10n.tr("settings.appearance.font_size"))
                    Spacer()
                    Slider(value: $settings.editorFontSize, in: 12...22, step: 1)
                        .frame(width: 210)
                    Text("\(Int(settings.editorFontSize)) pt")
                        .font(.system(size: 12, design: .monospaced))
                        .frame(width: 44, alignment: .trailing)
                }

                HStack {
                    Text(L10n.tr("settings.appearance.line_height"))
                    Spacer()
                    Slider(value: $settings.lineHeightMultiple, in: 1.35...2.0, step: 0.05)
                        .frame(width: 210)
                    Text(String(format: "%.2fx", settings.lineHeightMultiple))
                        .font(.system(size: 12, design: .monospaced))
                        .frame(width: 44, alignment: .trailing)
                }

                HStack {
                    Text(L10n.tr("settings.appearance.page_width"))
                    Spacer()
                    Slider(value: $settings.maxContentWidth, in: 620...1040, step: 20)
                        .frame(width: 210)
                    Text("\(Int(settings.maxContentWidth)) px")
                        .font(.system(size: 12, design: .monospaced))
                        .frame(width: 48, alignment: .trailing)
                }
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder
    private var activeThemeActionBar: some View {
        let selected = settings.selectedThemeID
        if selected.hasPrefix("custom:"),
           let customID = Optional(String(selected.dropFirst("custom:".count))),
           let theme = settings.customThemes.first(where: { $0.id == customID }) {
            HStack(spacing: 8) {
                Text(L10n.tr("settings.appearance.current_prefix", theme.name))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                Button(L10n.tr("common.edit_ellipsis")) {
                    local.editorPresentation = ThemeEditorPresentation(theme: theme, isNew: false)
                }
                .controlSize(.small)

                Button(L10n.tr("common.export_ellipsis")) {
                    promptExportCustomTheme(theme)
                }
                .controlSize(.small)

                Button(L10n.tr("common.delete"), role: .destructive) {
                    local.pendingDeletion = .custom(theme)
                }
                .controlSize(.small)
            }
            .padding(.top, 2)
        } else if selected.hasPrefix("css:"),
                  let slug = Optional(String(selected.dropFirst("css:".count))),
                  let cssFile = settings.cssThemes.first(where: { $0.slug == slug }) {
            HStack(spacing: 8) {
                Text(L10n.tr("settings.appearance.current_prefix", cssFile.fileURL.lastPathComponent))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                Button(L10n.tr("settings.appearance.open_css")) {
                    NSWorkspace.shared.open(cssFile.fileURL)
                }
                .controlSize(.small)

                Button(L10n.tr("menu.file.reveal_in_finder")) {
                    NSWorkspace.shared.activateFileViewerSelecting([cssFile.fileURL])
                }
                .controlSize(.small)

                Button(L10n.tr("common.delete"), role: .destructive) {
                    local.pendingDeletion = .css(cssFile)
                }
                .controlSize(.small)
            }
            .padding(.top, 2)
        } else {
            HStack(spacing: 8) {
                Text(L10n.tr("settings.appearance.current_builtin", settings.resolvedActiveTheme.displayName))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                Spacer()
                Button(L10n.tr("settings.appearance.duplicate_customize")) {
                    openNewEditor(basedOn: selected)
                }
                .controlSize(.small)
            }
            .padding(.top, 2)
        }
    }

    @ViewBuilder
    private func contextMenuItems(for item: ThemeCatalogItem) -> some View {
        switch item.source {
        case .builtin:
            Button(L10n.tr("settings.appearance.duplicate_customize")) {
                openNewEditor(basedOn: item.id)
            }
        case .custom:
            if let customID = item.id.split(separator: ":", maxSplits: 1).last.map(String.init),
               let theme = settings.customThemes.first(where: { $0.id == customID }) {
                Button(L10n.tr("common.edit_ellipsis")) {
                    local.editorPresentation = ThemeEditorPresentation(theme: theme, isNew: false)
                }
                Button(L10n.tr("common.duplicate_ellipsis")) {
                    openNewEditor(basedOn: item.id)
                }
                Button(L10n.tr("settings.appearance.export_json_css")) {
                    promptExportCustomTheme(theme)
                }
                Divider()
                Button(L10n.tr("common.delete"), role: .destructive) {
                    local.pendingDeletion = .custom(theme)
                }
            }
        case .cssFile:
            if let slug = item.id.split(separator: ":", maxSplits: 1).last.map(String.init),
               let cssFile = settings.cssThemes.first(where: { $0.slug == slug }) {
                Button(L10n.tr("settings.appearance.open_css_default")) {
                    NSWorkspace.shared.open(cssFile.fileURL)
                }
                Button(L10n.tr("menu.file.reveal_in_finder")) {
                    NSWorkspace.shared.activateFileViewerSelecting([cssFile.fileURL])
                }
                Button(L10n.tr("settings.appearance.copy_as_visual")) {
                    openNewEditor(basedOn: item.id)
                }
                Divider()
                Button(L10n.tr("settings.appearance.delete_css_file"), role: .destructive) {
                    local.pendingDeletion = .css(cssFile)
                }
            }
        }
    }

    // MARK: - Theme Actions

    private func openNewEditor(basedOn selectionID: String) {
        let draft = settings.makeEditableDraft(basedOn: selectionID)
        local.editorPresentation = ThemeEditorPresentation(theme: draft, isNew: true)
    }

    private func promptImportTheme() {
        let panel = NSOpenPanel()
        panel.title = L10n.tr("settings.appearance.import_panel_title")
        panel.message = L10n.tr("settings.appearance.import_panel_msg")
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        let cssType = UTType(filenameExtension: "css") ?? .plainText
        panel.allowedContentTypes = [.json, cssType]

        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            _ = try settings.importThemeFile(from: url, selectImported: true)
            local.themeStatusError = nil
        } catch {
            local.themeStatusError = error.localizedDescription
        }
    }

    private func promptExportCustomTheme(_ theme: CustomThemeDefinition) {
        let panel = NSSavePanel()
        panel.title = L10n.tr("settings.appearance.export_panel_title")
        panel.canCreateDirectories = true
        let safeSlug = CustomThemeDefinition.sanitizeID(theme.name)
        panel.nameFieldStringValue = "\(safeSlug).json"
        let cssType = UTType(filenameExtension: "css") ?? .plainText
        panel.allowedContentTypes = [.json, cssType]
        panel.allowsOtherFileTypes = true
        panel.message = L10n.tr("settings.appearance.export_panel_msg")

        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try settings.exportCustomTheme(theme, to: url)
            local.themeStatusError = nil
        } catch {
            local.themeStatusError = L10n.tr("cmd_mgr.export_failed", error.localizedDescription)
        }
    }

    private func performDelete(_ target: PendingThemeDeletion) {
        do {
            switch target {
            case .custom(let theme):
                try settings.deleteCustomTheme(id: theme.id)
            case .css(let file):
                try settings.deleteCSSTheme(slug: file.slug)
            }
            local.themeStatusError = nil
        } catch {
            local.themeStatusError = L10n.tr("settings.appearance.delete_error", error.localizedDescription)
        }
    }

    // MARK: - Tab 2: Editor

    private var editorTab: some View {
        Form {
            Section(L10n.tr("settings.editor.section_view")) {
                Toggle(L10n.tr("menu.view.typewriter"), isOn: $settings.typewriterScrolling)
                Toggle(L10n.tr("menu.view.focus_mode"), isOn: $settings.focusMode)
                Toggle(L10n.tr("settings.editor.show_word_count"), isOn: $settings.showWordCountHUD)
            }

            Section(L10n.tr("settings.editor.section_input")) {
                Toggle(L10n.tr("settings.editor.monospace_font"), isOn: $settings.useMonospaceEditorFont)
                Toggle(L10n.tr("settings.editor.smart_list"), isOn: $settings.smartListContinuation)
                Toggle(L10n.tr("settings.editor.checkbox_writeback"), isOn: $settings.checkboxWritebackEnabled)
                Toggle(L10n.tr("settings.editor.smart_paste"), isOn: $settings.smartPasteEnabled)
                Toggle(L10n.tr("settings.editor.auto_link_url"), isOn: $settings.smartPasteAutoLinkURL)
                Toggle(L10n.tr("settings.editor.download_remote_images"), isOn: $settings.smartPasteDownloadRemoteImages)
                    .disabled(!settings.smartPasteEnabled)
                Toggle(L10n.tr("settings.editor.preview_table_edit"), isOn: $settings.previewTableInlineEditEnabled)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Tab 3: Format & Syntax Lint

    private var formatAndLintTab: some View {
        Form {
            Section(settings.helpText(L10n.tr("settings.format.section_title"), action: .formatDocument)) {
                Toggle(L10n.tr("settings.format.on_save"), isOn: $settings.formatOptions.formatOnSave)
                Toggle(L10n.tr("settings.format.normalize_headings"), isOn: $settings.formatOptions.normalizeHeadings)
                Toggle(L10n.tr("settings.format.align_tables"), isOn: $settings.formatOptions.alignTables)
                Toggle(L10n.tr("settings.format.cjk_spacing"), isOn: $settings.formatOptions.spaceCJKAndLatin)
                Toggle(L10n.tr("settings.format.normalize_lists"), isOn: $settings.formatOptions.normalizeListMarkers)
                if settings.formatOptions.normalizeListMarkers {
                    Picker(L10n.tr("settings.format.unordered_marker"), selection: $settings.formatOptions.unorderedListMarker) {
                        ForEach(UnorderedListMarker.allCases) { marker in
                            Text(marker.displayName).tag(marker)
                        }
                    }
                }
                Toggle(L10n.tr("settings.format.renumber_ordered"), isOn: $settings.formatOptions.renumberOrderedLists)
                Toggle(L10n.tr("settings.format.trim_trailing"), isOn: $settings.formatOptions.trimTrailingWhitespace)
                Toggle(L10n.tr("settings.format.normalize_blanks"), isOn: $settings.formatOptions.normalizeBlankLines)
            }

            Section(settings.helpText(L10n.tr("settings.lint.section_title"), action: .toggleDiagnostics)) {
                Toggle(L10n.tr("settings.lint.enable"), isOn: $settings.lintOptions.enabled)
                Group {
                    Toggle(L10n.tr("settings.lint.headings"), isOn: $settings.lintOptions.checkHeadingHierarchy)
                    Toggle(L10n.tr("settings.lint.style"), isOn: $settings.lintOptions.checkWhitespaceAndStyle)
                    Toggle(L10n.tr("settings.lint.diagrams"), isOn: $settings.lintOptions.checkDiagramBlocks)
                    Toggle(L10n.tr("settings.lint.local_links"), isOn: $settings.lintOptions.checkLocalLinks)
                    Toggle(L10n.tr("settings.lint.empty_code_lang"), isOn: $settings.lintOptions.checkEmptyCodeFenceLanguage)
                }
                .disabled(!settings.lintOptions.enabled)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Tab 4: Custom Commands

    private var customCommandsTab: some View {
        CustomCommandsManagerView(settings: settings, session: nil)
    }

    // MARK: - Tab 5: Keyboard Shortcuts

    private var shortcutsTab: some View {
        ShortcutSettingsView(settings: settings)
    }

    // MARK: - Tab 6: Files & Links

    private var assetsAndLinksTab: some View {
        Form {
            Section(L10n.tr("settings.files.section_image_paste")) {
                Picker(L10n.tr("settings.files.asset_folder"), selection: $settings.assetFolderPolicy) {
                    ForEach(AssetFolderPolicy.allCases) { policy in
                        Text(policy.displayName).tag(policy)
                    }
                }

                HStack {
                    Text(L10n.tr("settings.files.path_preview"))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(settings.assetFolderPolicy.previewMarkdownSample())
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }

            Section(L10n.tr("settings.files.section_image_host")) {
                Picker(L10n.tr("settings.files.upload_method"), selection: $settings.imageUploadConfig.provider) {
                    ForEach(ImageUploadProvider.allCases) { provider in
                        Text(provider.displayName).tag(provider)
                    }
                }

                if settings.imageUploadConfig.provider == .picGoHTTP {
                    TextField(L10n.tr("settings.files.picgo_endpoint"), text: $settings.imageUploadConfig.picGoEndpoint)
                        .font(.system(size: 12, design: .monospaced))
                    Text(L10n.tr("settings.files.picgo_hint"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                } else if settings.imageUploadConfig.provider == .customCommand {
                    TextField(L10n.tr("settings.files.custom_cmd"), text: $settings.imageUploadConfig.customCommandTemplate)
                        .font(.system(size: 12, design: .monospaced))
                    Text(L10n.tr("settings.files.custom_cmd_hint"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                if settings.imageUploadConfig.isUploadEnabled {
                    Toggle(L10n.tr("settings.files.keep_local_copy"), isOn: $settings.imageUploadConfig.keepLocalCopyOnUpload)
                }
            }

            Section(L10n.tr("settings.files.section_links")) {
                Picker(L10n.tr("settings.files.open_linked_doc"), selection: $settings.localMarkdownBehavior) {
                    ForEach(LocalMarkdownOpenBehavior.allCases) { behavior in
                        Text(behavior.displayName).tag(behavior)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Tab 4: Rendering Engines

    private var diagramsAndPrivacyTab: some View {
        Form {
            Section(L10n.tr("settings.engines.section_preview")) {
                Toggle(L10n.tr("toolbar.sync_scroll"), isOn: $settings.syncScrollEnabled)
                Toggle("Mermaid", isOn: $settings.enableMermaid)
                Toggle("Graphviz (DOT)", isOn: $settings.enableGraphviz)
                Toggle("Nomnoml (UML)", isOn: $settings.enableNomnoml)
                Toggle("Markmap", isOn: $settings.enableMarkmap)
                Toggle(L10n.tr("settings.engines.katex"), isOn: $settings.enableKaTeX)
            }

            Section("PlantUML") {
                Picker(L10n.tr("settings.engines.render_source"), selection: $settings.plantUMLMode) {
                    ForEach(PlantUMLRenderMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                if settings.plantUMLMode == .localCLIOnly {
                    HStack {
                        Text(L10n.tr("settings.engines.cli_status"))
                        Spacer()
                        if let path = settings.detectedPlantUMLCLIPath {
                            HStack(spacing: 4) {
                                Image(systemName: "checkmark.circle")
                                    .symbolRenderingMode(.monochrome)
                                    .font(.system(size: 11.5, weight: .semibold))
                                Text(path)
                                    .font(.system(size: 11.5, design: .monospaced))
                            }
                            .foregroundStyle(.green)
                        } else {
                            Text(L10n.tr("settings.engines.cli_not_found"))
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                    }
                } else if settings.plantUMLMode == .customIntranetServer {
                    TextField(L10n.tr("settings.engines.server_url"), text: $settings.plantUMLCustomServerURL)
                        .font(.system(size: 12, design: .monospaced))
                }

                HStack(spacing: 7) {
                    Image(systemName: settings.plantUMLMode.isPrivacyLocked ? "lock.shield" : "exclamationmark.triangle")
                        .symbolRenderingMode(.monochrome)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(settings.plantUMLMode.isPrivacyLocked ? .green : .orange)
                    Text(
                        settings.plantUMLMode.isPrivacyLocked
                            ? L10n.tr("settings.engines.privacy_locked")
                            : L10n.tr("settings.engines.privacy_public")
                    )
                    .font(.system(size: 11.5))
                    .foregroundStyle(settings.plantUMLMode.isPrivacyLocked ? Color.secondary : Color.orange)
                }
            }

            Section(L10n.tr("settings.updates.section")) {
                Toggle(L10n.tr("settings.updates.auto_check"), isOn: $settings.autoCheckUpdatesOnLaunch)

                HStack {
                    Text(L10n.tr("settings.updates.current_version", UpdateCheckController.shared.currentAppVersion))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(
                        UpdateCheckController.shared.isChecking
                            ? L10n.tr("settings.updates.checking")
                            : L10n.tr("menu.app.check_updates")
                    ) {
                        UpdateCheckController.shared.checkForUpdates(userInitiated: true, settings: settings)
                    }
                    .disabled(UpdateCheckController.shared.isChecking)
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct ThemeSwatchCard: View {
    @Environment(\.colorScheme) private var colorScheme
    let item: ThemeCatalogItem
    let isSelected: Bool
    let action: () -> Void

    private var activePalette: ThemeColorPalette {
        if item.forceDark { return item.darkPalette }
        return colorScheme == .dark ? item.darkPalette : item.lightPalette
    }

    var body: some View {
        let p = activePalette
        let bg = Color.fromHex(p.background, fallback: .white)
        let fg = Color.fromHex(p.text, fallback: .primary)
        let accent = Color.fromHex(p.accent, fallback: .blue)

        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                ZStack(alignment: .topTrailing) {
                    VStack(alignment: .leading, spacing: 4) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(fg)
                            .frame(width: 44, height: 5)
                        RoundedRectangle(cornerRadius: 2)
                            .fill(fg.opacity(0.45))
                            .frame(width: 68, height: 3.5)
                        RoundedRectangle(cornerRadius: 2)
                            .fill(accent)
                            .frame(width: 52, height: 3.5)
                    }
                    .padding(7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(bg, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(Color.primary.opacity(0.12), lineWidth: 0.8)
                    )

                    if item.source == .cssFile {
                        Text("CSS")
                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 3))
                            .padding(3)
                    }
                }

                Text(item.name)
                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? Color.accentColor : .primary)
                    .lineLimit(1)
            }
            .padding(7)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.10) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(isSelected ? Color.accentColor : Color.primary.opacity(0.12), lineWidth: isSelected ? 1.6 : 1)
            )
        }
        .buttonStyle(.plain)
    }
}
