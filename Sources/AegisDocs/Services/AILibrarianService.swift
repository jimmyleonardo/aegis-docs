import Foundation
import Observation
import Security

enum AIProviderKind: String, Codable, CaseIterable, Identifiable {
    case offlineBuiltIn = "Built-in Offline (Free)"
    case ollama = "Ollama (Local)"
    case openai = "OpenAI"
    case anthropic = "Anthropic"
    case deepseek = "DeepSeek"
    case groq = "Groq"

    var id: String { rawValue }

    var defaultModel: String {
        switch self {
        case .offlineBuiltIn: return "Apple NaturalLanguage"
        case .ollama: return "llama3.2"
        case .openai: return "gpt-4o-mini"
        case .anthropic: return "claude-3-5-sonnet-latest"
        case .deepseek: return "deepseek-chat"
        case .groq: return "llama-3.3-70b-versatile"
        }
    }

    var defaultBaseURL: String {
        switch self {
        case .offlineBuiltIn: return "local://on-device"
        case .ollama: return "http://localhost:11434/api/chat"
        case .openai: return "https://api.openai.com/v1/chat/completions"
        case .anthropic: return "https://api.anthropic.com/v1/messages"
        case .deepseek: return "https://api.deepseek.com/chat/completions"
        case .groq: return "https://api.groq.com/openai/v1/chat/completions"
        }
    }

    var requiresAPIKey: Bool {
        self != .offlineBuiltIn && self != .ollama
    }
}

struct ProposedDocEdit: Identifiable, Equatable {
    let id = UUID()
    let targetDocID: UUID? // nil = create new note
    let title: String
    let proposedMarkdown: String
    var status: ApprovalStatus = .pending

    enum ApprovalStatus: Equatable {
        case pending, approved, rejected
    }
}

struct LibrarianMessage: Identifiable, Equatable {
    let id = UUID()
    let isUser: Bool
    let text: String
    let citedDocTitles: [String]
    var proposedEdit: ProposedDocEdit?
    let timestamp = Date()
}

/// Secure macOS Keychain storage for BYOK AI API keys (never stored in plain JSON).
enum AegisKeychain {
    private static let service = "com.jimmyleonardo.AegisDocs.ai"

    static func save(key: String, for provider: AIProviderKind) {
        let account = provider.rawValue
        let data = Data(key.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        guard !key.isEmpty else { return }
        var attrs = query
        attrs[kSecValueData as String] = data
        SecItemAdd(attrs as CFDictionary, nil)
    }

    static func load(for provider: AIProviderKind) -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: provider.rawValue,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let str = String(data: data, encoding: .utf8) else {
            return ""
        }
        return str
    }
}

@Observable
@MainActor
final class AILibrarianService {
    var provider: AIProviderKind {
        didSet {
            UserDefaults.standard.set(provider.rawValue, forKey: "AegisDocs.ai.provider")
            modelName = UserDefaults.standard.string(forKey: "AegisDocs.ai.model.\(provider.rawValue)") ?? provider.defaultModel
        }
    }

    var modelName: String {
        didSet {
            UserDefaults.standard.set(modelName, forKey: "AegisDocs.ai.model.\(provider.rawValue)")
        }
    }

    var ollamaHost: String {
        didSet {
            UserDefaults.standard.set(ollamaHost, forKey: "AegisDocs.ai.ollamaHost")
        }
    }

    var messages: [LibrarianMessage] = []
    var isThinking: Bool = false
    var errorMessage: String?

    init() {
        let savedProv = UserDefaults.standard.string(forKey: "AegisDocs.ai.provider")
            .flatMap(AIProviderKind.init(rawValue:)) ?? .offlineBuiltIn
        self.provider = savedProv
        self.modelName = UserDefaults.standard.string(forKey: "AegisDocs.ai.model.\(savedProv.rawValue)") ?? savedProv.defaultModel
        self.ollamaHost = UserDefaults.standard.string(forKey: "AegisDocs.ai.ollamaHost") ?? "http://localhost:11434"
    }

