import Foundation

/// 有限重录与自动收敛：最多两次尝试；取"确认正确词更多"的一次作为最终结果（并列取较晚一次）；
/// 未确认词保持"本次未评"，流程不依赖家长或教师确认。
enum AttemptConvergence {
    static let maxAttempts = 2

    static func isConverged(attemptCount: Int) -> Bool {
        attemptCount >= maxAttempts
    }

    static func needsRetryPrompt(
        attempts: [SpeakingAssessmentResult],
        hasChosenCurrentResult: Bool
    ) -> Bool {
        guard !hasChosenCurrentResult,
              attempts.count == 1,
              let first = attempts.first else {
            return false
        }
        return first.unclearWordCount > 0 && !isConverged(attemptCount: attempts.count)
    }

    static func finalResult(from attempts: [SpeakingAssessmentResult]) -> SpeakingAssessmentResult? {
        guard var best = attempts.first else { return nil }
        for attempt in attempts.dropFirst() where attempt.confirmedCorrectCount >= best.confirmedCorrectCount {
            best = attempt
        }
        return best
    }
}
