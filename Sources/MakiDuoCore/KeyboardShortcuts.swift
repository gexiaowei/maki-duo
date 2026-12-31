import Foundation

public enum ShortcutModifier: String, CaseIterable, Codable, Hashable, Sendable {
    case control = "control"
    case option = "option"
    case shift = "shift"
    case command = "command"

    public var symbol: String {
        switch self {
        case .control: return "⌃"
        case .option: return "⌥"
        case .shift: return "⇧"
        case .command: return "⌘"
        }
    }

    public var sortOrder: Int {
        switch self {
        case .control: return 0
        case .option: return 1
        case .shift: return 2
        case .command: return 3
        }
    }
}

public struct KeyShortcut: Codable, Hashable, Equatable, Sendable {
    public let key: String
    public let modifiers: [ShortcutModifier]

    public init(key: String, modifiers: [ShortcutModifier]) {
        self.key = key.lowercased()
        let unique = Set(modifiers)
        self.modifiers = ShortcutModifier.allCases.filter { unique.contains($0) }
    }

    public var hasCommandOrControlOrOption: Bool {
        modifiers.contains(.command) || modifiers.contains(.control) || modifiers.contains(.option)
    }

    public var isValidForMenuShortcut: Bool {
        !key.isEmpty && hasCommandOrControlOrOption
    }

    public var displayKey: String {
        switch key {
        case "return": return "↩"
        case "tab": return "⇥"
        case "space": return "Space"
        case "escape": return "⎋"
        case "delete": return "⌫"
        case "up": return "↑"
        case "down": return "↓"
        case "left": return "←"
        case "right": return "→"
        default:
            return key.uppercased()
        }
    }

    public var displayString: String {
        modifiers.map(\.symbol).joined() + displayKey
    }
}

public enum ShortcutGroup: String, CaseIterable, Identifiable, Sendable {
    case formatAndCommands = "format_commands"
    case viewAndWindow = "view_window"
    case documentAndEdit = "document_edit"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .formatAndCommands: return L10n.tr("shortcut.group.format_commands")
        case .viewAndWindow: return L10n.tr("shortcut.group.view_window")
        case .documentAndEdit: return L10n.tr("shortcut.group.document_edit")
        }
    }
}

