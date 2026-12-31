import AppKit
import MakiDuoCore
import Observation
import SwiftUI

@Observable
@MainActor
final class CommandPaletteLocalState {
    var query: String = ""
    var selectedCategory: CommandPaletteCategory? = nil
    var selectedID: String = ""
}

public struct CommandPaletteSheetView: View {
    public var session: DocumentSession
    public var settings: AppSettingsStore
    public var onOpenNewMarkdown: ((URL) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @StateObject private var localHolder = ObservableHolder { CommandPaletteLocalState() }

    public init(
        session: DocumentSession,
        settings: AppSettingsStore,
        onOpenNewMarkdown: ((URL) -> Void)? = nil
    ) {
        self.session = session
        self.settings = settings
        self.onOpenNewMarkdown = onOpenNewMarkdown
    }

    private var local: CommandPaletteLocalState { localHolder.value }

    private var allEntries: [CommandPaletteEntry] {
        CommandPaletteCatalog.buildEntries(
            customCommands: settings.customCommands,
            templates: DiagramTemplates.all,
            diagnosticCount: session.lintReport.diagnostics.count,
            fixableDiagnosticCount: session.lintReport.fixableCount,
            shortcutMap: settings.shortcutMap
        )
    }

    private var filteredEntries: [CommandPaletteEntry] {
        let base: [CommandPaletteEntry]
        if let cat = local.selectedCategory {
            base = allEntries.filter { $0.category == cat }
        } else {
            base = allEntries
        }
        return CommandPaletteCatalog.filter(entries: base, query: local.query)
    }

    private var activeEntry: CommandPaletteEntry? {
        filteredEntries.first(where: { $0.id == local.selectedID }) ?? filteredEntries.first
    }

    public var body: some View {
        @Bindable var bindableLocal = local
        let _ = settings.languageRevision

        VStack(spacing: 0) {
            // Search header
            HStack(spacing: 10) {
                MakiIconImage(.actionCommand, size: 17)

                TextField(L10n.tr("palette.search_placeholder"), text: $bindableLocal.query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .onSubmit {
                        runActiveEntry()
                    }

                if !local.query.isEmpty {
                    Button {
                        local.query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }

                Button(L10n.tr("common.close")) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                .controlSize(.small)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(.bar)

            // Category filter pills
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    categoryChip(title: L10n.tr("common.all"), category: nil)
                    ForEach(CommandPaletteCategory.allCases, id: \.self) { cat in
                        categoryChip(title: cat.displayName, category: cat)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
            }
            .background(Color.primary.opacity(0.02))

            Divider()

            // Result list
            if filteredEntries.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 24))
                        .foregroundStyle(.tertiary)
                    Text(L10n.tr("palette.no_matches"))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                    Button(L10n.tr("menu.commands.new")) {
                        executeAndDismiss(.createCustomCommand)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 3) {
                            ForEach(filteredEntries) { entry in
                                paletteRow(entry)
                                    .id(entry.id)
                            }
                        }
                        .padding(10)
                    }
                    .onChange(of: local.selectedID) { _, newID in
                        if !newID.isEmpty {
                            proxy.scrollTo(newID, anchor: .center)
                        }
                    }
                }
            }

            Divider()

            // Footer hints & quick custom command actions
            HStack(spacing: 12) {
                HStack(spacing: 8) {
                    Text(L10n.tr("palette.hint_select"))
                    Text(L10n.tr("palette.hint_run"))
                    Text(L10n.tr("palette.hint_close"))
                }
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)

                Spacer()

                Button {
                    executeAndDismiss(.createCustomCommand)
                } label: {
                    Label(L10n.tr("palette.new_command_ellipsis"), systemImage: "plus")
                        .font(.system(size: 11.5))
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)

                Button {
                    executeAndDismiss(.manageCustomCommands)
                } label: {
                    Label(L10n.tr("palette.manage_commands"), systemImage: "slider.horizontal.3")
                        .font(.system(size: 11.5))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(.bar)
        }
        .frame(width: 600, height: 440)
        .onKeyPress(.downArrow) {
            moveSelection(delta: 1)
            return .handled
        }
        .onKeyPress(.upArrow) {
            moveSelection(delta: -1)
            return .handled
        }
        .onAppear {
            local.selectedID = filteredEntries.first?.id ?? ""
        }
    }

