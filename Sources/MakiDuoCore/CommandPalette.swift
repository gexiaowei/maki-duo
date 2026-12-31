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
        case .custom: return L10n.tr("palette.category.custom")
        case .formatAndLint: return L10n.tr("palette.category.format_lint")
        case .document: return L10n.tr("palette.category.document")
        case .edit: return L10n.tr("palette.category.edit")
        case .view: return L10n.tr("palette.category.view")
        case .template: return L10n.tr("palette.category.template")
        case .theme: return L10n.tr("palette.category.theme")
        }
    }
}

public enum CommandPaletteAction: Equatable, Sendable {
    case openAIAssistant(scenario: AIScenario?)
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

        // 2. AI Studio Workflows & Formatting / Syntax Check
        entries.append(contentsOf: [
            CommandPaletteEntry(
                id: "builtin:ai-relayout",
                title: L10n.tr("palette.ai_relayout.title"),
                subtitle: L10n.tr("palette.ai_relayout.subtitle"),
                category: .formatAndLint,
                shortcut: shortcutMap.displayString(for: .aiAssistant),
                keywords: ["ai", "relayout", "typeset", "restructure", "重新排版", "智能排版", "整理结构"],
                badge: "AI",
                action: .openAIAssistant(scenario: .relayout)
            ),
            CommandPaletteEntry(
                id: "builtin:ai-diagram",
                title: L10n.tr("palette.ai_diagram.title"),
                subtitle: L10n.tr("palette.ai_diagram.subtitle"),
                category: .template,
                keywords: ["ai", "diagram", "mermaid", "flowchart", "sequence", "智能配图", "画图", "生成图表", "流程图", "时序图"],
                badge: "AI",
                action: .openAIAssistant(scenario: .smartDiagram)
            ),
            CommandPaletteEntry(
                id: "builtin:ai-polish",
                title: L10n.tr("palette.ai_polish.title"),
                subtitle: L10n.tr("palette.ai_polish.subtitle"),
                category: .edit,
                keywords: ["ai", "polish", "rewrite", "refine", "润色", "优化表达", "纠错"],
                badge: "AI",
                action: .openAIAssistant(scenario: .polish)
            ),
            CommandPaletteEntry(
                id: "builtin:ai-translate",
                title: L10n.tr("palette.ai_translate.title"),
                subtitle: L10n.tr("palette.ai_translate.subtitle"),
                category: .edit,
                keywords: ["ai", "translate", "english", "chinese", "bilingual", "翻译", "英文", "中英互译"],
                badge: "AI",
                action: .openAIAssistant(scenario: .translate)
            )
        ])

