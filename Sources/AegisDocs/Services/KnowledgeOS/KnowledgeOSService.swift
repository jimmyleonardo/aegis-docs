import AppKit
import Foundation
import Observation

/// Coordinates the Knowledge OS: Markdown vault, RAG index, self-healing queue, and Ask Library.
@Observable
@MainActor
final class KnowledgeOS {
    static let shared = KnowledgeOS()

    // MARK: Settings

    var healMode: HealMode {
        didSet { defaults.set(healMode.rawValue, forKey: "KOS.healMode") }
    }
    var embeddingProvider: EmbeddingProviderKind {
        didSet {
            defaults.set(embeddingProvider.rawValue, forKey: "KOS.embedProvider")
            embeddingModel = defaults.string(forKey: "KOS.embedModel.\(embeddingProvider.rawValue)") ?? embeddingProvider.defaultModel
        }
    }
    var embeddingModel: String {
        didSet { defaults.set(embeddingModel, forKey: "KOS.embedModel.\(embeddingProvider.rawValue)") }
    }
    var ollamaHost: String {
        didSet { defaults.set(ollamaHost, forKey: "KOS.ollamaHost") }
    }
    var vaultEnabled: Bool {
        didSet { defaults.set(vaultEnabled, forKey: "KOS.vaultEnabled") }
    }
    var customVaultPath: String? {
        didSet { defaults.set(customVaultPath, forKey: "KOS.vaultPath") }
    }
    /// Blocks every hosted model (chat, embeddings, rerank); only on-device and Ollama are used.
    var localOnly: Bool {
        didSet { defaults.set(localOnly, forKey: "KOS.localOnly") }
    }
    /// Redact secrets and PII before text is sent to a hosted model.
    var redactSecrets: Bool {
        didSet { defaults.set(redactSecrets, forKey: "KOS.redactSecrets") }
    }
    var retrievalConfig: RetrievalConfig {
        didSet { if let d = try? JSONEncoder().encode(retrievalConfig) { defaults.set(d, forKey: "KOS.retrievalConfig") } }
    }
    var contextualRetrieval: Bool {
        didSet { defaults.set(contextualRetrieval, forKey: "KOS.contextual") }
    }
    var collabMode: CollaborationMode {
        didSet { defaults.set(collabMode.rawValue, forKey: "KOS.collabMode") }
    }
    var gitRemoteURL: String {
        didSet { defaults.set(gitRemoteURL, forKey: "KOS.gitRemote") }
    }
    var autoSync: Bool {
        didSet { defaults.set(autoSync, forKey: "KOS.autoSync") }
    }
    var authorName: String {
        didSet { defaults.set(authorName, forKey: "KOS.authorName") }
    }
    /// Also index source code of repositories mapped in Architecture.
    var indexCode: Bool {
        didSet { defaults.set(indexCode, forKey: "KOS.indexCode") }
    }

    // MARK: State

    var proposals: [HealProposal] = []
    var activity: [KnowledgeActivity] = []
    var index: KnowledgeIndexFile?
    var isIndexing = false
    var indexProgress: Double = 0
    var indexError: String?
    var isScanning = false
    var lastScanAt: Date?
    var askMessages: [AskMessage] = []
    var isAsking = false
    var generatingProposalIDs: Set<UUID> = []

    // Evals
    var evalRuns: [EvalRun] = []
    var isRunningEval = false
    var evalProgress: Double = 0
    var evalError: String?
    var customDataset: EvalDataset?

    // Work items
    var workItems: [WorkItem] = []
    var busyWorkItemIDs: Set<UUID> = []

    // Telemetry
    var telemetry: [TelemetryEvent] = []

    // Collaboration
    var isSyncing = false
    var lastSyncAt: Date?
    var syncStatus: String = ""
    var syncFailed = false
    var syncTask: Task<Void, Never>?

    var pendingProposals: [HealProposal] { proposals.filter { $0.status == .pending } }

