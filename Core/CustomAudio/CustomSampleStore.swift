import Foundation
import Observation

enum CustomSampleStoreError: LocalizedError, Equatable {
    case writeFailed

    var errorDescription: String? {
        switch self {
        case .writeFailed:
            "保存本机自定义音频记录失败，请重试。"
        }
    }
}

@MainActor
protocol CustomSampleStoring: AnyObject {
    var records: [CustomSpeakingSampleRecord] { get }
    var storageWarning: String? { get }
    func availableRecords() -> [CustomSpeakingSampleRecord]
    func add(
        confirmedText: String,
        originalRecognizedText: String?,
        originalFileName: String?,
        audioURL: URL,
        duration: TimeInterval,
        analysis: SampleAnalysisRecord
    ) throws -> CustomSpeakingSampleRecord
    func delete(id: UUID) throws
    func appendEvaluation(sampleID: UUID, snapshot: EvaluationSnapshot) throws
    func updateLatestEvaluation(sampleID: UUID, snapshot: EvaluationSnapshot) throws
    func audioURL(for record: CustomSpeakingSampleRecord) -> URL
}

@MainActor
@Observable
final class CustomSampleStore: CustomSampleStoring {
    static let maxEvaluationHistory = 50

    private(set) var records: [CustomSpeakingSampleRecord] = []
    private(set) var storageWarning: String?

    private let rootDirectory: URL
    private let fileManager: FileManager
    private let now: () -> Date

    private var manifestURL: URL {
        rootDirectory.appendingPathComponent("manifest.json")
    }

    static func defaultRootDirectory(fileManager: FileManager = .default) -> URL {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return base.appendingPathComponent("UserSpeakingSamples", isDirectory: true)
    }

    init(
        rootDirectory: URL? = nil,
        fileManager: FileManager = .default,
        now: @escaping () -> Date = { Date() }
    ) {
        self.rootDirectory = rootDirectory ?? Self.defaultRootDirectory(fileManager: fileManager)
        self.fileManager = fileManager
        self.now = now
        load()
        if storageWarning == nil { cleanUncommittedBatches() }
    }

    func load() {
        guard fileManager.fileExists(atPath: manifestURL.path) else {
            records = []
            storageWarning = nil
            return
        }
        do {
            let data = try Data(contentsOf: manifestURL)
            let decoded = try Self.makeDecoder().decode([CustomSpeakingSampleRecord].self, from: data)
            records = decoded.sorted { $0.createdAt > $1.createdAt }
            storageWarning = nil
        } catch {
            records = []
            storageWarning = "本机自定义音频记录无法读取，已保留原文件。"
        }
    }

    func availableRecords() -> [CustomSpeakingSampleRecord] {
        records.filter { fileManager.fileExists(atPath: audioURL(for: $0).path) }
    }

    func add(
        confirmedText: String,
        originalRecognizedText: String?,
        originalFileName: String?,
        audioURL sourceURL: URL,
        duration: TimeInterval,
        analysis: SampleAnalysisRecord
    ) throws -> CustomSpeakingSampleRecord {
        let id = UUID()
        let fileExtension = sourceURL.pathExtension.isEmpty ? "m4a" : sourceURL.pathExtension.lowercased()
        let fileName = "\(id.uuidString).\(fileExtension)"
        let destination = rootDirectory.appendingPathComponent(fileName)

        do {
            try ensureDirectory()
            try fileManager.copyItem(at: sourceURL, to: destination)
        } catch {
            throw CustomSampleStoreError.writeFailed
        }

        let timestamp = now()
        let record = CustomSpeakingSampleRecord(
            id: id,
            confirmedText: confirmedText,
            originalRecognizedText: originalRecognizedText,
            originalFileName: originalFileName,
            audioFileName: fileName,
            duration: duration,
            createdAt: timestamp,
            updatedAt: timestamp,
            analysis: analysis
        )
        let updated = [record] + records
        do {
            try persist(updated)
        } catch {
            try? fileManager.removeItem(at: destination)
            throw CustomSampleStoreError.writeFailed
        }
        records = updated
        return record
    }

    func delete(id: UUID) throws {
        guard let record = records.first(where: { $0.id == id }) else { return }
        let remaining = records.filter { $0.id != id }
        do {
            try persist(remaining)
        } catch {
            throw CustomSampleStoreError.writeFailed
        }
        records = remaining
        try? fileManager.removeItem(at: audioURL(for: record))
    }

