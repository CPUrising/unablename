import Foundation

protocol LLMStreaming {
    func streamExplanation(for questionText: String) -> AsyncThrowingStream<String, Error>
}

protocol LLMChatStreaming {
    func streamChat(messages: [LLMMessage]) -> AsyncThrowingStream<String, Error>
}

extension LLMChatStreaming {
    func streamExplanation(for questionText: String) -> AsyncThrowingStream<String, Error> {
        guard let messages = HomeworkPrompt.makeMessages(questionText: questionText) else {
            return AsyncThrowingStream { continuation in
                continuation.finish(throwing: LLMError.emptyQuestion)
            }
        }
        return streamChat(messages: messages)
    }
}

struct OpenAICompatibleLLMClient: LLMStreaming, LLMChatStreaming {
    let configuration: LLMConfiguration
    let session: URLSession

    init(configuration: LLMConfiguration, session: URLSession = OpenAICompatibleLLMClient.makeDefaultSession()) {
        self.configuration = configuration
        self.session = session
    }

    /// 模拟器对话请求沿用直连设置
    static func makeDefaultConfiguration() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.default
        #if targetEnvironment(simulator)
        configuration.connectionProxyDictionary = [:]
        #endif
        return configuration
    }

    private static let sharedSession = makeSession()
    static func makeDefaultSession() -> URLSession { sharedSession }
    private static func makeSession() -> URLSession {
        URLSession(configuration: makeDefaultConfiguration(), delegate: RejectModelRedirects(), delegateQueue: nil)
    }

    func streamChat(messages: [LLMMessage]) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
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
                    throw LLMError.network("响应提前中断，请重试。")
                } catch is CancellationError {
                    continuation.finish(throwing: CancellationError())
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
            messages: messages.map { ChatCompletionRequest.Message(message: $0) }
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
            let message: LLMMessage
            private enum Keys: String, CodingKey { case role, content }
            func encode(to encoder: Encoder) throws {
                var container = encoder.container(keyedBy: Keys.self)
                try container.encode(message.role.rawValue, forKey: .role)
                guard let jpeg = message.jpeg else {
                    try container.encode(message.content, forKey: .content)
                    return
                }
                var parts = container.nestedUnkeyedContainer(forKey: .content)
                try parts.encode(["type": "text", "text": message.content])
                try parts.encode(ImagePart(image_url: ["url": "data:image/jpeg;base64," + jpeg.base64EncodedString()]))
            }
            private struct ImagePart: Encodable {
                let type = "image_url"
                let image_url: [String: String]
            }
        }

        let model: String
        let stream: Bool
        let temperature: Double
        let messages: [Message]
    }
}
