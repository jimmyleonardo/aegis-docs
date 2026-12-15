import Foundation
import NaturalLanguage
final class AegisDocsMCPServer {
    let storage = MCPStorage()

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

    func toolTextResult(_ text: String, isError: Bool = false) -> [String: Any] {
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

    // MARK: - Tool Execution

    func executeTool(name: String, args: [String: Any]) -> [String: Any] {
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

        default:
            if let result = executeKnowledgeTool(name: name, args: args) { return result }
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
