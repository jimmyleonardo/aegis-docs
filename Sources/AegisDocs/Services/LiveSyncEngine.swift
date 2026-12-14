import AppKit
import CryptoKit
import Foundation
import UniformTypeIdentifiers

struct LiveSyncItemResult: Identifiable, Hashable {
    var id: UUID { docID }
    let docID: UUID
    let title: String
    let sourceType: String // "Online Doc" | "Code Snippet" | "Local Docs"
    let status: String     // "Updated" | "Up to Date" | "Error"
    let detail: String
    let changed: Bool
}

enum LiveSyncEngine {

    static func sha256(_ text: String) -> String {
        let digest = SHA256.hash(data: Data(text.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    // MARK: 1. Online Documentation Sync (URL -> Clean Markdown + Change Hash)

    static func syncOnlineDoc(_ doc: DocItem) async -> (updatedDoc: DocItem, result: LiveSyncItemResult) {
        guard let url = doc.validURL else {
            return (doc, LiveSyncItemResult(docID: doc.id, title: doc.title, sourceType: "Online Doc", status: "Error", detail: "Missing or invalid URL", changed: false))
        }

        var req = URLRequest(url: url, timeoutInterval: 15)
        req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AegisDocs/2.1", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                return (doc, LiveSyncItemResult(docID: doc.id, title: doc.title, sourceType: "Online Doc", status: "Error", detail: "HTTP \(http.statusCode)", changed: false))
            }

            let raw = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
            let extracted = htmlToCleanMarkdown(raw, sourceURL: url.absoluteString)
            let newHash = sha256(extracted)
            let didChange = (doc.contentHash != nil && doc.contentHash != newHash) || doc.notesMarkdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

            var updated = doc
            updated.lastSyncedAt = Date()
            updated.contentHash = newHash
            updated.hasOfflineArchive = true
            if didChange {
                updated.notesMarkdown = extracted
                updated.updatedAt = Date()
            }

            let res = LiveSyncItemResult(
                docID: doc.id,
                title: doc.title,
                sourceType: "Online Doc",
                status: didChange ? "Updated" : "Up to Date",
                detail: didChange ? "Pulled latest online content (\(extracted.count) chars)" : "No changes detected online",
                changed: didChange
            )
            return (updated, res)
        } catch {
            return (doc, LiveSyncItemResult(docID: doc.id, title: doc.title, sourceType: "Online Doc", status: "Error", detail: error.localizedDescription, changed: false))
        }
    }

    static func htmlToCleanMarkdown(_ html: String, sourceURL: String) -> String {
        var s = html
        // Remove script, style, nav, footer blocks
        for tag in ["script", "style", "noscript", "svg", "nav", "footer"] {
            if let rx = try? NSRegularExpression(pattern: "(?is)<\(tag)[^>]*>.*?</\(tag)>") {
                s = rx.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: " ")
            }
        }
        // Convert headings and paragraphs into readable Markdown lines
        let replacements: [(String, String)] = [
            ("(?is)<h1[^>]*>(.*?)</h1>", "\n# $1\n"),
            ("(?is)<h2[^>]*>(.*?)</h2>", "\n## $1\n"),
            ("(?is)<h3[^>]*>(.*?)</h3>", "\n### $1\n"),
            ("(?is)<li[^>]*>(.*?)</li>", "\n- $1"),
            ("(?is)<br\\s*/?>", "\n"),
            ("(?is)</p>", "\n\n"),
            ("(?is)<[^>]+>", "")
        ]
        for (pat, rep) in replacements {
            if let rx = try? NSRegularExpression(pattern: pat) {
                s = rx.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: rep)
            }
        }
        s = s.replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")

        let lines = s.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let body = lines.prefix(180).joined(separator: "\n")
        return "> [!NOTE] Live-synced from [\(sourceURL)](\(sourceURL)) on \(Date().formatted(date: .abbreviated, time: .shortened)).\n\n" + body
    }

    // MARK: 2. Code Snippet Sync from Local Source File

    static func syncSnippetFromSource(_ doc: DocItem) -> (updatedDoc: DocItem, result: LiveSyncItemResult) {
        guard let path = doc.sourceFilePath, !path.isEmpty else {
            return (doc, LiveSyncItemResult(docID: doc.id, title: doc.title, sourceType: "Code Snippet", status: "Up to Date", detail: "Not pinned to a local code file", changed: false))
        }
        guard let rawContent = try? String(contentsOfFile: path, encoding: .utf8) else {
            return (doc, LiveSyncItemResult(docID: doc.id, title: doc.title, sourceType: "Code Snippet", status: "Error", detail: "Source file not readable: \(path)", changed: false))
        }

        let extracted = extractMarkedSnippet(from: rawContent, snippetTitle: doc.title) ?? rawContent.components(separatedBy: "\n").prefix(240).joined(separator: "\n")
        let newHash = sha256(extracted)
        let latestCommit = GitFreshnessService.currentCommitHash(forFilePath: path)
        let didChange = (doc.code != extracted)

        var updated = doc
        updated.lastSyncedAt = Date()
        updated.contentHash = newHash
        if let latestCommit { updated.sourceGitCommit = latestCommit }
        if didChange {
            updated.code = extracted
            updated.updatedAt = Date()
        }

        let res = LiveSyncItemResult(
            docID: doc.id,
            title: doc.title,
            sourceType: "Code Snippet",
            status: didChange ? "Updated" : "Up to Date",
            detail: didChange ? "Synced latest code from \(URL(fileURLWithPath: path).lastPathComponent)" : "Snippet matches source file",
            changed: didChange
        )
        return (updated, res)
    }

    private static func extractMarkedSnippet(from content: String, snippetTitle: String) -> String? {
        let lines = content.components(separatedBy: "\n")
        var capturing = false
        var buf: [String] = []
        let needle = snippetTitle.lowercased()
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces).lowercased()
            if trimmed.contains("@aegis-snippet:") && trimmed.contains(needle) {
                capturing = true
                continue
            }
            if capturing {
                if trimmed.contains("@end-aegis-snippet") { break }
                buf.append(line)
            }
        }
        return buf.isEmpty ? nil : buf.joined(separator: "\n")
    }

    // MARK: 3. Export All Snippets to VS Code / Cursor (.code-snippets)

    @MainActor
    static func exportSnippetsToVSCode(items: [DocItem]) -> Int {
        let snippets = items.filter { $0.kind == .snippet && !$0.code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !snippets.isEmpty else { return 0 }

        let panel = NSSavePanel()
        panel.title = "Export Snippets for VS Code / Cursor"
        panel.nameFieldStringValue = "aegisdocs.code-snippets"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return 0 }

        var root: [String: Any] = [:]
        for s in snippets {
            let prefix = "aegis-" + s.title.lowercased().replacingOccurrences(of: "[^a-z0-9]+", with: "-", options: .regularExpression)
            root[s.title] = [
                "scope": s.language.isEmpty ? "" : s.language,
                "prefix": prefix,
                "body": s.code.components(separatedBy: "\n"),
                "description": s.subtitle.isEmpty ? "Synced from AegisDocs" : s.subtitle
            ]
        }

        if let data = try? JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: url, options: .atomic)
            NSWorkspace.shared.activateFileViewerSelecting([url])
            return snippets.count
        }
        return 0
    }
}
