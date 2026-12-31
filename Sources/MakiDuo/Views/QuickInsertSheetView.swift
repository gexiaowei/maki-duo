import MakiDuoCore
import Observation
import SwiftUI

@Observable
@MainActor
final class QuickInsertLocalState {
    var query: String = ""
    var selectedID: String = DiagramTemplates.all.first?.id ?? ""
}

public struct QuickInsertSheetView: View {
    public var session: DocumentSession
    @Environment(\.dismiss) private var dismiss
    @StateObject private var localHolder = ObservableHolder { QuickInsertLocalState() }

    public init(session: DocumentSession) {
        self.session = session
    }

    private var local: QuickInsertLocalState { localHolder.value }

    private var filteredTemplates: [DiagramTemplate] {
        let q = local.query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return DiagramTemplates.all }
        return DiagramTemplates.all.filter {
            $0.title.lowercased().contains(q) ||
            $0.engineBadge.lowercased().contains(q) ||
            $0.category.lowercased().contains(q)
        }
    }

    private var activeTemplate: DiagramTemplate? {
        filteredTemplates.first(where: { $0.id == local.selectedID }) ?? filteredTemplates.first
    }

    public var body: some View {
        @Bindable var bindableLocal = local
        let _ = AppSettingsStore.shared.languageRevision
        VStack(spacing: 0) {
            HStack(spacing: 9) {
                Image(systemName: "magnifyingglass")
                    .symbolRenderingMode(.monochrome)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField(L10n.tr("quick_insert.search_placeholder"), text: $bindableLocal.query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5))
                    .onSubmit {
                        insertSelected()
                    }
                if !local.query.isEmpty {
                    Button {
                        local.query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .symbolRenderingMode(.monochrome)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Button(L10n.tr("common.cancel")) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(.bar)

            Divider()

            HStack(spacing: 0) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 3) {
                        if AppSettingsStore.shared.aiConfig.isEnabled {
                            Button {
                                dismiss()
                                Task { @MainActor in
                                    await Task.yield()
                                    session.aiStudio.present(in: session, preferredScenario: .smartDiagram)
                                }
                            } label: {
                                HStack(spacing: 9) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .fill(Color.accentColor.opacity(0.15))
                                        MakiIconImage(.actionAI, size: 15.5)
                                    }
                                    .frame(width: 25, height: 25)

                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(L10n.tr("quick_insert.ai_smart_diagram"))
                                            .font(.system(size: 12.5, weight: .semibold))
                                            .foregroundStyle(Color.accentColor)
                                        Text(L10n.tr("quick_insert.ai_smart_diagram_sub"))
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(Color.accentColor.opacity(0.08))
                                )
                            }
                            .buttonStyle(.plain)
                            .padding(.bottom, 4)
                        }

                        ForEach(filteredTemplates) { item in
                            templateRow(item)
                        }
                    }
                    .padding(10)
                }
                .frame(width: 285)

                Divider()

                if let tpl = activeTemplate {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tpl.title)
                                    .font(.system(size: 13.5, weight: .semibold))
                                Text("\(tpl.category) · \(tpl.engineBadge)")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button(L10n.tr("common.insert")) {
                                insertSelected()
                            }
                            .buttonStyle(.borderedProminent)
                            .keyboardShortcut(.defaultAction)
                        }

                        ScrollView {
                            Text(tpl.snippet)
                                .font(.system(size: 12, design: .monospaced))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                        }
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color(nsColor: .textBackgroundColor))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(Color(nsColor: .separatorColor), lineWidth: 0.8)
                        )
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Text(L10n.tr("quick_insert.no_matches"))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .frame(width: 660, height: 390)
    }

    @ViewBuilder
    private func templateRow(_ item: DiagramTemplate) -> some View {
        let isSel = (activeTemplate?.id == item.id)
        HStack(spacing: 9) {
            ZStack {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isSel ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.045))
                MakiIconImage(templateCustomIcon(for: item), size: 15.5)
            }
            .frame(width: 25, height: 25)

            Text(item.title)
                .font(.system(size: 12.5, weight: isSel ? .semibold : .regular))
                .lineLimit(1)

            Spacer()

            Text(item.engineBadge)
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(.quaternary, in: Capsule())
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(isSel ? Color.accentColor.opacity(0.14) : Color.clear)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            local.selectedID = item.id
        }
        .onTapGesture(count: 2) {
            local.selectedID = item.id
            insertSelected()
        }
    }

    private func templateCustomIcon(for item: DiagramTemplate) -> MakiIconName {
        switch item.engineBadge {
        case "Mermaid", "Graphviz DOT", "PlantUML":
            return .tabEngines
        case "Nomnoml", "Markmap":
            return .modeSplit
        case "Diff", "KaTeX":
            return .modeSource
        default:
            return .docMarkdown
        }
    }

    private func insertSelected() {
        guard let tpl = activeTemplate else { return }
        session.dispatchEditorAction(.insertSnippet(tpl.snippet))
        dismiss()
    }
}
