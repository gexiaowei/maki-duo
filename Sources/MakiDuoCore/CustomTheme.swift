import Foundation

public enum ThemeFontFamily: String, Codable, CaseIterable, Identifiable, Sendable {
    case system = "system"
    case serif = "serif"
    case mono = "mono"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: return L10n.tr("theme.font.system")
        case .serif: return L10n.tr("theme.font.serif")
        case .mono: return L10n.tr("theme.font.mono")
        }
    }

    public var cssStack: String {
        switch self {
        case .system:
            return #"-apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", "Hiragino Sans GB", sans-serif"#
        case .serif:
            return #""New York", Georgia, "Songti SC", "PingFang SC", serif"#
        case .mono:
            return #""SF Mono", Menlo, Monaco, Consolas, "PingFang SC", monospace"#
        }
    }
}

public struct ThemeColorPalette: Codable, Equatable, Hashable, Sendable {
    public var background: String
    public var text: String
    public var accent: String
    public var codeBackground: String

    public init(background: String, text: String, accent: String, codeBackground: String) {
        self.background = Self.normalizeHex(background, fallback: "#FFFFFF")
        self.text = Self.normalizeHex(text, fallback: "#1D1D1F")
        self.accent = Self.normalizeHex(accent, fallback: "#007AFF")
        self.codeBackground = Self.normalizeHex(codeBackground, fallback: "#F6F8FA")
    }

    public static func isValidHex(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count == 7, trimmed.hasPrefix("#") else { return false }
        return trimmed.dropFirst().allSatisfy { ch in
            ("0"..."9").contains(ch) || ("a"..."f").contains(ch) || ("A"..."F").contains(ch)
        }
    }

    public static func normalizeHex(_ raw: String, fallback: String) -> String {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleaned.hasPrefix("#") {
            cleaned = "#" + cleaned
        }
        // Expand shorthand #RGB -> #RRGGBB
        if cleaned.count == 4 {
            let chars = Array(cleaned.dropFirst())
            if chars.allSatisfy({ ("0"..."9").contains($0) || ("a"..."f").contains($0) || ("A"..."F").contains($0) }) {
                cleaned = "#" + chars.map { "\($0)\($0)" }.joined()
            }
        }
        guard isValidHex(cleaned) else { return fallback.uppercased() }
        return cleaned.uppercased()
    }

    public static func rgbComponents(from hex: String) -> (r: Double, g: Double, b: Double)? {
        let normalized = normalizeHex(hex, fallback: "")
        guard isValidHex(normalized) else { return nil }
        let hexBody = String(normalized.dropFirst())
        guard let value = UInt32(hexBody, radix: 16) else { return nil }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        return (r, g, b)
    }

    public static func hexString(r: Double, g: Double, b: Double) -> String {
        let ri = max(0, min(255, Int(round(r * 255.0))))
        let gi = max(0, min(255, Int(round(g * 255.0))))
        let bi = max(0, min(255, Int(round(b * 255.0))))
        return String(format: "#%02X%02X%02X", ri, gi, bi)
    }
}

