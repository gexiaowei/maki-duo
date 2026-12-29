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
        case .formatAndCommands: return "格式化、语法检查与命令"
        case .viewAndWindow: return "视图与窗口"
        case .documentAndEdit: return "文稿与编辑"
        }
    }
}

public enum ShortcutActionID: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    // Format, Lint & Commands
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
    case quickInsert = "quick_insert"
    case exportDocument = "export_document"
    case toggleBold = "toggle_bold"
    case toggleItalic = "toggle_italic"
    case toggleInlineCode = "toggle_inline_code"
    case toggleStrikethrough = "toggle_strikethrough"
    case wrapLink = "wrap_link"

    public var id: String { rawValue }

    public var group: ShortcutGroup {
        switch self {
        case .commandPalette, .formatDocument, .formatSelection, .toggleDiagnostics, .fixAllDiagnostics:
            return .formatAndCommands
        case .viewSource, .viewSplit, .viewPreview, .toggleSourceAndPreview,
             .toggleSidebar, .toggleAuxiliaryPreview, .toggleTypewriter, .toggleFocusMode, .toggleWordCountHUD:
            return .viewAndWindow
        case .quickInsert, .exportDocument, .toggleBold, .toggleItalic, .toggleInlineCode, .toggleStrikethrough, .wrapLink:
            return .documentAndEdit
        }
    }

    public var title: String {
        switch self {
        case .commandPalette: return "打开命令面板"
        case .formatDocument: return "格式化文稿"
        case .formatSelection: return "格式化选区"
        case .toggleDiagnostics: return "语法检查面板"
        case .fixAllDiagnostics: return "一键修复语法问题"
        case .viewSource: return "源码模式"
        case .viewSplit: return "双栏对照"
        case .viewPreview: return "纯净预览"
        case .toggleSourceAndPreview: return "切换源码与预览"
        case .toggleSidebar: return "显示 / 隐藏侧边栏"
        case .toggleAuxiliaryPreview: return "副屏预览"
        case .toggleTypewriter: return "打字机滚动"
        case .toggleFocusMode: return "专注模式"
        case .toggleWordCountHUD: return "字数与状态浮层"
        case .quickInsert: return "插入模板"
        case .exportDocument: return "导出文稿"
        case .toggleBold: return "粗体"
        case .toggleItalic: return "斜体"
        case .toggleInlineCode: return "行内代码"
        case .toggleStrikethrough: return "删除线"
        case .wrapLink: return "插入链接"
        }
    }

    public var defaultShortcut: KeyShortcut? {
        switch self {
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
        case .quickInsert: return KeyShortcut(key: "i", modifiers: [.command, .shift])
        case .exportDocument: return KeyShortcut(key: "e", modifiers: [.command, .shift])
        case .toggleBold: return KeyShortcut(key: "b", modifiers: [.command])
        case .toggleItalic: return KeyShortcut(key: "i", modifiers: [.command])
        case .toggleInlineCode: return KeyShortcut(key: "e", modifiers: [.command])
        case .toggleStrikethrough: return KeyShortcut(key: "u", modifiers: [.command, .shift])
        case .wrapLink: return KeyShortcut(key: "k", modifiers: [.command])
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
