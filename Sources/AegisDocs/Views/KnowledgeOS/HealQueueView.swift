import SwiftUI

struct HealQueueView: View {
    @Environment(DocStore.self) private var store
    @Bindable private var kos = KnowledgeOS.shared
    var onOpenDoc: (DocItem) -> Void

    @State private var kindFilter: HealKind? = nil
    @State private var showHistory = false
    @State private var editing: HealProposal? = nil

    private var filtered: [HealProposal] {
        kos.pendingProposals
            .filter { kindFilter == nil || $0.kind == kindFilter }
            .sorted { $0.confidence > $1.confidence }
    }

    private var history: [HealProposal] {
        kos.proposals.filter { $0.status != .pending }
            .sorted { ($0.resolvedAt ?? .distantPast) > ($1.resolvedAt ?? .distantPast) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                KOSScreenHeader(
                    title: "Heal Queue",
                    subtitle: kos.healMode == .auto
                        ? "Auto mode: safe fixes are applied by themselves. Content changes wait here."
                        : "Review mode: nothing changes until you approve it. Every applied fix is saved in version history."
                ) {
                    HStack(spacing: 8) {
                        HealModePicker()
                        Button {
                            Task { await kos.scan() }
                        } label: {
                            Label(kos.isScanning ? "Scanning…" : "Scan", systemImage: "stethoscope")
                        }
                        .disabled(kos.isScanning)
                    }
                }

                filterBar

                if filtered.isEmpty {
                    KOSCard {
                        KOSEmptyState(icon: "checkmark.seal", title: "Nothing to heal",
                                      message: kos.lastScanAt == nil ? "Run a scan to check links, duplicates and code drift." : "Your library is consistent. New issues appear here automatically.")
                    }
                } else {
                    if let kind = kindFilter, [.unlinkedMention, .learnedLink, .brokenLink].contains(kind) {
                        HStack {
                            Spacer()
                            Button("Apply all \(filtered.count)") { kos.applyAll(kind: kind) }
                                .buttonStyle(.borderedProminent)
                        }
                    }
                    LazyVStack(spacing: 10) {
                        ForEach(filtered) { p in
                            HealProposalCard(proposal: p, onOpenDoc: openDoc, onEdit: { editing = p })
                        }
                    }
                }

                if !history.isEmpty {
                    DisclosureGroup(isExpanded: $showHistory) {
                        VStack(spacing: 0) {
                            ForEach(history.prefix(60)) { p in
                                HStack(spacing: 8) {
                                    Image(systemName: p.status == .applied ? "checkmark.circle.fill" : "xmark.circle")
                                        .foregroundStyle(p.status == .applied ? .green : .secondary)
                                    KOSPill(text: p.kind.label, tint: p.kind.tint)
                                    Text("\(p.docTitle) · \(p.summary)").font(.system(size: 12)).lineLimit(1)
                                    Spacer()
                                    Text((p.resolvedAt ?? p.createdAt).kosRelative).font(.system(size: 11)).foregroundStyle(.tertiary)
                                }
                                .padding(.vertical, 5)
                            }
                        }
                        .padding(.top, 6)
                    } label: {
                        Text("History (\(history.count))").font(.system(size: 13, weight: .semibold))
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 980, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .onAppear { kos.reloadQueueIfChangedOnDisk() }
        .sheet(item: $editing) { p in
            HealEditSheet(proposal: p)
        }
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                chip(nil, label: "All", count: kos.pendingProposals.count)
                ForEach(HealKind.allCases) { kind in
                    let c = kos.pendingProposals.filter { $0.kind == kind }.count
                    if c > 0 { chip(kind, label: kind.label, count: c) }
                }
            }
        }
    }

    private func chip(_ kind: HealKind?, label: String, count: Int) -> some View {
        let selected = kindFilter == kind
        return Button {
            withAnimation(.snappy(duration: 0.18)) { kindFilter = kind }
        } label: {
            HStack(spacing: 5) {
                if let kind { Image(systemName: kind.icon).font(.system(size: 10.5)) }
                Text(label).font(.system(size: 12, weight: .medium))
                Text("\(count)").font(.system(size: 10.5, weight: .bold, design: .rounded)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10).frame(height: 26)
            .background(Capsule().fill(selected ? AegisDS.accent.opacity(0.16) : Color.primary.opacity(0.05)))
            .overlay(Capsule().strokeBorder(selected ? AegisDS.accent.opacity(0.5) : Color.clear))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func openDoc(_ id: UUID?) {
        guard let id, let doc = store.items.first(where: { $0.id == id }) else { return }
        onOpenDoc(doc)
    }
}

struct HealProposalCard: View {
    @Environment(DocStore.self) private var store
    let proposal: HealProposal
    let onOpenDoc: (UUID?) -> Void
    let onEdit: () -> Void
    private var kos: KnowledgeOS { KnowledgeOS.shared }

    var body: some View {
        KOSCard(padding: 14) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 8) {
                    KOSPill(text: proposal.kind.label, tint: proposal.kind.tint, icon: proposal.kind.icon)
                    Button { onOpenDoc(proposal.docID) } label: {
                        Text(proposal.docTitle).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    }
                    .buttonStyle(.plain)
                    .help("Open doc")
                    if proposal.isSafe { KOSPill(text: "safe", tint: .green) }
                    if proposal.source != "engine" { KOSPill(text: proposal.source.uppercased(), tint: .teal) }
                    Spacer()
                    Text("\(Int(proposal.confidence * 100))%")
                        .font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                        .help("Confidence")
                }
                Text(proposal.summary).font(.system(size: 12.5, weight: .medium))
                Text(proposal.detail).font(.system(size: 12)).foregroundStyle(.secondary)
                preview
                actions
            }
        }
    }

    @ViewBuilder
    private var preview: some View {
        switch proposal.strategy {
        case .replaceFirst:
            diffBox([("-", proposal.before), ("+", proposal.after)])
        case .linkMention:
            diffBox([("-", proposal.before), ("+", "[[\(proposal.after)]]")])
        case .appendRelated:
            diffBox([("+", "## Related"), ("+", "- [[\(proposal.after)]]")])
        case .replaceAll:
            if !proposal.after.isEmpty {
                diffBox(MarkdownText.lineDiff(old: proposal.before, new: proposal.after, maxLines: 24).map { (String($0.sign), $0.text) })
            }
        case .markSuperseded:
            if let other = proposal.otherDocTitle {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.merge").foregroundStyle(.secondary)
                    Text("Merge into").foregroundStyle(.secondary)
                    Button(other) { onOpenDoc(proposal.otherDocID) }.buttonStyle(.link)
                }
                .font(.system(size: 12))
            }
        case .pinCommit, .setReviewStatus:
            EmptyView()
        }
    }

