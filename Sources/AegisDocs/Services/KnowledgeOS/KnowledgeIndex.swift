import Foundation
import NaturalLanguage
import Security

// MARK: - Secrets for embedding providers that are not chat providers

enum EmbeddingKeychain {
    private static let service = "com.jimmyleonardo.AegisDocs.embedding"

    static func save(_ key: String, for kind: EmbeddingProviderKind) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: kind.rawValue
        ]
        SecItemDelete(query as CFDictionary)
        guard !key.isEmpty else { return }
        var attrs = query
        attrs[kSecValueData as String] = Data(key.utf8)
        SecItemAdd(attrs as CFDictionary, nil)
    }

    static func load(for kind: EmbeddingProviderKind) -> String {
        if kind == .openai { return AegisKeychain.load(for: .openai) }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: kind.rawValue,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data, let s = String(data: data, encoding: .utf8) else { return "" }
        return s
    }
}

// MARK: - Embedder

struct Embedder: Sendable {
    let kind: EmbeddingProviderKind
    let model: String
    let ollamaHost: String
    let apiKey: String
    var redactSecrets: Bool = true

    enum EmbedError: LocalizedError {
        case missingKey(String), badResponse(String)
        var errorDescription: String? {
            switch self {
            case .missingKey(let p): return "No API key saved for \(p)."
            case .badResponse(let m): return m
            }
        }
    }

    func embed(_ texts: [String]) async throws -> [[Float]] {
        guard !texts.isEmpty else { return [] }
        switch kind {
        case .onDevice:
            return texts.map(Self.onDeviceVector)
        case .ollama:
            let base = ollamaHost.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            guard let url = URL(string: "\(base)/api/embed") else { throw EmbedError.badResponse("Invalid Ollama URL") }
            let obj = try await postJSON(url: url, headers: [:], body: ["model": model, "input": texts])
            guard let arr = obj["embeddings"] as? [[Double]], arr.count == texts.count else {
                throw EmbedError.badResponse((obj["error"] as? String) ?? "Unexpected Ollama embedding response")
            }
            return arr.map { $0.map(Float.init) }
        case .openai, .voyage:
            guard !apiKey.isEmpty else { throw EmbedError.missingKey(kind.rawValue) }
            let texts = redactSecrets ? texts.map { Guardrails.redact($0).text } : texts
            let endpoint = kind == .openai ? "https://api.openai.com/v1/embeddings" : "https://api.voyageai.com/v1/embeddings"
            guard let url = URL(string: endpoint) else { throw EmbedError.badResponse("Invalid URL") }
            var results: [[Float]] = []
            for batchStart in stride(from: 0, to: texts.count, by: 64) {
                let batch = Array(texts[batchStart..<min(texts.count, batchStart + 64)])
                let obj = try await postJSON(url: url, headers: ["Authorization": "Bearer \(apiKey)"],
                                             body: ["model": model, "input": batch])
                guard let data = obj["data"] as? [[String: Any]] else {
                    let msg = ((obj["error"] as? [String: Any])?["message"] as? String) ?? (obj["detail"] as? String) ?? "Unexpected embedding response"
                    throw EmbedError.badResponse(msg)
                }
                let sorted = data.sorted { ($0["index"] as? Int ?? 0) < ($1["index"] as? Int ?? 0) }
                for d in sorted {
                    guard let v = d["embedding"] as? [Double] else { throw EmbedError.badResponse("Missing embedding") }
                    results.append(v.map(Float.init))
                }
            }
            guard results.count == texts.count else { throw EmbedError.badResponse("Embedding count mismatch") }
            return results
        }
    }

