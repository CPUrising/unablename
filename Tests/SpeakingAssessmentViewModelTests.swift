import SwiftData
import Foundation
import Testing
@testable import EnglishCoach

@MainActor
private final class MockAudioRecorder: AudioRecording {
    var permissionsGranted = true
    var permissionHandler: (() async -> Bool)?
    var startError: Error?
    var output: RecordingOutput?
    private(set) var requestCallCount = 0
    private(set) var startCallCount = 0
    private(set) var stopCallCount = 0
    private(set) var cancelCallCount = 0

    func requestPermissions() async -> Bool {
        requestCallCount += 1
        if let permissionHandler { return await permissionHandler() }
        return permissionsGranted
    }

    func start() async throws {
        startCallCount += 1
        if let startError { throw startError }
    }

    func stop() async -> RecordingOutput? {
        stopCallCount += 1
        return output
    }

    func cancel() {
        cancelCallCount += 1
    }
}

private final class MockSpeechRecognizer: SpeechRecognizing {
    var authorizationGranted = true
    private(set) var authorizationRequestCount = 0
    private(set) var transcribeCallCount = 0
    private(set) var lastTargetSentence: String?
    private var results: [Result<SpeechTranscript, Error>]

    init(results: [Result<SpeechTranscript, Error>]) {
        self.results = results
    }

    convenience init(
        text: String,
        averagePauseDuration: TimeInterval? = nil,
        alternativeTexts: [String] = []
    ) {
        self.init(results: [
            .success(
                SpeechTranscript(
                    text: text,
                    averagePauseDuration: averagePauseDuration,
                    alternativeTexts: alternativeTexts
                )
            ),
        ])
    }

    func requestAuthorization() async -> Bool {
        authorizationRequestCount += 1
        return authorizationGranted
    }

    func transcribe(audioURL: URL, targetSentence: String) async throws -> SpeechTranscript {
        transcribeCallCount += 1
        lastTargetSentence = targetSentence
        guard !results.isEmpty else {
            throw SpeakingError.emptyTranscript
        }
        return try results.removeFirst().get()
    }
}

@MainActor
private final class MockDemoPlayer: DemonstrationPlaying {
    var isPlaying = false
    private(set) var playCallCount = 0
    private(set) var stopCallCount = 0
    private(set) var lastAudioURL: URL?
    private(set) var lastFallbackText: String?

    func play(audioURL: URL?, fallbackText: String) {
        playCallCount += 1
        lastAudioURL = audioURL
        lastFallbackText = fallbackText
        isPlaying = true
    }

    func stop() {
        stopCallCount += 1
        isPlaying = false
    }
}

@MainActor
private final class MockUserAudioPlayer: UserAudioPlaying {
    var isPlaying = false
    private(set) var playCallCount = 0
    private(set) var stopCallCount = 0
    private(set) var lastURL: URL?

    var callback: ((Bool) -> Void)?

    func play(url: URL, completion: @escaping (Bool) -> Void) {
        callback = completion
        playCallCount += 1
        lastURL = url
        isPlaying = true
    }

    func stop() {
        stopCallCount += 1
        isPlaying = false
    }
}

private final class StubAdvisor: SpeakingAdvising {
    let stream: AsyncThrowingStream<String, Error>

    init(stream: AsyncThrowingStream<String, Error>) {
        self.stream = stream
    }

    func streamAdvice(for result: SpeakingAssessmentResult) -> AsyncThrowingStream<String, Error> {
        stream
    }
}

private final class CountingAdvisor: SpeakingAdvising {
    private(set) var callCount = 0

    func streamAdvice(for result: SpeakingAssessmentResult) -> AsyncThrowingStream<String, Error> {
        callCount += 1
        let index = callCount
        return AsyncThrowingStream { continuation in
            continuation.yield("建议 \(index)")
            continuation.finish()
        }
    }
}

@MainActor
struct SpeakingAssessmentViewModelTests {
    private func makeOutput(duration: TimeInterval = 3.0) -> RecordingOutput {
        RecordingOutput(
            url: URL(fileURLWithPath: "/tmp/speaking-mock-\(UUID().uuidString).m4a"),
            duration: duration
        )
    }

    private func confirmPreview(_ vm: SpeakingAssessmentViewModel) async {
        await waitUntil { vm.phase == .preview }
        #expect(vm.hasUserAudio && !vm.isPlayingUserAudio && vm.assessment == nil)
        vm.confirmReading()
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

    private func makeCustomStore() -> (store: CustomSampleStore, root: URL) {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("speaking-custom-store-\(UUID().uuidString)", isDirectory: true)
        return (CustomSampleStore(rootDirectory: root), root)
    }

    private func addCustomSample(
        to store: CustomSampleStore,
        text: String,
        duration: TimeInterval = 2.0,
        fileName: String = "sample.m4a"
    ) throws -> CustomSpeakingSampleRecord {
        let audioURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("speaking-custom-audio-\(UUID().uuidString).m4a")
        try Data("fake-audio".utf8).write(to: audioURL)
        defer { try? FileManager.default.removeItem(at: audioURL) }
        return try store.add(
            confirmedText: text,
            originalRecognizedText: text,
            originalFileName: fileName,
            audioURL: audioURL,
            duration: duration,
            analysis: .empty
        )
    }

    @Test("录音、识别、评分与 AI 建议串通完成")
    func recordsScoresAndStreamsAdvice() async {
        let recorder = MockAudioRecorder()
        recorder.output = makeOutput()
        let demo = MockDemoPlayer()
        let stream = AsyncThrowingStream<String, Error> { continuation in
            continuation.yield("AI 建议：")
            continuation.yield("读得很棒")
            continuation.finish()
        }
        let viewModel = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: recorder,
            speechRecognizer: MockSpeechRecognizer(text: "I usually go to school by bike."),
            demonstrationPlayer: demo,
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { StubAdvisor(stream: stream) }
        )

        await viewModel.startRecording()
        #expect(viewModel.phase == .recording)
        #expect(recorder.startCallCount == 1)
        #expect(recorder.requestCallCount == 1)
        #expect(demo.stopCallCount >= 1)

        viewModel.stopRecording()
        await confirmPreview(viewModel)
        await waitUntil { viewModel.phase == .result && viewModel.adviceState == .done }

        #expect(viewModel.phase == .result)
        #expect(viewModel.assessment?.totalScore == 100)
        #expect(viewModel.transcript == "I usually go to school by bike.")
        #expect(viewModel.advice == "AI 建议：读得很棒")
        #expect(viewModel.errorMessage == nil)
        #expect(recorder.stopCallCount == 1)
    }

    @Test("练习页归类只改目录，不重置选句与评测状态")
    func detailAssignmentKeepsPracticeState() async throws {
        let (store, root) = makeCustomStore()
        defer { try? FileManager.default.removeItem(at: root) }
        let record = try addCustomSample(to: store, text: "Hello there.")
        let recorder = MockAudioRecorder()
        recorder.output = makeOutput()
        let vm = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: recorder,
            speechRecognizer: MockSpeechRecognizer(text: "Hello there."),
            demonstrationPlayer: MockDemoPlayer(),
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { throw LLMError.missingConfiguration },
            customStore: store
        )
        await vm.startRecording()
        vm.stopRecording()
        await confirmPreview(vm)
        await waitUntil { vm.phase == .result && vm.adviceState == .fallback }
        let beforeResult = try #require(vm.assessment)
        let beforeAdvice = vm.advice
        let beforeAttempts = vm.attempts
        let beforeSample = try #require(vm.selectedSample)
        let folders = LearningFolderStore(configuration: .init(isStoredInMemoryOnly: true))
        try folders.update { try $0.create("Unit") }
        let folder = try #require(folders.tree.folders.keys.first)

