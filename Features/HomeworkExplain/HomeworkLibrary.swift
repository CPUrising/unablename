import Foundation
import UIKit
import Observation
import SwiftData

struct ExplanationVersion: Codable, Identifiable, Equatable {
    let id: UUID
    let completedAt: Date
    let question: String
    let usedImage: Bool
    let text: String

    var mode: String { usedImage ? "图文讲解" : "文字讲解" }
}

@Model
final class HomeworkEntry {
    @Attribute(.unique) var id: UUID
    var question: String
    var sampleID: String?
    @Attribute(.externalStorage) var worksheetImage: Data?
    @Attribute(.externalStorage) var explanationData: Data?
    // 与题目合并同一次提交，保留历次来源以供错题追溯。
    var mergedSourceIDs: [UUID]?
    var separateImage: Bool?
    var submitted: Date

    func versions() throws -> [ExplanationVersion] {
        guard let explanationData else { return [] }
        return try JSONDecoder().decode([ExplanationVersion].self, from: explanationData)
    }

    func combine(_ incoming: [ExplanationVersion]) throws {
        guard !incoming.isEmpty else { return }
        var ids = Set<UUID>()
        let all = try (incoming + versions()).filter { ids.insert($0.id).inserted }
            .sorted { $0.completedAt > $1.completedAt }
        explanationData = try JSONEncoder().encode(all)
    }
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
    var importedWorksheet: String?
    var initializedAt: Date
    init() { initializedAt = .now }
}

@MainActor @Observable
final class HomeworkLibrary {
    private(set) var entries: [HomeworkEntry] = []
    private(set) var warning: String?
    private var context: ModelContext?
    var available: Bool { context != nil }
    private let folders: LearningFolderStore?
    private let commit: (ModelContext) throws -> Void

    nonisolated static func container(configuration: ModelConfiguration) throws -> ModelContainer {
        try ModelContainer(for: HomeworkEntry.self, HomeworkInitialization.self, configurations: configuration)
    }

    init(folders: LearningFolderStore? = nil, provider: () throws -> ModelContainer = {
        try HomeworkLibrary.container(configuration: ModelConfiguration("HomeworkLibrary", cloudKitDatabase: .none))
    }, commit: @escaping (ModelContext) throws -> Void = { try $0.save() }) {
        self.folders = folders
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
            folders?.synchronize { $0.reconcile(homework: Set(entries.map(\.id))) }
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

    @discardableResult
    func delete(id: UUID) -> Bool {
        guard let context, let index = entries.firstIndex(where: { $0.id == id }) else { return false }
        context.delete(entries[index])
        if persist(context) {
            entries.remove(at: index)
            folders?.synchronize { $0.reconcile(homework: Set(entries.map(\.id))) }
            return true
        }
        return false
    }

    func reclassify(id: UUID, as choice: HomeworkKind?) {
        guard let context, let entry = entries.first(where: { $0.id == id }) else { return }
        entry.classify(choice)
        _ = persist(context)
    }

    func saveVersion(_ version: ExplanationVersion, for id: UUID) -> Bool {
        guard let context, let entry = entries.first(where: { $0.id == id }),
              entry.question == version.question,
              !version.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        do {
            if try entry.versions().contains(where: { $0.id == version.id }) { return true }
            try entry.combine([version])
            return persist(context)
        } catch {
            warning = "无法读取之前的讲解，已保留原始记录。"
            return false
        }
    }

    enum Choice: Equatable {
        case unchanged
        case automatic
        case manual(HomeworkKind)
    }

    private(set) var placementError: String?

    func place(_ id: UUID, in folder: UUID?) {
        do {
            guard let folders else { throw FolderIssue.unavailable }
            try folders.update { try $0.assign(.homework(id), to: folder) }
            placementError = nil
        } catch {
            placementError = error.localizedDescription
        }
    }

    func matchingText(_ text: String, editing id: UUID?, usingImage: Bool) -> HomeworkEntry? {
        let original = entries.first { $0.id == id }
        guard !usingImage, original?.separateImage != true, original?.worksheetImage == nil else { return nil }
        let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return entries.first {
            $0.sampleID == nil && $0.worksheetImage == nil && $0.separateImage != true && $0.question == question
        }
    }

    @discardableResult
    func submit(_ text: String, editing id: UUID? = nil, choice: Choice = .unchanged, usingImage: Bool = false,
                destination: HomeworkDestination = .automatic(nil)) -> UUID? {
        placementError = nil
        let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let context, !question.isEmpty else { return nil }
        let original = entries.first { $0.id == id }
        let match = matchingText(question, editing: id, usingImage: usingImage)
        let entry = match ?? original ?? HomeworkEntry(question: question)
        let remaining = entries.filter { $0 !== entry && $0 !== original }
        let manual: HomeworkKind?
        switch choice {
        case .manual(let selected): manual = selected
        case .automatic: manual = nil
        case .unchanged: manual = match?.manualKind ?? original?.manualKind
        }
        if match == nil && original == nil { context.insert(entry) }
        if let original, original !== entry {
            do {
                try entry.combine(original.versions())
            } catch {
                warning = "合并讲解失败，原题和讲解已保留。"
                return nil
            }
            entry.mergedSourceIDs = (entry.mergedSourceIDs ?? []) + [original.id] + (original.mergedSourceIDs ?? [])
            context.delete(original)
        }
        if usingImage { entry.separateImage = true }
        entry.question = question
        entry.sampleID = nil
        entry.classify(manual)
        entry.submitted = .now
        guard persist(context) else { return nil }
        entries = [entry] + remaining
        if let id, original != nil, id != entry.id {
            folders?.synchronize { $0.mergeHomework(from: id, into: entry.id) }
        }
        if destination.applies(toNewEntry: original == nil && match == nil) {
            place(entry.id, in: destination.id)
        }
        return entry.id
    }
}

#if DEBUG && targetEnvironment(simulator)
struct WorksheetPack: Codable {
    struct Item: Codable {
        let id: UUID
        let question: String
        let kind: String
        let image: Data
    }
    let id: String
    let items: [Item]
}

extension HomeworkLibrary {
    func importLocalWorksheet() {
        let url = URL.documentsDirectory.appendingPathComponent("worksheet.json")
        do {
            let data = try Data(contentsOf: url, options: .mappedIfSafe)
            try importWorksheet(data)
            try? FileManager.default.removeItem(at: url)
        } catch {
            warning = "试卷导入未完成，请检查本地题包。原题库仍可使用。"
        }
    }

