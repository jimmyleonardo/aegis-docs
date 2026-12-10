import Foundation
import SwiftUI

enum KnowledgeNodeKind: String, Codable, CaseIterable, Hashable {
    case note = "note"
    case docURL = "url"
    case snippet = "snippet"
    case cheatSheet = "cheatSheet"
    case learningPath = "learningPath"
    case localFile = "localFile"

    var displayName: String {
        switch self {
        case .note: return "Markdown Note"
        case .docURL: return "Web / Doc"
        case .snippet: return "Snippet"
        case .cheatSheet: return "Cheat Sheet"
        case .learningPath: return "Learning Path"
        case .localFile: return "Local File"
        }
    }

    var systemImage: String {
        switch self {
        case .note: return "doc.richtext"
        case .docURL: return "globe"
        case .snippet: return "chevron.left.forwardslash.chevron.right"
        case .cheatSheet: return "list.bullet.rectangle.portrait"
        case .learningPath: return "graduationcap.fill"
        case .localFile: return "doc.text.fill"
        }
    }

    var defaultColor: Color {
        switch self {
        case .note: return Color(red: 0.56, green: 0.44, blue: 1.0)
        case .docURL: return Color(red: 0.35, green: 0.65, blue: 1.0)
        case .snippet: return Color(red: 0.68, green: 0.45, blue: 1.0)
        case .cheatSheet: return Color(red: 1.0, green: 0.62, blue: 0.25)
        case .learningPath: return Color(red: 0.24, green: 0.85, blue: 0.62)
        case .localFile: return Color(red: 0.96, green: 0.42, blue: 0.62)
        }
    }
}

enum EdgeRelationType: String, Codable, CaseIterable, Identifiable, Hashable {
    case references = "references"
    case dependsOn = "depends_on"
    case implements = "implements"
    case learnedFrom = "learned_from"
    case partOf = "part_of"
    case relatedTo = "related_to"
    case mcpFinding = "mcp_finding"
    case supersedes = "supersedes"
    case wikiLink = "wiki_link"
    case sharedTag = "shared_tag"

    var id: String { rawValue }

    static var manualCases: [EdgeRelationType] {
        [.references, .dependsOn, .implements, .learnedFrom, .partOf, .relatedTo, .supersedes, .mcpFinding]
    }

    var displayName: String {
        switch self {
        case .references: return "References"
        case .dependsOn: return "Depends On"
        case .implements: return "Implements"
        case .learnedFrom: return "Learned From"
        case .partOf: return "Part Of"
        case .relatedTo: return "Related To"
        case .supersedes: return "Supersedes"
        case .mcpFinding: return "MCP Finding"
        case .wikiLink: return "[[WikiLink]]"
        case .sharedTag: return "Shared Tag"
        }
    }

    var isExplicit: Bool {
        self != .sharedTag
    }

    var color: Color {
        switch self {
        case .references, .wikiLink: return Color(red: 0.62, green: 0.52, blue: 1.0)
        case .dependsOn: return Color(red: 1.0, green: 0.48, blue: 0.38)
        case .implements: return Color(red: 0.28, green: 0.86, blue: 0.65)
        case .learnedFrom: return Color(red: 1.0, green: 0.78, blue: 0.28)
        case .partOf: return Color(red: 0.35, green: 0.75, blue: 1.0)
        case .relatedTo: return Color.secondary
        case .supersedes: return Color.red
        case .mcpFinding: return Color(red: 0.96, green: 0.38, blue: 0.78)
        case .sharedTag: return Color.white.opacity(0.22)
        }
    }
}

struct KnowledgeLink: Identifiable, Codable, Hashable {
    var id: UUID
    var sourceID: String
    var targetID: String
    var relation: EdgeRelationType
    var note: String
    var sourceMCP: String?
    var createdAt: Date

