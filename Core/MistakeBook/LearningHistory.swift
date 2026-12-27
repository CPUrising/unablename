import Foundation
import Observation
import SwiftData

/// 自定义句沿用素材库的历史。这里只保存内置句评测和成功讲题的请求标识。
@Model
final class LearningEvent {
    @Attribute(.unique) var id: UUID
    var date: Date
    var reading: Data?

    init(id: UUID, date: Date, reading: Data?) {
        self.id = id
        self.date = date
        self.reading = reading
    }
}

@MainActor
@Observable
final class LearningHistory {
    let samples: CustomSampleStore
    private var events: [LearningEvent] = []
    private let commit: (ModelContext) throws -> Void
    private let context: ModelContext?
    private(set) var warning: String?

    init(samples: CustomSampleStore, configuration: ModelConfiguration = ModelConfiguration("LearningHistory"),
         commit: @escaping (ModelContext) throws -> Void = { try $0.save() }) {
        self.commit = commit
        self.samples = samples
        do {
            let container = try ModelContainer(for: LearningEvent.self, configurations: configuration)
            let context = ModelContext(container)
            let loaded = try context.fetch(FetchDescriptor<LearningEvent>())
            self.context = context
            events = loaded
        } catch {
            context = nil
            warning = "本机学习记录暂时无法读取，报告可能不完整。"
        }
    }

    func recordReading(_ snapshot: EvaluationSnapshot) throws {
        try save(id: snapshot.id, date: snapshot.date, reading: JSONEncoder().encode(snapshot))
    }

    func recordHomework(id: UUID) throws {
        try save(id: id, date: Date(), reading: nil)
    }

    private func save(id: UUID, date: Date, reading: Data?) throws {
        guard let context else { throw MistakeBookError.storageUnavailable }
        let existing = events.first { $0.id == id }
        let event = existing ?? LearningEvent(id: id, date: date, reading: reading)
        if existing == nil { context.insert(event) }
        event.date = date
        event.reading = reading
        do {
            try commit(context)
            if existing == nil { events.append(event) }
        } catch {
            context.rollback()
            throw error
        }
    }

    var latestReadingDates: [String: Date] {
        var dates: [String: Date] = [:]
        let decoder = JSONDecoder()
        for event in events {
            guard let data = event.reading,
                  let key = (try? decoder.decode(EvaluationSnapshot.self, from: data))?.sampleKey else { continue }
            dates[key] = max(dates[key] ?? .distantPast, event.date)
        }
        return dates
    }

    var report: SavedLearningSummary { report(wordDates: nil) }

    func report(wordDates: Range<Date>?) -> SavedLearningSummary {
        var readings: [UUID: EvaluationSnapshot] = [:]
        var homework = 0
        for event in events {
            guard let data = event.reading else { homework += 1; continue }
            if let snapshot = try? JSONDecoder().decode(EvaluationSnapshot.self, from: data) {
                readings[snapshot.id] = snapshot
            }
        }
        for sample in samples.records {
            for var snapshot in sample.evaluationHistory {
                if snapshot.targetSentence == nil { snapshot.targetSentence = sample.confirmedText }
                readings[snapshot.id] = snapshot
            }
        }
        return SavedLearningSummary(homework: homework, readings: Array(readings.values), wordDates: wordDates)
    }
}
