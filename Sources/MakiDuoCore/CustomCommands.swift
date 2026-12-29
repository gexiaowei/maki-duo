import Foundation

public enum CustomCommandKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case insertSnippet = "insert_snippet"
    case transformText = "transform_text"
    case shellCommand = "shell_command"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .insertSnippet: return L10n.tr("custom_cmd.kind.snippet")
        case .transformText: return L10n.tr("custom_cmd.kind.transform")
        case .shellCommand: return L10n.tr("custom_cmd.kind.shell")
        }
    }

    public var badgeName: String {
        switch self {
        case .insertSnippet: return L10n.tr("custom_cmd.badge.snippet")
        case .transformText: return L10n.tr("custom_cmd.badge.transform")
        case .shellCommand: return L10n.tr("custom_cmd.badge.shell")
        }
    }
}

public enum CustomCommandScope: String, CaseIterable, Codable, Identifiable, Sendable {
    case selectionOrDocument = "selection_or_document"
    case selectionOnly = "selection_only"
    case document = "document"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .selectionOrDocument: return L10n.tr("custom_cmd.scope.selection_or_doc")
        case .selectionOnly: return L10n.tr("custom_cmd.scope.selection_only")
        case .document: return L10n.tr("custom_cmd.scope.document")
        }
    }
}

public enum ShellInputMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case none = "none"
    case selectionOrDocument = "selection_or_document"
    case document = "document"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .none: return L10n.tr("custom_cmd.shell_in.none")
        case .selectionOrDocument: return L10n.tr("custom_cmd.shell_in.selection_or_doc")
        case .document: return L10n.tr("custom_cmd.shell_in.document")
        }
    }
}

public enum ShellOutputMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case replaceSelectionOrDocument = "replace_selection_or_document"
    case insertAtCursor = "insert_at_cursor"
    case showOutput = "show_output"
    case copyToClipboard = "copy_to_clipboard"
    case toastOnly = "toast_only"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .replaceSelectionOrDocument: return L10n.tr("custom_cmd.shell_out.replace")
        case .insertAtCursor: return L10n.tr("custom_cmd.shell_out.insert")
        case .showOutput: return L10n.tr("custom_cmd.shell_out.show")
        case .copyToClipboard: return L10n.tr("custom_cmd.shell_out.copy")
        case .toastOnly: return L10n.tr("custom_cmd.shell_out.toast")
        }
    }
}

public struct CustomCommand: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var subtitle: String
    public var aliases: [String]
    public var kind: CustomCommandKind
    public var isEnabled: Bool
    public var showInMenu: Bool

    // Snippet mode
    public var snippetTemplate: String

    // Text transform mode
    public var findPattern: String
    public var replaceTemplate: String
    public var useRegex: Bool
    public var transformScope: CustomCommandScope

    // Shell mode
    public var shellScript: String
    public var shellInputMode: ShellInputMode
    public var shellOutputMode: ShellOutputMode
    public var timeoutSeconds: Double

    public init(
        id: String = UUID().uuidString.lowercased(),
        name: String,
        subtitle: String = "",
        aliases: [String] = [],
        kind: CustomCommandKind,
        isEnabled: Bool = true,
        showInMenu: Bool = true,
        snippetTemplate: String = "",
        findPattern: String = "",
        replaceTemplate: String = "",
        useRegex: Bool = true,
        transformScope: CustomCommandScope = .selectionOrDocument,
        shellScript: String = "",
        shellInputMode: ShellInputMode = .selectionOrDocument,
        shellOutputMode: ShellOutputMode = .replaceSelectionOrDocument,
        timeoutSeconds: Double = 15.0
    ) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.aliases = aliases
        self.kind = kind
        self.isEnabled = isEnabled
        self.showInMenu = showInMenu
        self.snippetTemplate = snippetTemplate
        self.findPattern = findPattern
        self.replaceTemplate = replaceTemplate
        self.useRegex = useRegex
        self.transformScope = transformScope
        self.shellScript = shellScript
        self.shellInputMode = shellInputMode
        self.shellOutputMode = shellOutputMode
        self.timeoutSeconds = timeoutSeconds
    }

    public var validationError: String? {
        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return L10n.tr("custom_cmd.validation.empty_name")
        }
        switch kind {
        case .insertSnippet:
            if snippetTemplate.isEmpty {
                return L10n.tr("custom_cmd.validation.empty_snippet")
            }
        case .transformText:
            if findPattern.isEmpty {
                return L10n.tr("custom_cmd.validation.empty_pattern")
            }
            if useRegex {
                do {
                    _ = try NSRegularExpression(pattern: findPattern)
                } catch {
                    return L10n.tr("custom_cmd.validation.invalid_regex", error.localizedDescription)
                }
            }
        case .shellCommand:
            if shellScript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return L10n.tr("custom_cmd.validation.empty_shell")
            }
        }
        return nil
    }
}

