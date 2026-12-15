import Foundation

/// One observable event. Written as JSON Lines to `telemetry.jsonl` by the app and the MCP server.
struct TelemetryEvent: Codable, Hashable, Identifiable {
    var id: UUID = UUID()
    var date: Date = Date()
    var kind: String          // rag | llm | mcp | heal | eval | guardrail
    var name: String          // e.g. "ask", "semantic_search", "apply:brokenLink"
    var latencyMs: Double = 0
    var ok: Bool = true
    var tokensIn: Int? = nil
    var tokensOut: Int? = nil
    var detail: String = ""
}

enum Telemetry {
    /// Rough token estimate (≈4 characters per token) used when the provider does not report usage.
    static func estimateTokens(_ text: String) -> Int { max(1, text.count / 4) }

    private static let lock = NSLock()

    static func append(_ event: TelemetryEvent, to url: URL) {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        guard var line = try? enc.encode(event) else { return }
        line.append(0x0A)
        lock.lock(); defer { lock.unlock() }
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: line)
        } else {
            try? line.write(to: url, options: .atomic)
        }
    }

    /// Loads the most recent events (newest last). Ignores malformed lines.
    static func load(from url: URL, limit: Int = 20_000) -> [TelemetryEvent] {
        guard let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8) else { return [] }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        let lines = text.split(separator: "\n", omittingEmptySubsequences: true).suffix(limit)
        return lines.compactMap { try? dec.decode(TelemetryEvent.self, from: Data($0.utf8)) }
    }

    /// Keeps the log bounded (called occasionally).
    static func compact(url: URL, keep: Int = 20_000) {
        guard let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8) else { return }
        let lines = text.split(separator: "\n", omittingEmptySubsequences: true)
        guard lines.count > keep * 2 else { return }
        let kept = lines.suffix(keep).joined(separator: "\n") + "\n"
        try? kept.write(to: url, atomically: true, encoding: .utf8)
    }

    static func percentile(_ values: [Double], _ p: Double) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        let idx = min(sorted.count - 1, max(0, Int((Double(sorted.count - 1) * p).rounded())))
        return sorted[idx]
    }
}
