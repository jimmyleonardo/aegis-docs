import CryptoKit
import Foundation

// MARK: - Markdown text helpers

enum MarkdownText {
    static func sha(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined().prefix(16).description
    }

    /// Splits markdown into segments, flagging fenced code blocks so transforms can skip them.
    static func segments(_ markdown: String) -> [(text: String, isCode: Bool)] {
        var result: [(String, Bool)] = []
        var current: [String] = []
        var inCode = false
        for line in markdown.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                if inCode {
                    current.append(line)
                    result.append((current.joined(separator: "\n"), true))
                    current = []
                    inCode = false
                } else {
                    if !current.isEmpty { result.append((current.joined(separator: "\n"), false)) }
                    current = [line]
                    inCode = true
                }
            } else {
                current.append(line)
            }
        }
        if !current.isEmpty { result.append((current.joined(separator: "\n"), inCode)) }
        return result
    }

    static func join(_ segments: [(text: String, isCode: Bool)]) -> String {
        segments.map(\.text).joined(separator: "\n")
    }

    static func proseOnly(_ markdown: String) -> String {
        segments(markdown).filter { !$0.isCode }.map(\.text).joined(separator: "\n")
    }

    struct WikiLink: Hashable {
        let raw: String       // full "[[...]]"
        let target: String    // target title
    }

    static func wikiLinks(in markdown: String) -> [WikiLink] {
        guard markdown.contains("[[") else { return [] }
        let pattern = #"\[\[([^\[\]\|#]+)(#[^\[\]\|]*)?(\|[^\[\]]*)?\]\]"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let prose = proseOnly(markdown)
        let ns = prose as NSString
        return regex.matches(in: prose, range: NSRange(location: 0, length: ns.length)).compactMap { m in
            guard m.numberOfRanges > 1 else { return nil }
            let target = ns.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespaces)
            guard !target.isEmpty else { return nil }
            return WikiLink(raw: ns.substring(with: m.range), target: target)
        }
    }

    private static func mentionRegex(for title: String) -> NSRegularExpression? {
        let escaped = NSRegularExpression.escapedPattern(for: title)
        return try? NSRegularExpression(
            pattern: #"(?<!\[\[)(?<![\p{L}\p{N}_|#])"# + escaped + #"(?![\p{L}\p{N}_])(?![^\[\]]*\]\])"#,
            options: [.caseInsensitive]
        )
    }

    /// Returns the matched text of the first unlinked mention of `title` outside code, if any.
    static func firstUnlinkedMention(of title: String, in markdown: String) -> String? {
        guard let regex = mentionRegex(for: title) else { return nil }
        for seg in segments(markdown) where !seg.isCode {
            // Skip inline code spans by blanking them out (same length keeps ranges valid).
            let masked = maskInlineCode(seg.text)
            let ns = masked as NSString
            if let m = regex.firstMatch(in: masked, range: NSRange(location: 0, length: ns.length)) {
                return (seg.text as NSString).substring(with: m.range)
            }
        }
        return nil
    }

    /// Wraps the first unlinked mention of `title` as a wikilink, outside code blocks.
    static func linkFirstMention(of title: String, in markdown: String) -> String? {
        guard let regex = mentionRegex(for: title) else { return nil }
        var segs = segments(markdown)
        for i in segs.indices where !segs[i].isCode {
            let text = segs[i].text
            let masked = maskInlineCode(text) as NSString
            guard let m = regex.firstMatch(in: masked as String, range: NSRange(location: 0, length: masked.length)) else { continue }
            let matched = (text as NSString).substring(with: m.range)
            let replacement = matched == title ? "[[\(title)]]" : "[[\(title)|\(matched)]]"
            segs[i].text = (text as NSString).replacingCharacters(in: m.range, with: replacement)
            return join(segs)
        }
        return nil
    }

    private static func maskInlineCode(_ text: String) -> String {
        guard text.contains("`") else { return text }
        var out = ""
        var inCode = false
        for ch in text {
            if ch == "`" { inCode.toggle(); out.append(ch); continue }
            out.append(inCode ? " " : ch)
        }
        return out
    }

    static func appendRelated(title: String, to markdown: String) -> String {
        let line = "- [[\(title)]]"
        if markdown.contains(line) { return markdown }
        var lines = markdown.components(separatedBy: "\n")
        if let idx = lines.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces).lowercased() == "## related" }) {
            var insertAt = idx + 1
            while insertAt < lines.count, lines[insertAt].hasPrefix("- ") { insertAt += 1 }
            lines.insert(line, at: insertAt)
            return lines.joined(separator: "\n")
        }
        let trimmed = markdown.trimmingCharacters(in: .whitespacesAndNewlines)
        return (trimmed.isEmpty ? "" : trimmed + "\n\n") + "## Related\n" + line + "\n"
    }

    /// Normalized similarity of two short strings (titles), 0...1.
    static func titleSimilarity(_ a: String, _ b: String) -> Double {
        let x = Array(a.lowercased()), y = Array(b.lowercased())
        if x.isEmpty || y.isEmpty { return 0 }
        if x == y { return 1 }
        var prev = Array(0...y.count)
        var cur = [Int](repeating: 0, count: y.count + 1)
        for i in 1...x.count {
            cur[0] = i
            for j in 1...y.count {
                cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (x[i - 1] == y[j - 1] ? 0 : 1))
            }
            swap(&prev, &cur)
        }
        return 1 - Double(prev[y.count]) / Double(max(x.count, y.count))
    }

    static func tokens(_ text: String) -> [String] {
        text.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count >= 3 && !stopWords.contains($0) }
    }

    static let stopWords: Set<String> = [
        "the", "and", "for", "with", "that", "this", "from", "are", "was", "were", "have", "has", "you", "your", "can", "will", "not", "but",
        "yang", "dan", "dari", "untuk", "dengan", "pada", "ini", "itu", "atau", "adalah", "tidak", "bisa", "akan", "juga", "dalam", "kita"
    ]

    static func tokenCosine(_ a: [String: Double], _ b: [String: Double]) -> Double {
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        var dot = 0.0
        let (small, large) = a.count < b.count ? (a, b) : (b, a)
        for (k, v) in small { if let w = large[k] { dot += v * w } }
        guard dot > 0 else { return 0 }
        let na = sqrt(a.values.reduce(0) { $0 + $1 * $1 })
        let nb = sqrt(b.values.reduce(0) { $0 + $1 * $1 })
        return dot / (na * nb)
    }

    static func termFrequency(_ text: String) -> [String: Double] {
        var f: [String: Double] = [:]
        for t in tokens(text) { f[t, default: 0] += 1 }
        return f
    }

    /// Small line diff for previews: lines removed (-) and added (+).
    static func lineDiff(old: String, new: String, maxLines: Int = 40) -> [(sign: Character, text: String)] {
        let a = old.components(separatedBy: "\n"), b = new.components(separatedBy: "\n")
        let n = a.count, m = b.count
        guard n * m <= 250_000 else {
            return Array((a.map { ("-", $0) } + b.map { ("+", $0) }).prefix(maxLines)).map { (Character($0.0), $0.1) }
        }
        var lcs = [[Int]](repeating: [Int](repeating: 0, count: m + 1), count: n + 1)
        if n > 0 && m > 0 {
            for i in stride(from: n - 1, through: 0, by: -1) {
                for j in stride(from: m - 1, through: 0, by: -1) {
                    lcs[i][j] = a[i] == b[j] ? lcs[i + 1][j + 1] + 1 : max(lcs[i + 1][j], lcs[i][j + 1])
                }
            }
        }
        var out: [(Character, String)] = []
        var i = 0, j = 0
        while i < n || j < m {
            if i < n, j < m, a[i] == b[j] { i += 1; j += 1 }
            else if j < m, i == n || lcs[i][j + 1] >= lcs[i + 1][j] { out.append(("+", b[j])); j += 1 }
            else if i < n { out.append(("-", a[i])); i += 1 }
            if out.count >= maxLines { break }
        }
        return out
    }
}

