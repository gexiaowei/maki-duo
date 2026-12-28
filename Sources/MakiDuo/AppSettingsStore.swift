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

    public var plantUMLMode: PlantUMLRenderMode {
        didSet { defaults.set(plantUMLMode.rawValue, forKey: "maki.plantUMLMode") }
    }

    public var plantUMLCustomServerURL: String {
        didSet { defaults.set(plantUMLCustomServerURL, forKey: "maki.plantUMLCustomServerURL") }
    }

    public let detectedPlantUMLCLIPath: String?

    private init() {
        let d = UserDefaults.standard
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
        self.plantUMLMode = PlantUMLRenderMode(rawValue: d.string(forKey: "maki.plantUMLMode") ?? "") ?? .localCLIOnly
        self.plantUMLCustomServerURL = d.string(forKey: "maki.plantUMLCustomServerURL") ?? "https://plantuml.internal.corp/svg/"
        self.detectedPlantUMLCLIPath = PlantUMLEnvironmentDetector.detectInstalledCLIPath()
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
