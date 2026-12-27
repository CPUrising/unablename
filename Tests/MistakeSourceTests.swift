import Foundation
import SwiftData
import Testing
@testable import EnglishCoach

// 保留升级前的模型，直接验证旧磁盘文件。
private enum LegacyMistakes {
    @Model
    final class MistakeRecord {
        @Attribute(.unique) var id: UUID
        var kindRaw: String
        var createdAt: Date
        var targetSentence: String
        var recognizedText: String
        var isScored: Bool
        var gradeTitle: String
        var totalScore: Int
        var confirmedWordCount: Int
        var referenceWordCount: Int
        var confirmedCorrectCount: Int
        var wordDiffsJSON: String
        var questionText: String
        var explanationText: String

        init(
            id: UUID,
            kindRaw: String,
            createdAt: Date,
            targetSentence: String,
            recognizedText: String,
            isScored: Bool,
            gradeTitle: String,
            totalScore: Int,
            confirmedWordCount: Int,
            referenceWordCount: Int,
            confirmedCorrectCount: Int,
            wordDiffsJSON: String,
            questionText: String,
            explanationText: String
        ) {
            self.id = id
            self.kindRaw = kindRaw
            self.createdAt = createdAt
            self.targetSentence = targetSentence
            self.recognizedText = recognizedText
            self.isScored = isScored
            self.gradeTitle = gradeTitle
            self.totalScore = totalScore
            self.confirmedWordCount = confirmedWordCount
            self.referenceWordCount = referenceWordCount
            self.confirmedCorrectCount = confirmedCorrectCount
            self.wordDiffsJSON = wordDiffsJSON
            self.questionText = questionText
            self.explanationText = explanationText
        }
    }
}

@MainActor
struct MistakeSourceTests {
    @Test func upgradeLegacyStore() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let config = ModelConfiguration(url: root.appendingPathComponent("legacy.store"), cloudKitDatabase: .none)
        let id = UUID()
        do {
            let db = try ModelContainer(for: LegacyMistakes.MistakeRecord.self, ReviewItem.self, configurations: config)
            let context = ModelContext(db)
            context.insert(LegacyMistakes.MistakeRecord(id: id, kindRaw: MistakeRecordKind.homework.rawValue,
                createdAt: Date(), targetSentence: "", recognizedText: "", isScored: false, gradeTitle: "",
                totalScore: 0, confirmedWordCount: 0, referenceWordCount: 0, confirmedCorrectCount: 0,
                wordDiffsJSON: "[]", questionText: "Hello", explanationText: "你好"))
            try context.save()
        }
        let store = MistakeBookStore(containerProvider: {
            try ModelContainer(for: MistakeRecord.self, ReviewItem.self, configurations: config)
        })
        #expect(store.storageWarning == nil)
        let row = try #require(store.records.first)
        #expect(row.id == id && row.questionText == "Hello" && row.explanationText == "你好")
        #expect(row.questionImageData == nil)
        #expect(row.sourceID == nil && row.sourceTitle == nil && row.sourcePath == nil)
    }
}

