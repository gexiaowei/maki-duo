import Foundation

public enum CommandPaletteCategory: String, CaseIterable, Sendable {
    case custom = "custom"
    case formatAndLint = "format_lint"
    case document = "document"
    case edit = "edit"
    case view = "view"
    case template = "template"
    case theme = "theme"

    public var displayName: String {
        switch self {
        case .custom: return "自定义命令"
        case .formatAndLint: return "格式化与检查"
        case .document: return "文稿"
        case .edit: return "编辑"
        case .view: return "视图"
        case .template: return "模板"
        case .theme: return "主题"
        }
    }
}

public enum CommandPaletteAction: Equatable, Sendable {
    case runCustomCommand(id: String)
    case createCustomCommand
    case manageCustomCommands

    case formatDocument
    case formatSelection
    case runLintCheck
    case toggleDiagnosticsPanel
    case fixAllDiagnostics

    case saveDocument
    case saveAsDocument
    case openDocument
    case findInDocument
    case findAndReplace
    case presentExport(format: String)

    case setViewMode(EditorViewMode)
    case toggleSourceAndPreview
    case toggleSidebar
    case toggleAuxiliaryPreview
    case toggleTypewriter
    case toggleFocusMode
    case toggleWordCountHUD
    case toggleSyncScroll

    case toggleBold
    case toggleItalic
    case toggleUnderline
    case toggleInlineCode
    case toggleStrikethrough
    case toggleHighlight
    case wrapLink
    case clearFormatting
    case setHeading(Int)
    case setParagraph
    case toggleBlockquote
    case toggleOrderedList
    case toggleUnorderedList
    case toggleTaskList

    case insertImage
    case insertCodeBlock
    case insertMathBlock
    case insertOrEditTable
    case insertHorizontalRule
    case pasteAsPlainText
    case uploadAllLocalImages
    case downloadAllRemoteImages

    case insertTemplate(id: String)
    case selectTheme(PreviewTheme)
}

public struct CommandPaletteEntry: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let category: CommandPaletteCategory
    public let shortcut: String?
    public let keywords: [String]
    public let badge: String?
    public let action: CommandPaletteAction

    public init(
        id: String,
        title: String,
        subtitle: String = "",
        category: CommandPaletteCategory,
        shortcut: String? = nil,
        keywords: [String] = [],
        badge: String? = nil,
        action: CommandPaletteAction
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.category = category
        self.shortcut = shortcut
        self.keywords = keywords
        self.badge = badge
        self.action = action
    }
}

