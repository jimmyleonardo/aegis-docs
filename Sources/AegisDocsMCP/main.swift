import Foundation
import NaturalLanguage

// MARK: - Shared Data Models (Schema-identical to AegisDocs.app)

struct MCPDocItem: Codable {
    var id: UUID
    var title: String
    var subtitle: String
    var kind: String
    var category: String
    var urlString: String?
    var code: String
    var language: String
    var notesMarkdown: String
    var tags: [String]
    var folderName: String?
    var docStatus: String?
    var isFavorite: Bool
    var hasOfflineArchive: Bool
    var createdAt: Date
    var updatedAt: Date
}

struct MCPDocVersionSnapshot: Codable {
    var id: UUID
    var docID: UUID
    var title: String
    var notesMarkdown: String
    var code: String
    var tags: [String]
    var source: String
    var savedAt: Date
}

struct MCPQuizQuestion: Codable {
    var id: UUID
    var question: String
    var options: [String]
    var correctIndex: Int
    var explanation: String
}

struct MCPLesson: Codable {
    var id: UUID
    var order: Int
    var title: String
    var summary: String
    var contentMarkdown: String
    var codeExample: String
    var language: String
    var exercisePrompt: String
    var referenceURLs: [String]
    var isCompleted: Bool
    var needsReview: Bool?
    var personalNotes: String?
    var quiz: [MCPQuizQuestion]?
    var tags: [String]?
}

struct MCPLearningPath: Codable {
    var id: UUID
    var title: String
    var subtitle: String
    var category: String
    var level: String
    var lessons: [MCPLesson]
    var tags: [String]?
    var createdAt: Date
    var updatedAt: Date
    var lastOpenedAt: Date?
}

struct MCPLocalFolder: Codable {
    var id: UUID
    var name: String
    var path: String
    var addedAt: Date
}

struct MCPKnowledgeLink: Codable {
    var id: UUID
    var sourceID: String
    var targetID: String
    var relation: String
    var note: String
    var sourceMCP: String?
    var createdAt: Date
}

struct MCPFindingRecord: Codable {
    var id: UUID
    var sourceMCP: String
    var title: String
    var summary: String
    var clusterName: String
    var docNodeID: String?
    var linkedNodeIDs: [String]
    var tags: [String]
    var createdAt: Date
}

struct MCPKnowledgeGraphData: Codable {
    var version: Int = 1
    var links: [MCPKnowledgeLink] = []
    var findings: [MCPFindingRecord] = []
}

struct MCPBlueprintTask: Codable {
    var id: UUID
    var title: String
    var isDone: Bool
}

struct MCPProjectBlueprint: Codable {
    var id: UUID
    var title: String
    var goal: String
    var status: String
    var linkedNodeIDs: [String]
    var tasks: [MCPBlueprintTask]
    var notesMarkdown: String
    var tags: [String]
    var createdAt: Date
    var updatedAt: Date
}

struct MCPCanvasCard: Codable {
    var id: UUID
    var title: String
    var bodyText: String
    var linkedNodeID: String?
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    var colorIndex: Int
}

struct MCPCanvasConnection: Codable {
    var id: UUID
    var fromCardID: UUID
    var toCardID: UUID
    var label: String
}

struct MCPCanvasStoryStep: Codable {
    var id: UUID
    var cardID: UUID
    var title: String
    var caption: String
}

struct MCPSpatialCanvasBoard: Codable {
    var id: UUID
    var title: String
    var cards: [MCPCanvasCard]
    var connections: [MCPCanvasConnection]
    var storySteps: [MCPCanvasStoryStep]
    var updatedAt: Date
}

struct MCPTaskItem: Codable {
    var id: UUID
    var title: String
    var notes: String
    var priority: String
    var isDone: Bool
    var dueDate: Date?
    var linkedDocIDs: [UUID]
    var calendarEventID: String?
    var createdAt: Date
    var updatedAt: Date
}

struct MCPMeetingItem: Codable {
    var id: UUID
    var title: String
    var startDate: Date
    var endDate: Date
    var locationOrLink: String
    var agendaNotes: String
    var linkedDocIDs: [UUID]
    var meetingNoteDocID: UUID?
    var calendarEventID: String?
    var createdAt: Date
    var updatedAt: Date
}

struct MCPPlannerStoreData: Codable {
    var tasks: [MCPTaskItem]
    var meetings: [MCPMeetingItem]
}

struct MCPGraphNodeSummary {
    let id: String
    let title: String
    let kind: String
    let category: String
    let tags: [String]
    let snippetText: String
}

// MARK: - Storage & Helpers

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

final class AegisDocsMCPServer {
    private let storage = MCPStorage()

