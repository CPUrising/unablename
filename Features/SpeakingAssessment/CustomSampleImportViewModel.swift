import Foundation
import Observation

@MainActor
@Observable
final class CustomSampleImportViewModel {
    enum Phase: Equatable {
        case idle
        case validating
        case recognizing(RecognitionEngine)
        case awaitingConfirmation
        case failed(String)
    }

    struct ConfirmationDraft: Equatable {
        let audioTempURL: URL
        let sourceFileName: String
        let duration: TimeInterval
        let qualityMetrics: AudioQualityMetrics?
        let qualityResult: AudioQualityResult
        var editableText: String
        var originalRecognizedText: String?
        var attempts: [RecognitionAttemptRecord]
        var isRemoteResult: Bool
        var hasRemoteResult: Bool
        var notice: String?
        var timings: [SpeechTiming] = []
    }

    private(set) var phase: Phase = .idle
    private(set) var draft: ConfirmationDraft?

    private let store: CustomSampleStoring
    private let speechRecognizer: SpeechRecognizing
    private let suppliedTranscriber: AudioTranscribing?
    private var audioTranscriber: AudioTranscribing? {
        suppliedTranscriber ?? Self.makeDefaultTranscriber()
    }
    private let durationProvider: (URL) -> TimeInterval?
    private let qualityProvider: @Sendable (URL) -> AudioQualityMetrics?
    private let tempDirectory: URL
    private let now: () -> Date
    private let fileManager: FileManager

    private var importTask: Task<Void, Never>?
    private var recognitionTask: Task<Void, Never>?
    private var tempFileURL: URL?

    nonisolated static func makeDefaultTranscriber() -> AudioTranscribing? {
        guard let configuration = try? ModelSettings.shared.load(.audio)?.audio else {
            return nil
        }
        return OpenAICompatibleAudioTranscriber(configuration: configuration)
    }

    init(
        store: CustomSampleStoring,
        speechRecognizer: SpeechRecognizing = SpeechFrameworkRecognizer(),
        audioTranscriber: AudioTranscribing? = nil,
        durationProvider: @escaping (URL) -> TimeInterval? = { AudioFileValidator.duration(of: $0) },
        qualityProvider: @escaping @Sendable (URL) -> AudioQualityMetrics? = { AudioQualityAnalyzer.measure(url: $0) },
        tempDirectory: URL = FileManager.default.temporaryDirectory,
        now: @escaping () -> Date = { Date() },
        fileManager: FileManager = .default
    ) {
        self.store = store
        self.speechRecognizer = speechRecognizer
        self.suppliedTranscriber = audioTranscriber
        self.durationProvider = durationProvider
        self.qualityProvider = qualityProvider
        self.tempDirectory = tempDirectory
        self.now = now
        self.fileManager = fileManager
    }

    var canUseRemoteRecognition: Bool { audioTranscriber != nil }

    var canRetryLocalRecognition: Bool {
        guard let draft else { return false }
        guard draft.duration <= CustomSampleImportPolicy.localMaxDuration else { return false }
        return !draft.attempts.contains { $0.engine == .local && $0.failureReason == nil }
    }

    var saveValidationIssue: CustomSampleImportPolicy.SaveTextIssue? {
        guard let draft else { return nil }
        return CustomSampleImportPolicy.validateSave(
            text: draft.editableText,
            originalRecognizedText: draft.originalRecognizedText,
            isRemoteResult: draft.isRemoteResult
        )
    }

    var canSave: Bool {
        draft != nil && saveValidationIssue == nil
    }

    var saveIssueMessage: String? {
        guard let draft, let issue = saveValidationIssue else { return nil }
        switch issue {
        case .empty:
            return "请输入目标句文本。"
        case .tooLong:
            let count = CustomSampleImportPolicy.wordCount(in: draft.editableText)
            if draft.isRemoteResult {
                return "目标句有 \(count) 词，超过 \(CustomSampleImportPolicy.remoteMaxWordCount) 词上限；可按句拆分或编辑精简。"
            }
            if draft.originalRecognizedText != nil, count > CustomSampleImportPolicy.localMaxWordCount {
                return "本机识别到 \(count) 词，超过 \(CustomSampleImportPolicy.localMaxWordCount) 词上限；可按句拆分、改用大模型识别或编辑精简。"
            }
            return "目标句有 \(count) 词，超过 \(CustomSampleImportPolicy.remoteMaxWordCount) 词上限；请编辑精简。"
        }
    }

    // MARK: - Actions

    func importAudio(from url: URL, allowManualSplit: Bool = false) {
        cancelTasks()
        cleanupTempFile()
        draft = nil
        phase = .validating

        importTask = Task { [weak self] in
            await self?.runImport(from: url, allowManualSplit: allowManualSplit)
        }
    }

