import AppKit
import Foundation
import MakiDuoCore
import Observation

@Observable
@MainActor
public final class AppSettingsStore {
    public static let shared = AppSettingsStore()

    private let defaults = UserDefaults.standard
    public let themeStore: CustomThemeStore

    private var themesDirMonitor: DispatchSourceFileSystemObject?
    private var themesDirFD: Int32 = -1
    private var appActiveObserver: NSObjectProtocol?
    private var pendingWatcherReloadTask: Task<Void, Never>?
    private var lastDiskThemeFingerprint: String = ""

    public var appLanguage: AppLanguage {
        didSet {
            defaults.set(appLanguage.rawValue, forKey: "maki.appLanguage")
            applyLanguagePreference()
            languageRevision &+= 1
        }
    }

    public var resolvedLanguage: ResolvedAppLanguage {
        AppLanguageResolver.resolve(appLanguage)
    }

    public var effectiveLocale: Locale {
        resolvedLanguage.locale
    }

    public var languageRevision: Int = 0

    public var appearanceMode: AppearanceMode {
        didSet {
            defaults.set(appearanceMode.rawValue, forKey: "maki.appearanceMode")
            applySystemAppearance()
        }
    }

    /// Unified theme identifier (`typora`/`github`/`paper`/`nord`, `custom:<id>`, or `css:<slug>`)
    public var selectedThemeID: String {
        didSet {
            defaults.set(selectedThemeID, forKey: "maki.previewTheme")
        }
    }

    /// Backwards-compatible accessor for built-in themes.
    public var previewTheme: PreviewTheme {
        get { PreviewTheme(rawValue: selectedThemeID) ?? .typoraClean }
        set { selectedThemeID = newValue.rawValue }
    }

    public var customThemes: [CustomThemeDefinition] = []
    public var cssThemes: [CSSThemeFile] = []
    public var hasBaseUserCSS: Bool = false
    public var themeRevision: Int = 0

    public var allThemeCatalogItems: [ThemeCatalogItem] {
        themeStore.buildCatalog(customThemes: customThemes, cssThemes: cssThemes)
    }

    public var resolvedActiveTheme: ResolvedThemeStyle {
        resolveTheme(selectionID: selectedThemeID)
    }

