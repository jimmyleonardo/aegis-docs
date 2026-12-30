import SwiftUI

enum WorkspaceSpace: String, CaseIterable, Identifiable {
    case home = "Home"
    case ask = "Ask Library"
    case library = "Library"
    case workItems = "Work Items"
    case databases = "Databases"
    case planner = "Tasks & Calendar"
    case architecture = "Architecture"
    case graph = "Graph"
    case blueprints = "Blueprints"
    case canvas = "Canvas"
    case heal = "Heal Queue"
    case insights = "Insights"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .home: return "house"
        case .ask: return "sparkles"
        case .databases: return "tablecells"
        case .architecture: return "point.3.filled.connected.trianglepath.dotted"
        case .heal: return "cross.case"
        case .workItems: return "tray.full"
        case .insights: return "chart.xyaxis.line"
        case .library: return "doc.text"
        case .planner: return "calendar"
        case .graph: return "point.3.connected.trianglepath.dotted"
        case .blueprints: return "compass.drawing"
        case .canvas: return "rectangle.3.group"
        }
    }
}

enum LibraryCategoryFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case notes = "Notes"
    case snippets = "Snippets"
    case courses = "Courses"
    case local = "Local .md"
    case saved = "Bookmarks"
    case packs = "Docs Packs"

    var id: String { rawValue }
}

struct MainWorkspaceView: View {
    @Environment(DocStore.self) private var store
    @FocusState private var isSearchFocused: Bool

    @State private var selectedSpace: WorkspaceSpace = .home
    @State private var libraryFilter: LibraryCategoryFilter = .all
    @State private var selectedFolderName: String? = nil
    @State private var isCreatingFolder: Bool = false
    @State private var folderBeingRenamed: String? = nil
    @State private var subfolderParent: String? = nil
    @State private var folderDropTarget: String? = nil
    @State private var newFolderNameInput: String = ""
    @State private var isSidebarVisible: Bool = true
    @State private var isInspectorVisible: Bool = false
    @State private var isShowingOnboarding: Bool = false
    @State private var isShowingDiagramStudio: Bool = false
    @State private var isShowingLivingLibraryHub: Bool = false
    @State private var isShowingLiveSyncCenter: Bool = false
    @State private var isShowingSettingsPopup: Bool = false
    @State private var isConfirmingWorkspaceReset: Bool = false
    @State private var isAILibrarianVisible: Bool = false
    @State private var isDropTargeted: Bool = false
    @State private var aiLibrarian = AILibrarianService()
    @State private var autoPilotOrbs = AutoPilotOrbsService()
    @AppStorage("AegisDocs.libraryIsListView") private var isListView: Bool = false
    @State private var isSelectingDocs = false
    @State private var selectedDocIDs: Set<UUID> = []
    @State private var isConfirmingBulkDelete = false
    @AppStorage("AegisDocs.hasCompletedOnboarding") private var hasCompletedOnboarding: Bool = false

    private var accentViolet: Color { AegisThemeManager.shared.accentColor }

    private var hasActiveDocumentOpen: Bool {
        guard let tab = store.activeTab else { return false }
        switch tab.tabKind {
        case .note, .url, .snippet, .cheatSheet, .learningPath, .localFile, .blueprint, .playground, .dashboard:
            return true
        case .graph, .canvas:
            return false
        }
    }

