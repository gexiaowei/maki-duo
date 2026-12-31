import Darwin
import Foundation

public struct AIRuntimeError: LocalizedError, Equatable, Sendable {
    public let message: String

    public init(_ message: String) {
        self.message = message
    }

    public var errorDescription: String? { message }
}

public enum AIBackendMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case localCLI = "local_cli"
    case openAICompatibleHTTP = "openai_http"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .localCLI: return L10n.tr("ai.backend.local_cli")
        case .openAICompatibleHTTP: return L10n.tr("ai.backend.openai_http")
        }
    }
}

public enum AICLIProviderKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case codex = "codex"
    case acp = "acp"
    case claude = "claude"
    case custom = "custom"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .codex: return L10n.tr("ai.cli.codex_rpc")
        case .acp: return L10n.tr("ai.cli.acp_standard")
        case .claude: return "Claude Code CLI (claude)"
        case .custom: return L10n.tr("ai.cli.custom")
        }
    }

    public var binaryName: String? {
        switch self {
        case .codex: return "codex"
        case .acp: return nil
        case .claude: return "claude"
        case .custom: return nil
        }
    }

    public var usesPersistentJSONRPC: Bool {
        self == .codex || self == .acp
    }
}

public enum AICodexEffortPreference: String, CaseIterable, Codable, Identifiable, Sendable {
    case auto = "auto"
    case low = "low"
    case medium = "medium"
    case high = "high"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .auto: return L10n.tr("ai.effort.auto")
        case .low: return L10n.tr("ai.effort.low")
        case .medium: return L10n.tr("ai.effort.medium")
        case .high: return L10n.tr("ai.effort.high")
        }
    }

    public func resolvedCLIValue(preferFast: Bool) -> String {
        switch self {
        case .auto: return preferFast ? "low" : "medium"
        case .low: return "low"
        case .medium: return "medium"
        case .high: return "high"
        }
    }
}

public enum AIHTTPPreset: String, CaseIterable, Codable, Identifiable, Sendable {
    case bailian = "bailian"
    case deepseek = "deepseek"
    case openai = "openai"
    case openrouter = "openrouter"
    case ollama = "ollama"
    case lmStudio = "lm_studio"
    case custom = "custom"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .bailian: return L10n.tr("ai.preset.bailian")
        case .deepseek: return "DeepSeek"
        case .openai: return "OpenAI"
        case .openrouter: return "OpenRouter"
        case .ollama: return "Ollama (Local)"
        case .lmStudio: return "LM Studio (Local)"
        case .custom: return L10n.tr("ai.preset.custom")
        }
    }

    public var defaultBaseURL: String {
        switch self {
        case .bailian: return "https://dashscope.aliyuncs.com/compatible-mode/v1"
        case .deepseek: return "https://api.deepseek.com/v1"
        case .openai: return "https://api.openai.com/v1"
        case .openrouter: return "https://openrouter.ai/api/v1"
        case .ollama: return "http://127.0.0.1:11434/v1"
        case .lmStudio: return "http://127.0.0.1:1234/v1"
        case .custom: return "https://api.openai.com/v1"
        }
    }

    public var defaultModel: String {
        switch self {
        case .bailian: return "qwen-plus"
        case .deepseek: return "deepseek-chat"
        case .openai: return "gpt-4.1-mini"
        case .openrouter: return "openai/gpt-4.1-mini"
        case .ollama: return "qwen2.5:7b"
        case .lmStudio: return "local-model"
        case .custom: return "gpt-4.1-mini"
        }
    }

    public var allowsEmptyAPIKey: Bool {
        switch self {
        case .ollama, .lmStudio: return true
        default: return false
        }
    }
}

