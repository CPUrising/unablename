import Foundation

/// 轻量英文发音近似：按规则把拼写折叠为骨架再比较归一化编辑距离。
/// 仅用于把"可能只是没听清"的替换降级为未确认，不等同音素级发音评测。
enum PronunciationSimilarity {
    static let maxSkeletonEditDistance = 1

    static func isSimilar(_ lhs: String, _ rhs: String) -> Bool {
        let left = skeleton(lhs)
        let right = skeleton(rhs)
        guard !left.isEmpty, !right.isEmpty else { return false }
        if left == right { return true }
        guard firstLetter(lhs) == firstLetter(rhs) else { return false }
        return editDistance(Array(left), Array(right)) <= maxSkeletonEditDistance
    }

    static func skeleton(_ word: String) -> String {
        var text = String(word.lowercased().filter { $0.isLetter })
        guard !text.isEmpty else { return "" }

        // 词尾复数/三单 s 折叠（保留 ss）
        if text.count > 2, text.hasSuffix("s"), !text.hasSuffix("ss") {
            text.removeLast()
        }

        // 常见等价拼写折叠
        let digraphs: [(String, String)] = [
            ("gh", ""),
            ("ph", "f"),
            ("ck", "k"),
            ("qu", "kw"),
            ("wh", "w"),
            ("th", "0"),
            ("sh", "1"),
            ("ch", "2"),
            ("ng", "n"),
        ]
        for (pattern, replacement) in digraphs {
            text = text.replacingOccurrences(of: pattern, with: replacement)
        }

        // 单字母等价映射
        var mapped = ""
        let characters = Array(text)
        for (index, character) in characters.enumerated() {
            switch character {
            case "c":
                let next = index + 1 < characters.count ? characters[index + 1] : nil
                if let next, "eiy".contains(next) {
                    mapped.append("s")
                } else {
                    mapped.append("k")
                }
            case "q":
                mapped.append("k")
            case "x":
                mapped.append(contentsOf: "ks")
            case "z":
                mapped.append("s")
            default:
                mapped.append(character)
            }
        }
        text = mapped

        // 词尾不发音 e
        if text.count > 2, text.hasSuffix("e") {
            text.removeLast()
        }

        // 重复字母折叠
        var collapsed = ""
        for character in text where collapsed.last != character {
            collapsed.append(character)
        }

        // 元音簇归并为占位符 V
        var result = ""
        var inVowelCluster = false
        for character in collapsed {
            if "aeiouy".contains(character) {
                if !inVowelCluster {
                    result.append("V")
                    inVowelCluster = true
                }
            } else {
                result.append(character)
                inVowelCluster = false
            }
        }
        return result
    }

    private static func firstLetter(_ word: String) -> Character? {
        word.lowercased().first(where: { $0.isLetter })
    }

    private static func editDistance(_ lhs: [Character], _ rhs: [Character]) -> Int {
        let m = lhs.count
        let n = rhs.count
        guard m > 0 else { return n }
        guard n > 0 else { return m }

        var previous = Array(0...n)
        var current = Array(repeating: 0, count: n + 1)
        for i in 1...m {
            current[0] = i
            for j in 1...n {
                let cost = lhs[i - 1] == rhs[j - 1] ? 0 : 1
                current[j] = min(
                    previous[j] + 1,
                    current[j - 1] + 1,
                    previous[j - 1] + cost
                )
            }
            swap(&previous, &current)
        }
        return previous[n]
    }
}
