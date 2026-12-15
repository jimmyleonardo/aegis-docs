import Charts
import SwiftUI

struct InsightsView: View {
    @Bindable private var kos = KnowledgeOS.shared
    enum Tab: String, CaseIterable, Identifiable { case evals = "RAG Evals", usage = "Usage", healing = "Healing"; var id: String { rawValue } }
    @AppStorage("KOS.insights.tab") private var tab: Tab = .evals

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                KOSScreenHeader(title: "Insights",
                                subtitle: "Measure retrieval quality, watch how the knowledge layer is used, and see how self-healing performs.") {
                    Picker("Tab", selection: $tab) {
                        ForEach(Tab.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 300)
                }
                switch tab {
                case .evals: EvalsPanel()
                case .usage: UsagePanel()
                case .healing: HealingPanel()
                }
            }
            .padding(24)
            .frame(maxWidth: 1100, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .onAppear { kos.reloadTelemetry() }
    }
}

// MARK: - Evals

private struct EvalsPanel: View {
    @Bindable private var kos = KnowledgeOS.shared
    @State private var selectedRunID: UUID?
    @State private var showMisses: String?

    private var run: EvalRun? { kos.evalRuns.first { $0.id == selectedRunID } ?? kos.evalRuns.first }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            KOSCard {
                VStack(alignment: .leading, spacing: 10) {
                    KOSSectionHeader(title: "Dataset", icon: "list.bullet.clipboard")
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(kos.activeDataset.name).font(.system(size: 14, weight: .semibold))
                            Text("\(kos.activeDataset.cases.count) questions · \(kos.activeDataset.corpus == nil ? "your live library" : "fixed corpus of \(kos.activeDataset.corpus?.count ?? 0) docs (reproducible)")")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Menu("Dataset") {
                            Button("Built-in sample (reproducible)") { kos.useBuiltInDataset() }
                            Button("Generate from library (heuristic)") { Task { await kos.generateDatasetFromLibrary(useAI: false) } }
                            Button("Generate from library with AI") { Task { await kos.generateDatasetFromLibrary(useAI: true) } }
                        }
                        .fixedSize()
                        Button {
                            Task { await kos.runEval() }
                        } label: {
                            Label(kos.isRunningEval ? "Running…" : "Run eval", systemImage: "play.fill")
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(kos.isRunningEval)
                    }
                    if kos.isRunningEval { ProgressView(value: kos.evalProgress) }
                    if let e = kos.evalError { Text(e).font(.caption).foregroundStyle(.red) }
                    Text("Embeddings: \(kos.effectiveEmbeddingProvider.rawValue). Each run compares keyword, vector, hybrid, contextual chunks, reranking and graph expansion on the same questions.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }

            if let run {
                KOSCard {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            KOSSectionHeader(title: "Retrieval quality · \(run.datasetName)", icon: "chart.bar.xaxis")
                            if kos.evalRuns.count > 1 {
                                Picker("Run", selection: Binding(get: { run.id }, set: { selectedRunID = $0 })) {
                                    ForEach(kos.evalRuns) { r in Text(r.date.formatted(date: .abbreviated, time: .shortened)).tag(r.id) }
                                }
                                .labelsHidden().fixedSize()
                            }
                        }
                        Chart {
                            ForEach(run.results) { m in
                                BarMark(x: .value("MRR", m.mrr), y: .value("Config", m.label))
                                    .foregroundStyle(m.label == run.best?.label ? AegisDS.accent : Color.secondary.opacity(0.45))
                                    .annotation(position: .trailing) {
                                        Text(String(format: "%.2f", m.mrr)).font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                                    }
                            }
                        }
                        .chartXScale(domain: 0...1)
                        .chartXAxisLabel("Mean reciprocal rank (higher is better)")
                        .frame(height: CGFloat(max(160, run.results.count * 34)))

                        Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 6) {
                            GridRow {
                                Text("Configuration"); Text("Hit@1"); Text("Recall@5"); Text("MRR"); Text("Latency"); Text("Misses")
                            }
                            .font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                            ForEach(run.results) { m in
                                GridRow {
                                    HStack(spacing: 5) {
                                        if m.label == run.best?.label { Image(systemName: "crown.fill").foregroundStyle(.yellow).font(.system(size: 10)) }
                                        Text(m.label)
                                    }
                                    Text(pct(m.hitAt1)).monospacedDigit()
                                    Text(pct(m.recallAt5)).monospacedDigit()
                                    Text(String(format: "%.3f", m.mrr)).monospacedDigit().fontWeight(.semibold)
                                    Text(String(format: "%.1f ms", m.avgLatencyMs)).monospacedDigit().foregroundStyle(.secondary)
                                    Button("\(m.misses.count)") { showMisses = showMisses == m.label ? nil : m.label }
                                        .buttonStyle(.link).disabled(m.misses.isEmpty)
                                }
                                .font(.system(size: 12.5))
                                if showMisses == m.label {
                                    GridRow {
                                        VStack(alignment: .leading, spacing: 2) {
                                            ForEach(m.misses, id: \.self) { Text("• \($0)").font(.caption).foregroundStyle(.secondary) }
                                        }
                                        .gridCellColumns(6)
                                    }
                                }
                            }
                        }
                        HStack(spacing: 10) {
                            let current = kos.retrievalConfig.label + (kos.contextualRetrieval ? " + contextual" : "")
                            Text("In use: \(current)").font(.caption).foregroundStyle(.secondary)
                            Spacer()
                            if let best = run.best, best.label != current {
                                Button("Use best configuration") { kos.applyBestConfig(from: run) }
                            }
                        }
                    }
                }

                KOSCard {
                    VStack(alignment: .leading, spacing: 10) {
                        KOSSectionHeader(title: "Answer quality (LLM-as-judge)", icon: "checkmark.shield")
                        if let f = run.faithfulness, let c = run.citationAccuracy {
                            HStack(spacing: 12) {
                                KOSStatTile(title: "Faithfulness", value: pct(f), caption: "claims supported by sources", icon: "quote.bubble", tint: .green, progress: f)
                                KOSStatTile(title: "Citation accuracy", value: pct(c), caption: "cites the right doc", icon: "link", tint: .blue, progress: c)
                                KOSStatTile(title: "Judged", value: "\(run.judgedCases ?? 0)", caption: "answers · \(kos.chatProviderName)", icon: "person.fill.checkmark")
                            }
                        } else {
                            Text("Generate answers for a sample of questions and have the chat model grade them for faithfulness and citations. Uses your AI provider and costs tokens.")
                                .font(.callout).foregroundStyle(.secondary)
                        }
                        Button(kos.isRunningEval ? "Judging…" : "Judge 8 answers") { Task { await kos.judgeAnswers() } }
                            .disabled(kos.isRunningEval)
                    }
                }

                if kos.evalRuns.count > 1 {
                    KOSCard {
                        VStack(alignment: .leading, spacing: 10) {
                            KOSSectionHeader(title: "Best MRR over time", icon: "chart.line.uptrend.xyaxis")
                            Chart(kos.evalRuns.reversed()) { r in
                                LineMark(x: .value("Date", r.date), y: .value("MRR", r.best?.mrr ?? 0))
                                PointMark(x: .value("Date", r.date), y: .value("MRR", r.best?.mrr ?? 0))
                            }
                            .chartYScale(domain: 0...1)
                            .frame(height: 160)
                        }
                    }
                }
            } else {
                KOSCard {
                    KOSEmptyState(icon: "chart.bar.xaxis", title: "No eval runs yet",
                                  message: "Run the built-in sample to see how each retrieval strategy scores. It works even with an empty library.")
                }
            }
        }
    }

    private func pct(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }
}