    func send(prompt: String, store: DocStore, activeDoc: DocItem?) async {
        let clean = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, !isThinking else { return }
        errorMessage = nil

        messages.append(LibrarianMessage(isUser: true, text: clean, citedDocTitles: [], proposedEdit: nil))
        isThinking = true
        defer { isThinking = false }

        // Gather top relevant docs from Library as RAG context
        let contextDocs = selectRelevantDocs(for: clean, items: store.items, activeDoc: activeDoc)
        let citedTitles = contextDocs.map(\.title)

        // Built-in 0-Setup Offline Librarian (Apple NaturalLanguage + SemanticEngine)
        if provider == .offlineBuiltIn {
            let (replyText, proposed) = runOfflineLibrarian(
                prompt: clean,
                store: store,
                contextDocs: contextDocs,
                activeDoc: activeDoc
            )
            messages.append(LibrarianMessage(
                isUser: false,
                text: replyText,
                citedDocTitles: citedTitles,
                proposedEdit: proposed
            ))
            return
        }

        let systemPrompt = buildSystemPrompt(contextDocs: contextDocs, activeDoc: activeDoc)

        do {
            let rawReply = try await callProvider(systemPrompt: systemPrompt, userPrompt: clean)
            let (displayText, proposed) = parseProposedEdit(from: rawReply, activeDoc: activeDoc)
            messages.append(LibrarianMessage(
                isUser: false,
                text: displayText,
                citedDocTitles: citedTitles,
                proposedEdit: proposed
            ))
        } catch {
            errorMessage = error.localizedDescription
            messages.append(LibrarianMessage(
                isUser: false,
                text: "Could not reach \(provider.rawValue): \(error.localizedDescription)\n\nTip: For free local AI, install & run Ollama (`ollama run \(modelName)`), or add an API key in Settings → AI Librarian.",
                citedDocTitles: [],
                proposedEdit: nil
            ))
        }
    }

    private func selectRelevantDocs(for query: String, items: [DocItem], activeDoc: DocItem?) -> [DocItem] {
        var chosen: [DocItem] = []
        var seen = Set<UUID>()
        if let activeDoc {
            chosen.append(activeDoc)
            seen.insert(activeDoc.id)
        }
        let tokens = query.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init).filter { $0.count >= 3 }
        let scored: [(DocItem, Int)] = items.compactMap { doc in
            guard !seen.contains(doc.id) else { return nil }
            let hay = (doc.title + " " + doc.subtitle + " " + doc.tags.joined(separator: " ") + " " + doc.notesMarkdown.prefix(800)).lowercased()
            let hits = tokens.reduce(0) { $0 + (hay.contains($1) ? 1 : 0) }
            return (doc, hits)
        }.sorted { $0.1 > $1.1 }

