import os
import AppKit
import Foundation
import Observation
import UniformTypeIdentifiers
import WebKit

@Observable
@MainActor
final class DocStore {
    var items: [DocItem] = []
    /// True when library.json exists but could not be read; saving is blocked to avoid wiping it.
    var libraryLoadFailed: Bool = false
    var learningPaths: [LearningPath] = []
    var localFolders: [LocalDocFolder] = []
    var localFiles: [LocalDocFile] = []
    var knowledgeLinks: [KnowledgeLink] = []
    var mcpFindings: [MCPFindingRecord] = []
    var blueprints: [ProjectBlueprint] = []
    var tasks: [AegisTask] = []
    var meetings: [AegisMeeting] = []
    var canvasBoards: [SpatialCanvasBoard] = [SpatialCanvasBoard()]
    var activeCanvasID: UUID?
    var customFolders: [String] = []
    var versionHistory: [UUID: [DocVersionSnapshot]] = [:]
    var graphClusteringMode: GraphClusteringMode = .autoCluster
    var graphIncludeSharedTags: Bool = true
    var focusedGraphNodeID: String?
    var graphRevision: Int = 0
    @ObservationIgnored private var librarySaveGeneration = 0
    @ObservationIgnored private var librarySavesInFlight = 0
    var selectedFilter: SidebarFilter = .all
    var searchQuery: String = ""

    // Multi-tab workspace + Side-by-Side Split View
    var openTabs: [WorkspaceTab] = []
    var activeTabID: UUID?
    var secondaryTab: WorkspaceTab? = nil
    var requestedLessonIDByPath: [UUID: UUID] = [:]

    // UI transient state
    var isShowingQuickSearch: Bool = false
    var isShowingDocsetCatalog: Bool = false
    var isShowingMCPSetup: Bool = false
    var isShowingThemeSettings: Bool = false
    var isShowingHelp: Bool = false
    var isPresentingNewCourseSheet: Bool = false
    var editingItem: DocItem?
    var isPresentingNewItemSheet: Bool = false
    var newItemPresetKind: DocItemKind = .note
    var newItemPresetURL: String?
    var newItemPresetTitle: String?
    var toastMessage: String?

    // Live MCP status, Updater, Theme & iCloud Sync
    var mcpManager = MCPClientManager()
    var updater = AppUpdaterService()
    var isICloudSyncEnabled: Bool = false
    var themeMode: AppThemeMode = .system

    private let fileManager = FileManager.default
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private var lastLibraryModDate: Date?
    private var lastPathsModDate: Date?
    private var lastFoldersModDate: Date?
    private var lastGraphModDate: Date?
    private var lastBlueprintsModDate: Date?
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

    var customSyncFolderPath: String? = nil

    var detectedGoogleDriveAegisDir: URL? {
        let cloudStorage = fileManager.homeDirectoryForCurrentUser.appendingPathComponent("Library/CloudStorage", isDirectory: true)
        guard let entries = try? fileManager.contentsOfDirectory(at: cloudStorage, includingPropertiesForKeys: nil) else { return nil }
        if let gdrive = entries.first(where: { $0.lastPathComponent.hasPrefix("GoogleDrive-") }) {
            let myDrive = gdrive.appendingPathComponent("My Drive", isDirectory: true)
            if fileManager.fileExists(atPath: myDrive.path) {
                return myDrive.appendingPathComponent("AegisDocs", isDirectory: true)
            }
            return gdrive.appendingPathComponent("AegisDocs", isDirectory: true)
        }
        return nil
    }

    var activeSyncBackendName: String {
        if let custom = customSyncFolderPath, !custom.isEmpty {
            if custom.contains("GoogleDrive") { return "Google Drive" }
            if custom.contains("Dropbox") { return "Dropbox" }
            if custom.contains("OneDrive") { return "OneDrive" }
            return "Custom Cloud Folder"
        }
        return (isICloudSyncEnabled && isICloudDriveAvailable) ? "iCloud Drive" : "Local Mac Only"
    }

    var appSupportDir: URL {
        // Explicit override for demos, screenshots and tests (same variable as the MCP server).
        if let override = ProcessInfo.processInfo.environment["AEGISDOCS_DATA_DIR"], !override.isEmpty {
            let dir = URL(fileURLWithPath: override, isDirectory: true)
            if !fileManager.fileExists(atPath: dir.path) {
                try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
            }
            return dir
        }
        if let custom = customSyncFolderPath, !custom.isEmpty {
            let dir = URL(fileURLWithPath: custom, isDirectory: true)
            if !fileManager.fileExists(atPath: dir.path) {
                try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
            }
            return dir
        }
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

    var knowledgeGraphFileURL: URL {
        appSupportDir.appendingPathComponent("knowledge_graph.json")
    }

    var blueprintsFileURL: URL {
        appSupportDir.appendingPathComponent("blueprints.json")
    }

    var canvasBoardFileURL: URL {
        appSupportDir.appendingPathComponent("canvas_board.json")
    }

    var canvasBoardsFileURL: URL {
        appSupportDir.appendingPathComponent("canvas_boards.json")
    }

    var customFoldersFileURL: URL {
        appSupportDir.appendingPathComponent("custom_folders.json")
    }

    var versionHistoryFileURL: URL {
        appSupportDir.appendingPathComponent("version_history.json")
    }

    var plannerFileURL: URL {
        appSupportDir.appendingPathComponent("planner.json")
    }

    var offlineArchivesDir: URL {
        let dir = appSupportDir.appendingPathComponent("offline_archives", isDirectory: true)
        if !fileManager.fileExists(atPath: dir.path) {
            try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    var attachmentsDir: URL {
        let dir = appSupportDir.appendingPathComponent("attachments", isDirectory: true)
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

        // Make sure background library writes finish before the app exits.
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: nil) { _ in
            DocStore.librarySaveQueue.sync {}
        }

        loadStorageConfig()
        loadThemePreference()
        load()
        loadLearningPaths()
        loadLocalFolders()
        loadKnowledgeGraph()
        loadBlueprints()
        loadCanvasBoard()
        loadCustomFolders()
        loadVersionHistory()
        loadPlanner()
        if CommandLine.arguments.contains("--seed-demo") {
            loadDemoWorkspace()
        }
        mcpManager.refreshStatuses()
        startLiveFileWatcher()
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(3))
            await self?.updater.checkForUpdates(silent: true)
        }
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
        guard librarySavesInFlight == 0 else { return }
        if let mod = fileModDate(libraryFileURL),
           lastLibraryModDate == nil || mod > lastLibraryModDate! {
            lastLibraryModDate = mod
            if let data = try? Data(contentsOf: libraryFileURL),
               let decoded = try? decoder.decode([DocItem].self, from: data) {
                libraryLoadFailed = false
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

        if let mod = fileModDate(knowledgeGraphFileURL),
           lastGraphModDate == nil || mod > lastGraphModDate! {
            let prevLinkCount = knowledgeLinks.count
            let prevFindingCount = mcpFindings.count
            lastGraphModDate = mod
            if let data = try? Data(contentsOf: knowledgeGraphFileURL),
               let decoded = try? decoder.decode(KnowledgeGraphStoreData.self, from: data) {
                knowledgeLinks = decoded.links
                mcpFindings = decoded.findings
                graphRevision += 1
                if decoded.findings.count > prevFindingCount, let newest = decoded.findings.first {
                    showToast("MCP Finding from \(newest.sourceMCP): \"\(newest.title)\"")
                } else if decoded.links.count > prevLinkCount {
                    showToast("Knowledge Graph updated via MCP (+\(decoded.links.count - prevLinkCount) links)")
                }
            }
        }

        if let mod = fileModDate(blueprintsFileURL),
           lastBlueprintsModDate == nil || mod > lastBlueprintsModDate! {
            let prevCount = blueprints.count
            lastBlueprintsModDate = mod
            if let data = try? Data(contentsOf: blueprintsFileURL),
               let decoded = try? decoder.decode([ProjectBlueprint].self, from: data) {
                blueprints = decoded
                if decoded.count > prevCount, let newest = decoded.first {
                    showToast("New Blueprint synced from MCP: \"\(newest.title)\"")
                }
            }
        }
    }

    // MARK: - iCloud Drive Sync

    /// Reads a JSON file in a sync folder before merging. `.missing` is safe (nothing there yet);
    /// `.unreadable` means the file (or its iCloud placeholder) exists but can't be decoded right now,
    /// so the caller must NOT save over it.
    private enum RemoteRead<T> { case missing, loaded(T), unreadable }

    private func readRemote<T: Decodable>(_ type: T.Type, at url: URL) -> RemoteRead<T> {
        let placeholder = url.deletingLastPathComponent()
            .appendingPathComponent(".\(url.lastPathComponent).icloud")
        let exists = fileManager.fileExists(atPath: url.path)
        let hasPlaceholder = fileManager.fileExists(atPath: placeholder.path)
        guard exists || hasPlaceholder else { return .missing }
        if let data = try? Data(contentsOf: url), let value = try? decoder.decode(T.self, from: data) {
            return .loaded(value)
        }
        try? fileManager.startDownloadingUbiquitousItem(at: url)
        return .unreadable
    }

    private struct StorageConfig: Codable {
        var useICloudDrive: Bool
        var customSyncFolderPath: String?
    }

    private func loadStorageConfig() {
        guard let data = try? Data(contentsOf: storageConfigFileURL),
              let cfg = try? decoder.decode(StorageConfig.self, from: data) else {
            isICloudSyncEnabled = false
            customSyncFolderPath = nil
            return
        }
        isICloudSyncEnabled = cfg.useICloudDrive && isICloudDriveAvailable
        if let custom = cfg.customSyncFolderPath, !custom.isEmpty {
            customSyncFolderPath = custom
        }
    }

    private func saveStorageConfig() {
        let cfg = StorageConfig(useICloudDrive: isICloudSyncEnabled, customSyncFolderPath: customSyncFolderPath)
        if let data = try? encoder.encode(cfg) {
            try? data.write(to: storageConfigFileURL, options: .atomic)
        }
    }

    func setCustomSyncFolder(_ url: URL?) {
        guard let url else {
            customSyncFolderPath = nil
            saveStorageConfig()
            load()
            loadLearningPaths()
            loadLocalFolders()
            loadKnowledgeGraph()
            loadBlueprints()
            loadCanvasBoard()
            loadCustomFolders()
            loadVersionHistory()
            graphRevision += 1
            showToast("Switched sync back to \(activeSyncBackendName)")
            return
        }

        let targetDir = url.lastPathComponent == "AegisDocs" ? url : url.appendingPathComponent("AegisDocs", isDirectory: true)
        try? fileManager.createDirectory(at: targetDir, withIntermediateDirectories: true)

        // Merge any existing library.json from target cloud folder so Mac #2 pulls existing docs safely!
        let remoteLib = targetDir.appendingPathComponent("library.json")
        switch readRemote([DocItem].self, at: remoteLib) {
        case .unreadable:
            showToast("The library in that folder isn't downloaded or readable yet. Try again in a moment — nothing was changed.")
            return
        case .missing: break
        case .loaded(let remoteItems):
            let localIDs = Set(items.map(\.id))
            for r in remoteItems where !localIDs.contains(r.id) {
                items.append(r)
            }
        }

        customSyncFolderPath = targetDir.path
        isICloudSyncEnabled = false
        saveStorageConfig()
        save()
        saveLearningPaths()
        saveLocalFolders()
        saveKnowledgeGraph()
        saveBlueprints()
        saveCanvasBoard()
        saveCustomFolders()
        saveVersionHistory()
        graphRevision += 1
        showToast("Synced to \(activeSyncBackendName) (\(targetDir.lastPathComponent))")
    }

    func chooseCustomCloudSyncFolder() {
        let panel = NSOpenPanel()
        panel.title = "Choose Cloud Sync Folder (Google Drive, Dropbox, OneDrive, or Git Repo)"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        setCustomSyncFolder(url)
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
            let cloudPathsURL = targetDir.appendingPathComponent("learning_paths.json")
            let cloudLib = readRemote([DocItem].self, at: cloudLibURL)
            let cloudPathsRead = readRemote([LearningPath].self, at: cloudPathsURL)
            if case .unreadable = cloudLib {
                showToast("iCloud is still downloading your library. Try again in a moment — nothing was changed.")
                return
            }
            if case .unreadable = cloudPathsRead {
                showToast("iCloud is still downloading your learning paths. Try again in a moment — nothing was changed.")
                return
            }
            if case .loaded(let cloudItems) = cloudLib {
                let localIDs = Set(items.map(\.id))
                for cItem in cloudItems where !localIDs.contains(cItem.id) {
                    items.append(cItem)
                }
            }

            // Merge existing iCloud learning paths + local paths
            if case .loaded(let cloudPaths) = cloudPathsRead {
                let localIDs = Set(learningPaths.map(\.id))
                for cPath in cloudPaths where !localIDs.contains(cPath.id) {
                    learningPaths.append(cPath)
                }
            }

            // Copy local offline archives & image attachments to iCloud if not already present
            for subdir in ["offline_archives", "attachments"] {
                let localSub = localAppSupportDir.appendingPathComponent(subdir, isDirectory: true)
                let cloudSub = targetDir.appendingPathComponent(subdir, isDirectory: true)
                try? fileManager.createDirectory(at: cloudSub, withIntermediateDirectories: true)
                if let files = try? fileManager.contentsOfDirectory(at: localSub, includingPropertiesForKeys: nil) {
                    for f in files {
                        let dest = cloudSub.appendingPathComponent(f.lastPathComponent)
                        if !fileManager.fileExists(atPath: dest.path) {
                            try? fileManager.copyItem(at: f, to: dest)
                        }
                    }
                }
            }

            isICloudSyncEnabled = true
            saveStorageConfig()
            save()
            saveLearningPaths()
            saveLocalFolders()
            saveKnowledgeGraph()
            saveBlueprints()
            saveCanvasBoard()
            saveCustomFolders()
            saveVersionHistory()
            showToast("iCloud Drive Sync enabled! All notes, graph, blueprints & images synced.")
        } else {
            isICloudSyncEnabled = false
            saveStorageConfig()
            save()
            saveLearningPaths()
            saveLocalFolders()
            saveKnowledgeGraph()
            saveBlueprints()
            saveCanvasBoard()
            saveCustomFolders()
            saveVersionHistory()
            showToast("iCloud Drive Sync disabled (using local storage)")
        }
    }

    func setThemeMode(_ mode: AppThemeMode) {
        themeMode = mode
        UserDefaults.standard.set(mode.rawValue, forKey: "AegisDocs.themeMode")
        applyAppAppearance(mode)
    }

    func applyCurrentTheme() {
        applyAppAppearance(themeMode)
    }

    private func loadThemePreference() {
        if let raw = UserDefaults.standard.string(forKey: "AegisDocs.themeMode"),
           let saved = AppThemeMode(rawValue: raw) {
            themeMode = saved
        } else {
            themeMode = .system
        }
        applyAppAppearance(themeMode)
    }

    private func applyAppAppearance(_ mode: AppThemeMode) {
        let target: NSAppearance?
        switch mode {
        case .system:
            target = nil
        case .light:
            target = NSAppearance(named: .aqua)
        case .dark:
            target = NSAppearance(named: .darkAqua)
        }
        if let app = NSApp {
            app.appearance = target
            for window in app.windows {
                window.appearance = target
            }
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
            libraryLoadFailed = false
        } else if fileManager.fileExists(atPath: libraryFileURL.path) {
            // The file exists but could not be read or decoded (permissions, iCloud not downloaded, corruption).
            // Never overwrite it with an empty library: keep a backup and block saving until it loads.
            items = []
            libraryLoadFailed = true
            let backup = libraryFileURL.deletingLastPathComponent()
                .appendingPathComponent("library.unreadable-\(Int(Date().timeIntervalSince1970)).json")
            try? fileManager.copyItem(at: libraryFileURL, to: backup)
            showToast("Could not read your library file. Saving is paused so nothing is overwritten.")
        } else {
            items = []
            save()
        }
    }

    func save() {
        guard !libraryLoadFailed else {
            showToast("Library was not loaded correctly; changes are not saved to protect your data.")
            return
        }
        // Encoding + writing the whole library is slow for large vaults, so it runs
        // off the main thread on a serial queue. Only the latest snapshot is written.
        let snapshot = items
        let url = libraryFileURL
        let enc = encoder
        librarySaveGeneration += 1
        let generation = librarySaveGeneration
        librarySavesInFlight += 1
        DocStore.latestQueuedGeneration.withLock { $0 = generation }
        DocStore.librarySaveQueue.async { [weak self] in
            var failure: String?
            if DocStore.latestQueuedGeneration.withLock({ $0 }) == generation {
                do {
                    let data = try enc.encode(snapshot)
                    try data.write(to: url, options: .atomic)
                } catch {
                    failure = error.localizedDescription
                }
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.librarySavesInFlight -= 1
                self.lastLibraryModDate = self.fileModDate(url)
                if let failure { self.showToast("Failed to save library: \(failure)") }
            }
        }
        KnowledgeOS.shared.scheduleVaultExport()
    }

    /// Blocks until queued library writes are on disk (used at quit).
    func flushPendingSaves() {
        DocStore.librarySaveQueue.sync {}
    }

    private static let librarySaveQueue = DispatchQueue(label: "aegisdocs.library-save", qos: .userInitiated)
    private static let latestQueuedGeneration = OSAllocatedUnfairLock(initialState: 0)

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

    func update(_ item: DocItem, recordSnapshot: Bool = true) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        let previous = items[idx]
        if recordSnapshot {
            recordSnapshotIfMeaningful(previous: previous, updated: item, source: "Edit")
        }
        var updated = item
        updated.updatedAt = Date()
        items[idx] = updated
        for i in openTabs.indices where openTabs[i].itemID == updated.id {
            openTabs[i].title = updated.title
            openTabs[i].urlString = updated.urlString
        }
        save()
    }

