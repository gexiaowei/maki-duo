import AppKit
import MakiDuoCore
import SwiftUI

@MainActor
final class MakiAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = true
        AppSettingsStore.shared.applySystemAppearance()

        // Ensure foreground regular app activation even when launched via `swift run` CLI
        NSApp.setActivationPolicy(.regular)
        if let iconURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns")
            ?? Bundle.module.url(forResource: "AppIcon", withExtension: "icns"),
           let appIcon = NSImage(contentsOf: iconURL) {
            NSApp.applicationIconImage = appIcon
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}

@main
struct MakiDuoApp: App {
    @NSApplicationDelegateAdaptor(MakiAppDelegate.self) private var appDelegate

    var body: some Scene {
        // Primary Document Window Group
        WindowGroup("Maki Duo") {
            MainWindowView(initialURL: Self.commandLineMarkdownURL())
                .frame(minWidth: 740, idealWidth: 1180, minHeight: 520, idealHeight: 780)
        }
        .windowToolbarStyle(.unified(showsTitle: false))
        .commands {
            MakiMenuCommands()
        }

        // Additional Window Group for opening linked local `.md` files in a new window/tab (`⌘+Click`)
        WindowGroup("Maki Duo 文稿", for: URL.self) { $fileURL in
            MainWindowView(initialURL: fileURL)
                .frame(minWidth: 740, idealWidth: 1140, minHeight: 520, idealHeight: 760)
        }
        .windowToolbarStyle(.unified(showsTitle: false))

        // Native Apple HIG Settings Scene (`⌘,`)
        Settings {
            SettingsView(settings: AppSettingsStore.shared)
        }
    }

    private static func commandLineMarkdownURL() -> URL? {
        for arg in CommandLine.arguments.dropFirst() where !arg.hasPrefix("-") {
            let url = URL(fileURLWithPath: arg).standardizedFileURL
            if FileManager.default.fileExists(atPath: url.path) {
                return url
            }
        }
        return nil
    }
}

// MARK: - Complete Apple HIG Menu Bar Equivalence (`文件 / 插入 / 格式 / 视图`)

struct MakiMenuCommands: Commands {
    @FocusedValue(\.activeDocumentSession) private var session
    @Environment(\.openWindow) private var openWindow
    @Bindable private var settings = AppSettingsStore.shared

    var body: some Commands {
        // File Menu
        CommandGroup(replacing: .newItem) {
            Button("新建窗口") {
                openWindow(value: URL(fileURLWithPath: "/nonexistent-\(UUID().uuidString).md"))
            }
            .keyboardShortcut("n", modifiers: [.command])

            Button("打开…") {
                session?.promptOpenPanel()
            }
            .keyboardShortcut("o", modifiers: [.command])
        }

        CommandGroup(replacing: .printItem) {
            Button("保存") {
                _ = session?.save()
            }
            .keyboardShortcut("s", modifiers: [.command])
            .disabled(session == nil)

            Button("另存为…") {
                _ = session?.saveAs()
            }
            .keyboardShortcut("s", modifiers: [.command, .shift])
            .disabled(session == nil)

            Button("移至…") {
                session?.moveCurrentFile()
            }
            .disabled(session == nil)

            Divider()

            Button("导出…") {
                session?.presentExportSheet()
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .exportDocument))
            .disabled(session == nil)

            Menu("导出为") {
                Button("PDF（无分页）…") {
                    guard let s = session else { return }
                    Task {
                        _ = await DocumentExporter.promptAndExport(
                            session: s,
                            settings: settings,
                            options: ExportOptions(format: .pdf, pdfPagination: .continuousSinglePage)
                        )
                    }
                }
                Button("PDF（A4）…") {
                    guard let s = session else { return }
                    Task {
                        _ = await DocumentExporter.promptAndExport(
                            session: s,
                            settings: settings,
                            options: ExportOptions(format: .pdf, pdfPagination: .paginatedA4)
                        )
                    }
                }
                Divider()
                Button("HTML…") {
                    guard let s = session else { return }
                    Task {
                        _ = await DocumentExporter.promptAndExport(
                            session: s,
                            settings: settings,
                            options: ExportOptions(format: .html)
                        )
                    }
                }
                Button("PNG…") {
                    guard let s = session else { return }
                    Task {
                        _ = await DocumentExporter.promptAndExport(
                            session: s,
                            settings: settings,
                            options: ExportOptions(format: .png)
                        )
                    }
                }
            }
            .disabled(session == nil)

            Divider()

            Button("在访达中显示") {
                session?.revealInFinder()
            }
            .disabled(session == nil)

            Button("拷贝路径") {
                session?.copyFilePath()
            }
            .disabled(session == nil)

            Divider()

            Button("打印…") {
                guard let s = session else { return }
                Task {
                    await DocumentExporter.runPrintOperation(session: s, settings: settings)
                }
            }
            .keyboardShortcut("p", modifiers: [.command])
            .disabled(session == nil)
        }