public struct AISettingsConfig: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var backendMode: AIBackendMode
    public var cliKind: AICLIProviderKind
    public var customCLIBinaryPath: String
    public var cliModelOverride: String
    public var codexEffort: AICodexEffortPreference
    public var acpCommand: String
    public var customCLICommand: String

    public var httpPreset: AIHTTPPreset
    public var httpBaseURL: String
    public var httpModel: String
    public var httpTemperature: Double

    public var translateDiagramLabels: Bool

    public init(
        isEnabled: Bool = true,
        backendMode: AIBackendMode = .localCLI,
        cliKind: AICLIProviderKind = .codex,
        customCLIBinaryPath: String = "",
        cliModelOverride: String = "",
        codexEffort: AICodexEffortPreference = .auto,
        acpCommand: String = "codex-acp",
        customCLICommand: String = "",
        httpPreset: AIHTTPPreset = .bailian,
        httpBaseURL: String = AIHTTPPreset.bailian.defaultBaseURL,
        httpModel: String = AIHTTPPreset.bailian.defaultModel,
        httpTemperature: Double = 0.2,
        translateDiagramLabels: Bool = true
    ) {
        self.isEnabled = isEnabled
        self.backendMode = backendMode
        self.cliKind = cliKind
        self.customCLIBinaryPath = customCLIBinaryPath
        self.cliModelOverride = cliModelOverride
        self.codexEffort = codexEffort
        self.acpCommand = acpCommand
        self.customCLICommand = customCLICommand
        self.httpPreset = httpPreset
        self.httpBaseURL = httpBaseURL
        self.httpModel = httpModel
        self.httpTemperature = httpTemperature
        self.translateDiagramLabels = translateDiagramLabels
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        isEnabled = try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        backendMode = try c.decodeIfPresent(AIBackendMode.self, forKey: .backendMode) ?? .localCLI
        cliKind = try c.decodeIfPresent(AICLIProviderKind.self, forKey: .cliKind) ?? .codex
        customCLIBinaryPath = try c.decodeIfPresent(String.self, forKey: .customCLIBinaryPath) ?? ""
        cliModelOverride = try c.decodeIfPresent(String.self, forKey: .cliModelOverride) ?? ""
        codexEffort = try c.decodeIfPresent(AICodexEffortPreference.self, forKey: .codexEffort) ?? .auto
        acpCommand = try c.decodeIfPresent(String.self, forKey: .acpCommand) ?? "codex-acp"
        customCLICommand = try c.decodeIfPresent(String.self, forKey: .customCLICommand) ?? ""
        httpPreset = try c.decodeIfPresent(AIHTTPPreset.self, forKey: .httpPreset) ?? .bailian
        httpBaseURL = try c.decodeIfPresent(String.self, forKey: .httpBaseURL) ?? AIHTTPPreset.bailian.defaultBaseURL
        httpModel = try c.decodeIfPresent(String.self, forKey: .httpModel) ?? AIHTTPPreset.bailian.defaultModel
        httpTemperature = try c.decodeIfPresent(Double.self, forKey: .httpTemperature) ?? 0.2
        translateDiagramLabels = try c.decodeIfPresent(Bool.self, forKey: .translateDiagramLabels) ?? true
    }

    public static let `default` = AISettingsConfig()

    /// Normalized Keychain account identifier for the active HTTP endpoint.
    public var keychainAccountKey: String {
        let trimmed = httpBaseURL.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if httpPreset != .custom {
            return "preset:\(httpPreset.rawValue):\(trimmed)"
        }
        return "custom:\(trimmed)"
    }

    public var activeProviderSummary: String {
        switch backendMode {
        case .localCLI:
            let modelSuffix = cliModelOverride.trimmingCharacters(in: .whitespacesAndNewlines)
            switch cliKind {
            case .codex:
                return modelSuffix.isEmpty ? "Codex JSON-RPC" : "Codex · \(modelSuffix)"
            case .acp:
                let cmdTrimmed = acpCommand.trimmingCharacters(in: .whitespacesAndNewlines)
                let firstWord = cmdTrimmed.split(whereSeparator: \.isWhitespace).first.map {
                    URL(fileURLWithPath: String($0)).lastPathComponent.lowercased()
                } ?? "acp"
                switch firstWord {
                case "agy": return "Antigravity · ACP"
                case "opencode", "opencode2": return "OpenCode · ACP"
                case "codex-acp": return "Codex · ACP"
                case "claude-agent-acp", "claude-code-acp": return "Claude · ACP"
                case "gemini": return "Gemini · ACP"
                case "goose": return "Goose · ACP"
                default: return "ACP · \(firstWord)"
                }
            case .claude:
                return modelSuffix.isEmpty ? "Claude CLI" : "Claude · \(modelSuffix)"
            case .custom:
                return L10n.tr("ai.cli.custom_short")
            }
        case .openAICompatibleHTTP:
            let model = httpModel.trimmingCharacters(in: .whitespacesAndNewlines)
            return model.isEmpty ? httpPreset.displayName : model
        }
    }

    public func matchesDiscoveredAgent(_ agent: AIDiscoveredLocalAgent) -> Bool {
        guard backendMode == .localCLI else { return false }
        guard cliKind == agent.cliKind else { return false }
        if agent.cliKind == .acp {
            let cur = acpCommand.trimmingCharacters(in: .whitespacesAndNewlines)
            if cur == agent.launchCommand { return true }
            let curBin = cur.split(whereSeparator: \.isWhitespace).first.map {
                URL(fileURLWithPath: String($0)).lastPathComponent.lowercased()
            } ?? ""
            let agentBin = agent.binaryCandidates.map { $0.lowercased() }
            return agentBin.contains(curBin)
        }
        return true
    }

    public mutating func applyDiscoveredAgent(_ agent: AIDiscoveredLocalAgent) {
        backendMode = .localCLI
        cliKind = agent.cliKind
        if agent.cliKind == .acp {
            acpCommand = agent.launchCommand
        }
    }
}

public struct AIDiscoveredLocalAgent: Identifiable, Equatable, Sendable {
    public let id: String
    public let displayName: String
    public let protocolBadge: String
    public let cliKind: AICLIProviderKind
    public let binaryCandidates: [String]
    public let defaultArgs: String
    public let isInstalled: Bool
    public let resolvedExecutablePath: String?

    public init(
        id: String,
        displayName: String,
        protocolBadge: String,
        cliKind: AICLIProviderKind,
        binaryCandidates: [String],
        defaultArgs: String,
        isInstalled: Bool,
        resolvedExecutablePath: String?
    ) {
        self.id = id
        self.displayName = displayName
        self.protocolBadge = protocolBadge
        self.cliKind = cliKind
        self.binaryCandidates = binaryCandidates
        self.defaultArgs = defaultArgs
        self.isInstalled = isInstalled
        self.resolvedExecutablePath = resolvedExecutablePath
    }

    /// Launch command string used when `cliKind == .acp`.
    public var launchCommand: String {
        let bin = binaryCandidates.first ?? id
        if defaultArgs.isEmpty { return bin }
        return "\(bin) \(defaultArgs)"
    }

    public var abbreviatedPath: String {
        guard let p = resolvedExecutablePath else { return "" }
        return (p as NSString).abbreviatingWithTildeInPath
    }
}

public struct CLIDetectionStatus: Equatable, Sendable {
    public let isAvailable: Bool
    public let resolvedPath: String?
    public let versionText: String?

    public init(isAvailable: Bool, resolvedPath: String?, versionText: String? = nil) {
        self.isAvailable = isAvailable
        self.resolvedPath = resolvedPath
        self.versionText = versionText
    }

    public static let notFound = CLIDetectionStatus(isAvailable: false, resolvedPath: nil, versionText: nil)
}

public struct AIChatMessage: Equatable, Sendable {
    public let role: String
    public let content: String

    public init(role: String, content: String) {
        self.role = role
        self.content = content
    }
}

public struct AIRequest: Sendable {
    public let systemPrompt: String
    public let userPrompt: String
    public let preferFastEffort: Bool
    public let timeoutSeconds: TimeInterval
    public let conversationID: String?
    public let isFollowUpTurn: Bool
    public let priorTurns: [AIChatMessage]

    public init(
        systemPrompt: String,
        userPrompt: String,
        preferFastEffort: Bool = true,
        timeoutSeconds: TimeInterval = 180,
        conversationID: String? = nil,
        isFollowUpTurn: Bool = false,
        priorTurns: [AIChatMessage] = []
    ) {
        self.systemPrompt = systemPrompt
        self.userPrompt = userPrompt
        self.preferFastEffort = preferFastEffort
        self.timeoutSeconds = timeoutSeconds
        self.conversationID = conversationID
        self.isFollowUpTurn = isFollowUpTurn
        self.priorTurns = priorTurns
    }

