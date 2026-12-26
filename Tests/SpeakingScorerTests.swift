import Testing
@testable import EnglishCoach

struct SpeakingScorerTests {
    @Test("准确流利朗读获得满分与很棒等级")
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
        #expect(result.confirmedWordCount == 7)
        #expect(result.unclearWordCount == 0)
        #expect(result.grade == .great)
        #expect(!result.isInsufficient)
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
        #expect(result.grade == .great)
    }

    @Test("读错词标记为 substituted 并降低准确度")
    func substitutionLowersAccuracy() {
        let result = SpeakingScorer.score(
            reference: "I like apples",
            recognized: "I like bananas",
            duration: 1.5
        )

        #expect(result.completeness == 1)
        #expect(abs(result.accuracy - 2.0 / 3.0) < 0.0001)
        #expect(result.totalScore == 87)
        #expect(result.words.last == WordAssessment(id: 2, referenceWord: "apples", status: .substituted(heard: "bananas")))
        #expect(result.grade == .great)
    }

    @Test("发音相近的替换降级为未确认且不计错")
    func similarSubstitutionIsUnclearAndNotPenalized() {
        let result = SpeakingScorer.score(
            reference: "I like apples",
            recognized: "I like apple",
            duration: 1.5
        )

        #expect(result.words.last?.status == .unclear(heard: "apple"))
        #expect(result.substitutions == 0)
        #expect(result.unclearWordCount == 1)
        #expect(result.confirmedWordCount == 2)
        #expect(result.completeness == 1)
        #expect(result.accuracy == 1)
        #expect(result.totalScore == 100)
        #expect(result.grade == .great)
    }

    @Test("多候选命中后仅按已确认词计分")
    func multiCandidateRecognitionScoresOnlyConfirmedWords() {
        let result = SpeakingScorer.score(
            reference: "I usually go to school by bike.",
            recognized: "Are you kuru school by bike",
            duration: 3.2,
            alternativeTexts: ["I usually go to school by bike."]
        )

        #expect(result.words.map(\.status) == [
            .missing,
            .unclear(heard: "are"),
            .unclear(heard: "you"),
            .unclear(heard: "kuru"),
            .correct,
            .correct,
            .correct,
        ])
        #expect(result.confirmedWordCount == 4)
        #expect(result.unclearWordCount == 3)
        #expect(result.confirmedCorrectCount == 3)
        #expect(result.substitutions == 0)
        #expect(result.deletions == 1)
        #expect(abs(result.completeness - 0.75) < 0.0001)
        #expect(abs(result.accuracy - 0.75) < 0.0001)
        #expect(result.totalScore == 80)
        #expect(result.grade == .good)
        #expect(!result.isInsufficient)
    }

    @Test("已确认词不足目标句一半时不评分")
    func insufficientConfirmedWordsHasNoGrade() {
        let result = SpeakingScorer.score(
            reference: "I like red apples",
            recognized: "are look red apple",
            duration: 2.0,
            alternativeTexts: ["I like red apples"]
        )

        #expect(result.confirmedWordCount == 1)
        #expect(result.unclearWordCount == 3)
        #expect(result.isInsufficient)
        #expect(result.grade == nil)
        #expect(result.totalScore == 0)
        #expect(result.completeness == 0)
        #expect(result.accuracy == 0)
        #expect(result.fluency == 0)
    }

    @Test("已确认词为 0 时不评分")
    func zeroConfirmedWordsHasNoGrade() {
        let result = SpeakingScorer.score(
            reference: "I like apples",
            recognized: "are look apple",
            duration: 1.5,
            alternativeTexts: ["I like apples"]
        )

        #expect(result.confirmedWordCount == 0)
        #expect(result.unclearWordCount == 3)
        #expect(result.isInsufficient)
        #expect(result.grade == nil)
        #expect(result.totalScore == 0)
    }

    @Test("等级按内部总分阈值换算")
    func gradeThresholds() {
        func makeResult(totalScore: Int) -> SpeakingAssessmentResult {
            SpeakingAssessmentResult(
                referenceText: "I like apples",
                recognizedText: "I like apples",
                referenceWordCount: 3,
                recognizedWordCount: 3,
                duration: 1.5,
                averagePauseDuration: nil,
                completeness: 1,
                accuracy: 1,
                fluency: 1,
                totalScore: totalScore,
                words: [
                    WordAssessment(id: 0, referenceWord: "i", status: .correct),
                    WordAssessment(id: 1, referenceWord: "like", status: .correct),
                    WordAssessment(id: 2, referenceWord: "apples", status: .correct),
                ],
                extraWords: [],
                substitutions: 0,
                deletions: 0,
                insertions: 0,
                wordsPerMinute: 120
            )
        }

        #expect(makeResult(totalScore: 85).grade == .great)
        #expect(makeResult(totalScore: 84).grade == .good)
        #expect(makeResult(totalScore: 60).grade == .good)
        #expect(makeResult(totalScore: 59).grade == .needsWork)
        #expect(SpeakingGrade.great.title == "很棒")
        #expect(SpeakingGrade.good.title == "不错")
        #expect(SpeakingGrade.needsWork.title == "待加强")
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

    @Test("参考句为空时返回零分且不评分")
    func emptyReferenceScoresZero() {
        let result = SpeakingScorer.score(reference: "  ", recognized: "hello", duration: 1.0)

        #expect(result.totalScore == 0)
        #expect(result.words.isEmpty)
        #expect(result.isInsufficient)
        #expect(result.grade == nil)
    }
}
