import Foundation

struct QuizQuestion: Identifiable, Codable, Hashable {
    var id: UUID
    var question: String
    var options: [String]
    var correctIndex: Int
    var explanation: String

    init(
        id: UUID = UUID(),
        question: String,
        options: [String],
        correctIndex: Int,
        explanation: String = ""
    ) {
        self.id = id
        self.question = question
        self.options = options
        self.correctIndex = correctIndex
        self.explanation = explanation
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        self.question = (try? c.decode(String.self, forKey: .question)) ?? ""
        self.options = (try? c.decode([String].self, forKey: .options)) ?? []
        self.correctIndex = (try? c.decode(Int.self, forKey: .correctIndex)) ?? 0
        self.explanation = (try? c.decode(String.self, forKey: .explanation)) ?? ""
    }
}

struct Lesson: Identifiable, Codable, Hashable {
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
    var needsReview: Bool
    var personalNotes: String
    var quiz: [QuizQuestion]
    var tags: [String]

    init(
        id: UUID = UUID(),
        order: Int,
        title: String,
        summary: String = "",
        contentMarkdown: String,
        codeExample: String = "",
        language: String = "swift",
        exercisePrompt: String = "",
        referenceURLs: [String] = [],
        isCompleted: Bool = false,
        needsReview: Bool = false,
        personalNotes: String = "",
        quiz: [QuizQuestion] = [],
        tags: [String] = []
    ) {
        self.id = id
        self.order = order
        self.title = title
        self.summary = summary
        self.contentMarkdown = contentMarkdown
        self.codeExample = codeExample
        self.language = language
        self.exercisePrompt = exercisePrompt
        self.referenceURLs = referenceURLs
        self.isCompleted = isCompleted
        self.needsReview = needsReview
        self.personalNotes = personalNotes
        self.quiz = quiz
        self.tags = tags
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        self.order = (try? c.decode(Int.self, forKey: .order)) ?? 1
        self.title = (try? c.decode(String.self, forKey: .title)) ?? ""
        self.summary = (try? c.decode(String.self, forKey: .summary)) ?? ""
        self.contentMarkdown = (try? c.decode(String.self, forKey: .contentMarkdown)) ?? ""
        self.codeExample = (try? c.decode(String.self, forKey: .codeExample)) ?? ""
        self.language = (try? c.decode(String.self, forKey: .language)) ?? "swift"
        self.exercisePrompt = (try? c.decode(String.self, forKey: .exercisePrompt)) ?? ""
        self.referenceURLs = (try? c.decode([String].self, forKey: .referenceURLs)) ?? []
        self.isCompleted = (try? c.decode(Bool.self, forKey: .isCompleted)) ?? false
        self.needsReview = (try? c.decode(Bool.self, forKey: .needsReview)) ?? false
        self.personalNotes = (try? c.decode(String.self, forKey: .personalNotes)) ?? ""
        self.quiz = (try? c.decode([QuizQuestion].self, forKey: .quiz)) ?? []
        self.tags = (try? c.decode([String].self, forKey: .tags)) ?? []
    }
}

struct LearningPath: Identifiable, Codable, Hashable {
    var id: UUID
    var title: String
    var subtitle: String
    var category: String
    var level: String
    var lessons: [Lesson]
    var tags: [String]
    var createdAt: Date
    var updatedAt: Date
    var lastOpenedAt: Date?

    init(
        id: UUID = UUID(),
        title: String,
        subtitle: String = "",
        category: String = "Swift",
        level: String = "Beginner",
        lessons: [Lesson] = [],
        tags: [String] = [],
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        lastOpenedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.category = category
        self.level = level
        self.lessons = lessons.sorted { $0.order < $1.order }
        self.tags = tags
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.lastOpenedAt = lastOpenedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        self.title = (try? c.decode(String.self, forKey: .title)) ?? ""
        self.subtitle = (try? c.decode(String.self, forKey: .subtitle)) ?? ""
        self.category = (try? c.decode(String.self, forKey: .category)) ?? "Swift"
        self.level = (try? c.decode(String.self, forKey: .level)) ?? "Beginner"
        self.lessons = ((try? c.decode([Lesson].self, forKey: .lessons)) ?? []).sorted { $0.order < $1.order }
        self.tags = (try? c.decode([String].self, forKey: .tags)) ?? []
        self.createdAt = (try? c.decode(Date.self, forKey: .createdAt)) ?? Date()
        self.updatedAt = (try? c.decode(Date.self, forKey: .updatedAt)) ?? Date()
        self.lastOpenedAt = try? c.decodeIfPresent(Date.self, forKey: .lastOpenedAt)
    }

    var completedCount: Int {
        lessons.filter(\.isCompleted).count
    }

    var needsReviewCount: Int {
        lessons.filter(\.needsReview).count
    }

    var progress: Double {
        guard !lessons.isEmpty else { return 0 }
        return Double(completedCount) / Double(lessons.count)
    }

    var docCategory: DocCategory {
        DocCategory.allCases.first { $0.rawValue.caseInsensitiveCompare(category) == .orderedSame } ?? .other
    }
}
