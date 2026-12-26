import Foundation
import Testing
@testable import EnglishCoach

@MainActor
struct CustomSampleStoreTests {
    private func makeRoot() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("custom-sample-store-\(UUID().uuidString)", isDirectory: true)
    }

    private func makeSourceAudio() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("custom-sample-source-\(UUID().uuidString).m4a")
        try Data("fake-audio".utf8).write(to: url)
        return url
    }

    private func makeAnalysis() -> SampleAnalysisRecord {
        SampleAnalysisRecord(
            qualityMetrics: AudioQualityMetrics(duration: 2.0, rmsDBFS: -20, silenceRatio: 0.1),
            qualityResult: .acceptable,
            attempts: [
                RecognitionAttemptRecord(
                    date: Date(timeIntervalSince1970: 1_700_000_050),
                    engine: .local,
                    rawText: "Hello there.",
                    alternatives: []
                ),
            ],
            manualEntry: false
        )
    }

    private func makeSnapshot(id: UUID = UUID()) -> EvaluationSnapshot {
        EvaluationSnapshot(
            id: id,
            date: Date(timeIntervalSince1970: 1_700_000_000),
            gradeTitle: "不错",
            isInsufficient: false,
            confirmedWordCount: 2,
            referenceWordCount: 2,
            unclearWordCount: 0,
            isHumanAdjusted: false,
            words: [
                EvaluationWordSnapshot(referenceWord: "Hello", status: .correct),
                EvaluationWordSnapshot(referenceWord: "there", status: .correct),
            ]
        )
    }

    @Test("默认存储目录位于 Application Support 下的 UserSpeakingSamples")
    func defaultRootDirectory() {
        let url = CustomSampleStore.defaultRootDirectory()
        #expect(url.lastPathComponent == "UserSpeakingSamples")
        #expect(url.deletingLastPathComponent().lastPathComponent == "Application Support")
    }

    @Test("新增自定义音频写入索引与音频副本并可重新加载")
    func addPersistsAndReloads() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let source = try makeSourceAudio()
        defer { try? FileManager.default.removeItem(at: source) }
        let now = Date(timeIntervalSince1970: 1_700_000_100)
        let store = CustomSampleStore(rootDirectory: root, now: { now })

        let record = try store.add(
            confirmedText: "Hello there.",
            originalRecognizedText: "Hello their.",
            originalFileName: "傲慢0.m4a",
            audioURL: source,
            duration: 2.0,
            analysis: makeAnalysis()
        )

        #expect(store.records.count == 1)
        #expect(record.confirmedText == "Hello there.")
        #expect(record.originalRecognizedText == "Hello their.")
        #expect(record.originalFileName == "傲慢0.m4a")
        #expect(record.displayFileName == "傲慢0.m4a")
        #expect(FileManager.default.fileExists(atPath: store.audioURL(for: record).path))

        let reloaded = CustomSampleStore(rootDirectory: root)
        #expect(reloaded.records.count == 1)
        #expect(reloaded.records.first?.id == record.id)
        #expect(reloaded.records.first?.originalFileName == "傲慢0.m4a")
        #expect(reloaded.records.first?.analysis == record.analysis)
        #expect(reloaded.storageWarning == nil)
    }

    @Test("删除自定义音频移除索引与音频文件")
    func deleteRemovesRecordAndAudio() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let source = try makeSourceAudio()
        defer { try? FileManager.default.removeItem(at: source) }
        let store = CustomSampleStore(rootDirectory: root)
        let first = try store.add(
            confirmedText: "First.",
            originalRecognizedText: "First.",
            originalFileName: "first.m4a",
            audioURL: source,
            duration: 1.0,
            analysis: makeAnalysis()
        )
        let second = try store.add(
            confirmedText: "Second.",
            originalRecognizedText: "Second.",
            originalFileName: "second.m4a",
            audioURL: source,
            duration: 1.0,
            analysis: makeAnalysis()
        )
        let secondAudioURL = store.audioURL(for: second)

        try store.delete(id: first.id)

        #expect(store.records.map(\.id) == [second.id])
        #expect(FileManager.default.fileExists(atPath: secondAudioURL.path))
        let reloaded = CustomSampleStore(rootDirectory: root)
        #expect(reloaded.records.map(\.id) == [second.id])

        let firstAudioURL = root.appendingPathComponent(first.audioFileName)
        #expect(!FileManager.default.fileExists(atPath: firstAudioURL.path))
    }

    @Test("音频文件缺失的记录不出现在可用列表")
    func missingAudioIsExcludedFromAvailable() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let source = try makeSourceAudio()
        defer { try? FileManager.default.removeItem(at: source) }
        let store = CustomSampleStore(rootDirectory: root)
        let record = try store.add(
            confirmedText: "Hello there.",
            originalRecognizedText: "Hello there.",
            originalFileName: "傲慢0.m4a",
            audioURL: source,
            duration: 2.0,
            analysis: makeAnalysis()
        )

        #expect(store.availableRecords().count == 1)
        try FileManager.default.removeItem(at: store.audioURL(for: record))

        #expect(store.records.count == 1)
        #expect(store.availableRecords().isEmpty)
    }

    @Test("索引损坏时保留原文件并给出告警")
    func corruptedManifestKeepsFileAndWarns() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let manifestURL = root.appendingPathComponent("manifest.json")
        let corrupted = Data("{ broken".utf8)
        try corrupted.write(to: manifestURL)

        let store = CustomSampleStore(rootDirectory: root)

        #expect(store.records.isEmpty)
        #expect(store.storageWarning != nil)
        #expect(try Data(contentsOf: manifestURL) == corrupted)
    }

    @Test("评测历史追加保留最近 50 条且改判替换最后一条")
    func evaluationHistoryLimitsAndReplace() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let source = try makeSourceAudio()
        defer { try? FileManager.default.removeItem(at: source) }
        let store = CustomSampleStore(rootDirectory: root)
        let record = try store.add(
            confirmedText: "Hello there.",
            originalRecognizedText: "Hello there.",
            originalFileName: "傲慢0.m4a",
            audioURL: source,
            duration: 2.0,
            analysis: makeAnalysis()
        )
        let snapshots = (0..<55).map { _ in makeSnapshot() }

        for snapshot in snapshots {
            try store.appendEvaluation(sampleID: record.id, snapshot: snapshot)
        }

        var history = try #require(store.records.first?.evaluationHistory)
        #expect(history.count == CustomSampleStore.maxEvaluationHistory)
        #expect(history.first?.id == snapshots[5].id)
        #expect(history.last?.id == snapshots[54].id)

        let replacement = EvaluationSnapshot(
            id: snapshots[54].id,
            date: Date(timeIntervalSince1970: 1_700_000_500),
            gradeTitle: "很棒",
            isInsufficient: false,
            confirmedWordCount: 2,
            referenceWordCount: 2,
            unclearWordCount: 0,
            isHumanAdjusted: true,
            words: [
                EvaluationWordSnapshot(referenceWord: "Hello", status: .correct),
                EvaluationWordSnapshot(referenceWord: "there", status: .correct),
            ]
        )
        try store.updateLatestEvaluation(sampleID: record.id, snapshot: replacement)

        history = try #require(store.records.first?.evaluationHistory)
        #expect(history.count == CustomSampleStore.maxEvaluationHistory)
        #expect(history.last == replacement)
        #expect(history.filter { $0.id == snapshots[54].id }.count == 1)

        let reloaded = CustomSampleStore(rootDirectory: root)
        #expect(reloaded.records.first?.evaluationHistory.last == replacement)
    }
}