    private var activeTabSupportsConnections: Bool {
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

        HStack(spacing: 0) {
            // Butter-smooth Left Sidebar (no NSSplitView teardown flicker!)
            HStack(spacing: 0) {
                friendlySidebar
                    .frame(width: 238)
                Divider().opacity(0.45)
            }
            .frame(width: isSidebarVisible ? 239 : 0, alignment: .trailing)
            .opacity(isSidebarVisible ? 1 : 0)
            .clipped()
            .allowsHitTesting(isSidebarVisible)

            mainContentArea
                .frame(minWidth: 520, maxWidth: .infinity, maxHeight: .infinity)

            let showInspector = isInspectorVisible && selectedSpace == .library && activeTabSupportsConnections
            HStack(spacing: 0) {
                Divider().opacity(0.45)
                if showInspector {
                    ObsidianInspectorView()
                        .frame(width: 290)
                }
            }
            .frame(width: showInspector ? 291 : 0, alignment: .leading)
            .opacity(showInspector ? 1 : 0)
            .clipped()
            .allowsHitTesting(showInspector)

            let showAI = isAILibrarianVisible && WorkspaceModulesManager.shared.enableAILibrarian
            HStack(spacing: 0) {
                Divider().opacity(0.45)
                if showAI {
                    AILibrarianChatView(
                        librarian: aiLibrarian,
                        onOpenDoc: { doc in
                            selectedSpace = .library
                            store.openInTab(doc)
                        },
                        onClose: {
                            withAnimation(.snappy(duration: 0.22)) {
                                isAILibrarianVisible = false
                            }
                        }
                    )
                    .frame(width: 330)
                }
            }
            .frame(width: showAI ? 331 : 0, alignment: .leading)
            .opacity(showAI ? 1 : 0)
            .clipped()
            .allowsHitTesting(showAI)
        }
        .animation(.snappy(duration: 0.22, extraBounce: 0), value: isSidebarVisible)
        .animation(.snappy(duration: 0.22, extraBounce: 0), value: isInspectorVisible)
        .animation(.snappy(duration: 0.22, extraBounce: 0), value: isAILibrarianVisible)
        .onAppear {
            autoPilotOrbs.startScheduler(store: store)
            KnowledgeOS.shared.start(store: store)
            DemoMode.prepare(store: store)
            if let space = DemoMode.startSpace { selectedSpace = space }
        }
        .toolbar {
            ToolbarItem(placement: .navigation) {
                HStack(spacing: 8) {
                    Button {
                        withAnimation(.snappy(duration: 0.22, extraBounce: 0)) {
                            isSidebarVisible.toggle()
                        }
                    } label: {
                        Image(systemName: "sidebar.left")
                    }
                    .help("Toggle Sidebar (⌘\\)")

                    if selectedSpace == .library && hasActiveDocumentOpen {
                        Button {
                            closeActiveAndReturnToLibrary()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "chevron.left")
                                    .font(.system(size: 11, weight: .semibold))
                                Text("All Docs")
                                    .font(.system(size: 12.5, weight: .medium))
                            }
                        }
                        .help("Back to Library")
                    } else if selectedSpace == .blueprints, store.activeTab?.tabKind == .blueprint {
                        Button {
                            store.activeTabID = nil
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "chevron.left")
                                    .font(.system(size: 11, weight: .semibold))
                                Text("All Blueprints")
                                    .font(.system(size: 12.5, weight: .medium))
                            }
                        }
                        .help("Back to Blueprints")
                    }
                }
            }

            ToolbarItem(placement: .primaryAction) {
                HStack(spacing: 8) {
                    if selectedSpace == .library && hasActiveDocumentOpen {
                        Menu {
                            if store.secondaryTab != nil {
                                Button(role: .destructive) {
                                    store.closeSplitView()
                                } label: {
                                    Label("Close Split View", systemImage: "xmark.rectangle")
                                }
                                Divider()
                            }
                            ForEach(store.items.prefix(20)) { doc in
                                Button {
                                    store.openInSplitView(doc)
                                } label: {
                                    Label(doc.title, systemImage: outlineIcon(for: doc.kind))
                                }
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "rectangle.split.2x1")
                                    .font(.system(size: 12, weight: .semibold))
                                Text(store.secondaryTab != nil ? "Split On" : "Split")
                                    .font(.system(size: 12.5, weight: .medium))
                            }
                            .foregroundStyle(store.secondaryTab != nil ? accentViolet : .primary)
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                        .help("Open a second note Side-by-Side")
                    }

                    if selectedSpace == .library && activeTabSupportsConnections {
                        Button {
                            withAnimation(.easeInOut(duration: 0.16)) {
                                isInspectorVisible.toggle()
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "link")
                                    .font(.system(size: 12, weight: .semibold))
                                Text("Connections")
                                    .font(.system(size: 12.5, weight: .medium))
                            }
                            .foregroundStyle(isInspectorVisible ? accentViolet : .primary)
                        }
                        .help("Show Backlinks, Outline, Local Graph & AI Updates (⌘⌥\\)")
                    }

                    if WorkspaceModulesManager.shared.enableAILibrarian {
                        Button {
                            withAnimation(.easeInOut(duration: 0.16)) {
                                isAILibrarianVisible.toggle()
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 12, weight: .semibold))
                                Text("AI")
                                    .font(.system(size: 12.5, weight: .medium))
                            }
                            .foregroundStyle(isAILibrarianVisible ? accentViolet : .primary)
                        }
                        .help("Toggle Built-in AI Librarian (Ollama / BYOK)")
                    }

                    // Keep the last button off the window edge (toolbar items ignore .padding).
                    Color.clear.frame(width: 10, height: 1)
                }
            }
        }
        .overlay(alignment: .bottom) {
            if let toast = store.toastMessage {
                Text(toast)
                    .font(.callout.weight(.medium))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(.ultraThickMaterial)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(Color.primary.opacity(0.08), lineWidth: 1))
                    .shadow(color: .black.opacity(0.16), radius: 10, y: 4)
                    .padding(.bottom, 20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: store.toastMessage)
        .sheet(isPresented: $store.isShowingMCPSetup) { MCPSetupSheet() }
        .sheet(isPresented: $store.isShowingHelp) { HelpAboutSheet() }
        .sheet(isPresented: $store.isPresentingNewCourseSheet) { NewLearningPathSheet() }
        .sheet(isPresented: $store.isShowingDocsetCatalog) { DocsetCatalogSheet() }
        .sheet(isPresented: $store.isShowingQuickSearch) { QuickSearchSheet() }
        .sheet(isPresented: $store.isShowingThemeSettings) { ThemeSettingsSheet() }
        .sheet(isPresented: $store.updater.isShowingUpdateSheet) { AppUpdateSheet() }
        .sheet(isPresented: $isShowingOnboarding) { OnboardingWizardSheet() }
        .sheet(isPresented: $isShowingDiagramStudio) { DiagramStudioSheet() }
        .sheet(isPresented: $isShowingLivingLibraryHub) { LivingLibraryHubSheet() }
        .sheet(isPresented: $isShowingLiveSyncCenter) { LiveSyncCenterSheet() }
        .sheet(isPresented: $isShowingSettingsPopup) {
            SettingsSheet(
                librarian: aiLibrarian,
                orbs: autoPilotOrbs,
                onOpenLivingLibrary: { isShowingLivingLibraryHub = true },
                onOpenLiveSyncCenter: { isShowingLiveSyncCenter = true },
                onOpenDiagramStudio: { isShowingDiagramStudio = true },
                onOpenOnboarding: { isShowingOnboarding = true },
                onSelectLibrarySpace: { selectedSpace = .library }
            )
        }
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
        .alert("Reset Workspace (Start Fresh)?", isPresented: $isConfirmingWorkspaceReset) {
            Button("Cancel", role: .cancel) {}
            Button("Clear Everything", role: .destructive) {
                selectedFolderName = nil
                libraryFilter = .all
                selectedSpace = .library
                store.resetWorkspaceToEmpty()
            }
        } message: {
            Text("This will permanently remove all notes, snippets, courses, folders, links, blueprints, and canvas cards from your active storage (including iCloud Drive if enabled). Local .md files on disk will NOT be deleted.")
        }
        .alert("New Folder / Group", isPresented: $isCreatingFolder) {
            TextField("Folder name (e.g., Backend, Auth, iOS)", text: $newFolderNameInput)
            Button("Cancel", role: .cancel) {
                newFolderNameInput = ""
            }
            Button("Create") {
                let clean = newFolderNameInput.trimmingCharacters(in: .whitespacesAndNewlines)
                if !clean.isEmpty {
                    store.createFolder(named: clean)
                    selectedSpace = .library
                    selectedFolderName = clean
                    store.activeTabID = nil
                }
                newFolderNameInput = ""
            }
        } message: {
            Text("Group your notes, snippets, and docs into organized folders.")
        }
        .alert("Rename Folder", isPresented: Binding(get: { folderBeingRenamed != nil }, set: { if !$0 { folderBeingRenamed = nil } })) {
            TextField("Folder name", text: $newFolderNameInput)
            Button("Cancel", role: .cancel) { newFolderNameInput = ""; folderBeingRenamed = nil }
            Button("Rename") {
                if let old = folderBeingRenamed {
                    let parent = FolderPath.parent(old)
                    let clean = newFolderNameInput.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "/", with: "-")
                    store.renameFolder(old, to: newFolderNameInput)
                    if let sel = selectedFolderName, FolderPath.contains(old, sel), !clean.isEmpty {
                        selectedFolderName = FolderPath.replacingPrefix(old, with: parent.map { "\($0)/\(clean)" } ?? clean, in: sel)
                    }
                }
                newFolderNameInput = ""
                folderBeingRenamed = nil
            }
        } message: {
            Text("Notes inside keep their place; sub-folders move with it.")
        }
        .alert("New Sub-folder", isPresented: Binding(get: { subfolderParent != nil }, set: { if !$0 { subfolderParent = nil } })) {
            TextField("Sub-folder name", text: $newFolderNameInput)
            Button("Cancel", role: .cancel) { newFolderNameInput = ""; subfolderParent = nil }
            Button("Create") {
                let clean = newFolderNameInput.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "/", with: "-")
                if let parent = subfolderParent, !clean.isEmpty {
                    let path = "\(parent)/\(clean)"
                    store.createFolder(named: path)
                    selectedSpace = .library
                    selectedFolderName = path
                    store.activeTabID = nil
                }
                newFolderNameInput = ""
                subfolderParent = nil
            }
        } message: {
            Text("Inside \(subfolderParent ?? "")")
        }
        .onReceive(NotificationCenter.default.publisher(for: .aegisDocsOpenQuickSearch)) { _ in
            store.isShowingQuickSearch = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .aegisDocsToggleSidebar)) { _ in
            withAnimation(.easeInOut(duration: 0.16)) { isSidebarVisible.toggle() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .aegisDocsToggleInspector)) { _ in
            withAnimation(.easeInOut(duration: 0.16)) { isInspectorVisible.toggle() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .aegisDocsOpenGraph)) { _ in
            selectedSpace = .graph
        }
        .onReceive(NotificationCenter.default.publisher(for: .aegisDocsOpenDailyNote)) { _ in
            selectedSpace = .library
            store.openOrCreateDailyNote()
        }
        .onReceive(NotificationCenter.default.publisher(for: .aegisDocsOpenHelp)) { _ in
            store.isShowingHelp = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .aegisDocsNewItem)) { _ in
            selectedSpace = .library
            store.createInstantMarkdownNote()
        }
        .onChange(of: store.activeTabID) { _, newID in
            guard let id = newID, let tab = store.openTabs.first(where: { $0.id == id }) else { return }
            switch tab.tabKind {
            case .graph:
                selectedSpace = .graph
            case .canvas:
                selectedSpace = .canvas
            case .blueprint:
                selectedSpace = .blueprints
            default:
                selectedSpace = .library
            }
        }
        .onAppear {
            store.applyCurrentTheme()
            if !hasCompletedOnboarding {
                isShowingOnboarding = true
            }
        }
    }

    // MARK: - 1. Calm, Friendly Left Sidebar (Zero Clutter)

    private var friendlySidebar: some View {
        @Bindable var store = store
        let recentItems = store.items.sorted { $0.updatedAt > $1.updatedAt }.prefix(6)

        return VStack(alignment: .leading, spacing: 0) {
            // Brand Header
            HStack(spacing: 9) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 26, height: 26)
                Text("AegisDocs")
                    .font(.system(size: 15, weight: .bold))
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 12)

            // Big Friendly Primary CTA: "+ New Note"
            Button {
                selectedSpace = .library
                store.createInstantMarkdownNote(folderName: selectedFolderName)
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 20, height: 20)
                    Text("New Note")
                        .font(.system(size: 13.5, weight: .semibold))
                    Spacer()
                    Text("⌘N")
                        .font(.system(size: 11, design: .monospaced))
                        .opacity(0.75)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(
                    LinearGradient(
                        colors: [accentViolet, accentViolet.opacity(0.84)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .clipShape(RoundedRectangle(cornerRadius: 9))
                .shadow(color: accentViolet.opacity(0.25), radius: 5, y: 2)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 12)
            .padding(.bottom, 10)

            // Simple Search Bar
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 20, height: 20)
                TextField("Search...", text: $store.searchQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5))
                    .focused($isSearchFocused)
                    .onChange(of: store.searchQuery) { _, newVal in
                        if !newVal.isEmpty {
                            selectedSpace = .library
                            store.activeTabID = nil
                        }
                    }
                    .onSubmit { handleSearchSubmit() }
                if !store.searchQuery.isEmpty {
                    Button {
                        store.searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(Color.primary.opacity(0.055))
            .clipShape(RoundedRectangle(cornerRadius: 9))
            .padding(.horizontal, 12)
            .padding(.bottom, 12)

            // Unified Scrollable Sidebar Navigation (Spaces + Folders + Recent)
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    // Primary Spaces (Noura-style Modular Toggles)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("WORKSPACE")
                            .font(.system(size: 10, weight: .bold))
                            .tracking(0.6)
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 12)
                            .padding(.bottom, 3)

                        let mods = WorkspaceModulesManager.shared
                        let visibleSpaces = WorkspaceSpace.allCases.filter { sp in
                            switch sp {
                            case .library, .home, .ask, .databases, .architecture, .heal, .workItems, .insights: return true
                            case .planner: return mods.showPlanner
                            case .graph: return mods.showGraph
                            case .blueprints: return mods.showBlueprints
                            case .canvas: return mods.showCanvas
                            }
                        }
                        ForEach(visibleSpaces) { space in
                            let isSelected = (selectedSpace == space)
                            Button {
                                withAnimation(.easeInOut(duration: 0.14)) {
                                    selectedSpace = space
                                    if space == .library {
                                        selectedFolderName = nil
                                        store.activeTabID = nil
                                    } else if space == .blueprints {
                                        if store.activeTab?.tabKind != .blueprint {
                                            store.activeTabID = nil
                                        }
                                    }
                                }
                            } label: {
                                let isHighlighted = isSelected && (space != .library || selectedFolderName == nil)
                                HStack(spacing: 10) {
                                    Image(systemName: space.icon)
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundStyle(isHighlighted ? accentViolet : .secondary)
                                        .frame(width: 20, height: 20)
                                    Text(space.rawValue)
                                        .font(.system(size: 13.5, weight: isHighlighted ? .semibold : .medium))
                                        .foregroundStyle(isHighlighted ? Color.primary : Color.primary.opacity(0.82))
                                    Spacer()
                                    if space == .library && !store.items.isEmpty {
                                        Text("\(store.items.count)")
                                            .font(.system(size: 11, design: .monospaced))
                                            .foregroundStyle(.tertiary)
                                    } else if space == .heal && !KnowledgeOS.shared.pendingProposals.isEmpty {
                                        Text("\(KnowledgeOS.shared.pendingProposals.count)")
                                            .font(.system(size: 10.5, weight: .bold, design: .rounded))
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 1)
                                            .background(Capsule().fill(Color.orange))
                                    } else if space == .blueprints && !store.blueprints.isEmpty {
                                        Text("\(store.blueprints.count)")
                                            .font(.system(size: 11, design: .monospaced))
                                            .foregroundStyle(.tertiary)
                                    }
                                }
                                .padding(.horizontal, 12)
                                .frame(height: 35)
                                .background(
                                    RoundedRectangle(cornerRadius: AegisDS.controlRadius)
                                        .fill(isHighlighted ? accentViolet.opacity(0.13) : Color.clear)
                                )
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    // Folders / Groups Section
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text("FOLDERS")
                                .font(.system(size: 10, weight: .bold))
                                .tracking(0.6)
                                .foregroundStyle(.tertiary)
                            Spacer()
                            Button {
                                isCreatingFolder = true
                            } label: {
                                Image(systemName: "plus")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .help("New Folder / Group")
                        }
                        .padding(.horizontal, 12)
                        .padding(.bottom, 3)

                        if store.allFolderNames.isEmpty {
                            Button {
                                isCreatingFolder = true
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: "folder.badge.plus")
                                        .font(.system(size: 13.5, weight: .medium))
                                        .foregroundStyle(.tertiary)
                                        .frame(width: 20, height: 20)
                                    Text("New Folder...")
                                        .font(.system(size: 13))
                                        .foregroundStyle(.tertiary)
                                    Spacer()
                                }
                                .padding(.horizontal, 12)
                                .frame(height: 33)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        } else {
                            ForEach(store.allFolderNames, id: \.self) { folder in
                                let isFolderActive = (selectedSpace == .library && selectedFolderName == folder)
                                let count = store.itemCount(inFolder: folder)
                                let isDropTarget = folderDropTarget == folder
                                Button {
                                    selectedSpace = .library
                                    selectedFolderName = folder
                                    store.activeTabID = nil
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: isFolderActive ? "folder.fill" : "folder")
                                            .font(.system(size: 13.5, weight: .medium))
                                            .foregroundStyle(isFolderActive ? accentViolet : .secondary)
                                            .frame(width: 20, height: 20)
                                        Text(FolderPath.name(folder))
                                            .font(.system(size: 13, weight: isFolderActive ? .semibold : .regular))
                                            .foregroundStyle(isFolderActive ? Color.primary : Color.primary.opacity(0.82))
                                            .lineLimit(1)
                                        Spacer()
                                        if count > 0 {
                                            Text("\(count)")
                                                .font(.system(size: 11, design: .monospaced))
                                                .foregroundStyle(.tertiary)
                                        }
                                    }
                                    .padding(.leading, 12 + CGFloat(FolderPath.depth(folder)) * 16)
                                    .padding(.trailing, 12)
                                    .frame(height: 33)
                                    .background(
                                        RoundedRectangle(cornerRadius: AegisDS.controlRadius)
                                            .fill(isDropTarget ? accentViolet.opacity(0.25) : (isFolderActive ? accentViolet.opacity(0.13) : Color.clear))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: AegisDS.controlRadius)
                                            .strokeBorder(isDropTarget ? accentViolet : Color.clear, lineWidth: 1.5)
                                    )
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .help(folder)
                                .dropDestination(for: String.self) { ids, _ in
                                    var moved = 0
                                    for raw in ids {
                                        if let id = UUID(uuidString: raw), let item = store.items.first(where: { $0.id == id }),
                                           item.folderName != folder {
                                            store.moveItem(item, toFolder: folder)
                                            moved += 1
                                        }
                                    }
                                    return moved > 0
                                } isTargeted: { targeted in
                                    folderDropTarget = targeted ? folder : (folderDropTarget == folder ? nil : folderDropTarget)
                                }
                                .contextMenu {
                                    Button {
                                        selectedSpace = .library
                                        store.createInstantMarkdownNote(folderName: folder)
                                    } label: {
                                        Label("New Note in \(FolderPath.name(folder))", systemImage: "square.and.pencil")
                                    }
                                    Button {
                                        newFolderNameInput = ""
                                        subfolderParent = folder
                                    } label: {
                                        Label("New Sub-folder…", systemImage: "folder.badge.plus")
                                    }
                                    Button {
                                        newFolderNameInput = FolderPath.name(folder)
                                        folderBeingRenamed = folder
                                    } label: {
                                        Label("Rename…", systemImage: "pencil")
                                    }
                                    Divider()
                                    Button(role: .destructive) {
                                        if let sel = selectedFolderName, FolderPath.contains(folder, sel) { selectedFolderName = FolderPath.parent(folder) }
                                        store.deleteFolder(named: folder)
                                    } label: {
                                        Label("Delete Folder", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    }

                    // Clean "Recent" Quick Jump
                    VStack(alignment: .leading, spacing: 3) {
                        Text("RECENT")
                            .font(.system(size: 10, weight: .bold))
                            .tracking(0.6)
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 12)
                            .padding(.bottom, 3)

                        if recentItems.isEmpty {
                            Text("Recent notes appear here")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 4)
                        } else {
                            ForEach(Array(recentItems)) { item in
                                let isActive = (selectedSpace == .library && store.activeTab?.itemID == item.id)
                                Button {
                                    selectedSpace = .library
                                    store.openInTab(item)
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: outlineIcon(for: item.kind))
                                            .font(.system(size: 13, weight: .medium))
                                            .foregroundStyle(isActive ? accentViolet : .secondary)
                                            .frame(width: 20, height: 20)
                                        Text(item.title)
                                            .font(.system(size: 13, weight: isActive ? .semibold : .regular))
                                            .foregroundStyle(isActive ? Color.primary : Color.primary.opacity(0.82))
                                            .lineLimit(1)
                                        Spacer()
                                    }
                                    .padding(.horizontal, 12)
                                    .frame(height: 32)
                                    .background(
                                        RoundedRectangle(cornerRadius: AegisDS.controlRadius)
                                            .fill(isActive ? accentViolet.opacity(0.13) : Color.clear)
                                    )
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button(role: .destructive) {
                                        store.delete(item)
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 4)
                .padding(.bottom, 16)
            }

            Divider().opacity(0.45)

            // Clean 2-Item Bottom Bar: MCP Status + More/Settings Menu
            HStack(spacing: 8) {
                let mcpCount = store.mcpManager.connectedClientIDs.count
                Button {
                    store.isShowingMCPSetup = true
                } label: {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(mcpCount > 0 ? Color.green : accentViolet)
                            .frame(width: 8, height: 8)
                        Text(mcpCount > 0 ? "MCP (\(mcpCount))" : "Connect MCP")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.primary.opacity(0.06))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    store.isShowingHelp = true
                } label: {
                    Image(systemName: "questionmark.circle")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Help & Feature Guide (⌘?)")

                Button {
                    isShowingSettingsPopup = true
                } label: {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: "gearshape")
                            .font(.system(size: 15.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                        if store.updater.hasUpdateAvailable {
                            Circle()
                                .fill(Color.green)
                                .frame(width: 7, height: 7)
                                .offset(x: -2, y: 2)
                        }
                    }
                }
                .buttonStyle(.plain)
                .help("Settings, Sync, Updates & Tools (⌘,)")
                .keyboardShortcut(",", modifiers: .command)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.6))
    }

    // MARK: - 2. Spacious Main Content Area (1 Clear Space at a Time)

    @ViewBuilder
    private var mainContentArea: some View {
        VStack(spacing: 0) {
            if store.updater.shouldShowBanner,
               case .updateAvailable(let newVersion) = store.updater.status {
                HStack(spacing: 12) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(accentViolet)
                    Text("AegisDocs v\(newVersion) is ready")
                        .font(.system(size: 13, weight: .semibold))
                    if let size = store.updater.latestRelease?.formattedSize {
                        Text("(\(size))")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Release Notes") {
                        store.updater.isShowingUpdateSheet = true
                    }
                    .buttonStyle(AegisSecondaryButtonStyle())

                    Button {
                        store.updater.isShowingUpdateSheet = true
                        Task { await store.updater.downloadAndInstallInPlace() }
                    } label: {
                        Label(
                            store.updater.canSelfUpdateInPlace ? "Install & Relaunch" : "Download DMG",
                            systemImage: "arrow.down.circle.fill"
                        )
                    }
                    .buttonStyle(AegisPrimaryButtonStyle())

                    Button {
                        withAnimation(.easeOut(duration: 0.16)) {
                            store.updater.isBannerDismissed = true
                        }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .buttonStyle(AegisIconButtonStyle())
                    .help("Dismiss Banner")
                }
                .padding(.horizontal, AegisDS.topBarHorizontal)
                .padding(.vertical, 8)
                .background(accentViolet.opacity(0.09))
                Divider().opacity(0.55)
            }

            mainSpaceBody
        }
        .overlay {
            if isDropTargeted {
                ZStack {
                    accentViolet.opacity(0.12)
                    VStack(spacing: 10) {
                        Image(systemName: "tray.and.arrow.down.fill")
                            .font(.system(size: 36))
                            .foregroundStyle(accentViolet)
                        Text("Drop Markdown, Code, Images, or URLs into AegisDocs")
                            .font(.headline)
                    }
                    .padding(24)
                    .background(.regularMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
                    .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(accentViolet, style: StrokeStyle(lineWidth: 2, dash: [6, 4])))
                }
                .allowsHitTesting(false)
            }
        }
        .onDrop(of: [.fileURL, .url], isTargeted: $isDropTargeted) { providers in
            for provider in providers {
                if provider.hasItemConformingToTypeIdentifier("public.file-url") {
                    provider.loadItem(forTypeIdentifier: "public.file-url", options: nil) { item, _ in
                        if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                            Task { @MainActor in store.handleDroppedURLs([url]) }
                        } else if let url = item as? URL {
                            Task { @MainActor in store.handleDroppedURLs([url]) }
                        }
                    }
                } else if provider.hasItemConformingToTypeIdentifier("public.url") {
                    provider.loadItem(forTypeIdentifier: "public.url", options: nil) { item, _ in
                        if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                            Task { @MainActor in store.handleDroppedURLs([url]) }
                        } else if let url = item as? URL {
                            Task { @MainActor in store.handleDroppedURLs([url]) }
                        }
                    }
                }
            }
            return true
        }
    }

    @ViewBuilder
    private var mainSpaceBody: some View {
        switch selectedSpace {
        case .home:
            KnowledgeHomeView(onOpenDoc: openDocFromKnowledgeOS, onNavigate: { selectedSpace = $0 })
        case .ask:
            AskLibraryView(onOpenDoc: openDocFromKnowledgeOS)
        case .databases:
            KnowledgeDatabaseView(onOpenDoc: openDocFromKnowledgeOS)
        case .architecture:
            ArchitectureMapView(onOpenDoc: openDocFromKnowledgeOS)
        case .heal:
            HealQueueView(onOpenDoc: openDocFromKnowledgeOS)
        case .workItems:
            WorkItemsView(onOpenDoc: openDocFromKnowledgeOS)
        case .insights:
            InsightsView()
        case .planner:
            PlannerView { doc in
                selectedSpace = .library
                store.openInTab(doc)
            }
        case .graph:
            KnowledgeGraphView()
        case .canvas:
            SpatialCanvasView()
        case .blueprints:
            if let tab = store.activeTab, tab.tabKind == .blueprint, let bp = store.blueprint(for: tab.blueprintID) {
                BlueprintView(blueprint: bp)
            } else {
                blueprintsGalleryView
            }
        case .library:
            if let tab = store.activeTab, hasActiveDocumentOpen {
                VStack(spacing: 0) {
                    if openDocTabs.count > 1 {
                        minimalTabStrip
                        Divider().opacity(0.45)
                    }
                    if let secondTab = store.secondaryTab {
                        HSplitView {
                            tabContent(for: tab)
                                .frame(minWidth: 340, maxWidth: .infinity)

                            VStack(spacing: 0) {
                                HStack(spacing: 8) {
                                    Image(systemName: secondTab.tabKind.systemImage)
                                        .font(.caption)
                                        .foregroundStyle(accentViolet)
                                    Text(secondTab.title)
                                        .font(.callout.weight(.semibold))
                                        .lineLimit(1)
                                    Spacer()
                                    Button {
                                        store.closeSplitView()
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.caption.bold())
                                    }
                                    .buttonStyle(AegisIconButtonStyle())
                                    .help("Close Split Pane")
                                }
                                .padding(.horizontal, 16)
                                .frame(height: 44)
                                .background(.bar)
                                Divider().opacity(0.5)
                                tabContent(for: secondTab)
                            }
                            .frame(minWidth: 340, maxWidth: .infinity)
                        }
                    } else {
                        tabContent(for: tab)
                    }
                }
            } else {
                friendlyLibraryHomeView
            }
        }
    }

    private var openDocTabs: [WorkspaceTab] {
        store.openTabs.filter { $0.tabKind != .graph && $0.tabKind != .canvas }
    }

    private var minimalTabStrip: some View {
        HStack(spacing: 4) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(openDocTabs) { tab in
                        let isSelected = (tab.id == store.activeTabID)
                        HStack(spacing: 6) {
                            Image(systemName: tab.tabKind.systemImage)
                                .font(.system(size: 11))
                                .foregroundStyle(isSelected ? accentViolet : .secondary)
                            Text(tab.title)
                                .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                                .lineLimit(1)
                                .frame(maxWidth: 160, alignment: .leading)
                            TabCloseButton {
                                WebSessionRegistry.shared.removeSession(for: tab.id)
                                store.closeTab(tab.id)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 7)
                                .fill(isSelected ? Color.primary.opacity(0.08) : Color.clear)
                        )
                        .contentShape(Rectangle())
                        .onTapGesture { store.activeTabID = tab.id }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Friendly Library Home (Clean Cards & Generous Whitespace)

    private var friendlyLibraryHomeView: some View {
        let query = store.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        let filteredItems = store.items.filter { item in
            if let folder = selectedFolderName {
                guard FolderPath.contains(folder, item.folderName) else { return false }
            }
            let matchesTab: Bool
            switch libraryFilter {
            case .all: matchesTab = true
            case .notes: matchesTab = (item.kind == .note)
            case .snippets: matchesTab = (item.kind == .snippet || item.kind == .cheatSheet)
            case .saved: matchesTab = (item.kind == .url)
            case .courses, .local, .packs: matchesTab = false
            }
            guard matchesTab else { return false }
            if query.isEmpty { return true }
            return item.title.lowercased().contains(query)
                || item.notesMarkdown.lowercased().contains(query)
                || item.code.lowercased().contains(query)
                || item.tags.contains(where: { $0.lowercased().contains(query) })
                || KnowledgeGraphEngine.extractInlineTags(from: item.notesMarkdown).contains(where: { $0.contains(query) })
        }

        let filteredCourses = store.learningPaths.filter { path in
            guard selectedFolderName == nil else { return false }
            guard libraryFilter == .all || libraryFilter == .courses else { return false }
            if query.isEmpty { return true }
            return path.title.lowercased().contains(query)
        }

        let filteredLocal = store.localFiles.filter { file in
            guard selectedFolderName == nil else { return false }
            guard libraryFilter == .all || libraryFilter == .local else { return false }
            if query.isEmpty { return true }
            return file.relativePath.lowercased().contains(query)
        }

        return VStack(spacing: 0) {
            AegisPageHeader(
                title: !query.isEmpty
                    ? "Search: \"\(store.searchQuery)\""
                    : (selectedFolderName ?? "Library"),
                subtitle: selectedFolderName != nil
                    ? "Grouped items inside \(selectedFolderName!)"
                    : "\(store.items.count) docs • \(store.learningPaths.count) courses • \(store.localFiles.count) local files"
            ) {
                if !query.isEmpty {
                    Button {
                        store.createInstantMarkdownNote(title: store.searchQuery, folderName: selectedFolderName)
                        store.searchQuery = ""
                    } label: {
                        Label("Create \"\(store.searchQuery)\"", systemImage: "plus")
                    }
                    .buttonStyle(AegisPrimaryButtonStyle())
                } else {
                    if libraryFilter == .courses {
                        Button {
                            store.isPresentingNewCourseSheet = true
                        } label: {
                            Label("New Course", systemImage: "graduationcap")
                        }
                        .buttonStyle(AegisPrimaryButtonStyle())
                    } else {
                        Menu {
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
                                Label("New Web Bookmark", systemImage: "globe")
                            }
                            Button {
                                store.isPresentingNewCourseSheet = true
                            } label: {
                                Label("New Learning Course", systemImage: "graduationcap")
                            }
                            Divider()
                            Button {
                                isCreatingFolder = true
                            } label: {
                                Label("New Folder", systemImage: "folder.badge.plus")
                            }
                            Button {
                                store.importMarkdownVaultFromPanel()
                            } label: {
                                Label("Import Vault (.md / .zip)...", systemImage: "tray.and.arrow.down")
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "plus")
                                    .font(.system(size: 12, weight: .semibold))
                                Text("Add")
                                    .font(.system(size: 13, weight: .medium))
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 12)
                            .frame(height: AegisDS.buttonHeight)
                            .background(RoundedRectangle(cornerRadius: AegisDS.controlRadius).fill(AegisDS.subtleFill))
                            .overlay(RoundedRectangle(cornerRadius: AegisDS.controlRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .fixedSize()

                        Button {
                            store.createInstantMarkdownNote(folderName: selectedFolderName)
                        } label: {
                            Label("New Note", systemImage: "square.and.pencil")
                        }
                        .buttonStyle(AegisPrimaryButtonStyle())
                    }
                }
            }

            ScrollView {
                VStack(alignment: .leading, spacing: AegisDS.sectionSpacing) {
                    // Unified Filter Bar + Grid/List View Toggle (Exact 34pt Height & 9pt Radius)
                    HStack(spacing: 10) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(LibraryCategoryFilter.allCases) { f in
                                    AegisFilterPillButton(
                                        title: f.rawValue,
                                        isSelected: libraryFilter == f
                                    ) {
                                        withAnimation(.easeInOut(duration: 0.14)) {
                                            libraryFilter = f
                                        }
                                    }
                                }
                            }
                        }

                        HStack(spacing: 4) {
                            Button {
                                withAnimation(.easeInOut(duration: 0.14)) {
                                    isSelectingDocs.toggle()
                                    selectedDocIDs.removeAll()
                                }
                            } label: {
                                Image(systemName: isSelectingDocs ? "checkmark.circle.fill" : "checkmark.circle")
                            }
                            .buttonStyle(AegisIconButtonStyle(tint: isSelectingDocs ? accentViolet : .secondary))
                            .help(isSelectingDocs ? "Done selecting" : "Select multiple docs")

                            Button {
                                withAnimation(.easeInOut(duration: 0.14)) { isListView = false }
                            } label: {
                                Image(systemName: "square.grid.2x2")
                            }
                            .buttonStyle(AegisIconButtonStyle(tint: !isListView ? accentViolet : .secondary))
                            .help("Grid View")

                            Button {
                                withAnimation(.easeInOut(duration: 0.14)) { isListView = true }
                            } label: {
                                Image(systemName: "list.bullet")
                            }
                            .buttonStyle(AegisIconButtonStyle(tint: isListView ? accentViolet : .secondary))
                            .help("List View")
                        }
                    }

                // Inline Curated Docs Packs (Swift, Java, Kotlin, Android, Python, Go, Rust...)
                if libraryFilter == .packs {
                    inlineDocsPacksView(query: query)
                } else if filteredItems.isEmpty && filteredCourses.isEmpty && filteredLocal.isEmpty {
                    VStack(spacing: 16) {
                        if libraryFilter == .courses {
                            Image(systemName: "graduationcap")
                                .font(.system(size: 44))
                                .foregroundStyle(accentViolet)
                            Text("No Learning Courses Yet")
                                .font(.title3.bold())
                            Text("Create a step-by-step course manually with runnable code & quizzes, or ask your AI via MCP to generate one.")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 420)
                            HStack(spacing: 12) {
                                Button {
                                    store.isPresentingNewCourseSheet = true
                                } label: {
                                    Label("New Learning Course", systemImage: "graduationcap")
                                }
                                .buttonStyle(AegisPrimaryButtonStyle())

                                Button {
                                    store.isShowingMCPSetup = true
                                } label: {
                                    Label("Generate via MCP", systemImage: "antenna.radiowaves.left.and.right")
                                }
                                .buttonStyle(AegisSecondaryButtonStyle())
                            }
                        } else {
                            Image(nsImage: NSApp.applicationIconImage)
                                .resizable()
                                .interpolation(.high)
                                .frame(width: 64, height: 64)
                            Text("Start Your Knowledge Base")
                                .font(.title3.bold())
                            Text("Create a Markdown note, download Swift/Kotlin/Android Docs Packs, or load the Demo Workspace.")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 420)
                            HStack(spacing: 12) {
                                Button {
                                    store.createInstantMarkdownNote()
                                } label: {
                                    Label("New Markdown Note", systemImage: "square.and.pencil")
                                }
                                .buttonStyle(AegisPrimaryButtonStyle())

                                Button {
                                    store.isShowingDocsetCatalog = true
                                } label: {
                                    Label("Docs Packs (Swift, Kotlin...)", systemImage: "arrow.down.circle")
                                }
                                .buttonStyle(AegisSecondaryButtonStyle())

                                Button {
                                    store.loadDemoWorkspace()
                                } label: {
                                    Label("Load Demo Workspace", systemImage: "sparkles")
                                }
                                .buttonStyle(AegisSecondaryButtonStyle())
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 48)
                } else {
                    // Notes & Saved Docs (Grid OR List)
                    if !filteredItems.isEmpty {
                        if isSelectingDocs {
                            bulkSelectionBar(visible: filteredItems)
                        }
                        if isListView {
                            LazyVStack(spacing: 6) {
                                ForEach(filteredItems) { item in
                                    selectableDoc(item) { libraryDocListRow(item) }
                                }
                            }
                        } else {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 250, maximum: 360), spacing: AegisDS.gridSpacing)], spacing: AegisDS.gridSpacing) {
                                ForEach(filteredItems) { item in
                                    selectableDoc(item) { libraryDocCard(item) }
                                }
                            }
                        }
                    }

                    // Courses Section
                    if !filteredCourses.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Courses")
                                .font(.headline)
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 250, maximum: 360), spacing: 14)], spacing: 14) {
                                ForEach(filteredCourses) { path in
                                    Button {
                                        store.openLearningPathInTab(path)
                                    } label: {
                                        VStack(alignment: .leading, spacing: 8) {
                                            HStack {
                                                Image(systemName: "graduationcap.fill")
                                                    .foregroundStyle(accentViolet)
                                                Spacer()
                                                Text("\(path.completedCount)/\(path.lessons.count) steps")
                                                    .font(.caption.monospaced())
                                                    .foregroundStyle(.secondary)
                                            }
                                            Text(path.title)
                                                .font(.callout.weight(.semibold))
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)
                                            ProgressView(value: path.progress)
                                                .tint(accentViolet)
                                        }
                                        .padding(16)
                                        .background(Color.primary.opacity(0.04))
                                        .clipShape(RoundedRectangle(cornerRadius: 12))
                                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.07), lineWidth: 1))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    // Local .md Files Section
                    if !filteredLocal.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("Local Markdown Files")
                                    .font(.headline)
                                Spacer()
                                Button {
                                    store.createLocalMarkdownFileViaPanel()
                                } label: {
                                    Label("New .md File", systemImage: "doc.badge.plus")
                                }
                                .buttonStyle(AegisSecondaryButtonStyle())
                            }

                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 250, maximum: 360), spacing: AegisDS.gridSpacing)], spacing: AegisDS.gridSpacing) {
                                ForEach(filteredLocal.prefix(40)) { file in
                                    Button {
                                        store.openLocalFileInTab(file)
                                    } label: {
                                        HStack(spacing: 10) {
                                            Image(systemName: "doc.text")
                                                .font(.title3)
                                                .foregroundStyle(.teal)
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(URL(fileURLWithPath: file.filePath).lastPathComponent)
                                                    .font(.callout.weight(.medium))
                                                    .foregroundStyle(.primary)
                                                    .lineLimit(1)
                                                Text(file.folderName)
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                            }
                                            Spacer()
                                        }
                                        .padding(AegisDS.cardPadding)
                                        .background(AegisDS.cardFill)
                                        .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
                                        .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: AegisDS.contentMaxWidth, alignment: .leading)
            .padding(.horizontal, AegisDS.pageHorizontal)
            .padding(.vertical, AegisDS.pageVertical)
            .frame(maxWidth: .infinity)
            }
        }
        .background(Color(nsColor: .textBackgroundColor))
    }

    private func inlineDocsPacksView(query: String) -> some View {
        let packs = DocsetCatalog.allPacks.filter { pack in
            if query.isEmpty { return true }
            return pack.name.lowercased().contains(query)
                || pack.subtitle.lowercased().contains(query)
                || pack.category.rawValue.lowercased().contains(query)
        }

        return VStack(alignment: .leading, spacing: 12) {
            Text("Install or remove curated language documentation packs (Swift, Java, Kotlin, Android, Python, Go, Rust, SQL, DevOps...)")
                .font(.callout)
                .foregroundStyle(.secondary)

            if isListView {
                LazyVStack(spacing: 8) {
                    ForEach(packs) { pack in
                        docsPackListRow(pack)
                    }
                }
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 270), spacing: AegisDS.gridSpacing)], spacing: AegisDS.gridSpacing) {
                    ForEach(packs) { pack in
                        docsPackGridCard(pack)
                    }
                }
            }
        }
    }

    private func docsPackGridCard(_ pack: DocsetPack) -> some View {
        let installed = store.isPackInstalled(pack)
        let count = store.installedCount(in: pack)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: pack.category.systemImage)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(pack.category.accentColor)
                    .frame(width: 36, height: 36)
                    .background(pack.category.accentColor.opacity(0.14))
                    .clipShape(RoundedRectangle(cornerRadius: AegisDS.controlRadius))

                VStack(alignment: .leading, spacing: 2) {
                    Text(pack.name)
                        .font(.system(size: 14, weight: .semibold))
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        Text("\(pack.items.count) docs")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                        if installed {
                            Text("Installed")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(Color.green.opacity(0.15))
                                .foregroundStyle(.green)
                                .clipShape(Capsule())
                        } else if count > 0 {
                            Text("\(count)/\(pack.items.count)")
                                .font(.caption2.monospaced())
                                .foregroundStyle(.orange)
                        }
                    }
                }
                Spacer()
            }

            Text(pack.subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .frame(minHeight: 30, alignment: .topLeading)

            HStack {
                Spacer()
                if installed {
                    Button {
                        store.uninstallPack(pack)
                    } label: {
                        Label("Remove", systemImage: "trash")
                    }
                    .buttonStyle(AegisSecondaryButtonStyle())
                } else {
                    Button {
                        store.installPack(pack)
                    } label: {
                        Label("Add Pack", systemImage: "plus")
                    }
                    .buttonStyle(AegisPrimaryButtonStyle())
                }
            }
        }
        .padding(AegisDS.cardPadding)
        .aegisHoverCard()
    }

    private func docsPackListRow(_ pack: DocsetPack) -> some View {
        let installed = store.isPackInstalled(pack)
        let count = store.installedCount(in: pack)
        return HStack(spacing: 14) {
            Image(systemName: pack.category.systemImage)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(pack.category.accentColor)
                .frame(width: 38, height: 38)
                .background(pack.category.accentColor.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: AegisDS.controlRadius))

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(pack.name)
                        .font(.system(size: 14, weight: .semibold))
                    Text("\(pack.items.count) docs")
                        .font(.caption2.monospaced())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(AegisDS.subtleFill)
                        .foregroundStyle(.secondary)
                        .clipShape(Capsule())
                    if installed {
                        Text("Installed")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.green.opacity(0.15))
                            .foregroundStyle(.green)
                            .clipShape(Capsule())
                    } else if count > 0 {
                        Text("\(count)/\(pack.items.count)")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.orange)
                    }
                }
                Text(pack.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            if installed {
                Button {
                    store.uninstallPack(pack)
                } label: {
                    Label("Remove", systemImage: "trash")
                }
                .buttonStyle(AegisSecondaryButtonStyle())
            } else {
                Button {
                    store.installPack(pack)
                } label: {
                    Label("Add Pack", systemImage: "plus")
                }
                .buttonStyle(AegisPrimaryButtonStyle())
            }
        }
        .padding(14)
        .aegisHoverCard(cornerRadius: 12)
    }

    // MARK: - Bulk selection

    /// In selection mode a tap toggles the checkbox instead of opening the doc.
    @ViewBuilder
    private func selectableDoc<Content: View>(_ item: DocItem, @ViewBuilder content: () -> Content) -> some View {
        if isSelectingDocs {
            let isOn = selectedDocIDs.contains(item.id)
            content()
                .allowsHitTesting(false)
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(isOn ? accentViolet : Color.clear, lineWidth: 2)
                )
                .overlay(alignment: .topTrailing) {
                    Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 18))
                        .foregroundStyle(isOn ? accentViolet : .secondary)
                        .background(Circle().fill(Color(nsColor: .textBackgroundColor)))
                        .padding(8)
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    if isOn { selectedDocIDs.remove(item.id) } else { selectedDocIDs.insert(item.id) }
                }
        } else {
            content()
        }
    }

    private func bulkSelectionBar(visible: [DocItem]) -> some View {
        let visibleIDs = Set(visible.map(\.id))
        let allSelected = !visibleIDs.isEmpty && visibleIDs.isSubset(of: selectedDocIDs)
        let count = selectedDocIDs.count
        return HStack(spacing: 10) {
            Text(count == 0 ? "Tap docs to select them" : "\(count) selected")
                .font(.callout.weight(.semibold))
            Spacer()
            Button(allSelected ? "Deselect All" : "Select All (\(visible.count))") {
                if allSelected { selectedDocIDs.subtract(visibleIDs) } else { selectedDocIDs.formUnion(visibleIDs) }
            }
            .buttonStyle(AegisSecondaryButtonStyle())
            Button(role: .destructive) {
                isConfirmingBulkDelete = true
            } label: {
                Label("Delete \(count)", systemImage: "trash")
            }
            .buttonStyle(AegisPrimaryButtonStyle())
            .tint(.red)
            .disabled(count == 0)
            Button("Cancel") {
                isSelectingDocs = false
                selectedDocIDs.removeAll()
            }
            .buttonStyle(AegisSecondaryButtonStyle())
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 10).fill(accentViolet.opacity(0.08)))
        .confirmationDialog(
            "Delete \(count) doc\(count == 1 ? "" : "s")?",
            isPresented: $isConfirmingBulkDelete,
            titleVisibility: .visible
        ) {
            Button("Delete \(count)", role: .destructive) {
                store.deleteItems(ids: selectedDocIDs)
                selectedDocIDs.removeAll()
                isSelectingDocs = false
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This permanently removes them from your library. This cannot be undone.")
        }
    }

    private func libraryDocListRow(_ item: DocItem) -> some View {
        let allTags = Array(Set(item.tags + KnowledgeGraphEngine.extractInlineTags(from: item.notesMarkdown))).sorted()
        let excerpt: String = {
            let raw = item.subtitle.isEmpty ? (item.notesMarkdown.isEmpty ? item.code : item.notesMarkdown) : item.subtitle
            return raw.replacingOccurrences(of: "#", with: "")
                .replacingOccurrences(of: "\n", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }()

        return Button {
            store.openInTab(item)
        } label: {
            HStack(spacing: 14) {
                Image(systemName: outlineIcon(for: item.kind))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(item.kind.badgeColor)
                    .frame(width: 34, height: 34)
                    .background(item.kind.badgeColor.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 9))

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(item.title)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        if item.isFavorite {
                            Image(systemName: "star.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(.yellow)
                        }
                    }
                    if !excerpt.isEmpty {
                        Text(excerpt)
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 16)

                HStack(spacing: 8) {
                    if let folder = item.folderName, !folder.isEmpty {
                        HStack(spacing: 4) {
                            Image(systemName: "folder")
                                .font(.system(size: 9.5))
                            Text(folder)
                                .font(.system(size: 11, weight: .medium))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(AegisDS.subtleFill)
                        .foregroundStyle(.secondary)
                        .clipShape(Capsule())
                    }

                    if let st = item.docStatus {
                        HStack(spacing: 4) {
                            Circle().fill(st.color).frame(width: 6, height: 6)
                            Text(st.rawValue)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(st.color)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(st.color.opacity(0.12))
                        .clipShape(Capsule())
                    }

                    ForEach(allTags.prefix(2), id: \.self) { tag in
                        Text("#\(tag)")
                            .font(.system(size: 11))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(AegisDS.subtleFill)
                            .foregroundStyle(.secondary)
                            .clipShape(Capsule())
                    }

                    Text(item.updatedAt, format: .dateTime.month(.abbreviated).day())
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.tertiary)
                        .frame(width: 52, alignment: .trailing)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .aegisHoverCard(cornerRadius: 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .draggable(item.id.uuidString)
        .contextMenu {
            libraryDocContextMenu(item)
        }
    }

    @ViewBuilder
    private func libraryDocContextMenu(_ item: DocItem) -> some View {
        Button {
            selectedSpace = .library
            store.openInSplitView(item)
        } label: {
            Label("Open Side-by-Side (Split View)", systemImage: "rectangle.split.2x1")
        }
        Menu("Move to Folder") {
            Button {
                store.moveItem(item, toFolder: nil)
            } label: {
                Label(item.folderName == nil ? "None ✓" : "None (Unfiled)", systemImage: "tray")
            }
            if !store.allFolderNames.isEmpty {
                Divider()
                ForEach(store.allFolderNames, id: \.self) { folder in
                    Button {
                        store.moveItem(item, toFolder: folder)
                    } label: {
                        Label(String(repeating: "    ", count: FolderPath.depth(folder)) + FolderPath.name(folder) + (item.folderName == folder ? " ✓" : ""), systemImage: "folder")
                    }
                }
            }
            Divider()
            Button {
                isCreatingFolder = true
            } label: {
                Label("New Folder...", systemImage: "folder.badge.plus")
            }
        }
        Button {
            store.toggleFavorite(item)
        } label: {
            Label(item.isFavorite ? "Unfavorite" : "Favorite", systemImage: item.isFavorite ? "star.slash" : "star")
        }
        Button {
            store.openGraphTab(focusNodeID: KnowledgeNodeID.doc(item.id))
            selectedSpace = .graph
        } label: {
            Label("Show in Graph", systemImage: "point.3.connected.trianglepath.dotted")
        }
        Divider()
        Button(role: .destructive) {
            store.delete(item)
        } label: {
            Label("Delete", systemImage: "trash")
        }
    }

    private func libraryDocCard(_ item: DocItem) -> some View {
        let previewText: String = {
            let raw = item.notesMarkdown.isEmpty ? (item.code.isEmpty ? item.subtitle : item.code) : item.notesMarkdown
            return raw.replacingOccurrences(of: "#", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }()
        let allTags = Array(Set(item.tags + KnowledgeGraphEngine.extractInlineTags(from: item.notesMarkdown))).sorted()

        return Button {
            store.openInTab(item)
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                // Top Row: Subtle Type + Date + Favorite
                HStack(spacing: 7) {
                    Image(systemName: outlineIcon(for: item.kind))
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(item.kind.badgeColor)
                        .frame(width: 24, height: 24)
                        .background(item.kind.badgeColor.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 6))

                    Text(item.kind.shortLabel)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)

                    Spacer()

                    Text(item.updatedAt, format: .dateTime.month(.abbreviated).day())
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.tertiary)

                    if item.isFavorite {
                        Image(systemName: "star.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.yellow)
                    }
                }

                // Middle: High-Contrast Title + Readable Excerpt
                VStack(alignment: .leading, spacing: 5) {
                    Text(item.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Text(previewText.isEmpty ? "Click to open and start writing..." : previewText)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .lineSpacing(3.5)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 4)

                // Footer: Folder + Status + Tags (pinned cleanly to bottom for uniform card heights)
                HStack(spacing: 6) {
                    if let folder = item.folderName, !folder.isEmpty {
                        HStack(spacing: 4) {
                            Image(systemName: "folder")
                                .font(.system(size: 9.5))
                            Text(folder)
                                .font(.system(size: 11, weight: .medium))
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(AegisDS.subtleFill)
                        .foregroundStyle(.secondary)
                        .clipShape(Capsule())
                    }

                    if let st = item.docStatus {
                        HStack(spacing: 4) {
                            Circle().fill(st.color).frame(width: 6, height: 6)
                            Text(st.rawValue)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(st.color)
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(st.color.opacity(0.12))
                        .clipShape(Capsule())
                    }

                    ForEach(allTags.prefix(2), id: \.self) { tag in
                        Text("#\(tag)")
                            .font(.system(size: 11))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(AegisDS.subtleFill)
                            .foregroundStyle(.secondary)
                            .clipShape(Capsule())
                    }
                    Spacer(minLength: 0)
                }
                .frame(height: 22)
            }
            .padding(AegisDS.cardPadding)
            .frame(maxWidth: .infinity, minHeight: 152, alignment: .topLeading)
            .aegisHoverCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .draggable(item.id.uuidString)
        .contextMenu {
            Button {
                selectedSpace = .library
                store.openInSplitView(item)
            } label: {
                Label("Open Side-by-Side (Split View)", systemImage: "rectangle.split.2x1")
            }
            Menu("Move to Folder") {
                Button {
                    store.moveItem(item, toFolder: nil)
                } label: {
                    Label(item.folderName == nil ? "None ✓" : "None (Unfiled)", systemImage: "tray")
                }
                if !store.allFolderNames.isEmpty {
                    Divider()
                    ForEach(store.allFolderNames, id: \.self) { folder in
                        Button {
                            store.moveItem(item, toFolder: folder)
                        } label: {
                            Label(String(repeating: "    ", count: FolderPath.depth(folder)) + FolderPath.name(folder) + (item.folderName == folder ? " ✓" : ""), systemImage: "folder")
                        }
                    }
                }
                Divider()
                Button {
                    isCreatingFolder = true
                } label: {
                    Label("New Folder...", systemImage: "folder.badge.plus")
                }
            }
            Button {
                store.toggleFavorite(item)
            } label: {
                Label(item.isFavorite ? "Unfavorite" : "Favorite", systemImage: item.isFavorite ? "star.slash" : "star")
            }
            Button {
                store.openGraphTab(focusNodeID: KnowledgeNodeID.doc(item.id))
                selectedSpace = .graph
            } label: {
                Label("Show in Graph", systemImage: "point.3.connected.trianglepath.dotted")
            }
            Divider()
            Button(role: .destructive) {
                store.delete(item)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    // MARK: - Friendly Blueprints Gallery

    private var blueprintsGalleryView: some View {
        VStack(spacing: 0) {
            AegisPageHeader(
                title: "Project Blueprints",
                subtitle: "Bundle related docs, notes, and checklists for building a feature"
            ) {
                Button {
                    store.createBlueprint()
                } label: {
                    Label("New Blueprint", systemImage: "plus")
                }
                .buttonStyle(AegisPrimaryButtonStyle())
            }

            ScrollView {
                VStack(alignment: .leading, spacing: AegisDS.sectionSpacing) {
                    if store.blueprints.isEmpty {
                    VStack(spacing: 14) {
                        Image(systemName: "compass.drawing")
                            .font(.system(size: 42))
                            .foregroundStyle(accentViolet)
                        Text("No Blueprints Yet")
                            .font(.title3.bold())
                        Text("Create a Blueprint to collect support docs, architecture notes, and a build checklist for your next feature.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 400)
                        Button {
                            store.createBlueprint()
                        } label: {
                            Label("Create First Blueprint", systemImage: "plus")
                        }
                        .buttonStyle(AegisPrimaryButtonStyle())
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 56)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 250, maximum: 360), spacing: AegisDS.gridSpacing)], spacing: AegisDS.gridSpacing) {
                        ForEach(store.blueprints) { bp in
                            Button {
                                store.openBlueprintInTab(bp)
                            } label: {
                                VStack(alignment: .leading, spacing: 10) {
                                    HStack {
                                        Label(bp.status.rawValue, systemImage: bp.status.icon)
                                            .font(.caption.weight(.semibold))
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3)
                                            .background(bp.status.color.opacity(0.16))
                                            .foregroundStyle(bp.status.color)
                                            .clipShape(Capsule())
                                        Spacer()
                                        Text("\(bp.linkedNodeIDs.count) docs")
                                            .font(.caption.monospaced())
                                            .foregroundStyle(.secondary)
                                    }

                                    Text(bp.title)
                                        .font(.headline)
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)

                                    Text(bp.goal.isEmpty ? "Click to add goals, support docs, and tasks..." : bp.goal)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)

                                    if !bp.tasks.isEmpty {
                                        Text("\(bp.completedTasksCount)/\(bp.tasks.count) tasks completed")
                                            .font(.caption2.monospaced())
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .padding(AegisDS.cardPadding)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(AegisDS.cardFill)
                                .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
                                .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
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
            }
                .padding(.horizontal, AegisDS.pageHorizontal)
                .padding(.vertical, AegisDS.pageVertical)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(Color(nsColor: .textBackgroundColor))
    }

    // MARK: - Tab Content Router & Helpers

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

    private func openDocFromKnowledgeOS(_ doc: DocItem) {
        selectedSpace = .library
        if let fresh = store.items.first(where: { $0.id == doc.id }) {
            store.openInTab(fresh)
        }
    }

    private func closeActiveAndReturnToLibrary() {
        store.activeTabID = nil
    }

    private func outlineIcon(for kind: DocItemKind) -> String {
        switch kind {
        case .note: return "doc.text"
        case .url: return "globe"
        case .snippet: return "chevron.left.forwardslash.chevron.right"
        case .cheatSheet: return "list.bullet.rectangle"
        }
    }

    private func handleSearchSubmit() {
        let q = store.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        if q.hasPrefix("http://") || q.hasPrefix("https://") {
            store.openURLInNewTab(title: q, urlString: q)
            return
        }
        if let first = store.items.first(where: { $0.title.localizedCaseInsensitiveContains(q) }) {
            store.openInTab(first)
        }
    }
}


/// Tab close button with a comfortable 20pt hit area and hover feedback.
private struct TabCloseButton: View {
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(isHovering ? .primary : .tertiary)
                .frame(width: 20, height: 20)
                .background(
                    RoundedRectangle(cornerRadius: 5)
                        .fill(Color.primary.opacity(isHovering ? 0.12 : 0))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help("Close tab (⌘W)")
    }
}
