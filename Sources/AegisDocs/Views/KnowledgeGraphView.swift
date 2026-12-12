import SwiftUI

enum GraphLayoutMode: String, CaseIterable, Identifiable {
    case force = "Force"
    case layered = "Layered"

    var id: String { rawValue }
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

    /// Archify-style Layered / Hierarchical Layout (left-to-right topological columns by dependency depth, zero overlap).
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
        let colSpacing: CGFloat = 210
        let rowSpacing: CGFloat = 78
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
    @State private var canvasSize: CGSize = CGSize(width: 900, height: 650)

    // Interaction state
    @State private var hoveredNodeID: String?
    @State private var selectedNodeID: String?
    @State private var draggingNodeID: String?
    @State private var activeClusterFilterID: String?
    @State private var localDepthMode: Int = 0 // 0 = Global, 1 = 1-Hop, 2 = 2-Hop
    @State private var layoutMode: GraphLayoutMode = .force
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
                Button {
                    layoutMode = (layoutMode == .force) ? .layered : .force
                    if layoutMode == .layered {
                        simulation.applyLayeredLayout(snapshot: snapshot)
                        panOffset = .zero
                    } else {
                        simulation.resetLayout(snapshot: snapshot)
                    }
                } label: {
                    Label(layoutMode == .force ? "Layered" : "Force", systemImage: layoutMode == .force ? "square.split.2x2" : "sparkles.rectangle.stack")
                }
                .buttonStyle(AegisSecondaryButtonStyle())
                .help("Switch between Force-Directed and Layered Architecture Layout")

