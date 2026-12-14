import AppKit
import Observation
import SwiftUI
import WebKit

@Observable
@MainActor
final class WebTabSession: NSObject, WKNavigationDelegate, WKUIDelegate {
    let tabID: UUID
    let webView: WKWebView

    var currentURLString: String = ""
    var pageTitle: String = ""
    var isLoading: Bool = false
    var estimatedProgress: Double = 0
    var canGoBack: Bool = false
    var canGoForward: Bool = false
    var isReaderMode: Bool = false
    var isViewingOfflineCopy: Bool = false
    var loadError: String?

    private var progressObservation: NSKeyValueObservation?
    private var titleObservation: NSKeyValueObservation?
    private var urlObservation: NSKeyValueObservation?
    private var hasLoadedInitialURL = false

    init(tabID: UUID, initialURL: URL?) {
        self.tabID = tabID
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        self.webView = WKWebView(frame: .zero, configuration: config)
        super.init()

        self.webView.navigationDelegate = self
        self.webView.uiDelegate = self
        self.webView.allowsBackForwardNavigationGestures = true
        self.webView.allowsMagnification = true

        setupObservers()

        if let initialURL {
            self.currentURLString = initialURL.absoluteString
            load(url: initialURL)
        }
    }

    private func setupObservers() {
        progressObservation = webView.observe(\.estimatedProgress, options: [.new]) { [weak self] wv, _ in
            Task { @MainActor in
                self?.estimatedProgress = wv.estimatedProgress
            }
        }
        titleObservation = webView.observe(\.title, options: [.new]) { [weak self] wv, _ in
            Task { @MainActor in
                if let title = wv.title, !title.isEmpty {
                    self?.pageTitle = title
                }
            }
        }
        urlObservation = webView.observe(\.url, options: [.new]) { [weak self] wv, _ in
            Task { @MainActor in
                if let url = wv.url, url.scheme != "file" {
                    self?.currentURLString = url.absoluteString
                }
                self?.canGoBack = wv.canGoBack
                self?.canGoForward = wv.canGoForward
            }
        }
    }

    func loadIfNeeded(_ url: URL) {
        guard !hasLoadedInitialURL else { return }
        load(url: url)
    }

    func load(url: URL) {
        hasLoadedInitialURL = true
        isViewingOfflineCopy = false
        isReaderMode = false
        loadError = nil
        currentURLString = url.absoluteString
        webView.load(URLRequest(url: url))
    }

    func loadFromAddressBar() {
        let trimmed = currentURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let url: URL?
        if let direct = URL(string: trimmed), direct.scheme != nil {
            url = direct
        } else if trimmed.contains(".") && !trimmed.contains(" ") {
            url = URL(string: "https://\(trimmed)")
        } else if let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) {
            url = URL(string: "https://duckduckgo.com/?q=\(encoded)")
        } else {
            url = nil
        }
        if let url {
            load(url: url)
        }
    }

    func loadOfflineArchive(_ data: Data, baseURL: URL?) {
        hasLoadedInitialURL = true
        isViewingOfflineCopy = true
        loadError = nil
        webView.load(
            data,
            mimeType: "application/x-webarchive",
            characterEncodingName: "utf-8",
            baseURL: baseURL ?? URL(string: "https://localhost")!
        )
    }

    func captureWebArchive() async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            webView.createWebArchiveData { result in
                continuation.resume(with: result)
            }
        }
    }

    func toggleReaderMode() {
        isReaderMode.toggle()
        if isReaderMode {
            let js = """
            (function() {
                if (document.getElementById('aegisdocs-reader-overlay')) return;
                const main = document.querySelector('article') || document.querySelector('main') || document.body;
                const clone = main.cloneNode(true);
                clone.querySelectorAll('nav, header, footer, aside, script, style, iframe, .sidebar, .ads').forEach(el => el.remove());
                const overlay = document.createElement('div');
                overlay.id = 'aegisdocs-reader-overlay';
                overlay.style.cssText = 'position:fixed;inset:0;z-index:2147483647;overflow-y:auto;background:#1c1c1e;color:#e5e5ea;padding:40px 24px;font-family:-apple-system,BlinkMacSystemFont,sans-serif;line-height:1.7;font-size:16px;';
                if (window.matchMedia && window.matchMedia('(prefers-color-scheme: light)').matches) {
                    overlay.style.background = '#fbfbfd';
                    overlay.style.color = '#1d1d1f';
                }
                const container = document.createElement('div');
                container.style.cssText = 'max-width:760px;margin:0 auto;';
                const title = document.createElement('h1');
                title.textContent = document.title;
                title.style.cssText = 'font-size:28px;margin-bottom:20px;line-height:1.25;';
                container.appendChild(title);
                container.appendChild(clone);
                overlay.appendChild(container);
                document.body.appendChild(overlay);
            })();
            """
            webView.evaluateJavaScript(js, completionHandler: nil)
        } else {
            let js = "document.getElementById('aegisdocs-reader-overlay')?.remove();"
            webView.evaluateJavaScript(js, completionHandler: nil)
        }
    }

    // MARK: - WKNavigationDelegate

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        isLoading = true
        loadError = nil
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        isLoading = false
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        isLoading = false
        if (error as NSError).code != NSURLErrorCancelled {
            loadError = error.localizedDescription
        }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        isLoading = false
        if (error as NSError).code != NSURLErrorCancelled {
            loadError = error.localizedDescription
        }
    }

    // Handle target="_blank" links in the same webView so tutorials don't silently fail to open
    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if navigationAction.targetFrame == nil, let url = navigationAction.request.url {
            webView.load(URLRequest(url: url))
        }
        return nil
    }
}

