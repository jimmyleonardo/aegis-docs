import XCTest
@testable import AegisDocs

final class GuardrailsTests: XCTestCase {
    func testRedactsCommonSecrets() {
        let input = """
        key sk-ant-api03-abcdefghijklmnopqrstuvwxyz012345
        aws AKIAABCDEFGHIJKLMNOP
        gh ghp_abcdefghijklmnopqrstuvwxyz0123456789
        password = hunter2hunter2
        mail me at dev@example.com
        -----BEGIN RSA PRIVATE KEY-----
        MIIEow
        -----END RSA PRIVATE KEY-----
        """
        let r = Guardrails.redact(input)
        XCTAssertFalse(r.text.contains("sk-ant-api03"))
        XCTAssertFalse(r.text.contains("AKIAABCDEFGHIJKLMNOP"))
        XCTAssertFalse(r.text.contains("ghp_"))
        XCTAssertFalse(r.text.contains("hunter2hunter2"))
        XCTAssertTrue(r.text.contains("password = [REDACTED:secret]"), "keeps the key name for readability")
        XCTAssertFalse(r.text.contains("dev@example.com"))
        XCTAssertFalse(r.text.contains("MIIEow"))
        XCTAssertGreaterThanOrEqual(r.findings.count, 6)
    }

    func testLeavesNormalTextAlone() {
        let text = "Rules are evaluated by priority. Use `tokenizer` and the password field in the form."
        XCTAssertEqual(Guardrails.redact(text).text, text)
        XCTAssertTrue(Guardrails.redact(text).findings.isEmpty)
    }
}

final class RetrievalPipelineTests: XCTestCase {
    private func chunk(_ title: String, _ text: String, doc: UUID = UUID()) -> KnowledgeChunk {
        KnowledgeChunk(id: UUID().uuidString, docID: doc, sourcePath: nil, title: title, heading: "", text: text, hash: "", vector: [])
    }

    func testBM25PrefersRareTermsAndTitles() {
        let chunks = [
            chunk("Cache layer", "Redis stores sessions. The cache is fast."),
            chunk("Database", "Postgres stores data. The data is durable. Redis is optional."),
            chunk("Notes", "The the the generic text about stuff.")
        ]
        let s = RetrievalPipeline.keywordScores(query: "redis cache", chunks: chunks)
        XCTAssertEqual(s.firstIndex(of: s.max()!), 0)
        XCTAssertEqual(s[2], 0)
    }

    func testKeywordModeWorksWithoutVectors() async {
        let a = chunk("Proxy Rules", "Rules are evaluated by priority.")
        let b = chunk("Pasta", "Boil water.")
        let index = KnowledgeIndexFile(provider: "x", model: "x", builtAt: Date(), chunks: [a, b])
        let hits = await RetrievalPipeline.retrieve(query: "rules priority", queryVector: nil, index: index,
                                                    config: RetrievalConfig(mode: .keyword, rerank: .local, graphExpansion: false))
        XCTAssertEqual(hits.first?.chunk.title, "Proxy Rules")
        XCTAssertFalse(hits.contains { $0.chunk.title == "Pasta" })
    }

    func testGraphExpansionPullsLinkedNeighbour() async {
        let aID = UUID(), bID = UUID()
        let a = chunk("Auth Flow", "Login uses tokens issued by the server.", doc: aID)
        let b = chunk("Session Store", "Persisted in Redis with expiry.", doc: bID)
        let index = KnowledgeIndexFile(provider: "x", model: "x", builtAt: Date(), chunks: [a, b])
        let graph: [UUID: Set<UUID>] = [aID: [bID], bID: [aID]]
        let without = await RetrievalPipeline.retrieve(query: "login tokens", queryVector: nil, index: index,
                                                       config: RetrievalConfig(mode: .keyword, rerank: .none, graphExpansion: false), graph: graph)
        let with = await RetrievalPipeline.retrieve(query: "login tokens", queryVector: nil, index: index,
                                                    config: RetrievalConfig(mode: .keyword, rerank: .none, graphExpansion: true), graph: graph)
        XCTAssertFalse(without.contains { $0.chunk.docID == bID })
        XCTAssertTrue(with.contains { $0.chunk.docID == bID })
        XCTAssertEqual(with.first?.chunk.docID, aID, "the neighbour never outranks the direct match")
    }

    func testLinkGraphIsBidirectional() {
        let a = DocItem(title: "A", kind: .note, category: .other, notesMarkdown: "see [[B]]")
        let b = DocItem(title: "B", kind: .note, category: .other, notesMarkdown: "")
        let g = RetrievalPipeline.linkGraph(items: [a, b])
        XCTAssertEqual(g[a.id], [b.id])
        XCTAssertEqual(g[b.id], [a.id])
    }

    func testCodeChunkingSplitsAtDeclarations() {
        let src = KnowledgeIndexer.Source(docID: nil, sourcePath: "/x.swift", title: "repo/x.swift",
                                          text: "import Foundation\n\nstruct A {\n    func a() {}\n}\n\nfunc helper() -> Int {\n    1\n}\n", isCode: true)
        let chunks = KnowledgeIndexer.chunkCode(src)
        XCTAssertTrue(chunks.contains { $0.heading.hasPrefix("struct A") })
        XCTAssertTrue(chunks.contains { $0.heading.hasPrefix("func helper") })
    }

