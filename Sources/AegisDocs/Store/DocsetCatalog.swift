import Foundation

struct DocsetPack: Identifiable {
    let id: String
    let name: String
    let subtitle: String
    let category: DocCategory
    let items: [DocItem]
}

enum DocsetCatalog {
    static let allPacks: [DocsetPack] = [
        // 1. Swift
        DocsetPack(
            id: "swift-core",
            name: "Swift & Concurrency",
            subtitle: "Official Swift Book, Standard Library, Concurrency Guide, URLSession & Cheat Sheet",
            category: .swift,
            items: [
                DocItem(
                    title: "The Swift Programming Language",
                    subtitle: "Official Swift book: Basics, Generics, Protocols, Concurrency",
                    kind: .url,
                    category: .swift,
                    urlString: "https://docs.swift.org/swift-book/documentation/the-swift-programming-language/",
                    tags: ["official", "swift", "book"],
                    isFavorite: true
                ),
                DocItem(
                    title: "Swift Standard Library",
                    subtitle: "Array, Dictionary, String, Optional, Collection API",
                    kind: .url,
                    category: .swift,
                    urlString: "https://developer.apple.com/documentation/swift/swift-standard-library",
                    tags: ["official", "stdlib", "swift"]
                ),
                DocItem(
                    title: "Swift Concurrency Guide",
                    subtitle: "async/await, Task, TaskGroup, Actors, Sendable",
                    kind: .url,
                    category: .swift,
                    urlString: "https://docs.swift.org/swift-book/documentation/the-swift-programming-language/concurrency/",
                    tags: ["concurrency", "async", "swift"]
                ),
                DocItem(
                    title: "Swift Async/Await URLSession Fetcher",
                    subtitle: "Generic JSON decoder with URLSession & async/await",
                    kind: .snippet,
                    category: .swift,
                    urlString: "https://developer.apple.com/documentation/foundation/urlsession",
                    code: """
                    import Foundation

                    struct APIClient {
                        func fetch<T: Decodable>(_ url: URL) async throws -> T {
                            let (data, response) = try await URLSession.shared.data(from: url)
                            guard let http = response as? HTTPURLResponse,
                                  (200...299).contains(http.statusCode) else {
                                throw URLError(.badServerResponse)
                            }
                            let decoder = JSONDecoder()
                            decoder.keyDecodingStrategy = .convertFromSnakeCase
                            return try decoder.decode(T.self, from: data)
                        }
                    }
                    """,
                    language: "swift",
                    notesMarkdown: "Use inside a SwiftUI `.task { ... }` modifier so requests cancel automatically when the view disappears.",
                    tags: ["networking", "async-await", "urlsession"],
                    isFavorite: true
                ),
                DocItem(
                    title: "Swift Concurrency Cheat Sheet",
                    subtitle: "Quick reference: async let, TaskGroup, Actor, @MainActor",
                    kind: .cheatSheet,
                    category: .swift,
                    code: """
                    // 1. Parallel fixed tasks
                    async let a = fetchA()
                    async let b = fetchB()
                    let (resA, resB) = try await (a, b)

                    // 2. Dynamic parallelism
                    let items = try await withThrowingTaskGroup(of: Data.self) { group in
                        for url in urls {
                            group.addTask { try await URLSession.shared.data(from: url).0 }
                        }
                        var out: [Data] = []
                        for try await data in group { out.append(data) }
                        return out
                    }

                    // 3. Thread-safe state
                    actor Cache<K: Hashable, V> {
                        private var map: [K: V] = [:]
                        func get(_ k: K) -> V? { map[k] }
                        func set(_ v: V, for k: K) { map[k] = v }
                    }
                    """,
                    language: "swift",
                    tags: ["cheatsheet", "concurrency", "swift"]
                )
            ]
        ),

        // 2. SwiftUI & iOS SDK
        DocsetPack(
            id: "swiftui-ios",
            name: "SwiftUI & iOS SDK",
            subtitle: "SwiftUI Docs, Hacking with SwiftUI, Apple HIG, UIKit & @Observable Snippet",
            category: .swiftUI,
            items: [
                DocItem(
                    title: "SwiftUI Official Documentation",
                    subtitle: "Views, Layouts, State, Navigation & Modifiers",
                    kind: .url,
                    category: .swiftUI,
                    urlString: "https://developer.apple.com/documentation/swiftui",
                    tags: ["official", "swiftui"],
                    isFavorite: true
                ),
                DocItem(
                    title: "Hacking with Swift — SwiftUI by Example",
                    subtitle: "Step-by-step SwiftUI tutorials & practical examples",
                    kind: .url,
                    category: .swiftUI,
                    urlString: "https://www.hackingwithswift.com/quick-start/swiftui",
                    tags: ["tutorial", "swiftui", "examples"]
                ),
                DocItem(
                    title: "Apple Human Interface Guidelines",
                    subtitle: "iOS & macOS UI/UX design patterns",
                    kind: .url,
                    category: .ios,
                    urlString: "https://developer.apple.com/design/human-interface-guidelines/",
                    tags: ["hig", "design", "ios"]
                ),
                DocItem(
                    title: "UIKit Documentation",
                    subtitle: "UIViewController, UITableView, UICollectionView",
                    kind: .url,
                    category: .ios,
                    urlString: "https://developer.apple.com/documentation/uikit",
                    tags: ["uikit", "ios"]
                ),
                DocItem(
                    title: "SwiftUI @Observable ViewModel Pattern",
                    subtitle: "Modern macOS 14+ / iOS 17+ Observation macro",
                    kind: .snippet,
                    category: .swiftUI,
                    urlString: "https://developer.apple.com/documentation/observation",
                    code: """
                    import SwiftUI
                    import Observation

                    @Observable
                    @MainActor
                    final class ArticleViewModel {
                        var articles: [String] = []
                        var isLoading = false

                        func load() async {
                            isLoading = true
                            defer { isLoading = false }
                            articles = ["Swift 6", "SwiftUI NavigationStack"]
                        }
                    }
                    """,
                    language: "swift",
                    tags: ["swiftui", "observation", "mvvm"]
                )
            ]
        ),

        // 3. Android & Jetpack Compose
        DocsetPack(
            id: "android-compose",
            name: "Android & Jetpack Compose",
            subtitle: "Android Docs, Jetpack Compose, Architecture Guide, StateFlow & ADB CLI",
            category: .android,
            items: [
                DocItem(
                    title: "Android Developers — Docs & Guides",
                    subtitle: "Official Android platform guides & Jetpack APIs",
                    kind: .url,
                    category: .android,
                    urlString: "https://developer.android.com/docs",
                    tags: ["official", "android", "jetpack"],
                    isFavorite: true
                ),
                DocItem(
                    title: "Jetpack Compose Documentation",
                    subtitle: "Declarative UI toolkit for Android: Layouts, State, Navigation",
                    kind: .url,
                    category: .android,
                    urlString: "https://developer.android.com/develop/ui/compose/documentation",
                    tags: ["compose", "android", "tutorial"],
                    isFavorite: true
                ),
                DocItem(
                    title: "Android App Architecture Guide",
                    subtitle: "MVVM, Unidirectional Data Flow (UDF), ViewModel & Repository",
                    kind: .url,
                    category: .android,
                    urlString: "https://developer.android.com/topic/architecture",
                    tags: ["architecture", "mvvm", "android"]
                ),
                DocItem(
                    title: "Jetpack Compose ViewModel + StateFlow",
                    subtitle: "UDF pattern with collectAsStateWithLifecycle",
                    kind: .snippet,
                    category: .android,
                    urlString: "https://developer.android.com/develop/ui/compose/state",
                    code: """
                    data class UiState(
                        val items: List<String> = emptyList(),
                        val isLoading: Boolean = false
                    )

                    class MainViewModel : ViewModel() {
                        private val _uiState = MutableStateFlow(UiState())
                        val uiState: StateFlow<UiState> = _uiState.asStateFlow()

                        fun refresh() {
                            viewModelScope.launch {
                                _uiState.update { it.copy(isLoading = true) }
                                _uiState.update { it.copy(items = listOf("Compose", "Room"), isLoading = false) }
                            }
                        }
                    }
                    """,
                    language: "kotlin",
                    tags: ["compose", "stateflow", "viewmodel", "android"],
                    isFavorite: true
                ),
                DocItem(
                    title: "ADB & Gradle Android CLI Cheat Sheet",
                    subtitle: "Essential commands for adb, logcat, deep links & Gradle",
                    kind: .cheatSheet,
                    category: .android,
                    code: """
                    adb devices -l
                    adb install -r app-debug.apk
                    adb logcat -s MyTag:D *:S
                    adb shell am start -W -a android.intent.action.VIEW -d "myapp://detail/42"
                    ./gradlew assembleDebug
                    ./gradlew testDebugUnitTest
                    """,
                    language: "bash",
                    tags: ["cheatsheet", "adb", "gradle", "android"]
                )
            ]
        ),

        // 4. Kotlin & Coroutines
        DocsetPack(
            id: "kotlin-coroutines",
            name: "Kotlin & Coroutines",
            subtitle: "Kotlin Official Docs, Coroutines, Flow, Collections & Parallel Async Snippet",
            category: .kotlin,
            items: [
                DocItem(
                    title: "Kotlin Official Documentation",
                    subtitle: "Language reference, Multiplatform, Standard Library",
                    kind: .url,
                    category: .kotlin,
                    urlString: "https://kotlinlang.org/docs/home.html",
                    tags: ["official", "kotlin"]
                ),
                DocItem(
                    title: "Kotlin Coroutines Guide",
                    subtitle: "Structured concurrency, Dispatchers, Channels & Flow",
                    kind: .url,
                    category: .kotlin,
                    urlString: "https://kotlinlang.org/docs/coroutines-guide.html",
                    tags: ["coroutines", "flow", "kotlin", "tutorial"]
                ),
                DocItem(
                    title: "Kotlin Coroutines Parallel Async",
                    subtitle: "Run multiple suspend functions concurrently with coroutineScope",
                    kind: .snippet,
                    category: .kotlin,
                    urlString: "https://kotlinlang.org/docs/composing-suspending-functions.html",
                    code: """
                    suspend fun loadDashboard(): Dashboard = coroutineScope {
                        val profile = async { api.getProfile() }
                        val feeds = async { api.getFeeds() }
                        Dashboard(profile.await(), feeds.await())
                    }
                    """,
                    language: "kotlin",
                    tags: ["coroutines", "async", "kotlin"]
                )
            ]
        ),

        // 5. Flutter & Dart
        DocsetPack(
            id: "flutter-dart",
            name: "Flutter & Dart",
            subtitle: "Flutter Docs, Widget Catalog, Dart Language Tour & Pub.dev",
            category: .flutter,
            items: [
                DocItem(
                    title: "Flutter Documentation",
                    subtitle: "Build multi-platform apps from a single codebase",
                    kind: .url,
                    category: .flutter,
                    urlString: "https://docs.flutter.dev/",
                    tags: ["flutter", "dart", "mobile"]
                ),
                DocItem(
                    title: "Flutter Widget Catalog",
                    subtitle: "Layout, Material, Cupertino & Animation widgets",
                    kind: .url,
                    category: .flutter,
                    urlString: "https://docs.flutter.dev/ui/widgets",
                    tags: ["flutter", "widgets", "ui"]
                ),
                DocItem(
                    title: "Dart Language Tour",
                    subtitle: "Syntax, Null Safety, Async/Await, Streams & Isolates",
                    kind: .url,
                    category: .flutter,
                    urlString: "https://dart.dev/language",
                    tags: ["dart", "tutorial"]
                )
            ]
        ),

        // 6. Python
        DocsetPack(
            id: "python-core",
            name: "Python 3 & FastAPI",
            subtitle: "Official Python 3 Docs, Tutorial, FastAPI & Asyncio",
            category: .python,
            items: [
                DocItem(
                    title: "Python 3 Official Documentation",
                    subtitle: "Library Reference, Language Reference & Tutorial",
                    kind: .url,
                    category: .python,
                    urlString: "https://docs.python.org/3/",
                    tags: ["official", "python"]
                ),
                DocItem(
                    title: "The Python Tutorial",
                    subtitle: "Step-by-step official Python basics tutorial",
                    kind: .url,
                    category: .python,
                    urlString: "https://docs.python.org/3/tutorial/index.html",
                    tags: ["python", "tutorial", "beginner"]
                ),
                DocItem(
                    title: "FastAPI Documentation",
                    subtitle: "Modern, high-performance Python web API framework",
                    kind: .url,
                    category: .python,
                    urlString: "https://fastapi.tiangolo.com/",
                    tags: ["python", "fastapi", "backend"]
                )
            ]
        ),

        // 7. Web, React, Next.js & TypeScript
        DocsetPack(
            id: "web-ts",
            name: "Web, React, Next.js & TypeScript",
            subtitle: "MDN Web Docs, TypeScript Handbook, React Docs, Next.js & Tailwind CSS",
            category: .web,
            items: [
                DocItem(
                    title: "MDN Web Docs",
                    subtitle: "HTML, CSS, JavaScript & Web APIs reference",
                    kind: .url,
                    category: .web,
                    urlString: "https://developer.mozilla.org/en-US/docs/Web",
                    tags: ["mdn", "html", "css", "js"]
                ),
                DocItem(
                    title: "TypeScript Handbook",
                    subtitle: "Types, Generics, Utility Types & Narrowing",
                    kind: .url,
                    category: .web,
                    urlString: "https://www.typescriptlang.org/docs/handbook/intro.html",
                    tags: ["typescript", "web", "tutorial"]
                ),
                DocItem(
                    title: "React Official Docs",
                    subtitle: "Hooks, Components, Effects & State Management",
                    kind: .url,
                    category: .web,
                    urlString: "https://react.dev/learn",
                    tags: ["react", "web", "tutorial"]
                ),
                DocItem(
                    title: "Next.js Documentation",
                    subtitle: "App Router, Server Components, Routing & Deployment",
                    kind: .url,
                    category: .web,
                    urlString: "https://nextjs.org/docs",
                    tags: ["nextjs", "react", "web"]
                ),
                DocItem(
                    title: "Tailwind CSS Documentation",
                    subtitle: "Utility-first CSS framework reference",
                    kind: .url,
                    category: .web,
                    urlString: "https://tailwindcss.com/docs",
                    tags: ["tailwind", "css", "web"]
                )
            ]
        ),

        // 8. Go (Golang)
        DocsetPack(
            id: "golang",
            name: "Go (Golang)",
            subtitle: "Go Official Docs, Effective Go, Tour of Go & pkg.go.dev",
            category: .go,
            items: [
                DocItem(
                    title: "Go Official Documentation",
                    subtitle: "Tutorials, Effective Go, Standard Library & Modules",
                    kind: .url,
                    category: .go,
                    urlString: "https://go.dev/doc/",
                    tags: ["official", "go", "golang"]
                ),
                DocItem(
                    title: "A Tour of Go",
                    subtitle: "Interactive introduction to Go basics & goroutines",
                    kind: .url,
                    category: .go,
                    urlString: "https://go.dev/tour/welcome/1",
                    tags: ["go", "tutorial", "beginner"]
                ),
                DocItem(
                    title: "Go Package Discovery (pkg.go.dev)",
                    subtitle: "Search Go standard library & third-party packages",
                    kind: .url,
                    category: .go,
                    urlString: "https://pkg.go.dev/std",
                    tags: ["go", "stdlib", "packages"]
                )
            ]
        ),

        // 9. Rust
        DocsetPack(
            id: "rust-lang",
            name: "Rust Programming Language",
            subtitle: "The Rust Book, Rust by Example, std Docs & docs.rs",
            category: .rust,
            items: [
                DocItem(
                    title: "The Rust Programming Language (The Book)",
                    subtitle: "Ownership, Borrowing, Lifetimes, Traits & Async",
                    kind: .url,
                    category: .rust,
                    urlString: "https://doc.rust-lang.org/book/",
                    tags: ["rust", "book", "tutorial"]
                ),
                DocItem(
                    title: "Rust by Example",
                    subtitle: "Learn Rust with runnable annotated examples",
                    kind: .url,
                    category: .rust,
                    urlString: "https://doc.rust-lang.org/rust-by-example/",
                    tags: ["rust", "examples"]
                ),
                DocItem(
                    title: "Rust Standard Library (std)",
                    subtitle: "Official Rust std crate documentation",
                    kind: .url,
                    category: .rust,
                    urlString: "https://doc.rust-lang.org/std/",
                    tags: ["rust", "stdlib"]
                )
            ]
        ),

        // 10. Java & Spring Boot
        DocsetPack(
            id: "java-spring",
            name: "Java & Spring Boot",
            subtitle: "Oracle Java Tutorials, JDK API Docs & Spring Boot Guides",
            category: .java,
            items: [
                DocItem(
                    title: "Dev.java — Learn Java",
                    subtitle: "Official modern Java tutorials & language basics",
                    kind: .url,
                    category: .java,
                    urlString: "https://dev.java/learn/",
                    tags: ["java", "tutorial", "official"]
                ),
                DocItem(
                    title: "Spring Boot Documentation",
                    subtitle: "REST APIs, Spring Data JPA, Security & Configuration",
                    kind: .url,
                    category: .java,
                    urlString: "https://docs.spring.io/spring-boot/index.html",
                    tags: ["java", "spring", "backend"]
                )
            ]
        ),

        // 11. C / C++
        DocsetPack(
            id: "cpp-ref",
            name: "C & C++ Reference",
            subtitle: "cppreference.com & LearnCpp.com structured tutorials",
            category: .cpp,
            items: [
                DocItem(
                    title: "cppreference.com (C++ Standard Library)",
                    subtitle: "Comprehensive C and C++ reference",
                    kind: .url,
                    category: .cpp,
                    urlString: "https://en.cppreference.com/w/",
                    tags: ["cpp", "c", "reference"]
                ),
                DocItem(
                    title: "Learn C++ (learncpp.com)",
                    subtitle: "Free step-by-step modern C++ tutorial from scratch",
                    kind: .url,
                    category: .cpp,
                    urlString: "https://www.learncpp.com/",
                    tags: ["cpp", "tutorial", "beginner"]
                )
            ]
        ),

        // 12. SQL, PostgreSQL & Firebase
        DocsetPack(
            id: "sql-firebase",
            name: "PostgreSQL, SQLite & Firebase",
            subtitle: "PostgreSQL Docs, SQLite Reference & Firebase Guides",
            category: .database,
            items: [
                DocItem(
                    title: "PostgreSQL Documentation",
                    subtitle: "SQL syntax, Indexes, JSONB, Window Functions & Tuning",
                    kind: .url,
                    category: .database,
                    urlString: "https://www.postgresql.org/docs/current/",
                    tags: ["postgres", "sql", "database"]
                ),
                DocItem(
                    title: "SQLite Documentation",
                    subtitle: "SQL syntax, FTS5, Pragmas & C/Swift API",
                    kind: .url,
                    category: .database,
                    urlString: "https://www.sqlite.org/docs.html",
                    tags: ["sqlite", "sql", "database"]
                ),
                DocItem(
                    title: "Firebase Documentation",
                    subtitle: "Auth, Firestore, Cloud Functions, Crashlytics & Hosting",
                    kind: .url,
                    category: .database,
                    urlString: "https://firebase.google.com/docs",
                    tags: ["firebase", "firestore", "backend"]
                )
            ]
        ),

        // 13. DevOps, Git, Docker & Kubernetes
        DocsetPack(
            id: "devops-cli",
            name: "Git, Docker & Kubernetes",
            subtitle: "Git Reference, Docker Docs, Kubernetes Docs & Git Cheat Sheet",
            category: .devops,
            items: [
                DocItem(
                    title: "Git Official Documentation",
                    subtitle: "Pro Git book & command reference",
                    kind: .url,
                    category: .devops,
                    urlString: "https://git-scm.com/doc",
                    tags: ["git", "cli"]
                ),
                DocItem(
                    title: "Docker Documentation",
                    subtitle: "Dockerfile, Compose, Volumes & Networking",
                    kind: .url,
                    category: .devops,
                    urlString: "https://docs.docker.com/",
                    tags: ["docker", "devops"]
                ),
                DocItem(
                    title: "Kubernetes Documentation",
                    subtitle: "Pods, Deployments, Services, Ingress & kubectl",
                    kind: .url,
                    category: .devops,
                    urlString: "https://kubernetes.io/docs/home/",
                    tags: ["k8s", "kubernetes", "devops"]
                ),
                DocItem(
                    title: "Git Essential Cheat Sheet",
                    subtitle: "Rebase, Stash, Cherry-pick, Undo & Worktrees",
                    kind: .cheatSheet,
                    category: .devops,
                    code: """
                    git status -sb
                    git log --oneline --graph --decorate -n 20
                    git stash push -m "wip"
                    git rebase -i HEAD~3
                    git reset --soft HEAD~1
                    git worktree add ../feature-branch feature-branch
                    """,
                    language: "bash",
                    tags: ["git", "cheatsheet", "cli"]
                )
            ]
        )
    ]

