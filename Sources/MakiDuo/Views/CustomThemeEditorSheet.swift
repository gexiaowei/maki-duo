import AppKit
import MakiDuoCore
import Observation
import SwiftUI

extension Color {
    static func fromHex(_ hex: String, fallback: Color = .clear) -> Color {
        guard let rgb = ThemeColorPalette.rgbComponents(from: hex) else { return fallback }
        return Color(.sRGB, red: rgb.r, green: rgb.g, blue: rgb.b, opacity: 1.0)
    }

    func toHexString(fallback: String = "#FFFFFF") -> String {
        let nsColor = NSColor(self)
        guard let rgb = nsColor.usingColorSpace(.sRGB) else { return fallback }
        return ThemeColorPalette.hexString(
            r: Double(rgb.redComponent),
            g: Double(rgb.greenComponent),
            b: Double(rgb.blueComponent)
        )
    }
}

enum CustomThemeEditorTab: String, CaseIterable, Identifiable {
    case colors = "配色与字体"
    case css = "自定义 CSS"
    var id: String { rawValue }
}

enum CustomThemeColorSlot: String, CaseIterable, Identifiable {
    case background = "背景色"
    case text = "正文色"
    case accent = "强调色"
    case codeBackground = "代码底色"
    var id: String { rawValue }
}

@Observable
@MainActor
final class CustomThemeEditorLocalState {
    var draft: CustomThemeDefinition
    var editorTab: CustomThemeEditorTab = .colors
    var editingDarkPalette: Bool
    var applyAfterSave: Bool = true
    var hexInputs: [CustomThemeColorSlot: String] = [:]

    init(initialTheme: CustomThemeDefinition) {
        self.draft = initialTheme
        self.editingDarkPalette = initialTheme.forceDark
        syncHexInputsFromDraft()
    }

    var activePalette: ThemeColorPalette {
        (draft.forceDark || editingDarkPalette) ? draft.dark : draft.light
    }

    var trimmedName: String {
        draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func currentHex(for slot: CustomThemeColorSlot) -> String {
        let p = activePalette
        switch slot {
        case .background: return p.background
        case .text: return p.text
        case .accent: return p.accent
        case .codeBackground: return p.codeBackground
        }
    }

    func setHex(_ hex: String, for slot: CustomThemeColorSlot) {
        if draft.forceDark || editingDarkPalette {
            switch slot {
            case .background: draft.dark.background = hex
            case .text: draft.dark.text = hex
            case .accent: draft.dark.accent = hex
            case .codeBackground: draft.dark.codeBackground = hex
            }
            if draft.forceDark {
                draft.light = draft.dark
            }
        } else {
            switch slot {
            case .background: draft.light.background = hex
            case .text: draft.light.text = hex
            case .accent: draft.light.accent = hex
            case .codeBackground: draft.light.codeBackground = hex
            }
        }
    }

    func syncHexInputsFromDraft() {
        for slot in CustomThemeColorSlot.allCases {
            hexInputs[slot] = currentHex(for: slot)
        }
    }

    func applyPreset(_ preset: CustomThemeDefinition, isNew: Bool) {
        draft.font = preset.font
        draft.forceDark = preset.forceDark
        draft.light = preset.light
        draft.dark = preset.dark
        if isNew && (trimmedName.isEmpty || trimmedName == "我的主题" || trimmedName.hasSuffix("自定义")) {
            draft.name = preset.name
        }
        if draft.forceDark {
            editingDarkPalette = true
        }
        syncHexInputsFromDraft()
    }
}

public struct CustomThemeEditorSheet: View {
    public let isNew: Bool
    public let onSave: (CustomThemeDefinition, Bool) -> Void
    public let onCancel: () -> Void

    @StateObject private var localHolder: ObservableHolder<CustomThemeEditorLocalState>

    public init(
        initialTheme: CustomThemeDefinition,
        isNew: Bool,
        onSave: @escaping (CustomThemeDefinition, Bool) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.isNew = isNew
        self.onSave = onSave
        self.onCancel = onCancel
        _localHolder = StateObject(wrappedValue: ObservableHolder {
            CustomThemeEditorLocalState(initialTheme: initialTheme)
        })
    }

    private var local: CustomThemeEditorLocalState { localHolder.value }

