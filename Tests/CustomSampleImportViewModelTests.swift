import Foundation
import Testing
@testable import EnglishCoach

private final class ImportMockSpeechRecognizer: SpeechRecognizing {
    var authorizationGranted = true
    var results: [Result<SpeechTranscript, Error>]
    var delayNanoseconds: UInt64 = 0
    private(set) var authorizationRequestCount = 0
    private(set) var transcribeCallCount = 0
    private(set) var lastTargetSentence: String?

    init(results: [Result<SpeechTranscript, Error>] = []) {
        self.results = results
    }

    func requestAuthorization() async -> Bool {
        authorizationRequestCount += 1
        return authorizationGranted
    }

    func transcribe(audioURL: URL, targetSentence: String) async throws -> SpeechTranscript {
        transcribeCallCount += 1
        lastTargetSentence = targetSentence
        if delayNanoseconds > 0 {
            try await Task.sleep(nanoseconds: delayNanoseconds)
        }
        guard !results.isEmpty else {
            return SpeechTranscript(text: "Hello there.")
        }
        return try results.removeFirst().get()
    }
}

private final class ImportMockTranscriber: AudioTranscribing {
    var result: Result<String, Error>
    private(set) var transcribeCallCount = 0

    init(result: Result<String, Error> = .success("Remote sentence.")) {
        self.result = result
    }

    func transcribe(audioURL: URL) async throws -> String {
        transcribeCallCount += 1
        return try result.get()
    }
}

@MainActor
private final class MockCustomSampleStore: CustomSampleStoring {
    var records: [CustomSpeakingSampleRecord] = []
    var storageWarning: String?
    var addError: Error?
    private(set) var addedTexts: [String] = []
    private(set) var addedOriginalTexts: [String?] = []
    private(set) var addedOriginalFileNames: [String?] = []
    private(set) var addedAnalyses: [SampleAnalysisRecord] = []

    func availableRecords() -> [CustomSpeakingSampleRecord] { records }

    func add(
        confirmedText: String,
        originalRecognizedText: String?,
        originalFileName: String?,
        audioURL: URL,
        duration: TimeInterval,
        analysis: SampleAnalysisRecord
    ) throws -> CustomSpeakingSampleRecord {
        if let addError { throw addError }
        addedTexts.append(confirmedText)
        addedOriginalTexts.append(originalRecognizedText)
        addedOriginalFileNames.append(originalFileName)
        addedAnalyses.append(analysis)
        let record = CustomSpeakingSampleRecord(
            confirmedText: confirmedText,
            originalRecognizedText: originalRecognizedText,
            originalFileName: originalFileName,
            audioFileName: "mock.m4a",
            duration: duration,
            analysis: analysis
        )
        records.insert(record, at: 0)
        return record
    }

    func delete(id: UUID) throws {}

    func appendEvaluation(sampleID: UUID, snapshot: EvaluationSnapshot) throws {}

    func updateLatestEvaluation(sampleID: UUID, snapshot: EvaluationSnapshot) throws {}

    func audioURL(for record: CustomSpeakingSampleRecord) -> URL {
        URL(fileURLWithPath: "/tmp/mock-\(record.audioFileName)")
    }
}

@MainActor
struct CustomSampleImportViewModelTests {
    private func words(_ count: Int) -> String {
        (0..<count).map { "word\($0)" }.joined(separator: " ")
    }

    private func makeTempDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("custom-import-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func makeSourceFile() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("custom-import-source-\(UUID().uuidString).m4a")
        try Data("fake-audio".utf8).write(to: url)
        return url
    }

    private func acceptableMetrics(duration: TimeInterval = 3) -> AudioQualityMetrics {
        AudioQualityMetrics(duration: duration, rmsDBFS: -20, silenceRatio: 0.1)
    }

