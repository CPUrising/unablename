import Foundation
import Observation

@MainActor
@Observable
final class SpeakingAssessmentViewModel {
    enum Phase: Equatable {
        case ready
        case recording
        case preview
        case processing
        case result
    }

    enum AdviceState: Equatable {
        case idle
        case loading
        case done
        case fallback
    }

    private let builtInSamples: [SpeakingSample]
    private(set) var samples: [SpeakingSample]
    private(set) var selectedSample: SpeakingSample?
    var phase: Phase = .ready
    var recordingDuration: TimeInterval = 0
    var transcript: String = ""
    var assessment: SpeakingAssessmentResult?
    var advice: String = ""
    var adviceState: AdviceState = .idle
    var errorMessage: String?
    var isPermissionAlertPresented = false
    var permissionAlertMessage = "录音评测需要麦克风与语音识别权限，请在系统设置中允许访问。"
    private(set) var userAudioURL: URL?
    private(set) var attempts: [SpeakingAssessmentResult] = []
    private(set) var isConverged = false
    private(set) var hasChosenCurrentResult = false
    private(set) var isSavedToMistakeBook = false

    let demonstrationPlayer: DemonstrationPlaying
    private let userAudioPlayer: UserAudioPlaying
    private let audioRecorder: AudioRecording
    private let speechRecognizer: SpeechRecognizing
    private let advisorProvider: () throws -> SpeakingAdvising
    private let qualityAnalyzer: @Sendable (URL) -> AudioQualityResult
    private let mistakeBook: (any MistakeBookSaving)?
    let customStore: CustomSampleStoring?
    private let maxRecordingDuration: TimeInterval
    private let timerInterval: TimeInterval

    private var recordingTimerTask: Task<Void, Never>?
    private var processingTask: Task<Void, Never>?
    private var adviceTask: Task<Void, Never>?
    private var recordingStartedAt: Date?
    private let history: LearningHistory?
    private(set) var historyFailed = false
    private var activeEvaluationSampleID: UUID?
    private var activeEvaluationSnapshotID: UUID?
    private var evaluationDate: Date?
    private(set) var readingDates: [String: Date] = [:]

    init(
        samples: [SpeakingSample] = [],
        audioRecorder: AudioRecording? = nil,
        speechRecognizer: SpeechRecognizing? = nil,
        demonstrationPlayer: DemonstrationPlaying? = nil,
        userAudioPlayer: UserAudioPlaying? = nil,
        maxRecordingDuration: TimeInterval = 60,
        timerInterval: TimeInterval = 0.1,
        advisorProvider: @escaping () throws -> SpeakingAdvising = {
            let configuration = try ModelSettings.shared.chatConfiguration()
            return OpenAICompatibleSpeakingAdvisor(configuration: configuration)
        },
        qualityAnalyzer: @escaping @Sendable (URL) -> AudioQualityResult = {
            AudioQualityAnalyzer.analyze(url: $0)
        },
        mistakeBook: (any MistakeBookSaving)? = nil,
        customStore: CustomSampleStoring? = nil,
        history: LearningHistory? = nil
    ) {
        self.builtInSamples = samples
        self.samples = samples
        self.selectedSample = samples.first
        self.customStore = customStore
        self.history = history
        var dates = history?.latestReadingDates ?? [:]
        for record in customStore?.records ?? [] {
            dates[SpeakingSample.customKey(record.id)] = record.evaluationHistory.map(\.date).max()
        }
        self.readingDates = dates
        self.audioRecorder = audioRecorder ?? SystemAudioRecorder()
        self.speechRecognizer = speechRecognizer ?? SpeechFrameworkRecognizer()
        self.demonstrationPlayer = demonstrationPlayer ?? DemonstrationPlayer()
        self.userAudioPlayer = userAudioPlayer ?? UserAudioPlayer()
        self.maxRecordingDuration = maxRecordingDuration
        self.timerInterval = timerInterval
        self.advisorProvider = advisorProvider
        self.qualityAnalyzer = qualityAnalyzer
        self.mistakeBook = mistakeBook
        reloadSamples()
        if let first = self.samples.first {
            selectedSample = first
        }
    }

    private var pendingRecording: UUID?
    private var playbackID: UUID?
    private var importedReading = false
    var isStartingRecording: Bool { pendingRecording != nil }

