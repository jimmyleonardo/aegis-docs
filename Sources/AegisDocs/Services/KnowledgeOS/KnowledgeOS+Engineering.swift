import AppKit
import Foundation

/// AI-engineering features of the Knowledge OS: LLM gateway with guardrails, telemetry, evals,
/// adaptive self-healing, and work items.
extension KnowledgeOS {

    // MARK: - State loading

    func loadEngineeringState() {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        if let url = evalRunsURL, let data = try? Data(contentsOf: url) {
            evalRuns = (try? dec.decode([EvalRun].self, from: data)) ?? []
        }
        if let url = evalDatasetURL, let data = try? Data(contentsOf: url) {
            customDataset = try? dec.decode(EvalDataset.self, from: data)
        }
        reloadWorkItemsIfChangedOnDisk(force: true)
        reloadTelemetry()
        if let url = telemetryURL { Task.detached(priority: .background) { Telemetry.compact(url: url) } }
    }

    private func write<T: Encodable>(_ value: T, to url: URL?) {
        guard let url else { return }
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(value) { try? data.write(to: url, options: .atomic) }
    }

    // MARK: - Telemetry

    func track(_ event: TelemetryEvent) {
        telemetry.append(event)
        if telemetry.count > 20_000 { telemetry.removeFirst(telemetry.count - 20_000) }
        guard let url = telemetryURL else { return }
        Task.detached(priority: .utility) { Telemetry.append(event, to: url) }
    }

    /// Re-reads the log (includes events written by the MCP server).
    func reloadTelemetry() {
        guard let url = telemetryURL else { return }
        telemetry = Telemetry.load(from: url)
    }

    // MARK: - LLM gateway (guardrails + local-only + telemetry)

    enum GatewayError: LocalizedError {
        case noProvider, blockedLocalOnly(String)
        var errorDescription: String? {
            switch self {
            case .noProvider: return "Choose an AI provider (Claude, Ollama, …) in AI Librarian settings first."
            case .blockedLocalOnly(let p): return "Local-only mode is on, so \(p) (a hosted model) is blocked. Switch to Ollama or turn off local-only."
            }
        }
    }

    var chatProviderName: String { AILibrarianService().provider.rawValue }

    func callLLM(system: String, user: String, purpose: String) async throws -> String {
        let librarian = AILibrarianService()
        let provider = librarian.provider
        guard provider != .offlineBuiltIn else { throw GatewayError.noProvider }
        let hosted = provider != .ollama
        if hosted && localOnly {
            track(TelemetryEvent(kind: "guardrail", name: "blocked:\(purpose)", ok: false, detail: provider.rawValue))
            throw GatewayError.blockedLocalOnly(provider.rawValue)
        }
        var sys = system, usr = user
        if hosted && redactSecrets {
            let r1 = Guardrails.redact(system), r2 = Guardrails.redact(user)
            sys = r1.text; usr = r2.text
            let findings = r1.findings + r2.findings
            if !findings.isEmpty {
                track(TelemetryEvent(kind: "guardrail", name: "redacted:\(purpose)", detail: Guardrails.summary(findings)))
            }
        }
        let t0 = Date()
        do {
            let reply = try await librarian.callProvider(systemPrompt: sys, userPrompt: usr)
            track(TelemetryEvent(kind: "llm", name: purpose, latencyMs: Date().timeIntervalSince(t0) * 1000,
                                 tokensIn: Telemetry.estimateTokens(sys + usr), tokensOut: Telemetry.estimateTokens(reply),
                                 detail: "\(provider.rawValue) · \(librarian.modelName)"))
            return reply
        } catch {
            track(TelemetryEvent(kind: "llm", name: purpose, latencyMs: Date().timeIntervalSince(t0) * 1000, ok: false,
                                 tokensIn: Telemetry.estimateTokens(sys + usr), detail: error.localizedDescription))
            throw error
        }
    }

    // MARK: - Adaptive self-healing

