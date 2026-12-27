import Foundation
import SwiftData
import Testing
@testable import EnglishCoach

@MainActor
struct SpeakingBrowseTests {
    @Test func stableKeysAndLegacyHistory() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let history = LearningHistory(samples: CustomSampleStore(rootDirectory: root),
                                      configuration: .init(isStoredInMemoryOnly: true))
        func save(_ key: String?, _ time: Double) throws {
            var snapshot = EvaluationSnapshot(date: Date(timeIntervalSince1970: time), gradeTitle: nil,
                isInsufficient: false, confirmedWordCount: 1, referenceWordCount: 1, unclearWordCount: 0,
                isHumanAdjusted: false, words: [])
            snapshot.targetSentence = "Same sentence"
            snapshot.sampleKey = key
            try history.recordReading(snapshot)
        }
        try save("a", 5)
        try save("b", 2)
        try save("a", 1)
        try save(nil, 6)
        #expect(history.latestReadingDates.mapValues { $0.timeIntervalSince1970 } == ["a": 5, "b": 2])
        #expect(history.report.speakingCount == 4)
    }
}

extension SpeakingBrowseTests {
    func sample(_ id: String) -> SpeakingSample {
        SpeakingSample(id: id, text: "Same sentence", demoAudioName: id, demoAudioExtension: "mp3")
    }

    @Test func nestedAndRecent() throws {
        var tree = FolderTree()
        let parent = try tree.create("Book")
        let child = try tree.create("Unit", in: parent)
        try tree.assign(.reading("a"), to: child)
        let rows = ["a", "b", "c", "d", "e"].map { sample($0) }
        #expect(rows.filter { SpeakingBrowse.Scope.folder(parent).includes($0, tree: tree) }.count == 1)
        #expect(rows.filter { SpeakingBrowse.Scope.unfiled.includes($0, tree: tree) }.count == 4)
        let dates = ["a": 1.0, "b": 4, "c": 3, "d": 2, "deleted": 5].mapValues { Date(timeIntervalSince1970: $0) }
        #expect(SpeakingBrowse().recent(rows + [rows[1]], dates: dates).map(\.id) == ["b", "c", "d"])
    }
}

extension SpeakingBrowseTests {
    @Test func queryAndOrder() {
        let rows = ["Unit10", "Unit2", "Unit1"].map { sample($0) }
        var browser = SpeakingBrowse()
        func ids() -> [String] {
            browser.results(rows, tree: FolderTree(), dates: ["Unit2": .now], added: ["Unit10": .now]).map(\.id)
        }
        #expect(ids() == ["Unit2", "Unit1", "Unit10"])
        browser.order = .added
        #expect(ids() == ["Unit10", "Unit1", "Unit2"])
        browser.order = .name
        browser.search = "  SENTence "
        #expect(ids() == ["Unit1", "Unit2", "Unit10"])
        browser.search = "unit2.MP3"
        #expect(ids() == ["Unit2"])
        browser.search = "missing"
        #expect(ids().isEmpty)
    }
}

extension SpeakingBrowseTests {
    @Test func destinationAndOverride() throws {
        let store = LearningFolderStore(configuration: .init(isStoredInMemoryOnly: true))
        try store.update { tree in
            try tree.create("A")
            try tree.create("B")
        }
        let folders = store.tree.children(of: nil)
        var browser = SpeakingBrowse(scope: .folder(folders[0].id), search: "other")
        let initial = browser.scope.id
        #expect(store.tree.assignments.isEmpty)
        let id = UUID()
        try browser.placeImport(id, destination: initial, store: store)
        #expect(store.tree.assignments[.reading(SpeakingSample.customKey(id))] == initial)
        #expect(browser.search.isEmpty)
        let second = UUID()
        try browser.placeImport(second, destination: folders[1].id, store: store)
        #expect(browser.scope.id == folders[1].id)
        #expect(store.tree.assignments[.reading(SpeakingSample.customKey(second))] == folders[1].id)
    }
}

extension SpeakingBrowseTests {
    @Test func failedAssignmentCanRetryWithoutNewSample() throws {
        let store = LearningFolderStore(configuration: .init(isStoredInMemoryOnly: true))
        var browser = SpeakingBrowse(search: "old")
        let id = UUID()
        #expect(throws: FolderIssue.missing) {
            try browser.placeImport(id, destination: UUID(), store: store)
        }
        #expect(browser.scope == .all && store.tree.assignments.isEmpty)
        try store.update { try $0.create("Unit") }
        let target = try #require(store.tree.folders.keys.first)
        try browser.placeImport(id, destination: target, store: store)
        #expect(store.tree.assignments == [.reading(SpeakingSample.customKey(id)): target])
    }
}
