import XCTest
@testable import AegisDocs

final class MarkdownTextTests: XCTestCase {
    func testWikiLinksIgnoreCodeBlocksAndParseAliases() {
        let md = """
        See [[Rule Engine]] and [[Map Local|mapping]] and [[Auth#Tokens]].
        ```
        let x = "[[Not A Link]]"
        ```
        """
        let targets = MarkdownText.wikiLinks(in: md).map(\.target)
        XCTAssertEqual(targets, ["Rule Engine", "Map Local", "Auth"])
    }

    func testLinkFirstMentionSkipsCodeAndExistingLinks() {
        let md = """
        ```
        Rule Engine in code
        ```
        Already [[Rule Engine]] linked. Then rule engine again.
        """
        let out = MarkdownText.linkFirstMention(of: "Rule Engine", in: md)
        XCTAssertNotNil(out)
        XCTAssertTrue(out!.contains("Rule Engine in code"), "code block must be untouched")
        XCTAssertTrue(out!.contains("Then [[Rule Engine|rule engine]] again."))
        XCTAssertTrue(out!.contains("Already [[Rule Engine]] linked."))
    }

    func testFirstUnlinkedMentionNilWhenOnlyLinked() {
        XCTAssertNil(MarkdownText.firstUnlinkedMention(of: "Map Local", in: "Use [[Map Local]] here."))
        XCTAssertNil(MarkdownText.firstUnlinkedMention(of: "Map Local", in: "Use `Map Local` in code span."))
        XCTAssertEqual(MarkdownText.firstUnlinkedMention(of: "Map Local", in: "Use map local here."), "map local")
    }

    func testMentionRequiresWordBoundary() {
        XCTAssertNil(MarkdownText.firstUnlinkedMention(of: "Auth", in: "Authentication is different."))
    }

    func testAppendRelatedIsIdempotentAndReusesSection() {
        var md = "Body"
        md = MarkdownText.appendRelated(title: "A", to: md)
        md = MarkdownText.appendRelated(title: "B", to: md)
        md = MarkdownText.appendRelated(title: "A", to: md)
        XCTAssertEqual(md.components(separatedBy: "## Related").count, 2)
        XCTAssertEqual(md.components(separatedBy: "- [[A]]").count, 2)
        XCTAssertTrue(md.contains("- [[B]]"))
    }

    func testTitleSimilarity() {
        XCTAssertEqual(MarkdownText.titleSimilarity("Rule Engine", "rule engine"), 1)
        XCTAssertGreaterThan(MarkdownText.titleSimilarity("Rule Engin", "Rule Engine"), 0.85)
        XCTAssertLessThan(MarkdownText.titleSimilarity("Cats", "Database Migrations"), 0.3)
    }

    func testLineDiff() {
        let d = MarkdownText.lineDiff(old: "a\nb\nc", new: "a\nB\nc")
        XCTAssertTrue(d.contains { $0.sign == "-" && $0.text == "b" })
        XCTAssertTrue(d.contains { $0.sign == "+" && $0.text == "B" })
        XCTAssertEqual(d.count, 2)
    }
}

