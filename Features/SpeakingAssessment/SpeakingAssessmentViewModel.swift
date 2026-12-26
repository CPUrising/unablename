import Foundation
import Observation

@MainActor
@Observable
final class SpeakingAssessmentViewModel {
    enum Phase: Equatable {
        case ready
        case recording
        case processing
        case result
    }

    enum AdviceState: Equatable {
        case idle
        case loading
        case done
        case fallback
    }

    let samples: [SpeakingSample]
    private(set) var selectedSample: SpeakingSample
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

    let demonstrationPlayer: DemonstrationPlaying
    private let userAudioPlayer: UserAudioPlaying
    private let audioRecorder: AudioRecording
    private let speechRecognizer: SpeechRecognizing
    private let advisorProvider: () throws -> SpeakingAdvising
    private let maxRecordingDuration: TimeInterval
    private let timerInterval: TimeInterval

    private var recordingTimerTask: Task<Void, Never>?
    private var processingTask: Task<Void, Never>?
    private var adviceTask: Task<Void, Never>?
    private var recordingStartedAt: Date?

    init(
        samples: [SpeakingSample] = SpeakingSamples.all,
        audioRecorder: AudioRecording? = nil,
        speechRecognizer: SpeechRecognizing? = nil,
        demonstrationPlayer: DemonstrationPlaying? = nil,
        userAudioPlayer: UserAudioPlaying? = nil,
        maxRecordingDuration: TimeInterval = 60,
        timerInterval: TimeInterval = 0.1,
        advisorProvider: @escaping () throws -> SpeakingAdvising = {
            let configuration = try LLMConfiguration.loadFromBundle()
            return OpenAICompatibleSpeakingAdvisor(configuration: configuration)
        }
    ) {
        let resolvedSamples = samples.isEmpty ? SpeakingSamples.all : samples
        self.samples = resolvedSamples
        self.selectedSample = resolvedSamples[0]
        self.audioRecorder = audioRecorder ?? SystemAudioRecorder()
        self.speechRecognizer = speechRecognizer ?? SpeechFrameworkRecognizer()
        self.demonstrationPlayer = demonstrationPlayer ?? DemonstrationPlayer()
        self.userAudioPlayer = userAudioPlayer ?? UserAudioPlayer()
        self.maxRecordingDuration = maxRecordingDuration
        self.timerInterval = timerInterval
        self.advisorProvider = advisorProvider
    }

    var isRecording: Bool { phase == .recording }
    var isProcessing: Bool { phase == .processing }
    var isPlayingDemo: Bool { demonstrationPlayer.isPlaying }
    var hasResult: Bool { assessment != nil }
    var hasUserAudio: Bool { userAudioURL != nil }
    var isPlayingUserAudio: Bool { userAudioPlayer.isPlaying }

    func selectSample(_ sample: SpeakingSample) {
        guard sample != selectedSample else { return }
        cancelAll()
        selectedSample = sample
        resetResult()
        phase = .ready
    }

    func toggleDemonstration() {
        if demonstrationPlayer.isPlaying {
            demonstrationPlayer.stop()
            return
        }
        guard phase != .recording else { return }
        userAudioPlayer.stop()
        demonstrationPlayer.play(
            audioURL: selectedSample.demoAudioURL(),
            fallbackText: selectedSample.text
        )
    }

    func toggleUserAudioPlayback() {
        guard let userAudioURL else { return }
        if userAudioPlayer.isPlaying {
            userAudioPlayer.stop()
            return
        }
        demonstrationPlayer.stop()
        userAudioPlayer.play(url: userAudioURL)
    }

    func startRecording() async {
        guard phase == .ready || phase == .result else { return }
        demonstrationPlayer.stop()
        cancelTasks()
        clearUserAudio()
        resetResult()
        phase = .ready

        let granted = await audioRecorder.requestPermissions()
        guard !Task.isCancelled else { return }
        guard granted else {
            permissionAlertMessage = "录音评测需要麦克风与语音识别权限，请在系统设置中允许访问。"
            isPermissionAlertPresented = true
            errorMessage = SpeakingError.permissionDenied.errorDescription
            return
        }

        do {
            try await audioRecorder.start()
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "录音失败，请重试。"
            phase = .ready
            return
        }

        guard !Task.isCancelled else {
            audioRecorder.cancel()
            return
        }
        phase = .recording
        recordingDuration = 0
        startRecordingTimer()
    }

