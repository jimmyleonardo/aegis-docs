import SwiftUI

enum PlannerSubTab: String, CaseIterable, Identifiable {
    case tasks = "Tasks"
    case meetings = "Meetings"
    case calendar = "Calendar"

    var id: String { rawValue }
}

/// Noura-inspired Tasks, Meetings & Apple Calendar Sync Space — every task & meeting links directly to your Docs!
struct PlannerView: View {
    @Environment(DocStore.self) private var store
    let onOpenDoc: (DocItem) -> Void

    @State private var selectedTab: PlannerSubTab = .tasks
    @State private var isCreatingTask: Bool = false
    @State private var isCreatingMeeting: Bool = false
    @State private var selectedCalendarDate: Date = Date()

    // New Task draft
    @State private var taskTitle: String = ""
    @State private var taskNotes: String = ""
    @State private var taskPriority: TaskPriority = .medium
    @State private var taskHasDueDate: Bool = true
    @State private var taskDueDate: Date = Date().addingTimeInterval(3600)
    @State private var taskSelectedDocID: UUID? = nil

    // New Meeting draft
    @State private var meetingTitle: String = ""
    @State private var meetingStart: Date = Date().addingTimeInterval(3600)
    @State private var meetingEnd: Date = Date().addingTimeInterval(5400)
    @State private var meetingLocation: String = ""
    @State private var meetingAgenda: String = ""
    @State private var meetingSelectedDocID: UUID? = nil

    private var accent: Color { AegisThemeManager.shared.accentColor }

