import Foundation
import NaturalLanguage

// Reads and writes the shared AegisDocs data folder (local, iCloud Drive, custom, or AEGISDOCS_DATA_DIR).
final class MCPStorage {
    private let fm = FileManager.default
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    var localDirURL: URL {
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("AegisDocs", isDirectory: true)
        if !fm.fileExists(atPath: dir.path) {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    var dirURL: URL {
        // Explicit override for tests, CI and sandboxed setups.
        if let override = ProcessInfo.processInfo.environment["AEGISDOCS_DATA_DIR"], !override.isEmpty {
            let dir = URL(fileURLWithPath: override, isDirectory: true)
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            return dir
        }
        let configURL = localDirURL.appendingPathComponent("storage_config.json")
        if let data = try? Data(contentsOf: configURL),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let custom = obj["customSyncFolderPath"] as? String, !custom.isEmpty {
                let customDir = URL(fileURLWithPath: custom, isDirectory: true)
                if !fm.fileExists(atPath: customDir.path) {
                    try? fm.createDirectory(at: customDir, withIntermediateDirectories: true)
                }
                return customDir
            }
            if let useICloud = obj["useICloudDrive"] as? Bool, useICloud {
                let cloudRoot = fm.homeDirectoryForCurrentUser
                    .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true)
                if fm.fileExists(atPath: cloudRoot.path) {
                    let cloudDir = cloudRoot.appendingPathComponent("AegisDocs", isDirectory: true)
                    if !fm.fileExists(atPath: cloudDir.path) {
                        try? fm.createDirectory(at: cloudDir, withIntermediateDirectories: true)
                    }
                    return cloudDir
                }
            }
        }
        return localDirURL
    }

    var libraryURL: URL { dirURL.appendingPathComponent("library.json") }
    var pathsURL: URL { dirURL.appendingPathComponent("learning_paths.json") }
    var foldersURL: URL { dirURL.appendingPathComponent("local_folders.json") }
    var graphURL: URL { dirURL.appendingPathComponent("knowledge_graph.json") }
    var blueprintsURL: URL { dirURL.appendingPathComponent("blueprints.json") }
    var canvasBoardsURL: URL { dirURL.appendingPathComponent("canvas_boards.json") }
    var plannerURL: URL { dirURL.appendingPathComponent("planner.json") }
    var customFoldersURL: URL { dirURL.appendingPathComponent("custom_folders.json") }
    var versionHistoryURL: URL { dirURL.appendingPathComponent("version_history.json") }
    var offlineDirURL: URL { dirURL.appendingPathComponent("offline_archives", isDirectory: true) }

    init() {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        self.encoder = enc

        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        self.decoder = dec
    }

    func loadDocs() -> [MCPDocItem] {
        guard let data = try? Data(contentsOf: libraryURL),
              let items = try? decoder.decode([MCPDocItem].self, from: data) else {
            return []
        }
        return items
    }

    func saveDocs(_ items: [MCPDocItem]) throws {
        let data = try encoder.encode(items)
        try data.write(to: libraryURL, options: .atomic)
    }

    func loadPaths() -> [MCPLearningPath] {
        guard let data = try? Data(contentsOf: pathsURL),
              let paths = try? decoder.decode([MCPLearningPath].self, from: data) else {
            return []
        }
        return paths
    }

    func savePaths(_ paths: [MCPLearningPath]) throws {
        let data = try encoder.encode(paths)
        try data.write(to: pathsURL, options: .atomic)
    }

    func loadLocalFolders() -> [MCPLocalFolder] {
        guard let data = try? Data(contentsOf: foldersURL),
              let folders = try? decoder.decode([MCPLocalFolder].self, from: data) else {
            return []
        }
        return folders
    }

    func loadGraph() -> MCPKnowledgeGraphData {
        guard let data = try? Data(contentsOf: graphURL),
              let graph = try? decoder.decode(MCPKnowledgeGraphData.self, from: data) else {
            return MCPKnowledgeGraphData()
        }
        return graph
    }

    func saveGraph(_ graph: MCPKnowledgeGraphData) throws {
        let data = try encoder.encode(graph)
        try data.write(to: graphURL, options: .atomic)
    }

    func loadBlueprints() -> [MCPProjectBlueprint] {
        guard let data = try? Data(contentsOf: blueprintsURL),
              let bps = try? decoder.decode([MCPProjectBlueprint].self, from: data) else {
            return []
        }
        return bps
    }

    func saveBlueprints(_ bps: [MCPProjectBlueprint]) throws {
        let data = try encoder.encode(bps)
        try data.write(to: blueprintsURL, options: .atomic)
    }

