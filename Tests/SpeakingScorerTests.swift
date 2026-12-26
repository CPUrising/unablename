import Testing
@testable import EnglishCoach

struct SpeakingScorerTests {
    @Test("准确流利朗读获得满分")
    func exactMatchIdealPaceScoresFullMarks() {
        let sentence = "I usually go to school by bike."
        let result = SpeakingScorer.score(
            reference: sentence,
            recognized: "i usually go to school by bike",
            duration: 3.0
        )

        #expect(result.completeness == 1)
        #expect(result.accuracy == 1)
        #expect(result.fluency == 1)
        #expect(result.totalScore == 100)
        #expect(result.completenessPercent == 100)
        #expect(result.words.allSatisfy { $0.status == .correct })
        #expect(result.extraWords.isEmpty)
    }

    @Test("漏读降低完整度并标出漏读词")
    func deletionLowersCompleteness() {
        let result = SpeakingScorer.score(
            reference: "The cat is sleeping under the tree.",
            recognized: "The cat is under the tree.",
            duration: 3.0
        )

        #expect(abs(result.completeness - 6.0 / 7.0) < 0.0001)
        #expect(abs(result.accuracy - 6.0 / 7.0) < 0.0001)
        #expect(result.fluency == 1)
        #expect(result.totalScore == 89)
        #expect(result.words.contains { $0.referenceWord == "sleeping" && $0.status == .missing })
    }

    @Test("读错词标记为 substituted 并降低准确度")
    func substitutionLowersAccuracy() {
        let result = SpeakingScorer.score(
            reference: "I like apples",
            recognized: "I like apple",
            duration: 1.5
        )

        #expect(result.completeness == 1)
        #expect(abs(result.accuracy - 2.0 / 3.0) < 0.0001)
        #expect(result.totalScore == 87)
        #expect(result.words.last == WordAssessment(id: 2, referenceWord: "apples", status: .substituted(heard: "apple")))
    }

    @Test("多读词计入 extraWords 并降低准确度")
    func insertionIsReportedAsExtraWord() {
        let result = SpeakingScorer.score(
            reference: "I like apples",
            recognized: "I really like apples",
            duration: 2.0
        )

        #expect(result.completeness == 1)
        #expect(abs(result.accuracy - 2.0 / 3.0) < 0.0001)
        #expect(result.insertions == 1)
        #expect(result.extraWords == ["really"])
        #expect(result.totalScore == 87)
    }

    @Test("未识别到任何词时各项得分为零")
    func emptyRecognitionScoresZero() {
        let result = SpeakingScorer.score(
            reference: "I like apples",
            recognized: "   ",
            duration: 5
        )

        #expect(result.completeness == 0)
        #expect(result.accuracy == 0)
        #expect(result.fluency == 0)
        #expect(result.totalScore == 0)
        #expect(result.words.count == 3)
        #expect(result.words.allSatisfy { $0.status == .missing })
        #expect(result.extraWords.isEmpty)
    }

    @Test("语速过慢降低流利度")
    func slowSpeechLowersFluency() {
        let result = SpeakingScorer.score(
            reference: "I like apples",
            recognized: "I like apples",
            duration: 6.0
        )

        #expect(result.completeness == 1)
        #expect(result.accuracy == 1)
        #expect(abs(result.fluency - 0.375) < 0.0001)
        #expect(result.totalScore < 100)
        #expect(result.wordsPerMinute == 30)
    }

    @Test("平均停顿过长进一步降低流利度")
    func longPauseLowersFluency() {
        let result = SpeakingScorer.score(
            reference: "I like apples",
            recognized: "I like apples",
            duration: 1.5,
            averagePauseDuration: 1.5
        )

        #expect(result.completeness == 1)
        #expect(result.accuracy == 1)
        #expect(abs(result.fluency - 0.775) < 0.0001)
        #expect(result.totalScore < 100)
    }

    @Test("参考句为空时返回零分且不崩溃")
    func emptyReferenceScoresZero() {
        let result = SpeakingScorer.score(reference: "  ", recognized: "hello", duration: 1.0)

        #expect(result.totalScore == 0)
        #expect(result.words.isEmpty)
    }
}
