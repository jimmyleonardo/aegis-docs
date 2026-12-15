import Foundation
import NaturalLanguage

/// Offline local semantic similarity engine using Apple's built-in NaturalLanguage framework
/// plus character/token cosine similarity fallback so it works across English, Indonesian, and code terms.
enum SemanticEngine {
    private static let embeddingLock = NSLock()  // NLEmbedding is not thread-safe
    nonisolated(unsafe) private static let wordEmbedding: NLEmbedding? = NLEmbedding.wordEmbedding(for: .english)

    /// Returns a semantic similarity score in `0.0...1.0` between two documents.
    static func similarity(between textA: String, and textB: String) -> Double {
        let tokensA = tokenize(textA)
        let tokensB = tokenize(textB)
        guard !tokensA.isEmpty, !tokensB.isEmpty else { return 0 }

        // 1. Lexical TF cosine similarity (fast, language-agnostic, catches code & Indonesian terms)
        let lexical = tokenCosine(tokensA, tokensB)

        // 2. Neural word-embedding centroid similarity (catches synonyms like "jwt" <-> "auth", "db" <-> "database")
        var neural: Double = 0
        if let vecA = averageEmbedding(for: tokensA),
           let vecB = averageEmbedding(for: tokensB) {
            neural = max(0, vectorCosine(vecA, vecB))
        }

        if neural > 0 {
            return min(1.0, lexical * 0.45 + neural * 0.55)
        }
        return lexical
    }

    private static let stopWords: Set<String> = [
        "the", "and", "for", "with", "that", "this", "from", "are", "was", "were", "have", "has",
        "yang", "dan", "dari", "untuk", "dengan", "pada", "ini", "itu", "atau", "adalah", "tidak", "bisa",
        "var", "let", "func", "import", "return", "true", "false", "http", "https", "www", "com"
    ]

    private static func tokenize(_ text: String) -> [String] {
        let lower = text.lowercased()
        let parts = lower.components(separatedBy: CharacterSet.alphanumerics.inverted)
        return parts.filter { $0.count >= 3 && !stopWords.contains($0) }
    }

    private static func tokenCosine(_ a: [String], _ b: [String]) -> Double {
        var freqA: [String: Double] = [:]
        var freqB: [String: Double] = [:]
        for t in a { freqA[t, default: 0] += 1 }
        for t in b { freqB[t, default: 0] += 1 }

        var dot: Double = 0
        for (k, vA) in freqA {
            if let vB = freqB[k] {
                dot += vA * vB
            }
        }
        guard dot > 0 else { return 0 }
        let normA = sqrt(freqA.values.reduce(0) { $0 + $1 * $1 })
        let normB = sqrt(freqB.values.reduce(0) { $0 + $1 * $1 })
        guard normA > 0, normB > 0 else { return 0 }
        return dot / (normA * normB)
    }

    private static func averageEmbedding(for tokens: [String]) -> [Double]? {
        guard let emb = wordEmbedding else { return nil }
        var sum: [Double]?
        var count: Double = 0
        // Cap unique tokens for snappy performance
        for token in Array(Set(tokens)).prefix(28) {
            guard let vec = embeddingLock.withLock({ emb.vector(for: token) }) else { continue }
            if sum == nil {
                sum = vec
            } else if sum!.count == vec.count {
                for i in 0..<vec.count {
                    sum![i] += vec[i]
                }
            }
            count += 1
        }
        guard var result = sum, count > 0 else { return nil }
        for i in 0..<result.count {
            result[i] /= count
        }
        return result
    }

    private static func vectorCosine(_ a: [Double], _ b: [Double]) -> Double {
        guard a.count == b.count, !a.isEmpty else { return 0 }
        var dot: Double = 0
        var magA: Double = 0
        var magB: Double = 0
        for i in 0..<a.count {
            dot += a[i] * b[i]
            magA += a[i] * a[i]
            magB += b[i] * b[i]
        }
        let denom = sqrt(magA) * sqrt(magB)
        return denom > 0 ? dot / denom : 0
    }
}