    struct HealKindStats: Identifiable {
        var id: HealKind { kind }
        let kind: HealKind
        let applied: Int
        let rejected: Int
        let pending: Int
        var acceptance: Double? { applied + rejected == 0 ? nil : Double(applied) / Double(applied + rejected) }
    }

    var healStats: [HealKindStats] {
        HealKind.allCases.map { k in
            let list = proposals.filter { $0.kind == k }
            return HealKindStats(kind: k, applied: list.filter { $0.status == .applied }.count,
                                 rejected: list.filter { $0.status == .rejected }.count,
                                 pending: list.filter { $0.status == .pending }.count)
        }
    }

    /// Human feedback loop: the more a kind gets rejected, the more confident a fix must be to auto-apply.
    func autoApplyThreshold(for kind: HealKind) -> Double {
        guard let s = healStats.first(where: { $0.kind == kind }), s.applied + s.rejected >= 5, let acc = s.acceptance else { return 0.85 }
        if acc >= 0.9 { return 0.82 }
        if acc >= 0.7 { return 0.88 }
        if acc >= 0.5 { return 0.94 }
        return 1.01 // effectively disables auto-apply for this kind
    }

    // MARK: - Evals

    var activeDataset: EvalDataset { customDataset ?? EvalHarness.sample }

    func runEval(dataset: EvalDataset? = nil) async {
        guard !isRunningEval, let store else { return }
        let ds = dataset ?? activeDataset
        guard !ds.cases.isEmpty else { evalError = "The dataset has no questions."; return }
        isRunningEval = true
        evalProgress = 0
        evalError = nil
        let t0 = Date()
        let embedder = self.embedder
        let library = store.items
        let voyageKey = localOnly ? "" : EmbeddingKeychain.load(for: .voyage)
        var variants = EvalHarness.defaultVariants
        if !voyageKey.isEmpty {
            variants.append(.init(config: RetrievalConfig(mode: .hybrid, rerank: .voyage, graphExpansion: true), contextual: true))
        }
        do {
            let run = try await Task.detached(priority: .userInitiated) {
                try await EvalHarness.run(dataset: ds, library: library, embedder: embedder, variants: variants, voyageKey: voyageKey) { p in
                    Task { @MainActor in KnowledgeOS.shared.evalProgress = p }
                }
            }.value
            evalRuns.insert(run, at: 0)
            if evalRuns.count > 50 { evalRuns = Array(evalRuns.prefix(50)) }
            write(evalRuns, to: evalRunsURL)
            let best = run.best
            track(TelemetryEvent(kind: "eval", name: "retrieval", latencyMs: Date().timeIntervalSince(t0) * 1000,
                                 detail: "\(ds.name) · best \(best?.label ?? "-") MRR \(String(format: "%.2f", best?.mrr ?? 0))"))
            log("chart.bar.xaxis", "eval", "Eval on \(ds.name): best \(best?.label ?? "-") · MRR \(String(format: "%.2f", best?.mrr ?? 0))")
        } catch {
            evalError = error.localizedDescription
        }
        isRunningEval = false
    }