    func stopRecording() {
        stopRecordingAndProcess()
    }

    func importAudioFile(from url: URL) async {
        guard phase != .recording, phase != .processing else { return }
        demonstrationPlayer.stop()
        cancelTasks()
        clearUserAudio()
        resetResult()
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

        phase = .processing
        let authorized = await speechRecognizer.requestAuthorization()
        guard !Task.isCancelled, phase == .processing else {
            try? FileManager.default.removeItem(at: destination)
            return
        }
        guard authorized else {
            try? FileManager.default.removeItem(at: destination)
            phase = .ready
            permissionAlertMessage = "导入音频文件需要语音识别权限，请在系统设置中允许访问。"
            isPermissionAlertPresented = true
            errorMessage = SpeakingError.speechPermissionDenied.errorDescription
            return
        }

        recordingDuration = duration
        userAudioURL = destination
        processingTask?.cancel()
        processingTask = Task { [weak self] in
            guard let self else { return }
            await self.recognizeAndScore(RecordingOutput(url: destination, duration: duration))
        }
    }

    func handleFileImportFailure(_ error: Error) {
        let nsError = error as NSError
        if nsError.domain == NSCocoaErrorDomain && nsError.code == NSUserCancelledError {
            return
        }
        errorMessage = SpeakingError.invalidAudioFile.errorDescription
        phase = .ready
    }

    func retryRecording() {
        cancelAll()
        audioRecorder.cancel()
        demonstrationPlayer.stop()
        resetResult()
        phase = .ready
    }

    func cancelAll() {
        demonstrationPlayer.stop()
        cancelTasks()
        clearUserAudio()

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

        if phase == .recording || phase == .processing {
            phase = .ready
        }
    }

    // MARK: - Private

    private func stopRecordingAndProcess() {
        guard phase == .recording else { return }
        phase = .processing
        recordingTimerTask?.cancel()
        recordingTimerTask = nil
        processingTask?.cancel()

        processingTask = Task { [weak self] in
            guard let self else { return }
            let output = await self.audioRecorder.stop()
            guard !Task.isCancelled, self.phase == .processing else { return }
            guard let output else {
                self.errorMessage = SpeakingError.recordingFailed("未取得录音数据").errorDescription
                self.phase = .ready
                return
            }
            self.recordingDuration = output.duration
            self.userAudioURL = output.url
            await self.recognizeAndScore(output)
        }
    }

    private func startRecordingTimer() {
        recordingTimerTask?.cancel()
        recordingStartedAt = Date()
        recordingTimerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(max(0.01, self?.timerInterval ?? 0.1) * 1_000_000_000))
                guard let self, self.phase == .recording else { return }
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
        do {
            let transcript = try await speechRecognizer.transcribe(audioURL: output.url)
            guard !Task.isCancelled, phase == .processing else { return }

            let trimmed = transcript.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                errorMessage = SpeakingError.emptyTranscript.errorDescription
                phase = .ready
                return
            }

            self.transcript = transcript.text
            let result = SpeakingScorer.score(
                reference: selectedSample.text,
                recognized: transcript.text,
                duration: output.duration,
                averagePauseDuration: transcript.averagePauseDuration
            )
            guard !Task.isCancelled, phase == .processing else { return }

            assessment = result
            phase = .result
            startAdvice(for: result)
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, phase == .processing else { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "语音识别失败，请重试。"
            phase = .ready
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
        advice = LocalAdviceBuilder.build(from: result)
        adviceState = .fallback
    }

    private func clearUserAudio() {
        userAudioPlayer.stop()
        if let userAudioURL {
            try? FileManager.default.removeItem(at: userAudioURL)
        }
        userAudioURL = nil
    }

    private func cancelTasks() {
        recordingTimerTask?.cancel()
        recordingTimerTask = nil
        processingTask?.cancel()
        processingTask = nil
        adviceTask?.cancel()
        adviceTask = nil
    }

    private func resetResult() {
        transcript = ""
        assessment = nil
        advice = ""
        adviceState = .idle
        errorMessage = nil
        recordingDuration = 0
        recordingStartedAt = nil
    }
}
