import Foundation

/// Developer/demo hooks driven by environment variables. Inactive in normal use.
///
/// - `AEGISDOCS_DATA_DIR=/path`   use an isolated data folder (never touches the real library)
/// - `AEGISDOCS_DEMO=1`           seed demo docs, work items and a drifting doc when the library is empty
/// - `AEGISDOCS_DEMO_REPO=/path`  repository to map in Architecture and to pin drift docs against
/// - `AEGISDOCS_START_SPACE=…`    open a screen on launch (home, ask, library, workItems, databases, architecture, heal, insights)
@MainActor
enum DemoMode {
    private static var env: [String: String] { ProcessInfo.processInfo.environment }

    static var startSpace: WorkspaceSpace? {
        guard let raw = env["AEGISDOCS_START_SPACE"]?.lowercased() else { return nil }
        return WorkspaceSpace.allCases.first { String(describing: $0).lowercased() == raw }
    }

    /// Seeds only when demo mode is on, an isolated data dir is set, and the library is empty.
    static func prepare(store: DocStore) {
        guard env["AEGISDOCS_DEMO"] == "1", env["AEGISDOCS_DATA_DIR"]?.isEmpty == false, store.items.isEmpty else { return }
        store.loadDemoWorkspace()

        let repo = env["AEGISDOCS_DEMO_REPO"].flatMap { FileManager.default.fileExists(atPath: $0) ? $0 : nil }
        if let repo {
            UserDefaults.standard.set(repo, forKey: "KOS.arch.recentRepos")
            seedRepoDocs(store: store, repo: repo)
        }
        seedWorkItems(repo: repo.map { ($0 as NSString).lastPathComponent })
        Task { await KnowledgeOS.shared.runEval() }
    }

    private static func git(_ args: [String], in dir: String) -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        p.arguments = ["-C", dir] + args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = Pipe()
        guard (try? p.run()) != nil else { return "" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    private static func seedRepoDocs(store: DocStore, repo: String) {
        let docStore = (repo as NSString).appendingPathComponent("Sources/AegisDocs/Store/DocStore.swift")
        let vault = (repo as NSString).appendingPathComponent("Sources/AegisDocs/Services/KnowledgeOS/MarkdownVault.swift")
        // Pin to the oldest commit that touched the file, so the doc is genuinely behind the code.
        let oldDocStoreCommit = git(["log", "--format=%h", "--", docStore], in: repo).components(separatedBy: "\n").last ?? ""

        let docs: [DocItem] = [
            DocItem(title: "DocStore Persistence", subtitle: "How the library is loaded and saved",
                    kind: .note, category: .swift,
                    notesMarkdown: """
                    # DocStore Persistence

                    `DocStore` loads `library.json` on launch and writes it back on every change. When iCloud Drive sync is on, the file lives in iCloud.

                    ## Loading
                    If the file is missing, an empty library is created and saved.

                    ## Saving
                    Every edit calls `save()`, which writes the whole library atomically. See [[Markdown Vault Sync]] and [[Version Histry]].
                    """,
                    tags: ["storage", "aegisdocs"], folderName: "Architecture", docStatus: .active,
                    sourceFilePath: docStore, sourceGitCommit: oldDocStoreCommit.isEmpty ? "0000000" : oldDocStoreCommit),
            DocItem(title: "Markdown Vault Sync", subtitle: "Two-way Obsidian-compatible mirror",
                    kind: .note, category: .swift,
                    notesMarkdown: """
                    # Markdown Vault Sync

                    Every doc is mirrored as a Markdown file with YAML frontmatter. Files edited in Obsidian are imported back when they are newer than the doc.

                    The importer never overwrites newer in-app edits. It relies on docstore persistence for saving and keeps version history for every change.
                    """,
                    tags: ["vault", "aegisdocs"], folderName: "Architecture", docStatus: .active,
                    sourceFilePath: vault, sourceGitCommit: git(["log", "-n", "1", "--format=%h", "--", vault], in: repo)),
            DocItem(title: "Version History", subtitle: "Snapshots and rollback",
                    kind: .note, category: .swift,
                    notesMarkdown: "# Version History\n\nEach meaningful edit records a snapshot that can be compared and restored. Automated heal fixes use the same snapshots so they are reversible.",
                    tags: ["history", "aegisdocs"], folderName: "Architecture", docStatus: .done),
            DocItem(title: "Release Checklist", subtitle: "Shipping a signed DMG",
                    kind: .note, category: .devops,
                    notesMarkdown: "# Release Checklist\n\n1. `swift test`\n2. `./scripts/package_dmg.sh` (signs, notarizes, staples)\n3. Verify with `spctl -a -vv /Applications/AegisDocs.app`\n4. Update the README results table.",
                    tags: ["release"], folderName: "Runbooks", docStatus: .active),
            DocItem(title: "Shipping a DMG", subtitle: "Signing and notarization notes",
                    kind: .note, category: .devops,
                    notesMarkdown: "# Release Checklist\n\n1. `swift test`\n2. `./scripts/package_dmg.sh` (signs, notarizes, staples)\n3. Verify with `spctl -a -vv /Applications/AegisDocs.app`\n4. Update the README results table.",
                    tags: ["release"], folderName: "Runbooks", docStatus: .draft)
        ]
        for d in docs { store.add(d, openImmediately: false) }
    }

    private static func seedWorkItems(repo: String?) {
        let kos = KnowledgeOS.shared
        guard kos.workItems.isEmpty else { return }
        let prd = WorkItem(type: .prd, title: "Agent work loop over MCP", body: "Coding agents in the IDE should claim ready tasks, pull grounded context, and report progress and lessons back.",
                           status: .specd, priority: "P1", repo: repo,
                           acceptanceCriteria: ["next_task claims the most urgent Ready task", "get_task_context includes relevant docs and lessons", "report_progress can save a lesson"],
                           log: [WorkLogEntry(source: "app", message: "Created")])
        var items: [WorkItem] = [
            prd,
            WorkItem(type: .task, title: "Cache query embeddings", status: .ready, priority: "P2", repo: repo,
                     acceptanceCriteria: ["second identical search skips embedding", "cache invalidates when provider changes"], parentID: prd.id, source: "ai"),
            WorkItem(type: .task, title: "Incremental index update on save", status: .running, priority: "P1", repo: repo,
                     acceptanceCriteria: ["saving a doc re-embeds only its chunks"], parentID: prd.id,
                     log: [WorkLogEntry(source: "mcp", message: "Claimed by claude-code", status: "running")], source: "ai"),
            WorkItem(type: .bug, title: "Search crashes on empty query", body: "Pressing Enter in Ask Library with only spaces.", status: .review, priority: "P0", repo: repo,
                     acceptanceCriteria: ["empty query returns no results", "no crash"],
                     log: [WorkLogEntry(source: "mcp", message: "Fixed guard and added test", status: "review", testsPassed: true)], source: "mcp"),
            WorkItem(type: .idea, title: "Symbol-level drift detection", body: "Flag docs when a function signature they mention changes, not just the file.", status: .inbox, priority: "P3", repo: repo),
            WorkItem(type: .task, title: "README results table with Voyage embeddings", status: .done, priority: "P2", repo: repo)
        ]
        items[1].createdAt = Date().addingTimeInterval(-3600)
        kos.workItems = items
        kos.saveWorkItems()
    }
}