        for sample in [beforeSample, SpeakingSamples.all[0]] {
            let key = MaterialKey.reading(sample.id)
            try folders.update { try $0.assign(key, to: folder) }
            #expect(folders.tree.assignments[key] == folder)
            #expect(SpeakingBrowse.Scope.folder(folder).includes(sample, tree: folders.tree))
            #expect(folders.tree.title(for: key).contains("Unit"))
            try folders.update { try $0.assign(key, to: nil) }
            #expect(folders.tree.assignments[key] == nil)
        }
        #expect(vm.selectedSample == beforeSample)
        #expect(vm.phase == .result)
        #expect(vm.assessment == beforeResult)
        #expect(vm.advice == beforeAdvice)
        #expect(vm.attempts == beforeAttempts)
    }

    @Test("权限被拒绝时弹窗且不进入录音")
    func permissionDeniedShowsAlert() async {
        let recorder = MockAudioRecorder()
        recorder.permissionsGranted = false
        let viewModel = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: recorder,
            speechRecognizer: MockSpeechRecognizer(text: "Hello"),
            demonstrationPlayer: MockDemoPlayer(),
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { throw LLMError.missingConfiguration }
        )

        await viewModel.startRecording()

        #expect(viewModel.phase == .ready)
        #expect(viewModel.isPermissionAlertPresented)
        #expect(viewModel.errorMessage?.contains("权限") == true)
        #expect(recorder.startCallCount == 0)
    }

    @Test("语音识别失败时提示原因且不展示分数")
    func recognitionFailureShowsError() async {
        let recorder = MockAudioRecorder()
        recorder.output = makeOutput()
        let recognizer = MockSpeechRecognizer(
            results: [.failure(SpeakingError.speechRecognitionFailed("识别服务异常"))]
        )
        let viewModel = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: recorder,
            speechRecognizer: recognizer,
            demonstrationPlayer: MockDemoPlayer(),
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { throw LLMError.missingConfiguration }
        )

        await viewModel.startRecording()
        viewModel.stopRecording()
        await confirmPreview(viewModel)
        await waitUntil { viewModel.phase == .ready && viewModel.errorMessage != nil }

        #expect(viewModel.phase == .ready)
        #expect(viewModel.assessment == nil)
        #expect(viewModel.errorMessage?.contains("语音识别失败") == true)
    }

    @Test("识别文本为空时不展示虚构分数")
    func emptyTranscriptShowsError() async {
        let recorder = MockAudioRecorder()
        recorder.output = makeOutput()
        let viewModel = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: recorder,
            speechRecognizer: MockSpeechRecognizer(text: "   "),
            demonstrationPlayer: MockDemoPlayer(),
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { throw LLMError.missingConfiguration }
        )

        await viewModel.startRecording()
        viewModel.stopRecording()
        await confirmPreview(viewModel)
        await waitUntil { viewModel.phase == .ready && viewModel.errorMessage != nil }

        #expect(viewModel.assessment == nil)
        #expect(viewModel.errorMessage?.contains("没有识别到有效的英语朗读") == true)
    }

    @Test("AI 未配置时回退本地建议")
    func missingAIConfigurationFallsBackToLocalAdvice() async {
        let recorder = MockAudioRecorder()
        recorder.output = makeOutput()
        let viewModel = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: recorder,
            speechRecognizer: MockSpeechRecognizer(text: "I usually go to school by bike."),
            demonstrationPlayer: MockDemoPlayer(),
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { throw LLMError.missingConfiguration }
        )

        await viewModel.startRecording()
        viewModel.stopRecording()
        await confirmPreview(viewModel)
        await waitUntil { viewModel.phase == .result && viewModel.adviceState == .fallback }

        #expect(viewModel.assessment != nil)
        #expect(viewModel.adviceState == .fallback)
        #expect(viewModel.advice.contains("表现很棒"))
    }

    @Test("AI 请求失败时回退本地建议")
    func failedAIRequestFallsBackToLocalAdvice() async {
        let recorder = MockAudioRecorder()
        recorder.output = makeOutput()
        let failingStream = AsyncThrowingStream<String, Error> { continuation in
            continuation.finish(throwing: LLMError.network("连接失败"))
        }
        let viewModel = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: recorder,
            speechRecognizer: MockSpeechRecognizer(text: "I usually go to school by bike."),
            demonstrationPlayer: MockDemoPlayer(),
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { StubAdvisor(stream: failingStream) }
        )

        await viewModel.startRecording()
        viewModel.stopRecording()
        await confirmPreview(viewModel)
        await waitUntil { viewModel.phase == .result && viewModel.adviceState == .fallback }

        #expect(viewModel.adviceState == .fallback)
        #expect(!viewModel.advice.isEmpty)
    }

    @Test("重新录音清除上一次评分与建议")
    func retryRecordingClearsResult() async {
        let recorder = MockAudioRecorder()
        recorder.output = makeOutput()
        let viewModel = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: recorder,
            speechRecognizer: MockSpeechRecognizer(text: "I usually go to school by bike."),
            demonstrationPlayer: MockDemoPlayer(),
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { throw LLMError.missingConfiguration }
        )

        await viewModel.startRecording()
        viewModel.stopRecording()
        await confirmPreview(viewModel)
        await waitUntil { viewModel.phase == .result }

        viewModel.retryRecording()

        #expect(viewModel.phase == .ready)
        #expect(viewModel.assessment == nil)
        #expect(viewModel.transcript.isEmpty)
        #expect(viewModel.advice.isEmpty)
        #expect(viewModel.adviceState == .idle)
        #expect(viewModel.errorMessage == nil)
    }

    @Test("示范播放、切换目标句与取消任务")
    func demonstrationAndCancellation() async {
        let recorder = MockAudioRecorder()
        recorder.output = makeOutput()
        let demo = MockDemoPlayer()
        let viewModel = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: recorder,
            speechRecognizer: MockSpeechRecognizer(text: "Hello"),
            demonstrationPlayer: demo,
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { throw LLMError.missingConfiguration }
        )

        viewModel.toggleDemonstration()
        #expect(viewModel.isPlayingDemo)
        #expect(demo.playCallCount == 1)
        #expect(demo.lastAudioURL != nil)
        #expect(demo.lastFallbackText == viewModel.selectedSample?.text)

        viewModel.selectSample(viewModel.samples[1])
        #expect(viewModel.selectedSample == viewModel.samples[1])
        #expect(!viewModel.isPlayingDemo)
        #expect(demo.stopCallCount >= 1)

        await viewModel.startRecording()
        #expect(viewModel.phase == .recording)

        viewModel.cancelAll()
        #expect(viewModel.phase == .ready)
        #expect(recorder.cancelCallCount >= 1)
    }

    @Test("录音达到上限时自动停止并进入评分")
    func autoStopsAtMaximumDuration() async {
        let recorder = MockAudioRecorder()
        recorder.output = makeOutput(duration: 0.2)
        let viewModel = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: recorder,
            speechRecognizer: MockSpeechRecognizer(text: "I usually go to school by bike."),
            demonstrationPlayer: MockDemoPlayer(),
            userAudioPlayer: MockUserAudioPlayer(),
            maxRecordingDuration: 0.2,
            timerInterval: 0.05,
            advisorProvider: { throw LLMError.missingConfiguration }
        )

        await viewModel.startRecording()
        await confirmPreview(viewModel)
        await waitUntil(timeout: 3) { viewModel.phase == .result }

        #expect(viewModel.phase == .result)
        #expect(recorder.stopCallCount == 1)
        #expect(viewModel.assessment != nil)
    }

    @Test("取消页面时中止正在生成的建议")
    func cancelAllStopsAdviceGeneration() async {
        let recorder = MockAudioRecorder()
        recorder.output = makeOutput()
        let stream = AsyncThrowingStream<String, Error> { continuation in
            continuation.yield("部分建议")
        }
        let viewModel = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: recorder,
            speechRecognizer: MockSpeechRecognizer(text: "I usually go to school by bike."),
            demonstrationPlayer: MockDemoPlayer(),
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { StubAdvisor(stream: stream) }
        )

        await viewModel.startRecording()
        viewModel.stopRecording()
        await confirmPreview(viewModel)
        await waitUntil { viewModel.phase == .result && viewModel.adviceState == .loading }

        viewModel.cancelAll()

        #expect(viewModel.adviceState != .loading)
        #expect(!viewModel.advice.isEmpty)
    }

    @Test("导入有效音频文件进入评分且不请求麦克风权限")
    func importsValidAudioFile() async throws {
        let demoURL = try #require(SpeakingSamples.all.first?.demoAudioURL())
        let recorder = MockAudioRecorder()
        let recognizer = MockSpeechRecognizer(text: "I usually go to school by bike.")
        let viewModel = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: recorder,
            speechRecognizer: recognizer,
            demonstrationPlayer: MockDemoPlayer(),
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { throw LLMError.missingConfiguration }
        )

        let originalSamples = viewModel.samples
        await viewModel.importAudioFile(from: demoURL)
        await confirmPreview(viewModel)
        await waitUntil { viewModel.phase == .result && viewModel.adviceState == .fallback }

        #expect(viewModel.phase == .result)
        #expect(viewModel.assessment != nil)
        #expect(viewModel.samples == originalSamples)
        #expect(viewModel.errorMessage == nil)
        #expect(recognizer.authorizationRequestCount == 1)
        #expect(recognizer.transcribeCallCount == 1)
        #expect(recorder.requestCallCount == 0)
        #expect(recorder.startCallCount == 0)
        #expect(recorder.stopCallCount == 0)
    }

    @Test("导入无效音频文件时提示且不进入识别")
    func importsInvalidAudioFileShowsError() async throws {
        let invalidURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("speaking-invalid-\(UUID().uuidString).m4a")
        try Data("not audio".utf8).write(to: invalidURL)
        defer { try? FileManager.default.removeItem(at: invalidURL) }

        let recorder = MockAudioRecorder()
        let recognizer = MockSpeechRecognizer(text: "Hello")
        let viewModel = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: recorder,
            speechRecognizer: recognizer,
            demonstrationPlayer: MockDemoPlayer(),
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { throw LLMError.missingConfiguration }
        )

        await viewModel.importAudioFile(from: invalidURL)

        #expect(viewModel.phase == .ready)
        #expect(viewModel.assessment == nil)
        #expect(viewModel.errorMessage?.contains("无法作为音频读取") == true)
        #expect(recognizer.authorizationRequestCount == 0)
        #expect(recognizer.transcribeCallCount == 0)
        #expect(recorder.requestCallCount == 0)
    }

    @Test("导入音频被拒绝语音识别权限时提示且不识别")
    func importDeniedSpeechPermissionShowsAlert() async throws {
        let demoURL = try #require(SpeakingSamples.all.first?.demoAudioURL())
        let recorder = MockAudioRecorder()
        let recognizer = MockSpeechRecognizer(text: "Hello")
        recognizer.authorizationGranted = false
        let viewModel = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: recorder,
            speechRecognizer: recognizer,
            demonstrationPlayer: MockDemoPlayer(),
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { throw LLMError.missingConfiguration }
        )

        await viewModel.importAudioFile(from: demoURL)

        #expect(recognizer.authorizationRequestCount == 0)
        await confirmPreview(viewModel)
        await waitUntil { viewModel.phase == .ready }
        #expect(viewModel.phase == .ready)
        #expect(viewModel.assessment == nil)
        #expect(viewModel.isPermissionAlertPresented)
        #expect(viewModel.errorMessage?.contains("语音识别权限") == true)
        #expect(recognizer.authorizationRequestCount == 1)
        #expect(recognizer.transcribeCallCount == 0)
        #expect(recorder.requestCallCount == 0)
    }

    @Test("文件选择取消不显示错误，失败显示无效提示")
    func handlesFileImportFailure() {
        let viewModel = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: MockAudioRecorder(),
            speechRecognizer: MockSpeechRecognizer(text: "Hello"),
            demonstrationPlayer: MockDemoPlayer(),
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { throw LLMError.missingConfiguration }
        )

        viewModel.handleFileImportFailure(NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError))
        #expect(viewModel.errorMessage == nil)

        viewModel.handleFileImportFailure(NSError(domain: "test", code: 1))
        #expect(viewModel.errorMessage?.contains("无法作为音频读取") == true)
    }

    @Test("导入后可播放与停止我的音频")
    func playsAndStopsUserAudioAfterImport() async throws {
        let demoURL = try #require(SpeakingSamples.all.first?.demoAudioURL())
        let recorder = MockAudioRecorder()
        let userPlayer = MockUserAudioPlayer()
        let viewModel = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: recorder,
            speechRecognizer: MockSpeechRecognizer(text: "I usually go to school by bike."),
            demonstrationPlayer: MockDemoPlayer(),
            userAudioPlayer: userPlayer,
            advisorProvider: { throw LLMError.missingConfiguration }
        )

        await viewModel.importAudioFile(from: demoURL)
        await confirmPreview(viewModel)
        await waitUntil { viewModel.phase == .result }

        let audioURL = try #require(viewModel.userAudioURL)
        #expect(viewModel.hasUserAudio)
        #expect(FileManager.default.fileExists(atPath: audioURL.path))
        #expect(!viewModel.isPlayingUserAudio)

        viewModel.toggleUserAudioPlayback()
        #expect(userPlayer.playCallCount == 1)
        #expect(userPlayer.lastURL == audioURL)
        #expect(viewModel.isPlayingUserAudio)

        viewModel.toggleUserAudioPlayback()
        #expect(userPlayer.stopCallCount >= 1)
        #expect(!viewModel.isPlayingUserAudio)
    }

    @Test("示范朗读与我的音频互斥，重新录音清理我的音频")
    func demonstrationExcludesUserAudioAndRetryCleansUp() async throws {
        let demoURL = try #require(SpeakingSamples.all.first?.demoAudioURL())
        let userPlayer = MockUserAudioPlayer()
        let demoPlayer = MockDemoPlayer()
        let viewModel = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: MockAudioRecorder(),
            speechRecognizer: MockSpeechRecognizer(text: "I usually go to school by bike."),
            demonstrationPlayer: demoPlayer,
            userAudioPlayer: userPlayer,
            advisorProvider: { throw LLMError.missingConfiguration }
        )

        await viewModel.importAudioFile(from: demoURL)
        await confirmPreview(viewModel)
        await waitUntil { viewModel.phase == .result }
        let audioURL = try #require(viewModel.userAudioURL)

        viewModel.toggleUserAudioPlayback()
        #expect(viewModel.isPlayingUserAudio)

        viewModel.toggleDemonstration()
        #expect(!viewModel.isPlayingUserAudio)
        #expect(viewModel.isPlayingDemo)

        viewModel.toggleUserAudioPlayback()
        #expect(viewModel.isPlayingUserAudio)
        #expect(!viewModel.isPlayingDemo)

        viewModel.retryRecording()
        #expect(!viewModel.hasUserAudio)
        #expect(viewModel.userAudioURL == nil)
        #expect(viewModel.errorMessage == nil)
        #expect(!FileManager.default.fileExists(atPath: audioURL.path))
        #expect(userPlayer.stopCallCount >= 1)
    }

    @Test("离开页面取消任务时清理我的音频")
    func cancelAllCleansUserAudio() async throws {
        let demoURL = try #require(SpeakingSamples.all.first?.demoAudioURL())
        let viewModel = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: MockAudioRecorder(),
            speechRecognizer: MockSpeechRecognizer(text: "I usually go to school by bike."),
            demonstrationPlayer: MockDemoPlayer(),
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { throw LLMError.missingConfiguration }
        )

        await viewModel.importAudioFile(from: demoURL)
        await confirmPreview(viewModel)
        await waitUntil { viewModel.phase == .result }
        let audioURL = try #require(viewModel.userAudioURL)

        viewModel.cancelAll()

        #expect(!viewModel.hasUserAudio)
        #expect(!FileManager.default.fileExists(atPath: audioURL.path))
    }

    @Test("音频质量不合格时提示重录且不识别不计尝试")
    func lowQualityAudioSkipsRecognition() async {
        let recorder = MockAudioRecorder()
        recorder.output = makeOutput()
        let recognizer = MockSpeechRecognizer(text: "I usually go to school by bike.")
        let viewModel = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: recorder,
            speechRecognizer: recognizer,
            demonstrationPlayer: MockDemoPlayer(),
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { throw LLMError.missingConfiguration },
            qualityAnalyzer: { _ in .tooQuiet }
        )

        await viewModel.startRecording()
        viewModel.stopRecording()
        await confirmPreview(viewModel)
        await waitUntil { viewModel.phase == .ready && viewModel.errorMessage != nil }

        #expect(viewModel.phase == .ready)
        #expect(viewModel.assessment == nil)
        #expect(viewModel.attempts.isEmpty)
        #expect(recognizer.transcribeCallCount == 0)
        #expect(viewModel.errorMessage?.contains("音量太低") == true)
    }

    @Test("首次含未确认词提示重录，也可先看当前结果")
    func firstAttemptWithUnclearShowsRetryPrompt() async {
        let recorder = MockAudioRecorder()
        recorder.output = makeOutput()
        let viewModel = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: recorder,
            speechRecognizer: MockSpeechRecognizer(
                text: "Are you kuru school by bike",
                alternativeTexts: ["I usually go to school by bike."]
            ),
            demonstrationPlayer: MockDemoPlayer(),
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { throw LLMError.missingConfiguration }
        )

        await viewModel.startRecording()
        viewModel.stopRecording()
        await confirmPreview(viewModel)
        await waitUntil { viewModel.phase == .result && viewModel.adviceState == .fallback }

        #expect(viewModel.attempts.count == 1)
        #expect(viewModel.assessment?.unclearWordCount == 3)
        #expect(viewModel.needsRetryPrompt)
        #expect(!viewModel.isConverged)

        viewModel.keepCurrentResult()

        #expect(!viewModel.needsRetryPrompt)
        #expect(viewModel.assessment?.unclearWordCount == 3)
        #expect(viewModel.phase == .result)
    }

    @Test("第二次尝试后自动收敛并取确认正确词更多的一次")
    func secondAttemptConvergesToBetterResult() async throws {
        let demoURL = try #require(SpeakingSamples.all.first?.demoAudioURL())
        let recognizer = MockSpeechRecognizer(results: [
            .success(
                SpeechTranscript(
                    text: "Are you kuru school by bike",
                    alternativeTexts: ["I usually go to school by bike."]
                )
            ),
            .success(SpeechTranscript(text: "I usually go to school by bike")),
        ])
        let viewModel = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: MockAudioRecorder(),
            speechRecognizer: recognizer,
            demonstrationPlayer: MockDemoPlayer(),
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { throw LLMError.missingConfiguration }
        )

        await viewModel.importAudioFile(from: demoURL)
        await confirmPreview(viewModel)
        await waitUntil { viewModel.phase == .result && viewModel.adviceState == .fallback }

        #expect(recognizer.lastTargetSentence == viewModel.selectedSample?.text)
        #expect(viewModel.needsRetryPrompt)
        #expect(viewModel.assessment?.confirmedCorrectCount == 3)

        await viewModel.importAudioFile(from: demoURL)
        await confirmPreview(viewModel)
        await waitUntil { viewModel.isConverged && viewModel.phase == .result && viewModel.adviceState == .fallback }

        #expect(viewModel.attempts.count == 2)
        #expect(viewModel.assessment?.confirmedCorrectCount == 7)
        #expect(viewModel.assessment?.grade == .great)
        #expect(viewModel.assessment?.unclearWordCount == 0)
        #expect(viewModel.transcript == "I usually go to school by bike")
        #expect(!viewModel.needsRetryPrompt)
    }

    @Test("重录整句作为第二次尝试并自动收敛")
    func retryWithRecordingCountsAsSecondAttempt() async {
        let recorder = MockAudioRecorder()
        recorder.output = makeOutput()
        let recognizer = MockSpeechRecognizer(results: [
            .success(
                SpeechTranscript(
                    text: "Are you kuru school by bike",
                    alternativeTexts: ["I usually go to school by bike."]
                )
            ),
            .success(SpeechTranscript(text: "I usually go to school by bike.")),
        ])
        let viewModel = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: recorder,
            speechRecognizer: recognizer,
            demonstrationPlayer: MockDemoPlayer(),
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { throw LLMError.missingConfiguration }
        )

        await viewModel.startRecording()
        viewModel.stopRecording()
        await confirmPreview(viewModel)
        await waitUntil { viewModel.phase == .result && viewModel.adviceState == .fallback }
        #expect(viewModel.needsRetryPrompt)

        await viewModel.retryWithRecording()
        #expect(viewModel.phase == .recording)
        #expect(viewModel.attempts.count == 1)

        viewModel.stopRecording()
        await confirmPreview(viewModel)
        await waitUntil { viewModel.isConverged && viewModel.phase == .result && viewModel.adviceState == .fallback }

        #expect(viewModel.attempts.count == 2)
        #expect(viewModel.assessment?.grade == .great)
        #expect(viewModel.assessment?.unclearWordCount == 0)
    }

    @Test("重新录音重置尝试次数与重录提示")
    func retryRecordingResetsAttempts() async throws {
        let demoURL = try #require(SpeakingSamples.all.first?.demoAudioURL())
        let viewModel = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: MockAudioRecorder(),
            speechRecognizer: MockSpeechRecognizer(
                text: "Are you kuru school by bike",
                alternativeTexts: ["I usually go to school by bike."]
            ),
            demonstrationPlayer: MockDemoPlayer(),
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { throw LLMError.missingConfiguration }
        )

        await viewModel.importAudioFile(from: demoURL)
        await confirmPreview(viewModel)
        await waitUntil { viewModel.phase == .result && viewModel.adviceState == .fallback }
        #expect(viewModel.needsRetryPrompt)

        viewModel.retryRecording()

        #expect(viewModel.phase == .ready)
        #expect(viewModel.attempts.isEmpty)
        #expect(!viewModel.isConverged)
        #expect(!viewModel.needsRetryPrompt)
        #expect(viewModel.assessment == nil)
        #expect(viewModel.transcript.isEmpty)
    }

    @Test("人工改判未确认词后重算并重新生成建议")
    func overrideUnclearWordRecomputesAndRegeneratesAdvice() async throws {
        let recorder = MockAudioRecorder()
        recorder.output = makeOutput()
        let advisor = CountingAdvisor()
        let viewModel = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: recorder,
            speechRecognizer: MockSpeechRecognizer(
                text: "Are you kuru school by bike",
                alternativeTexts: ["I usually go to school by bike."]
            ),
            demonstrationPlayer: MockDemoPlayer(),
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { advisor }
        )

        await viewModel.startRecording()
        viewModel.stopRecording()
        await confirmPreview(viewModel)
        await waitUntil { viewModel.phase == .result && viewModel.adviceState == .done && viewModel.advice == "建议 1" }

        let before = try #require(viewModel.assessment)
        let unclearWord = try #require(before.words.first(where: { $0.isUnclear }))

        viewModel.overrideWord(id: unclearWord.id, decision: .correct)
        await waitUntil { viewModel.advice == "建议 2" }

        let after = try #require(viewModel.assessment)
        #expect(after.words[unclearWord.id].status == .correct)
        #expect(after.words[unclearWord.id].source == .human)
        #expect(after.unclearWordCount == before.unclearWordCount - 1)
        #expect(viewModel.attempts.first?.words[unclearWord.id].source == .human)
        #expect(advisor.callCount == 2)
        #expect(viewModel.advice == "建议 2")
    }

    @Test("加入错题本成功后防重复保存并在新尝试时复位")
    func savesToMistakeBookOnceAndResetsOnNewAttempt() async {
        let recorder = MockAudioRecorder()
        recorder.output = makeOutput()
        let saver = MockMistakeBookSaver()
        let viewModel = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: recorder,
            speechRecognizer: MockSpeechRecognizer(text: "I usually go to school by bike."),
            demonstrationPlayer: MockDemoPlayer(),
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { throw LLMError.missingConfiguration },
            mistakeBook: saver
        )

        await viewModel.startRecording()
        viewModel.stopRecording()
        await confirmPreview(viewModel)
        await waitUntil { viewModel.phase == .result && viewModel.adviceState == .fallback }

        #expect(viewModel.canSaveToMistakeBook)
        #expect(!viewModel.isSavedToMistakeBook)

        viewModel.saveToMistakeBook()
        #expect(viewModel.isSavedToMistakeBook)
        #expect(saver.savedSpeakingResults.count == 1)
        #expect(saver.savedSampleID == viewModel.selectedSample?.id)
        #expect(saver.savedSpeakingResults.first?.referenceText == viewModel.selectedSample?.text)

        viewModel.saveToMistakeBook()
        #expect(saver.savedSpeakingResults.count == 1)

        viewModel.retryRecording()
        #expect(!viewModel.isSavedToMistakeBook)
        #expect(!viewModel.canSaveToMistakeBook)
    }

    @Test("加入错题本失败时提示且可重试")
    func saveToMistakeBookFailureShowsErrorAndAllowsRetry() async {
        let recorder = MockAudioRecorder()
        recorder.output = makeOutput()
        let saver = MockMistakeBookSaver()
        saver.error = MistakeBookError.saveFailed
        let viewModel = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: recorder,
            speechRecognizer: MockSpeechRecognizer(text: "I usually go to school by bike."),
            demonstrationPlayer: MockDemoPlayer(),
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { throw LLMError.missingConfiguration },
            mistakeBook: saver
        )

        await viewModel.startRecording()
        viewModel.stopRecording()
        await confirmPreview(viewModel)
        await waitUntil { viewModel.phase == .result && viewModel.adviceState == .fallback }

        viewModel.saveToMistakeBook()
        #expect(!viewModel.isSavedToMistakeBook)
        #expect(viewModel.errorMessage?.contains("保存到错题本失败") == true)
        #expect(saver.savedSpeakingResults.isEmpty)

        saver.error = nil
        viewModel.saveToMistakeBook()
        #expect(viewModel.isSavedToMistakeBook)
        #expect(viewModel.errorMessage == nil)
        #expect(saver.savedSpeakingResults.count == 1)
    }

    @Test("保存自定义句后刷新并选中新句")
    func handleCustomSampleSavedSelectsNewSample() throws {
        let (store, root) = makeCustomStore()
        defer { try? FileManager.default.removeItem(at: root) }
        let viewModel = SpeakingAssessmentViewModel(
            audioRecorder: MockAudioRecorder(),
            speechRecognizer: MockSpeechRecognizer(text: "Hello"),
            demonstrationPlayer: MockDemoPlayer(),
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { throw LLMError.missingConfiguration },
            customStore: store
        )

        #expect(viewModel.samples.isEmpty && viewModel.selectedSample == nil)
        let record = try addCustomSample(to: store, text: "New target.")
        viewModel.handleCustomSampleSaved(record)

        #expect(viewModel.samples.first?.customID == record.id)
        #expect(viewModel.selectedSample?.customID == record.id)
        #expect(viewModel.selectedSample?.text == "New target.")
    }

    @Test("统一目标句列表自定义在前、预置在后并带文件名与时长标签")
    func customSamplesLoadOnTopAndDriveAssessment() async throws {
        let (store, root) = makeCustomStore()
        defer { try? FileManager.default.removeItem(at: root) }
        let record = try addCustomSample(to: store, text: "Hello there.", duration: 2.0, fileName: "傲慢0.m4a")
        let recorder = MockAudioRecorder()
        recorder.output = makeOutput()
        let demo = MockDemoPlayer()
        let recognizer = MockSpeechRecognizer(text: "Hello there.")
        let viewModel = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: recorder,
            speechRecognizer: recognizer,
            demonstrationPlayer: demo,
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { throw LLMError.missingConfiguration },
            customStore: store
        )

        #expect(viewModel.samples.first?.isCustom == true)
        #expect(viewModel.samples.first?.customID == record.id)
        #expect(viewModel.samples.first?.fileName == "傲慢0.m4a")
        #expect(viewModel.samples.first?.duration == 2.0)
        #expect(viewModel.samples.count == SpeakingSamples.all.count + 1)
        #expect(Array(viewModel.samples.dropFirst().prefix(3)).map(\.fileName) == ["demo-01.m4a", "demo-02.m4a", "demo-03.m4a"])
        #expect(viewModel.selectedSample?.customID == record.id)
        #expect(viewModel.selectedSample?.text == "Hello there.")
        #expect(viewModel.selectedSample?.demoAudioURL() == store.audioURL(for: record))

        viewModel.toggleDemonstration()
        #expect(demo.lastAudioURL == store.audioURL(for: record))
        #expect(demo.lastFallbackText == "Hello there.")

        await viewModel.startRecording()
        viewModel.stopRecording()
        await confirmPreview(viewModel)
        await waitUntil { viewModel.phase == .result && viewModel.adviceState == .fallback }

        #expect(recognizer.lastTargetSentence == "Hello there.")
        #expect(viewModel.assessment?.referenceText == "Hello there.")
    }

    @Test("历史记录缺少原始文件名时以未命名音频展示")
    func legacyRecordWithoutOriginalFileNameFallsBackLabel() throws {
        let (store, root) = makeCustomStore()
        defer { try? FileManager.default.removeItem(at: root) }
        let record = try addCustomSample(to: store, text: "Hello there.")
        // 模拟旧 manifest：磁盘记录无 originalFileName
        let legacyURL = root.appendingPathComponent("manifest.json")
        let legacyRecord = CustomSpeakingSampleRecord(
            id: record.id,
            confirmedText: record.confirmedText,
            originalRecognizedText: record.originalRecognizedText,
            originalFileName: nil,
            audioFileName: record.audioFileName,
            duration: record.duration,
            createdAt: record.createdAt,
            updatedAt: record.updatedAt,
            analysis: record.analysis,
            evaluationHistory: record.evaluationHistory
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode([legacyRecord]).write(to: legacyURL)

        let reloadedStore = CustomSampleStore(rootDirectory: root)
        let viewModel = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: MockAudioRecorder(),
            speechRecognizer: MockSpeechRecognizer(text: "Hello"),
            demonstrationPlayer: MockDemoPlayer(),
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { throw LLMError.missingConfiguration },
            customStore: reloadedStore
        )

        #expect(viewModel.samples.count == SpeakingSamples.all.count + 1)
        #expect(viewModel.samples.first?.customID == record.id)
        #expect(viewModel.samples.first?.fileName == "未命名音频")
    }

    @Test("删除当前选中自定义句会停播清理并回退到列表第一项")
    func deleteSelectedCustomSampleFallsBackToFirstListItem() async throws {
        let (store, root) = makeCustomStore()
        defer { try? FileManager.default.removeItem(at: root) }
        let first = try addCustomSample(to: store, text: "Hello there.", fileName: "first.m4a")
        let second = try addCustomSample(to: store, text: "Another sentence.", fileName: "second.m4a")
        let recorder = MockAudioRecorder()
        recorder.output = makeOutput()
        let demo = MockDemoPlayer()
        let viewModel = SpeakingAssessmentViewModel(
            audioRecorder: recorder,
            speechRecognizer: MockSpeechRecognizer(text: "Hello there."),
            demonstrationPlayer: demo,
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { throw LLMError.missingConfiguration },
            customStore: store
        )
        let sample = try #require(viewModel.samples.first { $0.customID == first.id })
        viewModel.selectSample(sample)
        await viewModel.startRecording()
        viewModel.stopRecording()
        await confirmPreview(viewModel)
        await waitUntil { viewModel.phase == .result && viewModel.adviceState == .fallback }
        viewModel.toggleDemonstration()
        #expect(viewModel.isPlayingDemo)
        let stopCallsBeforeDelete = demo.stopCallCount
        let audioURL = store.audioURL(for: first)

        viewModel.deleteCustomSample(id: first.id)

        #expect(viewModel.phase == .ready)
        #expect(viewModel.assessment == nil)
        #expect(viewModel.attempts.isEmpty)
        #expect(viewModel.transcript.isEmpty)
        #expect(!viewModel.isPlayingDemo)
        #expect(demo.stopCallCount > stopCallsBeforeDelete)
        #expect(viewModel.selectedSample?.customID == second.id)
        #expect(viewModel.samples.compactMap(\.customID) == [second.id])
        #expect(viewModel.samples.count == 1)
        #expect(store.records.count == 1)
        #expect(!FileManager.default.fileExists(atPath: audioURL.path))

        viewModel.deleteCustomSample(id: second.id)

        #expect(viewModel.selectedSample == nil)
        #expect(viewModel.samples.isEmpty)
        #expect(viewModel.phase == .ready)
        #expect(viewModel.assessment == nil)
    }

    @Test("删除未选中的自定义句保留当前选择与评测结果")
    func deleteNonSelectedCustomSampleKeepsState() async throws {
        let (store, root) = makeCustomStore()
        defer { try? FileManager.default.removeItem(at: root) }
        let first = try addCustomSample(to: store, text: "Hello there.", fileName: "first.m4a")
        let second = try addCustomSample(to: store, text: "Second sentence.", fileName: "second.m4a")
        let recorder = MockAudioRecorder()
        recorder.output = makeOutput()
        let viewModel = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: recorder,
            speechRecognizer: MockSpeechRecognizer(text: "Hello there."),
            demonstrationPlayer: MockDemoPlayer(),
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { throw LLMError.missingConfiguration },
            customStore: store
        )
        let sample = try #require(viewModel.samples.first { $0.customID == first.id })
        viewModel.selectSample(sample)
        await viewModel.startRecording()
        viewModel.stopRecording()
        await confirmPreview(viewModel)
        await waitUntil { viewModel.phase == .result && viewModel.adviceState == .fallback }

        viewModel.deleteCustomSample(id: second.id)

        #expect(viewModel.selectedSample?.customID == first.id)
        #expect(viewModel.phase == .result)
        #expect(viewModel.assessment != nil)
        #expect(viewModel.samples.compactMap(\.customID) == [first.id])
        #expect(store.records.map(\.id) == [first.id])
    }

    @Test("自定义句评测完成追加历史，新一轮重新追加")
    func customSampleEvaluationHistoryAppendsPerRound() async throws {
        let (store, root) = makeCustomStore()
        defer { try? FileManager.default.removeItem(at: root) }
        let record = try addCustomSample(to: store, text: "Hello there.")
        let recorder = MockAudioRecorder()
        recorder.output = makeOutput()
        let viewModel = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: recorder,
            speechRecognizer: MockSpeechRecognizer(results: [
                .success(SpeechTranscript(text: "Hello there.")),
                .success(SpeechTranscript(text: "Hello there.")),
            ]),
            demonstrationPlayer: MockDemoPlayer(),
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { throw LLMError.missingConfiguration },
            customStore: store
        )
        let sample = try #require(viewModel.samples.first { $0.customID == record.id })
        viewModel.selectSample(sample)

        await viewModel.startRecording()
        viewModel.stopRecording()
        await confirmPreview(viewModel)
        await waitUntil { viewModel.phase == .result && viewModel.adviceState == .fallback }

        var history = try #require(store.records.first?.evaluationHistory)
        #expect(history.count == 1)
        #expect(history[0].gradeTitle == viewModel.assessment?.grade?.title)
        #expect(history[0].confirmedWordCount == 2)
        #expect(history[0].referenceWordCount == 2)
        #expect(history[0].isHumanAdjusted == false)
        #expect(history[0].words.map(\.status) == [.correct, .correct])

        viewModel.retryRecording()
        await viewModel.startRecording()
        viewModel.stopRecording()
        await confirmPreview(viewModel)
        await waitUntil { viewModel.phase == .result && viewModel.adviceState == .fallback }

        history = try #require(store.records.first?.evaluationHistory)
        #expect(history.count == 2)
    }

    @Test("人工改判更新同一条评测历史而不追加")
    func overrideWordUpdatesLatestHistorySnapshot() async throws {
        let (store, root) = makeCustomStore()
        defer { try? FileManager.default.removeItem(at: root) }
        let record = try addCustomSample(to: store, text: "I usually go to school by bike.")
        let recorder = MockAudioRecorder()
        recorder.output = makeOutput()
        let viewModel = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: recorder,
            speechRecognizer: MockSpeechRecognizer(
                text: "Are you kuru school by bike",
                alternativeTexts: ["I usually go to school by bike."]
            ),
            demonstrationPlayer: MockDemoPlayer(),
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { throw LLMError.missingConfiguration },
            customStore: store
        )
        let sample = try #require(viewModel.samples.first { $0.customID == record.id })
        viewModel.selectSample(sample)
        await viewModel.startRecording()
        viewModel.stopRecording()
        await confirmPreview(viewModel)
        await waitUntil { viewModel.phase == .result && viewModel.adviceState == .fallback }

        let before = try #require(store.records.first?.evaluationHistory)
        #expect(before.count == 1)
        #expect(before[0].isHumanAdjusted == false)
        let unclearCountBefore = before[0].words.filter { $0.status == .unclear }.count
        let unclearWord = try #require(viewModel.assessment?.words.first(where: { $0.isUnclear }))

        viewModel.overrideWord(id: unclearWord.id, decision: .correct)

        let after = try #require(store.records.first?.evaluationHistory)
        #expect(after.count == 1)
        #expect(after[0].id == before[0].id)
        #expect(after[0].isHumanAdjusted == true)
        #expect(after[0].words[unclearWord.id].status == .correct)
        #expect(after[0].words.filter { $0.status == .unclear }.count == unclearCountBefore - 1)
        #expect(after[0].gradeTitle == viewModel.assessment?.grade?.title)
    }

    @Test("未评分结果也会追加快照且等级为空")
    func insufficientResultIsRecordedInHistory() async throws {
        let (store, root) = makeCustomStore()
        defer { try? FileManager.default.removeItem(at: root) }
        let record = try addCustomSample(to: store, text: "Hello there.")
        let recorder = MockAudioRecorder()
        recorder.output = makeOutput()
        let viewModel = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: recorder,
            speechRecognizer: MockSpeechRecognizer(
                text: "Yellow bear",
                alternativeTexts: ["Hello there."]
            ),
            demonstrationPlayer: MockDemoPlayer(),
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { throw LLMError.missingConfiguration },
            customStore: store
        )
        let sample = try #require(viewModel.samples.first { $0.customID == record.id })
        viewModel.selectSample(sample)
        await viewModel.startRecording()
        viewModel.stopRecording()
        await confirmPreview(viewModel)
        await waitUntil { viewModel.phase == .result && viewModel.adviceState == .fallback }

        #expect(viewModel.assessment?.isInsufficient == true)
        let history = try #require(store.records.first?.evaluationHistory)
        #expect(history.count == 1)
        #expect(history[0].isInsufficient == true)
        #expect(history[0].gradeTitle == nil)
    }

    @Test("评测历史达到上限后追加会丢弃最旧记录")
    func evaluationHistoryRespectsLimitFromViewModel() async throws {
        let (store, root) = makeCustomStore()
        defer { try? FileManager.default.removeItem(at: root) }
        let record = try addCustomSample(to: store, text: "Hello there.")
        let oldDate = Date(timeIntervalSince1970: 1_700_000_000)
        let oldResult = SpeakingScorer.score(
            reference: "Hello there.",
            recognized: "Hello there.",
            duration: 3
        )
        for _ in 0..<CustomSampleStore.maxEvaluationHistory {
            try store.appendEvaluation(
                sampleID: record.id,
                snapshot: EvaluationSnapshot(date: oldDate, result: oldResult)
            )
        }
        let recorder = MockAudioRecorder()
        recorder.output = makeOutput()
        let viewModel = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: recorder,
            speechRecognizer: MockSpeechRecognizer(text: "Hello there."),
            demonstrationPlayer: MockDemoPlayer(),
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { throw LLMError.missingConfiguration },
            customStore: store
        )
        let sample = try #require(viewModel.samples.first { $0.customID == record.id })
        viewModel.selectSample(sample)
        await viewModel.startRecording()
        viewModel.stopRecording()
        await confirmPreview(viewModel)
        await waitUntil { viewModel.phase == .result && viewModel.adviceState == .fallback }

        let history = try #require(store.records.first?.evaluationHistory)
        #expect(history.count == CustomSampleStore.maxEvaluationHistory)
        #expect(history.last?.date != oldDate)
        #expect(history.first?.date == oldDate)
    }

    @Test("自定义句评测历史不自动写入错题本")
    func customSampleHistoryDoesNotWriteMistakeBook() async throws {
        let (store, root) = makeCustomStore()
        defer { try? FileManager.default.removeItem(at: root) }
        let record = try addCustomSample(to: store, text: "Hello there.")
        let recorder = MockAudioRecorder()
        recorder.output = makeOutput()
        let saver = MockMistakeBookSaver()
        let viewModel = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: recorder,
            speechRecognizer: MockSpeechRecognizer(text: "Hello there."),
            demonstrationPlayer: MockDemoPlayer(),
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { throw LLMError.missingConfiguration },
            mistakeBook: saver,
            customStore: store
        )
        let sample = try #require(viewModel.samples.first { $0.customID == record.id })
        viewModel.selectSample(sample)
        await viewModel.startRecording()
        viewModel.stopRecording()
        await confirmPreview(viewModel)
        await waitUntil { viewModel.phase == .result && viewModel.adviceState == .fallback }

        #expect(store.records.first?.evaluationHistory.count == 1)
        #expect(saver.callCount == 0)
        #expect(saver.savedSpeakingResults.isEmpty)
        #expect(!viewModel.isSavedToMistakeBook)

        viewModel.saveToMistakeBook()

        #expect(saver.savedSpeakingResults.count == 1)
        #expect(saver.savedSpeakingResults.first?.referenceText == "Hello there.")
        #expect(store.records.first?.evaluationHistory.count == 1)
    }
}

