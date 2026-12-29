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

    private static var snippetVariables: [(token: String, label: String)] {
        [
            ("{{selection}}", L10n.tr("cmd_editor.var.selection")),
            ("{{cursor}}", L10n.tr("cmd_editor.var.cursor")),
            ("{{date}}", L10n.tr("cmd_editor.var.date")),
            ("{{time}}", L10n.tr("cmd_editor.var.time")),
            ("{{filename}}", L10n.tr("cmd_editor.var.filename")),
            ("{{clipboard}}", L10n.tr("cmd_editor.var.clipboard"))
        ]
    }

    public var body: some View {
        @Bindable var bindableLocal = local
        let _ = AppSettingsStore.shared.languageRevision

        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(isEditingExisting ? L10n.tr("cmd_editor.title_edit") : L10n.tr("cmd_editor.title_new"))
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                Picker(L10n.tr("cmd_editor.kind"), selection: $bindableLocal.kind) {
                    ForEach(CustomCommandKind.allCases) { k in
                        Text(k.displayName).tag(k)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 260)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 13)
            .background(.bar)

            Divider()

            Form {
                Section(L10n.tr("cmd_editor.section_basic")) {
                    TextField(L10n.tr("cmd_editor.name_label"), text: $bindableLocal.name, prompt: Text(L10n.tr("cmd_editor.name_prompt")))
                    TextField(L10n.tr("cmd_editor.subtitle_label"), text: $bindableLocal.subtitle, prompt: Text(L10n.tr("cmd_editor.subtitle_prompt")))
                    TextField(L10n.tr("cmd_editor.aliases_label"), text: $bindableLocal.aliasesText, prompt: Text(L10n.tr("cmd_editor.aliases_prompt")))
                    HStack(spacing: 20) {
                        Toggle(L10n.tr("cmd_editor.enable_toggle"), isOn: $bindableLocal.isEnabled)
                        Toggle(L10n.tr("cmd_editor.show_in_menu"), isOn: $bindableLocal.showInMenu)
                    }
                }

                switch local.kind {
                case .insertSnippet:
                    Section(L10n.tr("cmd_editor.section_snippet")) {
                        VStack(alignment: .leading, spacing: 8) {
                            TextEditor(text: $bindableLocal.snippetTemplate)
                                .font(.system(size: 12.5, design: .monospaced))
                                .frame(minHeight: 130, maxHeight: 170)
                                .padding(4)
                                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(nsColor: .separatorColor), lineWidth: 0.8))

                            HStack(spacing: 6) {
                                Text(L10n.tr("cmd_editor.insert_var"))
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
                    Section(L10n.tr("cmd_editor.section_transform")) {
                        TextField(L10n.tr("cmd_editor.find_label"), text: $bindableLocal.findPattern, prompt: Text(L10n.tr("cmd_editor.find_prompt")))
                            .font(.system(size: 12.5, design: .monospaced))
                        TextField(L10n.tr("cmd_editor.replace_label"), text: $bindableLocal.replaceTemplate, prompt: Text(L10n.tr("cmd_editor.replace_prompt")))
                            .font(.system(size: 12.5, design: .monospaced))
                        Toggle(L10n.tr("cmd_editor.use_regex"), isOn: $bindableLocal.useRegex)
                        Picker(L10n.tr("cmd_editor.scope"), selection: $bindableLocal.transformScope) {
                            ForEach(CustomCommandScope.allCases) { scope in
                                Text(scope.displayName).tag(scope)
                            }
                        }
                    }

                case .shellCommand:
                    Section(L10n.tr("cmd_editor.section_shell")) {
                        VStack(alignment: .leading, spacing: 6) {
                            TextEditor(text: $bindableLocal.shellScript)
                                .font(.system(size: 12.5, design: .monospaced))
                                .frame(minHeight: 100, maxHeight: 140)
                                .padding(4)
                                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(nsColor: .separatorColor), lineWidth: 0.8))

                            Text(L10n.tr("cmd_editor.shell_env_hint"))
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }

                        Picker(L10n.tr("cmd_editor.stdin_mode"), selection: $bindableLocal.shellInputMode) {
                            ForEach(ShellInputMode.allCases) { mode in
                                Text(mode.displayName).tag(mode)
                            }
                        }

                        Picker(L10n.tr("cmd_editor.stdout_mode"), selection: $bindableLocal.shellOutputMode) {
                            ForEach(ShellOutputMode.allCases) { mode in
                                Text(mode.displayName).tag(mode)
                            }
                        }

                        HStack {
                            Text(L10n.tr("cmd_editor.timeout"))
                            Spacer()
                            Slider(value: $bindableLocal.timeoutSeconds, in: 3...60, step: 1)
                                .frame(width: 180)
                            Text(L10n.tr("cmd_editor.seconds", Int(local.timeoutSeconds)))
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

                Button(L10n.tr("common.cancel"), role: .cancel) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button(L10n.tr("cmd_editor.save_button")) {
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
        let _ = settings.languageRevision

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
                    Text(L10n.tr("cmd_mgr.title"))
                        .font(.system(size: 13.5, weight: .semibold))
                    Text(L10n.tr("cmd_mgr.subtitle"))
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
                    Label(L10n.tr("cmd_mgr.new_button"), systemImage: "plus")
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
                    Text(L10n.tr("cmd_mgr.empty_title"))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                    Button(L10n.tr("cmd_mgr.restore_presets")) {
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
                Button(L10n.tr("cmd_mgr.import_json")) {
                    importCommands()
                }
                .controlSize(.small)

                Button(L10n.tr("cmd_mgr.export_json")) {
                    exportCommands()
                }
                .controlSize(.small)

                Button(L10n.tr("menu.file.reveal_in_finder")) {
                    settings.revealCustomCommandsFile()
                }
                .controlSize(.small)

                Button(L10n.tr("cmd_mgr.restore_short")) {
                    settings.resetDefaultCustomCommands()
                    local.statusBanner = L10n.tr("cmd_mgr.restored_banner")
                }
                .controlSize(.small)

                Spacer()

                if let onDismissModal {
                    Button(L10n.tr("common.done")) {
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
                local.statusBanner = L10n.tr("cmd_mgr.saved_banner", saved.name)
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
                Button(L10n.tr("common.run")) {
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
            .help(L10n.tr("cmd_mgr.edit_tooltip"))

            Button {
                _ = settings.duplicateCustomCommand(id: cmd.id)
                local.statusBanner = L10n.tr("cmd_mgr.duplicated_banner", cmd.name)
            } label: {
                Image(systemName: "doc.on.doc")
                    .font(.system(size: 11.5))
            }
            .buttonStyle(.borderless)
            .help(L10n.tr("cmd_mgr.duplicate_tooltip"))

            Button(role: .destructive) {
                settings.deleteCustomCommand(id: cmd.id)
                local.statusBanner = L10n.tr("cmd_mgr.deleted_banner", cmd.name)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .help(L10n.tr("cmd_mgr.delete_tooltip"))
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
            local.statusBanner = L10n.tr("cmd_mgr.imported_banner", count)
        } catch {
            local.statusBanner = L10n.tr("cmd_mgr.import_failed", error.localizedDescription)
        }
    }

    private func exportCommands() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "maki-duo-commands.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try settings.exportCustomCommands(to: url)
            local.statusBanner = L10n.tr("cmd_mgr.exported_banner", settings.customCommands.count, url.lastPathComponent)
        } catch {
            local.statusBanner = L10n.tr("cmd_mgr.export_failed", error.localizedDescription)
        }
    }
}