// MARK: - Markdown Vault (Obsidian-compatible mirror)

/// Mirrors every DocItem as a `.md` file with YAML frontmatter, and imports edits / new files back.
enum MarkdownVault {
    static let workItemsFolder = "Work Items"
    static let codeStart = "<!-- aegis:code:start -->"
    static let codeEnd = "<!-- aegis:code:end -->"

    struct ParsedFile {
        var meta: [String: String]
        var tags: [String]
        var body: String
        var code: String?
        var language: String?
    }

    static func fileName(for item: DocItem) -> String {
        let bad = CharacterSet(charactersIn: "/\\:*?\"<>|#^[]\n\r\t")
        var name = item.title.components(separatedBy: bad).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { name = "Untitled" }
        if name.count > 90 { name = String(name.prefix(90)) }
        return name
    }

    static func folder(for item: DocItem) -> String {
        if let f = item.folderName?.trimmingCharacters(in: .whitespacesAndNewlines), !f.isEmpty {
            // Sub-folders become real nested directories; each component is made filesystem-safe.
            let bad = CharacterSet(charactersIn: "\\:*?\"<>|\n\r\t")
            let parts = FolderPath.components(f).map { $0.components(separatedBy: bad).joined(separator: "-") }
                .filter { $0 != "." && $0 != ".." && !$0.isEmpty }
            if !parts.isEmpty { return parts.joined(separator: "/") }
        }
        return item.category.rawValue.replacingOccurrences(of: "/", with: "-")
    }