    private func postJSON(url: URL, headers: [String: String], body: [String: Any]) async throws -> [String: Any] {
        var req = URLRequest(url: url, timeoutInterval: 90)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, _) = try await URLSession.shared.data(for: req)
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw EmbedError.badResponse("Non-JSON embedding response")
        }
        return obj
    }

    private static let sentenceLock = NSLock()
    nonisolated(unsafe) private static let sentenceModel: NLEmbedding? = NLEmbedding.sentenceEmbedding(for: .english)

    /// Apple sentence embedding, falling back to a hashed bag-of-words vector so it never fails.
    static func onDeviceVector(_ text: String) -> [Float] {
        let clipped = String(text.prefix(2000))
        // NLEmbedding is not thread-safe: indexing and evals can embed at the same time,
        // so every call goes through one lock (concurrent use crashed in CoreNLP).
        let vector = sentenceLock.withLock { sentenceModel?.vector(for: clipped) }
        if let v = vector {
            var out = v.map(Float.init)
            out.append(contentsOf: hashedVector(clipped, dims: 128))
            return normalize(out)
        }
        return normalize(hashedVector(clipped, dims: 384))
    }

    static func hashedVector(_ text: String, dims: Int) -> [Float] {
        var v = [Float](repeating: 0, count: dims)
        for t in MarkdownText.tokens(text) {
            var h: UInt64 = 1469598103934665603
            for b in t.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
            v[Int(h % UInt64(dims))] += 1
        }
        return v
    }

    static func normalize(_ v: [Float]) -> [Float] {
        let n = sqrt(v.reduce(0) { $0 + $1 * $1 })
        return n > 0 ? v.map { $0 / n } : v
    }
}

// MARK: - Index

enum KnowledgeIndexer {
    struct Source: Sendable {
        let docID: UUID?
        let sourcePath: String?
        let title: String
        let text: String
        var summary: String = ""
        var isCode: Bool = false
    }

    /// First meaningful sentence of a doc: used as the "contextual" header of each chunk.
    static func summary(of text: String) -> String {
        for line in text.components(separatedBy: "\n") {
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.isEmpty || t.hasPrefix("#") || t.hasPrefix("```") || t.hasPrefix("---") || t.hasPrefix(">") && t.contains("[!") { continue }
            let cleaned = t.replacingOccurrences(of: "[[", with: "").replacingOccurrences(of: "]]", with: "")
            return String(cleaned.prefix(220))
        }
        return ""
    }

    static func sources(items: [DocItem], localFiles: [LocalDocFile]) -> [Source] {
        var out: [Source] = items.map { item in
            var text = item.notesMarkdown
            if !item.subtitle.isEmpty { text = item.subtitle + "\n\n" + text }
            if !item.code.isEmpty { text += "\n\n```\(item.language)\n\(item.code.prefix(4000))\n```" }
            if !item.tags.isEmpty { text += "\n\nTags: " + item.tags.joined(separator: ", ") }
            if let u = item.urlString, !u.isEmpty, item.notesMarkdown.isEmpty { text += "\nURL: \(u)" }
            return Source(docID: item.id, sourcePath: nil, title: item.title, text: text,
                          summary: item.subtitle.isEmpty ? summary(of: item.notesMarkdown) : item.subtitle)
        }
        for f in localFiles.prefix(800) where ["md", "markdown", "txt", "yaml", "yml"].contains(f.fileExtension.lowercased()) {
            guard let attrs = try? FileManager.default.attributesOfItem(atPath: f.filePath),
                  (attrs[.size] as? Int ?? 0) < 400_000,
                  let text = try? String(contentsOfFile: f.filePath, encoding: .utf8) else { continue }
            out.append(Source(docID: nil, sourcePath: f.filePath, title: "\(f.folderName)/\(f.relativePath)", text: text,
                              summary: summary(of: text)))
        }
        return out
    }

    static let codeExtensions: Set<String> = ["swift", "ts", "tsx", "js", "jsx", "py", "go", "rs", "java", "kt", "rb", "cs"]
    private static let skipDirs: Set<String> = [".git", ".build", "node_modules", "dist", "build", "target", ".next", "DerivedData", "Pods", ".venv", "__pycache__", "vendor"]

