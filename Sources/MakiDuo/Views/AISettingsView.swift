import MakiDuoCore
import Security
import SwiftUI

private enum AIKeychain {
    static func query(_ endpoint: AIEndpoint) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "com.makiduo.editor.ai",
         kSecAttrAccount as String: endpoint.url.absoluteString]
    }

    static func read(_ endpoint: AIEndpoint) throws -> String {
        var query = query(endpoint)
        query[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return "" }
        guard status == errSecSuccess, let data = result as? Data, let key = String(data: data, encoding: .utf8)
        else { throw AIError("无法读取钥匙串，请检查访问权限。") }
        return key
    }

    static func save(_ key: String, endpoint: AIEndpoint) throws {
        var query = query(endpoint)
        let status: OSStatus
        if key.isEmpty {
            status = SecItemDelete(query as CFDictionary)
            if status == errSecItemNotFound { return }
        } else {
            let data = [kSecValueData as String: Data(key.utf8)]
            status = SecItemUpdate(query as CFDictionary, data as CFDictionary)
            if status == errSecItemNotFound {
                query.merge(data) { _, new in new }
                if SecItemAdd(query as CFDictionary, nil) == errSecSuccess { return }
            }
        }
        guard status == errSecSuccess else { throw AIError("钥匙串保存失败，请检查访问权限。") }
    }
}

struct AIConfiguration: Codable, Equatable {
    var base = "https://dashscope.aliyuncs.com/compatible-mode/v1"
    var model = "qwen-plus"
    var enabled = false

    static let preference = "maki.ai.configuration"
    static var current: Self {
        guard let data = UserDefaults.standard.data(forKey: preference),
              let value = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        return value
    }

    func credentials() throws -> (AIEndpoint, String) {
        guard enabled else { throw AIError("请先在设置中启用 AI 助手。") }
        let endpoint = try AIEndpoint(base: base, model: model)
        return (endpoint, try AIKeychain.read(endpoint))
    }
}

@MainActor
private final class AIForm: ObservableObject {
    @Published var config = AIConfiguration.current
    @Published var key = ""
    @Published var removeKey = false
    @Published var status = ""
    @Published var testing: Task<Void, Never>?
}

struct AISettingsView: View {
    @StateObject private var form = AIForm()
    var onSave: (() -> Void)?

    var body: some View {
        Form {
            Section {
                Toggle("启用 AI 助手", isOn: $form.config.enabled)
                TextField("接口地址", text: $form.config.base, prompt: Text("https://…/v1"))
                    .onChange(of: form.config.base) { form.key = ""; form.removeKey = false; form.status = "" }
                TextField("模型名称", text: $form.config.model)
                SecureField("API Key", text: $form.key, prompt: Text("留空沿用此地址的密钥，本地可免密"))
                    .disabled(form.removeKey)
                Toggle("删除此地址保存的密钥", isOn: $form.removeKey)
                    .onChange(of: form.removeKey) { form.key = "" }
            } header: {
                Text("OpenAI 兼容接口 · Chat Completions")
            } footer: {
                Text("密钥按接口地址保存在 macOS 钥匙串。只有点击生成或修复时才会发送所示素材和指令。测试连接只发送问候语，可能产生费用。")
            }
            Section {
                HStack {
                    Button("测试连接") { test() }
                    if form.testing != nil { ProgressView().controlSize(.small) }
                    Spacer()
                    Button("保存设置") { save() }.buttonStyle(.borderedProminent)
                }
                if !form.status.isEmpty { Text(form.status).font(.callout).textSelection(.enabled) }
            }
        }
        .formStyle(.grouped)
        .disabled(form.testing != nil)
        .onAppear { form.config = .current }
        .onDisappear {
            form.testing?.cancel()
            form.testing = nil
            form.key = ""
            form.removeKey = false
            form.status = ""
        }
    }

    private func save() {
        do {
            let endpoint = try AIEndpoint(base: form.config.base, model: form.config.model)
            let key = form.key.trimmingCharacters(in: .whitespacesAndNewlines)
            if form.removeKey || !key.isEmpty {
                try AIKeychain.save(key, endpoint: endpoint)
            }
            UserDefaults.standard.set(try JSONEncoder().encode(form.config), forKey: AIConfiguration.preference)
            form.key = ""
            form.removeKey = false
            form.status = "设置已保存"
            onSave?()
        } catch { form.status = error.localizedDescription }
    }

    private func test() {
        form.status = ""
        form.testing = Task {
            defer { form.testing = nil }
            do {
                let endpoint = try AIEndpoint(base: form.config.base, model: form.config.model)
                let token = try (form.key.isEmpty && !form.removeKey) ? AIKeychain.read(endpoint) : form.key.trimmingCharacters(in: .whitespacesAndNewlines)
                _ = try await endpoint.generate(key: token, system: "只回复 OK", user: "你好") { _ in }
                form.status = "已连接到 \(endpoint.model)"
            } catch { form.status = error.localizedDescription }
        }
    }
}