public struct CustomCommandContext: Sendable {
    public let documentText: String
    public let selectedRange: NSRange
    public let fileURL: URL?
    public let baseDirectoryURL: URL
    public let documentTitle: String
    public let clipboardText: String
    public let cursorLine: Int
    public let now: Date

    public init(
        documentText: String,
        selectedRange: NSRange,
        fileURL: URL?,
        baseDirectoryURL: URL,
        documentTitle: String,
        clipboardText: String = "",
        cursorLine: Int = 1,
        now: Date = Date()
    ) {
        self.documentText = documentText
        self.selectedRange = selectedRange
        self.fileURL = fileURL
        self.baseDirectoryURL = baseDirectoryURL
        self.documentTitle = documentTitle
        self.clipboardText = clipboardText
        self.cursorLine = cursorLine
        self.now = now
    }

    public var clampedSelectedRange: NSRange {
        let len = (documentText as NSString).length
        let loc = max(0, min(selectedRange.location, len))
        let selLen = max(0, min(selectedRange.length, len - loc))
        return NSRange(location: loc, length: selLen)
    }

    public var selectedText: String {
        (documentText as NSString).substring(with: clampedSelectedRange)
    }
}

public enum CustomCommandError: LocalizedError, Equatable {
    case invalidConfiguration(String)
    case emptySelectionRequired
    case invalidRegex(String)

    public var errorDescription: String? {
        switch self {
        case .invalidConfiguration(let msg): return msg
        case .emptySelectionRequired: return L10n.tr("custom_cmd.error.empty_selection")
        case .invalidRegex(let msg): return L10n.tr("custom_cmd.error.regex_syntax", msg)
        }
    }
}

public struct TextTransformResult: Equatable, Sendable {
    public let replacement: TextReplacement
    public let matchCount: Int
    public let didChange: Bool

    public init(replacement: TextReplacement, matchCount: Int, didChange: Bool) {
        self.replacement = replacement
        self.matchCount = matchCount
        self.didChange = didChange
    }
}

public struct ShellCommandExecutionResult: Equatable, Sendable {
    public let exitCode: Int32
    public let stdout: String
    public let stderr: String
    public let timedOut: Bool

    public var succeeded: Bool {
        !timedOut && exitCode == 0
    }

    public init(exitCode: Int32, stdout: String, stderr: String, timedOut: Bool) {
        self.exitCode = exitCode
        self.stdout = stdout
        self.stderr = stderr
        self.timedOut = timedOut
    }
}

public enum CustomCommandEngine {
    public static var defaultPresetCommands: [CustomCommand] {
        [
            CustomCommand(
                id: "preset-details-fold",
                name: L10n.tr("custom_cmd.preset.details.name"),
                subtitle: L10n.tr("custom_cmd.preset.details.subtitle"),
                aliases: ["details", "fold", "collapse", "折叠"],
                kind: .insertSnippet,
                snippetTemplate: "<details>\n<summary>{{cursor}}\(L10n.tr("custom_cmd.preset.details.summary"))</summary>\n\n{{selection}}\n\n</details>"
            ),
            CustomCommand(
                id: "preset-daily-heading",
                name: L10n.tr("custom_cmd.preset.daily.name"),
                subtitle: L10n.tr("custom_cmd.preset.daily.subtitle"),
                aliases: ["date", "today", "timestamp", "日期", "时间戳"],
                kind: .insertSnippet,
                snippetTemplate: "## {{date}} {{time}} — {{cursor}}\n"
            ),
            CustomCommand(
                id: "preset-cjk-quotes",
                name: L10n.tr("custom_cmd.preset.quotes.name"),
                subtitle: L10n.tr("custom_cmd.preset.quotes.subtitle"),
                aliases: ["quote", "corner", "引号", "直角引号"],
                kind: .transformText,
                findPattern: "“([^”\\n]*)”",
                replaceTemplate: "「$1」",
                useRegex: true,
                transformScope: .selectionOrDocument
            ),
            CustomCommand(
                id: "preset-sort-lines",
                name: L10n.tr("custom_cmd.preset.sort.name"),
                subtitle: L10n.tr("custom_cmd.preset.sort.subtitle"),
                aliases: ["sort", "order", "排序"],
                kind: .shellCommand,
                shellScript: "LC_ALL=C sort",
                shellInputMode: .selectionOrDocument,
                shellOutputMode: .replaceSelectionOrDocument,
                timeoutSeconds: 10.0
            )
        ]
    }