    var isRecording: Bool { phase == .recording }
    var isProcessing: Bool { phase == .processing }
    var isPlayingDemo: Bool { demonstrationPlayer.isPlaying }
    var hasResult: Bool { assessment != nil }
    var hasUserAudio: Bool { userAudioURL != nil }
    var isPlayingUserAudio: Bool { userAudioPlayer.isPlaying }
    var canSaveToMistakeBook: Bool { assessment != nil && mistakeBook != nil }
    var storageWarning: String? { customStore?.storageWarning }

    /// 首次结果含未确认词且尚未收敛：提示可重录整句（也可先看当前结果）
    var needsRetryPrompt: Bool {
        AttemptConvergence.needsRetryPrompt(
            attempts: attempts,
            hasChosenCurrentResult: hasChosenCurrentResult
        )
    }

    private var isAwaitingRetryAttempt: Bool {
        needsRetryPrompt
    }

    var isPracticePresented = false
    private(set) var practicePlan: PracticePlan?

    var canStartPractice: Bool {
        assessment != nil && selectedSample?.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
    }

    func startPractice() {
        guard let assessment, let selectedSample,
              let plan = PracticePlanBuilder.makePlan(sentence: selectedSample.text, result: assessment) else { return }
        demonstrationPlayer.stop()
        playbackID = nil
        userAudioPlayer.stop()
        practicePlan = plan
        isPracticePresented = true
    }

    func finishPractice() {
        isPracticePresented = false
        practicePlan = nil
    }

    func prepareRetake() {
        finishPractice()
        retryRecording()
    }

    func selectSample(_ sample: SpeakingSample) {
        guard sample != selectedSample else { return }
        cancelAll()
        resetAttemptState()
        selectedSample = sample
        resetResult()
        phase = .ready
    }

    /// 上传确认保存后：刷新统一目标句列表并选中新保存的目标句
    func handleCustomSampleSaved(_ record: CustomSpeakingSampleRecord) {
        reloadSamples()
        if let sample = samples.first(where: { $0.customID == record.id }) {
            selectSample(sample)
        }
    }

    /// 删除自定义目标句；若删除的是当前选中句，回退到统一目标句列表第一项并清理本页状态
    func deleteCustomSample(id: UUID) {
        guard let customStore else { return }
        let wasSelected = selectedSample?.customID == id
        do {
            try customStore.delete(id: id)
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "删除自定义目标句失败，请重试。"
            return
        }
        if wasSelected {
            cancelAll()
            resetAttemptState()
            resetResult()
            phase = .ready
        }
        reloadSamples()
        errorMessage = nil
    }

    func toggleDemonstration() {
        guard let selectedSample else { return }
        if demonstrationPlayer.isPlaying {
            demonstrationPlayer.stop()
            return
        }
        guard phase != .recording else { return }
        playbackID = nil
        userAudioPlayer.stop()
        demonstrationPlayer.play(
            audioURL: selectedSample.demoAudioURL(),
            fallbackText: selectedSample.text
        )
    }

    func stopForWordPlayback() {
        playbackID = nil
        userAudioPlayer.stop()
        demonstrationPlayer.stop()
    }

    func toggleUserAudioPlayback() {
        guard let userAudioURL else { return }
        if userAudioPlayer.isPlaying {
            playbackID = nil
            userAudioPlayer.stop()
            return
        }
        demonstrationPlayer.stop()
        let id = UUID()
        playbackID = id
        if phase == .preview { errorMessage = nil }
        userAudioPlayer.play(url: userAudioURL) { [weak self] success in
            guard let self, self.playbackID == id else { return }
            self.playbackID = nil
            if !success {
                self.errorMessage = self.phase == .preview
                    ? "回听未完成，可以直接评测或重新播放。"
                    : "播放未完成，请重新播放。"
            }
        }
    }

    private func preview(_ output: RecordingOutput) {
        userAudioURL = output.url
        recordingDuration = output.duration
        phase = .preview
    }

    func confirmReading() {
        guard phase == .preview, let url = userAudioURL else { return }
        playbackID = nil
        userAudioPlayer.stop()
        errorMessage = nil
        phase = .processing
        let output = RecordingOutput(url: url, duration: recordingDuration)
        processingTask = Task { [weak self] in
            guard !Task.isCancelled else { return }
            await self?.recognizeAndScore(output)
        }
    }

