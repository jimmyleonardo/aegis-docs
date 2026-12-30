import AppKit
import SwiftUI
import UniformTypeIdentifiers

enum MarkdownEditorMode: String, CaseIterable, Identifiable {
    case edit = "Edit"
    case split = "Split"
    case preview = "Preview"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .edit: return "pencil"
        case .split: return "rectangle.split.2x1"
        case .preview: return "eye"
        }
    }
}

struct MarkdownNoteEditorView: View {
    @Environment(DocStore.self) private var store
    /// Text zoom for the editor and preview (⌘+ / ⌘− / ⌘0), persisted across launches.
    @AppStorage("editorTextZoom") private var textZoom: Double = 1.0
    let item: DocItem

    @State private var draftTitle: String = ""
    @State private var draftMarkdown: String = ""
    @State private var draftCategory: DocCategory = .other
    @State private var draftFolder: String? = nil
    @State private var draftStatus: DocPageStatus? = nil
    @State private var draftTags: [String] = []
    @State private var newTagText: String = ""
    @State private var mode: MarkdownEditorMode = .edit
    @State private var isShowingWikiPicker: Bool = false
    @State private var wikiSearchText: String = ""
    @State private var saveTask: Task<Void, Never>?
    @State private var isDirty: Bool = false
    @State private var isConfirmingDelete: Bool = false
    @State private var isShowingHistory: Bool = false
    @State private var draftSourceFile: String? = nil
    @State private var draftGitCommit: String? = nil
    @State private var gitFreshness: GitFreshnessStatus = .unpinned
    @State private var dictation = VoiceDictationService()
    @State private var isShowingFindBar: Bool = false
    @State private var findQuery: String = ""
    @State private var replaceQuery: String = ""
    @State private var findCaseSensitive: Bool = false
    @State private var activeMatchIndex: Int = 0
    @State private var isShowingOutline: Bool = false
    @State private var requestedScrollHeadingID: String? = nil
    @FocusState private var isTitleFocused: Bool
    @FocusState private var isFindFieldFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            topToolbar
            if isShowingFindBar {
                findAndReplaceBar
                Divider().opacity(0.5)
            }
            if dictation.isRecording || dictation.errorMessage != nil {
                HStack(spacing: 8) {
                    if dictation.isRecording {
                        Circle().fill(Color.red).frame(width: 8, height: 8)
                        Text(dictation.liveTranscript.isEmpty ? "Listening on-device... speak your note" : dictation.liveTranscript)
                            .font(.caption)
                            .lineLimit(2)
                        Spacer()
                        Button("Insert & Stop") {
                            dictation.stopRecording { chunk in
                                appendSnippet((draftMarkdown.isEmpty ? "" : "\n\n") + chunk)
                            }
                        }
                        .buttonStyle(AegisPrimaryButtonStyle(tint: .red))
                    } else if let err = dictation.errorMessage {
                        Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                        Text(err).font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button("Dismiss") { dictation.errorMessage = nil }
                            .buttonStyle(AegisSecondaryButtonStyle())
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .background(Color.red.opacity(dictation.isRecording ? 0.08 : 0.04))
            }
            Divider()

            // Main Obsidian/Notion Page Area (+ optional collapsible Outline TOC)
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    pageHeader
                        .frame(maxWidth: mode == .split ? .infinity : AegisDS.readingMaxWidth, alignment: .leading)
                        .padding(.horizontal, 40)
                        .padding(.top, 28)
                        .padding(.bottom, 16)

                    Divider()
                        .opacity(0.45)
                        .frame(maxWidth: mode == .split ? .infinity : AegisDS.readingMaxWidth)
                        .padding(.horizontal, 40)

                    Group {
                        switch mode {
                        case .edit:
                            // Full-width scroll area; the reading column is centered inside it.
                            markdownEditorPane(columnWidth: AegisDS.readingMaxWidth)
                        case .preview:
                            markdownPreviewPane
                        case .split:
                            HSplitView {
                                markdownEditorPane(columnWidth: nil)
                                    .frame(minWidth: 260, maxWidth: .infinity)
                                markdownPreviewPane
                                    .frame(minWidth: 260, maxWidth: .infinity)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .background(Color(nsColor: .textBackgroundColor))

                if isShowingOutline {
                    Divider().opacity(0.5)
                    outlineSidebar
                        .frame(width: 224)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .animation(.easeInOut(duration: 0.18), value: isShowingOutline)
        }
        .onAppear {
            loadFromItem(item)
            if item.title.hasPrefix("Untitled Note") && item.notesMarkdown.isEmpty {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                    isTitleFocused = true
                }
            }
        }
        .onChange(of: item.id) { _, _ in
            flushSave()
            loadFromItem(item)
        }
        .onChange(of: item.updatedAt) { _, _ in
            if !isDirty {
                loadFromItem(item)
            }
        }
        .onDisappear {
            flushSave()
        }
        .sheet(isPresented: $isShowingHistory) {
            VersionHistorySheet(item: item)
        }
    }

    // MARK: - Top Formatting & Mode Bar

    private var topToolbar: some View {
        ViewThatFits(in: .horizontal) {
            topToolbarContent
                .padding(.horizontal, AegisDS.topBarHorizontal)
                .frame(height: AegisDS.topBarHeight)

            ScrollView(.horizontal, showsIndicators: false) {
                topToolbarContent
                    .padding(.horizontal, AegisDS.topBarHorizontal)
                    .frame(height: AegisDS.topBarHeight)
            }
        }
        .background(.bar)
        .alert("Delete \"\(draftTitle.isEmpty ? item.title : draftTitle)\"?", isPresented: $isConfirmingDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                isDirty = false
                saveTask?.cancel()
                store.delete(item)
            }
        } message: {
            Text("This note will be permanently removed from your library.")
        }
    }

    private var topToolbarContent: some View {
        HStack(spacing: 10) {
            HStack(spacing: 4) {
                ForEach(MarkdownEditorMode.allCases) { m in
                    AegisFilterPillButton(title: m.rawValue, isSelected: mode == m) {
                        mode = m
                    }
                }
            }

            Divider().frame(height: 18)

            // Calm, Decluttered Formatting Controls (Apple Notes / Craft style)
            HStack(spacing: 6) {
                Menu {
                    Button { appendSnippet("\n# ") } label: {
                        Label("Heading 1", systemImage: "textformat.size.larger")
                    }
                    Button { appendSnippet("\n## ") } label: {
                        Label("Heading 2", systemImage: "textformat.size")
                    }
                    Button { appendSnippet("**bold**") } label: {
                        Label("Bold Text", systemImage: "bold")
                    }
                    Divider()
                    Button { appendSnippet("\n```swift\n\n```\n") } label: {
                        Label("Code Block", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                    Button { appendSnippet("\n```mermaid\ngraph LR\n  A[Start] --> B[End]\n```\n") } label: {
                        Label("Mermaid Diagram", systemImage: "point.3.connected.trianglepath.dotted")
                    }
                    Button { appendSnippet("\n- [ ] ") } label: {
                        Label("Checklist Item", systemImage: "checklist")
                    }
                    Button { appendSnippet("\n> [!NOTE] ") } label: {
                        Label("Callout Box", systemImage: "info.circle")
                    }
                    Button { appendSnippet("\n| Column 1 | Column 2 |\n| --- | --- |\n| Value 1 | Value 2 |\n") } label: {
                        Label("Markdown Table", systemImage: "tablecells")
                    }
                    Divider()
                    Button {
                        if let md = store.importImageAttachmentViaPanel() {
                            appendSnippet("\n\(md)\n")
                            if mode == .edit { mode = .split }
                        }
                    } label: {
                        Label("Insert Image File...", systemImage: "photo.on.rectangle")
                    }
                    Button {
                        if let md = store.pasteImageAttachmentFromClipboard() {
                            appendSnippet("\n\(md)\n")
                            if mode == .edit { mode = .split }
                        }
                    } label: {
                        Label("Paste Image from Clipboard", systemImage: "doc.on.clipboard")
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "textformat")
                            .font(.system(size: 12.5, weight: .semibold))
                        Text("Insert")
                            .font(.system(size: 13, weight: .medium))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 11)
                    .frame(height: AegisDS.buttonHeight)
                    .background(RoundedRectangle(cornerRadius: AegisDS.controlRadius).fill(AegisDS.subtleFill))
                    .overlay(RoundedRectangle(cornerRadius: AegisDS.controlRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Insert Headings, Code, Diagrams, Tables, or Images")

                Button {
                    isShowingWikiPicker.toggle()
                } label: {
                    Label("Link", systemImage: "link")
                }
                .buttonStyle(AegisSecondaryButtonStyle())
                .help("Insert [[WikiLink]] to connect another doc or course")
                .popover(isPresented: $isShowingWikiPicker, arrowEdge: .bottom) {
                    wikiLinkPickerPopover
                }

                if WorkspaceModulesManager.shared.enableVoiceDictation {
                    Button {
                        dictation.toggleRecording { chunk in
                            appendSnippet((draftMarkdown.isEmpty ? "" : "\n\n") + chunk)
                        }
                    } label: {
                        Image(systemName: dictation.isRecording ? "stop.circle.fill" : "mic")
                    }
                    .buttonStyle(AegisIconButtonStyle(tint: dictation.isRecording ? .red : .primary))
                    .help(dictation.isRecording ? "Stop & Insert Dictation" : "On-Device Voice Dictation")
                }
            }

            Spacer()

            HStack(spacing: 8) {
                Text(isDirty ? "Saving..." : "Saved")
                    .font(.caption2.monospaced())
                    .foregroundStyle(isDirty ? .orange : .secondary)

                HStack(spacing: 0) {
                    Button { setTextZoom(textZoom - 0.1) } label: { Image(systemName: "textformat.size.smaller") }
                        .buttonStyle(AegisIconButtonStyle())
                        .keyboardShortcut("-", modifiers: .command)
                        .help("Smaller Text (⌘−)")
                    Button { setTextZoom(1.0) } label: {
                        Text("\(Int((textZoom * 100).rounded()))%")
                            .font(.system(size: 11, design: .monospaced))
                            .frame(minWidth: 38)
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut("0", modifiers: .command)
                    .help("Reset Text Size (⌘0)")
                    Button { setTextZoom(textZoom + 0.1) } label: { Image(systemName: "textformat.size.larger") }
                        .buttonStyle(AegisIconButtonStyle())
                        .keyboardShortcut("=", modifiers: .command)
                        .help("Larger Text (⌘+)")
                }

                Button {
                    isShowingFindBar.toggle()
                    if isShowingFindBar {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                            isFindFieldFocused = true
                        }
                    }
                } label: {
                    Image(systemName: "magnifyingglass")
                }
                .buttonStyle(AegisIconButtonStyle(tint: isShowingFindBar ? AegisDS.accent : .primary))
                .keyboardShortcut("f", modifiers: .command)
                .help("Find & Replace (⌘F)")

                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        isShowingOutline.toggle()
                    }
                } label: {
                    Image(systemName: "list.bullet.indent")
                }
                .buttonStyle(AegisIconButtonStyle(tint: isShowingOutline ? AegisDS.accent : .primary))
                .help("Outline / Table of Contents")

                Button {
                    isShowingHistory = true
                } label: {
                    Image(systemName: "clock.arrow.circlepath")
                }
                .buttonStyle(AegisIconButtonStyle())
                .help("Version History & Restore")

                Button {
                    store.toggleFavorite(item)
                } label: {
                    Image(systemName: item.isFavorite ? "star.fill" : "star")
                }
                .buttonStyle(AegisIconButtonStyle(tint: item.isFavorite ? .yellow : .secondary))
                .help("Favorite Note")

                Menu {
                    Button {
                        exportAsMarkdownFile()
                    } label: {
                        Label("Export as Markdown (.md)...", systemImage: "square.and.arrow.up")
                    }
                    Button {
                        pinSourceFileFromPanel()
                    } label: {
                        Label("Pin to Local Source File...", systemImage: "pin")
                    }
                    Divider()
                    Button(role: .destructive) {
                        isConfirmingDelete = true
                    } label: {
                        Label("Delete Note", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 13.5, weight: .semibold))
                        .frame(width: AegisDS.buttonHeight, height: AegisDS.buttonHeight)
                        .background(RoundedRectangle(cornerRadius: AegisDS.controlRadius).fill(AegisDS.subtleFill))
                        .overlay(RoundedRectangle(cornerRadius: AegisDS.controlRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("More Note Actions")
            }
        }
    }

    // MARK: - Notion / Obsidian Page Header (Inline Title + Properties/Tags)

    private var pageHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Untitled Note", text: $draftTitle)
                .textFieldStyle(.plain)
                .font(.system(size: 28, weight: .bold))
                .focused($isTitleFocused)
                .onChange(of: draftTitle) { _, _ in scheduleAutoSave() }

            // Compact Obsidian Properties Strip
            HStack(spacing: 10) {
                Menu {
                    ForEach(DocCategory.allCases) { cat in
                        Button {
                            draftCategory = cat
                            scheduleAutoSave()
                        } label: {
                            Label(cat.rawValue, systemImage: cat.systemImage)
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: draftCategory.systemImage)
                            .font(.caption2)
                        Text(draftCategory.rawValue)
                            .font(.caption.weight(.medium))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(draftCategory.accentColor.opacity(0.15))
                    .foregroundStyle(draftCategory.accentColor)
                    .clipShape(Capsule())
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                Menu {
                    Button {
                        draftFolder = nil
                        scheduleAutoSave()
                    } label: {
                        Label(draftFolder == nil ? "No Folder ✓" : "No Folder", systemImage: "tray")
                    }
                    if !store.allFolderNames.isEmpty {
                        Divider()
                        ForEach(store.allFolderNames, id: \.self) { folder in
                            Button {
                                draftFolder = folder
                                scheduleAutoSave()
                            } label: {
                                Label(draftFolder == folder ? "\(folder) ✓" : folder, systemImage: "folder")
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "folder")
                            .font(.caption2)
                        Text(draftFolder ?? "No Folder")
                            .font(.caption.weight(.medium))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.primary.opacity(0.07))
                    .foregroundStyle(.secondary)
                    .clipShape(Capsule())
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                // Notion-style Page Status Property
                Menu {
                    Button {
                        draftStatus = nil
                        scheduleAutoSave()
                    } label: {
                        Label(draftStatus == nil ? "No Status ✓" : "No Status", systemImage: "circle.dashed")
                    }
                    Divider()
                    ForEach(DocPageStatus.allCases) { st in
                        Button {
                            draftStatus = st
                            scheduleAutoSave()
                        } label: {
                            Label(draftStatus == st ? "\(st.rawValue) ✓" : st.rawValue, systemImage: st.icon)
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: draftStatus?.icon ?? "circle.dashed")
                            .font(.caption2)
                        Text(draftStatus?.rawValue ?? "Status")
                            .font(.caption.weight(.medium))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background((draftStatus?.color ?? .secondary).opacity(0.14))
                    .foregroundStyle(draftStatus?.color ?? .secondary)
                    .clipShape(Capsule())
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                // Git-Pinned Source Citation & Freshness Badge (Archify-style)
                Menu {
                    Button {
                        pinSourceFileFromPanel()
                    } label: {
                        Label(draftSourceFile == nil ? "Pin to Local Source File..." : "Change Pinned Source File...", systemImage: "pin")
                    }
                    if let path = draftSourceFile {
                        Button {
                            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
                        } label: {
                            Label("Reveal in Finder", systemImage: "folder")
                        }
                        Button {
                            if let latest = GitFreshnessService.currentCommitHash(forFilePath: path) {
                                draftGitCommit = latest
                                gitFreshness = .fresh(commit: latest)
                                scheduleAutoSave()
                                store.showToast("Pinned to latest commit \(latest)")
                            }
                        } label: {
                            Label("Mark Up to Date with Git", systemImage: "checkmark.circle")
                        }
                        Divider()
                        Button(role: .destructive) {
                            draftSourceFile = nil
                            draftGitCommit = nil
                            gitFreshness = .unpinned
                            scheduleAutoSave()
                        } label: {
                            Label("Unpin Source File", systemImage: "pin.slash")
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        switch gitFreshness {
                        case .unpinned:
                            Image(systemName: "pin")
                                .font(.caption2)
                            Text("Pin Code")
                                .font(.caption.weight(.medium))
                        case .fresh(let commit):
                            Image(systemName: "checkmark.seal.fill")
                                .font(.caption2)
                            Text("\(URL(fileURLWithPath: draftSourceFile ?? "").lastPathComponent) @\(commit)")
                                .font(.caption.monospaced().weight(.medium))
                                .lineLimit(1)
                        case .stale(let pinned, let latest):
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption2)
                            Text("Stale (\(pinned)→\(latest))")
                                .font(.caption.monospaced().weight(.semibold))
                                .lineLimit(1)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(gitBadgeColor.opacity(0.14))
                    .foregroundStyle(gitBadgeColor)
                    .clipShape(Capsule())
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                // Inline Tags
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(draftTags, id: \.self) { tag in
                            HStack(spacing: 4) {
                                Text("#\(tag)")
                                    .font(.caption)
                                Button {
                                    draftTags.removeAll { $0 == tag }
                                    scheduleAutoSave()
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 8, weight: .bold))
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Color.secondary.opacity(0.14))
                            .clipShape(Capsule())
                        }

                        TextField("+ add tag", text: $newTagText)
                            .textFieldStyle(.plain)
                            .font(.caption)
                            .frame(width: 82)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Color.secondary.opacity(0.08))
                            .clipShape(Capsule())
                            .onSubmit {
                                addInlineTag()
                            }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Editor & Live Preview Panes

    private struct SlashCommand: Identifiable {
        let id: String
        let trigger: String
        let title: String
        let icon: String
        let template: String
    }

    private var slashCommands: [SlashCommand] {
        [
            SlashCommand(id: "h1", trigger: "h1", title: "Heading 1", icon: "textformat.size.larger", template: "# "),
            SlashCommand(id: "h2", trigger: "h2", title: "Heading 2", icon: "textformat.size", template: "## "),
            SlashCommand(id: "code", trigger: "code", title: "Code Block", icon: "chevron.left.forwardslash.chevron.right", template: "```swift\n\n```\n"),
            SlashCommand(id: "mermaid", trigger: "mermaid", title: "Mermaid Diagram", icon: "point.3.connected.trianglepath.dotted", template: "```mermaid\ngraph LR\n  Client[Client App] --> API[API Gateway]\n  API --> Cache[(Redis)]\n  API --> DB[(PostgreSQL)]\n```\n"),
            SlashCommand(id: "checklist", trigger: "checklist", title: "Checklist", icon: "checklist", template: "- [ ] "),
            SlashCommand(id: "callout", trigger: "callout", title: "Callout Note", icon: "info.circle", template: "> [!NOTE] "),
            SlashCommand(id: "table", trigger: "table", title: "Markdown Table", icon: "tablecells", template: "| Column 1 | Column 2 |\n| --- | --- |\n| Value 1 | Value 2 |\n"),
            SlashCommand(id: "quote", trigger: "quote", title: "Quote", icon: "text.quote", template: "> "),
            SlashCommand(id: "divider", trigger: "divider", title: "Divider", icon: "minus", template: "---\n"),
            SlashCommand(id: "link", trigger: "link", title: "Insert [[WikiLink]]", icon: "link", template: "[[")
        ]
    }

    /// Detects active trailing `[[query` for Obsidian-style instant autocomplete.
    private var activeWikiAutocompleteQuery: String? {
        guard let openRange = draftMarkdown.range(of: "[[", options: .backwards) else { return nil }
        let suffix = String(draftMarkdown[openRange.upperBound...])
        if suffix.contains("]]") || suffix.contains("\n") || suffix.count > 40 {
            return nil
        }
        return suffix
    }

    /// Detects active trailing `/command` at start of last line for Notion-style slash menu.
    private var activeSlashQuery: String? {
        guard activeWikiAutocompleteQuery == nil else { return nil }
        let lastLine = draftMarkdown.components(separatedBy: "\n").last ?? ""
        guard lastLine.hasPrefix("/"), !lastLine.contains(" "), lastLine.count <= 16 else { return nil }
        return String(lastLine.dropFirst())
    }

    private func markdownEditorPane(columnWidth: CGFloat?) -> some View {
        VStack(spacing: 0) {
            if let wikiQ = activeWikiAutocompleteQuery {
                liveWikiAutocompleteBar(query: wikiQ)
            } else if let slashQ = activeSlashQuery {
                liveSlashCommandBar(query: slashQ)
            }

            ZStack(alignment: .top) {
                MarkdownTextView(
                    text: $draftMarkdown,
                    fontSize: 14.5 * textZoom,
                    lineSpacing: 5 * textZoom,
                    maxColumnWidth: columnWidth
                )
                .onChange(of: draftMarkdown) { _, _ in scheduleAutoSave() }

                // Fade lines into the header instead of slicing them at the edge.
                LinearGradient(
                    colors: [Color(nsColor: .textBackgroundColor), Color(nsColor: .textBackgroundColor).opacity(0)],
                    startPoint: .top, endPoint: .bottom
                )
                .frame(height: 22)
                .padding(.trailing, 16) // keep the scrollbar uncovered
                .allowsHitTesting(false)

                if draftMarkdown.isEmpty {
                    Text("Start writing Markdown...\n\nTip: Type [[ to autocomplete WikiLinks, or type / on a new line for Notion-style blocks.")
                        .font(.system(size: 14 * textZoom, design: .monospaced))
                        .foregroundStyle(.tertiary)
                        .frame(maxWidth: columnWidth.map { $0 - 72 } ?? .infinity, alignment: .leading)
                        .padding(.horizontal, 41)
                        .padding(.vertical, 18)
                        .allowsHitTesting(false)
                }
            }
        }
    }

    private func liveWikiAutocompleteBar(query: String) -> some View {
        let snapshot = store.buildGraphSnapshot(includeSharedTags: false)
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let matches = snapshot.nodes.filter { node in
            if node.id == KnowledgeNodeID.doc(item.id) { return false }
            return q.isEmpty || node.title.lowercased().contains(q)
        }

        return HStack(spacing: 8) {
            Label("Link:", systemImage: "link")
                .font(.caption.weight(.bold))
                .foregroundStyle(AegisDS.accent)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(matches.prefix(8)) { node in
                        Button {
                            completeWikiLink(with: node.title)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: node.kind.systemImage)
                                    .font(.caption2)
                                    .foregroundStyle(node.kind.defaultColor)
                                Text(node.title)
                                    .font(.caption.weight(.medium))
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(AegisDS.accent.opacity(0.14))
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    if !q.isEmpty && !matches.contains(where: { $0.title.lowercased() == q }) {
                        Button {
                            completeWikiLink(with: query)
                        } label: {
                            Label("New \"[[\(query)]]\"", systemImage: "plus.circle.fill")
                                .font(.caption.weight(.medium))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(Color.green.opacity(0.15))
                                .foregroundStyle(.green)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 7)
        .background(Color(nsColor: .controlBackgroundColor))
        .overlay(Divider(), alignment: .bottom)
    }

    private func liveSlashCommandBar(query: String) -> some View {
        let q = query.lowercased()
        let matches = slashCommands.filter {
            q.isEmpty || $0.trigger.contains(q) || $0.title.lowercased().contains(q)
        }

        return HStack(spacing: 8) {
            Label("Insert:", systemImage: "sparkles")
                .font(.caption.weight(.bold))
                .foregroundStyle(AegisDS.accent)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(matches) { cmd in
                        Button {
                            applySlashCommand(cmd)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: cmd.icon)
                                    .font(.caption2)
                                Text("/\(cmd.trigger)")
                                    .font(.caption.monospaced().weight(.semibold))
                                Text(cmd.title)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(Color.primary.opacity(0.07))
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 7)
        .background(Color(nsColor: .controlBackgroundColor))
        .overlay(Divider(), alignment: .bottom)
    }

    private func completeWikiLink(with title: String) {
        if let openRange = draftMarkdown.range(of: "[[", options: .backwards) {
            draftMarkdown.replaceSubrange(openRange.lowerBound..<draftMarkdown.endIndex, with: "[[\(title)]] ")
            scheduleAutoSave()
        }
    }

    private func applySlashCommand(_ cmd: SlashCommand) {
        var lines = draftMarkdown.components(separatedBy: "\n")
        if !lines.isEmpty {
            lines[lines.count - 1] = cmd.template
            draftMarkdown = lines.joined(separator: "\n")
            scheduleAutoSave()
        }
    }

    private func setTextZoom(_ value: Double) {
        textZoom = min(2.0, max(0.7, (value * 10).rounded() / 10))
    }

    private var markdownPreviewPane: some View {
        ScrollViewReader { proxy in
            ScrollView {
                ObsidianMarkdownRenderer(
                    markdown: draftMarkdown,
                    zoom: textZoom,
                    onTapWikiLink: { wikiTarget in
                        store.openOrCreateWikiLink(title: wikiTarget)
                    },
                    onToggleChecklistLine: { lineIndex in
                        toggleChecklist(at: lineIndex)
                    }
                )
                .frame(maxWidth: mode == .split ? .infinity : AegisDS.readingMaxWidth, alignment: .leading)
                .padding(.horizontal, 40)
                .padding(.vertical, 26)
                .frame(maxWidth: .infinity)
            }
            .background(Color(nsColor: .textBackgroundColor))
            .onChange(of: requestedScrollHeadingID) { _, targetID in
                guard let targetID else { return }
                withAnimation(.easeInOut(duration: 0.25)) {
                    proxy.scrollTo(targetID, anchor: .top)
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    requestedScrollHeadingID = nil
                }
            }
        }
    }

    // MARK: - Find & Replace Bar (⌘F)

    private var findMatchRanges: [Range<String.Index>] {
        guard !findQuery.isEmpty else { return [] }
        let options: String.CompareOptions = findCaseSensitive ? [] : [.caseInsensitive]
        var ranges: [Range<String.Index>] = []
        var searchStart = draftMarkdown.startIndex
        while searchStart < draftMarkdown.endIndex,
              let range = draftMarkdown.range(of: findQuery, options: options, range: searchStart..<draftMarkdown.endIndex) {
            ranges.append(range)
            searchStart = range.upperBound
        }
        return ranges
    }

    private func matchLineContext(for range: Range<String.Index>) -> (lineNumber: Int, snippet: String) {
        let prefix = draftMarkdown[..<range.lowerBound]
        let lineNum = prefix.filter { $0 == "\n" }.count + 1
        let lineStart = prefix.lastIndex(of: "\n").map { draftMarkdown.index(after: $0) } ?? draftMarkdown.startIndex
        let lineEnd = draftMarkdown[range.upperBound...].firstIndex(of: "\n") ?? draftMarkdown.endIndex
        let lineText = String(draftMarkdown[lineStart..<lineEnd]).trimmingCharacters(in: .whitespaces)
        return (lineNum, lineText)
    }

    private var findAndReplaceBar: some View {
        let matches = findMatchRanges
        let safeIndex = matches.isEmpty ? 0 : min(activeMatchIndex, matches.count - 1)

        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField("Find in note...", text: $findQuery)
                        .textFieldStyle(AegisTextFieldStyle())
                        .focused($isFindFieldFocused)
                        .onChange(of: findQuery) { _, _ in activeMatchIndex = 0 }
                        .onSubmit {
                            if !matches.isEmpty {
                                activeMatchIndex = (safeIndex + 1) % matches.count
                            }
                        }
                }
                .frame(maxWidth: 260)

                Text(findQuery.isEmpty ? "Type to search" : (matches.isEmpty ? "No matches" : "\(safeIndex + 1) / \(matches.count)"))
                    .font(.caption.monospaced())
                    .foregroundStyle(matches.isEmpty && !findQuery.isEmpty ? .orange : .secondary)
                    .frame(minWidth: 74, alignment: .center)

                Button {
                    guard !matches.isEmpty else { return }
                    activeMatchIndex = (safeIndex - 1 + matches.count) % matches.count
                } label: {
                    Image(systemName: "chevron.up")
                }
                .buttonStyle(AegisIconButtonStyle())
                .disabled(matches.isEmpty)
                .help("Previous Match")

                Button {
                    guard !matches.isEmpty else { return }
                    activeMatchIndex = (safeIndex + 1) % matches.count
                } label: {
                    Image(systemName: "chevron.down")
                }
                .buttonStyle(AegisIconButtonStyle())
                .disabled(matches.isEmpty)
                .help("Next Match")

                Button {
                    findCaseSensitive.toggle()
                    activeMatchIndex = 0
                } label: {
                    Text("Aa").font(.system(size: 11.5, weight: .bold))
                }
                .buttonStyle(AegisIconButtonStyle(tint: findCaseSensitive ? AegisDS.accent : .secondary))
                .help("Match Case")

                Divider().frame(height: 18)

                TextField("Replace with...", text: $replaceQuery)
                    .textFieldStyle(AegisTextFieldStyle())
                    .frame(maxWidth: 200)

                Button("Replace") {
                    replaceCurrentMatch(matches: matches, index: safeIndex)
                }
                .buttonStyle(AegisSecondaryButtonStyle())
                .disabled(matches.isEmpty)

                Button("Replace All") {
                    replaceAllMatches(count: matches.count)
                }
                .buttonStyle(AegisPrimaryButtonStyle())
                .disabled(matches.isEmpty)

                Spacer()

                Button {
                    isShowingFindBar = false
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(AegisIconButtonStyle())
                .help("Close Find Bar")
            }

            if !matches.isEmpty {
                let ctx = matchLineContext(for: matches[safeIndex])
                HStack(spacing: 8) {
                    Text("Line \(ctx.lineNumber)")
                        .font(.caption2.monospaced().bold())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(AegisDS.accent.opacity(0.16))
                        .foregroundStyle(AegisDS.accent)
                        .clipShape(Capsule())
                    Text(ctx.snippet)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer()
                }
            }
        }
        .padding(.horizontal, AegisDS.topBarHorizontal)
        .padding(.vertical, 10)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.65))
    }

    private func replaceCurrentMatch(matches: [Range<String.Index>], index: Int) {
        guard matches.indices.contains(index) else { return }
        draftMarkdown.replaceSubrange(matches[index], with: replaceQuery)
        scheduleAutoSave()
        let remaining = findMatchRanges.count
        if remaining == 0 {
            activeMatchIndex = 0
        } else {
            activeMatchIndex = min(index, remaining - 1)
        }
    }

    private func replaceAllMatches(count: Int) {
        guard count > 0, !findQuery.isEmpty else { return }
        let options: String.CompareOptions = findCaseSensitive ? [] : [.caseInsensitive]
        draftMarkdown = draftMarkdown.replacingOccurrences(of: findQuery, with: replaceQuery, options: options)
        activeMatchIndex = 0
        scheduleAutoSave()
        store.showToast("Replaced \(count) occurrence\(count == 1 ? "" : "s")")
    }

    // MARK: - Outline / Table of Contents Sidebar

    private struct OutlineHeading: Identifiable {
        let id: String
        let lineIndex: Int
        let level: Int
        let title: String
    }

    private var outlineHeadings: [OutlineHeading] {
        let lines = draftMarkdown.components(separatedBy: "\n")
        var result: [OutlineHeading] = []
        var inCodeFence = false
        for (idx, raw) in lines.enumerated() {
            let trimmed = raw.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") {
                inCodeFence.toggle()
                continue
            }
            if inCodeFence { continue }
            if trimmed.hasPrefix("### ") {
                result.append(OutlineHeading(id: "heading-line-\(idx)", lineIndex: idx, level: 3, title: String(trimmed.dropFirst(4))))
            } else if trimmed.hasPrefix("## ") {
                result.append(OutlineHeading(id: "heading-line-\(idx)", lineIndex: idx, level: 2, title: String(trimmed.dropFirst(3))))
            } else if trimmed.hasPrefix("# ") {
                result.append(OutlineHeading(id: "heading-line-\(idx)", lineIndex: idx, level: 1, title: String(trimmed.dropFirst(2))))
            }
        }
        return result
    }

    private var wordCount: Int {
        draftMarkdown.split { $0.isWhitespace || $0.isNewline }.count
    }

    private var outlineSidebar: some View {
        let headings = outlineHeadings
        let minutes = max(1, Int(ceil(Double(wordCount) / 200.0)))

        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Label("Outline", systemImage: "list.bullet.indent")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(wordCount)w • \(minutes)m")
                    .font(.caption2.monospaced())
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)

            Divider().opacity(0.45)

            if headings.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "text.alignleft")
                        .font(.title3)
                        .foregroundStyle(.tertiary)
                    Text("No Headings Yet")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text("Add # H1, ## H2, or ### H3 headings to navigate your note.")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .multilineTextAlignment(.center)
                }
                .padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 3) {
                        ForEach(headings) { h in
                            Button {
                                if mode == .edit {
                                    mode = .split
                                }
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
                                    requestedScrollHeadingID = h.id
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    RoundedRectangle(cornerRadius: 1.5)
                                        .fill(h.level == 1 ? AegisDS.accent : Color.secondary.opacity(h.level == 2 ? 0.45 : 0.25))
                                        .frame(width: 2.5, height: 12)
                                    Text(h.title)
                                        .font(.system(size: h.level == 1 ? 12.5 : (h.level == 2 ? 12 : 11.5),
                                                      weight: h.level == 1 ? .semibold : .regular))
                                        .foregroundStyle(h.level == 1 ? .primary : .secondary)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                    Spacer(minLength: 0)
                                }
                                .padding(.leading, CGFloat((h.level - 1) * 10))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(8)
                }
            }
        }
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.45))
    }

    private func toggleChecklist(at lineIndex: Int) {
        var lines = draftMarkdown.components(separatedBy: "\n")
        guard lines.indices.contains(lineIndex) else { return }
        let line = lines[lineIndex]
        if let range = line.range(of: "- [ ] ") {
            lines[lineIndex] = line.replacingCharacters(in: range, with: "- [x] ")
        } else if let range = line.range(of: "- [x] ") {
            lines[lineIndex] = line.replacingCharacters(in: range, with: "- [ ] ")
        } else if let range = line.range(of: "- [X] ") {
            lines[lineIndex] = line.replacingCharacters(in: range, with: "- [ ] ")
        } else {
            return
        }
        draftMarkdown = lines.joined(separator: "\n")
        scheduleAutoSave()
    }

    // MARK: - [[WikiLink]] Quick Picker Popover

    private var wikiLinkPickerPopover: some View {
        let snapshot = store.buildGraphSnapshot(includeSharedTags: false)
        let q = wikiSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered = snapshot.nodes.filter { node in
            if node.id == KnowledgeNodeID.doc(item.id) { return false }
            return q.isEmpty || node.title.lowercased().contains(q)
        }

        return VStack(alignment: .leading, spacing: 8) {
            Text("Insert [[WikiLink]]")
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)

            TextField("Search doc, course, or file...", text: $wikiSearchText)
                .textFieldStyle(AegisTextFieldStyle())
                .font(.caption)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(filtered.prefix(25)) { node in
                        Button {
                            appendSnippet("[[\(node.title)]]")
                            isShowingWikiPicker = false
                            wikiSearchText = ""
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: node.kind.systemImage)
                                    .font(.caption2)
                                    .foregroundStyle(node.kind.defaultColor)
                                Text(node.title)
                                    .font(.caption)
                                    .lineLimit(1)
                                Spacer()
                                Text(node.kind.displayName)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxHeight: 220)
        }
        .padding(12)
        .frame(width: 300)
    }

    // MARK: - Persistence Helpers

    private var gitBadgeColor: Color {
        switch gitFreshness {
        case .unpinned: return .secondary
        case .fresh: return .green
        case .stale: return .orange
        }
    }

    private func pinSourceFileFromPanel() {
        let panel = NSOpenPanel()
        panel.title = "Pin Source File for Git Freshness Tracking"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        draftSourceFile = url.path
        let commit = GitFreshnessService.currentCommitHash(forFilePath: url.path) ?? "HEAD"
        draftGitCommit = commit
        gitFreshness = .fresh(commit: commit)
        scheduleAutoSave()
        store.showToast("Pinned to \(url.lastPathComponent) @\(commit)")
    }

    private func loadFromItem(_ doc: DocItem) {
        draftTitle = doc.title
        draftMarkdown = doc.notesMarkdown
        draftCategory = doc.category
        draftFolder = doc.folderName
        draftStatus = doc.docStatus
        draftTags = doc.tags
        draftSourceFile = doc.sourceFilePath
        draftGitCommit = doc.sourceGitCommit
        isDirty = false
        let file = doc.sourceFilePath
        let commit = doc.sourceGitCommit
        Task.detached(priority: .utility) {
            let status = GitFreshnessService.evaluate(filePath: file, pinnedCommit: commit)
            await MainActor.run {
                gitFreshness = status
            }
        }
    }

    private func addInlineTag() {
        let clean = newTagText
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
            .lowercased()
        guard !clean.isEmpty else { return }
        if !draftTags.contains(clean) {
            draftTags.append(clean)
            scheduleAutoSave()
        }
        newTagText = ""
    }

    private func appendSnippet(_ snippet: String) {
        draftMarkdown += snippet
        scheduleAutoSave()
    }

    private func scheduleAutoSave() {
        isDirty = true
        saveTask?.cancel()
        saveTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            flushSave()
        }
    }

    private func flushSave() {
        saveTask?.cancel()
        guard isDirty else { return }
        var updated = item
        let cleanTitle = draftTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.title = cleanTitle.isEmpty ? "Untitled Note" : cleanTitle
        updated.notesMarkdown = draftMarkdown
        updated.category = draftCategory
        updated.folderName = draftFolder
        updated.docStatus = draftStatus
        updated.tags = draftTags
        updated.sourceFilePath = draftSourceFile
        updated.sourceGitCommit = draftGitCommit
        // Only rebuild the graph when links or the title changed, not on every keystroke pause.
        let linksChanged = updated.title != item.title
            || MarkdownText.wikiLinks(in: updated.notesMarkdown) != MarkdownText.wikiLinks(in: item.notesMarkdown)
        store.update(updated)
        if linksChanged { store.graphRevision += 1 }
        isDirty = false
    }

    private func exportAsMarkdownFile() {
        let panel = NSSavePanel()
        panel.title = "Export Markdown Note"
        let safeName = (draftTitle.isEmpty ? "Untitled Note" : draftTitle)
            .replacingOccurrences(of: "/", with: "-")
        panel.nameFieldStringValue = "\(safeName).md"
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let full = "# \(draftTitle)\n\n\(draftMarkdown)"
        do {
            try full.write(to: url, atomically: true, encoding: .utf8)
            store.showToast("Exported \(url.lastPathComponent)")
        } catch {
            store.showToast("Export failed: \(error.localizedDescription)")
        }
    }
}

// MARK: - Reusable Obsidian Markdown Renderer with Clickable [[WikiLinks]]

struct ObsidianMarkdownRenderer: View {
    @Environment(DocStore.self) private var store
    let markdown: String
    var zoom: Double = 1.0
    let onTapWikiLink: (String) -> Void
    var onToggleChecklistLine: ((Int) -> Void)? = nil

    private enum CalloutKind: String {
        case note = "NOTE"
        case tip = "TIP"
        case warning = "WARNING"
        case caution = "CAUTION"

        var color: Color {
            switch self {
            case .note: return .blue
            case .tip: return .green
            case .warning: return .orange
            case .caution: return .red
            }
        }

        var icon: String {
            switch self {
            case .note: return "info.circle.fill"
            case .tip: return "lightbulb.fill"
            case .warning: return "exclamationmark.triangle.fill"
            case .caution: return "flame.fill"
            }
        }
    }

    private enum Block: Identifiable {
        case heading(id: Int, lineIndex: Int, level: Int, text: String)
        case codeBlock(id: Int, language: String, code: String)
        case image(id: Int, alt: String, source: String)
        case callout(id: Int, kind: CalloutKind, text: String)
        case table(id: Int, headers: [String], rows: [[String]])
        case quote(id: Int, text: String)
        case checklist(id: Int, lineIndex: Int, checked: Bool, text: String)
        case bullet(id: Int, text: String)
        case divider(id: Int)
        case paragraph(id: Int, text: String)

        var id: Int {
            switch self {
            case .heading(let id, _, _, _),
                 .codeBlock(let id, _, _),
                 .image(let id, _, _),
                 .callout(let id, _, _),
                 .table(let id, _, _),
                 .quote(let id, _),
                 .checklist(let id, _, _, _),
                 .bullet(let id, _),
                 .divider(let id),
                 .paragraph(let id, _):
                return id
            }
        }
    }

    var body: some View {
        let blocks = parseBlocks(markdown)
        VStack(alignment: .leading, spacing: 14 * zoom) {
            if blocks.isEmpty {
                Text("Preview will appear here as you type...")
                    .font(.system(size: 12 * zoom))
                    .foregroundStyle(.tertiary)
            } else {
                ForEach(blocks) { block in
                    renderBlock(block)
                }
            }
        }
    }

    @ViewBuilder
    private func renderBlock(_ block: Block) -> some View {
        switch block {
        case .heading(_, let lineIndex, let level, let text):
            VStack(alignment: .leading, spacing: 6) {
                Text(inlineAttributed(text))
                    .font(
                        level == 1
                        ? .system(size: 25 * zoom, weight: .bold)
                        : (level == 2 ? .system(size: 19.5 * zoom, weight: .bold) : .system(size: 16 * zoom, weight: .semibold))
                    )
                    .textSelection(.enabled)
                if level == 1 {
                    Divider().opacity(0.4)
                }
            }
            .padding(.top, level == 1 ? 18 : (level == 2 ? 14 : 10))
            .id("heading-line-\(lineIndex)")

        case .codeBlock(_, let language, let code):
            if language.lowercased() == "mermaid" {
                MermaidDiagramBlockView(source: code)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text(language.isEmpty ? "CODE" : language.uppercased())
                            .font(.system(size: 10 * zoom, weight: .bold, design: .monospaced))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(code, forType: .string)
                            store.showToast("Copied code block")
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "doc.on.doc")
                                    .font(.system(size: 10 * zoom))
                                Text("Copy")
                                    .font(.system(size: 10.5 * zoom, weight: .medium))
                            }
                            .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Color.primary.opacity(0.04))

                    Divider().opacity(0.35)

                    ScrollView(.horizontal, showsIndicators: false) {
                        Text(SyntaxHighlighter.highlight(code, language: language.isEmpty ? "swift" : language))
                            .font(.system(size: 13 * zoom, design: .monospaced))
                            .lineSpacing(4)
                            .textSelection(.enabled)
                            .padding(14)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(nsColor: .controlBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: AegisDS.controlRadius))
                .overlay(RoundedRectangle(cornerRadius: AegisDS.controlRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
            }

        case .image(_, let alt, let source):
            markdownImageView(alt: alt, source: source)

        case .callout(_, let kind, let text):
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: kind.icon)
                    .font(.system(size: 12 * zoom))
                    .foregroundStyle(kind.color)
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: 4) {
                    Text(kind.rawValue)
                        .font(.system(size: 10 * zoom).weight(.bold))
                        .foregroundStyle(kind.color)
                    lineWithWikiLinks(text)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(kind.color.opacity(0.10))
            .clipShape(RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(kind.color.opacity(0.28), lineWidth: 1))

        case .table(_, let headers, let rows):
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    ForEach(Array(headers.enumerated()), id: \.offset) { _, h in
                        Text(inlineAttributed(h))
                            .font(.system(size: 10 * zoom).weight(.bold))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                    }
                }
                .background(AegisDS.subtleFill)

                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    Divider().opacity(0.45)
                    HStack(spacing: 0) {
                        ForEach(Array(headers.indices), id: \.self) { colIdx in
                            let cell = colIdx < row.count ? row[colIdx] : ""
                            Text(inlineAttributed(cell))
                                .font(.system(size: 12 * zoom))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                        }
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(AegisDS.cardBorder, lineWidth: 1))

        case .quote(_, let text):
            HStack(alignment: .top, spacing: 10) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(AegisDS.accent)
                    .frame(width: 3)
                lineWithWikiLinks(text)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 2)

        case .checklist(_, let lineIndex, let checked, let text):
            HStack(alignment: .top, spacing: 8) {
                Button {
                    onToggleChecklistLine?(lineIndex)
                } label: {
                    Image(systemName: checked ? "checkmark.square.fill" : "square")
                        .font(.system(size: 15 * zoom))
                        .foregroundStyle(checked ? Color.green : Color.secondary)
                        .padding(.top, 1)
                }
                .buttonStyle(.plain)
                .disabled(onToggleChecklistLine == nil)

                lineWithWikiLinks(text)
                    .strikethrough(checked, color: .secondary)
                    .foregroundStyle(checked ? .secondary : .primary)
            }

        case .bullet(_, let text):
            HStack(alignment: .top, spacing: 8) {
                Text("•")
                    .font(.system(size: 13 * zoom).bold())
                    .foregroundStyle(AegisDS.accent)
                lineWithWikiLinks(text)
            }
            .padding(.leading, 4)

        case .divider:
            Divider().padding(.vertical, 4)

        case .paragraph(_, let text):
            lineWithWikiLinks(text)
        }
    }

    @ViewBuilder
    private func lineWithWikiLinks(_ text: String) -> some View {
        let wikiTargets = KnowledgeGraphEngine.extractWikiLinks(from: text)
        VStack(alignment: .leading, spacing: 6) {
            Text(inlineAttributed(text))
                .font(.system(size: 14.5 * zoom))
                .lineSpacing(6)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)

            if !wikiTargets.isEmpty {
                HStack(spacing: 6) {
                    ForEach(wikiTargets, id: \.self) { target in
                        Button {
                            onTapWikiLink(target)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.up.right.square")
                                    .font(.system(size: 10 * zoom))
                                Text("[[\(target)]]")
                                    .font(.system(size: 10 * zoom).weight(.semibold))
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(AegisDS.accent.opacity(0.16))
                            .foregroundStyle(AegisDS.accent)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func inlineAttributed(_ raw: String) -> AttributedString {
        (try? AttributedString(markdown: raw, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(raw)
    }

    private func parseBlocks(_ raw: String) -> [Block] {
        let lines = raw.components(separatedBy: "\n")
        var blocks: [Block] = []
        var idx = 0
        var blockID = 0

        while idx < lines.count {
            let line = lines[idx]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("```") {
                let lang = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                var codeLines: [String] = []
                idx += 1
                while idx < lines.count && !lines[idx].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                    codeLines.append(lines[idx])
                    idx += 1
                }
                blocks.append(.codeBlock(id: blockID, language: lang, code: codeLines.joined(separator: "\n")))
                blockID += 1
                idx += 1
                continue
            }

            if trimmed.isEmpty {
                idx += 1
                continue
            }

            if trimmed == "---" || trimmed == "***" {
                blocks.append(.divider(id: blockID))
            } else if let img = parseImageLine(trimmed) {
                blocks.append(.image(id: blockID, alt: img.alt, source: img.source))
            } else if trimmed.hasPrefix("|"), idx + 1 < lines.count,
                      lines[idx + 1].trimmingCharacters(in: .whitespaces).hasPrefix("|"),
                      lines[idx + 1].contains("---") {
                let headers = parseTableCells(trimmed)
                var rows: [[String]] = []
                idx += 2
                while idx < lines.count {
                    let rowLine = lines[idx].trimmingCharacters(in: .whitespaces)
                    guard rowLine.hasPrefix("|") else { break }
                    rows.append(parseTableCells(rowLine))
                    idx += 1
                }
                blocks.append(.table(id: blockID, headers: headers, rows: rows))
                blockID += 1
                continue
            } else if trimmed.hasPrefix("### ") {
                blocks.append(.heading(id: blockID, lineIndex: idx, level: 3, text: String(trimmed.dropFirst(4))))
            } else if trimmed.hasPrefix("## ") {
                blocks.append(.heading(id: blockID, lineIndex: idx, level: 2, text: String(trimmed.dropFirst(3))))
            } else if trimmed.hasPrefix("# ") {
                blocks.append(.heading(id: blockID, lineIndex: idx, level: 1, text: String(trimmed.dropFirst(2))))
            } else if trimmed.hasPrefix("> [!NOTE]") {
                let body = String(trimmed.dropFirst("> [!NOTE]".count)).trimmingCharacters(in: .whitespaces)
                blocks.append(.callout(id: blockID, kind: .note, text: body))
            } else if trimmed.hasPrefix("> [!TIP]") {
                let body = String(trimmed.dropFirst("> [!TIP]".count)).trimmingCharacters(in: .whitespaces)
                blocks.append(.callout(id: blockID, kind: .tip, text: body))
            } else if trimmed.hasPrefix("> [!WARNING]") {
                let body = String(trimmed.dropFirst("> [!WARNING]".count)).trimmingCharacters(in: .whitespaces)
                blocks.append(.callout(id: blockID, kind: .warning, text: body))
            } else if trimmed.hasPrefix("> [!CAUTION]") {
                let body = String(trimmed.dropFirst("> [!CAUTION]".count)).trimmingCharacters(in: .whitespaces)
                blocks.append(.callout(id: blockID, kind: .caution, text: body))
            } else if trimmed.hasPrefix("> ") {
                blocks.append(.quote(id: blockID, text: String(trimmed.dropFirst(2))))
            } else if trimmed.hasPrefix("- [x] ") || trimmed.hasPrefix("- [X] ") {
                blocks.append(.checklist(id: blockID, lineIndex: idx, checked: true, text: String(trimmed.dropFirst(6))))
            } else if trimmed.hasPrefix("- [ ] ") {
                blocks.append(.checklist(id: blockID, lineIndex: idx, checked: false, text: String(trimmed.dropFirst(6))))
            } else if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
                blocks.append(.bullet(id: blockID, text: String(trimmed.dropFirst(2))))
            } else {
                blocks.append(.paragraph(id: blockID, text: trimmed))
            }

            blockID += 1
            idx += 1
        }
        return blocks
    }

    private func parseTableCells(_ line: String) -> [String] {
        var s = line.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("|") { s.removeFirst() }
        if s.hasSuffix("|") { s.removeLast() }
        return s.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private func parseImageLine(_ line: String) -> (alt: String, source: String)? {
        guard line.hasPrefix("!["), let mid = line.range(of: "]("), line.hasSuffix(")") else { return nil }
        let alt = String(line[line.index(line.startIndex, offsetBy: 2)..<mid.lowerBound])
        let src = String(line[mid.upperBound..<line.index(before: line.endIndex)]).trimmingCharacters(in: .whitespaces)
        return src.isEmpty ? nil : (alt, src)
    }

    @ViewBuilder
    private func markdownImageView(alt: String, source: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if source.hasPrefix("attachment://") {
                let filename = String(source.dropFirst("attachment://".count))
                let url = store.attachmentFileURL(for: filename)
                if let nsImg = NSImage(contentsOf: url) {
                    Image(nsImage: nsImg)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxWidth: 680, maxHeight: 420, alignment: .leading)
                        .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
                        .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
                } else {
                    Label("Missing image: \(filename)", systemImage: "photo.badge.exclamationmark")
                        .font(.system(size: 10 * zoom))
                        .foregroundStyle(.secondary)
                        .padding(10)
                        .background(AegisDS.cardFill)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            } else if source.hasPrefix("file://"), let url = URL(string: source), let nsImg = NSImage(contentsOf: url) {
                Image(nsImage: nsImg)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: 680, maxHeight: 420, alignment: .leading)
                    .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
                    .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
            } else if let remoteURL = URL(string: source), source.hasPrefix("http") {
                AsyncImage(url: remoteURL) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(maxWidth: 680, maxHeight: 420, alignment: .leading)
                            .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
                    case .failure:
                        Label("Failed to load image: \(source)", systemImage: "photo.badge.exclamationmark")
                            .font(.system(size: 10 * zoom))
                            .foregroundStyle(.secondary)
                    default:
                        ProgressView().padding(16)
                    }
                }
            }

            if !alt.isEmpty {
                Text(alt)
                    .font(.system(size: 10 * zoom))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}
