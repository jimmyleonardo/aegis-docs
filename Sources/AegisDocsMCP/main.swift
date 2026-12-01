import Foundation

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
    var isFavorite: Bool
    var hasOfflineArchive: Bool
    var createdAt: Date
    var updatedAt: Date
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
        let configURL = localDirURL.appendingPathComponent("storage_config.json")
        if let data = try? Data(contentsOf: configURL),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let useICloud = obj["useICloudDrive"] as? Bool, useICloud {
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
        return localDirURL
    }

    var libraryURL: URL { dirURL.appendingPathComponent("library.json") }
    var pathsURL: URL { dirURL.appendingPathComponent("learning_paths.json") }
    var foldersURL: URL { dirURL.appendingPathComponent("local_folders.json") }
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
                "capabilities": ["tools": [String: Any]()],
                "serverInfo": ["name": "aegisdocs-mcp", "version": "1.2.0"]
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
            sendResult(id: id, result: executeTool(name: name, args: args))
        default:
            if id != nil {
                sendError(id: id, code: -32601, message: "Method not found: \(method)")
            }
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
                        "kind": ["type": "string", "enum": ["url", "snippet", "cheatSheet"]],
                        "category": ["type": "string"],
                        "urlString": ["type": "string"],
                        "code": ["type": "string"],
                        "language": ["type": "string"],
                        "notesMarkdown": ["type": "string"],
                        "tags": ["type": "array", "items": ["type": "string"]]
                    ],
                    "required": ["title", "kind", "category"]
                ]
            ],
            [
                "name": "delete_doc_item",
                "description": "Delete a documentation item from AegisDocs by id.",
                "inputSchema": [
                    "type": "object",
                    "properties": ["id": ["type": "string"]],
                    "required": ["id"]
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
                isFavorite: false,
                hasOfflineArchive: false,
                createdAt: now,
                updatedAt: now
            )
            var docs = storage.loadDocs()
            docs.insert(item, at: 0)
            do {
                try storage.saveDocs(docs)
                return toolTextResult("Added '\(item.title)' (\(item.kind)) to AegisDocs.")
            } catch {
                return toolTextResult("Failed to save doc item: \(error.localizedDescription)", isError: true)
            }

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

        default:
            return toolTextResult("Unknown tool: \(name)", isError: true)
        }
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