        // Edit Menu Enhancements (Paste as Plain Text, Copy as Plain/HTML, Image Batch Tools)
        CommandGroup(after: .pasteboard) {
            Button("粘贴为纯文本") {
                session?.dispatchEditorAction(.pasteAsPlainText)
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .pasteAsPlainText))
            .disabled(session == nil)

            Button("智能粘贴为 Markdown") {
                session?.dispatchEditorAction(.smartPasteMarkdown)
            }
            .disabled(session == nil)

            Menu("复制为") {
                Button("拷贝为纯文本") {
                    session?.copySelectionAsPlainText()
                }
                Button("拷贝为 HTML") {
                    session?.copySelectionAsHTML()
                }
            }
            .disabled(session == nil)

            Divider()

            Menu("查找") {
                Button("查找…") {
                    session?.openFindBar(showReplace: false)
                }
                .optionalKeyboardShortcut(settings.shortcut(for: .findInDocument))

                Button("查找与替换…") {
                    session?.openFindBar(showReplace: true)
                }
                .optionalKeyboardShortcut(settings.shortcut(for: .findAndReplace))

                Divider()

                Button("查找下一个") {
                    session?.findNext()
                }
                .optionalKeyboardShortcut(settings.shortcut(for: .findNext))

                Button("查找上一个") {
                    session?.findPrevious()
                }
                .optionalKeyboardShortcut(settings.shortcut(for: .findPrevious))
            }
            .disabled(session == nil)
        }

        // Insert Menu
        CommandMenu("插入") {
            Button("图像…") {
                session?.promptInsertImagePanel()
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .insertImage))
            .disabled(session == nil)

            Divider()

            Button("代码块") {
                session?.dispatchEditorAction(.insertCodeBlock)
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .insertCodeBlock))
            .disabled(session == nil)

            Button("公式块") {
                session?.dispatchEditorAction(.insertMathBlock)
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .insertMathBlock))
            .disabled(session == nil)

            Button("表格…") {
                session?.presentTableEditorAtCursor()
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .insertOrEditTable))
            .disabled(session == nil)

            Divider()

            Button("水平分割线") {
                session?.dispatchEditorAction(.insertHorizontalRule)
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .insertHorizontalRule))
            .disabled(session == nil)

            Button("在上方插入段落") {
                session?.dispatchEditorAction(.insertParagraphAbove)
            }
            .disabled(session == nil)

            Button("在下方插入段落") {
                session?.dispatchEditorAction(.insertParagraphBelow)
            }
            .disabled(session == nil)

            Divider()

            Button("超链接") {
                session?.dispatchEditorAction(.wrapLink)
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .wrapLink))
            .disabled(session == nil)

            Button("图表与扩展模板…") {
                session?.isQuickInsertPresented = true
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .quickInsert))
            .disabled(session == nil)

            Menu("快速插入图表") {
                ForEach(DiagramTemplates.all.prefix(6)) { tpl in
                    Button(tpl.title) {
                        session?.dispatchEditorAction(.insertSnippet(tpl.snippet))
                    }
                }
            }
            .disabled(session == nil)

            Divider()

            Menu("图片批量整理") {
                Button("上传文稿所有本地图片至图床") {
                    session?.uploadAllLocalImagesToImageHost()
                }
                Button("下载文稿所有远程图片到本地") {
                    session?.downloadAllRemoteImagesToLocal()
                }
            }
            .disabled(session == nil)
        }

        // Format Menu
        CommandMenu("格式") {
            Button("加粗") {
                session?.dispatchEditorAction(.toggleBold)
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .toggleBold))
            .disabled(session == nil)

            Button("斜体") {
                session?.dispatchEditorAction(.toggleItalic)
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .toggleItalic))
            .disabled(session == nil)

            Button("下划线") {
                session?.dispatchEditorAction(.toggleUnderline)
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .toggleUnderline))
            .disabled(session == nil)

            Button("行内代码") {
                session?.dispatchEditorAction(.toggleInlineCode)
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .toggleInlineCode))
            .disabled(session == nil)

            Button("删除线") {
                session?.dispatchEditorAction(.toggleStrikethrough)
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .toggleStrikethrough))
            .disabled(session == nil)

            Button("高亮") {
                session?.dispatchEditorAction(.toggleHighlight)
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .toggleHighlight))
            .disabled(session == nil)

            Divider()

            Button("清除样式") {
                session?.dispatchEditorAction(.clearFormatting)
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .clearFormatting))
            .disabled(session == nil)

            Divider()

            Menu("段落") {
                ForEach(1...6, id: \.self) { level in
                    Button("\(level) 级标题") {
                        session?.dispatchEditorAction(.setHeading(level))
                    }
                    .keyboardShortcut(KeyEquivalent(Character("\(level)")), modifiers: [.command, .control])
                }
                Divider()
                Button("引用") {
                    session?.dispatchEditorAction(.toggleBlockquote)
                }
                .optionalKeyboardShortcut(settings.shortcut(for: .toggleBlockquote))
                Button("有序列表") {
                    session?.dispatchEditorAction(.toggleOrderedList)
                }
                .optionalKeyboardShortcut(settings.shortcut(for: .toggleOrderedList))
                Button("无序列表") {
                    session?.dispatchEditorAction(.toggleUnorderedList)
                }
                .optionalKeyboardShortcut(settings.shortcut(for: .toggleUnorderedList))
                Button("任务列表") {
                    session?.dispatchEditorAction(.toggleTaskList)
                }
                .optionalKeyboardShortcut(settings.shortcut(for: .toggleTaskList))
                Divider()
                Button("还原为段落") {
                    session?.dispatchEditorAction(.setParagraph)
                }
                .optionalKeyboardShortcut(settings.shortcut(for: .setParagraph))
            }
            .disabled(session == nil)

            Divider()

            Button("格式化文稿") {
                session?.formatDocument()
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .formatDocument))
            .disabled(session == nil)

            Button("格式化选区") {
                session?.formatSelection()
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .formatSelection))
            .disabled(session == nil)

            Divider()

            Button("语法检查面板") {
                session?.toggleDiagnosticsPanel()
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .toggleDiagnostics))
            .disabled(session == nil)

            Button("一键修复语法问题") {
                session?.fixAllDiagnostics()
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .fixAllDiagnostics))
            .disabled(session == nil)
        }

        // Commands Menu (Command Palette + User Custom Commands)
        CommandMenu("命令") {
            Button("命令面板…") {
                session?.isCommandPalettePresented = true
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .commandPalette))
            .disabled(session == nil)

            Divider()

            let menuCustomCommands = settings.customCommands.filter { $0.isEnabled && $0.showInMenu }
            if menuCustomCommands.isEmpty {
                Button("暂无启用的自定义命令") {}
                    .disabled(true)
            } else {
                ForEach(menuCustomCommands) { cmd in
                    Button(cmd.name) {
                        session?.executeCustomCommand(cmd)
                    }
                    .disabled(session == nil)
                }
            }

            Divider()

            Button("新建自定义命令…") {
                session?.customCommandEditorDraft = CustomCommand(
                    name: "",
                    subtitle: "",
                    kind: .insertSnippet,
                    snippetTemplate: ""
                )
            }
            .disabled(session == nil)

            Button("管理自定义命令…") {
                session?.isCustomCommandsManagerPresented = true
            }
            .disabled(session == nil)
        }

        // View Menu
        CommandGroup(after: .sidebar) {
            Button(session?.isSidebarVisible == false ? "显示边栏" : "隐藏边栏") {
                session?.isSidebarVisible.toggle()
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .toggleSidebar))
            .disabled(session == nil)

            Divider()

            Button("源码") {
                session?.setViewMode(.editorOnly)
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .viewSource))
            .disabled(session == nil)

            Button("双栏") {
                session?.setViewMode(.split)
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .viewSplit))
            .disabled(session == nil)

            Button("预览") {
                session?.setViewMode(.previewOnly)
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .viewPreview))
            .disabled(session == nil)

            Button("切换视图") {
                session?.toggleSourceAndPreview()
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .toggleSourceAndPreview))
            .disabled(session == nil)

            Divider()

            Button(session?.isAuxiliaryPreviewOpen == true ? "关闭副屏预览" : "副屏预览") {
                if let session {
                    AuxiliaryPreviewWindowManager.shared.toggleAuxiliaryPreview(
                        for: session,
                        onOpenNewMarkdown: { url in openWindow(value: url) }
                    )
                }
            }
            .optionalKeyboardShortcut(settings.shortcut(for: .toggleAuxiliaryPreview))
            .disabled(session == nil)

            Divider()

            Toggle("打字机滚动", isOn: $settings.typewriterScrolling)
                .optionalKeyboardShortcut(settings.shortcut(for: .toggleTypewriter))

            Toggle("专注模式", isOn: $settings.focusMode)
                .optionalKeyboardShortcut(settings.shortcut(for: .toggleFocusMode))

            Toggle("字数统计", isOn: $settings.showWordCountHUD)
                .optionalKeyboardShortcut(settings.shortcut(for: .toggleWordCountHUD))

            Divider()

            Menu("主题") {
                ForEach(PreviewTheme.allCases) { builtin in
                    Toggle(builtin.displayName, isOn: Binding(
                        get: { settings.selectedThemeID == builtin.rawValue },
                        set: { if $0 { settings.selectedThemeID = builtin.rawValue } }
                    ))
                }

                if !settings.customThemes.isEmpty || !settings.cssThemes.isEmpty {
                    Divider()
                    ForEach(settings.customThemes) { custom in
                        Toggle(custom.name, isOn: Binding(
                            get: { settings.selectedThemeID == custom.selectionID },
                            set: { if $0 { settings.selectedThemeID = custom.selectionID } }
                        ))
                    }
                    ForEach(settings.cssThemes) { css in
                        Toggle("\(css.name) (CSS)", isOn: Binding(
                            get: { settings.selectedThemeID == css.id },
                            set: { if $0 { settings.selectedThemeID = css.id } }
                        ))
                    }
                }

                Divider()

                Button("打开主题目录…") {
                    settings.openThemesFolder()
                }
                Button("重新加载主题") {
                    settings.reloadThemesFromDisk(bumpRevision: true, forceBump: true)
                }
            }
        }
    }
}
