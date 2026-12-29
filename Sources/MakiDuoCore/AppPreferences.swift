import Foundation

public enum AppearanceMode: String, CaseIterable, Identifiable, Sendable {
    case system = "system"
    case light = "light"
    case dark = "dark"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: return L10n.tr("appearance.system")
        case .light: return L10n.tr("appearance.light")
        case .dark: return L10n.tr("appearance.dark")
        }
    }
}

public enum PreviewTheme: String, CaseIterable, Identifiable, Sendable {
    case typoraClean = "typora"
    case github = "github"
    case academicPaper = "paper"
    case nordDark = "nord"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .typoraClean: return "Typora"
        case .github: return "GitHub"
        case .academicPaper: return "Paper"
        case .nordDark: return "Nord"
        }
    }

    public var subtitle: String {
        switch self {
        case .typoraClean: return L10n.tr("theme.subtitle.typora")
        case .github: return L10n.tr("theme.subtitle.github")
        case .academicPaper: return L10n.tr("theme.subtitle.paper")
        case .nordDark: return L10n.tr("theme.subtitle.nord")
        }
    }
}

public enum EditorViewMode: String, CaseIterable, Identifiable, Sendable {
    case editorOnly = "editor"
    case split = "split"
    case previewOnly = "preview"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .editorOnly: return L10n.tr("view_mode.source")
        case .split: return L10n.tr("view_mode.split")
        case .previewOnly: return L10n.tr("view_mode.preview")
        }
    }
}

public enum AssetFolderPolicy: String, CaseIterable, Identifiable, Sendable {
    case sharedAssets = "shared_assets"
    case perDocumentAssets = "per_doc_assets"
    case sameFolder = "same_folder"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .sharedAssets: return "./assets/"
        case .perDocumentAssets: return L10n.tr("asset_policy.per_doc")
        case .sameFolder: return L10n.tr("asset_policy.same_folder")
        }
    }

    public func relativeFolder(forDocumentName docName: String) -> String? {
        switch self {
        case .sharedAssets:
            return "assets"
        case .perDocumentAssets:
            let base = (docName as NSString).deletingPathExtension
            let clean = base.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Untitled" : base
            return "\(clean).assets"
        case .sameFolder:
            return nil
        }
    }

    public func previewMarkdownSample(documentName: String = "architecture.md") -> String {
        let file = "img-20261227-2130.png"
        let alt = L10n.tr("asset_policy.screenshot_alt")
        if let folder = relativeFolder(forDocumentName: documentName) {
            return "![\(alt)](\(folder)/\(file))"
        }
        return "![\(alt)](\(file))"
    }
}

public enum LocalMarkdownOpenBehavior: String, CaseIterable, Identifiable, Sendable {
    case inPlaceWithHistory = "in_place"
    case newWindowOrTab = "new_window"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .inPlaceWithHistory: return L10n.tr("local_link.in_place")
        case .newWindowOrTab: return L10n.tr("local_link.new_window")
        }
    }
}

public enum PlantUMLRenderMode: String, CaseIterable, Identifiable, Sendable {
    case localCLIOnly = "local_cli"
    case customIntranetServer = "intranet_server"
    case publicServer = "public_server"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .localCLIOnly: return L10n.tr("plantuml.mode.local_cli")
        case .customIntranetServer: return L10n.tr("plantuml.mode.intranet")
        case .publicServer: return L10n.tr("plantuml.mode.public")
        }
    }

    public var isPrivacyLocked: Bool {
        self != .publicServer
    }
}

public struct PlantUMLEnvironmentDetector: Sendable {
    public static let candidatePaths: [String] = [
        "/opt/homebrew/bin/plantuml",
        "/usr/local/bin/plantuml",
        "/usr/bin/plantuml"
    ]

    public static func detectInstalledCLIPath() -> String? {
        for path in candidatePaths where FileManager.default.isExecutableFile(atPath: path) {
            return path
        }
        return nil
    }
}
