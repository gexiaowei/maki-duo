import AppKit
import Foundation
import MakiDuoCore
import Observation
import UniformTypeIdentifiers

@Observable
@MainActor
public final class AIStudioController {
    public enum Phase: Equatable {
        case idle
        case running
        case reviewing
        case failed
    }

    public var isPresented: Bool = false
    public var scenario: AIScenario = .relayout
    public var scopeKind: AIScopeKind = .fullDocument

    // Scenario options
    public var relayoutIntensity: AIRelayoutIntensity = .formatOnly
    public var polishTone: AIPolishTone = .fluencyAndTypos
    public var targetLanguage: AITargetLanguage = .auto
    public var diagramChoice: AIDiagramChoice = .autoRecommend
    public var customInstruction: String = ""
    public var followUpInstruction: String = ""

    // Execution & Review state
    public var phase: Phase = .idle
    public var statusText: String = ""
    public var streamingCharCount: Int = 0
    public var streamingSnippet: String = ""
    public var liveStreamingText: String = ""
    public var errorMessage: String = ""
    public var didSelfHealDiagram: Bool = false

    // Multi-turn stateful session tracking (reused across ACP / Codex JSON-RPC follow-up turns)
    public private(set) var conversationID: String = UUID().uuidString
    public private(set) var priorTurns: [AIChatMessage] = []
    public private(set) var turnHistoryLabels: [String] = []

    // Baseline & Diff Review state
    public private(set) var baselineDocument: String = ""
    public private(set) var targetRangeInBaseline: NSRange = NSRange(location: 0, length: 0)
    public private(set) var baselineSliceText: String = ""
    public private(set) var currentTransformedSliceText: String = ""
    public var diffPlan: AIDiffPlan? = nil
    public var activeHunkIndex: Int = 0
    public var isDiffInspectorExpanded: Bool = true

    // Smart Diagram state
    public var diagramOutput: AIDiagramParsedOutput? = nil
    public private(set) var isDiagramInsertedBelowSource: Bool = false
    public private(set) var pendingDiagramSyntaxError: String? = nil
    public private(set) var explicitDiagramLine: Int? = nil
    private var diagramVariantCache: [AIDiagramChoice: AIDiagramParsedOutput] = [:]

    // Translation output metadata
    public private(set) var lastResolvedTranslateFileSuffix: String = "en"

    private var activeTask: Task<Void, Never>?
    private var viewModeBeforeReview: EditorViewMode?

    public init() {}

    // MARK: - Open / Dismiss / Scope Sync

    public func present(
        in session: DocumentSession,
        preferredScenario: AIScenario? = nil,
        diagramLine: Int? = nil,
        syntaxError: String? = nil,
        autoStart: Bool = false
    ) {
        let settings = AppSettingsStore.shared
        guard settings.aiConfig.isEnabled else {
            session.showToast(L10n.tr("ai.toast.disabled_hint"), isWarning: true)
            return
        }

        guard phase != .running else {
            isPresented = true
            return
        }
        if phase == .reviewing, let preferredScenario, preferredScenario != scenario {
            discardReview(in: session, keepBarOpen: true)
        }

        explicitDiagramLine = diagramLine
        pendingDiagramSyntaxError = syntaxError

        let inspection = AIDocumentInspection.inspect(
            document: session.markdownText,
            selection: session.selectedRange,
            analysis: session.analysis,
            explicitDiagramLine: diagramLine
        )

        if let preferredScenario {
            scenario = preferredScenario
        } else if !isPresented || phase == .idle {
            if inspection.enclosingDiagram != nil {
                scenario = .smartDiagram
            } else if inspection.clampedSelection.length > 0 {
                scenario = .polish
            } else {
                scenario = .relayout
            }
        }

        if phase == .idle || phase == .failed || diagramLine != nil {
            if phase != .running {
                clearReviewStateOnly(in: session)
            }
            scopeKind = inspection.defaultScope(
                for: scenario,
                documentIsEmpty: session.markdownText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            )
            if diagramLine != nil {
                diagramChoice = .autoRecommend
            }
        }

        isPresented = true

        if autoStart && phase != .running {
            startGeneration(in: session)
        }
    }

