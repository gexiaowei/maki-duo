import MakiDuoCore
import SwiftUI

public struct SettingsView: View {
    @Bindable var settings: AppSettingsStore

    public init(settings: AppSettingsStore) {
        self.settings = settings
    }

    public var body: some View {
        TabView {
            appearanceTab
                .tabItem {
                    MakiIconLabel("外观", icon: .tabAppearance, size: 18)
                }

            editorTab
                .tabItem {
                    MakiIconLabel("编辑器", icon: .modeSource, size: 18)
                }

            assetsAndLinksTab
                .tabItem {
                    MakiIconLabel("文件与链接", icon: .tabLinks, size: 18)
                }

            diagramsAndPrivacyTab
                .tabItem {
                    MakiIconLabel("渲染引擎", icon: .tabEngines, size: 18)
                }
            AISettingsView()
                .tabItem { Label("AI 助手", systemImage: "sparkles") }
        }
        .frame(width: 520, height: 430)
    }

    // MARK: - Tab 1: Appearance

    private var appearanceTab: some View {
        Form {
            Section("外观") {
                Picker("模式", selection: $settings.appearanceMode) {
                    ForEach(AppearanceMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                VStack(alignment: .leading, spacing: 8) {
                    Text("主题")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                        ForEach(PreviewTheme.allCases) { theme in
                            ThemeSwatchCard(
                                theme: theme,
                                isSelected: settings.previewTheme == theme
                            ) {
                                settings.previewTheme = theme
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
            }

            Section("排版") {
                HStack {
                    Text("字号")
                    Spacer()
                    Slider(value: $settings.editorFontSize, in: 12...22, step: 1)
                        .frame(width: 210)
                    Text("\(Int(settings.editorFontSize)) pt")
                        .font(.system(size: 12, design: .monospaced))
                        .frame(width: 44, alignment: .trailing)
                }

                HStack {
                    Text("行距")
                    Spacer()
                    Slider(value: $settings.lineHeightMultiple, in: 1.35...2.0, step: 0.05)
                        .frame(width: 210)
                    Text(String(format: "%.2fx", settings.lineHeightMultiple))
                        .font(.system(size: 12, design: .monospaced))
                        .frame(width: 44, alignment: .trailing)
                }

                HStack {
                    Text("页宽")
                    Spacer()
                    Slider(value: $settings.maxContentWidth, in: 620...1040, step: 20)
                        .frame(width: 210)
                    Text("\(Int(settings.maxContentWidth)) px")
                        .font(.system(size: 12, design: .monospaced))
                        .frame(width: 48, alignment: .trailing)
                }
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Tab 2: Editor

    private var editorTab: some View {
        Form {
            Section("视图") {
                Toggle("打字机滚动", isOn: $settings.typewriterScrolling)
                Toggle("专注模式", isOn: $settings.focusMode)
                Toggle("显示字数统计", isOn: $settings.showWordCountHUD)
            }

            Section("输入") {
                Toggle("等宽字体 (SF Mono)", isOn: $settings.useMonospaceEditorFont)
                Toggle("列表自动续行", isOn: $settings.smartListContinuation)
                Toggle("任务列表点击回写", isOn: $settings.checkboxWritebackEnabled)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Tab 3: Files & Links

    private var assetsAndLinksTab: some View {
        Form {
            Section("图片粘贴") {
                Picker("存储目录", selection: $settings.assetFolderPolicy) {
                    ForEach(AssetFolderPolicy.allCases) { policy in
                        Text(policy.displayName).tag(policy)
                    }
                }

                HStack {
                    Text("路径预览")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(settings.assetFolderPolicy.previewMarkdownSample())
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }

            Section("相对链接") {
                Picker("打开关联文档", selection: $settings.localMarkdownBehavior) {
                    ForEach(LocalMarkdownOpenBehavior.allCases) { behavior in
                        Text(behavior.displayName).tag(behavior)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Tab 4: Rendering Engines

    private var diagramsAndPrivacyTab: some View {
        Form {
            Section("预览与扩展") {
                Toggle("同步滚动", isOn: $settings.syncScrollEnabled)
                Toggle("Mermaid", isOn: $settings.enableMermaid)
                Toggle("Graphviz (DOT)", isOn: $settings.enableGraphviz)
                Toggle("Nomnoml (UML)", isOn: $settings.enableNomnoml)
                Toggle("Markmap", isOn: $settings.enableMarkmap)
                Toggle("KaTeX 数学公式", isOn: $settings.enableKaTeX)
            }

            Section("PlantUML") {
                Picker("渲染源", selection: $settings.plantUMLMode) {
                    ForEach(PlantUMLRenderMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                if settings.plantUMLMode == .localCLIOnly {
                    HStack {
                        Text("CLI 状态")
                        Spacer()
                        if let path = settings.detectedPlantUMLCLIPath {
                            HStack(spacing: 4) {
                                Image(systemName: "checkmark.circle")
                                    .symbolRenderingMode(.monochrome)
                                    .font(.system(size: 11.5, weight: .semibold))
                                Text(path)
                                    .font(.system(size: 11.5, design: .monospaced))
                            }
                            .foregroundStyle(.green)
                        } else {
                            Text("未检测到 plantuml")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                    }
                } else if settings.plantUMLMode == .customIntranetServer {
                    TextField("服务地址", text: $settings.plantUMLCustomServerURL)
                        .font(.system(size: 12, design: .monospaced))
                }

                HStack(spacing: 7) {
                    Image(systemName: settings.plantUMLMode.isPrivacyLocked ? "lock.shield" : "exclamationmark.triangle")
                        .symbolRenderingMode(.monochrome)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(settings.plantUMLMode.isPrivacyLocked ? .green : .orange)
                    Text(
                        settings.plantUMLMode.isPrivacyLocked
                            ? "源码仅在本机或受控内网渲染"
                            : "当前使用公网服务渲染"
                    )
                    .font(.system(size: 11.5))
                    .foregroundStyle(settings.plantUMLMode.isPrivacyLocked ? Color.secondary : Color.orange)
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct ThemeSwatchCard: View {
    let theme: PreviewTheme
    let isSelected: Bool
    let action: () -> Void

    private var previewColors: (bg: Color, line1: Color, line2: Color, accent: Color) {
        switch theme {
        case .typoraClean:
            return (.white, Color(white: 0.14), Color(white: 0.45), .blue)
        case .github:
            return (Color(red: 0.965, green: 0.973, blue: 0.980), Color(white: 0.15), Color(white: 0.45), .green)
        case .academicPaper:
            return (Color(red: 0.984, green: 0.973, blue: 0.945), Color(red: 0.24, green: 0.19, blue: 0.14), Color(red: 0.45, green: 0.38, blue: 0.30), .orange)
        case .nordDark:
            return (Color(red: 0.180, green: 0.204, blue: 0.251), Color(white: 0.93), Color(white: 0.78), .cyan)
        }
    }

    var body: some View {
        let c = previewColors
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                VStack(alignment: .leading, spacing: 4) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(c.line1)
                        .frame(width: 44, height: 5)
                    RoundedRectangle(cornerRadius: 2)
                        .fill(c.line2.opacity(0.6))
                        .frame(width: 68, height: 3.5)
                    RoundedRectangle(cornerRadius: 2)
                        .fill(c.accent)
                        .frame(width: 52, height: 3.5)
                }
                .padding(7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(c.bg, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(Color.primary.opacity(0.12), lineWidth: 0.8)
                )

                Text(theme.displayName)
                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? Color.accentColor : .primary)
                    .lineLimit(1)
            }
            .padding(7)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.10) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(isSelected ? Color.accentColor : Color.primary.opacity(0.12), lineWidth: isSelected ? 1.6 : 1)
            )
        }
        .buttonStyle(.plain)
    }
}