    /// Renders a snippet template with dynamic variables (`{{selection}}`, `{{date}}`, `{{time}}`,
    /// `{{datetime}}`, `{{filename}}`, `{{title}}`, `{{clipboard}}`, `{{cursor}}`).
    public static func renderSnippet(_ template: String, context: CustomCommandContext) -> TextReplacement {
        let selRange = context.clampedSelectedRange
        let selection = context.selectedText

        let dateFmt = DateFormatter()
        dateFmt.locale = Locale(identifier: "en_US_POSIX")
        dateFmt.dateFormat = "yyyy-MM-dd"
        let dateStr = dateFmt.string(from: context.now)

        let timeFmt = DateFormatter()
        timeFmt.locale = Locale(identifier: "en_US_POSIX")
        timeFmt.dateFormat = "HH:mm"
        let timeStr = timeFmt.string(from: context.now)

        let fileName = context.fileURL?.lastPathComponent ?? context.documentTitle
        let baseTitle = (fileName as NSString).deletingPathExtension

        var rendered = template
        rendered = rendered.replacingOccurrences(of: "{{selection}}", with: selection)
        rendered = rendered.replacingOccurrences(of: "{{date}}", with: dateStr)
        rendered = rendered.replacingOccurrences(of: "{{time}}", with: timeStr)
        rendered = rendered.replacingOccurrences(of: "{{datetime}}", with: "\(dateStr) \(timeStr)")
        rendered = rendered.replacingOccurrences(of: "{{filename}}", with: fileName)
        rendered = rendered.replacingOccurrences(of: "{{title}}", with: baseTitle.isEmpty ? "Untitled" : baseTitle)
        rendered = rendered.replacingOccurrences(of: "{{clipboard}}", with: context.clipboardText)

        let cursorToken = "{{cursor}}"
        let newCursorOffset: Int
        if let tokenRange = rendered.range(of: cursorToken) {
            let prefix = String(rendered[..<tokenRange.lowerBound])
            newCursorOffset = selRange.location + (prefix as NSString).length
            rendered = rendered.replacingOccurrences(of: cursorToken, with: "")
        } else {
            newCursorOffset = selRange.location + (rendered as NSString).length
        }

        return TextReplacement(
            replaceRange: selRange,
            replacementText: rendered,
            newSelectedRange: NSRange(location: newCursorOffset, length: 0)
        )
    }

    /// Applies regex or literal find-and-replace over the configured scope.
    public static func applyTextTransform(
        command: CustomCommand,
        context: CustomCommandContext
    ) throws -> TextTransformResult {
        guard !command.findPattern.isEmpty else {
            throw CustomCommandError.invalidConfiguration(L10n.tr("custom_cmd.validation.empty_pattern"))
        }

        let nsDoc = context.documentText as NSString
        let selRange = context.clampedSelectedRange
        let targetRange: NSRange

        switch command.transformScope {
        case .selectionOnly:
            guard selRange.length > 0 else {
                throw CustomCommandError.emptySelectionRequired
            }
            targetRange = selRange
        case .selectionOrDocument:
            targetRange = selRange.length > 0 ? selRange : NSRange(location: 0, length: nsDoc.length)
        case .document:
            targetRange = NSRange(location: 0, length: nsDoc.length)
        }

        let originalSlice = nsDoc.substring(with: targetRange)
        let transformed: String
        let matchCount: Int

        if command.useRegex {
            let regex: NSRegularExpression
            do {
                regex = try NSRegularExpression(pattern: command.findPattern, options: [.anchorsMatchLines])
            } catch {
                throw CustomCommandError.invalidRegex(error.localizedDescription)
            }
            let sliceRange = NSRange(location: 0, length: (originalSlice as NSString).length)
            matchCount = regex.numberOfMatches(in: originalSlice, range: sliceRange)
            transformed = regex.stringByReplacingMatches(
                in: originalSlice,
                range: sliceRange,
                withTemplate: command.replaceTemplate
            )
        } else {
            var count = 0
            var searchStart = originalSlice.startIndex
            while let r = originalSlice.range(of: command.findPattern, range: searchStart..<originalSlice.endIndex) {
                count += 1
                searchStart = r.upperBound
            }
            matchCount = count
            transformed = originalSlice.replacingOccurrences(of: command.findPattern, with: command.replaceTemplate)
        }

        let newSel: NSRange
        if selRange.length > 0 && targetRange == selRange {
            newSel = NSRange(location: targetRange.location, length: (transformed as NSString).length)
        } else {
            let safeLoc = min(selRange.location, (transformed as NSString).length)
            newSel = NSRange(location: safeLoc, length: 0)
        }

        return TextTransformResult(
            replacement: TextReplacement(
                replaceRange: targetRange,
                replacementText: transformed,
                newSelectedRange: newSel
            ),
            matchCount: matchCount,
            didChange: transformed != originalSlice
        )
    }

