import SwiftUI

struct BlueprintView: View {
    @Environment(DocStore.self) private var store
    let blueprint: ProjectBlueprint

    @State private var draftTitle: String = ""
    @State private var draftGoal: String = ""
    @State private var draftStatus: BlueprintStatus = .planning
    @State private var draftNotes: String = ""
    @State private var newTaskTitle: String = ""
    @State private var isShowingDocPicker: Bool = false
    @State private var docPickerQuery: String = ""
    @State private var copiedContext: Bool = false
    @State private var isConfirmingDelete: Bool = false
    @State private var isExplainerMode: Bool = false
    @State private var focusedExplainerNodeID: String? = nil

    private var accentViolet: Color { AegisDS.accent }

    var body: some View {
        let liveBlueprint = store.blueprint(for: blueprint.id) ?? blueprint
        let snapshot = store.buildGraphSnapshot(includeSharedTags: false)
        let outdatedMap = snapshot.supersededByMap()

        VStack(spacing: 0) {
            // Responsive Header Bar (never squishes on narrow windows)
            ViewThatFits(in: .horizontal) {
                blueprintHeaderRow(liveBlueprint: liveBlueprint, snapshot: snapshot)
                    .padding(.horizontal, AegisDS.topBarHorizontal)
                    .frame(height: AegisDS.topBarHeight)

                ScrollView(.horizontal, showsIndicators: false) {
                    blueprintHeaderRow(liveBlueprint: liveBlueprint, snapshot: snapshot)
                        .padding(.horizontal, AegisDS.topBarHorizontal)
                        .frame(height: AegisDS.topBarHeight)
                }
            }
            .background(.bar)
            .alert("Delete Blueprint \"\(liveBlueprint.title)\"?", isPresented: $isConfirmingDelete) {
                Button("Cancel", role: .cancel) {}
                Button("Delete", role: .destructive) {
                    store.deleteBlueprint(liveBlueprint)
                }
            } message: {
                Text("Linked docs themselves will not be deleted, only this Blueprint.")
            }

            Divider().opacity(0.5)

            if isExplainerMode {
                explainerLayout(liveBlueprint: liveBlueprint, snapshot: snapshot, outdatedMap: outdatedMap)
            } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // Title & Goal
                    VStack(alignment: .leading, spacing: 8) {
                        TextField("Blueprint Title (e.g., Auth Service v2)", text: $draftTitle)
                            .textFieldStyle(.plain)
                            .font(.system(size: 28, weight: .bold))
                            .onChange(of: draftTitle) { _, _ in saveBlueprint() }

                        TextField("What are you building? Define scope, target architecture, or success criteria...", text: $draftGoal, axis: .vertical)
                            .textFieldStyle(.plain)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .lineLimit(1...4)
                            .onChange(of: draftGoal) { _, _ in saveBlueprint() }
                    }

                    // Support Docs Pack
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("Linked Support Docs (\(liveBlueprint.linkedNodeIDs.count))", systemImage: "books.vertical.fill")
                                .font(.headline)
                            Spacer()
                            Button {
                                isShowingDocPicker.toggle()
                            } label: {
                                Label("Add Support Doc", systemImage: "plus")
                            }
                            .buttonStyle(AegisSecondaryButtonStyle())
                            .popover(isPresented: $isShowingDocPicker, arrowEdge: .bottom) {
                                supportDocPicker(blueprint: liveBlueprint, snapshot: snapshot)
                            }
                        }

                        if liveBlueprint.linkedNodeIDs.isEmpty {
                            Text("Attach notes, API specs, snippets, courses, or MCP findings that support building this project.")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .padding(16)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.primary.opacity(0.04))
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        } else {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 10)], spacing: 10) {
                                ForEach(liveBlueprint.linkedNodeIDs, id: \.self) { nodeID in
                                    if let node = snapshot.nodesByID[nodeID] {
                                        let isOutdated = outdatedMap[node.id] != nil
                                        HStack(spacing: 10) {
                                            Image(systemName: node.kind.systemImage)
                                                .font(.callout)
                                                .foregroundStyle(node.kind.defaultColor)
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(node.title)
                                                    .font(.callout.weight(.medium))
                                                    .lineLimit(1)
                                                HStack(spacing: 5) {
                                                    Text(node.kind.displayName)
                                                        .font(.caption2)
                                                        .foregroundStyle(.secondary)
                                                    if isOutdated {
                                                        Text("NEEDS UPDATE")
                                                            .font(.system(size: 8.5, weight: .bold))
                                                            .padding(.horizontal, 5)
                                                            .padding(.vertical, 1)
                                                            .background(Color.red.opacity(0.18))
                                                            .foregroundStyle(.red)
                                                            .clipShape(Capsule())
                                                    }
                                                }
                                            }
                                            Spacer()
                                            Button {
                                                store.removeNode(nodeID, fromBlueprint: liveBlueprint.id)
                                            } label: {
                                                Image(systemName: "xmark")
                                                    .font(.caption2.bold())
                                                    .foregroundStyle(.tertiary)
                                            }
                                            .buttonStyle(.plain)
                                        }
                                        .padding(AegisDS.cardPadding)
                                        .background(AegisDS.cardFill)
                                        .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
                                        .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(isOutdated ? Color.red.opacity(0.35) : AegisDS.cardBorder, lineWidth: 1))
                                        .contentShape(Rectangle())
                                        .onTapGesture {
                                            store.openNode(id: node.id)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Architecture Checklist
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("Build Checklist (\(liveBlueprint.completedTasksCount)/\(liveBlueprint.tasks.count))", systemImage: "checklist")
                                .font(.headline)
                            Spacer()
                        }

                        VStack(spacing: 6) {
                            ForEach(liveBlueprint.tasks) { task in
                                HStack(spacing: 10) {
                                    Button {
                                        store.toggleBlueprintTask(blueprintID: liveBlueprint.id, taskID: task.id)
                                    } label: {
                                        Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle")
                                            .font(.title3)
                                            .foregroundStyle(task.isDone ? .green : .secondary)
                                    }
                                    .buttonStyle(.plain)

                                    Text(task.title)
                                        .font(.callout)
                                        .strikethrough(task.isDone, color: .secondary)
                                        .foregroundStyle(task.isDone ? .secondary : .primary)

                                    Spacer()

                                    Button {
                                        store.deleteBlueprintTask(blueprintID: liveBlueprint.id, taskID: task.id)
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.caption)
                                            .foregroundStyle(.tertiary)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Color.primary.opacity(0.04))
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            }

                            HStack(spacing: 8) {
                                TextField("Add build milestone or architecture task...", text: $newTaskTitle)
                                    .textFieldStyle(.plain)
                                    .font(.callout)
                                    .onSubmit { addTask(to: liveBlueprint.id) }

                                Button("Add") {
                                    addTask(to: liveBlueprint.id)
                                }
                                .buttonStyle(AegisSecondaryButtonStyle())
                                .disabled(newTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color.primary.opacity(0.03))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.08), lineWidth: 1))
                        }
                    }

                    // Architecture Decision Notes (Markdown)
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Architecture Notes & Decisions (Markdown)", systemImage: "doc.text")
                            .font(.headline)

                        TextEditor(text: $draftNotes)
                            .font(.system(size: 13.5, design: .monospaced))
                            .frame(minHeight: 180)
                            .padding(10)
                            .background(Color.primary.opacity(0.035))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(0.08), lineWidth: 1))
                            .onChange(of: draftNotes) { _, _ in saveBlueprint() }
                    }
                }
                .padding(.horizontal, 32)
                .padding(.vertical, 28)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            }
        }
        .background(Color(nsColor: .textBackgroundColor))
        .onAppear { loadFrom(liveBlueprint) }
        .onChange(of: blueprint.id) { _, _ in loadFrom(liveBlueprint) }
    }

    private func supportDocPicker(blueprint: ProjectBlueprint, snapshot: GraphSnapshot) -> some View {
        let existing = Set(blueprint.linkedNodeIDs)
        let q = docPickerQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let candidates = snapshot.nodes.filter { node in
            !existing.contains(node.id) && (q.isEmpty || node.title.lowercased().contains(q) || node.category.lowercased().contains(q))
        }

        return VStack(alignment: .leading, spacing: 8) {
            Text("Attach Support Doc to Blueprint")
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)

            TextField("Search notes, snippets, courses, files...", text: $docPickerQuery)
                .textFieldStyle(AegisTextFieldStyle())

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(candidates.prefix(25)) { node in
                        Button {
                            store.addNode(node.id, toBlueprint: blueprint.id)
                            isShowingDocPicker = false
                            docPickerQuery = ""
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: node.kind.systemImage)
                                    .foregroundStyle(node.kind.defaultColor)
                                Text(node.title)
                                    .font(.callout)
                                    .lineLimit(1)
                                Spacer()
                                Text(node.kind.displayName)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxHeight: 260)
        }
        .padding(12)
        .frame(width: 340)
    }

    private func explainerLayout(
        liveBlueprint: ProjectBlueprint,
        snapshot: GraphSnapshot,
        outdatedMap: [String: String]
    ) -> some View {
        let linkedNodes: [KnowledgeNode] = liveBlueprint.linkedNodeIDs.compactMap { snapshot.nodesByID[$0] }
        let linkedSet = Set(linkedNodes.map(\.id))
        let linkedEdges = snapshot.edges.filter { !($0.isImplicit) && linkedSet.contains($0.sourceID) && linkedSet.contains($0.targetID) }
        let progress = liveBlueprint.tasks.isEmpty ? 1.0 : Double(liveBlueprint.completedTasksCount) / Double(liveBlueprint.tasks.count)

        return HSplitView {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Conclusion-First Card
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: liveBlueprint.status.icon)
                                .foregroundStyle(liveBlueprint.status.color)
                            Text("CONCLUSION & GOAL")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(liveBlueprint.status.color)
                            Spacer()
                            Text("\(liveBlueprint.completedTasksCount)/\(liveBlueprint.tasks.count) tasks")
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                        Text(liveBlueprint.title)
                            .font(.title2.bold())
                        if !liveBlueprint.goal.isEmpty {
                            Text(liveBlueprint.goal)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                        ProgressView(value: progress)
                            .tint(AegisDS.accent)
                    }
                    .padding(18)
                    .background(AegisDS.cardFill)
                    .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
                    .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.accent.opacity(0.32), lineWidth: 1))

                    if !liveBlueprint.tasks.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("EXECUTION STEPS")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                            ForEach(Array(liveBlueprint.tasks.enumerated()), id: \.element.id) { idx, task in
                                HStack(spacing: 10) {
                                    Text("\(idx + 1)")
                                        .font(.caption.monospaced().bold())
                                        .frame(width: 24, height: 24)
                                        .background(task.isDone ? Color.green.opacity(0.18) : AegisDS.accent.opacity(0.16))
                                        .foregroundStyle(task.isDone ? .green : AegisDS.accent)
                                        .clipShape(Circle())
                                    Text(task.title)
                                        .font(.callout)
                                        .strikethrough(task.isDone)
                                    Spacer()
                                    Button {
                                        store.toggleBlueprintTask(blueprintID: liveBlueprint.id, taskID: task.id)
                                    } label: {
                                        Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(task.isDone ? .green : .secondary)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(10)
                                .background(AegisDS.cardFill)
                                .clipShape(RoundedRectangle(cornerRadius: 9))
                            }
                        }
                    }

                    if !draftNotes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("ARCHITECTURE EXPLAINER")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                            ObsidianMarkdownRenderer(markdown: draftNotes) { targetTitle in
                                if let match = store.items.first(where: { $0.title.caseInsensitiveCompare(targetTitle) == .orderedSame }) {
                                    store.openInTab(match)
                                }
                            }
                        }
                    }
                }
                .padding(24)
            }
            .frame(minWidth: 420)

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("Interactive Support Map", systemImage: "point.3.connected.trianglepath.dotted")
                        .font(.callout.weight(.semibold))
                    Spacer()
                    Text("\(linkedNodes.count) docs • \(linkedEdges.count) links")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                }

                if linkedNodes.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "link.badge.plus")
                            .font(.largeTitle)
                            .foregroundStyle(.tertiary)
                        Text("Attach support docs in Edit Mode to visualize their live architecture graph here.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    GeometryReader { geo in
                        let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
                        let radius = min(geo.size.width, geo.size.height) * 0.34
                        let posMap: [String: CGPoint] = Dictionary(uniqueKeysWithValues: linkedNodes.enumerated().map { idx, n in
                            let angle = (CGFloat(idx) / CGFloat(max(1, linkedNodes.count))) * .pi * 2 - .pi / 2
                            let pt = linkedNodes.count == 1
                                ? center
                                : CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
                            return (n.id, pt)
                        })

                        ZStack {
                            Canvas { ctx, _ in
                                for edge in linkedEdges {
                                    guard let a = posMap[edge.sourceID], let b = posMap[edge.targetID] else { continue }
                                    let isHi = focusedExplainerNodeID == nil || edge.sourceID == focusedExplainerNodeID || edge.targetID == focusedExplainerNodeID
                                    var path = Path()
                                    path.move(to: a)
                                    path.addLine(to: b)
                                    ctx.stroke(path, with: .color(edge.relation.color.opacity(isHi ? 0.8 : 0.16)), lineWidth: isHi ? 2 : 1)
                                }
                            }

                            ForEach(linkedNodes) { node in
                                if let pt = posMap[node.id] {
                                    let isFocused = (focusedExplainerNodeID == node.id)
                                    let isOutdated = outdatedMap[node.id] != nil
                                    Button {
                                        focusedExplainerNodeID = (focusedExplainerNodeID == node.id) ? nil : node.id
                                    } label: {
                                        VStack(spacing: 4) {
                                            Image(systemName: node.kind.systemImage)
                                                .font(.caption)
                                                .foregroundStyle(isOutdated ? .red : AegisDS.accent)
                                            Text(node.title)
                                                .font(.caption2.weight(.semibold))
                                                .lineLimit(2)
                                                .multilineTextAlignment(.center)
                                        }
                                        .padding(8)
                                        .frame(width: 118)
                                        .background(isFocused ? AegisDS.accent.opacity(0.18) : Color(nsColor: .controlBackgroundColor))
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(isFocused ? AegisDS.accent : (isOutdated ? Color.red.opacity(0.5) : AegisDS.cardBorder), lineWidth: isFocused ? 1.8 : 1))
                                    }
                                    .buttonStyle(.plain)
                                    .position(pt)
                                    .onTapGesture(count: 2) {
                                        store.openNode(id: node.id)
                                    }
                                }
                            }
                        }
                    }
                    .background(AegisDS.cardFill)
                    .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
                    .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))

                    if let focusedID = focusedExplainerNodeID, let focusedNode = snapshot.nodesByID[focusedID] {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(focusedNode.title)
                                    .font(.callout.weight(.semibold))
                                Text(focusedNode.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Open Doc") {
                                store.openNode(id: focusedNode.id)
                            }
                            .buttonStyle(AegisPrimaryButtonStyle())
                        }
                        .padding(12)
                        .background(AegisDS.cardFill)
                        .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
                    }
                }
            }
            .padding(20)
            .frame(minWidth: 320, idealWidth: 380)
        }
    }

    private func blueprintHeaderRow(liveBlueprint: ProjectBlueprint, snapshot: GraphSnapshot) -> some View {
        HStack(spacing: 10) {
            Label("Blueprint", systemImage: "compass.drawing")
                .font(.callout.weight(.semibold))
                .foregroundStyle(accentViolet)
                .fixedSize()

            // Compact Status Dropdown (replaces 4 wide pills that squished on narrow windows)
            Menu {
                ForEach(BlueprintStatus.allCases) { st in
                    Button {
                        draftStatus = st
                        saveBlueprint()
                    } label: {
                        Label(draftStatus == st ? "\(st.rawValue) ✓" : st.rawValue, systemImage: "circle.fill")
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Circle().fill(draftStatus.color).frame(width: 7, height: 7)
                    Text(draftStatus.rawValue)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .foregroundStyle(draftStatus.color)
                .padding(.horizontal, 12)
                .frame(height: AegisDS.buttonHeight)
                .background(RoundedRectangle(cornerRadius: AegisDS.controlRadius).fill(draftStatus.color.opacity(0.14)))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()

            Spacer(minLength: 12)

            Button {
                withAnimation(.easeInOut(duration: 0.16)) {
                    isExplainerMode.toggle()
                }
            } label: {
                Label(isExplainerMode ? "Edit Mode" : "Explainer", systemImage: isExplainerMode ? "pencil" : "sparkles.rectangle.stack")
            }
            .buttonStyle(AegisSecondaryButtonStyle())
            .help("Toggle Conclusion-First Interactive Explainer Layout")

            Button {
                let linkedSummaries: [(String, String, String)] = liveBlueprint.linkedNodeIDs.compactMap { nid in
                    guard let n = snapshot.nodesByID[nid] else { return nil }
                    return (n.title, n.subtitle, n.kind.displayName)
                }
                let steps = liveBlueprint.tasks.map { ($0.title, $0.isDone) }
                if InteractiveExporterService.exportOnePageExplainerHTML(
                    title: liveBlueprint.title,
                    conclusion: liveBlueprint.goal,
                    steps: steps,
                    notesMarkdown: liveBlueprint.notesMarkdown,
                    linkedDocs: linkedSummaries
                ) {
                    store.showToast("Exported One-Page Explainer HTML")
                }
            } label: {
                Label("Export HTML", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(AegisSecondaryButtonStyle())
            .help("Export standalone One-Page Explainer HTML")

            Button {
                let context = store.buildMarkdownContext(for: liveBlueprint)
                store.copyToClipboard(context, label: "Copied Blueprint AI Context!")
                copiedContext = true
                Task {
                    try? await Task.sleep(for: .seconds(1.8))
                    copiedContext = false
                }
            } label: {
                Label(copiedContext ? "Copied!" : "Copy AI Context", systemImage: copiedContext ? "checkmark" : "sparkles")
            }
            .buttonStyle(AegisPrimaryButtonStyle(tint: copiedContext ? .green : AegisDS.accent))

            Button(role: .destructive) {
                isConfirmingDelete = true
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(AegisIconButtonStyle(isDestructive: true))
            .help("Delete Blueprint")
        }
    }

    private func loadFrom(_ bp: ProjectBlueprint) {
        draftTitle = bp.title
        draftGoal = bp.goal
        draftStatus = bp.status
        draftNotes = bp.notesMarkdown
    }

    private func saveBlueprint() {
        guard var current = store.blueprint(for: blueprint.id) else { return }
        current.title = draftTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Untitled Blueprint" : draftTitle
        current.goal = draftGoal
        current.status = draftStatus
        current.notesMarkdown = draftNotes
        current.updatedAt = Date()
        store.updateBlueprint(current)
    }

    private func addTask(to blueprintID: UUID) {
        let clean = newTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        store.addBlueprintTask(blueprintID: blueprintID, title: clean)
        newTaskTitle = ""
    }
}
