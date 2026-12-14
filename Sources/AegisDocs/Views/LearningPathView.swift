import SwiftUI

struct LearningPathView: View {
    @Environment(DocStore.self) private var store
    let path: LearningPath

    @State private var selectedLessonID: UUID?
    @State private var copiedCode = false
    @State private var isAddingStep = false
    @State private var editingLesson: Lesson?
    @State private var showStepsSidebar = true

    // Interactive Playground State
    @State private var editableCode = ""
    @State private var isEditingPlayground = false
    @State private var isRunningCode = false
    @State private var runResult: CodeRunResult?

    // Quiz & Personal Notes State
    @State private var selectedAnswers: [UUID: Int] = [:]
    @State private var personalNotesDraft = ""

    private var sortedLessons: [Lesson] {
        path.lessons.sorted { $0.order < $1.order }
    }

    private var currentLesson: Lesson? {
        if let id = selectedLessonID, let found = sortedLessons.first(where: { $0.id == id }) {
            return found
        }
        return sortedLessons.first(where: { !$0.isCompleted }) ?? sortedLessons.first
    }

    private var currentIndex: Int {
        guard let currentLesson else { return 0 }
        return sortedLessons.firstIndex(where: { $0.id == currentLesson.id }) ?? 0
    }

    var body: some View {
        VStack(spacing: 0) {
            courseHeader
            Divider()
            HSplitView {
                if showStepsSidebar {
                    stepListSidebar
                        .frame(minWidth: 230, idealWidth: 260, maxWidth: 320)
                }
                lessonContentPane
                    .frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onAppear {
            if let requested = store.requestedLessonIDByPath[path.id] {
                selectedLessonID = requested
                store.requestedLessonIDByPath.removeValue(forKey: path.id)
            } else if selectedLessonID == nil {
                selectedLessonID = sortedLessons.first(where: { !$0.isCompleted })?.id ?? sortedLessons.first?.id
            }
            syncDraftsForCurrentLesson()
        }
        .onChange(of: selectedLessonID) { _, _ in
            syncDraftsForCurrentLesson()
        }
        .onChange(of: store.requestedLessonIDByPath[path.id]) { _, newReq in
            if let newReq {
                selectedLessonID = newReq
                store.requestedLessonIDByPath.removeValue(forKey: path.id)
            }
        }
    }

    private func syncDraftsForCurrentLesson() {
        guard let lesson = currentLesson else { return }
        editableCode = lesson.codeExample
        personalNotesDraft = lesson.personalNotes
        isEditingPlayground = false
        runResult = nil
    }

    private var courseHeader: some View {
        HStack(spacing: 14) {
            Image(systemName: "graduationcap.fill")
                .font(.title2)
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(path.docCategory.accentColor.gradient)
                .clipShape(RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(path.title)
                        .font(.title3.bold())
                    Text(path.category)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(path.docCategory.accentColor.opacity(0.16))
                        .foregroundStyle(path.docCategory.accentColor)
                        .clipShape(Capsule())
                    Text(path.level)
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.secondary.opacity(0.15))
                        .clipShape(Capsule())
                }
                if !path.subtitle.isEmpty {
                    Text(path.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 4) {
                Text("\(path.completedCount) / \(path.lessons.count) Steps Completed")
                    .font(.subheadline.weight(.semibold))
                ProgressView(value: path.progress)
                    .frame(width: 170)
                    .tint(path.progress >= 1.0 ? .green : .accentColor)
            }

            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    showStepsSidebar.toggle()
                }
            } label: {
                Image(systemName: "sidebar.left")
            }
            .buttonStyle(AegisSecondaryButtonStyle())
            .controlSize(.large)
            .help(showStepsSidebar ? "Hide Steps List" : "Show Steps List")

            Button {
                isAddingStep = true
            } label: {
                Label("Add Step", systemImage: "plus.circle.fill")
            }
            .buttonStyle(AegisPrimaryButtonStyle())
            .controlSize(.large)
            .help("Add a new lesson step")

            Menu {
                Button {
                    store.exportSingleCourse(path, asMarkdown: true)
                } label: {
                    Label("Export Course as Markdown (.md)...", systemImage: "doc.text")
                }
                Button {
                    store.exportSingleCourse(path, asMarkdown: false)
                } label: {
                    Label("Export Course as JSON (.json)...", systemImage: "curlybraces")
                }
                Divider()
                Button(role: .destructive) {
                    store.deleteLearningPath(path)
                } label: {
                    Label("Delete Course", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderedButton)
            .controlSize(.large)
            .help("Export or Delete Course")
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(.bar)
        .sheet(isPresented: $isAddingStep) {
            AddLessonSheet(path: path)
        }
        .sheet(item: $editingLesson) { lesson in
            AddLessonSheet(path: path, existingLesson: lesson)
        }
    }

    private var stepListSidebar: some View {
        List {
            Section("Steps (\(sortedLessons.count))") {
                ForEach(Array(sortedLessons.enumerated()), id: \.element.id) { idx, lesson in
                    let isSelected = lesson.id == currentLesson?.id
                    HStack(spacing: 10) {
                        Button {
                            store.toggleLessonCompleted(pathID: path.id, lessonID: lesson.id)
                        } label: {
                            Image(systemName: lesson.isCompleted ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 16))
                                .foregroundStyle(lesson.isCompleted ? .green : .secondary)
                        }
                        .buttonStyle(.plain)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text("Step \(idx + 1)")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                                if lesson.needsReview {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .font(.caption2)
                                        .foregroundStyle(.orange)
                                        .help("Flagged: Needs Review")
                                }
                            }
                            Text(lesson.title)
                                .font(.subheadline.weight(isSelected ? .semibold : .regular))
                                .lineLimit(2)
                        }
                    }
                    .padding(.vertical, 5)
                    .padding(.horizontal, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(isSelected ? Color.accentColor.opacity(0.14) : Color.clear)
                    )
                    .contentShape(Rectangle())
                    .onTapGesture {
                        selectedLessonID = lesson.id
                    }
                    .contextMenu {
                        Button {
                            editingLesson = lesson
                        } label: {
                            Label("Edit Step...", systemImage: "pencil")
                        }
                        if idx > 0 {
                            Button {
                                store.moveLesson(lessonID: lesson.id, inPathID: path.id, offset: -1)
                            } label: {
                                Label("Move Up", systemImage: "arrow.up")
                            }
                        }
                        if idx < sortedLessons.count - 1 {
                            Button {
                                store.moveLesson(lessonID: lesson.id, inPathID: path.id, offset: 1)
                            } label: {
                                Label("Move Down", systemImage: "arrow.down")
                            }
                        }
                        Divider()
                        Button(role: .destructive) {
                            store.deleteLesson(lessonID: lesson.id, inPathID: path.id)
                        } label: {
                            Label("Delete Step", systemImage: "trash")
                        }
                    }
                }
            }
        }
        .listStyle(.inset)
    }