    /// Executes a local shell command asynchronously with stdin, environment variables, and timeout protection.
    public static func runShellCommand(
        command: CustomCommand,
        context: CustomCommandContext
    ) async -> ShellCommandExecutionResult {
        let script = command.shellScript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !script.isEmpty else {
            return ShellCommandExecutionResult(exitCode: 1, stdout: "", stderr: L10n.tr("custom_cmd.error.shell_empty"), timedOut: false)
        }

        let stdinString: String?
        switch command.shellInputMode {
        case .none:
            stdinString = nil
        case .selectionOrDocument:
            let sel = context.selectedText
            stdinString = sel.isEmpty ? context.documentText : sel
        case .document:
            stdinString = context.documentText
        }

        let timeout = max(0.2, min(120.0, command.timeoutSeconds))
        let baseDir = context.baseDirectoryURL
        let filePath = context.fileURL?.path ?? ""
        let fileName = context.fileURL?.lastPathComponent ?? context.documentTitle
        let cursorLine = context.cursorLine

        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let result = runShellProcessSync(
                    script: script,
                    stdinString: stdinString,
                    baseDir: baseDir,
                    filePath: filePath,
                    fileName: fileName,
                    cursorLine: cursorLine,
                    timeout: timeout
                )
                continuation.resume(returning: result)
            }
        }
    }

    private static func runShellProcessSync(
        script: String,
        stdinString: String?,
        baseDir: URL,
        filePath: String,
        fileName: String,
        cursorLine: Int,
        timeout: Double
    ) -> ShellCommandExecutionResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-c", script]
        process.currentDirectoryURL = baseDir

        var env = ProcessInfo.processInfo.environment
        env["MAKI_FILE_PATH"] = filePath
        env["MAKI_FILE_DIR"] = baseDir.path
        env["MAKI_FILE_NAME"] = fileName
        env["MAKI_LINE"] = "\(cursorLine)"
        if env["PATH"] == nil || !(env["PATH"]?.contains("/opt/homebrew/bin") ?? false) {
            let extra = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
            env["PATH"] = env["PATH"].map { "\(extra):\($0)" } ?? extra
        }
        process.environment = env

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        let inPipe = Pipe()
        process.standardInput = inPipe

        let outBox = DataAccumulator()
        let errBox = DataAccumulator()
        let outDone = OnceSignal()
        let errDone = OnceSignal()

        outPipe.fileHandleForReading.readabilityHandler = { handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                outDone.signal()
            } else {
                outBox.append(chunk)
            }
        }
        errPipe.fileHandleForReading.readabilityHandler = { handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                errDone.signal()
            } else {
                errBox.append(chunk)
            }
        }

        do {
            try process.run()
        } catch {
            outPipe.fileHandleForReading.readabilityHandler = nil
            errPipe.fileHandleForReading.readabilityHandler = nil
            try? outPipe.fileHandleForReading.close()
            try? errPipe.fileHandleForReading.close()
            try? inPipe.fileHandleForWriting.close()
            return ShellCommandExecutionResult(
                exitCode: 127,
                stdout: "",
                stderr: L10n.tr("custom_cmd.error.launch_failed", error.localizedDescription),
                timedOut: false
            )
        }

        // Write stdin on a background queue so large inputs never deadlock with pipe buffers
        if let stdinString, let data = stdinString.data(using: .utf8) {
            DispatchQueue.global(qos: .userInitiated).async {
                try? inPipe.fileHandleForWriting.write(contentsOf: data)
                try? inPipe.fileHandleForWriting.close()
            }
        } else {
            try? inPipe.fileHandleForWriting.close()
        }

        let finishedSem = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in
            finishedSem.signal()
        }

        let waitResult = finishedSem.wait(timeout: .now() + timeout)
        var timedOut = false
        if waitResult == .timedOut {
            timedOut = true
            let pid = process.processIdentifier
            if process.isRunning {
                process.terminate()
                let grace = finishedSem.wait(timeout: .now() + 0.5)
                if grace == .timedOut && process.isRunning && pid > 0 {
                    kill(pid, SIGKILL)
                    _ = finishedSem.wait(timeout: .now() + 0.5)
                }
            }
        } else {
            // Bounded drain: wait briefly for EOF from pipes without blocking forever if a detached child keeps them open
            let drainDeadline = DispatchTime.now() + 0.25
            _ = outDone.wait(until: drainDeadline)
            _ = errDone.wait(until: drainDeadline)
        }

        outPipe.fileHandleForReading.readabilityHandler = nil
        errPipe.fileHandleForReading.readabilityHandler = nil
        try? outPipe.fileHandleForReading.close()
        try? errPipe.fileHandleForReading.close()

        let stdout = String(data: outBox.snapshot(), encoding: .utf8) ?? ""
        let stderr = String(data: errBox.snapshot(), encoding: .utf8) ?? ""
        let timeoutLabel = timeout < 1.0 ? String(format: "%.1f", timeout) : "\(Int(timeout.rounded()))"

        return ShellCommandExecutionResult(
            exitCode: timedOut ? -1 : process.terminationStatus,
            stdout: stdout,
            stderr: timedOut ? L10n.tr("custom_cmd.error.timed_out", timeoutLabel) : stderr,
            timedOut: timedOut
        )
    }
}

