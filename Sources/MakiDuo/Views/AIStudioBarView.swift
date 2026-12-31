import AppKit
import MakiDuoCore
import SwiftUI

/// Right-hand full-height AI Assistant Sidebar & Multi-Turn Diff Inspector.
public struct AIStudioBarView: View {
    @Bindable public var session: DocumentSession
    @Bindable public var settings: AppSettingsStore
    public var onOpenNewMarkdown: ((URL) -> Void)?

    public init(
        session: DocumentSession,
        settings: AppSettingsStore,
        onOpenNewMarkdown: ((URL) -> Void)? = nil
    ) {
        self.session = session
        self.settings = settings
        self.onOpenNewMarkdown = onOpenNewMarkdown
    }

    private var ai: AIStudioController { session.aiStudio }

    private var isPersistentSessionBackend: Bool {
        settings.aiConfig.backendMode == .localCLI && settings.aiConfig.cliKind.usesPersistentJSONRPC
    }

    public var body: some View {
        @Bindable var bindableAI = ai
        let _ = settings.languageRevision
        let inspection = ai.currentInspection(in: session)

        VStack(alignment: .leading, spacing: 0) {
            sidebarHeader
                .padding(.horizontal, 12)
                .padding(.vertical, 10)

            Divider()

            scenarioAndScopeSection(inspection: inspection, bindableAI: bindableAI)
                .padding(12)

            Divider()

            // Full-height scrollable workspace (Idle tips / Streaming live output / Per-hunk vertical Diff Inspector)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    switch ai.phase {
                    case .idle:
                        idleGuidanceSection(inspection: inspection)

                    case .running:
                        runningStreamCard

                    case .failed:
                        errorCard

                    case .reviewing:
                        reviewWorkspaceSection
                    }
                }
                .padding(12)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()