extension SpeakingAssessmentViewModelTests {
    @Test func practiceReturnsOrRestarts() async throws {
        let recorder = MockAudioRecorder()
        recorder.output = makeOutput()
        let vm = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            audioRecorder: recorder,
            speechRecognizer: MockSpeechRecognizer(text: "I usually go to school by bike."),
            demonstrationPlayer: MockDemoPlayer(),
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { throw LLMError.missingConfiguration }
        )
        vm.startPractice()
        #expect(!vm.isPracticePresented && vm.practicePlan == nil)
        await vm.startRecording()
        vm.stopRecording()
        await confirmPreview(vm)
        await waitUntil { vm.phase == .result }
        let original = try #require(vm.assessment)
        vm.startPractice()
        #expect(vm.isPracticePresented && vm.practicePlan?.sentence == vm.selectedSample?.text)
        vm.finishPractice()
        #expect(vm.assessment == original && !vm.isPracticePresented)
        vm.startPractice()
        vm.prepareRetake()
        #expect(vm.phase == .ready && vm.assessment == nil && vm.practicePlan == nil)
    }

    @Test func emptyTargetBlocksPractice() async {
        let recorder = MockAudioRecorder()
        recorder.output = makeOutput()
        let vm = SpeakingAssessmentViewModel(
            samples: [.init(id: "empty", text: " ", demoAudioName: "", demoAudioExtension: "m4a")],
            audioRecorder: recorder, speechRecognizer: MockSpeechRecognizer(text: "hello"),
            demonstrationPlayer: MockDemoPlayer(),
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { throw LLMError.missingConfiguration }
        )
        await vm.startRecording()
        vm.stopRecording()
        await confirmPreview(vm)
        await waitUntil { vm.phase == .result }
        #expect(vm.assessment != nil)
        vm.startPractice()
        #expect(!vm.canStartPractice && !vm.isPracticePresented && vm.practicePlan == nil)
    }
}

