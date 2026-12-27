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
        #expect(DailyReading.group(summary.points).reduce(0) { $0 + $1.total } == 16)
        #expect(summary.weakWords.isEmpty)
        #expect(SavedLearningSummary.ReadingPoint(id: UUID(), date: .now, correct: 5, total: 4) == nil)
    }
}

extension MistakeReportBuilderTests {
    @Test("本地日期汇总按词数加权，跨年不补空白日期")
    func dailyReadings() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 28800))
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 31)))
        func point(_ hour: Int, _ correct: Int, _ total: Int) throws -> SavedLearningSummary.ReadingPoint {
            try #require(SavedLearningSummary.ReadingPoint(id: UUID(),
                date: start.addingTimeInterval(Double(hour * 3600)), correct: correct, total: total))
        }
        let days = try DailyReading.group([point(48, 2, 2), point(23, 1, 1), point(0, 1, 7)], calendar: calendar)
        #expect(days.map(\.date) == [start, start.addingTimeInterval(172800)])
        #expect(days.map(\.correctShare) == [0.25, 1])
        #expect(DailyReading.group([]).isEmpty)
    }
}

extension MistakeReportBuilderTests {
    @Test func recentWordPeriods() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 28800))
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 1, day: 2, hour: 15)))
        let today = calendar.startOfDay(for: now)
        let readings = [0, 2, 3, 6, 7, 29, 30].map { ago in
            EvaluationSnapshot(date: today.addingTimeInterval(-Double(ago) * 86400),
                gradeTitle: ago == 0 ? nil : "不错", isInsufficient: ago == 0,
                confirmedWordCount: 1, referenceWordCount: 2, unclearWordCount: 1,
                isHumanAdjusted: false, words: [.init(referenceWord: "go", status: .missing),
                                               .init(referenceWord: "hi", status: .unclear)])
        }
        for (period, expected) in [(WeakWordPeriod.three, 2), (.week, 4), (.month, 6)] {
            let range = period.dates(through: now, calendar: calendar)
            let report = SavedLearningSummary(homework: 5, readings: readings, wordDates: range)
            #expect(!range.contains(today.addingTimeInterval(86400)))
            let days = DailyReading.group(report.points, within: range, calendar: calendar)
            #expect(days.count == expected - 1)
            #expect(days.allSatisfy { range.contains($0.date) })
            #expect(report.periodCount == expected)
            #expect(report.weakWords.first?.count == expected - 1)
            #expect(report.observations.first?.count == expected)
            #expect(report.points.count == 6 && report.speakingCount == 7 && report.homeworkCount == 5)
        }
        let empty = SavedLearningSummary(homework: 0, readings: readings, wordDates: now..<now)
        #expect(DailyReading.group(empty.points, within: now..<now).isEmpty)
        #expect(empty.periodCount == 0 && empty.suggestion == nil)
    }
}
