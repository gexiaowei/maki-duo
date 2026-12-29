import Foundation

public enum AppLanguage: String, CaseIterable, Identifiable, Codable, Sendable {
    case system = "system"
    case simplifiedChinese = "zh-Hans"
    case english = "en"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system:
            return L10n.tr("language.follow_system")
        case .simplifiedChinese:
            return "简体中文"
        case .english:
            return "English"
        }
    }
}

public enum ResolvedAppLanguage: String, CaseIterable, Equatable, Hashable, Sendable {
    case simplifiedChinese = "zh-Hans"
    case english = "en"

    public var localeIdentifier: String { rawValue }

    public var htmlLang: String {
        switch self {
        case .simplifiedChinese: return "zh-CN"
        case .english: return "en"
        }
    }

    public var locale: Locale {
        Locale(identifier: rawValue)
    }
}

public enum AppLanguageResolver {
    public static func systemPreferredLanguages() -> [String] {
        if let global = UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain),
           let langs = global["AppleLanguages"] as? [String],
           !langs.isEmpty {
            return langs
        }
        return Locale.preferredLanguages
    }

    public static func resolve(
        _ preference: AppLanguage,
        systemPreferredLanguages: [String] = AppLanguageResolver.systemPreferredLanguages()
    ) -> ResolvedAppLanguage {
        switch preference {
        case .simplifiedChinese:
            return .simplifiedChinese
        case .english:
            return .english
        case .system:
            for code in systemPreferredLanguages {
                let lower = code.lowercased()
                if lower.hasPrefix("zh") {
                    return .simplifiedChinese
                }
                if lower.hasPrefix("en") {
                    return .english
                }
            }
            return .english
        }
    }
}

public enum L10n {
    private static let lock = NSLock()
    private static var _currentLanguage: ResolvedAppLanguage = {
        let raw = UserDefaults.standard.string(forKey: "maki.appLanguage") ?? AppLanguage.system.rawValue
        let pref = AppLanguage(rawValue: raw) ?? .system
        return AppLanguageResolver.resolve(pref)
    }()
    private static var cachedTables: [ResolvedAppLanguage: [String: String]] = [:]

    public static var currentLanguage: ResolvedAppLanguage {
        lock.lock()
        defer { lock.unlock() }
        return _currentLanguage
    }

    public static func setLanguage(_ language: ResolvedAppLanguage) {
        lock.lock()
        _currentLanguage = language
        lock.unlock()
    }

    public static func tr(_ key: String) -> String {
        string(key, language: currentLanguage)
    }

    public static func tr(_ key: String, _ args: CVarArg...) -> String {
        let format = string(key, language: currentLanguage)
        return String(format: format, locale: currentLanguage.locale, arguments: args)
    }

    public static func string(_ key: String, language: ResolvedAppLanguage) -> String {
        let table = loadTable(for: language)
        if let value = table[key] {
            return value
        }
        if language != .english, let fallback = loadTable(for: .english)[key] {
            return fallback
        }
        if language != .simplifiedChinese, let fallback = loadTable(for: .simplifiedChinese)[key] {
            return fallback
        }
        return key
    }

    public static func allKeys(for language: ResolvedAppLanguage) -> Set<String> {
        Set(loadTable(for: language).keys)
    }

    public static func stringsTable(for language: ResolvedAppLanguage) -> [String: String] {
        loadTable(for: language)
    }

    private static func loadTable(for language: ResolvedAppLanguage) -> [String: String] {
        lock.lock()
        if let cached = cachedTables[language] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let loaded = readStringsFile(for: language)

        lock.lock()
        cachedTables[language] = loaded
        lock.unlock()
        return loaded
    }

    private static func readStringsFile(for language: ResolvedAppLanguage) -> [String: String] {
        let candidates = candidateStringsURLs(for: language)
        for url in candidates {
            if let dict = NSDictionary(contentsOf: url) as? [String: String] {
                return dict
            }
        }
        return [:]
    }

    private static func candidateStringsURLs(for language: ResolvedAppLanguage) -> [URL] {
        var urls: [URL] = []
        let lprojName = "\(language.rawValue).lproj"

        // 1. Packaged macOS .app bundle: Contents/Resources/<lang>.lproj/Localizable.strings
        if let mainRes = Bundle.main.resourceURL {
            urls.append(
                mainRes
                    .appendingPathComponent(lprojName, isDirectory: true)
                    .appendingPathComponent("Localizable.strings")
            )
            // 2. Packaged SwiftPM resource bundle inside .app/Contents/Resources/
            urls.append(
                mainRes
                    .appendingPathComponent("MakiDuo_MakiDuoCore.bundle", isDirectory: true)
                    .appendingPathComponent(lprojName, isDirectory: true)
                    .appendingPathComponent("Localizable.strings")
            )
        }

        // 3. Direct Bundle.main lookup
        if let mainURL = Bundle.main.url(
            forResource: "Localizable",
            withExtension: "strings",
            subdirectory: nil,
            localization: language.rawValue
        ) {
            urls.append(mainURL)
        }

        // 4. SwiftPM Bundle.module (for `swift run` and `MakiDuoTestRunner`).
        // Avoid invoking Bundle.module when running inside a packaged `.app` where we already checked Contents/Resources.
        if Bundle.main.bundleURL.pathExtension != "app" {
            if let modURL = Bundle.module.url(
                forResource: "Localizable",
                withExtension: "strings",
                subdirectory: nil,
                localization: language.rawValue
            ) {
                urls.append(modURL)
            }
            if let modRes = Bundle.module.resourceURL {
                urls.append(
                    modRes
                        .appendingPathComponent(lprojName, isDirectory: true)
                        .appendingPathComponent("Localizable.strings")
                )
            }
        }

        return urls
    }
}