private final class OnceSignal: @unchecked Sendable {
    private let lock = NSLock()
    private var signaled = false
    private let sem = DispatchSemaphore(value: 0)

    func signal() {
        lock.lock()
        let shouldSignal = !signaled
        signaled = true
        lock.unlock()
        if shouldSignal {
            sem.signal()
        }
    }

    func wait(until deadline: DispatchTime) -> DispatchTimeoutResult {
        lock.lock()
        let already = signaled
        lock.unlock()
        if already { return .success }
        return sem.wait(timeout: deadline)
    }
}

private final class DataAccumulator: @unchecked Sendable {
    private let lock = NSLock()
    private var data = Data()

    func append(_ chunk: Data) {
        lock.lock()
        data.append(chunk)
        lock.unlock()
    }

    func snapshot() -> Data {
        lock.lock()
        let copy = data
        lock.unlock()
        return copy
    }
}

public struct CustomCommandRepository: Sendable {
    public let storageURL: URL

    public init(storageURL: URL = CustomCommandRepository.defaultStorageURL()) {
        self.storageURL = storageURL
    }

    public static func defaultStorageURL() -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return appSupport
            .appendingPathComponent("MakiDuo", isDirectory: true)
            .appendingPathComponent("custom-commands.json")
    }

    public func loadCommands() -> [CustomCommand] {
        guard FileManager.default.fileExists(atPath: storageURL.path) else {
            return CustomCommandEngine.defaultPresetCommands
        }
        do {
            let data = try Data(contentsOf: storageURL)
            let decoder = JSONDecoder()
            return try decoder.decode([CustomCommand].self, from: data)
        } catch {
            return CustomCommandEngine.defaultPresetCommands
        }
    }

    public func saveCommands(_ commands: [CustomCommand]) throws {
        let dir = storageURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(commands)
        try data.write(to: storageURL, options: .atomic)
    }

    public static func encodeJSON(_ commands: [CustomCommand]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(commands)
    }

    public static func decodeJSON(_ data: Data) throws -> [CustomCommand] {
        let decoded = try JSONDecoder().decode([CustomCommand].self, from: data)
        var seenIDs: Set<String> = []
        return decoded.map { cmd in
            var copy = cmd
            if copy.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || seenIDs.contains(copy.id) {
                copy.id = UUID().uuidString.lowercased()
            }
            seenIDs.insert(copy.id)
            return copy
        }
    }
}
