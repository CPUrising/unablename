import Foundation
import Speech

final class SpeechFrameworkRecognizer: SpeechRecognizing {
    func requestAuthorization() async -> Bool {
        let status = await withCheckedContinuation { (continuation: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
        return status == .authorized
    }

    func transcribe(audioURL: URL, targetSentence: String) async throws -> SpeechTranscript {
        try await transcribe(audioURL: audioURL, targetSentence: targetSentence, localOnly: false)
    }

    func transcribe(audioURL: URL, targetSentence: String, localOnly: Bool) async throws -> SpeechTranscript {
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US")),
              recognizer.isAvailable else {
            throw SpeakingError.speechRecognitionUnavailable
        }

        let request = SFSpeechURLRecognitionRequest(url: audioURL)
        request.shouldReportPartialResults = false
        let trimmedTarget = targetSentence.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedTarget.isEmpty {
            request.contextualStrings = [trimmedTarget]
        }
        if localOnly || recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }

        let bridge = RecognitionBridge()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                bridge.setContinuation(continuation)
                let task = recognizer.recognitionTask(with: request) { result, error in
                    if let error {
                        if (error as NSError).code == 1110 {
                            bridge.finish(.failure(SpeakingError.emptyTranscript))
                        } else {
                            bridge.finish(.failure(SpeakingError.speechRecognitionFailed(error.localizedDescription)))
                        }
                        return
                    }
                    guard let result, result.isFinal else { return }

                    let text = result.bestTranscription.formattedString
                    guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                        bridge.finish(.failure(SpeakingError.emptyTranscript))
                        return
                    }
                    let alternatives = result.transcriptions
                        .dropFirst()
                        .map(\.formattedString)
                        .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                    bridge.finish(
                        .success(
                            SpeechTranscript(
                                text: text,
                                averagePauseDuration: result.speechRecognitionMetadata?.averagePauseDuration,
                                alternativeTexts: alternatives,
                                timings: result.bestTranscription.segments.map {
                                    SpeechTiming(text: $0.substring, start: $0.timestamp, end: $0.timestamp + $0.duration)
                                }
                            )
                        )
                    )
                }
                bridge.setTask(task)
            }
        } onCancel: {
            bridge.cancel()
        }
    }
}

private final class RecognitionBridge: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<SpeechTranscript, Error>?
    private var task: SFSpeechRecognitionTask?
    private var finished = false

    func setContinuation(_ continuation: CheckedContinuation<SpeechTranscript, Error>) {
        lock.lock()
        if finished {
            lock.unlock()
            continuation.resume(throwing: CancellationError())
            return
        }
        self.continuation = continuation
        lock.unlock()
    }

    func setTask(_ task: SFSpeechRecognitionTask) {
        lock.lock()
        self.task = task
        lock.unlock()
    }

    func finish(_ result: Result<SpeechTranscript, Error>) {
        lock.lock()
        guard !finished else {
            lock.unlock()
            return
        }
        finished = true
        let continuation = self.continuation
        self.continuation = nil
        self.task = nil
        lock.unlock()

        switch result {
        case .success(let transcript):
            continuation?.resume(returning: transcript)
        case .failure(let error):
            continuation?.resume(throwing: error)
        }
    }

    func cancel() {
        lock.lock()
        let task = self.task
        self.task = nil
        lock.unlock()
        task?.cancel()
        finish(.failure(CancellationError()))
    }
}