    init(
        id: UUID = UUID(),
        sourceID: String,
        targetID: String,
        relation: EdgeRelationType = .relatedTo,
        note: String = "",
        sourceMCP: String? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.sourceID = sourceID
        self.targetID = targetID
        self.relation = relation
        self.note = note
        self.sourceMCP = sourceMCP
        self.createdAt = createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        self.sourceID = (try? c.decode(String.self, forKey: .sourceID)) ?? ""
        self.targetID = (try? c.decode(String.self, forKey: .targetID)) ?? ""
        self.relation = (try? c.decode(EdgeRelationType.self, forKey: .relation)) ?? .relatedTo
        self.note = (try? c.decode(String.self, forKey: .note)) ?? ""
        self.sourceMCP = try? c.decodeIfPresent(String.self, forKey: .sourceMCP)
        self.createdAt = (try? c.decode(Date.self, forKey: .createdAt)) ?? Date()
    }
}

struct MCPFindingRecord: Identifiable, Codable, Hashable {
    var id: UUID
    var sourceMCP: String
    var title: String
    var summary: String
    var clusterName: String
    var docNodeID: String?
    var linkedNodeIDs: [String]
    var tags: [String]
    var createdAt: Date

    init(
        id: UUID = UUID(),
        sourceMCP: String,
        title: String,
        summary: String,
        clusterName: String,
        docNodeID: String? = nil,
        linkedNodeIDs: [String] = [],
        tags: [String] = [],
        createdAt: Date = Date()
    ) {
        self.id = id
        self.sourceMCP = sourceMCP
        self.title = title
        self.summary = summary
        self.clusterName = clusterName
        self.docNodeID = docNodeID
        self.linkedNodeIDs = linkedNodeIDs
        self.tags = tags
        self.createdAt = createdAt
    }
}

struct KnowledgeGraphStoreData: Codable {
    var version: Int = 1
    var links: [KnowledgeLink] = []
    var findings: [MCPFindingRecord] = []
}

// MARK: - Live In-Memory Graph Structures

struct KnowledgeNode: Identifiable, Hashable {
    let id: String // "doc:<uuid>", "path:<uuid>", "local:<path>"
    let title: String
    let subtitle: String
    let kind: KnowledgeNodeKind
    let category: String
    let tags: [String]
    let searchableText: String
    var clusterID: String = ""
    var degree: Int = 0
}

struct KnowledgeEdge: Identifiable, Hashable {
    let id: String
    let persistedLinkID: UUID?
    let sourceID: String
    let targetID: String
    let relation: EdgeRelationType
    let note: String
    let sourceMCP: String?
    let isImplicit: Bool
}

struct KnowledgeCluster: Identifiable, Hashable {
    let id: String
    let name: String
    let colorIndex: Int
    let nodeIDs: [String]
    let hubNodeID: String?

    var color: Color {
        KnowledgeCluster.palette[colorIndex % KnowledgeCluster.palette.count]
    }

    static let palette: [Color] = [
        Color(red: 0.56, green: 0.44, blue: 1.0),  // Obsidian Violet
        Color(red: 0.22, green: 0.82, blue: 0.68), // Emerald Teal
        Color(red: 0.30, green: 0.64, blue: 1.0),  // Electric Blue
        Color(red: 1.0, green: 0.58, blue: 0.28),  // Warm Amber
        Color(red: 0.96, green: 0.38, blue: 0.64), // Rose Pink
        Color(red: 0.94, green: 0.80, blue: 0.24), // Gold
        Color(red: 0.44, green: 0.86, blue: 0.96), // Cyan
        Color(red: 0.72, green: 0.52, blue: 0.92), // Lavender
        Color(red: 0.48, green: 0.88, blue: 0.42), // Lime Mint
        Color(red: 1.0, green: 0.44, blue: 0.44)   // Coral
    ]
}

struct LinkSuggestion: Identifiable, Hashable {
    var id: String { "\(sourceID)->\(targetID)" }
    let sourceID: String
    let targetID: String
    let targetTitle: String
    let reason: String
    let score: Int
}

enum GraphClusteringMode: String, CaseIterable, Identifiable {
    case autoCluster = "Auto-Cluster"
    case category = "Category"
    case kind = "Type"
    case tag = "Primary Tag"

    var id: String { rawValue }
}

enum KnowledgeNodeID {
    static func doc(_ id: UUID) -> String { "doc:\(id.uuidString)" }
    static func path(_ id: UUID) -> String { "path:\(id.uuidString)" }
    static func local(_ filePath: String) -> String { "local:\(filePath)" }
}
