import Foundation

/// Detects problems across the library and produces `HealProposal`s, and applies them to docs.
enum HealEngine {
    struct Input: Sendable {
        let items: [DocItem]
        let extraTitles: [String]          // learning paths, local files: valid link targets
        let docVectors: [UUID: [Float]]
        let checkGit: Bool
    }

    static func detect(_ input: Input) -> [HealProposal] {
        var out: [HealProposal] = []
        let items = input.items
        var titleIndex: [String: DocItem] = [:]
        for item in items { titleIndex[item.title.lowercased()] = titleIndex[item.title.lowercased()] ?? item }
        let validTargets = Set(items.map { $0.title.lowercased() } + input.extraTitles.map { $0.lowercased() })
        let allTitles = items.map(\.title) + input.extraTitles

        // 1. Broken wikilinks
        for item in items where item.notesMarkdown.contains("[[") {
            var seen: Set<String> = []
            for link in MarkdownText.wikiLinks(in: item.notesMarkdown) where !seen.contains(link.raw) {
                seen.insert(link.raw)
                guard !validTargets.contains(link.target.lowercased()) else { continue }
                let best = allTitles.map { ($0, MarkdownText.titleSimilarity($0, link.target)) }.max { $0.1 < $1.1 }
                if let best, best.1 >= 0.72 {
                    let fixed = link.raw.replacingOccurrences(of: link.target, with: best.0)
                    out.append(HealProposal(
                        kind: .brokenLink, strategy: .replaceFirst, docID: item.id, docTitle: item.title,
                        summary: "[[\(link.target)]] → [[\(best.0)]]",
                        detail: "No doc is titled \"\(link.target)\". The closest match is \"\(best.0)\".",
                        before: link.raw, after: fixed, confidence: best.1, isSafe: best.1 >= 0.85))
                } else {
                    out.append(HealProposal(
                        kind: .brokenLink, strategy: .replaceFirst, docID: item.id, docTitle: item.title,
                        summary: "[[\(link.target)]] points nowhere",
                        detail: "No matching doc. Unlink it, or create a doc with this title.",
                        before: link.raw, after: link.target, confidence: 0.5, isSafe: false))
                }
            }
        }

        // 2. Unlinked mentions (titles mentioned in prose without a link)
        let candidates = items.filter { t in
            let words = t.title.split(separator: " ").count
            return t.title.count >= 5 && t.title.count <= 60 && (words >= 2 || t.title.count >= 7)
        }
        for item in items.prefix(400) where !item.notesMarkdown.isEmpty {
            let linked = Set(MarkdownText.wikiLinks(in: item.notesMarkdown).map { $0.target.lowercased() })
            let lowerProse = MarkdownText.proseOnly(item.notesMarkdown).lowercased()
            var count = 0
            for target in candidates where target.id != item.id && !linked.contains(target.title.lowercased()) {
                guard lowerProse.contains(target.title.lowercased()) else { continue }
                guard let matched = MarkdownText.firstUnlinkedMention(of: target.title, in: item.notesMarkdown) else { continue }
                out.append(HealProposal(
                    kind: .unlinkedMention, strategy: .linkMention, docID: item.id, docTitle: item.title,
                    otherDocID: target.id, otherDocTitle: target.title,
                    summary: "Link \"\(matched)\" → [[\(target.title)]]",
                    detail: "\"\(item.title)\" mentions \"\(target.title)\" without linking it.",
                    before: matched, after: target.title, confidence: target.title.count >= 8 ? 0.92 : 0.86, isSafe: true))
                count += 1
                if count >= 5 { break }
            }
        }

        // 3. Duplicates and 4. learned links (similarity between docs)
        let comparable = items.filter { $0.notesMarkdown.count + $0.code.count >= 120 }.prefix(500)
        let tf: [UUID: [String: Double]] = Dictionary(comparable.map { ($0.id, MarkdownText.termFrequency($0.title + " " + $0.notesMarkdown + " " + $0.code)) },
                                                      uniquingKeysWith: { a, _ in a })
        var linksOut: [UUID: Set<String>] = [:]
        for item in comparable {
            linksOut[item.id] = Set(MarkdownText.wikiLinks(in: item.notesMarkdown).map { $0.target.lowercased() })
        }
        let arr = Array(comparable)
        var dupeCount = 0
        var bestRelated: [UUID: (DocItem, Double)] = [:]
        for i in 0..<arr.count {
            for j in (i + 1)..<arr.count {
                let a = arr[i], b = arr[j]
                let sim: Double
                let isVector: Bool
                if let va = input.docVectors[a.id], let vb = input.docVectors[b.id], va.count == vb.count {
                    sim = KnowledgeIndexer.cosine(va, vb); isVector = true
                } else {
                    sim = MarkdownText.tokenCosine(tf[a.id] ?? [:], tf[b.id] ?? [:]); isVector = false
                }
                let dupeThreshold = isVector ? 0.95 : 0.86
                let relatedThreshold = isVector ? 0.80 : 0.45
                if sim >= dupeThreshold, dupeCount < 25 {
                    let (keep, drop) = a.updatedAt >= b.updatedAt ? (a, b) : (b, a)
                    out.append(HealProposal(
                        kind: .duplicate, strategy: .markSuperseded, docID: drop.id, docTitle: drop.title,
                        otherDocID: keep.id, otherDocTitle: keep.title,
                        summary: "\"\(drop.title)\" ≈ \"\(keep.title)\" (\(Int(sim * 100))%)",
                        detail: "These docs say almost the same thing. Merging copies unique content into \"\(keep.title)\" and marks \"\(drop.title)\" as superseded (nothing is deleted).",
                        before: "", after: "", confidence: sim, isSafe: false))
                    dupeCount += 1
                    continue
                }
                guard sim >= relatedThreshold else { continue }
                let linked = (linksOut[a.id]?.contains(b.title.lowercased()) ?? false) || (linksOut[b.id]?.contains(a.title.lowercased()) ?? false)
                guard !linked else { continue }
                if (bestRelated[a.id]?.1 ?? 0) < sim { bestRelated[a.id] = (b, sim) }
                if (bestRelated[b.id]?.1 ?? 0) < sim { bestRelated[b.id] = (a, sim) }
            }
        }
        let byID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for (docID, pair) in bestRelated.sorted(by: { $0.value.1 > $1.value.1 }).prefix(60) {
            guard let doc = byID[docID] else { continue }
            let (other, sim) = pair
            let usingVectors = input.docVectors[docID] != nil
            let conf = usingVectors ? sim : min(0.95, 0.5 + sim)
            out.append(HealProposal(
                kind: .learnedLink, strategy: .appendRelated, docID: doc.id, docTitle: doc.title,
                otherDocID: other.id, otherDocTitle: other.title,
                summary: "Relate to [[\(other.title)]]",
                detail: "\"\(doc.title)\" and \"\(other.title)\" cover overlapping topics (\(Int(sim * 100))% similar) but are not linked.",
                before: "", after: other.title, confidence: conf, isSafe: conf >= 0.88))
        }

        // 5. Code drift
        if input.checkGit {
            let fm = FileManager.default
            for item in items {
                guard let path = item.sourceFilePath, !path.isEmpty, fm.fileExists(atPath: path) else { continue }
                if let pinned = item.sourceGitCommit, !pinned.isEmpty,
                   case .stale(let p, let latest) = GitFreshnessService.evaluate(filePath: path, pinnedCommit: pinned) {
                    out.append(HealProposal(
                        kind: .drift, strategy: .pinCommit, docID: item.id, docTitle: item.title,
                        summary: "\((path as NSString).lastPathComponent) changed (\(p) → \(latest))",
                        detail: "The source file changed after this doc was written. Generate an AI update, or mark it reviewed.",
                        before: "", after: "", newCommit: latest, confidence: 0.8, isSafe: false))
                } else if item.sourceGitCommit == nil,
                          let mod = (try? fm.attributesOfItem(atPath: path))?[.modificationDate] as? Date,
                          mod > (item.lastSyncedAt ?? item.updatedAt).addingTimeInterval(60) {
                    out.append(HealProposal(
                        kind: .drift, strategy: .pinCommit, docID: item.id, docTitle: item.title,
                        summary: "\((path as NSString).lastPathComponent) modified after doc",
                        detail: "The source file was modified after the last doc update.",
                        before: "", after: "", newCommit: GitFreshnessService.currentCommitHash(forFilePath: path),
                        confidence: 0.7, isSafe: false))
                }
            }
        }

        // 6. Stale active docs
        let cutoff = Date().addingTimeInterval(-180 * 86_400)
        for item in items where item.docStatus == .active && item.updatedAt < cutoff {
            out.append(HealProposal(
                kind: .stale, strategy: .setReviewStatus, docID: item.id, docTitle: item.title,
                summary: "Not updated in \(Int(Date().timeIntervalSince(item.updatedAt) / 86_400)) days",
                detail: "Marked Active but untouched for over 6 months. Move it to In Review?",
                before: "", after: "", confidence: 0.6, isSafe: false))
        }
        return out
    }

