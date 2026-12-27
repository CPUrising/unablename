import Foundation
import SwiftData
import Testing
@testable import EnglishCoach

@MainActor
struct HomeworkBrowseTests {
    @Test func nestedAndRecent() throws {
        var tree = FolderTree()
        let parent = try tree.create("Book")
        let child = try tree.create("Unit", in: parent)
        let rows = (0..<4).map { HomeworkEntry(question: "Q\($0)", submitted: Date(timeIntervalSince1970: Double($0))) }
        try tree.assign(.homework(rows[0].id), to: child)
        #expect(rows.filter { HomeworkScope.folder(parent).contains($0, in: tree) }.count == 1)
        #expect(rows.filter { HomeworkScope.unfiled.contains($0, in: tree) }.count == 3)
        let seed = HomeworkEntry(question: "Seed", sampleID: "s")
        #expect(HomeworkScope.recent(rows + [rows[3], seed]).map(\.question) == ["Q3", "Q2", "Q1"])
    }
}

extension HomeworkBrowseTests {
    @Test func dateAndText() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let end = Date(timeIntervalSince1970: 0)
        var query = HomeworkQuery(text: "  HELLO ", period: .range, start: end.addingTimeInterval(-1), end: end)
        let rows = [-86401, -86400, 86399, 86400].map {
            HomeworkEntry(question: "Hello!", submitted: end.addingTimeInterval(Double($0)))
        } + [HomeworkEntry(question: "Hello", sampleID: "s"), HomeworkEntry(question: "Bye", submitted: end)]
        func count() -> Int { rows.filter { query.matches($0, now: end, calendar: calendar) }.count }
        #expect(count() == 2)
        query.period = .pending
        #expect(count() == 1)
        query.period = .month
        #expect(count() == 2)
    }
}

extension HomeworkBrowseTests {
    @Test func placementOnSubmit() throws {
        let store = LearningFolderStore(configuration: .init(isStoredInMemoryOnly: true))
        try store.update { try $0.create("Book") }
        let folder = try #require(store.tree.folders.keys.first)
        let db = try HomeworkLibrary.container(configuration: .init(isStoredInMemoryOnly: true))
        let library = HomeworkLibrary(folders: store, provider: { db })
        let initial = library.entries.count
        let draft = HomeworkDestination.automatic(folder)
        #expect(library.submit(" ", destination: draft) == nil)
        #expect(library.entries.count == initial && store.tree.assignments.isEmpty)
        let id = try #require(library.submit("Hello", destination: draft))
        #expect(store.tree.assignments[.homework(id)] == folder)
        #expect(library.submit("Hello", destination: .automatic(nil)) == id)
        #expect(store.tree.assignments[.homework(id)] == folder)
        library.submit("Hello", destination: .chosen(nil))
        #expect(store.tree.assignments[.homework(id)] == nil)
        #expect(library.entries.count == initial + 1)
    }
}

extension HomeworkBrowseTests {
    @Test func reassignmentKeepsQuestionAndExplanation() throws {
        let store = LearningFolderStore(configuration: .init(isStoredInMemoryOnly: true))
        try store.update { try $0.create("Unit") }
        let folder = try #require(store.tree.folders.keys.first)
        let db = try HomeworkLibrary.container(configuration: .init(isStoredInMemoryOnly: true))
        let library = HomeworkLibrary(folders: store, provider: { db })
        let id = try #require(library.submit("Hello"))
        let version = ExplanationVersion(id: UUID(), completedAt: .now, question: "Hello", usedImage: false, text: "讲解")
        #expect(library.saveVersion(version, for: id))
        let before = try #require(library.entries.first { $0.id == id })
        let submitted = before.submitted
        let versions = try before.versions()

        library.place(id, in: folder)
        let assigned = try #require(library.entries.first { $0.id == id })
        #expect(store.tree.assignments[.homework(id)] == folder)
        #expect(assigned.question == "Hello" && assigned.submitted == submitted)
        #expect(try assigned.versions() == versions)
        #expect(HomeworkScope.folder(folder).contains(assigned, in: store.tree))

        library.place(id, in: nil)
        #expect(store.tree.assignments[.homework(id)] == nil)
        #expect(library.entries.first { $0.id == id }?.submitted == submitted)
        #expect(library.placementError == nil)
    }
}

extension HomeworkBrowseTests {
    @Test func failedPlacementDoesNotResubmit() throws {
        let store = LearningFolderStore(configuration: .init(isStoredInMemoryOnly: true))
        try store.update { try $0.create("Unit") }
        let folder = try #require(store.tree.folders.keys.first)
        let db = try HomeworkLibrary.container(configuration: .init(isStoredInMemoryOnly: true))
        let library = HomeworkLibrary(folders: store, provider: { db })
        let id = try #require(library.submit("Hi", destination: .chosen(UUID())))
        let row = try #require(library.entries.first)
        let date = row.submitted
        #expect(library.placementError != nil)
        #expect(!HomeworkScope.folder(folder).contains(row, in: store.tree))
        library.place(id, in: folder)
        #expect(library.placementError == nil && row.submitted == date)
        #expect(HomeworkScope.folder(folder).contains(row, in: store.tree))
    }
}