    func loadCanvasBoards() -> [MCPSpatialCanvasBoard] {
        guard let data = try? Data(contentsOf: canvasBoardsURL),
              let boards = try? decoder.decode([MCPSpatialCanvasBoard].self, from: data) else {
            return []
        }
        return boards
    }

    func saveCanvasBoards(_ boards: [MCPSpatialCanvasBoard]) throws {
        let data = try encoder.encode(boards)
        try data.write(to: canvasBoardsURL, options: .atomic)
    }

    func loadPlanner() -> MCPPlannerStoreData {
        guard let data = try? Data(contentsOf: plannerURL),
              let p = try? decoder.decode(MCPPlannerStoreData.self, from: data) else {
            return MCPPlannerStoreData(tasks: [], meetings: [])
        }
        return p
    }

    func savePlanner(_ planner: MCPPlannerStoreData) throws {
        let data = try encoder.encode(planner)
        try data.write(to: plannerURL, options: .atomic)
    }

    func loadCustomFolders() -> [String] {
        guard let data = try? Data(contentsOf: customFoldersURL),
              let folders = try? decoder.decode([String].self, from: data) else {
            return []
        }
        return folders
    }

    func saveCustomFolders(_ folders: [String]) {
        if let data = try? encoder.encode(folders) {
            try? data.write(to: customFoldersURL, options: .atomic)
        }
    }

    func ensureFolderExists(_ rawName: String?) {
        guard let clean = rawName?.trimmingCharacters(in: .whitespacesAndNewlines), !clean.isEmpty else { return }
        var folders = loadCustomFolders()
        if !folders.contains(where: { $0.caseInsensitiveCompare(clean) == .orderedSame }) {
            folders.append(clean)
            folders.sort { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
            saveCustomFolders(folders)
        }
    }

    func recordVersionSnapshot(for doc: MCPDocItem, source: String = "MCP") {
        var history: [UUID: [MCPDocVersionSnapshot]] = [:]
        if let data = try? Data(contentsOf: versionHistoryURL),
           let decoded = try? decoder.decode([UUID: [MCPDocVersionSnapshot]].self, from: data) {
            history = decoded
        }
        let snap = MCPDocVersionSnapshot(
            id: UUID(),
            docID: doc.id,
            title: doc.title,
            notesMarkdown: doc.notesMarkdown,
            code: doc.code,
            tags: doc.tags,
            source: source,
            savedAt: Date()
        )
        var list = history[doc.id] ?? []
        list.insert(snap, at: 0)
        if list.count > 25 { list = Array(list.prefix(25)) }
        history[doc.id] = list
        if let encoded = try? encoder.encode(history) {
            try? encoded.write(to: versionHistoryURL, options: .atomic)
        }
    }

    static func extractInlineTags(from text: String) -> [String] {
        guard text.contains("#") else { return [] }
        var cleaned = text
        if let codeRegex = try? NSRegularExpression(pattern: "(?s)```.*?```") {
            cleaned = codeRegex.stringByReplacingMatches(in: cleaned, range: NSRange(cleaned.startIndex..., in: cleaned), withTemplate: " ")
        }
        let pattern = #"(?:^|[\s,(])#([A-Za-z][A-Za-z0-9_\-/]{1,32})\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let matches = regex.matches(in: cleaned, range: NSRange(cleaned.startIndex..., in: cleaned))
        var tags: [String] = []
        var seen = Set<String>()
        for match in matches where match.numberOfRanges > 1 {
            guard let range = Range(match.range(at: 1), in: cleaned) else { continue }
            let raw = String(cleaned[range]).lowercased()
            if raw.count == 6 && raw.allSatisfy({ $0.isHexDigit }) { continue }
            if !seen.contains(raw) {
                seen.insert(raw)
                tags.append(raw)
            }
        }
        return tags
    }

    static func extractWikiLinks(from text: String) -> [String] {
        guard text.contains("[[") else { return [] }
        let pattern = #"\[\[([^\[\]]+)\]\]"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let matches = regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
        var out: [String] = []
        for m in matches where m.numberOfRanges > 1 {
            guard let r = Range(m.range(at: 1), in: text) else { continue }
            let clean = String(text[r])
                .components(separatedBy: "|").first?
                .components(separatedBy: "#").first?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !clean.isEmpty { out.append(clean) }
        }
        return out
    }

    func allGraphNodes() -> [MCPGraphNodeSummary] {
        var nodes: [MCPGraphNodeSummary] = []
        for d in loadDocs() {
            let body = [d.subtitle, d.notesMarkdown, d.code].filter { !$0.isEmpty }.joined(separator: "\n")
            let mergedTags = Array(Set(d.tags.map { $0.lowercased() } + Self.extractInlineTags(from: d.notesMarkdown))).sorted()
            let groupCat = (d.folderName?.isEmpty == false) ? d.folderName! : d.category
            nodes.append(MCPGraphNodeSummary(
                id: "doc:\(d.id.uuidString)",
                title: d.title,
                kind: d.kind,
                category: groupCat,
                tags: mergedTags,
                snippetText: String(body.prefix(1200))
            ))
        }
        for p in loadPaths() {
            let body = p.lessons.map { "Step \($0.order): \($0.title)\n\($0.contentMarkdown.prefix(300))" }.joined(separator: "\n")
            let tags = Array(Set((p.tags ?? []) + p.lessons.flatMap { $0.tags ?? [] }))
            nodes.append(MCPGraphNodeSummary(
                id: "path:\(p.id.uuidString)",
                title: p.title,
                kind: "learningPath",
                category: p.category,
                tags: tags,
                snippetText: String(body.prefix(1200))
            ))
        }
        for f in enumerateLocalFiles(limitPerFolder: 120) {
            let content = (try? String(contentsOfFile: f.fullPath, encoding: .utf8)) ?? ""
            let mergedLocalTags = Array(Set([f.folder.name.lowercased()] + Self.extractInlineTags(from: content))).sorted()
            nodes.append(MCPGraphNodeSummary(
                id: "local:\(f.fullPath)",
                title: URL(fileURLWithPath: f.fullPath).lastPathComponent,
                kind: "localFile",
                category: f.folder.name,
                tags: mergedLocalTags,
                snippetText: String(content.prefix(1000))
            ))
        }
        return nodes
    }

    /// Resolves a node identifier ("doc:<uuid>", "path:<uuid>", "local:<path>", raw UUID, or exact/partial title) to a canonical node ID.
    func resolveNodeID(_ input: String, nodes: [MCPGraphNodeSummary]) -> MCPGraphNodeSummary? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if let exact = nodes.first(where: { $0.id == trimmed }) { return exact }
        if let byRawDoc = nodes.first(where: { $0.id == "doc:\(trimmed)" || $0.id == "path:\(trimmed)" || $0.id == "local:\(trimmed)" }) {
            return byRawDoc
        }
        let lower = trimmed.lowercased()
        if let exactTitle = nodes.first(where: { $0.title.lowercased() == lower }) { return exactTitle }
        return nodes.first(where: { $0.title.lowercased().contains(lower) })
    }