public struct CustomThemeDefinition: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var font: ThemeFontFamily
    public var forceDark: Bool
    public var light: ThemeColorPalette
    public var dark: ThemeColorPalette
    public var customCSS: String

    public init(
        id: String = CustomThemeDefinition.makeID(),
        name: String,
        font: ThemeFontFamily = .system,
        forceDark: Bool = false,
        light: ThemeColorPalette,
        dark: ThemeColorPalette,
        customCSS: String = ""
    ) {
        self.id = Self.sanitizeID(id)
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.name = trimmedName.isEmpty ? L10n.tr("theme.untitled") : trimmedName
        self.font = font
        self.forceDark = forceDark
        self.light = light
        self.dark = dark
        self.customCSS = customCSS
    }

    public var selectionID: String {
        "custom:\(id)"
    }

    public static func makeID(from name: String = "") -> String {
        let suffix = String(UUID().uuidString.prefix(8)).lowercased()
        let maxPrefixLength = max(1, 48 - 1 - suffix.count)
        let cleaned = sanitizeID(name, maxLength: maxPrefixLength)
        if cleaned.isEmpty || cleaned == "theme" {
            return "theme-\(suffix)"
        }
        return "\(cleaned)-\(suffix)"
    }

    public static func sanitizeID(_ raw: String, maxLength: Int = 48) -> String {
        let lowered = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let allowed = lowered.map { ch -> Character in
            if ch.isASCII && (ch.isLetter || ch.isNumber || ch == "-" || ch == "_") {
                return ch
            }
            return "-"
        }
        let collapsed = String(allowed)
            .replacingOccurrences(of: "-+", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-_."))
        guard !collapsed.isEmpty else { return "theme" }
        let clamped = String(collapsed.prefix(max(1, maxLength)))
            .trimmingCharacters(in: CharacterSet(charactersIn: "-_."))
        return clamped.isEmpty ? "theme" : clamped
    }

    /// Generates scoped CSS variables for both light and dark modes plus optional user CSS rules.
    public func generatedCSS() -> String {
        var lines: [String] = []
        lines.append("/* Maki Duo Custom Theme: \(name.replacingOccurrences(of: "*/", with: "* /")) */")

        if forceDark {
            lines.append(cssBlock(selector: "html[data-theme=\"\(selectionID)\"]", palette: dark, includeFont: true))
        } else {
            lines.append(cssBlock(selector: "html[data-theme=\"\(selectionID)\"][data-dark=\"false\"]", palette: light, includeFont: true))
            lines.append(cssBlock(selector: "html[data-theme=\"\(selectionID)\"][data-dark=\"true\"]", palette: dark, includeFont: true))
        }

        let trimmedCSS = customCSS.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedCSS.isEmpty {
            lines.append(trimmedCSS)
        }
        return lines.joined(separator: "\n")
    }

    /// Exports this custom theme as a standalone `.css` file compatible with Maki Duo's Themes folder.
    public func exportedStandaloneCSS() -> String {
        var header = """
        /* maki-theme-name: \(name.replacingOccurrences(of: "*/", with: "* /")) */
        /* maki-theme-force-dark: \(forceDark ? "true" : "false") */

        """
        if forceDark {
            header += cssBlock(selector: ":root, html[data-dark=\"true\"]", palette: dark, includeFont: true)
        } else {
            header += cssBlock(selector: ":root, html[data-dark=\"false\"]", palette: light, includeFont: true)
            header += "\n\n"
            header += cssBlock(selector: "html[data-dark=\"true\"]", palette: dark, includeFont: false)
        }
        let trimmedCSS = customCSS.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedCSS.isEmpty {
            header += "\n\n/* Custom CSS */\n\(trimmedCSS)\n"
        }
        return header
    }

    private func cssBlock(selector: String, palette: ThemeColorPalette, includeFont: Bool) -> String {
        var props: [String] = [
            "  --bg: \(palette.background);",
            "  --fg: \(palette.text);",
            "  --fg-sub: color-mix(in srgb, \(palette.text) 64%, \(palette.background));",
            "  --card: \(palette.codeBackground);",
            "  --border: color-mix(in srgb, \(palette.text) 16%, \(palette.background));",
            "  --accent: \(palette.accent);",
            "  --code-bg: \(palette.codeBackground);",
            "  --maki-indigo: \(palette.accent);",
            "  --maki-cyan: color-mix(in srgb, \(palette.accent) 78%, \(palette.text));"
        ]
        if includeFont {
            props.append("  --font-body: \(font.cssStack);")
        }
        return "\(selector) {\n\(props.joined(separator: "\n"))\n}"
    }

    // MARK: - Built-in & Inspiration Presets

    public static func paletteForBuiltin(_ theme: PreviewTheme) -> (light: ThemeColorPalette, dark: ThemeColorPalette, font: ThemeFontFamily, forceDark: Bool) {
        switch theme {
        case .typoraClean:
            return (
                light: ThemeColorPalette(background: "#FFFFFF", text: "#1D1D1F", accent: "#007AFF", codeBackground: "#F6F8FA"),
                dark: ThemeColorPalette(background: "#181A20", text: "#EEF2F6", accent: "#38BDF8", codeBackground: "#20232B"),
                font: .system,
                forceDark: false
            )
        case .github:
            return (
                light: ThemeColorPalette(background: "#FFFFFF", text: "#1F2328", accent: "#0969DA", codeBackground: "#F6F8FA"),
                dark: ThemeColorPalette(background: "#0D1117", text: "#E6EDF3", accent: "#58A6FF", codeBackground: "#161B22"),
                font: .system,
                forceDark: false
            )
        case .academicPaper:
            return (
                light: ThemeColorPalette(background: "#FBF8F1", text: "#2F271E", accent: "#9C4A1A", codeBackground: "#F3EDE0"),
                dark: ThemeColorPalette(background: "#1F1C18", text: "#EDE5D8", accent: "#E08E55", codeBackground: "#2A251F"),
                font: .serif,
                forceDark: false
            )
        case .nordDark:
            let nordPalette = ThemeColorPalette(background: "#2E3440", text: "#ECEFF4", accent: "#88C0D0", codeBackground: "#3B4252")
            return (
                light: nordPalette,
                dark: nordPalette,
                font: .system,
                forceDark: true
            )
        }
    }

    public static func duplicatedFromBuiltin(_ theme: PreviewTheme, name: String? = nil) -> CustomThemeDefinition {
        let spec = paletteForBuiltin(theme)
        let title = name ?? L10n.tr("common.custom_suffix", theme.displayName)
        return CustomThemeDefinition(
            id: makeID(from: theme.rawValue),
            name: title,
            font: spec.font,
            forceDark: spec.forceDark,
            light: spec.light,
            dark: spec.dark,
            customCSS: ""
        )
    }

    public static var inspirationPresets: [CustomThemeDefinition] {
        [
            CustomThemeDefinition(
                id: "preset-solarized",
                name: "Solarized",
                font: .system,
                forceDark: false,
                light: ThemeColorPalette(background: "#FDF6E3", text: "#586E75", accent: "#268BD2", codeBackground: "#EEE8D5"),
                dark: ThemeColorPalette(background: "#002B36", text: "#93A1A1", accent: "#2AA198", codeBackground: "#073642")
            ),
            CustomThemeDefinition(
                id: "preset-catppuccin",
                name: "Catppuccin",
                font: .system,
                forceDark: false,
                light: ThemeColorPalette(background: "#EFF1F5", text: "#4C4F69", accent: "#8839EF", codeBackground: "#E6E9EF"),
                dark: ThemeColorPalette(background: "#1E1E2E", text: "#CDD6F4", accent: "#CBA6F7", codeBackground: "#313244")
            ),
            CustomThemeDefinition(
                id: "preset-rose-pine",
                name: "Rosé Pine",
                font: .serif,
                forceDark: false,
                light: ThemeColorPalette(background: "#FAF4ED", text: "#575279", accent: "#B4637A", codeBackground: "#F2E9E1"),
                dark: ThemeColorPalette(background: "#191724", text: "#E0DEF4", accent: "#EBBCBA", codeBackground: "#26233A")
            ),
            CustomThemeDefinition(
                id: "preset-forest-ink",
                name: L10n.tr("theme.preset.forest_ink"),
                font: .serif,
                forceDark: false,
                light: ThemeColorPalette(background: "#F5F8F4", text: "#1F2E26", accent: "#2B7A5B", codeBackground: "#EAF0E8"),
                dark: ThemeColorPalette(background: "#141D19", text: "#DCE7E0", accent: "#52B788", codeBackground: "#1C2923")
            ),
            CustomThemeDefinition(
                id: "preset-dracula",
                name: "Dracula",
                font: .system,
                forceDark: true,
                light: ThemeColorPalette(background: "#282A36", text: "#F8F8F2", accent: "#BD93F9", codeBackground: "#343746"),
                dark: ThemeColorPalette(background: "#282A36", text: "#F8F8F2", accent: "#BD93F9", codeBackground: "#343746")
            )
        ]
    }
}

