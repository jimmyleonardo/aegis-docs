import SwiftUI

enum LivingLibraryTab: String, CaseIterable, Identifiable {
    case health = "Health Radar"
    case synthesis = "Synthesis"
    case blackboard = "MCP Blackboard"
    case recall = "Active Recall"

    var id: String { rawValue }
}

/// Unified Living Library Hub:
/// 1. Health Radar (Unlinked Mentions, Orphans, Git-Stale, Superseded)
/// 2. Cross-Doc Cluster Synthesis (Source-of-Truth generator)
/// 3. Shared MCP Blackboard (Inter-Agent communication & Promote to Doc)
/// 4. Active Recall Flashcards (Spaced Repetition from #learn / Q:A: notes)
struct LivingLibraryHubSheet: View {
    @Environment(DocStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var selectedTab: LivingLibraryTab = .health
    @State private var healthReport: LibraryHealthReport?
    @State private var isScanningHealth: Bool = false

    // Blackboard composer
    @State private var postSource: String = "Architecture"
    @State private var postTitle: String = ""
    @State private var postSummary: String = ""

    // Active Recall state
    @State private var flashcards: [ReviewFlashcard] = []
    @State private var progressMap: [String: FlashcardReviewState] = [:]
    @State private var currentCardIndex: Int = 0
    @State private var isAnswerRevealed: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            AegisPageHeader(
                title: "Living Library & Source of Truth",
                subtitle: "Self-healing links, cross-doc synthesis, inter-MCP blackboard & spaced repetition"
            ) {
                Button {
                    refreshAll()
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .buttonStyle(AegisSecondaryButtonStyle())

                Button("Close") { dismiss() }
                    .buttonStyle(AegisSecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
            }

            // Unified 34pt Tab Bar
            HStack(spacing: 8) {
                ForEach(LivingLibraryTab.allCases) { tab in
                    AegisFilterPillButton(
                        title: tab.rawValue,
                        count: badgeCount(for: tab),
                        isSelected: selectedTab == tab
                    ) {
                        selectedTab = tab
                    }
                }
                Spacer()
            }
            .padding(.horizontal, AegisDS.topBarHorizontal)
            .padding(.vertical, 12)
            .background(Color(nsColor: .windowBackgroundColor))

            Divider().opacity(0.45)

            Group {
                switch selectedTab {
                case .health:
                    healthRadarView
                case .synthesis:
                    synthesisView
                case .blackboard:
                    mcpBlackboardView
                case .recall:
                    activeRecallView
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 860, height: 620)
        .onAppear {
            refreshAll()
        }
    }

    private func badgeCount(for tab: LivingLibraryTab) -> Int? {
        switch tab {
        case .health:
            guard let r = healthReport else { return nil }
            let issues = r.unlinkedMentions.count + r.gitStaleDocs.count + r.supersededPairs.count
            return issues > 0 ? issues : nil
        case .synthesis:
            return nil
        case .blackboard:
            return store.mcpFindings.isEmpty ? nil : store.mcpFindings.count
        case .recall:
            let due = dueFlashcards.count
            return due > 0 ? due : nil
        }
    }

    private var dueFlashcards: [ReviewFlashcard] {
        let now = Date()
        return flashcards.filter { card in
            guard let st = progressMap[card.id] else { return true }
            return st.nextReviewAt <= now
        }
    }

    private func refreshAll() {
        isScanningHealth = true
        let items = store.items
        let snapshot = store.buildGraphSnapshot(includeSharedTags: false)
        flashcards = LivingLibraryEngine.extractFlashcards(from: items)
        progressMap = store.loadFlashcardProgress()

        Task.detached(priority: .userInitiated) {
            let report = LivingLibraryEngine.evaluateHealth(items: items, snapshot: snapshot, checkGit: true)
            await MainActor.run {
                healthReport = report
                isScanningHealth = false
            }
        }
    }

    // MARK: - Tab 1: Health Radar

    private var healthRadarView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let report = healthReport {
                    // Top KPI Row
                    HStack(spacing: 14) {
                        healthMetricCard(
                            title: "Health Score",
                            value: "\(report.healthScore)%",
                            color: report.healthScore >= 80 ? .green : (report.healthScore >= 55 ? .orange : .red),
                            icon: "heart.text.square"
                        )
                        healthMetricCard(
                            title: "Connected Docs",
                            value: "\(report.connectedDocs)/\(report.totalDocs)",
                            color: AegisDS.accent,
                            icon: "point.3.connected.trianglepath.dotted"
                        )
                        healthMetricCard(
                            title: "Unlinked Mentions",
                            value: "\(report.unlinkedMentions.count)",
                            color: .blue,
                            icon: "link.badge.plus"
                        )
                        healthMetricCard(
                            title: "Stale / Outdated",
                            value: "\(report.gitStaleDocs.count + report.supersededPairs.count)",
                            color: .orange,
                            icon: "exclamationmark.triangle"
                        )
                    }

                    // Unlinked Mentions
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("Unlinked Mentions (\(report.unlinkedMentions.count))", systemImage: "link.badge.plus")
                                .font(.headline)
                            Spacer()
                            if !report.unlinkedMentions.isEmpty {
                                Button("Link All") {
                                    for m in report.unlinkedMentions {
                                        store.linkUnlinkedMention(m)
                                    }
                                    refreshAll()
                                }
                                .buttonStyle(AegisPrimaryButtonStyle())
                            }
                        }

                        if report.unlinkedMentions.isEmpty {
                            Text("All document mentions are cleanly linked with [[WikiLinks]].")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(report.unlinkedMentions.prefix(12)) { mention in
                                HStack(spacing: 12) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text("Mention of \"\(mention.targetTitle)\"")
                                            .font(.callout.weight(.semibold))
                                        Text(mention.contextSnippet)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    Button("Link") {
                                        store.linkUnlinkedMention(mention)
                                        refreshAll()
                                    }
                                    .buttonStyle(AegisSecondaryButtonStyle())
                                }
                                .padding(12)
                                .background(AegisDS.cardFill)
                                .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
                                .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
                            }
                        }
                    }

                    // Git-Stale & Superseded Warnings
                    if !report.gitStaleDocs.isEmpty || !report.supersededPairs.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Label("Freshness & Contradiction Alerts", systemImage: "exclamationmark.triangle")
                                .font(.headline)
                                .foregroundStyle(.orange)

                            ForEach(report.gitStaleDocs, id: \.doc.id) { entry in
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(entry.doc.title)
                                            .font(.callout.weight(.semibold))
                                        Text("Git source changed: pinned @\(entry.pinned) → latest @\(entry.latest)")
                                            .font(.caption.monospaced())
                                            .foregroundStyle(.orange)
                                    }
                                    Spacer()
                                    Button("Open & Review") {
                                        store.openInTab(entry.doc)
                                        dismiss()
                                    }
                                    .buttonStyle(AegisSecondaryButtonStyle())
                                }
                                .padding(12)
                                .background(Color.orange.opacity(0.08))
                                .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
                            }

                            ForEach(report.supersededPairs, id: \.outdated.id) { pair in
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("\(pair.outdated.title) is superseded")
                                            .font(.callout.weight(.semibold))
                                        Text("Replaced by: \(pair.replacement.title)")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Button("Open New") {
                                        store.openNode(id: pair.replacement.id)
                                        dismiss()
                                    }
                                    .buttonStyle(AegisSecondaryButtonStyle())
                                }
                                .padding(12)
                                .background(Color.red.opacity(0.08))
                                .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
                            }
                        }
                    }

                    // Orphan Nodes
                    if !report.orphanNodes.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Label("Unconnected Orphans (\(report.orphanNodes.count))", systemImage: "circle.dashed")
                                    .font(.headline)
                                Spacer()
                                Button {
                                    store.autoLinkHighConfidenceSuggestions()
                                    refreshAll()
                                } label: {
                                    Label("Auto-Link Similar", systemImage: "sparkles")
                                }
                                .buttonStyle(AegisSecondaryButtonStyle())
                            }

                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 10)], spacing: 10) {
                                ForEach(report.orphanNodes.prefix(12)) { node in
                                    Button {
                                        store.openNode(id: node.id)
                                        dismiss()
                                    } label: {
                                        HStack(spacing: 8) {
                                            Image(systemName: node.kind.systemImage)
                                                .foregroundStyle(AegisDS.accent)
                                            Text(node.title)
                                                .font(.callout)
                                                .lineLimit(1)
                                            Spacer()
                                        }
                                        .padding(10)
                                        .background(AegisDS.cardFill)
                                        .clipShape(RoundedRectangle(cornerRadius: AegisDS.controlRadius))
                                        .overlay(RoundedRectangle(cornerRadius: AegisDS.controlRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                } else {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Scanning Knowledge Graph & Git freshness...")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 260)
                }
            }
            .padding(24)
        }
    }

    private func healthMetricCard(title: String, value: String, color: Color, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: icon)
                    .foregroundStyle(color)
                Spacer()
            }
            Text(value)
                .font(.title2.bold().monospaced())
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AegisDS.cardFill)
        .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
        .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
    }

    // MARK: - Tab 2: Cross-Doc Cluster Synthesis

    private var synthesisView: some View {
        let groupedByFolder = Dictionary(grouping: store.items) { ($0.folderName?.isEmpty == false) ? $0.folderName! : $0.category.rawValue }
        let sortedGroups = groupedByFolder.keys.sorted { (groupedByFolder[$0]?.count ?? 0) > (groupedByFolder[$1]?.count ?? 0) }

        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Select any folder or topic cluster to synthesize its documents into a single Master Source-of-Truth note (complete with [[WikiLinks]], Mermaid knowledge map, and extracted decisions).")
                    .font(.callout)
                    .foregroundStyle(.secondary)

                if sortedGroups.isEmpty {
                    Text("Create a few notes first to synthesize cross-doc knowledge.")
                        .font(.callout)
                        .foregroundStyle(.tertiary)
                        .padding(.vertical, 40)
                        .frame(maxWidth: .infinity)
                } else {
                    ForEach(sortedGroups, id: \.self) { groupName in
                        let docs = groupedByFolder[groupName] ?? []
                        HStack(spacing: 14) {
                            Image(systemName: "sparkles.rectangle.stack")
                                .font(.title3)
                                .foregroundStyle(AegisDS.accent)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(groupName)
                                    .font(.callout.weight(.semibold))
                                Text("\(docs.count) doc(s) • \(docs.prefix(3).map(\.title).joined(separator: ", "))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Button {
                                store.synthesizeCluster(title: groupName, docs: docs)
                                dismiss()
                            } label: {
                                Label("Synthesize", systemImage: "sparkles")
                            }
                            .buttonStyle(AegisPrimaryButtonStyle())
                        }
                        .padding(14)
                        .background(AegisDS.cardFill)
                        .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
                        .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
                    }
                }
            }
            .padding(24)
        }
    }

    // MARK: - Tab 3: Shared MCP Blackboard

    private var mcpBlackboardView: some View {
        VStack(spacing: 0) {
            // Quick Broadcast Composer
            VStack(alignment: .leading, spacing: 10) {
                Text("Broadcast to Shared MCP Blackboard (visible to all connected AI agents)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    TextField("Source (e.g. Architecture, API)", text: $postSource)
                        .textFieldStyle(AegisTextFieldStyle())
                        .frame(width: 170)
                    TextField("Finding or decision title...", text: $postTitle)
                        .textFieldStyle(AegisTextFieldStyle())
                    Button("Post") {
                        guard !postTitle.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                        store.postManualMCPFinding(sourceMCP: postSource, title: postTitle, summary: postSummary.isEmpty ? postTitle : postSummary, tags: ["blackboard"])
                        postTitle = ""
                        postSummary = ""
                    }
                    .buttonStyle(AegisPrimaryButtonStyle())
                }
                TextField("Details or impact summary...", text: $postSummary)
                    .textFieldStyle(AegisTextFieldStyle())
            }
            .padding(18)
            .background(AegisDS.cardFill)

            Divider().opacity(0.45)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if store.mcpFindings.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "antenna.radiowaves.left.and.right")
                                .font(.system(size: 36))
                                .foregroundStyle(.tertiary)
                            Text("No inter-MCP broadcasts yet.")
                                .font(.headline)
                            Text("When AI agents or MCP servers call publish_finding or broadcast_mcp_message, their findings appear here live and can be promoted into permanent docs.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 460)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 50)
                    } else {
                        ForEach(store.mcpFindings) { finding in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 8) {
                                    Text(finding.sourceMCP)
                                        .font(.caption2.monospaced().bold())
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(AegisDS.accent.opacity(0.16))
                                        .foregroundStyle(AegisDS.accent)
                                        .clipShape(Capsule())
                                    Text(finding.title)
                                        .font(.callout.weight(.semibold))
                                    Spacer()
                                    Text(finding.createdAt.formatted(.relative(presentation: .named)))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Text(finding.summary)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                HStack {
                                    Spacer()
                                    Button {
                                        store.promoteFindingToDoc(finding)
                                        dismiss()
                                    } label: {
                                        Label("Promote to Permanent Doc", systemImage: "doc.badge.plus")
                                    }
                                    .buttonStyle(AegisSecondaryButtonStyle())
                                }
                            }
                            .padding(14)
                            .background(AegisDS.cardFill)
                            .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
                            .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
                        }
                    }
                }
                .padding(20)
            }
        }
    }

    // MARK: - Tab 4: Active Recall Flashcards

    private var activeRecallView: some View {
        let queue = dueFlashcards
        return VStack(spacing: 18) {
            if queue.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 44))
                        .foregroundStyle(.green)
                    Text(flashcards.isEmpty ? "No Flashcards Extracted Yet" : "All Due Reviews Completed!")
                        .font(.title3.bold())
                    Text("Tag any note with #learn or write Q: / A: lines inside your Markdown notes to automatically generate Active Recall flashcards.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 460)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                let safeIdx = min(currentCardIndex, queue.count - 1)
                let card = queue[safeIdx]

                HStack {
                    Text("Due Review \(safeIdx + 1) of \(queue.count)")
                        .font(.caption.monospaced().weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("From: \(card.docTitle)")
                        .font(.caption)
                        .foregroundStyle(AegisDS.accent)
                }

                VStack(alignment: .leading, spacing: 14) {
                    Text("QUESTION")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(AegisDS.accent)
                    Text(card.question)
                        .font(.title3.weight(.semibold))

                    if isAnswerRevealed {
                        Divider().opacity(0.5)
                        Text("ANSWER")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.green)
                        ScrollView {
                            Text(card.answer)
                                .font(.callout)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(maxHeight: 170)
                    }
                }
                .padding(22)
                .frame(maxWidth: .infinity, minHeight: 240, alignment: .topLeading)
                .background(AegisDS.cardFill)
                .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
                .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))

                if !isAnswerRevealed {
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            isAnswerRevealed = true
                        }
                    } label: {
                        Label("Reveal Answer", systemImage: "eye")
                    }
                    .buttonStyle(AegisPrimaryButtonStyle())
                } else {
                    HStack(spacing: 10) {
                        Button("Again (1d)") { rateCard(card, days: 1) }
                            .buttonStyle(AegisSecondaryButtonStyle())
                        Button("Good (3d)") { rateCard(card, days: 3) }
                            .buttonStyle(AegisPrimaryButtonStyle())
                        Button("Easy (7d)") { rateCard(card, days: 7) }
                            .buttonStyle(AegisPrimaryButtonStyle(tint: .green))
                    }
                }
            }
        }
        .padding(28)
    }

    private func rateCard(_ card: ReviewFlashcard, days: Int) {
        store.recordFlashcardReview(cardID: card.id, nextIntervalDays: days)
        progressMap = store.loadFlashcardProgress()
        isAnswerRevealed = false
        currentCardIndex = 0
    }
}