    public func withSession(
        conversationID: String,
        isFollowUpTurn: Bool,
        priorTurns: [AIChatMessage]
    ) -> AIRequest {
        AIRequest(
            systemPrompt: systemPrompt,
            userPrompt: userPrompt,
            preferFastEffort: preferFastEffort,
            timeoutSeconds: timeoutSeconds,
            conversationID: conversationID,
            isFollowUpTurn: isFollowUpTurn,
            priorTurns: priorTurns
        )
    }

    public var combinedPromptForCLI: String {
        var historyBlock = ""
        if !priorTurns.isEmpty {
            let formatted = priorTurns.map { "[\($0.role.uppercased())]\n\($0.content)" }.joined(separator: "\n\n")
            historyBlock = "\n<conversation_history>\n\(formatted)\n</conversation_history>\n"
        }
        return """
        <system_instructions>
        \(systemPrompt)
        </system_instructions>
        \(historyBlock)
        <user_task>
        \(userPrompt)
        </user_task>
        """
    }
}

public enum AIStreamEvent: Equatable, Sendable {
    case status(String)
    case partialText(String)
    case completed(String)
}

// MARK: - CLI Environment & Binary Discovery (Works reliably when launched from Finder without shell PATH)

public enum CLIRuntimeResolver {
    private static let envLock = NSLock()
    nonisolated(unsafe) private static var cachedShellEnv: [String: String]?

    public static func enrichedEnvironment() -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser.path

        var extraDirs: [String] = [
            "\(home)/.local/bin",
            "\(home)/.opencode/bin",
            "/opt/homebrew/bin",
            "/opt/homebrew/sbin",
            "/usr/local/bin",
            "\(home)/.bun/bin",
            "\(home)/.cargo/bin",
            "\(home)/.npm-global/bin",
            "\(home)/Library/pnpm",
            "\(home)/.volta/bin",
            "\(home)/.asdf/shims",
            "\(home)/.mise/shims",
            "\(home)/Library/Application Support/fnm/aliases/default/bin"
        ]

        // Discover latest NVM / FNM Node directories so `#!/usr/bin/env node` CLIs work from Finder
        let nvmDir = URL(fileURLWithPath: "\(home)/.nvm/versions/node")
        if let versions = try? FileManager.default.contentsOfDirectory(atPath: nvmDir.path) {
            for v in versions.sorted().reversed().prefix(3) {
                extraDirs.append(nvmDir.appendingPathComponent("\(v)/bin").path)
            }
        }

        let shellEnv = resolvedLoginShellEnv()
        for key in ["HTTPS_PROXY", "HTTP_PROXY", "ALL_PROXY", "NO_PROXY", "https_proxy", "http_proxy", "all_proxy", "no_proxy", "CODEX_HOME"] {
            if env[key] == nil, let val = shellEnv[key], !val.isEmpty {
                env[key] = val
            }
        }

        var pathParts: [String] = []
        var seen: Set<String> = []
        func appendPathList(_ list: String?) {
            guard let list else { return }
            for item in list.split(separator: ":").map(String.init) where !item.isEmpty {
                if seen.insert(item).inserted {
                    pathParts.append(item)
                }
            }
        }

        for dir in extraDirs where seen.insert(dir).inserted {
            pathParts.append(dir)
        }
        appendPathList(shellEnv["PATH"])
        appendPathList(env["PATH"])
        for fallback in ["/usr/bin", "/bin", "/usr/sbin", "/sbin"] where seen.insert(fallback).inserted {
            pathParts.append(fallback)
        }

