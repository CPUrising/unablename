import Foundation
import SwiftData
import Testing
@testable import EnglishCoach

@MainActor
struct LearningFolderTests {
    @Test func hierarchy() throws {
        var tree = FolderTree()
        let book = try tree.create(" Book ")
        let unit = try tree.create("Unit 1", in: book)
        let other = try tree.create("Unit 1")
        #expect(throws: FolderIssue.empty) { try tree.create("  ") }
        #expect(throws: FolderIssue.duplicate) { try tree.create(" book ") }
        #expect(throws: FolderIssue.cycle) { try tree.move(book, to: unit) }
        #expect(throws: FolderIssue.cycle) { try tree.move(unit, to: unit) }
        #expect(throws: FolderIssue.duplicate) { try tree.move(unit, to: nil) }
        try tree.rename(other, to: "B")
        try tree.move(book, to: other)
        #expect(tree.path(to: unit).map(\.name) == ["B", "Book", "Unit 1"])
    }
}

extension LearningFolderTests {
    @Test func sharedIndexSurvivesRestartAndRollback() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("index.store")
        let homework = MaterialKey.homework(UUID())
        let audio = MaterialKey.reading(SpeakingSamples.all[0].id)
        do {
            let store = LearningFolderStore(configuration: .init(url: url))
            #expect(store.tree.title(for: homework) == "未归类")
            try store.update {
                let unit = try $0.create("Unit 1")
                try $0.assign(homework, to: unit)
                try $0.assign(audio, to: unit)
            }
        }
        let failing = LearningFolderStore(configuration: .init(url: url)) { _ in throw FolderIssue.save }
        #expect(throws: FolderIssue.save) { try failing.update { try $0.assign(audio, to: nil) } }
        #expect(failing.tree.title(for: audio) == "Unit 1")
        let reopened = LearningFolderStore(configuration: .init(url: url))
        #expect(reopened.tree.title(for: homework) == "Unit 1")
        #expect(reopened.tree.title(for: audio) == "Unit 1")
        try reopened.update { try $0.assign(audio, to: nil) }
        #expect(reopened.tree.title(for: audio) == "未归类")
        #expect(reopened.tree.assignments.count == 1)
    }
}

extension LearningFolderTests {
    @Test func deleteOnlyFolder() throws {
        var tree = FolderTree()
        let book = try tree.create("Book")
        let unit = try tree.create("Unit", in: book)
        let conflict = try tree.create("unit")
        let reading = MaterialKey.reading("audio")
        let question = MaterialKey.homework(UUID())
        try tree.assign(reading, to: unit)
        try tree.assign(question, to: book)
        let original = tree
        #expect(throws: FolderIssue.duplicate) { try tree.delete(book) }
        #expect(tree == original)
        try tree.rename(conflict, to: "Other")
        try tree.delete(book)
        #expect(tree.title(for: reading) == "Unit")
        #expect(tree.assignments[question] == nil)
        #expect(tree.children(of: nil).count == 2)
    }
}

extension LearningFolderTests {
    @Test func oldLibraryAndMerges() throws {
        let db = try HomeworkLibraryTests().memory()
        let old = HomeworkLibrary(provider: { db })
        let first = try #require(old.submit("First"))
        let second = try #require(old.submit("Second"))
        let third = try #require(old.submit("Third"))
        let store = LearningFolderStore(configuration: .init(isStoredInMemoryOnly: true))
        try store.update {
            let a = try $0.create("A")
            let b = try $0.create("B")
            try $0.assign(.homework(first), to: a)
            try $0.assign(.homework(third), to: b)
        }
        let failed = HomeworkLibrary(folders: store, provider: { throw FolderIssue.unavailable })
        #expect(failed.warning != nil && store.tree.assignments.count == 2)
        let library = HomeworkLibrary(folders: store, provider: { db })
        #expect(library.entries.count == old.entries.count)
        #expect(library.submit("Second", editing: first) == second)
        #expect(store.tree.title(for: .homework(second)) == "A")
        #expect(library.submit("Third", editing: second) == third)
        #expect(store.tree.title(for: .homework(third)) == "B")
        #expect(store.tree.assignments.count == 1)
        library.delete(id: third)
        #expect(store.tree.assignments.isEmpty)
    }

    @Test func missingFileIsNotDeletion() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let samples = CustomSampleStore(rootDirectory: root)
        let url = try #require(SpeakingSamples.all.first?.demoAudioURL())
        let record = try samples.add(confirmedText: "Hello", originalRecognizedText: nil,
            originalFileName: nil, audioURL: url, duration: 1, analysis: .empty)
        let file = samples.audioURL(for: record)
        let key = MaterialKey.reading(SpeakingSample.customKey(record.id))
        let store = LearningFolderStore(configuration: .init(isStoredInMemoryOnly: true))
        try store.update {
            let id = try $0.create("Unit")
            try $0.assign(key, to: id)
            try $0.delete(id)
        }
        #expect(FileManager.default.fileExists(atPath: file.path))
        try store.update {
            let id = try $0.create("Book")
            try $0.assign(key, to: id)
        }
        try FileManager.default.removeItem(at: file)
        store.reconcileAudio(samples)
        #expect(store.tree.title(for: key) == "Book")
        try samples.delete(id: record.id)
        store.reconcileAudio(samples)
        #expect(store.tree.assignments.isEmpty)
    }
}

extension LearningFolderTests {
    @Test func sharedPathsFollowRenameWithoutChangingMaterial() throws {
        let folders = LearningFolderStore(configuration: .init(isStoredInMemoryOnly: true))
        let db = try HomeworkLibraryTests().memory()
        db.mainContext.insert(HomeworkEntry(question: "Go home.", sampleID: "legacy-sample"))
        try db.mainContext.save()
        let library = HomeworkLibrary(folders: folders, provider: { db })
        let entry = try #require(library.entries.first)
        let before = entry.submitted
        let homework = MaterialKey.homework(entry.id)
        let audio = MaterialKey.reading(SpeakingSamples.all[0].id)
        try folders.update {
            let book = try $0.create("Book")
            let unit = try $0.create("Unit", in: book)
            try $0.assign(homework, to: unit)
            try $0.assign(audio, to: unit)
        }
        let book = try #require(folders.tree.children(of: nil).first)
        try folders.update { try $0.rename(book.id, to: "教材") }
        #expect(folders.tree.title(for: homework) == "教材 / Unit")
        #expect(folders.tree.title(for: audio) == "教材 / Unit")
        #expect(entry.submitted == before)
        #expect(entry.sampleID != nil)
        let prior = folders.tree
        #expect(throws: CancellationError.self) {
            try folders.update {
                try $0.delete(book.id)
                throw CancellationError()
            }
        }
        #expect(folders.tree == prior)
    }

    @Test func damagedIndexDoesNotBlockHomework() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("index.store")
        let db = try ModelContainer(for: FolderIndex.self, configurations: ModelConfiguration(url: url))
        let context = ModelContext(db)
        context.insert(FolderIndex(payload: Data("invalid".utf8)))
        try context.save()
        let folders = LearningFolderStore(configuration: .init(url: url))
        #expect(!folders.available && folders.warning != nil)
        #expect(throws: FolderIssue.unavailable) {
            try folders.update { try $0.create("Book") }
        }
        let homework = try HomeworkLibraryTests().memory()
        let library = HomeworkLibrary(folders: folders, provider: { homework })
        #expect(library.submit("Go home.") != nil)
        #expect(library.entries.first?.question == "Go home.")
        #expect(try context.fetch(FetchDescriptor<FolderIndex>()).first?.payload == Data("invalid".utf8))
    }
}