    private static func yamlQuote(_ s: String) -> String {
        "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: " ") + "\""
    }

    static func render(_ item: DocItem) -> String {
        let iso = ISO8601DateFormatter()
        var fm: [String] = ["---"]
        fm.append("aegis_id: \(item.id.uuidString)")
        fm.append("title: \(yamlQuote(item.title))")
        if !item.subtitle.isEmpty { fm.append("subtitle: \(yamlQuote(item.subtitle))") }
        fm.append("kind: \(item.kind.rawValue)")
        fm.append("category: \(yamlQuote(item.category.rawValue))")
        fm.append("tags: [" + item.tags.map(yamlQuote).joined(separator: ", ") + "]")
        if let s = item.docStatus { fm.append("status: \(yamlQuote(s.rawValue))") }
        if let u = item.urlString, !u.isEmpty { fm.append("url: \(yamlQuote(u))") }
        if let p = item.sourceFilePath { fm.append("source: \(yamlQuote(p))") }
        if let c = item.sourceGitCommit { fm.append("commit: \(c)") }
        fm.append("created: \(iso.string(from: item.createdAt))")
        fm.append("updated: \(iso.string(from: item.updatedAt))")
        fm.append("---")
        var body = fm.joined(separator: "\n") + "\n\n" + item.notesMarkdown
        if !item.code.isEmpty {
            body += "\n\n\(codeStart)\n```\(item.language)\n\(item.code)\n```\n\(codeEnd)\n"
        } else if !body.hasSuffix("\n") {
            body += "\n"
        }
        return body
    }

