import SwiftUI

/// Notion-style database views over docs (frontmatter properties) and tasks.
struct KnowledgeDatabaseView: View {
    @Environment(DocStore.self) private var store
    var onOpenDoc: (DocItem) -> Void

    enum Source: String, CaseIterable, Identifiable { case docs = "Docs", tasks = "Tasks"; var id: String { rawValue } }
    enum Layout: String, CaseIterable, Identifiable {
        case table = "Table", board = "Board"
        var id: String { rawValue }
        var icon: String { self == .table ? "tablecells" : "rectangle.split.3x1" }
    }
    enum SortKey: String, CaseIterable, Identifiable { case updated = "Updated", title = "Title", status = "Status"; var id: String { rawValue } }

    @AppStorage("KOS.db.source") private var source: Source = .docs
    @AppStorage("KOS.db.layout") private var layout: Layout = .table
    @State private var query = ""
    @State private var kindFilter: DocItemKind? = nil
    @State private var sortKey: SortKey = .updated
    @State private var newTaskTitle = ""

    private var docs: [DocItem] {
        var list = store.items
        if let kindFilter { list = list.filter { $0.kind == kindFilter } }
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        if !q.isEmpty {
            list = list.filter { $0.title.lowercased().contains(q) || $0.tags.contains { $0.lowercased().contains(q) } || ($0.folderName ?? "").lowercased().contains(q) }
        }
        switch sortKey {
        case .updated: list.sort { $0.updatedAt > $1.updatedAt }
        case .title: list.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .status: list.sort { ($0.docStatus?.rawValue ?? "~") < ($1.docStatus?.rawValue ?? "~") }
        }
        return list
    }

