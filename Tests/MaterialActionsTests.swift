import Foundation
import SwiftData
import Testing
@testable import EnglishCoach

@MainActor
struct MaterialActionsTests {
    @Test func selectAcrossCollapsedDates() throws {
        let entries = (0..<7).map { HomeworkEntry(question: "Q\($0)", submitted: .distantPast) }
        let timeline = HomeworkTimeline(entries: entries, filter: nil, expanded: [], now: Date())
        #expect(timeline.sections.first?.id.collapsible == true)
        var selection = MaterialSelection(active: true)
        selection.selectAll(MaterialSelection.homework(entries + entries, kind: nil))
        #expect(selection.keys.count == 7)
        selection.clear()
        #expect(selection.keys.isEmpty)
        var tree = FolderTree()
        let parent = try tree.create("Book")
        let child = try tree.create("Unit", in: parent)
        try tree.assign(.homework(entries[0].id), to: child)
        let scoped = entries.filter { HomeworkScope.folder(parent).contains($0, in: tree) }
        selection.selectAll(MaterialSelection.homework(scoped, kind: nil))
        #expect(selection.keys.count == 1)
    }
}

extension MaterialActionsTests {
    @Test func atomicMove() throws {
        var fail = false
        let store = LearningFolderStore(configuration: .init(isStoredInMemoryOnly: true)) { context in
            if fail { throw FolderIssue.save }
            try context.save()
        }
        try store.update { try $0.create("Unit") }
        let folder = try #require(store.tree.folders.keys.first)
        let keys: Set<MaterialKey> = [.reading("a"), .reading("b")]
        var selection = MaterialSelection(active: true, keys: keys)
        #expect(throws: FolderIssue.missing) { try selection.move(to: UUID(), available: keys, store: store) }
        fail = true
        #expect(throws: FolderIssue.save) { try selection.move(to: folder, available: keys, store: store) }
        #expect(store.tree.assignments.isEmpty && selection.keys == keys)
        fail = false
        try selection.move(to: folder, available: keys, store: store)
        #expect(store.tree.assignments.count == 2 && !selection.active)
        selection.selectAll(keys)
        try selection.move(to: nil, available: keys, store: store)
        #expect(store.tree.assignments.isEmpty)
    }
}

extension MaterialActionsTests {
    @Test func moveSevenPreservesHistory() throws {
        let store = LearningFolderStore(configuration: .init(isStoredInMemoryOnly: true))
        try store.update { try $0.create("试卷") }
        let target = try #require(store.tree.folders.keys.first)
        let entries = (0..<7).map { HomeworkEntry(question: "Q\($0)") }
        for row in entries {
            row.classify(HomeworkKind.allCases.first)
            try row.combine([ExplanationVersion(id: UUID(), completedAt: .now, question: row.question,
                                                usedImage: false, text: "说明")])
        }
        let keys = MaterialSelection.homework(entries, kind: nil)
        var selection = MaterialSelection(active: true, keys: keys)
        try selection.move(to: target, available: keys, store: store)
        #expect(store.tree.assignments.count == 7)
        for row in entries {
            #expect(row.manualKind == HomeworkKind.allCases.first)
            #expect(try row.versions().count == 1)
        }
    }
}

