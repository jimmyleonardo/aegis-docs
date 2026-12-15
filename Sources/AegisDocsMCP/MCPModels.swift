import Foundation

// Codable mirrors of the AegisDocs app data files.
// MARK: - Shared Data Models (Schema-identical to AegisDocs.app)

struct MCPDocItem: Codable {
    var id: UUID
    var title: String
    var subtitle: String
    var kind: String
    var category: String
    var urlString: String?
    var code: String
    var language: String
    var notesMarkdown: String
    var tags: [String]
    var folderName: String?
    var docStatus: String?
    var isFavorite: Bool
    var hasOfflineArchive: Bool
    var createdAt: Date
    var updatedAt: Date
}

struct MCPDocVersionSnapshot: Codable {
    var id: UUID
    var docID: UUID
    var title: String
    var notesMarkdown: String
    var code: String
    var tags: [String]
    var source: String
    var savedAt: Date
}

struct MCPQuizQuestion: Codable {
    var id: UUID
    var question: String
    var options: [String]
    var correctIndex: Int
    var explanation: String
}

struct MCPLesson: Codable {
    var id: UUID
    var order: Int
    var title: String
    var summary: String
    var contentMarkdown: String
    var codeExample: String
    var language: String
    var exercisePrompt: String
    var referenceURLs: [String]
    var isCompleted: Bool
    var needsReview: Bool?
    var personalNotes: String?
    var quiz: [MCPQuizQuestion]?
    var tags: [String]?
}

struct MCPLearningPath: Codable {
    var id: UUID
    var title: String
    var subtitle: String
    var category: String
    var level: String
    var lessons: [MCPLesson]
    var tags: [String]?
    var createdAt: Date
    var updatedAt: Date
    var lastOpenedAt: Date?
}

struct MCPLocalFolder: Codable {
    var id: UUID
    var name: String
    var path: String
    var addedAt: Date
}

struct MCPKnowledgeLink: Codable {
    var id: UUID
    var sourceID: String
    var targetID: String
    var relation: String
    var note: String
    var sourceMCP: String?
    var createdAt: Date
}

struct MCPFindingRecord: Codable {
    var id: UUID
    var sourceMCP: String
    var title: String
    var summary: String
    var clusterName: String
    var docNodeID: String?
    var linkedNodeIDs: [String]
    var tags: [String]
    var createdAt: Date
}

struct MCPKnowledgeGraphData: Codable {
    var version: Int = 1
    var links: [MCPKnowledgeLink] = []
    var findings: [MCPFindingRecord] = []
}

struct MCPBlueprintTask: Codable {
    var id: UUID
    var title: String
    var isDone: Bool
}

struct MCPProjectBlueprint: Codable {
    var id: UUID
    var title: String
    var goal: String
    var status: String
    var linkedNodeIDs: [String]
    var tasks: [MCPBlueprintTask]
    var notesMarkdown: String
    var tags: [String]
    var createdAt: Date
    var updatedAt: Date
}

struct MCPCanvasCard: Codable {
    var id: UUID
    var title: String
    var bodyText: String
    var linkedNodeID: String?
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    var colorIndex: Int
}

struct MCPCanvasConnection: Codable {
    var id: UUID
    var fromCardID: UUID
    var toCardID: UUID
    var label: String
}

struct MCPCanvasStoryStep: Codable {
    var id: UUID
    var cardID: UUID
    var title: String
    var caption: String
}

struct MCPSpatialCanvasBoard: Codable {
    var id: UUID
    var title: String
    var cards: [MCPCanvasCard]
    var connections: [MCPCanvasConnection]
    var storySteps: [MCPCanvasStoryStep]
    var updatedAt: Date
}

struct MCPTaskItem: Codable {
    var id: UUID
    var title: String
    var notes: String
    var priority: String
    var isDone: Bool
    var dueDate: Date?
    var linkedDocIDs: [UUID]
    var calendarEventID: String?
    var createdAt: Date
    var updatedAt: Date
}

struct MCPMeetingItem: Codable {
    var id: UUID
    var title: String
    var startDate: Date
    var endDate: Date
    var locationOrLink: String
    var agendaNotes: String
    var linkedDocIDs: [UUID]
    var meetingNoteDocID: UUID?
    var calendarEventID: String?
    var createdAt: Date
    var updatedAt: Date
}

struct MCPPlannerStoreData: Codable {
    var tasks: [MCPTaskItem]
    var meetings: [MCPMeetingItem]
}

struct MCPGraphNodeSummary {
    let id: String
    let title: String
    let kind: String
    let category: String
    let tags: [String]
    let snippetText: String
}

// MARK: - Storage & Helpers
