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
private func makeStore(isDemo: Bool = false, now: @escaping () -> Date) throws -> MistakeBookStore {
    let configuration = makeInMemoryConfiguration()
    return MistakeBookStore(
        isDemo: isDemo,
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

    @Test("讲题图片与无图记录可从磁盘重开")
    func questionImagePersistsAcrossReopen() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let configuration = ModelConfiguration(url: root.appendingPathComponent("Mistakes.store"), cloudKitDatabase: .none)
        func openStore() -> MistakeBookStore {
            MistakeBookStore(now: { self.baseDate }, calendar: reviewCalendar, containerProvider: {
                try ModelContainer(for: MistakeRecord.self, ReviewItem.self, configurations: configuration)
            })
        }
        let imageData = Data([0x89, 0x50, 0x4E, 0x47])
        do {
            let store = openStore()
            try store.saveHomeworkResult(question: "带图", explanation: "讲解", questionImageData: imageData)
            try store.saveHomeworkResult(question: "无图", explanation: "讲解")
        }

        let reopened = openStore()
        #expect(reopened.records.count == 2)
        #expect(reopened.records.first { $0.questionText == "带图" }?.questionImageData == imageData)
        #expect(reopened.records.first { $0.questionText == "无图" }?.questionImageData == nil)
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

    @Test("内置题主动保存仍计入个人记录")
    func personalMaterial() throws {
        let store = try makeStore(now: { self.baseDate })
        let demo = try makeStore(isDemo: true, now: { self.baseDate })
        try demo.loadSamplesIfNeeded()
        #expect(Set(demo.records.map(\.id)) == MistakeSampleData.legacyIDs)
        #expect(store.records.isEmpty)
        let sample = try #require(demo.records.first { $0.kind == .homework })
        try store.saveHomeworkResult(question: sample.questionText, explanation: sample.explanationText)
        #expect(store.records.count == 1)
        #expect(!MistakeSampleData.legacyIDs.contains(store.records[0].id))
        #expect(store.weakWords.isEmpty)
    }

    @Test("示例数据幂等载入并生成待复习与报告")
    func sampleDataLoadsIdempotently() throws {
        let clock = StoreClock(baseDate)
        let store = try makeStore(isDemo: true, now: { clock.now })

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
        let store = try makeStore(isDemo: true, now: { clock.now })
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
        let store = try makeStore(isDemo: true, now: { clock.now })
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

extension MistakeBookStoreTests {
    @Test("旧库混合记录迁移失败回滚，重启保留掌握状态，删除不恢复演示词")
    func legacyMigration() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        func openLibrary() throws -> ModelContainer {
            try ModelContainer(for: MistakeRecord.self, ReviewItem.self,
                configurations: ModelConfiguration(url: folder.appendingPathComponent("legacy.store")))
        }
        let old = baseDate.addingTimeInterval(-864000)
        do {
            let legacy = MistakeBookStore(isDemo: true, now: { old }, containerProvider: openLibrary)
            try legacy.loadSamplesIfNeeded()
            let item = try #require(legacy.reviewItems.first { $0.wordKey == "usually" })
            try legacy.markReviewed(item)
            try legacy.markMastered(item)
            let context = ModelContext(try openLibrary())
            let result = SpeakingScorer.score(reference: "I usually go to school by bike.",
                recognized: "Are you kuru school by bike", duration: 3.2)
            context.insert(MistakeRecordFactory.speakingRecord(from: result, createdAt: baseDate))
            try context.save()
        }
        let failed = MistakeBookStore(migrationSave: { _ in throw MistakeBookError.saveFailed },
                                      containerProvider: openLibrary)
        #expect(failed.storageWarning != nil)
        #expect(failed.reviewItems.isEmpty)
        let check = ModelContext(try openLibrary())
        #expect(try check.fetchCount(FetchDescriptor<ReviewItem>()) == 5)
        for pass in 1...2 {
            let personal = MistakeBookStore(calendar: reviewCalendar, containerProvider: openLibrary)
            #expect(personal.storageWarning == nil)
            #expect(personal.records.count == 1)
            #expect(personal.dueReviewItems(now: baseDate).isEmpty)
            let shared = try #require(personal.reviewItems.first { $0.wordKey == "usually" })
            #expect(shared.stage == 1)
            #expect(shared.isMastered)
            #expect(shared.nextReviewDate == baseDate.addingTimeInterval(86400))
            if pass == 2 { try personal.delete(try #require(personal.records.first)) }
        }
        let empty = MistakeBookStore(containerProvider: openLibrary)
        #expect(empty.records.isEmpty)
        #expect(empty.reviewItems.isEmpty)
        #expect(try ModelContext(openLibrary()).fetchCount(FetchDescriptor<MistakeRecord>()) == 4)
    }
}

extension MistakeBookStoreTests {
    @Test("讲题、未评、重复词和删除后建议按保存范围更新")
    func reportScope() throws {
        let store = try makeStore(now: { self.baseDate })
        try store.saveHomeworkResult(question: "Hello", explanation: "你好")
        func summary() -> SavedLearningSummary { SavedLearningSummary(records: store.records) }
        #expect(summary().homeworkCount == 1)
        #expect(summary().speakingCount == 0)
        #expect(summary().suggestion == nil)
        try store.saveSpeakingResult(unclearOnlyResult())
        #expect(summary().suggestion?.contains("安静") == true)
        #expect(summary().points.count < 2)
        try store.saveSpeakingResult(weakResult())
        try store.saveSpeakingResult(weakResult())
        #expect(summary().weakWords.first?.count == 2)
        #expect(summary().suggestion?.contains("apples") == true)
        for record in store.records where record.kind == .speaking { try store.delete(record) }
        #expect(summary().suggestion == nil)
        #expect(summary().points.isEmpty)
    }
}

extension MistakeBookStoreTests {
    @Test("跟读历史按本地日期倒序，保留同秒记录和旧版未评分词")
    func readingHistoryDays() throws {
        var calendar = reviewCalendar
        calendar.timeZone = TimeZone(secondsFromGMT: 28800)!
        let midnight = calendar.startOfDay(for: baseDate)
        func entry(_ offset: TimeInterval) throws -> ReadingHistoryEntry {
            let value = EvaluationSnapshot(date: midnight.addingTimeInterval(offset),
                gradeTitle: nil, isInsufficient: true, confirmedWordCount: 0, referenceWordCount: 2,
                unclearWordCount: 2, isHumanAdjusted: false,
                words: [.init(referenceWord: "go", status: .unclear), .init(referenceWord: "go", status: .unclear)])
            let old = try JSONDecoder().decode(EvaluationSnapshot.self, from: JSONEncoder().encode(value))
            return ReadingHistoryEntry(snapshot: old)
        }
        let days = try ReadingHistoryEntry.days([entry(-1), entry(0), entry(2), entry(2)], calendar: calendar)
        #expect(days.map { $0.entries.count } == [3, 1])
        let first = try #require(days.first?.entries.first)
        #expect(first.date == midnight.addingTimeInterval(2))
        #expect(first.reconstructed && first.sentence == "go go")
        #expect(first.grade == "未评分" && first.correct == 0)
        let demo = try #require(MistakeSampleData.loadRecords())
        let report = SavedLearningSummary(records: demo)
        #expect(report.entries.count == 3)
        #expect(report.entries.allSatisfy { $0.differencesOnly })
        let latest = EvaluationSnapshot(result: weakResult())
        #expect(ReadingHistoryEntry(snapshot: latest).sentence == "I like apples")
    }
}
