import Testing
@testable import EnglishCoach

struct SpeakingFeedbackPromptTests {
    private func makeResult() -> SpeakingAssessmentResult {
        SpeakingAssessmentResult(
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
    }

    @Test("提示词包含目标句、识别文本、已确认词数、等级与逐词差异")
    func buildsMessages() throws {
        let messages = try #require(SpeakingFeedbackPrompt.makeMessages(result: makeResult()))

        #expect(messages.count == 2)
        #expect(messages[0].role == .system)
        #expect(messages[1].role == .user)

        let system = messages[0].content
        #expect(system.contains("口语老师"))
        #expect(system.contains("纠正建议"))
        #expect(system.contains("没听清"))
        #expect(system.contains("不得") || system.contains("禁止"))
        #expect(system.contains("音标"))

        let user = messages[1].content
        #expect(user.contains("目标句：I like red apples"))
        #expect(user.contains("识别文本：I really like apple"))
        #expect(user.contains("已确认词数：4/4"))
        #expect(user.contains("等级：不错"))
        #expect(user.contains("漏读词：apples"))
        #expect(user.contains("red -> apple"))
        #expect(user.contains("多读词：really"))
        #expect(user.contains("平均停顿：1.20 秒"))
        #expect(!user.contains("完整度"))
        #expect(!user.contains("%"))
    }

    @Test("未确认词作为没听清提供给大模型且不列入读错词")
    func unclearWordsAreListedSeparately() throws {
        let result = SpeakingScorer.score(
            reference: "I like apples",
            recognized: "I like apple",
            duration: 1.5
        )

        let messages = try #require(SpeakingFeedbackPrompt.makeMessages(result: result))
        let user = messages[1].content

        #expect(user.contains("已确认词数：2/3"))
        #expect(user.contains("等级：很棒"))
        #expect(user.contains("没听清的词（本次未评，不要说成读错）：apples（听到：apple）"))
        #expect(!user.contains("读错词"))
    }

    @Test("不评分时等级标注为本次未评分")
    func insufficientResultMarksUnscored() throws {
        let result = SpeakingScorer.score(
            reference: "I like red apples",
            recognized: "are look red apple",
            duration: 2.0,
            alternativeTexts: ["I like red apples"]
        )

        let messages = try #require(SpeakingFeedbackPrompt.makeMessages(result: result))
        let user = messages[1].content

        #expect(user.contains("已确认词数：1/4"))
        #expect(user.contains("等级：本次未评分"))
    }

    @Test("目标句为空时拒绝构造提示词")
    func rejectsEmptyReference() {
        let result = SpeakingScorer.score(reference: "  ", recognized: "hello", duration: 1.0)
        #expect(SpeakingFeedbackPrompt.makeMessages(result: result) == nil)
    }
}
