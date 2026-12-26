import Testing
@testable import EnglishCoach

struct WordOverrideTests {
    private func makeResult() -> SpeakingAssessmentResult {
        SpeakingScorer.score(
            reference: "I like red apples",
            recognized: "are look red apple",
            duration: 2.0,
            alternativeTexts: ["I like red apples"]
        )
    }

    @Test("改判为读对后重算并提升等级")
    func overrideToCorrectRecomputesGrade() throws {
        let result = makeResult()
        #expect(result.isInsufficient)
        #expect(result.grade == nil)

        let updated = try #require(WordOverride.override(result: result, wordID: 0, decision: .correct))

        #expect(updated.words[0].status == .correct)
        #expect(updated.words[0].source == .human)
        #expect(updated.confirmedWordCount == 2)
        #expect(!updated.isInsufficient)
        #expect(updated.grade == .great)
        #expect(updated.unclearWordCount == 2)
    }

    @Test("改判为读错后标记人工来源并重算准确度")
    func overrideToIncorrectMarksHumanSource() throws {
        let result = makeResult()
        let corrected = try #require(WordOverride.override(result: result, wordID: 0, decision: .correct))
        let updated = try #require(
            WordOverride.override(result: corrected, wordID: 3, decision: .incorrect(heard: "apple"))
        )

        #expect(updated.words[3].status == .substituted(heard: "apple"))
        #expect(updated.words[3].source == .human)
        #expect(updated.substitutions == 1)
        #expect(updated.confirmedWordCount == 3)
        #expect(abs(updated.accuracy - 2.0 / 3.0) < 0.0001)
        #expect(updated.totalScore == 87)
    }

    @Test("非未确认词不可改判")
    func rejectsNonUnclearWords() {
        let result = makeResult()
        #expect(result.words[2].status == .correct)

        #expect(WordOverride.override(result: result, wordID: 2, decision: .correct) == nil)
        #expect(WordOverride.override(result: result, wordID: 99, decision: .correct) == nil)

        let corrected = WordOverride.override(result: result, wordID: 0, decision: .correct)
        #expect(corrected != nil)
        #expect(WordOverride.override(result: corrected!, wordID: 0, decision: .correct) == nil)
    }
}