                Menu {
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
                        Text("Export")
                            .font(.system(size: 13, weight: .medium))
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
                .fixedSize()

                Button {
                    store.autoLinkHighConfidenceSuggestions()
                } label: {
                    Label("Auto-Link", systemImage: "sparkles")
                }
                .buttonStyle(AegisSecondaryButtonStyle())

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
                            simulation.reheat(to: 0.45)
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
                                simulation.reheat(to: 0.45)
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
            .drawingGroup()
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
                            simulation.reheat(to: 0.35)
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
            .gesture(
                MagnifyGesture()
                    .onChanged { val in
                        zoomScale = max(0.20, min(2.5, val.magnification))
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
            let radius = nodeRadius(for: node) * zoomScale + 6
            if hypot(screenPoint.x - screenPos.x, screenPoint.y - screenPos.y) <= radius {
                return node.id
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
        for cluster in snapshot.clusters {
            let memberPositions: [CGPoint] = cluster.nodeIDs.compactMap { id in
                guard visible.contains(id), let pos = simulation.bodies[id]?.position else { return nil }
                return worldToScreen(pos, in: size)
            }
            guard !memberPositions.isEmpty else { continue }

            let avgX = memberPositions.map(\.x).reduce(0, +) / CGFloat(memberPositions.count)
            let avgY = memberPositions.map(\.y).reduce(0, +) / CGFloat(memberPositions.count)
            let center = CGPoint(x: avgX, y: avgY)
            let maxDist = memberPositions.map { hypot($0.x - center.x, $0.y - center.y) }.max() ?? 36
            let hullRadius = max(72 * zoomScale, maxDist + 56 * zoomScale)

            let isDimmed = highlighted != nil && cluster.nodeIDs.allSatisfy { !(highlighted?.contains($0) ?? false) }
            let opacityScale: Double = isDimmed ? 0.22 : 1.0

            // Soft radial nebula glow (no harsh dashed circle!)
            let hullRect = CGRect(
                x: center.x - hullRadius,
                y: center.y - hullRadius,
                width: hullRadius * 2,
                height: hullRadius * 2
            )
            let nebula = Gradient(stops: [
                .init(color: cluster.color.opacity((isDark ? 0.14 : 0.11) * opacityScale), location: 0.0),
                .init(color: cluster.color.opacity((isDark ? 0.05 : 0.04) * opacityScale), location: 0.65),
                .init(color: cluster.color.opacity(0.0), location: 1.0)
            ])
            context.fill(
                Path(ellipseIn: hullRect),
                with: .radialGradient(nebula, center: center, startRadius: 4, endRadius: hullRadius)
            )

            // Crisp floating cluster pill badge at top of aura
            let titleStr = cluster.name.uppercased()
            let badgeW = max(74, CGFloat(titleStr.count) * 6.5 + 24)
            let badgeH: CGFloat = 20
            let badgeCenter = CGPoint(x: center.x, y: center.y - hullRadius * 0.72)
            let badgeRect = CGRect(x: badgeCenter.x - badgeW / 2, y: badgeCenter.y - badgeH / 2, width: badgeW, height: badgeH)

            context.fill(
                Path(roundedRect: badgeRect, cornerRadius: 10),
                with: .color((isDark ? Color.black : Color.white).opacity(0.55 * opacityScale))
            )
            context.stroke(
                Path(roundedRect: badgeRect, cornerRadius: 10),
                with: .color(cluster.color.opacity(0.42 * opacityScale)),
                lineWidth: 1
            )
            let labelText = Text(titleStr)
                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                .foregroundStyle(cluster.color.opacity(0.95 * opacityScale))
            context.draw(labelText, at: badgeCenter, anchor: .center)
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

            // Subtle quadratic Bezier curve so edges look organic & never overlap stiffly
            let dx = pB.x - pA.x
            let dy = pB.y - pA.y
            let dist = max(1, hypot(dx, dy))
            let curveSign: CGFloat = (edge.sourceID < edge.targetID) ? 1.0 : -1.0
            let curvature: CGFloat = edge.isImplicit ? 0.0 : min(26, dist * 0.12) * curveSign
            let ctrl = CGPoint(
                x: (pA.x + pB.x) / 2 - (dy / dist) * curvature,
                y: (pA.y + pB.y) / 2 + (dx / dist) * curvature
            )

            var path = Path()
            path.move(to: pA)
            path.addQuadCurve(to: pB, control: ctrl)

            let lineWidth: CGFloat = isDirectlyFocused ? 2.4 : (edge.isImplicit ? 0.85 : 1.55)
            let edgeColor: Color
            if isDirectlyFocused {
                edgeColor = edge.relation.color.opacity(0.95)
            } else if isDimmed {
                edgeColor = isDark ? Color.white.opacity(0.04) : Color.black.opacity(0.04)
            } else {
                edgeColor = edge.isImplicit
                    ? (isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.10))
                    : edge.relation.color.opacity(isDark ? 0.62 : 0.72)
            }

            // Soft outer glow on focused edges
            if isDirectlyFocused && !edge.isImplicit {
                context.stroke(path, with: .color(edge.relation.color.opacity(0.28)), lineWidth: 6)
            }

            if edge.isImplicit {
                context.stroke(path, with: .color(edgeColor), style: StrokeStyle(lineWidth: lineWidth, dash: [3, 5]))
            } else {
                context.stroke(path, with: .color(edgeColor), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            }

            // Sleek directional chevron along the Bezier tangent near target
            if !edge.isImplicit && !isDimmed {
                let t: CGFloat = 0.82
                let mt = 1 - t
                let pt = CGPoint(
                    x: mt * mt * pA.x + 2 * mt * t * ctrl.x + t * t * pB.x,
                    y: mt * mt * pA.y + 2 * mt * t * ctrl.y + t * t * pB.y
                )
                let tx = 2 * mt * (ctrl.x - pA.x) + 2 * t * (pB.x - ctrl.x)
                let ty = 2 * mt * (ctrl.y - pA.y) + 2 * t * (pB.y - ctrl.y)
                let angle = atan2(ty, tx)
                let arrowLen: CGFloat = isDirectlyFocused ? 7.5 : 6.0
                var arrow = Path()
                arrow.move(to: pt)
                arrow.addLine(to: CGPoint(x: pt.x - arrowLen * cos(angle - .pi / 5.5), y: pt.y - arrowLen * sin(angle - .pi / 5.5)))
                arrow.move(to: pt)
                arrow.addLine(to: CGPoint(x: pt.x - arrowLen * cos(angle + .pi / 5.5), y: pt.y - arrowLen * sin(angle + .pi / 5.5)))
                context.stroke(arrow, with: .color(edgeColor), style: StrokeStyle(lineWidth: isDirectlyFocused ? 2.0 : 1.5, lineCap: .round))
            }

            // Clean relation pill on focused edges or when labels toggled on
            if (showEdgeLabels || isDirectlyFocused) && !edge.isImplicit && zoomScale > 0.55 {
                let mid = CGPoint(
                    x: 0.25 * pA.x + 0.5 * ctrl.x + 0.25 * pB.x,
                    y: 0.25 * pA.y + 0.5 * ctrl.y + 0.25 * pB.y
                )
                let txt = edge.relation.displayName
                let pillW = CGFloat(txt.count) * 5.6 + 12
                let pillRect = CGRect(x: mid.x - pillW / 2, y: mid.y - 8, width: pillW, height: 16)
                context.fill(Path(roundedRect: pillRect, cornerRadius: 6), with: .color(panelBg.opacity(0.92)))
                context.stroke(Path(roundedRect: pillRect, cornerRadius: 6), with: .color(edgeColor.opacity(0.6)), lineWidth: 0.8)
                let label = Text(txt)
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(edgeColor)
                context.draw(label, at: mid, anchor: .center)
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
            let isDimmed = (highlighted != nil) && !(highlighted?.contains(node.id) ?? false)

            let clusterColor = snapshot.clustersByID[node.clusterID]?.color ?? node.kind.defaultColor
            let opacity: Double = isDimmed ? 0.14 : 1.0

            // Ambient radial bloom for hubs, hovered, or selected nodes
            if isSelected || isHovered || (!isDimmed && node.degree >= 4) {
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

            // Jewel-like orb fill with subtle specular gradient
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

            // Crisp ring stroke
            context.stroke(
                Path(ellipseIn: circleRect),
                with: .color(isSelected || isHovered ? fgPrimary : Color.white.opacity(isDark ? 0.28 * opacity : 0.65 * opacity)),
                lineWidth: isSelected || isHovered ? 2.0 : 1.0
            )

            // Node title label with Archify-style collision avoidance (always shows hovered/selected/traced)
            let isTraced = activeTraceResult?.nodes.contains(node.id) ?? false
            let shouldShowLabel = isSelected || isHovered || isTraced || (!isDimmed && (zoomScale >= 0.65 || node.degree >= 3))
            if shouldShowLabel {
                let shortTitle = node.title.count > 26 ? String(node.title.prefix(24)) + "…" : node.title
                let labelPt = CGPoint(x: pos.x, y: pos.y + radius + 13)
                let estW = CGFloat(shortTitle.count) * 6.5 + 16
                let candidateRect = CGRect(x: labelPt.x - estW / 2, y: labelPt.y - 10, width: estW, height: 20)
                let overlaps = !(isSelected || isHovered || isTraced) && placedLabelRects.contains(where: { $0.intersects(candidateRect) })

                if !overlaps {
                    placedLabelRects.append(candidateRect)
                    if isSelected || isHovered || isTraced {
                        context.fill(Path(roundedRect: candidateRect, cornerRadius: 7), with: .color(panelBg.opacity(0.95)))
                        context.stroke(Path(roundedRect: candidateRect, cornerRadius: 7), with: .color(clusterColor.opacity(0.7)), lineWidth: 1)
                    }

                    let label = Text(shortTitle)
                        .font(.system(size: isSelected || isHovered ? 11.5 : 10.5, weight: isSelected || isHovered || isTraced ? .semibold : .medium))
                        .foregroundStyle(fgPrimary.opacity(isSelected || isHovered || isTraced ? 0.98 : (isDimmed ? 0.14 : 0.82)))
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
            simulation.reheat(to: 0.45)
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
                                        .fill(selected ? Color(red: 0.54, green: 0.42, blue: 0.98) : Color.primary.opacity(0.07))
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
                            .background(Color(red: 0.54, green: 0.42, blue: 0.98))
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
                .tint(Color(red: 0.54, green: 0.42, blue: 0.98))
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
            .tint(Color(red: 0.54, green: 0.42, blue: 0.98))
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
                .foregroundStyle(Color(red: 0.56, green: 0.44, blue: 1.0))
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

    private func rebuildGraph(resetPositions: Bool) {
        snapshot = store.buildGraphSnapshot()
        if layoutMode == .layered {
            simulation.applyLayeredLayout(snapshot: snapshot)
        } else if resetPositions {
            simulation.resetLayout(snapshot: snapshot)
        } else {
            simulation.sync(with: snapshot)
            simulation.prewarm(snapshot: snapshot, visibleIDs: visibleNodeIDs, steps: 45)
        }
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
                .buttonStyle(.borderedProminent)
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