    func run() {
        while let line = readLine(strippingNewline: true) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  let data = trimmed.data(using: .utf8),
                  let req = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                continue
            }
            handleRequest(req)
        }
    }

    private func send(_ obj: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: obj),
              var str = String(data: data, encoding: .utf8) else { return }
        str.append("\n")
        if let outData = str.data(using: .utf8) {
            FileHandle.standardOutput.write(outData)
        }
    }

    private func sendResult(id: Any?, result: Any) {
        guard let id else { return }
        send(["jsonrpc": "2.0", "id": id, "result": result])
    }

    private func sendError(id: Any?, code: Int, message: String) {
        guard let id else { return }
        send(["jsonrpc": "2.0", "id": id, "error": ["code": code, "message": message]])
    }

    private func toolTextResult(_ text: String, isError: Bool = false) -> [String: Any] {
        ["content": [["type": "text", "text": text]], "isError": isError]
    }

    private func handleRequest(_ req: [String: Any]) {
        let method = req["method"] as? String ?? ""
        let id = req["id"]

        switch method {
        case "initialize":
            sendResult(id: id, result: [
                "protocolVersion": "2024-11-05",
                "capabilities": [
                    "tools": [String: Any](),
                    "resources": [String: Any](),
                    "prompts": [String: Any]()
                ],
                "serverInfo": ["name": "aegisdocs-mcp", "version": "1.2.1"]
            ])
        case "notifications/initialized":
            break
        case "ping":
            sendResult(id: id, result: [String: Any]())
        case "tools/list":
            sendResult(id: id, result: ["tools": toolDefinitions()])
        case "tools/call":
            guard let params = req["params"] as? [String: Any],
                  let name = params["name"] as? String else {
                sendError(id: id, code: -32602, message: "Missing tool name")
                return
            }
            let args = params["arguments"] as? [String: Any] ?? [:]
            let started = Date()
            let result = executeTool(name: name, args: args)
            logTelemetry(tool: name, started: started, isError: (result["isError"] as? Bool) == true)
            sendResult(id: id, result: result)
        case "resources/list":
            sendResult(id: id, result: ["resources": listResources()])
        case "resources/read":
            guard let params = req["params"] as? [String: Any],
                  let uri = params["uri"] as? String else {
                sendError(id: id, code: -32602, message: "Missing resource uri")
                return
            }
            if let content = readResource(uri: uri) {
                sendResult(id: id, result: ["contents": [content]])
            } else {
                sendError(id: id, code: -32002, message: "Resource not found: \(uri)")
            }
        case "prompts/list":
            sendResult(id: id, result: ["prompts": listPrompts()])
        case "prompts/get":
            guard let params = req["params"] as? [String: Any],
                  let name = params["name"] as? String else {
                sendError(id: id, code: -32602, message: "Missing prompt name")
                return
            }
            let args = params["arguments"] as? [String: Any] ?? [:]
            if let prompt = getPrompt(name: name, args: args) {
                sendResult(id: id, result: prompt)
            } else {
                sendError(id: id, code: -32602, message: "Prompt not found: \(name)")
            }
        default:
            if id != nil {
                sendError(id: id, code: -32601, message: "Method not found: \(method)")
            }
        }
    }

    // MARK: - MCP Resources (Attachable Context)

    private func listResources() -> [[String: Any]] {
        var resources: [[String: Any]] = [
            [
                "uri": "aegisdocs://clusters",
                "name": "Knowledge Clusters Overview",
                "description": "All auto-clustered topics, hubs, and linked document counts",
                "mimeType": "text/markdown"
            ],
            [
                "uri": "aegisdocs://blueprints",
                "name": "Project Blueprints Index",
                "description": "All active Project Blueprints, goals, and build checklists",
                "mimeType": "text/markdown"
            ],
            [
                "uri": "aegisdocs://recent",
                "name": "Recent Notes & Findings",
                "description": "15 most recently updated notes, snippets, and MCP findings",
                "mimeType": "text/markdown"
            ]
        ]

        for bp in storage.loadBlueprints().prefix(20) {
            resources.append([
                "uri": "aegisdocs://blueprint/\(bp.id.uuidString)",
                "name": "Blueprint: \(bp.title)",
                "description": "\(bp.status) • \(bp.linkedNodeIDs.count) linked support docs",
                "mimeType": "text/markdown"
            ])
        }

        for doc in storage.loadDocs().sorted(by: { $0.updatedAt > $1.updatedAt }).prefix(35) {
            resources.append([
                "uri": "aegisdocs://doc/\(doc.id.uuidString)",
                "name": doc.title,
                "description": "[\(doc.kind)] \(doc.folderName ?? doc.category)",
                "mimeType": "text/markdown"
            ])
        }
        return resources
    }

    private func readResource(uri: String) -> [String: Any]? {
        if uri == "aegisdocs://clusters" {
            let res = executeTool(name: "get_clusters", args: [:])
            let text = ((res["content"] as? [[String: Any]])?.first?["text"] as? String) ?? ""
            return ["uri": uri, "mimeType": "text/markdown", "text": text]
        }
        if uri == "aegisdocs://blueprints" {
            let res = executeTool(name: "list_blueprints", args: [:])
            let text = ((res["content"] as? [[String: Any]])?.first?["text"] as? String) ?? ""
            return ["uri": uri, "mimeType": "text/markdown", "text": text]
        }
        if uri == "aegisdocs://recent" {
            let recent = storage.loadDocs().sorted { $0.updatedAt > $1.updatedAt }.prefix(15)
            let lines = recent.map { d in
                "- **\(d.title)** (`doc:\(d.id.uuidString)`) [\(d.kind) · \(d.folderName ?? d.category)]"
            }
            return ["uri": uri, "mimeType": "text/markdown", "text": "# Recent AegisDocs\n\n" + lines.joined(separator: "\n")]
        }
        if uri.hasPrefix("aegisdocs://blueprint/") {
            let idStr = String(uri.dropFirst("aegisdocs://blueprint/".count))
            let res = executeTool(name: "get_blueprint", args: ["blueprintId": idStr])
            let text = ((res["content"] as? [[String: Any]])?.first?["text"] as? String) ?? ""
            return ["uri": uri, "mimeType": "text/markdown", "text": text]
        }
        if uri.hasPrefix("aegisdocs://doc/") {
            let idStr = String(uri.dropFirst("aegisdocs://doc/".count))
            let res = executeTool(name: "get_doc", args: ["id": idStr])
            let text = ((res["content"] as? [[String: Any]])?.first?["text"] as? String) ?? ""
            return ["uri": uri, "mimeType": "text/markdown", "text": text]
        }
        return nil
    }

    // MARK: - MCP Prompts (Built-In Agent Playbooks)

    private func listPrompts() -> [[String: Any]] {
        [
            [
                "name": "build_feature",
                "description": "Pull full GraphRAG build context & Blueprint from AegisDocs before implementing a feature",
                "arguments": [
                    ["name": "topic", "description": "Feature or domain topic (e.g. Auth API, Checkout)", "required": true]
                ]
            ],
            [
                "name": "cross_mcp_handoff",
                "description": "Publish findings from another MCP (aegisceptor, aegisquery, aegisgate) into AegisDocs Knowledge Graph",
                "arguments": [
                    ["name": "sourceMCP", "description": "Source MCP name (e.g. aegisceptor, aegisquery, aegisgate)", "required": true],
                    ["name": "cluster", "description": "Target cluster/topic name", "required": true]
                ]
            ],
            [
                "name": "graph_cleanup",
                "description": "Audit orphan notes, suggest semantic links, and connect the AegisDocs Knowledge Graph",
                "arguments": [[String: Any]]()
            ]
        ]
    }

    private func getPrompt(name: String, args: [String: Any]) -> [String: Any]? {
        switch name {
        case "build_feature":
            let topic = (args["topic"] as? String) ?? "the requested feature"
            let text = """
            Before writing code for "\(topic)", use the `aegisdocs` MCP as our source of truth:
            1. Call `get_build_context(topic: "\(topic)")` to pull core docs, 1-hop graph dependencies, code snippets, and cross-MCP findings.
            2. Call `list_blueprints` and if a matching Blueprint exists, call `get_blueprint` to inspect the checklist and architecture decisions.
            3. Respect any `[OUTDATED / SUPERSEDED]` warnings — follow the newer superseding document instead.
            4. After implementing, call `record_session_learning` to save any new lessons, gotchas, or architecture updates back into AegisDocs.
            """
            return [
                "description": "Build feature using AegisDocs GraphRAG context",
                "messages": [["role": "user", "content": ["type": "text", "text": text]]]
            ]
        case "cross_mcp_handoff":
            let source = (args["sourceMCP"] as? String) ?? "aegisceptor"
            let cluster = (args["cluster"] as? String) ?? "Architecture"
            let text = """
            Synthesize the key findings discovered with `\(source)` and publish them into `aegisdocs` so future sessions and other MCPs can learn from them:
            1. Call `search_knowledge` first to find related existing docs in the "\(cluster)" cluster.
            2. Call `publish_finding(sourceMCP: "\(source)", clusterName: "\(cluster)", ...)` with clear Markdown notes, reusable code/SQL/OpenAPI excerpts, and `linkTo` existing docs.
            3. If this finding replaces an older outdated doc, include that doc in `supersedes` so AegisDocs flags it as Needs Update.
            """
            return [
                "description": "Cross-MCP knowledge handoff into AegisDocs",
                "messages": [["role": "user", "content": ["type": "text", "text": text]]]
            ]
        case "graph_cleanup":
            let text = """
            Audit and enrich the AegisDocs Knowledge Graph:
            1. Call `find_orphans_and_suggest_links` to discover unlinked notes and high-confidence semantic/tag matches.
            2. Call `link_docs` for genuinely related pairs with accurate relation types (`depends_on`, `implements`, `references`, `learned_from`, `related_to`).
            3. Call `get_clusters` and summarize the resulting knowledge clusters.
            """
            return [
                "description": "Clean up and connect orphan notes in AegisDocs",
                "messages": [["role": "user", "content": ["type": "text", "text": text]]]
            ]
        default:
            return nil
        }
    }

    // MARK: - Tool Definitions (15 Tools)

    private func toolDefinitions() -> [[String: Any]] {
        [
            [
                "name": "search_knowledge",
                "description": "Unified ranked full-text search across ALL AegisDocs knowledge: saved documentation URLs, code snippets, cheat sheets, step-by-step learning path lessons, and linked local project Markdown/OpenAPI files. Best first tool when answering coding questions.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "query": ["type": "string", "description": "Search query (e.g. 'URLSession async', 'StateFlow', 'Compose', 'openapi auth')"],
                        "category": ["type": "string", "description": "Optional category filter (e.g. Swift, Android, Kotlin)"],
                        "limit": ["type": "integer", "description": "Max results (default 10)"]
                    ],
                    "required": ["query"]
                ]
            ],
            [
                "name": "get_doc",
                "description": "Retrieve the complete content of a documentation item, code snippet, or cheat sheet (including full code, Markdown notes, tags, and URL) by id or title.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "id": ["type": "string", "description": "UUID of the doc item"],
                        "title": ["type": "string", "description": "Partial or full title match"]
                    ]
                ]
            ],
            [
                "name": "fetch_doc_page",
                "description": "Fetch and extract clean readable text and code from a documentation page. Checks AegisDocs offline .webarchive cache first if docId is provided, or fetches live from the URL.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "docId": ["type": "string", "description": "Optional UUID of a saved AegisDocs URL item"],
                        "url": ["type": "string", "description": "Optional direct documentation URL to fetch"],
                        "maxChars": ["type": "integer", "description": "Maximum characters to return (default 12000)"]
                    ]
                ]
            ],
            [
                "name": "list_local_folders",
                "description": "List all local project documentation folders (Markdown, OpenAPI, YAML, JSON) linked in AegisDocs.",
                "inputSchema": ["type": "object", "properties": [String: Any]()]
            ],
            [
                "name": "search_local_docs",
                "description": "Search filenames and file contents across all linked local project documentation folders.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "query": ["type": "string", "description": "Keyword to search in local Markdown/OpenAPI/YAML/JSON files"]
                    ],
                    "required": ["query"]
                ]
            ],
            [
                "name": "read_local_doc",
                "description": "Read the full contents of a file inside one of the linked local documentation folders.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "path": ["type": "string", "description": "Full path or relative path from search_local_docs"],
                        "maxChars": ["type": "integer", "description": "Maximum characters to return (default 16000)"]
                    ],
                    "required": ["path"]
                ]
            ],
            [
                "name": "get_needs_review",
                "description": "Return all lessons across all AegisDocs learning paths that the learner flagged as 'Needs Review', including their personal notes, so you can re-explain confusing concepts simply.",
                "inputSchema": ["type": "object", "properties": [String: Any]()]
            ],
            [
                "name": "create_learning_path",
                "description": "Create a new step-by-step tutorial / learning path folder in AegisDocs with markdown notes, runnable code examples, practice exercises, self-check quizzes, tags, and reference URLs.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "title": ["type": "string", "description": "Course / folder title, e.g. 'Swift from Basics to Production'"],
                        "subtitle": ["type": "string", "description": "Short course description"],
                        "category": ["type": "string", "description": "Category: Swift, SwiftUI, iOS SDK, Android, Kotlin, Flutter, Python, Web & TS, Go, Rust, Java, C / C++, SQL & DB, DevOps & CLI, Other"],
                        "level": ["type": "string", "description": "Beginner, Intermediate, or Advanced"],
                        "tags": ["type": "array", "items": ["type": "string"]],
                        "lessons": [
                            "type": "array",
                            "description": "Ordered step-by-step lessons",
                            "items": [
                                "type": "object",
                                "properties": [
                                    "title": ["type": "string"],
                                    "summary": ["type": "string"],
                                    "contentMarkdown": ["type": "string"],
                                    "codeExample": ["type": "string"],
                                    "language": ["type": "string"],
                                    "exercisePrompt": ["type": "string"],
                                    "referenceURLs": ["type": "array", "items": ["type": "string"]],
                                    "tags": ["type": "array", "items": ["type": "string"]],
                                    "quiz": [
                                        "type": "array",
                                        "description": "Optional self-check multiple-choice quiz questions",
                                        "items": [
                                            "type": "object",
                                            "properties": [
                                                "question": ["type": "string"],
                                                "options": ["type": "array", "items": ["type": "string"]],
                                                "correctIndex": ["type": "integer"],
                                                "explanation": ["type": "string"]
                                            ],
                                            "required": ["question", "options", "correctIndex"]
                                        ]
                                    ]
                                ],
                                "required": ["title", "contentMarkdown"]
                            ]
                        ]
                    ],
                    "required": ["title", "lessons"]
                ]
            ],
            [
                "name": "add_lesson",
                "description": "Append a new step/lesson to an existing AegisDocs learning path.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "pathId": ["type": "string"],
                        "title": ["type": "string"],
                        "summary": ["type": "string"],
                        "contentMarkdown": ["type": "string"],
                        "codeExample": ["type": "string"],
                        "language": ["type": "string"],
                        "exercisePrompt": ["type": "string"],
                        "referenceURLs": ["type": "array", "items": ["type": "string"]]
                    ],
                    "required": ["pathId", "title", "contentMarkdown"]
                ]
            ],
            [
                "name": "list_learning_paths",
                "description": "List all step-by-step learning paths in AegisDocs with lesson counts and completion progress.",
                "inputSchema": ["type": "object", "properties": [String: Any]()]
            ],
            [
                "name": "get_learning_path",
                "description": "Get full details and all lessons of a learning path by ID or title.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "pathId": ["type": "string"],
                        "title": ["type": "string"]
                    ]
                ]
            ],
            [
                "name": "mark_lesson_completed",
                "description": "Mark a specific lesson step as completed or incomplete.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "pathId": ["type": "string"],
                        "lessonOrder": ["type": "integer"],
                        "completed": ["type": "boolean"]
                    ],
                    "required": ["pathId", "lessonOrder", "completed"]
                ]
            ],
            [
                "name": "delete_learning_path",
                "description": "Delete a learning path folder by pathId.",
                "inputSchema": [
                    "type": "object",
                    "properties": ["pathId": ["type": "string"]],
                    "required": ["pathId"]
                ]
            ],
            [
                "name": "list_docs",
                "description": "List or search saved documentation URLs, code snippets, and cheat sheets in AegisDocs.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "query": ["type": "string"],
                        "category": ["type": "string"]
                    ]
                ]
            ],
            [
                "name": "add_doc_item",
                "description": "Add a documentation URL bookmark, code snippet, or cheat sheet to AegisDocs.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "title": ["type": "string"],
                        "subtitle": ["type": "string"],
                        "kind": ["type": "string", "enum": ["note", "url", "snippet", "cheatSheet"]],
                        "category": ["type": "string"],
                        "urlString": ["type": "string"],
                        "code": ["type": "string"],
                        "language": ["type": "string"],
                        "notesMarkdown": ["type": "string"],
                        "tags": ["type": "array", "items": ["type": "string"]],
                        "folderName": ["type": "string", "description": "Optional folder/group name to organize this doc"]
                    ],
                    "required": ["title", "kind", "category"]
                ]
            ],
            [
                "name": "update_doc",
                "description": "Update an existing doc, Markdown note, or snippet by ID or title. Automatically saves a Version History snapshot tagged 'MCP' before modifying so the user can restore anytime.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "doc": ["type": "string", "description": "Doc UUID, 'doc:<uuid>', or exact/partial title"],
                        "title": ["type": "string"],
                        "subtitle": ["type": "string"],
                        "notesMarkdown": ["type": "string"],
                        "code": ["type": "string"],
                        "language": ["type": "string"],
                        "category": ["type": "string"],
                        "folderName": ["type": "string"],
                        "docStatus": ["type": "string", "enum": ["Draft", "Active", "In Review", "Done"]],
                        "tags": ["type": "array", "items": ["type": "string"]]
                    ],
                    "required": ["doc"]
                ]
            ],
            [
                "name": "append_to_doc",
                "description": "Append Markdown text, a new section, or a lesson learned to an existing doc/note without overwriting existing content. Automatically records a Version History snapshot.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "doc": ["type": "string", "description": "Doc UUID, 'doc:<uuid>', or title"],
                        "heading": ["type": "string", "description": "Optional Markdown heading for the appended section"],
                        "contentMarkdown": ["type": "string", "description": "Markdown content to append (may include [[WikiLinks]] and #tags)"]
                    ],
                    "required": ["doc", "contentMarkdown"]
                ]
            ],
            [
                "name": "list_folders",
                "description": "List all custom folders/groups in AegisDocs along with document counts.",
                "inputSchema": ["type": "object", "properties": [String: Any]()]
            ],
            [
                "name": "delete_doc_item",
                "description": "Delete a documentation item from AegisDocs by id.",
                "inputSchema": [
                    "type": "object",
                    "properties": ["id": ["type": "string"]],
                    "required": ["id"]
                ]
            ],
            [
                "name": "link_docs",
                "description": "Create a typed Knowledge Graph link between any two docs, learning paths, or local files (by node ID like 'doc:<uuid>', 'path:<uuid>', 'local:<path>', raw UUID, or title). Enables docs to cross-learn and form clusters.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "source": ["type": "string", "description": "Source node ID, UUID, or document title"],
                        "target": ["type": "string", "description": "Target node ID, UUID, or document title"],
                        "relation": ["type": "string", "enum": ["references", "depends_on", "implements", "learned_from", "part_of", "related_to", "supersedes", "mcp_finding"]],
                        "note": ["type": "string", "description": "Why these two docs are connected"],
                        "sourceMCP": ["type": "string", "description": "Optional MCP server name creating this link (e.g. aegisceptor, aegisquery, aegisgate)"]
                    ],
                    "required": ["source", "target"]
                ]
            ],
            [
                "name": "unlink_docs",
                "description": "Remove a link from the Knowledge Graph by linkId or by source and target.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "linkId": ["type": "string"],
                        "source": ["type": "string"],
                        "target": ["type": "string"]
                    ]
                ]
            ],
            [
                "name": "get_graph_neighbors",
                "description": "GraphRAG retrieval: get 1-2 hop neighbors, backlinks, outgoing links, and summaries around a document or learning path.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "node": ["type": "string", "description": "Node ID, UUID, or document title"],
                        "depth": ["type": "integer", "description": "Traversal depth 1-3 (default 1)"]
                    ],
                    "required": ["node"]
                ]
            ],
            [
                "name": "get_clusters",
                "description": "List all Knowledge Graph clusters (grouped by link communities, tags, and categories) along with hub documents and member counts.",
                "inputSchema": ["type": "object", "properties": [String: Any]()]
            ],
            [
                "name": "get_build_context",
                "description": "Support-docs blueprint builder: given a topic, cluster name, or document title, retrieves a structured build context combining the core docs, 1-hop linked dependencies, code snippets, lessons, and cross-MCP findings.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "topic": ["type": "string", "description": "Feature topic, cluster name, tag, or seed doc title"],
                        "maxDocs": ["type": "integer", "description": "Max docs to include (default 8)"]
                    ],
                    "required": ["topic"]
                ]
            ],
            [
                "name": "publish_finding",
                "description": "Cross-MCP communication bus: publish a discovery, architecture note, API contract, or bug lesson from another MCP (e.g. aegisceptor, aegisquery, aegisgate) into AegisDocs as a reusable support doc and auto-link it to related docs/clusters.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "sourceMCP": ["type": "string", "description": "Name of the source MCP or agent (e.g. aegisceptor, aegisquery, aegisgate, antigravity)"],
                        "title": ["type": "string", "description": "Clear title for this support doc / finding"],
                        "clusterName": ["type": "string", "description": "Cluster / domain topic (e.g. Auth API, Checkout DB, SwiftUI Architecture)"],
                        "summary": ["type": "string", "description": "Short summary of the finding"],
                        "notesMarkdown": ["type": "string", "description": "Full Markdown documentation (may include [[WikiLinks]])"],
                        "code": ["type": "string", "description": "Optional code snippet, SQL, or OpenAPI excerpt"],
                        "language": ["type": "string", "description": "Code language (default markdown)"],
                        "category": ["type": "string", "description": "Doc category (e.g. Swift, Web & TS, SQL & DB, DevOps & CLI, Other)"],
                        "tags": ["type": "array", "items": ["type": "string"]],
                        "folderName": ["type": "string", "description": "Optional folder/group name"],
                        "linkTo": ["type": "array", "items": ["type": "string"], "description": "Optional list of existing doc titles or node IDs to link to"],
                        "supersedes": ["type": "array", "items": ["type": "string"], "description": "Optional list of older doc titles or node IDs that this finding replaces/marks as Needs Update"]
                    ],
                    "required": ["sourceMCP", "title", "clusterName", "summary"]
                ]
            ],
            [
                "name": "find_orphans_and_suggest_links",
                "description": "Find isolated (orphan) documents with zero explicit links and suggest high-confidence connections based on shared tags and mentions.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "limit": ["type": "integer", "description": "Max orphan/suggestion entries to return (default 12)"]
                    ]
                ]
            ],
            [
                "name": "create_blueprint",
                "description": "Create a Project Blueprint (Build Mode support-docs bundle) combining a goal, architecture checklist, notes, and linked support docs/notes/courses.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "title": ["type": "string"],
                        "goal": ["type": "string"],
                        "status": ["type": "string", "enum": ["Planning", "Building", "Shipped"]],
                        "linkedDocs": ["type": "array", "items": ["type": "string"], "description": "List of doc titles or node IDs to attach"],
                        "tasks": ["type": "array", "items": ["type": "string"], "description": "Build checklist items"],
                        "notesMarkdown": ["type": "string"],
                        "tags": ["type": "array", "items": ["type": "string"]]
                    ],
                    "required": ["title"]
                ]
            ],
            [
                "name": "list_blueprints",
                "description": "List all Project Blueprints in AegisDocs with status, linked support-doc counts, and checklist progress.",
                "inputSchema": ["type": "object", "properties": [String: Any]()]
            ],
            [
                "name": "get_blueprint",
                "description": "Retrieve a full Project Blueprint including its goal, build checklist, architecture decisions, and full contents of all linked support docs.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "blueprintId": ["type": "string"],
                        "title": ["type": "string"]
                    ]
                ]
            ],
            [
                "name": "record_session_learning",
                "description": "Compounding session memory: save a structured problem/root-cause/solution learning from a coding or debugging session as a Markdown note, organize it into a folder, link it to related docs in the Knowledge Graph, and optionally attach it to a Project Blueprint.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "title": ["type": "string", "description": "Concise title of what was learned or solved"],
                        "problem": ["type": "string", "description": "What issue or requirement was encountered"],
                        "rootCause": ["type": "string", "description": "Why it happened (optional)"],
                        "solution": ["type": "string", "description": "How it was solved or implemented"],
                        "code": ["type": "string", "description": "Optional key code snippet"],
                        "language": ["type": "string", "description": "Code language (e.g. swift, typescript, sql)"],
                        "folderName": ["type": "string", "description": "Folder/group name (e.g. Backend, Auth, iOS)"],
                        "tags": ["type": "array", "items": ["type": "string"]],
                        "linkTo": ["type": "array", "items": ["type": "string"], "description": "Doc titles or node IDs to link with 'learned_from'"],
                        "blueprint": ["type": "string", "description": "Optional Blueprint ID or title to attach this learning to"]
                    ],
                    "required": ["title", "problem", "solution"]
                ]
            ],
            [
                "name": "upsert_canvas_diagram",
                "description": "Create or update a visual Spatial Architecture Canvas board in AegisDocs with cards, directional arrows, and optional Guided Story walkthrough steps.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "title": ["type": "string", "description": "Canvas board title (updates existing board with same title or creates a new one)"],
                        "nodes": [
                            "type": "array",
                            "description": "Diagram cards/components to place on the canvas",
                            "items": [
                                "type": "object",
                                "properties": [
                                    "title": ["type": "string"],
                                    "body": ["type": "string"],
                                    "colorIndex": ["type": "integer"],
                                    "linkedDoc": ["type": "string", "description": "Optional doc title or nodeID to link"]
                                ],
                                "required": ["title"]
                            ]
                        ],
                        "edges": [
                            "type": "array",
                            "description": "Directional connections between node titles",
                            "items": [
                                "type": "object",
                                "properties": [
                                    "from": ["type": "string"],
                                    "to": ["type": "string"],
                                    "label": ["type": "string"]
                                ],
                                "required": ["from", "to"]
                            ]
                        ],
                        "storySteps": [
                            "type": "array",
                            "description": "Optional guided walkthrough steps referencing node titles",
                            "items": [
                                "type": "object",
                                "properties": [
                                    "nodeTitle": ["type": "string"],
                                    "caption": ["type": "string"]
                                ],
                                "required": ["nodeTitle"]
                            ]
                        ]
                    ],
                    "required": ["title", "nodes"]
                ]
            ],
            [
                "name": "highlight_pr_impact",
                "description": "Archify-style PR / Diff Impact Walkthrough: given changed files or module names, finds all impacted docs and downstream dependents in the Knowledge Graph, creates a PR Impact Canvas board + summary note, and returns the blast-radius report.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "prTitle": ["type": "string", "description": "PR or branch title (e.g. 'PR #42: Refactor Auth Middleware')"],
                        "changedTerms": [
                            "type": "array",
                            "items": ["type": "string"],
                            "description": "Changed file names, module names, or doc keywords"
                        ],
                        "summary": ["type": "string", "description": "Short description of what changed"]
                    ],
                    "required": ["prTitle", "changedTerms"]
                ]
            ],
            [
                "name": "generate_explainer_page",
                "description": "Archify-style One-Page Explainer Generator: creates a Conclusion-First Blueprint in AegisDocs AND writes a standalone interactive HTML Explainer file (with 4 visual styles, Light/Dark toggle, synced walkthrough steps, and Print-to-PDF) to ~/Downloads or a custom outputPath.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "title": ["type": "string"],
                        "conclusion": ["type": "string", "description": "Top-level conclusion or answer shown first"],
                        "steps": ["type": "array", "items": ["type": "string"], "description": "Ordered walkthrough steps"],
                        "mermaidDiagram": ["type": "string", "description": "Optional Mermaid diagram source"],
                        "notesMarkdown": ["type": "string", "description": "Detailed technical explanation in Markdown"],
                        "outputPath": ["type": "string", "description": "Optional absolute path for the exported .html file (defaults to ~/Downloads/<slug>-explainer.html)"]
                    ],
                    "required": ["title", "conclusion"]
                ]
            ],
            [
                "name": "get_library_health",
                "description": "Living Library Health Radar: returns the Source-of-Truth health score (0-100), unconnected orphan docs, superseded/outdated docs, and unlinked mentions across the library.",
                "inputSchema": ["type": "object", "properties": [:]]
            ],
            [
                "name": "synthesize_cluster",
                "description": "Cross-Doc Synthesis: merges knowledge from all docs in a folder or tag into a single Master Source-of-Truth Markdown note with [[WikiLinks]], Mermaid map, and 'learned_from' graph edges.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "clusterName": ["type": "string", "description": "Folder name or tag to synthesize"]
                    ],
                    "required": ["clusterName"]
                ]
            ],
            [
                "name": "broadcast_mcp_message",
                "description": "Shared MCP Blackboard: broadcast a finding, breaking change, or cross-agent message into AegisDocs so all other MCP servers and coding agents see it, optionally linking to related docs or attaching to an active Blueprint.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "sourceMCP": ["type": "string", "description": "Sender MCP or agent name (e.g. aegisceptor, aegisquery, cursor)"],
                        "title": ["type": "string"],
                        "summary": ["type": "string"],
                        "tags": ["type": "array", "items": ["type": "string"]],
                        "relatedDocs": ["type": "array", "items": ["type": "string"]]
                    ],
                    "required": ["sourceMCP", "title", "summary"]
                ]
            ],
            [
                "name": "list_flashcards",
                "description": "Active Recall: extracts Q:/A: and #learn flashcards from AegisDocs notes for spaced-repetition review or AI-assisted quizzing.",
                "inputSchema": ["type": "object", "properties": [:]]
            ],
            [
                "name": "get_sync_status",
                "description": "Returns AegisDocs Live Sync status: active cloud storage path (iCloud Drive, Google Drive, Custom Cloud, or Local), count of Online Docs, Code Snippets, and linked Local Folders.",
                "inputSchema": ["type": "object", "properties": [:]]
            ],
            [
                "name": "create_task",
                "description": "Create a task in AegisDocs Planner linked to relevant Library docs (syncable to Apple Calendar).",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "title": ["type": "string"],
                        "notes": ["type": "string"],
                        "priority": ["type": "string", "enum": ["Low", "Medium", "High"]],
                        "linkedDocTitles": ["type": "array", "items": ["type": "string"]]
                    ],
                    "required": ["title"]
                ]
            ],
            [
                "name": "list_tasks",
                "description": "List open and completed tasks + upcoming meetings in AegisDocs Planner.",
                "inputSchema": ["type": "object", "properties": [:]]
            ],
            [
                "name": "create_meeting",
                "description": "Schedule a meeting in AegisDocs Planner linked to reference docs (syncable to Apple Calendar).",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "title": ["type": "string"],
                        "agenda": ["type": "string"],
                        "locationOrLink": ["type": "string"],
                        "inHoursFromNow": ["type": "number", "description": "Optional hours from now for meeting start (default 1)"],
                        "linkedDocTitles": ["type": "array", "items": ["type": "string"]]
                    ],
                    "required": ["title"]
                ]
            ],
            [
                "name": "semantic_search",
                "description": "RAG retrieval over the AegisDocs Knowledge OS index: docs, notes, snippets and linked repo Markdown split into heading-level chunks. Returns the most relevant passages with their source titles so you can cite them. Use this to ground answers about the user's projects, code and decisions.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "query": ["type": "string", "description": "Natural-language question or keywords"],
                        "limit": ["type": "integer", "description": "Max passages (default 6, max 20)"]
                    ],
                    "required": ["query"]
                ]
            ],
            [
                "name": "get_heal_queue",
                "description": "List pending self-healing issues in the knowledge base: code drift (docs older than the code), broken links, duplicates, unlinked mentions and stale docs. Check it before relying on a doc, and help fix drift.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "kind": ["type": "string", "description": "Optional filter: brokenLink, unlinkedMention, learnedLink, duplicate, drift, stale, external"],
                        "limit": ["type": "integer", "description": "Max items (default 30)"]
                    ]
                ]
            ],
            [
                "name": "report_outdated",
                "description": "Report that a doc is outdated or wrong (for example after you changed the code it describes). Adds an item to the Heal Queue for the user to review. Include suggested_markdown with the full corrected doc when you can.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "doc": ["type": "string", "description": "Doc title or UUID"],
                        "reason": ["type": "string", "description": "What is wrong and why"],
                        "suggested_markdown": ["type": "string", "description": "Optional full corrected Markdown for the doc"]
                    ],
                    "required": ["doc", "reason"]
                ]
            ],
            [
                "name": "create_work_item",
                "description": "Capture an idea, PRD, bug or task in AegisDocs from the IDE. Include acceptance criteria when known so the work is testable.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "type": ["type": "string", "enum": ["idea", "prd", "bug", "task"]],
                        "title": ["type": "string"],
                        "body": ["type": "string", "description": "Markdown description, repro steps for bugs, context for PRDs"],
                        "acceptance_criteria": ["type": "array", "items": ["type": "string"]],
                        "priority": ["type": "string", "enum": ["P0", "P1", "P2", "P3"]],
                        "repo": ["type": "string", "description": "Repository name, e.g. aegis-docs"],
                        "module": ["type": "string"],
                        "status": ["type": "string", "enum": ["inbox", "specd", "ready"], "description": "Default inbox"]
                    ],
                    "required": ["type", "title"]
                ]
            ],
            [
                "name": "list_work_items",
                "description": "List AegisDocs work items (ideas, PRDs, bugs, tasks), optionally filtered by status, type or repo.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "status": ["type": "string", "enum": ["inbox", "specd", "ready", "running", "review", "done"]],
                        "type": ["type": "string", "enum": ["idea", "prd", "bug", "task"]],
                        "repo": ["type": "string"]
                    ]
                ]
            ],
            [
                "name": "next_task",
                "description": "Claim the most urgent Ready task or bug (optionally for one repo). Marks it Running and returns its spec. Then call get_task_context.",
                "inputSchema": [
                    "type": "object",
                    "properties": ["repo": ["type": "string"], "agent": ["type": "string", "description": "Your name, e.g. claude-code"]]
                ]
            ],
            [
                "name": "get_task_context",
                "description": "Everything needed to implement a work item: spec, acceptance criteria, relevant project knowledge passages, lessons learned and warnings about outdated docs.",
                "inputSchema": [
                    "type": "object",
                    "properties": ["id": ["type": "string", "description": "Work item id or title"]],
                    "required": ["id"]
                ]
            ],
            [
                "name": "report_progress",
                "description": "Report progress on a work item: message, optional new status (running, review, done), whether tests passed, and an optional lesson learned that is saved to the knowledge base for future work.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "id": ["type": "string"],
                        "message": ["type": "string"],
                        "status": ["type": "string", "enum": ["running", "review", "done", "ready"]],
                        "tests_passed": ["type": "boolean"],
                        "lesson": ["type": "string", "description": "Non-obvious learning worth remembering for this repo"]
                    ],
                    "required": ["id", "message"]
                ]
            ]
        ]
    }

    // MARK: - Tool Execution

    private func executeTool(name: String, args: [String: Any]) -> [String: Any] {
        switch name {
        case "search_knowledge":
            guard let query = args["query"] as? String, !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return toolTextResult("Error: 'query' is required.", isError: true)
            }
            let tokens = query.lowercased().split(whereSeparator: { $0.isWhitespace }).map(String.init)
            let catFilter = (args["category"] as? String ?? "").lowercased()
            let limit = args["limit"] as? Int ?? 10

            struct Hit { let score: Int; let text: String }
            var hits: [Hit] = []

            // 1. Search Docs / Snippets / Cheat Sheets
            for doc in storage.loadDocs() {
                if !catFilter.isEmpty && !doc.category.lowercased().contains(catFilter) { continue }
                let hayTitle = (doc.title + " " + doc.subtitle + " " + doc.tags.joined(separator: " ")).lowercased()
                let hayBody = (doc.code + "\n" + doc.notesMarkdown + "\n" + (doc.urlString ?? "")).lowercased()
                var score = 0
                for t in tokens {
                    if hayTitle.contains(t) { score += 10 }
                    if hayBody.contains(t) { score += 4 }
                }
                if score > 0 {
                    var block = "[DOC:\(doc.kind)] \(doc.title) (id: \(doc.id.uuidString), category: \(doc.category))"
                    if let url = doc.urlString, !url.isEmpty { block += "\nURL: \(url)\(doc.hasOfflineArchive ? " [Offline Cached]" : "")" }
                    if !doc.code.isEmpty {
                        block += "\n```\(doc.language)\n\(String(doc.code.prefix(500)))\n```"
                    }
                    if !doc.notesMarkdown.isEmpty {
                        block += "\nNotes: \(String(doc.notesMarkdown.prefix(240)))"
                    }
                    hits.append(Hit(score: score, text: block))
                }
            }

            // 2. Search Learning Path Lessons
            for path in storage.loadPaths() {
                if !catFilter.isEmpty && !path.category.lowercased().contains(catFilter) { continue }
                for lesson in path.lessons {
                    let hayTitle = (path.title + " " + lesson.title + " " + lesson.summary).lowercased()
                    let hayBody = (lesson.contentMarkdown + "\n" + lesson.codeExample).lowercased()
                    var score = 0
                    for t in tokens {
                        if hayTitle.contains(t) { score += 9 }
                        if hayBody.contains(t) { score += 4 }
                    }
                    if score > 0 {
                        var block = "[COURSE] \(path.title) → Step \(lesson.order): \(lesson.title) (pathId: \(path.id.uuidString))"
                        if !lesson.codeExample.isEmpty {
                            block += "\n```\(lesson.language)\n\(String(lesson.codeExample.prefix(400)))\n```"
                        } else {
                            block += "\n\(String(lesson.contentMarkdown.prefix(260)))"
                        }
                        hits.append(Hit(score: score, text: block))
                    }
                }
            }

            // 3. Search Local Project Folders
            for entry in storage.enumerateLocalFiles() {
                let nameMatch = tokens.reduce(0) { $0 + (entry.relativePath.lowercased().contains($1) ? 8 : 0) }
                let content = (try? String(contentsOfFile: entry.fullPath, encoding: .utf8)) ?? ""
                let lowerContent = content.lowercased()
                let bodyMatch = tokens.reduce(0) { $0 + (lowerContent.contains($1) ? 4 : 0) }
                let score = nameMatch + bodyMatch
                if score > 0 {
                    let excerpt = extractExcerpt(from: content, token: tokens.first ?? "", radius: 180)
                    let block = "[LOCAL FILE] \(entry.folder.name)/\(entry.relativePath)\nPath: \(entry.fullPath)\nExcerpt: \(excerpt)"
                    hits.append(Hit(score: score, text: block))
                }
            }

            let top = hits.sorted { $0.score > $1.score }.prefix(limit)
            if top.isEmpty {
                return toolTextResult("No matches found in AegisDocs knowledge base for '\(query)'.")
            }
            return toolTextResult(top.map(\.text).joined(separator: "\n\n---\n\n"))

        case "get_doc":
            let docs = storage.loadDocs()
            let found: MCPDocItem?
            if let idStr = args["id"] as? String, let uuid = UUID(uuidString: idStr) {
                found = docs.first { $0.id == uuid }
            } else if let title = args["title"] as? String {
                found = docs.first { $0.title.localizedCaseInsensitiveContains(title) }
            } else {
                found = nil
            }
            guard let doc = found else {
                return toolTextResult("Documentation item not found.", isError: true)
            }
            var out = "# \(doc.title)\nID: \(doc.id.uuidString)\nKind: \(doc.kind) | Category: \(doc.category) | Language: \(doc.language)\n"
            if !doc.subtitle.isEmpty { out += "Subtitle: \(doc.subtitle)\n" }
            if let url = doc.urlString, !url.isEmpty { out += "URL: \(url)\nOffline Cached: \(doc.hasOfflineArchive)\n" }
            if !doc.tags.isEmpty { out += "Tags: \(doc.tags.joined(separator: ", "))\n" }
            if !doc.code.isEmpty { out += "\n## Code\n```\(doc.language)\n\(doc.code)\n```\n" }
            if !doc.notesMarkdown.isEmpty { out += "\n## Notes\n\(doc.notesMarkdown)\n" }
            return toolTextResult(out)

        case "fetch_doc_page":
            let maxChars = args["maxChars"] as? Int ?? 12000
            var targetURLString = args["url"] as? String
            var docID: UUID?

            if let idStr = args["docId"] as? String, let uuid = UUID(uuidString: idStr) {
                docID = uuid
                if let offlineHTML = storage.offlineArchiveHTML(for: uuid) {
                    let clean = HTMLCleaner.extractReadableText(from: offlineHTML, maxChars: maxChars)
                    return toolTextResult("[Source: AegisDocs Offline WebArchive]\n\n\(clean)")
                }
                if targetURLString == nil {
                    targetURLString = storage.loadDocs().first { $0.id == uuid }?.urlString
                }
            }

            guard let rawURL = targetURLString?.trimmingCharacters(in: .whitespacesAndNewlines),
                  let url = URL(string: rawURL) ?? URL(string: "https://\(rawURL)") else {
                return toolTextResult("Error: provide a valid 'docId' or 'url'.", isError: true)
            }

            switch HTMLCleaner.fetchURLSync(url) {
            case .success(let html):
                let clean = HTMLCleaner.extractReadableText(from: html, maxChars: maxChars)
                let label = docID != nil ? "[Source: Live URL for docId \(docID!.uuidString): \(url.absoluteString)]" : "[Source: Live URL \(url.absoluteString)]"
                return toolTextResult("\(label)\n\n\(clean)")
            case .failure(let err):
                return toolTextResult("Failed to fetch \(url.absoluteString): \(err.localizedDescription)", isError: true)
            }

        case "list_local_folders":
            let folders = storage.loadLocalFolders()
            if folders.isEmpty {
                return toolTextResult("No local documentation folders linked yet. Link one via Manage Docs → Link Local Folder in AegisDocs.")
            }
            let lines = folders.map { "- \($0.name): \($0.path)" }
            return toolTextResult(lines.joined(separator: "\n"))

        case "search_local_docs":
            guard let query = args["query"] as? String, !query.isEmpty else {
                return toolTextResult("Error: 'query' is required.", isError: true)
            }
            let q = query.lowercased()
            var matches: [String] = []
            for entry in storage.enumerateLocalFiles() {
                let content = (try? String(contentsOfFile: entry.fullPath, encoding: .utf8)) ?? ""
                if entry.relativePath.lowercased().contains(q) || content.lowercased().contains(q) {
                    let excerpt = extractExcerpt(from: content, token: q, radius: 160)
                    matches.append("- \(entry.folder.name)/\(entry.relativePath)\n  Path: \(entry.fullPath)\n  Excerpt: \(excerpt)")
                }
                if matches.count >= 20 { break }
            }
            if matches.isEmpty {
                return toolTextResult("No matching local files found for '\(query)'.")
            }
            return toolTextResult(matches.joined(separator: "\n\n"))

        case "read_local_doc":
            guard let requestedPath = args["path"] as? String, !requestedPath.isEmpty else {
                return toolTextResult("Error: 'path' is required.", isError: true)
            }
            let maxChars = args["maxChars"] as? Int ?? 16000
            let folders = storage.loadLocalFolders()
            let resolvedPath: String?
            if requestedPath.hasPrefix("/") {
                resolvedPath = requestedPath
            } else {
                resolvedPath = storage.enumerateLocalFiles().first {
                    $0.relativePath == requestedPath || "\($0.folder.name)/\($0.relativePath)" == requestedPath
                }?.fullPath
            }
            guard let fullPath = resolvedPath else {
                return toolTextResult("Local file not found: \(requestedPath)", isError: true)
            }
            let standardized = URL(fileURLWithPath: fullPath).standardizedFileURL.path
            let isAllowed = folders.contains { standardized.hasPrefix(URL(fileURLWithPath: $0.path).standardizedFileURL.path) }
            guard isAllowed else {
                return toolTextResult("Access denied: file is outside linked AegisDocs local folders.", isError: true)
            }
            guard let content = try? String(contentsOfFile: standardized, encoding: .utf8) else {
                return toolTextResult("Failed to read file at \(standardized).", isError: true)
            }
            if content.count > maxChars {
                return toolTextResult(String(content.prefix(maxChars)) + "\n\n...[truncated at \(maxChars) chars]")
            }
            return toolTextResult(content)

        case "get_needs_review":
            let paths = storage.loadPaths()
            var lines: [String] = []
            for p in paths {
                for l in p.lessons where (l.needsReview ?? false) {
                    var entry = "- [\(p.title) → Step \(l.order): \(l.title)] (category: \(p.category))"
                    if let notes = l.personalNotes, !notes.isEmpty {
                        entry += "\n  Learner's notes: \(notes)"
                    }
                    lines.append(entry)
                }
            }
            if lines.isEmpty {
                return toolTextResult("No lessons are currently flagged as Needs Review.")
            }
            return toolTextResult(lines.joined(separator: "\n\n"))

        case "create_learning_path":
            guard let title = args["title"] as? String, !title.isEmpty else {
                return toolTextResult("Error: 'title' is required.", isError: true)
            }
            let subtitle = args["subtitle"] as? String ?? ""
            let category = args["category"] as? String ?? "Swift"
            let level = args["level"] as? String ?? "Beginner"
            let courseTags = args["tags"] as? [String] ?? []
            let rawLessons = args["lessons"] as? [[String: Any]] ?? []

            let lessons: [MCPLesson] = rawLessons.enumerated().map { idx, dict in
                let rawQuiz = dict["quiz"] as? [[String: Any]] ?? []
                let quizItems: [MCPQuizQuestion] = rawQuiz.map { q in
                    MCPQuizQuestion(
                        id: UUID(),
                        question: q["question"] as? String ?? "",
                        options: q["options"] as? [String] ?? [],
                        correctIndex: q["correctIndex"] as? Int ?? 0,
                        explanation: q["explanation"] as? String ?? ""
                    )
                }
                return MCPLesson(
                    id: UUID(),
                    order: idx + 1,
                    title: dict["title"] as? String ?? "Step \(idx + 1)",
                    summary: dict["summary"] as? String ?? "",
                    contentMarkdown: dict["contentMarkdown"] as? String ?? "",
                    codeExample: dict["codeExample"] as? String ?? "",
                    language: dict["language"] as? String ?? category.lowercased(),
                    exercisePrompt: dict["exercisePrompt"] as? String ?? "",
                    referenceURLs: dict["referenceURLs"] as? [String] ?? [],
                    isCompleted: false,
                    needsReview: false,
                    personalNotes: "",
                    quiz: quizItems,
                    tags: dict["tags"] as? [String] ?? []
                )
            }

            let now = Date()
            let path = MCPLearningPath(
                id: UUID(),
                title: title,
                subtitle: subtitle,
                category: category,
                level: level,
                lessons: lessons,
                tags: courseTags,
                createdAt: now,
                updatedAt: now,
                lastOpenedAt: nil
            )

            var all = storage.loadPaths()
            all.insert(path, at: 0)
            do {
                try storage.savePaths(all)
                return toolTextResult("Created learning path '\(path.title)' (id: \(path.id.uuidString)) with \(lessons.count) step-by-step lessons. It will appear automatically in AegisDocs!")
            } catch {
                return toolTextResult("Failed to save learning path: \(error.localizedDescription)", isError: true)
            }

        case "add_lesson":
            guard let pathIdStr = args["pathId"] as? String,
                  let pathUUID = UUID(uuidString: pathIdStr),
                  let title = args["title"] as? String,
                  let content = args["contentMarkdown"] as? String else {
                return toolTextResult("Error: valid 'pathId', 'title', and 'contentMarkdown' are required.", isError: true)
            }
            var all = storage.loadPaths()
            guard let idx = all.firstIndex(where: { $0.id == pathUUID }) else {
                return toolTextResult("Learning path not found: \(pathIdStr)", isError: true)
            }
            let nextOrder = (all[idx].lessons.map(\.order).max() ?? 0) + 1
            let rawQuiz = args["quiz"] as? [[String: Any]] ?? []
            let quizItems: [MCPQuizQuestion] = rawQuiz.map { q in
                MCPQuizQuestion(
                    id: UUID(),
                    question: q["question"] as? String ?? "",
                    options: q["options"] as? [String] ?? [],
                    correctIndex: q["correctIndex"] as? Int ?? 0,
                    explanation: q["explanation"] as? String ?? ""
                )
            }
            let lesson = MCPLesson(
                id: UUID(),
                order: nextOrder,
                title: title,
                summary: args["summary"] as? String ?? "",
                contentMarkdown: content,
                codeExample: args["codeExample"] as? String ?? "",
                language: args["language"] as? String ?? all[idx].category.lowercased(),
                exercisePrompt: args["exercisePrompt"] as? String ?? "",
                referenceURLs: args["referenceURLs"] as? [String] ?? [],
                isCompleted: false,
                needsReview: false,
                personalNotes: "",
                quiz: quizItems,
                tags: args["tags"] as? [String] ?? []
            )
            all[idx].lessons.append(lesson)
            all[idx].updatedAt = Date()
            do {
                try storage.savePaths(all)
                return toolTextResult("Added Step \(nextOrder): '\(lesson.title)' to '\(all[idx].title)'.")
            } catch {
                return toolTextResult("Failed to save: \(error.localizedDescription)", isError: true)
            }

        case "list_learning_paths":
            let all = storage.loadPaths()
            if all.isEmpty {
                return toolTextResult("No learning paths found yet.")
            }
            let lines = all.map { p -> String in
                let done = p.lessons.filter(\.isCompleted).count
                return "- [\(p.id.uuidString)] \(p.title) (\(p.category) · \(p.level)) — \(done)/\(p.lessons.count) steps completed"
            }
            return toolTextResult(lines.joined(separator: "\n"))

        case "get_learning_path":
            let all = storage.loadPaths()
            let path: MCPLearningPath?
            if let idStr = args["pathId"] as? String, let uuid = UUID(uuidString: idStr) {
                path = all.first { $0.id == uuid }
            } else if let title = args["title"] as? String {
                path = all.first { $0.title.localizedCaseInsensitiveContains(title) }
            } else {
                path = all.first
            }
            guard let path else {
                return toolTextResult("Learning path not found.", isError: true)
            }
            var out = "# \(path.title) [\(path.id.uuidString)]\n\(path.subtitle)\nCategory: \(path.category) | Level: \(path.level)\n\n"
            for l in path.lessons.sorted(by: { $0.order < $1.order }) {
                let mark = l.isCompleted ? "[x]" : "[ ]"
                out += "## \(mark) Step \(l.order): \(l.title)\n\(l.summary)\n\n\(l.contentMarkdown)\n\n"
                if !l.codeExample.isEmpty {
                    out += "```\(l.language)\n\(l.codeExample)\n```\n\n"
                }
            }
            return toolTextResult(out)

        case "mark_lesson_completed":
            guard let pathIdStr = args["pathId"] as? String,
                  let pathUUID = UUID(uuidString: pathIdStr),
                  let order = args["lessonOrder"] as? Int,
                  let completed = args["completed"] as? Bool else {
                return toolTextResult("Error: pathId, lessonOrder, and completed are required.", isError: true)
            }
            var all = storage.loadPaths()
            guard let pIdx = all.firstIndex(where: { $0.id == pathUUID }),
                  let lIdx = all[pIdx].lessons.firstIndex(where: { $0.order == order }) else {
                return toolTextResult("Path or step not found.", isError: true)
            }
            all[pIdx].lessons[lIdx].isCompleted = completed
            all[pIdx].updatedAt = Date()
            try? storage.savePaths(all)
            return toolTextResult("Marked Step \(order) of '\(all[pIdx].title)' as \(completed ? "completed" : "incomplete").")

        case "delete_learning_path":
            guard let pathIdStr = args["pathId"] as? String,
                  let pathUUID = UUID(uuidString: pathIdStr) else {
                return toolTextResult("Error: valid pathId is required.", isError: true)
            }
            var all = storage.loadPaths()
            let before = all.count
            all.removeAll { $0.id == pathUUID }
            if all.count == before {
                return toolTextResult("Learning path not found.", isError: true)
            }
            try? storage.savePaths(all)
            return toolTextResult("Deleted learning path \(pathIdStr).")

        case "list_docs":
            let query = (args["query"] as? String ?? "").lowercased()
            let category = (args["category"] as? String ?? "").lowercased()
            let docs = storage.loadDocs().filter { item in
                let matchCat = category.isEmpty || item.category.lowercased().contains(category)
                let matchQ = query.isEmpty ||
                    item.title.lowercased().contains(query) ||
                    item.subtitle.lowercased().contains(query) ||
                    item.tags.contains { $0.lowercased().contains(query) }
                return matchCat && matchQ
            }
            if docs.isEmpty {
                return toolTextResult("No matching documentation items found.")
            }
            let lines = docs.prefix(50).map { d in
                "- [\(d.id.uuidString)] (\(d.kind) · \(d.category)) \(d.title)\(d.urlString.map { " — \($0)" } ?? "")"
            }
            return toolTextResult(lines.joined(separator: "\n"))

        case "add_doc_item":
            guard let title = args["title"] as? String,
                  let kind = args["kind"] as? String,
                  let category = args["category"] as? String else {
                return toolTextResult("Error: title, kind, and category are required.", isError: true)
            }
            let now = Date()
            let folderName = args["folderName"] as? String
            storage.ensureFolderExists(folderName)
            let item = MCPDocItem(
                id: UUID(),
                title: title,
                subtitle: args["subtitle"] as? String ?? "",
                kind: kind,
                category: category,
                urlString: args["urlString"] as? String,
                code: args["code"] as? String ?? "",
                language: args["language"] as? String ?? category.lowercased(),
                notesMarkdown: args["notesMarkdown"] as? String ?? "",
                tags: args["tags"] as? [String] ?? [],
                folderName: folderName,
                isFavorite: false,
                hasOfflineArchive: false,
                createdAt: now,
                updatedAt: now
            )
            var docs = storage.loadDocs()
            docs.insert(item, at: 0)
            do {
                try storage.saveDocs(docs)
                return toolTextResult("Added '\(item.title)' (\(item.kind), nodeID: doc:\(item.id.uuidString)) to AegisDocs.")
            } catch {
                return toolTextResult("Failed to save doc item: \(error.localizedDescription)", isError: true)
            }

        case "update_doc":
            guard let docInput = args["doc"] as? String else {
                return toolTextResult("Error: 'doc' (UUID, nodeID, or title) is required.", isError: true)
            }
            var docs = storage.loadDocs()
            let cleanID = docInput.hasPrefix("doc:") ? String(docInput.dropFirst(4)) : docInput
            let idx = docs.firstIndex(where: { $0.id.uuidString.caseInsensitiveCompare(cleanID) == .orderedSame })
                ?? docs.firstIndex(where: { $0.title.caseInsensitiveCompare(docInput) == .orderedSame })
                ?? docs.firstIndex(where: { $0.title.localizedCaseInsensitiveContains(docInput) })
            guard let targetIdx = idx else {
                return toolTextResult("Doc not found: \(docInput)", isError: true)
            }
            storage.recordVersionSnapshot(for: docs[targetIdx], source: "MCP")
            if let v = args["title"] as? String { docs[targetIdx].title = v }
            if let v = args["subtitle"] as? String { docs[targetIdx].subtitle = v }
            if let v = args["notesMarkdown"] as? String { docs[targetIdx].notesMarkdown = v }
            if let v = args["code"] as? String { docs[targetIdx].code = v }
            if let v = args["language"] as? String { docs[targetIdx].language = v }
            if let v = args["category"] as? String { docs[targetIdx].category = v }
            if let v = args["folderName"] as? String {
                docs[targetIdx].folderName = v.isEmpty ? nil : v
                storage.ensureFolderExists(v)
            }
            if let v = args["docStatus"] as? String {
                docs[targetIdx].docStatus = v.isEmpty ? nil : v
            }
            if let v = args["tags"] as? [String] { docs[targetIdx].tags = v }
            docs[targetIdx].updatedAt = Date()
            try? storage.saveDocs(docs)
            return toolTextResult("Updated '\(docs[targetIdx].title)' (doc:\(docs[targetIdx].id.uuidString)). Previous version saved to Version History.")

        case "append_to_doc":
            guard let docInput = args["doc"] as? String,
                  let content = args["contentMarkdown"] as? String else {
                return toolTextResult("Error: 'doc' and 'contentMarkdown' are required.", isError: true)
            }
            var docs = storage.loadDocs()
            let cleanID = docInput.hasPrefix("doc:") ? String(docInput.dropFirst(4)) : docInput
            let idx = docs.firstIndex(where: { $0.id.uuidString.caseInsensitiveCompare(cleanID) == .orderedSame })
                ?? docs.firstIndex(where: { $0.title.caseInsensitiveCompare(docInput) == .orderedSame })
                ?? docs.firstIndex(where: { $0.title.localizedCaseInsensitiveContains(docInput) })
            guard let targetIdx = idx else {
                return toolTextResult("Doc not found: \(docInput)", isError: true)
            }
            storage.recordVersionSnapshot(for: docs[targetIdx], source: "MCP")
            let heading = (args["heading"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            var addition = "\n\n"
            if !heading.isEmpty { addition += "## \(heading)\n" }
            addition += content
            docs[targetIdx].notesMarkdown += addition
            docs[targetIdx].updatedAt = Date()
            try? storage.saveDocs(docs)
            return toolTextResult("Appended content to '\(docs[targetIdx].title)' (doc:\(docs[targetIdx].id.uuidString)). Snapshot saved to Version History.")

        case "list_folders":
            let docs = storage.loadDocs()
            let fromDocs = docs.compactMap { $0.folderName?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            let allFolders = Array(Set(storage.loadCustomFolders() + fromDocs)).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
            if allFolders.isEmpty {
                return toolTextResult("No folders created yet. Pass `folderName` to `add_doc_item`, `update_doc`, or `record_session_learning` to organize docs into folders.")
            }
            let lines = allFolders.map { f in
                let count = docs.filter { $0.folderName?.caseInsensitiveCompare(f) == .orderedSame }.count
                return "- **\(f)** (\(count) docs)"
            }
            return toolTextResult("# Folders (\(allFolders.count))\n\n" + lines.joined(separator: "\n"))

        case "delete_doc_item":
            guard let idStr = args["id"] as? String, let uuid = UUID(uuidString: idStr) else {
                return toolTextResult("Error: valid id is required.", isError: true)
            }
            var docs = storage.loadDocs()
            let before = docs.count
            docs.removeAll { $0.id == uuid }
            if docs.count == before {
                return toolTextResult("Doc item not found.", isError: true)
            }
            try? storage.saveDocs(docs)
            return toolTextResult("Deleted doc item \(idStr).")

        case "link_docs":
            guard let srcInput = args["source"] as? String,
                  let tgtInput = args["target"] as? String else {
                return toolTextResult("Error: 'source' and 'target' are required.", isError: true)
            }
            let nodes = storage.allGraphNodes()
            guard let srcNode = storage.resolveNodeID(srcInput, nodes: nodes) else {
                return toolTextResult("Source node not found: \(srcInput)", isError: true)
            }
            guard let tgtNode = storage.resolveNodeID(tgtInput, nodes: nodes) else {
                return toolTextResult("Target node not found: \(tgtInput)", isError: true)
            }
            guard srcNode.id != tgtNode.id else {
                return toolTextResult("Error: cannot link a node to itself.", isError: true)
            }
            let relation = (args["relation"] as? String) ?? "related_to"
            let note = (args["note"] as? String) ?? ""
            let sourceMCP = args["sourceMCP"] as? String

            var graph = storage.loadGraph()
            if graph.links.contains(where: { $0.sourceID == srcNode.id && $0.targetID == tgtNode.id && $0.relation == relation }) {
                return toolTextResult("Link already exists: '\(srcNode.title)' --[\(relation)]--> '\(tgtNode.title)'.")
            }
            let newLink = MCPKnowledgeLink(
                id: UUID(),
                sourceID: srcNode.id,
                targetID: tgtNode.id,
                relation: relation,
                note: note,
                sourceMCP: sourceMCP,
                createdAt: Date()
            )
            graph.links.insert(newLink, at: 0)
            try? storage.saveGraph(graph)
            return toolTextResult("Linked '\(srcNode.title)' (\(srcNode.id)) --[\(relation)]--> '\(tgtNode.title)' (\(tgtNode.id)) [linkId: \(newLink.id.uuidString)].")

        case "unlink_docs":
            var graph = storage.loadGraph()
            let before = graph.links.count
            if let linkIdStr = args["linkId"] as? String, let uuid = UUID(uuidString: linkIdStr) {
                graph.links.removeAll { $0.id == uuid }
            } else if let srcInput = args["source"] as? String, let tgtInput = args["target"] as? String {
                let nodes = storage.allGraphNodes()
                let srcID = storage.resolveNodeID(srcInput, nodes: nodes)?.id ?? srcInput
                let tgtID = storage.resolveNodeID(tgtInput, nodes: nodes)?.id ?? tgtInput
                graph.links.removeAll { $0.sourceID == srcID && $0.targetID == tgtID }
            } else {
                return toolTextResult("Error: provide either 'linkId' or both 'source' and 'target'.", isError: true)
            }
            if graph.links.count == before {
                return toolTextResult("No matching link found.", isError: true)
            }
            try? storage.saveGraph(graph)
            return toolTextResult("Removed \(before - graph.links.count) link(s) from Knowledge Graph.")

        case "get_graph_neighbors":
            guard let nodeInput = args["node"] as? String else {
                return toolTextResult("Error: 'node' is required.", isError: true)
            }
            let depth = max(1, min(3, args["depth"] as? Int ?? 1))
            let nodes = storage.allGraphNodes()
            let nodesByID = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, $0) })
            guard let center = storage.resolveNodeID(nodeInput, nodes: nodes) else {
                return toolTextResult("Node not found: \(nodeInput)", isError: true)
            }
            let graph = storage.loadGraph()
            var visited: Set<String> = [center.id]
            var frontier: Set<String> = [center.id]
            var traversedEdges: [MCPKnowledgeLink] = []

            for _ in 0..<depth {
                var next: Set<String> = []
                for link in graph.links {
                    if frontier.contains(link.sourceID) {
                        traversedEdges.append(link)
                        if !visited.contains(link.targetID) {
                            visited.insert(link.targetID)
                            next.insert(link.targetID)
                        }
                    } else if frontier.contains(link.targetID) {
                        traversedEdges.append(link)
                        if !visited.contains(link.sourceID) {
                            visited.insert(link.sourceID)
                            next.insert(link.sourceID)
                        }
                    }
                }
                if next.isEmpty { break }
                frontier = next
            }

            var out = "# Graph Neighborhood: \(center.title)\n"
            out += "ID: \(center.id) | Kind: \(center.kind) | Category: \(center.category) | Tags: \(center.tags.joined(separator: ", "))\n\n"
            if traversedEdges.isEmpty {
                out += "No explicit links yet. Use `link_docs` or `find_orphans_and_suggest_links` to connect this document.\n"
            } else {
                out += "## Connections (\(traversedEdges.count))\n"
                for edge in traversedEdges {
                    let sTitle = nodesByID[edge.sourceID]?.title ?? edge.sourceID
                    let tTitle = nodesByID[edge.targetID]?.title ?? edge.targetID
                    let noteStr = edge.note.isEmpty ? "" : " — \(edge.note)"
                    out += "- \(sTitle) --[\(edge.relation)]--> \(tTitle)\(noteStr)\n"
                }
                out += "\n## Connected Documents\n"
                for id in visited where id != center.id {
                    if let n = nodesByID[id] {
                        out += "\n### \(n.title) (\(n.kind) · \(n.category))\nID: \(n.id)\n\(String(n.snippetText.prefix(350)))\n"
                    }
                }
            }
            return toolTextResult(out)

        case "get_clusters":
            let nodes = storage.allGraphNodes()
            let graph = storage.loadGraph()
            var degree: [String: Int] = [:]
            for link in graph.links {
                degree[link.sourceID, default: 0] += 1
                degree[link.targetID, default: 0] += 1
            }

            // Group by category + primary tag clusters
            var groups: [String: [MCPGraphNodeSummary]] = [:]
            for n in nodes {
                let clusterKey = n.tags.first.map { "\(n.category) • #\($0)" } ?? (n.category.isEmpty ? "General" : n.category)
                groups[clusterKey, default: []].append(n)
            }
            let sorted = groups.sorted { $0.value.count > $1.value.count }
            var out = "# Knowledge Clusters (\(sorted.count) clusters, \(nodes.count) nodes, \(graph.links.count) explicit links)\n\n"
            for (name, members) in sorted {
                let hub = members.max { (degree[$0.id] ?? 0) < (degree[$1.id] ?? 0) }
                out += "## Cluster: \(name) (\(members.count) docs)\n"
                if let hub {
                    out += "- Hub: \(hub.title) (\(hub.id))\n"
                }
                for m in members.prefix(8) {
                    out += "  - [\(m.kind)] \(m.title) (`\(m.id)`)\n"
                }
                out += "\n"
            }
            return toolTextResult(out)

        case "get_build_context":
            guard let topic = args["topic"] as? String, !topic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return toolTextResult("Error: 'topic' is required.", isError: true)
            }
            let maxDocs = max(2, min(20, args["maxDocs"] as? Int ?? 8))
            let nodes = storage.allGraphNodes()
            let nodesByID = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, $0) })
            let graph = storage.loadGraph()
            let tokens = topic.lowercased().split(whereSeparator: { $0.isWhitespace }).map(String.init)

            // 1. Score seed nodes (Lexical + Semantic Similarity)
            var scored: [(node: MCPGraphNodeSummary, score: Int)] = []
            for n in nodes {
                let hay = (n.title + " " + n.category + " " + n.tags.joined(separator: " ") + " " + n.snippetText).lowercased()
                var s = 0
                for t in tokens {
                    if n.title.lowercased().contains(t) { s += 12 }
                    if n.tags.contains(where: { $0.lowercased().contains(t) }) { s += 10 }
                    if n.category.lowercased().contains(t) { s += 6 }
                    if hay.contains(t) { s += 3 }
                }
                let sem = MCPSemanticEngine.similarity(topic, n.title + " " + n.snippetText)
                if sem >= 0.34 {
                    s += Int(sem * 28)
                }
                if s > 0 { scored.append((n, s)) }
            }
            let seeds = scored.sorted { $0.score > $1.score }.prefix(maxDocs).map(\.node)
            var includedIDs = Set(seeds.map(\.id))

            // Detect superseded / outdated nodes so AI avoids stale docs
            var supersededBy: [String: String] = [:]
            for link in graph.links where link.relation == "supersedes" {
                supersededBy[link.targetID] = link.sourceID
            }

            // 2. Pull 1-hop graph dependencies/neighbors of top seeds
            var relatedLinks: [MCPKnowledgeLink] = []
            for link in graph.links {
                if includedIDs.contains(link.sourceID) || includedIDs.contains(link.targetID) {
                    relatedLinks.append(link)
                    if includedIDs.count < maxDocs + 4 {
                        includedIDs.insert(link.sourceID)
                        includedIDs.insert(link.targetID)
                    }
                }
            }

            // 3. Matching cross-MCP findings
            let matchingFindings = graph.findings.filter { f in
                let hay = (f.title + " " + f.clusterName + " " + f.summary + " " + f.tags.joined(separator: " ")).lowercased()
                return tokens.contains { hay.contains($0) }
            }

            var out = "# Build Context Blueprint: \(topic)\n"
            out += "Core & Linked Docs: \(includedIDs.count) | Graph Links: \(relatedLinks.count) | MCP Findings: \(matchingFindings.count)\n\n"

            if !matchingFindings.isEmpty {
                out += "## Cross-MCP Findings\n"
                for f in matchingFindings.prefix(5) {
                    out += "- [\(f.sourceMCP) · \(f.clusterName)] **\(f.title)**: \(f.summary)\n"
                }
                out += "\n"
            }

            if !relatedLinks.isEmpty {
                out += "## Knowledge Graph Relations\n"
                for l in relatedLinks.prefix(15) {
                    let s = nodesByID[l.sourceID]?.title ?? l.sourceID
                    let t = nodesByID[l.targetID]?.title ?? l.targetID
                    out += "- \(s) --[\(l.relation)]--> \(t)\(l.note.isEmpty ? "" : " (\(l.note))")\n"
                }
                out += "\n"
            }

            out += "## Support Docs & Code\n"
            for id in includedIDs {
                guard let n = nodesByID[id] else { continue }
                let outdatedWarning: String
                if let newerID = supersededBy[id] {
                    let newerTitle = nodesByID[newerID]?.title ?? newerID
                    outdatedWarning = "\n> ⚠️ **[OUTDATED / SUPERSEDED]** Prefer newer doc: **\(newerTitle)** (`\(newerID)`)"
                } else {
                    outdatedWarning = ""
                }
                out += "\n### \(n.title) [\(n.kind) · \(n.category)]\(outdatedWarning)\nID: `\(n.id)` | Tags: \(n.tags.joined(separator: ", "))\n\(n.snippetText)\n"
            }

            if includedIDs.isEmpty && matchingFindings.isEmpty {
                return toolTextResult("No build context found for '\(topic)'. You can publish support docs using `publish_finding` or `add_doc_item`.")
            }
            return toolTextResult(out)

        case "publish_finding":
            guard let sourceMCP = args["sourceMCP"] as? String,
                  let title = args["title"] as? String,
                  let clusterName = args["clusterName"] as? String,
                  let summary = args["summary"] as? String else {
                return toolTextResult("Error: sourceMCP, title, clusterName, and summary are required.", isError: true)
            }
            let notesMarkdown = (args["notesMarkdown"] as? String) ?? summary
            let code = (args["code"] as? String) ?? ""
            let language = (args["language"] as? String) ?? "markdown"
            let category = (args["category"] as? String) ?? "Other"
            var tags = (args["tags"] as? [String]) ?? []
            let clusterTag = clusterName.lowercased().replacingOccurrences(of: " ", with: "-")
            if !tags.contains(clusterTag) { tags.append(clusterTag) }
            if !tags.contains(sourceMCP.lowercased()) { tags.append(sourceMCP.lowercased()) }

            let now = Date()
            let folderName = args["folderName"] as? String
            storage.ensureFolderExists(folderName)
            let newDoc = MCPDocItem(
                id: UUID(),
                title: title,
                subtitle: "[\(sourceMCP)] \(clusterName) — \(summary)",
                kind: code.isEmpty ? "note" : "snippet",
                category: category,
                urlString: nil,
                code: code,
                language: language,
                notesMarkdown: notesMarkdown,
                tags: tags,
                folderName: folderName,
                isFavorite: false,
                hasOfflineArchive: false,
                createdAt: now,
                updatedAt: now
            )
            var docs = storage.loadDocs()
            docs.insert(newDoc, at: 0)
            try? storage.saveDocs(docs)

            let newNodeID = "doc:\(newDoc.id.uuidString)"
            let allNodes = storage.allGraphNodes()
            var graph = storage.loadGraph()
            var linkedIDs: [String] = []

            if let linkTargets = args["linkTo"] as? [String] {
                for rawTarget in linkTargets {
                    if let resolved = storage.resolveNodeID(rawTarget, nodes: allNodes), resolved.id != newNodeID {
                        graph.links.insert(MCPKnowledgeLink(
                            id: UUID(),
                            sourceID: newNodeID,
                            targetID: resolved.id,
                            relation: "mcp_finding",
                            note: "Published by \(sourceMCP) in cluster '\(clusterName)'",
                            sourceMCP: sourceMCP,
                            createdAt: now
                        ), at: 0)
                        linkedIDs.append(resolved.id)
                    }
                }
            }

            if let supersedeTargets = args["supersedes"] as? [String] {
                for rawTarget in supersedeTargets {
                    if let resolved = storage.resolveNodeID(rawTarget, nodes: allNodes), resolved.id != newNodeID {
                        graph.links.insert(MCPKnowledgeLink(
                            id: UUID(),
                            sourceID: newNodeID,
                            targetID: resolved.id,
                            relation: "supersedes",
                            note: "Superseded by \(sourceMCP) finding '\(title)'",
                            sourceMCP: sourceMCP,
                            createdAt: now
                        ), at: 0)
                        linkedIDs.append(resolved.id)
                    }
                }
            }

            let finding = MCPFindingRecord(
                id: UUID(),
                sourceMCP: sourceMCP,
                title: title,
                summary: summary,
                clusterName: clusterName,
                docNodeID: newNodeID,
                linkedNodeIDs: linkedIDs,
                tags: tags,
                createdAt: now
            )
            graph.findings.insert(finding, at: 0)
            try? storage.saveGraph(graph)

            return toolTextResult("Published finding '\(title)' from \(sourceMCP) into cluster '\(clusterName)' (nodeID: \(newNodeID), linked to \(linkedIDs.count) docs). AegisDocs Graph View & MCP Bus updated automatically.")

        case "find_orphans_and_suggest_links":
            let limit = max(1, min(30, args["limit"] as? Int ?? 12))
            let nodes = storage.allGraphNodes()
            let graph = storage.loadGraph()
            var connected = Set<String>()
            for l in graph.links {
                connected.insert(l.sourceID)
                connected.insert(l.targetID)
            }
            let orphans = nodes.filter { !connected.contains($0.id) }
            var out = "# Orphan Docs (\(orphans.count) of \(nodes.count) total)\n\n"
            for orphan in orphans.prefix(limit) {
                let oTags = Set(orphan.tags.map { $0.lowercased() })
                let bestMatch = nodes
                    .filter { $0.id != orphan.id }
                    .map { cand -> (MCPGraphNodeSummary, Int) in
                        let cTags = Set(cand.tags.map { $0.lowercased() })
                        var score = oTags.intersection(cTags).count * 20
                        if orphan.category.caseInsensitiveCompare(cand.category) == .orderedSame { score += 10 }
                        let sem = MCPSemanticEngine.similarity(orphan.title + " " + orphan.snippetText, cand.title + " " + cand.snippetText)
                        if sem >= 0.35 { score += Int(sem * 45) }
                        return (cand, score)
                    }
                    .filter { $0.1 >= 20 }
                    .max { $0.1 < $1.1 }

                if let (match, score) = bestMatch {
                    out += "- **\(orphan.title)** (`\(orphan.id)`) → Suggested link: **\(match.title)** (`\(match.id)`) [score: \(score)]\n"
                } else {
                    out += "- **\(orphan.title)** (`\(orphan.id)`) [\(orphan.category)]\n"
                }
            }
            return toolTextResult(out)

        case "create_blueprint":
            guard let title = args["title"] as? String, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return toolTextResult("Error: 'title' is required.", isError: true)
            }
            let now = Date()
            let allNodes = storage.allGraphNodes()
            var resolvedIDs: [String] = []
            if let rawLinks = args["linkedDocs"] as? [String] {
                for raw in rawLinks {
                    if let node = storage.resolveNodeID(raw, nodes: allNodes), !resolvedIDs.contains(node.id) {
                        resolvedIDs.append(node.id)
                    }
                }
            }
            let tasks = (args["tasks"] as? [String] ?? []).map { MCPBlueprintTask(id: UUID(), title: $0, isDone: false) }
            let bp = MCPProjectBlueprint(
                id: UUID(),
                title: title,
                goal: (args["goal"] as? String) ?? "",
                status: (args["status"] as? String) ?? "Planning",
                linkedNodeIDs: resolvedIDs,
                tasks: tasks,
                notesMarkdown: (args["notesMarkdown"] as? String) ?? "",
                tags: (args["tags"] as? [String]) ?? [],
                createdAt: now,
                updatedAt: now
            )
            var bps = storage.loadBlueprints()
            bps.insert(bp, at: 0)
            try? storage.saveBlueprints(bps)
            return toolTextResult("Created Project Blueprint '\(bp.title)' (id: \(bp.id.uuidString)) with \(resolvedIDs.count) linked support docs and \(tasks.count) checklist tasks.")

        case "list_blueprints":
            let bps = storage.loadBlueprints()
            if bps.isEmpty {
                return toolTextResult("No Project Blueprints found. Use `create_blueprint` to bundle support docs for a feature.")
            }
            let lines = bps.map { bp in
                let done = bp.tasks.filter(\.isDone).count
                return "- [\(bp.status)] **\(bp.title)** (id: \(bp.id.uuidString)) — \(bp.linkedNodeIDs.count) support docs, \(done)/\(bp.tasks.count) tasks"
            }
            return toolTextResult(lines.joined(separator: "\n"))

        case "get_blueprint":
            let bps = storage.loadBlueprints()
            let target: MCPProjectBlueprint?
            if let idStr = args["blueprintId"] as? String, let uuid = UUID(uuidString: idStr) {
                target = bps.first { $0.id == uuid }
            } else if let title = args["title"] as? String {
                target = bps.first { $0.title.localizedCaseInsensitiveContains(title) }
            } else {
                target = bps.first
            }
            guard let bp = target else {
                return toolTextResult("Blueprint not found.", isError: true)
            }
            let nodesByID = Dictionary(uniqueKeysWithValues: storage.allGraphNodes().map { ($0.id, $0) })
            var out = "# Project Blueprint: \(bp.title) [\(bp.status)]\nID: \(bp.id.uuidString)\n"
            if !bp.goal.isEmpty { out += "\n## Goal\n\(bp.goal)\n" }
            if !bp.tasks.isEmpty {
                out += "\n## Checklist\n"
                for t in bp.tasks { out += "- [\(t.isDone ? "x" : " ")] \(t.title)\n" }
            }
            if !bp.notesMarkdown.isEmpty {
                out += "\n## Architecture Decisions\n\(bp.notesMarkdown)\n"
            }
            out += "\n## Linked Support Docs (\(bp.linkedNodeIDs.count))\n"
            for id in bp.linkedNodeIDs {
                if let n = nodesByID[id] {
                    out += "\n### \(n.title) [\(n.kind) · \(n.category)]\n\(n.snippetText)\n"
                }
            }
            return toolTextResult(out)

        case "record_session_learning":
            guard let title = args["title"] as? String,
                  let problem = args["problem"] as? String,
                  let solution = args["solution"] as? String else {
                return toolTextResult("Error: title, problem, and solution are required.", isError: true)
            }
            let rootCause = (args["rootCause"] as? String) ?? ""
            let code = (args["code"] as? String) ?? ""
            let language = (args["language"] as? String) ?? "swift"
            let folderName = args["folderName"] as? String
            storage.ensureFolderExists(folderName)
            var tags = (args["tags"] as? [String]) ?? []
            if !tags.contains("learning") { tags.append("learning") }

            var md = "## Problem\n\(problem)\n\n"
            if !rootCause.isEmpty { md += "## Root Cause\n\(rootCause)\n\n" }
            md += "## Solution\n\(solution)\n"
            if !code.isEmpty { md += "\n## Key Code\n```\(language)\n\(code)\n```\n" }

            let now = Date()
            let note = MCPDocItem(
                id: UUID(),
                title: title,
                subtitle: "Session Learning",
                kind: "note",
                category: "Other",
                urlString: nil,
                code: code,
                language: language,
                notesMarkdown: md,
                tags: tags,
                folderName: folderName,
                isFavorite: false,
                hasOfflineArchive: false,
                createdAt: now,
                updatedAt: now
            )
            var docs = storage.loadDocs()
            docs.insert(note, at: 0)
            try? storage.saveDocs(docs)

            let nodeID = "doc:\(note.id.uuidString)"
            let allNodes = storage.allGraphNodes()
            var graph = storage.loadGraph()
            var linkedCount = 0
            if let linkTargets = args["linkTo"] as? [String] {
                for raw in linkTargets {
                    if let resolved = storage.resolveNodeID(raw, nodes: allNodes), resolved.id != nodeID {
                        graph.links.insert(MCPKnowledgeLink(
                            id: UUID(),
                            sourceID: nodeID,
                            targetID: resolved.id,
                            relation: "learned_from",
                            note: "Session learning: \(title)",
                            sourceMCP: "session",
                            createdAt: now
                        ), at: 0)
                        linkedCount += 1
                    }
                }
            }
            try? storage.saveGraph(graph)

            var attachedBlueprint: String? = nil
            if let bpInput = args["blueprint"] as? String, !bpInput.isEmpty {
                var bps = storage.loadBlueprints()
                if let bpIdx = bps.firstIndex(where: { $0.id.uuidString.caseInsensitiveCompare(bpInput) == .orderedSame || $0.title.localizedCaseInsensitiveContains(bpInput) }) {
                    if !bps[bpIdx].linkedNodeIDs.contains(nodeID) {
                        bps[bpIdx].linkedNodeIDs.append(nodeID)
                        bps[bpIdx].updatedAt = now
                        try? storage.saveBlueprints(bps)
                        attachedBlueprint = bps[bpIdx].title
                    }
                }
            }

            var summaryMsg = "Recorded session learning '\(title)' (nodeID: \(nodeID), linked to \(linkedCount) docs"
            if let folderName, !folderName.isEmpty { summaryMsg += ", folder: \(folderName)" }
            if let attachedBlueprint { summaryMsg += ", attached to Blueprint '\(attachedBlueprint)'" }
            summaryMsg += ")."
            return toolTextResult(summaryMsg)

        case "upsert_canvas_diagram":
            guard let boardTitle = args["title"] as? String, !boardTitle.isEmpty,
                  let rawNodes = args["nodes"] as? [[String: Any]], !rawNodes.isEmpty else {
                return toolTextResult("Error: title and non-empty nodes array are required.", isError: true)
            }
            let allGraphNodes = storage.allGraphNodes()
            var cards: [MCPCanvasCard] = []
            var idByTitle: [String: UUID] = [:]
            let cols = max(1, min(4, Int(ceil(sqrt(Double(rawNodes.count))))))

            for (idx, n) in rawNodes.enumerated() {
                let nTitle = (n["title"] as? String) ?? "Component \(idx + 1)"
                let nBody = (n["body"] as? String) ?? ""
                let colorIdx = (n["colorIndex"] as? Int) ?? (idx % 5)
                let linkedRaw = n["linkedDoc"] as? String
                let linkedID = linkedRaw.flatMap { storage.resolveNodeID($0, nodes: allGraphNodes)?.id }
                let col = idx % cols
                let row = idx / cols
                let card = MCPCanvasCard(
                    id: UUID(),
                    title: nTitle,
                    bodyText: nBody,
                    linkedNodeID: linkedID,
                    x: Double(col) * 300.0 - Double(cols - 1) * 150.0,
                    y: Double(row) * 185.0 - 100.0,
                    width: 248,
                    height: 124,
                    colorIndex: colorIdx
                )
                cards.append(card)
                idByTitle[nTitle.lowercased()] = card.id
            }

            var connections: [MCPCanvasConnection] = []
            if let rawEdges = args["edges"] as? [[String: Any]] {
                for e in rawEdges {
                    if let fromTitle = (e["from"] as? String)?.lowercased(),
                       let toTitle = (e["to"] as? String)?.lowercased(),
                       let fromID = idByTitle[fromTitle],
                       let toID = idByTitle[toTitle] {
                        connections.append(MCPCanvasConnection(
                            id: UUID(),
                            fromCardID: fromID,
                            toCardID: toID,
                            label: (e["label"] as? String) ?? ""
                        ))
                    }
                }
            }

            var steps: [MCPCanvasStoryStep] = []
            if let rawSteps = args["storySteps"] as? [[String: Any]] {
                for s in rawSteps {
                    if let nt = s["nodeTitle"] as? String, let cid = idByTitle[nt.lowercased()] {
                        steps.append(MCPCanvasStoryStep(
                            id: UUID(),
                            cardID: cid,
                            title: nt,
                            caption: (s["caption"] as? String) ?? ""
                        ))
                    }
                }
            }

            var boards = storage.loadCanvasBoards()
            let now = Date()
            if let existingIdx = boards.firstIndex(where: { $0.title.caseInsensitiveCompare(boardTitle) == .orderedSame }) {
                boards[existingIdx].cards = cards
                boards[existingIdx].connections = connections
                boards[existingIdx].storySteps = steps
                boards[existingIdx].updatedAt = now
            } else {
                boards.append(MCPSpatialCanvasBoard(
                    id: UUID(),
                    title: boardTitle,
                    cards: cards,
                    connections: connections,
                    storySteps: steps,
                    updatedAt: now
                ))
            }
            try? storage.saveCanvasBoards(boards)
            return toolTextResult("Upserted Spatial Canvas '\(boardTitle)' with \(cards.count) cards, \(connections.count) connections, and \(steps.count) story step(s).")

        case "highlight_pr_impact":
            guard let prTitle = args["prTitle"] as? String, !prTitle.isEmpty,
                  let changedTerms = args["changedTerms"] as? [String], !changedTerms.isEmpty else {
                return toolTextResult("Error: prTitle and changedTerms are required.", isError: true)
            }
            let summary = (args["summary"] as? String) ?? ""
            let allNodes = storage.allGraphNodes()
            let graph = storage.loadGraph()
            let lowerTerms = changedTerms.map { $0.lowercased() }

            // Direct hits
            var directHits: [MCPGraphNodeSummary] = []
            for node in allNodes {
                let hay = (node.title + " " + node.category + " " + node.tags.joined(separator: " ")).lowercased()
                if lowerTerms.contains(where: { hay.contains($0) }) {
                    directHits.append(node)
                }
            }

            // Downstream 1-hop dependents
            let directIDs = Set(directHits.map(\.id))
            var downstreamIDs = Set<String>()
            for link in graph.links {
                if directIDs.contains(link.targetID) && !directIDs.contains(link.sourceID) {
                    downstreamIDs.insert(link.sourceID)
                }
            }
            let downstreamNodes = allNodes.filter { downstreamIDs.contains($0.id) }

            // Build PR Impact Canvas Board
            var cards: [MCPCanvasCard] = []
            var cardIDMap: [String: UUID] = [:]
            for (idx, n) in directHits.prefix(8).enumerated() {
                let c = MCPCanvasCard(
                    id: UUID(),
                    title: "[CHANGED] \(n.title)",
                    bodyText: "Directly touched by \(prTitle)",
                    linkedNodeID: n.id,
                    x: -220,
                    y: Double(idx) * 150.0 - 200.0,
                    width: 260,
                    height: 110,
                    colorIndex: 3
                )
                cards.append(c)
                cardIDMap[n.id] = c.id
            }
            for (idx, n) in downstreamNodes.prefix(8).enumerated() {
                let c = MCPCanvasCard(
                    id: UUID(),
                    title: "[IMPACTED] \(n.title)",
                    bodyText: "Downstream dependent of changed docs",
                    linkedNodeID: n.id,
                    x: 180,
                    y: Double(idx) * 150.0 - 200.0,
                    width: 260,
                    height: 110,
                    colorIndex: 4
                )
                cards.append(c)
                cardIDMap[n.id] = c.id
            }

            var conns: [MCPCanvasConnection] = []
            for link in graph.links {
                if let fromC = cardIDMap[link.targetID], let toC = cardIDMap[link.sourceID] {
                    conns.append(MCPCanvasConnection(id: UUID(), fromCardID: fromC, toCardID: toC, label: "impacts"))
                }
            }

            let boardTitle = "PR Impact: \(prTitle)"
            var boards = storage.loadCanvasBoards()
            boards.removeAll { $0.title.caseInsensitiveCompare(boardTitle) == .orderedSame }
            boards.append(MCPSpatialCanvasBoard(
                id: UUID(),
                title: boardTitle,
                cards: cards,
                connections: conns,
                storySteps: cards.map { MCPCanvasStoryStep(id: UUID(), cardID: $0.id, title: $0.title, caption: $0.bodyText) },
                updatedAt: Date()
            ))
            try? storage.saveCanvasBoards(boards)

            var report = "# PR Impact Analysis: \(prTitle)\n"
            if !summary.isEmpty { report += "\n\(summary)\n" }
            report += "\n- **Changed Terms:** \(changedTerms.joined(separator: ", "))\n"
            report += "- **Directly Touched Docs (\(directHits.count)):** \(directHits.map(\.title).joined(separator: ", "))\n"
            report += "- **Downstream Impacted Docs (\(downstreamNodes.count)):** \(downstreamNodes.map(\.title).joined(separator: ", "))\n"
            report += "- **Visual Board Created:** '\(boardTitle)' in Spatial Canvas (with \(cards.count) cards & Story Walkthrough)."
            return toolTextResult(report)

        case "generate_explainer_page":
            guard let title = args["title"] as? String, !title.isEmpty,
                  let conclusion = args["conclusion"] as? String, !conclusion.isEmpty else {
                return toolTextResult("Error: title and conclusion are required.", isError: true)
            }
            let steps = (args["steps"] as? [String]) ?? []
            let mermaid = (args["mermaidDiagram"] as? String) ?? ""
            var notes = (args["notesMarkdown"] as? String) ?? ""
            if !mermaid.isEmpty {
                notes = "```mermaid\n\(mermaid)\n```\n\n" + notes
            }
            let now = Date()
            let bp = MCPProjectBlueprint(
                id: UUID(),
                title: title,
                goal: conclusion,
                status: "Planning",
                linkedNodeIDs: [],
                tasks: steps.map { MCPBlueprintTask(id: UUID(), title: $0, isDone: false) },
                notesMarkdown: notes,
                tags: ["explainer"],
                createdAt: now,
                updatedAt: now
            )
            var bps = storage.loadBlueprints()
            bps.insert(bp, at: 0)
            try? storage.saveBlueprints(bps)

            func esc(_ s: String) -> String {
                s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
            }
            let stepsHTML = steps.enumerated().map { idx, st in
                "<div class=\"step\"><b>\(idx + 1).</b> \(esc(st))</div>"
            }.joined(separator: "\n")
            let mermaidHTML = mermaid.isEmpty ? "" : "<div class=\"panel\"><h2>Interactive Diagram</h2><div class=\"mermaid\">\(esc(mermaid))</div></div>"
            let html = """
            <!DOCTYPE html><html lang="en" data-theme="dark"><head><meta charset="utf-8"/><title>\(esc(title))</title>
            <style>
            :root[data-theme="dark"]{--bg:#0f1118;--panel:#181b26;--border:#2b3145;--text:#eef0f8;--muted:#9aa3b8;--accent:#8A6BFA;}
            :root[data-theme="light"]{--bg:#f6f7fb;--panel:#fff;--border:#e0e4ef;--text:#181b26;--muted:#5c6478;--accent:#7c5cf6;}
            body{margin:0;background:var(--bg);color:var(--text);font-family:-apple-system,system-ui,sans-serif;line-height:1.6;}
            header{height:56px;padding:0 24px;background:var(--panel);border-bottom:1px solid var(--border);display:flex;align-items:center;gap:10px;}
            header b{margin-right:auto;color:var(--accent);}
            button{height:34px;padding:0 12px;border-radius:9px;border:1px solid var(--border);background:var(--panel);color:var(--text);cursor:pointer;font-weight:600;}
            .wrap{max-width:980px;margin:28px auto;padding:0 20px;display:flex;flex-direction:column;gap:18px;}
            .panel{background:var(--panel);border:1px solid var(--border);border-radius:14px;padding:20px;}
            .hero{border-left:4px solid var(--accent);}
            .step{padding:10px 12px;border:1px solid var(--border);border-radius:9px;margin-top:8px;}
            pre{white-space:pre-wrap;font-size:13px;}
            </style></head><body>
            <header><b>AegisDocs One-Page Explainer</b><button onclick="const e=document.documentElement;e.setAttribute('data-theme',e.getAttribute('data-theme')==='dark'?'light':'dark')">Light / Dark</button><button onclick="window.print()">Print / PDF</button></header>
            <div class="wrap">
              <div class="panel hero"><small style="color:var(--accent);font-weight:700">CONCLUSION FIRST</small><h1>\(esc(title))</h1><p style="color:var(--muted)">\(esc(conclusion))</p></div>
              \(mermaidHTML)
              \(stepsHTML.isEmpty ? "" : "<div class=\"panel\"><h2>Walkthrough Steps</h2>\(stepsHTML)</div>")
              \(notes.isEmpty ? "" : "<div class=\"panel\"><h2>Details</h2><pre>\(esc(notes))</pre></div>")
            </div>
            <script src="https://cdn.jsdelivr.net/npm/mermaid@11/dist/mermaid.min.js" onload="mermaid.initialize({startOnLoad:true,theme:'dark',securityLevel:'loose'})"></script>
            </body></html>
            """
            let slug = title.lowercased().replacingOccurrences(of: "[^a-z0-9]+", with: "-", options: .regularExpression)
            let outPath = (args["outputPath"] as? String) ?? FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Downloads/\(slug.isEmpty ? "explainer" : slug)-explainer.html").path
            try? html.write(toFile: outPath, atomically: true, encoding: .utf8)
            return toolTextResult("Generated One-Page Explainer Blueprint '\(title)' and saved standalone HTML to \(outPath)")

        case "get_library_health":
            let docs = storage.loadDocs()
            let allNodes = storage.allGraphNodes()
            let graph = storage.loadGraph()
            var connected = Set<String>()
            for l in graph.links {
                connected.insert(l.sourceID)
                connected.insert(l.targetID)
            }
            for d in docs {
                let text = d.notesMarkdown
                if text.contains("[[") {
                    connected.insert("doc:\(d.id.uuidString)")
                }
            }
            let orphans = allNodes.filter { !connected.contains($0.id) }
            let superseded = graph.links.filter { $0.relation == "supersedes" }
            let ratio = allNodes.isEmpty ? 1.0 : Double(allNodes.count - orphans.count) / Double(allNodes.count)
            let score = max(10, min(100, Int((ratio * 75.0).rounded()) + 25 - min(20, superseded.count * 5)))

            var report = "# Living Library Health Report\n\n"
            report += "- **Health Score:** \(score)/100\n"
            report += "- **Total Knowledge Nodes:** \(allNodes.count)\n"
            report += "- **Connected Nodes:** \(allNodes.count - orphans.count)\n"
            report += "- **Orphan Nodes (\(orphans.count)):** \(orphans.prefix(12).map(\.title).joined(separator: ", "))\n"
            report += "- **Superseded / Outdated Edges:** \(superseded.count)\n"
            report += "- **MCP Blackboard Findings:** \(graph.findings.count)\n"
            return toolTextResult(report)

        case "synthesize_cluster":
            guard let clusterName = args["clusterName"] as? String, !clusterName.isEmpty else {
                return toolTextResult("Error: clusterName is required.", isError: true)
            }
            let lower = clusterName.lowercased()
            var docs = storage.loadDocs()
            let matched = docs.filter { d in
                (d.folderName?.lowercased() == lower)
                || d.category.lowercased() == lower
                || d.tags.contains(where: { $0.lowercased() == lower })
            }
            guard !matched.isEmpty else {
                return toolTextResult("No docs found matching folder, category, or tag '\(clusterName)'.", isError: true)
            }

            var md = "# Synthesis: \(clusterName)\n\n> [!NOTE] Master Source of Truth synthesized from **\(matched.count) docs**.\n\n## Source Documents\n"
            for m in matched {
                md += "- [[\(m.title)]] — \(m.subtitle.isEmpty ? m.kind : m.subtitle)\n"
            }
            md += "\n## Combined Takeaways\n"
            for m in matched.prefix(10) {
                let firstLine = m.notesMarkdown.components(separatedBy: "\n").first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty && !$0.hasPrefix("#") }) ?? m.subtitle
                if !firstLine.isEmpty {
                    md += "- **\(m.title):** \(firstLine.prefix(180))\n"
                }
            }

            let now = Date()
            let synth = MCPDocItem(
                id: UUID(),
                title: "Synthesis: \(clusterName)",
                subtitle: "Source of Truth synthesized from \(matched.count) docs",
                kind: "note",
                category: matched.first?.category ?? "Other",
                urlString: nil,
                code: "",
                language: "markdown",
                notesMarkdown: md,
                tags: ["synthesis", "source-of-truth", lower],
                folderName: clusterName,
                isFavorite: false,
                hasOfflineArchive: false,
                createdAt: now,
                updatedAt: now
            )
            storage.ensureFolderExists(clusterName)
            docs.insert(synth, at: 0)
            try? storage.saveDocs(docs)

            var graph = storage.loadGraph()
            let synthID = "doc:\(synth.id.uuidString)"
            for m in matched {
                graph.links.insert(MCPKnowledgeLink(
                    id: UUID(),
                    sourceID: synthID,
                    targetID: "doc:\(m.id.uuidString)",
                    relation: "learned_from",
                    note: "Synthesized into \(synth.title)",
                    sourceMCP: "aegisdocs",
                    createdAt: now
                ), at: 0)
            }
            try? storage.saveGraph(graph)
            return toolTextResult("Created Master Synthesis '\(synth.title)' (nodeID: \(synthID)) linked to \(matched.count) source docs.")

        case "broadcast_mcp_message":
            guard let sourceMCP = args["sourceMCP"] as? String,
                  let title = args["title"] as? String,
                  let summary = args["summary"] as? String else {
                return toolTextResult("Error: sourceMCP, title, and summary are required.", isError: true)
            }
            let tags = (args["tags"] as? [String]) ?? ["blackboard"]
            let allNodes = storage.allGraphNodes()
            var relatedIDs: [String] = []
            if let rel = args["relatedDocs"] as? [String] {
                for r in rel {
                    if let resolved = storage.resolveNodeID(r, nodes: allNodes) {
                        relatedIDs.append(resolved.id)
                    }
                }
            }
            var graph = storage.loadGraph()
            let finding = MCPFindingRecord(
                id: UUID(),
                sourceMCP: sourceMCP,
                title: title,
                summary: summary,
                clusterName: "MCP Findings",
                docNodeID: nil,
                linkedNodeIDs: relatedIDs,
                tags: tags,
                createdAt: Date()
            )
            graph.findings.insert(finding, at: 0)
            try? storage.saveGraph(graph)
            return toolTextResult("Broadcasted '\(title)' from \(sourceMCP) to AegisDocs MCP Blackboard (linked to \(relatedIDs.count) docs).")

        case "list_flashcards":
            let docs = storage.loadDocs()
            var cards: [String] = []
            for d in docs {
                let lines = d.notesMarkdown.components(separatedBy: "\n")
                for (i, line) in lines.enumerated() {
                    let t = line.trimmingCharacters(in: .whitespaces)
                    if t.lowercased().hasPrefix("q:") {
                        let q = String(t.dropFirst(2)).trimmingCharacters(in: .whitespaces)
                        let a = (i + 1 < lines.count) ? lines[i + 1].trimmingCharacters(in: .whitespaces) : ""
                        cards.append("- **[\(d.title)]** Q: \(q) | \(a)")
                    }
                }
            }
            if cards.isEmpty {
                return toolTextResult("No Q:/A: flashcards found yet. Add 'Q: ...' and 'A: ...' lines or tag docs with #learn.")
            }
            return toolTextResult("# Active Recall Flashcards (\(cards.count))\n\n" + cards.joined(separator: "\n"))

        case "get_sync_status":
            let docs = storage.loadDocs()
            let folders = storage.loadLocalFolders()
            let onlineCount = docs.filter { $0.kind == "url" }.count
            let snippetCount = docs.filter { $0.kind == "snippet" }.count
            let activePath = storage.dirURL.path
            let backend: String
            if activePath.contains("CloudDocs") { backend = "iCloud Drive" }
            else if activePath.contains("GoogleDrive") { backend = "Google Drive" }
            else if activePath.contains("Dropbox") { backend = "Dropbox" }
            else if activePath != storage.localDirURL.path { backend = "Custom Cloud Folder" }
            else { backend = "Local Mac Only" }
            return toolTextResult("""
            # AegisDocs Live Sync Status
            - **Active Cloud Backend:** \(backend)
            - **Storage Path:** `\(activePath)`
            - **Online Docs (URLs):** \(onlineCount)
            - **Code Snippets:** \(snippetCount)
            - **Linked Local Folders:** \(folders.count)
            """)

        case "create_task":
            guard let title = args["title"] as? String, !title.isEmpty else {
                return toolTextResult("Error: title is required.", isError: true)
            }
            let notes = (args["notes"] as? String) ?? ""
            let priority = (args["priority"] as? String) ?? "Medium"
            let docs = storage.loadDocs()
            var linkedIDs: [UUID] = []
            if let titles = args["linkedDocTitles"] as? [String] {
                for t in titles {
                    if let d = docs.first(where: { $0.title.localizedCaseInsensitiveContains(t) }) {
                        linkedIDs.append(d.id)
                    }
                }
            }
            var planner = storage.loadPlanner()
            let now = Date()
            let task = MCPTaskItem(id: UUID(), title: title, notes: notes, priority: priority, isDone: false, dueDate: now.addingTimeInterval(3600), linkedDocIDs: linkedIDs, calendarEventID: nil, createdAt: now, updatedAt: now)
            planner.tasks.insert(task, at: 0)
            try? storage.savePlanner(planner)
            return toolTextResult("Created task '\(title)' (priority: \(priority), linked to \(linkedIDs.count) docs).")

        case "list_tasks":
            let planner = storage.loadPlanner()
            var out = "# AegisDocs Planner\n\n## Tasks (\(planner.tasks.count))\n"
            for t in planner.tasks.prefix(25) {
                out += "- [\(t.isDone ? "x" : " ")] **\(t.title)** (\(t.priority))\n"
            }
            out += "\n## Meetings (\(planner.meetings.count))\n"
            for m in planner.meetings.prefix(15) {
                out += "- **\(m.title)** — \(m.startDate)\n"
            }
            return toolTextResult(out)

        case "create_meeting":
            guard let title = args["title"] as? String, !title.isEmpty else {
                return toolTextResult("Error: title is required.", isError: true)
            }
            let agenda = (args["agenda"] as? String) ?? ""
            let loc = (args["locationOrLink"] as? String) ?? ""
            let hrs = (args["inHoursFromNow"] as? Double) ?? 1.0
            let docs = storage.loadDocs()
            var linkedIDs: [UUID] = []
            if let titles = args["linkedDocTitles"] as? [String] {
                for t in titles {
                    if let d = docs.first(where: { $0.title.localizedCaseInsensitiveContains(t) }) {
                        linkedIDs.append(d.id)
                    }
                }
            }
            var planner = storage.loadPlanner()
            let now = Date()
            let start = now.addingTimeInterval(hrs * 3600)
            let meeting = MCPMeetingItem(id: UUID(), title: title, startDate: start, endDate: start.addingTimeInterval(1800), locationOrLink: loc, agendaNotes: agenda, linkedDocIDs: linkedIDs, meetingNoteDocID: nil, calendarEventID: nil, createdAt: now, updatedAt: now)
            planner.meetings.insert(meeting, at: 0)
            try? storage.savePlanner(planner)
            return toolTextResult("Scheduled meeting '\(title)' linked to \(linkedIDs.count) docs.")

        case "semantic_search":
            guard let query = args["query"] as? String, !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return toolTextResult("Error: 'query' is required.", isError: true)
            }
            let limit = min(20, max(1, args["limit"] as? Int ?? 6))
            let url = storage.dirURL.appendingPathComponent("knowledge_chunks.json")
            guard let data = try? Data(contentsOf: url),
                  let chunks = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]], !chunks.isEmpty else {
                return toolTextResult("The knowledge index is not built yet. Open AegisDocs (Home → Heal now) to build it, or use search_knowledge.")
            }
            let qTokens = Set(query.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { $0.count >= 3 })
            guard !qTokens.isEmpty else { return toolTextResult("Query too short.", isError: true) }
            var scored: [(Double, [String: Any])] = []
            for c in chunks {
                let title = ((c["title"] as? String ?? "") + " " + (c["heading"] as? String ?? "")).lowercased()
                let text = (c["text"] as? String ?? "").lowercased()
                var score = 0.0
                for t in qTokens {
                    if title.contains(t) { score += 2.0 }
                    if text.contains(t) {
                        score += 1.0 + min(2.0, Double(text.components(separatedBy: t).count - 1) * 0.25)
                    }
                }
                if score > 0 { scored.append((score / Double(qTokens.count), c)) }
            }
            scored.sort { $0.0 > $1.0 }
            var perSource: [String: Int] = [:]
            var blocks: [String] = []
            for (score, c) in scored {
                let key = (c["docID"] as? String) ?? (c["sourcePath"] as? String) ?? (c["title"] as? String ?? "")
                if perSource[key, default: 0] >= 2 { continue }
                perSource[key, default: 0] += 1
                let heading = c["heading"] as? String ?? ""
                var head = "[\(blocks.count + 1)] \(c["title"] as? String ?? "Untitled")\(heading.isEmpty ? "" : " › \(heading)")"
                if let id = c["docID"] as? String { head += " (doc id: \(id))" } else if let p = c["sourcePath"] as? String { head += " (file: \(p))" }
                blocks.append("\(head) · score \(String(format: "%.2f", score))\n\(String((c["text"] as? String ?? "").prefix(1500)))")
                if blocks.count >= limit { break }
            }
            if blocks.isEmpty { return toolTextResult("No passages matched '\(query)'.") }
            return toolTextResult(blocks.joined(separator: "\n\n---\n\n"))

        case "get_heal_queue":
            let url = storage.dirURL.appendingPathComponent("heal_queue.json")
            guard let data = try? Data(contentsOf: url),
                  let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
                return toolTextResult("Heal Queue is empty (or AegisDocs has not scanned yet).")
            }
            let kind = args["kind"] as? String
            let limit = max(1, args["limit"] as? Int ?? 30)
            let pending = list.filter { ($0["status"] as? String) == "pending" && (kind == nil || ($0["kind"] as? String) == kind) }
            if pending.isEmpty { return toolTextResult("No pending heal items\(kind.map { " of kind \($0)" } ?? "").") }
            let lines = pending.prefix(limit).map { p -> String in
                "- [\(p["kind"] as? String ?? "?")] \(p["docTitle"] as? String ?? "?") (doc id: \(p["docID"] as? String ?? "-")): \(p["summary"] as? String ?? "") — \(p["detail"] as? String ?? "")"
            }
            return toolTextResult("\(pending.count) pending heal item(s):\n" + lines.joined(separator: "\n"))

        case "report_outdated":
            guard let docRef = args["doc"] as? String, let reason = args["reason"] as? String,
                  !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return toolTextResult("Error: 'doc' and 'reason' are required.", isError: true)
            }
            let docs = storage.loadDocs()
            guard let doc = docs.first(where: { $0.id.uuidString.lowercased() == docRef.lowercased() })
                    ?? docs.first(where: { $0.title.lowercased() == docRef.lowercased() })
                    ?? docs.first(where: { $0.title.lowercased().contains(docRef.lowercased()) }) else {
                return toolTextResult("No doc matches '\(docRef)'. Use search_knowledge to find the exact title.", isError: true)
            }
            let suggestion = (args["suggested_markdown"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let iso = ISO8601DateFormatter()
            let proposal: [String: Any] = [
                "id": UUID().uuidString,
                "kind": "external",
                "strategy": suggestion.isEmpty ? "setReviewStatus" : "replaceAll",
                "docID": doc.id.uuidString,
                "docTitle": doc.title,
                "summary": String(reason.prefix(140)),
                "detail": reason,
                "before": suggestion.isEmpty ? "" : doc.notesMarkdown,
                "after": suggestion,
                "confidence": 0.75,
                "isSafe": false,
                "status": "pending",
                "source": "mcp",
                "createdAt": iso.string(from: Date())
            ]
            let url = storage.dirURL.appendingPathComponent("heal_queue.json")
            var list = ((try? Data(contentsOf: url)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [[String: Any]] }) ?? []
            list.insert(proposal, at: 0)
            do {
                let out = try JSONSerialization.data(withJSONObject: list, options: [.prettyPrinted])
                try out.write(to: url, options: .atomic)
            } catch {
                return toolTextResult("Failed to write Heal Queue: \(error.localizedDescription)", isError: true)
            }
            return toolTextResult("Reported '\(doc.title)' to the AegisDocs Heal Queue\(suggestion.isEmpty ? "" : " with a suggested rewrite"). The user will review it.")

        case "create_work_item":
            guard let title = (args["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else {
                return toolTextResult("Error: 'title' is required.", isError: true)
            }
            let type = (args["type"] as? String).flatMap { ["idea", "prd", "bug", "task"].contains($0) ? $0 : nil } ?? "task"
            let status = (args["status"] as? String).flatMap { ["inbox", "specd", "ready"].contains($0) ? $0 : nil } ?? "inbox"
            let now = ISO8601DateFormatter().string(from: Date())
            var item: [String: Any] = [
                "id": UUID().uuidString, "type": type, "title": title, "body": args["body"] as? String ?? "",
                "status": status, "priority": (args["priority"] as? String) ?? "P2",
                "acceptanceCriteria": args["acceptance_criteria"] as? [String] ?? [], "linkedDocIDs": [String](),
                "log": [logEntry("Created from IDE via MCP", status: status)], "source": "mcp", "createdAt": now, "updatedAt": now
            ]
            if let repo = args["repo"] as? String, !repo.isEmpty { item["repo"] = repo }
            if let module = args["module"] as? String, !module.isEmpty { item["module"] = module }
            var list = loadWorkItems()
            list.insert(item, at: 0)
            do { try saveWorkItems(list) } catch { return toolTextResult("Failed to save: \(error.localizedDescription)", isError: true) }
            return toolTextResult("Created \(type) '\(title)' (id: \(item["id"] as? String ?? "")) with status \(status).")

        case "list_work_items":
            let list = loadWorkItems().filter { w in
                (args["status"] as? String).map { w["status"] as? String == $0 } ?? true &&
                (args["type"] as? String).map { w["type"] as? String == $0 } ?? true &&
                (args["repo"] as? String).map { (w["repo"] as? String)?.lowercased() == $0.lowercased() } ?? true
            }
            if list.isEmpty { return toolTextResult("No work items match.") }
            let lines = list.prefix(60).map { w in
                "- [\(w["status"] as? String ?? "")] \(w["priority"] as? String ?? "") \(w["type"] as? String ?? ""): \(w["title"] as? String ?? "") (id: \(w["id"] as? String ?? ""))"
            }
            return toolTextResult("\(list.count) work item(s):\n" + lines.joined(separator: "\n"))

        case "next_task":
            var list = loadWorkItems()
            let repo = (args["repo"] as? String)?.lowercased()
            let candidates = list.indices.filter { i in
                let w = list[i]
                return w["status"] as? String == "ready" && ["task", "bug"].contains(w["type"] as? String ?? "") &&
                    (repo == nil || (w["repo"] as? String)?.lowercased() == repo)
            }.sorted { a, b in
                let ra = priorityRank(list[a]), rb = priorityRank(list[b])
                if ra != rb { return ra < rb }
                return (list[a]["createdAt"] as? String ?? "") < (list[b]["createdAt"] as? String ?? "")
            }
            guard let idx = candidates.first else { return toolTextResult("No Ready tasks\(repo.map { " for \($0)" } ?? ""). Ask the user to move items to Ready in AegisDocs → Work Items.") }
            let agent = args["agent"] as? String ?? "agent"
            list[idx]["status"] = "running"
            list[idx]["updatedAt"] = ISO8601DateFormatter().string(from: Date())
            var log = list[idx]["log"] as? [[String: Any]] ?? []
            log.append(logEntry("Claimed by \(agent)", status: "running"))
            list[idx]["log"] = log
            do { try saveWorkItems(list) } catch { return toolTextResult("Failed to save: \(error.localizedDescription)", isError: true) }
            return toolTextResult("Claimed (now Running):\n\n" + describeWorkItem(list[idx], all: list) + "Next: call get_task_context with this id, implement with tests, then report_progress.")

        case "get_task_context":
            guard let ref = args["id"] as? String else { return toolTextResult("Error: 'id' is required.", isError: true) }
            let list = loadWorkItems()
            guard let idx = findWorkItemIndex(ref, in: list) else { return toolTextResult("No work item matches '\(ref)'.", isError: true) }
            let w = list[idx]
            var out = describeWorkItem(w, all: list)
            let query = [w["title"] as? String ?? "", String((w["body"] as? String ?? "").prefix(300)), (w["acceptanceCriteria"] as? [String] ?? []).joined(separator: " ")].joined(separator: " ")
            let passages = executeTool(name: "semantic_search", args: ["query": query, "limit": 6])
            if let content = passages["content"] as? [[String: Any]], let text = content.first?["text"] as? String {
                out += "## Relevant project knowledge\n\(text)\n\n"
            }
            let repoTag = (w["repo"] as? String)?.lowercased()
            let lessons = storage.loadDocs().filter { doc in doc.tags.contains("lesson") && (repoTag == nil || doc.tags.contains(repoTag!)) }
            if !lessons.isEmpty {
                out += "## Lessons learned\n" + lessons.prefix(10).map { "- \($0.title): \($0.notesMarkdown.prefix(200))" }.joined(separator: "\n") + "\n\n"
            }
            let heal = (try? Data(contentsOf: storage.dirURL.appendingPathComponent("heal_queue.json")))
                .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [[String: Any]] } ?? []
            let drift = heal.filter { ($0["status"] as? String) == "pending" && ["drift", "external"].contains($0["kind"] as? String ?? "") }
            if !drift.isEmpty {
                out += "## Warning: docs that may be outdated\n" + drift.prefix(8).map { "- \($0["docTitle"] as? String ?? ""): \($0["summary"] as? String ?? "")" }.joined(separator: "\n") + "\n\n"
            }
            out += "## Definition of done\n- Every acceptance criterion is covered by a passing test.\n- The build succeeds.\n- Call report_progress with status 'review' (or 'done'), tests_passed, and a lesson if you learned something non-obvious.\n- If your change makes a doc outdated, call report_outdated."
            return toolTextResult(out)

        case "report_progress":
            guard let ref = args["id"] as? String, let message = args["message"] as? String else {
                return toolTextResult("Error: 'id' and 'message' are required.", isError: true)
            }
            var list = loadWorkItems()
            guard let idx = findWorkItemIndex(ref, in: list) else { return toolTextResult("No work item matches '\(ref)'.", isError: true) }
            let status = (args["status"] as? String).flatMap { ["running", "review", "done", "ready"].contains($0) ? $0 : nil }
            if let status { list[idx]["status"] = status }
            list[idx]["updatedAt"] = ISO8601DateFormatter().string(from: Date())
            var log = list[idx]["log"] as? [[String: Any]] ?? []
            log.append(logEntry(message, status: status ?? list[idx]["status"] as? String, testsPassed: args["tests_passed"] as? Bool))
            list[idx]["log"] = log
            do { try saveWorkItems(list) } catch { return toolTextResult("Failed to save: \(error.localizedDescription)", isError: true) }
            var reply = "Logged on '\(list[idx]["title"] as? String ?? "")'\(status.map { " · status → \($0)" } ?? "")."
            if let lesson = (args["lesson"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !lesson.isEmpty {
                var docs = storage.loadDocs()
                let now = Date()
                var tags = ["lesson"]
                if let repo = list[idx]["repo"] as? String { tags.append(repo.lowercased()) }
                let title = "Lesson: " + String(lesson.prefix(70))
                docs.insert(MCPDocItem(id: UUID(), title: title, subtitle: "", kind: "note", category: "Other", urlString: nil, code: "", language: "markdown",
                                       notesMarkdown: "\(lesson)\n\n_From work item: \(list[idx]["title"] as? String ?? "")_",
                                       tags: tags, folderName: "Lessons", docStatus: nil, isFavorite: false, hasOfflineArchive: false,
                                       createdAt: now, updatedAt: now), at: 0)
                try? storage.saveDocs(docs)
                reply += " Lesson saved to the knowledge base."
            }
            return toolTextResult(reply)

        default:
            return toolTextResult("Unknown tool: \(name)", isError: true)
        }
    }

    // MARK: - Telemetry & work items (shared with the app's Knowledge OS)

    private func logTelemetry(tool: String, started: Date, isError: Bool) {
        let event: [String: Any] = [
            "id": UUID().uuidString,
            "date": ISO8601DateFormatter().string(from: Date()),
            "kind": "mcp",
            "name": tool,
            "latencyMs": Date().timeIntervalSince(started) * 1000,
            "ok": !isError,
            "detail": "aegisdocs-mcp"
        ]
        guard var line = try? JSONSerialization.data(withJSONObject: event) else { return }
        line.append(0x0A)
        let url = storage.dirURL.appendingPathComponent("telemetry.jsonl")
        if let h = try? FileHandle(forWritingTo: url) {
            defer { try? h.close() }
            _ = try? h.seekToEnd()
            try? h.write(contentsOf: line)
        } else {
            try? line.write(to: url, options: .atomic)
        }
    }

    private var workItemsURL: URL { storage.dirURL.appendingPathComponent("work_items.json") }

    private func loadWorkItems() -> [[String: Any]] {
        guard let data = try? Data(contentsOf: workItemsURL),
              let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        return list
    }

    private func saveWorkItems(_ list: [[String: Any]]) throws {
        let data = try JSONSerialization.data(withJSONObject: list, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: workItemsURL, options: .atomic)
    }

    private func logEntry(_ message: String, status: String? = nil, testsPassed: Bool? = nil) -> [String: Any] {
        var e: [String: Any] = ["id": UUID().uuidString, "date": ISO8601DateFormatter().string(from: Date()), "source": "mcp", "message": message]
        if let status { e["status"] = status }
        if let testsPassed { e["testsPassed"] = testsPassed }
        return e
    }

    private func findWorkItemIndex(_ ref: String, in list: [[String: Any]]) -> Int? {
        let r = ref.lowercased()
        return list.firstIndex { ($0["id"] as? String)?.lowercased() == r }
            ?? list.firstIndex { ($0["title"] as? String)?.lowercased() == r }
            ?? list.firstIndex { ($0["title"] as? String)?.lowercased().contains(r) == true }
    }

    private func priorityRank(_ item: [String: Any]) -> Int { Int((item["priority"] as? String ?? "P2").dropFirst()) ?? 2 }

    private func describeWorkItem(_ w: [String: Any], all: [[String: Any]]) -> String {
        var out = "# \(w["title"] as? String ?? "")\n"
        out += "id: \(w["id"] as? String ?? "") · type: \(w["type"] as? String ?? "") · status: \(w["status"] as? String ?? "") · priority: \(w["priority"] as? String ?? "")"
        if let repo = w["repo"] as? String { out += " · repo: \(repo)" }
        if let module = w["module"] as? String { out += " · module: \(module)" }
        out += "\n\n"
        if let body = w["body"] as? String, !body.isEmpty { out += body + "\n\n" }
        if let ac = w["acceptanceCriteria"] as? [String], !ac.isEmpty {
            out += "## Acceptance criteria\n" + ac.map { "- [ ] \($0)" }.joined(separator: "\n") + "\n\n"
        }
        let id = w["id"] as? String ?? ""
        let children = all.filter { ($0["parentID"] as? String) == id }
        if !children.isEmpty {
            out += "## Tasks\n" + children.map { "- \($0["title"] as? String ?? "") (\($0["status"] as? String ?? ""), id: \($0["id"] as? String ?? ""))" }.joined(separator: "\n") + "\n\n"
        }
        return out
    }

    private func extractExcerpt(from content: String, token: String, radius: Int) -> String {
        guard !token.isEmpty, let range = content.range(of: token, options: .caseInsensitive) else {
            return String(content.prefix(radius * 2)).replacingOccurrences(of: "\n", with: " ")
        }
        let start = content.index(range.lowerBound, offsetBy: -radius, limitedBy: content.startIndex) ?? content.startIndex
        let end = content.index(range.upperBound, offsetBy: radius, limitedBy: content.endIndex) ?? content.endIndex
        return String(content[start..<end]).replacingOccurrences(of: "\n", with: " ")
    }
}

AegisDocsMCPServer().run()
