import Foundation
import Observation

enum AutoPilotOrbKind: String, Codable, CaseIterable, Identifiable {
    case selfHealingLinker = "Self-Healing Linker"
    case liveSourceSync = "Online & Snippet Sync"
    case dailyDigest = "Daily Knowledge Digest"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .selfHealingLinker: return "link.badge.plus"
        case .liveSourceSync: return "arrow.triangle.2.circlepath.icloud"
        case .dailyDigest: return "sun.horizon"
        }
    }

    var description: String {
        switch self {
        case .selfHealingLinker: return "Automatically converts Unlinked Mentions into [[WikiLinks]] and runs semantic Auto-Link."
        case .liveSourceSync: return "Refreshes Online Docs (HTML→MD), syncs pinned Code Snippets, and re-indexes Local Folders."
        case .dailyDigest: return "Appends a crisp daily digest of recent updates, Library Health, and MCP Blackboard findings to Today's Daily Note."
        }
    }
}

struct OrbConfig: Identifiable, Codable, Hashable {
    var id: String { kind.rawValue }
    var kind: AutoPilotOrbKind
    var isEnabled: Bool
    var intervalHours: Int
    var lastRunAt: Date?
    var lastSummary: String
}

/// Noura-inspired Scheduled "Orbs" — Autonomous background maintenance agents for your Living Library.
@Observable
@MainActor
final class AutoPilotOrbsService {
    var orbs: [OrbConfig] = []
    var isRunningAny: Bool = false
    private var timer: Timer?

    init() {
        load()
    }

    private func load() {
        if let data = UserDefaults.standard.data(forKey: "AegisDocs.autopilotOrbs"),
           let decoded = try? JSONDecoder().decode([OrbConfig].self, from: data),
           !decoded.isEmpty {
            orbs = decoded
            return
        }
        orbs = [
            OrbConfig(kind: .selfHealingLinker, isEnabled: true, intervalHours: 6, lastRunAt: nil, lastSummary: "Ready"),
            OrbConfig(kind: .liveSourceSync, isEnabled: false, intervalHours: 12, lastRunAt: nil, lastSummary: "Ready"),
            OrbConfig(kind: .dailyDigest, isEnabled: false, intervalHours: 24, lastRunAt: nil, lastSummary: "Ready")
        ]
    }

    func save() {
        if let data = try? JSONEncoder().encode(orbs) {
            UserDefaults.standard.set(data, forKey: "AegisDocs.autopilotOrbs")
        }
    }

    func toggleOrb(_ kind: AutoPilotOrbKind) {
        guard let idx = orbs.firstIndex(where: { $0.kind == kind }) else { return }
        orbs[idx].isEnabled.toggle()
        save()
    }

    func startScheduler(store: DocStore) {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 900, repeats: true) { [weak self, weak store] _ in
            Task { @MainActor [weak self, weak store] in
                guard let self, let store else { return }
                await self.runDueOrbs(store: store)
            }
        }
    }

    func runDueOrbs(store: DocStore) async {
        let now = Date()
        for orb in orbs where orb.isEnabled {
            let intervalSec = TimeInterval(max(1, orb.intervalHours) * 3600)
            if orb.lastRunAt == nil || now.timeIntervalSince(orb.lastRunAt!) >= intervalSec {
                await runOrb(orb.kind, store: store)
            }
        }
    }

    func runOrb(_ kind: AutoPilotOrbKind, store: DocStore) async {
        guard let idx = orbs.firstIndex(where: { $0.kind == kind }) else { return }
        isRunningAny = true
        defer { isRunningAny = false }

        let summary: String
        switch kind {
        case .selfHealingLinker:
            let snapshot = store.buildGraphSnapshot(includeSharedTags: false)
            var linkedMentions = 0
            for doc in store.items.prefix(40) {
                let mentions = LivingLibraryEngine.findUnlinkedMentions(for: doc, in: snapshot)
                for m in mentions.prefix(3) {
                    store.linkUnlinkedMention(m)
                    linkedMentions += 1
                }
            }
            store.autoLinkHighConfidenceSuggestions()
            summary = "Linked \(linkedMentions) mention(s) & ran semantic Auto-Link."

        case .liveSourceSync:
            store.scanLocalFolders()
            var updatedCount = 0
            for doc in store.items where doc.kind == .snippet && doc.sourceFilePath != nil {
                let (u, r) = LiveSyncEngine.syncSnippetFromSource(doc)
                if r.changed { store.update(u); updatedCount += 1 }
            }
            for doc in store.items.filter({ $0.kind == .url && $0.validURL != nil }).prefix(10) {
                let (u, r) = await LiveSyncEngine.syncOnlineDoc(doc)
                if r.changed { store.update(u); updatedCount += 1 }
            }
            store.graphRevision += 1
            summary = "Synced local folders, snippets & online docs (\(updatedCount) updated)."

        case .dailyDigest:
            let snapshot = store.buildGraphSnapshot(includeSharedTags: false)
            let health = LivingLibraryEngine.evaluateHealth(items: store.items, snapshot: snapshot, checkGit: false)
            let recentTitles = store.items.sorted { $0.updatedAt > $1.updatedAt }.prefix(5).map { "- [[\($0.title)]]" }.joined(separator: "\n")
            let digestBlock = """

            ## Auto-Pilot Digest (\(Date().formatted(date: .abbreviated, time: .shortened)))
            - **Library Health:** \(health.healthScore)% (\(health.connectedDocs)/\(health.totalDocs) connected)
            - **MCP Blackboard Findings:** \(store.mcpFindings.count)
            \(recentTitles.isEmpty ? "" : "\n**Recently Updated:**\n\(recentTitles)")
            """
            store.openOrCreateDailyNote()
            if let activeID = store.activeTab?.itemID,
               var daily = store.items.first(where: { $0.id == activeID }) {
                daily.notesMarkdown += "\n" + digestBlock
                store.update(daily)
            }
            summary = "Appended digest (Health \(health.healthScore)%) to Today's Daily Note."
        }

        orbs[idx].lastRunAt = Date()
        orbs[idx].lastSummary = summary
        save()
        store.showToast("Orb '\(kind.rawValue)': \(summary)")
    }
}