extension SpeakingAssessmentViewModelTests {
    @Test("离开跟读保留选句，换句清除上一轮结果")
    func selectionAfterLeavingDetail() async throws {
        let recorder = MockAudioRecorder()
        recorder.output = makeOutput()
        let vm = SpeakingAssessmentViewModel(samples: SpeakingSamples.all, audioRecorder: recorder,
            speechRecognizer: MockSpeechRecognizer(text: "I usually go to school by bike."),
            demonstrationPlayer: MockDemoPlayer(),
            userAudioPlayer: MockUserAudioPlayer(),
            advisorProvider: { throw LLMError.missingConfiguration })
        let target = vm.samples[1]
        vm.selectSample(target)
        await vm.startRecording()
        vm.stopRecording()
        await confirmPreview(vm)
        await waitUntil { vm.phase == .result }
        let result = try #require(vm.assessment)
        vm.startPractice()
        vm.finishPractice()
        #expect(vm.assessment == result && vm.hasUserAudio)
        vm.cancelAll()
        #expect(vm.selectedSample == target && !vm.hasUserAudio)
        vm.selectSample(vm.samples[0])
        #expect(vm.assessment == nil && vm.phase == .ready)
    }
}

extension SpeakingAssessmentViewModelTests {
    @Test("退出后忽略迟到的权限结果，等待时不重复请求")
    func leaveDuringAuthorization() async {
        let recorder = MockAudioRecorder()
        var response: CheckedContinuation<Bool, Never>?
        recorder.permissionHandler = { await withCheckedContinuation { response = $0 } }
        let vm = SpeakingAssessmentViewModel(samples: SpeakingSamples.all, audioRecorder: recorder, demonstrationPlayer: MockDemoPlayer())
        let request = Task { await vm.startRecording() }
        await waitUntil { response != nil }
        #expect(vm.isStartingRecording)
        await vm.startRecording()
        #expect(recorder.requestCallCount == 1)
        vm.cancelAll()
        response?.resume(returning: true)
        await request.value
        #expect(!vm.isStartingRecording && vm.phase == .ready)
        #expect(recorder.startCallCount == 0 && vm.assessment == nil)
    }