public enum CommandPaletteCatalog {
    public static func buildEntries(
        customCommands: [CustomCommand],
        templates: [DiagramTemplate] = DiagramTemplates.all,
        diagnosticCount: Int = 0,
        fixableDiagnosticCount: Int = 0,
        shortcutMap: KeyboardShortcutMap = .default
    ) -> [CommandPaletteEntry] {
        var entries: [CommandPaletteEntry] = []

        // 1. Enabled Custom Commands (surfaced at the top)
        for cmd in customCommands where cmd.isEnabled {
            entries.append(CommandPaletteEntry(
                id: "custom:\(cmd.id)",
                title: cmd.name,
                subtitle: cmd.subtitle.isEmpty ? cmd.kind.displayName : cmd.subtitle,
                category: .custom,
                keywords: cmd.aliases + [cmd.kind.displayName, cmd.kind.badgeName, "custom", "自定义"],
                badge: cmd.kind.badgeName,
                action: .runCustomCommand(id: cmd.id)
            ))
        }

        // 2. Formatting & Syntax Check
        entries.append(contentsOf: [
            CommandPaletteEntry(
                id: "builtin:format-doc",
                title: "格式化当前文稿",
                subtitle: "规范标题、列表、对齐表格与中英文空格",
                category: .formatAndLint,
                shortcut: shortcutMap.displayString(for: .formatDocument),
                keywords: ["format", "prettier", "beautify", "格式化", "排版", "表格对齐", "中英文空格"],
                action: .formatDocument
            ),
            CommandPaletteEntry(
                id: "builtin:format-selection",
                title: "格式化选中文本",
                subtitle: "仅格式化当前选区内的 Markdown",
                category: .formatAndLint,
                shortcut: shortcutMap.displayString(for: .formatSelection),
                keywords: ["format selection", "格式化选区", "排版"],
                action: .formatSelection
            ),
            CommandPaletteEntry(
                id: "builtin:lint-panel",
                title: diagnosticCount > 0 ? "查看语法检查问题（\(diagnosticCount)）" : "打开语法检查面板",
                subtitle: "检查代码块闭合、表格列数、标题层级与本地链接",
                category: .formatAndLint,
                shortcut: shortcutMap.displayString(for: .toggleDiagnostics),
                keywords: ["lint", "check", "syntax", "problems", "diagnostics", "语法检查", "问题", "校验"],
                badge: diagnosticCount > 0 ? "\(diagnosticCount)" : nil,
                action: .toggleDiagnosticsPanel
            ),
            CommandPaletteEntry(
                id: "builtin:lint-fix-all",
                title: fixableDiagnosticCount > 0 ? "一键修复全部语法问题（\(fixableDiagnosticCount)）" : "一键修复可自动修复的语法问题",
                subtitle: "自动修复标题空格、列表符号、行尾空白与多余空行",
                category: .formatAndLint,
                shortcut: shortcutMap.displayString(for: .fixAllDiagnostics),
                keywords: ["fix", "autofix", "lint fix", "修复", "自动修复", "语法修复"],
                action: .fixAllDiagnostics
            ),
            CommandPaletteEntry(
                id: "builtin:lint-run",
                title: "重新运行语法检查",
                subtitle: "立即扫描整篇文稿并刷新诊断结果",
                category: .formatAndLint,
                keywords: ["relint", "rescan", "重新检查", "语法检查"],
                action: .runLintCheck
            ),
            CommandPaletteEntry(
                id: "builtin:custom-create",
                title: "新建自定义命令…",
                subtitle: "创建片段插入、正则替换或本地 Shell 命令",
                category: .custom,
                keywords: ["new command", "add command", "新建命令", "自定义命令"],
                action: .createCustomCommand
            ),
            CommandPaletteEntry(
                id: "builtin:custom-manage",
                title: "管理自定义命令…",
                subtitle: "打开自定义命令配置，支持编辑与 JSON 导入导出",
                category: .custom,
                keywords: ["manage commands", "settings", "管理命令", "自定义命令"],
                action: .manageCustomCommands
            )
        ])

        // 3. Document & Export
        entries.append(contentsOf: [
            CommandPaletteEntry(
                id: "builtin:find-in-doc",
                title: "查找文稿内容…",
                subtitle: "在源码或预览中搜索文本（支持大小写、全词与正则）",
                category: .edit,
                shortcut: shortcutMap.displayString(for: .findInDocument),
                keywords: ["find", "search", "查找", "搜索", "全文搜索"],
                action: .findInDocument
            ),
            CommandPaletteEntry(
                id: "builtin:find-and-replace",
                title: "查找与替换…",
                subtitle: "在当前文稿中查找并替换文本或正则匹配",
                category: .edit,
                shortcut: shortcutMap.displayString(for: .findAndReplace),
                keywords: ["replace", "find and replace", "substitution", "查找替换", "替换"],
                action: .findAndReplace
            ),
            CommandPaletteEntry(
                id: "builtin:save",
                title: "保存文稿",
                subtitle: "将当前 Markdown 写入磁盘",
                category: .document,
                shortcut: "⌘S",
                keywords: ["save", "保存"],
                action: .saveDocument
            ),
            CommandPaletteEntry(
                id: "builtin:save-as",
                title: "另存为…",
                subtitle: "将文稿保存到新位置",
                category: .document,
                shortcut: "⇧⌘S",
                keywords: ["save as", "另存为"],
                action: .saveAsDocument
            ),
            CommandPaletteEntry(
                id: "builtin:open",
                title: "打开文稿…",
                subtitle: "选择本地 Markdown 文件",
                category: .document,
                shortcut: "⌘O",
                keywords: ["open", "打开"],
                action: .openDocument
            ),
            CommandPaletteEntry(
                id: "builtin:export-pdf",
                title: "导出 PDF…",
                subtitle: "打开导出面板并预选 PDF",
                category: .document,
                shortcut: shortcutMap.displayString(for: .exportDocument),
                keywords: ["export", "pdf", "导出"],
                action: .presentExport(format: "pdf")
            ),
            CommandPaletteEntry(
                id: "builtin:export-html",
                title: "导出单文件 HTML…",
                subtitle: "打开导出面板并预选离线 HTML",
                category: .document,
                keywords: ["export", "html", "导出"],
                action: .presentExport(format: "html")
            ),
            CommandPaletteEntry(
                id: "builtin:export-png",
                title: "导出 2x PNG 长图…",
                subtitle: "打开导出面板并预选高清长图",
                category: .document,
                keywords: ["export", "png", "image", "导出", "长图"],
                action: .presentExport(format: "png")
            )
        ])

        // 4. View Modes & Toggles
        entries.append(contentsOf: [
            CommandPaletteEntry(
                id: "builtin:mode-source",
                title: "视图 · 源码模式",
                subtitle: "仅显示原生 Markdown 源码编辑器",
                category: .view,
                shortcut: shortcutMap.displayString(for: .viewSource),
                keywords: ["source", "editor", "源码"],
                action: .setViewMode(.editorOnly)
            ),
            CommandPaletteEntry(
                id: "builtin:mode-split",
                title: "视图 · 双栏对照",
                subtitle: "左右同步编辑与渲染预览",
                category: .view,
                shortcut: shortcutMap.displayString(for: .viewSplit),
                keywords: ["split", "dual", "双栏"],
                action: .setViewMode(.split)
            ),
            CommandPaletteEntry(
                id: "builtin:mode-preview",
                title: "视图 · 纯净预览",
                subtitle: "全屏阅读排版与图表",
                category: .view,
                shortcut: shortcutMap.displayString(for: .viewPreview),
                keywords: ["preview", "read", "预览"],
                action: .setViewMode(.previewOnly)
            ),
            CommandPaletteEntry(
                id: "builtin:toggle-sidebar",
                title: "显示 / 隐藏侧边栏",
                subtitle: "切换大纲与语法检查边栏",
                category: .view,
                shortcut: shortcutMap.displayString(for: .toggleSidebar),
                keywords: ["sidebar", "outline", "边栏", "大纲"],
                action: .toggleSidebar
            ),
            CommandPaletteEntry(
                id: "builtin:toggle-aux-preview",
                title: "打开 / 关闭副屏预览",
                subtitle: "弹出独立窗口用于多屏对照",
                category: .view,
                shortcut: shortcutMap.displayString(for: .toggleAuxiliaryPreview),
                keywords: ["auxiliary", "second screen", "副屏", "独立预览"],
                action: .toggleAuxiliaryPreview
            ),
            CommandPaletteEntry(
                id: "builtin:toggle-focus",
                title: "开启 / 关闭专注模式",
                subtitle: "柔化非当前段落，聚焦写作",
                category: .view,
                shortcut: shortcutMap.displayString(for: .toggleFocusMode),
                keywords: ["focus", "专注"],
                action: .toggleFocusMode
            ),
            CommandPaletteEntry(
                id: "builtin:toggle-typewriter",
                title: "开启 / 关闭打字机滚动",
                subtitle: "保持输入光标居中",
                category: .view,
                shortcut: shortcutMap.displayString(for: .toggleTypewriter),
                keywords: ["typewriter", "打字机"],
                action: .toggleTypewriter
            ),
            CommandPaletteEntry(
                id: "builtin:toggle-sync-scroll",
                title: "开启 / 关闭双栏同步滚动",
                subtitle: "按行号同步源码与预览滚动位置",
                category: .view,
                keywords: ["sync", "scroll", "同步滚动"],
                action: .toggleSyncScroll
            ),
            CommandPaletteEntry(
                id: "builtin:toggle-hud",
                title: "显示 / 隐藏状态统计浮层",
                subtitle: "切换右下角字数与检查状态胶囊",
                category: .view,
                shortcut: shortcutMap.displayString(for: .toggleWordCountHUD),
                keywords: ["word count", "hud", "字数"],
                action: .toggleWordCountHUD
            )
        ])

        // 5. Inline Editing, Paragraph & Media Actions
        entries.append(contentsOf: [
            CommandPaletteEntry(
                id: "builtin:table-editor",
                title: "插入 / 可视化编辑表格…",
                subtitle: "创建新表格或可视化编辑光标所在的 Markdown 表格",
                category: .edit,
                shortcut: shortcutMap.displayString(for: .insertOrEditTable),
                keywords: ["table", "grid", "excel", "csv", "表格", "编辑表格", "插入表格"],
                action: .insertOrEditTable
            ),
            CommandPaletteEntry(
                id: "builtin:insert-image",
                title: "插入本地图像…",
                subtitle: "导入图片至资源目录（若启用图床则自动上传）",
                category: .edit,
                shortcut: shortcutMap.displayString(for: .insertImage),
                keywords: ["image", "photo", "picture", "图片", "图像", "插图"],
                action: .insertImage
            ),
            CommandPaletteEntry(
                id: "builtin:upload-all-images",
                title: "将文稿本地图片批量上传至图床",
                subtitle: "按设置中的 PicGo / 自定义命令上传并替换为远程链接",
                category: .document,
                keywords: ["upload", "picgo", "image", "图床", "上传图片"],
                action: .uploadAllLocalImages
            ),
            CommandPaletteEntry(
                id: "builtin:download-remote-images",
                title: "将文稿远程图片下载到本地资源目录",
                subtitle: "把外链图片拉取到本地并改为相对路径",
                category: .document,
                keywords: ["download", "localize", "image", "下载图片", "图片本地化"],
                action: .downloadAllRemoteImages
            ),
            CommandPaletteEntry(
                id: "builtin:paste-plain",
                title: "粘贴为纯文本",
                subtitle: "跳过智能 HTML 转换，直接粘贴纯文本",
                category: .edit,
                shortcut: shortcutMap.displayString(for: .pasteAsPlainText),
                keywords: ["paste", "plain", "text", "粘贴", "纯文本"],
                action: .pasteAsPlainText
            ),
            CommandPaletteEntry(
                id: "builtin:bold",
                title: "粗体",
                category: .edit,
                shortcut: shortcutMap.displayString(for: .toggleBold),
                keywords: ["bold", "strong", "粗体", "加粗"],
                action: .toggleBold
            ),
            CommandPaletteEntry(
                id: "builtin:italic",
                title: "斜体",
                category: .edit,
                shortcut: shortcutMap.displayString(for: .toggleItalic),
                keywords: ["italic", "斜体"],
                action: .toggleItalic
            ),
            CommandPaletteEntry(
                id: "builtin:underline",
                title: "下划线",
                category: .edit,
                shortcut: shortcutMap.displayString(for: .toggleUnderline),
                keywords: ["underline", "下划线"],
                action: .toggleUnderline
            ),
            CommandPaletteEntry(
                id: "builtin:inline-code",
                title: "行内代码",
                category: .edit,
                shortcut: shortcutMap.displayString(for: .toggleInlineCode),
                keywords: ["code", "inline", "代码"],
                action: .toggleInlineCode
            ),
            CommandPaletteEntry(
                id: "builtin:strike",
                title: "删除线",
                category: .edit,
                shortcut: shortcutMap.displayString(for: .toggleStrikethrough),
                keywords: ["strikethrough", "删除线"],
                action: .toggleStrikethrough
            ),
            CommandPaletteEntry(
                id: "builtin:highlight",
                title: "高亮标记",
                category: .edit,
                shortcut: shortcutMap.displayString(for: .toggleHighlight),
                keywords: ["highlight", "mark", "高亮"],
                action: .toggleHighlight
            ),
            CommandPaletteEntry(
                id: "builtin:link",
                title: "插入链接",
                category: .edit,
                shortcut: shortcutMap.displayString(for: .wrapLink),
                keywords: ["link", "url", "链接", "超链接"],
                action: .wrapLink
            ),
            CommandPaletteEntry(
                id: "builtin:clear-format",
                title: "清除样式",
                category: .edit,
                shortcut: shortcutMap.displayString(for: .clearFormatting),
                keywords: ["clear", "format", "strip", "清除样式"],
                action: .clearFormatting
            ),
            CommandPaletteEntry(
                id: "builtin:blockquote",
                title: "段落 · 引用",
                category: .edit,
                shortcut: shortcutMap.displayString(for: .toggleBlockquote),
                keywords: ["quote", "blockquote", "引用"],
                action: .toggleBlockquote
            ),
            CommandPaletteEntry(
                id: "builtin:ordered-list",
                title: "段落 · 有序列表",
                category: .edit,
                shortcut: shortcutMap.displayString(for: .toggleOrderedList),
                keywords: ["ordered", "list", "ol", "有序列表"],
                action: .toggleOrderedList
            ),
            CommandPaletteEntry(
                id: "builtin:unordered-list",
                title: "段落 · 无序列表",
                category: .edit,
                shortcut: shortcutMap.displayString(for: .toggleUnorderedList),
                keywords: ["unordered", "bullet", "list", "ul", "无序列表"],
                action: .toggleUnorderedList
            ),
            CommandPaletteEntry(
                id: "builtin:task-list",
                title: "段落 · 任务列表",
                category: .edit,
                shortcut: shortcutMap.displayString(for: .toggleTaskList),
                keywords: ["task", "todo", "checkbox", "任务列表"],
                action: .toggleTaskList
            ),
            CommandPaletteEntry(
                id: "builtin:paragraph",
                title: "还原为普通段落",
                category: .edit,
                shortcut: shortcutMap.displayString(for: .setParagraph),
                keywords: ["paragraph", "normal", "段落"],
                action: .setParagraph
            ),
            CommandPaletteEntry(
                id: "builtin:code-block",
                title: "插入代码块",
                category: .edit,
                shortcut: shortcutMap.displayString(for: .insertCodeBlock),
                keywords: ["code", "fence", "block", "代码块"],
                action: .insertCodeBlock
            ),
            CommandPaletteEntry(
                id: "builtin:math-block",
                title: "插入公式块",
                category: .edit,
                shortcut: shortcutMap.displayString(for: .insertMathBlock),
                keywords: ["math", "latex", "katex", "公式块"],
                action: .insertMathBlock
            ),
            CommandPaletteEntry(
                id: "builtin:hr",
                title: "插入水平分割线",
                category: .edit,
                shortcut: shortcutMap.displayString(for: .insertHorizontalRule),
                keywords: ["hr", "divider", "rule", "分割线"],
                action: .insertHorizontalRule
            )
        ])

        for level in 1...6 {
            entries.append(CommandPaletteEntry(
                id: "builtin:h\(level)",
                title: "设为 \(level) 级标题 (H\(level))",
                category: .edit,
                shortcut: "⌃⌘\(level)",
                keywords: ["heading", "h\(level)", "标题"],
                action: .setHeading(level)
            ))
        }

        // 6. Diagram & Markdown Templates
        for tpl in templates {
            entries.append(CommandPaletteEntry(
                id: "template:\(tpl.id)",
                title: "插入模板 · \(tpl.title)",
                subtitle: "\(tpl.category) · \(tpl.engineBadge)",
                category: .template,
                keywords: [tpl.engineBadge, tpl.category, "template", "insert", "模板", "插入"],
                badge: tpl.engineBadge,
                action: .insertTemplate(id: tpl.id)
            ))
        }

        // 7. Themes
        for theme in PreviewTheme.allCases {
            entries.append(CommandPaletteEntry(
                id: "theme:\(theme.id)",
                title: "切换主题 · \(theme.displayName)",
                subtitle: theme.subtitle,
                category: .theme,
                keywords: [theme.rawValue, "theme", "主题", "配色"],
                action: .selectTheme(theme)
            ))
        }

        return entries
    }