        env["PATH"] = pathParts.joined(separator: ":")
        if env["HOME"] == nil {
            env["HOME"] = home
        }
        env["NO_COLOR"] = "1"
        env["TERM"] = "dumb"
        return env
    }

    private static func resolvedLoginShellEnv() -> [String: String] {
        envLock.lock()
        if let cached = cachedShellEnv {
            envLock.unlock()
            return cached
        }
        envLock.unlock()

        var parsed: [String: String] = [:]
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/zsh")
        proc.arguments = ["-lc", "/usr/bin/env"]
        let outPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = FileHandle.nullDevice
        proc.standardInput = FileHandle.nullDevice

        let done = DispatchSemaphore(value: 0)
        proc.terminationHandler = { _ in done.signal() }
        if (try? proc.run()) != nil {
            if done.wait(timeout: .now() + 1.2) == .timedOut {
                proc.terminate()
            } else if let data = try? outPipe.fileHandleForReading.readToEnd(),
                      let text = String(data: data, encoding: .utf8) {
                for line in text.split(separator: "\n") {
                    guard let eq = line.firstIndex(of: "=") else { continue }
                    let k = String(line[..<eq])
                    let v = String(line[line.index(after: eq)...])
                    parsed[k] = v
                }
            }
        }

        envLock.lock()
        cachedShellEnv = parsed
        envLock.unlock()
        return parsed
    }

    public static func resolveBinaryInSearchPaths(_ binaryName: String, searchDirs: [String]? = nil) -> String? {
        let dirs = searchDirs ?? (enrichedEnvironment()["PATH"] ?? "").split(separator: ":").map(String.init)
        for dir in dirs {
            let candidate = URL(fileURLWithPath: dir).appendingPathComponent(binaryName).path
            if FileManager.default.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
        return nil
    }

    /// Fast (<1ms, zero-subprocess) local scan of known ACP & JSON-RPC developer agents installed on macOS.
    public static func discoverLocalAgents(extraSearchDirectories: [String] = []) -> [AIDiscoveredLocalAgent] {
        var searchDirs = extraSearchDirectories
        let envDirs = (enrichedEnvironment()["PATH"] ?? "").split(separator: ":").map(String.init)
        searchDirs.append(contentsOf: envDirs)

        struct Spec {
            let id: String
            let name: String
            let badge: String
            let kind: AICLIProviderKind
            let binaries: [String]
            let args: String
        }

        let catalog: [Spec] = [
            Spec(id: "codex", name: "OpenAI Codex", badge: "JSON-RPC", kind: .codex, binaries: ["codex"], args: "app-server --stdio"),
            Spec(id: "agy", name: "Antigravity (agy)", badge: "ACP", kind: .acp, binaries: ["agy"], args: "acp"),
            Spec(id: "opencode", name: "OpenCode", badge: "ACP", kind: .acp, binaries: ["opencode"], args: "acp"),
            Spec(id: "codex-acp", name: "Codex ACP Adapter", badge: "ACP", kind: .acp, binaries: ["codex-acp"], args: ""),
            Spec(id: "claude-acp", name: "Claude Agent ACP", badge: "ACP", kind: .acp, binaries: ["claude-agent-acp", "claude-code-acp"], args: ""),
            Spec(id: "claude", name: "Claude Code CLI", badge: "CLI", kind: .claude, binaries: ["claude"], args: "-p"),
            Spec(id: "gemini", name: "Gemini CLI", badge: "ACP", kind: .acp, binaries: ["gemini"], args: "--experimental-acp"),
            Spec(id: "goose", name: "Goose", badge: "ACP", kind: .acp, binaries: ["goose"], args: "acp")
        ]

        var discovered: [AIDiscoveredLocalAgent] = []
        discovered.reserveCapacity(catalog.count)

        for spec in catalog {
            var foundPath: String? = nil
            var matchedBin = spec.binaries[0]
            for bin in spec.binaries {
                if let path = resolveBinaryInSearchPaths(bin, searchDirs: searchDirs) {
                    foundPath = path
                    matchedBin = bin
                    break
                }
            }
            discovered.append(AIDiscoveredLocalAgent(
                id: spec.id,
                displayName: spec.name,
                protocolBadge: spec.badge,
                cliKind: spec.kind,
                binaryCandidates: [matchedBin] + spec.binaries.filter { $0 != matchedBin },
                defaultArgs: spec.args,
                isInstalled: foundPath != nil,
                resolvedExecutablePath: foundPath
            ))
        }

        // Installed agents sorted first, preserving catalog priority order
        let installed = discovered.filter(\.isInstalled)
        let uninstalled = discovered.filter { !$0.isInstalled }
        return installed + uninstalled
    }

    public static func resolveExecutablePath(kind: AICLIProviderKind, customPath: String = "") -> String? {
        let trimmedCustom = customPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedCustom.isEmpty {
            let expanded = (trimmedCustom as NSString).expandingTildeInPath
            return FileManager.default.isExecutableFile(atPath: expanded) ? expanded : nil
        }

        guard let bin = kind.binaryName else { return nil }
        let env = enrichedEnvironment()
        let searchPaths = (env["PATH"] ?? "").split(separator: ":").map(String.init)
        for dir in searchPaths {
            let candidate = URL(fileURLWithPath: dir).appendingPathComponent(bin).path
            if FileManager.default.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
        return nil
    }

    public static func probeCLIStatus(kind: AICLIProviderKind, customPath: String = "") -> CLIDetectionStatus {
        if kind == .custom {
            let ok = !customPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            return CLIDetectionStatus(isAvailable: ok, resolvedPath: ok ? customPath : nil, versionText: nil)
        }
        if kind == .acp {
            let cmd = customPath.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let firstToken = cmd.split(whereSeparator: \.isWhitespace).first.map(String.init), !firstToken.isEmpty else {
                return .notFound
            }
            if firstToken.contains("/") || firstToken.hasPrefix("~") {
                let expanded = (firstToken as NSString).expandingTildeInPath
                let ok = FileManager.default.isExecutableFile(atPath: expanded)
                return CLIDetectionStatus(isAvailable: ok, resolvedPath: ok ? expanded : nil, versionText: "ACP JSON-RPC 2.0")
            }
            let env = enrichedEnvironment()
            for dir in (env["PATH"] ?? "").split(separator: ":").map(String.init) {
                let candidate = URL(fileURLWithPath: dir).appendingPathComponent(firstToken).path
                if FileManager.default.isExecutableFile(atPath: candidate) {
                    return CLIDetectionStatus(isAvailable: true, resolvedPath: candidate, versionText: "ACP JSON-RPC 2.0")
                }
            }
            return .notFound
        }
        guard let execPath = resolveExecutablePath(kind: kind, customPath: customPath) else {
            return .notFound
        }

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: execPath)
        proc.arguments = ["--version"]
        proc.environment = enrichedEnvironment()
        let outPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = outPipe
        proc.standardInput = FileHandle.nullDevice

        var versionLine: String?
        let done = DispatchSemaphore(value: 0)
        proc.terminationHandler = { _ in done.signal() }
        if (try? proc.run()) != nil {
            if done.wait(timeout: .now() + 2.0) == .timedOut {
                proc.terminate()
            } else if let data = try? outPipe.fileHandleForReading.readToEnd(),
                      let raw = String(data: data, encoding: .utf8) {
                versionLine = raw
                    .split(whereSeparator: \.isNewline)
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .first(where: { !$0.isEmpty })
            }
        }
        return CLIDetectionStatus(isAvailable: true, resolvedPath: execPath, versionText: versionLine)
    }
}

// MARK: - Protocol Event Parsers (Unit-Tested for Codex JSONL, Claude stream-json, and OpenAI SSE)

public enum AIProtocolParsers {
    public enum ParsedCLIEvent: Equatable, Sendable {
        case ignore
        case thinking
        case replaceText(String)
        case appendDelta(String)
        case error(String)
    }

    /// Parses one JSONL line emitted by `codex exec --json`.
    public static func parseCodexJSONLine(_ line: String) -> ParsedCLIEvent {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("{"),
              let data = trimmed.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return .ignore
        }

        let eventType = (obj["type"] as? String) ?? ""

        if eventType == "error" || eventType == "turn.failed" {
            if let msg = obj["message"] as? String, !msg.isEmpty {
                return .error(msg)
            }
            if let errObj = obj["error"] as? [String: Any],
               let msg = errObj["message"] as? String, !msg.isEmpty {
                return .error(msg)
            }
            return .error(L10n.tr("ai.error.cli_turn_failed"))
        }

        if let delta = obj["delta"] as? String, !delta.isEmpty,
           eventType.contains("agent_message") || eventType.contains("output_text") {
            return .appendDelta(delta)
        }

