import SwiftUI

struct MainWorkspaceView: View {
    @Environment(DocStore.self) private var store
    @FocusState private var isMainSearchFocused: Bool
    @State private var isSidebarVisible: Bool = true

    private let quickFilters: [(label: String, icon: String, filter: SidebarFilter)] = [
        ("All", "books.vertical", .all),
        ("Learn", "graduationcap.fill", .learnPaths),
        ("Local", "folder.fill", .localFolders),
        ("Swift", "swift", .category(.swift)),
        ("SwiftUI", "square.stack.3d.up", .category(.swiftUI)),
        ("Android", "cpu", .category(.android)),
        ("Kotlin", "k.square", .category(.kotlin)),
        ("Python", "chevron.left.forwardslash.chevron.right", .category(.python)),
        ("Web & TS", "network", .category(.web)),
        ("Flutter", "wind", .category(.flutter)),
        ("Go", "bolt.horizontal", .category(.go)),
        ("Rust", "gearshape.2", .category(.rust)),
        ("SQL & DB", "cylinder.split.1x2", .category(.database)),
        ("DevOps", "terminal", .category(.devops)),
        ("Snippets", "curlybraces", .kind(.snippet)),
        ("Offline", "internaldrive", .offlineSaved),
        ("Favorites", "star.fill", .favorites)
    ]

