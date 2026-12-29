import AppKit
import MakiDuoCore
import Observation
import SwiftUI

// MARK: - SwiftUI Menu Shortcut Bridge

public extension KeyShortcut {
    var swiftUIKeyboardShortcut: SwiftUI.KeyboardShortcut? {
        guard isValidForMenuShortcut, let keyEq = swiftUIKeyEquivalent else { return nil }
        return SwiftUI.KeyboardShortcut(keyEq, modifiers: swiftUIModifiers)
    }

    var swiftUIKeyEquivalent: KeyEquivalent? {
        switch key {
        case "return": return .return
        case "tab": return .tab
        case "space": return .space
        case "escape": return .escape
        case "delete": return .delete
        case "up": return .upArrow
        case "down": return .downArrow
        case "left": return .leftArrow
        case "right": return .rightArrow
        default:
            guard key.count == 1, let ch = key.first else { return nil }
            return KeyEquivalent(ch)
        }
    }

    var swiftUIModifiers: EventModifiers {
        var result: EventModifiers = []
        for mod in modifiers {
            switch mod {
            case .command: result.insert(.command)
            case .shift: result.insert(.shift)
            case .option: result.insert(.option)
            case .control: result.insert(.control)
            }
        }
        return result
    }

    /// Parses a macOS `NSEvent` keyDown into a normalized `KeyShortcut`.
    static func from(nsEvent event: NSEvent) -> KeyShortcut? {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        var mods: [ShortcutModifier] = []
        if flags.contains(.control) { mods.append(.control) }
        if flags.contains(.option) { mods.append(.option) }
        if flags.contains(.shift) { mods.append(.shift) }
        if flags.contains(.command) { mods.append(.command) }

        let keyString: String?
        switch event.keyCode {
        case 36: keyString = "return"
        case 48: keyString = "tab"
        case 49: keyString = "space"
        case 51, 117: keyString = "delete"
        case 53: keyString = "escape"
        case 123: keyString = "left"
        case 124: keyString = "right"
        case 125: keyString = "down"
        case 126: keyString = "up"
        default:
            let raw = (event.charactersIgnoringModifiers ?? "").lowercased()
            if raw.count == 1, let scalar = raw.unicodeScalars.first, scalar.value >= 33 && scalar.value <= 126 {
                keyString = raw
            } else {
                keyString = nil
            }
        }

        guard let keyString else { return nil }
        return KeyShortcut(key: keyString, modifiers: mods)
    }
}

public extension View {
    @ViewBuilder
    func optionalKeyboardShortcut(_ shortcut: KeyShortcut?) -> some View {
        if let sc = shortcut?.swiftUIKeyboardShortcut {
            self.keyboardShortcut(sc)
        } else {
            self
        }
    }
}

// MARK: - Shortcut Recording Coordinator & Settings Tab View

@Observable
@MainActor
final class ShortcutSettingsLocalState {
    var searchQuery: String = ""
    var recordingAction: ShortcutActionID? = nil
    var hintMessage: String? = nil
    var hintIsWarning: Bool = false

    private var eventMonitor: Any?

    func startRecording(
        for action: ShortcutActionID,
        settings: AppSettingsStore
    ) {
        stopRecording()
        recordingAction = action
        hintMessage = L10n.tr("shortcut.recording_prompt", action.title)
        hintIsWarning = false

        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            MainActor.assumeIsolated {
                guard let self, let activeAction = self.recordingAction else { return }

                // Escape cancels recording
                if event.keyCode == 53 && event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty {
                    self.stopRecording()
                    self.hintMessage = nil
                    return
                }

                // Bare Delete / Backspace clears shortcut
                if (event.keyCode == 51 || event.keyCode == 117) &&
                   event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty {
                    settings.setShortcut(nil, for: activeAction)
                    self.stopRecording()
                    self.hintMessage = L10n.tr("shortcut.cleared_hint", activeAction.title)
                    self.hintIsWarning = false
                    return
                }

                guard let parsed = KeyShortcut.from(nsEvent: event) else {
                    self.hintMessage = L10n.tr("shortcut.unrecognized_key")
                    self.hintIsWarning = true
                    return
                }

                guard parsed.isValidForMenuShortcut else {
                    self.hintMessage = L10n.tr("shortcut.require_modifier")
                    self.hintIsWarning = true
                    return
                }

                let conflicts = settings.shortcutMap.conflicts(for: parsed, excluding: activeAction)
                settings.setShortcut(parsed, for: activeAction)
                self.stopRecording()

                if !conflicts.isEmpty {
                    let names = conflicts.map(\.title).joined(separator: L10n.tr("common.list_separator"))
                    self.hintMessage = L10n.tr("shortcut.assigned_conflict", parsed.displayString, names)
                    self.hintIsWarning = true
                } else {
                    self.hintMessage = L10n.tr("shortcut.assigned_ok", activeAction.title, parsed.displayString)
                    self.hintIsWarning = false
                }
            }
            return nil // Consume keyDown while recording
        }
    }

    func stopRecording() {
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
        recordingAction = nil
    }
}

public struct ShortcutSettingsView: View {
    @Bindable public var settings: AppSettingsStore
    @StateObject private var localHolder = ObservableHolder { ShortcutSettingsLocalState() }

    public init(settings: AppSettingsStore) {
        self.settings = settings
    }

    private var local: ShortcutSettingsLocalState { localHolder.value }

    private func filteredActions(in group: ShortcutGroup) -> [ShortcutActionID] {
        let q = local.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let items = ShortcutActionID.allCases.filter { $0.group == group }
        guard !q.isEmpty else { return items }
        return items.filter { action in
            action.title.lowercased().contains(q) ||
            action.rawValue.lowercased().contains(q) ||
            (settings.shortcut(for: action)?.displayString.lowercased().contains(q) ?? false)
        }
    }