    /// Multi-token case-insensitive fuzzy/substring matcher with deterministic ranking.
    public static func filter(entries: [CommandPaletteEntry], query: String) -> [CommandPaletteEntry] {
        let tokens = query
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .split(whereSeparator: \.isWhitespace)
            .map(String.init)

        guard !tokens.isEmpty else {
            return entries
        }

        var scored: [(entry: CommandPaletteEntry, score: Int, originalIndex: Int)] = []

        for (index, entry) in entries.enumerated() {
            let titleLower = entry.title.lowercased()
            let subtitleLower = entry.subtitle.lowercased()
            let catLower = entry.category.displayName.lowercased()
            let badgeLower = entry.badge?.lowercased() ?? ""
            let keywordsLower = entry.keywords.map { $0.lowercased() }

            var totalScore = 0
            var matchedAll = true

            for token in tokens {
                var tokenBest = 0
                if titleLower == token {
                    tokenBest = max(tokenBest, 100)
                } else if titleLower.hasPrefix(token) {
                    tokenBest = max(tokenBest, 80)
                } else if titleLower.contains(token) {
                    tokenBest = max(tokenBest, 60)
                } else if keywordsLower.contains(where: { $0 == token }) {
                    tokenBest = max(tokenBest, 55)
                } else if keywordsLower.contains(where: { $0.hasPrefix(token) }) {
                    tokenBest = max(tokenBest, 45)
                } else if keywordsLower.contains(where: { $0.contains(token) }) {
                    tokenBest = max(tokenBest, 35)
                } else if catLower.contains(token) || badgeLower.contains(token) {
                    tokenBest = max(tokenBest, 30)
                } else if subtitleLower.contains(token) {
                    tokenBest = max(tokenBest, 20)
                }

                if tokenBest == 0 {
                    matchedAll = false
                    break
                }
                totalScore += tokenBest
            }

            if matchedAll {
                if entry.category == .custom {
                    totalScore += 5
                }
                scored.append((entry, totalScore, index))
            }
        }

        return scored
            .sorted {
                if $0.score != $1.score { return $0.score > $1.score }
                return $0.originalIndex < $1.originalIndex
            }
            .map(\.entry)
    }
}