        for (doc, _) in scored.prefix(5) {
            chosen.append(doc)
        }
        return chosen
    }

    private func buildSystemPrompt(contextDocs: [DocItem], activeDoc: DocItem?) -> String {
        var s = """
        You are the AegisDocs AI Librarian — a calm, concise assistant operating inside the user's local-first knowledge library.
        Answer using the provided library context and cite doc titles in [[Title]] format.
        If the user asks you to CREATE a new note or UPDATE the currently open note, include ONE fenced block at the end of your reply:
        ```aegis-proposal
        TITLE: <Note Title>
        MODE: <update_active | create_new>
        ---
        <Full Markdown Content>
        ```
        The app will ask the user to Approve or Reject before touching any file.

        """
        if let activeDoc {
            s += "\nCURRENTLY OPEN NOTE: \"\(activeDoc.title)\"\n"
        }
        s += "\nLIBRARY CONTEXT (\(contextDocs.count) docs):\n"
        for doc in contextDocs {
            s += "\n--- DOC: \(doc.title) [\(doc.kind.displayName)] ---\n"
            s += String(doc.notesMarkdown.prefix(1600)) + "\n"
            if !doc.code.isEmpty {
                s += "Code (\(doc.language)):\n\(String(doc.code.prefix(800)))\n"
            }
        }
        return s
    }

    private func parseProposedEdit(from reply: String, activeDoc: DocItem?) -> (String, ProposedDocEdit?) {
        guard let startRange = reply.range(of: "```aegis-proposal"),
              let endRange = reply.range(of: "```", range: startRange.upperBound..<reply.endIndex) else {
            return (reply, nil)
        }
        let block = String(reply[startRange.upperBound..<endRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = block.components(separatedBy: "\n---\n")
        guard parts.count >= 2 else { return (reply, nil) }

        let headerLines = parts[0].components(separatedBy: "\n")
        var title = activeDoc?.title ?? "AI Draft Note"
        var isUpdate = false
        for l in headerLines {
            if l.uppercased().hasPrefix("TITLE:") {
                title = l.dropFirst(6).trimmingCharacters(in: .whitespaces)
            } else if l.uppercased().hasPrefix("MODE:") {
                isUpdate = l.lowercased().contains("update_active")
            }
        }
        let content = parts.dropFirst().joined(separator: "\n---\n").trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanDisplay = reply.replacingCharacters(in: startRange.lowerBound..<endRange.upperBound, with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        let proposal = ProposedDocEdit(
            targetDocID: isUpdate ? activeDoc?.id : nil,
            title: title.isEmpty ? "AI Draft Note" : title,
            proposedMarkdown: content
        )
        return (cleanDisplay.isEmpty ? "I drafted a proposed change below for your approval:" : cleanDisplay, proposal)
    }

    // MARK: - Built-in 0-Setup Offline Librarian (Apple NaturalLanguage + SemanticEngine)

    private func runOfflineLibrarian(
        prompt: String,
        store: DocStore,
        contextDocs: [DocItem],
        activeDoc: DocItem?
    ) -> (String, ProposedDocEdit?) {
        let lower = prompt.lowercased()
        let snapshot = store.buildGraphSnapshot(includeSharedTags: false)

        // 1. Draft / Create a new note or Mermaid diagram
        if lower.contains("draft") || lower.contains("create") || lower.contains("buat") || lower.contains("new note") || lower.contains("mermaid") {
            let topic = extractTopic(from: prompt)
            let relatedLinks = contextDocs.prefix(4).map { "- [[\($0.title)]]" }.joined(separator: "\n")
            let includeDiagram = lower.contains("diagram") || lower.contains("mermaid") || lower.contains("architect") || lower.contains("flow")
            var md = """
            # \(topic)

            > [!NOTE] Drafted offline by **AegisDocs Built-in Librarian** (Apple NaturalLanguage).

            ## Overview
            Define the core purpose, constraints, and key decisions for **\(topic)**.

            """
            if includeDiagram {
                md += """
                ## Architecture Flow

                ```mermaid
                graph LR
                  Client[Client] --> Core[\(topic)]
                  Core --> Store[(Storage / Cache)]
                  Core --> MCP[AegisDocs MCP]
                ```

                """
            }
            md += """
            ## Action Checklist
            - [ ] Outline requirements and edge cases
            - [ ] Link related docs and code snippets
            - [ ] Pin source code file for Git freshness tracking

            """
            if !relatedLinks.isEmpty {
                md += "## Related Library Docs\n\(relatedLinks)\n"
            }
            let proposal = ProposedDocEdit(targetDocID: nil, title: topic, proposedMarkdown: md)
            return ("I drafted a structured note for **\(topic)**\(includeDiagram ? " with a Mermaid diagram" : "") grounded in your Library. Review and click **Approve & Apply** below to save it.", proposal)
        }

        // 2. Find gaps / missing links / suggest improvements for active note or library
        if lower.contains("gap") || lower.contains("link") || lower.contains("improve") || lower.contains("health") || lower.contains("kurang") {
            let health = LivingLibraryEngine.evaluateHealth(items: store.items, snapshot: snapshot, checkGit: false)
            var out = "### Library & Note Analysis (Offline)\n"
            out += "- **Health Score:** \(health.healthScore)% (\(health.connectedDocs)/\(health.totalDocs) connected)\n"
            if let doc = activeDoc {
                let unlinked = LivingLibraryEngine.findUnlinkedMentions(for: doc, in: snapshot)
                let suggestions = KnowledgeGraphEngine.suggestLinks(for: KnowledgeNodeID.doc(doc.id), in: snapshot, limit: 4)
                out += "- **Active Note:** [[\(doc.title)]]\n"
                if !unlinked.isEmpty {
                    out += "- **Unlinked Mentions Found:** " + unlinked.prefix(4).map { "[[\($0.targetTitle)]]" }.joined(separator: ", ") + "\n"
                }
                if !suggestions.isEmpty {
                    let titles = suggestions.compactMap { snapshot.nodesByID[$0.targetID]?.title }
                    out += "- **Suggested Connections:** " + titles.map { "[[\($0)]]" }.joined(separator: ", ") + "\n"
                    // Propose appending suggested links to active note
                    let linkBlock = "\n\n## Related Docs\n" + titles.map { "- [[\($0)]]" }.joined(separator: "\n")
                    let proposal = ProposedDocEdit(
                        targetDocID: doc.id,
                        title: doc.title,
                        proposedMarkdown: doc.notesMarkdown + linkBlock
                    )
                    return (out + "\nI prepared an update to append these `[[WikiLinks]]` to **\(doc.title)**.", proposal)
                }
            }
            if !health.orphanNodes.isEmpty {
                out += "- **Unconnected Orphans (\(health.orphanNodes.count)):** " + health.orphanNodes.prefix(5).map { "[[\($0.title)]]" }.joined(separator: ", ")
            } else {
                out += "- Great job — no orphan notes detected!"
            }
            return (out, nil)
        }

        // 3. Summarize Library / Key Themes
        if lower.contains("summar") || lower.contains("ringkas") || lower.contains("overview") || lower.contains("theme") {
            if store.items.isEmpty {
                return ("Your Library is currently empty. Create your first note with **⌘N** or scan a local repo via **Settings → Tools & Hub**, then ask me again!", nil)
            }
            let byFolder = Dictionary(grouping: store.items) { ($0.folderName?.isEmpty == false) ? $0.folderName! : $0.category.rawValue }
            let topFolders = byFolder.sorted { $0.value.count > $1.value.count }.prefix(5)
            var out = "### Library Summary (\(store.items.count) docs • \(snapshot.clusters.count) clusters)\n\n"
            for (folder, docs) in topFolders {
                out += "**\(folder)** (\(docs.count)): " + docs.prefix(3).map { "[[\($0.title)]]" }.joined(separator: ", ") + "\n"
            }
            let recent = store.items.sorted { $0.updatedAt > $1.updatedAt }.prefix(3)
            out += "\n**Recently Updated:** " + recent.map { "[[\($0.title)]]" }.joined(separator: ", ")
            return (out, nil)
        }

        // 4. Semantic Q&A Retrieval across matching docs (Apple NaturalLanguage + keyword match)
        guard !contextDocs.isEmpty else {
            return ("I couldn't find matching notes in your Library yet. Try creating a note with **⌘N**, or ask me to **\"Draft a new note about <topic>\"**.", nil)
        }

        var excerpts: [(title: String, line: String, score: Double)] = []
        for doc in contextDocs {
            let lines = doc.notesMarkdown.components(separatedBy: "\n")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { $0.count > 20 && !$0.hasPrefix("```") }
            for line in lines.prefix(40) {
                let sim = SemanticEngine.similarity(between: prompt, and: line)
                if sim > 0.14 {
                    excerpts.append((doc.title, String(line.prefix(200)), sim))
                }
            }
        }
        excerpts.sort { $0.score > $1.score }

        var answer = "Here is what I found in your Library:\n\n"
        if !excerpts.isEmpty {
            for ex in excerpts.prefix(4) {
                answer += "• **From [[\(ex.title)]]:** \(ex.line)\n"
            }
        } else {
            for doc in contextDocs.prefix(3) {
                let preview = doc.subtitle.isEmpty ? String(doc.notesMarkdown.prefix(140)).replacingOccurrences(of: "\n", with: " ") : doc.subtitle
                answer += "• **[[\(doc.title)]]:** \(preview)\n"
            }
        }
        answer += "\n*Running 100% locally via Built-in Offline Librarian (Apple NaturalLanguage).*"
        return (answer, nil)
    }

    private func extractTopic(from prompt: String) -> String {
        let triggers = ["about ", "tentang ", "for ", "untuk ", "titled "]
        for t in triggers {
            if let r = prompt.range(of: t, options: .caseInsensitive) {
                let tail = String(prompt[r.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !tail.isEmpty { return String(tail.prefix(60)).capitalized }
            }
        }
        return "Architecture Note"
    }

    private func callProvider(systemPrompt: String, userPrompt: String) async throws -> String {
        if provider == .offlineBuiltIn { return "" }
        let apiKey = AegisKeychain.load(for: provider)
        if provider.requiresAPIKey && apiKey.isEmpty {
            throw NSError(domain: "AILibrarian", code: 401, userInfo: [
                NSLocalizedDescriptionKey: "No API key saved for \(provider.rawValue). Add it in Settings → AI Librarian or switch to Ollama (Local)."
            ])
        }

        switch provider {
        case .offlineBuiltIn:
            return ""
        case .ollama:
            let base = ollamaHost.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            guard let url = URL(string: "\(base)/api/chat") else {
                throw NSError(domain: "AILibrarian", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid Ollama URL"])
            }
            var req = URLRequest(url: url, timeoutInterval: 60)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            let body: [String: Any] = [
                "model": modelName,
                "stream": false,
                "messages": [
                    ["role": "system", "content": systemPrompt],
                    ["role": "user", "content": userPrompt]
                ]
            ]
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
            let (data, _) = try await URLSession.shared.data(for: req)
            let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            if let msg = (obj?["message"] as? [String: Any])?["content"] as? String {
                return msg
            }
            if let err = obj?["error"] as? String {
                throw NSError(domain: "AILibrarian", code: 500, userInfo: [NSLocalizedDescriptionKey: err])
            }
            throw NSError(domain: "AILibrarian", code: 500, userInfo: [NSLocalizedDescriptionKey: "Unexpected Ollama response"])

        case .anthropic:
            guard let url = URL(string: provider.defaultBaseURL) else {
                throw NSError(domain: "AILibrarian", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid Anthropic URL"])
            }
            var req = URLRequest(url: url, timeoutInterval: 60)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue(apiKey, forHTTPHeaderField: "x-api-key")
            req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
            let body: [String: Any] = [
                "model": modelName,
                "max_tokens": 1400,
                "system": systemPrompt,
                "messages": [["role": "user", "content": userPrompt]]
            ]
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
            let (data, _) = try await URLSession.shared.data(for: req)
            let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            if let content = obj?["content"] as? [[String: Any]], let txt = content.first?["text"] as? String {
                return txt
            }
            let errMsg = (obj?["error"] as? [String: Any])?["message"] as? String ?? "Unexpected Anthropic response"
            throw NSError(domain: "AILibrarian", code: 500, userInfo: [NSLocalizedDescriptionKey: errMsg])

        case .openai, .deepseek, .groq:
            guard let url = URL(string: provider.defaultBaseURL) else {
                throw NSError(domain: "AILibrarian", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid API URL"])
            }
            var req = URLRequest(url: url, timeoutInterval: 60)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
            let body: [String: Any] = [
                "model": modelName,
                "messages": [
                    ["role": "system", "content": systemPrompt],
                    ["role": "user", "content": userPrompt]
                ]
            ]
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
            let (data, _) = try await URLSession.shared.data(for: req)
            let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            if let choices = obj?["choices"] as? [[String: Any]],
               let msg = choices.first?["message"] as? [String: Any],
               let txt = msg["content"] as? String {
                return txt
            }
            let errMsg = (obj?["error"] as? [String: Any])?["message"] as? String ?? "Unexpected API response"
            throw NSError(domain: "AILibrarian", code: 500, userInfo: [NSLocalizedDescriptionKey: errMsg])
        }
    }
}
