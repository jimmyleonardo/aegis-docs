import Foundation

enum RetrievalMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case keyword = "Keyword"
    case vector = "Vector"
    case hybrid = "Hybrid"
    var id: String { rawValue }
}

enum RerankMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case none = "None"
    case local = "Local"
    case voyage = "Voyage"
    var id: String { rawValue }
}

struct RetrievalConfig: Codable, Hashable, Sendable {
    var mode: RetrievalMode = .hybrid
    var rerank: RerankMode = .local
    var graphExpansion: Bool = true

    var label: String {
        var parts = [mode.rawValue]
        if rerank != .none { parts.append("rerank:\(rerank.rawValue.lowercased())") }
        if graphExpansion { parts.append("graph") }
        return parts.joined(separator: " + ")
    }

    static let production = RetrievalConfig()
}

/// Multi-stage retrieval: candidate scoring → graph expansion → rerank → per-doc diversification.
enum RetrievalPipeline {
    /// Doc-to-doc links (wikilinks, both directions) used for graph expansion.
    static func linkGraph(items: [DocItem]) -> [UUID: Set<UUID>] {
        var byTitle: [String: UUID] = [:]
        for i in items { byTitle[i.title.lowercased()] = byTitle[i.title.lowercased()] ?? i.id }
        var graph: [UUID: Set<UUID>] = [:]
        for i in items where i.notesMarkdown.contains("[[") {
            for link in MarkdownText.wikiLinks(in: i.notesMarkdown) {
                guard let target = byTitle[link.target.lowercased()], target != i.id else { continue }
                graph[i.id, default: []].insert(target)
                graph[target, default: []].insert(i.id)
            }
        }
        return graph
    }

    /// BM25-style keyword score of every chunk, normalized to 0...1.
    static func keywordScores(query: String, chunks: [KnowledgeChunk]) -> [Double] {
        let qTokens = Array(Set(MarkdownText.tokens(query)))
        guard !qTokens.isEmpty, !chunks.isEmpty else { return Array(repeating: 0, count: chunks.count) }
        let docs = chunks.map { MarkdownText.tokens($0.title + " " + $0.heading + " " + $0.text) }
        let avgLen = Double(docs.reduce(0) { $0 + $1.count }) / Double(docs.count)
        var df: [String: Int] = [:]
        for d in docs { for t in Set(d) where qTokens.contains(t) { df[t, default: 0] += 1 } }
        let n = Double(chunks.count)
        let k1 = 1.4, b = 0.75
        var scores = [Double](repeating: 0, count: chunks.count)
        for (i, d) in docs.enumerated() {
            var tf: [String: Int] = [:]
            for t in d where qTokens.contains(t) { tf[t, default: 0] += 1 }
            let titleTokens = Set(MarkdownText.tokens(chunks[i].title + " " + chunks[i].heading))
            var s = 0.0
            for t in qTokens {
                guard let f = tf[t] else { continue }
                let idf = log(1 + (n - Double(df[t] ?? 0) + 0.5) / (Double(df[t] ?? 0) + 0.5))
                let freq = Double(f)
                s += idf * (freq * (k1 + 1)) / (freq + k1 * (1 - b + b * Double(d.count) / max(1, avgLen)))
                if titleTokens.contains(t) { s += idf * 0.6 }
            }
            scores[i] = s
        }
        let maxS = scores.max() ?? 0
        return maxS > 0 ? scores.map { $0 / maxS } : scores
    }

