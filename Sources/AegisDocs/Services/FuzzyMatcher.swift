import Foundation

enum FuzzyMatcher {
    /// Returns a relevance score (> 0) if `query` matches `item`, or `nil` if it does not match.
    static func score(query: String, item: DocItem) -> Int? {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return 1 }

        let tokens = trimmed.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        var totalScore = 0

        for token in tokens {
            guard let tokenScore = bestTokenScore(token: token, item: item) else {
                return nil
            }
            totalScore += tokenScore
        }

        if item.isFavorite {
            totalScore += 5
        }
        return totalScore
    }

    private static func bestTokenScore(token: String, item: DocItem) -> Int? {
        var best = 0

        if let s = matchField(token, against: item.title, weight: 10) {
            best = max(best, s)
        }
        if let s = matchField(token, against: item.category.rawValue, weight: 7) {
            best = max(best, s)
        }
        for tag in item.tags {
            if let s = matchField(token, against: tag, weight: 8) {
                best = max(best, s)
            }
        }
        if let s = matchField(token, against: item.subtitle, weight: 5) {
            best = max(best, s)
        }
        if let url = item.urlString, let s = matchField(token, against: url, weight: 4) {
            best = max(best, s)
        }
        if let s = matchField(token, against: item.language, weight: 5) {
            best = max(best, s)
        }
        if item.notesMarkdown.lowercased().contains(token) {
            best = max(best, 18)
        }
        if item.code.lowercased().contains(token) {
            best = max(best, 15)
        }

        return best > 0 ? best : nil
    }

    private static func matchField(_ token: String, against rawField: String, weight: Int) -> Int? {
        let field = rawField.lowercased()
        guard !field.isEmpty else { return nil }

        if field == token {
            return 25 * weight
        }
        if field.hasPrefix(token) {
            return 18 * weight
        }
        if field.contains(token) {
            return 12 * weight
        }

        // Subsequence fuzzy match (e.g. "swui" -> "SwiftUI", "jc" -> "Jetpack Compose")
        var fIdx = field.startIndex
        var consecutive = 0
        var matched = 0
        var bonus = 0

        for ch in token {
            var found = false
            while fIdx < field.endIndex {
                let current = field[fIdx]
                let isBoundary = fIdx == field.startIndex ||
                    field[field.index(before: fIdx)] == " " ||
                    field[field.index(before: fIdx)] == "-" ||
                    field[field.index(before: fIdx)] == "_" ||
                    field[field.index(before: fIdx)] == "/"

                fIdx = field.index(after: fIdx)
                if current == ch {
                    found = true
                    matched += 1
                    consecutive += 1
                    if isBoundary { bonus += 4 }
                    if consecutive > 1 { bonus += 2 }
                    break
                } else {
                    consecutive = 0
                }
            }
            if !found {
                return nil
            }
        }

        guard matched == token.count else { return nil }
        return max(1, (matched * 2 + bonus) * weight / 2)
    }
}