public enum ShortcutActionID: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    // Format, Lint, Commands & AI
    case aiAssistant = "ai_assistant"
    case commandPalette = "command_palette"
    case formatDocument = "format_document"
    case formatSelection = "format_selection"
    case toggleDiagnostics = "toggle_diagnostics"
    case fixAllDiagnostics = "fix_all_diagnostics"

    // View & Window
    case viewSource = "view_source"
    case viewSplit = "view_split"
    case viewPreview = "view_preview"
    case toggleSourceAndPreview = "toggle_source_preview"
    case toggleSidebar = "toggle_sidebar"
    case toggleAuxiliaryPreview = "toggle_auxiliary_preview"
    case toggleTypewriter = "toggle_typewriter"
    case toggleFocusMode = "toggle_focus_mode"
    case toggleWordCountHUD = "toggle_word_count_hud"

    // Document & Edit
    case findInDocument = "find_in_document"
    case findAndReplace = "find_and_replace"
    case findNext = "find_next"
    case findPrevious = "find_previous"
    case quickInsert = "quick_insert"
    case exportDocument = "export_document"
    case pasteAsPlainText = "paste_as_plain_text"
    case toggleBold = "toggle_bold"
    case toggleItalic = "toggle_italic"
    case toggleUnderline = "toggle_underline"
    case toggleInlineCode = "toggle_inline_code"
    case toggleStrikethrough = "toggle_strikethrough"
    case toggleHighlight = "toggle_highlight"
    case wrapLink = "wrap_link"
    case clearFormatting = "clear_formatting"

    // Paragraph & Insert
    case toggleBlockquote = "toggle_blockquote"
    case toggleOrderedList = "toggle_ordered_list"
    case toggleUnorderedList = "toggle_unordered_list"
    case toggleTaskList = "toggle_task_list"
    case setParagraph = "set_paragraph"
    case insertImage = "insert_image"
    case insertCodeBlock = "insert_code_block"
    case insertMathBlock = "insert_math_block"
    case insertOrEditTable = "insert_or_edit_table"
    case insertHorizontalRule = "insert_horizontal_rule"

    public var id: String { rawValue }

    public var group: ShortcutGroup {
        switch self {
        case .aiAssistant, .commandPalette, .formatDocument, .formatSelection, .toggleDiagnostics, .fixAllDiagnostics:
            return .formatAndCommands
        case .viewSource, .viewSplit, .viewPreview, .toggleSourceAndPreview,
             .toggleSidebar, .toggleAuxiliaryPreview, .toggleTypewriter, .toggleFocusMode, .toggleWordCountHUD:
            return .viewAndWindow
        case .findInDocument, .findAndReplace, .findNext, .findPrevious,
             .quickInsert, .exportDocument, .pasteAsPlainText,
             .toggleBold, .toggleItalic, .toggleUnderline, .toggleInlineCode,
             .toggleStrikethrough, .toggleHighlight, .wrapLink, .clearFormatting,
             .toggleBlockquote, .toggleOrderedList, .toggleUnorderedList, .toggleTaskList, .setParagraph,
             .insertImage, .insertCodeBlock, .insertMathBlock, .insertOrEditTable, .insertHorizontalRule:
            return .documentAndEdit
        }
    }

    public var title: String {
        switch self {
        case .aiAssistant: return L10n.tr("shortcut.action.ai_assistant")
        case .commandPalette: return L10n.tr("shortcut.action.command_palette")
        case .formatDocument: return L10n.tr("shortcut.action.format_document")
        case .formatSelection: return L10n.tr("shortcut.action.format_selection")
        case .toggleDiagnostics: return L10n.tr("shortcut.action.toggle_diagnostics")
        case .fixAllDiagnostics: return L10n.tr("shortcut.action.fix_all_diagnostics")
        case .viewSource: return L10n.tr("shortcut.action.view_source")
        case .viewSplit: return L10n.tr("shortcut.action.view_split")
        case .viewPreview: return L10n.tr("shortcut.action.view_preview")
        case .toggleSourceAndPreview: return L10n.tr("shortcut.action.toggle_source_preview")
        case .toggleSidebar: return L10n.tr("shortcut.action.toggle_sidebar")
        case .toggleAuxiliaryPreview: return L10n.tr("shortcut.action.toggle_auxiliary_preview")
        case .toggleTypewriter: return L10n.tr("shortcut.action.toggle_typewriter")
        case .toggleFocusMode: return L10n.tr("shortcut.action.toggle_focus_mode")
        case .toggleWordCountHUD: return L10n.tr("shortcut.action.toggle_word_count_hud")
        case .findInDocument: return L10n.tr("shortcut.action.find_in_document")
        case .findAndReplace: return L10n.tr("shortcut.action.find_and_replace")
        case .findNext: return L10n.tr("shortcut.action.find_next")
        case .findPrevious: return L10n.tr("shortcut.action.find_previous")
        case .quickInsert: return L10n.tr("shortcut.action.quick_insert")
        case .exportDocument: return L10n.tr("shortcut.action.export_document")
        case .pasteAsPlainText: return L10n.tr("shortcut.action.paste_as_plain_text")
        case .toggleBold: return L10n.tr("shortcut.action.toggle_bold")
        case .toggleItalic: return L10n.tr("shortcut.action.toggle_italic")
        case .toggleUnderline: return L10n.tr("shortcut.action.toggle_underline")
        case .toggleInlineCode: return L10n.tr("shortcut.action.toggle_inline_code")
        case .toggleStrikethrough: return L10n.tr("shortcut.action.toggle_strikethrough")
        case .toggleHighlight: return L10n.tr("shortcut.action.toggle_highlight")
        case .wrapLink: return L10n.tr("shortcut.action.wrap_link")
        case .clearFormatting: return L10n.tr("shortcut.action.clear_formatting")
        case .toggleBlockquote: return L10n.tr("shortcut.action.toggle_blockquote")
        case .toggleOrderedList: return L10n.tr("shortcut.action.toggle_ordered_list")
        case .toggleUnorderedList: return L10n.tr("shortcut.action.toggle_unordered_list")
        case .toggleTaskList: return L10n.tr("shortcut.action.toggle_task_list")
        case .setParagraph: return L10n.tr("shortcut.action.set_paragraph")
        case .insertImage: return L10n.tr("shortcut.action.insert_image")
        case .insertCodeBlock: return L10n.tr("shortcut.action.insert_code_block")
        case .insertMathBlock: return L10n.tr("shortcut.action.insert_math_block")
        case .insertOrEditTable: return L10n.tr("shortcut.action.insert_or_edit_table")
        case .insertHorizontalRule: return L10n.tr("shortcut.action.insert_horizontal_rule")
        }
    }

    public var defaultShortcut: KeyShortcut? {
        switch self {
        case .aiAssistant: return KeyShortcut(key: "j", modifiers: [.command])
        case .commandPalette: return KeyShortcut(key: "k", modifiers: [.command, .shift])
        case .formatDocument: return KeyShortcut(key: "f", modifiers: [.option, .shift])
        case .formatSelection: return nil
        case .toggleDiagnostics: return KeyShortcut(key: "l", modifiers: [.command, .shift])
        case .fixAllDiagnostics: return KeyShortcut(key: "l", modifiers: [.option, .shift])
        case .viewSource: return KeyShortcut(key: "1", modifiers: [.command])
        case .viewSplit: return KeyShortcut(key: "2", modifiers: [.command])
        case .viewPreview: return KeyShortcut(key: "3", modifiers: [.command])
        case .toggleSourceAndPreview: return KeyShortcut(key: "/", modifiers: [.command])
        case .toggleSidebar: return KeyShortcut(key: "s", modifiers: [.command, .control])
        case .toggleAuxiliaryPreview: return KeyShortcut(key: "p", modifiers: [.command, .shift])
        case .toggleTypewriter: return KeyShortcut(key: "t", modifiers: [.command, .control])
        case .toggleFocusMode: return KeyShortcut(key: "d", modifiers: [.command, .control])
        case .toggleWordCountHUD: return KeyShortcut(key: "w", modifiers: [.command, .shift])
        case .findInDocument: return KeyShortcut(key: "f", modifiers: [.command])
        case .findAndReplace: return KeyShortcut(key: "f", modifiers: [.command, .option])
        case .findNext: return KeyShortcut(key: "g", modifiers: [.command])
        case .findPrevious: return KeyShortcut(key: "g", modifiers: [.command, .shift])
        case .quickInsert: return KeyShortcut(key: "i", modifiers: [.command, .shift])
        case .exportDocument: return KeyShortcut(key: "e", modifiers: [.command, .shift])
        case .pasteAsPlainText: return KeyShortcut(key: "v", modifiers: [.command, .option, .shift])
        case .toggleBold: return KeyShortcut(key: "b", modifiers: [.command])
        case .toggleItalic: return KeyShortcut(key: "i", modifiers: [.command])
        case .toggleUnderline: return KeyShortcut(key: "u", modifiers: [.command])
        case .toggleInlineCode: return KeyShortcut(key: "e", modifiers: [.command])
        case .toggleStrikethrough: return KeyShortcut(key: "u", modifiers: [.command, .shift])
        case .toggleHighlight: return KeyShortcut(key: "h", modifiers: [.command, .shift])
        case .wrapLink: return KeyShortcut(key: "k", modifiers: [.command])
        case .clearFormatting: return KeyShortcut(key: "\\", modifiers: [.command])
        case .toggleBlockquote: return KeyShortcut(key: "q", modifiers: [.command, .option])
        case .toggleOrderedList: return KeyShortcut(key: "o", modifiers: [.command, .option])
        case .toggleUnorderedList: return KeyShortcut(key: "u", modifiers: [.command, .option])
        case .toggleTaskList: return KeyShortcut(key: "x", modifiers: [.command, .option])
        case .setParagraph: return KeyShortcut(key: "0", modifiers: [.command, .control])
        case .insertImage: return KeyShortcut(key: "i", modifiers: [.command, .control])
        case .insertCodeBlock: return KeyShortcut(key: "c", modifiers: [.command, .option])
        case .insertMathBlock: return KeyShortcut(key: "b", modifiers: [.command, .option])
        case .insertOrEditTable: return KeyShortcut(key: "t", modifiers: [.command, .option])
        case .insertHorizontalRule: return KeyShortcut(key: "-", modifiers: [.command, .option])
        }
    }
}