    /// Generation-quality eval (LLM-as-judge): faithfulness and citation accuracy on a sample of questions.
    func judgeAnswers(sampleSize: Int = 8) async {
        guard !isRunningEval, let store, evalRuns.first != nil else { return }
        let ds = activeDataset
        isRunningEval = true
        evalError = nil
        evalProgress = 0
        defer { isRunningEval = false }
        let docs = EvalHarness.items(from: ds, library: store.items)
        let embedder = self.embedder
        let contextual = contextualRetrieval
        let config = retrievalConfig
        do {
            let index = try await KnowledgeIndexer.build(sources: KnowledgeIndexer.sources(items: docs, localFiles: []),
                                                         previous: nil, embedder: embedder, contextual: contextual) { _ in }
            let graph = RetrievalPipeline.linkGraph(items: docs)
            var faith = 0.0, cite = 0.0, n = 0.0
            let sample = Array(ds.cases.shuffled().prefix(sampleSize))
            for (i, c) in sample.enumerated() {
                let qv = try? await embedder.embed([c.question]).first.map(Embedder.normalize)
                let hits = await RetrievalPipeline.retrieve(query: c.question, queryVector: qv, index: index, config: config, graph: graph, limit: 5)
                let sources = hits.enumerated().map { "[\($0.offset + 1)] \($0.element.chunk.title)\n\($0.element.chunk.text.prefix(900))" }.joined(separator: "\n\n")
                let answer = try await callLLM(
                    system: "Answer ONLY from the numbered sources and cite them inline like [1]. If unsure, say so.",
                    user: "Sources:\n\(sources)\n\nQuestion: \(c.question)", purpose: "eval-answer")
                let verdict = try await callLLM(
                    system: "You are a strict evaluator. Reply with JSON only: {\"faithfulness\": number between 0 and 1}. Faithfulness = share of the answer's claims that are directly supported by the sources.",
                    user: "Sources:\n\(sources)\n\nAnswer:\n\(answer)", purpose: "eval-judge")
                if let r = verdict.range(of: #"[0-9]*\.?[0-9]+"#, options: .regularExpression), let v = Double(verdict[r]) {
                    faith += min(1, max(0, v))
                }
                let expected = Set(c.expectedTitles.map { $0.lowercased() })
                var citedExpected = false
                for (offset, hit) in hits.enumerated() where answer.contains("[\(offset + 1)]") {
                    if expected.contains(hit.chunk.title.lowercased()) { citedExpected = true }
                }
                if citedExpected { cite += 1 }
                n += 1
                evalProgress = Double(i + 1) / Double(sample.count)
            }
            guard n > 0 else { return }
            evalRuns[0].faithfulness = faith / n
            evalRuns[0].citationAccuracy = cite / n
            evalRuns[0].judgedCases = Int(n)
            write(evalRuns, to: evalRunsURL)
            log("checkmark.shield", "eval", "Judged \(Int(n)) answers: faithfulness \(Int(faith / n * 100))%, citation accuracy \(Int(cite / n * 100))%")
        } catch {
            evalError = error.localizedDescription
        }
    }

