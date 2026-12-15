import Foundation
import SwiftUI

// MARK: - Heal Mode

enum HealMode: String, Codable, CaseIterable, Identifiable {
    case auto = "Auto"
    case review = "Review"
    var id: String { rawValue }

    var explanation: String {
        switch self {
        case .auto: return "Safe fixes (broken links, unlinked mentions, strong related links) are applied automatically. Content rewrites still wait for review."
        case .review: return "Every change waits in the Heal Queue for your approval."
        }
    }
}

// MARK: - Heal Proposals

enum HealKind: String, Codable, CaseIterable, Identifiable {
    case brokenLink
    case unlinkedMention
    case learnedLink
    case duplicate
    case drift
    case stale
    case external
    case conflict

    var id: String { rawValue }

    var label: String {
        switch self {
        case .brokenLink: return "Broken link"
        case .unlinkedMention: return "Unlinked mention"
        case .learnedLink: return "Learned link"
        case .duplicate: return "Duplicate"
        case .drift: return "Code drift"
        case .stale: return "Stale"
        case .external: return "Reported by AI"
        case .conflict: return "Sync conflict"
        }
    }

    var icon: String {
        switch self {
        case .brokenLink: return "link.badge.plus"
        case .unlinkedMention: return "link"
        case .learnedLink: return "sparkles"
        case .duplicate: return "doc.on.doc"
        case .drift: return "arrow.triangle.branch"
        case .stale: return "clock.badge.exclamationmark"
        case .external: return "cpu"
        case .conflict: return "arrow.triangle.2.circlepath"
        }
    }

    var tint: Color {
        switch self {
        case .brokenLink: return .red
        case .unlinkedMention: return .purple
        case .learnedLink: return .indigo
        case .duplicate: return .gray
        case .drift: return .orange
        case .stale: return .yellow
        case .external: return .teal
        case .conflict: return .pink
        }
    }
}

enum HealStatus: String, Codable {
    case pending
    case applied
    case rejected
}

/// How a proposal's `before` / `after` are applied to the target doc.
enum HealApplyStrategy: String, Codable {
    case replaceFirst      // replace first occurrence of `before` with `after`
    case linkMention       // wrap first unlinked mention of `after` (title) as a wikilink
    case appendRelated     // add `after` (title) to a "## Related" section
    case replaceAll        // replace whole markdown with `after`
    case markSuperseded    // mark target as superseded by `otherDocID`, merge content
    case pinCommit         // mark as reviewed: pin source commit to `newCommit`
    case setReviewStatus   // set docStatus = In Review
}

struct HealProposal: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var kind: HealKind
    var strategy: HealApplyStrategy
    var docID: UUID?
    var docTitle: String
    var otherDocID: UUID?
    var otherDocTitle: String?
    var summary: String
    var detail: String
    var before: String
    var after: String
    var newCommit: String?
    var confidence: Double
    var isSafe: Bool
    var status: HealStatus = .pending
    var source: String = "engine"
    var createdAt: Date = Date()
    var resolvedAt: Date?

    /// Stable identity used to avoid re-suggesting the same fix.
    var dedupeKey: String {
        let base = "\(kind.rawValue)|\(docID?.uuidString ?? "-")|\(otherDocID?.uuidString ?? "-")"
        switch kind {
        case .drift, .stale, .duplicate, .external, .conflict:
            // Content of these proposals changes over time (AI rewrites, new commits); identity is the doc.
            return base
        case .brokenLink, .unlinkedMention, .learnedLink:
            return "\(base)|\(before.prefix(80))|\(after.prefix(80))"
        }
    }
}

// MARK: - Activity

struct KnowledgeActivity: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var date: Date = Date()
    var icon: String
    var tag: String
    var text: String
}

// MARK: - Embedding Providers

enum EmbeddingProviderKind: String, Codable, CaseIterable, Identifiable {
    case onDevice = "On-device (Apple)"
    case ollama = "Ollama (Local)"
    case openai = "OpenAI"
    case voyage = "Voyage AI"

    var id: String { rawValue }

    var defaultModel: String {
        switch self {
        case .onDevice: return "NLEmbedding"
        case .ollama: return "nomic-embed-text"
        case .openai: return "text-embedding-3-small"
        case .voyage: return "voyage-3-lite"
        }
    }

    var needsAPIKey: Bool { self == .openai || self == .voyage }

    var note: String {
        switch self {
        case .onDevice: return "Free, private, works offline. Good default."
        case .ollama: return "Runs locally via Ollama. Run `ollama pull nomic-embed-text` first."
        case .openai: return "Uses the OpenAI API key saved under AI Librarian settings."
        case .voyage: return "Recommended by Anthropic for Claude-based RAG. Needs a Voyage API key."
        }
    }
}

// MARK: - RAG Index

struct KnowledgeChunk: Codable, Hashable, Identifiable {
    var id: String
    var docID: UUID?
    var sourcePath: String?
    var title: String
    var heading: String
    var text: String
    var hash: String
    var vector: [Float]
}

struct KnowledgeIndexFile: Codable {
    var provider: String
    var model: String
    var builtAt: Date
    var chunks: [KnowledgeChunk]
    var contextual: Bool? = nil
}

struct KnowledgeSearchHit: Identifiable, Hashable {
    var id: String { chunk.id }
    let chunk: KnowledgeChunk
    let score: Double
}

// MARK: - Ask Library

struct AskMessage: Identifiable, Hashable {
    let id = UUID()
    let isUser: Bool
    let text: String
    let citations: [KnowledgeSearchHit]
    let date = Date()
}