    func startRecording() async {
        await beginRecording(isRetryAttempt: phase == .preview && isAwaitingRetryAttempt)
    }

    /// 重录提示中的"重录整句"：作为第二次尝试录音
    func retryWithRecording() async {
        await beginRecording(isRetryAttempt: true)
    }

    func stopRecording() {
        stopRecordingAndProcess()
    }

    func importAudioFile(from url: URL) async {
        guard selectedSample != nil else { return }
        guard !isStartingRecording, phase != .recording, phase != .processing else { return }
        demonstrationPlayer.stop()
        cancelTasks()
        clearUserAudio()
        if isAwaitingRetryAttempt {
            resetResult()
        } else {
            resetAttemptState()
            resetResult()
        }
        phase = .ready

        let didStartAccessing = url.startAccessingSecurityScopedResource()
        defer {
            if didStartAccessing {
                url.stopAccessingSecurityScopedResource()
            }
        }

        let fileExtension = url.pathExtension.isEmpty ? "m4a" : url.pathExtension
        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent("speaking-import-\(UUID().uuidString).\(fileExtension)")

        do {
            try FileManager.default.copyItem(at: url, to: destination)
        } catch {
            errorMessage = SpeakingError.invalidAudioFile.errorDescription
            return
        }

        guard let duration = AudioFileValidator.duration(of: destination) else {
            try? FileManager.default.removeItem(at: destination)
            errorMessage = SpeakingError.invalidAudioFile.errorDescription
            return
        }

        guard !Task.isCancelled else {
            try? FileManager.default.removeItem(at: destination)
            return
        }
        importedReading = true
        preview(RecordingOutput(url: destination, duration: duration))
    }

    func handleFileImportFailure(_ error: Error) {
        let nsError = error as NSError
        if nsError.domain == NSCocoaErrorDomain && nsError.code == NSUserCancelledError {
            return
        }
        errorMessage = SpeakingError.invalidAudioFile.errorDescription
        phase = .ready
    }

    /// 重新录音：清空结果、尝试次数与重录提示，回到可录音状态
    func retryRecording() {
        resetAttemptState()
        cancelAll()
        audioRecorder.cancel()
        demonstrationPlayer.stop()
        resetResult()
        phase = .ready
    }

    /// "先看当前结果"：保留当前结果继续，不再提示重录
    func keepCurrentResult() {
        hasChosenCurrentResult = true
    }

    /// 可选人工改判入口：仅针对未确认词，改判后重算并重新生成建议
    func overrideWord(id: Int, decision: WordOverride.Decision) {
        guard let current = assessment,
              let updated = WordOverride.override(result: current, wordID: id, decision: decision) else {
            return
        }
        attempts = attempts.map { $0 == current ? updated : $0 }
        assessment = updated
        recordEvaluationHistory(for: updated)
        startAdvice(for: updated)
    }

    /// 把当前评测结果加入错题本；成功后再点击不会重复保存
    func saveToMistakeBook() {
        guard let selectedSample else { return }
        guard let assessment, !isSavedToMistakeBook, let mistakeBook else { return }
        do {
            try mistakeBook.saveSpeakingResult(assessment, sample: selectedSample)
            isSavedToMistakeBook = true
            errorMessage = nil
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "保存到错题本失败，请重试。"
        }
    }

    func cancelAll() {
        demonstrationPlayer.stop()
        cancelTasks()
        clearUserAudio()
        if phase != .result { resetAttemptState() }

        if phase == .recording {
            audioRecorder.cancel()
        }

        if adviceState == .loading, let assessment {
            if advice.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                useLocalAdvice(for: assessment)
            } else {
                adviceState = .done
            }
        }

