import Foundation
import MakiDuoCore

private var failures = 0
private var passed = 0

func expect(_ condition: @autoclosure () -> Bool, _ message: String, line: Int = #line) {
    if condition() {
        passed += 1
    } else {
        failures += 1
        fputs("❌ FAIL (line \(line)): \(message)\n", stderr)
    }
}

func expectEqual<T: Equatable>(_ actual: T, _ expected: T, _ label: String = "", line: Int = #line) {
    if actual == expected {
        passed += 1
    } else {
        failures += 1
        fputs("❌ FAIL (line \(line)) \(label): expected \(expected), got \(actual)\n", stderr)
    }
}

@main
enum MakiDuoTestRunner {
    static func main() throws {
        print("Running MakiDuoCore test suite...")

        // 1. Outline ignores `#` inside fenced code blocks & parses `lang:filepath`
        let md = """
        # 1. 系统架构总览

        正文介绍 `inline # not heading`

        ```python:scripts/deploy.py
        # This Python comment MUST NOT appear in TOC!
        ## Neither should this!
        print("ok")
        ```

        ## 1.1 接口幂等设计
        ## 1.1 接口幂等设计

        > [!WARNING]
        > 注意锁粒度
        """
        let analysis = MarkdownAnalyzer.analyze(md)
        expectEqual(analysis.outline.count, 3, "Outline count")
        expectEqual(analysis.outline[0].title, "1. 系统架构总览", "H1 title")
        expectEqual(analysis.outline[0].level, 1, "H1 level")
        expectEqual(analysis.outline[1].slug, "11-接口幂等设计", "First H2 slug")
        expectEqual(analysis.outline[2].slug, "11-接口幂等设计-1", "Duplicate H2 deduplicated slug")

        let codeTokens = analysis.tokens.compactMap { tok -> (String, String?)? in
            if case let .fencedCodeBlock(lang, path, _) = tok.kind { return (lang, path) }
            return nil
        }
        expectEqual(codeTokens.count, 1, "Code fence count")
        expectEqual(codeTokens[0].0, "python", "Code language")
        expectEqual(codeTokens[0].1, "scripts/deploy.py", "Code filepath header")

        // 2. Smart list continuation & empty-item exit
        let ordered = "1. 第一步"
        let rep1 = EditorCommands.smartNewline(in: ordered, selectedRange: NSRange(location: (ordered as NSString).length, length: 0))
        expectEqual(rep1?.replacementText, "\n2. ", "Ordered list continuation")

        let task = "  - [x] 已完成任务"
        let rep2 = EditorCommands.smartNewline(in: task, selectedRange: NSRange(location: (task as NSString).length, length: 0))
        expectEqual(rep2?.replacementText, "\n  - [ ] ", "Task list continuation")

        let emptyBullet = "- "
        let rep3 = EditorCommands.smartNewline(in: emptyBullet, selectedRange: NSRange(location: 2, length: 0))
        expectEqual(rep3?.replacementText, "", "Empty list auto-exit")
        expectEqual(rep3?.replaceRange, NSRange(location: 0, length: 2), "Empty list replace range")

        // 3. Inline bold wrap & preview checkbox writeback
        let raw = "Hello Maki Duo"
        let wrapped = EditorCommands.toggleInlineWrap(in: raw, selectedRange: NSRange(location: 6, length: 8), marker: "**")
        expectEqual(wrapped.replacementText, "**Maki Duo**", "Bold wrap")

        let bolded = "Hello **Maki Duo**"
        let unwrapped = EditorCommands.toggleInlineWrap(in: bolded, selectedRange: NSRange(location: 8, length: 8), marker: "**")
        expectEqual(unwrapped.replacementText, "Maki Duo", "Bold unwrap")
        expectEqual(unwrapped.replaceRange, NSRange(location: 6, length: 12), "Bold unwrap outer range")

        let checklist = "# Todo\n- [ ] 写单测\n- [x] 图标设计"
        let toggled = EditorCommands.toggleTaskCheckbox(in: checklist, oneBasedLine: 2)
        expectEqual(toggled, "# Todo\n- [x] 写单测\n- [x] 图标设计", "Checkbox line writeback")

        // 4. Untitled image paste staging & auto-migration upon Cmd+S save
        let tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("MakiDuoTest-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let stagingBase = tempRoot.appendingPathComponent("Staging", isDirectory: true)
        let manager = ImageAssetManager(stagingSessionID: "session-1", customStagingBase: stagingBase)
        let fakePNG = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        let fixedDate = Date(timeIntervalSince1970: 1_700_000_000)

        let saved = try manager.saveImageData(fakePNG, documentURL: nil, policy: .perDocumentAssets, altText: "架构图", now: fixedDate)
        expect(FileManager.default.fileExists(atPath: saved.absoluteURL.path), "Staged image exists")
        expect(saved.relativeMarkdownPath.hasPrefix("Untitled.assets/img-"), "Staged relative path prefix")

        let draftMD = "# 草稿\n\n\(saved.markdownSnippet)\n"
        let targetDocURL = tempRoot.appendingPathComponent("Docs/order-design.md")
        let migratedMD = try manager.migrateStagedAssetsUponSave(to: targetDocURL, currentMarkdown: draftMD)
        expect(migratedMD.contains("order-design.assets/img-"), "Migrated markdown path rewrite")
        let migratedDir = tempRoot.appendingPathComponent("Docs/order-design.assets")
        let migratedFiles = try FileManager.default.contentsOfDirectory(atPath: migratedDir.path)
        expectEqual(migratedFiles.count, 1, "Migrated asset file count")

        // 5. LocalLinkRouter resolution
        let routerDir = tempRoot.appendingPathComponent("Router", isDirectory: true)
        try FileManager.default.createDirectory(at: routerDir, withIntermediateDirectories: true)
        let existingNote = routerDir.appendingPathComponent("api-spec.md")
        try "# API".write(to: existingNote, atomically: true, encoding: .utf8)
        let existingPDF = routerDir.appendingPathComponent("protocol.pdf")
        try Data([0x25, 0x50]).write(to: existingPDF)

        expectEqual(LocalLinkRouter.resolve(href: "#11-接口幂等", baseDirectoryURL: routerDir), .scrollToAnchor("11-接口幂等"))
        expectEqual(LocalLinkRouter.resolve(href: "./api-spec.md#auth", baseDirectoryURL: routerDir), .openMarkdownDocument(url: existingNote.standardizedFileURL, anchor: "auth"))
        let missingNote = routerDir.appendingPathComponent("next-phase.md").standardizedFileURL
        expectEqual(LocalLinkRouter.resolve(href: "next-phase.md", baseDirectoryURL: routerDir), .promptCreateMarkdownDocument(url: missingNote))
        expectEqual(LocalLinkRouter.resolve(href: "./protocol.pdf", baseDirectoryURL: routerDir), .openLocalFileWithSystem(url: existingPDF.standardizedFileURL))
        expectEqual(LocalLinkRouter.resolve(href: "https://developer.apple.com", baseDirectoryURL: routerDir), .openExternalURL(url: URL(string: "https://developer.apple.com")!))

        // 6. CustomThemeDefinition & CustomThemeStore (Visual JSON themes + Folder CSS themes + User CSS overrides)
        expect(ThemeColorPalette.isValidHex("#1A2b3C"), "Valid 6-digit hex")
        expect(!ThemeColorPalette.isValidHex("#12345"), "Invalid 5-digit hex")
        expectEqual(ThemeColorPalette.normalizeHex("abc", fallback: "#000000"), "#AABBCC", "3-digit hex expansion")
        expectEqual(ThemeColorPalette.normalizeHex("invalid", fallback: "#123456"), "#123456", "Invalid hex fallback")

        let themesDir = tempRoot.appendingPathComponent("Themes", isDirectory: true)
        let themeStore = CustomThemeStore(themesDirectoryURL: themesDir)
        let customTheme = CustomThemeDefinition(
            id: "review-blue",
            name: "评审蓝",
            font: .serif,
            forceDark: false,
            light: ThemeColorPalette(background: "#FFFFFF", text: "#18212F", accent: "#185ABB", codeBackground: "#F0F4FA"),
            dark: ThemeColorPalette(background: "#161D28", text: "#E9EFF7", accent: "#83BEFF", codeBackground: "#202B3B"),
            customCSS: "#doc-container h1 { border-bottom-width: 2px; }"
        )
        try themeStore.saveCustomThemes([customTheme])
        let reloadedCustom = themeStore.loadCustomThemes()
        expectEqual(reloadedCustom.count, 1, "Reloaded custom themes count")
        expectEqual(reloadedCustom[0], customTheme, "Custom theme JSON round-trip")

        let generatedCSS = customTheme.generatedCSS()
        expect(generatedCSS.contains("--accent: #185ABB;"), "Generated light accent variable")
        expect(generatedCSS.contains("--accent: #83BEFF;"), "Generated dark accent variable")
        expect(generatedCSS.contains("border-bottom-width: 2px;"), "Generated custom CSS preserved")

        // Starter CSS theme & Typora-style user CSS override files
        let starterCSS = try themeStore.createStarterCSSFile(named: "Ocean Breeze")
        let baseOverrideURL = try themeStore.ensureBaseUserCSSExists()
        try "#doc-container p { letter-spacing: 0.01em; }".write(to: baseOverrideURL, atomically: true, encoding: .utf8)
        let perThemeOverrideURL = themesDir.appendingPathComponent("review-blue.user.css")
        try "#doc-container h2 { color: var(--accent); }".write(to: perThemeOverrideURL, atomically: true, encoding: .utf8)

        let discoveredCSS = themeStore.loadCSSThemes()
        expectEqual(discoveredCSS.count, 1, "Only standalone .css themes discovered (ignores *.user.css)")
        expectEqual(discoveredCSS[0].name, "Ocean Breeze", "CSS theme name parsed from header comment")

        let resolvedCustom = themeStore.resolveTheme(selectedID: customTheme.selectionID, customThemes: reloadedCustom, cssThemes: discoveredCSS)
        expectEqual(resolvedCustom.displayName, "评审蓝", "Resolved custom theme display name")
        expectEqual(resolvedCustom.lightAccentHex, "#185ABB", "Resolved custom light accent")
        expectEqual(resolvedCustom.darkAccentHex, "#83BEFF", "Resolved custom dark accent")
        expect(resolvedCustom.injectedCSS.contains("base.user.css"), "Global base.user.css injected")
        expect(resolvedCustom.injectedCSS.contains("review-blue.user.css"), "Per-theme user.css injected")

        let resolvedCSS = themeStore.resolveTheme(selectedID: starterCSS.id, customThemes: reloadedCustom, cssThemes: discoveredCSS)
        expectEqual(resolvedCSS.displayName, "Ocean Breeze", "Resolved CSS theme name")
        expectEqual(resolvedCSS.lightBackgroundHex, "#FAF9F5", "CSS light --bg extracted")
        expectEqual(resolvedCSS.darkBackgroundHex, "#171A1F", "CSS dark --bg extracted")

        // Fallback to Typora when active custom theme no longer exists
        let missingResolved = themeStore.resolveTheme(selectedID: "custom:deleted-theme", customThemes: reloadedCustom, cssThemes: discoveredCSS)
        expectEqual(missingResolved.selectionID, PreviewTheme.typoraClean.rawValue, "Missing theme safely falls back to Typora")

        // Import standalone JSON & CSS files
        let importSourceJSON = tempRoot.appendingPathComponent("imported.json")
        let jsonToImport = CustomThemeDefinition.duplicatedFromBuiltin(.academicPaper, name: "学术暖纸")
        let encodedImport = try JSONEncoder().encode(jsonToImport)
        try encodedImport.write(to: importSourceJSON)
        let importJSONRes = try themeStore.importThemeFile(from: importSourceJSON, existingCustomThemes: reloadedCustom)
        if case let .customThemes(importedList) = importJSONRes {
            expectEqual(importedList.count, 1, "Imported single JSON theme")
            expectEqual(importedList[0].name, "学术暖纸", "Imported theme name")
        } else {
            expect(false, "Expected customThemes import result")
        }

        let importSourceCSS = tempRoot.appendingPathComponent("nordic-mint.css")
        try "/* maki-theme-name: Nordic Mint */\n:root { --bg: #F2FAF6; --fg: #122620; --accent: #0F9D58; }".write(to: importSourceCSS, atomically: true, encoding: .utf8)
        let importCSSRes = try themeStore.importThemeFile(from: importSourceCSS, existingCustomThemes: themeStore.loadCustomThemes())
        if case let .cssTheme(importedCSS) = importCSSRes {
            expectEqual(importedCSS.name, "Nordic Mint", "Imported CSS theme name")
            expectEqual(importedCSS.previewPalette.accent, "#0F9D58", "Imported CSS accent extracted")
        } else {
            expect(false, "Expected cssTheme import result")
        }

        try themeStore.deleteCSSTheme(slug: starterCSS.slug)
        expectEqual(themeStore.loadCSSThemes().count, 1, "Deleted starter CSS theme leaves imported CSS theme")

        // Regression: long theme names (>= 48 ASCII chars) preserve unique UUID suffixes in generated IDs
        let longName = String(repeating: "a", count: 60)
        let draft1 = CustomThemeDefinition(
            id: CustomThemeDefinition.makeID(from: longName),
            name: longName,
            light: ThemeColorPalette(background: "#FFFFFF", text: "#111111", accent: "#0055FF", codeBackground: "#F5F5F5"),
            dark: ThemeColorPalette(background: "#111111", text: "#EEEEEE", accent: "#66AAFF", codeBackground: "#222222")
        )
        let draft2 = CustomThemeDefinition(
            id: CustomThemeDefinition.makeID(from: longName),
            name: longName,
            light: ThemeColorPalette(background: "#FFFFFF", text: "#111111", accent: "#0055FF", codeBackground: "#F5F5F5"),
            dark: ThemeColorPalette(background: "#111111", text: "#EEEEEE", accent: "#66AAFF", codeBackground: "#222222")
        )
        expect(draft1.id.count <= 48 && draft2.id.count <= 48, "Generated IDs stay within 48 chars")
        expect(draft1.id != draft2.id, "Two drafts from long theme name keep distinct UUID suffixes")

        // Regression: CSS themes with spaces or non-ASCII filenames match their companion `<stem>.user.css`
        let spacedCSSURL = themesDir.appendingPathComponent("My Theme.css")
        let spacedOverrideURL = themesDir.appendingPathComponent("My Theme.user.css")
        try ":root { --bg: #FFFDF7; --fg: #222222; --accent: #2266AA; }".write(to: spacedCSSURL, atomically: true, encoding: .utf8)
        try "#doc-container h1 { text-transform: uppercase; }".write(to: spacedOverrideURL, atomically: true, encoding: .utf8)

        let cjkCSSURL = themesDir.appendingPathComponent("青墨主题.css")
        let cjkOverrideURL = themesDir.appendingPathComponent("青墨主题.user.css")
        try ":root { --bg: #F6F8F5; --fg: #1F2622; --accent: #2B6B5B; }".write(to: cjkCSSURL, atomically: true, encoding: .utf8)
        try "#doc-container h2 { border-left: 3px solid var(--accent); }".write(to: cjkOverrideURL, atomically: true, encoding: .utf8)

        let discoveredAfterSpaced = themeStore.loadCSSThemes()
        let resolvedSpaced = themeStore.resolveTheme(selectedID: "css:My Theme", customThemes: reloadedCustom, cssThemes: discoveredAfterSpaced)
        expect(resolvedSpaced.injectedCSS.contains("text-transform: uppercase;"), "Spaced CSS theme loads matching 'My Theme.user.css'")
        let resolvedCJK = themeStore.resolveTheme(selectedID: "css:青墨主题", customThemes: reloadedCustom, cssThemes: discoveredAfterSpaced)
        expect(resolvedCJK.injectedCSS.contains("border-left: 3px solid var(--accent);"), "Non-ASCII CSS theme loads matching '青墨主题.user.css'")

        if failures > 0 {
            fputs("FAILED: \(failures) assertion(s) failed.\n", stderr)
            Foundation.exit(1)
        } else {
            print("✅ ALL \(passed) MakiDuoCore unit assertions passed!")
        }
    }
}
