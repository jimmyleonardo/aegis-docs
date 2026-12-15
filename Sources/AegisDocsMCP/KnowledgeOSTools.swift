import Foundation

// Knowledge OS tools for AI agents: RAG retrieval, self-healing queue, work items and telemetry.
// These read and write the same JSON side files as the AegisDocs app (see PLANNING.md → Architecture notes).
extension AegisDocsMCPServer {

    func knowledgeToolDefinitions() -> [[String: Any]] {
        [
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

    /// Returns nil when `name` is not a Knowledge OS tool.
    func executeKnowledgeTool(name: String, args: [String: Any]) -> [String: Any]? {
        switch name {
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
            return nil
        }
    }

    // MARK: - Telemetry & work items (shared with the app's Knowledge OS)

    func logTelemetry(tool: String, started: Date, isError: Bool) {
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

    var workItemsURL: URL { storage.dirURL.appendingPathComponent("work_items.json") }

    func loadWorkItems() -> [[String: Any]] {
        guard let data = try? Data(contentsOf: workItemsURL),
              let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        return list
    }

    func saveWorkItems(_ list: [[String: Any]]) throws {
        let data = try JSONSerialization.data(withJSONObject: list, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: workItemsURL, options: .atomic)
    }

    func logEntry(_ message: String, status: String? = nil, testsPassed: Bool? = nil) -> [String: Any] {
        var e: [String: Any] = ["id": UUID().uuidString, "date": ISO8601DateFormatter().string(from: Date()), "source": "mcp", "message": message]
        if let status { e["status"] = status }
        if let testsPassed { e["testsPassed"] = testsPassed }
        return e
    }

    func findWorkItemIndex(_ ref: String, in list: [[String: Any]]) -> Int? {
        let r = ref.lowercased()
        return list.firstIndex { ($0["id"] as? String)?.lowercased() == r }
            ?? list.firstIndex { ($0["title"] as? String)?.lowercased() == r }
            ?? list.firstIndex { ($0["title"] as? String)?.lowercased().contains(r) == true }
    }

    func priorityRank(_ item: [String: Any]) -> Int { Int((item["priority"] as? String ?? "P2").dropFirst()) ?? 2 }

    func describeWorkItem(_ w: [String: Any], all: [[String: Any]]) -> String {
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
}