final class MarkdownVaultTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("vault-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    func testRenderParseRoundTrip() {
        let item = DocItem(title: "Quote \"test\" : colon", kind: .snippet, category: .swift, code: "print(1)\n```inner```",
                           notesMarkdown: "# Hello\n\nBody [[Link]]", tags: ["a", "b c"], docStatus: .active)
        let parsed = MarkdownVault.parse(MarkdownVault.render(item))
        XCTAssertEqual(parsed.meta["aegis_id"], item.id.uuidString)
        XCTAssertEqual(parsed.meta["title"], item.title)
        XCTAssertEqual(parsed.tags, ["a", "b c"])
        XCTAssertEqual(parsed.body, item.notesMarkdown)
        XCTAssertEqual(parsed.code, item.code)
        XCTAssertEqual(parsed.language, item.language)
        XCTAssertEqual(parsed.meta["status"], "Active")
    }

    func testExportIsStableAndImportDetectsEdits() throws {
        var item = DocItem(title: "Proxy Rules", kind: .note, category: .web, notesMarkdown: "Original", folderName: "API")
        XCTAssertEqual(MarkdownVault.export(items: [item], to: root), 1)
        XCTAssertEqual(MarkdownVault.export(items: [item], to: root), 0, "unchanged docs are not rewritten")
        XCTAssertTrue(MarkdownVault.scanForChanges(items: [item], root: root).updated.isEmpty, "no false imports")

        let file = root.appendingPathComponent("API/Proxy Rules.md")
        var text = try String(contentsOf: file, encoding: .utf8)
        text = text.replacingOccurrences(of: "Original", with: "Edited in Obsidian")
        try text.write(to: file, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(5)], ofItemAtPath: file.path)
        let result = MarkdownVault.scanForChanges(items: [item], root: root)
        XCTAssertEqual(result.updated.count, 1)
        XCTAssertEqual(result.updated.first?.notesMarkdown, "Edited in Obsidian")

        // Rename moves the file instead of leaving a stale copy.
        item.title = "Proxy Rules v2"
        MarkdownVault.export(items: [item], to: root)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: root.appendingPathComponent("API/Proxy Rules v2.md").path))
    }

    func testStaleVaultFileNeverOverwritesNewerDoc() throws {
        var item = DocItem(title: "Doc", kind: .note, category: .other, notesMarkdown: "v1")
        MarkdownVault.export(items: [item], to: root)
        let file = root.appendingPathComponent("Other/Doc.md")
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-60)], ofItemAtPath: file.path)
        item.notesMarkdown = "v2 edited via MCP"
        item.updatedAt = Date()
        XCTAssertTrue(MarkdownVault.scanForChanges(items: [item], root: root).updated.isEmpty)
    }

    func testNewVaultFileIsImportedWithoutDeletingIt() throws {
        let file = root.appendingPathComponent("Ideas/New Idea.md")
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try "---\ntags: [idea]\n---\nHello vault".write(to: file, atomically: true, encoding: .utf8)
        let result = MarkdownVault.scanForChanges(items: [], root: root)
        XCTAssertEqual(result.created.count, 1)
        XCTAssertEqual(result.created.first?.item.title, "New Idea")
        XCTAssertEqual(result.created.first?.item.folderName, "Ideas")
        XCTAssertEqual(result.created.first?.item.tags, ["idea"])
        XCTAssertEqual(result.created.first?.item.notesMarkdown, "Hello vault")
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path), "scan must not delete before the doc is saved")
    }

    func testWorkItemMirrorsAreNeverImportedAsDocs() {
        WorkItemLogic.exportToVault([WorkItem(type: .bug, title: "Crash on launch")], root: root)
        let result = MarkdownVault.scanForChanges(items: [], root: root)
        XCTAssertTrue(result.created.isEmpty, "work item markdown must not become docs")
    }

    func testDuplicateTitlesGetDistinctFiles() {
        let a = DocItem(title: "Same", kind: .note, category: .other, notesMarkdown: "A")
        let b = DocItem(title: "Same", kind: .note, category: .other, notesMarkdown: "B")
        XCTAssertEqual(MarkdownVault.export(items: [a, b], to: root), 2)
    }
}

final class HealEngineTests: XCTestCase {
    private func detect(_ items: [DocItem]) -> [HealProposal] {
        HealEngine.detect(.init(items: items, extraTitles: [], docVectors: [:], checkGit: false))
    }

    func testBrokenLinkSuggestsClosestTitleAndApplies() throws {
        let target = DocItem(title: "Rule Engine", kind: .note, category: .other, notesMarkdown: "x")
        let doc = DocItem(title: "Overview", kind: .note, category: .other, notesMarkdown: "See [[Rule Engin]] for details.")
        let p = try XCTUnwrap(detect([target, doc]).first { $0.kind == .brokenLink })
        XCTAssertEqual(p.after, "[[Rule Engine]]")
        XCTAssertTrue(p.isSafe)
        let updated = try HealEngine.apply(p, items: [target, doc])
        XCTAssertEqual(updated.first?.notesMarkdown, "See [[Rule Engine]] for details.")
    }

    func testValidLinksAreNotFlagged() {
        let a = DocItem(title: "Rule Engine", kind: .note, category: .other, notesMarkdown: "x")
        let b = DocItem(title: "Overview", kind: .note, category: .other, notesMarkdown: "See [[rule engine]].")
        XCTAssertFalse(detect([a, b]).contains { $0.kind == .brokenLink })
    }

    func testUnlinkedMentionDetectedAndApplied() throws {
        let a = DocItem(title: "Map Local", kind: .note, category: .other, notesMarkdown: "x")
        let b = DocItem(title: "Guide", kind: .note, category: .other, notesMarkdown: "Use map local to mock responses.")
        let p = try XCTUnwrap(detect([a, b]).first { $0.kind == .unlinkedMention })
        let out = try HealEngine.apply(p, items: [a, b])
        XCTAssertEqual(out.first?.notesMarkdown, "Use [[Map Local|map local]] to mock responses.")
    }