    func generateDatasetFromLibrary(useAI: Bool) async {
        guard let store else { return }
        if !useAI {
            customDataset = EvalHarness.heuristicDataset(from: store.items)
            write(customDataset, to: evalDatasetURL)
            return
        }
        isRunningEval = true
        evalError = nil
        defer { isRunningEval = false }
        var cases: [EvalCase] = []
        let docs = store.items.filter { $0.notesMarkdown.count >= 200 }.shuffled().prefix(30)
        for (i, doc) in docs.enumerated() {
            do {
                let q = try await callLLM(
                    system: "Write ONE realistic question a developer would ask that this document answers. Do not reuse the document title's words. Reply with the question only.",
                    user: "Title: \(doc.title)\n\n\(doc.notesMarkdown.prefix(2500))", purpose: "eval-dataset")
                let clean = q.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "\n").first ?? q
                if clean.count >= 8 { cases.append(EvalCase(question: clean, expectedTitles: [doc.title])) }
            } catch {
                evalError = error.localizedDescription
                break
            }
            evalProgress = Double(i + 1) / Double(docs.count)
        }
        if !cases.isEmpty {
            customDataset = EvalDataset(name: "Library (AI-generated)", cases: cases, corpus: nil)
            write(customDataset, to: evalDatasetURL)
        }
    }

    func useBuiltInDataset() {
        customDataset = nil
        if let url = evalDatasetURL { try? FileManager.default.removeItem(at: url) }
    }

    func applyBestConfig(from run: EvalRun) {
        guard let best = run.best,
              let variant = (EvalHarness.defaultVariants + [.init(config: RetrievalConfig(mode: .hybrid, rerank: .voyage, graphExpansion: true), contextual: true)])
                .first(where: { $0.label == best.label }) else { return }
        retrievalConfig = variant.config
        contextualRetrieval = variant.contextual
        log("slider.horizontal.3", "eval", "Retrieval set to \(best.label) (best MRR \(String(format: "%.2f", best.mrr)))")
        Task { await rebuildIndex(silent: true) }
    }

    // MARK: - Work items

    func reloadWorkItemsIfChangedOnDisk(force: Bool = false) {
        guard let url = workItemsURL else { return }
        let mod = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
        guard force || mod != workItemsFileModDate else { return }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        if let data = try? Data(contentsOf: url), let list = try? dec.decode([WorkItem].self, from: data) {
            let before = Set(workItems.map(\.id))
            workItems = list
            let fromAgents = list.filter { !before.contains($0.id) && $0.source == "mcp" }.count
            if !force && fromAgents > 0 { log("cpu", "work", "\(fromAgents) work item\(fromAgents == 1 ? "" : "s") created by an AI agent") }
        }
        workItemsFileModDate = mod
    }

    func saveWorkItems() {
        write(workItems, to: workItemsURL)
        if let url = workItemsURL {
            workItemsFileModDate = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
        }
        exportWorkItemsToVault()
    }

    func exportWorkItemsToVault() {
        guard vaultEnabled, let root = vaultURL else { return }
        let items = workItems
        Task.detached(priority: .utility) { WorkItemLogic.exportToVault(items, root: root) }
    }

    @discardableResult
    func addWorkItem(_ item: WorkItem) -> WorkItem {
        reloadWorkItemsIfChangedOnDisk()
        workItems.insert(item, at: 0)
        saveWorkItems()
        return item
    }

    func updateWorkItem(_ item: WorkItem, logMessage: String? = nil) {
        reloadWorkItemsIfChangedOnDisk()
        guard let i = workItems.firstIndex(where: { $0.id == item.id }) else { return }
        var updated = item
        if updated.status != workItems[i].status, logMessage == nil {
            updated.log.append(WorkLogEntry(source: "app", message: "Status → \(updated.status.label)", status: updated.status.rawValue))
        }
        if let m = logMessage { updated.log.append(WorkLogEntry(source: "app", message: m, status: updated.status.rawValue)) }
        updated.updatedAt = Date()
        workItems[i] = updated
        saveWorkItems()
    }

    func deleteWorkItem(_ id: UUID) {
        reloadWorkItemsIfChangedOnDisk()
        workItems.removeAll { $0.id == id || $0.parentID == id }
        saveWorkItems()
    }

    /// AI: break an idea/PRD into tasks with acceptance criteria.
    func breakDown(_ item: WorkItem) async {
        busyWorkItemIDs.insert(item.id)
        defer { busyWorkItemIDs.remove(item.id) }
        let context = await search("\(item.title)\n\(item.body.prefix(400))", limit: 5)
            .map { "- \($0.chunk.title): \($0.chunk.text.prefix(300))" }.joined(separator: "\n")
        do {
            let reply = try await callLLM(
                system: """
                You are a senior engineer splitting work into small, independently testable tasks (each ≤ 1 day).
                Reply ONLY with a Markdown list, one task per line, in this exact format:
                - Task title :: acceptance criterion; acceptance criterion; acceptance criterion
                """,
                user: "\(item.type.label): \(item.title)\n\n\(item.body)\n\nExisting acceptance criteria:\n\(item.acceptanceCriteria.joined(separator: "\n"))\n\nRelevant project knowledge:\n\(context)",
                purpose: "work-breakdown")
            let tasks = WorkItemLogic.parseBreakdown(reply)
            guard !tasks.isEmpty else { store?.showToast("The AI reply had no tasks."); return }
            for t in tasks.reversed() {
                workItems.insert(WorkItem(type: .task, title: t.title, status: .specd, priority: item.priority, repo: item.repo,
                                          module: item.module, acceptanceCriteria: t.criteria, parentID: item.id, source: "ai"), at: 0)
            }
            if let i = workItems.firstIndex(where: { $0.id == item.id }) {
                workItems[i].status = workItems[i].status == .inbox ? .specd : workItems[i].status
                workItems[i].log.append(WorkLogEntry(source: "ai", message: "Broken down into \(tasks.count) tasks"))
            }
            saveWorkItems()
            log("square.split.2x2", "work", "Split \"\(item.title)\" into \(tasks.count) tasks")
        } catch {
            store?.showToast(error.localizedDescription)
        }
    }

    /// AI: draft acceptance criteria for an item.
    func draftAcceptanceCriteria(_ item: WorkItem) async {
        busyWorkItemIDs.insert(item.id)
        defer { busyWorkItemIDs.remove(item.id) }
        do {
            let reply = try await callLLM(
                system: "Write 3-6 concrete, testable acceptance criteria. Reply only with a Markdown list.",
                user: "\(item.type.label): \(item.title)\n\n\(item.body)", purpose: "acceptance-criteria")
            let criteria = reply.components(separatedBy: "\n")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { $0.hasPrefix("-") || $0.hasPrefix("*") || $0.first?.isNumber == true }
                .map { $0.replacingOccurrences(of: #"^([-*]|\d+[.)])\s+(\[ \]\s+)?"#, with: "", options: .regularExpression) }
                .filter { !$0.isEmpty }
            guard !criteria.isEmpty, let i = workItems.firstIndex(where: { $0.id == item.id }) else { return }
            workItems[i].acceptanceCriteria = criteria
            if workItems[i].status == .inbox { workItems[i].status = .specd }
            workItems[i].log.append(WorkLogEntry(source: "ai", message: "Drafted \(criteria.count) acceptance criteria"))
            saveWorkItems()
        } catch {
            store?.showToast(error.localizedDescription)
        }
    }

    /// Everything an agent needs to start: spec, criteria, relevant knowledge, lessons and known doc issues.
    func contextPack(for item: WorkItem) async -> String {
        let hits = await search("\(item.title)\n\(item.body.prefix(500))\n\(item.acceptanceCriteria.joined(separator: " "))", limit: 6)
        let lessons = (store?.items ?? []).filter { $0.tags.contains("lesson") }.prefix(8)
        let docIDs = Set(hits.compactMap { $0.chunk.docID } + item.linkedDocIDs)
        let issues = pendingProposals.filter { $0.docID.map(docIDs.contains) == true && ($0.kind == .drift || $0.kind == .external) }
        var md = WorkItemLogic.markdown(item, children: workItems.filter { $0.parentID == item.id })
        md += "\n## Relevant project knowledge\n"
        for (i, h) in hits.enumerated() {
            md += "\n[\(i + 1)] \(h.chunk.title)\(h.chunk.heading.isEmpty ? "" : " › \(h.chunk.heading)")\n\(h.chunk.text.prefix(1200))\n"
        }
        if !lessons.isEmpty {
            md += "\n## Lessons learned\n" + lessons.map { "- \($0.title): \(KnowledgeIndexer.summary(of: $0.notesMarkdown))" }.joined(separator: "\n") + "\n"
        }
        if !issues.isEmpty {
            md += "\n## Warning: possibly outdated docs\n" + issues.map { "- \($0.docTitle): \($0.summary)" }.joined(separator: "\n") + "\n"
        }
        md += """

        ## Definition of done
        - All acceptance criteria are covered by tests that pass.
        - Build succeeds. Report progress with the AegisDocs MCP tool `report_progress` (include a lesson if you learned something non-obvious).
        """
        return md
    }

    func copyContextPack(for item: WorkItem) async {
        let md = await contextPack(for: item)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)
        store?.showToast("Agent context copied: paste it into Claude Code, Cursor or any agent.")
    }
}
