import Darwin
import Foundation

// MARK: - Persistent JSON-RPC 2.0 over stdio Engine for Standard ACP & Codex App-Server

public enum AIJSONRPCDialect: String, Equatable, Sendable {
    /// OpenAI Codex CLI built-in persistent JSON-RPC server (`codex app-server --stdio`)
    case codexAppServer
    /// Standard Agent Client Protocol (`initialize` -> `session/new` -> `session/prompt` / `session/update` / `session/cancel`)
    case standardACP
}

/// Manages warm, persistent JSON-RPC 2.0 stdio daemon processes so AI turns have 0ms cold-start overhead,
/// character-level delta streaming, non-destructive turn cancellation, and stateful multi-turn session reuse.
public final class AIJSONRPCDaemonPool: @unchecked Sendable {
    public static let shared = AIJSONRPCDaemonPool()

    private let lock = NSLock()
    private var activeClient: AIJSONRPCStdioClient?
    private var activeSignature: String = ""

    private init() {}

    public func streamTurn(
        dialect: AIJSONRPCDialect,
        executablePath: String,
        arguments: [String],
        modelOverride: String,
        effort: String,
        request: AIRequest
    ) -> AsyncThrowingStream<AIStreamEvent, Error> {
        let sig = "\(dialect.rawValue)|\(executablePath)|\(arguments.joined(separator: "\u{1F}"))|\(modelOverride)"
        let client = obtainClient(signature: sig, dialect: dialect, executablePath: executablePath, arguments: arguments)
        return client.streamTurn(request: request, modelOverride: modelOverride, effort: effort)
    }

    public func resetAllSessions() {
        lock.lock()
        let old = activeClient
        activeClient = nil
        activeSignature = ""
        lock.unlock()
        old?.shutdown()
    }

    private func obtainClient(
        signature: String,
        dialect: AIJSONRPCDialect,
        executablePath: String,
        arguments: [String]
    ) -> AIJSONRPCStdioClient {
        lock.lock()
        defer { lock.unlock() }

        if let existing = activeClient, activeSignature == signature, existing.isAlive {
            return existing
        }
        activeClient?.shutdown()
        let fresh = AIJSONRPCStdioClient(
            dialect: dialect,
            executablePath: executablePath,
            arguments: arguments
        )
        activeClient = fresh
        activeSignature = signature
        return fresh
    }
}

// MARK: - Stateful JSON-RPC 2.0 Stdio Client

public final class AIJSONRPCStdioClient: @unchecked Sendable {
    public static let fallbackClientVersion = "0.0.0-dev"

    /// Resolves the app version reported in JSON-RPC `initialize` handshakes from the `.app` bundle's
    /// `CFBundleShortVersionString`, falling back to `fallbackClientVersion` in non-bundled dev/test runs.
    public static var currentClientVersion: String {
        guard Bundle.main.bundleURL.pathExtension == "app" else {
            return fallbackClientVersion
        }
        return resolveClientVersion(from: Bundle.main.infoDictionary)
    }

    public static func resolveClientVersion(from infoDictionary: [String: Any]?) -> String {
        guard let raw = infoDictionary?["CFBundleShortVersionString"] as? String else {
            return fallbackClientVersion
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? fallbackClientVersion : trimmed
    }

    private struct ActiveTurnHandler {
        let dialect: AIJSONRPCDialect
        let promptRequestID: Int?
        var sessionOrThreadID: String
        var codexTurnID: String?
        var accumulatedText: String = ""
        var emittedThinking: Bool = false
        let onEvent: (AIStreamEvent) -> Void
        let onFinish: (Result<String, Error>) -> Void
    }

    public let dialect: AIJSONRPCDialect
    public let executablePath: String
    public let arguments: [String]

    private let lock = NSLock()
    private var process: Process?
    private var stdinHandle: FileHandle?
    private var stdoutHandle: FileHandle?
    private var stderrHandle: FileHandle?
    private var tempWorkspaceDir: URL?

    private var stdoutBuffer = Data()
    private var stderrBuffer = Data()
    private var nextRPCID: Int = 1
    private var isInitialized = false
    private var isShuttingDown = false

    private var pendingRPCResponses: [Int: (Result<[String: Any], Error>) -> Void] = [:]
    private var activeTurn: ActiveTurnHandler?
    private var requestOwner: UUID?
    /// Maps Maki Duo UI `conversationID` -> underlying ACP `sessionId` or Codex `threadId`
    private var remoteSessionMap: [String: String] = [:]

    public init(dialect: AIJSONRPCDialect, executablePath: String, arguments: [String]) {
        self.dialect = dialect
        self.executablePath = executablePath
        self.arguments = arguments
    }

    deinit {
        shutdown()
    }

    public var isAlive: Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !isShuttingDown, let proc = process else {
            return !isShuttingDown && process == nil // Not yet launched counts as usable
        }
        return proc.isRunning
    }

