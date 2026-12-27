import Foundation

struct SpeechTranscript: Equatable {
    let text: String
    let averagePauseDuration: TimeInterval?
    let timings: [SpeechTiming]
    let alternativeTexts: [String]

    init(
        text: String,
        averagePauseDuration: TimeInterval? = nil,
        alternativeTexts: [String] = [],
        timings: [SpeechTiming] = []
    ) {
        self.timings = timings
        self.text = text
        self.averagePauseDuration = averagePauseDuration
        self.alternativeTexts = alternativeTexts
    }
}

protocol SpeechRecognizing {
    func requestAuthorization() async -> Bool
    func transcribe(audioURL: URL, targetSentence: String) async throws -> SpeechTranscript
}

extension SpeechRecognizing {
    /// 无目标句上下文提示的识别入口：用于识别用户上传的示范音频得到目标句文本
    func transcribe(audioURL: URL) async throws -> SpeechTranscript {
        try await transcribe(audioURL: audioURL, targetSentence: "")
    }
}
