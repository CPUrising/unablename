import SwiftData
import Foundation
import Testing
@testable import EnglishCoach

@MainActor
struct HomeworkLibraryTests {
    func memory() throws -> ModelContainer {
        try HomeworkLibrary.container(configuration: ModelConfiguration(isStoredInMemoryOnly: true))
    }

    @Test func emptyStartAndNoReseeding() throws {
        let db = try memory()
        let library = HomeworkLibrary(provider: { db })
        #expect(library.entries.isEmpty)
        let id = try #require(library.submit("User question"))
        #expect(HomeworkLibrary(provider: { db }).entries.first?.id == id)
        #expect(HomeworkLibrary(provider: { db }).entries.count == 1)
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
        let initial = try #require(library.submit("Initial question"))
        #expect(library.submit("  ") == nil)
        let first = try #require(library.submit(" Go home. ", editing: initial))
        #expect(first == initial)
        let second = try #require(library.submit("Go  home."))
        library.submit("Go home!")
        library.submit("go home.")
        #expect(library.entries.count == 4)
        #expect(library.submit("Go home.\n") == first)
        #expect(library.entries.first?.id == first)
        #expect(library.submit("Go home.", editing: second) == first)
        let reopened = HomeworkLibrary(provider: { db })
        #expect(reopened.entries.count == 3)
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
        #expect(HomeworkLibrary(provider: { db }).entries.count == 2)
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
            #expect(library.entries.isEmpty)
            vm.questionText = "  Where is the library?  "
            vm.startExplanation(in: library)
            #expect(vm.errorMessage != nil && vm.saveWarning == nil)
            #expect(library.entries.count == 1)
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
        #expect(HomeworkLibrary(provider: { db }).entries.isEmpty)
    }
}

#if DEBUG && targetEnvironment(simulator)
import UIKit

extension HomeworkLibraryTests {
    @Test func importWrittenWorksheet() throws {
        let db = try memory()
        let library = HomeworkLibrary(provider: { db })
        let count = library.entries.count
        let png = try #require(UIGraphicsImageRenderer(size: CGSize(width: 80, height: 50)).image { _ in }.pngData())
        func pack(bad: Bool) throws -> Data {
            let items = (1...7).map { i in
                WorksheetPack.Item(id: UUID(), question: "Question \(i)", kind: "选择题",
                                   image: bad && i == 7 ? Data() : png)
            }
            return try JSONEncoder().encode(WorksheetPack(id: "paper", items: items))
        }
        let broken = try pack(bad: true)
        #expect(throws: CocoaError.self) { try library.importWorksheet(broken) }
        #expect(library.entries.count == count)
        let data = try pack(bad: false)
        try library.importWorksheet(data)
        let first = try #require(library.entries.first)
        #expect(library.entries.count == count + 7)
        #expect(library.submit(first.question, editing: first.id) == first.id)
        let vm = HomeworkExplainViewModel()
        vm.open(first)
        #expect(vm.selectedImage != nil && vm.questionText == "Question 1")
        library.delete(id: first.id)
        let reopened = HomeworkLibrary(provider: { db })
        try reopened.importWorksheet(data)
        #expect(reopened.entries.count == count + 6)
        #expect(reopened.entries.filter { $0.worksheetImage != nil }.count == 6)
    }
}
#endif

extension HomeworkLibraryTests {
    @Test func versionLifecycleOnDisk() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        func open() -> HomeworkLibrary {
            HomeworkLibrary(provider: {
                try HomeworkLibrary.container(configuration: .init(url: root.appendingPathComponent("versions.store")))
            })
        }
        let v1 = ExplanationVersion(id: UUID(), completedAt: .init(timeIntervalSince1970: 1),
                                    question: "A", usedImage: false, text: "第一版")
        let v2 = ExplanationVersion(id: UUID(), completedAt: .init(timeIntervalSince1970: 2),
                                    question: "A", usedImage: false, text: "第二版")
        let v3 = ExplanationVersion(id: UUID(), completedAt: .init(timeIntervalSince1970: 3),
                                    question: "B", usedImage: false, text: "另一题")
        do {
            let library = open()
            let a = try #require(library.submit("A"))
            let b = try #require(library.submit("B"))
            #expect(library.saveVersion(v2, for: a))
            #expect(library.saveVersion(v1, for: a))
            #expect(library.saveVersion(v1, for: a))
            #expect(!library.saveVersion(v3, for: a))
            #expect(library.saveVersion(v3, for: b))
            #expect(library.submit("B", editing: a) == b)
        }
        do {
            let library = open()
            let entry = try #require(library.entries.first { $0.question == "B" })
            #expect(try entry.versions() == [v3, v2, v1])
            library.delete(id: entry.id)
        }
        #expect(open().entries.allSatisfy { $0.explanationData == nil })
    }

    @Test func differentImagesWithSameOCR() throws {
        let db = try memory()
        let library = HomeworkLibrary(provider: { db })
        let one = try #require(library.submit("Look", usingImage: true))
        let two = try #require(library.submit("Look", usingImage: true))
        let text = try #require(library.submit("Look"))
        #expect(Set([one, two, text]).count == 3)
        #expect(library.submit("Look", editing: one, usingImage: true) == one)
    }
}