    public var body: some View {
        @Bindable var bindableLocal = local

        VStack(alignment: .leading, spacing: 14) {
            headerBar

            // Name + Font + Force Dark row
            VStack(spacing: 10) {
                HStack(spacing: 12) {
                    Text("名称")
                        .font(.system(size: 12.5, weight: .medium))
                        .frame(width: 36, alignment: .trailing)
                    TextField("例如：评审蓝、暖纸衬线", text: $bindableLocal.draft.name)
                        .textFieldStyle(.roundedBorder)

                    Menu {
                        Section("内置基准") {
                            ForEach(PreviewTheme.allCases) { builtin in
                                Button(builtin.displayName) {
                                    local.applyPreset(
                                        CustomThemeDefinition.duplicatedFromBuiltin(builtin, name: local.draft.name),
                                        isNew: isNew
                                    )
                                }
                            }
                        }
                        Section("精选配色") {
                            ForEach(CustomThemeDefinition.inspirationPresets) { preset in
                                Button(preset.name) {
                                    local.applyPreset(preset, isNew: isNew)
                                }
                            }
                        }
                    } label: {
                        Label("配色预设", systemImage: "paintpalette")
                            .font(.system(size: 12))
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }

                HStack(spacing: 12) {
                    Text("字体")
                        .font(.system(size: 12.5, weight: .medium))
                        .frame(width: 36, alignment: .trailing)

                    Picker("", selection: $bindableLocal.draft.font) {
                        ForEach(ThemeFontFamily.allCases) { font in
                            Text(font.displayName).tag(font)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 240)

                    Spacer()

                    Toggle("仅深色模式", isOn: $bindableLocal.draft.forceDark)
                        .toggleStyle(.checkbox)
                        .font(.system(size: 12))
                        .onChange(of: local.draft.forceDark) { _, forceDark in
                            if forceDark {
                                local.editingDarkPalette = true
                            }
                            local.syncHexInputsFromDraft()
                        }
                }
            }

            // Tab Switcher: Visual Palette vs Custom CSS
            HStack {
                Picker("", selection: $bindableLocal.editorTab) {
                    ForEach(CustomThemeEditorTab.allCases) { tab in
                        if tab == .css && !local.draft.customCSS.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text("\(tab.rawValue) •").tag(tab)
                        } else {
                            Text(tab.rawValue).tag(tab)
                        }
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 220)

                Spacer()

                if local.editorTab == .colors && !local.draft.forceDark {
                    Picker("", selection: $bindableLocal.editingDarkPalette) {
                        Text("浅色配色").tag(false)
                        Text("深色配色").tag(true)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 156)
                    .onChange(of: local.editingDarkPalette) { _, _ in
                        local.syncHexInputsFromDraft()
                    }
                }
            }

            if local.editorTab == .colors {
                visualColorsSection
            } else {
                customCSSSection
            }

            Divider()

            // Footer actions
            HStack(spacing: 10) {
                Toggle("保存后立即应用", isOn: $bindableLocal.applyAfterSave)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 12))

                Spacer()

                Button("取消", role: .cancel) {
                    onCancel()
                }
                .keyboardShortcut(.cancelAction)

                Button(isNew ? "创建主题" : "保存更改") {
                    var finalTheme = local.draft
                    finalTheme.name = local.trimmedName
                    onSave(finalTheme, local.applyAfterSave)
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(local.trimmedName.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 600, height: 550)
    }

    private var headerBar: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.fromHex(local.activePalette.accent, fallback: .accentColor).opacity(0.14))
                Image(systemName: "swatchpalette")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.fromHex(local.activePalette.accent, fallback: .accentColor))
            }
            .frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 1) {
                Text(isNew ? "新建自定义主题" : "编辑自定义主题")
                    .font(.system(size: 15, weight: .semibold))
                Text("调整浅色与深色配色、字体风格，或补充自定义 CSS")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
    }