        // 2b. Formatting & Syntax Check
        entries.append(contentsOf: [
            CommandPaletteEntry(
                id: "builtin:format-doc",
                title: L10n.tr("palette.format_doc.title"),
                subtitle: L10n.tr("palette.format_doc.subtitle"),
                category: .formatAndLint,
                shortcut: shortcutMap.displayString(for: .formatDocument),
                keywords: ["format", "prettier", "beautify", "格式化", "排版", "表格对齐", "中英文空格"],
                action: .formatDocument
            ),
            CommandPaletteEntry(
                id: "builtin:format-selection",
                title: L10n.tr("palette.format_selection.title"),
                subtitle: L10n.tr("palette.format_selection.subtitle"),
                category: .formatAndLint,
                shortcut: shortcutMap.displayString(for: .formatSelection),
                keywords: ["format selection", "格式化选区", "排版"],
                action: .formatSelection
            ),
            CommandPaletteEntry(
                id: "builtin:lint-panel",
                title: diagnosticCount > 0 ? L10n.tr("palette.lint_panel.title_count", diagnosticCount) : L10n.tr("palette.lint_panel.title"),
                subtitle: L10n.tr("palette.lint_panel.subtitle"),
                category: .formatAndLint,
                shortcut: shortcutMap.displayString(for: .toggleDiagnostics),
                keywords: ["lint", "check", "syntax", "problems", "diagnostics", "语法检查", "问题", "校验"],
                badge: diagnosticCount > 0 ? "\(diagnosticCount)" : nil,
                action: .toggleDiagnosticsPanel
            ),
            CommandPaletteEntry(
                id: "builtin:lint-fix-all",
                title: fixableDiagnosticCount > 0 ? L10n.tr("palette.lint_fix_all.title_count", fixableDiagnosticCount) : L10n.tr("palette.lint_fix_all.title"),
                subtitle: L10n.tr("palette.lint_fix_all.subtitle"),
                category: .formatAndLint,
                shortcut: shortcutMap.displayString(for: .fixAllDiagnostics),
                keywords: ["fix", "autofix", "lint fix", "修复", "自动修复", "语法修复"],
                action: .fixAllDiagnostics
            ),
            CommandPaletteEntry(
                id: "builtin:lint-run",
                title: L10n.tr("palette.lint_run.title"),
                subtitle: L10n.tr("palette.lint_run.subtitle"),
                category: .formatAndLint,
                keywords: ["relint", "rescan", "重新检查", "语法检查"],
                action: .runLintCheck
            ),
            CommandPaletteEntry(
                id: "builtin:custom-create",
                title: L10n.tr("palette.custom_create.title"),
                subtitle: L10n.tr("palette.custom_create.subtitle"),
                category: .custom,
                keywords: ["new command", "add command", "新建命令", "自定义命令"],
                action: .createCustomCommand
            ),
            CommandPaletteEntry(
                id: "builtin:custom-manage",
                title: L10n.tr("palette.custom_manage.title"),
                subtitle: L10n.tr("palette.custom_manage.subtitle"),
                category: .custom,
                keywords: ["manage commands", "settings", "管理命令", "自定义命令"],
                action: .manageCustomCommands
            )
        ])

        // 3. Document & Export
        entries.append(contentsOf: [
            CommandPaletteEntry(
                id: "builtin:find-in-doc",
                title: L10n.tr("palette.find.title"),
                subtitle: L10n.tr("palette.find.subtitle"),
                category: .edit,
                shortcut: shortcutMap.displayString(for: .findInDocument),
                keywords: ["find", "search", "查找", "搜索", "全文搜索"],
                action: .findInDocument
            ),
            CommandPaletteEntry(
                id: "builtin:find-and-replace",
                title: L10n.tr("palette.find_replace.title"),
                subtitle: L10n.tr("palette.find_replace.subtitle"),
                category: .edit,
                shortcut: shortcutMap.displayString(for: .findAndReplace),
                keywords: ["replace", "find and replace", "substitution", "查找替换", "替换"],
                action: .findAndReplace
            ),
            CommandPaletteEntry(
                id: "builtin:save",
                title: L10n.tr("palette.save.title"),
                subtitle: L10n.tr("palette.save.subtitle"),
                category: .document,
                shortcut: "⌘S",
                keywords: ["save", "保存"],
                action: .saveDocument
            ),
            CommandPaletteEntry(
                id: "builtin:save-as",
                title: L10n.tr("palette.save_as.title"),
                subtitle: L10n.tr("palette.save_as.subtitle"),
                category: .document,
                shortcut: "⇧⌘S",
                keywords: ["save as", "另存为"],
                action: .saveAsDocument
            ),
            CommandPaletteEntry(
                id: "builtin:open",
                title: L10n.tr("palette.open.title"),
                subtitle: L10n.tr("palette.open.subtitle"),
                category: .document,
                shortcut: "⌘O",
                keywords: ["open", "打开"],
                action: .openDocument
            ),
            CommandPaletteEntry(
                id: "builtin:export-pdf",
                title: L10n.tr("palette.export_pdf.title"),
                subtitle: L10n.tr("palette.export_pdf.subtitle"),
                category: .document,
                shortcut: shortcutMap.displayString(for: .exportDocument),
                keywords: ["export", "pdf", "导出"],
                action: .presentExport(format: "pdf")
            ),
            CommandPaletteEntry(
                id: "builtin:export-html",
                title: L10n.tr("palette.export_html.title"),
                subtitle: L10n.tr("palette.export_html.subtitle"),
                category: .document,
                keywords: ["export", "html", "导出"],
                action: .presentExport(format: "html")
            ),
            CommandPaletteEntry(
                id: "builtin:export-png",
                title: L10n.tr("palette.export_png.title"),
                subtitle: L10n.tr("palette.export_png.subtitle"),
                category: .document,
                keywords: ["export", "png", "image", "导出", "长图"],
                action: .presentExport(format: "png")
            )
        ])

