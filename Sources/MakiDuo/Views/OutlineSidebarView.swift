import Combine
import MakiDuoCore
import Observation
import SwiftUI

/// Lifecycle holder bridging `@StateObject` ownership with `@Observable` models (avoids macOS 27 CLT missing `libSwiftUIMacros.dylib`)
@MainActor
public final class ObservableHolder<Value>: ObservableObject {
    public let value: Value
    public init(_ makeValue: () -> Value) {
        self.value = makeValue()
    }
}

@Observable
@MainActor
final class OutlineViewLocalState {
    var filterText: String = ""
    var collapsedSectionIDs: Set<String> = []
    var diagnosticSeverityFilter: DiagnosticSeverity? = nil
}

public struct OutlineSidebarView: View {
    public var session: DocumentSession
    @Bindable private var settings = AppSettingsStore.shared
    @StateObject private var localHolder = ObservableHolder { OutlineViewLocalState() }

    public init(session: DocumentSession) {
        self.session = session
    }

    private var local: OutlineViewLocalState { localHolder.value }

    private var filteredItems: [OutlineItem] {
        let items = session.analysis.outline
        let q = local.filterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty {
            var result: [OutlineItem] = []
            var collapsedBelowLevel: Int? = nil
            for item in items {
                if let cLevel = collapsedBelowLevel {
                    if item.level > cLevel {
                        continue
                    } else {
                        collapsedBelowLevel = nil
                    }
                }
                result.append(item)
                if item.level <= 2 && local.collapsedSectionIDs.contains(item.id) {
                    collapsedBelowLevel = item.level
                }
            }
            return result
        }
        return items.filter { $0.title.lowercased().contains(q) }
    }

    private func hasChildren(_ item: OutlineItem) -> Bool {
        guard item.level <= 2,
              let idx = session.analysis.outline.firstIndex(of: item),
              idx + 1 < session.analysis.outline.count else { return false }
        return session.analysis.outline[idx + 1].level > item.level
    }

    private var filteredDiagnostics: [MarkdownDiagnostic] {
        let all = session.lintReport.diagnostics
        guard let filter = local.diagnosticSeverityFilter else { return all }
        return all.filter { $0.severity == filter }
    }

    public var body: some View {
        let _ = settings.languageRevision
        VStack(alignment: .leading, spacing: 6) {
            // Sidebar mode switcher: Outline | Syntax Check
            sidebarTabSwitcher
                .padding(.horizontal, 10)
                .padding(.top, 8)

            if session.sidebarTab == .outline {
                outlineContent
            } else {
                diagnosticsContent
            }
        }
        .frame(minWidth: 195, idealWidth: 230, maxWidth: 300)
    }

