import SwiftUI

enum GraphLayoutMode: String, CaseIterable, Identifiable {
    case cards = "Cards"
    case atlas = "Atlas"
    case orbital = "Orbital"
    case layered = "Layered"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .cards: return "rectangle.grid.2x2"
        case .atlas: return "circle.dashed"
        case .orbital: return "sparkles"
        case .layered: return "square.split.2x2"
        }
    }

    var usesGlassCards: Bool {
        self == .cards || self == .layered
    }
}

enum GraphTraceMode: Equatable {
    case none
    case upstream
    case downstream
    case pickingRouteTarget
    case route(targetID: String)
}

@Observable
@MainActor
final class ForceGraphSimulation {
    struct BodyState {
        var position: CGPoint
        var velocity: CGPoint = .zero
        var isPinned: Bool = false
    }

    var bodies: [String: BodyState] = [:]
    var clusterCenters: [String: CGPoint] = [:]
    var alpha: CGFloat = 1.0

    // Physics parameters (Obsidian-style tunable forces — spacious & breathable)
    var repelForce: CGFloat = 3400
    var linkDistance: CGFloat = 128
    var clusterGravity: CGFloat = 0.048
    var centerGravity: CGFloat = 0.010

    func sync(with snapshot: GraphSnapshot) {
        let clusterCount = max(1, snapshot.clusters.count)
        let ringRadius: CGFloat = clusterCount <= 1 ? 0 : min(320, CGFloat(clusterCount) * 68)

        var newClusterCenters: [String: CGPoint] = [:]
        for (idx, cluster) in snapshot.clusters.enumerated() {
            let angle = (CGFloat(idx) / CGFloat(clusterCount)) * .pi * 2 - .pi / 2
            newClusterCenters[cluster.id] = CGPoint(
                x: cos(angle) * ringRadius,
                y: sin(angle) * ringRadius
            )
        }
        clusterCenters = newClusterCenters

        let validIDs = Set(snapshot.nodes.map(\.id))
        bodies = bodies.filter { validIDs.contains($0.key) }

        for (idx, node) in snapshot.nodes.enumerated() {
            if bodies[node.id] == nil {
                let cCenter = newClusterCenters[node.clusterID] ?? .zero
                let angle = CGFloat(idx) * 2.39996 // golden angle spiral
                let radius = 26 + CGFloat(idx % 9) * 14
                bodies[node.id] = BodyState(
                    position: CGPoint(
                        x: cCenter.x + cos(angle) * radius,
                        y: cCenter.y + sin(angle) * radius
                    )
                )
            }
        }
        alpha = max(alpha, 0.85)
    }

    func reheat(to value: CGFloat = 1.0) {
        alpha = max(alpha, value)
    }

    func resetLayout(snapshot: GraphSnapshot) {
        bodies.removeAll()
        sync(with: snapshot)
        prewarm(snapshot: snapshot, visibleIDs: Set(snapshot.nodes.map(\.id)), steps: 110)
    }

    /// Runs physics synchronously so the graph opens already calm, balanced, and rock-solid (zero initial bounce/flicker).
    func prewarm(snapshot: GraphSnapshot, visibleIDs: Set<String>, steps: Int = 90) {
        alpha = 1.0
        for _ in 0..<steps {
            if alpha <= 0.012 { break }
            step(snapshot: snapshot, visibleIDs: visibleIDs)
        }
        alpha = 0
        for key in bodies.keys {
            bodies[key]?.velocity = .zero
        }
    }

    /// 1. Heptabase / Linear Glass Node-Cards Layout: organized cluster sections in a clean 2D grid (zero overlap).
    func applyCardsLayout(snapshot: GraphSnapshot) {
        alpha = 0
        let clusters = snapshot.clusters
        guard !clusters.isEmpty else { return }

        let sectionCols = min(3, max(1, Int(ceil(sqrt(Double(clusters.count))))))
        let cardW: CGFloat = 196
        let cardH: CGFloat = 68
        let sectionGapX: CGFloat = 90
        let sectionGapY: CGFloat = 95

        // Precompute each cluster's inner grid size
        struct Box { let cluster: KnowledgeCluster; let nodes: [KnowledgeNode]; let cols: Int; let rows: Int; let width: CGFloat; let height: CGFloat }
        let boxes: [Box] = clusters.map { c in
            let members = c.nodeIDs.compactMap { snapshot.nodesByID[$0] }.sorted { $0.degree > $1.degree }
            let innerCols = members.count <= 3 ? 1 : 2
            let innerRows = max(1, Int(ceil(Double(members.count) / Double(innerCols))))
            let w = CGFloat(innerCols) * cardW
            let h = CGFloat(innerRows) * cardH
            return Box(cluster: c, nodes: members, cols: innerCols, rows: innerRows, width: w, height: h)
        }

        let sectionRows = Int(ceil(Double(boxes.count) / Double(sectionCols)))
        var colWidths = Array(repeating: CGFloat(0), count: sectionCols)
        var rowHeights = Array(repeating: CGFloat(0), count: sectionRows)
        for (i, b) in boxes.enumerated() {
            let c = i % sectionCols
            let r = i / sectionCols
            colWidths[c] = max(colWidths[c], b.width)
            rowHeights[r] = max(rowHeights[r], b.height)
        }

        let totalW = colWidths.reduce(0, +) + CGFloat(max(0, sectionCols - 1)) * sectionGapX
        let totalH = rowHeights.reduce(0, +) + CGFloat(max(0, sectionRows - 1)) * sectionGapY

        var curY = -totalH / 2
        for r in 0..<sectionRows {
            var curX = -totalW / 2
            for c in 0..<sectionCols {
                let idx = r * sectionCols + c
                if idx < boxes.count {
                    let b = boxes[idx]
                    let secCenterX = curX + colWidths[c] / 2
                    let secCenterY = curY + rowHeights[r] / 2
                    clusterCenters[b.cluster.id] = CGPoint(x: secCenterX, y: secCenterY)

                    let startX = secCenterX - b.width / 2 + cardW / 2
                    let startY = secCenterY - b.height / 2 + cardH / 2
                    for (nIdx, node) in b.nodes.enumerated() {
                        let nc = nIdx % b.cols
                        let nr = nIdx / b.cols
                        let pt = CGPoint(x: startX + CGFloat(nc) * cardW, y: startY + CGFloat(nr) * cardH)
                        bodies[node.id] = BodyState(position: pt, velocity: .zero, isPinned: false)
                    }
                }
                curX += colWidths[c] + sectionGapX
            }
            curY += rowHeights[r] + sectionGapY
        }
    }

    /// 2. Archify Radial Star-Map (Circular Ring Atlas): nodes arranged evenly around a ring grouped by cluster.
    func applyAtlasLayout(snapshot: GraphSnapshot) {
        alpha = 0
        var ordered: [KnowledgeNode] = []
        for cluster in snapshot.clusters {
            let members = cluster.nodeIDs.compactMap { snapshot.nodesByID[$0] }.sorted { $0.degree > $1.degree }
            ordered.append(contentsOf: members)
        }
        guard !ordered.isEmpty else { return }

        let count = ordered.count
        let radius: CGFloat = max(210, min(420, CGFloat(count) * 10.5))
        for (idx, node) in ordered.enumerated() {
            let angle = (CGFloat(idx) / CGFloat(count)) * .pi * 2 - .pi / 2
            let pt = CGPoint(x: cos(angle) * radius, y: sin(angle) * radius)
            bodies[node.id] = BodyState(position: pt, velocity: .zero, isPinned: false)
        }
    }

