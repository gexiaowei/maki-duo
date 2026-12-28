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

        if failures > 0 {
            fputs("FAILED: \(failures) assertion(s) failed.\n", stderr)
            Foundation.exit(1)
        } else {
            print("✅ ALL \(passed) MakiDuoCore unit assertions passed!")
        }
    }
}
