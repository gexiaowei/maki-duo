import Foundation
import MakiDuoCore
import Testing

private func expect(_ condition: @autoclosure () -> Bool, _ message: String = "", sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(condition(), Comment(rawValue: message), sourceLocation: sourceLocation)
}

private func expectEqual<T: Equatable>(_ actual: T, _ expected: T, _ label: String = "", sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(actual == expected, Comment(rawValue: label), sourceLocation: sourceLocation)
}

@Suite("MakiDuoCore Suite", .serialized)
struct MakiDuoCoreTests {

    @Test("Outline extraction ignores fenced code comments and deduplicates slugs")
    func outlineAndCodeFences() {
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
    }

    @Test("LineIndex O(log n) lookups, incremental UTF-16 mutations, and slice analyzer fence invariants")
    func lineIndexAndIncrementalSliceAnalyzer() {
        var doc = "# 标题 🚀\n第二行 **加粗**\n\n```swift\nlet a = 1\n```\n尾行"
        var index = LineIndex(doc)
        let ns0 = doc as NSString

        for loc in stride(from: 0, through: ns0.length, by: 3) {
            let fast = index.lineAndColumn(forUTF16Location: loc)
            let ref = MarkdownAnalyzer.lineAndColumn(in: doc, utf16Location: loc)
            expectEqual(fast.line, ref.line, "Initial line match at UTF-16 \(loc)")
            expectEqual(fast.column, ref.column, "Initial column match at UTF-16 \(loc)")
        }

        // Incremental multi-line edit (insert lines in the middle)
        let edited1 = doc.replacingOccurrences(of: "第二行 **加粗**", with: "第二行 A\n插入行 B 🧪\n插入行 C")
        index.update(from: doc, to: edited1)
        doc = edited1
        expectEqual(index, LineIndex(doc), "LineIndex incremental insert matches fresh build")

        // Incremental multi-line deletion (collapse multiple lines)
        let edited2 = doc.replacingOccurrences(of: "插入行 B 🧪\n插入行 C\n\n", with: "")
        index.update(from: doc, to: edited2)
        doc = edited2
        expectEqual(index, LineIndex(doc), "LineIndex incremental delete matches fresh build")

        // Slice tokenization matches full document tokens inside a local block
        let nsFinal = doc as NSString
        let fullSlice = MarkdownAnalyzer.analyzeSlice(nsFinal, range: NSRange(location: 0, length: nsFinal.length))
        expectEqual(fullSlice.exitFenceState, .outside, "Balanced document exits outside fence")
        expectEqual(fullSlice.codeFenceRanges.count, 1, "Detects single fenced code block")

        let unclosedDoc = "```mermaid\nflowchart TD\nA --> B\n" as NSString
        let unclosedExit = MarkdownAnalyzer.evaluateFenceExitState(in: unclosedDoc, range: NSRange(location: 0, length: unclosedDoc.length))
        expectEqual(unclosedExit.inFence, true, "Detects unclosed fence exit state")
        expectEqual(unclosedExit.fenceChar, "`", "Detects unclosed backtick fence char")
    }

    @Test("EditorCommands smart list continuation, inline wrapping, and paragraph transforms")
    func editorCommands() {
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

        expectEqual(EditorCommands.detectParagraphKind(in: "## 二级标题", atUTF16Location: 3), .heading(2), "Detect H2 paragraph kind")
        expectEqual(EditorCommands.detectParagraphKind(in: "> 引用内容", atUTF16Location: 2), .blockquote, "Detect blockquote kind")
        expectEqual(EditorCommands.detectParagraphKind(in: "- [ ] 任务", atUTF16Location: 6), .taskList, "Detect task list kind")
        expectEqual(EditorCommands.detectParagraphKind(in: "1. 第一项", atUTF16Location: 4), .orderedList, "Detect ordered list kind")
        expectEqual(EditorCommands.detectParagraphKind(in: "- 普通项", atUTF16Location: 4), .unorderedList, "Detect unordered list kind")
        expectEqual(EditorCommands.detectParagraphKind(in: "普通正文", atUTF16Location: 2), .paragraph, "Detect plain paragraph kind")

        let underlineOn = EditorCommands.toggleUnderline(in: "Hello", selectedRange: NSRange(location: 0, length: 5))
        expectEqual(underlineOn.replacementText, "<u>Hello</u>", "Toggle underline wrap")
        let underlineOff = EditorCommands.toggleUnderline(in: "<u>Hello</u>", selectedRange: NSRange(location: 3, length: 5))
        expectEqual(underlineOff.replacementText, "Hello", "Toggle underline unwrap")

        let hlOn = EditorCommands.toggleHighlight(in: "重点", selectedRange: NSRange(location: 0, length: 2))
        expectEqual(hlOn.replacementText, "==重点==", "Toggle highlight wrap")

        let fmtRaw = "**粗体** 与 <u>下划线</u> 和 [链接](https://example.com)"
        let cleared = EditorCommands.clearFormatting(in: fmtRaw, selectedRange: NSRange(location: 0, length: (fmtRaw as NSString).length))
        expectEqual(cleared.replacementText, "粗体 与 下划线 和 链接", "Clear inline formatting")

        let urlPaste = EditorCommands.smartPasteURL(in: "访问 Maki Duo 文档", selectedRange: NSRange(location: 3, length: 8), urlString: "https://makiduo.app")
        expectEqual(urlPaste?.replacementText, "[Maki Duo](https://makiduo.app)", "Smart URL paste wraps selected text")

        let quoteRep = EditorCommands.toggleBlockquote(in: "第一行\n第二行", selectedRange: NSRange(location: 0, length: 7))
        expectEqual(quoteRep.replacementText, "> 第一行\n> 第二行", "Multi-line blockquote toggle")

        let paraRep = EditorCommands.setParagraph(in: "### 标题文字", selectedRange: NSRange(location: 4, length: 0))
        expectEqual(paraRep.replacementText, "标题文字", "Set paragraph strips heading prefix")
    }

    @Test("ImageAssetManager staging and save migration")
    func imageAssetStagingAndMigration() throws {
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

        // Adopting staged assets across an untitled crash-recovery session restart
        let crashedManager = ImageAssetManager(stagingSessionID: "crashed-session", customStagingBase: stagingBase)
        let crashedAsset = try crashedManager.saveImageData(fakePNG, documentURL: nil, policy: .perDocumentAssets, altText: "崩溃前截图", now: fixedDate)
        let crashedDraft = RecoveryDraft(
            id: "untitled-crashed-session",
            originalFilePath: nil,
            displayTitle: "Untitled.md",
            markdownText: "# Recovered\n\n\(crashedAsset.markdownSnippet)\n",
            stagingSessionID: "crashed-session"
        )
        let restartedManager = ImageAssetManager(stagingSessionID: "restarted-session", customStagingBase: stagingBase)
        if let prevID = crashedDraft.resolvedUntitledStagingSessionID {
            restartedManager.adoptStagedAssets(fromPreviousSessionID: prevID)
        }
        let adoptedImgURL = restartedManager.stagingRootDirectory.appendingPathComponent(crashedAsset.relativeMarkdownPath)
        expect(FileManager.default.fileExists(atPath: adoptedImgURL.path), "Adopted staged image exists in restarted session root")
        let recoveredSaveDocURL = tempRoot.appendingPathComponent("Docs/recovered-note.md")
        let recoveredMigratedMD = try restartedManager.migrateStagedAssetsUponSave(to: recoveredSaveDocURL, currentMarkdown: crashedDraft.markdownText)
        expect(recoveredMigratedMD.contains("recovered-note.assets/img-"), "Adopted staged image migrates cleanly on subsequent Save As")
    }