    public func syncScopeWithLiveSelectionIfIdle(in session: DocumentSession) {
        guard isPresented, phase == .idle else { return }
        explicitDiagramLine = nil
        pendingDiagramSyntaxError = nil
        let inspection = currentInspection(in: session)
        let available = inspection.availableScopes(
            for: scenario,
            documentIsEmpty: session.markdownText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        )
        if !available.contains(scopeKind) || (inspection.clampedSelection.length > 0 && scopeKind == .fullDocument) {
            scopeKind = inspection.defaultScope(
                for: scenario,
                documentIsEmpty: session.markdownText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            )
        }
    }

    public func selectScenario(_ newScenario: AIScenario, in session: DocumentSession) {
        guard phase != .running else { return }
        if phase == .reviewing {
            discardReview(in: session, keepBarOpen: true)
        }
        errorMessage = ""
        if phase == .failed { phase = .idle }
        scenario = newScenario
        diagramChoice = .autoRecommend
        let inspection = currentInspection(in: session)
        let available = inspection.availableScopes(
            for: newScenario,
            documentIsEmpty: session.markdownText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        )
        if !available.contains(scopeKind) {
            scopeKind = inspection.defaultScope(
                for: newScenario,
                documentIsEmpty: session.markdownText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            )
        }
    }

    public func currentInspection(in session: DocumentSession) -> AIDocumentInspection {
        AIDocumentInspection.inspect(
            document: session.markdownText,
            selection: session.selectedRange,
            analysis: session.analysis,
            explicitDiagramLine: explicitDiagramLine
        )
    }

    public func cancelRunningTask() {
        activeTask?.cancel()
        activeTask = nil
        if phase == .running {
            phase = (diffPlan != nil || diagramOutput != nil) ? .reviewing : .idle
            statusText = ""
        }
    }

    public func discardReview(in session: DocumentSession, keepBarOpen: Bool = false) {
        activeTask?.cancel()
        activeTask = nil
        clearReviewStateOnly(in: session)
        if !keepBarOpen {
            isPresented = false
            explicitDiagramLine = nil
            pendingDiagramSyntaxError = nil
        }
        session.notifyAIPreviewChanged()
        session.restoreEditorKeyboardFocus()
    }

    public func startNewConversation(in session: DocumentSession) {
        activeTask?.cancel()
        activeTask = nil
        clearReviewStateOnly(in: session)
        customInstruction = ""
        followUpInstruction = ""
        explicitDiagramLine = nil
        pendingDiagramSyntaxError = nil
        syncScopeWithLiveSelectionIfIdle(in: session)
        session.notifyAIPreviewChanged()
    }

    private func clearReviewStateOnly(in session: DocumentSession) {
        phase = .idle
        statusText = ""
        streamingCharCount = 0
        streamingSnippet = ""
        liveStreamingText = ""
        errorMessage = ""
        didSelfHealDiagram = false
        diffPlan = nil
        diagramOutput = nil
        diagramVariantCache.removeAll()
        activeHunkIndex = 0
        followUpInstruction = ""
        baselineDocument = ""
        baselineSliceText = ""
        currentTransformedSliceText = ""
        conversationID = UUID().uuidString
        priorTurns.removeAll()
        turnHistoryLabels.removeAll()
        if let prevMode = viewModeBeforeReview {
            viewModeBeforeReview = nil
            if session.viewMode != prevMode && !session.isAuxiliaryPreviewOpen {
                session.viewMode = prevMode
            }
        }
    }

    // MARK: - Live Candidate Preview Computation

    public func hasStaleBaseline(for currentDocument: String) -> Bool {
        guard phase == .reviewing else { return false }
        return currentDocument != baselineDocument
    }

    public func candidatePreviewMarkdown(for currentDocument: String) -> String? {
        guard phase == .reviewing, currentDocument == baselineDocument else {
            return nil
        }
        return assembleFinalDocumentFromCurrentReview()
    }