        if let item = obj["item"] as? [String: Any] {
            let itemType = (item["type"] as? String) ?? ""
            if itemType == "reasoning" {
                return .thinking
            }
            if itemType == "agent_message" || itemType == "message" {
                if let text = item["text"] as? String, !text.isEmpty {
                    return .replaceText(text)
                }
                if let contentArr = item["content"] as? [[String: Any]] {
                    let joined = contentArr.compactMap { part -> String? in
                        if let t = part["text"] as? String { return t }
                        return nil
                    }.joined()
                    if !joined.isEmpty {
                        return .replaceText(joined)
                    }
                }
            }
        }

        if let msg = obj["msg"] as? [String: Any],
           let msgType = msg["type"] as? String {
            if msgType == "agent_message_delta", let delta = msg["delta"] as? String, !delta.isEmpty {
                return .appendDelta(delta)
            }
            if msgType == "agent_message", let text = msg["message"] as? String, !text.isEmpty {
                return .replaceText(text)
            }
            if msgType == "error", let errText = msg["message"] as? String, !errText.isEmpty {
                return .error(errText)
            }
        }

        return .ignore
    }

    /// Parses one JSONL line emitted by `claude -p --output-format stream-json`.
    public static func parseClaudeJSONLine(_ line: String) -> ParsedCLIEvent {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("{"),
              let data = trimmed.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return .ignore
        }

        let type = (obj["type"] as? String) ?? ""
        if type == "result" {
            let isErr = (obj["is_error"] as? Bool) ?? false
            let resText = (obj["result"] as? String) ?? ""
            if isErr {
                return .error(resText.isEmpty ? L10n.tr("ai.error.cli_turn_failed") : resText)
            }
            return resText.isEmpty ? .ignore : .replaceText(resText)
        }

        let eventDict = (obj["event"] as? [String: Any]) ?? obj
        let eventType = (eventDict["type"] as? String) ?? type
        if eventType == "content_block_delta",
           let delta = eventDict["delta"] as? [String: Any] {
            let deltaType = (delta["type"] as? String) ?? ""
            if deltaType == "thinking_delta" {
                return .thinking
            }
            if let text = delta["text"] as? String, !text.isEmpty {
                return .appendDelta(text)
            }
        }

        if type == "assistant",
           let message = obj["message"] as? [String: Any],
           let content = message["content"] as? [[String: Any]] {
            let text = content.compactMap { block -> String? in
                guard (block["type"] as? String) == "text" else { return nil }
                return block["text"] as? String
            }.joined()
            if !text.isEmpty {
                return .replaceText(text)
            }
        }

        return .ignore
    }

    public enum ParsedSSELine: Equatable, Sendable {
        case ignore
        case done
        case thinking
        case contentDelta(String)
        case error(String)
    }

    /// Parses one SSE line (`data: ...`) from an OpenAI-compatible `/chat/completions` stream.
    public static func parseOpenAISSELine(_ line: String) -> ParsedSSELine {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("data:") else { return .ignore }
        let payload = String(trimmed.dropFirst(5)).trimmingCharacters(in: .whitespaces)
        if payload.isEmpty { return .ignore }
        if payload == "[DONE]" { return .done }

        guard let data = payload.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return .ignore
        }

        if let errObj = obj["error"] as? [String: Any],
           let msg = errObj["message"] as? String, !msg.isEmpty {
            return .error(msg)
        }

        guard let choices = obj["choices"] as? [[String: Any]],
              let first = choices.first else {
            return .ignore
        }

        let deltaOrMsg = (first["delta"] as? [String: Any]) ?? (first["message"] as? [String: Any]) ?? [:]
        if let content = deltaOrMsg["content"] as? String, !content.isEmpty {
            return .contentDelta(content)
        }
        if let contentParts = deltaOrMsg["content"] as? [[String: Any]] {
            let combined = contentParts.compactMap { $0["text"] as? String }.joined()
            if !combined.isEmpty {
                return .contentDelta(combined)
            }
        }
        if let reasoning = deltaOrMsg["reasoning_content"] as? String, !reasoning.isEmpty {
            return .thinking
        }

        return .ignore
    }

    public static func resolveOpenAIChatCompletionsURL(baseURL: String) throws -> URL {
        var raw = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else {
            throw AIRuntimeError(L10n.tr("ai.error.empty_endpoint"))
        }
        while raw.hasSuffix("/") {
            raw.removeLast()
        }
        if !raw.lowercased().hasSuffix("/chat/completions") {
            if let comps = URLComponents(string: raw),
               (comps.path.isEmpty || comps.path == "/") {
                raw += "/v1/chat/completions"
            } else {
                raw += "/chat/completions"
            }
        }
        guard let url = URL(string: raw),
              let scheme = url.scheme?.lowercased(),
              (scheme == "https" || scheme == "http"),
              url.host != nil else {
            throw AIRuntimeError(L10n.tr("ai.error.invalid_endpoint", baseURL))
        }
        return url
    }
}

// MARK: - Unified Streaming Client (`AIRuntimeClient`)

public enum AIRuntimeClient {
    public static func stream(
        request: AIRequest,
        config: AISettingsConfig,
        apiKey: String = ""
    ) -> AsyncThrowingStream<AIStreamEvent, Error> {
        switch config.backendMode {
        case .localCLI:
            switch config.cliKind {
            case .codex:
                guard let resolved = CLIRuntimeResolver.resolveExecutablePath(
                    kind: .codex,
                    customPath: config.customCLIBinaryPath
                ) else {
                    return AsyncThrowingStream { cont in
                        cont.finish(throwing: AIRuntimeError(L10n.tr("ai.error.codex_not_found")))
                    }
                }
                return AIJSONRPCDaemonPool.shared.streamTurn(
                    dialect: .codexAppServer,
                    executablePath: resolved,
                    arguments: ["app-server", "--stdio"],
                    modelOverride: config.cliModelOverride,
                    effort: config.codexEffort.resolvedCLIValue(preferFast: request.preferFastEffort),
                    request: request
                )

            case .acp:
                let cmd = config.acpCommand.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !cmd.isEmpty else {
                    return AsyncThrowingStream { cont in
                        cont.finish(throwing: AIRuntimeError(L10n.tr("ai.error.acp_cmd_empty")))
                    }
                }
                let execInvocation = cmd.contains("|") || cmd.contains(";") || cmd.contains("&&")
                    ? cmd
                    : "exec \(cmd)"
                return AIJSONRPCDaemonPool.shared.streamTurn(
                    dialect: .standardACP,
                    executablePath: "/bin/zsh",
                    arguments: ["-c", execInvocation],
                    modelOverride: config.cliModelOverride,
                    effort: "medium",
                    request: request
                )

            case .claude, .custom:
                return streamLocalCLI(request: request, config: config)
            }

        case .openAICompatibleHTTP:
            return streamOpenAICompatibleHTTP(request: request, config: config, apiKey: apiKey)
        }
    }