    /// 3. Orbital Constellation (Solar System Rings): each cluster has its top hub at center with concentric orbits.
    func applyOrbitalLayout(snapshot: GraphSnapshot) {
        alpha = 0
        let clusters = snapshot.clusters
        guard !clusters.isEmpty else { return }

        let sysCount = clusters.count
        let galaxyRadius: CGFloat = sysCount <= 1 ? 0 : max(240, CGFloat(sysCount) * 62)

        for (cIdx, cluster) in clusters.enumerated() {
            let sysAngle = (CGFloat(cIdx) / CGFloat(sysCount)) * .pi * 2 - .pi / 2
            let sysCenter = CGPoint(x: cos(sysAngle) * galaxyRadius, y: sin(sysAngle) * galaxyRadius)
            clusterCenters[cluster.id] = sysCenter

            let members = cluster.nodeIDs.compactMap { snapshot.nodesByID[$0] }.sorted { $0.degree > $1.degree }
            guard !members.isEmpty else { continue }

            // Hub "sun" at center
            bodies[members[0].id] = BodyState(position: sysCenter, velocity: .zero, isPinned: false)

            // Remaining nodes on 1 or 2 concentric rings
            let satellites = Array(members.dropFirst())
            let innerCap = min(6, satellites.count)
            let innerRing = Array(satellites.prefix(innerCap))
            let outerRing = Array(satellites.dropFirst(innerCap))

            for (i, n) in innerRing.enumerated() {
                let a = (CGFloat(i) / CGFloat(max(1, innerRing.count))) * .pi * 2 - .pi / 2
                let r: CGFloat = 78
                bodies[n.id] = BodyState(position: CGPoint(x: sysCenter.x + cos(a) * r, y: sysCenter.y + sin(a) * r), velocity: .zero, isPinned: false)
            }
            for (i, n) in outerRing.enumerated() {
                let a = (CGFloat(i) / CGFloat(max(1, outerRing.count))) * .pi * 2 - .pi / 4
                let r: CGFloat = 138
                bodies[n.id] = BodyState(position: CGPoint(x: sysCenter.x + cos(a) * r, y: sysCenter.y + sin(a) * r), velocity: .zero, isPinned: false)
            }
        }
    }

    /// 4. Archify-style Layered / Hierarchical Layout (left-to-right topological columns by dependency depth, zero overlap).
    func applyLayeredLayout(snapshot: GraphSnapshot) {
        alpha = 0
        var inDegree: [String: Int] = Dictionary(uniqueKeysWithValues: snapshot.nodes.map { ($0.id, 0) })
        var outgoing: [String: [String]] = [:]
        for edge in snapshot.edges where !edge.isImplicit {
            outgoing[edge.sourceID, default: []].append(edge.targetID)
            inDegree[edge.targetID, default: 0] += 1
        }

        // Assign layers via Kahn's BFS (handling cycles gracefully)
        var layerOf: [String: Int] = [:]
        var queue = snapshot.nodes.filter { (inDegree[$0.id] ?? 0) == 0 }.map(\.id)
        if queue.isEmpty, let first = snapshot.nodes.first?.id {
            queue = [first]
        }
        for id in queue { layerOf[id] = 0 }

        var idx = 0
        while idx < queue.count {
            let cur = queue[idx]
            idx += 1
            let curLayer = layerOf[cur] ?? 0
            for next in outgoing[cur] ?? [] {
                let candidate = min(curLayer + 1, 7)
                if layerOf[next] == nil || candidate > (layerOf[next] ?? 0) {
                    layerOf[next] = candidate
                    if !queue.contains(next) {
                        queue.append(next)
                    }
                }
            }
        }

        // Place any disconnected/cyclic leftovers by cluster index
        for node in snapshot.nodes where layerOf[node.id] == nil {
            let cIdx = snapshot.clusters.firstIndex(where: { $0.id == node.clusterID }) ?? 0
            layerOf[node.id] = cIdx % 5
        }

        var columns: [Int: [KnowledgeNode]] = [:]
        for node in snapshot.nodes {
            columns[layerOf[node.id] ?? 0, default: []].append(node)
        }

        let sortedCols = columns.keys.sorted()
        let colSpacing: CGFloat = 250
        let rowSpacing: CGFloat = 74
        let totalWidth = CGFloat(max(0, sortedCols.count - 1)) * colSpacing

        for (cOffset, colKey) in sortedCols.enumerated() {
            let nodesInCol = (columns[colKey] ?? []).sorted { $0.clusterID < $1.clusterID }
            let colHeight = CGFloat(max(0, nodesInCol.count - 1)) * rowSpacing
            let x = CGFloat(cOffset) * colSpacing - totalWidth / 2
            for (rOffset, node) in nodesInCol.enumerated() {
                let y = CGFloat(rOffset) * rowSpacing - colHeight / 2
                bodies[node.id] = BodyState(position: CGPoint(x: x, y: y), velocity: .zero, isPinned: false)
            }
        }
    }

    func step(snapshot: GraphSnapshot, visibleIDs: Set<String>) {
        guard alpha > 0.008 else { return }
        let activeNodes = snapshot.nodes.filter { visibleIDs.contains($0.id) }
        guard activeNodes.count > 1 else {
            alpha = 0
            return
        }

        var forces: [String: CGPoint] = Dictionary(uniqueKeysWithValues: activeNodes.map { ($0.id, .zero) })

        // 1. Pairwise Repulsion
        for i in 0..<activeNodes.count {
            let idA = activeNodes[i].id
            guard let posA = bodies[idA]?.position else { continue }
            for j in (i + 1)..<activeNodes.count {
                let idB = activeNodes[j].id
                guard let posB = bodies[idB]?.position else { continue }
                let dx = posA.x - posB.x
                let dy = posA.y - posB.y
                let distSq = max(140, dx * dx + dy * dy)
                let dist = sqrt(distSq)
                let f = repelForce / distSq
                let fx = (dx / dist) * f
                let fy = (dy / dist) * f
                forces[idA]!.x += fx
                forces[idA]!.y += fy
                forces[idB]!.x -= fx
                forces[idB]!.y -= fy
            }
        }

        // 2. Spring Attraction along Edges
        for edge in snapshot.edges {
            guard visibleIDs.contains(edge.sourceID),
                  visibleIDs.contains(edge.targetID),
                  let posA = bodies[edge.sourceID]?.position,
                  let posB = bodies[edge.targetID]?.position else { continue }
            let dx = posB.x - posA.x
            let dy = posB.y - posA.y
            let dist = max(1, sqrt(dx * dx + dy * dy))
            let targetDist = edge.isImplicit ? linkDistance * 1.25 : linkDistance
            let strength: CGFloat = edge.isImplicit ? 0.022 : 0.055
            let delta = (dist - targetDist) * strength
            let fx = (dx / dist) * delta
            let fy = (dy / dist) * delta
            forces[edge.sourceID]!.x += fx
            forces[edge.sourceID]!.y += fy
            forces[edge.targetID]!.x -= fx
            forces[edge.targetID]!.y -= fy
        }

        // 3. Cluster Gravity & Center Gravity
        for node in activeNodes {
            guard let pos = bodies[node.id]?.position else { continue }
            if let cCenter = clusterCenters[node.clusterID] {
                forces[node.id]!.x += (cCenter.x - pos.x) * clusterGravity
                forces[node.id]!.y += (cCenter.y - pos.y) * clusterGravity
            }
            forces[node.id]!.x -= pos.x * centerGravity
            forces[node.id]!.y -= pos.y * centerGravity
        }

        // 4. Integrate Velocity & Position (with deadzone to eliminate micro-jitter)
        let damping: CGFloat = 0.72
        let maxSpeed: CGFloat = 14
        var maxMoved: CGFloat = 0
        for node in activeNodes {
            guard var state = bodies[node.id], !state.isPinned else { continue }
            let f = forces[node.id] ?? .zero
            state.velocity.x = (state.velocity.x + f.x * alpha) * damping
            state.velocity.y = (state.velocity.y + f.y * alpha) * damping
            let speed = hypot(state.velocity.x, state.velocity.y)
            if speed < 0.12 {
                state.velocity = .zero
            } else {
                if speed > maxSpeed {
                    state.velocity.x = (state.velocity.x / speed) * maxSpeed
                    state.velocity.y = (state.velocity.y / speed) * maxSpeed
                }
                state.position.x += state.velocity.x
                state.position.y += state.velocity.y
                maxMoved = max(maxMoved, speed)
            }
            bodies[node.id] = state
        }

        alpha *= 0.965
        if maxMoved < 0.15 && alpha < 0.15 {
            alpha = 0
        }
    }
}

struct KnowledgeGraphView: View {
    @Environment(DocStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @State private var simulation = ForceGraphSimulation()
    @State private var snapshot: GraphSnapshot = .empty

    // Viewport camera
    @State private var panOffset: CGSize = .zero
    @State private var dragStartPan: CGSize = .zero
    @State private var zoomScale: CGFloat = 0.80
    @State private var pinchStartZoom: CGFloat? = nil
    @State private var canvasSize: CGSize = CGSize(width: 900, height: 650)

    // Interaction state
    @State private var hoveredNodeID: String?
    @State private var selectedNodeID: String?
    @State private var draggingNodeID: String?
    @State private var activeClusterFilterID: String?
    @State private var localDepthMode: Int = 0 // 0 = Global, 1 = 1-Hop, 2 = 2-Hop
    @State private var layoutMode: GraphLayoutMode = .cards
    @State private var traceMode: GraphTraceMode = .none

    // Obsidian-style settings panel (hidden by default for a clean, calm graph)
    @State private var isSettingsOpen: Bool = false
    @State private var filterText: String = ""
    @State private var showClusterHulls: Bool = true
    @State private var showEdgeLabels: Bool = false
    @State private var showOrphans: Bool = true
    @State private var isShowingLinkSheet: Bool = false

    private var isDark: Bool { colorScheme == .dark }
    private var graphBg: Color {
        isDark ? Color(red: 0.082, green: 0.086, blue: 0.112) : Color(red: 0.965, green: 0.968, blue: 0.982)
    }
    private var panelBg: Color {
        isDark ? Color(red: 0.125, green: 0.130, blue: 0.165) : Color.white
    }
    private var fgPrimary: Color {
        isDark ? .white : Color(red: 0.12, green: 0.13, blue: 0.18)
    }
    private var fgSecondary: Color {
        isDark ? Color.white.opacity(0.65) : Color(red: 0.12, green: 0.13, blue: 0.18).opacity(0.62)
    }
    private var panelBorder: Color {
        isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.1)
    }

