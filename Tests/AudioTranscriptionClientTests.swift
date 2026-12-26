import Foundation
import Testing
@testable import EnglishCoach

private final class TranscriptionURLProtocol: URLProtocol {
    static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?
    static var lastRequest: URLRequest?
    static var lastRequestBody: Data?

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.lastRequest = request
        Self.lastRequestBody = request.httpBody ?? Self.body(from: request.httpBodyStream)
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

    private static func body(from stream: InputStream?) -> Data? {
        guard let stream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 1024)
        while stream.hasBytesAvailable {
            let read = stream.read(&buffer, maxLength: buffer.count)
            if read <= 0 { break }
            data.append(buffer, count: read)
        }
        return data
    }
}

@Suite(.serialized)
struct AudioTranscriptionClientTests {
    private func makeConfiguration() -> AudioTranscriptionConfiguration {
        AudioTranscriptionConfiguration(
            baseURL: URL(string: "https://api.example.com/v1")!,
            apiKey: "sk-test",
            model: "whisper-1"
        )
    }

    private func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [TranscriptionURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    private func makeAudioFile(extension fileExtension: String = "m4a") throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("transcription-\(UUID().uuidString).\(fileExtension)")
        try Data("fake-audio".utf8).write(to: url)
        return url
    }

    @Test("构造转写请求包含端点、鉴权头与 multipart 字段")
    func buildsRequest() throws {
        let request = try #require(
            OpenAICompatibleAudioTranscriber.makeRequest(
                configuration: makeConfiguration(),
                audioData: Data("fake-audio".utf8),
                fileName: "demo.m4a"
            )
        )

        #expect(request.url?.absoluteString == "https://api.example.com/v1/audio/transcriptions")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer sk-test")
        #expect(request.value(forHTTPHeaderField: "Accept") == "application/json")
        let contentType = try #require(request.value(forHTTPHeaderField: "Content-Type"))
        #expect(contentType.hasPrefix("multipart/form-data; boundary="))

