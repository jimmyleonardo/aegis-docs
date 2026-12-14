import Foundation

// MARK: - Unlinked Mention

struct UnlinkedMention: Identifiable, Hashable {
    var id: String { "\(sourceDocID.uuidString)->\(targetNodeID)" }
    let sourceDocID: UUID
    let targetNodeID: String
    let targetTitle: String
    let targetKind: KnowledgeNodeKind
    let contextSnippet: String
}

// MARK: - Library Health Radar Report

struct LibraryHealthReport {
    let totalDocs: Int
    let connectedDocs: Int
    let orphanNodes: [KnowledgeNode]
    let supersededPairs: [(outdated: KnowledgeNode, replacement: KnowledgeNode)]
    let gitStaleDocs: [(doc: DocItem, pinned: String, latest: String)]
    let unlinkedMentions: [UnlinkedMention]

    var healthScore: Int {
        guard totalDocs > 0 else { return 100 }
        let connectedRatio = Double(connectedDocs) / Double(totalDocs)
        var score = Int((connectedRatio * 70.0).rounded()) + 30
        score -= min(20, supersededPairs.count * 5)
        score -= min(20, gitStaleDocs.count * 6)
        score -= min(10, unlinkedMentions.count * 2)
        return max(10, min(100, score))
    }
}

// MARK: - Active Recall Flashcard

struct ReviewFlashcard: Identifiable, Codable, Hashable {
    var id: String
    let docID: UUID
    let docTitle: String
    let question: String
    let answer: String
    let tags: [String]
}

struct FlashcardReviewState: Codable, Hashable {
    var cardID: String
    var intervalDays: Int
    var nextReviewAt: Date
    var reviewCount: Int
}

// MARK: - Living Library Engine

enum LivingLibraryEngine {

    // MARK: 1. Unlinked Mentions Detection (Obsidian-style)

    static func findUnlinkedMentions(for doc: DocItem, in snapshot: GraphSnapshot) -> [UnlinkedMention] {
        let text = doc.notesMarkdown
        guard !text.isEmpty else { return [] }
        let selfNodeID = KnowledgeNodeID.doc(doc.id)
        let existingWikiLower = Set(KnowledgeGraphEngine.extractWikiLinks(from: text).map { $0.lowercased() })
        let lowerText = text.lowercased()

        var results: [UnlinkedMention] = []
        for node in snapshot.nodes {
            guard node.id != selfNodeID else { continue }
            let title = node.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard title.count >= 4 else { continue }
            let lowerTitle = title.lowercased()
            guard !existingWikiLower.contains(lowerTitle) else { continue }

            if let range = lowerText.range(of: lowerTitle) {
                // Ensure we're not already inside [[...]]
                let prefixStart = lowerText.index(range.lowerBound, offsetBy: -2, limitedBy: lowerText.startIndex) ?? lowerText.startIndex
                if String(lowerText[prefixStart..<range.lowerBound]).contains("[[") { continue }

                let snipStart = text.index(range.lowerBound, offsetBy: -28, limitedBy: text.startIndex) ?? text.startIndex
                let snipEnd = text.index(range.upperBound, offsetBy: 42, limitedBy: text.endIndex) ?? text.endIndex
                let snippet = String(text[snipStart..<snipEnd]).replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
                results.append(UnlinkedMention(
                    sourceDocID: doc.id,
                    targetNodeID: node.id,
                    targetTitle: title,
                    targetKind: node.kind,
                    contextSnippet: "…\(snippet)…"
                ))
            }
        }
        return results
    }

    /// Replaces the first unlinked occurrence of `targetTitle` in `markdown` with `[[targetTitle]]`.
    static func convertFirstMentionToWikiLink(title targetTitle: String, in markdown: String) -> String {
        guard let range = markdown.range(of: targetTitle, options: .caseInsensitive) else {
            return markdown + "\n\nRelated: [[\(targetTitle)]]"
        }
        return markdown.replacingCharacters(in: range, with: "[[\(targetTitle)]]")
    }

