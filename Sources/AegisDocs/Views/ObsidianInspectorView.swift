import SwiftUI

struct ObsidianInspectorView: View {
    @Environment(DocStore.self) private var store
    @State private var selectedTab: InspectorTab = .links
    @State private var isShowingLinkSheet = false

    enum InspectorTab: String, CaseIterable, Identifiable {
        case links = "Links"
        case outline = "Outline"
        case clusters = "Clusters"
        case mcp = "MCP Bus"

        var id: String { rawValue }

        var icon: String {
            switch self {
            case .links: return "link"
            case .outline: return "list.bullet.indent"
            case .clusters: return "circle.hexagongrid"
            case .mcp: return "antenna.radiowaves.left.and.right"
            }
        }
    }

    var body: some View {
        let snapshot = store.buildGraphSnapshot()
        let activeID = store.activeNodeID
        let activeNode = activeID.flatMap { snapshot.nodesByID[$0] }

        VStack(spacing: 0) {
            // Obsidian-style top inspector tab bar
            HStack(spacing: 4) {
                ForEach(InspectorTab.allCases) { tab in
                    let isSelected = selectedTab == tab
                    let violet = AegisDS.accent
                    Button {
                        selectedTab = tab
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: tab.icon)
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(tab.rawValue)
                                .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity)
                        .background(isSelected ? violet.opacity(0.16) : Color.clear)
                        .foregroundStyle(isSelected ? violet : Color.secondary)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)

            Divider().opacity(0.5)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch selectedTab {
                    case .links:
                        linksInspectorContent(snapshot: snapshot, activeNode: activeNode)
                    case .outline:
                        outlineInspectorContent
                    case .clusters:
                        clustersInspectorContent(snapshot: snapshot)
                    case .mcp:
                        mcpFindingsContent(snapshot: snapshot)
                    }
                }
                .padding(12)
            }
        }
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.55))
        .sheet(isPresented: $isShowingLinkSheet) {
            LinkDocsSheet(snapshot: snapshot, initialSourceID: activeID)
        }
    }

    // MARK: - Tab 1: Mini Local Graph + Backlinks + Outgoing + Suggestions

    @ViewBuilder
    private func linksInspectorContent(snapshot: GraphSnapshot, activeNode: KnowledgeNode?) -> some View {
        if let node = activeNode {
            let outgoing = snapshot.outgoingEdges(from: node.id, includeImplicit: false)
            let incoming = snapshot.incomingEdges(to: node.id, includeImplicit: false)
            let suggestions = KnowledgeGraphEngine.suggestLinks(for: node.id, in: snapshot, limit: 5)
            let cluster = snapshot.clustersByID[node.clusterID]
            let supersededByID = snapshot.supersededByMap()[node.id]

            if let newerID = supersededByID, let newerNode = snapshot.nodesByID[newerID] {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Needs Update (Superseded)")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.red)
                        Button("Replaced by: \(newerNode.title) →") {
                            store.openNode(id: newerNode.id)
                        }
                        .font(.caption2)
                        .buttonStyle(.link)
                    }
                    Spacer()
                }
                .padding(9)
                .background(Color.red.opacity(0.10))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.red.opacity(0.3), lineWidth: 1))
            }

            // Active doc header + Cluster pill
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: node.kind.systemImage)
                        .foregroundStyle(cluster?.color ?? Color.accentColor)
                    Text(node.title)
                        .font(.callout.weight(.semibold))
                        .lineLimit(2)
                }

                HStack(spacing: 6) {
                    if let cluster {
                        HStack(spacing: 4) {
                            Circle().fill(cluster.color).frame(width: 7, height: 7)
                            Text(cluster.name)
                                .font(.caption2.weight(.semibold))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(cluster.color.opacity(0.16))
                        .foregroundStyle(cluster.color)
                        .clipShape(Capsule())
                    }

                    Spacer()

                    Button {
                        store.openGraphTab(focusNodeID: node.id)
                    } label: {
                        Label("Full Graph", systemImage: "point.3.connected.trianglepath.dotted")
                            .font(.caption2.weight(.medium))
                    }
                    .buttonStyle(AegisSecondaryButtonStyle())
                    .controlSize(.regular)
                }
            }

            // Mini Local Graph Preview (Iconic Obsidian right pane!)
            MiniLocalGraphView(snapshot: snapshot, centerNodeID: node.id) { tappedID in
                store.openNode(id: tappedID)
            }
            .frame(height: 168)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.secondary.opacity(0.22), lineWidth: 1))

            // Unlinked Mentions (Obsidian-style auto-discovery with 1-click Link)
            if let currentDoc = store.items.first(where: { KnowledgeNodeID.doc($0.id) == node.id }) {
                let unlinked = LivingLibraryEngine.findUnlinkedMentions(for: currentDoc, in: snapshot)
                if !unlinked.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Unlinked Mentions (\(unlinked.count))", systemImage: "link.badge.plus")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(AegisDS.accent)

                        ForEach(unlinked.prefix(6)) { mention in
                            HStack(spacing: 6) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(mention.targetTitle)
                                        .font(.caption.weight(.semibold))
                                        .lineLimit(1)
                                    Text(mention.contextSnippet)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Button("Link") {
                                    store.linkUnlinkedMention(mention)
                                }
                                .font(.caption2.weight(.semibold))
                                .buttonStyle(AegisSecondaryButtonStyle())
                                .controlSize(.small)
                            }
                            .padding(7)
                            .background(AegisDS.accent.opacity(0.08))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
            }

            // Outgoing Links
            sectionHeader("Outgoing Links", count: outgoing.count) {
                Button {
                    isShowingLinkSheet = true
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)
                .help("Link this document to another doc")
            }

            if outgoing.isEmpty {
                emptyInlineHint("No outgoing links yet. Click + or write [[Doc Title]] in notes.")
            } else {
                VStack(spacing: 5) {
                    ForEach(outgoing) { edge in
                        if let target = snapshot.nodesByID[edge.targetID] {
                            linkRow(node: target, edge: edge, isIncoming: false)
                        }
                    }
                }
            }

            // Backlinks (Linked Mentions)
            sectionHeader("Backlinks", count: incoming.count) { EmptyView() }

            if incoming.isEmpty {
                emptyInlineHint("No other docs link to this page yet.")
            } else {
                VStack(spacing: 5) {
                    ForEach(incoming) { edge in
                        if let source = snapshot.nodesByID[edge.sourceID] {
                            linkRow(node: source, edge: edge, isIncoming: true)
                        }
                    }
                }
            }

            // Suggested Connections (Cross-Learning)
            sectionHeader("Suggested Connections", count: suggestions.count) { EmptyView() }

            if suggestions.isEmpty {
                emptyInlineHint("No new suggestions right now.")
            } else {
                VStack(spacing: 6) {
                    ForEach(suggestions) { suggestion in
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(suggestion.targetTitle)
                                    .font(.caption.weight(.medium))
                                    .lineLimit(1)
                                Text(suggestion.reason)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Button("Link") {
                                store.addKnowledgeLink(
                                    sourceID: suggestion.sourceID,
                                    targetID: suggestion.targetID,
                                    relation: .relatedTo,
                                    note: suggestion.reason
                                )
                            }
                            .buttonStyle(AegisSecondaryButtonStyle())
                            .controlSize(.mini)
                        }
                        .padding(7)
                        .background(Color.secondary.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                    }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Label("Local Graph & Backlinks", systemImage: "point.3.connected.trianglepath.dotted")
                    .font(.callout.weight(.semibold))
                Text("Open any doc, snippet, learning path, or local Markdown file to inspect its local graph, backlinks, and cross-learning connections.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Button {
                    store.openGraphTab()
                } label: {
                    Label("Open Global Knowledge Graph", systemImage: "point.3.connected.trianglepath.dotted")
                }
                .buttonStyle(AegisPrimaryButtonStyle(fullWidth: true))
            }
            .padding(.top, 8)
        }
    }

    // MARK: - Tab 2: Document Outline (Table of Contents)

    private struct OutlineHeading: Identifiable {
        let id: Int
        let level: Int
        let title: String
    }

    private func parseOutlineHeadings(from markdown: String) -> [OutlineHeading] {
        var headings: [OutlineHeading] = []
        var inCodeBlock = false
        for (idx, line) in markdown.components(separatedBy: "\n").enumerated() {
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("```") {
                inCodeBlock.toggle()
                continue
            }
            guard !inCodeBlock else { continue }
            if t.hasPrefix("### ") {
                headings.append(OutlineHeading(id: idx, level: 3, title: String(t.dropFirst(4))))
            } else if t.hasPrefix("## ") {
                headings.append(OutlineHeading(id: idx, level: 2, title: String(t.dropFirst(3))))
            } else if t.hasPrefix("# ") {
                headings.append(OutlineHeading(id: idx, level: 1, title: String(t.dropFirst(2))))
            }
        }
        return headings
    }

    @ViewBuilder
    private var outlineInspectorContent: some View {
        let md = store.activeDocumentMarkdown ?? ""
        let headings = parseOutlineHeadings(from: md)

        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("Document Outline", count: headings.count) { EmptyView() }

            if headings.isEmpty {
                emptyInlineHint("No headings found. Add #, ##, or ### in your Markdown to build an automatic Table of Contents.")
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(headings) { h in
                        HStack(spacing: 6) {
                            Circle()
                                .fill(h.level == 1 ? AegisDS.accent : (h.level == 2 ? AegisDS.accent.opacity(0.6) : Color.secondary.opacity(0.5)))
                                .frame(width: h.level == 1 ? 6 : 5, height: h.level == 1 ? 6 : 5)
                            Text(h.title)
                                .font(.system(size: h.level == 1 ? 13 : (h.level == 2 ? 12.5 : 12), weight: h.level == 1 ? .semibold : .regular))
                                .foregroundStyle(h.level == 3 ? .secondary : .primary)
                                .lineLimit(2)
                        }
                        .padding(.leading, CGFloat((h.level - 1) * 14))
                        .padding(.vertical, 3)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(AegisDS.cardFill)
                .clipShape(RoundedRectangle(cornerRadius: AegisDS.controlRadius))
            }
        }
    }

    // MARK: - Tab 3: Knowledge Clusters Explorer

    private func clustersInspectorContent(snapshot: GraphSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Knowledge Clusters")
                    .font(.callout.weight(.semibold))
                Spacer()
                Button {
                    store.autoLinkHighConfidenceSuggestions()
                } label: {
                    Label("Auto-Link", systemImage: "sparkles")
                }
                .buttonStyle(AegisSecondaryButtonStyle())
            }

            if snapshot.clusters.isEmpty {
                emptyInlineHint("No clusters yet. Add docs or courses to build clusters automatically.")
            } else {
                ForEach(snapshot.clusters) { cluster in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 7) {
                            Circle()
                                .fill(cluster.color)
                                .frame(width: 9, height: 9)
                            Text(cluster.name)
                                .font(.caption.weight(.bold))
                                .lineLimit(1)
                            Spacer()
                            Text("\(cluster.nodeIDs.count)")
                                .font(.caption2.monospaced())
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(cluster.color.opacity(0.18))
                                .foregroundStyle(cluster.color)
                                .clipShape(Capsule())
                        }

                        ForEach(cluster.nodeIDs.prefix(6), id: \.self) { memberID in
                            if let member = snapshot.nodesByID[memberID] {
                                Button {
                                    store.openNode(id: member.id)
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: member.kind.systemImage)
                                            .font(.caption2)
                                            .foregroundStyle(cluster.color)
                                        Text(member.title)
                                            .font(.caption)
                                            .lineLimit(1)
                                        Spacer()
                                        if cluster.hubNodeID == member.id && cluster.nodeIDs.count > 1 {
                                            Text("HUB")
                                                .font(.system(size: 8.5, weight: .bold))
                                                .padding(.horizontal, 4)
                                                .padding(.vertical, 1)
                                                .background(cluster.color.opacity(0.2))
                                                .foregroundStyle(cluster.color)
                                                .clipShape(RoundedRectangle(cornerRadius: 3))
                                        }
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .padding(.vertical, 2)
                            }
                        }

                        if cluster.nodeIDs.count > 6 {
                            Button("Show all \(cluster.nodeIDs.count) in Graph →") {
                                store.openGraphTab(focusNodeID: cluster.hubNodeID)
                            }
                            .font(.caption2)
                            .buttonStyle(.link)
                        }
                    }
                    .padding(10)
                    .background(Color.secondary.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(cluster.color.opacity(0.25), lineWidth: 1))
                }
            }
        }
    }

    // MARK: - Tab 3: Cross-MCP Communication Bus

    private func mcpFindingsContent(snapshot: GraphSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Cross-MCP Findings", systemImage: "antenna.radiowaves.left.and.right")
                    .font(.callout.weight(.semibold))
                Spacer()
                Button {
                    store.isShowingMCPSetup = true
                } label: {
                    Text("Setup")
                }
                .buttonStyle(AegisSecondaryButtonStyle())
            }

            Text("Findings published by AI agents & MCP tools (AegisCeptor, AegisQuery, AegisGate, etc.) are automatically linked into clusters as reusable support docs.")
                .font(.caption2)
                .foregroundStyle(.secondary)

            if store.mcpFindings.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("No MCP findings yet")
                        .font(.caption.weight(.semibold))
                    Text("Ask an AI agent:\n\"Publish our auth API findings from aegisceptor into aegisdocs cluster 'Auth' using publish_finding\"")
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.purple.opacity(0.09))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            } else {
                ForEach(store.mcpFindings) { finding in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(finding.sourceMCP.uppercased())
                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.purple.opacity(0.2))
                                .foregroundStyle(.purple)
                                .clipShape(Capsule())

                            Text(finding.clusterName)
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(finding.createdAt, style: .relative)
                                .font(.system(size: 9.5, design: .monospaced))
                                .foregroundStyle(.tertiary)
                        }

                        Text(finding.title)
                            .font(.caption.weight(.semibold))
                            .lineLimit(2)

                        if !finding.summary.isEmpty {
                            Text(finding.summary)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(3)
                        }

                        if let docID = finding.docNodeID, snapshot.nodesByID[docID] != nil {
                            Button("Open Support Doc →") {
                                store.openNode(id: docID)
                            }
                            .font(.caption2.weight(.semibold))
                            .buttonStyle(.link)
                        }
                    }
                    .padding(9)
                    .background(Color.secondary.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
        }
    }

    // MARK: - Helpers

    private func linkRow(node: KnowledgeNode, edge: KnowledgeEdge, isIncoming: Bool) -> some View {
        HStack(spacing: 7) {
            Button {
                store.openNode(id: node.id)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: isIncoming ? "arrow.down.left" : "arrow.up.right")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(edge.relation.color)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(node.title)
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                        HStack(spacing: 4) {
                            Text(edge.relation.displayName)
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(edge.relation.color)
                            if let mcp = edge.sourceMCP, !mcp.isEmpty {
                                Text("• \(mcp)")
                                    .font(.system(size: 9.5, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if let persistedID = edge.persistedLinkID {
                Button {
                    store.removeKnowledgeLink(id: persistedID)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Remove Link")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(Color.secondary.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 7))
    }

    private func sectionHeader<Accessory: View>(
        _ title: String,
        count: Int,
        @ViewBuilder accessory: () -> Accessory
    ) -> some View {
        HStack {
            Text(title.uppercased())
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(.secondary)
            Text("\(count)")
                .font(.caption2.monospaced())
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(Color.secondary.opacity(0.16))
                .clipShape(Capsule())
            Spacer()
            accessory()
        }
        .padding(.top, 4)
    }

    private func emptyInlineHint(_ text: String) -> some View {
        Text(text)
            .font(.caption2)
            .foregroundStyle(.secondary)
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.secondary.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 7))
    }
}

// MARK: - Mini Local Graph (Obsidian Right Sidebar Signature Widget)

struct MiniLocalGraphView: View {
    @Environment(\.colorScheme) private var colorScheme
    let snapshot: GraphSnapshot
    let centerNodeID: String
    let onTapNode: (String) -> Void

    @State private var hoveredID: String?

    var body: some View {
        let isDark = (colorScheme == .dark)
        let localIDs = snapshot.connectedNodeIDs(around: centerNodeID, depth: 1, includeImplicit: true)
        let neighborIDs = localIDs.filter { $0 != centerNodeID }.sorted()
        let centerNode = snapshot.nodesByID[centerNodeID]

        GeometryReader { geo in
            let centerPt = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let radius = min(geo.size.width, geo.size.height) * 0.34
            let positions: [String: CGPoint] = {
                var dict: [String: CGPoint] = [centerNodeID: centerPt]
                let count = max(1, neighborIDs.count)
                for (i, id) in neighborIDs.enumerated() {
                    let angle = (CGFloat(i) / CGFloat(count)) * .pi * 2 - .pi / 2
                    dict[id] = CGPoint(
                        x: centerPt.x + cos(angle) * radius,
                        y: centerPt.y + sin(angle) * radius
                    )
                }
                return dict
            }()

            ZStack {
                (isDark ? Color(red: 0.088, green: 0.092, blue: 0.12) : Color(red: 0.96, green: 0.965, blue: 0.98))

                Canvas { context, _ in
                    // Draw edges
                    for edge in snapshot.edges {
                        guard localIDs.contains(edge.sourceID),
                              localIDs.contains(edge.targetID),
                              let pA = positions[edge.sourceID],
                              let pB = positions[edge.targetID] else { continue }
                        var path = Path()
                        path.move(to: pA)
                        path.addLine(to: pB)
                        let color = edge.isImplicit
                            ? (isDark ? Color.white.opacity(0.18) : Color.black.opacity(0.16))
                            : edge.relation.color.opacity(0.78)
                        if edge.isImplicit {
                            context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                        } else {
                            context.stroke(path, with: .color(color), lineWidth: 1.5)
                        }
                    }

                    // Draw neighbor nodes
                    for id in neighborIDs {
                        guard let pt = positions[id], let node = snapshot.nodesByID[id] else { continue }
                        let color = snapshot.clustersByID[node.clusterID]?.color ?? node.kind.defaultColor
                        let isHov = hoveredID == id
                        let r: CGFloat = isHov ? 7.5 : 5.5
                        context.fill(
                            Path(ellipseIn: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2)),
                            with: .color(color)
                        )
                        if isHov {
                            let label = Text(node.title.prefix(20))
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(isDark ? .white : .primary)
                            context.draw(label, at: CGPoint(x: pt.x, y: pt.y - 13), anchor: .center)
                        }
                    }

                    // Draw center node
                    if let cNode = centerNode {
                        let color = snapshot.clustersByID[cNode.clusterID]?.color ?? AegisDS.accent
                        context.fill(
                            Path(ellipseIn: CGRect(x: centerPt.x - 13, y: centerPt.y - 13, width: 26, height: 26)),
                            with: .color(color.opacity(0.28))
                        )
                        context.fill(
                            Path(ellipseIn: CGRect(x: centerPt.x - 8, y: centerPt.y - 8, width: 16, height: 16)),
                            with: .color(color)
                        )
                        context.stroke(
                            Path(ellipseIn: CGRect(x: centerPt.x - 8, y: centerPt.y - 8, width: 16, height: 16)),
                            with: .color(isDark ? .white : .primary),
                            lineWidth: 1.5
                        )
                    }
                }
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let loc):
                        hoveredID = neighborIDs.first { id in
                            guard let pt = positions[id] else { return false }
                            return hypot(loc.x - pt.x, loc.y - pt.y) <= 12
                        }
                    case .ended:
                        hoveredID = nil
                    }
                }
                .onTapGesture {
                    if let hov = hoveredID {
                        onTapNode(hov)
                    }
                }

                VStack {
                    HStack {
                        Text("LOCAL GRAPH")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(isDark ? Color.white.opacity(0.55) : Color.black.opacity(0.5))
                        Spacer()
                        Text("\(neighborIDs.count) linked")
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundStyle(isDark ? Color.white.opacity(0.45) : Color.black.opacity(0.42))
                    }
                    .padding(7)
                    Spacer()
                }
            }
        }
    }
}
