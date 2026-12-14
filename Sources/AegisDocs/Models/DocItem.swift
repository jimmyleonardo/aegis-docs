import Foundation
import SwiftUI

enum DocItemKind: String, Codable, CaseIterable, Identifiable {
    case note = "note"
    case url = "url"
    case snippet = "snippet"
    case cheatSheet = "cheatSheet"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .note: return "Markdown Note"
        case .url: return "URL / Tutorial"
        case .snippet: return "Code Snippet"
        case .cheatSheet: return "Cheat Sheet"
        }
    }

    var shortLabel: String {
        switch self {
        case .note: return "MD"
        case .url: return "URL"
        case .snippet: return "Snippet"
        case .cheatSheet: return "Cheat Sheet"
        }
    }

    var systemImage: String {
        switch self {
        case .note: return "doc.richtext"
        case .url: return "globe"
        case .snippet: return "chevron.left.forwardslash.chevron.right"
        case .cheatSheet: return "list.bullet.rectangle.portrait"
        }
    }

    var badgeColor: Color {
        switch self {
        case .note: return Color(red: 0.56, green: 0.44, blue: 1.0)
        case .url: return .blue
        case .snippet: return .purple
        case .cheatSheet: return .orange
        }
    }
}

enum DocCategory: String, Codable, CaseIterable, Identifiable {
    case swift = "Swift"
    case swiftUI = "SwiftUI"
    case ios = "iOS SDK"
    case android = "Android"
    case kotlin = "Kotlin"
    case flutter = "Flutter"
    case python = "Python"
    case web = "Web & TS"
    case go = "Go"
    case rust = "Rust"
    case java = "Java"
    case cpp = "C / C++"
    case database = "SQL & DB"
    case devops = "DevOps & CLI"
    case other = "Other"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .swift: return "swift"
        case .swiftUI: return "square.stack.3d.up"
        case .ios: return "iphone"
        case .android: return "cpu"
        case .kotlin: return "k.square"
        case .flutter: return "wind"
        case .python: return "chevron.left.forwardslash.chevron.right"
        case .web: return "network"
        case .go: return "bolt.horizontal"
        case .rust: return "gearshape.2"
        case .java: return "cup.and.saucer"
        case .cpp: return "memorychip"
        case .database: return "cylinder.split.1x2"
        case .devops: return "terminal"
        case .other: return "folder"
        }
    }

    var accentColor: Color {
        switch self {
        case .swift: return .orange
        case .swiftUI: return .blue
        case .ios: return .indigo
        case .android: return .green
        case .kotlin: return .purple
        case .flutter: return .cyan
        case .python: return .yellow
        case .web: return .teal
        case .go: return .mint
        case .rust: return .brown
        case .java: return .red
        case .cpp: return .pink
        case .database: return .blue
        case .devops: return .gray
        case .other: return .secondary
        }
    }

    var defaultLanguage: String {
        switch self {
        case .swift, .swiftUI, .ios: return "swift"
        case .android, .kotlin: return "kotlin"
        case .flutter: return "dart"
        case .python: return "python"
        case .web: return "typescript"
        case .go: return "go"
        case .rust: return "rust"
        case .java: return "java"
        case .cpp: return "cpp"
        case .database: return "sql"
        case .devops: return "bash"
        case .other: return "markdown"
        }
    }
}

enum DocPageStatus: String, Codable, CaseIterable, Identifiable, Hashable {
    case draft = "Draft"
    case active = "Active"
    case review = "In Review"
    case done = "Done"

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .draft: return .secondary
        case .active: return .blue
        case .review: return .orange
        case .done: return .green
        }
    }

    var icon: String {
        switch self {
        case .draft: return "pencil.circle"
        case .active: return "bolt.circle"
        case .review: return "eye.circle"
        case .done: return "checkmark.circle"
        }
    }
}

struct DocItem: Identifiable, Codable, Hashable {
    var id: UUID
    var title: String
    var subtitle: String
    var kind: DocItemKind
    var category: DocCategory
    var urlString: String?
    var code: String
    var language: String
    var notesMarkdown: String
    var tags: [String]
    var folderName: String?
    var docStatus: DocPageStatus?
    var sourceFilePath: String?
    var sourceGitCommit: String?
    var contentHash: String?
    var lastSyncedAt: Date?
    var isFavorite: Bool
    var hasOfflineArchive: Bool
    var createdAt: Date
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        title: String,
        subtitle: String = "",
        kind: DocItemKind = .url,
        category: DocCategory = .swift,
        urlString: String? = nil,
        code: String = "",
        language: String? = nil,
        notesMarkdown: String = "",
        tags: [String] = [],
        folderName: String? = nil,
        docStatus: DocPageStatus? = nil,
        sourceFilePath: String? = nil,
        sourceGitCommit: String? = nil,
        contentHash: String? = nil,
        lastSyncedAt: Date? = nil,
        isFavorite: Bool = false,
        hasOfflineArchive: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.kind = kind
        self.category = category
        self.urlString = urlString
        self.code = code
        self.language = language ?? category.defaultLanguage
        self.notesMarkdown = notesMarkdown
        self.tags = tags
        self.folderName = folderName
        self.docStatus = docStatus
        self.sourceFilePath = sourceFilePath
        self.sourceGitCommit = sourceGitCommit
        self.contentHash = contentHash
        self.lastSyncedAt = lastSyncedAt
        self.isFavorite = isFavorite
        self.hasOfflineArchive = hasOfflineArchive
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var validURL: URL? {
        guard let raw = urlString?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        if let url = URL(string: raw), url.scheme != nil {
            return url
        }
        return URL(string: "https://\(raw)")
    }
}

