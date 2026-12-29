import AppKit
import Foundation
import MakiDuoCore
import Observation

@Observable
@MainActor
public final class AppSettingsStore {
    public static let shared = AppSettingsStore()

    private let defaults = UserDefaults.standard

    public var appearanceMode: AppearanceMode {
        didSet {
            defaults.set(appearanceMode.rawValue, forKey: "maki.appearanceMode")
            applySystemAppearance()
        }
    }

    public var previewTheme: PreviewTheme {
        didSet { defaults.set(previewTheme.rawValue, forKey: "maki.previewTheme") }
    }

    public var editorFontSize: Double {
        didSet { defaults.set(editorFontSize, forKey: "maki.editorFontSize") }
    }

    public var lineHeightMultiple: Double {
        didSet { defaults.set(lineHeightMultiple, forKey: "maki.lineHeightMultiple") }
    }

    public var maxContentWidth: Double {
        didSet { defaults.set(maxContentWidth, forKey: "maki.maxContentWidth") }
    }

    public var useMonospaceEditorFont: Bool {
        didSet { defaults.set(useMonospaceEditorFont, forKey: "maki.useMonospaceEditorFont") }
    }

    public var typewriterScrolling: Bool {
        didSet { defaults.set(typewriterScrolling, forKey: "maki.typewriterScrolling") }
    }

    public var focusMode: Bool {
        didSet { defaults.set(focusMode, forKey: "maki.focusMode") }
    }

    public var smartListContinuation: Bool {
        didSet { defaults.set(smartListContinuation, forKey: "maki.smartListContinuation") }
    }

    public var showWordCountHUD: Bool {
        didSet { defaults.set(showWordCountHUD, forKey: "maki.showWordCountHUD") }
    }

    public var assetFolderPolicy: AssetFolderPolicy {
        didSet { defaults.set(assetFolderPolicy.rawValue, forKey: "maki.assetFolderPolicy") }
    }

    public var localMarkdownBehavior: LocalMarkdownOpenBehavior {
        didSet { defaults.set(localMarkdownBehavior.rawValue, forKey: "maki.localMarkdownBehavior") }
    }

    public var syncScrollEnabled: Bool {
        didSet { defaults.set(syncScrollEnabled, forKey: "maki.syncScrollEnabled") }
    }

    public var enableKaTeX: Bool {
        didSet { defaults.set(enableKaTeX, forKey: "maki.enableKaTeX") }
    }

    public var enableMermaid: Bool {
        didSet { defaults.set(enableMermaid, forKey: "maki.enableMermaid") }
    }

    public var enableGraphviz: Bool {
        didSet { defaults.set(enableGraphviz, forKey: "maki.enableGraphviz") }
    }

    public var enableMarkmap: Bool {
        didSet { defaults.set(enableMarkmap, forKey: "maki.enableMarkmap") }
    }

    public var enableNomnoml: Bool {
        didSet { defaults.set(enableNomnoml, forKey: "maki.enableNomnoml") }
    }

    public var checkboxWritebackEnabled: Bool {
        didSet { defaults.set(checkboxWritebackEnabled, forKey: "maki.checkboxWritebackEnabled") }
    }

    public var smartPasteEnabled: Bool {
        didSet { defaults.set(smartPasteEnabled, forKey: "maki.smartPasteEnabled") }
    }

    public var smartPasteAutoLinkURL: Bool {
        didSet { defaults.set(smartPasteAutoLinkURL, forKey: "maki.smartPasteAutoLinkURL") }
    }

    public var smartPasteDownloadRemoteImages: Bool {
        didSet { defaults.set(smartPasteDownloadRemoteImages, forKey: "maki.smartPasteDownloadRemoteImages") }
    }

    public var previewTableInlineEditEnabled: Bool {
        didSet { defaults.set(previewTableInlineEditEnabled, forKey: "maki.previewTableInlineEditEnabled") }
    }

    public var imageUploadConfig: ImageUploadConfig {
        didSet {
            if let data = try? JSONEncoder().encode(imageUploadConfig) {
                defaults.set(data, forKey: "maki.imageUploadConfig")
            }
        }
    }

    public var plantUMLMode: PlantUMLRenderMode {
        didSet { defaults.set(plantUMLMode.rawValue, forKey: "maki.plantUMLMode") }
    }

    public var plantUMLCustomServerURL: String {
        didSet { defaults.set(plantUMLCustomServerURL, forKey: "maki.plantUMLCustomServerURL") }
    }

