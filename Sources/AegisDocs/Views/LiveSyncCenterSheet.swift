import AppKit
import SwiftUI

enum LiveSyncTab: String, CaseIterable, Identifiable {
    case cloud = "Cloud & Macs"
    case onlineDocs = "Online Docs"
    case snippets = "Code Snippets"
    case localDocs = "Local Folders"

    var id: String { rawValue }
}

/// Unified Live Sync Center:
/// Sync across Macs (iCloud / Google Drive / Custom Cloud Folder),
/// Online Documentation (URL -> Markdown with change detection),
/// Code Snippets (Sync from Source File + VS Code/Cursor export),
/// and Local .md Docs Folders.
struct LiveSyncCenterSheet: View {
    @Environment(DocStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var selectedTab: LiveSyncTab = .cloud
    @State private var isSyncing: Bool = false
    @State private var resultsByID: [UUID: LiveSyncItemResult] = [:]

    private var onlineDocs: [DocItem] {
        store.items.filter { $0.kind == .url && $0.validURL != nil }
    }

    private var snippetDocs: [DocItem] {
        store.items.filter { $0.kind == .snippet }
    }

    var body: some View {
        VStack(spacing: 0) {
            AegisPageHeader(
                title: "Live Sync Center",
                subtitle: "Active Cloud: \(store.activeSyncBackendName) • Sync Online Docs, Snippets & Local Folders"
            ) {
                Button {
                    Task { await syncEverythingNow() }
                } label: {
                    if isSyncing {
                        ProgressView().controlSize(.small)
                    } else {
                        Label("Sync All Now", systemImage: "arrow.triangle.2.circlepath")
                    }
                }
                .buttonStyle(AegisPrimaryButtonStyle())
                .disabled(isSyncing)

                Button("Close") { dismiss() }
                    .buttonStyle(AegisSecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
            }

            HStack(spacing: 8) {
                ForEach(LiveSyncTab.allCases) { tab in
                    AegisFilterPillButton(
                        title: tab.rawValue,
                        count: countFor(tab),
                        isSelected: selectedTab == tab
                    ) {
                        selectedTab = tab
                    }
                }
                Spacer()
            }
            .padding(.horizontal, AegisDS.topBarHorizontal)
            .padding(.vertical, 12)
            .background(Color(nsColor: .windowBackgroundColor))

            Divider().opacity(0.45)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    switch selectedTab {
                    case .cloud:
                        cloudSyncTab
                    case .onlineDocs:
                        onlineDocsTab
                    case .snippets:
                        snippetsSyncTab
                    case .localDocs:
                        localDocsSyncTab
                    }
                }
                .padding(24)
            }
        }
        .frame(width: 840, height: 610)
    }

    private func countFor(_ tab: LiveSyncTab) -> Int? {
        switch tab {
        case .cloud: return nil
        case .onlineDocs: return onlineDocs.count
        case .snippets: return snippetDocs.count
        case .localDocs: return store.localFolders.count
        }
    }

    // MARK: - Tab 1: Multi-Mac Cloud Sync (iCloud Drive / Google Drive / Dropbox)

