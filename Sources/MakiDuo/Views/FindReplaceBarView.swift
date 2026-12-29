import AppKit
import MakiDuoCore
import SwiftUI

/// Floating in-document Find & Replace bar (works across Source, Split, and Preview-only modes).
public struct FindReplaceBarView: View {
    public var session: DocumentSession
    @Bindable public var settings: AppSettingsStore

    public init(session: DocumentSession, settings: AppSettingsStore) {
        self.session = session
        self.settings = settings
    }

    private var queryBinding: Binding<String> {
        Binding(
            get: { session.findQuery },
            set: { session.updateFindQuery($0) }
        )
    }

    private var replaceBinding: Binding<String> {
        Binding(
            get: { session.replaceText },
            set: { session.replaceText = $0 }
        )
    }

    private var matchCounterText: String? {
        guard !session.findQuery.isEmpty else { return nil }
        if session.findRegexError != nil {
            return L10n.tr("find.invalid_regex")
        }
        let total = session.displayedFindMatchCount
        if total == 0 {
            return L10n.tr("find.no_results")
        }
        let current = (session.displayedActiveFindMatchIndex ?? 0) + 1
        return "\(current)/\(total)"
    }

    private var isCounterWarning: Bool {
        guard !session.findQuery.isEmpty else { return false }
        return session.findRegexError != nil || session.displayedFindMatchCount == 0
    }

    private var canNavigate: Bool {
        session.findRegexError == nil && session.displayedFindMatchCount > 0
    }

    private var canReplace: Bool {
        !session.findQuery.isEmpty && session.findRegexError == nil && !session.findMatches.isEmpty
    }

    public var body: some View {
        let _ = settings.languageRevision
        VStack(alignment: .leading, spacing: 6) {
            // Row 1: Find controls
            HStack(spacing: 5) {
                Button {
                    session.toggleReplaceBarExpanded()
                } label: {
                    Image(systemName: session.isReplaceBarExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 18, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(settings.helpText(session.isReplaceBarExpanded ? L10n.tr("find.collapse_replace") : L10n.tr("find.expand_replace"), action: .findAndReplace))
                .accessibilityLabel(session.isReplaceBarExpanded ? L10n.tr("find.collapse_replace") : L10n.tr("find.expand_replace"))

                // Find text input + option pills
                HStack(spacing: 5) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)

                    FindInputField(
                        text: queryBinding,
                        placeholder: L10n.tr("find.placeholder"),
                        focusToken: session.findBarFocusToken,
                        onSubmit: { isShift in
                            if isShift {
                                session.findPrevious()
                            } else {
                                session.findNext()
                            }
                        },
                        onCancel: {
                            session.closeFindBar()
                        }
                    )
                    .frame(minWidth: 148, idealWidth: 188, maxWidth: 220, minHeight: 20, maxHeight: 20)

                    if !session.findQuery.isEmpty {
                        Button {
                            session.updateFindQuery("")
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                        .help(L10n.tr("find.clear_query"))
                    }

                    HStack(spacing: 2) {
                        optionToggleButton(
                            label: "Aa",
                            isActive: session.findCaseSensitive,
                            help: L10n.tr("find.case_sensitive")
                        ) {
                            session.toggleFindCaseSensitive()
                        }

                        optionToggleButton(
                            label: "ab",
                            underlined: true,
                            isActive: session.findWholeWord,
                            help: L10n.tr("find.whole_word")
                        ) {
                            session.toggleFindWholeWord()
                        }

                        optionToggleButton(
                            label: ".*",
                            isActive: session.findUseRegex,
                            help: L10n.tr("find.regex")
                        ) {
                            session.toggleFindUseRegex()
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color(nsColor: .textBackgroundColor).opacity(0.85))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .stroke(
                            session.findRegexError != nil
                                ? Color.red.opacity(0.65)
                                : Color.primary.opacity(0.12),
                            lineWidth: 0.8
                        )
                )

                // Match count / regex status badge
                if let counter = matchCounterText {
                    Text(counter)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(isCounterWarning ? Color.red.opacity(0.85) : .secondary)
                        .frame(minWidth: 42, alignment: .center)
                        .help(session.findRegexError ?? L10n.tr("find.match_count"))
                }

                // Previous / Next buttons
                HStack(spacing: 1) {
                    navIconButton(
                        symbol: "chevron.up",
                        disabled: !canNavigate,
                        help: settings.helpText(L10n.tr("menu.edit.find_previous"), action: .findPrevious)
                    ) {
                        session.findPrevious()
                    }

                    navIconButton(
                        symbol: "chevron.down",
                        disabled: !canNavigate,
                        help: settings.helpText(L10n.tr("menu.edit.find_next"), action: .findNext)
                    ) {
                        session.findNext()
                    }
                }

                Button {
                    session.closeFindBar()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(L10n.tr("find.close_tooltip"))
                .accessibilityLabel(L10n.tr("find.close_accessibility"))
            }

            // Row 2: Replace controls (expandable)
            if session.isReplaceBarExpanded {
                HStack(spacing: 5) {
                    Color.clear
                        .frame(width: 18, height: 22)

                    HStack(spacing: 5) {
                        Image(systemName: "arrow.2.squarepath")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)

                        FindInputField(
                            text: replaceBinding,
                            placeholder: session.findUseRegex ? L10n.tr("find.replace_placeholder_regex") : L10n.tr("find.replace_placeholder"),
                            focusToken: 0,
                            onSubmit: { _ in
                                session.replaceCurrentFindMatch()
                            },
                            onCommandSubmit: {
                                session.replaceAllFindMatches()
                            },
                            onCancel: {
                                session.closeFindBar()
                            }
                        )
                        .frame(minWidth: 148, idealWidth: 188, maxWidth: 220, minHeight: 20, maxHeight: 20)

                        if !session.replaceText.isEmpty {
                            Button {
                                session.replaceText = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.tertiary)
                            }
                            .buttonStyle(.plain)
                            .help(L10n.tr("find.clear_replace"))
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color(nsColor: .textBackgroundColor).opacity(0.85))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .stroke(Color.primary.opacity(0.12), lineWidth: 0.8)
                    )

                    Button(L10n.tr("find.replace_button")) {
                        session.replaceCurrentFindMatch()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(!canReplace)
                    .help(L10n.tr("find.replace_tooltip"))

                    Button(L10n.tr("find.replace_all_button")) {
                        session.replaceAllFindMatches()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(!canReplace)
                    .help(L10n.tr("find.replace_all_tooltip"))
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.primary.opacity(0.12), lineWidth: 0.8)
        )
        .shadow(color: .black.opacity(0.14), radius: 12, y: 4)
    }

    private func optionToggleButton(
        label: String,
        underlined: Bool = false,
        isActive: Bool,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 10.5, weight: isActive ? .semibold : .medium, design: .monospaced))
                .underline(underlined)
                .foregroundStyle(isActive ? Color.accentColor : .secondary)
                .frame(minWidth: 20, minHeight: 18)
                .padding(.horizontal, 2)
                .background(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(isActive ? Color.accentColor.opacity(0.16) : Color.clear)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .stroke(isActive ? Color.accentColor.opacity(0.35) : Color.clear, lineWidth: 0.6)
                )
                .contentShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
    }

    private func navIconButton(
        symbol: String,
        disabled: Bool,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(disabled ? Color.secondary.opacity(0.35) : Color.primary)
                .frame(width: 22, height: 22)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Color.primary.opacity(disabled ? 0 : 0.05))
                )
                .contentShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .help(help)
        .accessibilityLabel(help)
    }
}

