import AppKit
import Foundation
import Observation
import UniformTypeIdentifiers
import WebKit

@Observable
@MainActor
final class DocStore {
    var items: [DocItem] = []
    var learningPaths: [LearningPath] = []
    var localFolders: [LocalDocFolder] = []
    var localFiles: [LocalDocFile] = []
    var selectedFilter: SidebarFilter = .all
    var searchQuery: String = ""

    // Multi-tab workspace
    var openTabs: [WorkspaceTab] = []
    var activeTabID: UUID?
    var requestedLessonIDByPath: [UUID: UUID] = [:]

    // UI transient state
    var isShowingQuickSearch: Bool = false
    var isShowingDocsetCatalog: Bool = false
    var isShowingMCPSetup: Bool = false
    var isShowingHelp: Bool = false
    var isPresentingNewCourseSheet: Bool = false
    var editingItem: DocItem?
    var isPresentingNewItemSheet: Bool = false
    var newItemPresetURL: String?
    var newItemPresetTitle: String?
    var toastMessage: String?

    // Live MCP status & iCloud Sync
    var mcpManager = MCPClientManager()
    var isICloudSyncEnabled: Bool = false

    private let fileManager = FileManager.default
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private var lastLibraryModDate: Date?
    private var lastPathsModDate: Date?
    private var lastFoldersModDate: Date?
    private var watcherTask: Task<Void, Never>?