    // MARK: Apply

    enum ApplyError: LocalizedError {
        case missingDoc, notApplicable(String)
        var errorDescription: String? {
            switch self {
            case .missingDoc: return "The target doc no longer exists."
            case .notApplicable(let why): return why
            }
        }
    }

    /// Returns the docs to save (target, and possibly the "other" doc for merges).
    static func apply(_ p: HealProposal, items: [DocItem]) throws -> [DocItem] {
        guard let docID = p.docID, var doc = items.first(where: { $0.id == docID }) else { throw ApplyError.missingDoc }
        switch p.strategy {
        case .replaceFirst:
            guard let r = doc.notesMarkdown.range(of: p.before) else {
                throw ApplyError.notApplicable("The text to fix is no longer in the doc.")
            }
            doc.notesMarkdown.replaceSubrange(r, with: p.after)
            return [doc]
        case .linkMention:
            guard let updated = MarkdownText.linkFirstMention(of: p.after, in: doc.notesMarkdown) else {
                throw ApplyError.notApplicable("The mention is gone or already linked.")
            }
            doc.notesMarkdown = updated
            return [doc]
        case .appendRelated:
            doc.notesMarkdown = MarkdownText.appendRelated(title: p.after, to: doc.notesMarkdown)
            return [doc]
        case .replaceAll:
            guard !p.after.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw ApplyError.notApplicable("No updated content yet. Generate it first.")
            }
            doc.notesMarkdown = p.after
            if let c = p.newCommit { doc.sourceGitCommit = c }
            doc.lastSyncedAt = Date()
            return [doc]
        case .pinCommit:
            if let c = p.newCommit { doc.sourceGitCommit = c }
            doc.lastSyncedAt = Date()
            return [doc]
        case .setReviewStatus:
            doc.docStatus = .review
            return [doc]
        case .markSuperseded:
            guard let otherID = p.otherDocID, var keep = items.first(where: { $0.id == otherID }) else { throw ApplyError.missingDoc }
            let keepLines = Set(keep.notesMarkdown.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) })
            let unique = doc.notesMarkdown.components(separatedBy: "\n")
                .filter { let t = $0.trimmingCharacters(in: .whitespaces); return !t.isEmpty && !keepLines.contains(t) }
            if !unique.isEmpty {
                keep.notesMarkdown += "\n\n## Merged from [[\(doc.title)]]\n" + unique.joined(separator: "\n") + "\n"
            }
            if !doc.notesMarkdown.hasPrefix("> [!WARNING] Superseded") {
                doc.notesMarkdown = "> [!WARNING] Superseded by [[\(keep.title)]]\n\n" + doc.notesMarkdown
            }
            if !doc.tags.contains("superseded") { doc.tags.append("superseded") }
            doc.docStatus = .done
            return [keep, doc]
        }
    }
}