    // MARK: 1. Local CLI Runner (`codex`, `claude`, or Custom `stdin -> stdout` pipeline)

    private static func streamLocalCLI(
        request: AIRequest,
        config: AISettingsConfig
    ) -> AsyncThrowingStream<AIStreamEvent, Error> {
        AsyncThrowingStream { continuation in
            let tempSandboxDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("maki-ai-cli-\(UUID().uuidString)", isDirectory: true)
            let lastMessageFile = tempSandboxDir.appendingPathComponent("last-message.txt")

            let executableURL: URL
            let arguments: [String]

            switch config.cliKind {
            case .codex:
                guard let resolved = CLIRuntimeResolver.resolveExecutablePath(
                    kind: .codex,
                    customPath: config.customCLIBinaryPath
                ) else {
                    continuation.finish(throwing: AIRuntimeError(L10n.tr("ai.error.codex_not_found")))
                    return
                }
                executableURL = URL(fileURLWithPath: resolved)
                var args: [String] = [
                    "exec", "-",
                    "--json",
                    "--ephemeral",
                    "--skip-git-repo-check",
                    "-s", "read-only",
                    "-C", tempSandboxDir.path,
                    "--effort", config.codexEffort.resolvedCLIValue(preferFast: request.preferFastEffort),
                    "-o", lastMessageFile.path
                ]
                let model = config.cliModelOverride.trimmingCharacters(in: .whitespacesAndNewlines)
                if !model.isEmpty {
                    args.append(contentsOf: ["-m", model])
                }
                arguments = args

            case .claude:
                guard let resolved = CLIRuntimeResolver.resolveExecutablePath(
                    kind: .claude,
                    customPath: config.customCLIBinaryPath
                ) else {
                    continuation.finish(throwing: AIRuntimeError(L10n.tr("ai.error.claude_not_found")))
                    return
                }
                executableURL = URL(fileURLWithPath: resolved)
                var args: [String] = [
                    "-p",
                    "--output-format", "stream-json",
                    "--verbose",
                    "--no-session-persistence",
                    "--tools", ""
                ]
                let model = config.cliModelOverride.trimmingCharacters(in: .whitespacesAndNewlines)
                if !model.isEmpty {
                    args.append(contentsOf: ["--model", model])
                }
                arguments = args

            case .acp:
                continuation.finish(throwing: AIRuntimeError(L10n.tr("ai.error.acp_cmd_empty")))
                return

            case .custom:
                let cmd = config.customCLICommand.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !cmd.isEmpty else {
                    continuation.finish(throwing: AIRuntimeError(L10n.tr("ai.error.custom_cli_empty")))
                    return
                }
                executableURL = URL(fileURLWithPath: "/bin/zsh")
                arguments = ["-c", cmd]
            }

            do {
                try FileManager.default.createDirectory(at: tempSandboxDir, withIntermediateDirectories: true)
            } catch {
                continuation.finish(throwing: AIRuntimeError(error.localizedDescription))
                return
            }

            let process = Process()
            process.executableURL = executableURL
            process.arguments = arguments
            process.currentDirectoryURL = tempSandboxDir
            process.environment = CLIRuntimeResolver.enrichedEnvironment()

            let inPipe = Pipe()
            let outPipe = Pipe()
            let errPipe = Pipe()
            process.standardInput = inPipe
            process.standardOutput = outPipe
            process.standardError = errPipe

            let box = CLIStreamStateBox(kind: config.cliKind)
            continuation.yield(.status(L10n.tr("ai.status.connecting_cli", config.activeProviderSummary)))

            outPipe.fileHandleForReading.readabilityHandler = { handle in
                let chunk = handle.availableData
                if chunk.isEmpty {
                    box.markStdoutEOF()
                    return
                }
                let actions = box.consumeStdoutChunk(chunk)
                for act in actions {
                    switch act {
                    case .thinking:
                        continuation.yield(.status(L10n.tr("ai.status.thinking")))
                    case .partial(let text):
                        continuation.yield(.partialText(text))
                    case .error(let msg):
                        box.recordExplicitError(msg)
                    }
                }
            }

            errPipe.fileHandleForReading.readabilityHandler = { handle in
                let chunk = handle.availableData
                if chunk.isEmpty {
                    box.markStderrEOF()
                    return
                }
                box.appendStderr(chunk)
            }

            let timeoutTimer = DispatchSource.makeTimerSource(queue: .global(qos: .utility))
            timeoutTimer.schedule(deadline: .now() + max(15, request.timeoutSeconds))
            timeoutTimer.setEventHandler {
                box.markTimedOut()
                terminateProcessSafely(process)
            }
            timeoutTimer.resume()

            process.terminationHandler = { proc in
                timeoutTimer.cancel()
                _ = box.waitForPipesEOF(timeoutSeconds: 0.25)
                outPipe.fileHandleForReading.readabilityHandler = nil
                errPipe.fileHandleForReading.readabilityHandler = nil
                try? outPipe.fileHandleForReading.close()
                try? errPipe.fileHandleForReading.close()

                // Flush any trailing partial line in stdout buffer
                for act in box.flushRemainingStdout() {
                    if case .error(let msg) = act {
                        box.recordExplicitError(msg)
                    }
                }

                let lastFileText = (try? String(contentsOf: lastMessageFile, encoding: .utf8))?
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                try? FileManager.default.removeItem(at: tempSandboxDir)

                if box.isCancelled {
                    continuation.finish(throwing: CancellationError())
                    return
                }
                if box.isTimedOut {
                    continuation.finish(throwing: AIRuntimeError(L10n.tr("ai.error.timed_out")))
                    return
                }
                if let explicitErr = box.explicitError, !explicitErr.isEmpty, proc.terminationStatus != 0 {
                    continuation.finish(throwing: AIRuntimeError(explicitErr))
                    return
                }

                let finalText: String = {
                    if let lastFileText, !lastFileText.isEmpty {
                        return lastFileText
                    }
                    return box.currentText.trimmingCharacters(in: .whitespacesAndNewlines)
                }()

                if proc.terminationStatus != 0 && finalText.isEmpty {
                    let errMsg = box.explicitError
                        ?? box.cleanedStderrSummary()
                        ?? L10n.tr("ai.error.cli_exit_code", Int(proc.terminationStatus))
                    continuation.finish(throwing: AIRuntimeError(errMsg))
                    return
                }

                if let explicitErr = box.explicitError, finalText.isEmpty {
                    continuation.finish(throwing: AIRuntimeError(explicitErr))
                    return
                }

                guard !finalText.isEmpty else {
                    let errMsg = box.cleanedStderrSummary() ?? L10n.tr("ai.error.empty_response")
                    continuation.finish(throwing: AIRuntimeError(errMsg))
                    return
                }

                continuation.yield(.partialText(finalText))
                continuation.yield(.completed(finalText))
                continuation.finish()
            }

            continuation.onTermination = { @Sendable reason in
                if case .cancelled = reason {
                    box.markCancelled()
                    timeoutTimer.cancel()
                    terminateProcessSafely(process)
                    try? FileManager.default.removeItem(at: tempSandboxDir)
                }
            }

            do {
                try process.run()
            } catch {
                timeoutTimer.cancel()
                outPipe.fileHandleForReading.readabilityHandler = nil
                errPipe.fileHandleForReading.readabilityHandler = nil
                try? FileManager.default.removeItem(at: tempSandboxDir)
                continuation.finish(throwing: AIRuntimeError(error.localizedDescription))
                return
            }

            let promptData = Data(request.combinedPromptForCLI.utf8)
            DispatchQueue.global(qos: .userInitiated).async {
                try? inPipe.fileHandleForWriting.write(contentsOf: promptData)
                try? inPipe.fileHandleForWriting.close()
            }
        }
    }