public enum ShortcutOverrideValue: Codable, Equatable, Sendable {
    case assigned(KeyShortcut)
    case disabled
}

public struct KeyboardShortcutMap: Codable, Equatable, Sendable {
    public var overrides: [String: ShortcutOverrideValue]

    public init(overrides: [String: ShortcutOverrideValue] = [:]) {
        self.overrides = overrides
    }

    public static let `default` = KeyboardShortcutMap()

    public func shortcut(for action: ShortcutActionID) -> KeyShortcut? {
        if let override = overrides[action.rawValue] {
            switch override {
            case .assigned(let sc): return sc
            case .disabled: return nil
            }
        }
        return action.defaultShortcut
    }

    public func displayString(for action: ShortcutActionID) -> String? {
        shortcut(for: action)?.displayString
    }

    public func isCustomized(_ action: ShortcutActionID) -> Bool {
        overrides[action.rawValue] != nil
    }

    public var hasAnyCustomization: Bool {
        !overrides.isEmpty
    }

    public mutating func setShortcut(_ shortcut: KeyShortcut?, for action: ShortcutActionID) {
        if shortcut == action.defaultShortcut {
            overrides.removeValue(forKey: action.rawValue)
        } else if let shortcut {
            overrides[action.rawValue] = .assigned(shortcut)
        } else {
            overrides[action.rawValue] = .disabled
        }
    }

    public mutating func reset(_ action: ShortcutActionID) {
        overrides.removeValue(forKey: action.rawValue)
    }

    public mutating func resetAll() {
        overrides.removeAll()
    }

    /// Returns other actions currently bound to the same shortcut.
    public func conflicts(for shortcut: KeyShortcut, excluding action: ShortcutActionID) -> [ShortcutActionID] {
        ShortcutActionID.allCases.filter { other in
            other != action && self.shortcut(for: other) == shortcut
        }
    }

    /// Returns all shortcuts that are bound to more than one action.
    public func allConflicts() -> [KeyShortcut: [ShortcutActionID]] {
        var buckets: [KeyShortcut: [ShortcutActionID]] = [:]
        for action in ShortcutActionID.allCases {
            if let sc = shortcut(for: action) {
                buckets[sc, default: []].append(action)
            }
        }
        return buckets.filter { $0.value.count > 1 }
    }
}
