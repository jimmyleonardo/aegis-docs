import Foundation

enum StarterLibrary {
    static func defaultItems() -> [DocItem] {
        [
            // MARK: - Swift URLs & Docs
            DocItem(
                title: "The Swift Programming Language (Official Book)",
                subtitle: "Apple's official Swift language guide & reference",
                kind: .url,
                category: .swift,
                urlString: "https://docs.swift.org/swift-book/documentation/the-swift-programming-language/",
                notesMarkdown: "Official Swift reference covering Concurrency, Generics, Protocols, Memory Safety, and Macros.",
                tags: ["official", "swift", "guide", "book"],
                isFavorite: true
            ),
            DocItem(
                title: "Swift Standard Library Reference",
                subtitle: "Array, Dictionary, String, Optional, Sequence, Collection",
                kind: .url,
                category: .swift,
                urlString: "https://developer.apple.com/documentation/swift/swift-standard-library",
                tags: ["official", "stdlib", "api"]
            ),
            DocItem(
                title: "Swift Evolution Proposals",
                subtitle: "Track new Swift language features & proposals",
                kind: .url,
                category: .swift,
                urlString: "https://www.swift.org/swift-evolution/",
                tags: ["evolution", "swift6", "proposals"]
            ),

            // MARK: - SwiftUI & iOS SDK URLs
            DocItem(
                title: "SwiftUI Documentation",
                subtitle: "Apple Developer official SwiftUI views, modifiers & state",
                kind: .url,
                category: .swiftUI,
                urlString: "https://developer.apple.com/documentation/swiftui",
                tags: ["official", "swiftui", "ui"],
                isFavorite: true
            ),
            DocItem(
                title: "Hacking with Swift — SwiftUI by Example",
                subtitle: "Practical SwiftUI tutorials, layouts, navigation & animations",
                kind: .url,
                category: .swiftUI,
                urlString: "https://www.hackingwithswift.com/quick-start/swiftui",
                tags: ["tutorial", "swiftui", "examples"]
            ),
            DocItem(
                title: "Apple Human Interface Guidelines",
                subtitle: "Design guidelines for iOS, macOS, watchOS & visionOS",
                kind: .url,
                category: .ios,
                urlString: "https://developer.apple.com/design/human-interface-guidelines/",
                tags: ["hig", "design", "ios", "macos"]
            ),
            DocItem(
                title: "UIKit Documentation",
                subtitle: "UIViewController, UITableView, UICollectionView, App Lifecycle",
                kind: .url,
                category: .ios,
                urlString: "https://developer.apple.com/documentation/uikit",
                tags: ["official", "uikit", "ios"]
            ),

            // MARK: - Android & Kotlin URLs
            DocItem(
                title: "Android Developers — Guides & API Reference",
                subtitle: "Official Android docs, Architecture, Jetpack & Material 3",
                kind: .url,
                category: .android,
                urlString: "https://developer.android.com/docs",
                tags: ["official", "android", "jetpack"],
                isFavorite: true
            ),
            DocItem(
                title: "Jetpack Compose Documentation",
                subtitle: "Modern declarative UI toolkit for Android",
                kind: .url,
                category: .android,
                urlString: "https://developer.android.com/develop/ui/compose/documentation",
                tags: ["compose", "android", "ui", "tutorial"],
                isFavorite: true
            ),
            DocItem(
                title: "Kotlin Official Documentation",
                subtitle: "Coroutines, Flow, Multiplatform, Collections & Standard Library",
                kind: .url,
                category: .kotlin,
                urlString: "https://kotlinlang.org/docs/home.html",
                tags: ["official", "kotlin", "coroutines", "flow"]
            ),
            DocItem(
                title: "Android Architecture Guide (MVVM / UDF)",
                subtitle: "Recommended app architecture, ViewModel, StateFlow & Repository",
                kind: .url,
                category: .android,
                urlString: "https://developer.android.com/topic/architecture",
                tags: ["architecture", "mvvm", "android", "tutorial"]
            ),

            // MARK: - Code Snippets (Swift / SwiftUI)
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
                notesMarkdown: """
                ### Usage Notes
                - Run inside SwiftUI's `.task` modifier so the request cancels automatically when the view disappears.
                - Add `decoder.dateDecodingStrategy = .iso8601` if your API returns ISO-8601 timestamps.
                """,
                tags: ["networking", "async-await", "urlsession", "codable"],
                isFavorite: true
            ),
            DocItem(
                title: "SwiftUI @Observable ViewModel Pattern",
                subtitle: "Modern macOS 14+ / iOS 17+ Observation macro pattern",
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
                    var errorMessage: String?

                    func load() async {
                        isLoading = true
                        defer { isLoading = false }
                        articles = ["Swift 6 Concurrency", "SwiftUI NavigationSplitView"]
                    }
                }

                struct ArticleListView: View {
                    @State private var vm = ArticleViewModel()

                    var body: some View {
                        List(vm.articles, id: \\.self) { title in
                            Text(title)
                        }
                        .overlay { if vm.isLoading { ProgressView() } }
                        .task { await vm.load() }
                    }
                }
                """,
                language: "swift",
                notesMarkdown: """
                ### Why `@Observable`?
                - Eliminates `@Published` and `ObservableObject` boilerplate.
                - SwiftUI only re-renders views that read properties that actually changed.
                """,
                tags: ["swiftui", "observation", "mvvm", "state"]
            ),

            // MARK: - Code Snippets (Android / Kotlin)
            DocItem(
                title: "Jetpack Compose ViewModel + StateFlow",
                subtitle: "Unidirectional Data Flow (UDF) with collectAsStateWithLifecycle",
                kind: .snippet,
                category: .android,
                urlString: "https://developer.android.com/develop/ui/compose/state",
                code: """
                data class UiState(
                    val items: List<String> = emptyList(),
                    val isLoading: Boolean = false,
                    val error: String? = null
                )

                class MainViewModel : ViewModel() {
                    private val _uiState = MutableStateFlow(UiState())
                    val uiState: StateFlow<UiState> = _uiState.asStateFlow()

                    fun refresh() {
                        viewModelScope.launch {
                            _uiState.update { it.copy(isLoading = true) }
                            val result = listOf("Compose", "Coroutines", "Room")
                            _uiState.update { it.copy(items = result, isLoading = false) }
                        }
                    }
                }

                @Composable
                fun MainScreen(viewModel: MainViewModel = viewModel()) {
                    val state by viewModel.uiState.collectAsStateWithLifecycle()

                    if (state.isLoading) {
                        CircularProgressIndicator()
                    } else {
                        LazyColumn {
                            items(state.items) { item ->
                                Text(text = item, modifier = Modifier.padding(16.dp))
                            }
                        }
                    }
                }
                """,
                language: "kotlin",
                notesMarkdown: """
                ### Required Dependency
                - `androidx.lifecycle:lifecycle-runtime-compose` for `collectAsStateWithLifecycle()`.
                - Always expose read-only `StateFlow` to the UI and keep `MutableStateFlow` private.
                """,
                tags: ["compose", "stateflow", "viewmodel", "android", "kotlin"],
                isFavorite: true
            ),
            DocItem(
                title: "Kotlin Coroutines Parallel Async",
                subtitle: "Run multiple suspending calls concurrently with coroutineScope",
                kind: .snippet,
                category: .kotlin,
                urlString: "https://kotlinlang.org/docs/composing-suspending-functions.html",
                code: """
                suspend fun loadDashboard(): Dashboard = coroutineScope {
                    val profileDeferred = async { api.getProfile() }
                    val feedsDeferred = async { api.getFeeds() }

                    Dashboard(
                        profile = profileDeferred.await(),
                        feeds = feedsDeferred.await()
                    )
                }
                """,
                language: "kotlin",
                notesMarkdown: """
                ### Structured Concurrency
                Wrapping parallel `async` calls inside `coroutineScope { ... }` ensures that if one call fails, sibling coroutines are cancelled automatically.
                """,
                tags: ["coroutines", "async", "kotlin", "concurrency"]
            ),

            // MARK: - Cheat Sheets
            DocItem(
                title: "Swift Concurrency Cheat Sheet",
                subtitle: "Quick reference: async/await, Task, TaskGroup, Actor, @MainActor",
                kind: .cheatSheet,
                category: .swift,
                code: """
                // 1. Async function
                func fetchUser(id: String) async throws -> User

                // 2. Structured parallelism (async let)
                async let a = fetchA()
                async let b = fetchB()
                let (resA, resB) = try await (a, b)

                // 3. Dynamic parallelism (TaskGroup)
                let results = try await withThrowingTaskGroup(of: Data.self) { group in
                    for url in urls {
                        group.addTask { try await URLSession.shared.data(from: url).0 }
                    }
                    var items: [Data] = []
                    for try await data in group { items.append(data) }
                    return items
                }

                // 4. Thread-safe mutable state
                actor Cache<Key: Hashable, Value> {
                    private var storage: [Key: Value] = [:]
                    func get(_ key: Key) -> Value? { storage[key] }
                    func set(_ value: Value, for key: Key) { storage[key] = value }
                }

                // 5. Ensure UI updates run on Main Thread
                @MainActor
                func updateUI() { ... }
                """,
                language: "swift",
                notesMarkdown: """
                ### Swift Concurrency Rules of Thumb
                - **`async let`**: best for a fixed number of parallel tasks (2–3 calls).
                - **`TaskGroup`**: best for dynamic parallelism over a collection.
                - **`actor`**: protects mutable shared state from data races.
                - **`@MainActor`**: required for UI updates (SwiftUI / UIKit / AppKit).
                """,
                tags: ["cheatsheet", "concurrency", "swift", "actor"]
            ),
            DocItem(
                title: "ADB & Gradle Android CLI Cheat Sheet",
                subtitle: "Essential terminal commands for Android debugging & builds",
                kind: .cheatSheet,
                category: .android,
                code: """
                # List connected devices & emulators
                adb devices -l

                # Install / replace APK
                adb install -r app-debug.apk

                # Filter Logcat by tag or package
                adb logcat -s MyTag:D *:S
                adb logcat --pid=$(adb shell pidof -s com.example.app)

                # Open Deep Link on device
                adb shell am start -W -a android.intent.action.VIEW -d "myapp://detail/42"

                # Capture screenshot to Mac
                adb exec-out screencap -p > screen.png

                # Gradle common tasks
                ./gradlew assembleDebug
                ./gradlew testDebugUnitTest
                ./gradlew clean
                """,
                language: "bash",
                notesMarkdown: """
                ### Android CLI Productivity Tips
                - Use `adb reverse tcp:8080 tcp:8080` so an emulator or device can reach a local server running on your Mac.
                - Pass `--stacktrace` to `./gradlew` when diagnosing build failures.
                """,
                tags: ["cheatsheet", "adb", "gradle", "android", "cli"]
            )
        ]
    }
}
