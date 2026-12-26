import Testing
@testable import EnglishCoach

struct LocalAdviceBuilderTests {
    @Test("表现良好时给出肯定与下一步建议")
    func praiseWhenResultIsGood() {
        let result = SpeakingScorer.score(
            reference: "I like apples",
            recognized: "I like apples",
            duration: 1.5
        )

        let advice = LocalAdviceBuilder.build(from: result)
        #expect(advice.contains("表现很棒"))
    }

    @Test("漏读、读错、多读与停顿均有具体建议")
    func reportsAllIssueTypes() {
        let result = SpeakingAssessmentResult(
            referenceText: "I like red apples",
            recognizedText: "I really like apple",
            referenceWordCount: 4,
            recognizedWordCount: 4,
            duration: 6.0,
            averagePauseDuration: 1.2,
            completeness: 0.75,
            accuracy: 0.5,
            fluency: 0.47,
            totalScore: 70,
            words: [
                WordAssessment(id: 0, referenceWord: "i", status: .correct),
                WordAssessment(id: 1, referenceWord: "like", status: .correct),
                WordAssessment(id: 2, referenceWord: "red", status: .substituted(heard: "apple")),
                WordAssessment(id: 3, referenceWord: "apples", status: .missing),
            ],
            extraWords: ["really"],
            substitutions: 1,
            deletions: 1,
            insertions: 1,
            wordsPerMinute: 40
        )

        let advice = LocalAdviceBuilder.build(from: result)
        #expect(advice.contains("漏读了 1 个词：apples"))
        #expect(advice.contains("red（听到：apple）"))
        #expect(advice.contains("多读了：really"))
        #expect(advice.contains("停顿较多"))
    }

    @Test("无停顿数据但语速偏慢时给出语速建议")
    func reportsSlowPaceWithoutPauseMetadata() {
        let result = SpeakingScorer.score(
            reference: "I like apples",
            recognized: "I like apples",
            duration: 6.0
        )

        let advice = LocalAdviceBuilder.build(from: result)
        #expect(advice.contains("整体语速偏慢"))
        #expect(advice.contains("30 词/分钟"))
    }
}
