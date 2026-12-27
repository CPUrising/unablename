import Foundation

struct ReadingFeedback {
    enum Next { case insufficient, retry, practice, listen, chooseSentence }
    let correct: Int
    let practice: Int
    let unclear: Int
    let next: Next

    init(_ result: SpeakingAssessmentResult, retryPending: Bool) {
        correct = result.confirmedCorrectCount
        practice = result.confirmedWordCount - correct
        unclear = result.unclearWordCount
        if result.isInsufficient { next = .insufficient }
        else if retryPending { next = .retry }
        else if practice > 0 { next = .practice }
        else if unclear > 0 || !result.extraWords.isEmpty { next = .listen }
        else { next = .chooseSentence }
    }
}

extension ReadingFeedback {
    /// 逐位置核对，避免重复词或不同分词方式造成错标。
    static func ranges(in text: String, words: [WordAssessment]) -> [Range<String.Index>]? {
        ranges(in: text, references: words.map(\.referenceWord))
    }

    static func ranges(in text: String, references: [String]) -> [Range<String.Index>]? {
        var spans: [Range<String.Index>] = []
        var start: String.Index?
        var end = text.startIndex
        for i in text.indices {
            let c = text[i]
            if c.isLetter || c.isNumber {
                if start == nil { start = i }
                end = text.index(after: i)
            } else if !"'’‘`".contains(c), let first = start {
                spans.append(first..<end)
                start = nil
            }
        }
        if let start { spans.append(start..<end) }
        guard spans.count == references.count else { return nil }
        for (span, word) in zip(spans, references) {
            guard WordAligner.normalizeWords(String(text[span])) == [word.lowercased()] else { return nil }
        }
        return spans
    }
}
