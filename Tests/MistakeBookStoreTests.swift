import Foundation
import SwiftData
import Testing
@testable import EnglishCoach

private final class StoreClock {
    var now: Date

    init(_ now: Date) {
        self.now = now
    }
}

private let reviewCalendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    return calendar
}()

private func makeInMemoryConfiguration() -> ModelConfiguration {
    ModelConfiguration(isStoredInMemoryOnly: true)
}

@MainActor
private func makeStore(now: @escaping () -> Date) throws -> MistakeBookStore {
    let configuration = makeInMemoryConfiguration()
    return MistakeBookStore(
        now: now,
        calendar: reviewCalendar,
        containerProvider: {
            try ModelContainer(
                for: MistakeRecord.self,
                ReviewItem.self,
                configurations: configuration
            )
        }
    )
}

@MainActor
struct MistakeBookStoreTests {
    private let baseDate = reviewCalendar.date(
        from: DateComponents(year: 2026, month: 3, day: 1, hour: 12)
    )!

    private func weakResult() -> SpeakingAssessmentResult {
        SpeakingScorer.score(
            reference: "I like apples",
            recognized: "I like bananas",
            duration: 1.5
        )
    }

    private func unclearOnlyResult() -> SpeakingAssessmentResult {
        SpeakingScorer.score(
            reference: "I like apples",
            recognized: "I like apple",
            duration: 1.5
        )
    }