@MainActor
final class WebSessionRegistry {
    static let shared = WebSessionRegistry()
    private var sessions: [UUID: WebTabSession] = [:]

    func session(for tab: WorkspaceTab) -> WebTabSession {
        if let existing = sessions[tab.id] {
            return existing
        }
        let initialURL: URL?
        if let raw = tab.urlString?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty {
            initialURL = URL(string: raw) ?? URL(string: "https://\(raw)")
        } else {
            initialURL = nil
        }
        let created = WebTabSession(tabID: tab.id, initialURL: initialURL)
        sessions[tab.id] = created
        return created
    }

    func removeSession(for tabID: UUID) {
        sessions.removeValue(forKey: tabID)
    }
}

struct WebViewContainer: NSViewRepresentable {
    let webView: WKWebView

    func makeNSView(context: Context) -> WKWebView {
        webView
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {}
}

struct WebBrowserView: View {
    @Environment(DocStore.self) private var store
    let tab: WorkspaceTab
    let item: DocItem?

    @State private var session: WebTabSession
    @State private var isSavingOffline = false
    @State private var showNotesDrawer = false

    init(tab: WorkspaceTab, item: DocItem?) {
        self.tab = tab
        self.item = item
        self._session = State(initialValue: WebSessionRegistry.shared.session(for: tab))
    }

