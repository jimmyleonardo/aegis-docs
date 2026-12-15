import Foundation

// MARK: - Models

struct EvalCase: Codable, Hashable, Identifiable {
    var id: UUID = UUID()
    var question: String
    var expectedTitles: [String]
}

struct EvalDoc: Codable, Hashable {
    var title: String
    var markdown: String
}

struct EvalDataset: Codable, Hashable {
    var name: String
    var cases: [EvalCase]
    /// When set, evals run against this fixed corpus instead of the live library (reproducible).
    var corpus: [EvalDoc]?
}

struct EvalMetrics: Codable, Hashable, Identifiable {
    var id: String { label }
    var label: String
    var contextual: Bool
    var hitAt1: Double
    var recallAt5: Double
    var mrr: Double
    var avgLatencyMs: Double
    var cases: Int
    var misses: [String] = []
}

struct EvalRun: Codable, Hashable, Identifiable {
    var id: UUID = UUID()
    var date: Date = Date()
    var datasetName: String
    var provider: String
    var model: String
    var results: [EvalMetrics]
    var faithfulness: Double? = nil
    var citationAccuracy: Double? = nil
    var judgedCases: Int? = nil

    var best: EvalMetrics? { results.max { ($0.mrr, $0.recallAt5) < ($1.mrr, $1.recallAt5) } }
}

// MARK: - Harness

enum EvalHarness {
    struct Variant: Hashable {
        let config: RetrievalConfig
        let contextual: Bool
        var label: String { config.label + (contextual ? " + contextual" : "") }
    }

    static let defaultVariants: [Variant] = [
        Variant(config: RetrievalConfig(mode: .keyword, rerank: .none, graphExpansion: false), contextual: false),
        Variant(config: RetrievalConfig(mode: .vector, rerank: .none, graphExpansion: false), contextual: false),
        Variant(config: RetrievalConfig(mode: .vector, rerank: .none, graphExpansion: false), contextual: true),
        Variant(config: RetrievalConfig(mode: .hybrid, rerank: .none, graphExpansion: false), contextual: true),
        Variant(config: RetrievalConfig(mode: .hybrid, rerank: .local, graphExpansion: false), contextual: true),
        Variant(config: RetrievalConfig(mode: .hybrid, rerank: .local, graphExpansion: true), contextual: true)
    ]

    /// Unique doc titles in rank order.
    static func rankedTitles(_ hits: [KnowledgeSearchHit]) -> [String] {
        var seen: Set<String> = []
        var out: [String] = []
        for h in hits where !seen.contains(h.chunk.title.lowercased()) {
            seen.insert(h.chunk.title.lowercased())
            out.append(h.chunk.title)
        }
        return out
    }

    static func score(ranked: [String], expected: [String]) -> (hit1: Double, recall5: Double, rr: Double) {
        let exp = Set(expected.map { $0.lowercased() })
        guard !exp.isEmpty else { return (0, 0, 0) }
        let lower = ranked.map { $0.lowercased() }
        let hit1: Double = lower.first.map { exp.contains($0) } == true ? 1 : 0
        let recall5 = Double(Set(lower.prefix(5)).intersection(exp).count) / Double(exp.count)
        let rank = lower.firstIndex { exp.contains($0) }
        return (hit1, recall5, rank.map { 1 / Double($0 + 1) } ?? 0)
    }

    static func items(from dataset: EvalDataset, library: [DocItem]) -> [DocItem] {
        guard let corpus = dataset.corpus else { return library }
        return corpus.map { DocItem(title: $0.title, kind: .note, category: .other, notesMarkdown: $0.markdown) }
    }

