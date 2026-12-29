import AppKit
import MakiDuoCore
import Observation
import SwiftUI
import UniformTypeIdentifiers

@Observable
@MainActor
final class CustomCommandEditorLocalState {
    var id: String
    var name: String
    var subtitle: String
    var aliasesText: String
    var kind: CustomCommandKind
    var isEnabled: Bool
    var showInMenu: Bool

    var snippetTemplate: String

    var findPattern: String
    var replaceTemplate: String
    var useRegex: Bool
    var transformScope: CustomCommandScope

    var shellScript: String
    var shellInputMode: ShellInputMode
    var shellOutputMode: ShellOutputMode
    var timeoutSeconds: Double

    init(command: CustomCommand) {
        self.id = command.id
        self.name = command.name
        self.subtitle = command.subtitle
        self.aliasesText = command.aliases.joined(separator: ", ")
        self.kind = command.kind
        self.isEnabled = command.isEnabled
        self.showInMenu = command.showInMenu
        self.snippetTemplate = command.snippetTemplate
        self.findPattern = command.findPattern
        self.replaceTemplate = command.replaceTemplate
        self.useRegex = command.useRegex
        self.transformScope = command.transformScope
        self.shellScript = command.shellScript
        self.shellInputMode = command.shellInputMode
        self.shellOutputMode = command.shellOutputMode
        self.timeoutSeconds = command.timeoutSeconds
    }

    func buildCommand() -> CustomCommand {
        let aliases = aliasesText
            .split(whereSeparator: { $0 == "," || $0 == "，" })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        return CustomCommand(
            id: id,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            subtitle: subtitle.trimmingCharacters(in: .whitespacesAndNewlines),
            aliases: aliases,
            kind: kind,
            isEnabled: isEnabled,
            showInMenu: showInMenu,
            snippetTemplate: snippetTemplate,
            findPattern: findPattern,
            replaceTemplate: replaceTemplate,
            useRegex: useRegex,
            transformScope: transformScope,
            shellScript: shellScript,
            shellInputMode: shellInputMode,
            shellOutputMode: shellOutputMode,
            timeoutSeconds: timeoutSeconds
        )
    }
}

public struct CustomCommandEditorSheetView: View {
    public let isEditingExisting: Bool
    public let onSave: (CustomCommand) -> Void

    @Environment(\.dismiss) private var dismiss
    @StateObject private var localHolder: ObservableHolder<CustomCommandEditorLocalState>

    public init(
        initialCommand: CustomCommand,
        isEditingExisting: Bool,
        onSave: @escaping (CustomCommand) -> Void
    ) {
        self.isEditingExisting = isEditingExisting
        self.onSave = onSave
        _localHolder = StateObject(wrappedValue: ObservableHolder {
            CustomCommandEditorLocalState(command: initialCommand)
        })
    }

    private var local: CustomCommandEditorLocalState { localHolder.value }

    private var validationError: String? {
        local.buildCommand().validationError
    }

    private static let snippetVariables: [(token: String, label: String)] = [
        ("{{selection}}", "选中文本"),
        ("{{cursor}}", "光标落点"),
        ("{{date}}", "当前日期"),
        ("{{time}}", "当前时间"),
        ("{{filename}}", "文件名"),
        ("{{clipboard}}", "剪贴板")
    ]