    func offlineArchiveHTML(for docID: UUID) -> String? {
        let archiveURL = offlineDirURL.appendingPathComponent("\(docID.uuidString).webarchive")
        guard let data = try? Data(contentsOf: archiveURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let mainRes = plist["WebMainResource"] as? [String: Any],
              let htmlData = mainRes["WebResourceData"] as? Data else {
            return nil
        }
        return String(data: htmlData, encoding: .utf8) ?? String(data: htmlData, encoding: .isoLatin1)
    }

    func enumerateLocalFiles(limitPerFolder: Int = 200) -> [(folder: MCPLocalFolder, relativePath: String, fullPath: String)] {
        let allowedExts: Set<String> = ["md", "markdown", "txt", "yaml", "yml", "json"]
        let skippedDirs: Set<String> = [".git", "node_modules", ".build", "DerivedData", "Pods", ".venv", "dist"]
        var results: [(MCPLocalFolder, String, String)] = []

        for folder in loadLocalFolders() {
            let rootURL = URL(fileURLWithPath: folder.path)
            guard let enumerator = fm.enumerator(
                at: rootURL,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            ) else { continue }

            var count = 0
            while let fileURL = enumerator.nextObject() as? URL {
                let name = fileURL.lastPathComponent
                if let isDir = try? fileURL.resourceValues(forKeys: [.isDirectoryKey]).isDirectory, isDir {
                    if skippedDirs.contains(name) { enumerator.skipDescendants() }
                    continue
                }
                guard allowedExts.contains(fileURL.pathExtension.lowercased()) else { continue }
                let rel = fileURL.path.replacingOccurrences(of: folder.path + "/", with: "")
                results.append((folder, rel, fileURL.path))
                count += 1
                if count >= limitPerFolder { break }
            }
        }
        return results
    }
}

enum HTMLCleaner {
    static func extractReadableText(from html: String, maxChars: Int = 12000) -> String {
        var text = html
        let stripPatterns = [
            "(?is)<script[^>]*>.*?</script>",
            "(?is)<style[^>]*>.*?</style>",
            "(?is)<noscript[^>]*>.*?</noscript>",
            "(?is)<svg[^>]*>.*?</svg>",
            "(?is)<nav[^>]*>.*?</nav>",
            "(?is)<footer[^>]*>.*?</footer>",
            "(?is)<!--.*?-->"
        ]
        for pattern in stripPatterns {
            if let regex = try? NSRegularExpression(pattern: pattern) {
                text = regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: " ")
            }
        }
        // Preserve line breaks for block elements
        let blockPattern = "(?i)</?(p|div|br|li|h[1-6]|pre|code|tr|section|article)[^>]*>"
        if let regex = try? NSRegularExpression(pattern: blockPattern) {
            text = regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "\n")
        }
        // Strip remaining tags
        if let regex = try? NSRegularExpression(pattern: "<[^>]+>") {
            text = regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "")
        }
        // Decode common entities
        let entities: [(String, String)] = [
            ("&nbsp;", " "), ("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"),
            ("&quot;", "\""), ("&#39;", "'"), ("&apos;", "'")
        ]
        for (k, v) in entities {
            text = text.replacingOccurrences(of: k, with: v)
        }
        // Collapse excessive whitespace
        let lines = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let joined = lines.joined(separator: "\n")
        if joined.count > maxChars {
            return String(joined.prefix(maxChars)) + "\n\n...[truncated at \(maxChars) chars]"
        }
        return joined
    }

    static func fetchURLSync(_ url: URL, timeout: TimeInterval = 12) -> Result<String, Error> {
        var req = URLRequest(url: url, timeoutInterval: timeout)
        req.setValue("AegisDocs-MCP/1.0", forHTTPHeaderField: "User-Agent")
        let sem = DispatchSemaphore(value: 0)
        var outcome: Result<String, Error> = .failure(URLError(.timedOut))

        let task = URLSession.shared.dataTask(with: req) { data, _, error in
            defer { sem.signal() }
            if let error {
                outcome = .failure(error)
                return
            }
            guard let data else {
                outcome = .failure(URLError(.zeroByteResource))
                return
            }
            let str = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
            outcome = .success(str)
        }
        task.resume()
        _ = sem.wait(timeout: .now() + timeout + 1)
        return outcome
    }
}