public struct CSSThemeFile: Identifiable, Equatable, Hashable, Sendable {
    public let slug: String
    public let name: String
    public let fileURL: URL
    public let cssContent: String
    public let forceDark: Bool
    public let previewPalette: ThemeColorPalette
    public let darkPreviewPalette: ThemeColorPalette

    public var id: String { "css:\(slug)" }

    public init(slug: String, fileURL: URL, cssContent: String) {
        self.slug = slug
        self.fileURL = fileURL
        self.cssContent = cssContent

        let parsedName = Self.parseHeaderComment(key: "maki-theme-name", in: cssContent)
        self.name = parsedName ?? Self.humanizeSlug(slug)

        let parsedForceDark = Self.parseHeaderComment(key: "maki-theme-force-dark", in: cssContent)?.lowercased()
        if let parsedForceDark {
            self.forceDark = (parsedForceDark == "true" || parsedForceDark == "yes" || parsedForceDark == "1")
        } else {
            self.forceDark = cssContent.contains("color-scheme: dark") && !cssContent.contains("data-dark=\"false\"")
        }

        let defaultBg = self.forceDark ? "#1E222A" : "#FFFFFF"
        let defaultFg = self.forceDark ? "#EEF2F6" : "#1D1D1F"
        let defaultAccent = self.forceDark ? "#38BDF8" : "#007AFF"
        let defaultCode = self.forceDark ? "#282D38" : "#F6F8FA"

        let bg = Self.extractCSSVar("--bg", in: cssContent) ?? defaultBg
        let fg = Self.extractCSSVar("--fg", in: cssContent) ?? defaultFg
        let accent = Self.extractCSSVar("--accent", in: cssContent) ?? defaultAccent
        let codeBg = Self.extractCSSVar("--code-bg", in: cssContent) ?? defaultCode

        let lightPal = ThemeColorPalette(background: bg, text: fg, accent: accent, codeBackground: codeBg)
        self.previewPalette = lightPal

        if let darkBlock = Self.extractDarkBlock(in: cssContent) {
            let dBg = Self.extractCSSVar("--bg", in: darkBlock) ?? "#181A20"
            let dFg = Self.extractCSSVar("--fg", in: darkBlock) ?? "#EEF2F6"
            let dAccent = Self.extractCSSVar("--accent", in: darkBlock) ?? accent
            let dCode = Self.extractCSSVar("--code-bg", in: darkBlock) ?? "#20232B"
            self.darkPreviewPalette = ThemeColorPalette(background: dBg, text: dFg, accent: dAccent, codeBackground: dCode)
        } else {
            self.darkPreviewPalette = lightPal
        }
    }