struct LocalDocFolder: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var path: String
    var addedAt: Date

    init(id: UUID = UUID(), name: String, path: String, addedAt: Date = Date()) {
        self.id = id
        self.name = name
        self.path = path
        self.addedAt = addedAt
    }
}

struct LocalDocFile: Identifiable, Hashable {
    var id: String { filePath }
    let folderName: String
    let relativePath: String
    let filePath: String
    let fileExtension: String
}

enum SidebarFilter: Hashable, Identifiable {
    case all
    case learnPaths
    case localFolders
    case favorites
    case kind(DocItemKind)
    case offlineSaved
    case category(DocCategory)
    case tag(String)

    var id: String {
        switch self {
        case .all: return "all"
        case .learnPaths: return "learn-paths"
        case .localFolders: return "local-folders"
        case .favorites: return "favorites"
        case .kind(let k): return "kind-\(k.rawValue)"
        case .offlineSaved: return "offline"
        case .category(let c): return "cat-\(c.rawValue)"
        case .tag(let t): return "tag-\(t)"
        }
    }

    var title: String {
        switch self {
        case .all: return "All Docs"
        case .learnPaths: return "Learn (Step-by-Step)"
        case .localFolders: return "Local Docs"
        case .favorites: return "Favorites"
        case .kind(let k): return k.displayName
        case .offlineSaved: return "Saved Offline"
        case .category(let c): return c.rawValue
        case .tag(let t): return "#\(t)"
        }
    }
}

enum WorkspaceTabContentKind: String, Codable, Hashable {
    case note
    case url
    case snippet
    case cheatSheet
    case learningPath
    case localFile
    case dashboard
    case playground
    case graph
    case blueprint
    case canvas

    var systemImage: String {
        switch self {
        case .note: return "doc.richtext"
        case .url: return "globe"
        case .snippet: return "chevron.left.forwardslash.chevron.right"
        case .cheatSheet: return "list.bullet.rectangle.portrait"
        case .learningPath: return "graduationcap.fill"
        case .localFile: return "doc.text.fill"
        case .dashboard: return "square.grid.2x2.fill"
        case .playground: return "play.rectangle.fill"
        case .graph: return "point.3.connected.trianglepath.dotted"
        case .blueprint: return "compass.drawing"
        case .canvas: return "rectangle.3.group"
        }
    }
}

struct WorkspaceTab: Identifiable, Hashable {
    let id: UUID
    var itemID: UUID?
    var learningPathID: UUID?
    var blueprintID: UUID?
    var localFilePath: String?
    var title: String
    var tabKind: WorkspaceTabContentKind
    var urlString: String?

    init(id: UUID = UUID(), item: DocItem) {
        self.id = id
        self.itemID = item.id
        self.learningPathID = nil
        self.localFilePath = nil
        self.title = item.title
        switch item.kind {
        case .note: self.tabKind = .note
        case .url: self.tabKind = .url
        case .snippet: self.tabKind = .snippet
        case .cheatSheet: self.tabKind = .cheatSheet
        }
        self.urlString = item.urlString
    }

    init(id: UUID = UUID(), learningPath: LearningPath) {
        self.id = id
        self.itemID = nil
        self.learningPathID = learningPath.id
        self.localFilePath = nil
        self.title = learningPath.title
        self.tabKind = .learningPath
        self.urlString = nil
    }

    init(id: UUID = UUID(), localFile: LocalDocFile) {
        self.id = id
        self.itemID = nil
        self.learningPathID = nil
        self.localFilePath = localFile.filePath
        self.title = URL(fileURLWithPath: localFile.filePath).lastPathComponent
        self.tabKind = .localFile
        self.urlString = nil
    }

    init(id: UUID = UUID(), title: String, urlString: String) {
        self.id = id
        self.itemID = nil
        self.learningPathID = nil
        self.localFilePath = nil
        self.title = title
        self.tabKind = .url
        self.urlString = urlString
    }

    static func dashboardTab() -> WorkspaceTab {
        var tab = WorkspaceTab(title: "Dashboard", urlString: "")
        tab.tabKind = .dashboard
        tab.urlString = nil
        return tab
    }

    static func playgroundTab() -> WorkspaceTab {
        var tab = WorkspaceTab(title: "Playground", urlString: "")
        tab.tabKind = .playground
        tab.urlString = nil
        return tab
    }

    static func graphTab() -> WorkspaceTab {
        var tab = WorkspaceTab(title: "Knowledge Graph", urlString: "")
        tab.tabKind = .graph
        tab.urlString = nil
        return tab
    }

    static func canvasTab() -> WorkspaceTab {
        var tab = WorkspaceTab(title: "Architecture Canvas", urlString: "")
        tab.tabKind = .canvas
        tab.urlString = nil
        return tab
    }

    init(id: UUID = UUID(), blueprint: ProjectBlueprint) {
        self.id = id
        self.itemID = nil
        self.learningPathID = nil
        self.blueprintID = blueprint.id
        self.localFilePath = nil
        self.title = blueprint.title
        self.tabKind = .blueprint
        self.urlString = nil
    }
}

struct AegisDocsExportBundle: Codable {
    var version: Int = 2
    var exportedAt: Date = Date()
    var items: [DocItem]
    var learningPaths: [LearningPath]?
}

enum AppThemeMode: String, Codable, CaseIterable, Identifiable {
    case system = "system"
    case light = "light"
    case dark = "dark"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    var systemImage: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max.fill"
        case .dark: return "moon.fill"
        }
    }

    var preferredColorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}