    public var formatOptions: MarkdownFormatOptions {
        didSet {
            if let data = try? JSONEncoder().encode(formatOptions) {
                defaults.set(data, forKey: "maki.formatOptions")
            }
            if lintOptions.preferredUnorderedMarker != formatOptions.unorderedListMarker {
                lintOptions.preferredUnorderedMarker = formatOptions.unorderedListMarker
            }
        }
    }

    public var lintOptions: MarkdownLintOptions {
        didSet {
            if let data = try? JSONEncoder().encode(lintOptions) {
                defaults.set(data, forKey: "maki.lintOptions")
            }
            lintConfigRevision &+= 1
        }
    }

    public var lintConfigRevision: Int = 0

    public var customCommands: [CustomCommand] {
        didSet {
            try? customCommandRepository.saveCommands(customCommands)
        }
    }

    public var shortcutMap: KeyboardShortcutMap {
        didSet {
            if let data = try? JSONEncoder().encode(shortcutMap) {
                defaults.set(data, forKey: "maki.shortcutMap")
            }
        }
    }

    public let customCommandRepository: CustomCommandRepository
    public let detectedPlantUMLCLIPath: String?

    private init() {
        let d = UserDefaults.standard
        let repo = CustomCommandRepository()
        self.customCommandRepository = repo
        self.appearanceMode = AppearanceMode(rawValue: d.string(forKey: "maki.appearanceMode") ?? "") ?? .system
        self.previewTheme = PreviewTheme(rawValue: d.string(forKey: "maki.previewTheme") ?? "") ?? .typoraClean
        self.editorFontSize = d.object(forKey: "maki.editorFontSize") as? Double ?? 15.0
        self.lineHeightMultiple = d.object(forKey: "maki.lineHeightMultiple") as? Double ?? 1.62
        self.maxContentWidth = d.object(forKey: "maki.maxContentWidth") as? Double ?? 780.0
        self.useMonospaceEditorFont = d.object(forKey: "maki.useMonospaceEditorFont") as? Bool ?? true
        self.typewriterScrolling = d.object(forKey: "maki.typewriterScrolling") as? Bool ?? false
        self.focusMode = d.object(forKey: "maki.focusMode") as? Bool ?? false
        self.smartListContinuation = d.object(forKey: "maki.smartListContinuation") as? Bool ?? true
        self.showWordCountHUD = d.object(forKey: "maki.showWordCountHUD") as? Bool ?? true
        self.assetFolderPolicy = AssetFolderPolicy(rawValue: d.string(forKey: "maki.assetFolderPolicy") ?? "") ?? .sharedAssets
        self.localMarkdownBehavior = LocalMarkdownOpenBehavior(rawValue: d.string(forKey: "maki.localMarkdownBehavior") ?? "") ?? .inPlaceWithHistory
        self.syncScrollEnabled = d.object(forKey: "maki.syncScrollEnabled") as? Bool ?? true
        self.enableKaTeX = d.object(forKey: "maki.enableKaTeX") as? Bool ?? true
        self.enableMermaid = d.object(forKey: "maki.enableMermaid") as? Bool ?? true
        self.enableGraphviz = d.object(forKey: "maki.enableGraphviz") as? Bool ?? true
        self.enableMarkmap = d.object(forKey: "maki.enableMarkmap") as? Bool ?? true
        self.enableNomnoml = d.object(forKey: "maki.enableNomnoml") as? Bool ?? true
        self.checkboxWritebackEnabled = d.object(forKey: "maki.checkboxWritebackEnabled") as? Bool ?? true
        self.smartPasteEnabled = d.object(forKey: "maki.smartPasteEnabled") as? Bool ?? true
        self.smartPasteAutoLinkURL = d.object(forKey: "maki.smartPasteAutoLinkURL") as? Bool ?? true
        self.smartPasteDownloadRemoteImages = d.object(forKey: "maki.smartPasteDownloadRemoteImages") as? Bool ?? false
        self.previewTableInlineEditEnabled = d.object(forKey: "maki.previewTableInlineEditEnabled") as? Bool ?? true
        if let uploadData = d.data(forKey: "maki.imageUploadConfig"),
           let decodedUpload = try? JSONDecoder().decode(ImageUploadConfig.self, from: uploadData) {
            self.imageUploadConfig = decodedUpload
        } else {
            self.imageUploadConfig = .default
        }
        self.plantUMLMode = PlantUMLRenderMode(rawValue: d.string(forKey: "maki.plantUMLMode") ?? "") ?? .localCLIOnly
        self.plantUMLCustomServerURL = d.string(forKey: "maki.plantUMLCustomServerURL") ?? "https://plantuml.internal.corp/svg/"
        if let fmtData = d.data(forKey: "maki.formatOptions"),
           let decodedFmt = try? JSONDecoder().decode(MarkdownFormatOptions.self, from: fmtData) {
            self.formatOptions = decodedFmt
        } else {
            self.formatOptions = .default
        }
        if let lintData = d.data(forKey: "maki.lintOptions"),
           let decodedLint = try? JSONDecoder().decode(MarkdownLintOptions.self, from: lintData) {
            self.lintOptions = decodedLint
        } else {
            self.lintOptions = .default
        }
        self.customCommands = repo.loadCommands()
        if let scData = d.data(forKey: "maki.shortcutMap"),
           let decodedSC = try? JSONDecoder().decode(KeyboardShortcutMap.self, from: scData) {
            self.shortcutMap = decodedSC
        } else {
            self.shortcutMap = .default
        }
        self.detectedPlantUMLCLIPath = PlantUMLEnvironmentDetector.detectInstalledCLIPath()
    }

