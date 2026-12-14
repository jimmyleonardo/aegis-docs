import Foundation
import SwiftUI

// MARK: - Project Blueprint (Build Mode: Support Docs Pack for Building a Feature)

enum BlueprintStatus: String, Codable, CaseIterable, Identifiable {
    case planning = "Planning"
    case building = "Building"
    case shipped = "Shipped"

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .planning: return Color(red: 0.56, green: 0.44, blue: 1.0)
        case .building: return .orange
        case .shipped: return .green
        }
    }

    var icon: String {
        switch self {
        case .planning: return "compass.drawing"
        case .building: return "hammer.fill"
        case .shipped: return "checkmark.seal.fill"
        }
    }
}

struct BlueprintTask: Identifiable, Codable, Hashable {
    var id: UUID
    var title: String
    var isDone: Bool

    init(id: UUID = UUID(), title: String, isDone: Bool = false) {
        self.id = id
        self.title = title
        self.isDone = isDone
    }
}

struct ProjectBlueprint: Identifiable, Codable, Hashable {
    var id: UUID
    var title: String
    var goal: String
    var status: BlueprintStatus
    var linkedNodeIDs: [String]
    var tasks: [BlueprintTask]
    var notesMarkdown: String
    var tags: [String]
    var createdAt: Date
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        title: String,
        goal: String = "",
        status: BlueprintStatus = .planning,
        linkedNodeIDs: [String] = [],
        tasks: [BlueprintTask] = [],
        notesMarkdown: String = "",
        tags: [String] = [],
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.goal = goal
        self.status = status
        self.linkedNodeIDs = linkedNodeIDs
        self.tasks = tasks
        self.notesMarkdown = notesMarkdown
        self.tags = tags
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var completedTasksCount: Int {
        tasks.filter(\.isDone).count
    }
}

// MARK: - Spatial Architecture Canvas (Obsidian / FigJam / Heptabase Style)

enum CanvasCardKind: String, Codable, CaseIterable, Hashable {
    case note
    case sticky
    case group
    case image
}

struct CanvasCard: Identifiable, Codable, Hashable {
    var id: UUID
    var title: String
    var bodyText: String
    var linkedNodeID: String?
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    var colorIndex: Int
    var kind: CanvasCardKind
    var imageAttachment: String?

    init(
        id: UUID = UUID(),
        title: String,
        bodyText: String = "",
        linkedNodeID: String? = nil,
        x: Double = 0,
        y: Double = 0,
        width: Double = 240,
        height: Double = 132,
        colorIndex: Int = 0,
        kind: CanvasCardKind = .note,
        imageAttachment: String? = nil
    ) {
        self.id = id
        self.title = title
        self.bodyText = bodyText
        self.linkedNodeID = linkedNodeID
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.colorIndex = colorIndex
        self.kind = kind
        self.imageAttachment = imageAttachment
    }

    enum CodingKeys: String, CodingKey {
        case id, title, bodyText, linkedNodeID, x, y, width, height, colorIndex, kind, imageAttachment
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        bodyText = try c.decodeIfPresent(String.self, forKey: .bodyText) ?? ""
        linkedNodeID = try c.decodeIfPresent(String.self, forKey: .linkedNodeID)
        x = try c.decodeIfPresent(Double.self, forKey: .x) ?? 0
        y = try c.decodeIfPresent(Double.self, forKey: .y) ?? 0
        width = try c.decodeIfPresent(Double.self, forKey: .width) ?? 240
        height = try c.decodeIfPresent(Double.self, forKey: .height) ?? 132
        colorIndex = try c.decodeIfPresent(Int.self, forKey: .colorIndex) ?? 0
        kind = try c.decodeIfPresent(CanvasCardKind.self, forKey: .kind) ?? .note
        imageAttachment = try c.decodeIfPresent(String.self, forKey: .imageAttachment)
    }
}

struct CanvasConnection: Identifiable, Codable, Hashable {
    var id: UUID
    var fromCardID: UUID
    var toCardID: UUID
    var label: String
    var isDashed: Bool

    init(id: UUID = UUID(), fromCardID: UUID, toCardID: UUID, label: String = "", isDashed: Bool = false) {
        self.id = id
        self.fromCardID = fromCardID
        self.toCardID = toCardID
        self.label = label
        self.isDashed = isDashed
    }

    enum CodingKeys: String, CodingKey {
        case id, fromCardID, toCardID, label, isDashed
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        fromCardID = try c.decode(UUID.self, forKey: .fromCardID)
        toCardID = try c.decode(UUID.self, forKey: .toCardID)
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? ""
        isDashed = try c.decodeIfPresent(Bool.self, forKey: .isDashed) ?? false
    }
}

struct CanvasStoryStep: Identifiable, Codable, Hashable {
    var id: UUID
    var cardID: UUID
    var title: String
    var caption: String

    init(id: UUID = UUID(), cardID: UUID, title: String, caption: String = "") {
        self.id = id
        self.cardID = cardID
        self.title = title
        self.caption = caption
    }
}

struct SpatialCanvasBoard: Identifiable, Codable, Hashable {
    var id: UUID
    var title: String
    var cards: [CanvasCard]
    var connections: [CanvasConnection]
    var storySteps: [CanvasStoryStep]
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        title: String = "Architecture Canvas",
        cards: [CanvasCard] = [],
        connections: [CanvasConnection] = [],
        storySteps: [CanvasStoryStep] = [],
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.cards = cards
        self.connections = connections
        self.storySteps = storySteps
        self.updatedAt = updatedAt
    }

    enum CodingKeys: String, CodingKey {
        case id, title, cards, connections, storySteps, updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        cards = try c.decodeIfPresent([CanvasCard].self, forKey: .cards) ?? []
        connections = try c.decodeIfPresent([CanvasConnection].self, forKey: .connections) ?? []
        storySteps = try c.decodeIfPresent([CanvasStoryStep].self, forKey: .storySteps) ?? []
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }
}
