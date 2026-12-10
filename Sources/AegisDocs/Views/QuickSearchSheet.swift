import SwiftUI

struct QuickSearchSheet: View {
    @Environment(DocStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var query: String = ""
    @State private var selectedIndex: Int = 0
    @FocusState private var isSearchFocused: Bool

    private enum PaletteEntryKind {
        case action(() -> Void)
        case template(DocTemplate)
        case doc(DocItem)
        case blueprint(ProjectBlueprint)
        case course(LearningPath)
        case localFile(LocalDocFile)
    }

    private struct PaletteEntry: Identifiable {
        let id: String
        let title: String
        let subtitle: String
        let icon: String
        let badge: String
        let tint: Color
        let kind: PaletteEntryKind
    }

    private var entries: [PaletteEntry] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var results: [PaletteEntry] = []

        // 1. Quick Commands / Actions
        let quickActions: [(id: String, title: String, subtitle: String, icon: String, badge: String, run: () -> Void)] = [
            ("act-new-note", "New Markdown Note", "Create a blank .md note instantly", "square.and.pencil", "⌘N", {
                store.createInstantMarkdownNote()
            }),
            ("act-daily", "Today's Daily Note", "Open or create today's daily log note", "calendar", "⌘D", {
                store.openOrCreateDailyNote()
            }),
            ("act-colors", "Appearance & Button Colors...", "Customize Light/Dark mode and accent color", "paintbrush.pointed", "Settings", {
                store.isShowingThemeSettings = true
            }),
            ("act-new-snippet", "New Code Snippet", "Create a runnable code snippet", "chevron.left.forwardslash.chevron.right", "Action", {
                store.newItemPresetKind = .snippet
                store.newItemPresetURL = nil
                store.newItemPresetTitle = nil
                store.isPresentingNewItemSheet = true
            }),
            ("act-new-bp", "New Project Blueprint", "Bundle support docs & checklist for a feature", "compass.drawing", "Action", {
                store.createBlueprint()
            }),
            ("act-new-course", "New Learning Course", "Create a step-by-step course with code & quizzes", "graduationcap", "Course", {
                store.isPresentingNewCourseSheet = true
            }),
            ("act-docsets", "Download Docs Packs (Swift, Kotlin, Android...)", "Install or remove curated language documentation packs", "arrow.down.circle", "Packs", {
                store.isShowingDocsetCatalog = true
            }),
            ("act-graph", "Open Knowledge Graph", "Explore clusters & connections", "point.3.connected.trianglepath.dotted", "⌘G", {
                store.openGraphTab()
            }),
            ("act-canvas", "Open Architecture Canvas", "2D spatial board for system design", "rectangle.3.group", "Action", {
                store.openCanvasTab()
            }),
            ("act-autolink", "Auto-Link Related Docs", "Connect docs using semantic similarity & tags", "sparkles", "Graph", {
                store.autoLinkHighConfidenceSuggestions()
            }),
            ("act-theme-dark", "Theme: Switch to Dark Mode", "Apply Dark appearance", "moon", "Theme", {
                store.setThemeMode(.dark)
            }),
            ("act-theme-light", "Theme: Switch to Light Mode", "Apply Light appearance", "sun.max", "Theme", {
                store.setThemeMode(.light)
            }),
            ("act-theme-system", "Theme: Follow System", "Match macOS appearance automatically", "circle.lefthalf.filled", "Theme", {
                store.setThemeMode(.system)
            }),
            ("act-updates", "Check for Updates...", "Check GitHub Releases for a newer AegisDocs version", "arrow.triangle.2.circlepath", "v\(store.updater.currentVersion)", {
                Task { await store.updater.checkForUpdates(silent: false) }
            }),
            ("act-demo", "Load Demo Workspace (Mock Docs)", "Seed interlinked .md notes, snippets, articles, Blueprint & Canvas", "sparkles.rectangle.stack", "Demo", {
                store.loadDemoWorkspace()
            }),
            ("act-export-vault", "Export Obsidian / Git .md Vault", "Save all notes as .md files with YAML frontmatter", "folder.badge.gearshape", "Export", {
                store.exportVaultToMarkdownFolder()
            })
        ]

        for act in quickActions {
            if q.isEmpty || act.title.lowercased().contains(q) || act.subtitle.lowercased().contains(q) {
                results.append(PaletteEntry(
                    id: act.id,
                    title: act.title,
                    subtitle: act.subtitle,
                    icon: act.icon,
                    badge: act.badge,
                    tint: AegisDS.accent,
                    kind: .action(act.run)
                ))
            }
        }

        // 2. Smart Templates
        for tpl in DocTemplate.all {
            if q.isEmpty || tpl.name.lowercased().contains(q) || tpl.subtitle.lowercased().contains(q) || "template".contains(q) {
                results.append(PaletteEntry(
                    id: "tpl-\(tpl.id)",
                    title: "Template: \(tpl.name)",
                    subtitle: tpl.subtitle,
                    icon: tpl.icon,
                    badge: "Template",
                    tint: .orange,
                    kind: .template(tpl)
                ))
            }
        }

        // 3. Notes, Snippets & Docs
        for item in store.items {
            let match = q.isEmpty
                || item.title.lowercased().contains(q)
                || item.notesMarkdown.lowercased().contains(q)
                || item.tags.contains(where: { $0.lowercased().contains(q) })
            if match {
                results.append(PaletteEntry(
                    id: "doc-\(item.id.uuidString)",
                    title: item.title,
                    subtitle: item.folderName ?? item.category.rawValue,
                    icon: item.kind.systemImage,
                    badge: item.kind.shortLabel,
                    tint: item.kind.badgeColor,
                    kind: .doc(item)
                ))
            }
        }

        // 4. Blueprints
        for bp in store.blueprints {
            if q.isEmpty || bp.title.lowercased().contains(q) || bp.goal.lowercased().contains(q) {
                results.append(PaletteEntry(
                    id: "bp-\(bp.id.uuidString)",
                    title: bp.title,
                    subtitle: "\(bp.linkedNodeIDs.count) docs • \(bp.status.rawValue)",
                    icon: "compass.drawing",
                    badge: "Blueprint",
                    tint: bp.status.color,
                    kind: .blueprint(bp)
                ))
            }
        }

        // 5. Courses
        for path in store.learningPaths {
            if q.isEmpty || path.title.lowercased().contains(q) {
                results.append(PaletteEntry(
                    id: "path-\(path.id.uuidString)",
                    title: path.title,
                    subtitle: "\(path.completedCount)/\(path.lessons.count) steps",
                    icon: "graduationcap",
                    badge: "Course",
                    tint: .green,
                    kind: .course(path)
                ))
            }
        }

        // 6. Local Files
        if !q.isEmpty {
            for file in store.localFiles where file.relativePath.lowercased().contains(q) {
                results.append(PaletteEntry(
                    id: "local-\(file.filePath)",
                    title: URL(fileURLWithPath: file.filePath).lastPathComponent,
                    subtitle: file.folderName,
                    icon: "doc.text",
                    badge: "Local",
                    tint: .teal,
                    kind: .localFile(file)
                ))
            }
        }

        return Array(results.prefix(24))
    }