    static func retrieve(query: String, queryVector: [Float]?, index: KnowledgeIndexFile, config: RetrievalConfig,
                         graph: [UUID: Set<UUID>] = [:], limit: Int = 8, voyageKey: String = "") async -> [KnowledgeSearchHit] {
        let chunks = index.chunks
        guard !chunks.isEmpty else { return [] }
        let usableVector = (queryVector?.count ?? 0) == (chunks.first?.vector.count ?? -1) ? queryVector : nil
        let kw = config.mode == .vector ? [] : keywordScores(query: query, chunks: chunks)

        // 1. Candidate scoring
        var scored: [KnowledgeSearchHit] = []
        for (i, c) in chunks.enumerated() {
            let sem = usableVector.map { max(0, KnowledgeIndexer.cosine($0, c.vector)) } ?? 0
            let lex = kw.isEmpty ? 0 : kw[i]
            let score: Double
            switch config.mode {
            case .keyword: score = lex
            case .vector: score = usableVector == nil ? 0 : sem
            case .hybrid: score = usableVector == nil ? lex : sem * 0.65 + lex * 0.35
            }
            if score > 0.02 { scored.append(KnowledgeSearchHit(chunk: c, score: score)) }
        }
        scored.sort { $0.score > $1.score }
        var candidates = Array(scored.prefix(40))

        // 2. Graph expansion: pull in linked neighbours of the strongest docs.
        if config.graphExpansion, !graph.isEmpty {
            let present = Set(candidates.compactMap { $0.chunk.docID })
            var added: [KnowledgeSearchHit] = []
            for hit in candidates.prefix(5) {
                guard let id = hit.chunk.docID, let neighbours = graph[id] else { continue }
                for n in neighbours where !present.contains(n) && !added.contains(where: { $0.chunk.docID == n }) {
                    if let best = scored.first(where: { $0.chunk.docID == n }) ?? chunks.first(where: { $0.docID == n }).map({ KnowledgeSearchHit(chunk: $0, score: 0) }) {
                        added.append(KnowledgeSearchHit(chunk: best.chunk, score: max(best.score, hit.score * 0.55)))
                    }
                }
            }
            candidates.append(contentsOf: added)
        }

        // 3. Rerank
        switch config.rerank {
        case .none: break
        case .local: candidates = localRerank(query: query, candidates: candidates)
        case .voyage:
            if let r = await voyageRerank(query: query, candidates: candidates, apiKey: voyageKey) { candidates = r }
            else { candidates = localRerank(query: query, candidates: candidates) }
        }
        candidates.sort { $0.score > $1.score }

        // 4. Diversify: at most 2 chunks per source.
        var perDoc: [String: Int] = [:]
        var out: [KnowledgeSearchHit] = []
        for h in candidates {
            let key = h.chunk.docID?.uuidString ?? h.chunk.sourcePath ?? h.chunk.title
            if perDoc[key, default: 0] >= 2 { continue }
            perDoc[key, default: 0] += 1
            out.append(h)
            if out.count >= limit { break }
        }
        return out
    }

    /// Cheap cross-feature reranker: query coverage, exact phrase, title match, proximity.
    static func localRerank(query: String, candidates: [KnowledgeSearchHit]) -> [KnowledgeSearchHit] {
        let qTokens = Array(Set(MarkdownText.tokens(query)))
        guard !qTokens.isEmpty else { return candidates }
        let phrase = query.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        return candidates.map { h in
            let title = (h.chunk.title + " " + h.chunk.heading).lowercased()
            let body = h.chunk.text.lowercased()
            let tokens = MarkdownText.tokens(body)
            let set = Set(tokens)
            let coverage = Double(qTokens.filter { set.contains($0) || title.contains($0) }.count) / Double(qTokens.count)
            let titleHit = Double(qTokens.filter { title.contains($0) }.count) / Double(qTokens.count)
            let phraseHit: Double = phrase.count >= 6 && body.contains(phrase) ? 1 : 0
            // Proximity: smallest window containing ≥2 distinct query terms.
            var proximity = 0.0
            if qTokens.count >= 2 {
                var last: [String: Int] = [:]
                var best = Int.max
                for (i, t) in tokens.enumerated() where qTokens.contains(t) {
                    last[t] = i
                    if last.count >= 2 { best = min(best, i - (last.values.min() ?? i)) }
                }
                if best != Int.max { proximity = 1 / (1 + Double(best) / 4) }
            }
            let rerank = coverage * 0.45 + titleHit * 0.25 + phraseHit * 0.15 + proximity * 0.15
            return KnowledgeSearchHit(chunk: h.chunk, score: h.score * 0.5 + rerank * 0.5)
        }
    }

    static func voyageRerank(query: String, candidates: [KnowledgeSearchHit], apiKey: String) async -> [KnowledgeSearchHit]? {
        guard !apiKey.isEmpty, !candidates.isEmpty, let url = URL(string: "https://api.voyageai.com/v1/rerank") else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 30)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        let docs = candidates.map { Guardrails.redact("\($0.chunk.title)\n\($0.chunk.heading)\n\($0.chunk.text)").text }
        let body: [String: Any] = ["query": Guardrails.redact(query).text, "documents": docs, "model": "rerank-2-lite"]
        guard let data = try? JSONSerialization.data(withJSONObject: body) else { return nil }
        req.httpBody = data
        guard let (resp, _) = try? await URLSession.shared.data(for: req),
              let obj = try? JSONSerialization.jsonObject(with: resp) as? [String: Any],
              let results = obj["data"] as? [[String: Any]] else { return nil }
        var out = candidates
        for r in results {
            guard let i = r["index"] as? Int, i < out.count, let s = r["relevance_score"] as? Double else { continue }
            out[i] = KnowledgeSearchHit(chunk: out[i].chunk, score: s)
        }
        return out
    }
}
