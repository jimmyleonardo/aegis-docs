import SwiftUI

struct NewLearningPathSheet: View {
    @Environment(DocStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var subtitle = ""
    @State private var category: DocCategory = .swift
    @State private var level = "Beginner"
    @State private var firstStepTitle = "Getting Started"
    @State private var firstStepContent = ""
    @State private var firstStepCode = ""

    private let levels = ["Beginner", "Intermediate", "Advanced"]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("New Step-by-Step Learning Path")
                    .font(.headline)
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Create Course") {
                    let lesson = Lesson(
                        order: 1,
                        title: firstStepTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Step 1" : firstStepTitle,
                        contentMarkdown: firstStepContent.isEmpty ? "Write your step-by-step explanation here." : firstStepContent,
                        codeExample: firstStepCode,
                        language: category.defaultLanguage
                    )
                    let path = LearningPath(
                        title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                        subtitle: subtitle.trimmingCharacters(in: .whitespacesAndNewlines),
                        category: category.rawValue,
                        level: level,
                        lessons: [lesson]
                    )
                    store.addLearningPath(path)
                    dismiss()
                }
                .buttonStyle(AegisPrimaryButtonStyle())
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.defaultAction)
            }
            .padding(16)
            .background(.bar)

            Divider()

            Form {
                Section("Course Details") {
                    TextField("Course Title (e.g., Swift Concurrency Mastery)", text: $title)
                    TextField("Short Subtitle / Goal", text: $subtitle)
                    Picker("Category", selection: $category) {
                        ForEach(DocCategory.allCases) { c in
                            Label(c.rawValue, systemImage: c.systemImage).tag(c)
                        }
                    }
                    HStack(spacing: 6) {
                        ForEach(levels, id: \.self) { lv in
                            AegisFilterPillButton(title: lv, isSelected: level == lv) {
                                level = lv
                            }
                        }
                    }
                }

                Section("Step 1 (You can add more steps anytime)") {
                    TextField("Step 1 Title", text: $firstStepTitle)
                    TextEditor(text: $firstStepContent)
                        .font(.system(.body, design: .monospaced))
                        .frame(minHeight: 100)
                    TextEditor(text: $firstStepCode)
                        .font(.system(size: 13, design: .monospaced))
                        .frame(minHeight: 100)
                }
            }
            .formStyle(.grouped)
        }
        .frame(width: 580, height: 600)
    }
}

struct AddLessonSheet: View {
    @Environment(DocStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let path: LearningPath
    let existingLesson: Lesson?

    @State private var title: String
    @State private var summary: String
    @State private var contentMarkdown: String
    @State private var codeExample: String
    @State private var language: String
    @State private var exercisePrompt: String
    @State private var referenceURL: String
    @State private var tagsText: String

    init(path: LearningPath, existingLesson: Lesson? = nil) {
        self.path = path
        self.existingLesson = existingLesson
        _title = State(initialValue: existingLesson?.title ?? "")
        _summary = State(initialValue: existingLesson?.summary ?? "")
        _contentMarkdown = State(initialValue: existingLesson?.contentMarkdown ?? "")
        _codeExample = State(initialValue: existingLesson?.codeExample ?? "")
        _language = State(initialValue: existingLesson?.language ?? path.docCategory.defaultLanguage)
        _exercisePrompt = State(initialValue: existingLesson?.exercisePrompt ?? "")
        _referenceURL = State(initialValue: existingLesson?.referenceURLs.first ?? "")
        _tagsText = State(initialValue: existingLesson?.tags.joined(separator: ", ") ?? "")
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(existingLesson == nil ? "Add Step to \"\(path.title)\"" : "Edit Step \(existingLesson!.order)")
                    .font(.headline)
                    .lineLimit(1)
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(existingLesson == nil ? "Add Step" : "Save Step") {
                    let refs = referenceURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? [] : [referenceURL.trimmingCharacters(in: .whitespacesAndNewlines)]
                    let tags = tagsText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                    if var updated = existingLesson {
                        updated.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        updated.summary = summary.trimmingCharacters(in: .whitespacesAndNewlines)
                        updated.contentMarkdown = contentMarkdown
                        updated.codeExample = codeExample
                        updated.language = language
                        updated.exercisePrompt = exercisePrompt
                        updated.referenceURLs = refs
                        updated.tags = tags
                        store.updateLesson(updated, inPathID: path.id)
                    } else {
                        let lesson = Lesson(
                            order: path.lessons.count + 1,
                            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                            summary: summary.trimmingCharacters(in: .whitespacesAndNewlines),
                            contentMarkdown: contentMarkdown,
                            codeExample: codeExample,
                            language: language,
                            exercisePrompt: exercisePrompt,
                            referenceURLs: refs,
                            tags: tags
                        )
                        store.addLesson(lesson, toPathID: path.id)
                    }
                    dismiss()
                }
                .buttonStyle(AegisPrimaryButtonStyle())
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.defaultAction)
            }
            .padding(16)
            .background(.bar)

            Divider()

            Form {
                Section("Step Info") {
                    TextField("Step Title", text: $title)
                    TextField("Short Summary", text: $summary)
                    Picker("Code Language", selection: $language) {
                        ForEach(SyntaxHighlighter.supportedLanguages, id: \.self) { Text($0).tag($0) }
                    }
                    TextField("Tags (comma separated)", text: $tagsText)
                    TextField("Optional Official Reference URL", text: $referenceURL)
                }
                Section("Explanation (Markdown)") {
                    TextEditor(text: $contentMarkdown)
                        .font(.system(.body, design: .monospaced))
                        .frame(minHeight: 110)
                }
                Section("Code Example") {
                    TextEditor(text: $codeExample)
                        .font(.system(size: 13, design: .monospaced))
                        .frame(minHeight: 110)
                }
                Section("Practice Exercise") {
                    TextField("Hands-on task for practice...", text: $exercisePrompt)
                }
            }
            .formStyle(.grouped)
        }
        .frame(width: 600, height: 660)
    }
}
