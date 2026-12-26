import Foundation
import Testing
@testable import EnglishCoach

final class MockURLProtocol: URLProtocol {
    static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

@Suite(.serialized)
struct LLMClientTests {
    private func makeClient() -> OpenAICompatibleLLMClient {
        let sessionConfiguration = URLSessionConfiguration.ephemeral
        sessionConfiguration.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: sessionConfiguration)
        let configuration = LLMConfiguration(
            baseURL: URL(string: "https://api.example.com/v1")!,
            model: "demo-model",
            apiKey: "sk-test"
        )
        return OpenAICompatibleLLMClient(configuration: configuration, session: session)
    }

    @Test("构造请求包含端点、鉴权头与流式参数")
    func buildsRequest() throws {
        let configuration = LLMConfiguration(
            baseURL: URL(string: "https://api.example.com/v1/")!,
            model: "demo-model",
            apiKey: "sk-test"
        )
        let messages = try #require(HomeworkPrompt.makeMessages(questionText: "She goes to school."))
        let request = try #require(OpenAICompatibleLLMClient.makeRequest(configuration: configuration, messages: messages))

        #expect(request.url?.absoluteString == "https://api.example.com/v1/chat/completions")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer sk-test")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(request.value(forHTTPHeaderField: "Accept") == "text/event-stream")

        let body = try #require(request.httpBody)
        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["model"] as? String == "demo-model")
        #expect(json["stream"] as? Bool == true)
        #expect((json["messages"] as? [[String: Any]])?.count == 2)
    }

    @Test("解析 SSE 流并逐段返回内容")
    func streamsDeltaContent() async throws {
        let sse = """
        data: {"choices":[{"delta":{"content":"第一"}}]}

        data: {"choices":[{"delta":{"content":"步"}}]}

        data: [DONE]

        """
        MockURLProtocol.handler = { request in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: ["Content-Type": "text/event-stream"]
            )!
            return (response, Data(sse.utf8))
        }
        defer { MockURLProtocol.handler = nil }

        var chunks: [String] = []
        for try await chunk in makeClient().streamExplanation(for: "She goes to school.") {
            chunks.append(chunk)
        }
        #expect(chunks == ["第一", "步"])
    }

    @Test("HTTP 错误状态映射为可展示错误")
    func mapsHTTPError() async {
        MockURLProtocol.handler = { request in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 401,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, Data("invalid api key".utf8))
        }
        defer { MockURLProtocol.handler = nil }

        do {
            for try await _ in makeClient().streamExplanation(for: "Question") {}
            Issue.record("应当抛出 HTTP 错误")
        } catch let error as LLMError {
            #expect(error == .httpStatus(401, "invalid api key"))
        } catch {
            Issue.record("错误类型不符：\(error)")
        }
    }

    @Test("空白题目文本抛出 emptyQuestion")
    func rejectsEmptyQuestion() async {
        do {
            for try await _ in makeClient().streamExplanation(for: "  \n ") {}
            Issue.record("应当抛出空题目错误")
        } catch let error as LLMError {
            #expect(error == .emptyQuestion)
        } catch {
            Issue.record("错误类型不符：\(error)")
        }
    }
}
