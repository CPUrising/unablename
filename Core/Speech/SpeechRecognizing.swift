import Foundation

struct SpeechTranscript: Equatable {
    let text: String
    let averagePauseDuration: TimeInterval?
    let alternativeTexts: [String]

    init(
        text: String,
        averagePauseDuration: TimeInterval? = nil,
        alternativeTexts: [String] = []
    ) {
        self.text = text
        self.averagePauseDuration = averagePauseDuration
        self.alternativeTexts = alternativeTexts
    }
}

protocol SpeechRecognizing {
    func requestAuthorization() async -> Bool
    func transcribe(audioURL: URL, targetSentence: String) async throws -> SpeechTranscript
}