    var healthScore: Int {
        guard let store else { return 100 }
        let total = max(1, store.items.count)
        let weighted = pendingProposals.reduce(0.0) { acc, p in
            switch p.kind {
            case .brokenLink, .drift: return acc + 1.0
            case .duplicate, .external, .conflict: return acc + 0.7
            case .stale: return acc + 0.4
            case .unlinkedMention, .learnedLink: return acc + 0.15
            }
        }
        return max(0, min(100, Int((1 - weighted / Double(total)) * 100)))
    }

    // MARK: Internals

    private let defaults = UserDefaults.standard
    weak var store: DocStore?
    private var schedulerTask: Task<Void, Never>?
    private var exportTask: Task<Void, Never>?
    private var indexTask: Task<Void, Never>?
    private var queueFileModDate: Date?
    var rejectedKeys: Set<String> = []
    var workItemsFileModDate: Date?
    private let encoder: JSONEncoder = {
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.outputFormatting = [.prettyPrinted]; return e
    }()
    private let decoder: JSONDecoder = {
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d
    }()

    private init() {
        let d = UserDefaults.standard
        healMode = HealMode(rawValue: d.string(forKey: "KOS.healMode") ?? "") ?? .review
        let prov = EmbeddingProviderKind(rawValue: d.string(forKey: "KOS.embedProvider") ?? "") ?? .onDevice
        embeddingProvider = prov
        embeddingModel = d.string(forKey: "KOS.embedModel.\(prov.rawValue)") ?? prov.defaultModel
        ollamaHost = d.string(forKey: "KOS.ollamaHost") ?? "http://localhost:11434"
        vaultEnabled = d.object(forKey: "KOS.vaultEnabled") as? Bool ?? true
        customVaultPath = d.string(forKey: "KOS.vaultPath")
        localOnly = d.bool(forKey: "KOS.localOnly")
        redactSecrets = d.object(forKey: "KOS.redactSecrets") as? Bool ?? true
        retrievalConfig = (d.data(forKey: "KOS.retrievalConfig")).flatMap { try? JSONDecoder().decode(RetrievalConfig.self, from: $0) } ?? .production
        contextualRetrieval = d.object(forKey: "KOS.contextual") as? Bool ?? true
        indexCode = d.bool(forKey: "KOS.indexCode")
        collabMode = CollaborationMode(rawValue: d.string(forKey: "KOS.collabMode") ?? "") ?? .off
        gitRemoteURL = d.string(forKey: "KOS.gitRemote") ?? ""
        autoSync = d.object(forKey: "KOS.autoSync") as? Bool ?? true
        authorName = d.string(forKey: "KOS.authorName") ?? NSFullUserName()
    }

    // MARK: Paths

    var baseDir: URL? { store?.appSupportDir }
    var telemetryURL: URL? { baseDir?.appendingPathComponent("telemetry.jsonl") }
    var evalRunsURL: URL? { baseDir?.appendingPathComponent("eval_runs.json") }
    var evalDatasetURL: URL? { baseDir?.appendingPathComponent("eval_dataset.json") }
    var workItemsURL: URL? { baseDir?.appendingPathComponent("work_items.json") }
    var indexURL: URL? { baseDir?.appendingPathComponent("knowledge_index.json") }
    var queueURL: URL? { baseDir?.appendingPathComponent("heal_queue.json") }
    var activityURL: URL? { baseDir?.appendingPathComponent("knowledge_activity.json") }
    var vaultURL: URL? {
        if let p = customVaultPath, !p.isEmpty { return URL(fileURLWithPath: p, isDirectory: true) }
        return baseDir?.appendingPathComponent("Vault", isDirectory: true)
    }

    // MARK: Lifecycle

