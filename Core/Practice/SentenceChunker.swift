import Foundation

enum SentenceChunker {
    static let singleChunkWordCount = 8
    static let minChunkWords = 4
    static let maxChunkWords = 8
    static let maxChunkCount = 3
    static let connectors: Set<String> = [
        "and", "but", "because", "so", "or", "to", "in", "on", "at",
        "with", "under", "by", "for", "of", "from", "near", "into"
    ]

    private static let subjects: Set<String> = ["i", "you", "he", "she", "it", "we", "they"]
    private static let dependentWords = connectors.union(subjects).union([
        "a", "an", "the", "my", "your", "our", "their", "his", "her", "its",
        "called", "named", "titled", "about"
    ])

    private static func priority(_ words: [Substring], at position: Int) -> Int {
        let left = words[position - 1].lowercased()
        let right = words[position].lowercased()
        if let last = left.last, ",.!?;:".contains(last) { return 5 }
        if dependentWords.contains(left) { return 0 }
        if subjects.contains(right) || ["called", "named", "titled"].contains(right) { return 4 }
        if ["and", "but", "because", "so", "or"].contains(right) { return 3 }
        return connectors.contains(right) || right == "about" ? 2 : 1
    }

    static func chunk(sentence: String) -> [PracticeChunk] {
        let words = sentence.split(whereSeparator: \.isWhitespace)
        let n = words.count
        guard n > 0 else { return [] }
        let count = n <= singleChunkWordCount ? 1 : min(maxChunkCount, (n + maxChunkWords - 1) / maxChunkWords)
        var start = 0
        return (1...count).map { i in
            var end = n
            if i < count {
                let center = Int((Double(i * n) / Double(count)).rounded())
                let remaining = count - i
                // 为自然停顿留出余量，同时给后续语块保留足够的词。
                let limit = max(maxChunkWords, (n + count - 1) / count + 2)
                let low = max(start + minChunkWords, n - remaining * limit)
                let high = min(start + limit, n - remaining * minChunkWords)
                let candidates = [0, -1, 1, -2, 2].map { center + $0 }.filter { (low...high).contains($0) }
                end = candidates.max { priority(words, at: $0) < priority(words, at: $1) }
                    ?? min(high, max(low, center))
            }
            let text = words[start..<end].joined(separator: " ")
            start = end
            return PracticeChunk(index: i - 1, text: text)
        }
    }
}