    var body: some View {
        VStack(spacing: 0) {
            browserToolbar
            if session.isLoading {
                ProgressView(value: session.estimatedProgress)
                    .progressViewStyle(.linear)
                    .frame(height: 2)
            }

            if let error = session.loadError {
                HStack(spacing: 10) {
                    Image(systemName: "wifi.exclamationmark")
                        .foregroundStyle(.orange)
                    Text(error)
                        .font(.caption)
                        .lineLimit(2)
                    Spacer()
                    if let item, item.hasOfflineArchive, let data = store.offlineArchiveData(for: item.id) {
                        Button("Open Offline Copy") {
                            session.loadOfflineArchive(data, baseURL: item.validURL)
                        }
                        .buttonStyle(AegisPrimaryButtonStyle())
                        .controlSize(.small)
                    }
                    Button("Retry") {
                        session.loadFromAddressBar()
                    }
                    .controlSize(.small)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.orange.opacity(0.12))
            }

            WebViewContainer(webView: session.webView)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            if showNotesDrawer, let item {
                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label("Notes", systemImage: "note.text")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Edit") {
                            store.editingItem = item
                        }
                        .buttonStyle(.borderless)
                        .font(.caption)
                    }
                    ScrollView {
                        Text(item.notesMarkdown.isEmpty ? "No notes yet. Click Edit to add tutorial notes." : item.notesMarkdown)
                            .font(.callout)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                    .frame(maxHeight: 120)
                }
                .padding(10)
                .background(.ultraThinMaterial)
            }
        }
        .onChange(of: session.pageTitle) { _, newTitle in
            if !newTitle.isEmpty {
                store.updateTabTitle(tab.id, title: newTitle)
            }
        }
    }

    private var browserToolbar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 4) {
                Button {
                    session.webView.goBack()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 30, height: 30)
                        .contentShape(Rectangle())
                }
                .disabled(!session.canGoBack)
                .help("Back")

                Button {
                    session.webView.goForward()
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 30, height: 30)
                        .contentShape(Rectangle())
                }
                .disabled(!session.canGoForward)
                .help("Forward")

                Button {
                    if session.isLoading {
                        session.webView.stopLoading()
                    } else {
                        session.webView.reload()
                    }
                } label: {
                    Image(systemName: session.isLoading ? "xmark" : "arrow.clockwise")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 30, height: 30)
                        .contentShape(Rectangle())
                }
                .help(session.isLoading ? "Stop" : "Reload")
            }
            .buttonStyle(AegisSecondaryButtonStyle())
            .controlSize(.regular)

            // Address Bar
            HStack(spacing: 8) {
                if session.isViewingOfflineCopy {
                    Label("Offline", systemImage: "tray.and.arrow.down.fill")
                        .font(.caption.bold())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.green.opacity(0.2))
                        .foregroundStyle(.green)
                        .clipShape(Capsule())
                }
                TextField("Enter URL or search...", text: $session.currentURLString)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5, design: .monospaced))
                    .onSubmit {
                        session.loadFromAddressBar()
                    }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color(nsColor: .textBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.secondary.opacity(0.28), lineWidth: 1)
            )

            // Reader Mode
            Button {
                session.toggleReaderMode()
            } label: {
                Label("Reader", systemImage: session.isReaderMode ? "doc.plaintext.fill" : "doc.plaintext")
                    .font(.subheadline.weight(.medium))
            }
            .buttonStyle(AegisSecondaryButtonStyle())
            .tint(session.isReaderMode ? .accentColor : .secondary)
            .controlSize(.large)
            .help("Toggle clean Reader Mode")

            // Offline Save / Load
            if let item {
                Menu {
                    Button {
                        saveCurrentPageOffline(for: item)
                    } label: {
                        Label("Save Current Page Offline (.webarchive)", systemImage: "arrow.down.doc")
                    }
                    if item.hasOfflineArchive {
                        Button {
                            if let data = store.offlineArchiveData(for: item.id) {
                                session.loadOfflineArchive(data, baseURL: item.validURL)
                            }
                        } label: {
                            Label("Open Saved Offline Copy", systemImage: "internaldrive")
                        }
                        Divider()
                        Button(role: .destructive) {
                            store.deleteOfflineArchive(for: item.id)
                        } label: {
                            Label("Delete Offline Copy", systemImage: "trash")
                        }
                    }
                } label: {
                    if isSavingOffline {
                        ProgressView().controlSize(.small)
                    } else {
                        Label(
                            item.hasOfflineArchive ? "Offline ✓" : "Save Offline",
                            systemImage: item.hasOfflineArchive ? "checkmark.icloud.fill" : "arrow.down.circle"
                        )
                        .font(.subheadline.weight(.medium))
                    }
                }
                .menuStyle(.borderedButton)
                .tint(item.hasOfflineArchive ? .green : .accentColor)
                .controlSize(.large)
                .help("Save or open offline copy of this page")

                Button {
                    showNotesDrawer.toggle()
                } label: {
                    Label("Notes", systemImage: "note.text")
                        .font(.subheadline.weight(.medium))
                }
                .buttonStyle(AegisSecondaryButtonStyle())
                .tint(showNotesDrawer ? .accentColor : .secondary)
                .controlSize(.large)
                .help("Toggle Tutorial Notes")
            } else {
                Button {
                    store.newItemPresetURL = session.currentURLString
                    store.newItemPresetTitle = session.pageTitle.isEmpty ? session.currentURLString : session.pageTitle
                    store.isPresentingNewItemSheet = true
                } label: {
                    Label("Save Bookmark", systemImage: "bookmark.fill")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(AegisPrimaryButtonStyle())
                .controlSize(.large)
                .help("Save this tutorial page to your Library")

                if !store.learningPaths.isEmpty {
                    Menu {
                        ForEach(store.learningPaths) { path in
                            Button(path.title) {
                                let title = session.pageTitle.isEmpty ? session.currentURLString : session.pageTitle
                                let lesson = Lesson(
                                    order: path.lessons.count + 1,
                                    title: title,
                                    summary: "Saved from web article / tutorial",
                                    contentMarkdown: "Read the reference article linked below and summarize your key takeaways in **My Notes**.",
                                    referenceURLs: [session.currentURLString],
                                    tags: ["article"]
                                )
                                store.addLesson(lesson, toPathID: path.id)
                            }
                        }
                    } label: {
                        Label("Add to Course", systemImage: "graduationcap.fill")
                            .font(.subheadline.weight(.medium))
                    }
                    .menuStyle(.borderedButton)
                    .controlSize(.large)
                    .help("Save this article/Medium URL as a lesson step in a Learning Path")
                }
            }

            // Open in External Browser
            Button {
                if let url = URL(string: session.currentURLString) {
                    NSWorkspace.shared.open(url)
                }
            } label: {
                Image(systemName: "safari")
                    .font(.system(size: 16))
                    .frame(width: 30, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(AegisSecondaryButtonStyle())
            .controlSize(.regular)
            .help("Open in Safari / Default Browser")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(.bar)
    }

    private func saveCurrentPageOffline(for item: DocItem) {
        isSavingOffline = true
        Task {
            defer { isSavingOffline = false }
            do {
                let data = try await session.captureWebArchive()
                store.saveOfflineArchive(data, for: item.id)
            } catch {
                store.showToast("Offline save failed: \(error.localizedDescription)")
            }
        }
    }
}