    private var tasks: [AegisTask] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return store.tasks
            .filter { q.isEmpty || $0.title.lowercased().contains(q) }
            .sorted { a, b in
                if a.isDone != b.isDone { return !a.isDone }
                return (a.dueDate ?? .distantFuture) < (b.dueDate ?? .distantFuture)
            }
    }

    var body: some View {
        VStack(spacing: 0) {
            toolbar
                .padding(.horizontal, 24)
                .padding(.top, 20)
                .padding(.bottom, 12)
            Divider().opacity(0.5)
            Group {
                switch (source, layout) {
                case (.docs, .table): docsTable
                case (.docs, .board): docsBoard
                case (.tasks, .table): tasksTable
                case (.tasks, .board): tasksBoard
                }
            }
        }
    }

    // MARK: Toolbar

    private var toolbar: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Databases").font(.system(size: 22, weight: .bold))
                    Text(source == .docs ? "Every doc is a row; properties live in its Markdown frontmatter." : "Tasks linked to your docs.")
                        .font(.system(size: 12.5)).foregroundStyle(.secondary)
                }
                Spacer()
                Picker("Source", selection: $source) {
                    ForEach(Source.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 150)
                Picker("Layout", selection: $layout) {
                    ForEach(Layout.allCases) { Label($0.rawValue, systemImage: $0.icon).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 170)
            }
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Filter…", text: $query).textFieldStyle(.plain)
                }
                .padding(.horizontal, 10).frame(height: 28)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05)))
                .frame(maxWidth: 260)
                if source == .docs {
                    Menu {
                        Button("All kinds") { kindFilter = nil }
                        Divider()
                        ForEach(DocItemKind.allCases) { k in Button(k.displayName) { kindFilter = k } }
                    } label: {
                        Label(kindFilter?.displayName ?? "All kinds", systemImage: "line.3.horizontal.decrease")
                    }
                    .fixedSize()
                    Picker("Sort", selection: $sortKey) {
                        ForEach(SortKey.allCases) { Text("Sort: \($0.rawValue)").tag($0) }
                    }
                    .labelsHidden().fixedSize()
                    Spacer()
                    Text("\(docs.count) rows").font(.caption).foregroundStyle(.secondary)
                } else {
                    Spacer()
                    TextField("New task…", text: $newTaskTitle)
                        .textFieldStyle(.roundedBorder).frame(width: 220)
                        .onSubmit(addTask)
                    Button("Add", action: addTask).disabled(newTaskTitle.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .controlSize(.regular)
        }
    }

    private func addTask() {
        let t = newTaskTitle.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        store.addTask(title: t)
        newTaskTitle = ""
    }

    // MARK: Docs table

    private var docsTable: some View {
        ScrollView {
            LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                Section {
                    ForEach(docs) { doc in
                        docRow(doc)
                        Divider().opacity(0.4)
                    }
                } header: {
                    HStack(spacing: 0) {
                        col("Name", flex: true)
                        col("Status", width: 120)
                        col("Kind", width: 110)
                        col("Folder", width: 130)
                        col("Tags", width: 170)
                        col("Updated", width: 90)
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 24).frame(height: 30)
                    .background(.bar)
                }
            }
        }
    }

    private func col(_ title: String, width: CGFloat? = nil, flex: Bool = false) -> some View {
        Text(title).frame(maxWidth: flex ? .infinity : nil, alignment: .leading).frame(width: width, alignment: .leading)
    }

    private func docRow(_ doc: DocItem) -> some View {
        HStack(spacing: 0) {
            Button { onOpenDoc(doc) } label: {
                HStack(spacing: 8) {
                    Image(systemName: doc.kind.systemImage).foregroundStyle(doc.kind.badgeColor).frame(width: 16)
                    Text(doc.title).font(.system(size: 12.5, weight: .medium)).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            statusMenu(doc).frame(width: 120, alignment: .leading)
            Text(doc.kind.shortLabel).font(.system(size: 12)).foregroundStyle(.secondary).frame(width: 110, alignment: .leading)
            Text(doc.folderName ?? "—").font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1).frame(width: 130, alignment: .leading)
            Text(doc.tags.prefix(4).map { "#\($0)" }.joined(separator: " "))
                .font(.system(size: 11.5)).foregroundStyle(.secondary)
                .lineLimit(1).truncationMode(.tail)
                .frame(width: 162, alignment: .leading)
                .padding(.trailing, 8)
                .help(doc.tags.map { "#\($0)" }.joined(separator: " "))
            Text(doc.updatedAt.kosRelative).font(.system(size: 11.5)).foregroundStyle(.tertiary).frame(width: 90, alignment: .leading)
        }
        .padding(.horizontal, 24).frame(height: 36)
    }

    private func statusMenu(_ doc: DocItem) -> some View {
        Menu {
            Button("No status") { setStatus(doc, nil) }
            ForEach(DocPageStatus.allCases) { s in
                Button { setStatus(doc, s) } label: { Label(s.rawValue, systemImage: s.icon) }
            }
        } label: {
            if let s = doc.docStatus { KOSPill(text: s.rawValue, tint: s.color, icon: s.icon) }
            else { Text("Empty").font(.system(size: 11.5)).foregroundStyle(.tertiary) }
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private func setStatus(_ doc: DocItem, _ status: DocPageStatus?) {
        var d = doc
        d.docStatus = status
        store.update(d, recordSnapshot: false)
    }

    // MARK: Docs board

    private var docsBoard: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 12) {
                boardColumn(title: "No status", color: .secondary, docs: docs.filter { $0.docStatus == nil }, target: nil)
                ForEach(DocPageStatus.allCases) { s in
                    boardColumn(title: s.rawValue, color: s.color, docs: docs.filter { $0.docStatus == s }, target: s)
                }
            }
            .padding(20)
        }
    }

    private func boardColumn(title: String, color: Color, docs: [DocItem], target: DocPageStatus?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(title).font(.system(size: 12.5, weight: .semibold))
                Text("\(docs.count)").font(.system(size: 11)).foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, 4)
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(docs.prefix(200)) { doc in
                        boardCard(doc)
                    }
                }
            }
        }
        .padding(10)
        .frame(width: 250)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(0.035)))
        .dropDestination(for: String.self) { ids, _ in
            for raw in ids {
                if let id = UUID(uuidString: raw), let doc = store.items.first(where: { $0.id == id }), doc.docStatus != target {
                    setStatus(doc, target)
                }
            }
            return true
        }
    }

    private func boardCard(_ doc: DocItem) -> some View {
        Button { onOpenDoc(doc) } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: doc.kind.systemImage).font(.system(size: 11)).foregroundStyle(doc.kind.badgeColor)
                    Text(doc.title).font(.system(size: 12.5, weight: .medium)).lineLimit(2).multilineTextAlignment(.leading)
                }
                if !doc.tags.isEmpty {
                    HStack(spacing: 4) { ForEach(doc.tags.prefix(2), id: \.self) { KOSPill(text: "#\($0)") } }
                }
                Text(doc.updatedAt.kosRelative).font(.system(size: 10.5)).foregroundStyle(.tertiary)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 9).fill(Color(nsColor: .controlBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.primary.opacity(0.07)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .draggable(doc.id.uuidString)
        .contextMenu {
            Button("No status") { setStatus(doc, nil) }
            ForEach(DocPageStatus.allCases) { s in Button("Move to \(s.rawValue)") { setStatus(doc, s) } }
        }
    }

    // MARK: Tasks

    private var tasksTable: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                HStack(spacing: 0) {
                    col("", width: 30); col("Task", flex: true); col("Priority", width: 110); col("Due", width: 110); col("Linked docs", width: 200)
                }
                .font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                .padding(.horizontal, 24).frame(height: 30)
                if tasks.isEmpty {
                    KOSEmptyState(icon: "checklist", title: "No tasks", message: "Add a task above, or create them from docs and blueprints.")
                }
                ForEach(tasks) { task in
                    HStack(spacing: 0) {
                        Button { withAnimation { store.toggleTaskDone(task.id) } } label: {
                            Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(task.isDone ? .green : .secondary)
                        }
                        .buttonStyle(.plain).frame(width: 30, alignment: .leading)
                        Text(task.title).font(.system(size: 12.5)).strikethrough(task.isDone).foregroundStyle(task.isDone ? .secondary : .primary)
                            .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                        Menu {
                            ForEach(TaskPriority.allCases) { p in Button(p.rawValue) { setPriority(task, p) } }
                        } label: { KOSPill(text: task.priority.rawValue, tint: task.priority.color) }
                            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                            .frame(width: 110, alignment: .leading)
                        Group {
                            if let due = task.dueDate {
                                Text(due, format: .dateTime.day().month(.abbreviated)).foregroundStyle(due < Date() && !task.isDone ? .red : .secondary)
                            } else { Text("—").foregroundStyle(.tertiary) }
                        }
                        .font(.system(size: 12)).frame(width: 110, alignment: .leading)
                        HStack(spacing: 4) {
                            ForEach(task.linkedDocIDs.prefix(2), id: \.self) { id in
                                if let d = store.items.first(where: { $0.id == id }) {
                                    Button(d.title) { onOpenDoc(d) }.buttonStyle(.link).font(.system(size: 11.5)).lineLimit(1)
                                }
                            }
                        }
                        .frame(width: 200, alignment: .leading).clipped()
                    }
                    .padding(.horizontal, 24).frame(height: 36)
                    .contextMenu {
                        Button("Delete task", role: .destructive) { store.deleteTask(task.id) }
                    }
                    Divider().opacity(0.4)
                }
            }
        }
    }

    private var tasksBoard: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(TaskPriority.allCases.reversed()) { p in
                    let list = tasks.filter { !$0.isDone && $0.priority == p }
                    taskColumn(title: p.rawValue, color: p.color, tasks: list)
                }
                taskColumn(title: "Done", color: .green, tasks: tasks.filter(\.isDone))
            }
            .padding(20)
        }
    }

    private func taskColumn(title: String, color: Color, tasks: [AegisTask]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(title).font(.system(size: 12.5, weight: .semibold))
                Text("\(tasks.count)").font(.system(size: 11)).foregroundStyle(.secondary)
            }
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(tasks) { t in
                        HStack(alignment: .top, spacing: 8) {
                            Button { withAnimation { store.toggleTaskDone(t.id) } } label: {
                                Image(systemName: t.isDone ? "checkmark.circle.fill" : "circle").foregroundStyle(t.isDone ? .green : .secondary)
                            }
                            .buttonStyle(.plain)
                            Text(t.title).font(.system(size: 12.5)).lineLimit(3)
                            Spacer(minLength: 0)
                        }
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 9).fill(Color(nsColor: .controlBackgroundColor)))
                        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.primary.opacity(0.07)))
                        .contextMenu {
                            ForEach(TaskPriority.allCases) { p in Button("Priority: \(p.rawValue)") { setPriority(t, p) } }
                        }
                    }
                }
            }
        }
        .padding(10)
        .frame(width: 250)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(0.035)))
    }

    private func setPriority(_ task: AegisTask, _ p: TaskPriority) {
        guard let i = store.tasks.firstIndex(where: { $0.id == task.id }) else { return }
        store.tasks[i].priority = p
        store.tasks[i].updatedAt = Date()
        store.savePlanner()
    }
}