    @Test("保存口语与讲题记录并按时间倒序读取")
    func savesRecordsAndSortsNewestFirst() throws {
        let clock = StoreClock(baseDate)
        let store = try makeStore(now: { clock.now })

        try store.saveSpeakingResult(weakResult())
        clock.now = clock.now.addingTimeInterval(3600)
        try store.saveHomeworkResult(question: "题目", explanation: "讲解")

        #expect(store.records.count == 2)
        #expect(store.records[0].kind == .homework)
        #expect(store.records[0].questionText == "题目")
        #expect(store.records[1].kind == .speaking)
        #expect(store.records[1].wordDiffs == [
            StoredWordDiff(referenceWord: "apples", outcome: .substituted, heard: "bananas"),
        ])
    }

    @Test("删除记录后薄弱词、观察项与复习项同步更新")
    func deletingRecordUpdatesDerivedData() throws {
        let clock = StoreClock(baseDate)
        let store = try makeStore(now: { clock.now })
        try store.saveSpeakingResult(weakResult())

        #expect(store.weakWords.map(\.word) == ["apples"])
        #expect(store.reviewItems.map(\.wordKey) == ["apples"])
        #expect(store.dueReviewItems().isEmpty)

        let record = try #require(store.records.first)
        try store.delete(record)

        #expect(store.records.isEmpty)
        #expect(store.weakWords.isEmpty)
        #expect(store.observations.isEmpty)
        #expect(store.reviewItems.isEmpty)
    }

    @Test("只有未确认词时不进入薄弱词与复习计划")
    func observationOnlyRecordDoesNotEnterReviewPlan() throws {
        let clock = StoreClock(baseDate)
        let store = try makeStore(now: { clock.now })
        try store.saveSpeakingResult(unclearOnlyResult())

        #expect(store.weakWords.isEmpty)
        #expect(store.reviewItems.isEmpty)
        #expect(store.observations.map(\.word) == ["apples"])
    }

    @Test("示例数据幂等载入并生成待复习与报告")
    func sampleDataLoadsIdempotently() throws {
        let clock = StoreClock(baseDate)
        let store = try makeStore(now: { clock.now })

        #expect(try store.loadSamplesIfNeeded())
        #expect(store.records.count == 4)
        #expect(store.records.contains { $0.kind == .homework })
        #expect(try !store.loadSamplesIfNeeded())
        #expect(store.records.count == 4)

        #expect(store.weakWords.first?.word == "usually")
        #expect(store.weakWords.first?.count == 2)
        #expect(store.observations.map(\.word).sorted() == ["to", "under"])
        #expect(store.reviewItems.map(\.wordKey).sorted() == ["bike", "go", "i", "sleeping", "usually"])
        #expect(store.dueReviewItems().count == 5)
        #expect(store.trendPoints.count == 3)
    }

    @Test("标记已复习按 3 天、7 天顺延并移出今日待复习")
    func markReviewedAdvancesAndLeavesDueList() throws {
        let clock = StoreClock(baseDate)
        let store = try makeStore(now: { clock.now })
        try store.loadSamplesIfNeeded()

        let firstItem = try #require(store.reviewItems.first { $0.wordKey == "usually" })
        #expect(store.dueReviewItems().contains { $0.wordKey == "usually" })

        try store.markReviewed(firstItem)
        let afterFirst = try #require(store.reviewItems.first { $0.wordKey == "usually" })
        #expect(afterFirst.stage == 1)
        #expect(afterFirst.nextReviewDate == reviewCalendar.date(byAdding: .day, value: 3, to: clock.now))
        #expect(!store.dueReviewItems().contains { $0.wordKey == "usually" })

        try store.markReviewed(afterFirst)
        let afterSecond = try #require(store.reviewItems.first { $0.wordKey == "usually" })
        #expect(afterSecond.stage == 2)
        #expect(afterSecond.nextReviewDate == reviewCalendar.date(byAdding: .day, value: 7, to: clock.now))

        try store.markReviewed(afterSecond)
        let afterThird = try #require(store.reviewItems.first { $0.wordKey == "usually" })
        #expect(afterThird.stage == 2)
        #expect(afterThird.nextReviewDate == reviewCalendar.date(byAdding: .day, value: 7, to: clock.now))
    }

    @Test("标记已掌握后移出待复习且再次读错时重置")
    func masteredWordLeavesPlanAndResetsOnRemistake() throws {
        let clock = StoreClock(baseDate)
        let store = try makeStore(now: { clock.now })
        try store.loadSamplesIfNeeded()

        let item = try #require(store.reviewItems.first { $0.wordKey == "usually" })
        try store.markMastered(item)
        let mastered = try #require(store.reviewItems.first { $0.wordKey == "usually" })
        #expect(mastered.isMastered)
        #expect(!store.dueReviewItems().contains { $0.wordKey == "usually" })

        let resetNow = reviewCalendar.date(byAdding: .day, value: 1, to: baseDate)!
        clock.now = resetNow
        let remistake = SpeakingScorer.score(
            reference: "I usually go to school by bike.",
            recognized: "Are you kuru school by bike",
            duration: 3.2
        )
        try store.saveSpeakingResult(remistake)

        let reset = try #require(store.reviewItems.first { $0.wordKey == "usually" })
        #expect(!reset.isMastered)
        #expect(reset.stage == 0)
        #expect(reset.nextReviewDate == reviewCalendar.date(byAdding: .day, value: 1, to: resetNow))
    }

    @Test("持久化容器创建失败时降级为内存容器并提示")
    func degradesToMemoryContainer() throws {
        let configuration = makeInMemoryConfiguration()
        let store = MistakeBookStore(
            now: { [baseDate] in baseDate },
            calendar: reviewCalendar,
            containerProvider: { throw MistakeBookError.saveFailed },
            memoryContainerProvider: {
                try ModelContainer(
                    for: MistakeRecord.self,
                    ReviewItem.self,
                    configurations: configuration
                )
            }
        )

        #expect(store.storageWarning?.contains("仅临时保存") == true)
        try store.saveSpeakingResult(weakResult())
        #expect(store.records.count == 1)
        #expect(store.weakWords.map(\.word) == ["apples"])
    }

    @Test("存储完全不可用时保存抛错且不产生记录")
    func throwsWhenStorageUnavailable() {
        let store = MistakeBookStore(
            now: { [baseDate] in baseDate },
            calendar: reviewCalendar,
            containerProvider: { throw MistakeBookError.saveFailed },
            memoryContainerProvider: { throw MistakeBookError.saveFailed }
        )

        let result = weakResult()
        #expect(store.storageWarning != nil)
        #expect(throws: MistakeBookError.storageUnavailable) {
            try store.saveSpeakingResult(result)
        }
        #expect(throws: MistakeBookError.storageUnavailable) {
            try store.loadSamplesIfNeeded()
        }
        #expect(store.records.isEmpty)
    }
}