    // MARK: - Keyboard Shortcuts

    public func shortcut(for action: ShortcutActionID) -> KeyShortcut? {
        shortcutMap.shortcut(for: action)
    }

    public func shortcutDisplay(for action: ShortcutActionID) -> String? {
        shortcutMap.displayString(for: action)
    }

    public func helpText(_ label: String, action: ShortcutActionID) -> String {
        if let sc = shortcutDisplay(for: action) {
            return "\(label) (\(sc))"
        }
        return label
    }

    public func setShortcut(_ shortcut: KeyShortcut?, for action: ShortcutActionID) {
        var copy = shortcutMap
        copy.setShortcut(shortcut, for: action)
        shortcutMap = copy
    }

    public func resetShortcut(for action: ShortcutActionID) {
        var copy = shortcutMap
        copy.reset(action)
        shortcutMap = copy
    }

    public func resetAllShortcuts() {
        shortcutMap = .default
    }

    // MARK: - Custom Commands CRUD

    public func upsertCustomCommand(_ command: CustomCommand) {
        if let idx = customCommands.firstIndex(where: { $0.id == command.id }) {
            customCommands[idx] = command
        } else {
            customCommands.append(command)
        }
    }

    public func deleteCustomCommand(id: String) {
        customCommands.removeAll { $0.id == id }
    }

    public func duplicateCustomCommand(id: String) -> CustomCommand? {
        guard let orig = customCommands.first(where: { $0.id == id }) else { return nil }
        var copy = orig
        copy.id = UUID().uuidString.lowercased()
        copy.name = "\(orig.name) 副本"
        customCommands.append(copy)
        return copy
    }

    public func resetDefaultCustomCommands() {
        let existingIDs = Set(customCommands.map(\.id))
        let missingPresets = CustomCommandEngine.defaultPresetCommands.filter { !existingIDs.contains($0.id) }
        if missingPresets.isEmpty {
            customCommands = CustomCommandEngine.defaultPresetCommands
        } else {
            customCommands.append(contentsOf: missingPresets)
        }
    }

    public func importCustomCommands(from url: URL) throws -> Int {
        let data = try Data(contentsOf: url)
        let imported = try CustomCommandRepository.decodeJSON(data)
        let existingIDs = Set(customCommands.map(\.id))
        var merged = customCommands
        for item in imported {
            if let idx = merged.firstIndex(where: { $0.id == item.id }) {
                merged[idx] = item
            } else if !existingIDs.contains(item.id) {
                merged.append(item)
            }
        }
        customCommands = merged
        return imported.count
    }

    public func exportCustomCommands(to url: URL) throws {
        let data = try CustomCommandRepository.encodeJSON(customCommands)
        try data.write(to: url, options: .atomic)
    }

    public func revealCustomCommandsFile() {
        try? customCommandRepository.saveCommands(customCommands)
        NSWorkspace.shared.activateFileViewerSelecting([customCommandRepository.storageURL])
    }

    public func applySystemAppearance() {
        guard NSApp != nil else { return }
        switch appearanceMode {
        case .system:
            NSApp.appearance = nil
        case .light:
            NSApp.appearance = NSAppearance(named: .aqua)
        case .dark:
            NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }
}
