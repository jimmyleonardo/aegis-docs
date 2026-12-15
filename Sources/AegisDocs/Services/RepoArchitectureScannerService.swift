import Foundation

struct RepoDiagnosisReport {
    struct ModuleSummary {
        let name: String
        let fileCount: Int
        let totalLines: Int
        let imports: Set<String>
        let hotspotFiles: [(name: String, lines: Int, path: String)]
    }

    let repoName: String
    let repoPath: String
    let gitCommit: String?
    let modules: [ModuleSummary]
    let edges: [(from: String, to: String)]
    let cycles: [(String, String)]
    let hotspots: [(module: String, file: String, lines: Int, path: String)]
}

/// Archify-inspired Codebase Architecture Scanner:
/// Scans a local repository (Swift, TS/JS, Python, Go, Rust, Java, Kotlin, C/C++),
/// maps module dependencies, detects circular dependencies & complexity hotspots,
/// and produces a Diagnosis Markdown Doc + Canvas Board + Fix-Task Blueprint.
enum RepoArchitectureScannerService {
    private static let supportedExtensions: Set<String> = [
        "swift", "ts", "tsx", "js", "jsx", "py", "go", "rs", "java", "kt", "c", "cpp", "h", "hpp"
    ]
    private static let ignoredDirs: Set<String> = [
        ".git", ".build", "node_modules", "dist", "build", "target", ".next", "DerivedData", "Pods", ".venv", "__pycache__"
    ]

    static func scan(folderURL: URL) -> RepoDiagnosisReport {
        let fm = FileManager.default
        let rootPath = folderURL.path
        let repoName = folderURL.lastPathComponent
        let gitCommit = GitFreshnessService.currentCommitHash(forFilePath: rootPath)

        var moduleFiles: [String: [URL]] = [:]
        if let enumerator = fm.enumerator(
            at: folderURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) {
            for case let fileURL as URL in enumerator {
                let name = fileURL.lastPathComponent
                if ignoredDirs.contains(name) {
                    enumerator.skipDescendants()
                    continue
                }
                let ext = fileURL.pathExtension.lowercased()
                guard supportedExtensions.contains(ext) else { continue }

                let rel = fileURL.path.replacingOccurrences(of: rootPath + "/", with: "")
                let comps = rel.split(separator: "/").map(String.init)
                let moduleName: String
                if comps.count >= 4 && (comps[0] == "Sources" || comps[0] == "src" || comps[0] == "packages" || comps[0] == "app") {
                    moduleName = "\(comps[1])/\(comps[2])"
                } else if comps.count == 3 && (comps[0] == "Sources" || comps[0] == "src" || comps[0] == "packages" || comps[0] == "app") {
                    // A file directly inside a target folder belongs to that target, not to a module named after the file.
                    moduleName = comps[1]
                } else if comps.count >= 2 {
                    moduleName = comps[0]
                } else {
                    moduleName = "Root"
                }
                moduleFiles[moduleName, default: []].append(fileURL)
            }
        }

        // Keep top 14 modules by file count for clean architecture visualization
        let topModuleNames = moduleFiles.keys.sorted { (moduleFiles[$0]?.count ?? 0) > (moduleFiles[$1]?.count ?? 0) }.prefix(14)
        let moduleSet = Set(topModuleNames)

        var summaries: [RepoDiagnosisReport.ModuleSummary] = []
        var allHotspots: [(module: String, file: String, lines: Int, path: String)] = []

        for modName in topModuleNames {
            let files = moduleFiles[modName] ?? []
            var totalLines = 0
            var imports = Set<String>()
            var modHotspots: [(String, Int, String)] = []

            for f in files.prefix(80) {
                guard let content = try? String(contentsOf: f, encoding: .utf8) else { continue }
                let lineCount = content.components(separatedBy: "\n").count
                totalLines += lineCount
                if lineCount >= 350 {
                    modHotspots.append((f.lastPathComponent, lineCount, f.path))
                    allHotspots.append((modName, f.lastPathComponent, lineCount, f.path))
                }

                // Detect references to sibling modules
                for candidate in moduleSet where candidate != modName {
                    let shortTok = candidate.split(separator: "/").last.map(String.init) ?? candidate
                    if shortTok.count >= 3 && content.contains(shortTok) {
                        imports.insert(candidate)
                    }
                }
            }

            summaries.append(.init(
                name: modName,
                fileCount: files.count,
                totalLines: totalLines,
                imports: imports,
                hotspotFiles: modHotspots.sorted { $0.1 > $1.1 }
            ))
        }

        // Collect edges & bidirectional dependency cycles
        var edges: [(String, String)] = []
        var edgeSet = Set<String>()
        for m in summaries {
            for dep in m.imports {
                edges.append((m.name, dep))
                edgeSet.insert("\(m.name)->\(dep)")
            }
        }

        var cycles: [(String, String)] = []
        var seenCycle = Set<String>()
        for (a, b) in edges {
            if edgeSet.contains("\(b)->\(a)") {
                let key = [a, b].sorted().joined(separator: "<->")
                if !seenCycle.contains(key) {
                    seenCycle.insert(key)
                    cycles.append((a, b))
                }
            }
        }

        return RepoDiagnosisReport(
            repoName: repoName,
            repoPath: rootPath,
            gitCommit: gitCommit,
            modules: summaries,
            edges: edges,
            cycles: cycles,
            hotspots: allHotspots.sorted { $0.lines > $1.lines }
        )
    }

