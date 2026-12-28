import Foundation

public enum AppearanceMode: String, CaseIterable, Identifiable, Sendable {
    case system = "system"
    case light = "light"
    case dark = "dark"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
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
        case .typoraClean: return "通透留白 · 默认首选"
        case .github: return "标准工程文档风格"
        case .academicPaper: return "温润衬线长文阅读"
        case .nordDark: return "低眩光深色架构师配色"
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
        case .editorOnly: return "源码"
        case .split: return "双栏"
        case .previewOnly: return "预览"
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
        case .perDocumentAssets: return "./<文件名>.assets/"
        case .sameFolder: return "同级目录"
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
        if let folder = relativeFolder(forDocumentName: documentName) {
            return "![截图](\(folder)/\(file))"
        }
        return "![截图](\(file))"
    }
}

public enum LocalMarkdownOpenBehavior: String, CaseIterable, Identifiable, Sendable {
    case inPlaceWithHistory = "in_place"
    case newWindowOrTab = "new_window"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .inPlaceWithHistory: return "当前窗口"
        case .newWindowOrTab: return "新窗口"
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
        case .localCLIOnly: return "本机 CLI"
        case .customIntranetServer: return "内网服务"
        case .publicServer: return "公网服务"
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
