import Foundation
import SwiftUI

enum TaskPriority: String, Codable, CaseIterable, Identifiable, Hashable {
    case low = "Low"
    case medium = "Medium"
    case high = "High"

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .low: return .secondary
        case .medium: return .orange
        case .high: return .red
        }
    }
}

struct AegisTask: Identifiable, Codable, Hashable {
    var id: UUID
    var title: String
    var notes: String
    var priority: TaskPriority
    var isDone: Bool
    var dueDate: Date?
    var linkedDocIDs: [UUID]
    var calendarEventID: String?
    var createdAt: Date
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        title: String,
        notes: String = "",
        priority: TaskPriority = .medium,
        isDone: Bool = false,
        dueDate: Date? = nil,
        linkedDocIDs: [UUID] = [],
        calendarEventID: String? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.notes = notes
        self.priority = priority
        self.isDone = isDone
        self.dueDate = dueDate
        self.linkedDocIDs = linkedDocIDs
        self.calendarEventID = calendarEventID
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

struct AegisMeeting: Identifiable, Codable, Hashable {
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

    init(
        id: UUID = UUID(),
        title: String,
        startDate: Date = Date().addingTimeInterval(3600),
        endDate: Date = Date().addingTimeInterval(5400),
        locationOrLink: String = "",
        agendaNotes: String = "",
        linkedDocIDs: [UUID] = [],
        meetingNoteDocID: UUID? = nil,
        calendarEventID: String? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
        self.locationOrLink = locationOrLink
        self.agendaNotes = agendaNotes
        self.linkedDocIDs = linkedDocIDs
        self.meetingNoteDocID = meetingNoteDocID
        self.calendarEventID = calendarEventID
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

struct PlannerStoreData: Codable {
    var tasks: [AegisTask]
    var meetings: [AegisMeeting]
}
