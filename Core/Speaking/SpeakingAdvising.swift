import Foundation

protocol SpeakingAdvising {
    func streamAdvice(for result: SpeakingAssessmentResult) -> AsyncThrowingStream<String, Error>
}

struct OpenAICompatibleSpeakingAdvisor: SpeakingAdvising {
    let configuration: LLMConfiguration
    let session: URLSession

    init(configuration: LLMConfiguration, session: URLSession = OpenAICompatibleLLMClient.makeDefaultSession()) {
        self.configuration = configuration
        self.session = session
    }

    func streamAdvice(for result: SpeakingAssessmentResult) -> AsyncThrowingStream<String, Error> {
        guard let messages = SpeakingFeedbackPrompt.makeMessages(result: result) else {
            return AsyncThrowingStream { continuation in
                continuation.finish(throwing: LLMError.invalidResponse)
            }
        }
        let client = OpenAICompatibleLLMClient(configuration: configuration, session: session)
        return client.streamChat(messages: messages)
    }
}
