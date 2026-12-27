import Foundation
import Testing
@testable import EnglishCoach

struct SentenceSplitTests {
    let times = [SpeechTiming(text: "Hi", start: 0, end: 1), SpeechTiming(text: "Go", start: 2, end: 3)]

    @Test func timingValidation() {
        #expect(SpeechTranscript(text: "Hi").timings.isEmpty)
        #expect(SpeechTiming.aligned(times, words: ["hi","go"], duration: 3))
        #expect(!SpeechTiming.aligned(times, words: ["hi","go"], duration: 2))
        #expect(!SpeechTiming.aligned(times.reversed(), words: ["go","hi"], duration: 3))
        #expect(!SpeechTiming.aligned(times, words: ["go","hi"], duration: 3))
    }
}

extension SentenceSplitTests {
    @Test func punctuationAndPauses() {
        let text = "Mr. Lee paid 3.5 dollars. He left!"
        let split = SentenceSplit.suggest(text: text, duration: 7, pauses: [], timings: [])
        #expect(split.clips.map(\.text) == ["Mr. Lee paid 3.5 dollars.", "He left!"])
        #expect(split.clips.allSatisfy { $0.needsPreview })
        let pauses = SentenceSplit.pauses(levels: [1, 0, 0, 0, 1], step: 0.2)
        #expect(pauses == [0.5])
        #expect(SentenceSplit.suggest(text: "Hi Go", duration: 1, pauses: pauses, timings: []).clips.count == 2)
        #expect(SentenceSplit.suggest(text: "Hi Go", duration: 3, pauses: [], timings: times).clips.first?.end == 1.5)
        #expect(SentenceSplit.suggest(text: "Hi Go", duration: 3, pauses: [], timings: []).clips.count == 1)
    }
}

extension SentenceSplitTests {
    @Test func editAndValidate() {
        var draft = SentenceSplit.suggest(text: "Hi Go", duration: 61, pauses: [], timings: [])
        #expect(draft.issue != nil)
        draft.divide(0)
        draft.adjust(after: 0, to: 25)
        #expect(draft.clips[1].start == draft.clips[0].end && draft.clips[0].end == 25)
        draft.clips[0].needsPreview = false
        draft.clips[1].selected = false
        #expect(draft.issue == nil)
        draft.merge(0)
        #expect(draft.clips[0].text == "Hi Go" && draft.clips[0].end == 61)
        draft.divide(0)
        draft.clips[0].text = String(repeating: "hi ", count: 31)
        #expect(draft.issue?.contains("30") == true)
        draft.adjust(after: 0, to: .nan)
        #expect(draft.clips[0].end == 30.5)
    }
}

extension SentenceSplitTests {
    @Test func exportFromBundledAudio() async throws {
        let sample = try #require(SpeakingSamples.all.first)
        let url = try #require(sample.demoAudioURL())
        let data = try Data(contentsOf: url)
        let output = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".caf")
        defer { try? FileManager.default.removeItem(at: output) }
        _ = try await ClipAudio.pauses(in: url)
        let clip = SentenceClip(start: 0.1, end: 0.7, text: "Hello")
        try await ClipAudio.export(clip, from: url, to: output)
        #expect(FileManager.default.fileExists(atPath: output.path))
        #expect(try Data(contentsOf: url) == data)
    }
}

@MainActor
struct ClipBatchTests {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let draft = SentenceSplit(duration: 1, clips: [
        SentenceClip(start: 0, end: 0.5, text: "Hi", needsPreview: false),
        SentenceClip(start: 0.5, end: 1, text: "Go", needsPreview: false)
    ])

    @Test func saveReloadAndDelete() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let store = CustomSampleStore(rootDirectory: root)
        let source = try #require(SpeakingSamples.all.first?.demoAudioURL())
        let items = try await store.saveClips(draft, source: source, file: "Unit.mp3")
        let orphan = root.appendingPathComponent(".pending-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: orphan, withIntermediateDirectories: false)
        let reopened = CustomSampleStore(rootDirectory: root)
        #expect(!FileManager.default.fileExists(atPath: orphan.path))
        #expect(reopened.availableRecords().map(\.id) == items.map(\.id))
        #expect(reopened.records.map { $0.origin?.number } == [1,2])
        let score = SpeakingScorer.score(reference: "Hi", recognized: "Hi", duration: 1)
        try reopened.appendEvaluation(sampleID: items[0].id, snapshot: EvaluationSnapshot(result: score))
        #expect(reopened.records[1].evaluationHistory.isEmpty)
        try reopened.delete(id: items[0].id)
        #expect(reopened.availableRecords().map(\.id) == [items[1].id])
        #expect(FileManager.default.fileExists(atPath: source.path))
    }