    private static func extractDarkBlock(in css: String) -> String? {
        let pattern = #"html\[data-dark\s*=\s*["']true["']\][^{]*\{([^}]*)\}"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]) else { return nil }
        let range = NSRange(location: 0, length: (css as NSString).length)
        guard let match = regex.firstMatch(in: css, range: range), match.numberOfRanges > 1 else { return nil }
        return (css as NSString).substring(with: match.range(at: 1))
    }

    private static func humanizeSlug(_ slug: String) -> String {
        let parts = slug
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .split(separator: " ")
        guard !parts.isEmpty else { return slug }
        return parts.map { part in
            guard let first = part.first else { return "" }
            return String(first).uppercased() + part.dropFirst()
        }.joined(separator: " ")
    }

    private static func parseHeaderComment(key: String, in css: String) -> String? {
        let pattern = #"/\*\s*"# + NSRegularExpression.escapedPattern(for: key) + #"\s*:\s*([^*\r\n]+?)\s*\*/"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(location: 0, length: (css as NSString).length)
        guard let match = regex.firstMatch(in: css, range: range), match.numberOfRanges > 1 else { return nil }
        let value = (css as NSString).substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    private static func extractCSSVar(_ variableName: String, in css: String) -> String? {
        let pattern = NSRegularExpression.escapedPattern(for: variableName) + #"\s*:\s*(#[0-9a-fA-F]{3,6})\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(location: 0, length: (css as NSString).length)
        guard let match = regex.firstMatch(in: css, range: range), match.numberOfRanges > 1 else { return nil }
        let raw = (css as NSString).substring(with: match.range(at: 1))
        return ThemeColorPalette.normalizeHex(raw, fallback: "")
    }
}

public enum ThemeSource: String, Equatable, Sendable {
    case builtin
    case custom
    case cssFile
}

public struct ThemeCatalogItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let source: ThemeSource
    public let forceDark: Bool
    public let lightPalette: ThemeColorPalette
    public let darkPalette: ThemeColorPalette