    private func makeViewModel(
        store: MockCustomSampleStore,
        recognizer: ImportMockSpeechRecognizer,
        transcriber: ImportMockTranscriber? = nil,
        tempDirectory: URL,
        duration: TimeInterval = 3,
        metrics: AudioQualityMetrics? = nil
    ) -> CustomSampleImportViewModel {
        let metricsValue = metrics ?? acceptableMetrics(duration: duration)
        return CustomSampleImportViewModel(
            store: store,
            speechRecognizer: recognizer,
            audioTranscriber: transcriber,
            durationProvider: { _ in duration },
            qualityProvider: { _ in metricsValue },
            tempDirectory: tempDirectory
        )
    }

    private func waitUntil(
        timeout: TimeInterval = 2,
        _ condition: @escaping () -> Bool
    ) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() && Date() < deadline {
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
    }

    private func isFailed(_ phase: CustomSampleImportViewModel.Phase) -> Bool {
        if case .failed = phase { return true }
        return false
    }

    private func tempFileCount(in directory: URL) -> Int {
        (try? FileManager.default.contentsOfDirectory(atPath: directory.path).count) ?? 0
    }

    @Test("本机识别成功进入待确认且不携带目标句上下文")
    func importsLocallyAndAwaitsConfirmation() async throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let source = try makeSourceFile()
        defer { try? FileManager.default.removeItem(at: source) }
        let store = MockCustomSampleStore()
        let recognizer = ImportMockSpeechRecognizer(results: [
            .success(SpeechTranscript(text: " Hello there. ", alternativeTexts: ["Hello their."])),
        ])
        let viewModel = makeViewModel(
            store: store,
            recognizer: recognizer,
            tempDirectory: tempDir,
            duration: 12
        )

        viewModel.importAudio(from: source)
        await waitUntil { viewModel.phase == .awaitingConfirmation }

