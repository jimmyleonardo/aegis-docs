import AppKit
import Foundation
import SwiftUI

enum SyntaxHighlighter {
    static let supportedLanguages = [
        "swift", "kotlin", "java", "xml", "bash", "json", "typescript", "javascript", "python", "markdown"
    ]

    private static let swiftKeywords: Set<String> = [
        "actor", "any", "as", "associatedtype", "async", "await", "break", "case", "catch",
        "class", "continue", "default", "defer", "deinit", "do", "else", "enum", "extension",
        "fallthrough", "false", "fileprivate", "for", "func", "guard", "if", "import", "in",
        "init", "inout", "internal", "is", "let", "nil", "nonisolated", "open", "operator",
        "override", "private", "protocol", "public", "repeat", "rethrows", "return", "self",
        "Self", "some", "static", "struct", "subscript", "super", "switch", "throw", "throws",
        "true", "try", "typealias", "var", "where", "while"
    ]

    private static let kotlinKeywords: Set<String> = [
        "abstract", "actual", "annotation", "as", "break", "by", "catch", "class", "companion",
        "const", "constructor", "continue", "crossinline", "data", "do", "else", "enum", "expect",
        "external", "false", "final", "finally", "for", "fun", "if", "import", "in", "infix",
        "init", "inline", "inner", "interface", "internal", "is", "lateinit", "noinline", "null",
        "object", "open", "operator", "out", "override", "package", "private", "protected",
        "public", "reified", "return", "sealed", "super", "suspend", "this", "throw", "true",
        "try", "typealias", "val", "var", "vararg", "when", "where", "while"
    ]

    private static let generalKeywords: Set<String> = [
        "async", "await", "break", "case", "catch", "class", "const", "continue", "def", "default",
        "do", "elif", "else", "enum", "export", "extends", "false", "finally", "for", "from",
        "function", "if", "implements", "import", "in", "interface", "let", "new", "none", "None",
        "null", "package", "private", "protected", "public", "return", "static", "switch", "this",
        "throw", "true", "True", "False", "try", "type", "typeof", "var", "void", "while", "with",
        "echo", "fi", "then", "done", "esac"
    ]

    static func highlight(_ code: String, language: String) -> AttributedString {
        let lang = language.lowercased()
        let nsString = code as NSString
        let fullRange = NSRange(location: 0, length: nsString.length)

        let baseFont = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
        let mutable = NSMutableAttributedString(
            string: code,
            attributes: [
                .font: baseFont,
                .foregroundColor: NSColor.labelColor
            ]
        )

        let keywords: Set<String>
        switch lang {
        case "swift": keywords = swiftKeywords
        case "kotlin", "java": keywords = kotlinKeywords
        default: keywords = generalKeywords
        }

        // 1. Types (Capitalized identifiers)
        applyRegex(
            pattern: "\\b[A-Z][A-Za-z0-9_]*\\b",
            to: mutable,
            source: code,
            fullRange: fullRange,
            color: NSColor.systemTeal
        )

        // 2. Numbers
        applyRegex(
            pattern: "\\b[0-9]+(\\.[0-9]+)?\\b",
            to: mutable,
            source: code,
            fullRange: fullRange,
            color: NSColor.systemBlue
        )

        // 3. Keywords
        if let wordRegex = try? NSRegularExpression(pattern: "\\b[a-zA-Z_][a-zA-Z0-9_]*\\b") {
            let matches = wordRegex.matches(in: code, range: fullRange)
            for match in matches {
                let word = nsString.substring(with: match.range)
                if keywords.contains(word) {
                    mutable.addAttributes([
                        .foregroundColor: NSColor.systemPink,
                        .font: NSFont.monospacedSystemFont(ofSize: 13, weight: .semibold)
                    ], range: match.range)
                }
            }
        }

        // 4. Attributes / Annotations (@State, @Composable, @MainActor, #Preview)
        applyRegex(
            pattern: "[@#][A-Za-z_][A-Za-z0-9_]*",
            to: mutable,
            source: code,
            fullRange: fullRange,
            color: NSColor.systemOrange
        )

        // 5. XML tags if xml
        if lang == "xml" {
            applyRegex(
                pattern: "</?[A-Za-z0-9_.:-]+|/?>",
                to: mutable,
                source: code,
                fullRange: fullRange,
                color: NSColor.systemBlue
            )
        }

        // 6. Strings
        applyRegex(
            pattern: "\"(?:\\\\.|[^\"\\\\])*\"|'(?:\\\\.|[^'\\\\])*'",
            to: mutable,
            source: code,
            fullRange: fullRange,
            color: NSColor.systemRed
        )

        // 7. Single-line comments (// and # for bash/python)
        let commentPattern = (lang == "bash" || lang == "python")
            ? "(?m)#.*$"
            : "(?m)//.*$"
        applyRegex(
            pattern: commentPattern,
            to: mutable,
            source: code,
            fullRange: fullRange,
            color: NSColor.systemGreen
        )

        // 8. Multi-line comments (/* ... */)
        applyRegex(
            pattern: "/\\*[\\s\\S]*?\\*/",
            to: mutable,
            source: code,
            fullRange: fullRange,
            color: NSColor.systemGreen
        )

        return AttributedString(mutable)
    }

    private static func applyRegex(
        pattern: String,
        to target: NSMutableAttributedString,
        source: String,
        fullRange: NSRange,
        color: NSColor
    ) {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return }
        for match in regex.matches(in: source, range: fullRange) {
            target.addAttribute(.foregroundColor, value: color, range: match.range)
        }
    }
}