    var body: some View {
        VStack(spacing: 0) {
            AegisPageHeader(
                title: "Tasks & Meetings",
                subtitle: "\(store.tasks.filter { !$0.isDone }.count) open tasks • \(store.meetings.count) meetings • Native Apple Calendar Sync"
            ) {
                Button {
                    Task { await store.importUpcomingAppleCalendarMeetings() }
                } label: {
                    Label("Import Calendar", systemImage: "calendar.badge.plus")
                }
                .buttonStyle(AegisSecondaryButtonStyle())
                .help("Import upcoming 14 days from Apple Calendar")

                Button {
                    isCreatingMeeting = true
                } label: {
                    Label("New Meeting", systemImage: "video")
                }
                .buttonStyle(AegisSecondaryButtonStyle())

                Button {
                    isCreatingTask = true
                } label: {
                    Label("New Task", systemImage: "plus")
                }
                .buttonStyle(AegisPrimaryButtonStyle())
            }

            // Sub-tab Strip
            HStack(spacing: 8) {
                ForEach(PlannerSubTab.allCases) { tab in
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

            Group {
                switch selectedTab {
                case .tasks:
                    tasksListView
                case .meetings:
                    meetingsListView
                case .calendar:
                    calendarAgendaView
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .sheet(isPresented: $isCreatingTask) { newTaskSheet }
        .sheet(isPresented: $isCreatingMeeting) { newMeetingSheet }
    }

    private func countFor(_ tab: PlannerSubTab) -> Int? {
        switch tab {
        case .tasks: return store.tasks.filter { !$0.isDone }.count
        case .meetings: return store.meetings.count
        case .calendar: return nil
        }
    }

    // MARK: - Tab 1: Tasks Linked to Docs

    private var tasksListView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if store.tasks.isEmpty {
                    emptyPlannerState(
                        icon: "checklist",
                        title: "No Tasks Yet",
                        subtitle: "Create a task, link it to any Markdown doc or Blueprint, and sync its due date straight to Apple Calendar.",
                        buttonTitle: "Create First Task"
                    ) { isCreatingTask = true }
                } else {
                    ForEach(store.tasks) { task in
                        taskRowCard(task)
                    }
                }
            }
            .padding(.horizontal, AegisDS.pageHorizontal)
            .padding(.vertical, AegisDS.pageVertical)
        }
    }

    private func taskRowCard(_ task: AegisTask) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                Button {
                    store.toggleTaskDone(task.id)
                } label: {
                    Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(task.isDone ? .green : .secondary)
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(task.title)
                            .font(.callout.weight(.semibold))
                            .strikethrough(task.isDone, color: .secondary)
                            .foregroundStyle(task.isDone ? .secondary : .primary)

                        Text(task.priority.rawValue)
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(task.priority.color.opacity(0.14))
                            .foregroundStyle(task.priority.color)
                            .clipShape(Capsule())

                        if let due = task.dueDate {
                            Label(due.formatted(date: .abbreviated, time: .shortened), systemImage: "calendar")
                                .font(.caption2.monospaced())
                                .foregroundStyle(due < Date() && !task.isDone ? .red : .secondary)
                        }
                    }

                    if !task.notes.isEmpty {
                        Text(task.notes)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                // Link Doc Menu
                Menu {
                    ForEach(store.items.prefix(25)) { doc in
                        Button(doc.title) {
                            store.linkDoc(doc.id, toTask: task.id)
                        }
                    }
                } label: {
                    Label("Link Doc", systemImage: "link")
                        .font(.caption.weight(.medium))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                // Sync to Apple Calendar
                Button {
                    Task { await store.syncTaskToAppleCalendar(task.id) }
                } label: {
                    Label(task.calendarEventID == nil ? "Sync Calendar" : "Synced ✓", systemImage: "calendar.badge.checkmark")
                }
                .buttonStyle(AegisSecondaryButtonStyle())

                Button(role: .destructive) {
                    store.deleteTask(task.id)
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(AegisIconButtonStyle(isDestructive: true))
            }

            if !task.linkedDocIDs.isEmpty {
                linkedDocsChips(docIDs: task.linkedDocIDs)
            }
        }
        .padding(AegisDS.cardPadding)
        .background(AegisDS.cardFill)
        .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
        .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
    }

    // MARK: - Tab 2: Meetings Linked to Docs & Apple Calendar

    private var meetingsListView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if store.meetings.isEmpty {
                    emptyPlannerState(
                        icon: "video",
                        title: "No Meetings Scheduled",
                        subtitle: "Schedule a meeting or import upcoming events from Apple Calendar, link reference docs, and open a Meeting Note with Voice Dictation.",
                        buttonTitle: "Schedule Meeting"
                    ) { isCreatingMeeting = true }
                } else {
                    ForEach(store.meetings) { meeting in
                        meetingRowCard(meeting)
                    }
                }
            }
            .padding(.horizontal, AegisDS.pageHorizontal)
            .padding(.vertical, AegisDS.pageVertical)
        }
    }

    private func meetingRowCard(_ meeting: AegisMeeting) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 2) {
                    Text(meeting.startDate.formatted(.dateTime.month(.abbreviated)))
                        .font(.caption2.bold())
                        .foregroundStyle(accent)
                    Text(meeting.startDate.formatted(.dateTime.day()))
                        .font(.title3.bold().monospaced())
                }
                .frame(width: 44, height: 44)
                .background(accent.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 10))

                VStack(alignment: .leading, spacing: 4) {
                    Text(meeting.title)
                        .font(.callout.weight(.semibold))
                    HStack(spacing: 10) {
                        Label("\(meeting.startDate.formatted(date: .omitted, time: .shortened)) – \(meeting.endDate.formatted(date: .omitted, time: .shortened))", systemImage: "clock")
                        if !meeting.locationOrLink.isEmpty {
                            Label(meeting.locationOrLink, systemImage: "mappin.and.ellipse")
                                .lineLimit(1)
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)

                    if !meeting.agendaNotes.isEmpty {
                        Text(meeting.agendaNotes)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }

                Spacer()

                Menu {
                    ForEach(store.items.prefix(25)) { doc in
                        Button(doc.title) {
                            store.linkDoc(doc.id, toMeeting: meeting.id)
                        }
                    }
                } label: {
                    Label("Link Doc", systemImage: "link")
                        .font(.caption.weight(.medium))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                Button {
                    store.createOrOpenMeetingNote(for: meeting.id)
                    if let noteID = store.meetings.first(where: { $0.id == meeting.id })?.meetingNoteDocID,
                       let doc = store.items.first(where: { $0.id == noteID }) {
                        onOpenDoc(doc)
                    }
                } label: {
                    Label(meeting.meetingNoteDocID == nil ? "Create Note" : "Open Note", systemImage: "doc.text")
                }
                .buttonStyle(AegisPrimaryButtonStyle())

                Button {
                    Task { await store.syncMeetingToAppleCalendar(meeting.id) }
                } label: {
                    Label(meeting.calendarEventID == nil ? "Sync Calendar" : "Synced ✓", systemImage: "calendar.badge.checkmark")
                }
                .buttonStyle(AegisSecondaryButtonStyle())

                Button(role: .destructive) {
                    store.deleteMeeting(meeting.id)
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(AegisIconButtonStyle(isDestructive: true))
            }

            if !meeting.linkedDocIDs.isEmpty {
                linkedDocsChips(docIDs: meeting.linkedDocIDs)
            }
        }
        .padding(AegisDS.cardPadding)
        .background(AegisDS.cardFill)
        .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
        .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
    }

    // MARK: - Tab 3: Interactive Calendar Agenda

    private var calendarAgendaView: some View {
        let cal = Calendar.current
        let dayMeetings = store.meetings.filter { cal.isDate($0.startDate, inSameDayAs: selectedCalendarDate) }
        let dayTasks = store.tasks.filter { $0.dueDate != nil && cal.isDate($0.dueDate!, inSameDayAs: selectedCalendarDate) }

        return HStack(alignment: .top, spacing: 24) {
            VStack(alignment: .leading, spacing: 12) {
                DatePicker("Select Date", selection: $selectedCalendarDate, displayedComponents: [.date])
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                    .padding(14)
                    .background(AegisDS.cardFill)
                    .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
                    .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))

                Button {
                    Task { await store.importUpcomingAppleCalendarMeetings() }
                } label: {
                    Label("Refresh from Apple Calendar", systemImage: "arrow.triangle.2.circlepath")
                }
                .buttonStyle(AegisSecondaryButtonStyle(fullWidth: true))
            }
            .frame(width: 310)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(selectedCalendarDate.formatted(date: .complete, time: .omitted))
                        .font(.title3.bold())

                    if dayMeetings.isEmpty && dayTasks.isEmpty {
                        Text("No meetings or tasks scheduled for this date.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 24)
                    } else {
                        if !dayMeetings.isEmpty {
                            Text("MEETINGS (\(dayMeetings.count))")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                            ForEach(dayMeetings) { m in meetingRowCard(m) }
                        }
                        if !dayTasks.isEmpty {
                            Text("TASKS DUE (\(dayTasks.count))")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                            ForEach(dayTasks) { t in taskRowCard(t) }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, AegisDS.pageHorizontal)
        .padding(.vertical, AegisDS.pageVertical)
    }

    // MARK: - Helpers & Creation Sheets

    private func linkedDocsChips(docIDs: [UUID]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(docIDs, id: \.self) { id in
                    if let doc = store.items.first(where: { $0.id == id }) {
                        Button {
                            onOpenDoc(doc)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: doc.kind.systemImage)
                                    .font(.caption2)
                                Text(doc.title)
                                    .font(.caption.weight(.medium))
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(accent.opacity(0.12))
                            .foregroundStyle(accent)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func emptyPlannerState(icon: String, title: String, subtitle: String, buttonTitle: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 40))
                .foregroundStyle(.tertiary)
            Text(title).font(.headline)
            Text(subtitle)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)
            Button(buttonTitle, action: action)
                .buttonStyle(AegisPrimaryButtonStyle())
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }

    private var newTaskSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("New Task").font(.title3.bold())
            TextField("Task title (e.g. Review Auth API Spec)", text: $taskTitle)
                .textFieldStyle(.roundedBorder)
            TextField("Optional notes...", text: $taskNotes)
                .textFieldStyle(.roundedBorder)

            HStack {
                Text("Priority:").font(.callout)
                Picker("Priority", selection: $taskPriority) {
                    ForEach(TaskPriority.allCases) { p in Text(p.rawValue).tag(p) }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
            }

            Toggle("Schedule Due Date (for Apple Calendar Sync)", isOn: $taskHasDueDate)
            if taskHasDueDate {
                DatePicker("Due Date", selection: $taskDueDate)
            }

            if !store.items.isEmpty {
                Picker("Link to Doc:", selection: $taskSelectedDocID) {
                    Text("None").tag(UUID?.none)
                    ForEach(store.items.prefix(30)) { doc in
                        Text(doc.title).tag(Optional(doc.id))
                    }
                }
            }

            HStack {
                Spacer()
                Button("Cancel") { isCreatingTask = false }
                    .buttonStyle(AegisSecondaryButtonStyle())
                Button("Create Task") {
                    let linked = taskSelectedDocID.map { [$0] } ?? []
                    store.addTask(title: taskTitle, notes: taskNotes, priority: taskPriority, dueDate: taskHasDueDate ? taskDueDate : nil, linkedDocIDs: linked)
                    taskTitle = ""; taskNotes = ""; taskSelectedDocID = nil
                    isCreatingTask = false
                }
                .buttonStyle(AegisPrimaryButtonStyle())
                .disabled(taskTitle.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(22)
        .frame(width: 460)
    }

    private var newMeetingSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Schedule Meeting").font(.title3.bold())
            TextField("Meeting title (e.g. Architecture Review)", text: $meetingTitle)
                .textFieldStyle(.roundedBorder)
            DatePicker("Start", selection: $meetingStart)
            DatePicker("End", selection: $meetingEnd)
            TextField("Location or Meet / Zoom Link", text: $meetingLocation)
                .textFieldStyle(.roundedBorder)
            TextField("Agenda notes...", text: $meetingAgenda)
                .textFieldStyle(.roundedBorder)

            if !store.items.isEmpty {
                Picker("Link Reference Doc:", selection: $meetingSelectedDocID) {
                    Text("None").tag(UUID?.none)
                    ForEach(store.items.prefix(30)) { doc in
                        Text(doc.title).tag(Optional(doc.id))
                    }
                }
            }

            HStack {
                Spacer()
                Button("Cancel") { isCreatingMeeting = false }
                    .buttonStyle(AegisSecondaryButtonStyle())
                Button("Create Meeting") {
                    let linked = meetingSelectedDocID.map { [$0] } ?? []
                    store.addMeeting(title: meetingTitle, startDate: meetingStart, endDate: max(meetingEnd, meetingStart.addingTimeInterval(900)), locationOrLink: meetingLocation, agendaNotes: meetingAgenda, linkedDocIDs: linked)
                    meetingTitle = ""; meetingLocation = ""; meetingAgenda = ""; meetingSelectedDocID = nil
                    isCreatingMeeting = false
                }
                .buttonStyle(AegisPrimaryButtonStyle())
                .disabled(meetingTitle.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(22)
        .frame(width: 480)
    }
}
