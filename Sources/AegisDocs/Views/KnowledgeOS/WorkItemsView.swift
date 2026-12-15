import SwiftUI

struct WorkItemsView: View {
    @Environment(DocStore.self) private var store
    @Bindable private var kos = KnowledgeOS.shared
    var onOpenDoc: (DocItem) -> Void

    @State private var typeFilter: WorkItemType? = nil
    @State private var query = ""
    @State private var editing: WorkItem? = nil
    @State private var isCreating = false
    @State private var pollTask: Task<Void, Never>? = nil

    private var visible: [WorkItem] {
        let q = query.lowercased().trimmingCharacters(in: .whitespaces)
        return kos.workItems.filter { item in
            (typeFilter == nil || item.type == typeFilter) &&
            (q.isEmpty || item.title.lowercased().contains(q) || (item.repo ?? "").lowercased().contains(q))
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                KOSScreenHeader(title: "Work Items",
                                subtitle: "Ideas, PRDs, bugs and tasks: the spec that humans and AI agents work from. Agents pick up Ready items via MCP.") {
                    Button {
                        isCreating = true
                    } label: { Label("New", systemImage: "plus") }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut("n", modifiers: [.command, .shift])
                }
                HStack(spacing: 8) {
                    typeChip(nil, "All")
                    ForEach(WorkItemType.allCases) { typeChip($0, $0.label) }
                    Spacer()
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField("Filter…", text: $query).textFieldStyle(.plain)
                    }
                    .padding(.horizontal, 10).frame(width: 220, height: 28)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05)))
                }
            }
            .padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 12)
            Divider().opacity(0.5)

            if kos.workItems.isEmpty {
                KOSEmptyState(icon: "tray.full", title: "No work items yet",
                              message: "Capture an idea, PRD or bug here, or from your IDE with the MCP tool create_work_item.")
                    .frame(maxHeight: .infinity)
            } else {
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(WorkItemStatus.allCases) { status in
                            column(status)
                        }
                    }
                    .padding(20)
                }
            }
        }
        .sheet(item: $editing) { item in
            WorkItemDetailSheet(item: item, onOpenDoc: { doc in editing = nil; onOpenDoc(doc) })
        }
        .sheet(isPresented: $isCreating) {
            WorkItemDetailSheet(item: WorkItem(type: .idea, title: ""), isNew: true, onOpenDoc: onOpenDoc)
        }
        .onAppear {
            // Pick up items created/claimed by agents through MCP while this screen is open.
            pollTask = Task {
                while !Task.isCancelled {
                    kos.reloadWorkItemsIfChangedOnDisk()
                    try? await Task.sleep(for: .seconds(3))
                }
            }
        }
        .onDisappear { pollTask?.cancel() }
    }

    private func typeChip(_ type: WorkItemType?, _ label: String) -> some View {
        let selected = typeFilter == type
        let count = type == nil ? kos.workItems.count : kos.workItems.filter { $0.type == type }.count
        return Button { typeFilter = type } label: {
            HStack(spacing: 5) {
                if let type { Image(systemName: type.icon).font(.system(size: 10.5)).foregroundStyle(type.tint) }
                Text(label).font(.system(size: 12, weight: .medium))
                Text("\(count)").font(.system(size: 10.5, weight: .bold, design: .rounded)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10).frame(height: 26)
            .background(Capsule().fill(selected ? AegisDS.accent.opacity(0.16) : Color.primary.opacity(0.05)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func column(_ status: WorkItemStatus) -> some View {
        let items = visible.filter { $0.status == status }.sorted { ($0.priorityRank, $1.updatedAt) < ($1.priorityRank, $0.updatedAt) }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Circle().fill(status.tint).frame(width: 8, height: 8)
                Text(status.label).font(.system(size: 12.5, weight: .semibold))
                Text("\(items.count)").font(.system(size: 11)).foregroundStyle(.secondary)
                Spacer()
                if status == .ready { Image(systemName: "cpu").font(.system(size: 10)).foregroundStyle(.secondary).help("Agents claim from here via MCP next_task") }
            }
            .padding(.horizontal, 4)
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(items) { card($0) }
                }
            }
        }
        .padding(10)
        .frame(width: 250)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(0.035)))
        .dropDestination(for: String.self) { ids, _ in
            for raw in ids {
                if let id = UUID(uuidString: raw), var item = kos.workItems.first(where: { $0.id == id }), item.status != status {
                    item.status = status
                    kos.updateWorkItem(item)
                }
            }
            return true
        }
    }

    private func card(_ item: WorkItem) -> some View {
        let children = kos.workItems.filter { $0.parentID == item.id }
        let parent = item.parentID.flatMap { pid in kos.workItems.first { $0.id == pid } }
        return Button { editing = item } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    KOSPill(text: item.type.label, tint: item.type.tint, icon: item.type.icon)
                    KOSPill(text: item.priority, tint: item.priorityRank <= 1 ? .red : .secondary)
                    Spacer(minLength: 0)
                    if kos.busyWorkItemIDs.contains(item.id) { ProgressView().controlSize(.mini) }
                    if item.source == "mcp" { Image(systemName: "cpu").font(.system(size: 10)).foregroundStyle(.teal).help("Created by an AI agent") }
                }
                Text(item.title).font(.system(size: 12.5, weight: .medium)).lineLimit(3).multilineTextAlignment(.leading)
                if let parent { Text("↳ \(parent.title)").font(.system(size: 10.5)).foregroundStyle(.secondary).lineLimit(1) }
                HStack(spacing: 8) {
                    if !item.acceptanceCriteria.isEmpty {
                        Label("\(item.acceptanceCriteria.count)", systemImage: "checklist").help("Acceptance criteria")
                    }
                    if !children.isEmpty {
                        Label("\(children.filter { $0.status == .done }.count)/\(children.count)", systemImage: "square.split.2x2")
                    }
                    if let repo = item.repo { Label(repo, systemImage: "chevron.left.forwardslash.chevron.right").lineLimit(1) }
                    Spacer(minLength: 0)
                    Text(item.updatedAt.kosRelative)
                }
                .font(.system(size: 10.5)).foregroundStyle(.secondary)
                if let last = item.log.last, last.source != "app" {
                    Text("\(last.source): \(last.message)").font(.system(size: 10.5)).foregroundStyle(.teal).lineLimit(2)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 9).fill(Color(nsColor: .controlBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.primary.opacity(0.07)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .draggable(item.id.uuidString)
        .contextMenu {
            ForEach(WorkItemStatus.allCases) { s in
                Button("Move to \(s.label)") { var i = item; i.status = s; kos.updateWorkItem(i) }
            }
            Divider()
            Button("Copy agent context") { Task { await kos.copyContextPack(for: item) } }
            Button("Delete", role: .destructive) { kos.deleteWorkItem(item.id) }
        }
    }
}