        // 4. View Modes & Toggles
        entries.append(contentsOf: [
            CommandPaletteEntry(
                id: "builtin:mode-source",
                title: L10n.tr("palette.mode_source.title"),
                subtitle: L10n.tr("palette.mode_source.subtitle"),
                category: .view,
                shortcut: shortcutMap.displayString(for: .viewSource),
                keywords: ["source", "editor", "源码"],
                action: .setViewMode(.editorOnly)
            ),
            CommandPaletteEntry(
                id: "builtin:mode-split",
                title: L10n.tr("palette.mode_split.title"),
                subtitle: L10n.tr("palette.mode_split.subtitle"),
                category: .view,
                shortcut: shortcutMap.displayString(for: .viewSplit),
                keywords: ["split", "dual", "双栏"],
                action: .setViewMode(.split)
            ),
            CommandPaletteEntry(
                id: "builtin:mode-preview",
                title: L10n.tr("palette.mode_preview.title"),
                subtitle: L10n.tr("palette.mode_preview.subtitle"),
                category: .view,
                shortcut: shortcutMap.displayString(for: .viewPreview),
                keywords: ["preview", "read", "预览"],
                action: .setViewMode(.previewOnly)
            ),
            CommandPaletteEntry(
                id: "builtin:toggle-sidebar",
                title: L10n.tr("palette.toggle_sidebar.title"),
                subtitle: L10n.tr("palette.toggle_sidebar.subtitle"),
                category: .view,
                shortcut: shortcutMap.displayString(for: .toggleSidebar),
                keywords: ["sidebar", "outline", "边栏", "大纲"],
                action: .toggleSidebar
            ),
            CommandPaletteEntry(
                id: "builtin:toggle-aux-preview",
                title: L10n.tr("palette.toggle_aux.title"),
                subtitle: L10n.tr("palette.toggle_aux.subtitle"),
                category: .view,
                shortcut: shortcutMap.displayString(for: .toggleAuxiliaryPreview),
                keywords: ["auxiliary", "second screen", "副屏", "独立预览"],
                action: .toggleAuxiliaryPreview
            ),
            CommandPaletteEntry(
                id: "builtin:toggle-focus",
                title: L10n.tr("palette.toggle_focus.title"),
                subtitle: L10n.tr("palette.toggle_focus.subtitle"),
                category: .view,
                shortcut: shortcutMap.displayString(for: .toggleFocusMode),
                keywords: ["focus", "专注"],
                action: .toggleFocusMode
            ),
            CommandPaletteEntry(
                id: "builtin:toggle-typewriter",
                title: L10n.tr("palette.toggle_typewriter.title"),
                subtitle: L10n.tr("palette.toggle_typewriter.subtitle"),
                category: .view,
                shortcut: shortcutMap.displayString(for: .toggleTypewriter),
                keywords: ["typewriter", "打字机"],
                action: .toggleTypewriter
            ),
            CommandPaletteEntry(
                id: "builtin:toggle-sync-scroll",
                title: L10n.tr("palette.toggle_sync_scroll.title"),
                subtitle: L10n.tr("palette.toggle_sync_scroll.subtitle"),
                category: .view,
                keywords: ["sync", "scroll", "同步滚动"],
                action: .toggleSyncScroll
            ),
            CommandPaletteEntry(
                id: "builtin:toggle-hud",
                title: L10n.tr("palette.toggle_hud.title"),
                subtitle: L10n.tr("palette.toggle_hud.subtitle"),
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
                title: L10n.tr("palette.table_editor.title"),
                subtitle: L10n.tr("palette.table_editor.subtitle"),
                category: .edit,
                shortcut: shortcutMap.displayString(for: .insertOrEditTable),
                keywords: ["table", "grid", "excel", "csv", "表格", "编辑表格", "插入表格"],
                action: .insertOrEditTable
            ),
            CommandPaletteEntry(
                id: "builtin:insert-image",
                title: L10n.tr("palette.insert_image.title"),
                subtitle: L10n.tr("palette.insert_image.subtitle"),
                category: .edit,
                shortcut: shortcutMap.displayString(for: .insertImage),
                keywords: ["image", "photo", "picture", "图片", "图像", "插图"],
                action: .insertImage
            ),
            CommandPaletteEntry(
                id: "builtin:upload-all-images",
                title: L10n.tr("palette.upload_all_images.title"),
                subtitle: L10n.tr("palette.upload_all_images.subtitle"),
                category: .document,
                keywords: ["upload", "picgo", "image", "图床", "上传图片"],
                action: .uploadAllLocalImages
            ),
            CommandPaletteEntry(
                id: "builtin:download-remote-images",
                title: L10n.tr("palette.download_remote_images.title"),
                subtitle: L10n.tr("palette.download_remote_images.subtitle"),
                category: .document,
                keywords: ["download", "localize", "image", "下载图片", "图片本地化"],
                action: .downloadAllRemoteImages
            ),
            CommandPaletteEntry(
                id: "builtin:paste-plain",
                title: L10n.tr("palette.paste_plain.title"),
                subtitle: L10n.tr("palette.paste_plain.subtitle"),
                category: .edit,
                shortcut: shortcutMap.displayString(for: .pasteAsPlainText),
                keywords: ["paste", "plain", "text", "粘贴", "纯文本"],
                action: .pasteAsPlainText
            ),
            CommandPaletteEntry(
                id: "builtin:bold",
                title: L10n.tr("shortcut.action.toggle_bold"),
                category: .edit,
                shortcut: shortcutMap.displayString(for: .toggleBold),
                keywords: ["bold", "strong", "粗体", "加粗"],
                action: .toggleBold
            ),
            CommandPaletteEntry(
                id: "builtin:italic",
                title: L10n.tr("shortcut.action.toggle_italic"),
                category: .edit,
                shortcut: shortcutMap.displayString(for: .toggleItalic),
                keywords: ["italic", "斜体"],
                action: .toggleItalic
            ),
            CommandPaletteEntry(
                id: "builtin:underline",
                title: L10n.tr("shortcut.action.toggle_underline"),
                category: .edit,
                shortcut: shortcutMap.displayString(for: .toggleUnderline),
                keywords: ["underline", "下划线"],
                action: .toggleUnderline
            ),
            CommandPaletteEntry(
                id: "builtin:inline-code",
                title: L10n.tr("shortcut.action.toggle_inline_code"),
                category: .edit,
                shortcut: shortcutMap.displayString(for: .toggleInlineCode),
                keywords: ["code", "inline", "代码"],
                action: .toggleInlineCode
            ),
            CommandPaletteEntry(
                id: "builtin:strike",
                title: L10n.tr("shortcut.action.toggle_strikethrough"),
                category: .edit,
                shortcut: shortcutMap.displayString(for: .toggleStrikethrough),
                keywords: ["strikethrough", "删除线"],
                action: .toggleStrikethrough
            ),
            CommandPaletteEntry(
                id: "builtin:highlight",
                title: L10n.tr("shortcut.action.toggle_highlight"),
                category: .edit,
                shortcut: shortcutMap.displayString(for: .toggleHighlight),
                keywords: ["highlight", "mark", "高亮"],
                action: .toggleHighlight
            ),
            CommandPaletteEntry(
                id: "builtin:link",
                title: L10n.tr("shortcut.action.wrap_link"),
                category: .edit,
                shortcut: shortcutMap.displayString(for: .wrapLink),
                keywords: ["link", "url", "链接", "超链接"],
                action: .wrapLink
            ),
            CommandPaletteEntry(
                id: "builtin:clear-format",
                title: L10n.tr("shortcut.action.clear_formatting"),
                category: .edit,
                shortcut: shortcutMap.displayString(for: .clearFormatting),
                keywords: ["clear", "format", "strip", "清除样式"],
                action: .clearFormatting
            ),
            CommandPaletteEntry(
                id: "builtin:blockquote",
                title: L10n.tr("palette.blockquote.title"),
                category: .edit,
                shortcut: shortcutMap.displayString(for: .toggleBlockquote),
                keywords: ["quote", "blockquote", "引用"],
                action: .toggleBlockquote
            ),
            CommandPaletteEntry(
                id: "builtin:ordered-list",
                title: L10n.tr("palette.ordered_list.title"),
                category: .edit,
                shortcut: shortcutMap.displayString(for: .toggleOrderedList),
                keywords: ["ordered", "list", "ol", "有序列表"],
                action: .toggleOrderedList
            ),
            CommandPaletteEntry(
                id: "builtin:unordered-list",
                title: L10n.tr("palette.unordered_list.title"),
                category: .edit,
                shortcut: shortcutMap.displayString(for: .toggleUnorderedList),
                keywords: ["unordered", "bullet", "list", "ul", "无序列表"],
                action: .toggleUnorderedList
            ),
            CommandPaletteEntry(
                id: "builtin:task-list",
                title: L10n.tr("palette.task_list.title"),
                category: .edit,
                shortcut: shortcutMap.displayString(for: .toggleTaskList),
                keywords: ["task", "todo", "checkbox", "任务列表"],
                action: .toggleTaskList
            ),
            CommandPaletteEntry(
                id: "builtin:paragraph",
                title: L10n.tr("palette.paragraph.title"),
                category: .edit,
                shortcut: shortcutMap.displayString(for: .setParagraph),
                keywords: ["paragraph", "normal", "段落"],
                action: .setParagraph
            ),
            CommandPaletteEntry(
                id: "builtin:code-block",
                title: L10n.tr("shortcut.action.insert_code_block"),
                category: .edit,
                shortcut: shortcutMap.displayString(for: .insertCodeBlock),
                keywords: ["code", "fence", "block", "代码块"],
                action: .insertCodeBlock
            ),
            CommandPaletteEntry(
                id: "builtin:math-block",
                title: L10n.tr("shortcut.action.insert_math_block"),
                category: .edit,
                shortcut: shortcutMap.displayString(for: .insertMathBlock),
                keywords: ["math", "latex", "katex", "公式块"],
                action: .insertMathBlock
            ),
            CommandPaletteEntry(
                id: "builtin:hr",
                title: L10n.tr("shortcut.action.insert_horizontal_rule"),
                category: .edit,
                shortcut: shortcutMap.displayString(for: .insertHorizontalRule),
                keywords: ["hr", "divider", "rule", "分割线"],
                action: .insertHorizontalRule
            )
        ])

        for level in 1...6 {
            entries.append(CommandPaletteEntry(
                id: "builtin:h\(level)",
                title: L10n.tr("palette.set_heading.title", level, level),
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
                title: L10n.tr("palette.insert_template.title", tpl.title),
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
                title: L10n.tr("palette.select_theme.title", theme.displayName),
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
