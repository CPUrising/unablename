import Foundation
import Observation
import SwiftData

@MainActor
protocol MistakeBookSaving {
    func saveSpeakingResult(_ result: SpeakingAssessmentResult) throws
    func saveHomeworkResult(question: String, explanation: String) throws
}

enum MistakeBookError: LocalizedError, Equatable {
    case storageUnavailable
    case saveFailed
    case sampleDecodeFailed

    var errorDescription: String? {
        switch self {
        case .storageUnavailable:
            "本地存储不可用，暂时无法保存错题。"
        case .saveFailed:
            "保存到错题本失败，请重试。"
        case .sampleDecodeFailed:
            "示例数据加载失败，请稍后重试。"
        }
    }
}

@MainActor
@Observable
final class MistakeBookStore: MistakeBookSaving {
    private(set) var records: [MistakeRecord] = []
    private(set) var reviewItems: [ReviewItem] = []
    private(set) var storageWarning: String?

    private let context: ModelContext?
    private let now: () -> Date
    private let calendar: Calendar

    init(
        now: @escaping () -> Date = { Date() },
        calendar: Calendar = .current,
        containerProvider: @escaping () throws -> ModelContainer = {
            try ModelContainer(for: MistakeRecord.self, ReviewItem.self)
        },
        memoryContainerProvider: @escaping () throws -> ModelContainer = {
            try ModelContainer(
                for: MistakeRecord.self,
                ReviewItem.self,
                configurations: ModelConfiguration(isStoredInMemoryOnly: true)
            )
        }
    ) {
        self.now = now
        self.calendar = calendar
        do {
            let container = try containerProvider()
            self.context = ModelContext(container)
            self.storageWarning = nil
        } catch {
            if let memory = try? memoryContainerProvider() {
                self.context = ModelContext(memory)
                self.storageWarning = "本地存储不可用，本次记录仅临时保存。"
            } else {
                self.context = nil
                self.storageWarning = "本地存储不可用，暂时无法保存错题。"
            }
        }
        reload()
    }

    var weakWords: [WeakWordStat] {
        MistakeReportBuilder.weakWords(from: records)
    }

    var observations: [WeakWordStat] {
        MistakeReportBuilder.observations(from: records)
    }

    var trendPoints: [TrendPoint] {
        MistakeReportBuilder.trendPoints(from: records)
    }

    func dueReviewItems(now date: Date? = nil) -> [ReviewItem] {
        ReviewScheduler.dueItems(from: reviewItems, now: date ?? now())
    }

    func targetSentences(for word: String) -> [String] {
        MistakeReportBuilder.targetSentences(forWord: word, from: records)
    }

    func saveSpeakingResult(_ result: SpeakingAssessmentResult) throws {
        let record = MistakeRecordFactory.speakingRecord(from: result, createdAt: now())
        try insertAndSync(records: [record], resetMasteredFor: weakKeys(of: [record]))
    }

    func saveHomeworkResult(question: String, explanation: String) throws {
        let record = MistakeRecordFactory.homeworkRecord(
            question: question,
            explanation: explanation,
            createdAt: now()
        )
        try insertAndSync(records: [record], resetMasteredFor: [])
    }

    func delete(_ record: MistakeRecord) throws {
        guard let context else { throw MistakeBookError.storageUnavailable }
        let remaining = records.filter { $0.id != record.id }
        context.delete(record)
        do {
            try syncReviewItems(allRecords: remaining, resetMasteredFor: [], context: context)
            try context.save()
        } catch {
            context.rollback()
            reload()
            throw MistakeBookError.saveFailed
        }
        reload()
    }

    /// 载入内置示例记录；以固定 id 判定幂等，返回是否新载入了记录。
    @discardableResult
    func loadSamplesIfNeeded() throws -> Bool {
        guard context != nil else { throw MistakeBookError.storageUnavailable }
        guard let sampleRecords = MistakeSampleData.loadRecords(now: now()) else {
            throw MistakeBookError.sampleDecodeFailed
        }
        let existingIDs = Set(records.map(\.id))
        let newRecords = sampleRecords.filter { !existingIDs.contains($0.id) }
        guard !newRecords.isEmpty else { return false }
        try insertAndSync(records: newRecords, resetMasteredFor: weakKeys(of: newRecords))
        return true
    }

