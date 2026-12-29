import AppKit
import MakiDuoCore
import Observation
import SwiftUI

@Observable
@MainActor
final class TableEditorLocalState {
    var table: MarkdownTable
    var showMarkdownPreview: Bool = false
    var statusBanner: String?

    init(table: MarkdownTable) {
        self.table = table
    }
}

public struct TableEditorSheetView: View {
    public let context: DocumentSession.TableEditorContext
    public let onCommit: (MarkdownTable) -> Void

    @Environment(\.dismiss) private var dismiss
    @StateObject private var localHolder: ObservableHolder<TableEditorLocalState>

    public init(
        context: DocumentSession.TableEditorContext,
        onCommit: @escaping (MarkdownTable) -> Void
    ) {
        self.context = context
        self.onCommit = onCommit
        let initialTable = context.table
        _localHolder = StateObject(wrappedValue: ObservableHolder { TableEditorLocalState(table: initialTable) })
    }

    private var local: TableEditorLocalState { localHolder.value }
    private var table: MarkdownTable { local.table }

    public var body: some View {
        let _ = AppSettingsStore.shared.languageRevision
        VStack(spacing: 0) {
            headerBar
            Divider()
            toolbarRow
            Divider()

            ScrollView([.horizontal, .vertical]) {
                gridContent
                    .padding(16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: .textBackgroundColor))

            if local.showMarkdownPreview {
                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    Text(L10n.tr("table_editor.markdown_preview"))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                    ScrollView([.horizontal, .vertical]) {
                        Text(MarkdownTableEngine.serialize(table, alignColumns: true))
                            .font(.system(size: 11.5, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(height: 110)
                    .padding(8)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color(nsColor: .controlBackgroundColor))
                    )
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.bar)
            }

            Divider()
            footerBar
        }
        .frame(minWidth: 720, idealWidth: 820, minHeight: 460, idealHeight: 540)
    }

    // MARK: - Top Header

