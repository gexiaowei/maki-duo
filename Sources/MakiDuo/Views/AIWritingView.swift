import MakiDuoCore
import Observation
import SwiftUI

@MainActor
@Observable
private final class WritingState {
    var config = AIConfiguration.current
    var configuring = false
    var preset = "润色"
    var language = "英文"
    var instruction = ""
    var kind = DiagramKind.flow
    var result = ""
    var code = ""
    var error = ""
    var ready = false
    var job: Task<Void, Never>?
    var generation = UUID()
    var startedRepair = false

    func reset() {
        job?.cancel()
        job = nil
        generation = UUID()
        result = ""
        code = ""
        error = ""
        ready = false
    }

    func run(_ context: AIContext, instruction: String) {
        reset()
        guard config == AIConfiguration.current else {
            config = .current
            error = "模型设置已更新，请核对后重新生成。"
            return
        }
        let prompt = context.prompt(instruction: instruction, kind: kind)
        job = Task {
            defer { if !Task.isCancelled { job = nil } }
            do {
                let (endpoint, key) = try config.credentials()
                let text = try await endpoint.generate(key: key, system: prompt.system, user: prompt.user) { partial in
                    if !Task.isCancelled { self.result = partial }
                }
                try Task.checkCancellation()
                if context.action == .edit {
                    result = text
                    ready = true
                } else {
                    code = try context.diagramCode(text)
                    result = context.fenced(code, kind: kind)
                }
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
            }
        }
    }
}

struct AIWritingView: View {
    let session: DocumentSession
    let context: AIContext
    @Environment(\.dismiss) private var dismiss
    @StateObject private var holder = ObservableHolder { WritingState() }
    private var state: WritingState { holder.value }
    private var canEdit: Bool { context.action == .edit && !context.input.isEmpty }

    private var instruction: String {
        let requirement = state.instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canEdit, state.preset != "自定义" else { return requirement }
        return (state.preset == "翻译" ? "翻译成\(state.language)" : state.preset) + " " + requirement
    }

    private var missingInput: Bool {
        if canEdit && state.preset == "翻译" && state.language.trimmingCharacters(in: .whitespaces).isEmpty { return true }
        if context.input.isEmpty || (canEdit && state.preset == "自定义") { return instruction.isEmpty }
        return false
    }