    static func run(dataset: EvalDataset, library: [DocItem], embedder: Embedder, variants: [Variant] = defaultVariants,
                    voyageKey: String = "", progress: @escaping @Sendable (Double) -> Void) async throws -> EvalRun {
        let docs = items(from: dataset, library: library)
        let sources = KnowledgeIndexer.sources(items: docs, localFiles: [])
        let graph = RetrievalPipeline.linkGraph(items: docs)
        var indexes: [Bool: KnowledgeIndexFile] = [:]
        for ctx in Set(variants.map(\.contextual)) {
            indexes[ctx] = try await KnowledgeIndexer.build(sources: sources, previous: nil, embedder: embedder, contextual: ctx) { _ in }
        }
        var qVectors: [UUID: [Float]] = [:]
        for (i, c) in dataset.cases.enumerated() {
            qVectors[c.id] = try await embedder.embed([c.question]).first.map(Embedder.normalize)
            progress(0.3 * Double(i + 1) / Double(max(1, dataset.cases.count)))
        }
        var results: [EvalMetrics] = []
        for (vi, v) in variants.enumerated() {
            guard let index = indexes[v.contextual] else { continue }
            var h1 = 0.0, r5 = 0.0, rr = 0.0, latency = 0.0
            var misses: [String] = []
            for c in dataset.cases {
                let t0 = Date()
                let hits = await RetrievalPipeline.retrieve(query: c.question, queryVector: qVectors[c.id], index: index,
                                                            config: v.config, graph: graph, limit: 8, voyageKey: voyageKey)
                latency += Date().timeIntervalSince(t0) * 1000
                let s = score(ranked: rankedTitles(hits), expected: c.expectedTitles)
                h1 += s.hit1; r5 += s.recall5; rr += s.rr
                if s.rr == 0 { misses.append(c.question) }
            }
            let n = Double(max(1, dataset.cases.count))
            results.append(EvalMetrics(label: v.label, contextual: v.contextual, hitAt1: h1 / n, recallAt5: r5 / n,
                                       mrr: rr / n, avgLatencyMs: latency / n, cases: dataset.cases.count, misses: misses))
            progress(0.3 + 0.7 * Double(vi + 1) / Double(variants.count))
        }
        return EvalRun(datasetName: dataset.name, provider: embedder.kind.rawValue, model: embedder.model, results: results)
    }

    /// Heuristic dataset from the live library: asks about each doc's opening statement without reusing its title.
    static func heuristicDataset(from library: [DocItem], maxCases: Int = 40) -> EvalDataset {
        var cases: [EvalCase] = []
        for doc in library.shuffled() where doc.notesMarkdown.count >= 160 {
            let summary = KnowledgeIndexer.summary(of: doc.notesMarkdown)
            let titleTokens = Set(MarkdownText.tokens(doc.title))
            let words = MarkdownText.tokens(summary).filter { !titleTokens.contains($0) }
            guard words.count >= 4 else { continue }
            let q = "Which note explains " + words.prefix(7).joined(separator: " ") + "?"
            cases.append(EvalCase(question: q, expectedTitles: [doc.title]))
            if cases.count >= maxCases { break }
        }
        return EvalDataset(name: "Library (heuristic)", cases: cases, corpus: nil)
    }

    // MARK: Built-in sample (reproducible, works with an empty library)

