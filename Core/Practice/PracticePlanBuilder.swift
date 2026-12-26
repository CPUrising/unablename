import Foundation

enum PracticePlanBuilder {
    static func makePlan(sentence: String, result: SpeakingAssessmentResult) -> PracticePlan? {
        makePlan(sentence: sentence, words: result.words)
    }

    static func makePlan(sentence: String, words: [WordAssessment]) -> PracticePlan? {
        let chunks = SentenceChunker.chunk(sentence: sentence)
        guard !chunks.isEmpty else { return nil }
        var seen = Set<String>()
        let cards = words.compactMap { item -> PracticeWordCard? in
            let kind: PracticeWordCard.Kind
            switch item.status {
            case .correct: return nil
            case .missing, .substituted: kind = .weak
            case .unclear: kind = .unclear
            }
            guard seen.insert(item.referenceWord.lowercased()).inserted else { return nil }
            return PracticeWordCard(word: item.referenceWord, kind: kind)
        }
        return PracticePlan(sentence: sentence, chunks: chunks, wordCards: cards)
    }
}