    private func assembleFinalDocumentFromCurrentReview() -> String? {
        guard !baselineDocument.isEmpty || targetRangeInBaseline.length == 0 else { return nil }
        let ns = baselineDocument as NSString
        guard targetRangeInBaseline.location >= 0,
              NSMaxRange(targetRangeInBaseline) <= ns.length else { return nil }

        if scenario == .smartDiagram, let diag = diagramOutput {
            let block = diag.fencedMarkdown
            let newline = baselineDocument.contains("\r\n") ? "\r\n" : "\n"
            let mutable = NSMutableString(string: baselineDocument)

            if isDiagramInsertedBelowSource {
                let insertOffset = NSMaxRange(ns.lineRange(for: targetRangeInBaseline))
                let needsLeadingNewline = insertOffset > 0 && ns.character(at: insertOffset - 1) != 10
                let payload = (needsLeadingNewline ? newline + newline : newline) + block + newline
                mutable.insert(payload, at: min(insertOffset, mutable.length))
                return mutable as String
            } else {
                var payload = block
                if targetRangeInBaseline.location > 0 && ns.character(at: targetRangeInBaseline.location - 1) != 10 {
                    payload = newline + payload
                }
                let end = NSMaxRange(targetRangeInBaseline)
                if end < ns.length && ns.character(at: end) != 10 && ns.character(at: end) != 13 {
                    payload += newline
                }
                mutable.replaceCharacters(in: targetRangeInBaseline, with: payload)
                return mutable as String
            }
        }

        guard let plan = diffPlan else { return nil }
        let assembledSlice = plan.assembleText()
        let mutable = NSMutableString(string: baselineDocument)
        mutable.replaceCharacters(in: targetRangeInBaseline, with: assembledSlice)
        return mutable as String
    }

    /// UTF-16 ranges in the active editor corresponding to changed hunks (for subtle editor highlighting).
    public var activeEditorHighlightRanges: (all: [NSRange], focused: NSRange?) {
        guard phase == .reviewing else { return ([], nil) }
        if scenario == .smartDiagram {
            let r = targetRangeInBaseline
            return r.length > 0 ? ([r], r) : ([], nil)
        }
        guard let plan = diffPlan else { return ([], nil) }
        let baseOffset = targetRangeInBaseline.location
        let shifted = plan.hunks.map { h in
            NSRange(location: baseOffset + h.originalUTF16Range.location, length: h.originalUTF16Range.length)
        }
        let focused = (activeHunkIndex >= 0 && activeHunkIndex < shifted.count) ? shifted[activeHunkIndex] : shifted.first
        return (shifted, focused)
    }

    // MARK: - Hunk Navigation & Toggling

    public func toggleHunk(id: Int, in session: DocumentSession) {
        guard diffPlan != nil else { return }
        diffPlan?.toggleHunk(id: id)
        session.notifyAIPreviewChanged()
    }

    public func setAllHunks(accepted: Bool, in session: DocumentSession) {
        guard diffPlan != nil else { return }
        diffPlan?.setAllHunks(accepted: accepted)
        session.notifyAIPreviewChanged()
    }

    public func stepHunk(delta: Int, in session: DocumentSession) {
        guard let hunks = diffPlan?.hunks, !hunks.isEmpty else { return }
        let next = (activeHunkIndex + delta + hunks.count) % hunks.count
        focusHunk(at: next, in: session)
    }

    public func focusHunk(at index: Int, in session: DocumentSession) {
        guard let hunks = diffPlan?.hunks, index >= 0, index < hunks.count else { return }
        activeHunkIndex = index
        let hunk = hunks[index]
        let docOffset = targetRangeInBaseline.location + hunk.originalUTF16Range.location
        let docLine = session.lineIndex.lineAndColumn(forUTF16Location: min(docOffset, (session.markdownText as NSString).length)).line
        session.pendingJumpRange = NSRange(location: docOffset, length: max(0, hunk.originalUTF16Range.length))
        session.pendingPreviewScrollLine = docLine
        session.jumpRequestToken &+= 1
        session.notifyAIPreviewChanged()
    }

    // MARK: - Switching Diagram Type (1-Click Alternative Comparison!)

