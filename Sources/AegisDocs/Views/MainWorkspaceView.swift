import SwiftUI

struct MainWorkspaceView: View {
    @Environment(DocStore.self) private var store
    @FocusState private var isSearchFocused: Bool

    @State private var isSidebarVisible: Bool = true
    @State private var isInspectorVisible: Bool = false

    // Collapsible Notion/Obsidian tree sections
    @State private var showFavorites: Bool = true
    @State private var showBlueprints: Bool = true
    @State private var showNotes: Bool = true
    @State private var showLocalVaults: Bool = true
    @State private var showCourses: Bool = true
    @State private var showLibrary: Bool = true
    @State private var showClusters: Bool = true

    private let accentViolet = Color(red: 0.56, green: 0.44, blue: 1.0)

    private var activeTabSupportsInspector: Bool {
        guard let kind = store.activeTab?.tabKind else { return false }
        switch kind {
        case .note, .url, .snippet, .cheatSheet, .learningPath, .localFile:
            return true
        case .graph, .dashboard, .playground, .blueprint, .canvas:
            return false
        }
    }

    var body: some View {
        @Bindable var store = store

        HSplitView {
            if isSidebarVisible {
                cleanSidebar
                    .frame(minWidth: 235, idealWidth: 265, maxWidth: 340)
            }

            centerWorkspace
                .frame(minWidth: 520, maxWidth: .infinity, maxHeight: .infinity)

            if isInspectorVisible && activeTabSupportsInspector {
                ObsidianInspectorView()
                    .frame(minWidth: 255, idealWidth: 280, maxWidth: 340)
            }
        }
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        isSidebarVisible.toggle()
                    }
                } label: {
                    Image(systemName: "sidebar.left")
                }
                .help("Toggle Sidebar (⌘\\)")
            }

            ToolbarItem(placement: .primaryAction) {
                if activeTabSupportsInspector {
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            isInspectorVisible.toggle()
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "point.3.connected.trianglepath.dotted")
                                .font(.system(size: 12, weight: .semibold))
                            Text("Links")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .foregroundStyle(isInspectorVisible ? accentViolet : .secondary)
                    }
                    .help("Toggle Local Graph, Backlinks & MCP Bus (⌘⌥\\)")
                }
            }
        }
        .overlay(alignment: .bottom) {
            if let toast = store.toastMessage {
                Text(toast)
                    .font(.callout.weight(.medium))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(.ultraThickMaterial)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(Color.primary.opacity(0.08), lineWidth: 1))
                    .shadow(color: .black.opacity(0.18), radius: 8, y: 4)
                    .padding(.bottom, 18)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: store.toastMessage)
        .sheet(isPresented: $store.isShowingMCPSetup) { MCPSetupSheet() }
        .sheet(isPresented: $store.isShowingHelp) { HelpAboutSheet() }
        .sheet(isPresented: $store.isPresentingNewCourseSheet) { NewLearningPathSheet() }
        .sheet(isPresented: $store.isShowingDocsetCatalog) { DocsetCatalogSheet() }
        .sheet(isPresented: $store.isShowingQuickSearch) { QuickSearchSheet() }
        .sheet(isPresented: $store.isPresentingNewItemSheet) {
            ItemEditorSheet(
                existingItem: nil,
                presetKind: store.newItemPresetKind,
                presetURL: store.newItemPresetURL,
                presetTitle: store.newItemPresetTitle
            )
        }
        .sheet(item: $store.editingItem) { item in
            ItemEditorSheet(existingItem: item)
        }
        .onReceive(NotificationCenter.default.publisher(for: .aegisDocsOpenQuickSearch)) { _ in
            if !isSidebarVisible {
                withAnimation(.easeInOut(duration: 0.16)) { isSidebarVisible = true }
            }
            isSearchFocused = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .aegisDocsToggleSidebar)) { _ in
            withAnimation(.easeInOut(duration: 0.16)) { isSidebarVisible.toggle() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .aegisDocsToggleInspector)) { _ in
            withAnimation(.easeInOut(duration: 0.16)) { isInspectorVisible.toggle() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .aegisDocsOpenGraph)) { _ in
            store.openGraphTab()
        }
        .onReceive(NotificationCenter.default.publisher(for: .aegisDocsOpenHelp)) { _ in
            store.isShowingHelp = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .aegisDocsNewItem)) { _ in
            store.createInstantMarkdownNote()
        }
        .onAppear {
            store.applyCurrentTheme()
        }
    }

    // MARK: - Unified Notion / Obsidian Left Sidebar

    private var cleanSidebar: some View {
        @Bindable var store = store
        let trimmedQuery = store.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)

        return VStack(spacing: 0) {
            // 1. Workspace Header + Primary New Menu
            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 24, height: 24)
                    Text("AegisDocs")
                        .font(.system(size: 14, weight: .bold))
                }

                Spacer()

                Button {
                    store.createInstantMarkdownNote()
                } label: {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.primary)
                        .frame(width: 30, height: 30)
                        .background(Color.primary.opacity(0.07))
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(.plain)
                .help("New Markdown Note (⌘N)")

                Menu {
                    Button {
                        store.createInstantMarkdownNote()
                    } label: {
                        Label("New Markdown Note (.md)", systemImage: "square.and.pencil")
                    }
                    Button {
                        store.createLocalMarkdownFileViaPanel()
                    } label: {
                        Label("New Local .md File...", systemImage: "doc.badge.plus")
                    }
                    Button {
                        store.createBlueprint()
                    } label: {
                        Label("New Project Blueprint", systemImage: "compass.drawing")
                    }
                    Divider()
                    Button {
                        store.newItemPresetKind = .snippet
                        store.newItemPresetURL = nil
                        store.newItemPresetTitle = nil
                        store.isPresentingNewItemSheet = true
                    } label: {
                        Label("New Code Snippet", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                    Button {
                        store.newItemPresetKind = .url
                        store.newItemPresetURL = nil
                        store.newItemPresetTitle = nil
                        store.isPresentingNewItemSheet = true
                    } label: {
                        Label("Save Web / Tutorial URL", systemImage: "globe")
                    }
                    Button {
                        store.newItemPresetKind = .cheatSheet
                        store.newItemPresetURL = nil
                        store.newItemPresetTitle = nil
                        store.isPresentingNewItemSheet = true
                    } label: {
                        Label("New Cheat Sheet", systemImage: "list.bullet.rectangle.portrait")
                    }
                    Divider()
                    Button {
                        store.isPresentingNewCourseSheet = true
                    } label: {
                        Label("New Learning Path", systemImage: "graduationcap")
                    }
                    Button {
                        store.linkLocalFolderViaPanel()
                    } label: {
                        Label("Link Local Vault Folder...", systemImage: "folder.badge.plus")
                    }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 30, height: 30)
                        .background(Color.primary.opacity(0.07))
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("More New Options...")
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)
            .padding(.bottom, 8)

            // 2. Clean Search Bar (⌘K)
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                TextField("Search or paste URL...", text: $store.searchQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5))
                    .focused($isSearchFocused)
                    .onSubmit { handleSearchSubmit() }

                if !store.searchQuery.isEmpty {
                    Button {
                        store.searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                } else {
                    Text("⌘K")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color.primary.opacity(0.05))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 7)
                    .stroke(isSearchFocused ? accentViolet.opacity(0.75) : Color.primary.opacity(0.07), lineWidth: 1)
            )
            .padding(.horizontal, 12)
            .padding(.bottom, 10)

            Divider().opacity(0.5)

            // 3. Scrollable Content: Search Results OR Clean Notion/Obsidian Tree
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !trimmedQuery.isEmpty {
                        searchResultsList(query: trimmedQuery)
                    } else {
                        workspaceTreeView
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 10)
            }

            Divider().opacity(0.5)

            // 4. Minimal Bottom Status Dock (MCP • Packs • Sync • Help)
            sidebarFooterDock
        }
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.55))
    }

    // MARK: - Sidebar Tree View (Notion / Obsidian Style)

    @ViewBuilder
    private var workspaceTreeView: some View {
        let snapshot = store.buildGraphSnapshot()
        let notes = store.items.filter { $0.kind == .note }
        let libraryDocs = store.items.filter { $0.kind != .note }
        let favorites = store.items.filter(\.isFavorite)

        // Core Workspace Views
        VStack(spacing: 2) {
            navRow(
                title: "Knowledge Graph",
                icon: "point.3.connected.trianglepath.dotted",
                tint: accentViolet,
                badge: snapshot.clusters.isEmpty ? nil : "\(snapshot.clusters.count)",
                isActive: store.activeTab?.tabKind == .graph
            ) {
                store.openGraphTab()
            }

            navRow(
                title: "Architecture Canvas",
                icon: "rectangle.3.group",
                tint: .secondary,
                badge: store.canvasBoard.cards.isEmpty ? nil : "\(store.canvasBoard.cards.count)",
                isActive: store.activeTab?.tabKind == .canvas
            ) {
                store.openCanvasTab()
            }

            navRow(
                title: "Dashboard",
                icon: "square.grid.2x2",
                tint: .secondary,
                badge: nil,
                isActive: store.activeTab?.tabKind == .dashboard
            ) {
                store.openDashboardTab()
            }

            navRow(
                title: "Playground",
                icon: "play.rectangle",
                tint: .secondary,
                badge: nil,
                isActive: store.activeTab?.tabKind == .playground
            ) {
                store.openPlaygroundTab()
            }
        }

        // Project Blueprints (Build Mode)
        treeSection(title: "Blueprints", count: store.blueprints.count, isExpanded: $showBlueprints) {
            Button {
                store.createBlueprint()
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("New Project Blueprint")
        } content: {
            if store.blueprints.isEmpty {
                emptyTreeHint("Bundle docs for building a feature") {
                    store.createBlueprint()
                }
            } else {
                ForEach(store.blueprints) { bp in
                    let isActive = store.activeTab?.blueprintID == bp.id
                    Button {
                        store.openBlueprintInTab(bp)
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: bp.status.icon)
                                .font(.system(size: 11.5))
                                .foregroundStyle(bp.status.color)
                            Text(bp.title)
                                .font(.system(size: 12.5, weight: isActive ? .medium : .regular))
                                .lineLimit(1)
                            Spacer()
                            Text("\(bp.linkedNodeIDs.count)")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(isActive ? accentViolet.opacity(0.15) : Color.clear)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button(role: .destructive) {
                            store.deleteBlueprint(bp)
                        } label: {
                            Label("Delete Blueprint", systemImage: "trash")
                        }
                    }
                }
            }
        }

        // Favorites (if any)
        if !favorites.isEmpty {
            treeSection(title: "Favorites", count: favorites.count, isExpanded: $showFavorites) {
                EmptyView()
            } content: {
                ForEach(favorites) { item in
                    docTreeRow(item)
                }
            }
        }

        // Markdown Notes (.md)
        treeSection(title: "Notes", count: notes.count, isExpanded: $showNotes) {
            Button {
                store.createInstantMarkdownNote()
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("New Markdown Note (⌘N)")
        } content: {
            if notes.isEmpty {
                emptyTreeHint("No notes yet. Click + or press ⌘N") {
                    store.createInstantMarkdownNote()
                }
            } else {
                ForEach(notes) { note in
                    docTreeRow(note)
                }
            }
        }

        // Local Vaults (.md folders)
        treeSection(title: "Local Vaults", count: store.localFiles.count, isExpanded: $showLocalVaults) {
            HStack(spacing: 6) {
                Button {
                    store.createLocalMarkdownFileViaPanel()
                } label: {
                    Image(systemName: "doc.badge.plus")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("New Local .md File")

                Button {
                    store.linkLocalFolderViaPanel()
                } label: {
                    Image(systemName: "folder.badge.plus")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Link Local Folder")
            }
        } content: {
            if store.localFolders.isEmpty {
                emptyTreeHint("Link a folder with .md files") {
                    store.linkLocalFolderViaPanel()
                }
            } else {
                ForEach(store.localFolders) { folder in
                    let files = store.localFiles.filter { $0.folderName == folder.name }
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 6) {
                            Image(systemName: "folder.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(.teal)
                            Text(folder.name)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Spacer()
                            Text("\(files.count)")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .contextMenu {
                            Button(role: .destructive) {
                                store.removeLocalFolder(folder)
                            } label: {
                                Label("Unlink Folder", systemImage: "folder.badge.minus")
                            }
                        }

                        ForEach(files.prefix(30)) { file in
                            let isActive = store.activeTab?.localFilePath == file.filePath
                            Button {
                                store.openLocalFileInTab(file)
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: file.fileExtension == "md" ? "doc.richtext" : "doc.text")
                                        .font(.system(size: 11))
                                        .foregroundStyle(isActive ? accentViolet : .secondary)
                                    Text(URL(fileURLWithPath: file.filePath).lastPathComponent)
                                        .font(.system(size: 12.5, weight: isActive ? .medium : .regular))
                                        .lineLimit(1)
                                    Spacer()
                                }
                                .padding(.leading, 18)
                                .padding(.trailing, 8)
                                .padding(.vertical, 4)
                                .background(
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(isActive ? accentViolet.opacity(0.15) : Color.clear)
                                )
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }

        // Learning Paths
        treeSection(title: "Courses", count: store.learningPaths.count, isExpanded: $showCourses) {
            Button {
                store.isPresentingNewCourseSheet = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("New Learning Path")
        } content: {
            if store.learningPaths.isEmpty {
                emptyTreeHint("Create a course or generate via MCP") {
                    store.isPresentingNewCourseSheet = true
                }
            } else {
                ForEach(store.learningPaths) { path in
                    let isActive = store.activeTab?.learningPathID == path.id
                    Button {
                        store.openLearningPathInTab(path)
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "graduationcap")
                                .font(.system(size: 12))
                                .foregroundStyle(isActive ? accentViolet : .secondary)
                            Text(path.title)
                                .font(.system(size: 12.5, weight: isActive ? .medium : .regular))
                                .lineLimit(1)
                            Spacer()
                            Text("\(path.completedCount)/\(path.lessons.count)")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(isActive ? accentViolet.opacity(0.15) : Color.clear)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button(role: .destructive) {
                            store.deleteLearningPath(path)
                        } label: {
                            Label("Delete Course", systemImage: "trash")
                        }
                    }
                }
            }
        }

        // Docs & Snippets
        treeSection(title: "Docs & Snippets", count: libraryDocs.count, isExpanded: $showLibrary) {
            Button {
                store.isShowingDocsetCatalog = true
            } label: {
                Image(systemName: "arrow.down.circle")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Manage Docs Packs")
        } content: {
            if libraryDocs.isEmpty {
                emptyTreeHint("Install a Docs Pack or save URL") {
                    store.isShowingDocsetCatalog = true
                }
            } else {
                ForEach(libraryDocs.prefix(60)) { item in
                    docTreeRow(item)
                }
            }
        }

        // Knowledge Clusters (Quick Jump to Graph)
        if !snapshot.clusters.isEmpty {
            treeSection(title: "Clusters", count: snapshot.clusters.count, isExpanded: $showClusters) {
                EmptyView()
            } content: {
                ForEach(snapshot.clusters.prefix(12)) { cluster in
                    Button {
                        store.openGraphTab(focusNodeID: cluster.hubNodeID)
                    } label: {
                        HStack(spacing: 8) {
                            Circle()
                                .fill(cluster.color)
                                .frame(width: 7, height: 7)
                            Text(cluster.name)
                                .font(.system(size: 12))
                                .foregroundStyle(.primary.opacity(0.88))
                                .lineLimit(1)
                            Spacer()
                            Text("\(cluster.nodeIDs.count)")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Search Results View (When Typing in ⌘K Search)

    @ViewBuilder
    private func searchResultsList(query: String) -> some View {
        let matchedItems = store.items.filter { item in
            let q = query.lowercased()
            return item.title.lowercased().contains(q)
                || item.subtitle.lowercased().contains(q)
                || item.notesMarkdown.lowercased().contains(q)
                || item.tags.contains(where: { $0.lowercased().contains(q) })
        }
        let matchedPaths = store.learningPaths.filter {
            $0.title.lowercased().contains(query.lowercased())
                || $0.lessons.contains(where: { $0.title.lowercased().contains(query.lowercased()) })
        }
        let matchedLocal = store.localFiles.filter {
            $0.relativePath.lowercased().contains(query.lowercased())
        }

        if looksLikeURL(query) {
            Button {
                let full = query.contains("://") ? query : "https://\(query)"
                store.openURLInNewTab(title: query, urlString: full)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "globe")
                        .foregroundStyle(.blue)
                    Text("Open **\(query)**")
                        .font(.caption)
                        .lineLimit(1)
                    Spacer()
                }
                .padding(8)
                .background(Color.blue.opacity(0.1))
                .clipShape(RoundedRectangle(cornerRadius: 7))
            }
            .buttonStyle(.plain)
        }

        if !matchedItems.isEmpty {
            searchSectionLabel("Notes & Docs (\(matchedItems.count))")
            ForEach(matchedItems.prefix(25)) { item in
                docTreeRow(item)
            }
        }

        if !matchedPaths.isEmpty {
            searchSectionLabel("Courses (\(matchedPaths.count))")
            ForEach(matchedPaths.prefix(10)) { path in
                navRow(title: path.title, icon: "graduationcap", tint: .secondary, badge: nil, isActive: false) {
                    store.openLearningPathInTab(path)
                }
            }
        }

        if !matchedLocal.isEmpty {
            searchSectionLabel("Local Files (\(matchedLocal.count))")
            ForEach(matchedLocal.prefix(15)) { file in
                navRow(title: URL(fileURLWithPath: file.filePath).lastPathComponent, icon: "doc.text", tint: .teal, badge: nil, isActive: false) {
                    store.openLocalFileInTab(file)
                }
            }
        }

        // Quick Create Note from Query (Obsidian signature!)
        Button {
            store.createInstantMarkdownNote(title: query)
            store.searchQuery = ""
        } label: {
            HStack(spacing: 7) {
                Image(systemName: "plus.circle.fill")
                    .foregroundStyle(accentViolet)
                Text("Create note \"\(query)\"")
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                Spacer()
            }
            .padding(8)
            .background(accentViolet.opacity(0.12))
            .clipShape(RoundedRectangle(cornerRadius: 7))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Sidebar Footer Dock

    private var sidebarFooterDock: some View {
        let mcpCount = store.mcpManager.connectedClientIDs.count

        return HStack(spacing: 6) {
            Button {
                store.isShowingMCPSetup = true
            } label: {
                HStack(spacing: 5) {
                    Circle()
                        .fill(mcpCount > 0 ? Color.green : accentViolet)
                        .frame(width: 7, height: 7)
                    Text(mcpCount > 0 ? "MCP (\(mcpCount))" : "MCP")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color.primary.opacity(0.06))
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .help("Connect AegisDocs MCP to AI Clients")

            Spacer()

            Button {
                store.isShowingDocsetCatalog = true
            } label: {
                Image(systemName: "arrow.down.circle")
                    .font(.system(size: 13.5))
                    .foregroundStyle(.secondary)
                    .frame(width: 26, height: 26)
            }
            .buttonStyle(.plain)
            .help("Manage Docs Packs")

            Menu {
                Button {
                    store.toggleICloudSync()
                } label: {
                    Label(
                        store.isICloudSyncEnabled ? "iCloud Sync: ON ✓" : "Enable iCloud Sync",
                        systemImage: store.isICloudSyncEnabled ? "checkmark.icloud.fill" : "icloud"
                    )
                }
                Button {
                    store.revealActiveStorageInFinder()
                } label: {
                    Label("Show Data Folder", systemImage: "folder")
                }
                Divider()
                Button {
                    store.exportVaultToMarkdownFolder()
                } label: {
                    Label("Export Obsidian / Git .md Vault...", systemImage: "folder.badge.gearshape")
                }
                Button {
                    store.exportLibraryJSON()
                } label: {
                    Label("Export Backup (JSON)...", systemImage: "square.and.arrow.up")
                }
                Button {
                    store.importLibraryJSON()
                } label: {
                    Label("Import Backup (JSON)...", systemImage: "square.and.arrow.down")
                }
                Divider()
                Button(role: .destructive) {
                    store.clearAllCache()
                } label: {
                    Label("Clear Cache (\(store.offlineCacheSizeFormatted()))", systemImage: "trash")
                }
            } label: {
                Image(systemName: store.isICloudSyncEnabled ? "checkmark.icloud.fill" : "icloud")
                    .font(.system(size: 13.5))
                    .foregroundStyle(store.isICloudSyncEnabled ? Color.green : Color.secondary)
                    .frame(width: 26, height: 26)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("iCloud Sync & Backup")

            Menu {
                ForEach(AppThemeMode.allCases) { mode in
                    Button {
                        store.setThemeMode(mode)
                    } label: {
                        Label(
                            store.themeMode == mode ? "\(mode.displayName) ✓" : mode.displayName,
                            systemImage: mode.systemImage
                        )
                    }
                }
            } label: {
                Image(systemName: store.themeMode.systemImage)
                    .font(.system(size: 13.5))
                    .foregroundStyle(.secondary)
                    .frame(width: 26, height: 26)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Theme: \(store.themeMode.displayName) (Light / Dark / System)")

            Button {
                store.isShowingHelp = true
            } label: {
                Image(systemName: "questionmark.circle")
                    .font(.system(size: 13.5))
                    .foregroundStyle(.secondary)
                    .frame(width: 26, height: 26)
            }
            .buttonStyle(.plain)
            .help("Help & Shortcuts (⌘?)")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    // MARK: - Center Multi-Tab Workspace

    private var centerWorkspace: some View {
        VStack(spacing: 0) {
            if !store.openTabs.isEmpty {
                cleanTabBar
                Divider().opacity(0.6)
            }

            if store.openTabs.isEmpty {
                welcomeEmptyCanvas
            } else {
                ZStack {
                    ForEach(store.openTabs) { tab in
                        let isActive = (tab.id == store.activeTabID)
                        tabContent(for: tab)
                            .opacity(isActive ? 1 : 0)
                            .allowsHitTesting(isActive)
                            .zIndex(isActive ? 1 : 0)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Color(nsColor: .textBackgroundColor))
    }

    private var cleanTabBar: some View {
        HStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(store.openTabs) { tab in
                        let isSelected = (tab.id == store.activeTabID)
                        HStack(spacing: 6) {
                            Image(systemName: tab.tabKind.systemImage)
                                .font(.system(size: 11.5))
                                .foregroundStyle(isSelected ? accentViolet : .secondary)
                            Text(tab.title)
                                .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                                .foregroundStyle(isSelected ? .primary : .secondary)
                                .lineLimit(1)
                                .frame(maxWidth: 175, alignment: .leading)
                            Button {
                                WebSessionRegistry.shared.removeSession(for: tab.id)
                                store.closeTab(tab.id)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundStyle(.tertiary)
                                    .frame(width: 16, height: 16)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(isSelected ? Color.primary.opacity(0.08) : Color.clear)
                        )
                        .contentShape(Rectangle())
                        .onTapGesture {
                            store.activeTabID = tab.id
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
            }

            Divider().frame(height: 18).opacity(0.5)

            Button {
                store.createInstantMarkdownNote()
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 30, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("New Markdown Note (⌘N)")
            .padding(.horizontal, 4)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var welcomeEmptyCanvas: some View {
        VStack(spacing: 22) {
            VStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 68, height: 68)
                Text("AegisDocs Knowledge Workspace")
                    .font(.title2.bold())
                Text("Write Markdown notes, connect ideas with [[WikiLinks]], explore clusters, and share context across MCP.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 440)
            }

            HStack(spacing: 14) {
                welcomeCard(
                    icon: "square.and.pencil",
                    title: "New Markdown Note",
                    subtitle: "Start writing with live split preview & [[WikiLinks]]",
                    shortcut: "⌘N",
                    accent: accentViolet
                ) {
                    store.createInstantMarkdownNote()
                }

                welcomeCard(
                    icon: "point.3.connected.trianglepath.dotted",
                    title: "Knowledge Graph",
                    subtitle: "Explore clusters & connections across all docs",
                    shortcut: "⌘G",
                    accent: Color(red: 0.22, green: 0.82, blue: 0.68)
                ) {
                    store.openGraphTab()
                }

                welcomeCard(
                    icon: "folder.badge.plus",
                    title: "Link Local Vault",
                    subtitle: "Edit .md folders & share with MCP agents",
                    shortcut: "Vault",
                    accent: Color(red: 0.30, green: 0.64, blue: 1.0)
                ) {
                    store.linkLocalFolderViaPanel()
                }
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func welcomeCard(
        icon: String,
        title: String,
        subtitle: String,
        shortcut: String,
        accent: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: icon)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(accent)
                    Spacer()
                    Text(shortcut)
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.primary.opacity(0.06))
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                }
                Text(title)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .padding(14)
            .frame(width: 190, height: 120, alignment: .topLeading)
            .background(Color.primary.opacity(0.035))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Reusable Tree Components

    private func navRow(
        title: String,
        icon: String,
        tint: Color,
        badge: String?,
        isActive: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 12.5, weight: isActive ? .semibold : .regular))
                    .foregroundStyle(isActive ? accentViolet : tint)
                    .frame(width: 16)
                Text(title)
                    .font(.system(size: 12.5, weight: isActive ? .semibold : .medium))
                    .foregroundStyle(isActive ? Color.primary : Color.primary.opacity(0.88))
                    .lineLimit(1)
                Spacer()
                if let badge {
                    Text(badge)
                        .font(.system(size: 10, design: .monospaced))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(accentViolet.opacity(0.16))
                        .foregroundStyle(accentViolet)
                        .clipShape(Capsule())
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 7)
                    .fill(isActive ? accentViolet.opacity(0.14) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func treeSection<Accessory: View, Content: View>(
        title: String,
        count: Int,
        isExpanded: Binding<Bool>,
        @ViewBuilder accessory: () -> Accessory,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Button {
                    withAnimation(.easeInOut(duration: 0.14)) {
                        isExpanded.wrappedValue.toggle()
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: isExpanded.wrappedValue ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.tertiary)
                            .frame(width: 10)
                        Text(title.uppercased())
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(.secondary)
                        Text("\(count)")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer()
                accessory()
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 3)

            if isExpanded.wrappedValue {
                VStack(alignment: .leading, spacing: 1) {
                    content()
                }
            }
        }
    }

    private func docTreeRow(_ item: DocItem) -> some View {
        let isActive = store.activeTab?.itemID == item.id
        return Button {
            store.openInTab(item)
        } label: {
            HStack(spacing: 7) {
                Image(systemName: item.kind.systemImage)
                    .font(.system(size: 11.5))
                    .foregroundStyle(isActive ? accentViolet : item.kind.badgeColor.opacity(0.85))
                    .frame(width: 15)
                Text(item.title)
                    .font(.system(size: 12.5, weight: isActive ? .medium : .regular))
                    .foregroundStyle(isActive ? Color.primary : Color.primary.opacity(0.86))
                    .lineLimit(1)
                Spacer()
                if item.isFavorite {
                    Image(systemName: "star.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(.yellow)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(isActive ? accentViolet.opacity(0.15) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                store.openInTab(item, forceNewTab: true)
            } label: {
                Label("Open in New Tab", systemImage: "plus.rectangle.on.rectangle")
            }
            Button {
                store.openGraphTab(focusNodeID: KnowledgeNodeID.doc(item.id))
            } label: {
                Label("Show in Knowledge Graph", systemImage: "point.3.connected.trianglepath.dotted")
            }
            Button {
                store.toggleFavorite(item)
            } label: {
                Label(item.isFavorite ? "Unfavorite" : "Favorite", systemImage: item.isFavorite ? "star.slash" : "star")
            }
            Button {
                store.editingItem = item
            } label: {
                Label("Edit Metadata...", systemImage: "slider.horizontal.3")
            }
            Divider()
            Button(role: .destructive) {
                store.delete(item)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    private func emptyTreeHint(_ text: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text)
                .font(.caption)
                .foregroundStyle(.tertiary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func searchSectionLabel(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.top, 4)
    }

    // MARK: - Tab Content Router

    @ViewBuilder
    private func tabContent(for tab: WorkspaceTab) -> some View {
        switch tab.tabKind {
        case .note:
            if let linkedItem = store.item(for: tab.itemID) {
                MarkdownNoteEditorView(item: linkedItem)
            } else {
                ContentUnavailableView("Note Not Found", systemImage: "doc.richtext")
            }
        case .url:
            WebBrowserView(tab: tab, item: store.item(for: tab.itemID))
        case .snippet, .cheatSheet:
            if let linkedItem = store.item(for: tab.itemID) {
                SnippetDetailView(item: linkedItem)
            } else {
                ContentUnavailableView("Item Not Found", systemImage: "questionmark.folder")
            }
        case .learningPath:
            if let path = store.learningPath(for: tab.learningPathID) {
                LearningPathView(path: path)
            } else {
                ContentUnavailableView("Course Not Found", systemImage: "graduationcap")
            }
        case .localFile:
            if let filePath = tab.localFilePath {
                LocalDocReaderView(filePath: filePath)
            } else {
                ContentUnavailableView("File Not Found", systemImage: "doc.text")
            }
        case .dashboard:
            LearningDashboardView()
        case .playground:
            PlaygroundView()
        case .graph:
            KnowledgeGraphView()
        case .blueprint:
            if let bp = store.blueprint(for: tab.blueprintID) {
                BlueprintView(blueprint: bp)
            } else {
                ContentUnavailableView("Blueprint Not Found", systemImage: "compass.drawing")
            }
        case .canvas:
            SpatialCanvasView()
        }
    }

    // MARK: - Search Helpers

    private func handleSearchSubmit() {
        let q = store.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        if looksLikeURL(q) {
            let full = q.contains("://") ? q : "https://\(q)"
            store.openURLInNewTab(title: q, urlString: full)
            return
        }
        if let first = store.items.first(where: { $0.title.localizedCaseInsensitiveContains(q) }) {
            store.openInTab(first)
        } else if let firstPath = store.learningPaths.first(where: { $0.title.localizedCaseInsensitiveContains(q) }) {
            store.openLearningPathInTab(firstPath)
        }
    }

    private func looksLikeURL(_ str: String) -> Bool {
        let lower = str.lowercased()
        return lower.hasPrefix("http://") || lower.hasPrefix("https://")
            || (lower.contains(".") && !lower.contains(" ") && lower.count > 4)
    }
}
