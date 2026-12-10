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

    private let accentViolet = Color(red: 0.56, green: 0.44, blue: 1.0)

    var body: some View {
        let liveBlueprint = store.blueprint(for: blueprint.id) ?? blueprint
        let snapshot = store.buildGraphSnapshot(includeSharedTags: false)
        let outdatedMap = snapshot.supersededByMap()

        VStack(spacing: 0) {
            // Header bar
            HStack(spacing: 12) {
                Label("Project Blueprint", systemImage: "compass.drawing")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(accentViolet)

                Picker("Status", selection: $draftStatus) {
                    ForEach(BlueprintStatus.allCases) { st in
                        Label(st.rawValue, systemImage: st.icon).tag(st)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 240)
                .onChange(of: draftStatus) { _, _ in saveBlueprint() }

                Spacer()

                Button {
                    let context = store.buildMarkdownContext(for: liveBlueprint)
                    store.copyToClipboard(context, label: "Copied Blueprint AI Context!")
                    copiedContext = true
                    Task {
                        try? await Task.sleep(for: .seconds(1.8))
                        copiedContext = false
                    }
                } label: {
                    Label(copiedContext ? "Copied AI Context!" : "Copy AI Build Context", systemImage: copiedContext ? "checkmark" : "sparkles")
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
            .padding(.horizontal, AegisDS.topBarHorizontal)
            .frame(height: AegisDS.topBarHeight)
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
                .textFieldStyle(.roundedBorder)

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
