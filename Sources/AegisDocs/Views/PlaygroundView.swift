import SwiftUI

struct PlaygroundView: View {
    @Environment(DocStore.self) private var store

    @State private var language = "swift"
    @State private var code = """
    // Welcome to AegisDocs Playground!
    let greeting = "Hello from AegisDocs!"
    for i in 1...3 {
        print("\\(i). \\(greeting)")
    }
    """
    @State private var isRunning = false
    @State private var result: CodeRunResult?

    private let languages = ["swift", "javascript", "python", "bash"]

    var body: some View {
        VStack(spacing: 0) {
            // Toolbar
            HStack(spacing: 12) {
                Label("Code Playground", systemImage: "play.rectangle.fill")
                    .font(.headline)

                Picker("Language", selection: $language) {
                    Text("Swift").tag("swift")
                    Text("JavaScript").tag("javascript")
                    Text("Python 3").tag("python")
                    Text("Bash").tag("bash")
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 320)
                .onChange(of: language) { _, newLang in
                    loadStarterTemplate(for: newLang)
                }

                Spacer()

                Button {
                    saveAsSnippet()
                } label: {
                    Label("Save as Snippet", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(.bordered)
                .controlSize(.large)

                let availability = CodeRunnerService.availability(for: language)
                switch availability {
                case .available:
                    Button {
                        runCode()
                    } label: {
                        if isRunning {
                            ProgressView().controlSize(.small)
                        } else {
                            Label("Run Code", systemImage: "play.fill")
                                .font(.subheadline.weight(.semibold))
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                    .controlSize(.large)
                    .disabled(isRunning)
                    .keyboardShortcut("r", modifiers: .command)

                case .missing(_, _, let onlineURL):
                    if let onlineURL {
                        Button {
                            store.copyToClipboard(code, label: "Code copied! Paste into Online Playground.")
                            store.openURLInNewTab(title: "\(language.capitalized) Playground", urlString: onlineURL)
                        } label: {
                            Label("Run Online", systemImage: "globe")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.blue)
                        .controlSize(.large)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(.bar)

            Divider()

            VSplitView {
                // Code Editor
                TextEditor(text: $code)
                    .font(.system(size: 14, design: .monospaced))
                    .padding(12)
                    .background(Color(nsColor: .textBackgroundColor))
                    .frame(minHeight: 240, maxHeight: .infinity)

                // Console Output
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        if let res = result {
                            Label(
                                res.exitCode == 0
                                    ? "\(res.engineLabel) · OK (\(res.durationMs)ms)"
                                    : "\(res.engineLabel) · Exit \(res.exitCode) (\(res.durationMs)ms)",
                                systemImage: res.exitCode == 0 ? "terminal.fill" : "exclamationmark.triangle.fill"
                            )
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(res.exitCode == 0 ? .green : .red)
                        } else {
                            Label("Console Output (Press ⌘R or Run Code)", systemImage: "terminal.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if result != nil {
                            Button("Clear") { result = nil }
                                .buttonStyle(.borderless)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.bar)

                    Divider()

                    ScrollView {
                        Text(result?.combinedOutput ?? "Output will appear here...")
                            .font(.system(size: 13.5, design: .monospaced))
                            .foregroundStyle(result == nil ? .tertiary : .primary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                    }
                    .background(Color(nsColor: .controlBackgroundColor))
                }
                .frame(minHeight: 150, idealHeight: 210)
            }
        }
    }

    private func runCode() {
        let currentCode = code
        let currentLang = language
        isRunning = true
        Task {
            let out = await CodeRunnerService.run(code: currentCode, language: currentLang)
            await MainActor.run {
                result = out
                isRunning = false
            }
        }
    }

    private func saveAsSnippet() {
        let cat: DocCategory = {
            switch language {
            case "swift": return .swift
            case "python": return .python
            case "javascript": return .web
            default: return .devops
            }
        }()
        let item = DocItem(
            title: "\(language.capitalized) Playground Snippet",
            subtitle: "Saved from AegisDocs Playground",
            kind: .snippet,
            category: cat,
            code: code,
            language: language,
            tags: ["playground", language]
        )
        store.add(item, openImmediately: false)
    }

    private func loadStarterTemplate(for lang: String) {
        result = nil
        switch lang {
        case "swift":
            code = """
            let items = ["Swift", "SwiftUI", "AegisDocs"]
            for (idx, item) in items.enumerated() {
                print("\\(idx + 1). \\(item)")
            }
            """
        case "javascript":
            code = """
            const tools = ["AegisDocs", "AegisCeptor", "AegisGate"];
            tools.forEach((t, i) => console.log(`${i + 1}. ${t}`));
            """
        case "python":
            code = """
            for i, name in enumerate(["Python", "FastAPI", "AegisDocs"], start=1):
                print(f"{i}. {name}")
            """
        default:
            code = """
            echo "Hello from AegisDocs Bash Playground!"
            uname -m
            """
        }
    }
}