    private var headerBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(context.isEditingExisting ? L10n.tr("table_editor.title_edit") : L10n.tr("table_editor.title_insert"))
                    .font(.system(size: 14, weight: .semibold))
                Text(L10n.tr("table_editor.subtitle"))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(L10n.tr("table_editor.dimensions", table.rowCount, table.columnCount))
                .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.primary.opacity(0.06), in: Capsule())
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.bar)
    }

    // MARK: - Grid Toolbar

    private var toolbarRow: some View {
        @Bindable var bindableLocal = local
        return HStack(spacing: 10) {
            HStack(spacing: 4) {
                Button {
                    local.table.addRow()
                } label: {
                    Label(L10n.tr("table_editor.add_row"), systemImage: "plus.rectangle.on.rectangle")
                }
                Button {
                    local.table.addColumn()
                } label: {
                    Label(L10n.tr("table_editor.add_col"), systemImage: "rectangle.badge.plus")
                }
            }
            .controlSize(.small)

            Divider().frame(height: 16)

            Button {
                importFromClipboard()
            } label: {
                Label(L10n.tr("table_editor.import_clipboard"), systemImage: "doc.on.clipboard")
            }
            .controlSize(.small)

            Spacer()

            if let banner = local.statusBanner {
                Text(banner)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Toggle(L10n.tr("table_editor.preview_source"), isOn: $bindableLocal.showMarkdownPreview)
                .toggleStyle(.switch)
                .controlSize(.mini)
                .font(.system(size: 11.5))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    // MARK: - Editable Table Grid

    private var gridContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header Row + Column Controls
            HStack(spacing: 0) {
                Text("#")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 60)
                    .background(Color(nsColor: .controlBackgroundColor))
                    .overlay(Rectangle().stroke(Color(nsColor: .separatorColor), lineWidth: 0.5))

                ForEach(0..<table.columnCount, id: \.self) { colIdx in
                    VStack(spacing: 4) {
                        HStack(spacing: 4) {
                            alignmentButton(.left, icon: "text.alignleft", colIdx: colIdx)
                            alignmentButton(.center, icon: "text.aligncenter", colIdx: colIdx)
                            alignmentButton(.right, icon: "text.alignright", colIdx: colIdx)
                            Spacer()
                            Button {
                                local.table.addColumn(at: colIdx + 1)
                            } label: {
                                Image(systemName: "plus")
                                    .font(.system(size: 10, weight: .semibold))
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                            .help(L10n.tr("table_editor.insert_col_right"))

                            Button {
                                local.table.removeColumn(at: colIdx)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 10))
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(table.columnCount > 1 ? Color.secondary : Color.secondary.opacity(0.3))
                            .disabled(table.columnCount <= 1)
                            .help(L10n.tr("table_editor.delete_col"))
                        }
                        .padding(.horizontal, 6)
                        .padding(.top, 4)

                        TextField(L10n.tr("table_editor.header_placeholder", colIdx + 1), text: headerBinding(colIdx))
                            .textFieldStyle(.plain)
                            .font(.system(size: 12.5, weight: .semibold))
                            .multilineTextAlignment(textAlignment(for: table.alignments[colIdx]))
                            .padding(.horizontal, 8)
                            .padding(.bottom, 6)
                    }
                    .frame(width: 156, height: 60)
                    .background(Color(nsColor: .controlBackgroundColor))
                    .overlay(Rectangle().stroke(Color(nsColor: .separatorColor), lineWidth: 0.5))
                }

                Text(L10n.tr("table_editor.actions_col"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 98, height: 60)
                    .background(Color(nsColor: .controlBackgroundColor))
                    .overlay(Rectangle().stroke(Color(nsColor: .separatorColor), lineWidth: 0.5))
            }

            // Body Rows
            ForEach(0..<table.rowCount, id: \.self) { rowIdx in
                HStack(spacing: 0) {
                    Text("\(rowIdx + 1)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 34)
                        .background(rowIdx % 2 == 1 ? Color.primary.opacity(0.025) : Color.clear)
                        .overlay(Rectangle().stroke(Color(nsColor: .separatorColor), lineWidth: 0.5))

                    ForEach(0..<table.columnCount, id: \.self) { colIdx in
                        TextField("", text: cellBinding(row: rowIdx, col: colIdx))
                            .textFieldStyle(.plain)
                            .font(.system(size: 12.5))
                            .multilineTextAlignment(textAlignment(for: table.alignments[colIdx]))
                            .padding(.horizontal, 8)
                            .frame(width: 156, height: 34)
                            .background(rowIdx % 2 == 1 ? Color.primary.opacity(0.025) : Color.clear)
                            .overlay(Rectangle().stroke(Color(nsColor: .separatorColor), lineWidth: 0.5))
                    }

                    HStack(spacing: 6) {
                        Button {
                            local.table.moveRow(from: rowIdx, to: rowIdx - 1)
                        } label: {
                            Image(systemName: "arrow.up")
                                .font(.system(size: 10.5))
                        }
                        .buttonStyle(.plain)
                        .disabled(rowIdx == 0)
                        .foregroundStyle(rowIdx == 0 ? Color.secondary.opacity(0.3) : Color.secondary)
                        .help(L10n.tr("table_editor.move_row_up"))

                        Button {
                            local.table.moveRow(from: rowIdx, to: rowIdx + 1)
                        } label: {
                            Image(systemName: "arrow.down")
                                .font(.system(size: 10.5))
                        }
                        .buttonStyle(.plain)
                        .disabled(rowIdx >= table.rowCount - 1)
                        .foregroundStyle(rowIdx >= table.rowCount - 1 ? Color.secondary.opacity(0.3) : Color.secondary)
                        .help(L10n.tr("table_editor.move_row_down"))

                        Button {
                            local.table.addRow(at: rowIdx + 1)
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 10.5))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .help(L10n.tr("table_editor.insert_row_below"))

                        Button {
                            local.table.removeRow(at: rowIdx)
                        } label: {
                            Image(systemName: "minus.circle")
                                .font(.system(size: 11))
                        }
                        .buttonStyle(.plain)
                        .disabled(table.rowCount <= 1)
                        .foregroundStyle(table.rowCount > 1 ? Color.red.opacity(0.75) : Color.secondary.opacity(0.3))
                        .help(L10n.tr("table_editor.delete_row"))
                    }
                    .frame(width: 98, height: 34)
                    .background(rowIdx % 2 == 1 ? Color.primary.opacity(0.025) : Color.clear)
                    .overlay(Rectangle().stroke(Color(nsColor: .separatorColor), lineWidth: 0.5))
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color(nsColor: .separatorColor), lineWidth: 1)
        )
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack {
            Button(L10n.tr("table_editor.reset_3x3")) {
                local.table = .blank(columns: 3, rows: 3)
                local.statusBanner = L10n.tr("table_editor.reset_banner")
            }
            .controlSize(.regular)

            Spacer()

            Button(L10n.tr("common.cancel")) {
                dismiss()
            }
            .keyboardShortcut(.cancelAction)

            Button(context.isEditingExisting ? L10n.tr("table_editor.apply") : L10n.tr("table_editor.title_insert")) {
                onCommit(local.table)
                dismiss()
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.bar)
    }

    // MARK: - Bindings & Helpers

    private func headerBinding(_ col: Int) -> Binding<String> {
        Binding(
            get: { col < local.table.headers.count ? local.table.headers[col] : "" },
            set: { newValue in
                if col < local.table.headers.count {
                    local.table.headers[col] = newValue
                }
            }
        )
    }

    private func cellBinding(row: Int, col: Int) -> Binding<String> {
        Binding(
            get: {
                guard row < local.table.rows.count, col < local.table.rows[row].count else { return "" }
                return local.table.rows[row][col]
            },
            set: { newValue in
                guard row < local.table.rows.count, col < local.table.rows[row].count else { return }
                local.table.rows[row][col] = newValue
            }
        )
    }

    private func alignmentButton(_ alignment: MakiDuoCore.TableColumnAlignment, icon: String, colIdx: Int) -> some View {
        let isActive = colIdx < local.table.alignments.count && local.table.alignments[colIdx] == alignment
        return Button {
            local.table.setAlignment(alignment, forColumn: colIdx)
        } label: {
            Image(systemName: icon)
                .font(.system(size: 10, weight: isActive ? .bold : .regular))
                .foregroundStyle(isActive ? Color.accentColor : Color.secondary)
                .padding(3)
                .background(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(isActive ? Color.accentColor.opacity(0.14) : Color.clear)
                )
        }
        .buttonStyle(.plain)
        .help(alignment.displayName)
    }

    private func textAlignment(for alignment: MakiDuoCore.TableColumnAlignment) -> TextAlignment {
        switch alignment {
        case .left: return .leading
        case .center: return .center
        case .right: return .trailing
        }
    }

    private func importFromClipboard() {
        let pb = NSPasteboard.general
        if let html = pb.string(forType: .html),
           let converted = SmartPasteConverter.convertHTMLToMarkdown(html),
           let parsed = MarkdownTableEngine.parse(lines: converted.markdown.components(separatedBy: "\n")) {
            local.table = parsed
            local.statusBanner = L10n.tr("table_editor.import_html_ok", parsed.rowCount, parsed.columnCount)
            return
        }
        if let raw = pb.string(forType: .string) {
            if let parsedMD = MarkdownTableEngine.parse(lines: raw.components(separatedBy: "\n")) {
                local.table = parsedMD
                local.statusBanner = L10n.tr("table_editor.import_md_ok")
                return
            }
            if let parsedDelimited = MarkdownTableEngine.parseDelimitedText(raw) {
                local.table = parsedDelimited
                local.statusBanner = L10n.tr("table_editor.import_delimited_ok", parsedDelimited.rowCount, parsedDelimited.columnCount)
                return
            }
        }
        local.statusBanner = L10n.tr("table_editor.import_none")
    }
}