    func appendEvaluation(sampleID: UUID, snapshot: EvaluationSnapshot) throws {
        guard let index = records.firstIndex(where: { $0.id == sampleID }) else { return }
        var updated = records
        var record = updated[index]
        var history = record.evaluationHistory + [snapshot]
        if history.count > Self.maxEvaluationHistory {
            history = Array(history.suffix(Self.maxEvaluationHistory))
        }
        record.evaluationHistory = history
        updated[index] = record
        try commit(updated)
    }

    func updateLatestEvaluation(sampleID: UUID, snapshot: EvaluationSnapshot) throws {
        guard let index = records.firstIndex(where: { $0.id == sampleID }) else { return }
        var updated = records
        var record = updated[index]
        if record.evaluationHistory.isEmpty {
            record.evaluationHistory = [snapshot]
        } else {
            record.evaluationHistory[record.evaluationHistory.count - 1] = snapshot
        }
        updated[index] = record
        try commit(updated)
    }

    func audioURL(for record: CustomSpeakingSampleRecord) -> URL {
        rootDirectory.appendingPathComponent(record.audioFileName)
    }

    // MARK: - Private

    private func commit(_ updated: [CustomSpeakingSampleRecord]) throws {
        do {
            try persist(updated)
        } catch {
            throw CustomSampleStoreError.writeFailed
        }
        records = updated
    }

    private func ensureDirectory() throws {
        if !fileManager.fileExists(atPath: rootDirectory.path) {
            try fileManager.createDirectory(at: rootDirectory, withIntermediateDirectories: true)
        }
    }

    private func persist(_ records: [CustomSpeakingSampleRecord]) throws {
        try ensureDirectory()
        let data = try Self.makeEncoder().encode(records)
        try data.write(to: manifestURL, options: .atomic)
    }

    private static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    private static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

extension CustomSampleStore {
    private func cleanUncommittedBatches() {
        let saved = Set(records.compactMap { $0.origin?.batch })
        let items = (try? fileManager.contentsOfDirectory(at: rootDirectory, includingPropertiesForKeys: nil)) ?? []
        for item in items {
            let name = item.lastPathComponent
            guard let prefix = [".pending-", "split-"].first(where: { name.hasPrefix($0) }),
                  let batch = UUID(uuidString: String(name.dropFirst(prefix.count))),
                  !saved.contains(batch) else { continue }
            try? fileManager.removeItem(at: item)
        }
    }

    func saveClips(_ split: SentenceSplit, source: URL, file: String,
                   analysis: SampleAnalysisRecord = .empty) async throws -> [CustomSpeakingSampleRecord] {
        guard storageWarning == nil, split.issue == nil else { throw CustomSampleStoreError.writeFailed }
        let batch = UUID()
        let name = "split-" + batch.uuidString
        let staging = rootDirectory.appendingPathComponent(".pending-" + batch.uuidString)
        let directory = rootDirectory.appendingPathComponent(name)
        try ensureDirectory()
        try fileManager.createDirectory(at: staging, withIntermediateDirectories: false)
        var moved = false
        var saved = false
        defer {
            if !saved { try? fileManager.removeItem(at: moved ? directory : staging) }
        }
        let timestamp = now()
        var added: [CustomSpeakingSampleRecord] = []
        for (index, clip) in split.clips.enumerated() where clip.selected {
            let id = UUID()
            let filename = id.uuidString + ".caf"
            try await ClipAudio.export(clip, from: source, to: staging.appendingPathComponent(filename))
            var record = CustomSpeakingSampleRecord(id: id, confirmedText: clip.text.trimmingCharacters(in: .whitespacesAndNewlines),
                originalRecognizedText: nil, originalFileName: file, audioFileName: name + "/" + filename,
                duration: clip.duration, createdAt: timestamp, analysis: analysis)
            record.origin = SentenceOrigin(batch: batch, number: index + 1, start: clip.start, end: clip.end)
            added.append(record)
        }
        try Task.checkCancellation()
        try fileManager.moveItem(at: staging, to: directory)
        moved = true
        try Task.checkCancellation()
        try commit(added + records)
        saved = true
        return added
    }
}
