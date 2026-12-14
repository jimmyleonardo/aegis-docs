import SwiftUI

enum PlannerSubTab: String, CaseIterable, Identifiable {
    case tasks = "Tasks"
    case meetings = "Meetings"
    case calendar = "Calendar"

    var id: String { rawValue }
}

/// Noura / Linear-inspired Tasks, Meetings & Apple Calendar Sync Space — every task & meeting links directly to your Docs!
struct PlannerView: View {
    @Environment(DocStore.self) private var store
    let onOpenDoc: (DocItem) -> Void

    @State private var selectedTab: PlannerSubTab = .tasks
    @State private var isCreatingTask: Bool = false
    @State private var isCreatingMeeting: Bool = false
    @State private var selectedCalendarDate: Date = Date()
    @State private var displayedMonth: Date = Date()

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

            // Sub-tab Strip (horizontally scrollable on narrow screens)
            ScrollView(.horizontal, showsIndicators: false) {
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
                }
                .padding(.horizontal, AegisDS.topBarHorizontal)
                .padding(.vertical, 12)
            }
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

                Menu {
                    ForEach(store.items.prefix(25)) { doc in
                        Button(doc.title) {
                            store.linkDoc(doc.id, toTask: task.id)
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "link")
                        Text("Link Doc")
                    }
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 10)
                    .frame(height: AegisDS.buttonHeight)
                    .background(RoundedRectangle(cornerRadius: AegisDS.controlRadius).fill(AegisDS.subtleFill))
                    .overlay(RoundedRectangle(cornerRadius: AegisDS.controlRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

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
                    Text(meeting.startDate.formatted(.dateTime.month(.abbreviated)).uppercased())
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(accent)
                    Text(meeting.startDate.formatted(.dateTime.day()))
                        .font(.title3.bold().monospaced())
                }
                .frame(width: 46, height: 46)
                .background(accent.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 11))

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
                    HStack(spacing: 5) {
                        Image(systemName: "link")
                        Text("Link Doc")
                    }
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 10)
                    .frame(height: AegisDS.buttonHeight)
                    .background(RoundedRectangle(cornerRadius: AegisDS.controlRadius).fill(AegisDS.subtleFill))
                    .overlay(RoundedRectangle(cornerRadius: AegisDS.controlRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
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

    // MARK: - Tab 3: Modern Custom Calendar Grid (Notion Calendar / Cron / Noura Style)

    private var calendarAgendaView: some View {
        let cal = Calendar.current
        let dayMeetings = store.meetings.filter { cal.isDate($0.startDate, inSameDayAs: selectedCalendarDate) }
        let dayTasks = store.tasks.filter { $0.dueDate != nil && cal.isDate($0.dueDate!, inSameDayAs: selectedCalendarDate) }

        return HStack(alignment: .top, spacing: 24) {
            // Left: Custom Modern Month Calendar Card
            VStack(spacing: 14) {
                modernMonthCalendarCard

                HStack(spacing: 8) {
                    Button {
                        Task { await store.importUpcomingAppleCalendarMeetings() }
                    } label: {
                        Label("Import Apple Calendar", systemImage: "arrow.triangle.2.circlepath")
                    }
                    .buttonStyle(AegisSecondaryButtonStyle(fullWidth: true))
                }
            }
            .frame(width: 340)

            // Right: Selected Day Agenda
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(selectedCalendarDate.formatted(.dateTime.weekday(.wide)))
                                .font(.caption.weight(.bold))
                                .foregroundStyle(accent)
                                .textCase(.uppercase)
                            Text(selectedCalendarDate.formatted(date: .long, time: .omitted))
                                .font(.title2.bold())
                        }
                        Spacer()
                        Button {
                            meetingStart = selectedCalendarDate
                            meetingEnd = selectedCalendarDate.addingTimeInterval(1800)
                            isCreatingMeeting = true
                        } label: {
                            Label("Add Meeting", systemImage: "plus")
                        }
                        .buttonStyle(AegisSecondaryButtonStyle())
                    }

                    if dayMeetings.isEmpty && dayTasks.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "calendar")
                                .font(.system(size: 32))
                                .foregroundStyle(.tertiary)
                            Text("Clear day — no meetings or tasks scheduled.")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 48)
                        .background(AegisDS.cardFill)
                        .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
                        .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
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

    private var modernMonthCalendarCard: some View {
        let cal = Calendar.current
        let days = calendarGridDays(for: displayedMonth)
        let weekdays = ["MO", "TU", "WE", "TH", "FR", "SA", "SU"]

        return VStack(spacing: 14) {
            // Month Header
            HStack(spacing: 8) {
                Text(displayedMonth.formatted(.dateTime.month(.wide).year()))
                    .font(.system(size: 15, weight: .bold))
                Spacer()
                Button {
                    displayedMonth = cal.date(byAdding: .month, value: -1, to: displayedMonth) ?? displayedMonth
                } label: {
                    Image(systemName: "chevron.left")
                }
                .buttonStyle(AegisIconButtonStyle())

                Button("Today") {
                    displayedMonth = Date()
                    selectedCalendarDate = Date()
                }
                .buttonStyle(AegisSecondaryButtonStyle())

                Button {
                    displayedMonth = cal.date(byAdding: .month, value: 1, to: displayedMonth) ?? displayedMonth
                } label: {
                    Image(systemName: "chevron.right")
                }
                .buttonStyle(AegisIconButtonStyle())
            }

            // Weekday labels
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 6) {
                ForEach(weekdays, id: \.self) { wd in
                    Text(wd)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.tertiary)
                        .frame(maxWidth: .infinity)
                }

                ForEach(days.indices, id: \.self) { idx in
                    if let date = days[idx] {
                        let isSelected = cal.isDate(date, inSameDayAs: selectedCalendarDate)
                        let isToday = cal.isDateInToday(date)
                        let hasMeeting = store.meetings.contains { cal.isDate($0.startDate, inSameDayAs: date) }
                        let hasTask = store.tasks.contains { $0.dueDate != nil && cal.isDate($0.dueDate!, inSameDayAs: date) }

                        Button {
                            selectedCalendarDate = date
                        } label: {
                            VStack(spacing: 3) {
                                Text("\(cal.component(.day, from: date))")
                                    .font(.system(size: 12.5, weight: isSelected || isToday ? .bold : .medium, design: .rounded))
                                    .foregroundStyle(isSelected ? .white : (isToday ? accent : .primary))
                                HStack(spacing: 3) {
                                    if hasMeeting {
                                        Circle().fill(isSelected ? Color.white : accent).frame(width: 4, height: 4)
                                    }
                                    if hasTask {
                                        Circle().fill(isSelected ? Color.white.opacity(0.8) : Color.orange).frame(width: 4, height: 4)
                                    }
                                }
                                .frame(height: 4)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 36)
                            .background(
                                RoundedRectangle(cornerRadius: 9)
                                    .fill(isSelected ? accent : (isToday ? accent.opacity(0.12) : Color.clear))
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    } else {
                        Color.clear.frame(height: 36)
                    }
                }
            }
        }
        .padding(18)
        .background(AegisDS.cardFill)
        .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
        .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
    }

    private func calendarGridDays(for month: Date) -> [Date?] {
        let cal = Calendar.current
        guard let range = cal.range(of: .day, in: .month, for: month),
              let firstOfMonth = cal.date(from: cal.dateComponents([.year, .month], from: month)) else {
            return []
        }
        // Monday = 0 ... Sunday = 6
        let rawWeekday = cal.component(.weekday, from: firstOfMonth)
        let leadingBlanks = (rawWeekday + 5) % 7
        var cells: [Date?] = Array(repeating: nil, count: leadingBlanks)
        for day in range {
            if let d = cal.date(byAdding: .day, value: day - 1, to: firstOfMonth) {
                cells.append(d)
            }
        }
        return cells
    }

    // MARK: - Modern Linear / Noura Style Creation Sheets

    private var newTaskSheet: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(accent)
                Text("New Task")
                    .font(.headline)
                Spacer()
                Button {
                    isCreatingTask = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.bold())
                }
                .buttonStyle(AegisIconButtonStyle())
            }
            .padding(.horizontal, 20)
            .frame(height: 54)
            .background(.bar)

            Divider().opacity(0.45)

            VStack(alignment: .leading, spacing: 18) {
                // Large borderless Linear-style Title & Notes
                VStack(alignment: .leading, spacing: 6) {
                    TextField("Task title (e.g. Review Auth API Spec)...", text: $taskTitle)
                        .textFieldStyle(.plain)
                        .font(.system(size: 19, weight: .bold))
                    TextField("Add description or acceptance criteria...", text: $taskNotes, axis: .vertical)
                        .textFieldStyle(.plain)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(2...4)
                }
                .padding(14)
                .background(AegisDS.cardFill)
                .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
                .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))

                // Priority Pills (Unified 34pt AegisFilterPillButton!)
                VStack(alignment: .leading, spacing: 8) {
                    Text("PRIORITY")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(.secondary)
                    HStack(spacing: 8) {
                        ForEach(TaskPriority.allCases) { p in
                            AegisFilterPillButton(
                                title: p.rawValue,
                                dotColor: p.color,
                                isSelected: taskPriority == p,
                                tint: p == .low ? accent : p.color
                            ) {
                                taskPriority = p
                            }
                        }
                        Spacer()
                    }
                }

                // Due Date Card (Zero ugly macOS DatePicker stepper!)
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("Schedule Due Date (Apple Calendar Sync)", systemImage: "calendar")
                            .font(.callout.weight(.medium))
                        Spacer()
                        Toggle("", isOn: $taskHasDueDate)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .tint(accent)
                    }
                    if taskHasDueDate {
                        AegisModernDateTimePicker(date: $taskDueDate, showQuickPresets: true)
                    }
                }
                .padding(14)
                .background(AegisDS.cardFill)
                .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
                .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))

                // Link Doc Pills
                if !store.items.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("LINK TO DOCUMENT (OPTIONAL)")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(.secondary)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                AegisFilterPillButton(title: "None", isSelected: taskSelectedDocID == nil) {
                                    taskSelectedDocID = nil
                                }
                                ForEach(store.items.prefix(12)) { doc in
                                    AegisFilterPillButton(title: doc.title, isSelected: taskSelectedDocID == doc.id) {
                                        taskSelectedDocID = doc.id
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(22)

            Divider().opacity(0.45)

            HStack {
                Spacer()
                Button("Cancel") { isCreatingTask = false }
                    .buttonStyle(AegisSecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button("Create Task") {
                    let linked = taskSelectedDocID.map { [$0] } ?? []
                    store.addTask(title: taskTitle, notes: taskNotes, priority: taskPriority, dueDate: taskHasDueDate ? taskDueDate : nil, linkedDocIDs: linked)
                    taskTitle = ""; taskNotes = ""; taskSelectedDocID = nil
                    isCreatingTask = false
                }
                .buttonStyle(AegisPrimaryButtonStyle())
                .disabled(taskTitle.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.horizontal, 20)
            .frame(height: 58)
            .background(.bar)
        }
        .frame(width: 520)
    }

    private var newMeetingSheet: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "video.fill")
                    .font(.title3)
                    .foregroundStyle(accent)
                Text("Schedule Meeting")
                    .font(.headline)
                Spacer()
                Button {
                    isCreatingMeeting = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.bold())
                }
                .buttonStyle(AegisIconButtonStyle())
            }
            .padding(.horizontal, 20)
            .frame(height: 54)
            .background(.bar)

            Divider().opacity(0.45)

            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    TextField("Meeting title (e.g. Architecture Review)...", text: $meetingTitle)
                        .textFieldStyle(.plain)
                        .font(.system(size: 19, weight: .bold))
                    TextField("Agenda & key discussion points...", text: $meetingAgenda, axis: .vertical)
                        .textFieldStyle(.plain)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(2...4)
                }
                .padding(14)
                .background(AegisDS.cardFill)
                .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
                .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))

                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("START")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.secondary)
                        AegisModernDateTimePicker(date: $meetingStart, showQuickPresets: true)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("DURATION")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("Ends \(meetingEnd.formatted(date: .omitted, time: .shortened))")
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                        HStack(spacing: 6) {
                            ForEach([15, 30, 45, 60, 90], id: \.self) { mins in
                                let isMatch = abs(meetingEnd.timeIntervalSince(meetingStart) - Double(mins * 60)) < 120
                                AegisFilterPillButton(title: "\(mins)m", isSelected: isMatch) {
                                    meetingEnd = meetingStart.addingTimeInterval(TimeInterval(mins * 60))
                                }
                            }
                        }
                    }
                    Divider().opacity(0.35)
                    HStack(spacing: 8) {
                        Image(systemName: "mappin.and.ellipse").foregroundStyle(.secondary)
                        TextField("Meet / Zoom link or room name...", text: $meetingLocation)
                            .textFieldStyle(.plain)
                            .font(.callout)
                    }
                }
                .padding(14)
                .background(AegisDS.cardFill)
                .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
                .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))

                if !store.items.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("LINK REFERENCE DOC (OPTIONAL)")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(.secondary)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                AegisFilterPillButton(title: "None", isSelected: meetingSelectedDocID == nil) {
                                    meetingSelectedDocID = nil
                                }
                                ForEach(store.items.prefix(12)) { doc in
                                    AegisFilterPillButton(title: doc.title, isSelected: meetingSelectedDocID == doc.id) {
                                        meetingSelectedDocID = doc.id
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(22)

            Divider().opacity(0.45)

            HStack {
                Spacer()
                Button("Cancel") { isCreatingMeeting = false }
                    .buttonStyle(AegisSecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button("Create Meeting") {
                    let linked = meetingSelectedDocID.map { [$0] } ?? []
                    store.addMeeting(title: meetingTitle, startDate: meetingStart, endDate: max(meetingEnd, meetingStart.addingTimeInterval(900)), locationOrLink: meetingLocation, agendaNotes: meetingAgenda, linkedDocIDs: linked)
                    meetingTitle = ""; meetingLocation = ""; meetingAgenda = ""; meetingSelectedDocID = nil
                    isCreatingMeeting = false
                }
                .buttonStyle(AegisPrimaryButtonStyle())
                .disabled(meetingTitle.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.horizontal, 20)
            .frame(height: 58)
            .background(.bar)
        }
        .frame(width: 520)
    }

    // MARK: - Helpers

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
}

// MARK: - Modern Linear / Noura Date & Time Picker (Zero Legacy AppKit Steppers!)

struct AegisModernDateTimePicker: View {
    @Binding var date: Date
    var showQuickPresets: Bool = true

    @State private var isShowingCalendarPopover: Bool = false
    @State private var isShowingTimePopover: Bool = false
    @State private var popoverMonth: Date = Date()

    private var accent: Color { AegisThemeManager.shared.accentColor }

    private var timeSlots: [(hour: Int, minute: Int, label: String)] {
        var slots: [(Int, Int, String)] = []
        for h in 7...22 {
            for m in [0, 30] {
                slots.append((h, m, String(format: "%02d:%02d", h, m)))
            }
        }
        return slots
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if showQuickPresets {
                HStack(spacing: 6) {
                    presetButton("Today", daysOffset: 0)
                    presetButton("Tomorrow", daysOffset: 1)
                    presetButton("+3 Days", daysOffset: 3)
                    presetButton("Next Week", daysOffset: 7)
                }
            }

            HStack(spacing: 8) {
                // Clean Date Pill Button -> Popover Month Grid
                Button {
                    popoverMonth = date
                    isShowingCalendarPopover.toggle()
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "calendar")
                            .foregroundStyle(accent)
                        Text(date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).year()))
                            .font(.system(size: 13, weight: .medium))
                    }
                    .padding(.horizontal, 12)
                    .frame(height: AegisDS.buttonHeight)
                    .background(RoundedRectangle(cornerRadius: AegisDS.controlRadius).fill(AegisDS.subtleFill))
                    .overlay(RoundedRectangle(cornerRadius: AegisDS.controlRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .popover(isPresented: $isShowingCalendarPopover, arrowEdge: .bottom) {
                    miniCalendarPopover
                }

                // Clean Time Pill Button -> Popover Time Slot List
                Button {
                    isShowingTimePopover.toggle()
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "clock")
                            .foregroundStyle(accent)
                        Text(date.formatted(date: .omitted, time: .shortened))
                            .font(.system(size: 13, weight: .medium, design: .monospaced))
                    }
                    .padding(.horizontal, 12)
                    .frame(height: AegisDS.buttonHeight)
                    .background(RoundedRectangle(cornerRadius: AegisDS.controlRadius).fill(AegisDS.subtleFill))
                    .overlay(RoundedRectangle(cornerRadius: AegisDS.controlRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .popover(isPresented: $isShowingTimePopover, arrowEdge: .bottom) {
                    timeSlotPopover
                }

                Spacer()
            }
        }
    }

    private func presetButton(_ title: String, daysOffset: Int) -> some View {
        let cal = Calendar.current
        let targetDay = cal.date(byAdding: .day, value: daysOffset, to: Date()) ?? Date()
        let isMatch = cal.isDate(date, inSameDayAs: targetDay)
        return AegisFilterPillButton(title: title, isSelected: isMatch) {
            let comps = cal.dateComponents([.hour, .minute], from: date)
            var newComps = cal.dateComponents([.year, .month, .day], from: targetDay)
            newComps.hour = comps.hour ?? 10
            newComps.minute = comps.minute ?? 0
            if let updated = cal.date(from: newComps) {
                date = updated
            }
        }
    }

    private var miniCalendarPopover: some View {
        let cal = Calendar.current
        let weekdays = ["MO", "TU", "WE", "TH", "FR", "SA", "SU"]
        let days = monthCells(for: popoverMonth)

        return VStack(spacing: 12) {
            HStack {
                Text(popoverMonth.formatted(.dateTime.month(.wide).year()))
                    .font(.callout.bold())
                Spacer()
                Button {
                    popoverMonth = cal.date(byAdding: .month, value: -1, to: popoverMonth) ?? popoverMonth
                } label: { Image(systemName: "chevron.left") }
                .buttonStyle(AegisIconButtonStyle())

                Button {
                    popoverMonth = cal.date(byAdding: .month, value: 1, to: popoverMonth) ?? popoverMonth
                } label: { Image(systemName: "chevron.right") }
                .buttonStyle(AegisIconButtonStyle())
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                ForEach(weekdays, id: \.self) { wd in
                    Text(wd)
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.tertiary)
                }
                ForEach(days.indices, id: \.self) { idx in
                    if let d = days[idx] {
                        let isSelected = cal.isDate(d, inSameDayAs: date)
                        let isToday = cal.isDateInToday(d)
                        Button {
                            let timeComps = cal.dateComponents([.hour, .minute], from: date)
                            var dc = cal.dateComponents([.year, .month, .day], from: d)
                            dc.hour = timeComps.hour ?? 10
                            dc.minute = timeComps.minute ?? 0
                            if let updated = cal.date(from: dc) {
                                date = updated
                            }
                            isShowingCalendarPopover = false
                        } label: {
                            Text("\(cal.component(.day, from: d))")
                                .font(.system(size: 12, weight: isSelected || isToday ? .bold : .medium, design: .rounded))
                                .foregroundStyle(isSelected ? .white : (isToday ? accent : .primary))
                                .frame(width: 30, height: 30)
                                .background(RoundedRectangle(cornerRadius: 8).fill(isSelected ? accent : (isToday ? accent.opacity(0.14) : Color.clear)))
                        }
                        .buttonStyle(.plain)
                    } else {
                        Color.clear.frame(height: 30)
                    }
                }
            }
        }
        .padding(14)
        .frame(width: 260)
    }

    private var timeSlotPopover: some View {
        let cal = Calendar.current
        let curH = cal.component(.hour, from: date)
        let curM = cal.component(.minute, from: date)

        return ScrollView {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                ForEach(timeSlots, id: \.label) { slot in
                    let isSelected = (slot.hour == curH && abs(slot.minute - curM) < 15)
                    Button {
                        var dc = cal.dateComponents([.year, .month, .day], from: date)
                        dc.hour = slot.hour
                        dc.minute = slot.minute
                        if let updated = cal.date(from: dc) {
                            date = updated
                        }
                        isShowingTimePopover = false
                    } label: {
                        Text(slot.label)
                            .font(.system(size: 12.5, weight: isSelected ? .bold : .medium, design: .monospaced))
                            .frame(maxWidth: .infinity)
                            .frame(height: 30)
                            .background(RoundedRectangle(cornerRadius: 8).fill(isSelected ? accent : AegisDS.subtleFill))
                            .foregroundStyle(isSelected ? .white : .primary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(12)
        }
        .frame(width: 200, height: 260)
    }

    private func monthCells(for month: Date) -> [Date?] {
        let cal = Calendar.current
        guard let range = cal.range(of: .day, in: .month, for: month),
              let first = cal.date(from: cal.dateComponents([.year, .month], from: month)) else {
            return []
        }
        let leading = (cal.component(.weekday, from: first) + 5) % 7
        var out: [Date?] = Array(repeating: nil, count: leading)
        for day in range {
            if let d = cal.date(byAdding: .day, value: day - 1, to: first) { out.append(d) }
        }
        return out
    }
}