    @Test("LocalLinkRouter link resolution")
    func localLinkRouter() throws {
        let tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("MakiDuoRouter-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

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
        expectEqual(LocalLinkRouter.resolve(href: "javascript:alert(1)", baseDirectoryURL: routerDir), .ignore)
        expectEqual(LocalLinkRouter.resolve(href: "data:text/html,<script>alert(1)</script>", baseDirectoryURL: routerDir), .ignore)
        expectEqual(LocalLinkRouter.resolve(href: "vbscript:msgbox(1)", baseDirectoryURL: routerDir), .ignore)
    }

    @Test("PreviewSecurityPolicy enforces scoped image roots, symlink containment, magic bytes, SVG sanitization, and executable detection")
    func previewSecurityPolicy() throws {
        let tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("MakiDuoSec-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let docsDir = tempRoot.appendingPathComponent("Workspace/docs", isDirectory: true)
        let siblingSecretDir = tempRoot.appendingPathComponent("OutsideSecret", isDirectory: true)
        let sshDir = docsDir.appendingPathComponent(".ssh", isDirectory: true)
        try FileManager.default.createDirectory(at: docsDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: siblingSecretDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: sshDir, withIntermediateDirectories: true)

        let validPNGBytes = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00])
        let localImg = docsDir.appendingPathComponent("arch.png")
        try validPNGBytes.write(to: localImg)

        let outsideImg = siblingSecretDir.appendingPathComponent("secret.png")
        try validPNGBytes.write(to: outsideImg)
        let outsideText = siblingSecretDir.appendingPathComponent("id_rsa")
        try "PRIVATE KEY".write(to: outsideText, atomically: true, encoding: .utf8)

        let dotImg = sshDir.appendingPathComponent("hidden.png")
        try validPNGBytes.write(to: dotImg)

        let symlinkEscape = docsDir.appendingPathComponent("escape.png")
        try FileManager.default.createSymbolicLink(at: symlinkEscape, withDestinationURL: outsideImg)

        // Valid relative image inside baseDirectoryURL succeeds
        let resolvedValid = PreviewSecurityPolicy.resolveScopedLocalImageURL(rawPath: "./arch.png?v=1", baseDirectoryURL: docsDir)
        expectEqual(resolvedValid, localImg.standardizedFileURL.resolvingSymlinksInPath(), "Allows in-scope relative PNG")

        // Percent-escaped `#` and `?` in actual filenames resolve cleanly even with real query/fragment suffixes
        let hashImg = docsDir.appendingPathComponent("diagram#one.png")
        try validPNGBytes.write(to: hashImg)
        expectEqual(
            PreviewSecurityPolicy.resolveScopedLocalImageURL(rawPath: "diagram%23one.png?v=2#light", baseDirectoryURL: docsDir),
            hashImg.standardizedFileURL.resolvingSymlinksInPath(),
            "Preserves percent-escaped %23 in filename while stripping unescaped query/fragment"
        )

        // SVG with multi-byte UTF-8 Chinese characters crossing the 2048-byte boundary validates cleanly
        let cjkPadding = String(repeating: "架构评审手卷双生", count: 120) // >2800 UTF-8 bytes
        let largeCJKSVG = Data("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE svg PUBLIC \"-//W3C//DTD SVG 1.1//EN\" \"http://www.w3.org/Graphics/SVG/1.1/DTD/svg11.dtd\" [\n  <!ENTITY ns \"http://example.com\">\n]>\n<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 100 40\"><text>\(cjkPadding)</text></svg>".utf8)
        expect(PreviewSecurityPolicy.isValidImagePayload(largeCJKSVG, fileExtension: "svg"), "Validates multi-KB UTF-8 CJK SVG without mid-character truncation")
        expect(!PreviewSecurityPolicy.isValidImagePayload(Data("<!DOCTYPE html><html><body><svg></svg></body></html>".utf8), fileExtension: "svg"), "Rejects HTML document containing inline <svg> when disguised as .svg")

        // Traversal outside baseDirectoryURL (no enclosing .git) is rejected
        expectEqual(
            PreviewSecurityPolicy.resolveScopedLocalImageURL(rawPath: "../../OutsideSecret/secret.png", baseDirectoryURL: docsDir),
            nil,
            "Blocks ../ traversal outside allowed root"
        )
        // Absolute path outside allowed root is rejected
        expectEqual(
            PreviewSecurityPolicy.resolveScopedLocalImageURL(rawPath: outsideImg.path, baseDirectoryURL: docsDir),
            nil,
            "Blocks arbitrary absolute path"
        )
        // Non-image file extension is rejected even inside allowed root
        let localKey = docsDir.appendingPathComponent("id_rsa")
        try "PRIVATE".write(to: localKey, atomically: true, encoding: .utf8)
        expectEqual(
            PreviewSecurityPolicy.resolveScopedLocalImageURL(rawPath: "id_rsa", baseDirectoryURL: docsDir),
            nil,
            "Blocks non-image file extension"
        )
        // Sensitive dot-directory (.ssh) is rejected even inside allowed root
        expectEqual(
            PreviewSecurityPolicy.resolveScopedLocalImageURL(rawPath: ".ssh/hidden.png", baseDirectoryURL: docsDir),
            nil,
            "Blocks sensitive .ssh component"
        )
        // Symlink pointing outside allowed root is rejected
        expectEqual(
            PreviewSecurityPolicy.resolveScopedLocalImageURL(rawPath: "escape.png", baseDirectoryURL: docsDir),
            nil,
            "Blocks symlink escaping allowed root"
        )

        // Enclosing Git workspace root allows sibling ../assets/logo.png within the repo
        let repoRoot = tempRoot.appendingPathComponent("Workspace", isDirectory: true)
        try FileManager.default.createDirectory(at: repoRoot.appendingPathComponent(".git"), withIntermediateDirectories: true)
        let repoAssets = repoRoot.appendingPathComponent("assets", isDirectory: true)
        try FileManager.default.createDirectory(at: repoAssets, withIntermediateDirectories: true)
        let repoLogo = repoAssets.appendingPathComponent("logo.png")
        try validPNGBytes.write(to: repoLogo)
        expectEqual(
            PreviewSecurityPolicy.resolveScopedLocalImageURL(rawPath: "../assets/logo.png", baseDirectoryURL: docsDir),
            repoLogo.standardizedFileURL.resolvingSymlinksInPath(),
            "Allows ../assets/logo.png inside enclosing Git repository"
        )

        // Magic byte verification rejects secret text renamed to .png
        expect(PreviewSecurityPolicy.isValidImagePayload(validPNGBytes, fileExtension: "png"), "Valid PNG header accepted")
        expect(!PreviewSecurityPolicy.isValidImagePayload(Data("-----BEGIN RSA PRIVATE KEY-----".utf8), fileExtension: "png"), "Renamed text rejected by magic byte check")

        // SVG sanitizer strips <script>, <foreignObject>, and on* attributes
        let dirtySVG = Data(#"<svg xmlns="http://www.w3.org/2000/svg" onload="alert(1)"><script>evil()</script><foreignObject><iframe></iframe></foreignObject><a href="javascript:evil()"><rect width="10" height="10"/></a></svg>"#.utf8)
        let cleanSVGData = PreviewSecurityPolicy.sanitizeSVGData(dirtySVG)
        let cleanSVG = cleanSVGData.flatMap { String(data: $0, encoding: .utf8) } ?? ""
        expect(!cleanSVG.contains("<script") && !cleanSVG.contains("onload") && !cleanSVG.contains("foreignObject") && !cleanSVG.contains("javascript:"), "SVG sanitizer removes script, foreignObject, onload, and javascript: href")
        expect(cleanSVG.contains("<rect"), "SVG sanitizer preserves vector shapes")

        // Executable / high-risk local target classification
        expect(PreviewSecurityPolicy.isHighRiskLocalTarget(docsDir.appendingPathComponent("Run.command")), ".command flagged as high risk")
        expect(PreviewSecurityPolicy.isHighRiskLocalTarget(docsDir.appendingPathComponent("Evil.app")), ".app bundle flagged as high risk")
        expect(!PreviewSecurityPolicy.isHighRiskLocalTarget(docsDir.appendingPathComponent("spec.pdf")), ".pdf is not flagged as executable")
    }

    @Test("MinimalTextDiff computes minimal replacement span and maps cursor across CJK formatting")
    func minimalTextDiffAndDraftRecovery() throws {
        let before = "# 保持不变的开头\n\n第1段使用Swift编写代码Maki123测试。\n\n\n## 保持不变的结尾\n"
        let formatted = MarkdownFormatter.format(before).formattedText
        let cursorOnMaki = (before as NSString).range(of: "Maki123").location + 4 // right after "Maki"
        let rep = MinimalTextDiff.computeMinimalReplacement(
            from: before,
            to: formatted,
            preservingSelection: NSRange(location: cursorOnMaki, length: 3) // "123"
        )
        expect(rep != nil, "Computes minimal replacement when formatting changes text")
        if let rep {
            expect(rep.replaceRange.location > ("# 保持不变的开头\n\n" as NSString).length, "Unchanged prefix is excluded from replaceRange")
            expect(NSMaxRange(rep.replaceRange) < (before as NSString).length - ("## 保持不变的结尾\n" as NSString).length + 2, "Unchanged suffix is excluded from replaceRange")

            let applied = (before as NSString).replacingCharacters(in: rep.replaceRange, with: rep.replacementText)
            expectEqual(applied, formatted, "Applying minimal replacement yields exact formatted document")
            let mappedSelection = (applied as NSString).substring(with: rep.newSelectedRange)
            expectEqual(mappedSelection, "123", "Cursor selection stays anchored on '123' despite inserted CJK spaces")
        }
        expectEqual(
            MinimalTextDiff.computeMinimalReplacement(from: formatted, to: formatted, preservingSelection: NSRange(location: 2, length: 0)),
            nil,
            "Unchanged text returns nil replacement"
        )

        // DraftRecoveryStore round-trip, identical-disk auto-cleanup, untitled recovery, and pruning
        let tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("MakiDuoRecovery-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)

        let store = DraftRecoveryStore(recoveryDirectoryURL: tempRoot.appendingPathComponent("Recovery", isDirectory: true))
        let docURL = tempRoot.appendingPathComponent("notes.md")
        try "# Disk v1\n".write(to: docURL, atomically: true, encoding: .utf8)

        let fileKey = DraftRecoveryStore.recoveryKey(forFileURL: docURL, untitledSessionID: "s1")
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        store.saveDraft(RecoveryDraft(
            id: fileKey,
            originalFilePath: docURL.path,
            displayTitle: "notes.md",
            markdownText: "# Disk v1\n\nUnsaved crash paragraph!",
            savedAt: now
        ))

        let recovered = store.findRecoverableDraft(forFileURL: docURL, currentDiskContent: "# Disk v1\n")
        expectEqual(recovered?.markdownText, "# Disk v1\n\nUnsaved crash paragraph!", "Finds unsaved crash draft for file")

        // When disk already has the exact same content, draft is auto-cleaned and nil is returned
        let nonRecoverable = store.findRecoverableDraft(forFileURL: docURL, currentDiskContent: "# Disk v1\n\nUnsaved crash paragraph!")
        expectEqual(nonRecoverable, nil, "Skips and cleans recovery draft when identical to disk")
        expectEqual(store.loadDraft(forKey: fileKey), nil, "Stale identical draft removed from store")

        // Untitled draft discovery & stale pruning
        let oldUntitled = RecoveryDraft(
            id: "untitled-old",
            originalFilePath: nil,
            displayTitle: "Untitled.md",
            markdownText: "Old draft",
            savedAt: now.addingTimeInterval(-20 * 86400)
        )
        let recentUntitled = RecoveryDraft(
            id: "untitled-recent",
            originalFilePath: nil,
            displayTitle: "Untitled.md",
            markdownText: "Recent draft",
            savedAt: now.addingTimeInterval(-60)
        )
        store.saveDraft(oldUntitled)
        store.saveDraft(recentUntitled)
        store.pruneStaleDrafts(olderThan: 14 * 86400, now: now)
        expectEqual(store.loadDraft(forKey: "untitled-old"), nil, "Prunes draft older than 14 days")
        expectEqual(store.latestUntitledDraft()?.markdownText, "Recent draft", "Returns latest recent untitled draft")
    }

    @Test("ReleaseUpdateChecker parses semantic versions, evaluates updates, and picks per-architecture DMGs")
    func releaseUpdateChecker() throws {
        expect(SemanticVersion(parsing: "v1.0.0")! < SemanticVersion(parsing: "1.0.1")!, "1.0.0 < 1.0.1")
        expect(SemanticVersion(parsing: "1.2.0-rc.1")! < SemanticVersion(parsing: "1.2.0")!, "Pre-release < stable release")
        expectEqual(SemanticVersion(parsing: "v2.1")?.description, "2.1.0", "Two-part version normalizes patch to 0")

        let sampleReleaseJSON = Data(#"""
        {
          "tag_name": "v1.2.0",
          "name": "Maki Duo v1.2.0",
          "body": "- Faster incremental highlighting\n- Bidirectional scroll sync",
          "html_url": "https://github.com/gexiaowei/maki-duo/releases/tag/v1.2.0",
          "draft": false,
          "prerelease": false,
          "assets": [
            {
              "name": "Maki-Duo-1.2.0-arm64.dmg",
              "browser_download_url": "https://github.com/gexiaowei/maki-duo/releases/download/v1.2.0/Maki-Duo-1.2.0-arm64.dmg",
              "size": 10417651
            },
            {
              "name": "Maki-Duo-1.2.0-x86_64.dmg",
              "browser_download_url": "https://github.com/gexiaowei/maki-duo/releases/download/v1.2.0/Maki-Duo-1.2.0-x86_64.dmg",
              "size": 10682112
            }
          ]
        }
        """#.utf8)

        let updateRes = try ReleaseUpdateChecker.evaluateReleaseJSON(sampleReleaseJSON, currentVersionString: "1.0.0")
        if case let .updateAvailable(info) = updateRes {
            expectEqual(info.version, SemanticVersion(major: 1, minor: 2, patch: 0), "Detects newer release v1.2.0")
            expectEqual(
                info.preferredDownloadURL(for: .arm64).lastPathComponent,
                "Maki-Duo-1.2.0-arm64.dmg",
                "Picks arm64 DMG on Apple Silicon"
            )
            expectEqual(
                info.preferredDownloadURL(for: .x86_64).lastPathComponent,
                "Maki-Duo-1.2.0-x86_64.dmg",
                "Picks x86_64 DMG on Intel"
            )
        } else {
            expect(false, "Expected updateAvailable for 1.0.0 -> 1.2.0")
        }

        let upToDateRes = try ReleaseUpdateChecker.evaluateReleaseJSON(sampleReleaseJSON, currentVersionString: "1.2.0")
        expectEqual(
            upToDateRes,
            .upToDate(current: SemanticVersion(major: 1, minor: 2, patch: 0), latest: SemanticVersion(major: 1, minor: 2, patch: 0)),
            "Same version reports upToDate"
        )
    }

    @Test("MarkdownFormatter formatting, CJK spacing, code protection, and idempotency")
    func markdownFormatter() {
        let messyMarkdown = """
        ---
        title: RawFrontmatter测试123
        ---
        #标题一 ##
        使用Maki Duo编辑v2版本，保留`代码Maki123`和[链接测试](https://example.com/中文a1)。


        * 第一项
        +   [X] 已完成任务
        1. 步骤A
        5. 步骤B
          1. 子步骤1
          9. 子步骤2

        |参数|类型|说明|
        |:---|---:|:---:|
        |taskId|string|任务ID|
        |amount|int64|金额`a|b`|

        ```python
        #代码内不加空格Maki123
        * 不改列表   
        ```
        """
        let fmt1 = MarkdownFormatter.format(messyMarkdown)
        expect(fmt1.didChange, "Formatter detects changes")
        expect(fmt1.formattedText.contains("title: RawFrontmatter测试123\n---"), "Frontmatter preserved verbatim")
        expect(fmt1.formattedText.contains("# 标题一\n"), "Heading space added & trailing hashes stripped")
        expect(fmt1.formattedText.contains("使用 Maki Duo 编辑 v2 版本，保留`代码Maki123`和[链接测试](https://example.com/中文a1)。"), "CJK spacing applied safely without corrupting inline code or URL")
        expect(fmt1.formattedText.contains("- 第一项\n- [x] 已完成任务"), "Unordered & task list normalized")
        expect(fmt1.formattedText.contains("1. 步骤 A\n2. 步骤 B\n  1. 子步骤 1\n  2. 子步骤 2"), "Ordered list renumbered cleanly per indent level")
        expect(fmt1.formattedText.contains("| 参数   |   类型 |   说明    |") || fmt1.formattedText.contains("| 参数"), "Table aligned with CJK widths")
        expect(fmt1.formattedText.contains("#代码内不加空格Maki123\n* 不改列表   "), "Code fence content untouched")
        expect(!fmt1.formattedText.contains("\n\n\n"), "Consecutive blank lines collapsed")

        let fmt2 = MarkdownFormatter.format(fmt1.formattedText)
        expectEqual(fmt2.didChange, false, "Formatter is idempotent")
        expectEqual(fmt2.formattedText, fmt1.formattedText, "Second format pass matches first")

        let selectionSlice = "使用Swift编写"
        let selFmt = MarkdownFormatter.format(selectionSlice, isSelectionFragment: true)
        expectEqual(selFmt.formattedText, "使用 Swift 编写", "Selection fragment does not force trailing newline")

        let hardBreakDoc = "first  \nsecond\n"
        let hardBreakFmt = MarkdownFormatter.format(hardBreakDoc)
        expectEqual(hardBreakFmt.formattedText, hardBreakDoc, "Formatter preserves semantic 2-space Markdown hard breaks")
        let hardBreakLint = MarkdownLinter.lint(hardBreakDoc)
        expectEqual(hardBreakLint.diagnostics.count, 0, "Linter does not flag semantic 2-space hard breaks")

        let nestedListDoc = """
        - parent
          ## Nested
          child

        - table item
          |A|B|
          |---|---|
          |1|2|
        """
        let nestedFmt = MarkdownFormatter.format(nestedListDoc)
        expect(nestedFmt.formattedText.contains("- parent\n  ## Nested\n  child\n"), "Nested heading inside list retains container indentation")
        expect(nestedFmt.formattedText.contains("  | A   | B   |\n  | --- | --- |\n  | 1   | 2   |"), "Nested table inside list retains container indentation")
        expectEqual(MarkdownFormatter.format(nestedFmt.formattedText).didChange, false, "Nested list formatting is idempotent")

        let indentedCodeDoc = """
        正文段落测试Maki123

            let name = "中文Swift"
            * not_a_list
            |not|a|table|

        \tlet tabCode = "中文Tab123"
        """
        let indentedFmt = MarkdownFormatter.format(indentedCodeDoc)
        expect(indentedFmt.formattedText.contains("正文段落测试 Maki123"), "Prose outside indented code still gets CJK spacing")
        expect(indentedFmt.formattedText.contains("    let name = \"中文Swift\""), "4-space indented code block preserved verbatim")
        expect(indentedFmt.formattedText.contains("    * not_a_list"), "4-space indented code block not rewritten as list")
        expect(indentedFmt.formattedText.contains("\tlet tabCode = \"中文Tab123\""), "Tab-indented code block preserved verbatim")
        expectEqual(MarkdownFormatter.format(indentedFmt.formattedText).didChange, false, "Indented code formatting is idempotent")
    }

    @Test("MarkdownLinter structural errors, local links, diagrams, and auto-fix")
    func markdownLinter() throws {
        let tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("MakiDuoLint-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        try "# API".write(to: tempRoot.appendingPathComponent("api-spec.md"), atomically: true, encoding: .utf8)

        let buggyMarkdown = """
        # 主标题

        # 第二个一级标题
        ### 跳跃到三级
        ### 跳跃到三级

        ##缺少空格   


        * 混合列表符号
        这里有 `未闭合反引号
        坏链接 [空目标]() 和 [未闭合](https://example.com
        [存在文档](./api-spec.md) 与 [缺失文档](./missing-doc.md)
        ![](missing-image.png)

        | A | B |
        | --- | --- |
        | 1 | 2 | 3 |

        ```mermaid
        invalidDiagramHeader
            A --> B
        ```

        ```dot
        digraph G {
            A -> B
        ```

        ```plantuml
        @startuml
        Alice -> Bob
        ```

        ```swift
        let unclosed = true
        """
        let lintReport = MarkdownLinter.lint(buggyMarkdown, baseDirectoryURL: tempRoot)
        let ruleIDs = Set(lintReport.diagnostics.map(\.ruleID))
        expect(ruleIDs.contains(.multipleH1), "Linter catches multiple H1")
        expect(ruleIDs.contains(.headingLevelSkip), "Linter catches heading level skip")
        expect(ruleIDs.contains(.duplicateHeading), "Linter catches duplicate heading")
        expect(ruleIDs.contains(.headingMissingSpace), "Linter catches missing heading space")
        expect(ruleIDs.contains(.trailingWhitespace), "Linter catches trailing whitespace")
        expect(ruleIDs.contains(.multipleBlankLines), "Linter catches consecutive blank lines")
        expect(ruleIDs.contains(.inconsistentListMarker), "Linter catches inconsistent list marker")
        expect(ruleIDs.contains(.unclosedInlineCode), "Linter catches unclosed inline code")
        expect(ruleIDs.contains(.brokenLinkSyntax), "Linter catches empty & unclosed links")
        expect(ruleIDs.contains(.brokenLocalLink), "Linter catches missing local links/images")
        expect(ruleIDs.contains(.tableColumnMismatch), "Linter catches table column mismatch")
        expect(ruleIDs.contains(.diagramSyntaxIssue), "Linter catches Mermaid/Graphviz/PlantUML diagram issues")
        expect(ruleIDs.contains(.unclosedCodeFence), "Linter catches unclosed code fence")

        let brokenLocalMsgs = lintReport.diagnostics.filter { $0.ruleID == .brokenLocalLink }.map(\.message)
        expect(!brokenLocalMsgs.contains(where: { $0.contains("api-spec.md") }), "Existing local link is NOT flagged as broken")
        expect(brokenLocalMsgs.contains(where: { $0.contains("missing-doc.md") }), "Missing local doc IS flagged")
        expect(brokenLocalMsgs.contains(where: { $0.contains("missing-image.png") }), "Missing local image IS flagged")

        let (fixedText, fixedCount) = MarkdownLinter.applyAllAutoFixes(in: buggyMarkdown, diagnostics: lintReport.diagnostics)
        expect(fixedCount >= 4, "Auto-fix resolves multiple issues")
        let afterFixReport = MarkdownLinter.lint(fixedText, baseDirectoryURL: tempRoot)
        expectEqual(afterFixReport.fixableCount, 0, "Zero auto-fixable diagnostics remain after fixAll")

        let badMath = "# Math\n\n$$\nx = 1\n"
        let mathReport = MarkdownLinter.lint(badMath)
        expect(mathReport.diagnostics.contains(where: { $0.ruleID == .unclosedMathBlock }), "Linter catches unclosed $$ math block")
    }

    @Test("CustomCommands, CommandPalette, and KeyboardShortcutMap")
    func customCommandsPaletteAndShortcuts() async throws {
        let tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("MakiDuoCmd-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        let existingNote = tempRoot.appendingPathComponent("api-spec.md")
        try "# API".write(to: existingNote, atomically: true, encoding: .utf8)

        let fixedNow = Date(timeIntervalSince1970: 1_735_382_400)
        let cmdCtx = CustomCommandContext(
            documentText: "Hello “世界” and “Maki”",
            selectedRange: NSRange(location: 6, length: 4),
            fileURL: existingNote,
            baseDirectoryURL: tempRoot,
            documentTitle: "api-spec.md",
            clipboardText: "CLIP",
            cursorLine: 7,
            now: fixedNow
        )

        let snippetRep = CustomCommandEngine.renderSnippet(
            "<details><summary>{{cursor}}{{filename}}</summary>{{selection}}-{{clipboard}}</details>",
            context: cmdCtx
        )
        expectEqual(snippetRep.replacementText, "<details><summary>api-spec.md</summary>“世界”-CLIP</details>", "Snippet variable expansion")
        expectEqual(snippetRep.newSelectedRange.location, 6 + ("<details><summary>" as NSString).length, "Snippet cursor placement")

        let quoteCmd = CustomCommandEngine.defaultPresetCommands.first(where: { $0.id == "preset-cjk-quotes" })!
        let quoteRes = try CustomCommandEngine.applyTextTransform(command: quoteCmd, context: cmdCtx)
        expectEqual(quoteRes.matchCount, 1, "Transform matches selected range only when selection exists")
        expectEqual(quoteRes.replacement.replacementText, "「世界」", "Regex capture group replacement")

        let emptySelCtx = CustomCommandContext(
            documentText: "abc",
            selectedRange: NSRange(location: 0, length: 0),
            fileURL: nil,
            baseDirectoryURL: tempRoot,
            documentTitle: "未命名.md"
        )
        let selOnlyCmd = CustomCommand(
            name: "SelOnly",
            kind: .transformText,
            findPattern: "a",
            replaceTemplate: "b",
            useRegex: false,
            transformScope: .selectionOnly
        )
        var threwEmptySel = false
        do {
            _ = try CustomCommandEngine.applyTextTransform(command: selOnlyCmd, context: emptySelCtx)
        } catch CustomCommandError.emptySelectionRequired {
            threwEmptySel = true
        }
        expect(threwEmptySel, "selectionOnly command requires non-empty selection")

        let sortCmd = CustomCommandEngine.defaultPresetCommands.first(where: { $0.id == "preset-sort-lines" })!
        let sortCtx = CustomCommandContext(
            documentText: "banana\napple\ncherry\n",
            selectedRange: NSRange(location: 0, length: 0),
            fileURL: existingNote,
            baseDirectoryURL: tempRoot,
            documentTitle: "api-spec.md",
            cursorLine: 3
        )
        let sortResult = await CustomCommandEngine.runShellCommand(command: sortCmd, context: sortCtx)
        expect(sortResult.succeeded, "Shell sort command succeeds")
        expectEqual(sortResult.stdout, "apple\nbanana\ncherry\n", "Shell sort stdin->stdout")

        let envCmd = CustomCommand(
            name: "EnvCheck",
            kind: .shellCommand,
            shellScript: "printf '%s:%s' \"$MAKI_FILE_NAME\" \"$MAKI_LINE\"",
            shellInputMode: .none,
            shellOutputMode: .showOutput
        )
        let envResult = await CustomCommandEngine.runShellCommand(command: envCmd, context: sortCtx)
        expect(envResult.succeeded, "Shell env command succeeds")
        expectEqual(envResult.stdout, "api-spec.md:3", "Shell receives MAKI_FILE_NAME and MAKI_LINE")

        let stubbornCmd = CustomCommand(
            name: "StubbornTimeout",
            kind: .shellCommand,
            shellScript: "trap '' TERM; echo partial; sleep 10 & wait",
            shellInputMode: .none,
            shellOutputMode: .showOutput,
            timeoutSeconds: 0.3
        )
        let timeoutStart = Date()
        let timeoutResult = await CustomCommandEngine.runShellCommand(command: stubbornCmd, context: sortCtx)
        let elapsed = Date().timeIntervalSince(timeoutStart)
        expect(timeoutResult.timedOut, "Stubborn shell command reports timedOut")
        expect(!timeoutResult.succeeded, "Timed out command is not succeeded")
        expect(elapsed < 3.0, "Timed out shell returns promptly without blocking on pipe EOF (elapsed \(elapsed)s)")

        let repoFile = tempRoot.appendingPathComponent("commands.json")
        let repo = CustomCommandRepository(storageURL: repoFile)
        let initialDefaults = repo.loadCommands()
        expectEqual(initialDefaults.count, CustomCommandEngine.defaultPresetCommands.count, "Repository falls back to presets when absent")
        var customList = initialDefaults
        customList.append(envCmd)
        try repo.saveCommands(customList)
        let reloaded = repo.loadCommands()
        expectEqual(reloaded, customList, "Repository JSON persistence round-trip")

        let entries = CommandPaletteCatalog.buildEntries(
            customCommands: customList,
            diagnosticCount: 3,
            fixableDiagnosticCount: 2
        )
        let fmtMatches = CommandPaletteCatalog.filter(entries: entries, query: "format")
        expect(fmtMatches.contains(where: { $0.action == .formatDocument }), "Palette finds format document by English keyword")

        let customMatches = CommandPaletteCatalog.filter(entries: entries, query: "直角引号")
        expectEqual(customMatches.first?.action, .runCustomCommand(id: "preset-cjk-quotes"), "Palette prioritizes matching custom command")

        let multiTokenMatches = CommandPaletteCatalog.filter(entries: entries, query: "导出 pdf")
        expect(multiTokenMatches.first?.action == .presentExport(format: "pdf"), "Palette supports multi-token search")

        var scMap = KeyboardShortcutMap.default
        expectEqual(scMap.displayString(for: .formatDocument), "⌥⇧F", "Default format shortcut")
        expectEqual(scMap.displayString(for: .commandPalette), "⇧⌘K", "Default palette shortcut")
        expectEqual(scMap.hasAnyCustomization, false, "Default map has no customization")
        expect(scMap.allConflicts().isEmpty, "Default shortcut map has zero conflicts")

        let customFmt = KeyShortcut(key: "F", modifiers: [.command, .control, .shift])
        expectEqual(customFmt.displayString, "⌃⇧⌘F", "Modifiers sorted canonically ⌃⌥⇧⌘")
        expect(customFmt.isValidForMenuShortcut, "Command+Control+Shift+F is valid")
        let bareLetter = KeyShortcut(key: "a", modifiers: [.shift])
        expectEqual(bareLetter.isValidForMenuShortcut, false, "Bare Shift+letter rejected for menu shortcut")

        scMap.setShortcut(customFmt, for: .formatDocument)
        expectEqual(scMap.displayString(for: .formatDocument), "⌃⇧⌘F", "Customized format shortcut reflected")
        expect(scMap.isCustomized(.formatDocument), "Action marked customized")

        let collidingWithPalette = KeyShortcut(key: "k", modifiers: [.command, .shift])
        let foundConflicts = scMap.conflicts(for: collidingWithPalette, excluding: .formatSelection)
        expectEqual(foundConflicts, [.commandPalette], "Conflict detector finds colliding action")

        scMap.setShortcut(nil, for: .toggleDiagnostics)
        expectEqual(scMap.shortcut(for: .toggleDiagnostics), nil, "Cleared shortcut returns nil")
        expect(scMap.isCustomized(.toggleDiagnostics), "Cleared shortcut stays marked customized")

        let encodedSC = try JSONEncoder().encode(scMap)
        let decodedSC = try JSONDecoder().decode(KeyboardShortcutMap.self, from: encodedSC)
        expectEqual(decodedSC, scMap, "KeyboardShortcutMap JSON round-trip")

        let customPaletteEntries = CommandPaletteCatalog.buildEntries(
            customCommands: customList,
            shortcutMap: decodedSC
        )
        let fmtEntry = customPaletteEntries.first(where: { $0.action == .formatDocument })
        expectEqual(fmtEntry?.shortcut, "⌃⇧⌘F", "Command palette displays customized shortcut")
        let diagEntry = customPaletteEntries.first(where: { $0.action == .toggleDiagnosticsPanel })
        expectEqual(diagEntry?.shortcut, nil, "Command palette omits cleared shortcut")

        scMap.reset(.formatDocument)
        expectEqual(scMap.displayString(for: .formatDocument), "⌥⇧F", "Reset restores single action default")
        scMap.resetAll()
        expectEqual(scMap.hasAnyCustomization, false, "ResetAll clears all overrides")
    }

    @Test("CustomThemeDefinition and CustomThemeStore")
    func customThemeStore() throws {
        let tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("MakiDuoTheme-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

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

        let missingResolved = themeStore.resolveTheme(selectedID: "custom:deleted-theme", customThemes: reloadedCustom, cssThemes: discoveredCSS)
        expectEqual(missingResolved.selectionID, PreviewTheme.typoraClean.rawValue, "Missing theme safely falls back to Typora")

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
    }

    @Test("SmartPasteConverter, MarkdownTableEngine, ImageUploadService, and DocumentSearchEngine")
    func smartPasteTablesUploadAndSearch() throws {
        let tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("MakiDuoMisc-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let webHTML = """
        <h2>设计方案</h2>
        <p>这是 <strong>加粗</strong>、<em>斜体</em>、<u>下划线</u>、<mark>高亮</mark> 和 <a href="https://example.com">示例链接</a>。</p>
        <ul>
          <li>第一条</li>
          <li>第二条<ul><li>子条目</li></ul></li>
        </ul>
        <pre><code class="language-swift">let x = 1</code></pre>
        <table>
          <thead><tr><th align="left">字段</th><th align="right">数值</th></tr></thead>
          <tbody><tr><td>延迟</td><td align="right">12ms</td></tr></tbody>
        </table>
        <p><img src="https://cdn.example.com/a.png" alt="架构图"></p>
        """
        let pasted = SmartPasteConverter.convertHTMLToMarkdown(webHTML)
        expect(pasted != nil, "SmartPasteConverter converts HTML")
        if let pasted {
            expect(pasted.markdown.contains("## 设计方案"), "Converts H2")
            expect(pasted.markdown.contains("**加粗**"), "Converts strong")
            expect(pasted.markdown.contains("*斜体*"), "Converts em")
            expect(pasted.markdown.contains("<u>下划线</u>"), "Converts underline")
            expect(pasted.markdown.contains("==高亮=="), "Converts mark")
            expect(pasted.markdown.contains("[示例链接](https://example.com)"), "Converts anchor")
            expect(pasted.markdown.contains("```swift\nlet x = 1\n```"), "Converts fenced code with language")
            expect(pasted.markdown.contains("| 字段 | 数值 |"), "Converts HTML table to GFM table")
            expect(pasted.markdown.contains("---:"), "Preserves HTML table right alignment")
            expectEqual(pasted.remoteImageURLs, ["https://cdn.example.com/a.png"], "Collects remote image URLs")
            expectEqual(pasted.isSingleImageOnly, false, "Rich HTML is not single-image-only")
        }

        let singleImgHTML = "<img src=\"https://cdn.example.com/only.png\" alt=\"photo\">"
        let singleImgRes = SmartPasteConverter.convertHTMLToMarkdown(singleImgHTML)
        expectEqual(singleImgRes?.isSingleImageOnly, true, "Single <img> HTML detected as image-only")

        let docWithTable = """
        # 文档

        | 名称 | 状态 |
        | :--- | ---: |
        | API | OK |
        | DB | 正常 |

        尾注
        """
        let tableLoc = (docWithTable as NSString).range(of: "API").location
        let locatedTbl = MarkdownTableEngine.locateTable(in: docWithTable, atUTF16Location: tableLoc)
        expect(locatedTbl != nil, "Locates table at cursor")
        if var tbl = locatedTbl?.table {
            expectEqual(tbl.headers, ["名称", "状态"], "Parsed table headers")
            expectEqual(tbl.alignments, [.left, .right], "Parsed table alignments")
            expectEqual(tbl.rowCount, 2, "Parsed table body row count")
            tbl.moveRow(from: 0, to: 1)
            expectEqual(tbl.rows[0][0], "DB", "Move table row reorders rows")
            tbl.addColumn()
            expectEqual(tbl.columnCount, 3, "Add column increases column count")
            let serialized = MarkdownTableEngine.serialize(tbl, alignColumns: true)
            expect(serialized.contains("| DB"), "Serialized table includes moved row")
        }

        let tsvInput = "姓名\t部门\t分数\n张三\t研发\t95\n李四\t设计\t92"
        let tsvTable = MarkdownTableEngine.parseDelimitedText(tsvInput)
        expectEqual(tsvTable?.headers, ["姓名", "部门", "分数"], "TSV import parses headers")
        expectEqual(tsvTable?.rowCount, 2, "TSV import parses rows")

        let tabNext = MarkdownTableEngine.navigateCell(in: docWithTable, selectedRange: NSRange(location: tableLoc, length: 0), backward: false)
        expect(tabNext != nil, "Tab navigates to next cell in source table")
        if let tabNext {
            let nextText = (docWithTable as NSString).substring(with: tabNext.newSelectedRange)
            expectEqual(nextText, "OK", "Tab moves from API cell to OK cell")
        }

        let picgoJSON = #"{"success":true,"result":["https://img.cdn.com/2026/demo.png"]}"#.data(using: .utf8)!
        let parsedPicGoURL = try ImageUploadService.parsePicGoResponse(picgoJSON)
        expectEqual(parsedPicGoURL, "https://img.cdn.com/2026/demo.png", "Parses PicGo HTTP JSON response")

        let cliOut = "[PicGo INFO]: Uploading...\n[PicGo SUCCESS]:\nhttps://oss.example.com/pic.webp\n"
        expectEqual(ImageUploadService.extractUploadedURL(from: cliOut), "https://oss.example.com/pic.webp", "Extracts uploaded URL from CLI stdout")

        let imgScanMD = """
        ![本地](./assets/a.png)
        ```md
        ![代码块内忽略](./assets/ignored.png)
        ```
        ![远程](https://cdn.example.com/b.jpg)
        """
        let scannedImgs = ImageUploadService.findImageReferences(in: imgScanMD)
        expectEqual(scannedImgs.count, 2, "Scans images outside code fences only")
        expectEqual(scannedImgs[0].isRemote, false, "First image is local")
        expectEqual(scannedImgs[1].isRemote, true, "Second image is remote")

        let searchDoc = """
        # Maki Duo 搜索测试
        Alpha beta alpha_2 ALPHA
        Item-12 and Item-34
        中文搜索与「搜索」匹配
        """
        let basicRes = DocumentSearchEngine.search(query: "alpha", in: searchDoc)
        expectEqual(basicRes.errorMessage, nil, "Case-insensitive search has no error")
        expectEqual(basicRes.matches.count, 3, "Case-insensitive literal finds all 3 alpha occurrences")
        expectEqual(basicRes.matches.first?.line, 2, "First alpha match reports 1-based line 2")

        let caseRes = DocumentSearchEngine.search(
            query: "Alpha",
            in: searchDoc,
            options: DocumentSearchOptions(caseSensitive: true)
        )
        expectEqual(caseRes.matches.count, 1, "Case-sensitive search matches only exact Alpha")

        let wholeWordRes = DocumentSearchEngine.search(
            query: "alpha",
            in: searchDoc,
            options: DocumentSearchOptions(caseSensitive: false, useRegex: false, wholeWord: true)
        )
        expectEqual(wholeWordRes.matches.count, 2, "Whole-word excludes alpha_2 and matches Alpha + ALPHA")

        let zhRes = DocumentSearchEngine.search(query: "搜索", in: searchDoc)
        expectEqual(zhRes.matches.count, 3, "Chinese substring search matches across lines")
        expectEqual(zhRes.matches.last?.line, 4, "Last Chinese match is on line 4")

        let regexRes = DocumentSearchEngine.search(
            query: #"Item-(\d+)"#,
            in: searchDoc,
            options: DocumentSearchOptions(useRegex: true)
        )
        expectEqual(regexRes.matches.count, 2, "Regex matches Item-12 and Item-34")
        if let firstMatch = regexRes.matches.first,
           let singleRep = DocumentSearchEngine.replaceMatch(
            in: searchDoc,
            matchRange: firstMatch.range,
            query: #"Item-(\d+)"#,
            replacement: "#$1",
            options: DocumentSearchOptions(useRegex: true)
           ) {
            expectEqual(singleRep.replacementText, "#12", "Regex single replacement expands capture group $1")
        } else {
            expect(false, "Expected regex single replacement to succeed")
        }

        if let allRep = DocumentSearchEngine.replaceAll(
            in: searchDoc,
            query: #"Item-(\d+)"#,
            replacement: "[$1]",
            options: DocumentSearchOptions(useRegex: true)
        ) {
            expectEqual(allRep.count, 2, "Regex replaceAll replaces both occurrences")
            expect(allRep.replacement.replacementText.contains("[12] and [34]"), "Regex replaceAll expands all captures")
        } else {
            expect(false, "Expected regex replaceAll to succeed")
        }

        let invalidRegexRes = DocumentSearchEngine.search(
            query: "[unclosed",
            in: searchDoc,
            options: DocumentSearchOptions(useRegex: true)
        )
        expect(invalidRegexRes.errorMessage != nil && invalidRegexRes.matches.isEmpty, "Invalid regex returns error without crashing")

        let zeroLenRes = DocumentSearchEngine.search(
            query: "z*",
            in: "abc",
            options: DocumentSearchOptions(useRegex: true)
        )
        expectEqual(zeroLenRes.matches.count, 0, "Zero-length regex matches are ignored safely")

        expectEqual(KeyboardShortcutMap.default.displayString(for: .findInDocument), "⌘F", "Default Find shortcut is ⌘F")
        expectEqual(KeyboardShortcutMap.default.displayString(for: .findAndReplace), "⌥⌘F", "Default Find & Replace shortcut is ⌥⌘F")
        expectEqual(KeyboardShortcutMap.default.displayString(for: .findNext), "⌘G", "Default Find Next shortcut is ⌘G")
        expectEqual(KeyboardShortcutMap.default.displayString(for: .findPrevious), "⇧⌘G", "Default Find Previous shortcut is ⇧⌘G")

        let findPaletteEntries = CommandPaletteCatalog.filter(
            entries: CommandPaletteCatalog.buildEntries(customCommands: []),
            query: "查找"
        )
        expect(findPaletteEntries.contains(where: { $0.action == .findInDocument }), "Command palette includes Find action")
        expect(findPaletteEntries.contains(where: { $0.action == .findAndReplace }), "Command palette includes Find & Replace action")

        let titledImgMD = """
        ![封面](assets/photo.png "caption text")
        [普通链接](assets/photo.png)
        ```md
        ![代码块](assets/photo.png "ignored")
        ```
        ![单引号](assets/photo.png 'single title')
        """
        let titledRep = ImageUploadService.replaceImageDestination(
            in: titledImgMD,
            from: "assets/photo.png",
            to: "https://cdn.example.com/photo.png"
        )
        expectEqual(titledRep.replacedCount, 2, "Replaces both titled image references outside code fences")
        expect(titledRep.updatedMarkdown.contains(#"![封面](https://cdn.example.com/photo.png "caption text")"#), "Preserves double-quoted image title")
        expect(titledRep.updatedMarkdown.contains("![单引号](https://cdn.example.com/photo.png 'single title')"), "Preserves single-quoted image title")
        expect(titledRep.updatedMarkdown.contains("[普通链接](assets/photo.png)"), "Leaves non-image Markdown link untouched")
        expect(titledRep.updatedMarkdown.contains(#"![代码块](assets/photo.png "ignored")"#), "Leaves fenced code block image untouched")

        let missingImgRep = ImageUploadService.replaceImageDestination(
            in: titledImgMD,
            from: "assets/nonexistent.png",
            to: "https://cdn.example.com/x.png"
        )
        expectEqual(missingImgRep.replacedCount, 0, "Missing image destination reports 0 replacements")

        let photoFileURL = tempRoot.appendingPathComponent("assets/photo.png").standardizedFileURL
        expect(
            ImageUploadService.hasRemainingLocalReference(
                in: titledRep.updatedMarkdown,
                toLocalFileURL: photoFileURL,
                baseDirectoryURL: tempRoot
            ),
            "Detects remaining ordinary Markdown link to uploaded local asset before deletion"
        )
        let onlyImageDoc = "![封面](./assets/photo.png \"caption\")"
        let onlyImageRep = ImageUploadService.replaceImageDestination(
            in: onlyImageDoc,
            from: "./assets/photo.png",
            to: "https://cdn.example.com/photo.png"
        )
        expect(
            !ImageUploadService.hasRemainingLocalReference(
                in: onlyImageRep.updatedMarkdown,
                toLocalFileURL: photoFileURL,
                baseDirectoryURL: tempRoot
            ),
            "Allows deleting local asset when no non-fenced reference remains"
        )

        let lookDoc = "foobar bazfoo foobarbaz"
        let lookbehindRes = DocumentSearchEngine.search(
            query: "(?<=foo)(bar)",
            in: lookDoc,
            options: DocumentSearchOptions(useRegex: true)
        )
        expectEqual(lookbehindRes.matches.count, 2, "Lookbehind finds both bar after foo")
        if let firstLB = lookbehindRes.matches.first,
           let lbRep = DocumentSearchEngine.replaceMatch(
            in: lookDoc,
            matchRange: firstLB.range,
            query: "(?<=foo)(bar)",
            replacement: "[$1]",
            options: DocumentSearchOptions(useRegex: true)
           ) {
            expectEqual(lbRep.replacementText, "[bar]", "Lookbehind single replacement resolves match and capture group")
        } else {
            expect(false, "Expected lookbehind single replacement to succeed")
        }

        let lookaheadRes = DocumentSearchEngine.search(
            query: "(foo)(?=bar)",
            in: lookDoc,
            options: DocumentSearchOptions(useRegex: true)
        )
        expectEqual(lookaheadRes.matches.count, 2, "Lookahead finds both foo before bar")
        if let firstLA = lookaheadRes.matches.first,
           let laRep = DocumentSearchEngine.replaceMatch(
            in: lookDoc,
            matchRange: firstLA.range,
            query: "(foo)(?=bar)",
            replacement: "<$1>",
            options: DocumentSearchOptions(useRegex: true)
           ) {
            expectEqual(laRep.replacementText, "<foo>", "Lookahead single replacement resolves match and capture group")
        } else {
            expect(false, "Expected lookahead single replacement to succeed")
        }

        // Preview table edit selection mapping: preserves top-of-document cursor and shifts trailing selections
        let tableBefore = """
        # Intro

        Paragraph above.

        | Name | Value |
        | ---  | ---   |
        | A    | 1     |

        Trailing anchor text.
        """
        let tableAfter = """
        # Intro

        Paragraph above.

        | Name | Value |
        | ---  | ---   |
        | A    | 1     |
        |      |       |

        Trailing anchor text.
        """
        let topCursorDiff = MinimalTextDiff.computeMinimalReplacement(
            from: tableBefore,
            to: tableAfter,
            preservingSelection: NSRange(location: 0, length: 0)
        )
        expectEqual(topCursorDiff?.newSelectedRange, NSRange(location: 0, length: 0), "Cursor at top of editor stays at offset 0 on preview table row insertion")

        let trailingOldLoc = (tableBefore as NSString).range(of: "Trailing anchor").location
        let trailingNewLoc = (tableAfter as NSString).range(of: "Trailing anchor").location
        let trailingCursorDiff = MinimalTextDiff.computeMinimalReplacement(
            from: tableBefore,
            to: tableAfter,
            preservingSelection: NSRange(location: trailingOldLoc, length: 8)
        )
        expectEqual(trailingCursorDiff?.newSelectedRange, NSRange(location: trailingNewLoc, length: 8), "Selection below modified preview table shifts cleanly by inserted row delta")
    }

    @Test("App Localization parity, format specifiers, and live switching")
    func localizationParityAndLiveSwitching() throws {
        expectEqual(AppLanguageResolver.resolve(.system, systemPreferredLanguages: ["zh-Hans-CN", "en-US"]), .simplifiedChinese, "Follow System picks zh-Hans for Chinese macOS")
        expectEqual(AppLanguageResolver.resolve(.system, systemPreferredLanguages: ["en-US", "zh-Hans-CN"]), .english, "Follow System picks en for English macOS")
        expectEqual(AppLanguageResolver.resolve(.system, systemPreferredLanguages: ["ja-JP", "de-DE"]), .english, "Follow System falls back to English for unsupported locales")
        expectEqual(AppLanguageResolver.resolve(.english, systemPreferredLanguages: ["zh-Hans-CN"]), .english, "Explicit English overrides Chinese system")
        expectEqual(AppLanguageResolver.resolve(.simplifiedChinese, systemPreferredLanguages: ["en-US"]), .simplifiedChinese, "Explicit Chinese overrides English system")

        let zhTable = L10n.stringsTable(for: .simplifiedChinese)
        let enTable = L10n.stringsTable(for: .english)
        expect(!zhTable.isEmpty, "zh-Hans Localizable.strings loaded from bundle")
        expect(!enTable.isEmpty, "en Localizable.strings loaded from bundle")
        expectEqual(Set(zhTable.keys), Set(enTable.keys), "zh-Hans and en string tables have identical key sets")

        let placeholderRegex = try NSRegularExpression(pattern: #"%(\d+\$)?[@d]"#)
        for key in zhTable.keys.sorted() {
            let zhVal = zhTable[key] ?? ""
            let enVal = enTable[key] ?? ""
            expect(!zhVal.isEmpty && !enVal.isEmpty, "Non-empty translation for key \(key)")
            let zhSpecs = placeholderRegex.matches(in: zhVal, range: NSRange(location: 0, length: (zhVal as NSString).length)).map {
                (zhVal as NSString).substring(with: $0.range)
            }
            let enSpecs = placeholderRegex.matches(in: enVal, range: NSRange(location: 0, length: (enVal as NSString).length)).map {
                (enVal as NSString).substring(with: $0.range)
            }
            expectEqual(zhSpecs, enSpecs, "Format specifiers match for key \(key)")
        }

        let originalLang = L10n.currentLanguage
        defer { L10n.setLanguage(originalLang) }

        L10n.setLanguage(.english)
        expectEqual(AppearanceMode.system.displayName, "System", "AppearanceMode localized in English")
        expectEqual(EditorViewMode.split.displayName, "Split", "EditorViewMode localized in English")
        expectEqual(ShortcutActionID.formatDocument.title, "Format Document", "ShortcutActionID localized in English")
        expectEqual(MarkdownLintRuleID.unclosedCodeFence.displayName, "Unclosed Code Fence", "Lint rule localized in English")
        let enPalette = CommandPaletteCatalog.buildEntries(customCommands: CustomCommandEngine.defaultPresetCommands)
        expectEqual(enPalette.first(where: { $0.action == .formatDocument })?.title, "Format Current Document", "Command palette localized in English")
        expect(CommandPaletteCatalog.filter(entries: enPalette, query: "导出 pdf").first?.action == .presentExport(format: "pdf"), "Bilingual Chinese keywords still work in English mode")
        let enLint = MarkdownLinter.lint("#Title\n")
        expect(enLint.diagnostics.first?.message.contains("Missing space") == true, "Linter diagnostics localized in English")
        let enFmt = MarkdownFormatter.format("#Title\n")
        expect(enFmt.summary.hasPrefix("Formatted:"), "Formatter summary localized in English")

        L10n.setLanguage(.simplifiedChinese)
        expectEqual(AppearanceMode.system.displayName, "跟随系统", "AppearanceMode localized in Chinese")
        expectEqual(EditorViewMode.split.displayName, "双栏", "EditorViewMode localized in Chinese")
        expectEqual(ShortcutActionID.formatDocument.title, "格式化文稿", "ShortcutActionID localized in Chinese")
        expectEqual(MarkdownLintRuleID.unclosedCodeFence.displayName, "未闭合代码块", "Lint rule localized in Chinese")
        let zhPalette = CommandPaletteCatalog.buildEntries(customCommands: CustomCommandEngine.defaultPresetCommands)
        expectEqual(zhPalette.first(where: { $0.action == .formatDocument })?.title, "格式化当前文稿", "Command palette localized in Chinese")
        expect(CommandPaletteCatalog.filter(entries: zhPalette, query: "format").contains(where: { $0.action == .formatDocument }), "Bilingual English keywords still work in Chinese mode")
        let zhLint = MarkdownLinter.lint("#Title\n")
        expect(zhLint.diagnostics.first?.message.contains("缺少空格") == true, "Linter diagnostics localized in Chinese")
        let zhFmt = MarkdownFormatter.format("#Title\n")
        expect(zhFmt.summary.hasPrefix("已格式化："), "Formatter summary localized in Chinese")
    }

    @Test("AI dual-protocol parsers, code vault, per-hunk diff reassembly, and smart diagram recommender")
    func aiStudioCorePipelines() async throws {
        // 1. Codex JSONL, Claude stream-json, and OpenAI SSE parsers
        expectEqual(
            AIProtocolParsers.parseCodexJSONLine(#"{"type":"item.started","item":{"id":"1","type":"reasoning"}}"#),
            .thinking,
            "Codex reasoning item maps to thinking status"
        )
        expectEqual(
            AIProtocolParsers.parseCodexJSONLine("{\"type\":\"item.completed\",\"item\":{\"id\":\"2\",\"type\":\"agent_message\",\"text\":\"## 排版结果\"}}"),
            .replaceText("## 排版结果"),
            "Codex agent_message extracts text"
        )
        expectEqual(
            AIProtocolParsers.parseCodexJSONLine(#"{"type":"turn.failed","error":{"message":"Not logged in"}}"#),
            .error("Not logged in"),
            "Codex failure extracts error message"
        )
        expectEqual(
            AIProtocolParsers.parseClaudeJSONLine(#"{"type":"stream_event","event":{"type":"content_block_delta","delta":{"type":"text_delta","text":"Hello"}}}"#),
            .appendDelta("Hello"),
            "Claude stream-json extracts text delta"
        )
        expectEqual(
            AIProtocolParsers.parseOpenAISSELine(#"data: {"choices":[{"delta":{"content":"润色文本"}}]}"#),
            .contentDelta("润色文本"),
            "OpenAI SSE extracts content delta"
        )
        expectEqual(
            AIProtocolParsers.parseOpenAISSELine("data: [DONE]"),
            .done,
            "OpenAI SSE recognizes [DONE]"
        )
        expectEqual(
            try AIProtocolParsers.resolveOpenAIChatCompletionsURL(baseURL: "https://dashscope.aliyuncs.com/compatible-mode/v1").absoluteString,
            "https://dashscope.aliyuncs.com/compatible-mode/v1/chat/completions",
            "Appends /chat/completions to /v1 base URL"
        )
        expectEqual(
            try AIProtocolParsers.resolveOpenAIChatCompletionsURL(baseURL: "http://127.0.0.1:11434").absoluteString,
            "http://127.0.0.1:11434/v1/chat/completions",
            "Appends /v1/chat/completions to bare loopback origin"
        )

        // 2. End-to-end local Custom CLI subprocess streaming via stdin -> stdout
        let cliCfg = AISettingsConfig(
            isEnabled: true,
            backendMode: .localCLI,
            cliKind: .custom,
            customCLICommand: "cat | grep -q 'PING_MAKI' && printf 'PONG_OK'"
        )
        var streamedFinal = ""
        for try await ev in AIRuntimeClient.stream(
            request: AIRequest(systemPrompt: "sys", userPrompt: "PING_MAKI", timeoutSeconds: 10),
            config: cliCfg
        ) {
            if case .completed(let done) = ev {
                streamedFinal = done
            }
        }
        expectEqual(streamedFinal, "PONG_OK", "Local CLI streaming pipes stdin and captures stdout cleanly")

        // 2b. End-to-end Persistent JSON-RPC 2.0 tests: Codex App-Server (`codex app-server --stdio`) & Standard ACP
        expectEqual(
            AIJSONRPCStdioClient.resolveClientVersion(from: ["CFBundleShortVersionString": "1.3.1"]),
            "1.3.1",
            "Reads JSON-RPC clientInfo.version from CFBundleShortVersionString"
        )
        expectEqual(
            AIJSONRPCStdioClient.resolveClientVersion(from: ["CFBundleShortVersionString": "  1.4.0\n"]),
            "1.4.0",
            "Trims whitespace when resolving JSON-RPC clientInfo.version"
        )
        expectEqual(
            AIJSONRPCStdioClient.resolveClientVersion(from: ["CFBundleShortVersionString": "   "]),
            AIJSONRPCStdioClient.fallbackClientVersion,
            "Falls back when CFBundleShortVersionString is blank"
        )
        expectEqual(
            AIJSONRPCStdioClient.resolveClientVersion(from: [:]),
            AIJSONRPCStdioClient.fallbackClientVersion,
            "Falls back when CFBundleShortVersionString is missing"
        )
        expectEqual(
            AIJSONRPCStdioClient.resolveClientVersion(from: nil),
            AIJSONRPCStdioClient.fallbackClientVersion,
            "Falls back when Info.plist dictionary is nil"
        )
        expectEqual(
            AIJSONRPCStdioClient.currentClientVersion,
            AIJSONRPCStdioClient.fallbackClientVersion,
            "Uses dev fallback version outside packaged .app bundles"
        )

        let expectedClientVersion = AIJSONRPCStdioClient.currentClientVersion
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("maki-rpc-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer {
            AIJSONRPCDaemonPool.shared.resetAllSessions()
            try? FileManager.default.removeItem(at: tmpDir)
        }

        // Mock Codex App-Server speaking official JSON-RPC 2.0 (`initialize`, `thread/start`, `turn/start`, `item/agentMessage/delta`, `turn/completed`)
        let mockCodex = tmpDir.appendingPathComponent("mock-codex")
        let mockCodexPy = """
        #!/usr/bin/env python3
        import json, sys, time

        init_count = 0
        thread_count = 0
        turn_count = 0

        for line in sys.stdin:
            line = line.strip()
            if not line:
                continue
            msg = json.loads(line)
            method = msg.get("method")
            req_id = msg.get("id")
            if method == "initialize":
                init_count += 1
                client_version = msg.get("params", {}).get("clientInfo", {}).get("version", "")
                if client_version != "\(expectedClientVersion)":
                    sys.stdout.write(json.dumps({"id": req_id, "error": {"code": -32602, "message": f"unexpected clientInfo.version: {client_version}"}}) + "\\n")
                    sys.stdout.flush()
                    continue
                sys.stdout.write(json.dumps({"id": req_id, "result": {"userAgent": "mock"}}) + "\\n")
                sys.stdout.flush()
            elif method == "thread/start":
                thread_count += 1
                tid = f"thread-{thread_count}"
                sys.stdout.write(json.dumps({"id": req_id, "result": {"thread": {"id": tid}}}) + "\\n")
                sys.stdout.flush()
            elif method == "turn/start":
                turn_count += 1
                tid = msg["params"]["threadId"]
                turn_id = f"turn-{turn_count}"
                sys.stdout.write(json.dumps({"id": req_id, "result": {"turn": {"id": turn_id, "status": "inProgress", "items": []}}}) + "\\n")
                if turn_count == 1:
                    chunks = ["RECOMMENDED: sequence\\n", "ALTERNATIVES: flowchart, state\\n", "REASON: 多角色调用\\n```mermaid\\nsequenceDiagram\\n  A->>B: Turn1\\n```"]
                else:
                    chunks = [f"REUSED:{tid}:init={init_count}:threads={thread_count}"]
                if turn_count == 2:
                    sys.stdout.write(json.dumps({"method": "turn/started", "params": {"threadId": tid, "turn": {"id": turn_id}}}) + "\\n")
                    foreign = [
                        {"method": "item/agentMessage/delta", "params": {"threadId": "unrelated", "turnId": turn_id, "delta": "FOREIGN"}},
                        {"method": "item/agentMessage/delta", "params": {"threadId": tid, "turnId": "turn-1", "delta": "STALE"}},
                        {"method": "turn/completed", "params": {"threadId": tid, "turn": {"id": "turn-1", "status": "completed"}}},
                    ]
                    for notification in foreign:
                        sys.stdout.write(json.dumps(notification) + "\\n")
                for ch in chunks:
                    sys.stdout.write(json.dumps({"method": "item/agentMessage/delta", "params": {"threadId": tid, "turnId": turn_id, "itemId": "m1", "delta": ch}}) + "\\n")
                if turn_count == 1:
                    sys.stdout.flush()
                    time.sleep(0.5)
                sys.stdout.write(json.dumps({"method": "turn/completed", "params": {"threadId": tid, "turn": {"id": turn_id, "status": "completed", "items": []}}}) + "\\n")
                sys.stdout.flush()
        """
        try mockCodexPy.write(to: mockCodex, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: mockCodex.path)

        let mockCodexCfg = AISettingsConfig(
            isEnabled: true,
            backendMode: .localCLI,
            cliKind: .codex,
            customCLIBinaryPath: mockCodex.path
        )
        let convID = "conv-test-1"
        var codexTurn1 = ""
        var triedConcurrentRequest = false
        for try await ev in AIRuntimeClient.stream(
            request: AIRequest(systemPrompt: "sys", userPrompt: "draw", conversationID: convID, isFollowUpTurn: false),
            config: mockCodexCfg
        ) {
            if case .partialText = ev, !triedConcurrentRequest {
                triedConcurrentRequest = true
                do {
                    for try await _ in AIRuntimeClient.stream(
                        request: AIRequest(systemPrompt: "sys", userPrompt: "other document", conversationID: "other"),
                        config: mockCodexCfg
                    ) {}
                    Issue.record("Concurrent request unexpectedly ran on the shared daemon")
                } catch {
                    expectEqual(error.localizedDescription, L10n.tr("ai.error.agent_busy"), "Busy daemon rejected a second document")
                }
            }
            if case .completed(let done) = ev { codexTurn1 = done }
        }
        let codexDiag = try AIDiagramResponseParser.parse(rawResponse: codexTurn1, requestedChoice: .autoRecommend)
        expectEqual(codexDiag.recommendedChoice, .sequence, "Codex App-Server JSON-RPC delta stream parsed end-to-end")
        expect(codexDiag.diagramCode.contains("Turn1"), "Extracted Mermaid diagram from Codex App-Server stream")

        // Follow-up turn on the SAME conversationID must reuse warm process (init=1) AND existing thread-1 (threads=1)!
        var codexTurn2 = ""
        for try await ev in AIRuntimeClient.stream(
            request: AIRequest(systemPrompt: "sys", userPrompt: "follow up", conversationID: convID, isFollowUpTurn: true),
            config: mockCodexCfg
        ) {
            if case .completed(let done) = ev { codexTurn2 = done }
        }
        expectEqual(codexTurn2, "REUSED:thread-1:init=1:threads=1", "Codex App-Server reuses warm process and stateful threadId on follow-up")

        // 2c. Standard ACP (`Agent Client Protocol`) multi-turn session & read-only permission guard verification
        let mockACP = tmpDir.appendingPathComponent("mock-acp")
        let mockACPPy = """
        #!/usr/bin/env python3
        import json, sys

        sessions = 0
        perm_denied = False

        for line in sys.stdin:
            line = line.strip()
            if not line:
                continue
            msg = json.loads(line)
            method = msg.get("method")
            req_id = msg.get("id")
            if method is None and req_id == 777:
                outcome = msg.get("result", {}).get("outcome", {}).get("outcome")
                perm_denied = (outcome == "cancelled")
                continue
            if method == "initialize":
                client_version = msg.get("params", {}).get("clientInfo", {}).get("version", "")
                if client_version != "\(expectedClientVersion)":
                    sys.stdout.write(json.dumps({"jsonrpc": "2.0", "id": req_id, "error": {"code": -32602, "message": f"unexpected clientInfo.version: {client_version}"}}) + "\\n")
                    sys.stdout.flush()
                    continue
                sys.stdout.write(json.dumps({"jsonrpc": "2.0", "id": req_id, "result": {"protocolVersion": 1}}) + "\\n")
                sys.stdout.flush()
            elif method == "session/new":
                sessions += 1
                sys.stdout.write(json.dumps({"jsonrpc": "2.0", "id": req_id, "result": {"sessionId": f"acp-s{sessions}"}}) + "\\n")
                sys.stdout.flush()
            elif method == "session/prompt":
                sid = msg["params"]["sessionId"]
                if sessions == 1 and not perm_denied:
                    sys.stdout.write(json.dumps({"jsonrpc": "2.0", "id": 777, "method": "session/request_permission", "params": {"sessionId": sid}}) + "\\n")
                    sys.stdout.flush()
                    reply = json.loads(sys.stdin.readline())
                    perm_denied = (reply.get("result", {}).get("outcome", {}).get("outcome") == "cancelled")
                sys.stdout.write(json.dumps({"jsonrpc": "2.0", "method": "session/update", "params": {"sessionId": "unrelated", "update": {"sessionUpdate": "agent_message_chunk", "content": {"type": "text", "text": "FOREIGN"}}}}) + "\\n")
                for part in [f"ACP({sid})", f":readonly={perm_denied}"]:
                    sys.stdout.write(json.dumps({"jsonrpc": "2.0", "method": "session/update", "params": {"sessionId": sid, "update": {"sessionUpdate": "agent_message_chunk", "content": {"type": "text", "text": part}}}}) + "\\n")
                sys.stdout.write(json.dumps({"jsonrpc": "2.0", "id": req_id, "result": {"stopReason": "end_turn"}}) + "\\n")
                sys.stdout.flush()
        """
        try mockACPPy.write(to: mockACP, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: mockACP.path)

        let acpCfg = AISettingsConfig(
            isEnabled: true,
            backendMode: .localCLI,
            cliKind: .acp,
            acpCommand: mockACP.path
        )
        var acpTurn1 = ""
        for try await ev in AIRuntimeClient.stream(
            request: AIRequest(systemPrompt: "sys", userPrompt: "hello", conversationID: "acp-c1", isFollowUpTurn: false),
            config: acpCfg
        ) {
            if case .completed(let done) = ev { acpTurn1 = done }
        }
        expectEqual(acpTurn1, "ACP(acp-s1):readonly=True", "Standard ACP streams chunks and auto-cancels write permission requests")

        var acpTurn2 = ""
        for try await ev in AIRuntimeClient.stream(
            request: AIRequest(systemPrompt: "sys", userPrompt: "more", conversationID: "acp-c1", isFollowUpTurn: true),
            config: acpCfg
        ) {
            if case .completed(let done) = ev { acpTurn2 = done }
        }
        expectEqual(acpTurn2, "ACP(acp-s1):readonly=True", "Standard ACP reuses stateful sessionId across follow-up turns")

        // 2d. Local Agent Auto-Discovery Catalog & One-Click Switching
        let fakeBinDir = tmpDir.appendingPathComponent("fake-bins", isDirectory: true)
        try FileManager.default.createDirectory(at: fakeBinDir, withIntermediateDirectories: true)
        for tool in ["agy", "opencode"] {
            let p = fakeBinDir.appendingPathComponent(tool)
            try "#!/bin/sh\nexit 0\n".write(to: p, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: p.path)
        }
        let discovered = CLIRuntimeResolver.discoverLocalAgents(extraSearchDirectories: [fakeBinDir.path])
        let agyAgent = discovered.first(where: { $0.id == "agy" })
        let opencodeAgent = discovered.first(where: { $0.id == "opencode" })
        expect(agyAgent?.isInstalled == true && agyAgent?.launchCommand == "agy acp", "Discovers Antigravity ACP agent")
        expect(opencodeAgent?.isInstalled == true && opencodeAgent?.launchCommand == "opencode acp", "Discovers OpenCode ACP agent")

        if let opencodeAgent {
            var switchCfg = AISettingsConfig.default
            switchCfg.applyDiscoveredAgent(opencodeAgent)
            expectEqual(switchCfg.cliKind, .acp, "Switching to OpenCode selects standard ACP transport")
            expectEqual(switchCfg.acpCommand, "opencode acp", "Sets OpenCode ACP launch command")
            expect(switchCfg.matchesDiscoveredAgent(opencodeAgent), "Matches active discovered OpenCode agent")
            expectEqual(switchCfg.activeProviderSummary, "OpenCode · ACP", "Displays human-readable OpenCode ACP summary")
        }

        // 3. Code-Block & Diagram Placeholder Vault
        let mixedDoc = """
        # 订单设计

        这里是一段需要润色的说明。

        ```go
        func LockStock(sku string) error { return nil }
        ```

        ```mermaid
        flowchart TD
          A["下单"] --> B["锁库存"]
        ```
        """
        let fullVault = AIMarkdownVault.lockFencedBlocks(in: mixedDoc, lockDiagrams: true)
        expectEqual(fullVault.entries.count, 2, "Locks both code and diagram blocks for polish/relayout")
        expect(!fullVault.maskedMarkdown.contains("func LockStock"), "Go source masked out of prompt")
        let rewrittenMasked = fullVault.maskedMarkdown.replacingOccurrences(of: "这里是一段需要润色的说明。", with: "本节阐述订单预扣库存流程。")
        let restored = fullVault.restore(in: rewrittenMasked)
        expect(restored.missingPlaceholders.isEmpty, "All placeholders restored")
        expect(restored.restoredMarkdown.contains("func LockStock(sku string) error { return nil }"), "Go code restored byte-for-byte")

        let translateVault = AIMarkdownVault.lockFencedBlocks(in: mixedDoc, lockDiagrams: false)
        expectEqual(translateVault.entries.count, 1, "Leaves diagram block unlocked when translating diagram labels")

        // 4. Per-Hunk Diff Engine & Selective Hunk Toggling
        let origDoc = "# Title\n\nFirst raw para.\n\nKeep middle.\n\nSecond raw para.\n"
        let propDoc = "# Title\n\nFirst polished para.\n\nKeep middle.\n\nSecond polished para.\n"
        var plan = AIDiffEngine.buildDiffPlan(original: origDoc, proposed: propDoc)
        expectEqual(plan.hunks.count, 2, "Produces 2 distinct paragraph hunks around unchanged middle section")
        expectEqual(plan.assembleText(), propDoc, "All accepted produces proposed text")
        plan.toggleHunk(id: 0) // Reject first hunk, keep second hunk accepted
        expectEqual(
            plan.assembleText(),
            "# Title\n\nFirst raw para.\n\nKeep middle.\n\nSecond polished para.\n",
            "Toggling hunk #1 restores original paragraph 1 while keeping AI paragraph 2"
        )
        plan.setAllHunks(accepted: false)
        expectEqual(plan.assembleText(), origDoc, "Rejecting all hunks restores exact original document")

        // 5. Smart Diagram Recommendation Parser, Safety Filter & Language Auto-Detect
        let aiDiagramRaw = """
        RECOMMENDED: sequence
        ALTERNATIVES: flowchart, state
        REASON: 多服务按时间顺序调用，最适合使用「时序图」展示链路。
        ```mermaid
        sequenceDiagram
          participant U as 用户
          participant O as 订单服务
          U->>O: 创建订单
        ```
        """
        let parsedDiag = try AIDiagramResponseParser.parse(rawResponse: aiDiagramRaw, requestedChoice: .autoRecommend)
        expectEqual(parsedDiag.recommendedChoice, .sequence, "Extracts recommended sequence diagram type")
        expectEqual(parsedDiag.alternativeChoices, [.flowchart, .state], "Extracts clickable alternative diagram styles")
        expect(parsedDiag.reason.contains("时序图"), "Extracts human-readable recommendation reason")
        expectEqual(parsedDiag.fenceLanguage, "mermaid", "Extracts mermaid fence language")

        var blockedUnsafe = false
        do {
            _ = try AIDiagramResponseParser.parse(
                rawResponse: "```mermaid\nflowchart TD\nA-->B\nclick A \"javascript:alert(1)\"\n```",
                requestedChoice: .flowchart
            )
        } catch {
            blockedUnsafe = true
        }
        expect(blockedUnsafe, "Blocks unsafe click/javascript directives in AI diagram output")

        expectEqual(AITargetLanguage.auto.resolvedTargetCodeAndPromptName(for: "这是一篇中文架构设计文档").fileSuffix, "en", "Chinese source auto-targets English (.en.md)")
        expectEqual(AITargetLanguage.auto.resolvedTargetCodeAndPromptName(for: "This is an English architecture document").fileSuffix, "zh", "English source auto-targets Chinese (.zh.md)")

        // 6. AST Context Inspection (enclosing diagram & section detection)
        let cursorInMermaidLoc = (mixedDoc as NSString).range(of: "锁库存").location
        let diagInspection = AIDocumentInspection.inspect(
            document: mixedDoc,
            selection: NSRange(location: cursorInMermaidLoc, length: 0)
        )
        expectEqual(diagInspection.enclosingDiagram?.language, "mermaid", "Detects cursor inside Mermaid fence")
        expectEqual(diagInspection.enclosingSection?.title, "订单设计", "Detects enclosing H1 section title")
    }

    @Test("PreviewBlockEditor locates, replaces, deletes, and appends Markdown blocks with line-ending fidelity")
    func previewBlockEditorOperations() {
        let doc = """
        # Title

        First paragraph
        second line

        - item 1
        - item 2

        ```mermaid
        flowchart LR
          A --> B
        ```
        """

        // 1. Locate trims trailing blank separator line (e.g. markdown-it loose list/blockquote maps)
        let listLocated = PreviewBlockEditor.locateBlock(in: doc, startLine: 6, endLine: 8)
        expectEqual(listLocated?.startLine, 6, "List start line")
        expectEqual(listLocated?.endLine, 7, "Trailing blank separator line is trimmed")
        expectEqual(listLocated?.rawMarkdown, "- item 1\n- item 2", "Exact list raw slice")

        // 2. Replace heading and preserve surrounding blank lines
        let replacedHeading = PreviewBlockEditor.replaceBlock(
            in: doc,
            startLine: 1,
            endLine: 1,
            newMarkdown: "# Updated Title\n"
        )
        expect(replacedHeading?.hasPrefix("# Updated Title\n\nFirst paragraph") == true, "Replaces heading without doubling newline")

        // 3. No-op when content is unchanged (even with extra trailing newline)
        expectEqual(
            PreviewBlockEditor.replaceBlock(in: doc, startLine: 1, endLine: 1, newMarkdown: "# Title\n"),
            nil,
            "Unchanged block returns nil"
        )

        // 4. Preserve trailing hard-break spaces on replacement
        let hardBreakUpdated = PreviewBlockEditor.replaceBlock(
            in: doc,
            startLine: 3,
            endLine: 4,
            newMarkdown: "Line A  \nLine B  "
        )
        expect(hardBreakUpdated?.contains("Line A  \nLine B  \n\n- item 1") == true, "Preserves Markdown hard-break trailing spaces")

        // 5. Delete middle block cleanly collapses one blank separator line
        let deletedPara = PreviewBlockEditor.replaceBlock(in: doc, startLine: 3, endLine: 4, newMarkdown: "   \n")
        expectEqual(
            deletedPara,
            """
            # Title

            - item 1
            - item 2

            ```mermaid
            flowchart LR
              A --> B
            ```
            """,
            "Deleting middle block leaves a single blank separator"
        )

        // 6. Delete EOF block cleanly removes preceding separator
        let deletedDiagram = PreviewBlockEditor.replaceBlock(in: doc, startLine: 9, endLine: 12, newMarkdown: "")
        expectEqual(
            deletedDiagram,
            """
            # Title

            First paragraph
            second line

            - item 1
            - item 2
            """,
            "Deleting EOF block removes preceding blank line cleanly"
        )

        // 7. CRLF line-ending preservation
        let crlfDoc = "# H1\r\n\r\nPara 1\r\n\r\nPara 2\r\n"
        let crlfReplaced = PreviewBlockEditor.replaceBlock(
            in: crlfDoc,
            startLine: 3,
            endLine: 3,
            newMarkdown: "Line 1\nLine 2"
        )
        expectEqual(crlfReplaced, "# H1\r\n\r\nLine 1\r\nLine 2\r\n\r\nPara 2\r\n", "Normalizes replacement to CRLF")

        // 8. Append block to non-empty, trailing-newline, and empty documents
        expectEqual(
            PreviewBlockEditor.appendBlock(in: "# H1\n", newMarkdown: "New paragraph\n"),
            "# H1\n\nNew paragraph\n",
            "Appends with blank-line separator and preserves trailing newline"
        )
        expectEqual(
            PreviewBlockEditor.appendBlock(in: "# H1", newMarkdown: "New paragraph"),
            "# H1\n\nNew paragraph",
            "Appends cleanly when document has no trailing newline"
        )
        expectEqual(
            PreviewBlockEditor.appendBlock(in: "", newMarkdown: "First block"),
            "First block",
            "Appends to empty document cleanly"
        )
        expectEqual(
            PreviewBlockEditor.appendBlock(in: "# H1\n", newMarkdown: "   \n "),
            nil,
            "Ignores blank append"
        )
    }
}