    func testContextualEmbedTextIncludesDocContext() {
        let t = KnowledgeIndexer.embedText(title: "Vault", summary: "Mirrors docs as files", heading: "Import", text: "body", contextual: true)
        XCTAssertTrue(t.contains("Document: Vault") && t.contains("About: Mirrors docs as files") && t.contains("Section: Import"))
        XCTAssertEqual(KnowledgeIndexer.embedText(title: "Vault", summary: "x", heading: "Import", text: "body", contextual: false), "Vault\nImport\nbody")
    }
}

final class EvalHarnessTests: XCTestCase {
    func testScoring() {
        let s = EvalHarness.score(ranked: ["B", "A", "C"], expected: ["A"])
        XCTAssertEqual(s.hit1, 0)
        XCTAssertEqual(s.recall5, 1)
        XCTAssertEqual(s.rr, 0.5, accuracy: 1e-9)
        XCTAssertEqual(EvalHarness.score(ranked: ["X"], expected: ["A"]).rr, 0)
    }

    func testBuiltInSampleIsConsistent() {
        let titles = Set(EvalHarness.sample.corpus!.map(\.title))
        for c in EvalHarness.sample.cases {
            XCTAssertTrue(c.expectedTitles.allSatisfy(titles.contains), "unknown expected title in: \(c.question)")
        }
    }

    func testRunOnBuiltInSampleProducesSaneMetrics() async throws {
        let embedder = Embedder(kind: .onDevice, model: "NLEmbedding", ollamaHost: "", apiKey: "")
        let run = try await EvalHarness.run(dataset: EvalHarness.sample, library: [], embedder: embedder) { _ in }
        XCTAssertEqual(run.results.count, EvalHarness.defaultVariants.count)
        for m in run.results {
            XCTAssertTrue((0...1).contains(m.mrr) && (0...1).contains(m.recallAt5) && (0...1).contains(m.hitAt1))
            XCTAssertEqual(m.cases, EvalHarness.sample.cases.count)
        }
        let best = try XCTUnwrap(run.best)
        XCTAssertGreaterThan(best.mrr, 0.5, "the best retrieval strategy should find most answers in the sample")
        print("EVAL RESULTS:\n" + run.results.map { String(format: "%-45@ hit@1 %.2f  recall@5 %.2f  MRR %.3f", $0.label as NSString, $0.hitAt1, $0.recallAt5, $0.mrr) }.joined(separator: "\n"))
    }
}

final class WorkItemTests: XCTestCase {
    func testNextTaskPicksHighestPriorityReadyTaskOrBug() {
        var a = WorkItem(type: .task, title: "low", status: .ready, priority: "P3")
        a.createdAt = Date(timeIntervalSince1970: 1)
        let b = WorkItem(type: .bug, title: "urgent", status: .ready, priority: "P0", repo: "aegis-docs")
        let c = WorkItem(type: .prd, title: "prd is never claimed", status: .ready, priority: "P0")
        let d = WorkItem(type: .task, title: "not ready", status: .specd, priority: "P0")
        XCTAssertEqual(WorkItemLogic.nextTask([a, b, c, d])?.title, "urgent")
        XCTAssertEqual(WorkItemLogic.nextTask([a, b, c, d], repo: "other")?.title, nil)
        XCTAssertEqual(WorkItemLogic.nextTask([a, c, d])?.title, "low")
    }

    func testParseBreakdown() {
        let reply = """
        Here are the tasks:
        - Add login form :: shows email and password; validates empty input
        - [ ] Store session token :: token saved to keychain
        1. Write docs
        """
        let tasks = WorkItemLogic.parseBreakdown(reply)
        XCTAssertEqual(tasks.map(\.title), ["Add login form", "Store session token", "Write docs"])
        XCTAssertEqual(tasks[0].criteria, ["shows email and password", "validates empty input"])
        XCTAssertEqual(tasks[2].criteria, [])
    }

    func testDecodesWorkItemWrittenByMCP() throws {
        let json = """
        [{"id":"\(UUID().uuidString)","type":"bug","title":"Crash","body":"","status":"inbox","priority":"P1",
          "acceptanceCriteria":["no crash"],"linkedDocIDs":[],"source":"mcp","createdAt":"2026-12-15T10:00:00Z","updatedAt":"2026-12-15T10:00:00Z",
          "repo":"aegis-docs",
          "log":[{"id":"\(UUID().uuidString)","date":"2026-12-15T10:00:00Z","source":"mcp","message":"Created","status":"inbox","testsPassed":true}]}]
        """
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        let items = try dec.decode([WorkItem].self, from: Data(json.utf8))
        XCTAssertEqual(items.first?.type, .bug)
        XCTAssertEqual(items.first?.repo, "aegis-docs")
        XCTAssertEqual(items.first?.log.first?.testsPassed, true)
    }

