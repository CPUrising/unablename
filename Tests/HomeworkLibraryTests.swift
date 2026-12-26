import SwiftData
import Foundation
import Testing
@testable import EnglishCoach

@MainActor
struct HomeworkLibraryTests {
    func memory() throws -> ModelContainer {
        try HomeworkLibrary.container(configuration: ModelConfiguration(isStoredInMemoryOnly: true))
    }

    @Test func seedOnceAndKeepEmpty() throws {
        let db = try memory()
        let library = HomeworkLibrary(provider: { db })
        #expect(library.entries.map(\.question) == HomeworkSamples.all.map(\.title))
        #expect(HomeworkLibrary(provider: { db }).entries.count == 3)
        for id in library.entries.map(\.id) { library.delete(id: id) }
        let reopened = HomeworkLibrary(provider: { db })
        #expect(reopened.entries.isEmpty && reopened.warning == nil)
        #expect(!db.schema.entities.contains { $0.name == "MistakeRecord" })
    }
}

extension HomeworkLibraryTests {
    @Test func deduplicateAndMerge() throws {
        let db = try memory()
        let library = HomeworkLibrary(provider: { db })
        let initial = try #require(library.entries.first?.id)
        #expect(library.submit("  ") == nil)
        let first = try #require(library.submit(" Go home. ", editing: initial))
        #expect(first == initial)
        let second = try #require(library.submit("Go  home."))
        library.submit("Go home!")
        library.submit("go home.")
        #expect(library.entries.count == 6)
        #expect(library.submit("Go home.\n") == first)
        #expect(library.entries.first?.id == first)
        #expect(library.submit("Go home.", editing: second) == first)
        let reopened = HomeworkLibrary(provider: { db })
        #expect(reopened.entries.count == 5)
        #expect(reopened.entries.first?.id == first)
        #expect(reopened.entries.first?.sampleID == nil)
        #expect(!reopened.entries.contains { $0.id == second })
    }
}

extension HomeworkLibraryTests {
    @Test func rollbackDeleteEditAndMerge() throws {
        let db = try memory()
        let seed = HomeworkLibrary(provider: { db })
        let a = try #require(seed.submit("A"))
        let b = try #require(seed.submit("B"))
        let library = HomeworkLibrary(provider: { db }, commit: { _ in throw CocoaError(.fileWriteUnknown) })
        library.delete(id: a)
        #expect(library.warning != nil)
        #expect(library.submit("C", editing: a) == nil)
        #expect(library.submit("A", editing: b) == nil)
        #expect(library.entries.first { $0.id == a }?.question == "A")
        #expect(library.entries.first { $0.id == b }?.question == "B")
        #expect(HomeworkLibrary(provider: { db }).entries.count == 5)
    }
}

extension HomeworkLibraryTests {
    @Test func reopenFromDiskAfterFailedRequest() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("Homework.store")
        func openLibrary() -> HomeworkLibrary {
            HomeworkLibrary(provider: {
                try HomeworkLibrary.container(configuration: ModelConfiguration(url: url, cloudKitDatabase: .none))
            })
        }

        let saver = MockMistakeBookSaver()
        try saver.saveHomeworkResult(question: "旧题", explanation: "旧解")
        let vm = HomeworkExplainViewModel(llmProvider: { throw LLMError.network("离线") }, mistakeBook: saver)
        do {
            let library = openLibrary()
            vm.questionText = " "
            vm.startExplanation(in: library)
            #expect(library.entries.count == 3)
            vm.questionText = "  Where is the library?  "
            vm.startExplanation(in: library)
            #expect(vm.errorMessage != nil && vm.saveWarning == nil)
            #expect(library.entries.count == 4)
        }
        let reopened = openLibrary()
        let first = try #require(reopened.entries.first)
        vm.open(first)
        #expect(vm.questionText == "Where is the library?")
        #expect(vm.phase == .editing && vm.selectedImage == nil && vm.explanation.isEmpty)
        vm.questionText = "未提交"
        vm.cancelAll()
        vm.open(first)
        #expect(vm.questionText == "Where is the library?")
        for id in reopened.entries.map(\.id) { reopened.delete(id: id) }
        let empty = openLibrary()
        #expect(empty.entries.isEmpty && empty.warning == nil)
        #expect(saver.savedHomework.count == 1 && saver.savedHomework.first?.question == "旧题")
    }
}

extension HomeworkLibraryTests {
    @Test func manualPriorityAndRollback() throws {
        let db = try memory()
        let library = HomeworkLibrary(provider: { db })
        let a = try #require(library.submit("She ___ there."))
        let date = try #require(library.entries.first?.submitted)
        library.reclassify(id: a, as: .other)
        #expect(library.entries.first?.submitted == date)
        #expect(HomeworkLibrary(provider: { db }).entries.first?.manualKind == .other)
        library.submit(" She ___ there. ")
        #expect(library.entries.first?.manualKind == .other)
        let b = try #require(library.submit("Other", choice: .manual(.translation)))
        #expect(library.submit("She ___ there.", editing: b) == a)
        #expect(library.entries.first?.manualKind == .other)
        library.submit("She ___ there.", choice: .manual(.writing))
        #expect(library.entries.first?.manualKind == .writing)
        let failing = HomeworkLibrary(provider: { db }, commit: { _ in throw CocoaError(.fileWriteUnknown) })
        failing.reclassify(id: a, as: .reading)
        #expect(failing.warning != nil && failing.entries.first?.manualKind == .writing)
        library.reclassify(id: a, as: nil)
        #expect(library.entries.first?.kind == .fill && library.entries.first?.manualKind == nil)
        library.delete(id: a)
        #expect(HomeworkLibrary(provider: { db }).entries.count == 3)
    }
}