    static let sample: EvalDataset = {
        let corpus: [EvalDoc] = [
            EvalDoc(title: "Markdown Vault", markdown: "Every document is mirrored to disk as a Markdown file with YAML frontmatter so it can be opened in Obsidian or any editor.\n## Import\nFiles edited outside the app are imported back only when they are newer than the stored document, so stale copies never overwrite fresh edits.\n## Renames\nA path map keeps track of renamed titles and moves the file instead of duplicating it. Related: [[Version History]]"),
            EvalDoc(title: "Version History", markdown: "Each meaningful edit stores a snapshot, so any change can be compared side by side and rolled back.\nSelf-healing fixes go through the same snapshots, which makes automated edits reversible."),
            EvalDoc(title: "Heal Engine", markdown: "The heal engine scans the library for broken wikilinks, unlinked mentions, near-duplicate pages, stale pages and documentation that drifted from source code.\n## Modes\nIn auto mode only safe, high-confidence fixes are applied; rewrites wait in a review queue with a diff. See [[Code Drift]] and [[Version History]]."),
            EvalDoc(title: "Code Drift", markdown: "A page pinned to a source file remembers the git commit it describes. When the file gets a newer commit the page is flagged as outdated.\nAn LLM can rewrite the page against the current source, and the result is shown as a diff before it is accepted."),
            EvalDoc(title: "RAG Index", markdown: "Pages are split at headings into chunks of about 1200 characters, embedded, and stored with a content hash so unchanged chunks reuse their vectors on rebuild.\nSearch combines vector similarity with BM25 keyword scoring. Related: [[Reranking]]"),
            EvalDoc(title: "Reranking", markdown: "After candidate retrieval, a second stage re-scores the top passages using query coverage, exact phrase matches, title matches and term proximity.\nA hosted cross-encoder from Voyage can be used instead for higher precision."),
            EvalDoc(title: "Embedding Providers", markdown: "Vectors can be produced on-device with Apple NaturalLanguage, locally through Ollama with nomic-embed-text, or through hosted APIs from OpenAI and Voyage.\nOn-device is free and private; hosted models are more accurate but send text off the machine."),
            EvalDoc(title: "Guardrails", markdown: "Before any text is sent to a hosted model, API keys, private keys, tokens, assigned passwords and email addresses are replaced with redaction markers.\nA local-only switch blocks hosted providers entirely for sensitive work."),
            EvalDoc(title: "MCP Server", markdown: "The stdio server exposes tools to coding agents in editors such as Claude Code and Cursor: semantic search with citations, the heal queue, outdated-page reports and work item tools.\nAgents get grounded project context instead of guessing. See [[Work Items]]."),
            EvalDoc(title: "Work Items", markdown: "Ideas, product requirement documents, bugs and tasks are tracked as first-class items with acceptance criteria and a pipeline: inbox, specified, ready, running, in review, done.\nAn agent can claim the next ready task and report progress and lessons back."),
            EvalDoc(title: "Architecture Map", markdown: "A repository is scanned into modules, dependencies, cycles and oversized files, then drawn as an interactive diagram.\nEach module links to the pages that describe it, and modules without pages are highlighted as documentation gaps."),
            EvalDoc(title: "Telemetry", markdown: "Every retrieval, model call, agent tool call and healing action is logged with latency and estimated tokens in a JSON Lines file.\nThe insights screen charts volume, p50 and p95 latency, and acceptance rates of automated fixes.")
        ]
        let cases: [EvalCase] = [
            EvalCase(question: "Can I open my notes in Obsidian?", expectedTitles: ["Markdown Vault"]),
            EvalCase(question: "What happens if an old file on disk conflicts with a newer edit?", expectedTitles: ["Markdown Vault"]),
            EvalCase(question: "How do I undo a change?", expectedTitles: ["Version History"]),
            EvalCase(question: "Are automatic fixes reversible?", expectedTitles: ["Version History", "Heal Engine"]),
            EvalCase(question: "Which problems does the library detect by itself?", expectedTitles: ["Heal Engine"]),
            EvalCase(question: "What is the difference between auto and review mode?", expectedTitles: ["Heal Engine"]),
            EvalCase(question: "How does it know a page is outdated compared to the code?", expectedTitles: ["Code Drift"]),
            EvalCase(question: "Can an AI update a page after a commit?", expectedTitles: ["Code Drift"]),
            EvalCase(question: "How big are the chunks used for search?", expectedTitles: ["RAG Index"]),
            EvalCase(question: "Why is rebuilding the search index fast?", expectedTitles: ["RAG Index"]),
            EvalCase(question: "How are search results re-ordered after the first pass?", expectedTitles: ["Reranking"]),
            EvalCase(question: "Is there a cross-encoder option?", expectedTitles: ["Reranking"]),
            EvalCase(question: "Can embeddings run without internet?", expectedTitles: ["Embedding Providers"]),
            EvalCase(question: "Which embedding model should I pull for Ollama?", expectedTitles: ["Embedding Providers"]),
            EvalCase(question: "Will my API keys leak to the model provider?", expectedTitles: ["Guardrails"]),
            EvalCase(question: "How do I keep confidential work fully offline?", expectedTitles: ["Guardrails"]),
            EvalCase(question: "How do coding agents in my editor use this knowledge?", expectedTitles: ["MCP Server"]),
            EvalCase(question: "Can Claude Code report that a page is wrong?", expectedTitles: ["MCP Server"]),
            EvalCase(question: "Where do I track bugs and PRDs?", expectedTitles: ["Work Items"]),
            EvalCase(question: "What statuses does a task move through?", expectedTitles: ["Work Items"]),
            EvalCase(question: "How can I see which parts of a repo have no documentation?", expectedTitles: ["Architecture Map"]),
            EvalCase(question: "Does it detect circular dependencies?", expectedTitles: ["Architecture Map"]),
            EvalCase(question: "How slow are my searches at the 95th percentile?", expectedTitles: ["Telemetry"]),
            EvalCase(question: "Where are model calls and token usage logged?", expectedTitles: ["Telemetry"])
        ]
        return EvalDataset(name: "Built-in sample", cases: cases, corpus: corpus)
    }()
}
