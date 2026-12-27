import SwiftUI

struct ReadingFeedbackCard: View {
    let result: SpeakingAssessmentResult
    let beforeListening: () -> Void
    let override: (Int, WordOverride.Decision) -> Void

    var body: some View {
        CoachCard {
            Text("逐词反馈").font(CoachTheme.action)
            WordFeedbackSentence(sentence: result.referenceText,
                                 words: result.words.map(EvaluationWordSnapshot.init(word:)),
                                 human: Set(result.words.indices.filter { result.words[$0].source == .human }),
                                 beforeListening: beforeListening,
                                 decide: { index, choice in override(result.words[index].id, choice) })
            if !result.extraWords.isEmpty {
                Label("多读的词：\(result.extraWords.joined(separator: "、"))", systemImage: "plus.circle")
                    .foregroundStyle(CoachTheme.attention)
            }
        }
    }
}