    // MARK: - Auto Version History & Restore

    func loadVersionHistory() {
        if fileManager.fileExists(atPath: versionHistoryFileURL.path),
           let data = try? Data(contentsOf: versionHistoryFileURL),
           let decoded = try? decoder.decode([UUID: [DocVersionSnapshot]].self, from: data) {
            versionHistory = decoded
        } else {
            versionHistory = [:]
        }
    }

    func saveVersionHistory() {
        if let data = try? encoder.encode(versionHistory) {
            try? data.write(to: versionHistoryFileURL, options: .atomic)
        }
    }

    func snapshots(for docID: UUID) -> [DocVersionSnapshot] {
        versionHistory[docID] ?? []
    }

    func recordManualSnapshot(for item: DocItem, source: String = "Snapshot") {
        let snap = DocVersionSnapshot(
            docID: item.id,
            title: item.title,
            notesMarkdown: item.notesMarkdown,
            code: item.code,
            tags: item.tags,
            source: source
        )
        var list = versionHistory[item.id] ?? []
        list.insert(snap, at: 0)
        if list.count > 25 { list = Array(list.prefix(25)) }
        versionHistory[item.id] = list
        saveVersionHistory()
    }

    private func recordSnapshotIfMeaningful(previous: DocItem, updated: DocItem, source: String) {
        let prevBody = previous.notesMarkdown + "\n" + previous.code
        let newBody = updated.notesMarkdown + "\n" + updated.code
        guard prevBody != newBody || previous.title != updated.title else { return }
        guard !prevBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }

        let existing = versionHistory[previous.id] ?? []
        if let latest = existing.first {
            let elapsed = Date().timeIntervalSince(latest.savedAt)
            let charDelta = abs(newBody.count - (latest.notesMarkdown.count + latest.code.count))
            // Throttle auto-snapshots: save when >=45s passed or >=60 chars changed
            if elapsed < 45 && charDelta < 60 { return }
        }
        recordManualSnapshot(for: previous, source: source)
    }

    func restoreSnapshot(_ snapshot: DocVersionSnapshot) {
        guard let idx = items.firstIndex(where: { $0.id == snapshot.docID }) else { return }
        let current = items[idx]
        recordManualSnapshot(for: current, source: "Pre-Restore")
        var restored = current
        restored.title = snapshot.title
        restored.notesMarkdown = snapshot.notesMarkdown
        restored.code = snapshot.code
        restored.tags = snapshot.tags
        restored.updatedAt = Date()
        items[idx] = restored
        for i in openTabs.indices where openTabs[i].itemID == restored.id {
            openTabs[i].title = restored.title
        }
        save()
        graphRevision += 1
        showToast("Restored version from \(snapshot.savedAt.formatted(date: .abbreviated, time: .shortened))")
    }

    func deleteSnapshot(_ snapshot: DocVersionSnapshot) {
        guard var list = versionHistory[snapshot.docID] else { return }
        list.removeAll { $0.id == snapshot.id }
        versionHistory[snapshot.docID] = list
        saveVersionHistory()
    }

    // MARK: - Smart Developer Templates

    func createNoteFromTemplate(_ template: DocTemplate, folderName: String? = nil) {
        createInstantMarkdownNote(
            title: template.defaultTitle,
            initialMarkdown: template.markdownBody,
            tags: template.tags,
            folderName: folderName
        )
    }

    // MARK: - Daily Notes (⌘D — Obsidian Style)

    func openOrCreateDailyNote() {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let todayTitle = formatter.string(from: Date())

        if let existing = items.first(where: { $0.title == todayTitle }) {
            openInTab(existing)
            showToast("Opened Daily Note \(todayTitle)")
            return
        }

        let displayFormatter = DateFormatter()
        displayFormatter.dateStyle = .full
        let readableDate = displayFormatter.string(from: Date())

        let template = """
        > [!NOTE] \(readableDate)

        ## Today's Focus
        - [ ] Primary task 1
        - [ ] Primary task 2

        ## Scratchpad & Findings
        Write quick thoughts, debugging notes, or link specs using [[WikiLinks]].

        ## Done & Lessons Learned
        - 

        #daily
        """

        createFolder(named: "Daily Notes")
        createInstantMarkdownNote(
            title: todayTitle,
            initialMarkdown: template,
            tags: ["daily"],
            folderName: "Daily Notes"
        )
    }

    // MARK: - Side-by-Side Split View (2 Docs Open Together)

    func openInSplitView(_ item: DocItem) {
        secondaryTab = WorkspaceTab(item: item)
        showToast("Opened \"\(item.title)\" in Split View")
    }

    func openLocalFileInSplitView(_ file: LocalDocFile) {
        secondaryTab = WorkspaceTab(localFile: file)
        showToast("Opened \(URL(fileURLWithPath: file.filePath).lastPathComponent) in Split View")
    }

    func closeSplitView() {
        secondaryTab = nil
    }

    /// Returns the Markdown content of the currently active document for the Outline (TOC) inspector.
    var activeDocumentMarkdown: String? {
        guard let tab = activeTab else { return nil }
        if let itemID = tab.itemID, let doc = item(for: itemID) {
            return doc.notesMarkdown
        }
        if let pathID = tab.learningPathID, let path = learningPath(for: pathID) {
            return path.lessons.map { "## Step \($0.order): \($0.title)\n\($0.contentMarkdown)" }.joined(separator: "\n\n")
        }
        if let filePath = tab.localFilePath,
           let content = try? String(contentsOfFile: filePath, encoding: .utf8) {
            return content
        }
        return nil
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

    /// Deletes many docs with a single save (bulk selection in the Library).
    func deleteItems(ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        let count = items.filter { ids.contains($0.id) }.count
        items.removeAll { ids.contains($0.id) }
        for id in ids { deleteOfflineArchive(for: id, updateModel: false) }
        openTabs.removeAll { $0.itemID.map(ids.contains) ?? false }
        if let activeID = activeTabID, !openTabs.contains(where: { $0.id == activeID }) {
            activeTabID = openTabs.last?.id
        }
        save()
        showToast("Deleted \(count) doc\(count == 1 ? "" : "s")")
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

    func openGraphTab(focusNodeID: String? = nil) {
        if let focusNodeID {
            focusedGraphNodeID = focusNodeID
        }
        if let existing = openTabs.first(where: { $0.tabKind == .graph }) {
            activeTabID = existing.id
            return
        }
        let tab = WorkspaceTab.graphTab()
        openTabs.append(tab)
        activeTabID = tab.id
    }

    func openCanvasTab() {
        if let existing = openTabs.first(where: { $0.tabKind == .canvas }) {
            activeTabID = existing.id
            return
        }
        let tab = WorkspaceTab.canvasTab()
        openTabs.append(tab)
        activeTabID = tab.id
    }

    // MARK: - Project Blueprints Persistence & Operations

    func loadBlueprints() {
        if fileManager.fileExists(atPath: blueprintsFileURL.path),
           let data = try? Data(contentsOf: blueprintsFileURL),
           let decoded = try? decoder.decode([ProjectBlueprint].self, from: data) {
            blueprints = decoded
            lastBlueprintsModDate = fileModDate(blueprintsFileURL)
        } else {
            blueprints = []
        }
    }

    func saveBlueprints() {
        do {
            let data = try encoder.encode(blueprints)
            try data.write(to: blueprintsFileURL, options: .atomic)
            lastBlueprintsModDate = fileModDate(blueprintsFileURL)
        } catch {
            showToast("Failed to save blueprints: \(error.localizedDescription)")
        }
    }

    func blueprint(for id: UUID?) -> ProjectBlueprint? {
        guard let id else { return nil }
        return blueprints.first { $0.id == id }
    }

    func createBlueprint(title: String = "New Project Blueprint") {
        let bp = ProjectBlueprint(title: title)
        blueprints.insert(bp, at: 0)
        saveBlueprints()
        openBlueprintInTab(bp)
        showToast("Created Blueprint \"\(title)\"")
    }

    func openBlueprintInTab(_ bp: ProjectBlueprint) {
        if let existing = openTabs.first(where: { $0.blueprintID == bp.id }) {
            activeTabID = existing.id
            return
        }
        let tab = WorkspaceTab(blueprint: bp)
        openTabs.append(tab)
        activeTabID = tab.id
    }

    func updateBlueprint(_ bp: ProjectBlueprint) {
        guard let idx = blueprints.firstIndex(where: { $0.id == bp.id }) else { return }
        blueprints[idx] = bp
        for tIdx in openTabs.indices where openTabs[tIdx].blueprintID == bp.id {
            openTabs[tIdx].title = bp.title
        }
        saveBlueprints()
    }

    func deleteBlueprint(_ bp: ProjectBlueprint) {
        blueprints.removeAll { $0.id == bp.id }
        openTabs.removeAll { $0.blueprintID == bp.id }
        if let activeID = activeTabID, !openTabs.contains(where: { $0.id == activeID }) {
            activeTabID = openTabs.last?.id
        }
        saveBlueprints()
        showToast("Deleted Blueprint \"\(bp.title)\"")
    }

    func addNode(_ nodeID: String, toBlueprint blueprintID: UUID) {
        guard let idx = blueprints.firstIndex(where: { $0.id == blueprintID }) else { return }
        if !blueprints[idx].linkedNodeIDs.contains(nodeID) {
            blueprints[idx].linkedNodeIDs.append(nodeID)
            blueprints[idx].updatedAt = Date()
            saveBlueprints()
        }
    }

    func removeNode(_ nodeID: String, fromBlueprint blueprintID: UUID) {
        guard let idx = blueprints.firstIndex(where: { $0.id == blueprintID }) else { return }
        blueprints[idx].linkedNodeIDs.removeAll { $0 == nodeID }
        blueprints[idx].updatedAt = Date()
        saveBlueprints()
    }

    func addBlueprintTask(blueprintID: UUID, title: String) {
        guard let idx = blueprints.firstIndex(where: { $0.id == blueprintID }) else { return }
        blueprints[idx].tasks.append(BlueprintTask(title: title))
        blueprints[idx].updatedAt = Date()
        saveBlueprints()
    }

    func toggleBlueprintTask(blueprintID: UUID, taskID: UUID) {
        guard let idx = blueprints.firstIndex(where: { $0.id == blueprintID }),
              let tIdx = blueprints[idx].tasks.firstIndex(where: { $0.id == taskID }) else { return }
        blueprints[idx].tasks[tIdx].isDone.toggle()
        blueprints[idx].updatedAt = Date()
        saveBlueprints()
    }

    func deleteBlueprintTask(blueprintID: UUID, taskID: UUID) {
        guard let idx = blueprints.firstIndex(where: { $0.id == blueprintID }) else { return }
        blueprints[idx].tasks.removeAll { $0.id == taskID }
        blueprints[idx].updatedAt = Date()
        saveBlueprints()
    }

    func buildMarkdownContext(for bp: ProjectBlueprint) -> String {
        let snapshot = buildGraphSnapshot(includeSharedTags: false)
        var out = "# Blueprint: \(bp.title) [\(bp.status.rawValue)]\n"
        if !bp.goal.isEmpty { out += "\n## Goal\n\(bp.goal)\n" }
        if !bp.tasks.isEmpty {
            out += "\n## Build Checklist\n"
            for t in bp.tasks {
                out += "- [\(t.isDone ? "x" : " ")] \(t.title)\n"
            }
        }
        if !bp.notesMarkdown.isEmpty {
            out += "\n## Architecture Decisions\n\(bp.notesMarkdown)\n"
        }
        if !bp.linkedNodeIDs.isEmpty {
            out += "\n## Linked Support Docs\n"
            for id in bp.linkedNodeIDs {
                if let node = snapshot.nodesByID[id] {
                    out += "\n### \(node.title) (\(node.kind.displayName))\n\(String(node.searchableText.prefix(1600)))\n"
                }
            }
        }
        return out
    }

    // MARK: - Spatial Canvas Persistence & Operations (Multiple Canvases!)

    var canvasBoard: SpatialCanvasBoard {
        get {
            if let id = activeCanvasID, let found = canvasBoards.first(where: { $0.id == id }) {
                return found
            }
            return canvasBoards.first ?? SpatialCanvasBoard()
        }
        set {
            if let idx = canvasBoards.firstIndex(where: { $0.id == newValue.id }) {
                canvasBoards[idx] = newValue
            } else if !canvasBoards.isEmpty {
                canvasBoards[0] = newValue
            } else {
                canvasBoards = [newValue]
            }
            activeCanvasID = newValue.id
        }
    }

    func loadCanvasBoard() {
        if fileManager.fileExists(atPath: canvasBoardsFileURL.path),
           let data = try? Data(contentsOf: canvasBoardsFileURL),
           let decoded = try? decoder.decode([SpatialCanvasBoard].self, from: data),
           !decoded.isEmpty {
            canvasBoards = decoded
            activeCanvasID = decoded.first?.id
        } else if fileManager.fileExists(atPath: canvasBoardFileURL.path),
                  let data = try? Data(contentsOf: canvasBoardFileURL),
                  let legacy = try? decoder.decode(SpatialCanvasBoard.self, from: data) {
            canvasBoards = [legacy]
            activeCanvasID = legacy.id
            saveCanvasBoard()
        } else {
            let initial = SpatialCanvasBoard(title: "Architecture Canvas")
            canvasBoards = [initial]
            activeCanvasID = initial.id
        }
    }

    func saveCanvasBoard() {
        if let id = activeCanvasID, let idx = canvasBoards.firstIndex(where: { $0.id == id }) {
            canvasBoards[idx].updatedAt = Date()
        }
        if let data = try? encoder.encode(canvasBoards) {
            try? data.write(to: canvasBoardsFileURL, options: .atomic)
        }
    }

    func createCanvasBoard(title: String? = nil) {
        let name = title?.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalTitle = (name?.isEmpty == false) ? name! : "Canvas \(canvasBoards.count + 1)"
        let board = SpatialCanvasBoard(title: finalTitle)
        canvasBoards.append(board)
        activeCanvasID = board.id
        saveCanvasBoard()
        showToast("Created \"\(finalTitle)\"")
    }

    func renameActiveCanvas(to newTitle: String) {
        let clean = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty,
              let id = activeCanvasID,
              let idx = canvasBoards.firstIndex(where: { $0.id == id }) else { return }
        canvasBoards[idx].title = clean
        saveCanvasBoard()
        showToast("Renamed canvas to \"\(clean)\"")
    }

    func deleteActiveCanvas() {
        guard canvasBoards.count > 1, let id = activeCanvasID else {
            clearCanvasBoard()
            return
        }
        canvasBoards.removeAll { $0.id == id }
        activeCanvasID = canvasBoards.first?.id
        saveCanvasBoard()
        showToast("Deleted canvas")
    }

    func addCanvasCard(_ card: CanvasCard) {
        var b = canvasBoard
        b.cards.append(card)
        canvasBoard = b
        saveCanvasBoard()
    }

    func updateCanvasCard(_ card: CanvasCard, persist: Bool = true) {
        var b = canvasBoard
        guard let idx = b.cards.firstIndex(where: { $0.id == card.id }) else { return }
        b.cards[idx] = card
        canvasBoard = b
        if persist { saveCanvasBoard() }
    }

    func deleteCanvasCard(_ id: UUID) {
        var b = canvasBoard
        b.cards.removeAll { $0.id == id }
        b.connections.removeAll { $0.fromCardID == id || $0.toCardID == id }
        canvasBoard = b
        saveCanvasBoard()
    }

    func addCanvasConnection(from: UUID, to: UUID) {
        guard from != to else { return }
        var b = canvasBoard
        if !b.connections.contains(where: { $0.fromCardID == from && $0.toCardID == to }) {
            b.connections.append(CanvasConnection(fromCardID: from, toCardID: to))
            canvasBoard = b
            saveCanvasBoard()
        }
    }

    func updateCanvasConnection(_ conn: CanvasConnection) {
        var b = canvasBoard
        guard let idx = b.connections.firstIndex(where: { $0.id == conn.id }) else { return }
        b.connections[idx] = conn
        canvasBoard = b
        saveCanvasBoard()
    }

    func deleteCanvasConnection(_ id: UUID) {
        var b = canvasBoard
        b.connections.removeAll { $0.id == id }
        canvasBoard = b
        saveCanvasBoard()
    }

    @discardableResult
    func duplicateCanvasCard(_ card: CanvasCard) -> CanvasCard {
        var copy = card
        copy.id = UUID()
        copy.x += 36
        copy.y += 36
        addCanvasCard(copy)
        return copy
    }

    func importImageForCanvasCard() -> (filename: String, title: String)? {
        let panel = NSOpenPanel()
        panel.title = "Add Image Card to Canvas"
        panel.allowedContentTypes = [.png, .jpeg, .gif, .webP, .heic, .tiff]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let srcURL = panel.url else { return nil }

        let ext = srcURL.pathExtension.isEmpty ? "png" : srcURL.pathExtension.lowercased()
        let baseName = srcURL.deletingPathExtension().lastPathComponent
        let safeBase = baseName.replacingOccurrences(of: " ", with: "-")
        let uniqueName = "canvas-\(safeBase)-\(UUID().uuidString.prefix(6)).\(ext)"
        let destURL = attachmentsDir.appendingPathComponent(uniqueName)
        do {
            try fileManager.createDirectory(at: attachmentsDir, withIntermediateDirectories: true)
            try fileManager.copyItem(at: srcURL, to: destURL)
            return (uniqueName, baseName)
        } catch {
            showToast("Failed to import image: \(error.localizedDescription)")
            return nil
        }
    }

    /// Smart Auto-Layout: arranges connected cards left-to-right in topological layers, and tidies unconnected cards neatly below.
    func autoLayoutActiveCanvas() {
        var b = canvasBoard
        let regularCards = b.cards.filter { $0.kind != .group }
        guard !regularCards.isEmpty else { return }

        var inDegree: [UUID: Int] = Dictionary(uniqueKeysWithValues: regularCards.map { ($0.id, 0) })
        var outgoing: [UUID: [UUID]] = [:]
        var connectedIDs: Set<UUID> = []

        for conn in b.connections {
            guard inDegree[conn.fromCardID] != nil, inDegree[conn.toCardID] != nil else { continue }
            outgoing[conn.fromCardID, default: []].append(conn.toCardID)
            inDegree[conn.toCardID, default: 0] += 1
            connectedIDs.insert(conn.fromCardID)
            connectedIDs.insert(conn.toCardID)
        }

        // BFS topological layering for connected cards
        var layerOf: [UUID: Int] = [:]
        var queue = regularCards.filter { connectedIDs.contains($0.id) && (inDegree[$0.id] ?? 0) == 0 }.map(\.id)
        if queue.isEmpty, let firstConn = regularCards.first(where: { connectedIDs.contains($0.id) }) {
            queue = [firstConn.id]
        }
        for id in queue { layerOf[id] = 0 }

        var cursor = 0
        while cursor < queue.count {
            let cur = queue[cursor]
            cursor += 1
            let curLayer = layerOf[cur] ?? 0
            for nxt in outgoing[cur] ?? [] {
                let nextLayer = min(curLayer + 1, 8)
                if layerOf[nxt] == nil || nextLayer > (layerOf[nxt] ?? 0) {
                    layerOf[nxt] = nextLayer
                    if !queue.contains(nxt) { queue.append(nxt) }
                }
            }
        }
        for c in regularCards where connectedIDs.contains(c.id) && layerOf[c.id] == nil {
            layerOf[c.id] = 0
        }

        let colStep: Double = 320
        let rowStep: Double = 190
        var maxYBottom: Double = 0

        if !layerOf.isEmpty {
            var cols: [Int: [CanvasCard]] = [:]
            for c in regularCards where layerOf[c.id] != nil {
                cols[layerOf[c.id]!, default: []].append(c)
            }
            let sortedColKeys = cols.keys.sorted()
            let totalW = Double(max(0, sortedColKeys.count - 1)) * colStep
            for (ci, key) in sortedColKeys.enumerated() {
                let colCards = cols[key] ?? []
                let totalH = Double(max(0, colCards.count - 1)) * rowStep
                let x = Double(ci) * colStep - totalW / 2
                for (ri, card) in colCards.enumerated() {
                    let y = Double(ri) * rowStep - totalH / 2
                    if let idx = b.cards.firstIndex(where: { $0.id == card.id }) {
                        b.cards[idx].x = x
                        b.cards[idx].y = y
                    }
                    maxYBottom = max(maxYBottom, y + card.height / 2)
                }
            }
        }

        // Unconnected cards neatly arranged in a clean grid below (or centered if no connections at all)
        let freeCards = regularCards.filter { !connectedIDs.contains($0.id) }
        if !freeCards.isEmpty {
            let colsCount = min(4, max(1, Int(ceil(sqrt(Double(freeCards.count))))))
            let rowsCount = Int(ceil(Double(freeCards.count) / Double(colsCount)))
            let startY = connectedIDs.isEmpty
                ? -Double(max(0, rowsCount - 1)) * rowStep / 2
                : maxYBottom + 160
            let totalW = Double(max(0, colsCount - 1)) * colStep
            for (i, card) in freeCards.enumerated() {
                let c = i % colsCount
                let r = i / colsCount
                let x = Double(c) * colStep - totalW / 2
                let y = startY + Double(r) * rowStep
                if let idx = b.cards.firstIndex(where: { $0.id == card.id }) {
                    b.cards[idx].x = x
                    b.cards[idx].y = y
                }
            }
        }

        canvasBoard = b
        saveCanvasBoard()
        showToast("Auto-arranged \(regularCards.count) cards")
    }

    /// Converts the active Canvas Board into a rich Architecture Markdown Note (with live Mermaid flowchart + structured sections).
    func promoteActiveCanvasToMarkdownDoc() {
        let board = canvasBoard
        guard !board.cards.isEmpty else {
            showToast("Canvas is empty")
            return
        }

        let regularCards = board.cards.filter { $0.kind != .group }
        let groups = board.cards.filter { $0.kind == .group }
        var idAlias: [UUID: String] = [:]
        for (i, card) in regularCards.enumerated() {
            idAlias[card.id] = "N\(i + 1)"
        }

        func safeMermaidLabel(_ raw: String) -> String {
            raw.replacingOccurrences(of: "\"", with: "'")
                .replacingOccurrences(of: "\n", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }

        var md = "# \(board.title)\n\n"
        md += "> [!NOTE] Generated from Spatial Canvas (\(regularCards.count) cards, \(board.connections.count) connections).\n\n"

        // Live Mermaid Architecture Flowchart
        md += "## Architecture Diagram\n\n```mermaid\nflowchart LR\n"
        for card in regularCards {
            let alias = idAlias[card.id] ?? "N"
            let label = safeMermaidLabel(card.title)
            if card.kind == .sticky {
                md += "  \(alias)[\"\(label)\"]\n"
            } else {
                md += "  \(alias)[\"\(label)\"]\n"
            }
        }
        for conn in board.connections {
            guard let src = idAlias[conn.fromCardID], let dst = idAlias[conn.toCardID] else { continue }
            let cleanLabel = safeMermaidLabel(conn.label)
            if conn.isDashed {
                if cleanLabel.isEmpty {
                    md += "  \(src) -.-> \(dst)\n"
                } else {
                    md += "  \(src) -.\"\(cleanLabel)\".-> \(dst)\n"
                }
            } else {
                if cleanLabel.isEmpty {
                    md += "  \(src) --> \(dst)\n"
                } else {
                    md += "  \(src) -->|\"\(cleanLabel)\"| \(dst)\n"
                }
            }
        }
        md += "```\n\n"

        if !groups.isEmpty {
            md += "## Zones / Groups\n\n"
            for g in groups {
                md += "- **\(g.title)**\(g.bodyText.isEmpty ? "" : " — \(g.bodyText)")\n"
            }
            md += "\n"
        }

        md += "## Components & Notes\n\n"
        for card in regularCards {
            md += "### \(card.title)\n"
            if let linkedID = card.linkedNodeID,
               let node = buildGraphSnapshot(includeSharedTags: false).nodesByID[linkedID] {
                md += "Linked Doc: [[\(node.title)]]\n\n"
            }
            if card.kind == .image, let img = card.imageAttachment {
                md += "![\(card.title)](attachment://\(img))\n\n"
            }
            if !card.bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                md += "\(card.bodyText)\n\n"
            }
        }

        md += "#architecture #canvas\n"

        createInstantMarkdownNote(
            title: "\(board.title) — Spec",
            initialMarkdown: md,
            tags: ["architecture", "canvas"]
        )
        showToast("Promoted \"\(board.title)\" to Markdown Doc")
    }

    func clearCanvasBoard() {
        var b = canvasBoard
        b.cards.removeAll()
        b.connections.removeAll()
        canvasBoard = b
        saveCanvasBoard()
        showToast("Cleared \"\(b.title)\"")
    }

    // MARK: - Git / Obsidian-Compatible Vault Export (.md Folder with YAML Frontmatter)

    func exportVaultToMarkdownFolder() {
        let panel = NSOpenPanel()
        panel.title = "Export All Notes & Docs as Obsidian/Git .md Vault"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Export Vault Here"

        guard panel.runModal() == .OK, let dirURL = panel.url else { return }
        let vaultDir = dirURL.appendingPathComponent("AegisDocs-Vault", isDirectory: true)
        try? fileManager.createDirectory(at: vaultDir, withIntermediateDirectories: true)

        var exported = 0
        for item in items {
            let safeName = item.title
                .replacingOccurrences(of: "/", with: "-")
                .replacingOccurrences(of: ":", with: "-")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let fileURL = vaultDir.appendingPathComponent("\(safeName.isEmpty ? item.id.uuidString : safeName).md")

            var md = "---\n"
            md += "title: \"\(item.title.replacingOccurrences(of: "\"", with: "\\\""))\"\n"
            md += "type: \(item.kind.rawValue)\n"
            md += "category: \(item.category.rawValue)\n"
            if !item.tags.isEmpty {
                md += "tags: [\(item.tags.joined(separator: ", "))]\n"
            }
            if let url = item.urlString, !url.isEmpty {
                md += "source: \(url)\n"
            }
            md += "---\n\n# \(item.title)\n\n"
            if !item.subtitle.isEmpty { md += "> \(item.subtitle)\n\n" }
            if !item.notesMarkdown.isEmpty { md += "\(item.notesMarkdown)\n\n" }
            if !item.code.isEmpty { md += "```\(item.language)\n\(item.code)\n```\n" }

            if (try? md.write(to: fileURL, atomically: true, encoding: .utf8)) != nil {
                exported += 1
            }
        }

        showToast("Exported \(exported) .md files to \(vaultDir.lastPathComponent)")
        NSWorkspace.shared.open(vaultDir)
    }

    // MARK: - Knowledge Graph Persistence & Operations

    func loadKnowledgeGraph() {
        if fileManager.fileExists(atPath: knowledgeGraphFileURL.path),
           let data = try? Data(contentsOf: knowledgeGraphFileURL),
           let decoded = try? decoder.decode(KnowledgeGraphStoreData.self, from: data) {
            knowledgeLinks = decoded.links
            mcpFindings = decoded.findings
            lastGraphModDate = fileModDate(knowledgeGraphFileURL)
        } else {
            knowledgeLinks = []
            mcpFindings = []
        }
    }

    func saveKnowledgeGraph() {
        let payload = KnowledgeGraphStoreData(version: 1, links: knowledgeLinks, findings: mcpFindings)
        do {
            let data = try encoder.encode(payload)
            try data.write(to: knowledgeGraphFileURL, options: .atomic)
            lastGraphModDate = fileModDate(knowledgeGraphFileURL)
            graphRevision += 1
        } catch {
            showToast("Failed to save knowledge graph: \(error.localizedDescription)")
        }
    }

    func buildGraphSnapshot(
        mode: GraphClusteringMode? = nil,
        includeSharedTags: Bool? = nil
    ) -> GraphSnapshot {
        KnowledgeGraphEngine.buildSnapshot(
            items: items,
            learningPaths: learningPaths,
            localFiles: localFiles,
            persistedLinks: knowledgeLinks,
            clusteringMode: mode ?? graphClusteringMode,
            includeSharedTagEdges: includeSharedTags ?? graphIncludeSharedTags
        )
    }

    var activeNodeID: String? {
        guard let tab = activeTab else { return nil }
        if let itemID = tab.itemID {
            return KnowledgeNodeID.doc(itemID)
        }
        if let pathID = tab.learningPathID {
            return KnowledgeNodeID.path(pathID)
        }
        if let filePath = tab.localFilePath {
            return KnowledgeNodeID.local(filePath)
        }
        return nil
    }

    func openNode(id nodeID: String) {
        if nodeID.hasPrefix("doc:") {
            let raw = String(nodeID.dropFirst(4))
            if let uuid = UUID(uuidString: raw), let doc = item(for: uuid) {
                openInTab(doc)
            }
        } else if nodeID.hasPrefix("path:") {
            let raw = String(nodeID.dropFirst(5))
            if let uuid = UUID(uuidString: raw), let path = learningPath(for: uuid) {
                openLearningPathInTab(path)
            }
        } else if nodeID.hasPrefix("local:") {
            let filePath = String(nodeID.dropFirst(6))
            if let file = localFiles.first(where: { $0.filePath == filePath }) {
                openLocalFileInTab(file)
            } else if fileManager.fileExists(atPath: filePath) {
                let url = URL(fileURLWithPath: filePath)
                let fallback = LocalDocFile(
                    folderName: url.deletingLastPathComponent().lastPathComponent,
                    relativePath: url.lastPathComponent,
                    filePath: filePath,
                    fileExtension: url.pathExtension.lowercased()
                )
                openLocalFileInTab(fallback)
            }
        }
    }

    /// Obsidian/Notion-style instant blank Markdown Note creation — zero modal friction.
    func createInstantMarkdownNote(
        title: String? = nil,
        initialMarkdown: String = "",
        tags: [String] = [],
        folderName: String? = nil
    ) {
        let baseTitle = title ?? nextUntitledNoteTitle()
        let note = DocItem(
            title: baseTitle,
            subtitle: "",
            kind: .note,
            category: .other,
            urlString: nil,
            code: "",
            language: "markdown",
            notesMarkdown: initialMarkdown,
            tags: tags,
            folderName: folderName,
            isFavorite: false
        )
        items.insert(note, at: 0)
        save()
        graphRevision += 1
        openInTab(note)
        showToast("Created Markdown Note \"\(baseTitle)\"")
    }

    // MARK: - Custom Folders / Grouping

    /// All folder paths ("Parent/Child" for sub-folders), including implied parents, sorted as a tree.
    var allFolderNames: [String] {
        let fromItems = items.compactMap { $0.folderName?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        var all = Set<String>()
        for path in customFolders + fromItems {
            let parts = FolderPath.components(path)
            for i in parts.indices { all.insert(parts[0...i].joined(separator: "/")) }
        }
        return all.sorted { FolderPath.treeOrder($0, $1) }
    }

    /// Number of items in a folder including its sub-folders.
    func itemCount(inFolder folder: String) -> Int {
        items.filter { FolderPath.contains(folder, $0.folderName) }.count
    }

    func renameFolder(_ oldPath: String, to newName: String) {
        let cleanName = newName.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "/", with: "-")
        guard !cleanName.isEmpty else { return }
        let parent = FolderPath.parent(oldPath)
        let newPath = parent.map { "\($0)/\(cleanName)" } ?? cleanName
        guard newPath.caseInsensitiveCompare(oldPath) != .orderedSame || newPath != oldPath else { return }
        customFolders = customFolders.map { FolderPath.replacingPrefix(oldPath, with: newPath, in: $0) }
        customFolders = Array(Set(customFolders)).sorted { FolderPath.treeOrder($0, $1) }
        for idx in items.indices {
            if let f = items[idx].folderName, FolderPath.contains(oldPath, f) {
                items[idx].folderName = FolderPath.replacingPrefix(oldPath, with: newPath, in: f)
                items[idx].updatedAt = Date()
            }
        }
        saveCustomFolders()
        save()
        graphRevision += 1
        showToast("Renamed folder to \"\(newPath)\"")
    }

    func loadCustomFolders() {
        if fileManager.fileExists(atPath: customFoldersFileURL.path),
           let data = try? Data(contentsOf: customFoldersFileURL),
           let decoded = try? decoder.decode([String].self, from: data) {
            customFolders = decoded
        } else {
            customFolders = []
        }
    }

    func saveCustomFolders() {
        if let data = try? encoder.encode(customFolders) {
            try? data.write(to: customFoldersFileURL, options: .atomic)
        }
    }

    func createFolder(named rawName: String) {
        let clean = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        if !customFolders.contains(where: { $0.caseInsensitiveCompare(clean) == .orderedSame }) {
            customFolders.append(clean)
            customFolders.sort { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
            saveCustomFolders()
            showToast("Created folder \"\(clean)\"")
        }
    }

    func deleteFolder(named name: String) {
        // Removes the folder and its sub-folders; their notes move up to the parent folder (never deleted).
        let parent = FolderPath.parent(name)
        customFolders.removeAll { FolderPath.contains(name, $0) }
        for idx in items.indices where FolderPath.contains(name, items[idx].folderName) {
            items[idx].folderName = parent
        }
        saveCustomFolders()
        save()
        graphRevision += 1
        showToast("Removed folder \"\(name)\" (notes kept in Library)")
    }

    func moveItem(_ item: DocItem, toFolder folderName: String?) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        let clean = folderName?.trimmingCharacters(in: .whitespacesAndNewlines)
        items[idx].folderName = (clean?.isEmpty == false) ? clean : nil
        items[idx].updatedAt = Date()
        if let f = items[idx].folderName, !customFolders.contains(where: { $0.caseInsensitiveCompare(f) == .orderedSame }) {
            customFolders.append(f)
            saveCustomFolders()
        }
        save()
        graphRevision += 1
        if let f = items[idx].folderName {
            showToast("Moved \"\(item.title)\" to \(f)")
        } else {
            showToast("Removed \"\(item.title)\" from folder")
        }
    }

    private func nextUntitledNoteTitle() -> String {
        let existing = Set(items.map { $0.title.lowercased() })
        if !existing.contains("untitled note") {
            return "Untitled Note"
        }
        var n = 2
        while existing.contains("untitled note \(n)") {
            n += 1
        }
        return "Untitled Note \(n)"
    }

    /// Opens a Save panel to create a real `.md` file on disk (defaults to first linked Local Vault folder if any) and opens it for live editing.
    func createLocalMarkdownFileViaPanel() {
        let panel = NSSavePanel()
        panel.title = "New Markdown File (.md)"
        panel.nameFieldStringValue = "New Note.md"
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        panel.canCreateDirectories = true
        if let firstFolder = localFolders.first {
            panel.directoryURL = URL(fileURLWithPath: firstFolder.path)
        }

        guard panel.runModal() == .OK, let url = panel.url else { return }
        let title = url.deletingPathExtension().lastPathComponent
        let starter = "# \(title)\n\nWrite your thoughts here. Use `[[Other Doc]]` to link to any note, course, or file.\n"
        do {
            try starter.write(to: url, atomically: true, encoding: .utf8)
            let parentPath = url.deletingLastPathComponent().path
            if !localFolders.contains(where: { url.path.hasPrefix($0.path) }) {
                let folder = LocalDocFolder(name: url.deletingLastPathComponent().lastPathComponent, path: parentPath)
                localFolders.insert(folder, at: 0)
                saveLocalFolders()
            }
            scanLocalFolders()
            let localFile = LocalDocFile(
                folderName: url.deletingLastPathComponent().lastPathComponent,
                relativePath: url.lastPathComponent,
                filePath: url.path,
                fileExtension: "md"
            )
            openLocalFileInTab(localFile)
            graphRevision += 1
            showToast("Created \(url.lastPathComponent)")
        } catch {
            showToast("Failed to create .md file: \(error.localizedDescription)")
        }
    }

    /// Resolves a `[[WikiLink]]` title and opens it (or creates a new Markdown note if it doesn't exist yet — just like Obsidian!).
    func openOrCreateWikiLink(title rawTitle: String) {
        let clean = rawTitle
            .components(separatedBy: "|").first?
            .components(separatedBy: "#").first?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? rawTitle
        guard !clean.isEmpty else { return }

        let snapshot = buildGraphSnapshot(includeSharedTags: false)
        let lower = clean.lowercased()
        if let match = snapshot.nodes.first(where: { $0.title.lowercased() == lower })
            ?? snapshot.nodes.first(where: { $0.title.lowercased() == "\(lower).md" }) {
            openNode(id: match.id)
            return
        }

        // Just like Obsidian: clicking a non-existent [[WikiLink]] creates the note immediately!
        createInstantMarkdownNote(title: clean, initialMarkdown: "# \(clean)\n\n")
    }

    func addKnowledgeLink(
        sourceID: String,
        targetID: String,
        relation: EdgeRelationType = .relatedTo,
        note: String = "",
        sourceMCP: String? = nil
    ) {
        guard sourceID != targetID else { return }
        if knowledgeLinks.contains(where: { $0.sourceID == sourceID && $0.targetID == targetID && $0.relation == relation }) {
            showToast("Link already exists")
            return
        }
        let link = KnowledgeLink(
            sourceID: sourceID,
            targetID: targetID,
            relation: relation,
            note: note,
            sourceMCP: sourceMCP
        )
        knowledgeLinks.insert(link, at: 0)
        saveKnowledgeGraph()
        showToast("Linked docs (\(relation.displayName))")
    }

    func removeKnowledgeLink(id: UUID) {
        knowledgeLinks.removeAll { $0.id == id }
        saveKnowledgeGraph()
        showToast("Removed link")
    }

    func autoLinkHighConfidenceSuggestions() {
        let snapshot = buildGraphSnapshot(includeSharedTags: false)
        var added = 0
        for node in snapshot.nodes {
            let suggestions = KnowledgeGraphEngine.suggestLinks(for: node.id, in: snapshot, limit: 2)
            for s in suggestions where s.score >= 32 {
                let exists = knowledgeLinks.contains {
                    ($0.sourceID == s.sourceID && $0.targetID == s.targetID) ||
                    ($0.sourceID == s.targetID && $0.targetID == s.sourceID)
                }
                if !exists {
                    knowledgeLinks.append(KnowledgeLink(
                        sourceID: s.sourceID,
                        targetID: s.targetID,
                        relation: .relatedTo,
                        note: "Auto-linked: \(s.reason)",
                        sourceMCP: "auto"
                    ))
                    added += 1
                }
            }
        }
        if added > 0 {
            saveKnowledgeGraph()
            showToast("Auto-connected \(added) related docs!")
        } else {
            showToast("Graph is already well connected")
        }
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

    // MARK: - Markdown Image Attachments (Synced via iCloud / Local)

    func attachmentFileURL(for filename: String) -> URL {
        attachmentsDir.appendingPathComponent(filename)
    }

    func importImageAttachmentViaPanel() -> String? {
        let panel = NSOpenPanel()
        panel.title = "Insert Image into Markdown Note"
        panel.allowedContentTypes = [.png, .jpeg, .gif, .webP, .heic, .tiff]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let srcURL = panel.url else { return nil }

        let ext = srcURL.pathExtension.isEmpty ? "png" : srcURL.pathExtension.lowercased()
        let baseName = srcURL.deletingPathExtension().lastPathComponent
            .replacingOccurrences(of: " ", with: "-")
        let uniqueName = "\(baseName)-\(UUID().uuidString.prefix(6)).\(ext)"
        let destURL = attachmentsDir.appendingPathComponent(uniqueName)
        do {
            try fileManager.copyItem(at: srcURL, to: destURL)
            showToast("Inserted image \(srcURL.lastPathComponent)")
            return "![\(baseName)](attachment://\(uniqueName))"
        } catch {
            showToast("Failed to attach image: \(error.localizedDescription)")
            return nil
        }
    }

    func pasteImageAttachmentFromClipboard() -> String? {
        let pb = NSPasteboard.general
        guard let image = NSImage(pasteboard: pb),
              let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let pngData = bitmap.representation(using: .png, properties: [:]) else {
            showToast("No image found in clipboard")
            return nil
        }
        let uniqueName = "pasted-\(UUID().uuidString.prefix(8)).png"
        let destURL = attachmentsDir.appendingPathComponent(uniqueName)
        do {
            try pngData.write(to: destURL, options: .atomic)
            showToast("Pasted image into note")
            return "![Pasted Image](attachment://\(uniqueName))"
        } catch {
            showToast("Failed to save clipboard image: \(error.localizedDescription)")
            return nil
        }
    }

    // MARK: - Living Library Operations (Unlinked Mentions, Synthesis, MCP Promote, Flashcards)

    func linkUnlinkedMention(_ mention: UnlinkedMention) {
        guard let idx = items.firstIndex(where: { $0.id == mention.sourceDocID }) else { return }
        items[idx].notesMarkdown = LivingLibraryEngine.convertFirstMentionToWikiLink(
            title: mention.targetTitle,
            in: items[idx].notesMarkdown
        )
        items[idx].updatedAt = Date()
        save()
        graphRevision += 1
        showToast("Linked [[\(mention.targetTitle)]] in \(items[idx].title)")
    }

    func synthesizeCluster(title: String, docs: [DocItem]) {
        guard !docs.isEmpty else { return }
        let synthDoc = LivingLibraryEngine.synthesizeDocs(clusterTitle: title, docs: docs)
        createFolder(named: title)
        items.insert(synthDoc, at: 0)
        save()

        let synthNodeID = KnowledgeNodeID.doc(synthDoc.id)
        for src in docs {
            addKnowledgeLink(
                sourceID: synthNodeID,
                targetID: KnowledgeNodeID.doc(src.id),
                relation: .learnedFrom,
                note: "Synthesized into Source of Truth: \(title)"
            )
        }
        graphRevision += 1
        openInTab(synthDoc)
        showToast("Synthesized '\(synthDoc.title)' from \(docs.count) docs")
    }

    func promoteFindingToDoc(_ finding: MCPFindingRecord) {
        var md = """
        # \(finding.title)

        > [!NOTE] Promoted from **MCP Blackboard** (`\(finding.sourceMCP)` • \(finding.createdAt.formatted(date: .abbreviated, time: .shortened))).

        \(finding.summary)
        """
        if !finding.tags.isEmpty {
            md += "\n\n" + finding.tags.map { "#\($0)" }.joined(separator: " ")
        }
        createFolder(named: "MCP Findings")
        let doc = DocItem(
            title: finding.title,
            subtitle: "Promoted from \(finding.sourceMCP)",
            kind: .note,
            category: .other,
            notesMarkdown: md,
            tags: Array(Set(["mcp", finding.sourceMCP.lowercased()] + finding.tags)).sorted(),
            folderName: "MCP Findings",
            docStatus: .active
        )
        items.insert(doc, at: 0)
        save()

        let newNodeID = KnowledgeNodeID.doc(doc.id)
        for targetID in finding.linkedNodeIDs {
            addKnowledgeLink(
                sourceID: newNodeID,
                targetID: targetID,
                relation: .references,
                note: "Promoted from \(finding.sourceMCP)"
            )
        }
        graphRevision += 1
        openInTab(doc)
        showToast("Promoted '\(finding.title)' to permanent doc")
    }

    func postManualMCPFinding(sourceMCP: String, title: String, summary: String, tags: [String]) {
        let finding = MCPFindingRecord(
            sourceMCP: sourceMCP.isEmpty ? "User" : sourceMCP,
            title: title,
            summary: summary,
            clusterName: "MCP Findings",
            docNodeID: nil,
            linkedNodeIDs: [],
            tags: tags
        )
        mcpFindings.insert(finding, at: 0)
        saveKnowledgeGraph()
        graphRevision += 1
        showToast("Broadcasted '\(title)' to MCP Blackboard")
    }

    private var flashcardStateURL: URL {
        appSupportDir.appendingPathComponent("flashcard_progress.json")
    }

    func loadFlashcardProgress() -> [String: FlashcardReviewState] {
        guard let data = try? Data(contentsOf: flashcardStateURL),
              let decoded = try? decoder.decode([String: FlashcardReviewState].self, from: data) else {
            return [:]
        }
        return decoded
    }

    func recordFlashcardReview(cardID: String, nextIntervalDays: Int) {
        var progress = loadFlashcardProgress()
        let prev = progress[cardID]?.reviewCount ?? 0
        let nextDate = Calendar.current.date(byAdding: .day, value: max(1, nextIntervalDays), to: Date()) ?? Date()
        progress[cardID] = FlashcardReviewState(
            cardID: cardID,
            intervalDays: nextIntervalDays,
            nextReviewAt: nextDate,
            reviewCount: prev + 1
        )
        if let data = try? encoder.encode(progress) {
            try? data.write(to: flashcardStateURL, options: .atomic)
        }
    }

    // MARK: - Planner (Tasks, Meetings & Apple Calendar Sync)

    func loadPlanner() {
        if let data = try? Data(contentsOf: plannerFileURL),
           let decoded = try? decoder.decode(PlannerStoreData.self, from: data) {
            tasks = decoded.tasks
            meetings = decoded.meetings
        } else {
            tasks = []
            meetings = []
        }
    }

    func savePlanner() {
        let payload = PlannerStoreData(tasks: tasks, meetings: meetings)
        if let data = try? encoder.encode(payload) {
            try? data.write(to: plannerFileURL, options: .atomic)
        }
    }

    func addTask(title: String, notes: String = "", priority: TaskPriority = .medium, dueDate: Date? = nil, linkedDocIDs: [UUID] = []) {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        let task = AegisTask(title: clean, notes: notes, priority: priority, dueDate: dueDate, linkedDocIDs: linkedDocIDs)
        tasks.insert(task, at: 0)
        savePlanner()
        showToast("Added task '\(clean)'")
    }

    func toggleTaskDone(_ taskID: UUID) {
        guard let idx = tasks.firstIndex(where: { $0.id == taskID }) else { return }
        tasks[idx].isDone.toggle()
        tasks[idx].updatedAt = Date()
        savePlanner()
    }

    func deleteTask(_ taskID: UUID) {
        tasks.removeAll { $0.id == taskID }
        savePlanner()
    }

    func linkDoc(_ docID: UUID, toTask taskID: UUID) {
        guard let idx = tasks.firstIndex(where: { $0.id == taskID }) else { return }
        if !tasks[idx].linkedDocIDs.contains(docID) {
            tasks[idx].linkedDocIDs.append(docID)
            tasks[idx].updatedAt = Date()
            savePlanner()
        }
    }

    func syncTaskToAppleCalendar(_ taskID: UUID) async {
        guard let idx = tasks.firstIndex(where: { $0.id == taskID }) else { return }
        let task = tasks[idx]
        let titles = task.linkedDocIDs.compactMap { id in items.first(where: { $0.id == id })?.title }
        let result = await CalendarSyncService.shared.syncTaskToCalendar(task, linkedDocTitles: titles)
        switch result {
        case .success(let eventID):
            tasks[idx].calendarEventID = eventID
            tasks[idx].updatedAt = Date()
            savePlanner()
            showToast("Synced '\(task.title)' to Apple Calendar")
        case .failure(let err):
            showToast(err.localizedDescription)
        }
    }

    func addMeeting(title: String, startDate: Date, endDate: Date, locationOrLink: String = "", agendaNotes: String = "", linkedDocIDs: [UUID] = []) {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        let meeting = AegisMeeting(
            title: clean,
            startDate: startDate,
            endDate: endDate,
            locationOrLink: locationOrLink,
            agendaNotes: agendaNotes,
            linkedDocIDs: linkedDocIDs
        )
        meetings.insert(meeting, at: 0)
        meetings.sort { $0.startDate < $1.startDate }
        savePlanner()
        showToast("Scheduled meeting '\(clean)'")
    }

    func deleteMeeting(_ meetingID: UUID) {
        meetings.removeAll { $0.id == meetingID }
        savePlanner()
    }

    func linkDoc(_ docID: UUID, toMeeting meetingID: UUID) {
        guard let idx = meetings.firstIndex(where: { $0.id == meetingID }) else { return }
        if !meetings[idx].linkedDocIDs.contains(docID) {
            meetings[idx].linkedDocIDs.append(docID)
            meetings[idx].updatedAt = Date()
            savePlanner()
        }
    }

    func createOrOpenMeetingNote(for meetingID: UUID) {
        guard let idx = meetings.firstIndex(where: { $0.id == meetingID }) else { return }
        let m = meetings[idx]
        if let existingDocID = m.meetingNoteDocID, let existing = items.first(where: { $0.id == existingDocID }) {
            openInTab(existing)
            return
        }

        let linkedTitles = m.linkedDocIDs.compactMap { id in items.first(where: { $0.id == id })?.title }
        var md = """
        # Meeting: \(m.title)

        > [!NOTE] **When:** \(m.startDate.formatted(date: .abbreviated, time: .shortened)) – \(m.endDate.formatted(date: .omitted, time: .shortened))\(m.locationOrLink.isEmpty ? "" : " • **Link/Place:** \(m.locationOrLink)")

        ## Agenda
        \(m.agendaNotes.isEmpty ? "- Discuss goals & next steps" : m.agendaNotes)

        ## Discussion Notes
        *(Tip: click the Mic button in the toolbar for on-device voice dictation!)*

        ## Action Items
        - [ ] Follow-up task 1
        """
        if !linkedTitles.isEmpty {
            md += "\n\n## Linked Reference Docs\n" + linkedTitles.map { "- [[\($0)]]" }.joined(separator: "\n")
        }

        createFolder(named: "Meetings")
        let note = DocItem(
            title: "Meeting: \(m.title)",
            subtitle: m.startDate.formatted(date: .abbreviated, time: .shortened),
            kind: .note,
            category: .other,
            notesMarkdown: md,
            tags: ["meeting"],
            folderName: "Meetings",
            docStatus: .active
        )
        items.insert(note, at: 0)
        save()

        meetings[idx].meetingNoteDocID = note.id
        if !meetings[idx].linkedDocIDs.contains(note.id) {
            meetings[idx].linkedDocIDs.insert(note.id, at: 0)
        }
        savePlanner()

        let noteNodeID = KnowledgeNodeID.doc(note.id)
        for docID in m.linkedDocIDs where docID != note.id {
            addKnowledgeLink(sourceID: noteNodeID, targetID: KnowledgeNodeID.doc(docID), relation: .references, note: "Meeting reference: \(m.title)")
        }
        graphRevision += 1
        openInTab(note)
        showToast("Created Meeting Note linked to '\(m.title)'")
    }

    func syncMeetingToAppleCalendar(_ meetingID: UUID) async {
        guard let idx = meetings.firstIndex(where: { $0.id == meetingID }) else { return }
        let m = meetings[idx]
        let titles = m.linkedDocIDs.compactMap { id in items.first(where: { $0.id == id })?.title }
        let result = await CalendarSyncService.shared.syncMeetingToCalendar(m, linkedDocTitles: titles)
        switch result {
        case .success(let eventID):
            meetings[idx].calendarEventID = eventID
            meetings[idx].updatedAt = Date()
            savePlanner()
            showToast("Synced '\(m.title)' to Apple Calendar")
        case .failure(let err):
            showToast(err.localizedDescription)
        }
    }

    func importUpcomingAppleCalendarMeetings() async {
        let result = await CalendarSyncService.shared.fetchUpcomingAppleCalendarEvents(daysAhead: 14)
        switch result {
        case .success(let fetched):
            let existingIDs = Set(meetings.compactMap(\.calendarEventID))
            var added = 0
            for m in fetched {
                if let eid = m.calendarEventID, !existingIDs.contains(eid) {
                    meetings.append(m)
                    added += 1
                }
            }
            meetings.sort { $0.startDate < $1.startDate }
            savePlanner()
            showToast(added > 0 ? "Imported \(added) upcoming event(s) from Apple Calendar" : "Apple Calendar is already up to date")
        case .failure(let err):
            showToast(err.localizedDescription)
        }
    }

    // MARK: - Drag & Drop Anything (Files, Code, Images & URLs)

    func handleDroppedURLs(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        let codeExts: Set<String> = ["swift", "ts", "tsx", "js", "jsx", "py", "go", "rs", "java", "kt", "sql", "sh", "json", "yaml", "yml", "c", "cpp", "h"]
        let imgExts: Set<String> = ["png", "jpg", "jpeg", "webp", "gif", "heic"]
        var importedCount = 0
        var lastDoc: DocItem?

        for url in urls {
            if !url.isFileURL {
                let raw = url.absoluteString
                let doc = DocItem(
                    title: url.host ?? raw,
                    subtitle: raw,
                    kind: .url,
                    category: .web,
                    urlString: raw,
                    tags: ["bookmark", "dropped"]
                )
                items.insert(doc, at: 0)
                lastDoc = doc
                importedCount += 1
                continue
            }

            let ext = url.pathExtension.lowercased()
            let baseName = url.deletingPathExtension().lastPathComponent

            if ext == "md" || ext == "markdown" || ext == "txt" {
                let content = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
                let doc = DocItem(
                    title: baseName,
                    subtitle: "Imported from \(url.lastPathComponent)",
                    kind: .note,
                    category: .other,
                    notesMarkdown: content,
                    tags: ["imported"],
                    sourceFilePath: url.path,
                    sourceGitCommit: GitFreshnessService.currentCommitHash(forFilePath: url.path)
                )
                items.insert(doc, at: 0)
                lastDoc = doc
                importedCount += 1
            } else if codeExts.contains(ext) {
                let content = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
                let doc = DocItem(
                    title: url.lastPathComponent,
                    subtitle: "Pinned from \(url.deletingLastPathComponent().lastPathComponent)",
                    kind: .snippet,
                    category: .other,
                    code: content,
                    language: ext,
                    tags: ["snippet", ext],
                    sourceFilePath: url.path,
                    sourceGitCommit: GitFreshnessService.currentCommitHash(forFilePath: url.path)
                )
                items.insert(doc, at: 0)
                lastDoc = doc
                importedCount += 1
            } else if imgExts.contains(ext) {
                let uniqueName = "\(UUID().uuidString.prefix(8))-\(url.lastPathComponent)"
                let dest = attachmentsDir.appendingPathComponent(uniqueName)
                if (try? fileManager.copyItem(at: url, to: dest)) != nil {
                    let doc = DocItem(
                        title: baseName,
                        subtitle: "Image Note",
                        kind: .note,
                        category: .other,
                        notesMarkdown: "# \(baseName)\n\n![\(baseName)](attachment://\(uniqueName))\n",
                        tags: ["image"]
                    )
                    items.insert(doc, at: 0)
                    lastDoc = doc
                    importedCount += 1
                }
            }
        }

        if importedCount > 0 {
            save()
            graphRevision += 1
            if let lastDoc { openInTab(lastDoc) }
            showToast("Imported \(importedCount) dropped item(s) into Library")
        }
    }

    // MARK: - Export Everything (100% Portable Full Workspace Export — Zero Lock-In!)

    func exportEverythingPortableFolder() {
        let panel = NSOpenPanel()
        panel.title = "Choose Destination for Full Portable Export (Notes, Blueprints, Tasks/ICS, Canvases, Graph & Images)"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Export Everything Here"
        guard panel.runModal() == .OK, let parentURL = panel.url else { return }

        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        let rootDir = parentURL.appendingPathComponent("AegisDocs-Export-\(df.string(from: Date()))", isDirectory: true)

        do {
            try fileManager.createDirectory(at: rootDir, withIntermediateDirectories: true)

            // 1. Notes & Snippets (.md organized by folder)
            let notesDir = rootDir.appendingPathComponent("Notes", isDirectory: true)
            try fileManager.createDirectory(at: notesDir, withIntermediateDirectories: true)
            for item in items {
                let subFolder = (item.folderName?.isEmpty == false) ? item.folderName! : item.category.rawValue
                let targetDir = notesDir.appendingPathComponent(subFolder.replacingOccurrences(of: "/", with: "-"), isDirectory: true)
                try fileManager.createDirectory(at: targetDir, withIntermediateDirectories: true)
                let safeName = item.title.replacingOccurrences(of: "[/:\\\\]", with: "-", options: .regularExpression)
                var body = "---\ntitle: \"\(item.title)\"\nkind: \(item.kind.rawValue)\ntags: [\(item.tags.joined(separator: ", "))]\n---\n\n# \(item.title)\n\n"
                if let u = item.urlString, !u.isEmpty { body += "URL: \(u)\n\n" }
                if !item.notesMarkdown.isEmpty { body += item.notesMarkdown + "\n\n" }
                if !item.code.isEmpty { body += "```\(item.language)\n\(item.code)\n```\n" }
                try body.write(to: targetDir.appendingPathComponent("\(safeName).md"), atomically: true, encoding: .utf8)
            }

            // 2. Blueprints (.md)
            let bpDir = rootDir.appendingPathComponent("Blueprints", isDirectory: true)
            try fileManager.createDirectory(at: bpDir, withIntermediateDirectories: true)
            for bp in blueprints {
                let safeName = bp.title.replacingOccurrences(of: "[/:\\\\]", with: "-", options: .regularExpression)
                let md = buildMarkdownContext(for: bp)
                try md.write(to: bpDir.appendingPathComponent("\(safeName).md"), atomically: true, encoding: .utf8)
            }

            // 3. Planner (Tasks + Meetings as Markdown + standard .ics Calendar!)
            let plannerDir = rootDir.appendingPathComponent("Planner", isDirectory: true)
            try fileManager.createDirectory(at: plannerDir, withIntermediateDirectories: true)
            var plannerMD = "# Tasks & Meetings\n\n## Tasks (\(tasks.count))\n"
            for t in tasks {
                plannerMD += "- [\(t.isDone ? "x" : " ")] **\(t.title)** (\(t.priority.rawValue))\(t.dueDate.map { " — Due: \($0.formatted())" } ?? "")\n"
            }
            plannerMD += "\n## Meetings (\(meetings.count))\n"
            for m in meetings {
                plannerMD += "- **\(m.title)** — \(m.startDate.formatted()) \(m.locationOrLink)\n"
            }
            try plannerMD.write(to: plannerDir.appendingPathComponent("tasks-and-meetings.md"), atomically: true, encoding: .utf8)

            // Standard .ics export
            let icsDF = DateFormatter()
            icsDF.timeZone = TimeZone(identifier: "UTC")
            icsDF.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
            var ics = "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//AegisDocs//EN\r\n"
            for m in meetings {
                ics += "BEGIN:VEVENT\r\nUID:\(m.id.uuidString)@aegisdocs\r\nDTSTART:\(icsDF.string(from: m.startDate))\r\nDTEND:\(icsDF.string(from: m.endDate))\r\nSUMMARY:\(m.title)\r\nLOCATION:\(m.locationOrLink)\r\nEND:VEVENT\r\n"
            }
            for t in tasks where t.dueDate != nil {
                let d = t.dueDate!
                ics += "BEGIN:VEVENT\r\nUID:\(t.id.uuidString)@aegisdocs\r\nDTSTART:\(icsDF.string(from: d))\r\nDTEND:\(icsDF.string(from: d.addingTimeInterval(1800)))\r\nSUMMARY:[\(t.priority.rawValue)] \(t.title)\r\nEND:VEVENT\r\n"
            }
            ics += "END:VCALENDAR\r\n"
            try ics.write(to: plannerDir.appendingPathComponent("calendar.ics"), atomically: true, encoding: .utf8)

            // 4. Canvas Boards + Graph + Full JSON Backup + Attachments
            let canvasDir = rootDir.appendingPathComponent("Canvas", isDirectory: true)
            try fileManager.createDirectory(at: canvasDir, withIntermediateDirectories: true)
            if let cData = try? encoder.encode(canvasBoards) {
                try cData.write(to: canvasDir.appendingPathComponent("canvas_boards.json"))
            }
            let graphData = KnowledgeGraphStoreData(version: 1, links: knowledgeLinks, findings: mcpFindings)
            if let gData = try? encoder.encode(graphData) {
                try gData.write(to: rootDir.appendingPathComponent("knowledge_graph.json"))
            }
            if let libData = try? encoder.encode(items) {
                try libData.write(to: rootDir.appendingPathComponent("aegisdocs-library-backup.json"))
            }
            let destAttach = rootDir.appendingPathComponent("attachments", isDirectory: true)
            if fileManager.fileExists(atPath: attachmentsDir.path) {
                try? fileManager.copyItem(at: attachmentsDir, to: destAttach)
            }

            NSWorkspace.shared.activateFileViewerSelecting([rootDir])
            showToast("Exported everything to \(rootDir.lastPathComponent)")
        } catch {
            showToast("Export failed: \(error.localizedDescription)")
        }
    }

    // MARK: - Import Obsidian Vault / Notion Export / Markdown Folder

    func importMarkdownVaultFromPanel() {
        let panel = NSOpenPanel()
        panel.title = "Import Obsidian Vault, Notion Export (.zip), or Markdown Folder"
        panel.message = "Select a folder containing .md files (or a Notion/Markdown .zip export). Folders, tags, [[wikilinks]], and local images will be imported automatically."
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.zip, .folder]
        guard panel.runModal() == .OK, let selectedURL = panel.url else { return }

        var importRoot = selectedURL
        var tempUnzipDir: URL? = nil

        // Handle .zip archive (e.g. Notion Export ZIP)
        if !selectedURL.hasDirectoryPath && selectedURL.pathExtension.lowercased() == "zip" {
            let tmp = fileManager.temporaryDirectory
                .appendingPathComponent("aegis-import-\(UUID().uuidString.prefix(8))", isDirectory: true)
            do {
                try fileManager.createDirectory(at: tmp, withIntermediateDirectories: true)
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
                proc.arguments = ["-q", "-o", selectedURL.path, "-d", tmp.path]
                try proc.run()
                proc.waitUntilExit()
                guard proc.terminationStatus == 0 else {
                    try? fileManager.removeItem(at: tmp)
                    showToast("Failed to unzip archive (code \(proc.terminationStatus))")
                    return
                }
                tempUnzipDir = tmp
                // If zip contains a single top-level directory, unwrap it so folders stay clean
                let topEntries = (try? fileManager.contentsOfDirectory(
                    at: tmp,
                    includingPropertiesForKeys: [.isDirectoryKey],
                    options: [.skipsHiddenFiles]
                )) ?? []
                if topEntries.count == 1,
                   (try? topEntries[0].resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                    importRoot = topEntries[0]
                } else {
                    importRoot = tmp
                }
            } catch {
                try? fileManager.removeItem(at: tmp)
                showToast("Unzip failed: \(error.localizedDescription)")
                return
            }
        }

        defer {
            if let tmp = tempUnzipDir {
                try? fileManager.removeItem(at: tmp)
            }
        }

        let imageExts: Set<String> = ["png", "jpg", "jpeg", "gif", "webp", "heic", "tiff", "svg"]
        let skipDirs: Set<String> = [".obsidian", ".git", ".trash", "node_modules", "__MACOSX", ".DS_Store"]

        var mdFiles: [URL] = []
        var imageByRelativePath: [String: URL] = [:]
        var imageByBasename: [String: URL] = [:]

        if let enumerator = fileManager.enumerator(
            at: importRoot,
            includingPropertiesForKeys: [.isDirectoryKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) {
            for case let fileURL as URL in enumerator {
                let name = fileURL.lastPathComponent
                if skipDirs.contains(name) {
                    enumerator.skipDescendants()
                    continue
                }
                let isDir = (try? fileURL.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                if isDir { continue }

                let ext = fileURL.pathExtension.lowercased()
                if ext == "md" || ext == "markdown" {
                    mdFiles.append(fileURL)
                } else if imageExts.contains(ext) {
                    let rel = fileURL.path.replacingOccurrences(of: importRoot.path + "/", with: "")
                    imageByRelativePath[rel.lowercased()] = fileURL
                    imageByBasename[name.lowercased()] = fileURL
                }
            }
        }

        guard !mdFiles.isEmpty else {
            showToast("No Markdown (.md) files found in selection")
            return
        }

        try? fileManager.createDirectory(at: attachmentsDir, withIntermediateDirectories: true)

        var copiedImages: [URL: String] = [:] // sourceURL -> attachment filename
        var importedNotes = 0
        var updatedNotes = 0
        var importedFolders: Set<String> = []
        var importedImagesCount = 0

        for mdURL in mdFiles {
            guard let rawContent = try? String(contentsOf: mdURL, encoding: .utf8) else { continue }

            // Compute folder name from relative parent path
            let parentPath = mdURL.deletingLastPathComponent().path
            let relFolderRaw: String
            if parentPath == importRoot.path {
                relFolderRaw = ""
            } else {
                relFolderRaw = parentPath.replacingOccurrences(of: importRoot.path + "/", with: "")
            }
            let folderParts = relFolderRaw
                .split(separator: "/")
                .map { stripNotionUUIDSuffix(String($0)) }
                .filter { !$0.isEmpty }
            let folderName: String? = folderParts.isEmpty ? nil : folderParts.joined(separator: "/")

            if let fName = folderName {
                importedFolders.insert(fName)
                if !customFolders.contains(where: { $0.caseInsensitiveCompare(fName) == .orderedSame }) {
                    customFolders.append(fName)
                }
            }

            let fileStem = stripNotionUUIDSuffix(mdURL.deletingPathExtension().lastPathComponent)
            let parsed = parseMarkdownFrontmatter(rawContent)
            let resolvedTitle = (parsed.title?.isEmpty == false ? parsed.title! : fileStem)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let finalTitle = resolvedTitle.isEmpty ? "Imported Note" : resolvedTitle

            // Rewrite local images & Notion relative .md links into AegisDocs attachments & [[wikilinks]]
            let rewriteResult = rewriteImportedMarkdown(
                parsed.body,
                mdFileURL: mdURL,
                vaultRoot: importRoot,
                imageByRelativePath: imageByRelativePath,
                imageByBasename: imageByBasename,
                copiedImages: &copiedImages
            )
            importedImagesCount = copiedImages.count

            // Merge frontmatter tags + inline #tags
            var allTags = Set(parsed.tags)
            for tag in extractInlineHashtags(from: rewriteResult) {
                allTags.insert(tag)
            }
            let sortedTags = allTags.sorted()

            // Deduplicate by title + folder
            if let existingIdx = items.firstIndex(where: {
                $0.kind == .note &&
                $0.title.caseInsensitiveCompare(finalTitle) == .orderedSame &&
                ($0.folderName ?? "").caseInsensitiveCompare(folderName ?? "") == .orderedSame
            }) {
                recordManualSnapshot(for: items[existingIdx], source: "Pre-Import")
                items[existingIdx].notesMarkdown = rewriteResult
                items[existingIdx].tags = Array(Set(items[existingIdx].tags).union(sortedTags)).sorted()
                items[existingIdx].updatedAt = Date()
                updatedNotes += 1
            } else {
                let note = DocItem(
                    title: finalTitle,
                    subtitle: "",
                    kind: .note,
                    category: parsed.category ?? .other,
                    urlString: nil,
                    code: "",
                    language: "markdown",
                    notesMarkdown: rewriteResult,
                    tags: sortedTags,
                    folderName: folderName,
                    isFavorite: false
                )
                items.insert(note, at: 0)
                importedNotes += 1
            }
        }

        customFolders.sort { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        saveCustomFolders()
        save()
        graphRevision += 1

        var parts: [String] = []
        if importedNotes > 0 { parts.append("\(importedNotes) notes") }
        if updatedNotes > 0 { parts.append("\(updatedNotes) updated") }
        if !importedFolders.isEmpty { parts.append("\(importedFolders.count) folders") }
        if importedImagesCount > 0 { parts.append("\(importedImagesCount) images") }
        showToast("Imported " + (parts.isEmpty ? "vault" : parts.joined(separator: ", ")))
    }

    private func stripNotionUUIDSuffix(_ name: String) -> String {
        // Notion exports append a space + 32 lowercase hex chars, e.g. "API Guide 1a2b3c4d5e6f7a8b9c0d1e2f3a4b5c6d"
        let pattern = #"\s+[0-9a-fA-F]{32}$"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return name }
        let range = NSRange(name.startIndex..., in: name)
        return regex.stringByReplacingMatches(in: name, range: range, withTemplate: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func parseMarkdownFrontmatter(_ raw: String) -> (title: String?, tags: [String], category: DocCategory?, body: String) {
        let normalized = raw.replacingOccurrences(of: "\r\n", with: "\n")
        guard normalized.hasPrefix("---\n") else {
            return (nil, [], nil, normalized)
        }
        let lines = normalized.components(separatedBy: "\n")
        var endIndex: Int? = nil
        for i in 1..<lines.count {
            if lines[i].trimmingCharacters(in: .whitespaces) == "---" {
                endIndex = i
                break
            }
        }
        guard let closeIdx = endIndex else {
            return (nil, [], nil, normalized)
        }

        let fmLines = Array(lines[1..<closeIdx])
        let body = lines[(closeIdx + 1)...].joined(separator: "\n")
            .trimmingCharacters(in: CharacterSet(charactersIn: "\n"))

        var title: String? = nil
        var tags: [String] = []
        var category: DocCategory? = nil
        var inTagsList = false

        for line in fmLines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if inTagsList {
                if trimmed.hasPrefix("- ") {
                    let t = trimmed.dropFirst(2)
                        .trimmingCharacters(in: CharacterSet(charactersIn: " \"'#"))
                        .lowercased()
                    if !t.isEmpty { tags.append(t) }
                    continue
                } else if !trimmed.isEmpty {
                    inTagsList = false
                }
            }
            if trimmed.lowercased().hasPrefix("title:") {
                let v = trimmed.dropFirst(6).trimmingCharacters(in: CharacterSet(charactersIn: " \"'"))
                if !v.isEmpty { title = v }
            } else if trimmed.lowercased().hasPrefix("category:") {
                let v = trimmed.dropFirst(9).trimmingCharacters(in: CharacterSet(charactersIn: " \"'")).lowercased()
                category = DocCategory.allCases.first { $0.rawValue.lowercased() == v }
            } else if trimmed.lowercased().hasPrefix("tags:") {
                let rest = trimmed.dropFirst(5).trimmingCharacters(in: .whitespaces)
                if rest.isEmpty {
                    inTagsList = true
                } else {
                    let cleaned = rest.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
                    let parts = cleaned.split(separator: ",").map {
                        $0.trimmingCharacters(in: CharacterSet(charactersIn: " \"'#")).lowercased()
                    }.filter { !$0.isEmpty }
                    tags.append(contentsOf: parts)
                }
            }
        }
        return (title, tags, category, body)
    }

    private func extractInlineHashtags(from markdown: String) -> [String] {
        var result: [String] = []
        var inCodeFence = false
        guard let regex = try? NSRegularExpression(pattern: #"(?:^|\s)#([a-zA-Z][a-zA-Z0-9_\-/]{1,28})"#) else {
            return []
        }
        for line in markdown.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") {
                inCodeFence.toggle()
                continue
            }
            if inCodeFence || trimmed.hasPrefix("#") { continue }
            let ns = line as NSString
            let matches = regex.matches(in: line, range: NSRange(location: 0, length: ns.length))
            for m in matches where m.numberOfRanges > 1 {
                let tag = ns.substring(with: m.range(at: 1)).lowercased()
                if !result.contains(tag) { result.append(tag) }
            }
        }
        return result
    }

    private func rewriteImportedMarkdown(
        _ markdown: String,
        mdFileURL: URL,
        vaultRoot: URL,
        imageByRelativePath: [String: URL],
        imageByBasename: [String: URL],
        copiedImages: inout [URL: String]
    ) -> String {
        var text = markdown

        func copyImageIfFound(refPath: String) -> String? {
            let decoded = refPath.removingPercentEncoding ?? refPath
            let clean = decoded.trimmingCharacters(in: .whitespacesAndNewlines)
            if clean.hasPrefix("http://") || clean.hasPrefix("https://") || clean.hasPrefix("attachment://") {
                return nil
            }
            let relativeCandidate = mdFileURL.deletingLastPathComponent().appendingPathComponent(clean).standardizedFileURL
            var foundURL: URL? = nil
            if fileManager.fileExists(atPath: relativeCandidate.path) {
                foundURL = relativeCandidate
            } else if let byRel = imageByRelativePath[clean.lowercased()] {
                foundURL = byRel
            } else {
                let base = URL(fileURLWithPath: clean).lastPathComponent.lowercased()
                foundURL = imageByBasename[base]
            }
            guard let srcURL = foundURL else { return nil }
            if let existingName = copiedImages[srcURL] {
                return existingName
            }
            let ext = srcURL.pathExtension.isEmpty ? "png" : srcURL.pathExtension.lowercased()
            let baseName = srcURL.deletingPathExtension().lastPathComponent
                .replacingOccurrences(of: " ", with: "-")
            let uniqueName = "\(baseName)-\(UUID().uuidString.prefix(6)).\(ext)"
            let destURL = attachmentsDir.appendingPathComponent(uniqueName)
            do {
                try fileManager.copyItem(at: srcURL, to: destURL)
                copiedImages[srcURL] = uniqueName
                return uniqueName
            } catch {
                return nil
            }
        }

        // 1. Obsidian image embeds: ![[image.png]] or ![[folder/image.png|400]]
        if let embedRegex = try? NSRegularExpression(pattern: #"!\[\[([^\]]+)\]\]"#) {
            let ns = text as NSString
            let matches = embedRegex.matches(in: text, range: NSRange(location: 0, length: ns.length)).reversed()
            for m in matches where m.numberOfRanges > 1 {
                let inner = ns.substring(with: m.range(at: 1))
                let target = inner.components(separatedBy: "|").first ?? inner
                if let attached = copyImageIfFound(refPath: target) {
                    let alt = URL(fileURLWithPath: target).deletingPathExtension().lastPathComponent
                    if let r = Range(m.range, in: text) {
                        text.replaceSubrange(r, with: "![\(alt)](attachment://\(attached))")
                    }
                }
            }
        }

        // 2. Standard Markdown images: ![alt](path/to/img.png)
        if let imgRegex = try? NSRegularExpression(pattern: #"!\[([^\]]*)\]\(([^)]+)\)"#) {
            let ns = text as NSString
            let matches = imgRegex.matches(in: text, range: NSRange(location: 0, length: ns.length)).reversed()
            for m in matches where m.numberOfRanges > 2 {
                let alt = ns.substring(with: m.range(at: 1))
                let target = ns.substring(with: m.range(at: 2))
                if let attached = copyImageIfFound(refPath: target) {
                    if let r = Range(m.range, in: text) {
                        text.replaceSubrange(r, with: "![\(alt)](attachment://\(attached))")
                    }
                }
            }
        }

        // 3. Notion / relative Markdown note links: [Title](Some%20Note%20<hex>.md) -> [[Title]]
        if let mdLinkRegex = try? NSRegularExpression(pattern: #"(?<!!)\[([^\]]+)\]\(([^)]+\.md)\)"#) {
            let ns = text as NSString
            let matches = mdLinkRegex.matches(in: text, range: NSRange(location: 0, length: ns.length)).reversed()
            for m in matches where m.numberOfRanges > 2 {
                let label = ns.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
                let target = ns.substring(with: m.range(at: 2))
                if !target.hasPrefix("http://") && !target.hasPrefix("https://") {
                    let decodedTarget = (target.removingPercentEncoding ?? target)
                    let stem = stripNotionUUIDSuffix(URL(fileURLWithPath: decodedTarget).deletingPathExtension().lastPathComponent)
                    let wikiTitle = stem.isEmpty ? label : stem
                    if let r = Range(m.range, in: text) {
                        text.replaceSubrange(r, with: "[[\(wikiTitle)]]")
                    }
                }
            }
        }

        return text
    }

    // MARK: - Reset Workspace (Start Fresh)

    func resetWorkspaceToEmpty() {
        items = []
        learningPaths = []
        localFolders = []
        localFiles = []
        customFolders = []
        blueprints = []
        tasks = []
        meetings = []
        knowledgeLinks = []
        mcpFindings = []
        versionHistory = [:]
        openTabs = []
        activeTabID = nil
        secondaryTab = nil

        let freshBoard = SpatialCanvasBoard(title: "Architecture Canvas")
        canvasBoards = [freshBoard]
        activeCanvasID = freshBoard.id

        save()
        saveLearningPaths()
        saveLocalFolders()
        saveCustomFolders()
        saveBlueprints()
        saveCanvasBoard()
        saveKnowledgeGraph()
        saveVersionHistory()
        savePlanner()

        graphRevision += 1
        showToast("Workspace cleared — ready for a fresh start!")
    }

    // MARK: - Repo Architecture Scanner (Archify-inspired Codebase Diagnosis)

    func scanLocalRepoArchitecture() {
        let panel = NSOpenPanel()
        panel.title = "Select Local Repository to Scan & Diagnose"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let folderURL = panel.url else { return }

        showToast("Scanning \(folderURL.lastPathComponent) architecture...")
        Task.detached(priority: .userInitiated) {
            let report = RepoArchitectureScannerService.scan(folderURL: folderURL)
            let artifacts = RepoArchitectureScannerService.buildArtifacts(from: report)
            await MainActor.run {
                self.createFolder(named: "Architecture")
                self.items.insert(artifacts.doc, at: 0)
                self.save()
                self.canvasBoards.append(artifacts.board)
                self.activeCanvasID = artifacts.board.id
                self.saveCanvasBoard()
                self.blueprints.insert(artifacts.blueprint, at: 0)
                self.saveBlueprints()
                self.graphRevision += 1
                self.openInTab(artifacts.doc)
                self.showToast("Scanned \(report.modules.count) modules • Created Doc, Canvas & Blueprint")
            }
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