// MARK: - Offline Semantic Similarity Engine (Apple NaturalLanguage)

enum MCPSemanticEngine {
    nonisolated(unsafe) private static let embedding: NLEmbedding? = NLEmbedding.wordEmbedding(for: .english)

    static func similarity(_ a: String, _ b: String) -> Double {
        let tokA = tokenize(a)
        let tokB = tokenize(b)
        guard !tokA.isEmpty, !tokB.isEmpty else { return 0 }
        let lex = tokenCosine(tokA, tokB)
        if let vA = avgVec(tokA), let vB = avgVec(tokB) {
            let neu = max(0, vecCosine(vA, vB))
            if neu > 0 { return min(1.0, lex * 0.45 + neu * 0.55) }
        }
        return lex
    }

    private static func tokenize(_ s: String) -> [String] {
        s.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count >= 3 }
    }

    private static func tokenCosine(_ a: [String], _ b: [String]) -> Double {
        var fA: [String: Double] = [:], fB: [String: Double] = [:]
        for t in a { fA[t, default: 0] += 1 }
        for t in b { fB[t, default: 0] += 1 }
        var dot = 0.0
        for (k, v) in fA { if let w = fB[k] { dot += v * w } }
        guard dot > 0 else { return 0 }
        let nA = sqrt(fA.values.reduce(0) { $0 + $1 * $1 })
        let nB = sqrt(fB.values.reduce(0) { $0 + $1 * $1 })
        return (nA > 0 && nB > 0) ? dot / (nA * nB) : 0
    }

    private static func avgVec(_ tokens: [String]) -> [Double]? {
        guard let emb = embedding else { return nil }
        var sum: [Double]?
        var count = 0.0
        for t in Array(Set(tokens)).prefix(24) {
            guard let v = emb.vector(for: t) else { continue }
            if sum == nil { sum = v }
            else if sum!.count == v.count {
                for i in 0..<v.count { sum![i] += v[i] }
            }
            count += 1
        }
        guard var res = sum, count > 0 else { return nil }
        for i in 0..<res.count { res[i] /= count }
        return res
    }

    private static func vecCosine(_ a: [Double], _ b: [Double]) -> Double {
        guard a.count == b.count, !a.isEmpty else { return 0 }
        var dot = 0.0, mA = 0.0, mB = 0.0
        for i in 0..<a.count { dot += a[i] * b[i]; mA += a[i] * a[i]; mB += b[i] * b[i] }
        let denom = sqrt(mA) * sqrt(mB)
        return denom > 0 ? dot / denom : 0
    }
}

// MARK: - MCP JSON-RPC Server (stdio)
