import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Archify-style living architecture map: modules from a repo, linked to docs, with drift markers.
struct ArchitectureMapView: View {
    @Environment(DocStore.self) private var store
    private var kos: KnowledgeOS { KnowledgeOS.shared }
    var onOpenDoc: (DocItem) -> Void

    @AppStorage("KOS.arch.recentRepos") private var recentReposRaw: String = ""
    @State private var repoPath: String?
    @State private var report: RepoDiagnosisReport?
    @State private var isScanning = false
    @State private var selected: String?
    @State private var zoom: CGFloat = 1

    private var recentRepos: [String] { recentReposRaw.split(separator: "\n").map(String.init).filter { !$0.isEmpty } }

    var body: some View {
        VStack(spacing: 0) {
            header.padding(.horizontal, 24).padding(.vertical, 16)
            Divider().opacity(0.5)
            if isScanning {
                VStack(spacing: 10) { ProgressView(); Text("Mapping repository…").foregroundStyle(.secondary) }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let report {
                HStack(spacing: 0) {
                    GeometryReader { geo in
                        mapCanvas(report)
                            .onAppear { fitZoom(report, width: geo.size.width, height: geo.size.height) }
                            .onChange(of: report.repoPath) { _, _ in fitZoom(report, width: geo.size.width, height: geo.size.height) }
                    }
                    Divider().opacity(0.5)
                    detailPanel(report).frame(width: 300)
                        .transaction { $0.animation = nil }
                }
            } else {
                emptyState
            }
        }
        .onAppear {
            if report == nil, let first = recentRepos.first, FileManager.default.fileExists(atPath: first) { scan(first) }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(report.map { "Architecture · \($0.repoName)" } ?? "Architecture").font(.system(size: 22, weight: .bold))
                Text(report.map { "\($0.modules.count) modules · \($0.edges.count) dependencies · \($0.cycles.count) cycles\($0.gitCommit.map { " · @\($0)" } ?? "")" }
                     ?? "Map any repository into a living diagram connected to your docs.")
                    .font(.system(size: 12.5)).foregroundStyle(.secondary)
            }
            Spacer()
            if report != nil {
                HStack(spacing: 2) {
                    Button { zoom = max(0.5, zoom - 0.15) } label: { Image(systemName: "minus.magnifyingglass") }
                    Button { zoom = 1 } label: { Text("\(Int(zoom * 100))%").font(.caption.monospacedDigit()).frame(width: 40) }
                    Button { zoom = min(1.8, zoom + 0.15) } label: { Image(systemName: "plus.magnifyingglass") }
                }
                .buttonStyle(.borderless)
                Menu {
                    Button("Save diagnosis as doc", systemImage: "doc.badge.plus", action: saveDiagnosisDoc)
                    Button("Walkthrough of latest commit", systemImage: "point.topleft.down.to.point.bottomright.curvepath", action: createCommitWalkthrough)
                    Button("Export interactive HTML…", systemImage: "square.and.arrow.up", action: exportHTML)
                    Divider()
                    Button("Rescan", systemImage: "arrow.clockwise") { if let p = repoPath { scan(p) } }
                } label: {
                    Label("Actions", systemImage: "sparkles")
                }
                .fixedSize()
            }
            Menu {
                Button("Choose repository…", systemImage: "folder", action: chooseRepo)
                if !recentRepos.isEmpty {
                    Divider()
                    ForEach(recentRepos, id: \.self) { p in
                        Button((p as NSString).lastPathComponent) { scan(p) }
                    }
                }
            } label: {
                Label(repoPath.map { ($0 as NSString).lastPathComponent } ?? "Choose repo", systemImage: "chevron.left.forwardslash.chevron.right")
            }
            .fixedSize()
        }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "point.3.filled.connected.trianglepath.dotted").font(.system(size: 40)).foregroundStyle(AegisDS.accent)
            Text("Map a repository").font(.title2.bold())
            Text("AegisDocs scans the code, draws its modules and dependencies, links each module to the docs that describe it, and flags docs that drifted from the code.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary).frame(maxWidth: 440)
            Button("Choose repository…", action: chooseRepo).buttonStyle(.borderedProminent).controlSize(.large)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Layout

    private struct NodeLayout { let name: String; let rect: CGRect }

    private func layout(_ report: RepoDiagnosisReport) -> (nodes: [String: CGRect], size: CGSize) {
        ArchitectureLayout.compute(names: report.modules.map(\.name), edges: report.edges.map { ($0.from, $0.to) })
    }

    /// Shrinks the diagram so the whole map is visible on first load (never enlarges past 100%).
    private func fitZoom(_ report: RepoDiagnosisReport, width: CGFloat, height: CGFloat) {
        let size = layout(report).size
        guard size.width > 0, size.height > 0, width > 0, height > 0 else { return }
        zoom = max(0.5, min(1, min(width / size.width, height / size.height)))
    }

    private func linkedDocs(for module: String, in report: RepoDiagnosisReport) -> [DocItem] {
        let short = (module.split(separator: "/").last.map(String.init) ?? module).lowercased()
        guard short.count >= 3 else { return [] }
        let dir = moduleDirectory(module, report: report)
        return store.items.filter { d in
            if let src = d.sourceFilePath, let dir, src.hasPrefix(dir) { return true }
            if d.title.lowercased().contains(short) { return true }
            return d.tags.contains { $0.lowercased() == short }
        }
    }

    private func moduleDirectory(_ module: String, report: RepoDiagnosisReport) -> String? {
        let fm = FileManager.default
        for prefix in ["Sources/", "src/", "packages/", "app/", ""] {
            let p = (report.repoPath as NSString).appendingPathComponent(prefix + module)
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: p, isDirectory: &isDir), isDir.boolValue { return p }
        }
        return nil
    }