    /// Code files from repositories (e.g. ones mapped in Architecture), split later by declarations.
    static func codeSources(repoPaths: [String], maxFiles: Int = 600) -> [Source] {
        let fm = FileManager.default
        var out: [Source] = []
        for repo in repoPaths {
            let root = URL(fileURLWithPath: repo)
            guard let en = fm.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey], options: [.skipsHiddenFiles]) else { continue }
            let repoName = root.lastPathComponent
            for case let url as URL in en {
                if skipDirs.contains(url.lastPathComponent) { en.skipDescendants(); continue }
                guard codeExtensions.contains(url.pathExtension.lowercased()),
                      let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size < 200_000,
                      let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
                let rel = url.path.replacingOccurrences(of: root.path + "/", with: "")
                out.append(Source(docID: nil, sourcePath: url.path, title: "\(repoName)/\(rel)", text: text,
                                  summary: "Source file \(rel) in \(repoName)", isCode: true))
                if out.count >= maxFiles { return out }
            }
        }
        return out
    }

    private static let declarationPrefixes = [
        "func ", "public func ", "private func ", "static func ", "class ", "final class ", "struct ", "enum ", "protocol ",
        "extension ", "actor ", "def ", "async def ", "class ", "function ", "export function ", "export default function ",
        "export class ", "export const ", "interface ", "export interface ", "type ", "fun ", "fn ", "pub fn ", "impl ", "public class "
    ]

    /// Splits code at top-level-ish declarations; each chunk's heading is the declaration line.
    static func chunkCode(_ source: Source, maxLen: Int = 1500) -> [(heading: String, text: String)] {
        var out: [(String, String)] = []
        var heading = ""
        var buf: [String] = []
        func flush() {
            let body = buf.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !body.isEmpty {
                var rest = Substring(body)
                while !rest.isEmpty { out.append((heading, String(rest.prefix(maxLen)))); rest = rest.dropFirst(maxLen) }
            }
            buf = []
        }
        for line in source.text.components(separatedBy: "\n") {
            let t = line.trimmingCharacters(in: .whitespaces)
            let indent = line.prefix(while: { $0 == " " || $0 == "\t" }).count
            if indent <= 4, declarationPrefixes.contains(where: { t.hasPrefix($0) }) {
                flush()
                heading = String(t.prefix(120))
            }
            buf.append(line)
        }
        flush()
        return out.isEmpty ? [("", String(source.text.prefix(maxLen)))] : out
    }

    static func embedText(title: String, summary: String, heading: String, text: String, contextual: Bool) -> String {
        guard contextual else { return "\(title)\n\(heading)\n\(text)" }
        var head = "Document: \(title)"
        if !summary.isEmpty { head += "\nAbout: \(summary)" }
        if !heading.isEmpty { head += "\nSection: \(heading)" }
        return head + "\n\n" + text
    }

    /// Splits text by markdown headings, then by paragraphs so chunks stay under ~1200 chars.
    static func chunk(_ source: Source) -> [(heading: String, text: String)] {
        let maxLen = 1200
        var sections: [(String, [String])] = [("", [])]
        for line in source.text.components(separatedBy: "\n") {
            if line.hasPrefix("#"), line.prefix(4).contains(" ") || line.hasPrefix("# ") {
                sections.append((line.trimmingCharacters(in: CharacterSet(charactersIn: "# ")), []))
            } else {
                sections[sections.count - 1].1.append(line)
            }
        }
        var out: [(String, String)] = []
        for (heading, lines) in sections {
            let body = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !body.isEmpty || !heading.isEmpty else { continue }
            if body.count <= maxLen {
                out.append((heading, body))
                continue
            }
            var buf = ""
            for para in body.components(separatedBy: "\n\n") {
                if buf.count + para.count > maxLen, !buf.isEmpty {
                    out.append((heading, buf)); buf = ""
                }
                if para.count > maxLen {
                    var rest = Substring(para)
                    while !rest.isEmpty {
                        out.append((heading, String(rest.prefix(maxLen))))
                        rest = rest.dropFirst(maxLen)
                    }
                } else {
                    buf += (buf.isEmpty ? "" : "\n\n") + para
                }
            }
            if !buf.isEmpty { out.append((heading, buf)) }
        }
        if out.isEmpty { out.append(("", source.title)) }
        return out
    }

    /// Incrementally (re)builds the index, reusing vectors for unchanged chunks.
    static func build(sources: [Source], previous: KnowledgeIndexFile?, embedder: Embedder, contextual: Bool = true,
                      progress: @escaping @Sendable (Double) -> Void) async throws -> KnowledgeIndexFile {
        let reusable: [String: [Float]]
        if let prev = previous, prev.provider == embedder.kind.rawValue, prev.model == embedder.model {
            reusable = Dictionary(prev.chunks.map { ($0.hash, $0.vector) }, uniquingKeysWith: { a, _ in a })
        } else {
            reusable = [:]
        }

        var chunks: [KnowledgeChunk] = []
        var embedTexts: [String: String] = [:]
        for s in sources {
            for (i, c) in (s.isCode ? chunkCode(s) : chunk(s)).enumerated() {
                let embedText = Self.embedText(title: s.title, summary: s.summary, heading: c.heading, text: c.text, contextual: contextual)
                let hash = MarkdownText.sha(embedText)
                embedTexts[hash] = embedText
                let key = (s.docID?.uuidString ?? s.sourcePath ?? s.title) + "#\(i)"
                chunks.append(KnowledgeChunk(id: key, docID: s.docID, sourcePath: s.sourcePath, title: s.title,
                                             heading: c.heading, text: c.text, hash: hash, vector: reusable[hash] ?? []))
            }
        }

        let pending = chunks.indices.filter { chunks[$0].vector.isEmpty }
        let batchSize = embedder.kind == .onDevice ? 32 : 16
        var done = 0
        for start in stride(from: 0, to: pending.count, by: batchSize) {
            try Task.checkCancellation()
            let idxs = Array(pending[start..<min(pending.count, start + batchSize)])
            let texts = idxs.map { embedTexts[chunks[$0].hash] ?? chunks[$0].text }
            let vecs = try await embedder.embed(texts)
            for (k, idx) in idxs.enumerated() { chunks[idx].vector = Embedder.normalize(vecs[k]) }
            done += idxs.count
            progress(Double(done) / Double(max(1, pending.count)))
        }
        progress(1)
        return KnowledgeIndexFile(provider: embedder.kind.rawValue, model: embedder.model, builtAt: Date(), chunks: chunks, contextual: contextual)
    }

    static func cosine(_ a: [Float], _ b: [Float]) -> Double {
        guard a.count == b.count, !a.isEmpty else { return 0 }
        var dot: Float = 0
        for i in 0..<a.count { dot += a[i] * b[i] }
        return Double(dot) // vectors are normalized
    }

    /// Hybrid search: vector similarity + keyword overlap (works even if query embedding fails).
    static func search(query: String, queryVector: [Float]?, index: KnowledgeIndexFile, limit: Int = 8) -> [KnowledgeSearchHit] {
        let qTokens = Set(MarkdownText.tokens(query))
        var scored: [KnowledgeSearchHit] = []
        scored.reserveCapacity(index.chunks.count)
        for c in index.chunks {
            var lexical = 0.0
            if !qTokens.isEmpty {
                let hay = (c.title + " " + c.heading + " " + c.text).lowercased()
                let titleHay = (c.title + " " + c.heading).lowercased()
                var hits = 0.0
                for t in qTokens {
                    if titleHay.contains(t) { hits += 1.5 } else if hay.contains(t) { hits += 1 }
                }
                lexical = min(1, hits / Double(qTokens.count) / 1.2)
            }
            var semantic = 0.0
            if let qv = queryVector { semantic = max(0, cosine(qv, c.vector)) }
            let score = queryVector == nil ? lexical : (semantic * 0.7 + lexical * 0.3)
            if score > 0.05 { scored.append(KnowledgeSearchHit(chunk: c, score: score)) }
        }
        scored.sort { $0.score > $1.score }
        // Diversify: at most 2 chunks per document.
        var perDoc: [String: Int] = [:]
        var out: [KnowledgeSearchHit] = []
        for h in scored {
            let key = h.chunk.docID?.uuidString ?? h.chunk.sourcePath ?? h.chunk.title
            if perDoc[key, default: 0] >= 2 { continue }
            perDoc[key, default: 0] += 1
            out.append(h)
            if out.count >= limit { break }
        }
        return out
    }

    /// Mean vector per document, used by the heal engine for duplicates & learned links.
    static func docVectors(_ index: KnowledgeIndexFile) -> [UUID: [Float]] {
        var sums: [UUID: [Float]] = [:]
        for c in index.chunks {
            guard let id = c.docID, !c.vector.isEmpty else { continue }
            if var s = sums[id], s.count == c.vector.count {
                for i in 0..<s.count { s[i] += c.vector[i] }
                sums[id] = s
            } else if sums[id] == nil {
                sums[id] = c.vector
            }
        }
        return sums.mapValues(Embedder.normalize)
    }
}