    func testVaultExportOnlyDeletesGeneratedFiles() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("wi-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let item = WorkItem(type: .idea, title: "Self healing")
        WorkItemLogic.exportToVault([item], root: root)
        let dir = root.appendingPathComponent("Work Items")
        try "mine".write(to: dir.appendingPathComponent("My own notes.md"), atomically: true, encoding: .utf8)
        WorkItemLogic.exportToVault([], root: root)
        let files = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        XCTAssertEqual(files, ["My own notes.md"])
    }
}

final class TelemetryTests: XCTestCase {
    func testAppendLoadAndMCPLineCompatibility() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("t-\(UUID().uuidString).jsonl")
        defer { try? FileManager.default.removeItem(at: url) }
        Telemetry.append(TelemetryEvent(kind: "rag", name: "search", latencyMs: 12), to: url)
        // Line in the exact shape the MCP server writes.
        let mcpLine = #"{"id":"\#(UUID().uuidString)","date":"2026-12-15T10:00:00Z","kind":"mcp","name":"semantic_search","latencyMs":3.5,"ok":true,"detail":"aegisdocs-mcp"}"# + "\n"
        let handle = try FileHandle(forWritingTo: url)
        try handle.seekToEnd(); try handle.write(contentsOf: Data(mcpLine.utf8)); try handle.close()
        let events = Telemetry.load(from: url)
        XCTAssertEqual(events.map(\.kind), ["rag", "mcp"])
        XCTAssertEqual(Telemetry.percentile([1, 2, 3, 4, 100], 0.5), 3)
    }
}

final class ArchitectureLayoutTests: XCTestCase {
    func testCyclesDoNotPushModulesOffScreen() {
        let names = ["App", "Views", "Store", "Services", "Theme", "Models"]
        let edges = [("App", "Views"), ("Views", "Store"), ("Store", "Views"), ("Services", "Store"), ("Store", "Services"),
                     ("Views", "Theme"), ("Theme", "Views"), ("Store", "Models")]
        let layers = ArchitectureLayout.layers(names: names, edges: edges)
        XCTAssertEqual(Set(layers.keys), Set(names))
        XCTAssertEqual(layers.values.min(), 0, "the first column is never empty")
        XCTAssertLessThan(layers.values.max() ?? 99, names.count - 1, "cycles must not inflate depth")
        XCTAssertEqual(Set(layers.values), Set(0...(layers.values.max() ?? 0)), "no empty columns")
        let chain = (0..<10).map { "M\($0)" }
        let chainLayers = ArchitectureLayout.layers(names: chain, edges: (0..<9).map { ("M\($0)", "M\($0 + 1)") })
        XCTAssertLessThanOrEqual((chainLayers.values.max() ?? 0) + 1, ArchitectureLayout.maxColumns, "long chains fold into a few columns")
        let (rects, size) = ArchitectureLayout.compute(names: names, edges: edges)
        for r in rects.values { XCTAssertTrue(CGRect(origin: .zero, size: size).contains(r)) }
    }
}

final class FolderPathTests: XCTestCase {
    func testContainsIsCaseInsensitiveAndRespectsBoundaries() {
        XCTAssertTrue(FolderPath.contains("Backend", "backend/Auth"))
        XCTAssertTrue(FolderPath.contains("Backend", "Backend"))
        XCTAssertFalse(FolderPath.contains("Back", "Backend"), "prefix must stop at a / boundary")
        XCTAssertFalse(FolderPath.contains("Backend", nil))
    }

    func testRenameMovesSubfolders() {
        XCTAssertEqual(FolderPath.replacingPrefix("Backend", with: "Server", in: "Backend/Auth/JWT"), "Server/Auth/JWT")
        XCTAssertEqual(FolderPath.replacingPrefix("Backend", with: "Server", in: "Frontend"), "Frontend")
        XCTAssertEqual(FolderPath.parent("A/B/C"), "A/B")
        XCTAssertNil(FolderPath.parent("A"))
        XCTAssertEqual(FolderPath.depth("A/B/C"), 2)
        XCTAssertEqual(FolderPath.name("A/B/C"), "C")
    }

    func testTreeOrderKeepsChildrenUnderParent() {
        let sorted = ["B", "A/C", "A", "A/B", "a/b/x"].sorted(by: FolderPath.treeOrder)
        XCTAssertEqual(sorted, ["A", "A/B", "a/b/x", "A/C", "B"])
    }

    func testVaultUsesNestedDirectoriesAndImportsThemBack() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("nest-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let item = DocItem(title: "JWT", kind: .note, category: .other, notesMarkdown: "x", folderName: "Backend/Auth")
        MarkdownVault.export(items: [item], to: root)
        XCTAssertTrue(FileManager.default.fileExists(atPath: root.appendingPathComponent("Backend/Auth/JWT.md").path))

        let newFile = root.appendingPathComponent("Backend/Auth/Sessions.md")
        try "Session notes".write(to: newFile, atomically: true, encoding: .utf8)
        let created = MarkdownVault.scanForChanges(items: [item], root: root).created
        XCTAssertEqual(created.first?.item.folderName, "Backend/Auth")
    }
}