    private var visibleNodeIDs: Set<String> {
        var ids = Set(snapshot.nodes.map(\.id))

        if !showOrphans {
            let orphans = Set(snapshot.orphanNodes(includeImplicit: store.graphIncludeSharedTags).map(\.id))
            ids.subtract(orphans)
        }

        if let clusterFilter = activeClusterFilterID {
            ids = ids.filter { snapshot.nodesByID[$0]?.clusterID == clusterFilter }
        }

        let q = filterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !q.isEmpty {
            ids = ids.filter { id in
                guard let node = snapshot.nodesByID[id] else { return false }
                return node.title.lowercased().contains(q)
                    || node.category.lowercased().contains(q)
                    || node.tags.contains(where: { $0.lowercased().contains(q) })
            }
        }

        if localDepthMode > 0, let centerID = selectedNodeID, snapshot.nodesByID[centerID] != nil {
            let localSet = snapshot.connectedNodeIDs(
                around: centerID,
                depth: localDepthMode,
                includeImplicit: store.graphIncludeSharedTags
            )
            ids = ids.intersection(localSet)
        }

        return ids
    }

    private var activeTraceResult: (nodes: Set<String>, edges: Set<String>, label: String)? {
        guard let selID = selectedNodeID, let selNode = snapshot.nodesByID[selID] else { return nil }
        switch traceMode {
        case .none, .pickingRouteTarget:
            return nil
        case .upstream:
            let r = snapshot.upstreamReach(from: selID, includeImplicit: false)
            return (r.nodes, r.edges, "Upstream Reach from \(selNode.title) (\(r.nodes.count) docs)")
        case .downstream:
            let r = snapshot.downstreamReach(from: selID, includeImplicit: false)
            return (r.nodes, r.edges, "Downstream Impact of \(selNode.title) (\(r.nodes.count) docs)")
        case .route(let targetID):
            if let r = snapshot.shortestRoute(from: selID, to: targetID, includeImplicit: true),
               let targetNode = snapshot.nodesByID[targetID] {
                return (Set(r.nodes), r.edges, "Route: \(selNode.title) → \(targetNode.title) (\(r.nodes.count - 1) hops)")
            }
            return nil
        }
    }

    private var highlightedNodeIDs: Set<String>? {
        if let trace = activeTraceResult {
            return trace.nodes
        }
        guard let focus = hoveredNodeID ?? selectedNodeID else { return nil }
        return snapshot.connectedNodeIDs(around: focus, depth: 1, includeImplicit: store.graphIncludeSharedTags)
    }

    private var highlightedEdgeIDs: Set<String>? {
        activeTraceResult?.edges
    }