    static func buildArtifacts(from report: RepoDiagnosisReport) -> (doc: DocItem, board: SpatialCanvasBoard, blueprint: ProjectBlueprint) {
        // 1. Mermaid Diagram
        var mermaidLines = ["graph LR"]
        func safeID(_ name: String) -> String {
            "M_" + name.replacingOccurrences(of: "[^A-Za-z0-9]", with: "_", options: .regularExpression)
        }
        for m in report.modules {
            mermaidLines.append("  \(safeID(m.name))[\"\(m.name) (\(m.fileCount) files)\"]")
        }
        for (a, b) in report.edges.prefix(40) {
            mermaidLines.append("  \(safeID(a)) --> \(safeID(b))")
        }
        let mermaidBlock = "```mermaid\n" + mermaidLines.joined(separator: "\n") + "\n```"

        // 2. Diagnosis Markdown Note
        var md = """
        # Architecture Diagnosis: \(report.repoName)

        > [!NOTE] Scanned `\(report.repoPath)`\(report.gitCommit.map { " at commit `@\($0)`" } ?? ""). Found **\(report.modules.count) modules**, **\(report.edges.count) dependencies**, **\(report.cycles.count) cycle(s)**, and **\(report.hotspots.count) complexity hotspot(s)**.

        ## Module Dependency Diagram

        \(mermaidBlock)

        ## Modules Overview

        | Module | Files | Lines | Outgoing Deps | Hotspots (350+ lines) |
        | --- | --- | --- | --- | --- |
        """
        for m in report.modules {
            md += "\n| `\(m.name)` | \(m.fileCount) | \(m.totalLines) | \(m.imports.count) | \(m.hotspotFiles.count) |"
        }

        if !report.cycles.isEmpty {
            md += "\n\n## Dependency Cycles Detected\n"
            for (a, b) in report.cycles {
                md += "\n- **Cycle:** `\(a)` ↔ `\(b)` — consider extracting shared interfaces/protocols."
            }
        }

        if !report.hotspots.isEmpty {
            md += "\n\n## Complexity Hotspots (350+ Lines)\n"
            for h in report.hotspots.prefix(12) {
                md += "\n- `\(h.file)` (`\(h.module)`) — **\(h.lines) lines**"
            }
        }

        let doc = DocItem(
            title: "\(report.repoName) — Architecture Diagnosis",
            subtitle: "\(report.modules.count) modules • \(report.cycles.count) cycles • \(report.hotspots.count) hotspots",
            kind: .note,
            category: .other,
            notesMarkdown: md,
            tags: ["architecture", "diagnosis", report.repoName.lowercased()],
            folderName: "Architecture",
            docStatus: .active,
            sourceFilePath: report.repoPath,
            sourceGitCommit: report.gitCommit
        )

        // 3. Spatial Canvas Board with Story Walkthrough Steps
        var cards: [CanvasCard] = []
        var cardIDByModule: [String: UUID] = [:]
        let cols = 3
        for (idx, m) in report.modules.enumerated() {
            let col = idx % cols
            let row = idx / cols
            let x = Double(col - 1) * 300.0
            let y = Double(row - 1) * 185.0
            let hasIssues = !m.hotspotFiles.isEmpty || report.cycles.contains(where: { $0.0 == m.name || $0.1 == m.name })
            let summary = "\(m.fileCount) files • \(m.totalLines) LOC\nDeps: \(m.imports.count) • Hotspots: \(m.hotspotFiles.count)"
            let card = CanvasCard(
                title: m.name,
                bodyText: summary,
                linkedNodeID: KnowledgeNodeID.doc(doc.id),
                x: x,
                y: y,
                width: 250,
                height: 120,
                colorIndex: hasIssues ? 3 : (idx % 5)
            )
            cards.append(card)
            cardIDByModule[m.name] = card.id
        }

        var connections: [CanvasConnection] = []
        for (a, b) in report.edges.prefix(35) {
            if let fromID = cardIDByModule[a], let toID = cardIDByModule[b] {
                connections.append(CanvasConnection(fromCardID: fromID, toCardID: toID, label: "uses"))
            }
        }

        let storySteps: [CanvasStoryStep] = report.modules.prefix(6).compactMap { m in
            guard let cid = cardIDByModule[m.name] else { return nil }
            return CanvasStoryStep(
                cardID: cid,
                title: m.name,
                caption: "\(m.fileCount) files (\(m.totalLines) LOC). Depends on \(m.imports.count) module(s)."
            )
        }

        let board = SpatialCanvasBoard(
            title: "\(report.repoName) Architecture",
            cards: cards,
            connections: connections,
            storySteps: storySteps
        )

        // 4. Actionable Project Blueprint with Fix Tasks
        var tasks: [BlueprintTask] = []
        for (a, b) in report.cycles.prefix(5) {
            tasks.append(BlueprintTask(title: "Break circular dependency between \(a) and \(b)"))
        }
        for h in report.hotspots.prefix(5) {
            tasks.append(BlueprintTask(title: "Refactor hotspot \(h.file) (\(h.lines) lines in \(h.module))"))
        }
        if tasks.isEmpty {
            tasks.append(BlueprintTask(title: "Review module boundaries and document key APIs"))
        }

        let blueprint = ProjectBlueprint(
            title: "\(report.repoName) Architecture Health",
            goal: "Conclusion: \(report.modules.count) modules analyzed with \(report.cycles.count) dependency cycle(s) and \(report.hotspots.count) complexity hotspot(s).",
            status: report.cycles.isEmpty && report.hotspots.isEmpty ? .shipped : .building,
            linkedNodeIDs: [KnowledgeNodeID.doc(doc.id)],
            tasks: tasks,
            notesMarkdown: md,
            tags: ["architecture", "diagnosis", report.repoName.lowercased()]
        )

        return (doc, board, blueprint)
    }
}