    public init(
        id: String,
        name: String,
        source: ThemeSource,
        forceDark: Bool,
        lightPalette: ThemeColorPalette,
        darkPalette: ThemeColorPalette
    ) {
        self.id = id
        self.name = name
        self.source = source
        self.forceDark = forceDark
        self.lightPalette = lightPalette
        self.darkPalette = darkPalette
    }
}

public struct ResolvedThemeStyle: Equatable, Sendable {
    public let selectionID: String
    public let displayName: String
    public let dataThemeAttr: String
    public let forceDark: Bool
    public let injectedCSS: String
    public let lightBackgroundHex: String
    public let darkBackgroundHex: String
    public let lightAccentHex: String?
    public let darkAccentHex: String?

    public init(
        selectionID: String,
        displayName: String,
        dataThemeAttr: String,
        forceDark: Bool,
        injectedCSS: String,
        lightBackgroundHex: String,
        darkBackgroundHex: String,
        lightAccentHex: String?,
        darkAccentHex: String?
    ) {
        self.selectionID = selectionID
        self.displayName = displayName
        self.dataThemeAttr = dataThemeAttr
        self.forceDark = forceDark
        self.injectedCSS = injectedCSS
        self.lightBackgroundHex = lightBackgroundHex
        self.darkBackgroundHex = darkBackgroundHex
        self.lightAccentHex = lightAccentHex
        self.darkAccentHex = darkAccentHex
    }

    public func effectiveDark(windowIsDark: Bool) -> Bool {
        forceDark ? true : windowIsDark
    }

    public func backgroundHex(isDark: Bool) -> String {
        isDark ? darkBackgroundHex : lightBackgroundHex
    }

    public func accentHex(isDark: Bool) -> String? {
        isDark ? darkAccentHex : lightAccentHex
    }
}

// MARK: - Persistence & Folder Scanner (`CustomThemeStore`)

public enum CustomThemeImportResult: Equatable, Sendable {
    case customThemes([CustomThemeDefinition])
    case cssTheme(CSSThemeFile)
}

public enum CustomThemeError: LocalizedError, Equatable, Sendable {
    case unsupportedFileType(String)
    case invalidJSON(String)
    case emptyCSSFile

    public var errorDescription: String? {
        switch self {
        case .unsupportedFileType(let ext):
            return L10n.tr("theme.error.unsupported_ext", ext)
        case .invalidJSON(let detail):
            return L10n.tr("theme.error.invalid_json", detail)
        case .emptyCSSFile:
            return L10n.tr("theme.error.empty_css")
        }
    }
}

public struct CustomThemeStore: Sendable {
    public let themesDirectoryURL: URL

    private static let jsonFilename = "custom-themes.json"
    public static let baseUserCSSFilename = "base.user.css"

    public init(themesDirectoryURL: URL? = nil) {
        if let customDir = themesDirectoryURL {
            self.themesDirectoryURL = customDir
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
            self.themesDirectoryURL = appSupport
                .appendingPathComponent("Maki Duo", isDirectory: true)
                .appendingPathComponent("Themes", isDirectory: true)
        }
    }