            // Pinned bottom multi-line prompt composer & commit buttons
            bottomComposerDock(inspection: inspection, bindableAI: bindableAI)
                .padding(12)
                .background(Color.primary.opacity(0.02))
        }
        .frame(maxHeight: .infinity)
        .background(.ultraThinMaterial)
        .onExitCommand {
            if ai.phase == .running {
                ai.cancelRunningTask()
            } else {
                ai.discardReview(in: session, keepBarOpen: false)
            }
        }
    }

    // MARK: - 1. Top Header

    private var sidebarHeader: some View {
        HStack(spacing: 7) {
            MakiIconImage(.actionAI, size: 16)

            Text(L10n.tr("menu.ai"))
                .font(.system(size: 13, weight: .semibold))

            providerQuickSwitchMenu
                .disabled(ai.phase == .running)

            Spacer(minLength: 4)

            if ai.phase != .idle || !ai.customInstruction.isEmpty {
                Button {
                    ai.startNewConversation(in: session)
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .background(Color.primary.opacity(0.05), in: Circle())
                }
                .buttonStyle(.plain)
                .help(L10n.tr("ai.sidebar.new_session"))
            }

            Button {
                if ai.phase == .running {
                    ai.cancelRunningTask()
                }
                ai.discardReview(in: session, keepBarOpen: false)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .background(Color.primary.opacity(0.05), in: Circle())
            }
            .buttonStyle(.plain)
            .help(L10n.tr("common.close"))
        }
    }

    private var providerQuickSwitchMenu: some View {
        let installed = settings.installedLocalAgents
        let httpLabel = settings.aiConfig.httpModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? settings.aiConfig.httpPreset.displayName
            : "\(settings.aiConfig.httpModel) (\(settings.aiConfig.httpPreset.displayName))"

        return Menu {
            if !installed.isEmpty {
                Section(L10n.tr("ai.discovery.menu_section_local")) {
                    ForEach(installed) { agent in
                        Button {
                            settings.switchToDiscoveredLocalAgent(agent)
                        } label: {
                            HStack {
                                Text("\(agent.displayName) · \(agent.protocolBadge)")
                                if settings.aiConfig.matchesDiscoveredAgent(agent) {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }
            }

            Section(L10n.tr("ai.backend.openai_http")) {
                Button {
                    settings.aiConfig.backendMode = .openAICompatibleHTTP
                } label: {
                    HStack {
                        Text(httpLabel)
                        if settings.aiConfig.backendMode == .openAICompatibleHTTP {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }

            Divider()

            Button(L10n.tr("ai.discovery.rescan")) {
                settings.refreshDetectedCLIsAsync()
            }

            SettingsLink {
                Text(L10n.tr("ai.error.open_settings"))
            }
        } label: {
            HStack(spacing: 4) {
                Circle()
                    .fill(isPersistentSessionBackend ? Color.green : Color.accentColor)
                    .frame(width: 5.5, height: 5.5)
                Text(settings.aiConfig.activeProviderSummary)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(Color.primary.opacity(0.05), in: Capsule())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(L10n.tr("ai.discovery.quick_switch_tip"))
    }

    // MARK: - 2. 2x2 Scenario Grid + Scope & Options

    private func scenarioAndScopeSection(inspection: AIDocumentInspection, bindableAI: AIStudioController) -> some View {
        @Bindable var b = bindableAI
        let cols = [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)]

        return VStack(alignment: .leading, spacing: 10) {
            LazyVGrid(columns: cols, spacing: 6) {
                ForEach(AIScenario.allCases) { item in
                    scenarioGridButton(item)
                }
            }
            .disabled(ai.phase == .running)

            // Target scope row
            HStack {
                Text(L10n.tr("ai.sidebar.scope_label"))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                scopeMenu(inspection: inspection)
                    .disabled(ai.phase == .running || ai.phase == .reviewing)
            }

            // Scenario-specific options
            scenarioOptionsControl(inspection: inspection, bindableAI: b)
                .disabled(ai.phase == .running)
        }
    }

    private func scenarioGridButton(_ item: AIScenario) -> some View {
        let isSel = (ai.scenario == item)
        return Button {
            ai.selectScenario(item, in: session)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: item.symbolName)
                    .font(.system(size: 11.5, weight: isSel ? .semibold : .medium))
                Text(item.displayName)
                    .font(.system(size: 12, weight: isSel ? .semibold : .medium))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .foregroundStyle(isSel ? Color.accentColor : .primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSel ? Color.accentColor.opacity(0.13) : Color.primary.opacity(0.045))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(isSel ? Color.accentColor.opacity(0.45) : Color.primary.opacity(0.07), lineWidth: 0.9)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(item.subtitle)
    }

    private func scopeMenu(inspection: AIDocumentInspection) -> some View {
        let docEmpty = session.markdownText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let available = inspection.availableScopes(for: ai.scenario, documentIsEmpty: docEmpty)

        return Menu {
            ForEach(available) { kind in
                Button {
                    ai.scopeKind = kind
                } label: {
                    HStack {
                        Text(scopeTitle(for: kind, inspection: inspection))
                        if ai.scopeKind == kind {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "scope")
                    .font(.system(size: 10.5))
                Text(scopeTitle(for: ai.scopeKind, inspection: inspection))
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .bold))
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Color.primary.opacity(0.06), in: Capsule())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(L10n.tr("ai.scope.tooltip"))
    }

    private func scopeTitle(for kind: AIScopeKind, inspection: AIDocumentInspection) -> String {
        switch kind {
        case .selection:
            if inspection.selectionStartLine == inspection.selectionEndLine {
                return L10n.tr("ai.scope.selection_single", inspection.selectionStartLine)
            }
            return L10n.tr("ai.scope.selection_range", inspection.selectionStartLine, inspection.selectionEndLine)
        case .currentDiagram:
            if let d = inspection.enclosingDiagram {
                return L10n.tr("ai.scope.diagram", d.language.uppercased(), d.startLine, d.endLine)
            }
            return L10n.tr("ai.scope.diagram_short")
        case .currentSection:
            if let sec = inspection.enclosingSection {
                let shortTitle = sec.title.count > 14 ? String(sec.title.prefix(14)) + "…" : sec.title
                return L10n.tr("ai.scope.section_named", shortTitle)
            }
            return L10n.tr("ai.scope.section")
        case .fullDocument:
            return L10n.tr("ai.scope.full_doc")
        case .cursorInsert:
            return L10n.tr("ai.scope.cursor_line", inspection.selectionStartLine)
        }
    }

    @ViewBuilder
    private func scenarioOptionsControl(inspection: AIDocumentInspection, bindableAI: AIStudioController) -> some View {
        @Bindable var b = bindableAI
        switch ai.scenario {
        case .relayout:
            Picker("", selection: $b.relayoutIntensity) {
                ForEach(AIRelayoutIntensity.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

        case .smartDiagram:
            if let syntaxErr = ai.pendingDiagramSyntaxError, !syntaxErr.isEmpty {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .font(.system(size: 11.5))
                    Text(syntaxErr)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.orange)
                        .lineLimit(3)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.orange.opacity(0.09), in: RoundedRectangle(cornerRadius: 7))
            } else if ai.scopeKind == .currentDiagram, let diag = inspection.enclosingDiagram {
                Text(L10n.tr("ai.diagram.modify_existing_hint", diag.language.uppercased()))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    Menu {
                        ForEach(AIDiagramChoice.allCases) { choice in
                            Button {
                                ai.diagramChoice = choice
                            } label: {
                                HStack {
                                    Text(choice.displayName)
                                    if ai.diagramChoice == choice {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    } label: {
                        HStack {
                            Image(systemName: ai.diagramChoice == .autoRecommend ? "sparkles" : "point.3.connected.trianglepath.dotted")
                                .font(.system(size: 11))
                            Text(ai.diagramChoice.displayName)
                                .font(.system(size: 11.5, weight: .medium))
                            Spacer()
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 9.5, weight: .semibold))
                        }
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.accentColor.opacity(0.11), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                }
            }

        case .polish:
            Picker("", selection: $b.polishTone) {
                ForEach(AIPolishTone.allCases) { tone in
                    Text(tone.displayName).tag(tone)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

        case .translate:
            VStack(alignment: .leading, spacing: 7) {
                Picker(L10n.tr("ai.sidebar.target_lang"), selection: $b.targetLanguage) {
                    ForEach(AITargetLanguage.allCases) { lang in
                        Text(lang.displayName).tag(lang)
                    }
                }
                .font(.system(size: 11.5))

                Toggle(L10n.tr("ai.translate.sync_diagrams"), isOn: $settings.aiConfig.translateDiagramLabels)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - 3A. Idle Guidance & Quick Prompt Chips

    private func idleGuidanceSection(inspection: AIDocumentInspection) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.tr("ai.sidebar.quick_chips_title"))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.tertiary)

            VStack(alignment: .leading, spacing: 5) {
                ForEach(quickSuggestions(for: ai.scenario, inspection: inspection), id: \.self) { chip in
                    Button {
                        ai.customInstruction = chip
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "plus.bubble")
                                .font(.system(size: 10.5))
                                .foregroundStyle(Color.accentColor)
                            Text(chip)
                                .font(.system(size: 11.5))
                                .foregroundStyle(.primary)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.7))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .stroke(Color.primary.opacity(0.08), lineWidth: 0.8)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func quickSuggestions(for scenario: AIScenario, inspection: AIDocumentInspection) -> [String] {
        switch scenario {
        case .relayout:
            return [
                L10n.tr("ai.chip.relayout_1"),
                L10n.tr("ai.chip.relayout_2"),
                L10n.tr("ai.chip.relayout_3")
            ]
        case .smartDiagram:
            if ai.scopeKind == .currentDiagram {
                return [
                    L10n.tr("ai.chip.diag_edit_1"),
                    L10n.tr("ai.chip.diag_edit_2"),
                    L10n.tr("ai.chip.diag_edit_3")
                ]
            }
            return [
                L10n.tr("ai.chip.diag_new_1"),
                L10n.tr("ai.chip.diag_new_2"),
                L10n.tr("ai.chip.diag_new_3")
            ]
        case .polish:
            return [
                L10n.tr("ai.chip.polish_1"),
                L10n.tr("ai.chip.polish_2")
            ]
        case .translate:
            return [
                L10n.tr("ai.chip.translate_1"),
                L10n.tr("ai.chip.translate_2")
            ]
        }
    }

    // MARK: - 3B. Running / Live Streaming Card

    private var runningStreamCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text(ai.statusText.isEmpty ? L10n.tr("ai.status.generating") : ai.statusText)
                    .font(.system(size: 12, weight: .medium))
                Spacer()
                Button(L10n.tr("ai.action.stop")) {
                    ai.cancelRunningTask()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            if !ai.liveStreamingText.isEmpty {
                Text(ai.liveStreamingText.suffix(1200))
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color(nsColor: .textBackgroundColor))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(Color.primary.opacity(0.10), lineWidth: 0.8)
                    )
            }
        }
        .padding(10)
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    // MARK: - 3C. Error Card

    private var errorCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .font(.system(size: 13))
                Text(L10n.tr("ai.sidebar.error_title"))
                    .font(.system(size: 12, weight: .semibold))
            }

            Text(ai.errorMessage)
                .font(.system(size: 11.5))
                .foregroundStyle(.primary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                SettingsLink {
                    Text(L10n.tr("ai.error.open_settings"))
                        .font(.system(size: 11.5, weight: .medium))
                }
                .buttonStyle(.link)

                Spacer()

                Button(L10n.tr("ai.action.retry")) {
                    ai.startGeneration(in: session)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(10)
        .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(Color.orange.opacity(0.28), lineWidth: 0.8)
        )
    }

    // MARK: - 3D. Full-Height Review & Diff Inspector

    @ViewBuilder
    private var reviewWorkspaceSection: some View {
        // Multi-turn history trail
        if ai.turnHistoryLabels.count > 1 {
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.tr("ai.sidebar.session_turns", ai.turnHistoryLabels.count))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.tertiary)
                ForEach(Array(ai.turnHistoryLabels.enumerated()), id: \.offset) { idx, label in
                    HStack(alignment: .top, spacing: 5) {
                        Text("\(idx + 1).")
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(.tertiary)
                        Text(label)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 8))
        }

        if ai.hasStaleBaseline(for: session.markdownText) {
            staleBaselineCard
        }

        if ai.scenario == .smartDiagram, let diag = ai.diagramOutput {
            diagramReviewCards(diag: diag)
        } else if let plan = ai.diffPlan {
            markdownDiffCards(plan: plan)
        }
    }

    private func diagramReviewCards(diag: AIDiagramParsedOutput) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            // AI recommendation & offline calibration card
            VStack(alignment: .leading, spacing: 6) {
                if !diag.reason.isEmpty {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "lightbulb.fill")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.yellow)
                            .padding(.top, 1)
                        Text(diag.reason)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if ai.didSelfHealDiagram {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 10.5))
                        Text(L10n.tr("ai.diagram.self_healed_badge"))
                            .font(.system(size: 10.5, weight: .medium))
                    }
                    .foregroundStyle(.green)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.accentColor.opacity(0.07), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            // 1-Click Diagram Type Switcher
            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.tr("ai.diagram.switch_style_label"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)

                VStack(alignment: .leading, spacing: 5) {
                    diagramStyleSwitchButton(
                        choice: diag.recommendedChoice,
                        isCurrent: ai.diagramChoice == diag.recommendedChoice,
                        isRecommended: true
                    )
                    ForEach(diag.alternativeChoices) { alt in
                        diagramStyleSwitchButton(
                            choice: alt,
                            isCurrent: ai.diagramChoice == alt,
                            isRecommended: false
                        )
                    }
                }
            }

            // Generated diagram code card
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(diag.fenceLanguage.uppercased())
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(diag.fencedMarkdown, forType: .string)
                        session.showToast(L10n.tr("toast.copied_clipboard"))
                    } label: {
                        Label(L10n.tr("preview.copy"), systemImage: "doc.on.doc")
                            .font(.system(size: 11))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                }

                Text(diag.diagramCode)
                    .font(.system(size: 11, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(9)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color(nsColor: .textBackgroundColor))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .stroke(Color.primary.opacity(0.10), lineWidth: 0.8)
                    )
            }
        }
    }

    private func diagramStyleSwitchButton(choice: AIDiagramChoice, isCurrent: Bool, isRecommended: Bool) -> some View {
        Button {
            ai.switchDiagramChoice(choice, in: session)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: isCurrent ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 11.5))
                Text(isRecommended
                     ? L10n.tr("ai.diagram.recommended_pill", choice.displayName)
                     : L10n.tr("ai.diagram.try_pill", choice.displayName))
                    .font(.system(size: 11.5, weight: isCurrent ? .semibold : .regular))
                Spacer()
                Text(choice.fenceLanguage)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.tertiary)
            }
            .foregroundStyle(isCurrent ? Color.accentColor : .primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isCurrent ? Color.accentColor.opacity(0.13) : Color.primary.opacity(0.04))
            )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func markdownDiffCards(plan: AIDiffPlan) -> some View {
        if !plan.hasChanges {
            HStack(spacing: 7) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .font(.system(size: 14))
                Text(L10n.tr("ai.review.no_changes_needed"))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.green.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
        } else {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(L10n.tr("ai.review.hunk_summary", plan.acceptedHunkCount, plan.hunks.count))
                        .font(.system(size: 11.5, weight: .semibold))

                    Spacer()

                    if plan.hunks.count > 1 {
                        Button {
                            ai.stepHunk(delta: -1, in: session)
                        } label: {
                            Image(systemName: "chevron.up")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)

                        Button {
                            ai.stepHunk(delta: 1, in: session)
                        } label: {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                }

                if plan.hunks.count > 1 {
                    HStack(spacing: 10) {
                        Button(L10n.tr("ai.review.select_all")) {
                            ai.setAllHunks(accepted: true, in: session)
                        }
                        .buttonStyle(.link)
                        .font(.system(size: 11))

                        Button(L10n.tr("ai.review.keep_all_original")) {
                            ai.setAllHunks(accepted: false, in: session)
                        }
                        .buttonStyle(.link)
                        .font(.system(size: 11))

                        Spacer()
                    }
                }

                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(plan.hunks.enumerated()), id: \.element.id) { idx, hunk in
                        hunkCard(hunk: hunk, isFocused: idx == ai.activeHunkIndex) {
                            ai.focusHunk(at: idx, in: session)
                        } onToggle: {
                            ai.toggleHunk(id: hunk.id, in: session)
                        }
                    }
                }
            }
        }
    }

    private func hunkCard(
        hunk: AIDiffHunk,
        isFocused: Bool,
        onSelect: @escaping () -> Void,
        onToggle: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Button(action: onSelect) {
                    HStack(spacing: 5) {
                        Text("#\(hunk.displayNumber)")
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(isFocused ? Color.accentColor : .secondary)
                        Text(hunk.summaryLineRangeText)
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)

                Spacer()

                Button(action: onToggle) {
                    HStack(spacing: 4) {
                        Image(systemName: hunk.isAccepted ? "checkmark.circle.fill" : "arrow.uturn.backward.circle")
                            .font(.system(size: 10.5))
                        Text(hunk.isAccepted ? L10n.tr("ai.hunk.accepted") : L10n.tr("ai.hunk.keep_original"))
                            .font(.system(size: 10.5, weight: .medium))
                    }
                    .foregroundStyle(hunk.isAccepted ? Color.green : .secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(
                        Capsule()
                            .fill(hunk.isAccepted ? Color.green.opacity(0.13) : Color.primary.opacity(0.06))
                    )
                }
                .buttonStyle(.plain)
            }

            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(hunk.originalLines.prefix(5).enumerated()), id: \.offset) { _, line in
                    Text("− " + line)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Color.red.opacity(0.88))
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Color.red.opacity(0.07), in: RoundedRectangle(cornerRadius: 4))
                }
                if hunk.originalLines.count > 5 {
                    Text(L10n.tr("ai.hunk.more_removed", hunk.originalLines.count - 5))
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                        .padding(.leading, 6)
                }

                ForEach(Array(hunk.proposedLines.prefix(7).enumerated()), id: \.offset) { _, line in
                    Text("+ " + line)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(hunk.isAccepted ? Color.green.opacity(0.95) : .secondary)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background((hunk.isAccepted ? Color.green : Color.gray).opacity(0.08), in: RoundedRectangle(cornerRadius: 4))
                }
                if hunk.proposedLines.count > 7 {
                    Text(L10n.tr("ai.hunk.more_added", hunk.proposedLines.count - 7))
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                        .padding(.leading, 6)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onSelect)
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(nsColor: .textBackgroundColor).opacity(0.88))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(isFocused ? Color.accentColor.opacity(0.58) : Color.primary.opacity(0.10), lineWidth: isFocused ? 1.2 : 0.8)
        )
    }

    private var staleBaselineCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: "exclamationmark.circle.fill")
                    .foregroundStyle(.orange)
                    .font(.system(size: 12))
                Text(L10n.tr("ai.error.doc_modified_during_review"))
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button(L10n.tr("ai.action.copy_result")) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(ai.currentTransformedSliceText, forType: .string)
                session.showToast(L10n.tr("toast.copied_clipboard"))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(8)
        .background(Color.orange.opacity(0.09), in: RoundedRectangle(cornerRadius: 8))
    }

    // MARK: - 4. Pinned Bottom Multi-Line Composer & Commit Dock

    private func bottomComposerDock(inspection: AIDocumentInspection, bindableAI: AIStudioController) -> some View {
        @Bindable var b = bindableAI
        let isReviewing = (ai.phase == .reviewing)

        return VStack(alignment: .leading, spacing: 9) {
            // Multi-line comfortable input (initial prompt OR stateful multi-turn follow-up!)
            HStack(alignment: .bottom, spacing: 6) {
                TextField(
                    isReviewing ? L10n.tr("ai.review.followup_placeholder") : promptPlaceholder(inspection: inspection),
                    text: isReviewing ? $b.followUpInstruction : $b.customInstruction,
                    axis: .vertical
                )
                .lineLimit(1...4)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .disabled(ai.phase == .running)
                .onSubmit {
                    if isReviewing {
                        ai.startGeneration(in: session, isFollowUp: true)
                    } else if ai.phase != .running {
                        ai.startGeneration(in: session)
                    }
                }

                if isReviewing && !ai.followUpInstruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button(L10n.tr("ai.review.refine_btn")) {
                        ai.startGeneration(in: session, isFollowUp: true)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(nsColor: .textBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Color.primary.opacity(0.13), lineWidth: 0.8)
            )

            // Action row
            if isReviewing {
                commitActionButtons
            } else {
                Button {
                    ai.startGeneration(in: session)
                } label: {
                    HStack {
                        Spacer()
                        Image(systemName: "sparkles")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text(primaryRunButtonTitle(inspection: inspection))
                            .font(.system(size: 12.5, weight: .semibold))
                        Spacer()
                    }
                    .padding(.vertical, 3)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
                .disabled(ai.phase == .running)
                .keyboardShortcut(.return, modifiers: [.command])
            }
        }
    }

    private func promptPlaceholder(inspection: AIDocumentInspection) -> String {
        switch ai.scenario {
        case .smartDiagram:
            if ai.pendingDiagramSyntaxError != nil {
                return L10n.tr("ai.prompt.repair_optional")
            }
            if ai.scopeKind == .currentDiagram {
                return L10n.tr("ai.prompt.diagram_modify")
            }
            if ai.scopeKind == .cursorInsert {
                return L10n.tr("ai.prompt.diagram_from_scratch")
            }
            return L10n.tr("ai.prompt.diagram_from_prose")
        case .relayout:
            return L10n.tr("ai.prompt.relayout_optional")
        case .polish:
            return L10n.tr("ai.prompt.polish_optional")
        case .translate:
            return L10n.tr("ai.prompt.translate_optional")
        }
    }

    private func primaryRunButtonTitle(inspection: AIDocumentInspection) -> String {
        switch ai.scenario {
        case .relayout:
            return L10n.tr("ai.run.relayout")
        case .smartDiagram:
            if ai.pendingDiagramSyntaxError != nil {
                return L10n.tr("ai.run.repair_diagram")
            }
            if ai.scopeKind == .currentDiagram {
                return L10n.tr("ai.run.update_diagram")
            }
            return L10n.tr("ai.run.smart_diagram")
        case .polish:
            return L10n.tr("ai.run.polish")
        case .translate:
            return L10n.tr("ai.run.translate")
        }
    }

    @ViewBuilder
    private var commitActionButtons: some View {
        let isStale = ai.hasStaleBaseline(for: session.markdownText)
        let noAccepted = (ai.scenario != .smartDiagram) && ((ai.diffPlan?.acceptedHunkCount ?? 0) == 0)

        VStack(spacing: 6) {
            if ai.scenario == .translate {
                if ai.scopeKind == .selection {
                    HStack(spacing: 6) {
                        Button(L10n.tr("ai.action.discard")) {
                            ai.discardReview(in: session, keepBarOpen: true)
                        }
                        Button(L10n.tr("ai.commit.insert_bilingual")) {
                            ai.insertTranslationBelowSelection(in: session)
                        }
                        .disabled(isStale || noAccepted)

                        Spacer(minLength: 0)

                        Button(L10n.tr("ai.commit.replace_selection")) {
                            ai.applyAcceptedChanges(in: session)
                        }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.return, modifiers: [.command])
                        .disabled(isStale || noAccepted)
                    }
                } else {
                    HStack(spacing: 6) {
                        Button(L10n.tr("ai.action.discard")) {
                            ai.discardReview(in: session, keepBarOpen: true)
                        }
                        Button(L10n.tr("ai.commit.replace_current_doc")) {
                            ai.applyAcceptedChanges(in: session)
                        }
                        .disabled(isStale || noAccepted)

                        Spacer(minLength: 0)

                        Button(L10n.tr("ai.commit.save_new_translation", ai.suggestedTranslatedFilenamePreview)) {
                            ai.saveTranslationAsNewDocument(in: session, onOpenNewWindow: onOpenNewMarkdown)
                        }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.return, modifiers: [.command])
                        .disabled(noAccepted)
                    }
                }
            } else if ai.scenario == .smartDiagram && ai.isDiagramInsertedBelowSource {
                HStack(spacing: 6) {
                    Button(L10n.tr("ai.action.discard")) {
                        ai.discardReview(in: session, keepBarOpen: true)
                    }
                    if ai.scopeKind == .selection {
                        Button(L10n.tr("ai.commit.replace_selection")) {
                            ai.applyAcceptedChanges(in: session, forceReplaceProseWithDiagram: true)
                        }
                        .disabled(isStale)
                    }
                    Spacer(minLength: 0)
                    Button(L10n.tr("ai.commit.insert_diagram_below")) {
                        ai.applyAcceptedChanges(in: session)
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.return, modifiers: [.command])
                    .disabled(isStale)
                }
            } else {
                HStack(spacing: 6) {
                    Button(L10n.tr("ai.action.discard")) {
                        ai.discardReview(in: session, keepBarOpen: true)
                    }
                    Spacer()
                    Button(ai.scenario == .smartDiagram && ai.scopeKind == .cursorInsert
                           ? L10n.tr("ai.commit.insert_at_cursor")
                           : L10n.tr("ai.commit.apply_changes")) {
                        ai.applyAcceptedChanges(in: session)
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.return, modifiers: [.command])
                    .disabled(isStale || noAccepted)
                }
            }
        }
    }
}

@MainActor
private final class ResizeDragState {
    var dragStartWidth: Double? = nil
}

/// Draggable vertical divider for resizing the Right-Side AI Assistant Sidebar.
public struct AISidebarResizeDivider: View {
    @Binding public var width: Double
    @StateObject private var dragHolder = ObservableHolder { ResizeDragState() }

    public init(width: Binding<Double>) {
        self._width = width
    }

    public var body: some View {
        ZStack {
            Rectangle()
                .fill(Color(nsColor: .separatorColor))
                .frame(width: 1)
            Color.clear
                .frame(width: 7)
                .contentShape(Rectangle())
        }
        .frame(width: 7)
        .frame(maxHeight: .infinity)
        .onHover { inside in
            if inside {
                NSCursor.resizeLeftRight.push()
            } else {
                NSCursor.pop()
            }
        }
        .gesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { val in
                    let state = dragHolder.value
                    let base = state.dragStartWidth ?? width
                    if state.dragStartWidth == nil {
                        state.dragStartWidth = base
                    }
                    let proposed = base - Double(val.translation.width)
                    width = min(500.0, max(300.0, proposed))
                }
                .onEnded { _ in
                    dragHolder.value.dragStartWidth = nil
                }
        )
    }
}
