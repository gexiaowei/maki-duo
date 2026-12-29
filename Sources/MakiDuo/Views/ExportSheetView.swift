import AppKit
import MakiDuoCore
import Observation
import SwiftUI

@Observable
@MainActor
final class ExportSheetLocalState {
    var format: ExportFormat
    var pdfPagination: PDFPaginationStyle = .continuousSinglePage
    var colorAppearance: ExportColorAppearance = .forceLightPaper
    var themeSelectionID: String = ""
    var includeTableOfContents: Bool = false
    var openAfterExport: Bool = true
    var isExporting: Bool = false
    var errorMessage: String?

    init(initialFormat: ExportFormat) {
        self.format = initialFormat
    }

    var options: ExportOptions {
        ExportOptions(
            format: format,
            pdfPagination: pdfPagination,
            colorAppearance: colorAppearance,
            themeSelectionID: themeSelectionID.isEmpty ? nil : themeSelectionID,
            includeTableOfContents: includeTableOfContents,
            openAfterExport: openAfterExport
        )
    }
}

public struct ExportSheetView: View {
    public var session: DocumentSession
    public var settings: AppSettingsStore
    @StateObject private var localHolder: ObservableHolder<ExportSheetLocalState>

    public init(session: DocumentSession, settings: AppSettingsStore) {
        self.session = session
        self.settings = settings
        let initialFormat = session.preferredExportFormat
        _localHolder = StateObject(wrappedValue: ObservableHolder {
            ExportSheetLocalState(initialFormat: initialFormat)
        })
    }

    private var local: ExportSheetLocalState { localHolder.value }

    public var body: some View {
        @Bindable var bindableLocal = local

        VStack(alignment: .leading, spacing: 18) {
            // Header
            HStack(spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.accentColor.opacity(0.10))
                    MakiIconImage(.actionExport, size: 19)
                }
                .frame(width: 34, height: 34)

                VStack(alignment: .leading, spacing: 1) {
                    Text("导出文稿")
                        .font(.system(size: 15, weight: .semibold))
                    Text(session.displayTitle)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            // Format Cards (Apple HIG clean selection cards)
            HStack(spacing: 10) {
                ForEach(ExportFormat.allCases) { fmt in
                    formatCard(fmt)
                }
            }

            // Grouped Native Form Options
            Form {
                if local.format == .pdf {
                    Section("分页") {
                        Picker("版式", selection: $bindableLocal.pdfPagination) {
                            ForEach(PDFPaginationStyle.allCases) { style in
                                Text(style.displayName).tag(style)
                            }
                        }
                        .pickerStyle(.radioGroup)
                    }
                }

                Section("选项") {
                    Picker("主题", selection: $bindableLocal.themeSelectionID) {
                        Text("当前主题（\(settings.resolvedActiveTheme.displayName)）").tag("")
                        Divider()
                        ForEach(settings.allThemeCatalogItems) { item in
                            Text(item.source == .cssFile ? "\(item.name) (CSS)" : item.name).tag(item.id)
                        }
                    }

                    Picker("外观", selection: $bindableLocal.colorAppearance) {
                        ForEach(ExportColorAppearance.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)

                    Toggle("包含目录 (TOC)", isOn: $bindableLocal.includeTableOfContents)
                        .disabled(session.analysis.outline.isEmpty)

                    Toggle("导出后打开", isOn: $bindableLocal.openAfterExport)
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .frame(height: local.format == .pdf ? 276 : 202)

            if let errorMessage = local.errorMessage {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(Color.orange)
                        .font(.system(size: 12))
                    Text(errorMessage)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.orange.opacity(0.10))
                )
            }

            // Bottom Action Bar
            HStack(spacing: 12) {
                if local.isExporting {
                    ProgressView()
                        .controlSize(.small)
                    Text("正在导出…")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                } else {
                    Button {
                        session.isExportSheetPresented = false
                        Task {
                            await DocumentExporter.runPrintOperation(session: session, settings: settings)
                        }
                    } label: {
                        Label("打印…", systemImage: "printer")
                    }
                    .help("调用 macOS 原生打印面板 (⌘P)")
                }

                Spacer()

                Button("取消", role: .cancel) {
                    session.isExportSheetPresented = false
                }
                .keyboardShortcut(.cancelAction)
                .disabled(local.isExporting)

                Button("导出 \(local.format.title)…") {
                    triggerExport()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(local.isExporting)
            }
        }
        .padding(20)
        .frame(width: 480)
    }

    private func formatCard(_ fmt: ExportFormat) -> some View {
        let isSelected = (local.format == fmt)
        return Button {
            local.format = fmt
            local.errorMessage = nil
            session.preferredExportFormat = fmt
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    ZStack {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(isSelected ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.045))
                        MakiIconImage(makiIcon(for: fmt), size: 18)
                    }
                    .frame(width: 30, height: 30)

                    Spacer()
                    if isSelected {
                        Image(systemName: "checkmark.circle")
                            .symbolRenderingMode(.monochrome)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                    }
                }
                Text(fmt.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                Text(fmt.subtitle)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.11) : Color.primary.opacity(0.035))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(isSelected ? Color.accentColor : Color.primary.opacity(0.10), lineWidth: isSelected ? 1.5 : 0.8)
            )
        }
        .buttonStyle(.plain)
        .disabled(local.isExporting)
    }

    private func makiIcon(for fmt: ExportFormat) -> MakiIconName {
        switch fmt {
        case .pdf: return .fmtPDF
        case .html: return .fmtHTML
        case .png: return .fmtPNG
        }
    }

    private func triggerExport() {
        local.errorMessage = nil
        let chosenOptions = local.options
        guard let destURL = DocumentExporter.chooseDestinationURL(
            session: session,
            options: chosenOptions
        ) else {
            return
        }

        local.isExporting = true
        Task { @MainActor in
            let error = await DocumentExporter.exportToDestination(
                session: session,
                settings: settings,
                options: chosenOptions,
                destinationURL: destURL
            )
            local.isExporting = false
            if let error {
                local.errorMessage = "导出失败：\(error.localizedDescription)"
            } else {
                session.isExportSheetPresented = false
            }
        }
    }
}