    private func hasDrift(_ docs: [DocItem]) -> Bool {
        let ids = Set(docs.map(\.id))
        return kos.pendingProposals.contains { $0.kind == .drift && $0.docID.map(ids.contains) == true }
    }

    // MARK: Canvas

    private func mapCanvas(_ report: RepoDiagnosisReport) -> some View {
        let (rects, size) = layout(report)
        let cycleSet = Set(report.cycles.flatMap { [$0.0 + "->" + $0.1, $0.1 + "->" + $0.0] })
        let maxFiles = max(1, report.modules.map(\.fileCount).max() ?? 1)
        return ScrollView([.horizontal, .vertical]) {
            ZStack(alignment: .topLeading) {
                Canvas { ctx, _ in
                    for (from, to) in report.edges {
                        guard let a = rects[from], let b = rects[to] else { continue }
                        let start = CGPoint(x: a.maxX, y: a.midY)
                        let end = CGPoint(x: b.minX, y: b.midY)
                        var path = Path()
                        if end.x > start.x {
                            path.move(to: start)
                            let dx = (end.x - start.x) / 2
                            path.addCurve(to: end, control1: CGPoint(x: start.x + dx, y: start.y), control2: CGPoint(x: end.x - dx, y: end.y))
                        } else {
                            let s = CGPoint(x: a.midX, y: a.maxY), e = CGPoint(x: b.midX, y: b.maxY)
                            path.move(to: s)
                            path.addCurve(to: e, control1: CGPoint(x: s.x, y: s.y + 60), control2: CGPoint(x: e.x, y: e.y + 60))
                        }
                        let highlighted = selected == from || selected == to
                        let isCycle = cycleSet.contains("\(from)->\(to)")
                        let color: Color = isCycle ? .red : (highlighted ? AegisDS.accent : Color.secondary.opacity(0.35))
                        ctx.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: highlighted ? 2 : 1.2, dash: isCycle ? [5, 4] : []))
                        // arrow head
                        let tip = end.x > start.x ? end : CGPoint(x: b.midX, y: b.maxY)
                        var head = Path()
                        if end.x > start.x {
                            head.move(to: tip); head.addLine(to: CGPoint(x: tip.x - 7, y: tip.y - 4)); head.addLine(to: CGPoint(x: tip.x - 7, y: tip.y + 4))
                        } else {
                            head.move(to: tip); head.addLine(to: CGPoint(x: tip.x - 4, y: tip.y + 7)); head.addLine(to: CGPoint(x: tip.x + 4, y: tip.y + 7))
                        }
                        head.closeSubpath()
                        ctx.fill(head, with: .color(color))
                    }
                }
                .frame(width: size.width, height: size.height)

                ForEach(report.modules, id: \.name) { m in
                    if let r = rects[m.name] {
                        let docs = linkedDocs(for: m.name, in: report)
                        let drift = hasDrift(docs)
                        moduleNode(m, docsCount: docs.count, drift: drift, weight: Double(m.fileCount) / Double(maxFiles))
                            .frame(width: r.width, height: r.height)
                            .offset(x: r.minX, y: r.minY)
                    }
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .scaleEffect(zoom, anchor: .topLeading)
            .frame(width: size.width * zoom, height: size.height * zoom, alignment: .topLeading)
        }
        .background(
            Canvas { ctx, sz in
                let step: CGFloat = 20
                for x in stride(from: 0, through: sz.width, by: step) {
                    for y in stride(from: 0, through: sz.height, by: step) {
                        ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1.4, height: 1.4)), with: .color(.secondary.opacity(0.18)))
                    }
                }
            }
        )
    }

    private func moduleNode(_ m: RepoDiagnosisReport.ModuleSummary, docsCount: Int, drift: Bool, weight: Double) -> some View {
        let isSel = selected == m.name
        return Button {
            withAnimation(.snappy(duration: 0.18)) { selected = isSel ? nil : m.name }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Circle().fill(AegisDS.accent.opacity(0.35 + 0.65 * weight)).frame(width: 7, height: 7)
                    Text(m.name.split(separator: "/").last.map(String.init) ?? m.name)
                        .font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                    Spacer(minLength: 0)
                    if drift { Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 10)).foregroundStyle(.orange) }
                }
                Text("\(m.fileCount) files · \(m.totalLines.formatted()) lines").font(.system(size: 10.5)).foregroundStyle(.secondary)
                HStack(spacing: 4) {
                    Image(systemName: "doc.text").font(.system(size: 9))
                    Text(docsCount == 0 ? "no docs" : "\(docsCount) doc\(docsCount == 1 ? "" : "s")").font(.system(size: 10))
                    if !m.hotspotFiles.isEmpty {
                        Image(systemName: "flame").font(.system(size: 9)).foregroundStyle(.orange)
                        Text("\(m.hotspotFiles.count)").font(.system(size: 10))
                    }
                }
                .foregroundStyle(docsCount == 0 ? Color.red.opacity(0.8) : Color.secondary)
            }
            .padding(.horizontal, 10).padding(.vertical, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(nsColor: .controlBackgroundColor)))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(isSel ? AegisDS.accent : (drift ? Color.orange.opacity(0.7) : Color.primary.opacity(0.1)), lineWidth: isSel ? 2 : 1)
            )
            .shadow(color: .black.opacity(isSel ? 0.15 : 0.05), radius: isSel ? 8 : 3, y: 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Detail panel

    @ViewBuilder
    private func detailPanel(_ report: RepoDiagnosisReport) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let name = selected, let m = report.modules.first(where: { $0.name == name }) {
                    let docs = linkedDocs(for: name, in: report)
                    Text(name).font(.system(size: 16, weight: .bold))
                    HStack(spacing: 6) {
                        KOSPill(text: "\(m.fileCount) files")
                        KOSPill(text: "\(m.totalLines.formatted()) lines")
                        if hasDrift(docs) { KOSPill(text: "drift", tint: .orange, icon: "exclamationmark.triangle") }
                    }
                    panelSection("Docs") {
                        if docs.isEmpty {
                            Text("No docs describe this module yet.").font(.callout).foregroundStyle(.secondary)
                            Button("Create module doc", systemImage: "doc.badge.plus") { createModuleDoc(m, report: report) }
                                .buttonStyle(.borderedProminent).controlSize(.small)
                        }
                        ForEach(docs.prefix(12)) { d in
                            Button { onOpenDoc(d) } label: {
                                Label(d.title, systemImage: d.kind.systemImage).font(.system(size: 12)).lineLimit(1)
                            }
                            .buttonStyle(.link)
                        }
                    }
                    panelSection("Depends on") {
                        let deps = report.edges.filter { $0.from == name }.map { $0.to }
                        if deps.isEmpty { Text("—").foregroundStyle(.tertiary) }
                        ForEach(deps, id: \.self) { d in Button(d) { selected = d }.buttonStyle(.link).font(.system(size: 12)) }
                    }
                    panelSection("Used by") {
                        let users = report.edges.filter { $0.to == name }.map { $0.from }
                        if users.isEmpty { Text("—").foregroundStyle(.tertiary) }
                        ForEach(users, id: \.self) { d in Button(d) { selected = d }.buttonStyle(.link).font(.system(size: 12)) }
                    }
                    if !m.hotspotFiles.isEmpty {
                        panelSection("Hotspots") {
                            ForEach(Array(m.hotspotFiles.prefix(6).enumerated()), id: \.offset) { _, h in
                                Button { NSWorkspace.shared.open(URL(fileURLWithPath: h.path)) } label: {
                                    HStack { Text(h.name).lineLimit(1); Spacer(); Text("\(h.lines)").foregroundStyle(.orange) }
                                        .font(.system(size: 12))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                } else {
                    Text("Overview").font(.system(size: 16, weight: .bold))
                    let undocumented = report.modules.filter { linkedDocs(for: $0.name, in: report).isEmpty }
                    panelSection("Coverage") {
                        let covered = report.modules.count - undocumented.count
                        ProgressView(value: Double(covered), total: Double(max(1, report.modules.count))).tint(.green)
                        Text("\(covered) of \(report.modules.count) modules have docs").font(.caption).foregroundStyle(.secondary)
                    }
                    if !undocumented.isEmpty {
                        panelSection("Undocumented") {
                            ForEach(undocumented, id: \.name) { m in
                                Button(m.name) { selected = m.name }.buttonStyle(.link).font(.system(size: 12))
                            }
                        }
                    }
                    if !report.cycles.isEmpty {
                        panelSection("Cycles") {
                            ForEach(Array(report.cycles.enumerated()), id: \.offset) { _, c in
                                Text("\(c.0) ⇄ \(c.1)").font(.system(size: 12)).foregroundStyle(.red)
                            }
                        }
                    }
                    Text("Click a module to see its docs, dependencies and hotspots.").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func panelSection<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased()).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.secondary).tracking(0.5)
            content()
        }
    }

    // MARK: Actions

    private func chooseRepo() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Map Repository"
        if panel.runModal() == .OK, let url = panel.url { scan(url.path) }
    }

    private func scan(_ path: String) {
        repoPath = path
        selected = nil
        isScanning = true
        var recents = recentRepos.filter { $0 != path }
        recents.insert(path, at: 0)
        recentReposRaw = recents.prefix(6).joined(separator: "\n")
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                RepoArchitectureScannerService.scan(folderURL: URL(fileURLWithPath: path))
            }.value
            report = result
            isScanning = false
        }
    }

    private func saveDiagnosisDoc() {
        guard let report else { return }
        let artifacts = RepoArchitectureScannerService.buildArtifacts(from: report)
        var doc = artifacts.doc
        if !doc.tags.contains("architecture") { doc.tags.append("architecture") }
        store.add(doc, openImmediately: false)
        kos.log("point.3.connected.trianglepath.dotted", "architecture", "Saved architecture diagnosis for \(report.repoName)")
        onOpenDoc(doc)
    }

    private func createModuleDoc(_ m: RepoDiagnosisReport.ModuleSummary, report: RepoDiagnosisReport) {
        let short = m.name.split(separator: "/").last.map(String.init) ?? m.name
        let deps = report.edges.filter { $0.from == m.name }.map { "- [[\($0.to.split(separator: "/").last.map(String.init) ?? $0.to)]]" }
        let md = """
        # \(short)

        > Module `\(m.name)` in **\(report.repoName)** · \(m.fileCount) files · \(m.totalLines) lines

        ## Purpose
        _Describe what this module is responsible for._

        ## Key files
        \(m.hotspotFiles.prefix(5).map { "- `\($0.name)` (\($0.lines) lines)" }.joined(separator: "\n"))

        ## Depends on
        \(deps.isEmpty ? "_None_" : deps.joined(separator: "\n"))
        """
        var doc = DocItem(title: short, kind: .note, category: .other, notesMarkdown: md,
                          tags: [short.lowercased(), "module", report.repoName.lowercased()], docStatus: .draft)
        if let dir = moduleDirectory(m.name, report: report) {
            doc.sourceFilePath = dir
            doc.sourceGitCommit = GitFreshnessService.currentCommitHash(forFilePath: dir)
        }
        store.add(doc, openImmediately: false)
        onOpenDoc(doc)
    }

    private func runGit(_ args: [String], in dir: String) -> String {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        proc.arguments = ["-C", dir] + args
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = Pipe()
        guard (try? proc.run()) != nil else { return "" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        return String(data: data, encoding: .utf8) ?? ""
    }

    private func createCommitWalkthrough() {
        guard let report else { return }
        let header = runGit(["log", "-1", "--format=%h%n%s%n%an%n%ad", "--date=short"], in: report.repoPath)
            .components(separatedBy: "\n")
        guard header.count >= 2, !header[0].isEmpty else {
            store.showToast("This folder is not a git repository.")
            return
        }
        let files = runGit(["show", "--name-only", "--format=", "HEAD"], in: report.repoPath)
            .components(separatedBy: "\n").filter { !$0.isEmpty }
        let stat = runGit(["show", "--stat", "--format=", "HEAD"], in: report.repoPath)
            .components(separatedBy: "\n").last(where: { $0.contains("changed") })?.trimmingCharacters(in: .whitespaces) ?? ""

        var byModule: [String: [String]] = [:]
        for f in files {
            let full = (report.repoPath as NSString).appendingPathComponent(f)
            let module = report.modules.first { m in
                guard let dir = moduleDirectory(m.name, report: report) else { return false }
                return full.hasPrefix(dir + "/")
            }?.name ?? "Other"
            byModule[module, default: []].append(f)
        }
        var md = "# Commit \(header[0]): \(header[1])\n\n"
        md += "> \(header.count > 2 ? header[2] : "") · \(header.count > 3 ? header[3] : "") · \(stat)\n\n"
        md += "## Affected modules\n"
        for (module, list) in byModule.sorted(by: { $0.key < $1.key }) {
            md += "\n### \(module)\n"
            for f in list { md += "- `\(f)`\n" }
            if module != "Other" {
                let docs = linkedDocs(for: module, in: report)
                if !docs.isEmpty { md += "\nDocs to re-check: " + docs.prefix(5).map { "[[\($0.title)]]" }.joined(separator: ", ") + "\n" }
            }
        }
        let affected = byModule.keys.filter { $0 != "Other" }
        if !affected.isEmpty {
            func sid(_ s: String) -> String { "M_" + s.replacingOccurrences(of: "[^A-Za-z0-9]", with: "_", options: .regularExpression) }
            var mer = ["graph LR"]
            for m in report.modules { mer.append("  \(sid(m.name))[\"\(m.name)\"]") }
            for (a, b) in report.edges.prefix(40) { mer.append("  \(sid(a)) --> \(sid(b))") }
            for a in affected { mer.append("  style \(sid(a)) fill:#f59e0b33,stroke:#f59e0b") }
            md += "\n## Impact map\n```mermaid\n" + mer.joined(separator: "\n") + "\n```\n"
        }
        let doc = DocItem(title: "Walkthrough \(header[0]) · \(header[1].prefix(60))", kind: .note, category: .other,
                          notesMarkdown: md, tags: ["walkthrough", report.repoName.lowercased()], docStatus: .review)
        store.add(doc, openImmediately: false)
        kos.log("point.topleft.down.to.point.bottomright.curvepath", "walkthrough", "Created walkthrough for commit \(header[0])")
        Task { await kos.scan() }
        onOpenDoc(doc)
    }

    private func exportHTML() {
        guard let report else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.html]
        panel.nameFieldStringValue = "\(report.repoName)-architecture.html"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let (rects, size) = layout(report)
        func esc(_ s: String) -> String {
            s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
        }
        var svg = ""
        for (a, b) in report.edges {
            guard let ra = rects[a], let rb = rects[b] else { continue }
            let sx = ra.maxX, sy = ra.midY, ex = rb.minX, ey = rb.midY
            let dx = (ex - sx) / 2
            svg += "<path class=\"e\" data-a=\"\(esc(a))\" data-b=\"\(esc(b))\" d=\"M\(sx) \(sy) C\(sx + dx) \(sy) \(ex - dx) \(ey) \(ex) \(ey)\"/>"
        }
        var data: [[String: Any]] = []
        for m in report.modules {
            guard let r = rects[m.name] else { continue }
            let docs = linkedDocs(for: m.name, in: report)
            svg += "<g class=\"n\" data-id=\"\(esc(m.name))\" transform=\"translate(\(r.minX),\(r.minY))\"><rect width=\"\(r.width)\" height=\"\(r.height)\" rx=\"10\"/><text x=\"12\" y=\"26\" class=\"t\">\(esc(m.name.split(separator: "/").last.map(String.init) ?? m.name))</text><text x=\"12\" y=\"46\" class=\"s\">\(m.fileCount) files · \(m.totalLines) lines · \(docs.count) docs</text></g>"
            data.append(["id": m.name, "files": m.fileCount, "lines": m.totalLines,
                         "docs": docs.prefix(10).map(\.title), "hot": m.hotspotFiles.prefix(5).map { "\($0.name) (\($0.lines))" },
                         "deps": report.edges.filter { $0.from == m.name }.map { $0.to }])
        }
        let json = (try? JSONSerialization.data(withJSONObject: data)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
        let html = """
        <!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>\(esc(report.repoName)) architecture</title>
        <style>
        :root{--bg:#f7f7f9;--card:#fff;--tx:#18181b;--mut:#71717a;--line:#d4d4d8;--acc:#8a6bfa}
        @media (prefers-color-scheme:dark){:root{--bg:#141417;--card:#1d1d22;--tx:#ececf1;--mut:#9a9aa5;--line:#3a3a42}}
        body{margin:0;font-family:-apple-system,system-ui,sans-serif;background:var(--bg);color:var(--tx);display:flex;min-height:100vh}
        main{flex:1;overflow:auto;padding:16px}aside{width:300px;border-left:1px solid var(--line);padding:20px;background:var(--card)}
        h1{font-size:20px;margin:0 0 4px}p{color:var(--mut);margin:0 0 12px;font-size:13px}
        .e{fill:none;stroke:var(--line);stroke-width:1.4}.e.on{stroke:var(--acc);stroke-width:2.2}
        .n rect{fill:var(--card);stroke:var(--line)}.n{cursor:pointer}.n.on rect{stroke:var(--acc);stroke-width:2}
        .t{font-size:13px;font-weight:600;fill:var(--tx)}.s{font-size:11px;fill:var(--mut)}
        h3{font-size:11px;text-transform:uppercase;letter-spacing:.06em;color:var(--mut);margin:16px 0 6px}li{font-size:13px;margin:3px 0}
        </style></head><body><main><h1>\(esc(report.repoName))</h1><p>\(report.modules.count) modules · \(report.edges.count) dependencies · generated by AegisDocs</p>
        <svg width="\(size.width)" height="\(size.height)">\(svg)</svg></main>
        <aside id="d"><h1>Overview</h1><p>Click a module to inspect it.</p></aside>
        <script>
        const D=\(json);const by=Object.fromEntries(D.map(x=>[x.id,x]));
        const li=a=>a.length?'<ul>'+a.map(x=>'<li>'+x.replace(/</g,'&lt;')+'</li>').join('')+'</ul>':'<p>—</p>';
        document.querySelectorAll('.n').forEach(n=>n.onclick=()=>{const id=n.dataset.id,m=by[id];
        document.querySelectorAll('.n').forEach(x=>x.classList.toggle('on',x===n));
        document.querySelectorAll('.e').forEach(e=>e.classList.toggle('on',e.dataset.a===id||e.dataset.b===id));
        document.getElementById('d').innerHTML='<h1>'+id+'</h1><p>'+m.files+' files · '+m.lines+' lines</p><h3>Docs</h3>'+li(m.docs)+'<h3>Depends on</h3>'+li(m.deps)+'<h3>Hotspots</h3>'+li(m.hot);});
        </script></body></html>
        """
        do {
            try html.write(to: url, atomically: true, encoding: .utf8)
            NSWorkspace.shared.open(url)
        } catch {
            store.showToast("Export failed: \(error.localizedDescription)")
        }
    }
}