    public var body: some View {
        @Bindable var bindableLocal = local

        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(isEditingExisting ? "编辑自定义命令" : "新建自定义命令")
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                Picker("类型", selection: $bindableLocal.kind) {
                    ForEach(CustomCommandKind.allCases) { k in
                        Text(k.displayName).tag(k)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 240)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 13)
            .background(.bar)

            Divider()

            Form {
                Section("基本信息") {
                    TextField("命令名称", text: $bindableLocal.name, prompt: Text("例如：插入 ADR 架构决策记录"))
                    TextField("简介（可选）", text: $bindableLocal.subtitle, prompt: Text("在命令面板中显示的说明文字"))
                    TextField("搜索别名（可选）", text: $bindableLocal.aliasesText, prompt: Text("用逗号分隔，如：adr, decision, 决策"))
                    HStack(spacing: 20) {
                        Toggle("启用该命令", isOn: $bindableLocal.isEnabled)
                        Toggle("显示在菜单栏「命令」中", isOn: $bindableLocal.showInMenu)
                    }
                }

                switch local.kind {
                case .insertSnippet:
                    Section("插入内容") {
                        VStack(alignment: .leading, spacing: 8) {
                            TextEditor(text: $bindableLocal.snippetTemplate)
                                .font(.system(size: 12.5, design: .monospaced))
                                .frame(minHeight: 130, maxHeight: 170)
                                .padding(4)
                                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(nsColor: .separatorColor), lineWidth: 0.8))

                            HStack(spacing: 6) {
                                Text("插入变量：")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                ForEach(Self.snippetVariables, id: \.token) { item in
                                    Button(item.label) {
                                        local.snippetTemplate += item.token
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.mini)
                                    .help(item.token)
                                }
                            }
                        }
                    }

                case .transformText:
                    Section("查找与替换") {
                        TextField("查找内容 / 正则表达式", text: $bindableLocal.findPattern, prompt: Text("例如： “([^”\\n]*)”"))
                            .font(.system(size: 12.5, design: .monospaced))
                        TextField("替换为（支持 $1、$2 捕获组）", text: $bindableLocal.replaceTemplate, prompt: Text("例如：「$1」"))
                            .font(.system(size: 12.5, design: .monospaced))
                        Toggle("使用正则表达式 (Regex)", isOn: $bindableLocal.useRegex)
                        Picker("作用范围", selection: $bindableLocal.transformScope) {
                            ForEach(CustomCommandScope.allCases) { scope in
                                Text(scope.displayName).tag(scope)
                            }
                        }
                    }

                case .shellCommand:
                    Section("Shell 脚本（/bin/zsh）") {
                        VStack(alignment: .leading, spacing: 6) {
                            TextEditor(text: $bindableLocal.shellScript)
                                .font(.system(size: 12.5, design: .monospaced))
                                .frame(minHeight: 100, maxHeight: 140)
                                .padding(4)
                                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(nsColor: .separatorColor), lineWidth: 0.8))

                            Text("可用环境变量：MAKI_FILE_PATH · MAKI_FILE_DIR · MAKI_FILE_NAME · MAKI_LINE")
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }

                        Picker("输入方式", selection: $bindableLocal.shellInputMode) {
                            ForEach(ShellInputMode.allCases) { mode in
                                Text(mode.displayName).tag(mode)
                            }
                        }

                        Picker("输出处理", selection: $bindableLocal.shellOutputMode) {
                            ForEach(ShellOutputMode.allCases) { mode in
                                Text(mode.displayName).tag(mode)
                            }
                        }

