import Foundation
import Testing
@testable import EnglishCoach

private final class RecordingSpeechRecognizer: SpeechRecognizing {
    private let result: Result<SpeechTranscript, Error>
    private(set) var lastTargetSentence: String?

    init(result: Result<SpeechTranscript, Error> = .success(SpeechTranscript(text: "Hello there."))) {
        self.result = result
    }

    func requestAuthorization() async -> Bool { true }

    func transcribe(audioURL: URL, targetSentence: String) async throws -> SpeechTranscript {
        lastTargetSentence = targetSentence
        return try result.get()
    }
}

struct SpeechRecognizingTests {
    @Test("无目标句识别入口不携带上下文提示")
    func defaultTranscribePassesEmptyTargetSentence() async throws {
        let recognizer = RecordingSpeechRecognizer()

        let transcript = try await recognizer.transcribe(
            audioURL: URL(fileURLWithPath: "/tmp/uploaded-demo.m4a")
        )

        #expect(transcript.text == "Hello there.")
        #expect(recognizer.lastTargetSentence == "")
    }
}