    var body: some View {
        VStack(spacing: 0) {
            AegisPageHeader(
                title: "Knowledge Graph",
                subtitle: "\(visibleNodeIDs.count) docs • \(snapshot.edges.count) links • \(snapshot.clusters.count) clusters"
            ) {
                // Compact 4-Mode Layout Picker (never squishes on narrow screens!)
                Menu {
                    ForEach(GraphLayoutMode.allCases) { mode in
                        Button {
                            layoutMode = mode
                            applyCurrentLayout(resetCamera: true)
                        } label: {
                            Label(
                                layoutMode == mode ? "\(mode.rawValue) ✓" : mode.rawValue,
                                systemImage: mode.icon
                            )
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: layoutMode.icon)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(AegisDS.accent)
                        Text(layoutMode.rawValue)
                            .font(.system(size: 13, weight: .semibold))
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 12)
                    .frame(height: AegisDS.buttonHeight)
                    .background(RoundedRectangle(cornerRadius: AegisDS.controlRadius).fill(AegisDS.subtleFill))
                    .overlay(RoundedRectangle(cornerRadius: AegisDS.controlRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Switch Graph Layout (Cards / Atlas / Orbital / Layered)")

                Menu {
                    Button {
                        store.autoLinkHighConfidenceSuggestions()
                    } label: {
                        Label("Auto-Link Suggested Docs", systemImage: "sparkles")
                    }
                    Divider()
                    Button {
                        let posMap = Dictionary(uniqueKeysWithValues: simulation.bodies.map { ($0.key, $0.value.position) })
                        if InteractiveExporterService.exportGraphShareCardPNG(
                            snapshot: snapshot,
                            positions: posMap,
                            highlightedNodeIDs: highlightedNodeIDs,
                            highlightedEdgeIDs: highlightedEdgeIDs,
                            traceTitle: activeTraceResult?.label,
                            isDark: isDark
                        ) {
                            store.showToast("Exported 1200×630 Share Card PNG")
                        }
                    } label: {
                        Label("Export Share Card (1200×630 PNG)", systemImage: "photo")
                    }

                    Button {
                        let posMap = Dictionary(uniqueKeysWithValues: simulation.bodies.map { ($0.key, $0.value.position) })
                        if InteractiveExporterService.exportGraphToInteractiveHTML(
                            snapshot: snapshot,
                            positions: posMap,
                            highlightedNodeIDs: highlightedNodeIDs,
                            traceSummary: activeTraceResult?.label
                        ) {
                            store.showToast("Exported Standalone Interactive HTML")
                        }
                    } label: {
                        Label("Export Interactive HTML (Offline)", systemImage: "safari")
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 12, weight: .semibold))
                        Text("Actions")
                            .font(.system(size: 13, weight: .medium))
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 12)
                    .frame(height: AegisDS.buttonHeight)
                    .background(
                        RoundedRectangle(cornerRadius: AegisDS.controlRadius)
                            .fill(AegisDS.subtleFill)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: AegisDS.controlRadius)
                            .stroke(AegisDS.cardBorder, lineWidth: 1)
                    )
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()

                Button {
                    isShowingLinkSheet = true
                } label: {
                    Label("Link Docs", systemImage: "link")
                }
                .buttonStyle(AegisPrimaryButtonStyle())

                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        isSettingsOpen.toggle()
                    }
                } label: {
                    Image(systemName: "slider.horizontal.3")
                }
                .buttonStyle(AegisIconButtonStyle(tint: isSettingsOpen ? AegisDS.accent : .primary))
                .help("Graph Controls & Forces")
            }

            // Unified Cluster Filter Sub-bar (Same 34pt height & 9pt radius as Library!)
            if !snapshot.clusters.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        AegisFilterPillButton(
                            title: "All Clusters",
                            dotColor: AegisDS.accent,
                            count: snapshot.nodes.count,
                            isSelected: activeClusterFilterID == nil
                        ) {
                            activeClusterFilterID = nil
                        }
                        ForEach(snapshot.clusters) { cluster in
                            AegisFilterPillButton(
                                title: cluster.name,
                                dotColor: cluster.color,
                                count: cluster.nodeIDs.count,
                                isSelected: activeClusterFilterID == cluster.id,
                                tint: cluster.color
                            ) {
                                activeClusterFilterID = (activeClusterFilterID == cluster.id) ? nil : cluster.id
                            }
                        }
                    }
                    .padding(.horizontal, AegisDS.topBarHorizontal)
                    .padding(.vertical, 10)
                }
                .background(Color(nsColor: .windowBackgroundColor))
                Divider().opacity(0.45)
            }

            ZStack {
                graphBg

                if snapshot.nodes.isEmpty {
                    emptyGraphState
                } else {
                    graphCanvasLayer
                }

                VStack {
                    HStack(alignment: .top) {
                        Spacer()
                        if isSettingsOpen {
                            settingsPanelOverlay
                                .transition(.move(edge: .trailing).combined(with: .opacity))
                        }
                    }
                    .padding(16)

                    Spacer()

                    HStack(alignment: .bottom) {
                        if let selID = selectedNodeID, let node = snapshot.nodesByID[selID] {
                            selectedNodeHUD(node)
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                        } else if !snapshot.nodes.isEmpty {
                            relationLegendOverlay
                        }
                        Spacer()
                        AegisZoomControl(zoomScale: $zoomScale, minZoom: 0.20, maxZoom: 2.5) {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                panOffset = .zero
                                zoomScale = 0.80
                            }
                        }
                    }
                    .padding(16)
                }
            }
        }
        .onAppear {
            rebuildGraph(resetPositions: true)
            if let focus = store.focusedGraphNodeID, snapshot.nodesByID[focus] != nil {
                selectedNodeID = focus
                store.focusedGraphNodeID = nil
            }
        }
        .onChange(of: store.graphRevision) { _, _ in rebuildGraph(resetPositions: false) }
        .onChange(of: store.items.count) { _, _ in rebuildGraph(resetPositions: false) }
        .onChange(of: store.learningPaths.count) { _, _ in rebuildGraph(resetPositions: false) }
        .onChange(of: store.localFiles.count) { _, _ in rebuildGraph(resetPositions: false) }
        .onChange(of: store.graphClusteringMode) { _, _ in rebuildGraph(resetPositions: false) }
        .onChange(of: store.graphIncludeSharedTags) { _, _ in rebuildGraph(resetPositions: false) }
        .onChange(of: store.focusedGraphNodeID) { _, newFocus in
            if let focus = newFocus, snapshot.nodesByID[focus] != nil {
                selectedNodeID = focus
                centerOnNode(focus)
                store.focusedGraphNodeID = nil
            }
        }
        .sheet(isPresented: $isShowingLinkSheet) {
            LinkDocsSheet(
                snapshot: snapshot,
                initialSourceID: selectedNodeID ?? store.activeNodeID
            )
        }
    }

    // MARK: - Interactive Canvas + Physics Loop (Zero-Flicker Reactive Canvas)

    private var graphCanvasLayer: some View {
        GeometryReader { geo in
            let visible = visibleNodeIDs
            let highlighted = highlightedNodeIDs

            Canvas(rendersAsynchronously: false) { context, size in
                if showClusterHulls {
                    drawClusterHulls(context: &context, size: size, visible: visible, highlighted: highlighted)
                }
                drawEdges(context: &context, size: size, visible: visible, highlighted: highlighted)
                drawNodes(context: &context, size: size, visible: visible, highlighted: highlighted)
            }
            .onChange(of: geo.size) { _, newSize in
                if abs(canvasSize.width - newSize.width) > 1 || abs(canvasSize.height - newSize.height) > 1 {
                    canvasSize = newSize
                }
            }
            .onAppear {
                canvasSize = geo.size
            }
            .task {
                while !Task.isCancelled {
                    if simulation.alpha > 0.01 {
                        simulation.step(snapshot: snapshot, visibleIDs: visibleNodeIDs)
                        try? await Task.sleep(for: .milliseconds(16))
                    } else {
                        try? await Task.sleep(for: .milliseconds(120))
                    }
                }
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let location):
                    let hit = hitTestNode(at: location, in: geo.size)
                    if hit != hoveredNodeID {
                        hoveredNodeID = hit
                    }
                case .ended:
                    if hoveredNodeID != nil {
                        hoveredNodeID = nil
                    }
                }
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if draggingNodeID == nil && value.translation == .zero {
                            if let hit = hitTestNode(at: value.startLocation, in: geo.size) {
                                draggingNodeID = hit
                                selectedNodeID = hit
                                simulation.bodies[hit]?.isPinned = true
                            } else {
                                dragStartPan = panOffset
                            }
                        }

                        if let dragged = draggingNodeID {
                            let worldPt = screenToWorld(value.location, in: geo.size)
                            simulation.bodies[dragged]?.position = worldPt
                            simulation.bodies[dragged]?.velocity = .zero
                            // Keep structured layouts (Cards/Atlas/Orbital/Layered) rock-solid:
                            // never wake force-directed gravity on drag so orbital rings & cards never collapse!
                            simulation.alpha = 0
                        } else {
                            panOffset = CGSize(
                                width: dragStartPan.width + value.translation.width,
                                height: dragStartPan.height + value.translation.height
                            )
                        }
                    }
                    .onEnded { value in
                        if let dragged = draggingNodeID {
                            simulation.bodies[dragged]?.isPinned = false
                            draggingNodeID = nil
                        } else if hypot(value.translation.width, value.translation.height) < 4 {
                            if let hit = hitTestNode(at: value.location, in: geo.size) {
                                if traceMode == .pickingRouteTarget, let origin = selectedNodeID, hit != origin {
                                    traceMode = .route(targetID: hit)
                                } else {
                                    selectedNodeID = hit
                                    if case .route = traceMode { traceMode = .none }
                                }
                            } else {
                                selectedNodeID = nil
                                traceMode = .none
                                if localDepthMode > 0 { localDepthMode = 0 }
                            }
                        }
                    }
            )
            .simultaneousGesture(
                TapGesture(count: 2).onEnded {
                    if let target = hoveredNodeID ?? selectedNodeID {
                        store.openNode(id: target)
                    }
                }
            )
            .simultaneousGesture(
                MagnifyGesture()
                    .onChanged { val in
                        if pinchStartZoom == nil {
                            pinchStartZoom = zoomScale
                        }
                        let base = pinchStartZoom ?? zoomScale
                        zoomScale = max(0.20, min(2.5, base * val.magnification))
                    }
                    .onEnded { _ in
                        pinchStartZoom = nil
                    }
            )
        }
    }

    // MARK: - Canvas Drawing Routines

    private func worldToScreen(_ point: CGPoint, in size: CGSize) -> CGPoint {
        CGPoint(
            x: size.width / 2 + panOffset.width + point.x * zoomScale,
            y: size.height / 2 + panOffset.height + point.y * zoomScale
        )
    }

    private func screenToWorld(_ point: CGPoint, in size: CGSize) -> CGPoint {
        CGPoint(
            x: (point.x - size.width / 2 - panOffset.width) / zoomScale,
            y: (point.y - size.height / 2 - panOffset.height) / zoomScale
        )
    }

    private func hitTestNode(at screenPoint: CGPoint, in size: CGSize) -> String? {
        let visible = visibleNodeIDs
        for node in snapshot.nodes.reversed() where visible.contains(node.id) {
            guard let worldPos = simulation.bodies[node.id]?.position else { continue }
            let screenPos = worldToScreen(worldPos, in: size)
            if layoutMode.usesGlassCards {
                let w = 166 * zoomScale
                let h = 46 * zoomScale
                let rect = CGRect(x: screenPos.x - w / 2, y: screenPos.y - h / 2, width: w, height: h)
                if rect.contains(screenPoint) {
                    return node.id
                }
            } else {
                let radius = nodeRadius(for: node) * zoomScale + 7
                if hypot(screenPoint.x - screenPos.x, screenPoint.y - screenPos.y) <= radius {
                    return node.id
                }
            }
        }
        return nil
    }

    private func nodeRadius(for node: KnowledgeNode) -> CGFloat {
        let base: CGFloat = node.kind == .learningPath ? 7.5 : 5.5
        return min(13.5, base + CGFloat(node.degree) * 0.75)
    }

    private func drawSubtleGrid(context: inout GraphicsContext, size: CGSize) {
        let spacing: CGFloat = max(24, 40 * zoomScale)
        let offsetX = (panOffset.width + size.width / 2).truncatingRemainder(dividingBy: spacing)
        let offsetY = (panOffset.height + size.height / 2).truncatingRemainder(dividingBy: spacing)
        let dotColor = isDark ? Color.white.opacity(0.05) : Color.black.opacity(0.07)

        var x = offsetX
        while x < size.width {
            var y = offsetY
            while y < size.height {
                context.fill(
                    Path(ellipseIn: CGRect(x: x - 1, y: y - 1, width: 2, height: 2)),
                    with: .color(dotColor)
                )
                y += spacing
            }
            x += spacing
        }
    }

    private func drawClusterHulls(
        context: inout GraphicsContext,
        size: CGSize,
        visible: Set<String>,
        highlighted: Set<String>?
    ) {
        if layoutMode == .atlas {
            // Subtle outer ring guide for Radial Star-Map Atlas
            let center = worldToScreen(.zero, in: size)
            let count = max(1, snapshot.nodes.count)
            let ringR = max(210, min(420, CGFloat(count) * 10.5)) * zoomScale
            let ringRect = CGRect(x: center.x - ringR, y: center.y - ringR, width: ringR * 2, height: ringR * 2)
            context.stroke(
                Path(ellipseIn: ringRect),
                with: .color(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.08)),
                lineWidth: 1.2
            )
            return
        }

        for cluster in snapshot.clusters {
            let memberPositions: [CGPoint] = cluster.nodeIDs.compactMap { id in
                guard visible.contains(id), let pos = simulation.bodies[id]?.position else { return nil }
                return worldToScreen(pos, in: size)
            }
            guard !memberPositions.isEmpty else { continue }

            let isDimmed = highlighted != nil && cluster.nodeIDs.allSatisfy { !(highlighted?.contains($0) ?? false) }
            let opacityScale: Double = isDimmed ? 0.22 : 1.0

            if layoutMode == .cards {
                // Clean FigJam / Heptabase rounded section frame around each cluster's cards
                let halfW = 83 * zoomScale
                let halfH = 23 * zoomScale
                let minX = (memberPositions.map(\.x).min() ?? 0) - halfW - 18 * zoomScale
                let maxX = (memberPositions.map(\.x).max() ?? 0) + halfW + 18 * zoomScale
                let minY = (memberPositions.map(\.y).min() ?? 0) - halfH - 34 * zoomScale
                let maxY = (memberPositions.map(\.y).max() ?? 0) + halfH + 18 * zoomScale
                let box = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)

                context.fill(
                    Path(roundedRect: box, cornerRadius: 16 * zoomScale),
                    with: .color(cluster.color.opacity((isDark ? 0.065 : 0.055) * opacityScale))
                )
                context.stroke(
                    Path(roundedRect: box, cornerRadius: 16 * zoomScale),
                    with: .color(cluster.color.opacity((isDark ? 0.28 : 0.24) * opacityScale)),
                    lineWidth: 1.1
                )

                let headerPt = CGPoint(x: box.minX + 14 * zoomScale, y: box.minY + 14 * zoomScale)
                let label = Text("\(cluster.name.uppercased()) • \(memberPositions.count)")
                    .font(.system(size: max(8, 10 * zoomScale), weight: .bold, design: .rounded))
                    .foregroundStyle(cluster.color.opacity(0.95 * opacityScale))
                context.draw(label, at: headerPt, anchor: .leading)
                continue
            }

            if layoutMode == .orbital {
                // Solar System concentric orbital rings around the cluster hub
                let hubCenter: CGPoint
                if let cWorld = simulation.clusterCenters[cluster.id] {
                    hubCenter = worldToScreen(cWorld, in: size)
                } else {
                    hubCenter = memberPositions[0]
                }
                for orbitR in [78 * zoomScale, 138 * zoomScale] {
                    if memberPositions.count > 1 || orbitR < 100 * zoomScale {
                        let rRect = CGRect(x: hubCenter.x - orbitR, y: hubCenter.y - orbitR, width: orbitR * 2, height: orbitR * 2)
                        context.stroke(
                            Path(ellipseIn: rRect),
                            with: .color(cluster.color.opacity((isDark ? 0.20 : 0.18) * opacityScale)),
                            style: StrokeStyle(lineWidth: 1.0, dash: [4, 5])
                        )
                    }
                }
                let nebulaR = 165 * zoomScale
                let nebula = Gradient(stops: [
                    .init(color: cluster.color.opacity((isDark ? 0.14 : 0.10) * opacityScale), location: 0.0),
                    .init(color: cluster.color.opacity(0.0), location: 1.0)
                ])
                context.fill(
                    Path(ellipseIn: CGRect(x: hubCenter.x - nebulaR, y: hubCenter.y - nebulaR, width: nebulaR * 2, height: nebulaR * 2)),
                    with: .radialGradient(nebula, center: hubCenter, startRadius: 6, endRadius: nebulaR)
                )
                let titlePt = CGPoint(x: hubCenter.x, y: hubCenter.y - 150 * zoomScale)
                let label = Text(cluster.name.uppercased())
                    .font(.system(size: max(8.5, 10 * zoomScale), weight: .bold, design: .rounded))
                    .foregroundStyle(cluster.color.opacity(0.95 * opacityScale))
                context.draw(label, at: titlePt, anchor: .center)
                continue
            }

            // Default subtle nebula aura for Layered mode
            let avgX = memberPositions.map(\.x).reduce(0, +) / CGFloat(memberPositions.count)
            let avgY = memberPositions.map(\.y).reduce(0, +) / CGFloat(memberPositions.count)
            let center = CGPoint(x: avgX, y: avgY)
            let maxDist = memberPositions.map { hypot($0.x - center.x, $0.y - center.y) }.max() ?? 36
            let hullRadius = max(72 * zoomScale, maxDist + 56 * zoomScale)
            let hullRect = CGRect(x: center.x - hullRadius, y: center.y - hullRadius, width: hullRadius * 2, height: hullRadius * 2)
            let nebula = Gradient(stops: [
                .init(color: cluster.color.opacity((isDark ? 0.10 : 0.07) * opacityScale), location: 0.0),
                .init(color: cluster.color.opacity(0.0), location: 1.0)
            ])
            context.fill(Path(ellipseIn: hullRect), with: .radialGradient(nebula, center: center, startRadius: 4, endRadius: hullRadius))
        }
    }

    private func drawEdges(
        context: inout GraphicsContext,
        size: CGSize,
        visible: Set<String>,
        highlighted: Set<String>?
    ) {
        let focusID = hoveredNodeID ?? selectedNodeID

        for edge in snapshot.edges {
            guard visible.contains(edge.sourceID),
                  visible.contains(edge.targetID),
                  let worldA = simulation.bodies[edge.sourceID]?.position,
                  let worldB = simulation.bodies[edge.targetID]?.position else { continue }

            let pA = worldToScreen(worldA, in: size)
            let pB = worldToScreen(worldB, in: size)

            let isDirectlyFocused: Bool
            if let traceEdges = highlightedEdgeIDs {
                isDirectlyFocused = traceEdges.contains(edge.id)
            } else {
                isDirectlyFocused = (focusID != nil) && (edge.sourceID == focusID || edge.targetID == focusID)
            }
            let isDimmed = (highlighted != nil) && !isDirectlyFocused

            // Mode-aware smooth curves: S-curves for Cards/Layered, inward radial bundling for Atlas, Bezier for Orbital
            var path = Path()
            let midLabelPt: CGPoint
            if layoutMode.usesGlassCards {
                let halfW = 83 * zoomScale
                let startPt = CGPoint(x: pA.x + (pB.x >= pA.x ? halfW : -halfW), y: pA.y)
                let endPt = CGPoint(x: pB.x + (pB.x >= pA.x ? -halfW : halfW), y: pB.y)
                let bend = max(36 * zoomScale, abs(endPt.x - startPt.x) * 0.42)
                let c1 = CGPoint(x: startPt.x + (pB.x >= pA.x ? bend : -bend), y: startPt.y)
                let c2 = CGPoint(x: endPt.x + (pB.x >= pA.x ? -bend : bend), y: endPt.y)
                path.move(to: startPt)
                path.addCurve(to: endPt, control1: c1, control2: c2)
                midLabelPt = CGPoint(x: (startPt.x + endPt.x) / 2, y: (startPt.y + endPt.y) / 2)
            } else if layoutMode == .atlas {
                // Hierarchical inward edge bundling toward ring center
                let ringCenter = worldToScreen(.zero, in: size)
                let ctrl = CGPoint(
                    x: (pA.x + pB.x) * 0.22 + ringCenter.x * 0.56,
                    y: (pA.y + pB.y) * 0.22 + ringCenter.y * 0.56
                )
                path.move(to: pA)
                path.addQuadCurve(to: pB, control: ctrl)
                midLabelPt = CGPoint(x: 0.25 * pA.x + 0.5 * ctrl.x + 0.25 * pB.x, y: 0.25 * pA.y + 0.5 * ctrl.y + 0.25 * pB.y)
            } else {
                let dx = pB.x - pA.x
                let dy = pB.y - pA.y
                let dist = max(1, hypot(dx, dy))
                let curveSign: CGFloat = (edge.sourceID < edge.targetID) ? 1.0 : -1.0
                let curvature: CGFloat = edge.isImplicit ? 0.0 : min(26, dist * 0.12) * curveSign
                let ctrl = CGPoint(
                    x: (pA.x + pB.x) / 2 - (dy / dist) * curvature,
                    y: (pA.y + pB.y) / 2 + (dx / dist) * curvature
                )
                path.move(to: pA)
                path.addQuadCurve(to: pB, control: ctrl)
                midLabelPt = CGPoint(x: 0.25 * pA.x + 0.5 * ctrl.x + 0.25 * pB.x, y: 0.25 * pA.y + 0.5 * ctrl.y + 0.25 * pB.y)
            }

            let srcColor = snapshot.clustersByID[snapshot.nodesByID[edge.sourceID]?.clusterID ?? ""]?.color ?? edge.relation.color
            let dstColor = snapshot.clustersByID[snapshot.nodesByID[edge.targetID]?.clusterID ?? ""]?.color ?? edge.relation.color

            let lineWidth: CGFloat = isDirectlyFocused ? 2.6 : (edge.isImplicit ? 0.85 : 1.6)
            let edgeOpacity: Double = isDirectlyFocused ? 0.96 : (isDimmed ? 0.05 : (edge.isImplicit ? 0.14 : (isDark ? 0.58 : 0.68)))

            let gradientShading = GraphicsContext.Shading.linearGradient(
                Gradient(colors: [srcColor.opacity(edgeOpacity), dstColor.opacity(edgeOpacity)]),
                startPoint: pA,
                endPoint: pB
            )

            // Soft outer glow on focused/traced edges
            if isDirectlyFocused && !edge.isImplicit {
                context.stroke(path, with: .color(srcColor.opacity(0.28)), lineWidth: 7)
            }

            if edge.isImplicit {
                context.stroke(path, with: gradientShading, style: StrokeStyle(lineWidth: lineWidth, dash: [3, 5]))
            } else {
                context.stroke(path, with: gradientShading, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            }

            // Clean relation pill on focused edges or when labels toggled on
            if (showEdgeLabels || isDirectlyFocused) && !edge.isImplicit && zoomScale > 0.50 {
                let txt = edge.relation.displayName
                let pillW = CGFloat(txt.count) * 5.6 + 12
                let pillRect = CGRect(x: midLabelPt.x - pillW / 2, y: midLabelPt.y - 8, width: pillW, height: 16)
                context.fill(Path(roundedRect: pillRect, cornerRadius: 6), with: .color(panelBg.opacity(0.95)))
                context.stroke(Path(roundedRect: pillRect, cornerRadius: 6), with: .color(srcColor.opacity(0.65)), lineWidth: 0.9)
                let label = Text(txt)
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(srcColor)
                context.draw(label, at: midLabelPt, anchor: .center)
            }
        }
    }

    private func drawNodes(
        context: inout GraphicsContext,
        size: CGSize,
        visible: Set<String>,
        highlighted: Set<String>?
    ) {
        // Deterministic priority order so labels NEVER blink/swap between frames
        let orderedNodes = snapshot.nodes
            .filter { visible.contains($0.id) }
            .sorted { a, b in
                let aPrio = (a.id == selectedNodeID || a.id == hoveredNodeID) ? 3 : ((activeTraceResult?.nodes.contains(a.id) ?? false) ? 2 : 0)
                let bPrio = (b.id == selectedNodeID || b.id == hoveredNodeID) ? 3 : ((activeTraceResult?.nodes.contains(b.id) ?? false) ? 2 : 0)
                if aPrio != bPrio { return aPrio > bPrio }
                if a.degree != b.degree { return a.degree > b.degree }
                return a.id < b.id
            }

        var placedLabelRects: [CGRect] = []
        for node in orderedNodes {
            guard let worldPos = simulation.bodies[node.id]?.position else { continue }
            let pos = worldToScreen(worldPos, in: size)
            let radius = nodeRadius(for: node) * zoomScale

            let isSelected = (node.id == selectedNodeID)
            let isHovered = (node.id == hoveredNodeID)
            let isTraced = activeTraceResult?.nodes.contains(node.id) ?? false
            let isDimmed = (highlighted != nil) && !(highlighted?.contains(node.id) ?? false)

            let clusterColor = snapshot.clustersByID[node.clusterID]?.color ?? node.kind.defaultColor
            let opacity: Double = isDimmed ? 0.16 : 1.0

            // GLASS NODE-CARDS (Heptabase / React Flow / Linear style) for Cards & Layered modes
            if layoutMode.usesGlassCards {
                let cardW = 166 * zoomScale
                let cardH = 46 * zoomScale
                let cardRect = CGRect(x: pos.x - cardW / 2, y: pos.y - cardH / 2, width: cardW, height: cardH)
                let cornerR = 11 * zoomScale

                // Glow halo when selected, hovered, or traced
                if isSelected || isHovered || isTraced {
                    let glowRect = cardRect.insetBy(dx: -3 * zoomScale, dy: -3 * zoomScale)
                    context.fill(
                        Path(roundedRect: glowRect, cornerRadius: cornerR + 3),
                        with: .color(clusterColor.opacity(0.28))
                    )
                }

                // Frosted glass card surface
                context.fill(
                    Path(roundedRect: cardRect, cornerRadius: cornerR),
                    with: .color(panelBg.opacity((isDark ? 0.94 : 0.98) * opacity))
                )
                context.stroke(
                    Path(roundedRect: cardRect, cornerRadius: cornerR),
                    with: .color((isSelected || isHovered || isTraced) ? clusterColor : panelBorder.opacity(opacity * 1.4)),
                    lineWidth: (isSelected || isHovered || isTraced) ? 1.8 : 1.0
                )

                // Left colored vertical accent bar
                let barRect = CGRect(
                    x: cardRect.minX + 5 * zoomScale,
                    y: cardRect.minY + 8 * zoomScale,
                    width: 3.5 * zoomScale,
                    height: cardRect.height - 16 * zoomScale
                )
                context.fill(Path(roundedRect: barRect, cornerRadius: 2 * zoomScale), with: .color(clusterColor.opacity(0.95 * opacity)))

                // Title & cluster subtitle
                if zoomScale >= 0.42 {
                    let shortTitle = node.title.count > 19 ? String(node.title.prefix(17)) + "…" : node.title
                    let titleText = Text(shortTitle)
                        .font(.system(size: max(8.5, 11.5 * zoomScale), weight: .semibold))
                        .foregroundStyle(fgPrimary.opacity(0.96 * opacity))
                    context.draw(titleText, at: CGPoint(x: cardRect.minX + 15 * zoomScale, y: cardRect.minY + 15.5 * zoomScale), anchor: .leading)

                    let subStr = node.category.count > 18 ? String(node.category.prefix(16)) + "…" : node.category
                    let subText = Text(subStr)
                        .font(.system(size: max(7.5, 9.5 * zoomScale), weight: .medium))
                        .foregroundStyle(fgSecondary.opacity(0.85 * opacity))
                    context.draw(subText, at: CGPoint(x: cardRect.minX + 15 * zoomScale, y: cardRect.minY + 31.5 * zoomScale), anchor: .leading)

                    // Degree badge on right side
                    if node.degree > 0 {
                        let badgeSize = 18 * zoomScale
                        let badgeRect = CGRect(
                            x: cardRect.maxX - badgeSize - 8 * zoomScale,
                            y: cardRect.midY - badgeSize / 2,
                            width: badgeSize,
                            height: badgeSize
                        )
                        context.fill(Path(ellipseIn: badgeRect), with: .color(clusterColor.opacity(0.18 * opacity)))
                        let degLabel = Text("\(node.degree)")
                            .font(.system(size: max(7.5, 9.5 * zoomScale), weight: .bold, design: .monospaced))
                            .foregroundStyle(clusterColor.opacity(0.95 * opacity))
                        context.draw(degLabel, at: CGPoint(x: badgeRect.midX, y: badgeRect.midY), anchor: .center)
                    }
                }
                continue
            }

            // LUMINOUS ORB STYLE for Atlas (Radial Star-Map) & Orbital (Constellation) modes
            if isSelected || isHovered || isTraced || (!isDimmed && node.degree >= 4) {
                let bloomR = radius * (isSelected || isHovered ? 3.2 : 2.3)
                let bloom = Gradient(stops: [
                    .init(color: clusterColor.opacity(isSelected || isHovered ? 0.42 : 0.22), location: 0.0),
                    .init(color: clusterColor.opacity(0.0), location: 1.0)
                ])
                context.fill(
                    Path(ellipseIn: CGRect(x: pos.x - bloomR, y: pos.y - bloomR, width: bloomR * 2, height: bloomR * 2)),
                    with: .radialGradient(bloom, center: pos, startRadius: radius * 0.5, endRadius: bloomR)
                )
            }

            let circleRect = CGRect(x: pos.x - radius, y: pos.y - radius, width: radius * 2, height: radius * 2)
            let orbGrad = Gradient(colors: [
                Color.white.opacity(0.42 * opacity),
                clusterColor.opacity(opacity)
            ])
            context.fill(
                Path(ellipseIn: circleRect),
                with: .radialGradient(
                    orbGrad,
                    center: CGPoint(x: pos.x - radius * 0.28, y: pos.y - radius * 0.28),
                    startRadius: 0.5,
                    endRadius: radius * 1.35
                )
            )
            context.stroke(
                Path(ellipseIn: circleRect),
                with: .color(isSelected || isHovered ? fgPrimary : Color.white.opacity(isDark ? 0.28 * opacity : 0.65 * opacity)),
                lineWidth: isSelected || isHovered ? 2.0 : 1.0
            )

            // Atlas places labels radially outward; Orbital places cleanly below orb
            let shouldShowLabel = isSelected || isHovered || isTraced || (!isDimmed && (layoutMode == .atlas || zoomScale >= 0.62 || node.degree >= 3))
            if shouldShowLabel {
                let shortTitle = node.title.count > 24 ? String(node.title.prefix(22)) + "…" : node.title
                let labelPt: CGPoint
                if layoutMode == .atlas {
                    let ringCenter = worldToScreen(.zero, in: size)
                    let dx = pos.x - ringCenter.x
                    let dy = pos.y - ringCenter.y
                    let len = max(1, hypot(dx, dy))
                    let pad: CGFloat = radius + 16
                    labelPt = CGPoint(x: pos.x + (dx / len) * pad, y: pos.y + (dy / len) * pad)
                } else {
                    labelPt = CGPoint(x: pos.x, y: pos.y + radius + 13)
                }

                let estW = CGFloat(shortTitle.count) * 6.4 + 14
                let candidateRect = CGRect(x: labelPt.x - estW / 2, y: labelPt.y - 9, width: estW, height: 18)
                let overlaps = !(isSelected || isHovered || isTraced) && placedLabelRects.contains(where: { $0.intersects(candidateRect) })

                if !overlaps {
                    placedLabelRects.append(candidateRect)
                    if isSelected || isHovered || isTraced {
                        context.fill(Path(roundedRect: candidateRect, cornerRadius: 7), with: .color(panelBg.opacity(0.95)))
                        context.stroke(Path(roundedRect: candidateRect, cornerRadius: 7), with: .color(clusterColor.opacity(0.7)), lineWidth: 1)
                    }

                    let label = Text(shortTitle)
                        .font(.system(size: isSelected || isHovered ? 11.5 : 10.5, weight: isSelected || isHovered || isTraced ? .semibold : .medium))
                        .foregroundStyle(fgPrimary.opacity(isSelected || isHovered || isTraced ? 0.98 : (isDimmed ? 0.14 : 0.85)))
                    context.draw(label, at: labelPt, anchor: .center)
                }
            }
        }
    }

    private var relationLegendOverlay: some View {
        HStack(spacing: 12) {
            legendDot("Depends On", color: EdgeRelationType.dependsOn.color)
            legendDot("Implements", color: EdgeRelationType.implements.color)
            legendDot("[[WikiLink]]", color: EdgeRelationType.wikiLink.color)
            legendDot("Supersedes", color: EdgeRelationType.supersedes.color)
        }
        .padding(.horizontal, 12)
        .frame(height: AegisDS.buttonHeight)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: AegisDS.controlRadius))
        .overlay(RoundedRectangle(cornerRadius: AegisDS.controlRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
    }

    private func legendDot(_ title: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Overlays

    private var clusterBarOverlay: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Label("Knowledge Graph", systemImage: "point.3.connected.trianglepath.dotted")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(fgPrimary)

                Text("\(visibleNodeIDs.count) nodes • \(snapshot.edges.count) links • \(snapshot.clusters.count) clusters")
                    .font(.caption.monospaced())
                    .foregroundStyle(fgSecondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(panelBg.opacity(0.95))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(panelBorder, lineWidth: 1))
            .shadow(color: .black.opacity(isDark ? 0.25 : 0.06), radius: 6, y: 2)

            // Clickable cluster pills
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    clusterChip(id: nil, name: "All Clusters", count: snapshot.nodes.count, color: Color(red: 0.62, green: 0.52, blue: 1.0))
                    ForEach(snapshot.clusters) { cluster in
                        clusterChip(id: cluster.id, name: cluster.name, count: cluster.nodeIDs.count, color: cluster.color)
                    }
                }
            }
            .frame(maxWidth: 620)
        }
    }

    private func clusterChip(id: String?, name: String, count: Int, color: Color) -> some View {
        let isSelected = activeClusterFilterID == id
        return Button {
            activeClusterFilterID = (activeClusterFilterID == id) ? nil : id
        } label: {
            HStack(spacing: 6) {
                Circle()
                    .fill(color)
                    .frame(width: 7, height: 7)
                Text(name)
                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
                Text("\(count)")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(fgSecondary)
            }
            .foregroundStyle(fgPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(isSelected ? color.opacity(isDark ? 0.32 : 0.20) : panelBg.opacity(0.94))
            .clipShape(Capsule())
            .overlay(Capsule().stroke(isSelected ? color : panelBorder, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var settingsPanelOverlay: some View {
        @Bindable var store = store
        return VStack(alignment: .leading, spacing: 14) {
            // Header
            HStack {
                Label("Graph Controls", systemImage: "slider.horizontal.3")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(fgPrimary)
                Spacer()
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        isSettingsOpen = false
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(fgSecondary)
                        .frame(width: 24, height: 24)
                        .background(Color.primary.opacity(0.06))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }

            // Filter search
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundStyle(fgSecondary)
                TextField("Filter nodes or #tag...", text: $filterText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5))
                    .foregroundStyle(fgPrimary)
                if !filterText.isEmpty {
                    Button { filterText = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(fgSecondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(isDark ? Color.black.opacity(0.32) : Color.black.opacity(0.05))
            .clipShape(RoundedRectangle(cornerRadius: 8))

            // Cluster Mode (Clean 2x2 Grid — never overflows!)
            VStack(alignment: .leading, spacing: 7) {
                Text("GROUP BY")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(fgSecondary)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                    ForEach(GraphClusteringMode.allCases) { mode in
                        let selected = store.graphClusteringMode == mode
                        Button {
                            store.graphClusteringMode = mode
                        } label: {
                            Text(mode.rawValue)
                                .font(.system(size: 12, weight: selected ? .semibold : .medium))
                                .foregroundStyle(selected ? .white : fgPrimary.opacity(0.85))
                                .frame(maxWidth: .infinity)
                                .frame(height: 30)
                                .background(
                                    RoundedRectangle(cornerRadius: 7)
                                        .fill(selected ? AegisDS.accent : Color.primary.opacity(0.07))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Divider().overlay(panelBorder)

            // Display Toggles (Clean Right-Aligned Switches)
            VStack(spacing: 9) {
                toggleRow("Cluster Halos", isOn: $showClusterHulls)
                toggleRow("Shared-Tag Links", isOn: $store.graphIncludeSharedTags)
                toggleRow("Relation Labels", isOn: $showEdgeLabels)
                toggleRow("Show Unlinked Notes", isOn: $showOrphans)
            }

            Divider().overlay(panelBorder)

            // Forces (Clean Sliders)
            VStack(alignment: .leading, spacing: 8) {
                Text("LAYOUT FORCES")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(fgSecondary)
                forceSlider(title: "Repel", value: $simulation.repelForce, range: 800...5500)
                forceSlider(title: "Link Dist", value: $simulation.linkDistance, range: 45...180)
                forceSlider(title: "Cluster Pull", value: $simulation.clusterGravity, range: 0.01...0.14)
            }

            Divider().overlay(panelBorder)

            // Clean Action Buttons
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    Button {
                        isShowingLinkSheet = true
                    } label: {
                        Label("Link Docs", systemImage: "link")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 34)
                            .background(AegisDS.accent)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)

                    Button {
                        store.autoLinkHighConfidenceSuggestions()
                    } label: {
                        Label("Auto-Link", systemImage: "sparkles")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(fgPrimary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 34)
                            .background(Color.primary.opacity(0.08))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    simulation.resetLayout(snapshot: snapshot)
                    panOffset = .zero
                    zoomScale = 1.0
                } label: {
                    Label("Reset Layout & Center", systemImage: "arrow.counterclockwise")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(fgPrimary.opacity(0.9))
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .background(Color.primary.opacity(0.06))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .frame(width: 288)
        .background(panelBg.opacity(0.97))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(panelBorder, lineWidth: 1))
        .shadow(color: .black.opacity(isDark ? 0.42 : 0.12), radius: 16, y: 6)
    }

    private func toggleRow(_ title: String, isOn: Binding<Bool>) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 12.5))
                .foregroundStyle(fgPrimary.opacity(0.9))
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(AegisDS.accent)
        }
    }

    private func forceSlider(title: String, value: Binding<CGFloat>, range: ClosedRange<CGFloat>) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(fgSecondary)
                .frame(width: 72, alignment: .leading)
            Slider(value: value, in: range) { _ in
                simulation.reheat(to: 0.6)
            }
            .controlSize(.small)
            .tint(AegisDS.accent)
        }
    }

    private func selectedNodeHUD(_ node: KnowledgeNode) -> some View {
        let cluster = snapshot.clustersByID[node.clusterID]
        let outCount = snapshot.outgoingEdges(from: node.id, includeImplicit: false).count
        let inCount = snapshot.incomingEdges(to: node.id, includeImplicit: false).count

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: node.kind.systemImage)
                    .foregroundStyle(cluster?.color ?? node.kind.defaultColor)
                Text(node.title)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(fgPrimary)
                    .lineLimit(1)
                Spacer()
                Button {
                    selectedNodeID = nil
                    localDepthMode = 0
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption2.bold())
                        .foregroundStyle(fgSecondary)
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 8) {
                if let cluster {
                    Text(cluster.name)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(cluster.color.opacity(0.22))
                        .foregroundStyle(cluster.color)
                        .clipShape(Capsule())
                }
                Text("\(outCount) outgoing • \(inCount) backlinks")
                    .font(.caption2.monospaced())
                    .foregroundStyle(fgSecondary)
            }

            // Archify-style Trace Controls (Upstream / Downstream / Route)
            HStack(spacing: 6) {
                AegisFilterPillButton(
                    title: "Upstream",
                    isSelected: traceMode == .upstream
                ) {
                    traceMode = (traceMode == .upstream) ? .none : .upstream
                }

                AegisFilterPillButton(
                    title: "Downstream",
                    isSelected: traceMode == .downstream
                ) {
                    traceMode = (traceMode == .downstream) ? .none : .downstream
                }

                AegisFilterPillButton(
                    title: traceMode == .pickingRouteTarget ? "Click target..." : "Route",
                    isSelected: {
                        if case .pickingRouteTarget = traceMode { return true }
                        if case .route = traceMode { return true }
                        return false
                    }()
                ) {
                    if case .pickingRouteTarget = traceMode {
                        traceMode = .none
                    } else if case .route = traceMode {
                        traceMode = .none
                    } else {
                        traceMode = .pickingRouteTarget
                    }
                }
            }

            if let trace = activeTraceResult {
                Text(trace.label)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AegisDS.accent)
            }

            HStack(spacing: 8) {
                Button {
                    store.openNode(id: node.id)
                } label: {
                    Label("Open", systemImage: "arrow.up.right.square")
                }
                .buttonStyle(AegisPrimaryButtonStyle())

                Button {
                    localDepthMode = (localDepthMode + 1) % 3
                    simulation.reheat(to: 0.5)
                } label: {
                    Label(localDepthMode == 0 ? "Global" : "Local \(localDepthMode)-Hop", systemImage: "scope")
                }
                .buttonStyle(AegisSecondaryButtonStyle())

                Button {
                    isShowingLinkSheet = true
                } label: {
                    Label("Link", systemImage: "link")
                }
                .buttonStyle(AegisSecondaryButtonStyle())
            }
        }
        .padding(14)
        .frame(maxWidth: 400)
        .background(panelBg.opacity(0.96))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(panelBorder, lineWidth: 1))
        .shadow(color: .black.opacity(isDark ? 0.4 : 0.12), radius: 12)
    }

    private var zoomControlsOverlay: some View {
        HStack(spacing: 4) {
            Button {
                zoomScale = max(0.35, zoomScale - 0.18)
            } label: {
                Image(systemName: "minus")
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)

            Text("\(Int(zoomScale * 100))%")
                .font(.caption2.monospaced())
                .frame(width: 42)

            Button {
                zoomScale = min(2.8, zoomScale + 0.18)
            } label: {
                Image(systemName: "plus")
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)

            Divider().frame(height: 16).overlay(panelBorder)

            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    panOffset = .zero
                    zoomScale = 1.0
                }
            } label: {
                Image(systemName: "viewfinder")
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .help("Reset Zoom & Pan")
        }
        .foregroundStyle(fgPrimary.opacity(0.88))
        .padding(.horizontal, 6)
        .background(panelBg.opacity(0.95))
        .clipShape(RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(panelBorder, lineWidth: 1))
        .shadow(color: .black.opacity(isDark ? 0.25 : 0.08), radius: 6, y: 2)
    }

    private var emptyGraphState: some View {
        VStack(spacing: 14) {
            Image(systemName: "point.3.connected.trianglepath.dotted")
                .font(.system(size: 48))
                .foregroundStyle(AegisDS.accent)
            Text("Your Knowledge Graph is Empty")
                .font(.title3.bold())
                .foregroundStyle(fgPrimary)
            Text("Install a Docs Pack, link a local project Markdown folder, or create a Learning Path via MCP to see interconnected clusters here.")
                .font(.callout)
                .foregroundStyle(fgSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            HStack(spacing: 10) {
                Button("Manage Docs Packs") {
                    store.isShowingDocsetCatalog = true
                }
                .buttonStyle(AegisPrimaryButtonStyle())

                Button("Link Local Folder") {
                    store.linkLocalFolderViaPanel()
                }
                .buttonStyle(AegisSecondaryButtonStyle())
            }
        }
    }

    private func applyCurrentLayout(resetCamera: Bool) {
        switch layoutMode {
        case .cards:
            simulation.applyCardsLayout(snapshot: snapshot)
        case .atlas:
            simulation.applyAtlasLayout(snapshot: snapshot)
        case .orbital:
            simulation.applyOrbitalLayout(snapshot: snapshot)
        case .layered:
            simulation.applyLayeredLayout(snapshot: snapshot)
        }
        if resetCamera {
            withAnimation(.easeInOut(duration: 0.2)) {
                panOffset = .zero
                dragStartPan = .zero
                zoomScale = layoutMode == .cards ? 0.78 : 0.82
            }
        }
    }

    private func rebuildGraph(resetPositions: Bool) {
        snapshot = store.buildGraphSnapshot()
        applyCurrentLayout(resetCamera: resetPositions)
    }

    private func centerOnNode(_ nodeID: String) {
        guard let pos = simulation.bodies[nodeID]?.position else { return }
        withAnimation(.easeInOut(duration: 0.25)) {
            panOffset = CGSize(width: -pos.x * zoomScale, height: -pos.y * zoomScale)
        }
    }
}

