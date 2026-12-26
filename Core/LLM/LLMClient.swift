import Foundation

protocol LLMStreaming {
    func streamExplanation(for questionText: String) -> AsyncThrowingStream<String, Error>
}

struct OpenAICompatibleLLMClient: LLMStreaming {
    let configuration: LLMConfiguration
    let session: URLSession

    init(configuration: LLMConfiguration, session: URLSession = .shared) {
        self.configuration = configuration
        self.session = session
    }

    func streamExplanation(for questionText: String) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    guard let messages = HomeworkPrompt.makeMessages(questionText: questionText) else {
                        throw LLMError.emptyQuestion
                    }
                    guard let request = Self.makeRequest(configuration: configuration, messages: messages) else {
                        throw LLMError.invalidResponse
                    }

                    let (bytes, response) = try await session.bytes(for: request)
                    guard let httpResponse = response as? HTTPURLResponse else {
                        throw LLMError.invalidResponse
                    }
                    guard (200..<300).contains(httpResponse.statusCode) else {
                        var body = ""
                        for try await line in bytes.lines {
                            body += line
                            if body.count >= 300 { break }
                        }
                        throw LLMError.httpStatus(
                            httpResponse.statusCode,
                            body.trimmingCharacters(in: .whitespacesAndNewlines)
                        )
                    }

                    var decoder = SSEDecoder()
                    for try await line in bytes.lines {
                        for event in try decoder.decode(line: line) {
                            switch event {
                            case .delta(let text):
                                continuation.yield(text)
                            case .done:
                                continuation.finish()
                                return
                            }
                        }
                    }
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    if Task.isCancelled {
                        continuation.finish()
                    } else {
                        continuation.finish(throwing: Self.mapError(error))
                    }
                }
            }
            continuation.onTermination = { @Sendable _ in
                task.cancel()
            }
        }
    }

    static func makeRequest(configuration: LLMConfiguration, messages: [LLMMessage]) -> URLRequest? {
        let endpoint = configuration.baseURL.appendingPathComponent("chat/completions")
        var request = URLRequest(url: endpoint, timeoutInterval: 60)
        request.httpMethod = "POST"
        request.setValue("Bearer \(configuration.apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")

        let body = ChatCompletionRequest(
            model: configuration.model,
            stream: true,
            temperature: 0.3,
            messages: messages.map { ChatCompletionRequest.Message(role: $0.role.rawValue, content: $0.content) }
        )
        guard let data = try? JSONEncoder().encode(body) else { return nil }
        request.httpBody = data
        return request
    }

    private static func mapError(_ error: Error) -> LLMError {
        if let llmError = error as? LLMError {
            return llmError
        }
        if let urlError = error as? URLError {
            return .network(urlError.localizedDescription)
        }
        return .network(error.localizedDescription)
    }

    private struct ChatCompletionRequest: Encodable {
        struct Message: Encodable {
            let role: String
            let content: String
        }

        let model: String
        let stream: Bool
        let temperature: Double
        let messages: [Message]
    }
}
