import Foundation

struct SpeechTranscript: Equatable {
    let text: String
    let averagePauseDuration: TimeInterval?
}

protocol SpeechRecognizing {
    func requestAuthorization() async -> Bool
    func transcribe(audioURL: URL) async throws -> SpeechTranscript
}