        let body = try #require(request.httpBody)
        let bodyText = try #require(String(data: body, encoding: .utf8))
        #expect(bodyText.contains("name=\"model\"\r\n\r\nwhisper-1\r\n"))
        #expect(bodyText.contains("name=\"language\"\r\n\r\nen\r\n"))
        #expect(bodyText.contains("name=\"response_format\"\r\n\r\njson\r\n"))
        #expect(bodyText.contains("name=\"file\"; filename=\"demo.m4a\""))
        #expect(bodyText.contains("Content-Type: audio/mp4"))
        #expect(bodyText.contains("fake-audio"))
    }

    @Test("解析成功响应并去除首尾空白")
    func parsesSuccessResponse() async throws {
        let audioURL = try makeAudioFile()
        defer { try? FileManager.default.removeItem(at: audioURL) }
        TranscriptionURLProtocol.handler = { request in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: ["Content-Type": "application/json"]
            )!
            return (response, Data(#"{"text":"  Hello there.\n"}"#.utf8))
        }
        defer { TranscriptionURLProtocol.handler = nil }

        let transcriber = OpenAICompatibleAudioTranscriber(
            configuration: makeConfiguration(),
            session: makeSession()
        )
        let text = try await transcriber.transcribe(audioURL: audioURL)

        #expect(text == "Hello there.")
        #expect(TranscriptionURLProtocol.lastRequest?.url?.absoluteString == "https://api.example.com/v1/audio/transcriptions")
        #expect(TranscriptionURLProtocol.lastRequestBody != nil)
    }

    @Test("非 2xx 响应映射为 HTTP 状态错误")
    func mapsHTTPError() async throws {
        let audioURL = try makeAudioFile()
        defer { try? FileManager.default.removeItem(at: audioURL) }
        TranscriptionURLProtocol.handler = { request in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 401,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, Data("Unauthorized".utf8))
        }
        defer { TranscriptionURLProtocol.handler = nil }

        let transcriber = OpenAICompatibleAudioTranscriber(
            configuration: makeConfiguration(),
            session: makeSession()
        )

        do {
            _ = try await transcriber.transcribe(audioURL: audioURL)
            Issue.record("应抛出 HTTP 状态错误")
        } catch let error as LLMError {
            #expect(error == .httpStatus(401, "Unauthorized"))
        }
    }

    @Test("空文本响应映射为空结果错误")
    func mapsEmptyText() async throws {
        let audioURL = try makeAudioFile()
        defer { try? FileManager.default.removeItem(at: audioURL) }
        TranscriptionURLProtocol.handler = { request in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: ["Content-Type": "application/json"]
            )!
            return (response, Data(#"{"text":"   "}"#.utf8))
        }
        defer { TranscriptionURLProtocol.handler = nil }

        let transcriber = OpenAICompatibleAudioTranscriber(
            configuration: makeConfiguration(),
            session: makeSession()
        )

        await #expect(throws: AudioTranscriptionError.emptyResult) {
            _ = try await transcriber.transcribe(audioURL: audioURL)
        }
    }

    @Test("未配置或占位配置视为未配置")
    func configurationRequiresAudioModel() throws {
        let base: [String: Any] = [
            "LLMBaseURL": "https://api.example.com/v1",
            "LLMAudioAPIKey": "sk-real",
        ]
        #expect(throws: AudioTranscriptionError.notConfigured) {
            _ = try AudioTranscriptionConfiguration(infoDictionary: base)
        }
        #expect(throws: AudioTranscriptionError.notConfigured) {
            _ = try AudioTranscriptionConfiguration(infoDictionary: base.merging(["LLMAudioModel": "$(LLM_AUDIO_MODEL)"]) { _, new in new })
        }
        #expect(throws: AudioTranscriptionError.notConfigured) {
            _ = try AudioTranscriptionConfiguration(infoDictionary: base.merging(["LLMAudioModel": "whisper-1", "LLMAudioAPIKey": "your_api_key_here"]) { _, new in new })
        }

        let configuration = try AudioTranscriptionConfiguration(
            infoDictionary: base.merging(["LLMAudioModel": "whisper-1"]) { _, new in new }
        )
        #expect(configuration.baseURL.absoluteString == "https://api.example.com/v1")
        #expect(configuration.apiKey == "sk-real")
        #expect(configuration.model == "whisper-1")
    }

    @Test("配置了音频转写端点时使用自定义地址")
    func customEndpointConfiguration() throws {
        let info: [String: Any] = [
            "LLMBaseURL": "https://agi.tongji.edu.cn/v1",
            "LLMAudioAPIKey": "sk-real",
            "LLMAudioModel": "Whisper",
            "LLMAudioEndpoint": "https://agi.tongji.edu.cn/nonstandard/asr/whisper",
        ]
        let configuration = try AudioTranscriptionConfiguration(infoDictionary: info)
        #expect(configuration.endpoint.absoluteString == "https://agi.tongji.edu.cn/nonstandard/asr/whisper")

        let request = try #require(
            OpenAICompatibleAudioTranscriber.makeRequest(
                configuration: configuration,
                audioData: Data("fake-audio".utf8),
                fileName: "demo.m4a"
            )
        )
        #expect(request.url?.absoluteString == "https://agi.tongji.edu.cn/nonstandard/asr/whisper")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer sk-real")
        let contentType = try #require(request.value(forHTTPHeaderField: "Content-Type"))
        #expect(contentType.hasPrefix("multipart/form-data; boundary="))
    }

    @Test("音频转写端点为空或未展开变量时回退到 baseURL/audio/transcriptions")
    func endpointFallsBackToBaseURL() throws {
        let base: [String: Any] = [
            "LLMBaseURL": "https://api.example.com/v1",
            "LLMAudioAPIKey": "sk-real",
            "LLMAudioModel": "whisper-1",
        ]
        let fallback = try AudioTranscriptionConfiguration(infoDictionary: base)
        #expect(fallback.endpoint.absoluteString == "https://api.example.com/v1/audio/transcriptions")

        let unresolved = try AudioTranscriptionConfiguration(
            infoDictionary: base.merging(["LLMAudioEndpoint": "$(LLM_AUDIO_ENDPOINT)"]) { _, new in new }
        )
        #expect(unresolved.endpoint.absoluteString == "https://api.example.com/v1/audio/transcriptions")
    }

    @Test("音频文件无法读取时抛出无效音频错误")
    func invalidAudioFile() async {
        let missingURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("missing-\(UUID().uuidString).m4a")
        let transcriber = OpenAICompatibleAudioTranscriber(
            configuration: makeConfiguration(),
            session: makeSession()
        )

        await #expect(throws: AudioTranscriptionError.invalidAudioFile) {
            _ = try await transcriber.transcribe(audioURL: missingURL)
        }
    }
}

extension AudioTranscriptionClientTests {
    @Test("对话密钥不得用于独立转写服务")
    func separateCredentials() throws {
        var info = ["LLMBaseURL": "https://api.deepseek.com", "LLMAPIKey": "chat-only",
                    "LLMAudioEndpoint": "https://example.com/asr", "LLMAudioModel": "Whisper"]
        #expect(throws: AudioTranscriptionError.notConfigured) {
            _ = try AudioTranscriptionConfiguration(infoDictionary: info)
        }
        info["LLMAudioAPIKey"] = "audio-only"
        let audio = try AudioTranscriptionConfiguration(infoDictionary: info)
        #expect(audio.apiKey == "audio-only")
    }
}
