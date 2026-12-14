import AppKit
import EventKit
import Foundation

/// Native macOS Apple Calendar (EventKit) 2-way sync for AegisDocs Tasks & Meetings.
@MainActor
final class CalendarSyncService {
    static let shared = CalendarSyncService()
    private let eventStore = EKEventStore()

    private init() {}

    func requestAccess() async -> Bool {
        if #available(macOS 14.0, *) {
            do {
                return try await eventStore.requestFullAccessToEvents()
            } catch {
                return false
            }
        } else {
            return await withCheckedContinuation { cont in
                eventStore.requestAccess(to: .event) { granted, _ in
                    cont.resume(returning: granted)
                }
            }
        }
    }

    private func targetCalendar() -> EKCalendar? {
        if let existing = eventStore.calendars(for: .event).first(where: { $0.title == "AegisDocs" && $0.allowsContentModifications }) {
            return existing
        }
        return eventStore.defaultCalendarForNewEvents
    }

    /// Syncs an AegisMeeting to Apple Calendar (creates or updates existing event without duplicates).
    func syncMeetingToCalendar(_ meeting: AegisMeeting, linkedDocTitles: [String]) async -> Result<String, Error> {
        let granted = await requestAccess()
        guard granted else {
            return .failure(NSError(domain: "CalendarSync", code: 403, userInfo: [
                NSLocalizedDescriptionKey: "Calendar access denied. Enable AegisDocs in System Settings → Privacy & Security → Calendars."
            ]))
        }

        let event: EKEvent
        if let existingID = meeting.calendarEventID, let found = eventStore.event(withIdentifier: existingID) {
            event = found
        } else {
            event = EKEvent(eventStore: eventStore)
            event.calendar = targetCalendar()
        }

        event.title = meeting.title
        event.startDate = meeting.startDate
        event.endDate = max(meeting.endDate, meeting.startDate.addingTimeInterval(900))
        if !meeting.locationOrLink.isEmpty {
            event.location = meeting.locationOrLink
        }
        var noteParts: [String] = []
        if !meeting.agendaNotes.isEmpty { noteParts.append(meeting.agendaNotes) }
        if !linkedDocTitles.isEmpty {
            noteParts.append("Linked AegisDocs: " + linkedDocTitles.map { "[[\($0)]]" }.joined(separator: ", "))
        }
        event.notes = noteParts.joined(separator: "\n\n")

        do {
            try eventStore.save(event, span: .thisEvent)
            return .success(event.eventIdentifier)
        } catch {
            return .failure(error)
        }
    }

    /// Syncs an AegisTask with a due date to Apple Calendar as a scheduled 30-min focus block.
    func syncTaskToCalendar(_ task: AegisTask, linkedDocTitles: [String]) async -> Result<String, Error> {
        guard let due = task.dueDate else {
            return .failure(NSError(domain: "CalendarSync", code: 400, userInfo: [
                NSLocalizedDescriptionKey: "Set a Due Date on this task before syncing to Apple Calendar."
            ]))
        }
        let granted = await requestAccess()
        guard granted else {
            return .failure(NSError(domain: "CalendarSync", code: 403, userInfo: [
                NSLocalizedDescriptionKey: "Calendar access denied. Enable AegisDocs in System Settings → Privacy & Security → Calendars."
            ]))
        }

        let event: EKEvent
        if let existingID = task.calendarEventID, let found = eventStore.event(withIdentifier: existingID) {
            event = found
        } else {
            event = EKEvent(eventStore: eventStore)
            event.calendar = targetCalendar()
        }

        event.title = "[\(task.priority.rawValue)] \(task.title)"
        event.startDate = due
        event.endDate = due.addingTimeInterval(1800)
        var parts: [String] = []
        if !task.notes.isEmpty { parts.append(task.notes) }
        if !linkedDocTitles.isEmpty {
            parts.append("Linked AegisDocs: " + linkedDocTitles.map { "[[\($0)]]" }.joined(separator: ", "))
        }
        event.notes = parts.joined(separator: "\n\n")

        do {
            try eventStore.save(event, span: .thisEvent)
            return .success(event.eventIdentifier)
        } catch {
            return .failure(error)
        }
    }

    /// Imports upcoming events (next 14 days) from Apple Calendar into AegisDocs Meetings.
    func fetchUpcomingAppleCalendarEvents(daysAhead: Int = 14) async -> Result<[AegisMeeting], Error> {
        let granted = await requestAccess()
        guard granted else {
            return .failure(NSError(domain: "CalendarSync", code: 403, userInfo: [
                NSLocalizedDescriptionKey: "Calendar access denied. Enable AegisDocs in System Settings → Privacy & Security → Calendars."
            ]))
        }

        let now = Date()
        let end = Calendar.current.date(byAdding: .day, value: daysAhead, to: now) ?? now.addingTimeInterval(14 * 86400)
        let pred = eventStore.predicateForEvents(withStart: now, end: end, calendars: nil)
        let ekEvents = eventStore.events(matching: pred).sorted { $0.startDate < $1.startDate }

        let mapped: [AegisMeeting] = ekEvents.prefix(30).map { ev in
            AegisMeeting(
                title: ev.title ?? "Untitled Event",
                startDate: ev.startDate,
                endDate: ev.endDate,
                locationOrLink: ev.location ?? (ev.url?.absoluteString ?? ""),
                agendaNotes: ev.notes ?? "",
                linkedDocIDs: [],
                calendarEventID: ev.eventIdentifier
            )
        }
        return .success(mapped)
    }
}