    @Test("录音启动失败后可恢复，取消不评测，重复结束仅提交一次")
    func cancelAndRecoverRecording() async {
        let recorder = MockAudioRecorder()
        let recognizer = MockSpeechRecognizer(text: "I usually go to school by bike.")
        recorder.startError = SpeakingError.recordingFailed("测试失败")
        recorder.output = makeOutput()
        let vm = SpeakingAssessmentViewModel(samples: SpeakingSamples.all, audioRecorder: recorder, speechRecognizer: recognizer,
            demonstrationPlayer: MockDemoPlayer(), userAudioPlayer: MockUserAudioPlayer(), advisorProvider: { throw LLMError.missingConfiguration })
        await vm.startRecording()
        #expect(vm.errorMessage != nil && !vm.isStartingRecording)
        recorder.startError = nil
        await vm.startRecording()
        #expect(vm.isRecording && vm.errorMessage == nil)
        vm.cancelAll()
        vm.stopRecording()
        #expect(vm.phase == .ready && vm.assessment == nil)
        #expect(recorder.cancelCallCount == 1 && recorder.stopCallCount == 0)
        #expect(recognizer.transcribeCallCount == 0)
        await vm.startRecording()
        vm.stopRecording()
        vm.stopRecording()
        await confirmPreview(vm)
        await waitUntil { vm.phase == .result }
        #expect(vm.phase == .result)
        #expect(recorder.stopCallCount == 1 && recognizer.transcribeCallCount == 1)
    }
}