    public var customThemesFileURL: URL {
        themesDirectoryURL.appendingPathComponent(Self.jsonFilename)
    }

    public var baseUserCSSURL: URL {
        themesDirectoryURL.appendingPathComponent(Self.baseUserCSSFilename)
    }

    public func ensureDirectoryExists() throws {
        try FileManager.default.createDirectory(at: themesDirectoryURL, withIntermediateDirectories: true)
    }

    public func loadCustomThemes() -> [CustomThemeDefinition] {
        guard let data = try? Data(contentsOf: customThemesFileURL) else { return [] }
        let decoder = JSONDecoder()
        if let list = try? decoder.decode([CustomThemeDefinition].self, from: data) {
            return list
        }
        return []
    }

    public func saveCustomThemes(_ themes: [CustomThemeDefinition]) throws {
        try ensureDirectoryExists()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(themes)
        try data.write(to: customThemesFileURL, options: .atomic)
    }

    /// Scans `Themes/*.css` ignoring Typora-style override files (`base.user.css` and `<theme>.user.css`).
    public func loadCSSThemes() -> [CSSThemeFile] {
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: themesDirectoryURL,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var results: [CSSThemeFile] = []
        for url in entries {
            let filename = url.lastPathComponent
            let lowered = filename.lowercased()
            guard lowered.hasSuffix(".css") else { continue }
            if lowered == Self.baseUserCSSFilename || lowered.hasSuffix(".user.css") {
                continue
            }
            guard let content = try? String(contentsOf: url, encoding: .utf8),
                  !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                continue
            }
            let slug = (filename as NSString).deletingPathExtension
            results.append(CSSThemeFile(slug: slug, fileURL: url, cssContent: content))
        }

        return results.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    public func loadBaseUserCSS() -> String? {
        guard let content = try? String(contentsOf: baseUserCSSURL, encoding: .utf8) else { return nil }
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    public func loadThemeUserCSS(forSlug slug: String) -> String? {
        let trimmedSlug = slug.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSlug.isEmpty else { return nil }

        var candidates: [String] = []
        if !trimmedSlug.contains("/") && !trimmedSlug.contains("\\") && !trimmedSlug.contains("..") {
            candidates.append(trimmedSlug)
        }
        let sanitized = CustomThemeDefinition.sanitizeID(trimmedSlug)
        if !candidates.contains(sanitized) {
            candidates.append(sanitized)
        }

        for stem in candidates {
            let url = themesDirectoryURL.appendingPathComponent("\(stem).user.css")
            if let content = try? String(contentsOf: url, encoding: .utf8) {
                let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    return trimmed
                }
            }
        }
        return nil
    }