    public var body: some View {
        @Bindable var bindableLocal = local
        let _ = settings.languageRevision
        let conflictMap = settings.shortcutMap.allConflicts()

        VStack(spacing: 0) {
            // Top search & reset bar
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    TextField(L10n.tr("shortcut.search_placeholder"), text: $bindableLocal.searchQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                    if !local.searchQuery.isEmpty {
                        Button {
                            local.searchQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5.5)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 7, style: .continuous))

                Button(L10n.tr("shortcut.reset_all")) {
                    local.stopRecording()
                    settings.resetAllShortcuts()
                    local.hintMessage = L10n.tr("shortcut.reset_all_hint")
                    local.hintIsWarning = false
                }
                .controlSize(.small)
                .disabled(!settings.shortcutMap.hasAnyCustomization)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)

            if let hint = local.hintMessage {
                HStack(spacing: 6) {
                    Image(systemName: local.hintIsWarning ? "exclamationmark.triangle.fill" : "keyboard")
                        .font(.system(size: 11.5))
                        .foregroundStyle(local.hintIsWarning ? Color.orange : Color.accentColor)
                    Text(hint)
                        .font(.system(size: 11.5))
                        .foregroundStyle(local.hintIsWarning ? Color.orange : .secondary)
                        .lineLimit(2)
                    Spacer()
                    if local.recordingAction != nil {
                        Button(L10n.tr("shortcut.cancel_recording")) {
                            local.stopRecording()
                            local.hintMessage = nil
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.accentColor)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(local.hintIsWarning ? Color.orange.opacity(0.09) : Color.accentColor.opacity(0.08))
            }

            Divider()

            Form {
                ForEach(ShortcutGroup.allCases) { group in
                    let items = filteredActions(in: group)
                    if !items.isEmpty {
                        Section(group.displayName) {
                            ForEach(items) { action in
                                shortcutRow(for: action, conflictMap: conflictMap)
                            }
                        }
                    }
                }
            }
            .formStyle(.grouped)
        }
        .onDisappear {
            local.stopRecording()
        }
    }

    @ViewBuilder
    private func shortcutRow(
        for action: ShortcutActionID,
        conflictMap: [KeyShortcut: [ShortcutActionID]]
    ) -> some View {
        let current = settings.shortcut(for: action)
        let isRecording = (local.recordingAction == action)
        let isCustomized = settings.shortcutMap.isCustomized(action)
        let hasConflict = current.map { (conflictMap[$0]?.count ?? 0) > 1 } ?? false

        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1.5) {
                HStack(spacing: 5) {
                    Text(action.title)
                        .font(.system(size: 12.5, weight: isCustomized ? .medium : .regular))
                    if isCustomized {
                        Circle()
                            .fill(Color.accentColor)
                            .frame(width: 5, height: 5)
                            .help(L10n.tr("shortcut.customized_tooltip"))
                    }
                }
                if hasConflict, let sc = current, let others = conflictMap[sc]?.filter({ $0 != action }) {
                    Text(L10n.tr("shortcut.conflict_with", others.map(\.title).joined(separator: L10n.tr("common.list_separator"))))
                        .font(.system(size: 10.5))
                        .foregroundStyle(.orange)
                }
            }

            Spacer(minLength: 8)

            // Key recorder pill button
            Button {
                if isRecording {
                    local.stopRecording()
                    local.hintMessage = nil
                } else {
                    local.startRecording(for: action, settings: settings)
                }
            } label: {
                HStack(spacing: 5) {
                    if isRecording {
                        Text(L10n.tr("shortcut.press_shortcut"))
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(Color.accentColor)
                    } else if let current {
                        Text(current.displayString)
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .foregroundStyle(hasConflict ? Color.orange : .primary)
                    } else {
                        Text(L10n.tr("shortcut.not_set"))
                            .font(.system(size: 11.5))
                            .foregroundStyle(.tertiary)
                    }
                }
                .frame(minWidth: 84)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(
                            isRecording
                                ? Color.accentColor.opacity(0.14)
                                : (hasConflict ? Color.orange.opacity(0.10) : Color.primary.opacity(0.055))
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(
                            isRecording
                                ? Color.accentColor
                                : (hasConflict ? Color.orange.opacity(0.55) : Color.primary.opacity(0.12)),
                            lineWidth: isRecording ? 1.4 : 0.8
                        )
                )
            }
            .buttonStyle(.plain)
            .help(L10n.tr("shortcut.record_tooltip"))

            // Clear button
            Button {
                local.stopRecording()
                settings.setShortcut(nil, for: action)
                local.hintMessage = L10n.tr("shortcut.cleared_hint", action.title)
                local.hintIsWarning = false
            } label: {
                Image(systemName: "xmark.circle")
                    .font(.system(size: 12))
                    .foregroundStyle(current == nil ? .quaternary : .secondary)
            }
            .buttonStyle(.plain)
            .disabled(current == nil)
            .help(L10n.tr("shortcut.clear_tooltip"))

            // Reset single action button
            Button {
                local.stopRecording()
                settings.resetShortcut(for: action)
                local.hintMessage = L10n.tr("shortcut.reset_single_hint", action.title)
                local.hintIsWarning = false
            } label: {
                Image(systemName: "arrow.uturn.backward")
                    .font(.system(size: 11.5))
                    .foregroundStyle(isCustomized ? Color.accentColor : Color.secondary.opacity(0.35))
            }
            .buttonStyle(.plain)
            .disabled(!isCustomized)
            .help(L10n.tr("shortcut.reset_default_tooltip", action.defaultShortcut?.displayString ?? L10n.tr("common.none")))
        }
        .padding(.vertical, 1)
    }
}