    private static func terminateProcessSafely(_ process: Process) {
        guard process.isRunning else { return }
        let pid = process.processIdentifier
        process.terminate()
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.5) {
            if process.isRunning && pid > 0 {
                kill(pid, SIGKILL)
            }
        }
    }

    // MARK: 2. OpenAI-Compatible HTTP SSE Runner

    private static func streamOpenAICompatibleHTTP(
        request: AIRequest,
        config: AISettingsConfig,
        apiKey: String
    ) -> AsyncThrowingStream<AIStreamEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let endpointURL = try AIProtocolParsers.resolveOpenAIChatCompletionsURL(baseURL: config.httpBaseURL)
                    let model = config.httpModel.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !model.isEmpty else {
                        throw AIRuntimeError(L10n.tr("ai.error.empty_model"))
                    }

                    let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
                    let isLoopback = ["127.0.0.1", "localhost", "::1"].contains(endpointURL.host?.lowercased() ?? "")
                    if trimmedKey.isEmpty && !config.httpPreset.allowsEmptyAPIKey && !isLoopback {
                        throw AIRuntimeError(L10n.tr("ai.error.missing_api_key"))
                    }

                    var urlReq = URLRequest(url: endpointURL)
                    urlReq.httpMethod = "POST"
                    urlReq.timeoutInterval = max(15, request.timeoutSeconds)
                    urlReq.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    urlReq.setValue("text/event-stream, application/json", forHTTPHeaderField: "Accept")
                    if !trimmedKey.isEmpty {
                        urlReq.setValue("Bearer \(trimmedKey)", forHTTPHeaderField: "Authorization")
                    }

                    var messagesPayload: [[String: String]] = [
                        ["role": "system", "content": request.systemPrompt]
                    ]
                    for msg in request.priorTurns {
                        messagesPayload.append(["role": msg.role, "content": msg.content])
                    }
                    messagesPayload.append(["role": "user", "content": request.userPrompt])

                    let body: [String: Any] = [
                        "model": model,
                        "stream": true,
                        "temperature": config.httpTemperature,
                        "messages": messagesPayload
                    ]
                    urlReq.httpBody = try JSONSerialization.data(withJSONObject: body)

                    continuation.yield(.status(L10n.tr("ai.status.connecting_api", model)))
                    let (bytes, response) = try await URLSession.shared.bytes(for: urlReq)
                    try Task.checkCancellation()

                    guard let httpResp = response as? HTTPURLResponse else {
                        throw AIRuntimeError(L10n.tr("ai.error.invalid_http_response"))
                    }

                    if !(200...299).contains(httpResp.statusCode) {
                        var errData = Data()
                        for try await b in bytes {
                            errData.append(b)
                            if errData.count >= 8192 { break }
                        }
                        let detail = extractHTTPErrorDetail(from: errData)
                            ?? HTTPURLResponse.localizedString(forStatusCode: httpResp.statusCode)
                        throw AIRuntimeError("HTTP \(httpResp.statusCode): \(detail)")
                    }

                    let contentType = (httpResp.value(forHTTPHeaderField: "Content-Type") ?? "").lowercased()
                    if contentType.contains("application/json") && !contentType.contains("event-stream") {
                        var fullData = Data()
                        for try await b in bytes {
                            fullData.append(b)
                        }
                        let text = try extractNonStreamingJSONContent(from: fullData)
                        continuation.yield(.partialText(text))
                        continuation.yield(.completed(text))
                        continuation.finish()
                        return
                    }

                    var accumulated = ""
                    var emittedThinking = false
                    for try await line in bytes.lines {
                        try Task.checkCancellation()
                        switch AIProtocolParsers.parseOpenAISSELine(line) {
                        case .ignore:
                            continue
                        case .thinking:
                            if !emittedThinking && accumulated.isEmpty {
                                emittedThinking = true
                                continuation.yield(.status(L10n.tr("ai.status.thinking")))
                            }
                        case .contentDelta(let delta):
                            accumulated += delta
                            continuation.yield(.partialText(accumulated))
                        case .error(let msg):
                            throw AIRuntimeError(msg)
                        case .done:
                            break
                        }
                    }

                    let finalText = accumulated.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !finalText.isEmpty else {
                        throw AIRuntimeError(L10n.tr("ai.error.empty_response"))
                    }
                    continuation.yield(.completed(finalText))
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish(throwing: CancellationError())
                } catch {
                    continuation.finish(throwing: error)
                }
            }

            continuation.onTermination = { @Sendable reason in
                if case .cancelled = reason {
                    task.cancel()
                }
            }
        }
    }

    private static func extractHTTPErrorDetail(from data: Data) -> String? {
        if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let errObj = obj["error"] as? [String: Any],
               let msg = errObj["message"] as? String, !msg.isEmpty {
                return msg
            }
            if let msg = obj["message"] as? String, !msg.isEmpty {
                return msg
            }
        }
        if let raw = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !raw.isEmpty {
            return String(raw.prefix(280))
        }
        return nil
    }

    private static func extractNonStreamingJSONContent(from data: Data) throws -> String {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AIRuntimeError(L10n.tr("ai.error.invalid_http_response"))
        }
        if let errObj = obj["error"] as? [String: Any],
           let msg = errObj["message"] as? String, !msg.isEmpty {
            throw AIRuntimeError(msg)
        }
        if let choices = obj["choices"] as? [[String: Any]],
           let first = choices.first,
           let msg = first["message"] as? [String: Any],
           let content = msg["content"] as? String {
            let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        throw AIRuntimeError(L10n.tr("ai.error.empty_response"))
    }
}