    private func categoryChip(title: String, category: CommandPaletteCategory?) -> some View {
        let isSelected = (local.selectedCategory == category)
        return Button {
            local.selectedCategory = category
            local.selectedID = filteredEntries.first?.id ?? ""
        } label: {
            Text(title)
                .font(.system(size: 11.5, weight: isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(
                    Capsule(style: .continuous)
                        .fill(isSelected ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.05))
                )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func paletteRow(_ entry: CommandPaletteEntry) -> some View {
        let isSel = (activeEntry?.id == entry.id)
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isSel ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.045))
                MakiIconImage(makiIcon(for: entry), size: 15.5)
            }
            .frame(width: 26, height: 26)

            VStack(alignment: .leading, spacing: 1.5) {
                HStack(spacing: 6) {
                    Text(entry.title)
                        .font(.system(size: 12.5, weight: isSel ? .semibold : .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if let badge = entry.badge, !badge.isEmpty {
                        Text(badge)
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(entry.category == .custom ? Color.accentColor : .secondary)
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 1.5)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(entry.category == .custom ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.06))
                            )
                    }
                }

                if !entry.subtitle.isEmpty {
                    Text(entry.subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            Text(entry.category.displayName)
                .font(.system(size: 10.5))
                .foregroundStyle(.tertiary)

            if let shortcut = entry.shortcut {
                Text(shortcut)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.primary.opacity(0.06))
                    )
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSel ? Color.accentColor.opacity(0.13) : Color.clear)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            local.selectedID = entry.id
            executeAndDismiss(entry.action)
        }
    }

    private func makiIcon(for entry: CommandPaletteEntry) -> MakiIconName {
        if case .openAIAssistant = entry.action {
            return .actionAI
        }
        switch entry.category {
        case .custom:
            if case .createCustomCommand = entry.action { return .actionInsert }
            if case .manageCustomCommands = entry.action { return .actionOptions }
            return .tabCommands
        case .formatAndLint:
            switch entry.action {
            case .formatDocument, .formatSelection: return .actionFormat
            case .fixAllDiagnostics: return .actionAutofix
            default: return .actionLint
            }
        case .document:
            if case .presentExport = entry.action { return .actionExport }
            return .docMarkdown
        case .edit: return .modeSource
        case .view:
            switch entry.action {
            case .setViewMode(.editorOnly): return .modeSource
            case .setViewMode(.previewOnly): return .modePreview
            case .toggleSidebar: return .navSidebar
            case .toggleAuxiliaryPreview: return .actionAuxOpen
            default: return .modeSplit
            }
        case .template: return .tabEngines
        case .theme: return .tabAppearance
        }
    }

    private func moveSelection(delta: Int) {
        let items = filteredEntries
        guard !items.isEmpty else { return }
        if let currentIdx = items.firstIndex(where: { $0.id == activeEntry?.id }) {
            let nextIdx = (currentIdx + delta + items.count) % items.count
            local.selectedID = items[nextIdx].id
        } else {
            local.selectedID = items[0].id
        }
    }

    private func runActiveEntry() {
        guard let entry = activeEntry else { return }
        executeAndDismiss(entry.action)
    }

    private func executeAndDismiss(_ action: CommandPaletteAction) {
        dismiss()
        Task { @MainActor in
            await Task.yield()
            session.executePaletteAction(
                action,
                settings: settings,
                openNewWindowHandler: onOpenNewMarkdown
            )
        }
    }
}

// MARK: - Shell Command Output Viewer Sheet

public struct CommandOutputSheetView: View {
    public let presentation: DocumentSession.CommandOutputPresentation
    public var session: DocumentSession
    @Environment(\.dismiss) private var dismiss

    public init(presentation: DocumentSession.CommandOutputPresentation, session: DocumentSession) {
        self.presentation = presentation
        self.session = session
    }

    private var succeeded: Bool {
        !presentation.timedOut && presentation.exitCode == 0
    }

    public var body: some View {
        let _ = AppSettingsStore.shared.languageRevision
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: succeeded ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(succeeded ? Color.green : Color.orange)

                VStack(alignment: .leading, spacing: 2) {
                    Text(presentation.commandName)
                        .font(.system(size: 14, weight: .semibold))
                    Text(presentation.timedOut ? L10n.tr("output.timed_out") : L10n.tr("output.exit_code", Int(presentation.exitCode)))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }

            if !presentation.stdout.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text(L10n.tr("output.stdout"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                    ScrollView {
                        Text(presentation.stdout)
                            .font(.system(size: 12, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                    }
                    .frame(minHeight: 110, maxHeight: 220)
                    .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(nsColor: .separatorColor), lineWidth: 0.8))
                }
            }

            if !presentation.stderr.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text(L10n.tr("output.stderr"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.orange)
                    ScrollView {
                        Text(presentation.stderr)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(.orange)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                    }
                    .frame(minHeight: 70, maxHeight: 150)
                    .background(Color.orange.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.orange.opacity(0.25), lineWidth: 0.8))
                }
            }

            if presentation.stdout.isEmpty && presentation.stderr.isEmpty {
                Text(L10n.tr("output.empty"))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 60)
            }

            HStack(spacing: 10) {
                if !presentation.stdout.isEmpty {
                    Button(L10n.tr("output.copy")) {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(presentation.stdout, forType: .string)
                        session.showToast(L10n.tr("output.copied_toast"))
                    }
                    Button(L10n.tr("output.insert_at_cursor")) {
                        let ns = session.markdownText as NSString
                        let loc = min(session.selectedRange.location, ns.length)
                        let len = min(session.selectedRange.length, ns.length - loc)
                        session.applyProgrammaticReplacement(TextReplacement(
                            replaceRange: NSRange(location: loc, length: len),
                            replacementText: presentation.stdout,
                            newSelectedRange: NSRange(location: loc + (presentation.stdout as NSString).length, length: 0)
                        ))
                        dismiss()
                    }
                }

                Spacer()

                Button(L10n.tr("common.done")) {
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(18)
        .frame(width: 520)
    }
}
