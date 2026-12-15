import SwiftUI

struct KnowledgeHomeView: View {
    @Environment(DocStore.self) private var store
    @Bindable private var kos = KnowledgeOS.shared
    var onOpenDoc: (DocItem) -> Void
    var onNavigate: (WorkspaceSpace) -> Void

    @State private var isShowingSettings = false
    @State private var isShowingGuide = false
    @AppStorage("KOS.hasSeenGuide") private var hasSeenGuide = false

    private var greeting: String {
        let h = Calendar.current.component(.hour, from: Date())
        switch h {
        case 5..<11: return "Good morning"
        case 11..<15: return "Good afternoon"
        case 15..<19: return "Good evening"
        default: return "Working late"
        }
    }

    private var driftCount: Int { kos.pendingProposals.filter { $0.kind == .drift }.count }

    private var openTasks: [AegisTask] {
        store.tasks.filter { !$0.isDone }
            .sorted { a, b in
                let da = a.dueDate ?? .distantFuture, db = b.dueDate ?? .distantFuture
                if da != db { return da < db }
                return (a.priority == .high ? 0 : 1) < (b.priority == .high ? 0 : 1)
            }
    }

    /// Work items that need attention now: running, in review, then ready, by priority.
    private var activeWork: [WorkItem] {
        let order: [WorkItemStatus: Int] = [.running: 0, .review: 1, .ready: 2]
        return kos.workItems.filter { order[$0.status] != nil }
            .sorted { (order[$0.status] ?? 9, $0.priorityRank) < (order[$1.status] ?? 9, $1.priorityRank) }
    }

