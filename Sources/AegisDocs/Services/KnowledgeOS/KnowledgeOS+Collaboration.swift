import Foundation

enum CollaborationMode: String, CaseIterable, Identifiable {
    case off = "Off"
    case git = "Git (GitHub, GitLab…)"
    case sharedFolder = "Shared folder (iCloud, Dropbox…)"
    var id: String { rawValue }

    var explanation: String {
        switch self {
        case .off: return "Only you use this library."
        case .git: return "The vault is a git repo. AegisDocs commits, pulls and pushes for you; teammates clone the same repo. Full history, no server of your own."
        case .sharedFolder: return "Point the vault at a folder shared via iCloud Drive, Dropbox or Google Drive. The sync service moves files; AegisDocs merges them."
        }
    }
}

/// Serverless collaboration: the Markdown vault is the shared source of truth, synced by git or a shared folder.
extension KnowledgeOS {
    /// Sync every minute while collaboration is on (in addition to the 10-minute maintenance tick).
    func startSyncLoop() {
        syncTask?.cancel()
        syncTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            while !Task.isCancelled {
                if let self, self.collabMode != .off, self.autoSync { await self.syncNow() }
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }

    var syncDescription: String {
        guard collabMode != .off else { return "Not shared" }
        if isSyncing { return "Syncing…" }
        guard let last = lastSyncAt else { return syncStatus.isEmpty ? "Not synced yet" : syncStatus }
        return syncFailed ? syncStatus : "Synced \(last.kosRelative)"
    }

    /// Turns collaboration on: makes sure the vault exists and (for git) is a repo with the remote.
    func enableCollaboration(_ mode: CollaborationMode) async {
        collabMode = mode
        vaultEnabled = true
        guard mode == .git, let root = vaultURL else {
            if mode == .sharedFolder { log("folder.badge.person.crop", "collab", "Shared-folder collaboration on: \(vaultURL?.path ?? "")") }
            await syncNow()
            return
        }
        exportVaultBlocking()
        let remote = gitRemoteURL
        let err = await Task.detached { GitSync.prepare(root, remote: remote) }.value
        if let err { syncStatus = err; syncFailed = true; return }
        log("arrow.triangle.branch", "collab", "Git collaboration on\(remote.isEmpty ? " (local repo, no remote yet)" : " with \(remote)")")
        await syncNow()
    }

    func syncNow() async {
        guard collabMode != .off, !isSyncing, let store, !store.libraryLoadFailed, let root = vaultURL else { return }
        isSyncing = true
        defer { isSyncing = false }
        let t0 = Date()

        switch collabMode {
        case .off:
            return
        case .sharedFolder:
            // The sync provider moves the files; we merge them both ways.
            let changes = importFromVault()
            exportVaultBlocking()
            lastSyncAt = Date()
            syncFailed = false
            syncStatus = changes > 0 ? "Merged \(changes) change\(changes == 1 ? "" : "s")" : "Up to date"
        case .git:
            exportVaultBlocking()
            let author = authorName
            let host = Host.current().localizedName ?? "Mac"
            if !GitSync.isRepo(root) {
                let remote = gitRemoteURL
                if let err = await Task.detached(operation: { GitSync.prepare(root, remote: remote) }).value {
                    syncStatus = err; syncFailed = true; return
                }
            }
            let outcome = await Task.detached { GitSync.sync(root, author: author, hostLabel: host) }.value
            // Their side of each conflict becomes a reviewable proposal; our version stays in the file.
            for c in outcome.conflicts {
                let parsed = MarkdownVault.parse(c.theirs)
                guard let idStr = parsed.meta["aegis_id"], let id = UUID(uuidString: idStr),
                      let current = store.items.first(where: { $0.id == id }) else { continue }
                proposals.append(HealProposal(
                    kind: .conflict, strategy: .replaceAll, docID: id, docTitle: current.title,
                    summary: "A teammate also edited \"\(current.title)\"",
                    detail: "Both of you changed this doc. Your version is kept; Apply switches to theirs. Both versions stay in git history.",
                    before: current.notesMarkdown, after: parsed.body, confidence: 0.5, isSafe: false, source: "git"))
            }
            if !outcome.conflicts.isEmpty { trimAndSaveQueue() }
            let changes = importFromVault()
            if changes > 0 {
                // New ids / moved files from the import: commit them right away so teammates converge.
                exportVaultBlocking()
                _ = await Task.detached { GitSync.sync(root, author: author, hostLabel: host) }.value
            }
            syncFailed = outcome.error != nil
            syncStatus = outcome.summary
            if outcome.error == nil { lastSyncAt = Date() }
            if outcome.pulled || !outcome.conflicts.isEmpty || outcome.error != nil {
                log(outcome.error == nil ? "arrow.triangle.2.circlepath" : "exclamationmark.triangle", "sync", outcome.summary)
            }
        }
        track(TelemetryEvent(kind: "sync", name: collabMode == .git ? "git" : "shared-folder",
                             latencyMs: Date().timeIntervalSince(t0) * 1000, ok: !syncFailed, detail: syncStatus))
    }
}