    func updateEditableText(_ text: String) {
        draft?.editableText = text
    }

    func useRemoteRecognition() {
        guard let draft, let audioTranscriber else { return }
        recognitionTask?.cancel()
        let audioURL = draft.audioTempURL
        phase = .recognizing(.remote)
        recognitionTask = Task { [weak self] in
            await self?.runRemoteRecognition(using: audioTranscriber, audioURL: audioURL)
        }
    }

    func retryLocalRecognition() {
        guard let draft else { return }
        recognitionTask?.cancel()
        let audioURL = draft.audioTempURL
        recognitionTask = Task { [weak self] in
            await self?.runLocalRecognition(audioURL: audioURL)
        }
    }

    @discardableResult
    func save() -> CustomSpeakingSampleRecord? {
        guard let draft, saveValidationIssue == nil else { return nil }
        let trimmed = draft.editableText.trimmingCharacters(in: .whitespacesAndNewlines)
        let analysis = SampleAnalysisRecord(
            qualityMetrics: draft.qualityMetrics,
            qualityResult: draft.qualityResult,
            attempts: draft.attempts,
            manualEntry: draft.originalRecognizedText == nil
        )
        do {
            let record = try store.add(
                confirmedText: trimmed,
                originalRecognizedText: draft.originalRecognizedText,
                originalFileName: draft.sourceFileName,
                audioURL: draft.audioTempURL,
                duration: draft.duration,
                analysis: analysis
            )
            cleanupTempFile()
            self.draft = nil
            phase = .idle
            return record
        } catch {
            self.draft?.notice = (error as? LocalizedError)?.errorDescription ?? "保存自定义目标句失败，请重试。"
            return nil
        }
    }

    func cancel() {
        cancelTasks()
        cleanupTempFile()
        draft = nil
        phase = .idle
    }

    // MARK: - Private

    private func cancelTasks() {
        importTask?.cancel()
        importTask = nil
        recognitionTask?.cancel()
        recognitionTask = nil
    }

    private func cleanupTempFile() {
        if let tempFileURL {
            try? fileManager.removeItem(at: tempFileURL)
        }
        tempFileURL = nil
    }

    private func runImport(from url: URL, allowManualSplit: Bool) async {
        let didStartAccessing = url.startAccessingSecurityScopedResource()
        defer {
            if didStartAccessing {
                url.stopAccessingSecurityScopedResource()
            }
        }

        let sourceFileName = url.lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines)
        let fileExtension = url.pathExtension.isEmpty ? "m4a" : url.pathExtension.lowercased()
        let destination = tempDirectory
            .appendingPathComponent("custom-sample-import-\(UUID().uuidString).\(fileExtension)")
        do {
            try fileManager.copyItem(at: url, to: destination)
        } catch {
            guard !Task.isCancelled else { return }
            phase = .failed(SpeakingError.invalidAudioFile.errorDescription ?? "所选文件无法作为音频读取，请重新选择。")
            return
        }
        tempFileURL = destination
        guard !Task.isCancelled else { return }

        guard let duration = durationProvider(destination), duration > 0 else {
            cleanupTempFile()
            phase = .failed(SpeakingError.invalidAudioFile.errorDescription ?? "所选文件无法作为音频读取，请重新选择。")
            return
        }

        let route = CustomSampleImportPolicy.route(forDuration: duration)
        if route == .overLimit {
            cleanupTempFile()
            phase = .failed(CustomSampleImportPolicy.overDurationHint)
            return
        }
        if route == .remoteOnly, audioTranscriber == nil, !allowManualSplit {
            cleanupTempFile()
            phase = .failed(CustomSampleImportPolicy.remoteNotConfiguredHint)
            return
        }

        let metrics = await measureQuality(at: destination)
        guard !Task.isCancelled else { return }
        let qualityResult = metrics.map(AudioQualityAnalyzer.classify) ?? .acceptable
        if let hint = CustomSampleImportPolicy.qualityHint(for: qualityResult) {
            cleanupTempFile()
            phase = .failed(hint)
            return
        }

        let initialDraft = ConfirmationDraft(
            audioTempURL: destination,
            sourceFileName: sourceFileName.isEmpty ? CustomSpeakingSampleRecord.fallbackDisplayFileName : sourceFileName,
            duration: duration,
            qualityMetrics: metrics,
            qualityResult: qualityResult,
            editableText: "",
            originalRecognizedText: nil,
            attempts: [],
            isRemoteResult: false,
            hasRemoteResult: false,
            notice: nil
        )
        draft = initialDraft

