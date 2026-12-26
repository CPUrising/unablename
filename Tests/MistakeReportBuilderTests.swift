import Foundation
import Testing
@testable import EnglishCoach

struct MistakeReportBuilderTests {
    private func makeSpeakingRecord(
        createdAt: Date,
        target: String,
        isScored: Bool = true,
        totalScore: Int = 80,
        diffs: [StoredWordDiff]
    ) -> MistakeRecord {
        MistakeRecord(
            id: UUID(),
            kindRaw: MistakeRecordKind.speaking.rawValue,
            createdAt: createdAt,
            targetSentence: target,
            recognizedText: "recognized",
            isScored: isScored,
            gradeTitle: isScored ? "不错" : "",
            totalScore: totalScore,
            confirmedWordCount: 5,
            referenceWordCount: 6,
            confirmedCorrectCount: 3,
            wordDiffsJSON: StoredWordDiff.encodeList(diffs),
            questionText: "",
            explanationText: ""
        )
    }

    private func makeHomeworkRecord(createdAt: Date) -> MistakeRecord {
        MistakeRecordFactory.homeworkRecord(question: "题目", explanation: "讲解", createdAt: createdAt)
    }

    @Test("薄弱词只统计读错与漏读并按次数降序")
    func weakWordsAggregateSubstitutedAndMissing() {
        let t0 = Date(timeIntervalSince1970: 100)
        let t1 = Date(timeIntervalSince1970: 200)
        let records = [
            makeSpeakingRecord(
                createdAt: t0,
                target: "I usually go to school",
                diffs: [
                    StoredWordDiff(referenceWord: "usually", outcome: .substituted, heard: "are"),
                    StoredWordDiff(referenceWord: "go", outcome: .missing),
                    StoredWordDiff(referenceWord: "to", outcome: .unclear, heard: "kuru"),
                ]
            ),
            makeSpeakingRecord(
                createdAt: t1,
                target: "I usually go to school",
                diffs: [
                    StoredWordDiff(referenceWord: "usually", outcome: .substituted, heard: "you"),
                    StoredWordDiff(referenceWord: "bike", outcome: .missing),
                ]
            ),
        ]

        let weakWords = MistakeReportBuilder.weakWords(from: records)

        #expect(weakWords.map(\.word) == ["usually", "bike", "go"])
        #expect(weakWords.map(\.count) == [2, 1, 1])
    }

    @Test("未确认词只进入观察项")
    func observationsExcludeUnclearFromWeakWords() {
        let records = [
            makeSpeakingRecord(
                createdAt: Date(timeIntervalSince1970: 100),
                target: "I like apples",
                diffs: [
                    StoredWordDiff(referenceWord: "to", outcome: .unclear, heard: "kuru"),
                    StoredWordDiff(referenceWord: "go", outcome: .substituted, heard: "you"),
                ]
            ),
        ]

        #expect(MistakeReportBuilder.weakWords(from: records).map(\.word) == ["go"])
        let observations = MistakeReportBuilder.observations(from: records)
        #expect(observations.map(\.word) == ["to"])
        #expect(observations.first?.count == 1)
    }

    @Test("趋势点只包含已评分口语记录并按时间升序")
    func trendPointsFilterAndSort() {
        let t0 = Date(timeIntervalSince1970: 100)
        let t1 = Date(timeIntervalSince1970: 200)
        let t2 = Date(timeIntervalSince1970: 300)
        let records = [
            makeSpeakingRecord(createdAt: t2, target: "B", isScored: true, totalScore: 90, diffs: []),
            makeSpeakingRecord(createdAt: t0, target: "A", isScored: true, totalScore: 70, diffs: []),
            makeSpeakingRecord(createdAt: t1, target: "C", isScored: false, totalScore: 0, diffs: []),
            makeHomeworkRecord(createdAt: t1),
        ]

        let points = MistakeReportBuilder.trendPoints(from: records)

        #expect(points.map(\.date) == [t0, t2])
        #expect(points.map(\.totalScore) == [70, 90])
    }

    @Test("薄弱词所属目标句去重并排除未确认词")
    func targetSentencesForWord() {
        let records = [
            makeSpeakingRecord(
                createdAt: Date(timeIntervalSince1970: 100),
                target: "I usually go to school",
                diffs: [StoredWordDiff(referenceWord: "usually", outcome: .substituted, heard: "are")]
            ),
            makeSpeakingRecord(
                createdAt: Date(timeIntervalSince1970: 200),
                target: "I usually go to school",
                diffs: [StoredWordDiff(referenceWord: "usually", outcome: .missing)]
            ),
            makeSpeakingRecord(
                createdAt: Date(timeIntervalSince1970: 300),
                target: "The cat is sleeping",
                diffs: [StoredWordDiff(referenceWord: "usually", outcome: .unclear, heard: "you")]
            ),
        ]

        let sentences = MistakeReportBuilder.targetSentences(forWord: "usually", from: records)

        #expect(sentences == ["I usually go to school"])
    }

    @Test("无记录时聚合结果为空")
    func emptyRecordsProduceEmptyReport() {
        #expect(MistakeReportBuilder.weakWords(from: []).isEmpty)
        #expect(MistakeReportBuilder.observations(from: []).isEmpty)
        #expect(MistakeReportBuilder.trendPoints(from: []).isEmpty)
    }
}

extension MistakeReportBuilderTests {
    @Test("读对占比按原句总词数计算，排除未评分和无效数据")
    func readingShare() {
        func snapshot(_ total: Int, _ correct: Int, scored: Bool = true) -> EvaluationSnapshot {
            let words = (0..<total).map { i in
                EvaluationWordSnapshot(referenceWord: "word", status: i < correct ? .correct : .unclear)
            }
            return EvaluationSnapshot(gradeTitle: scored ? "不错" : nil, isInsufficient: !scored,
                confirmedWordCount: correct, referenceWordCount: total, unclearWordCount: total - correct,
                isHumanAdjusted: false, words: words)
        }
        let summary = SavedLearningSummary(homework: 0, readings: [
            snapshot(4, 3), snapshot(8, 6), snapshot(4, 4), snapshot(0, 0), snapshot(4, 1, scored: false)
        ])
        #expect(summary.points.map(\.correctShare).sorted() == [0.75, 0.75, 1.0])
        #expect(summary.speakingCount == 5)
        #expect(summary.weakWords.isEmpty)
        #expect(SavedLearningSummary.ReadingPoint(id: UUID(), date: .now, correct: 5, total: 4) == nil)
    }
}