    var body: some View {
        let list = entries

        VStack(spacing: 0) {
            // Command Palette Input
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(AegisDS.accent)
                TextField("Search notes, templates, blueprints, or run a command...", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 16))
                    .focused($isSearchFocused)
                    .onSubmit {
                        if list.indices.contains(selectedIndex) {
                            execute(list[selectedIndex])
                        } else if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            store.createInstantMarkdownNote(title: query.trimmingCharacters(in: .whitespacesAndNewlines))
                            dismiss()
                        }
                    }

                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }

                Text("ESC")
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(AegisDS.subtleFill)
                    .foregroundStyle(.secondary)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 15)

            Divider().opacity(0.55)

            // Results List
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 3) {
                        if list.isEmpty {
                            VStack(spacing: 10) {
                                Text("No matches for \"\(query)\"")
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                                Button {
                                    store.createInstantMarkdownNote(title: query)
                                    dismiss()
                                } label: {
                                    Label("Create Note \"\(query)\"", systemImage: "plus")
                                }
                                .buttonStyle(AegisPrimaryButtonStyle())
                            }
                            .padding(.vertical, 36)
                        } else {
                            ForEach(Array(list.enumerated()), id: \.element.id) { idx, entry in
                                let isSelected = (idx == selectedIndex)
                                Button {
                                    execute(entry)
                                } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: entry.icon)
                                            .font(.system(size: 14, weight: .medium))
                                            .foregroundStyle(isSelected ? .white : entry.tint)
                                            .frame(width: 24, height: 24)
                                            .background(
                                                RoundedRectangle(cornerRadius: 6)
                                                    .fill(isSelected ? Color.white.opacity(0.18) : entry.tint.opacity(0.12))
                                            )

                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(entry.title)
                                                .font(.system(size: 13.5, weight: .medium))
                                                .foregroundStyle(isSelected ? .white : .primary)
                                                .lineLimit(1)
                                            Text(entry.subtitle)
                                                .font(.caption)
                                                .foregroundStyle(isSelected ? Color.white.opacity(0.8) : .secondary)
                                                .lineLimit(1)
                                        }

                                        Spacer()

                                        Text(entry.badge)
                                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 3)
                                            .background(isSelected ? Color.white.opacity(0.2) : AegisDS.subtleFill)
                                            .foregroundStyle(isSelected ? .white : .secondary)
                                            .clipShape(RoundedRectangle(cornerRadius: 5))
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(
                                        RoundedRectangle(cornerRadius: AegisDS.controlRadius)
                                            .fill(isSelected ? AegisDS.accent : Color.clear)
                                    )
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .id(idx)
                            }
                        }
                    }
                    .padding(10)
                }
                .onChange(of: selectedIndex) { _, newIdx in
                    proxy.scrollTo(newIdx, anchor: .center)
                }
            }

            Divider().opacity(0.55)

            HStack(spacing: 14) {
                Text("↑↓ Navigate")
                Text("↵ Select")
                Text("ESC Close")
                Spacer()
                Text("AegisDocs Command Palette")
            }
            .font(.caption2.monospaced())
            .foregroundStyle(.tertiary)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(.bar)
        }
        .frame(width: 620, height: 470)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            isSearchFocused = true
            selectedIndex = 0
        }
        .onChange(of: query) { _, _ in
            selectedIndex = 0
        }
        .onKeyPress(.downArrow) {
            if !list.isEmpty { selectedIndex = min(list.count - 1, selectedIndex + 1) }
            return .handled
        }
        .onKeyPress(.upArrow) {
            if !list.isEmpty { selectedIndex = max(0, selectedIndex - 1) }
            return .handled
        }
        .onKeyPress(.escape) {
            dismiss()
            return .handled
        }
    }

    private func execute(_ entry: PaletteEntry) {
        dismiss()
        switch entry.kind {
        case .action(let fn):
            fn()
        case .template(let tpl):
            store.createNoteFromTemplate(tpl)
        case .doc(let item):
            store.openInTab(item)
        case .blueprint(let bp):
            store.openBlueprintInTab(bp)
        case .course(let path):
            store.openLearningPathInTab(path)
        case .localFile(let file):
            store.openLocalFileInTab(file)
        }
    }
}