    @ViewBuilder
    private var lessonContentPane: some View {
        if let lesson = currentLesson {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        // Title & Badges
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                Text("STEP \(currentIndex + 1) OF \(sortedLessons.count)")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Color.accentColor)
                                if lesson.needsReview {
                                    Label("Needs Review", systemImage: "exclamationmark.triangle.fill")
                                        .font(.caption.weight(.semibold))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 2)
                                        .background(Color.orange.opacity(0.18))
                                        .foregroundStyle(.orange)
                                        .clipShape(Capsule())
                                }
                                ForEach(lesson.tags, id: \.self) { tag in
                                    Text("#\(tag)")
                                        .font(.caption)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.secondary.opacity(0.14))
                                        .clipShape(Capsule())
                                }
                            }
                            HStack {
                                Text(lesson.title)
                                    .font(.title.bold())
                                Spacer()
                                Button {
                                    editingLesson = lesson
                                } label: {
                                    Label("Edit Step", systemImage: "pencil")
                                }
                                .buttonStyle(AegisSecondaryButtonStyle())
                                .controlSize(.regular)
                            }
                            if !lesson.summary.isEmpty {
                                Text(lesson.summary)
                                    .font(.title3)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Divider()

                        // Markdown Explanation
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(Array(lesson.contentMarkdown.components(separatedBy: "\n").enumerated()), id: \.offset) { _, line in
                                markdownLine(line)
                            }
                        }

                        // Interactive Code Example + Playground Runner
                        if !lesson.codeExample.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isEditingPlayground {
                            interactiveCodeBlock(for: lesson)
                        }

                        // Practice Exercise
                        if !lesson.exercisePrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Label("Practice Exercise", systemImage: "hammer.fill")
                                    .font(.headline)
                                    .foregroundStyle(.orange)
                                Text(inlineMarkdown(lesson.exercisePrompt))
                                    .font(.body)
                                    .textSelection(.enabled)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                            .background(Color.orange.opacity(0.1))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(Color.orange.opacity(0.35), lineWidth: 1)
                            )
                        }

                        // Self-Check Quiz
                        if !lesson.quiz.isEmpty {
                            quizSection(lesson.quiz)
                        }

                        // Personal Notes (Feynman Technique)
                        personalNotesSection(for: lesson)

                        // Official Reference URLs
                        if !lesson.referenceURLs.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Label("Official References (Click to open in tab)", systemImage: "globe")
                                    .font(.headline)
                                ForEach(lesson.referenceURLs, id: \.self) { url in
                                    Button {
                                        store.openURLInNewTab(title: lesson.title, urlString: url)
                                    } label: {
                                        HStack {
                                            Image(systemName: "arrow.up.right.square")
                                            Text(url).lineLimit(1)
                                            Spacer()
                                        }
                                        .padding(10)
                                        .background(Color.blue.opacity(0.08))
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                    }
                                    .buttonStyle(.plain)
                                    .foregroundStyle(.blue)
                                }
                            }
                        }
                    }
                    .padding(24)
                }

                Divider()

                // Bottom Step Navigation Bar
                HStack(spacing: 12) {
                    Button {
                        if currentIndex > 0 {
                            selectedLessonID = sortedLessons[currentIndex - 1].id
                        }
                    } label: {
                        Label("Previous", systemImage: "chevron.left")
                    }
                    .buttonStyle(AegisSecondaryButtonStyle())
                    .controlSize(.large)
                    .disabled(currentIndex <= 0)

                    Spacer()

                    Button {
                        store.toggleLessonNeedsReview(pathID: path.id, lessonID: lesson.id)
                    } label: {
                        Label(
                            lesson.needsReview ? "Flagged: Review" : "Needs Review",
                            systemImage: lesson.needsReview ? "exclamationmark.triangle.fill" : "exclamationmark.triangle"
                        )
                    }
                    .buttonStyle(AegisSecondaryButtonStyle())
                    .tint(lesson.needsReview ? .orange : .secondary)
                    .controlSize(.large)

                    Button {
                        store.toggleLessonCompleted(pathID: path.id, lessonID: lesson.id)
                    } label: {
                        Label(
                            lesson.isCompleted ? "Completed ✓" : "Mark Completed",
                            systemImage: lesson.isCompleted ? "checkmark.circle.fill" : "circle"
                        )
                    }
                    .buttonStyle(AegisPrimaryButtonStyle())
                    .tint(lesson.isCompleted ? .green : .accentColor)
                    .controlSize(.large)

                    Button {
                        if currentIndex < sortedLessons.count - 1 {
                            selectedLessonID = sortedLessons[currentIndex + 1].id
                        }
                    } label: {
                        Label("Next Step", systemImage: "chevron.right")
                    }
                    .buttonStyle(AegisSecondaryButtonStyle())
                    .controlSize(.large)
                    .disabled(currentIndex >= sortedLessons.count - 1)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(.bar)
            }
        } else {
            ContentUnavailableView("No Lessons Yet", systemImage: "book")
        }
    }

    // MARK: - Interactive Code Playground

    private func interactiveCodeBlock(for lesson: Lesson) -> some View {
        let availability = CodeRunnerService.availability(for: lesson.language)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Label("Code Playground (\(lesson.language))", systemImage: "chevron.left.forwardslash.chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()

                if isEditingPlayground && editableCode != lesson.codeExample {
                    Button("Reset") {
                        editableCode = lesson.codeExample
                        runResult = nil
                    }
                    .buttonStyle(AegisSecondaryButtonStyle())
                    .controlSize(.regular)
                }

                Button {
                    isEditingPlayground.toggle()
                } label: {
                    Label(isEditingPlayground ? "Preview" : "Edit & Try", systemImage: isEditingPlayground ? "eye" : "pencil")
                }
                .buttonStyle(AegisSecondaryButtonStyle())
                .controlSize(.regular)

                switch availability {
                case .available:
                    Button {
                        runPlaygroundCode(language: lesson.language)
                    } label: {
                        if isRunningCode {
                            ProgressView().controlSize(.small)
                        } else {
                            Label("Run Code", systemImage: "play.fill")
                                .font(.subheadline.weight(.semibold))
                        }
                    }
                    .buttonStyle(AegisPrimaryButtonStyle())
                    .tint(.green)
                    .controlSize(.regular)
                    .disabled(isRunningCode)

                case .missing(_, let installHint, let onlineURL):
                    if let onlineURL {
                        Button {
                            let codeToCopy = isEditingPlayground ? editableCode : lesson.codeExample
                            store.copyToClipboard(codeToCopy, label: "Code copied! Paste into Online Playground.")
                            store.openURLInNewTab(title: "\(lesson.language.capitalized) Playground", urlString: onlineURL)
                        } label: {
                            Label("Run Online", systemImage: "globe")
                                .font(.subheadline.weight(.semibold))
                        }
                        .buttonStyle(AegisPrimaryButtonStyle())
                        .tint(.blue)
                        .controlSize(.regular)
                    }
                    if installHint == "xcode-select --install" {
                        Button {
                            CodeRunnerService.triggerCommandLineToolsInstall()
                            store.showToast("Started Apple Command Line Tools installer")
                        } label: {
                            Label("Install Tools", systemImage: "arrow.down.circle")
                        }
                        .buttonStyle(AegisSecondaryButtonStyle())
                        .controlSize(.regular)
                    }
                }

                Button {
                    let codeToCopy = isEditingPlayground ? editableCode : lesson.codeExample
                    store.copyToClipboard(codeToCopy, label: "Code copied!")
                    copiedCode = true
                    Task {
                        try? await Task.sleep(for: .seconds(1.6))
                        copiedCode = false
                    }
                } label: {
                    Label(copiedCode ? "Copied!" : "Copy", systemImage: copiedCode ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(AegisSecondaryButtonStyle())
                .controlSize(.regular)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color(nsColor: .controlBackgroundColor))

            if case .missing(let reason, _, _) = availability {
                Divider()
                HStack(spacing: 8) {
                    Image(systemName: "info.circle")
                        .foregroundStyle(.secondary)
                    Text(reason)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(Color.secondary.opacity(0.06))
            }

            Divider()

            if isEditingPlayground {
                TextEditor(text: $editableCode)
                    .font(.system(size: 13.5, design: .monospaced))
                    .frame(minHeight: 190)
                    .padding(10)
                    .background(Color(nsColor: .textBackgroundColor))
            } else {
                ScrollView(.horizontal, showsIndicators: true) {
                    Text(SyntaxHighlighter.highlight(editableCode, language: lesson.language))
                        .textSelection(.enabled)
                        .padding(14)
                }
                .background(Color(nsColor: .textBackgroundColor))
            }

            if let result = runResult {
                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label(
                            result.exitCode == 0
                                ? "\(result.engineLabel) · OK (\(result.durationMs)ms)"
                                : "\(result.engineLabel) · Exit \(result.exitCode) (\(result.durationMs)ms)",
                            systemImage: result.exitCode == 0 ? "terminal.fill" : "exclamationmark.triangle.fill"
                        )
                        .font(.caption.weight(.bold))
                        .foregroundStyle(result.exitCode == 0 ? .green : .red)
                        Spacer()
                        Button("Clear") { runResult = nil }
                            .buttonStyle(.borderless)
                            .font(.caption)
                    }
                    Text(result.combinedOutput)
                        .font(.system(size: 13, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(12)
                .background(Color.black.opacity(0.06))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.secondary.opacity(0.24), lineWidth: 1)
        )
    }

    private func runPlaygroundCode(language: String) {
        let code = editableCode
        isRunningCode = true
        Task {
            let res = await CodeRunnerService.run(code: code, language: language)
            await MainActor.run {
                runResult = res
                isRunningCode = false
            }
        }
    }

    // MARK: - Self-Check Quiz

    private func quizSection(_ questions: [QuizQuestion]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Self-Check Quiz", systemImage: "checkmark.seal.fill")
                .font(.headline)
                .foregroundStyle(.purple)

            ForEach(Array(questions.enumerated()), id: \.element.id) { qIdx, q in
                VStack(alignment: .leading, spacing: 8) {
                    Text("\(qIdx + 1). \(q.question)")
                        .font(.body.weight(.semibold))

                    let chosen = selectedAnswers[q.id]
                    ForEach(Array(q.options.enumerated()), id: \.offset) { optIdx, option in
                        let isChosen = chosen == optIdx
                        let isCorrect = optIdx == q.correctIndex
                        let bgColor: Color = {
                            guard chosen != nil else { return Color.secondary.opacity(0.08) }
                            if isCorrect { return Color.green.opacity(0.18) }
                            if isChosen && !isCorrect { return Color.red.opacity(0.18) }
                            return Color.secondary.opacity(0.05)
                        }()

                        Button {
                            selectedAnswers[q.id] = optIdx
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: isChosen ? (isCorrect ? "checkmark.circle.fill" : "xmark.circle.fill") : "circle")
                                    .foregroundStyle(isChosen ? (isCorrect ? .green : .red) : .secondary)
                                Text(option)
                                    .font(.subheadline)
                                    .multilineTextAlignment(.leading)
                                Spacer()
                            }
                            .padding(10)
                            .background(bgColor)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                    }

                    if chosen != nil && !q.explanation.isEmpty {
                        Text("Explanation: \(q.explanation)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.top, 2)
                    }
                }
                .padding(14)
                .background(Color(nsColor: .controlBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(Color.purple.opacity(0.22), lineWidth: 1)
                )
            }
        }
    }

    // MARK: - Personal Notes (Feynman Takeaway)

    private func personalNotesSection(for lesson: Lesson) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("My Notes (Write in your own words)", systemImage: "note.text")
                    .font(.headline)
                Spacer()
                if personalNotesDraft != lesson.personalNotes {
                    Button("Save Notes") {
                        store.updateLessonPersonalNotes(pathID: path.id, lessonID: lesson.id, notes: personalNotesDraft)
                        store.showToast("Saved personal notes")
                    }
                    .buttonStyle(AegisPrimaryButtonStyle())
                    .controlSize(.small)
                }
            }
            TextEditor(text: $personalNotesDraft)
                .font(.body)
                .frame(minHeight: 75)
                .padding(8)
                .background(Color(nsColor: .textBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.secondary.opacity(0.22), lineWidth: 1)
                )
        }
    }

    @ViewBuilder
    private func markdownLine(_ line: String) -> some View {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty {
            Spacer().frame(height: 4)
        } else if trimmed.hasPrefix("### ") {
            Text(inlineMarkdown(String(trimmed.dropFirst(4)))).font(.title3.bold()).padding(.top, 6)
        } else if trimmed.hasPrefix("## ") {
            Text(inlineMarkdown(String(trimmed.dropFirst(3)))).font(.title2.bold()).padding(.top, 8)
        } else if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
            HStack(alignment: .top, spacing: 8) {
                Text("•").foregroundStyle(.secondary)
                Text(inlineMarkdown(String(trimmed.dropFirst(2)))).font(.body).textSelection(.enabled)
            }
        } else {
            Text(inlineMarkdown(trimmed)).font(.body).textSelection(.enabled)
        }
    }

    private func inlineMarkdown(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text)) ?? AttributedString(text)
    }
}