    var localAppSupportDir: URL {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("AegisDocs", isDirectory: true)
        if !fileManager.fileExists(atPath: dir.path) {
            try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    var iCloudDriveRootDir: URL {
        fileManager.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true)
    }

    var iCloudAegisDocsDir: URL {
        iCloudDriveRootDir.appendingPathComponent("AegisDocs", isDirectory: true)
    }

    var isICloudDriveAvailable: Bool {
        fileManager.fileExists(atPath: iCloudDriveRootDir.path)
    }

    var storageConfigFileURL: URL {
        localAppSupportDir.appendingPathComponent("storage_config.json")
    }

    var appSupportDir: URL {
        if isICloudSyncEnabled && isICloudDriveAvailable {
            let dir = iCloudAegisDocsDir
            if !fileManager.fileExists(atPath: dir.path) {
                try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
            }
            return dir
        }
        return localAppSupportDir
    }

    var libraryFileURL: URL {
        appSupportDir.appendingPathComponent("library.json")
    }

    var learningPathsFileURL: URL {
        appSupportDir.appendingPathComponent("learning_paths.json")
    }

    var localFoldersFileURL: URL {
        appSupportDir.appendingPathComponent("local_folders.json")
    }

    var offlineArchivesDir: URL {
        let dir = appSupportDir.appendingPathComponent("offline_archives", isDirectory: true)
        if !fileManager.fileExists(atPath: dir.path) {
            try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    init() {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        self.encoder = enc

        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        self.decoder = dec

        loadStorageConfig()
        load()
        loadLearningPaths()
        loadLocalFolders()
        mcpManager.refreshStatuses()
        if let firstPath = learningPaths.first {
            openLearningPathInTab(firstPath)
        } else if let first = items.first {
            openInTab(first)
        } else {
            openDashboardTab()
        }
        startLiveFileWatcher()
    }

    // MARK: - Live File Watcher (Syncs automatically with devdash-mcp!)

    private func startLiveFileWatcher() {
        watcherTask?.cancel()
        watcherTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1.5))
                self?.checkExternalFileChanges()
            }
        }
    }

    private func fileModDate(_ url: URL) -> Date? {
        (try? fileManager.attributesOfItem(atPath: url.path)[.modificationDate]) as? Date
    }

    private func checkExternalFileChanges() {
        if let mod = fileModDate(libraryFileURL),
           lastLibraryModDate == nil || mod > lastLibraryModDate! {
            lastLibraryModDate = mod
            if let data = try? Data(contentsOf: libraryFileURL),
               let decoded = try? decoder.decode([DocItem].self, from: data) {
                items = decoded.map { item in
                    var copy = item
                    copy.hasOfflineArchive = fileManager.fileExists(atPath: offlineArchiveURL(for: item.id).path)
                    return copy
                }
            }
        }

        if let mod = fileModDate(learningPathsFileURL),
           lastPathsModDate == nil || mod > lastPathsModDate! {
            let previousCount = learningPaths.count
            lastPathsModDate = mod
            if let data = try? Data(contentsOf: learningPathsFileURL),
               let decoded = try? decoder.decode([LearningPath].self, from: data) {
                learningPaths = decoded
                if decoded.count > previousCount, let newest = decoded.first {
                    showToast("New Learning Path synced from MCP: \"\(newest.title)\"")
                }
            }
        }

        if let mod = fileModDate(localFoldersFileURL),
           lastFoldersModDate == nil || mod > lastFoldersModDate! {
            lastFoldersModDate = mod
            if let data = try? Data(contentsOf: localFoldersFileURL),
               let decoded = try? decoder.decode([LocalDocFolder].self, from: data) {
                localFolders = decoded
                scanLocalFolders()
            }
        }
    }

    // MARK: - iCloud Drive Sync

    private struct StorageConfig: Codable {
        var useICloudDrive: Bool
    }

    private func loadStorageConfig() {
        guard let data = try? Data(contentsOf: storageConfigFileURL),
              let cfg = try? decoder.decode(StorageConfig.self, from: data) else {
            isICloudSyncEnabled = false
            return
        }
        isICloudSyncEnabled = cfg.useICloudDrive && isICloudDriveAvailable
    }

    private func saveStorageConfig() {
        let cfg = StorageConfig(useICloudDrive: isICloudSyncEnabled)
        if let data = try? encoder.encode(cfg) {
            try? data.write(to: storageConfigFileURL, options: .atomic)
        }
    }

    func toggleICloudSync() {
        setICloudSync(enabled: !isICloudSyncEnabled)
    }

    func setICloudSync(enabled: Bool) {
        if enabled {
            guard isICloudDriveAvailable else {
                showToast("iCloud Drive is not enabled on this Mac")
                return
            }
            let targetDir = iCloudAegisDocsDir
            try? fileManager.createDirectory(at: targetDir, withIntermediateDirectories: true)

            // Merge existing iCloud library + local library
            let cloudLibURL = targetDir.appendingPathComponent("library.json")
            if let data = try? Data(contentsOf: cloudLibURL),
               let cloudItems = try? decoder.decode([DocItem].self, from: data) {
                let localIDs = Set(items.map(\.id))
                for cItem in cloudItems where !localIDs.contains(cItem.id) {
                    items.append(cItem)
                }
            }

            // Merge existing iCloud learning paths + local paths
            let cloudPathsURL = targetDir.appendingPathComponent("learning_paths.json")
            if let data = try? Data(contentsOf: cloudPathsURL),
               let cloudPaths = try? decoder.decode([LearningPath].self, from: data) {
                let localIDs = Set(learningPaths.map(\.id))
                for cPath in cloudPaths where !localIDs.contains(cPath.id) {
                    learningPaths.append(cPath)
                }
            }

            // Copy local offline archives to iCloud if not already present
            let localOffline = localAppSupportDir.appendingPathComponent("offline_archives", isDirectory: true)
            let cloudOffline = targetDir.appendingPathComponent("offline_archives", isDirectory: true)
            try? fileManager.createDirectory(at: cloudOffline, withIntermediateDirectories: true)
            if let files = try? fileManager.contentsOfDirectory(at: localOffline, includingPropertiesForKeys: nil) {
                for f in files {
                    let dest = cloudOffline.appendingPathComponent(f.lastPathComponent)
                    if !fileManager.fileExists(atPath: dest.path) {
                        try? fileManager.copyItem(at: f, to: dest)
                    }
                }
            }

            isICloudSyncEnabled = true
            saveStorageConfig()
            save()
            saveLearningPaths()
            saveLocalFolders()
            showToast("iCloud Drive Sync enabled! Syncing via iCloud Drive/AegisDocs")
        } else {
            isICloudSyncEnabled = false
            saveStorageConfig()
            save()
            saveLearningPaths()
            saveLocalFolders()
            showToast("iCloud Drive Sync disabled (using local storage)")
        }
    }

    func revealActiveStorageInFinder() {
        NSWorkspace.shared.open(appSupportDir)
    }

    // MARK: - Persistence

    func load() {
        if fileManager.fileExists(atPath: libraryFileURL.path),
           let data = try? Data(contentsOf: libraryFileURL),
           let decoded = try? decoder.decode([DocItem].self, from: data) {
            items = decoded.map { item in
                var copy = item
                copy.hasOfflineArchive = fileManager.fileExists(atPath: offlineArchiveURL(for: item.id).path)
                return copy
            }
            lastLibraryModDate = fileModDate(libraryFileURL)
        } else {
            items = []
            save()
        }
    }

    func save() {
        do {
            let data = try encoder.encode(items)
            try data.write(to: libraryFileURL, options: .atomic)
            lastLibraryModDate = fileModDate(libraryFileURL)
        } catch {
            showToast("Failed to save library: \(error.localizedDescription)")
        }
    }

    func loadLearningPaths() {
        if fileManager.fileExists(atPath: learningPathsFileURL.path),
           let data = try? Data(contentsOf: learningPathsFileURL),
           let decoded = try? decoder.decode([LearningPath].self, from: data) {
            learningPaths = decoded
            lastPathsModDate = fileModDate(learningPathsFileURL)
        } else {
            learningPaths = []
            saveLearningPaths()
        }
    }

    func saveLearningPaths() {
        do {
            let data = try encoder.encode(learningPaths)
            try data.write(to: learningPathsFileURL, options: .atomic)
            lastPathsModDate = fileModDate(learningPathsFileURL)
        } catch {
            showToast("Failed to save learning paths: \(error.localizedDescription)")
        }
    }

    func loadLocalFolders() {
        if fileManager.fileExists(atPath: localFoldersFileURL.path),
           let data = try? Data(contentsOf: localFoldersFileURL),
           let decoded = try? decoder.decode([LocalDocFolder].self, from: data) {
            localFolders = decoded
            lastFoldersModDate = fileModDate(localFoldersFileURL)
        }
        scanLocalFolders()
    }

    func saveLocalFolders() {
        do {
            let data = try encoder.encode(localFolders)
            try data.write(to: localFoldersFileURL, options: .atomic)
            lastFoldersModDate = fileModDate(localFoldersFileURL)
        } catch {
            showToast("Failed to save local folders: \(error.localizedDescription)")
        }
    }

    func linkLocalFolderViaPanel() {
        let panel = NSOpenPanel()
        panel.title = "Select Local Documentation Folder (Markdown / OpenAPI / Code)"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false

        guard panel.runModal() == .OK, let url = panel.url else { return }
        let path = url.path
        if localFolders.contains(where: { $0.path == path }) {
            showToast("Folder already linked")
            return
        }
        let folder = LocalDocFolder(name: url.lastPathComponent, path: path)
        localFolders.insert(folder, at: 0)
        saveLocalFolders()
        scanLocalFolders()
        showToast("Linked local folder \"\(folder.name)\"")
    }

    func removeLocalFolder(_ folder: LocalDocFolder) {
        localFolders.removeAll { $0.id == folder.id }
        openTabs.removeAll { tab in
            guard let fp = tab.localFilePath else { return false }
            return fp.hasPrefix(folder.path)
        }
        saveLocalFolders()
        scanLocalFolders()
        showToast("Unlinked folder \"\(folder.name)\"")
    }

    func scanLocalFolders() {
        let allowedExts: Set<String> = ["md", "markdown", "txt", "yaml", "yml", "json"]
        let skippedDirs: Set<String> = [".git", "node_modules", ".build", "DerivedData", "Pods", ".venv", "dist"]
        var found: [LocalDocFile] = []

        for folder in localFolders {
            let rootURL = URL(fileURLWithPath: folder.path)
            guard let enumerator = fileManager.enumerator(
                at: rootURL,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            ) else { continue }

            var countForFolder = 0
            while let fileURL = enumerator.nextObject() as? URL {
                let name = fileURL.lastPathComponent
                if let isDir = try? fileURL.resourceValues(forKeys: [.isDirectoryKey]).isDirectory, isDir {
                    if skippedDirs.contains(name) {
                        enumerator.skipDescendants()
                    }
                    continue
                }
                let ext = fileURL.pathExtension.lowercased()
                guard allowedExts.contains(ext) else { continue }

                let rel = fileURL.path.replacingOccurrences(of: folder.path + "/", with: "")
                found.append(LocalDocFile(
                    folderName: folder.name,
                    relativePath: rel,
                    filePath: fileURL.path,
                    fileExtension: ext
                ))
                countForFolder += 1
                if countForFolder >= 200 { break }
            }
        }
        localFiles = found.sorted { $0.relativePath.localizedCaseInsensitiveCompare($1.relativePath) == .orderedAscending }
    }

    // MARK: - Filtering & Search

    var allTags: [String] {
        let set = Set(items.flatMap { $0.tags.map { $0.lowercased() } })
        return set.sorted()
    }

    var filteredLearningPaths: [LearningPath] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return learningPaths }
        return learningPaths.filter { path in
            path.title.lowercased().contains(q) ||
            path.subtitle.lowercased().contains(q) ||
            path.category.lowercased().contains(q) ||
            path.lessons.contains { $0.title.lowercased().contains(q) || $0.summary.lowercased().contains(q) }
        }
    }

    var filteredLocalFiles: [LocalDocFile] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return localFiles }
        return localFiles.filter {
            $0.relativePath.lowercased().contains(q) || $0.folderName.lowercased().contains(q)
        }
    }

    var filteredItems: [DocItem] {
        if selectedFilter == .learnPaths || selectedFilter == .localFolders { return [] }
        let base = items.filter { matchesFilter($0, filter: selectedFilter) }
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else {
            return base.sorted {
                if $0.isFavorite != $1.isFavorite { return $0.isFavorite && !$1.isFavorite }
                return $0.updatedAt > $1.updatedAt
            }
        }
        return search(query: q, in: base)
    }

    func search(query: String, in source: [DocItem]? = nil) -> [DocItem] {
        let pool = source ?? items
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else {
            return pool.sorted {
                if $0.isFavorite != $1.isFavorite { return $0.isFavorite && !$1.isFavorite }
                return $0.updatedAt > $1.updatedAt
            }
        }
        return pool
            .compactMap { item -> (DocItem, Int)? in
                guard let score = FuzzyMatcher.score(query: q, item: item) else { return nil }
                return (item, score)
            }
            .sorted { $0.1 > $1.1 }
            .map { $0.0 }
    }

    func count(for filter: SidebarFilter) -> Int {
        if filter == .learnPaths { return learningPaths.count }
        if filter == .localFolders { return localFiles.count }
        return items.filter { matchesFilter($0, filter: filter) }.count
    }

    private func matchesFilter(_ item: DocItem, filter: SidebarFilter) -> Bool {
        switch filter {
        case .all:
            return true
        case .learnPaths, .localFolders:
            return false
        case .favorites:
            return item.isFavorite
        case .kind(let k):
            return item.kind == k
        case .offlineSaved:
            return item.hasOfflineArchive
        case .category(let c):
            return item.category == c
        case .tag(let t):
            return item.tags.contains { $0.caseInsensitiveCompare(t) == .orderedSame }
        }
    }

    // MARK: - CRUD (Docs)

    func item(for id: UUID?) -> DocItem? {
        guard let id else { return nil }
        return items.first { $0.id == id }
    }

    func learningPath(for id: UUID?) -> LearningPath? {
        guard let id else { return nil }
        return learningPaths.first { $0.id == id }
    }

    func add(_ item: DocItem, openImmediately: Bool = true) {
        var newItem = item
        newItem.createdAt = Date()
        newItem.updatedAt = Date()
        items.insert(newItem, at: 0)
        save()
        if openImmediately {
            openInTab(newItem, forceNewTab: true)
        }
        showToast("Added \"\(newItem.title)\"")
    }

    func update(_ item: DocItem) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        var updated = item
        updated.updatedAt = Date()
        items[idx] = updated
        for i in openTabs.indices where openTabs[i].itemID == updated.id {
            openTabs[i].title = updated.title
            openTabs[i].urlString = updated.urlString
        }
        save()
    }

    func delete(_ item: DocItem) {
        items.removeAll { $0.id == item.id }
        deleteOfflineArchive(for: item.id, updateModel: false)
        openTabs.removeAll { $0.itemID == item.id }
        if let activeID = activeTabID, !openTabs.contains(where: { $0.id == activeID }) {
            activeTabID = openTabs.last?.id
        }
        save()
        showToast("Deleted \"\(item.title)\"")
    }

    func toggleFavorite(_ item: DocItem) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[idx].isFavorite.toggle()
        save()
    }

    // MARK: - CRUD (Learning Paths)

    func addLearningPath(_ path: LearningPath) {
        learningPaths.insert(path, at: 0)
        saveLearningPaths()
        openLearningPathInTab(path)
        showToast("Created course \"\(path.title)\"")
    }

    func addLesson(_ lesson: Lesson, toPathID pathID: UUID) {
        guard let idx = learningPaths.firstIndex(where: { $0.id == pathID }) else { return }
        var copy = lesson
        copy.order = (learningPaths[idx].lessons.map(\.order).max() ?? 0) + 1
        learningPaths[idx].lessons.append(copy)
        learningPaths[idx].updatedAt = Date()
        saveLearningPaths()
        showToast("Added Step \(copy.order): \"\(copy.title)\"")
    }

    func updateLesson(_ lesson: Lesson, inPathID pathID: UUID) {
        guard let pIdx = learningPaths.firstIndex(where: { $0.id == pathID }),
              let lIdx = learningPaths[pIdx].lessons.firstIndex(where: { $0.id == lesson.id }) else { return }
        learningPaths[pIdx].lessons[lIdx] = lesson
        learningPaths[pIdx].updatedAt = Date()
        saveLearningPaths()
        showToast("Saved Step \(lesson.order)")
    }

    func deleteLesson(lessonID: UUID, inPathID pathID: UUID) {
        guard let pIdx = learningPaths.firstIndex(where: { $0.id == pathID }) else { return }
        learningPaths[pIdx].lessons.removeAll { $0.id == lessonID }
        for i in learningPaths[pIdx].lessons.indices {
            learningPaths[pIdx].lessons[i].order = i + 1
        }
        learningPaths[pIdx].updatedAt = Date()
        saveLearningPaths()
        showToast("Deleted lesson step")
    }

    func moveLesson(lessonID: UUID, inPathID pathID: UUID, offset: Int) {
        guard let pIdx = learningPaths.firstIndex(where: { $0.id == pathID }) else { return }
        var sorted = learningPaths[pIdx].lessons.sorted { $0.order < $1.order }
        guard let curIdx = sorted.firstIndex(where: { $0.id == lessonID }) else { return }
        let targetIdx = curIdx + offset
        guard targetIdx >= 0 && targetIdx < sorted.count else { return }
        sorted.swapAt(curIdx, targetIdx)
        for i in sorted.indices { sorted[i].order = i + 1 }
        learningPaths[pIdx].lessons = sorted
        learningPaths[pIdx].updatedAt = Date()
        saveLearningPaths()
    }

    func exportSingleCourse(_ path: LearningPath, asMarkdown: Bool) {
        let panel = NSSavePanel()
        let safeName = path.title.replacingOccurrences(of: "/", with: "-")
        panel.title = asMarkdown ? "Export Course as Markdown" : "Export Course as JSON"
        panel.nameFieldStringValue = asMarkdown ? "\(safeName).md" : "\(safeName).json"
        panel.allowedContentTypes = asMarkdown ? [.plainText] : [.json]
        panel.canCreateDirectories = true

        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            if asMarkdown {
                var md = "# \(path.title)\n\n"
                if !path.subtitle.isEmpty { md += "> \(path.subtitle)\n\n" }
                md += "**Category:** \(path.category) | **Level:** \(path.level)\n\n---\n\n"
                for lesson in path.lessons.sorted(by: { $0.order < $1.order }) {
                    md += "## Step \(lesson.order): \(lesson.title)\n\n"
                    if !lesson.summary.isEmpty { md += "_\(lesson.summary)_\n\n" }
                    md += "\(lesson.contentMarkdown)\n\n"
                    if !lesson.codeExample.isEmpty {
                        md += "```\(lesson.language)\n\(lesson.codeExample)\n```\n\n"
                    }
                    if !lesson.exercisePrompt.isEmpty {
                        md += "**Practice Exercise:** \(lesson.exercisePrompt)\n\n"
                    }
                    if !lesson.referenceURLs.isEmpty {
                        md += "**References:**\n" + lesson.referenceURLs.map { "- \($0)" }.joined(separator: "\n") + "\n\n"
                    }
                }
                try md.write(to: url, atomically: true, encoding: .utf8)
            } else {
                let data = try encoder.encode(path)
                try data.write(to: url, options: .atomic)
            }
            showToast("Exported \"\(path.title)\"")
        } catch {
            showToast("Export failed: \(error.localizedDescription)")
        }
    }

    func openPlaygroundTab() {
        if let existing = openTabs.first(where: { $0.tabKind == .playground }) {
            activeTabID = existing.id
            return
        }
        let tab = WorkspaceTab.playgroundTab()
        openTabs.append(tab)
        activeTabID = tab.id
    }

    func toggleLessonCompleted(pathID: UUID, lessonID: UUID) {
        guard let pIdx = learningPaths.firstIndex(where: { $0.id == pathID }),
              let lIdx = learningPaths[pIdx].lessons.firstIndex(where: { $0.id == lessonID }) else { return }
        learningPaths[pIdx].lessons[lIdx].isCompleted.toggle()
        if learningPaths[pIdx].lessons[lIdx].isCompleted {
            learningPaths[pIdx].lessons[lIdx].needsReview = false
        }
        learningPaths[pIdx].updatedAt = Date()
        saveLearningPaths()
    }

    func toggleLessonNeedsReview(pathID: UUID, lessonID: UUID) {
        guard let pIdx = learningPaths.firstIndex(where: { $0.id == pathID }),
              let lIdx = learningPaths[pIdx].lessons.firstIndex(where: { $0.id == lessonID }) else { return }
        learningPaths[pIdx].lessons[lIdx].needsReview.toggle()
        learningPaths[pIdx].updatedAt = Date()
        saveLearningPaths()
        let flagged = learningPaths[pIdx].lessons[lIdx].needsReview
        showToast(flagged ? "Flagged for Review (visible to AI via MCP)" : "Removed Review flag")
    }

    func updateLessonPersonalNotes(pathID: UUID, lessonID: UUID, notes: String) {
        guard let pIdx = learningPaths.firstIndex(where: { $0.id == pathID }),
              let lIdx = learningPaths[pIdx].lessons.firstIndex(where: { $0.id == lessonID }) else { return }
        learningPaths[pIdx].lessons[lIdx].personalNotes = notes
        learningPaths[pIdx].updatedAt = Date()
        saveLearningPaths()
    }

    var allNeedsReviewEntries: [(path: LearningPath, lesson: Lesson)] {
        var out: [(LearningPath, Lesson)] = []
        for path in learningPaths {
            for lesson in path.lessons where lesson.needsReview {
                out.append((path, lesson))
            }
        }
        return out
    }

    var allCombinedTags: [String] {
        var set = Set(items.flatMap { $0.tags.map { $0.lowercased() } })
        for path in learningPaths {
            set.formUnion(path.tags.map { $0.lowercased() })
            for lesson in path.lessons {
                set.formUnion(lesson.tags.map { $0.lowercased() })
            }
        }
        return set.sorted()
    }

    func openDashboardTab() {
        if let existing = openTabs.first(where: { $0.tabKind == .dashboard }) {
            activeTabID = existing.id
            return
        }
        let tab = WorkspaceTab.dashboardTab()
        openTabs.insert(tab, at: 0)
        activeTabID = tab.id
    }

    func openLearningPathInTab(_ path: LearningPath, lessonID: UUID? = nil) {
        if let lessonID {
            requestedLessonIDByPath[path.id] = lessonID
        }
        if let idx = learningPaths.firstIndex(where: { $0.id == path.id }) {
            learningPaths[idx].lastOpenedAt = Date()
            saveLearningPaths()
        }
        if let existing = openTabs.first(where: { $0.learningPathID == path.id }) {
            activeTabID = existing.id
            return
        }
        let tab = WorkspaceTab(learningPath: path)
        openTabs.append(tab)
        activeTabID = tab.id
    }

    func deleteLearningPath(_ path: LearningPath) {
        learningPaths.removeAll { $0.id == path.id }
        openTabs.removeAll { $0.learningPathID == path.id }
        if let activeID = activeTabID, !openTabs.contains(where: { $0.id == activeID }) {
            activeTabID = openTabs.last?.id
        }
        saveLearningPaths()
        showToast("Deleted course \"\(path.title)\"")
    }

    // MARK: - Multi-Tab Management

    var activeTab: WorkspaceTab? {
        guard let activeTabID else { return nil }
        return openTabs.first { $0.id == activeTabID }
    }

    func openInTab(_ item: DocItem, forceNewTab: Bool = false) {
        if !forceNewTab, let existing = openTabs.first(where: { $0.itemID == item.id }) {
            activeTabID = existing.id
            return
        }
        let tab = WorkspaceTab(item: item)
        openTabs.append(tab)
        activeTabID = tab.id
    }

    func openLocalFileInTab(_ file: LocalDocFile) {
        if let existing = openTabs.first(where: { $0.localFilePath == file.filePath }) {
            activeTabID = existing.id
            return
        }
        let tab = WorkspaceTab(localFile: file)
        openTabs.append(tab)
        activeTabID = tab.id
    }

    func openURLInNewTab(title: String, urlString: String) {
        let tab = WorkspaceTab(title: title, urlString: urlString)
        openTabs.append(tab)
        activeTabID = tab.id
    }

    func closeTab(_ tabID: UUID) {
        guard let idx = openTabs.firstIndex(where: { $0.id == tabID }) else { return }
        openTabs.remove(at: idx)
        if activeTabID == tabID {
            if idx < openTabs.count {
                activeTabID = openTabs[idx].id
            } else {
                activeTabID = openTabs.last?.id
            }
        }
    }

    func updateTabTitle(_ tabID: UUID, title: String) {
        guard let idx = openTabs.firstIndex(where: { $0.id == tabID }) else { return }
        if openTabs[idx].itemID == nil && openTabs[idx].learningPathID == nil {
            openTabs[idx].title = title
        }
    }

    // MARK: - Offline WebArchive & Cache Manager

    func offlineArchiveURL(for itemID: UUID) -> URL {
        offlineArchivesDir.appendingPathComponent("\(itemID.uuidString).webarchive")
    }

    func saveOfflineArchive(_ data: Data, for itemID: UUID) {
        let target = offlineArchiveURL(for: itemID)
        do {
            try data.write(to: target, options: .atomic)
            if let idx = items.firstIndex(where: { $0.id == itemID }) {
                items[idx].hasOfflineArchive = true
                items[idx].updatedAt = Date()
                save()
            }
            showToast("Saved offline copy (.webarchive)")
        } catch {
            showToast("Failed to save offline: \(error.localizedDescription)")
        }
    }

    func deleteOfflineArchive(for itemID: UUID, updateModel: Bool = true) {
        let target = offlineArchiveURL(for: itemID)
        try? fileManager.removeItem(at: target)
        if updateModel, let idx = items.firstIndex(where: { $0.id == itemID }) {
            items[idx].hasOfflineArchive = false
            save()
            showToast("Removed offline copy")
        }
    }

    func offlineArchiveData(for itemID: UUID) -> Data? {
        let target = offlineArchiveURL(for: itemID)
        return try? Data(contentsOf: target)
    }

    func offlineCacheBytes() -> Int64 {
        guard let files = try? fileManager.contentsOfDirectory(at: offlineArchivesDir, includingPropertiesForKeys: [.fileSizeKey]) else {
            return 0
        }
        return files.reduce(0) { sum, url in
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            return sum + Int64(size)
        }
    }

    func offlineCacheSizeFormatted() -> String {
        let bytes = offlineCacheBytes()
        if bytes == 0 { return "0 KB" }
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }

    func clearAllLibraryData() {
        items.removeAll()
        learningPaths.removeAll()
        openTabs.removeAll()
        activeTabID = nil
        save()
        saveLearningPaths()
        clearAllCache()
        showToast("Cleared all docs, courses, and cache")
    }

    func clearAllCache() {
        // 1. Delete all .webarchive files
        if let files = try? fileManager.contentsOfDirectory(at: offlineArchivesDir, includingPropertiesForKeys: nil) {
            for file in files {
                try? fileManager.removeItem(at: file)
            }
        }
        for idx in items.indices {
            items[idx].hasOfflineArchive = false
        }
        save()

        // 2. Clear WKWebView website data (disk cache, memory cache, cookies, local storage)
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        WKWebsiteDataStore.default().removeData(ofTypes: types, modifiedSince: .distantPast) {
            Task { @MainActor in
                self.showToast("Cleared WebView cache & offline archives!")
            }
        }
    }

    // MARK: - Docset Catalog (Install / Uninstall) & Online Search

    func isPackInstalled(_ pack: DocsetPack) -> Bool {
        let existingTitles = Set(items.map { $0.title.lowercased() })
        return pack.items.allSatisfy { existingTitles.contains($0.title.lowercased()) }
    }

    func installedCount(in pack: DocsetPack) -> Int {
        let existingTitles = Set(items.map { $0.title.lowercased() })
        return pack.items.filter { existingTitles.contains($0.title.lowercased()) }.count
    }

    func installPack(_ pack: DocsetPack) {
        let existingTitles = Set(items.map { $0.title.lowercased() })
        var added = 0
        for item in pack.items.reversed() where !existingTitles.contains(item.title.lowercased()) {
            var copy = item
            copy.id = UUID()
            copy.createdAt = Date()
            copy.updatedAt = Date()
            items.insert(copy, at: 0)
            added += 1
        }
        save()
        if added > 0 {
            showToast("Installed \(pack.name) (+\(added) docs)")
            if let first = items.first {
                openInTab(first)
            }
        } else {
            showToast("\(pack.name) is already installed")
        }
    }

    func uninstallPack(_ pack: DocsetPack) {
        let packTitles = Set(pack.items.map { $0.title.lowercased() })
        let toRemove = items.filter { packTitles.contains($0.title.lowercased()) }
        for item in toRemove {
            deleteOfflineArchive(for: item.id, updateModel: false)
            openTabs.removeAll { $0.itemID == item.id }
        }
        items.removeAll { packTitles.contains($0.title.lowercased()) }
        if let activeID = activeTabID, !openTabs.contains(where: { $0.id == activeID }) {
            activeTabID = openTabs.last?.id
        }
        save()
        showToast("Removed \(pack.name) (-\(toRemove.count) docs)")
    }

    func openOnlineSearch(query: String, engine: DocsetCatalog.OnlineSearchEngine) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trimmed
        let urlString = engine.buildURL(encoded)
        openURLInNewTab(title: "\(trimmed) — \(engine.name)", urlString: urlString)
    }

    // MARK: - JSON Export / Import

    func exportLibraryJSON() {
        let panel = NSSavePanel()
        panel.title = "Export AegisDocs Library & Courses"
        panel.nameFieldStringValue = "aegisdocs-backup.json"
        panel.allowedContentTypes = [.json]
        panel.canCreateDirectories = true

        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            let bundle = AegisDocsExportBundle(items: items, learningPaths: learningPaths)
            let data = try encoder.encode(bundle)
            try data.write(to: url, options: .atomic)
            showToast("Exported \(items.count) docs & \(learningPaths.count) courses")
        } catch {
            showToast("Export failed: \(error.localizedDescription)")
        }
    }

    func importLibraryJSON() {
        let panel = NSOpenPanel()
        panel.title = "Import AegisDocs Backup JSON"
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false

        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            let data = try Data(contentsOf: url)
            var addedDocs = 0
            var addedPaths = 0

            if let bundle = try? decoder.decode(AegisDocsExportBundle.self, from: data) {
                let existingIDs = Set(items.map(\.id))
                for item in bundle.items where !existingIDs.contains(item.id) {
                    items.insert(item, at: 0)
                    addedDocs += 1
                }
                if let importedPaths = bundle.learningPaths {
                    let existingPathIDs = Set(learningPaths.map(\.id))
                    for path in importedPaths where !existingPathIDs.contains(path.id) {
                        learningPaths.insert(path, at: 0)
                        addedPaths += 1
                    }
                    saveLearningPaths()
                }
            } else if let singleCourse = try? decoder.decode(LearningPath.self, from: data) {
                var copy = singleCourse
                if learningPaths.contains(where: { $0.id == copy.id }) {
                    copy.id = UUID()
                }
                learningPaths.insert(copy, at: 0)
                saveLearningPaths()
                openLearningPathInTab(copy)
                addedPaths = 1
            } else {
                let importedItems = try decoder.decode([DocItem].self, from: data)
                let existingIDs = Set(items.map(\.id))
                for item in importedItems where !existingIDs.contains(item.id) {
                    items.insert(item, at: 0)
                    addedDocs += 1
                }
            }
            save()
            showToast("Imported \(addedDocs) docs & \(addedPaths) courses")
        } catch {
            showToast("Import failed: \(error.localizedDescription)")
        }
    }

    // MARK: - Clipboard & Toast

    func copyToClipboard(_ text: String, label: String = "Copied to clipboard") {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        showToast(label)
    }

    func showToast(_ message: String) {
        toastMessage = message
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.6))
            if self.toastMessage == message {
                self.toastMessage = nil
            }
        }
    }
}