extension SpeakingAssessmentViewModelTests {
    @Test("回听可选，播放中可换文件或直接提交，旧回调无效")
    func optionalPlayback() async throws {
        let player = MockUserAudioPlayer()
        let recognizer = MockSpeechRecognizer(text: "I usually go to school by bike.")
        let vm = SpeakingAssessmentViewModel(samples: SpeakingSamples.all, speechRecognizer: recognizer,
            userAudioPlayer: player, advisorProvider: { throw LLMError.missingConfiguration })
        let url = try #require(SpeakingSamples.all.first?.demoAudioURL())
        await vm.importAudioFile(from: url)
        #expect(player.playCallCount == 0 && vm.phase == .preview)
        vm.toggleUserAudioPlayback()
        let stale = try #require(player.callback)
        let first = try #require(vm.userAudioURL)
        await vm.importAudioFile(from: url)
        stale(false)
        #expect(!vm.isPlayingUserAudio && vm.errorMessage == nil)
        #expect(!FileManager.default.fileExists(atPath: first.path))
        vm.toggleUserAudioPlayback()
        player.stop()
        player.callback?(false)
        #expect(vm.errorMessage != nil && vm.phase == .preview)
        vm.toggleUserAudioPlayback()
        #expect(vm.isPlayingUserAudio && vm.attempts.isEmpty && recognizer.transcribeCallCount == 0)
        vm.confirmReading()
        #expect(!vm.isPlayingUserAudio && vm.phase == .processing)
        vm.confirmReading()
        await waitUntil { vm.phase == .result }
        #expect(recognizer.transcribeCallCount == 1)
        vm.cancelAll()
    }
}