// MARK: - Usage

private struct UsagePanel: View {
    @Bindable private var kos = KnowledgeOS.shared
    @State private var days = 14

    private var events: [TelemetryEvent] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? .distantPast
        return kos.telemetry.filter { $0.date >= cutoff }
    }

    private struct DayCount: Identifiable { let id = UUID(); let day: Date; let kind: String; let count: Int }

    private var perDay: [DayCount] {
        let cal = Calendar.current
        let grouped = Dictionary(grouping: events) { "\(cal.startOfDay(for: $0.date).timeIntervalSince1970)|\($0.kind)" }
        return grouped.map { key, list in
            let parts = key.split(separator: "|")
            return DayCount(day: Date(timeIntervalSince1970: Double(parts[0]) ?? 0), kind: String(parts[1]), count: list.count)
        }
        .sorted { $0.day < $1.day }
    }

    var body: some View {
        let rag = events.filter { $0.kind == "rag" }.map(\.latencyMs)
        let llm = events.filter { $0.kind == "llm" }
        let mcp = events.filter { $0.kind == "mcp" }
        let tokens = llm.reduce(0) { $0 + ($1.tokensIn ?? 0) + ($1.tokensOut ?? 0) }
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Picker("Range", selection: $days) {
                    Text("7 days").tag(7); Text("14 days").tag(14); Text("30 days").tag(30)
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 220)
                Spacer()
                Button { kos.reloadTelemetry() } label: { Label("Refresh", systemImage: "arrow.clockwise") }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 12)], spacing: 12) {
                KOSStatTile(title: "Searches", value: "\(rag.count)", caption: String(format: "p50 %.0f ms · p95 %.0f ms", Telemetry.percentile(rag, 0.5), Telemetry.percentile(rag, 0.95)), icon: "magnifyingglass")
                KOSStatTile(title: "LLM calls", value: "\(llm.count)", caption: "\(llm.filter { !$0.ok }.count) failed", icon: "sparkles", tint: .purple)
                KOSStatTile(title: "Tokens (est.)", value: tokens.formatted(.number.notation(.compactName)), caption: "in + out, ≈4 chars/token", icon: "number", tint: .orange)
                KOSStatTile(title: "Agent tool calls", value: "\(mcp.count)", caption: "via MCP", icon: "cpu", tint: .teal)
            }
            KOSCard {
                VStack(alignment: .leading, spacing: 10) {
                    KOSSectionHeader(title: "Activity per day", icon: "chart.bar")
                    if perDay.isEmpty {
                        Text("No events yet. Search, ask, heal or let an agent call MCP tools.").font(.callout).foregroundStyle(.secondary)
                    } else {
                        Chart(perDay) { d in
                            BarMark(x: .value("Day", d.day, unit: .day), y: .value("Events", d.count))
                                .foregroundStyle(by: .value("Kind", d.kind))
                        }
                        .frame(height: 200)
                    }
                }
            }
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 12) { topList(mcp, title: "Top agent tools", icon: "cpu"); recentList }
                VStack(spacing: 12) { topList(mcp, title: "Top agent tools", icon: "cpu"); recentList }
            }
        }
    }

    private func topList(_ list: [TelemetryEvent], title: String, icon: String) -> some View {
        let counts = Dictionary(grouping: list, by: \.name).map { ($0.key, $0.value.count, $0.value.map(\.latencyMs)) }.sorted { $0.1 > $1.1 }
        return KOSCard {
            VStack(alignment: .leading, spacing: 8) {
                KOSSectionHeader(title: title, icon: icon)
                if counts.isEmpty { Text("No agent calls yet.").font(.callout).foregroundStyle(.secondary) }
                ForEach(counts.prefix(8), id: \.0) { name, count, lat in
                    HStack {
                        Text(name).font(.system(size: 12, design: .monospaced))
                        Spacer()
                        Text(String(format: "%.0f ms", Telemetry.percentile(lat, 0.5))).font(.caption).foregroundStyle(.secondary)
                        Text("\(count)").font(.system(size: 12, weight: .semibold)).monospacedDigit()
                    }
                }
            }
        }
    }

    private var recentList: some View {
        KOSCard {
            VStack(alignment: .leading, spacing: 8) {
                KOSSectionHeader(title: "Recent events", icon: "list.bullet")
                ForEach(events.suffix(10).reversed()) { e in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Image(systemName: e.ok ? "circle.fill" : "exclamationmark.circle.fill")
                            .font(.system(size: 7)).foregroundStyle(e.ok ? .green : .red)
                        KOSPill(text: e.kind)
                        Text(e.name).font(.system(size: 11.5, design: .monospaced)).lineLimit(1)
                        Spacer()
                        Text(String(format: "%.0f ms", e.latencyMs)).font(.caption).foregroundStyle(.tertiary)
                    }
                    .help(e.detail)
                }
            }
        }
    }
}