    // MARK: 2. Library Health Radar

    static func evaluateHealth(
        items: [DocItem],
        snapshot: GraphSnapshot,
        checkGit: Bool = true
    ) -> LibraryHealthReport {
        let orphans = snapshot.orphanNodes(includeImplicit: false)
        let orphanSet = Set(orphans.map(\.id))
        let connectedCount = max(0, snapshot.nodes.count - orphanSet.count)

        let supersededMap = snapshot.supersededByMap()
        var supersededPairs: [(KnowledgeNode, KnowledgeNode)] = []
        for (oldID, newID) in supersededMap {
            if let oldNode = snapshot.nodesByID[oldID], let newNode = snapshot.nodesByID[newID] {
                supersededPairs.append((oldNode, newNode))
            }
        }

        var gitStale: [(DocItem, String, String)] = []
        if checkGit {
            for doc in items where doc.sourceFilePath != nil && doc.sourceGitCommit != nil {
                if case .stale(let pinned, let latest) = GitFreshnessService.evaluate(filePath: doc.sourceFilePath, pinnedCommit: doc.sourceGitCommit) {
                    gitStale.append((doc, pinned, latest))
                }
            }
        }

        var allMentions: [UnlinkedMention] = []
        for doc in items.prefix(60) {
            allMentions.append(contentsOf: findUnlinkedMentions(for: doc, in: snapshot))
        }

        return LibraryHealthReport(
            totalDocs: snapshot.nodes.count,
            connectedDocs: connectedCount,
            orphanNodes: orphans,
            supersededPairs: supersededPairs,
            gitStaleDocs: gitStale,
            unlinkedMentions: Array(allMentions.prefix(40))
        )
    }

    // MARK: 3. Cross-Doc Cluster Synthesis ("Docs Learning From Each Other")

    static func synthesizeDocs(
        clusterTitle: String,
        docs: [DocItem]
    ) -> DocItem {
        let allTags = Array(Set(docs.flatMap(\.tags).map { $0.lowercased() })).sorted()
        var keyCallouts: [String] = []
        var keyHeadings: [(doc: String, heading: String)] = []
        var mermaidEdges: [String] = ["graph LR"]

        let synthID = "SYNTH"
        mermaidEdges.append("  \(synthID)[\"Synthesis: \(clusterTitle)\"]")

        for (idx, doc) in docs.enumerated() {
            let nodeKey = "D\(idx)"
            let safeTitle = doc.title.replacingOccurrences(of: "\"", with: "'")
            mermaidEdges.append("  \(nodeKey)[\"\(safeTitle)\"] --> \(synthID)")

            let lines = doc.notesMarkdown.components(separatedBy: "\n")
            for line in lines {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("## ") {
                    let h = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                    if !h.isEmpty { keyHeadings.append((doc.title, h)) }
                } else if trimmed.hasPrefix("> [!NOTE]") || trimmed.hasPrefix("> [!TIP]") || trimmed.hasPrefix("> [!WARNING]") || trimmed.hasPrefix("> [!CAUTION]") {
                    keyCallouts.append("- **From [[\(doc.title)]]:** \(trimmed.replacingOccurrences(of: "> ", with: ""))")
                }
            }
        }

        var md = """
        # Synthesis: \(clusterTitle)

        > [!NOTE] Living Library Synthesis generated from **\(docs.count) interconnected docs**. This note acts as the unified **Source of Truth** for `\(clusterTitle)`.

        ## Knowledge Map

        ```mermaid
        \(mermaidEdges.joined(separator: "\n"))
        ```

        ## Source Documents (\(docs.count))
        \(docs.map { "- [[\($0.title)]] — \($0.subtitle.isEmpty ? $0.kind.displayName : $0.subtitle)" }.joined(separator: "\n"))
        """

        if !keyHeadings.isEmpty {
            md += "\n\n## Core Concepts Across Docs\n"
            for item in keyHeadings.prefix(18) {
                md += "\n- **\(item.heading)** *(in [[\(item.doc)]])*"
            }
        }

        if !keyCallouts.isEmpty {
            md += "\n\n## Highlighted Decisions & Warnings\n"
            md += "\n" + keyCallouts.prefix(12).joined(separator: "\n")
        }

        if !allTags.isEmpty {
            md += "\n\n## Shared Taxonomy\n" + allTags.map { "#\($0)" }.joined(separator: " ")
        }

        return DocItem(
            title: "Synthesis: \(clusterTitle)",
            subtitle: "Source of Truth synthesized from \(docs.count) docs",
            kind: .note,
            category: docs.first?.category ?? .other,
            notesMarkdown: md,
            tags: Array(Set(["synthesis", "source-of-truth"] + allTags.prefix(6))).sorted(),
            folderName: clusterTitle,
            docStatus: .active
        )
    }

