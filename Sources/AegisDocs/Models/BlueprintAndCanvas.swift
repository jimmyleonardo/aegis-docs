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

// MARK: - Spatial Architecture Canvas (Obsidian Canvas Style)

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

    init(
        id: UUID = UUID(),
        title: String,
        bodyText: String = "",
        linkedNodeID: String? = nil,
        x: Double = 0,
        y: Double = 0,
        width: Double = 240,
        height: Double = 128,
        colorIndex: Int = 0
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
    }
}

struct CanvasConnection: Identifiable, Codable, Hashable {
    var id: UUID
    var fromCardID: UUID
    var toCardID: UUID
    var label: String

    init(id: UUID = UUID(), fromCardID: UUID, toCardID: UUID, label: String = "") {
        self.id = id
        self.fromCardID = fromCardID
        self.toCardID = toCardID
        self.label = label
    }
}

struct SpatialCanvasBoard: Identifiable, Codable, Hashable {
    var id: UUID
    var title: String
    var cards: [CanvasCard]
    var connections: [CanvasConnection]
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        title: String = "Architecture Canvas",
        cards: [CanvasCard] = [],
        connections: [CanvasConnection] = [],
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.cards = cards
        self.connections = connections
        self.updatedAt = updatedAt
    }
}
