import Foundation

enum AlignmentOperation: Equatable {
    case match(reference: String, recognized: String)
    case substitution(reference: String, recognized: String)
    case deletion(reference: String)
    case insertion(recognized: String)
}

struct WordAlignment: Equatable {
    let operations: [AlignmentOperation]
    let referenceWords: [String]
    let recognizedWords: [String]

    var matches: Int { count { if case .match = $0 { return true }; return false } }
    var substitutions: Int { count { if case .substitution = $0 { return true }; return false } }
    var deletions: Int { count { if case .deletion = $0 { return true }; return false } }
    var insertions: Int { count { if case .insertion = $0 { return true }; return false } }
    var editDistance: Int { substitutions + deletions + insertions }

    private func count(_ predicate: (AlignmentOperation) -> Bool) -> Int {
        operations.reduce(0) { $0 + (predicate($1) ? 1 : 0) }
    }
}

enum WordAligner {
    static func normalizeWords(_ text: String) -> [String] {
        let lowered = text
            .lowercased()
            .replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "‘", with: "'")
            .replacingOccurrences(of: "`", with: "'")

        var words: [String] = []
        var current = ""
        for character in lowered {
            if character.isLetter || character.isNumber {
                current.append(character)
            } else if character == "'" {
                if !current.isEmpty {
                    current.append(character)
                }
            } else if !current.isEmpty {
                words.append(current)
                current = ""
            }
        }
        if !current.isEmpty {
            words.append(current)
        }
        return words
            .map { word in
                var trimmed = word
                while trimmed.hasSuffix("'") {
                    trimmed.removeLast()
                }
                return trimmed
            }
            .filter { !$0.isEmpty }
    }

    static func align(reference: String, recognized: String) -> WordAlignment {
        align(
            referenceWords: normalizeWords(reference),
            recognizedWords: normalizeWords(recognized)
        )
    }

    static func align(referenceWords: [String], recognizedWords: [String]) -> WordAlignment {
        let m = referenceWords.count
        let n = recognizedWords.count

        var dp = Array(repeating: Array(repeating: 0, count: n + 1), count: m + 1)
        for i in 0...m { dp[i][0] = i }
        for j in 0...n { dp[0][j] = j }

        if m > 0 && n > 0 {
            for i in 1...m {
                for j in 1...n {
                    let cost = referenceWords[i - 1] == recognizedWords[j - 1] ? 0 : 1
                    dp[i][j] = min(
                        dp[i - 1][j] + 1,
                        dp[i][j - 1] + 1,
                        dp[i - 1][j - 1] + cost
                    )
                }
            }
        }

        var reversedOperations: [AlignmentOperation] = []
        var i = m
        var j = n
        while i > 0 || j > 0 {
            if i > 0 && j > 0 {
                let referenceWord = referenceWords[i - 1]
                let recognizedWord = recognizedWords[j - 1]
                if referenceWord == recognizedWord && dp[i][j] == dp[i - 1][j - 1] {
                    reversedOperations.append(.match(reference: referenceWord, recognized: recognizedWord))
                    i -= 1
                    j -= 1
                    continue
                }
                if dp[i][j] == dp[i - 1][j - 1] + 1 {
                    reversedOperations.append(.substitution(reference: referenceWord, recognized: recognizedWord))
                    i -= 1
                    j -= 1
                    continue
                }
            }
            if i > 0 && dp[i][j] == dp[i - 1][j] + 1 {
                reversedOperations.append(.deletion(reference: referenceWords[i - 1]))
                i -= 1
            } else if j > 0 {
                reversedOperations.append(.insertion(recognized: recognizedWords[j - 1]))
                j -= 1
            } else {
                break
            }
        }

        return WordAlignment(
            operations: Array(reversedOperations.reversed()),
            referenceWords: referenceWords,
            recognizedWords: recognizedWords
        )
    }
}