/// Layered left-to-right layout. Cycles are broken by ignoring DFS back edges, and empty layers are removed,
/// so every module lands in a compact, visible column.
enum ArchitectureLayout {
    static let nodeSize = CGSize(width: 180, height: 66)
    static let maxColumns = 4

    static func layers(names: [String], edges: [(String, String)]) -> [String: Int] {
        let nameSet = Set(names)
        var adj: [String: [String]] = [:]
        for (a, b) in edges where nameSet.contains(a) && nameSet.contains(b) && a != b { adj[a, default: []].append(b) }
        // 1. Keep only forward/tree/cross edges of a DFS (drops back edges → acyclic).
        var state: [String: Int] = [:] // 0 new, 1 on stack, 2 done
        var dag: [String: [String]] = [:]
        func dfs(_ n: String) {
            state[n] = 1
            for m in (adj[n] ?? []).sorted() {
                switch state[m] ?? 0 {
                case 0: dag[n, default: []].append(m); dfs(m)
                case 2: dag[n, default: []].append(m)
                default: break // back edge (cycle) ignored for layout
                }
            }
            state[n] = 2
        }
        let indegree = Dictionary(grouping: edges.map(\.1), by: { $0 }).mapValues(\.count)
        for n in names.sorted(by: { (indegree[$0] ?? 0, $0) < (indegree[$1] ?? 0, $1) }) where (state[n] ?? 0) == 0 { dfs(n) }
        // 2. Longest path from sources on the DAG.
        var depth: [String: Int] = [:]
        func longest(_ n: String) -> Int {
            if let d = depth[n] { return d }
            depth[n] = 0
            let parents = dag.filter { $0.value.contains(n) }.map(\.key)
            let d = parents.map { longest($0) + 1 }.max() ?? 0
            depth[n] = d
            return d
        }
        for n in names { _ = longest(n) }
        // 3. Compress empty layers.
        let used = Array(Set(depth.values)).sorted()
        let remap = Dictionary(uniqueKeysWithValues: used.enumerated().map { ($1, $0) })
        var result = depth.mapValues { remap[$0] ?? 0 }
        // 4. Long dependency chains become a single unreadable row: fold them into at most `maxColumns` bands.
        let layerCount = used.count
        if layerCount > maxColumns {
            result = result.mapValues { $0 * maxColumns / layerCount }
        }
        return result
    }