    struct OnlineSearchEngine: Identifiable {
        let id: String
        let name: String
        let icon: String
        let buildURL: (String) -> String
    }

    static let onlineEngines: [OnlineSearchEngine] = [
        OnlineSearchEngine(
            id: "apple",
            name: "Apple Developer (Swift / SwiftUI / iOS)",
            icon: "swift",
            buildURL: { q in "https://developer.apple.com/search/?q=\(q)" }
        ),
        OnlineSearchEngine(
            id: "android",
            name: "Android Developers (Android / Compose)",
            icon: "cpu",
            buildURL: { q in "https://developer.android.com/s/results?q=\(q)" }
        ),
        OnlineSearchEngine(
            id: "kotlin",
            name: "Kotlin Official Docs",
            icon: "k.square",
            buildURL: { q in "https://kotlinlang.org/docs/home.html?q=\(q)" }
        ),
        OnlineSearchEngine(
            id: "mdn",
            name: "MDN Web Docs (JS / CSS / HTML)",
            icon: "network",
            buildURL: { q in "https://developer.mozilla.org/en-US/search?q=\(q)" }
        ),
        OnlineSearchEngine(
            id: "hws",
            name: "Hacking with Swift Tutorials",
            icon: "book.pages",
            buildURL: { q in "https://www.hackingwithswift.com/search/\(q)" }
        ),
        OnlineSearchEngine(
            id: "medium",
            name: "Medium Articles & Tutorials",
            icon: "doc.richtext",
            buildURL: { q in "https://medium.com/search?q=\(q)" }
        ),
        OnlineSearchEngine(
            id: "devto",
            name: "DEV Community (dev.to)",
            icon: "text.bubble",
            buildURL: { q in "https://dev.to/search?q=\(q)" }
        ),
        OnlineSearchEngine(
            id: "youtube",
            name: "YouTube Coding Tutorials",
            icon: "play.rectangle.fill",
            buildURL: { q in "https://www.youtube.com/results?search_query=\(q)+tutorial" }
        ),
        OnlineSearchEngine(
            id: "ddg",
            name: "Web Tutorial Search (DuckDuckGo)",
            icon: "magnifyingglass.circle",
            buildURL: { q in "https://duckduckgo.com/?q=\(q)+tutorial" }
        )
    ]
}
