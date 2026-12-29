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

        TabView {
            appearanceTab
                .tabItem {
                    MakiIconLabel("外观", icon: .tabAppearance, size: 18)
                }

            editorTab
                .tabItem {
                    MakiIconLabel("编辑器", icon: .modeSource, size: 18)
                }

            formatAndLintTab
                .tabItem {
                    MakiIconLabel("格式化与检查", icon: .tabFormat, size: 18)
                }

            customCommandsTab
                .tabItem {
                    MakiIconLabel("自定义命令", icon: .tabCommands, size: 18)
                }

            shortcutsTab
                .tabItem {
                    MakiIconLabel("快捷键", icon: .actionCommand, size: 18)
                }

            assetsAndLinksTab
                .tabItem {
                    MakiIconLabel("文件与链接", icon: .tabLinks, size: 18)
                }

            diagramsAndPrivacyTab
                .tabItem {
                    MakiIconLabel("渲染引擎", icon: .tabEngines, size: 18)
                }
        }
        .frame(width: 650, height: 540)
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
                        local.themeStatusError = "保存主题失败：\(error.localizedDescription)"
                    }
                },
                onCancel: {
                    local.editorPresentation = nil
                }
            )
        }
        .alert(
            "删除自定义主题？",
            isPresented: Binding(
                get: { local.pendingDeletion != nil },
                set: { if !$0 { local.pendingDeletion = nil } }
            ),
            presenting: local.pendingDeletion
        ) { target in
            Button("取消", role: .cancel) {
                local.pendingDeletion = nil
            }
            Button("删除", role: .destructive) {
                performDelete(target)
                local.pendingDeletion = nil
            }
        } message: { target in
            switch target {
            case .custom(let t):
                Text("将删除自定义主题「\(t.name)」。若当前正在使用该主题，将自动回退到 Typora。")
            case .css(let f):
                Text("将从主题目录中删除「\(f.fileURL.lastPathComponent)」。此操作不可撤销。")
            }
        }
    }

    // MARK: - Tab 1: Appearance

    private var appearanceTab: some View {
        let allItems = settings.allThemeCatalogItems
        let builtinItems = allItems.filter { $0.source == .builtin }
        let userItems = allItems.filter { $0.source != .builtin }

        return Form {
            Section("外观与内置主题") {
                Picker("模式", selection: $settings.appearanceMode) {
                    ForEach(AppearanceMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                VStack(alignment: .leading, spacing: 8) {
                    Text("内置主题")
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
                                Button("复制并自定义…") {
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
                            Label("新建主题…", systemImage: "plus")
                                .font(.system(size: 11.5))
                        }

                        Button {
                            promptImportTheme()
                        } label: {
                            Label("导入…", systemImage: "square.and.arrow.down")
                                .font(.system(size: 11.5))
                        }
                        .help("导入 .json 或 .css 主题文件")

                        Menu {
                            Button("新建 CSS 主题模板…") {
                                do {
                                    _ = try settings.createStarterCSSTheme(named: "Custom Style", selectAndOpen: true)
                                    local.themeStatusError = nil
                                } catch {
                                    local.themeStatusError = "创建 CSS 模板失败：\(error.localizedDescription)"
                                }
                            }
                            Button(settings.hasBaseUserCSS ? "编辑全局 base.user.css" : "创建全局 base.user.css") {
                                settings.openBaseUserCSS()
                            }
                            Divider()
                            Button("打开主题目录") {
                                settings.openThemesFolder()
                            }
                            Button("重新扫描主题目录") {
                                settings.reloadThemesFromDisk(bumpRevision: true, forceBump: true)
                            }
                        } label: {
                            Label("CSS 主题", systemImage: "folder")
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
                        .help("刷新磁盘中的自定义主题")
                    }

                    if userItems.isEmpty {
                        HStack(spacing: 8) {
                            Image(systemName: "swatchpalette")
                                .foregroundStyle(.secondary)
                                .font(.system(size: 13))
                            Text("点击「新建主题…」可视化配色，或将 .css 主题放入主题目录自动加载。")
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
                            Text("已叠加全局样式 base.user.css")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("编辑") {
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
                    Text("自定义主题")
                    Spacer()
                    if !userItems.isEmpty {
                        Text("\(userItems.count) 个")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section("排版") {
                HStack {
                    Text("字号")
                    Spacer()
                    Slider(value: $settings.editorFontSize, in: 12...22, step: 1)
                        .frame(width: 210)
                    Text("\(Int(settings.editorFontSize)) pt")
                        .font(.system(size: 12, design: .monospaced))
                        .frame(width: 44, alignment: .trailing)
                }

                HStack {
                    Text("行距")
                    Spacer()
                    Slider(value: $settings.lineHeightMultiple, in: 1.35...2.0, step: 0.05)
                        .frame(width: 210)
                    Text(String(format: "%.2fx", settings.lineHeightMultiple))
                        .font(.system(size: 12, design: .monospaced))
                        .frame(width: 44, alignment: .trailing)
                }

                HStack {
                    Text("页宽")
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
                Text("当前：\(theme.name)")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                Button("编辑…") {
                    local.editorPresentation = ThemeEditorPresentation(theme: theme, isNew: false)
                }
                .controlSize(.small)

                Button("导出…") {
                    promptExportCustomTheme(theme)
                }
                .controlSize(.small)

                Button("删除", role: .destructive) {
                    local.pendingDeletion = .custom(theme)
                }
                .controlSize(.small)
            }
            .padding(.top, 2)
        } else if selected.hasPrefix("css:"),
                  let slug = Optional(String(selected.dropFirst("css:".count))),
                  let cssFile = settings.cssThemes.first(where: { $0.slug == slug }) {
            HStack(spacing: 8) {
                Text("当前：\(cssFile.fileURL.lastPathComponent)")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                Button("打开 CSS") {
                    NSWorkspace.shared.open(cssFile.fileURL)
                }
                .controlSize(.small)

                Button("在访达中显示") {
                    NSWorkspace.shared.activateFileViewerSelecting([cssFile.fileURL])
                }
                .controlSize(.small)

                Button("删除", role: .destructive) {
                    local.pendingDeletion = .css(cssFile)
                }
                .controlSize(.small)
            }
            .padding(.top, 2)
        } else {
            HStack(spacing: 8) {
                Text("当前：\(settings.resolvedActiveTheme.displayName)（内置）")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("复制并自定义…") {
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
            Button("复制并自定义…") {
                openNewEditor(basedOn: item.id)
            }
        case .custom:
            if let customID = item.id.split(separator: ":", maxSplits: 1).last.map(String.init),
               let theme = settings.customThemes.first(where: { $0.id == customID }) {
                Button("编辑…") {
                    local.editorPresentation = ThemeEditorPresentation(theme: theme, isNew: false)
                }
                Button("复制…") {
                    openNewEditor(basedOn: item.id)
                }
                Button("导出为 JSON / CSS…") {
                    promptExportCustomTheme(theme)
                }
                Divider()
                Button("删除", role: .destructive) {
                    local.pendingDeletion = .custom(theme)
                }
            }
        case .cssFile:
            if let slug = item.id.split(separator: ":", maxSplits: 1).last.map(String.init),
               let cssFile = settings.cssThemes.first(where: { $0.slug == slug }) {
                Button("用默认编辑器打开 CSS") {
                    NSWorkspace.shared.open(cssFile.fileURL)
                }
                Button("在访达中显示") {
                    NSWorkspace.shared.activateFileViewerSelecting([cssFile.fileURL])
                }
                Button("复制为可视主题…") {
                    openNewEditor(basedOn: item.id)
                }
                Divider()
                Button("删除 CSS 文件", role: .destructive) {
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
        panel.title = "导入自定义主题"
        panel.message = "选择 Maki Duo 主题文件（.json 或 .css）"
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
        panel.title = "导出主题"
        panel.canCreateDirectories = true
        let safeSlug = CustomThemeDefinition.sanitizeID(theme.name)
        panel.nameFieldStringValue = "\(safeSlug).json"
        let cssType = UTType(filenameExtension: "css") ?? .plainText
        panel.allowedContentTypes = [.json, cssType]
        panel.allowsOtherFileTypes = true
        panel.message = "保存为 .json（可再次编辑）或修改后缀为 .css（独立 CSS 主题）"

        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try settings.exportCustomTheme(theme, to: url)
            local.themeStatusError = nil
        } catch {
            local.themeStatusError = "导出失败：\(error.localizedDescription)"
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
            local.themeStatusError = "删除失败：\(error.localizedDescription)"
        }
    }

    // MARK: - Tab 2: Editor

    private var editorTab: some View {
        Form {
            Section("视图") {
                Toggle("打字机滚动", isOn: $settings.typewriterScrolling)
                Toggle("专注模式", isOn: $settings.focusMode)
                Toggle("显示字数统计", isOn: $settings.showWordCountHUD)
            }

            Section("输入与粘贴") {
                Toggle("等宽字体 (SF Mono)", isOn: $settings.useMonospaceEditorFont)
                Toggle("列表自动续行", isOn: $settings.smartListContinuation)
                Toggle("任务列表点击回写", isOn: $settings.checkboxWritebackEnabled)
                Toggle("智能粘贴（网页图文自动转 Markdown）", isOn: $settings.smartPasteEnabled)
                Toggle("选中文字粘贴网址自动转为超链接", isOn: $settings.smartPasteAutoLinkURL)
                Toggle("智能粘贴时自动下载网页图片到本地", isOn: $settings.smartPasteDownloadRemoteImages)
                    .disabled(!settings.smartPasteEnabled)
                Toggle("预览区表格支持原地可视化编辑", isOn: $settings.previewTableInlineEditEnabled)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Tab 3: Format & Syntax Lint

    private var formatAndLintTab: some View {
        Form {
            Section(settings.helpText("Markdown 格式化", action: .formatDocument)) {
                Toggle("保存文稿时自动格式化", isOn: $settings.formatOptions.formatOnSave)
                Toggle("规范标题空格与区块空行", isOn: $settings.formatOptions.normalizeHeadings)
                Toggle("对齐 GFM 表格（适配中英文宽字符）", isOn: $settings.formatOptions.alignTables)
                Toggle("中英文混排自动补充空格（盘古之白）", isOn: $settings.formatOptions.spaceCJKAndLatin)
                Toggle("统一无序列表符号并规范缩进", isOn: $settings.formatOptions.normalizeListMarkers)
                if settings.formatOptions.normalizeListMarkers {
                    Picker("无序列表符号", selection: $settings.formatOptions.unorderedListMarker) {
                        ForEach(UnorderedListMarker.allCases) { marker in
                            Text(marker.displayName).tag(marker)
                        }
                    }
                }
                Toggle("有序列表自动连续重排编号", isOn: $settings.formatOptions.renumberOrderedLists)
                Toggle("清理行尾多余空白", isOn: $settings.formatOptions.trimTrailingWhitespace)
                Toggle("合并连续多余空行", isOn: $settings.formatOptions.normalizeBlankLines)
            }

            Section(settings.helpText("实时语法检查", action: .toggleDiagnostics)) {
                Toggle("启用实时语法检查与波浪下划线提示", isOn: $settings.lintOptions.enabled)
                Group {
                    Toggle("检查标题层级跳跃、重复标题与多个 H1", isOn: $settings.lintOptions.checkHeadingHierarchy)
                    Toggle("检查列表符号、行尾空白与多余空行", isOn: $settings.lintOptions.checkWhitespaceAndStyle)
                    Toggle("检查图表代码块结构（Mermaid / Graphviz / PlantUML）", isOn: $settings.lintOptions.checkDiagramBlocks)
                    Toggle("检查本地相对文档与图片路径是否存在", isOn: $settings.lintOptions.checkLocalLinks)
                    Toggle("提示未声明语言的代码块", isOn: $settings.lintOptions.checkEmptyCodeFenceLanguage)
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
            Section("图片粘贴") {
                Picker("存储目录", selection: $settings.assetFolderPolicy) {
                    ForEach(AssetFolderPolicy.allCases) { policy in
                        Text(policy.displayName).tag(policy)
                    }
                }

                HStack {
                    Text("路径预览")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(settings.assetFolderPolicy.previewMarkdownSample())
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }

            Section("图床自动上传") {
                Picker("上传方式", selection: $settings.imageUploadConfig.provider) {
                    ForEach(ImageUploadProvider.allCases) { provider in
                        Text(provider.displayName).tag(provider)
                    }
                }

                if settings.imageUploadConfig.provider == .picGoHTTP {
                    TextField("PicGo / PicList Server 地址", text: $settings.imageUploadConfig.picGoEndpoint)
                        .font(.system(size: 12, design: .monospaced))
                    Text("默认使用 PicGo / PicList 本地监听端口（POST /upload），上传失败时自动保留本地图片。")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                } else if settings.imageUploadConfig.provider == .customCommand {
                    TextField("上传命令", text: $settings.imageUploadConfig.customCommandTemplate)
                        .font(.system(size: 12, design: .monospaced))
                    Text("支持 {{filePath}} 占位符（留空则自动追加路径）；标准输出中最后一个 HTTP(S) 链接将作为图床地址。")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                if settings.imageUploadConfig.isUploadEnabled {
                    Toggle("上传成功后保留本地图片副本", isOn: $settings.imageUploadConfig.keepLocalCopyOnUpload)
                }
            }

            Section("相对链接") {
                Picker("打开关联文档", selection: $settings.localMarkdownBehavior) {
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
            Section("预览与扩展") {
                Toggle("同步滚动", isOn: $settings.syncScrollEnabled)
                Toggle("Mermaid", isOn: $settings.enableMermaid)
                Toggle("Graphviz (DOT)", isOn: $settings.enableGraphviz)
                Toggle("Nomnoml (UML)", isOn: $settings.enableNomnoml)
                Toggle("Markmap", isOn: $settings.enableMarkmap)
                Toggle("KaTeX 数学公式", isOn: $settings.enableKaTeX)
            }

            Section("PlantUML") {
                Picker("渲染源", selection: $settings.plantUMLMode) {
                    ForEach(PlantUMLRenderMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                if settings.plantUMLMode == .localCLIOnly {
                    HStack {
                        Text("CLI 状态")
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
                            Text("未检测到 plantuml")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                    }
                } else if settings.plantUMLMode == .customIntranetServer {
                    TextField("服务地址", text: $settings.plantUMLCustomServerURL)
                        .font(.system(size: 12, design: .monospaced))
                }

                HStack(spacing: 7) {
                    Image(systemName: settings.plantUMLMode.isPrivacyLocked ? "lock.shield" : "exclamationmark.triangle")
                        .symbolRenderingMode(.monochrome)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(settings.plantUMLMode.isPrivacyLocked ? .green : .orange)
                    Text(
                        settings.plantUMLMode.isPrivacyLocked
                            ? "源码仅在本机或受控内网渲染"
                            : "当前使用公网服务渲染"
                    )
                    .font(.system(size: 11.5))
                    .foregroundStyle(settings.plantUMLMode.isPrivacyLocked ? Color.secondary : Color.orange)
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