    func start(store: DocStore) {
        guard self.store == nil else { return }
        self.store = store
        loadQueue()
        loadActivity()
        loadIndex()
        loadEngineeringState()
        startSyncLoop()
        schedulerTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            while !Task.isCancelled {
                await self?.tick()
                try? await Task.sleep(for: .seconds(600))
            }
        }
    }

    /// One maintenance pass: import vault edits, refresh the index, detect issues, auto-heal.
    func tick() async {
        importFromVault()
        exportVaultNow()
        reloadQueueIfChangedOnDisk()
        reloadWorkItemsIfChangedOnDisk()
        exportWorkItemsToVault()
        await rebuildIndex(silent: true)
        await scan()
    }

    // MARK: Vault

    func scheduleVaultExport() {
        guard vaultEnabled else { return }
        exportTask?.cancel()
        exportTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            self?.exportVaultNow()
        }
    }

    func exportVaultNow() {
        guard vaultEnabled, let store, !store.libraryLoadFailed, let root = vaultURL else { return }
        let items = store.items
        let known = knownVaultIDs
        let map = localPathMapURL
        Task.detached(priority: .utility) {
            MarkdownVault.export(items: items, to: root, knownIDs: known, mapURL: map)
        }
    }

    /// Synchronous export used by sync flows, so files are on disk before committing.
    func exportVaultBlocking() {
        guard vaultEnabled, let store, !store.libraryLoadFailed, let root = vaultURL else { return }
        MarkdownVault.export(items: store.items, to: root, knownIDs: knownVaultIDs, mapURL: localPathMapURL)
    }

    /// Per-machine file path map (kept outside the vault so it is never shared).
    var localPathMapURL: URL? {
        guard let store, let root = vaultURL else { return nil }
        return store.localAppSupportDir.appendingPathComponent("vault_paths_\(MarkdownText.sha(root.standardizedFileURL.path)).json")
    }

    // MARK: Known vault ids (per machine, never synced)

    private var knownIDsURL: URL? {
        guard let store, let root = vaultURL else { return nil }
        return store.localAppSupportDir.appendingPathComponent("vault_state_\(MarkdownText.sha(root.standardizedFileURL.path)).json")
    }

    var knownVaultIDs: Set<UUID> {
        guard let url = knownIDsURL, let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([UUID].self, from: data) else { return [] }
        return Set(list)
    }

    private func saveKnownVaultIDs(_ ids: Set<UUID>) {
        guard let url = knownIDsURL, let data = try? JSONEncoder().encode(Array(ids)) else { return }
        try? data.write(to: url, options: .atomic)
    }

    /// Pulls edits, new docs, deletions and conflicts from the vault (local edits, Obsidian, or collaborators).
    @discardableResult
    func importFromVault() -> Int {
        guard vaultEnabled, let store, !store.libraryLoadFailed, let root = vaultURL,
              FileManager.default.fileExists(atPath: root.path) else { return 0 }
        let known = knownVaultIDs
        let result = MarkdownVault.scanForChanges(items: store.items, root: root, knownIDs: known)
        for item in result.updated { store.update(item) }
        for created in result.created {
            store.add(created.item, openImmediately: false)
            if created.removeFile { try? FileManager.default.removeItem(at: created.file) }
        }

        // Deletions by collaborators, with a brake: a vault that suddenly lost most files is more likely
        // unavailable (unmounted, not yet downloaded) than intentionally emptied.
        var deleted = 0
        let massDeletion = known.count >= 6 && Double(result.deletedIDs.count) / Double(known.count) > 0.5
        if massDeletion {
            log("exclamationmark.triangle", "vault", "Skipped \(result.deletedIDs.count) deletions: most vault files are missing. Is the shared folder available?")
        } else {
            for id in result.deletedIDs {
                if let item = store.items.first(where: { $0.id == id }) { store.delete(item); deleted += 1 }
            }
        }

        // Ask iCloud to fetch placeholders; deletions are re-evaluated once they are downloaded.
        for placeholder in result.pendingDownloads { try? FileManager.default.startDownloadingUbiquitousItem(at: placeholder) }

        // Duplicate files for one doc become reviewable conflicts; the duplicate file is then removed.
        for c in result.conflicts {
            guard let current = store.items.first(where: { $0.id == c.id }) else { continue }
            proposals.append(HealProposal(
                kind: .conflict, strategy: .replaceAll, docID: c.id, docTitle: current.title,
                summary: "Two versions of \"\(current.title)\"",
                detail: "The same doc was edited in two places (\(c.file.lastPathComponent)). Apply to use the other version; Dismiss keeps yours. Both stay in version history.",
                before: current.notesMarkdown, after: c.body, confidence: 0.5, isSafe: false, source: "sync"))
            try? FileManager.default.removeItem(at: c.file)
        }
        if !result.conflicts.isEmpty { trimAndSaveQueue() }

        // While files are still downloading, keep the previous known set so nothing is forgotten.
        saveKnownVaultIDs(result.pendingDownloads.isEmpty
                          ? result.presentIDs.union(result.created.map(\.item.id))
                          : known.union(result.presentIDs).union(result.created.map(\.item.id)))
        let n = result.updated.count + result.created.count + deleted + result.conflicts.count
        if n > 0 {
            var parts: [String] = []
            if !result.updated.isEmpty { parts.append("\(result.updated.count) edited") }
            if !result.created.isEmpty { parts.append("\(result.created.count) new") }
            if deleted > 0 { parts.append("\(deleted) deleted") }
            if !result.conflicts.isEmpty { parts.append("\(result.conflicts.count) conflict\(result.conflicts.count == 1 ? "" : "s")") }
            log("square.and.arrow.down", "vault", "From the vault: " + parts.joined(separator: ", "))
            exportVaultNow()
        }
        return n
    }

    func revealVault() {
        guard let url = vaultURL else { return }
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        exportVaultNow()
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func chooseVaultFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Use as Vault"
        if panel.runModal() == .OK, let url = panel.url {
            customVaultPath = url.path
            importFromVault()
            exportVaultNow()
            log("folder", "vault", "Vault moved to \(url.path)")
        }
    }

    // MARK: Index

    var effectiveEmbeddingProvider: EmbeddingProviderKind {
        localOnly && embeddingProvider.needsAPIKey ? .onDevice : embeddingProvider
    }

    var embedder: Embedder {
        let kind = effectiveEmbeddingProvider
        return Embedder(kind: kind, model: kind == embeddingProvider ? embeddingModel : kind.defaultModel, ollamaHost: ollamaHost,
                        apiKey: kind.needsAPIKey ? EmbeddingKeychain.load(for: kind) : "",
                        redactSecrets: redactSecrets)
    }

    private func loadIndex() {
        guard let url = indexURL, let data = try? Data(contentsOf: url) else { return }
        index = try? decoder.decode(KnowledgeIndexFile.self, from: data)
    }

    func rebuildIndex(silent: Bool = false, full: Bool = false) async {
        guard let store, !isIndexing else { return }
        isIndexing = true
        indexProgress = 0
        indexError = nil
        var sources = KnowledgeIndexer.sources(items: store.items, localFiles: store.localFiles)
        if indexCode {
            let repos = (defaults.string(forKey: "KOS.arch.recentRepos") ?? "").split(separator: "\n").map(String.init)
                .filter { FileManager.default.fileExists(atPath: $0) }
            let repoList = Array(repos.prefix(3))
            sources += await Task.detached(priority: .utility) { KnowledgeIndexer.codeSources(repoPaths: repoList) }.value
        }
        let previous = full || index?.contextual != contextualRetrieval ? nil : index
        let embedder = self.embedder
        let contextual = contextualRetrieval
        let url = indexURL
        do {
            let built = try await Task.detached(priority: .utility) {
                try await KnowledgeIndexer.build(sources: sources, previous: previous, embedder: embedder, contextual: contextual) { p in
                    Task { @MainActor in KnowledgeOS.shared.indexProgress = p }
                }
            }.value
            index = built
            if let url {
                let enc = encoder
                Task.detached(priority: .utility) {
                    if let data = try? enc.encode(built) { try? data.write(to: url, options: .atomic) }
                    // Vector-free copy for the MCP server (fast to load).
                    let lite: [[String: Any]] = built.chunks.map { c in
                        var d: [String: Any] = ["id": c.id, "title": c.title, "heading": c.heading, "text": c.text]
                        if let id = c.docID { d["docID"] = id.uuidString }
                        if let p = c.sourcePath { d["sourcePath"] = p }
                        return d
                    }
                    if let data = try? JSONSerialization.data(withJSONObject: lite) {
                        try? data.write(to: url.deletingLastPathComponent().appendingPathComponent("knowledge_chunks.json"), options: .atomic)
                    }
                }
            }
            if !silent { log("cylinder.split.1x2", "index", "Indexed \(built.chunks.count) chunks with \(embedder.kind.rawValue)") }
        } catch {
            indexError = error.localizedDescription
            log("exclamationmark.triangle", "index", "Indexing failed: \(error.localizedDescription)")
        }
        isIndexing = false
    }

    func search(_ query: String, limit: Int = 8) async -> [KnowledgeSearchHit] {
        guard let index, let store else { return [] }
        let t0 = Date()
        let embedder = self.embedder
        let qv = try? await embedder.embed([query]).first.map(Embedder.normalize)
        let config = retrievalConfig
        let graph = config.graphExpansion ? RetrievalPipeline.linkGraph(items: store.items) : [:]
        let voyageKey = (config.rerank == .voyage && !localOnly) ? EmbeddingKeychain.load(for: .voyage) : ""
        let hits = await RetrievalPipeline.retrieve(query: query, queryVector: qv, index: index, config: config,
                                                    graph: graph, limit: limit, voyageKey: voyageKey)
        track(TelemetryEvent(kind: "rag", name: "search", latencyMs: Date().timeIntervalSince(t0) * 1000, ok: !hits.isEmpty,
                             detail: "\(config.label) · \(hits.count) hits · top: \(hits.first?.chunk.title ?? "-")"))
        return hits
    }

    // MARK: Heal

    func scan() async {
        guard let store, !isScanning else { return }
        isScanning = true
        let input = HealEngine.Input(
            items: store.items,
            extraTitles: store.learningPaths.map(\.title) + store.localFiles.map { (($0.relativePath as NSString).lastPathComponent as NSString).deletingPathExtension },
            docVectors: index.map(KnowledgeIndexer.docVectors) ?? [:],
            checkGit: true)
        let found = await Task.detached(priority: .utility) { HealEngine.detect(input) }.value

        // Keep resolved history and externally reported items; replace engine-pending with fresh findings.
        let existingKeys = Set(proposals.map(\.dedupeKey))
        let freshKeys = Set(found.map(\.dedupeKey))
        proposals.removeAll { $0.status == .pending && $0.source == "engine" && !freshKeys.contains($0.dedupeKey) }
        var added = 0
        for p in found where !existingKeys.contains(p.dedupeKey) && !rejectedKeys.contains(p.dedupeKey) {
            proposals.append(p); added += 1
        }
        lastScanAt = Date()
        isScanning = false
        if added > 0 { log("stethoscope", "scan", "Found \(added) new issue\(added == 1 ? "" : "s") to heal") }
        if healMode == .auto { autoHeal() }
        trimAndSaveQueue()
    }

    func autoHeal() {
        let safe = pendingProposals.filter { $0.isSafe && $0.confidence >= autoApplyThreshold(for: $0.kind) }
        guard !safe.isEmpty else { return }
        var applied = 0
        for p in safe where apply(p, quiet: true) { applied += 1 }
        if applied > 0 { log("wand.and.stars", "auto-heal", "Auto-applied \(applied) safe fix\(applied == 1 ? "" : "es")") }
    }

    @discardableResult
    func apply(_ proposal: HealProposal, quiet: Bool = false) -> Bool {
        guard let store, let idx = proposals.firstIndex(where: { $0.id == proposal.id }) else { return false }
        do {
            let docs = try HealEngine.apply(proposals[idx], items: store.items)
            for d in docs { store.update(d) }
            proposals[idx].status = .applied
            proposals[idx].resolvedAt = Date()
            track(TelemetryEvent(kind: "heal", name: "applied:\(proposal.kind.rawValue)", detail: quiet ? "auto" : "manual"))
            if !quiet { log("checkmark.seal", proposal.kind.label.lowercased(), "\(proposal.docTitle): \(proposal.summary)") }
            trimAndSaveQueue()
            return true
        } catch {
            // The doc changed since detection, so the fix is stale. Drop it instead of counting it as a
            // human rejection (rejections drive the adaptive auto-apply thresholds).
            if !quiet { store.showToast(error.localizedDescription) }
            proposals.remove(at: idx)
            track(TelemetryEvent(kind: "heal", name: "stale:\(proposal.kind.rawValue)", ok: false, detail: error.localizedDescription))
            trimAndSaveQueue()
            return false
        }
    }

    func reject(_ proposal: HealProposal) {
        guard let idx = proposals.firstIndex(where: { $0.id == proposal.id }) else { return }
        proposals[idx].status = .rejected
        proposals[idx].resolvedAt = Date()
        rejectedKeys.insert(proposal.dedupeKey)
        track(TelemetryEvent(kind: "heal", name: "rejected:\(proposal.kind.rawValue)"))
        trimAndSaveQueue()
    }

    func applyAll(kind: HealKind) {
        let list = pendingProposals.filter { $0.kind == kind }
        var n = 0
        for p in list where apply(p, quiet: true) { n += 1 }
        log("checkmark.seal", kind.label.lowercased(), "Applied \(n) \(kind.label.lowercased()) fix\(n == 1 ? "" : "es")")
    }

    func updateProposalAfter(_ id: UUID, text: String) {
        guard let idx = proposals.firstIndex(where: { $0.id == id }) else { return }
        proposals[idx].after = text
        trimAndSaveQueue()
    }

    /// Uses the configured AI provider to rewrite a drifting doc against its current source file.
    func generateDriftUpdate(_ proposal: HealProposal) async {
        guard let store, let docID = proposal.docID,
              let doc = store.items.first(where: { $0.id == docID }),
              let path = doc.sourceFilePath,
              let source = try? String(contentsOfFile: path, encoding: .utf8) else {
            store?.showToast("Cannot read the source file for this doc.")
            return
        }
        generatingProposalIDs.insert(proposal.id)
        defer { generatingProposalIDs.remove(proposal.id) }
        let librarian = AILibrarianService()
        guard librarian.provider != .offlineBuiltIn else {
            store.showToast("Choose an AI provider (Claude, Ollama, …) in AI Librarian settings first.")
            return
        }
        let system = """
        You maintain technical documentation that must match the code. Update the Markdown doc so it is accurate for the current source file.
        Keep the structure, tone, headings and [[wikilinks]]. Change only what the code change requires. Reply with the full updated Markdown only, no preamble.
        """
        let user = "## Current doc: \(doc.title)\n\n\(doc.notesMarkdown)\n\n## Current source file: \((path as NSString).lastPathComponent)\n\n```\n\(source.prefix(14000))\n```"
        do {
            var reply = try await callLLM(system: system, user: user, purpose: "drift-update")
            reply = reply.trimmingCharacters(in: .whitespacesAndNewlines)
            if reply.hasPrefix("```markdown") || reply.hasPrefix("```md") {
                reply = reply.components(separatedBy: "\n").dropFirst().joined(separator: "\n")
                if reply.hasSuffix("```") { reply = String(reply.dropLast(3)) }
            }
            guard !reply.isEmpty, let idx = proposals.firstIndex(where: { $0.id == proposal.id }) else { return }
            proposals[idx].strategy = .replaceAll
            proposals[idx].before = doc.notesMarkdown
            proposals[idx].after = reply
            proposals[idx].source = "ai"
            proposals[idx].detail = "AI rewrote the doc against the current source (\(librarian.provider.rawValue)). Review the diff."
            trimAndSaveQueue()
        } catch {
            store.showToast("AI update failed: \(error.localizedDescription)")
        }
    }

    // MARK: Ask Library (RAG)

    func ask(_ question: String) async {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !isAsking else { return }
        askMessages.append(AskMessage(isUser: true, text: q, citations: []))
        isAsking = true
        defer { isAsking = false }
        if index == nil { await rebuildIndex(silent: true) }
        let hits = await search(q, limit: 6)
        guard !hits.isEmpty else {
            askMessages.append(AskMessage(isUser: false, text: "I couldn't find anything about that in your library yet. Try different words, or add a doc about it.", citations: []))
            return
        }
        let librarian = AILibrarianService()
        let context = hits.enumerated().map { i, h in
            "[\(i + 1)] \(h.chunk.title)\(h.chunk.heading.isEmpty ? "" : " › \(h.chunk.heading)")\n\(h.chunk.text.prefix(1800))"
        }.joined(separator: "\n\n---\n\n")
        if librarian.provider == .offlineBuiltIn {
            let answer = "Offline mode: here are the most relevant passages. Choose an AI provider in AI Librarian settings for written answers.\n\n" +
                hits.prefix(3).enumerated().map { i, h in "**[\(i + 1)] \(h.chunk.title)**: \(h.chunk.text.prefix(280))…" }.joined(separator: "\n\n")
            askMessages.append(AskMessage(isUser: false, text: answer, citations: hits))
            return
        }
        let system = """
        You are the librarian of the user's personal knowledge base. Answer ONLY from the numbered sources.
        Cite sources inline like [1] or [2][3]. If the sources don't contain the answer, say so plainly.
        Be concise and practical; prefer code examples from the sources. Answer in the user's language.
        """
        do {
            let reply = try await callLLM(system: system, user: "Sources:\n\n\(context)\n\nQuestion: \(q)", purpose: "ask")
            askMessages.append(AskMessage(isUser: false, text: reply, citations: hits))
        } catch {
            askMessages.append(AskMessage(isUser: false, text: "The AI provider failed: \(error.localizedDescription)", citations: hits))
        }
    }

    func saveAnswerAsDoc(_ message: AskMessage) {
        guard let store else { return }
        let question = askMessages.last(where: { $0.isUser && $0.date <= message.date })?.text ?? "Library answer"
        var md = message.text + "\n\n## Sources\n"
        for (i, h) in message.citations.enumerated() {
            md += "- [\(i + 1)] " + (h.chunk.docID != nil ? "[[\(h.chunk.title)]]" : "`\(h.chunk.title)`") + "\n"
        }
        let doc = DocItem(title: String(question.prefix(80)), kind: .note, category: .other, notesMarkdown: md, tags: ["ask-library"], docStatus: .draft)
        store.add(doc, openImmediately: false)
        log("square.and.arrow.down.on.square", "learned", "Saved answer as doc \"\(doc.title)\"")
    }

    // MARK: Persistence

    private func loadQueue() {
        guard let url = queueURL, let data = try? Data(contentsOf: url),
              let list = try? decoder.decode([HealProposal].self, from: data) else { return }
        proposals = list
        rejectedKeys = Set(list.filter { $0.status == .rejected }.map(\.dedupeKey))
        queueFileModDate = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }

    /// Picks up proposals written by the MCP server (`report_outdated`).
    func reloadQueueIfChangedOnDisk() {
        guard let url = queueURL,
              let mod = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date,
              mod != queueFileModDate,
              let data = try? Data(contentsOf: url),
              let list = try? decoder.decode([HealProposal].self, from: data) else { return }
        let known = Set(proposals.map(\.id))
        let incoming = list.filter { !known.contains($0.id) }
        if !incoming.isEmpty {
            proposals.append(contentsOf: incoming)
            log("cpu", "mcp", "\(incoming.count) issue\(incoming.count == 1 ? "" : "s") reported by an AI agent")
        }
        queueFileModDate = mod
    }

    func trimAndSaveQueue() {
        let pending = proposals.filter { $0.status == .pending }
        let resolved = proposals.filter { $0.status != .pending }.sorted { ($0.resolvedAt ?? .distantPast) > ($1.resolvedAt ?? .distantPast) }
        proposals = pending + Array(resolved.prefix(400))
        guard let url = queueURL, let data = try? encoder.encode(proposals) else { return }
        try? data.write(to: url, options: .atomic)
        queueFileModDate = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }

    private func loadActivity() {
        guard let url = activityURL, let data = try? Data(contentsOf: url),
              let list = try? decoder.decode([KnowledgeActivity].self, from: data) else { return }
        activity = list
    }

    func log(_ icon: String, _ tag: String, _ text: String) {
        activity.insert(KnowledgeActivity(icon: icon, tag: tag, text: text), at: 0)
        if activity.count > 150 { activity = Array(activity.prefix(150)) }
        guard let url = activityURL, let data = try? encoder.encode(activity) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