    static func compute(names: [String], edges: [(String, String)]) -> (nodes: [String: CGRect], size: CGSize) {
        guard !names.isEmpty else { return ([:], .zero) }
        let layer = layers(names: names, edges: edges)
        let columns = Dictionary(grouping: names, by: { layer[$0] ?? 0 })
        let w = nodeSize.width, h = nodeSize.height
        let colGap: CGFloat = 90, rowGap: CGFloat = 22, pad: CGFloat = 40
        let maxRows = columns.values.map(\.count).max() ?? 1
        let totalH = CGFloat(maxRows) * (h + rowGap) - rowGap
        var rects: [String: CGRect] = [:]
        for (col, list) in columns {
            let sorted = list.sorted()
            let colH = CGFloat(sorted.count) * (h + rowGap) - rowGap
            let offsetY = (totalH - colH) / 2
            for (row, name) in sorted.enumerated() {
                rects[name] = CGRect(x: pad + CGFloat(col) * (w + colGap), y: pad + offsetY + CGFloat(row) * (h + rowGap), width: w, height: h)
            }
        }
        let cols = (columns.keys.max() ?? 0) + 1
        return (rects, CGSize(width: pad * 2 + CGFloat(cols) * w + CGFloat(cols - 1) * colGap, height: pad * 2 + totalH))
    }
}