    var body: some View {
        @Bindable var store = store

        HSplitView {
            if isSidebarVisible {
                leftSearchAndLibraryPane
                    .frame(minWidth: 310, idealWidth: 360, maxWidth: 480)
            }

            tabbedDetailView
                .frame(minWidth: 560, maxWidth: .infinity, maxHeight: .infinity)
        }
        .toolbar {
            ToolbarItem(placement: .navigation) {
                HStack(spacing: 6) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            isSidebarVisible.toggle()
                        }
                    } label: {
                        Label(isSidebarVisible ? "Hide Left Panel" : "Show Left Panel", systemImage: "sidebar.left")
                    }
                    .help("Toggle Left Panel (⌘\\)")

                    Button {
                        store.openDashboardTab()
                    } label: {
                        Label("Dashboard", systemImage: "square.grid.2x2.fill")
                    }
                    .help("Open Learning Dashboard")

                    Button {
                        store.openPlaygroundTab()
                    } label: {
                        Label("Playground", systemImage: "play.rectangle.fill")
                    }
                    .help("Open Code Playground (Swift, JS, Python, Bash)")
                }
            }

            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    store.isShowingMCPSetup = true
                } label: {
                    let count = store.mcpManager.connectedClientIDs.count
                    HStack(spacing: 6) {
                        Circle()
                            .fill(count > 0 ? Color.green : Color.purple)
                            .frame(width: 8, height: 8)
                        Text(count > 0 ? "MCP (\(count))" : "MCP")
                            .fontWeight(.medium)
                    }
                }
                .help("Connect or remove AegisDocs MCP in 1 click")

                Button {
                    store.isShowingDocsetCatalog = true
                } label: {
                    Label("Manage Docs", systemImage: "arrow.down.circle.fill")
                }
                .help("Download/Remove Documentation Packs, Link Local Folders & Clear Cache")

                Menu {
                    Button {
                        store.newItemPresetURL = nil
                        store.newItemPresetTitle = nil
                        store.isPresentingNewItemSheet = true
                    } label: {
                        Label("New URL / Snippet / Cheat Sheet", systemImage: "doc.badge.plus")
                    }
                    Button {
                        store.isPresentingNewCourseSheet = true
                    } label: {
                        Label("New Learning Path (Step-by-Step)", systemImage: "graduationcap.fill")
                    }
                    Button {
                        store.linkLocalFolderViaPanel()
                    } label: {
                        Label("Link Local Docs Folder...", systemImage: "folder.badge.plus")
                    }
                } label: {
                    Label("Add", systemImage: "plus")
                }
                .help("Add URL, Snippet, Learning Path, or Local Folder")

                Menu {
                    Button {
                        store.toggleICloudSync()
                    } label: {
                        Label(
                            store.isICloudSyncEnabled ? "iCloud Drive Sync: ON ✓" : "Enable iCloud Drive Sync",
                            systemImage: store.isICloudSyncEnabled ? "checkmark.icloud.fill" : "icloud"
                        )
                    }
                    Button {
                        store.revealActiveStorageInFinder()
                    } label: {
                        Label("Show Data Folder in Finder", systemImage: "folder")
                    }
                    Divider()
                    Button {
                        store.exportLibraryJSON()
                    } label: {
                        Label("Export Library & Courses (JSON)...", systemImage: "square.and.arrow.up")
                    }
                    Button {
                        store.importLibraryJSON()
                    } label: {
                        Label("Import Backup JSON...", systemImage: "square.and.arrow.down")
                    }
                    Divider()
                    Button(role: .destructive) {
                        store.clearAllCache()
                    } label: {
                        Label("Clear All Cache (\(store.offlineCacheSizeFormatted()))", systemImage: "trash")
                    }
                    Button(role: .destructive) {
                        store.clearAllLibraryData()
                    } label: {
                        Label("Clear All Docs & Courses", systemImage: "xmark.bin.fill")
                    }
                } label: {
                    Label(
                        store.isICloudSyncEnabled ? "iCloud On" : "Sync & Backup",
                        systemImage: store.isICloudSyncEnabled ? "checkmark.icloud.fill" : "icloud"
                    )
                }
                .help("iCloud Drive Sync, Export/Import JSON & Clear Cache")

                Button {
                    store.isShowingHelp = true
                } label: {
                    Label("Help", systemImage: "questionmark.circle")
                }
                .help("AegisDocs Help & About (⌘?)")
            }
        }
        .overlay(alignment: .bottom) {
            if let toast = store.toastMessage {
                Text(toast)
                    .font(.callout.weight(.medium))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.ultraThickMaterial)
                    .clipShape(Capsule())
                    .shadow(radius: 6)
                    .padding(.bottom, 18)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: store.toastMessage)
        .sheet(isPresented: $store.isShowingMCPSetup) {
            MCPSetupSheet()
        }
        .sheet(isPresented: $store.isShowingHelp) {
            HelpAboutSheet()
        }
        .sheet(isPresented: $store.isPresentingNewCourseSheet) {
            NewLearningPathSheet()
        }
        .sheet(isPresented: $store.isShowingDocsetCatalog) {
            DocsetCatalogSheet()
        }
        .sheet(isPresented: $store.isShowingQuickSearch) {
            QuickSearchSheet()
        }
        .sheet(isPresented: $store.isPresentingNewItemSheet) {
            ItemEditorSheet(
                existingItem: nil,
                presetURL: store.newItemPresetURL,
                presetTitle: store.newItemPresetTitle
            )
        }
        .sheet(item: $store.editingItem) { item in
            ItemEditorSheet(existingItem: item)
        }
        .onReceive(NotificationCenter.default.publisher(for: .aegisDocsOpenQuickSearch)) { _ in
            if !isSidebarVisible {
                withAnimation(.easeInOut(duration: 0.18)) {
                    isSidebarVisible = true
                }
            }
            isMainSearchFocused = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .aegisDocsToggleSidebar)) { _ in
            withAnimation(.easeInOut(duration: 0.18)) {
                isSidebarVisible.toggle()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .aegisDocsOpenHelp)) { _ in
            store.isShowingHelp = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .aegisDocsNewItem)) { _ in
            store.newItemPresetURL = nil
            store.newItemPresetTitle = nil
            store.isPresentingNewItemSheet = true
        }
    }

    // MARK: - Left Pane

    private var leftSearchAndLibraryPane: some View {
        @Bindable var store = store
        let trimmedQuery = store.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)

        return VStack(spacing: 0) {
            // 1. Prominent Search Box
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.secondary)
                    TextField("Search docs, courses, or type URL...", text: $store.searchQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 14))
                        .focused($isMainSearchFocused)
                        .onSubmit {
                            handleSearchSubmit()
                        }
                    if !store.searchQuery.isEmpty {
                        Button {
                            store.searchQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 15))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.borderless)
                    } else {
                        Text("⌘K")
                            .font(.caption.monospaced())
                            .foregroundStyle(.tertiary)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(Color(nsColor: .textBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 9))
                .overlay(
                    RoundedRectangle(cornerRadius: 9)
                        .stroke(isMainSearchFocused ? Color.accentColor : Color.secondary.opacity(0.28), lineWidth: 1.2)
                )

                // 2. Comfortable Filter Pills
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(quickFilters, id: \.label) { chip in
                            let selected = store.selectedFilter == chip.filter
                            Button {
                                store.selectedFilter = chip.filter
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: chip.icon)
                                        .font(.system(size: 12, weight: .medium))
                                    Text(chip.label)
                                        .font(.system(size: 13, weight: selected ? .semibold : .medium))
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(selected ? Color.accentColor : Color.secondary.opacity(0.14))
                                .foregroundStyle(selected ? .white : .primary)
                                .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
            .padding(12)
            .background(.bar)

            Divider()

            // 3. Results List
            List {
                if !trimmedQuery.isEmpty, looksLikeURL(trimmedQuery) {
                    Section("Open URL Directly") {
                        Button {
                            let full = trimmedQuery.contains("://") ? trimmedQuery : "https://\(trimmedQuery)"
                            store.openURLInNewTab(title: trimmedQuery, urlString: full)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "arrow.up.right.square.fill")
                                    .foregroundStyle(.blue)
                                Text("Open **\(trimmedQuery)**")
                                    .lineLimit(1)
                                Spacer()
                            }
                            .padding(.vertical, 4)
                        }
                        .buttonStyle(.plain)
                    }
                }

                // Learning Paths (Step-by-Step Folders)
                if (store.selectedFilter == .all || store.selectedFilter == .learnPaths) && !store.filteredLearningPaths.isEmpty {
                    Section("Step-by-Step Learning Paths (\(store.filteredLearningPaths.count))") {
                        ForEach(store.filteredLearningPaths) { path in
                            learningPathRow(path)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    store.openLearningPathInTab(path)
                                }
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

                // Local Project Files
                if store.selectedFilter == .localFolders || (store.selectedFilter == .all && !store.filteredLocalFiles.isEmpty && !trimmedQuery.isEmpty) {
                    Section("Local Project Docs (\(store.filteredLocalFiles.count))") {
                        if store.filteredLocalFiles.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("No local documentation folders linked yet.")
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                                Button {
                                    store.linkLocalFolderViaPanel()
                                } label: {
                                    Label("Link Local Folder (Markdown / OpenAPI)", systemImage: "folder.badge.plus")
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.regular)
                            }
                            .padding(.vertical, 6)
                        } else {
                            ForEach(store.filteredLocalFiles.prefix(80)) { file in
                                HStack(spacing: 8) {
                                    Image(systemName: "doc.text.fill")
                                        .foregroundStyle(.teal)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(URL(fileURLWithPath: file.filePath).lastPathComponent)
                                            .font(.callout.weight(.medium))
                                            .lineLimit(1)
                                        Text("\(file.folderName)/\(file.relativePath)")
                                            .font(.caption2.monospaced())
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                }
                                .padding(.vertical, 3)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    store.openLocalFileInTab(file)
                                }
                            }
                        }
                    }
                }

                // Docs & Snippets
                if store.selectedFilter != .learnPaths && store.selectedFilter != .localFolders {
                    Section("\(store.selectedFilter.title) (\(store.filteredItems.count))") {
                        if store.filteredItems.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(trimmedQuery.isEmpty ? "No docs installed in this category yet." : "No local matches for \"\(trimmedQuery)\".")
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                                if trimmedQuery.isEmpty {
                                    Button("Download Docs Pack") {
                                        store.isShowingDocsetCatalog = true
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.regular)
                                }
                            }
                            .padding(.vertical, 6)
                        } else {
                            ForEach(store.filteredItems) { item in
                                itemRow(item)
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        store.openInTab(item)
                                    }
                                    .contextMenu {
                                        itemContextMenu(item)
                                    }
                            }
                        }
                    }
                }

                // Online Search Section
                if !trimmedQuery.isEmpty {
                    Section("Search Online Tutorials for \"\(trimmedQuery)\"") {
                        ForEach(DocsetCatalog.onlineEngines) { engine in
                            Button {
                                store.openOnlineSearch(query: trimmedQuery, engine: engine)
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: engine.icon)
                                        .foregroundStyle(.blue)
                                        .frame(width: 20)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(engine.name)
                                            .font(.callout.weight(.medium))
                                        Text("Open online results in new tab")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "arrow.up.right")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.vertical, 4)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .listStyle(.inset)

            Divider()

            // 4. Large, Clear Bottom Action Bar
            HStack(spacing: 8) {
                Button {
                    store.isShowingDocsetCatalog = true
                } label: {
                    Label("Docs", systemImage: "arrow.down.circle.fill")
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 2)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)

                Button {
                    store.isShowingMCPSetup = true
                } label: {
                    Label("MCP", systemImage: "cpu.fill")
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 2)
                }
                .buttonStyle(.bordered)
                .tint(.purple)
                .controlSize(.large)

                Button {
                    store.newItemPresetURL = nil
                    store.newItemPresetTitle = nil
                    store.isPresentingNewItemSheet = true
                } label: {
                    Label("Add", systemImage: "plus.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 2)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
            .padding(10)
            .background(.bar)
        }
    }

    private func learningPathRow(_ path: LearningPath) -> some View {
        let isActive = store.activeTab?.learningPathID == path.id
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "graduationcap.fill")
                    .font(.callout)
                    .foregroundStyle(path.docCategory.accentColor)
                Text(path.title)
                    .font(.callout.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                Text("\(path.completedCount)/\(path.lessons.count)")
                    .font(.caption.monospacedDigit().bold())
                    .foregroundStyle(path.progress >= 1.0 ? .green : .secondary)
            }

            if !path.subtitle.isEmpty {
                Text(path.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            ProgressView(value: path.progress)
                .tint(path.progress >= 1.0 ? .green : path.docCategory.accentColor)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isActive ? Color.accentColor.opacity(0.14) : Color.secondary.opacity(0.06))
        )
    }

    private func handleSearchSubmit() {
        let trimmed = store.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if looksLikeURL(trimmed) {
            let full = trimmed.contains("://") ? trimmed : "https://\(trimmed)"
            store.openURLInNewTab(title: trimmed, urlString: full)
        } else if let firstPath = store.filteredLearningPaths.first, store.selectedFilter == .learnPaths {
            store.openLearningPathInTab(firstPath)
        } else if let first = store.filteredItems.first {
            store.openInTab(first)
        } else if let defaultEngine = DocsetCatalog.onlineEngines.first {
            store.openOnlineSearch(query: trimmed, engine: defaultEngine)
        }
    }

    private func looksLikeURL(_ text: String) -> Bool {
        text.hasPrefix("http://") || text.hasPrefix("https://") ||
            (text.contains(".") && !text.contains(" ") && text.count > 4)
    }

    @ViewBuilder
    private func itemContextMenu(_ item: DocItem) -> some View {
        Button {
            store.openInTab(item, forceNewTab: true)
        } label: {
            Label("Open in New Tab", systemImage: "plus.rectangle.on.rectangle")
        }
        if item.kind != .url {
            Button {
                store.copyToClipboard(item.code, label: "Copied snippet!")
            } label: {
                Label("Copy Code", systemImage: "doc.on.doc")
            }
        } else if let url = item.urlString {
            Button {
                store.copyToClipboard(url, label: "Copied URL!")
            } label: {
                Label("Copy URL", systemImage: "link")
            }
        }
        Button {
            store.toggleFavorite(item)
        } label: {
            Label(item.isFavorite ? "Remove Favorite" : "Favorite", systemImage: "star")
        }
        Button {
            store.editingItem = item
        } label: {
            Label("Edit...", systemImage: "pencil")
        }
        Divider()
        Button(role: .destructive) {
            store.delete(item)
        } label: {
            Label("Delete", systemImage: "trash")
        }
    }

    private func itemRow(_ item: DocItem) -> some View {
        let isActive = store.activeTab?.itemID == item.id
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: item.category.systemImage)
                    .font(.caption)
                    .foregroundStyle(item.category.accentColor)
                Text(item.title)
                    .font(.callout.weight(isActive ? .semibold : .medium))
                    .lineLimit(1)
                Spacer()
                if item.hasOfflineArchive {
                    Image(systemName: "checkmark.icloud.fill")
                        .font(.caption2)
                        .foregroundStyle(.green)
                        .help("Saved Offline")
                }
                if item.isFavorite {
                    Image(systemName: "star.fill")
                        .font(.caption2)
                        .foregroundStyle(.yellow)
                }
            }

            if !item.subtitle.isEmpty {
                Text(item.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            HStack(spacing: 6) {
                Text(item.kind.shortLabel)
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(item.kind.badgeColor.opacity(0.15))
                    .foregroundStyle(item.kind.badgeColor)
                    .clipShape(Capsule())

                Text(item.category.rawValue)
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                Spacer()

                if item.kind != .url {
                    Button {
                        store.copyToClipboard(item.code, label: "Copied \(item.title)")
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                    .help("Quick Copy Code")
                }
            }
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 6)
        .background(
            RoundedRectangle(cornerRadius: 7)
                .fill(isActive ? Color.accentColor.opacity(0.14) : Color.clear)
        )
    }

    // MARK: - Right Pane (Multi-Tab Detail Workspace)

    private var tabbedDetailView: some View {
        VStack(spacing: 0) {
            tabBar
            Divider()

            if store.openTabs.isEmpty {
                ContentUnavailableView {
                    Label("AegisDocs", systemImage: "books.vertical.fill")
                } description: {
                    Text("Select a Learning Path, tutorial, or snippet on the left, or connect MCP to generate step-by-step courses with AI.")
                } actions: {
                    Button("Manage Docs Packs") {
                        store.isShowingDocsetCatalog = true
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    Button("Connect MCP") {
                        store.isShowingMCPSetup = true
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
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
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(store.openTabs) { tab in
                        let isSelected = (tab.id == store.activeTabID)
                        HStack(spacing: 8) {
                            Image(systemName: tab.tabKind.systemImage)
                                .font(.system(size: 13))
                                .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                            Text(tab.title)
                                .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                                .lineLimit(1)
                                .frame(maxWidth: 210, alignment: .leading)
                            Button {
                                WebSessionRegistry.shared.removeSession(for: tab.id)
                                store.closeTab(tab.id)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 20, height: 20)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.borderless)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(isSelected ? Color(nsColor: .controlBackgroundColor) : Color.clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(isSelected ? Color.secondary.opacity(0.3) : Color.clear, lineWidth: 1)
                        )
                        .contentShape(Rectangle())
                        .onTapGesture {
                            store.activeTabID = tab.id
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
            }

            Divider().frame(height: 24)

            Button {
                store.openURLInNewTab(title: "New Tab", urlString: "https://developer.apple.com/documentation")
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 34, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .help("New Web Tab (⌘T)")
            .keyboardShortcut("t", modifiers: .command)
            .padding(.horizontal, 6)
        }
        .background(.bar)
    }

    @ViewBuilder
    private func tabContent(for tab: WorkspaceTab) -> some View {
        switch tab.tabKind {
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
        }
    }
}