    func markReviewed(_ item: ReviewItem) throws {
        guard let context else { throw MistakeBookError.storageUnavailable }
        let result = ReviewScheduler.nextAfterReview(stage: item.stage, now: now(), calendar: calendar)
        item.stage = result.stage
        item.nextReviewDate = result.nextReviewDate
        do {
            try context.save()
        } catch {
            context.rollback()
            reload()
            throw MistakeBookError.saveFailed
        }
        reload()
    }

    func markMastered(_ item: ReviewItem) throws {
        guard let context else { throw MistakeBookError.storageUnavailable }
        item.isMastered = true
        do {
            try context.save()
        } catch {
            context.rollback()
            reload()
            throw MistakeBookError.saveFailed
        }
        reload()
    }

    // MARK: - Private

    private func weakKeys(of records: [MistakeRecord]) -> Set<String> {
        Set(MistakeReportBuilder.weakWords(from: records).map { $0.word.lowercased() })
    }

    private func insertAndSync(records newRecords: [MistakeRecord], resetMasteredFor resetKeys: Set<String>) throws {
        guard let context else { throw MistakeBookError.storageUnavailable }
        newRecords.forEach { context.insert($0) }
        do {
            let allRecords = records + newRecords
            try syncReviewItems(allRecords: allRecords, resetMasteredFor: resetKeys, context: context)
            try context.save()
        } catch {
            context.rollback()
            reload()
            throw MistakeBookError.saveFailed
        }
        reload()
    }

    private func syncReviewItems(
        allRecords: [MistakeRecord],
        resetMasteredFor resetKeys: Set<String>,
        context: ModelContext
    ) throws {
        let existingItems = try context.fetch(FetchDescriptor<ReviewItem>())
        let aggregates = MistakeReportBuilder.weakWordAggregates(from: allRecords)
        let aggregateKeys = Set(aggregates.map { $0.word.lowercased() })
        let currentDate = now()

        for item in existingItems where !aggregateKeys.contains(item.wordKey) {
            context.delete(item)
        }

        var itemsByKey = Dictionary(uniqueKeysWithValues: existingItems.map { ($0.wordKey, $0) })
        for aggregate in aggregates {
            let key = aggregate.word.lowercased()
            if let item = itemsByKey[key] {
                item.displayWord = aggregate.word
                if item.isMastered, resetKeys.contains(key) {
                    let reset = ReviewScheduler.resetForRemistake(now: currentDate, calendar: calendar)
                    item.isMastered = false
                    item.stage = reset.stage
                    item.createdAt = currentDate
                    item.nextReviewDate = reset.nextReviewDate
                }
            } else {
                let item = ReviewItem(
                    wordKey: key,
                    displayWord: aggregate.word,
                    createdAt: aggregate.firstDate,
                    nextReviewDate: ReviewScheduler.initialNextReviewDate(
                        from: aggregate.firstDate,
                        calendar: calendar
                    ),
                    stage: 0,
                    isMastered: false
                )
                context.insert(item)
                itemsByKey[key] = item
            }
        }
    }

    private func reload() {
        guard let context else {
            records = []
            reviewItems = []
            return
        }
        let recordDescriptor = FetchDescriptor<MistakeRecord>(
            sortBy: [SortDescriptor(\MistakeRecord.createdAt, order: .reverse)]
        )
        let reviewDescriptor = FetchDescriptor<ReviewItem>(
            sortBy: [SortDescriptor(\ReviewItem.nextReviewDate, order: .forward)]
        )
        records = (try? context.fetch(recordDescriptor)) ?? []
        reviewItems = (try? context.fetch(reviewDescriptor)) ?? []
    }
}