// MARK: - Healing

private struct HealingPanel: View {
    @Bindable private var kos = KnowledgeOS.shared

    var body: some View {
        let stats = kos.healStats.filter { $0.applied + $0.rejected + $0.pending > 0 }
        VStack(alignment: .leading, spacing: 14) {
            KOSCard {
                VStack(alignment: .leading, spacing: 10) {
                    KOSSectionHeader(title: "Acceptance by fix type", icon: "hand.thumbsup")
                    if stats.isEmpty {
                        Text("Apply or dismiss fixes in the Heal Queue to build this up.").font(.callout).foregroundStyle(.secondary)
                    } else {
                        Chart {
                            ForEach(stats) { s in
                                BarMark(x: .value("Count", s.applied), y: .value("Kind", s.kind.label)).foregroundStyle(by: .value("Outcome", "Applied"))
                                BarMark(x: .value("Count", s.rejected), y: .value("Kind", s.kind.label)).foregroundStyle(by: .value("Outcome", "Dismissed"))
                                BarMark(x: .value("Count", s.pending), y: .value("Kind", s.kind.label)).foregroundStyle(by: .value("Outcome", "Pending"))
                            }
                        }
                        .chartForegroundStyleScale(["Applied": Color.green, "Dismissed": Color.red.opacity(0.7), "Pending": Color.secondary.opacity(0.4)])
                        .frame(height: CGFloat(max(140, stats.count * 34)))
                    }
                }
            }
            KOSCard {
                VStack(alignment: .leading, spacing: 8) {
                    KOSSectionHeader(title: "Adaptive auto-apply thresholds", icon: "dial.medium")
                    Text("Your decisions train the engine: kinds you often dismiss need more confidence before Auto mode applies them; below 50% acceptance, auto-apply is switched off for that kind.")
                        .font(.caption).foregroundStyle(.secondary)
                    Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 6) {
                        GridRow { Text("Kind"); Text("Acceptance"); Text("Decisions"); Text("Auto-apply at") }
                            .font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                        ForEach(kos.healStats) { s in
                            let t = kos.autoApplyThreshold(for: s.kind)
                            GridRow {
                                Label(s.kind.label, systemImage: s.kind.icon)
                                Text(s.acceptance.map { "\(Int($0 * 100))%" } ?? "—").monospacedDigit()
                                Text("\(s.applied + s.rejected)").monospacedDigit()
                                Text(t > 1 ? "off" : "≥ \(Int(t * 100))%").monospacedDigit().foregroundStyle(t > 1 ? .red : .primary)
                            }
                            .font(.system(size: 12.5))
                        }
                    }
                }
            }
        }
    }
}