extension MistakeSourceTests {
    func memory(_ folders: LearningFolderStore) -> MistakeBookStore {
        MistakeBookStore(folders: folders, containerProvider: {
            try ModelContainer(for: MistakeRecord.self, ReviewItem.self,
                               configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        })
    }

    @Test func sameWordsDifferentSources() throws {
        let folders = LearningFolderStore(configuration: .init(isStoredInMemoryOnly: true))
        let store = memory(folders)
        let a = UUID(), b = UUID()
        try folders.update {
            let folder = try $0.create("Book")
            try $0.assign(.homework(a), to: folder)
            $0.setTitle("Image A", for: .homework(a))
        }
        let result = SpeakingScorer.score(reference: "Look", recognized: "Look", duration: 1)
        for id in [a, b] {
            try store.saveHomeworkResult(question: "Look", explanation: "图", entryID: id)
            let sample = SpeakingSample(customID: id, text: "Look", audioURL: URL(fileURLWithPath: "/demo.wav"),
                                        fileName: "demo.wav")
            try store.saveSpeakingResult(result, sample: sample)
        }
        #expect(Set(store.records.compactMap(\.sourceID)).count == 4)
        let first = try #require(store.records.first { $0.sourceID == a.uuidString })
        #expect(first.sourceTitle == "Image A" && first.sourcePath == "Book")
    }
}

extension MistakeSourceTests {
    @Test func currentFolderAndTitle() throws {
        let entry = HomeworkEntry(question: "Question")
        let row = MistakeRecordFactory.homeworkRecord(question: "Question", explanation: "Answer")
        row.sourceID = entry.id.uuidString
        let key = MaterialKey.homework(entry.id)
        var tree = FolderTree()
        let book = try tree.create("Book")
        let unit = try tree.create("Unit")
        try tree.assign(key, to: unit)
        try tree.move(unit, to: book)
        try tree.rename(unit, to: "Unit 2")
        tree.setTitle("Exercise", for: key)
        func source() -> MistakeSource {
            MistakeSources(tree: tree, homework: [entry], audio: []).resolve(row)
        }
        #expect(source() == .current(title: "Exercise", path: "Book / Unit 2", folder: unit))
        try tree.delete(unit)
        #expect(source() == .current(title: "Exercise", path: "未归类", folder: nil))
        #expect(row.questionText == "Question" && row.explanationText == "Answer")
    }
}

extension MistakeSourceTests {
    @Test func chainedMergesAfterReopening() throws {
        let db = try HomeworkLibrary.container(configuration: .init(isStoredInMemoryOnly: true))
        let library = HomeworkLibrary(provider: { db })
        let a = try #require(library.submit("A"))
        let b = try #require(library.submit("B"))
        let c = try #require(library.submit("C"))
        let record = MistakeRecordFactory.homeworkRecord(question: "A", explanation: "Old")
        record.sourceID = a.uuidString
        #expect(library.submit("B", editing: a) == b)
        #expect(library.submit("C", editing: b) == c)
        let reopened = HomeworkLibrary(provider: { db })
        let sources = MistakeSources(tree: FolderTree(), homework: reopened.entries, audio: [])
        #expect(sources.resolve(record) == .current(title: "C", path: "未归类", folder: nil))
        #expect(record.questionText == "A")
    }
}

extension MistakeSourceTests {
    @Test func deletionAndUnavailableStorage() throws {
        let folders = LearningFolderStore(configuration: .init(isStoredInMemoryOnly: true))
        let store = memory(folders)
        let original = HomeworkEntry(question: "Same")
        let replacement = HomeworkEntry(question: "Same")
        try store.saveHomeworkResult(question: original.question, explanation: "Old", entryID: original.id)
        let row = try #require(store.records.first)
        let sources = MistakeSources(tree: folders.tree, homework: [replacement], audio: [])
        #expect(sources.resolve(row) == .deleted)
        #expect(row.sourceTitle == "Same" && row.sourcePath == "未归类")
        #expect(MistakeSources(tree: folders.tree, homework: nil, audio: []).resolve(row) == .unavailable)
        #expect(MistakeSources(tree: nil, homework: [original], audio: []).resolve(row) == .unavailable)
        let legacy = MistakeRecordFactory.homeworkRecord(question: "Same", explanation: "Old")
        #expect(sources.resolve(legacy) == .unlinked)
        try store.delete(row)
        #expect(store.records.isEmpty && replacement.question == "Same")
    }

    @Test func unavailableReadingIsNotDeleted() {
        let result = SpeakingScorer.score(reference: "A", recognized: "A", duration: 1)
        let row = MistakeRecordFactory.speakingRecord(from: result)
        row.sourceID = SpeakingSample.customKey(UUID())
        #expect(MistakeSources(tree: FolderTree(), homework: [], audio: nil).resolve(row) == .unavailable)
        #expect(MistakeSources(tree: FolderTree(), homework: [], audio: []).resolve(row) == .deleted)
    }
}

extension MistakeSourceTests {
    @Test func filterMixedRecordsWithoutChangingReview() throws {
        let folders = LearningFolderStore(configuration: .init(isStoredInMemoryOnly: true))
        let entry = HomeworkEntry(question: "Look")
        let sample = try #require(SpeakingSamples.all.first)
        try folders.update {
            let book = try $0.create("Book")
            let unit = try $0.create("Unit", in: book)
            try $0.assign(.homework(entry.id), to: book)
            try $0.assign(.reading(sample.id), to: unit)
        }
        let book = try #require(folders.tree.children(of: nil).first?.id)
        let unit = try #require(folders.tree.children(of: book).first?.id)
        let store = memory(folders)
        try store.saveHomeworkResult(question: "Look", explanation: "旧记录")
        try store.saveSpeakingResult(SpeakingScorer.score(reference: sample.text, recognized: "cat", duration: 2),
                                     sample: sample)
        try store.saveHomeworkResult(question: "Look", explanation: "图", entryID: entry.id)
        let before = store.reviewItems.map(\.wordKey)
        let sources = MistakeSources(tree: folders.tree, homework: [entry], audio: [])
        let rows = sources.rows(store.records, scope: .folder(book))
        #expect(rows.map(\.id) == store.records.filter { $0.sourceID != nil }.map(\.id))
        #expect(rows.count == 2)
        #expect(sources.rows(store.records, scope: .folder(unit)).count == 1)
        #expect(sources.rows(store.records, scope: .unlinked).count == 1)
        #expect(sources.rows(store.records, scope: .unfiled).isEmpty)
        #expect(store.records.count == 3 && store.reviewItems.map(\.wordKey) == before)
    }
}