    public func importThemeFile(from sourceURL: URL, existingCustomThemes: [CustomThemeDefinition]) throws -> CustomThemeImportResult {
        try ensureDirectoryExists()
        let ext = sourceURL.pathExtension.lowercased()
        switch ext {
        case "json":
            let data = try Data(contentsOf: sourceURL)
            let decoder = JSONDecoder()
            var imported: [CustomThemeDefinition]
            if let single = try? decoder.decode(CustomThemeDefinition.self, from: data) {
                imported = [single]
            } else if let list = try? decoder.decode([CustomThemeDefinition].self, from: data), !list.isEmpty {
                imported = list
            } else {
                throw CustomThemeError.invalidJSON(L10n.tr("theme.error.invalid_json_file"))
            }

            var merged = existingCustomThemes
            var savedItems: [CustomThemeDefinition] = []
            for item in imported {
                let sanitized = CustomThemeDefinition(
                    id: item.id,
                    name: item.name,
                    font: item.font,
                    forceDark: item.forceDark,
                    light: item.light,
                    dark: item.dark,
                    customCSS: item.customCSS
                )
                if let idx = merged.firstIndex(where: { $0.id == sanitized.id }) {
                    merged[idx] = sanitized
                } else {
                    merged.append(sanitized)
                }
                savedItems.append(sanitized)
            }
            try saveCustomThemes(merged)
            return .customThemes(savedItems)

        case "css":
            let content = try String(contentsOf: sourceURL, encoding: .utf8)
            guard !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw CustomThemeError.emptyCSSFile
            }
            let baseSlug = CustomThemeDefinition.sanitizeID((sourceURL.lastPathComponent as NSString).deletingPathExtension)
            var candidateSlug = baseSlug
            var destURL = themesDirectoryURL.appendingPathComponent("\(candidateSlug).css")
            var counter = 2
            while FileManager.default.fileExists(atPath: destURL.path) && destURL.standardizedFileURL != sourceURL.standardizedFileURL {
                candidateSlug = "\(baseSlug)-\(counter)"
                destURL = themesDirectoryURL.appendingPathComponent("\(candidateSlug).css")
                counter += 1
            }
            if destURL.standardizedFileURL != sourceURL.standardizedFileURL {
                try content.write(to: destURL, atomically: true, encoding: .utf8)
            }
            return .cssTheme(CSSThemeFile(slug: candidateSlug, fileURL: destURL, cssContent: content))

        default:
            throw CustomThemeError.unsupportedFileType(ext)
        }
    }

    public func deleteCSSTheme(slug: String) throws {
        let url = themesDirectoryURL.appendingPathComponent("\(slug).css")
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
    }

    public func createStarterCSSFile(named title: String = "My Custom Theme") throws -> CSSThemeFile {
        try ensureDirectoryExists()
        let baseSlug = CustomThemeDefinition.sanitizeID(title)
        var slug = baseSlug
        var url = themesDirectoryURL.appendingPathComponent("\(slug).css")
        var counter = 2
        while FileManager.default.fileExists(atPath: url.path) {
            slug = "\(baseSlug)-\(counter)"
            url = themesDirectoryURL.appendingPathComponent("\(slug).css")
            counter += 1
        }
        let template = Self.starterCSSContent(title: title)
        try template.write(to: url, atomically: true, encoding: .utf8)
        return CSSThemeFile(slug: slug, fileURL: url, cssContent: template)
    }

    public func ensureBaseUserCSSExists() throws -> URL {
        try ensureDirectoryExists()
        if !FileManager.default.fileExists(atPath: baseUserCSSURL.path) {
            let template = L10n.tr("theme.template.base_user_css_comment")
            try template.write(to: baseUserCSSURL, atomically: true, encoding: .utf8)
        }
        return baseUserCSSURL
    }

    public static func starterCSSContent(title: String) -> String {
        let headerComment = L10n.tr("theme.template.starter_css_header")
        let detailComment = L10n.tr("theme.template.starter_css_detail")
        return """
        /* maki-theme-name: \(title) */
        /* maki-theme-force-dark: false */
        /*
        \(headerComment)
         */

        :root, html[data-dark="false"] {
          --bg: #FAF9F5;
          --fg: #1F2421;
          --fg-sub: #5B6660;
          --card: #F1EFE8;
          --border: #DDD9CE;
          --accent: #2B6CB0;
          --code-bg: #F1EFE8;
          --font-body: -apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", sans-serif;
        }

        html[data-dark="true"] {
          --bg: #171A1F;
          --fg: #E8ECF2;
          --fg-sub: #9BA4B4;
          --card: #20252E;
          --border: #313846;
          --accent: #63B3ED;
          --code-bg: #20252E;
        }

        \(detailComment)
        #doc-container h1 {
          letter-spacing: -0.02em;
        }
        """
    }

    /// Resolves any selected theme ID into a concrete style payload (including `base.user.css` & `<theme>.user.css`).
    public func resolveTheme(
        selectedID: String,
        customThemes: [CustomThemeDefinition],
        cssThemes: [CSSThemeFile]
    ) -> ResolvedThemeStyle {
        let baseOverride = loadBaseUserCSS()

        func combineCSS(_ primary: String, themeSlug: String) -> String {
            var chunks: [String] = []
            let trimmedPrimary = primary.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedPrimary.isEmpty { chunks.append(trimmedPrimary) }
            if let baseOverride { chunks.append("/* base.user.css */\n" + baseOverride) }
            if let themeOverride = loadThemeUserCSS(forSlug: themeSlug) {
                chunks.append("/* \(themeSlug).user.css */\n" + themeOverride)
            }
            return chunks.joined(separator: "\n\n")
        }

        // 1. Custom visual theme (`custom:<id>`)
        if selectedID.hasPrefix("custom:") {
            let targetID = String(selectedID.dropFirst("custom:".count))
            if let custom = customThemes.first(where: { $0.id == targetID }) {
                return ResolvedThemeStyle(
                    selectionID: custom.selectionID,
                    displayName: custom.name,
                    dataThemeAttr: custom.selectionID,
                    forceDark: custom.forceDark,
                    injectedCSS: combineCSS(custom.generatedCSS(), themeSlug: custom.id),
                    lightBackgroundHex: custom.light.background,
                    darkBackgroundHex: custom.dark.background,
                    lightAccentHex: custom.light.accent,
                    darkAccentHex: custom.dark.accent
                )
            }
        }

        // 2. Folder `.css` theme (`css:<slug>`)
        if selectedID.hasPrefix("css:") {
            let slug = String(selectedID.dropFirst("css:".count))
            if let cssFile = cssThemes.first(where: { $0.slug == slug }) {
                return ResolvedThemeStyle(
                    selectionID: cssFile.id,
                    displayName: cssFile.name,
                    dataThemeAttr: cssFile.id,
                    forceDark: cssFile.forceDark,
                    injectedCSS: combineCSS(cssFile.cssContent, themeSlug: cssFile.slug),
                    lightBackgroundHex: cssFile.previewPalette.background,
                    darkBackgroundHex: cssFile.darkPreviewPalette.background,
                    lightAccentHex: cssFile.previewPalette.accent,
                    darkAccentHex: cssFile.darkPreviewPalette.accent
                )
            }
        }

        // 3. Built-in theme (or safe fallback to Typora)
        let builtin = PreviewTheme(rawValue: selectedID) ?? .typoraClean
        let spec = CustomThemeDefinition.paletteForBuiltin(builtin)
        return ResolvedThemeStyle(
            selectionID: builtin.rawValue,
            displayName: builtin.displayName,
            dataThemeAttr: builtin.rawValue,
            forceDark: spec.forceDark,
            injectedCSS: combineCSS("", themeSlug: builtin.rawValue),
            lightBackgroundHex: spec.light.background,
            darkBackgroundHex: spec.dark.background,
            lightAccentHex: nil,
            darkAccentHex: nil
        )
    }

    public func buildCatalog(
        customThemes: [CustomThemeDefinition],
        cssThemes: [CSSThemeFile]
    ) -> [ThemeCatalogItem] {
        var items: [ThemeCatalogItem] = PreviewTheme.allCases.map { builtin in
            let spec = CustomThemeDefinition.paletteForBuiltin(builtin)
            return ThemeCatalogItem(
                id: builtin.rawValue,
                name: builtin.displayName,
                source: .builtin,
                forceDark: spec.forceDark,
                lightPalette: spec.light,
                darkPalette: spec.dark
            )
        }

        items.append(contentsOf: customThemes.map { theme in
            ThemeCatalogItem(
                id: theme.selectionID,
                name: theme.name,
                source: .custom,
                forceDark: theme.forceDark,
                lightPalette: theme.light,
                darkPalette: theme.dark
            )
        })

        items.append(contentsOf: cssThemes.map { file in
            ThemeCatalogItem(
                id: file.id,
                name: file.name,
                source: .cssFile,
                forceDark: file.forceDark,
                lightPalette: file.previewPalette,
                darkPalette: file.darkPreviewPalette
            )
        })

        return items
    }
}