    private var recentDocs: [DocItem] {
        Array(store.items.sorted { $0.updatedAt > $1.updatedAt }.prefix(6))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                KOSScreenHeader(
                    title: greeting,
                    subtitle: "Library health \(kos.healthScore)% · \(kos.pendingProposals.count) fix\(kos.pendingProposals.count == 1 ? "" : "es") waiting · \(kos.healMode.rawValue) mode"
                ) {
                    HStack(spacing: 8) {
                        if kos.collabMode != .off {
                            Button {
                                Task { await kos.syncNow() }
                            } label: {
                                Label(kos.syncDescription, systemImage: kos.syncFailed ? "exclamationmark.icloud" : "person.2")
                                    .foregroundStyle(kos.syncFailed ? Color.red : Color.primary)
                            }
                            .disabled(kos.isSyncing)
                            .help("Shared library · click to sync now")
                        }
                        Button {
                            isShowingGuide = true
                        } label: {
                            Label("Guide", systemImage: "questionmark.circle")
                        }
                        .help("How to use AegisDocs")
                        HealModePicker()
                        Button {
                            Task { await kos.tick() }
                        } label: {
                            Label(kos.isScanning || kos.isIndexing ? "Working…" : "Heal now", systemImage: "wand.and.stars")
                        }
                        .disabled(kos.isScanning || kos.isIndexing)
                        Button {
                            isShowingSettings = true
                        } label: {
                            Image(systemName: "gearshape")
                        }
                        .help("Knowledge OS settings")
                    }
                    .controlSize(.regular)
                }

                askBar

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 12)], spacing: 12) {
                    KOSStatTile(title: "Health", value: "\(kos.healthScore)%",
                                caption: kos.lastScanAt.map { "Checked \($0.kosRelative)" } ?? "Not checked yet",
                                icon: "heart.text.square", tint: kos.healthScore >= 80 ? .green : .orange,
                                progress: Double(kos.healthScore) / 100)
                    KOSStatTile(title: "Docs", value: "\(store.items.count)",
                                caption: "\(store.localFiles.count) linked files", icon: "doc.text")
                    KOSStatTile(title: "Code drift", value: "\(driftCount)",
                                caption: driftCount == 0 ? "Docs match the code" : "Docs older than code",
                                icon: "arrow.triangle.branch", tint: driftCount == 0 ? .green : .orange)
                    KOSStatTile(title: "RAG index", value: "\(kos.index?.chunks.count ?? 0)",
                                caption: kos.isIndexing ? "Indexing…" : (kos.index.map { "chunks · \($0.builtAt.kosRelative)" } ?? "Not built yet"),
                                icon: "cylinder.split.1x2", tint: .blue,
                                progress: kos.isIndexing ? kos.indexProgress : nil)
                }

                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 12) {
                        attentionCard
                        tasksCard
                    }
                    VStack(spacing: 12) {
                        attentionCard
                        tasksCard
                    }
                }

                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 12) {
                        recentCard
                        activityCard
                    }
                    VStack(spacing: 12) {
                        recentCard
                        activityCard
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 1100, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .sheet(isPresented: $isShowingSettings) {
            KnowledgeSettingsSheet()
        }
        .sheet(isPresented: $isShowingGuide) {
            KnowledgeGuideSheet(onNavigate: onNavigate)
                .onAppear { hasSeenGuide = true }
        }
        .onAppear {
            // Show the guide once, the first time someone opens Home (not in screenshot/demo automation).
            let env = ProcessInfo.processInfo.environment
            if env["AEGISDOCS_SHOW_GUIDE"] == "1" || (!hasSeenGuide && env["AEGISDOCS_START_SPACE"] == nil) {
                // Presenting a sheet while the window is still being set up is silently dropped by SwiftUI,
                // so wait a moment. The "seen" flag is only stored once the guide is actually on screen.
                Task {
                    try? await Task.sleep(for: .milliseconds(900))
                    isShowingGuide = true
                }
            }
        }
    }

    // MARK: Cards

    private var askBar: some View {
        Button {
            onNavigate(.ask)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "sparkles").foregroundStyle(AegisDS.accent)
                Text("Ask your library anything…").foregroundStyle(.secondary)
                Spacer()
                KOSPill(text: "RAG", tint: AegisDS.accent)
            }
            .font(.system(size: 14))
            .padding(.horizontal, 14)
            .frame(height: 42)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(nsColor: .controlBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(AegisDS.accent.opacity(0.25)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var attentionCard: some View {
        KOSCard {
            VStack(alignment: .leading, spacing: 10) {
                KOSSectionHeader(title: "Needs attention", icon: "cross.case",
                                 trailing: AnyView(Button("Open queue") { onNavigate(.heal) }.buttonStyle(.link).font(.system(size: 12))))
                let list = Array(kos.pendingProposals.sorted { priority($0) > priority($1) }.prefix(6))
                if list.isEmpty {
                    Label("Everything looks healthy", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(.green).font(.callout).padding(.vertical, 6)
                } else {
                    ForEach(list) { p in
                        Button { onNavigate(.heal) } label: {
                            HStack(spacing: 8) {
                                KOSPill(text: p.kind.label, tint: p.kind.tint, icon: p.kind.icon)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(p.docTitle).font(.system(size: 12.5, weight: .medium)).lineLimit(1)
                                    Text(p.summary).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer(minLength: 0)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if p.id != list.last?.id { Divider().opacity(0.5) }
                    }
                }
            }
        }
    }

    private func priority(_ p: HealProposal) -> Int {
        switch p.kind {
        case .drift: return 6
        case .brokenLink: return 5
        case .external: return 4
        case .duplicate: return 3
        case .stale: return 2
        case .unlinkedMention, .learnedLink: return 1
        case .conflict: return 7
        }
    }

    private var tasksCard: some View {
        KOSCard {
            VStack(alignment: .leading, spacing: 10) {
                KOSSectionHeader(title: "Active work", icon: "checklist",
                                 trailing: AnyView(Button("Work Items") { onNavigate(.workItems) }.buttonStyle(.link).font(.system(size: 12))))
                let active = activeWork
                if active.isEmpty && openTasks.isEmpty {
                    Text("Nothing in progress.").font(.callout).foregroundStyle(.secondary).padding(.vertical, 6)
                }
                ForEach(active.prefix(5)) { item in
                    Button { onNavigate(.workItems) } label: {
                        HStack(spacing: 8) {
                            Image(systemName: item.type.icon).foregroundStyle(item.type.tint).frame(width: 16)
                            Text(item.title).font(.system(size: 12.5)).lineLimit(1)
                            Spacer(minLength: 4)
                            KOSPill(text: item.status.label, tint: item.status.tint)
                            KOSPill(text: item.priority, tint: item.priorityRank <= 1 ? .red : .secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                if !openTasks.isEmpty {
                    ForEach(openTasks.prefix(max(0, 6 - activeWork.count))) { task in
                        HStack(spacing: 8) {
                            Button {
                                withAnimation { store.toggleTaskDone(task.id) }
                            } label: {
                                Image(systemName: "circle").foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            Text(task.title).font(.system(size: 12.5)).lineLimit(1)
                            Spacer(minLength: 4)
                            if let due = task.dueDate {
                                Text(due, format: .dateTime.day().month(.abbreviated))
                                    .font(.system(size: 11))
                                    .foregroundStyle(due < Date() ? .red : .secondary)
                            }
                            KOSPill(text: task.priority.rawValue, tint: task.priority.color)
                        }
                    }
                }
            }
        }
    }

    private var recentCard: some View {
        KOSCard {
            VStack(alignment: .leading, spacing: 8) {
                KOSSectionHeader(title: "Recently updated", icon: "clock")
                if recentDocs.isEmpty {
                    Text("No docs yet.").font(.callout).foregroundStyle(.secondary)
                }
                ForEach(recentDocs) { doc in
                    Button { onOpenDoc(doc) } label: {
                        HStack(spacing: 8) {
                            Image(systemName: doc.kind.systemImage).foregroundStyle(doc.kind.badgeColor).frame(width: 16)
                            Text(doc.title).font(.system(size: 12.5)).lineLimit(1)
                            Spacer(minLength: 4)
                            if let s = doc.docStatus { KOSPill(text: s.rawValue, tint: s.color) }
                            Text(doc.updatedAt.kosRelative).font(.system(size: 11)).foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 2)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var activityCard: some View {
        KOSCard {
            VStack(alignment: .leading, spacing: 8) {
                KOSSectionHeader(title: "Library activity", icon: "waveform.path.ecg")
                if kos.activity.isEmpty {
                    Text("Self-healing activity will appear here.").font(.callout).foregroundStyle(.secondary)
                }
                ForEach(kos.activity.prefix(7)) { a in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: a.icon).font(.system(size: 11)).foregroundStyle(AegisDS.accent).frame(width: 16)
                        Text(a.text).font(.system(size: 12)).lineLimit(2)
                        Spacer(minLength: 4)
                        Text(a.date.kosRelative).font(.system(size: 11)).foregroundStyle(.tertiary)
                    }
                }
            }
        }
    }
}

// MARK: - Settings

struct KnowledgeSettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable private var kos = KnowledgeOS.shared
    @State private var apiKey: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Knowledge OS").font(.title2.bold())
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(20)
            Divider()
            Form {
                Section("Self-healing") {
                    Picker("Mode", selection: $kos.healMode) {
                        ForEach(HealMode.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Text(kos.healMode.explanation).font(.caption).foregroundStyle(.secondary)
                }
                Section("Collaboration (no server needed)") {
                    Picker("Share library", selection: Binding(get: { kos.collabMode }, set: { newMode in
                        if newMode == .off { kos.collabMode = .off } else { Task { await kos.enableCollaboration(newMode) } }
                    })) {
                        ForEach(CollaborationMode.allCases) { Text($0.rawValue).tag($0) }
                    }
                    Text(kos.collabMode.explanation).font(.caption).foregroundStyle(.secondary)
                    if kos.collabMode != .off {
                        TextField("Your name (shown in sync history)", text: $kos.authorName)
                    }
                    if kos.collabMode == .git {
                        TextField("Remote URL (e.g. git@github.com:team/knowledge.git)", text: $kos.gitRemoteURL)
                            .onSubmit { Task { await kos.enableCollaboration(.git) } }
                        Text("Create an empty private repo on GitHub/GitLab and paste its URL. Teammates use the same URL. Uses your existing git login (SSH key or credential helper).")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if kos.collabMode == .sharedFolder {
                        LabeledContent("Shared folder") {
                            Text(kos.vaultURL?.path ?? "—").font(.caption).lineLimit(2).textSelection(.enabled)
                        }
                        Button("Choose shared folder…") { kos.chooseVaultFolder(); Task { await kos.syncNow() } }
                        Text("Share this folder with your team in iCloud Drive (Share Folder), Dropbox or Google Drive. Everyone points AegisDocs at it.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if kos.collabMode != .off {
                        Toggle("Sync automatically every minute", isOn: $kos.autoSync)
                        HStack {
                            Button(kos.isSyncing ? "Syncing…" : "Sync now") { Task { await kos.syncNow() } }
                                .disabled(kos.isSyncing)
                            Text(kos.syncDescription).font(.caption).foregroundStyle(kos.syncFailed ? .red : .secondary).lineLimit(2)
                        }
                        Text("Conflicts never overwrite anyone: your version stays, the other version appears in the Heal Queue as a diff.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Section("Privacy & guardrails") {
                    Toggle("Local-only mode (block hosted models)", isOn: $kos.localOnly)
                    Toggle("Redact secrets & emails before sending to hosted models", isOn: $kos.redactSecrets)
                    Text("Local-only uses on-device embeddings and Ollama for chat. Redaction removes API keys, tokens, private keys, passwords and emails.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("Retrieval") {
                    Picker("Search mode", selection: $kos.retrievalConfig.mode) {
                        ForEach(RetrievalMode.allCases) { Text($0.rawValue).tag($0) }
                    }
                    Picker("Reranker", selection: $kos.retrievalConfig.rerank) {
                        ForEach(RerankMode.allCases) { Text($0.rawValue).tag($0) }
                    }
                    Toggle("Graph expansion (follow [[links]])", isOn: $kos.retrievalConfig.graphExpansion)
                    Toggle("Contextual chunks (doc title + summary in every chunk)", isOn: $kos.contextualRetrieval)
                    Toggle("Index source code of mapped repos", isOn: $kos.indexCode)
                    Text("Not sure? Run Insights → RAG Evals and click “Use best configuration”.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("Embeddings (RAG)") {
                    Picker("Provider", selection: $kos.embeddingProvider) {
                        ForEach(EmbeddingProviderKind.allCases) { Text($0.rawValue).tag($0) }
                    }
                    TextField("Model", text: $kos.embeddingModel)
                    if kos.embeddingProvider == .ollama {
                        TextField("Ollama host", text: $kos.ollamaHost)
                    }
                    if kos.embeddingProvider == .voyage {
                        SecureField("Voyage API key", text: $apiKey)
                            .onSubmit { EmbeddingKeychain.save(apiKey, for: .voyage) }
                        Button("Save key") { EmbeddingKeychain.save(apiKey, for: .voyage) }
                    }
                    Text(kos.embeddingProvider.note).font(.caption).foregroundStyle(.secondary)
                    HStack {
                        Button(kos.isIndexing ? "Indexing…" : "Rebuild index") {
                            Task { await kos.rebuildIndex(full: true) }
                        }
                        .disabled(kos.isIndexing)
                        if kos.isIndexing { ProgressView(value: kos.indexProgress).frame(width: 120) }
                        if let err = kos.indexError { Text(err).font(.caption).foregroundStyle(.red).lineLimit(2) }
                    }
                    Text("Chat answers use the provider chosen in AI Librarian settings (Claude, Ollama, OpenAI…).")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("Markdown vault") {
                    Toggle("Mirror library as Markdown files", isOn: $kos.vaultEnabled)
                    LabeledContent("Folder") {
                        Text(kos.vaultURL?.path ?? "—").font(.caption).textSelection(.enabled).lineLimit(2)
                    }
                    HStack {
                        Button("Choose folder…") { kos.chooseVaultFolder() }
                        Button("Show in Finder") { kos.revealVault() }
                        if kos.customVaultPath != nil {
                            Button("Use default") { kos.customVaultPath = nil; kos.exportVaultNow() }
                        }
                    }
                    Text("Every doc is a .md file with frontmatter. Open the folder in Obsidian or any editor; edits and new files are imported back.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
        }
        .frame(width: 540, height: 680)
        .onAppear {
            if kos.embeddingProvider == .voyage { apiKey = EmbeddingKeychain.load(for: .voyage) }
        }
    }
}
