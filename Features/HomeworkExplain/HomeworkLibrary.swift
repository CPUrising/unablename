import Foundation
import Observation
import SwiftData

@Model
final class HomeworkEntry {
    @Attribute(.unique) var id: UUID
    var question: String
    var sampleID: String?
    var submitted: Date
    var category: String?
    var manuallyClassified: Bool?

    var kind: HomeworkKind {
        category.flatMap(HomeworkKind.init(rawValue:)) ?? HomeworkKind.suggest(question)
    }

    var manualKind: HomeworkKind? { manuallyClassified == true ? kind : nil }

    func classify(_ choice: HomeworkKind?) {
        category = (choice ?? HomeworkKind.suggest(question)).rawValue
        manuallyClassified = choice != nil
    }

    init(question: String, sampleID: String? = nil, submitted: Date = .now) {
        id = UUID()
        self.question = question
        self.sampleID = sampleID
        self.submitted = submitted
    }
}

@Model
final class HomeworkInitialization {
    var initializedAt: Date
    init() { initializedAt = .now }
}

@MainActor @Observable
final class HomeworkLibrary {
    private(set) var entries: [HomeworkEntry] = []
    private(set) var warning: String?
    private var context: ModelContext?
    private let commit: (ModelContext) throws -> Void

    nonisolated static func container(configuration: ModelConfiguration) throws -> ModelContainer {
        try ModelContainer(for: HomeworkEntry.self, HomeworkInitialization.self, configurations: configuration)
    }

    init(provider: () throws -> ModelContainer = {
        try HomeworkLibrary.container(configuration: ModelConfiguration("HomeworkLibrary", cloudKitDatabase: .none))
    }, commit: @escaping (ModelContext) throws -> Void = { try $0.save() }) {
        self.commit = commit
        do {
            let db = ModelContext(try provider())
            db.autosaveEnabled = false
            if try db.fetchCount(FetchDescriptor<HomeworkInitialization>()) == 0 {
                db.insert(HomeworkInitialization())
                for (index, sample) in HomeworkSamples.all.enumerated() {
                    db.insert(HomeworkEntry(question: sample.title, sampleID: sample.id,
                                            submitted: Date(timeIntervalSince1970: -Double(index))))
                }
                try db.save()
            }
            entries = try Self.fetch(db)
            context = db
        } catch {
            context = nil
            warning = "题库暂时不可用，仍可拍照或从相册选题讲解。"
        }
    }

    private static func fetch(_ db: ModelContext) throws -> [HomeworkEntry] {
        try db.fetch(FetchDescriptor<HomeworkEntry>(sortBy: [SortDescriptor(\.submitted, order: .reverse)]))
    }

    private func persist(_ db: ModelContext) -> Bool {
        do {
            try commit(db)
            warning = nil
            return true
        } catch {
            db.rollback()
            // 同一事件内的属性变更在回滚后仍可能留在观察对象上，重新读取已提交状态。
            let clean = ModelContext(db.container)
            clean.autosaveEnabled = false
            do {
                entries = try Self.fetch(clean)
                context = clean
                warning = "未能更新题库，请稍后重试。"
            } catch {
                context = nil
                entries = []
                warning = "题库暂时不可用，请稍后重试。"
            }
            return false
        }
    }

    func delete(id: UUID) {
        guard let context, let index = entries.firstIndex(where: { $0.id == id }) else { return }
        context.delete(entries[index])
        if persist(context) { entries.remove(at: index) }
    }

    func reclassify(id: UUID, as choice: HomeworkKind?) {
        guard let context, let entry = entries.first(where: { $0.id == id }) else { return }
        entry.classify(choice)
        _ = persist(context)
    }

    enum Choice: Equatable {
        case unchanged
        case automatic
        case manual(HomeworkKind)
    }

    @discardableResult
    func submit(_ text: String, editing id: UUID? = nil, choice: Choice = .unchanged) -> UUID? {
        let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let context, !question.isEmpty else { return nil }
        let original = entries.first { $0.id == id }
        let match = entries.first { $0.sampleID == nil && $0.question == question }
        let entry = match ?? original ?? HomeworkEntry(question: question)
        let remaining = entries.filter { $0 !== entry && $0 !== original }
        let manual: HomeworkKind?
        switch choice {
        case .manual(let selected): manual = selected
        case .automatic: manual = nil
        case .unchanged: manual = match?.manualKind ?? original?.manualKind
        }
        if match == nil && original == nil { context.insert(entry) }
        if let original, original !== entry { context.delete(original) }
        entry.question = question
        entry.sampleID = nil
        entry.classify(manual)
        entry.submitted = .now
        guard persist(context) else { return nil }
        entries = [entry] + remaining
        return entry.id
    }
}
