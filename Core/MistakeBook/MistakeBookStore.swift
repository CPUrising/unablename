import Foundation
import Observation
import SwiftData

@MainActor
protocol MistakeBookSaving {
    func saveSpeakingResult(_ result: SpeakingAssessmentResult, sample: SpeakingSample?) throws
    func saveHomeworkResult(
        question: String,
        explanation: String,
        questionImageData: Data?,
        entryID: UUID?
    ) throws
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

    private let folders: LearningFolderStore?
    let isDemo: Bool
    private var context: ModelContext?
    private let now: () -> Date
    private let calendar: Calendar

    init(
        folders: LearningFolderStore? = nil,
        isDemo: Bool = false,
        migrationSave: @escaping (ModelContext) throws -> Void = { try $0.save() },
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
        self.folders = folders
        self.isDemo = isDemo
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
        reload(migrationSave: migrationSave)
    }

    static func demo() -> MistakeBookStore {
        MistakeBookStore(isDemo: true, containerProvider: {
            try ModelContainer(for: MistakeRecord.self, ReviewItem.self,
                               configurations: ModelConfiguration("MistakeDemo"))
        })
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

    func saveSpeakingResult(_ result: SpeakingAssessmentResult, sample: SpeakingSample? = nil) throws {
        let record = MistakeRecordFactory.speakingRecord(from: result, createdAt: now())
        if let sample {
            let key = MaterialKey.reading(sample.id)
            record.sourceID = sample.id
            record.sourceTitle = folders?.tree.titles[key] ?? sample.defaultTitle
            if folders?.available == true { record.sourcePath = folders?.tree.title(for: key) }
        }
        try insertAndSync(records: [record], resetMasteredFor: weakKeys(of: [record]))
    }

    func saveHomeworkResult(
        question: String,
        explanation: String,
        questionImageData: Data? = nil,
        entryID: UUID? = nil
    ) throws {
        let record = MistakeRecordFactory.homeworkRecord(
            question: question,
            explanation: explanation,
            questionImageData: questionImageData,
            createdAt: now()
        )
        if let entryID {
            let key = MaterialKey.homework(entryID)
            record.sourceID = entryID.uuidString
            record.sourceTitle = folders?.tree.titles[key] ?? question
            if folders?.available == true { record.sourcePath = folders?.tree.title(for: key) }
        }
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
        guard isDemo else { throw MistakeBookError.saveFailed }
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
                if item.displayWord != aggregate.word { item.displayWord = aggregate.word }
                if item.createdAt < aggregate.firstDate {
                    item.createdAt = aggregate.firstDate
                    let earliest = ReviewScheduler.initialNextReviewDate(from: aggregate.firstDate, calendar: calendar)
                    item.nextReviewDate = max(item.nextReviewDate, earliest)
                }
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

    private func reload(migrationSave: ((ModelContext) throws -> Void)? = nil) {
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
        do {
            let fetched = try context.fetch(recordDescriptor)
            let visible = isDemo ? fetched : fetched.filter { !MistakeSampleData.legacyIDs.contains($0.id) }
            if let migrationSave, visible.count != fetched.count {
                try syncReviewItems(allRecords: visible, resetMasteredFor: [], context: context)
                if context.hasChanges { try migrationSave(context) }
            }
            reviewItems = try context.fetch(reviewDescriptor)
            records = visible
        } catch {
            context.rollback()
            self.context = nil
            records = []
            reviewItems = []
            storageWarning = "无法读取错题和复习计划，请重新打开应用。"
        }
    }
}