// MARK: - Link Docs Sheet

struct LinkDocsSheet: View {
    @Environment(DocStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let snapshot: GraphSnapshot
    let initialSourceID: String?

    @State private var sourceID: String = ""
    @State private var targetID: String = ""
    @State private var relation: EdgeRelationType = .references
    @State private var note: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Link Two Docs in Knowledge Graph", systemImage: "link.badge.plus")
                    .font(.headline)
                Spacer()
                Button("Cancel") { dismiss() }
            }

            Form {
                Picker("From Document", selection: $sourceID) {
                    ForEach(snapshot.nodes) { node in
                        Text("\(node.title) (\(node.kind.displayName))").tag(node.id)
                    }
                }

                Picker("Relation Type", selection: $relation) {
                    ForEach(EdgeRelationType.manualCases) { rel in
                        Text(rel.displayName).tag(rel)
                    }
                }

                Picker("To Document", selection: $targetID) {
                    ForEach(snapshot.nodes.filter { $0.id != sourceID }) { node in
                        Text("\(node.title) (\(node.kind.displayName))").tag(node.id)
                    }
                }

                TextField("Optional context note (why they connect)...", text: $note)
            }
            .formStyle(.grouped)

            HStack {
                Text("Tip: You can also write [[Document Title]] inside Markdown notes to auto-link.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Create Link") {
                    store.addKnowledgeLink(
                        sourceID: sourceID,
                        targetID: targetID,
                        relation: relation,
                        note: note
                    )
                    dismiss()
                }
                .buttonStyle(AegisPrimaryButtonStyle())
                .disabled(sourceID.isEmpty || targetID.isEmpty || sourceID == targetID)
            }
        }
        .padding(18)
        .frame(width: 520)
        .onAppear {
            if let initID = initialSourceID, snapshot.nodesByID[initID] != nil {
                sourceID = initID
            } else {
                sourceID = snapshot.nodes.first?.id ?? ""
            }
            targetID = snapshot.nodes.first(where: { $0.id != sourceID })?.id ?? ""
        }
    }
}