// MARK: - AppKit-backed Input Field (IME-safe Return/Shift+Return/Cmd+Return/Esc & Instant Focus)

private struct FindInputField: NSViewRepresentable {
    @Binding var text: String
    var placeholder: String
    var focusToken: Int
    var onSubmit: (_ isShift: Bool) -> Void
    var onCommandSubmit: (() -> Void)? = nil
    var onCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField(string: text)
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = NSFont.systemFont(ofSize: 12.5)
        field.placeholderString = placeholder
        field.usesSingleLineMode = true
        field.lineBreakMode = .byTruncatingTail
        field.cell?.isScrollable = true
        field.delegate = context.coordinator
        context.coordinator.textField = field

        if focusToken > 0 {
            context.coordinator.lastFocusToken = focusToken
            focusAndSelectAll(field)
        }
        return field
    }

    func updateNSView(_ nsView: NSTextField, context: Context) {
        context.coordinator.parent = self
        if nsView.placeholderString != placeholder {
            nsView.placeholderString = placeholder
        }

        // Preserve active IME marked text while composing Chinese/Japanese/Korean input
        let isComposing = (nsView.currentEditor() as? NSTextView)?.hasMarkedText() ?? false
        if !isComposing && nsView.stringValue != text {
            nsView.stringValue = text
        }

        if focusToken > 0 && focusToken != context.coordinator.lastFocusToken {
            context.coordinator.lastFocusToken = focusToken
            focusAndSelectAll(nsView)
        }
    }

    private func focusAndSelectAll(_ field: NSTextField) {
        DispatchQueue.main.async {
            guard let window = field.window else { return }
            window.makeFirstResponder(field)
            field.currentEditor()?.selectAll(nil)
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: FindInputField
        weak var textField: NSTextField?
        var lastFocusToken: Int = 0

        init(parent: FindInputField) {
            self.parent = parent
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? NSTextField else { return }
            if parent.text != field.stringValue {
                parent.text = field.stringValue
            }
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                let flags = NSApp.currentEvent?.modifierFlags ?? []
                if flags.contains(.command), let onCommandSubmit = parent.onCommandSubmit {
                    onCommandSubmit()
                    return true
                }
                parent.onSubmit(flags.contains(.shift))
                return true
            }
            if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
                parent.onCancel()
                return true
            }
            return false
        }
    }
}
