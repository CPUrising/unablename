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

    @Test("未确认词单列为没听清且不混入读错建议")
    func unclearWordsAreSeparatedFromWrongAdvice() {
        let result = SpeakingScorer.score(
            reference: "I like apples",
            recognized: "I like apple",
            duration: 1.5
        )

        let advice = LocalAdviceBuilder.build(from: result)
        #expect(advice.contains("整体读得很顺畅"))
        #expect(advice.contains("没听清（本次未评，不计分）"))
        #expect(advice.contains("apples（听到：apple）"))
        #expect(!advice.contains("读得不够准确"))
        #expect(!advice.contains("读错"))
        #expect(!advice.contains("家长"))
    }

    @Test("不评分时只给重录与环境提示")
    func insufficientResultOnlySuggestsRetry() {
        let result = SpeakingScorer.score(
            reference: "I like red apples",
            recognized: "are look red apple",
            duration: 2.0,
            alternativeTexts: ["I like red apples"]
        )

        #expect(result.isInsufficient)
        let advice = LocalAdviceBuilder.build(from: result)
        #expect(advice.contains("没有评分"))
        #expect(advice.contains("靠近手机"))
        #expect(!advice.contains("漏读"))
        #expect(!advice.contains("读得不够准确"))
        #expect(!advice.contains("家长"))
    }
}
