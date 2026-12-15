import Foundation
import SwiftUI

enum WorkItemType: String, Codable, CaseIterable, Identifiable {
    case idea, prd, bug, task
    var id: String { rawValue }
    var label: String {
        switch self {
        case .idea: return "Idea"
        case .prd: return "PRD"
        case .bug: return "Bug"
        case .task: return "Task"
        }
    }
    var icon: String {
        switch self {
        case .idea: return "lightbulb"
        case .prd: return "doc.richtext"
        case .bug: return "ladybug"
        case .task: return "checkmark.square"
        }
    }
    var tint: Color {
        switch self {
        case .idea: return .yellow
        case .prd: return .indigo
        case .bug: return .red
        case .task: return .blue
        }
    }
}

enum WorkItemStatus: String, Codable, CaseIterable, Identifiable {
    case inbox, specd, ready, running, review, done
    var id: String { rawValue }
    var label: String {
        switch self {
        case .inbox: return "Inbox"
        case .specd: return "Spec'd"
        case .ready: return "Ready"
        case .running: return "Running"
        case .review: return "In Review"
        case .done: return "Done"
        }
    }
    var tint: Color {
        switch self {
        case .inbox: return .secondary
        case .specd: return .purple
        case .ready: return .blue
        case .running: return .orange
        case .review: return .yellow
        case .done: return .green
        }
    }
}

struct WorkLogEntry: Codable, Hashable, Identifiable {
    var id: UUID = UUID()
    var date: Date = Date()
    var source: String          // app | mcp | ai
    var message: String
    var status: String? = nil
    var testsPassed: Bool? = nil
}

struct WorkItem: Codable, Hashable, Identifiable {
    var id: UUID = UUID()
    var type: WorkItemType
    var title: String
    var body: String = ""
    var status: WorkItemStatus = .inbox
    var priority: String = "P2"     // P0…P3
    var repo: String? = nil
    var module: String? = nil
    var acceptanceCriteria: [String] = []
    var linkedDocIDs: [UUID] = []
    var parentID: UUID? = nil
    var log: [WorkLogEntry] = []
    var source: String = "app"
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    var priorityRank: Int { Int(priority.dropFirst()) ?? 2 }

    var isReadyForAgent: Bool { status == .ready && (type == .task || type == .bug) }
}

enum WorkItemLogic {
    /// Picks the most urgent ready task/bug, optionally for one repo.
    static func nextTask(_ items: [WorkItem], repo: String? = nil) -> WorkItem? {
        items.filter { $0.isReadyForAgent && (repo == nil || $0.repo?.lowercased() == repo?.lowercased()) }
            .sorted { ($0.priorityRank, $0.createdAt) < ($1.priorityRank, $1.createdAt) }
            .first
    }

    /// Markdown rendering used for the vault mirror and the agent context pack.
    static func markdown(_ item: WorkItem, children: [WorkItem] = []) -> String {
        var md = "---\naegis_work_item: \(item.id.uuidString)\ntype: \(item.type.rawValue)\nstatus: \(item.status.rawValue)\npriority: \(item.priority)\n"
        if let r = item.repo { md += "repo: \"\(r)\"\n" }
        if let m = item.module { md += "module: \"\(m)\"\n" }
        md += "---\n\n# \(item.title)\n\n"
        if !item.body.isEmpty { md += item.body + "\n\n" }
        if !item.acceptanceCriteria.isEmpty {
            md += "## Acceptance criteria\n" + item.acceptanceCriteria.map { "- [ ] \($0)" }.joined(separator: "\n") + "\n\n"
        }
        if !children.isEmpty {
            md += "## Tasks\n" + children.map { "- [\($0.status == .done ? "x" : " ")] \($0.title) (\($0.status.label))" }.joined(separator: "\n") + "\n\n"
        }
        if !item.log.isEmpty {
            md += "## Log\n" + item.log.suffix(20).map { "- \(ISO8601DateFormatter().string(from: $0.date)) [\($0.source)] \($0.message)" }.joined(separator: "\n") + "\n"
        }
        return md
    }

    /// Parses an AI breakdown: lines like "- Title :: criterion; criterion".
    static func parseBreakdown(_ text: String) -> [(title: String, criteria: [String])] {
        text.components(separatedBy: "\n").compactMap { raw in
            var line = raw.trimmingCharacters(in: .whitespaces)
            guard line.hasPrefix("- ") || line.hasPrefix("* ") || line.first?.isNumber == true else { return nil }
            line = line.replacingOccurrences(of: #"^([-*]|\d+[.)])\s+"#, with: "", options: .regularExpression)
            line = line.replacingOccurrences(of: "[ ] ", with: "")
            let parts = line.components(separatedBy: "::")
            let title = parts[0].trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "*`")))
            guard title.count >= 3 else { return nil }
            let criteria = parts.count > 1
                ? parts[1].components(separatedBy: ";").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                : []
            return (title, criteria)
        }
    }

    static func exportToVault(_ items: [WorkItem], root: URL) {
        let fm = FileManager.default
        let dir = root.appendingPathComponent(MarkdownVault.workItemsFolder, isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let bad = CharacterSet(charactersIn: "/\\:*?\"<>|#^[]\n\r\t")
        var keep: Set<String> = []
        for item in items {
            let name = item.title.components(separatedBy: bad).joined(separator: " ").trimmingCharacters(in: .whitespaces).prefix(80)
            let file = "\(item.type.label) - \(name.isEmpty ? "Untitled" : String(name)) \(item.id.uuidString.prefix(4)).md"
            keep.insert(file)
            let url = dir.appendingPathComponent(file)
            let md = markdown(item, children: items.filter { $0.parentID == item.id })
            if (try? String(contentsOf: url, encoding: .utf8)) != md { try? md.write(to: url, atomically: true, encoding: .utf8) }
        }
        // Remove mirrors of deleted items (only files we generated: they end with a 4-char id suffix).
        let generated = try? NSRegularExpression(pattern: #"^(Idea|PRD|Bug|Task) - .* [0-9A-F]{4}\.md$"#)
        for f in (try? fm.contentsOfDirectory(atPath: dir.path)) ?? [] where !keep.contains(f) {
            guard let generated, generated.firstMatch(in: f, range: NSRange(location: 0, length: (f as NSString).length)) != nil else { continue }
            try? fm.removeItem(at: dir.appendingPathComponent(f))
        }
    }
}
