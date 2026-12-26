import Testing
@testable import EnglishCoach

struct AttemptConvergenceTests {
    private func exactResult() -> SpeakingAssessmentResult {
        SpeakingScorer.score(
            reference: "I like apples",
            recognized: "I like apples",
            duration: 1.5
        )
    }

    private func oneWrongResult() -> SpeakingAssessmentResult {
        SpeakingScorer.score(
            reference: "I like apples",
            recognized: "I like bananas",
            duration: 1.5
        )
    }

    private func oneUnclearResult() -> SpeakingAssessmentResult {
        SpeakingScorer.score(
            reference: "I like apples",
            recognized: "I like apple",
            duration: 1.5
        )
    }

    private func allUnclearResult() -> SpeakingAssessmentResult {
        SpeakingScorer.score(
            reference: "I like apples",
            recognized: "are look apple",
            duration: 1.5,
            alternativeTexts: ["I like apples"]
        )
    }

    @Test("首次出现未确认词时提示重录")
    func firstAttemptWithUnclearNeedsRetryPrompt() {
        #expect(AttemptConvergence.needsRetryPrompt(attempts: [oneUnclearResult()], hasChosenCurrentResult: false))
        #expect(!AttemptConvergence.needsRetryPrompt(attempts: [exactResult()], hasChosenCurrentResult: false))
        #expect(!AttemptConvergence.needsRetryPrompt(attempts: [oneUnclearResult()], hasChosenCurrentResult: true))
        #expect(!AttemptConvergence.needsRetryPrompt(attempts: [], hasChosenCurrentResult: false))
    }

    @Test("第二次尝试后自动收敛")
    func convergesAfterSecondAttempt() {
        #expect(!AttemptConvergence.isConverged(attemptCount: 1))
        #expect(AttemptConvergence.isConverged(attemptCount: 2))
        #expect(!AttemptConvergence.needsRetryPrompt(
            attempts: [oneUnclearResult(), oneUnclearResult()],
            hasChosenCurrentResult: false
        ))
    }

    @Test("取已确认正确词更多的一次")
    func picksAttemptWithMoreConfirmedCorrectWords() {
        let exact = exactResult()
        let wrong = oneWrongResult()
        #expect(exact.confirmedCorrectCount == 3)
        #expect(wrong.confirmedCorrectCount == 2)

        #expect(AttemptConvergence.finalResult(from: [wrong, exact]) == exact)
        #expect(AttemptConvergence.finalResult(from: [exact, wrong]) == exact)
    }

    @Test("确认正确词并列时取较晚一次")
    func tiesChooseLaterAttempt() {
        let unclear = oneUnclearResult()
        let wrong = oneWrongResult()
        #expect(unclear.confirmedCorrectCount == 2)
        #expect(wrong.confirmedCorrectCount == 2)

        #expect(AttemptConvergence.finalResult(from: [unclear, wrong]) == wrong)
        #expect(AttemptConvergence.finalResult(from: [wrong, unclear]) == unclear)
    }

    @Test("全部未确认时最终结果不评分")
    func allUnclearAttemptsStayUnscored() throws {
        let final = try #require(AttemptConvergence.finalResult(from: [allUnclearResult(), allUnclearResult()]))
        #expect(final.isInsufficient)
        #expect(final.grade == nil)
        #expect(final.unclearWordCount == 3)
        #expect(final.words.allSatisfy { $0.isUnclear })
    }

    @Test("没有尝试时无最终结果")
    func emptyAttemptsReturnNil() {
        #expect(AttemptConvergence.finalResult(from: []) == nil)
    }
}