extension SpeakingAssessmentViewModelTests {
    @Test("重启读取历史、按轮次去重，删除素材同步更新")
    func reportHistory() throws {
        let (store, root) = makeCustomStore()
        defer { try? FileManager.default.removeItem(at: root) }
        let sample = try addCustomSample(to: store, text: "I like apples")
        let snapshot = EvaluationSnapshot(result: SpeakingScorer.score(
            reference: sample.confirmedText, recognized: "I like bananas", duration: 2))
        try store.appendEvaluation(sampleID: sample.id, snapshot: snapshot)
        try store.appendEvaluation(sampleID: sample.id, snapshot: snapshot)
        let url = root.appendingPathComponent("history.store")
        let id = UUID()
        do {
            let history = LearningHistory(samples: store, configuration: .init(url: url))
            try history.recordHomework(id: id)
            try history.recordHomework(id: id)
            #expect(history.report.speakingCount == 1)
            #expect(history.report.points.first?.correct == 2)
        }
        let loaded = LearningHistory(samples: CustomSampleStore(rootDirectory: root), configuration: .init(url: url))
        #expect(loaded.report.homeworkCount == 1)
        #expect(loaded.report.weakWords.first?.word == "apples")
        try loaded.samples.delete(id: sample.id)
        #expect(loaded.report.speakingCount == 0)
    }
}