                        HStack {
                            Text("超时时间")
                            Spacer()
                            Slider(value: $bindableLocal.timeoutSeconds, in: 3...60, step: 1)
                                .frame(width: 180)
                            Text("\(Int(local.timeoutSeconds)) 秒")
                                .font(.system(size: 12, design: .monospaced))
                                .frame(width: 46, alignment: .trailing)
                        }
                    }
                }
            }
            .formStyle(.grouped)

            Divider()

            HStack(spacing: 10) {
                if let err = validationError {
                    HStack(spacing: 5) {
                        Image(systemName: "exclamationmark.circle")
                            .foregroundStyle(.orange)
                        Text(err)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer()

                Button("取消", role: .cancel) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button("保存命令") {
                    let built = local.buildCommand()
                    onSave(built)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(validationError != nil)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(.bar)
        }
        .frame(width: 560, height: 500)
    }
}

// MARK: - Reusable Custom Commands Manager (Used in Settings & Standalone Modal)

@Observable
@MainActor
final class CustomCommandsManagerLocalState {
    var editingCommand: CustomCommand?
    var isEditingExisting: Bool = false
    var statusBanner: String?
}

public struct CustomCommandsManagerView: View {
    @Bindable public var settings: AppSettingsStore
    public var session: DocumentSession?
    public var onDismissModal: (() -> Void)?

    @StateObject private var localHolder = ObservableHolder { CustomCommandsManagerLocalState() }

    public init(
        settings: AppSettingsStore,
        session: DocumentSession? = nil,
        onDismissModal: (() -> Void)? = nil
    ) {
        self.settings = settings
        self.session = session
        self.onDismissModal = onDismissModal
    }

    private var local: CustomCommandsManagerLocalState { localHolder.value }

    public var body: some View {
        @Bindable var bindableLocal = local

        VStack(spacing: 0) {
            // Top bar
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.accentColor.opacity(0.10))
                    MakiIconImage(.tabCommands, size: 17)
                }
                .frame(width: 30, height: 30)

                VStack(alignment: .leading, spacing: 2) {
                    Text("自定义命令")
                        .font(.system(size: 13.5, weight: .semibold))
                    Text("支持文本片段、正则替换与本地 Shell 命令，可通过 ⇧⌘K 命令面板或菜单栏快速调用")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    local.isEditingExisting = false
                    local.editingCommand = CustomCommand(
                        name: "",
                        subtitle: "",
                        kind: .insertSnippet,
                        snippetTemplate: ""
                    )
                } label: {
                    Label("新建命令", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            Divider()

            if settings.customCommands.isEmpty {
                VStack(spacing: 10) {
                    MakiIconImage(.tabCommands, size: 30)
                    Text("暂无自定义命令")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                    Button("恢复内置示例命令") {
                        settings.resetDefaultCustomCommands()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(settings.customCommands) { cmd in
                            commandRow(cmd)
                        }
                    }
                    .padding(14)
                }
            }

            if let banner = local.statusBanner {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color.accentColor)
                    Text(banner)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(Color.accentColor.opacity(0.08))
            }

            Divider()

            // Bottom utility bar
            HStack(spacing: 8) {
                Button("导入 JSON…") {
                    importCommands()
                }
                .controlSize(.small)

                Button("导出 JSON…") {
                    exportCommands()
                }
                .controlSize(.small)

                Button("在访达中显示") {
                    settings.revealCustomCommandsFile()
                }
                .controlSize(.small)

                Button("恢复示例") {
                    settings.resetDefaultCustomCommands()
                    local.statusBanner = "已补全默认示例命令"
                }
                .controlSize(.small)

                Spacer()

                if let onDismissModal {
                    Button("完成") {
                        onDismissModal()
                    }
                    .keyboardShortcut(.defaultAction)
                    .controlSize(.small)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(.bar)
        }
        .sheet(item: $bindableLocal.editingCommand) { draft in
            CustomCommandEditorSheetView(
                initialCommand: draft,
                isEditingExisting: local.isEditingExisting
            ) { saved in
                settings.upsertCustomCommand(saved)
                local.statusBanner = "已保存命令「\(saved.name)」"
            }
        }
    }

    @ViewBuilder
    private func commandRow(_ cmd: CustomCommand) -> some View {
        HStack(spacing: 10) {
            Toggle("", isOn: Binding(
                get: { cmd.isEnabled },
                set: { newVal in
                    var updated = cmd
                    updated.isEnabled = newVal
                    settings.upsertCustomCommand(updated)
                }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.mini)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(cmd.name)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(cmd.isEnabled ? .primary : .secondary)
                    Text(cmd.kind.badgeName)
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Color.accentColor.opacity(0.11), in: Capsule())
                }
                Text(cmd.subtitle.isEmpty ? previewDetail(for: cmd) : cmd.subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            if let session, cmd.isEnabled {
                Button("运行") {
                    onDismissModal?()
                    Task { @MainActor in
                        await Task.yield()
                        session.executeCustomCommand(cmd)
                    }
                }
                .controlSize(.small)
            }

            Button {
                local.isEditingExisting = true
                local.editingCommand = cmd
            } label: {
                Image(systemName: "pencil")
                    .font(.system(size: 12))
            }
            .buttonStyle(.borderless)
            .help("编辑命令")

            Button {
                _ = settings.duplicateCustomCommand(id: cmd.id)
                local.statusBanner = "已复制命令「\(cmd.name)」"
            } label: {
                Image(systemName: "doc.on.doc")
                    .font(.system(size: 11.5))
            }
            .buttonStyle(.borderless)
            .help("创建副本")

            Button(role: .destructive) {
                settings.deleteCustomCommand(id: cmd.id)
                local.statusBanner = "已删除命令「\(cmd.name)」"
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .help("删除命令")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.035))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 0.7)
        )
    }

    private func previewDetail(for cmd: CustomCommand) -> String {
        switch cmd.kind {
        case .insertSnippet:
            return cmd.snippetTemplate.replacingOccurrences(of: "\n", with: " ")
        case .transformText:
            return "\(cmd.findPattern) → \(cmd.replaceTemplate)"
        case .shellCommand:
            return cmd.shellScript.replacingOccurrences(of: "\n", with: " ; ")
        }
    }

    private func importCommands() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let count = try settings.importCustomCommands(from: url)
            local.statusBanner = "已成功导入 \(count) 条自定义命令"
        } catch {
            local.statusBanner = "导入失败：\(error.localizedDescription)"
        }
    }

    private func exportCommands() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "maki-duo-commands.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try settings.exportCustomCommands(to: url)
            local.statusBanner = "已导出 \(settings.customCommands.count) 条命令至 \(url.lastPathComponent)"
        } catch {
            local.statusBanner = "导出失败：\(error.localizedDescription)"
        }
    }
}