    func importWorksheet(_ data: Data) throws {
        guard let context, data.count <= 24000000,
              let state = try context.fetch(FetchDescriptor<HomeworkInitialization>()).first else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let pack = try JSONDecoder().decode(WorksheetPack.self, from: data)
        guard !pack.id.isEmpty, pack.items.count == 7 else { throw CocoaError(.fileReadCorruptFile) }
        guard state.importedWorksheet != pack.id else { return }
        var ids = Set(entries.map(\.id))
        let rows = try pack.items.enumerated().map { index, item -> HomeworkEntry in
            guard ids.insert(item.id).inserted, !item.question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  let kind = HomeworkKind(rawValue: item.kind), item.image.count <= 4000000,
                  let image = UIImage(data: item.image), image.size.width <= 4096, image.size.height <= 4096 else {
                throw CocoaError(.fileReadCorruptFile)
            }
            let row = HomeworkEntry(question: item.question, sampleID: "worksheet-\(item.id)",
                                    submitted: Date(timeIntervalSince1970: Double(pack.items.count - index)))
            row.id = item.id
            row.worksheetImage = item.image
            row.classify(kind)
            return row
        }
        rows.forEach { context.insert($0) }
        state.importedWorksheet = pack.id
        guard persist(context) else { throw CocoaError(.fileWriteUnknown) }
        entries = rows + entries
    }
}
#endif

struct WorksheetItem {
    let text: String
    let kind: HomeworkKind?
    let data: Data
}

extension WorksheetPage {
    func prepareBatch(_ selected: [WorksheetPart]) async throws -> [WorksheetItem] {
        try await withThrowingTaskGroup(of: [WorksheetItem].self) { group in
            group.addTask {
                try selected.filter(\.selected).map { part in
                    try Task.checkCancellation()
                    let text = part.text.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !text.isEmpty, let image = crop(part.box),
                          let data = UIImage(cgImage: image).jpegData(compressionQuality: 0.9) else {
                        throw CocoaError(.fileWriteUnknown)
                    }
                    return WorksheetItem(text: text, kind: part.kind, data: data)
                }
            }
            return try await group.next() ?? []
        }
    }
}

extension HomeworkLibrary {
    func saveWorksheet(_ batch: [WorksheetItem], destination: UUID?) throws {
        guard let context, !batch.isEmpty else { throw CocoaError(.fileWriteUnknown) }
        var added: [HomeworkEntry] = []
        let now = Date()
        for item in batch {
            guard !item.text.isEmpty, !item.data.isEmpty else { throw CocoaError(.fileWriteUnknown) }
            if (entries + added).contains(where: { $0.question == item.text && $0.worksheetImage == item.data }) {
                continue
            }
            let entry = HomeworkEntry(question: item.text, submitted: now.addingTimeInterval(-0.001 * Double(added.count)))
            entry.worksheetImage = item.data
            entry.separateImage = true
            entry.classify(item.kind)
            added.append(entry)
        }
        guard !added.isEmpty else { return }
        // 两个独立存储。先给新 ID 分配目录，题库提交失败时撤回这些归属。
        if let destination {
            guard let folders else { throw FolderIssue.unavailable }
            try folders.update { tree in
                for entry in added { try tree.assign(.homework(entry.id), to: destination) }
            }
        }
        let ids = added.map(\.id)
        for entry in added { context.insert(entry) }
        guard persist(context) else {
            if destination != nil {
                folders?.synchronize { tree in
                    for id in ids { try? tree.assign(.homework(id), to: nil) }
                }
            }
            throw CocoaError(.fileWriteUnknown)
        }
        entries.insert(contentsOf: added, at: 0)
    }
}