    private var visualColorsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(CustomThemeColorSlot.allCases) { slot in
                    colorTile(for: slot)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("实时预览")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text((local.draft.forceDark || local.editingDarkPalette) ? "深色外观" : "浅色外观")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
                livePreviewCard
            }
        }
    }

    private func colorTile(for slot: CustomThemeColorSlot) -> some View {
        let hexValue = local.currentHex(for: slot)
        let colorBinding = Binding<Color>(
            get: { Color.fromHex(local.currentHex(for: slot), fallback: .white) },
            set: { newColor in
                let hex = newColor.toHexString(fallback: local.currentHex(for: slot))
                local.setHex(hex, for: slot)
                local.hexInputs[slot] = hex
            }
        )
        let textBinding = Binding<String>(
            get: { local.hexInputs[slot] ?? hexValue },
            set: { raw in
                local.hexInputs[slot] = raw
                let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                let withHash = cleaned.hasPrefix("#") ? cleaned : "#\(cleaned)"
                if ThemeColorPalette.isValidHex(withHash) {
                    local.setHex(withHash.uppercased(), for: slot)
                }
            }
        )

        return HStack(spacing: 10) {
            ColorPicker("", selection: colorBinding, supportsOpacity: false)
                .labelsHidden()
                .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(slot.rawValue)
                    .font(.system(size: 11.5, weight: .medium))
                TextField("#RRGGBB", text: textBinding)
                    .font(.system(size: 11.5, design: .monospaced))
                    .textFieldStyle(.plain)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(Color.fromHex(hexValue, fallback: .clear))
                .frame(width: 18, height: 18)
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .stroke(Color.primary.opacity(0.15), lineWidth: 0.7)
                )
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.035))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color.primary.opacity(0.09), lineWidth: 0.8)
        )
    }

    private var livePreviewCard: some View {
        let p = local.activePalette
        let bg = Color.fromHex(p.background, fallback: .white)
        let fg = Color.fromHex(p.text, fallback: .primary)
        let accent = Color.fromHex(p.accent, fallback: .blue)
        let codeBg = Color.fromHex(p.codeBackground, fallback: .gray.opacity(0.1))
        let fontDesign: Font.Design = {
            switch local.draft.font {
            case .system: return .default
            case .serif: return .serif
            case .mono: return .monospaced
            }
        }()

        return VStack(alignment: .leading, spacing: 9) {
            Text("订单服务架构设计")
                .font(.system(size: 15.5, weight: .bold, design: fontDesign))
                .foregroundStyle(fg)

            Rectangle()
                .fill(fg.opacity(0.14))
                .frame(height: 1)

            HStack(spacing: 4) {
                Text("通过")
                    .foregroundStyle(fg)
                Text("幂等键")
                    .font(.system(size: 11.5, design: .monospaced))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(codeBg, in: RoundedRectangle(cornerRadius: 4))
                    .foregroundStyle(fg)
                Text("保障支付回调安全，详见")
                    .foregroundStyle(fg)
                Text("接口规范")
                    .foregroundStyle(accent)
                    .underline()
                Spacer()
            }
            .font(.system(size: 12, design: fontDesign))

            // Mini diagram preview showing accent stroke
            HStack(spacing: 8) {
                previewDiagramNode("API 网关", bg: bg, fg: fg, accent: accent)
                Image(systemName: "arrow.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(fg.opacity(0.5))
                previewDiagramNode("订单服务", bg: bg, fg: fg, accent: accent)
                Image(systemName: "arrow.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(fg.opacity(0.5))
                previewDiagramNode("PostgreSQL", bg: bg, fg: fg, accent: accent)
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(codeBg.opacity(0.75), in: RoundedRectangle(cornerRadius: 7))
            .overlay(
                RoundedRectangle(cornerRadius: 7)
                    .stroke(fg.opacity(0.12), lineWidth: 0.8)
            )

            // Mini code block
            VStack(alignment: .leading, spacing: 3) {
                Text("SELECT id, status FROM orders WHERE idempotency_key = $1;")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(fg.opacity(0.9))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(codeBg, in: RoundedRectangle(cornerRadius: 7))
            .overlay(
                RoundedRectangle(cornerRadius: 7)
                    .stroke(fg.opacity(0.12), lineWidth: 0.8)
            )
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(bg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.primary.opacity(0.14), lineWidth: 1)
        )
    }

    private func previewDiagramNode(_ title: String, bg: Color, fg: Color, accent: Color) -> some View {
        Text(title)
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(bg, in: RoundedRectangle(cornerRadius: 6))
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(accent, lineWidth: 1.3)
            )
    }

    private var customCSSSection: some View {
        @Bindable var bindableLocal = local
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("补充样式规则（叠加在上方配色变量之后，导出 PDF / HTML / PNG 同步生效）")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("插入示例") {
                    let sample = """
                    #doc-container h1 {
                      border-bottom: 2px solid var(--accent);
                    }
                    #doc-container blockquote {
                      border-left-color: var(--accent);
                    }
                    """
                    if local.draft.customCSS.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        local.draft.customCSS = sample
                    } else {
                        local.draft.customCSS += "\n\n" + sample
                    }
                }
                .buttonStyle(.link)
                .font(.system(size: 11.5))
            }

            TextEditor(text: $bindableLocal.draft.customCSS)
                .font(.system(size: 12, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Color.primary.opacity(0.14), lineWidth: 0.8)
                )
                .frame(maxHeight: .infinity)

            Text("可用变量：--bg  --fg  --fg-sub  --card  --border  --accent  --code-bg  --font-body  ·  主容器：#doc-container")
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }
}