        if phase == .recording || phase == .processing || phase == .preview {
            phase = .ready
        }
    }

    // MARK: - Private

    private func beginRecording(isRetryAttempt: Bool) async {
        guard selectedSample != nil else { return }
        guard !isStartingRecording, phase == .ready || phase == .result || phase == .preview else { return }
        demonstrationPlayer.stop()
        cancelTasks()
        clearUserAudio()
        if isRetryAttempt {
            resetResult()
        } else {
            resetAttemptState()
            resetResult()
        }
        phase = .ready

        let id = UUID()
        pendingRecording = id
        defer { if pendingRecording == id { pendingRecording = nil } }
        let granted = await audioRecorder.requestPermissions()
        guard pendingRecording == id, !Task.isCancelled else { return }
        guard granted else {
            permissionAlertMessage = "录音评测需要麦克风与语音识别权限，请在系统设置中允许访问。"
            isPermissionAlertPresented = true
            errorMessage = SpeakingError.permissionDenied.errorDescription
            return
        }

        do {
            try await audioRecorder.start()
        } catch {
            guard pendingRecording == id, !Task.isCancelled else { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "录音失败，请重试。"
            phase = .ready
            return
        }

        guard pendingRecording == id else { return }
        guard !Task.isCancelled else {
            audioRecorder.cancel()
            return
        }
        phase = .recording
        recordingDuration = 0
        startRecordingTimer()
    }

    private func stopRecordingAndProcess() {
        guard phase == .recording else { return }
        phase = .processing
        recordingTimerTask?.cancel()
        recordingTimerTask = nil
        processingTask?.cancel()

        processingTask = Task { [weak self] in
            guard let self else { return }
            let output = await self.audioRecorder.stop()
            guard !Task.isCancelled, self.phase == .processing else {
                if let output { try? FileManager.default.removeItem(at: output.url) }
                return
            }
            guard let output else {
                self.errorMessage = SpeakingError.recordingFailed("未取得录音数据").errorDescription
                self.phase = .ready
                return
            }
            self.preview(output)
        }
    }

    private func startRecordingTimer() {
        recordingTimerTask?.cancel()
        recordingStartedAt = Date()
        recordingTimerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(max(0.01, self?.timerInterval ?? 0.1) * 1_000_000_000))
                guard !Task.isCancelled, let self, self.phase == .recording else { return }
                let elapsed = Date().timeIntervalSince(self.recordingStartedAt ?? Date())
                self.recordingDuration = min(elapsed, self.maxRecordingDuration)
                if elapsed >= self.maxRecordingDuration {
                    self.stopRecordingAndProcess()
                    return
                }
            }
        }
    }

    private func recognizeAndScore(_ output: RecordingOutput) async {
        guard let selectedSample else { return }
        if importedReading {
            let authorized = await speechRecognizer.requestAuthorization()
            guard !Task.isCancelled, phase == .processing else { return }
            guard authorized else {
                clearUserAudio()
                phase = .ready
                permissionAlertMessage = "评测朗读文件需要语音识别权限，请在系统设置中允许访问。"
                isPermissionAlertPresented = true
                errorMessage = SpeakingError.speechPermissionDenied.errorDescription
                return
            }
        }
        let qualityAnalyzer = self.qualityAnalyzer
        let quality = await Task.detached(priority: .userInitiated) {
            qualityAnalyzer(output.url)
        }.value
        guard !Task.isCancelled, phase == .processing else { return }
        if let hint = qualityHint(for: quality) {
            errorMessage = hint
            phase = .ready
            return
        }

        do {
            let transcript = try await speechRecognizer.transcribe(
                audioURL: output.url,
                targetSentence: selectedSample.text
            )
            guard !Task.isCancelled, phase == .processing else { return }

            let trimmed = transcript.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                errorMessage = SpeakingError.emptyTranscript.errorDescription
                phase = .ready
                return
            }

            let result = SpeakingScorer.score(
                reference: selectedSample.text,
                recognized: transcript.text,
                duration: output.duration,
                averagePauseDuration: transcript.averagePauseDuration,
                alternativeTexts: transcript.alternativeTexts
            )
            guard !Task.isCancelled, phase == .processing else { return }

            let finalResult = recordAttempt(result)
            self.transcript = finalResult.recognizedText
            assessment = finalResult
            phase = .result
            recordEvaluationHistory(for: finalResult)
            startAdvice(for: finalResult)
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, phase == .processing else { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "语音识别失败，请重试。"
            phase = .ready
        }
    }

    private func recordAttempt(_ result: SpeakingAssessmentResult) -> SpeakingAssessmentResult {
        if attempts.count >= AttemptConvergence.maxAttempts || hasChosenCurrentResult {
            attempts = []
            hasChosenCurrentResult = false
        }
        attempts.append(result)
        if AttemptConvergence.isConverged(attemptCount: attempts.count) {
            isConverged = true
            return AttemptConvergence.finalResult(from: attempts) ?? result
        }
        return result
    }

    private func qualityHint(for quality: AudioQualityResult) -> String? {
        switch quality {
        case .acceptable:
            nil
        case .tooShort:
            "录音时间太短，请完整朗读整句后再试（或重新选择更清晰的音频文件）。"
        case .tooQuiet:
            "录音音量太低，请靠近手机、在安静环境重新朗读（或重新选择更清晰的音频文件）。"
        case .mostlySilent:
            "录音中大段时间没有声音，请靠近手机、在安静环境完整朗读整句（或重新选择更清晰的音频文件）。"
        }
    }

    private func startAdvice(for result: SpeakingAssessmentResult) {
        adviceTask?.cancel()
        advice = ""
        adviceState = .loading

        let advisor: SpeakingAdvising
        do {
            advisor = try advisorProvider()
        } catch {
            useLocalAdvice(for: result)
            return
        }

        adviceTask = Task { [weak self] in
            guard let self else { return }
            do {
                for try await chunk in advisor.streamAdvice(for: result) {
                    guard !Task.isCancelled else { return }
                    self.advice += chunk
                }
                guard !Task.isCancelled else { return }
                if self.advice.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    self.useLocalAdvice(for: result)
                } else {
                    self.adviceState = .done
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                self.useLocalAdvice(for: result)
            }
        }
    }

    private func useLocalAdvice(for result: SpeakingAssessmentResult) {
        advice = LocalAdviceBuilder.build(from: result, includeWordList: false)
        adviceState = .fallback
    }

    private func clearUserAudio() {
        importedReading = false
        playbackID = nil
        userAudioPlayer.stop()
        if let userAudioURL {
            try? FileManager.default.removeItem(at: userAudioURL)
        }
        userAudioURL = nil
    }

    private func cancelTasks() {
        pendingRecording = nil
        recordingTimerTask?.cancel()
        recordingTimerTask = nil
        processingTask?.cancel()
        processingTask = nil
        adviceTask?.cancel()
        adviceTask = nil
    }

    private func resetAttemptState() {
        attempts = []
        isConverged = false
        hasChosenCurrentResult = false
        historyFailed = false
        activeEvaluationSampleID = nil
        activeEvaluationSnapshotID = nil
        evaluationDate = nil
    }

    private func reloadSamples() {
        guard let customStore else {
            samples = builtInSamples
            selectedSample = samples.first
            return
        }
        let customSamples = customStore.availableRecords().map { record in
            SpeakingSample(
                customID: record.id,
                text: record.confirmedText,
                audioURL: customStore.audioURL(for: record),
                fileName: record.displayFileName,
                duration: record.duration,
                origin: record.origin
            )
        }
        samples = customSamples + builtInSamples
        selectedSample = samples.first { $0.id == selectedSample?.id } ?? samples.first
    }

    func retryHistory() {
        guard historyFailed, let assessment else { return }
        recordEvaluationHistory(for: assessment)
    }

    /// 同一轮的重试和改判沿用原标识，收藏独立于历史。
    private func recordEvaluationHistory(for result: SpeakingAssessmentResult) {
        guard let selectedSample else { return }
        var snapshot = EvaluationSnapshot(id: activeEvaluationSnapshotID ?? UUID(),
                                          date: evaluationDate ?? Date(), result: result)
        snapshot.sampleKey = selectedSample.id
        evaluationDate = snapshot.date
        activeEvaluationSnapshotID = snapshot.id
        do {
            if let sampleID = selectedSample.customID, let customStore {
                if activeEvaluationSampleID == sampleID {
                    try customStore.updateLatestEvaluation(sampleID: sampleID, snapshot: snapshot)
                } else {
                    try customStore.appendEvaluation(sampleID: sampleID, snapshot: snapshot)
                }
                activeEvaluationSampleID = sampleID
            } else {
                try history?.recordReading(snapshot)
            }
            readingDates[selectedSample.id] = snapshot.date
            if historyFailed { errorMessage = nil }
            historyFailed = false
        } catch {
            historyFailed = true
            errorMessage = "评测历史保存失败，请重试。"
        }
    }

    private func resetResult() {
        transcript = ""
        assessment = nil
        advice = ""
        adviceState = .idle
        errorMessage = nil
        recordingDuration = 0
        recordingStartedAt = nil
        isSavedToMistakeBook = false
    }
}
