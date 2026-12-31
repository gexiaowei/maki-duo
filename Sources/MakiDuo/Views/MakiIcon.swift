import AppKit
import SwiftUI

/// Maki Duo's bespoke "Optical Duotone" UI icon set designed via Nano Banana
public enum MakiIconName: String, CaseIterable, Sendable {
    case navBack = "nav-back"
    case navForward = "nav-forward"
    case navSidebar = "nav-sidebar"
    case docMarkdown = "doc-markdown"

    case modeSource = "mode-source"
    case modeSplit = "mode-split"
    case modePreview = "mode-preview"

    case actionAI = "action-ai"
    case actionInsert = "action-insert"
    case actionFormat = "action-format"
    case actionLint = "action-lint"
    case actionCommand = "action-command"
    case actionAutofix = "action-autofix"
    case actionAuxOpen = "action-aux-open"
    case actionAuxDock = "action-aux-dock"
    case actionExport = "action-export"
    case actionOptions = "action-options"

    case fmtPDF = "fmt-pdf"
    case fmtHTML = "fmt-html"
    case fmtPNG = "fmt-png"

    case tabAppearance = "tab-appearance"
    case tabFormat = "tab-format"
    case tabCommands = "tab-commands"
    case tabLinks = "tab-links"
    case tabEngines = "tab-engines"
    case tabAI = "tab-ai"
}

public enum MakiIconLoader {
    private static let cacheLock = NSLock()
    nonisolated(unsafe) private static var cgCache: [String: CGImage] = [:]

    private static func loadCGImage(key: String) -> CGImage? {
        cacheLock.lock()
        if let cached = cgCache[key] {
            cacheLock.unlock()
            return cached
        }
        cacheLock.unlock()

        guard let dir = MakiResourceLocator.customIconsDirectory() else { return nil }
        let url = dir.appendingPathComponent("\(key).png")
        guard let nsImg = NSImage(contentsOf: url),
              let cg = nsImg.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }

        cacheLock.lock()
        cgCache[key] = cg
        cacheLock.unlock()
        return cg
    }

    public static func nsImage(_ icon: MakiIconName, isDark: Bool, pointSize: CGFloat = 18) -> NSImage {
        let key = isDark ? "\(icon.rawValue)-dark" : icon.rawValue
        let chosenCG = loadCGImage(key: key) ?? loadCGImage(key: icon.rawValue)
        let img = NSImage(size: NSSize(width: pointSize, height: pointSize))
        if let cg = chosenCG {
            let rep = NSBitmapImageRep(cgImage: cg)
            rep.size = NSSize(width: pointSize, height: pointSize)
            img.addRepresentation(rep)
        }
        img.isTemplate = false
        return img
    }

    public static func nsImage(_ icon: MakiIconName, pointSize: CGFloat = 18) -> NSImage {
        let isDark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return nsImage(icon, isDark: isDark, pointSize: pointSize)
    }
}

public struct MakiIconImage: View {
    @Environment(\.colorScheme) private var colorScheme
    public let icon: MakiIconName
    public var size: CGFloat

    public init(_ icon: MakiIconName, size: CGFloat = 18) {
        self.icon = icon
        self.size = size
    }

    public var body: some View {
        Image(nsImage: MakiIconLoader.nsImage(icon, isDark: colorScheme == .dark, pointSize: size))
            .renderingMode(.original)
            .interpolation(.high)
            .frame(width: size, height: size)
    }
}

public struct MakiIconLabel: View {
    @Environment(\.colorScheme) private var colorScheme
    public let title: String
    public let icon: MakiIconName
    public var size: CGFloat

    public init(_ title: String, icon: MakiIconName, size: CGFloat = 18) {
        self.title = title
        self.icon = icon
        self.size = size
    }

    public var body: some View {
        Label {
            Text(title)
        } icon: {
            Image(nsImage: MakiIconLoader.nsImage(icon, isDark: colorScheme == .dark, pointSize: size))
                .renderingMode(.original)
        }
    }
}

// MARK: - Unified Fixed-Metric Toolbar Controls (100% Identical Button & Capsule Sizes Across Toolbar)

/// Uniform 34pt-high capsule container for toolbar button groups (eliminates AppKit NSToolbar mismatched sizing)
public struct MakiToolbarCapsule<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        HStack(spacing: 2) {
            content
        }
        .padding(3)
        .frame(height: 34)
        .background(
            Capsule(style: .continuous)
                .fill(Color.primary.opacity(0.045))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(Color.primary.opacity(0.085), lineWidth: 0.75)
        )
    }
}

/// Exact 32x28pt toolbar icon button preserving 100% of Nano Banana duotone colors (never stripped to grey)
public struct MakiToolbarIconButton: View {
    public let icon: MakiIconName
    public let helpText: String
    public var isSelected: Bool
    public var isDisabled: Bool
    public let action: () -> Void

    public init(
        icon: MakiIconName,
        help: String,
        isSelected: Bool = false,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.icon = icon
        self.helpText = help
        self.isSelected = isSelected
        self.isDisabled = isDisabled
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            MakiIconImage(icon, size: 18)
                .opacity(isDisabled ? 0.34 : 1.0)
        }
        .buttonStyle(MakiUniformToolbarButtonStyle(isSelected: isSelected))
        .disabled(isDisabled)
        .help(helpText)
        .accessibilityLabel(Text(helpText))
    }
}

public struct MakiUniformToolbarButtonStyle: ButtonStyle {
    public var isSelected: Bool

    public init(isSelected: Bool = false) {
        self.isSelected = isSelected
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(width: 32, height: 28)
            .background(
                Capsule(style: .continuous)
                    .fill(backgroundFill(isPressed: configuration.isPressed))
            )
            .overlay(
                Capsule(style: .continuous)
                    .stroke(
                        isSelected ? Color.primary.opacity(0.11) : Color.clear,
                        lineWidth: 0.75
                    )
            )
            .shadow(
                color: isSelected ? Color.black.opacity(0.08) : Color.clear,
                radius: 2,
                y: 1
            )
            .contentShape(Capsule(style: .continuous))
    }

    private func backgroundFill(isPressed: Bool) -> Color {
        if isPressed {
            return Color.primary.opacity(0.13)
        }
        if isSelected {
            return Color(nsColor: .controlBackgroundColor)
        }
        return Color.clear
    }
}
