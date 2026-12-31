import AppKit
import MakiDuoCore
import Observation
import SwiftUI

@Observable
@MainActor
final class AISettingsTabLocalState {
    var apiKeyDraft: String = ""
    var hasStoredKey: Bool = false
    var isTestingConnection: Bool = false
    var testResultMessage: String = ""
    var testSucceeded: Bool = false
    var testTask: Task<Void, Never>?
}

/// Native macOS Grouped Form Settings Tab for Dual-Protocol AI Runtime (Local CLI + OpenAI-Compatible HTTP).
public struct AISettingsTabView: View {
    @Bindable public var settings: AppSettingsStore
    @StateObject private var localHolder = ObservableHolder { AISettingsTabLocalState() }

    public init(settings: AppSettingsStore) {
        self.settings = settings
    }

    private var local: AISettingsTabLocalState { localHolder.value }

    public var body: some View {
        @Bindable var bindableLocal = local
        let _ = settings.languageRevision

        Form {
            Section(L10n.tr("settings.ai.section_general")) {
                Toggle(L10n.tr("settings.ai.enable"), isOn: $settings.aiConfig.isEnabled)

                Picker(L10n.tr("settings.ai.backend_mode"), selection: $settings.aiConfig.backendMode) {
                    ForEach(AIBackendMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .disabled(!settings.aiConfig.isEnabled)
            }

            if settings.aiConfig.backendMode == .localCLI {
                localCLISection
                    .disabled(!settings.aiConfig.isEnabled)
            } else {
                httpAPISection(bindableLocal: bindableLocal)
                    .disabled(!settings.aiConfig.isEnabled)
            }

            Section(L10n.tr("settings.ai.section_verify")) {
                Toggle(L10n.tr("ai.translate.sync_diagrams"), isOn: $settings.aiConfig.translateDiagramLabels)
                    .disabled(!settings.aiConfig.isEnabled)

                HStack(spacing: 10) {
                    Button(L10n.tr("settings.ai.test_connection")) {
                        runConnectionTest()
                    }
                    .disabled(!settings.aiConfig.isEnabled || local.isTestingConnection)

                    if local.isTestingConnection {
                        ProgressView()
                            .controlSize(.small)
                        Button(L10n.tr("common.cancel")) {
                            local.testTask?.cancel()
                            local.isTestingConnection = false
                        }
                        .buttonStyle(.link)
                        .font(.system(size: 11.5))
                    }

                    Spacer()

                    if !local.testResultMessage.isEmpty {
                        HStack(spacing: 4) {
                            Image(systemName: local.testSucceeded ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                .font(.system(size: 11.5))
                            Text(local.testResultMessage)
                                .font(.system(size: 11.5))
                                .lineLimit(2)
                                .textSelection(.enabled)
                        }
                        .foregroundStyle(local.testSucceeded ? Color.green : Color.orange)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            refreshKeychainStatus()
            settings.refreshDetectedCLIsAsync()
        }
        .onChange(of: settings.aiConfig.httpPreset) { _, newPreset in
            if newPreset != .custom {
                settings.aiConfig.httpBaseURL = newPreset.defaultBaseURL
                settings.aiConfig.httpModel = newPreset.defaultModel
            }
            local.apiKeyDraft = ""
            local.testResultMessage = ""
            refreshKeychainStatus()
        }
        .onChange(of: settings.aiConfig.httpBaseURL) { _, _ in
            refreshKeychainStatus()
        }
        .onChange(of: settings.aiConfig.cliKind) { _, _ in
            local.testResultMessage = ""
            settings.refreshDetectedCLIsAsync()
        }
        .onDisappear {
            local.testTask?.cancel()
            local.isTestingConnection = false
        }
    }

    // MARK: - Local CLI Section

    private var localCLISection: some View {
        let cliStatus = settings.activeCLIDetectionStatus
        let installedAgents = settings.installedLocalAgents
        let uninstalledNames = settings.discoveredLocalAgents
            .filter { !$0.isInstalled }
            .map(\.displayName)

        return Section(L10n.tr("settings.ai.section_cli")) {
            // Auto-Discovered Local Agents Quick-Select Strip
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text(L10n.tr("ai.discovery.detected_header"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        settings.refreshDetectedCLIsAsync()
                    } label: {
                        Label(L10n.tr("ai.discovery.rescan"), systemImage: "arrow.clockwise")
                            .font(.system(size: 11))
                    }
                    .buttonStyle(.link)
                }

                if installedAgents.isEmpty {
                    Text(L10n.tr("ai.discovery.none_found"))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 2)
                } else {
                    VStack(spacing: 5) {
                        ForEach(installedAgents) { agent in
                            discoveredAgentRow(agent)
                        }
                    }
                }

                if !uninstalledNames.isEmpty {
                    Text(L10n.tr("ai.discovery.not_installed_list", uninstalledNames.joined(separator: " · ")))
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.vertical, 3)

            Picker(L10n.tr("settings.ai.cli_tool"), selection: $settings.aiConfig.cliKind) {
                ForEach(AICLIProviderKind.allCases) { kind in
                    Text(kind.displayName).tag(kind)
                }
            }

            if settings.aiConfig.cliKind == .acp {
                HStack {
                    Text(L10n.tr("settings.engines.cli_status"))
                    Spacer()
                    if cliStatus.isAvailable, let path = cliStatus.resolvedPath {
                        HStack(spacing: 5) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 11.5))
                            Text("\(path) (ACP)")
                                .font(.system(size: 11, design: .monospaced))
                                .lineLimit(1)
                        }
                        .foregroundStyle(.green)
                    } else if settings.isProbingAICLI {
                        ProgressView()
                            .controlSize(.mini)
                    } else {
                        Text(L10n.tr("settings.ai.acp_not_detected"))
                            .font(.system(size: 11.5))
                            .foregroundStyle(.orange)
                    }

                    Button {
                        settings.refreshDetectedCLIsAsync()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11))
                    }
                    .buttonStyle(.borderless)
                    .help(L10n.tr("settings.ai.redetect_cli"))
                }

                HStack(spacing: 6) {
                    TextField(
                        L10n.tr("settings.ai.acp_cmd"),
                        text: $settings.aiConfig.acpCommand,
                        prompt: Text("codex-acp / claude-agent-acp / gemini --experimental-acp")
                    )
                    .font(.system(size: 12, design: .monospaced))
                    .onSubmit {
                        AIJSONRPCDaemonPool.shared.resetAllSessions()
                        settings.refreshDetectedCLIsAsync()
                    }

                    Menu(L10n.tr("settings.ai.acp_presets")) {
                        Button("Antigravity (agy acp)") {
                            settings.aiConfig.acpCommand = "agy acp"
                            AIJSONRPCDaemonPool.shared.resetAllSessions()
                            settings.refreshDetectedCLIsAsync()
                        }
                        Button("OpenCode (opencode acp)") {
                            settings.aiConfig.acpCommand = "opencode acp"
                            AIJSONRPCDaemonPool.shared.resetAllSessions()
                            settings.refreshDetectedCLIsAsync()
                        }
                        Divider()
                        Button("Codex ACP (codex-acp)") {
                            settings.aiConfig.acpCommand = "codex-acp"
                            AIJSONRPCDaemonPool.shared.resetAllSessions()
                            settings.refreshDetectedCLIsAsync()
                        }
                        Button("Codex ACP via npx (@zed-industries/codex-acp)") {
                            settings.aiConfig.acpCommand = "npx -y @zed-industries/codex-acp"
                            AIJSONRPCDaemonPool.shared.resetAllSessions()
                            settings.refreshDetectedCLIsAsync()
                        }
                        Button("Claude Agent ACP (claude-agent-acp)") {
                            settings.aiConfig.acpCommand = "claude-agent-acp"
                            AIJSONRPCDaemonPool.shared.resetAllSessions()
                            settings.refreshDetectedCLIsAsync()
                        }
                        Button("Gemini CLI ACP (gemini --experimental-acp)") {
                            settings.aiConfig.acpCommand = "gemini --experimental-acp"
                            AIJSONRPCDaemonPool.shared.resetAllSessions()
                            settings.refreshDetectedCLIsAsync()
                        }
                        Button("Goose ACP (goose acp)") {
                            settings.aiConfig.acpCommand = "goose acp"
                            AIJSONRPCDaemonPool.shared.resetAllSessions()
                            settings.refreshDetectedCLIsAsync()
                        }
                    }
                    .fixedSize()
                }
            } else if settings.aiConfig.cliKind != .custom {
                HStack {
                    Text(L10n.tr("settings.engines.cli_status"))
                    Spacer()
                    if cliStatus.isAvailable, let path = cliStatus.resolvedPath {
                        HStack(spacing: 5) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 11.5))
                            Text(cliStatus.versionText.map { "\(path) (\($0))" } ?? path)
                                .font(.system(size: 11, design: .monospaced))
                                .lineLimit(1)
                        }
                        .foregroundStyle(.green)
                    } else if settings.isProbingAICLI {
                        ProgressView()
                            .controlSize(.mini)
                    } else {
                        Text(L10n.tr("settings.ai.cli_not_detected"))
                            .font(.system(size: 11.5))
                            .foregroundStyle(.orange)
                    }

                    Button {
                        settings.refreshDetectedCLIsAsync()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11))
                    }
                    .buttonStyle(.borderless)
                    .help(L10n.tr("settings.ai.redetect_cli"))
                }

                TextField(
                    L10n.tr("settings.ai.cli_custom_path"),
                    text: $settings.aiConfig.customCLIBinaryPath,
                    prompt: Text(L10n.tr("settings.ai.cli_custom_path_prompt"))
                )
                .font(.system(size: 12, design: .monospaced))
                .onSubmit {
                    AIJSONRPCDaemonPool.shared.resetAllSessions()
                    settings.refreshDetectedCLIsAsync()
                }

                TextField(
                    L10n.tr("settings.ai.cli_model_override"),
                    text: $settings.aiConfig.cliModelOverride,
                    prompt: Text(L10n.tr("settings.ai.cli_model_override_prompt"))
                )
                .font(.system(size: 12, design: .monospaced))

                if settings.aiConfig.cliKind == .codex {
                    Picker(L10n.tr("settings.ai.codex_effort"), selection: $settings.aiConfig.codexEffort) {
                        ForEach(AICodexEffortPreference.allCases) { effort in
                            Text(effort.displayName).tag(effort)
                        }
                    }
                }
            } else {
                TextField(
                    L10n.tr("settings.ai.custom_cli_cmd"),
                    text: $settings.aiConfig.customCLICommand,
                    prompt: Text("ollama run qwen2.5:7b")
                )
                .font(.system(size: 12, design: .monospaced))

                Text(L10n.tr("settings.ai.custom_cli_hint"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - OpenAI-Compatible HTTP API Section

    private func httpAPISection(bindableLocal: AISettingsTabLocalState) -> some View {
        @Bindable var b = bindableLocal
        return Section(L10n.tr("settings.ai.section_http")) {
            Picker(L10n.tr("settings.ai.http_preset"), selection: $settings.aiConfig.httpPreset) {
                ForEach(AIHTTPPreset.allCases) { preset in
                    Text(preset.displayName).tag(preset)
                }
            }

            TextField(
                L10n.tr("settings.ai.http_base_url"),
                text: $settings.aiConfig.httpBaseURL,
                prompt: Text("https://api.openai.com/v1")
            )
            .font(.system(size: 12, design: .monospaced))

            TextField(
                L10n.tr("settings.ai.http_model"),
                text: $settings.aiConfig.httpModel,
                prompt: Text("qwen-plus / gpt-4.1-mini / deepseek-chat")
            )
            .font(.system(size: 12, design: .monospaced))

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    SecureField(
                        "API Key",
                        text: $b.apiKeyDraft,
                        prompt: Text(
                            local.hasStoredKey
                                ? L10n.tr("settings.ai.key_saved_placeholder")
                                : (settings.aiConfig.httpPreset.allowsEmptyAPIKey
                                   ? L10n.tr("settings.ai.key_optional_local")
                                   : L10n.tr("settings.ai.key_enter_prompt"))
                        )
                    )
                    .onSubmit {
                        commitAPIKeyDraftIfNeeded()
                    }

                    if !local.apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Button(L10n.tr("settings.ai.save_key")) {
                            commitAPIKeyDraftIfNeeded()
                        }
                        .controlSize(.small)
                    } else if local.hasStoredKey {
                        Button(L10n.tr("settings.ai.clear_key")) {
                            clearStoredKey()
                        }
                        .buttonStyle(.link)
                        .font(.system(size: 11.5))
                    }
                }

                if local.hasStoredKey {
                    HStack(spacing: 4) {
                        Image(systemName: "key.fill")
                            .font(.system(size: 10))
                        Text(L10n.tr("settings.ai.keychain_stored_badge"))
                            .font(.system(size: 11))
                    }
                    .foregroundStyle(.green)
                }
            }
        }
    }

    // MARK: - Keychain & Connection Test Helpers

    private func discoveredAgentRow(_ agent: AIDiscoveredLocalAgent) -> some View {
        let isActive = settings.aiConfig.matchesDiscoveredAgent(agent)
        return Button {
            settings.switchToDiscoveredLocalAgent(agent)
            local.testResultMessage = ""
        } label: {
            HStack(spacing: 8) {
                Circle()
                    .fill(Color.green)
                    .frame(width: 6.5, height: 6.5)

                Text(agent.displayName)
                    .font(.system(size: 12, weight: isActive ? .semibold : .medium))
                    .foregroundStyle(isActive ? Color.accentColor : .primary)

                Text(agent.protocolBadge)
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(isActive ? Color.accentColor : .secondary)
                    .padding(.horizontal, 5.5)
                    .padding(.vertical, 1.5)
                    .background(
                        Capsule()
                            .fill(isActive ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.06))
                    )

                Spacer()

                Text(agent.abbreviatedPath)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)

                Image(systemName: isActive ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 12.5))
                    .foregroundStyle(isActive ? Color.accentColor : Color.secondary.opacity(0.4))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isActive ? Color.accentColor.opacity(0.10) : Color.primary.opacity(0.035))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(isActive ? Color.accentColor.opacity(0.45) : Color.primary.opacity(0.08), lineWidth: 0.85)
            )
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func refreshKeychainStatus() {
        local.hasStoredKey = AIKeychainStore.hasSavedAPIKey(account: settings.aiConfig.keychainAccountKey)
    }

    private func commitAPIKeyDraftIfNeeded() {
        let trimmed = local.apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        do {
            try AIKeychainStore.saveAPIKey(trimmed, account: settings.aiConfig.keychainAccountKey)
            local.apiKeyDraft = ""
            refreshKeychainStatus()
            local.testSucceeded = true
            local.testResultMessage = L10n.tr("settings.ai.key_saved_toast")
        } catch {
            local.testSucceeded = false
            local.testResultMessage = error.localizedDescription
        }
    }

    private func clearStoredKey() {
        do {
            try AIKeychainStore.saveAPIKey("", account: settings.aiConfig.keychainAccountKey)
            local.apiKeyDraft = ""
            refreshKeychainStatus()
            local.testResultMessage = ""
        } catch {
            local.testSucceeded = false
            local.testResultMessage = error.localizedDescription
        }
    }

    private func runConnectionTest() {
        commitAPIKeyDraftIfNeeded()
        local.testTask?.cancel()
        local.isTestingConnection = true
        local.testResultMessage = ""

        let cfg = settings.aiConfig
        let apiKey = (cfg.backendMode == .openAICompatibleHTTP)
            ? AIKeychainStore.readAPIKey(account: cfg.keychainAccountKey)
            : ""

        let start = Date()
        local.testTask = Task { @MainActor in
            do {
                let req = AIRequest(
                    systemPrompt: "Reply with the exact two letters OK and nothing else.",
                    userPrompt: "Ping",
                    preferFastEffort: true,
                    timeoutSeconds: 30
                )
                var responseText = ""
                for try await ev in AIRuntimeClient.stream(request: req, config: cfg, apiKey: apiKey) {
                    if case .completed(let final) = ev {
                        responseText = final
                    } else if case .partialText(let part) = ev {
                        responseText = part
                    }
                }
                let elapsed = String(format: "%.1fs", Date().timeIntervalSince(start))
                let snippet = String(responseText.trimmingCharacters(in: .whitespacesAndNewlines).prefix(24))
                local.isTestingConnection = false
                local.testSucceeded = true
                local.testResultMessage = L10n.tr("settings.ai.test_ok", cfg.activeProviderSummary, elapsed, snippet)
            } catch is CancellationError {
                local.isTestingConnection = false
            } catch {
                local.isTestingConnection = false
                local.testSucceeded = false
                local.testResultMessage = error.localizedDescription
            }
        }
    }
}