// MARK: - Detail / editor

struct WorkItemDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(DocStore.self) private var store
    @Bindable private var kos = KnowledgeOS.shared
    @State var item: WorkItem
    var isNew: Bool = false
    var onOpenDoc: (DocItem) -> Void
    @State private var newCriterion = ""

    private var live: WorkItem { kos.workItems.first { $0.id == item.id } ?? item }
    private var busy: Bool { kos.busyWorkItemIDs.contains(item.id) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Picker("Type", selection: $item.type) {
                    ForEach(WorkItemType.allCases) { Label($0.label, systemImage: $0.icon).tag($0) }
                }
                .labelsHidden().fixedSize()
                Picker("Status", selection: $item.status) {
                    ForEach(WorkItemStatus.allCases) { Text($0.label).tag($0) }
                }
                .labelsHidden().fixedSize()
                Picker("Priority", selection: $item.priority) {
                    ForEach(["P0", "P1", "P2", "P3"], id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden().fixedSize()
                Spacer()
                if !isNew {
                    Button(role: .destructive) { kos.deleteWorkItem(item.id); dismiss() } label: { Image(systemName: "trash") }
                        .buttonStyle(.borderless)
                }
                Button("Cancel") { dismiss() }
                Button(isNew ? "Create" : "Save") { save() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(item.title.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(16)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    TextField("Title", text: $item.title, axis: .vertical)
                        .font(.system(size: 20, weight: .bold)).textFieldStyle(.plain)
                    HStack(spacing: 8) {
                        TextField("Repo (e.g. aegis-docs)", text: Binding(get: { item.repo ?? "" }, set: { item.repo = $0.isEmpty ? nil : $0 }))
                        TextField("Module (optional)", text: Binding(get: { item.module ?? "" }, set: { item.module = $0.isEmpty ? nil : $0 }))
                    }
                    .textFieldStyle(.roundedBorder)

                    section("Description") {
                        TextEditor(text: $item.body)
                            .font(.system(size: 13)).frame(minHeight: 120)
                            .scrollContentBackground(.hidden).padding(6)
                            .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.04)))
                    }

                    section("Acceptance criteria") {
                        ForEach(Array(item.acceptanceCriteria.enumerated()), id: \.offset) { idx, c in
                            HStack {
                                Image(systemName: "checkmark.circle").foregroundStyle(.secondary)
                                Text(c).font(.system(size: 12.5))
                                Spacer()
                                Button { item.acceptanceCriteria.remove(at: idx) } label: { Image(systemName: "xmark") }
                                    .buttonStyle(.borderless).foregroundStyle(.secondary)
                            }
                        }
                        HStack {
                            TextField("Add a testable criterion…", text: $newCriterion).textFieldStyle(.roundedBorder)
                                .onSubmit(addCriterion)
                            Button("Add", action: addCriterion).disabled(newCriterion.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                    }

                    if !isNew {
                        section("AI") {
                            HStack(spacing: 8) {
                                Button { save(close: false); Task { await kos.draftAcceptanceCriteria(item); syncFromLive() } } label: {
                                    Label("Draft criteria", systemImage: "checklist")
                                }
                                if item.type == .idea || item.type == .prd {
                                    Button { save(close: false); Task { await kos.breakDown(item); syncFromLive() } } label: {
                                        Label("Break into tasks", systemImage: "square.split.2x2")
                                    }
                                }
                                Button { save(close: false); Task { await kos.copyContextPack(for: item) } } label: {
                                    Label("Copy agent context", systemImage: "doc.on.clipboard")
                                }
                                if busy { ProgressView().controlSize(.small) }
                            }
                            .disabled(busy)
                            Text("“Copy agent context” bundles the spec, criteria, relevant docs, lessons and doc warnings for Claude Code, Cursor or any agent.")
                                .font(.caption).foregroundStyle(.secondary)
                        }

                        let children = kos.workItems.filter { $0.parentID == item.id }
                        if !children.isEmpty {
                            section("Tasks") {
                                ForEach(children) { c in
                                    HStack {
                                        Circle().fill(c.status.tint).frame(width: 7, height: 7)
                                        Text(c.title).font(.system(size: 12.5))
                                        Spacer()
                                        Text(c.status.label).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }

                        if !live.log.isEmpty {
                            section("Activity") {
                                ForEach(live.log.reversed()) { e in
                                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                                        KOSPill(text: e.source, tint: e.source == "app" ? .secondary : .teal)
                                        if let ok = e.testsPassed {
                                            Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle.fill").foregroundStyle(ok ? .green : .red)
                                        }
                                        Text(e.message).font(.system(size: 12)).textSelection(.enabled)
                                        Spacer()
                                        Text(e.date.kosRelative).font(.caption).foregroundStyle(.tertiary)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(20)
            }
        }
        .frame(width: 680, height: 640)
    }

    private func section<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased()).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.secondary).tracking(0.5)
            content()
        }
    }

    private func addCriterion() {
        let c = newCriterion.trimmingCharacters(in: .whitespaces)
        guard !c.isEmpty else { return }
        item.acceptanceCriteria.append(c)
        newCriterion = ""
    }

    private func syncFromLive() {
        if let l = kos.workItems.first(where: { $0.id == item.id }) { item = l }
    }

    private func save(close: Bool = true) {
        item.title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !item.title.isEmpty else { return }
        if kos.workItems.contains(where: { $0.id == item.id }) {
            var merged = item
            merged.log = live.log  // keep log entries added meanwhile by AI/agents
            kos.updateWorkItem(merged)
        } else {
            item.log.append(WorkLogEntry(source: "app", message: "Created"))
            kos.addWorkItem(item)
        }
        if close { dismiss() }
    }
}