    public func shutdown() {
        lock.lock()
        isShuttingDown = true
        let proc = process
        let outH = stdoutHandle
        let errH = stderrHandle
        let inH = stdinHandle
        let tmp = tempWorkspaceDir
        let waiters = pendingRPCResponses
        let turn = activeTurn
        pendingRPCResponses.removeAll()
        activeTurn = nil
        remoteSessionMap.removeAll()
        process = nil
        stdinHandle = nil
        stdoutHandle = nil
        stderrHandle = nil
        tempWorkspaceDir = nil
        lock.unlock()

        outH?.readabilityHandler = nil
        errH?.readabilityHandler = nil
        try? inH?.close()
        try? outH?.close()
        try? errH?.close()

        for (_, resume) in waiters {
            resume(.failure(CancellationError()))
        }
        turn?.onFinish(.failure(CancellationError()))

        if let proc, proc.isRunning {
            let pid = proc.processIdentifier
            proc.terminate()
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.4) {
                if proc.isRunning && pid > 0 {
                    kill(pid, SIGKILL)
                }
            }
        }
        if let tmp {
            try? FileManager.default.removeItem(at: tmp)
        }
    }

    public func streamTurn(
        request: AIRequest,
        modelOverride: String,
        effort: String
    ) -> AsyncThrowingStream<AIStreamEvent, Error> {
        AsyncThrowingStream { continuation in
            let owner = UUID()
            let task = Task {
                let reserved = withLock {
                    guard requestOwner == nil, !isShuttingDown else { return false }
                    requestOwner = owner
                    return true
                }
                guard reserved else {
                    continuation.finish(throwing: AIRuntimeError(L10n.tr("ai.error.agent_busy")))
                    return
                }
                let outcome: Result<Void, Error>
                do {
                    try await ensureStartedAndInitialized(onStatus: { msg in
                        continuation.yield(.status(msg))
                    })
                    try Task.checkCancellation()

                    switch dialect {
                    case .codexAppServer:
                        try await executeCodexAppServerTurn(
                            request: request,
                            owner: owner,
                            modelOverride: modelOverride,
                            effort: effort,
                            continuation: continuation
                        )
                    case .standardACP:
                        try await executeStandardACPTurn(
                            request: request,
                            owner: owner,
                            continuation: continuation
                        )
                    }
                    outcome = .success(())
                } catch {
                    outcome = .failure(error)
                }
                withLock { requestOwner = nil }
                switch outcome {
                case .success: continuation.finish()
                case .failure(let error): continuation.finish(throwing: error)
                }
            }

            continuation.onTermination = { @Sendable [weak self] reason in
                if case .cancelled = reason {
                    task.cancel()
                    self?.cancelActiveTurnSoftly(owner: owner)
                }
            }
        }
    }

    private func withLock<T>(_ body: () throws -> T) rethrows -> T {
        lock.lock()
        defer { lock.unlock() }
        return try body()
    }

    // MARK: - Subprocess Launch & Handshake

    private func ensureStartedAndInitialized(onStatus: (String) -> Void) async throws {
        let needsInit: Bool = try withLock {
            if isInitialized, let proc = process, proc.isRunning {
                return false
            }
            // Clean up dead process state if needed before spawning fresh
            isInitialized = false
            remoteSessionMap.removeAll()
            try spawnProcessLocked()
            return true
        }

        guard needsInit else { return }

        let label = (dialect == .standardACP) ? "ACP" : "Codex Server"
        onStatus(L10n.tr("ai.status.connecting_cli", label))
        let clientVersion = Self.currentClientVersion

        switch dialect {
        case .codexAppServer:
            _ = try await sendRPCRequest(
                method: "initialize",
                params: [
                    "clientInfo": [
                        "name": "MakiDuo",
                        "title": "Maki Duo",
                        "version": clientVersion
                    ]
                ],
                timeoutSeconds: 15
            )
            try sendRPCNotification(method: "initialized", params: nil)

        case .standardACP:
            _ = try await sendRPCRequest(
                method: "initialize",
                params: [
                    "protocolVersion": 1,
                    "clientCapabilities": [:] as [String: Any],
                    "clientInfo": [
                        "name": "MakiDuo",
                        "version": clientVersion
                    ]
                ],
                timeoutSeconds: 20
            )
        }

        withLock {
            isInitialized = true
        }
    }

    private func spawnProcessLocked() throws {
        let sandboxDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("maki-jsonrpc-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: sandboxDir, withIntermediateDirectories: true)

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: executablePath)
        proc.arguments = arguments
        proc.currentDirectoryURL = sandboxDir
        proc.environment = CLIRuntimeResolver.enrichedEnvironment()

        let inPipe = Pipe()
        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardInput = inPipe
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        stdoutBuffer.removeAll()
        stderrBuffer.removeAll()

        outPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            guard !chunk.isEmpty else { return }
            self?.consumeStdoutData(chunk)
        }

        errPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            guard !chunk.isEmpty else { return }
            self?.appendStderrData(chunk)
        }

        proc.terminationHandler = { [weak self] terminatedProc in
            self?.handleProcessTerminated(exitCode: terminatedProc.terminationStatus)
        }

        try proc.run()

        self.process = proc
        self.stdinHandle = inPipe.fileHandleForWriting
        self.stdoutHandle = outPipe.fileHandleForReading
        self.stderrHandle = errPipe.fileHandleForReading
        self.tempWorkspaceDir = sandboxDir
    }

    // MARK: - Codex App-Server Turn (`thread/start` + `turn/start` + `item/agentMessage/delta`)

    private func executeCodexAppServerTurn(
        request: AIRequest,
        owner: UUID,
        modelOverride: String,
        effort: String,
        continuation: AsyncThrowingStream<AIStreamEvent, Error>.Continuation
    ) async throws {
        let convKey = request.conversationID ?? UUID().uuidString
        let existingThreadID: String? = withLock {
            request.isFollowUpTurn ? remoteSessionMap[convKey] : nil
        }

        let threadID: String
        if let existingThreadID {
            threadID = existingThreadID
        } else {
            let cwdPath = currentSandboxPath()
            var startParams: [String: Any] = [
                "cwd": cwdPath,
                "ephemeral": true,
                "sandbox": "read-only",
                "approvalPolicy": "never",
                "developerInstructions": request.systemPrompt
            ]
            let trimmedModel = modelOverride.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedModel.isEmpty {
                startParams["model"] = trimmedModel
            }
            let resp = try await sendRPCRequest(
                method: "thread/start",
                params: startParams,
                timeoutSeconds: 20
            )
            guard let threadObj = resp["thread"] as? [String: Any],
                  let tid = threadObj["id"] as? String, !tid.isEmpty else {
                throw AIRuntimeError(L10n.tr("ai.error.invalid_rpc_response"))
            }
            withLock {
                remoteSessionMap[convKey] = tid
            }
            threadID = tid
        }

        try Task.checkCancellation()

        // Register turn stream listener BEFORE firing `turn/start` so fast deltas are never missed
        let finalOutput: String = try await withCheckedThrowingContinuation { turnCont in
            let resumedBox = AtomicOnceFlag()
            let finishOnce: (Result<String, Error>) -> Void = { result in
                guard resumedBox.tryFire() else { return }
                switch result {
                case .success(let text):
                    turnCont.resume(returning: text)
                case .failure(let err):
                    turnCont.resume(throwing: err)
                }
            }

            lock.lock()
            guard !Task.isCancelled, !isShuttingDown else {
                lock.unlock()
                finishOnce(.failure(CancellationError()))
                return
            }
            activeTurn = ActiveTurnHandler(
                dialect: .codexAppServer,
                promptRequestID: nil,
                sessionOrThreadID: threadID,
                codexTurnID: nil,
                onEvent: { ev in continuation.yield(ev) },
                onFinish: finishOnce
            )
            lock.unlock()

            var turnParams: [String: Any] = [
                "threadId": threadID,
                "effort": effort,
                "approvalPolicy": "never",
                "sandboxPolicy": [
                    "type": "readOnly",
                    "networkAccess": false
                ] as [String: Any],
                "input": [
                    [
                        "type": "text",
                        "text": request.userPrompt
                    ]
                ]
            ]
            let trimmedModel = modelOverride.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedModel.isEmpty {
                turnParams["model"] = trimmedModel
            }

            Task {
                do {
                    let startResp = try await self.sendRPCRequest(
                        method: "turn/start",
                        params: turnParams,
                        timeoutSeconds: request.timeoutSeconds,
                        onResponse: { response in
                            guard let turn = response["turn"] as? [String: Any],
                                  let turnID = turn["id"] as? String else { return }
                            self.withLock {
                                if self.requestOwner == owner {
                                    self.activeTurn?.codexTurnID = turnID
                                }
                            }
                        }
                    )
                    if let turn = startResp["turn"] as? [String: Any],
                       turn["status"] as? String == "failed" {
                        let message = (turn["error"] as? [String: Any])?["message"] as? String
                            ?? L10n.tr("ai.error.cli_turn_failed")
                        self.clearActiveTurnAndFinish(owner: owner, .failure(AIRuntimeError(message)))
                    }
                } catch {
                    self.clearActiveTurnAndFinish(owner: owner, .failure(error))
                }
            }
        }

        let trimmed = finalOutput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw AIRuntimeError(L10n.tr("ai.error.empty_response"))
        }
        continuation.yield(.partialText(trimmed))
        continuation.yield(.completed(trimmed))
    }

    // MARK: - Standard ACP Turn (`session/new` + `session/prompt` + `session/update`)

    private func executeStandardACPTurn(
        request: AIRequest,
        owner: UUID,
        continuation: AsyncThrowingStream<AIStreamEvent, Error>.Continuation
    ) async throws {
        let convKey = request.conversationID ?? UUID().uuidString
        let existingSessionID: String? = withLock {
            request.isFollowUpTurn ? remoteSessionMap[convKey] : nil
        }

        let sessionID: String
        let isFirstTurnInSession: Bool
        if let existingSessionID {
            sessionID = existingSessionID
            isFirstTurnInSession = false
        } else {
            let resp = try await sendRPCRequest(
                method: "session/new",
                params: [
                    "cwd": currentSandboxPath(),
                    "mcpServers": [] as [[String: Any]]
                ],
                timeoutSeconds: 20
            )
            guard let sid = resp["sessionId"] as? String, !sid.isEmpty else {
                throw AIRuntimeError(L10n.tr("ai.error.invalid_rpc_response"))
            }
            withLock {
                remoteSessionMap[convKey] = sid
            }
            sessionID = sid
            isFirstTurnInSession = true
        }

        try Task.checkCancellation()

        let promptBlocks: [[String: Any]]
        if isFirstTurnInSession {
            promptBlocks = [
                ["type": "text", "text": request.combinedPromptForCLI]
            ]
        } else {
            promptBlocks = [
                ["type": "text", "text": request.userPrompt]
            ]
        }

        let finalOutput: String = try await withCheckedThrowingContinuation { turnCont in
            let resumedBox = AtomicOnceFlag()
            let finishOnce: (Result<String, Error>) -> Void = { result in
                guard resumedBox.tryFire() else { return }
                switch result {
                case .success(let text):
                    turnCont.resume(returning: text)
                case .failure(let err):
                    turnCont.resume(throwing: err)
                }
            }

            lock.lock()
            guard !Task.isCancelled, !isShuttingDown else {
                lock.unlock()
                finishOnce(.failure(CancellationError()))
                return
            }
            let reqID = allocateRPCIDLocked()
            activeTurn = ActiveTurnHandler(
                dialect: .standardACP,
                promptRequestID: reqID,
                sessionOrThreadID: sessionID,
                codexTurnID: nil,
                onEvent: { ev in continuation.yield(ev) },
                onFinish: finishOnce
            )
            pendingRPCResponses[reqID] = { [weak self] rpcResult in
                guard let self else { return }
                switch rpcResult {
                case .success(let resObj):
                    let stopReason = (resObj["stopReason"] as? String) ?? "end_turn"
                    if stopReason == "cancelled" {
                        self.clearActiveTurnAndFinish(owner: owner, .failure(CancellationError()))
                    } else {
                        self.lock.lock()
                        guard self.requestOwner == owner, self.activeTurn?.promptRequestID == reqID else {
                            self.lock.unlock()
                            return
                        }
                        var acc = self.activeTurn?.accumulatedText ?? ""
                        if acc.isEmpty, let directText = resObj["text"] as? String {
                            acc = directText
                        }
                        self.activeTurn = nil
                        self.lock.unlock()
                        finishOnce(.success(acc))
                    }
                case .failure(let err):
                    self.clearActiveTurnAndFinish(owner: owner, .failure(err))
                }
            }
            lock.unlock()

            do {
                try writeJSONPacket([
                    "jsonrpc": "2.0",
                    "id": reqID,
                    "method": "session/prompt",
                    "params": [
                        "sessionId": sessionID,
                        "prompt": promptBlocks
                    ]
                ])
            } catch {
                lock.lock()
                pendingRPCResponses.removeValue(forKey: reqID)
                lock.unlock()
                clearActiveTurnAndFinish(owner: owner, .failure(error))
            }
        }

        let trimmed = finalOutput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw AIRuntimeError(L10n.tr("ai.error.empty_response"))
        }
        continuation.yield(.partialText(trimmed))
        continuation.yield(.completed(trimmed))
    }

    // MARK: - Soft Turn Cancellation (`turn/interrupt` & `session/cancel`)

    private func cancelActiveTurnSoftly(owner: UUID) {
        lock.lock()
        guard requestOwner == owner else {
            lock.unlock()
            return
        }
        let turn = activeTurn
        activeTurn = nil
        if let turn {
            remoteSessionMap = remoteSessionMap.filter { $0.value != turn.sessionOrThreadID }
        }
        if let pid = turn?.promptRequestID {
            pendingRPCResponses.removeValue(forKey: pid)
        }
        lock.unlock()

        guard let turn else { return }
        switch turn.dialect {
        case .codexAppServer:
            if let turnID = turn.codexTurnID {
                lock.lock()
                let reqID = allocateRPCIDLocked()
                lock.unlock()
                try? writeJSONPacket([
                    "jsonrpc": "2.0",
                    "id": reqID,
                    "method": "turn/interrupt",
                    "params": [
                        "threadId": turn.sessionOrThreadID,
                        "turnId": turnID
                    ]
                ])
            }
        case .standardACP:
            try? sendRPCNotification(
                method: "session/cancel",
                params: ["sessionId": turn.sessionOrThreadID]
            )
        }
        turn.onFinish(.failure(CancellationError()))
    }

    private func clearActiveTurnAndFinish(owner: UUID, _ result: Result<String, Error>) {
        lock.lock()
        guard requestOwner == owner else {
            lock.unlock()
            return
        }
        let turn = activeTurn
        activeTurn = nil
        lock.unlock()
        turn?.onFinish(result)
    }

    // MARK: - JSON-RPC Wire Framing & Message Router

    private func allocateRPCIDLocked() -> Int {
        defer { nextRPCID += 1 }
        return nextRPCID
    }

    private func currentSandboxPath() -> String {
        lock.lock()
        defer { lock.unlock() }
        return tempWorkspaceDir?.path ?? FileManager.default.temporaryDirectory.path
    }

    private func sendRPCRequest(
        method: String,
        params: [String: Any],
        timeoutSeconds: TimeInterval,
        onResponse: (([String: Any]) -> Void)? = nil
    ) async throws -> [String: Any] {
        try await withCheckedThrowingContinuation { cont in
            let flag = AtomicOnceFlag()
            let complete: (Result<[String: Any], Error>) -> Void = { res in
                guard flag.tryFire() else { return }
                switch res {
                case .success(let dict):
                    onResponse?(dict)
                    cont.resume(returning: dict)
                case .failure(let err): cont.resume(throwing: err)
                }
            }

            lock.lock()
            let reqID = allocateRPCIDLocked()
            pendingRPCResponses[reqID] = complete
            lock.unlock()

            let timer = DispatchSource.makeTimerSource(queue: .global(qos: .utility))
            timer.schedule(deadline: .now() + max(10, timeoutSeconds))
            timer.setEventHandler { [weak self] in
                timer.cancel()
                self?.lock.lock()
                _ = self?.pendingRPCResponses.removeValue(forKey: reqID)
                self?.lock.unlock()
                complete(.failure(AIRuntimeError(L10n.tr("ai.error.timed_out"))))
            }
            timer.resume()

            do {
                try writeJSONPacket([
                    "jsonrpc": "2.0",
                    "id": reqID,
                    "method": method,
                    "params": params
                ])
            } catch {
                timer.cancel()
                lock.lock()
                _ = pendingRPCResponses.removeValue(forKey: reqID)
                lock.unlock()
                complete(.failure(error))
            }
        }
    }

    private func sendRPCNotification(method: String, params: [String: Any]?) throws {
        var packet: [String: Any] = [
            "jsonrpc": "2.0",
            "method": method
        ]
        if let params {
            packet["params"] = params
        }
        try writeJSONPacket(packet)
    }

    private func writeJSONPacket(_ object: [String: Any]) throws {
        let data = try JSONSerialization.data(withJSONObject: object)
        var lineData = data
        lineData.append(0x0A) // '\n'

        lock.lock()
        let handle = stdinHandle
        lock.unlock()

        guard let handle else {
            throw AIRuntimeError(L10n.tr("ai.error.cli_turn_failed"))
        }
        try handle.write(contentsOf: lineData)
    }

    private func consumeStdoutData(_ chunk: Data) {
        var lines: [String] = []
        lock.lock()
        stdoutBuffer.append(chunk)
        while let nl = stdoutBuffer.firstIndex(of: 0x0A) {
            let lineData = stdoutBuffer.subdata(in: 0..<nl)
            stdoutBuffer.removeSubrange(0...nl)
            if let str = String(data: lineData, encoding: .utf8) {
                lines.append(str)
            }
        }
        lock.unlock()

        for line in lines {
            routeIncomingJSONLine(line)
        }
    }

    private func routeIncomingJSONLine(_ rawLine: String) {
        let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("{"),
              let data = trimmed.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return
        }

        let method = obj["method"] as? String
        let rawID = obj["id"]

        // 1. Server-to-Client RPC Request (e.g. tool/permission prompt) -> strictly deny/cancel in read-only editor mode!
        if let method, let reqID = rawID, !(reqID is NSNull) {
            handleServerToClientRequest(id: reqID, method: method)
            return
        }

        // 2. Response to a Client-to-Server RPC Request
        if method == nil, let rpcID = parseIntID(rawID) {
            lock.lock()
            let callback = pendingRPCResponses.removeValue(forKey: rpcID)
            lock.unlock()

            guard let callback else { return }
            if let errObj = obj["error"] as? [String: Any] {
                let msg = (errObj["message"] as? String) ?? L10n.tr("ai.error.cli_turn_failed")
                callback(.failure(AIRuntimeError(msg)))
            } else {
                let resultDict = (obj["result"] as? [String: Any]) ?? [:]
                callback(.success(resultDict))
            }
            return
        }

        // 3. Server-to-Client Notification (Streaming deltas, reasoning status, turn completion)
        if let method {
            let params = (obj["params"] as? [String: Any]) ?? [:]
            handleServerNotification(method: method, params: params)
        }
    }

    private func parseIntID(_ raw: Any?) -> Int? {
        if let i = raw as? Int { return i }
        if let n = raw as? NSNumber { return n.intValue }
        if let s = raw as? String { return Int(s) }
        return nil
    }

    private func handleServerToClientRequest(id: Any, method: String) {
        // In ACP, `session/request_permission` expects `{"outcome": {"outcome": "cancelled"}}`.
        // In Codex App-Server, approval requests accept `{"decision": "denied"}` or JSON-RPC error.
        if method == "session/request_permission" {
            try? writeJSONPacket([
                "jsonrpc": "2.0",
                "id": id,
                "result": [
                    "outcome": ["outcome": "cancelled"]
                ]
            ])
        } else if method.lowercased().contains("approval") {
            try? writeJSONPacket([
                "jsonrpc": "2.0",
                "id": id,
                "result": [
                    "decision": "denied"
                ]
            ])
        } else {
            try? writeJSONPacket([
                "jsonrpc": "2.0",
                "id": id,
                "error": [
                    "code": -32601,
                    "message": "Read-only client does not execute external workspace mutations."
                ]
            ])
        }
    }

    private func handleServerNotification(method: String, params: [String: Any]) {
        let owner: UUID? = withLock {
            guard let turn = activeTurn else { return nil }
            switch dialect {
            case .standardACP:
                guard params["sessionId"] as? String == turn.sessionOrThreadID else { return nil }
            case .codexAppServer:
                let turnID = (params["turnId"] as? String) ?? (params["turn"] as? [String: Any])?["id"] as? String
                guard params["threadId"] as? String == turn.sessionOrThreadID, let turnID,
                      turn.codexTurnID == turnID || (turn.codexTurnID == nil && method == "turn/started") else { return nil }
                activeTurn?.codexTurnID = turnID
            }
            return requestOwner
        }
        guard let owner else { return }
        switch dialect {
        case .standardACP:
            guard method == "session/update",
                  let update = params["update"] as? [String: Any] else { return }
            let kind = (update["sessionUpdate"] as? String) ?? ""
            if kind == "agent_thought_chunk" {
                emitThinkingIfNeeded(owner: owner)
            } else if kind == "agent_message_chunk" {
                let delta: String = {
                    if let content = update["content"] as? [String: Any],
                       let t = content["text"] as? String {
                        return t
                    }
                    return (update["text"] as? String) ?? ""
                }()
                if !delta.isEmpty {
                    appendTurnDelta(delta, owner: owner)
                }
            }

        case .codexAppServer:
            if method == "item/agentMessage/delta" {
                if let delta = params["delta"] as? String, !delta.isEmpty {
                    appendTurnDelta(delta, owner: owner)
                }
            } else if method == "item/reasoning/summaryTextDelta" || method == "item/reasoning/textDelta" {
                emitThinkingIfNeeded(owner: owner)
            } else if method == "item/started" {
                if let item = params["item"] as? [String: Any],
                   (item["type"] as? String) == "reasoning" {
                    emitThinkingIfNeeded(owner: owner)
                }
            } else if method == "item/completed" {
                if let item = params["item"] as? [String: Any] {
                    let t = (item["type"] as? String) ?? ""
                    if (t == "agentMessage" || t == "agent_message"),
                       let fullText = item["text"] as? String, !fullText.isEmpty {
                        replaceTurnTextIfLonger(fullText, owner: owner)
                    }
                }
            } else if method == "error" {
                let willRetry = (params["willRetry"] as? Bool) ?? false
                if !willRetry,
                   let errObj = params["error"] as? [String: Any],
                   let msg = errObj["message"] as? String, !msg.isEmpty {
                    clearActiveTurnAndFinish(owner: owner, .failure(AIRuntimeError(msg)))
                }
            } else if method == "turn/completed" {
                guard let turnObj = params["turn"] as? [String: Any] else { return }
                let status = (turnObj["status"] as? String) ?? "completed"
                if status == "interrupted" {
                    clearActiveTurnAndFinish(owner: owner, .failure(CancellationError()))
                } else if status == "failed" {
                    let msg = ((turnObj["error"] as? [String: Any])?["message"] as? String)
                        ?? L10n.tr("ai.error.cli_turn_failed")
                    clearActiveTurnAndFinish(owner: owner, .failure(AIRuntimeError(msg)))
                } else {
                    lock.lock()
                    guard requestOwner == owner else {
                        lock.unlock()
                        return
                    }
                    let finalAcc = activeTurn?.accumulatedText ?? ""
                    let cb = activeTurn?.onFinish
                    activeTurn = nil
                    lock.unlock()
                    cb?(.success(finalAcc))
                }
            }
        }
    }

    private func emitThinkingIfNeeded(owner: UUID) {
        var eventCallback: ((AIStreamEvent) -> Void)?
        lock.lock()
        if requestOwner == owner, let turn = activeTurn, !turn.emittedThinking, turn.accumulatedText.isEmpty {
            activeTurn?.emittedThinking = true
            eventCallback = turn.onEvent
        }
        lock.unlock()
        eventCallback?(.status(L10n.tr("ai.status.thinking")))
    }

    private func appendTurnDelta(_ delta: String, owner: UUID) {
        var snapshot = ""
        var cb: ((AIStreamEvent) -> Void)?
        lock.lock()
        if requestOwner == owner, activeTurn != nil {
            activeTurn?.accumulatedText += delta
            snapshot = activeTurn?.accumulatedText ?? ""
            cb = activeTurn?.onEvent
        }
        lock.unlock()
        if !snapshot.isEmpty {
            cb?(.partialText(snapshot))
        }
    }

    private func replaceTurnTextIfLonger(_ text: String, owner: UUID) {
        var snapshot = ""
        var cb: ((AIStreamEvent) -> Void)?
        lock.lock()
        if requestOwner == owner, let cur = activeTurn?.accumulatedText, text.count > cur.count {
            activeTurn?.accumulatedText = text
            snapshot = text
            cb = activeTurn?.onEvent
        }
        lock.unlock()
        if !snapshot.isEmpty {
            cb?(.partialText(snapshot))
        }
    }

    private func appendStderrData(_ chunk: Data) {
        lock.lock()
        if stderrBuffer.count < 16384 {
            stderrBuffer.append(chunk)
        }
        lock.unlock()
    }

    private func handleProcessTerminated(exitCode: Int32) {
        lock.lock()
        let shuttingDown = isShuttingDown
        isInitialized = false
        remoteSessionMap.removeAll()
        let waiters = pendingRPCResponses
        let turn = activeTurn
        pendingRPCResponses.removeAll()
        activeTurn = nil
        let rawErr = String(data: stderrBuffer, encoding: .utf8) ?? ""
        let tmp = tempWorkspaceDir
        tempWorkspaceDir = nil
        lock.unlock()

        if let tmp {
            try? FileManager.default.removeItem(at: tmp)
        }
        guard !shuttingDown else { return }

        let summary = rawErr
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .suffix(3)
            .joined(separator: "\n")
        let err = AIRuntimeError(summary.isEmpty ? L10n.tr("ai.error.cli_exit_code", Int(exitCode)) : summary)

        for (_, resume) in waiters {
            resume(.failure(err))
        }
        turn?.onFinish(.failure(err))
    }
}

private final class AtomicOnceFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var fired = false

    func tryFire() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if fired { return false }
        fired = true
        return true
    }
}