// MARK: - Thread-Safe Line Buffer & State Box for CLI Subprocess Streaming

private final class CLIStreamStateBox: @unchecked Sendable {
    enum Action {
        case thinking
        case partial(String)
        case error(String)
    }

    private let kind: AICLIProviderKind
    private let lock = NSLock()
    private var stdoutBuffer = Data()
    private var stderrBuffer = Data()
    private var textAccumulator = ""
    private var explicitErr: String?
    private var cancelled = false
    private var timedOut = false
    private var stdoutDone = false
    private var stderrDone = false
    private let eofSem = DispatchSemaphore(value: 0)

    init(kind: AICLIProviderKind) {
        self.kind = kind
    }

    var currentText: String {
        lock.lock()
        defer { lock.unlock() }
        return textAccumulator
    }

    var explicitError: String? {
        lock.lock()
        defer { lock.unlock() }
        return explicitErr
    }

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    var isTimedOut: Bool {
        lock.lock()
        defer { lock.unlock() }
        return timedOut
    }

    func markCancelled() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }

    func markTimedOut() {
        lock.lock()
        timedOut = true
        lock.unlock()
    }

    func recordExplicitError(_ msg: String) {
        lock.lock()
        if explicitErr == nil {
            explicitErr = msg
        }
        lock.unlock()
    }

    func markStdoutEOF() {
        lock.lock()
        let becameAllDone = !stdoutDone && stderrDone
        stdoutDone = true
        lock.unlock()
        if becameAllDone { eofSem.signal() }
    }

    func markStderrEOF() {
        lock.lock()
        let becameAllDone = stdoutDone && !stderrDone
        stderrDone = true
        lock.unlock()
        if becameAllDone { eofSem.signal() }
    }

    func waitForPipesEOF(timeoutSeconds: TimeInterval) -> DispatchTimeoutResult {
        lock.lock()
        let already = stdoutDone && stderrDone
        lock.unlock()
        if already { return .success }
        return eofSem.wait(timeout: .now() + timeoutSeconds)
    }

    func appendStderr(_ chunk: Data) {
        lock.lock()
        if stderrBuffer.count < 16384 {
            stderrBuffer.append(chunk)
        }
        lock.unlock()
    }

    func cleanedStderrSummary() -> String? {
        lock.lock()
        let raw = String(data: stderrBuffer, encoding: .utf8) ?? ""
        lock.unlock()
        let lines = raw
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !lines.isEmpty else { return nil }
        return lines.suffix(4).joined(separator: "\n")
    }

    func consumeStdoutChunk(_ chunk: Data) -> [Action] {
        lock.lock()
        defer { lock.unlock() }

        if kind == .custom {
            stdoutBuffer.append(chunk)
            if let str = String(data: stdoutBuffer, encoding: .utf8) {
                textAccumulator = str
                return [.partial(str)]
            }
            return []
        }

        stdoutBuffer.append(chunk)
        var actions: [Action] = []
        while let nlIndex = stdoutBuffer.firstIndex(of: 0x0A) {
            let lineData = stdoutBuffer.subdata(in: 0..<nlIndex)
            stdoutBuffer.removeSubrange(0...nlIndex)
            if let line = String(data: lineData, encoding: .utf8) {
                if let act = processStructuredLineLocked(line) {
                    actions.append(act)
                }
            }
        }
        return actions
    }

    func flushRemainingStdout() -> [Action] {
        lock.lock()
        defer { lock.unlock() }
        guard !stdoutBuffer.isEmpty else { return [] }
        let remaining = stdoutBuffer
        stdoutBuffer.removeAll()
        guard let str = String(data: remaining, encoding: .utf8) else { return [] }
        if kind == .custom {
            textAccumulator = str
            return [.partial(str)]
        }
        var actions: [Action] = []
        for line in str.split(whereSeparator: \.isNewline) {
            if let act = processStructuredLineLocked(String(line)) {
                actions.append(act)
            }
        }
        return actions
    }

    private func processStructuredLineLocked(_ line: String) -> Action? {
        let parsed: AIProtocolParsers.ParsedCLIEvent
        switch kind {
        case .codex:
            parsed = AIProtocolParsers.parseCodexJSONLine(line)
        case .claude:
            parsed = AIProtocolParsers.parseClaudeJSONLine(line)
        case .acp, .custom:
            return nil
        }

        switch parsed {
        case .ignore:
            return nil
        case .thinking:
            return textAccumulator.isEmpty ? .thinking : nil
        case .replaceText(let full):
            textAccumulator = full
            return .partial(full)
        case .appendDelta(let delta):
            textAccumulator += delta
            return .partial(textAccumulator)
        case .error(let msg):
            return .error(msg)
        }
    }
}