        switch route {
        case .localOnly:
            await runLocalRecognition(audioURL: destination)
        case .remoteOnly:
            draft?.notice = audioTranscriber == nil ? "超过 60 秒且未配置模型转写。可以手动输入原文，或直接按句拆分再填入英文。" : "该音频超过 \(Int(CustomSampleImportPolicy.localMaxDuration)) 秒，本机识别不支持；可点击“使用大模型识别”（会把音频上传到配置的大模型服务），或重新选择更短的音频。"
            phase = .awaitingConfirmation
        case .overLimit:
            break
        }
    }

    private func measureQuality(at url: URL) async -> AudioQualityMetrics? {
        let provider = qualityProvider
        return await Task.detached(priority: .userInitiated) {
            provider(url)
        }.value
    }

    private func runLocalRecognition(audioURL: URL) async {
        phase = .recognizing(.local)

        let authorized = await speechRecognizer.requestAuthorization()
        guard !Task.isCancelled else { return }
        guard authorized else {
            appendAttempt(RecognitionAttemptRecord(
                date: now(),
                engine: .local,
                failureReason: "未开启语音识别权限。"
            ))
            draft?.notice = "未开启语音识别权限，可在系统设置中开启后重试，或使用大模型识别/手动输入目标句。"
            phase = .awaitingConfirmation
            return
        }

        do {
            let transcript: SpeechTranscript
            if let device = speechRecognizer as? SpeechFrameworkRecognizer {
                transcript = try await device.localDemonstration(audioURL)
            } else {
                transcript = try await speechRecognizer.transcribe(audioURL: audioURL)
            }
            guard !Task.isCancelled else { return }
            let trimmed = transcript.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                appendAttempt(RecognitionAttemptRecord(
                    date: now(),
                    engine: .local,
                    failureReason: "识别结果为空。"
                ))
                draft?.notice = "没有识别到有效英语内容，可重试、改用大模型识别或手动输入目标句。"
                phase = .awaitingConfirmation
                return
            }

            appendAttempt(RecognitionAttemptRecord(
                date: now(),
                engine: .local,
                rawText: trimmed,
                alternatives: transcript.alternativeTexts
            ))
            draft?.editableText = trimmed
            if draft?.originalRecognizedText == nil {
                draft?.originalRecognizedText = trimmed
            }
            draft?.timings = transcript.timings
            draft?.isRemoteResult = false
            let count = CustomSampleImportPolicy.wordCount(in: trimmed)
            if count > CustomSampleImportPolicy.localMaxWordCount {
                draft?.notice = "识别到 \(count) 词，超过本机 \(CustomSampleImportPolicy.localMaxWordCount) 词上限；可按句拆分、改用大模型识别或编辑精简。"
            } else {
                draft?.notice = nil
            }
            phase = .awaitingConfirmation
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            let reason = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            appendAttempt(RecognitionAttemptRecord(
                date: now(),
                engine: .local,
                failureReason: reason
            ))
            draft?.notice = "本机识别失败：\(reason) 可重试、改用大模型识别或手动输入目标句。"
            phase = .awaitingConfirmation
        }
    }

    private func runRemoteRecognition(using transcriber: AudioTranscribing, audioURL: URL) async {
        do {
            let text = try await transcriber.transcribe(audioURL: audioURL)
            guard !Task.isCancelled else { return }
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                handleRemoteFailure(reason: AudioTranscriptionError.emptyResult.errorDescription ?? "识别结果为空。")
                return
            }

            appendAttempt(RecognitionAttemptRecord(
                date: now(),
                engine: .remote,
                rawText: trimmed
            ))
            draft?.editableText = trimmed
            if draft?.originalRecognizedText == nil {
                draft?.originalRecognizedText = trimmed
            }
            draft?.timings = []
            draft?.isRemoteResult = true
            draft?.hasRemoteResult = true
            let count = CustomSampleImportPolicy.wordCount(in: trimmed)
            if count > CustomSampleImportPolicy.remoteMaxWordCount {
                draft?.notice = "大模型识别到 \(count) 词，超过 \(CustomSampleImportPolicy.remoteMaxWordCount) 词上限；可按句拆分或编辑精简。"
            } else {
                draft?.notice = nil
            }
            phase = .awaitingConfirmation
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            let reason = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            handleRemoteFailure(reason: reason)
        }
    }

    private func handleRemoteFailure(reason: String) {
        appendAttempt(RecognitionAttemptRecord(
            date: now(),
            engine: .remote,
            failureReason: reason
        ))
        draft?.notice = "大模型识别失败：\(reason) 可重试、重新选择音频或手动输入目标句。"
        phase = .awaitingConfirmation
    }

    private func appendAttempt(_ attempt: RecognitionAttemptRecord) {
        draft?.attempts.append(attempt)
    }
}
