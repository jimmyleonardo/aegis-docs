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

    /// Writes changed docs to the vault. Returns number of files written. Keeps a path map for renames.
    @discardableResult
    static func export(items: [DocItem], to root: URL) -> Int {
        let fm = FileManager.default
        try? fm.createDirectory(at: root, withIntermediateDirectories: true)
        let mapURL = root.appendingPathComponent(".aegis/paths.json")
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
            if let old = pathMap[key], old != rel {
                let oldURL = root.appendingPathComponent(old)
                if fm.fileExists(atPath: oldURL.path) { try? fm.removeItem(at: oldURL) }
            }
            pathMap[key] = rel
            let url = root.appendingPathComponent(rel)
            let content = render(item)
            if let existing = try? String(contentsOf: url, encoding: .utf8), existing == content { continue }
            try? fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            if (try? content.write(to: url, atomically: true, encoding: .utf8)) != nil { written += 1 }
        }
        if let data = try? JSONEncoder().encode(pathMap) { try? data.write(to: mapURL, options: .atomic) }
        return written
    }

    // MARK: Import

    struct ImportResult {
        var updated: [DocItem] = []
        var created: [(item: DocItem, file: URL)] = []
    }

    /// Scans the vault for edited or new `.md` files.
    static func scanForChanges(items: [DocItem], root: URL) -> ImportResult {
        let fm = FileManager.default
        var result = ImportResult()
        guard let enumerator = fm.enumerator(at: root, includingPropertiesForKeys: [.contentModificationDateKey],
                                             options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return result }
        let byID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

        for case let url as URL in enumerator {
            // Work items are mirrored by WorkItemLogic and must never come back as docs.
            if url.lastPathComponent == workItemsFolder { enumerator.skipDescendants(); continue }
            guard url.pathExtension.lowercased() == "md",
                  let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
            let parsed = parse(text)
            if parsed.meta["aegis_work_item"] != nil { continue }
            if let idStr = parsed.meta["aegis_id"], let id = UUID(uuidString: idStr) {
                guard var item = byID[id] else { continue }
                // Only import when the file differs from what AegisDocs would write…
                guard text != render(item) else { continue }
                // …and was modified after the doc (a stale file must never overwrite newer in-app/MCP edits).
                let fileDate = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
                guard fileDate > item.updatedAt else { continue }
                var changed = false
                if parsed.body != item.notesMarkdown.trimmingCharacters(in: .whitespacesAndNewlines) {
                    item.notesMarkdown = parsed.body; changed = true
                }
                if let t = parsed.meta["title"], !t.isEmpty, t != item.title { item.title = t; changed = true }
                if parsed.tags != item.tags { item.tags = parsed.tags; changed = true }
                if let s = parsed.meta["status"], let st = DocPageStatus(rawValue: s), st != item.docStatus {
                    item.docStatus = st; changed = true
                }
                if let code = parsed.code, code != item.code { item.code = code; changed = true }
                if changed { result.updated.append(item) }
            } else {
                // A brand-new file created in the vault (e.g. from Obsidian).
                let title = parsed.meta["title"] ?? url.deletingPathExtension().lastPathComponent
                let parentPath = url.deletingLastPathComponent().standardizedFileURL.path
                let rootPath = root.standardizedFileURL.path
                let folderName = parentPath == rootPath ? nil
                    : String(parentPath.dropFirst(rootPath.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                var item = DocItem(title: title, kind: .note, category: .other, notesMarkdown: parsed.body,
                                   tags: parsed.tags, folderName: folderName)
                if let s = parsed.meta["status"] { item.docStatus = DocPageStatus(rawValue: s) }
                // The caller saves the item first, then removes this file so export rewrites it with an aegis_id.
                result.created.append((item, url))
            }
        }
        return result
    }
}