        #expect(viewModel.phase == .awaitingConfirmation)
        let draft = try #require(viewModel.draft)
        #expect(draft.editableText == "Hello there.")
        #expect(draft.originalRecognizedText == "Hello there.")
        #expect(draft.isRemoteResult == false)
        #expect(draft.hasRemoteResult == false)
        #expect(draft.notice == nil)
        #expect(draft.attempts.count == 1)
        #expect(draft.attempts.first?.engine == .local)
        #expect(draft.attempts.first?.rawText == "Hello there.")
        #expect(draft.attempts.first?.alternatives == ["Hello their."])
        #expect(recognizer.lastTargetSentence == "")
        #expect(recognizer.transcribeCallCount == 1)
        #expect(store.addedTexts.isEmpty)
        #expect(FileManager.default.fileExists(atPath: draft.audioTempURL.path))
    }

    @Test("质量不合格时不进入识别并清理临时文件")
    func rejectsPoorQualityAudioBeforeRecognition() async throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let source = try makeSourceFile()
        defer { try? FileManager.default.removeItem(at: source) }
        let store = MockCustomSampleStore()
        let recognizer = ImportMockSpeechRecognizer()
        let viewModel = makeViewModel(
            store: store,
            recognizer: recognizer,
            tempDirectory: tempDir,
            duration: 3,
            metrics: AudioQualityMetrics(duration: 3, rmsDBFS: -60, silenceRatio: 0.2)
        )

        viewModel.importAudio(from: source)
        await waitUntil { self.isFailed(viewModel.phase) }

        #expect(viewModel.phase == .failed("音频音量太低，请上传更清晰的示范音频。"))
        #expect(viewModel.draft == nil)
        #expect(recognizer.authorizationRequestCount == 0)
        #expect(recognizer.transcribeCallCount == 0)
        #expect(tempFileCount(in: tempDir) == 0)
    }

    @Test("超过 60 秒需要大模型识别，未配置时提示失败")
    func overSixtySecondsRequiresRemoteRecognition() async throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let source = try makeSourceFile()
        defer { try? FileManager.default.removeItem(at: source) }
        let recognizer = ImportMockSpeechRecognizer()

        let unconfigured = makeViewModel(
            store: MockCustomSampleStore(),
            recognizer: recognizer,
            transcriber: nil,
            tempDirectory: tempDir,
            duration: 90
        )
        unconfigured.importAudio(from: source)
        await waitUntil { self.isFailed(unconfigured.phase) }

        #expect(unconfigured.phase == .failed(CustomSampleImportPolicy.remoteNotConfiguredHint))
        #expect(unconfigured.draft == nil)
        #expect(recognizer.authorizationRequestCount == 0)
        #expect(tempFileCount(in: tempDir) == 0)

        unconfigured.importAudio(from: source, allowManualSplit: true)
        await waitUntil { unconfigured.phase == .awaitingConfirmation }
        #expect(unconfigured.draft?.duration == 90)
        #expect(unconfigured.draft?.notice?.contains("按句拆分") == true)
        #expect(recognizer.authorizationRequestCount == 0)
        unconfigured.cancel()
        #expect(tempFileCount(in: tempDir) == 0)

        let transcriber = ImportMockTranscriber()
        let configured = makeViewModel(
            store: MockCustomSampleStore(),
            recognizer: recognizer,
            transcriber: transcriber,
            tempDirectory: tempDir,
            duration: 90
        )
        configured.importAudio(from: source)
        await waitUntil { configured.phase == .awaitingConfirmation }

        #expect(configured.phase == .awaitingConfirmation)
        #expect(configured.draft?.editableText == "")
        #expect(configured.draft?.notice?.contains("超过 60 秒") == true)
        #expect(configured.canUseRemoteRecognition)
        #expect(configured.canRetryLocalRecognition == false)
        #expect(recognizer.authorizationRequestCount == 0)
        #expect(tempFileCount(in: tempDir) == 1)
    }

    @Test("保存成功后清理临时文件并写入确认文本与分析记录")
    func savePersistsAndCleansTemp() async throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let source = try makeSourceFile()
        defer { try? FileManager.default.removeItem(at: source) }
        let store = MockCustomSampleStore()
        let recognizer = ImportMockSpeechRecognizer(results: [
            .success(SpeechTranscript(text: "Hello there.")),
        ])
        let viewModel = makeViewModel(
            store: store,
            recognizer: recognizer,
            tempDirectory: tempDir,
            duration: 12
        )

        viewModel.importAudio(from: source)
        await waitUntil { viewModel.phase == .awaitingConfirmation }
        let tempURL = try #require(viewModel.draft?.audioTempURL)
        #expect(viewModel.draft?.sourceFileName == source.lastPathComponent)

        viewModel.updateEditableText("Hello there, friend.")
        let record = try #require(viewModel.save())

        #expect(record.confirmedText == "Hello there, friend.")
        #expect(record.originalRecognizedText == "Hello there.")
        #expect(record.originalFileName == source.lastPathComponent)
        #expect(record.displayFileName == source.lastPathComponent)
        #expect(store.addedTexts == ["Hello there, friend."])
        #expect(store.addedOriginalTexts == ["Hello there."])
        #expect(store.addedOriginalFileNames == [source.lastPathComponent])
        let analysis = try #require(store.addedAnalyses.last)
        #expect(analysis.manualEntry == false)
        #expect(analysis.qualityResult == .acceptable)
        #expect(analysis.qualityMetrics != nil)
        #expect(analysis.attempts.count == 1)
        #expect(viewModel.phase == .idle)
        #expect(viewModel.draft == nil)
        #expect(!FileManager.default.fileExists(atPath: tempURL.path))
        #expect(tempFileCount(in: tempDir) == 0)
    }

    @Test("取消确认与识别中取消都会清理临时文件并重置")
    func cancelCleansTempAndResets() async throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let source = try makeSourceFile()
        defer { try? FileManager.default.removeItem(at: source) }
        let recognizer = ImportMockSpeechRecognizer()
        let viewModel = makeViewModel(
            store: MockCustomSampleStore(),
            recognizer: recognizer,
            tempDirectory: tempDir
        )

        viewModel.importAudio(from: source)
        await waitUntil { viewModel.phase == .awaitingConfirmation }
        #expect(tempFileCount(in: tempDir) == 1)

        viewModel.cancel()

        #expect(viewModel.phase == .idle)
        #expect(viewModel.draft == nil)
        #expect(tempFileCount(in: tempDir) == 0)

        let slowRecognizer = ImportMockSpeechRecognizer()
        slowRecognizer.delayNanoseconds = 200_000_000
        let slowViewModel = makeViewModel(
            store: MockCustomSampleStore(),
            recognizer: slowRecognizer,
            tempDirectory: tempDir
        )
        slowViewModel.importAudio(from: source)
        await waitUntil {
            if case .recognizing(.local) = slowViewModel.phase { return true }
            return false
        }
        #expect(tempFileCount(in: tempDir) == 1)

        slowViewModel.cancel()
        try? await Task.sleep(nanoseconds: 300_000_000)

        #expect(slowViewModel.phase == .idle)
        #expect(slowViewModel.draft == nil)
        #expect(tempFileCount(in: tempDir) == 0)
    }

    @Test("语音权限被拒时提示并可手动输入保存")
    func permissionDeniedAllowsManualEntry() async throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let source = try makeSourceFile()
        defer { try? FileManager.default.removeItem(at: source) }
        let store = MockCustomSampleStore()
        let recognizer = ImportMockSpeechRecognizer()
        recognizer.authorizationGranted = false
        let transcript = ImportMockTranscriber()
        let viewModel = makeViewModel(
            store: store,
            recognizer: recognizer,
            transcriber: transcript,
            tempDirectory: tempDir,
            duration: 5
        )

        viewModel.importAudio(from: source)
        await waitUntil { viewModel.phase == .awaitingConfirmation }

        #expect(viewModel.phase == .awaitingConfirmation)
        #expect(viewModel.draft?.editableText == "")
        #expect(viewModel.draft?.notice?.contains("权限") == true)
        #expect(viewModel.draft?.attempts.first?.failureReason?.contains("权限") == true)
        #expect(viewModel.canRetryLocalRecognition)
        #expect(viewModel.canUseRemoteRecognition)
        #expect(viewModel.saveValidationIssue == .empty)
        #expect(viewModel.save() == nil)
        #expect(store.addedTexts.isEmpty)

        viewModel.updateEditableText("Manual sentence.")
        let record = try #require(viewModel.save())

        #expect(record.confirmedText == "Manual sentence.")
        #expect(store.addedOriginalTexts == [nil])
        #expect(store.addedAnalyses.last?.manualEntry == true)
        #expect(store.addedAnalyses.last?.attempts.first?.failureReason?.contains("权限") == true)
    }

    @Test("权限开启后可重试本机识别")
    func retryLocalRecognitionAfterPermissionGranted() async throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let source = try makeSourceFile()
        defer { try? FileManager.default.removeItem(at: source) }
        let recognizer = ImportMockSpeechRecognizer()
        recognizer.authorizationGranted = false
        let viewModel = makeViewModel(
            store: MockCustomSampleStore(),
            recognizer: recognizer,
            tempDirectory: tempDir
        )

        viewModel.importAudio(from: source)
        await waitUntil { viewModel.phase == .awaitingConfirmation }

        recognizer.authorizationGranted = true
        recognizer.results = [.success(SpeechTranscript(text: "Hello again."))]
        viewModel.retryLocalRecognition()
        await waitUntil { viewModel.draft?.editableText == "Hello again." }

        #expect(viewModel.phase == .awaitingConfirmation)
        #expect(viewModel.draft?.editableText == "Hello again.")
        #expect(viewModel.draft?.notice == nil)
        #expect(viewModel.draft?.attempts.count == 2)
        #expect(viewModel.draft?.attempts.last?.failureReason == nil)
        #expect(viewModel.draft?.attempts.last?.rawText == "Hello again.")
        #expect(viewModel.canRetryLocalRecognition == false)
    }

    @Test("本机识别失败提示原因，并可改用大模型识别")
    func localFailureFallsBackToRemote() async throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let source = try makeSourceFile()
        defer { try? FileManager.default.removeItem(at: source) }
        let store = MockCustomSampleStore()
        let recognizer = ImportMockSpeechRecognizer(results: [
            .failure(SpeakingError.speechRecognitionFailed("识别服务异常")),
        ])
        let transcriber = ImportMockTranscriber(result: .success("Remote lesson sentence."))
        let viewModel = makeViewModel(
            store: store,
            recognizer: recognizer,
            transcriber: transcriber,
            tempDirectory: tempDir
        )

        viewModel.importAudio(from: source)
        await waitUntil { viewModel.phase == .awaitingConfirmation }

        #expect(viewModel.draft?.editableText == "")
        #expect(viewModel.draft?.notice?.contains("本机识别失败") == true)
        #expect(viewModel.draft?.notice?.contains("识别服务异常") == true)
        #expect(viewModel.draft?.attempts.first?.failureReason?.contains("识别服务异常") == true)
        #expect(viewModel.canRetryLocalRecognition)

        viewModel.useRemoteRecognition()
        await waitUntil { viewModel.draft?.editableText == "Remote lesson sentence." }

        #expect(viewModel.phase == .awaitingConfirmation)
        #expect(viewModel.draft?.editableText == "Remote lesson sentence.")
        #expect(viewModel.draft?.originalRecognizedText == "Remote lesson sentence.")
        #expect(viewModel.draft?.isRemoteResult == true)
        #expect(viewModel.draft?.hasRemoteResult == true)
        #expect(viewModel.draft?.notice == nil)
        #expect(viewModel.draft?.attempts.count == 2)
        #expect(viewModel.draft?.attempts.last?.engine == .remote)
        #expect(viewModel.draft?.attempts.last?.rawText == "Remote lesson sentence.")
        #expect(transcriber.transcribeCallCount == 1)

        let record = try #require(viewModel.save())
        #expect(record.confirmedText == "Remote lesson sentence.")
        #expect(store.addedOriginalTexts == ["Remote lesson sentence."])
    }

    @Test("本机识别为空提示并可手动输入")
    func emptyLocalTranscriptShowsNotice() async throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let source = try makeSourceFile()
        defer { try? FileManager.default.removeItem(at: source) }
        let recognizer = ImportMockSpeechRecognizer(results: [
            .success(SpeechTranscript(text: "   ")),
        ])
        let viewModel = makeViewModel(
            store: MockCustomSampleStore(),
            recognizer: recognizer,
            tempDirectory: tempDir
        )

        viewModel.importAudio(from: source)
        await waitUntil { viewModel.phase == .awaitingConfirmation }

        #expect(viewModel.phase == .awaitingConfirmation)
        #expect(viewModel.draft?.editableText == "")
        #expect(viewModel.draft?.notice?.contains("没有识别到有效英语内容") == true)
        #expect(viewModel.draft?.attempts.first?.failureReason == "识别结果为空。")
    }

    @Test("大模型识别失败提示原因并保留手动输入")
    func remoteFailureShowsNoticeAndKeepsDraft() async throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let source = try makeSourceFile()
        defer { try? FileManager.default.removeItem(at: source) }
        let recognizer = ImportMockSpeechRecognizer(results: [
            .failure(SpeakingError.speechRecognitionFailed("识别服务异常")),
        ])
        let transcriber = ImportMockTranscriber(result: .failure(LLMError.network("offline")))
        let viewModel = makeViewModel(
            store: MockCustomSampleStore(),
            recognizer: recognizer,
            transcriber: transcriber,
            tempDirectory: tempDir
        )

        viewModel.importAudio(from: source)
        await waitUntil { viewModel.phase == .awaitingConfirmation }
        viewModel.useRemoteRecognition()
        await waitUntil { viewModel.draft?.attempts.count == 2 }

        #expect(viewModel.phase == .awaitingConfirmation)
        #expect(viewModel.draft?.editableText == "")
        #expect(viewModel.draft?.isRemoteResult == false)
        #expect(viewModel.draft?.notice?.contains("大模型识别失败") == true)
        #expect(viewModel.draft?.notice?.contains("offline") == true)
        #expect(viewModel.draft?.attempts.last?.engine == .remote)
        #expect(viewModel.draft?.attempts.last?.failureReason?.contains("offline") == true)
        let tempURL = try #require(viewModel.draft?.audioTempURL)
        #expect(FileManager.default.fileExists(atPath: tempURL.path))

        viewModel.updateEditableText("Manual sentence.")
        #expect(viewModel.canSave)
    }

    @Test("本机识别原文超过 30 词时不可直接保存，编辑精简后可保存")
    func localWordLimitPreventsDirectSave() async throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let source = try makeSourceFile()
        defer { try? FileManager.default.removeItem(at: source) }
        let store = MockCustomSampleStore()
        let recognizer = ImportMockSpeechRecognizer(results: [
            .success(SpeechTranscript(text: words(31))),
        ])
        let viewModel = makeViewModel(
            store: store,
            recognizer: recognizer,
            tempDirectory: tempDir
        )

        viewModel.importAudio(from: source)
        await waitUntil { viewModel.phase == .awaitingConfirmation }

        #expect(viewModel.draft?.editableText == words(31))
        #expect(viewModel.draft?.notice?.contains("超过本机 30 词上限") == true)
        #expect(viewModel.saveValidationIssue == .tooLong)
        #expect(viewModel.canSave == false)
        #expect(viewModel.saveIssueMessage?.contains("30") == true)
        #expect(viewModel.save() == nil)
        #expect(store.addedTexts.isEmpty)
        let tempURL = try #require(viewModel.draft?.audioTempURL)
        #expect(FileManager.default.fileExists(atPath: tempURL.path))

        viewModel.updateEditableText(words(30))
        #expect(viewModel.canSave)
        let record = try #require(viewModel.save())
        #expect(record.confirmedText == words(30))
        #expect(store.addedTexts == [words(30)])
    }

    @Test("大模型结果超过 120 词时不可直接保存")
    func remoteWordLimitPreventsDirectSave() async throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let source = try makeSourceFile()
        defer { try? FileManager.default.removeItem(at: source) }
        let store = MockCustomSampleStore()
        let recognizer = ImportMockSpeechRecognizer()
        let transcriber = ImportMockTranscriber(result: .success(words(121)))
        let viewModel = makeViewModel(
            store: store,
            recognizer: recognizer,
            transcriber: transcriber,
            tempDirectory: tempDir,
            duration: 90
        )

        viewModel.importAudio(from: source)
        await waitUntil { viewModel.phase == .awaitingConfirmation }
        viewModel.useRemoteRecognition()
        await waitUntil { viewModel.draft?.editableText == words(121) }

        #expect(viewModel.phase == .awaitingConfirmation)
        #expect(viewModel.draft?.notice?.contains("超过 120 词上限") == true)
        #expect(viewModel.saveValidationIssue == .tooLong)
        #expect(viewModel.save() == nil)
        #expect(store.addedTexts.isEmpty)

        viewModel.updateEditableText(words(120))
        #expect(viewModel.canSave)
        let record = try #require(viewModel.save())
        #expect(record.confirmedText == words(120))
    }

    @Test("保存失败保留草稿与临时文件，重试可成功")
    func saveFailureKeepsDraftAndTemp() async throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let source = try makeSourceFile()
        defer { try? FileManager.default.removeItem(at: source) }
        let store = MockCustomSampleStore()
        store.addError = CustomSampleStoreError.writeFailed
        let recognizer = ImportMockSpeechRecognizer(results: [
            .success(SpeechTranscript(text: "Hello there.")),
        ])
        let viewModel = makeViewModel(
            store: store,
            recognizer: recognizer,
            tempDirectory: tempDir
        )

        viewModel.importAudio(from: source)
        await waitUntil { viewModel.phase == .awaitingConfirmation }
        let tempURL = try #require(viewModel.draft?.audioTempURL)

        #expect(viewModel.save() == nil)
        #expect(viewModel.phase == .awaitingConfirmation)
        #expect(viewModel.draft?.editableText == "Hello there.")
        #expect(viewModel.draft?.notice?.contains("保存本机自定义音频记录失败") == true)
        #expect(FileManager.default.fileExists(atPath: tempURL.path))
        #expect(store.addedTexts.isEmpty)

        store.addError = nil
        let record = try #require(viewModel.save())
        #expect(record.confirmedText == "Hello there.")
        #expect(store.addedTexts == ["Hello there."])
        #expect(viewModel.phase == .idle)
        #expect(!FileManager.default.fileExists(atPath: tempURL.path))
    }
}