    static func parse(_ text: String) -> ParsedFile {
        var meta: [String: String] = [:]
        var tags: [String] = []
        var body = text
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        if normalized.hasPrefix("---\n") {
            let rest = normalized.dropFirst(4)
            if let end = rest.range(of: "\n---") {
                let header = rest[rest.startIndex..<end.lowerBound]
                var after = rest[end.upperBound...]
                if after.hasPrefix("\n") { after = after.dropFirst() }
                body = String(after)
                for line in header.split(separator: "\n") {
                    guard let colon = line.firstIndex(of: ":") else { continue }
                    let key = line[line.startIndex..<colon].trimmingCharacters(in: .whitespaces).lowercased()
                    let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                    if key == "tags" {
                        tags = parseList(value)
                    } else {
                        meta[key] = unquote(value)
                    }
                }
            }
        }
        if body.hasPrefix("\n") { body.removeFirst() }

        var code: String?
        var language: String?
        if let s = body.range(of: codeStart), let e = body.range(of: codeEnd, range: s.upperBound..<body.endIndex) {
            let block = body[s.upperBound..<e.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
            var lines = block.components(separatedBy: "\n")
            if let first = lines.first, first.hasPrefix("```") {
                language = String(first.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                lines.removeFirst()
                if lines.last?.hasPrefix("```") == true { lines.removeLast() }
            }
            code = lines.joined(separator: "\n")
            body = String(body[body.startIndex..<s.lowerBound]) + String(body[e.upperBound...])
        }
        body = body.trimmingCharacters(in: .whitespacesAndNewlines)
        return ParsedFile(meta: meta, tags: tags, body: body, code: code, language: language)
    }

    private static func unquote(_ v: String) -> String {
        var s = v
        if s.count >= 2, (s.hasPrefix("\"") && s.hasSuffix("\"")) || (s.hasPrefix("'") && s.hasSuffix("'")) {
            s = String(s.dropFirst().dropLast())
            s = s.replacingOccurrences(of: "\\\"", with: "\"").replacingOccurrences(of: "\\\\", with: "\\")
        }
        return s
    }

    private static func parseList(_ v: String) -> [String] {
        var s = v.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("[") && s.hasSuffix("]") { s = String(s.dropFirst().dropLast()) }
        return s.split(separator: ",").map { unquote($0.trimmingCharacters(in: .whitespaces)) }
            .map { $0.hasPrefix("#") ? String($0.dropFirst()) : $0 }
            .filter { !$0.isEmpty }
    }

    // MARK: Export

    /// Writes changed docs to the vault and returns the number of files written.
    ///
    /// - knownIDs: ids that were present in the vault at the last scan. If such a doc's file is now missing,
    ///   someone else deleted it, so it is NOT re-created (the next import deletes it locally).
    /// - Docs deleted locally have their files removed, unless that would remove a suspicious share of the vault
    ///   (e.g. an empty library after a failed load), in which case no file is deleted.
    @discardableResult
    static func export(items: [DocItem], to root: URL, knownIDs: Set<UUID> = [], mapURL customMapURL: URL? = nil) -> Int {
        let fm = FileManager.default
        try? fm.createDirectory(at: root, withIntermediateDirectories: true)
        // The path map is per machine. Shared vaults must pass a local `mapURL`, otherwise one machine could
        // mistake a teammate's new doc for one it deleted.
        let mapURL = customMapURL ?? root.appendingPathComponent(".aegis/paths.json")
        try? fm.createDirectory(at: mapURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        var pathMap = (try? JSONDecoder().decode([String: String].self, from: Data(contentsOf: mapURL))) ?? [:]

        var used: Set<String> = []
        var written = 0
        for item in items {
            let folder = folder(for: item)
            var rel = "\(folder)/\(fileName(for: item)).md"
            if used.contains(rel.lowercased()) {
                rel = "\(folder)/\(fileName(for: item)) \(item.id.uuidString.prefix(6)).md"
            }
            used.insert(rel.lowercased())
            let key = item.id.uuidString
            let url = root.appendingPathComponent(rel)
            let oldURL = pathMap[key].map { root.appendingPathComponent($0) }
            let oldExists = oldURL.map { fm.fileExists(atPath: $0.path) } ?? false
            // Present at the last scan but gone now: deleted elsewhere (shared vault). Do not resurrect it.
            if knownIDs.contains(item.id) && !oldExists && !fm.fileExists(atPath: url.path) { continue }
            if let oldURL, oldExists, oldURL.standardizedFileURL != url.standardizedFileURL { try? fm.removeItem(at: oldURL) }
            pathMap[key] = rel
            let content = render(item)
            // Ignore differences in timestamps only: machines keep their own clocks, and rewriting for that
            // would make shared vaults ping-pong forever.
            if let existing = try? String(contentsOf: url, encoding: .utf8), signature(existing) == signature(content) { continue }
            try? fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            if (try? content.write(to: url, atomically: true, encoding: .utf8)) != nil { written += 1 }
        }

        // Propagate local deletions, with a safety brake.
        let liveIDs = Set(items.map(\.id.uuidString))
        let orphaned = pathMap.keys.filter { !liveIDs.contains($0) }
        let isSuspicious = items.isEmpty || (pathMap.count >= 10 && Double(orphaned.count) / Double(pathMap.count) > 0.5)
        if !isSuspicious {
            for key in orphaned {
                if let rel = pathMap[key] {
                    let url = root.appendingPathComponent(rel)
                    // Only delete a file that still belongs to that doc.
                    if let text = try? String(contentsOf: url, encoding: .utf8), parse(text).meta["aegis_id"] == key {
                        try? fm.removeItem(at: url)
                    }
                }
                pathMap.removeValue(forKey: key)
            }
        }
        if let data = try? JSONEncoder().encode(pathMap) { try? data.write(to: mapURL, options: .atomic) }
        ensureGitIgnore(root)
        return written
    }

    /// File content without the volatile `created:` / `updated:` frontmatter lines.
    static func signature(_ text: String) -> String {
        text.components(separatedBy: "\n")
            .filter { !$0.hasPrefix("updated: ") && !$0.hasPrefix("created: ") }
            .joined(separator: "\n")
    }

    /// Keeps per-machine state out of git.
    static func ensureGitIgnore(_ root: URL) {
        let url = root.appendingPathComponent(".gitignore")
        let wanted = [".aegis/", ".DS_Store"]
        let current = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        let missing = wanted.filter { !current.components(separatedBy: "\n").contains($0) }
        guard !missing.isEmpty else { return }
        let text = (current.isEmpty || current.hasSuffix("\n") ? current : current + "\n") + missing.joined(separator: "\n") + "\n"
        try? text.write(to: url, atomically: true, encoding: .utf8)
    }

    // MARK: Import

    struct Conflict {
        let id: UUID
        let file: URL
        let title: String
        let body: String
    }

    struct ImportResult {
        var updated: [DocItem] = []
        /// New docs. `removeFile` is true for plain Markdown files without an id: the caller saves the doc,
        /// removes the file, and the next export writes it back with an id. Files that already carry an id
        /// (created by a collaborator) stay where they are.
        var created: [(item: DocItem, file: URL, removeFile: Bool)] = []
        /// Docs that were in the vault at the last scan but whose file is gone (deleted by a collaborator).
        var deletedIDs: [UUID] = []
        /// Every doc id currently present in the vault.
        var presentIDs: Set<UUID> = []
        /// Duplicate files for the same doc (iCloud "Name 2.md", Dropbox "conflicted copy").
        var conflicts: [Conflict] = []
        /// iCloud placeholders (".Name.md.icloud") not downloaded yet. While any exist, missing files
        /// must not be treated as deletions.
        var pendingDownloads: [URL] = []
    }

    private static func relativeFolder(of url: URL, root: URL) -> String? {
        let parentPath = url.deletingLastPathComponent().standardizedFileURL.path
        let rootPath = root.standardizedFileURL.path
        guard parentPath != rootPath, parentPath.hasPrefix(rootPath) else { return nil }
        return String(parentPath.dropFirst(rootPath.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    private static func item(from parsed: ParsedFile, id: UUID, fallbackTitle: String, folder: String?) -> DocItem {
        let iso = ISO8601DateFormatter()
        let kind = parsed.meta["kind"].flatMap(DocItemKind.init(rawValue:)) ?? .note
        let category = parsed.meta["category"].flatMap(DocCategory.init(rawValue:)) ?? .other
        var item = DocItem(id: id, title: parsed.meta["title"] ?? fallbackTitle, subtitle: parsed.meta["subtitle"] ?? "",
                           kind: kind, category: category, urlString: parsed.meta["url"], code: parsed.code ?? "",
                           language: parsed.language, notesMarkdown: parsed.body, tags: parsed.tags, folderName: folder,
                           docStatus: parsed.meta["status"].flatMap(DocPageStatus.init(rawValue:)),
                           sourceFilePath: parsed.meta["source"], sourceGitCommit: parsed.meta["commit"])
        if let c = parsed.meta["created"].flatMap(iso.date(from:)) { item.createdAt = c }
        if let u = parsed.meta["updated"].flatMap(iso.date(from:)) { item.updatedAt = u }
        return item
    }

    /// Scans the vault for edited, new, deleted and conflicting `.md` files.
    static func scanForChanges(items: [DocItem], root: URL, knownIDs: Set<UUID> = []) -> ImportResult {
        let fm = FileManager.default
        var result = ImportResult()
        // Hidden files are not skipped by the enumerator so iCloud placeholders can be seen; hidden folders
        // (.git, .aegis, .obsidian) and other hidden files are skipped below.
        guard let enumerator = fm.enumerator(at: root, includingPropertiesForKeys: [.contentModificationDateKey, .isDirectoryKey],
                                             options: [.skipsPackageDescendants]) else { return result }
        let byID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

        // Group files by doc id first so duplicates (sync conflicts) can be detected.
        var filesByID: [UUID: [(url: URL, text: String, parsed: ParsedFile, date: Date)]] = [:]
        for case let url as URL in enumerator {
            let name = url.lastPathComponent
            if name.hasPrefix(".") {
                if name.lowercased().hasSuffix(".md.icloud") { result.pendingDownloads.append(url); continue }
                if (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true { enumerator.skipDescendants() }
                continue
            }
            // Work items are mirrored by WorkItemLogic and must never come back as docs.
            if url.lastPathComponent == workItemsFolder { enumerator.skipDescendants(); continue }
            guard url.pathExtension.lowercased() == "md",
                  let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
            let parsed = parse(text)
            if parsed.meta["aegis_work_item"] != nil { continue }
            let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            if let idStr = parsed.meta["aegis_id"], let id = UUID(uuidString: idStr) {
                filesByID[id, default: []].append((url, text, parsed, date))
            } else {
                // A brand-new plain Markdown file (e.g. from Obsidian).
                let item = DocItem(title: parsed.meta["title"] ?? url.deletingPathExtension().lastPathComponent,
                                   kind: .note, category: .other, notesMarkdown: parsed.body, tags: parsed.tags,
                                   folderName: relativeFolder(of: url, root: root),
                                   docStatus: parsed.meta["status"].flatMap(DocPageStatus.init(rawValue:)))
                result.created.append((item, url, true))
            }
        }

        for (id, files) in filesByID {
            result.presentIDs.insert(id)
            var candidates = files
            if candidates.count > 1, let current = byID[id] {
                // Keep the file at the canonical path (or the newest); the others become conflicts to review.
                let canonical = "\(folder(for: current))/\(fileName(for: current)).md".lowercased()
                candidates.sort { a, b in
                    let ac = a.url.path.lowercased().hasSuffix(canonical), bc = b.url.path.lowercased().hasSuffix(canonical)
                    return ac != bc ? ac : a.date > b.date
                }
                for extra in candidates.dropFirst() where extra.parsed.body != candidates[0].parsed.body {
                    result.conflicts.append(Conflict(id: id, file: extra.url, title: extra.parsed.meta["title"] ?? current.title, body: extra.parsed.body))
                }
                for extra in candidates.dropFirst() where extra.parsed.body == candidates[0].parsed.body {
                    try? fm.removeItem(at: extra.url) // identical duplicate: just tidy up
                }
            }
            let file = candidates[0]
            let folderOnDisk = relativeFolder(of: file.url, root: root)

            guard var item = byID[id] else {
                // Created by a collaborator: adopt it with the same id.
                result.created.append((item(from: file.parsed, id: id, fallbackTitle: file.url.deletingPathExtension().lastPathComponent,
                                            folder: folderOnDisk), file.url, false))
                continue
            }
            // Only import when the file's content differs from what AegisDocs would write…
            guard signature(file.text) != signature(render(item)) else { continue }
            // …and was modified after the doc (a stale file must never overwrite newer in-app/MCP edits).
            guard file.date > item.updatedAt else { continue }
            var changed = false
            if file.parsed.body != item.notesMarkdown.trimmingCharacters(in: .whitespacesAndNewlines) {
                item.notesMarkdown = file.parsed.body; changed = true
            }
            if let t = file.parsed.meta["title"], !t.isEmpty, t != item.title { item.title = t; changed = true }
            if file.parsed.tags != item.tags { item.tags = file.parsed.tags; changed = true }
            if let st = file.parsed.meta["status"].flatMap(DocPageStatus.init(rawValue:)), st != item.docStatus {
                item.docStatus = st; changed = true
            }
            if let code = file.parsed.code, code != item.code { item.code = code; changed = true }
            // A file moved to another folder (by a collaborator or in Finder) moves the doc.
            if (folderOnDisk ?? "").lowercased() != folder(for: item).lowercased() {
                item.folderName = folderOnDisk; changed = true
            }
            if changed { result.updated.append(item) }
        }

        // Known before, gone now: deleted by someone else (unless files are still downloading).
        result.deletedIDs = result.pendingDownloads.isEmpty
            ? knownIDs.filter { !result.presentIDs.contains($0) && byID[$0] != nil }
            : []
        return result
    }
}