    @Test func rollbackAndCancel() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let store = CustomSampleStore(rootDirectory: root)
        let source = try #require(SpeakingSamples.all.first?.demoAudioURL())
        let task = Task { try await store.saveClips(draft, source: source, file: "File") }
        task.cancel()
        do { _ = try await task.value; Issue.record("取消后仍然保存") } catch is CancellationError {}
        let manifest = root.appendingPathComponent("manifest.json")
        try FileManager.default.createDirectory(at: manifest, withIntermediateDirectories: true)
        do { _ = try await store.saveClips(draft, source: source, file: "File"); Issue.record("清单写入应失败") }
        catch { #expect(store.records.isEmpty) }
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path) == ["manifest.json"])
    }
}

extension ClipBatchTests {
    @Test func placementRetryAndDuplicate() throws {
        let items = draft.clips.map {
            CustomSpeakingSampleRecord(confirmedText: $0.text, originalRecognizedText: nil,
                                       audioFileName: "unit.caf", duration: $0.duration)
        }
        let folders = LearningFolderStore(configuration: .init(isStoredInMemoryOnly: true))
        #expect(throws: FolderIssue.missing) { try folders.placeBatch(items, in: UUID()) }
        try folders.update { try $0.create("Unit") }
        let id = try #require(folders.tree.folders.keys.first)
        try folders.placeBatch(items, in: id)
        try folders.placeBatch(items, in: id)
        #expect(folders.tree.assignments.count == 2)
        let sample = SpeakingSample(id: "1", text: "Hi", demoAudioName: "Hi", demoAudioExtension: "wav")
        #expect(draft.duplicates(in: [sample], file: "Book") == [draft.clips[0].id])
    }
}

extension SentenceSplitTests {
    @Test func noTranscriptAndThreeSentenceFixture() {
        let pauses = [2.37, 5.23]
        let manual = SentenceSplit.suggest(text: "", duration: 7.96, pauses: pauses, timings: [])
        #expect(manual.clips.map(\.end) == [2.37, 5.23, 7.96])
        #expect(manual.issue != nil)
        let lines = ["I usually go to school by bike.", "The cat is sleeping under the tree.",
                     "Can you show me the way to the library?"]
        let result = SentenceSplit.suggest(text: lines.joined(separator: " "), duration: 7.96, pauses: pauses, timings: [])
        #expect(result.clips.map(\.text) == lines)
        #expect(result.clips.map(\.end) == manual.clips.map(\.end))
    }
}

extension SentenceSplitTests {
    @Test func duplicateWhenRecognizerOmitsPunctuation() {
        var draft = SentenceSplit.suggest(text: "I usually go to school by bike\nthe cat is sleeping under the tree\ncan you show me the way to the library",
                                          duration: 7.96, pauses: [2.37, 5.23], timings: [])
        #expect(draft.duplicates(in: SpeakingSamples.all, file: "M06-English.wav").count == 3)
        draft.clips[0].text = "I usually go to school by bus"
        draft.clips[1].selected = false
        #expect(draft.duplicates(in: SpeakingSamples.all, file: "M06-English.wav") == [draft.clips[2].id])
    }
}

extension ClipBatchTests {
    @Test func splitFolderRetryAndScope() throws {
        var fail = false
        let store = LearningFolderStore(configuration: .init(isStoredInMemoryOnly: true)) { context in
            if fail { throw FolderIssue.save }
            try context.save()
        }
        try store.update { try $0.create("Book") }
        let parent = try #require(store.tree.folders.keys.first)
        let records = draft.clips.map {
            CustomSpeakingSampleRecord(confirmedText: $0.text, originalRecognizedText: nil,
                                       audioFileName: "clip.caf", duration: $0.duration)
        }
        var folder = SplitFolder(parent: parent, file: "Unit.1.mp3")
        #expect(folder.title == "Unit.1")
        fail = true
        #expect(throws: FolderIssue.save) { try folder.place(records, in: store) }
        #expect(store.tree.folders.count == 1 && store.tree.assignments.isEmpty)
        fail = false
        let id = try folder.place(records, in: store)
        folder.name = " unit.1 "
        #expect(try folder.place(records, in: store) == id)
        #expect(store.tree.folders[id]?.parent == parent)
        #expect(store.tree.assignments.count == 2)
        let sample = SpeakingSample(customID: records[0].id, text: "Hi", audioURL: root, fileName: "clip.caf")
        #expect(folder.contents([sample], in: store.tree).count == 1)
        folder.parent = nil
        #expect(folder.contents([sample], in: store.tree).isEmpty)
        folder.parent = UUID()
        #expect(throws: FolderIssue.missing) { try folder.place(records, in: store) }
        #expect(store.tree.folders.count == 2)
    }
}