    // MARK: 4. Active Recall Flashcard Extractor

    static func extractFlashcards(from items: [DocItem]) -> [ReviewFlashcard] {
        var cards: [ReviewFlashcard] = []

        for doc in items {
            let lines = doc.notesMarkdown.components(separatedBy: "\n")
            let isLearnTagged = doc.tags.contains(where: { $0.lowercased() == "learn" || $0.lowercased() == "flashcard" || $0.lowercased() == "review" })

            // Pattern A: Explicit Q: / A: blocks in any doc
            var i = 0
            while i < lines.count {
                let trimmed = lines[i].trimmingCharacters(in: .whitespaces)
                if trimmed.lowercased().hasPrefix("q:") {
                    let q = String(trimmed.dropFirst(2)).trimmingCharacters(in: .whitespaces)
                    var aLines: [String] = []
                    var j = i + 1
                    while j < lines.count {
                        let next = lines[j].trimmingCharacters(in: .whitespaces)
                        if next.lowercased().hasPrefix("a:") {
                            aLines.append(String(next.dropFirst(2)).trimmingCharacters(in: .whitespaces))
                            j += 1
                            while j < lines.count {
                                let cont = lines[j].trimmingCharacters(in: .whitespaces)
                                if cont.isEmpty || cont.lowercased().hasPrefix("q:") || cont.hasPrefix("#") { break }
                                aLines.append(cont)
                                j += 1
                            }
                            break
                        } else if next.isEmpty {
                            j += 1
                        } else {
                            break
                        }
                    }
                    let answer = aLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                    if !q.isEmpty && !answer.isEmpty {
                        cards.append(ReviewFlashcard(
                            id: "\(doc.id.uuidString)-qa-\(i)",
                            docID: doc.id,
                            docTitle: doc.title,
                            question: q,
                            answer: answer,
                            tags: doc.tags
                        ))
                    }
                    i = max(i + 1, j)
                    continue
                }
                i += 1
            }

            // Pattern B: ## Heading -> Body for #learn-tagged docs (if no explicit Q/A found)
            if isLearnTagged {
                var currentH: String?
                var bodyBuf: [String] = []
                func flushHeading(_ lineIdx: Int) {
                    if let h = currentH {
                        let ans = bodyBuf.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                        if !ans.isEmpty {
                            cards.append(ReviewFlashcard(
                                id: "\(doc.id.uuidString)-h-\(lineIdx)",
                                docID: doc.id,
                                docTitle: doc.title,
                                question: "Explain: \(h) (in \(doc.title))",
                                answer: String(ans.prefix(380)),
                                tags: doc.tags
                            ))
                        }
                    }
                    currentH = nil
                    bodyBuf = []
                }
                for (idx, line) in lines.enumerated() {
                    let trimmed = line.trimmingCharacters(in: .whitespaces)
                    if trimmed.hasPrefix("## ") {
                        flushHeading(idx)
                        currentH = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                    } else if currentH != nil && !trimmed.hasPrefix("```") {
                        bodyBuf.append(trimmed)
                    }
                }
                flushHeading(lines.count)
            }
        }

        return cards
    }
}
