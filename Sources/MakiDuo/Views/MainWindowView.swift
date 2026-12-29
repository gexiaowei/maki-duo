import AppKit
import MakiDuoCore
import Observation
import SwiftUI

struct ActiveDocumentSessionKey: FocusedValueKey {
    typealias Value = DocumentSession
}

extension FocusedValues {
    var activeDocumentSession: DocumentSession? {
        get { self[ActiveDocumentSessionKey.self] }
        set { self[ActiveDocumentSessionKey.self] = newValue }
    }
}

@Observable
@MainActor
final class MainWindowLocalState {
    let session: DocumentSession
    var hudMetricIndex: Int = 0
    var isRenameAlertPresented: Bool = false
    var renameDraft: String = ""
    var isViewOptionsPopoverPresented: Bool = false
    var isDocumentPopoverPresented: Bool = false

    init(initialURL: URL?) {
        self.session = DocumentSession(initialURL: initialURL)
    }
}

public struct MainWindowView: View {
    @StateObject private var localHolder: ObservableHolder<MainWindowLocalState>
    @Bindable private var settings = AppSettingsStore.shared
    @Environment(\.openWindow) private var openWindow

    public init(initialURL: URL? = nil) {
        _localHolder = StateObject(wrappedValue: ObservableHolder { MainWindowLocalState(initialURL: initialURL) })
    }

    private var local: MainWindowLocalState { localHolder.value }
    private var session: DocumentSession { localHolder.value.session }

    private var splitVisibility: Binding<NavigationSplitViewVisibility> {
        Binding(
            get: { session.isSidebarVisible ? .all : .detailOnly },
            set: { session.isSidebarVisible = ($0 != .detailOnly) }
        )
    }