    private func diffBox(_ lines: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text("\(line.0) \(line.1)")
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(line.0 == "-" ? Color.red : Color.green)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.04)))
        .textSelection(.enabled)
    }

    @ViewBuilder
    private var actions: some View {
        HStack(spacing: 8) {
            switch proposal.kind {
            case .drift:
                if proposal.strategy == .replaceAll && !proposal.after.isEmpty {
                    Button("Apply update") { withAnimation { _ = kos.apply(proposal) } }.buttonStyle(.borderedProminent)
                    Button("Edit") { onEdit() }
                } else {
                    Button {
                        Task { await kos.generateDriftUpdate(proposal) }
                    } label: {
                        if kos.generatingProposalIDs.contains(proposal.id) {
                            HStack(spacing: 6) { ProgressView().controlSize(.small); Text("Generating…") }
                        } else {
                            Label("Generate AI update", systemImage: "sparkles")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(kos.generatingProposalIDs.contains(proposal.id))
                    Button("Mark reviewed") { withAnimation { _ = kos.apply(proposal) } }
                }
            case .duplicate:
                Button("Merge") { withAnimation { _ = kos.apply(proposal) } }.buttonStyle(.borderedProminent)
            case .stale:
                Button("Move to In Review") { withAnimation { _ = kos.apply(proposal) } }.buttonStyle(.borderedProminent)
            default:
                Button("Apply") { withAnimation { _ = kos.apply(proposal) } }.buttonStyle(.borderedProminent)
                if proposal.strategy == .replaceFirst || proposal.strategy == .replaceAll {
                    Button("Edit") { onEdit() }
                }
            }
            Button("Dismiss") { withAnimation { kos.reject(proposal) } }
            Spacer()
            Text(proposal.createdAt.kosRelative).font(.system(size: 11)).foregroundStyle(.tertiary)
        }
        .controlSize(.small)
    }
}

private struct HealEditSheet: View {
    @Environment(\.dismiss) private var dismiss
    let proposal: HealProposal
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Edit fix · \(proposal.docTitle)").font(.headline)
            Text(proposal.strategy == .replaceAll ? "This will become the full doc content." : "This text replaces: \(proposal.before)")
                .font(.caption).foregroundStyle(.secondary).lineLimit(3)
            TextEditor(text: $text)
                .font(.system(size: 12.5, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.04)))
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Save & apply") {
                    KnowledgeOS.shared.updateProposalAfter(proposal.id, text: text)
                    if let updated = KnowledgeOS.shared.proposals.first(where: { $0.id == proposal.id }) {
                        KnowledgeOS.shared.apply(updated)
                    }
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 640, height: 520)
        .onAppear { text = proposal.after }
    }
}