    var body: some View {
        @Bindable var data = state
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("AI " + context.action.rawValue, systemImage: "sparkles").font(.headline)
                Spacer()
                if state.config.enabled {
                    Text(state.config.model + " · " + (URL(string: state.config.base)?.host ?? ""))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Button { state.configuring = true } label: { Image(systemName: "gearshape") }
                    .help("AI 设置").disabled(state.job != nil)
            }
            if !state.config.enabled {
                HStack {
                    Text("AI 默认关闭。配置模型后即可使用。")
                    Spacer()
                    Button("配置 AI 助手…") { state.configuring = true }
                }
                .padding(10).background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
            }
            controls.disabled(state.job != nil)
            if !context.diagnostic.isEmpty {
                Text(context.diagnostic).lineLimit(2).font(.caption).foregroundStyle(.orange).help(context.diagnostic)
            }
            HStack(alignment: .top, spacing: 12) {
                if !context.input.isEmpty { panel(context.action == .repair ? "当前图表" : "选中文本", text: context.input) }
                panel(context.action == .edit ? "生成结果" : "图表源码", text: state.result)
            }
            if !state.code.isEmpty && (state.ready || state.error.isEmpty) {
                diagramPreview(state.generation)
            }
            if !state.error.isEmpty {
                Text(state.error).font(.callout).foregroundStyle(.red).lineLimit(3)
                    .textSelection(.enabled).help(state.error)
            }
            HStack {
                if state.job != nil || (!state.code.isEmpty && !state.ready && state.error.isEmpty) {
                    ProgressView().controlSize(.small)
                    Text(state.job != nil ? "正在生成…" : "正在本地校验图表…")
                } else {
                    Text(context.action == .repair ? "仅发送当前图表、报错和指令" :
                         (context.input.isEmpty ? "仅发送输入的指令" : "仅发送选中文本和指令"))
                }
                Spacer()
                if state.ready {
                    Button("复制") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(state.result, forType: .string)
                    }
                }
            }.font(.caption).foregroundStyle(.secondary)
            Divider()
            HStack {
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                if state.job != nil {
                    Button("停止生成") { state.reset() }
                } else {
                    Button(state.result.isEmpty ? (context.action == .repair ? "开始修复" : "生成") : "重新生成") {
                        state.run(context, instruction: instruction)
                    }
                    .disabled(missingInput || !state.config.enabled)
                    .keyboardShortcut(.return, modifiers: .command)
                    if state.ready {
                        if context.action == .diagram && !context.input.isEmpty {
                            Button("替换选区") { apply(below: false) }
                            Button("在下方插入") { apply(below: true) }.buttonStyle(.borderedProminent)
                        } else {
                            if canEdit { Button("在下方插入") { apply(below: true) } }
                            Button(context.input.isEmpty ? "在光标处插入" : (canEdit ? "替换选区" : "应用修复")) {
                                apply(below: false)
                            }.buttonStyle(.borderedProminent)
                        }
                    }
                }
            }
        }
        .padding(20)
        .frame(width: 680, height: 510)
        .onAppear {
            if context.action == .repair && state.config.enabled && !context.diagnostic.isEmpty && !state.startedRepair {
                state.startedRepair = true
                state.run(context, instruction: "")
            }
        }
        .onDisappear { state.reset() }
        .sheet(isPresented: $data.configuring) {
            VStack(spacing: 0) {
                AISettingsView {
                    state.config = .current
                    state.configuring = false
                    state.reset()
                }
                HStack {
                    Spacer()
                    Button("关闭") { state.configuring = false }.keyboardShortcut(.cancelAction)
                }.padding()
            }.frame(width: 510, height: 430)
        }
    }

    private var controls: some View {
        @Bindable var data = state
        return VStack(alignment: .leading, spacing: 10) {
            if canEdit {
                HStack {
                    Picker("编辑方式", selection: $data.preset) {
                        ForEach(["润色", "扩写", "精简", "翻译", "自定义"], id: \.self) { Text($0) }
                    }.pickerStyle(.segmented).labelsHidden()
                    if state.preset == "翻译" {
                        TextField("目标语言", text: $data.language).frame(width: 100)
                    }
                }
            } else if context.action == .diagram {
                Picker("图表类型", selection: $data.kind) {
                    ForEach(DiagramKind.allCases) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented).labelsHidden()
            }
            TextField(context.input.isEmpty ? (context.action == .diagram ? "描述流程、角色和交互…" : "想在光标处写什么？") :
                      (canEdit && state.preset == "自定义" ? "输入编辑指令…" : "补充要求（可选）"),
                      text: $data.instruction, axis: .vertical)
                .lineLimit(1...3).textFieldStyle(.roundedBorder)
        }
        .onChange(of: state.preset) { state.reset() }
        .onChange(of: state.kind) { state.reset() }
        .onChange(of: state.language) { state.reset() }
    }

    private func panel(_ title: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            ScrollView {
                Text(verbatim: text.isEmpty ? "结果将在这里显示" : text)
                    .foregroundStyle(text.isEmpty ? Color.secondary : Color.primary)
                    .font(.system(size: 13, design: context.action == .edit ? .default : .monospaced))
                    .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(10)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(.quaternary))
        }.frame(maxWidth: .infinity)
    }

    private func diagramPreview(_ generation: UUID) -> some View {
        AIDiagramPreview(language: context.language ?? state.kind.language, code: state.code) { message in
            guard generation == state.generation else { return }
            state.error = message.map { "图表未通过校验，请重新生成。\($0)" } ?? ""
            state.ready = message == nil
        }
        .id(generation).frame(height: 145).clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func apply(below: Bool) {
        do {
            guard let editor = session.aiEditor, !editor.hasMarkedText(),
                  editor.string.utf8.elementsEqual(session.markdownText.utf8) else {
                throw AIError("编辑器尚未就绪，请重新打开 AI 助手。")
            }
            let change = try context.replacement(state.result, below: below, current: session.markdownText)
            editor.breakUndoCoalescing()
            editor.insertText(change.replacementText, replacementRange: change.replaceRange)
            editor.breakUndoCoalescing()
            editor.undoManager?.setActionName("AI " + context.action.rawValue)
            editor.scrollRangeToVisible(editor.selectedRange())
            dismiss()
        } catch { state.error = error.localizedDescription }
    }
}