    public var body: some View {
        @Bindable var bindableSession = session
        @Bindable var bindableLocal = local

        NavigationSplitView(columnVisibility: splitVisibility) {
            OutlineSidebarView(session: session)
                .navigationSplitViewColumnWidth(min: 195, ideal: 230, max: 300)
        } detail: {
            detailContentArea
                .toolbar {
                    leadingToolbarContent
                    if #available(macOS 26.0, *) {
                        ToolbarSpacer(.flexible)
                    } else {
                        ToolbarItem(placement: .principal) {
                            Spacer()
                        }
                    }
                    trailingToolbarContent
                }
        }
        .navigationTitle(session.displayTitle)
        .focusedSceneValue(\.activeDocumentSession, session)
        .sheet(isPresented: $bindableSession.isQuickInsertPresented) {
            QuickInsertSheetView(session: session)
        }
        .sheet(isPresented: $bindableSession.isExportSheetPresented) {
            ExportSheetView(session: session, settings: settings)
        }
        .sheet(isPresented: $bindableSession.isCommandPalettePresented) {
            CommandPaletteSheetView(
                session: session,
                settings: settings,
                onOpenNewMarkdown: { url in openWindow(value: url) }
            )
        }
        .sheet(isPresented: $bindableSession.isCustomCommandsManagerPresented) {
            CustomCommandsManagerView(
                settings: settings,
                session: session,
                onDismissModal: { session.isCustomCommandsManagerPresented = false }
            )
            .frame(width: 600, height: 470)
        }
        .sheet(item: $bindableSession.customCommandEditorDraft) { draft in
            CustomCommandEditorSheetView(
                initialCommand: draft,
                isEditingExisting: settings.customCommands.contains(where: { $0.id == draft.id })
            ) { saved in
                settings.upsertCustomCommand(saved)
                session.showToast("✓ 已保存自定义命令「\(saved.name)」")
            }
        }
        .sheet(item: $bindableSession.tableEditorContext) { context in
            TableEditorSheetView(context: context) { updatedTable in
                session.commitTableEditor(table: updatedTable, context: context)
            }
        }
        .sheet(item: $bindableSession.commandOutputPresentation) { output in
            CommandOutputSheetView(presentation: output, session: session)
        }
        .onChange(of: settings.lintConfigRevision) { _, _ in
            session.runLintNow()
        }
        .alert("重命名文稿", isPresented: $bindableLocal.isRenameAlertPresented) {
            TextField("文件名", text: $bindableLocal.renameDraft)
            Button("取消", role: .cancel) {}
            Button("重命名") {
                session.renameCurrentFile(to: local.renameDraft)
            }
        }
        .alert(
            "创建关联 Markdown 文稿？",
            isPresented: Binding(
                get: { session.missingMarkdownCandidateURL != nil },
                set: { if !$0 { session.missingMarkdownCandidateURL = nil } }
            ),
            presenting: session.missingMarkdownCandidateURL
        ) { targetURL in
            Button("取消", role: .cancel) {
                session.missingMarkdownCandidateURL = nil
            }
            Button("立即创建并打开") {
                session.createAndOpenMissingMarkdown(targetURL)
            }
        } message: { targetURL in
            Text("未找到「\(targetURL.lastPathComponent)」，是否在同级目录创建并立即跳转？")
        }
        .onOpenURL { incomingURL in
            session.navigateToMarkdownFile(incomingURL, pushBackHistory: session.fileURL != nil)
        }
    }

    // MARK: - Unified Fixed-Metric Toolbar Items (Every icon button is exact 32x28pt inside 34pt capsules)

    @ToolbarContentBuilder
    private var leadingToolbarContent: some ToolbarContent {
        if #available(macOS 26.0, *) {
            ToolbarItem(placement: .navigation) {
                leadingNavigationCapsuleRow
            }
            .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .navigation) {
                leadingNavigationCapsuleRow
            }
        }
    }

    @ToolbarContentBuilder
    private var trailingToolbarContent: some ToolbarContent {
        if #available(macOS 26.0, *) {
            ToolbarItem(placement: .primaryAction) {
                HStack(spacing: 10) {
                    centerModeCapsule
                    trailingActionsCapsuleRow
                }
            }
            .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .primaryAction) {
                HStack(spacing: 10) {
                    centerModeCapsule
                    trailingActionsCapsuleRow
                }
            }
        }
    }

    private var leadingNavigationCapsuleRow: some View {
        @Bindable var bindableLocal = local
        return HStack(spacing: 8) {
            MakiToolbarCapsule {
                MakiToolbarIconButton(
                    icon: .navBack,
                    help: "后退",
                    isDisabled: !session.canGoBack
                ) {
                    session.goBack()
                }
                MakiToolbarIconButton(
                    icon: .navForward,
                    help: "前进",
                    isDisabled: !session.canGoForward
                ) {
                    session.goForward()
                }
            }

            Button {
                local.isDocumentPopoverPresented.toggle()
            } label: {
                HStack(spacing: 6) {
                    MakiIconImage(.docMarkdown, size: 17)
                    Text(session.displayTitle)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if session.isDirty {
                        Circle()
                            .fill(Color.accentColor)
                            .frame(width: 6, height: 6)
                    }
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 11)
                .frame(height: 34)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color.primary.opacity(0.045))
                )
                .overlay(
                    Capsule(style: .continuous)
                        .stroke(Color.primary.opacity(0.085), lineWidth: 0.75)
                )
                .contentShape(Capsule(style: .continuous))
            }
            .buttonStyle(.plain)
            .help("文稿操作")
            .popover(isPresented: $bindableLocal.isDocumentPopoverPresented, arrowEdge: .bottom) {
                documentMenuPopoverContent
            }
        }
    }

    private var centerModeCapsule: some View {
        MakiToolbarCapsule {
            MakiToolbarIconButton(
                icon: .modeSource,
                help: settings.helpText("源码", action: .viewSource),
                isSelected: session.viewMode == .editorOnly
            ) {
                session.setViewMode(.editorOnly)
            }
            MakiToolbarIconButton(
                icon: .modeSplit,
                help: settings.helpText("双栏", action: .viewSplit),
                isSelected: session.viewMode == .split
            ) {
                session.setViewMode(.split)
            }
            MakiToolbarIconButton(
                icon: .modePreview,
                help: settings.helpText("预览", action: .viewPreview),
                isSelected: session.viewMode == .previewOnly
            ) {
                session.setViewMode(.previewOnly)
            }
        }
    }

    private var trailingActionsCapsuleRow: some View {
        @Bindable var bindableLocal = local
        return HStack(spacing: 8) {
            MakiToolbarCapsule {
                MakiToolbarIconButton(
                    icon: .actionInsert,
                    help: settings.helpText("插入模板", action: .quickInsert)
                ) {
                    session.isQuickInsertPresented = true
                }

                MakiToolbarIconButton(
                    icon: .actionFormat,
                    help: settings.helpText("格式化文稿", action: .formatDocument)
                ) {
                    session.formatDocument()
                }

                MakiToolbarIconButton(
                    icon: .actionCommand,
                    help: settings.helpText("命令面板与自定义命令", action: .commandPalette),
                    isSelected: session.isCommandPalettePresented
                ) {
                    session.isCommandPalettePresented = true
                }

                MakiToolbarIconButton(
                    icon: session.isAuxiliaryPreviewOpen ? .actionAuxDock : .actionAuxOpen,
                    help: settings.helpText("副屏预览", action: .toggleAuxiliaryPreview),
                    isSelected: session.isAuxiliaryPreviewOpen
                ) {
                    AuxiliaryPreviewWindowManager.shared.toggleAuxiliaryPreview(
                        for: session,
                        onOpenNewMarkdown: { url in openWindow(value: url) }
                    )
                }

                MakiToolbarIconButton(
                    icon: .actionExport,
                    help: settings.helpText("导出", action: .exportDocument)
                ) {
                    session.presentExportSheet()
                }

                MakiToolbarIconButton(
                    icon: .actionOptions,
                    help: "视图选项",
                    isSelected: local.isViewOptionsPopoverPresented
                ) {
                    local.isViewOptionsPopoverPresented.toggle()
                }
                .popover(isPresented: $bindableLocal.isViewOptionsPopoverPresented, arrowEdge: .bottom) {
                    viewOptionsPopoverContent
                }
            }
        }
    }

    // MARK: - Clean Native Popovers (Preserves Full Duotone Toolbar Icons without NSPopUpButton Grey Tinting!)

    private var documentMenuPopoverContent: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(session.parentFolderDisplayPath)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.bottom, 2)

            Divider()

            popoverActionRow("重命名…") {
                local.isDocumentPopoverPresented = false
                local.renameDraft = session.displayTitle
                local.isRenameAlertPresented = true
            }
            popoverActionRow("移至…") {
                local.isDocumentPopoverPresented = false
                session.moveCurrentFile()
            }
            popoverActionRow("另存为…") {
                local.isDocumentPopoverPresented = false
                _ = session.saveAs()
            }

            Divider()

            popoverActionRow("在访达中显示") {
                local.isDocumentPopoverPresented = false
                session.revealInFinder()
            }
            popoverActionRow("拷贝路径") {
                local.isDocumentPopoverPresented = false
                session.copyFilePath()
            }

            Divider()

            popoverActionRow("导出…") {
                local.isDocumentPopoverPresented = false
                Task { @MainActor in
                    await Task.yield()
                    session.presentExportSheet()
                }
            }
            popoverActionRow("打印…") {
                local.isDocumentPopoverPresented = false
                Task {
                    await DocumentExporter.runPrintOperation(session: session, settings: settings)
                }
            }
        }
        .padding(8)
        .frame(width: 190)
    }

    private func popoverActionRow(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .font(.system(size: 12.5))
                Spacer()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var viewOptionsPopoverContent: some View {
        let allThemes = settings.allThemeCatalogItems
        let builtinThemes = allThemes.filter { $0.source == .builtin }
        let customThemes = allThemes.filter { $0.source != .builtin }

        return VStack(alignment: .leading, spacing: 10) {
            Toggle("打字机滚动", isOn: $settings.typewriterScrolling)
            Toggle("专注模式", isOn: $settings.focusMode)
            Toggle("同步滚动", isOn: $settings.syncScrollEnabled)
            Toggle("字数统计", isOn: $settings.showWordCountHUD)

            Divider()

            HStack {
                Text("主题")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                SettingsLink {
                    Text("自定义…")
                        .font(.system(size: 11))
                }
                .buttonStyle(.link)
            }

            HStack(spacing: 6) {
                ForEach(builtinThemes) { item in
                    themeChipButton(item)
                }
            }

            if !customThemes.isEmpty {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                    ForEach(customThemes) { item in
                        themeChipButton(item, fullWidth: true)
                    }
                }
            }
        }
        .font(.system(size: 12.5))
        .padding(12)
        .frame(width: 256)
    }

    private func themeChipButton(_ item: ThemeCatalogItem, fullWidth: Bool = false) -> some View {
        let isSel = (settings.selectedThemeID == item.id)
        return Button {
            settings.selectedThemeID = item.id
        } label: {
            HStack(spacing: 4) {
                if item.source != .builtin {
                    Circle()
                        .fill(Color.fromHex(item.lightPalette.accent, fallback: .accentColor))
                        .frame(width: 6, height: 6)
                }
                Text(item.name)
                    .font(.system(size: 11.5, weight: isSel ? .semibold : .regular))
                    .foregroundStyle(isSel ? Color.accentColor : .primary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .frame(maxWidth: fullWidth ? .infinity : nil, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isSel ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.05))
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Detail Area

    private var detailContentArea: some View {
        ZStack(alignment: .bottomTrailing) {
            workspaceCanvas
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            if settings.showWordCountHUD {
                HStack(spacing: 8) {
                    if session.isUploadingImage {
                        uploadingImageCapsule
                    }
                    if session.isRunningShellCommand {
                        runningCommandCapsule
                    }
                    if settings.lintOptions.enabled {
                        floatingLintStatusCapsule
                    }
                    floatingWordCountCapsule
                }
                .padding(.trailing, 16)
                .padding(.bottom, 12)
            }

            if let toast = session.toastMessage {
                HStack {
                    Spacer()
                    HStack(spacing: 6) {
                        Image(systemName: session.toastIsWarning ? "exclamationmark.triangle" : "checkmark.circle")
                            .symbolRenderingMode(.monochrome)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(session.toastIsWarning ? Color.orange : Color.green)
                        Text(toast)
                            .font(.system(size: 12, weight: .medium))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(.regularMaterial, in: Capsule())
                    .overlay(Capsule().stroke(Color.primary.opacity(0.12), lineWidth: 0.8))
                    .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
                    Spacer()
                }
                .padding(.bottom, 14)
                .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .topTrailing) {
            if session.isFindBarPresented {
                FindReplaceBarView(session: session, settings: settings)
                    .padding(.top, 10)
                    .padding(.trailing, 14)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.16), value: session.isFindBarPresented)
        .animation(.easeOut(duration: 0.14), value: session.isReplaceBarExpanded)
    }

    // MARK: - Split / Single Content Canvas

    @ViewBuilder
    private var workspaceCanvas: some View {
        switch session.viewMode {
        case .editorOnly:
            MakiEditorTextView(
                session: session,
                settings: settings,
                isSingleCenteredColumn: true,
                onOpenMarkdownInNewWindow: { url in openWindow(value: url) }
            )

        case .split:
            HSplitView {
                MakiEditorTextView(
                    session: session,
                    settings: settings,
                    isSingleCenteredColumn: false,
                    onOpenMarkdownInNewWindow: { url in openWindow(value: url) }
                )
                .frame(minWidth: 280, maxWidth: .infinity, maxHeight: .infinity)

                MakiPreviewWebView(
                    session: session,
                    settings: settings,
                    onOpenMarkdownInNewWindow: { url in openWindow(value: url) }
                )
                .frame(minWidth: 300, maxWidth: .infinity, maxHeight: .infinity)
            }

        case .previewOnly:
            MakiPreviewWebView(
                session: session,
                settings: settings,
                onOpenMarkdownInNewWindow: { url in openWindow(value: url) }
            )
        }
    }

    private var uploadingImageCapsule: some View {
        HStack(spacing: 6) {
            ProgressView()
                .controlSize(.mini)
            Text("上传图床中…")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().stroke(Color.primary.opacity(0.10), lineWidth: 0.7))
        .shadow(color: .black.opacity(0.06), radius: 5, y: 2)
    }

    private var runningCommandCapsule: some View {
        HStack(spacing: 6) {
            ProgressView()
                .controlSize(.mini)
            Text("命令执行中…")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().stroke(Color.primary.opacity(0.10), lineWidth: 0.7))
        .shadow(color: .black.opacity(0.06), radius: 5, y: 2)
    }

    private var floatingLintStatusCapsule: some View {
        let report = session.lintReport
        let isClean = report.isEmpty
        let hasError = report.errorCount > 0
        let iconName = isClean ? "checkmark.seal" : (hasError ? "xmark.circle.fill" : "exclamationmark.triangle.fill")
        let tint: Color = isClean ? .green : (hasError ? .red : .orange)
        let label: String = {
            if isClean { return "语法正常" }
            if report.errorCount > 0 && report.warningCount > 0 {
                return "\(report.errorCount) 错误 · \(report.warningCount) 警告"
            }
            return "\(report.diagnostics.count) 处检查提示"
        }()

        return Button {
            session.toggleDiagnosticsPanel()
        } label: {
            HStack(spacing: 5) {
                if isClean {
                    MakiIconImage(.actionLint, size: 13)
                } else {
                    Image(systemName: iconName)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(tint)
                }
                Text(label)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(isClean ? .secondary : .primary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(
                Capsule()
                    .stroke(isClean ? Color.primary.opacity(0.10) : tint.opacity(0.35), lineWidth: 0.7)
            )
            .shadow(color: .black.opacity(0.06), radius: 5, y: 2)
        }
        .buttonStyle(.plain)
        .help(settings.helpText("点击打开或关闭语法检查面板", action: .toggleDiagnostics))
    }

    private var floatingWordCountCapsule: some View {
        let stats = session.analysis.statistics
        let labelText: String = {
            switch local.hudMetricIndex % 3 {
            case 0:
                return "\(stats.wordCount) 字 · 约 \(stats.estimatedReadingMinutes) 分钟"
            case 1:
                return "第 \(session.cursorLine) 行，第 \(session.cursorColumn) 列"
            default:
                return "\(stats.diagramCount) 幅图表 · \(stats.characterCount) 字符"
            }
        }()

        return Button {
            local.hudMetricIndex += 1
        } label: {
            HStack(spacing: 5) {
                if session.isAuxiliaryPreviewOpen {
                    Circle()
                        .fill(Color.green)
                        .frame(width: 6, height: 6)
                }
                Text(labelText)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(
                Capsule()
                    .stroke(Color.primary.opacity(0.10), lineWidth: 0.7)
            )
            .shadow(color: .black.opacity(0.06), radius: 5, y: 2)
        }
        .buttonStyle(.plain)
        .help("点击切换统计维度（⇧⌘W 可隐藏）")
    }
}
