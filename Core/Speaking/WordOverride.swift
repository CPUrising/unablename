import Foundation

/// 可选的人工改判通道：仅允许把未确认词（没听清）改判为读对或读错，
/// 来源标记为 `.human`，并复用统一评分入口重算等级与逐词结果。
enum WordOverride {
    enum Decision: Equatable {
        case correct
        case incorrect(heard: String)
    }

    static func override(
        result: SpeakingAssessmentResult,
        wordID: Int,
        decision: Decision
    ) -> SpeakingAssessmentResult? {
        guard let index = result.words.firstIndex(where: { $0.id == wordID }),
              case .unclear(let heard) = result.words[index].status else {
            return nil
        }

        let status: WordAssessment.Status
        switch decision {
        case .correct:
            status = .correct
        case .incorrect(let overrideHeard):
            status = .substituted(heard: overrideHeard.isEmpty ? heard : overrideHeard)
        }

        var words = result.words
        words[index] = WordAssessment(
            id: result.words[index].id,
            referenceWord: result.words[index].referenceWord,
            status: status,
            source: .human
        )

        let resolved = ResolvedWordAlignment(
            words: words,
            extraWords: result.extraWords,
            referenceWordCount: result.referenceWordCount,
            recognizedWordCount: result.recognizedWordCount
        )
        return SpeakingScorer.score(
            resolved: resolved,
            referenceText: result.referenceText,
            recognizedText: result.recognizedText,
            duration: result.duration,
            averagePauseDuration: result.averagePauseDuration
        )
    }
}