    public func resolveTheme(selectionID: String) -> ResolvedThemeStyle {
        themeStore.resolveTheme(
            selectedID: selectionID,
            customThemes: customThemes,
            cssThemes: cssThemes
        )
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

    public var autoCheckUpdatesOnLaunch: Bool {
        didSet { defaults.set(autoCheckUpdatesOnLaunch, forKey: "maki.autoCheckUpdatesOnLaunch") }
    }

    public var skippedUpdateVersion: String {
        didSet { defaults.set(skippedUpdateVersion, forKey: "maki.skippedUpdateVersion") }
    }

    public var lastAutoUpdateCheckTimestamp: Double {
        didSet { defaults.set(lastAutoUpdateCheckTimestamp, forKey: "maki.lastAutoUpdateCheckTimestamp") }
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

    public var aiConfig: AISettingsConfig {
        didSet {
            if let data = try? JSONEncoder().encode(aiConfig) {
                defaults.set(data, forKey: "maki.aiConfig")
            }
        }
    }

    public var aiSidebarWidth: Double {
        didSet {
            let clamped = min(500.0, max(300.0, aiSidebarWidth))
            if clamped != aiSidebarWidth {
                aiSidebarWidth = clamped
            } else {
                defaults.set(clamped, forKey: "maki.aiSidebarWidth")
            }
        }
    }

    public var detectedCodexCLIStatus: CLIDetectionStatus = .notFound
    public var detectedACPStatus: CLIDetectionStatus = .notFound
    public var detectedClaudeCLIStatus: CLIDetectionStatus = .notFound
    public var discoveredLocalAgents: [AIDiscoveredLocalAgent] = []
    public var isProbingAICLI: Bool = false

    public var installedLocalAgents: [AIDiscoveredLocalAgent] {
        discoveredLocalAgents.filter(\.isInstalled)
    }

    public func switchToDiscoveredLocalAgent(_ agent: AIDiscoveredLocalAgent) {
        aiConfig.applyDiscoveredAgent(agent)
        AIJSONRPCDaemonPool.shared.resetAllSessions()
        refreshDetectedCLIsAsync()
    }

    public var activeCLIDetectionStatus: CLIDetectionStatus {
        switch aiConfig.cliKind {
        case .codex: return detectedCodexCLIStatus
        case .acp: return detectedACPStatus
        case .claude: return detectedClaudeCLIStatus
        case .custom:
            let ok = !aiConfig.customCLICommand.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            return CLIDetectionStatus(isAvailable: ok, resolvedPath: ok ? aiConfig.customCLICommand : nil)
        }
    }

    public func refreshDetectedCLIsAsync() {
        guard !isProbingAICLI else { return }
        isProbingAICLI = true
        let customPath = aiConfig.customCLIBinaryPath
        let acpCmd = aiConfig.acpCommand
        let activeKind = aiConfig.cliKind
        Task.detached(priority: .utility) {
            let agents = CLIRuntimeResolver.discoverLocalAgents()
            let codexStatus = CLIRuntimeResolver.probeCLIStatus(
                kind: .codex,
                customPath: activeKind == .codex ? customPath : ""
            )
            let acpStatus = CLIRuntimeResolver.probeCLIStatus(
                kind: .acp,
                customPath: acpCmd
            )
            let claudeStatus = CLIRuntimeResolver.probeCLIStatus(
                kind: .claude,
                customPath: activeKind == .claude ? customPath : ""
            )
            await MainActor.run {
                let store = AppSettingsStore.shared
                store.discoveredLocalAgents = agents
                store.detectedCodexCLIStatus = codexStatus
                store.detectedACPStatus = acpStatus
                store.detectedClaudeCLIStatus = claudeStatus
                store.isProbingAICLI = false
            }
        }
    }

    public let customCommandRepository: CustomCommandRepository
    public let detectedPlantUMLCLIPath: String?

    private init() {
        let d = UserDefaults.standard
        let repo = CustomCommandRepository()
        self.customCommandRepository = repo
        self.themeStore = CustomThemeStore()
        let savedLanguage = AppLanguage(rawValue: d.string(forKey: "maki.appLanguage") ?? "") ?? .system
        self.appLanguage = savedLanguage
        L10n.setLanguage(AppLanguageResolver.resolve(savedLanguage))
        self.appearanceMode = AppearanceMode(rawValue: d.string(forKey: "maki.appearanceMode") ?? "") ?? .system
        self.selectedThemeID = d.string(forKey: "maki.previewTheme") ?? PreviewTheme.typoraClean.rawValue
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
        self.autoCheckUpdatesOnLaunch = d.object(forKey: "maki.autoCheckUpdatesOnLaunch") as? Bool ?? true
        self.skippedUpdateVersion = d.string(forKey: "maki.skippedUpdateVersion") ?? ""
        self.lastAutoUpdateCheckTimestamp = d.object(forKey: "maki.lastAutoUpdateCheckTimestamp") as? Double ?? 0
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
        if let aiData = d.data(forKey: "maki.aiConfig"),
           let decodedAI = try? JSONDecoder().decode(AISettingsConfig.self, from: aiData) {
            self.aiConfig = decodedAI
        } else {
            self.aiConfig = .default
        }
        let savedSidebarW = d.object(forKey: "maki.aiSidebarWidth") as? Double ?? 356.0
        self.aiSidebarWidth = min(500.0, max(300.0, savedSidebarW))
        self.detectedPlantUMLCLIPath = PlantUMLEnvironmentDetector.detectInstalledCLIPath()

        reloadThemesFromDisk(bumpRevision: false)
        startThemesDirectoryWatcher()
        applyLanguagePreference()
        refreshDetectedCLIsAsync()
    }

    public func applyLanguagePreference() {
        let resolved = AppLanguageResolver.resolve(appLanguage)
        L10n.setLanguage(resolved)
        switch appLanguage {
        case .system:
            defaults.removeObject(forKey: "AppleLanguages")
        case .simplifiedChinese, .english:
            defaults.set([resolved.rawValue], forKey: "AppleLanguages")
        }
    }

    // MARK: - Custom Theme Management

    public func reloadThemesFromDisk(bumpRevision: Bool = true, forceBump: Bool = false) {
        let loadedCustom = themeStore.loadCustomThemes()
        let loadedCSS = themeStore.loadCSSThemes()
        let baseCSS = themeStore.loadBaseUserCSS() ?? ""
        let loadedBaseOverride = !baseCSS.isEmpty

        let resolved = themeStore.resolveTheme(
            selectedID: selectedThemeID,
            customThemes: loadedCustom,
            cssThemes: loadedCSS
        )
        let fingerprint = "\(loadedCustom.hashValue)|\(loadedCSS.hashValue)|\(baseCSS.hashValue)|\(resolved.injectedCSS.hashValue)|\(resolved.selectionID)"

        self.customThemes = loadedCustom
        self.cssThemes = loadedCSS
        self.hasBaseUserCSS = loadedBaseOverride

        // Fall back safely to Typora if the previously selected custom/CSS theme was removed externally
        if resolved.selectionID != selectedThemeID {
            selectedThemeID = resolved.selectionID
        }

        let didChange = (fingerprint != lastDiskThemeFingerprint)
        lastDiskThemeFingerprint = fingerprint

        if bumpRevision && (didChange || forceBump) {
            themeRevision += 1
        }
    }

    public func saveCustomTheme(_ theme: CustomThemeDefinition, selectAfterSave: Bool = false) throws {
        var updated = customThemes
        if let idx = updated.firstIndex(where: { $0.id == theme.id }) {
            updated[idx] = theme
        } else {
            updated.append(theme)
        }
        try themeStore.saveCustomThemes(updated)
        customThemes = updated
        if selectAfterSave {
            selectedThemeID = theme.selectionID
        }
        reloadThemesFromDisk(bumpRevision: true, forceBump: true)
        startThemesDirectoryWatcher()
    }

    public func deleteCustomTheme(id: String) throws {
        let targetSelection = "custom:\(id)"
        let updated = customThemes.filter { $0.id != id }
        try themeStore.saveCustomThemes(updated)
        customThemes = updated
        if selectedThemeID == targetSelection {
            selectedThemeID = PreviewTheme.typoraClean.rawValue
        }
        themeRevision += 1
    }

    public func deleteCSSTheme(slug: String) throws {
        let targetSelection = "css:\(slug)"
        try themeStore.deleteCSSTheme(slug: slug)
        cssThemes.removeAll { $0.slug == slug }
        if selectedThemeID == targetSelection {
            selectedThemeID = PreviewTheme.typoraClean.rawValue
        }
        themeRevision += 1
    }

    public func makeEditableDraft(basedOn selectionID: String) -> CustomThemeDefinition {
        if selectionID.hasPrefix("custom:") {
            let targetID = String(selectionID.dropFirst("custom:".count))
            if let existing = customThemes.first(where: { $0.id == targetID }) {
                return CustomThemeDefinition(
                    id: CustomThemeDefinition.makeID(from: existing.name),
                    name: L10n.tr("common.copy_suffix", existing.name),
                    font: existing.font,
                    forceDark: existing.forceDark,
                    light: existing.light,
                    dark: existing.dark,
                    customCSS: existing.customCSS
                )
            }
        }
        if selectionID.hasPrefix("css:") {
            let slug = String(selectionID.dropFirst("css:".count))
            if let cssFile = cssThemes.first(where: { $0.slug == slug }) {
                return CustomThemeDefinition(
                    id: CustomThemeDefinition.makeID(from: cssFile.slug),
                    name: L10n.tr("common.custom_suffix", cssFile.name),
                    font: .system,
                    forceDark: cssFile.forceDark,
                    light: cssFile.previewPalette,
                    dark: cssFile.darkPreviewPalette,
                    customCSS: cssFile.cssContent
                )
            }
        }
        let builtin = PreviewTheme(rawValue: selectionID) ?? .typoraClean
        return CustomThemeDefinition.duplicatedFromBuiltin(builtin)
    }

    public func importThemeFile(from url: URL, selectImported: Bool = true) throws -> CustomThemeImportResult {
        let result = try themeStore.importThemeFile(from: url, existingCustomThemes: customThemes)
        startThemesDirectoryWatcher()
        reloadThemesFromDisk(bumpRevision: true)
        if selectImported {
            switch result {
            case .customThemes(let list):
                if let first = list.first {
                    selectedThemeID = first.selectionID
                }
            case .cssTheme(let css):
                selectedThemeID = css.id
            }
        }
        return result
    }

    public func exportCustomTheme(_ theme: CustomThemeDefinition, to url: URL) throws {
        if url.pathExtension.lowercased() == "css" {
            try theme.exportedStandaloneCSS().write(to: url, atomically: true, encoding: .utf8)
        } else {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(theme)
            try data.write(to: url, options: .atomic)
        }
    }

    @discardableResult
    public func createStarterCSSTheme(named title: String = "My Theme", selectAndOpen: Bool = true) throws -> CSSThemeFile {
        let created = try themeStore.createStarterCSSFile(named: title)
        startThemesDirectoryWatcher()
        reloadThemesFromDisk(bumpRevision: true)
        if selectAndOpen {
            selectedThemeID = created.id
            NSWorkspace.shared.open(created.fileURL)
        }
        return created
    }

    public func openThemesFolder() {
        try? themeStore.ensureDirectoryExists()
        startThemesDirectoryWatcher()
        NSWorkspace.shared.open(themeStore.themesDirectoryURL)
    }

    public func openBaseUserCSS() {
        if let url = try? themeStore.ensureBaseUserCSSExists() {
            startThemesDirectoryWatcher()
            NSWorkspace.shared.open(url)
            reloadThemesFromDisk(bumpRevision: true)
        }
    }

    private func startThemesDirectoryWatcher() {
        if appActiveObserver == nil {
            appActiveObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didBecomeActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.reloadThemesFromDisk(bumpRevision: true)
                }
            }
        }

        guard themesDirMonitor == nil else { return }
        guard FileManager.default.fileExists(atPath: themeStore.themesDirectoryURL.path) else { return }

        let fd = open(themeStore.themesDirectoryURL.path, O_EVTONLY)
        guard fd >= 0 else { return }
        themesDirFD = fd

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename, .delete, .extend, .attrib],
            queue: .main
        )
        source.setEventHandler { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.pendingWatcherReloadTask?.cancel()
                self.pendingWatcherReloadTask = Task { @MainActor [weak self] in
                    try? await Task.sleep(nanoseconds: 180_000_000)
                    guard !Task.isCancelled else { return }
                    self?.reloadThemesFromDisk(bumpRevision: true)
                }
            }
        }
        source.setCancelHandler { [weak self] in
            if let fdToClose = self?.themesDirFD, fdToClose >= 0 {
                close(fdToClose)
                self?.themesDirFD = -1
            }
        }
        source.resume()
        themesDirMonitor = source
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
        copy.name = L10n.tr("common.copy_suffix", orig.name)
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