extension MaterialActionsTests {
    @Test func metadataCompatibility() throws {
        var tree = try JSONDecoder().decode(FolderTree.self, from: Data(#"{"folders":[],"assignments":[]}"#.utf8))
        let a = UUID(), b = UUID()
        tree.setTitle(" Unit 1 ", for: .homework(a))
        tree.toggleFavorite(.homework(a))
        tree.mergeHomework(from: a, into: b)
        let restored = try JSONDecoder().decode(FolderTree.self, from: JSONEncoder().encode(tree))
        #expect(restored.titles == [.homework(b): "Unit 1"])
        #expect(restored.favorites == [.homework(b)])
        tree.reconcile(homework: [])
        #expect(tree.titles.isEmpty && tree.favorites.isEmpty)
    }
}

extension MaterialActionsTests {
    @Test func searchOriginalAndTitle() {
        var tree = FolderTree()
        let row = HomeworkEntry(question: "Hello")
        tree.setTitle("Book", for: .homework(row.id))
        var query = HomeworkQuery(favoritesOnly: true, text: "book")
        #expect(!query.matches(row, now: .now, tree: tree))
        tree.toggleFavorite(.homework(row.id))
        #expect(query.matches(row, now: .now, tree: tree))
        query.text = "hello"
        #expect(query.matches(row, now: .now, tree: tree))
        tree.setTitle(nil, for: .homework(row.id))
        #expect(tree.titles.isEmpty && tree.favorites.count == 1)
    }
}

extension MaterialActionsTests {
    @Test func previewDoesNotSubmit() throws {
        let db = try HomeworkLibrary.container(configuration: .init(isStoredInMemoryOnly: true))
        let library = HomeworkLibrary(provider: { db })
        let id = try #require(library.submit("Look"))
        let row = try #require(library.entries.first)
        let date = row.submitted
        #expect(library.matchingText(" Look ", editing: nil, usingImage: false)?.id == id)
        #expect(library.matchingText("Look", editing: nil, usingImage: true) == nil)
        #expect(row.submitted == date)
        #expect(library.submit("Look", usingImage: true) != id)
    }
}

extension MaterialActionsTests {
    @Test func audioSimilarity() {
        let sample = SpeakingSample(id: "a", text: "Hi", demoAudioName: "one",
                                    demoAudioExtension: "mp3", duration: 3)
        #expect(sample.resembles(text: " hi ", file: "two.wav", seconds: 8))
        #expect(sample.resembles(text: "Other", file: "ONE.mp3", seconds: 4))
        #expect(!sample.resembles(text: "Other", file: "one.mp3", seconds: 4.1))
    }
}

extension MaterialActionsTests {
    @Test func deletionProtectionAndRetry() {
        let protected = MaterialKey.reading("speaking-01")
        let a = MaterialKey.reading(SpeakingSample.customKey(UUID()))
        let b = MaterialKey.reading(SpeakingSample.customKey(UUID()))
        let all: Set<MaterialKey> = [protected, a, b]
        var selection = MaterialSelection(active: true, keys: all)
        var calls = 0
        selection.delete(available: all) { _ in calls += 1; return true }
        #expect(calls == 0 && selection.keys == all)
        selection.toggle(protected)
        selection.delete(available: all) { $0 == a }
        #expect(selection.keys == [b] && selection.deletionSummary != nil)
        selection.delete(available: [b]) { $0 == b }
        #expect(!selection.active && selection.keys.isEmpty)
    }
}

extension MaterialActionsTests {
    @Test func audioSearchAndCleanup() {
        let sample = SpeakingSample(customID: UUID(), text: "Hi", audioURL: URL(fileURLWithPath: "/tmp/test.wav"),
                                    fileName: "old.wav")
        let key = MaterialKey.reading(sample.id)
        var tree = FolderTree()
        tree.setTitle("Unit 4", for: key)
        tree.toggleFavorite(key)
        var browser = SpeakingBrowse()
        browser.favoritesOnly = true
        for term in ["Unit", "old.wav", "Hi"] {
            browser.search = term
            #expect(browser.results([sample], tree: tree, dates: [:], added: [:]) == [sample])
        }
        tree.reconcile(customAudio: [])
        #expect(tree.titles.isEmpty && tree.favorites.isEmpty)
    }

    @Test func deleteHomeworkCleansOnlyItsMetadata() throws {
        let store = LearningFolderStore(configuration: .init(isStoredInMemoryOnly: true))
        let db = try HomeworkLibrary.container(configuration: .init(isStoredInMemoryOnly: true))
        let library = HomeworkLibrary(folders: store, provider: { db })
        let id = try #require(library.submit("Q"))
        try store.update {
            $0.setTitle("Test", for: .homework(id))
            $0.toggleFavorite(.homework(id))
            $0.toggleFavorite(.reading("keep"))
        }
        var selection = MaterialSelection(active: true, keys: [.homework(id)])
        selection.delete(available: selection.keys) { _ in library.delete(id: id) }
        #expect(!selection.active && store.tree.titles.isEmpty)
        #expect(store.tree.favorites == [.reading("keep")])
    }
}