    func testDuplicateMergeKeepsBothDocs() throws {
        let body = String(repeating: "Configure the proxy certificate then trust it in keychain settings. ", count: 4)
        var old = DocItem(title: "Setup Cert", kind: .note, category: .other, notesMarkdown: body + "\nOld unique line.")
        old.updatedAt = Date().addingTimeInterval(-1000)
        let new = DocItem(title: "Certificate Setup", kind: .note, category: .other, notesMarkdown: body)
        let p = try XCTUnwrap(detect([old, new]).first { $0.kind == .duplicate })
        XCTAssertEqual(p.docID, old.id, "older doc is the one superseded")
        let out = try HealEngine.apply(p, items: [old, new])
        XCTAssertEqual(out.count, 2)
        let keep = try XCTUnwrap(out.first { $0.id == new.id })
        let dropped = try XCTUnwrap(out.first { $0.id == old.id })
        XCTAssertTrue(keep.notesMarkdown.contains("Old unique line."))
        XCTAssertTrue(dropped.notesMarkdown.hasPrefix("> [!WARNING] Superseded by [[Certificate Setup]]"))
        XCTAssertTrue(dropped.tags.contains("superseded"))
    }

    func testApplyFailsCleanlyWhenTextIsGone() {
        let doc = DocItem(title: "X", kind: .note, category: .other, notesMarkdown: "nothing here")
        let p = HealProposal(kind: .brokenLink, strategy: .replaceFirst, docID: doc.id, docTitle: "X",
                             summary: "", detail: "", before: "[[Gone]]", after: "[[Here]]", confidence: 0.9, isSafe: true)
        XCTAssertThrowsError(try HealEngine.apply(p, items: [doc]))
    }

    func testProposalRoundTripsThroughJSONWrittenByMCP() throws {
        // Same shape as the MCP `report_outdated` tool writes.
        let json = """
        [{"id":"\(UUID().uuidString)","kind":"external","strategy":"setReviewStatus","docID":"\(UUID().uuidString)",
          "docTitle":"Doc","summary":"s","detail":"d","before":"","after":"","confidence":0.75,"isSafe":false,
          "status":"pending","source":"mcp","createdAt":"2026-12-15T10:00:00Z"}]
        """
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        let list = try dec.decode([HealProposal].self, from: Data(json.utf8))
        XCTAssertEqual(list.first?.kind, .external)
        XCTAssertEqual(list.first?.source, "mcp")
    }
}

final class KnowledgeIndexTests: XCTestCase {
    func testChunkingSplitsByHeadingAndLength() {
        let long = String(repeating: "word ", count: 600)
        let src = KnowledgeIndexer.Source(docID: UUID(), sourcePath: nil, title: "T",
                                          text: "Intro\n# A\nalpha\n## B\n\(long)")
        let chunks = KnowledgeIndexer.chunk(src)
        XCTAssertTrue(chunks.contains { $0.heading == "A" && $0.text == "alpha" })
        XCTAssertTrue(chunks.filter { $0.heading == "B" }.count >= 2)
        XCTAssertTrue(chunks.allSatisfy { $0.text.count <= 1200 })
    }

    func testOnDeviceIndexAndSearchFindsRelevantDoc() async throws {
        let a = DocItem(title: "Proxy Rules API", kind: .note, category: .other, notesMarkdown: "Rules are evaluated by priority then order.")
        let b = DocItem(title: "Cooking Pasta", kind: .note, category: .other, notesMarkdown: "Boil water and add salt.")
        let embedder = Embedder(kind: .onDevice, model: "NLEmbedding", ollamaHost: "", apiKey: "")
        let index = try await KnowledgeIndexer.build(sources: KnowledgeIndexer.sources(items: [a, b], localFiles: []),
                                                     previous: nil, embedder: embedder) { _ in }
        XCTAssertFalse(index.chunks.isEmpty)
        XCTAssertTrue(index.chunks.allSatisfy { !$0.vector.isEmpty })
        let q = try await embedder.embed(["how are proxy rules ordered"]).first
        let hits = KnowledgeIndexer.search(query: "how are proxy rules ordered", queryVector: q, index: index)
        XCTAssertEqual(hits.first?.chunk.docID, a.id)

        // Incremental rebuild reuses vectors (same hashes).
        let again = try await KnowledgeIndexer.build(sources: KnowledgeIndexer.sources(items: [a, b], localFiles: []),
                                                     previous: index, embedder: embedder) { _ in }
        XCTAssertEqual(again.chunks.map(\.vector), index.chunks.map(\.vector))
    }
}