extension SpeakingAssessmentViewModelTests {
    @Test("内置跟读回听不计数，确认后独立练习自动计数，取消不计数")
    func confirmedHistory() async throws {
        let (samples, root) = makeCustomStore()
        defer { try? FileManager.default.removeItem(at: root) }
        let history = LearningHistory(samples: samples, configuration: .init(isStoredInMemoryOnly: true))
        let player = MockUserAudioPlayer()
        let vm = SpeakingAssessmentViewModel(samples: SpeakingSamples.all,
            speechRecognizer: MockSpeechRecognizer(results: Array(repeating: .success(
                SpeechTranscript(text: "I usually go to school by bike.")), count: 2)),
            userAudioPlayer: player, advisorProvider: { throw LLMError.missingConfiguration },
            history: history)
        let url = try #require(SpeakingSamples.all.first?.demoAudioURL())
        await vm.importAudioFile(from: url)
        let pending = try #require(vm.userAudioURL)
        vm.toggleUserAudioPlayback()
        #expect(player.isPlaying)
        let lateCallback = try #require(player.callback)
        vm.cancelAll()
        lateCallback(true)
        vm.confirmReading()
        #expect(!player.isPlaying && vm.phase == .ready && !vm.hasUserAudio)
        #expect(!FileManager.default.fileExists(atPath: pending.path))
        #expect(vm.attempts.isEmpty && history.report.speakingCount == 0)
        #expect(vm.readingDates.isEmpty && history.latestReadingDates.isEmpty)
        for n in 1...2 {
            await vm.importAudioFile(from: url)
            #expect(history.report.speakingCount == n - 1)
            vm.confirmReading()
            await waitUntil { vm.phase == .result }
            #expect(vm.phase == .result)
            #expect(history.report.speakingCount == n)
            #expect(vm.readingDates.count == 1 && vm.readingDates[vm.selectedSample?.id ?? ""] != nil)
            #expect(vm.readingDates == history.latestReadingDates)
            #expect(samples.records.isEmpty)
            vm.retryRecording()
        }
    }
}

extension SpeakingAssessmentViewModelTests {
    @Test("学习历史写入失败后同标识重试，不评分不进趋势")
    func retryHistoryWrite() throws {
        let (store, root) = makeCustomStore()
        defer { try? FileManager.default.removeItem(at: root) }
        var fail = true
        let history = LearningHistory(samples: store, configuration: .init(isStoredInMemoryOnly: true)) { context in
            if fail { throw MistakeBookError.saveFailed }
            try context.save()
        }
        let reading = EvaluationSnapshot(gradeTitle: nil, isInsufficient: true,
            confirmedWordCount: 1, referenceWordCount: 3, unclearWordCount: 2, isHumanAdjusted: false,
            words: [.init(referenceWord: "cat", status: .missing),
                    .init(referenceWord: "is", status: .unclear),
                    .init(referenceWord: "here", status: .unclear)])
        #expect(throws: MistakeBookError.saveFailed) { try history.recordReading(reading) }
        #expect(history.report.speakingCount == 0)
        fail = false
        try history.recordReading(reading)
        try history.recordReading(reading)
        #expect(history.report.speakingCount == 1)
        #expect(history.report.points.isEmpty && history.report.weakWords.isEmpty)
        #expect(history.report.observations.count == 2)
    }
}