    private var cloudSyncTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Current Status Card
            HStack(spacing: 14) {
                Image(systemName: store.activeSyncBackendName == "Local Mac Only" ? "laptopcomputer" : "checkmark.icloud.fill")
                    .font(.system(size: 32))
                    .foregroundStyle(store.activeSyncBackendName == "Local Mac Only" ? Color.secondary : Color.green)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Active Storage: \(store.activeSyncBackendName)")
                        .font(.headline)
                    Text(store.appSupportDir.path)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer()
                Button("Reveal Folder") {
                    NSWorkspace.shared.activateFileViewerSelecting([store.appSupportDir])
                }
                .buttonStyle(AegisSecondaryButtonStyle())
            }
            .padding(16)
            .background(AegisDS.cardFill)
            .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
            .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))

            Text("MULTI-MAC SYNC PROVIDERS")
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)

            // 1. iCloud Drive
            syncProviderRow(
                icon: "icloud.fill",
                color: .blue,
                title: "iCloud Drive (Recommended for same Apple ID)",
                subtitle: "Automatically syncs notes, graphs, blueprints, canvases, attachments & MCP data across all your Macs.",
                isActive: store.customSyncFolderPath == nil && store.isICloudSyncEnabled,
                actionTitle: (store.customSyncFolderPath == nil && store.isICloudSyncEnabled) ? "Active" : "Use iCloud Drive"
            ) {
                store.customSyncFolderPath = nil
                store.setICloudSync(enabled: true)
            }

            // 2. Google Drive (Auto-detected or Folder Picker)
            syncProviderRow(
                icon: "externaldrive.badge.icloud",
                color: .green,
                title: "Google Drive (Great for cross-Apple-ID or Work Macs)",
                subtitle: store.detectedGoogleDriveAegisDir != nil
                    ? "Detected Google Drive on this Mac: \(store.detectedGoogleDriveAegisDir!.path)"
                    : "Choose your local Google Drive folder (via Google Drive for Desktop) to sync seamlessly.",
                isActive: store.activeSyncBackendName == "Google Drive",
                actionTitle: store.activeSyncBackendName == "Google Drive" ? "Active" : (store.detectedGoogleDriveAegisDir != nil ? "Connect Google Drive" : "Select Folder...")
            ) {
                if let gdrive = store.detectedGoogleDriveAegisDir {
                    store.setCustomSyncFolder(gdrive)
                } else {
                    store.chooseCustomCloudSyncFolder()
                }
            }

            // 3. Dropbox / OneDrive / Git Folder
            syncProviderRow(
                icon: "folder.badge.gearshape",
                color: AegisDS.accent,
                title: "Custom Cloud Folder (Dropbox, OneDrive, or Git Repo)",
                subtitle: "Store your entire AegisDocs library in any synced folder on disk — install AegisDocs on another Mac and point to the same folder.",
                isActive: store.customSyncFolderPath != nil && store.activeSyncBackendName != "Google Drive",
                actionTitle: "Choose Folder..."
            ) {
                store.chooseCustomCloudSyncFolder()
            }
        }
    }

    private func syncProviderRow(
        icon: String,
        color: Color,
        title: String,
        subtitle: String,
        isActive: Bool,
        actionTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(color)
                .frame(width: 34, height: 34)
                .background(color.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 9))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.callout.weight(.semibold))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if isActive {
                Label("Connected", systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.green)
            } else {
                Button(actionTitle, action: action)
                    .buttonStyle(AegisSecondaryButtonStyle())
            }
        }
        .padding(14)
        .background(AegisDS.cardFill)
        .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
        .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(isActive ? Color.green.opacity(0.45) : AegisDS.cardBorder, lineWidth: 1))
    }

    // MARK: - Tab 2: Online Documentation Sync

    private var onlineDocsTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Fetch live web documentation into clean offline Markdown with SHA-256 change detection and automatic Version History.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    Task { await syncAllOnlineDocs() }
                } label: {
                    Label("Sync Online Docs", systemImage: "globe")
                }
                .buttonStyle(AegisPrimaryButtonStyle())
                .disabled(isSyncing || onlineDocs.isEmpty)
            }

            if onlineDocs.isEmpty {
                emptySyncState(icon: "globe", text: "No URL / Online Docs in your Library yet. Add any web documentation URL to enable live online sync.")
            } else {
                ForEach(onlineDocs) { doc in
                    let res = resultsByID[doc.id]
                    HStack(spacing: 12) {
                        Image(systemName: "globe")
                            .foregroundStyle(.blue)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(doc.title)
                                .font(.callout.weight(.semibold))
                                .lineLimit(1)
                            Text(res?.detail ?? doc.urlString ?? "")
                                .font(.caption)
                                .foregroundStyle(res?.status == "Error" ? .red : .secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        if let res {
                            statusPill(res.status)
                        } else if let synced = doc.lastSyncedAt {
                            Text("Synced \(synced.formatted(.relative(presentation: .named)))")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Button("Sync") {
                            Task { await syncSingleOnlineDoc(doc) }
                        }
                        .buttonStyle(AegisSecondaryButtonStyle())
                        .disabled(isSyncing)
                    }
                    .padding(12)
                    .background(AegisDS.cardFill)
                    .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
                    .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
                }
            }
        }
    }

    // MARK: - Tab 3: Code Snippets Live Sync & IDE Export

    private var snippetsSyncTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Text("Pin snippets to local source files (supports `// @aegis-snippet: Title`) or export all snippets to VS Code / Cursor.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    let count = LiveSyncEngine.exportSnippetsToVSCode(items: store.items)
                    if count > 0 {
                        store.showToast("Exported \(count) snippet(s) for VS Code / Cursor")
                    } else {
                        store.showToast("No code snippets to export")
                    }
                } label: {
                    Label("Export VS Code", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(AegisSecondaryButtonStyle())

                Button {
                    syncAllSnippets()
                } label: {
                    Label("Sync Snippets", systemImage: "chevron.left.forwardslash.chevron.right")
                }
                .buttonStyle(AegisPrimaryButtonStyle())
                .disabled(snippetDocs.isEmpty)
            }

            if snippetDocs.isEmpty {
                emptySyncState(icon: "chevron.left.forwardslash.chevron.right", text: "No Code Snippets yet. Create a Snippet in Library and pin it to a local code file to keep it live-synced.")
            } else {
                ForEach(snippetDocs) { doc in
                    let res = resultsByID[doc.id]
                    HStack(spacing: 12) {
                        Image(systemName: "chevron.left.forwardslash.chevron.right")
                            .foregroundStyle(.purple)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(doc.title)
                                .font(.callout.weight(.semibold))
                                .lineLimit(1)
                            if let path = doc.sourceFilePath {
                                Text(res?.detail ?? "Pinned to \(URL(fileURLWithPath: path).lastPathComponent)")
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            } else {
                                Text("Standalone snippet (not pinned to a local code file)")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        Spacer()
                        if let res {
                            statusPill(res.status)
                        }
                        Button(doc.sourceFilePath == nil ? "Pin File..." : "Sync") {
                            if doc.sourceFilePath == nil {
                                pinSnippetToFile(doc)
                            } else {
                                syncSingleSnippet(doc)
                            }
                        }
                        .buttonStyle(AegisSecondaryButtonStyle())
                    }
                    .padding(12)
                    .background(AegisDS.cardFill)
                    .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
                    .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
                }
            }
        }
    }

    // MARK: - Tab 4: Local Docs Folders Sync

    private var localDocsSyncTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Linked local Markdown folders stay 2-way synced with your Knowledge Graph and Search.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    store.linkLocalFolderViaPanel()
                } label: {
                    Label("Link Folder", systemImage: "folder.badge.plus")
                }
                .buttonStyle(AegisSecondaryButtonStyle())

                Button {
                    store.scanLocalFolders()
                    store.graphRevision += 1
                    store.showToast("Re-indexed \(store.localFiles.count) local files")
                } label: {
                    Label("Re-Index All", systemImage: "arrow.clockwise")
                }
                .buttonStyle(AegisPrimaryButtonStyle())
            }

            if store.localFolders.isEmpty {
                emptySyncState(icon: "folder", text: "No local .md folders linked yet. Link any project's docs/ folder or Obsidian vault to sync it into AegisDocs.")
            } else {
                ForEach(store.localFolders) { folder in
                    let fileCount = store.localFiles.filter { $0.folderName == folder.name }.count
                    HStack(spacing: 12) {
                        Image(systemName: "folder.fill")
                            .foregroundStyle(AegisDS.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(folder.name)
                                .font(.callout.weight(.semibold))
                            Text("\(folder.path) • \(fileCount) file(s)")
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        statusPill("Synced")
                    }
                    .padding(12)
                    .background(AegisDS.cardFill)
                    .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
                    .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
                }
            }
        }
    }

    // MARK: - Sync Actions

    private func syncEverythingNow() async {
        isSyncing = true
        store.scanLocalFolders()
        syncAllSnippets()
        await syncAllOnlineDocs()
        store.graphRevision += 1
        isSyncing = false
        store.showToast("All sources synced (\(store.activeSyncBackendName))")
    }

    private func syncAllOnlineDocs() async {
        isSyncing = true
        for doc in onlineDocs {
            await syncSingleOnlineDoc(doc)
        }
        isSyncing = false
    }

    private func syncSingleOnlineDoc(_ doc: DocItem) async {
        let (updated, res) = await LiveSyncEngine.syncOnlineDoc(doc)
        if res.changed {
            store.update(updated)
        } else if let idx = store.items.firstIndex(where: { $0.id == doc.id }) {
            store.items[idx].lastSyncedAt = updated.lastSyncedAt
            store.items[idx].contentHash = updated.contentHash
            store.save()
        }
        resultsByID[doc.id] = res
    }

    private func syncAllSnippets() {
        for doc in snippetDocs where doc.sourceFilePath != nil {
            syncSingleSnippet(doc)
        }
    }

    private func syncSingleSnippet(_ doc: DocItem) {
        let (updated, res) = LiveSyncEngine.syncSnippetFromSource(doc)
        if res.changed {
            store.update(updated)
        }
        resultsByID[doc.id] = res
    }

    private func pinSnippetToFile(_ doc: DocItem) {
        let panel = NSOpenPanel()
        panel.title = "Pin Snippet '\(doc.title)' to Local Source File"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        var updated = doc
        updated.sourceFilePath = url.path
        let (synced, res) = LiveSyncEngine.syncSnippetFromSource(updated)
        store.update(synced)
        resultsByID[doc.id] = res
        store.showToast("Pinned & synced snippet from \(url.lastPathComponent)")
    }

    private func statusPill(_ status: String) -> some View {
        let color: Color = status == "Updated" ? .blue : (status == "Error" ? .red : .green)
        return Text(status)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.15))
            .foregroundStyle(color)
            .clipShape(Capsule())
    }

    private func emptySyncState(icon: String, text: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 32))
                .foregroundStyle(.tertiary)
            Text(text)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 44)
    }
}