    public func switchDiagramChoice(_ newChoice: AIDiagramChoice, in session: DocumentSession) {
        guard scenario == .smartDiagram, phase != .running else { return }
        diagramChoice = newChoice
        if let cached = diagramVariantCache[newChoice] {
            diagramOutput = cached
            session.notifyAIPreviewChanged()
            return
        }
        startGeneration(in: session, isSwitchingDiagramVariant: true)
    }

    // MARK: - Core Execution Pipeline

    public func startGeneration(
        in session: DocumentSession,
        isFollowUp: Bool = false,
        isSwitchingDiagramVariant: Bool = false
    ) {
        activeTask?.cancel()

        let settings = AppSettingsStore.shared
        let config = settings.aiConfig
        let apiKey = (config.backendMode == .openAICompatibleHTTP)
            ? AIKeychainStore.readAPIKey(account: config.keychainAccountKey)
            : ""

        let currentDoc = session.markdownText
        let inspection = currentInspection(in: session)

        // Capture baseline on initial generation; preserve original baseline across follow-ups & diagram variant switches!
        if !isFollowUp && !isSwitchingDiagramVariant {
            baselineDocument = currentDoc
            diagramVariantCache.removeAll()
            conversationID = UUID().uuidString
            priorTurns.removeAll()
            turnHistoryLabels.removeAll()

            let ns = currentDoc as NSString
            switch scopeKind {
            case .selection:
                targetRangeInBaseline = inspection.clampedSelection
                isDiagramInsertedBelowSource = (scenario == .smartDiagram && inspection.clampedSelection.length > 0)
            case .currentDiagram:
                if let diag = inspection.enclosingDiagram {
                    targetRangeInBaseline = diag.fullBlockRange
                    isDiagramInsertedBelowSource = false
                } else {
                    targetRangeInBaseline = inspection.clampedSelection
                    isDiagramInsertedBelowSource = false
                }
            case .currentSection:
                if let sec = inspection.enclosingSection {
                    targetRangeInBaseline = sec.range
                    isDiagramInsertedBelowSource = (scenario == .smartDiagram)
                } else {
                    targetRangeInBaseline = NSRange(location: 0, length: ns.length)
                    isDiagramInsertedBelowSource = (scenario == .smartDiagram)
                }
            case .fullDocument:
                targetRangeInBaseline = NSRange(location: 0, length: ns.length)
                isDiagramInsertedBelowSource = false
            case .cursorInsert:
                targetRangeInBaseline = NSRange(location: inspection.clampedSelection.location, length: 0)
                isDiagramInsertedBelowSource = false
            }

            baselineSliceText = ns.substring(with: targetRangeInBaseline)
            currentTransformedSliceText = baselineSliceText
        }

        let extraReq: String
        if isFollowUp {
            extraReq = followUpInstruction.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !extraReq.isEmpty else { return }
        } else {
            extraReq = customInstruction.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        // Validate non-empty input
        if scenario == .smartDiagram {
            let hasDiagram = (scopeKind == .currentDiagram && inspection.enclosingDiagram != nil)
            let hasSourceProse = !baselineSliceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            if !hasDiagram && !hasSourceProse && extraReq.isEmpty {
                errorMessage = L10n.tr("ai.error.need_diagram_prompt")
                phase = .failed
                return
            }
        } else if baselineSliceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && extraReq.isEmpty {
            errorMessage = L10n.tr("ai.error.empty_document")
            phase = .failed
            return
        }

        phase = .running
        errorMessage = ""
        didSelfHealDiagram = false
        streamingCharCount = 0
        streamingSnippet = ""
        liveStreamingText = ""
        statusText = L10n.tr("ai.status.preparing")

        let activeScenario = self.scenario
        let activeScope = self.scopeKind
        let activeRelayout = self.relayoutIntensity
        let activePolish = self.polishTone
        let activeTargetLang = self.targetLanguage
        let activeDiagChoice = isFollowUp ? .autoRecommend : self.diagramChoice
        let repairErr = (!isFollowUp && !isSwitchingDiagramVariant) ? self.pendingDiagramSyntaxError : nil
        let uiLang = settings.resolvedLanguage
        let fmtOptions = settings.formatOptions
        let outlineCtx = inspection.outlineSummary

        // Source text to transform in this turn (on follow-up, refine the previous output!)
        let turnInputSlice = isFollowUp ? currentTransformedSliceText : baselineSliceText
        let existingDiagForPrompt: AIDiagramBlockContext? = {
            if isFollowUp, let prevDiag = diagramOutput {
                return AIDiagramBlockContext(
                    fullBlockRange: targetRangeInBaseline,
                    language: prevDiag.fenceLanguage,
                    innerCode: prevDiag.diagramCode,
                    openingFence: "```\(prevDiag.fenceLanguage)",
                    closingFence: "```",
                    startLine: 1,
                    endLine: 1
                )
            }
            if activeScope == .currentDiagram {
                return inspection.enclosingDiagram
            }
            return nil
        }()

        activeTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                switch activeScenario {
                case .smartDiagram:
                    try await self.runSmartDiagramPipeline(
                        session: session,
                        config: config,
                        apiKey: apiKey,
                        sourceProse: (existingDiagForPrompt == nil) ? baselineSliceText : "",
                        choice: activeDiagChoice,
                        existingDiagram: existingDiagForPrompt,
                        repairError: repairErr,
                        outlineContext: outlineCtx,
                        instruction: extraReq,
                        uiLanguage: uiLang,
                        isFollowUp: isFollowUp
                    )

                case .relayout, .polish, .translate:
                    try await self.runMarkdownTransformPipeline(
                        session: session,
                        scenario: activeScenario,
                        config: config,
                        apiKey: apiKey,
                        inputSlice: turnInputSlice,
                        isFullDocument: activeScope == .fullDocument,
                        relayoutIntensity: activeRelayout,
                        polishTone: activePolish,
                        targetLanguage: activeTargetLang,
                        outlineContext: outlineCtx,
                        instruction: extraReq,
                        formatOptions: fmtOptions,
                        isFollowUp: isFollowUp
                    )
                }

                if isFollowUp {
                    self.turnHistoryLabels.append(extraReq)
                    self.followUpInstruction = ""
                } else if !isSwitchingDiagramVariant {
                    let initialSummary = extraReq.isEmpty ? activeScenario.displayName : "\(activeScenario.displayName)：\(extraReq)"
                    self.turnHistoryLabels = [initialSummary]
                }
                self.pendingDiagramSyntaxError = nil

                // Automatically reveal Split View if user was in Source-Only (`⌘1`) without an auxiliary preview screen,
                // so they immediately see the rendered candidate diagram or re-typeset document!
                if session.viewMode == .editorOnly && !session.isAuxiliaryPreviewOpen {
                    self.viewModeBeforeReview = .editorOnly
                    session.viewMode = .split
                }

                self.phase = .reviewing
                self.statusText = ""
                session.notifyAIPreviewChanged()
            } catch is CancellationError {
                if self.phase == .running {
                    self.phase = (self.diffPlan != nil || self.diagramOutput != nil) ? .reviewing : .idle
                    self.statusText = ""
                }
            } catch {
                self.errorMessage = error.localizedDescription
                self.phase = .failed
                self.statusText = ""
            }
        }
    }

    private func runSmartDiagramPipeline(
        session: DocumentSession,
        config: AISettingsConfig,
        apiKey: String,
        sourceProse: String,
        choice: AIDiagramChoice,
        existingDiagram: AIDiagramBlockContext?,
        repairError: String?,
        outlineContext: String,
        instruction: String,
        uiLanguage: ResolvedAppLanguage,
        isFollowUp: Bool
    ) async throws {
        let baseReq = AIPromptBuilder.buildSmartDiagramRequest(
            sourceContext: sourceProse,
            choice: choice,
            existingDiagram: existingDiagram,
            syntaxErrorToRepair: repairError,
            outlineContext: outlineContext,
            userInstruction: instruction,
            uiLanguage: uiLanguage
        )
        let req = baseReq.withSession(
            conversationID: conversationID,
            isFollowUpTurn: isFollowUp,
            priorTurns: priorTurns
        )

        let rawText = try await consumeStream(request: req, config: config, apiKey: apiKey)
        try Task.checkCancellation()
        priorTurns.append(AIChatMessage(role: "user", content: req.userPrompt))
        priorTurns.append(AIChatMessage(role: "assistant", content: rawText))

        var parsed = try AIDiagramResponseParser.parse(
            rawResponse: rawText,
            requestedChoice: choice,
            fallbackFenceLanguage: existingDiagram?.language
        )

        // Silent offline pre-flight syntax check + 1-pass automatic self-healing!
        statusText = L10n.tr("ai.status.validating_diagram")
        if let validationErr = await AIDiagramValidator.shared.validate(engine: parsed.fenceLanguage, code: parsed.diagramCode) {
            try Task.checkCancellation()
            statusText = L10n.tr("ai.status.self_healing_diagram")
            let healContext = AIDiagramBlockContext(
                fullBlockRange: targetRangeInBaseline,
                language: parsed.fenceLanguage,
                innerCode: parsed.diagramCode,
                openingFence: "```\(parsed.fenceLanguage)",
                closingFence: "```",
                startLine: 1,
                endLine: 1
            )
            let healReq = AIPromptBuilder.buildSmartDiagramRequest(
                sourceContext: "",
                choice: parsed.recommendedChoice,
                existingDiagram: healContext,
                syntaxErrorToRepair: validationErr,
                outlineContext: "",
                userInstruction: "",
                uiLanguage: uiLanguage
            )
            if let healedRaw = try? await consumeStream(request: healReq, config: config, apiKey: apiKey),
               let healedParsed = try? AIDiagramResponseParser.parse(
                   rawResponse: healedRaw,
                   requestedChoice: parsed.recommendedChoice,
                   fallbackFenceLanguage: parsed.fenceLanguage
               ),
               await AIDiagramValidator.shared.validate(engine: healedParsed.fenceLanguage, code: healedParsed.diagramCode) == nil {
                parsed = AIDiagramParsedOutput(
                    recommendedChoice: parsed.recommendedChoice,
                    alternativeChoices: parsed.alternativeChoices,
                    reason: parsed.reason.isEmpty ? healedParsed.reason : parsed.reason,
                    fenceLanguage: healedParsed.fenceLanguage,
                    diagramCode: healedParsed.diagramCode
                )
                didSelfHealDiagram = true
            }
        }

        diagramOutput = parsed
        diagramChoice = parsed.recommendedChoice
        diagramVariantCache[parsed.recommendedChoice] = parsed
        currentTransformedSliceText = parsed.fencedMarkdown
        diffPlan = isDiagramInsertedBelowSource
            ? AIDiffEngine.buildDiffPlan(original: "", proposed: parsed.fencedMarkdown)
            : AIDiffEngine.buildDiffPlan(original: baselineSliceText, proposed: parsed.fencedMarkdown)
        activeHunkIndex = 0
    }

    private func runMarkdownTransformPipeline(
        session: DocumentSession,
        scenario: AIScenario,
        config: AISettingsConfig,
        apiKey: String,
        inputSlice: String,
        isFullDocument: Bool,
        relayoutIntensity: AIRelayoutIntensity,
        polishTone: AIPolishTone,
        targetLanguage: AITargetLanguage,
        outlineContext: String,
        instruction: String,
        formatOptions: MarkdownFormatOptions,
        isFollowUp: Bool
    ) async throws {
        let lockDiagrams = (scenario != .translate) || !config.translateDiagramLabels
        let vault = AIMarkdownVault.lockFencedBlocks(in: inputSlice, lockDiagrams: lockDiagrams)

        let baseReq: AIRequest
        let usesStatefulRPC = (config.backendMode == .localCLI && config.cliKind.usesPersistentJSONRPC)
        if isFollowUp && usesStatefulRPC && !priorTurns.isEmpty {
            // In stateful ACP / Codex App-Server session, the daemon already holds the previous turn in memory!
            let followUpPrompt = """
            Follow-up Refinement Request:
            \(instruction)

            Apply this refinement to your previous Markdown output. Preserve every `@@MAKI_LOCKED_BLOCK_XXXX@@` placeholder token verbatim and output ONLY the complete updated Markdown without outer code fences or commentary.
            """
            baseReq = AIRequest(
                systemPrompt: "",
                userPrompt: followUpPrompt,
                preferFastEffort: true
            )
        } else {
            switch scenario {
            case .relayout:
                baseReq = AIPromptBuilder.buildRelayoutRequest(
                    maskedMarkdown: vault.maskedMarkdown,
                    intensity: relayoutIntensity,
                    outlineContext: isFullDocument ? "" : outlineContext,
                    extraInstruction: instruction
                )
            case .polish:
                baseReq = AIPromptBuilder.buildPolishRequest(
                    maskedMarkdown: vault.maskedMarkdown,
                    tone: polishTone,
                    outlineContext: isFullDocument ? "" : outlineContext,
                    extraInstruction: instruction
                )
            case .translate:
                let resolved = targetLanguage.resolvedTargetCodeAndPromptName(for: inputSlice)
                lastResolvedTranslateFileSuffix = resolved.fileSuffix
                baseReq = AIPromptBuilder.buildTranslateRequest(
                    maskedMarkdown: vault.maskedMarkdown,
                    targetLanguagePromptName: resolved.promptName,
                    translateDiagrams: config.translateDiagramLabels,
                    outlineContext: outlineContext,
                    extraInstruction: instruction
                )
            case .smartDiagram:
                return
            }
        }

        let req = baseReq.withSession(
            conversationID: conversationID,
            isFollowUpTurn: isFollowUp,
            priorTurns: priorTurns
        )

        let rawOutput = try await consumeStream(request: req, config: config, apiKey: apiKey)
        try Task.checkCancellation()
        priorTurns.append(AIChatMessage(role: "user", content: req.userPrompt))
        priorTurns.append(AIChatMessage(role: "assistant", content: rawOutput))

        let unwrapped = AIPromptBuilder.unwrapAccidentalOuterMarkdownFence(rawOutput)
        let restoreRes = vault.restore(in: unwrapped)
        guard restoreRes.missingPlaceholders.isEmpty else {
            throw AIRuntimeError(L10n.tr("ai.error.missing_locked_blocks", restoreRes.missingPlaceholders.count))
        }

        var finalOutput = restoreRes.restoredMarkdown

        // Preserve trailing newline parity with original slice
        if inputSlice.hasSuffix("\n") && !finalOutput.hasSuffix("\n") {
            finalOutput += "\n"
        } else if !inputSlice.hasSuffix("\n") && finalOutput.hasSuffix("\n") && !isFullDocument {
            finalOutput = String(finalOutput.dropLast())
        }

        // For Re-layout, run Maki Duo's deterministic MarkdownFormatter as a finishing pass!
        if scenario == .relayout {
            let formatted = MarkdownFormatter.format(
                finalOutput,
                options: formatOptions,
                isSelectionFragment: !isFullDocument
            )
            finalOutput = formatted.formattedText
        }

        let plan = AIDiffEngine.buildDiffPlan(original: baselineSliceText, proposed: finalOutput)
        currentTransformedSliceText = finalOutput
        diffPlan = plan
        activeHunkIndex = 0
        isDiffInspectorExpanded = (plan.hunks.count <= 4)
    }

    private func consumeStream(
        request: AIRequest,
        config: AISettingsConfig,
        apiKey: String
    ) async throws -> String {
        var latest = ""
        for try await event in AIRuntimeClient.stream(request: request, config: config, apiKey: apiKey) {
            try Task.checkCancellation()
            switch event {
            case .status(let msg):
                statusText = msg
            case .partialText(let partial):
                latest = partial
                liveStreamingText = partial
                streamingCharCount = partial.count
                let tail = partial.suffix(120).replacingOccurrences(of: "\n", with: " ")
                streamingSnippet = String(tail)
                statusText = L10n.tr("ai.status.streaming_chars", partial.count)
            case .completed(let final):
                latest = final
                liveStreamingText = final
            }
        }
        return latest
    }

    // MARK: - Applying & Saving Results

    public func applyAcceptedChanges(in session: DocumentSession, forceReplaceProseWithDiagram: Bool = false) {
        guard phase == .reviewing else { return }
        guard session.markdownText == baselineDocument else {
            errorMessage = L10n.tr("ai.error.doc_modified_during_review")
            return
        }

        if forceReplaceProseWithDiagram && scenario == .smartDiagram {
            isDiagramInsertedBelowSource = false
        }

        guard let finalDoc = assembleFinalDocumentFromCurrentReview(),
              finalDoc != session.markdownText else {
            discardReview(in: session, keepBarOpen: false)
            session.showToast(L10n.tr("ai.toast.no_changes"))
            return
        }

        if let rep = MinimalTextDiff.computeMinimalReplacement(
            from: session.markdownText,
            to: finalDoc,
            preservingSelection: session.selectedRange
        ) {
            session.applyProgrammaticReplacement(rep, preserveViewport: scopeKind == .fullDocument)
        } else {
            let fullRange = NSRange(location: 0, length: (session.markdownText as NSString).length)
            session.applyProgrammaticReplacement(TextReplacement(
                replaceRange: fullRange,
                replacementText: finalDoc,
                newSelectedRange: NSRange(location: 0, length: 0)
            ))
        }

        viewModeBeforeReview = nil // Keep Split View if user just inserted a diagram or formatted
        discardReview(in: session, keepBarOpen: false)
        session.showToast(L10n.tr("ai.toast.applied_undo_hint"))
    }

    public func insertTranslationBelowSelection(in session: DocumentSession) {
        guard phase == .reviewing, scenario == .translate else { return }
        guard session.markdownText == baselineDocument else {
            errorMessage = L10n.tr("ai.error.doc_modified_during_review")
            return
        }
        guard let plan = diffPlan else { return }
        let translatedSlice = plan.assembleText().trimmingCharacters(in: .newlines)
        guard !translatedSlice.isEmpty else { return }

        let ns = baselineDocument as NSString
        let newline = baselineDocument.contains("\r\n") ? "\r\n" : "\n"
        let insertAt = NSMaxRange(ns.lineRange(for: targetRangeInBaseline))
        let needsLead = insertAt > 0 && ns.character(at: insertAt - 1) != 10
        let payload = (needsLead ? newline + newline : newline) + translatedSlice + newline

        let rep = TextReplacement(
            replaceRange: NSRange(location: insertAt, length: 0),
            replacementText: payload,
            newSelectedRange: NSRange(location: insertAt, length: (payload as NSString).length)
        )
        session.applyProgrammaticReplacement(rep)
        viewModeBeforeReview = nil
        discardReview(in: session, keepBarOpen: false)
        session.showToast(L10n.tr("ai.toast.inserted_bilingual"))
    }

    public func saveTranslationAsNewDocument(
        in session: DocumentSession,
        onOpenNewWindow: ((URL) -> Void)?
    ) {
        guard phase == .reviewing, scenario == .translate else { return }
        guard let finalDoc = assembleFinalDocumentFromCurrentReview() else { return }

        let baseName: String = {
            if let url = session.fileURL {
                let stem = url.deletingPathExtension().lastPathComponent
                // Avoid stacking README.en.en.md
                if stem.lowercased().hasSuffix(".\(lastResolvedTranslateFileSuffix)") {
                    return "\(stem).md"
                }
                return "\(stem).\(lastResolvedTranslateFileSuffix).md"
            }
            return "Untitled.\(lastResolvedTranslateFileSuffix).md"
        }()

        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = baseName
        panel.directoryURL = session.effectiveBaseDirectoryURL

        guard panel.runModal() == .OK, let targetURL = panel.url else { return }
        do {
            try finalDoc.write(to: targetURL, atomically: true, encoding: .utf8)
            discardReview(in: session, keepBarOpen: false)
            if let onOpenNewWindow {
                onOpenNewWindow(targetURL)
            } else {
                session.navigateToMarkdownFile(targetURL, pushBackHistory: true)
            }
            session.showToast(L10n.tr("ai.toast.saved_translation_file", targetURL.lastPathComponent))
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public var suggestedTranslatedFilenamePreview: String {
        ".\(lastResolvedTranslateFileSuffix).md"
    }
}