    private var sidebarTabSwitcher: some View {
        let diagCount = session.lintReport.diagnostics.count
        let errCount = session.lintReport.errorCount
        return HStack(spacing: 4) {
            sidebarTabButton(.outline, title: L10n.tr("sidebar.tab.outline"), badgeCount: 0, hasError: false)
            sidebarTabButton(.diagnostics, title: L10n.tr("sidebar.tab.diagnostics"), badgeCount: diagCount, hasError: errCount > 0)
        }
        .padding(3)
        .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func sidebarTabButton(
        _ tab: DocumentSession.SidebarTab,
        title: String,
        badgeCount: Int,
        hasError: Bool
    ) -> some View {
        let isSel = (session.sidebarTab == tab)
        return Button {
            session.sidebarTab = tab
            if tab == .diagnostics {
                session.runLintNow()
            }
        } label: {
            HStack(spacing: 5) {
                Text(title)
                    .font(.system(size: 11.5, weight: isSel ? .semibold : .medium))
                if badgeCount > 0 {
                    Text("\(badgeCount)")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(hasError ? Color.red : Color.orange, in: Capsule())
                }
            }
            .foregroundStyle(isSel ? .primary : .secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isSel ? Color(nsColor: .controlBackgroundColor) : Color.clear)
            )
            .shadow(color: isSel ? Color.black.opacity(0.07) : .clear, radius: 1.5, y: 0.5)
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var outlineContent: some View {
        @Bindable var bindableLocal = local
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            TextField(L10n.tr("sidebar.outline.filter_placeholder"), text: $bindableLocal.filterText)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
            if !local.filterText.isEmpty {
                Button {
                    local.filterText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .padding(.horizontal, 10)

        HStack(spacing: 6) {
            MakiIconImage(.navSidebar, size: 14)
            Text(L10n.tr("sidebar.tab.outline"))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            Spacer()
            Text(L10n.tr("sidebar.outline.sections_count", session.analysis.outline.count))
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 12)
        .padding(.top, 2)

        if session.analysis.outline.isEmpty {
            VStack(spacing: 8) {
                MakiIconImage(.navSidebar, size: 26)
                    .opacity(0.75)
                Text(L10n.tr("sidebar.outline.empty_hint"))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(filteredItems) { item in
                            outlineRow(for: item)
                                .id(item.id)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 14)
                }
                .onChange(of: session.activeOutlineID) { _, newID in
                    if let newID {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            proxy.scrollTo(newID, anchor: .center)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var diagnosticsContent: some View {
        let report = session.lintReport

        // Action strip
        HStack(spacing: 6) {
            Button {
                session.formatDocument()
            } label: {
                MakiIconImage(.actionFormat, size: 14)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help(settings.helpText(L10n.tr("sidebar.diagnostics.format_tooltip"), action: .formatDocument))
            .accessibilityLabel(L10n.tr("sidebar.diagnostics.format_tooltip"))

            if report.fixableCount > 0 {
                Button {
                    session.fixAllDiagnostics()
                } label: {
                    HStack(spacing: 4) {
                        MakiIconImage(.actionAutofix, size: 12)
                        Text(L10n.tr("sidebar.diagnostics.fix_button", report.fixableCount))
                            .font(.system(size: 11, weight: .medium))
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .help(settings.helpText(L10n.tr("sidebar.diagnostics.fix_tooltip"), action: .fixAllDiagnostics))
            }

            Spacer()

            Button {
                session.runLintNow(announceResult: true)
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11, weight: .medium))
            }
            .buttonStyle(.borderless)
            .help(L10n.tr("sidebar.diagnostics.rerun_tooltip"))
        }
        .padding(.horizontal, 10)
        .padding(.top, 2)

        // Severity filter chips
        HStack(spacing: 4) {
            severityChip(nil, label: L10n.tr("common.all"), count: report.diagnostics.count)
            severityChip(.error, label: L10n.tr("lint.severity.error"), count: report.errorCount)
            severityChip(.warning, label: L10n.tr("lint.severity.warning"), count: report.warningCount)
            if report.infoCount > 0 {
                severityChip(.info, label: L10n.tr("lint.severity.info"), count: report.infoCount)
            }
        }
        .padding(.horizontal, 10)

        if !settings.lintOptions.enabled {
            VStack(spacing: 10) {
                Image(systemName: "pause.circle")
                    .font(.system(size: 24))
                    .foregroundStyle(.secondary)
                Text(L10n.tr("sidebar.diagnostics.disabled_title"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                Button(L10n.tr("sidebar.diagnostics.enable_button")) {
                    settings.lintOptions.enabled = true
                    session.runLintNow()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if filteredDiagnostics.isEmpty {
            VStack(spacing: 8) {
                MakiIconImage(.actionLint, size: 28)
                Text(report.isEmpty ? L10n.tr("sidebar.diagnostics.passed_title") : L10n.tr("sidebar.diagnostics.filter_empty"))
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.secondary)
                if report.isEmpty {
                    Text(L10n.tr("sidebar.diagnostics.passed_subtitle"))
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 12)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6) {
                    ForEach(filteredDiagnostics) { diag in
                        diagnosticCard(diag)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
            }
        }
    }

    private func severityChip(_ severity: DiagnosticSeverity?, label: String, count: Int) -> some View {
        let isSel = (local.diagnosticSeverityFilter == severity)
        return Button {
            local.diagnosticSeverityFilter = severity
        } label: {
            Text("\(label)\(count > 0 ? " \(count)" : "")")
                .font(.system(size: 10.5, weight: isSel ? .semibold : .regular))
                .foregroundStyle(isSel ? Color.accentColor : .secondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(
                    Capsule(style: .continuous)
                        .fill(isSel ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.05))
                )
        }
        .buttonStyle(.plain)
    }

    private func diagnosticCard(_ diag: MarkdownDiagnostic) -> some View {
        let tint: Color = {
            switch diag.severity {
            case .error: return .red
            case .warning: return .orange
            case .info: return .blue
            }
        }()
        let symbol: String = {
            switch diag.severity {
            case .error: return "xmark.circle.fill"
            case .warning: return "exclamationmark.triangle.fill"
            case .info: return "info.circle.fill"
            }
        }()

        return VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 11.5))
                    .foregroundStyle(tint)
                    .padding(.top, 1)

                Text(diag.message)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 0)
            }

            HStack(spacing: 6) {
                Text(L10n.tr("sidebar.diagnostics.line_rule", diag.line, diag.ruleID.displayName))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Spacer()

                if diag.isAutoFixable {
                    Button(diag.fixTitle ?? L10n.tr("sidebar.diagnostics.fix_short")) {
                        session.applyDiagnosticFix(diag)
                    }
                    .font(.system(size: 10.5, weight: .medium))
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(tint.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(tint.opacity(0.18), lineWidth: 0.7)
        )
        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .onTapGesture {
            session.jumpToDiagnostic(diag)
        }
    }

    @ViewBuilder
    private func outlineRow(for item: OutlineItem) -> some View {
        let isSelected = (session.activeOutlineID == item.id)
        let indentLevel = min(2, max(0, item.level - 1))
        HStack(spacing: 5) {
            if local.filterText.isEmpty && hasChildren(item) {
                Button {
                    if local.collapsedSectionIDs.contains(item.id) {
                        local.collapsedSectionIDs.remove(item.id)
                    } else {
                        local.collapsedSectionIDs.insert(item.id)
                    }
                } label: {
                    Image(systemName: local.collapsedSectionIDs.contains(item.id) ? "chevron.right" : "chevron.down")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 12, height: 12)
                }
                .buttonStyle(.plain)
            } else {
                Spacer().frame(width: 12)
            }

            Text(item.title)
                .font(.system(
                    size: item.level == 1 ? 12.5 : 12,
                    weight: isSelected ? .semibold : (item.level == 1 ? .medium : .regular)
                ))
                .foregroundStyle(isSelected ? Color.accentColor : (item.level <= 2 ? Color.primary : Color.secondary))
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 0)
        }
        .padding(.leading, CGFloat(indentLevel) * 12 + 6)
        .padding(.trailing, 8)
        .padding(.vertical, 5.5)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(isSelected ? Color.accentColor.opacity(0.14) : Color.clear)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            session.jumpToOutlineItem(item)
        }
    }
}
