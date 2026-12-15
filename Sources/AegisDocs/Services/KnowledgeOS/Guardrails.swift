import Foundation

/// Redacts secrets and personal data before any text leaves the machine.
enum Guardrails {
    struct Finding: Hashable {
        let kind: String
        let count: Int
    }

    private static let rules: [(kind: String, pattern: String)] = [
        ("private-key", #"-----BEGIN [A-Z ]*PRIVATE KEY-----[\s\S]*?-----END [A-Z ]*PRIVATE KEY-----"#),
        ("anthropic-key", #"sk-ant-[A-Za-z0-9_\-]{20,}"#),
        ("openai-key", #"sk-(?:proj-)?[A-Za-z0-9_\-]{20,}"#),
        ("aws-key", #"AKIA[0-9A-Z]{16}"#),
        ("github-token", #"gh[pousr]_[A-Za-z0-9]{30,}"#),
        ("slack-token", #"xox[abprs]-[A-Za-z0-9\-]{10,}"#),
        ("jwt", #"eyJ[A-Za-z0-9_\-]{8,}\.[A-Za-z0-9_\-]{8,}\.[A-Za-z0-9_\-]{8,}"#),
        ("assigned-secret", #"(?i)\b(api[_-]?key|secret|password|passwd|access[_-]?token|auth[_-]?token)\b(\s*[:=]\s*)["']?([^\s"'`]{8,})"#),
        ("email", #"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#)
    ]

    private static let compiled: [(String, NSRegularExpression)] = rules.compactMap { rule in
        (try? NSRegularExpression(pattern: rule.pattern)).map { (rule.kind, $0) }
    }

    /// Returns redacted text plus what was found. Assigned secrets keep their key name (`password: [REDACTED]`).
    static func redact(_ text: String) -> (text: String, findings: [Finding]) {
        var out = text
        var findings: [Finding] = []
        for (kind, regex) in compiled {
            let ns = out as NSString
            let matches = regex.matches(in: out, range: NSRange(location: 0, length: ns.length))
            guard !matches.isEmpty else { continue }
            findings.append(Finding(kind: kind, count: matches.count))
            let template = kind == "assigned-secret" ? "$1$2[REDACTED:secret]" : "[REDACTED:\(kind)]"
            out = regex.stringByReplacingMatches(in: out, range: NSRange(location: 0, length: ns.length), withTemplate: template)
        }
        return (out, findings)
    }

    static func summary(_ findings: [Finding]) -> String {
        findings.map { "\($0.count)× \($0.kind)" }.joined(separator: ", ")
    }
}
